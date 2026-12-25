/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: CHAOTIC & NONLINEAR DYNAMICAL SYNTHESIS
   Paradigm: Strange Attractors, Bifurcations, Iterated Maps, Instability
   Intersemiotic Seeds (EN/PT-BR): turbulence, conflict, war, fortune, fate,
     bifurcation, weather, storm, nervous system, vertigo, caos, conflito,
     guerra, sorte, destino, vertigem, tempestade, colapso, turbulencia
   UGens: LorenzL, HenonL, LatoocarfianL, FBSineL, Crackle, StandardL, Logistic
   =============================================================================
*/

// --- 1. LORENZ ATTRACTOR COUPLED STEREO FIELD (Continuous Autonomous Chaos) ---
(
Ndef(\lorenzField).fadeTime = 3.0;
Ndef(\lorenzField, { |amp=0.20, chaosRate=6200, rho=28.0, sigma=10.0, beta=2.667, tilt=1800|
	var cL, cR, sig;
	cL = LorenzL.ar(chaosRate.clip(80, 22050), sigma.clip(4, 18), rho.clip(18, 42), beta.clip(1.0, 4.5), 0.05, 0.1, 0.0, 0.0);
	cR = LorenzL.ar((chaosRate * 1.013).clip(80, 22050), sigma.clip(4, 18), (rho + 0.35).clip(18, 42), beta.clip(1.0, 4.5), 0.05, 0.11, 0.02, 0.0);
	sig = [cL, cR] * 0.12;
	sig = BPeakEQ.ar(sig, tilt.clip(120, 9000), 1.2, 4.0);
	sig = LeakDC.ar(Sanitize.ar(sig)).tanh * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 2. LATOOCARFIAN & HENON BIFURCATION PERCUSSION (Nonlinear Impulse Sculpting) ---
(
Ndef(\chaosBifurcation).fadeTime = 2.0;
Ndef(\chaosBifurcation, { |freq=3400, amp=0.20, a=1.35, b=0.28, c=0.65, d=1.15, atk=0.003, rel=0.32, pan=0.0, t_trig=1|
	var env, henon, latoo, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -5), t_trig, doneAction: 0);
	henon = HenonL.ar(freq.clip(120, 18000), a.clip(1.0, 1.4), b.clip(0.15, 0.35)) * 0.55;
	latoo = LatoocarfianL.ar((freq * 0.73).clip(120, 18000), (0 - a).clip(-2.9, 2.9), b.clip(-2.9, 2.9), c.clip(-2.9, 2.9), d.clip(-2.9, 2.9)) * 0.45;
	sig = BPF.ar(henon + latoo, (freq * 0.45).clip(90, 9000), 0.35) * 1.8;
	sig = Pan2.ar(Sanitize.ar(sig).tanh, pan) * env * amp;
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\chaosBifurcationSeq,
	\dur, Pwrand([0.125, 0.25, 0.375, 0.75, 1.1], [0.3, 0.25, 0.2, 0.15, 0.1], inf),
	\freq, Pexprand(350, 14000, inf),
	\a, Pbrown(1.05, 1.39, 0.06, inf),
	\b, Pwhite(0.18, 0.33, inf),
	\rel, Pexprand(0.04, 0.55, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\chaosBifurcation)[1] = \set -> Pbindef(\chaosBifurcationSeq);
)

// --- 3. FBSINE + CRACKLE ORGANIC DECAY (Bifurcation Between Pitch & Noise) ---
(
Ndef(\fbsineCrackle).fadeTime = 3.0;
Ndef(\fbsineCrackle, { |amp=0.19, rate=4400, fb=1.12, chaos=1.88|
	var im, fbOsc, crk, sig;
	im = LFNoise1.kr(0.22).range(0.85, 2.6);
	fbOsc = FBSineL.ar([rate, rate * 1.007].clip(80, 18000), im, fb.clip(0.1, 1.8), 1.05, 0.15) * 0.55;
	crk = Crackle.ar(chaos.clip(1.0, 1.99)) * 0.35;
	sig = (fbOsc + [crk, DelayC.ar(crk, 0.05, 0.017)]) * 0.75;
	sig = LeakDC.ar(Sanitize.ar(sig)).tanh * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
