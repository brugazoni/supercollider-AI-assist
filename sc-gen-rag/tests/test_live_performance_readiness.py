"""Regression + stress tests for the 20-minute pt-BR X-Append live performance readiness pass."""
import json
import os
import random
import sys
import threading
import time
import types

import pytest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)

import llm_engine  # noqa: E402
import speech_denoiser  # noqa: E402


# ---------- strip_code_fences: preamble / postamble / refusal handling ----------

def test_strip_fences_discards_portuguese_preamble():
    raw = "Aqui está a tradução sonora do trecho:\n```supercollider\n(\nNdef(\\mar, { SinOsc.ar(200) }).play;\n)\n```\nEspero que goste!"
    out = llm_engine.strip_code_fences(raw)
    assert out.startswith("(") and "Aqui" not in out and "Espero" not in out


@pytest.mark.parametrize("tag", ["", "supercollider", "sclang", "sc", "scd", "plaintext"])
def test_strip_fences_any_tag(tag):
    out = llm_engine.strip_code_fences(f"```{tag}\n(1+1)\n```")
    assert out == "(1+1)"


def test_strip_fences_unterminated():
    out = llm_engine.strip_code_fences("texto\n```supercollider\n(\nNdef(\\a).play;\n")
    assert out.startswith("(") and "texto" not in out


def test_strip_fences_multiple_blocks_joined():
    out = llm_engine.strip_code_fences("```sc\n(a)\n```\ntexto\n```sc\n(b)\n```")
    assert "(a)" in out and "(b)" in out and "texto" not in out


def test_strip_fences_plain_code_untouched():
    assert llm_engine.strip_code_fences("(\nNdef(\\a).play;\n)") == "(\nNdef(\\a).play;\n)"


# ---------- ZDR must survive the HTTP 400 retry chain ----------

def test_zdr_provider_preserved_in_last_resort_retry():
    calls = []

    class Err(Exception):
        status_code = 400

    class Comp:
        def create(self, **kw):
            calls.append(kw)
            if len(calls) < 4:
                raise Err("bad")
            return "OK"

    client = llm_engine.LLMClient.__new__(llm_engine.LLMClient)
    client.openai_client = types.SimpleNamespace(chat=types.SimpleNamespace(completions=Comp()))
    prov = {"data_collection": "deny", "zdr": True, "allow_fallbacks": False}
    kwargs = {"model": "m", "messages": [], "temperature": 0.7,
              "extra_body": {"reasoning": {"effort": "low"}, "provider": prov, "trace": {"a": 1}},
              "stream_options": {"include_usage": True}}
    assert client._create_openai_completion(kwargs) == "OK"
    assert calls[-1]["extra_body"] == {"provider": prov}
    assert "stream_options" not in calls[-1] and "temperature" not in calls[-1]


# ---------- STT text sanitation / prompt ----------

def _gb():
    import importlib
    return importlib.import_module("gui_backend")


def test_sanitize_collapses_phrase_loops():
    gb = _gb()
    looped = "e o Google Engine " + "é a gente que " * 30
    out = gb._sanitize_stt_text(looped)
    assert len(out) < len(looped) / 3


def test_sanitize_preserves_normal_portuguese():
    gb = _gb()
    for s in ["Ó rodas, ó engrenagens, ó barulho do mundo.",
              "Estrelas brilham mais, mais e mais no silêncio da noite.",
              "Obrigado. Obrigado por tudo."]:
        assert gb._sanitize_stt_text(s) == s


def test_initial_prompt_is_portuguese_for_pt():
    gb = _gb()
    p = gb._stt_initial_prompt("pt")
    assert "português" in p.lower() and "Ndef" not in p
    assert "Ndef" in gb._stt_initial_prompt("en")


# ---------- DenoisedMicFeeder: mute-hang and max-utterance watchdog ----------

class _FakeRecorder:
    def __init__(self):
        self.is_recording = True
        self.fed = []
        self.stopped = 0

    def feed_audio(self, data, original_sample_rate=16000):
        self.fed.append(len(data))

    def stop(self):
        self.stopped += 1
        self.is_recording = False


def _run_feeder(rec, muted, voice_rec=False, seconds=0.4, max_utt=None, chunks=None):
    """Drive DenoisedMicFeeder._run with a fake pyaudio stream."""
    n_chunks = chunks or 20
    state = {"i": 0}

    class Stream:
        def read(self, frames, exception_on_overflow=False):
            state["i"] += 1
            if state["i"] > n_chunks:
                f._stop_event.set()
            time.sleep(0.002)
            return b"\x01\x00" * frames

        def stop_stream(self): pass
        def close(self): pass

    class PA:
        def terminate(self): pass

    fake_pyaudio = types.SimpleNamespace(PyAudio=lambda: PA(), paInputOverflowed=-9981)
    sys.modules["pyaudio"] = fake_pyaudio

    class DN:
        def process_pcm16(self, raw): return raw
        def process_float32(self, x): return x
        def reset(self): pass

    f = speech_denoiser.DenoisedMicFeeder(rec, DN(), is_muted_fn=lambda: muted, is_voice_rec_fn=lambda: voice_rec)
    f._open_stream = lambda pa: (Stream(), 512)
    f._device_sample_rate = 16000
    if max_utt is not None:
        f.MAX_UTTERANCE_SEC = max_utt
    f._run()
    return f


def test_muted_mid_utterance_still_feeds_silence_so_final_fires():
    rec = _FakeRecorder()
    rec.is_recording = True
    _run_feeder(rec, muted=True)
    assert rec.fed, "feeder must feed digital silence while muted with an open utterance"


def test_muted_idle_does_not_feed():
    rec = _FakeRecorder()
    rec.is_recording = False
    _run_feeder(rec, muted=True)
    assert not rec.fed


def test_max_utterance_watchdog_forces_finalize():
    rec = _FakeRecorder()
    rec.is_recording = True
    _run_feeder(rec, muted=False, max_utt=0.01, chunks=40)
    assert rec.stopped >= 1


# ---------- Presets ----------

def test_live_presets_are_calibrated_and_consistent():
    d = json.load(open(os.path.join(ROOT, "openrouter_slots.json"), encoding="utf-8"))
    by = {p["name"]: p for p in d["x_append_presets"]}
    for name in ("Audacious", "Audacious (Lean)"):
        m = by[name]["modes"]
        assert m["compose"]["better_model"] == "openai/gpt-6.1-sol"
        assert m["generate"]["better_model"] == "anthropic/claude-sonnet-5.5"
        assert all("gemini-4-carbon" not in v[k] for v in m.values() for k in ("better_model", "fast_model"))
    assert by["Audacious (Lean)"]["lean_prompt"] is True
    assert d["active_x_preset"] in by
    assert d["x_append_modes"] == by[d["active_x_preset"]]["modes"]


# ---------- 20-minute queue stress (model of C++ FIFO under dictation load) ----------

def test_queue_lag_simulation_demonstrates_need_for_lean_and_bounded_service():
    """200 utterances over 20 minutes; lean service ~22s must keep final lag bounded when coalescing."""
    random.seed(7)
    arrivals = sorted(random.uniform(0, 1200) for _ in range(150))
    # FIFO, no coalescing
    t = 0.0
    lags = []
    for a in arrivals:
        t = max(t, a) + 22.0
        lags.append(t - a)
    fifo_max = max(lags)
    # coalescing: each service consumes everything that has arrived
    t, i, clags = 0.0, 0, []
    while i < len(arrivals):
        t = max(t, arrivals[i])
        batch = [a for a in arrivals[i:] if a <= t]
        t += 22.0
        clags.extend(t - a for a in batch)
        i += len(batch)
    assert fifo_max > 600          # documents the unbounded-lag hazard
    assert max(clags) < 120        # coalescing keeps lag bounded


# ---------- Code Validator: Balance2 nested parens, inline teardown block comments, escaped quotes ----------

def test_balance2_nested_parens_and_line_comment_preserved():
    import code_validator
    src = "// Balance2.ar(sig[0], sig[1], 0)\n(\nvar sig = SinOsc.ar(200)!2;\nBalance2.ar(sig[0], sig[1], LFNoise1.kr(0.2), 0.3);\n)"
    fixed, _ = code_validator._fix_balance2_on_mono_ugen(src)
    assert code_validator._check_balanced_brackets(fixed), f"Unbalanced brackets:\n{fixed}"
    assert "LFNoise1.kr(0.2), 0.3)" in fixed
    assert fixed.splitlines()[0] == "// Balance2.ar(sig[0], sig[1], 0)"


def test_inline_teardown_scoping_does_not_comment_out_closing_braces():
    import code_validator
    src = "(\nTdef(\\score, { 5.wait; Pbindef.removeAll; Ndef.clear(10); }).play;\n)"
    fixed, _ = code_validator._scope_global_teardowns_for_xappend(src)
    assert code_validator._check_balanced_brackets(fixed), f"Unbalanced brackets:\n{fixed}"
    assert "}).play;" in fixed


def test_check_balanced_brackets_handles_escaped_quotes():
    import code_validator
    src = '(\nvar s = "ele disse \\"ola (mundo\\"";\nNdef(\\a, { SinOsc.ar(220) }).play;\n)'
    assert code_validator._check_balanced_brackets(src) is True


# ---------- Failsafe: audible, non-teardown, additive collision-safe ----------

def test_finalize_failsafe_rejects_teardowns_and_split_design_and_suffixes_compose():
    gb = _gb()
    # Rejects teardown-only block
    assert gb._finalize_failsafe_code("(\nNdef(\\a).clear(2);\nPbindef(\\b).stop;\n)", "append") == ""
    # Rejects design block referencing ~cc without defining ~cc
    assert gb._finalize_failsafe_code("(\nSynthDef(\\d, { Out.ar(0, SinOsc.ar(~cc[\\freq])) }).add;\n)", "design") == ""
    # Suffixes colliding compose names uniquely across repeated triggers
    compose_src = "(\n~synthBus = Bus.audio(s, 2);\nNdef(\\masterMix, { In.ar(~synthBus, 2) }).play;\nTdef(\\masterScore, { 1.wait }).play;\n)"
    c1 = gb._finalize_failsafe_code(compose_src, "compose")
    c2 = gb._finalize_failsafe_code(compose_src, "compose")
    assert c1 and c2 and c1 != c2
    assert "\\masterMix_fb" in c1 and "\\masterScore_fb" in c1 and "~synthBus_fb" in c1


# ---------- RAG pt-BR acoustic expansion & curated KB reservation ----------

def test_ptbr_acoustic_query_expansion_and_curated_retrieval():
    import rag_engine
    expanded = rag_engine._expand_ptbr_acoustic_query("vento uivando, chuva fina e sino metálico grave")
    assert "wind" in expanded and "rain" in expanded and "bell" in expanded and "bass" in expanded
    ctx = rag_engine.query_index("vento uivando, chuva fina, ruído branco e rosa filtrado")
    assert "Retrieval Error" not in ctx
    # At least one curated (non-failsafe) synthesis doc must appear in top-K results
    assert any(
        "RETRIEVED" in line and "failsafe-" not in line
        for line in ctx.splitlines()
    ), f"Expected curated synthesis docs in top-K, got:\n{ctx[:600]}"


# ---------- ScPerfMixer & ScStepSeq safety invariants ----------

def test_sc_perf_mixer_and_step_seq_safety_invariants():
    repo_root = os.path.dirname(ROOT)
    mixer_sc = open(os.path.join(repo_root, "SCClassLibrary", "scide_scqt", "ScPerfMixer.sc"), encoding="utf-8").read()
    seq_sc = open(os.path.join(repo_root, "SCClassLibrary", "scide_scqt", "ScStepSeq.sc"), encoding="utf-8").read()
    assert "scPerfMixerMasterSafety" in mixer_sc
    assert "Limiter.ar(Sanitize.ar(LeakDC.ar(" in mixer_sc
    assert "Sanitize.ar(LeakDC.ar(In.ar(bus" in mixer_sc
    assert "masterGroup.moveToTail(RootNode(server))" in mixer_sc
    assert "prevActive and: { prevLabel != designLabel }" in seq_sc


# ---------- Continuous-silence & hardware mic-switch STT resilience ----------

def test_denoiser_deep_silence_fast_path_and_instant_wakeup():
    import numpy as np
    import speech_denoiser as sd

    denoiser = sd.LiveSpeechDenoiser(mode="concert")
    silence = np.zeros(512, dtype=np.float32)

    # Feed 40 consecutive silent chunks (~1.28s): after 20-chunk holdoff, deep-silence fast-path activates
    for _ in range(40):
        out = denoiser.process_float32(silence)
        assert out.shape == (512,)
        assert np.all(np.isfinite(out))

    stats_idle = denoiser.get_stats()
    assert stats_idle["in_deep_silence"] is True
    assert stats_idle["deep_silence_skipped_chunks"] >= 20
    frames_while_idle = stats_idle["frames_processed"]

    # Feed another 100 chunks of silence (~3.2s): ZERO additional ONNX frames should be run
    for _ in range(100):
        out = denoiser.process_float32(silence)
        assert float(np.max(np.abs(out))) == 0.0
    assert denoiser.get_stats()["frames_processed"] == frames_while_idle

    # Hardware mic switch opens and speech arrives: must wake up immediately on the first chunk
    t = np.arange(512, dtype=np.float32) / float(sd.SAMPLE_RATE)
    speech_like = (0.25 * np.sin(2.0 * np.pi * 300.0 * t)).astype(np.float32)
    out_wake = denoiser.process_float32(speech_like)
    stats_wake = denoiser.get_stats()
    assert stats_wake["in_deep_silence"] is False
    assert stats_wake["frames_processed"] > frames_while_idle
    assert out_wake.shape == (512,)
    assert np.all(np.isfinite(out_wake))


def test_feeder_switch_click_vs_real_speech_duration_tracking():
    import speech_denoiser as sd

    class _DummyRecorder:
        is_recording = False

    denoiser = sd.LiveSpeechDenoiser(mode="concert")
    feeder = sd.DenoisedMicFeeder(recorder=_DummyRecorder(), denoiser=denoiser)

    # Untracked utterance returns None (never drops)
    assert feeder.consume_last_utterance_active_ms() is None

    # Simulate a 32ms hardware switch click (< 90ms threshold)
    with feeder._active_ms_lock:
        feeder._utterance_seen_any_chunks = True
        feeder._last_utterance_active_ms = 32.0
    active_ms = feeder.consume_last_utterance_active_ms()
    assert active_ms is not None and active_ms < feeder.MIN_VOICED_UTTERANCE_MS

    # Simulate a short real spoken word (~220ms >= 90ms threshold)
    with feeder._active_ms_lock:
        feeder._utterance_seen_any_chunks = True
        feeder._last_utterance_active_ms = 220.0
    active_ms = feeder.consume_last_utterance_active_ms()
    assert active_ms is not None and active_ms >= feeder.MIN_VOICED_UTTERANCE_MS
