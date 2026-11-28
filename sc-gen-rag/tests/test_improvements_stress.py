"""
Comprehensive stress tests for all 7 recent improvements:
  1. Loading state UI fix (no QGraphicsOpacityEffect scroll ghosting; disabled tab widget blocks hover highlight)
  2. Core FX after Creative FX signal chain ordering (live sclang + scsynth node-order & DSP LPF-after-Stutter proof)
  3. C3 inaudible signal / Group.head(s) node-order hardening (code_validator matrix + live sclang compile & audio proof)
  4. X-Append presets for Lean Prompt & Use KB (24-transition state-machine stress test + pricing/context checks)
  5. Step Sequencer Randomize button & ScStepSeq "randomize" (50-iteration live sclang stress test)
  6. Step Sequencer Adapt to Synth + Fill ("bass" high-zone range fix + all presets in live sclang)
  7. RAG Feeder multi-block suggestion & Gate-1 fallback (6-block stress test across all 4 modes + Gate-2 failure fallback)
"""

import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

import pytest

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.dirname(TESTS_DIR)
REPO_ROOT = os.path.dirname(SC_GEN_RAG_DIR)

if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import code_validator
import config
import gui_backend

SCLANG_CANDIDATES = [
    os.path.join(REPO_ROOT, "build", "Install", "SuperCollider", "sclang.exe"),
    os.path.join(REPO_ROOT, "build", "lang", "Release", "sclang.exe"),
    os.path.join(REPO_ROOT, "lang", "Release", "sclang.exe"),
]


def _find_sclang() -> str:
    for path in SCLANG_CANDIDATES:
        if os.path.exists(path):
            return path
    pytest.skip("sclang.exe executable not found")


def _write_sclang_conf(tmp_dir: str) -> str:
    conf_path = os.path.join(tmp_dir, "sclang_stress_test.yaml")
    repo_lib = os.path.join(REPO_ROOT, "SCClassLibrary")
    install_lib = os.path.join(REPO_ROOT, "build", "Install", "SuperCollider", "SCClassLibrary")
    with open(conf_path, "w", encoding="utf-8") as f:
        f.write(
            f"includePaths:\n"
            f"    - {repo_lib}\n"
            f"excludePaths:\n"
            f"    - {install_lib}\n"
            f"postInlineWarnings: false\n"
        )
    return conf_path


def _run_sclang(tmp_path: Path, sc_code: str, udp_port: int, ide_name: str = "scqt", timeout_s: int = 35) -> str:
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))
    proc = subprocess.Popen(
        [sclang, "-l", conf, "-i", ide_name, "-u", str(udp_port)],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        bufsize=1,
    )
    lines: list[str] = []
    ready_evt = threading.Event()

    def _reader():
        try:
            for line in proc.stdout:
                lines.append(line)
                if "Welcome to SuperCollider" in line or "sc3>" in line:
                    ready_evt.set()
        except Exception:
            pass

    t = threading.Thread(target=_reader, daemon=True)
    t.start()
    ready_evt.wait(timeout=10.0)
    time.sleep(0.3)
    try:
        proc.stdin.write(sc_code.strip() + "\n\x0c")
        proc.stdin.flush()
        proc.wait(timeout=timeout_s)
    except subprocess.TimeoutExpired:
        proc.kill()
        t.join(timeout=2.0)
        combined = "".join(lines)
        raise AssertionError(f"sclang timed out after {timeout_s}s:\n{combined}")
    t.join(timeout=2.0)
    combined = "".join(lines)
    assert proc.returncode == 0, f"sclang exited with {proc.returncode}:\n{combined}"
    return combined


# ============================================================================
# 1. Loading state UI fix (scroll ghosting & hover highlight)
# ============================================================================

def test_loading_state_ui_uses_setEnabled_without_graphics_opacity_effect():
    cpp_path = Path(REPO_ROOT) / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp"
    text = cpp_path.read_text(encoding="utf-8")

    m = re.search(
        r"void AiAssistWidget::updateBootLoadingState\b(.*?)\nvoid AiAssistWidget::",
        text,
        flags=re.DOTALL,
    )
    assert m, "updateBootLoadingState not found"
    fn = m.group(1)

    assert "mTabWidget->setEnabled(!loading);" in fn
    assert "new QGraphicsOpacityEffect" not in fn
    assert "setOpacity(" not in fn
    assert "mTabWidget->setGraphicsEffect(nullptr);" in fn

    scide_exe = Path(REPO_ROOT) / "build" / "editors" / "sc-ide" / "Release" / "scide.exe"
    assert scide_exe.exists(), "scide.exe was not built"


# ============================================================================
# 2. Core FX after Creative FX (live sclang + scsynth node order & DSP proof)
# ============================================================================

def test_perf_mixer_core_fx_after_creative_fx_live_sclang(tmp_path):
    sc_code = r"""
    (
    var srv = Server.new(\stressFx, NetAddr("127.0.0.1", 57188));
    srv.options.numInputBusChannels = 0;
    srv.options.numOutputBusChannels = 2;
    srv.options.memSize = 65536;
    Server.default = s = srv;

    ScPerfMixer.forceTestMode = true;
    ScPerfMixer.initForIDE(s);

    s.waitForBoot({
        Routine({
            var tr, toggleOrders;

            s.sync;
            Ndef(\stressTone, { WhiteNoise.ar(0.25 ! 2) }).play;
            s.sync;
            0.3.wait;
            ScPerfMixer.reconcile;
            s.sync;
            0.2.wait;

            tr = ScPerfMixer.debugTracks['ndef:stressTone'];
            if(tr.isNil) {
                "FAIL: track not attached".postln;
                s.quit;
                1.exit;
            };

            // Stress test: enable FX in 3 scrambled orders (including filter BEFORE stutter,
            // stutter BEFORE filter, and all 10 FX in reverse) and verify true server node order!
            toggleOrders = [
                #[\stutter, \filter, \reverb, \pitch, \dist],
                #[\filter, \stutter, \comp, \gate, \delay],
                #[\reverb, \delay, \comp, \filter, \dist, \reson, \gate, \pitch, \spectral, \stutter]
            ];

            toggleOrders.do { |ord, roundIdx|
                var groupNodes = List.new;
                var queryDone = false;
                var oscDef;

                ord.do { |slot|
                    ScPerfMixer.setFxEnabled("ndef:stressTone", slot.asString, true);
                    0.08.wait;
                };
                s.sync;
                0.25.wait;

                oscDef = OSCFunc({ |msg|
                    // msg: ['/g_queryTree.reply', flag, rootGroupID, numChildren, childID, childFlag, defName, ...]
                    var i = 4;
                    while { i < msg.size } {
                        var nch = msg[i + 1];
                        if(nch < 0) {
                            groupNodes.add(msg[i + 2].asSymbol);
                            i = i + 3;
                        } {
                            i = i + 2;
                        };
                    };
                    queryDone = true;
                }, '/g_queryTree.reply', s.addr).oneShot;

                s.sendMsg('/g_queryTree', tr[\stripGroup].nodeID, 0);
                20.do { if(queryDone.not) { 0.05.wait } };

                ("ROUND_" ++ roundIdx ++ "_NODES: " ++ groupNodes.asArray.asCompileString).postln;

                {
                    var creativeDefs = #[\scPerfFxStutter2, \scPerfFxSpectral2, \scPerfFxPitch2, \scPerfFxGate2, \scPerfFxReson2];
                    var coreDefs = #[\scPerfFxDist2, \scPerfFxFilter2, \scPerfFxComp2, \scPerfFxDelay2, \scPerfFxReverb2];
                    var maxCreative = -1;
                    var minCore = 9999;
                    groupNodes.do { |defName, pos|
                        if(creativeDefs.includes(defName)) { maxCreative = maxCreative.max(pos) };
                        if(coreDefs.includes(defName)) { minCore = minCore.min(pos) };
                    };
                    if(maxCreative >= 0 and: { minCore < 9999 } and: { maxCreative < minCore }) {
                        ("ROUND_" ++ roundIdx ++ "_ORDER_OK: maxCreative=" ++ maxCreative ++ " minCore=" ++ minCore).postln;
                    } {
                        ("FAIL_ORDER_ROUND_" ++ roundIdx ++ ": maxCreative=" ++ maxCreative ++ " minCore=" ++ minCore).postln;
                        s.quit;
                        1.exit;
                    };
                }.value;

                ord.do { |slot|
                    ScPerfMixer.setFxEnabled("ndef:stressTone", slot.asString, false);
                    0.04.wait;
                };
                s.sync;
                0.25.wait;
            };

            // Real DSP proof: engage Stutter (hold=1), THEN engage Filter (LPF),
            // and verify LPF attenuates the stuttered loop when freq drops from 14kHz to 180Hz!
            {
                var rmsHigh = 0.0, rmsLow = 0.0;
                var measBus = Bus.control(s, 1);
                var measSynth;
                ScPerfMixer.setFxEnabled("ndef:stressTone", "stutter", true);
                0.25.wait;
                tr[\fxSynths][\stutter].set(\hold, 1, \slice, 0.125, \mix, 1.0);
                0.2.wait;
                ScPerfMixer.setFxEnabled("ndef:stressTone", "filter", true);
                0.2.wait;

                measSynth = { Out.kr(measBus.index, RunningSum.rms(In.ar(tr[\busIndex], 2).sum, 512)) }
                    .play(target: tr[\coreSynth], addAction: \addBefore);
                s.sync;

                tr[\fxSynths][\filter].set(\mode, 0, \freq, 14000, \res, 0.2, \mix, 1.0);
                0.25.wait;
                rmsHigh = measBus.getSynchronous;

                tr[\fxSynths][\filter].set(\mode, 0, \freq, 180, \res, 0.2, \mix, 1.0);
                0.25.wait;
                rmsLow = measBus.getSynchronous;

                ("DSP_PROOF: rmsHigh=" ++ rmsHigh.round(0.0001) ++ " rmsLow=" ++ rmsLow.round(0.0001)).postln;
                if(rmsHigh > 0.01 and: { rmsLow < (rmsHigh * 0.35) }) {
                    "DSP_LPF_AFTER_STUTTER_OK".postln;
                } {
                    "FAIL_DSP_LPF_AFTER_STUTTER".postln;
                    s.quit;
                    1.exit;
                };
                measSynth.free;
                measBus.free;
            }.value;

            Ndef(\stressTone).clear;
            s.quit;
            0.2.wait;
            "PERF_MIXER_FX_STRESS_PASSED".postln;
            0.exit;
        }).play(AppClock);
    });
    )
    """
    out = _run_sclang(tmp_path, sc_code, udp_port=57171, ide_name="scqt", timeout_s=45)
    assert "ROUND_0_ORDER_OK" in out, out
    assert "ROUND_1_ORDER_OK" in out, out
    assert "ROUND_2_ORDER_OK" in out, out
    assert "DSP_LPF_AFTER_STUTTER_OK" in out, out
    assert "PERF_MIXER_FX_STRESS_PASSED" in out, out


# ============================================================================
# 3. C3 Inaudible Signal / Group.head(s) Node-Order Hardening
# ============================================================================

@pytest.mark.parametrize(
    "snippet,should_rewrite",
    [
        ("~luaPrivateGroup = Group.head(RootNode(s));", True),
        ("~sedeMixGroup = Group.head(s);", True),
        ("~sedeOutputGroup = Group.head(s.defaultGroup);", True),
        ("~masterGroup = Group.head(Server.default);", True),
        ("~recGroup = Group.head(Server.default.defaultGroup);", True),
        ("~fxGroup = Group.head(s);", True),
        ("~busGroup = Group.head(s);", True),
        ("// ~sedeMixGroup = Group.head(s);", False),
        ("~srcGroup = Group.head(s);", False),
    ],
)
def test_c3_group_head_hardening_matrix(snippet, should_rewrite):
    fixed, applied = code_validator._fix_group_head_rootnode(snippet)
    if should_rewrite:
        assert "Group.after(s.defaultGroup)" in fixed, f"Expected rewrite for: {snippet} -> {fixed}"
        assert len(applied) >= 1
    else:
        assert fixed == snippet


def test_c3_fixed_compose_snippet_compiles_and_outputs_audio_on_bus0(tmp_path):
    raw_c3 = r"""
    (
    var srv = Server.new(\stressC3, NetAddr("127.0.0.1", 57189));
    srv.options.numInputBusChannels = 0;
    srv.options.numOutputBusChannels = 2;
    Server.default = s = srv;
    s.waitForBoot({
        Routine({
            var measBus = Bus.control(s, 1);
            var measSynth, rms = 0.0, got = false;
            SynthDef(\sedeOut, { |inBus=0| Out.ar(0, In.ar(inBus, 2)) }).add;
            s.sync;
            ~recBuses = (master: Bus.audio(s, 2));
            ~sedeMixGroup = Group.head(s);
            ~sedeOutGroup = Group.after(~sedeMixGroup);
            Ndef(\ventoNoite, { Pan2.ar(SinOsc.ar(220) * 0.2, 0) });
            Ndef(\masterMixSede, { Ndef(\ventoNoite).ar });
            Ndef(\masterMixSede).play(out: ~recBuses.master, numChannels: 2, group: ~sedeMixGroup, vol: 1);
            Synth.tail(~sedeOutGroup, \sedeOut, [\inBus, ~recBuses.master]);
            s.sync;
            measSynth = { Out.kr(measBus.index, RunningSum.rms(In.ar(0, 2).sum, 512)) }.play(target: RootNode(s), addAction: \addToTail);
            0.3.wait;
            measBus.get({ |v| rms = v; got = true; });
            20.do { if(got.not) { 0.05.wait } };
            ("C3_BUS0_RMS=" ++ rms.round(0.0001)).postln;
            if(got and: { rms > 0.05 }) { "C3_AUDIO_AUDIBLE_OK".postln } { "FAIL_C3_SILENT".postln; s.quit; 1.exit };
            measSynth.free;
            measBus.free;
            Ndef.clear;
            s.quit;
            0.2.wait;
            0.exit;
        }).play(AppClock);
    });
    )
    """
    fixed, _ = code_validator._fix_group_head_rootnode(raw_c3)
    assert "Group.after(s.defaultGroup)" in fixed
    out = _run_sclang(tmp_path, fixed, udp_port=57172, ide_name="scqt", timeout_s=35)
    assert "C3_AUDIO_AUDIBLE_OK" in out, out


# ============================================================================
# 4. X-Append Presets for Lean Prompt & Use KB (transition stress test)
# ============================================================================

def _sim_checkbox_preset_sync(presets: list[dict], active_name: str, want_lean: bool, want_kb: bool) -> str:
    def base_name(n: str) -> str:
        for suf in (" (Lean, No KB)", " (Lean)", " (No KB)"):
            if n.lower().endswith(suf.lower()):
                return n[: -len(suf)].strip()
        return n.strip()

    cur_base = base_name(active_name)
    for p in presets:
        if base_name(p["name"]).lower() == cur_base.lower() and p["lean_prompt"] == want_lean and p["use_kb"] == want_kb:
            return p["name"]
    for p in presets:
        if base_name(p["name"]).lower() == "balanced" and p["lean_prompt"] == want_lean and p["use_kb"] == want_kb:
            return p["name"]
    for p in presets:
        if p["lean_prompt"] == want_lean and p["use_kb"] == want_kb:
            return p["name"]
    return ""


def test_xappend_presets_checkbox_transition_stress():
    slots_path = os.path.join(SC_GEN_RAG_DIR, "openrouter_slots.json")
    with open(slots_path, "r", encoding="utf-8") as f:
        data = json.load(f)
    presets = data["x_append_presets"]
    by_name = {p["name"]: p for p in presets}

    bases = ["Budget", "Balanced", "Audacious", "Speed / Live"]
    transitions = 0
    for base in bases:
        cur = base
        cur = _sim_checkbox_preset_sync(presets, cur, want_lean=True, want_kb=True)
        assert cur == f"{base} (Lean)"
        assert by_name[cur]["lean_prompt"] is True and by_name[cur]["use_kb"] is True
        transitions += 1

        cur = _sim_checkbox_preset_sync(presets, cur, want_lean=True, want_kb=False)
        assert cur == "Balanced (Lean, No KB)"
        assert by_name[cur]["lean_prompt"] is True and by_name[cur]["use_kb"] is False
        transitions += 1

        cur = _sim_checkbox_preset_sync(presets, cur, want_lean=False, want_kb=False)
        assert cur == "Balanced (No KB)"
        assert by_name[cur]["lean_prompt"] is False and by_name[cur]["use_kb"] is False
        transitions += 1

        cur = _sim_checkbox_preset_sync(presets, cur, want_lean=False, want_kb=True)
        assert cur == "Balanced"
        assert by_name[cur]["lean_prompt"] is False and by_name[cur]["use_kb"] is True
        transitions += 1

        cur = _sim_checkbox_preset_sync(presets, base, want_lean=True, want_kb=True)
        assert cur == f"{base} (Lean)"
        cur = _sim_checkbox_preset_sync(presets, cur, want_lean=False, want_kb=True)
        assert cur == base
        transitions += 2

    assert transitions == 24
    for p in presets:
        for mode in ("append", "compose", "design", "generate"):
            m = p["modes"][mode]
            assert m["fast_model"] in config.PRICING_PER_1M_TOKENS
            assert m["better_model"] in config.PRICING_PER_1M_TOKENS
            assert m["fast_model"] in config.CONTEXT_WINDOW_SIZES
            assert m["better_model"] in config.CONTEXT_WINDOW_SIZES


# ============================================================================
# 5 & 6. Step Sequencer Randomize (50 iterations) + Adapt to Synth & Fill
# ============================================================================

def test_step_seq_randomize_and_adapt_fill_stress_live_sclang(tmp_path):
    sc_code = r"""
    (
    var ranges = #[[36, 84], [60, 96], [24, 48]];
    var seenNotes = Set.new;
    var seenVels = Set.new;
    var seenGates = Set.new;
    var seenCCs = Set.new;
    var seenRatchets = Set.new;

    ScStepSeq.initDefaultSteps;
    ScStepSeq.initDefaultFx;

    50.do { |iter|
        var rng = ranges[iter % ranges.size];
        var gMin = rng[0], gMax = rng[1];
        var activeCount = 0;

        ScStepSeq.fx[\scale][\foldMin] = gMin;
        ScStepSeq.fx[\scale][\foldMax] = gMax;
        ScStepSeq.applyPatternPreset("randomize");

        ScStepSeq.steps.do { |st, i|
            if(st[\active].asBoolean) { activeCount = activeCount + 1 };
            if(st[\note] < gMin or: { st[\note] > gMax }) {
                ("FAIL_NOTE_RANGE iter=" ++ iter ++ " note=" ++ st[\note] ++ " range=" ++ rng).postln;
                1.exit;
            };
            if(st[\vel] < 48 or: { st[\vel] > 127 }) {
                ("FAIL_VEL_RANGE iter=" ++ iter ++ " vel=" ++ st[\vel]).postln;
                1.exit;
            };
            if(st[\gate] < 0.24 or: { st[\gate] > 1.36 }) {
                ("FAIL_GATE_RANGE iter=" ++ iter ++ " gate=" ++ st[\gate]).postln;
                1.exit;
            };
            if(st[\prob] < 0.49 or: { st[\prob] > 1.01 }) {
                ("FAIL_PROB_RANGE iter=" ++ iter ++ " prob=" ++ st[\prob]).postln;
                1.exit;
            };
            if(st[\ccVal] != -1 and: { st[\ccVal] < 15 or: { st[\ccVal] > 120 } }) {
                ("FAIL_CC_RANGE iter=" ++ iter ++ " cc=" ++ st[\ccVal]).postln;
                1.exit;
            };
            if(st[\ratchet] < 1 or: { st[\ratchet] > 4 }) {
                ("FAIL_RATCHET_RANGE iter=" ++ iter ++ " r=" ++ st[\ratchet]).postln;
                1.exit;
            };
            seenNotes.add(st[\note]);
            seenVels.add(st[\vel]);
            seenGates.add(st[\gate]);
            seenCCs.add(st[\ccVal]);
            seenRatchets.add(st[\ratchet]);
        };

        if(activeCount < 1) {
            ("FAIL_NO_ACTIVE_STEPS iter=" ++ iter).postln;
            1.exit;
        };
    };

    if(seenNotes.size < 8 or: { seenVels.size < 10 } or: { seenGates.size < 5 } or: { seenCCs.size < 5 } or: { seenRatchets.size < 2 }) {
        ("FAIL_LOW_ENTROPY notes=" ++ seenNotes.size ++ " vels=" ++ seenVels.size ++ " gates=" ++ seenGates.size).postln;
        1.exit;
    };
    ("RANDOMIZE_50_OK: notes=" ++ seenNotes.size ++ " vels=" ++ seenVels.size ++ " gates=" ++ seenGates.size ++ " ccs=" ++ seenCCs.size ++ " ratchets=" ++ seenRatchets.size).postln;

    ScStepSeq.fx[\scale][\foldMin] = 60;
    ScStepSeq.fx[\scale][\foldMax] = 96;
    ScStepSeq.applyPatternPreset("bass");
    ScStepSeq.steps.do { |st, i|
        if(st[\active].asBoolean and: { st[\note] < 60 or: { st[\note] > 96 } }) {
            ("FAIL_BASS_HIGH_ZONE step=" ++ i ++ " note=" ++ st[\note]).postln;
            1.exit;
        };
    };
    "BASS_HIGH_ZONE_OK".postln;

    #["euclidean", "arp", "ambient", "mutate", "clear"].do { |p|
        ScStepSeq.applyPatternPreset(p);
    };
    "ALL_PRESETS_OK".postln;
    0.exit;
    )
    """
    out = _run_sclang(tmp_path, sc_code, udp_port=57173, ide_name="scqt", timeout_s=25)
    assert "RANDOMIZE_50_OK" in out, out
    assert "BASS_HIGH_ZONE_OK" in out, out
    assert "ALL_PRESETS_OK" in out, out

    seq_cpp = (Path(REPO_ROOT) / "editors" / "sc-ide" / "widgets" / "step_seq_widget.cpp").read_text(encoding="utf-8")
    assert 'mRandomizeBtn = new QPushButton(tr("Randomize"));' in seq_cpp
    assert 'sendLangRequest(QStringLiteral("stepSeqPreset"), QStringLiteral("randomize"));' in seq_cpp


# ============================================================================
# 7. RAG Feeder Multi-Block Suggestion & Gate-1 Fallback
# ============================================================================

def test_rag_feeder_6_blocks_all_suggested_including_gate2_fallback(monkeypatch, tmp_path):
    logs_dir = tmp_path / "use-logs"
    kb_dir = tmp_path / "knowledge_base"
    logs_dir.mkdir(parents=True, exist_ok=True)
    kb_dir.mkdir(parents=True, exist_ok=True)
    pending_path = logs_dir / ".pending_rag_blocks.json"
    if pending_path.exists():
        pending_path.unlink()

    monkeypatch.setattr(gui_backend.utils, "LOGS_DIR", str(logs_dir))
    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(kb_dir))

    import rag_engine
    monkeypatch.setattr(rag_engine, "count_chunks_for_text", lambda txt: max(1, len(txt) // 500))

    blocks = [
        ("append", "A1 drone", "(\nNdef(\\a1Drone, { Pan2.ar(SinOsc.ar(110) * 0.1, 0) }).play;\n)", True),
        ("generate", "G2 bells", "(\nNdef(\\g2Bell, { Pan2.ar(SinOsc.ar(440) * 0.1, 0) }).play;\n)", True),
        ("compose", "C3 sede vermelha", "(\ns.waitForBoot({\n    Ndef(\\c3Vento, { Pan2.ar(PinkNoise.ar(0.05), 0) }).play;\n    Tdef(\\c3Seq, { 1.wait; }).play;\n});\n)", False),
        ("design", "D4 acid synth", "(\nSynthDef(\\d4Acid, { |out=0, freq=220| Out.ar(out, Pan2.ar(Saw.ar(freq) * 0.1, 0)) }).add;\nMIDIdef.noteOn(\\d4On, { |vel, num| Synth(\\d4Acid, [\\freq, num.midicps]) });\n)", False),
        ("append", "A5 pulse", "(\nNdef(\\a5Pulse, { Pan2.ar(Pulse.ar(80) * 0.08, 0) }).play;\n)", True),
        ("compose", "C6 finale", "(\nNdef(\\c6Final, { Pan2.ar(SinOsc.ar(330) * 0.1, 0) }).play;\nTdef(\\c6Cue, { 0.5.wait; }).play;\n)", True),
    ]

    for mode, prompt, code, gate2_ok in blocks:
        res = gui_backend.cmd_queue_rag_block({
            "code": code,
            "prompt": prompt,
            "origin_mode": mode,
            "val_server_verified": gate2_ok,
            "active_file": "stress_session.scd",
        })
        assert res["status"] == "queued", f"Failed to queue {prompt}: {res}"

    pending_path = logs_dir / ".pending_rag_blocks.json"
    pending = json.loads(pending_path.read_text(encoding="utf-8"))
    assert len(pending) == 6, f"Expected all 6 blocks queued, got {len(pending)}"
    assert [p["prompt"] for p in pending] == [b[1] for b in blocks]
    assert pending[2]["val_server_verified"] is False
    assert pending[3]["val_server_verified"] is False

    cpp_text = (Path(REPO_ROOT) / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp").read_text(encoding="utf-8")
    assert "if (!valid && !item.alreadyValidatedGate1)" in cpp_text
    assert "keeping as Pending Val for shutdown RAG feeder" in cpp_text
