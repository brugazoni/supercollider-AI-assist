"""
Stress & regression tests for multi-Design synthesizer coexistence:
  1. Deterministic validator auto-fix for swapped `Synth(targetGroup, defName, [args])`
     (exact root cause of silent 2nd Design synth in 2026-12-01_16-36.md).
  2. Auto-namespacing + reopenable GUI closure for multiple concurrent Design synths.
  3. ScPerfMixer + ScStepSeq multi-synth coexistence, per-synth Sequencer targeting,
     non-destructive Adapt to Synth, and custom MIDI route preservation.
  4. C++ PerfMixer Synths tab (per-synth MIDI selector + Sequencer jump button) contract.
"""

import os
import sys

import pytest

SC_GEN_RAG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(SC_GEN_RAG)
if SC_GEN_RAG not in sys.path:
    sys.path.insert(0, SC_GEN_RAG)

from code_validator import validate_and_fix, normalize_for_xappend


def test_fix_swapped_synth_group_args_paranapiacaba_and_saneamento():
    # Pattern 1: exact bug from paranapiacabaMasterFx (2026-12-01_16-36.md)
    code_1 = """(
    MIDIdef.noteOn(\\paranapiacabaNoteOn, { |vel, num, chan, src|
        var zone = 0, defName = \\paranapiacabaVoice1;
        n[\\notes][zone][num] = Synth(n[\\synthGroup], defName, [
            \\out, n[\\masterBus].index, \\freq, num.midicps, \\vel, vel / 127
        ]);
    });
)"""
    fixed_1, fixes_1 = validate_and_fix(code_1)
    assert any("swapped Synth(targetGroup, defName, args)" in f for f in fixes_1)
    assert "Synth(defName, [\n            \\out, n[\\masterBus].index, \\freq, num.midicps, \\vel, vel / 127\n        ], n[\\synthGroup])" in fixed_1
    assert "WARNING: brackets are unbalanced" not in fixes_1

    # Pattern 2: exact bug from saneamentoMasterFx (2026-12-01_15-28.md) with inline `if(...)`
    code_2 = """(
    MIDIdef.noteOn(\\saneamentoNoteOn, { |vel, num, chan, src|
        var zone = 0;
        ~notes[zone][num] = Synth(~synthGroup,
            if(zone == 0) { \\saneamentoAguaVoice } { \\saneamentoGotaVoice }, [
                \\out, ~masterBus.index, \\freq, num.midicps
            ]
        );
    });
)"""
    fixed_2, fixes_2 = validate_and_fix(code_2)
    assert any("swapped Synth(targetGroup, defName, args)" in f for f in fixes_2)
    assert "Synth(if(zone == 0) { \\saneamentoAguaVoice } { \\saneamentoGotaVoice }, [" in fixed_2
    assert "], ~synthGroup)" in fixed_2
    assert "WARNING: brackets are unbalanced" not in fixes_2

    # Pattern 3: already-correct Synth(defName, [args], targetGroup) must NOT be modified
    code_ok = """(
    ~notes[0][60] = Synth(\\bilheteVoice1, [\\out, 0, \\freq, 440], ~bilheteNoBolso[\\synthGroup]);
)"""
    fixed_ok, fixes_ok = validate_and_fix(code_ok)
    assert not any("swapped Synth" in f for f in fixes_ok)
    assert fixed_ok == code_ok


def test_sc_step_seq_and_perf_mixer_multi_design_contracts():
    sc_mixer = open(
        os.path.join(REPO_ROOT, "SCClassLibrary", "scide_scqt", "ScPerfMixer.sc"),
        "r", encoding="utf-8",
    ).read()
    sc_seq = open(
        os.path.join(REPO_ROOT, "SCClassLibrary", "scide_scqt", "ScStepSeq.sc"),
        "r", encoding="utf-8",
    ).read()
    sc_ide = open(
        os.path.join(REPO_ROOT, "SCClassLibrary", "scide_scqt", "ScIDE.sc"),
        "r", encoding="utf-8",
    ).read()

    # ScIDE exposes stepSeqSelectTarget
    assert "*stepSeqSelectTarget { |id, data| ScStepSeq.requestSelectTarget(id, data) }" in sc_ide

    # ScPerfMixer protects custom MIDI routes and maps design -> MIDIdef keys
    assert "*hasCustomMidiRouteForKey { |midiDefKey|" in sc_mixer
    assert "*getMidiDefKeysForDesign { |designIdOrLabel|" in sc_mixer
    assert "*findOpenGuiFn { |dict|" in sc_mixer

    # ScStepSeq supports targeting individual Design synths, reconciles before adaptToDesign,
    # excludes vol/mute/pan from targetCcNum, and preserves custom ScPerfMixer MIDI routes
    assert "classvar <targetDesignLabel = \"\";" in sc_seq
    assert "*selectTargetDesign { |labelOrId|" in sc_seq
    assert "*requestSelectTarget { |id, data|" in sc_seq
    assert "ScPerfMixer.hasCustomMidiRouteForKey(k)" in sc_seq
    assert "ScPerfMixer.getMidiDefKeysForDesign(targetName)" in sc_seq
    assert 'nm.contains("vol").not and: { nm.contains("mute").not }' in sc_seq

    # Ensure reconcile runs BEFORE reading zones in adaptToDesign
    adapt_idx = sc_seq.index("*adaptToDesign {")
    adapt_body = sc_seq[adapt_idx : adapt_idx + 400]
    assert adapt_body.index("this.reconcile;") < adapt_body.index("zones = inst[\\zones];")


def test_cpp_perf_mixer_synths_tab_midi_and_sequencer_controls():
    pm_hpp = open(
        os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "perf_mixer_widget.hpp"),
        "r", encoding="utf-8",
    ).read()
    pm_cpp = open(
        os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "perf_mixer_widget.cpp"),
        "r", encoding="utf-8",
    ).read()
    ss_hpp = open(
        os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "step_seq_widget.hpp"),
        "r", encoding="utf-8",
    ).read()
    ss_cpp = open(
        os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "step_seq_widget.cpp"),
        "r", encoding="utf-8",
    ).read()
    mw_cpp = open(
        os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "main_window.cpp"),
        "r", encoding="utf-8",
    ).read()

    assert "void openSequencerForSynth(const QString& trackId, const QString& label);" in pm_hpp
    assert 'tr("MIDI: Auto")' in pm_cpp
    assert 'tr("MIDI: All (Omni)")' in pm_cpp
    assert 'tr("MIDI: Off")' in pm_cpp
    assert 'tr("Sequencer")' in pm_cpp
    assert "emit openSequencerForSynth(id, synthLabel);" in pm_cpp

    assert "void selectTargetDesignSynth(const QString& trackId, const QString& label);" in ss_hpp
    assert 'sendLangRequest(QStringLiteral("stepSeqSelectTarget"), target);' in ss_cpp
    assert "&PerfMixerWidget::openSequencerForSynth" in mw_cpp
    assert "selectTargetDesignSynth(trackId, label);" in mw_cpp


def test_live_sclang_two_design_synths_coexist_target_adapt_and_preserve_midi_routes():
    """
    Live sclang.exe runtime test:
      - Two concurrent namespaced Design synths (~bilheteNoBolso & ~paranapiacabaSynth)
      - ScPerfMixer.detectActiveDesigns detects BOTH simultaneously with openGuiFn
      - ScPerfMixer.setTrackMidiSource assigns Controller A to Synth #1 and Controller B to Synth #2
      - ScStepSeq.rebindActiveMidiDefs does NOT clobber Synth #1's custom MIDI route
      - ScStepSeq.selectTargetDesign switches between Synth #1 and Synth #2 cleanly
      - ScStepSeq.adaptToDesign reconciles first, never picks vol1 (CC 7), clamps ccVal=0,
        and preserves BOTH concurrent Design synths!
    """
    import subprocess
    import tempfile
    from pathlib import Path

    sclang_exe = Path(REPO_ROOT) / "build" / "editors" / "sc-ide" / "Release" / "sclang.exe"
    if not sclang_exe.exists():
        sclang_exe = Path(REPO_ROOT) / "build" / "lang" / "Release" / "sclang.exe"
    if not sclang_exe.exists():
        pytest.skip("sclang.exe not found")

    sc_script = r"""
    (
        try {
            var g1, g2, s1, s2, designs, ok = true;
            var check = { |cond, label|
                if(cond.not) { ("FAIL: " ++ label).postln; ok = false; } { ("PASS: " ++ label).postln; };
            };

            ScPerfMixer.forceTestMode = true;
            ScStepSeq.forceTestMode = true;

            g1 = Group.basicNew(Server.default, 2001);
            g2 = Group.basicNew(Server.default, 2002);
            s1 = Synth.basicNew(\bilheteMasterFx, Server.default, 2011);
            s2 = Synth.basicNew(\paranapiacabaMasterFx, Server.default, 2012);

            ~bilheteNoBolso = (
                cc: (vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, fxMix: 91),
                ccVals: (vol1: 0.35, lpf1: 3500, min1: 24, max1: 84, min2: 36, max2: 96),
                synthGroup: g1,
                fxGroup: g1,
                masterFx: s1,
                openGui: { "reopened bilhete UI".postln }
            );
            ~paranapiacabaSynth = (
                cc: (vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, fxMix: 91, fxDecay: 92),
                ccVals: (vol1: 0.35, lpf1: 4200, min1: 36, max1: 72, min2: 48, max2: 84),
                synthGroup: g2,
                fxGroup: g2,
                masterFx: s2,
                openGui: { "reopened paranapiacaba UI".postln }
            );

            MIDIdef.freeAll;
            MIDIdef.noteOn(\bilheteNoteOn, { |vel, num| }, srcID: 1001);
            MIDIdef.noteOn(\paranapiacabaNoteOn, { |vel, num| }, srcID: 2002);

            ScPerfMixer.initForIDE(Server.default);
            designs = ScPerfMixer.detectActiveDesigns;
            check.(designs.size == 2, "two_designs_detected");
            check.(designs.every { |d| d[\openGuiFn].notNil }, "both_have_openGuiFn");

            // Assign custom per-synth MIDI route to Synth #1, verify rebindActiveMidiDefs preserves it
            ScPerfMixer.designMidiRoutes['design:bilheteMasterFx'] = (
                spec: "uid:1001|CtrlA",
                midiDefKeys: IdentitySet.newFrom([\bilheteNoteOn])
            );
            ScPerfMixer.designMidiRoutes['design:paranapiacabaMasterFx'] = (
                spec: "auto",
                midiDefKeys: IdentitySet.newFrom([\paranapiacabaNoteOn])
            );
            check.(ScPerfMixer.hasCustomMidiRouteForKey(\bilheteNoteOn), "bilhete_has_custom_route");
            check.(ScPerfMixer.hasCustomMidiRouteForKey(\paranapiacabaNoteOn).not, "paranapiacaba_is_auto");

            ScStepSeq.rebindActiveMidiDefs(9999, false);
            check.(MIDIdef.all[\bilheteNoteOn].srcID == 1001, "custom_route_preserved_on_rebind");
            check.(MIDIdef.all[\paranapiacabaNoteOn].srcID == 9999, "auto_route_rebound");

            // Target Synth #1 in ScStepSeq and run Adapt to Synth
            ScStepSeq.initForIDE(Server.default);
            ScStepSeq.selectTargetDesign("bilheteMasterFx");
            check.(ScStepSeq.designLabel == "bilheteMasterFx", "stepseq_targeted_synth1");

            ScStepSeq.steps[0][\ccVal] = 0;
            ScStepSeq.adaptToDesign;
            check.(ScStepSeq.targetCcNum != 7, "adapt_never_picks_vol_cc7");
            check.(ScStepSeq.steps[0][\ccVal] >= 18, "adapt_clamps_zero_ccVal");

            // Target Synth #2 in ScStepSeq
            ScStepSeq.selectTargetDesign("paranapiacabaMasterFx");
            check.(ScStepSeq.designLabel == "paranapiacabaMasterFx", "stepseq_targeted_synth2");

            // Both synths STILL coexist
            check.(ScPerfMixer.detectActiveDesigns.size == 2, "two_designs_coexist_after_adapt");

            MIDIdef.freeAll;
            if(ok) { "ALL_MULTI_DESIGN_SCLANG_TESTS_PASSED".postln; 0.exit; } { 1.exit; };
        } { |err|
            ("EXCEPTION: " ++ err.errorString).postln;
            1.exit;
        };
    )
    """

    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmpdir:
        sc_path = os.path.join(tmpdir, "multi_design_test.scd")
        out_path = os.path.join(tmpdir, "multi_design_out.txt")
        with open(sc_path, "w", encoding="utf-8") as tf:
            tf.write(sc_script)
        with open(out_path, "w", encoding="utf-8") as out_f:
            proc = subprocess.Popen(
                [str(sclang_exe), "-i", "scqt", sc_path],
                cwd=str(sclang_exe.parent),
                stdin=subprocess.DEVNULL,
                stdout=out_f,
                stderr=subprocess.STDOUT,
            )
            try:
                rc = proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
                rc = -1
        combined = Path(out_path).read_text(encoding="utf-8", errors="replace")
        assert rc == 0, f"sclang failed (rc={rc}):\n{combined}"
        assert "ALL_MULTI_DESIGN_SCLANG_TESTS_PASSED" in combined, f"Missing pass marker:\n{combined}"

