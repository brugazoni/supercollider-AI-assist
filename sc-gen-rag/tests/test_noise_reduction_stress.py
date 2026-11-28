"""Comprehensive acoustic, latency, VAD, concurrency, and integration stress tests
for the Google-Meet-style live speech noise reduction pipeline (`speech_denoiser.py`).
"""

import json
import math
import os
import sys
import threading
import time

import numpy as np
import pytest
from scipy.signal import butter, sosfilt

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
REPO_ROOT = os.path.abspath(os.path.join(SC_GEN_RAG_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import gui_backend
import speech_denoiser as sd

SR = 16000


def _rms_db(x: np.ndarray) -> float:
    rms = float(np.sqrt(np.mean(x.astype(np.float64) ** 2) + 1e-12))
    return 20.0 * math.log10(max(rms, 1e-6))


def _make_concert_noise(duration_sec: float, seed: int = 42) -> np.ndarray:
    """Synthesize realistic live performance loudspeaker + audience noise:
    - PA sub-bass rumble (45 Hz + 62 Hz)
    - SuperCollider-style FM/detuned harmonic drone (110..1320 Hz)
    - Audience babble / crowd pink-ish noise (250..3800 Hz modulated)
    - Percussive transients / claps
    """
    rng = np.random.default_rng(seed)
    n = int(duration_sec * SR)
    t = np.arange(n, dtype=np.float32) / float(SR)

    # 1. PA sub-bass / stage rumble
    sub = 0.22 * np.sin(2 * np.pi * 45.0 * t) + 0.16 * np.sin(2 * np.pi * 62.0 * t)

    # 2. SuperCollider-like detuned FM/harmonic synth drone
    lfo = 1.0 + 0.35 * np.sin(2 * np.pi * 0.4 * t)
    fm = 0.14 * np.sin(2 * np.pi * 110.0 * t + 2.5 * np.sin(2 * np.pi * 220.0 * t)) * lfo
    drone = (
        0.10 * np.sin(2 * np.pi * 220.0 * t)
        + 0.08 * np.sin(2 * np.pi * 331.5 * t)
        + 0.06 * np.sin(2 * np.pi * 663.0 * t)
        + 0.04 * np.sin(2 * np.pi * 1320.0 * t)
    )

    # 3. Audience chatter / crowd noise (band-limited modulated noise)
    white = rng.standard_normal(n).astype(np.float32)
    sos_crowd = butter(4, [250.0 / (SR / 2), 3800.0 / (SR / 2)], btype="bandpass", output="sos")
    crowd = sosfilt(sos_crowd, white).astype(np.float32)
    crowd_env = 0.6 + 0.4 * np.sin(2 * np.pi * 1.7 * t + 0.3) * np.sin(2 * np.pi * 0.6 * t)
    crowd = 0.12 * crowd * crowd_env

    # 4. Periodic audience claps / percussive synth stabs
    claps = np.zeros(n, dtype=np.float32)
    for pos_sec in np.arange(0.6, duration_sec - 0.2, 0.95):
        idx = int(pos_sec * SR)
        burst_len = min(int(0.08 * SR), n - idx)
        if burst_len > 0:
            env = np.exp(-np.linspace(0, 7.0, burst_len, dtype=np.float32))
            claps[idx : idx + burst_len] += 0.22 * rng.standard_normal(burst_len).astype(np.float32) * env

    mix = sub + fm + drone + crowd + claps
    peak = float(np.max(np.abs(mix))) + 1e-6
    return (0.45 * mix / peak).astype(np.float32)


def _make_speech_like_signal(duration_sec: float) -> tuple[np.ndarray, np.ndarray]:
    """Synthesize speech-like harmonic formant bursts (vowel syllables with pauses).
    Returns (signal, speech_mask_bool).
    """
    n = int(duration_sec * SR)
    t = np.arange(n, dtype=np.float32) / float(SR)

    # Pitch contour around 135-175 Hz (natural male/female mid pitch)
    f0 = 145.0 + 25.0 * np.sin(2 * np.pi * 1.1 * t)
    phase = 2.0 * np.pi * np.cumsum(f0) / float(SR)

    # Glottal pulse train (rich harmonics)
    glottal = np.zeros(n, dtype=np.float32)
    for k in range(1, 22):
        glottal += (1.0 / (k ** 0.85)) * np.sin(k * phase)

    # Shape through 3 vocal tract formants (F1~600Hz, F2~1450Hz, F3~2550Hz)
    sos_f1 = butter(2, [450.0 / (SR / 2), 780.0 / (SR / 2)], btype="bandpass", output="sos")
    sos_f2 = butter(2, [1200.0 / (SR / 2), 1750.0 / (SR / 2)], btype="bandpass", output="sos")
    sos_f3 = butter(2, [2300.0 / (SR / 2), 2900.0 / (SR / 2)], btype="bandpass", output="sos")
    voiced = (
        1.0 * sosfilt(sos_f1, glottal)
        + 0.7 * sosfilt(sos_f2, glottal)
        + 0.35 * sosfilt(sos_f3, glottal)
    ).astype(np.float32)

    # Syllable envelope: alternating 0.45s speech bursts and 0.35s silence gaps
    env = np.zeros(n, dtype=np.float32)
    mask = np.zeros(n, dtype=bool)
    pos = int(0.5 * SR)
    while pos + int(0.45 * SR) < n:
        L = int(0.45 * SR)
        win = np.hanning(L).astype(np.float32) ** 0.5
        env[pos : pos + L] = win
        mask[pos + int(0.05 * SR) : pos + L - int(0.05 * SR)] = True
        pos += int(0.85 * SR)

    speech = voiced * env
    peak = float(np.max(np.abs(speech))) + 1e-6
    return (0.55 * speech / peak).astype(np.float32), mask


def _stream_through(denoiser: sd.LiveSpeechDenoiser, audio: np.ndarray, chunk_size: int = 512) -> np.ndarray:
    out_chunks = []
    for i in range(0, len(audio), chunk_size):
        out_chunks.append(denoiser.process_float32(audio[i : i + chunk_size]))
    return np.concatenate(out_chunks) if out_chunks else np.zeros(0, dtype=np.float32)


def test_gtcrn_model_present_and_loads_on_cpu():
    """Bundled GTCRN ONNX model must exist and initialize on CPUExecutionProvider."""
    assert os.path.isfile(sd.DEFAULT_GTCRN_MODEL_PATH), "gtcrn_simple.onnx must be present in sc-gen-rag/models/"
    d = sd.LiveSpeechDenoiser(mode="concert")
    assert d.backend == "gtcrn_onnx"
    assert d.mode == "concert"


def test_concert_noise_attenuation_and_snr_improvement():
    """Verify strong attenuation of loudspeaker + audience noise and net SNR gain on speech."""
    noise = _make_concert_noise(4.0, seed=101)
    speech, speech_mask = _make_speech_like_signal(4.0)
    noise_only_mask = ~speech_mask
    # Exclude initial 0.4s transient warmup
    eval_slice = slice(int(0.4 * SR), None)

    # 1. Pure concert noise (loudspeaker drone + PA sub-bass + audience chatter + claps)
    d_noise = sd.LiveSpeechDenoiser(mode="concert")
    cleaned_noise = _stream_through(d_noise, noise, chunk_size=512)
    in_db = _rms_db(noise[eval_slice])
    out_db = _rms_db(cleaned_noise[eval_slice])
    attenuation_db = in_db - out_db
    print(f"\n[ACOUSTIC] Pure concert noise: in={in_db:.1f} dBFS, out={out_db:.1f} dBFS, attenuation={attenuation_db:.1f} dB")
    assert attenuation_db >= 16.0, f"Expected >= 16 dB concert noise attenuation, got {attenuation_db:.1f} dB"

    # 2. Sub-bass PA rumble alone (45 Hz + 62 Hz)
    t = np.arange(int(2.0 * SR), dtype=np.float32) / float(SR)
    rumble = (0.35 * np.sin(2 * np.pi * 45.0 * t) + 0.25 * np.sin(2 * np.pi * 62.0 * t)).astype(np.float32)
    d_rumble = sd.LiveSpeechDenoiser(mode="concert")
    cleaned_rumble = _stream_through(d_rumble, rumble, chunk_size=512)
    rumble_atten = _rms_db(rumble[eval_slice]) - _rms_db(cleaned_rumble[eval_slice])
    print(f"[ACOUSTIC] PA sub-bass rumble attenuation: {rumble_atten:.1f} dB")
    assert rumble_atten >= 25.0, f"Expected >= 25 dB sub-bass attenuation, got {rumble_atten:.1f} dB"

    # 3. Speech + loud concert noise (SNR ~ +3 dB during speech)
    noisy_mix = np.clip(speech + 0.55 * noise, -0.99, 0.99).astype(np.float32)
    d_mix = sd.LiveSpeechDenoiser(mode="concert")
    enhanced_mix = _stream_through(d_mix, noisy_mix, chunk_size=512)

    # Measure speech-to-pause contrast (proxy for live SNR improvement)
    m_sp = speech_mask[eval_slice]
    m_ns = noise_only_mask[eval_slice]
    raw_contrast = _rms_db(noisy_mix[eval_slice][m_sp]) - _rms_db(noisy_mix[eval_slice][m_ns])
    enh_contrast = _rms_db(enhanced_mix[eval_slice][m_sp]) - _rms_db(enhanced_mix[eval_slice][m_ns])
    snr_gain = enh_contrast - raw_contrast
    print(
        f"[ACOUSTIC] Speech-vs-noise contrast: raw={raw_contrast:.1f} dB -> enhanced={enh_contrast:.1f} dB "
        f"(gain=+{snr_gain:.1f} dB)"
    )
    assert snr_gain >= 6.0, f"Expected >= +6 dB speech-vs-noise contrast gain, got {snr_gain:.1f} dB"
    # Ensure speech was not wiped out
    assert _rms_db(enhanced_mix[eval_slice][m_sp]) > -32.0, "Speech syllables were over-suppressed"


def test_dual_vad_webrtc_and_silero_false_trigger_suppression():
    """Verify RealtimeSTT's dual-VAD chain (WebRTC + Silero ONNX) stops false-triggering
    on concert loudspeaker drones + PA sub-bass + audience babble + claps after denoising."""
    import torch
    import webrtcvad
    from silero_vad import load_silero_vad

    vad_silero = load_silero_vad(onnx=True)
    vad_webrtc = webrtcvad.Vad(3)
    concert_bg = _make_concert_noise(5.0, seed=77)

    denoiser = sd.LiveSpeechDenoiser(mode="concert")
    cleaned_bg = _stream_through(denoiser, concert_bg, chunk_size=512)

    def _eval_dual_vad(sig: np.ndarray) -> tuple[int, int, int]:
        vad_silero.reset_states()
        webrtc_hits = 0
        silero_hits = 0
        both_hits = 0
        for i in range(int(0.5 * SR), len(sig) - 512, 512):
            ch = sig[i : i + 512]
            pcm = np.clip(np.round(ch * 32768.0), -32768, 32767).astype(np.int16).tobytes()
            w = any(vad_webrtc.is_speech(pcm[j * 320 : (j + 1) * 320], SR) for j in range(3))
            p = float(vad_silero(torch.from_numpy(ch.copy()), SR).item())
            s = p > 0.65
            webrtc_hits += int(w)
            silero_hits += int(s)
            both_hits += int(w and s)
        return webrtc_hits, silero_hits, both_hits

    raw_w, raw_s, raw_both = _eval_dual_vad(concert_bg)
    clean_w, clean_s, clean_both = _eval_dual_vad(cleaned_bg)
    print(
        f"\n[DUAL-VAD] Concert noise (140 chunks): "
        f"raw webrtc={raw_w}, silero={raw_s}, both={raw_both} -> "
        f"denoised webrtc={clean_w}, silero={clean_s}, both={clean_both}"
    )
    # Raw concert noise saturates WebRTC VAD (the exact cause of hung recordings without NR)
    assert raw_w >= 100, f"Expected raw concert noise to flood WebRTC VAD, got {raw_w}"
    # Denoised audio must slash WebRTC false triggers by >= 80% and keep combined triggers == 0
    assert clean_w <= int(raw_w * 0.20), f"Expected >= 80% WebRTC VAD false-trigger reduction, got {raw_w} -> {clean_w}"
    assert clean_both == 0, f"Expected 0 combined WebRTC+Silero false triggers on concert noise, got {clean_both}"


def test_60s_realtime_cpu_latency_and_stability_stress():
    """Stream 60 seconds of continuous 16 kHz audio (1,875 x 32 ms chunks) and verify
    real-time CPU budget (<5 ms mean, <15 ms P99, RTF < 0.16, zero NaN/Inf/drift)."""
    denoiser = sd.LiveSpeechDenoiser(mode="concert")
    noise = _make_concert_noise(10.0, seed=7)
    # Tile 6x to 60 seconds without spending time regenerating
    chunk_size = 512  # 32 ms at 16 kHz
    num_chunks = int(60.0 * SR) // chunk_size  # 1875 chunks

    latencies_ms = []
    total_samples_out = 0
    src_len = len(noise)

    for idx in range(num_chunks):
        start = (idx * chunk_size) % (src_len - chunk_size)
        chunk = noise[start : start + chunk_size]
        pcm_in = np.clip(np.round(chunk * 32768.0), -32768, 32767).astype(np.int16).tobytes()

        t0 = time.perf_counter()
        pcm_out = denoiser.process_pcm16(pcm_in)
        dt_ms = (time.perf_counter() - t0) * 1000.0
        latencies_ms.append(dt_ms)

        assert len(pcm_out) == len(pcm_in), "Output byte length must match input byte length"
        total_samples_out += len(pcm_out) // 2

    mean_ms = float(np.mean(latencies_ms))
    p95_ms = float(np.percentile(latencies_ms, 95))
    p99_ms = float(np.percentile(latencies_ms, 99))
    stats = denoiser.get_stats()
    print(
        f"\n[PERF 60s] chunks={num_chunks}, mean={mean_ms:.2f} ms, p95={p95_ms:.2f} ms, "
        f"p99={p99_ms:.2f} ms, RTF={stats['rtf']:.4f} ({1.0 / max(stats['rtf'], 1e-6):.1f}x realtime)"
    )

    assert total_samples_out == num_chunks * chunk_size
    assert mean_ms < 5.0, f"Mean per-32ms-chunk latency too high: {mean_ms:.2f} ms"
    assert p99_ms < 15.0, f"P99 per-32ms-chunk latency too high: {p99_ms:.2f} ms"
    assert stats["rtf"] < 0.16, f"RTF too high: {stats['rtf']}"


def test_arbitrary_chunk_sizes_edge_cases_and_fallback():
    """Verify arbitrary chunk sizes, non-finite inputs, silence, clipping, and missing-model fallback."""
    d = sd.LiveSpeechDenoiser(mode="studio")
    rng = np.random.default_rng(123)

    # Arbitrary chunk sizes including non-multiples of 256
    for sz in (160, 256, 320, 480, 512, 777, 1024, 1600):
        x = (0.2 * rng.standard_normal(sz)).astype(np.float32)
        y = d.process_float32(x)
        assert y.shape == (sz,)
        assert np.all(np.isfinite(y))
        assert np.max(np.abs(y)) <= 1.0

    # Non-finite input sanitization
    bad = np.array([np.nan, np.inf, -np.inf, 0.5] * 128, dtype=np.float32)
    y_bad = d.process_float32(bad)
    assert y_bad.shape == bad.shape
    assert np.all(np.isfinite(y_bad))

    # Full-scale square-wave clipping
    clip_sig = np.where(np.arange(1024) % 32 < 16, 1.0, -1.0).astype(np.float32)
    y_clip = d.process_float32(clip_sig)
    assert np.all(np.isfinite(y_clip))
    assert np.max(np.abs(y_clip)) <= 1.0

    # Missing model path -> graceful HPF fallback
    d_fb = sd.LiveSpeechDenoiser(mode="concert", model_path="nonexistent_missing_model_xyz.onnx", allow_download=False)
    assert d_fb.backend == "hpf_fallback"
    t = np.arange(SR, dtype=np.float32) / float(SR)
    sub = (0.5 * np.sin(2 * np.pi * 40.0 * t)).astype(np.float32)
    y_fb = _stream_through(d_fb, sub, chunk_size=512)
    assert _rms_db(sub[SR // 4 :]) - _rms_db(y_fb[SR // 4 :]) >= 18.0


def test_concurrent_live_mode_switching_stress():
    """Rapidly toggle concert <-> studio <-> off from another thread while streaming audio."""
    d = sd.LiveSpeechDenoiser(mode="concert")
    noise = _make_concert_noise(2.0, seed=9)
    errors = []
    stop_flag = threading.Event()

    def _switcher():
        modes = ("concert", "studio", "off", "concert", "studio")
        i = 0
        while not stop_flag.is_set():
            try:
                d.set_mode(modes[i % len(modes)])
                i += 1
                time.sleep(0.005)
            except Exception as exc:
                errors.append(exc)
                break

    t = threading.Thread(target=_switcher, daemon=True)
    t.start()
    try:
        for i in range(0, len(noise), 512):
            out = d.process_float32(noise[i : i + 512])
            assert np.all(np.isfinite(out))
    finally:
        stop_flag.set()
        t.join(timeout=2.0)

    assert not errors, f"Concurrent mode switching raised: {errors}"


def test_whisper_hallucination_guard_precision_and_recall():
    """Hallucination guard must drop music/subtitle artifacts while preserving short poetry & commands."""
    must_drop = [
        "",
        "   ",
        "...",
        "♪",
        "♪ ♪ ♪",
        "[Música]",
        "[música]",
        "(Aplausos)",
        "[Applause]",
        "Legendas pela comunidade Amara.org",
        "Obrigado por assistir.",
        "Thank you for watching!",
        "Subtitles by the Amara.org community",
        "Inscreva-se no canal!",
    ]
    for s in must_drop:
        assert sd.is_whisper_hallucination(s) is True, f"Should have dropped hallucination: {s!r}"

    must_keep = [
        "Silêncio.",
        "Para.",
        "Mais reverb.",
        "Mais grave.",
        "Louder.",
        "Stop.",
        "Obrigado.",
        "Entre peônias um jarro de vinho.",
        "Adicione uma camada de cordas graves com filtro passa-baixa.",
        "r-r-r-r-r-r eterno!",
    ]
    for s in must_keep:
        assert sd.is_whisper_hallucination(s) is False, f"False positive drop on valid speech: {s!r}"


def test_gui_backend_dictation_nr_integration_and_live_switch(mock_recorder_class, capture_daemon_stdout):
    """Verify cmd_start_dictation wires NR profile + silero_deactivity_detection + hallucination drop + live switch."""
    from conftest import wait_for_recorder

    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None

    try:
        res = gui_backend.cmd_start_dictation({
            "model": "large-v3-turbo",
            "language": "pt",
            "noise_reduction": "concert",
        })
        assert res["status"] == "dictation_starting"

        rec = wait_for_recorder(timeout=5.0)
        assert rec is not None
        assert gui_backend._dictation_denoiser is not None
        assert gui_backend._dictation_denoiser.mode == "concert"
        assert gui_backend._dictation_denoiser.backend == "gtcrn_onnx"

        # Inject a hallucination + a real utterance
        rec.inject_text("[Música]")
        rec.inject_text("Mais reverb nas cordas.")

        deadline = time.monotonic() + 3.0
        while time.monotonic() < deadline:
            if "Mais reverb nas cordas." in capture_daemon_stdout.getvalue():
                break
            time.sleep(0.05)

        # Live switch to studio and off without restarting dictation
        sw1 = gui_backend.cmd_set_noise_reduction({"mode": "studio"})
        assert sw1["mode"] == "studio"
        assert sw1["backend"] == "gtcrn_onnx"
        assert gui_backend._dictation_denoiser.mode == "studio"

        sw2 = gui_backend.cmd_set_noise_reduction({"mode": "off"})
        assert sw2["mode"] == "off"
        assert sw2["backend"] == "off"
        assert gui_backend._dictation_denoiser.mode == "off"

        gui_backend.cmd_stop_dictation({})
        if gui_backend._dictation_thread:
            gui_backend._dictation_thread.join(timeout=2.0)

        events = [
            json.loads(line)
            for line in capture_daemon_stdout.getvalue().splitlines()
            if line.strip().startswith("{")
        ]
        started = [e for e in events if e.get("type") == "dictation_started"]
        assert started and started[0].get("noise_reduction") == "concert"
        assert started[0].get("noise_reduction_backend") == "gtcrn_onnx"

        finals = [e["text"] for e in events if e.get("type") == "dictation_final"]
        assert finals == ["Mais reverb nas cordas."]
    finally:
        if gui_backend._dictation_active:
            gui_backend.cmd_stop_dictation({})
        gui_backend._dictation_active = False
        gui_backend._dictation_recorder = None
        gui_backend._dictation_denoiser = None
        gui_backend._dictation_noise_reduction_mode = "concert"


def test_cpp_ide_nr_controls_wired():
    """Verify AiAssistWidget C++ source exposes NR selector and sends noise_reduction / set_noise_reduction."""
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()
    with open(hpp_path, "r", encoding="utf-8") as f:
        hpp = f.read()

    assert "mXDictNrCombo" in hpp and "mDictNrCombo" in hpp
    assert "onNoiseReductionChanged" in hpp and "void AiAssistWidget::onNoiseReductionChanged" in cpp
    assert 'cmd["noise_reduction"]' in cpp
    assert 'cmd["command"] = QStringLiteral("set_noise_reduction")' in cpp
    assert 'result["noise_reduction"]' in cpp
