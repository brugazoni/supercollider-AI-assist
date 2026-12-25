/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: ALGORITHMIC SEQUENCING, MARKOV & MICROTONALITY
   Paradigm: Non-Uniform Stochastic Distributions, Pfsm, Pseg, Pspawn, Just/BP Tuning
   Intersemiotic Seeds (EN/PT-BR): labyrinth, narrative, grammar, fortune,
     poetic meter, dialectic, polyphony, horizon, labirinto, narrativa,
     polifonia, microtonal, espectral, ritmo nao linear, acasos, poema
   Patterns: Pseg, Pbeta, Pcauchy, Pgauss, Pfsm, Pspawn, PmonoArtic, Ptuple,
     Tuning.just, Tuning.bohlenPierce
   =============================================================================
*/

// --- 1. MARKOV FINITE-STATE (Pfsm) + BOHLEN-PIERCE MICROTONAL SCULPTOR ---
(
Ndef(\markovMicrotone).fadeTime = 2.5;
Ndef(\markovMicrotone, { |freq=180, amp=0.20, modIdx=2.2, bright=0.6, pan=0.0, atk=0.015, rel=0.75, t_trig=1|
	var env, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
	sig = Blip.ar(freq.clip(45, 3600), (bright.clip(0.1, 1.0) * 18 + 2)) * 0.5;
	sig = sig + (PMOsc.ar(freq, freq * 1.5, modIdx * env) * 0.45);
	sig = Pan2.ar(sig * 0.72, pan) * env * amp;
	Limiter.ar(LeakDC.ar(Sanitize.ar(sig)), 0.78, 0.01);
}).play;

Pbindef(\markovMicrotoneSeq,
	\scale, Scale.chromatic(Tuning.bohlenPierce),
	\degree, Pfsm([
		#[0, 2],
		0, #[1, 3, 5],
		1, #[0, 4, 6],
		3, #[2, 7, 9],
		5, #[3, 8, 11],
		7, #[4, 9, 12],
		9, #[0, 5, 11],
		11, #[0, 3, 7]
	], inf),
	\octave, Pwrand([3, 4, 5], [0.25, 0.5, 0.25], inf),
	\dur, Pbeta(0.09, 0.95, 0.4, 1.6, inf),
	\modIdx, Pseg(Pseq([0.6, 5.5, 1.2, 8.0], inf), Pseq([6, 4, 8, 5], inf), \exp),
	\bright, Pgauss(0.55, 0.22, inf).clip(0.1, 1.0),
	\rel, Pexprand(0.12, 1.4, inf),
	\pan, Pseg(Pseq([-0.85, 0.85, -0.3, 0.6], inf), Pseq([7, 5, 6, 4], inf), \sin),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\markovMicrotone)[1] = \set -> Pbindef(\markovMicrotoneSeq);
)

// --- 2. IRRATIONAL-RATIO POLYMETER + SPECTRAL OVERTONE SERIES (Just Intonation) ---
(
Ndef(\spectralOvertone).fadeTime = 2.0;
Ndef(\spectralOvertone, { |freq=110, amp=0.20, rq=0.18, pan=0.0, atk=0.008, rel=0.55, t_trig=1|
	var env, exc, res, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -5), t_trig, doneAction: 0);
	exc = PinkNoise.ar(0.6) * EnvGen.ar(Env.perc(0.001, 0.025), t_trig);
	res = Ringz.ar(exc, freq.clip(55, 5200), rel.clip(0.08, 2.2)) * 0.22;
	res = res + (Formant.ar(freq, (freq * 3.5).clip(150, 7000), (freq * 0.8).clip(60, 1200)) * 0.35 * env);
	sig = Pan2.ar(res.tanh * 0.75, pan) * amp;
	Limiter.ar(LeakDC.ar(Sanitize.ar(sig)), 0.78, 0.01);
}).play;

Pbindef(\spectralOvertoneSeq,
	// Irrational polyrhythmic durations (golden ratio / prime subdivisions)
	\dur, Pseq([0.1618, 0.2618, 0.1428, 0.4285, 0.2, 0.618], inf),
	// Pure spectral harmonic partials of 55 Hz (partials 3, 5, 7, 9, 11, 13, 15)
	\freq, 55 * Pwrand([3, 5, 7, 9, 11, 13, 15, 19], [0.18, 0.16, 0.16, 0.14, 0.12, 0.10, 0.08, 0.06], inf),
	\rel, Pexprand(0.15, 1.35, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\spectralOvertone)[1] = \set -> Pbindef(\spectralOvertoneSeq);
)
