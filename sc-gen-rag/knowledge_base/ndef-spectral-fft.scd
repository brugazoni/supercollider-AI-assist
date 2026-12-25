/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: SPECTRAL / FFT DOMAIN SYNTHESIS & PROCESSING
   Paradigm: Phase Vocoder, Spectral Freeze, Bin Scrambling, Conformal Mapping
   Intersemiotic Seeds (EN/PT-BR): glass, prism, acrylic, cloud, ghost, mirage,
     blur, stasis, diffraction, crystal, prisma, nuvem, acrilico, espectro,
     vidro, transparencia, neblina, congelado, luz, sombra
   UGens: LocalBuf, FFT, IFFT, PV_MagFreeze, PV_BinScramble, PV_ConformalMap,
     PV_RandComb, PV_MagSmear, PV_Diffuser
   =============================================================================
*/

// --- 1. SPECTRAL PRISM SCRAMBLER (Safe LocalBuf FFT Inside Ndef) ---
(
Ndef(\spectralPrism).fadeTime = 3.0;
Ndef(\spectralPrism, { |amp=0.20, baseF=138, wipe=0.38, width=0.25, smear=3|
	var src, chainL, chainR, sig;
	src = [
		Blip.ar(baseF * LFNoise1.kr(0.15).range(0.98, 1.03), LFNoise1.kr(0.2).range(6, 28)),
		Formant.ar(baseF * 1.503, LFNoise2.kr(0.17).exprange(320, 2400), 180)
	] * 0.35;
	chainL = FFT(LocalBuf(1024), src[0]);
	chainR = FFT(LocalBuf(1024), src[1]);
	chainL = PV_BinScramble(chainL, wipe.clip(0.0, 0.9), width.clip(0.05, 0.9), Dust.kr(0.45));
	chainR = PV_BinScramble(chainR, (wipe * 0.85).clip(0.0, 0.9), width.clip(0.05, 0.9), Dust.kr(0.38));
	chainL = PV_MagSmear(chainL, smear.clip(0, 12));
	chainR = PV_MagSmear(chainR, smear.clip(0, 12));
	sig = [IFFT(chainL), IFFT(chainR)];
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp * 1.3;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 2. CONFORMAL SPECTRAL FREEZE & COMB (Harmonic Warp + Suspended Stasis) ---
(
Ndef(\conformalStasis).fadeTime = 3.0;
Ndef(\conformalStasis, { |amp=0.20, real=0.45, imag=0.35, freeze=0, combWipe=0.42|
	var exc, cL, cR, sig;
	exc = Splay.ar(
		Array.fill(4, { |i|
			PMOsc.ar(85 * (i + 1.17), 127 * (i + 0.5), LFNoise1.kr(0.12 + (i * 0.05)).range(0.5, 4.5))
		}),
		0.8, 0.25
	);
	cL = FFT(LocalBuf(1024), exc[0]);
	cR = FFT(LocalBuf(1024), exc[1]);
	cL = PV_ConformalMap(cL, real.clip(-0.9, 0.9), imag.clip(-0.9, 0.9));
	cR = PV_ConformalMap(cR, (0 - real).clip(-0.9, 0.9), imag.clip(-0.9, 0.9));
	cL = PV_RandComb(cL, combWipe.clip(0.0, 0.85), Impulse.kr(0.25));
	cR = PV_RandComb(cR, combWipe.clip(0.0, 0.85), Impulse.kr(0.21));
	cL = PV_MagFreeze(cL, freeze > 0.5);
	cR = PV_MagFreeze(cR, freeze > 0.5);
	sig = [IFFT(cL), IFFT(cR)];
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp * 1.5;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
