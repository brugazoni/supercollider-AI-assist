#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Tokencollider Sonic Quality, Intersemiotic Depth & Anti-Collapse Stress Test Suite
(ST-1, ST-2, ST-4, ST-5 + Optional Live LLM Ablation Benchmark).

Run deterministic suite via pytest:
  pytest tests/test_tokencollider_sonic_quality_stress.py -v

Run live OpenRouter ZDR ablation benchmark (4 AntologIA prompts across APPEND/DESIGN/GENERATE):
  python tests/test_tokencollider_sonic_quality_stress.py --live-ablation
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time

import pytest

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

import config
import rag_engine
import sc_state_parser
from code_validator import normalize_for_xappend, validate_and_fix
from evaluate_qualitative_benchmark import (
    compute_session_diversity_metrics,
    extract_dsp_telemetry,
)
from test_xappend_lean_stress import SclangParallelValidator


ANTOLOGIA_INTERSEMIOTIC_PROMPTS = [
    "Os relogios epigeneticos funcionam analisando marcas de metilacao no DNA.",
    "Manha de quarta-feira, guache e acrilico sobre tela.",
    "Pasta de castanha de caju fermentada, 200g de castanha crua demolhada.",
    "A boa fortuna e o infortunio, o arrependimento e a humilhacao surgem do movimento.",
    "Mas contra quem? Contra qualquer pessoa, qualquer guerra, externa ou interna.",
    "Da crueldade, parece-me que a virtude e coisa diferente e mais nobre.",
    "Entre as peonias, um jarro de vinho. Eu bebo, vejo, bebo ate o vermelho.",
    "Na velha torre cinza, uma guarita e a sentinela de escarlate maneja o fuzil.",
    "Todas as camadas em nuvem.",
    "Percussao atonal.",
    "Minha incerteza e meu senso de dever sao igualmente grandes.",
    "E ai.",
]


# =============================================================================
# ST-1: Divergent RAG & Intersemiotic Query Expansion (Zero Failsafe Collapse)
# =============================================================================
def test_st1_divergent_rag_quarantines_failsafes_and_surfaces_avant_garde_paradigms():
    """Verify creative RAG returns 0% failsafe-*.scd chunks and surfaces >=6 avant-garde modules."""
    prev_cwd = os.getcwd()
    os.chdir(SC_GEN_RAG_DIR)
    try:
        surfaced_files: set[str] = set()
        oblique_hits = 0
        for prompt in ANTOLOGIA_INTERSEMIOTIC_PROMPTS:
            ctx = rag_engine.query_index(prompt)
            assert "Retrieval Error" not in ctx, f"RAG error on prompt '{prompt}': {ctx}"
            # Strict quarantine: zero failsafe-*.scd chunks in creative RAG
            for fs in ("failsafe-append.scd", "failsafe-compose.scd", "failsafe-design.scd", "failsafe-generate.scd"):
                assert fs not in ctx, f"Recursive RAG collapse! Creative RAG leaked {fs} on '{prompt}'"
            if "OBLIQUE PARADIGM" in ctx:
                oblique_hits += 1
            for m in re.finditer(r"knowledge-base:\s*([a-zA-Z0-9_.\-]+\.scd)", ctx):
                surfaced_files.add(m.group(1))

        avant_hits = surfaced_files & set(rag_engine.AVANT_GARDE_PARADIGM_FILES)
        assert oblique_hits >= 10, f"Expected Oblique Paradigm injection on >=10/12 prompts, got {oblique_hits}"
        assert len(avant_hits) >= 6, (
            f"Expected >=6 distinct avant-garde KB modules surfaced across 12 AntologIA prompts, "
            f"got {len(avant_hits)}: {sorted(avant_hits)}"
        )
    finally:
        os.chdir(prev_cwd)


# =============================================================================
# ST-2: Timbral Anti-Repetition State Ledger & Session Diversity Metrics
# =============================================================================
def test_st2_timbral_state_ledger_and_anti_collapse_metrics():
    """Verify sc_state_parser tracks paradigms/overused UGens and evaluator separates collapsed vs diverse arcs."""
    # 1. Simulate a homogenized Dec-4-like arc (SinOsc + RLPF + Pseq)
    homogenized_blocks = [
        """(
        Ndef(\\layer1, { |freq=220, cutoff=1200, amp=0.2, t_trig=1|
            var sig = RLPF.ar(SinOsc.ar(freq), cutoff, 0.3) * EnvGen.kr(Env.perc(0.01, 0.4), t_trig);
            Limiter.ar(LeakDC.ar(Pan2.ar(sig, 0) * amp), 0.78, 0.01);
        }).play;
        Pbindef(\\layer1Seq, \\dur, Pseq([0.5, 0.25], inf), \\freq, Pwhite(200, 400, inf), \\t_trig, 1);
        Ndef(\\layer1)[1] = \\set -> Pbindef(\\layer1Seq);
        )""",
        """(
        Ndef(\\layer2, { |freq=330, cutoff=1600, amp=0.2, t_trig=1|
            var sig = RLPF.ar(SinOsc.ar(freq), cutoff, 0.4) * EnvGen.kr(Env.perc(0.01, 0.5), t_trig);
            Limiter.ar(LeakDC.ar(Pan2.ar(sig, 0) * amp), 0.78, 0.01);
        }).play;
        Pbindef(\\layer2Seq, \\dur, Pseq([0.25, 0.5], inf), \\freq, Pwhite(300, 600, inf), \\t_trig, 1);
        Ndef(\\layer2)[1] = \\set -> Pbindef(\\layer2Seq);
        )""",
        """(
        Ndef(\\layer3, { |freq=440, cutoff=2000, amp=0.2, t_trig=1|
            var sig = RLPF.ar(SinOsc.ar(freq), cutoff, 0.25) * EnvGen.kr(Env.perc(0.02, 0.6), t_trig);
            Limiter.ar(LeakDC.ar(Pan2.ar(sig, 0) * amp), 0.78, 0.01);
        }).play;
        Pbindef(\\layer3Seq, \\dur, Pseq([0.5, 0.5], inf), \\freq, Pwhite(400, 800, inf), \\t_trig, 1);
        Ndef(\\layer3)[1] = \\set -> Pbindef(\\layer3Seq);
        )""",
    ]

    state = "(Empty)"
    for blk in homogenized_blocks:
        state = sc_state_parser.update_composition_state(state, blk)

    llm_state = sc_state_parser.format_state_for_llm(state)
    assert "Active Synthesis Paradigms:" in llm_state
    assert "subtractive_basic" in llm_state
    assert "AVOID REPEATING (overused this session):" in llm_state
    assert "SinOsc" in llm_state and "RLPF" in llm_state

    # Clear all layers ("Obrigado.") -> ledger resets cleanly
    cleared = sc_state_parser.update_composition_state(
        state,
        "( Pbindef(\\layer1Seq).stop; Pbindef(\\layer2Seq).stop; Pbindef(\\layer3Seq).stop; "
        "Ndef(\\layer1).clear(4); Ndef(\\layer2).clear(4); Ndef(\\layer3).clear(4); )",
    )
    assert sc_state_parser.format_state_for_llm(cleared) == "(Empty)"

    # 2. Compare diversity metrics: Dec-4 homogenized vs 6-paradigm avant-garde arc
    kb_dir = os.path.join(SC_GEN_RAG_DIR, "knowledge_base")
    avant_blocks = [
        open(os.path.join(kb_dir, fn), encoding="utf-8").read()
        for fn in (
            "ndef-stochastic-gendyn.scd",
            "ndef-chaos-nonlinear.scd",
            "ndef-ecosystemic-feedback.scd",
            "ndef-spectral-fft.scd",
            "ndef-microsound-pulsar.scd",
            "ndef-physical-waveguide.scd",
        )
    ]

    homog_metrics = compute_session_diversity_metrics(homogenized_blocks)
    avant_metrics = compute_session_diversity_metrics(avant_blocks)

    assert homog_metrics["paradigm_shannon_entropy"] < 0.5
    assert homog_metrics["mean_adjacent_ugen_jaccard"] > 0.9
    assert avant_metrics["paradigm_shannon_entropy"] >= 2.3
    assert avant_metrics["mean_adjacent_ugen_jaccard"] < 0.35
    assert avant_metrics["mean_sinosc_share"] < 0.05


# =============================================================================
# ST-4: System Prompt Intersemiotic Refactor & Calibrated Preset Contract
# =============================================================================
def test_st4_intersemiotic_prompts_and_calibrated_presets():
    """Verify all 4 X-Append system prompts and openrouter_slots.json presets meet V3 spec."""
    prompt_files = [
        "system_messages/append/system-instruction-incremental-v3.md",
        "system_messages/xappend_lean/generate-lean-v1.md",
        "system_messages/xappend_lean/compose-lean-v1.md",
        "system_messages/xappend_lean/design-lean-v1.md",
    ]
    for rel in prompt_files:
        txt = open(os.path.join(SC_GEN_RAG_DIR, rel), encoding="utf-8").read()
        assert "Gendy1" in txt and "LorenzL" in txt and "PV_BinScramble" in txt, (
            f"{rel} missing expanded avant-garde vanilla SC palette"
        )
        assert "Indexical" in txt or "Polysemic" in txt, (
            f"{rel} missing Peircean intersemiotic translation directive"
        )
        assert "<!-- LEAN_IMPROVEMENTS_START -->" in txt and "<!-- LEAN_IMPROVEMENTS_END -->" in txt, (
            f"{rel} lost LEAN_IMPROVEMENTS markers"
        )
        # Ensure hardcoded C-major pentatonic Saw template is gone
        assert "261.63, 293.66, 329.63, 392.0" not in txt, (
            f"{rel} still contains hardcoded C-major pentatonic anchor"
        )

    slots = json.load(open(os.path.join(SC_GEN_RAG_DIR, "openrouter_slots.json"), encoding="utf-8"))
    preset_names = {p["name"]: p for p in slots.get("x_append_presets", [])}
    assert "AntologIA Avant-Garde V3" in preset_names
    assert "Max-Audacity (Studio)" in preset_names
    assert preset_names["AntologIA Avant-Garde V3"]["lean_prompt"] is True
    assert preset_names["AntologIA Avant-Garde V3"]["use_kb"] is True
    assert preset_names["Max-Audacity (Studio)"]["modes"]["compose"]["better_model"] == "google/gemini-4-carbon"


# =============================================================================
# ST-5: Non-Subtractive DESIGN Mode Playability & sclang Compilation Contract
# =============================================================================
def test_st5_non_subtractive_design_synth_compiles_and_tracks_dynamic_ccs():
    """Verify a non-subtractive dual-paradigm DESIGN synth (Gendy3+Fold / TBall+DynKlank) compiles cleanly."""
    design_code = r"""
    // Paradigms: Zone 1 = Stochastic Gendy3 + West-Coast Fold; Zone 2 = Physical TBall + Inharmonic DynKlank
    (
    ~epigeneticForge = Event.new;
    ~epigeneticForge[\cc] = (
        vol1: 7, gendySpread: 74, foldAmt: 75, pan1: 10,
        vol2: 20, modalStiff: 21, bounceGrav: 22, pan2: 23,
        fxMix: 91, fxDecay: 92
    );
    MIDIClient.init;
    MIDIIn.connectAll;
    ~myUid = nil;
    s.waitForBoot({
        ~epigeneticForge[\ccVals] = (
            vol1: 0.38, gendySpread: 0.35, foldAmt: 2.2, pan1: 0.0, min1: 24, max1: 84,
            vol2: 0.34, modalStiff: 1.58, bounceGrav: 0.45, pan2: 0.0, min2: 36, max2: 96,
            fxMix: 0.32, fxDecay: 2.6
        );
        ~epigeneticForge[\buses] = IdentityDictionary.new;
        ~epigeneticForge[\ccVals].keysValuesDo { |k, v| ~epigeneticForge[\buses][k] = Bus.control(s, 1).set(v); };
        ~epigeneticForge[\masterBus] = Bus.audio(s, 2);
        ~epigeneticForge[\synthGroup] = Group.new(s);
        ~epigeneticForge[\fxGroup] = Group.after(~epigeneticForge[\synthGroup]);

        SynthDef(\epigeneticForgeV1, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, gendySpread=0.35, foldAmt=2.2, pan=0.0|
            var env, g, folded, sig;
            env = EnvGen.kr(Env.adsr(0.02, 0.2, 0.75, 0.5), gate, doneAction: 2);
            g = Gendy3.ar(1, 2, 0.5, 0.5, freq.clip(30, 3000), gendySpread.clip(0.05, 0.9), gendySpread.clip(0.05, 0.9), 8);
            folded = Fold.ar(g * foldAmt.clip(0.8, 5.0), -0.85, 0.85) * 0.55;
            sig = Pan2.ar(Sanitize.ar(folded), pan) * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
            Out.ar(out, LeakDC.ar(sig));
        }).add;

        SynthDef(\epigeneticForgeV2, { |out=0, freq=220, gate=1, vel=0.7, vol=0.34, modalStiff=1.58, bounceGrav=0.45, pan=0.0|
            var env, exc, modes, sig;
            env = EnvGen.kr(Env.adsr(0.005, 0.3, 0.5, 0.8), gate, doneAction: 2);
            exc = TBall.ar(K2A.ar(Impulse.kr(bounceGrav.linexp(0.05, 2.0, 1.5, 12.0))), bounceGrav.clip(0.05, 3.0), 0.04, 0.005);
            modes = DynKlank.ar(Ref([[1.0, modalStiff.clip(1.1, 3.2), 2.71, 4.13] * freq.clip(45, 2200), [0.35, 0.25, 0.18, 0.12], [0.7, 0.5, 0.35, 0.2]]), exc) * 0.45;
            sig = Pan2.ar(Sanitize.ar(modes).tanh, pan) * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
            Out.ar(out, LeakDC.ar(sig));
        }).add;

        SynthDef(\epigeneticForgeMasterFx, { |inBus=0, out=0, fxMix=0.32, fxDecay=2.6|
            var dry, fb, wet, rot, sig;
            dry = In.ar(inBus, 2);
            fb = Sanitize.ar(LocalIn.ar(2));
            wet = DelayC.ar(dry + (fb * fxDecay.linlin(0.2, 6.0, 0.25, 0.72)), 0.4, [0.11, 0.17]);
            wet = [FreqShift.ar(wet[0], 4.5), FreqShift.ar(wet[1], -3.7)];
            rot = Rotate2.ar(wet[0], wet[1], LFSaw.kr(0.11).range(0, 2));
            LocalOut.ar(LeakDC.ar(LPF.ar(rot, 6500).tanh));
            sig = XFade2.ar(dry, rot, fxMix.linlin(0, 1, -1, 1));
            sig = LeakDC.ar(Sanitize.ar(sig));
            sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
            sig = (sig * 1.15).tanh;
            Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
        }).add;

        s.sync;
        ~epigeneticForge[\masterFx] = Synth.tail(~epigeneticForge[\fxGroup], \epigeneticForgeMasterFx, [
            \inBus, ~epigeneticForge[\masterBus].index, \out, 0,
            \fxMix, ~epigeneticForge[\buses][\fxMix].asMap,
            \fxDecay, ~epigeneticForge[\buses][\fxDecay].asMap
        ]);
        ~epigeneticForge[\notes] = Array.fill(2, { Array.newClear(128) });
        MIDIdef.noteOn(\epigeneticForgeNoteOn, { |vel, num|
            var v = vel / 127.0;
            ~epigeneticForge[\notes][0][num] = Synth(\epigeneticForgeV1, [
                \out, ~epigeneticForge[\masterBus].index, \freq, num.midicps, \vel, v,
                \vol, ~epigeneticForge[\buses][\vol1].asMap,
                \gendySpread, ~epigeneticForge[\buses][\gendySpread].asMap,
                \foldAmt, ~epigeneticForge[\buses][\foldAmt].asMap,
                \pan, ~epigeneticForge[\buses][\pan1].asMap
            ], ~epigeneticForge[\synthGroup]);
        }, srcID: ~myUid);
        MIDIdef.noteOff(\epigeneticForgeNoteOff, { |vel, num|
            if(~epigeneticForge[\notes][0][num].notNil) {
                ~epigeneticForge[\notes][0][num].set(\gate, 0);
                ~epigeneticForge[\notes][0][num] = nil;
            };
        }, srcID: ~myUid);
        ~epigeneticForge[\openGui] = {
            defer {
                ~epigeneticForge[\mainWin] = Window("Epigenetic Forge", Rect(100, 100, 560, 320)).front;
            };
        };
        ~epigeneticForge[\openGui].value;
    });
    );
    """

    tel = extract_dsp_telemetry(design_code)
    assert "stochastic_gendyn" in tel["paradigms"]
    assert "physical_modal" in tel["paradigms"]
    assert "waveshaping_fm" in tel["paradigms"]
    assert "ecosystemic_feedback" in tel["paradigms"]
    assert tel["sinosc_share"] == 0.0

    # Verify sc_state_parser captures the dynamic non-subtractive CC keys
    state = sc_state_parser.update_composition_state("(Empty)", design_code)
    llm_state = sc_state_parser.format_state_for_llm(state)
    assert "gendySpread" in llm_state and "foldAmt" in llm_state and "modalStiff" in llm_state

    # Verify real sclang compilation
    norm_code, _ = normalize_for_xappend(design_code, mode="design")
    validator = SclangParallelValidator()
    if not validator.start():
        pytest.skip("sclang.exe not available")
    try:
        res = validator.validate_code("{\n" + norm_code + "\n}", timeout=15.0)
        assert res[0], f"Non-subtractive DESIGN synth failed sclang compile: {res[1]}"
    finally:
        validator.stop()


# =============================================================================
# Optional Live OpenRouter ZDR Ablation Runner (--live-ablation)
# =============================================================================
def run_live_ablation(model_append: str = "openrouter:anthropic/claude-opus-5.5", model_design: str = "openrouter:moonshotai/kimi-k3.1-pro"):
    """Run a compact 4-round live ZDR verification of AntologIA Avant-Garde V3 on real Dec 4 prompts."""
    import llm_engine

    prev_cwd = os.getcwd()
    os.chdir(SC_GEN_RAG_DIR)
    validator = SclangParallelValidator()
    validator.start()

    schedule = [
        ("append", model_append, "Os relogios epigeneticos funcionam analisando marcas de metilacao no DNA."),
        ("append", model_append, "Da crueldade, parece-me que a virtude e coisa diferente e mais nobre."),
        ("append", model_append, "Pasta de castanha de caju fermentada, 200g de castanha crua demolhada."),
        ("design", model_design, "Percussao atonal."),
    ]

    state = "(Empty)"
    generated_codes: list[str] = []
    results = []

    try:
        for idx, (mode, model_id, prompt) in enumerate(schedule, 1):
            sys_path = (
                "system_messages/append/system-instruction-incremental-v3.md"
                if mode == "append"
                else "system_messages/xappend_lean/design-lean-v1.md"
            )
            sys_msg = open(sys_path, encoding="utf-8").read()
            rag_ctx = rag_engine.query_index(prompt)
            llm_state = sc_state_parser.format_state_for_llm(state)
            full_prompt = (
                f"=== CURRENT COMPOSITION STATE ===\n{llm_state}\n\n"
                f"=== RETRIEVED SUPERCOLLIDER KNOWLEDGE BASE ===\n{rag_ctx}\n\n"
                f"User Request: {prompt}"
            )
            provider, mname = model_id.split(":", 1)
            engine = llm_engine.LLMClient(provider=provider, model_name=mname)
            t0 = time.time()
            raw_out = engine.generate(full_prompt, sys_msg, temperature=0.85 if mode == "append" else 0.75)
            elapsed = time.time() - t0
            code = raw_out[0] if isinstance(raw_out, tuple) else str(raw_out)
            code = llm_engine.strip_code_fences(code)
            norm_code, _ = normalize_for_xappend(code, mode=mode)
            val_res = validator.validate_code("{\n" + norm_code + "\n}", timeout=20.0)
            ok = bool(val_res[0])
            tel = extract_dsp_telemetry(norm_code)
            generated_codes.append(norm_code)
            if ok:
                state = sc_state_parser.update_composition_state(state, norm_code)
            results.append({
                "round": idx,
                "mode": mode,
                "model": mname,
                "prompt": prompt,
                "compile_ok": ok,
                "error": "" if ok else str(val_res[1])[:180],
                "latency_s": round(elapsed, 2),
                "unique_ugen_count": tel["unique_ugen_count"],
                "paradigms": tel["paradigms"],
                "sinosc_share": tel["sinosc_share"],
            })
            print(
                f"[Round {idx} {mode.upper()} | {mname}] ok={ok} | {elapsed:.1f}s | "
                f"UGens={tel['unique_ugen_count']} | SinOsc={tel['sinosc_share']:.1%} | Paradigms={tel['paradigms']}"
            )

        session_div = compute_session_diversity_metrics(generated_codes)
        print("\n=== LIVE ABLATION SESSION DIVERSITY SUMMARY ===")
        print(json.dumps(session_div, indent=2))
        out_path = os.path.join(TESTS_DIR, "TOKENCOL_AVANT_GARDE_V3_ABLATION.json")
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump({"rounds": results, "session_diversity": session_div}, f, indent=2)
        print(f"Saved report to {out_path}")
    finally:
        validator.stop()
        os.chdir(prev_cwd)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--live-ablation", action="store_true")
    args = parser.parse_args()
    if args.live_ablation:
        run_live_ablation()
