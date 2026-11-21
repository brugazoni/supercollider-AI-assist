import json
import os
from types import SimpleNamespace
import pytest

import config
import gui_backend
import llm_engine
import utils


def test_resolve_ecologits_model_openrouter_variants():
    assert llm_engine.resolve_ecologits_model("openrouter", "openai/gpt-6-luna") == ("openai", "gpt-6-luna")
    assert llm_engine.resolve_ecologits_model("openrouter", "openai/gpt-6.1-sol") == ("openai", "gpt-6.1-sol")
    assert llm_engine.resolve_ecologits_model("openrouter", "anthropic/claude-sonnet-5.5") == ("anthropic", "claude-sonnet-5-5")
    assert llm_engine.resolve_ecologits_model("openrouter", "google/gemini-3.8-flash") == ("google_genai", "gemini-3.8-flash")
    assert llm_engine.resolve_ecologits_model("openrouter", "~google/gemini-flash-latest") == ("google_genai", "gemini-flash-latest")
    assert llm_engine.resolve_ecologits_model("openrouter", "openai/gpt-4o:free") == ("openai", "gpt-4o")
    assert llm_engine.resolve_ecologits_model("openrouter", "meta-llama/llama-3.1-8b-instruct") == (
        "huggingface_hub",
        "meta-llama/Meta-Llama-3.1-8B-Instruct",
    )
    assert llm_engine.resolve_ecologits_model("openrouter", "unknownvendor/nonexistent-model-xyz") is None


def test_compute_ecologits_impacts_openrouter_registered_and_unregistered():
    impact_data, ranges, flag, source, eco_model, warnings_list, eco_fb = llm_engine._compute_ecologits_impacts(
        provider="openrouter",
        model_name="openai/gpt-6-luna",
        in_tok=100,
        out_tok=200,
        latency=3.5,
        response_obj=None,
    )
    assert eco_fb is False
    assert source == "ecologits"
    assert eco_model == "openai/gpt-6-luna"
    assert impact_data["energy_kwh"] > 0
    assert impact_data["gwp_kg"] > 0
    assert impact_data["adpe_kg"] > 0
    assert impact_data["pe_mj"] > 0
    assert impact_data["wcf_l"] > 0
    assert "energy_kwh" in ranges
    assert ranges["energy_kwh"]["min"] <= impact_data["energy_kwh"] <= ranges["energy_kwh"]["max"]
    assert "EcoLogits" in flag
    assert "model-arch-not-released" in warnings_list

    # Unregistered model must cleanly flag eco_fb=True
    fb_data, fb_ranges, fb_flag, fb_source, fb_model, fb_warnings, fb_flag_bool = llm_engine._compute_ecologits_impacts(
        provider="openrouter",
        model_name="unknownvendor/nonexistent-model-xyz",
        in_tok=100,
        out_tok=200,
        latency=1.0,
        response_obj=None,
    )
    assert fb_flag_bool is True
    assert fb_source == "fallback_heuristic"
    assert fb_model is None
    assert fb_ranges == {}
    assert fb_warnings == []
    assert fb_data["wcf_l"] == 0.0
    assert "not in EcoLogits repository" in fb_flag


def test_llm_client_openrouter_nonstream_extracts_verified_usage_and_trace(monkeypatch):
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"openai/gpt-6-luna": 1050000})

    captured_kwargs = {}

    class FakeCompletions:
        def create(self, **kwargs):
            captured_kwargs.update(kwargs)
            usage = SimpleNamespace(
                prompt_tokens=20,
                completion_tokens=21,
                total_tokens=41,
                cost=1.25e-05,
                is_byok=False,
                cost_details={
                    "upstream_inference_cost": 1.25e-05,
                    "upstream_inference_prompt_cost": 2.0e-06,
                    "upstream_inference_completions_cost": 1.05e-05,
                },
                prompt_tokens_details={"cached_tokens": 4, "cache_write_tokens": 0},
                completion_tokens_details={"reasoning_tokens": 14},
            )
            msg = SimpleNamespace(content="```supercollider\nSinOsc.ar(440)\n```")
            return SimpleNamespace(
                id="gen-test-123",
                model="openai/gpt-6-luna",
                provider="OpenAI",
                choices=[SimpleNamespace(message=msg)],
                usage=usage,
            )

    client = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6-luna")
    client.openai_client = SimpleNamespace(chat=SimpleNamespace(completions=FakeCompletions()))

    with llm_engine.observability_context(command="append", trace_name="SC: append", session_id="sess-42"):
        text, stats = client.generate("make a sine", "sys", thinking_budget=128)

    assert text == "SinOsc.ar(440)"
    assert captured_kwargs["extra_body"]["reasoning"] == {"max_tokens": 128}
    assert captured_kwargs["extra_body"]["trace"] == {
        "trace_name": "SC: append",
        "generation_name": "LLM_Generate",
        "span_name": "append",
        "session_id": "sess-42",
    }

    assert stats["in_tokens"] == 20
    assert stats["out_tokens"] == 21
    assert stats["reasoning_tokens"] == 14
    assert stats["cached_tokens"] == 4
    assert stats["cost"] == pytest.approx(1.25e-05)
    assert stats["prompt_cost"] == pytest.approx(2.0e-06)
    assert stats["completion_cost"] == pytest.approx(1.05e-05)
    assert stats["cost_fb"] is False
    assert stats["cost_source"] == "openrouter_api"
    assert stats["context_limit"] == 1050000
    assert stats["context_fb"] is False
    assert stats["openrouter_id"] == "gen-test-123"
    assert stats["upstream_provider"] == "OpenAI"
    assert stats["eco_fb"] is False
    assert stats["eco_source"] == "ecologits"
    assert stats["eco_model"] == "openai/gpt-6-luna"
    assert stats["wcf_l"] > 0


def test_llm_client_openrouter_streaming_preserves_usage_and_400_trace_fallback(monkeypatch):
    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "test-or-key")
    monkeypatch.setattr(llm_engine.config, "CONTEXT_WINDOW_SIZES", {"openai/gpt-6-luna": 1050000})

    attempts = []

    class BadRequestError(Exception):
        status_code = 400

    class FakeCompletions:
        def create(self, **kwargs):
            attempts.append(kwargs)
            if "reasoning" in (kwargs.get("extra_body") or {}):
                raise BadRequestError("reasoning unsupported")

            chunks = [
                SimpleNamespace(
                    id="gen-stream-99",
                    model="openai/gpt-6-luna",
                    provider="OpenAI",
                    choices=[SimpleNamespace(delta=SimpleNamespace(content="SinOsc"))],
                    usage=None,
                ),
                SimpleNamespace(
                    id="gen-stream-99",
                    model="openai/gpt-6-luna",
                    provider="OpenAI",
                    choices=[SimpleNamespace(delta=SimpleNamespace(content=".ar()"))],
                    usage=SimpleNamespace(
                        prompt_tokens=10,
                        completion_tokens=5,
                        total_tokens=15,
                        cost=3.5e-06,
                        cost_details={
                            "upstream_inference_prompt_cost": 1.0e-06,
                            "upstream_inference_completions_cost": 2.5e-06,
                        },
                        prompt_tokens_details=None,
                        completion_tokens_details=None,
                    ),
                ),
                # Trailing empty-usage chunk to verify proxy preserves earlier usage
                SimpleNamespace(
                    id="gen-stream-99",
                    model="openai/gpt-6-luna",
                    provider="OpenAI",
                    choices=[],
                    usage=None,
                ),
            ]
            return iter(chunks)

    client = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6-luna")
    client.openai_client = SimpleNamespace(chat=SimpleNamespace(completions=FakeCompletions()))

    deltas = []
    with llm_engine.observability_context(command="fix", session_id="sess-99"):
        text, stats = client.generate("fix", "sys", on_delta=deltas.append)

    assert len(attempts) == 2
    # Second attempt stripped 'reasoning' but kept 'trace'
    assert "reasoning" not in attempts[1]["extra_body"]
    assert attempts[1]["extra_body"]["trace"]["span_name"] == "fix"

    assert text == "SinOsc.ar()"
    assert "".join(deltas) == "SinOsc.ar()"
    assert stats["cost"] == pytest.approx(3.5e-06)
    assert stats["cost_fb"] is False
    assert stats["openrouter_id"] == "gen-stream-99"
    assert stats["upstream_provider"] == "OpenAI"
    assert "ttft_s" in stats


def test_merge_stats_preserves_booleans_and_non_additive_fields():
    s1 = {
        "in_tokens": 1000,
        "out_tokens": 200,
        "total_tokens": 1200,
        "reasoning_tokens": 50,
        "time_s": 1.5,
        "cost": 0.001,
        "cost_fb": False,
        "context_limit": 1000000,
        "context_fb": False,
        "eco_fb": False,
        "temperature": 0.7,
        "energy_kwh": 0.0001,
        "wcf_l": 0.0004,
        "impact_ranges": {"energy_kwh": {"min": 0.00008, "max": 0.00012}},
        "eco_warnings": ["model-arch-not-released"],
    }
    s2 = {
        "in_tokens": 2000,
        "out_tokens": 800,
        "total_tokens": 2800,
        "reasoning_tokens": 100,
        "time_s": 2.5,
        "cost": 0.002,
        "cost_fb": True,
        "context_limit": 1000000,
        "context_fb": False,
        "eco_fb": True,
        "temperature": 0.5,
        "energy_kwh": 0.0002,
        "wcf_l": 0.0008,
        "impact_ranges": {"energy_kwh": {"min": 0.00016, "max": 0.00024}},
        "eco_warnings": ["model-arch-not-released", "model-arch-multimodal"],
    }
    merged = gui_backend._merge_stats(s1, s2)
    assert merged["in_tokens"] == 3000
    assert merged["out_tokens"] == 1000
    assert merged["reasoning_tokens"] == 150
    assert merged["cost"] == pytest.approx(0.003)
    assert merged["cost_fb"] is True
    assert merged["context_fb"] is False
    assert merged["eco_fb"] is True
    assert merged["context_limit"] == 1000000
    assert merged["temperature"] == 0.5
    assert merged["context_usage_pct"] == pytest.approx(0.4)
    assert merged["wcf_l"] == pytest.approx(0.0012)
    assert merged["impact_ranges"]["energy_kwh"]["min"] == pytest.approx(0.00024)
    assert merged["impact_ranges"]["energy_kwh"]["max"] == pytest.approx(0.00036)
    assert merged["eco_warnings"] == ["model-arch-not-released", "model-arch-multimodal"]


def test_append_to_session_log_writes_liters_and_provenance(tmp_path, monkeypatch):
    monkeypatch.setattr(utils, "LOGS_DIR", str(tmp_path))
    stats = {
        "in_tokens": 20,
        "out_tokens": 21,
        "reasoning_tokens": 14,
        "cached_tokens": 4,
        "time_s": 1.25,
        "ttft_s": 0.42,
        "cost": 4.9e-06,
        "prompt_cost": 2.4e-06,
        "completion_cost": 2.5e-06,
        "cost_fb": False,
        "cost_source": "openrouter_api",
        "context_limit": 1050000,
        "context_fb": False,
        "context_usage_pct": 0.0,
        "energy_kwh": 0.000027,
        "gwp_kg": 0.000011,
        "adpe_kg": 6.64e-11,
        "pe_mj": 0.000275,
        "wcf_l": 0.000097,
        "impact_ranges": {"energy_kwh": {"min": 0.000026, "max": 0.000028}},
        "environmental_estimated_flag": "EcoLogits v0.11.3 (openai/gpt-6-luna)",
        "eco_fb": False,
        "eco_source": "ecologits",
        "eco_model": "openai/gpt-6-luna",
        "openrouter_id": "gen-abc-123",
        "upstream_provider": "OpenAI",
        "temperature": 0.7,
    }
    utils.append_to_session_log(
        "generate_code",
        "sys prompt",
        "user prompt",
        "SinOsc.ar(440)",
        stats,
        "openrouter/openai/gpt-6-luna",
        active_file=str(tmp_path / "piece.scd"),
    )

    log_path = utils._get_active_session_log_path(str(tmp_path / "piece.scd"))
    with open(log_path, "r", encoding="utf-8") as f:
        md = f.read()

    assert "- WCF: 0.000097 L" in md
    assert " m3" not in md
    assert "$0.0000049" in md
    assert "reasoning: 14, cached: 4" in md
    assert "Upstream: OpenAI | Cost Source: openrouter_api | OpenRouter ID: `gen-abc-123`" in md
    assert "(range: 0.000026..0.000028)" in md

    summary = utils.get_session_stats_summary(active_file=str(tmp_path / "piece.scd"))
    assert summary["wcf_unit"] == "L"
    assert summary["total_wcf"] == pytest.approx(0.000097)
    assert summary["any_cost_fb"] is False
    assert summary["any_eco_fb"] is False
    assert summary["any_ctx_fb"] is False
    assert len(summary["generations"]) == 1
    assert summary["generations"][0]["openrouter_id"] == "gen-abc-123"
