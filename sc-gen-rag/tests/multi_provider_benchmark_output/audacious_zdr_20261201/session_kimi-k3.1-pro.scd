// PERFORMANCE BENCHMARK: Kimi K3.1 Pro (openrouter:moonshotai/kimi-k3.1-pro)
// Date: 2026-12-01T16:16:45.379499+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// Laminas de gelo raspando um cristal instavel
Ndef(\laminasGelo).fadeTime = 2;
Ndef(\laminasGelo, { |freq=3200, cutoff=7200, rq=0.12, amp=0.18, pan=0, atk=0.003, rel=0.65, t_trig=1|
	var env, scrape, crystal, exciter, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	scrape = BPF.ar(
		WhiteNoise.ar(0.7) + PinkNoise.ar(0.3),
		(cutoff * LFNoise1.kr(3.7).range(0.55, 1.45)).clip(80, 18000),
		rq.clip(0.05, 1.0)
	) * (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6);
	exciter = Decay2.ar(K2A.ar(t_trig), 0.0006, 0.025) * WhiteNoise.ar;
	crystal = DynKlank.ar(
		Ref([[1, 1.41, 2.09, 2.73], [1, 0.5, 0.25, 0.12], [0.4, 0.3, 0.2, 0.12]]),
		exciter,
		freq.clip(300, 12000)
	);
	sig = ((scrape * 0.32) + (crystal * 1.8)).tanh;
	Limiter.ar(LeakDC.ar(Pan2.ar(sig * env * amp, pan)), 0.78, 0.01);
}).play;

Pbindef(\laminasGeloSeq,
	\dur, Pseq([0.17, 0.31, 0.11, 0.43, 0.13, 0.07, 0.23], inf),
	\freq, Pexprand(1800, 6800, inf),
	\cutoff, Pexprand(3200, 10500, inf),
	\rq, Pwhite(0.07, 0.2, inf),
	\rel, Pwhite(0.25, 0.9, inf),
	\amp, Pexprand(0.14, 0.2, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\laminasGelo).quant = 0;
Ndef(\laminasGelo)[1] = \set -> Pbindef(\laminasGeloSeq);

// Estalidos granulares: cascos acelerando sobre um espelho congelado
Ndef(\cascosEspelho).fadeTime = 2;
Ndef(\cascosEspelho, { |freq=740, amp=0.2, pan=0, atk=0.001, rel=0.16, t_trig=1|
	var env, exciter, modes, body, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	exciter = Decay2.ar(K2A.ar(t_trig), 0.0004, 0.014) * WhiteNoise.ar;
	modes = DynKlank.ar(
		Ref([[1, 1.73, 2.37, 3.91], [1, 0.62, 0.31, 0.15], [0.11, 0.08, 0.055, 0.035]]),
		exciter,
		freq.clip(120, 6000)
	);
	body = SinOsc.ar((freq * 0.22).clip(35, 500)) * 0.45;
	sig = ((modes * 2.4) + body).tanh;
	Limiter.ar(LeakDC.ar(Pan2.ar(sig * env * amp, pan)), 0.78, 0.01);
}).play;

Pbindef(\cascosEspelhoSeq,
	\dur, Pseq([0.42, 0.34, 0.29, 0.23, 0.18, 0.14, 0.11, 0.085, 0.065, 0.05, 0.04, 0.035], inf),
	\freq, Pseq([620, 910, 570, 1240, 760, 1480], inf) * Pwhite(0.94, 1.06, inf),
	\rel, Pwhite(0.07, 0.2, inf),
	\amp, Pseq([0.16, 0.18, 0.17, 0.2, 0.19], inf),
	\pan, Pseq([-0.65, 0.55, -0.3, 0.7, -0.75, 0.25], inf),
	\t_trig, 1
);
Ndef(\cascosEspelho).quant = 0;
Ndef(\cascosEspelho)[1] = \set -> Pbindef(\cascosEspelhoSeq);

// O galope dissolve-se num sopro glacial harmonico
Ndef(\soproGlacial).fadeTime = 4;
Ndef(\soproGlacial, { |freq=110, cutoff=1800, rq=0.3, amp=0.17, pan=0, atk=2.2, rel=7.0, t_trig=1|
	var env, harmonics, breath, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	harmonics = Array.fill(5, { |i|
		SinOsc.ar(
			freq * (i + 1) * LFNoise1.kr(0.08 + (i * 0.013)).range(0.997, 1.003),
			0,
			1 / (i + 1)
		)
	});
	breath = BPF.ar(
		PinkNoise.ar(0.65) + WhiteNoise.ar(0.12),
		(freq * 5 * LFNoise1.kr(0.17).range(0.7, 1.5)).clip(80, 12000),
		rq.clip(0.05, 1.0)
	) * (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6);
	sig = (Mix(harmonics) / 5.sqrt) + (breath * 0.16);
	sig = RLPF.ar(sig, cutoff.clip(40, 18000), 0.35);
	Limiter.ar(LeakDC.ar(Pan2.ar(sig * env * amp, pan)), 0.78, 0.01);
}).play;

Ndef(\soproGlacial)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.72, 0.9, 0.28);
};
Ndef(\soproGlacial).set(\wet10, 0.42);

Pbindef(\soproGlacialSeq,
	\dur, Pseq([7.5, 9.0, 11.0, 13.0], inf),
	\freq, Pseq([110, 98, 82.41, 73.42], inf),
	\cutoff, Pseq([1800, 1350, 1100, 850], inf),
	\atk, Pwhite(1.8, 3.8, inf),
	\rel, Pwhite(6.0, 10.0, inf),
	\amp, 0.17,
	\pan, Pwhite(-0.25, 0.25, inf),
	\t_trig, 1
);
Ndef(\soproGlacial).quant = 0;
Ndef(\soproGlacial)[1] = \set -> Pbindef(\soproGlacialSeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
var pieceBus;
if(~synthBus.isNil or: { ~synthBus.index.isNil }) {
	~synthBus = Bus.audio(s, 2);
};
pieceBus = ~synthBus;

SynthDef(\bicaMadeiraCortico, {
	|out=0, freq=220, amp=0.20, pan=0, atk=0.003, rel=0.45, wood=0, cutoff=5200, rq=0.22|
	var env, jet, drops, timber, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.2), rel.clip(0.05, 3.0), curve: -4), doneAction: 2);
	jet = BPF.ar(WhiteNoise.ar(0.8) + PinkNoise.ar(0.25), (freq * 8).clip(300, 12000), rq.clip(0.05, 1.0)) * 2.2;
	drops = SinOsc.ar(freq * [2.01, 3.97], 0, [0.22, 0.1]).sum;
	timber = BPF.ar(PinkNoise.ar(0.8) + WhiteNoise.ar(0.2), freq.clip(60, 2400), 0.3) * 2.4;
	timber = timber + (SinOsc.ar(freq * 0.5, 0, 0.32) + SinOsc.ar(freq * 1.37, 0, 0.15));
	sig = ((jet + drops) * (1 - wood.clip(0, 1))) + (timber * wood.clip(0, 1));
	sig = RLPF.ar(sig, cutoff.clip(40, 18000), 0.35);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

SynthDef(\pedreiraCargaMarrao, {
	|out=0, freq=70, amp=0.20, pan=0, atk=0.002, rel=1.2, steel=0, cutoff=9000, rq=0.16|
	var env, pitchEnv, blast, metal, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.1), rel.clip(0.08, 4.0), curve: -5), doneAction: 2);
	pitchEnv = EnvGen.ar(Env([1.8, 0.72, 0.5], [0.035, rel.clip(0.08, 4.0) * 0.7], \exp));
	blast = BrownNoise.ar(0.9) + PinkNoise.ar(0.45);
	blast = RLPF.ar(blast, (freq * 7).clip(80, 1600), 0.5) * 2.0;
	blast = blast + SinOsc.ar(freq * pitchEnv, 0, 0.75);
	metal = Mix.fill(6, { |i|
		SinOsc.ar(freq * [7.1, 11.73, 17.21, 23.87, 31.09, 39.7].at(i), 0, 1 / (i + 1.4));
	}) / 6.sqrt;
	metal = metal + (BPF.ar(WhiteNoise.ar(0.35), (freq * 29).clip(900, 16000), rq.clip(0.05, 1.0)) * 2.8);
	metal = RLPF.ar(metal, cutoff.clip(40, 18000), 0.3);
	sig = (blast * (1 - steel.clip(0, 1))) + (metal * steel.clip(0, 1));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

SynthDef(\bronzeTorreCais, {
	|out=0, freq=110, amp=0.20, pan=0, atk=0.004, rel=5.0, cutoff=7000|
	var env, partials, strike, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.1), rel.clip(0.5, 10.0), curve: -3), doneAction: 2);
	partials = Mix.fill(7, { |i|
		var ratio, level;
		ratio = [1.0, 2.01, 2.74, 3.76, 5.4, 6.81, 8.93].at(i);
		level = 1 / (i + 1.3);
		SinOsc.ar(freq * ratio * LFNoise1.kr(0.11 + (i * 0.017)).range(0.998, 1.002), 0, level);
	}) / 7.sqrt;
	strike = BPF.ar(WhiteNoise.ar(0.4), (freq * 18).clip(500, 14000), 0.18) * EnvGen.ar(Env.perc(0.001, 0.08)) * 1.8;
	sig = RLPF.ar(partials + strike, cutoff.clip(40, 18000), 0.28);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

Ndef(\manhaCariocaAr).fadeTime = 3.0;
Ndef(\manhaCariocaAr, {
	|amp=0.11, flow=0.09, cutoff=1500|
	var water, crowd, cries, sig;
	water = BPF.ar(PinkNoise.ar(0.5) + WhiteNoise.ar(0.12), cutoff.clip(300, 7000), 0.28) * 1.8;
	water = water * SinOsc.kr(flow, [0, 1.7]).range(0.35, 0.9);
	crowd = BPF.ar(BrownNoise.ar(0.32), [420, 690], 0.42).sum * SinOsc.kr(0.17).range(0.2, 0.75);
	cries = SinOsc.ar([740, 1113] * LFNoise1.kr(0.13).range(0.96, 1.04), 0, 0.018);
	cries = cries * LFNoise2.kr(0.31).range(0.1, 1.0);
	sig = water + (crowd * 0.38) + cries;
	LeakDC.ar(sig * amp);
});

Ndef(\caisMarNoturno).fadeTime = 4.0;
Ndef(\caisMarNoturno, {
	|amp=0.02, tide=0.065, cutoff=720, drizzle=0.25|
	var sea, spray, iron, sig;
	sea = BrownNoise.ar(0.65) + PinkNoise.ar(0.28);
	sea = RLPF.ar(sea, cutoff.clip(80, 4000), 0.4) * 2.0;
	sea = sea * LFNoise1.kr(tide).range(0.18, 1.0);
	spray = HPF.ar(WhiteNoise.ar(0.12), 4800) * LFNoise2.kr(0.7).range(0.05, drizzle.clip(0.02, 0.8));
	iron = SinOsc.ar([55, 82.7], 0, [0.035, 0.018]) * SinOsc.kr(0.043).range(0.25, 0.8);
	sig = [sea, sea * 0.88] + [spray * 0.45, spray] + iron;
	LeakDC.ar(sig * amp);
});

Ndef(\safetyLimiter, {
	var dry, wet, sig;
	dry = In.ar(pieceBus, 2) + Ndef.ar(\manhaCariocaAr, 2) + Ndef.ar(\caisMarNoturno, 2);
	wet = FreeVerb2.ar(dry[0], dry[1], 0.48, 0.82, 0.32);
	sig = (dry * 0.86) + (wet * 0.3);
	sig = Compander.ar(sig, sig, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play(0);

Tdef(\masterScore, {
	s.sync;
	Ndef(\manhaCariocaAr).fadeTime = 3.0;
	Ndef(\caisMarNoturno).fadeTime = 4.0;
	Ndef(\manhaCariocaAr).xset(\amp, 0.12, \flow, 0.09, \cutoff, 1500);
	Ndef(\caisMarNoturno).xset(\amp, 0.008, \tide, 0.065, \cutoff, 650, \drizzle, 0.12);

	Pbindef(\bicasDespertarSeq,
		\instrument, \bicaMadeiraCortico,
		\out, pieceBus,
		\dur, Pseq([0.22, 0.18, 0.34, 0.26, 0.5], inf),
		\freq, Pwhite(180, 390, inf),
		\wood, 0,
		\rel, Pwhite(0.18, 0.52, inf),
		\cutoff, Pwhite(3600, 7800, inf),
		\amp, Pexprand(0.055, 0.105, inf),
		\pan, Pwhite(-0.75, 0.75, inf)
	).play;

	Pbindef(\roupasEnsaboadasSeq,
		\instrument, \bicaMadeiraCortico,
		\out, pieceBus,
		\dur, Pseq([0.5, 0.25, 0.25, 0.75], inf),
		\freq, Pseq([146.83, 130.81, 164.81, 110], inf),
		\wood, 0.92,
		\rel, Pseq([0.2, 0.13, 0.16, 0.34], inf),
		\cutoff, 2300,
		\amp, Pseq([0.16, 0.09, 0.1, 0.14], inf),
		\pan, Pseq([-0.35, -0.1, 0.12, 0.38], inf)
	).play;

	8.wait;

	Ndef(\manhaCariocaAr).xset(\amp, 0.14, \flow, 0.16, \cutoff, 2300);
	Pbindef(\bicasDespertarSeq, \dur, Pseq([0.125, 0.25, 0.125, 0.375], inf), \amp, Pexprand(0.04, 0.085, inf));
	Pbindef(\roupasEnsaboadasSeq, \dur, Pseq([0.375, 0.125, 0.25, 0.25, 0.5], inf), \amp, Pseq([0.18, 0.08, 0.12, 0.09, 0.15], inf));

	Pbindef(\cargasDinamiteSeq,
		\instrument, \pedreiraCargaMarrao,
		\out, pieceBus,
		\dur, Pseq([2.75, 1.25, 3.5, 2.0], inf),
		\freq, Pseq([48, 55, 43, 51], inf),
		\steel, 0,
		\rel, Pwhite(1.4, 2.4, inf),
		\amp, Pseq([0.28, 0.2, 0.3, 0.22], inf),
		\pan, Pseq([-0.45, 0.35, -0.15, 0.5], inf)
	).play;

	Pbindef(\marroesAcoSeq,
		\instrument, \pedreiraCargaMarrao,
		\out, pieceBus,
		\dur, Pseq([0.25, 0.25, 0.125, 0.375, 0.5, 0.125, 0.25], inf),
		\freq, Pseq([92, 117, 103, 138, 86, 124, 98], inf),
		\steel, 0.96,
		\rel, Pwhite(0.12, 0.42, inf),
		\cutoff, Pwhite(6500, 14000, inf),
		\amp, Pexprand(0.055, 0.12, inf),
		\pan, Pwhite(-0.85, 0.85, inf)
	).play;

	6.wait;

	Pbindef(\marroesAcoSeq,
		\dur, Pseq([0.166, 0.125, 0.25, 0.083, 0.375, 0.125], inf),
		\freq, Pseq([110, 147, 98, 165, 123, 185], inf),
		\amp, Pexprand(0.065, 0.135, inf)
	);
	Pbindef(\roupasEnsaboadasSeq, \dur, Pseq([0.3, 0.2, 0.1, 0.4], inf));
	Pbindef(\cargasDinamiteSeq, \dur, Pseq([1.5, 2.5, 1.0, 3.0], inf), \amp, Pseq([0.3, 0.24, 0.32, 0.26], inf));

	6.wait;

	Pbindef(\cargasDinamiteSeq).stop;
	Pbindef(\marroesAcoSeq).stop;
	Pbindef(\roupasEnsaboadasSeq).stop;
	Pbindef(\bicasDespertarSeq).stop;
	Ndef(\manhaCariocaAr).xset(\amp, 0.025, \flow, 0.045, \cutoff, 900);
	Ndef(\caisMarNoturno).xset(\amp, 0.105, \tide, 0.075, \cutoff, 760, \drizzle, 0.3);

	Pbindef(\bronzeCrepusculoSeq,
		\instrument, \bronzeTorreCais,
		\out, pieceBus,
		\dur, Pseq([4.5, 5.5, 6.0], inf),
		\freq, Pseq([82.41, 73.42, 65.41], inf),
		\rel, Pseq([5.8, 6.8, 7.5], inf),
		\cutoff, Pseq([6200, 4800, 3900], inf),
		\amp, Pseq([0.24, 0.2, 0.17], inf),
		\pan, Pseq([-0.18, 0.12, 0], inf)
	).play;

	7.wait;

	Ndef(\manhaCariocaAr).xset(\amp, 0.0);
	Ndef(\caisMarNoturno).xset(\amp, 0.13, \tide, 0.052, \cutoff, 560, \drizzle, 0.38);
	Pbindef(\bronzeCrepusculoSeq, \dur, 7.0, \freq, 61.74, \rel, 8.0, \amp, 0.15, \cutoff, 3400);

	7.wait;

	Pbindef(\bronzeCrepusculoSeq).stop;
	Pbindef(\bicasDespertarSeq).stop;
	Pbindef(\roupasEnsaboadasSeq).stop;
	Pbindef(\cargasDinamiteSeq).stop;
	Pbindef(\marroesAcoSeq).stop;
	Ndef(\manhaCariocaAr).clear(5);
	Ndef(\caisMarNoturno).clear(6);
	Ndef(\safetyLimiter).clear(8);
	Tdef(\masterScore).stop;
}).play;
)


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
    var makeVoice, triggerThunder;

    ~ccVals = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 83,
        vol2: 0.30, lpf2: 6500, hpf2: 120, pan2: 0.0, min2: 36, max2: 119,
        heat: 0.25, fxMix: 0.22, fxDecay: 2.5
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~notes = Array.fill(2, { Array.newClear(128) });

    SynthDef(\caatingaCorda, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0, heat=0.25|
        var env, tension, exciter, string, cracks, sig;
        env = EnvGen.kr(Env.adsr(0.004, 0.16, 0.52, 0.48, 1, -3), gate, doneAction: 2);
        tension = freq * (1 + SinOsc.kr(0.7, 0, 0.0015 + (heat * 0.003)));
        exciter = WhiteNoise.ar(0.7) + (Impulse.ar(0) * 0.8);
        string = Pluck.ar(exciter, Impulse.ar(0), 0.08, tension.reciprocal, 2.8 + (heat * 2), 0.32);
        cracks = BPF.ar(WhiteNoise.ar, (freq * 9).clip(500, 12000), 0.22, 5)
            * Decay2.ar(Dust.ar(3 + (heat * 22)), 0.001, 0.025) * heat;
        sig = ((string * 1.8) + cracks).tanh;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5.clip(0.05, 1.0));
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(LeakDC.ar(sig), pan));
    }).add;

    SynthDef(\caatingaMiragem, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=6500, hpf=120, pan=0, heat=0.25|
        var env, wobble, mod, carrier, grit, sig;
        env = EnvGen.kr(Env.adsr(0.035, 0.3, 0.72, 1.1, 1, -2), gate, doneAction: 2);
        wobble = SinOsc.kr(3.2 + (heat * 9), 0, heat * freq * 0.018);
        mod = SinOsc.ar(freq * 2.01 + wobble, 0, freq * (0.3 + (heat * 2.4)));
        carrier = SinOsc.ar(freq + mod + wobble);
        grit = Latch.ar(SinOsc.ar(freq * 3.997 + mod), Impulse.ar(1800 + (heat * 9000)));
        sig = ((carrier + (grit * heat * 0.45)) / 1.45).tanh;
        sig = RLPF.ar(sig, (lpf + (heat * 3500)).clip(40, 18000), 0.24.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55.clip(0.05, 1.0));
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, (pan + SinOsc.kr(0.31, 0, heat * 0.45)).clip(-1, 1)));
    }).add;

    SynthDef(\caatingaTrovoada, {
        |out=0, amp=0.65, pan=0|
        var env, crackEnv, rumble, crack, sig;
        env = EnvGen.kr(Env.perc(0.001, 2.2, 1, -3), doneAction: 2);
        crackEnv = EnvGen.kr(Env.perc(0.001, 0.12, 1, -6));
        rumble = LPF.ar(BrownNoise.ar(2.4), 180) + SinOsc.ar(XLine.kr(75, 31, 0.8), 0, 0.7);
        crack = HPF.ar(WhiteNoise.ar(2.2), 900) * crackEnv;
        crack = crack + (BPF.ar(WhiteNoise.ar, 2400, 0.18, 4) * Decay.ar(Impulse.ar(0), 0.055));
        sig = ((rumble * env) + crack).tanh * amp * 0.55;
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    SynthDef(\designMasterFx, {
        |inBus=0, out=0, fxMix=0.22, fxDecay=2.5|
        var sig, dry, wet;
        sig = In.ar(inBus, 2);
        sig = LeakDC.ar(sig);
        dry = sig;
        wet = FreeVerb2.ar(sig[0], sig[1], 1, fxDecay.clip(0.2, 8) / 8, 0.35);
        wet = wet + AllpassC.ar(wet, 0.08, [0.031, 0.047], fxDecay.clip(0.2, 8) * 0.25);
        sig = (dry * (1 - fxMix)) + (wet * fxMix);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);

    makeVoice = { |zone, num, vel|
        var defName, prefix, syn;
        defName = if(zone == 0) { \caatingaCorda } { \caatingaMiragem };
        prefix = if(zone == 0) { 1 } { 2 };
        syn = Synth.head(~synthGroup, defName, [
            \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
            \vol, ~buses[("vol" ++ prefix).asSymbol].asMap,
            \lpf, ~buses[("lpf" ++ prefix).asSymbol].asMap,
            \hpf, ~buses[("hpf" ++ prefix).asSymbol].asMap,
            \pan, ~buses[("pan" ++ prefix).asSymbol].asMap,
            \heat, ~buses[\heat].asMap
        ]);
        ~notes[zone][num] = syn;
    };

    triggerThunder = { |velocity=110|
        Synth.head(~synthGroup, \caatingaTrovoada, [
            \out, ~masterBus.index,
            \amp, (velocity / 127).linlin(0, 1, 0.35, 0.85),
            \pan, 0.0.rand2
        ]);
    };

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        if(vel == 0) {
            ~notes.do { |lane| if(lane[num].notNil) { lane[num].set(\gate, 0); lane[num] = nil; }; };
        } {
            if(num >= 120) {
                triggerThunder.(vel);
            } {
                if(num <= ~ccVals[\max1]) {
                    if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); };
                    makeVoice.(0, num, vel);
                } {
                    if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); };
                    makeVoice.(1, num, vel);
                };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        ~notes.do { |lane|
            if(lane[num].notNil) { lane[num].set(\gate, 0); lane[num] = nil; };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum|
        var key, mapped;
        if(ccNum == 1) {
            mapped = val / 127;
            ~ccVals[\heat] = mapped;
            ~buses[\heat].set(mapped);
        } {
            key = ~cc.keys.detect { |k| ~cc[k] == ccNum };
            if(key.notNil) {
                mapped = switch(key,
                    \vol1, { val.linlin(0, 127, 0, 0.8) },
                    \vol2, { val.linlin(0, 127, 0, 0.8) },
                    \lpf1, { val.linexp(1, 127, 120, 16000) },
                    \lpf2, { val.linexp(1, 127, 180, 18000) },
                    \hpf1, { val.linexp(1, 127, 30, 2500) },
                    \hpf2, { val.linexp(1, 127, 40, 4000) },
                    \pan1, { val.linlin(0, 127, -1, 1) },
                    \pan2, { val.linlin(0, 127, -1, 1) },
                    \fxMix, { val / 127 },
                    \fxDecay, { val.linlin(0, 127, 0.3, 7.0) },
                    { val / 127 }
                );
                ~ccVals[key] = mapped;
                ~buses[key].set(mapped);
            };
        };
    }, srcID: ~myUid);

    MIDIdef.polytouch(\designPolyTouch, { |val, num, chan, src|
        ~ccVals[\heat] = val / 127;
        ~buses[\heat].set(val / 127);
    }, srcID: ~myUid);

    MIDIdef.touch(\designTouch, { |val, chan, src|
        ~ccVals[\heat] = val / 127;
        ~buses[\heat].set(val / 127);
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var pages, stack, makePage, pageButtons;
        ~mainWin = Window("Caatinga: Corda, Mormaco e Trovoada", Rect(100, 100, 660, 400)).front;
        ~mainWin.background = Color.fromHexString("#1A1A24");
        pages = [
            [\vol1, \lpf1, \hpf1, \pan1],
            [\vol2, \lpf2, \hpf2, \pan2, \heat],
            [\fxMix, \fxDecay]
        ];
        makePage = { |title, keys|
            var view, specs;
            view = View().background_(Color.fromHexString("#1A1A24"));
            specs = (
                vol1: ["Corda volume CC7", 0, 0.8, \lin],
                lpf1: ["Corda LPF CC74", 120, 16000, \exp],
                hpf1: ["Corda HPF CC75", 30, 2500, \exp],
                pan1: ["Corda pan CC10", -1, 1, \lin],
                vol2: ["Miragem volume CC20", 0, 0.8, \lin],
                lpf2: ["Miragem LPF CC21", 180, 18000, \exp],
                hpf2: ["Miragem HPF CC22", 40, 4000, \exp],
                pan2: ["Miragem pan CC23", -1, 1, \lin],
                heat: ["Calor: mod wheel / aftertouch", 0, 1, \lin],
                fxMix: ["Ar seco / reverb CC91", 0, 1, \lin],
                fxDecay: ["Cauda CC92", 0.3, 7, \lin]
            );
            view.layout = VLayout(
                StaticText().string_(title).stringColor_(Color.fromHexString("#FFD28A")).align_(\center),
                *(keys.collect({ |key|
                    var spec, cs, valueText, slider;
                    spec = specs[key];
                    cs = ControlSpec(spec[1], spec[2], spec[3]);
                    valueText = StaticText().string_(~ccVals[key].round(0.01).asString)
                        .stringColor_(Color.white).fixedWidth_(70);
                    slider = Slider().orientation_(\horizontal).value_(cs.unmap(~ccVals[key]));
                    slider.action = {
                        var v = cs.map(slider.value);
                        ~ccVals[key] = v;
                        ~buses[key].set(v);
                        valueText.string = v.round(0.01).asString;
                    };
                    HLayout(
                        StaticText().string_(spec[0]).stringColor_(Color.white).fixedWidth_(220),
                        slider, valueText
                    );
                }))
            );
            view
        };
        pageButtons = ["1 Corda ressecada", "2 Miragem termica", "3 Trovoada / FX"].collect { |name, i|
            Button().states_([[name, Color.white, Color.fromHexString("#49382D")]])
                .action_({ stack.index = i });
        };
        stack = StackLayout(
            makePage.("ZONA 1 - notas 24 a 83", pages[0]),
            makePage.("ZONA 2 - notas 84 a 119", pages[1]),
            makePage.("MASTER - notas 120 a 127 disparam trovao", pages[2])
        );
        ~mainWin.layout = VLayout(
            HLayout(*pageButtons),
            stack,
            Button().states_([["TROVOADA SECA - disparar agora", Color.white, Color.fromHexString("#8A321F")]])
                .action_({ triggerThunder.(127); }),
            StaticText().string_("Mod wheel e aftertouch controlam o mormaco; velocity controla ataque e intensidade.")
                .stringColor_(Color.fromHexString("#C7BBA8")).align_(\center)
        );
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
Ndef(\turibulosLunares).fadeTime = 4.0;
Ndef(\turibulosLunares, { |freq=523.25, cutoff=6500, rq=0.22, amp=0.19, pan=0, atk=0.08, rel=5.5, t_trig=1|
    var env, drift, ratios, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
    drift = LFNoise1.kr(0.09).range(0.994, 1.006);
    ratios = [1, 2.01, 2.997, 4.21, 5.43, 6.79];
    sig = Mix.fill(6, { |i|
        var beating;
        beating = SinOsc.kr(0.035 + (i * 0.017), i * 0.7).range(0.9985, 1.0015);
        SinOsc.ar(freq * ratios[i] * drift * beating) * (1 / (i + 1).sqrt);
    }) / 6.sqrt;
    sig = RLPF.ar(sig, (cutoff * LFNoise1.kr(0.07).range(0.82, 1.18)).clip(300, 15000), rq.clip(0.05, 0.9));
    sig = Pan2.ar(sig, (pan + SinOsc.kr(0.043, 1.2, 0.16)).clip(-1, 1));
    sig = sig * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\turibulosLunares)[10] = \filter -> { |in|
    GVerb.ar(Mix(in), 35, 6.5, 0.42, 0.62, 24, 0.22, 0.38, 0.42);
};
Ndef(\turibulosLunares).set(\wet10, 0.32);

Pbindef(\turibulosLunaresSeq,
    \dur, Pseq([2.5, 3.5, 5.0, 4.0], inf),
    \freq, Pseq([523.25, 659.25, 783.99, 587.33, 880.0, 698.46], inf) * Pwhite(0.997, 1.003, inf),
    \cutoff, Pwhite(4200, 9200, inf),
    \rq, Pwhite(0.14, 0.34, inf),
    \amp, Pwhite(0.15, 0.20, inf),
    \pan, Pwhite(-0.65, 0.65, inf),
    \atk, Pwhite(0.04, 0.22, inf),
    \rel, Pwhite(4.5, 8.0, inf),
    \t_trig, 1
);
Ndef(\turibulosLunares)[1] = \set -> Pbindef(\turibulosLunaresSeq);

Ndef(\neveSubterranea).fadeTime = 6.0;
Ndef(\neveSubterranea, { |freq=55, cutoff=420, rq=0.35, amp=0.20, pan=0, atk=4.0, rel=12.0, t_trig=1|
    var env, breath, leftFreq, rightFreq, sig;
    env = EnvGen.kr(Env([0, 1, 0.76, 0], [atk, rel * 0.35, rel * 0.65], [2, 0, -2]), t_trig, doneAction: 0);
    breath = LFNoise1.kr(0.055).range(0.72, 1.0);
    leftFreq = freq * LFNoise1.kr(0.037).range(0.996, 1.002);
    rightFreq = freq * LFNoise1.kr(0.041).range(0.998, 1.004);
    sig = [
        Mix([SinOsc.ar(leftFreq), SinOsc.ar(leftFreq * 1.005), Saw.ar(leftFreq * 0.5) * 0.22]) / 3.sqrt,
        Mix([SinOsc.ar(rightFreq), SinOsc.ar(rightFreq * 0.995), Saw.ar(rightFreq * 0.501) * 0.22]) / 3.sqrt
    ];
    sig = RLPF.ar(sig, (cutoff * LFNoise1.kr(0.06).range(0.7, 1.35)).clip(80, 2400), rq.clip(0.08, 0.9));
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], (pan + SinOsc.kr(0.027, 0.4, 0.2)).clip(-1, 1)) } { Pan2.ar(sig, (pan + SinOsc.kr(0.027, 0.4, 0.2)).clip(-1, 1)) };
    sig = sig * env * breath * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\neveSubterranea)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.72, 0.88, 0.28);
};
Ndef(\neveSubterranea).set(\wet10, 0.38);

Pbindef(\neveSubterraneaSeq,
    \dur, Pseq([12, 15, 13, 17], inf),
    \freq, Pseq([55, 49.0, 58.27, 43.65], inf) * Pwhite(0.998, 1.002, inf),
    \cutoff, Pwhite(260, 620, inf),
    \rq, Pwhite(0.25, 0.48, inf),
    \amp, Pwhite(0.17, 0.21, inf),
    \pan, Pwhite(-0.25, 0.25, inf),
    \atk, Pwhite(3.5, 6.0, inf),
    \rel, Pwhite(11.0, 16.0, inf),
    \t_trig, 1
);
Ndef(\neveSubterranea)[1] = \set -> Pbindef(\neveSubterraneaSeq);
)

// --- LIVE CODING TWEAKS ---
// Pbindef(\turibulosLunaresSeq, \dur, Pseq([4.0, 6.0, 7.5], inf)); // carrilhoes mais espacados
// Pbindef(\turibulosLunaresSeq, \dur, Pseq([2.5, 3.5, 5.0, 4.0], inf)); // fluxo original
// Pbindef(\turibulosLunaresSeq, \freq, Pseq([392, 440, 523.25, 659.25], inf)); // luar mais grave e velado
// Pbindef(\turibulosLunaresSeq, \freq, Pseq([523.25, 659.25, 783.99, 587.33, 880.0, 698.46], inf) * Pwhite(0.997, 1.003, inf)); // alturas originais
// Pbindef(\turibulosLunaresSeq, \cutoff, Pwhite(2200, 4800, inf)); // cristal coberto por neblina
// Pbindef(\turibulosLunaresSeq, \cutoff, Pwhite(4200, 9200, inf)); // transparencia original
// Pbindef(\turibulosLunaresSeq, \rq, Pwhite(0.06, 0.14, inf)); // ressonancias mais finas
// Pbindef(\turibulosLunaresSeq, \rq, Pwhite(0.14, 0.34, inf)); // ressonancia original
// Pbindef(\turibulosLunaresSeq, \amp, Pwhite(0.11, 0.16, inf)); // vozes veladas mais distantes
// Pbindef(\turibulosLunaresSeq, \amp, Pwhite(0.15, 0.20, inf)); // ganho original
// Pbindef(\turibulosLunaresSeq, \pan, Pwhite(-0.9, 0.9, inf)); // brilhos errantes pelo campo estereo
// Pbindef(\turibulosLunaresSeq, \pan, Pwhite(-0.65, 0.65, inf)); // panorama original
// Pbindef(\turibulosLunaresSeq, \atk, Pwhite(0.3, 1.2, inf)); // formas vaporosas sem ataques
// Pbindef(\turibulosLunaresSeq, \atk, Pwhite(0.04, 0.22, inf)); // ataques originais
// Pbindef(\turibulosLunaresSeq, \rel, Pwhite(9.0, 15.0, inf)); // caudas longas como incenso
// Pbindef(\turibulosLunaresSeq, \rel, Pwhite(4.5, 8.0, inf)); // caudas originais
// Ndef(\turibulosLunares).set(\wet10, 0.58); // turibulos imersos em uma nave lunar
// Ndef(\turibulosLunares).set(\wet10, 0.32); // reverberacao original
// Pbindef(\neveSubterraneaSeq, \dur, Pseq([20, 24, 28], inf)); // respiracao subterranea mais lenta
// Pbindef(\neveSubterraneaSeq, \dur, Pseq([12, 15, 13, 17], inf)); // duracao original
// Pbindef(\neveSubterraneaSeq, \freq, Pseq([36.71, 41.2, 43.65], inf)); // fundacao mais profunda
// Pbindef(\neveSubterraneaSeq, \freq, Pseq([55, 49.0, 58.27, 43.65], inf) * Pwhite(0.998, 1.002, inf)); // fundamentos originais
// Pbindef(\neveSubterraneaSeq, \cutoff, Pwhite(650, 1200, inf)); // ressonancias graves abrem para a superficie
// Pbindef(\neveSubterraneaSeq, \cutoff, Pwhite(260, 620, inf)); // filtro original
// Pbindef(\neveSubterraneaSeq, \rq, Pwhite(0.12, 0.24, inf)); // cavernas mais ressonantes
// Pbindef(\neveSubterraneaSeq, \rq, Pwhite(0.25, 0.48, inf)); // rq original
// Pbindef(\neveSubterraneaSeq, \amp, Pwhite(0.13, 0.17, inf)); // subterraneo recuado
// Pbindef(\neveSubterraneaSeq, \amp, Pwhite(0.17, 0.21, inf)); // ganho original
// Pbindef(\neveSubterraneaSeq, \pan, Pwhite(-0.55, 0.55, inf)); // deriva grave mais ampla
// Pbindef(\neveSubterraneaSeq, \pan, Pwhite(-0.25, 0.25, inf)); // panorama original
// Pbindef(\neveSubterraneaSeq, \atk, Pwhite(7.0, 11.0, inf)); // neve emergindo muito lentamente
// Pbindef(\neveSubterraneaSeq, \atk, Pwhite(3.5, 6.0, inf)); // ataques originais
// Pbindef(\neveSubterraneaSeq, \rel, Pwhite(18.0, 25.0, inf)); // dolencias graves prolongadas
// Pbindef(\neveSubterraneaSeq, \rel, Pwhite(11.0, 16.0, inf)); // liberacoes originais
// Ndef(\neveSubterranea).set(\wet10, 0.62); // abismo alvo e vaporoso
// Ndef(\neveSubterranea).set(\wet10, 0.38); // reverberacao original
// Pbindef(\turibulosLunaresSeq, \dur, Pseq([5, 7, 6], inf), \atk, Pwhite(0.5, 1.4, inf), \rel, Pwhite(10, 16, inf), \cutoff, Pwhite(3000, 6000, inf)); Pbindef(\neveSubterraneaSeq, \dur, 22, \atk, 8, \rel, 22, \cutoff, Pwhite(180, 380, inf)); Ndef(\turibulosLunares).set(\wet10, 0.52); Ndef(\neveSubterranea).set(\wet10, 0.55); // cena: neblinas imoveis e constelacoes distantes
// Ndef(\turibulosLunares).set(\wet10, 0); Ndef(\neveSubterranea).set(\wet10, 0); // dry reset: ambas as camadas secas

