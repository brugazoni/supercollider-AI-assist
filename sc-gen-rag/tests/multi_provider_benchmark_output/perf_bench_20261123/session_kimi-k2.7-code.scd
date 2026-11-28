// PERFORMANCE BENCHMARK: Kimi K2.7 Code (openrouter:moonshotai/kimi-k2.7-code)
// Date: 2026-11-23T12:58:46.993431+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// --- ADD_INSTRUMENT: Gesto improvisatório em fluxo de consciência ---
// Borboleta → livro → ponta de cigarro → hipopótamo invisível sobre planície de gelo infinito

// 1) Lâminas de gelo raspando num cristal instável
Ndef(\laminaGelo, { |freq=1200, amp=0.14, pan=0, t_trig=0, scrape=0.4, instab=0.6, rel=1.2|
	var trig, env, exc, cristal, lamelas, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.005, rel.clip(0.2, 3.5));
	exc = WhiteNoise.ar(0.5) * env;
	cristal = Klank.ar(`[
		[freq, freq * 1.497, freq * 2.31, freq * 3.77],
		[0.5, 0.3, 0.18, 0.08],
		[1.2, 0.9, 0.6, 0.4]
	], exc);
	lamelas = BPF.ar(
		exc * 2.5,
		(freq * SinOsc.kr(instab.clip(0.05, 4.0)).range(0.7, 1.4)).clip(200, 12000),
		0.12
	) * scrape.clip(0, 1);
	sig = LeakDC.ar(cristal + lamelas);
	Pan2.ar(sig * amp, pan);
}).fadeTime_(2).play;

Pbindef(\laminaGeloSeq,
	\dur, Pseq([0.5, 0.25, 0.75, 0.25, 0.5, 1.0, 0.25, 0.25], inf),
	\freq, Pseq([1100, 1450, 980, 1600, 1250, 880, 1750, 1320], inf),
	\scrape, Pwhite(0.25, 0.75, inf),
	\instab, Pwhite(0.2, 1.8, inf),
	\rel, Pwhite(0.6, 1.8, inf),
	\amp, Pexprand(0.09, 0.15, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\laminaGelo)[1] = \set -> Pbindef(\laminaGeloSeq);

Ndef(\laminaGelo)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.6, 0.88, 0.4);
};
Ndef(\laminaGelo).set(\wet10, 0.35);

// 2) Estalidos granulares irregulares que aceleram como cascos num espelho congelado
Ndef(\cascosGelo, { |freq=2200, amp=0.16, pan=0, t_trig=0, crackRate=6, galope=0.35, rel=0.09|
	var trig, env, crack, estalos, casco, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.002, rel.clip(0.02, 0.4));
	crack = Dust.ar(crackRate.clip(1, 60));
	estalos = BPF.ar(
		WhiteNoise.ar * Decay2.ar(crack, 0.001, 0.03),
		(freq * TRand.ar(0.6, 1.8, crack)).clip(400, 14000),
		0.08
	) * 1.8;
	casco = SinOsc.ar(freq * 0.35 * TRand.ar(0.85, 1.15, crack), 0, 0.3)
		* Decay2.ar(crack, 0.004, 0.12);
	sig = LeakDC.ar((estalos + casco) * env * (1.0 + galope.clip(0, 1)));
	Pan2.ar(sig * amp, pan);
}).fadeTime_(2).play;

Pbindef(\cascosGeloSeq,
	\dur, Pseq([0.375, 0.25, 0.5, 0.25, 0.375, 0.75], inf),
	\freq, Pseq([2100, 2600, 1800, 2400, 2000, 2900], inf),
	\crackRate, Pseq([4, 7, 11, 16, 22, 30, 38, 26, 18, 9, 5], inf),
	\galope, Pseq([0.1, 0.25, 0.4, 0.55, 0.7, 0.85, 0.95, 0.8, 0.6, 0.4, 0.2], inf),
	\rel, Pwhite(0.05, 0.16, inf),
	\amp, Pexprand(0.11, 0.17, inf),
	\pan, Pseq([-0.5, 0.5, -0.3, 0.3, -0.6, 0.6], inf),
	\t_trig, 1
);
Ndef(\cascosGelo)[1] = \set -> Pbindef(\cascosGeloSeq);

// 3) Sopro glacial harmônico: vento que zune a monótona canção da eternidade
Ndef(\soproGlacial, { |freq=110, amp=0.11, pan=0, cutLead=640, canto=0.5|
	var vento, harmon, zunido, sig;
	vento = PinkNoise.ar(0.3) + BrownNoise.ar(0.15);
	vento = LPF.ar(vento, cutLead.clip(120, 3000) * SinOsc.kr(0.05).range(0.75, 1.3));
	vento = RHPF.ar(vento, 180, 0.6);
	harmon = SinOsc.ar(freq * [1, 1.5, 2.02, 2.99], 0, [0.22, 0.14, 0.08, 0.04]).sum;
	zunido = BPF.ar(
		PinkNoise.ar(0.2),
		(freq * 8 * SinOsc.kr(0.11).range(0.92, 1.08)).clip(300, 6000),
		0.05
	) * 2.2 * canto.clip(0, 1);
	sig = vento + (harmon * canto.clip(0, 1) * SinOsc.kr(0.07).range(0.5, 1.0)) + zunido;
	Pan2.ar(Mix(sig), pan, amp);
}).fadeTime_(5).play;

Pbindef(\soproGlacialSeq,
	\dur, Pseq([4, 3, 5, 4], inf),
	\freq, Pseq([110, 98, 110, 82.41, 110], inf),
	\cutLead, Pseq([560, 720, 480, 640, 800], inf),
	\canto, Pwhite(0.35, 0.8, inf),
	\amp, Pexprand(0.08, 0.13, inf),
	\pan, Pwhite(-0.25, 0.25, inf)
);
Ndef(\soproGlacial)[1] = \set -> Pbindef(\soproGlacialSeq);

Ndef(\soproGlacial)[10] = \filter -> { |in|
	GVerb.ar(Mix(in), 60, 6.5, 0.4, 0.5, 15, 0.6, 0.5, 0.4);
};
Ndef(\soproGlacial).set(\wet10, 0.45);

// Pbindef(\laminaGeloSeq).stop; Ndef(\laminaGelo).fadeTime = 2; Ndef(\laminaGelo).clear(2); // Rollback: lâminas de gelo
// Pbindef(\cascosGeloSeq).stop; Ndef(\cascosGelo).fadeTime = 2; Ndef(\cascosGelo).clear(2); // Rollback: cascos no gelo
// Pbindef(\soproGlacialSeq).stop; Ndef(\soproGlacial).fadeTime = 4; Ndef(\soproGlacial).clear(4); // Rollback: sopro glacial
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// Arco narrativo: O Cortiço -> Pedreira (clímax) -> Crepúsculo portuário
// 1) Shared bus (idempotent)
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// 2) SynthDefs discretos
SynthDef(\bicaAgua, { |out=0, freq=1200, amp=0.1, pan=0, atk=0.004, rel=0.28, cut=2600, rq=0.3|
	var env, jato, gota, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
	jato = BPF.ar(PinkNoise.ar(1.2), cut.clip(40, 18000), rq.clip(0.05, 1.0)) * 1.6;
	gota = BPF.ar(WhiteNoise.ar(0.7), freq.clip(40, 18000), 0.12) * 1.2;
	sig = jato + gota;
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

SynthDef(\roupaTambor, { |out=0, freq=110, amp=0.16, pan=0, atk=0.003, rel=0.45, damp=0.25|
	var env, pitchEnv, corpo, slap, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	pitchEnv = EnvGen.ar(Env([2.0, 1.0], [0.05], -4));
	corpo = SinOsc.ar(freq * pitchEnv, 0, 0.9) + SinOsc.ar(freq * 0.5 * pitchEnv, 0, 0.4);
	slap = BPF.ar(WhiteNoise.ar(0.8), (freq * 14).clip(40, 18000), damp.clip(0.05, 1.0)) * EnvGen.ar(Env.perc(0.001, 0.06));
	sig = LPF.ar(corpo + slap, ((freq * 10) + 400).clip(40, 18000));
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

SynthDef(\estrondoMetal, { |out=0, freq=3400, amp=0.16, pan=0, atk=0.001, rel=1.0, boom=0.5|
	var env, estrondo, sub, aco, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	estrondo = LPF.ar(BrownNoise.ar(2.2), 240) * boom;
	sub = SinOsc.ar(46, 0, 1.4) * boom;
	aco = Mix(SinOsc.ar(freq.clip(80, 8000) * [1, 1.512, 2.093, 2.918], 0, [0.4, 0.26, 0.16, 0.08])) * (1 - boom) * 2;
	sig = estrondo + sub + aco;
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

SynthDef(\bronzeTorre, { |out=0, freq=110, amp=0.2, pan=0, atk=0.002, rel=6.0, brilho=1.0|
	var env, parte, batida, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	parte = Mix(SinOsc.ar(freq * [1, 2.005, 2.74, 3.76, 5.43], 0, [0.5, 0.32, 0.22, 0.12, 0.06 * brilho.clip(0.2, 1.5)]));
	batida = BPF.ar(WhiteNoise.ar(0.6), (freq * 8).clip(40, 18000), 0.2) * EnvGen.ar(Env.perc(0.001, 0.08));
	sig = LPF.ar(parte + batida, (freq * 12).clip(40, 18000));
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// 3) Texturas contínuas
Ndef(\corticoRumor, { |amp=0.1, dens=0.7|
	var base, voz1, voz2, voz3, riso, sig;
	base = LPF.ar(PinkNoise.ar(0.5), 480) * 0.35;
	voz1 = BPF.ar(PinkNoise.ar(1), LFNoise1.kr(0.6).exprange(220, 520), 0.14) * LFNoise0.kr(3.5).range(0, 1);
	voz2 = BPF.ar(PinkNoise.ar(1), LFNoise1.kr(0.45).exprange(380, 900), 0.12) * LFNoise0.kr(5).range(0, 1);
	voz3 = BPF.ar(PinkNoise.ar(0.9), LFNoise1.kr(0.8).exprange(1000, 1800), 0.09) * LFNoise0.kr(7).range(0, 0.9);
	riso = SinOsc.ar(LFNoise1.kr(0.25).exprange(280, 640), 0, 0.05) * LFNoise0.kr(1.2).range(0, 1);
	sig = [base + voz1 + (voz3 * 0.7) + riso, base + voz2 + (voz3 * 0.7) + DelayN.ar(riso, 0.05, 0.03)];
	sig * amp * dens.clip(0, 1.2);
});

Ndef(\marCais, { |amp=0.12, rate=0.07|
	var swell, mar, concha, sig;
	swell = SinOsc.kr(rate).range(0.25, 1);
	mar = LPF.ar(BrownNoise.ar(0.9), LFNoise1.kr(0.09).exprange(140, 420)) * swell;
	concha = BPF.ar(PinkNoise.ar(0.5), LFNoise0.kr(0.5).exprange(900, 2600), 0.07) * LFNoise0.kr(1.8).range(0, 1) * 0.6;
	sig = [mar + concha, DelayC.ar(mar, 0.08, 0.045) + DelayN.ar(concha, 0.05, 0.028)];
	sig * amp;
});

// Submix + safety limiter
Ndef(\pieceMixCortico, { |rumor=0, mar=0, verbMix=0.35|
	var dry, wet, sig;
	dry = In.ar(~synthBus, 2) + (Ndef.ar(\corticoRumor, 2) * rumor) + (Ndef.ar(\marCais, 2) * mar);
	wet = FreeVerb2.ar(dry[0], dry[1], verbMix.clip(0, 1), 0.72, 0.3);
	sig = (dry * 0.85) + (wet * 0.5);
	sig;
});

Ndef(\safetyLimiter, {
	Limiter.ar(LeakDC.ar(Ndef.ar(\pieceMixCortico, 2)), 0.85, 0.01);
}).play;

// 4) Timeline do arco narrativo
Tdef(\masterScore, {
	s.sync;

	Ndef(\corticoRumor).fadeTime = 3;
	Ndef(\marCais).fadeTime = 4;
	Ndef(\pieceMixCortico).fadeTime = 2;

	// SEÇÃO I — Despertar líquido: bicas d'água e roupas ensaboadas
	Ndef(\pieceMixCortico).xset(\rumor, 0.9, \mar, 0, \verbMix, 0.3);

	Pbindef(\bicaSeq,
		\instrument, \bicaAgua,
		\out, ~synthBus,
		\dur, Pwhite(0.15, 0.5, inf),
		\freq, Pexprand(700, 2200, inf),
		\cut, Pexprand(1500, 4200, inf),
		\rq, Pwhite(0.15, 0.45, inf),
		\rel, Pwhite(0.1, 0.35, inf),
		\amp, Pexprand(0.05, 0.1, inf),
		\pan, Pwhite(-0.6, 0.6, inf)
	).play;

	Pbindef(\roupaSeq,
		\instrument, \roupaTambor,
		\out, ~synthBus,
		\dur, Pseq([0.5, 0.5, 0.25, 0.25, 0.5], inf),
		\freq, Pseq([100, 100, 130, 100, 90], inf),
		\rel, Pwhite(0.3, 0.5, inf),
		\amp, Pseq([0.16, 0.12, 0.1, 0.11, 0.17], inf),
		\pan, Pwhite(-0.35, -0.05, inf)
	).play;

	10.wait;

	// SEÇÃO II — Clímax polirrítmico: dinamite surda e marrões de aço no granito
	Pbindef(\dinamiteSeq,
		\instrument, \estrondoMetal,
		\out, ~synthBus,
		\dur, Pseq([3, 4, 2.5, 5, 3.5], inf),
		\boom, 0.95,
		\rel, Pwhite(1.6, 2.4, inf),
		\amp, Pexprand(0.22, 0.3, inf),
		\pan, Pwhite(-0.5, 0.5, inf)
	).play;

	Pbindef(\marraoSeq,
		\instrument, \estrondoMetal,
		\out, ~synthBus,
		\dur, Pseq([0.2, 0.2, 0.3, 0.2, 0.4, 0.3, 0.2], inf),
		\boom, 0,
		\freq, Pexprand(2400, 5200, inf),
		\rel, Pwhite(0.3, 0.9, inf),
		\amp, Pexprand(0.06, 0.11, inf),
		\pan, Pwhite(-0.7, 0.7, inf)
	).play;

	Pbindef(\roupaSeq, \amp, Pseq([0.14, 0.1, 0.09, 0.1, 0.13], inf));
	Ndef(\pieceMixCortico).xset(\rumor, 1.1);

	10.wait;

	// SEÇÃO III — Epílogo: bronze na torre escura, mar mastigando no cais
	Pbindef(\marraoSeq).stop;
	Pbindef(\dinamiteSeq).stop;
	Pbindef(\roupaSeq).stop;
	Pbindef(\bicaSeq).stop;

	Ndef(\pieceMixCortico).xset(\rumor, 0.08, \mar, 1.0, \verbMix, 0.5);

	Pbindef(\bronzeSeq,
		\instrument, \bronzeTorre,
		\out, ~synthBus,
		\dur, Pseq([4, 3, 5, 6], inf),
		\freq, Pseq([98, 110, 87.31, 98, 73.42], inf),
		\rel, Pwhite(5, 7, inf),
		\brilho, Pwhite(0.7, 1.3, inf),
		\amp, Pexprand(0.16, 0.22, inf),
		\pan, Pseq([-0.3, 0.3, 0, -0.2, 0.2], inf)
	).play;

	14.wait;

	// Encerramento gracioso apenas das camadas deste bloco
	Pbindef(\bronzeSeq).stop;
	Ndef(\safetyLimiter).clear(8);
	Ndef(\pieceMixCortico).clear(6);
	Ndef(\marCais).clear(5);
	Ndef(\corticoRumor).clear(4);
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 04 | MODE: GENERATE | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)

