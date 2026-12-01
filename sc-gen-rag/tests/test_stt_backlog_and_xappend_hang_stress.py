"""Stress and regression tests for the 2026-11-25 STT backlog/mute leak and 2-stage X-Append hang fixes.

Covers:
1. early_transcription_on_silence=0 in both AudioToTextRecorder configs (prevents Whisper pipe pile-up).
2. Rapid burst & duplicate on_final suppression (reproducing Block #6 / Block #9 duplicate).
3. Mute aborting an active recording (is_recording=True) while preserving post-speech transcription.
4. Two-stage cmd_cross_append emitting stage_progress (plan_start, reasoning, plan_done) & bounded timeouts.
5. Stage 1 error/timeout short-circuiting Stage 2 cleanly with rag_fallback + plan_error progress.
6. 10-prompt sequential queued drain stress test mixing timeouts, lean/two-stage modes, and clean completions.
7. C++ AiAssistWidget stage_progress & // API error: fast-fallback source checks.
"""

import ast
import json
import os
import sys
import threading
import time
from types import SimpleNamespace

import pytest

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
REPO_ROOT = os.path.abspath(os.path.join(SC_GEN_RAG_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import gui_backend
import llm_engine


@pytest.fixture(autouse=True)
def _reset_backend_state():
    """Reset dictation, composition state, and active request tracking around every test."""
    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None
    gui_backend._dictation_muted = False
    gui_backend._dictation_drop_active_recording = False
    gui_backend._dictation_session_id = 0
    gui_backend._composition_states.clear()
    gui_backend._pre_turn_composition_states.clear()
    gui_backend._composition_state_events.clear()
    gui_backend._design_ran_in_session.clear()
    gui_backend._tls.cancel_ctx = None
    with gui_backend._active_requests_lock:
        gui_backend._active_requests.clear()

    yield

    if gui_backend._dictation_active:
        try:
            gui_backend.cmd_stop_dictation({})
            if gui_backend._dictation_thread:
                gui_backend._dictation_thread.join(timeout=2.0)
        except Exception:
            pass
    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None
    gui_backend._dictation_muted = False
    gui_backend._dictation_drop_active_recording = False
    gui_backend._composition_states.clear()
    gui_backend._pre_turn_composition_states.clear()
    gui_backend._composition_state_events.clear()
    gui_backend._design_ran_in_session.clear()
    gui_backend._tls.cancel_ctx = None
    with gui_backend._active_requests_lock:
        gui_backend._active_requests.clear()


def _parse_stdout_events(raw_stdout: str) -> list[dict]:
    events = []
    for line in raw_stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            events.append(json.loads(line))
        except json.JSONDecodeError:
            pass
    return events


def test_early_transcription_disabled_in_backend():
    """Both AudioToTextRecorder configurations in gui_backend.py must set early_transcription_on_silence=0."""
    backend_path = os.path.join(SC_GEN_RAG_DIR, "gui_backend.py")
    with open(backend_path, "r", encoding="utf-8") as f:
        src = f.read()

    tree = ast.parse(src)
    found_values = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == "dict":
            for kw in node.keywords:
                if kw.arg == "early_transcription_on_silence":
                    assert isinstance(kw.value, ast.Constant), "Expected constant value for early_transcription_on_silence"
                    found_values.append(kw.value.value)

    assert len(found_values) == 2, f"Expected 2 AudioToTextRecorder dict configs, got {len(found_values)}"
    assert all(v == 0 for v in found_values), f"Expected early_transcription_on_silence=0 everywhere, got {found_values}"


def test_stt_duplicate_and_burst_deduplication_stress(mock_recorder_class, capture_daemon_stdout):
    """Simulate a 12-utterance Whisper burst with long and rapid short duplicates (Block #6 / #9 bug)."""
    from conftest import wait_for_recorder

    gui_backend.cmd_start_dictation({"model": "large-v3-turbo", "language": "pt"})
    recorder = wait_for_recorder(timeout=5.0)
    assert recorder is not None

    long_dup = (
        "Quer ouvir? Outono, vento só, brilho, lua, folhas juntas já "
        "Tem como você tirar do fone que a gente dos dois ouvirem? "
        "Peraí, só vou entrar lá no banho que a água quer virar Eu quero ouvir o resto, peraí."
    )
    burst = [
        "Entre peônias um jarro de vinho Eu bebo, vejo, bebo até o vermelho.",
        "Que lindo.",
        "Ergo a choupana entre as nuvens espessas Que o pó do mundo apague a marca dos meus passos.",
        long_dup,
        "Muito maneiro.",
        "Muito maneiro.",  # rapid short duplicate -> dropped
        "Ele vai gerando a partir do verso que você lê.",
        long_dup,  # delayed long duplicate (Block #6 -> Block #9) -> dropped
        "A ferro e fogo me marcaram, ferido me deixaram.",
        "Adicione reverb em todas as camadas.",
        "Reduza a frequência de corte para quinhentos hertz.",
        "Finalize todas as camadas com um fade longo.",
    ]
    for phrase in burst:
        recorder.inject_text(phrase)

    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        events = _parse_stdout_events(capture_daemon_stdout.getvalue())
        finals = [e for e in events if e.get("type") == "dictation_final"]
        drops = [e for e in events if e.get("type") == "debug" and "DROPPED (duplicate)" in e.get("msg", "")]
        if len(finals) == 10 and len(drops) == 2:
            break
        time.sleep(0.05)

    gui_backend.cmd_stop_dictation({})

    events = _parse_stdout_events(capture_daemon_stdout.getvalue())
    finals = [e["text"] for e in events if e.get("type") == "dictation_final"]
    drops = [e for e in events if e.get("type") == "debug" and "DROPPED (duplicate)" in e.get("msg", "")]

    expected = [
        burst[0], burst[1], burst[2], burst[3], burst[4],
        burst[6], burst[8], burst[9], burst[10], burst[11],
    ]
    assert finals == expected
    assert len(drops) == 2


def test_mute_mid_recording_aborts_and_drops_while_post_speech_preserves(monkeypatch, capture_daemon_stdout):
    """Normal mute preserves an in-flight utterance (never calls rec.abort()) and pauses mic on rec_stop;
    explicit abort_active=True skips GPU transcription via on_transcription_start() -> True and clears preview."""
    import types
    from conftest import wait_for_recorder

    state = {"rec": None}

    class ControllableRecorder:
        def __init__(self, *args, **kwargs):
            self.is_running = True
            self.is_recording = False
            self.abort_calls = 0
            self.clear_queue_calls = 0
            self.mic_states = []
            self.gpu_transcriptions = 0
            self._on_rec_start = kwargs.get("on_recording_start")
            self._on_rec_stop = kwargs.get("on_recording_stop")
            self._on_transcribe_start = kwargs.get("on_transcription_start")
            self._jobs = []
            state["rec"] = self

        def clear_audio_queue(self):
            self.clear_queue_calls += 1

        def set_microphone(self, on=True):
            self.mic_states.append(bool(on))

        def abort(self):
            self.abort_calls += 1
            self.is_recording = False

        def stop(self):
            self.is_running = False

        def shutdown(self):
            self.is_running = False

        def text(self, on_final):
            while self.is_running and not self._jobs:
                time.sleep(0.01)
            if not self.is_running:
                return ""
            job = self._jobs.pop(0)
            self.is_recording = True
            if self._on_rec_start:
                self._on_rec_start()
            job["started"].set()
            assert job["proceed"].wait(timeout=3.0)
            self.is_recording = False
            if self._on_rec_stop:
                self._on_rec_stop()
            aborted_by_cb = False
            if self._on_transcribe_start:
                aborted_by_cb = bool(self._on_transcribe_start(b"pcm"))
            if aborted_by_cb:
                final_txt = None
            else:
                self.gpu_transcriptions += 1
                final_txt = job["text"]
            if on_final:
                on_final(final_txt)
            job["done"].set()
            return final_txt or ""

    fake_mod = types.ModuleType("RealtimeSTT")
    fake_mod.AudioToTextRecorder = ControllableRecorder
    monkeypatch.setitem(sys.modules, "RealtimeSTT", fake_mod)
    try:
        import torch.multiprocessing  # noqa: F401
    except ImportError:
        pass

    # Pre-seed stale muted state to verify cmd_start_dictation resets it
    gui_backend._dictation_muted = True
    gui_backend.cmd_start_dictation({"model": "large-v3-turbo", "language": "pt"})
    assert gui_backend._dictation_muted is False
    rec = wait_for_recorder(timeout=5.0)
    assert rec is not None

    # Scenario A: Speech started unmuted, user clicks normal Mute during post-speech silence (is_recording=True)
    # -> MUST preserve utterance ("Batatinha..."), NEVER call rec.abort(), and pause mic on on_rec_stop!
    job_a = {
        "text": "Batatinha quando nasce espalha rama pelo chão.",
        "started": threading.Event(),
        "proceed": threading.Event(),
        "done": threading.Event(),
    }
    rec._jobs.append(job_a)
    assert job_a["started"].wait(timeout=2.0)
    assert rec.is_recording is True

    mute_res = gui_backend.cmd_mute_dictation({"muted": True})
    assert mute_res["status"] == "muted"
    assert rec.abort_calls == 0  # MUST NEVER call rec.abort() across threads
    assert gui_backend._dictation_drop_active_recording is False

    job_a["proceed"].set()
    assert job_a["done"].wait(timeout=2.0)
    assert rec.mic_states[-1] is False  # paused automatically on on_rec_stop
    assert rec.gpu_transcriptions == 1

    # Scenario B: Speech occurs while already muted (e.g. multitrack voice rec keeps mic open)
    # -> on_transcription_start returns True -> ZERO GPU Whisper work!
    job_muted = {
        "text": "Vamos fazer a transcrição agora, parece que ele deu uma travada.",
        "started": threading.Event(),
        "proceed": threading.Event(),
        "done": threading.Event(),
    }
    rec._jobs.append(job_muted)
    assert job_muted["started"].wait(timeout=2.0)
    job_muted["proceed"].set()
    assert job_muted["done"].wait(timeout=2.0)
    assert rec.gpu_transcriptions == 1  # still 1 — muted monologue NEVER hit GPU Whisper!

    # Unmute before Scenario C
    unmute_res = gui_backend.cmd_mute_dictation({"muted": False})
    assert unmute_res["status"] == "unmuted"
    assert rec.mic_states[-1] is True
    assert gui_backend._dictation_drop_active_recording is False

    # Scenario C: Explicit abort_active=True mid-recording skips GPU Whisper and emits preview_clear (no rec.abort())
    job_c = {
        "text": "Tem como você tirar do fone... vou entrar lá no banho...",
        "started": threading.Event(),
        "proceed": threading.Event(),
        "done": threading.Event(),
    }
    rec._jobs.append(job_c)
    assert job_c["started"].wait(timeout=2.0)
    gui_backend.cmd_mute_dictation({"muted": True, "abort_active": True})
    assert rec.abort_calls == 0
    assert gui_backend._dictation_drop_active_recording is True
    job_c["proceed"].set()
    assert job_c["done"].wait(timeout=2.0)
    assert rec.gpu_transcriptions == 1  # skipped GPU Whisper!

    gui_backend.cmd_stop_dictation({})
    assert gui_backend._dictation_muted is False

    events = _parse_stdout_events(capture_daemon_stdout.getvalue())
    finals = [e["text"] for e in events if e.get("type") == "dictation_final"]
    preview_clears = [e for e in events if e.get("type") == "dictation_preview_clear"]
    muted_events = [e for e in events if e.get("type") == "dictation_muted"]
    assert finals == ["Batatinha quando nasce espalha rama pelo chão."]
    assert len(preview_clears) >= 2
    assert any(e.get("muted") is True for e in muted_events)
    assert any(e.get("muted") is False for e in muted_events)


def test_two_stage_xappend_emits_stage_progress_and_reasoning_heartbeat(monkeypatch, capture_daemon_stdout):
    """Two-stage cmd_cross_append must emit plan_start, throttled reasoning heartbeats, plan_done, and stage timeouts."""
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"anthropic/claude-haiku-5.5": 1000000})
    monkeypatch.setattr(gui_backend, "_design_failsafe_lookup", lambda p="": "(Ndef(\\fbDesign, { Silent.ar(2) }).play;)")
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: None)

    recorded_calls = []

    class FakeCompletions:
        def create(self, **kwargs):
            recorded_calls.append(dict(kwargs))
            call_idx = len(recorded_calls)
            if call_idx == 1:
                # Stage 1 (plan): emits reasoning chunks first, then plan content
                return iter([
                    SimpleNamespace(
                        id="gen-plan-1",
                        model="anthropic/claude-haiku-5.5",
                        provider="Anthropic",
                        choices=[SimpleNamespace(delta=SimpleNamespace(content=None, reasoning="Planning zone 1... "))],
                        usage=None,
                    ),
                    SimpleNamespace(
                        id="gen-plan-1",
                        model="anthropic/claude-haiku-5.5",
                        provider="Anthropic",
                        choices=[SimpleNamespace(delta=SimpleNamespace(content=None, reasoning="Planning zone 2 and GUI tabs..."))],
                        usage=None,
                    ),
                    SimpleNamespace(
                        id="gen-plan-1",
                        model="anthropic/claude-haiku-5.5",
                        provider="Anthropic",
                        choices=[SimpleNamespace(delta=SimpleNamespace(content="# Design Plan\n- Zone 1: Wind"))],
                        usage=SimpleNamespace(prompt_tokens=100, completion_tokens=50, total_tokens=150, cost=0.0001),
                    ),
                ])
            # Stage 2 (code): emits reasoning chunk then valid SuperCollider code
            return iter([
                SimpleNamespace(
                    id="gen-code-2",
                    model="anthropic/claude-haiku-5.5",
                    provider="Anthropic",
                    choices=[SimpleNamespace(delta=SimpleNamespace(content=None, reasoning="Building SynthDefs..."))],
                    usage=None,
                ),
                SimpleNamespace(
                    id="gen-code-2",
                    model="anthropic/claude-haiku-5.5",
                    provider="Anthropic",
                    choices=[SimpleNamespace(delta=SimpleNamespace(content="(\ns.waitForBoot({\n    Ndef(\\windSynth, { Pan2.ar(PinkNoise.ar(0.05), 0) }).play;\n});\n)"))],
                    usage=SimpleNamespace(prompt_tokens=300, completion_tokens=120, total_tokens=420, cost=0.0002),
                ),
            ])

    class FakeOpenAI:
        def __init__(self, *args, **kwargs):
            self.chat = SimpleNamespace(completions=FakeCompletions())

        def close(self):
            pass

    monkeypatch.setattr(llm_engine, "OpenAI", FakeOpenAI)

    # Advance time.time() monotonically by 2.5s per call inside _generate_openai so the 2.0s throttle triggers deterministically
    fake_clock = {"t": 1000.0}

    def fake_time():
        fake_clock["t"] += 2.5
        return fake_clock["t"]

    monkeypatch.setattr(time, "time", fake_time)

    ctx = gui_backend._CancellationContext(job_id=1, request_id=77)
    gui_backend._tls.cancel_ctx = ctx
    res = gui_backend.cmd_cross_append({
        "prompt": "Outono, vento só, brilho, lua, folhas juntas",
        "mode": "design",
        "lean_prompt": False,
        "use_kb": False,
        "model": "openrouter:anthropic/claude-haiku-5.5",
    })

    assert len(recorded_calls) == 2
    assert recorded_calls[0]["timeout"] == 75.0
    assert recorded_calls[0]["stream"] is True
    assert recorded_calls[1]["timeout"] in (75.0, 110.0, 150.0)
    assert recorded_calls[1]["stream"] is True
    assert "Ndef(\\windSynth" in res["code"]
    assert "Design Plan" in res["plan"]

    events = _parse_stdout_events(capture_daemon_stdout.getvalue())
    stage_events = [e for e in events if e.get("type") == "stage_progress"]
    stages = [e["stage"] for e in stage_events]
    assert all(e["request_id"] == 77 for e in stage_events)
    assert "plan_start" in stages
    assert "reasoning" in stages
    assert "plan_done" in stages
    assert stages.index("plan_start") < stages.index("plan_done")

    stream_deltas = [e for e in events if e.get("type") == "stream_delta"]
    assert len(stream_deltas) >= 1
    assert all(e["target"] == "code" and e["request_id"] == 77 for e in stream_deltas)


def test_two_stage_stage1_error_short_circuits_stage2(monkeypatch, capture_daemon_stdout):
    """When Stage 1 fails or times out, Stage 2 must be skipped and plan_error + fallback returned immediately."""
    monkeypatch.setattr(gui_backend, "_design_failsafe_lookup", lambda p="": "(Ndef(\\subtractiveDesign, { Silent.ar(2) }).play;)")
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: None)
    monkeypatch.setattr(gui_backend, "_resolve_model", lambda k: ("openrouter", "anthropic/claude-haiku-5.5"))

    gen_calls = []

    class Stage1ErrorLLM:
        def __init__(self, provider=None, model_name=None, cancel_event=None):
            pass

        def generate(self, prompt, system_instruction=None, temperature=0.7, thinking_budget=0,
                     thinking_effort=None, on_delta=None, timeout=None, on_reasoning_progress=None):
            gen_calls.append({"timeout": timeout, "prompt": prompt[:60]})
            return "// API error: Request timed out.", {
                "error": "Request timed out.",
                "cost": 0.0,
                "time_s": 45.0,
                "in_tokens": 0,
                "out_tokens": 0,
            }

    monkeypatch.setattr(llm_engine, "LLMClient", Stage1ErrorLLM)

    ctx = gui_backend._CancellationContext(job_id=2, request_id=88)
    gui_backend._tls.cancel_ctx = ctx
    res = gui_backend.cmd_cross_append({
        "prompt": "Heavy 4-zone design synth",
        "mode": "design",
        "lean_prompt": False,
        "use_kb": False,
        "model": "openrouter:anthropic/claude-haiku-5.5",
    })

    assert len(gen_calls) == 1, "Stage 2 must NOT run after Stage 1 error"
    assert gen_calls[0]["timeout"] == 75.0
    assert res["code"] == ""
    assert "Ndef(\\subtractiveDesign" in res["rag_fallback"]
    assert res["last_stats"]["error"] == "Request timed out."
    assert res["last_stats"]["time_s"] == pytest.approx(45.0)

    events = _parse_stdout_events(capture_daemon_stdout.getvalue())
    stage_events = [e for e in events if e.get("type") == "stage_progress"]
    assert [e["stage"] for e in stage_events] == ["plan_start", "plan_error"]
    assert all(e["request_id"] == 88 for e in stage_events)


def test_10_prompt_queued_stress_with_timeout_and_fallback_drain(monkeypatch, capture_daemon_stdout):
    """Run 10 queued prompts sequentially through daemon contexts including timeouts/errors in design/compose/lean."""
    monkeypatch.setattr(gui_backend, "_rag_failsafe_lookup", lambda p, mode="append": f"(Ndef(\\ragFb_{mode}, {{ Silent.ar(2) }}).play;)")
    monkeypatch.setattr(gui_backend, "_design_failsafe_lookup", lambda p="": "(Ndef(\\subtractiveDesign, { Silent.ar(2) }).play;)")
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: None)
    monkeypatch.setattr(gui_backend, "_resolve_model", lambda k: ("openrouter", k.split(":", 1)[-1] or "openai/gpt-6-luna"))

    class StressMockLLM:
        def __init__(self, provider=None, model_name=None, cancel_event=None):
            self.model_name = model_name

        def generate(self, prompt, system_instruction=None, temperature=0.7, thinking_budget=0,
                     thinking_effort=None, on_delta=None, timeout=None, on_reasoning_progress=None):
            if "FAIL_STAGE1_TIMEOUT" in prompt:
                return "// API error: timed out", {"error": "timed out", "cost": 0.0, "time_s": 45.0, "in_tokens": 0, "out_tokens": 0}
            if "FAIL_STAGE2_API" in prompt and "APPROVED COMPOSITION PLAN" in prompt:
                return "// API error: upstream 504", {"error": "upstream 504", "cost": 0.0, "time_s": 12.0, "in_tokens": 0, "out_tokens": 0}
            if "FAIL_LEAN_API" in prompt:
                raise RuntimeError("lean socket closed")
            if "Task: Generate a composition plan" in prompt:
                return "# Plan\n- Cue 1", {"cost": 0.0001, "time_s": 0.01, "in_tokens": 10, "out_tokens": 10}
            idx = sum(1 for c in prompt if c == " ") % 97
            code = f"(\nNdef(\\stressLayer{idx}, {{ |freq=220, amp=0.1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }}).play;\n)"
            if on_delta:
                on_delta(code)
            return code, {"cost": 0.0002, "time_s": 0.02, "in_tokens": 20, "out_tokens": 20}

    monkeypatch.setattr(llm_engine, "LLMClient", StressMockLLM)

    queue = [
        {"prompt": "Entre peônias um jarro de vinho", "mode": "append", "lean_prompt": False},
        {"prompt": "Ergo a choupana", "mode": "append", "lean_prompt": False},
        {"prompt": "FAIL_STAGE1_TIMEOUT design synth", "mode": "design", "lean_prompt": False},
        {"prompt": "FAIL_STAGE2_API compose piece", "mode": "compose", "lean_prompt": False},
        {"prompt": "FAIL_LEAN_API generate cloud", "mode": "generate", "lean_prompt": True},
        {"prompt": "Muito maneiro", "mode": "append", "lean_prompt": False},
        {"prompt": "Ele vai gerando", "mode": "generate", "lean_prompt": False},
        {"prompt": "Outono vento só brilho lua", "mode": "design", "lean_prompt": True},
        {"prompt": "Pelas divindades", "mode": "compose", "lean_prompt": True},
        {"prompt": "A ferro e fogo me marcaram", "mode": "append", "lean_prompt": False},
    ]

    results = []
    for req_id, item in enumerate(queue, start=1):
        ctx = gui_backend._CancellationContext(job_id=req_id, request_id=req_id)
        with gui_backend._active_requests_lock:
            gui_backend._active_requests[ctx.job_id] = ctx
        gui_backend._tls.cancel_ctx = ctx
        try:
            payload = {
                "prompt": item["prompt"],
                "mode": item["mode"],
                "lean_prompt": item["lean_prompt"],
                "use_kb": False,
                "model": "openrouter:anthropic/claude-haiku-5.5",
            }
            res = gui_backend.cmd_cross_append(payload)
            results.append((item, res))
        finally:
            gui_backend._tls.cancel_ctx = None
            with gui_backend._active_requests_lock:
                gui_backend._active_requests.pop(ctx.job_id, None)

    with gui_backend._active_requests_lock:
        assert len(gui_backend._active_requests) == 0

    assert len(results) == 10
    # Index 2: Stage 1 error -> empty code + design fallback
    assert results[2][1]["code"] == ""
    assert "Ndef(\\subtractiveDesign" in results[2][1]["rag_fallback"]
    # Index 3: Stage 2 API error -> NOT wrapped in (...) by normalize_for_xappend
    assert results[3][1]["code"].startswith("// API error:")
    assert "Ndef(\\ragFb_compose" in results[3][1]["rag_fallback"]
    # Index 4: Lean API error -> NOT wrapped in (...) by normalize_for_xappend
    assert results[4][1]["code"].startswith("// Error in lean")
    assert "Ndef(\\ragFb_generate" in results[4][1]["rag_fallback"]
    # Successful entries all produced valid parenthesized SuperCollider blocks
    for idx in (0, 1, 5, 6, 7, 8, 9):
        code = results[idx][1]["code"].strip()
        assert code.startswith("(") and code.endswith(")"), f"Prompt #{idx} produced invalid block: {code[:80]}"


def test_cpp_widget_handles_stage_progress_and_api_error_fast_fallback():
    """Verify AiAssistWidget C++ handles stage_progress, dictation_muted, dictation_preview_clear, and API error fast-fallback."""
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()

    assert 'type == "stage_progress"' in cpp
    assert 'stage == QLatin1String("plan_done")' in cpp
    assert 'stage == QLatin1String("plan_error")' in cpp
    assert 'trimmedCode.startsWith(QStringLiteral("// API error:"))' in cpp
    assert 'trimmedCode.startsWith(QStringLiteral("// Error in lean"))' in cpp
    assert 'type == "dictation_muted"' in cpp
    assert 'type == "dictation_preview_clear"' in cpp
    assert 'tr("Dictation muted")' in cpp


def test_rapid_mute_unmute_stress_with_multitrack_voice_rec(monkeypatch, capture_daemon_stdout):
    """Stress-test 12 rapid mute/unmute cycles + muted monologues + multitrack voice rec active."""
    import types
    from conftest import wait_for_recorder

    class StressRecorder:
        def __init__(self, *args, **kwargs):
            self.is_running = True
            self.is_recording = False
            self.mic_on = True
            self.gpu_calls = 0
            self._on_rec_start = kwargs.get("on_recording_start")
            self._on_rec_stop = kwargs.get("on_recording_stop")
            self._on_transcribe_start = kwargs.get("on_transcription_start")
            self._queue = []

        def set_microphone(self, on=True):
            self.mic_on = bool(on)

        def clear_audio_queue(self):
            pass

        def stop(self):
            self.is_running = False

        def shutdown(self):
            self.is_running = False

        def text(self, on_final):
            while self.is_running and not self._queue:
                time.sleep(0.005)
            if not self.is_running:
                return ""
            item = self._queue.pop(0)
            self.is_recording = True
            if self._on_rec_start:
                self._on_rec_start()
            self.is_recording = False
            if self._on_rec_stop:
                self._on_rec_stop()
            skip = bool(self._on_transcribe_start(b"pcm")) if self._on_transcribe_start else False
            if skip:
                if on_final:
                    on_final(None)
                item["done"].set()
                return ""
            self.gpu_calls += 1
            if on_final:
                on_final(item["text"])
            item["done"].set()
            return item["text"]

    fake_mod = types.ModuleType("RealtimeSTT")
    fake_mod.AudioToTextRecorder = StressRecorder
    monkeypatch.setitem(sys.modules, "RealtimeSTT", fake_mod)
    try:
        import torch.multiprocessing  # noqa: F401
    except ImportError:
        pass

    gui_backend._voice_rec_active = False
    gui_backend.cmd_start_dictation({"model": "large-v3-turbo", "language": "pt"})
    rec = wait_for_recorder(timeout=5.0)
    assert rec is not None

    expected = []
    for i in range(6):
        # Unmuted utterance -> must transcribe
        gui_backend.cmd_mute_dictation({"muted": False})
        assert rec.mic_on is True
        ev1 = threading.Event()
        txt = f"Frase ativa numero {i} para testar o fluxo."
        rec._queue.append({"text": txt, "done": ev1})
        assert ev1.wait(timeout=2.0)
        expected.append(txt)

        # Muted monologue (normal mode: mic turns off; multitrack mode on odd i: mic stays on, GPU skipped)
        gui_backend._voice_rec_active = bool(i % 2 == 1)
        gui_backend.cmd_mute_dictation({"muted": True})
        if gui_backend._voice_rec_active:
            assert rec.mic_on is True
        else:
            assert rec.mic_on is False
        ev2 = threading.Event()
        rec._queue.append({"text": f"Conversa mutada longa numero {i}", "done": ev2})
        assert ev2.wait(timeout=2.0)

    gui_backend._voice_rec_active = False
    gui_backend.cmd_stop_dictation({})

    events = _parse_stdout_events(capture_daemon_stdout.getvalue())
    finals = [e["text"] for e in events if e.get("type") == "dictation_final"]
    assert finals == expected
    assert rec.gpu_calls == 6  # ZERO muted utterances reached GPU Whisper!


def test_stt_repetition_sanitizer_preserves_poetry_and_collapses_whisper_loops():
    """Pathological Whisper char/syllable loops (e.g. 400x 'r' on 'r-r-r-r-r-r-r eterno!') must be bounded."""
    hallucinated = "Ó rodas, ó engrenagens, R" + ("r" * 400) + " eterno!"
    sanitized = gui_backend._sanitize_stt_text(hallucinated)
    assert len(sanitized) < 60
    assert sanitized.startswith("Ó rodas, ó engrenagens, R")
    assert sanitized.endswith(" eterno!")

    normal_poetry = (
        "À dolorosa luz das grandes lâmpadas elétricas da fábrica, "
        "tenho febre e escrevo rangendo os dentes."
    )
    assert gui_backend._sanitize_stt_text(normal_poetry) == normal_poetry


def test_openai_streaming_enforces_total_wall_clock_deadline(monkeypatch):
    """Slow-trickling reasoning chunks must still fail promptly once total wall-clock timeout is exceeded."""
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"minimax/minimax-m3.1-flash": 1048576})

    class SlowReasoningStream:
        def __init__(self):
            self.closed = False

        def close(self):
            self.closed = True

        def __iter__(self):
            for i in range(100):
                yield SimpleNamespace(
                    id="gen-slow-1",
                    model="minimax/minimax-m3.1-flash",
                    provider="MiniMax",
                    choices=[SimpleNamespace(delta=SimpleNamespace(content=None, reasoning=f"thinking step {i}... "))],
                    usage=None,
                )

    stream_holder = {}

    class FakeCompletions:
        def create(self, **kwargs):
            s = SlowReasoningStream()
            stream_holder["stream"] = s
            return s

    class FakeOpenAI:
        def __init__(self, *args, **kwargs):
            self.chat = SimpleNamespace(completions=FakeCompletions())

        def close(self):
            pass

    monkeypatch.setattr(llm_engine, "OpenAI", FakeOpenAI)

    fake_clock = {"t": 1000.0}

    def fake_time():
        fake_clock["t"] += 15.0
        return fake_clock["t"]

    monkeypatch.setattr(time, "time", fake_time)

    client = llm_engine.LLMClient(provider="openrouter", model_name="minimax/minimax-m3.1-flash")
    text, stats = client.generate(
        "A dolorosa luz das grandes lâmpadas elétricas da fábrica",
        system_instruction="sys",
        on_delta=lambda _d: None,
        timeout=30.0,
    )
    assert text.startswith("// API error:")
    assert "wall-clock deadline exceeded" in text
    assert stream_holder["stream"].closed is True


def test_cpp_jev_timer_freezes_before_generation_timer():
    """classifyAndSubmitCrossAppend must freeze the [AUTO-SWITCH] timer before starting [SENDING - <MODE>]."""
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()

    assert 'finishXPromptTimer(usedFallback ? QStringLiteral("#e67e22") : QStringLiteral("#1abc9c"));' in cpp
    assert 'submitCrossAppendForBlock(prompt, chosenMode, isValidation, QDateTime::currentMSecsSinceEpoch(), false);' in cpp


def test_cpp_compose_failsafe_regressive_countdown_timer():
    """Compose RAG failsafe blocks must parse fixed-length Tdef duration and start a regressive countdown timer."""
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()
    with open(hpp_path, "r", encoding="utf-8") as f:
        hpp = f.read()

    assert "estimateComposeDurationSeconds" in hpp and "estimateComposeDurationSeconds" in cpp
    assert "startComposeFailsafeCountdown" in hpp and "startComposeFailsafeCountdown(code);" in cpp
    assert "updateComposeFailsafeCountdown" in cpp
    assert "stopComposeFailsafeCountdown" in cpp
    assert "mXComposeFailsafeTimerLabel" in hpp and "mXComposeFailsafeTimerLabel" in cpp


def test_normalize_for_xappend_fixes_silent_private_bus_master_play():
    """Ndef(\\foo).play(~privateBus); ... Ndef(\\foo).play; and master-only private bus play must rewrite to .play(0),
    and bus.index with master: 0 must rewrite to bus.asControlInput."""
    from code_validator import normalize_for_xappend

    # Case 1: adjacent private-bus + bare .play
    broken_adj = (
        "(\n"
        "Ndef(\\masterMixSede, { SinOsc.ar(220) * 0.1 });\n"
        "Ndef(\\masterMixSede).play(~sedeRecBuses.master);\n"
        "Ndef(\\masterMixSede).play; // Output directly to hardware stereo out\n"
        ")"
    )
    fixed, fixes = normalize_for_xappend(broken_adj, mode="compose")
    assert "Ndef(\\masterMixSede).play(0);" in fixed
    assert ".play(~sedeRecBuses.master)" not in fixed
    assert any(".play(0)" in f for f in fixes)

    # Case 2: non-adjacent (filter/sync in between) + master: 0 with bus.index
    broken_c7 = (
        "(\n"
        "~cfRecBuses = (a: Bus.audio(s, 2), master: 0);\n"
        "~cfRecBuses.keysValuesDo { |name, bus| if(bus.index != 0) { ~cfRecBufs[name] = Buffer.alloc(s, 65536, 2) } };\n"
        "Ndef(\\masterMix, { SinOsc.ar(220) * 0.1 });\n"
        "Ndef(\\masterMix).play(~cfRecBuses.master);\n"
        "s.sync;\n"
        "Ndef(\\masterMix)[10] = \\filter -> { |in| in };\n"
        "Ndef(\\masterMix).play;\n"
        ")"
    )
    fixed2, fixes2 = normalize_for_xappend(broken_c7, mode="compose")
    assert "Ndef(\\masterMix).play(0);" in fixed2
    assert ".play(~cfRecBuses.master)" not in fixed2
    assert "bus.index" not in fixed2
    assert "bus.asControlInput" in fixed2
    assert any("asControlInput" in f for f in fixes2)


def test_cpp_queue_button_and_fallback_state_sync():
    """Verify Queue button above Cancel, per-item queue cancel, and mXFallbackInFlight + synchronous reset_composition_state."""
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()
    with open(hpp_path, "r", encoding="utf-8") as f:
        hpp = f.read()

    assert "mQueueBtn" in hpp and "onQueueClicked" in hpp
    assert "cancelActivePromptOnly" in hpp and "cancelActivePromptOnly" in cpp
    assert "queueCancelCol->addWidget(mQueueBtn);" in cpp
    assert "queueCancelCol->addWidget(mCancelBtn);" in cpp
    assert "mXFallbackInFlight" in hpp and "mXFallbackInFlight = true;" in cpp
    assert 'runBackendCommand("reset_composition_state", cmd,' in cpp
