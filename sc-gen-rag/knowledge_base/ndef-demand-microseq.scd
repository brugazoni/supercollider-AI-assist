/* =============================================================================
   SUPERCOLLIDER AVANT-GARDE KB: DEMAND-RATE & AUDIO-RATE MICRO-SEQUENCING
   Paradigm: Sample-Accurate Breakpoints, Duty/TDuty, Algorithmic Micro-Rhythm
   Intersemiotic Seeds (EN/PT-BR): clock, pulse, code, DNA sequence, telegraph,
     Morse, syntax, machine language, calculation, relogio, codigo, sequencia,
     sintaxe, calculo, pulso irregular, transmissao, metilacao, algoritmo
   UGens: Demand, Duty, TDuty, Dseq, Dbrown, Dwrand, Dgeom, Dswitch1, Dwhite
   =============================================================================
*/

// --- 1. AUDIO-RATE DUTY WAVEFORM SCULPTOR (Micro-Sequencing Becomes Timbre) ---
(
Ndef(\dutyMicroTimbre).fadeTime = 2.5;
Ndef(\dutyMicroTimbre, { |amp=0.20, clockMul=1.0, filterHz=2800|
	var stepL, stepR, sig;
	stepL = Duty.ar(
		Dseq([0.0018, 0.0031, 0.0011, 0.0053, 0.0024], inf) * clockMul.clip(0.25, 4.0),
		0,
		Dbrown(-0.85, 0.85, 0.35, inf)
	);
	stepR = Duty.ar(
		Dseq([0.0021, 0.0014, 0.0047, 0.0019, 0.0033], inf) * clockMul.clip(0.25, 4.0),
		0,
		Dbrown(-0.85, 0.85, 0.32, inf)
	);
	sig = BPeakEQ.ar([stepL, stepR], filterHz.clip(180, 9000), 0.6, 4.0);
	sig = LPF.ar(sig, (filterHz * 2.2).clip(400, 15000));
	sig = LeakDC.ar(Sanitize.ar(sig)) * amp * 1.1;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)

// --- 2. DEMAND-DRIVEN SPECTRAL HARMONIC SWITCHER (Server-Side Poly-Meter) ---
(
Ndef(\demandPolyrhythm).fadeTime = 2.0;
Ndef(\demandPolyrhythm, { |amp=0.20, root=92, tempoScale=1.0|
	var trigA, trigB, freqA, freqB, envA, envB, vA, vB, sig;
	trigA = TDuty.kr(Dseq([0.13, 0.21, 0.08, 0.34, 0.13], inf) * tempoScale.clip(0.3, 3.0));
	trigB = TDuty.kr(Dwrand([0.17, 0.29, 0.41, 0.11], [0.35, 0.25, 0.2, 0.2], inf) * tempoScale.clip(0.3, 3.0));
	freqA = Demand.kr(trigA, 0, Dseq([1, 1.189, 1.498, 1.781, 2.245, 2.667], inf)) * root.clip(40, 600);
	freqB = Demand.kr(trigB, 0, Dswitch1([Dseq([1.5, 2.0, 2.5], inf), Dgeom(1.2, 1.17, 5)], Dseq([0, 0, 1, 0, 1], inf))) * root.clip(40, 600);
	envA = EnvGen.kr(Env.perc(0.004, 0.19, 1, -4), trigA, doneAction: 0);
	envB = EnvGen.kr(Env.perc(0.008, 0.27, 1, -3), trigB, doneAction: 0);
	vA = PMOsc.ar(freqA, freqA * 2.41, envA * 5.0) * envA;
	vB = SinOscFB.ar(freqB, envB * 1.6) * envB;
	sig = Pan2.ar(vA, -0.45) + Pan2.ar(vB, 0.45);
	sig = LeakDC.ar(Sanitize.ar(sig * 0.7)) * amp;
	Limiter.ar(sig, 0.78, 0.01);
}).play;
)
