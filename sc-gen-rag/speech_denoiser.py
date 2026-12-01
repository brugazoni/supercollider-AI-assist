"""Real-time Google-Meet-style streaming speech enhancement for live performance STT.

Pipeline (16 kHz mono int16 PCM, causal, ~16 ms algorithmic latency, CPU-only ONNX):
  Mic PCM -> 4th-order High-Pass Filter (85 Hz) -> GTCRN Neural Denoiser (DNS3 ONNX)
          -> Smooth Residual Noise Gate (Concert profile) -> Soft Limiter -> RealtimeSTT VAD/Whisper

Why GTCRN (`gtcrn_simple.onnx`)?
- Trained on DNS3 (speech mixed with music, babble, crowd noise, reverberation, transients).
- Ultra-lightweight (~48K params, 522 KB ONNX, ~33 MMACs/s -> <1.5 ms per 32 ms chunk on 1 CPU core).
- Native 16 kHz / 256-sample hop (16 ms) -> matches Silero VAD (512 samples) & Whisper (16 kHz)
  with zero resampling and zero GPU contention with CUDA faster-whisper.
- Works unconditionally regardless of SuperCollider audio routing (ASIO, WASAPI, external PA mixer).
"""

from __future__ import annotations

import collections
import logging
import math
import os
import re
import threading
import time
from typing import Any, Callable, Dict, Optional

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt, sosfilt_zi

logger = logging.getLogger("speech_denoiser")

SAMPLE_RATE = 16000
N_FFT = 512
HOP_LENGTH = 256  # 16 ms at 16 kHz
INT16_SCALE = 32768.0

_MODULE_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_GTCRN_MODEL_PATH = os.path.join(_MODULE_DIR, "models", "gtcrn_simple.onnx")
GTCRN_DOWNLOAD_URL = (
    "https://raw.githubusercontent.com/Xiaobin-Rong/gtcrn/main/stream/onnx_models/gtcrn_simple.onnx"
)

# Noise reduction profiles tuned for live performance vs rehearsal vs bypass.
NOISE_REDUCTION_PROFILES: Dict[str, Dict[str, Any]] = {
    "concert": {
        "label": "Concert (AI)",
        "enabled": True,
        "hpf_hz": 85.0,
        "wet_mix": 1.0,
        "gate_enabled": True,
        "gate_open_db": -38.0,
        "gate_close_db": -48.0,
        "gate_floor_gain": 0.03,  # -30 dB soft floor suppresses residual PA tonal bleed
        "gate_attack_ms": 8.0,
        "gate_release_ms": 360.0,
        "silero_sensitivity": 0.42,  # threshold = 0.58 (keeps quiet trailing syllables intact while rejecting music/crowd)
        "silero_deactivity_detection": True,
        "webrtc_sensitivity": 3,
    },
    "studio": {
        "label": "Studio (AI)",
        "enabled": True,
        "hpf_hz": 80.0,
        "wet_mix": 0.80,
        "gate_enabled": False,
        "gate_open_db": -55.0,
        "gate_close_db": -60.0,
        "gate_floor_gain": 1.0,
        "gate_attack_ms": 10.0,
        "gate_release_ms": 200.0,
        "silero_sensitivity": 0.45,  # threshold = 0.55
        "silero_deactivity_detection": True,
        "webrtc_sensitivity": 3,
    },
    "off": {
        "label": "Off",
        "enabled": False,
        "hpf_hz": 0.0,
        "wet_mix": 0.0,
        "gate_enabled": False,
        "gate_open_db": -96.0,
        "gate_close_db": -96.0,
        "gate_floor_gain": 1.0,
        "gate_attack_ms": 10.0,
        "gate_release_ms": 200.0,
        "silero_sensitivity": 0.4,
        "silero_deactivity_detection": False,
        "webrtc_sensitivity": 3,
    },
}


def normalize_noise_reduction_mode(mode: Optional[str]) -> str:
    """Normalize user/UI noise reduction mode string to one of 'concert', 'studio', 'off'."""
    if not mode:
        return "concert"
    low = str(mode).strip().lower()
    if low in ("off", "none", "false", "0", "disabled", "bypass"):
        return "off"
    if low in ("studio", "light", "low", "moderate", "rehearsal"):
        return "studio"
    return "concert"


def get_noise_reduction_profile(mode: Optional[str]) -> Dict[str, Any]:
    """Return a copy of the resolved noise reduction profile dict."""
    key = normalize_noise_reduction_mode(mode)
    prof = dict(NOISE_REDUCTION_PROFILES[key])
    prof["mode"] = key
    return prof


def _make_sqrt_hann_window(n_fft: int = N_FFT) -> np.ndarray:
    """Periodic sqrt-Hann window matching torch.hann_window(n_fft).pow(0.5).

    With 50% overlap (hop = n_fft // 2), w[n]^2 + w[n + hop]^2 == 1.0 identically,
    giving exact unity-gain overlap-add reconstruction.
    """
    n = np.arange(n_fft, dtype=np.float32)
    hann = 0.5 * (1.0 - np.cos(2.0 * np.pi * n / float(n_fft)))
    return np.sqrt(np.maximum(hann, 0.0)).astype(np.float32)


def ensure_gtcrn_model(
    model_path: Optional[str] = None,
    allow_download: bool = False,
    timeout: float = 15.0,
) -> Optional[str]:
    """Return path to gtcrn_simple.onnx if present (or downloaded when allow_download=True)."""
    path = model_path or DEFAULT_GTCRN_MODEL_PATH
    if os.path.isfile(path) and os.path.getsize(path) > 100_000:
        return path
    if not allow_download:
        return None
    try:
        import requests

        os.makedirs(os.path.dirname(path), exist_ok=True)
        resp = requests.get(GTCRN_DOWNLOAD_URL, timeout=timeout)
        resp.raise_for_status()
        tmp_path = path + ".tmp"
        with open(tmp_path, "wb") as f:
            f.write(resp.content)
        os.replace(tmp_path, path)
        if os.path.getsize(path) > 100_000:
            return path
    except Exception as exc:
        logger.warning("Could not download GTCRN ONNX model: %s", exc)
    return None


class LiveSpeechDenoiser:
    """Stateful causal streaming speech enhancer (HPF + GTCRN ONNX + smooth gate).

    Processes arbitrary-length 16 kHz mono int16 PCM chunks with exact sample-count
    preservation and ~16 ms (256-sample) algorithmic latency. Thread-safe for live
    mode switching via `set_mode()`.
    """

    def __init__(
        self,
        mode: str = "concert",
        model_path: Optional[str] = None,
        sample_rate: int = SAMPLE_RATE,
        allow_download: bool = False,
        ort_threads: int = 1,
    ):
        self.sample_rate = int(sample_rate)
        if self.sample_rate != SAMPLE_RATE:
            raise ValueError(f"LiveSpeechDenoiser requires {SAMPLE_RATE} Hz, got {self.sample_rate}")

        self._lock = threading.RLock()
        self._mode = normalize_noise_reduction_mode(mode)
        self._profile = get_noise_reduction_profile(self._mode)
        self._model_path = model_path or DEFAULT_GTCRN_MODEL_PATH
        self._allow_download = bool(allow_download)
        self._ort_threads = max(1, int(ort_threads))

        # ONNX session & streaming recurrent caches
        self._session = None
        self._backend = "off"
        self._window = _make_sqrt_hann_window(N_FFT)

        # Streaming STFT / OLA buffers (float32)
        self._in_ring = np.zeros(N_FFT, dtype=np.float32)
        self._in_pending = np.zeros(0, dtype=np.float32)
        self._ola_tail = np.zeros(HOP_LENGTH, dtype=np.float32)
        self._dry_delay = np.zeros(HOP_LENGTH, dtype=np.float32)

        # GTCRN recurrent state tensors
        self._conv_cache = np.zeros((2, 1, 16, 16, 33), dtype=np.float32)
        self._tra_cache = np.zeros((2, 3, 1, 1, 16), dtype=np.float32)
        self._inter_cache = np.zeros((2, 1, 33, 16), dtype=np.float32)

        # High-pass filter state (4th-order Butterworth SOS)
        self._hpf_sos: Optional[np.ndarray] = None
        self._hpf_zi: Optional[np.ndarray] = None
        self._hpf_cutoff_hz: float = 0.0

        # Smooth residual noise gate state
        self._gate_gain: float = 1.0
        self._gate_is_open: bool = False

        # Deep-silence fast-path state (resilience for continuous-on STT with hardware mic switch):
        # After ~0.64s (20 chunks) below -68 dBFS, reset recurrent caches once and emit exact
        # digital zeros without running ONNX inference (zero CPU waste, zero RNN cache drift).
        self._deep_silence_threshold_db: float = -68.0
        self._deep_silence_holdoff_chunks: int = 20
        self._silent_chunks: int = 0
        self._in_deep_silence: bool = False
        self._deep_silence_skipped_chunks: int = 0

        # Telemetry
        self._chunks_processed: int = 0
        self._frames_processed: int = 0
        self._total_proc_sec: float = 0.0
        self._max_chunk_ms: float = 0.0
        self._last_in_rms_db: float = -96.0
        self._last_out_rms_db: float = -96.0

        self._configure_hpf(self._profile["hpf_hz"])
        if self._profile["enabled"]:
            self._init_onnx_session()

    @property
    def mode(self) -> str:
        with self._lock:
            return self._mode

    @property
    def backend(self) -> str:
        with self._lock:
            return self._backend

    def _configure_hpf(self, cutoff_hz: float) -> None:
        cutoff = float(cutoff_hz or 0.0)
        if cutoff <= 0.0:
            self._hpf_sos = None
            self._hpf_zi = None
            self._hpf_cutoff_hz = 0.0
            return
        if self._hpf_sos is not None and abs(self._hpf_cutoff_hz - cutoff) < 0.1:
            return
        nyq = 0.5 * self.sample_rate
        sos = butter(4, cutoff / nyq, btype="highpass", output="sos")
        self._hpf_sos = sos.astype(np.float64)
        self._hpf_zi = sosfilt_zi(self._hpf_sos) * 0.0
        self._hpf_cutoff_hz = cutoff

    def _init_onnx_session(self) -> None:
        if self._session is not None:
            self._backend = "gtcrn_onnx"
            return
        resolved = ensure_gtcrn_model(self._model_path, allow_download=self._allow_download)
        if not resolved:
            logger.warning(
                "GTCRN ONNX model not found at %s; falling back to high-pass filter only.",
                self._model_path,
            )
            self._backend = "hpf_fallback"
            return
        try:
            import onnxruntime as ort

            opts = ort.SessionOptions()
            opts.intra_op_num_threads = self._ort_threads
            opts.inter_op_num_threads = 1
            opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
            opts.log_severity_level = 3
            self._session = ort.InferenceSession(
                resolved,
                sess_options=opts,
                providers=["CPUExecutionProvider"],
            )
            self._backend = "gtcrn_onnx"
            # Warm up 1 silent frame so first live speech chunk has zero JIT stall
            self._run_gtcrn_frame(np.zeros((1, 257, 1, 2), dtype=np.float32))
            self._reset_gtcrn_caches()
        except Exception as exc:
            logger.warning("Failed to initialize GTCRN ONNX session (%s); using HPF fallback.", exc)
            self._session = None
            self._backend = "hpf_fallback"

    def _reset_gtcrn_caches(self) -> None:
        self._conv_cache.fill(0.0)
        self._tra_cache.fill(0.0)
        self._inter_cache.fill(0.0)

    def reset(self) -> None:
        """Reset all filter, STFT, and neural recurrent states (e.g. after unmute)."""
        with self._lock:
            self._in_ring.fill(0.0)
            self._in_pending = np.zeros(0, dtype=np.float32)
            self._ola_tail.fill(0.0)
            self._dry_delay.fill(0.0)
            self._reset_gtcrn_caches()
            if self._hpf_sos is not None:
                self._hpf_zi = sosfilt_zi(self._hpf_sos) * 0.0
            self._gate_gain = 1.0
            self._gate_is_open = False
            self._silent_chunks = 0
            self._in_deep_silence = False

    def set_mode(self, mode: str) -> Dict[str, Any]:
        """Switch noise reduction mode live without tearing down the audio stream."""
        with self._lock:
            new_mode = normalize_noise_reduction_mode(mode)
            self._mode = new_mode
            self._profile = get_noise_reduction_profile(new_mode)
            self._configure_hpf(self._profile["hpf_hz"])
            if self._profile["enabled"]:
                self._init_onnx_session()
            else:
                self._backend = "off"
            self.reset()
            return {"mode": self._mode, "backend": self._backend}

    def _run_gtcrn_frame(self, mix_spec: np.ndarray) -> np.ndarray:
        enh, self._conv_cache, self._tra_cache, self._inter_cache = self._session.run(
            None,
            {
                "mix": mix_spec,
                "conv_cache": self._conv_cache,
                "tra_cache": self._tra_cache,
                "inter_cache": self._inter_cache,
            },
        )
        return enh

    def _apply_smooth_gate(self, samples: np.ndarray) -> np.ndarray:
        """Apply hysteresis-based smooth residual noise gate (operates on 16 ms hop)."""
        if not self._profile.get("gate_enabled", False) or samples.size == 0:
            return samples

        rms = float(np.sqrt(np.mean(samples * samples) + 1e-12))
        rms_db = 20.0 * math.log10(max(rms, 1e-6))

        open_db = float(self._profile["gate_open_db"])
        close_db = float(self._profile["gate_close_db"])
        floor_gain = float(self._profile["gate_floor_gain"])

        if self._gate_is_open:
            if rms_db < close_db:
                self._gate_is_open = False
        else:
            if rms_db >= open_db:
                self._gate_is_open = True

        target_gain = 1.0 if self._gate_is_open else floor_gain
        hop_ms = (samples.size / float(self.sample_rate)) * 1000.0
        tau_ms = (
            float(self._profile["gate_attack_ms"])
            if target_gain > self._gate_gain
            else float(self._profile["gate_release_ms"])
        )
        alpha = 1.0 - math.exp(-hop_ms / max(tau_ms, 1.0))
        new_gain = self._gate_gain + alpha * (target_gain - self._gate_gain)

        # Linear ramp across the hop to guarantee zero click/zipper artifacts
        ramp = np.linspace(self._gate_gain, new_gain, samples.size, dtype=np.float32)
        self._gate_gain = new_gain
        return samples * ramp

    def process_float32(self, samples: np.ndarray) -> np.ndarray:
        """Process a 1-D float32 array in [-1, 1] and return denoised float32 of identical length."""
        arr = np.asarray(samples, dtype=np.float32).reshape(-1)
        n = arr.size
        if n == 0:
            return arr.copy()

        # Sanitize any non-finite inputs
        if not np.all(np.isfinite(arr)):
            arr = np.nan_to_num(arr, nan=0.0, posinf=1.0, neginf=-1.0)

        t0 = time.perf_counter()
        with self._lock:
            in_rms = float(np.sqrt(np.mean(arr * arr) + 1e-12))
            self._last_in_rms_db = 20.0 * math.log10(max(in_rms, 1e-6))

            if not self._profile["enabled"]:
                self._last_out_rms_db = self._last_in_rms_db
                self._chunks_processed += 1
                return arr.copy()

            # Deep-silence fast-path for hardware-switched mics left open on silence for long stretches:
            # Once input stays below -68 dBFS past the holdoff (letting OLA + gate release decay to 0),
            # reset recurrent caches once and emit pure digital zeros without running ONNX inference.
            if self._last_in_rms_db < self._deep_silence_threshold_db:
                self._silent_chunks += 1
                if self._silent_chunks >= self._deep_silence_holdoff_chunks:
                    if not self._in_deep_silence:
                        self._in_ring.fill(0.0)
                        self._in_pending = np.zeros(0, dtype=np.float32)
                        self._ola_tail.fill(0.0)
                        self._dry_delay.fill(0.0)
                        self._reset_gtcrn_caches()
                        if self._hpf_sos is not None:
                            self._hpf_zi = sosfilt_zi(self._hpf_sos) * 0.0
                        self._gate_is_open = False
                        self._gate_gain = float(self._profile.get("gate_floor_gain", 1.0))
                        self._in_deep_silence = True
                    self._last_out_rms_db = -120.0
                    self._chunks_processed += 1
                    self._deep_silence_skipped_chunks += 1
                    return np.zeros(n, dtype=np.float32)
            else:
                self._silent_chunks = 0
                self._in_deep_silence = False

            # Stage 1: Stateful 4th-order High-Pass Filter (strips PA sub-bass & stage rumble)
            if self._hpf_sos is not None:
                filtered, self._hpf_zi = sosfilt(self._hpf_sos, arr.astype(np.float64), zi=self._hpf_zi)
                x = filtered.astype(np.float32)
            else:
                x = arr

            # Stage 2: Streaming GTCRN Neural Speech Enhancement (or HPF fallback)
            if self._session is None:
                out = self._apply_smooth_gate(x)
            else:
                wet_mix = float(self._profile["wet_mix"])
                combined = (
                    np.concatenate([self._in_pending, x])
                    if self._in_pending.size > 0
                    else x
                )
                num_hops = combined.size // HOP_LENGTH
                rem = combined.size - num_hops * HOP_LENGTH

                out_hops = []
                for h in range(num_hops):
                    hop = combined[h * HOP_LENGTH : (h + 1) * HOP_LENGTH]

                    # Shift 512-sample analysis window by 256 samples
                    self._in_ring[:HOP_LENGTH] = self._in_ring[HOP_LENGTH:]
                    self._in_ring[HOP_LENGTH:] = hop

                    windowed = self._in_ring * self._window
                    spec = np.fft.rfft(windowed, n=N_FFT)
                    mix_tensor = np.empty((1, 257, 1, 2), dtype=np.float32)
                    mix_tensor[0, :, 0, 0] = spec.real.astype(np.float32)
                    mix_tensor[0, :, 0, 1] = spec.imag.astype(np.float32)

                    enh = self._run_gtcrn_frame(mix_tensor)
                    enh_complex = enh[0, :, 0, 0] + 1j * enh[0, :, 0, 1]
                    synth = np.fft.irfft(enh_complex, n=N_FFT).astype(np.float32) * self._window

                    # Overlap-add with previous frame tail (exact unity gain)
                    wet_hop = synth[:HOP_LENGTH] + self._ola_tail
                    self._ola_tail = synth[HOP_LENGTH:].copy()

                    # Blend with time-aligned dry signal (dry delayed by 1 hop to match STFT latency)
                    if wet_mix < 0.999:
                        blended = wet_mix * wet_hop + (1.0 - wet_mix) * self._dry_delay
                    else:
                        blended = wet_hop
                    self._dry_delay = hop.copy()

                    # Stage 3: Smooth residual noise gate
                    gated = self._apply_smooth_gate(blended)
                    out_hops.append(gated)
                    self._frames_processed += 1

                self._in_pending = combined[num_hops * HOP_LENGTH :].copy() if rem > 0 else np.zeros(0, dtype=np.float32)

                if out_hops:
                    out = np.concatenate(out_hops)
                else:
                    out = np.zeros(0, dtype=np.float32)

                # Keep exact length parity when non-multiple-of-256 chunks arrive
                if out.size < n:
                    pad = np.zeros(n - out.size, dtype=np.float32)
                    out = np.concatenate([out, pad])
                elif out.size > n:
                    out = out[:n]

            # Soft-clip safety limiter (prevents int16 wrap/clipping)
            out = np.clip(out, -0.9999, 0.9999)
            out_rms = float(np.sqrt(np.mean(out * out) + 1e-12))
            self._last_out_rms_db = 20.0 * math.log10(max(out_rms, 1e-6))

            dt = time.perf_counter() - t0
            self._chunks_processed += 1
            self._total_proc_sec += dt
            dt_ms = dt * 1000.0
            if dt_ms > self._max_chunk_ms:
                self._max_chunk_ms = dt_ms
            return out

    def process_pcm16(self, pcm_bytes: bytes) -> bytes:
        """Process raw 16 kHz mono signed int16 PCM bytes and return denoised int16 PCM bytes."""
        if not pcm_bytes:
            return b""
        samples = np.frombuffer(pcm_bytes, dtype=np.int16).astype(np.float32) / INT16_SCALE
        clean = self.process_float32(samples)
        pcm_out = np.clip(np.round(clean * INT16_SCALE), -32768.0, 32767.0).astype(np.int16)
        return pcm_out.tobytes()

    def get_stats(self) -> Dict[str, Any]:
        with self._lock:
            mean_ms = (
                (self._total_proc_sec / self._chunks_processed) * 1000.0
                if self._chunks_processed > 0
                else 0.0
            )
            audio_sec = (self._frames_processed * HOP_LENGTH) / float(self.sample_rate)
            rtf = (self._total_proc_sec / audio_sec) if audio_sec > 0.0 else 0.0
            return {
                "mode": self._mode,
                "backend": self._backend,
                "chunks_processed": self._chunks_processed,
                "frames_processed": self._frames_processed,
                "mean_chunk_ms": round(mean_ms, 3),
                "max_chunk_ms": round(self._max_chunk_ms, 3),
                "rtf": round(rtf, 4),
                "last_in_rms_db": round(self._last_in_rms_db, 1),
                "last_out_rms_db": round(self._last_out_rms_db, 1),
                "in_deep_silence": self._in_deep_silence,
                "deep_silence_skipped_chunks": self._deep_silence_skipped_chunks,
            }


# Conservative Whisper hallucination patterns observed on music / applause / silence.
# Deliberately narrow so short valid poetry or commands ("Silêncio.", "Para.", "Mais grave.")
# are NEVER dropped.
_HALLUCINATION_EXACT = {
    "amara.org",
    "legendas pela comunidade amara.org",
    "legendas feitas pela comunidade amara.org",
    "legendado por",
    "subtitles by the amara.org community",
    "subtitles by amara.org",
    "thank you for watching",
    "thanks for watching",
    "obrigado por assistir",
    "obrigada por assistir",
    "inscreva-se no canal",
    "deixe seu like",
    "curta e compartilhe",
    "please subscribe",
    "mbc 뉴스",
    "ご視聴ありがとうございました",
    "sous-titres réalisés para la communauté d'amara.org",
}

_NON_SPEECH_TAG_RE = re.compile(
    r"^\s*(?:[\[\(\*]\s*(?:m[uú]sica|music|aplausos|applause|risos|laughter|sil[eê]ncio|silence|som|sound|ru[ií]do|noise|inaud[ií]vel|inaudible|b[ie]ep|tosse|cough)\s*[\]\)\*]\s*)+$",
    re.IGNORECASE,
)

_ONLY_SYMBOLS_RE = re.compile(r"^[\s\.,!?;:\-–—…♪♫🎵🎶~`'\"()\[\]]+$")


def is_whisper_hallucination(text: Optional[str]) -> bool:
    """Return True if `text` is a known Whisper non-speech / music / subtitle hallucination."""
    if not text:
        return True
    stripped = text.strip()
    if not stripped:
        return True
    if _ONLY_SYMBOLS_RE.match(stripped):
        return True
    if _NON_SPEECH_TAG_RE.match(stripped):
        return True
    norm = re.sub(r"[\.\!\?,;:]+$", "", stripped).strip().lower()
    if norm in _HALLUCINATION_EXACT:
        return True
    # Catch repeated music-note hallucinations like "♪ ♪ ♪"
    if "♪" in stripped or "♫" in stripped:
        no_notes = re.sub(r"[♪♫🎵🎶\s\.\!\?,;:\-]+", "", stripped)
        if not no_notes:
            return True
    return False


def measure_audio_active_ms(
    audio_f32: Any,
    sample_rate: int = SAMPLE_RATE,
    frame_ms: float = 20.0,
    rms_db_threshold: float = -52.0,
) -> Optional[float]:
    """Compute active voiced duration (ms) directly from a float32 audio buffer.

    Operating on RealtimeSTT's full `audio_copy` (which includes the 1.0 s
    `pre_recording_buffer`) avoids cross-thread `is_recording` lag and pre-roll
    blindness that caused short 1-2 word utterances to be misclassified as clicks.
    """
    if audio_f32 is None:
        return None
    try:
        arr = np.asarray(audio_f32, dtype=np.float32).ravel()
    except Exception:
        return None
    if arr.size == 0 or sample_rate <= 0:
        return 0.0
    frame_samples = max(1, int(round(sample_rate * (frame_ms / 1000.0))))
    rms_lin_thresh = float(10.0 ** (rms_db_threshold / 20.0))
    n_frames = arr.size // frame_samples
    active_samples = 0
    if n_frames > 0:
        frames = arr[: n_frames * frame_samples].reshape(n_frames, frame_samples)
        rms = np.sqrt(np.mean(frames * frames, axis=1))
        active_samples += int(np.count_nonzero(rms >= rms_lin_thresh)) * frame_samples
    rem = arr[n_frames * frame_samples :]
    if rem.size > 0:
        rem_rms = float(np.sqrt(np.mean(rem * rem)))
        if rem_rms >= rms_lin_thresh:
            active_samples += int(rem.size)
    return (active_samples / float(sample_rate)) * 1000.0


class DenoisedMicFeeder:
    """Captures PyAudio microphone audio, denoises it in real time, and feeds RealtimeSTT.

    Used with `AudioToTextRecorder(use_microphone=False)` so that BOTH VAD (WebRTC + Silero)
    and Whisper (realtime + final) receive neural-denoised 16 kHz speech, without spawning an
    extra multiprocessing mic worker.
    """

    # Reopen PyAudio stream if this many consecutive non-overflow read errors occur.
    MAX_CONSECUTIVE_READ_ERRORS = 10
    # Conservative voiced-energy floor & minimum duration to distinguish real speech
    # (even short 1-syllable commands) from a physical mic-switch click/pop (~10-40 ms).
    ACTIVE_SPEECH_RMS_DB = -54.0
    MIN_VOICED_UTTERANCE_MS = 60.0

    def __init__(
        self,
        recorder: Any,
        denoiser: LiveSpeechDenoiser,
        input_device_index: Optional[int] = None,
        chunk_samples: int = 512,
        is_muted_fn: Optional[Callable[[], bool]] = None,
        is_voice_rec_fn: Optional[Callable[[], bool]] = None,
        on_error: Optional[Callable[[str], None]] = None,
    ):
        self._recorder = recorder
        self._denoiser = denoiser
        self._input_device_index = input_device_index
        self._chunk_samples = max(256, int(chunk_samples))
        self._is_muted_fn = is_muted_fn
        self._is_voice_rec_fn = is_voice_rec_fn
        self._on_error = on_error

        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._device_sample_rate: int = SAMPLE_RATE
        self._running = False
        self._active_ms_lock = threading.Lock()
        self._current_utterance_active_ms: float = 0.0
        self._last_utterance_active_ms: float = 0.0
        self._utterance_seen_any_chunks: bool = False
        self._preroll_chunks: collections.deque = collections.deque(maxlen=32)  # ~1.0 s pre-roll
        self._stream_recoveries: int = 0

    def consume_last_utterance_active_ms(self) -> Optional[float]:
        """Return active voiced duration (ms) of the utterance that just finished, or None if untracked."""
        with self._active_ms_lock:
            if not self._utterance_seen_any_chunks:
                return None
            val = max(self._last_utterance_active_ms, self._current_utterance_active_ms)
            self._last_utterance_active_ms = 0.0
            self._current_utterance_active_ms = 0.0
            self._utterance_seen_any_chunks = False
            return val

    def start(self) -> None:
        if self._running:
            return
        self._stop_event.clear()
        self._running = True
        self._thread = threading.Thread(target=self._run, name="DenoisedMicFeeder", daemon=True)
        self._thread.start()

    def stop(self, timeout: float = 2.5) -> None:
        self._stop_event.set()
        self._running = False
        if self._thread is not None and self._thread.is_alive():
            self._thread.join(timeout=timeout)
        self._thread = None

    def _open_stream(self, pa: Any):
        import pyaudio

        dev_idx = self._input_device_index
        if dev_idx is None:
            try:
                dev_idx = int(pa.get_default_input_device_info()["index"])
            except Exception:
                dev_idx = None

        rates_to_try = [SAMPLE_RATE]
        if dev_idx is not None:
            try:
                info = pa.get_device_info_by_index(dev_idx)
                default_sr = int(info.get("defaultSampleRate", 48000))
                if default_sr not in rates_to_try:
                    rates_to_try.append(default_sr)
            except Exception:
                pass
        for fallback_sr in (48000, 44100):
            if fallback_sr not in rates_to_try:
                rates_to_try.append(fallback_sr)

        last_err = None
        for sr in rates_to_try:
            try:
                # Read ~32 ms worth of samples at device rate so downstream receives 512-sample chunks
                dev_frames = max(256, int(round(self._chunk_samples * (sr / float(SAMPLE_RATE)))))
                stream = pa.open(
                    format=pyaudio.paInt16,
                    channels=1,
                    rate=sr,
                    input=True,
                    frames_per_buffer=dev_frames,
                    input_device_index=dev_idx,
                )
                self._device_sample_rate = sr
                return stream, dev_frames
            except Exception as exc:
                last_err = exc
                continue
        raise RuntimeError(f"Failed to open PyAudio microphone stream (device={dev_idx}): {last_err}")

    def _run(self) -> None:
        import pyaudio

        pa = None
        stream = None
        was_paused = False
        was_rec = False
        consecutive_read_errors = 0
        reopen_backoff = 0.25
        try:
            pa = pyaudio.PyAudio()
            stream, dev_frames = self._open_stream(pa)
            dev_sr = self._device_sample_rate
            gcd_val = math.gcd(SAMPLE_RATE, dev_sr)
            up = SAMPLE_RATE // gcd_val
            down = dev_sr // gcd_val

            while not self._stop_event.is_set():
                try:
                    raw = stream.read(dev_frames, exception_on_overflow=False)
                    consecutive_read_errors = 0
                    reopen_backoff = 0.25
                except OSError as exc:
                    if getattr(exc, "errno", None) == pyaudio.paInputOverflowed:
                        continue
                    consecutive_read_errors += 1
                    logger.warning(
                        "DenoisedMicFeeder stream read error (%d/%d): %s",
                        consecutive_read_errors,
                        self.MAX_CONSECUTIVE_READ_ERRORS,
                        exc,
                    )
                    if consecutive_read_errors >= self.MAX_CONSECUTIVE_READ_ERRORS:
                        # Self-heal transient Windows WASAPI/USB audio driver hiccups during long idle stretches
                        try:
                            stream.stop_stream()
                            stream.close()
                        except Exception:
                            pass
                        stream = None
                        time.sleep(reopen_backoff)
                        reopen_backoff = min(reopen_backoff * 2.0, 2.0)
                        if self._stop_event.is_set():
                            break
                        try:
                            stream, dev_frames = self._open_stream(pa)
                            dev_sr = self._device_sample_rate
                            gcd_val = math.gcd(SAMPLE_RATE, dev_sr)
                            up = SAMPLE_RATE // gcd_val
                            down = dev_sr // gcd_val
                            self._denoiser.reset()
                            consecutive_read_errors = 0
                            self._stream_recoveries += 1
                            logger.warning(
                                "DenoisedMicFeeder recovered PyAudio stream (recovery #%d, sr=%d)",
                                self._stream_recoveries,
                                dev_sr,
                            )
                        except Exception as reopen_exc:
                            logger.warning("DenoisedMicFeeder stream reopen failed: %s", reopen_exc)
                            time.sleep(reopen_backoff)
                        continue
                    time.sleep(0.05)
                    continue

                if not raw:
                    continue

                muted = bool(self._is_muted_fn()) if self._is_muted_fn else False
                voice_rec = bool(self._is_voice_rec_fn()) if self._is_voice_rec_fn else False
                try:
                    is_rec = bool(getattr(self._recorder, "is_recording", False))
                except Exception:
                    is_rec = False

                # Snapshot active speech duration on recording state transitions,
                # seeding from the ~1.0 s pre-roll ring buffer so short utterances
                # captured before `is_recording` flips True are never under-counted.
                if is_rec and not was_rec:
                    preroll_active = sum(ms for ms, active in self._preroll_chunks if active)
                    self._preroll_chunks.clear()
                    with self._active_ms_lock:
                        self._current_utterance_active_ms = float(preroll_active)
                        self._utterance_seen_any_chunks = True
                elif not is_rec and was_rec:
                    with self._active_ms_lock:
                        self._last_utterance_active_ms = self._current_utterance_active_ms
                was_rec = is_rec

                # When muted and not recording multitrack voice, pause feeding to avoid VAD/Whisper work.
                # BUT if an utterance is still open, feed digital silence so the recorder's
                # post-speech silence countdown completes and on_final fires (otherwise it hangs).
                if muted and not voice_rec:
                    if is_rec:
                        n_16k = max(1, int(round(dev_frames * SAMPLE_RATE / float(dev_sr))))
                        try:
                            self._recorder.feed_audio(b"\x00" * (2 * n_16k), original_sample_rate=SAMPLE_RATE)
                        except Exception as exc:
                            logger.debug("DenoisedMicFeeder silence feed stopped: %s", exc)
                            break
                        continue
                    was_paused = True
                    continue

                if was_paused:
                    self._denoiser.reset()
                    was_paused = False

                if dev_sr != SAMPLE_RATE:
                    pcm_dev = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / INT16_SCALE
                    pcm_16k = resample_poly(pcm_dev, up, down).astype(np.float32)
                    clean_f32 = self._denoiser.process_float32(pcm_16k)
                    clean_bytes = (
                        np.clip(np.round(clean_f32 * INT16_SCALE), -32768.0, 32767.0)
                        .astype(np.int16)
                        .tobytes()
                    )
                    chunk_ms = (pcm_16k.size / float(SAMPLE_RATE)) * 1000.0
                else:
                    clean_bytes = self._denoiser.process_pcm16(raw)
                    chunk_ms = ((len(raw) // 2) / float(SAMPLE_RATE)) * 1000.0

                # Track active voiced energy during recording (and idle pre-roll) to reject
                # brief hardware mic-switch clicks without dropping soft speech in concert mode.
                out_rms_db = getattr(self._denoiser, "_last_out_rms_db", None)
                in_rms_db = getattr(self._denoiser, "_last_in_rms_db", None)
                eff_rms_db = out_rms_db
                if in_rms_db is not None:
                    eff_rms_db = max(out_rms_db, in_rms_db) if out_rms_db is not None else in_rms_db
                chunk_is_active = eff_rms_db is not None and eff_rms_db >= self.ACTIVE_SPEECH_RMS_DB
                if is_rec:
                    if chunk_is_active:
                        with self._active_ms_lock:
                            self._current_utterance_active_ms += chunk_ms
                            self._utterance_seen_any_chunks = True
                else:
                    self._preroll_chunks.append((chunk_ms, chunk_is_active))

                # Queue backpressure guard during idle deep silence: never let RealtimeSTT's
                # audio_queue grow unbounded if Whisper is briefly busy while mic switch is off.
                if not is_rec and getattr(self._denoiser, "_in_deep_silence", False):
                    aq = getattr(self._recorder, "audio_queue", None)
                    if aq is not None:
                        try:
                            if aq.qsize() > 64:
                                continue
                        except Exception:
                            pass

                if clean_bytes and not self._stop_event.is_set():
                    try:
                        self._recorder.feed_audio(clean_bytes, original_sample_rate=SAMPLE_RATE)
                    except Exception as exc:
                        logger.debug("DenoisedMicFeeder feed_audio stopped: %s", exc)
                        break
        except Exception as exc:
            logger.error("DenoisedMicFeeder fatal error: %s", exc, exc_info=True)
            if self._on_error:
                try:
                    self._on_error(str(exc))
                except Exception:
                    pass
        finally:
            self._running = False
            if stream is not None:
                try:
                    stream.stop_stream()
                    stream.close()
                except Exception:
                    pass
            if pa is not None:
                try:
                    pa.terminate()
                except Exception:
                    pass
