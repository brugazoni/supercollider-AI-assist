import contextlib
import contextvars
import importlib.metadata
import json
import sys
import threading
import urllib.request
import config

# Attempt lazy-loading of providers so the application doesn't crash 
# if the user hasn't pip-installed the new external dependencies yet.
try:
    from google import genai
    from google.genai import types as genai_types
except ImportError:
    genai = None
    genai_types = None

try:
    from openai import OpenAI
except ImportError:
    OpenAI = None

try:
    import anthropic
except ImportError:
    anthropic = None

try:
    from langsmith import traceable
except ImportError:
    def traceable(*args, **kwargs):
        def decorator(func):
            return func
        return decorator

try:
    from ecologits import EcoLogits
    from ecologits.model_repository import models as _eco_models
    from ecologits.tracers.utils import llm_impacts as _eco_llm_impacts
except ImportError:
    EcoLogits = None
    _eco_models = None
    _eco_llm_impacts = None

# Module-level flag to avoid re-initializing EcoLogits on every LLMClient instantiation
_ecologits_initialized = False
_cached_service_version = None
_openrouter_models_fetched = False
_openrouter_zdr_counts = None
_ecologits_index = None

# Thread/async-safe context for enriching OpenRouter Broadcast & LangSmith traces
_trace_context_var: contextvars.ContextVar[dict] = contextvars.ContextVar("sc_trace_context", default={})

_OPENROUTER_ECO_VENDOR_MAP = {
    "openai": "openai",
    "anthropic": "anthropic",
    "google": "google_genai",
    "mistralai": "mistralai",
    "cohere": "cohere",
}


@contextlib.contextmanager
def observability_context(**kwargs):
    """Attach trace/session metadata (command, trace_name, session_id) for downstream LLM calls."""
    current = dict(_trace_context_var.get() or {})
    for k, v in kwargs.items():
        if v is not None and v != "":
            current[k] = v
    token = _trace_context_var.set(current)
    try:
        yield
    finally:
        _trace_context_var.reset(token)


def _get_service_version() -> str:
    """Resolve the repository's git HEAD commit hash purely via filesystem reads
    (never spawning `git rev-parse HEAD` via subprocess).

    CRITICAL on Windows: When running inside the persistent daemon (`gui_backend.py serve`),
    stdin/stdout/stderr are inherited pipes (fd 0/1/2 marked inheritable for torch.multiprocessing).
    Spawning `git` via subprocess inside the daemon can inherit stdin or deadlock on Windows,
    so we read `.git/HEAD` directly from the filesystem for `LANGCHAIN_REVISION_ID`.
    """
    global _cached_service_version
    if _cached_service_version is not None:
        return _cached_service_version

    import os
    from pathlib import Path

    try:
        cur = Path(__file__).resolve().parent
        for parent in (cur, *cur.parents):
            git_dir = parent / ".git"
            if git_dir.is_file():
                raw = git_dir.read_text(encoding="utf-8", errors="ignore").strip()
                if raw.startswith("gitdir:"):
                    rel = raw.split(":", 1)[1].strip()
                    git_dir = (parent / rel).resolve()
            head_file = git_dir / "HEAD"
            if head_file.is_file():
                head = head_file.read_text(encoding="utf-8", errors="ignore").strip()
                if head.startswith("ref:"):
                    ref_rel = head.split(":", 1)[1].strip()
                    ref_file = git_dir / ref_rel
                    if ref_file.is_file():
                        _cached_service_version = ref_file.read_text(encoding="utf-8", errors="ignore").strip()
                        return _cached_service_version
                    packed = git_dir / "packed-refs"
                    if packed.is_file():
                        for line in packed.read_text(encoding="utf-8", errors="ignore").splitlines():
                            if not line or line.startswith("#") or line.startswith("^"):
                                continue
                            parts = line.split()
                            if len(parts) >= 2 and parts[1] == ref_rel:
                                _cached_service_version = parts[0]
                                return _cached_service_version
                elif len(head) >= 7:
                    _cached_service_version = head
                    return _cached_service_version
    except Exception:
        pass

    _cached_service_version = os.environ.get("SC_SERVICE_VERSION", "dev")
    return _cached_service_version


def _redact_langsmith_inputs(inputs: dict) -> dict:
    """Scrub raw prompt/system text before LangSmith serializes @traceable inputs."""
    if not getattr(config, "LANGSMITH_REDACT_PAYLOADS", True):
        return inputs
    prompt = inputs.get("prompt") or ""
    sys_inst = inputs.get("system_instruction") or ""
    return {
        "redacted": True,
        "prompt_chars": len(prompt) if isinstance(prompt, str) else 0,
        "system_chars": len(sys_inst) if isinstance(sys_inst, str) else 0,
        "temperature": inputs.get("temperature"),
        "thinking_budget": inputs.get("thinking_budget"),
        "thinking_effort": inputs.get("thinking_effort"),
    }


def _redact_langsmith_outputs(outputs) -> dict:
    """Scrub generated code/text before LangSmith serializes @traceable outputs."""
    if not getattr(config, "LANGSMITH_REDACT_PAYLOADS", True):
        return outputs
    if isinstance(outputs, tuple) and len(outputs) == 2:
        text, stats = outputs
        return {
            "redacted": True,
            "output_chars": len(text) if isinstance(text, str) else 0,
            "stats": stats if isinstance(stats, dict) else {},
        }
    return {"redacted": True}


# Ensure LANGCHAIN_REVISION_ID is pre-populated in os.environ and patch langsmith's
# git subprocess helper so `@traceable` NEVER spawns `git describe --tags --always --dirty`
# via `subprocess.check_output` (which deadlocks on Windows inside the persistent daemon
# because fd 0/1/2 are marked inheritable for torch.multiprocessing).
try:
    import os as _os
    _rev = _get_service_version()
    _os.environ.setdefault("LANGCHAIN_REVISION_ID", _rev)
    import langsmith.env._git as _ls_git
    _ls_git.exec_git = lambda command: _rev
except Exception:
    pass


def _extract_impact_value(impact_field):
    """Extract a scalar float from an EcoLogits impact field.
    
    EcoLogits v0.10+ returns RangeValue(min, max) objects for some providers
    instead of plain floats. This helper extracts a usable scalar by
    averaging min/max when a range is returned.
    """
    if impact_field is None:
        return 0.0
    # If it's a structured impact object (Energy, GWP, etc.), get its .value
    val = getattr(impact_field, 'value', impact_field)
    # If it's a RangeValue, average min and max
    if hasattr(val, 'min') and hasattr(val, 'max'):
        min_v = val.min or 0.0
        max_v = val.max or 0.0
        return (min_v + max_v) / 2.0
    # Plain float
    try:
        return float(val)
    except (TypeError, ValueError):
        return 0.0


def _extract_impact_range(impact_field):
    """Return {'min': float, 'max': float} when EcoLogits returns a RangeValue, else None."""
    if impact_field is None:
        return None
    val = getattr(impact_field, 'value', impact_field)
    if hasattr(val, 'min') and hasattr(val, 'max'):
        try:
            return {"min": float(val.min or 0.0), "max": float(val.max or 0.0)}
        except (TypeError, ValueError):
            return None
    return None


def _get_ecologits_version() -> str:
    try:
        return importlib.metadata.version("ecologits")
    except Exception:
        return "0.11+"


def _build_ecologits_index():
    """Build a case-insensitive lookup index of all EcoLogits repository models."""
    global _ecologits_index
    if _ecologits_index is not None:
        return _ecologits_index
    index = {}
    if _eco_models is not None:
        try:
            for m in _eco_models.list_models():
                index.setdefault(m.provider.value, {})[m.name.lower()] = m.name
        except Exception:
            pass
    _ecologits_index = index
    return _ecologits_index


def resolve_ecologits_model(provider: str, model_name: str):
    """Resolve (provider, model_name) to an EcoLogits (eco_provider, eco_model_name) pair."""
    if not model_name or _eco_models is None:
        return None
    index = _build_ecologits_index()
    if not index:
        return None

    clean = model_name.strip().lstrip("~").split(":", 1)[0]
    if provider == "openrouter" and "/" in clean:
        vendor, slug = clean.split("/", 1)
        eco_prov = _OPENROUTER_ECO_VENDOR_MAP.get(vendor.lower())
        if eco_prov and eco_prov in index:
            pmap = index[eco_prov]
            for cand in (slug.lower(), slug.lower().replace(".", "-")):
                if cand in pmap:
                    return (eco_prov, pmap[cand])
        hf_map = index.get("huggingface_hub", {})
        if clean.lower() in hf_map:
            return ("huggingface_hub", hf_map[clean.lower()])
        if vendor.lower() == "meta-llama":
            alt = f"meta-llama/meta-{slug}".lower()
            if alt in hf_map:
                return ("huggingface_hub", hf_map[alt])
        return None

    eco_prov = "google_genai" if provider == "gemini" else provider
    pmap = index.get(eco_prov, {})
    bare = clean.split("/", 1)[-1].lower()
    for cand in (clean.lower(), bare, bare.replace(".", "-")):
        if cand in pmap:
            return (eco_prov, pmap[cand])
    return None


def _extract_impact_metrics(impacts_obj):
    """Extract scalar midpoints and optional min/max ranges from an EcoLogits ImpactsOutput."""
    fields = (
        ("energy_kwh", "energy"),
        ("gwp_kg", "gwp"),
        ("adpe_kg", "adpe"),
        ("pe_mj", "pe"),
        ("wcf_l", "wcf"),
    )
    metrics = {}
    ranges = {}
    for stat_key, attr in fields:
        field_obj = getattr(impacts_obj, attr, None)
        metrics[stat_key] = _extract_impact_value(field_obj)
        rng = _extract_impact_range(field_obj)
        if rng is not None:
            ranges[stat_key] = rng
    return metrics, ranges


def _compute_ecologits_impacts(provider, model_name, in_tok, out_tok, latency, response_obj):
    """Compute EcoLogits environmental impacts for native SDKs and OpenRouter models."""
    eco_version = _get_ecologits_version()
    impacts = getattr(response_obj, "impacts", None)
    has_errors = bool(getattr(impacts, "has_errors", False)) if impacts is not None else False
    if impacts is not None and not has_errors:
        impact_data, impact_ranges = _extract_impact_metrics(impacts)
        if any(v > 0.0 for v in impact_data.values()):
            warnings_list = [getattr(w, "code", str(w)) for w in (getattr(impacts, "warnings", None) or [])]
            eco_model = f"{provider}/{model_name}"
            flag = f"EcoLogits v{eco_version} ({eco_model})"
            if warnings_list:
                flag += f" [{', '.join(warnings_list)}]"
            return impact_data, impact_ranges, flag, "ecologits_sdk", eco_model, warnings_list, False

    resolved = resolve_ecologits_model(provider, model_name)
    if resolved is not None and _eco_llm_impacts is not None and out_tok > 0:
        eco_prov, eco_model_name = resolved
        try:
            computed = _eco_llm_impacts(
                provider=eco_prov,
                model_name=eco_model_name,
                output_token_count=int(out_tok),
                request_latency=max(float(latency or 0.0), 0.001),
            )
            if computed is not None and not getattr(computed, "has_errors", False):
                impact_data, impact_ranges = _extract_impact_metrics(computed)
                if any(v > 0.0 for v in impact_data.values()):
                    warnings_list = [getattr(w, "code", str(w)) for w in (getattr(computed, "warnings", None) or [])]
                    eco_model = f"{eco_prov}/{eco_model_name}"
                    flag = f"EcoLogits v{eco_version} ({eco_model})"
                    if warnings_list:
                        flag += f" [{', '.join(warnings_list)}]"
                    return impact_data, impact_ranges, flag, "ecologits", eco_model, warnings_list, False
        except Exception:
            pass

    total_t = (in_tok or 0) + (out_tok or 0)
    if total_t <= 0:
        return (
            {"energy_kwh": 0.0, "gwp_kg": 0.0, "adpe_kg": 0.0, "pe_mj": 0.0, "wcf_l": 0.0},
            {},
            "Unavailable (No token output)",
            "unavailable",
            None,
            [],
            True,
        )

    fallback_data = {
        "energy_kwh": (total_t / 1000.0) * 0.001,
        "gwp_kg": (total_t / 1000.0) * 0.0005,
        "adpe_kg": 0.0,
        "pe_mj": 0.0,
        "wcf_l": 0.0,
    }
    flag = (
        f"Estimated (Model '{model_name}' not in EcoLogits repository; heuristic fallback)"
        if resolved is None
        else "Estimated (EcoLogits returned zero; heuristic fallback)"
    )
    return fallback_data, {}, flag, "fallback_heuristic", None, [], True


_EFFORT_ORDER = ["none", "minimal", "low", "medium", "high", "xhigh", "max"]


def extract_openrouter_model_caps(m: dict) -> dict:
    """Normalize OpenRouter /api/v1/models capability metadata for temperature & reasoning."""
    supported_params = set(m.get("supported_parameters") or [])
    default_params = m.get("default_parameters") or {}
    reas = m.get("reasoning") or {}

    supports_temp = "temperature" in supported_params
    raw_default_temp = default_params.get("temperature")
    default_temp = float(raw_default_temp) if isinstance(raw_default_temp, (int, float)) else 0.7
    default_temp = max(0.0, min(2.0, default_temp))

    has_reasoning = ("reasoning" in supported_params) or bool(reas)
    mandatory = bool(reas.get("mandatory", False))
    default_enabled = reas.get("default_enabled")
    supports_max_tokens = bool(reas.get("supports_max_tokens", False))

    raw_efforts = reas.get("supported_efforts") or []
    order_idx = {e: i for i, e in enumerate(_EFFORT_ORDER)}
    supported_efforts = sorted(
        {str(e).lower() for e in raw_efforts if e},
        key=lambda e: (order_idx.get(e, 99), e),
    )
    if mandatory and "none" in supported_efforts:
        supported_efforts = [e for e in supported_efforts if e != "none"]

    default_effort = str(reas.get("default_effort") or "").lower()
    if supported_efforts and default_effort not in supported_efforts:
        default_effort = "medium" if "medium" in supported_efforts else supported_efforts[0]

    if not has_reasoning:
        reasoning_mode = "none"
    elif supported_efforts:
        reasoning_mode = "effort"
    elif supports_max_tokens:
        reasoning_mode = "budget"
    elif mandatory:
        reasoning_mode = "mandatory"
    else:
        reasoning_mode = "toggle"

    return {
        "supports_temperature": supports_temp,
        "min_temp": 0.0,
        "max_temp": 2.0,
        "default_temp": default_temp,
        "reasoning_mode": reasoning_mode,
        "reasoning_mandatory": mandatory,
        "default_enabled": bool(default_enabled) if default_enabled is not None else (mandatory or reasoning_mode != "none"),
        "supported_efforts": supported_efforts,
        "default_effort": default_effort,
        "supports_max_tokens": supports_max_tokens,
    }


def fetch_openrouter_zdr_model_ids(force_refresh: bool = False):
    """Fetch OpenRouter's live Zero Data Retention (ZDR) endpoint registry.

    Returns a dict mapping `model_id -> zdr_endpoint_count`, or `None` if the
    registry could not be reached. Populates `config.OPENROUTER_ZDR_MODEL_IDS`.
    """
    global _openrouter_zdr_counts
    if _openrouter_zdr_counts is not None and not force_refresh:
        return _openrouter_zdr_counts
    try:
        headers = {"User-Agent": "supercollider-ai-assist/1.0"}
        if getattr(config, "OPENROUTER_API_KEY", None):
            headers["Authorization"] = f"Bearer {config.OPENROUTER_API_KEY}"
        req = urllib.request.Request(
            "https://openrouter.ai/api/v1/endpoints/zdr",
            headers=headers,
        )
        with urllib.request.urlopen(req, timeout=8) as resp:
            raw = json.loads(resp.read().decode())
        counts = {}
        for ep in raw.get("data", []):
            mid = ep.get("model_id") or ep.get("id")
            if mid:
                counts[mid] = counts.get(mid, 0) + 1
        _openrouter_zdr_counts = counts
        config.OPENROUTER_ZDR_MODEL_IDS = set(counts.keys())
        return counts
    except Exception:
        return _openrouter_zdr_counts


def _ensure_openrouter_model_metadata(model_name: str) -> None:
    """Lazily fetch OpenRouter /api/v1/models and ZDR registry once per process if metadata is missing."""
    global _openrouter_models_fetched
    if _openrouter_models_fetched or not config.OPENROUTER_API_KEY:
        return
    clean = model_name.strip().lstrip("~").split(":", 1)[0]
    if (
        (model_name in config.CONTEXT_WINDOW_SIZES or clean in config.CONTEXT_WINDOW_SIZES)
        and (model_name in config.OPENROUTER_MODEL_CAPS or clean in config.OPENROUTER_MODEL_CAPS)
    ):
        return
    _openrouter_models_fetched = True
    zdr_counts = fetch_openrouter_zdr_model_ids()
    try:
        req = urllib.request.Request(
            "https://openrouter.ai/api/v1/models",
            headers={"Authorization": f"Bearer {config.OPENROUTER_API_KEY}"},
        )
        with urllib.request.urlopen(req, timeout=5) as resp:
            raw = json.loads(resp.read().decode())
        for m in raw.get("data", []):
            mid = m.get("id")
            if not mid:
                continue
            ctx_len = m.get("context_length", 0)
            if ctx_len:
                config.CONTEXT_WINDOW_SIZES[mid] = ctx_len
            caps = extract_openrouter_model_caps(m)
            if zdr_counts is not None:
                z_cnt = int(zdr_counts.get(mid, 0))
                caps["zdr_supported"] = z_cnt > 0
                caps["zdr_endpoint_count"] = z_cnt
            config.OPENROUTER_MODEL_CAPS[mid] = caps
            pricing = m.get("pricing") or {}
            try:
                p_in = float(pricing.get("prompt", 0))
                p_out = float(pricing.get("completion", 0))
                config.PRICING_PER_1M_TOKENS[mid] = {
                    "in": -1.0 if p_in < 0 else p_in * 1_000_000,
                    "out": -1.0 if p_out < 0 else p_out * 1_000_000,
                }
            except (TypeError, ValueError):
                pass
    except Exception:
        pass


def _field_get(obj, key, default=None):
    """Read an attribute or dict key safely from Pydantic models, extra fields, or dicts."""
    if obj is None:
        return default
    if isinstance(obj, dict):
        return obj.get(key, default)
    val = getattr(obj, key, None)
    if val is not None:
        return val
    extra = getattr(obj, "model_extra", None)
    if isinstance(extra, dict) and key in extra:
        return extra[key]
    return default


def _extract_openrouter_usage(response_obj):
    """Extract verified OpenRouter generation id, upstream provider, cost breakdown, and token details."""
    info = {
        "openrouter_id": _field_get(response_obj, "id"),
        "upstream_provider": _field_get(response_obj, "provider"),
        "response_model": _field_get(response_obj, "model"),
        "ttft_s": _field_get(response_obj, "ttft_s"),
        "native_cost": None,
        "prompt_cost": None,
        "completion_cost": None,
        "cached_tokens": 0,
        "cache_write_tokens": 0,
        "reasoning_tokens": 0,
        "is_byok": None,
    }
    usage_obj = getattr(response_obj, "usage", None) if response_obj is not None else None
    if usage_obj is None:
        return info

    raw_cost = _field_get(usage_obj, "cost")
    if raw_cost is not None:
        try:
            info["native_cost"] = float(raw_cost)
        except (TypeError, ValueError):
            pass

    info["is_byok"] = _field_get(usage_obj, "is_byok")
    cost_details = _field_get(usage_obj, "cost_details")
    if cost_details is not None:
        p_cost = _field_get(cost_details, "upstream_inference_prompt_cost")
        c_cost = _field_get(cost_details, "upstream_inference_completions_cost")
        if p_cost is not None:
            try:
                info["prompt_cost"] = float(p_cost)
            except (TypeError, ValueError):
                pass
        if c_cost is not None:
            try:
                info["completion_cost"] = float(c_cost)
            except (TypeError, ValueError):
                pass

    p_details = _field_get(usage_obj, "prompt_tokens_details")
    if p_details is not None:
        info["cached_tokens"] = int(_field_get(p_details, "cached_tokens", 0) or 0)
        info["cache_write_tokens"] = int(_field_get(p_details, "cache_write_tokens", 0) or 0)

    c_details = _field_get(usage_obj, "completion_tokens_details")
    if c_details is not None:
        info["reasoning_tokens"] = int(_field_get(c_details, "reasoning_tokens", 0) or 0)

    return info


class _StreamingResponseProxy:
    """Normalizes final OpenAI/OpenRouter streaming chunk + accumulated usage metadata."""

    def __init__(self, last_chunk, usage, stream_id=None, stream_provider=None, stream_model=None, ttft_s=None):
        self._chunk = last_chunk
        self.usage = usage if usage is not None else getattr(last_chunk, "usage", None)
        self.id = stream_id or getattr(last_chunk, "id", None)
        self.provider = stream_provider or _field_get(last_chunk, "provider")
        self.model = stream_model or getattr(last_chunk, "model", None)
        self.ttft_s = ttft_s
        self.impacts = getattr(last_chunk, "impacts", None)


def strip_code_fences(raw_text):
    """Remove markdown code fences from LLM output.
    
    Handles ```supercollider, ```sc, ```sclang, and bare ``` fences.
    Logs a warning if stripping produces empty output from non-empty input.
    """
    import re
    # Prefer the content INSIDE fenced blocks (any language tag), discarding
    # conversational preamble/postamble (e.g. "Aqui está a tradução sonora:").
    fenced = re.findall(r'```[A-Za-z0-9_+-]*[ \t]*\r?\n(.*?)```', raw_text, flags=re.DOTALL)
    fenced = [b.strip() for b in fenced if b.strip()]
    if fenced:
        return "\n\n".join(fenced)
    # Unterminated fence (truncated stream): take everything after the opening fence.
    m = re.search(r'```[A-Za-z0-9_+-]*[ \t]*\r?\n(.*)$', raw_text, flags=re.DOTALL)
    if m and m.group(1).strip():
        return m.group(1).strip()
    # Fallback: remove stray fence markers
    text = re.sub(r'```(?:supercollider|sclang|scd|sc)?\s*\n?', '', raw_text)
    text = text.strip()
    if not text and raw_text.strip():
        print(f"WARNING: code fence stripping produced empty output from {len(raw_text)}-char input", flush=True)
        print(f"  Raw input (first 200 chars): {raw_text[:200]}", flush=True)
        # Fallback: return the raw text commented out so it's not totally lost
        fallback = "\n".join(f"// {line}" for line in raw_text.splitlines())
        return f"// WARNING: No code block found in LLM response.\n{fallback}"
    return text


class _StreamFenceFilter:
    """Strips an opening markdown code fence (e.g. ```supercollider\\n) from streamed deltas."""

    def __init__(self, on_delta):
        self._on_delta = on_delta
        self._buf = ""
        self._started = False

    def feed(self, chunk):
        if not chunk or self._on_delta is None:
            return
        if self._started:
            self._emit(chunk)
            return

        self._buf += chunk
        stripped = self._buf.lstrip()
        if not stripped:
            return

        if stripped.startswith("`"):
            # Still might be ```supercollider\n; wait for newline or up to 32 chars
            if len(stripped) < 3 or (stripped.startswith("```") and "\n" not in stripped and len(stripped) < 32):
                return
            if stripped.startswith("```") and "\n" in stripped:
                _, rest = stripped.split("\n", 1)
                self._buf = ""
                self._started = True
                if rest:
                    self._emit(rest)
                return

        # Not an opening fence — flush buffered content
        out = stripped if stripped != self._buf else self._buf
        self._buf = ""
        self._started = True
        if out:
            self._emit(out)

    def flush(self):
        if not self._started and self._buf:
            out = self._buf.lstrip()
            self._buf = ""
            self._started = True
            if out and not out.startswith("```"):
                self._emit(out)

    def _emit(self, text):
        try:
            self._on_delta(text)
        except Exception:
            pass


class RequestCancelledError(Exception):
    """Raised when an active LLM request is cancelled by the user."""


_HTTP_POOL_LOCK = threading.Lock()
_HTTP_POOL_CACHE = {}


def _get_pooled_httpx_client(pool_key: str):
    """Return a thread-safe persistent httpx.Client with TLS/HTTP2 keep-alive pooling.

    Avoids paying a 200-600ms DNS + TCP + TLS handshake on every LLM generation call.
    """
    try:
        import httpx
    except Exception:
        return None
    with _HTTP_POOL_LOCK:
        client = _HTTP_POOL_CACHE.get(pool_key)
        if client is not None and not getattr(client, "is_closed", False):
            return client
        use_http2 = False
        try:
            import h2  # noqa: F401
            use_http2 = True
        except Exception:
            use_http2 = False
        client = httpx.Client(
            http2=use_http2,
            limits=httpx.Limits(
                max_keepalive_connections=16,
                max_connections=32,
                keepalive_expiry=120.0,
            ),
            timeout=httpx.Timeout(120.0, connect=15.0),
        )
        _HTTP_POOL_CACHE[pool_key] = client
        return client


class LLMClient:
    def __init__(self, provider=None, model_name=None, cancel_event=None):
        global _ecologits_initialized

        self.provider = provider or config.CURRENT_LLM_PROVIDER
        self.model_name = model_name or config.CURRENT_MODEL_NAME
        self.cancel_event = cancel_event
        self._active_stream = None
        self._uses_shared_http_pool = False

        # Initialize EcoLogits with explicit provider list (once)
        if EcoLogits and not _ecologits_initialized:
            try:
                EcoLogits.init(providers=["google_genai", "anthropic"])
            except Exception as e:
                print(f"  ⚠ EcoLogits init failed ({e}), environmental metrics will use fallback estimates.")
            _ecologits_initialized = True

        if self.provider == "gemini":
            if not config.GEMINI_API_KEY:
                raise ValueError("Gemini API key missing. Configure it via the API Keys button.")
            if not genai:
                raise ValueError("The 'google-genai' python package is required. pip install google-genai")
            self.gemini_client = genai.Client(api_key=config.GEMINI_API_KEY)

        elif self.provider == "openai":
            if not config.OPENAI_API_KEY:
                raise ValueError("OpenAI API key missing. Configure it via the API Keys button.")
            if not OpenAI:
                raise ValueError("The 'openai' python package is required. pip install openai")
            pooled = _get_pooled_httpx_client("openai")
            self._uses_shared_http_pool = pooled is not None
            self.openai_client = OpenAI(
                api_key=config.OPENAI_API_KEY,
                http_client=pooled,
            )

        elif self.provider == "openrouter":
            if not config.OPENROUTER_API_KEY:
                raise ValueError("OpenRouter API key missing. Configure it via the API Keys button.")
            if not OpenAI:
                raise ValueError("The 'openai' python package is required. pip install openai")
            pooled = _get_pooled_httpx_client("openrouter")
            self._uses_shared_http_pool = pooled is not None
            self.openai_client = OpenAI(
                api_key=config.OPENROUTER_API_KEY,
                base_url="https://openrouter.ai/api/v1",
                timeout=120.0,
                max_retries=0,
                http_client=pooled,
                default_headers={
                    "HTTP-Referer": "https://github.com/brugazoni/supercollider-AI-assist",
                    "X-Title": "SuperCollider AI Assist",
                }
            )

        elif self.provider == "anthropic":
            if not config.ANTHROPIC_API_KEY:
                raise ValueError("Anthropic API key missing. Configure it via the API Keys button.")
            if not anthropic:
                raise ValueError("The 'anthropic' python package is required. pip install anthropic")
            pooled = _get_pooled_httpx_client("anthropic")
            self._uses_shared_http_pool = pooled is not None
            self.anthropic_client = anthropic.Anthropic(
                api_key=config.ANTHROPIC_API_KEY,
                http_client=pooled,
            )

    def cancel(self):
        """Abort any in-flight HTTP request for this client without tearing down shared TLS pools."""
        if self.cancel_event is not None:
            self.cancel_event.set()
        active_stream = getattr(self, "_active_stream", None)
        if active_stream is not None:
            close_fn = getattr(active_stream, "close", None)
            if callable(close_fn):
                try:
                    close_fn()
                except Exception:
                    pass
        if not getattr(self, "_uses_shared_http_pool", False):
            for attr in ("openai_client", "gemini_client", "anthropic_client"):
                sdk_client = getattr(self, attr, None)
                if sdk_client is not None and hasattr(sdk_client, "close"):
                    try:
                        sdk_client.close()
                    except Exception:
                        pass

    @traceable(
        name="LLM_Generate",
        run_type="llm",
        process_inputs=_redact_langsmith_inputs,
        process_outputs=_redact_langsmith_outputs,
    )
    def generate(self, prompt, system_instruction=None, temperature=0.7, thinking_budget=0, thinking_effort=None, cancel_event=None, on_delta=None, timeout=None, on_reasoning_progress=None):
        import time
        active_cancel = cancel_event if cancel_event is not None else self.cancel_event
        if active_cancel is not None and active_cancel.is_set():
            raise RequestCancelledError("Request cancelled")

        start_time = time.time()
        trace_ctx = dict(_trace_context_var.get() or {})

        impact_data = {}
        impact_ranges = {}
        eco_warnings = []
        eco_source = "unavailable"
        eco_model = None
        eco_fb = True
        environmental_flag = "Estimated"
        response_obj = None
        api_error = None

        try:
            text, in_tok, out_tok, response_obj = self._generate_with_provider(
                prompt, system_instruction, temperature, thinking_budget,
                thinking_effort=thinking_effort,
                active_cancel=active_cancel, on_delta=on_delta,
                timeout=timeout, on_reasoning_progress=on_reasoning_progress
            )

            if active_cancel is not None and active_cancel.is_set():
                raise RequestCancelledError("Request cancelled")

        except RequestCancelledError:
            raise
        except Exception as e:
            if active_cancel is not None and active_cancel.is_set():
                raise RequestCancelledError("Request cancelled") from e
            api_error = str(e)
            text = f"// API error: {api_error}"
            in_tok = 0
            out_tok = 0
            response_obj = None

        latency = time.time() - start_time
        in_tok = int(in_tok or 0)
        out_tok = int(out_tok or 0)

        or_info = _extract_openrouter_usage(response_obj)
        effective_model = or_info.get("response_model") or self.model_name

        # EcoLogits environmental impact tracking (supports both native SDKs and OpenRouter)
        (
            impact_data,
            impact_ranges,
            environmental_flag,
            eco_source,
            eco_model,
            eco_warnings,
            eco_fb,
        ) = _compute_ecologits_impacts(
            self.provider,
            effective_model,
            in_tok,
            out_tok,
            latency,
            response_obj,
        )

        # Cost calculation: prefer verified OpenRouter API cost, otherwise fall back to config pricing
        clean_model = self.model_name.strip().lstrip("~").split(":", 1)[0]
        bare_model = clean_model.split("/")[-1] if "/" in clean_model else clean_model
        if self.provider == "openrouter" and not _openrouter_models_fetched:
            # Non-blocking background refresh so a 5s metadata HTTP fetch never delays returning code
            threading.Thread(
                target=_ensure_openrouter_model_metadata,
                args=(self.model_name,),
                daemon=True,
            ).start()

        native_cost = or_info.get("native_cost")
        prompt_cost = or_info.get("prompt_cost")
        completion_cost = or_info.get("completion_cost")
        if api_error is not None:
            cost = 0.0
            cost_fb = True
            cost_source = "error"
        elif native_cost is not None:
            cost = native_cost
            cost_fb = False
            cost_source = "openrouter_api"
        else:
            pricing = (
                config.PRICING_PER_1M_TOKENS.get(self.model_name)
                or config.PRICING_PER_1M_TOKENS.get(clean_model)
                or config.PRICING_PER_1M_TOKENS.get(bare_model)
            )
            if pricing and (pricing.get("in", 0) > 0 or pricing.get("out", 0) > 0):
                prompt_cost = (in_tok / 1_000_000.0) * max(0.0, pricing["in"])
                completion_cost = (out_tok / 1_000_000.0) * max(0.0, pricing["out"])
                cost = prompt_cost + completion_cost
                cost_fb = (self.provider == "openrouter")
                cost_source = "config_pricing_fallback" if self.provider == "openrouter" else "config_pricing"
            else:
                cost = 0.0
                cost_fb = True
                cost_source = "unavailable"

        # Context Window metrics - Pull from config.py / OpenRouter model metadata
        known_ctx = (
            config.CONTEXT_WINDOW_SIZES.get(self.model_name)
            or config.CONTEXT_WINDOW_SIZES.get(clean_model)
            or config.CONTEXT_WINDOW_SIZES.get(bare_model)
        )
        if known_ctx and int(known_ctx) > 0:
            ctx_limit = int(known_ctx)
            context_fb = False
        else:
            ctx_limit = 32000
            context_fb = True

        total_tok = in_tok + out_tok
        ctx_usage_pct = (total_tok / ctx_limit) * 100.0 if ctx_limit > 0 else 0.0

        stats_dict = {
            "in_tokens": in_tok,
            "out_tokens": out_tok,
            "total_tokens": total_tok,
            "reasoning_tokens": or_info.get("reasoning_tokens", 0),
            "cached_tokens": or_info.get("cached_tokens", 0),
            "cache_write_tokens": or_info.get("cache_write_tokens", 0),
            "time_s": round(latency, 2),
            "cost": round(cost, 8),
            "cost_fb": cost_fb,
            "cost_source": cost_source,
            "context_limit": ctx_limit,
            "context_fb": context_fb,
            "context_usage_pct": round(ctx_usage_pct, 2),
            "environmental_estimated_flag": environmental_flag,
            "eco_fb": eco_fb,
            "eco_source": eco_source,
            "temperature": temperature,
            "provider": self.provider,
            "model_name": self.model_name,
            **impact_data,
        }
        if prompt_cost is not None:
            stats_dict["prompt_cost"] = round(float(prompt_cost), 8)
        if completion_cost is not None:
            stats_dict["completion_cost"] = round(float(completion_cost), 8)
        if or_info.get("ttft_s") is not None:
            stats_dict["ttft_s"] = round(float(or_info["ttft_s"]), 3)
        if or_info.get("openrouter_id"):
            stats_dict["openrouter_id"] = or_info["openrouter_id"]
        if or_info.get("upstream_provider"):
            stats_dict["upstream_provider"] = or_info["upstream_provider"]
        if or_info.get("is_byok") is not None:
            stats_dict["is_byok"] = bool(or_info["is_byok"])
        if eco_model:
            stats_dict["eco_model"] = eco_model
        if eco_warnings:
            stats_dict["eco_warnings"] = eco_warnings
        if impact_ranges:
            stats_dict["impact_ranges"] = impact_ranges
        if thinking_effort:
            stats_dict["thinking_effort"] = thinking_effort
        if api_error is not None:
            stats_dict["error"] = api_error

        # Inject full verified usage, cost, and EcoLogits metadata into LangSmith trace
        try:
            from langsmith import run_helpers
            rt = run_helpers.get_current_run_tree()
            if rt:
                usage_meta = {
                    "input_tokens": in_tok,
                    "output_tokens": out_tok,
                    "total_tokens": total_tok,
                    "total_cost": float(stats_dict["cost"]),
                }
                if prompt_cost is not None:
                    usage_meta["input_cost"] = float(stats_dict["prompt_cost"])
                if completion_cost is not None:
                    usage_meta["output_cost"] = float(stats_dict["completion_cost"])
                if stats_dict["cached_tokens"] or stats_dict["cache_write_tokens"]:
                    usage_meta["input_token_details"] = {
                        "cache_read": stats_dict["cached_tokens"],
                        "cache_creation": stats_dict["cache_write_tokens"],
                    }
                if stats_dict["reasoning_tokens"]:
                    usage_meta["output_token_details"] = {
                        "reasoning": stats_dict["reasoning_tokens"],
                    }

                ls_metadata = {
                    "ls_provider": self.provider,
                    "ls_model_name": self.model_name,
                    "provider": self.provider,
                    "model_name": self.model_name,
                    "cost_usd": stats_dict["cost"],
                    "cost_source": cost_source,
                    "cost_fb": cost_fb,
                    "context_limit": ctx_limit,
                    "context_fb": context_fb,
                    "ctx_usage_pct": stats_dict["context_usage_pct"],
                    "energy_kwh": stats_dict.get("energy_kwh", 0.0),
                    "gwp_kg": stats_dict.get("gwp_kg", 0.0),
                    "adpe_kg": stats_dict.get("adpe_kg", 0.0),
                    "pe_mj": stats_dict.get("pe_mj", 0.0),
                    "wcf_l": stats_dict.get("wcf_l", 0.0),
                    "eco_source": eco_source,
                    "eco_fb": eco_fb,
                }
                if self.provider == "openrouter":
                    zdr_flag = self._is_zdr_enforced_for_model()
                    stats_dict["zdr_enforced"] = zdr_flag
                    ls_metadata["zdr_enforced"] = zdr_flag
                if eco_model:
                    ls_metadata["eco_model"] = eco_model
                if eco_warnings:
                    ls_metadata["eco_warnings"] = eco_warnings
                if impact_ranges:
                    ls_metadata["eco_ranges"] = impact_ranges
                if or_info.get("openrouter_id"):
                    ls_metadata["openrouter_id"] = or_info["openrouter_id"]
                if or_info.get("upstream_provider"):
                    ls_metadata["upstream_provider"] = or_info["upstream_provider"]
                if trace_ctx.get("session_id"):
                    ls_metadata["session_id"] = trace_ctx["session_id"]
                if trace_ctx.get("command"):
                    ls_metadata["command"] = trace_ctx["command"]

                if getattr(config, "LANGSMITH_REDACT_PAYLOADS", True):
                    ls_inputs = {
                        "redacted": True,
                        "prompt_chars": len(prompt or ""),
                        "system_chars": len(system_instruction or ""),
                    }
                    ls_outputs = {
                        "redacted": True,
                        "output_chars": len(text or ""),
                        "usage_metadata": usage_meta,
                    }
                else:
                    ls_messages = []
                    if system_instruction:
                        ls_messages.append({"role": "system", "content": system_instruction})
                    ls_messages.append({"role": "user", "content": prompt})
                    ls_inputs = {"messages": ls_messages}
                    ls_outputs = {
                        "choices": [{"message": {"role": "assistant", "content": text}}],
                        "usage_metadata": usage_meta,
                    }

                rt.set(
                    inputs=ls_inputs,
                    outputs=ls_outputs,
                    usage_metadata=usage_meta,
                    metadata=ls_metadata,
                )
        except Exception:
            pass

        if self.provider == "openrouter" and "zdr_enforced" not in stats_dict:
            stats_dict["zdr_enforced"] = self._is_zdr_enforced_for_model()

        return text, stats_dict

    def _generate_with_provider(self, prompt, system_instruction, temperature=0.7, thinking_budget=0, thinking_effort=None, active_cancel=None, on_delta=None, timeout=None, on_reasoning_progress=None):
        """Internal router that also returns the raw response object for impact metadata extraction."""
        if self.provider == "gemini":
            return self._generate_gemini(prompt, system_instruction, temperature, thinking_budget, active_cancel=active_cancel, on_delta=on_delta)
        elif self.provider == "openai":
            return self._generate_openai(prompt, system_instruction, temperature, thinking_budget, thinking_effort=thinking_effort, active_cancel=active_cancel, on_delta=on_delta, timeout=timeout, on_reasoning_progress=on_reasoning_progress)
        elif self.provider == "anthropic":
            return self._generate_anthropic(prompt, system_instruction, temperature, thinking_budget, active_cancel=active_cancel, on_delta=on_delta)
        elif self.provider == "openrouter":
            return self._generate_openai(prompt, system_instruction, temperature, thinking_budget, thinking_effort=thinking_effort, active_cancel=active_cancel, on_delta=on_delta, timeout=timeout, on_reasoning_progress=on_reasoning_progress)
        else:
            raise ValueError(f"unknown provider: {self.provider}")

    def _generate_gemini(self, prompt, system_instruction, temperature=0.7, thinking_budget=0, active_cancel=None, on_delta=None):
        config_obj = genai_types.GenerateContentConfig(
            temperature=0.7 if temperature is None else float(temperature),
        )
        if system_instruction:
            config_obj.system_instruction = system_instruction
        if hasattr(genai_types, "ThinkingConfig"):
            try:
                config_obj.thinking_config = genai_types.ThinkingConfig(
                    thinking_budget=max(0, int(thinking_budget))
                )
            except Exception:
                pass

        if on_delta is not None:
            raw_parts = []
            last_chunk = None
            usage = None
            fence_filter = _StreamFenceFilter(on_delta)
            stream = self.gemini_client.models.generate_content_stream(
                model=self.model_name,
                contents=prompt,
                config=config_obj
            )
            for chunk in stream:
                if active_cancel is not None and active_cancel.is_set():
                    raise RequestCancelledError("Request cancelled")
                last_chunk = chunk
                chunk_usage = getattr(chunk, "usage_metadata", None)
                if chunk_usage is not None:
                    usage = chunk_usage
                delta_text = ""
                try:
                    delta_text = chunk.text or ""
                except ValueError:
                    pass
                if delta_text:
                    raw_parts.append(delta_text)
                    fence_filter.feed(delta_text)
            fence_filter.flush()
            raw_text = "".join(raw_parts)
            if not raw_text and last_chunk is not None and hasattr(last_chunk, 'candidates') and last_chunk.candidates:
                cand = last_chunk.candidates[0]
                finish_reason = getattr(cand, 'finish_reason', None)
                if finish_reason and finish_reason.name != "STOP":
                    raw_text = f"// API Error: Generation blocked by Google (Reason: {finish_reason.name})"
            if not raw_text:
                raw_text = "// API Error: Model returned an empty response (possible silent safety block)."
            text = strip_code_fences(raw_text)
            in_tok = (getattr(usage, "prompt_token_count", 0) or 0) if usage is not None else 0
            out_tok = (getattr(usage, "candidates_token_count", 0) or 0) if usage is not None else 0
            return text, in_tok, out_tok, last_chunk

        response = self.gemini_client.models.generate_content(
            model=self.model_name,
            contents=prompt,
            config=config_obj
        )
        usage = response.usage_metadata
        
        raw_text = ""
        try:
            raw_text = response.text
        except ValueError:
            # Handle cases where response.text throws an exception (e.g. safety blocks)
            pass
            
        if not raw_text and hasattr(response, 'candidates') and response.candidates:
            cand = response.candidates[0]
            finish_reason = getattr(cand, 'finish_reason', None)
            if finish_reason and finish_reason.name != "STOP":
                raw_text = f"// API Error: Generation blocked by Google (Reason: {finish_reason.name})"
                
        if not raw_text:
            raw_text = "// API Error: Model returned an empty response (possible silent safety block)."

        text = strip_code_fences(raw_text)
        return text, usage.prompt_token_count, usage.candidates_token_count, response

    def _get_openrouter_caps(self):
        caps_map = getattr(config, "OPENROUTER_MODEL_CAPS", None) or {}
        if self.model_name in caps_map:
            return caps_map[self.model_name]
        clean = self.model_name.strip().lstrip("~").split(":", 1)[0]
        return caps_map.get(clean)

    def _is_zdr_enforced_for_model(self) -> bool:
        """Return True when strict OpenRouter ZDR routing should be enforced for this model.

        Fail-closed by default: returns True for all ZDR-supported and unknown models when
        `config.OPENROUTER_STRICT_ZDR` is enabled. Returns False only when the model is
        explicitly known to have zero ZDR endpoints (`zdr_supported == False`, chosen via
        the UI non-ZDR filter with warning).
        """
        if self.provider != "openrouter" or not getattr(config, "OPENROUTER_STRICT_ZDR", True):
            return False
        caps = self._get_openrouter_caps()
        if isinstance(caps, dict) and caps.get("zdr_supported") is False:
            return False
        return True

    def _build_openrouter_extra_body(self, thinking_budget=0, thinking_effort=None):
        extra = {}
        caps = self._get_openrouter_caps()
        eff_raw = str(thinking_effort).strip().lower() if thinking_effort is not None else ""

        if eff_raw:
            if eff_raw in ("auto", "none", "n/a", "mandatory"):
                # Let the model use its native default (or skip for non-reasoning models)
                pass
            elif eff_raw.startswith("effort:"):
                level = eff_raw.split(":", 1)[1].strip()
                if level:
                    extra["reasoning"] = {"effort": level}
            elif eff_raw in _EFFORT_ORDER:
                extra["reasoning"] = {"effort": eff_raw}
            elif eff_raw in ("enabled:true", "on", "true"):
                extra["reasoning"] = {"enabled": True}
            elif eff_raw in ("enabled:false", "off", "false"):
                extra["reasoning"] = {"enabled": False}
            elif eff_raw.startswith("budget:"):
                try:
                    budget_val = int(eff_raw.split(":", 1)[1].strip())
                except ValueError:
                    budget_val = 0
                if budget_val > 0:
                    extra["reasoning"] = {"max_tokens": budget_val}
                else:
                    extra["reasoning"] = {"enabled": False}
        else:
            # Legacy callers passing only thinking_budget (no thinking_effort)
            if caps and caps.get("reasoning_mode") in ("none", "mandatory"):
                pass
            elif thinking_budget and int(thinking_budget) > 0:
                extra["reasoning"] = {"max_tokens": int(thinking_budget)}
            else:
                extra["reasoning"] = {"effort": "low"}

        # Enforce OpenRouter Privacy / Zero Data Retention (ZDR) routing
        if getattr(config, "OPENROUTER_STRICT_ZDR", True):
            if self._is_zdr_enforced_for_model():
                extra["provider"] = {
                    "data_collection": "deny",
                    "zdr": True,
                    "allow_fallbacks": bool(getattr(config, "OPENROUTER_ZDR_ALLOW_FALLBACKS", False)),
                }
            else:
                # Explicitly selected non-ZDR model: still deny training/data collection where supported
                extra["provider"] = {"data_collection": "deny"}

        trace_ctx = _trace_context_var.get() or {}
        cmd = trace_ctx.get("command")
        trace_payload = {
            "trace_name": trace_ctx.get("trace_name") or (f"SC: {cmd}" if cmd else f"SC: {self.model_name}"),
            "generation_name": trace_ctx.get("generation_name") or "LLM_Generate",
        }
        if cmd:
            trace_payload["span_name"] = cmd
        if trace_ctx.get("session_id"):
            trace_payload["session_id"] = trace_ctx["session_id"]
        extra["trace"] = trace_payload
        return extra

    def _create_openai_completion(self, kwargs):
        try:
            return self.openai_client.chat.completions.create(**kwargs)
        except Exception as exc:
            status_code = getattr(exc, "status_code", None)
            if status_code != 400:
                raise
            # 1) Strip reasoning first (some models reject it), keeping OpenRouter trace metadata if possible
            current_kwargs = dict(kwargs)
            extra_body = current_kwargs.get("extra_body")
            if isinstance(extra_body, dict) and "reasoning" in extra_body:
                reduced = dict(extra_body)
                reduced.pop("reasoning", None)
                retry_kwargs = dict(current_kwargs)
                if reduced:
                    retry_kwargs["extra_body"] = reduced
                else:
                    retry_kwargs.pop("extra_body", None)
                try:
                    return self.openai_client.chat.completions.create(**retry_kwargs)
                except Exception as exc2:
                    if getattr(exc2, "status_code", None) != 400:
                        raise
                    current_kwargs = retry_kwargs
            # 2) Strip temperature if the model rejects sampling params (e.g., reasoning-only models)
            if "temperature" in current_kwargs:
                no_temp_kwargs = dict(current_kwargs)
                no_temp_kwargs.pop("temperature", None)
                try:
                    return self.openai_client.chat.completions.create(**no_temp_kwargs)
                except Exception as exc3:
                    if getattr(exc3, "status_code", None) != 400:
                        raise
                    current_kwargs = no_temp_kwargs
            # 3) Final fallback: strip extra_body and stream_options
            if "extra_body" in current_kwargs or "stream_options" in current_kwargs:
                fallback_kwargs = dict(current_kwargs)
                eb = fallback_kwargs.get("extra_body")
                # Never drop privacy routing (ZDR / data_collection) in the last-resort retry.
                kept = {}
                if isinstance(eb, dict) and isinstance(eb.get("provider"), dict):
                    kept["provider"] = eb["provider"]
                if kept:
                    fallback_kwargs["extra_body"] = kept
                else:
                    fallback_kwargs.pop("extra_body", None)
                fallback_kwargs.pop("stream_options", None)
                return self.openai_client.chat.completions.create(**fallback_kwargs)
            raise

    def _generate_openai(self, prompt, system_instruction, temperature=0.7, thinking_budget=0, thinking_effort=None, active_cancel=None, on_delta=None, timeout=None, on_reasoning_progress=None):
        import time
        messages = []
        if system_instruction:
            messages.append({'role': 'system', 'content': system_instruction})
        messages.append({'role': 'user', 'content': prompt})

        effective_timeout = float(timeout) if (timeout is not None and float(timeout) > 0) else 120.0
        kwargs = {
            "model": self.model_name,
            "messages": messages,
            "timeout": effective_timeout,
        }
        if temperature is not None:
            include_temp = True
            if self.provider == "openrouter":
                caps = self._get_openrouter_caps()
                if caps is not None and not caps.get("supports_temperature", True):
                    include_temp = False
            if include_temp:
                kwargs["temperature"] = float(temperature)
        if self.provider == "openrouter":
            kwargs["extra_body"] = self._build_openrouter_extra_body(
                thinking_budget=thinking_budget,
                thinking_effort=thinking_effort,
            )

        if on_delta is not None or on_reasoning_progress is not None:
            kwargs["stream"] = True
            kwargs["stream_options"] = {"include_usage": True}
            stream_t0 = time.time()
            stream = self._create_openai_completion(kwargs)
            self._active_stream = stream

            raw_parts = []
            last_chunk = None
            last_usage = None
            stream_id = None
            stream_provider = None
            stream_model = None
            ttft_s = None
            reasoning_chars = 0
            last_reasoning_report = stream_t0
            fence_filter = _StreamFenceFilter(on_delta)
            wall_timed_out = threading.Event()
            # Allow actively streaming long outputs (e.g., Design synths) a progress grace window
            # up to max(effective_timeout * 1.5, effective_timeout + 45s), while still enforcing
            # `effective_timeout` if no content tokens have started or if the stream stalls.
            max_wall_timeout = (
                max(effective_timeout * 1.5, effective_timeout + 45.0)
                if (effective_timeout and effective_timeout > 0)
                else 0.0
            )
            stall_timeout = min(effective_timeout, 45.0) if (effective_timeout and effective_timeout > 0) else 0.0
            last_activity_ts = [stream_t0]
            got_content = [False]
            timeout_reason = [f"Request timed out after {effective_timeout:.0f}s (total stream wall-clock deadline exceeded)."]

            def _force_close_stream():
                wall_timed_out.set()
                try:
                    close_fn = getattr(stream, "close", None)
                    if callable(close_fn):
                        close_fn()
                except Exception:
                    pass
                try:
                    if not getattr(self, "_uses_shared_http_pool", False):
                        if hasattr(self, "openai_client") and self.openai_client is not None and hasattr(self.openai_client, "close"):
                            self.openai_client.close()
                except Exception:
                    pass

            watchdog_stop = threading.Event()

            def _watchdog():
                while not watchdog_stop.wait(0.5):
                    now = time.time()
                    elapsed = now - stream_t0
                    idle = now - last_activity_ts[0]
                    if not got_content[0] and elapsed > effective_timeout:
                        timeout_reason[0] = f"Request timed out after {effective_timeout:.0f}s (no content received before deadline)."
                        _force_close_stream()
                        return
                    if got_content[0] and stall_timeout > 0 and idle > stall_timeout:
                        timeout_reason[0] = f"Request timed out after {idle:.0f}s stream stall."
                        _force_close_stream()
                        return
                    if max_wall_timeout > 0 and elapsed > max_wall_timeout:
                        timeout_reason[0] = f"Request timed out after {max_wall_timeout:.0f}s (total stream wall-clock deadline exceeded)."
                        _force_close_stream()
                        return

            wall_timer = None
            if effective_timeout and effective_timeout > 0:
                wall_timer = threading.Thread(target=_watchdog, daemon=True)
                wall_timer.start()

            try:
                for chunk in stream:
                    if active_cancel is not None and active_cancel.is_set():
                        raise RequestCancelledError("Request cancelled")
                    now_wall = time.time()
                    last_activity_ts[0] = now_wall
                    if wall_timed_out.is_set() or (max_wall_timeout and (now_wall - stream_t0) > max_wall_timeout):
                        raise TimeoutError(timeout_reason[0])
                    last_chunk = chunk
                    if stream_id is None:
                        stream_id = getattr(chunk, "id", None)
                    if stream_provider is None:
                        stream_provider = _field_get(chunk, "provider")
                    if stream_model is None:
                        stream_model = getattr(chunk, "model", None)
                    chunk_usage = getattr(chunk, "usage", None)
                    if chunk_usage is not None:
                        last_usage = chunk_usage
                    choices = getattr(chunk, "choices", None)
                    if choices:
                        delta_obj = getattr(choices[0], "delta", None)
                        delta_text = getattr(delta_obj, "content", None) if delta_obj is not None else None
                        if delta_text:
                            if ttft_s is None:
                                ttft_s = now_wall - stream_t0
                            got_content[0] = True
                            raw_parts.append(delta_text)
                            fence_filter.feed(delta_text)
                        elif delta_obj is not None:
                            reasoning_delta = _field_get(delta_obj, "reasoning") or _field_get(delta_obj, "reasoning_content")
                            if isinstance(reasoning_delta, str) and reasoning_delta:
                                reasoning_chars += len(reasoning_delta)
                                if on_reasoning_progress is not None and (now_wall - last_reasoning_report) >= 2.0:
                                    last_reasoning_report = now_wall
                                    try:
                                        on_reasoning_progress(reasoning_chars, now_wall - stream_t0)
                                    except Exception:
                                        pass
            except RequestCancelledError:
                raise
            except Exception as stream_exc:
                if wall_timed_out.is_set():
                    raise TimeoutError(timeout_reason[0]) from stream_exc
                raise
            finally:
                watchdog_stop.set()
                self._active_stream = None
                close_fn = getattr(stream, "close", None)
                if callable(close_fn):
                    try:
                        close_fn()
                    except Exception:
                        pass
            fence_filter.flush()
            text = strip_code_fences("".join(raw_parts))
            in_tok = (getattr(last_usage, "prompt_tokens", 0) or 0) if last_usage is not None else 0
            out_tok = (getattr(last_usage, "completion_tokens", 0) or 0) if last_usage is not None else 0
            proxy = _StreamingResponseProxy(
                last_chunk,
                last_usage,
                stream_id=stream_id,
                stream_provider=stream_provider,
                stream_model=stream_model,
                ttft_s=ttft_s,
            )
            return text, in_tok, out_tok, proxy

        response = self._create_openai_completion(kwargs)
        text = strip_code_fences(response.choices[0].message.content)
        return text, response.usage.prompt_tokens, response.usage.completion_tokens, response

    def _generate_anthropic(self, prompt, system_instruction, temperature=0.7, thinking_budget=0, active_cancel=None, on_delta=None):
        kwargs = {
            "model": self.model_name,
            "max_tokens": 4096,
            "messages": [{"role": "user", "content": prompt}]
        }
        
        if thinking_budget > 0:
            kwargs["thinking"] = { "type": "enabled", "budget_tokens": thinking_budget }
            kwargs["temperature"] = 1.0 # Anthropic requires temperature=1.0 when thinking is enabled
            # max_tokens must safely exceed thinking budget block
            kwargs["max_tokens"] = max(kwargs["max_tokens"], thinking_budget + 1024)
        else:
            kwargs["temperature"] = 0.5 if temperature is None else float(temperature)
            
        if system_instruction:
            kwargs["system"] = [
                {
                    "type": "text",
                    "text": system_instruction,
                    "cache_control": {"type": "ephemeral"}
                }
            ]

        if on_delta is not None:
            raw_parts = []
            fence_filter = _StreamFenceFilter(on_delta)
            with self.anthropic_client.messages.stream(**kwargs) as stream:
                for text_chunk in stream.text_stream:
                    if active_cancel is not None and active_cancel.is_set():
                        raise RequestCancelledError("Request cancelled")
                    if text_chunk:
                        raw_parts.append(text_chunk)
                        fence_filter.feed(text_chunk)
                final_msg = stream.get_final_message()
            fence_filter.flush()
            text = strip_code_fences("".join(raw_parts))
            return text, final_msg.usage.input_tokens, final_msg.usage.output_tokens, final_msg

        response = self.anthropic_client.messages.create(**kwargs)
        
        # In Anthropic with thinking enabled, content block is a list: first text is 'thinking', second text is final text
        final_text = ""
        for block in response.content:
            if block.type == "text":
                final_text = block.text
                
        text = strip_code_fences(final_text)
        return text, response.usage.input_tokens, response.usage.output_tokens, response
