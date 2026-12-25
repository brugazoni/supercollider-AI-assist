/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: TOPOGRAPHIC SPATIAL & NON-STANDARD INSERT FX
   Paradigm: Topographic Space (Nystrom), Bode Frequency-Shift Feedback, Spectral Slots
   Intersemiotic Seeds (EN/PT-BR): cloud, dissolution, horizon, vertigo, echo,
     hallucination, diffraction, rotation, space, nuvem, dissolucao, horizonte,
     espaco, rotacao, alucinacao, espectro, eco distorcido, profundidade
   UGens: Rotate2, SplayAz, FreqShift, PitchShift, BAllPass, LocalBuf, FFT,
     PV_BinScramble, PV_MagSmear, AllpassC, CombC
   =============================================================================
*/

// --- 1. SLOT [10]: BODE FREQUENCY-SHIFT FEEDBACK SPACE (Replaces Generic FreeVerb2) ---
// Usage: attach to any existing stereo Ndef(\target)
(
Ndef(\fxDemoTarget).fadeTime = 2.0;
Ndef(\fxDemoTarget, { |amp=0.18|
	var sig = Gendy1.ar(1, 1, 0.4, 0.4, 90, 260, 0.2, 0.2, 8) ! 2;
	Limiter.ar(LeakDC.ar(sig) * amp, 0.78, 0.01);
}).play;

Ndef(\fxDemoTarget)[10] = \filter -> { |in|
	var stereo = if(in.isArray) { in } { [in, in] };
	var fb = Sanitize.ar(LocalIn.ar(2));
	var del = DelayC.ar(stereo + (fb * 0.62), 0.5, [0.137, 0.211]);
	var shifted = [
		FreqShift.ar(del[0], LFNoise1.kr(0.18).range(-14, 14)),
		FreqShift.ar(del[1], LFNoise1.kr(0.15).range(-14, 14))
	];
	shifted = LPF.ar(shifted, 5800).tanh;
	LocalOut.ar(LeakDC.ar(shifted));
	Limiter.ar(LeakDC.ar(shifted), 0.78, 0.01);
};
Ndef(\fxDemoTarget).set(\wet10, 0.48);
)

// --- 2. SLOT [11]: TOPOGRAPHIC ROTATION + DISPERSIVE ALLPASS CLOUD ---
(
Ndef(\fxDemoTarget)[11] = \filter -> { |in|
	var stereo = if(in.isArray) { in } { [in, in] };
	var rot = Rotate2.ar(stereo[0], stereo[1], LFSaw.kr(0.09).range(0, 2));
	var disp = rot;
	3.do { |i|
		disp = BAllPass.ar(disp, (320 * (2.3 ** i)).clip(150, 9000), 1.4);
	};
	disp = PitchShift.ar(disp, 0.14, [1.0, 1.498], 0.04, 0.08);
	Limiter.ar(LeakDC.ar(Sanitize.ar(disp)), 0.78, 0.01);
};
Ndef(\fxDemoTarget).set(\wet11, 0.42);
)

// --- 3. SLOT [12]: SPECTRAL CLOUD DISSOLUTION (FFT Bin-Scramble + MagSmear) ---
(
Ndef(\fxDemoTarget)[12] = \filter -> { |in|
	var stereo = if(in.isArray) { in } { [in, in] };
	var cL = FFT(LocalBuf(1024), stereo[0]);
	var cR = FFT(LocalBuf(1024), stereo[1]);
	cL = PV_MagSmear(PV_BinScramble(cL, 0.28, 0.35, Dust.kr(0.6)), 4);
	cR = PV_MagSmear(PV_BinScramble(cR, 0.28, 0.35, Dust.kr(0.55)), 4);
	Limiter.ar(LeakDC.ar(Sanitize.ar([IFFT(cL), IFFT(cR)])), 0.78, 0.01);
};
Ndef(\fxDemoTarget).set(\wet12, 0.55);
)
