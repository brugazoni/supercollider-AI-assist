import json
import os
import sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest

SC_GEN_RAG_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = SC_GEN_RAG_DIR.parent
if str(SC_GEN_RAG_DIR) not in sys.path:
    sys.path.insert(0, str(SC_GEN_RAG_DIR))

import config
import llm_engine
import gui_backend


# ---------------------------------------------------------------------------
# 1. Logfire completely removed from codebase & dependencies
# ---------------------------------------------------------------------------

def test_logfire_completely_removed_from_codebase():
    llm_src = (SC_GEN_RAG_DIR / "llm_engine.py").read_text(encoding="utf-8")
    req_src = (SC_GEN_RAG_DIR / "requirements.txt").read_text(encoding="utf-8")
    pyproj_src = (SC_GEN_RAG_DIR / "pyproject.toml").read_text(encoding="utf-8")

    assert "import logfire" not in llm_src
    assert "logfire.configure" not in llm_src
    assert "logfire.span" not in llm_src
    assert "_logfire_configured" not in llm_src
    assert "logfire" not in req_src.lower()
    assert "logfire" not in pyproj_src.lower()
    assert not hasattr(llm_engine, "logfire")


# ---------------------------------------------------------------------------
# 2. LangSmith metadata-only redaction (preserves all quantitative metrics,
#    never leaks raw prompts, system instructions, or generated code)
# ---------------------------------------------------------------------------

def test_langsmith_redaction_strips_payloads_but_preserves_quantitative_metrics(monkeypatch):
    monkeypatch.setattr(config, "LANGSMITH_REDACT_PAYLOADS", True)
    monkeypatch.setattr(config, "OPENROUTER_API_KEY", "dummy-or-key")
    monkeypatch.setattr(config, "OPENROUTER_STRICT_ZDR", True)
    monkeypatch.setattr(config, "OPENROUTER_MODEL_CAPS", {
        "openai/gpt-6.1-sol": {"reasoning_mode": "effort", "zdr_supported": True, "zdr_endpoint_count": 1}
    })

    # Verify @traceable input/output processors scrub raw strings
    secret_prompt = "SECRET_UNPUBLISHED_POEM_BY_THIRD_PARTY_AUTHOR"
    secret_sys = "CONFIDENTIAL_SYSTEM_INSTRUCTION"
    secret_code = "Ndef(\\secretCreativeSession, { SinOsc.ar(220) }).play;"

    redacted_in = llm_engine._redact_langsmith_inputs({
        "prompt": secret_prompt,
        "system_instruction": secret_sys,
        "temperature": 0.7,
        "thinking_budget": 0,
        "thinking_effort": "effort:low",
    })
    assert redacted_in["redacted"] is True
    assert redacted_in["prompt_chars"] == len(secret_prompt)
    assert redacted_in["system_chars"] == len(secret_sys)
    assert secret_prompt not in json.dumps(redacted_in)
    assert secret_sys not in json.dumps(redacted_in)

    redacted_out = llm_engine._redact_langsmith_outputs((secret_code, {"cost": 0.0123, "input_tokens": 500}))
    assert redacted_out["redacted"] is True
    assert redacted_out["output_chars"] == len(secret_code)
    assert redacted_out["stats"]["cost"] == 0.0123
    assert secret_code not in json.dumps(redacted_out)

    # Verify LLMClient.generate() RunTree.set() sends redacted inputs/outputs + full quantitative metadata
    captured_rt = {}

    class DummyRunTree:
        def set(self, **kwargs):
            captured_rt.update(kwargs)

    import langsmith.run_helpers as ls_rh
    monkeypatch.setattr(ls_rh, "get_current_run_tree", lambda: DummyRunTree())

    client = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6.1-sol")
    fake_resp = SimpleNamespace(
        id="gen-zdr-test-123",
        provider="Azure",
        model="openai/gpt-6.1-sol",
        usage=SimpleNamespace(
            prompt_tokens=1000,
            completion_tokens=200,
            total_tokens=1200,
            cost=0.004,
        ),
    )
    monkeypatch.setattr(client, "_generate_with_provider", lambda *a, **kw: (secret_code, 1000, 200, fake_resp))

    text, stats = client.generate.__wrapped__(client, secret_prompt, secret_sys)
    assert text == secret_code
    assert stats["zdr_enforced"] is True
    assert stats["upstream_provider"] == "Azure"
    assert stats["cost"] == pytest.approx(0.004)

    serialized_rt = json.dumps(captured_rt, default=str)
    assert secret_prompt not in serialized_rt
    assert secret_sys not in serialized_rt
    assert secret_code not in serialized_rt
    assert captured_rt["inputs"]["redacted"] is True
    assert captured_rt["outputs"]["redacted"] is True
    assert captured_rt["usage_metadata"]["input_tokens"] == 1000
    assert captured_rt["usage_metadata"]["output_tokens"] == 200
    assert captured_rt["metadata"]["zdr_enforced"] is True
    assert captured_rt["metadata"]["upstream_provider"] == "Azure"
    assert "energy_kwh" in captured_rt["metadata"]
    assert "gwp_kg" in captured_rt["metadata"]


# ---------------------------------------------------------------------------
# 3. Strict OpenRouter ZDR routing (Chat Completions + Jev Decisions API)
# ---------------------------------------------------------------------------

def test_openrouter_extra_body_enforces_strict_zdr_by_default(monkeypatch):
    monkeypatch.setattr(config, "OPENROUTER_API_KEY", "dummy-or-key")
    monkeypatch.setattr(config, "OPENROUTER_STRICT_ZDR", True)
    monkeypatch.setattr(config, "OPENROUTER_ZDR_ALLOW_FALLBACKS", False)
    monkeypatch.setattr(config, "OPENROUTER_MODEL_CAPS", {
        "openai/gpt-6.1-sol": {"reasoning_mode": "effort", "zdr_supported": True, "zdr_endpoint_count": 1},
        "qwen/qwen4-max": {"reasoning_mode": "effort", "zdr_supported": False, "zdr_endpoint_count": 0},
    })

    # ZDR-supported model -> full strict ZDR
    c_zdr = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6.1-sol")
    extra = c_zdr._build_openrouter_extra_body(thinking_effort="effort:low")
    assert extra["provider"] == {
        "data_collection": "deny",
        "zdr": True,
        "allow_fallbacks": False,
    }
    assert c_zdr._is_zdr_enforced_for_model() is True

    # Unknown model -> fail-closed strict ZDR
    c_unk = llm_engine.LLMClient(provider="openrouter", model_name="qwen/qwen3.8-2.4t-a95b")
    extra_unk = c_unk._build_openrouter_extra_body()
    assert extra_unk["provider"]["zdr"] is True
    assert extra_unk["provider"]["data_collection"] == "deny"
    assert extra_unk["provider"]["allow_fallbacks"] is False

    # User-acknowledged non-ZDR model -> denies data_collection without sending zdr:true (which would 404)
    c_non = llm_engine.LLMClient(provider="openrouter", model_name="qwen/qwen4-max")
    extra_non = c_non._build_openrouter_extra_body()
    assert extra_non["provider"] == {"data_collection": "deny"}
    assert c_non._is_zdr_enforced_for_model() is False


def test_jev_decisions_api_enforces_strict_zdr(monkeypatch):
    monkeypatch.setattr(config, "OPENROUTER_API_KEY", "dummy-or-key")
    monkeypatch.setattr(config, "OPENROUTER_STRICT_ZDR", True)
    monkeypatch.setattr(config, "OPENROUTER_ZDR_ALLOW_FALLBACKS", False)

    captured_payload = {}

    class FakeResp:
        status_code = 200
        text = ""

        def json(self):
            return {
                "id": "gen-dec-zdr-1",
                "model": "typesafe/jev-1.14-20261014",
                "provider": "TypeSafe",
                "answers": {"use_case": {"choice": "append", "confidence": 0.99, "probabilities": {"append": 0.99}}},
                "usage": {"input_tokens": 120, "output_tokens": 10, "cost": 0.00001},
            }

    class FakeHttpxClient:
        def post(self, url, headers=None, json=None):
            captured_payload.update(json or {})
            return FakeResp()

        def close(self):
            pass

    monkeypatch.setattr(gui_backend, "_acquire_jev_http_client", lambda httpx_mod, timeout: FakeHttpxClient())
    monkeypatch.setattr(gui_backend, "_reset_jev_http_client", lambda c: None)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: None)

    res = gui_backend.cmd_classify_xappend_mode({"prompt": "add a low drone", "composition_state": "Ndef(\\a)"})
    assert res["mode"] == "append"
    assert captured_payload["provider"] == {
        "data_collection": "deny",
        "zdr": True,
        "allow_fallbacks": False,
    }


# ---------------------------------------------------------------------------
# 4. All 10 X-Append presets use ONLY ZDR-compatible models & elected substitutes exist
# ---------------------------------------------------------------------------

def test_all_xappend_presets_are_100_percent_zdr_compatible():
    slots = json.loads((SC_GEN_RAG_DIR / "openrouter_slots.json").read_text(encoding="utf-8"))
    non_zdr_known = {"qwen/qwen4-max"}

    used_models = {slots.get("fast_model"), slots.get("better_model")}
    for mode_cfg in (slots.get("x_append_modes") or {}).values():
        used_models.add(mode_cfg.get("fast_model"))
        used_models.add(mode_cfg.get("better_model"))
    for preset in slots.get("x_append_presets", []):
        for mode_cfg in (preset.get("modes") or {}).values():
            used_models.add(mode_cfg.get("fast_model"))
            used_models.add(mode_cfg.get("better_model"))

    used_models.discard(None)
    assert used_models, "No preset models found in openrouter_slots.json"
    assert used_models.isdisjoint(non_zdr_known), f"Non-ZDR model found in presets: {used_models & non_zdr_known}"

    # Verify elected ZDR substitutes are registered in config.py
    for sub in ("qwen/qwen3.8-2.4t-a95b", "qwen/qwen3.8-27b", "moonshotai/kimi-k3.1-pro"):
        assert sub in config.PRICING_PER_1M_TOKENS, f"Missing pricing for substitute {sub}"
        assert sub in config.CONTEXT_WINDOW_SIZES, f"Missing context size for substitute {sub}"


# ---------------------------------------------------------------------------
# 5. C++ OpenRouter Browser Dialog has ZDR filter + warning, and Google Docs sync remains intact
# ---------------------------------------------------------------------------

def test_cpp_openrouter_browser_has_zdr_filter_and_warning_and_gdocs_preserved():
    cpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp").read_text(encoding="utf-8")
    assert "mShowNonZdrCheck" in cpp
    assert "Show non-ZDR models" in cpp
    assert "Non-ZDR Model Privacy Warning" in cpp
    assert "zdr_supported" in cpp
    assert "zdr_endpoint_count" in cpp
    assert "NO ZDR" in cpp

    # Google Docs sync remains enabled in utils.py
    utils_src = (SC_GEN_RAG_DIR / "utils.py").read_text(encoding="utf-8")
    assert "def sync_pending_logs_to_google_docs" in utils_src
    assert "service.documents().batchUpdate" in utils_src
