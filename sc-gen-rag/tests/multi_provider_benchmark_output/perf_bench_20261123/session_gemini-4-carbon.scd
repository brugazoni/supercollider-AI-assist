// PERFORMANCE BENCHMARK: Gemini 4 Carbon (openrouter:google/gemini-4-carbon)
// Date: 2026-11-23T12:48:58.204544+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// --- ADD_INSTRUMENT 1: Sopro Glacial Harmônico (Vento da Eternidade & Céu de Chumbo) ---
Ndef(\soproGlacial, { |freq=110, cutoff=1200, rq=0.18, amp=0.14, pan=0.0, atk=1.8, rel=3.2, t_trig=1|
	var env, windNoise, drone, harmonics, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1.0, -2), t_trig, doneAction: 0);
	windNoise = PinkNoise.ar(0.4) + WhiteNoise.ar(0.15);
	harmonics = Mix.fill(5, { |i|
		var partial, mod;
		partial = (freq * (i + 1) * [1.0, 1.003]).clip(40, 14000);
		mod = LFNoise1.kr(0.08 + (i * 0.03)).range(0.7, 1.3);
		Resonz.ar(windNoise, (partial * mod).clip(60, 15000), (rq * 0.15).clip(0.005, 0.5)) * (6.0 / (i + 1))
	});
	drone = SinOsc.ar([freq * 0.5, (freq * 0.502)], 0, 0.22) + RLPF.ar(Saw.ar([freq, freq * 1.005], 0.08), cutoff.clip(120, 8000), rq.clip(0.08, 0.9));
	sig = (harmonics + (drone * (0.6 + (env * 0.4)))) * amp;
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) };
}).fadeTime_(4).play;

Pbindef(\soproGlacialSeq,
	\dur, Pseq([4.5, 3.5, 5.0, 4.0], inf),
	\freq, Pseq([110, 130.81, 98.0, 146.83, 123.47, 110], inf),
	\cutoff, Pseq([900, 1450, 720, 1850, 1100], inf),
	\rq, Pwhite(0.12, 0.28, inf),
	\atk, Pwhite(1.2, 2.5, inf),
	\rel, Pwhite(2.8, 4.5, inf),
	\amp, Pwhite(0.11, 0.16, inf),
	\pan, Pwhite(-0.3, 0.3, inf),
	\t_trig, 1
);
Ndef(\soproGlacial)[1] = \set -> Pbindef(\soproGlacialSeq);

Ndef(\soproGlacial)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.75, 0.9, 0.35);
};
Ndef(\soproGlacial).set(\wet10, 0.55);

// --- ADD_INSTRUMENT 2: Cascos no Espelho Congelado (Estalidos Granulares que Aceleram e Dissolvem) ---
Ndef(\cascosGelo, { |freq=1800, cutoff=4200, rq=0.22, amp=0.16, pan=0.0, atk=0.002, rel=0.18, density=14, t_trig=1|
	var env, dustTrig, grainEnv, crackle, subHoof, crystalClick, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1.0, -5), t_trig, doneAction: 0);
	dustTrig = Dust.ar(density.clip(1, 65));
	grainEnv = Decay2.ar(dustTrig, 0.0008, 0.028);
	crystalClick = BPF.ar(WhiteNoise.ar(1.4), (TRand.ar(0.6, 2.2, dustTrig) * freq).clip(300, 16000), rq.clip(0.06, 0.8)) * grainEnv;
	crackle = Ringz.ar(K2A.ar(t_trig) * 0.25 + (dustTrig * 0.15), [freq, freq * 1.414, freq * 2.73].clip(200, 15000), [0.06, 0.04, 0.09]).sum * 0.25;
	subHoof = SinOsc.ar(EnvGen.kr(Env([130, 46, 34], [0.015, 0.09], -4), t_trig, doneAction: 0)) * EnvGen.kr(Env.perc(0.002, 0.11), t_trig, doneAction: 0) * 0.55;
	sig = RHPF.ar(crystalClick + crackle, (cutoff * 0.35).clip(150, 12000), 0.4) + subHoof;
	sig = (sig * (0.45 + (env * 0.85))).tanh;
	Pan2.ar(sig, pan, amp);
}).fadeTime_(2.5).play;

Pbindef(\cascosGeloSeq,
	\dur, Pseq([
		0.55, 0.45, 0.35, 0.25, 0.18, 0.14, 0.11, 0.09, 0.08, 0.08, 0.12, 0.28, 0.75,
		0.38, 0.19, 0.19, 0.12, 0.12, 0.09, 0.07, 0.07, 0.15, 0.95
	], inf),
	\freq, Pseq([1450, 1920, 2350, 2800, 3100, 3650, 4100, 2600, 1750, 1200], inf),
	\cutoff, Pseq([2800, 3600, 4800, 6200, 7500, 5200, 3100], inf),
	\rq, Pwhite(0.09, 0.26, inf),
	\density, Pseq([6, 10, 16, 26, 38, 52, 44, 22, 9, 4], inf),
	\atk, 0.001,
	\rel, Pseq([0.28, 0.22, 0.16, 0.12, 0.09, 0.08, 0.14, 0.45], inf),
	\amp, Pseq([0.13, 0.15, 0.17, 0.19, 0.21, 0.18, 0.14, 0.10], inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\t_trig, 1
);
Ndef(\cascosGelo)[1] = \set -> Pbindef(\cascosGeloSeq);

Ndef(\cascosGelo)[10] = \filter -> { |in|
	var delayed;
	delayed = CombL.ar(in, 0.4, [0.17, 0.23], 1.6) * 0.45;
	FreeVerb2.ar(in[0] + delayed[0], in[1] + delayed[1], 0.55, 0.82, 0.25);
};
Ndef(\cascosGelo).set(\wet10, 0.42);

// --- ADD_INSTRUMENT 3: Lâminas de Gelo num Cristal Instável (Raspagem Metálica Inarmônica) ---
Ndef(\laminasCristal, { |freq=1320, cutoff=5800, rq=0.12, amp=0.11, pan=0.0, atk=0.35, rel=1.6, scrape=0.5, t_trig=1|
	var env, exciter, detune, modes, fmGlass, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1.0, -3), t_trig, doneAction: 0);
	detune = LFNoise2.kr(2.8).range(0.975, 1.028);
	exciter = BPF.ar(PinkNoise.ar(0.8) + Crackle.ar(1.75, 0.25), (cutoff * LFNoise1.kr(1.7).range(0.6, 1.3)).clip(400, 15000), rq.clip(0.06, 0.6));
	modes = DynKlank.ar(
		Ref([
			([1.0, 1.52, 2.37, 3.19, 4.61] * freq * detune).clip(150, 16000),
			[0.35, 0.28, 0.20, 0.14, 0.09],
			[0.5, 0.38, 0.29, 0.22, 0.15]
		]),
		exciter * 0.14
	);
	fmGlass = SinOsc.ar(
		(freq * detune * 2.0) + (SinOsc.ar(freq * 2.718) * freq * scrape * env * 1.8),
		0,
		0.14
	);
	sig = LeakDC.ar((modes + fmGlass) * env);
	sig = HPF.ar(sig, 280);
	Pan2.ar(sig.tanh, pan, amp);
}).fadeTime_(3).play;

Pbindef(\laminasCristalSeq,
	\dur, Pseq([1.75, 1.25, 2.25, 0.85, 1.9, 2.6], inf),
	\freq, Pseq([1174.66, 1567.98, 1396.91, 1975.53, 1046.50, 1760.0], inf),
	\cutoff, Pwhite(3400, 8800, inf),
	\rq, Pwhite(0.07, 0.19, inf),
	\scrape, Pwhite(0.25, 0.95, inf),
	\atk, Pwhite(0.15, 0.65, inf),
	\rel, Pwhite(1.1, 2.4, inf),
	\amp, Pwhite(0.08, 0.13, inf),
	\pan, Pseq([-0.6, 0.55, -0.35, 0.7, 0.15, -0.5], inf),
	\t_trig, 1
);
Ndef(\laminasCristal)[1] = \set -> Pbindef(\laminasCristalSeq);

Ndef(\laminasCristal)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.68, 0.88, 0.22);
};
Ndef(\laminasCristal).set(\wet10, 0.48);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// Shared Audio Routing Bus (Idempotent)
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// 1. SynthDef: Batedor de Roupa & Marrão de Aço (morphing wood/soap slap to steel-on-granite strike)
SynthDef(\corticoPerc, { |out=0, freq=220, amp=0.14, pan=0, atk=0.003, rel=0.35, steel=0.1, splash=0.5|
	var env, woodBody, splashSig, steelRing, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);

	// Wet cloth slap against stone washbasin
	woodBody = BPF.ar(PinkNoise.ar(1.4) + SinOsc.ar(freq * [1.0, 1.48], 0, 0.5).sum, (freq * 1.6).clip(80, 5000), 0.28) * 1.8;
	splashSig = RHPF.ar(WhiteNoise.ar(splash * 0.45), (freq * 6.5).clip(600, 14000), 0.35) * EnvGen.ar(Env.perc(0.002, (rel * 0.45).max(0.04)));

	// Steel sledgehammer ("marrão de aço") ringing against live granite
	steelRing = DynKlank.ar(
		Ref([
			([1.0, 2.76, 4.13, 5.89, 7.42] * freq * 3.2).clip(200, 17500),
			[0.35, 0.28, 0.20, 0.14, 0.09],
			[0.35, 0.28, 0.22, 0.18, 0.12]
		]),
		Impulse.ar(0) * 0.35 + (WhiteNoise.ar(0.08) * EnvGen.ar(Env.perc(0.001, 0.015)))
	);

	sig = ((woodBody + splashSig) * (1.0 - (steel * 0.65))) + (steelRing * steel * 1.15);
	sig = LeakDC.ar(sig).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 2. SynthDef: Estrondo Surdo da Pedreira (muffled dynamite blast & falling stone rubble)
SynthDef(\pedreiraBlast, { |out=0, freq=46, amp=0.22, pan=0, atk=0.02, rel=2.6, grit=0.45|
	var env, dropFreq, subBoom, rumble, debris, sig;
	env = EnvGen.ar(Env([0, 1, 0.45, 0], [atk, rel * 0.35, rel * 0.65], [-2, -3, -4]), doneAction: 2);
	dropFreq = XLine.kr((freq * 2.2).clip(45, 400), freq.clip(28, 120), 0.22);

	subBoom = SinOsc.ar(dropFreq, 0, 0.75) + SinOsc.ar(dropFreq * 1.5, 0, 0.3);
	rumble = LPF.ar(BrownNoise.ar(0.95), (freq * 4.2).clip(70, 900));
	debris = BPF.ar(Dust2.ar(85) * grit, (freq * 18).clip(400, 6500), 0.35) * 2.4;

	sig = ((subBoom + rumble) * 0.8 + debris).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 3. SynthDef: Sino de Bronze na Torre Escura (crepuscular harbor bell spiraling down wet stone)
SynthDef(\portoBronze, { |out=0, freq=196, amp=0.16, pan=0, atk=0.008, rel=4.2, rust=0.25|
	var env, mod, partials, spiralMod, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -3.5), doneAction: 2);
	spiralMod = SinOsc.kr(0.85).range(0.994, 1.006);
	mod = SinOsc.ar(freq * 2.41) * (freq * rust * 1.4 * EnvGen.ar(Env.perc(0.002, rel * 0.3)));

	partials = Mix([
		SinOsc.ar((freq * 0.5) + (mod * 0.25), 0, 0.38),
		SinOsc.ar((freq * spiralMod) + mod, 0, 0.48),
		SinOsc.ar(freq * 1.189, 0, 0.28) * EnvGen.ar(Env.perc(0.005, rel * 0.75)),
		SinOsc.ar(freq * 2.003 * spiralMod, 0, 0.22) * EnvGen.ar(Env.perc(0.003, rel * 0.55)),
		SinOsc.ar(freq * 3.018, 0, 0.11) * EnvGen.ar(Env.perc(0.002, rel * 0.35)),
		SinOsc.ar(freq * 4.24, 0, 0.07) * EnvGen.ar(Env.perc(0.001, rel * 0.2))
	]);

	sig = LPF.ar(partials, (freq * 9.5).clip(350, 11000));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Continuous Texture 1: Bicas d'Água & Rumor Quente da Manhã Carioca
Ndef(\corticoBicas, { |amp=0.12, flowCut=1650, murmur=0.35, warmth=1.0|
	var droplets, stream, voices, f1, f2, sig;
	droplets = BPF.ar(
		Dust2.ar(26) + (Crackle.ar(1.72, 0.18)),
		LFNoise0.kr(9).exprange(480, 3400).clip(120, 15000),
		0.14
	) * 1.9;
	stream = RLPF.ar(PinkNoise.ar(0.24), (flowCut * LFNoise1.kr(0.35).range(0.7, 1.35)).clip(180, 12000), 0.38);

	// Warm morning courtyard chatter / street vendor calls ("pregões") via drifting formant bands
	f1 = LFNoise1.kr(0.55).exprange(320, 780).clip(150, 4000);
	f2 = (f1 * LFNoise1.kr(0.42).range(1.9, 3.1)).clip(450, 7500);
	voices = Saw.ar([130.81, 164.81, 196.0] * LFNoise1.kr(0.25).range(0.98, 1.02), 0.12).sum;
	voices = (BPF.ar(voices, f1, 0.18) * 2.6) + (BPF.ar(voices, f2, 0.22) * 1.7);
	voices = voices * murmur * LFNoise1.kr(1.4).range(0.25, 1.0);

	sig = Splay.ar([droplets + stream, DelayC.ar(stream, 0.05, 0.023) + (voices * warmth)], 0.65);
	LeakDC.ar(sig) * amp;
});

// Continuous Texture 2: Crepúsculo Portuário (garoa fina, lanternas oscilantes, mar de conchas e ferrugem)
Ndef(\caisNoturno, { |amp=0.0, tideRate=0.09, rustTone=0.3, drizzle=0.25|
	var tide, seaWall, shells, lanternSway, ironCreak, garoa, sig;
	tide = SinOsc.kr(tideRate, (0 - 0.5)).range(0.25, 1.0);
	lanternSway = SinOsc.kr(0.19).range(0.985, 1.015);

	// Sea chewing against stone seawall
	seaWall = LPF.ar(BrownNoise.ar(0.42) + PinkNoise.ar(0.22), (240 + (tide * 680)).clip(80, 4500)) * tide;

	// Broken shells scraping in the undertow
	shells = RHPF.ar(
		Latch.ar(WhiteNoise.ar(0.18), Impulse.ar(LFNoise1.kr(0.5).range(1800, 4800))),
		2400,
		0.28
	) * (tide * tide) * 0.45;

	// Rusty mooring chains & yellow harbor lantern drone (D Dorian / Phrygian twilight)
	ironCreak = SinOscFB.ar([73.42, 110.0, 146.83] * lanternSway, rustTone.clip(0.05, 0.95), 0.11).sum;
	ironCreak = RLPF.ar(ironCreak, (520 * LFNoise1.kr(0.18).range(0.65, 1.5)).clip(120, 4000), 0.25);

	// Fine drizzle ("garoa fina")
	garoa = BPF.ar(WhiteNoise.ar(drizzle * 0.12) + Dust.ar(38, drizzle * 0.25), 5200, 0.45);

	sig = [
		seaWall + (ironCreak * 0.7) + shells + garoa,
		DelayC.ar(seaWall, 0.08, SinOsc.kr(0.08).range(0.015, 0.055)) + (ironCreak * 0.7) + (shells * 0.85) + garoa
	];
	LeakDC.ar(sig) * amp;
});

// Master Submix & Safety Limiter for this piece
Ndef(\pieceMix_corticoPorto, { |wetRev=0.28, revTime=2.4, damp=0.45|
	var dryVoices, texBicas, texCais, mix, verb, outSig;
	dryVoices = In.ar(~synthBus, 2);
	texBicas = Ndef.ar(\corticoBicas, 2);
	texCais = Ndef.ar(\caisNoturno, 2);

	mix = dryVoices + texBicas + texCais;
	verb = GVerb.ar(Mix(mix) * 0.35, 68, revTime.clip(0.8, 6.0), damp.clip(0.1, 0.9), 0.5, 15, 0, 0.45, 0.32);
	outSig = (mix * (1.0 - (wetRev * 0.35))) + (verb * wetRev);
	Limiter.ar(LeakDC.ar(outSig), 0.85);
}).play;

// Self-Completing Narrative Score (~32 seconds across 3 contrasting dramatic acts)
Tdef(\masterScore, {
	var rootFreq;
	rootFreq = 146.83; // D3 anchor (harmonizes with existing A/D crystalline layers)

	s.sync;

	Ndef(\corticoBicas).fadeTime = 3.0;
	Ndef(\caisNoturno).fadeTime = 4.0;
	Ndef(\pieceMix_corticoPorto).fadeTime = 2.5;

	// === ACT I (0s - 10s): Despertar Líquido do Cortiço (spouts, stone basins, soapy clothes rhythm, warm voices) ===
	Ndef(\corticoBicas).xset(\amp, 0.13, \flowCut, 1850, \murmur, 0.42, \warmth, 1.1);
	Ndef(\caisNoturno).xset(\amp, 0.0);
	Ndef(\pieceMix_corticoPorto).xset(\wetRev, 0.24, \revTime, 1.8, \damp, 0.52);

	Pbindef(\corticoRoupaSeq,
		\instrument, \corticoPerc,
		\out, ~synthBus,
		\dur, Pseq([0.375, 0.375, 0.25, 0.5, 0.25, 0.25], inf),
		\freq, Pseq([196.0, 220.0, 293.66, 164.81, 246.94, 220.0], inf),
		\steel, Pwhite(0.04, 0.14, inf),
		\splash, Pwhite(0.45, 0.85, inf),
		\atk, 0.004,
		\rel, Pseq([0.28, 0.22, 0.18, 0.38, 0.16, 0.24], inf),
		\amp, Pseq([0.15, 0.11, 0.12, 0.16, 0.10, 0.13], inf),
		\pan, Pseq([-0.45, 0.35, -0.2, 0.5, -0.35, 0.25], inf)
	).play;

	9.5.wait;

	// === ACT II (9.5s - 20.5s): Clímax Polirrítmico da Pedreira (dynamite blasts, steel sledges on granite, rising hubbub) ===
	Ndef(\corticoBicas).xset(\amp, 0.15, \flowCut, 2600, \murmur, 0.78, \warmth, 1.35);
	Ndef(\pieceMix_corticoPorto).xset(\wetRev, 0.34, \revTime, 2.8, \damp, 0.38);

	// Morph washboard rhythm into sharp polyrhythmic steel sledgehammers ("marrões de aço")
	Pbindef(\corticoRoupaSeq,
		\dur, Pseq([0.25, 0.25, 0.375, 0.125, 0.25, 0.375, 0.25, 0.125], inf),
		\freq, Pseq([329.63, 440.0, 392.0, 587.33, 293.66, 523.25, 440.0, 659.25], inf),
		\steel, Pwhite(0.72, 0.98, inf),
		\splash, 0.15,
		\atk, 0.001,
		\rel, Pwhite(0.22, 0.48, inf),
		\amp, Pexprand(0.11, 0.17, inf),
		\pan, Pwhite(-0.75, 0.75, inf)
	);

	// Deep quarry dynamite charges ("estrondo surdo das cargas de dinamite")
	Pbindef(\pedreiraDinamiteSeq,
		\instrument, \pedreiraBlast,
		\out, ~synthBus,
		\dur, Pseq([2.75, 3.25, 2.5, 3.0], inf),
		\freq, Pseq([43.65, 36.71, 49.0, 41.2], inf),
		\grit, Pwhite(0.45, 0.8, inf),
		\atk, 0.018,
		\rel, Pseq([2.4, 2.9, 2.2, 3.1], inf),
		\amp, Pseq([0.21, 0.23, 0.19, 0.22], inf),
		\pan, Pseq([-0.3, 0.35, -0.15, 0.25], inf)
	).play;

	11.0.wait;

	// === ACT III (20.5s - 32.5s): Transição Dramática para o Crepúsculo Portuário (dark bronze tower, wet stone spirals, harbor sea) ===
	Pbindef(\pedreiraDinamiteSeq).stop;
	Pbindef(\corticoRoupaSeq).stop;

	// Dissolve morning courtyard into misty harbor night
	Ndef(\corticoBicas).xset(\amp, 0.02, \flowCut, 620, \murmur, 0.05);
	Ndef(\caisNoturno).xset(\amp, 0.15, \tideRate, 0.085, \rustTone, 0.42, \drizzle, 0.38);
	Ndef(\pieceMix_corticoPorto).xset(\wetRev, 0.52, \revTime, 4.4, \damp, 0.32);

	// Bronze tower bell & spiraling iron echoes descending wet cobblestones
	Pbindef(\portoSinosSeq,
		\instrument, \portoBronze,
		\out, ~synthBus,
		\dur, Pseq([2.2, 1.8, 0.65, 0.65, 2.7, 3.2], inf),
		\freq, Pseq([146.83, 110.0, 220.0, 196.0, 130.81, 98.0], inf),
		\rust, Pseq([0.28, 0.35, 0.18, 0.22, 0.42, 0.32], inf),
		\atk, 0.008,
		\rel, Pseq([4.2, 3.8, 2.1, 2.4, 4.8, 5.5], inf),
		\amp, Pseq([0.17, 0.15, 0.10, 0.09, 0.16, 0.18], inf),
		\pan, Pseq([0.0, -0.45, 0.55, -0.55, 0.3, 0.0], inf)
	).play;

	11.5.wait;

	// Graceful Epilogue Cleanup: stop & clear ONLY the patterns and Ndefs created in this block
	Pbindef(\portoSinosSeq).stop;
	Pbindef(\portoSinosSeq).clear;
	Pbindef(\corticoRoupaSeq).clear;
	Pbindef(\pedreiraDinamiteSeq).clear;

	Ndef(\corticoBicas).clear(5);
	Ndef(\caisNoturno).clear(6);
	6.5.wait;
	Ndef(\pieceMix_corticoPorto).clear(4);
	Tdef(\masterScore).clear;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 03 | MODE: DESIGN | STATUS: FIXED
(
// ============================================================================
// CAATINGA & TROVOADA SERTANEJA — Multitimbral MIDI & Paginated GUI Synth
// Zone 1: Corda Ressecada (Parched snapping mandacaru/viola string under tension)
// Zone 2: Miragem do Mormaço (Shimmering thermal mirage controlled by Mod/Touch/Vel)
// Action + Low Trigger (< MIDI 36): Trovoada Seca (Explosive dry sertão thunderclap)
// ============================================================================

~cc = (
    mod: 1,
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, tension1: 71,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, shimmer2: 76,
    thunderVol: 24, thunderGrit: 25,
    fxMix: 91, fxDecay: 92
);

MIDIClient.init;
~myInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~myUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~myInDevice = if(~scPreferredMidiUid.notNil) {
    MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid }
} ?? {
    if(~scPreferredMidiLabel.notNil and: { ~scPreferredMidiLabel.asString.size > 0 }) {
        var pref = ~scPreferredMidiLabel.asString.toLower;
        MIDIClient.sources.detect { |src|
            (src.device.asString ++ " " ++ src.name.asString).toLower.contains(pref)
        }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("loopmidi")
    }
} ?? {
    // Fallback 1: Arturia BeatStep Pro (skip secondary MIDIIN2 sysex port)
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("beatstep") and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
    }
} ?? {
    // Fallback 2: Any real external/hardware MIDI device (skip virtual/bridge/system ports)
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("bmt").not
            and: { label.contains("bome").not }
            and: { label.contains("midiin2").not }
            and: { label.contains("midiin 2").not }
            and: { label.contains("microsoft gs").not }
            and: { label.contains("wavetable").not }
            and: { label.contains("midi through").not }
            and: { label.contains("iac ").not }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        (src.device.asString ++ " " ++ src.name.asString).toLower.contains("midiin2").not
    }
} ?? {
    MIDIClient.sources.first
};
    };
    if(~myInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~myInDevice.isNil) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~myInDevice.isNil) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~myInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~myInDevice = MIDIClient.sources.first;
    };
    if(~myInDevice.notNil) {
        try { MIDIIn.connect(0, ~myInDevice); } { MIDIIn.connectAll; };
        ~myUid = ~myInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~myUid = nil;
    };
};

s.waitForBoot({
    var fireThunder;

    // Clean up only previous instances of THIS instrument if re-evaluated
    if(~caatingaWin.notNil) { defer { if(~caatingaWin.isClosed.not) { ~caatingaWin.close; } }; };
    if(~caatingaSynthGroup.notNil) { ~caatingaSynthGroup.free; };
    if(~caatingaFxGroup.notNil) { ~caatingaFxGroup.free; };

    ~ccVals = (
        vol1: 0.42, lpf1: 4200, hpf1: 85, pan1: -0.15, tension1: 0.55, min1: 36, max1: 84,
        vol2: 0.34, lpf2: 5600, hpf2: 180, pan2: 0.15, shimmer2: 0.48, touch: 0.0, min2: 48, max2: 96,
        thunderVol: 0.55, thunderGrit: 0.62,
        fxMix: 0.28, fxDecay: 2.8
    );

    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v|
        ~buses[k] = Bus.control(s, 1).set(v);
    };

    ~caatingaMasterBus = Bus.audio(s, 2);
    ~caatingaSynthGroup = Group.new(s);
    ~caatingaFxGroup = Group.after(~caatingaSynthGroup);
    ~caatingaSliders = IdentityDictionary.new;

    // Zone 1: Corda Ressecada (Parched crackling string + dry thorn wood body)
    SynthDef(\caatingaZone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.42, lpf=4200, hpf=85, pan=0.0, tension=0.55, touch=0.0|
        var env, exc, crackle, period, stringSig, woodBody, foldDrive, sig;
        env = EnvGen.kr(Env.adsr(0.003, 0.45, 0.28, 0.85, 1.0, -4), gate, doneAction: 2);
        crackle = Dust2.ar(18 + (tension * 65) + (vel * 35)) * 0.45;
        exc = (Decay2.ar(Impulse.ar(0), 0.0008, 0.018) * (WhiteNoise.ar(0.85) + PinkNoise.ar(0.5))) + (crackle * env * 0.32);
        period = freq.clip(32, 4200).reciprocal;
        stringSig = Pluck.ar(
            exc,
            Impulse.ar(0) + Dust.ar(2.5 + (tension * 9)),
            0.05,
            period * (1 + (LFNoise2.kr(5.5) * 0.0035 * (tension + touch))),
            (1.6 + (tension * 3.2)) * vel.linlin(0, 1, 0.7, 1.3),
            (0.38 - (tension * 0.24)).clip(0.06, 0.65)
        );
        woodBody = DynKlank.ar(
            Ref([[1.0, 2.34, 3.87], [0.55, 0.28, 0.14], [0.16, 0.09, 0.05]]),
            exc * 0.18,
            (freq * 0.5).clip(55, 1200)
        );
        foldDrive = 1.0 + (tension * 1.15) + (vel * 0.65) + (touch * 0.6);
        sig = ((stringSig + woodBody) * foldDrive).fold2(0.88) * 0.75;
        sig = RLPF.ar(sig, (lpf * vel.linlin(0, 1, 0.65, 1.35) * (1 + (touch * 0.5))).clip(40, 18000), (0.38 - (tension * 0.18)).clip(0.12, 0.9));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7);
        sig = LeakDC.ar(sig) * env * vel.linlin(0, 1, 0.35, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1.0, 1.0)));
    }).add;

    // Zone 2: Miragem do Mormaço (Undulating heat-haze shimmer & scorched gravel air)
    SynthDef(\caatingaZone2Voice, { |out=0, freq=440, gate=1, vel=0.7, vol=0.34, lpf=5600, hpf=180, pan=0.0, shimmer=0.48, touch=0.0|
        var env, heatMod, wobble, modOsc, carrier, airHaze, sig, dynCut;
        env = EnvGen.kr(Env.adsr(0.28, 0.6, 0.78, 1.9, 1.0, -3), gate, doneAction: 2);
        heatMod = (shimmer + (touch * 0.75) + (vel * 0.35)).clip(0.05, 1.8);
        wobble = SinOsc.kr(4.2 + (heatMod * 5.8), [0, 1.3]).range(1 - (0.008 * heatMod), 1 + (0.008 * heatMod));
        modOsc = SinOsc.ar(freq * 2.003 * wobble) * (freq * (0.25 + (heatMod * 1.45)));
        carrier = SinOsc.ar((freq * wobble) + modOsc) * 0.42;
        carrier = carrier + (VarSaw.ar(freq * [0.997, 1.004] * wobble, 0, SinOsc.kr(0.35).range(0.25, 0.75)) * 0.22);
        airHaze = BPF.ar(PinkNoise.ar(0.35), (freq * [2.0, 3.01] * wobble).clip(80, 16000), 0.09) * (2.6 * heatMod);
        sig = carrier + airHaze;
        dynCut = (lpf * (0.7 + (heatMod * 0.65)) * SinOsc.kr(1.8 + (heatMod * 3.2)).range(0.82, 1.22)).clip(40, 18000);
        sig = RLPF.ar(sig, dynCut, 0.32);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.75);
        sig = LeakDC.ar(sig).tanh * env * vel.linlin(0, 1, 0.35, 1.0) * vol;
        Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1.0, 1.0)) } { Pan2.ar(sig, pan.clip(-1.0, 1.0)) });
    }).add;

    // One-Shot Percussive Action: Trovoada Seca (Explosive Sertão Dry Thunderclap)
    SynthDef(\caatingaDryThunder, { |out=0, amp=0.55, grit=0.62, pan=0.0|
        var crackEnv, rumbleEnv, tailEnv, lightningSnap, gravelCrack, subBoom, horizonRoll, sig;
        crackEnv = EnvGen.ar(Env.perc(0.0008, 0.085, 1.0, -6));
        rumbleEnv = EnvGen.ar(Env([0, 1, 0.48, 0.18, 0], [0.008, 0.28, 0.95, 2.3], [-3, -4, -3, -5]), doneAction: 2);
        tailEnv = EnvGen.ar(Env.perc(0.03, 2.8, 1.0, -4));

        lightningSnap = HPF.ar(WhiteNoise.ar(1.2), 1400) * crackEnv;
        lightningSnap = Latch.ar(lightningSnap, Impulse.ar(5500 + (grit * 6500))) * (0.7 + (grit * 0.6));

        gravelCrack = BPF.ar(PinkNoise.ar(1.4) + Dust2.ar(220) * 0.8, LFNoise1.kr(18).range(280, 1900), 0.35) * EnvGen.ar(Env.perc(0.002, 0.38, 1, -5));

        subBoom = SinOsc.ar(XLine.kr(135, 34, 0.24)) * EnvGen.ar(Env.perc(0.003, 0.65, 1, -4)) * 0.95;
        horizonRoll = LPF.ar(BrownNoise.ar(0.95) * LFNoise1.kr(11 + (grit * 14)).range(0.25, 1.0), LFNoise2.kr(4).range(110, 460)) * rumbleEnv;

        sig = ((lightningSnap * 0.75) + (gravelCrack * (0.5 + grit)) + subBoom + (horizonRoll * 0.9));
        sig = (sig * (1.2 + (grit * 1.3))).tanh * 0.72;
        sig = [sig, DelayC.ar(sig, 0.05, 0.019) * tailEnv + (sig * 0.65)];
        sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1.0, 1.0), amp) } { Pan2.ar(sig, pan.clip(-1.0, 1.0), amp) };
        Out.ar(out, LeakDC.ar(sig));
    }).add;

    // Master FX: Arid Canyon Echo + Horizon Air Reverb + Safety Limiter
    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=2.8|
        var dry, slap, verb, mixAmt, sig;
        dry = In.ar(inBus, 2);
        mixAmt = fxMix.clip(0.0, 1.0);
        slap = CombC.ar(HPF.ar(dry, 160), 0.5, [0.19, 0.27], fxDecay.clip(0.3, 8.0) * 0.65) * 0.38;
        verb = FreeVerb2.ar(dry[0] + slap[0], dry[1] + slap[1], 1.0, (fxDecay / 6.0).clip(0.2, 0.94), 0.38);
        sig = XFade2.ar(dry, verb, (mixAmt * 2.0) - 1.0);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.88));
    }).add;

    s.sync;

    ~masterFx = Synth.tail(~caatingaFxGroup, \designMasterFx, [
        \inBus, ~caatingaMasterBus.index,
        \out, 0,
        \fxMix, ~buses[\fxMix].asMap,
        \fxDecay, ~buses[\fxDecay].asMap
    ]);

    ~notes = Array.fill(2, { Array.newClear(128) });

    fireThunder = { |velScale=1.0, panPos=0.0|
        Synth.head(~caatingaSynthGroup, \caatingaDryThunder, [
            \out, ~caatingaMasterBus.index,
            \amp, (~ccVals[\thunderVol] * velScale).clip(0.05, 0.95),
            \grit, ~buses[\thunderGrit].asMap,
            \pan, panPos
        ]);
    };
    ~triggerTrovoada = fireThunder;

    // Polyphonic MIDI NoteOn (Sub-36 notes trigger dry thunder; split/layered zones above)
    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var normVel;
        normVel = (vel / 127.0).clip(0.05, 1.0);

        if(num < 36) {
            fireThunder.value(normVel, rrand(-0.35, 0.35));
        };

        if(num >= ~ccVals[\min1] and: { num <= ~ccVals[\max1] }) {
            if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); };
            ~notes[0][num] = Synth.head(~caatingaSynthGroup, \caatingaZone1Voice, [
                \out, ~caatingaMasterBus.index,
                \freq, num.midicps,
                \vel, normVel,
                \gate, 1,
                \vol, ~buses[\vol1].asMap,
                \lpf, ~buses[\lpf1].asMap,
                \hpf, ~buses[\hpf1].asMap,
                \pan, ~buses[\pan1].asMap,
                \tension, ~buses[\tension1].asMap,
                \touch, ~buses[\touch].asMap
            ]);
        };

        if(num >= ~ccVals[\min2] and: { num <= ~ccVals[\max2] }) {
            if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); };
            ~notes[1][num] = Synth.head(~caatingaSynthGroup, \caatingaZone2Voice, [
                \out, ~caatingaMasterBus.index,
                \freq, num.midicps,
                \vel, normVel,
                \gate, 1,
                \vol, ~buses[\vol2].asMap,
                \lpf, ~buses[\lpf2].asMap,
                \hpf, ~buses[\hpf2].asMap,
                \pan, ~buses[\pan2].asMap,
                \shimmer, ~buses[\shimmer2].asMap,
                \touch, ~buses[\touch].asMap
            ]);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~notes[z][num].notNil) {
                ~notes[z][num].set(\gate, 0);
                ~notes[z][num] = nil;
            };
        };
    }, srcID: ~myUid);

    // Channel Aftertouch -> Thermal Mirage & Tension Modulation
    MIDIdef.touch(\designAftertouch, { |val, chan, src|
        var norm;
        norm = (val / 127.0).clip(0.0, 1.0);
        ~ccVals[\touch] = norm;
        ~buses[\touch].set(norm);
        defer {
            if(~caatingaSliders[\touch].notNil) {
                ~caatingaSliders[\touch].value = norm;
            };
        };
    }, srcID: ~myUid);

    // MIDI CC Mapping (Mod Wheel CC1 -> Shimmer2, plus full Zone/FX controls)
    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        var norm, mappedVal, targetKey;
        norm = (val / 127.0).clip(0.0, 1.0);
        targetKey = nil;
        mappedVal = norm;

        case
        { ccNum == ~cc[\mod] or: { ccNum == ~cc[\shimmer2] } } {
            targetKey = \shimmer2; mappedVal = norm;
        }
        { ccNum == ~cc[\vol1] } { targetKey = \vol1; mappedVal = norm * 0.85; }
        { ccNum == ~cc[\lpf1] } { targetKey = \lpf1; mappedVal = norm.linexp(0, 1, 180, 14000); }
        { ccNum == ~cc[\hpf1] } { targetKey = \hpf1; mappedVal = norm.linexp(0, 1, 40, 1800); }
        { ccNum == ~cc[\pan1] } { targetKey = \pan1; mappedVal = norm.linlin(0, 1, -1.0, 1.0); }
        { ccNum == ~cc[\tension1] } { targetKey = \tension1; mappedVal = norm; }
        { ccNum == ~cc[\vol2] } { targetKey = \vol2; mappedVal = norm * 0.85; }
        { ccNum == ~cc[\lpf2] } { targetKey = \lpf2; mappedVal = norm.linexp(0, 1, 220, 16000); }
        { ccNum == ~cc[\hpf2] } { targetKey = \hpf2; mappedVal = norm.linexp(0, 1, 60, 2400); }
        { ccNum == ~cc[\pan2] } { targetKey = \pan2; mappedVal = norm.linlin(0, 1, -1.0, 1.0); }
        { ccNum == ~cc[\thunderVol] } { targetKey = \thunderVol; mappedVal = norm * 0.95; }
        { ccNum == ~cc[\thunderGrit] } { targetKey = \thunderGrit; mappedVal = norm; }
        { ccNum == ~cc[\fxMix] } { targetKey = \fxMix; mappedVal = norm; }
        { ccNum == ~cc[\fxDecay] } { targetKey = \fxDecay; mappedVal = norm.linlin(0, 1, 0.4, 6.0); };

        if(targetKey.notNil) {
            ~ccVals[targetKey] = mappedVal;
            ~buses[targetKey].set(mappedVal);
            defer {
                if(~caatingaSliders[targetKey].notNil) {
                    ~caatingaSliders[targetKey].value = norm;
                };
            };
        };
    }, srcID: ~myUid);

    // Paginated Tactile Qt GUI
    defer {
        var bgCol, panelCol, accentCol, textCol, mutedCol, tabBtns, pages, showPage, makeRow, padNotes;

        bgCol = Color.fromHexString("#1A1A24");
        panelCol = Color.fromHexString("#24222E");
        accentCol = Color.fromHexString("#D97A2B");
        textCol = Color.fromHexString("#F2E8DC");
        mutedCol = Color.fromHexString("#9E948A");

        ~mainWin = Window("Caatinga & Trovoada Sertaneja — Live MIDI Synth", Rect(90, 90, 660, 410)).front;
        ~caatingaWin = ~mainWin;
        ~mainWin.background = bgCol;

        StaticText(~mainWin, Rect(18, 10, 430, 24))
            .string_("SOL A PINO // CAATINGA & TROVOADA SERTANEJA")
            .font_(Font("Sans", 13, true))
            .stringColor_(accentCol);

        StaticText(~mainWin, Rect(450, 12, 192, 20))
            .string_(if(~myInDevice.notNil) { "MIDI: " ++ (~myInDevice.name ? "Connected") } { "MIDI: Omni / Tactile Ready" })
            .align_(\right)
            .font_(Font("Sans", 9))
            .stringColor_(mutedCol);

        pages = Array.newClear(3);
        tabBtns = Array.newClear(3);

        ["1. Corda Ressecada", "2. Miragem do Mormaço", "3. Trovoada & Espaço"].do { |label, idx|
            tabBtns[idx] = Button(~mainWin, Rect(18 + (idx * 208), 40, 200, 28))
                .states_([
                    [label, mutedCol, panelCol],
                    [label, Color.fromHexString("#1A1A24"), accentCol]
                ])
                .font_(Font("Sans", 10, true))
                .action_({
                    showPage.value(idx);
                });

            pages[idx] = CompositeView(~mainWin, Rect(18, 76, 624, 252))
                .background_(panelCol)
                .visible_(idx == 0);
        };

        showPage = { |activeIdx|
            3.do { |i|
                pages[i].visible = (i == activeIdx);
                tabBtns[i].value = if(i == activeIdx) { 1 } { 0 };
            };
        };

        makeRow = { |parent, yPos, labelStr, key, minVal, maxVal, isExp=false|
            var valText, slider, initNorm;
            StaticText(parent, Rect(18, yPos, 175, 24))
                .string_(labelStr)
                .font_(Font("Sans", 10))
                .stringColor_(textCol);

            valText = StaticText(parent, Rect(520, yPos, 86, 24))
                .string_(~ccVals[key].round(0.01).asString)
                .align_(\right)
                .font_(Font("Monospace", 10))
                .stringColor_(accentCol);

            initNorm = if(isExp) {
                ~ccVals[key].explin(minVal, maxVal, 0.0, 1.0)
            } {
                ~ccVals[key].linlin(minVal, maxVal, 0.0, 1.0)
            };

            slider = Slider(parent, Rect(200, yPos + 2, 310, 20))
                .orientation_(\horizontal)
                .background_(Color.fromHexString("#15141C"))
                .knobColor_(accentCol)
                .value_(initNorm.clip(0.0, 1.0))
                .action_({ |sl|
                    var mapped;
                    mapped = if(isExp) {
                        sl.value.linexp(0.0, 1.0, minVal, maxVal)
                    } {
                        sl.value.linlin(0.0, 1.0, minVal, maxVal)
                    };
                    ~ccVals[key] = mapped;
                    ~buses[key].set(mapped);
                    valText.string = mapped.round(0.01).asString;
                });

            ~caatingaSliders[key] = slider;
        };

        // Page 1: Zone 1 — Corda Ressecada (Parched Tension String)
        makeRow.value(pages[0], 18, "Volume (CC 7)", \vol1, 0.0, 0.85, false);
        makeRow.value(pages[0], 60, "Tensão Estaladiça (CC 71)", \tension1, 0.0, 1.0, false);
        makeRow.value(pages[0], 102, "Corte de Brilho Seco (CC 74)", \lpf1, 180, 14000, true);
        makeRow.value(pages[0], 144, "Filtro Grave / Corpo (CC 75)", \hpf1, 40, 1800, true);
        makeRow.value(pages[0], 186, "Panorama (CC 10)", \pan1, -1.0, 1.0, false);

        // Page 2: Zone 2 — Miragem do Mormaço (Thermal Shimmer)
        makeRow.value(pages[1], 18, "Volume Mormaço (CC 20)", \vol2, 0.0, 0.85, false);
        makeRow.value(pages[1], 60, "Ondulação Térmica (Mod CC 1)", \shimmer2, 0.0, 1.0, false);
        makeRow.value(pages[1], 102, "Aftertouch / Pressão", \touch, 0.0, 1.0, false);
        makeRow.value(pages[1], 144, "Abertura Solar LPF (CC 21)", \lpf2, 220, 16000, true);
        makeRow.value(pages[1], 186, "Panorama (CC 23)", \pan2, -1.0, 1.0, false);

        // Page 3: Trovoada Sertaneja & Horizon Master FX
        makeRow.value(pages[2], 16, "Força do Trovão (CC 24)", \thunderVol, 0.05, 0.95, false);
        makeRow.value(pages[2], 54, "Raspagem / Cascalho (CC 25)", \thunderGrit, 0.0, 1.0, false);
        makeRow.value(pages[2], 92, "Eco do Sertão Mix (CC 91)", \fxMix, 0.0, 1.0, false);
        makeRow.value(pages[2], 130, "Horizonte / Decay (CC 92)", \fxDecay, 0.4, 6.0, false);

        Button(pages[2], Rect(18, 174, 588, 58))
            .states_([["⚡ DISPARAR TROVOADA SECA SERTANEJA (ou Notas MIDI < C2) ⚡", Color.fromHexString("#1A1A24"), Color.fromHexString("#E89B3C")]])
            .font_(Font("Sans", 12, true))
            .action_({
                fireThunder.value(1.0, rrand(-0.25, 0.25));
            });

        // Bottom Live Improvisation Bar (Nordestino Mixolydian/b7 Audition Pads + Quick Thunder)
        padNotes = [50, 54, 57, 59, 60, 62, 64, 67]; // D Mixolydian Sertão voicings
        padNotes.do { |midiNote, pIdx|
            Button(~mainWin, Rect(18 + (pIdx * 58), 338, 54, 54))
                .states_([
                    ["Nota\n" ++ midiNote.asString, textCol, panelCol],
                    ["Tocando\n" ++ midiNote.asString, bgCol, accentCol]
                ])
                .font_(Font("Sans", 9, true))
                .mouseDownAction_({ |btn|
                    btn.value = 1;
                    MIDIdef(\designNoteOn).func.value(104, midiNote, 0, ~myUid);
                })
                .mouseUpAction_({ |btn|
                    btn.value = 0;
                    MIDIdef(\designNoteOff).func.value(0, midiNote, 0, ~myUid);
                });
        };

        Button(~mainWin, Rect(486, 338, 156, 54))
            .states_([["⚡ TROVÃO SECO\n(Disparo Ao Vivo)", Color.white, Color.fromHexString("#9E3B24")]])
            .font_(Font("Sans", 10, true))
            .action_({
                fireThunder.value(0.95, rrand(-0.3, 0.3));
            });

        showPage.value(0);
    };
});
)


// ROUND 04 | MODE: GENERATE | STATUS: FIXED
(
// Layer 1: \nevoasVeludosas — Subterranean deep resonance & veiled, velvety lunar mists ("vozes veladas, veludosas vozes")
Ndef(\nevoasVeludosas).fadeTime = 6.0;
Ndef(\nevoasVeludosas, { |freq=110, amp=0.14, pan=0.0, t_trig=1, vowel=0.45, detune=0.008, atk=2.2, rel=4.5, subAmp=0.5|
    var lagFreq, env, breathLfo, micro, sub, mist, f1, f2, f3, formants, sig;
    // VarLag's 3rd arg is curvature (number) and 4th arg is warp (\sin); passing \sin as 3rd arg caused EnvGen bad input error
    lagFreq = VarLag.kr(freq, 1.8, 0, \sin);
    env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
    breathLfo = LFNoise1.kr([0.11, 0.14]).range(0.75, 1.0);
    micro = [1 - detune, 1, 1 + (detune * 1.13), 1.503];

    // Subterranean lunar root
    sub = SinOsc.ar([lagFreq * 0.5, (lagFreq * 0.5) + 0.18]) * subAmp;

    // Velvety bowed strings / veiled choir body
    mist = Splay.ar(Saw.ar(lagFreq * micro) * 0.35 + SinOscFB.ar(lagFreq * [1.0, 2.004], 0.35, 0.25));
    f1 = LinExp.kr(vowel.clip(0.0, 1.0), 0.0, 1.0, 260, 680) * LFNoise1.kr(0.18).range(0.92, 1.08);
    f2 = LinExp.kr(vowel.clip(0.0, 1.0), 0.0, 1.0, 780, 1850) * LFNoise1.kr(0.23).range(0.92, 1.08);
    f3 = LinExp.kr(vowel.clip(0.0, 1.0), 0.0, 1.0, 2100, 3100);

    formants = (BPF.ar(mist, f1, 0.22) * 3.2) + (BPF.ar(mist, f2, 0.24) * 2.4) + (BPF.ar(PinkNoise.ar(0.12), f3, 0.18) * 1.8);
    sig = LPF.ar(sub + formants, 2800) * breathLfo * (0.35 + (env * 0.65));
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
    Limiter.ar(LeakDC.ar(sig), 0.85);
}).play;

Ndef(\nevoasVeludosas)[10] = \filter -> { |in|
    FreeVerb2.ar(in[0], in[1], 1.0, 0.92, 0.28);
};
Ndef(\nevoasVeludosas).set(\wet10, 0.52);

Pbindef(\nevoasVeludosasSeq,
    \dur, Pseq([4.5, 3.5, 5.0, 4.0, 6.0], inf),
    \freq, Pseq([110.0, 123.47, 146.83, 130.81, 164.81, 98.0], inf) * Pwhite(0.996, 1.004, inf),
    \vowel, Pwhite(0.15, 0.82, inf),
    \detune, Pwhite(0.005, 0.014, inf),
    \atk, Pwhite(1.8, 3.2, inf),
    \rel, Pwhite(3.8, 6.2, inf),
    \subAmp, Pwhite(0.42, 0.62, inf),
    \pan, Pwhite(-0.35, 0.35, inf),
    \amp, Pwhite(0.12, 0.16, inf),
    \t_trig, 1
);
Ndef(\nevoasVeludosas)[1] = \set -> Pbindef(\nevoasVeludosasSeq);

// Layer 2: \carrilhoesTuribulo — Translucent crystalline chimes & warm plucked violão harmonics ("Formas alvas, cristalinas... volúpias dos violões")
Ndef(\carrilhoesTuribulo).fadeTime = 5.0;
Ndef(\carrilhoesTuribulo, { |freq=659.25, amp=0.12, pan=0.0, t_trig=1, decay=3.4, shimmer=0.6, pluckMix=0.45|
    var trig, env, drift, exc, modes, chime, pluckExc, violao, sig;
    trig = K2A.ar(t_trig);
    env = EnvGen.kr(Env.perc(0.006, decay.clip(0.6, 6.0), 1, -4), t_trig, doneAction: 0);
    drift = LFNoise1.kr([0.21, 0.27]).range(0.996, 1.004);

    // Translucent incense & moonlight chimes with micro-beating partials
    exc = Decay2.ar(trig, 0.002, 0.035) * (PinkNoise.ar(0.18) + SinOsc.ar(freq * 2.0, 0, 0.25));
    modes = [1.0, 2.003, 2.996, 4.012, 5.43];
    chime = [
        DynKlank.ar(Ref([modes, [0.45, 0.28, 0.16, 0.1, 0.06], [1.0, 0.8, 0.65, 0.45, 0.3]]), exc, freq * drift[0], 0, decay),
        DynKlank.ar(Ref([modes * 1.002, [0.45, 0.28, 0.16, 0.1, 0.06], [1.0, 0.8, 0.65, 0.45, 0.3]]), exc, freq * drift[1], 0, decay)
    ] * 0.22;

    // Warm nylon-like harmonic pluck ("volúpias dos violões")
    pluckExc = LPF.ar(PinkNoise.ar(0.55), 2400);
    violao = Pluck.ar(
        pluckExc,
        trig,
        0.05,
        (1.0 / (freq * 0.5 * drift)).clip(0.0005, 0.05),
        decay * 1.15,
        0.42
    ) * pluckMix;

    sig = (chime * (0.65 + (shimmer * 0.5))) + violao;
    sig = LPF.ar(sig, 7500) * (0.2 + (env * 0.8));
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
    Limiter.ar(LeakDC.ar(sig), 0.85);
}).play;

Ndef(\carrilhoesTuribulo)[10] = \filter -> { |in|
    var del;
    del = AllpassC.ar(in, 0.5, LFNoise1.kr([0.08, 0.11]).range(0.18, 0.39), 3.6);
    FreeVerb2.ar(del[0], del[1], 0.65, 0.88, 0.22);
};
Ndef(\carrilhoesTuribulo).set(\wet10, 0.46);

Pbindef(\carrilhoesTuribuloSeq,
    \dur, Pwrand([0.75, 1.25, 1.75, 2.5, 3.25], [0.2, 0.3, 0.25, 0.15, 0.1], inf),
    \freq, Prand([440.0, 493.88, 554.37, 659.25, 739.99, 880.0, 987.77, 1108.73], inf) * Pwhite(0.995, 1.005, inf),
    \decay, Pwhite(2.4, 4.8, inf),
    \shimmer, Pwhite(0.35, 0.85, inf),
    \pluckMix, Pwhite(0.3, 0.65, inf),
    \pan, Pwhite(-0.7, 0.7, inf),
    \amp, Pwhite(0.09, 0.13, inf),
    \t_trig, 1
);
Ndef(\carrilhoesTuribulo)[1] = \set -> Pbindef(\carrilhoesTuribuloSeq);
)

