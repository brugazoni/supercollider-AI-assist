/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: ECOSYSTEMIC & SELF-REGULATING FEEDBACK NETWORKS
   Paradigm: Audible Ecosystems (Di Scipio / Waters / Holopainen), Cybernetics
   Intersemiotic Seeds (EN/PT-BR): ecosystem, symbiosis, breath, cruelty vs virtue,
     memory, circulation, homeostasis, tension, dialogue, ecossistema, memoria,
     circulacao, tensao, equilibrio, respiracao, organismo, conflito interno
   UGens: LocalIn, LocalOut, Amplitude, ZeroCrossing, Slope, FreqShift, AllpassC
   =============================================================================
*/

// --- 1. SELF-REGULATING ECOSYSTEMIC FEEDBACK LOOP (Zero Pbindef, Autonomous Life) ---
(
Ndef(\audibleEcosystem).fadeTime = 3.5;
Ndef(\audibleEcosystem, { |amp=0.20, fbTarget=0.96, shiftHz=1.8, delBase=0.043, dampHz=3200|
	var fb, energy, regGain, zc, delMod, exc, sig;
	fb = Sanitize.ar(LocalIn.ar(2));
	// Internal ecosystemic sensing: louder signal reduces feedback gain (homeostasis)
	energy = Amplitude.kr(Mix(fb) * 0.5, 0.03, 0.45).clip(0.0, 1.0);
	regGain = (fbTarget.clip(0.5, 1.15) * (1.0 - (energy * 0.52))).clip(0.25, 1.08);
	zc = ZeroCrossing.ar(fb[0]).lag(0.25).clip(60, 4000);
	delMod = delBase.clip(0.004, 0.25) * zc.linexp(60, 4000, 1.35, 0.45);
	exc = Dust2.ar(1.4) * 0.08 + (PinkNoise.ar(0.008) * (1.0 - energy).max(0.0));
	sig = fb + [exc, DelayC.ar(exc, 0.05, 0.011)];
	sig = [
		FreqShift.ar(DelayC.ar(sig[0], 0.3, delMod.clip(0.002, 0.29)), shiftHz),
		FreqShift.ar(DelayC.ar(sig[1], 0.3, (delMod * 1.19).clip(0.002, 0.29)), (0 - shiftHz) * 0.83)
	];
	sig = AllpassC.ar(sig, 0.12, [0.023, 0.031], 0.65);
	sig = LPF.ar(sig, dampHz.clip(250, 12000));
	sig = LeakDC.ar((sig * regGain).tanh);
	LocalOut.ar(sig);
	Limiter.ar(sig * amp * 1.4, 0.78, 0.01);
}).play;
)

// --- 2. DIALECTICAL CROSS-INHIBITING FEEDBACK PAIR (Polysemic: Virtue vs Cruelty) ---
(
Ndef(\dialecticLoop).fadeTime = 3.0;
Ndef(\dialecticLoop, { |amp=0.20, fA=147, fB=219, tension=0.72|
	var fb, envA, envB, voiceA, voiceB, outSig;
	fb = Sanitize.ar(LocalIn.ar(2));
	envA = Amplitude.kr(fb[0], 0.02, 0.35).clip(0, 1);
	envB = Amplitude.kr(fb[1], 0.02, 0.35).clip(0, 1);
	// Voice A is suppressed by Voice B's energy and vice versa (mutual inhibition)
	voiceA = SinOscFB.ar(fA * (1 + (fb[1] * 0.35)), (tension + (envB * 0.9)).clip(0.1, 2.2)) * (1.0 - (envB * 0.65)).clip(0.15, 1.0);
	voiceB = Ringz.ar(Impulse.ar(envA.linexp(0.01, 1.0, 1.5, 19.0)) * 0.25 + (fb[0] * 0.18), fB * (1 + (envA * 0.4)), 0.18).tanh * (1.0 - (envA * 0.65)).clip(0.15, 1.0);
	outSig = LeakDC.ar([voiceA, voiceB] * 0.65);
	LocalOut.ar(DelayC.ar(outSig, 0.1, [0.019, 0.029]) * 0.82);
	Limiter.ar(outSig * amp * 1.2, 0.78, 0.01);
}).play;
)
