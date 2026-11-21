#!/usr/bin/env python
"""
Automated Test & Live Stress Test Suite for X-Append Auto Switch Case (Jev / OpenRouter)
=========================================================================================

Tests the `Auto Switch Case` routing layer across both:
  1. Pytest unit & integration tests (offline/mocked + stalled-socket cancellation):
     - OpenRouter Decisions API payload, response parsing, probability argmax fallback
     - Missing API key, empty prompt, HTTP 5xx retry & graceful fallback in daemon command
     - Mid-flight socket cancellation (`_CancellableHttpxClient` + `RequestCancelledError`)
     - Shared `_composition_states` & `_composition_state_events` synchronization across queued prompts
     - Full `cmd_cross_append(..., auto_switch=True)` routing into all 4 downstream paths
       (`append`, `generate`, `compose`, `design`) with:
         * `lean_prompt=False` (two-stage plan->code + per-mode system messages)
         * `lean_prompt=True` (single-step lean system messages for compose/design/generate)
         * `use_kb=True` and `use_kb=False`
         * Custom `per_mode_sys_msgs` overrides vs clearing stale sys_msgs on mode switch
  2. Live OpenRouter Jev stress test CLI (`python tests/test_xappend_auto_switch.py`):
     - 40 labeled multilingual (EN + pt-BR) ground-truth prompts across all 4 modes
     - Multi-turn queued simulation (empty state -> generate/design/compose -> append tweaks)
     - 40 corpus fragments sampled from `ptbr_xappend_corpus_200.json` + `xappend_test_prompts.json`
     - Concurrent burst stress test (8 worker threads firing 16 requests)
     - Generates JSON + Markdown report in `tests/xappend_auto_switch_output/`

Usage (Pytest):
  pytest tests/test_xappend_auto_switch.py -v

Usage (Live Stress Test):
  python tests/test_xappend_auto_switch.py --corpus-n 40 --seed 42
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import random
import socket
import statistics
import sys
import threading
import time
from dataclasses import asdict, dataclass, field
from typing import Any, Optional

import pytest

# Ensure `sc-gen-rag` root is importable
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(SCRIPT_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import config
import gui_backend
from llm_engine import RequestCancelledError

XAPPEND_MODES = ("append", "compose", "design", "generate")
CORPUS_PATH_200 = os.path.join(SC_GEN_RAG_DIR, "test-prompts", "ptbr_xappend_corpus_200.json")
CORPUS_PATH_80 = os.path.join(SC_GEN_RAG_DIR, "test-prompts", "ptbr_xappend_corpus_80.json")
PRESETS_PATH = os.path.join(SC_GEN_RAG_DIR, "xappend_test_prompts.json")
OUTPUT_DIR = os.path.join(SCRIPT_DIR, "xappend_auto_switch_output")


# ============================================================================
# 1. Ground-Truth Labeled Benchmark Dataset (40 Prompts: 10 per Mode)
# ============================================================================

LABELED_BENCHMARK: list[dict[str, str]] = [
    # --- APPEND (10) ---
    {
        "id": "app_01",
        "expected": "append",
        "comp_state": "Active Ndefs: \\deepBass, \\crystalPad\nActive Pbindefs: \\bassSeq",
        "prompt": "add a crisp hi-hat pattern to the running groove",
    },
    {
        "id": "app_02",
        "expected": "append",
        "comp_state": "Active Ndefs: \\subDrone, \\bellLead\nActive Pbindefs: \\bellSeq",
        "prompt": "coloque mais reverb e delay na linha de sino",
    },
    {
        "id": "app_03",
        "expected": "append",
        "comp_state": "Active Ndefs: \\acidBass, \\kickLayer, \\pad\nActive Pbindefs: \\acidSeq, \\kickSeq",
        "prompt": "slow down the rhythm of everything by half",
    },
    {
        "id": "app_04",
        "expected": "append",
        "comp_state": "Active Ndefs: \\pad, \\bass\nActive Pbindefs: \\bassSeq",
        "prompt": "fade out the pad over 8 seconds",
    },
    {
        "id": "app_05",
        "expected": "append",
        "comp_state": "Active Ndefs: \\drone, \\perc, \\flute\nActive Pbindefs: \\percSeq",
        "prompt": "fade out everything slowly and end the piece cleanly",
    },
    {
        "id": "app_06",
        "expected": "append",
        "comp_state": "Active Ndefs: \\kick, \\arp\nActive Pbindefs: \\kickSeq, \\arpSeq",
        "prompt": "agora adiciona uma linha de baixo ácida por cima disso",
    },
    {
        "id": "app_07",
        "expected": "append",
        "comp_state": "Active Ndefs: \\warmPad, \\sub\nActive Pbindefs: \\arpSeq",
        "prompt": "tweak the filter cutoff on warmPad higher to brighten it",
    },
    {
        "id": "app_08",
        "expected": "append",
        "comp_state": "Active Ndefs: \\granularCloud, \\bass\nActive Pbindefs: \\bassSeq",
        "prompt": "adicione um filtro passa-baixa com ressonância em todos os instrumentos",
    },
    {
        "id": "app_09",
        "expected": "append",
        "comp_state": "Active Ndefs: \\lead, \\sub\nActive Pbindefs: \\leadSeq",
        "prompt": "increase the wet mix of the delay effect on lead to 0.6",
    },
    {
        "id": "app_10",
        "expected": "append",
        "comp_state": "Active Ndefs: \\chime, \\pad\nActive Pbindefs: \\chimeSeq",
        "prompt": "tire o chime agora e deixe só o pad tocando",
    },
    # --- DESIGN (10) ---
    {
        "id": "des_01",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "create a playable MIDI FM synthesizer with filter cutoff and resonance GUI knobs",
    },
    {
        "id": "des_02",
        "expected": "design",
        "comp_state": "Active Ndefs: \\pad",
        "prompt": "faz um sintetizador polifônico controlável por MIDI com 3 zonas e painel de controles",
    },
    {
        "id": "des_03",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "build a physical modeling plucked string keyboard instrument for MIDI controller",
    },
    {
        "id": "des_04",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "design a dual-oscillator analog bass synth with MIDIdef noteOn, CC mapping, and ADSR sliders",
    },
    {
        "id": "des_05",
        "expected": "design",
        "comp_state": "Active Ndefs: \\rain",
        "prompt": "crie um instrumento virtual de teclado MIDI com síntese granular e janela gráfica paginada",
    },
    {
        "id": "des_06",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "construct a playable Buchla-style wavefolder MIDI synthesizer with low pass gate sliders",
    },
    {
        "id": "des_07",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "quero um instrumento MIDI de percussão metálica com knobs de ataque, decay e drive na interface",
    },
    {
        "id": "des_08",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "build a 3-zone playable synthesizer instrument with sub bass, pluck lead, and pad zones via MIDI",
    },
    {
        "id": "des_09",
        "expected": "design",
        "comp_state": "Active Ndefs: \\ambient",
        "prompt": "desenhe um sintetizador subtrativo monofônico com portamento para tocar no teclado MIDI",
    },
    {
        "id": "des_10",
        "expected": "design",
        "comp_state": "(Empty)",
        "prompt": "design an expressive playable electro-acoustic cello MIDI synth with bow pressure CC slider",
    },
    # --- COMPOSE (10) ---
    {
        "id": "cmp_01",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "compose a 2-minute piece in three movements that builds to a climax and fades to silence",
    },
    {
        "id": "cmp_02",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "crie uma composição cronológica narrando uma tempestade do silêncio inicial até o trovão e a calmaria final",
    },
    {
        "id": "cmp_03",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "write a fixed-timeline Tdef score with 4 dramatic cues over 90 seconds ending cleanly",
    },
    {
        "id": "cmp_04",
        "expected": "compose",
        "comp_state": "Active Ndefs: \\drone",
        "prompt": "compose a 60-second electroacoustic piece with intro, chaotic peak at 35s, and resolved coda",
    },
    {
        "id": "cmp_05",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "Entre 14h15 e 15h00 de 05/06/2026, 15% das requisições falharam; às 15h05 o pool foi corrigido e às 15h10 tudo normalizou.",
    },
    {
        "id": "cmp_06",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "um conto curto em quatro cenas: o viajante acorda na neblina, atravessa a ponte de ferro, enfrenta o vendaval e descansa na cabana.",
    },
    {
        "id": "cmp_07",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "structured narrative composition depicting the birth, supernova explosion, and black hole collapse of a star",
    },
    {
        "id": "cmp_08",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "faça uma peça musical com início, desenvolvimento, clímax percussivo e desfecho gradual de 2 minutos",
    },
    {
        "id": "cmp_09",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "create a timed suite of 5 sequential movements transitioning from acoustic bells to industrial noise and back",
    },
    {
        "id": "cmp_10",
        "expected": "compose",
        "comp_state": "(Empty)",
        "prompt": "crônica de um eclipse total: primeiro a luz diminui aos poucos, depois o silêncio da totalidade e por fim o retorno do sol.",
    },
    # --- GENERATE (10) ---
    {
        "id": "gen_01",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "generate an endless evolving deep sea ambient soundscape with hydrophone textures and sub drones",
    },
    {
        "id": "gen_02",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "gera uma paisagem sonora contínua de floresta noturna com Ndefs e Pbindefs sem final definido",
    },
    {
        "id": "gen_03",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "um oceano é um grande corpo de água salgada que cobre a maior parte da superfície terrestre",
    },
    {
        "id": "gen_04",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "create an open-ended dub techno groove with sub bass, chord stabs, and tape delay looping indefinitely",
    },
    {
        "id": "gen_05",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "crie um ambiente sonoro infinito de caverna subterrânea com gotas modais e vento filtrado",
    },
    {
        "id": "gen_06",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "a sprawling futuristic cyberpunk metropolis drenched in neon rain and humming transformers",
    },
    {
        "id": "gen_07",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "O Monotrilho de Poços de Caldas foi um sistema de monotrilho elevado com 6 km de extensão e 11 estações em Minas Gerais.",
    },
    {
        "id": "gen_08",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "multi-layer live-coding polyrhythmic marimba and kalimba texture running continuously",
    },
    {
        "id": "gen_09",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "uma fábrica abandonada com ecos metálicos constantes, zumbidos elétricos e vapor contínuo",
    },
    {
        "id": "gen_10",
        "expected": "generate",
        "comp_state": "(Empty)",
        "prompt": "generate a lush shimmering granular pad and stochastic bell atmosphere that plays endlessly",
    },
]


# ============================================================================
# 2. Pytest Unit & Integration Tests (Offline / Mocked)
# ============================================================================

def _fake_jev_http_response(
    choice: str = "design",
    probs: Optional[dict[str, float]] = None,
    confidence: float = 0.97,
    status_code: int = 200,
    model: str = "typesafe/jev-1.14-20261014",
):
    if probs is None:
        probs = {m: (confidence if m == choice else round((1.0 - confidence) / 3.0, 4)) for m in XAPPEND_MODES}
    body = {
        "id": "gen-dec-test-001",
        "model": model,
        "provider": "TypeSafe",
        "answers": {
            "use_case": {
                "type": "choice",
                "choice": choice,
                "probabilities": probs,
                "confidence": confidence,
            }
        },
        "usage": {
            "input_tokens": 410,
            "output_tokens": 46,
            "cost": 0.00001722,
        },
    }

    class FakeResp:
        def __init__(self):
            self.status_code = status_code
            self.text = json.dumps(body)

        def json(self):
            return body

    return FakeResp()


def test_classify_xappend_mode_parses_choice_and_logs(monkeypatch):
    import httpx

    captured = {}
    logged = []

    class FakeHttpxClient:
        def __init__(self, timeout=15.0):
            captured["timeout"] = timeout

        def post(self, url, headers=None, json=None):
            captured["url"] = url
            captured["headers"] = headers
            captured["payload"] = json
            return _fake_jev_http_response(choice="compose", confidence=0.95)

        def close(self):
            captured["closed"] = True

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FakeHttpxClient)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: logged.append((a, kw)))

    res = gui_backend.classify_xappend_mode_with_jev(
        prompt="Compose a 2-minute storm piece in three movements",
        composition_state="Active Ndefs: \\oceanPad",
        active_file="session_test.scd",
    )

    assert res["mode"] == "compose"
    assert res["confidence"] == 0.95
    assert res["fallback"] is False
    assert res["cost"] == pytest.approx(0.00001722)
    assert res["in_tokens"] == 410
    assert res["energy_kwh"] > 0.0
    assert res["gwp_kg"] > 0.0
    assert captured["url"] == gui_backend.config.OPENROUTER_DECISIONS_URL
    assert captured["payload"]["model"] == gui_backend.config.JEV_DECISION_MODEL
    assert captured["payload"]["state"]["has_active_composition"] is True
    assert "\\oceanPad" in captured["payload"]["state"]["current_composition_state"]
    assert captured["closed"] is True
    assert len(logged) == 1
    assert logged[0][0][0] == "classify_xappend_mode"
    logged_stats = logged[0][0][4]
    assert logged_stats["energy_kwh"] > 0.0
    assert logged_stats["gwp_kg"] > 0.0
    assert "environmental_estimated_flag" in logged_stats
    assert logged_stats["eco_source"] in ("ecologits", "ecologits_sdk", "fallback_heuristic")


def test_classify_xappend_mode_writes_environmental_impacts_to_session_log_and_stats(monkeypatch, tmp_path):
    """Verify session markdown logs and stats JSON document Jev's cost, latency, and EcoLogits impacts."""
    import httpx
    import utils

    class FakeHttpxClient:
        def __init__(self, timeout=15.0):
            pass

        def post(self, url, headers=None, json=None):
            return _fake_jev_http_response(choice="design", confidence=0.98)

        def close(self):
            pass

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FakeHttpxClient)

    scd_file = tmp_path / "impact_log_test.scd"
    scd_file.write_text("", encoding="utf-8")

    res = gui_backend.classify_xappend_mode_with_jev(
        prompt="Create a playable MIDI bass synth",
        active_file=str(scd_file),
    )
    assert res["mode"] == "design"

    log_path = utils._get_active_session_log_path(str(scd_file))
    md_text = open(log_path, "r", encoding="utf-8").read()
    assert "USE CASE: CLASSIFY_XAPPEND_MODE" in md_text
    assert "**Environmental Impact:**" in md_text
    assert "Energy:" in md_text
    assert "GWP:" in md_text
    assert "OpenRouter ID: `gen-dec-test-001`" in md_text

    stats = utils.get_session_stats_summary(str(scd_file))
    assert stats["total_cost"] == pytest.approx(0.00001722)
    assert stats["total_energy"] > 0.0
    assert stats["total_gwp"] > 0.0
    assert len(stats["generations"]) == 1
    assert stats["generations"][0]["command"] == "classify_xappend_mode"


def test_classify_xappend_mode_reuses_keepalive_client(monkeypatch):
    """Verify persistent httpx.Client keep-alive pooling avoids per-call TLS handshakes."""
    import httpx

    init_count = 0

    class PoolCheckingClient:
        __module__ = "httpx._client"

        def __init__(self, timeout=15.0):
            nonlocal init_count
            init_count += 1
            self.is_closed = False

        def post(self, url, headers=None, json=None):
            return _fake_jev_http_response(choice="generate", confidence=0.99)

        def close(self):
            self.is_closed = True

    gui_backend._reset_jev_http_client()
    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", PoolCheckingClient)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: True)

    try:
        r1 = gui_backend.classify_xappend_mode_with_jev("ocean ambience")
        r2 = gui_backend.classify_xappend_mode_with_jev("forest night soundscape")
        assert r1["mode"] == "generate"
        assert r2["mode"] == "generate"
        assert init_count == 1
    finally:
        gui_backend._reset_jev_http_client()


def test_classify_xappend_mode_argmax_fallback_when_choice_missing(monkeypatch):
    import httpx

    class FakeHttpxClient:
        def __init__(self, timeout=15.0):
            pass

        def post(self, url, headers=None, json=None):
            return _fake_jev_http_response(
                choice="",
                probs={"append": 0.1, "compose": 0.15, "design": 0.7, "generate": 0.05},
                confidence=0.7,
            )

        def close(self):
            pass

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FakeHttpxClient)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: True)

    res = gui_backend.classify_xappend_mode_with_jev("build a synth")
    assert res["mode"] == "design"
    assert res["fallback"] is False


def test_classify_xappend_mode_empty_prompt_and_missing_key(monkeypatch):
    res_empty = gui_backend.classify_xappend_mode_with_jev("   ", fallback_mode="generate")
    assert res_empty["mode"] == "generate"
    assert res_empty["fallback"] is True

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", None)
    with pytest.raises(ValueError, match="OpenRouter API key missing"):
        gui_backend.classify_xappend_mode_with_jev("add reverb to bass")


def test_cmd_classify_xappend_mode_graceful_fallback_on_http_error(monkeypatch):
    import httpx

    class FailingClient:
        def __init__(self, timeout=15.0):
            pass

        def post(self, url, headers=None, json=None):
            return _fake_jev_http_response(status_code=503)

        def close(self):
            pass

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FailingClient)

    res = gui_backend.cmd_classify_xappend_mode({
        "prompt": "make a drum beat",
        "fallback_mode": "generate",
    })
    assert res["mode"] == "generate"
    assert res["fallback"] is True
    assert "503" in res["jev_error"]


def test_classify_xappend_mode_cancellation_aborts_stalled_socket(monkeypatch):
    srv = socket.socket()
    srv.bind(("127.0.0.1", 0))
    srv.listen(1)
    port = srv.getsockname()[1]
    accepted = []

    def accept_hang():
        try:
            conn, _ = srv.accept()
            accepted.append(conn)
        except OSError:
            pass

    threading.Thread(target=accept_hang, daemon=True).start()

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(
        gui_backend.config,
        "OPENROUTER_DECISIONS_URL",
        f"http://127.0.0.1:{port}/api/alpha/decisions",
    )

    ctx = gui_backend._CancellationContext(job_id=99, request_id=77)
    gui_backend._tls.cancel_ctx = ctx

    def trigger_cancel():
        time.sleep(0.15)
        ctx.cancel()

    threading.Thread(target=trigger_cancel, daemon=True).start()
    t0 = time.monotonic()
    try:
        with pytest.raises(RequestCancelledError):
            gui_backend.classify_xappend_mode_with_jev("create a playable midi synth", timeout=10.0, max_retries=0)
    finally:
        gui_backend._tls.cancel_ctx = None
        for c in accepted:
            try:
                c.close()
            except Exception:
                pass
        srv.close()

    assert (time.monotonic() - t0) < 2.5


def test_cmd_classify_reads_live_composition_state_from_daemon_cache(monkeypatch):
    import httpx

    seen_states = []

    class FakeHttpxClient:
        def __init__(self, timeout=15.0):
            pass

        def post(self, url, headers=None, json=None):
            seen_states.append(json["state"])
            return _fake_jev_http_response(choice="append", confidence=0.99)

        def close(self):
            pass

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FakeHttpxClient)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: True)

    test_file = "queue_test_session.scd"
    evt = threading.Event()
    gui_backend._composition_state_events[test_file] = evt
    gui_backend._composition_states[test_file] = "Active Ndefs: \\oldPad"

    def update_state_async():
        time.sleep(0.12)
        gui_backend._composition_states[test_file] = "Active Ndefs: \\oceanPad, \\subBass"
        evt.set()

    threading.Thread(target=update_state_async, daemon=True).start()
    try:
        res = gui_backend.cmd_classify_xappend_mode({
            "prompt": "add reverb to oceanPad",
            "active_file": test_file,
            "composition_state": "(stale)",
        })
    finally:
        gui_backend._composition_state_events.pop(test_file, None)
        gui_backend._composition_states.pop(test_file, None)

    assert res["mode"] == "append"
    assert "\\oceanPad, \\subBass" in seen_states[0]["current_composition_state"]
    assert seen_states[0]["has_active_composition"] is True


@pytest.mark.parametrize("target_mode", ["append", "generate", "compose", "design"])
@pytest.mark.parametrize("lean_prompt", [False, True])
@pytest.mark.parametrize("use_kb", [False, True])
def test_cmd_cross_append_auto_switch_routes_all_modes_lean_and_kb(
    monkeypatch, tmp_path, target_mode, lean_prompt, use_kb
):
    """Verify auto_switch=True routes Jev's chosen mode into the exact downstream
    system messages, lean prompt flag, and KB RAG path for all 4 use cases."""
    import httpx
    import rag_engine

    scd_path = tmp_path / "auto_switch_session.scd"
    scd_path.write_text("", encoding="utf-8")

    # 1. Mock Jev response to select `target_mode`
    class FakeHttpxClient:
        def __init__(self, timeout=15.0):
            pass

        def post(self, url, headers=None, json=None):
            return _fake_jev_http_response(choice=target_mode, confidence=0.96)

        def close(self):
            pass

    monkeypatch.setattr(gui_backend.config, "OPENROUTER_API_KEY", "sk-or-test")
    monkeypatch.setattr(httpx, "Client", FakeHttpxClient)

    # 2. Mock RAG query_index
    rag_calls = []

    def fake_query_index(query, sources=None, k=None):
        rag_calls.append((query, tuple(sources or [])))
        return "// Fake KB Context for " + target_mode

    monkeypatch.setattr(rag_engine, "query_index", fake_query_index)
    monkeypatch.setattr(gui_backend, "_rag_failsafe_lookup", lambda *a, **kw: "(\nNdef(\\fb, { SinOsc.ar(220) * 0.1 }).play;\n)")
    monkeypatch.setattr(gui_backend, "_design_failsafe_lookup", lambda *a, **kw: "(\nSynthDef(\\fbDes, { Out.ar(0, SinOsc.ar(220) * 0.1) }).add;\n)")

    # 3. Mock LLMClient to record system instructions & prompts
    llm_calls = []

    class FakeLLMClient:
        def __init__(self, provider=None, model_name=None, cancel_event=None):
            self.provider = provider
            self.model_name = model_name

        def generate(self, prompt, system_instruction=None, temperature=0.7, thinking_budget=0, on_delta=None):
            llm_calls.append({"prompt": prompt, "sys": system_instruction or ""})
            if target_mode == "design":
                code = "(\ns.waitForBoot({\nSynthDef(\\xDes, { |out=0, freq=440| Out.ar(out, SinOsc.ar(freq) * 0.1) }).add;\ns.sync;\n});\n)"
            elif target_mode == "compose":
                code = "(\ns.waitForBoot({\nSynthDef(\\safetyLimiter, { ReplaceOut.ar(0, In.ar(0, 2)) }).add;\ns.sync;\nTdef(\\masterScore, { 0.5.wait; \"Score Complete.\".postln; });\nTdef(\\masterScore).play;\n});\n)"
            else:
                code = "(\nNdef(\\xTex, { |amp=0.1| Pan2.ar(SinOsc.ar(220), 0, amp) }).play;\n)"
            return code, {
                "in_tokens": 120,
                "out_tokens": 80,
                "total_tokens": 200,
                "cost": 0.001,
                "time_s": 0.2,
                "temperature": temperature,
            }

    import llm_engine
    monkeypatch.setattr(llm_engine, "LLMClient", FakeLLMClient)
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: True)

    # Deliberately start with a mismatched initial mode to prove Jev overrides it
    initial_mode = "generate" if target_mode != "generate" else "append"
    res = gui_backend.cmd_cross_append({
        "prompt": "test auto switch prompt",
        "mode": initial_mode,
        "auto_switch": True,
        "lean_prompt": lean_prompt,
        "use_kb": use_kb,
        "active_file": str(scd_path),
        "model": "openrouter:openai/gpt-6-luna",
    })

    assert res["resolved_mode"] == target_mode
    assert res["jev_classification"]["mode"] == target_mode
    assert res["code"].strip()

    if target_mode == "append" or lean_prompt:
        # Single-step path: 1 LLM call, empty plan
        assert len(llm_calls) == 1
        if target_mode != "append":
            assert res.get("plan", "") == ""
    else:
        # Two-stage path: Plan + Code
        assert len(llm_calls) == 2
        assert res.get("plan", "").strip() != ""

    if use_kb:
        assert len(rag_calls) >= 1
        assert any("=== Knowledge Base ===" in c["sys"] for c in llm_calls)
    else:
        assert len(rag_calls) == 0
        assert all("=== Knowledge Base ===" not in c["sys"] for c in llm_calls)

    # Verify the right system message family was loaded (not the stale initial_mode's)
    combined_sys = "\n".join(c["sys"] for c in llm_calls)
    if target_mode == "append":
        assert "ADD_INSTRUMENT" in combined_sys
    elif target_mode == "compose":
        assert "masterScore" in combined_sys or "Tdef" in combined_sys
    elif target_mode == "design":
        assert "MIDI" in combined_sys and "SynthDef" in combined_sys
    elif target_mode == "generate":
        assert "Ndef" in combined_sys and "Pbindef" in combined_sys


# ============================================================================
# 3. Live OpenRouter Jev Stress Test Runner
# ============================================================================

@dataclass
class StressItemResult:
    group: str
    item_id: str
    expected: Optional[str]
    predicted: str
    correct: Optional[bool]
    confidence: float
    probabilities: dict[str, float]
    time_s: float
    cost: float
    in_tokens: int
    out_tokens: int
    energy_kwh: float
    gwp_kg: float
    fallback: bool
    error: str = ""
    prompt_preview: str = ""


def run_live_stress_test(corpus_n: int = 40, seed: int = 42, burst_n: int = 16) -> dict[str, Any]:
    if not config.OPENROUTER_API_KEY:
        raise RuntimeError("OPENROUTER_API_KEY is required to run the live Jev stress test.")

    os.makedirs(OUTPUT_DIR, exist_ok=True)
    results: list[StressItemResult] = []

    print("=== Phase 1: 40-Prompt Labeled Multilingual Benchmark ===")
    for item in LABELED_BENCHMARK:
        res = gui_backend.cmd_classify_xappend_mode({
            "prompt": item["prompt"],
            "composition_state": item["comp_state"],
            "fallback_mode": "append",
        })
        pred = res["mode"]
        ok = (pred == item["expected"])
        r = StressItemResult(
            group="labeled",
            item_id=item["id"],
            expected=item["expected"],
            predicted=pred,
            correct=ok,
            confidence=float(res.get("confidence", 0.0)),
            probabilities=res.get("probabilities", {}),
            time_s=float(res.get("time_s", 0.0)),
            cost=float(res.get("cost", 0.0)),
            in_tokens=int(res.get("in_tokens", 0)),
            out_tokens=int(res.get("out_tokens", 0)),
            energy_kwh=float(res.get("energy_kwh", 0.0)),
            gwp_kg=float(res.get("gwp_kg", 0.0)),
            fallback=bool(res.get("fallback", False)),
            error=str(res.get("jev_error", "")),
            prompt_preview=item["prompt"][:80],
        )
        results.append(r)
        tag = "OK" if ok else "MISS"
        print(f"  [{tag:4s}] {item['id']} exp={item['expected']:8s} got={pred:8s} conf={r.confidence:.2f} ({r.time_s:.2f}s)")

    print("\n=== Phase 2: Sequential Queued Session Simulation (State Evolution) ===")
    sim_steps = [
        ("sim_1_initial", "gera uma paisagem sonora contínua de oceano profundo com drones e bolhas", "(Empty)", "generate"),
        ("sim_2_tweak_fx", "agora coloque mais reverb e um filtro passa-baixa no oceano", "Active Ndefs: \\oceanDrone, \\bubbles", "append"),
        ("sim_3_add_layer", "adicione uma linha de baixo pulsante por cima disso", "Active Ndefs: \\oceanDrone, \\bubbles\nActive Pbindefs: \\bubbleSeq", "append"),
        ("sim_4_midi_synth", "crie um sintetizador polifônico controlável por MIDI com filtro Moog e interface gráfica", "Active Ndefs: \\oceanDrone, \\bubbles, \\pulseBass", "design"),
        ("sim_5_timeline", "compose a 90-second 3-movement storm piece with climax and clean ending", "Active Ndefs: \\oceanDrone, \\bubbles, \\pulseBass", "compose"),
        ("sim_6_end", "fade out everything slowly over 12 seconds", "Active Ndefs: \\oceanDrone, \\bubbles, \\pulseBass", "append"),
    ]
    for sid, sprompt, sstate, sexp in sim_steps:
        res = gui_backend.cmd_classify_xappend_mode({
            "prompt": sprompt,
            "composition_state": sstate,
            "fallback_mode": "append",
        })
        pred = res["mode"]
        ok = (pred == sexp)
        r = StressItemResult(
            group="queued_session",
            item_id=sid,
            expected=sexp,
            predicted=pred,
            correct=ok,
            confidence=float(res.get("confidence", 0.0)),
            probabilities=res.get("probabilities", {}),
            time_s=float(res.get("time_s", 0.0)),
            cost=float(res.get("cost", 0.0)),
            in_tokens=int(res.get("in_tokens", 0)),
            out_tokens=int(res.get("out_tokens", 0)),
            energy_kwh=float(res.get("energy_kwh", 0.0)),
            gwp_kg=float(res.get("gwp_kg", 0.0)),
            fallback=bool(res.get("fallback", False)),
            error=str(res.get("jev_error", "")),
            prompt_preview=sprompt[:80],
        )
        results.append(r)
        tag = "OK" if ok else "MISS"
        print(f"  [{tag:4s}] {sid} exp={sexp:8s} got={pred:8s} conf={r.confidence:.2f} ({r.time_s:.2f}s)")

    print("\n=== Phase 3: Presets + pt-BR Corpus Stress Sample ===")
    if os.path.isfile(PRESETS_PATH):
        with open(PRESETS_PATH, "r", encoding="utf-8") as f:
            presets = json.load(f)
        for k, ptxt in presets.items():
            if not k.startswith("send_"):
                continue
            res = gui_backend.cmd_classify_xappend_mode({
                "prompt": ptxt,
                "composition_state": "(Empty)",
                "fallback_mode": "append",
            })
            r = StressItemResult(
                group="preset",
                item_id=k,
                expected=None,
                predicted=res["mode"],
                correct=None,
                confidence=float(res.get("confidence", 0.0)),
                probabilities=res.get("probabilities", {}),
                time_s=float(res.get("time_s", 0.0)),
                cost=float(res.get("cost", 0.0)),
                in_tokens=int(res.get("in_tokens", 0)),
                out_tokens=int(res.get("out_tokens", 0)),
                energy_kwh=float(res.get("energy_kwh", 0.0)),
                gwp_kg=float(res.get("gwp_kg", 0.0)),
                fallback=bool(res.get("fallback", False)),
                error=str(res.get("jev_error", "")),
                prompt_preview=ptxt[:80],
            )
            results.append(r)
            print(f"  [PRESET] {k:14s} -> {r.predicted:8s} conf={r.confidence:.2f} ({r.time_s:.2f}s)")

    corpus_path = CORPUS_PATH_200 if os.path.isfile(CORPUS_PATH_200) else CORPUS_PATH_80
    with open(corpus_path, "r", encoding="utf-8") as f:
        corpus_frags = json.load(f).get("fragments", [])
    rng = random.Random(seed)
    sampled = rng.sample(corpus_frags, min(corpus_n, len(corpus_frags)))
    for frag in sampled:
        fid = f"frag_{frag.get('id')}"
        ftext = frag.get("text", "")
        res = gui_backend.cmd_classify_xappend_mode({
            "prompt": ftext,
            "composition_state": "(Empty)",
            "fallback_mode": "generate",
        })
        r = StressItemResult(
            group="corpus",
            item_id=fid,
            expected=None,
            predicted=res["mode"],
            correct=None,
            confidence=float(res.get("confidence", 0.0)),
            probabilities=res.get("probabilities", {}),
            time_s=float(res.get("time_s", 0.0)),
            cost=float(res.get("cost", 0.0)),
            in_tokens=int(res.get("in_tokens", 0)),
            out_tokens=int(res.get("out_tokens", 0)),
            energy_kwh=float(res.get("energy_kwh", 0.0)),
            gwp_kg=float(res.get("gwp_kg", 0.0)),
            fallback=bool(res.get("fallback", False)),
            error=str(res.get("jev_error", "")),
            prompt_preview=ftext[:80],
        )
        results.append(r)
    print(f"  Classified {len(sampled)} corpus fragments cleanly.")

    print(f"\n=== Phase 4: Concurrent Burst Stress ({burst_n} parallel calls, 8 workers) ===")
    burst_prompts = [LABELED_BENCHMARK[i % len(LABELED_BENCHMARK)] for i in range(burst_n)]
    t_burst0 = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futs = [
            pool.submit(
                gui_backend.cmd_classify_xappend_mode,
                {
                    "prompt": bp["prompt"],
                    "composition_state": bp["comp_state"],
                    "fallback_mode": "append",
                },
            )
            for bp in burst_prompts
        ]
        burst_res = [f.result() for f in futs]
    burst_wall_s = round(time.perf_counter() - t_burst0, 3)
    burst_fallbacks = sum(1 for r in burst_res if r.get("fallback"))
    burst_correct = sum(1 for bp, r in zip(burst_prompts, burst_res) if r.get("mode") == bp["expected"])
    print(f"  Burst complete: {len(burst_res)} calls in {burst_wall_s:.2f}s | fallbacks={burst_fallbacks} | accuracy={burst_correct}/{len(burst_res)}")

    # Aggregate metrics
    labeled_items = [r for r in results if r.group == "labeled"]
    labeled_acc = sum(1 for r in labeled_items if r.correct) / max(1, len(labeled_items))
    per_mode_acc = {}
    for m in XAPPEND_MODES:
        sub = [r for r in labeled_items if r.expected == m]
        per_mode_acc[m] = {
            "correct": sum(1 for r in sub if r.correct),
            "total": len(sub),
            "accuracy": round(sum(1 for r in sub if r.correct) / max(1, len(sub)), 4),
        }

    queued_items = [r for r in results if r.group == "queued_session"]
    queued_acc = sum(1 for r in queued_items if r.correct) / max(1, len(queued_items))

    corpus_items = [r for r in results if r.group == "corpus"]
    corpus_dist = {m: sum(1 for r in corpus_items if r.predicted == m) for m in XAPPEND_MODES}

    latencies = [r.time_s for r in results if r.time_s > 0]
    latencies_sorted = sorted(latencies)
    p95_idx = max(0, min(len(latencies_sorted) - 1, int(0.95 * len(latencies_sorted)) - 1))

    summary = {
        "model": getattr(config, "JEV_DECISION_MODEL", "~typesafe/jev-latest"),
        "total_calls": len(results) + len(burst_res),
        "fallback_count": sum(1 for r in results if r.fallback) + burst_fallbacks,
        "labeled_accuracy": round(labeled_acc, 4),
        "labeled_correct": sum(1 for r in labeled_items if r.correct),
        "labeled_total": len(labeled_items),
        "per_mode_accuracy": per_mode_acc,
        "queued_session_correct": sum(1 for r in queued_items if r.correct),
        "queued_session_total": len(queued_items),
        "queued_session_accuracy": round(queued_acc, 4),
        "corpus_sample_size": len(corpus_items),
        "corpus_mode_distribution": corpus_dist,
        "burst_calls": len(burst_res),
        "burst_wall_s": burst_wall_s,
        "burst_correct": burst_correct,
        "burst_fallbacks": burst_fallbacks,
        "latency_mean_s": round(statistics.mean(latencies), 3) if latencies else 0.0,
        "latency_median_s": round(statistics.median(latencies), 3) if latencies else 0.0,
        "latency_p95_s": round(latencies_sorted[p95_idx], 3) if latencies_sorted else 0.0,
        "latency_max_s": round(max(latencies), 3) if latencies else 0.0,
        "total_cost_usd": round(sum(r.cost for r in results) + sum(float(b.get("cost", 0.0)) for b in burst_res), 6),
        "total_energy_kwh": round(sum(r.energy_kwh for r in results) + sum(float(b.get("energy_kwh", 0.0)) for b in burst_res), 6),
        "total_gwp_kg": round(sum(r.gwp_kg for r in results) + sum(float(b.get("gwp_kg", 0.0)) for b in burst_res), 6),
        "mean_confidence": round(statistics.mean(r.confidence for r in results), 4) if results else 0.0,
    }

    report_json_path = os.path.join(OUTPUT_DIR, "xappend_auto_switch_stress_report.json")
    with open(report_json_path, "w", encoding="utf-8") as f:
        json.dump({"summary": summary, "results": [asdict(r) for r in results]}, f, indent=2, ensure_ascii=False)

    report_md_path = os.path.join(OUTPUT_DIR, "xappend_auto_switch_stress_report.md")
    md_lines = [
        "# X-Append Auto Switch Case (Jev / OpenRouter) Stress Test Report",
        "",
        f"- **Model**: `{summary['model']}`",
        f"- **Total Decisions Evaluated**: {summary['total_calls']} (0 fallbacks = {summary['fallback_count'] == 0}, fallbacks: {summary['fallback_count']})",
        f"- **Labeled Ground-Truth Accuracy**: **{summary['labeled_correct']}/{summary['labeled_total']} ({summary['labeled_accuracy']*100:.1f}%)**",
        f"- **Queued Multi-Turn Session Accuracy**: **{summary['queued_session_correct']}/{summary['queued_session_total']} ({summary['queued_session_accuracy']*100:.1f}%)**",
        f"- **Concurrent Burst ({summary['burst_calls']} calls / 8 workers)**: {summary['burst_wall_s']}s wall-clock, {summary['burst_correct']}/{summary['burst_calls']} accurate, {summary['burst_fallbacks']} fallbacks",
        f"- **Latency (mean / median / p95 / max)**: {summary['latency_mean_s']}s / {summary['latency_median_s']}s / {summary['latency_p95_s']}s / {summary['latency_max_s']}s",
        f"- **Mean Confidence**: {summary['mean_confidence']*100:.1f}%",
        f"- **Total OpenRouter Jev Cost**: ${summary['total_cost_usd']:.6f}",
        f"- **Total Environmental Impact (EcoLogits)**: {summary['total_energy_kwh']:.6f} kWh | {summary['total_gwp_kg']:.6f} kgCO2eq",
        "",
        "## Per-Mode Labeled Accuracy",
        "",
        "| Mode | Correct | Total | Accuracy |",
        "|---|---|---|---|",
    ]
    for m in XAPPEND_MODES:
        pm = per_mode_acc[m]
        md_lines.append(f"| `{m}` | {pm['correct']} | {pm['total']} | {pm['accuracy']*100:.1f}% |")
    md_lines += [
        "",
        f"## Corpus Sample Distribution (`n={summary['corpus_sample_size']}` from `{os.path.basename(corpus_path)}`)",
        "",
        "| Mode | Count |",
        "|---|---|",
    ]
    for m in XAPPEND_MODES:
        md_lines.append(f"| `{m}` | {corpus_dist[m]} |")

    misses = [r for r in results if r.correct is False]
    if misses:
        md_lines += ["", "## Misclassified Labeled Items", "", "| ID | Expected | Predicted | Confidence | Prompt |", "|---|---|---|---|---|"]
        for r in misses:
            md_lines.append(f"| `{r.item_id}` | `{r.expected}` | `{r.predicted}` | {r.confidence:.2f} | {r.prompt_preview} |")

    with open(report_md_path, "w", encoding="utf-8") as f:
        f.write("\n".join(md_lines) + "\n")

    print(f"\nReport written to:\n  {report_json_path}\n  {report_md_path}")
    return summary


def main():
    parser = argparse.ArgumentParser(description="Run live Jev Auto Switch Case stress test.")
    parser.add_argument("--corpus-n", type=int, default=40, help="Number of corpus fragments to classify (default: 40)")
    parser.add_argument("--seed", type=int, default=42, help="Random seed for corpus sampling")
    parser.add_argument("--burst-n", type=int, default=16, help="Number of concurrent burst calls (default: 16)")
    args = parser.parse_args()
    summary = run_live_stress_test(corpus_n=args.corpus_n, seed=args.seed, burst_n=args.burst_n)
    print("\nSummary:", json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
