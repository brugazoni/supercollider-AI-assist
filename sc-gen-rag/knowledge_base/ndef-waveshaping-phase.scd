/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: WAVESHAPING, PHASE FEEDBACK & BIT-MASKING
   Paradigm: West-Coast Wavefolding, Self-FM, Bode Frequency Shifting, Glitch
   Intersemiotic Seeds (EN/PT-BR): scarlet, spark, gleam, acid, rust, fracture,
     erosion, sharp, metal, mirror, distortion, escarlate, brilho, acido,
     ferrugem, fratura, corte, espelho, sinal, interferencia
   UGens: SinOscFB, PMOsc, Fold, Wrap, MantissaMask, Hasher, FreqShift, Latch
   =============================================================================
*/

// --- 1. WEST-COAST WAVEFOLDED PHASE-MODULATION MONOLITH ---
(
Ndef(\westCoastFold).fadeTime = 2.5;
Ndef(\westCoastFold, { |freq=98, amp=0.20, ratio=1.618, pmIdx=2.4, foldAmt=2.6, shiftHz=3.5, pan=0.0, atk=0.02, rel=0.9, t_trig=1|
	var env, car, folded, shifted, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -3), t_trig, doneAction: 0);
	car = PMOsc.ar(freq.clip(32, 2400), (freq * ratio.clip(0.25, 9.0)).clip(32, 9000), pmIdx.clip(0.0, 12.0) * (0.3 + env));
	folded = Fold.ar(car * foldAmt.clip(0.8, 6.0), -0.85, 0.85);
	shifted = [folded, FreqShift.ar(folded, shiftHz)];
	sig = Balance2.ar(shifted[0], shifted[1], pan) * env * amp * 0.75;
	Limiter.ar(LeakDC.ar(Sanitize.ar(sig)), 0.78, 0.01);
}).play;

Pbindef(\westCoastFoldSeq,
	\dur, Pseq([0.333, 0.667, 0.25, 0.75, 0.5], inf),
	\freq, Pseq([73.42, 98.0, 116.54, 155.56, 87.31], inf),
	\ratio, Pwrand([1.414, 1.618, 2.718, 3.1415, 0.707], [0.25, 0.25, 0.2, 0.15, 0.15], inf),
	\foldAmt, Pwhite(1.4, 4.5, inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\amp, 0.20,
	\t_trig, 1
);
Ndef(\westCoastFold)[1] = \set -> Pbindef(\westCoastFoldSeq);
)

// --- 2. MANTISSA-MASKED SELF-FM EROSION (Indexical: Bit-Level Decay) ---
(
Ndef(\mantissaErosion).fadeTime = 3.0;
Ndef(\mantissaErosion, { |amp=0.19, baseF=130, fb=1.35, bits=5, sr=7200|
	var src, masked, crushed, sig;
	src = [
		SinOscFB.ar(baseF * LFNoise1.kr(0.14).range(0.96, 1.04), fb.clip(0.1, 2.4)),
		SinOscFB.ar(baseF * 1.414 * LFNoise1.kr(0.19).range(0.95, 1.05), (fb * 0.88).clip(0.1, 2.4))
	];
	masked = MantissaMask.ar(src, bits.clip(1, 14));
	crushed = Latch.ar(masked, Impulse.ar(sr.clip(400, 22050)));
	sig = BPeakEQ.ar(crushed, 1400, 0.8, 3.5) * 0.55;
	sig = LeakDC.ar(Sanitize.ar(sig)).tanh * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
