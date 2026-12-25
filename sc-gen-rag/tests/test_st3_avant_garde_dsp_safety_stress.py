#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ST-3: Avant-Garde DSP Safety, Vanilla-UGen Compliance & sclang Compilation Stress Test.

Verifies all 10 curated avant-garde SuperCollider knowledge-base modules:
  - ndef-stochastic-gendyn.scd
  - ndef-chaos-nonlinear.scd
  - ndef-ecosystemic-feedback.scd
  - ndef-spectral-fft.scd
  - ndef-microsound-pulsar.scd
  - ndef-demand-microseq.scd
  - ndef-physical-waveguide.scd
  - ndef-waveshaping-phase.scd
  - patterns-avant-garde.scd
  - fx-nonstandard-spatial.scd
"""

from __future__ import annotations

import os
import re
import sys

import pytest

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

from code_validator import validate_and_fix
from test_xappend_lean_stress import SclangParallelValidator

AVANT_GARDE_KB_FILES = [
    "ndef-stochastic-gendyn.scd",
    "ndef-chaos-nonlinear.scd",
    "ndef-ecosystemic-feedback.scd",
    "ndef-spectral-fft.scd",
    "ndef-microsound-pulsar.scd",
    "ndef-demand-microseq.scd",
    "ndef-physical-waveguide.scd",
    "ndef-waveshaping-phase.scd",
    "patterns-avant-garde.scd",
    "fx-nonstandard-spatial.scd",
]

FORBIDDEN_SC3_PLUGINS = {
    "Decimator", "SmoothDecimator", "Disintegrator", "CrossoverDistortion",
    "WaveLoss", "BMoog", "DFM1", "SVF", "RLPFD", "MoogLadder", "Greyhole",
    "JPverb", "NHHall", "MdaPiano", "MembraneCircle", "VOSIM", "SinGrain",
    "FMGrain", "BufGrain", "MonoGrain", "DPW4Saw",
}


def _extract_top_level_blocks(text: str) -> list[str]:
    """Extract balanced top-level (...) SuperCollider blocks from a .scd file."""
    blocks: list[str] = []
    i = 0
    n = len(text)
    in_line = False
    in_block = False
    in_str = False
    str_ch = ""

    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_line:
            if c == "\n":
                in_line = False
            i += 1
            continue
        if in_block:
            if c == "*" and nxt == "/":
                in_block = False
                i += 2
                continue
            i += 1
            continue
        if in_str:
            if c == "\\" and i + 1 < n:
                i += 2
                continue
            if c == str_ch:
                in_str = False
            i += 1
            continue
        if c == "/" and nxt == "/":
            in_line = True
            i += 2
            continue
        if c == "/" and nxt == "*":
            in_block = True
            i += 2
            continue
        if c in ('"', "'"):
            in_str = True
            str_ch = c
            i += 1
            continue
        if c == "(":
            start = i
            depth = 0
            j = i
            j_line = j_blk = j_str = False
            j_sch = ""
            while j < n:
                ch = text[j]
                jnxt = text[j + 1] if j + 1 < n else ""
                if j_line:
                    if ch == "\n":
                        j_line = False
                    j += 1
                    continue
                if j_blk:
                    if ch == "*" and jnxt == "/":
                        j_blk = False
                        j += 2
                        continue
                    j += 1
                    continue
                if j_str:
                    if ch == "\\" and j + 1 < n:
                        j += 2
                        continue
                    if ch == j_sch:
                        j_str = False
                    j += 1
                    continue
                if ch == "/" and jnxt == "/":
                    j_line = True
                    j += 2
                    continue
                if ch == "/" and jnxt == "*":
                    j_blk = True
                    j += 2
                    continue
                if ch in ('"', "'"):
                    j_str = True
                    j_sch = ch
                    j += 1
                    continue
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        blocks.append(text[start : j + 1])
                        i = j + 1
                        break
                j += 1
            else:
                break
            continue
        i += 1
    return blocks


def test_st3_avant_garde_kb_static_safety_and_diversity():
    kb_dir = os.path.join(SC_GEN_RAG_DIR, "knowledge_base")
    all_ugens: set[str] = set()
    total_blocks = 0

    for fname in AVANT_GARDE_KB_FILES:
        fpath = os.path.join(kb_dir, fname)
        assert os.path.exists(fpath), f"Missing avant-garde KB module: {fname}"
        text = open(fpath, encoding="utf-8").read()
        blocks = _extract_top_level_blocks(text)
        assert len(blocks) >= 2, f"{fname} should contain at least 2 executable blocks"
        total_blocks += len(blocks)

        ugens = set(re.findall(r"\b([A-Z][A-Za-z0-9_]+)\.(?:ar|kr|ir)\b", text))
        all_ugens.update(ugens)

        forbidden_hits = ugens & FORBIDDEN_SC3_PLUGINS
        assert not forbidden_hits, f"{fname} uses forbidden sc3-plugins UGens: {forbidden_hits}"

        for idx, blk in enumerate(blocks, 1):
            assert "Limiter.ar" in blk, f"{fname} block #{idx} missing Limiter.ar safety guard"
            assert "LeakDC.ar" in blk, f"{fname} block #{idx} missing LeakDC.ar DC blocker"
            assert "doneAction: 2" not in blk, f"{fname} block #{idx} must not use doneAction: 2 inside Ndef"
            fixed_blk, fixes_applied = validate_and_fix(blk)
            assert fixed_blk.strip(), f"{fname} block #{idx} became empty after validate_and_fix"

    # Verify genuine UGen breadth across the 10 avant-garde modules
    expected_signature_ugens = {
        "Gendy1", "Gendy2", "Gendy3",
        "LorenzL", "HenonL", "LatoocarfianL", "FBSineL", "Crackle",
        "LocalIn", "LocalOut", "Amplitude", "ZeroCrossing",
        "FFT", "IFFT", "PV_BinScramble", "PV_ConformalMap", "PV_MagFreeze",
        "GrainFM", "GrainSin", "Formant", "Blip",
        "Demand", "Duty", "TDuty",
        "Spring", "TBall", "DynKlank",
        "SinOscFB", "PMOsc", "Fold", "MantissaMask", "FreqShift",
        "Rotate2", "BAllPass", "PitchShift",
    }
    missing = expected_signature_ugens - all_ugens
    # PV_* and Demand/D* UGens don't always have .ar/.kr, check raw text across all files
    combined_text = "\n".join(open(os.path.join(kb_dir, f), encoding="utf-8").read() for f in AVANT_GARDE_KB_FILES)
    truly_missing = {u for u in missing if not re.search(rf"\b{u}\b", combined_text)}
    assert not truly_missing, f"Missing expected avant-garde UGens in KB: {truly_missing}"
    assert total_blocks >= 22, f"Expected >=22 executable avant-garde blocks, got {total_blocks}"


def test_st3_avant_garde_kb_sclang_compilation():
    """Compile every single block in all 10 avant-garde KB modules through real sclang.exe."""
    kb_dir = os.path.join(SC_GEN_RAG_DIR, "knowledge_base")
    validator = SclangParallelValidator()
    if not validator.start():
        pytest.skip("sclang.exe not available in this environment")

    failures = []
    compiled_count = 0
    try:
        for fname in AVANT_GARDE_KB_FILES:
            text = open(os.path.join(kb_dir, fname), encoding="utf-8").read()
            blocks = _extract_top_level_blocks(text)
            for idx, blk in enumerate(blocks, 1):
                # Compile-only check (parse & compile function without requiring booted audio driver)
                wrapped = "{\n" + blk + "\n}"
                res = validator.validate_code(wrapped, timeout=15.0)
                ok, err = res[0], res[1]
                compiled_count += 1
                if not ok:
                    failures.append(f"{fname} block #{idx}: {err}")
    finally:
        validator.stop()

    assert compiled_count >= 22
    assert not failures, "sclang compilation failures:\n" + "\n".join(failures)
