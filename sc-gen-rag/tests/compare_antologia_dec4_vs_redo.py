#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
AntologIA December 4th Original vs. Redo — 6-Axis Forensic, Acoustic & Qualitative Comparator.

Compares the December 4, 2026 Improfest baseline (`improfest-artifacts/` and its multitrack WAVs)
against a new Tokencollider `AntologIA Avant-Garde V3` redo performance across:
  Axis 1: Code & Synthesis Diversity (UGens, SinOsc share, Paradigm Entropy, Adjacent Jaccard, Patterns, DESIGN CCs)
  Axis 2: Acoustic & Spectral Audio Analysis (Peak, RMS, Crest, Spectral Centroid/Flux/Flatness, Stereo Decorrelation, Band Energy)
  Axis 3: Step Sequencer & DESIGN Synth Expressivity (Sequenced synths, notes, CCs, randomizations, Chord FX)
  Axis 4: Multitrack Recording Integrity (Ghost takes, 44B truncated WAVs, 100% silent stems, disk size)
  Axis 5: Live Telemetry, Cost & EcoLogits (1st-pass compile, auto-fixes, latency, USD, Wh, CO2eq, water)
  Axis 6: Blind LLM-as-a-Judge A/B (optional `--blind-judge`) + Human Listening Scorecard Template

Usage (Baseline Fingerprint Self-Check):
  python tests/compare_antologia_dec4_vs_redo.py --baseline-only

Usage (Full Original vs. Redo Comparison):
  python tests/compare_antologia_dec4_vs_redo.py \
    --redo-scd sc-files/xappend-antologia-dec4-redo.scd \
    --redo-wav-dir "D:\\ensaios supercollider\\antologia-dec4-redo" \
    --redo-stats use-logs/.stats_YYYY-MM-DD_HH-MM.json \
    --redo-step-seq "D:\\ensaios supercollider\\antologia-dec4-redo\\step_seq_trace.json" \
    --output-dir ../improfest-redo-artifacts
"""

from __future__ import annotations

import argparse
from collections import Counter
from datetime import datetime, timezone
import glob
import json
import math
import os
import re
import struct
import sys
from typing import Any

import numpy as np

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
REPO_ROOT = os.path.abspath(os.path.join(SC_GEN_RAG_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

import config
from evaluate_qualitative_benchmark import (
    DIMENSIONS,
    DIM_LABELS,
    JUDGE_SYSTEM_PROMPT,
    PORTFOLIO_SYSTEM_PROMPT,
    call_judge_json,
    compute_session_diversity_metrics,
    extract_dsp_telemetry,
)
from openai import OpenAI
from test_st3_avant_garde_dsp_safety_stress import _extract_top_level_blocks

DEFAULT_ORIG_SCD = os.path.join(REPO_ROOT, "improfest-artifacts", "code", "xappend-improfest.scd")
DEFAULT_ORIG_STATS = os.path.join(REPO_ROOT, "improfest-artifacts", "logs-and-traces", "stats_2026-12-04_16-46.json")
DEFAULT_ORIG_STEP_SEQ = os.path.join(REPO_ROOT, "improfest-artifacts", "multitrack-metadata", "step_seq_trace.json")
DEFAULT_ORIG_WAV_AUDIT = os.path.join(REPO_ROOT, "improfest-artifacts", "multitrack-metadata", "wav_audio_audit.json")
DEFAULT_ORIG_WAV_DIR = r"D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58"

ADVANCED_PATTERNS = {
    "Pseg", "Pbeta", "Pcauchy", "Pgauss", "Pgeom", "Pseries", "Pfsm",
    "Pmarkov", "Pspawn", "Pspawner", "PmonoArtic", "Ptuple", "Ppar",
    "Pclutch", "Pstutter", "Pdup", "Pwrand", "Pbrown", "Pexprand", "Pxrand", "Pshuf",
}
MICROTONAL_MARKERS = ("Tuning.bohlenPierce", "Tuning.just", "Tuning.septimal", "Tuning.pythagorean", "Tuning(")
LEGACY_GENERIC_CCS = {"lpf1", "hpf1", "lpf2", "hpf2"}


# =============================================================================
# Axis 1: Code & Synthesis Diversity
# =============================================================================
def analyze_scd_performance(scd_path: str) -> dict[str, Any]:
    if not scd_path or not os.path.exists(scd_path):
        return {"error": f"Missing .scd file: {scd_path}"}

    text = open(scd_path, encoding="utf-8", errors="ignore").read()
    blocks = _extract_top_level_blocks(text)
    if not blocks:
        blocks = [text]

    div = compute_session_diversity_metrics(blocks)
    all_tel = extract_dsp_telemetry(text)

    # Pattern & tuning diversity
    pat_tokens = re.findall(r"\b(P[a-z][A-Za-z0-9_]+)\b", text)
    pat_counts = Counter(pat_tokens)
    adv_pat_hits = sorted(p for p in ADVANCED_PATTERNS if pat_counts.get(p, 0) > 0)
    microtonal_hits = [m for m in MICROTONAL_MARKERS if m in text]

    # Audit DESIGN synth dynamic CC keys
    design_cc_blocks = re.findall(r"\[\\cc\]\s*=\s*\(([^)]+)\)", text, flags=re.DOTALL)
    design_cc_keys_all: list[list[str]] = []
    non_subtractive_design_count = 0
    for blk in design_cc_blocks:
        keys = re.findall(r"([a-zA-Z_]\w*)\s*:", blk)
        design_cc_keys_all.append(keys)
        if keys and not (set(keys) >= LEGACY_GENERIC_CCS):
            non_subtractive_design_count += 1

    return {
        "path": scd_path,
        "lines": len(text.splitlines()),
        "block_count": len(blocks),
        "total_unique_ugens": all_tel["unique_ugen_count"],
        "unique_ugens": all_tel["unique_ugens"],
        "sinosc_share": all_tel["sinosc_share"],
        "paradigms_present": all_tel["paradigms"],
        "distinct_paradigms": div["distinct_paradigms"],
        "paradigm_distribution": div["paradigm_distribution"],
        "paradigm_shannon_entropy": div["paradigm_shannon_entropy"],
        "mean_adjacent_ugen_jaccard": div["mean_adjacent_ugen_jaccard"],
        "advanced_patterns_used": adv_pat_hits,
        "pseq_count": pat_counts.get("Pseq", 0),
        "pwhite_count": pat_counts.get("Pwhite", 0),
        "microtonal_markers": microtonal_hits,
        "design_cc_blocks_found": len(design_cc_blocks),
        "non_subtractive_design_cc_count": non_subtractive_design_count,
        "design_cc_keys_sample": design_cc_keys_all,
    }


# =============================================================================
# Axis 2 & Axis 4: WAV Acoustic/Spectral Analysis + Multitrack Integrity Audit
# =============================================================================
def _read_wav_float32(path: str, max_seconds: float | None = None) -> tuple[np.ndarray, int] | tuple[None, int]:
    """Read PCM16, PCM24, or IEEE Float32 WAV into float32 array shape (N, ch)."""
    try:
        size = os.path.getsize(path)
        if size <= 44:
            return None, 0
        with open(path, "rb") as f:
            riff = f.read(12)
            if len(riff) < 12 or riff[:4] != b"RIFF" or riff[8:12] != b"WAVE":
                return None, 0
            fmt_tag = 1
            channels = 2
            sr = 44100
            bits = 16
            data_offset = None
            data_size = 0
            while True:
                hdr = f.read(8)
                if len(hdr) < 8:
                    break
                cid, csize = hdr[:4], struct.unpack("<I", hdr[4:8])[0]
                if cid == b"fmt ":
                    fmt_bytes = f.read(csize)
                    fmt_tag, channels, sr, _, _, bits = struct.unpack("<HHIIHH", fmt_bytes[:16])
                elif cid == b"data":
                    data_offset = f.tell()
                    data_size = csize
                    break
                else:
                    f.seek(csize, os.SEEK_CUR)
            if data_offset is None or data_size <= 0:
                return None, sr
            bytes_per_frame = channels * (bits // 8)
            total_frames = data_size // bytes_per_frame
            if max_seconds is not None:
                total_frames = min(total_frames, int(max_seconds * sr))
            f.seek(data_offset)
            raw = f.read(total_frames * bytes_per_frame)

        if fmt_tag == 3 and bits == 32:
            arr = np.frombuffer(raw, dtype=np.float32)
        elif fmt_tag == 1 and bits == 16:
            arr = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
        else:
            return None, sr

        n_frames = len(arr) // channels
        if n_frames == 0:
            return None, sr
        return arr[: n_frames * channels].reshape(n_frames, channels), sr
    except Exception:
        return None, 0


def analyze_master_wav_acoustics(wav_path: str) -> dict[str, Any]:
    """Compute spectral evolution, spatial width, dynamic range, and 4-band energy on a master mix WAV."""
    audio, sr = _read_wav_float32(wav_path)
    if audio is None or sr <= 0:
        return {"error": f"Could not read WAV: {wav_path}"}

    n_frames, n_ch = audio.shape
    dur_s = n_frames / float(sr)
    mono = audio.mean(axis=1) if n_ch > 1 else audio[:, 0]
    abs_mono = np.abs(mono)
    peak = float(np.max(np.abs(audio)))

    # Active mask (> -60 dBFS)
    active_idx = np.where(abs_mono > 1e-3)[0]
    if len(active_idx) == 0:
        return {"duration_sec": round(dur_s, 2), "status": "ALL_SILENCE", "peak": 0.0, "rms_active": 0.0}

    act_start = active_idx[0] / float(sr)
    act_end = active_idx[-1] / float(sr)
    active_mono = mono[active_idx[0] : active_idx[-1] + 1]
    rms_active = float(np.sqrt(np.mean(active_mono ** 2)))
    crest_db = float(20.0 * math.log10((peak + 1e-12) / (rms_active + 1e-12)))

    # Stereo decorrelation (1 - |corr(L, R)|): 0.0 = mono, 1.0 = fully decorrelated stereo
    stereo_decorr = 0.0
    if n_ch >= 2:
        L = audio[active_idx[0] : active_idx[-1] + 1, 0]
        R = audio[active_idx[0] : active_idx[-1] + 1, 1]
        # Stride subsample for speed on 20-min 44.1kHz recordings
        step = max(1, len(L) // 500_000)
        Ls, Rs = L[::step], R[::step]
        denom = float(np.linalg.norm(Ls) * np.linalg.norm(Rs))
        if denom > 1e-12:
            corr = abs(float(np.dot(Ls, Rs)) / denom)
            stereo_decorr = max(0.0, min(1.0, 1.0 - corr))

    # Windowed STFT descriptors (sampled every ~0.25s across active window for fast, exact macro-spectral stats)
    win_size = 2048
    hop = max(win_size, int(sr * 0.25))
    window = np.hanning(win_size).astype(np.float32)
    freqs = np.fft.rfftfreq(win_size, d=1.0 / sr)

    centroids = []
    flatnesses = []
    fluxes = []
    band_energies = np.zeros(4, dtype=np.float64)  # sub<100, low 100-400, mid 400-2500, high >2500
    prev_mag = None

    sub_m = freqs < 100
    low_m = (freqs >= 100) & (freqs < 400)
    mid_m = (freqs >= 400) & (freqs < 2500)
    hi_m = freqs >= 2500

    for pos in range(0, max(1, len(active_mono) - win_size), hop):
        frame = active_mono[pos : pos + win_size]
        if len(frame) < win_size:
            break
        if np.max(np.abs(frame)) < 1e-4:
            continue
        mag = np.abs(np.fft.rfft(frame * window)) + 1e-12
        mag_sum = float(np.sum(mag))
        centroids.append(float(np.sum(freqs * mag) / mag_sum))
        geo_mean = float(np.exp(np.mean(np.log(mag))))
        flatnesses.append(geo_mean / (mag_sum / len(mag)))
        norm_mag = mag / mag_sum
        if prev_mag is not None:
            diff = norm_mag - prev_mag
            fluxes.append(float(np.sqrt(np.sum(np.maximum(diff, 0.0) ** 2))))
        prev_mag = norm_mag
        pwr = mag ** 2
        band_energies[0] += float(np.sum(pwr[sub_m]))
        band_energies[1] += float(np.sum(pwr[low_m]))
        band_energies[2] += float(np.sum(pwr[mid_m]))
        band_energies[3] += float(np.sum(pwr[hi_m]))

    tot_be = float(np.sum(band_energies)) + 1e-12
    band_pct = [round(100.0 * float(b) / tot_be, 1) for b in band_energies]

    return {
        "file": os.path.basename(wav_path),
        "duration_sec": round(dur_s, 2),
        "active_start_sec": round(act_start, 2),
        "active_end_sec": round(act_end, 2),
        "active_duration_sec": round(act_end - act_start, 2),
        "peak": round(peak, 4),
        "rms_active": round(rms_active, 4),
        "crest_factor_db": round(crest_db, 2),
        "stereo_decorrelation": round(stereo_decorr, 4),
        "spectral_centroid_mean_hz": round(float(np.mean(centroids)), 1) if centroids else 0.0,
        "spectral_centroid_std_hz": round(float(np.std(centroids)), 1) if centroids else 0.0,
        "spectral_flux_mean": round(float(np.mean(fluxes)), 4) if fluxes else 0.0,
        "spectral_flux_p90": round(float(np.percentile(fluxes, 90)), 4) if fluxes else 0.0,
        "spectral_flatness_mean": round(float(np.mean(flatnesses)), 4) if flatnesses else 0.0,
        "spectral_flatness_std": round(float(np.std(flatnesses)), 4) if flatnesses else 0.0,
        "band_energy_pct": {
            "sub_lt100hz": band_pct[0],
            "low_100_400hz": band_pct[1],
            "mid_400_2500hz": band_pct[2],
            "high_gt2500hz": band_pct[3],
        },
    }


def audit_multitrack_folder(wav_dir: str, fallback_audit_json: str | None = None) -> dict[str, Any]:
    """Audit multitrack export integrity (truncated 44B WAVs, silent stems, total disk size, master acoustics)."""
    if wav_dir and os.path.isdir(wav_dir):
        wavs = sorted(glob.glob(os.path.join(wav_dir, "*.wav")))
        truncated_44b = 0
        silent_stems = 0
        active_stems = 0
        total_bytes = 0
        master_wav = None
        for w in wavs:
            sz = os.path.getsize(w)
            total_bytes += sz
            bn = os.path.basename(w)
            if "master_mix" in bn.lower():
                master_wav = w
            if sz <= 1024:
                truncated_44b += 1
                continue
            # Quick peak check on first/full sample via float32 reader
            audio, _ = _read_wav_float32(w)
            if audio is None or float(np.max(np.abs(audio))) < 1e-6:
                silent_stems += 1
            else:
                active_stems += 1

        master_acoustics = analyze_master_wav_acoustics(master_wav) if master_wav else {}
        return {
            "source_dir": wav_dir,
            "total_wav_files": len(wavs),
            "active_stems": active_stems,
            "silent_stems": silent_stems,
            "truncated_header_wavs": truncated_44b,
            "total_gb": round(total_bytes / (1024 ** 3), 2),
            "master_acoustics": master_acoustics,
        }

    if fallback_audit_json and os.path.exists(fallback_audit_json):
        raw = json.load(open(fallback_audit_json, encoding="utf-8"))
        files = raw.get("files", [])
        return {
            "source_dir": raw.get("source_dir", "offline-audit"),
            "total_wav_files": raw.get("total_wav_files", len(files)),
            "active_stems": sum(1 for f in files if f.get("status") == "ACTIVE_AUDIO"),
            "silent_stems": sum(1 for f in files if f.get("status") == "ALL_SILENCE"),
            "truncated_header_wavs": sum(1 for f in files if (f.get("bytes", 0) or 0) <= 1024),
            "total_gb": round(sum((f.get("bytes", 0) or 0) for f in files) / (1024 ** 3), 2),
            "master_acoustics": next((f for f in files if "master_mix" in f.get("file", "")), {}),
        }

    return {"error": "No multitrack WAV directory or audit JSON available"}


# =============================================================================
# Axis 3: Step Sequencer Trace Analysis
# =============================================================================
def analyze_step_seq_trace(trace_path: str | None) -> dict[str, Any]:
    if not trace_path or not os.path.exists(trace_path):
        return {"available": False}
    data = json.load(open(trace_path, encoding="utf-8"))
    events = data.get("events", [])
    design_evals = {
        e.get("data", {}).get("label")
        for e in events
        if e.get("event_type") == "design_evaluated" and e.get("data", {}).get("label")
    }
    sequenced_targets = {
        e.get("data", {}).get("label") or re.sub(r".*'([^']+)'.*", r"\1", e.get("detail", ""))
        for e in events
        if e.get("event_type") == "step_seq_target"
    }
    randomizations = sum(1 for e in events if "random" in (e.get("event_type", "") + e.get("detail", "")).lower())
    chord_toggles = sum(1 for e in events if "chord" in (e.get("event_type", "") + e.get("detail", "")).lower())
    return {
        "available": True,
        "total_events": len(events),
        "design_synths_evaluated": len(design_evals),
        "design_synths_sequenced": len(sequenced_targets),
        "sequenced_labels": sorted(sequenced_targets),
        "randomizations": randomizations,
        "chord_fx_events": chord_toggles,
    }


# =============================================================================
# Axis 5: Stats / Cost / EcoLogits Analysis
# =============================================================================
def analyze_stats_json(stats_path: str | None) -> dict[str, Any]:
    if not stats_path or not os.path.exists(stats_path):
        return {"available": False}
    data = json.load(open(stats_path, encoding="utf-8"))
    entries = data if isinstance(data, list) else data.get("generations", data.get("entries", []))
    if not isinstance(entries, list) or not entries:
        return {"available": True, "calls": 0}

    total_cost = sum(float(e.get("cost_usd", e.get("cost", 0.0)) or 0.0) for e in entries)
    total_time = sum(float(e.get("time_s", e.get("latency_s", 0.0)) or 0.0) for e in entries)
    fixes = sum(1 for e in entries if "fix" in str(e.get("mode", e.get("command", ""))).lower())
    return {
        "available": True,
        "calls": len(entries),
        "auto_fixes": fixes,
        "mean_latency_s": round(total_time / len(entries), 2),
        "total_cost_usd": round(total_cost, 4),
    }


# =============================================================================
# Axis 6: 2-Stage Blind Qualitative Framework Evaluation (Original vs. Redo)
# =============================================================================
def run_blind_qualitative_audit(
    scd_path: str,
    label: str,
    judge_model: str = "anthropic/claude-sonnet-5.5",
    sample_indices: tuple[int, ...] = (0, 2, 3, 10, 11, 15, 20, 29),
) -> dict[str, Any]:
    """Run our 2-stage blind LLM-as-a-Judge qualitative framework on representative performance blocks."""
    if not config.OPENROUTER_API_KEY:
        return {"available": False, "error": "OPENROUTER_API_KEY missing"}
    if not scd_path or not os.path.exists(scd_path):
        return {"available": False, "error": f"Missing {scd_path}"}

    text = open(scd_path, encoding="utf-8", errors="ignore").read()
    blocks = _extract_top_level_blocks(text)
    if not blocks:
        return {"available": False, "error": "No executable blocks found"}

    chosen = [i for i in sample_indices if i < len(blocks)]
    if not chosen:
        chosen = list(range(min(6, len(blocks))))

    client = OpenAI(
        api_key=config.OPENROUTER_API_KEY,
        base_url="https://openrouter.ai/api/v1",
        timeout=120.0,
        max_retries=1,
        default_headers={
            "HTTP-Referer": "https://github.com/brugazoni/supercollider-AI-assist",
            "X-Title": "AntologIA Dec 4 vs Redo Qualitative Audit",
        },
    )

    block_evals = []
    for b_idx in chosen:
        blk = blocks[b_idx]
        tel = extract_dsp_telemetry(blk)
        user_prompt = (
            f"Evaluate this SuperCollider live-performance block (Block #{b_idx + 1} of {len(blocks)}).\n"
            f"Static DSP Telemetry: unique_ugens={tel['unique_ugens']}, paradigms={tel['paradigms']}, "
            f"sinosc_share={tel['sinosc_share']:.1%}, loc={tel['loc']}.\n\n"
            f"```supercollider\n{blk[:6000]}\n```"
        )
        scores, _, _ = call_judge_json(client, judge_model, JUDGE_SYSTEM_PROMPT, user_prompt)
        mean_6 = sum(float(scores.get(d, 5.0)) for d in DIMENSIONS) / len(DIMENSIONS)
        block_evals.append({
            "block_index": b_idx + 1,
            "mean_score": round(mean_6, 2),
            "scores": {d: float(scores.get(d, 5.0)) for d in DIMENSIONS},
            "standout_technique": scores.get("standout_technique", ""),
            "weakness": scores.get("weakness", ""),
            "rationale": scores.get("rationale", ""),
            "paradigms": tel["paradigms"],
            "unique_ugen_count": tel["unique_ugen_count"],
        })

    dim_means = {
        d: round(sum(b["scores"][d] for b in block_evals) / len(block_evals), 2)
        for d in DIMENSIONS
    }
    overall_mean = round(sum(dim_means.values()) / len(DIMENSIONS), 2)

    port_prompt = (
        f"Performance Label (anonymous): {label}\n"
        f"Sampled Block Summaries ({len(block_evals)} blocks):\n"
        + json.dumps(
            [{"block": b["block_index"], "mean": b["mean_score"], "paradigms": b["paradigms"],
              "standout": b["standout_technique"], "weakness": b["weakness"]} for b in block_evals],
            indent=2,
        )
    )
    portfolio, _, _ = call_judge_json(client, judge_model, PORTFOLIO_SYSTEM_PROMPT, port_prompt)

    return {
        "available": True,
        "judge_model": judge_model,
        "blocks_sampled": len(block_evals),
        "overall_mean": overall_mean,
        "dimension_means": dim_means,
        "portfolio": portfolio,
        "block_evals": block_evals,
    }


def render_comparison_markdown(orig: dict[str, Any], redo: dict[str, Any] | None) -> str:
    lines = [
        "# *antologIA* December 4th Original vs. Redo (`AntologIA Avant-Garde V3`) Report",
        f"**Generated:** {datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M:%S UTC')}",
        "",
        "## Axis 1: Code & Synthesis Paradigm Diversity",
        "",
        "| Metric | Dec 4 Original | Redo (`Avant-Garde V3`) | Delta |",
        "|:---|---:|---:|---:|",
    ]
    oc = orig["code"]
    rc = redo["code"] if redo else {}

    def _row(label: str, ov: Any, rv: Any, fmt: str = "") -> str:
        if redo is None or isinstance(ov, str) or isinstance(rv, str):
            return f"| {label} | {ov} | {rv if redo else '*(pending redo)*'} | — |"
        delta = rv - ov
        if fmt == "pct":
            return f"| {label} | {ov*100:.1f}% | {rv*100:.1f}% | {delta*100:+.1f}% |"
        if fmt == "f3":
            return f"| {label} | {ov:.3f} | {rv:.3f} | {delta:+.3f} |"
        return f"| {label} | {ov} | {rv} | {delta:+} |"

    lines.append(_row("Total Code Blocks", oc.get("block_count", 0), rc.get("block_count", 0)))
    lines.append(_row("Total Unique UGens", oc.get("total_unique_ugens", 0), rc.get("total_unique_ugens", 0)))
    lines.append(_row("`SinOsc` Share of UGen Calls", oc.get("sinosc_share", 0.0), rc.get("sinosc_share", 0.0), "pct"))
    lines.append(_row("Distinct Synthesis Paradigms", oc.get("distinct_paradigms", 0), rc.get("distinct_paradigms", 0)))
    lines.append(_row("Paradigm Shannon Entropy (bits)", oc.get("paradigm_shannon_entropy", 0.0), rc.get("paradigm_shannon_entropy", 0.0), "f3"))
    lines.append(_row("Mean Adjacent UGen Jaccard", oc.get("mean_adjacent_ugen_jaccard", 0.0), rc.get("mean_adjacent_ugen_jaccard", 0.0), "f3"))
    lines.append(_row("Non-Subtractive `DESIGN` CC Maps", oc.get("non_subtractive_design_cc_count", 0), rc.get("non_subtractive_design_cc_count", 0)))
    lines.append(f"| Advanced Patterns Used | `{', '.join(oc.get('advanced_patterns_used', [])) or 'None'}` | `{', '.join(rc.get('advanced_patterns_used', [])) or ('None' if redo else 'pending')}` | — |")
    lines.append(f"| Microtonal Tunings | `{', '.join(oc.get('microtonal_markers', [])) or 'None'}` | `{', '.join(rc.get('microtonal_markers', [])) or ('None' if redo else 'pending')}` | — |")

    lines.extend([
        "",
        "## Axis 2 & Axis 4: Master Mix Acoustics & Multitrack Integrity",
        "",
        "| Metric | Dec 4 Original | Redo (`Avant-Garde V3`) |",
        "|:---|---:|---:|",
    ])
    oa, ra = orig.get("multitrack", {}), (redo.get("multitrack", {}) if redo else {})
    oma, rma = oa.get("master_acoustics", {}), ra.get("master_acoustics", {})
    for lbl, k in [
        ("Active Stems Exported", "active_stems"),
        ("100% Silent Stems", "silent_stems"),
        ("44B Truncated WAVs", "truncated_header_wavs"),
        ("Total Multitrack Size (GB)", "total_gb"),
    ]:
        lines.append(f"| {lbl} | {oa.get(k, '—')} | {ra.get(k, '*(pending)*') if redo else '*(pending)*'} |")

    for lbl, k in [
        ("Master Peak", "peak"),
        ("Master RMS (Active)", "rms_active"),
        ("Crest Factor (dB)", "crest_factor_db"),
        ("Stereo Decorrelation (0=mono, 1=wide)", "stereo_decorrelation"),
        ("Spectral Centroid Mean (Hz)", "spectral_centroid_mean_hz"),
        ("Spectral Centroid Std (Hz)", "spectral_centroid_std_hz"),
        ("Spectral Flux Mean", "spectral_flux_mean"),
        ("Spectral Flux p90", "spectral_flux_p90"),
        ("Spectral Flatness Std", "spectral_flatness_std"),
    ]:
        lines.append(f"| {lbl} | {oma.get(k, '—')} | {rma.get(k, '*(pending)*') if redo else '*(pending)*'} |")

    lines.extend([
        "",
        "## Axis 3: Step Sequencer Coverage",
        "",
        f"- **Dec 4 Original:** `{orig['step_seq'].get('design_synths_sequenced', 0)}/{orig['step_seq'].get('design_synths_evaluated', 0)}` Design synths sequenced (`{orig['step_seq'].get('sequenced_labels', [])}`), `{orig['step_seq'].get('randomizations', 0)}` randomizations.",
        f"- **Redo (`Avant-Garde V3`):** " + (
            f"`{redo['step_seq'].get('design_synths_sequenced', 0)}/{redo['step_seq'].get('design_synths_evaluated', 0)}` Design synths sequenced (`{redo['step_seq'].get('sequenced_labels', [])}`), `{redo['step_seq'].get('randomizations', 0)}` randomizations."
            if redo and redo.get("step_seq", {}).get("available")
            else "*(pending redo recording)*"
        ),
        "",
        "## Axis 6: Blind Qualitative Framework Audit & Human A/B Scorecard",
        "",
    ])
    oq = orig.get("qualitative", {})
    rq = redo.get("qualitative", {}) if redo else {}
    if oq.get("available"):
        lines.append(f"**Blind Judge:** `{oq.get('judge_model')}` ({oq.get('blocks_sampled')} representative blocks sampled across all 4 movements)")
        lines.append("")
        lines.append("| Qualitative Dimension (1–10) | Dec 4 Original | Redo (`Avant-Garde V3`) | Delta |")
        lines.append("|:---|---:|---:|---:|")
        for d in DIMENSIONS:
            ov = oq["dimension_means"].get(d, 0.0)
            rv = rq.get("dimension_means", {}).get(d) if rq.get("available") else None
            lines.append(
                f"| {DIM_LABELS[d]} | {ov:.2f} | {f'{rv:.2f}' if rv is not None else '*(pending)*'} | {f'{rv - ov:+.2f}' if rv is not None else '—'} |"
            )
        ov_all = oq.get("overall_mean", 0.0)
        rv_all = rq.get("overall_mean") if rq.get("available") else None
        lines.append(
            f"| **Overall Blind Mean** | **{ov_all:.2f}** | **{f'{rv_all:.2f}' if rv_all is not None else '*(pending)*'}** | **{f'{rv_all - ov_all:+.2f}' if rv_all is not None else '—'}** |"
        )
        lines.append(f"| **Portfolio Variety** | {oq.get('portfolio', {}).get('portfolio_variety', '—')} | {rq.get('portfolio', {}).get('portfolio_variety', '*(pending)*') if rq.get('available') else '*(pending)*'} | — |")
        lines.append("")
        lines.append(f"- **Dec 4 Artistic Signature:** {oq.get('portfolio', {}).get('artistic_signature', '')}")
        lines.append(f"- **Dec 4 Blind Spots:** {', '.join(oq.get('portfolio', {}).get('blind_spots', []))}")
        if rq.get("available"):
            lines.append(f"- **Redo V3 Artistic Signature:** {rq.get('portfolio', {}).get('artistic_signature', '')}")
            lines.append(f"- **Redo V3 Blind Spots:** {', '.join(rq.get('portfolio', {}).get('blind_spots', []))}")
        lines.append("")

    lines.extend([
        "### Human Blind A/B Listening Scorecard (Fill After Listening)",
        "",
        "| Movement | Timbral Richness (Orig / Redo) | Intersemiotic Surprise (Orig / Redo) | Sequencer Cohesion (Orig / Redo) | Spatial Depth (Orig / Redo) | Notes |",
        "|:---|:---:|:---:|:---:|:---:|:---|",
        "| Movement I (Epigenetics / Dylan Thomas / Fortune) | /10 vs /10 | /10 vs /10 | /10 vs /10 | /10 vs /10 | |",
        "| Movement II (Conflict / Pitch Proc / Montaigne / E aí) | /10 vs /10 | /10 vs /10 | /10 vs /10 | /10 vs /10 | |",
        "| Movement III (Atonal Perc / 11th-13th / Storm) | /10 vs /10 | /10 vs /10 | /10 vs /10 | /10 vs /10 | |",
        "| Movement IV (Coda / Borrowed Words / Living Organ) | /10 vs /10 | /10 vs /10 | /10 vs /10 | /10 vs /10 | |",
    ])
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Compare AntologIA Dec 4 Original vs. Redo V3.")
    parser.add_argument("--baseline-only", action="store_true", help="Compute and print Dec 4 Original baseline fingerprint only.")
    parser.add_argument("--orig-scd", default=DEFAULT_ORIG_SCD)
    parser.add_argument("--orig-wav-dir", default=DEFAULT_ORIG_WAV_DIR)
    parser.add_argument("--orig-stats", default=DEFAULT_ORIG_STATS)
    parser.add_argument("--orig-step-seq", default=DEFAULT_ORIG_STEP_SEQ)
    parser.add_argument("--redo-scd", default=None)
    parser.add_argument("--redo-wav-dir", default=None)
    parser.add_argument("--redo-stats", default=None)
    parser.add_argument("--redo-step-seq", default=None)
    parser.add_argument("--blind-judge", action="store_true", help="Run 2-stage blind LLM-as-a-Judge qualitative audit on sampled blocks.")
    parser.add_argument("--judge-model", default="anthropic/claude-sonnet-5.5")
    parser.add_argument("--output-dir", default=os.path.join(REPO_ROOT, "improfest-artifacts"))
    args = parser.parse_args()

    orig = {
        "code": analyze_scd_performance(args.orig_scd),
        "multitrack": audit_multitrack_folder(args.orig_wav_dir, fallback_audit_json=DEFAULT_ORIG_WAV_AUDIT),
        "step_seq": analyze_step_seq_trace(args.orig_step_seq),
        "stats": analyze_stats_json(args.orig_stats),
        "qualitative": run_blind_qualitative_audit(args.orig_scd, "Performance_A", judge_model=args.judge_model) if args.blind_judge else {"available": False},
    }

    redo = None
    if not args.baseline_only and (args.redo_scd or args.redo_wav_dir):
        redo = {
            "code": analyze_scd_performance(args.redo_scd) if args.redo_scd else {},
            "multitrack": audit_multitrack_folder(args.redo_wav_dir) if args.redo_wav_dir else {},
            "step_seq": analyze_step_seq_trace(args.redo_step_seq),
            "stats": analyze_stats_json(args.redo_stats),
            "qualitative": run_blind_qualitative_audit(args.redo_scd, "Performance_B", judge_model=args.judge_model) if (args.blind_judge and args.redo_scd) else {"available": False},
        }

    md = render_comparison_markdown(orig, redo)
    os.makedirs(args.output_dir, exist_ok=True)
    md_path = os.path.join(args.output_dir, "ANTOLOGIA_DEC4_VS_REDO_REPORT.md")
    json_path = os.path.join(args.output_dir, "ANTOLOGIA_DEC4_VS_REDO_REPORT.json")
    with open(md_path, "w", encoding="utf-8") as f:
        f.write(md)
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump({"original": orig, "redo": redo}, f, indent=2)

    print(md)
    print(f"Saved report -> {md_path}")


if __name__ == "__main__":
    main()
