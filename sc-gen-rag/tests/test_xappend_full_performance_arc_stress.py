r"""
Full-Arc X-Append Live Performance Stress Test Suite.

Simulates a complete 14-step live performance arc end-to-end against:
  1. code_validator.validate_and_fix + normalize_for_xappend
  2. sc_state_parser.update_composition_state
  3. Real sclang.exe + scsynth.exe (muted headless server on UDP 57135) with
     ScPerfMixer and ScStepSeq active in test mode
  4. Real gui_backend.py --daemon IPC for cancel + reset_composition_state

Performance arc covered:
  1-3.  3 Appends (Ndef + Pbindef + FX slots)
  4.    Design #1 (\designMasterFx) + simulated MIDI keyboard improvisation
  5.    Append #4 tweaking tracks from Appends 1-3 while Design #1 is active
  6.    Compose #1 (SynthDef + standalone Pbindef + Tdef + Ndef)
  7.    Generate #1 (with intentional DSP hazards: GVerb room<1, delay>maxdelay,
        swapped GrainSin args, 4ch Pan2 — verifies validator neutralizes all 4)
  8-9.  2 Cross-cutting Appends modifying global piece parameters
  10.   Design #2 (regenerated with SAME defName \designMasterFx) + ScStepSeq
        adaptive sequencer bind, play, preset switch, and stop
  11.   Generate #2 coexisting with Design #2 + Compose #1 + Appends
  12.   Compose #2 coexisting with all active layers
  13.   Cross-cutting Append finale / ending
  14.   Dictionary-wrapped Design #3 (~rainJoyDesign) + Performance Panic Reset
        + Post-Panic fresh Append recovery
"""

import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time

import pytest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SC_GEN_RAG = REPO_ROOT / "sc-gen-rag"
if str(SC_GEN_RAG) not in sys.path:
    sys.path.insert(0, str(SC_GEN_RAG))

import code_validator
import sc_state_parser


def _find_sclang() -> pathlib.Path | None:
    candidates = [
        REPO_ROOT / "build" / "Install" / "SuperCollider" / "sclang.exe",
        REPO_ROOT / "editors" / "sc-ide" / "Release" / "sclang.exe",
        REPO_ROOT / "lang" / "Release" / "sclang.exe",
    ]
    for p in candidates:
        if p.exists():
            return p
    return None


# ---------------------------------------------------------------------------
# Realistic 14-step performance blocks
# ---------------------------------------------------------------------------

STEP_01_APPEND_STRINGS = r"""(
Ndef(\chamberStrings).fadeTime = 2.0;
Ndef(\chamberStrings, { |freq=220, amp=0.12, pan=0.0, cutoff=2200, rq=0.35, atk=0.25, rel=1.4, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -3), t_trig, doneAction: 0);
    sig = Mix(Saw.ar([freq, freq * 1.004, freq * 0.996])) * 0.33;
    sig = RLPF.ar(sig, cutoff.clip(80, 14000), rq.clip(0.08, 0.95));
    sig = Pan2.ar(LeakDC.ar(sig) * env * amp, pan.clip(-1, 1));
    Limiter.ar(sig, 0.85);
}).play;
Pbindef(\chamberStringsSeq,
    \dur, Pseq([1.0, 0.75, 1.25], inf),
    \freq, Pseq([220, 261.63, 293.66, 329.63], inf),
    \cutoff, Pwhite(1400, 3200, inf),
    \amp, 0.12,
    \t_trig, 1
);
Ndef(\chamberStrings)[1] = \set -> Pbindef(\chamberStringsSeq);
Ndef(\chamberStrings)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.7, 0.8, 0.3) };
Ndef(\chamberStrings).set(\wet10, 0.35);
)"""

STEP_02_APPEND_BASS = r"""(
Ndef(\bassPulse).fadeTime = 1.5;
Ndef(\bassPulse, { |freq=65.41, amp=0.16, pan=0.0, cutoff=680, rq=0.4, atk=0.01, rel=0.45, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
    sig = SinOsc.ar(freq) + (Saw.ar(freq * 2) * 0.25);
    sig = RLPF.ar(sig, cutoff.clip(60, 8000), rq.clip(0.1, 0.9));
    sig = Pan2.ar(LeakDC.ar(sig) * env * amp, pan.clip(-1, 1));
    Limiter.ar(sig, 0.85);
}).play;
Pbindef(\bassPulseSeq,
    \dur, Pseq([0.5, 0.5, 0.25, 0.75], inf),
    \freq, Pseq([65.41, 73.42, 61.74, 82.41], inf),
    \cutoff, Pwhite(420, 1200, inf),
    \amp, 0.16,
    \t_trig, 1
);
Ndef(\bassPulse)[1] = \set -> Pbindef(\bassPulseSeq);
Ndef(\bassPulse)[10] = \filter -> { |in| CombC.ar(in.asArray.wrapAt(0), 0.4, 0.25, 1.2) ! 2 };
Ndef(\bassPulse).set(\wet10, 0.22);
)"""

STEP_03_APPEND_PERC = r"""(
Ndef(\percCall).fadeTime = 1.0;
Ndef(\percCall, { |freq=110, amp=0.18, pan=0.0, cutoff=1800, rq=0.45, atk=0.004, rel=0.18, t_trig=1|
    var env, body, click, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -5), t_trig, doneAction: 0);
    body = SinOsc.ar(freq * EnvGen.kr(Env([2.5, 1.0], [0.03]), t_trig));
    click = BPF.ar(WhiteNoise.ar, cutoff.clip(200, 12000), rq.clip(0.08, 0.9)) * 0.3;
    sig = Pan2.ar(LeakDC.ar(body + click) * env * amp, pan.clip(-1, 1));
    Limiter.ar(sig, 0.85);
}).play;
Pbindef(\percCallSeq,
    \dur, Pseq([0.25, 0.25, 0.5, 0.25, 0.25], inf),
    \freq, Pseq([90, 120, 80, 140], inf),
    \pan, Pwhite(-0.5, 0.5, inf),
    \amp, 0.18,
    \t_trig, 1
);
Ndef(\percCall)[1] = \set -> Pbindef(\percCallSeq);
Ndef(\percCall)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.5, 0.6, 0.35) };
Ndef(\percCall).set(\wet10, 0.2);
)"""

STEP_04_DESIGN_1 = r"""(
~cc = (vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, fxMix: 91, fxDecay: 92);
~ccVals = (vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84, vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96, fxMix: 0.25, fxDecay: 2.5);
~myUid = nil;
s.waitForBoot({
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~notes = Array.fill(2, { Array.newClear(128) });

    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env = EnvGen.kr(Env.adsr(0.01, 0.15, 0.7, 0.25), gate, doneAction: 2);
        var sig = RLPF.ar(Saw.ar(freq), lpf.clip(80, 16000), 0.4);
        sig = HPF.ar(sig, hpf.clip(20, 4000));
        Out.ar(out, Pan2.ar(sig * env * vel * vol * 0.3, pan.clip(-1, 1)));
    }).add;

    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env = EnvGen.kr(Env.adsr(0.005, 0.12, 0.5, 0.2), gate, doneAction: 2);
        var sig = RLPF.ar(Pulse.ar(freq, 0.4), lpf.clip(80, 16000), 0.35);
        sig = HPF.ar(sig, hpf.clip(20, 4000));
        Out.ar(out, Pan2.ar(sig * env * vel * vol * 0.25, pan.clip(-1, 1)));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry = In.ar(inBus, 2);
        var wet = FreeVerb2.ar(dry[0], dry[1], 1.0, fxDecay.linlin(0.2, 8.0, 0.3, 0.92), 0.4);
        var sig = XFade2.ar(dry, wet, (fxMix.clip(0, 1) * 2) - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        [0, 1].do { |z|
            var minK = if(z == 0) { \min1 } { \min2 };
            var maxK = if(z == 0) { \max1 } { \max2 };
            if(num >= ~ccVals[minK] and: { num <= ~ccVals[maxK] }) {
                if(~notes[z][num].notNil) { try { ~notes[z][num].set(\gate, 0) } {} };
                ~notes[z][num] = Synth.head(~synthGroup, [\zone1Voice, \zone2Voice][z], [
                    \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                    \vol, ~buses[("vol" ++ (z + 1)).asSymbol].asMap,
                    \lpf, ~buses[("lpf" ++ (z + 1)).asSymbol].asMap,
                    \hpf, ~buses[("hpf" ++ (z + 1)).asSymbol].asMap,
                    \pan, ~buses[("pan" ++ (z + 1)).asSymbol].asMap
                ]);
            };
        };
    });
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        [0, 1].do { |z|
            if(~notes[z][num].notNil) {
                try { ~notes[z][num].set(\gate, 0) } {};
                ~notes[z][num] = nil;
            };
        };
    });
    MIDIdef.cc(\designCC, { |val, ccNum|
        ~cc.keysValuesDo { |k, num|
            if(num == ccNum and: { ~buses[k].notNil }) {
                ~ccVals[k] = val / 127;
                ~buses[k].set(val / 127);
            };
        };
    });
});
)"""

STEP_05_APPEND_TWEAK_FIRST_THREE = r"""(
Pbindef(\percCallSeq,
    \dur, Pseq([0.125, 0.125, 0.0625, 0.1875], inf),
    \freq, Pwhite(32, 62, inf).collect { |n| n.midicps },
    \amp, Pwhite(0.14, 0.22, inf),
    \t_trig, 1
);
Pbindef(\bassPulseSeq,
    \dur, Pseq([0.125, 0.1875, 0.125, 0.25], inf),
    \freq, Pwhite(28, 48, inf).collect { |n| n.midicps },
    \cutoff, Pexprand(500, 2400, inf),
    \t_trig, 1
);
Ndef(\chamberStrings).xset(\cutoff, 3800, \rq, 0.25);
)"""

STEP_06_COMPOSE_1 = r"""(
s.waitForBoot({
    SynthDef(\compose1Bell, { |out=0, freq=440, amp=0.12, pan=0.0, rel=0.8|
        var env = EnvGen.kr(Env.perc(0.005, rel, 1, -4), doneAction: 2);
        var sig = SinOsc.ar(freq) + (SinOsc.ar(freq * 2.756) * 0.3);
        Out.ar(out, Pan2.ar(sig * env * amp, pan.clip(-1, 1)));
    }).add;
    s.sync;

    Ndef(\compose1Pad).fadeTime = 2.0;
    Ndef(\compose1Pad, { |freq=146.83, amp=0.08, cutoff=1200|
        var sig = RLPF.ar(Saw.ar([freq, freq * 1.006]), cutoff.clip(80, 12000), 0.45);
        Limiter.ar(LeakDC.ar(sig * amp), 0.8);
    }).play;

    Pbindef(\compose1Lead,
        \instrument, \compose1Bell,
        \dur, Pseq([0.5, 0.25, 0.25, 1.0], inf),
        \freq, Pseq([523.25, 659.25, 587.33, 783.99], inf),
        \amp, 0.09,
        \pan, Pwhite(-0.6, 0.6, inf)
    ).play;

    Tdef(\compose1Arc, {
        0.2.wait;
        Ndef(\compose1Pad).xset(\cutoff, 2100);
        0.3.wait;
        Ndef(\compose1Pad).xset(\cutoff, 950);
    }).play;
});
)"""

# Intentional DSP hazards matching Gen 7 from 2026-11-29_17-06.md
STEP_07_GENERATE_1_HAZARDOUS = r"""(
Ndef(\gen1Texture).fadeTime = 2.0;
Ndef(\gen1Texture, {
    |amp=0.08, pan=0.0, root=65.41, grainRate=7.0, cutoff=720, t_trig=1|
    var env, low, partials, sig;
    env = EnvGen.kr(Env.perc(0.15, 1.8, 1, -3), t_trig, doneAction: 0);
    low = SinOsc.ar(root) + (Saw.ar(root * 0.5) * 0.15);
    partials = GrainSin.ar(2, grainRate.clip(0.5, 30), cutoff.clip(60, 12000), Impulse.ar(grainRate.clip(0.5, 30)) * 0.5);
    partials = RLPF.ar(partials, cutoff.clip(40, 16000), 0.25);
    sig = (low + partials * 0.35) * env * amp;
    sig = Pan2.ar(LeakDC.ar(sig), pan.clip(-1, 1));
    Limiter.ar(sig, 0.78);
}).play;

Pbindef(\gen1TextureSeq,
    \dur, Pseq([1.5, 1.0, 2.0], inf),
    \root, Pseq([65.41, 73.42, 58.27], inf),
    \grainRate, Pseq([5.0, 9.0, 12.0], inf),
    \cutoff, Pseq([600, 1200, 900], inf),
    \t_trig, 1
);
Ndef(\gen1Texture)[1] = \set -> Pbindef(\gen1TextureSeq);

Ndef(\gen1Texture)[10] = \filter -> { |in|
    CombC.ar(in.asArray.wrapAt(0), 0.13, 0.73, 0.22)
        + AllpassC.ar(in.asArray.wrapAt(1), 0.17, 0.61, 0.3);
};
Ndef(\gen1Texture)[11] = \filter -> { |in|
    GVerb.ar(Mix(in.asArray), 0.42, 3.8);
};
Ndef(\gen1Texture).set(\wet10, 0.18, \wet11, 0.22);
)"""

STEP_08_CROSS_CUTTING_1 = r"""(
Ndef(\chamberStrings).set(\wet10, 0.55);
Ndef(\bassPulse).xset(\cutoff, 1650);
Ndef(\percCall).set(\wet10, 0.42);
Ndef(\gen1Texture).xset(\cutoff, 1600);
)"""

STEP_09_CROSS_CUTTING_2 = r"""(
Pbindef(\chamberStringsSeq, \dur, Pseq([0.5, 0.5, 0.75], inf));
Pbindef(\bassPulseSeq, \pan, Pwhite(-0.7, 0.7, inf));
Pbindef(\percCallSeq, \pan, Pwhite(-0.85, 0.85, inf));
)"""

# Design #2 uses the EXACT same defName \designMasterFx to verify stale-track replacement!
STEP_10_DESIGN_2_SAME_DEFNAME = r"""(
~cc = (vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, fxMix: 91, fxDecay: 92);
~ccVals = (vol1: 0.32, lpf1: 4200, hpf1: 70, pan1: -0.2, min1: 30, max1: 78, vol2: 0.28, lpf2: 5200, hpf2: 140, pan2: 0.2, min2: 48, max2: 96, fxMix: 0.3, fxDecay: 3.0);
~myUid = nil;
s.waitForBoot({
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~notes = Array.fill(2, { Array.newClear(128) });

    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.32, lpf=4200, hpf=70, pan=0.0|
        var env = EnvGen.kr(Env.adsr(0.008, 0.1, 0.65, 0.2), gate, doneAction: 2);
        var sig = RLPF.ar(SinOsc.ar(freq, SinOsc.ar(freq * 2) * 1.5), lpf.clip(80, 16000), 0.35);
        Out.ar(out, Pan2.ar(sig * env * vel * vol * 0.28, pan.clip(-1, 1)));
    }).add;

    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.28, lpf=5200, hpf=140, pan=0.0|
        var env = EnvGen.kr(Env.adsr(0.004, 0.08, 0.45, 0.18), gate, doneAction: 2);
        var sig = BPF.ar(Saw.ar(freq * 1.5), lpf.clip(120, 16000), 0.3);
        Out.ar(out, Pan2.ar(sig * env * vel * vol * 0.25, pan.clip(-1, 1)));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.3, fxDecay=3.0|
        var dry = In.ar(inBus, 2);
        var wet = FreeVerb2.ar(dry[0], dry[1], 1.0, fxDecay.linlin(0.2, 8.0, 0.35, 0.94), 0.35);
        var sig = XFade2.ar(dry, wet, (fxMix.clip(0, 1) * 2) - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\design2NoteOn, { |vel, num, chan, src|
        [0, 1].do { |z|
            var minK = if(z == 0) { \min1 } { \min2 };
            var maxK = if(z == 0) { \max1 } { \max2 };
            if(num >= ~ccVals[minK] and: { num <= ~ccVals[maxK] }) {
                if(~notes[z][num].notNil) { try { ~notes[z][num].set(\gate, 0) } {} };
                ~notes[z][num] = Synth.head(~synthGroup, [\zone1Voice, \zone2Voice][z], [
                    \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                    \vol, ~buses[("vol" ++ (z + 1)).asSymbol].asMap,
                    \lpf, ~buses[("lpf" ++ (z + 1)).asSymbol].asMap,
                    \hpf, ~buses[("hpf" ++ (z + 1)).asSymbol].asMap,
                    \pan, ~buses[("pan" ++ (z + 1)).asSymbol].asMap
                ]);
            };
        };
    });
    MIDIdef.noteOff(\design2NoteOff, { |vel, num, chan, src|
        [0, 1].do { |z|
            if(~notes[z][num].notNil) {
                try { ~notes[z][num].set(\gate, 0) } {};
                ~notes[z][num] = nil;
            };
        };
    });
    MIDIdef.cc(\design2CC, { |val, ccNum|
        ~cc.keysValuesDo { |k, num|
            if(num == ccNum and: { ~buses[k].notNil }) {
                ~ccVals[k] = val / 127;
                ~buses[k].set(val / 127);
            };
        };
    });
});
)"""

STEP_11_GENERATE_2 = r"""(
Ndef(\gen2Swarm).fadeTime = 2.0;
Ndef(\gen2Swarm, { |freq=330, amp=0.09, pan=0.0, cutoff=2400, t_trig=1|
    var env = EnvGen.kr(Env.perc(0.02, 0.55, 1, -4), t_trig, doneAction: 0);
    var sig = RLPF.ar(SinOsc.ar([freq, freq * 1.012]) + (Pulse.ar(freq * 0.5, 0.3) * 0.2), cutoff.clip(80, 14000), 0.35);
    sig = Balance2.ar(sig[0], sig[1], pan.clip(-1, 1)) * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.8);
}).play;
Pbindef(\gen2SwarmSeq,
    \dur, Pseq([0.33, 0.33, 0.34, 0.5], inf),
    \freq, Pseq([330, 392, 440, 493.88], inf),
    \pan, Pwhite(-0.7, 0.7, inf),
    \t_trig, 1
);
Ndef(\gen2Swarm)[1] = \set -> Pbindef(\gen2SwarmSeq);
)"""

STEP_12_COMPOSE_2 = r"""(
s.waitForBoot({
    SynthDef(\compose2Brass, { |out=0, freq=196, amp=0.1, pan=0.0, rel=0.6|
        var env = EnvGen.kr(Env.perc(0.03, rel, 1, -3), doneAction: 2);
        var sig = RLPF.ar(Saw.ar(freq), (freq * 4).clip(120, 12000), 0.4);
        Out.ar(out, Pan2.ar(sig * env * amp, pan.clip(-1, 1)));
    }).add;
    s.sync;

    Ndef(\compose2Drone).fadeTime = 2.0;
    Ndef(\compose2Drone, { |freq=98.0, amp=0.07|
        var sig = SinOsc.ar([freq, freq * 1.003]);
        Limiter.ar(LeakDC.ar(sig * amp), 0.8);
    }).play;

    Pbindef(\compose2BrassSeq,
        \instrument, \compose2Brass,
        \dur, Pseq([0.75, 0.5, 0.75], inf),
        \freq, Pseq([196.0, 220.0, 246.94], inf),
        \amp, 0.08
    ).play;

    Tdef(\compose2Arc, {
        0.2.wait;
        Ndef(\compose2Drone).xset(\amp, 0.09);
    }).play;
});
)"""

STEP_13_CROSS_CUTTING_END = r"""(
Pbindef(\chamberStringsSeq).stop;
Pbindef(\bassPulseSeq).stop;
Pbindef(\percCallSeq).stop;
Pbindef(\compose1Lead).stop;
Pbindef(\gen1TextureSeq).stop;
Pbindef(\gen2SwarmSeq).stop;
Pbindef(\compose2BrassSeq).stop;
Tdef(\compose1Arc).stop;
Tdef(\compose2Arc).stop;
Ndef(\chamberStrings).clear(0.3);
Ndef(\bassPulse).clear(0.3);
Ndef(\percCall).clear(0.3);
Ndef(\compose1Pad).clear(0.3);
Ndef(\gen1Texture).clear(0.3);
Ndef(\gen2Swarm).clear(0.3);
Ndef(\compose2Drone).clear(0.3);
)"""

# Dictionary-wrapped Design #3 (like Gen 6 ~rainJoyDesign) to test fallback detection + Panic Reset!
STEP_14_DICT_WRAPPED_DESIGN_3 = r"""(
s.waitForBoot({
    var masterBus, voiceGroup, fxGroup, masterFx;
    masterBus = Bus.audio(s, 2);
    voiceGroup = Group.new(s);
    fxGroup = Group.after(voiceGroup);
    SynthDef(\rainJoyMasterFx, { |inBus=0, out=0|
        var sig = In.ar(inBus, 2);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;
    masterFx = Synth.tail(fxGroup, \rainJoyMasterFx, [\inBus, masterBus.index, \out, 0]);
    ~rainJoyDesign = (
        masterBus: masterBus,
        voiceGroup: voiceGroup,
        fxGroup: fxGroup,
        masterFx: masterFx
    );
});
)"""

PANIC_RESET_SC = r"""(
try { ScPerfMixer.clearDesignSynth } {};
try { ScStepSeq.onDesignStopped } {};
try { Pdef.removeAll } {};
try { Tdef.removeAll } {};
try { Ndef.clear(0) } {};
try { MIDIdef.freeAll } {};
try { Window.closeAll } {};
try {
    var env = currentEnvironment;
    if(env.notNil) {
        var keep = IdentitySet[\scPreferredMidiUid, \scPreferredMidiLabel, \scPreferredMidiOmni];
        env.keys.copy.do { |k|
            if(keep.includes(k).not) {
                var v = env[k];
                if(v.isKindOf(Bus)) { try { v.free } {} };
                if(v.isKindOf(Buffer)) { try { v.free } {} };
                if(v.isKindOf(Node)) { try { v.free } {} };
                if(v.respondsTo(\stop)) { try { v.stop } {} };
                env[k] = nil;
            };
        };
    };
} {};
try { s.freeAll } {};
try { CmdPeriod.run } {};
try { History.clear.start } {};
)"""

ALL_ARC_STEPS = [
    ("append", STEP_01_APPEND_STRINGS),
    ("append", STEP_02_APPEND_BASS),
    ("append", STEP_03_APPEND_PERC),
    ("design", STEP_04_DESIGN_1),
    ("append", STEP_05_APPEND_TWEAK_FIRST_THREE),
    ("compose", STEP_06_COMPOSE_1),
    ("generate", STEP_07_GENERATE_1_HAZARDOUS),
    ("append", STEP_08_CROSS_CUTTING_1),
    ("append", STEP_09_CROSS_CUTTING_2),
    ("design", STEP_10_DESIGN_2_SAME_DEFNAME),
    ("generate", STEP_11_GENERATE_2),
    ("compose", STEP_12_COMPOSE_2),
    ("append", STEP_13_CROSS_CUTTING_END),
]


def _normalize_step(mode: str, raw_code: str, is_second_design: bool = False) -> tuple[str, list[str]]:
    return code_validator.normalize_for_xappend(
        raw_code,
        mode=mode,
        cleanup_previous_design=(mode == "design" and is_second_design),
    )


def test_composition_state_parser_across_14_step_arc():
    """Verify sc_state_parser accurately tracks layers across the full 13-step arc."""
    state = ""
    design_count = 0
    for idx, (mode, raw_code) in enumerate(ALL_ARC_STEPS, 1):
        is_second = (mode == "design" and design_count >= 1)
        if mode == "design":
            design_count += 1
        norm, fixes = _normalize_step(mode, raw_code, is_second_design=is_second)
        if idx == 7:
            assert any("GVerb" in f for f in fixes), f"Expected GVerb fix on step 7, got: {fixes}"
            assert any("maxdelaytime" in f for f in fixes), f"Expected delay fix on step 7, got: {fixes}"
            assert any("GrainSin" in f for f in fixes), f"Expected GrainSin fix on step 7, got: {fixes}"
            assert any("Pan2" in f for f in fixes), f"Expected Pan2 fix on step 7, got: {fixes}"
        state = sc_state_parser.update_composition_state(state, norm)
        if idx == 3:
            for name in ("\\chamberStrings", "\\bassPulse", "\\percCall"):
                assert name in state, f"Missing {name} after step 3:\n{state}"
        elif idx == 7:
            assert "\\gen1Texture" in state, f"Missing \\gen1Texture after step 7:\n{state}"
        elif idx == 12:
            assert "\\gen2Swarm" in state, f"Missing \\gen2Swarm after step 12:\n{state}"
            assert "\\compose2Drone" in state, f"Missing \\compose2Drone after step 12:\n{state}"


@pytest.mark.skipif(_find_sclang() is None, reason="Built sclang.exe not found")
def test_full_14_step_live_performance_arc_in_sclang():
    """
    Execute the entire 14-step performance arc + MIDI improvisation + ScStepSeq
    + Design regeneration + Dictionary-wrapped Design + Panic Reset + Post-Panic
    recovery on a real headless sclang + scsynth engine.
    """
    sclang = _find_sclang()
    tmpdir = pathlib.Path(tempfile.mkdtemp(prefix="xappend_arc_stress_"))
    try:
        step_files: list[tuple[str, pathlib.Path]] = []
        design_seen = 0
        for idx, (mode, raw_code) in enumerate(ALL_ARC_STEPS, 1):
            is_second = (mode == "design" and design_seen >= 1)
            if mode == "design":
                design_seen += 1
            norm, _ = _normalize_step(mode, raw_code, is_second_design=is_second)
            p = tmpdir / f"step_{idx:02d}_{mode}.scd"
            p.write_text(norm, encoding="utf-8")
            step_files.append((f"step_{idx:02d}_{mode}", p))

        # Step 14: dict-wrapped design + panic reset + post-panic append
        p_d3 = tmpdir / "step_14a_dict_design.scd"
        p_d3.write_text(STEP_14_DICT_WRAPPED_DESIGN_3, encoding="utf-8")
        p_panic = tmpdir / "step_14b_panic_reset.scd"
        p_panic.write_text(PANIC_RESET_SC, encoding="utf-8")
        p_recover = tmpdir / "step_14c_post_panic_append.scd"
        p_recover.write_text(STEP_01_APPEND_STRINGS, encoding="utf-8")

        def sc_path(p: pathlib.Path) -> str:
            return str(p).replace("\\", "/")

        harness = f'''
(
var runFile = {{ |label, path|
    var fn = thisProcess.interpreter.compileFile(path);
    if(fn.isNil) {{
        ("__FAIL__:" ++ label ++ ":compile_failed").postln;
        1.exit;
    }};
    fn.value;
    ("__STEP_OK__:" ++ label).postln;
}};

var assertCond = {{ |cond, tag|
    if(cond.not) {{
        ("__ASSERT_FAIL__:" ++ tag).postln;
        1.exit;
    }} {{
        ("__ASSERT_OK__:" ++ tag).postln;
    }};
}};

~testServer = Server.default;
~testServer.addr = NetAddr("127.0.0.1", 57135);
~testServer.options.numOutputBusChannels = 2;
~testServer.options.numInputBusChannels = 0;
~testServer.options.memSize = 65536;
s = ~testServer;
~scPreferredMidiUid = 12345;

s.waitForBoot({{
    var d1NodeId, d2NodeId, d2OutBus;
    if(SystemSynthDefs.synthDefs.isEmpty) {{
        SynthDef("system_link_audio_1", {{ arg out=0, in=16, vol=1, level=1, lag=0.05, doneAction=2;
            var env = EnvGate(i_level: 0, doneAction: doneAction, curve: 'sin') * Lag.kr(vol * level, lag);
            Out.ar(out, InFeedback.ar(in, 1) * env);
        }}, [\\kr, \\kr, \\kr, \\kr, \\kr, \\ir]).send(s);
        SynthDef("system_link_audio_2", {{ arg out=0, in=16, vol=1, level=1, lag=0.05, doneAction=2;
            var env = EnvGate(i_level: 0, doneAction: doneAction, curve: 'sin') * Lag.kr(vol * level, lag);
            Out.ar(out, InFeedback.ar(in, 2) * env);
        }}, [\\kr, \\kr, \\kr, \\kr, \\kr, \\ir]).send(s);
    }} {{
        SystemSynthDefs.synthDefs.do {{ |sd| sd.send(s) }};
    }};
    s.sync;
    ScPerfMixer.forceTestMode = true;
    ScPerfMixer.initForIDE(s);
    ScStepSeq.forceTestMode = true;
    ScStepSeq.initForIDE(s);
    0.3.wait;

    // Steps 1-3: 3 Appends
    runFile.("step_01_append", "{sc_path(step_files[0][1])}");
    0.2.wait;
    runFile.("step_02_append", "{sc_path(step_files[1][1])}");
    0.2.wait;
    runFile.("step_03_append", "{sc_path(step_files[2][1])}");
    0.4.wait;
    ScPerfMixer.reconcile;
    0.2.wait;
    assertCond.(Ndef(\\chamberStrings).isPlaying and: {{ Ndef(\\bassPulse).isPlaying }} and: {{ Ndef(\\percCall).isPlaying }}, "3_appends_playing");

    // Step 4: Design #1 + MIDI keyboard improvisation
    runFile.("step_04_design", "{sc_path(step_files[3][1])}");
    0.5.wait;
    ScPerfMixer.reconcile;
    ScStepSeq.reconcile;
    0.2.wait;
    assertCond.(~masterFx.notNil and: {{ ~masterFx.isKindOf(Synth) }}, "design1_masterFx_exists");
    d1NodeId = ~masterFx.nodeID;
    assertCond.(ScPerfMixer.detectActiveDesign.notNil, "design1_perfmixer_detected");
    // Simulate MIDI keyboard chord + CC sweep + noteOff
    [48, 55, 60, 64, 67].do {{ |n| MIDIdef(\\designNoteOn).func.value(100, n, 0, nil) }};
    0.15.wait;
    MIDIdef(\\designCC).func.value(96, 74);
    MIDIdef(\\designCC).func.value(80, 91);
    0.15.wait;
    [48, 55, 60, 64, 67].do {{ |n| MIDIdef(\\designNoteOff).func.value(0, n, 0, nil) }};
    0.35.wait;
    assertCond.(~notes[0].every({{ |x| x.isNil }}) and: {{ ~notes[1].every({{ |x| x.isNil }}) }}, "design1_notes_released");

    // Step 5: Append #4 modifying first 3 tracks
    runFile.("step_05_append", "{sc_path(step_files[4][1])}");
    0.3.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\chamberStrings).isPlaying and: {{ Ndef(\\bassPulse).isPlaying }} and: {{ Ndef(\\percCall).isPlaying }} and: {{ ScPerfMixer.detectActiveDesign.notNil }}, "append4_preserves_all_and_design1");

    // Step 6: Compose #1
    runFile.("step_06_compose", "{sc_path(step_files[5][1])}");
    0.5.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\compose1Pad).isPlaying and: {{ Pbindef(\\compose1Lead).isPlaying }} and: {{ ScPerfMixer.detectActiveDesign.notNil }}, "compose1_coexists");

    // Step 7: Generate #1 (sanitized hazardous DSP)
    runFile.("step_07_generate", "{sc_path(step_files[6][1])}");
    0.5.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\gen1Texture).isPlaying and: {{ Ndef(\\gen1Texture).numChannels == 2 }}, "gen1_flat_stereo_2ch");

    // Steps 8-9: Cross-cutting appends
    runFile.("step_08_append", "{sc_path(step_files[7][1])}");
    0.2.wait;
    runFile.("step_09_append", "{sc_path(step_files[8][1])}");
    0.3.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\chamberStrings).isPlaying and: {{ Ndef(\\gen1Texture).isPlaying }}, "crosscutting_preserves_layers");

    // Step 10: Design #2 (SAME defName \\designMasterFx) + ScStepSeq adaptive sequencer!
    runFile.("step_10_design", "{sc_path(step_files[9][1])}");
    0.6.wait;
    ScPerfMixer.reconcile;
    ScStepSeq.reconcile;
    0.25.wait;
    assertCond.(~masterFx.notNil and: {{ ~masterFx.nodeID != d1NodeId }}, "design2_new_synth_nodeID");
    d2NodeId = ~masterFx.nodeID;
    // Query Design #2's actual \\out control on scsynth — MUST be redirected off bus 0 by ScPerfMixer!
    d2OutBus = nil;
    ~masterFx.get(\\out, {{ |val| d2OutBus = val }});
    0.25.wait;
    assertCond.(d2OutBus.notNil and: {{ d2OutBus > 0 }}, "design2_routed_to_private_perfmixer_bus");
    // Exercise ScStepSeq on Design #2
    ScStepSeq.adaptToDesign;
    ScStepSeq.start;
    0.5.wait;
    ScStepSeq.applyPatternPreset("randomize");
    0.35.wait;
    ScStepSeq.stop;
    0.3.wait;
    assertCond.(ScStepSeq.debugActiveNoteCount == 0, "stepseq_clean_stop_zero_stuck_notes");
    assertCond.(Ndef(\\chamberStrings).isPlaying and: {{ Ndef(\\gen1Texture).isPlaying }}, "design2_coexists_with_appends_and_gen1");

    // Step 11: Generate #2
    runFile.("step_11_generate", "{sc_path(step_files[10][1])}");
    0.4.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\gen2Swarm).isPlaying and: {{ ScPerfMixer.detectActiveDesign.notNil }}, "gen2_coexists_with_design2");

    // Step 12: Compose #2
    runFile.("step_12_compose", "{sc_path(step_files[11][1])}");
    0.5.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\compose2Drone).isPlaying and: {{ Pbindef(\\compose2BrassSeq).isPlaying }} and: {{ ScPerfMixer.detectActiveDesign.notNil }}, "compose2_coexists_with_design2");

    // Step 13: Cross-cutting Append ending
    runFile.("step_13_append", "{sc_path(step_files[12][1])}");
    0.6.wait;
    ScPerfMixer.reconcile;
    assertCond.(Ndef(\\chamberStrings).isPlaying.not and: {{ Ndef(\\gen2Swarm).isPlaying.not }}, "finale_ended_ndefs");

    // Step 14a: Dictionary-wrapped Design #3 (~rainJoyDesign)
    ScPerfMixer.clearDesignSynth;
    0.2.wait;
    runFile.("step_14a_dict_design", "{sc_path(p_d3)}");
    0.5.wait;
    ScPerfMixer.reconcile;
    0.2.wait;
    assertCond.(ScPerfMixer.detectActiveDesign.notNil and: {{ ScPerfMixer.detectActiveDesign[\\id] == 'design:rainJoyMasterFx' }}, "dict_wrapped_design3_detected");

    // Step 14b: Performance Panic Reset!
    // Schedule post-panic verification via CmdPeriod.add so CmdPeriod.run
    // (which stops all Routines, including this waitForBoot Routine) hands off cleanly.
    CmdPeriod.doOnce({{
        AppClock.sched(0.5, {{
            Routine({{
                ScPerfMixer.reconcile;
                0.2.wait;
                assertCond.(~scPreferredMidiUid == 12345, "panic_preserves_midi_uid");
                assertCond.(~rainJoyDesign.isNil, "panic_clears_dict_design_env");
                assertCond.(ScPerfMixer.detectActiveDesign.isNil, "panic_clears_perfmixer_design");
                assertCond.(s.serverRunning, "panic_keeps_server_booted");

                // Step 14c: Post-Panic fresh Append recovery
                runFile.("step_14c_post_panic_append", "{sc_path(p_recover)}");
                0.4.wait;
                ScPerfMixer.reconcile;
                assertCond.(Ndef(\\chamberStrings).isPlaying, "post_panic_append_recovers_cleanly");

                "__ALL_14_STEPS_PASSED__".postln;
                s.quit;
                0.3.wait;
                0.exit;
            }}).play(AppClock);
            nil
        }});
    }});
    runFile.("step_14b_panic_reset", "{sc_path(p_panic)}");
}});
)
'''
        harness_path = tmpdir / "harness.scd"
        harness_path.write_text(harness, encoding="utf-8")

        conf_path = tmpdir / "sclang_arc_stress.yaml"
        conf_path.write_text(
            f"includePaths:\n    - {REPO_ROOT / 'SCClassLibrary'}\n"
            f"excludePaths:\n    - {REPO_ROOT / 'build' / 'Install' / 'SuperCollider' / 'SCClassLibrary'}\n"
            f"    - {REPO_ROOT / 'editors' / 'sc-ide' / 'Release' / 'SCClassLibrary'}\n"
            f"postInlineWarnings: false\n",
            encoding="utf-8",
        )
        proc = subprocess.Popen(
            [str(sclang), "-l", str(conf_path), "-i", "scqt", "-u", "57129"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
            cwd=str(sclang.parent),
        )
        lines: list[str] = []
        import threading
        def _reader():
            assert proc.stdout is not None
            for ln in proc.stdout:
                lines.append(ln)
                print(ln, end="", flush=True)
        rt = threading.Thread(target=_reader, daemon=True)
        rt.start()
        time.sleep(3.0)
        assert proc.stdin is not None
        proc.stdin.write(f'thisProcess.interpreter.executeFile("{sc_path(harness_path)}");\n\x0c')
        proc.stdin.flush()
        try:
            proc.wait(timeout=45)
        except subprocess.TimeoutExpired:
            proc.kill()
            rt.join(timeout=2)
            out = "".join(lines)
            pytest.fail(f"sclang timed out after 45s. Output so far:\n{out}")
        rt.join(timeout=2)
        out = "".join(lines)

        assert "WARNING: Synth output should be a flat array" not in out, (
            f"Multichannel expansion warning occurred!\n{out}"
        )
        assert "__ASSERT_FAIL__" not in out, f"Assertion failed in sclang harness!\n{out}"
        assert "__FAIL__" not in out, f"Step failed in sclang harness!\n{out}"
        assert "ERROR:" not in out, f"sclang reported ERROR:\n{out}"
        assert "not understood" not in out, f"sclang reported Message not understood:\n{out}"
        assert "__ALL_14_STEPS_PASSED__" in out, f"Harness did not complete all 14 steps!\n{out}"
    finally:
        # Clean up temp dir best-effort
        for item in tmpdir.glob("*"):
            try:
                item.unlink()
            except OSError:
                pass
        try:
            tmpdir.rmdir()
        except OSError:
            pass


def test_daemon_cancel_and_panic_reset_preserves_daemon():
    """
    Verify gui_backend.py --daemon handles cancel + reset_composition_state cleanly
    and remains alive for subsequent commands without restarting.
    """
    venv_py = SC_GEN_RAG / ".venv" / "Scripts" / "python.exe"
    py_exe = str(venv_py) if venv_py.exists() else sys.executable
    backend_py = SC_GEN_RAG / "gui_backend.py"

    proc = subprocess.Popen(
        [py_exe, str(backend_py), "__impl_serve__"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        cwd=str(SC_GEN_RAG),
    )
    try:
        # Wait for ready
        ready = False
        deadline = time.time() + 45.0
        while time.time() < deadline:
            line = proc.stdout.readline()
            if not line:
                break
            try:
                msg = json.loads(line)
                if msg.get("status") == "ready":
                    ready = True
                    break
            except json.JSONDecodeError:
                continue
        assert ready, "Daemon did not emit ready"

        # 1. Send cancel command
        proc.stdin.write(json.dumps({"command": "cancel", "request_id": 999}) + "\n")
        proc.stdin.flush()
        cancel_ack = None
        for _ in range(10):
            line = proc.stdout.readline()
            if not line:
                break
            msg = json.loads(line)
            if msg.get("type") == "command_cancelled":
                cancel_ack = msg
                break
        assert cancel_ack is not None and cancel_ack.get("request_id") == 999

        # 2. Send reset_composition_state (as Panic Reset does)
        proc.stdin.write(json.dumps({"command": "reset_composition_state", "request_id": 1000}) + "\n")
        proc.stdin.flush()
        reset_ack = None
        for _ in range(10):
            line = proc.stdout.readline()
            if not line:
                break
            msg = json.loads(line)
            if msg.get("request_id") == 1000:
                reset_ack = msg
                break
        assert reset_ack is not None and "error" not in reset_ack

        # 3. Verify daemon is still alive after cancel + panic reset
        assert proc.poll() is None, "Daemon unexpectedly exited after cancel/reset!"
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


def test_rag_failsafe_never_repeats_applied_blocks_in_same_session():
    """
    Verify that when multiple RAG failsafes trigger in the same session (e.g. two Design
    errors or two Append errors), the same failsafe RAG block is never returned twice,
    and Panic Reset (reset_composition_state with empty code) clears the used history.
    """
    import gui_backend

    sess_key = "__test_dedup_session__"
    gui_backend._clear_used_failsafes(sess_key)

    try:
        # 1. Two consecutive Design RAG failsafes with the EXACT same prompt must differ
        d1 = gui_backend.cmd_rag_lookup({
            "prompt": "warm polyphonic analog pad synthesizer",
            "mode": "design",
            "active_file": sess_key,
        })["code"]
        d2 = gui_backend.cmd_rag_lookup({
            "prompt": "warm polyphonic analog pad synthesizer",
            "mode": "design",
            "active_file": sess_key,
        })["code"]
        assert d1 and d2, "Design failsafes should both return runnable code"
        assert gui_backend._failsafe_fingerprint(d1) != gui_backend._failsafe_fingerprint(d2), (
            "Second Design failsafe repeated the exact same block as the first!"
        )

        # 2. Pre-fetch + apply via cmd_reset_composition_state (simulating applyRagFallback)
        a1 = gui_backend._call_rag_failsafe_lookup("chamber strings", mode="append", state_key=sess_key)
        assert a1
        # Simulate that a1 was NOT applied (LLM succeeded) -> calling again may still return a1
        a1_prefetch_again = gui_backend._call_rag_failsafe_lookup("chamber strings", mode="append", state_key=sess_key)
        assert a1_prefetch_again
        # Now simulate that a1 WAS applied via reset_composition_state
        gui_backend.cmd_reset_composition_state({
            "code": a1,
            "mode": "append",
            "active_file": sess_key,
            "preserve_design": True,
            "preserve_non_design": True,
        })
        a2 = gui_backend._call_rag_failsafe_lookup("chamber strings", mode="append", state_key=sess_key)
        assert a2
        assert gui_backend._failsafe_fingerprint(a1) != gui_backend._failsafe_fingerprint(a2), (
            "Second Append failsafe repeated the exact same block that was already applied!"
        )

        # 3. Panic Reset (empty code) clears used failsafes for clean slate
        gui_backend.cmd_reset_composition_state({
            "code": "",
            "active_file": sess_key,
        })
        assert len(gui_backend._get_used_failsafes(sess_key)) == 0
    finally:
        gui_backend._clear_used_failsafes(sess_key)
