/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: DYNAMIC STOCHASTIC SYNTHESIS (XENAKIS GENDYN)
   Paradigm: Non-Standard / Stochastic / Breakpoint Waveform Synthesis
   Intersemiotic Seeds (EN/PT-BR): mutation, genome, epigenetic drift, erosion,
     rupture, probability, crowd, geological pressure, instability, metamorfose,
     mutacao, entropia, tensao, ruptura, biologico, instavel, deriva
   UGens: Gendy1, Gendy2, Gendy3, Splay, BPeakEQ, Fold, LeakDC, Limiter
   =============================================================================
*/

// --- 1. CONTINUOUS GENDYN SWARM (Polystochastic Pressure Field, No Pbindef Needed) ---
(
Ndef(\gendynSwarm).fadeTime = 3.0;
Ndef(\gendynSwarm, { |amp=0.20, minF=48, maxF=420, ampDist=2, durDist=3, adParam=0.45, ddParam=0.6, spread=0.85|
	var voices, sig;
	voices = Array.fill(5, { |i|
		var lo = (minF * (1 + (i * 0.23))).clip(24, 1200);
		var hi = (maxF * (1 + (i * 0.37))).clip(lo + 10, 4200);
		var g = Gendy1.ar(
			ampDist.clip(0, 5), durDist.clip(0, 5),
			adParam.clip(0.01, 1.0), ddParam.clip(0.01, 1.0),
			lo, hi,
			LFNoise1.kr(0.11 + (i * 0.04)).range(0.08, 0.55),
			LFNoise1.kr(0.09 + (i * 0.03)).range(0.08, 0.50),
			12
		);
		BPeakEQ.ar(g, (lo * 2.5).clip(80, 6000), 0.7, 3.0);
	});
	sig = Splay.ar(voices, spread, 1.0 / (5.sqrt));
	sig = LeakDC.ar(sig) * amp;
	Limiter.ar(Sanitize.ar(sig), 0.78, 0.01);
}).play;
)

// --- 2. PITCH-LOCKED GENDY3 + CAUCHY MICRO-MUTATIONS (Indexical: Epigenetic Drift) ---
(
Ndef(\gendyHelix).fadeTime = 2.5;
Ndef(\gendyHelix, { |freq=110, amp=0.20, ampScale=0.32, durScale=0.28, foldGain=1.6, pan=0.0, atk=0.04, rel=1.4, t_trig=1|
	var env, gA, gB, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -3), t_trig, doneAction: 0);
	gA = Gendy3.ar(1, 2, 0.6, 0.5, freq.clip(30, 2400), ampScale.clip(0.02, 0.9), durScale.clip(0.02, 0.9), 10);
	gB = Gendy3.ar(2, 1, 0.4, 0.7, (freq * 1.498).clip(30, 3200), ampScale.clip(0.02, 0.9), durScale.clip(0.02, 0.9), 8);
	sig = ((gA + (gB * 0.7)) * foldGain.clip(0.5, 4.0)).fold2(0.85) * 0.65;
	sig = Pan2.ar(sig, pan) * env * amp;
	Limiter.ar(LeakDC.ar(Sanitize.ar(sig)), 0.78, 0.01);
}).play;

Pbindef(\gendyHelixSeq,
	\dur, Pbeta(0.18, 1.8, 0.5, 1.5, inf),
	\freq, Pexprand(55, 660, inf),
	\ampScale, Pbrown(0.08, 0.75, 0.12, inf),
	\durScale, Pwhite(0.05, 0.65, inf),
	\foldGain, Pwhite(1.0, 2.8, inf),
	\pan, Pwhite(-0.85, 0.85, inf),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\gendyHelix)[1] = \set -> Pbindef(\gendyHelixSeq);
)

// --- 3. GENDY2 LEHMER FRACTURE (Harsh Inharmonic Tectonic Shifts) ---
(
Ndef(\gendyTectonic).fadeTime = 2.0;
Ndef(\gendyTectonic, { |amp=0.19, baseF=65, a=1.17, c=0.31|
	var drift, g1, g2, sig;
	drift = LFNoise2.kr(0.18).exprange(0.6, 2.4);
	g1 = Gendy2.ar(3, 5, 0.3, 0.7, (baseF * drift).clip(28, 800), (baseF * 4.3 * drift).clip(90, 3600), 0.4, 0.35, 14, a: a.clip(0.1, 1.9), c: c.clip(0.05, 0.95));
	g2 = Gendy2.ar(5, 3, 0.7, 0.3, (baseF * 0.5 * drift).clip(24, 500), (baseF * 2.1 * drift).clip(70, 2200), 0.35, 0.45, 10, a: (a * 0.9).clip(0.1, 1.9), c: (c * 1.1).clip(0.05, 0.95));
	sig = [g1, g2] * 0.65;
	sig = LeakDC.ar(Sanitize.ar(sig)).tanh * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
