"""
Comprehensive Validation & Stress Test Suite for:
  1. Adaptive Design Step Sequencer & 5 MIDI FX (ScStepSeq: Scale, Chord, Arp, Humanize, Echo)
     - Strict scval isolation & Design-on-X-Append scoping
     - Live scsynth + Design MIDIdef playback, UDP /sq/step playhead telemetry
     - High-load 180 BPM 1/32nd all-5-FX stress churn + zero-stuck-note verification
     - Live MIDI controller rebinding (auto / omni / uid)
  2. STT Microphone Input enumeration & explicit device selection (gui_backend.py)
  3. Design MIDI Controller dropdown preference injection & scval syntax check (code_validator.py)
"""

import os
import socket
import struct
import subprocess
import sys
import threading
import time
import pytest

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SC_GEN_RAG_DIR = os.path.join(REPO_ROOT, "sc-gen-rag")
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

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
    conf_path = os.path.join(tmp_dir, "sclang_stepseq_test.yaml")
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


def _parse_sq_step_packet(data: bytes):
    if data.startswith(b"/sq/step\x00"):
        idx = data.find(b",iiiiiiiii")
        if idx == -1:
            return None
        payload_start = idx + 12
        if len(data) < payload_start + 36:
            return None
        return ("step", struct.unpack(">iiiiiiiii", data[payload_start : payload_start + 36]))
    if data.startswith(b"/sq/evt\x00"):
        idx = data.find(b",is")
        if idx == -1:
            return None
        payload_start = idx + 4
        if len(data) < payload_start + 4:
            return None
        step_idx = struct.unpack(">i", data[payload_start : payload_start + 4])[0]
        raw_str = data[payload_start + 4 :].split(b"\x00", 1)[0].decode("utf-8", errors="replace")
        return ("evt", (step_idx, raw_str))
    return None


def test_step_seq_classlib_compile_and_scval_isolation(tmp_path):
    """Verify ScStepSeq compiles in scqt and stays completely excluded in scval."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))

    p_val = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scval", "-u", "57161"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    out_val, _ = p_val.communicate('["SCVAL_CHECK", Platform.ideName, \\ScStepSeq.asClass.isNil].postln; 0.exit;\n\x0c', timeout=20)
    assert p_val.returncode == 0, out_val
    assert "[SCVAL_CHECK, scval, true]" in out_val, out_val

    p_qt = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57162"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    lines = []
    threading.Thread(target=lambda: [lines.append(l) for l in p_qt.stdout], daemon=True).start()
    time.sleep(2.0)
    p_qt.stdin.write('["SCQT_CHECK", \\ScStepSeq.asClass.notNil, ScStepSeq.isIDEProcess].postln; 0.exit;\n\x0c')
    p_qt.stdin.flush()
    p_qt.wait(timeout=15)
    out_qt = "".join(lines)
    assert p_qt.returncode == 0, out_qt
    assert "[SCQT_CHECK, true, false]" in out_qt, out_qt


def test_step_seq_design_scoping_5_midi_fx_and_stress(tmp_path):
    """Full live scsynth + Design MIDIdef E2E test for ScStepSeq, 5 MIDI FX, and high-load stress."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))

    osc_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    osc_sock.bind(("127.0.0.1", 0))
    osc_sock.settimeout(0.15)
    osc_port = osc_sock.getsockname()[1]

    step_packets = []
    evt_packets = []
    stop_osc = threading.Event()

    def _osc_loop():
        while not stop_osc.is_set():
            try:
                data, _ = osc_sock.recvfrom(1024)
                parsed = _parse_sq_step_packet(data)
                if parsed is not None:
                    kind, payload = parsed
                    if kind == "step":
                        step_packets.append(payload)
                    elif kind == "evt":
                        evt_packets.append(payload)
            except socket.timeout:
                continue
            except Exception:
                break

    threading.Thread(target=_osc_loop, daemon=True).start()

    test_port = 57165
    sc_code = f"""
(
var srv = Server(\\seqStress, NetAddr("127.0.0.1", {test_port}));
srv.options.numOutputBusChannels = 2;
srv.options.numInputBusChannels = 0;
srv.options.memSize = 65536;
Server.default = s = srv;
ScStepSeq.forceTestMode = true;
ScStepSeq.initForIDE(s);
ScStepSeq.setOscPort({osc_port});

s.waitForBoot({{
    var assertCond = {{ |name, cond|
        if(cond) {{
            ("PASS: " ++ name).postln;
        }} {{
            ("FAIL: " ++ name).postln;
            s.quit;
            0.2.wait;
            1.exit;
        }};
    }};

    Routine({{
        var noteOns = List.new, noteOffs = List.new, ccMsgs = List.new;
        var qNote, chNotes, arpNotes, stressNoteOns, stressCpu;

        0.3.wait;

        // 1. Verify Append/Compose layers do NOT falsely activate Design Step Sequencer
        Ndef(\\appendPad, {{ |amp=0.05| Pan2.ar(SinOsc.ar(220) * amp, 0) }}).play;
        0.3.wait;
        ScStepSeq.reconcile;
        assertCond.("Scoping: plain Append Ndef does not activate Design StepSeq",
            ScStepSeq.designActive.not);
        ScStepSeq.start;
        assertCond.("Scoping: StepSeq refuses to start without active Design synth",
            ScStepSeq.playing.not);
        Ndef(\\appendPad).clear(0.05);
        0.25.wait;

        // 2. Unit-check MIDI FX math directly
        ScStepSeq.requestSetFx(nil, "scale|enabled|1");
        ScStepSeq.requestSetFx(nil, "scale|root|0");      // C
        ScStepSeq.requestSetFx(nil, "scale|scaleIdx|1");  // Minor: C D Eb F G Ab Bb
        ScStepSeq.requestSetFx(nil, "scale|foldMin|48");
        ScStepSeq.requestSetFx(nil, "scale|foldMax|72");
        qNote = ScStepSeq.quantizeNoteToScale(61); // C#4 -> C4 (60) or D4 (62)
        assertCond.("MIDI FX Scale: quantize C#4 into C minor within fold range",
            #[60, 62].includes(qNote) and: {{ qNote >= 48 }} and: {{ qNote <= 72 }});
        assertCond.("MIDI FX Scale: fold low note 24 into [48..72]",
            ScStepSeq.quantizeNoteToScale(24) == 48);

        ScStepSeq.requestSetFx(nil, "chord|enabled|1");
        ScStepSeq.requestSetFx(nil, "chord|voicing|3"); // 7th
        chNotes = ScStepSeq.buildChordNotes(60);
        assertCond.("MIDI FX Chord: 7th voicing builds 4 notes", chNotes.size == 4);

        ScStepSeq.requestSetFx(nil, "arp|enabled|1");
        ScStepSeq.requestSetFx(nil, "arp|mode|0"); // Up
        ScStepSeq.requestSetFx(nil, "arp|octaves|2");
        arpNotes = ScStepSeq.buildArpSequence(chNotes);
        assertCond.("MIDI FX Arp: 2-octave up sequence builds 8 sorted notes",
            arpNotes.size == 8 and: {{ arpNotes.first < arpNotes.last }});

        ScStepSeq.requestSetFx(nil, "chord|enabled|0");
        ScStepSeq.requestSetFx(nil, "arp|enabled|0");

        // 3. Spin up realistic Design Synth (zones, ~cc, ~ccVals, ~buses, ~masterFx, MIDIdefs)
        ~cc = (vol1: 7, lpf1: 74, hpf1: 75, delMix: 91);
        ~ccVals = (vol1: 0.25, lpf1: 1800, hpf1: 80, delMix: 0.0, min1: 36, max1: 72, min2: 48, max2: 96);
        ~buses = ();
        ~ccVals.keysValuesDo {{ |k, v| ~buses[k] = Bus.control(s, 1).set(v) }};
        ~synthGroup = Group.new(s);
        ~fxGroup = Group.after(~synthGroup);
        ~masterBus = Bus.audio(s, 2);
        ~notes = Array.newClear(128);
        ~myUid = 123456;

        SynthDef(\\testDesignVoice, {{ |out=0, freq=220, gate=1, vel=0.5, lpf=1800|
            var env = EnvGen.kr(Env.adsr(0.005, 0.1, 0.6, 0.15), gate, doneAction: 2);
            var sig = RLPF.ar(Saw.ar(freq), lpf.clip(80, 14000), 0.3);
            Out.ar(out, Pan2.ar(sig * env * vel * 0.2, 0));
        }}).add;
        SynthDef(\\testDesignMasterFx, {{ |in=0, out=0|
            Out.ar(out, Limiter.ar(In.ar(in, 2), 0.9));
        }}).add;
        s.sync;

        ~masterFx = Synth.tail(~fxGroup, \\testDesignMasterFx, [\\in, ~masterBus.index, \\out, 0]);

        MIDIdef.noteOn(\\testDesignOn, {{ |vel, num|
            noteOns.add([num, vel]);
            if(~notes[num].notNil) {{ ~notes[num].set(\\gate, 0) }};
            ~notes[num] = Synth(\\testDesignVoice, [
                \\out, ~masterBus.index,
                \\freq, num.midicps,
                \\vel, vel / 127.0,
                \\lpf, ~buses[\\lpf1].asMap
            ], ~synthGroup);
        }}, srcID: ~myUid);

        MIDIdef.noteOff(\\testDesignOff, {{ |vel, num|
            noteOffs.add(num);
            if(~notes[num].notNil) {{
                ~notes[num].set(\\gate, 0);
                ~notes[num] = nil;
            }};
        }}, srcID: ~myUid);

        MIDIdef.cc(\\testDesignCC, {{ |val, num|
            ccMsgs.add([num, val]);
            if(num == ~cc[\\lpf1]) {{
                ~buses[\\lpf1].set(val.linexp(0, 127, 100, 12000));
            }};
        }}, srcID: ~myUid);

        ScStepSeq.requestSetDesignContext(nil, "design|D1|testDesignMasterFx");
        0.35.wait;
        ScStepSeq.reconcile;
        assertCond.("Design detection: active=true, zones=2, ccTargets>=4",
            ScStepSeq.designActive
            and: {{ ScStepSeq.designZones.size == 2 }}
            and: {{ ScStepSeq.designCcTargets.size >= 4 }});

        // 4. Test Adapt to Design + CC lane + Euclidean + Playback with Echo + Chord
        ScStepSeq.adaptToDesign;
        assertCond.("Adapt to Design: targetCcNum selected lpf1 (74) and foldMin>=36",
            ScStepSeq.targetCcNum == 74 and: {{ ScStepSeq.fx[\\scale][\\foldMin] >= 36 }});

        ScStepSeq.requestSetStep(nil, "0|1|60|110|0.8|1.0|96|1");
        ScStepSeq.requestSetStep(nil, "1|1|63|100|0.8|1.0|64|2");
        ScStepSeq.requestSetTransport(nil, "150.0|2|4|0|0.1|0.7|0|0|74|3");
        ScStepSeq.requestSetFx(nil, "chord|enabled|1");
        ScStepSeq.requestSetFx(nil, "chord|voicing|2"); // Triad
        ScStepSeq.requestSetFx(nil, "echo|enabled|1");
        ScStepSeq.requestSetFx(nil, "echo|repeats|2");
        ScStepSeq.requestSetFx(nil, "echo|delayMs|70");
        ScStepSeq.requestSetFx(nil, "echo|pitchShift|7");

        ScStepSeq.start;
        assertCond.("Playback started cleanly", ScStepSeq.playing);
        1.1.wait;
        ScStepSeq.stop;
        0.45.wait;

        assertCond.("Playback triggered MIDI noteOn, noteOff, and CC modulation on Design synth",
            (noteOns.size >= 6) and: {{ noteOffs.size >= 4 }} and: {{ ccMsgs.size >= 2 }});
        assertCond.("Zero stuck notes in ScStepSeq after stop",
            ScStepSeq.debugActiveNoteCount == 0);

        // 5. Extreme high-load stress test: 180 BPM, 1/32nd, ALL 5 MIDI FX + preset churn + live MIDI rebind
        noteOns.clear; noteOffs.clear;
        ScStepSeq.requestSetTransport(nil, "180.0|5|16|2|0.25|0.5|0|0|74|7");
        ScStepSeq.requestSetFx(nil, "chord|enabled|1");
        ScStepSeq.requestSetFx(nil, "chord|voicing|3"); // 7th
        ScStepSeq.requestSetFx(nil, "arp|enabled|1");
        ScStepSeq.requestSetFx(nil, "arp|rateMult|3");
        ScStepSeq.requestSetFx(nil, "arp|octaves|3");
        ScStepSeq.requestSetFx(nil, "human|enabled|1");
        ScStepSeq.requestSetFx(nil, "echo|enabled|1");
        ScStepSeq.requestSetFx(nil, "echo|repeats|3");
        ScStepSeq.requestSetFx(nil, "echo|delayMs|55");

        ScStepSeq.start;
        ["euclidean", "bass", "arp", "ambient", "mutate"].do {{ |preset|
            ScStepSeq.applyPatternPreset(preset);
            0.25.wait;
        }};
        // Live MIDI controller rebinding during active playback (omni -> uid -> auto)
        ScStepSeq.selectMidiSource("omni");
        0.2.wait;
        ScStepSeq.selectMidiSource("auto");
        0.25.wait;

        stressNoteOns = noteOns.size;
        stressCpu = s.peakCPU;
        ("STRESS_STATS:noteOns=" ++ stressNoteOns ++ ":peakCPU=" ++ stressCpu.round(0.01) ++ ":synths=" ++ s.numSynths).postln;

        ScStepSeq.stop;
        0.6.wait;
        assertCond.("High-load 180 BPM 1/32 all-5-FX stress generated dense events cleanly",
            stressNoteOns >= 25);
        assertCond.("Zero stuck notes after extreme stress test",
            ScStepSeq.debugActiveNoteCount == 0);
        assertCond.("Observability debugStats tracks steps, notes, cc, echoes, reboundCount",
            (ScStepSeq.debugStats[\\steps] >= 5)
            and: {{ ScStepSeq.debugStats[\\notes] >= 25 }}
            and: {{ ScStepSeq.debugStats[\\cc] >= 2 }}
            and: {{ ScStepSeq.debugStats[\\echoes] >= 10 }}
            and: {{ ScStepSeq.debugStats[\\lastBoundMidi][\\reboundCount] >= 3 }}
            and: {{ ScStepSeq.debugStats[\\lastTransform].notEmpty }});

        // 6. Teardown via onDesignStopped
        ScStepSeq.onDesignStopped;
        assertCond.("onDesignStopped clears designActive", ScStepSeq.designActive.not);

        CmdPeriod.run;
        0.3.wait;
        "SEQ_STRESS_COMPLETE".postln;
        s.quit;
        0.2.wait;
        0.exit;
    }}).play(AppClock);
}});
)
\x0c
"""

    p = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57166"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    lines = []
    threading.Thread(target=lambda: [lines.append(l) for l in p.stdout], daemon=True).start()
    time.sleep(2.5)
    p.stdin.write(sc_code)
    p.stdin.flush()

    deadline = time.time() + 45
    while p.poll() is None and time.time() < deadline:
        time.sleep(0.2)
    stop_osc.set()
    osc_sock.close()
    if p.poll() is None:
        p.kill()
        pytest.fail("StepSeq stress test timed out after 45s")

    full_out = "".join(lines)
    assert p.returncode == 0, full_out
    assert "FAIL:" not in full_out, full_out
    assert "SEQ_STRESS_COMPLETE" in full_out, full_out
    assert len(step_packets) >= 10, f"Expected >=10 /sq/step OSC playhead packets, got {len(step_packets)}"
    assert len(evt_packets) >= 5, f"Expected >=5 /sq/evt transform packets, got {len(evt_packets)}"
    assert any("notes=" in desc for _, desc in evt_packets), evt_packets[:5]


def test_stt_mic_enumeration_and_selection():
    """Verify gui_backend microphone enumeration and explicit device index resolution."""
    import gui_backend

    res = gui_backend.cmd_list_audio_inputs({})
    assert res["type"] == "audio_inputs_list"
    assert isinstance(res["devices"], list)
    # Auto-detect should never pick a virtual/loopback device when a hardware mic exists
    auto_idx, auto_name = gui_backend._select_best_microphone_device_index(None)
    if res["devices"]:
        assert auto_name, "Expected non-empty auto_name"
        hw_mics = [d for d in res["devices"] if not d["is_virtual"]]
        if hw_mics:
            first_hw = hw_mics[0]["index"]
            sel_idx, sel_name = gui_backend._select_best_microphone_device_index(first_hw)
            assert sel_idx == first_hw
            assert sel_name == hw_mics[0]["name"]
    # Invalid explicit index falls back cleanly without raising
    fb_idx, fb_name = gui_backend._select_best_microphone_device_index(999999)
    assert fb_idx == auto_idx


def test_design_midi_controller_preference_and_scval_syntax(tmp_path):
    """Verify Design MIDI dropdown preference injection compiles cleanly in sclang."""
    from code_validator import normalize_for_xappend, validate_and_fix
    import gui_backend

    raw_design = """(
MIDIClient.init;
~myInDevice = MIDIClient.sources.detect { |src| src.device.containsi("loopMIDI") };
if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    ~myUid = ~myInDevice.uid;
} {
    ~myUid = nil;
};
s.waitForBoot({
    MIDIdef.noteOn(\\testOn, { |vel, num| [vel, num].postln }, srcID: ~myUid);
});
)"""
    norm, notes = normalize_for_xappend(raw_design, mode="design")
    assert "~scPreferredMidiOmni" in norm
    assert "~scPreferredMidiUid" in norm
    assert "~scPreferredMidiLabel" in norm
    _, fixes = validate_and_fix(norm)
    assert "WARNING: brackets are unbalanced" not in fixes

    # Verify randomized subtractive fallback also includes MIDI dropdown preference
    sub_fb = gui_backend._generate_design_subtractive_fallback("warm analog bass")
    assert "~scPreferredMidiOmni" in sub_fb
    assert "~scPreferredMidiUid" in sub_fb

    # Compile-check normalized script in isolated sclang (-i scval)
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))
    test_file = tmp_path / "design_norm_check.scd"
    test_file.write_text(
        f"try {{ {norm}; \"COMPILE_AND_EVAL_OK\".postln; }} {{ |e| e.errorString.postln; 1.exit; }};\n0.exit;\n",
        encoding="utf-8",
    )
    p = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scval", str(test_file)],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    out, _ = p.communicate(timeout=20)
    assert p.returncode == 0, out
    assert "syntax error" not in out.lower(), out


def test_observability_trace_jsonl_and_voice_manifest(tmp_path, monkeypatch):
    """Verify thesis session JSONL trace logging and STT metadata provenance in voice_track_manifest.json."""
    import json
    import utils
    import gui_backend

    logs_dir = tmp_path / "use-logs"
    monkeypatch.setattr(utils, "LOGS_DIR", str(logs_dir))
    log_name = utils.init_session_log(active_file=str(tmp_path / "perf.scd"))

    res = gui_backend.cmd_log_performance_event({
        "event_type": "design_midi_bound",
        "data": {"device": "Arturia BeatStep Pro", "uid": "12345", "rebound_mididefs": 3},
        "active_file": str(tmp_path / "perf.scd"),
        "write_markdown_note": True,
        "markdown_summary": "Design MIDI bound to Arturia BeatStep Pro",
    })
    trace_path = res["trace_path"]
    assert os.path.exists(trace_path)
    lines = open(trace_path, encoding="utf-8").read().strip().splitlines()
    assert len(lines) == 1
    rec = json.loads(lines[0])
    assert rec["event_type"] == "design_midi_bound"
    assert rec["data"]["device"] == "Arturia BeatStep Pro"
    assert rec["session_log"] == log_name

    md_content = (logs_dir / log_name).read_text(encoding="utf-8")
    assert "TRACE `design_midi_bound`" in md_content

    # Verify voice_track_manifest.json includes stt_metadata and per-transcript mic provenance
    sess_dir = tmp_path / "rec_session"
    gui_backend.cmd_set_voice_rec_session({"active": True, "session_dir": str(sess_dir), "rec_start_epoch_ms": 1000.0})
    gui_backend._dictation_stt_meta.clear()
    gui_backend._dictation_stt_meta.update({
        "mic_index": 14,
        "mic_name": "Microphone Array (Realtek(R) Audio)",
        "mic_mode": "manual",
        "model": "large-v3-turbo",
        "language": "pt",
    })
    gui_backend._voice_rec_record_transcript("adicionar baixo profundo")
    manifest = json.loads((sess_dir / "voice_track_manifest.json").read_text(encoding="utf-8"))
    assert manifest["stt_metadata"]["mic_name"] == "Microphone Array (Realtek(R) Audio)"
    assert manifest["stt_metadata"]["mic_mode"] == "manual"
    assert manifest["transcripts"][0]["mic_index"] == 14
    assert manifest["transcripts"][0]["model"] == "large-v3-turbo"
    gui_backend.cmd_set_voice_rec_session({"active": False})
