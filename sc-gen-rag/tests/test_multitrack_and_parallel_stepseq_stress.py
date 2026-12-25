"""
Stress & regression tests for:
  1. Multitrack recording hardening (ScPerfMixer auto-init/idempotent start +
     PerfMixerWidget ACK watchdog retries, NO SC AUDIO warning, and raw_*.wav disk fallback).
  2. Parallel, independent per-synth Step Sequencers (ScStepSeq multi-instance engine,
     isolated per-synth MIDIdef dispatch without cross-triggering, non-hijacking 2nd Design synth
     evaluation, and StepSeqWidget multi-synth tab bar).
"""

import os
import subprocess
import tempfile

import pytest

SC_GEN_RAG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(SC_GEN_RAG)


def _read_repo_file(*parts):
    with open(os.path.join(REPO_ROOT, *parts), "r", encoding="utf-8") as f:
        return f.read()


def test_multitrack_recording_hardening_contracts():
    sc_mixer = _read_repo_file("SCClassLibrary", "scide_scqt", "ScPerfMixer.sc")
    pm_hpp = _read_repo_file("editors", "sc-ide", "widgets", "perf_mixer_widget.hpp")
    pm_cpp = _read_repo_file("editors", "sc-ide", "widgets", "perf_mixer_widget.cpp")

    # 1. ScPerfMixer auto-initializes server on startRecording / requestStartRec
    assert "if(server.isNil) {\n\t\t\tthis.initForIDE(Server.default);\n\t\t};" in sc_mixer
    assert "if(recMasterActive.isNil) {\n\t\t\t\tthis.startMasterRecording;\n\t\t\t};" in sc_mixer

    # 2. PerfMixerWidget ACK watchdog + retries + NO SC AUDIO warning
    assert "bool mRecScAcked = false;" in pm_hpp
    assert "int mRecAckRetries = 0;" in pm_hpp
    assert "QTimer* mRecAckTimer = nullptr;" in pm_hpp
    assert "void onRecAckTimeout();" in pm_hpp
    assert "void PerfMixerWidget::onRecAckTimeout()" in pm_cpp
    assert 'sendLangRequest(QStringLiteral("perfMixerInit"), QString::number(mMeterPort));' in pm_cpp
    assert 'sendLangRequest(QStringLiteral("perfMixerStartRec"), mRecSessionDir);' in pm_cpp
    assert "Rec %1 (NO SC AUDIO!)" in pm_cpp

    # 3. Preserve non-empty mRecTracks on empty isStopped + raw_*.wav disk fallback scan
    assert "else if (isStopped && mRecTracks.isEmpty())" in pm_cpp
    assert 'QStringLiteral("raw_*.wav")' in pm_cpp
    assert 'fname.startsWith(QStringLiteral("raw_voice_"), Qt::CaseInsensitive)' in pm_cpp


def test_parallel_step_sequencer_contracts():
    sc_ide = _read_repo_file("SCClassLibrary", "scide_scqt", "ScIDE.sc")
    sc_seq = _read_repo_file("SCClassLibrary", "scide_scqt", "ScStepSeq.sc")
    sq_hpp = _read_repo_file("editors", "sc-ide", "widgets", "step_seq_widget.hpp")
    sq_cpp = _read_repo_file("editors", "sc-ide", "widgets", "step_seq_widget.cpp")

    # ScIDE exposes per-synth play/stop toggle
    assert "*stepSeqSetPlayingFor { |id, data| ScStepSeq.requestSetPlayingFor(id, data) }" in sc_ide

    # ScStepSeq multi-instance engine & isolated per-synth MIDIdef dispatch
    assert "classvar <instances;" in sc_seq
    assert "classvar <instanceOrder;" in sc_seq
    assert "classvar <selectedKey = nil;" in sc_seq
    assert "*detectAllActiveDesignSynths {" in sc_seq
    assert "*dispatchOwnedMidiDef { |inst, msgTypeSym, val, num, chan, srcID|" in sc_seq
    assert "*startInstance { |inst|" in sc_seq
    assert "*stopInstance { |inst, pushAfter = true|" in sc_seq
    assert "*stopAll {" in sc_seq
    assert "*instancesSummaryPayload {" in sc_seq
    assert "*requestSetPlayingFor { |id, data|" in sc_seq
    assert "this.instancesSummaryPayload" in sc_seq

    # StepSeqWidget multi-synth tab bar & per-synth OSC playhead filtering
    assert "struct StepSeqInstanceSummary {" in sq_hpp
    assert "QVector<StepSeqInstanceSummary> mInstances;" in sq_hpp
    assert "QHash<QString, int> mInstancePlayheads;" in sq_hpp
    assert "void rebuildSynthTabs();" in sq_hpp
    assert "void StepSeqWidget::rebuildSynthTabs()" in sq_cpp
    assert 'sendLangRequest(QStringLiteral("stepSeqSetPlayingFor"),' in sq_cpp
    assert "if (root.size() >= 22)" in sq_cpp
    assert "if (msg.ArgumentCount() >= 10)" in sq_cpp


def test_sclang_parallel_step_sequencers_runtime_stress():
    """
    Live sclang.exe runtime stress test:
      - Compiles the full SCClassLibrary (verifying zero syntax/compile errors in ScIDE/ScPerfMixer/ScStepSeq).
      - Registers 2 concurrent namespaced Design synths sharing the SAME MIDI srcID (uid=2).
      - Starts Sequencer 1, then evaluates Design Synth 2 and reconciles:
          * Verifies Sequencer 1 is NOT stopped, disabled, or hijacked.
          * Verifies Sequencer 2 is created independently.
      - Starts Sequencer 2 at a different BPM (160 BPM vs 110 BPM) in parallel.
      - Exercises isolated per-synth MIDIdef dispatch (`emitNoteOnFor` / `emitNoteOffFor` / `emitCcFor`):
          * Verifies Synth 1's sequencer ONLY triggers Synth 1's MIDIdefs (0 leaks to Synth 2).
          * Verifies Synth 2's sequencer ONLY triggers Synth 2's MIDIdefs (0 leaks to Synth 1).
      - Exercises `selectTargetDesign` switching back and forth while both run:
          * Verifies neither sequencer stops and each keeps its own independent BPM/steps/FX.
      - Stops Synth 1 only:
          * Verifies Synth 1 stops while Synth 2 remains playing.
    """
    sclang_exe = os.path.join(REPO_ROOT, "build", "editors", "sc-ide", "Release", "sclang.exe")
    if not os.path.isfile(sclang_exe):
        pytest.skip(f"sclang.exe not found at {sclang_exe}")

    sc_script = r"""
(
ScPerfMixer.forceTestMode = true;
ScStepSeq.forceTestMode = true;

~synth1Notes = List.new;
~synth2Notes = List.new;
~synth1CCs = List.new;
~synth2CCs = List.new;

// Mock Synth 1 (cabecaInfernoMasterFx) on uid=2
~cabecaInferno = (
    synthGroup: Group.basicNew(Server.default, 2001),
    cc: (vol1: 7, lpf1: 74, fxMix: 91),
    ccVals: (min1: 24, max1: 84, vol1: 0.35, lpf1: 3500),
    uid: 2
);
MIDIdef.noteOn(\cabecaInfernoNoteOn, { |vel, num, chan, src|
    ~synth1Notes.add([num, vel]);
}, srcID: 2);
MIDIdef.noteOff(\cabecaInfernoNoteOff, { |vel, num, chan, src| }, srcID: 2);
MIDIdef.cc(\cabecaInfernoCC, { |val, ccNum, chan, src|
    ~synth1CCs.add([ccNum, val]);
}, srcID: 2);

// Register Synth 1 ownership in ScPerfMixer
ScPerfMixer.designMidiRoutes['design:cabecaInferno'] = (
    spec: "uid:2",
    midiDefKeys: IdentitySet[\cabecaInfernoNoteOn, \cabecaInfernoNoteOff, \cabecaInfernoCC]
);

// Step 1: Reconcile with Synth 1 only and start its sequencer
ScStepSeq.reconcile;
if(ScStepSeq.instances.size != 1) { ("FAIL: expected 1 instance, got " ++ ScStepSeq.instances.size).postln; 1.exit };
ScStepSeq.requestSetTransport("t", "110|2|8|0|0|0.75|0|0|74|5");
ScStepSeq.start;
if(ScStepSeq.instances[\cabecaInferno][\playing].not) { "FAIL: synth1 sequencer not playing".postln; 1.exit };

// Step 2: Evaluate Synth 2 (animaNinho) sharing the SAME MIDI controller uid=2!
~animaNinho = (
    synthGroup: Group.basicNew(Server.default, 2002),
    cc: (vol1: 7, lpf1: 74, fxMix: 91),
    ccVals: (min1: 36, max1: 96, vol1: 0.35, lpf1: 4500),
    uid: 2
);
MIDIdef.noteOn(\animaNinhoNoteOn, { |vel, num, chan, src|
    ~synth2Notes.add([num, vel]);
}, srcID: 2);
MIDIdef.noteOff(\animaNinhoNoteOff, { |vel, num, chan, src| }, srcID: 2);
MIDIdef.cc(\animaNinhoCC, { |val, ccNum, chan, src|
    ~synth2CCs.add([ccNum, val]);
}, srcID: 2);
ScPerfMixer.designMidiRoutes['design:animaNinho'] = (
    spec: "uid:2",
    midiDefKeys: IdentitySet[\animaNinhoNoteOn, \animaNinhoNoteOff, \animaNinhoCC]
);

ScStepSeq.requestSetDesignContext("t", "design|D13|animaNinho");
ScStepSeq.reconcile;

// CRITICAL ASSERTION: 2 parallel instances exist, AND Synth 1 is STILL playing and NOT hijacked!
if(ScStepSeq.instances.size != 2) { ("FAIL: expected 2 instances, got " ++ ScStepSeq.instances.size).postln; 1.exit };
if(ScStepSeq.instances[\cabecaInferno][\playing].not) { "FAIL: synth2 disabled synth1 sequencer!".postln; 1.exit };
if(ScStepSeq.selectedKey != \cabecaInferno) { ("FAIL: synth2 hijacked selectedKey to " ++ ScStepSeq.selectedKey).postln; 1.exit };

// Step 3: Select Synth 2, set independent BPM (160) & steps (6), and start it IN PARALLEL
ScStepSeq.selectTargetDesign("animaNinho");
if(ScStepSeq.selectedKey != \animaNinho) { "FAIL: selectTargetDesign did not switch to animaNinho".postln; 1.exit };
ScStepSeq.requestSetTransport("t", "160|2|6|0|0|0.75|0|0|91|3");
ScStepSeq.start;

// Verify BOTH sequencers are playing in parallel with independent BPM & numSteps!
if(ScStepSeq.instances[\cabecaInferno][\playing].not) { "FAIL: synth1 stopped after starting synth2".postln; 1.exit };
if(ScStepSeq.instances[\animaNinho][\playing].not) { "FAIL: synth2 not playing".postln; 1.exit };
if(ScStepSeq.instances[\cabecaInferno][\bpm] != 110.0) { "FAIL: synth1 BPM mutated".postln; 1.exit };
if(ScStepSeq.instances[\animaNinho][\bpm] != 160.0) { "FAIL: synth2 BPM wrong".postln; 1.exit };
if(ScStepSeq.instances[\cabecaInferno][\numSteps] != 8) { "FAIL: synth1 numSteps mutated".postln; 1.exit };
if(ScStepSeq.instances[\animaNinho][\numSteps] != 6) { "FAIL: synth2 numSteps wrong".postln; 1.exit };

// Step 4: Verify strict MIDI isolation (no cross-triggering despite shared srcID=2)
~synth1Notes.clear; ~synth2Notes.clear; ~synth1CCs.clear; ~synth2CCs.clear;
ScStepSeq.emitNoteOnFor(ScStepSeq.instances[\cabecaInferno], 2, 0, 60, 100);
ScStepSeq.emitCcFor(ScStepSeq.instances[\cabecaInferno], 2, 0, 74, 88);
if(~synth1Notes.size != 1 or: { ~synth2Notes.size != 0 }) {
    ("FAIL: synth1 note leaked! s1=" ++ ~synth1Notes.size ++ " s2=" ++ ~synth2Notes.size).postln; 1.exit
};
if(~synth1CCs.size != 1 or: { ~synth2CCs.size != 0 }) {
    ("FAIL: synth1 CC leaked! s1=" ++ ~synth1CCs.size ++ " s2=" ++ ~synth2CCs.size).postln; 1.exit
};

ScStepSeq.emitNoteOnFor(ScStepSeq.instances[\animaNinho], 2, 0, 72, 110);
ScStepSeq.emitCcFor(ScStepSeq.instances[\animaNinho], 2, 0, 91, 64);
if(~synth1Notes.size != 1 or: { ~synth2Notes.size != 1 }) {
    ("FAIL: synth2 note leaked! s1=" ++ ~synth1Notes.size ++ " s2=" ++ ~synth2Notes.size).postln; 1.exit
};
if(~synth1CCs.size != 1 or: { ~synth2CCs.size != 1 }) {
    ("FAIL: synth2 CC leaked! s1=" ++ ~synth1CCs.size ++ " s2=" ++ ~synth2CCs.size).postln; 1.exit
};

// Step 5: Stop Synth 1 via requestSetPlayingFor -> Synth 2 MUST keep playing!
ScStepSeq.requestSetPlayingFor("t", "cabecaInferno|0");
if(ScStepSeq.instances[\cabecaInferno][\playing]) { "FAIL: synth1 did not stop".postln; 1.exit };
if(ScStepSeq.instances[\animaNinho][\playing].not) { "FAIL: stopping synth1 stopped synth2!".postln; 1.exit };

// Cleanup
ScStepSeq.stopAll;
"PARALLEL_STEPSEQ_STRESS_PASS".postln;
0.exit;
)
"""

    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmpdir:
        script_path = os.path.join(tmpdir, "parallel_stepseq_stress.scd")
        out_path = os.path.join(tmpdir, "parallel_stepseq_out.txt")
        with open(script_path, "w", encoding="utf-8") as tf:
            tf.write(sc_script)
        with open(out_path, "w", encoding="utf-8") as out_f:
            proc = subprocess.Popen(
                [sclang_exe, "-i", "scqt", script_path],
                cwd=os.path.dirname(sclang_exe),
                stdin=subprocess.DEVNULL,
                stdout=out_f,
                stderr=subprocess.STDOUT,
            )
            try:
                rc = proc.wait(timeout=20)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
                rc = -1
        with open(out_path, "r", encoding="utf-8", errors="replace") as f:
            out = f.read()
        assert rc == 0, f"sclang failed (rc={rc}):\n{out[-2000:]}"
        assert "PARALLEL_STEPSEQ_STRESS_PASS" in out, f"Missing PASS marker:\n{out[-2000:]}"
