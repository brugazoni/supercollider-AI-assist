/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: PHYSICAL MODELING, MICRO-MECHANICS & WAVEGUIDES
   Paradigm: Spring-Mass, Bouncing Bodies, Stretched Inharmonic Modal Banks
   Intersemiotic Seeds (EN/PT-BR): iron, rifle, tower, bone, ceramic, pendulum,
     clockwork, armor, metal, tension, wood, stone, ferro, fuzil, torre, osso,
     ceramica, pendulo, pedra, madeira, percussao atonal, ressonancia
   UGens: Spring, Ball, TBall, Pluck, DynKlank, Ringz, CombC, AllpassC
   =============================================================================
*/

// --- 1. BOUNCING MICRO-MECHANICS (TBall + Spring Coupled Into Inharmonic Modes) ---
(
Ndef(\microMechanics).fadeTime = 2.5;
Ndef(\microMechanics, { |amp=0.20, grav=0.35, damp=0.04, springK=0.45, modeBase=240|
	var drop, bounce, springSig, modes, sig;
	drop = Dust.kr(0.55);
	bounce = TBall.ar(K2A.ar(drop), grav.clip(0.05, 4.0), damp.clip(0.002, 0.35), 0.005);
	springSig = Spring.ar(bounce * 1.8, springK.clip(0.05, 8.0), 0.008);
	modes = DynKlank.ar(
		Ref([
			[1.0, 1.58, 2.31, 3.19, 4.67, 6.12] * modeBase.clip(70, 1400),
			[0.35, 0.28, 0.22, 0.16, 0.12, 0.09],
			[0.85, 0.62, 0.48, 0.31, 0.22, 0.14]
		]),
		(bounce * 0.6) + (springSig * 0.4)
	);
	sig = [modes, DelayC.ar(modes, 0.04, 0.013) * 0.92] * 0.45;
	sig = LeakDC.ar(Sanitize.ar(sig)).tanh * amp * 1.4;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 2. INHARMONIC BOWED-PIPE WAVEGUIDE (Nonlinear Exciter + Dispersive Allpass) ---
(
Ndef(\waveguidePipe).fadeTime = 2.5;
Ndef(\waveguidePipe, { |freq=165, amp=0.20, bowForce=0.62, disp=0.004, pan=0.0, atk=0.08, rel=1.6, t_trig=1|
	var env, exc, delT, fb, body, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
	exc = (PinkNoise.ar(0.35) + (Crackle.ar(1.75) * 0.25)) * env * bowForce.clip(0.1, 1.5);
	delT = freq.clip(45, 2200).reciprocal;
	fb = Sanitize.ar(LocalIn.ar(1));
	body = DelayC.ar(exc + (fb * 0.89), 0.05, delT.clip(0.0005, 0.045));
	body = AllpassC.ar(body, 0.02, disp.clip(0.0005, 0.015), 0.06);
	body = LPF.ar(body, (freq * 6.5).clip(300, 12000)).tanh;
	LocalOut.ar(LeakDC.ar(body));
	sig = Pan2.ar(body * 0.75, pan) * amp;
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\waveguidePipeSeq,
	\dur, Pseq([0.75, 0.375, 1.25, 0.5, 0.25], inf),
	\freq, Pseq([110, 138.59, 174.61, 233.08, 155.56, 293.66], inf),
	\bowForce, Pwhite(0.45, 1.15, inf),
	\disp, Pexprand(0.0008, 0.009, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\waveguidePipe)[1] = \set -> Pbindef(\waveguidePipeSeq);
)
