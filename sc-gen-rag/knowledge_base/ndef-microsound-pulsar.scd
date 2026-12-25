/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: MICROSOUND, PULSAR & GRANULAR CLOUDS
   Paradigm: Gabor Quanta, Pulsar Synthesis, Asynchronous Granular Clouds (Roads)
   Intersemiotic Seeds (EN/PT-BR): fermentation, cells, pollen, dust, swarm,
     mist, embroidery, wine, spark, fermentacao, celulas, enxame, faisca,
     poeira, particulas, microscopia, borbulhar, grao, textura
   UGens: GrainSin, GrainFM, Formant, Blip, Dust, Impulse, TRand, TExpRand
   =============================================================================
*/

// --- 1. ASYNCHRONOUS FM MICROSOUND SWARM (Gabor Quanta, 5-80ms Timescale) ---
(
Ndef(\microsoundSwarm).fadeTime = 3.0;
Ndef(\microsoundSwarm, { |amp=0.20, density=24, grainDur=0.032, carBase=420, modRatio=2.718, index=3.2|
	var trig, carF, modF, pan, sig;
	trig = Dust.ar(density.clip(2, 160));
	carF = TExpRand.ar((carBase * 0.45).clip(45, 4000), (carBase * 2.8).clip(120, 9000), trig);
	modF = carF * modRatio.clip(0.25, 11.0);
	pan = TRand.ar(-0.9, 0.9, trig);
	sig = GrainFM.ar(2, trig, grainDur.clip(0.004, 0.25), carF, modF, index.clip(0.1, 14.0), pan, -1, 64);
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp * 1.1;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 2. PULSAR FORMANT STREAM (Continuous Blur Between Rhythm & Vocal Timbre) ---
(
Ndef(\pulsarFormants).fadeTime = 2.5;
Ndef(\pulsarFormants, { |amp=0.20, fund=18, formLo=380, formHi=2900, bw=160|
	var rate, fA, fB, sA, sB, sig;
	rate = fund.clip(1.5, 480) * LFNoise2.kr(0.25).range(0.65, 1.55);
	fA = LFNoise1.kr(0.35).exprange(formLo.clip(120, 2000), formHi.clip(400, 6500));
	fB = LFNoise1.kr(0.29).exprange((formLo * 1.3).clip(160, 2600), (formHi * 1.1).clip(500, 7500));
	sA = Formant.ar(rate, fA, bw.clip(30, 1200));
	sB = Formant.ar(rate * 1.011, fB, (bw * 1.2).clip(30, 1400));
	sig = [sA, sB] * 0.45;
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 3. QUANTA BURST TRIGGERED BY DEMAND MICRO-RHYTHM ---
(
Ndef(\quantaBursts).fadeTime = 2.0;
Ndef(\quantaBursts, { |amp=0.20, baseF=310, spread=0.8|
	var trig, dur, freq, pan, sig;
	trig = TDuty.ar(Dwrand([0.018, 0.037, 0.071, 0.19, 0.43], [0.35, 0.25, 0.2, 0.12, 0.08], inf));
	dur = Demand.ar(trig, 0, Dwhite(0.008, 0.065, inf));
	freq = Demand.ar(trig, 0, Dseq([1, 1.125, 1.333, 1.618, 2.13, 2.76], inf)) * baseF.clip(50, 1800);
	pan = Demand.ar(trig, 0, Dwhite((0 - spread).clip(-1, 0), spread.clip(0, 1), inf));
	sig = GrainSin.ar(2, trig, dur, freq, pan, -1, 48);
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp * 1.25;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
