// PERFORMANCE BENCHMARK: DeepSeek V4.1 Flash (openrouter:deepseek/deepseek-v4.1-flash)
// Date: 2026-11-23T12:50:07.157092+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// --- ADD_INSTRUMENT: Hipopótamo Invisível sobre Planície de Gelo ---
// Lâminas de gelo raspando em cristal instável, cascos granulares acelerando,
// e um sopro glacial harmônico por baixo. Fluxo de consciência, sem cortes.
Ndef(\hipopotamoGelo, { |freq=220, amp=0.14, pan=0, t_trig=0, scrape=0.5, hoofRate=4, decay=2.4, cutoff=2400, breath=0.3|
	var trig, env, gallop, dust, clicks, blade, breathTone, ice, sig;

	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.02, decay.clip(0.4, 5.0));

	// Cascos: aceleração lenta e cíclica (galope em espelho congelado)
	gallop = LFSaw.kr(0.09).range(0.5, 1.0);
	dust = Dust.ar((hoofRate * gallop).clip(0.5, 60));

	// Estalidos granulares irregulares
	clicks = Decay2.ar(dust, 0.0008, 0.045) * WhiteNoise.ar;
	clicks = BPF.ar(clicks, (1800 + SinOsc.kr(0.7).range(0, 2200)).clip(200, 12000), 0.35) * 1.6;

	// Lâminas de gelo raspando em cristal instável
	blade = BPF.ar(PinkNoise.ar(0.35),
		(cutoff * SinOsc.kr(0.23).range(0.55, 1.6)).clip(400, 9000),
		0.12) * scrape;
	blade = blade + (BPF.ar(WhiteNoise.ar(0.2),
		(cutoff * 2.1 * SinOsc.kr(0.41).range(0.7, 1.4)).clip(800, 14000),
		0.06) * scrape * 0.7);

	// Sopro glacial harmônico (fundamento da eternidade)
	breathTone = SinOsc.ar(freq * [1, 1.005], 0, 0.22) + SinOsc.ar(freq * 2.01, 0, 0.11);
	breathTone = LPF.ar(breathTone, (freq * 6).clip(400, 6000));
	breathTone = breathTone + (BPF.ar(PinkNoise.ar(0.15), (freq * 3.02).clip(200, 8000), 0.25) * 1.2);

	ice = clicks + (blade * 1.1);
	sig = ice + (breathTone * breath);

	// Leve deriva estéreo entre as duas lâminas
	sig = [sig[0] + DelayC.ar(sig[1], 0.05, 0.012),
	       sig[1] + DelayC.ar(sig[0], 0.05, 0.019)];
	sig = LeakDC.ar(sig).tanh;

	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp * env) } { Pan2.ar(sig, pan, amp * env) };
}).fadeTime_(4).play;

Pbindef(\hipopotamoGeloSeq,
	\dur, Pseq([0.35, 0.18, 0.12, 0.22, 0.65, 0.15, 0.28, 0.9, 0.4, 1.2], inf),
	\freq, Pseq([110, 146.83, 130.81, 98, 164.81, 110, 123.47, 87.31], inf),
	\hoofRate, Pseq([2.5, 4, 6, 8, 3, 5, 7, 9], inf),
	\scrape, Pwhite(0.35, 0.75, inf),
	\cutoff, Pseq([1800, 2600, 1400, 3200, 2200, 2800], inf),
	\decay, Pwhite(1.4, 3.2, inf),
	\breath, Pwhite(0.2, 0.45, inf),
	\amp, Pexprand(0.1, 0.16, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\hipopotamoGelo)[1] = \set -> Pbindef(\hipopotamoGeloSeq);

// Céu cor de chumbo: reverberação longa e fria
Ndef(\hipopotamoGelo)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.88, 0.86, 0.32);
};
Ndef(\hipopotamoGelo).set(\wet10, 0.4);

// Ndef(\hipopotamoGelo).fadeTime = 2; Ndef(\hipopotamoGelo).clear(4); // Rollback: remove this instrument
)


// ROUND 02 | MODE: COMPOSE | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// ============================================================
// Ó Formas alvas — Cruz e Sousa | Fluxo contínuo de névoas,
// carrilhões translúcidos, vozes veladas e volúpias dos violões
// ============================================================

// ------------------------------------------------------------
// Layer 1: \formasAlvas — névoas alvas, fluidas, cristalinas
// ------------------------------------------------------------
Ndef(\formasAlvas).fadeTime = 6;
Ndef(\formasAlvas, { |amp=0.09, cutoff=1800, breath=0.28, drift=0.07, pan=0|
	var n, lfo, shimmer, sig;
	n = PinkNoise.ar(0.35) + WhiteNoise.ar(0.12);
	lfo = SinOsc.kr(drift).range(0.7, 1.3);
	shimmer = SinOsc.ar([0.13, 0.17, 0.21]).range(0.55, 1.0);
	n = LPF.ar(n, (cutoff * lfo).clip(200, 9000));
	n = (BPF.ar(n, SinOsc.kr(0.05).range(400, 2400), 0.4) * 1.4) + n;
	sig = Splay.ar([n * shimmer[0], DelayC.ar(n, 0.05, [0.013, 0.021, 0.032]) * shimmer[1]]) * amp * breath;
	sig = LeakDC.ar(sig);
	sig;
}).play;

Ndef(\formasAlvas)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.88, 0.35);
};
Ndef(\formasAlvas).set(\wet10, 0.45);

// ------------------------------------------------------------
// Layer 2: \carrilhoesTranslucidos — carrilhões, brilhos errantes
// ------------------------------------------------------------
Ndef(\carrilhoesTranslucidos).fadeTime = 5;
Ndef(\carrilhoesTranslucidos, { |freq=880, amp=0.12, pan=0, t_trig=1, decay=3.2, shine=0.5|
	var env, partials, shimmer, sig;
	env = EnvGen.kr(Env.perc(0.003, decay.clip(0.5, 6.0), 1, -4), t_trig, doneAction: 0);
	partials = SinOsc.ar(freq * [1, 2.01, 2.71, 4.16, 5.43, 6.79], 0,
		[1, 0.6, 0.42, 0.28, 0.18, 0.1]).sum;
	shimmer = SinOsc.kr(shine * 3).range(0.5, 1.0);
	partials = partials + (SinOsc.ar(freq * [1.5, 3.02], 0, [0.15, 0.08]).sum * shimmer);
	sig = LeakDC.ar(partials.tanh) * env * amp;
	Pan2.ar(sig, pan);
}).play;

Ndef(\carrilhoesTranslucidos)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.28);
};
Ndef(\carrilhoesTranslucidos).set(\wet10, 0.5);

Pbindef(\carrilhoesSeq,
	\dur, Pwrand([0.5, 0.75, 1.25, 2.0, 3.5], [0.3, 0.25, 0.2, 0.15, 0.1], inf),
	\scale, Scale.major,
	\root, 5,
	\octave, Pwrand([5, 6, 7], [0.5, 0.35, 0.15], inf),
	\degree, Pseq([0, 4, 7, 11, 9, 7, 4, 2, 0, 7, 5, 4], inf),
	\decay, Pwhite(2.0, 4.5, inf),
	\shine, Pwhite(0.3, 0.85, inf),
	\amp, Pwhite(0.07, 0.13, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\carrilhoesTranslucidos).quant = 1;
Ndef(\carrilhoesTranslucidos)[1] = \set -> Pbindef(\carrilhoesSeq);

// ------------------------------------------------------------
// Layer 3: \vozesVeladas — veludosas vozes, músicas da lua
// ------------------------------------------------------------
Ndef(\vozesVeladas).fadeTime = 7;
Ndef(\vozesVeladas, { |freq=220, amp=0.13, pan=0, t_trig=1, vowel=0.4, dur=3.5, breath=0.2|
	var env, body, f1, f2, f3, formants, air, sig;
	env = EnvGen.kr(Env([0, 1, 1, 0], [0.6, (dur - 1.8).max(0.3), 1.2], -3), t_trig, doneAction: 0);
	body = (Saw.ar([freq, freq * 1.003]) + (SinOsc.ar(freq * 0.5) * 0.4)).sum;
	f1 = LinExp.kr(vowel.clip(0, 1), 0, 1, 260, 780);
	f2 = LinExp.kr(vowel.clip(0, 1), 0, 1, 680, 2100);
	f3 = LinExp.kr(vowel.clip(0, 1), 0, 1, 2200, 3100);
	formants = BPF.ar(body, [f1, f2, f3], 0.13).sum * 3.6;
	air = BPF.ar(PinkNoise.ar(breath), f2, 0.28) * 2.2;
	sig = LeakDC.ar(formants + air).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;

Ndef(\vozesVeladas)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.85, 0.34);
};
Ndef(\vozesVeladas).set(\wet10, 0.4);

Pbindef(\vozesSeq,
	\dur, Pseq([3.5, 2.5, 4.0, 3.0], inf),
	\scale, Scale.aeolian,
	\root, 9,
	\octave, 4,
	\degree, Pseq([0, 2, 4, 3, 5, 2, 0, -2], inf),
	\vowel, Pwhite(0.1, 0.9, inf),
	\breath, Pwhite(0.1, 0.35, inf),
	\dur, Pseq([3.5, 2.5, 4.0, 3.0], inf),
	\amp, Pwhite(0.10, 0.15, inf),
	\pan, Pwhite(-0.6, 0.6, inf),
	\t_trig, 1
);
Ndef(\vozesVeladas).quant = 1;
Ndef(\vozesVeladas)[1] = \set -> Pbindef(\vozesSeq);

// ------------------------------------------------------------
// Layer 4: \violoesVolupta — volúpias dos violões
// ------------------------------------------------------------
Ndef(\violoesVolupta).fadeTime = 4;
Ndef(\violoesVolupta, { |freq=196, amp=0.14, pan=0, t_trig=1, decay=2.5, brightness=2200|
	var trig, env, exc, pluck, sig;
	trig = K2A.ar(t_trig);
	env = EnvGen.kr(Env.perc(0.002, decay.clip(0.3, 5.0), 1, -5), t_trig, doneAction: 0);
	exc = (WhiteNoise.ar * 0.4) + Impulse.ar(0, 0, 0.6);
	pluck = Pluck.ar(exc, trig, 0.05, freq.reciprocal.clip(0.002, 0.05), decay.clip(0.3, 5.0), 0.5);
	sig = LPF.ar(pluck, brightness.clip(400, 8000));
	sig = LeakDC.ar(sig) * env * amp;
	Pan2.ar(sig, pan);
}).play;

Ndef(\violoesVolupta)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.95, 0.78, 0.3);
};
Ndef(\violoesVolupta).set(\wet10, 0.32);

Pbindef(\violoesSeq,
	\dur, Pseq([0.75, 0.5, 0.5, 1.25, 0.75, 1.0, 0.5, 1.5], inf),
	\scale, Scale.minor,
	\root, 9,
	\octave, 3,
	\degree, Pseq([0, 4, 7, 4, 2, 5, 3, 0, 7, 4, 2, 0], inf),
	\decay, Pwhite(1.4, 3.0, inf),
	\brightness, Pexprand(1400, 3600, inf),
	\amp, Pwhite(0.10, 0.15, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\violoesVolupta).quant = 1;
Ndef(\violoesVolupta)[1] = \set -> Pbindef(\violoesSeq);

// Rollback (opcional):
// Pbindef(\carrilhoesSeq).stop; Ndef(\carrilhoesTranslucidos).clear(4);
// Pbindef(\vozesSeq).stop; Ndef(\vozesVeladas).clear(4);
// Pbindef(\violoesSeq).stop; Ndef(\violoesVolupta).clear(4);
// Ndef(\formasAlvas).clear(6);
)

