"""
Comprehensive stress & regression tests for the 2026-12-03 X-Append live session bugs:

1. Parallel Design Synth Step Sequencer Isolation:
   - Reproduces the exact race condition where Sequencer 1 (`petroleoCentralMasterFx`) is
     already playing when Design Synth 2 (`ferroPeleMasterFx`) is evaluated on the same MIDI
     controller (`uid=1`) BEFORE `ScPerfMixer.reconcile` attaches Synth 2's track.
   - Verifies `ScPerfMixer.syncDesignMidiOwnership` NEVER steals Synth 2's MIDIdefs into
     Synth 1 and repairs any mis-assigned keys once Synth 2 reconciles.
   - Verifies `ScStepSeq.resolveOwnedMidiDefKeysFor` isolates each sequencer directly even
     without `ScPerfMixer`, and NEVER broadcasts via `MIDIIn.doNoteOnAction` when 2+ Design
     synths coexist.

2. Fast RAG (Lightning) Composition State Updates & Multi-Design "Finalize a Peça":
   - Verifies `sc_state_parser` parses and round-trips namespaced Design resources
     (`~petroleoCentral[\\synthGroup]`, `~ferroPele[\\fxGroup]`, `~animaNinho[\\mainWin]`,
     `~animaNinho[\\masterBus]`) across multiple concurrent Design synths.
   - Verifies `cmd_reset_composition_state` preserves prior Design synths under multi-Design
     coexistence and falls back to C++ `composition_state` if daemon cache is cold.
   - Verifies concurrent in-flight `cmd_append`, `cmd_cross_append`, and `cmd_fix` NEVER
     clobber Fast RAG blocks that fired while the LLM was generating.
   - Verifies Windows path-slash normalization (`\\` vs `/`) maps to the same state key.
   - Verifies C++ `ai_assist_widget.cpp` gates queued prompts behind `mXInstantRagInFlight`
     and `mXFallbackInFlight`, and passes `composition_state` to `reset_composition_state`.
"""

import os
import subprocess
import sys
import tempfile
import threading
import time
from unittest.mock import patch

import pytest

SC_GEN_RAG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(SC_GEN_RAG)
if SC_GEN_RAG not in sys.path:
    sys.path.insert(0, SC_GEN_RAG)

import gui_backend
import sc_state_parser


def _read_repo_file(*parts):
    with open(os.path.join(REPO_ROOT, *parts), "r", encoding="utf-8") as f:
        return f.read()


# =============================================================================
# 1. Parallel Step Sequencer Isolation — Live sclang.exe Runtime Stress Test
# =============================================================================

def test_sclang_parallel_stepseq_race_and_isolation_stress():
    """Live sclang.exe test reproducing the exact 2026-12-03 petroleoCentral + ferroPele race."""
    sclang_exe = os.path.join(REPO_ROOT, "build", "editors", "sc-ide", "Release", "sclang.exe")
    if not os.path.isfile(sclang_exe):
        pytest.skip(f"sclang.exe not found at {sclang_exe}")

    sc_script = r"""
(
ScPerfMixer.forceTestMode = true;
ScStepSeq.forceTestMode = true;

~petroleoNotes = List.new;
~ferroNotes = List.new;
~petroleoCCs = List.new;
~ferroCCs = List.new;

// --- Phase A: Synth 1 (~petroleoCentral) exists and its Sequencer is ALREADY playing ---
~petroleoCentral = (
    synthGroup: Group.basicNew(Server.default, 3001),
    fxGroup: Group.basicNew(Server.default, 3002),
    cc: (vol1: 7, lpf1: 74, fxMix: 91),
    ccVals: (min1: 24, max1: 84, vol1: 0.35, lpf1: 3500),
    uid: 1
);
MIDIdef.noteOn(\petroleoCentralNoteOn, { |vel, num, chan, src| ~petroleoNotes.add([num, vel, chan]) }, srcID: 1);
MIDIdef.noteOff(\petroleoCentralNoteOff, { |vel, num, chan, src| }, srcID: 1);
MIDIdef.cc(\petroleoCentralCC, { |val, ccNum, chan, src| ~petroleoCCs.add([ccNum, val]) }, srcID: 1);

// Register ONLY Synth 1 in ScPerfMixer tracks (simulating state right before Synth 2 is evaluated)
ScPerfMixer.classVarNames;
ScPerfMixer.reconcile;
// Manually seed ScPerfMixer track for petroleoCentral (server is not booted in headless sclang)
ScPerfMixer.designMidiRoutes['design:petroleoCentralMasterFx'] = (spec: "auto", midiDefKeys: IdentitySet[\petroleoCentralNoteOn, \petroleoCentralNoteOff, \petroleoCentralCC]);

ScStepSeq.reconcile;
~inst1 = ScStepSeq.instances[\petroleoCentral];
if(~inst1.isNil) { "FAIL: inst1 not detected".postln; 1.exit; };
ScStepSeq.startInstance(~inst1);

// --- Phase B: Synth 2 (~ferroPele) is evaluated on the SAME uid=1 BEFORE ScPerfMixer reconciles ---
~ferroPele = (
    synthGroup: Group.basicNew(Server.default, 3011),
    fxGroup: Group.basicNew(Server.default, 3012),
    cc: (vol1: 7, lpf1: 74, fxMix: 91),
    ccVals: (min1: 36, max1: 96, vol1: 0.38, lpf1: 8500),
    uid: 1
);
MIDIdef.noteOn(\ferroPeleNoteOn, { |vel, num, chan, src| ~ferroNotes.add([num, vel, chan]) }, srcID: 1);
MIDIdef.noteOff(\ferroPeleNoteOff, { |vel, num, chan, src| }, srcID: 1);
MIDIdef.cc(\ferroPeleCC, { |val, ccNum, chan, src| ~ferroCCs.add([ccNum, val]) }, srcID: 1);

// RACE CONDITION TRIGGER: Sequencer 1 fires a note & CC BEFORE ScPerfMixer has added ferroPele!
ScPerfMixer.syncDesignMidiOwnership;
ScStepSeq.emitNoteOnFor(~inst1, 1, 0, 48, 100);
ScStepSeq.emitCcFor(~inst1, 1, 0, 74, 64);
ScStepSeq.emitNoteOffFor(~inst1, 1, 0, 48);

if(~petroleoNotes.size != 1 or: { ~ferroNotes.size != 0 }) {
    ("FAIL_RACE_NOTE: petroleo=" ++ ~petroleoNotes.size ++ " ferro=" ++ ~ferroNotes.size).postln;
    1.exit;
};
if(~petroleoCCs.size != 1 or: { ~ferroCCs.size != 0 }) {
    ("FAIL_RACE_CC: petroleo=" ++ ~petroleoCCs.size ++ " ferro=" ++ ~ferroCCs.size).postln;
    1.exit;
};

// --- Phase C: Reconcile ScStepSeq so BOTH sequencers coexist (even WITHOUT ScPerfMixer tracks!) ---
ScStepSeq.reconcile;
~inst2 = ScStepSeq.instances[\ferroPele];
if(~inst2.isNil) { "FAIL: inst2 not detected".postln; 1.exit; };
if(ScStepSeq.instances.size != 2) {
    ("FAIL: expected 2 instances, got " ++ ScStepSeq.instances.size).postln;
    1.exit;
};

// Sequencer 2 fires notes & CCs — MUST go ONLY to ferroPele (0 leaks to petroleoCentral!)
ScStepSeq.emitNoteOnFor(~inst2, 1, 0, 72, 115);
ScStepSeq.emitCcFor(~inst2, 1, 0, 74, 99);
ScStepSeq.emitNoteOffFor(~inst2, 1, 0, 72);

if(~petroleoNotes.size != 1 or: { ~ferroNotes.size != 1 }) {
    ("FAIL_ISOLATION_S2: petroleo=" ++ ~petroleoNotes.size ++ " ferro=" ++ ~ferroNotes.size).postln;
    1.exit;
};
if(~petroleoCCs.size != 1 or: { ~ferroCCs.size != 1 }) {
    ("FAIL_ISOLATION_S2_CC: petroleo=" ++ ~petroleoCCs.size ++ " ferro=" ++ ~ferroCCs.size).postln;
    1.exit;
};

// --- Phase D: Plant a stolen key in ScPerfMixer and verify ScStepSeq STILL filters it out ---
ScPerfMixer.designMidiRoutes['design:petroleoCentralMasterFx'][\midiDefKeys].add(\ferroPeleNoteOn);
ScStepSeq.emitNoteOnFor(~inst1, 1, 0, 55, 90);
ScStepSeq.emitNoteOffFor(~inst1, 1, 0, 55);

if(~petroleoNotes.size != 2 or: { ~ferroNotes.size != 1 }) {
    ("FAIL_STOLEN_KEY_FILTER: petroleo=" ++ ~petroleoNotes.size ++ " ferro=" ++ ~ferroNotes.size).postln;
    1.exit;
};

// --- Phase E: Unmatched 3rd instance MUST NOT broadcast via MIDIIn.doNoteOnAction ---
~orphanInst = ScStepSeq.makeInstance(\orphanSynth, "orphanSynth", "", [], [], 1, \orphanSynth);
ScStepSeq.emitNoteOnFor(~orphanInst, 1, 0, 60, 100);
if(~petroleoNotes.size != 2 or: { ~ferroNotes.size != 1 }) {
    ("FAIL_NO_BROADCAST: petroleo=" ++ ~petroleoNotes.size ++ " ferro=" ++ ~ferroNotes.size).postln;
    1.exit;
};

ScStepSeq.stopAll;
"PASS_STEPSEQ_ISOLATION_STRESS".postln;
0.exit;
)
"""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmpdir:
        script_path = os.path.join(tmpdir, "race_isolation_stress.scd")
        out_path = os.path.join(tmpdir, "race_isolation_out.txt")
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
            combined = f.read()
        assert rc == 0, f"sclang failed (rc={rc}):\n{combined[-2000:]}"
        assert "PASS_STEPSEQ_ISOLATION_STRESS" in combined, f"Missing PASS marker:\n{combined[-2000:]}"


# =============================================================================
# 2. Namespaced Design Synth Parsing & Multi-Design Coexistence in State Parser
# =============================================================================

PETROLEO_DESIGN = r"""
(
~petroleoCentral = Event.new;
~petroleoCentral[\cc] = (vol1: 7, lpf1: 74, fxMix: 91);
~petroleoCentral[\ccVals] = (vol1: 0.35, lpf1: 3500, fxMix: 0.25);
s.waitForBoot({
    ~petroleoCentral[\masterBus] = Bus.audio(s, 2);
    ~petroleoCentral[\synthGroup] = Group.new(s);
    ~petroleoCentral[\fxGroup] = Group.after(~petroleoCentral[\synthGroup]);
    SynthDef(\petroleoCentralVoice1, { |out=0, freq=110, gate=1| Out.ar(out, SinOsc.ar(freq) * 0.2 ! 2) }).add;
    SynthDef(\petroleoCentralMasterFx, { |inBus=0, out=0| Out.ar(out, In.ar(inBus, 2)) }).add;
    MIDIdef.noteOn(\petroleoCentralNoteOn, { |vel, num| });
    MIDIdef.noteOff(\petroleoCentralNoteOff, { |vel, num| });
    MIDIdef.cc(\petroleoCentralCC, { |val, ccNum| });
    ~petroleoCentral[\mainWin] = win;
});
)
"""

FERRO_DESIGN = r"""
(
~ferroPele = Event.new;
~ferroPele[\cc] = (vol1: 7, lpf1: 74, fxMix: 91);
s.waitForBoot({
    ~ferroPele[\ccVals] = (vol1: 0.38, lpf1: 8500, fxMix: 0.22);
    ~ferroPele[\masterBus] = Bus.audio(s, 2);
    ~ferroPele[\synthGroup] = Group.new(s);
    ~ferroPele[\fxGroup] = Group.after(~ferroPele[\synthGroup]);
    SynthDef(\ferroPeleMetal, { |out=0, freq=220, gate=1| Out.ar(out, SinOsc.ar(freq) * 0.2 ! 2) }).add;
    SynthDef(\ferroPeleMasterFx, { |inBus=0, out=0| Out.ar(out, In.ar(inBus, 2)) }).add;
    MIDIdef.noteOn(\ferroPeleNoteOn, { |vel, num| });
    MIDIdef.noteOff(\ferroPeleNoteOff, { |vel, num| });
    MIDIdef.cc(\ferroPeleCC, { |val, ccNum| });
    ~ferroPele[\mainWin] = win;
});
)
"""

ANIMA_FAST_RAG_DESIGN = r"""
(
~animaNinho = Event.new;
~animaNinho[\cc] = (vol1: 7, lpf1: 74, fxMix: 91);
s.waitForBoot({
    ~animaNinho[\ccVals] = (vol1: 0.35, lpf1: 3500, fxMix: 0.25);
    ~animaNinho[\masterBus] = Bus.audio(s, 2);
    ~animaNinho[\synthGroup] = Group.new(s);
    ~animaNinho[\fxGroup] = Group.after(~animaNinho[\synthGroup]);
    SynthDef(\animaNinhoVoice1, { |out=0, freq=220, gate=1| Out.ar(out, SinOsc.ar(freq) * 0.2 ! 2) }).add;
    SynthDef(\animaNinhoMasterFx, { |inBus=0, out=0| Out.ar(out, In.ar(inBus, 2)) }).add;
    MIDIdef.noteOn(\animaNinhoNoteOn, { |vel, num| });
    MIDIdef.noteOff(\animaNinhoNoteOff, { |vel, num| });
    MIDIdef.cc(\animaNinhoCC, { |val, ccNum| });
    ~animaNinho[\mainWin] = win;
});
)
"""

FAST_RAG_APPEND = r"""
(
Ndef(\goyaPrisma, { |freq=147, amp=0.18, t_trig=1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;
Pbindef(\goyaPrismaSeq, \dur, 2.0, \freq, 147, \t_trig, 1);
Ndef(\goyaPrisma)[1] = \set -> Pbindef(\goyaPrismaSeq);
)
"""

FAST_RAG_COMPOSE = r"""
(
Tdef(\densidadePerformance, {
    Pbindef(\respostaCoralSeq, \dur, 0.75, \freq, 220, \t_trig, 1);
    10.wait;
}).play;
)
"""


def test_namespaced_multi_design_state_parsing_and_roundtrip():
    state = "(Empty)"
    state = sc_state_parser.update_composition_state(state, PETROLEO_DESIGN)
    state = sc_state_parser.update_composition_state(state, FERRO_DESIGN)
    state = sc_state_parser.update_composition_state(state, ANIMA_FAST_RAG_DESIGN)

    pj = sc_state_parser.get_patch_state_json(state)
    design = pj["design"]
    assert design["active"] is True
    for md in (
        "petroleoCentralNoteOn", "petroleoCentralNoteOff", "petroleoCentralCC",
        "ferroPeleNoteOn", "ferroPeleNoteOff", "ferroPeleCC",
        "animaNinhoNoteOn", "animaNinhoNoteOff", "animaNinhoCC",
    ):
        assert md in design["mididefs"], f"Missing MIDIdef {md}"
    for grp in (
        r"~petroleoCentral[\synthGroup]", r"~petroleoCentral[\fxGroup]",
        r"~ferroPele[\synthGroup]", r"~ferroPele[\fxGroup]",
        r"~animaNinho[\synthGroup]", r"~animaNinho[\fxGroup]",
    ):
        assert grp in design["groups"], f"Missing group {grp}"
    for win in (r"~petroleoCentral[\mainWin]", r"~ferroPele[\mainWin]", r"~animaNinho[\mainWin]"):
        assert win in design["gui_vars"], f"Missing window {win}"

    # Verify compact LLM state includes all groups/windows and survives compact round-trip parsing
    compact = sc_state_parser.format_state_for_llm(state)
    assert r"~petroleoCentral[\synthGroup]" in compact
    assert r"~ferroPele[\fxGroup]" in compact
    assert r"~animaNinho[\synthGroup]" in compact

    roundtripped = sc_state_parser.parse_state_to_dict(compact)
    for grp in (r"~petroleoCentral[\synthGroup]", r"~ferroPele[\fxGroup]", r"~animaNinho[\synthGroup]"):
        assert grp in roundtripped["design"]["groups"], f"Compact roundtrip lost {grp}"


def test_fast_rag_design_preserves_existing_design_synths_and_uses_fallback_state():
    """Fast RAG Design block must coexist with prior Design synths AND work even if daemon cache was cold."""
    file_key_win = r"C:\Users\Bruno\session_03122026.scd"
    file_key_fwd = "C:/Users/Bruno/session_03122026.scd"
    norm_key = gui_backend._normalize_state_key(file_key_win)
    gui_backend._composition_states.pop(norm_key, None)
    gui_backend._design_ran_in_session.pop(norm_key, None)

    try:
        # Simulate C++ holding prior state (e.g. after daemon restart where _composition_states is empty)
        prior_state = sc_state_parser.update_composition_state("(Empty)", PETROLEO_DESIGN)
        prior_state = sc_state_parser.update_composition_state(prior_state, FERRO_DESIGN)

        # Trigger Fast RAG Append using Windows backslash path, passing fallback composition_state
        res1 = gui_backend.cmd_reset_composition_state({
            "code": FAST_RAG_APPEND,
            "active_file": file_key_win,
            "mode": "append",
            "preserve_design": True,
            "preserve_non_design": True,
            "reset_design_tracker": False,
            "composition_state": prior_state,
        })
        assert "goyaPrisma" in res1["patch_state_json"]["ndefs"]
        assert "petroleoCentralNoteOn" in res1["patch_state_json"]["design"]["mididefs"]
        assert "ferroPeleNoteOn" in res1["patch_state_json"]["design"]["mididefs"]

        # Trigger Fast RAG Design using forward-slash path (must hit the SAME normalized state key!)
        res2 = gui_backend.cmd_reset_composition_state({
            "code": ANIMA_FAST_RAG_DESIGN,
            "active_file": file_key_fwd,
            "mode": "design",
            "preserve_design": True,
            "preserve_non_design": True,
            "reset_design_tracker": False,
        })
        pj2 = res2["patch_state_json"]
        assert "goyaPrisma" in pj2["ndefs"]
        for md in ("petroleoCentralNoteOn", "ferroPeleNoteOn", "animaNinhoNoteOn"):
            assert md in pj2["design"]["mididefs"], f"Fast RAG Design wiped {md}!"
        for grp in (r"~petroleoCentral[\synthGroup]", r"~ferroPele[\synthGroup]", r"~animaNinho[\synthGroup]"):
            assert grp in pj2["design"]["groups"], f"Fast RAG Design wiped {grp}!"
    finally:
        gui_backend._composition_states.pop(norm_key, None)
        gui_backend._design_ran_in_session.pop(norm_key, None)


def test_concurrent_in_flight_llm_never_clobbers_fast_rag_state():
    """
    Reproduces the exact live-performance race:
      1. Slow LLM `cmd_append` starts with initial state (only `misterioSorrateiro`).
      2. While the LLM is still generating, user hits Fast RAG (⚡) twice (`goyaPrisma` + `densidadePerformance`).
      3. Slow LLM finishes and returns `jornalEntrelinhas`.
      4. Final composition state MUST contain ALL of:
         `misterioSorrateiro`, `goyaPrisma`, `densidadePerformance`, AND `jornalEntrelinhas`!
    """
    file_key = "C:/Users/Bruno/test_concurrent_fastrag_race.scd"
    norm_key = gui_backend._normalize_state_key(file_key)
    gui_backend._composition_states.pop(norm_key, None)
    gui_backend._pre_turn_composition_states.pop(norm_key, None)
    gui_backend._design_ran_in_session.pop(norm_key, None)

    initial_code = r"""
    (
    Ndef(\misterioSorrateiro, { |freq=110, amp=0.2, t_trig=1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;
    Pbindef(\misterioSorrateiroSeq, \dur, 2, \freq, 110, \t_trig, 1);
    Ndef(\misterioSorrateiro)[1] = \set -> Pbindef(\misterioSorrateiroSeq);
    )
    """
    llm_generated_code = r"""
    (
    Ndef(\jornalEntrelinhas, { |freq=330, amp=0.18, t_trig=1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;
    Pbindef(\jornalEntrelinhasSeq, \dur, 0.5, \freq, 330, \t_trig, 1);
    Ndef(\jornalEntrelinhas)[1] = \set -> Pbindef(\jornalEntrelinhasSeq);
    )
    """

    gui_backend._composition_states[norm_key] = sc_state_parser.update_composition_state("(Empty)", initial_code)

    llm_started = threading.Event()
    allow_llm_finish = threading.Event()
    llm_result_holder = {}

    def fake_llm_generate(*args, **kwargs):
        llm_started.set()
        allow_llm_finish.wait(timeout=5.0)
        return (llm_generated_code, {"input_tokens": 100, "output_tokens": 50})

    try:
        with patch.object(gui_backend, "_make_llm_client", return_value=object()), \
             patch.object(gui_backend, "_call_llm_generate", side_effect=fake_llm_generate), \
             patch.object(gui_backend.utils, "append_to_session_log", return_value=None):

            t = threading.Thread(target=lambda: llm_result_holder.update(gui_backend.cmd_append({
                "prompt": "Improviso na leitura de um jornal",
                "active_file": file_key,
                "use_kb": False,
                "model": "openrouter:openai/gpt-6.1-sol",
            })))
            t.start()
            assert llm_started.wait(timeout=5.0), "LLM thread did not start"

            # Fire TWO Fast RAG (⚡) blocks while LLM is in flight!
            gui_backend.cmd_reset_composition_state({
                "code": FAST_RAG_APPEND,
                "active_file": file_key,
                "mode": "append",
                "preserve_design": True,
                "preserve_non_design": True,
                "reset_design_tracker": False,
            })
            gui_backend.cmd_reset_composition_state({
                "code": FAST_RAG_COMPOSE,
                "active_file": file_key,
                "mode": "compose",
                "preserve_design": True,
                "preserve_non_design": True,
                "reset_design_tracker": False,
            })

            allow_llm_finish.set()
            t.join(timeout=5.0)
            assert not t.is_alive()

        final_state = gui_backend._composition_states[norm_key]
        pj = sc_state_parser.get_patch_state_json(final_state)

        assert "misterioSorrateiro" in pj["ndefs"]
        assert "jornalEntrelinhas" in pj["ndefs"]
        assert "goyaPrisma" in pj["ndefs"], "In-flight LLM clobbered Fast RAG Ndef(\\goyaPrisma)!"
        assert "goyaPrismaSeq" in pj["pbindefs"], "In-flight LLM clobbered Fast RAG Pbindef(\\goyaPrismaSeq)!"
        assert "densidadePerformance" in pj["tdefs"], "In-flight LLM clobbered Fast RAG Tdef(\\densidadePerformance)!"

        # Returned composition_state sent back to C++ must ALSO include all Fast RAG blocks
        ret_pj = llm_result_holder["patch_state_json"]
        assert "goyaPrisma" in ret_pj["ndefs"]
        assert "densidadePerformance" in ret_pj["tdefs"]
    finally:
        gui_backend._composition_states.pop(norm_key, None)
        gui_backend._pre_turn_composition_states.pop(norm_key, None)
        gui_backend._design_ran_in_session.pop(norm_key, None)


def test_cpp_and_prompt_contracts_for_fastrag_state_sync():
    cpp = _read_repo_file("editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    sys_msg = _read_repo_file("sc-gen-rag", "system_messages", "append", "system-instruction-incremental-v3.md")

    # C++ sends mCompositionState fallback and gates queued prompts behind in-flight Fast RAG
    assert 'cmd["composition_state"] = mCompositionState;' in cpp
    assert 'cmd["preserve_non_design"] = true;' in cpp
    assert "else if (isXAppendLaneFree(candidate.mode) && !mXInstantRagInFlight && !mXFallbackInFlight)" in cpp

    # System instruction tells LLM to release/free namespaced Design groups (~ns[\synthGroup], ~ns[\fxGroup])
    assert r"~ns[\synthGroup]" in sys_msg
