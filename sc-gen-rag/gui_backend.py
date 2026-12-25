#!/usr/bin/env python3
"""
gui_backend.py — Unified CLI entry point for the SuperCollider AI Assist UI.

Called by the C++ IDE via QProcess:
    python gui_backend.py <command> <json_input_file>

Returns JSON on stdout. Logs all interactions to session_log.md.
"""

import sys
import os
import time
import traceback

# Suppress HuggingFace Hub symlink warnings on Windows without Developer Mode.
# This ensures the cache system falls back to copies instead of crashing with
# OSError [WinError 1314] when symlink privileges are not available.
os.environ.setdefault("HF_HUB_DISABLE_SYMLINKS_WARNING", "1")

def log_crash(type, value, tb):
    with open("c:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/child_crash.log", "a") as f:
        f.write(f"CRASH IN PID {os.getpid()}:\n")
        traceback.print_exception(type, value, tb, file=f)
sys.excepthook = log_crash

# CRITICAL FIX for torch.multiprocessing on Windows:
# When torch.multiprocessing spawns a child process using the system python.exe,
# it must be able to import the venv's site-packages BEFORE unpickling the target function.
# Inserting the venv site-packages at the absolute top of the main module ensures that
# when spawn_main calls runpy.run_path, sys.path is immediately patched in the child process.
_SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
SCRIPT_DIR = _SCRIPT_DIR
import multiprocessing
# Removed overriding sys.executable to avoid breaking multiprocessing venv detection

_venv_site_packages = os.path.join(_SCRIPT_DIR, ".venv", "Lib", "site-packages")
with open("c:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/gui_backend_env.log", "w") as f:
    for k, v in os.environ.items(): f.write(f"{k}={v}\n")
if _venv_site_packages not in sys.path:
    sys.path.insert(0, _venv_site_packages)

def _register_nvidia_dll_dirs():
    """Add pip-installed nvidia/*/bin directories to PATH & Windows DLL search path
    so CTranslate2 / faster-whisper can load cublas64_12.dll and cudnn64_9.dll in both
    the parent process and spawned multiprocessing workers."""
    nvidia_root = os.path.join(_venv_site_packages, "nvidia")
    if not os.path.isdir(nvidia_root):
        return
    added = []
    cur_path = os.environ.get("PATH", "")
    path_parts = [p.lower() for p in cur_path.split(os.pathsep) if p]
    for entry in os.listdir(nvidia_root):
        bin_dir = os.path.join(nvidia_root, entry, "bin")
        if os.path.isdir(bin_dir):
            if hasattr(os, "add_dll_directory"):
                try:
                    os.add_dll_directory(bin_dir)
                except Exception:
                    pass
            if bin_dir.lower() not in path_parts:
                added.append(bin_dir)
                path_parts.append(bin_dir.lower())
    if added:
        os.environ["PATH"] = os.pathsep.join(added) + (os.pathsep + cur_path if cur_path else "")

_register_nvidia_dll_dirs()

with open("mp_child_debug_startup.log", "a", encoding="utf-8") as f: f.write(f"PID {os.getpid()} BEFORE IMPORTS\n")

import io
import json
import traceback
import threading
import queue
import datetime

with open("mp_child_debug_startup.log", "a", encoding="utf-8") as f: f.write(f"PID {os.getpid()} AFTER STANDARD IMPORTS\n")

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
os.chdir(SCRIPT_DIR)

import multiprocessing.spawn

# CRITICAL FIX for multiprocessing on Windows with scripts running as __main__:
# When Python runs a script directly, sys.modules['__main__'].__spec__ is set.
# This causes multiprocessing to use init_main_from_name='__main__' instead of init_main_from_path.
# This breaks child processes because they will import '-c' as __main__ and skip this script entirely!
if hasattr(sys.modules.get('__main__'), '__spec__'):
    sys.modules['__main__'].__spec__ = None

with open("mp_child_debug_startup.log", "a", encoding="utf-8") as f: f.write(f"PID {os.getpid()} BEFORE MODULE LOG\n")

# DEBUG: Write unconditionally on every import of this module
try:
    with open("module_import_debug.log", "a", encoding="utf-8") as _f:
        _mp_name = multiprocessing.current_process().name
        _inheriting = getattr(multiprocessing.process.current_process(), '_inheriting', False)
        _f.write(f"PID: {os.getpid()}, Name: {_mp_name}, __name__: {__name__}, _inheriting: {_inheriting}, argv: {sys.argv}\n")
except Exception:
    pass

if getattr(multiprocessing.process.current_process(), '_inheriting', False) or __name__ == "__mp_main__":
    with open("mp_child_debug_startup.log", "a", encoding="utf-8") as f:
        f.write("Child process successfully started run_path!\n")
    log_file = open("mp_child_debug.log", "a", encoding="utf-8", buffering=1)
    sys.stdout = log_file
    sys.stderr = log_file

import config
import utils

# Lazy imports for heavy dependencies (rag_engine, llm_engine)
# These are imported inside the functions that need them
# to avoid blocking simple commands like list_models

# Daemon-mode composition state cache (protected by _composition_state_lock for concurrent Fast RAG + LLM lanes)
_composition_state_lock = threading.Lock()
_composition_states = {}  # state_key -> latest composition state
_pre_turn_composition_states = {}  # state_key -> composition state prior to latest unvalidated turn
_composition_state_events = {}  # state_key -> threading.Event (signals when bg state update is done)
_design_ran_in_session = {}  # state_key -> bool (tracks whether a design block has already run)


def _normalize_state_key(active_file: str) -> str:
    """Canonicalize active_file into a consistent cache key across C++ (forward slashes) and Windows paths."""
    if not active_file or not isinstance(active_file, str):
        return "__unsaved__"
    cleaned = active_file.strip()
    if not cleaned:
        return "__unsaved__"
    # Preserve exact key if a test directly populated _composition_states with it
    if cleaned in _composition_states or cleaned in _pre_turn_composition_states:
        return cleaned
    return cleaned.replace("\\", "/")

# Daemon-mode stdout reference — set by serve(), used by dictation thread
# to stream unsolicited JSON lines (partials/finals) back to the C++ side.
_daemon_stdout = None
_daemon_stdout_lock = threading.Lock()

# Daemon-mode per-request cancellation tracking
_tls = threading.local()
_active_requests = {}  # job_id -> _CancellationContext
_active_requests_lock = threading.Lock()
_active_job_seq = 0


class _CancellationContext:
    """Tracks cancellation state and active HTTP/LLM clients for one daemon request."""

    def __init__(self, job_id, request_id=None):
        self.job_id = job_id
        self.request_id = request_id
        self.cancel_event = threading.Event()
        self._lock = threading.Lock()
        self._clients = []

    def register_client(self, client):
        with self._lock:
            if self.cancel_event.is_set():
                self._abort_client(client)
                from llm_engine import RequestCancelledError
                raise RequestCancelledError("Request cancelled")
            self._clients.append(client)

    @staticmethod
    def _abort_client(client):
        if hasattr(client, "cancel"):
            try:
                client.cancel()
            except Exception:
                pass
        else:
            for attr in ("openai_client", "gemini_client", "anthropic_client"):
                sdk = getattr(client, attr, None)
                if sdk is not None and hasattr(sdk, "close"):
                    try:
                        sdk.close()
                    except Exception:
                        pass

    def cancel(self):
        self.cancel_event.set()
        with self._lock:
            clients = list(self._clients)
        for client in clients:
            self._abort_client(client)


def _get_current_cancel_ctx():
    return getattr(_tls, "cancel_ctx", None)


def _check_cancelled():
    ctx = _get_current_cancel_ctx()
    if ctx is not None and ctx.cancel_event.is_set():
        from llm_engine import RequestCancelledError
        raise RequestCancelledError("Request cancelled")


def _wait_event_cancellable(evt, timeout=30.0):
    """Wait on a threading.Event while waking up promptly if the current request is cancelled."""
    import time
    ctx = _get_current_cancel_ctx()
    if ctx is None:
        evt.wait(timeout=timeout)
        return
    deadline = time.monotonic() + timeout
    while not evt.is_set():
        _check_cancelled()
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        evt.wait(timeout=min(0.1, remaining))
    _check_cancelled()


def _observability_scope(command, active_file=None):
    """Context manager attaching command/session metadata to OpenRouter & LangSmith traces."""
    import contextlib
    try:
        import llm_engine
        ctx_fn = getattr(llm_engine, "observability_context", None)
        if ctx_fn is None:
            return contextlib.nullcontext()
        session_id = None
        get_log_path = getattr(utils, "_get_active_session_log_path", None)
        if callable(get_log_path):
            try:
                log_path = get_log_path(active_file)
                if log_path:
                    session_id = os.path.basename(log_path).replace(".md", "")
            except Exception:
                pass
        return ctx_fn(
            command=command,
            trace_name=f"SC: {command}",
            generation_name=command,
            session_id=session_id,
        )
    except Exception:
        return contextlib.nullcontext()


def _make_llm_client(provider, model_name):
    """Instantiate LLMClient and bind it to the current request's CancellationContext."""
    from llm_engine import LLMClient
    _check_cancelled()
    ctx = _get_current_cancel_ctx()
    cancel_event = ctx.cancel_event if ctx is not None else None
    try:
        client = LLMClient(provider=provider, model_name=model_name, cancel_event=cancel_event)
    except TypeError:
        client = LLMClient(provider=provider, model_name=model_name)
    if ctx is not None:
        ctx.register_client(client)
    return client


def _cancel_active_requests(request_id=None):
    """Cancel matching active daemon request(s). Returns True if at least one matched."""
    with _active_requests_lock:
        targets = [
            ctx for ctx in _active_requests.values()
            if request_id is None or ctx.request_id == request_id
        ]
    for ctx in targets:
        ctx.cancel()
    return len(targets) > 0


def _run_with_parallel_fallback(fallback_fn, fallback_args, work_fn):
    """Run work_fn() concurrently with fallback_fn(*fallback_args) without blocking on fallback if cancelled."""
    import concurrent.futures
    executor = concurrent.futures.ThreadPoolExecutor(max_workers=1)
    fallback_future = executor.submit(fallback_fn, *fallback_args)
    try:
        work_result = work_fn()
        _check_cancelled()
        fallback_result = fallback_future.result()
        return work_result, fallback_result
    finally:
        executor.shutdown(wait=False, cancel_futures=True)

# Dictation state
_dictation_recorder = None
_dictation_thread = None
_dictation_active = False  # guards against race between start/stop during model load
_dictation_muted = False   # skips transcription final output when muted
_dictation_drop_active_recording = False  # drops in-progress recording aborted by Mute
_dictation_session_id = 0  # incremented on each start; prevents stale callbacks
_dictation_stt_meta = {}   # resolved mic/model/language provenance for active dictation
_dictation_utterances_count = 0
_dictation_denoiser = None
_dictation_mic_feeder = None
_dictation_noise_reduction_mode = "concert"

# Performer voice multitrack recording state (taps RealtimeSTT microphone chunks)
_voice_rec_lock = threading.Lock()
_voice_rec_active = False
_voice_rec_dir = ""
_voice_rec_start_epoch = 0.0
_voice_rec_wav = None
_voice_rec_current_take = None
_voice_rec_takes = []
_voice_rec_transcripts = []
_voice_rec_take_seq = 0

# Pre-loaded dictation recorder (created at startup, reused across sessions)
_preloaded_recorder = None
_preloaded_recorder_model = None
_preloaded_recorder_lang = None


def _resolve_model(model_key):
    """Resolve a model key like 'gemini/gemini-3.8-flash' to (provider, model_name)."""
    print(f"[DEBUG _resolve_model] model_key={model_key!r}", flush=True)
    if not model_key:
        return config.CURRENT_LLM_PROVIDER, config.CURRENT_MODEL_NAME
    entry = config.AVAILABLE_MODELS.get(model_key)
    if entry:
        return entry["provider"], entry["model"]
        
    # OpenRouter models: key prefixed with openrouter: or openrouter/
    if model_key.startswith("openrouter:"):
        return "openrouter", model_key[11:]
    if model_key.startswith("openrouter/"):
        return "openrouter", model_key[11:]

    # Fallback: try to split on /
    parts = model_key.split("/", 1)
    if len(parts) == 2:
        return parts[0], parts[1]
    return config.CURRENT_LLM_PROVIDER, config.CURRENT_MODEL_NAME


def _load_system_instruction_file(filepath):
    """Load a system instruction file, returning its contents or empty string."""
    if os.path.exists(filepath):
        with open(filepath, 'r', encoding='utf-8') as f:
            return f.read().strip()
    return ""


DEFAULT_SYS_MSGS_BY_KEY = {
    "append": ["append/system-instruction-incremental-v3.md", "improvements/system-improvements.md"],
    "compose_plan": ["compose/plan-v5.md"],
    "compose_code": ["compose/implement-v3.md", "improvements/system-improvements.md"],
    "custom": ["base/system-instruction.md", "improvements/system-improvements.md"],
    "design_plan": ["design/system-instruction-oneshot-plan-design-v2.md"],
    "design_code": ["design/system-instruction-oneshot-gen-design-v2.md", "improvements/system-improvements.md"],
    "gen_plan": ["base/system-instruction.md", "generate/system-instruction-oneshot-plan.md"],
    "gen_code": ["base/system-instruction.md", "improvements/system-improvements.md", "generate/system-instruction-oneshot-gen.md"],
    "fix": ["fix/system-instruction-fix.md", "improvements/system-improvements.md"],
    "remake": ["base/system-instruction.md", "improvements/system-improvements.md", "remake/system-instruction-remake.md"],
    "learn": ["base/system-instruction.md", "learn/system-instruction-learn.md"],
}


def _get_default_sys_msgs(key):
    """Return configured default system message relative paths for a given key
    (reading sys_msgs_defaults.json if present, otherwise DEFAULT_SYS_MSGS_BY_KEY)."""
    defaults_path = os.path.join(SCRIPT_DIR, "sys_msgs_defaults.json")
    if os.path.exists(defaults_path):
        try:
            with open(defaults_path, "r", encoding="utf-8") as f:
                cfg = json.load(f)
            msgs = cfg.get(key)
            if isinstance(msgs, list) and msgs:
                return list(msgs)
        except Exception:
            pass
    return list(DEFAULT_SYS_MSGS_BY_KEY.get(key, []))


def _build_system_prompt(data, default_key=None):
    """Build a system prompt from an explicit list of system message file paths.
    
    Reads the 'sys_msgs' key from data (a list of relative paths under system_messages/),
    falling back to _get_default_sys_msgs(default_key) if 'sys_msgs' is missing or empty,
    loads each file, and concatenates them with separator markers.
    This replaces the old _get_base_system_instruction() and hidden improvements injection.
    """
    venv_python = os.path.join(SCRIPT_DIR, ".venv", "Scripts", "python.exe")
    if os.path.exists(venv_python):
        sys.executable = venv_python
        sys._base_executable = venv_python
        multiprocessing.set_executable(venv_python)
    sys_msgs = data.get("sys_msgs") or ([] if not default_key else _get_default_sys_msgs(default_key))
    base_dir = os.path.join(SCRIPT_DIR, "system_messages")
    
    blocks = []
    for relative_path in sys_msgs:
        abs_path = os.path.join(base_dir, relative_path)
        if os.path.exists(abs_path):
            try:
                with open(abs_path, 'r', encoding='utf-8') as f:
                    content = f.read().strip()
                    if content:
                        blocks.append(content)
            except Exception as e:
                print(f"Error reading {abs_path}: {e}", flush=True)
    
    return "\n\n=== ADDITIONAL INSTRUCTION ===\n\n".join(blocks)


def _read_scd(filepath):
    """Read current contents of the targeted .scd file.
    If no filepath is given (unsaved doc), returns empty string.
    """
    target = filepath if filepath else None
    if target and os.path.exists(target):
        with open(target, 'r', encoding='utf-8') as f:
            return f.read()
    return ""


def _write_scd(content, filepath, mode='w'):
    """Write or append to the targeted .scd file.
    If filepath is empty (unsaved doc), skip — the C++ IDE handles buffer insertion.
    """
    target = filepath if filepath else None
    if not target: return
    os.makedirs(os.path.dirname(os.path.abspath(target)), exist_ok=True)
    with open(target, mode, encoding='utf-8') as f:
        f.write(content)


def cmd_list_models(data):
    """Return all available models."""
    models = list(config.AVAILABLE_MODELS.keys())
    return {"models": models, "models_info": config.AVAILABLE_MODELS}


def cmd_list_openrouter_models(data):
    """Fetch available models from OpenRouter's API."""
    import urllib.request
    import json as json_mod
    
    if not config.OPENROUTER_API_KEY:
        return {"error": "OPENROUTER_API_KEY not configured", "models": []}
    
    try:
        _check_cancelled()
        req = urllib.request.Request(
            "https://openrouter.ai/api/v1/models",
            headers={"Authorization": f"Bearer {config.OPENROUTER_API_KEY}"}
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = json_mod.loads(resp.read().decode())
        _check_cancelled()
    except Exception as e:
        from llm_engine import RequestCancelledError
        if isinstance(e, RequestCancelledError):
            raise
        return {"error": str(e), "models": []}
    
    import llm_engine as _llm_engine
    zdr_counts = _llm_engine.fetch_openrouter_zdr_model_ids(force_refresh=True)
    models = []
    for m in raw.get("data", []):
        output_modalities = m.get("architecture", {}).get("output_modalities", [])
        if output_modalities and "text" not in output_modalities:
            continue
        if ":batch" in m.get("id", ""):
            continue
            
        pricing = m.get("pricing", {})
        prompt_raw = float(pricing.get("prompt", 0))
        completion_raw = float(pricing.get("completion", 0))
        prompt_price = -1.0 if prompt_raw < 0 else prompt_raw * 1_000_000
        completion_price = -1.0 if completion_raw < 0 else completion_raw * 1_000_000
        
        model_id = m["id"]
        config.PRICING_PER_1M_TOKENS[model_id] = {"in": prompt_price, "out": completion_price}
        config.CONTEXT_WINDOW_SIZES[model_id] = m.get("context_length", 0)
        caps = _llm_engine.extract_openrouter_model_caps(m)
        if zdr_counts is not None:
            zdr_cnt = int(zdr_counts.get(model_id, 0))
            zdr_supported = zdr_cnt > 0
        else:
            zdr_cnt = -1
            zdr_supported = True
        caps["zdr_supported"] = zdr_supported
        caps["zdr_endpoint_count"] = zdr_cnt
        config.OPENROUTER_MODEL_CAPS[model_id] = caps
        
        models.append({
            "id": model_id,
            "name": m.get("name", model_id),
            "context_length": m.get("context_length", 0),
            "price_in": round(prompt_price, 3),
            "price_out": round(completion_price, 3),
            "supports_temperature": caps["supports_temperature"],
            "min_temp": caps["min_temp"],
            "default_temp": caps["default_temp"],
            "max_temp": caps["max_temp"],
            "reasoning_mode": caps["reasoning_mode"],
            "reasoning_mandatory": caps["reasoning_mandatory"],
            "default_enabled": caps["default_enabled"],
            "supported_efforts": caps["supported_efforts"],
            "default_effort": caps["default_effort"],
            "supports_max_tokens": caps["supports_max_tokens"],
            "zdr_supported": zdr_supported,
            "zdr_endpoint_count": zdr_cnt,
        })
    
    return {"models": models}


def _extract_llm_params(data, model_key):
    """Extract (temperature, thinking_budget, thinking_effort) from a command payload."""
    default_temp = config.AVAILABLE_MODELS.get(model_key, {}).get("default_temp", 0.7)
    if "temperature" in data:
        temperature = data["temperature"]  # May be None when model does not support temperature
    else:
        temperature = default_temp
    thinking_budget = data.get("thinking", 0) or 0
    thinking_effort = data.get("thinking_effort")
    return temperature, thinking_budget, thinking_effort


def _build_plan_user_prompt(prompt, mode="generate", include_ending=True, is_cross_append=False, composition_state=""):
    """Construct the complete user prompt + subtext for plan generation."""
    if mode == "design":
        ending_instruction = "The design plan should configure an external synthesize patch."
    elif mode == "compose":
        if is_cross_append:
            ending_instruction = (
                "The composition runs in a shared X-Append session alongside other active instruments on the server. "
                "At the end of the fixed-length timeline, ONLY fade out and stop/clear the specific Pbindefs, Ndefs, and Tdef created within this piece itself. "
                "CRITICAL: NEVER plan global server-wide termination or wipe commands (`Ndef.clear`, `Pbindef.removeAll`, `Pbindef.all`, `Tdef.removeAll`, `Tdef.all`, `ServerTree.removeAll`, `s.freeAll`, `s.quit`), and do NOT silence the rest of the server. Use absolute timestamps throughout."
            )
        else:
            ending_instruction = "The composition MUST include an explicit ending where all Tdefs conclude, all Ndefs are cleared with a long fade, and the server is left silent. Use absolute timestamps throughout."
    else:
        if include_ending:
            ending_instruction = "The composition plan MUST include an explicit ending or 'Outro' where all active instruments and sequences are cleanly faded out and stopped."
        else:
            ending_instruction = "The composition plan MUST NOT include an ending or Outro. The final section must remain actively looping and open-ended so it can be built upon later. Do NOT stop or clear the instruments at the end."

    comp_section = ""
    if is_cross_append or (composition_state and composition_state.strip() and composition_state.strip() != "(Empty)"):
        import sc_state_parser
        compact_state = sc_state_parser.format_state_for_llm(composition_state)
        state_body = compact_state if (compact_state and compact_state != "(Empty)") else "(Empty — this is the first block)"
        comp_section = (
            f"\n\n=== CURRENT COMPOSITION STATE ===\n{state_body}\n"
            f"(Avoid name collisions with existing Ndefs, Pbindefs, SynthDefs, Tdefs, and MIDIdefs; "
            f"reference existing active sources/buses programmatically if the request builds on them.)"
        )

    return f"User Request: {prompt}\n\nTask: Generate a composition plan proportional to the request's length. {ending_instruction}{comp_section}"


def _build_code_user_prompt(prompt, plan, mode="generate", active_file=None, include_ending=True, is_cross_append=False, composition_state=""):
    """Construct the complete user prompt + subtext for code generation from a plan."""
    import sc_state_parser
    raw_file = _read_scd(active_file) if active_file and os.path.exists(active_file) else ""
    if is_cross_append and (not composition_state or composition_state.strip() in ("", "(Empty)")) and raw_file.strip():
        composition_state = sc_state_parser.update_composition_state("(Empty)", raw_file).strip()
    compact_state = sc_state_parser.format_state_for_llm(composition_state)
    has_active_state = bool(compact_state and compact_state != "(Empty)")
    if is_cross_append:
        prev_content = sc_state_parser.extract_compact_recent_code(
            raw_file, has_structured_state=has_active_state, max_chars_with_state=1200, max_chars_without_state=3500
        )
    else:
        prev_content = raw_file[-800:] if raw_file else ""

    if mode == "design":
        if is_cross_append:
            ending_instruction = (
                "\nCRITICAL FOR AUTOMATED EXECUTION: Wrap the ENTIRE executable synthesizer setup "
                "(global config, MIDI setup, s.waitForBoot with SynthDefs, routing, MIDIdefs, and defer GUI creation) "
                "inside a SINGLE outer parenthesis block `( ... )` so it runs atomically in one evaluation. "
                "Do NOT emit an active Step 5 Cleanup block that closes the GUI or frees synths (if you include cleanup code, keep it completely commented out with `//`)."
            )
        else:
            ending_instruction = "\nEnsure the final block is a valid, runnable sequence defining the synthesizer logic properly."
    elif mode == "compose":
        if is_cross_append:
            ending_instruction = (
                "\nCRITICAL FOR X-APPEND SHARED SERVER: This composition runs alongside other active Ndefs, Pbindefs, and Synths on the server. "
                "When the Tdef timeline concludes, ONLY stop/clear the specific named Pbindefs (e.g. `Pbindef(\\mySeq).stop; Pbindef(\\mySeq).clear;`), "
                "specific named Ndefs (e.g. `Ndef(\\myTex).clear(2); Ndef(\\masterMix).clear(2);`), and specific Tdef (`Tdef(\\masterScore).stop;`) created in THIS script. "
                "NEVER call global server-wiping commands (`Ndef.clear`, `Pbindef.removeAll`, `Pbindef.all.do(_.stop)`, `Tdef.removeAll`, `Tdef.all.do(_.stop)`, `ServerTree.removeAll`, `s.freeAll`, or `s.quit`). "
                "Keep `~enableRecording = false;` and wrap the entire script in a SINGLE outer `( ... )` block."
            )
        else:
            ending_instruction = "\nThe Tdef script MUST conclude by stopping all Pbindefs, clearing all Ndefs with a long fade, and leaving the server silent. Include s.makeGui; at the end."
    else:
        if include_ending:
            ending_instruction = "\nEnsure the final block cleanly ends the piece according to the plan."
        else:
            ending_instruction = (
                "\nCRITICAL: Do not clear or free the Ndefs at the end. The generated code MUST remain running indefinitely. "
                + ("Wrap all active Ndef, effect, and Pbindef definitions into a SINGLE outer `( ... )` block." if is_cross_append else "")
            )

    comp_section = ""
    if is_cross_append or has_active_state:
        state_body = compact_state if has_active_state else "(Empty — this is the first block)"
        comp_section = f"\n\n=== CURRENT COMPOSITION STATE ===\n{state_body}"

    plan_section = f"\n\n=== APPROVED COMPOSITION PLAN ===\n{plan}" if plan else ""
    target_display = active_file if active_file else config.OUTPUT_FILE
    return (
        f"Context: Working in '{target_display}'.{comp_section}\n\nPrevious code:\n{prev_content}{plan_section}\n\n"
        f"Request: {prompt}\n"
        f"Output ONLY the valid SuperCollider code block executing the plan. {ending_instruction}"
    )


def cmd_generate_plan(data):
    """Generate a composition plan from a user prompt.
    
    Uses lean system prompt (no RAG, no improvements) since this is a
    planning/structural stage, not code generation.
    """
    prompt = data.get("prompt", "")
    model_key = data.get("model", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    mode = data.get("mode", "generate")
    default_plan_key = f"{mode}_plan" if mode in ("compose", "design") else "gen_plan"
    # Build system prompt from explicit sys_msgs sent by the UI (falling back to mode defaults)
    full_sys = _build_system_prompt(data, default_key=default_plan_key)

    include_ending = data.get("include_ending", True)
    is_cross_append = data.get("is_cross_append", False)
    composition_state = data.get("composition_state", "")
    user_prompt = _build_plan_user_prompt(
        prompt,
        mode=mode,
        include_ending=include_ending,
        is_cross_append=is_cross_append,
        composition_state=composition_state,
    )

    print("Generating composition plan...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    req_timeout = data.get("timeout")
    active_file = data.get("active_file")
    plan_delta_cb = None if is_cross_append else (lambda d: _emit_stream_delta("plan", d))
    reasoning_cb = lambda chars, elapsed: _emit_stage_progress(
        "reasoning",
        f"Thinking... ({chars} chars, {elapsed:.0f}s)",
        chars=chars,
        elapsed_s=round(elapsed, 1),
    )
    obs_cmd = f"cross_append_{mode}_plan" if is_cross_append else "generate_plan"
    with _observability_scope(obs_cmd, active_file=active_file):
        plan, stats_dict = _call_llm_generate(
            client,
            user_prompt,
            full_sys,
            temperature=temperature,
            thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
            on_delta=plan_delta_cb,
            timeout=req_timeout,
            on_reasoning_progress=reasoning_cb,
        )
    
    if not is_cross_append:
        utils.append_to_session_log("generate_plan", full_sys, user_prompt, plan, stats_dict, f"{provider}/{model_name}", active_file=active_file)

    return {
        "plan": plan,
        "last_stats": stats_dict,
        "system_prompt": full_sys,
        "user_prompt": user_prompt,
    }


def cmd_generate_code(data):
    """Generate code from an approved plan."""
    plan = data.get("plan", "")
    prompt = data.get("prompt", "")
    use_kb = data.get("use_kb", False)
    model_key = data.get("model", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    mode = data.get("mode", "generate")
    default_code_key = f"{mode}_code" if mode in ("compose", "design") else "gen_code"
    # Build system prompt from explicit sys_msgs sent by the UI (falling back to mode defaults)
    full_sys = _build_system_prompt(data, default_key=default_code_key)

    # Optionally add RAG context
    if use_kb:
        try:
            print("Searching knowledge base...", flush=True)
            import rag_engine
            code_context = rag_engine.query_index(prompt, sources=["knowledge-base"])
            full_sys += f"\n\n=== Knowledge Base ===\n{code_context}"
        except Exception:
            pass
    _check_cancelled()

    active_file = data.get("active_file")
    include_ending = data.get("include_ending", True)
    is_cross_append = data.get("is_cross_append", False)
    composition_state = data.get("composition_state", "")
    user_prompt = _build_code_user_prompt(
        prompt,
        plan,
        mode=mode,
        active_file=active_file,
        include_ending=include_ending,
        is_cross_append=is_cross_append,
        composition_state=composition_state,
    )

    print("Generating SuperCollider code...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    req_timeout = data.get("timeout")
    reasoning_cb = lambda chars, elapsed: _emit_stage_progress(
        "reasoning",
        f"Thinking... ({chars} chars, {elapsed:.0f}s)",
        chars=chars,
        elapsed_s=round(elapsed, 1),
    )
    obs_cmd = f"cross_append_{mode}" if is_cross_append else "generate_code"
    with _observability_scope(obs_cmd, active_file=active_file):
        code, stats_dict = _call_llm_generate(
            client,
            user_prompt,
            full_sys,
            temperature=temperature,
            thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
            on_delta=lambda d: _emit_stream_delta("code", d),
            timeout=req_timeout,
            on_reasoning_progress=reasoning_cb,
        )

    # NOTE: We do NOT write to the file here. The C++ side (AiAssistWidget)
    # inserts the code into the document via QTextCursor and handles saving.
    # Writing here would cause duplicate code and a race condition with
    # QFileSystemWatcher.

    if not is_cross_append:
        utils.append_to_session_log("generate_code", full_sys, user_prompt, code, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {
        "code": code,
        "last_stats": stats_dict,
        "system_prompt": full_sys,
        "user_prompt": user_prompt,
    }


def cmd_custom_generate(data):
    """Generate code dynamically driven by explicitly selected system messages."""
    prompt = data.get("prompt", "")
    use_kb = data.get("use_kb", False)
    model_key = data.get("model", "")
    sys_msgs = data.get("sys_msgs", [])

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    # Build system prompt from explicit sys_msgs sent by the UI
    full_sys = _build_system_prompt(data)

    # Optionally add RAG context
    if use_kb:
        try:
            print("Searching knowledge base...", flush=True)
            import rag_engine
            code_context = rag_engine.query_index(prompt, sources=["knowledge-base"])
            if full_sys:
                full_sys += f"\n\n=== Knowledge Base ===\n{code_context}"
            else:
                full_sys = f"=== Knowledge Base ===\n{code_context}"
        except Exception:
            pass

    # Previous file content for context
    active_file = data.get("active_file")
    prev_content = _read_scd(active_file)[-800:] if active_file and os.path.exists(active_file) else ""

    target_display = active_file if active_file else config.OUTPUT_FILE
    user_prompt = (
        f"Context: Working in '{target_display}'. Previous code:\n{prev_content}\n\n"
        f"Request: {prompt}\n"
        f"Output ONLY the valid SuperCollider code block executing the prompt."
    )

    print("Generating SuperCollider code...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    with _observability_scope("custom_generate", active_file=active_file):
        code, stats_dict = _call_llm_generate(
            client,
            user_prompt,
            full_sys,
            temperature=temperature,
            thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
            on_delta=lambda d: _emit_stream_delta("code", d),
        )

    # NOTE: We do NOT write to the file here. The C++ side (AiAssistWidget)
    # inserts the code into the document via QTextCursor and handles saving.
    # Writing here would cause duplicate code and a race condition with
    # QFileSystemWatcher.

    utils.append_to_session_log("custom_generate", full_sys if full_sys else "N/A", user_prompt, code, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {"code": code, "last_stats": stats_dict}



_used_failsafe_fingerprints = {}  # state_key -> set[str] of normalized failsafe block hashes
_used_failsafe_lock = threading.Lock()
_dirty_failsafe_fingerprints = {}  # state_key -> set[str] of validation-failed failsafe hashes
_failsafe_section_cache = {}       # mode -> {"path": str, "mtime_ns": int, "size": int, "sections": list[dict]}
_failsafe_section_cache_lock = threading.Lock()
_known_dirty_fp_cache = {}         # mode -> {"path": str, "mtime_ns": int, "size": int, "fps": set[str]}
_dirty_rag_file_lock = threading.Lock()
_last_sent_prompts = {}            # state_key -> last user prompt string sent in this session
_instant_rag_rank_cache = {}       # (mode, prompt_norm, mtime_ns) -> list[int] of ranked section indices


def _failsafe_fingerprint(code: str) -> str:
    """Stable SHA-256 fingerprint for a failsafe block, ignoring dynamic suffixes,
    pre-design cleanup wrappers, comments, and whitespace."""
    if not code or not code.strip():
        return ""
    import hashlib
    import re
    s = code
    # Strip any injected Pre-Design Cleanup closure so wrapped & unwrapped versions match
    s = re.sub(
        r'//\s*\[Pre-Design Cleanup:.*?^\}\.value;\s*$',
        '',
        s,
        flags=re.MULTILINE | re.DOTALL,
    )
    # Normalize dynamic compose failsafe collision tags (_fb12ab)
    s = re.sub(r'_fb[0-9a-fA-F]{4}\b', '_fbTAG', s)
    # Strip line comments and collapse whitespace
    s = re.sub(r'//.*', '', s)
    s = re.sub(r'\s+', ' ', s).strip()
    if not s:
        return ""
    return hashlib.sha256(s.encode("utf-8", errors="ignore")).hexdigest()


def _get_used_failsafes(state_key: str | None) -> set:
    if not state_key:
        return set()
    with _used_failsafe_lock:
        return set(_used_failsafe_fingerprints.get(state_key, ()))


def _mark_failsafe_used(state_key: str | None, code: str) -> None:
    if not state_key or not code or not code.strip():
        return
    fp = _failsafe_fingerprint(code)
    if not fp:
        return
    with _used_failsafe_lock:
        _used_failsafe_fingerprints.setdefault(state_key, set()).add(fp)


def _clear_used_failsafes(state_key: str | None) -> None:
    if not state_key:
        return
    with _used_failsafe_lock:
        _used_failsafe_fingerprints.pop(state_key, None)


def _get_dirty_failsafes(state_key: str | None) -> set:
    if not state_key:
        return set()
    with _used_failsafe_lock:
        return set(_dirty_failsafe_fingerprints.get(state_key, ()))


def _mark_failsafe_dirty(state_key: str | None, fingerprint: str) -> None:
    if not state_key or not fingerprint:
        return
    with _used_failsafe_lock:
        _dirty_failsafe_fingerprints.setdefault(state_key, set()).add(fingerprint)
        _used_failsafe_fingerprints.setdefault(state_key, set()).add(fingerprint)


def _clear_dirty_failsafes(state_key: str | None) -> None:
    if not state_key:
        return
    with _used_failsafe_lock:
        _dirty_failsafe_fingerprints.pop(state_key, None)


def _record_last_sent_prompt(state_key: str | None, prompt: str, prewarm_mode: str | None = None) -> None:
    """Remember the latest user prompt for a session and optionally pre-warm its RAG ranking."""
    cleaned = (prompt or "").strip()
    if not state_key or not cleaned:
        return
    norm_key = _normalize_state_key(state_key)
    with _used_failsafe_lock:
        prev = _last_sent_prompts.get(norm_key, "")
        _last_sent_prompts[norm_key] = cleaned
    if prewarm_mode and cleaned != prev:
        def _bg_prewarm():
            try:
                secs = _load_failsafe_sections_cached(prewarm_mode)
                if secs:
                    _rank_failsafe_sections_for_prompt(cleaned, prewarm_mode, secs)
            except Exception:
                pass
        threading.Thread(target=_bg_prewarm, daemon=True).start()


def _get_last_sent_prompt(state_key: str | None) -> str:
    if not state_key:
        return ""
    norm_key = _normalize_state_key(state_key)
    with _used_failsafe_lock:
        return _last_sent_prompts.get(norm_key, "")


def _rank_failsafe_sections_for_prompt(prompt: str, mode: str, sections: list[dict]) -> list[int]:
    """Return ordered section indices ranked by semantic RAG relevance to `prompt`.

    1. Queries ChromaDB via `rag_engine.get_ranked_failsafe_docs(prompt, mode, k=25)` and maps
       chunks back to cached sections in exact rank order (deduplicating section indices).
    2. Appends any additional lexically relevant sections (token overlap against expanded query
       + header/raw section text) so ranking remains meaningful even if ChromaDB is unavailable
       or returns fewer matches than the KB holds.
    Results are cached per `(mode, prompt_norm, mtime_ns)` so repeat triggers and Validation
    Server retries walk to the next RAG candidate in < 0.1 ms.
    """
    import re
    cleaned = (prompt or "").strip()
    if not cleaned or not sections:
        return []

    with _failsafe_section_cache_lock:
        cache_entry = _failsafe_section_cache.get(mode) or {}
        mtime_ns = cache_entry.get("mtime_ns", 0)
        cache_key = (mode, cleaned.lower(), mtime_ns, len(sections))
        cached_ranks = _instant_rag_rank_cache.get(cache_key)
        if cached_ranks is not None:
            return list(cached_ranks)

    ranked_indices: list[int] = []
    seen_idx: set[int] = set()

    # Step 1: Semantic vector RAG candidates from ChromaDB
    docs = []
    try:
        import rag_engine
        docs = rag_engine.get_ranked_failsafe_docs(cleaned, mode=mode, k=25) or []
    except Exception:
        docs = []

    for doc in docs:
        chunk = (getattr(doc, "page_content", "") or "").strip()
        if not chunk:
            continue
        snippet = chunk[:140]
        matched_idx = -1
        for idx, sec in enumerate(sections):
            raw = sec.get("raw_section", "")
            code = sec.get("code", "")
            if chunk in raw or (snippet and snippet in raw) or (snippet and snippet in code):
                matched_idx = idx
                break
        if matched_idx == -1 and len(chunk) > 40:
            # Fallback: try matching a distinctive middle line of the chunk
            for line in chunk.splitlines():
                ls = line.strip()
                if len(ls) >= 24 and not ls.startswith("//"):
                    for idx, sec in enumerate(sections):
                        if ls in sec.get("raw_section", "") or ls in sec.get("code", ""):
                            matched_idx = idx
                            break
                    if matched_idx != -1:
                        break
        if matched_idx != -1 and matched_idx not in seen_idx:
            seen_idx.add(matched_idx)
            ranked_indices.append(matched_idx)

    # Step 2: Lexical/token relevance fallback for any sections not yet ranked
    expanded_q = cleaned
    try:
        import rag_engine
        expanded_q = rag_engine._expand_ptbr_acoustic_query(cleaned)
    except Exception:
        pass
    stop_words = {
        "the", "and", "for", "with", "that", "this", "from", "into", "uma", "com", "para",
        "que", "por", "como", "mais", "como", "dos", "das", "nos", "nas", "add", "make",
        "create", "play", "sound", "music", "synth", "ndef", "pbindef", "tdef",
    }
    q_tokens = {
        tok for tok in re.findall(r'[a-zA-Z\u00C0-\u017F]{3,}', expanded_q.lower())
        if tok not in stop_words
    }
    if q_tokens:
        scored = []
        for idx, sec in enumerate(sections):
            if idx in seen_idx:
                continue
            hay_header = sec.get("header_preview", "").lower()
            hay_raw = sec.get("raw_section", "").lower()
            score = 0
            for tok in q_tokens:
                if tok in hay_header:
                    score += 3
                elif tok in hay_raw:
                    score += 1
            if score > 0:
                scored.append((score, idx))
        scored.sort(key=lambda x: (-x[0], x[1]))
        for _score, idx in scored:
            seen_idx.add(idx)
            ranked_indices.append(idx)

    with _failsafe_section_cache_lock:
        if len(_instant_rag_rank_cache) >= 64:
            _instant_rag_rank_cache.clear()
        _instant_rag_rank_cache[cache_key] = list(ranked_indices)

    return ranked_indices


def _dirty_rag_dir() -> str:
    import config
    folder = getattr(config, "DIRTY_RAG_FOLDER", "dirty_rag")
    if os.path.isabs(folder):
        return folder
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), folder)


def _pending_dirty_rag_path() -> str:
    return os.path.join(utils.LOGS_DIR, ".pending_dirty_rag_blocks.json")


def _load_known_dirty_fingerprints(mode: str) -> set:
    """Return cached set of fingerprints previously labeled in dirty_rag/dirty-failsafe-<mode>.scd."""
    import re
    dirty_path = os.path.join(_dirty_rag_dir(), f"dirty-failsafe-{mode}.scd")
    if not os.path.exists(dirty_path):
        return set()
    try:
        st = os.stat(dirty_path)
    except OSError:
        return set()
    with _failsafe_section_cache_lock:
        cached = _known_dirty_fp_cache.get(mode)
        if (
            cached
            and cached.get("path") == dirty_path
            and cached.get("mtime_ns") == st.st_mtime_ns
            and cached.get("size") == st.st_size
        ):
            return set(cached["fps"])
    fps = set()
    try:
        with open(dirty_path, "r", encoding="utf-8", errors="ignore") as f:
            content = f.read()
        for m in re.finditer(r'^//\s*Fingerprint:\s*([0-9a-fA-F]{16,64})\s*$', content, flags=re.MULTILINE):
            fps.add(m.group(1).strip())
    except Exception:
        return set()
    with _failsafe_section_cache_lock:
        _known_dirty_fp_cache[mode] = {
            "path": dirty_path,
            "mtime_ns": st.st_mtime_ns,
            "size": st.st_size,
            "fps": fps,
        }
    return set(fps)


def _apply_compose_collision_tag(code: str) -> str:
    """Give a compose failsafe block a fresh collision-safe suffix for additive live playback."""
    import re
    import uuid
    tag = uuid.uuid4().hex[:4]
    code = re.sub(r'\\masterMix\b', rf'\\masterMix_fb{tag}', code)
    code = re.sub(r'\\masterScore\b', rf'\\masterScore_fb{tag}', code)
    code = re.sub(r'~synthBus\b', f'~synthBus_fb{tag}', code)
    return code


def _load_failsafe_sections_cached(mode: str) -> list[dict]:
    """Parse and cache all audible, non-teardown sections from failsafe-<mode>.scd.

    Cached by (path, mtime_ns, size) so instant performance triggers resolve in < 1 ms
    without touching ChromaDB, embeddings, or disk I/O.
    """
    import config
    import re

    if mode not in ("append", "compose", "design", "generate"):
        return []

    file_path = os.path.join(config.CONTEXT_FOLDER, f"failsafe-{mode}.scd")
    if not os.path.exists(file_path):
        return []
    try:
        st = os.stat(file_path)
    except OSError:
        return []

    with _failsafe_section_cache_lock:
        cached = _failsafe_section_cache.get(mode)
        if (
            cached
            and cached.get("path") == file_path
            and cached.get("mtime_ns") == st.st_mtime_ns
            and cached.get("size") == st.st_size
        ):
            return cached["sections"]

    try:
        with open(file_path, "r", encoding="utf-8") as f:
            file_content = f.read()
    except Exception:
        return []

    blocks = []
    stack = []
    start_idx = -1
    for i, char in enumerate(file_content):
        if char == '(':
            if not stack:
                if i == 0 or file_content[i - 1] == '\n':
                    start_idx = i
                    stack.append(i)
            else:
                stack.append(i)
        elif char == ')':
            if stack:
                stack.pop()
                if not stack:
                    blocks.append((start_idx, i))

    if not blocks:
        sections_out = []
    else:
        delimiter_pattern = re.compile(r'^(/{5,}|// ={3,}|// Source:)', re.MULTILINE)
        delimiters = sorted(set([0] + [m.start() for m in delimiter_pattern.finditer(file_content)] + [len(file_content)]))
        sections_out = []
        seen_fps = set()
        for d_idx in range(len(delimiters) - 1):
            sec_start = delimiters[d_idx]
            sec_end = delimiters[d_idx + 1]
            sec_blocks = []
            prev_end = sec_start
            for b_start, b_end in blocks:
                if b_start < sec_start:
                    continue
                if b_start > sec_end:
                    break
                if b_end <= sec_end:
                    preceding_text = file_content[prev_end:b_start].lower()
                    if not any(kw in preceding_text for kw in ["fade", "ending", "stop", "clear"]):
                        sec_blocks.append(file_content[b_start:b_end + 1])
                    prev_end = b_end
            if not sec_blocks:
                continue

            inner_parts = []
            for blk in sec_blocks:
                stripped = blk.strip()
                if stripped.startswith('(') and stripped.endswith(')'):
                    inner_parts.append(stripped[1:-1].strip())
                else:
                    inner_parts.append(stripped)
            consolidated = "(\n" + "\n\n".join(inner_parts) + "\n)"
            try:
                from code_validator import normalize_for_xappend
                consolidated, _ = normalize_for_xappend(consolidated, mode=mode if mode else "compose")
            except Exception:
                pass
            finalized = _finalize_failsafe_code(consolidated, mode, apply_compose_tag=False)
            if not finalized:
                continue
            fp = _failsafe_fingerprint(finalized)
            if not fp or fp in seen_fps:
                continue
            seen_fps.add(fp)

            raw_sec = file_content[sec_start:sec_end].strip()
            header_preview = ""
            for line in raw_sec.splitlines():
                ls = line.strip()
                if ls.startswith("//"):
                    cleaned = ls.lstrip("/= ").strip()
                    if cleaned and not cleaned.lower().startswith("source:"):
                        header_preview = cleaned[:96]
                        break
            if not header_preview:
                header_preview = f"{mode.title()} KB block #{len(sections_out) + 1}"

            sections_out.append({
                "fingerprint": fp,
                "code": finalized,
                "raw_section": raw_sec,
                "header_preview": header_preview,
                "source_file": f"failsafe-{mode}.scd",
                "mode": mode,
                "section_index": len(sections_out),
            })

    with _failsafe_section_cache_lock:
        _failsafe_section_cache[mode] = {
            "path": file_path,
            "mtime_ns": st.st_mtime_ns,
            "size": st.st_size,
            "sections": sections_out,
        }
    return sections_out


def _instant_pick_failsafe_block(
    mode: str,
    state_key: str | None = None,
    prompt: str = "",
    exclude_fingerprints=None,
    skip_known_dirty: bool = True,
) -> dict:
    """Instantly pick an unused block from failsafe-<mode>.scd (zero LLM calls).

    - When a prompt has been sent before (passed explicitly or remembered from the last prompt
      in this session), picks the top-ranked unused RAG candidate for that prompt. If that
      candidate would repeat a previously used or dirty block, automatically walks down to
      the next ranked RAG candidate (2nd, 3rd, ...), and then any remaining unused block in
      that use case.
    - When NO prompt has been sent before, selects randomly among unused blocks.
    - If failsafe-<mode>.scd has no unused blocks remaining and mode != 'append',
      automatically falls back to failsafe-append.scd (also RAG-ranked if a prompt exists).
    - Returns exhausted=True with empty code if no unused blocks remain anywhere.
    """
    import random

    req_mode = (mode or "append").strip().lower()
    if req_mode not in ("append", "compose", "design", "generate"):
        req_mode = "append"

    effective_prompt = (prompt or "").strip()
    if not effective_prompt and state_key:
        effective_prompt = _get_last_sent_prompt(state_key)

    extra_exclude = set(exclude_fingerprints or ())

    def _pick_from(target_mode: str):
        sections = _load_failsafe_sections_cached(target_mode)
        if not sections:
            return None, 0, "none", 0
        known_dirty = _load_known_dirty_fingerprints(target_mode) if skip_known_dirty else set()

        ranked_indices = (
            _rank_failsafe_sections_for_prompt(effective_prompt, target_mode, sections)
            if effective_prompt
            else []
        )

        with _used_failsafe_lock:
            used = _used_failsafe_fingerprints.get(state_key, set()) if state_key else set()
            dirty = _dirty_failsafe_fingerprints.get(state_key, set()) if state_key else set()
            blocked = used | dirty | known_dirty | extra_exclude
            available = [s for s in sections if s["fingerprint"] not in blocked]
            if not available:
                return None, 0, "none", 0

            chosen = None
            strategy = "random_no_prompt"
            rag_rank = 0

            if effective_prompt and ranked_indices:
                for rank_pos, sec_idx in enumerate(ranked_indices, start=1):
                    if 0 <= sec_idx < len(sections):
                        cand = sections[sec_idx]
                        if cand["fingerprint"] not in blocked:
                            chosen = cand
                            strategy = "rag_ranked"
                            rag_rank = rank_pos
                            break

            if chosen is None:
                chosen = random.choice(available)
                strategy = "mode_remaining_random" if effective_prompt else "random_no_prompt"
                rag_rank = 0

            if state_key:
                _used_failsafe_fingerprints.setdefault(state_key, set()).add(chosen["fingerprint"])
            remaining = len(available) - 1

        code_out = chosen["code"]
        if target_mode == "compose":
            code_out = _apply_compose_collision_tag(code_out)
        return (chosen, code_out), remaining, strategy, rag_rank

    picked, rem_primary, strategy, rag_rank = _pick_from(req_mode)
    effective_mode = req_mode
    fell_back_to_append = False

    if picked is None and req_mode != "append":
        picked, rem_append, strategy, rag_rank = _pick_from("append")
        if picked is not None:
            effective_mode = "append"
            fell_back_to_append = True
            rem_primary = rem_append

    if picked is None:
        return {
            "code": "",
            "mode": req_mode,
            "requested_mode": req_mode,
            "effective_mode": req_mode,
            "fell_back_to_append": False,
            "exhausted": True,
            "fingerprint": "",
            "source_file": f"failsafe-{req_mode}.scd",
            "header_preview": "",
            "raw_section": "",
            "section_index": -1,
            "remaining_in_mode": 0,
            "selection_strategy": "exhausted",
            "rag_rank": 0,
            "prompt_used": effective_prompt,
        }

    chosen, code_out = picked
    if effective_mode == "design":
        try:
            from code_validator import (
                _fix_swapped_synth_group_args,
                ensure_design_reopenable_gui,
                namespace_design_synth_env,
            )
            code_out, _ = _fix_swapped_synth_group_args(code_out)
            code_out, _ = namespace_design_synth_env(code_out)
            code_out, _ = ensure_design_reopenable_gui(code_out)
        except Exception:
            pass
        if state_key:
            _design_ran_in_session[state_key] = True

    return {
        "code": code_out,
        "mode": effective_mode,
        "requested_mode": req_mode,
        "effective_mode": effective_mode,
        "fell_back_to_append": fell_back_to_append,
        "exhausted": False,
        "fingerprint": chosen["fingerprint"],
        "source_file": chosen["source_file"],
        "header_preview": chosen["header_preview"],
        "raw_section": chosen["raw_section"],
        "section_index": chosen["section_index"],
        "remaining_in_mode": rem_primary,
        "selection_strategy": strategy,
        "rag_rank": rag_rank,
        "prompt_used": effective_prompt,
    }


def _rag_failsafe_lookup(prompt, *args, **kwargs):
    """Perform a parallel lookup to find the best semantic RAG block for the given mode,
    skipping any failsafe block already applied in the current session."""
    mode = args[0] if args else kwargs.get("mode", "append")
    state_key = kwargs.get("state_key", None)
    exclude_fps = set(kwargs.get("exclude_fingerprints") or ())
    if state_key:
        exclude_fps |= _get_used_failsafes(state_key)
    try:
        import rag_engine
        import config
        import random
        docs = []
        mode_file = None
        if mode in ("append", "generate", "compose", "design"):
            candidate_file = os.path.join(config.CONTEXT_FOLDER, f"failsafe-{mode}.scd")
            if os.path.exists(candidate_file):
                mode_file = candidate_file
                try:
                    mode_retriever = rag_engine.get_retriever(mode_filter=mode)
                    docs = mode_retriever(prompt) or []
                except Exception:
                    docs = []

        if not docs:
            if mode == "design" and not mode_file:
                # Design falls back to _generate_design_subtractive_fallback when no design RAG exists
                return ""
            retriever = rag_engine.get_retriever()
            docs = retriever(prompt)
        if not docs:
            return ""

        def _extract_sections_from_scd(file_content: str) -> list[list[str]]:
            """Parse all delimiter-bounded sections and return each section's active () blocks."""
            blocks = []
            stack = []
            start_idx = -1
            for i, char in enumerate(file_content):
                if char == '(':
                    if not stack:
                        if i == 0 or file_content[i - 1] == '\n':
                            start_idx = i
                            stack.append(i)
                    else:
                        stack.append(i)
                elif char == ')':
                    if stack:
                        stack.pop()
                        if not stack:
                            blocks.append((start_idx, i))

            if not blocks:
                return []

            import re
            delimiter_pattern = re.compile(r'^(/{5,}|// ={3,}|// Source:)', re.MULTILINE)
            delimiters = sorted(set([0] + [m.start() for m in delimiter_pattern.finditer(file_content)] + [len(file_content)]))
            sections = []
            for d_idx in range(len(delimiters) - 1):
                sec_start = delimiters[d_idx]
                sec_end = delimiters[d_idx + 1]
                sec_blocks = []
                for b_start, b_end in blocks:
                    if b_start >= sec_start and b_end <= sec_end:
                        prev_end = sec_start
                        for prev_b_start, prev_b_end in blocks:
                            if prev_b_end < b_start and prev_b_end > prev_end:
                                prev_end = prev_b_end
                        preceding_text = file_content[prev_end:b_start].lower()
                        if not any(kw in preceding_text for kw in ["fade", "ending", "stop", "clear"]):
                            sec_blocks.append(file_content[b_start:b_end + 1])
                if sec_blocks:
                    sections.append(sec_blocks)
            return sections

        def _consolidate_section_blocks(collected_code: list[str]) -> str:
            inner_parts = []
            for block in collected_code:
                stripped = block.strip()
                if stripped.startswith('(') and stripped.endswith(')'):
                    inner_parts.append(stripped[1:-1].strip())
                else:
                    inner_parts.append(stripped)
            consolidated = "(\n" + "\n\n".join(inner_parts) + "\n)"
            try:
                from code_validator import normalize_for_xappend
                consolidated, _ = normalize_for_xappend(consolidated, mode=mode if mode else "compose")
            except Exception:
                pass
            return consolidated

        first_duplicate_fallback = ""
        chunk_matched_in_file = False
        for doc in (docs or []):
            top_chunk = doc.page_content
            filename = doc.metadata.get("filename", "")
            if not filename:
                continue

            file_path = os.path.join(config.CONTEXT_FOLDER, filename)
            if not os.path.exists(file_path):
                continue

            with open(file_path, "r", encoding="utf-8") as f:
                file_content = f.read()

            idx = file_content.find(top_chunk.strip())
            if idx == -1:
                idx = file_content.find(top_chunk.strip()[:100])
                if idx == -1:
                    continue
            chunk_matched_in_file = True

            # 1. Pre-parse all top-level blocks
            blocks = []
            stack = []
            start_idx = -1
            for i, char in enumerate(file_content):
                if char == '(':
                    if not stack:
                        # Only start a top-level block if '(' is at the beginning of a line
                        if i == 0 or file_content[i-1] == '\n':
                            start_idx = i
                            stack.append(i)
                    else:
                        stack.append(i)
                elif char == ')':
                    if stack:
                        stack.pop()
                        if not stack:
                            blocks.append((start_idx, i))

            # Find the block that overlaps with the chunk
            chunk_end = idx + len(top_chunk)
            matched_block_idx = -1
            for i, (b_start, b_end) in enumerate(blocks):
                if b_start <= chunk_end and b_end >= idx:
                    matched_block_idx = i
                    break

            if matched_block_idx == -1:
                continue

            # 2. Find section boundaries
            import re
            delimiter_pattern = re.compile(r'^(/{5,}|// ={3,}|// Source:)', re.MULTILINE)
            delimiters = [m.start() for m in delimiter_pattern.finditer(file_content)]

            section_start = 0
            for pos in reversed(delimiters):
                if pos <= blocks[matched_block_idx][0]:
                    section_start = pos
                    break

            section_end = len(file_content)
            for pos in delimiters:
                if pos > blocks[matched_block_idx][1]:
                    section_end = pos
                    break

            # 3. Collect all blocks in this section, filtering teardowns
            collected_code = []
            for b_start, b_end in blocks:
                if b_start >= section_start and b_end <= section_end:
                    # Check the preceding comment for teardown keywords
                    prev_end = section_start
                    for prev_b_start, prev_b_end in blocks:
                        if prev_b_end < b_start and prev_b_end > prev_end:
                            prev_end = prev_b_end

                    preceding_text = file_content[prev_end:b_start].lower()

                    if not any(kw in preceding_text for kw in ["fade", "ending", "stop", "clear"]):
                        collected_code.append(file_content[b_start:b_end+1])

            if collected_code:
                consolidated = _consolidate_section_blocks(collected_code)
                consolidated = _finalize_failsafe_code(consolidated, mode)
                if consolidated:
                    fp = _failsafe_fingerprint(consolidated)
                    if exclude_fps and fp in exclude_fps:
                        if not first_duplicate_fallback:
                            first_duplicate_fallback = consolidated
                        continue
                    return consolidated

        # Direct file-based fallback: if a retrieved chunk matched inside failsafe-<mode>.scd
        # (e.g. a pure comment header chunk before a block) but did not overlap a top-level `(...)`
        # block, or if the matched section was already used in this session or non-audible,
        # pick a verified unused audible section directly from failsafe-<mode>.scd.
        if mode_file and os.path.exists(mode_file):
            try:
                with open(mode_file, "r", encoding="utf-8") as mf:
                    mode_content = mf.read()
                sections = _extract_sections_from_scd(mode_content)
                if sections:
                    shuffled = list(sections)
                    random.shuffle(shuffled)
                    for chosen in shuffled:
                        consolidated = _finalize_failsafe_code(_consolidate_section_blocks(chosen), mode)
                        if not consolidated:
                            continue
                        fp = _failsafe_fingerprint(consolidated)
                        if exclude_fps and fp in exclude_fps:
                            if not first_duplicate_fallback:
                                first_duplicate_fallback = consolidated
                            continue
                        return consolidated
            except Exception:
                pass

        # If every failsafe section for this mode was already used in this session:
        # - For `design`, return "" so _design_failsafe_lookup generates a fresh randomized subtractive synth.
        # - For other modes, fall back to a previously valid candidate rather than returning empty silence.
        if mode != "design" and first_duplicate_fallback:
            print(f"All failsafe-{mode}.scd sections already used in session; reusing fallback candidate.", flush=True)
            return first_duplicate_fallback

        return ""
    except Exception as e:
        print(f"RAG failsafe lookup error: {e}", flush=True)
        return ""


def _finalize_failsafe_code(consolidated: str, mode: str, apply_compose_tag: bool = True) -> str:
    """Verify a failsafe candidate is audible, non-teardown, and collision-safe for additive live sets."""
    if not consolidated or not consolidated.strip():
        return ""
    import re
    try:
        from code_validator import _scope_global_teardowns_for_xappend, _is_teardown_block
    except Exception:
        _scope_global_teardowns_for_xappend = None
        _is_teardown_block = None

    if _is_teardown_block and _is_teardown_block("", consolidated, mode):
        return ""

    # Must define or play an audible source (never a bare tweak/cleanup/comment block)
    has_source = bool(
        re.search(r'\bNdef\s*\(\s*\\[A-Za-z_]\w*\s*,', consolidated)
        or re.search(r'\bSynthDef\s*\(', consolidated)
        or re.search(r'\.play\b', consolidated)
    )
    if not has_source:
        return ""

    if mode == "design":
        # Design failsafe sections must be self-contained (define SynthDef and not reference undefined ~cc)
        if not re.search(r'\bSynthDef\s*\(', consolidated):
            return ""
        if re.search(r'~cc\s*[\[\.]', consolidated) and not re.search(r'~cc\s*=', consolidated):
            return ""
        return consolidated

    if _scope_global_teardowns_for_xappend:
        try:
            consolidated, _ = _scope_global_teardowns_for_xappend(consolidated)
        except Exception:
            pass

    if mode == "compose" and apply_compose_tag:
        consolidated = _apply_compose_collision_tag(consolidated)

    return consolidated


def _call_rag_failsafe_lookup(prompt, mode="append", state_key=None):
    """Wrapper around _rag_failsafe_lookup that stays compatible with 1-arg test mocks."""
    try:
        return _rag_failsafe_lookup(prompt, mode=mode, state_key=state_key)
    except TypeError:
        try:
            return _rag_failsafe_lookup(prompt, mode=mode)
        except TypeError:
            return _rag_failsafe_lookup(prompt)


def _design_failsafe_lookup(prompt="", state_key=None):
    """Try design-specific failsafe RAG first (excluding blocks already applied in this session),
    falling back to randomized subtractive synth."""
    import config
    design_rag = os.path.join(config.CONTEXT_FOLDER, "failsafe-design.scd")
    if os.path.exists(design_rag):
        effective_prompt = prompt.strip() if (prompt and prompt.strip()) else "multitimbral midi synthesizer"
        try:
            rag_code = _rag_failsafe_lookup(effective_prompt, mode="design", state_key=state_key)
        except TypeError:
            try:
                rag_code = _rag_failsafe_lookup(effective_prompt, mode="design")
            except TypeError:
                rag_code = _rag_failsafe_lookup(effective_prompt)
        if rag_code and rag_code.strip():
            return rag_code
    return _generate_design_subtractive_fallback(prompt)


def _generate_design_subtractive_fallback(prompt=""):
    """Instantiate a single-block runnable subtractive synthesizer with randomized parameters.

    Used as the fallback for the 'design' mode in X-Append when LLM-generated code
    fails validation or execution, and when testing via the 'RAG Design' button.
    """
    import random

    base_freq = round(random.choice([55.0, 65.41, 73.42, 82.41, 98.0, 110.0, 130.81, 146.83]), 2)
    detune = round(random.uniform(0.004, 0.035), 4)
    saw_mix = round(random.uniform(0.35, 0.75), 2)
    pulse_mix = round(1.0 - saw_mix, 2)
    pulse_width = round(random.uniform(0.18, 0.82), 2)
    pwm_rate = round(random.uniform(0.15, 2.8), 2)
    pwm_depth = round(random.uniform(0.05, 0.25), 2)
    sub_amp = round(random.uniform(0.12, 0.38), 2)
    noise_amp = round(random.uniform(0.01, 0.06), 3)

    cutoff = round(random.uniform(420.0, 3600.0), 1)
    rq = round(random.uniform(0.14, 0.58), 2)
    hpf_freq = round(random.uniform(40.0, 180.0), 1)
    filt_env_amt = round(random.uniform(900.0, 4800.0), 1)
    lfo_rate = round(random.uniform(0.12, 3.2), 2)
    lfo_depth = round(random.uniform(120.0, 1100.0), 1)

    atk = round(random.uniform(0.008, 0.22), 3)
    dec = round(random.uniform(0.15, 0.65), 2)
    sus = round(random.uniform(0.35, 0.8), 2)
    rls = round(random.uniform(0.25, 1.4), 2)

    pan_pos = round(random.uniform(-0.35, 0.35), 2)
    amp = round(random.uniform(0.22, 0.38), 2)
    delay_wet = round(random.uniform(0.1, 0.35), 2)
    delay_time = round(random.choice([0.125, 0.1875, 0.25, 0.375]), 4)
    verb_wet = round(random.uniform(0.15, 0.45), 2)
    verb_room = round(random.uniform(0.45, 0.85), 2)

    scale_choices = [
        "[0, 2, 3, 5, 7, 8, 10]",   # natural minor
        "[0, 2, 4, 7, 9]",          # major pentatonic
        "[0, 3, 5, 7, 10]",         # minor pentatonic
        "[0, 2, 3, 7, 8]",          # hirajoshi
        "[0, 1, 4, 5, 7, 8, 10]",   # phrygian dominant
    ]
    chosen_scale = random.choice(scale_choices)
    chosen_durs = random.choice([
        "Pseq([0.25, 0.25, 0.5, 0.25, 0.75], inf)",
        "Pwrand([0.125, 0.25, 0.5, 1.0], [0.2, 0.45, 0.25, 0.1], inf)",
        "Pseq([0.5, 0.25, 0.25, 0.5, 0.5], inf)",
    ])

    code = f"""(
// --- DESIGN FALLBACK: RANDOMIZED SUBTRACTIVE SYNTHESIZER ---
Ndef(\\subtractiveDesign).fadeTime = 1.5;
Ndef(\\subtractiveDesign, {{
    |freq={base_freq}, detune={detune}, sawMix={saw_mix}, pulseMix={pulse_mix},
     pw={pulse_width}, pwmRate={pwm_rate}, pwmDepth={pwm_depth},
     subAmp={sub_amp}, noiseAmp={noise_amp},
     cutoff={cutoff}, rq={rq}, hpf={hpf_freq},
     filtEnvAmt={filt_env_amt}, lfoRate={lfo_rate}, lfoDepth={lfo_depth},
     atk={atk}, dec={dec}, sus={sus}, rls={rls},
     pan=({pan_pos}), amp={amp}, t_trig=1|
    var env, filtEnv, freqs, pwm, sawSig, pulseSig, subSig, noiseSig, sig, dynCutoff;

    env = EnvGen.ar(Env([0, 1, sus, 0], [atk, dec, rls], \\sin), t_trig);
    filtEnv = EnvGen.ar(Env.perc(atk.max(0.005), (dec + rls).clip(0.1, 2.5)), t_trig);

    freqs = freq * [1 - detune, 1, 1 + detune];
    pwm = (pw + (SinOsc.kr(pwmRate) * pwmDepth)).clip(0.08, 0.92);

    sawSig = Splay.ar(Saw.ar(freqs));
    pulseSig = Splay.ar(Pulse.ar(freqs, pwm));
    subSig = SinOsc.ar(freq * 0.5) * subAmp;
    noiseSig = PinkNoise.ar * noiseAmp;

    sig = (sawSig * sawMix) + (pulseSig * pulseMix) + subSig + noiseSig;

    dynCutoff = (cutoff + (filtEnv * filtEnvAmt) + (SinOsc.kr(lfoRate) * lfoDepth)).clip(60, 18000);
    sig = RLPF.ar(sig, dynCutoff, rq.clip(0.08, 0.95));
    sig = HPF.ar(sig, hpf.clip(20, 2000));
    sig = (sig * 1.4).tanh;

    sig = Balance2.ar(sig[0], sig[1], pan) * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.85);
}}).play;

Ndef(\\subtractiveDesign)[10] = \\filter -> {{ |in|
    CombL.ar(in, 0.5, {delay_time}, 1.6);
}};
Ndef(\\subtractiveDesign).set(\\wet10, {delay_wet});

Ndef(\\subtractiveDesign)[11] = \\filter -> {{ |in|
    FreeVerb2.ar(in[0], in[1], 1.0, {verb_room}, 0.35);
}};
Ndef(\\subtractiveDesign).set(\\wet11, {verb_wet});

Pbindef(\\subtractiveDesignSeq,
    \\dur, {chosen_durs},
    \\freq, ({base_freq} * (2 ** (Prand({chosen_scale}, inf) / 12))),
    \\t_trig, 1
);
Ndef(\\subtractiveDesign)[1] = \\set -> Pbindef(\\subtractiveDesignSeq);

// Live MIDI control (Dropdown preference -> loopMIDI -> BeatStep Pro -> any external hardware MIDI)
if(MIDIClient.initialized.not) {{ MIDIClient.init(verbose: false) }};
if(~scPreferredMidiOmni == true) {{
    MIDIIn.connectAll(false);
    ~myInDevice = MIDIClient.sources.first;
    ~myUid = nil;
    "Design Fallback MIDI connected to: All MIDI Controllers (Omni)".postln;
}} {{
    ~myInDevice = if(~scPreferredMidiUid.notNil) {{
        MIDIClient.sources.detect {{ |src| src.uid == ~scPreferredMidiUid }}
    }} ?? {{
        if(~scPreferredMidiLabel.notNil and: {{ ~scPreferredMidiLabel.asString.size > 0 }}) {{
            var pref = ~scPreferredMidiLabel.asString.toLower;
            MIDIClient.sources.detect {{ |src|
                (src.device.asString ++ " " ++ src.name.asString).toLower.contains(pref)
            }}
        }}
    }} ?? {{
        MIDIClient.sources.detect {{ |src|
            var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("loopmidi")
        }}
    }} ?? {{
        MIDIClient.sources.detect {{ |src|
            var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("beatstep") and: {{ label.contains("midiin2").not }} and: {{ label.contains("midiin 2").not }}
        }}
    }} ?? {{
        MIDIClient.sources.detect {{ |src|
            var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("bmt").not
                and: {{ label.contains("bome").not }}
                and: {{ label.contains("midiin2").not }}
                and: {{ label.contains("midiin 2").not }}
                and: {{ label.contains("microsoft gs").not }}
                and: {{ label.contains("wavetable").not }}
                and: {{ label.contains("midi through").not }}
                and: {{ label.contains("iac ").not }}
        }}
    }} ?? {{
        MIDIClient.sources.first
    }};
    if(~myInDevice.notNil) {{
        MIDIIn.connect(0, ~myInDevice);
        ~myUid = ~myInDevice.uid;
        ("Design Fallback MIDI connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
    }} {{
        ~myUid = nil;
    }};
}};
MIDIdef.noteOn(\\subtractiveDesignMidiOn, {{ |vel, noteNum|
    Pbindef(\\subtractiveDesignSeq).stop;
    Ndef(\\subtractiveDesign).set(\\freq, noteNum.midicps, \\amp, vel.linlin(1, 127, 0.12, 0.42), \\t_trig, 1);
}}, srcID: ~myUid);
MIDIdef.cc(\\subtractiveDesignMidiCC, {{ |val, num|
    if((num == 1) or: {{ num == 74 }}) {{
        Ndef(\\subtractiveDesign).set(\\cutoff, val.linexp(0, 127, 120, 14000));
    }};
}}, srcID: ~myUid);
)"""
    return code


def _lookup_design_fallback(prompt=""):
    """Lookup semantic RAG design synthesizer, falling back to randomized subtractive synth."""
    code = _rag_failsafe_lookup(prompt, mode="design")
    if not code:
        code = _generate_design_subtractive_fallback(prompt)
    return code


def _merge_stats(stats1, stats2):
    """Merge two stats_dict objects cleanly across multi-stage pipelines (e.g. plan + code)."""
    if not stats1:
        return stats2 or {}
    if not stats2:
        return stats1 or {}

    additive_keys = {
        "in_tokens", "out_tokens", "total_tokens",
        "reasoning_tokens", "cached_tokens", "cache_write_tokens",
        "time_s", "cost", "prompt_cost", "completion_cost",
        "energy_kwh", "gwp_kg", "adpe_kg", "pe_mj", "wcf_l", "wcf_m3",
    }
    or_bool_keys = {"cost_fb", "context_fb", "eco_fb"}

    merged = {}
    for key in set(list(stats1.keys()) + list(stats2.keys())):
        v1 = stats1.get(key)
        v2 = stats2.get(key)
        if key in or_bool_keys:
            merged[key] = bool(v1) or bool(v2)
        elif key in additive_keys:
            n1 = 0 if isinstance(v1, bool) or not isinstance(v1, (int, float)) else v1
            n2 = 0 if isinstance(v2, bool) or not isinstance(v2, (int, float)) else v2
            merged[key] = n1 + n2
        elif key == "impact_ranges" and isinstance(v1, dict) and isinstance(v2, dict):
            ranges = {}
            for rk in set(list(v1.keys()) + list(v2.keys())):
                r1, r2 = v1.get(rk), v2.get(rk)
                if isinstance(r1, dict) and isinstance(r2, dict):
                    ranges[rk] = {
                        "min": float(r1.get("min", 0.0)) + float(r2.get("min", 0.0)),
                        "max": float(r1.get("max", 0.0)) + float(r2.get("max", 0.0)),
                    }
                else:
                    ranges[rk] = r2 if r2 is not None else r1
            merged[key] = ranges
        elif key == "eco_warnings":
            combined = list(v1 or []) + [w for w in (v2 or []) if w not in (v1 or [])]
            if combined:
                merged[key] = combined
        else:
            merged[key] = v2 if key in stats2 else v1

    ctx_limit = merged.get("context_limit", 0) or 0
    total_tok = (merged.get("in_tokens", 0) or 0) + (merged.get("out_tokens", 0) or 0)
    if ctx_limit > 0:
        merged["context_usage_pct"] = round((total_tok / ctx_limit) * 100.0, 2)
    return merged

def cmd_append(data):
    """Append a new block to the composition (incremental mode)."""
    prompt = data.get("prompt", "")
    model_key = data.get("model", "")
    active_file = data.get("active_file", "")

    # Use a stable cache key even for unsaved documents (empty active_file).
    # Without this, the empty string is falsy and all state lookups/waits are skipped.
    state_key = _normalize_state_key(active_file)
    _record_last_sent_prompt(state_key, prompt, prewarm_mode="append")

    # Wait for any in-flight background state update from a previous block
    # to complete before reading the composition state. This prevents the race
    # condition where block N+1 starts before block N's state update finishes.
    if state_key in _composition_state_events:
        evt = _composition_state_events[state_key]
        if not evt.is_set():
            print("Waiting for previous composition state update...", flush=True)
            _wait_event_cancellable(evt, timeout=30)

    # Use daemon's cached composition state if available, otherwise fall back to C++ state
    with _composition_state_lock:
        if state_key in _composition_states:
            composition_state = _composition_states[state_key]
        else:
            composition_state = data.get("composition_state", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    # Build system prompt from explicit sys_msgs sent by the UI (falling back to append default)
    full_sys = _build_system_prompt(data, default_key="append")

    # RAG context (only if KB toggle is enabled)
    use_kb = data.get("use_kb", True)
    if use_kb:
        try:
            print("Searching knowledge base...", flush=True)
            import rag_engine
            code_context = rag_engine.query_index(prompt, sources=["knowledge-base"])
            full_sys += f"\n\n=== Knowledge Base ===\n{code_context}"
        except Exception:
            pass
    _check_cancelled()

    # Build user prompt with token-optimized composition context + compact recent code
    import sc_state_parser
    raw_file = _read_scd(active_file) if active_file else ""
    if (not composition_state or composition_state.strip() in ("", "(Empty)")) and raw_file.strip():
        composition_state = sc_state_parser.update_composition_state("(Empty)", raw_file).strip()
    _pre_turn_composition_states[state_key] = composition_state

    compact_state = sc_state_parser.format_state_for_llm(composition_state)
    has_active_state = bool(compact_state and compact_state != "(Empty)")
    comp_section = (
        f"\n\n=== CURRENT COMPOSITION STATE ===\n{compact_state}"
        if has_active_state
        else "\n\n=== CURRENT COMPOSITION STATE ===\n(Empty — this is the first block)"
    )

    prev_content = (
        sc_state_parser.extract_compact_recent_code(
            raw_file, has_structured_state=has_active_state, max_chars_with_state=1200, max_chars_without_state=3500
        )
        if raw_file
        else ""
    )
    prev_section = f"\n\n=== PREVIOUS CODE ===\n{prev_content}" if prev_content else ""

    user_prompt = (
        f"User Request: {prompt}\n"
        f"{comp_section}"
        f"{prev_section}\n\n"
        f"Generate ONLY the SuperCollider code for this single block. "
        f"Do NOT repeat any existing instruments or sequences."
    )

    print(f"Generating next block... (including {len(prev_content)} chars of previous code context)", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)

    def _run_append_generate():
        with _observability_scope("append", active_file=active_file):
            return _call_llm_generate(
                client,
                user_prompt,
                full_sys,
                temperature=temperature,
                thinking_budget=thinking_budget,
                thinking_effort=thinking_effort,
                on_delta=lambda d: _emit_stream_delta("code", d),
            )

    (code, stats_dict), rag_fallback = _run_with_parallel_fallback(
        _call_rag_failsafe_lookup,
        (prompt, "append", state_key),
        _run_append_generate,
    )

    validator_fixes = []
    if code and code.strip():
        # Validate and normalize for shared-server live X-Append (scopes destructive teardowns & wraps blocks)
        try:
            from code_validator import normalize_for_xappend
            code, fix_log = normalize_for_xappend(code, mode="append")
            validator_fixes = list(fix_log)
            if fix_log:
                print(f"Code validator applied fixes: {fix_log}", flush=True)
        except Exception as e:
            print(f"Code validator failed: {e}", flush=True)

    if not code or not code.strip():
        print(f"WARNING: LLM returned empty code for prompt: '{prompt[:100]}'", flush=True)
        print(f"  model={model_key}", flush=True)
        print(f"  user_prompt length={len(user_prompt)}, sys_prompt length={len(full_sys)}", flush=True)

    # NOTE: We do NOT write to the file here. The C++ side (AiAssistWidget)
    # inserts the code into the document via QTextCursor and handles saving.
    # Writing here would cause duplicate code and a race condition with
    # QFileSystemWatcher that breaks the auto-execute flow.

    updated_state = composition_state
    patch_state_json = {}
    if code and code.strip():
        try:
            import sc_state_parser
            with _composition_state_lock:
                # Merge onto the LATEST live state (not the pre-LLM snapshot) so concurrent
                # Fast RAG / parallel-lane blocks evaluated during LLM generation are never wiped.
                latest_state = _composition_states.get(state_key, composition_state)
                updated_state = sc_state_parser.update_composition_state(latest_state, code).strip()
                _composition_states[state_key] = updated_state
            patch_state_json = sc_state_parser.get_patch_state_json(updated_state)
        except Exception as e:
            print(f"Composition state update failed: {e}", flush=True)

    done_evt = threading.Event()
    done_evt.set()
    _composition_state_events[state_key] = done_evt

    utils.append_to_session_log("append", full_sys, user_prompt, code, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {
        "code": code,
        "last_stats": stats_dict,
        "rag_fallback": rag_fallback,
        "design_cleanup_applied": False,
        "validator_fixes": validator_fixes,
        "composition_state": updated_state,
        "new_composition_state": updated_state,
        "patch_state_json": patch_state_json,
    }


LEAN_XAPPEND_SYS_MSGS = {
    "compose": ["xappend_lean/compose-lean-v1.md"],
    "design": ["xappend_lean/design-lean-v1.md"],
    "generate": ["xappend_lean/generate-lean-v1.md"],
}

XAPPEND_MODES = ("append", "compose", "design", "generate")

_JEV_XAPPEND_INSTRUCTIONS = (
    "Classify the user prompt into the best SuperCollider X-Append use case. "
    "Consider both explicit musical/technical instructions and implicit poetic, narrative, or descriptive prompts."
)

_JEV_XAPPEND_CRITERIA = {
    "append": (
        "Incremental edit or small single addition to an ALREADY RUNNING SuperCollider composition "
        "(e.g., adding one drum/bass/pad layer, adding or adjusting reverb/delay/filter effects on existing instruments, "
        "tweaking parameters like tempo/cutoff/volume, muting/fading out a layer or ending the piece, "
        "or modifying all active layers when composition state is non-empty). "
        "Do NOT choose append when the user asks for a full multi-layer piece from scratch, a timeline composition, or a MIDI synthesizer."
    ),
    "generate": (
        "Open-ended, continuously running multi-layer live-coding soundscape, ambient texture, or rhythmic groove "
        "(built from looping Ndef/Pbindef layers that play indefinitely without a fixed timeline or ending). "
        "Also best for static environmental/atmospheric descriptions, encyclopedia facts, or spatial scenes without a chronological narrative arc or playable MIDI instrument."
    ),
    "compose": (
        "Fixed-timeline musical composition or structured multi-movement piece with chronological progression, "
        "dramatic arc, cues, transitions, specified duration, or an explicit beginning, climax, and ending (Tdef score). "
        "Also best for stories, chronicles, multi-stage narratives, incident timelines, or sequential poems with temporal development."
    ),
    "design": (
        "Playable MIDI synthesizer or interactive software instrument with SynthDefs, MIDI note/CC bindings, "
        "keyboard zones, envelopes, character FX, and a GUI window with sliders/knobs. "
        "Choose this when the user asks to design, build, or play a synth, instrument, keyboard patch, or sound-sculpture with interactive controls."
    ),
}


_jev_http_lock = threading.Lock()
_jev_http_client = None
_jev_http_client_cls = None


def _acquire_jev_http_client(httpx_mod, timeout):
    """Reuse a keep-alive httpx.Client for OpenRouter Decisions API to avoid per-call TLS handshakes."""
    global _jev_http_client, _jev_http_client_cls
    client_cls = httpx_mod.Client
    with _jev_http_lock:
        if _jev_http_client is not None and _jev_http_client_cls is client_cls:
            if not getattr(_jev_http_client, "is_closed", False):
                return _jev_http_client
        _jev_http_client = client_cls(timeout=timeout)
        _jev_http_client_cls = client_cls
        return _jev_http_client


def _reset_jev_http_client(target=None):
    """Close and clear the shared keep-alive client (used on cancellation or socket errors)."""
    global _jev_http_client, _jev_http_client_cls
    with _jev_http_lock:
        client = target if target is not None else _jev_http_client
        if target is None or target is _jev_http_client:
            _jev_http_client = None
            _jev_http_client_cls = None
    if client is not None and hasattr(client, "close"):
        try:
            client.close()
        except Exception:
            pass


class _CancellableHttpxClient:
    """Wraps an httpx.Client so daemon CancellationContext.cancel() aborts in-flight HTTP calls."""

    def __init__(self, http_client, cancel_event=None):
        self._http_client = http_client
        self._cancel_event = cancel_event

    def cancel(self):
        if self._cancel_event is not None:
            self._cancel_event.set()
        _reset_jev_http_client(self._http_client)


def _read_shared_composition_state(active_file, fallback_state=""):
    """Read cached composition state, waiting cleanly on any in-flight update."""
    state_key = _normalize_state_key(active_file)
    if state_key in _composition_state_events:
        evt = _composition_state_events[state_key]
        if not evt.is_set():
            print("Waiting for previous composition state update...", flush=True)
            _wait_event_cancellable(evt, timeout=30)

    with _composition_state_lock:
        if state_key in _composition_states:
            return _composition_states[state_key]
    return fallback_state


def classify_xappend_mode_with_jev(
    prompt,
    composition_state="",
    active_file="",
    fallback_mode="append",
    model=None,
    timeout=15.0,
    max_retries=1,
):
    """Classify an X-Append prompt into ('generate', 'design', 'compose', 'append') using Jev via OpenRouter."""
    import llm_engine
    from llm_engine import RequestCancelledError

    if fallback_mode not in XAPPEND_MODES:
        fallback_mode = "append"

    clean_prompt = (prompt or "").strip()
    if not clean_prompt:
        return {
            "mode": fallback_mode,
            "probabilities": {m: (1.0 if m == fallback_mode else 0.0) for m in XAPPEND_MODES},
            "confidence": 0.0,
            "model": model or getattr(config, "JEV_DECISION_MODEL", "~typesafe/jev-latest"),
            "openrouter_id": None,
            "time_s": 0.0,
            "cost": 0.0,
            "in_tokens": 0,
            "out_tokens": 0,
            "energy_kwh": 0.0,
            "gwp_kg": 0.0,
            "jev_stats": {},
            "fallback": True,
            "jev_error": "Empty prompt",
        }

    api_key = getattr(config, "OPENROUTER_API_KEY", None)
    if not api_key:
        raise ValueError("OpenRouter API key missing. Configure OPENROUTER_API_KEY via API Keys.")

    jev_model = model or getattr(config, "JEV_DECISION_MODEL", "~typesafe/jev-latest")
    decisions_url = getattr(config, "OPENROUTER_DECISIONS_URL", "https://openrouter.ai/api/alpha/decisions")

    comp_clean = (composition_state or "").strip()
    has_active = bool(comp_clean and comp_clean != "(Empty)")
    if has_active:
        try:
            import sc_state_parser
            formatted = sc_state_parser.format_state_for_llm(comp_clean)
            comp_summary = (formatted or comp_clean)[:1200]
        except Exception:
            comp_summary = comp_clean[:1200]
    else:
        comp_summary = "(Empty)"

    zdr_enforced = bool(getattr(config, "OPENROUTER_STRICT_ZDR", True))
    payload = {
        "model": jev_model,
        "state": {
            "user_prompt": clean_prompt,
            "has_active_composition": has_active,
            "current_composition_state": comp_summary,
        },
        "questions": {
            "use_case": {
                "type": "choice",
                "instructions": _JEV_XAPPEND_INSTRUCTIONS,
                "criteria": _JEV_XAPPEND_CRITERIA,
            }
        },
    }
    if zdr_enforced:
        payload["provider"] = {
            "data_collection": "deny",
            "zdr": True,
            "allow_fallbacks": bool(getattr(config, "OPENROUTER_ZDR_ALLOW_FALLBACKS", False)),
        }
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json",
        "HTTP-Referer": "https://github.com/brugazoni/supercollider-AI-assist",
        "X-Title": "SuperCollider AI Assist",
    }

    _check_cancelled()
    ctx = _get_current_cancel_ctx()
    cancel_event = ctx.cancel_event if ctx is not None else None

    import httpx

    t0 = time.monotonic()
    last_exc = None
    res_json = None

    with _observability_scope("classify_xappend_mode", active_file=active_file):
        for attempt in range(max_retries + 1):
            _check_cancelled()
            http_client = _acquire_jev_http_client(httpx, timeout)
            is_real_client = type(http_client).__module__.startswith("httpx")
            wrapper = _CancellableHttpxClient(http_client, cancel_event=cancel_event)
            if ctx is not None:
                ctx.register_client(wrapper)
            try:
                resp = http_client.post(decisions_url, headers=headers, json=payload)
                if cancel_event is not None and cancel_event.is_set():
                    raise RequestCancelledError("Request cancelled")
                if resp.status_code >= 500 and attempt < max_retries:
                    last_exc = RuntimeError(f"OpenRouter HTTP {resp.status_code}: {resp.text[:200]}")
                    continue
                if resp.status_code >= 400:
                    raise RuntimeError(f"OpenRouter HTTP {resp.status_code}: {resp.text[:300]}")
                res_json = resp.json()
                break
            except RequestCancelledError:
                raise
            except Exception as exc:
                _reset_jev_http_client(http_client)
                if cancel_event is not None and cancel_event.is_set():
                    raise RequestCancelledError("Request cancelled") from exc
                last_exc = exc
                if attempt >= max_retries:
                    raise
            finally:
                # Close mocked/fake clients (unit tests), keep real keep-alive pool warm
                if not is_real_client:
                    _reset_jev_http_client(http_client)

    if res_json is None:
        raise RuntimeError(f"Jev classification failed: {last_exc}")

    elapsed = round(time.monotonic() - t0, 3)
    answer = (res_json.get("answers") or {}).get("use_case") or {}
    raw_probs = answer.get("probabilities") or {}

    probs = {}
    for m in XAPPEND_MODES:
        try:
            probs[m] = round(float(raw_probs.get(m, 0.0) or 0.0), 4)
        except (TypeError, ValueError):
            probs[m] = 0.0

    raw_choice = str(answer.get("choice") or "").strip().lower()
    if raw_choice in XAPPEND_MODES:
        chosen_mode = raw_choice
    elif any(v > 0.0 for v in probs.values()):
        chosen_mode = max(XAPPEND_MODES, key=lambda m: probs[m])
    else:
        chosen_mode = fallback_mode

    try:
        confidence = round(float(answer.get("confidence", probs.get(chosen_mode, 0.0)) or 0.0), 4)
    except (TypeError, ValueError):
        confidence = probs.get(chosen_mode, 0.0)

    usage = res_json.get("usage") or {}
    in_tok = int(usage.get("input_tokens", usage.get("prompt_tokens", 0)) or 0)
    out_tok = int(usage.get("output_tokens", usage.get("completion_tokens", 0)) or 0)
    total_tok = in_tok + out_tok
    raw_cost = usage.get("cost")
    cost_details = usage.get("cost_details") or {}
    prompt_cost = cost_details.get("upstream_inference_prompt_cost")
    completion_cost = cost_details.get("upstream_inference_completions_cost")
    cost_fb = False
    if raw_cost is not None:
        cost = float(raw_cost)
        cost_source = "openrouter_api"
    else:
        pricing = config.PRICING_PER_1M_TOKENS.get(jev_model, {"in": 0.042, "out": 0.0})
        prompt_cost = (in_tok / 1_000_000.0) * pricing["in"]
        completion_cost = (out_tok / 1_000_000.0) * pricing["out"]
        cost = prompt_cost + completion_cost
        cost_source = "config_pricing_fallback"
        cost_fb = True

    resolved_model = res_json.get("model") or jev_model
    openrouter_id = res_json.get("id")
    upstream_provider = res_json.get("provider") or "TypeSafe"
    is_byok = usage.get("is_byok")

    ctx_limit = int(
        config.CONTEXT_WINDOW_SIZES.get(resolved_model)
        or config.CONTEXT_WINDOW_SIZES.get(jev_model, 1000000)
    )
    ctx_pct = round((total_tok / ctx_limit) * 100.0, 4) if ctx_limit > 0 else 0.0

    # Compute EcoLogits / environmental impacts consistently with LLMClient
    (
        impact_data,
        impact_ranges,
        environmental_flag,
        eco_source,
        eco_model,
        eco_warnings,
        eco_fb,
    ) = llm_engine._compute_ecologits_impacts(
        "openrouter",
        resolved_model,
        in_tok,
        out_tok,
        elapsed,
        None,
    )

    stats_dict = {
        "in_tokens": in_tok,
        "out_tokens": out_tok,
        "total_tokens": total_tok,
        "time_s": elapsed,
        "cost": round(cost, 8),
        "cost_fb": cost_fb,
        "cost_source": cost_source,
        "context_limit": ctx_limit,
        "context_fb": False,
        "context_usage_pct": ctx_pct,
        "environmental_estimated_flag": environmental_flag,
        "eco_fb": eco_fb,
        "eco_source": eco_source,
        "temperature": 0.0,
        "provider": "openrouter",
        "model_name": resolved_model,
        "upstream_provider": upstream_provider,
        **impact_data,
    }
    if prompt_cost is not None:
        stats_dict["prompt_cost"] = round(float(prompt_cost), 8)
    if completion_cost is not None:
        stats_dict["completion_cost"] = round(float(completion_cost), 8)
    if openrouter_id:
        stats_dict["openrouter_id"] = openrouter_id
    if is_byok is not None:
        stats_dict["is_byok"] = bool(is_byok)
    if eco_model:
        stats_dict["eco_model"] = eco_model
    if eco_warnings:
        stats_dict["eco_warnings"] = eco_warnings
    if impact_ranges:
        stats_dict["impact_ranges"] = impact_ranges

    try:
        from langsmith import run_helpers
        rt = run_helpers.get_current_run_tree()
        if rt:
            rt.set(
                usage_metadata={
                    "input_tokens": in_tok,
                    "output_tokens": out_tok,
                    "total_tokens": total_tok,
                    "total_cost": float(stats_dict["cost"]),
                },
                metadata={
                    "provider": "openrouter",
                    "model_name": resolved_model,
                    "jev_choice": chosen_mode,
                    "jev_confidence": confidence,
                    "cost_usd": stats_dict["cost"],
                    "cost_source": cost_source,
                    "energy_kwh": stats_dict.get("energy_kwh", 0.0),
                    "gwp_kg": stats_dict.get("gwp_kg", 0.0),
                    "eco_source": eco_source,
                    "eco_fb": eco_fb,
                    "openrouter_id": openrouter_id,
                    "zdr_enforced": zdr_enforced,
                },
            )
    except Exception:
        pass

    try:
        utils.append_to_session_log(
            "classify_xappend_mode",
            json.dumps({"instructions": _JEV_XAPPEND_INSTRUCTIONS, "criteria": _JEV_XAPPEND_CRITERIA}, ensure_ascii=False),
            json.dumps(payload["state"], ensure_ascii=False),
            json.dumps({"mode": chosen_mode, "confidence": confidence, "probabilities": probs}, ensure_ascii=False),
            stats_dict,
            f"openrouter/{resolved_model}",
            active_file=active_file,
        )
    except Exception as log_err:
        print(f"Jev session log warning: {log_err}", flush=True)

    return {
        "mode": chosen_mode,
        "probabilities": probs,
        "confidence": confidence,
        "model": resolved_model,
        "openrouter_id": openrouter_id,
        "time_s": elapsed,
        "cost": round(cost, 8),
        "in_tokens": in_tok,
        "out_tokens": out_tok,
        "energy_kwh": float(stats_dict.get("energy_kwh", 0.0) or 0.0),
        "gwp_kg": float(stats_dict.get("gwp_kg", 0.0) or 0.0),
        "jev_stats": stats_dict,
        "fallback": False,
    }


def cmd_classify_xappend_mode(data):
    """Daemon command: classify an X-Append prompt via Jev (~typesafe/jev-latest on OpenRouter)."""
    from llm_engine import RequestCancelledError

    prompt = data.get("prompt", "")
    active_file = data.get("active_file", "")
    _record_last_sent_prompt(active_file if active_file else "__unsaved__", prompt)
    fallback_mode = data.get("fallback_mode", "append")
    if fallback_mode not in XAPPEND_MODES:
        fallback_mode = "append"
    jev_model = data.get("jev_model") or getattr(config, "JEV_DECISION_MODEL", "~typesafe/jev-latest")

    composition_state = _read_shared_composition_state(
        active_file, fallback_state=data.get("composition_state", "")
    )

    try:
        print(f"Classifying X-Append prompt with Jev ({jev_model})...", flush=True)
        res = classify_xappend_mode_with_jev(
            prompt=prompt,
            composition_state=composition_state,
            active_file=active_file,
            fallback_mode=fallback_mode,
            model=jev_model,
        )
        print(
            f"Jev chose '{res['mode']}' (conf={res['confidence']:.2f}, {res['time_s']:.2f}s)",
            flush=True,
        )
        return res
    except RequestCancelledError:
        raise
    except Exception as exc:
        print(f"Jev classification fallback -> '{fallback_mode}': {exc}", flush=True)
        return {
            "mode": fallback_mode,
            "probabilities": {m: (1.0 if m == fallback_mode else 0.0) for m in XAPPEND_MODES},
            "confidence": 0.0,
            "model": jev_model,
            "openrouter_id": None,
            "time_s": 0.0,
            "cost": 0.0,
            "in_tokens": 0,
            "out_tokens": 0,
            "fallback": True,
            "jev_error": str(exc),
        }


def cmd_cross_append(data):
    """Cross-Append: route voice transcription or prompt through the selected mode's pipeline.
    
    Supports two workflows for compose/design/generate:
      - Standard (default, lean_prompt=False): two-stage plan→code pipeline using original tab prompts.
      - Lean Prompt (optional, lean_prompt=True): single-step leaned-out prompt (like append mode),
        completely independent of the original two-step prompts and other tabs.
    When `auto_switch=True` is passed directly, Jev classifies the prompt into
    ('generate', 'design', 'compose', 'append') before routing.
    All modes update the shared composition state for cross-mode awareness.
    """
    initial_mode = data.get("mode", "append")
    mode = initial_mode
    active_file = data.get("active_file", "")
    state_key = _normalize_state_key(active_file)
    _record_last_sent_prompt(state_key, data.get("prompt", ""), prewarm_mode=mode if mode in ("append", "compose", "design", "generate") else None)

    # Read shared composition state upfront for BOTH Jev auto-switch and generation
    composition_state = _read_shared_composition_state(
        active_file, fallback_state=data.get("composition_state", "")
    )

    jev_classification = None
    if bool(data.get("auto_switch", False)):
        jev_classification = cmd_classify_xappend_mode({
            "prompt": data.get("prompt", ""),
            "active_file": active_file,
            "composition_state": composition_state,
            "fallback_mode": initial_mode if initial_mode in XAPPEND_MODES else "append",
            "jev_model": data.get("jev_model"),
        })
        mode = jev_classification.get("mode", initial_mode)
        if mode != initial_mode:
            data = dict(data)
            per_mode = data.get("per_mode_sys_msgs") or {}
            mode_cfg = per_mode.get(mode) if isinstance(per_mode, dict) else None
            if isinstance(mode_cfg, dict):
                if mode == "append":
                    data["sys_msgs"] = mode_cfg.get("sys_msgs")
                else:
                    data["plan_sys_msgs"] = mode_cfg.get("plan_sys_msgs")
                    data["code_sys_msgs"] = mode_cfg.get("code_sys_msgs")
            else:
                data.pop("sys_msgs", None)
                data.pop("plan_sys_msgs", None)
                data.pop("code_sys_msgs", None)
            if mode == "compose":
                data.setdefault("include_ending", True)

    if mode == "append":
        # Delegate directly — cmd_append already handles state tracking
        result = cmd_append(data)
        if jev_classification is not None and isinstance(result, dict):
            result["resolved_mode"] = mode
            result["jev_classification"] = jev_classification
            jev_stats = jev_classification.get("jev_stats")
            if jev_stats and isinstance(result.get("last_stats"), dict):
                result["last_stats"] = _merge_stats(jev_stats, result["last_stats"])
        return result

    lean_prompt = bool(data.get("lean_prompt", False))
    prompt = data.get("prompt", "")
    model_key = data.get("model", "")
    provider, model_name = _resolve_model(model_key)

    import concurrent.futures

    if lean_prompt and mode in LEAN_XAPPEND_SYS_MSGS:
        # --- Single-Step Lean Prompt Pipeline (modeled on cmd_append) ---

        print(f"Loading AI models for lean {mode}...", flush=True)
        client = _make_llm_client(provider, model_name)

        lean_msgs = data.get("lean_sys_msgs") or LEAN_XAPPEND_SYS_MSGS[mode]
        full_sys = _build_system_prompt({"sys_msgs": lean_msgs})

        use_kb = data.get("use_kb", True)
        if use_kb:
            try:
                print("Searching knowledge base...", flush=True)
                import rag_engine
                code_context = rag_engine.query_index(prompt, sources=["knowledge-base"])
                full_sys += f"\n\n=== Knowledge Base ===\n{code_context}"
            except Exception:
                pass
        _check_cancelled()

        import sc_state_parser
        raw_file = _read_scd(active_file) if active_file else ""
        if (not composition_state or composition_state.strip() in ("", "(Empty)")) and raw_file.strip():
            composition_state = sc_state_parser.update_composition_state("(Empty)", raw_file).strip()
        _pre_turn_composition_states[state_key] = composition_state

        compact_state = sc_state_parser.format_state_for_llm(composition_state)
        has_active_state = bool(compact_state and compact_state != "(Empty)")
        comp_section = (
            f"\n\n=== CURRENT COMPOSITION STATE ===\n{compact_state}"
            if has_active_state
            else "\n\n=== CURRENT COMPOSITION STATE ===\n(Empty — this is the first block)"
        )
        prev_content = (
            sc_state_parser.extract_compact_recent_code(
                raw_file, has_structured_state=has_active_state, max_chars_with_state=1200, max_chars_without_state=3500
            )
            if raw_file
            else ""
        )
        prev_section = f"\n\n=== PREVIOUS CODE ===\n{prev_content}" if prev_content else ""

        if mode == "compose":
            mode_directive = (
                "Generate ONLY the single-block (...) fixed-timeline SuperCollider piece "
                "(with \\safetyLimiter and Tdef(\\masterScore) concluding by stopping/clearing ONLY the specific named Pbindefs, Ndefs, and Tdef defined in this block; "
                "NEVER call Ndef.clear, Pbindef.removeAll, Pbindef.all, Tdef.removeAll, Tdef.all, ServerTree.removeAll, s.freeAll, or s.quit)."
            )
        elif mode == "design":
            mode_directive = (
                "Generate ONLY the single-block (...) playable multitimbral MIDI + Paginated-GUI "
                "SuperCollider synthesizer (with hardware MIDI fallback and no active cleanup block)."
            )
        else:
            mode_directive = (
                "Generate ONLY the single-block (...) continuously running JITLib Ndef + Pbindef "
                "SuperCollider soundscape (do NOT stop or clear active instruments at the end)."
            )

        user_prompt = (
            f"User Request: {prompt}"
            f"{comp_section}"
            f"{prev_section}\n\n"
            f"{mode_directive}"
        )

        temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)

        print(f"Generating single-step lean {mode} block...", flush=True)
        fallback_fn = _design_failsafe_lookup if mode == "design" else _call_rag_failsafe_lookup
        fallback_args = (prompt, state_key) if mode == "design" else (prompt, mode, state_key)

        def _run_lean_generate():
            try:
                _emit_stage_progress("code_start", f"Generating {mode} ({model_name})...")
                default_lean_timeout = 150.0 if mode == "design" else 90.0
                lean_timeout = data.get("code_timeout", default_lean_timeout)
                reasoning_cb = lambda chars, elapsed: _emit_stage_progress(
                    "reasoning",
                    f"Thinking ({mode})... ({chars} chars, {elapsed:.0f}s)",
                    chars=chars,
                    elapsed_s=round(elapsed, 1),
                )
                with _observability_scope(f"cross_append_{mode}_lean", active_file=active_file):
                    return _call_llm_generate(
                        client,
                        user_prompt,
                        full_sys,
                        temperature=temperature,
                        thinking_budget=thinking_budget,
                        thinking_effort=thinking_effort,
                        on_delta=lambda d: _emit_stream_delta("code", d),
                        timeout=lean_timeout,
                        on_reasoning_progress=reasoning_cb,
                    )
            except Exception as e:
                from llm_engine import RequestCancelledError
                if isinstance(e, RequestCancelledError):
                    raise
                print(f"Error in lean {mode} generate: {e}", flush=True)
                err_code = f"// Error in lean {mode} generation: {e}\n"
                err_stats = {"error": str(e), "cost": 0.0, "time_s": 0.0, "in_tokens": 0, "out_tokens": 0}
                return err_code, err_stats

        (code, code_stats), rag_fallback = _run_with_parallel_fallback(
            fallback_fn, fallback_args, _run_lean_generate
        )

        plan = ""
        plan_stats = {}
        log_tag = f"cross_append_{mode}_lean"
        log_sys = full_sys
        log_user = user_prompt
    else:
        # --- Standard Two-Stage Plan→Code Pipeline ---
        _pre_turn_composition_states[state_key] = composition_state
        default_plan_key = f"{mode}_plan" if mode in ("compose", "design") else "gen_plan"
        default_code_key = f"{mode}_code" if mode in ("compose", "design") else "gen_code"
        plan_sys_msgs = data.get("plan_sys_msgs") or _get_default_sys_msgs(default_plan_key)
        code_sys_msgs = data.get("code_sys_msgs") or _get_default_sys_msgs(default_code_key)

        fallback_fn = _design_failsafe_lookup if mode == "design" else _call_rag_failsafe_lookup
        fallback_args = (prompt, state_key) if mode == "design" else (prompt, mode, state_key)
        plan_prov, plan_model_name = _resolve_model(model_key)

        def _run_two_stage():
            # --- Stage 1: Generate Plan ---
            _emit_stage_progress("plan_start", f"Stage 1/2: Planning {mode} ({plan_model_name})...")
            plan_data = dict(data)
            plan_data["sys_msgs"] = plan_sys_msgs
            plan_data["mode"] = mode
            plan_data["is_cross_append"] = True
            plan_data["composition_state"] = composition_state
            plan_data["timeout"] = data.get("plan_timeout", 75.0)
            if mode == "generate":
                plan_data["include_ending"] = False

            plan_result = cmd_generate_plan(plan_data)
            stg_plan = plan_result.get("plan", "")
            stg_plan_stats = plan_result.get("last_stats", {})
            plan_sys = plan_result.get("system_prompt") or _build_system_prompt(
                {"sys_msgs": plan_sys_msgs}, default_key=default_plan_key
            )
            plan_user = plan_result.get("user_prompt") or _build_plan_user_prompt(
                prompt,
                mode=mode,
                include_ending=plan_data.get("include_ending", True),
                is_cross_append=True,
                composition_state=composition_state,
            )

            # Log the plan separately for observability
            utils.append_to_session_log(
                f"cross_append_{mode}_plan",
                plan_sys,
                plan_user,
                stg_plan,
                stg_plan_stats,
                f"{provider}/{model_name}",
                active_file=active_file
            )

            plan_err = stg_plan_stats.get("error") if isinstance(stg_plan_stats, dict) else None
            if plan_err or not stg_plan or not stg_plan.strip() or stg_plan.lstrip().startswith("// API error:"):
                err_desc = plan_err or "empty plan"
                _emit_stage_progress("plan_error", f"Stage 1/2 failed: {err_desc} -> applying fallback")
                short_stats = {"error": str(err_desc), "cost": 0.0, "time_s": 0.0, "in_tokens": 0, "out_tokens": 0}
                return stg_plan, stg_plan_stats, {"code": "", "last_stats": short_stats}, dict(data)

            _emit_stage_progress(
                "plan_done",
                f"Stage 1/2: Plan ready ({len(stg_plan)} chars, {stg_plan_stats.get('time_s', 0):.1f}s) -> Stage 2/2: Generating {mode} code...",
                plan_chars=len(stg_plan),
                plan_time_s=stg_plan_stats.get("time_s", 0),
            )

            # --- Stage 2: Generate Code from Plan ---
            _check_cancelled()
            code_data = dict(data)
            code_data["sys_msgs"] = code_sys_msgs
            code_data["plan"] = stg_plan
            code_data["prompt"] = prompt
            code_data["mode"] = mode
            code_data["is_cross_append"] = True
            code_data["composition_state"] = composition_state
            default_code_timeout = 150.0 if mode == "design" else 110.0
            code_data["timeout"] = data.get("code_timeout", default_code_timeout)
            if mode == "generate":
                code_data["include_ending"] = False

            stg_code_result = cmd_generate_code(code_data)
            return stg_plan, stg_plan_stats, stg_code_result, code_data

        (plan, plan_stats, code_result, code_data), rag_fallback = _run_with_parallel_fallback(
            fallback_fn, fallback_args, _run_two_stage
        )
        code = code_result.get("code", "")
        code_stats = code_result.get("last_stats", {})

        log_tag = f"cross_append_{mode}"
        log_sys = code_result.get("system_prompt") or _build_system_prompt(
            {"sys_msgs": code_sys_msgs}, default_key=default_code_key
        )
        log_user = code_result.get("user_prompt") or _build_code_user_prompt(
            prompt,
            plan,
            mode=mode,
            active_file=active_file,
            include_ending=code_data.get("include_ending", True),
            is_cross_append=True,
            composition_state=composition_state,
        )

    # Validate, fix, and normalize into a single outer (...) block for automated evaluation.
    # Multiple Design synths now coexist independently in ScPerfMixer; only inject
    # destructive pre-design cleanup if the caller explicitly requests it.
    had_previous_design = bool(
        data.get("cleanup_previous_design", False)
    ) if mode == "design" else False
    design_cleanup_applied = False
    validator_fixes = []
    is_api_err_code = bool(
        code and (
            code.lstrip().startswith("// API error:")
            or code.lstrip().startswith("// Error in lean")
        )
    )

    if code and code.strip() and not is_api_err_code:
        try:
            from code_validator import normalize_for_xappend, prepend_design_cleanup
            code, fix_log = normalize_for_xappend(
                code,
                mode=mode,
                cleanup_previous_design=had_previous_design,
            )
            validator_fixes = list(fix_log)
            if mode == "design":
                design_cleanup_applied = had_previous_design
                if had_previous_design and rag_fallback:
                    rag_fallback, _ = prepend_design_cleanup(rag_fallback)
                _design_ran_in_session[state_key] = True
            if fix_log:
                print(f"Cross-append validator/normalizer ({mode}) applied: {fix_log}", flush=True)
        except Exception as e:
            print(f"Cross-append validator/normalizer ({mode}) failed: {e}", flush=True)

    # Log the code generation
    utils.append_to_session_log(
        log_tag,
        log_sys,
        log_user,
        code,
        code_stats,
        f"{provider}/{model_name}",
        active_file=active_file
    )
    
    # Update composition state synchronously (<5ms deterministic parse)
    updated_state = composition_state
    patch_state_json = {}
    if code and code.strip() and not is_api_err_code:
        try:
            import sc_state_parser
            with _composition_state_lock:
                # Merge onto the LATEST live state (not the pre-LLM snapshot) so concurrent
                # Fast RAG / parallel-lane blocks evaluated during LLM generation are never wiped.
                latest_state = _composition_states.get(state_key, composition_state)
                updated_state = sc_state_parser.update_composition_state(latest_state, code).strip()
                _composition_states[state_key] = updated_state
            patch_state_json = sc_state_parser.get_patch_state_json(updated_state)
            print(f"Cross-append state update complete for {state_key} (mode={mode})", flush=True)
        except Exception as e:
            print(f"Cross-append state update failed: {e}", flush=True)
    
    # Merge stats from classification (if auto_switch) + plan + code stages
    merged_stats = _merge_stats(plan_stats, code_stats)
    if jev_classification is not None:
        jev_stats = jev_classification.get("jev_stats")
        if jev_stats:
            merged_stats = _merge_stats(jev_stats, merged_stats)

    res = {
        "code": code,
        "plan": plan,
        "last_stats": merged_stats,
        "rag_fallback": rag_fallback,
        "design_cleanup_applied": design_cleanup_applied,
        "validator_fixes": validator_fixes,
        "composition_state": updated_state,
        "new_composition_state": updated_state,
        "patch_state_json": patch_state_json,
    }
    if jev_classification is not None:
        res["resolved_mode"] = mode
        res["jev_classification"] = jev_classification
    return res


def cmd_rag_lookup(data):
    """Fallback-only lookup (no LLM call) used by the X-Append validation "RAG" buttons.

    - For append / compose / generate: runs semantic RAG lookup (_rag_failsafe_lookup).
    - For design: tries design RAG first, then instantiates the randomized subtractive synth fallback.
    """
    prompt = data.get("prompt", "")
    mode = data.get("mode", "append")
    active_file = data.get("active_file", "")
    state_key = active_file if active_file else "__unsaved__"

    if mode == "design":
        print(f"Design fallback lookup (RAG or randomized subtractive synth): {prompt[:100]}", flush=True)
        try:
            code = _design_failsafe_lookup(prompt, state_key=state_key)
        except TypeError:
            code = _design_failsafe_lookup(prompt)
        # Failsafes must preserve any currently active Design synth & its sequencing
        # unless the caller explicitly requests `cleanup_previous_design=True`.
        should_cleanup = bool(data.get("cleanup_previous_design", False))
        if code and code.strip() and should_cleanup:
            try:
                from code_validator import prepend_design_cleanup
                code, _ = prepend_design_cleanup(code)
            except Exception:
                pass
        if code and code.strip():
            _mark_failsafe_used(state_key, code)
            _design_ran_in_session[state_key] = True
        return {"code": code, "mode": mode}
    if not prompt.strip():
        return {"code": "", "mode": mode}
    print(f"RAG validation lookup (mode={mode}): {prompt[:100]}", flush=True)
    code = _rag_failsafe_lookup(prompt, mode=mode, state_key=state_key)
    if code and code.strip():
        _mark_failsafe_used(state_key, code)
    return {"code": code, "mode": mode}


def cmd_instant_rag_pick(data):
    """Instant performance trigger: pick the top unused RAG candidate for the last prompt
    from failsafe-<mode>.scd (walking to the next ranked candidate if repeated/dirty,
    random if no prompt has been sent yet, and falling back to failsafe-append.scd if exhausted)."""
    mode = data.get("mode", "append")
    prompt = data.get("prompt", "")
    active_file = data.get("active_file", "")
    state_key = _normalize_state_key(active_file)
    _record_last_sent_prompt(state_key, prompt)
    exclude_fps = data.get("exclude_fingerprints") or []
    skip_known_dirty = bool(data.get("skip_known_dirty", True))
    return _instant_pick_failsafe_block(
        mode=mode,
        state_key=state_key,
        prompt=prompt,
        exclude_fingerprints=exclude_fps,
        skip_known_dirty=skip_known_dirty,
    )


def cmd_record_dirty_rag(data):
    """Record a failsafe RAG block that failed Validation Server checks during live performance
    so the user can choose at shutdown whether to label it in the separate Dirty RAG."""
    active_file = data.get("active_file", "")
    state_key = active_file if active_file else "__unsaved__"
    mode = (data.get("mode") or data.get("effective_mode") or "append").strip().lower()
    if mode not in ("append", "compose", "design", "generate"):
        mode = "append"
    requested_mode = (data.get("requested_mode") or mode).strip().lower()
    code = data.get("code", "")
    raw_section = data.get("raw_section", "")
    fp = (data.get("fingerprint") or "").strip()
    if not fp and code.strip():
        fp = _failsafe_fingerprint(code)
    if not fp:
        return {"status": "ignored", "reason": "empty_block"}

    _mark_failsafe_dirty(state_key, fp)

    entry = {
        "fingerprint": fp,
        "mode": mode,
        "requested_mode": requested_mode,
        "source_file": data.get("source_file") or f"failsafe-{mode}.scd",
        "header_preview": (data.get("header_preview") or f"{mode.title()} KB block").strip()[:120],
        "error": (data.get("error") or "Validation Server error").strip()[:500],
        "code": code,
        "raw_section": raw_section,
        "char_count": len(code),
        "timestamp": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "active_file": os.path.basename(active_file) if active_file else "",
    }

    pending_path = _pending_dirty_rag_path()
    os.makedirs(os.path.dirname(pending_path), exist_ok=True)
    duplicate = False
    total_count = 0
    with _dirty_rag_file_lock:
        pending = []
        if os.path.exists(pending_path):
            try:
                with open(pending_path, "r", encoding="utf-8") as f:
                    loaded = json.load(f)
                if isinstance(loaded, list):
                    pending = loaded
            except Exception:
                pending = []
        existing_fps = {item.get("fingerprint", "") for item in pending if isinstance(item, dict)}
        if fp in existing_fps:
            duplicate = True
        else:
            pending.append(entry)
            with open(pending_path, "w", encoding="utf-8") as f:
                json.dump(pending, f, indent=2, ensure_ascii=False)
        total_count = len(pending)

    return {
        "status": "duplicate" if duplicate else "recorded",
        "fingerprint": fp,
        "mode": mode,
        "pending_dirty_count": total_count,
    }


def cmd_reset_composition_state(data):
    """Reset composition state from scratch using a specific block (failsafe fallback).

    When `preserve_design` is True (and `reset_design_tracker` is not True), any active
    Design synthesizer state (MIDIdefs, groups, GUI, Design-owned SynthDefs/buses, and
    subtractiveDesign sequencer) is carried forward intact so failsafes do not remove
    running Design synthesizers or their sequencing.
    """
    code = data.get("code", "")
    active_file = data.get("active_file", "")
    mode = data.get("mode", "")
    reset_design_tracker = bool(data.get("reset_design_tracker", False))
    preserve_design = bool(data.get("preserve_design", False)) and not reset_design_tracker
    # When a Design failsafe runs on X-Append, the IDE does NOT clear non-design Ndefs/Pbindefs/Tdefs
    # (nor existing Design synths under multi-Design coexistence) on the server — so preserve all
    # existing voices and merge the new block on top unless `replace_design=True` is explicitly set.
    preserve_non_design = bool(
        data.get("preserve_non_design", mode == "design" and preserve_design)
    ) and not reset_design_tracker
    replace_design = bool(data.get("replace_design", False))
    state_key = _normalize_state_key(active_file)

    if reset_design_tracker or not code.strip():
        _clear_used_failsafes(state_key)
    else:
        _mark_failsafe_used(state_key, code)

    new_state = "(Empty)"
    patch_state_json = {}
    try:
        import sc_state_parser
        with _composition_state_lock:
            prev_state_str = _composition_states.get(state_key, "")
            if not prev_state_str or prev_state_str.strip() in ("", "(Empty)"):
                fallback_cpp_state = data.get("composition_state", "")
                if fallback_cpp_state and fallback_cpp_state.strip() not in ("", "(Empty)"):
                    prev_state_str = fallback_cpp_state
            prev_design_ran = bool(_design_ran_in_session.get(state_key, False))

            base_state = ""
            if prev_state_str and prev_state_str.strip() not in ("", "(Empty)"):
                prev_dict = sc_state_parser.parse_state_to_dict(prev_state_str)
                if preserve_non_design and (mode != "design" or not replace_design):
                    # Additive failsafe / Fast RAG on a live set: nothing was cleared on the server,
                    # keep ALL state (including any running Design synths for multi-Design coexistence)
                    # and merge the new block on top.
                    base_state = prev_dict
                elif preserve_non_design:
                    # Explicit replace_design=True: keep non-design voices, replace prior Design synth.
                    base_state = sc_state_parser.clear_design_from_patch_state(prev_dict)
                elif preserve_design:
                    prev_design = prev_dict.get("design", {})
                    if prev_design.get("active", False) or prev_design_ran:
                        preserved_dict = sc_state_parser._empty_patch_state()
                        preserved_dict["design"] = prev_design
                        for sdef in prev_design.get("synthdefs", []):
                            if sdef in prev_dict.get("synthdefs", {}):
                                preserved_dict["synthdefs"][sdef] = prev_dict["synthdefs"][sdef]
                        for bvar in prev_design.get("buses", []):
                            if bvar not in preserved_dict["buses"]:
                                preserved_dict["buses"].append(bvar)
                        if "subtractiveDesign" in prev_dict.get("ndefs", {}):
                            preserved_dict["ndefs"]["subtractiveDesign"] = prev_dict["ndefs"]["subtractiveDesign"]
                        if "subtractiveDesignSeq" in prev_dict.get("pbindefs", {}):
                            preserved_dict["pbindefs"]["subtractiveDesignSeq"] = prev_dict["pbindefs"]["subtractiveDesignSeq"]
                        base_state = preserved_dict

            new_state = sc_state_parser.update_composition_state(base_state, code).strip()
            _composition_states[state_key] = new_state
            # Also fold additive Fast RAG blocks into _pre_turn_composition_states so an in-flight
            # Auto-Fix repair cannot accidentally roll back a Fast RAG block that ran concurrently.
            if code.strip() and preserve_non_design and state_key in _pre_turn_composition_states:
                _pre_turn_composition_states[state_key] = sc_state_parser.update_composition_state(
                    _pre_turn_composition_states[state_key], code
                ).strip()
            patch_state_json = sc_state_parser.get_patch_state_json(new_state)
            if reset_design_tracker:
                _design_ran_in_session[state_key] = False
            else:
                _design_ran_in_session[state_key] = bool(
                    mode == "design"
                    or patch_state_json.get("design", {}).get("active", False)
                    or (preserve_design and prev_design_ran)
                )
        print(
            f"Composition state reset for {state_key} "
            f"(design_active={_design_ran_in_session[state_key]}, "
            f"preserve_design={preserve_design}, preserve_non_design={preserve_non_design})",
            flush=True,
        )
    except Exception as e:
        print(f"Composition state reset failed: {e}", flush=True)

    return {
        "status": "ok",
        "composition_state": new_state,
        "new_composition_state": new_state,
        "patch_state_json": patch_state_json,
    }


def cmd_clear_design_state(data):
    """Clear only the Design synthesizer state from the active session (e.g. when cleared from the Performance Mixer UI)."""
    active_file = data.get("active_file", "")
    state_key = _normalize_state_key(active_file)
    _design_ran_in_session[state_key] = False

    patch_state_json = {}
    with _composition_state_lock:
        new_state = _composition_states.get(state_key, "(Empty)")
        try:
            import sc_state_parser
            state_dict = sc_state_parser.parse_state_to_dict(new_state)
            state_dict = sc_state_parser.clear_design_from_patch_state(state_dict)
            new_state = sc_state_parser.format_patch_state(state_dict, include_json=True).strip()
            _composition_states[state_key] = new_state
            patch_state_json = sc_state_parser.get_patch_state_json(new_state)
            print(f"Cleared Design synthesizer state for {state_key}", flush=True)
        except Exception as e:
            print(f"Clear Design state failed: {e}", flush=True)

    return {
        "type": "design_state_cleared",
        "status": "ok",
        "composition_state": new_state,
        "new_composition_state": new_state,
        "patch_state_json": patch_state_json,
    }


def cmd_fix(data):
    """Fix a code block using its stack trace."""
    block = data.get("block", "")
    error = data.get("error", "")
    model_key = data.get("model", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    # Build system prompt from explicit sys_msgs sent by the UI (falling back to fix default)
    full_sys = _build_system_prompt(data, default_key="fix")

    user_prompt = (
        f"CODE BLOCK:\n{block}\n\n"
        f"ERROR / STACK TRACE:\n{error}\n\n"
        f"Fix the code. Return ONLY the corrected code block."
    )

    print("Analyzing trace and generating fix...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    is_cross_append = bool(data.get("is_cross_append", False))
    lean_prompt = bool(data.get("lean_prompt", False))
    orig_prompt = data.get("prompt", "")
    active_file = data.get("active_file")
    state_key = active_file if active_file else "__unsaved__"
    fix_delta_cb = (lambda d: _emit_stream_delta("code", d)) if is_cross_append else None
    with _observability_scope("fix", active_file=active_file):
        code, stats_dict = _call_llm_generate(
            client,
            user_prompt,
            full_sys,
            temperature=temperature,
            thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
            on_delta=fix_delta_cb,
        )
    fix_mode = data.get("mode", "append" if is_cross_append else "fix")
    validator_fixes = []
    if code and code.strip():
        try:
            if is_cross_append:
                from code_validator import normalize_for_xappend, DESIGN_PRE_CLEANUP_MARKER
                had_prev_design = (
                    bool(data.get("cleanup_previous_design", False))
                    or (fix_mode == "design" and DESIGN_PRE_CLEANUP_MARKER in block)
                )
                code, fix_log = normalize_for_xappend(
                    code,
                    mode=fix_mode,
                    cleanup_previous_design=had_prev_design,
                )
                validator_fixes = list(fix_log)
                if fix_log:
                    print(f"Auto-fix validator/normalizer ({fix_mode}) applied: {fix_log}", flush=True)
            else:
                from code_validator import validate_and_fix
                code, fix_log = validate_and_fix(code)
                validator_fixes = list(fix_log)
                if fix_log:
                    print(f"Fix validator applied: {fix_log}", flush=True)
        except Exception as e:
            print(f"Fix validator failed: {e}", flush=True)

    # Recompute composition state when Auto-Fix repairs an X-Append block so the JSON state
    # reflects the repaired code instead of the initial broken block.
    state_key = _normalize_state_key(active_file)
    patch_state_json = {}
    with _composition_state_lock:
        updated_state = _composition_states.get(state_key, "(Empty)")
        if code and code.strip() and (is_cross_append or state_key in _composition_states):
            try:
                import sc_state_parser
                base_state = _pre_turn_composition_states.get(state_key, "")
                updated_state = sc_state_parser.update_composition_state(base_state, code).strip()
                _composition_states[state_key] = updated_state
                patch_state_json = sc_state_parser.get_patch_state_json(updated_state)
            except Exception as e:
                print(f"Composition state update after fix failed: {e}", flush=True)

    print("Queueing learnings for system improvements & lean prompts...", flush=True)
    # Queue the mistake/error/fix for background processing on IDE shutdown
    os.makedirs(utils.LOGS_DIR, exist_ok=True)
    pending_fixes_path = os.path.join(utils.LOGS_DIR, ".pending_fixes.json")
    pending_list = []
    if os.path.exists(pending_fixes_path):
        try:
            with open(pending_fixes_path, 'r', encoding='utf-8') as f:
                pending_list = json.load(f)
        except Exception:
            pass

    source_tag = "xappend_auto_fix" if is_cross_append else "fix_tab"
    new_entry = {
        "source": source_tag,
        "mode": fix_mode,
        "lean_prompt": lean_prompt,
        "prompt": orig_prompt,
        "active_file": active_file or "",
        "block": block,
        "error": error,
        "code": code,
        "model_key": model_key,
        "validator_fixes": validator_fixes,
    }
    # If this is a 2nd auto-fix attempt for the exact same prompt & mode, overwrite the 1st failed attempt
    if (
        is_cross_append
        and pending_list
        and pending_list[-1].get("source") == "xappend_auto_fix"
        and pending_list[-1].get("mode") == fix_mode
        and (
            (orig_prompt and pending_list[-1].get("prompt") == orig_prompt)
            or pending_list[-1].get("code", "").strip() == block.strip()
        )
    ):
        new_entry["block"] = pending_list[-1].get("block", block)
        pending_list[-1] = new_entry
    else:
        pending_list.append(new_entry)

    with open(pending_fixes_path, 'w', encoding='utf-8') as f:
        json.dump(pending_list, f, indent=2)

    log_cmd = f"fix_{fix_mode}_xappend" if is_cross_append else "fix"
    utils.append_to_session_log(log_cmd, full_sys, user_prompt, code, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {
        "code": code,
        "last_stats": stats_dict,
        "validator_fixes": validator_fixes,
        "composition_state": updated_state,
        "new_composition_state": updated_state,
        "patch_state_json": patch_state_json,
    }


def cmd_remake(data):
    """Rework a code block based on aesthetic direction."""
    block = data.get("block", "")
    prompt = data.get("prompt", "")
    model_key = data.get("model", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    # Build system prompt from explicit sys_msgs sent by the UI (falling back to remake default)
    full_sys = _build_system_prompt(data, default_key="remake")

    user_prompt = (
        f"CODE BLOCK:\n{block}\n\n"
        f"USER PROMPT:\n{prompt}\n\n"
        f"Rework this code block. Return ONLY the reworked code block."
    )

    print("Applying aesthetic changes...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    active_file = data.get("active_file")
    with _observability_scope("remake", active_file=active_file):
        code, stats_dict = _call_llm_generate(
            client, user_prompt, full_sys,
            temperature=temperature, thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
        )

    active_file = data.get("active_file")
    # NOTE: We do NOT write to the file here. The C++ side (AiAssistWidget)
    # handles substituting the block in the document and saving it.
    # Writing here would cause duplicate code and a race condition with
    # QFileSystemWatcher.

    utils.append_to_session_log("remake", full_sys, user_prompt, code, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {"code": code, "last_stats": stats_dict}


def cmd_learn(data):
    """Answer a free-form question using test.scd as context.
    
    Uses lean system prompt (no improvements) — this is Q&A, not code generation.
    """
    prompt = data.get("prompt", "")
    history = data.get("history", "")
    model_key = data.get("model", "")

    print("Loading AI models...", flush=True)
    provider, model_name = _resolve_model(model_key)
    client = _make_llm_client(provider, model_name)

    # Build system prompt from explicit sys_msgs sent by the UI (falling back to learn default)
    full_sys = _build_system_prompt(data, default_key="learn")

    # Add target file as context
    active_file = data.get("active_file")
    target_content = _read_scd(active_file)
    if target_content:
        target_display = active_file if active_file else config.OUTPUT_FILE
        full_sys += f"\n\n=== CURRENT SESSION CODE ({target_display}) ===\n{target_content}"

    # Build prompt with chat history
    user_prompt = prompt
    if history:
        user_prompt = f"CONVERSATION HISTORY:\n{history}\n\nNEW QUESTION: {prompt}"

    print("Thinking...", flush=True)
    temperature, thinking_budget, thinking_effort = _extract_llm_params(data, model_key)
    with _observability_scope("learn", active_file=active_file):
        response, stats_dict = _call_llm_generate(
            client, user_prompt, full_sys,
            temperature=temperature, thinking_budget=thinking_budget,
            thinking_effort=thinking_effort,
        )

    utils.append_to_session_log("learn", full_sys, user_prompt, response, stats_dict, f"{provider}/{model_name}", active_file=active_file)
    return {"response": response, "last_stats": stats_dict}


def cmd_add_kb(data):
    """Add a code block + description to user-kb.scd."""
    block = data.get("block", "")
    description = data.get("description", "")

    kb_file = os.path.join(config.CONTEXT_FOLDER, "user-kb.scd")

    # Format: SC comment with description, then the code block
    entry = f"\n\n// --- User Knowledge Entry [{datetime.datetime.now().strftime('%Y-%m-%d %H:%M')}] ---\n"
    if description:
        # Add description as SC comments
        for line in description.strip().split("\n"):
            entry += f"// {line}\n"
    entry += block + "\n"

    print("Writing entry to user-kb.scd...", flush=True)
    os.makedirs(config.CONTEXT_FOLDER, exist_ok=True)
    with open(kb_file, 'a', encoding='utf-8') as f:
        f.write(entry)

    active_file = data.get("active_file")
    utils.append_to_session_log("add_kb", "N/A", f"Desc: {description}\n\nBlock:\n{block}", f"Block added ({len(block)} chars)", {}, "", active_file=active_file)
    return {"status": "ok", "file": kb_file}


def cmd_consume_kb(data):
    """Re-ingest the knowledge base."""
    try:
        print("Accessing files and preparing index...", flush=True)
        import rag_engine
        print("Embedding contents...", flush=True)
        rag_engine.build_knowledge_base_index()
        _check_cancelled()
        active_file = data.get("active_file")
        utils.append_to_session_log("consume_kb", "N/A", "Re-ingesting knowledge base", "Knowledge base rebuilt successfully", {}, "", active_file=active_file)
        return {"status": "ok"}
    except Exception as e:
        from llm_engine import RequestCancelledError
        if isinstance(e, RequestCancelledError):
            raise
        error_msg = str(e)
        active_file = data.get("active_file")
        utils.append_to_session_log("consume_kb", "N/A", "Re-ingesting knowledge base", f"ERROR: {error_msg}", {}, "", active_file=active_file)
        return {"status": "error", "error": error_msg}


def cmd_init_session(data):
    """Bootstraps a precise timestamped log to trace a new session dynamically."""
    active_file = data.get("active_file")
    final_name = utils.init_session_log(active_file=active_file)
    return {"status": "ok", "filename": final_name}


def _pending_rag_path():
    return os.path.join(utils.LOGS_DIR, ".pending_rag_blocks.json")


def _rag_content_hash(blocks: list[str]) -> str:
    import hashlib
    normalized = "\n\n".join(b.strip() for b in blocks if b and b.strip())
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()[:16]


def cmd_prepare_rag_block(data):
    """Programmatically classify a generated block and break it into () executable blocks
    (plus a consolidated failsafe preview) for Gate 2 Validation Server execution.
    Zero LLM calls.
    """
    code = data.get("code", "")
    hint_mode = data.get("mode", "")
    from code_validator import classify_sc_block, extract_executable_rag_blocks, normalize_for_xappend, _is_non_executable_fragment

    cls = classify_sc_block(code, hint_mode=hint_mode)
    if not cls.get("is_rag_eligible", False):
        return {
            "is_rag_eligible": False,
            "detected_mode": cls.get("mode", hint_mode or "append"),
            "reason": cls.get("reason", "ineligible"),
            "executable_blocks": [],
            "consolidated_block": "",
        }

    detected_mode = cls["mode"]
    exec_blocks = extract_executable_rag_blocks(code, mode=detected_mode)
    if not exec_blocks:
        return {
            "is_rag_eligible": False,
            "detected_mode": detected_mode,
            "reason": "no_executable_blocks_extracted",
            "executable_blocks": [],
            "consolidated_block": "",
        }

    inner_parts = []
    for blk in exec_blocks:
        s = blk.strip()
        if s.startswith("(") and s.endswith(")"):
            part = s[1:-1].strip()
        else:
            part = s
        if part and not _is_non_executable_fragment(part):
            inner_parts.append(part)
    consolidated = "(\n" + "\n\n".join(inner_parts) + "\n)" if inner_parts else ""
    try:
        consolidated, _ = normalize_for_xappend(consolidated, mode=detected_mode)
    except Exception:
        pass

    return {
        "is_rag_eligible": True,
        "detected_mode": detected_mode,
        "reason": cls.get("reason", ""),
        "signals": cls.get("signals", []),
        "executable_blocks": exec_blocks,
        "consolidated_block": consolidated,
    }


def cmd_queue_rag_block(data):
    """Queue a validation-verified block into use-logs/.pending_rag_blocks.json
    with programmatic chunk/byte/time metrics (zero LLM calls).
    """
    code = data.get("code", "")
    prompt = (data.get("prompt", "") or "").strip()
    origin_mode = (data.get("origin_mode") or data.get("mode") or "append").strip()
    detected_mode = (data.get("detected_mode") or "").strip()
    exec_blocks = data.get("executable_blocks")
    val_verified = bool(data.get("val_server_verified", False))
    active_file = data.get("active_file", "") or ""

    if not detected_mode or not exec_blocks:
        prep = cmd_prepare_rag_block({"code": code, "mode": origin_mode})
        if not prep.get("is_rag_eligible"):
            return {"status": "skipped", "reason": prep.get("reason", "ineligible")}
        detected_mode = prep["detected_mode"]
        exec_blocks = prep["executable_blocks"]

    if detected_mode not in ("append", "generate", "compose", "design"):
        detected_mode = "append"

    content_hash = _rag_content_hash(exec_blocks)
    os.makedirs(utils.LOGS_DIR, exist_ok=True)
    pending_path = _pending_rag_path()

    pending_list = []
    if os.path.exists(pending_path):
        try:
            with open(pending_path, "r", encoding="utf-8") as f:
                pending_list = json.load(f)
        except Exception:
            pending_list = []

    # Deduplicate against already queued entries
    if any(item.get("content_hash") == content_hash for item in pending_list):
        return {
            "status": "duplicate",
            "detected_mode": detected_mode,
            "num_exec_blocks": len(exec_blocks),
            "val_server_verified": val_verified,
        }

    # Deduplicate against target failsafe-<mode>.scd on disk
    target_rag_file = os.path.join(config.CONTEXT_FOLDER, f"failsafe-{detected_mode}.scd")
    if os.path.exists(target_rag_file):
        try:
            with open(target_rag_file, "r", encoding="utf-8") as f:
                existing_text = f.read()
            if exec_blocks[0].strip() in existing_text:
                return {
                    "status": "duplicate_on_disk",
                    "detected_mode": detected_mode,
                    "num_exec_blocks": len(exec_blocks),
                    "val_server_verified": val_verified,
                }
        except Exception:
            pass

    formatted_section = _format_rag_section(
        prompt=prompt,
        detected_mode=detected_mode,
        exec_blocks=exec_blocks,
        source_file=os.path.basename(active_file) if active_file else "session",
        timestamp=datetime.datetime.now().strftime("%Y-%m-%d_%H-%M"),
    )

    try:
        import rag_engine
        num_chunks = rag_engine.count_chunks_for_text(formatted_section)
    except Exception:
        num_chunks = max(1, (len(formatted_section) + 3599) // 3600)

    entry = {
        "prompt": prompt[:500],
        "detected_mode": detected_mode,
        "origin_mode": origin_mode,
        "executable_blocks": exec_blocks,
        "num_exec_blocks": len(exec_blocks),
        "num_chunks": num_chunks,
        "char_count": len(formatted_section),
        "content_hash": content_hash,
        "val_server_verified": val_verified,
        "source_file": os.path.basename(active_file) if active_file else "session",
        "timestamp": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
    }
    pending_list.append(entry)
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(pending_list, f, indent=2)

    return {
        "status": "queued",
        "detected_mode": detected_mode,
        "num_exec_blocks": len(exec_blocks),
        "num_chunks": num_chunks,
        "val_server_verified": val_verified,
        "content_hash": content_hash,
    }


def _format_rag_section(prompt: str, detected_mode: str, exec_blocks: list[str], source_file: str, timestamp: str) -> str:
    clean_prompt = " ".join((prompt or "session block").splitlines()).strip()
    if len(clean_prompt) > 160:
        clean_prompt = clean_prompt[:157] + "..."
    header = (
        f"// Source: {source_file}_{timestamp}\n"
        f"// MODE: {detected_mode}\n"
        f"// THEME: {clean_prompt}"
    )
    return header + "\n" + "\n\n".join(b.strip() for b in exec_blocks if b and b.strip()) + "\n"


def _incorporate_pending_rag_blocks(selected_hashes=None, selected_indices=None):
    """Verify (if needed), write () executable blocks to per-use-case failsafe RAG files,
    and incrementally index new chunks into ChromaDB. Zero LLM calls.

    When `selected_hashes` and/or `selected_indices` are provided, only matching pending
    blocks are incorporated (enabling per-block checkbox selection at shutdown).
    """
    pending_path = _pending_rag_path()
    if not os.path.exists(pending_path):
        return {"processed": 0, "chunks_added": 0}

    with open(pending_path, "r", encoding="utf-8") as f:
        pending_list = json.load(f)

    if not pending_list:
        return {"processed": 0, "chunks_added": 0}

    if selected_hashes is not None or selected_indices is not None:
        allowed_hashes = set(selected_hashes) if selected_hashes is not None else set()
        allowed_indices = set()
        if selected_indices is not None:
            for idx in selected_indices:
                try:
                    allowed_indices.add(int(idx))
                except (TypeError, ValueError):
                    pass
        filtered = []
        for idx, item in enumerate(pending_list):
            h = item.get("content_hash", "")
            if (h and h in allowed_hashes) or (idx in allowed_indices):
                filtered.append(item)
        pending_list = filtered
        if not pending_list:
            print("No pending RAG blocks were selected for incorporation.", flush=True)
            return {"processed": 0, "chunks_added": 0}

    from code_validator import verify_blocks_with_sclang_scval
    verified_list = verify_blocks_with_sclang_scval(pending_list)

    if not verified_list:
        print("No pending RAG blocks passed validation.", flush=True)
        return {"processed": 0, "chunks_added": 0}

    os.makedirs(config.CONTEXT_FOLDER, exist_ok=True)
    from langchain_core.documents import Document
    import rag_engine

    new_docs = []
    processed_count = 0

    for item in verified_list:
        mode = item.get("detected_mode", "append")
        if mode not in ("append", "generate", "compose", "design"):
            mode = "append"
        exec_blocks = item.get("executable_blocks") or []
        if not exec_blocks:
            continue

        target_filename = f"failsafe-{mode}.scd"
        target_path = os.path.join(config.CONTEXT_FOLDER, target_filename)

        section_text = _format_rag_section(
            prompt=item.get("prompt", ""),
            detected_mode=mode,
            exec_blocks=exec_blocks,
            source_file=item.get("source_file", "session"),
            timestamp=item.get("timestamp", datetime.datetime.now().strftime("%Y-%m-%d_%H-%M")).replace(":", "-").replace(" ", "_"),
        )

        prefix = "\n\n" if os.path.exists(target_path) and os.path.getsize(target_path) > 0 else ""
        with open(target_path, "a", encoding="utf-8") as rf:
            rf.write(prefix + section_text)

        new_docs.append(
            Document(
                page_content=section_text,
                metadata={
                    "source": "knowledge-base",
                    "filename": target_filename,
                    "use_case": mode,
                },
            )
        )
        processed_count += 1

    chunks_added = 0
    if new_docs:
        print(f"Incrementally indexing {len(new_docs)} verified RAG section(s)...", flush=True)
        chunks_added = rag_engine.ingest_documents_incrementally(new_docs)
        print(f"Failsafe RAG update complete: {processed_count} entries, {chunks_added} chunks added.", flush=True)

    return {"processed": processed_count, "chunks_added": chunks_added}


def _incorporate_dirty_rag_blocks(selected_fingerprints=None):
    """Write validation-failed failsafe blocks to separate dirty_rag/dirty-failsafe-<mode>.scd files.

    These files live outside knowledge_base/ so ChromaDB never indexes them.
    Fingerprints written here are also skipped automatically in future instant triggers.
    """
    pending_path = _pending_dirty_rag_path()
    if not os.path.exists(pending_path):
        return {"labeled": 0, "skipped_duplicates": 0, "files_updated": []}

    with _dirty_rag_file_lock:
        try:
            with open(pending_path, "r", encoding="utf-8") as f:
                pending_list = json.load(f)
        except Exception:
            pending_list = []

    if not isinstance(pending_list, list) or not pending_list:
        return {"labeled": 0, "skipped_duplicates": 0, "files_updated": []}

    if selected_fingerprints is not None:
        allowed_fps = {str(fp).strip() for fp in selected_fingerprints if str(fp).strip()}
        pending_list = [
            item for item in pending_list
            if isinstance(item, dict) and item.get("fingerprint", "") in allowed_fps
        ]
        if not pending_list:
            return {"labeled": 0, "skipped_duplicates": 0, "files_updated": []}

    out_dir = _dirty_rag_dir()
    os.makedirs(out_dir, exist_ok=True)

    labeled_count = 0
    skipped_dups = 0
    updated_files = set()

    for item in pending_list:
        mode = (item.get("mode") or "append").strip().lower()
        if mode not in ("append", "compose", "design", "generate"):
            mode = "append"
        fp = (item.get("fingerprint") or "").strip()
        code = (item.get("code") or item.get("raw_section") or "").strip()
        if not fp or not code:
            continue

        existing_fps = _load_known_dirty_fingerprints(mode)
        if fp in existing_fps:
            skipped_dups += 1
            continue

        target_filename = f"dirty-failsafe-{mode}.scd"
        target_path = os.path.join(out_dir, target_filename)
        source_file = item.get("source_file") or f"failsafe-{mode}.scd"
        ts = (item.get("timestamp") or datetime.datetime.now().strftime("%Y-%m-%d_%H-%M")).replace(":", "-").replace(" ", "_")
        preview = (item.get("header_preview") or f"{mode.title()} KB block").replace("\n", " ").strip()
        err_line = (item.get("error") or "Validation Server error").replace("\n", " ").strip()

        section_text = (
            "////////////////////////////////////////////////////////////////////////////////\n"
            f"// [DIRTY RAG] Mode: {mode} | Source: {source_file} | {ts}\n"
            f"// Fingerprint: {fp}\n"
            f"// Preview: {preview}\n"
            f"// Validation Error: {err_line}\n"
            "////////////////////////////////////////////////////////////////////////////////\n"
            f"{code}\n"
        )

        prefix = "\n" if os.path.exists(target_path) and os.path.getsize(target_path) > 0 else ""
        with open(target_path, "a", encoding="utf-8") as df:
            df.write(prefix + section_text)

        # Invalidate known-dirty cache for this mode so subsequent lookups see the new fingerprint
        with _failsafe_section_cache_lock:
            _known_dirty_fp_cache.pop(mode, None)

        labeled_count += 1
        updated_files.add(target_path)

    print(
        f"Dirty RAG labeling complete: {labeled_count} labeled, {skipped_dups} already labeled.",
        flush=True,
    )
    return {
        "labeled": labeled_count,
        "skipped_duplicates": skipped_dups,
        "files_updated": sorted(updated_files),
    }


def cmd_save_session_log(data):
    """Finalize the current session log on IDE shutdown and conditionally process offline learnings & failsafe RAGs."""
    process_fixes = data.get("process_fixes", False)
    process_rag_blocks = data.get("process_rag_blocks", False)
    process_dirty_rag_blocks = data.get("process_dirty_rag_blocks", False)
    selected_dirty_rag_fps = data.get("selected_dirty_rag_fingerprints", None)
    selected_rag_hashes = data.get("selected_rag_hashes", None)
    selected_rag_indices = data.get("selected_rag_indices", None)
    has_selection_filter = (selected_rag_hashes is not None) or (selected_rag_indices is not None)
    effective_hashes = list(selected_rag_hashes) if selected_rag_hashes is not None else ([] if has_selection_filter else None)

    # Drain any unverified candidates handed over by the IDE during shutdown so they are verified & ingested.
    # (When the shutdown UI filters per-block checkboxes, `extra_rag_candidates` already contains only checked items.)
    extra_candidates = data.get("extra_rag_candidates") or []
    for cand in extra_candidates:
        if not isinstance(cand, dict):
            continue
        c_code = cand.get("code", "")
        if not c_code or not c_code.strip():
            continue
        try:
            q_res = cmd_queue_rag_block({
                "code": c_code,
                "prompt": cand.get("prompt", ""),
                "origin_mode": cand.get("hint_mode", "append"),
                "val_server_verified": bool(cand.get("val_server_verified", False)),
                "active_file": cand.get("active_file") or data.get("active_file", ""),
            })
            if has_selection_filter and isinstance(q_res, dict) and q_res.get("content_hash"):
                if effective_hashes is None:
                    effective_hashes = []
                effective_hashes.append(q_res["content_hash"])
        except Exception as cand_err:
            print(f"Failed to queue extra shutdown RAG candidate: {cand_err}", flush=True)

    # IMPORTANT: Process failsafe RAG blocks FIRST before Google Docs network sync so
    # local KB ingestion completes immediately and cannot be delayed by slow network I/O.
    pending_rag_path = _pending_rag_path()
    rag_summary = {"processed": 0, "chunks_added": 0}
    if os.path.exists(pending_rag_path):
        if process_rag_blocks:
            try:
                rag_summary = _incorporate_pending_rag_blocks(
                    selected_hashes=effective_hashes,
                    selected_indices=selected_rag_indices,
                )
            except Exception as rag_err:
                print(f"Failed to process pending RAG blocks: {rag_err}", flush=True)
        try:
            os.remove(pending_rag_path)
        except OSError:
            pass

    pending_dirty_path = _pending_dirty_rag_path()
    dirty_rag_summary = {"labeled": 0, "skipped_duplicates": 0, "files_updated": []}
    if os.path.exists(pending_dirty_path):
        if process_dirty_rag_blocks:
            try:
                dirty_rag_summary = _incorporate_dirty_rag_blocks(
                    selected_fingerprints=selected_dirty_rag_fps,
                )
            except Exception as dirty_err:
                print(f"Failed to process pending dirty RAG blocks: {dirty_err}", flush=True)
        try:
            os.remove(pending_dirty_path)
        except OSError:
            pass

    pending_fixes_path = os.path.join(utils.LOGS_DIR, ".pending_fixes.json")
    fix_learning_summary = {
        "processed": 0,
        "skipped_errors": 0,
        "skipped_unverified": 0,
        "timed_out": False,
        "model": "",
        "system_updated": [],
        "lean_updated": [],
    }
    if os.path.exists(pending_fixes_path):
        if process_fixes:
            try:
                with open(pending_fixes_path, 'r', encoding='utf-8') as f:
                    pending_list = json.load(f)

                if pending_list:
                    import threading
                    import time as _time
                    import llm_engine

                    improvement_model_key = getattr(
                        config, "SYSTEM_IMPROVEMENT_MODEL", "openrouter:openai/gpt-6-luna"
                    )
                    provider, model_name = _resolve_model(improvement_model_key)
                    fix_learning_summary["model"] = f"{provider}/{model_name}"
                    print(
                        f"Processing {len(pending_list)} offline background learnings "
                        f"(Fix Tab + X-Append Auto-Fix) via {provider}/{model_name}...",
                        flush=True,
                    )

                    max_fix_seconds = float(data.get("max_fix_seconds", 18.0))
                    per_item_timeout_s = float(data.get("fix_item_timeout_s", 10.0))
                    deadline = _time.monotonic() + max_fix_seconds

                    for item in pending_list:
                        remaining = deadline - _time.monotonic()
                        if remaining <= 0.2:
                            fix_learning_summary["timed_out"] = True
                            print("Offline learning deadline reached; skipping remaining items.", flush=True)
                            break

                        if item.get("verified") is False:
                            fix_learning_summary["skipped_unverified"] += 1
                            continue

                        block = item.get("block", "")
                        error = item.get("error", "")
                        code = item.get("code", "")
                        item_mode = (item.get("mode") or "all").strip().lower()
                        if item_mode not in ("append", "compose", "design", "generate"):
                            item_mode = "all"

                        # Skip entries where fix code is empty or identical to the broken block
                        if not code or not code.strip() or code.strip() == block.strip():
                            continue

                        item_cancel = threading.Event()
                        try:
                            client = llm_engine.LLMClient(
                                provider=provider,
                                model_name=model_name,
                                cancel_event=item_cancel,
                            )
                        except TypeError:
                            client = llm_engine.LLMClient(provider=provider, model_name=model_name)

                        summary_prompt = (
                            f"Analyze this SuperCollider bug fix ({item.get('source', 'fix_tab')}, mode={item_mode}).\n"
                            f"MISTAKE:\n{block[:2500]}\n"
                            f"ERROR:\n{error[:1200]}\n"
                            f"FIX:\n{code[:2500]}\n\n"
                            f"TASK: Output ONLY a single-line markdown bullet rule (max 160 characters) in the exact format:\n"
                            f"- **<Short Trap Name>**: <Imperative 1-line SuperCollider instruction to prevent this error>"
                        )

                        item_budget = min(per_item_timeout_s, remaining)
                        def _on_item_timeout(ev=item_cancel, c=client):
                            ev.set()
                            if hasattr(c, "cancel"):
                                try:
                                    c.cancel()
                                except Exception:
                                    pass

                        timer = threading.Timer(item_budget, _on_item_timeout)
                        timer.daemon = True
                        timer.start()
                        try:
                            try:
                                summary, stats = client.generate(summary_prompt, cancel_event=item_cancel)
                            except TypeError:
                                summary, stats = client.generate(summary_prompt)

                            if item_cancel.is_set():
                                fix_learning_summary["timed_out"] = True
                                fix_learning_summary["skipped_errors"] += 1
                                print(f"Offline lesson generation timed out after {item_budget:.1f}s.", flush=True)
                                continue

                            if (
                                (isinstance(stats, dict) and stats.get("error"))
                                or not summary
                                or summary.lstrip().startswith("// API error:")
                            ):
                                fix_learning_summary["skipped_errors"] += 1
                                err_detail = stats.get("error") if isinstance(stats, dict) else summary
                                print(f"Skipping offline lesson due to API error: {err_detail}", flush=True)
                                continue

                            sys_res = utils.add_learned_improvement_to_system_files(summary)
                            # Propagate general syntax/UGen rules to all lean prompts, and mode-specific rules to their lean prompt
                            err_lower = (error or "").lower()
                            is_general_sc_error = any(
                                tok in err_lower
                                for tok in (
                                    "class not defined",
                                    "syntax error",
                                    "parse error",
                                    "not understood",
                                )
                            )
                            if is_general_sc_error:
                                lean_target_mode = "all"
                            else:
                                lean_target_mode = item_mode if item.get("lean_prompt") or item.get("source") == "xappend_auto_fix" else "all"
                            lean_res = utils.apply_short_improvement_to_lean_prompts(summary, mode=lean_target_mode)
                            fix_learning_summary["processed"] += 1
                            for p in sys_res.get("updated_files", []):
                                if p not in fix_learning_summary["system_updated"]:
                                    fix_learning_summary["system_updated"].append(p)
                            for p in lean_res.get("updated_files", []):
                                if p not in fix_learning_summary["lean_updated"]:
                                    fix_learning_summary["lean_updated"].append(p)
                        except Exception as lesson_err:
                            if item_cancel.is_set():
                                fix_learning_summary["timed_out"] = True
                            fix_learning_summary["skipped_errors"] += 1
                            print(f"Error generating offline lesson: {lesson_err}", flush=True)
                        finally:
                            timer.cancel()
            except Exception as e:
                print(f"Failed to process offline learning tasks: {e}", flush=True)

        # Always delete the queue file at the end whether we processed it or aborted it
        try:
            os.remove(pending_fixes_path)
        except OSError:
            pass

    sync_to_docs = bool(data.get("sync_to_docs", True))
    try:
        result = utils.finalize_session_log(process_fixes, sync_to_docs=sync_to_docs)
    except TypeError:
        result = utils.finalize_session_log(process_fixes)
    if result:
        return {"status": "ok", "filename": result, "rag_summary": rag_summary, "dirty_rag_summary": dirty_rag_summary, "fix_learning_summary": fix_learning_summary}
    return {"status": "ok", "filename": None, "rag_summary": rag_summary, "dirty_rag_summary": dirty_rag_summary, "fix_learning_summary": fix_learning_summary, "message": "No session data to save."}


def cmd_add_lean_improvement(data):
    """Directly add a short improvement bullet to the unified system improvements and/or lean prompt markdown files."""
    lesson = data.get("lesson", "")
    mode = data.get("mode", "all")
    update_system = bool(data.get("update_system", True))
    update_lean = bool(data.get("update_lean", True))

    sys_res = utils.add_learned_improvement_to_system_files(lesson) if update_system else {"bullet": "", "updated_files": []}
    lean_res = utils.apply_short_improvement_to_lean_prompts(lesson, mode=mode) if update_lean else {"bullet": "", "mode": mode, "updated_files": []}
    return {
        "status": "ok",
        "bullet": lean_res.get("bullet") or sys_res.get("bullet"),
        "system_updated": sys_res.get("updated_files", []),
        "lean_updated": lean_res.get("updated_files", []),
    }


def cmd_get_prompt_history(data):
    """Return UI-friendly prompt history for the current session."""
    active_file = data.get("active_file")
    entries = utils.get_session_history_entries(active_file=active_file)
    return {"entries": entries}


def cmd_get_session_stats(data):
    """Return the session environmental and cost statistics."""
    active_file = data.get("active_file")
    stats = utils.get_session_stats_summary(active_file=active_file)
    return {"session_stats": stats}


def cmd_get_raw_session_log(data):
    """Return the entire markdown session log content."""
    active_file = data.get("active_file")
    log_path = utils._get_active_session_log_path(active_file)
    if os.path.exists(log_path):
        with open(log_path, 'r', encoding='utf-8') as f:
            return {"raw_log": f.read()}
    return {"raw_log": ""}


def cmd_import_raw_session_log(data):
    """Overwrite the session log with provided raw content."""
    active_file = data.get("active_file")
    content = data.get("raw_log", "")
    log_path = utils._get_active_session_log_path(active_file)
    os.makedirs(os.path.dirname(os.path.abspath(log_path)), exist_ok=True)
    with open(log_path, 'w', encoding='utf-8') as f:
        f.write(content)
    return {"status": "ok"}


def cmd_sync_to_drive(data):
    """Manually sync pending session logs to Google Docs.
    Allows interactive OAuth re-authentication if needed.
    """
    print("Syncing pending logs to Google Docs...", flush=True)
    result = utils.sync_pending_logs_to_google_docs(allow_interactive=True)
    if result:
        return {"status": "ok", "message": "Sync complete."}
    return {"status": "skipped", "message": "Could not authenticate with Google Docs."}


# --- Voice Dictation Commands ---

def _emit_stream_delta(target, delta):
    """Emit a cosmetic streaming token delta to the IDE if running under the daemon."""
    if not delta:
        return
    ctx = _get_current_cancel_ctx()
    if ctx is None or ctx.cancel_event.is_set() or ctx.request_id is None:
        return
    _daemon_write_json({
        "type": "stream_delta",
        "target": target,
        "request_id": ctx.request_id,
        "delta": delta,
    })


def _emit_stage_progress(stage, message, **extra):
    """Emit a structured stage/reasoning heartbeat to the IDE if running under the daemon."""
    ctx = _get_current_cancel_ctx()
    if ctx is None or ctx.cancel_event.is_set() or ctx.request_id is None:
        return
    payload = {
        "type": "stage_progress",
        "request_id": ctx.request_id,
        "stage": stage,
        "message": message,
    }
    payload.update(extra)
    _daemon_write_json(payload)


def _call_llm_generate(client, user_prompt, full_sys, temperature=0.7, thinking_budget=0, thinking_effort=None, on_delta=None, timeout=None, on_reasoning_progress=None):
    """Call client.generate, passing optional kwargs only if the client supports them (keeps test mocks compatible)."""
    import inspect
    kwargs = {
        "temperature": temperature,
        "thinking_budget": thinking_budget,
    }
    try:
        params = inspect.signature(client.generate).parameters
        has_var_kw = any(p.kind == inspect.Parameter.VAR_KEYWORD for p in params.values())
    except (TypeError, ValueError):
        params = {}
        has_var_kw = False

    if thinking_effort is not None and (has_var_kw or "thinking_effort" in params):
        kwargs["thinking_effort"] = thinking_effort
    if on_delta is not None and (has_var_kw or "on_delta" in params):
        kwargs["on_delta"] = on_delta
    if timeout is not None and (has_var_kw or "timeout" in params):
        kwargs["timeout"] = timeout
    if on_reasoning_progress is not None and (has_var_kw or "on_reasoning_progress" in params):
        kwargs["on_reasoning_progress"] = on_reasoning_progress

    return client.generate(user_prompt, full_sys, **kwargs)


def _daemon_write_json(obj):
    """Thread-safe write of a JSON line to the daemon stdout."""
    global _daemon_stdout
    if _daemon_stdout is None:
        return
    with _daemon_stdout_lock:
        try:
            # CRITICAL FIX: ensure_ascii=True MUST be used on Windows.
            # If False, Python's stdout pipe encoding (often cp1252) will corrupt
            # non-ASCII characters (like pt-BR accents) into invalid bytes or ,
            # causing the C++ IDE's QJsonDocument parser to fail silently.
            _daemon_stdout.write(json.dumps(obj, ensure_ascii=True) + "\n")
            _daemon_stdout.flush()
        except Exception as e:
            with open("c:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/child_crash.log", "a") as f:
                f.write(f"WRITE_JSON ERROR: {e}\n{traceback.format_exc()}\n")


_VIRTUAL_AUDIO_KEYWORDS = (
    "asiovadpro",
    "asio link",
    "cable output",
    "vb-audio",
    "voicemeeter",
    "stereo mix",
    "mix 0",
    "mix 1",
    "virtual",
    "what u hear",
    "loopback",
    "sound mapper",
)


def _is_virtual_audio_input(name: str) -> bool:
    low = (name or "").lower()
    return any(kw in low for kw in _VIRTUAL_AUDIO_KEYWORDS)


_pyaudio_lock = threading.Lock()


def _select_best_microphone_device_index(preferred_index=None):
    """Select a real hardware microphone device index for PyAudio / RealtimeSTT.

    When ASIO Link Pro (`ASIOVADPRO Driver`) or VB-Audio Virtual Cable is installed on Windows,
    Windows often sets `Mix 01 (ASIOVADPRO Driver)` or `CABLE Output` as the default recording
    device. Because those virtual loopback buses carry no microphone signal, RealtimeSTT's VAD
    never triggers and dictation hangs on 'Listening...'.
    """
    try:
        import pyaudio
        with _pyaudio_lock:
            pa = pyaudio.PyAudio()
            try:
                if preferred_index is not None:
                    try:
                        pref_i = int(preferred_index)
                        if pref_i >= 0:
                            info = pa.get_device_info_by_index(pref_i)
                            if info and info.get("maxInputChannels", 0) > 0:
                                return pref_i, str(info.get("name", f"Device {pref_i}"))
                    except Exception:
                        pass

                # 1. Check OS default input device first
                try:
                    default_info = pa.get_default_input_device_info()
                    def_idx = int(default_info.get("index", -1))
                    def_name = str(default_info.get("name", ""))
                    if def_idx >= 0 and not _is_virtual_audio_input(def_name) and (
                        "mic" in def_name.lower() or "microfone" in def_name.lower()
                    ):
                        return def_idx, def_name
                except Exception:
                    default_info = None

                # 2. Scan MME (hostApi == 0) input devices for real microphones
                candidates = []
                for i in range(pa.get_device_count()):
                    try:
                        info = pa.get_device_info_by_index(i)
                    except Exception:
                        continue
                    if info.get("maxInputChannels", 0) <= 0:
                        continue
                    if info.get("hostApi", 0) != 0:
                        continue
                    name = str(info.get("name", ""))
                    if _is_virtual_audio_input(name):
                        continue
                    low = name.lower()
                    # Score: prefer explicit "microphone"/"microfone" over generic "headset" hands-free AG
                    score = 0
                    if "microphone" in low or "microfone" in low:
                        score += 20
                    elif "mic" in low:
                        score += 15
                    if "realtek" in low or "usb" in low or "array" in low:
                        score += 5
                    if "hands-free" in low or "headset" in low:
                        score -= 5
                    candidates.append((score, i, name))

                if candidates:
                    candidates.sort(key=lambda x: (-x[0], x[1]))
                    best_score, best_idx, best_name = candidates[0]
                    return best_idx, best_name

                if default_info is not None:
                    return int(default_info["index"]), str(default_info.get("name", "default"))
            finally:
                pa.terminate()
    except Exception as e:
        return None, f"auto-detect fallback ({e})"

    return None, "system default"


def _enumerate_audio_input_devices():
    """Return sorted list of PyAudio recording devices for the STT Mic dropdown."""
    auto_idx, auto_name = _select_best_microphone_device_index(None)
    devices = []
    seen_mme_names = set()
    try:
        import pyaudio
        pa = pyaudio.PyAudio()
        try:
            default_idx = -1
            try:
                default_idx = int(pa.get_default_input_device_info().get("index", -1))
            except Exception:
                pass

            mme_hw = []
            other_hw = []
            mme_virt = []

            for i in range(pa.get_device_count()):
                try:
                    info = pa.get_device_info_by_index(i)
                except Exception:
                    continue
                ch = int(info.get("maxInputChannels", 0))
                if ch <= 0:
                    continue
                host_idx = int(info.get("hostApi", 0))
                try:
                    host_name = str(pa.get_host_api_info_by_index(host_idx).get("name", ""))
                except Exception:
                    host_name = f"API {host_idx}"
                name = str(info.get("name", f"Input {i}")).strip()
                is_virt = _is_virtual_audio_input(name)
                entry = {
                    "index": i,
                    "name": name,
                    "host_api": host_name,
                    "channels": ch,
                    "is_default": (i == default_idx),
                    "is_virtual": is_virt,
                }
                if host_idx == 0:
                    if is_virt:
                        mme_virt.append(entry)
                    else:
                        seen_mme_names.add(name[:24].lower())
                        mme_hw.append(entry)
                elif not is_virt and ("wasapi" in host_name.lower()) and (name[:24].lower() not in seen_mme_names):
                    other_hw.append(entry)

            devices = mme_hw + other_hw + mme_virt
        finally:
            pa.terminate()
    except Exception as e:
        return {
            "type": "audio_inputs_list",
            "devices": [],
            "auto_index": auto_idx,
            "auto_name": auto_name,
            "error": str(e),
        }

    return {
        "type": "audio_inputs_list",
        "devices": devices,
        "auto_index": auto_idx,
        "auto_name": auto_name,
    }


def _sanitize_stt_text(text):
    """Collapse pathological Whisper repetition loops (e.g. 400x 'r' on onomatopoeia
    like 'r-r-r-r-r-r-r eterno!') while preserving natural expressive poetry text."""
    if not text:
        return text
    import re
    # Collapse runs of >= 7 identical letters (case-insensitive) down to 6 chars
    cleaned = re.sub(
        r"([A-Za-zÀ-ÖØ-öø-ÿ])\1{6,}",
        lambda m: m.group(1) * 6,
        text,
        flags=re.IGNORECASE,
    )
    # Collapse runs of >= 6 identical 2-4 char syllables (e.g. 'rarararara...') down to 3
    cleaned = re.sub(
        r"([A-Za-zÀ-ÖØ-öø-ÿ]{2,4})\1{5,}",
        lambda m: m.group(1) * 3,
        cleaned,
        flags=re.IGNORECASE,
    )
    # Collapse multi-word phrase loops ("é a gente que é a gente que ...", "Obrigado. Obrigado. ...")
    cleaned = re.sub(
        r"(\b\w+(?:[\s,.!?]+\w+){0,5}[\s,.!?]*?)(?:[\s,.!?]*\1){3,}",
        lambda m: m.group(1),
        cleaned,
        flags=re.IGNORECASE,
    )
    return cleaned


def _stt_initial_prompt(language):
    """Language-aware Whisper initial_prompt (English synth jargon biased pt-BR toward English loanwords)."""
    if str(language or "").lower().startswith("pt"):
        return ("Texto literário e fala livre em português do Brasil. "
                "Camadas sonoras, textura, grave, agudo, filtro, reverberação, silêncio, ritmo, drone.")
    return "SuperCollider, Ndef, Pbindef, synth, filter, reverb, delay, frequency, amplitude"


_ctranslate2_cuda_cache = None


def _ctranslate2_cuda_ready():
    """Return True if CTranslate2 sees a CUDA GPU AND cublas64_12.dll is present on PATH."""
    global _ctranslate2_cuda_cache
    if _ctranslate2_cuda_cache is not None:
        return _ctranslate2_cuda_cache
    _register_nvidia_dll_dirs()
    try:
        import ctranslate2
        if ctranslate2.get_cuda_device_count() <= 0:
            _ctranslate2_cuda_cache = False
            return False
    except Exception:
        _ctranslate2_cuda_cache = False
        return False
    if os.name == "nt":
        found_cublas = any(
            os.path.isfile(os.path.join(p, "cublas64_12.dll"))
            for p in os.environ.get("PATH", "").split(os.pathsep)
            if p
        )
        if not found_cublas:
            try:
                import ctypes
                ctypes.WinDLL("cublas64_12.dll")
            except Exception:
                _ctranslate2_cuda_cache = False
                return False
    _ctranslate2_cuda_cache = True
    return True


import contextlib as _contextlib


@_contextlib.contextmanager
def _allow_ctranslate2_cuda_for_realtimestt(recorder_cls=None):
    """RealtimeSTT downgrades device='cuda' to 'cpu' when torch.cuda.is_available() is False,
    even though faster-whisper runs on CTranslate2 (which does not require CUDA PyTorch).
    When CTranslate2 CUDA + cublas64_12.dll are verified available, temporarily report
    torch.cuda.is_available() == True during AudioToTextRecorder construction only
    (Silero VAD defaults to ONNX CPU, so PyTorch CUDA is not used)."""
    if recorder_cls is not None and not str(getattr(recorder_cls, "__module__", "")).startswith("RealtimeSTT"):
        yield "cuda"
        return
    if not _ctranslate2_cuda_ready():
        yield "cpu"
        return
    torch_mod = None
    orig_is_avail = None
    try:
        import torch as _torch
        torch_mod = _torch
        if not _torch.cuda.is_available():
            orig_is_avail = _torch.cuda.is_available
            _torch.cuda.is_available = lambda: True
    except Exception:
        pass
    try:
        yield "cuda"
    finally:
        if torch_mod is not None and orig_is_avail is not None:
            torch_mod.cuda.is_available = orig_is_avail


def cmd_list_audio_inputs(data):
    """List PyAudio input devices for STT microphone selection."""
    return _enumerate_audio_input_devices()


def cmd_start_dictation(data):
    """Start microphone capture and speech-to-text transcription.

    Runs RealtimeSTT in a background thread.  Streams unsolicited JSON
    messages on stdout:
      {"type": "dictation_partial", "text": "..."}
      {"type": "dictation_final",   "text": "..."}
    """
    global _dictation_recorder, _dictation_thread, _dictation_active, _dictation_session_id, _dictation_utterances_count, _dictation_muted, _dictation_drop_active_recording
    global _dictation_denoiser, _dictation_mic_feeder, _dictation_noise_reduction_mode

    if _dictation_active:
        return {"status": "already_running"}

    # Wait for old thread to finish (ensure microphone is released)
    if _dictation_thread and _dictation_thread.is_alive():
        _dictation_thread.join(timeout=5.0)

    import speech_denoiser as _sd

    _dictation_session_id += 1
    my_session = _dictation_session_id
    _dictation_active = True
    _dictation_muted = False
    _dictation_drop_active_recording = False
    _dictation_utterances_count = 0
    model_size = data.get("model", "base")
    language = data.get("language", "en")
    nr_mode = _sd.normalize_noise_reduction_mode(data.get("noise_reduction", _dictation_noise_reduction_mode))
    _dictation_noise_reduction_mode = nr_mode
    nr_profile = _sd.get_noise_reduction_profile(nr_mode)

    print(f"Starting dictation session #{my_session} (model={model_size}, lang={language}, nr={nr_mode})...", flush=True)

    def _run_dictation():
        global _dictation_recorder, _dictation_active, _dictation_utterances_count
        global _dictation_denoiser, _dictation_mic_feeder
        # Suppress RealtimeSTT's internal print output ("speak now", model loading
        # messages, etc.) by redirecting this thread's sys.stdout to a dummy object.
        # Our own status messages use _daemon_write_json (writes to _daemon_stdout).
        class DummyStdout:
            def write(self, s): pass
            def flush(self): pass
            def close(self): pass
        
        original_stdout = sys.stdout
        sys.stdout = DummyStdout()
        try:
            import logging

            # Set up a dedicated file logger for dictation diagnostics.
            # logging.basicConfig is a no-op after the first call in a process,
            # so we configure the realtimestt logger's handler directly.
            dict_log_path = os.path.join(SCRIPT_DIR, 'dictation_debug.log')
            stt_logger = logging.getLogger("realtimestt")
            # Remove any existing handlers to avoid duplicates on restart
            stt_logger.handlers.clear()
            fh = logging.FileHandler(dict_log_path, mode='w', encoding='utf-8')
            fh.setFormatter(logging.Formatter('%(asctime)s - %(name)s - %(levelname)s - %(message)s'))
            stt_logger.addHandler(fh)
            stt_logger.setLevel(logging.DEBUG)  # file gets full detail
            stt_logger.propagate = False         # don't leak to stderr

            import torch.multiprocessing as tmp
            venv_site_packages = os.path.join(SCRIPT_DIR, ".venv", "Lib", "site-packages")
            if os.path.exists(venv_site_packages):
                current_pythonpath = os.environ.get("PYTHONPATH", "")
                if venv_site_packages not in current_pythonpath:
                    os.environ["PYTHONPATH"] = venv_site_packages + (os.pathsep + current_pythonpath if current_pythonpath else "")
            
            from RealtimeSTT import AudioToTextRecorder
            _daemon_write_json({"type": "debug", "msg": "RealtimeSTT imported"})

            # Track whether the user was muted when speech started.
            # This prevents dropping transcriptions captured while unmuted
            # just because the user clicked mute during the post-speech
            # silence / transcription delay.
            _muted_at_rec_start = [False]  # mutable container for closure
            import collections as _collections
            _recent_finals = _collections.deque(maxlen=8)

            def on_final(text):
                """Called by recorder.text() ONCE per utterance after
                speech→silence→transcription completes."""
                global _dictation_utterances_count, _dictation_drop_active_recording
                # File-based diagnostic logging (survives stdout redirection and thread issues)
                diag_path = os.path.join(SCRIPT_DIR, 'dictation_on_final.log')
                try:
                    with open(diag_path, 'a', encoding='utf-8') as diag:
                        import datetime
                        ts = datetime.datetime.now().isoformat()
                        diag.write(f"[{ts}] on_final called, text={repr(text)}, "
                                   f"session={my_session}, current_session={_dictation_session_id}, "
                                   f"active={_dictation_active}, muted_at_start={_muted_at_rec_start[0]}\n")
                except Exception:
                    pass
                # Guard: ignore results from a stale session (user stopped
                # and restarted dictation while transcription was in progress)
                if _dictation_session_id != my_session:
                    _daemon_write_json({"type": "debug", "msg": f"on_final DROPPED (stale session {my_session} vs current {_dictation_session_id})"})
                    return
                if not _dictation_active:
                    _daemon_write_json({"type": "debug", "msg": "on_final DROPPED (dictation inactive)"})
                    return
                _daemon_write_json({"type": "debug", "msg": f"on_final called: '{text[:80] if text else ''}', muted_at_start={_muted_at_rec_start[0]}"})
                if _muted_at_rec_start[0] or _dictation_drop_active_recording:
                    _dictation_drop_active_recording = False
                    _daemon_write_json({"type": "dictation_preview_clear"})
                    return
                if text and text.strip():
                    clean_txt = _sanitize_stt_text(text.strip())
                    if _sd.is_whisper_hallucination(clean_txt):
                        _daemon_write_json({"type": "debug", "msg": f"on_final DROPPED (hallucination): '{clean_txt[:80]}'"})
                        _daemon_write_json({"type": "dictation_preview_clear"})
                        return
                    now = time.monotonic()
                    _is_dup = False
                    if len(clean_txt) >= 40:
                        _is_dup = any(t == clean_txt and (now - ts_) < 30.0
                                      for t, ts_ in _recent_finals)
                    elif _recent_finals:
                        t, ts_ = _recent_finals[-1]
                        _is_dup = (t == clean_txt and (now - ts_) < 3.0)
                    if _is_dup:
                        _daemon_write_json({"type": "debug", "msg": f"on_final DROPPED (duplicate): '{clean_txt[:80]}'"})
                        _daemon_write_json({"type": "dictation_preview_clear"})
                        return
                    _recent_finals.append((clean_txt, now))
                    _dictation_utterances_count += 1
                    _voice_rec_record_transcript(clean_txt)
                    try:
                        utils.append_trace_event(
                            "dictation_final",
                            {
                                "text": clean_txt,
                                "session_id": my_session,
                                "utterance_index": _dictation_utterances_count,
                                "mic_index": _dictation_stt_meta.get("mic_index"),
                                "mic_name": _dictation_stt_meta.get("mic_name", ""),
                                "model": model_size,
                                "language": language,
                            },
                            active_file=data.get("active_file"),
                        )
                    except Exception:
                        pass
                    _daemon_write_json({"type": "dictation_final", "text": clean_txt})
                else:
                    _daemon_write_json({"type": "dictation_preview_clear"})

            _saw_realtime_speech = [False]

            def on_realtime_update(text):
                if _dictation_session_id != my_session:
                    return
                if _muted_at_rec_start[0] or _dictation_drop_active_recording:
                    return
                if text and text.strip():
                    if not _sd.is_whisper_hallucination(text):
                        _saw_realtime_speech[0] = True
                    _daemon_write_json({"type": "dictation_partial", "text": text})

            def on_transcription_start(*args, **kwargs):
                """Fires when silence is detected and the main model starts processing.
                Returning True tells RealtimeSTT to skip perform_final_transcription()
                completely (zero GPU work / zero pipe backlog) for muted, aborted, or
                brief hardware mic-switch click transients."""
                if _muted_at_rec_start[0] or _dictation_drop_active_recording:
                    return True
                feeder_ref = _dictation_mic_feeder
                feeder_active_ms = None
                if feeder_ref is not None and hasattr(feeder_ref, "consume_last_utterance_active_ms"):
                    feeder_active_ms = feeder_ref.consume_last_utterance_active_ms()
                # Never drop an utterance if realtime Whisper already produced non-hallucination speech
                if not _saw_realtime_speech[0]:
                    audio_copy = args[0] if args else kwargs.get("audio_copy")
                    buf_active_ms = _sd.measure_audio_active_ms(audio_copy) if audio_copy is not None else None
                    candidates = [v for v in (buf_active_ms, feeder_active_ms) if v is not None]
                    active_ms = max(candidates) if candidates else None
                    min_ms = (
                        feeder_ref.MIN_VOICED_UTTERANCE_MS
                        if feeder_ref is not None and hasattr(feeder_ref, "MIN_VOICED_UTTERANCE_MS")
                        else _sd.DenoisedMicFeeder.MIN_VOICED_UTTERANCE_MS
                    )
                    if active_ms is not None and active_ms < min_ms:
                        _daemon_write_json({
                            "type": "debug",
                            "msg": f"Skipping Whisper transcription for brief transient ({active_ms:.0f} ms < {min_ms:.0f} ms)",
                        })
                        _daemon_write_json({"type": "dictation_preview_clear"})
                        return True
                _daemon_write_json({"type": "dictation_transcribing"})
                return False

            def on_rec_start():
                global _dictation_drop_active_recording
                if not _dictation_muted:
                    _dictation_drop_active_recording = False
                _muted_at_rec_start[0] = _dictation_muted
                _saw_realtime_speech[0] = False
                _daemon_write_json({"type": "debug", "msg": f"Recording started (VAD detected speech), muted={_muted_at_rec_start[0]}"})

            def on_rec_stop():
                _daemon_write_json({"type": "debug", "msg": "Recording stopped (silence detected)"})
                # If the user clicked Mute while this utterance was finishing,
                # pause mic ingestion now so subsequent chatter never triggers VAD/Whisper
                # (unless multitrack voice recording needs continuous PCM chunks).
                if _dictation_muted and not _voice_rec_active:
                    rec = _dictation_recorder
                    if rec is not None and hasattr(rec, "set_microphone"):
                        try:
                            rec.set_microphone(False)
                        except Exception:
                            pass

            # Check if stop was called during model loading
            if not _dictation_active:
                _daemon_write_json({"type": "dictation_stopped"})
                return

            req_mic_idx = data.get("input_device_index")
            mic_idx, mic_name = _select_best_microphone_device_index(req_mic_idx)
            mic_mode = "manual" if (req_mic_idx is not None and int(req_mic_idx) >= 0) else "auto"
            is_real_realtimestt = str(getattr(AudioToTextRecorder, "__module__", "")).startswith("RealtimeSTT")

            denoiser = _sd.LiveSpeechDenoiser(mode=nr_mode)
            _dictation_denoiser = denoiser
            nr_backend = denoiser.backend
            use_denoised_feeder = bool(nr_profile["enabled"] and is_real_realtimestt)

            _dictation_stt_meta.clear()
            _dictation_stt_meta.update({
                "mic_index": mic_idx,
                "mic_name": mic_name,
                "mic_mode": mic_mode,
                "model": model_size,
                "language": language,
                "noise_reduction": nr_mode,
                "noise_reduction_backend": nr_backend,
                "session_id": my_session,
            })
            _daemon_write_json({
                "type": "debug",
                "msg": f"Creating AudioToTextRecorder (model={model_size}, lang={language}, input_device_index={mic_idx} [{mic_name}], mode={mic_mode}, nr={nr_mode}/{nr_backend})..."
            })
            _daemon_write_json({
                "type": "dictation_loading",
                "model": model_size,
                "language": language,
                "mic_name": mic_name,
                "noise_reduction": nr_mode,
                "noise_reduction_backend": nr_backend,
            })
            recorder_kwargs = dict(
                model=model_size,
                language=language,
                device="cuda",
                compute_type="int8",
                spinner=False,
                level=logging.WARNING,  # WARNING — suppress noisy DEBUG on stderr
                enable_realtime_transcription=True,
                realtime_model_type="tiny",
                realtime_processing_pause=0.10,
                on_realtime_transcription_update=on_realtime_update,
                beam_size_realtime=1,
                post_speech_silence_duration=1.15,
                early_transcription_on_silence=0,
                silero_sensitivity=nr_profile["silero_sensitivity"],
                silero_deactivity_detection=nr_profile["silero_deactivity_detection"],
                webrtc_sensitivity=nr_profile["webrtc_sensitivity"],
                faster_whisper_vad_filter=True,
                beam_size=1,
                batch_size=8,
                initial_prompt=_stt_initial_prompt(language),
                on_transcription_start=on_transcription_start,
                on_recording_start=on_rec_start,
                on_recording_stop=on_rec_stop,
                on_recorded_chunk=_voice_rec_write_chunk,
                no_log_file=True,
            )
            if use_denoised_feeder:
                recorder_kwargs["use_microphone"] = False
            elif mic_idx is not None:
                recorder_kwargs["input_device_index"] = mic_idx
            with _allow_ctranslate2_cuda_for_realtimestt(AudioToTextRecorder) as stt_device:
                recorder_kwargs["device"] = stt_device
                _dictation_stt_meta["device"] = stt_device
                recorder = AudioToTextRecorder(**recorder_kwargs)
            _daemon_write_json({"type": "debug", "msg": f"AudioToTextRecorder created (mic={mic_name}, index={mic_idx}, device={_dictation_stt_meta.get('device', 'unknown')}, nr={nr_mode}/{nr_backend})"})

            # Check again after model loading (may take several seconds)
            if not _dictation_active:
                try:
                    recorder.stop()
                    recorder.shutdown()
                except Exception:
                    pass
                _daemon_write_json({"type": "dictation_stopped"})
                return

            _dictation_recorder = recorder
            if use_denoised_feeder:
                feeder = _sd.DenoisedMicFeeder(
                    recorder=recorder,
                    denoiser=denoiser,
                    input_device_index=mic_idx,
                    is_muted_fn=lambda: _dictation_muted,
                    is_voice_rec_fn=lambda: _voice_rec_active,
                    on_error=lambda err: _daemon_write_json({"type": "debug", "msg": f"DenoisedMicFeeder error: {err}"}),
                )
                _dictation_mic_feeder = feeder
                feeder.start()
            try:
                utils.append_trace_event(
                    "dictation_started",
                    dict(_dictation_stt_meta),
                    active_file=data.get("active_file"),
                    write_markdown_note=True,
                    markdown_summary=f"STT started — Mic: `{mic_name}` (idx={mic_idx}, {mic_mode}), Model: `{model_size}`, Lang: `{language or 'auto'}`, NR: `{nr_mode}` (`{nr_backend}`)",
                )
            except Exception:
                pass
            _daemon_write_json({
                "type": "dictation_started",
                "mic_index": mic_idx,
                "mic_name": mic_name,
                "mic_mode": mic_mode,
                "model": model_size,
                "language": language,
                "noise_reduction": nr_mode,
                "noise_reduction_backend": nr_backend,
            })

            # Blocking loop using the ORIGINAL working approach:
            # recorder.text(callback) blocks in wait_audio(), then calls
            # recorder.transcribe() in the current thread, passes the result
            # to on_final in a new thread, and returns None so the loop
            # re-arms for the next utterance immediately.
            while _dictation_active and _dictation_session_id == my_session:
                if _dictation_muted:
                    _daemon_write_json({"type": "dictation_muted", "muted": True})
                else:
                    _daemon_write_json({"type": "dictation_listening"})
                recorder.text(on_final)
                if not _dictation_active:
                    break

        except Exception as e:
            import traceback
            _daemon_write_json({"type": "dictation_error", "error": str(e), "traceback": traceback.format_exc()})
        finally:
            sys.stdout = original_stdout
            feeder = _dictation_mic_feeder
            _dictation_mic_feeder = None
            if feeder is not None:
                try:
                    feeder.stop()
                except Exception:
                    pass
            _dictation_denoiser = None
            _dictation_recorder = None
            with _voice_rec_lock:
                _voice_rec_close_current_wav_locked()
            # Only mark inactive if we are still the current session.
            # If a new session was started, _dictation_session_id will
            # have been incremented and _dictation_active re-set to True
            # — we must NOT clobber that.
            if _dictation_session_id == my_session:
                _dictation_active = False

    _dictation_thread = threading.Thread(target=_run_dictation, daemon=True)
    _dictation_thread.start()
    return {"status": "dictation_starting"}


def _voice_rec_write_manifest_locked():
    """Persist voice track takes + synced transcripts into the session buffer dir."""
    if not _voice_rec_dir:
        return
    try:
        os.makedirs(_voice_rec_dir, exist_ok=True)
        manifest_path = os.path.join(_voice_rec_dir, "voice_track_manifest.json")
        takes_out = list(_voice_rec_takes)
        if _voice_rec_current_take is not None and _voice_rec_current_take.get("frames_written", 0) > 0:
            cur = dict(_voice_rec_current_take)
            sr = cur.get("sample_rate", 16000) or 16000
            cur["duration_sec"] = round(cur["frames_written"] / float(sr), 3)
            takes_out.append(cur)
        payload = {
            "stt_metadata": dict(_dictation_stt_meta) if _dictation_stt_meta else {},
            "takes": takes_out,
            "transcripts": list(_voice_rec_transcripts),
        }
        tmp_path = manifest_path + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as mf:
            json.dump(payload, mf, indent=2, ensure_ascii=False)
        os.replace(tmp_path, manifest_path)
    except Exception as e:
        print(f"[VoiceRec] Manifest write warning: {e}", flush=True)


def _voice_rec_close_current_wav_locked():
    """Finalize the currently open performer voice WAV handle (caller holds _voice_rec_lock)."""
    global _voice_rec_wav, _voice_rec_current_take
    if _voice_rec_wav is not None:
        try:
            _voice_rec_wav.close()
        except Exception as e:
            print(f"[VoiceRec] WAV close warning: {e}", flush=True)
        _voice_rec_wav = None

    if _voice_rec_current_take is not None:
        frames = _voice_rec_current_take.get("frames_written", 0)
        sr = _voice_rec_current_take.get("sample_rate", 16000) or 16000
        if frames > 0:
            _voice_rec_current_take["duration_sec"] = round(frames / float(sr), 3)
            _voice_rec_takes.append(_voice_rec_current_take)
        else:
            try:
                rp = _voice_rec_current_take.get("raw_path", "")
                if rp and os.path.exists(rp):
                    os.remove(rp)
            except Exception:
                pass
        _voice_rec_current_take = None
        _voice_rec_write_manifest_locked()


def _voice_rec_write_chunk(chunk_bytes):
    """RealtimeSTT on_recorded_chunk callback: stream 16kHz int16 mono PCM into buffer WAV."""
    global _voice_rec_wav, _voice_rec_current_take, _voice_rec_take_seq
    if not chunk_bytes:
        return
    if isinstance(chunk_bytes, bytearray):
        raw = bytes(chunk_bytes)
    elif isinstance(chunk_bytes, (bytes, memoryview)):
        raw = bytes(chunk_bytes)
    else:
        try:
            raw = chunk_bytes.tobytes()
        except Exception:
            return
    if not raw:
        return

    with _voice_rec_lock:
        if not _voice_rec_active or not _voice_rec_dir:
            return
        if _voice_rec_wav is None:
            import wave
            now = time.time()
            offset_sec = max(0.0, now - _voice_rec_start_epoch) if _voice_rec_start_epoch > 0 else 0.0
            _voice_rec_take_seq += 1
            os.makedirs(_voice_rec_dir, exist_ok=True)
            fname = f"raw_voice_{_voice_rec_take_seq:02d}_performer_voice.wav"
            raw_path = os.path.join(_voice_rec_dir, fname).replace("\\", "/")
            try:
                wf = wave.open(raw_path, "wb")
                wf.setnchannels(1)
                wf.setsampwidth(2)  # 16-bit signed PCM
                wf.setframerate(16000)
                _voice_rec_wav = wf
                _voice_rec_current_take = {
                    "take_idx": _voice_rec_take_seq,
                    "id": f"voice:performer_{_voice_rec_take_seq}",
                    "label": "performer_voice" if _voice_rec_take_seq == 1 else f"performer_voice_{_voice_rec_take_seq}",
                    "kind": "voice",
                    "raw_path": raw_path,
                    "offset_sec": round(offset_sec, 4),
                    "duration_sec": 0.0,
                    "num_channels": 1,
                    "sample_rate": 16000.0,
                    "frames_written": 0,
                }
            except Exception as e:
                print(f"[VoiceRec] Failed to open WAV {raw_path}: {e}", flush=True)
                return

        try:
            if _dictation_muted:
                _voice_rec_wav.writeframesraw(b"\x00" * len(raw))
            else:
                _voice_rec_wav.writeframesraw(raw)
            _voice_rec_current_take["frames_written"] += len(raw) // 2
        except Exception as e:
            print(f"[VoiceRec] WAV write error: {e}", flush=True)


def _voice_rec_record_transcript(text):
    """Record a timestamped transcription entry aligned to the multitrack session start."""
    if not text:
        return
    with _voice_rec_lock:
        if not _voice_rec_active or not _voice_rec_dir:
            return
        offset_sec = max(0.0, time.time() - _voice_rec_start_epoch) if _voice_rec_start_epoch > 0 else 0.0
        _voice_rec_transcripts.append({
            "offset_sec": round(offset_sec, 3),
            "text": text,
            "mic_index": _dictation_stt_meta.get("mic_index"),
            "mic_name": _dictation_stt_meta.get("mic_name", ""),
            "model": _dictation_stt_meta.get("model", ""),
            "language": _dictation_stt_meta.get("language", ""),
        })
        _voice_rec_write_manifest_locked()


def cmd_set_voice_rec_session(data):
    """Enable/disable performer microphone capture into the active multitrack buffer."""
    global _voice_rec_active, _voice_rec_dir, _voice_rec_start_epoch
    global _voice_rec_takes, _voice_rec_transcripts, _voice_rec_take_seq

    active = bool(data.get("active", False))
    with _voice_rec_lock:
        if active:
            _voice_rec_close_current_wav_locked()
            _voice_rec_dir = str(data.get("session_dir", "")).replace("\\", "/")
            start_ms = float(data.get("rec_start_epoch_ms", 0.0))
            _voice_rec_start_epoch = (start_ms / 1000.0) if start_ms > 0 else time.time()
            _voice_rec_takes = []
            _voice_rec_transcripts = []
            _voice_rec_take_seq = 0
            _voice_rec_active = True
            return {"type": "voice_rec_state", "active": True, "session_dir": _voice_rec_dir}
        else:
            _voice_rec_active = False
            _voice_rec_close_current_wav_locked()
            _voice_rec_write_manifest_locked()
            return {
                "type": "voice_rec_state",
                "active": False,
                "takes": list(_voice_rec_takes),
                "transcripts": list(_voice_rec_transcripts),
            }


def cmd_mute_dictation(data):
    global _dictation_muted, _dictation_drop_active_recording
    _dictation_muted = bool(data.get("muted", True))
    rec = _dictation_recorder
    if _dictation_muted:
        if rec is not None:
            is_rec = bool(getattr(rec, "is_recording", False))
            # Never call rec.abort() across threads: RealtimeSTT's abort_recording()
            # still calls stop() -> queue_recorded_audio() and corrupts its state machine.
            # Instead:
            # - If abort_active=True (explicit discard), mark drop flag so
            #   on_transcription_start returns True (skipping GPU Whisper) and clear preview.
            # - Otherwise (normal Mute click), let an already-started utterance finish
            #   transcribing cleanly, then on_rec_stop pauses the microphone.
            if bool(data.get("abort_active", False)) and is_rec:
                _dictation_drop_active_recording = True
                _daemon_write_json({"type": "dictation_preview_clear"})
            if not is_rec:
                if not _voice_rec_active and hasattr(rec, "set_microphone"):
                    try:
                        rec.set_microphone(False)
                    except Exception:
                        pass
                if hasattr(rec, "clear_audio_queue"):
                    try:
                        rec.clear_audio_queue()
                    except Exception:
                        pass
        _daemon_write_json({"type": "dictation_muted", "muted": True})
    else:
        _dictation_drop_active_recording = False
        if rec is not None:
            if hasattr(rec, "clear_audio_queue"):
                try:
                    rec.clear_audio_queue()
                except Exception:
                    pass
            if hasattr(rec, "set_microphone"):
                try:
                    rec.set_microphone(True)
                except Exception:
                    pass
        _daemon_write_json({"type": "dictation_muted", "muted": False})
        if _dictation_active:
            _daemon_write_json({"type": "dictation_listening"})
    return {"status": "muted" if _dictation_muted else "unmuted"}

def cmd_set_noise_reduction(data):
    """Switch live speech noise reduction preset ('concert' | 'studio' | 'off') without restarting STT."""
    global _dictation_noise_reduction_mode
    import speech_denoiser as _sd

    new_mode = _sd.normalize_noise_reduction_mode(data.get("mode", "concert"))
    _dictation_noise_reduction_mode = new_mode
    prof = _sd.get_noise_reduction_profile(new_mode)
    backend = "off"

    denoiser = _dictation_denoiser
    if denoiser is not None:
        info = denoiser.set_mode(new_mode)
        backend = info.get("backend", backend)

    rec = _dictation_recorder
    if rec is not None:
        try:
            rec.silero_sensitivity = prof["silero_sensitivity"]
            rec.silero_deactivity_detection = prof["silero_deactivity_detection"]
        except Exception:
            pass

    if _dictation_stt_meta:
        _dictation_stt_meta["noise_reduction"] = new_mode
        _dictation_stt_meta["noise_reduction_backend"] = backend

    res = {
        "type": "noise_reduction_changed",
        "mode": new_mode,
        "backend": backend,
        "active": bool(_dictation_active),
    }
    _daemon_write_json(res)
    return res


def cmd_stop_dictation(data):
    """Stop the active dictation session."""
    global _dictation_recorder, _dictation_thread, _dictation_active, _dictation_muted, _dictation_drop_active_recording
    global _dictation_mic_feeder, _dictation_denoiser

    if not _dictation_active:
        return {"status": "not_running"}

    print("Stopping dictation...", flush=True)
    _dictation_active = False  # signal the thread to exit (works even during model load)
    _dictation_muted = False
    _dictation_drop_active_recording = False

    feeder = _dictation_mic_feeder
    _dictation_mic_feeder = None
    if feeder is not None:
        try:
            feeder.stop()
        except Exception as e:
            print(f"Dictation feeder cleanup error: {e}", flush=True)

    recorder = _dictation_recorder
    _dictation_recorder = None
    _dictation_denoiser = None

    if recorder is not None:
        try:
            recorder.stop()
            recorder.shutdown()
        except Exception as e:
            print(f"Dictation cleanup error: {e}", flush=True)

    with _voice_rec_lock:
        _voice_rec_close_current_wav_locked()

    _dictation_thread = None
    try:
        utils.append_trace_event(
            "dictation_stopped",
            {
                "utterances_count": _dictation_utterances_count,
                "mic_name": _dictation_stt_meta.get("mic_name", ""),
                "model": _dictation_stt_meta.get("model", ""),
            },
            active_file=data.get("active_file"),
        )
    except Exception:
        pass
    _daemon_write_json({
        "type": "dictation_stopped",
        "utterances_count": _dictation_utterances_count,
    })
    print("Dictation stopped.", flush=True)
    return {"status": "dictation_stopped"}


def cmd_log_performance_event(data):
    """Persist structured hardware/sequencer/MIDI-FX observability event to session JSONL trace."""
    event_type = str(data.get("event_type", "performance_event"))
    payload = data.get("data", {})
    active_file = data.get("active_file")
    write_md = bool(data.get("write_markdown_note", False))
    md_summary = str(data.get("markdown_summary", ""))
    trace_path = utils.append_trace_event(
        event_type,
        payload,
        active_file=active_file,
        write_markdown_note=write_md,
        markdown_summary=md_summary,
    )
    return {"type": "performance_event_logged", "trace_path": trace_path}


# Command dispatcher
COMMANDS = {
    "list_models": cmd_list_models,
    "list_openrouter_models": cmd_list_openrouter_models,
    "init_session": cmd_init_session,
    "generate_plan": cmd_generate_plan,
    "generate_code": cmd_generate_code,
    "custom_generate": cmd_custom_generate,
    "append": cmd_append,
    "cross_append": cmd_cross_append,
    "classify_xappend_mode": cmd_classify_xappend_mode,
    "reset_composition_state": cmd_reset_composition_state,
    "clear_design_state": cmd_clear_design_state,
    "add_lean_improvement": cmd_add_lean_improvement,
    "rag_lookup": cmd_rag_lookup,
    "instant_rag_pick": cmd_instant_rag_pick,
    "record_dirty_rag": cmd_record_dirty_rag,
    "fix": cmd_fix,
    "remake": cmd_remake,
    "learn": cmd_learn,
    "add_kb": cmd_add_kb,
    "consume_kb": cmd_consume_kb,
    "prepare_rag_block": cmd_prepare_rag_block,
    "queue_rag_block": cmd_queue_rag_block,
    "save_session_log": cmd_save_session_log,
    "get_prompt_history": cmd_get_prompt_history,
    "get_session_stats": cmd_get_session_stats,
    "get_raw_session_log": cmd_get_raw_session_log,
    "import_raw_session_log": cmd_import_raw_session_log,
    "sync_to_drive": cmd_sync_to_drive,
    "start_dictation": cmd_start_dictation,
    "stop_dictation": cmd_stop_dictation,
    "mute_dictation": cmd_mute_dictation,
    "set_noise_reduction": cmd_set_noise_reduction,
    "list_audio_inputs": cmd_list_audio_inputs,
    "log_performance_event": cmd_log_performance_event,
    "set_voice_rec_session": cmd_set_voice_rec_session,
}


def main():
    if sys.stdout.encoding and sys.stdout.encoding.lower() != 'utf-8':
        try:
            sys.stdout.reconfigure(encoding='utf-8')
        except AttributeError:
            pass

    # Save original stdout for pure JSON output and redirect noisy prints to stderr
    original_stdout = sys.stdout
    sys.stdout = sys.stderr

    if len(sys.argv) < 2:
        print(json.dumps({"error": "Usage: gui_backend.py <command> [json_input_file]"}), file=original_stdout)
        sys.exit(1)

    command = sys.argv[1].lower()

    if command not in COMMANDS:
        print(json.dumps({"error": f"Unknown command: {command}. Available: {list(COMMANDS.keys())}"}), file=original_stdout)
        sys.exit(1)

    # Load input data from JSON file or inline string
    data = {}
    if len(sys.argv) >= 3:
        input_arg = sys.argv[2]
        if input_arg.strip() == "{}" or (input_arg.strip().startswith("{") and input_arg.strip().endswith("}")):
            try:
                data = json.loads(input_arg)
            except Exception as e:
                print(json.dumps({"error": f"Failed to parse inline JSON: {e}"}), file=original_stdout)
                sys.exit(1)
        else:
            try:
                with open(input_arg, 'r', encoding='utf-8') as f:
                    data = json.load(f)
            except Exception as e:
                print(json.dumps({"error": f"Failed to read input file: {e}"}), file=original_stdout)
                sys.exit(1)

    try:
        result = COMMANDS[command](data)
        # Output JSON result to original stdout (the only channel the C++ UI reads)
        print(json.dumps(result, ensure_ascii=True), file=original_stdout)
    except Exception as e:
        import traceback
        print(json.dumps({
            "error": str(e),
            "traceback": traceback.format_exc()
        }), file=original_stdout)
        sys.exit(1)


def serve():
    """Run as a persistent daemon, reading JSON commands from stdin.

    The IDE starts this once via QProcess; it stays alive for the entire session.
    Protocol: newline-delimited JSON on stdin/stdout, progress on stderr.
    """
    global _daemon_stdout

    # CRITICAL: On Windows, when running under a proxy launcher (subprocess pipes),
    # we must explicitly mark standard handles as inheritable so that any grandchild
    # processes (like those spawned by torch.multiprocessing) can inherit them.
    # Otherwise, they get WinError 6 (invalid handle) and crash silently on print.
    import sys
    if sys.platform == "win32":
        try:
            import msvcrt, os
            for fd in (0, 1, 2):
                os.set_handle_inheritable(msvcrt.get_osfhandle(fd), True)
        except Exception as e:
            print(f"Warning: failed to make handles inheritable: {e}", file=sys.stderr)

    # Redirect prints to stderr, preserve stdout for JSON responses
    original_stdout = sys.stdout
    sys.stdout = sys.stderr
    _daemon_stdout = original_stdout  # expose for dictation thread

    if original_stdout.encoding and original_stdout.encoding.lower() != 'utf-8':
        try:
            original_stdout.reconfigure(encoding='utf-8')
        except AttributeError:
            pass

    print("Daemon starting: pre-loading dependencies...", flush=True)

    # Pre-import heavy dependencies (pay the cost once)
    print("Loading LLM engine...", flush=True)
    try:
        import llm_engine  # noqa: F401 — pre-import
        print("LLM engine loaded.", flush=True)
    except Exception as e:
        print(f"LLM engine pre-load failed: {e}", flush=True)

    print("Loading RAG engine...", flush=True)
    try:
        import rag_engine
        # Pre-warm the embedding model into RAM (this is the big cost: ~35s)
        rag_engine.get_embedding_function()
        print("RAG embeddings loaded.", flush=True)
    except Exception as e:
        print(f"RAG pre-warm skipped: {e}", flush=True)

    # Pre-load the dictation model into GPU memory
    print("Pre-loading dictation model (large-v3-turbo)...", flush=True)
    try:
        import io
        _real_stdout = sys.stdout
        sys.stdout = io.StringIO()
        try:
            import logging as _logging
            _stt_logger = _logging.getLogger("realtimestt")
            _stt_logger.setLevel(_logging.CRITICAL)
            _stt_logger.propagate = False

            from RealtimeSTT import AudioToTextRecorder
            # Warm up the dictation model and CUDA kernels
            _preload_mic_idx, _ = _select_best_microphone_device_index()
            _preload_kwargs = dict(
                model="large-v3-turbo",
                language="pt",
                device="cuda",
                compute_type="int8",
                use_microphone=True,  # Must be True to properly warm up audio workers
                spinner=False,
                level=_logging.CRITICAL,
                enable_realtime_transcription=True,
                realtime_model_type="tiny",
                realtime_processing_pause=0.10,
                beam_size_realtime=1,
                post_speech_silence_duration=1.15,
                early_transcription_on_silence=0,
                beam_size=1,
                batch_size=8,
                initial_prompt=_stt_initial_prompt("pt"),
                no_log_file=True,
            )
            if _preload_mic_idx is not None:
                _preload_kwargs["input_device_index"] = _preload_mic_idx
            with _allow_ctranslate2_cuda_for_realtimestt(AudioToTextRecorder) as _preload_dev:
                _preload_kwargs["device"] = _preload_dev
                _preloaded = AudioToTextRecorder(**_preload_kwargs)
            # Immediately shut it down so the OS microphone indicator turns off
            try:
                _preloaded.shutdown()
            except Exception:
                pass
            _preloaded = None
            import gc; gc.collect()
        finally:
            sys.stdout = _real_stdout
        print("Dictation model pre-loaded and ready.", flush=True)
    except Exception as e:
        print(f"Dictation pre-load skipped: {e}", flush=True)
        import traceback; traceback.print_exc()

    # Signal readiness to the C++ side
    print("Daemon ready.", flush=True)
    original_stdout.write(json.dumps({"status": "ready"}) + "\n")
    original_stdout.flush()

    # Pre-warm instant failsafe KB section caches in a background thread so even the
    # very first live-performance button press resolves in < 1 ms.
    def _prewarm_instant_rag_caches():
        for _m in ("append", "compose", "design", "generate"):
            try:
                _load_failsafe_sections_cached(_m)
                _load_known_dirty_fingerprints(_m)
            except Exception:
                pass
    threading.Thread(target=_prewarm_instant_rag_caches, daemon=True).start()

    # Command loop — read one JSON line per command.
    # Control commands (cancel, dictation controls) execute immediately on the stdin thread
    # so they can interrupt or coexist with blocked LLM calls. All other commands execute
    # on a worker thread so stdin stays responsive.
    global _active_job_seq
    control_commands = {"start_dictation", "stop_dictation", "mute_dictation", "set_noise_reduction", "list_audio_inputs", "log_performance_event", "set_voice_rec_session", "clear_design_state", "instant_rag_pick", "record_dirty_rag", "reset_composition_state"}

    def _emit_daemon_json(payload):
        with _daemon_stdout_lock:
            try:
                original_stdout.write(json.dumps(payload, ensure_ascii=True) + "\n")
                original_stdout.flush()
                return True
            except (BrokenPipeError, OSError):
                return False

    def _run_daemon_job(cmd_name, req_data, ctx):
        _tls.cancel_ctx = ctx
        try:
            from llm_engine import RequestCancelledError
            try:
                res = COMMANDS[cmd_name](req_data)
            except RequestCancelledError:
                print(f"Command '{cmd_name}' cancelled (request_id={ctx.request_id}).", flush=True)
                return
            except Exception as exc:
                if ctx.cancel_event.is_set():
                    print(f"Command '{cmd_name}' aborted after cancel (request_id={ctx.request_id}): {exc}", flush=True)
                    return
                res = {"error": str(exc), "traceback": traceback.format_exc()}

            if ctx.cancel_event.is_set():
                print(f"Discarding result of cancelled command '{cmd_name}' (request_id={ctx.request_id}).", flush=True)
                return

            if ctx.request_id is not None and isinstance(res, dict):
                res["request_id"] = ctx.request_id
            _emit_daemon_json(res)
        finally:
            _tls.cancel_ctx = None
            with _active_requests_lock:
                _active_requests.pop(ctx.job_id, None)

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue

        try:
            request = json.loads(line)
        except json.JSONDecodeError as e:
            if not _emit_daemon_json({"error": f"Invalid JSON: {e}"}):
                break
            continue

        command = request.pop("command", "")
        request_id = request.pop("request_id", None)

        if command == "cancel":
            was_active = _cancel_active_requests(request_id)
            print(f"Cancel requested (request_id={request_id}, was_active={was_active}).", flush=True)
            if not _emit_daemon_json({
                "type": "command_cancelled",
                "request_id": request_id,
                "was_active": was_active,
            }):
                break
            continue

        if command in control_commands:
            try:
                result = COMMANDS[command](request)
            except Exception as e:
                result = {"error": str(e), "traceback": traceback.format_exc()}
            if request_id is not None and isinstance(result, dict):
                result["request_id"] = request_id
            if not _emit_daemon_json(result):
                break
            continue

        if command not in COMMANDS:
            err_res = {"error": f"Unknown command: {command}. Available: {list(COMMANDS.keys())}"}
            if request_id is not None:
                err_res["request_id"] = request_id
            if not _emit_daemon_json(err_res):
                break
            continue

        with _active_requests_lock:
            _active_job_seq += 1
            ctx = _CancellationContext(_active_job_seq, request_id=request_id)
            _active_requests[ctx.job_id] = ctx

        t = threading.Thread(
            target=_run_daemon_job,
            args=(command, request, ctx),
            daemon=True,
        )
        t.start()

    # Stdin closed (EOF / shutdown): abort any in-flight requests cleanly
    _cancel_active_requests(None)


def _bind_child_to_kill_on_close_job(proc):
    """On Windows, bind child `proc` to a Job Object with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    so that if this launcher process is killed via QProcess::kill() (TerminateProcess),
    the OS kernel automatically terminates `__impl_serve__` and its descendants."""
    if sys.platform != "win32":
        return None
    try:
        import ctypes
        from ctypes import wintypes

        kernel32 = ctypes.windll.kernel32

        class JOBOBJECT_BASIC_LIMIT_INFORMATION(ctypes.Structure):
            _fields_ = [
                ("PerProcessUserTimeLimit", ctypes.c_int64),
                ("PerJobUserTimeLimit", ctypes.c_int64),
                ("LimitFlags", wintypes.DWORD),
                ("MinimumWorkingSetSize", ctypes.c_size_t),
                ("MaximumWorkingSetSize", ctypes.c_size_t),
                ("ActiveProcessLimit", wintypes.DWORD),
                ("Affinity", ctypes.c_size_t),
                ("PriorityClass", wintypes.DWORD),
                ("SchedulingClass", wintypes.DWORD),
            ]

        class IO_COUNTERS(ctypes.Structure):
            _fields_ = [
                ("ReadOperationCount", ctypes.c_uint64),
                ("WriteOperationCount", ctypes.c_uint64),
                ("OtherOperationCount", ctypes.c_uint64),
                ("ReadTransferCount", ctypes.c_uint64),
                ("WriteTransferCount", ctypes.c_uint64),
                ("OtherTransferCount", ctypes.c_uint64),
            ]

        class JOBOBJECT_EXTENDED_LIMIT_INFORMATION(ctypes.Structure):
            _fields_ = [
                ("BasicLimitInformation", JOBOBJECT_BASIC_LIMIT_INFORMATION),
                ("IoInfo", IO_COUNTERS),
                ("ProcessMemoryLimit", ctypes.c_size_t),
                ("JobMemoryLimit", ctypes.c_size_t),
                ("PeakProcessMemoryUsed", ctypes.c_size_t),
                ("PeakJobMemoryUsed", ctypes.c_size_t),
            ]

        JobObjectExtendedLimitInformation = 9
        JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x00002000

        kernel32.CreateJobObjectW.restype = wintypes.HANDLE
        job = kernel32.CreateJobObjectW(None, None)
        if not job:
            return None

        info = JOBOBJECT_EXTENDED_LIMIT_INFORMATION()
        info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        res = kernel32.SetInformationJobObject(
            job,
            JobObjectExtendedLimitInformation,
            ctypes.byref(info),
            ctypes.sizeof(info),
        )
        if not res:
            kernel32.CloseHandle(job)
            return None

        kernel32.AssignProcessToJobObject(job, wintypes.HANDLE(int(proc._handle)))
        return job
    except Exception:
        return None


if __name__ == "__main__":
    import multiprocessing
    import multiprocessing.process
    if getattr(multiprocessing.process.current_process(), '_inheriting', False):
        pass
    else:
        # CRITICAL: torch.multiprocessing (used by RealtimeSTT) spawns child
        # processes via 'spawn' on Windows. Those children re-import __main__,
        # and without freeze_support() they would re-enter serve()/main().
        import torch.multiprocessing as _mp
        _mp.freeze_support()

        if len(sys.argv) >= 2 and sys.argv[1].lower() == "serve":
            # LAUNCHER MODE: Isolate the QProcess stdin pipe from Windows multiprocessing bugs.
            # Spawning multiprocessing workers directly from a QProcess pipe receiver
            # breaks the stdin handle (EOF) on Windows. We act as a thin proxy here.
            import subprocess
            import threading
            import os
            
            SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
            cmd = [sys.executable, __file__, "__impl_serve__"]
            env = os.environ.copy()
            env["PYTHONUNBUFFERED"] = "1"
            env["PYTHONUTF8"] = "1"  # Fix C++ faster-whisper UTF-8 -> cp1252 corruption
            
            p = subprocess.Popen(
                cmd,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                env=env
            )
            _job_handle = _bind_child_to_kill_on_close_job(p)
            
            def forward_stdin():
                try:
                    while True:
                        line = sys.stdin.buffer.readline()
                        if not line: break
                        p.stdin.write(line)
                        p.stdin.flush()
                except Exception: pass
                finally:
                    try: p.stdin.close()
                    except Exception: pass
                    # When the parent IDE closes its stdin pipe (shutdown/exit),
                    # give the child daemon up to 2s to exit gracefully, then terminate it
                    # so it never lingers as an orphan in the background.
                    try:
                        p.wait(timeout=2.0)
                    except Exception:
                        try: p.kill()
                        except Exception: pass

            def forward_stdout():
                diag = open(os.path.join(SCRIPT_DIR, 'proxy_stdout.log'), 'wb')
                try:
                    while True:
                        chunk = p.stdout.read1(4096)
                        if not chunk: break
                        diag.write(b'CHUNK: ' + chunk + b'\n---\n')
                        diag.flush()
                        sys.stdout.buffer.write(chunk)
                        sys.stdout.buffer.flush()
                except Exception as e:
                    try:
                        diag.write(f'ERROR: {e}\n'.encode())
                        diag.flush()
                    except Exception:
                        pass
                    try: p.kill()
                    except Exception: pass
                finally:
                    diag.close()

            def forward_stderr():
                try:
                    while True:
                        chunk = p.stderr.read1(4096)
                        if not chunk: break
                        sys.stderr.buffer.write(chunk)
                        sys.stderr.buffer.flush()
                except Exception: pass

            t_in = threading.Thread(target=forward_stdin, daemon=True)
            t_out = threading.Thread(target=forward_stdout, daemon=True)
            t_err = threading.Thread(target=forward_stderr, daemon=True)
            
            t_in.start()
            t_out.start()
            t_err.start()
            
            p.wait()
            sys.exit(p.returncode)

        elif len(sys.argv) >= 2 and sys.argv[1] == "__impl_serve__":
            # ACTUAL DAEMON MODE
            serve()
        else:
            main()

