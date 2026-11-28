// PERFORMANCE BENCHMARK: Claude Sonnet 5.5 (openrouter:anthropic/claude-sonnet-5.5)
// Date: 2026-11-23T12:48:58.205541+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// ADD_INSTRUMENT: Gelo Infinito — lâminas de gelo, cascos granulares e sopro glacial
Ndef(\geloLaminas, { |freq=2400, amp=0.12, pan=0, t_trig=1, cutoff=6000, rq=0.2, atk=0.01, rel=0.6, scrape=0.5, grainRate=6, wind=0.35|
	var env, trigA, blade, crystal, hooves, dust, hoofEnv, glacial, harmonics, sig, left, right, wobble;

	env = EnvGen.kr(Env.perc(atk.clip(0.002, 1.0), rel.clip(0.05, 4.0)), t_trig, doneAction: 0);
	trigA = K2A.ar(t_trig);
	wobble = LFNoise1.kr(0.3).range(0.97, 1.03);

	// Lâminas de gelo raspando num cristal instável
	blade = BPF.ar(PinkNoise.ar(0.6), (freq * wobble).clip(200, 12000), rq.clip(0.05, 1.0)) * 2.5;
	blade = blade * (0.4 + (LFNoise2.kr(7).range(0, 0.6) * scrape));
	crystal = Mix.fill(4, { |i|
		SinOsc.ar((freq * (1 + (i * 0.618)) * wobble).clip(100, 14000), 0, 0.06 / (i + 1))
	}) * Decay2.ar(trigA, 0.003, rel.clip(0.05, 4.0));

	// Estalidos granulares irregulares que aceleram como cascos
	dust = Dust.ar(grainRate.clip(0.5, 60) * LFNoise1.kr(0.2).range(0.6, 2.2));
	hoofEnv = Decay2.ar(dust, 0.0008, 0.02);
	hooves = BPF.ar(WhiteNoise.ar(0.8), TRand.ar(1200, 5200, dust).clip(300, 9000), 0.3) * hoofEnv * 3.0;
	hooves = hooves + (SinOsc.ar(TRand.ar(180, 420, dust)) * hoofEnv * 0.4);

	// Sopro glacial harmônico
	harmonics = Mix.fill(5, { |i|
		BPF.ar(PinkNoise.ar(0.5), ((freq * 0.25) * (i + 1) * 1.5).clip(150, 9000), 0.05) * (0.8 / (i + 1))
	});
	glacial = harmonics * wind * LFNoise1.kr(0.1).range(0.4, 1.0) * 3.0;

	sig = ((blade * env) + crystal + hooves + glacial);
	sig = LPF.ar(sig, cutoff.clip(500, 16000));
	sig = LeakDC.ar(sig);

	left = sig;
	right = DelayC.ar(sig, 0.05, LFNoise1.kr(0.15).range(0.008, 0.04));
	Balance2.ar(left, right, pan, amp);
}).fadeTime_(3).play;

Pbindef(\geloLaminasSeq,
	\dur, Pseq([0.5, 0.25, 0.25, 0.75, 0.125, 0.125, 0.25, 1.5, 0.2, 0.2, 0.15, 0.1, 0.1, 2.0], inf),
	\freq, Pseq([2400, 3100, 2750, 3900, 4800, 5200, 3300, 1900], inf),
	\cutoff, Pwhite(3500, 9500, inf),
	\rq, Pwhite(0.08, 0.35, inf),
	\atk, Pwhite(0.005, 0.08, inf),
	\rel, Pwhite(0.2, 1.4, inf),
	\scrape, Pwhite(0.2, 1.0, inf),
	\grainRate, Pseq([3, 5, 8, 14, 24, 40, 18, 6], inf),
	\wind, Pseq([0.2, 0.3, 0.45, 0.6, 0.35], inf),
	\amp, Pexprand(0.07, 0.15, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);

Ndef(\geloLaminas)[1] = \set -> Pbindef(\geloLaminasSeq);

// Gelo distante: reverb ampla de planície congelada
Ndef(\geloLaminas)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.6, 0.9, 0.2)
};
Ndef(\geloLaminas).set(\wet10, 0.4);

// Pbindef(\geloLaminasSeq).stop; Ndef(\geloLaminas).clear(4); // Rollback: remove this instrument
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
var tmp;
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// ---------- SynthDefs ----------
SynthDef(\cortBatida, { |out=0, freq=180, amp=0.15, pan=0, atk=0.002, rel=0.3, cut=1800|
	var env, sig, thump, slap;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	thump = SinOsc.ar(freq * XLine.kr(1.6, 1, 0.05), 0, 0.7);
	slap = BPF.ar(WhiteNoise.ar, (cut).clip(40, 18000), 0.3) * Decay2.ar(Impulse.ar(0), 0.001, 0.05);
	sig = (thump * 0.6) + (slap * 1.2);
	sig = LPF.ar(sig, cut.clip(40, 18000));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

SynthDef(\cortMarrao, { |out=0, freq=2400, amp=0.12, pan=0, atk=0.001, rel=0.5, rq=0.2|
	var env, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
	sig = SinOsc.ar(freq, 0, 0.4) + SinOsc.ar(freq * 2.76, 0, 0.25) + SinOsc.ar(freq * 5.4, 0, 0.12);
	sig = sig + (RHPF.ar(WhiteNoise.ar(0.4), (freq * 1.5).clip(40, 18000), rq.clip(0.05, 1.0)) * Decay2.ar(Impulse.ar(0), 0.0005, 0.03));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

SynthDef(\cortBronze, { |out=0, freq=220, amp=0.12, pan=0, atk=0.003, rel=5.0, det=1.0|
	var env, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	sig = SinOsc.ar(freq, 0, 0.5) + SinOsc.ar(freq * 2.01 * det, 0, 0.25)
		+ SinOsc.ar(freq * 2.98, 0, 0.18) + SinOsc.ar(freq * 4.17, 0, 0.1) + SinOsc.ar(freq * 5.43, 0, 0.06);
	sig = sig + (SinOsc.ar(freq * 0.5, 0, 0.3) * 0.8);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// ---------- Continuous textures ----------
Ndef(\cortAgua, { |amp=0.1|
	var n, l, r, drip;
	n = BPF.ar(PinkNoise.ar, LFNoise1.kr(0.4).range(1500, 4200), 0.4);
	drip = Dust.ar(12) * 0.5;
	drip = Ringz.ar(drip, TRand.kr(800, 2500, Dust.kr(10)), 0.05) * 0.4;
	l = (n * 0.4) + drip;
	r = (DelayC.ar(n, 0.05, LFNoise1.kr(0.2).range(0.005, 0.03)) * 0.4) + DelayC.ar(drip, 0.03, 0.013);
	[l, r] * amp * LFNoise1.kr(0.1).range(0.6, 1.0);
});

Ndef(\cortMar, { |amp=0.1|
	var n, tide, l, r;
	tide = SinOsc.kr(0.08).range(0.3, 1.0);
	n = LPF.ar(PinkNoise.ar(0.5) + BrownNoise.ar(0.3), LFNoise1.kr(0.1).range(300, 900));
	l = n * tide + (SinOsc.ar(55, 0, 0.05));
	r = DelayC.ar(n, 0.06, 0.02) * tide + (SinOsc.ar(55.3, 0, 0.05));
	[l, r] * amp;
});

Ndef(\pieceMix_cortico, { |amp=1|
	var in, tex, sig, rev;
	in = In.ar(~synthBus, 2);
	tex = Ndef.ar(\cortAgua, 2) + Ndef.ar(\cortMar, 2);
	sig = in + tex;
	rev = FreeVerb2.ar(sig[0], sig[1], 0.25, 0.75, 0.4);
	sig = Limiter.ar(LeakDC.ar(rev), 0.85);
	sig * amp;
}).play;

// safety limiter on master
Ndef(\safetyLimiter, { Limiter.ar(In.ar(0, 2), 0.95) });

Tdef(\masterScore, {
	s.sync;
	Ndef(\cortAgua).fadeTime = 3.0;
	Ndef(\cortMar).fadeTime = 3.0;
	Ndef(\cortAgua).set(\amp, 0.1);
	Ndef(\cortMar).set(\amp, 0.0);

	// Section 1: despertar
	Pbindef(\cortRoupa, \instrument, \cortBatida, \out, ~synthBus,
		\dur, Pseq([0.75, 0.5, 0.5, 0.75, 1.0], inf),
		\freq, Pseq([150, 170, 160, 190, 140], inf),
		\cut, Pwhite(900, 2200, inf),
		\rel, Pwhite(0.15, 0.35, inf),
		\amp, Pexprand(0.1, 0.22, inf),
		\pan, Pwhite(-0.6, 0.6, inf)).play;
	10.wait;

	// Section 2: clímax polirrítmico
	Ndef(\cortAgua).xset(\amp, 0.06);
	Pbindef(\cortMarrao, \instrument, \cortMarrao, \out, ~synthBus,
		\dur, Pseq([0.25, 0.25, 0.5, 0.375, 0.375, 0.25], inf),
		\freq, Pseq([2400, 3100, 2750, 3600, 2200, 3900], inf),
		\rq, Pwhite(0.1, 0.4, inf),
		\rel, Pwhite(0.2, 0.7, inf),
		\amp, Pexprand(0.07, 0.15, inf),
		\pan, Pwhite(-0.8, 0.8, inf)).play;
	Pbindef(\cortDinamite, \instrument, \cortBatida, \out, ~synthBus,
		\dur, Pseq([3, 2.25, 2.75], inf),
		\freq, Pseq([48, 42, 55], inf),
		\cut, 400, \rel, 1.6,
		\amp, 0.35, \pan, 0).play;
	Pbindef(\cortRoupa, \dur, Pseq([0.25, 0.25, 0.5, 0.25, 0.25, 0.5], inf), \amp, Pexprand(0.12, 0.25, inf));
	10.wait;

	// Section 3: crepúsculo portuário
	Pbindef(\cortMarrao).stop;
	Pbindef(\cortDinamite).stop;
	Pbindef(\cortRoupa).stop;
	Ndef(\cortAgua).xset(\amp, 0.0);
	Ndef(\cortMar).xset(\amp, 0.14);
	Pbindef(\cortSinos, \instrument, \cortBronze, \out, ~synthBus,
		\dur, Pseq([4, 3, 5], inf),
		\freq, Pseq([196, 147, 131, 165], inf),
		\det, Pwhite(0.995, 1.01, inf),
		\rel, Pwhite(4, 7, inf),
		\amp, Pexprand(0.08, 0.13, inf),
		\pan, Pwhite(-0.5, 0.5, inf)).play;
	12.wait;

	// Fade out
	Pbindef(\cortSinos).stop;
	3.wait;
	Ndef(\cortAgua).clear(6);
	Ndef(\cortMar).clear(6);
	Ndef(\pieceMix_cortico).clear(8);
	8.wait;
	Ndef(\safetyLimiter).clear(2);
	Pbindef(\cortRoupa).clear;
	Pbindef(\cortMarrao).clear;
	Pbindef(\cortDinamite).clear;
	Pbindef(\cortSinos).clear;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~myInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~myUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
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
    };
    if(~myInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~myInDevice.isNil) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~myInDevice.isNil) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~myInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~myInDevice = MIDIClient.sources.first;
    };
    if(~myInDevice.notNil) {
        try { MIDIIn.connect(0, ~myInDevice); } { MIDIIn.connectAll; };
        ~myUid = ~myInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~myUid = nil;
    };
};

s.waitForBoot({
    var labels, mkSlider, y;

    ~ccVals = (vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5);
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: dry cracking string under tension
    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, exc, str, crackle, sig;
        env = EnvGen.kr(Env.adsr(0.003, 0.4, 0.5, 0.8), gate, doneAction: 2);
        exc = Decay2.ar(Impulse.ar(0), 0.001, 0.02) * WhiteNoise.ar;
        str = CombC.ar(exc + (Saw.ar(freq * [1, 1.003]).sum * 0.08 * env), 0.05, (1 / freq.max(30)).clip(0.0005, 0.04), 1.5 + (vel * 2));
        crackle = Dust2.ar(30 + (vel * 80)) * 0.3 * env;
        sig = str + crackle;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5);
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.4.clip(0.05, 1.0));
        sig = LeakDC.ar(sig).tanh * env * vel * vol;
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Zone 2: shimmering heat mirage
    SynthDef(\zone2Voice, { |out=0, freq=440, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, wob, sig;
        env = EnvGen.kr(Env.adsr(0.3, 0.5, 0.7, 2.0), gate, doneAction: 2);
        wob = SinOsc.kr(LFNoise1.kr(0.5).range(3, 9)).range(0.995, 1.005);
        sig = SinOsc.ar(freq * wob * [1, 2.01, 3.02], 0, [0.5, 0.25, 0.12]).sum;
        sig = sig * SinOsc.ar(LFNoise1.kr(2).range(6, 14)).range(0.5, 1);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5);
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.3.clip(0.05, 1.0));
        sig = sig * env * vel * vol;
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Dry thunder
    SynthDef(\thunderDry, { |out=0, amp=0.5|
        var env, sig;
        env = EnvGen.kr(Env.perc(0.005, 3.5, 1, -5), doneAction: 2);
        sig = LPF.ar(BrownNoise.ar, XLine.kr(1800, 90, 3).clip(40, 18000)) * 2;
        sig = sig + (SinOsc.ar(XLine.kr(70, 32, 2)) * 0.8);
        sig = sig.tanh * env * amp;
        Out.ar(out, Pan2.ar(sig, 0));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, wet, sig;
        dry = In.ar(inBus, 2);
        wet = FreeVerb2.ar(dry[0], dry[1], 1.0, (fxDecay / 6).clip(0.1, 0.98), 0.3);
        sig = XFade2.ar(dry, wet, (fxMix * 2) - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [\inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap]);
    ~notes = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var z, name, v;
        z = if(num < 60) { 0 } { 1 };
        name = if(z == 0) { \zone1Voice } { \zone2Voice };
        v = vel / 127;
        if(~notes[z][num].notNil) { ~notes[z][num].set(\gate, 0) };
        if(num == 36 or: { num == 37 }) {
            Synth(\thunderDry, [\out, ~masterBus, \amp, 0.3 + (v * 0.5)], ~synthGroup);
        };
        ~notes[z][num] = Synth(name, [\out, ~masterBus, \freq, num.midicps, \vel, v,
            \vol, ~buses[("vol" ++ (z + 1)).asSymbol].asMap,
            \lpf, ~buses[("lpf" ++ (z + 1)).asSymbol].asMap,
            \hpf, ~buses[("hpf" ++ (z + 1)).asSymbol].asMap,
            \pan, ~buses[("pan" ++ (z + 1)).asSymbol].asMap], ~synthGroup);
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~notes[z][num].notNil) { ~notes[z][num].set(\gate, 0); ~notes[z][num] = nil; };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum|
        var n = val / 127;
        var set = { |k, v| ~ccVals[k] = v; ~buses[k].set(v); };
        case
        { ccNum == ~cc[\vol1] } { set.(\vol1, n) }
        { ccNum == ~cc[\lpf1] } { set.(\lpf1, n.linexp(0, 1, 200, 12000)) }
        { ccNum == ~cc[\hpf1] } { set.(\hpf1, n.linexp(0, 1, 40, 4000)) }
        { ccNum == ~cc[\pan1] } { set.(\pan1, (n * 2) - 1) }
        { ccNum == ~cc[\vol2] } { set.(\vol2, n) }
        { ccNum == ~cc[\lpf2] } { set.(\lpf2, n.linexp(0, 1, 200, 12000)) }
        { ccNum == ~cc[\hpf2] } { set.(\hpf2, n.linexp(0, 1, 40, 4000)) }
        { ccNum == ~cc[\pan2] } { set.(\pan2, (n * 2) - 1) }
        { ccNum == ~cc[\fxMix] } { set.(\fxMix, n) }
        { ccNum == ~cc[\fxDecay] } { set.(\fxDecay, n.linlin(0, 1, 0.5, 6)) };
    }, srcID: ~myUid);

    defer {
        labels = [
            [\vol1, "Corda Vol", 0, 1], [\lpf1, "Corda LPF", 200, 12000], [\hpf1, "Corda HPF", 40, 4000],
            [\vol2, "Miragem Vol", 0, 1], [\lpf2, "Miragem LPF", 200, 12000], [\hpf2, "Miragem HPF", 40, 4000],
            [\fxMix, "FX Mix", 0, 1], [\fxDecay, "FX Decay", 0.5, 6]
        ];
        ~mainWin = Window("Caatinga - Trovoada Sertaneja", Rect(100, 100, 620, 400)).front;
        ~mainWin.background = Color.fromHexString("#1A1A24");
        y = 15;
        labels.do { |item, i|
            var k, lbl, sl, lo, hi;
            k = item[0]; lo = item[2]; hi = item[3];
            lbl = StaticText(~mainWin, Rect(15, y, 120, 25)).string_(item[1]).stringColor_(Color.white);
            sl = Slider(~mainWin, Rect(140, y, 380, 25)).value_(~ccVals[k].explin(lo.max(0.001), hi, 0, 1).clip(0, 1));
            if(hi <= 6 and: { lo < 1 }) { sl.value_(~ccVals[k].linlin(lo, hi, 0, 1)) };
            sl.action = { |sld|
                var val;
                val = if(hi <= 6) { sld.value.linlin(0, 1, lo, hi) } { sld.value.linexp(0, 1, lo.max(40), hi) };
                ~ccVals[k] = val;
                ~buses[k].set(val);
            };
            y = y + 35;
        };
        Button(~mainWin, Rect(15, y + 10, 200, 40)).states_([["Trovão Seco", Color.white, Color.fromHexString("#553322")]])
            .action_({ Synth(\thunderDry, [\out, ~masterBus, \amp, 0.7], ~synthGroup); });
    };
});
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Névoa alva, carrilhões translúcidos e ressonâncias graves subterrâneas (fluxo contínuo)

// Layer 1: \nevoaAlva — pad de névoa com micro-afinações em batimento, sempre ativo
Ndef(\nevoaAlva).fadeTime = 6;
Ndef(\nevoaAlva, { |freq=220, amp=0.12, pan=0.0, cutoff=2400, drift=0.05|
	var mod, voices, air, sig, l, r;
	mod = LFNoise1.kr(0.13).range(0.994, 1.006);
	voices = [1, 1.0035, 1.5, 1.5061, 2.0, 2.0092, 3.0].collect({ |ratio, i|
		SinOsc.ar(freq * ratio * mod * (1 + (LFNoise1.kr(drift + (i * 0.011)) * 0.003)), i * 0.7, 0.14 / (i + 1).sqrt);
	});
	air = BPF.ar(PinkNoise.ar(0.25), LFNoise1.kr(0.09).range(1800, 5200), 0.3) * 0.5;
	sig = Mix(voices) + air;
	sig = LPF.ar(sig, (cutoff * LFNoise1.kr(0.07).range(0.7, 1.3)).clip(300, 9000));
	l = sig;
	r = DelayC.ar(sig, 0.05, LFNoise1.kr(0.1).range(0.012, 0.04));
	sig = Balance2.ar(l, r, pan + LFNoise1.kr(0.05) * 0.4) * amp;
	Limiter.ar(LeakDC.ar(sig), 0.8);
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.3)
};
Ndef(\nevoaAlva).set(\wet10, 0.4);

Pbindef(\nevoaAlvaSeq,
	\dur, Pseq([8, 10, 9, 12], inf),
	\freq, Pseq([220, 246.94, 196, 220 * 1.0059], inf),
	\cutoff, Pwhite(1600, 3600, inf),
	\pan, Pwhite(-0.3, 0.3, inf),
	\amp, Pwhite(0.10, 0.14, inf)
);
Ndef(\nevoaAlva)[1] = \set -> Pbindef(\nevoaAlvaSeq);

// Layer 2: \carrilhaoLuar — carrilhões cristalinos translúcidos
Ndef(\carrilhaoLuar).fadeTime = 4;
Ndef(\carrilhaoLuar, { |freq=880, amp=0.09, pan=0.0, t_trig=1, decay=3.0, modIdx=0.5|
	var env, trig, exc, bells, sig;
	trig = K2A.ar(t_trig);
	env = EnvGen.ar(Env.perc(0.005, decay.clip(0.5, 6), 1, -4), t_trig, doneAction: 0);
	exc = Decay2.ar(trig, 0.001, 0.02) * PinkNoise.ar(0.3);
	bells = DynKlank.ar(
		Ref([[1, 2.76, 5.4, 8.93], [1, 0.5, 0.3, 0.15], [decay, decay * 0.7, decay * 0.5, decay * 0.3]]),
		exc, freq.clip(200, 4000)
	);
	sig = bells * 5 + (SinOsc.ar(freq * 1.002, 0, 0.15) * env) + (SinOsc.ar(freq * 0.998 * 2, 0, 0.06) * env);
	sig = LeakDC.ar(sig);
	sig = Pan2.ar(sig * amp, pan);
	Limiter.ar(sig, 0.8);
}).play;

Ndef(\carrilhaoLuar)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.92, 0.2)
};
Ndef(\carrilhaoLuar)[11] = \filter -> { |in|
	CombC.ar(in, 0.8, [0.43, 0.57], 4.0)
};
Ndef(\carrilhaoLuar).set(\wet10, 0.45, \wet11, 0.15);

Pbindef(\carrilhaoLuarSeq,
	\dur, Pwrand([1.5, 2.5, 3.5, 5.0], [0.3, 0.3, 0.25, 0.15], inf),
	\scale, Scale.dorian,
	\root, 9,
	\octave, Pwrand([5, 6], [0.65, 0.35], inf),
	\degree, Pseq([0, 4, 2, 6, 7, 4, 1, 5], inf),
	\decay, Pwhite(2.0, 5.0, inf),
	\amp, Pwhite(0.06, 0.11, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\carrilhaoLuar)[1] = \set -> Pbindef(\carrilhaoLuarSeq);

// Layer 3: \ressonanciaFunda — ressonância grave subterrânea com batimentos lentos
Ndef(\ressonanciaFunda).fadeTime = 8;
Ndef(\ressonanciaFunda, { |freq=55, amp=0.16, pan=0.0, cutoff=260|
	var sub, beat, sig;
	sub = SinOsc.ar([freq, freq * 1.0065], 0, 0.5) + SinOsc.ar(freq * 2.0 * LFNoise1.kr(0.06).range(0.998, 1.002), 0, 0.2);
	beat = BPF.ar(BrownNoise.ar(0.4), LFNoise1.kr(0.05).range(80, 220), 0.4) * 0.6;
	sig = LPF.ar(sub + beat, cutoff.clip(60, 800));
	sig = sig * LFNoise1.kr(0.08).range(0.6, 1.0);
	sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
	Limiter.ar(LeakDC.ar(sig), 0.8);
}).play;

Ndef(\ressonanciaFunda)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.8, 0.5)
};
Ndef(\ressonanciaFunda).set(\wet10, 0.3);

Pbindef(\ressonanciaFundaSeq,
	\dur, Pseq([14, 16, 12, 18], inf),
	\freq, Pseq([55, 49, 55 * 1.0118, 41.2], inf),
	\cutoff, Pwhite(180, 380, inf),
	\pan, Pwhite(-0.2, 0.2, inf)
);
Ndef(\ressonanciaFunda)[1] = \set -> Pbindef(\ressonanciaFundaSeq);
)

