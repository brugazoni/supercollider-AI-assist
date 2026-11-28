// PERFORMANCE BENCHMARK: OpenAI GPT-6.1 Sol (openrouter:openai/gpt-6.1-sol)
// Date: 2026-11-23T12:53:49.122115+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
Ndef(\cristalInvisivel, { |freq=196, amp=0.14, pan=0, cutoff=6200, rq=0.12, atk=0.004, rel=0.7, t_trig=1, ice=1, grainRate=12|
	var env, sparks, scrape, crystal, breath, drift, sig;
	env = EnvGen.kr(Env.perc(atk, rel, curve: -4), t_trig, doneAction: 0);
	drift = LFNoise1.kr(1.7).range(0.985, 1.015);
	sparks = Dust.ar(grainRate.clip(1, 160));
	sparks = Decay2.ar(sparks, 0.0004, 0.012) * WhiteNoise.ar(0.6);
	scrape = BPF.ar(
		WhiteNoise.ar(0.3),
		(cutoff * LFNoise2.kr(9).range(0.45, 1.4)).clip(20, 18000),
		rq.clip(0.05, 1)
	) * LFNoise2.kr(17).range(0.1, 1);
	crystal = Mix.fill(4, { |i|
		Ringz.ar(
			sparks + (scrape * 0.12),
			(freq * [4.01, 6.79, 9.13, 13.47][i] * drift).clip(20, 18000),
			0.12 + (i * 0.07)
		) * 0.16
	});
	breath = Mix.fill(4, { |i|
		BPF.ar(
			PinkNoise.ar(0.5),
			(freq * (i + 1) * drift).clip(20, 18000),
			0.06
		) * 1.5
	});
	breath = breath + (SinOsc.ar(freq * [1, 2, 3.002]).sum * 0.035);
	sig = ((scrape + crystal + (sparks * 0.25)) * ice)
		+ (breath * (1 - (ice * 0.85)));
	sig = LPF.ar(LeakDC.ar(sig), cutoff.clip(20, 18000));
	Pan2.ar((sig * 1.6).tanh * env * amp, (pan + SinOsc.kr(0.19, 0, 0.18)).clip(-1, 1));
}).fadeTime_(4).play;

Pbindef(\cristalInvisivelSeq,
	\dur, Pseq([
		0.9, 0.73, 0.81, 0.58, 0.61, 0.45, 0.39, 0.43,
		0.31, 0.26, 0.29, 0.21, 0.18, 0.15, 0.12, 0.1,
		7
	], inf),
	\freq, Pseq([
		196, 197, 185, 220, 196, 233, 207, 196,
		247, 220, 208, 196, 233, 220, 197, 196,
		146.832
	], inf),
	\ice, Pseq([Pseries(1, -0.025, 16), 0.02], inf),
	\grainRate, Pseq([Pseries(7, 6, 16), 3], inf),
	\cutoff, Pseq([Pwhite(4200, 9500, 16), 2900], inf),
	\atk, Pseq([Pn(0.003, 16), 0.8], inf),
	\rel, Pseq([Pseries(0.7, -0.025, 16), 6.2], inf),
	\amp, Pseq([Pwhite(0.11, 0.17, 16), 0.23], inf),
	\pan, Pwhite(-0.55, 0.55, inf),
	\t_trig, 1
);
Ndef(\cristalInvisivel)[1] = \set -> Pbindef(\cristalInvisivelSeq);

Ndef(\cristalInvisivel)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.65, 0.91, 0.24)
};
Ndef(\cristalInvisivel).set(\wet10, 0.36);
);


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
if(~synthBus.isNil or: { ~synthBus.index.isNil }) {
	~synthBus = Bus.audio(s, 2);
};

// Bicas: gotas ressonantes e madeira ensaboada.
SynthDef(\corticoGotaMadeira, { |out=0, freq=440, amp=0.15, pan=0, atk=0.002, rel=0.3, wood=0|
	var env, drop, slap, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	drop = SinOsc.ar(freq * XLine.kr(1.8, 1, 0.055))
		+ (BPF.ar(WhiteNoise.ar, (freq * 3).clip(40, 18000), 0.18) * 0.3);
	slap = BPF.ar(WhiteNoise.ar, freq.clip(40, 18000), 0.32) * 3
		+ (SinOsc.ar(freq * 0.51) * 0.45);
	sig = ((drop * (1 - wood)) + (slap * wood)) * amp;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

// Granito: aço agudo, com a possibilidade de uma carga subterrânea.
SynthDef(\corticoGranito, { |out=0, freq=720, amp=0.15, pan=0, atk=0.001, rel=1, blast=0|
	var env, steel, rubble, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	steel = SinOsc.ar(freq) * 0.45
		+ (SinOsc.ar(freq * 2.73) * 0.23)
		+ (SinOsc.ar(freq * 5.19) * 0.12);
	rubble = LPF.ar(
		BrownNoise.ar * 2 + SinOsc.ar(XLine.kr(95, 34, 0.5)),
		(700 * XLine.kr(1, 0.15, 1)).clip(40, 18000)
	);
	sig = ((steel * (1 - blast)) + (rubble * blast)).tanh * amp;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

// Bronze portuário: parciais inarmônicos, lentos e escuros.
SynthDef(\corticoBronze, { |out=0, freq=146.83, amp=0.15, pan=0, atk=0.006, rel=5|
	var env, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	sig = Mix.fill(5, { |i|
		var ratio;
		ratio = [1, 2.01, 2.76, 4.07, 5.43][i];
		SinOsc.ar(freq * ratio, 0, 1 / (i + 1))
		* EnvGen.kr(Env.perc(0.002, rel / (1 + (i * 0.32))))
	});
	sig = LPF.ar(sig, 4200) * amp * 0.6;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

Ndef(\corticoAguaCais, { |night=0, amp=0.055|
	var water, sea, tide, sig;
	water = BPF.ar(
		PinkNoise.ar(0.7),
		LFNoise1.kr([0.31, 0.27]).exprange(600, 3800).clip(40, 18000),
		0.2
	);
	water = water * LFNoise1.kr([3, 3.7]).range(0.2, 1);
	tide = SinOsc.kr(0.13).range(0.25, 1);
	sea = LPF.ar(PinkNoise.ar([0.7, 0.7]), 850) * tide;
	sea = sea + (SinOsc.ar([48.9, 49.1]) * 0.12);
	sig = (water * (1 - night)) + (sea * night);
	sig * amp;
});

Ndef(\corticoVozesDistantes, { |amp=0.018, dusk=0|
	var source, voices;
	source = Pulse.ar([103, 137], LFNoise1.kr(1.2).range(0.3, 0.6));
	voices = BPF.ar(source, LFNoise1.kr([0.7, 0.9]).range(470, 1250).clip(40, 18000), 0.16);
	voices = voices * LFNoise1.kr([2.3, 1.7]).range(0, 1);
	voices * amp * (1 - dusk);
});

// Submix local apenas; não processa nem interrompe o cristal já ativo.
Ndef(\safetyLimiter, { |wet=0.24|
	var sig, room;
	sig = In.ar(~synthBus, 2)
		+ Ndef.ar(\corticoAguaCais, 2)
		+ Ndef.ar(\corticoVozesDistantes, 2);
	room = FreeVerb2.ar(sig[0], sig[1], wet, 0.86, 0.48);
	Limiter.ar(LeakDC.ar(room), 0.85);
}).play;

Tdef(\masterScore, {
	s.sync;
	Ndef(\corticoAguaCais).fadeTime = 3;
	Ndef(\corticoVozesDistantes).fadeTime = 3;
	Ndef(\safetyLimiter).fadeTime = 3;

	// 0–8 s: o pátio acorda; água em três, madeira em cinco.
	Pbindef(\corticoBicasSeq,
		\instrument, \corticoGotaMadeira,
		\out, ~synthBus,
		\dur, Pseq([0.25, 0.25, 0.5], inf),
		\freq, Pseq([784, 1174.66, 880, 587.33, 987.77], inf),
		\wood, 0.08,
		\amp, Pwhite(0.025, 0.055, inf),
		\rel, Pwhite(0.12, 0.32, inf),
		\pan, Pwhite(-0.7, 0.7, inf)
	).play(TempoClock.new(1), quant: 0);

	Pbindef(\corticoPatioSeq,
		\instrument, \corticoGotaMadeira,
		\out, ~synthBus,
		\dur, Pseq([0.4, 0.4, 0.4, 0.4, 0.8], inf),
		\freq, Pseq([185, 240, 160, 280, 196], inf),
		\wood, 1,
		\rel, 0.12,
		\amp, Pseq([0.08, 0.04, 0.06, 0.045, 0.09], inf),
		\pan, Pseq([-0.4, 0.3, -0.2, 0.45, 0], inf)
	).play(TempoClock.new(1), quant: 0);

	8.wait;

	// 8–16 s: marrões contra granito; dinamite sob a polirritmia.
	Pbindef(\corticoPatioSeq,
		\instrument, \corticoGranito,
		\dur, Pseq([0.3, 0.3, 0.6, 0.3, 0.6], inf),
		\freq, Pseq([740, 1110, 830, 1480, 622], inf),
		\rel, 0.65,
		\amp, Pseq([0.075, 0.045, 0.08, 0.05, 0.065], inf)
	);
	Pbindef(\corticoBicasSeq, \dur, Pseq([0.2, 0.2, 0.35], inf));
	Ndef(\corticoVozesDistantes).xset(\amp, 0.035);
	Synth(\corticoGranito, [\out, ~synthBus, \blast, 1, \amp, 0.23, \rel, 2.5, \pan, -0.3]);
	3.wait;
	Synth(\corticoGranito, [\out, ~synthBus, \blast, 1, \amp, 0.27, \rel, 3, \pan, 0.2]);
	5.wait;

	// 16–24 s: corte dramático; o bronze toma o lugar do aço.
	Pbindef(\corticoBicasSeq).stop;
	Pbindef(\corticoPatioSeq).stop;
	Ndef(\corticoAguaCais).xset(\night, 1, \amp, 0.085);
	Ndef(\corticoVozesDistantes).xset(\dusk, 1);
	Ndef(\safetyLimiter).xset(\wet, 0.48);
	Synth(\corticoBronze, [\out, ~synthBus, \freq, 146.83, \amp, 0.18, \rel, 6, \pan, -0.25]);
	3.wait;
	Synth(\corticoBronze, [\out, ~synthBus, \freq, 110, \amp, 0.13, \rel, 5, \pan, 0.3]);
	5.wait;

	// 24–32 s: lanternas na garoa; resta apenas a respiração do cais.
	Ndef(\corticoAguaCais).clear(6);
	Ndef(\corticoVozesDistantes).clear(4);
	Ndef(\safetyLimiter).clear(8);
	8.wait;
	Pbindef(\corticoBicasSeq).clear;
	Pbindef(\corticoPatioSeq).clear;
	Tdef(\masterScore).stop;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
var specs;
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92, heat: 1, tension: 71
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

specs = (
    vol1: ControlSpec(0, 1), vol2: ControlSpec(0, 1),
    lpf1: ControlSpec(80, 18000, \exp), lpf2: ControlSpec(80, 18000, \exp),
    hpf1: ControlSpec(40, 4000, \exp), hpf2: ControlSpec(40, 4000, \exp),
    pan1: ControlSpec(-1, 1), pan2: ControlSpec(-1, 1),
    min1: ControlSpec(0, 127, \lin, 1), max1: ControlSpec(0, 127, \lin, 1),
    min2: ControlSpec(0, 127, \lin, 1), max2: ControlSpec(0, 127, \lin, 1),
    fxMix: ControlSpec(0, 1), fxDecay: ControlSpec(0.2, 8, \exp),
    heat: ControlSpec(0, 1), pressure: ControlSpec(0, 1),
    tension: ControlSpec(0, 1), storm: ControlSpec(0, 1)
);

s.waitForBoot({
    ~ccVals = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5,
        heat: 0.25, pressure: 0, tension: 0.6, storm: 0.65
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~caatingaWidgets = IdentityDictionary.new;

    ~caatingaSet = { |key, value|
        var v;
        v = specs[key].constrain(value);
        ~ccVals[key] = v;
        ~buses[key].set(v);
        {
            var pair;
            pair = ~caatingaWidgets[key];
            if(pair.notNil and: { ~mainWin.isClosed.not }) {
                pair[0].value_(specs[key].unmap(v));
                pair[1].string_(v.round(0.01).asString);
            };
        }.defer;
    };

    SynthDef(\zone1Voice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60,
        pan=0, heat=0.25, pressure=0, tension=0.6|
        var env, strike, string, rasp, sig, shimmer;
        env = EnvGen.kr(Env.adsr(0.002, 0.35, 0.36, 0.35), gate, doneAction: 2);
        strike = WhiteNoise.ar * EnvGen.kr(Env.perc(0.001, 0.028));
        string = Pluck.ar(
            strike, Impulse.kr(0), 0.1,
            (freq * SinOsc.kr(5.3).range(1, 1 + (pressure * 0.006))).reciprocal.clip(0.00005, 0.1),
            1.2 + (tension * 5), 0.12 + (tension * 0.55)
        );
        rasp = BPF.ar(
            HPZ1.ar(string).tanh,
            (freq * (5 + (tension * 8))).clip(40, 18000),
            0.22.clip(0.05, 1)
        ) * (2 + (vel * 5));
        shimmer = SinOsc.ar(freq * 2.003 + (SinOsc.ar(freq * 3) * heat * freq * 0.12));
        sig = (string * 3) + rasp + (shimmer * pressure * 0.09);
        sig = LPF.ar(HPF.ar(sig, hpf.clip(40, 18000)), lpf.clip(40, 18000));
        Out.ar(out, Pan2.ar(sig.tanh * env * vel * Lag.kr(vol, 0.04) * 0.65, pan));
    }).add;

    SynthDef(\zone2Voice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.3, lpf=4500, hpf=120,
        pan=0, heat=0.25, pressure=0|
        var env, depth, drift, tone, dust, sig;
        env = EnvGen.kr(Env.adsr(0.07, 0.6, 0.65, 1.4), gate, doneAction: 2);
        depth = Lag.kr((heat + (pressure * 0.7)).clip(0, 1.7), 0.08);
        drift = LFNoise2.kr(7 + (depth * 14)) * depth * 0.009;
        tone = SinOsc.ar(
            freq * (1 + drift) +
            (SinOsc.ar(freq * 2.013) * freq * (0.08 + (depth * vel * 1.7)))
        );
        tone = tone + (SinOsc.ar(freq * 4.007, 0, 0.17) * SinOsc.kr(3 + (depth * 9)).range(0.2, 1));
        dust = BPF.ar(PinkNoise.ar(0.09), (freq * 6).clip(40, 18000), 0.15.clip(0.05, 1));
        sig = LPF.ar(HPF.ar(tone + (dust * depth), hpf.clip(40, 18000)), lpf.clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel * Lag.kr(vol, 0.04) * 0.22,
            (pan + (SinOsc.kr(0.7) * depth * 0.12)).clip(-1, 1)));
    }).add;

    SynthDef(\caatingaThunder, { |out=0, amp=0.65, vel=1, pan=0|
        var env, crack, body, gravel, sig;
        env = EnvGen.kr(Env.perc(0.001, 3.8, 1, -6), doneAction: 2);
        crack = HPF.ar(WhiteNoise.ar, 1700) * EnvGen.kr(Env.perc(0.0005, 0.075));
        body = LPF.ar(BrownNoise.ar, XLine.kr(1900, 75, 2).clip(40, 18000));
        body = body + SinOsc.ar(XLine.kr(100, 33, 0.65), 0, 0.5);
        gravel = BPF.ar(WhiteNoise.ar, [170, 430, 970], 0.3.clip(0.05, 1)).sum;
        gravel = gravel * LFNoise2.kr(28).range(0.15, 1);
        sig = ((body + gravel) * env + (crack * 0.65)).tanh * amp * vel * 0.65;
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echoes, wet, sig;
        dry = In.ar(inBus, 2);
        echoes = CombC.ar(dry, 0.4, [0.173, 0.239], fxDecay.clip(0.2, 8)) * 0.3;
        wet = FreeVerb2.ar(dry[0] + echoes[0], dry[1] + echoes[1],
            1, fxDecay.linlin(0.2, 8, 0.3, 0.92).clip(0, 1), 0.6);
        sig = XFade2.ar(dry, wet, Lag.kr(fxMix, 0.08).clip(0, 1) * 2 - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { |i| Array.newClear(128) });
    ~caatingaThunder = { |velocity=1|
        Synth.tail(~synthGroup, \caatingaThunder, [
            \out, ~masterBus.index, \amp, ~buses[\storm].asMap,
            \vel, velocity.clip(0, 1), \pan, rrand(-0.35, 0.35)
        ]);
    };
    ~caatingaOff = { |num|
        2.do { |i|
            if(~notes[i][num].notNil) {
                ~notes[i][num].set(\gate, 0);
                ~notes[i][num] = nil;
            };
        };
    };
    ~caatingaOn = { |velocity, num|
        ~caatingaOff.(num);
        2.do { |i|
            var suffix, low, high;
            suffix = (i + 1).asString;
            low = ~ccVals[("min" ++ suffix).asSymbol];
            high = ~ccVals[("max" ++ suffix).asSymbol];
            if((num >= low) and: { num <= high }) {
                ~notes[i][num] = Synth.tail(~synthGroup,
                    [\zone1Voice, \zone2Voice][i], [
                        \out, ~masterBus.index, \freq, num.midicps, \vel, velocity,
                        \vol, ~buses[("vol" ++ suffix).asSymbol].asMap,
                        \lpf, ~buses[("lpf" ++ suffix).asSymbol].asMap,
                        \hpf, ~buses[("hpf" ++ suffix).asSymbol].asMap,
                        \pan, ~buses[("pan" ++ suffix).asSymbol].asMap,
                        \heat, ~buses[\heat].asMap,
                        \pressure, ~buses[\pressure].asMap,
                        \tension, ~buses[\tension].asMap
                    ]);
            };
        };
    };

    // Canal MIDI 10: trovoada; demais canais: zonas sobrepostas.
    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        if(vel > 0) {
            if(chan == 9) { ~caatingaThunder.(vel / 127) } {
                ~caatingaOn.(vel / 127, num);
            };
        } {
            if(chan != 9) { ~caatingaOff.(num) };
        };
    }, srcID: ~myUid);
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        if(chan != 9) { ~caatingaOff.(num) };
    }, srcID: ~myUid);
    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        ~cc.keysValuesDo { |key, number|
            if(ccNum == number) { ~caatingaSet.(key, specs[key].map(val / 127)) };
        };
        if(ccNum == 123) {
            128.do { |num| ~caatingaOff.(num) };
        };
    }, srcID: ~myUid);
    MIDIdef.touch(\caatingaPressure, { |val, chan, src|
        ~caatingaSet.(\pressure, val / 127);
    }, srcID: ~myUid);

    {
        var pages, makeSlider, titles;
        ~mainWin = Window("CAATINGA | corda, miragem, trovoada", Rect(100, 100, 760, 590)).front;
        ~mainWin.background_(Color.fromHexString("#1A1A24"));
        titles = ["CORDA / ZONA 1", "MIRAGEM / ZONA 2", "TROVOADA / ESPACO"];
        pages = Array.fill(3, { |i|
            CompositeView(~mainWin, Rect(10, 62, 740, 440))
                .background_(Color.fromHexString("#292633")).visible_(i == 0);
        });
        titles.do { |title, i|
            Button(~mainWin, Rect(10 + (i * 248), 12, 240, 40))
                .states_([[title, Color.white, Color.fromHexString("#614936")]])
                .action_({
                    pages.do { |page, j| page.visible_(j == i) };
                });
        };
        makeSlider = { |page, key, label, row|
            var slider, readout, y;
            y = 12 + (row * 51);
            StaticText(page, Rect(12, y, 160, 25)).string_(label).stringColor_(Color.white);
            slider = Slider(page, Rect(178, y, 455, 32))
                .value_(specs[key].unmap(~ccVals[key]));
            readout = StaticText(page, Rect(645, y, 80, 28))
                .string_(~ccVals[key].round(0.01).asString).stringColor_(Color.white);
            ~caatingaWidgets[key] = [slider, readout];
            slider.action_({ |view| ~caatingaSet.(key, specs[key].map(view.value)) });
        };
        [
            [\vol1, "Volume / CC7"], [\lpf1, "Aresta / CC74"],
            [\hpf1, "Corpo / CC75"], [\pan1, "Pan / CC10"],
            [\tension, "Tensao / CC71"], [\min1, "Nota minima"],
            [\max1, "Nota maxima"]
        ].do { |item, i| makeSlider.(pages[0], item[0], item[1], i) };
        [
            [\vol2, "Volume / CC20"], [\lpf2, "Brilho / CC21"],
            [\hpf2, "Leveza / CC22"], [\pan2, "Pan / CC23"],
            [\heat, "Mormaco / MOD"], [\pressure, "Pressao / AT"],
            [\min2, "Nota minima"], [\max2, "Nota maxima"]
        ].do { |item, i| makeSlider.(pages[1], item[0], item[1], i) };
        [
            [\fxMix, "Espaco / CC91"], [\fxDecay, "Cauda / CC92"],
            [\storm, "Forca da trovoada"]
        ].do { |item, i| makeSlider.(pages[2], item[0], item[1], i) };
        Button(pages[2], Rect(30, 200, 680, 120))
            .states_([["TROVAO SECO", Color.white, Color.fromHexString("#A34F27")]])
            .action_({ ~caatingaThunder.(1) });
        StaticText(pages[2], Rect(30, 340, 680, 60))
            .string_("Canal 10: qualquer nota dispara trovoada.\nVelocity: ataque e fulgor. MOD + aftertouch: miragem termica.")
            .stringColor_(Color.white);
        Button(~mainWin, Rect(10, 520, 230, 48))
            .states_([["ABAFAR CORDAS", Color.white, Color.fromHexString("#614936")]])
            .action_({ 128.do { |num| ~caatingaOff.(num) } });
        Button(~mainWin, Rect(255, 520, 230, 48))
            .states_([["OUVIR CORDA / C3", Color.white, Color.fromHexString("#614936")]])
            .mouseDownAction_({ ~caatingaOn.(0.8, 48) })
            .mouseUpAction_({ ~caatingaOff.(48) });
        Button(~mainWin, Rect(500, 520, 250, 48))
            .states_([["TROVOADA", Color.white, Color.fromHexString("#A34F27")]])
            .action_({ ~caatingaThunder.(1) });
    }.defer;
});
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 04 | MODE: GENERATE | STATUS: FIXED
(
// Névoa coral e pedra profunda: respiração contínua sob o cristal existente.
Ndef(\neblinaDeAras).fadeTime = 9;
Ndef(\neblinaDeAras, { |freq=49, amp=0.12, pan=0, veil=0.5, rel=12, t_trig=1|
	var env, drift, ground, choir, mist, breath, sig;
	env = EnvGen.kr(Env.perc(2.8, rel, 1, -2), t_trig, doneAction: 0);
	drift = LFNoise1.kr([0.021, 0.029]).range(0.996, 1.004);
	breath = SinOsc.kr(0.037).range(0.55, 1);
	ground = SinOsc.ar(freq.lag(7) * drift, 0, 0.48);
	ground = ground + SinOsc.ar(freq.lag(7) * drift * 2.003, 0, 0.14);
	choir = VarSaw.ar(freq.lag(6) * 4 * drift, 0, 0.48, 0.16);
	choir = BPF.ar(choir, (veil.lag(5) * 430) + [380, 730], 0.19) * 2;
	mist = BPF.ar(PinkNoise.ar([0.16, 0.16]),
		LFNoise1.kr([0.041, 0.033]).exprange(700, 2600), 0.32);
	mist = LPF.ar(mist, 2700) * (0.18 + (env * 0.6));
	sig = (ground * (0.48 + (env * 0.32))) + (choir * env) + mist;
	sig = if(sig.isKindOf(Collection)) {
		Balance2.ar(sig[0], sig[1], pan.lag(6), amp * breath)
	} {
		Pan2.ar(sig, pan.lag(6), amp * breath)
	};
	Limiter.ar(LeakDC.ar(sig), 0.7);
}).play;

Ndef(\neblinaDeAras)[10] = \filter -> { |in|
	var cloud;
	cloud = AllpassC.ar(in, 0.7, [0.431, 0.577], 5);
	FreeVerb2.ar(cloud[0], cloud[1], 0.55, 0.92, 0.63);
};
Ndef(\neblinaDeAras).set(\wet10, 0.42);

Pbindef(\neblinaDeArasSeq,
	\dur, Pseq([9, 13, 11, 15], inf),
	\freq, Pseq([49, 49.12, 48.91, 55, 55.08, 49.04], inf),
	\veil, Pwhite(0.15, 0.9, inf),
	\rel, Pwhite(13.0, 20.0, inf),
	\pan, Pwhite(-0.23, 0.23, inf),
	\amp, Pwhite(0.10, 0.13, inf),
	\t_trig, 1
);
Ndef(\neblinaDeAras)[1] = \set -> Pbindef(\neblinaDeArasSeq);

// Carrilhões de luar: batimentos próximos, caudas que nunca se fecham.
Ndef(\turibulosLunares).fadeTime = 7;
Ndef(\turibulosLunares, { |freq=784, amp=0.065, pan=0, rel=9, shimmer=0.4, t_trig=1|
	var env, drift, mod, tone, halo, sig;
	env = EnvGen.kr(Env.perc(0.018, rel, 1, -5), t_trig, doneAction: 0);
	drift = LFNoise1.kr(0.047).range(0.999, 1.001);
	mod = SinOsc.ar(freq * 2.713 * drift) * freq * shimmer * env;
	tone = SinOsc.ar((freq * drift) + mod, 0, 0.49);
	tone = tone + SinOsc.ar(freq * 1.0017 * drift, 0, 0.27);
	tone = tone + SinOsc.ar(freq * 2.006, 0, 0.10);
	tone = tone + SinOsc.ar(freq * 4.013, 0, 0.035);
	halo = BPF.ar(PinkNoise.ar(0.08), freq * 1.5, 0.07) * 0.25;
	sig = LPF.ar(tone + halo, 6800) * env * amp;
	sig = Pan2.ar(sig, (pan + SinOsc.kr(0.051, 0, 0.13)).clip(-0.95, 0.95));
	Limiter.ar(LeakDC.ar(sig), 0.7);
}).play;

Ndef(\turibulosLunares)[10] = \filter -> { |in|
	var echoes;
	echoes = CombC.ar(in, 1.4, [0.733, 1.091], 7);
	echoes = LPF.ar(echoes, 3600);
	FreeVerb2.ar(
		in[0] + (echoes[0] * 0.3),
		in[1] + (echoes[1] * 0.3),
		0.65, 0.93, 0.46
	);
};
Ndef(\turibulosLunares).set(\wet10, 0.48);

Pbindef(\turibulosLunaresSeq,
	\dur, Pseq([2.75, 4.5, 1.25, 5.5, 3.25, 6.75, 0.75, 4], inf),
	\freq, Pseq([784, 1175.3, 987.77, 785.2, 659.25, 1318.5, 988.8, 880.0, 783.1, 587.33], inf),
	\rel, Pwhite(7.0, 13.0, inf),
	\shimmer, Pexprand(0.08, 0.48, inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\amp, Pwhite(0.035, 0.065, inf),
	\t_trig, 1
);
Ndef(\turibulosLunares)[1] = \set -> Pbindef(\turibulosLunaresSeq);
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

