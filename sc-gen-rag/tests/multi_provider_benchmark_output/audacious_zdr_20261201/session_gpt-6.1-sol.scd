// PERFORMANCE BENCHMARK: OpenAI GPT-6.1 Sol (openrouter:openai/gpt-6.1-sol)
// Date: 2026-12-01T16:13:58.428404+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
Ndef(\invisibleIce).fadeTime = 4;
Ndef(\invisibleIce, { |freq=146.83, cutoff=5400, rq=0.16, amp=0.2, pan=0, atk=0.12, rel=18, t_trig=1|
	var env, journey, density, impact, crystal, scrape, breath, harmonics, dissolve, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
	journey = EnvGen.kr(Env([0, 1, 1], [rel * 0.75, rel * 0.25]), t_trig, doneAction: 0);
	density = journey.linexp(0, 1, 3, 65);
	dissolve = journey.linlin(0.6, 1, 0, 1).clip(0, 1);
	impact = Decay2.ar(Dust.ar(density), 0.0005, 0.018) * WhiteNoise.ar;
	crystal = Mix(Ringz.ar(
		impact,
		(freq * [7.13, 10.07, 14.31, 19.77] * LFNoise1.kr(2).range(0.985, 1.015)).clip(20, 18000),
		[0.08, 0.13, 0.21, 0.11]
	)) / 4.sqrt;
	crystal = (crystal * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6)).tanh;
	scrape = BPF.ar(
		PinkNoise.ar,
		(cutoff * LFNoise1.kr(7).range(0.45, 1.4)).clip(20, 18000),
		rq.clip(0.05, 1)
	) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
	scrape = scrape * LFNoise2.kr(11).range(0.1, 0.7);
	harmonics = Mix(SinOsc.ar(freq * [1, 2, 3, 5], 0, [1, 0.45, 0.25, 0.12])) / 4.sqrt;
	breath = BPF.ar(PinkNoise.ar, (freq * 4).clip(20, 18000), 0.25) * 2;
	breath = (breath + harmonics) / 2.sqrt;
	sig = ((crystal + scrape) * (1 - dissolve)) + (breath * dissolve);
	sig = Pan2.ar(sig * env * amp, (pan + SinOsc.kr(0.13).range(-0.25, 0.25)).clip(-1, 1));
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\invisibleIceSeq,
	\dur, Pseq([20, 24, 18, 28], inf),
	\freq, Pseq([146.83, 138.59, 110, 164.81], inf),
	\cutoff, Pseq([5400, 7100, 4300, 6200], inf),
	\rq, Pwhite(0.1, 0.22, inf),
	\atk, 0.12,
	\rel, Pseq([23, 27, 21, 31], inf),
	\amp, 0.22,
	\pan, Pwhite(-0.3, 0.3, inf),
	\t_trig, 1
);
Ndef(\invisibleIce)[1] = \set -> Pbindef(\invisibleIceSeq);
Ndef(\invisibleIce)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.45, 0.9, 0.48);
};
Ndef(\invisibleIce).set(\wet10, 0.38);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
if(~synthBus.isNil or: { ~synthBus.index.isNil }) {
	~synthBus = Bus.audio(s, 2);
};

// I: Stone washbasins and the dry answer of laundry against wood.
SynthDef(\cariocaWoodWater, { |out=0, freq=220, amp=0.20, pan=0, atk=0.003, rel=0.35|
	var env, knock, splash, sig;
	env = EnvGen.ar(Env.perc(atk, rel), doneAction: 2);
	knock = Mix(SinOsc.ar(freq * [1, 1.47, 2.31], 0, [1, 0.5, 0.25])) / 3.sqrt;
	splash = BPF.ar(WhiteNoise.ar, (freq * 9).clip(40, 18000), 0.35.clip(0.05, 1.0)) * 3;
	sig = (knock * 0.7) + (splash * 0.3);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// II: A muffled quarry charge, with a falling chest resonance.
SynthDef(\cariocaQuarryCharge, { |out=0, freq=55, amp=0.20, pan=0, atk=0.008, rel=2.0|
	var env, fall, rubble, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	fall = XLine.kr(freq * 2.7, freq, rel);
	rubble = RLPF.ar(BrownNoise.ar, (fall * 8).clip(40, 18000), 0.6.clip(0.05, 1.0));
	sig = ((SinOsc.ar(fall) * 0.8) + (rubble * 2)).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Steel becomes bronze as the same inharmonic body slows and darkens.
SynthDef(\cariocaSteelBronze, { |out=0, freq=440, amp=0.20, pan=0, atk=0.002, rel=1.0, cutoff=9000|
	var env, partials, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -3), doneAction: 2);
	partials = SinOsc.ar(freq * [1, 2.01, 2.76, 4.07, 5.43], 0, [1, 0.55, 0.42, 0.25, 0.12]);
	sig = Mix(partials) / 5.sqrt;
	sig = LPF.ar(sig, cutoff.clip(40, 18000));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

Ndef(\cariocaBicasSea, { |amp=0.16, night=0, flow=1|
	var water, drops, swell, sig;
	water = BPF.ar(PinkNoise.ar(1 ! 2),
		(LFNoise1.kr([0.19, 0.23]).range(650, 2200) * (1 - (night * 0.65))).clip(40, 18000),
		0.4.clip(0.05, 1.0)) * 3;
	drops = Ringz.ar(Dust.ar([9, 12] * flow),
		[1250, 1780], 0.025) * 0.045 * (1 - night);
	swell = SinOsc.kr([0.11, 0.083]).range(0.25, 1);
	sig = (water * swell) + drops;
	sig * amp;
});

Ndef(\cariocaMorningRumor, { |amp=0.055, warmth=1|
	var breath, voices, sig;
	breath = PinkNoise.ar;
	voices = Mix(BPF.ar(breath, [420, 870, 1530], 0.18.clip(0.05, 1.0))) * 4 / 3.sqrt;
	sig = voices * LFNoise2.kr(3.7).range(0.1, 1);
	Pan2.ar(sig, SinOsc.kr(0.17).range(-0.5, 0.5)) * amp * warmth;
});

// This limiter protects only the new submix; existing ice remains untouched.
Ndef(\safetyLimiter, { |wet=0.22|
	var sig, space;
	sig = In.ar(~synthBus, 2)
		+ Ndef.ar(\cariocaBicasSea, 2)
		+ Ndef.ar(\cariocaMorningRumor, 2);
	space = FreeVerb2.ar(sig[0], sig[1], wet, 0.86, 0.48);
	sig = Compander.ar(space, space, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play(0);

Tdef(\masterScore, {
	s.sync;
	Ndef(\cariocaBicasSea).fadeTime = 3;
	Ndef(\cariocaMorningRumor).fadeTime = 3;
	Ndef(\safetyLimiter).fadeTime = 3;

	// 0-8 seconds: liquid awakening, asymmetrical wooden strokes.
	Pbindef(\cariocaLaundrySeq,
		\instrument, \cariocaWoodWater, \out, ~synthBus,
		\dur, Pseq([0.5, 0.25, 0.5, 0.75, 0.25, 0.75], inf),
		\freq, Pseq([180, 240, 165, 210, 280], inf),
		\amp, Pseq([0.13, 0.08, 0.16, 0.10, 0.12], inf),
		\rel, 0.3, \pan, Pwhite(-0.65, 0.65, inf)
	).play;
	8.wait;

	// 8-18 seconds: independent cycles of steel, wood and distant charges.
	Ndef(\cariocaBicasSea).xset(\flow, 1.8, \amp, 0.18);
	Ndef(\cariocaMorningRumor).xset(\amp, 0.085);
	Pbindef(\cariocaLaundrySeq, \dur, Pseq([0.25, 0.25, 0.375], inf), \amp, 0.13);
	Pbindef(\cariocaHammerSeq,
		\instrument, \cariocaSteelBronze, \out, ~synthBus,
		\dur, Pseq([0.3, 0.3, 0.6, 0.3, 0.9], inf),
		\freq, Pseq([970, 730, 1160, 820, 1410], inf),
		\amp, Pwhite(0.09, 0.17, inf), \rel, 0.45,
		\pan, Pseq([-0.6, 0.4, -0.2, 0.7], inf)
	).play;
	Pbindef(\cariocaChargeSeq,
		\instrument, \cariocaQuarryCharge, \out, ~synthBus,
		\dur, Pseq([3.5, 2.75, 3.75], inf),
		\freq, Pseq([48, 61, 43], inf),
		\amp, 0.24, \rel, 2.3, \pan, -0.25
	).play;
	10.wait;

	// 18-26 seconds: sudden dusk; bronze spirals above the sleeping quay.
	Pbindef(\cariocaLaundrySeq).stop;
	Pbindef(\cariocaChargeSeq).stop;
	Pbindef(\cariocaHammerSeq).stop;
	Ndef(\cariocaMorningRumor).xset(\warmth, 0);
	Ndef(\cariocaBicasSea).xset(\night, 1, \flow, 0.2, \amp, 0.16);
	Ndef(\safetyLimiter).xset(\wet, 0.58);
	Pbindef(\cariocaHarborBellSeq,
		\instrument, \cariocaSteelBronze, \out, ~synthBus,
		\dur, Pseq([3, 2, 3], inf),
		\freq, Pseq([146.83, 110, 138.59], inf),
		\amp, 0.22, \atk, 0.008, \rel, 5,
		\cutoff, 2600, \pan, Pseq([0.3, -0.3, 0.1], inf)
	).play;
	8.wait;

	Pbindef(\cariocaHarborBellSeq).stop;
	Ndef(\cariocaMorningRumor).clear(4);
	Ndef(\cariocaBicasSea).clear(6);
	6.wait;
	Ndef(\safetyLimiter).clear(2);
	2.wait;
	Tdef(\masterScore).stop;
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
var specs;
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92, heat: 1, tension: 71, thunder: 93
);
specs = [
    [\vol1, "Corda / volume - CC 7", 0, 0.8, \lin],
    [\lpf1, "Madeira / brilho - CC 74", 40, 18000, \exp],
    [\hpf1, "Secura / graves - CC 75", 40, 4000, \exp],
    [\pan1, "Corda / panorama - CC 10", -1, 1, \lin],
    [\tension, "Tensao - CC 71", 0, 1, \lin],
    [\min1, "Corda / nota minima", 0, 127, \lin],
    [\max1, "Corda / nota maxima", 0, 127, \lin],
    [\vol2, "Miragem / volume - CC 20", 0, 0.8, \lin],
    [\lpf2, "Miragem / brilho - CC 21", 40, 18000, \exp],
    [\hpf2, "Miragem / graves - CC 22", 40, 4000, \exp],
    [\pan2, "Miragem / panorama - CC 23", -1, 1, \lin],
    [\heat, "Mormaco / modulacao - CC 1", 0, 1, \lin],
    [\min2, "Miragem / nota minima", 0, 127, \lin],
    [\max2, "Miragem / nota maxima", 0, 127, \lin],
    [\fxMix, "Espaco / mistura - CC 91", 0, 1, \lin],
    [\fxDecay, "Eco / duracao - CC 92", 0.2, 8, \exp],
    [\thunder, "Trovoada / intensidade - CC 93", 0, 0.8, \lin],
    [\pressure, "Pressao / aftertouch", 0, 1, \lin]
];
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
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not }
            and: { d.contains("wavetable").not }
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
    ~ccVals = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5, heat: 0.25, tension: 0.55,
        pressure: 0, thunder: 0.45
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7,
        vol=0.38, lpf=3500, hpf=60, pan=0, tension=0.55, pressure=0|
        var env, strike, string, crack, sig, delay;
        env = EnvGen.kr(Env.adsr(0.002, 0.55, 0.28, 0.45), gate, doneAction: 2);
        strike = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.025));
        delay = (freq * (1 + (pressure * 0.006))).reciprocal.clip(0.00005, 0.1);
        string = Pluck.ar(strike, 1, 0.1, delay, 2.5,
            (0.65 - (tension * 0.48)).clip(0.05, 0.95));
        crack = HPF.ar(strike, (1500 + (tension * 5000)).clip(40, 18000));
        sig = ((string * 7) + (crack * vel * 0.6)).tanh * 0.5;
        sig = HPF.ar(LPF.ar(sig, lpf.clip(40, 18000)), hpf.clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel.clip(0.01, 1).linexp(0.01, 1, 0.25, 1) * vol, pan));
    }).add;

    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7,
        vol=0.38, lpf=3500, hpf=60, pan=0, heat=0.25, pressure=0|
        var env, shimmer, mod, sig;
        env = EnvGen.kr(Env.adsr(0.12, 0.8, 0.7, 1.8), gate, doneAction: 2);
        shimmer = (heat + (pressure * 0.7) + (vel * 0.15)).clip(0, 1);
        mod = SinOsc.ar(freq * 2.003) * freq * shimmer * 1.4;
        sig = Mix(SinOsc.ar(freq * [0.997, 1, 1.004]
            * SinOsc.kr([3.1, 4.3, 5.7]).range(1 - (shimmer * 0.009), 1 + (shimmer * 0.009))
            + mod)) / 3.sqrt;
        sig = (sig * 0.8).tanh * 0.5;
        sig = HPF.ar(RLPF.ar(sig, lpf.clip(40, 18000), 0.65.clip(0.05, 1)), hpf.clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel.clip(0.01, 1).linexp(0.01, 1, 0.25, 1) * vol,
            (pan + (SinOsc.kr(0.7) * shimmer * 0.2)).clip(-1, 1)));
    }).add;

    SynthDef(\caatingaThunder, { |out=0, vel=1, vol=0.45|
        var env, snap, rumble, sig;
        env = EnvGen.kr(Env.perc(0.001, 2.8, 1, -5), doneAction: 2);
        snap = WhiteNoise.ar * EnvGen.kr(Env.perc(0.001, 0.085));
        rumble = LPF.ar(BrownNoise.ar, XLine.kr(1400, 70, 2.4).clip(40, 18000));
        sig = ((rumble * 4) + (snap * 1.5)
            + (SinOsc.ar(XLine.kr(95, 38, 0.8)) * 0.6)).tanh * 0.5;
        Out.ar(out, Pan2.ar(sig * env * vel.clip(0.01, 1).linexp(0.01, 1, 0.25, 1) * vol, 0));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, wet, sig;
        dry = In.ar(inBus, 2);
        wet = CombC.ar(dry, 0.5, [0.173, 0.229], fxDecay.clip(0.2, 8)) * 0.3;
        wet = FreeVerb2.ar(dry[0] + wet[0], dry[1] + wet[1], 1, 0.72, 0.6);
        sig = (dry * (1 - fxMix.clip(0, 1))) + (wet * fxMix.clip(0, 1));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;
    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { |i| Array.newClear(128) });
    ~strikeThunder = { |velocity=1|
        Synth.head(~synthGroup, \caatingaThunder, [
            \out, ~masterBus.index, \vel, velocity, \vol, ~buses[\thunder].asMap
        ]);
    };
    ~releaseNote = { |num|
        2.do { |i|
            if(~notes[i][num].notNil) {
                ~notes[i][num].set(\gate, 0);
                ~notes[i][num] = nil;
            };
        };
    };
    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        if(vel == 0) { ~releaseNote.(num) } {
            if(num == 36) { ~strikeThunder.(vel / 127) } {
                2.do { |i|
                    var suffix, lo, hi, args;
                    suffix = (i + 1).asString;
                    lo = ~ccVals[("min" ++ suffix).asSymbol];
                    hi = ~ccVals[("max" ++ suffix).asSymbol];
                    if(num >= lo and: { num <= hi }) {
                        if(~notes[i][num].notNil) { ~notes[i][num].set(\gate, 0) };
                        args = [\out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                            \pressure, ~buses[\pressure].asMap];
                        [\vol, \lpf, \hpf, \pan].do { |key|
                            args = args ++ [key, ~buses[(key.asString ++ suffix).asSymbol].asMap];
                        };
                        args = args ++ [\heat, ~buses[\heat].asMap, \tension, ~buses[\tension].asMap];
                        ~notes[i][num] = Synth.head(~synthGroup, [\zone1Voice, \zone2Voice][i], args);
                    };
                };
            };
        };
    }, srcID: ~myUid);
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src| ~releaseNote.(num) }, srcID: ~myUid);
    ~widgets = IdentityDictionary.new;
    ~setControl = { |key, value|
        ~ccVals[key] = value;
        ~buses[key].set(value);
        defer {
            var widget;
            widget = ~widgets[key];
            if(widget.notNil and: { ~mainWin.isClosed.not }) {
                widget[0].value = widget[1].unmap(value);
                widget[2].string = value.round(0.01).asString;
            };
        };
    };
    MIDIdef.cc(\designCC, { |val, ccNum|
        specs.do { |item, i|
            if(~cc[item[0]] == ccNum) {
                ~setControl.(item[0], ControlSpec(item[2], item[3], item[4]).map(val / 127));
            };
        };
    }, srcID: ~myUid);
    MIDIdef.touch(\designPressure, { |val, chan, src|
        ~setControl.(\pressure, val / 127);
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var pages, bg, ink;
        bg = Color.fromHexString("#1A1A24");
        ink = Color.fromHexString("#E8C48B");
        ~mainWin = Window("Caatinga / corda, miragem, trovoada", Rect(100, 100, 620, 440)).front;
        ~mainWin.view.background = bg;
        pages = Array.fill(3, { |i|
            CompositeView(~mainWin, Rect(12, 64, 596, 320)).background_(bg).visible_(i == 0)
        });
        ["Corda seca", "Miragem", "Trovoada / FX"].do { |title, i|
            Button(~mainWin, Rect(12 + (i * 200), 12, 192, 40))
            .states_([[title, ink, Color.fromHexString("#34313C")]])
            .action_({ |button| pages.do { |page, j| page.visible = (i == j) } });
        };
        specs.do { |item, i|
            var pageIdx, row, spec, label, slider, readout;
            pageIdx = if(i < 7) { 0 } { if(i < 14) { 1 } { 2 } };
            row = if(i < 7) { i } { if(i < 14) { i - 7 } { i - 14 } };
            spec = ControlSpec(item[2], item[3], item[4],
                if(item[0].asString.beginsWith("min") or: { item[0].asString.beginsWith("max") }) { 1 } { 0 });
            label = StaticText(pages[pageIdx], Rect(4, row * 43, 230, 20))
                .string_(item[1]).stringColor_(ink);
            readout = StaticText(pages[pageIdx], Rect(510, row * 43, 76, 24))
                .string_(~ccVals[item[0]].round(0.01).asString).stringColor_(ink);
            slider = Slider(pages[pageIdx], Rect(236, row * 43, 266, 32))
                .value_(spec.unmap(~ccVals[item[0]]))
                .action_({ |view| ~setControl.(item[0], spec.map(view.value)) });
            ~widgets[item[0]] = [slider, spec, readout];
        };
        Button(pages[2], Rect(4, 190, 580, 72))
            .states_([["DISPARAR TROVOADA / MIDI nota 36", Color.white, Color.fromHexString("#85533A")]])
            .action_({ |button| ~strikeThunder.(1) });
        StaticText(~mainWin, Rect(16, 393, 590, 32))
            .string_("Zonas sobrepostas | CC 1: calor | Aftertouch: miragem e tensao | Nota 36: trovao")
            .stringColor_(ink);
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Alvas formas: sinos sem arestas, respiracao mineral sob a nevoa.
// As camadas existentes permanecem intactas.
Ndef(\alvaLunarChimes).fadeTime = 7;
Ndef(\alvaLunarChimes, { |freq=587.32, amp=0.18, rel=12, pan=0, t_trig=1|
    var env, drift, ratios, bells, mist, sig;
    env = EnvGen.kr(Env.perc(0.35, rel.max(2), 1, -3), t_trig, doneAction: 0);
    drift = LFNoise1.kr([0.031, 0.047, 0.023, 0.039]).range(0.997, 1.003);
    ratios = [1, 2.003, 2.761, 4.013];
    bells = Mix(SinOsc.ar(freq.lag(5) * ratios * drift, 0, [0.6, 0.3, 0.18, 0.09])) / 4.sqrt;
    mist = BPF.ar(PinkNoise.ar, freq.lag(7) * 2.5, 0.22) * (1 / 0.22.sqrt);
    sig = (bells * (0.22 + (env * 0.78))) + (mist * 0.12);
    sig = LPF.ar(sig, SinOsc.kr(0.019).range(2800, 6500));
    sig = Pan2.ar(sig, (pan.lag(6) + (SinOsc.kr(0.037) * 0.18)).clip(-1, 1));
    sig = sig * amp * LFNoise1.kr(0.06).range(0.65, 1);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\alvaLunarChimesSeq,
    \dur, Pseq([7, 11, 5, 13, 9], inf),
    \freq, Pseq([587.32, 440.6, 659.1, 733.7, 493.88, 588.4], inf),
    \rel, Pwhite(12.0, 22.0, inf),
    \pan, Pwhite(-0.55, 0.55, inf),
    \amp, 0.18,
    \t_trig, 1
);
Ndef(\alvaLunarChimes)[1] = \set -> Pbindef(\alvaLunarChimesSeq);
Ndef(\alvaLunarChimes)[10] = \filter -> { |in|
    var sig;
    sig = FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.65, 0.88, 0.55);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
};
Ndef(\alvaLunarChimes).set(\wet10, 0.45);

Ndef(\subterraneanLily).fadeTime = 10;
Ndef(\subterraneanLily, { |freq=36.71, amp=0.16, rel=30, t_trig=1|
    var env, drift, body, breath, sig;
    env = EnvGen.kr(Env.perc(4, rel.max(8), 1, -2), t_trig, doneAction: 0);
    drift = LFNoise1.kr([0.017, 0.029, 0.013]).range(0.994, 1.006);
    body = Mix(SinOsc.ar(freq.lag(12) * [1, 1.008, 2.001] * drift, 0, [0.65, 0.45, 0.18])) / 3.sqrt;
    breath = BPF.ar(BrownNoise.ar, freq.lag(12) * 5, 0.3) * (1 / 0.3.sqrt);
    sig = body + (breath * 0.2);
    sig = HPF.ar(LPF.ar(sig, 420), 25);
    sig = Pan2.ar(sig, SinOsc.kr(0.021).range(-0.28, 0.28));
    sig = sig * (0.45 + (env * 0.55)) * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\subterraneanLilySeq,
    \dur, Pseq([19, 23, 17, 29], inf),
    \freq, Pseq([36.71, 36.83, 43.65, 32.7, 36.71], inf),
    \rel, Pwhite(28.0, 42.0, inf),
    \amp, 0.16,
    \t_trig, 1
);
Ndef(\subterraneanLily)[1] = \set -> Pbindef(\subterraneanLilySeq);
Ndef(\subterraneanLily)[10] = \filter -> { |in|
    var sig;
    sig = FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.35, 0.8, 0.75);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
};
Ndef(\subterraneanLily).set(\wet10, 0.25);
)

// --- LIVE CODING TWEAKS ---
// Pbindef(\alvaLunarChimesSeq, \dur, Pseq([3, 5, 8], inf)); // Constelacoes mais proximas
// Pbindef(\alvaLunarChimesSeq, \dur, Pseq([7, 11, 5, 13, 9], inf)); // Reverter
// Pbindef(\alvaLunarChimesSeq, \freq, Pseq([880, 881.7, 1174.64, 987.76], inf)); // Cristais agudos
// Pbindef(\alvaLunarChimesSeq, \freq, Pseq([587.32, 440.6, 659.1, 733.7, 493.88, 588.4], inf)); // Reverter
// Pbindef(\alvaLunarChimesSeq, \rel, Pwhite(24.0, 36.0, inf)); // Incenso prolongado
// Pbindef(\alvaLunarChimesSeq, \rel, Pwhite(12.0, 22.0, inf)); // Reverter
// Pbindef(\alvaLunarChimesSeq, \pan, Pseq([-0.8, 0.8, 0], inf)); // Arcos largos
// Pbindef(\alvaLunarChimesSeq, \pan, Pwhite(-0.55, 0.55, inf)); // Reverter
// Pbindef(\alvaLunarChimesSeq, \amp, 0.12); // Vozes veladas
// Pbindef(\alvaLunarChimesSeq, \amp, 0.18); // Reverter
// Pbindef(\alvaLunarChimesSeq, \t_trig, Pseq([1, 0, 1], inf)); // Respiracao rarefeita, fluxo preservado
// Pbindef(\alvaLunarChimesSeq, \t_trig, 1); // Reverter
// Ndef(\alvaLunarChimes).xset(\wet10, 0.75); // Nevoa extensa
// Ndef(\alvaLunarChimes).xset(\wet10, 0.45); // Reverter
// Pbindef(\subterraneanLilySeq, \dur, Pseq([31, 37, 23], inf)); // Lentidao geologica
// Pbindef(\subterraneanLilySeq, \dur, Pseq([19, 23, 17, 29], inf)); // Reverter
// Pbindef(\subterraneanLilySeq, \freq, Pseq([32.7, 32.83, 36.71], inf)); // Raizes mais fundas
// Pbindef(\subterraneanLilySeq, \freq, Pseq([36.71, 36.83, 43.65, 32.7, 36.71], inf)); // Reverter
// Pbindef(\subterraneanLilySeq, \rel, Pwhite(40.0, 55.0, inf)); // Ondas subterraneas
// Pbindef(\subterraneanLilySeq, \rel, Pwhite(28.0, 42.0, inf)); // Reverter
// Pbindef(\subterraneanLilySeq, \amp, 0.20); // Pedra emergente
// Pbindef(\subterraneanLilySeq, \amp, 0.16); // Reverter
// Pbindef(\subterraneanLilySeq, \t_trig, Pseq([1, 0], inf)); // Pulso oculto
// Pbindef(\subterraneanLilySeq, \t_trig, 1); // Reverter
// Ndef(\subterraneanLily).xset(\wet10, 0.5); // Cripta vaporosa
// Ndef(\subterraneanLily).xset(\wet10, 0.25); // Reverter
// Pbindef(\alvaLunarChimesSeq, \amp, 0.12, \rel, 30); Ndef(\alvaLunarChimes).xset(\wet10, 0.7); Pbindef(\subterraneanLilySeq, \amp, 0.20, \rel, 45); // Lua sobre a cripta
// Pbindef(\alvaLunarChimesSeq, \amp, 0.18, \rel, Pwhite(12.0, 22.0, inf)); Pbindef(\subterraneanLilySeq, \amp, 0.16, \rel, Pwhite(28.0, 42.0, inf)); Ndef(\alvaLunarChimes).xset(\wet10, 0.45); Ndef(\subterraneanLily).xset(\wet10, 0.25); // Reverter cena
// Ndef(\alvaLunarChimes).xset(\wet10, 0); Ndef(\subterraneanLily).xset(\wet10, 0); // Dry reset

