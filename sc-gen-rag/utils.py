import os
import config

# NOTE: Google API imports (google.auth, google_auth_oauthlib, googleapiclient)
# are lazy-loaded inside get_docs_service() to avoid ~5.8s import penalty on
# every backend invocation. They are only needed for Google Docs sync.

def get_docs_service(allow_interactive=True):
    """Build and return an authenticated Google Docs API service.
    
    Args:
        allow_interactive: If False, never launch a browser OAuth flow.
            Returns None instead when credentials can't be silently refreshed.
            Use False during IDE shutdown to avoid orphaned browser tabs.
    """
    from google.auth.transport.requests import Request
    from google.oauth2.credentials import Credentials
    from google_auth_oauthlib.flow import InstalledAppFlow
    from googleapiclient.discovery import build

    creds = None
    if os.path.exists(config.TOKEN_FILE):
        creds = Credentials.from_authorized_user_file(config.TOKEN_FILE, config.DOCS_SCOPES)
    
    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            try:
                creds.refresh(Request())
            except Exception as e:
                print(f"Token refresh failed ({e}).", flush=True)
                if os.path.exists(config.TOKEN_FILE):
                    os.remove(config.TOKEN_FILE)
                creds = None

        if not creds or not creds.valid:
            if not allow_interactive:
                print("Skipping Google Docs sync (credentials expired, interactive auth disabled).", flush=True)
                return None
            if not os.path.exists(config.CREDENTIALS_FILE):
                print(f"Error: {config.CREDENTIALS_FILE} not found.")
                return None
            flow = InstalledAppFlow.from_client_secrets_file(config.CREDENTIALS_FILE, config.DOCS_SCOPES)
            creds = flow.run_local_server(port=0)

        with open(config.TOKEN_FILE, 'w') as token:
            token.write(creds.to_json())

    return build('docs', 'v1', credentials=creds)

def append_to_google_doc(text_content):
    service = get_docs_service()
    if not service: return False
    try:
        requests = [{'insertText': {'text': text_content, 'endOfSegmentLocation': {'segmentId': ''}}}]
        service.documents().batchUpdate(documentId=config.DOCUMENT_ID, body={'requests': requests}).execute()
        return True
    except Exception as e:
        print(f"Error writing to Google Doc: {e}")
        return False

def append_to_local_file(filename, text_content):
    try:
        prefix = "\n\n" if os.path.exists(filename) and os.path.getsize(filename) > 0 else ""
        with open(filename, 'a', encoding='utf-8') as f:
            f.write(prefix + text_content)
        return True
    except Exception as e:
        print(f"Error writing to local file {filename}: {e}")
        return False

def get_multiline_input(prompt_text):
    print(f"\n{prompt_text}\n" + "-"*40 + "\n(Press Enter twice to finish)\n" + "-"*40)
    lines = []
    empty_count = 0
    while True:
        try:
            line = input()
            if line.strip() == '':
                empty_count += 1
                if empty_count >= 2:
                    break
                lines.append(line)
            else:
                empty_count = 0
                lines.append(line)
        except EOFError: break
    # Strip trailing empty lines
    while lines and lines[-1].strip() == '':
        lines.pop()
    return "\n".join(lines)

def load_system_instruction():
    if os.path.exists(config.SYSTEM_TEXT_FILE):
        with open(config.SYSTEM_TEXT_FILE, 'r', encoding='utf-8') as f:
            sys_instr = f.read().strip()
    else:
        sys_instr = "You are an expert SuperCollider programmer."

    if os.path.exists(config.IMPROVEMENTS_FILE):
        try:
            with open(config.IMPROVEMENTS_FILE, 'r', encoding='utf-8') as f:
                improvements = f.read().strip()
                if improvements:
                    sys_instr += f"\n\n=== SYSTEM IMPROVEMENTS ===\n{improvements}"
                    print(f" > Loaded system improvements.")
        except Exception: pass
    return sys_instr

LOGS_DIR = os.environ.get("SC_LOGS_DIR", "use-logs")
SESSION_MAP_FILE = ".session_map.json"
ACTIVE_SESSION_POINTER = ".active_session.txt"
# Prefix for file-specific stats: .stats_<log_filename_no_ext>.json
STATS_PREFIX = ".stats_"

def init_session_log(active_file=None):
    """Bootstraps a session log for a specific file or as a default.
    Returns the log filename.
    """
    import datetime
    import os
    import json
    
    os.makedirs(LOGS_DIR, exist_ok=True)
    now = datetime.datetime.now()
    
    # Generate unique log name
    base_name = now.strftime("%Y-%m-%d_%H-%M")
    final_name = base_name + ".md"
    counter = 1
    while os.path.exists(os.path.join(LOGS_DIR, final_name)):
        final_name = f"{base_name}_{counter}.md"
        counter += 1
    
    final_path = os.path.join(LOGS_DIR, final_name)
    
    # If active_file is provided, map it
    if active_file:
        _update_session_map(active_file, final_name)
    
    # Update the global "current" pointer for backward compatibility/legacy calls
    pointer_path = os.path.join(LOGS_DIR, ACTIVE_SESSION_POINTER)
    with open(pointer_path, 'w', encoding='utf-8') as f:
        f.write(final_name)
        
    # Append a boot header
    header = f"# SuperCollider AI Session Log\n"
    if active_file:
        header += f"*Target File: {active_file}*\n"
    header += f"*Session started: {now.strftime('%Y-%m-%d %H:%M:%S')}*\n---\n"
    append_to_local_file(final_path, header)
    
    return final_name


def _update_session_map(scd_path, log_name):
    import json
    map_path = os.path.join(LOGS_DIR, SESSION_MAP_FILE)
    session_map = {}
    if os.path.exists(map_path):
        try:
            with open(map_path, 'r', encoding='utf-8') as f:
                session_map = json.load(f)
        except Exception: pass
    
    session_map[scd_path] = log_name
    with open(map_path, 'w', encoding='utf-8') as f:
        json.dump(session_map, f, indent=2)


def _get_active_session_log_path(active_file=None):
    """Resolves the session log path for the given file or the global active one."""
    import os
    import json
    
    if active_file:
        map_path = os.path.join(LOGS_DIR, SESSION_MAP_FILE)
        if os.path.exists(map_path):
            try:
                with open(map_path, 'r', encoding='utf-8') as f:
                    session_map = json.load(f)
                    if active_file in session_map:
                        return os.path.join(LOGS_DIR, session_map[active_file])
            except Exception: pass
        
        # Not mapped yet. If the session map is completely empty, claim
        # the bootstrap session that init_session created; otherwise this
        # is a second/third file that should get its own fresh log.
        map_path = os.path.join(LOGS_DIR, SESSION_MAP_FILE)
        session_map = {}
        if os.path.exists(map_path):
            try:
                with open(map_path, 'r', encoding='utf-8') as f:
                    session_map = json.load(f)
            except Exception:
                pass

        pointer_path = os.path.join(LOGS_DIR, ACTIVE_SESSION_POINTER)
        if os.path.exists(pointer_path):
            with open(pointer_path, 'r', encoding='utf-8') as f:
                name = f.read().strip()
                if name and name not in session_map.values():
                    # Claim the current unclaimed/bootstrap session for this newly saved file
                    _update_session_map(active_file, name)
                    log_path = os.path.join(LOGS_DIR, name)
                    if os.path.exists(log_path):
                        try:
                            with open(log_path, 'r', encoding='utf-8') as lf:
                                content = lf.read()
                            if "*Target File:" not in content and content.startswith("# SuperCollider AI Session Log\n"):
                                content = content.replace(
                                    "# SuperCollider AI Session Log\n",
                                    f"# SuperCollider AI Session Log\n*Target File: {active_file}*\n",
                                    1,
                                )
                                with open(log_path, 'w', encoding='utf-8') as lf:
                                    lf.write(content)
                        except Exception:
                            pass
                    return log_path
        
        # Create a brand-new session log for this file
        return os.path.join(LOGS_DIR, init_session_log(active_file))

    # Legacy: use the global pointer
    pointer_path = os.path.join(LOGS_DIR, ACTIVE_SESSION_POINTER)
    if os.path.exists(pointer_path):
        with open(pointer_path, 'r', encoding='utf-8') as f:
            name = f.read().strip()
            if name:
                return os.path.join(LOGS_DIR, name)
                
    # Ultimate fallback
    return os.path.join(LOGS_DIR, init_session_log())


def sync_pending_logs_to_google_docs(allow_interactive=True, only_filename=None, max_seconds=None):
    """Sync any finalized (non-active) session log files to Google Docs.

    Args:
        allow_interactive: If True, may open a browser for OAuth if needed.
            Set False during shutdown to avoid orphaned browser tabs.
        only_filename: Optional log filename (e.g. '2026-11-18_12-42.md'). When set,
            ONLY that specific session log is synced (used during IDE shutdown so we
            never block on a backlog of historical benchmark logs).
        max_seconds: Optional time budget in seconds for the sync loop.
    """
    import os
    import time
    t0 = time.monotonic()
    service = get_docs_service(allow_interactive=allow_interactive)
    if not service:
        return False

    synced_tracker = os.path.join(LOGS_DIR, ".synced_logs")
    synced_set = set()
    if os.path.exists(synced_tracker):
        with open(synced_tracker, 'r', encoding='utf-8') as f:
            synced_set = set(line.strip() for line in f if line.strip())

    # Protect the currently active session log file pointer from being prematurely synced
    active_filename = None
    pointer_path = os.path.join(LOGS_DIR, ACTIVE_SESSION_POINTER)
    if os.path.exists(pointer_path):
        with open(pointer_path, 'r', encoding='utf-8') as f:
            active_filename = f.read().strip()

    if only_filename:
        all_logs = [only_filename] if os.path.exists(os.path.join(LOGS_DIR, only_filename)) else []
    else:
        all_logs = sorted([f for f in os.listdir(LOGS_DIR)
                           if f.endswith(".md") and not f.startswith(".")])
    synced_count = 0
    for log_file in all_logs:
        if max_seconds is not None and (time.monotonic() - t0) >= max_seconds:
            print(f"Google Docs sync time budget ({max_seconds}s) reached; deferring remaining logs to next startup.", flush=True)
            break

        # Don't sync the currently open live session log
        if log_file == active_filename:
            continue

        if log_file not in synced_set:
            log_path = os.path.join(LOGS_DIR, log_file)
            try:
                with open(log_path, 'r', encoding='utf-8') as f:
                    content = f.read()

                if "USE CASE:" not in content:
                    print(f"Skipping empty session log ({log_file}).", flush=True)
                    synced_set.add(log_file)
                    with open(synced_tracker, 'a', encoding='utf-8') as f:
                        f.write(log_file + "\n")
                    continue

                header = (
                    f"\n\n{'=' * 50}\n"
                    f"SESSION LOG: {log_file.replace('.md', '')}\n"
                    f"{'=' * 50}\n\n"
                )
                print(f"Syncing session log ({log_file}) to Google Docs...", flush=True)
                if append_to_google_doc(header + content):
                    synced_set.add(log_file)
                    with open(synced_tracker, 'a', encoding='utf-8') as f:
                        f.write(log_file + "\n")
                    synced_count += 1
            except Exception as e:
                print(f"Failed to sync {log_file}: {e}", flush=True)

    if synced_count:
        print(f"Synced {synced_count} session log(s) to Google Docs.", flush=True)
    return True


def _format_usd(cost: float) -> str:
    """Format USD cost preserving micro-costs while keeping standard .5f formatting for >= $0.00001."""
    if cost == 0.0 or abs(cost) >= 1e-5:
        return f"${cost:.5f}"
    return f"${cost:.7f}"


def append_to_session_log(command, system_prompt, user_prompt, response, stats_dict, model="", active_file=None):
    """Append contextually to a file-bound session log (thread-safe for parallel API lanes)."""
    with _get_trace_lock():
        return _append_to_session_log_unlocked(
            command, system_prompt, user_prompt, response, stats_dict, model=model, active_file=active_file
        )


def _append_to_session_log_unlocked(command, system_prompt, user_prompt, response, stats_dict, model="", active_file=None):
    """Internal unlocked implementation of append_to_session_log."""
    import datetime
    import os
    import json
    
    stats_dict = stats_dict or {}
    log_path = _get_active_session_log_path(active_file)
    log_filename = os.path.basename(log_path)
    
    now = datetime.datetime.now()
    timestamp = now.strftime("%Y-%m-%d %H:%M:%S")

    # Update session stats (file-bound)
    stats_name = STATS_PREFIX + log_filename.replace(".md", ".json")
    stats_path = os.path.join(LOGS_DIR, stats_name)
    
    session_stats = {
        "total_cost": 0.0,
        "total_prompt_cost": 0.0,
        "total_completion_cost": 0.0,
        "total_time": 0.0,
        "total_energy": 0.0,
        "total_gwp": 0.0,
        "total_adpe": 0.0,
        "total_pe": 0.0,
        "total_wcf": 0.0,
        "providers": {},
        "generations": [],
    }
    if os.path.exists(stats_path):
        try:
            with open(stats_path, 'r', encoding='utf-8') as f:
                session_stats = json.load(f)
        except Exception: pass
            
    in_tok = int(stats_dict.get('in_tokens', 0) or 0)
    out_tok = int(stats_dict.get('out_tokens', 0) or 0)
    reasoning_tok = int(stats_dict.get('reasoning_tokens', 0) or 0)
    cached_tok = int(stats_dict.get('cached_tokens', 0) or 0)
    cache_write_tok = int(stats_dict.get('cache_write_tokens', 0) or 0)
    time_s = float(stats_dict.get('time_s', 0.0) or 0.0)
    cost = float(stats_dict.get('cost', 0.0) or 0.0)
    prompt_cost = float(stats_dict.get('prompt_cost', 0.0) or 0.0)
    completion_cost = float(stats_dict.get('completion_cost', 0.0) or 0.0)
    
    # EcoLogits and Context metrics
    energy = float(stats_dict.get('energy_kwh', 0.0) or 0.0)
    wcf_l = float(stats_dict.get('wcf_l', stats_dict.get('wcf_m3', 0.0)) or 0.0)
    ctx_limit = int(stats_dict.get('context_limit', 0) or 0)
    
    # Fallback flags
    cost_fb = bool(stats_dict.get('cost_fb', False))
    ctx_fb = bool(stats_dict.get('context_fb', False))
    eco_fb = bool(stats_dict.get('eco_fb', False))

    session_stats["total_cost"] = session_stats.get("total_cost", 0.0) + cost
    session_stats["total_prompt_cost"] = session_stats.get("total_prompt_cost", 0.0) + prompt_cost
    session_stats["total_completion_cost"] = session_stats.get("total_completion_cost", 0.0) + completion_cost
    session_stats["total_time"] = session_stats.get("total_time", 0.0) + time_s
    session_stats["total_energy"] = session_stats.get("total_energy", 0.0) + energy
    session_stats["total_gwp"] = session_stats.get("total_gwp", 0.0) + float(stats_dict.get('gwp_kg', 0.0) or 0.0)
    session_stats["total_adpe"] = session_stats.get("total_adpe", 0.0) + float(stats_dict.get('adpe_kg', 0.0) or 0.0)
    session_stats["total_pe"] = session_stats.get("total_pe", 0.0) + float(stats_dict.get('pe_mj', 0.0) or 0.0)
    session_stats["total_wcf"] = session_stats.get("total_wcf", 0.0) + wcf_l
    session_stats["wcf_unit"] = "L"
    
    # Track if ANY call in the session used a fallback
    session_stats["any_cost_fb"] = session_stats.get("any_cost_fb", False) or cost_fb
    session_stats["any_ctx_fb"] = session_stats.get("any_ctx_fb", False) or ctx_fb
    session_stats["any_eco_fb"] = session_stats.get("any_eco_fb", False) or eco_fb
    
    provider_key = model if model else "unknown"
    if "providers" not in session_stats:
        session_stats["providers"] = {}

    if provider_key not in session_stats["providers"]:
        session_stats["providers"][provider_key] = {
            "calls": 0, "cost": 0.0, "prompt_cost": 0.0, "completion_cost": 0.0,
            "time": 0.0, "in_tokens": 0, "out_tokens": 0,
            "reasoning_tokens": 0, "cached_tokens": 0, "cache_write_tokens": 0,
            "energy_kwh": 0.0, "gwp_kg": 0.0, "adpe_kg": 0.0, "pe_mj": 0.0, "wcf_l": 0.0,
            "context_limit": ctx_limit,
            "cost_fb": False, "context_fb": False, "eco_fb": False,
            "cost_sources": [], "eco_sources": [], "eco_models": [], "upstream_providers": [],
        }
        
    p_stats = session_stats["providers"][provider_key]
    p_stats["calls"] = p_stats.get("calls", 0) + 1
    p_stats["cost"] = p_stats.get("cost", 0.0) + cost
    p_stats["prompt_cost"] = p_stats.get("prompt_cost", 0.0) + prompt_cost
    p_stats["completion_cost"] = p_stats.get("completion_cost", 0.0) + completion_cost
    p_stats["time"] = p_stats.get("time", 0.0) + time_s
    p_stats["in_tokens"] = p_stats.get("in_tokens", 0) + in_tok
    p_stats["out_tokens"] = p_stats.get("out_tokens", 0) + out_tok
    p_stats["reasoning_tokens"] = p_stats.get("reasoning_tokens", 0) + reasoning_tok
    p_stats["cached_tokens"] = p_stats.get("cached_tokens", 0) + cached_tok
    p_stats["cache_write_tokens"] = p_stats.get("cache_write_tokens", 0) + cache_write_tok
    p_stats["energy_kwh"] = p_stats.get("energy_kwh", 0.0) + energy
    p_stats["gwp_kg"] = p_stats.get("gwp_kg", 0.0) + float(stats_dict.get('gwp_kg', 0.0) or 0.0)
    p_stats["adpe_kg"] = p_stats.get("adpe_kg", 0.0) + float(stats_dict.get('adpe_kg', 0.0) or 0.0)
    p_stats["pe_mj"] = p_stats.get("pe_mj", 0.0) + float(stats_dict.get('pe_mj', 0.0) or 0.0)
    p_stats["wcf_l"] = p_stats.get("wcf_l", p_stats.get("wcf_m3", 0.0)) + wcf_l
    p_stats["context_limit"] = ctx_limit
    
    # Group-level fallback & provenance tracking
    p_stats["cost_fb"] = p_stats.get("cost_fb", False) or cost_fb
    p_stats["context_fb"] = p_stats.get("context_fb", False) or ctx_fb
    p_stats["eco_fb"] = p_stats.get("eco_fb", False) or eco_fb
    for field_name, stat_key in (
        ("cost_sources", "cost_source"),
        ("eco_sources", "eco_source"),
        ("eco_models", "eco_model"),
        ("upstream_providers", "upstream_provider"),
    ):
        val = stats_dict.get(stat_key)
        if val:
            existing = p_stats.setdefault(field_name, [])
            if val not in existing:
                existing.append(val)

    if stats_dict:
        gen_record = {
            "timestamp": timestamp,
            "command": command,
            "model": provider_key,
            "in_tokens": in_tok,
            "out_tokens": out_tok,
            "reasoning_tokens": reasoning_tok,
            "cached_tokens": cached_tok,
            "cache_write_tokens": cache_write_tok,
            "time_s": time_s,
            "cost": cost,
            "cost_fb": cost_fb,
            "context_limit": ctx_limit,
            "context_fb": ctx_fb,
            "energy_kwh": energy,
            "gwp_kg": float(stats_dict.get('gwp_kg', 0.0) or 0.0),
            "adpe_kg": float(stats_dict.get('adpe_kg', 0.0) or 0.0),
            "pe_mj": float(stats_dict.get('pe_mj', 0.0) or 0.0),
            "wcf_l": wcf_l,
            "eco_fb": eco_fb,
        }
        for opt_key in (
            "ttft_s", "prompt_cost", "completion_cost", "cost_source",
            "eco_source", "eco_model", "eco_warnings", "impact_ranges",
            "openrouter_id", "upstream_provider",
        ):
            if opt_key in stats_dict and stats_dict[opt_key] is not None:
                gen_record[opt_key] = stats_dict[opt_key]
        session_stats.setdefault("generations", []).append(gen_record)

    try:
        with open(stats_path, 'w', encoding='utf-8') as f:
            json.dump(session_stats, f, indent=2)
    except Exception as e:
        print(f"Failed to write session stats: {e}")

    # Log format with EcoLogits (WCF reported in Liters L per EcoLogits spec)
    impact_info = ""
    if 'energy_kwh' in stats_dict:
        ranges = stats_dict.get('impact_ranges') or {}
        def _fmt_range(key, fmt):
            r = ranges.get(key)
            if isinstance(r, dict) and 'min' in r and 'max' in r:
                return f" (range: {format(r['min'], fmt)}..{format(r['max'], fmt)})"
            return ""

        impact_info = (
            f"**Environmental Impact:**\n"
            f"- Energy: {stats_dict['energy_kwh']:.6f} kWh{_fmt_range('energy_kwh', '.6f')}\n"
            f"- GWP: {stats_dict.get('gwp_kg', 0):.6f} kgCO2eq{_fmt_range('gwp_kg', '.6f')}\n"
            f"- ADPE: {stats_dict.get('adpe_kg', 0):.6e} kgSbeq{_fmt_range('adpe_kg', '.6e')}\n"
            f"- PE: {stats_dict.get('pe_mj', 0):.4f} MJ{_fmt_range('pe_mj', '.4f')}\n"
            f"- WCF: {wcf_l:.6f} L{_fmt_range('wcf_l', '.6f')}\n"
            f"*(Note: {stats_dict.get('environmental_estimated_flag', 'Measured')})*\n\n"
        )

    ctx_usage = stats_dict.get('context_usage_pct', 0.0)
    ctx_tag = " [fallback]" if ctx_fb else ""
    ctx_info = f"\n**Context Window:** {in_tok + out_tok} / {ctx_limit} ({ctx_usage:.2f}%){ctx_tag}\n"

    temp = stats_dict.get('temperature', 0.7)
    temp_str = "N/A" if temp is None else str(temp)
    token_info = f"In {in_tok} / Out {out_tok}"
    token_details = []
    if reasoning_tok:
        token_details.append(f"reasoning: {reasoning_tok}")
    if cached_tok:
        token_details.append(f"cached: {cached_tok}")
    if cache_write_tok:
        token_details.append(f"cache_write: {cache_write_tok}")
    if token_details:
        token_info += f" ({', '.join(token_details)})"

    cost_tag = " [fallback]" if cost_fb else ""
    cost_info = f"{_format_usd(cost)}{cost_tag} | {time_s}s | Temp: {temp_str}"
    if stats_dict.get('thinking_effort'):
        cost_info += f" | Think: {stats_dict['thinking_effort']}"
    if stats_dict.get('ttft_s') is not None:
        cost_info += f" | TTFT: {stats_dict['ttft_s']}s"

    provenance_parts = []
    if stats_dict.get('upstream_provider'):
        provenance_parts.append(f"Upstream: {stats_dict['upstream_provider']}")
    if stats_dict.get('cost_source'):
        provenance_parts.append(f"Cost Source: {stats_dict['cost_source']}")
    if stats_dict.get('openrouter_id'):
        provenance_parts.append(f"OpenRouter ID: `{stats_dict['openrouter_id']}`")
    provenance_line = f"**Provenance:** {' | '.join(provenance_parts)}\n" if provenance_parts else ""

    kb_section = ""
    clean_sys = system_prompt
    if "=== Knowledge Base ===" in system_prompt:
        parts = system_prompt.split("=== Knowledge Base ===")
        clean_sys = parts[0].strip()
        kb_section = f"**Knowledge Base RAG Used:**\n```text\n{parts[1].strip()}\n```\n\n"

    entry = (
        f"\n## [{timestamp}] USE CASE: {command.upper()} | MODEL: {model}\n"
        f"**Cost & Token Usage:** {token_info} | {cost_info}"
        f"{ctx_info}"
        f"{provenance_line}\n"
        f"{impact_info}"
        f"**System Guidance:**\n```text\n{clean_sys}\n```\n\n"
        f"{kb_section}"
        f"**User Prompt & Subtext:**\n```text\n{user_prompt}\n```\n\n"
        f"**Final Answer/Output:**\n```supercollider\n{response}\n```\n\n---\n"
    )
    append_to_local_file(log_path, entry)
    return True


def get_session_stats_summary(active_file=None):
    """Reads file-specific stats and returns the stats dict."""
    import os
    import json
    
    log_path = _get_active_session_log_path(active_file)
    log_filename = os.path.basename(log_path)
    stats_name = STATS_PREFIX + log_filename.replace(".md", ".json")
    stats_path = os.path.join(LOGS_DIR, stats_name)
    
    if not os.path.exists(stats_path):
        return {"total_cost": 0.0, "total_time": 0.0, "total_energy": 0.0, "total_gwp": 0.0, "total_adpe": 0.0, "total_pe": 0.0, "total_wcf": 0.0, "providers": {}}
    
    try:
        with open(stats_path, 'r', encoding='utf-8') as f:
            return json.load(f)
    except Exception:
        return {"total_cost": 0.0, "total_time": 0.0, "total_energy": 0.0, "total_gwp": 0.0, "total_adpe": 0.0, "total_pe": 0.0, "total_wcf": 0.0, "providers": {}}


def finalize_session_log(process_fixes, sync_to_docs=True):
    """Teardown phase explicitly called when closing SC IDE.
    Closes the active session pointer and optionally syncs only the active session log
    with a short 3s budget (full background sync happens asynchronously on IDE startup).
    """
    import os

    active_filename = None
    pointer_path = os.path.join(LOGS_DIR, ACTIVE_SESSION_POINTER)
    if os.path.exists(pointer_path):
        with open(pointer_path, 'r', encoding='utf-8') as f:
            active_filename = f.read().strip()
        # The session has ended, destroy the pointer
        os.remove(pointer_path)

    print(f"Closed session log {active_filename}", flush=True)

    if sync_to_docs and active_filename:
        try:
            sync_pending_logs_to_google_docs(
                allow_interactive=False,
                only_filename=active_filename,
                max_seconds=3.0,
            )
        except Exception as e:
            print(f"Google Docs shutdown sync failed: {e}", flush=True)

    return active_filename


def get_session_history_entries(active_file=None):
    """Parse the file-bound session log and return UI-friendly log entries."""
    import re
    import os
    log_path = _get_active_session_log_path(active_file)
    if not os.path.exists(log_path):
        return []

    entries = []
    try:
        with open(log_path, 'r', encoding='utf-8') as f:
            content = f.read()

        # Split by entry headers — more robust than '---' since responses can contain '---'
        raw_blocks = re.split(r'(?=\n## \[)', content)
        for block in raw_blocks:
            if not block.strip():
                continue

            # We are parsing:
            # ## [YYYY-MM-DD HH:MM:SS] USE CASE: COMMAND | MODEL: model_name
            header_match = re.search(r"## \[(.*?)\] USE CASE: (.*?) \| MODEL: (.*)", block)
            if not header_match:
                continue

            timestamp = header_match.group(1).strip()
            command = header_match.group(2).strip()
            model = header_match.group(3).strip()

            # Parse user prompt
            user_prompt = ""
            user_match = re.search(r"\*\*User Prompt & Subtext:\*\*\n```text\n(.*?)\n```", block, re.DOTALL)
            if user_match:
                user_prompt = user_match.group(1).strip()

            # Parse response — accept any code fence language (plan text is not supercollider)
            response = ""
            resp_match = re.search(r"\*\*Final Answer/Output:\*\*\n```\w*\n(.*?)\n```", block, re.DOTALL)
            if resp_match:
                response = resp_match.group(1).strip()

            if user_prompt or response:
                entries.append({
                    "timestamp": timestamp,
                    "command": command,
                    "model": model,
                    "user_prompt": user_prompt,
                    "response": response
                })
    except Exception as e:
        print(f"Error parsing session history: {e}")

    return entries


_TRACE_LOCK = None


def _get_trace_lock():
    global _TRACE_LOCK
    if _TRACE_LOCK is None:
        import threading
        _TRACE_LOCK = threading.Lock()
    return _TRACE_LOCK


def append_trace_event(event_type, data=None, active_file=None, write_markdown_note=False, markdown_summary=""):
    """Append a structured JSONL performance/hardware/sequencer observability event
    bound to the active thesis research session log (`use-logs/.trace_<session>.jsonl`)."""
    import datetime
    import json
    import os
    import time

    try:
        log_path = _get_active_session_log_path(active_file)
        log_dir = os.path.dirname(log_path) or LOGS_DIR
        os.makedirs(log_dir, exist_ok=True)
        log_filename = os.path.basename(log_path)
        trace_name = ".trace_" + log_filename.replace(".md", ".jsonl")
        trace_path = os.path.join(log_dir, trace_name)

        now_dt = datetime.datetime.now()
        record = {
            "ts_iso": now_dt.isoformat(timespec="milliseconds"),
            "epoch_ms": int(time.time() * 1000),
            "event_type": str(event_type),
            "session_log": log_filename,
            "active_file": active_file or "",
            "data": data if isinstance(data, dict) else {"value": data},
        }
        line = json.dumps(record, ensure_ascii=False) + "\n"
        with _get_trace_lock():
            with open(trace_path, "a", encoding="utf-8") as tf:
                tf.write(line)
            if write_markdown_note and markdown_summary:
                ts_str = now_dt.strftime("%Y-%m-%d %H:%M:%S")
                md_line = f"\n> **[{ts_str}] TRACE `{event_type}`:** {markdown_summary}\n"
                append_to_local_file(log_path, md_line)
        return trace_path
    except Exception as e:
        print(f"[TraceLog] Failed to write trace event ({event_type}): {e}")
        return ""


LEAN_PROMPT_FILES_BY_MODE = {
    "append": ["append/system-instruction-incremental-v3.md"],
    "compose": ["xappend_lean/compose-lean-v1.md"],
    "design": ["xappend_lean/design-lean-v1.md"],
    "generate": ["xappend_lean/generate-lean-v1.md"],
    "all": [
        "append/system-instruction-incremental-v3.md",
        "xappend_lean/compose-lean-v1.md",
        "xappend_lean/design-lean-v1.md",
        "xappend_lean/generate-lean-v1.md",
    ],
}


def normalize_short_improvement_bullet(raw_text: str, max_chars: int = 210) -> str:
    """
    Normalize an LLM-generated fix takeaway into a single, compact markdown bullet:
      `- **<Concise Title>**: <Imperative 1-line SuperCollider rule>`
    """
    import re

    if not raw_text or not raw_text.strip():
        return ""
    if raw_text.lstrip().startswith("// API error:"):
        return ""

    # Strip markdown fences or headings and collapse whitespace onto a single line
    cleaned = re.sub(r"```\w*|```", "", raw_text)
    lines = [l.strip() for l in cleaned.splitlines() if l.strip()]
    if not lines:
        return ""

    # Prefer a line that already looks like a bullet or starts with bold
    chosen = lines[0]
    for l in lines:
        if l.startswith("- **") or l.startswith("* **") or ("**" in l and ":" in l):
            chosen = l
            break

    chosen = re.sub(r"^[-*•\d.)\s]+", "", chosen).strip()
    chosen = re.sub(r"\s+", " ", chosen)
    if not chosen:
        return ""

    if not chosen.startswith("**"):
        if ":" in chosen and len(chosen.split(":", 1)[0]) <= 48:
            head, tail = chosen.split(":", 1)
            chosen = f"**{head.strip('* ')}**: {tail.strip()}"
        else:
            chosen = f"**Runtime Guardrail**: {chosen}"

    if len(chosen) > max_chars:
        chosen = chosen[: max_chars - 3].rstrip() + "..."
    return f"- {chosen}"


def _insert_bullet_into_marked_section(
    file_path: str,
    bullet_line: str,
    start_marker: str,
    end_marker: str,
    section_header: str,
    max_bullets: int = 20,
    before_anchor: str = "## OUTPUT FORMAT",
) -> bool:
    """
    Insert a deduplicated 1-line bullet into a `start_marker .. end_marker` block inside `file_path`.
    Returns True if `file_path` was modified, False if duplicate or invalid.
    """
    import re

    if not bullet_line or not os.path.exists(file_path):
        return False

    with open(file_path, "r", encoding="utf-8") as f:
        content = f.read()

    # Extract title and normalized stem for deduplication
    m_title = re.search(r"\*\*([^*]+)\*\*", bullet_line)
    title_norm = m_title.group(1).strip().lower() if m_title else ""
    body_norm = re.sub(r"[^a-z0-9]+", " ", bullet_line.lower()).strip()

    if start_marker in content and end_marker in content:
        s_idx = content.index(start_marker) + len(start_marker)
        e_idx = content.index(end_marker)
        block_body = content[s_idx:e_idx]
        existing_bullets = [l.strip() for l in block_body.splitlines() if l.strip().startswith("- ")]

        for ex in existing_bullets:
            ex_norm = re.sub(r"[^a-z0-9]+", " ", ex.lower()).strip()
            if ex_norm == body_norm:
                return False
            if title_norm:
                m_ex_title = re.search(r"\*\*([^*]+)\*\*", ex)
                if m_ex_title and m_ex_title.group(1).strip().lower() == title_norm:
                    return False

        existing_bullets.append(bullet_line)
        if len(existing_bullets) > max_bullets:
            existing_bullets = existing_bullets[-max_bullets:]

        new_block = "\n" + "\n".join(existing_bullets) + "\n"
        updated = content[:s_idx] + new_block + content[e_idx:]
    else:
        if body_norm in re.sub(r"[^a-z0-9]+", " ", content.lower()):
            return False
        new_section = (
            f"\n{section_header}\n"
            f"{start_marker}\n"
            f"{bullet_line}\n"
            f"{end_marker}\n"
        )
        if before_anchor and before_anchor in content:
            anchor_idx = content.index(before_anchor)
            updated = content[:anchor_idx].rstrip() + "\n\n" + new_section.strip() + "\n\n---\n\n" + content[anchor_idx:]
        else:
            updated = content.rstrip() + "\n\n" + new_section.strip() + "\n"

    with open(file_path, "w", encoding="utf-8") as f:
        f.write(updated)
    return True


def add_learned_improvement_to_system_files(raw_lesson: str, max_bullets: int = 25) -> dict:
    """
    Normalize a fix lesson into a compact 1-line bullet and insert it (with deduplication)
    into the unified system improvement markdown files (`system-improvements.md` and `sys-improvements-v2.md`).
    """
    bullet = normalize_short_improvement_bullet(raw_lesson)
    if not bullet:
        return {"bullet": "", "updated_files": []}

    base_dir = os.path.dirname(os.path.abspath(config.IMPROVEMENTS_FILE))
    targets = [
        config.IMPROVEMENTS_FILE,
        os.path.join(base_dir, "sys-improvements-v2.md"),
    ]
    updated = []
    for path in targets:
        if os.path.exists(path):
            changed = _insert_bullet_into_marked_section(
                file_path=path,
                bullet_line=bullet,
                start_marker="<!-- LEARNED_FIXES_START -->",
                end_marker="<!-- LEARNED_FIXES_END -->",
                section_header="## LEARNED FIXES (AUTO-UPDATED)",
                max_bullets=max_bullets,
                before_anchor="",
            )
            if changed:
                updated.append(path)
    return {"bullet": bullet, "updated_files": updated}


def apply_short_improvement_to_lean_prompts(
    raw_lesson: str,
    mode: str = "all",
    max_lean_bullets: int = 12,
    sys_msgs_dir: str | None = None,
) -> dict:
    """
    Directly edit the Lean Prompt markdown file(s) (`compose-lean-v1.md`, `design-lean-v1.md`,
    `generate-lean-v1.md`, `append/system-instruction-incremental-v3.md`) to add a short,
    high-signal 1-line improvement inside `<!-- LEAN_IMPROVEMENTS_START --> ... <!-- LEAN_IMPROVEMENTS_END -->`
    while keeping `## OUTPUT FORMAT (STRICT)` intact at the bottom.
    """
    bullet = normalize_short_improvement_bullet(raw_lesson, max_chars=185)
    if not bullet:
        return {"bullet": "", "mode": mode, "updated_files": []}

    if sys_msgs_dir is None:
        sys_msgs_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "system_messages")

    mode_key = (mode or "all").strip().lower()
    if mode_key not in LEAN_PROMPT_FILES_BY_MODE:
        mode_key = "all"

    rel_paths = LEAN_PROMPT_FILES_BY_MODE[mode_key]
    updated_files = []
    for rel_path in rel_paths:
        abs_path = os.path.join(sys_msgs_dir, rel_path)
        if os.path.exists(abs_path):
            changed = _insert_bullet_into_marked_section(
                file_path=abs_path,
                bullet_line=bullet,
                start_marker="<!-- LEAN_IMPROVEMENTS_START -->",
                end_marker="<!-- LEAN_IMPROVEMENTS_END -->",
                section_header="## LEARNED IMPROVEMENTS (AUTO-UPDATED)",
                max_bullets=max_lean_bullets,
                before_anchor="## OUTPUT FORMAT",
            )
            if changed:
                updated_files.append(rel_path)

    return {"bullet": bullet, "mode": mode_key, "updated_files": updated_files}
