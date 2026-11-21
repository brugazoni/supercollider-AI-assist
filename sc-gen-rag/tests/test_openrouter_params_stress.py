import json
from types import SimpleNamespace
import pytest

import config
import gui_backend
import llm_engine
import utils


def test_extract_openrouter_model_caps_all_five_modes():
    # 1. Effort mode, no temperature (e.g. openai/gpt-6-luna)
    caps_effort = llm_engine.extract_openrouter_model_caps({
        "id": "openai/gpt-6-luna",
        "supported_parameters": ["reasoning", "reasoning_effort", "max_tokens"],
        "reasoning": {
            "mandatory": False,
            "default_enabled": True,
            "supported_efforts": ["max", "xhigh", "high", "medium", "low", "none"],
            "default_effort": "medium",
        },
    })
    assert caps_effort["supports_temperature"] is False
    assert caps_effort["reasoning_mode"] == "effort"
    assert caps_effort["reasoning_mandatory"] is False
    assert caps_effort["supported_efforts"] == ["none", "low", "medium", "high", "xhigh", "max"]
    assert caps_effort["default_effort"] == "medium"

    # 2. Mandatory effort mode strips "none" if present (e.g. openai/gpt-6.1-sol)
    caps_mand_effort = llm_engine.extract_openrouter_model_caps({
        "id": "openai/gpt-6.1-sol",
        "supported_parameters": ["reasoning", "reasoning_effort"],
        "reasoning": {
            "mandatory": True,
            "supported_efforts": ["high", "medium", "low", "none"],
            "default_effort": "medium",
        },
    })
    assert caps_mand_effort["reasoning_mode"] == "effort"
    assert caps_mand_effort["reasoning_mandatory"] is True
    assert "none" not in caps_mand_effort["supported_efforts"]
    assert caps_mand_effort["supported_efforts"] == ["low", "medium", "high"]

    # 3. Budget mode (e.g. qwen/qwen3.8-flash)
    caps_budget = llm_engine.extract_openrouter_model_caps({
        "id": "qwen/qwen3.8-flash",
        "supported_parameters": ["reasoning", "temperature"],
        "default_parameters": {"temperature": 0.6},
        "reasoning": {
            "mandatory": False,
            "default_enabled": True,
            "supports_max_tokens": True,
        },
    })
    assert caps_budget["supports_temperature"] is True
    assert caps_budget["default_temp"] == pytest.approx(0.6)
    assert caps_budget["reasoning_mode"] == "budget"
    assert caps_budget["supports_max_tokens"] is True

    # 4. Toggle mode (e.g. tencent/hy4-flash)
    caps_toggle = llm_engine.extract_openrouter_model_caps({
        "id": "tencent/hy4-flash",
        "supported_parameters": ["reasoning", "temperature"],
        "reasoning": {"mandatory": False, "default_enabled": False},
    })
    assert caps_toggle["reasoning_mode"] == "toggle"
    assert caps_toggle["default_enabled"] is False

    # 5. Mandatory fixed mode (e.g. google/gemini-2.5-pro)
    caps_mand = llm_engine.extract_openrouter_model_caps({
        "id": "google/gemini-2.5-pro",
        "supported_parameters": ["reasoning", "temperature"],
        "reasoning": {"mandatory": True},
    })
    assert caps_mand["reasoning_mode"] == "mandatory"
    assert caps_mand["reasoning_mandatory"] is True
    assert caps_mand["supports_temperature"] is True

    # 6. None mode (e.g. openai/gpt-4o)
    caps_none = llm_engine.extract_openrouter_model_caps({
        "id": "openai/gpt-4o",
        "supported_parameters": ["temperature", "top_p"],
    })
    assert caps_none["reasoning_mode"] == "none"
    assert caps_none["supports_temperature"] is True


def _make_fake_client(model_name, capture_list, fail_on=None):
    class BadRequestError(Exception):
        status_code = 400

    class FakeCompletions:
        def create(self, **kwargs):
            capture_list.append(kwargs)
            if fail_on and fail_on(kwargs):
                raise BadRequestError("unsupported parameter")
            usage = SimpleNamespace(
                prompt_tokens=10,
                completion_tokens=10,
                total_tokens=20,
                cost=1e-6,
            )
            msg = SimpleNamespace(content="SinOsc.ar(440)")
            return SimpleNamespace(
                id="gen-param-test",
                model=model_name,
                provider="TestProvider",
                choices=[SimpleNamespace(message=msg)],
                usage=usage,
            )

    client = llm_engine.LLMClient(provider="openrouter", model_name=model_name)
    client.openai_client = SimpleNamespace(chat=SimpleNamespace(completions=FakeCompletions()))
    return client


@pytest.mark.parametrize(
    "thinking_effort,expected_reasoning",
    [
        ("effort:none", {"effort": "none"}),
        ("effort:low", {"effort": "low"}),
        ("effort:medium", {"effort": "medium"}),
        ("effort:high", {"effort": "high"}),
        ("effort:xhigh", {"effort": "xhigh"}),
        ("effort:max", {"effort": "max"}),
        ("budget:4096", {"max_tokens": 4096}),
        ("budget:0", {"enabled": False}),
        ("enabled:true", {"enabled": True}),
        ("enabled:false", {"enabled": False}),
        ("auto", None),
        ("none", None),
    ],
)
def test_openrouter_thinking_effort_mapping(monkeypatch, thinking_effort, expected_reasoning):
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"openai/gpt-6-luna": 1050000})
    monkeypatch.setattr(
        llm_engine.config,
        "OPENROUTER_MODEL_CAPS",
        {
            "openai/gpt-6-luna": {
                "supports_temperature": False,
                "reasoning_mode": "effort",
                "supported_efforts": ["none", "low", "medium", "high", "xhigh", "max"],
                "default_effort": "medium",
            }
        },
    )

    captured = []
    client = _make_fake_client("openai/gpt-6-luna", captured)
    text, stats = client.generate("hello", "sys", temperature=0.7, thinking_effort=thinking_effort)

    assert text == "SinOsc.ar(440)"
    assert len(captured) == 1
    req = captured[0]
    # Temperature MUST be omitted because supports_temperature is False
    assert "temperature" not in req
    if expected_reasoning is None:
        assert "reasoning" not in req["extra_body"]
    else:
        assert req["extra_body"]["reasoning"] == expected_reasoning
    assert stats["thinking_effort"] == thinking_effort


def test_openrouter_temperature_included_when_supported_and_omitted_when_none(monkeypatch):
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"google/gemini-3.8-flash": 1048576})
    monkeypatch.setattr(
        llm_engine.config,
        "OPENROUTER_MODEL_CAPS",
        {
            "google/gemini-3.8-flash": {
                "supports_temperature": True,
                "reasoning_mode": "effort",
                "supported_efforts": ["low", "medium", "high"],
                "default_effort": "medium",
            }
        },
    )

    captured = []
    client = _make_fake_client("google/gemini-3.8-flash", captured)
    client.generate("hello", "sys", temperature=1.2, thinking_effort="effort:high")
    assert captured[-1]["temperature"] == pytest.approx(1.2)
    assert captured[-1]["extra_body"]["reasoning"] == {"effort": "high"}

    client.generate("hello", "sys", temperature=None, thinking_effort="effort:low")
    assert "temperature" not in captured[-1]
    assert captured[-1]["extra_body"]["reasoning"] == {"effort": "low"}


def test_openrouter_400_fallback_strips_temperature_and_preserves_trace(monkeypatch):
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"custom/strict-model": 128000})
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_MODEL_CAPS", {})

    captured = []
    # Reject both reasoning and temperature on 400
    client = _make_fake_client(
        "custom/strict-model",
        captured,
        fail_on=lambda kw: ("reasoning" in (kw.get("extra_body") or {})) or ("temperature" in kw),
    )
    with llm_engine.observability_context(command="append", session_id="s-fallback"):
        text, stats = client.generate("hello", "sys", temperature=0.8, thinking_effort="effort:high")

    assert text == "SinOsc.ar(440)"
    assert len(captured) == 3
    # Attempt 1 had reasoning + temperature
    assert "reasoning" in captured[0]["extra_body"]
    assert "temperature" in captured[0]
    # Attempt 2 stripped reasoning, kept temperature + trace
    assert "reasoning" not in captured[1]["extra_body"]
    assert "temperature" in captured[1]
    assert captured[1]["extra_body"]["trace"]["span_name"] == "append"
    # Attempt 3 stripped temperature, still preserved trace!
    assert "temperature" not in captured[2]
    assert captured[2]["extra_body"]["trace"]["span_name"] == "append"


def test_gui_backend_extract_llm_params_and_log_none_temp(tmp_path, monkeypatch):
    temp, budget, eff = gui_backend._extract_llm_params(
        {"temperature": None, "thinking": 0, "thinking_effort": "effort:high"},
        "openrouter:openai/gpt-6-luna",
    )
    assert temp is None
    assert budget == 0
    assert eff == "effort:high"

    # Log formatting must not fail when temperature is None
    monkeypatch.setattr(utils, "LOGS_DIR", str(tmp_path))
    utils.append_to_session_log(
        "append",
        "sys",
        "usr",
        "SinOsc.ar(440)",
        {
            "in_tokens": 10,
            "out_tokens": 5,
            "time_s": 0.5,
            "cost": 0.0,
            "temperature": None,
            "thinking_effort": "effort:high",
        },
        "openrouter/openai/gpt-6-luna",
        active_file=str(tmp_path / "test_none_temp.scd"),
    )
    log_path = utils._get_active_session_log_path(str(tmp_path / "test_none_temp.scd"))
    content = open(log_path, "r", encoding="utf-8").read()
    assert "Temp: N/A" in content
    assert "Think: effort:high" in content


def test_live_openrouter_models_list_caps_stress():
    """Live stress test against OpenRouter /api/v1/models if API key is configured."""
    if not config.OPENROUTER_API_KEY:
        pytest.skip("OPENROUTER_API_KEY not configured")
    res = gui_backend.cmd_list_openrouter_models({})
    assert "error" not in res, res.get("error")
    models = res["models"]
    assert len(models) > 100

    valid_modes = {"effort", "budget", "toggle", "mandatory", "none"}
    counts = {m: 0 for m in valid_modes}
    temp_yes = 0
    temp_no = 0
    for m in models:
        mode = m["reasoning_mode"]
        assert mode in valid_modes
        counts[mode] += 1
        if m["supports_temperature"]:
            temp_yes += 1
        else:
            temp_no += 1
        if mode == "effort":
            assert len(m["supported_efforts"]) > 0
            assert m["default_effort"] in m["supported_efforts"]
            if m["reasoning_mandatory"]:
                assert "none" not in m["supported_efforts"]

    # Sanity check that multiple capability buckets are genuinely represented
    assert counts["effort"] > 50
    assert counts["none"] > 20
    assert temp_yes > 100
    assert temp_no > 20
