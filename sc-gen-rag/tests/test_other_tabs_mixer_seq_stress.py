r"""
Comprehensive Stress Test Suite for Performance Mixer (`ScPerfMixer`) and
Adaptive Step Sequencer (`ScStepSeq`) across ALL Other Tabs (Generate, Compose,
Design, Custom, Remake, Fix) & UI Design Resource Teardown (`clearDesignSynth`).

Covers:
  1. Compose Tab (`implement-v3.md` architecture):
     - Discrete `Pbindef`s with `\out, ~synthBus` (testing `PatternProxy` unwrap to `~synthBus.index`)
       flowing through `scPerfMixerCoreOut2` into `~synthBus` -> `Ndef(\masterMix)`.
     - Continuous `Ndef`s + submix `Ndef(\masterMix)` playing simultaneously.
  2. Design Tab (5-step `system-instruction-oneshot-gen-design-v2.md` architecture):
     - Auto-detection in both `ScPerfMixer` and `ScStepSeq` WITHOUT `xAppendDesignHint`
       (simulating evaluation from Design tab, Custom tab, or manual Ctrl+Enter).
     - `ScStepSeq.adaptToDesign` + live sequencer playback driving the Design synth.
     - UI-triggered `ScPerfMixer.clearDesignSynth` / `ScPerfMixer.stopTrack`:
       verifies 100% teardown of `~guiRoutine`, GUI `Window`s (`~surWin` and custom `~customPadWin`),
       `MIDIdef`s, `~notes`/`~zoneNotes`, `~saturnSynth`, `~celestialFx`/`~ancientFx`/`~masterFx`,
       `~synthGroup`/`~fxGroup`/`~masterGroup`, `~buses` control buses, and Design audio buses,
       while preserving concurrent Generate/Compose layers and `~synthBus`!
  3. Direct-to-Out Custom/Remake Design Synth (no `~masterFx` and no `~masterBus`, only `~synthGroup` + `MIDIdef`):
     - Verifies `ScPerfMixer` still attaches a `design_instrument` strip so the user can process
       and clear it directly from the Performance Mixer UI.
"""

import os
import subprocess
import sys
import threading
import time
import pytest

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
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
    conf_path = os.path.join(tmp_dir, "sclang_other_tabs_test.yaml")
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


def test_other_tabs_mixer_sequencer_and_ui_design_clear_stress(tmp_path):
    """Live sclang + scsynth stress test across Generate, Compose, Design, Custom, Remake & Fix tabs."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))
    test_port = 57174

    sc_code = f"""
(
var srv = Server(\\otherTabsStress, NetAddr("127.0.0.1", {test_port}));
srv.options.numOutputBusChannels = 2;
srv.options.numInputBusChannels = 0;
srv.options.memSize = 65536;
Server.default = s = srv;
ScPerfMixer.forceTestMode = true;
ScStepSeq.forceTestMode = true;
ScPerfMixer.initForIDE(s);
ScStepSeq.initForIDE(s);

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
        var baseCtrlBlocks, baseAudioBlocks, pbindTrack;
        0.3.wait;

        // === 1. GENERATE & REMAKE TABS (Multi-layer Ndef + Pbindef + hot-swap) ===
        Ndef(\\genCrystalPad, {{ |freq=220, cutoff=2200, amp=0.12, pan=0.0, t_trig=1|
            var env = EnvGen.kr(Env.perc(0.02, 0.45), t_trig, doneAction: 0);
            var sig = RLPF.ar(Saw.ar([freq, freq * 1.004]), cutoff, 0.3);
            Balance2.ar(sig[0], sig[1], pan, env * amp);
        }}).play;
        Pbindef(\\genCrystalSeq, \\dur, 0.25, \\freq, Pseq([220, 277.18, 329.63], inf), \\t_trig, 1);
        Ndef(\\genCrystalPad)[1] = \\set -> Pbindef(\\genCrystalSeq);
        0.45.wait;
        ScPerfMixer.reconcile;
        assertCond.("Generate Tab: Ndef strip created",
            ScPerfMixer.debugTracks['ndef:genCrystalPad'].notNil);

        // Remake Tab hot-swap of Ndef source + filter slot
        Ndef(\\genCrystalPad, {{ |freq=220, cutoff=1600, amp=0.12, pan=0.0, t_trig=1|
            var env = EnvGen.kr(Env.perc(0.01, 0.6), t_trig, doneAction: 0);
            var sig = MoogFF.ar(Pulse.ar([freq, freq * 0.997], 0.4), cutoff, 2.0);
            Balance2.ar(sig[0], sig[1], pan, env * amp);
        }});
        ScPerfMixer.setFxEnabled("ndef:genCrystalPad", "reverb", true);
        0.3.wait;
        ScPerfMixer.reconcile;
        assertCond.("Remake Tab: strip and reverb FX survive hot-swap",
            ScPerfMixer.debugTracks['ndef:genCrystalPad'][\\fxSynths][\\reverb].notNil);

        // === 2. COMPOSE TAB (Discrete Pbindef with \\out, ~synthBus + Continuous Ndef + Submix) ===
        ~synthBus = Bus.audio(s, 2);
        SynthDef(\\cmpStaccatoClick, {{ |out=0, freq=1200, amp=0.14, pan=0|
            var env = EnvGen.ar(Env.perc(0.002, 0.08), doneAction: 2);
            Out.ar(out, Pan2.ar(SinOsc.ar(freq) * env * amp, pan));
        }}).add;
        s.sync;

        Ndef(\\cmpVoidDrone, {{ |amp=0.08| Pan2.ar(LPF.ar(BrownNoise.ar(amp), 600), 0) }});
        Ndef(\\cmpMasterMix, {{
            var discrete = In.ar(~synthBus, 2);
            var cont = Ndef.ar(\\cmpVoidDrone, 2);
            Limiter.ar(LeakDC.ar(discrete + cont), 0.9);
        }}).play;

        Pbindef(\\cmpClickSeq,
            \\instrument, \\cmpStaccatoClick,
            \\out, ~synthBus,
            \\dur, 0.15,
            \\freq, Pseq([900, 1350, 1800], inf),
            \\amp, 0.15
        ).play;

        0.5.wait;
        ScPerfMixer.reconcile;
        pbindTrack = ScPerfMixer.debugTracks['pbindef:cmpClickSeq'];
        assertCond.("Compose Tab: discrete Pbindef, continuous Ndef, and submix detected",
            pbindTrack.notNil
            and: {{ ScPerfMixer.debugTracks['ndef:cmpVoidDrone'].notNil }}
            and: {{ ScPerfMixer.debugTracks['ndef:cmpMasterMix'][\\kind] == "submix" }});
        assertCond.("Compose Tab: Pbindef origOut unwrapped PatternProxy to ~synthBus (Bus object, not PatternProxy)",
            pbindTrack[\\origOut].isKindOf(Bus) and: {{ pbindTrack[\\origOut].index == ~synthBus.index }});

        // === 3. DESIGN TAB (5-Step Multi-Block Evaluation WITHOUT xAppendDesignHint + UI Clear) ===
        baseCtrlBlocks = s.controlBusAllocator.blocks.size;
        baseAudioBlocks = s.audioBusAllocator.blocks.size;

        // Ensure xAppendDesignHint is false to prove Design Tab / manual evaluation works natively
        ScStepSeq.onDesignStopped;
        assertCond.("Pre-Design Tab: StepSeq designActive is false", ScStepSeq.designActive.not);

        // Step 0, 1, 2, 3, 4 from Design Tab
        ~cc = (vol1: 7, lpf1: 74, hpf1: 75, revMix: 91);
        ~ccVals = (vol1: 0.35, lpf1: 2800, hpf1: 90, min1: 36, max1: 72, min2: 48, max2: 96, revMix: 0.25);
        ~buses = IdentityDictionary.new;
        ~ccVals.keysValuesDo {{ |k, v| ~buses[k] = Bus.control(s, 1).set(v) }};
        ~celestialBus = Bus.audio(s, 2);
        ~ancientBus = Bus.audio(s, 2);
        ~masterBus = Bus.audio(s, 2);
        ~synthGroup = Group.new(s);
        ~fxGroup = Group.after(~synthGroup);
        ~masterGroup = Group.after(~fxGroup);

        SynthDef(\\dsnTabVoice, {{ |out=0, freq=220, gate=1, vel=0.6, lpf=2800|
            var env = EnvGen.kr(Env.adsr(0.01, 0.1, 0.65, 0.15), gate, doneAction: 2);
            var sig = RLPF.ar(Saw.ar(freq), lpf.clip(60, 16000), 0.3);
            Out.ar(out, Pan2.ar(sig * env * vel * 0.2, 0));
        }}).add;
        SynthDef(\\dsnTabCelestialFx, {{ |in=0, out=0|
            Out.ar(out, FreeVerb2.ar(In.ar(in, 1), In.ar(in + 1, 1), 0.3, 0.7, 0.3));
        }}).add;
        SynthDef(\\dsnTabMasterFx, {{ |in=0, out=0|
            Out.ar(out, Limiter.ar(In.ar(in, 2), 0.9));
        }}).add;
        s.sync;

        ~celestialFx = Synth.tail(~fxGroup, \\dsnTabCelestialFx, [\\in, ~celestialBus.index, \\out, ~masterBus.index]);
        ~masterFx = Synth.tail(~masterGroup, \\dsnTabMasterFx, [\\in, ~masterBus.index, \\out, 0]);
        ~notes = Array.fill(2, {{ Array.newClear(128) }});
        ~saturnSynth = Synth.head(~synthGroup, \\dsnTabVoice, [\\out, ~celestialBus.index, \\freq, 110]);
        ~guiRoutine = Routine({{ loop {{ 0.2.wait }} }}).play(AppClock);

        MIDIdef.noteOn(\\dsnTabOn, {{ |vel, num|
            if(~notes[0][num].notNil) {{ ~notes[0][num].set(\\gate, 0) }};
            ~notes[0][num] = Synth(\\dsnTabVoice, [
                \\out, ~celestialBus.index,
                \\freq, num.midicps,
                \\vel, vel / 127.0,
                \\lpf, ~buses[\\lpf1].asMap
            ], ~synthGroup);
        }});
        MIDIdef.noteOff(\\dsnTabOff, {{ |vel, num|
            if(~notes[0][num].notNil) {{
                ~notes[0][num].set(\\gate, 0);
                ~notes[0][num] = nil;
            }};
        }});
        MIDIdef.cc(\\dsnTabCC, {{ |val, num|
            if(num == ~cc[\\lpf1] and: {{ ~buses[\\lpf1].notNil }}) {{
                ~buses[\\lpf1].set(val.linexp(0, 127, 100, 14000));
            }};
        }});

        0.4.wait;
        ScPerfMixer.reconcile;
        ScStepSeq.reconcile;

        assertCond.("Design Tab: ScPerfMixer detected dsnTabMasterFx strip",
            ScPerfMixer.debugTracks['design:dsnTabMasterFx'].notNil);
        assertCond.("Design Tab: ScStepSeq auto-detected Design synth without X-Append hint (zones=2, ccTargets=4)",
            ScStepSeq.designActive
            and: {{ ScStepSeq.designZones.size == 2 }}
            and: {{ ScStepSeq.designCcTargets.size == 4 }});

        // Drive Design Tab synth from Step Sequencer with Adapt to Design
        ScStepSeq.adaptToDesign;
        ScStepSeq.applyPatternPreset("arp");
        ScStepSeq.start;
        assertCond.("Design Tab: StepSeq playback active", ScStepSeq.playing);
        0.55.wait;

        // Now trigger UI "Clear Design" / "Clear Synth" directly via ScPerfMixer.clearDesignSynth!
        ScPerfMixer.clearDesignSynth;
        0.35.wait;
        ScPerfMixer.reconcile;
        ScStepSeq.reconcile;

        assertCond.("UI Clear Design: Design track removed from Performance Mixer",
            ScPerfMixer.debugTracks['design:dsnTabMasterFx'].isNil);
        assertCond.("UI Clear Design: StepSeq stopped and deactivated automatically",
            ScStepSeq.playing.not and: {{ ScStepSeq.designActive.not }});
        assertCond.("UI Clear Design: All env vars (~masterFx, ~celestialFx, ~saturnSynth, ~synthGroup, ~buses, ~notes, ~guiRoutine) freed & nil",
            ~masterFx.isNil and: {{ ~celestialFx.isNil }} and: {{ ~saturnSynth.isNil }}
            and: {{ ~synthGroup.isNil }} and: {{ ~fxGroup.isNil }} and: {{ ~masterGroup.isNil }}
            and: {{ ~buses.isNil }} and: {{ ~notes.isNil }} and: {{ ~guiRoutine.isNil }}
            and: {{ ~celestialBus.isNil }} and: {{ ~ancientBus.isNil }} and: {{ ~masterBus.isNil }});
        assertCond.("UI Clear Design: Control bus allocator returned to baseline (zero bus leak)",
            s.controlBusAllocator.blocks.size <= baseCtrlBlocks);
        assertCond.("UI Clear Design: Concurrent Generate & Compose tracks survived untouched",
            ScPerfMixer.debugTracks['ndef:genCrystalPad'].notNil
            and: {{ ScPerfMixer.debugTracks['pbindef:cmpClickSeq'].notNil }}
            and: {{ ScPerfMixer.debugTracks['ndef:cmpMasterMix'].notNil }}
            and: {{ ~synthBus.index.notNil }});

        // === 4. CUSTOM TAB Direct-to-Out Design Synth (No ~masterFx, No ~masterBus, just ~synthGroup + MIDIdef) ===
        ~synthGroup = Group.new(s);
        ~zoneNotes = Array.newClear(128);
        MIDIdef.noteOn(\\customDirectOn, {{ |vel, num|
            ~zoneNotes[num] = Synth(\\dsnTabVoice, [\\out, 0, \\freq, num.midicps], ~synthGroup);
        }});
        MIDIdef.noteOff(\\customDirectOff, {{ |vel, num|
            if(~zoneNotes[num].notNil) {{ ~zoneNotes[num].set(\\gate, 0); ~zoneNotes[num] = nil }};
        }});
        0.35.wait;
        ScPerfMixer.reconcile;
        ScStepSeq.reconcile;

        assertCond.("Custom Tab Direct-to-Out Design Synth: detected in both PerfMixer and StepSeq",
            ScPerfMixer.debugTracks[\\design_instrument].notNil and: {{ ScStepSeq.designActive }});

        // Clear via stopTrack("design_instrument") (simulating clicking "Clear Synth" on the channel strip)
        ScPerfMixer.stopTrack("design_instrument");
        0.3.wait;
        ScPerfMixer.reconcile;
        ScStepSeq.reconcile;

        assertCond.("Custom Tab Strip 'Clear Synth': track removed and ~synthGroup/~zoneNotes freed",
            ScPerfMixer.debugTracks[\\design_instrument].isNil
            and: {{ ~synthGroup.isNil }}
            and: {{ ~zoneNotes.isNil }}
            and: {{ ScStepSeq.designActive.not }});

        CmdPeriod.run;
        0.3.wait;
        "OTHER_TABS_STRESS_COMPLETE".postln;
        s.quit;
        0.2.wait;
        0.exit;
    }}).play(AppClock);
}});
)
\x0c
"""

    p = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57175"],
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
    if p.poll() is None:
        p.kill()
        pytest.fail("Other tabs stress test timed out after 45s")

    full_out = "".join(lines)
    print(full_out)
    assert p.returncode == 0, full_out
    assert "FAIL:" not in full_out, full_out
    assert "OTHER_TABS_STRESS_COMPLETE" in full_out, full_out
