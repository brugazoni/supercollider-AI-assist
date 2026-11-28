// PERFORMANCE BENCHMARK: OpenAI GPT-6 Luna (openrouter:openai/gpt-6-luna)
// Date: 2026-11-23T12:51:46.294390+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
Ndef(\glacialHooves, { |freq=880, amp=0.09, pan=0, cutoff=3200, rq=0.16, atk=0.01, rel=1.2, t_trig=0, grainRate=5, breath=0.12|
	var env, impacts, scrapeNoise, scrape, harmonics, sig;

	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	impacts = Ringz.ar(Dust.ar(grainRate.clip(1, 40)), [freq, freq * 1.503], rel.clip(0.1, 3)) * 0.18;
	scrapeNoise = WhiteNoise.ar(0.16) * LFNoise1.kr(2.8).range(0.15, 1.0);
	scrape = BPF.ar(scrapeNoise, (cutoff * LFNoise1.kr(1.7).range(0.55, 1.4)).clip(200, 12000), rq.clip(0.05, 1.0)) * 3;
	harmonics = SinOsc.ar([freq * 0.5, freq * 1.003], 0, 0.035)
		+ (LPF.ar(PinkNoise.ar(0.12), cutoff.clip(200, 12000)) * breath);
	sig = impacts + (scrape * (0.35 + (env * 0.65))) + harmonics;
	Pan2.ar(sig * amp, pan);
}).fadeTime_(4).play;

Pbindef(\glacialHoovesSeq,
	\dur, Pseq([0.9, 0.7, 0.55, 0.4, 0.3, 0.22, 0.18, 0.28, 0.5, 0.85], inf),
	\freq, Pseq([880, 1046.5, 784, 1174.7, 932.3, 698.5, 1046.5, 830.6], inf),
	\grainRate, Pseq([3, 4, 6, 8, 12, 18, 26, 14, 7, 3], inf),
	\cutoff, Pseq([2400, 3100, 4200, 5200, 6800, 7500, 5800, 3900], inf),
	\rq, Pwhite(0.08, 0.24, inf),
	\atk, 0.01,
	\rel, Pseq([0.7, 0.9, 0.5, 1.4, 0.8], inf),
	\breath, Pwhite(0.08, 0.2, inf),
	\amp, Pexprand(0.045, 0.09, inf),
	\pan, Pwhite(-0.65, 0.65, inf),
	\t_trig, 1
);
Ndef(\glacialHooves)[1] = \set -> Pbindef(\glacialHoovesSeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
var scoreCleanup;

if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

SynthDef(\corticoBicaVoice, { |out=0, freq=220, amp=0.15, pan=0, atk=0.01, rel=1.0, cutoff=1200, rq=0.3|
	var env, water, wood, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	water = BPF.ar(WhiteNoise.ar(0.2), (freq * 5).clip(40, 18000), rq.clip(0.05, 1.0)) * 2;
	wood = SinOsc.ar(freq, 0, 0.45) + (BPF.ar(WhiteNoise.ar(0.1), (freq * 2).clip(40, 18000), 0.22) * 2);
	sig = LPF.ar(water + wood, cutoff.clip(40, 18000));
	Out.ar(out, Pan2.ar(sig * amp, pan) * env);
}).add;

SynthDef(\corticoDynamiteVoice, { |out=0, freq=90, amp=0.15, pan=0, atk=0.005, rel=1.0, cutoff=900, rq=0.25|
	var env, blast, hammer, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	blast = PinkNoise.ar(0.5) + SinOsc.ar(freq, 0, 0.5);
	blast = LPF.ar(blast, cutoff.clip(40, 18000));
	hammer = Ringz.ar(Impulse.ar(0), (freq * [5.1, 8.3]).clip(40, 18000), rel.clip(0.1, 3)) * 0.3;
	sig = (blast + Mix(hammer)) * (1 + BPF.ar(WhiteNoise.ar(0.1), (freq * 12).clip(40, 18000), rq.clip(0.05, 1.0)));
	Out.ar(out, Pan2.ar(sig * amp, pan) * env);
}).add;

SynthDef(\corticoBronzeBell, { |out=0, freq=220, amp=0.15, pan=0, atk=0.005, rel=1.0, cutoff=8000, rq=0.2|
	var env, strike, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -3), doneAction: 2);
	strike = SinOsc.ar(freq, 0, 0.45)
		+ SinOsc.ar(freq * 2.01, 0, 0.23)
		+ SinOsc.ar(freq * 3.97, 0, 0.12)
		+ SinOsc.ar(freq * 6.23, 0, 0.06);
	sig = LPF.ar(strike, cutoff.clip(40, 18000)) + BPF.ar(WhiteNoise.ar(0.08), (freq * 4).clip(40, 18000), rq.clip(0.05, 1.0));
	Out.ar(out, Pan2.ar(sig * amp, pan) * env);
}).add;

Ndef(\corticoNightHarbor, {
	var tide, saltAir, lowSurge, lantern;
	tide = SinOsc.kr(0.055).range(0.24, 0.72);
	saltAir = LPF.ar(PinkNoise.ar(0.16) + BrownNoise.ar(0.12), SinOsc.kr(0.08).range(420, 1250));
	lowSurge = SinOsc.ar([47, 48.1], 0, 0.09) + BPF.ar(saltAir, 180, 0.35);
	lantern = SinOsc.ar([392, 394], 0, 0.012) * SinOsc.kr(0.17).range(0.4, 1);
	[ saltAir + lowSurge[0] + lantern[0], DelayC.ar(saltAir, 0.08, SinOsc.kr(0.09).range(0.01, 0.055)) + lowSurge[1] + lantern[1] ] * tide;
});

Ndef(\corticoMorningWater, {
	var flow, droplets, resonance;
	flow = LPF.ar(WhiteNoise.ar(0.12) + BrownNoise.ar(0.08), SinOsc.kr(0.13).range(650, 1900));
	droplets = Ringz.ar(Dust.ar(2.2), [740, 980, 1320], 0.24) * 0.035;
	resonance = SinOsc.ar([110, 110.7], 0, 0.025);
	[flow + droplets[0] + resonance[0], DelayC.ar(flow, 0.04, 0.017) + droplets[1] + resonance[1]];
});

Ndef(\safetyLimiter, {
	var dry, wet, sig;
	dry = In.ar(~synthBus, 2);
	wet = Ndef.ar(\corticoMorningWater, 2) + Ndef.ar(\corticoNightHarbor, 2);
	sig = dry + (wet * 0.55);
	sig = FreeVerb2.ar(sig[0], sig[1], 0.68, 0.78, 0.25);
	Limiter.ar(LeakDC.ar(sig), 0.85);
}).play;

Tdef(\masterScore, {
	s.sync;
	Ndef(\corticoMorningWater).fadeTime = 3.0;
	Ndef(\corticoNightHarbor).fadeTime = 4.0;
	Ndef(\safetyLimiter).fadeTime = 2.0;

	Pbindef(\corticoWaterSequence,
		\instrument, \corticoBicaVoice, \out, ~synthBus,
		\dur, Pseq([0.55, 0.35, 0.8, 0.45, 1.0, 0.3], inf),
		\freq, Pseq([392, 523, 659, 440, 587, 784], inf),
		\amp, Pseq([0.035, 0.045, 0.03, 0.04], inf),
		\atk, 0.004, \rel, Pseq([0.35, 0.6, 0.45, 0.8], inf),
		\cutoff, Pseq([1150, 1700, 900, 1450], inf), \rq, 0.24,
		\pan, Pwhite(-0.7, 0.7, inf)
	).play;

	Pbindef(\corticoWoodSequence,
		\instrument, \corticoBicaVoice, \out, ~synthBus,
		\dur, Pseq([1.5, 0.75, 1.0, 0.5], inf),
		\freq, Pseq([145, 196, 164, 220], inf),
		\amp, 0.045, \atk, 0.003, \rel, 0.24,
		\cutoff, 800, \rq, 0.32, \pan, Pseq([-0.4, 0.35, 0.1, -0.2], inf)
	).play;

	8.wait;

	Pbindef(\corticoDynamiteSequence,
		\instrument, \corticoDynamiteVoice, \out, ~synthBus,
		\dur, Pseq([1.1, 0.9, 0.7, 0.55, 0.4, 0.3], inf),
		\freq, Pseq([55, 62, 49, 73, 58, 65], inf),
		\amp, Pseq([0.11, 0.12, 0.14, 0.13], inf),
		\atk, 0.004, \rel, Pseq([0.75, 0.6, 0.8, 0.48], inf),
		\cutoff, Pseq([500, 900, 1300, 700], inf), \rq, 0.22,
		\pan, Pwhite(-0.8, 0.8, inf)
	).play;

	Pbindef(\corticoSteelSequence,
		\instrument, \corticoDynamiteVoice, \out, ~synthBus,
		\dur, Pseq([0.25, 0.375, 0.25, 0.5, 0.1875, 0.375, 0.75], inf),
		\freq, Pseq([196, 247, 294, 220, 330, 262, 392], inf),
		\amp, Pseq([0.055, 0.07, 0.06, 0.08], inf),
		\atk, 0.002, \rel, 0.28, \cutoff, 3400, \rq, 0.12,
		\pan, Pwhite(-0.75, 0.75, inf)
	).play;

	10.wait;

	Pbindef(\corticoWaterSequence).stop;
	Pbindef(\corticoWoodSequence).stop;
	Pbindef(\corticoDynamiteSequence).stop;
	Pbindef(\corticoSteelSequence).stop;

	Ndef(\corticoMorningWater).fadeTime = 4.0;
	Ndef(\corticoNightHarbor).fadeTime = 4.0;

	Pbindef(\corticoBellSequence,
		\instrument, \corticoBronzeBell, \out, ~synthBus,
		\dur, Pseq([2.5, 2.5, 3.5, 2.0, 4.0], inf),
		\freq, Pseq([392, 349, 294, 262, 330], inf),
		\amp, Pseq([0.085, 0.07, 0.08, 0.065], inf),
		\atk, 0.006, \rel, Pseq([3.8, 3.2, 4.5, 2.8], inf),
		\cutoff, 6500, \rq, 0.18,
		\pan, Pseq([0.3, -0.35, 0.1, -0.15, 0.4], inf)
	).play;

	Pbindef(\corticoCaisSequence,
		\instrument, \corticoBicaVoice, \out, ~synthBus,
		\dur, Pseq([1.5, 2.0, 1.0, 2.5], inf),
		\freq, Pseq([73, 82, 65, 98], inf),
		\amp, 0.045, \atk, 0.04, \rel, 1.8,
		\cutoff, Pseq([500, 720, 460, 850], inf), \rq, 0.3,
		\pan, Pwhite(-0.55, 0.55, inf)
	).play;

	12.wait;

	Pbindef(\corticoBellSequence).stop;
	Pbindef(\corticoCaisSequence).stop;
	8.wait;

	Ndef(\corticoMorningWater).clear(4);
	Ndef(\corticoNightHarbor).clear(6);
	Ndef(\safetyLimiter).clear(8);
});

scoreCleanup = SystemClock.sched(43, {
	Tdef(\masterScore).clear;
	nil;
});

Tdef(\masterScore).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
~cc = (
    vol1: 10, pan1: 11, mute1: 12, min1: 13, max1: 14, hpf1: 15, lpf1: 16, rq1: 17, atk1: 18, dec1: 19, sus1: 20, rls1: 21, fx1: 22,
    vol2: 30, pan2: 31, mute2: 32, min2: 33, max2: 34, hpf2: 35, lpf2: 36, rq2: 37, atk2: 38, dec2: 39, sus2: 40, rls2: 41, fx2: 42,
    vol3: 50, pan3: 51, mute3: 52, min3: 53, max3: 54, hpf3: 55, lpf3: 56, rq3: 57, atk3: 58, dec3: 59, sus3: 60, rls3: 61, fx3: 62,
    delMix: 70, delTime: 71, delFb: 72, verbMix: 73, verbRoom: 74, verbDamp: 75, panic: 123
);

MIDIClient.init;
if(MIDIClient.initialized.not) { MIDIClient.init };
if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~myInDevice = if(~scPreferredMidiUid.notNil) {
    MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid }
} ?? {
    if(~scPreferredMidiLabel.notNil and: { ~scPreferredMidiLabel.asString.size > 0 }) {
        var pref = ~scPreferredMidiLabel.asString.toLower;
        MIDIClient.sources.detect { |src|
            (src.device.asString ++ " " ++ src.name.asString).toLower.contains(pref)
        }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("loopmidi")
    }
} ?? {
    // Fallback 1: Arturia BeatStep Pro (skip secondary MIDIIN2 sysex port)
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("beatstep") and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
    }
} ?? {
    // Fallback 2: Any real external/hardware MIDI device (skip virtual/bridge/system ports)
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("bmt").not
            and: { label.contains("bome").not }
            and: { label.contains("midiin2").not }
            and: { label.contains("midiin 2").not }
            and: { label.contains("microsoft gs").not }
            and: { label.contains("wavetable").not }
            and: { label.contains("midi through").not }
            and: { label.contains("iac ").not }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        (src.device.asString ++ " " ++ src.name.asString).toLower.contains("midiin2").not
    }
} ?? {
    MIDIClient.sources.first
};
if(~scPreferredMidiOmni == true) {
    try { MIDIIn.connectAll(false); } {};
    ~myInDevice = MIDIClient.sources.first;
    ~myUid = nil;
    "MIDI IN connected to: All MIDI Controllers (Omni)".postln;
} {
    if(~myInDevice.notNil) {
        try { MIDIIn.connect(0, ~myInDevice); } {};
        ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
        ~myUid = ~myInDevice.uid;
    } {
        "Warning: No MIDI input devices detected.".warn;
        ~myUid = nil;
    };
};

s.waitForBoot({
    ~ccVals = (
        vol1: 0.24, pan1: 0.0, mute1: 0.0, min1: 0, max1: 60, hpf1: 28, lpf1: 220, rq1: 0.45, atk1: 0.04, dec1: 0.35, sus1: 0.75, rls1: 0.8, fx1: 0.0,
        vol2: 0.20, pan2: (-0.32), mute2: 0.0, min2: 36, max2: 100, hpf2: 260, lpf2: 5500, rq2: 0.35, atk2: 0.005, dec2: 0.45, sus2: 0.25, rls2: 0.65, fx2: 0.0,
        vol3: 0.18, pan3: 0.32, mute3: 0.0, min3: 32, max3: 127, hpf3: 180, lpf3: 3800, rq3: 0.5, atk3: 0.45, dec3: 0.6, sus3: 0.8, rls3: 1.8, fx3: 0.0,
        delMix: 0.0, delTime: 0.34, delFb: 0.42, verbMix: 0.0, verbRoom: 0.86, verbDamp: 0.38
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~cavernaBus = Bus.audio(s, 2);

    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    // Zone 1: Subterraneo Telurico (monophonic/polyphonic deep cave sub with mineral fold)
    SynthDef(\cavernaSub, {
        |out=0, freq=55, amp=0.5, gate=1, vol=0.24, pan=0.0, mute=0.0, hpf=28, lpf=220, rq=0.45, atk=0.04, dec=0.35, sus=0.75, rls=0.8, fx=0.0|
        var env, mod, car, folded, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        mod = SinOsc.ar(freq * 0.5, 0, freq * (0.25 + (fx * 1.6)));
        car = SinOsc.ar(freq + mod) + (SinOsc.ar(freq * 0.5) * 0.45);
        folded = Fold.ar(car * (1.0 + (fx * 3.5)), -0.85, 0.85);
        sig = XFade2.ar(car, folded, (fx * 2.0) - 1.0);
        sig = RLPF.ar(sig, lpf.clip(30, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 10000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Zone 2: Estalactite Ressonante (plucked cave stalactite with limestone dispersion)
    SynthDef(\cavernaGota, {
        |out=0, freq=440, amp=0.5, gate=1, vol=0.20, pan=(-0.32), mute=0.0, hpf=260, lpf=5500, rq=0.35, atk=0.005, dec=0.45, sus=0.25, rls=0.65, fx=0.0|
        var env, exc, comb, disp, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        exc = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.018)) * 0.8;
        comb = CombL.ar(exc, 0.05, freq.reciprocal.clip(0.0001, 0.05), 0.4 + (dec * 2.5));
        disp = AllpassC.ar(comb, 0.025, (fx * 0.009) + 0.0004, 0.12);
        sig = XFade2.ar(comb, disp, (fx * 2.0) - 1.0);
        sig = RLPF.ar(sig, lpf.clip(60, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 12000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Zone 3: Eco da Abobada (detuned cavernous choir/wind pad with humidity damping)
    SynthDef(\cavernaAbobada, {
        |out=0, freq=220, amp=0.5, gate=1, vol=0.18, pan=0.32, mute=0.0, hpf=180, lpf=3800, rq=0.5, atk=0.45, dec=0.6, sus=0.8, rls=1.8, fx=0.0|
        var env, detune, osc, dampCut, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        detune = [0.992, 0.997, 1.0, 1.004, 1.009];
        osc = Splay.ar(VarSaw.ar(freq * detune, 0, 0.35 + (fx * 0.35)) * 0.25);
        dampCut = lpf * (1.0 - (fx * 0.55));
        sig = RLPF.ar(osc, dampCut.clip(80, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 12000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) });
    }).add;

    // Group Cavern FX & Master Limiter
    SynthDef(\cavernaFX, {
        |inBus=0, out=0, delMix=0.0, delTime=0.34, delFb=0.42, verbMix=0.0, verbRoom=0.86, verbDamp=0.38|
        var dry, del, verb, wet;
        dry = In.ar(inBus, 2);
        del = CombL.ar(dry, 1.2, delTime.clip(0.02, 1.0), (delFb * 4.5).clip(0.1, 5.0));
        wet = XFade2.ar(dry, del, (delMix * 2.0) - 1.0);
        verb = FreeVerb2.ar(wet[0], wet[1], 1.0, verbRoom.clip(0.0, 1.0), verbDamp.clip(0.0, 1.0));
        wet = XFade2.ar(wet, verb, (verbMix * 2.0) - 1.0);
        wet = LeakDC.ar(wet);
        wet = Limiter.ar(wet, 0.92, 0.01);
        Out.ar(out, wet);
    }).add;

    s.sync;

    ~fxSynth = Synth.tail(~fxGroup, \cavernaFX, [
        \inBus, ~cavernaBus.index,
        \out, 0,
        \delMix, ~buses[\delMix].asMap,
        \delTime, ~buses[\delTime].asMap,
        \delFb, ~buses[\delFb].asMap,
        \verbMix, ~buses[\verbMix].asMap,
        \verbRoom, ~buses[\verbRoom].asMap,
        \verbDamp, ~buses[\verbDamp].asMap
    ]);

    ~notes1 = Array.newClear(128);
    ~notes2 = Array.newClear(128);
    ~notes3 = Array.newClear(128);

    ~releaseAll = {
        128.do { |i|
            if(~notes1[i].notNil) { ~notes1[i].do(_.set(\gate, 0)); ~notes1[i] = nil };
            if(~notes2[i].notNil) { ~notes2[i].do(_.set(\gate, 0)); ~notes2[i] = nil };
            if(~notes3[i].notNil) { ~notes3[i].do(_.set(\gate, 0)); ~notes3[i] = nil };
        };
    };

    MIDIdef.noteOn(\cavernaOn, { |vel, noteNum|
        var amp = (vel / 127.0).linlin(0, 1, 0.12, 0.95);
        var freq = noteNum.midicps;
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes1[noteNum] = ~notes1[noteNum].add(Synth(\cavernaSub, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol1].asMap, \pan, ~buses[\pan1].asMap, \mute, ~buses[\mute1].asMap,
                \hpf, ~buses[\hpf1].asMap, \lpf, ~buses[\lpf1].asMap, \rq, ~buses[\rq1].asMap,
                \atk, ~buses[\atk1].asMap, \dec, ~buses[\dec1].asMap, \sus, ~buses[\sus1].asMap, \rls, ~buses[\rls1].asMap,
                \fx, ~buses[\fx1].asMap
            ], ~synthGroup));
        };
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes2[noteNum] = ~notes2[noteNum].add(Synth(\cavernaGota, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol2].asMap, \pan, ~buses[\pan2].asMap, \mute, ~buses[\mute2].asMap,
                \hpf, ~buses[\hpf2].asMap, \lpf, ~buses[\lpf2].asMap, \rq, ~buses[\rq2].asMap,
                \atk, ~buses[\atk2].asMap, \dec, ~buses[\dec2].asMap, \sus, ~buses[\sus2].asMap, \rls, ~buses[\rls2].asMap,
                \fx, ~buses[\fx2].asMap
            ], ~synthGroup));
        };
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes3[noteNum] = ~notes3[noteNum].add(Synth(\cavernaAbobada, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol3].asMap, \pan, ~buses[\pan3].asMap, \mute, ~buses[\mute3].asMap,
                \hpf, ~buses[\hpf3].asMap, \lpf, ~buses[\lpf3].asMap, \rq, ~buses[\rq3].asMap,
                \atk, ~buses[\atk3].asMap, \dec, ~buses[\dec3].asMap, \sus, ~buses[\sus3].asMap, \rls, ~buses[\rls3].asMap,
                \fx, ~buses[\fx3].asMap
            ], ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\cavernaOff, { |vel, noteNum|
        if(~notes1[noteNum].notNil) { ~notes1[noteNum].do(_.set(\gate, 0)); ~notes1[noteNum] = nil };
        if(~notes2[noteNum].notNil) { ~notes2[noteNum].do(_.set(\gate, 0)); ~notes2[noteNum] = nil };
        if(~notes3[noteNum].notNil) { ~notes3[noteNum].do(_.set(\gate, 0)); ~notes3[noteNum] = nil };
    }, srcID: ~myUid);

    MIDIdef.cc(\cavernaCC, { |val, num|
        var norm = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var ks = key.asString;
                var v = case
                    { ks.matchRegexp("lpf|hpf") } { norm.linexp(0, 1, 20, 18000) }
                    { ks.contains("rq") } { norm.linexp(0, 1, 1.0, 0.05) }
                    { ks.contains("pan") } { norm.linlin(0, 1, -1.0, 1.0) }
                    { ks.matchRegexp("atk|dec|sus|rls") } { norm.linexp(0, 1, 0.005, 5.0) }
                    { ks.matchRegexp("min|max") } { val }
                    { ks.contains("mute") } { if(val > 63, 1.0, 0.0) }
                    { ks.contains("delTime") } { norm.linexp(0, 1, 0.02, 1.0) }
                    { norm };
                ~ccVals[key] = v;
                if(~buses[key].notNil) { ~buses[key].set(v) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\cavernaPanic, { |val|
        if(val == 0) { ~releaseAll.value };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    defer {
        var screen = Window.availableBounds;
        var width = 760;
        var height = min(740, screen.height - 60);
        var pages = List.new;
        var tabBtns = List.new;
        var switchTab;
        var zoneMeta = [
            (title: "1: Subterraneo", idx: 1, fxLabel: "Mineral Fold"),
            (title: "2: Estalactite", idx: 2, fxLabel: "Calcario Disp"),
            (title: "3: Abobada", idx: 3, fxLabel: "Umidade")
        ];

        if(~mainWin.notNil and: { ~mainWin.isClosed.not }) { ~mainWin.close };
        ~ui = ();

        ~mainWin = Window("Caverna - Sintetizador Multitimbral", Rect(
            (screen.width - width) * 0.5,
            (screen.height - height) * 0.5,
            width, height
        ), scroll: true).background_(Color.gray(0.22));

        switchTab = { |activeIdx|
            pages.do { |pg, i| pg.visible = (i == activeIdx) };
            tabBtns.do { |b, i| b.value = if(i == activeIdx, 1, 0) };
        };

        zoneMeta.do { |zm, idx|
            var page = CompositeView(~mainWin, Rect(10, 42, width - 20, height - 155)).background_(Color.gray(0.86));
            var z = zm[\idx];
            var params = [
                [\vol, "Volume", ControlSpec(0, 1, \lin, 0.01)],
                [\pan, "Pan", ControlSpec(-1, 1, \lin, 0.01)],
                [\mute, "Mute (0/1)", ControlSpec(0, 1, \lin, 1)],
                [\min, "Min Note", ControlSpec(0, 127, \lin, 1)],
                [\max, "Max Note", ControlSpec(0, 127, \lin, 1)],
                [\hpf, "HPF (Hz)", ControlSpec(20, 18000, \exp, 1)],
                [\lpf, "LPF (Hz)", ControlSpec(20, 18000, \exp, 1)],
                [\rq, "Resonance", ControlSpec(1.0, 0.05, \exp, 0.01)],
                [\atk, "Attack", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\dec, "Decay", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\sus, "Sustain", ControlSpec(0, 1, \lin, 0.01)],
                [\rls, "Release", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\fx, zm[\fxLabel], ControlSpec(0, 1, \lin, 0.01)]
            ];

            pages.add(page);
            tabBtns.add(
                Button(~mainWin, Rect(10 + (idx * 190), 8, 180, 28))
                    .states_([[zm[\title], Color.black, Color.gray(0.78)], [zm[\title], Color.white, Color(0.2, 0.45, 0.72)]])
                    .action_({ switchTab.value(idx) })
            );

            StaticText(page, Rect(12, 8, 400, 22))
                .string_(zm[\title] ++ " (Zone " ++ z ++ ")")
                .font_(Font("Helvetica", 13, true));

            params.do { |p, pIdx|
                var key = (p[0].asString ++ z).asSymbol;
                var label = p[1] ++ " [CC " ++ ~cc[key] ++ "]";
                var sl = EZSlider(page, Rect(12, 36 + (pIdx * 34), width - 55, 28), label, p[2], { |ez|
                    ~ccVals[key] = ez.value;
                    if(~buses[key].notNil) { ~buses[key].set(ez.value) };
                }, initVal: ~ccVals[key], labelWidth: 165);
                ~ui[key] = sl;
            };
        };

        // Bottom Master Cavern FX & Panic Bar
        [
            [\delMix, "Eco Mix", ControlSpec(0, 1, \lin, 0.01), 10, height - 102],
            [\delTime, "Eco Time", ControlSpec(0.02, 1.0, \exp, 0.01), 10, height - 70],
            [\verbMix, "Cavern Verb", ControlSpec(0, 1, \lin, 0.01), 375, height - 102],
            [\verbRoom, "Cavern Size", ControlSpec(0, 1, \lin, 0.01), 375, height - 70]
        ].do { |item|
            var key = item[0];
            var sl = EZSlider(~mainWin, Rect(item[3], item[4], 355, 26), item[1] ++ " [CC " ++ ~cc[key] ++ "]", item[2], { |ez|
                ~ccVals[key] = ez.value;
                if(~buses[key].notNil) { ~buses[key].set(ez.value) };
            }, initVal: ~ccVals[key], labelWidth: 135);
            sl.setColors(Color.gray(0.22), Color.white);
            ~ui[key] = sl;
        };

        Button(~mainWin, Rect(10, height - 38, width - 20, 28))
            .states_([["PANIC (ALL NOTES OFF)", Color.white, Color(0.75, 0.15, 0.15)]])
            .action_({ ~releaseAll.value });

        switchTab.value(0);
        ~mainWin.front;

        Routine({
            while { ~mainWin.notNil and: { ~mainWin.isClosed.not } } {
                if(~ui.notNil) {
                    ~ccVals.keysValuesDo { |k, v|
                        if(~ui[k].notNil and: { v.notNil }) { ~ui[k].value = v };
                    };
                };
                0.05.wait;
            };
        }).play(AppClock);
    };
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
Ndef(\lunarVeil).fadeTime = 8;
Ndef(\lunarVeil, { |freq=220, amp=0.075, pan=0, cutoff=2600, drift=0.08, breath=0.12|
	var air, lowVoice, f1, f2, veil, shimmer, sig;
	air = PinkNoise.ar(0.16) + (BrownNoise.ar(0.07));
	f1 = (freq * 2.1 * SinOsc.kr(drift * 0.7).range(0.94, 1.06)).clip(180, 4200);
	f2 = (freq * 4.2 * SinOsc.kr(drift * 0.53).range(0.96, 1.04)).clip(400, 7500);
	lowVoice = SinOsc.ar(freq * [0.5, 0.503], 0, 0.12).sum;
	veil = BPF.ar(air, [f1, f2], [0.22, 0.17]).sum * 1.7;
	shimmer = SinOsc.ar(freq * [1.997, 2.009], 0, 0.025).sum;
	sig = LPF.ar((veil + lowVoice + shimmer) * SinOsc.kr(breath, [0, 1.2]).range(0.65, 1.0), cutoff.clip(300, 9000));
	sig = LeakDC.ar(sig).tanh;
	Pan2.ar(sig * amp, pan);
}).play;

Ndef(\lunarChimes).fadeTime = 6;
Ndef(\lunarChimes, { |freq=880, amp=0.055, pan=0, t_trig=0, decay=3.4, shimmer=0.35|
	var env, partials, strike, bell, sig;
	env = EnvGen.kr(Env.perc(0.004, decay.clip(0.4, 8), 1, -5), t_trig);
	strike = Decay2.ar(K2A.ar(t_trig), 0.002, 0.035) * WhiteNoise.ar(0.35);
	partials = SinOsc.ar(freq * [1, 1.498, 2.01, 2.76, 3.97], 0, [0.32, 0.17, 0.1, 0.055, 0.025]).sum;
	bell = (partials + (BPF.ar(strike, (freq * 3.8).clip(500, 12000), 0.16) * 0.32));
	sig = bell * env * (1 + shimmer.clip(0, 1));
	sig = LeakDC.ar(sig).tanh;
	Pan2.ar(sig * amp, pan);
}).play;

Ndef(\lunarSubveil).fadeTime = 10;
Ndef(\lunarSubveil, { |freq=55, amp=0.085, pan=0, cutoff=420, drift=0.035|
	var tide, sub, harmonics, filtered, sig;
	tide = SinOsc.kr(drift).range(0.72, 1.0);
	sub = SinOsc.ar([freq, freq * 1.006], 0, 0.55).sum;
	harmonics = SinOsc.ar(freq * [2.01, 3.02], 0, [0.12, 0.055]).sum;
	filtered = LPF.ar(sub + harmonics, (cutoff * SinOsc.kr(drift * 1.7).range(0.78, 1.22)).clip(90, 1200));
	sig = LeakDC.ar(filtered * tide).tanh;
	Pan2.ar(sig * amp, pan);
}).play;

Pbindef(\lunarChimesSeq,
	\dur, Pseq([1.25, 0.75, 1.75, 0.5, 2.0, 1.0, 1.5], inf),
	\freq, Pseq([1174.66, 1396.91, 1046.5, 1567.98, 1318.51, 987.77, 1760], inf) * Pwhite(0.997, 1.003, inf),
	\decay, Pwhite(2.2, 5.2, inf),
	\shimmer, Pwhite(0.2, 0.65, inf),
	\amp, Pwhite(0.035, 0.06, inf),
	\pan, Pseq([-0.65, 0.35, 0.72, -0.22, 0.48, -0.5, 0.1], inf),
	\t_trig, 1
);
Ndef(\lunarChimes)[1] = \set -> Pbindef(\lunarChimesSeq);

Pbindef(\lunarVeilSeq,
	\dur, Pseq([5.5, 4.0, 6.5, 3.5], inf),
	\freq, Pseq([196, 220, 174.61, 207.65, 185, 233.08], inf) * Pwhite(0.998, 1.002, inf),
	\cutoff, Pseq([2100, 2850, 1900, 3200, 2400], inf),
	\drift, Pwhite(0.045, 0.11, inf),
	\breath, Pwhite(0.07, 0.16, inf),
	\amp, Pwhite(0.055, 0.085, inf),
	\pan, Pwhite(-0.25, 0.25, inf)
);
Ndef(\lunarVeil)[1] = \set -> Pbindef(\lunarVeilSeq);

Pbindef(\lunarSubveilSeq,
	\dur, Pseq([8, 6, 10, 7], inf),
	\freq, Pseq([41.2, 46.25, 38.89, 43.65, 36.71], inf) * Pwhite(0.999, 1.001, inf),
	\cutoff, Pseq([330, 480, 370, 520], inf),
	\drift, Pwhite(0.025, 0.052, inf),
	\amp, Pwhite(0.065, 0.095, inf),
	\pan, Pwhite(-0.12, 0.12, inf)
);
Ndef(\lunarSubveil)[1] = \set -> Pbindef(\lunarSubveilSeq);
)

