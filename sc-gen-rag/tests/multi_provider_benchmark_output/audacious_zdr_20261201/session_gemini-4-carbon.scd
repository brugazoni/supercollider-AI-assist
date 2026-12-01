// PERFORMANCE BENCHMARK: Gemini 4 Carbon (openrouter:google/gemini-4-carbon)
// Date: 2026-12-01T16:15:40.666491+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// === PLANICIE DE GELO INFINITO: LAMINAS DE CRISTAL, CASCOS GRANULARES E SOPRO GLACIAL ===

// 1. Laminas de gelo raspando num cristal instavel
Ndef(\iceBlades).fadeTime = 4;
Ndef(\iceBlades, { |freq=660, cutoff=3200, rq=0.14, amp=0.19, pan=0.0, atk=0.35, rel=2.8, wobble=0.35, t_trig=1|
	var env, scrape, crystal, detune, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.01, 4.0), rel.clip(0.1, 8.0), 1.0, -3), t_trig, doneAction: 0);
	detune = LFNoise2.kr(3.5).range(1.0 - (wobble * 0.04), 1.0 + (wobble * 0.04));
	scrape = PinkNoise.ar(0.55) + (WhiteNoise.ar(0.35) * LFNoise1.kr(14).range(0.2, 1.0));
	scrape = BPF.ar(scrape, (cutoff * LFNoise1.kr(1.8).range(0.7, 1.35)).clip(180, 14000), rq.clip(0.05, 0.8)) * (1 / rq.clip(0.05, 0.8).sqrt).clip(1, 5);
	crystal = DynKlank.ar(
		Ref([
			[1.0, 1.498, 2.32, 3.17, 4.41],
			[0.45, 0.32, 0.22, 0.14, 0.09],
			[1.4, 1.1, 0.85, 0.6, 0.4]
		]),
		scrape * 0.18,
		(freq * detune).clip(80, 5000)
	);
	sig = (crystal * 0.65) + (scrape * 0.45);
	sig = (sig * 1.35).tanh;
	sig = Pan2.ar(sig * env * amp, pan + LFNoise1.kr(0.7).range(-0.25, 0.25));
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\iceBlades)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.55, 0.88, 0.25);
};
Ndef(\iceBlades).set(\wet10, 0.42);

Pbindef(\iceBladesSeq,
	\dur, Pseq([2.5, 1.75, 3.25, 1.5, 2.75], inf),
	\freq, Pseq([587.33, 659.25, 698.46, 880.0, 523.25, 783.99], inf),
	\cutoff, Pexprand(1800, 5600, inf),
	\rq, Pwhite(0.08, 0.22, inf),
	\wobble, Pwhite(0.2, 0.75, inf),
	\atk, Pwhite(0.18, 0.65, inf),
	\rel, Pwhite(2.0, 4.2, inf),
	\pan, Pwhite(-0.65, 0.65, inf),
	\amp, Pwhite(0.16, 0.21, inf),
	\t_trig, 1
);
Ndef(\iceBlades)[1] = \set -> Pbindef(\iceBladesSeq);

// 2. Cascos invisiveis galopando e acelerando em estalidos granulares no espelho congelado
Ndef(\frozenHooves).fadeTime = 2.5;
Ndef(\frozenHooves, { |freq=1100, cutoff=4200, rq=0.22, amp=0.21, pan=0.0, atk=0.002, rel=0.26, dens=24, subAmt=0.45, t_trig=1|
	var env, trig, grains, thud, crack, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.001, 0.2), rel.clip(0.04, 1.5), 1.0, -5), t_trig, doneAction: 0);
	trig = Impulse.ar(0) + Dust.ar(dens.clip(4, 90));
	grains = GrainFM.ar(
		2,
		trig,
		LFNoise1.kr(9).range(0.006, 0.032),
		(freq * LFNoise0.kr(18).range(0.75, 1.65)).clip(180, 9000),
		(freq * 2.41).clip(200, 12000),
		LFNoise1.kr(7).range(1.2, 5.5),
		pan + LFNoise0.kr(15).range(-0.4, 0.4)
	);
	crack = BPF.ar(WhiteNoise.ar(0.9) * Decay2.ar(K2A.ar(t_trig), 0.001, 0.035), cutoff.clip(300, 14000), rq.clip(0.08, 0.8)) * (1 / rq.clip(0.08, 0.8).sqrt).clip(1, 4);
	thud = SinOsc.ar(EnvGen.kr(Env([155, 58, 38], [0.018, 0.11], \exp), t_trig)) * EnvGen.kr(Env.perc(0.002, 0.14), t_trig) * subAmt;
	sig = (grains * 0.85) + Pan2.ar(crack + thud, pan);
	sig = (sig * 1.4).tanh * env * amp;
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\frozenHooves)[10] = \filter -> { |in|
	var delL, delR;
	delL = CombC.ar(in[0], 0.5, 0.18, 1.6);
	delR = CombC.ar(in[1], 0.5, 0.27, 1.6);
	[delL, delR];
};
Ndef(\frozenHooves).set(\wet10, 0.32);

Pbindef(\frozenHoovesSeq,
	\dur, Pseq([
		0.48, 0.24, 0.24, 0.42, 0.21, 0.21,
		0.32, 0.16, 0.16, 0.24, 0.12, 0.12, 0.12, 0.12,
		0.09, 0.09, 0.09, 0.09, 0.09, 0.09, 0.65
	], inf),
	\freq, Pseq([
		820, 1240, 1480, 930, 1560, 1780,
		1100, 1650, 2100, 1320, 2350, 2680, 2950, 3200,
		3400, 3700, 4100, 3850, 4400, 4800, 740
	], inf),
	\cutoff, Pexprand(2200, 8500, inf),
	\rq, Pwhite(0.12, 0.32, inf),
	\dens, Pseq([
		12, 16, 18, 15, 22, 26,
		28, 34, 38, 42, 50, 56, 62, 68,
		74, 78, 82, 85, 88, 90, 14
	], inf),
	\subAmt, Pseq([
		0.55, 0.3, 0.35, 0.55, 0.3, 0.35,
		0.5, 0.25, 0.3, 0.45, 0.2, 0.2, 0.25, 0.2,
		0.15, 0.15, 0.12, 0.12, 0.1, 0.1, 0.6
	], inf),
	\rel, Pseq([
		0.32, 0.2, 0.22, 0.3, 0.18, 0.2,
		0.24, 0.15, 0.16, 0.2, 0.12, 0.12, 0.11, 0.11,
		0.09, 0.09, 0.09, 0.1, 0.12, 0.15, 0.75
	], inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\amp, Pwhite(0.17, 0.23, inf),
	\t_trig, 1
);
Ndef(\frozenHooves)[1] = \set -> Pbindef(\frozenHoovesSeq);

// 3. Vento glacial e monotona cancao harmonica da eternidade sob ceu cor de chumbo
Ndef(\glacialBreath).fadeTime = 6;
Ndef(\glacialBreath, { |freq=146.83, cutoff=1100, rq=0.16, amp=0.20, pan=0.0, atk=1.8, rel=4.5, windAmt=0.5, t_trig=1|
	var env, padOscs, windNoise, partials, resonances, sub, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.2, 6.0), rel.clip(0.5, 12.0), 1.0, -2), t_trig, doneAction: 0);
	partials = [1.0, 1.498, 2.0, 2.997, 3.5];
	padOscs = Mix.fill(5, { |i|
		var pFreq, drift;
		drift = LFNoise2.kr(0.18 + (i * 0.05)).range(0.994, 1.006);
		pFreq = (freq * partials[i] * drift).clip(35, 12000);
		VarSaw.ar(pFreq, 0, LFNoise1.kr(0.15).range(0.25, 0.75)) * (0.65 / (i + 1))
	}) / 5.sqrt;
	padOscs = RLPF.ar(padOscs, (cutoff * LFNoise1.kr(0.14).range(0.65, 1.45)).clip(120, 8000), 0.35);
	windNoise = PinkNoise.ar(0.6) + BrownNoise.ar(0.4);
	resonances = Mix.fill(4, { |j|
		var rFreq;
		rFreq = (freq * (j + 2) * LFNoise1.kr(0.12).range(0.99, 1.01)).clip(120, 9000);
		Resonz.ar(windNoise, rFreq, rq.clip(0.05, 0.5)) * (1 / rq.clip(0.05, 0.5).sqrt).clip(1, 5) * 0.28
	});
	sub = SinOsc.ar((freq * 0.5).clip(30, 400)) * 0.35;
	sig = Splay.ar([padOscs + sub, resonances * windAmt], 0.65, 1.0, pan);
	sig = (sig * (0.65 + (env * 0.55))) * amp;
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\glacialBreath)[10] = \filter -> { |in|
	GVerb.ar(Mix(in) * 0.45, 95, 6.5, 0.42, 0.5, 15, 0.4, 0.35, 0.25);
};
Ndef(\glacialBreath).set(\wet10, 0.48);

Pbindef(\glacialBreathSeq,
	\dur, Pseq([5.5, 4.5, 6.5, 5.0], inf),
	\freq, Pseq([146.83, 130.81, 164.81, 110.0, 146.83, 174.61], inf),
	\cutoff, Pseq([950, 1350, 820, 1600, 1100], inf),
	\rq, Pwhite(0.07, 0.18, inf),
	\windAmt, Pwhite(0.42, 0.85, inf),
	\atk, Pwhite(1.4, 2.8, inf),
	\rel, Pwhite(4.2, 6.8, inf),
	\pan, Pwhite(-0.25, 0.25, inf),
	\amp, Pwhite(0.17, 0.22, inf),
	\t_trig, 1
);
Ndef(\glacialBreath)[1] = \set -> Pbindef(\glacialBreathSeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// 1. Discrete Voice: Tanque de Pedra & Roupa Ensaboada (Wet stone slap & rhythmic wood/cloth thud)
SynthDef(\tanqueRoupa, { |out=0, freq=146.83, amp=0.22, pan=0, atk=0.004, rel=0.38, slap=0.5, cutoff=1800, rq=0.25|
	var env, cloth, waterSplash, stoneRes, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.5), rel.clip(0.05, 3.0), 1.0, -4), doneAction: 2);
	cloth = SinOsc.ar(XLine.kr((freq * 2.6).clip(60, 4000), freq.clip(45, 800), 0.045)) * 0.7;
	cloth = cloth + (BPF.ar(BrownNoise.ar(1.0), (freq * 3.2).clip(120, 5000), 0.35) * 2.2);
	waterSplash = BPF.ar(WhiteNoise.ar(1.0), (cutoff * LFNoise1.kr(18).range(0.75, 1.35)).clip(200, 12000), rq.clip(0.08, 0.8)) * 2.4 * slap;
	stoneRes = DynKlank.ar(
		Ref([
			[freq, freq * 1.52, freq * 2.38, freq * 3.11].clip(60, 14000),
			[0.35, 0.25, 0.18, 0.12],
			[0.18, 0.12, 0.09, 0.06]
		]),
		Impulse.ar(0) + (PinkNoise.ar(0.15) * EnvGen.ar(Env.perc(0.001, 0.025)))
	) * 0.32;
	sig = ((cloth * 0.65) + waterSplash + stoneRes).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 2. Discrete Voice: Pedreira — Dinamite & Marroes de Aco (Sub blast OR ringing steel-on-granite strike)
SynthDef(\pedreiraAco, { |out=0, freq=880, amp=0.20, pan=0, atk=0.002, rel=0.9, blast=0.0, ringTime=0.7|
	var env, steelStrike, graniteChips, subBoom, rumble, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.4), rel.clip(0.1, 5.0), 1.0, -4), doneAction: 2);
	// Steel sledgehammer on live granite (inharmonic FM + resonant Klank)
	steelStrike = SinOsc.ar(freq + (SinOsc.ar(freq * 2.73) * freq * 3.2 * EnvGen.ar(Env.perc(0.001, 0.06)))) * 0.45;
	graniteChips = DynKlank.ar(
		Ref([
			[freq, freq * 1.414, freq * 2.17, freq * 3.63, freq * 5.09].clip(120, 16500),
			[0.35, 0.28, 0.22, 0.15, 0.10],
			([1.0, 0.75, 0.55, 0.35, 0.22] * ringTime.clip(0.1, 2.5))
		]),
		Impulse.ar(0) + (HPF.ar(WhiteNoise.ar(0.35), 2500) * EnvGen.ar(Env.perc(0.001, 0.012)))
	) * 0.32;
	// Muffled dynamite charge in the neighboring quarry
	subBoom = SinOsc.ar(XLine.kr(135, 34, 0.45)) * EnvGen.ar(Env.perc(0.008, (rel * 0.95).clip(0.3, 4.5)));
	rumble = LPF.ar(BrownNoise.ar(1.4) + PinkNoise.ar(0.6), XLine.kr(950, 140, (rel * 0.85).clip(0.2, 4.0))) * 1.35;
	sig = SelectX.ar(blast.clip(0.0, 1.0), [
		(steelStrike + graniteChips) * 1.15,
		((subBoom * 0.85) + rumble).fold2(0.85)
	]);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 3. Discrete Voice: Bronze na Torre & Espirais de Ferro (Dark tower bronze bell with iron spiralpartials)
SynthDef(\bronzeTorre, { |out=0, freq=220, amp=0.22, pan=0, atk=0.012, rel=4.2, darkness=0.5, spiral=0.4|
	var env, partials, amps, rings, strike, bell, wobble, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.003, 1.0), rel.clip(0.5, 9.0), 1.0, -3.5), doneAction: 2);
	partials = [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 3.011, 4.16];
	amps = [0.42, 0.55, 0.38, 0.28, 0.24, 0.16, 0.12, 0.08];
	rings = [1.0, 0.92, 0.78, 0.65, 0.55, 0.42, 0.32, 0.22] * rel.clip(0.5, 8.0);
	strike = (LPF.ar(PinkNoise.ar(0.6), 1800) * EnvGen.ar(Env.perc(0.001, 0.025))) + (SinOsc.ar(freq * 0.5) * EnvGen.ar(Env.perc(0.002, 0.08)) * 0.4);
	bell = DynKlank.ar(Ref([(freq * partials).clip(45, 16000), amps, rings]), strike) * 0.24;
	wobble = SinOsc.kr(LFNoise1.kr(0.3).range(0.6, 2.4)).range(1.0 - (spiral.clip(0, 0.8) * 0.015), 1.0 + (spiral.clip(0, 0.8) * 0.015));
	bell = bell + (SinOsc.ar((freq * [1.0, 1.183] * wobble).clip(45, 12000)).sum * 0.16 * env);
	sig = RLPF.ar(bell, LinExp.kr(darkness.clip(0.0, 1.0), 0.0, 1.0, 7500, 1400).clip(200, 16000), 0.45);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 4. Continuous Texture 1: Bicas d'Agua -> Garoa Fina (Spouting stone taps morphing into port drizzle)
Ndef(\bicasGaroa, { |amp=0.18, flowRate=6.5, dropDens=14, mistAmt=0.15, toneFreq=293.66|
	var trig, dropFreq, drops, stream, mist, voices, sig;
	trig = Dust.kr(dropDens.clip(1, 40));
	dropFreq = TExpRand.kr(550, 3200, trig);
	drops = Pan2.ar(
		SinOsc.ar(dropFreq * XLine.kr(0.85, 1.25, 0.05)) * Decay2.kr(trig, 0.003, 0.085) * 0.45,
		TRand.kr(-0.65, 0.65, trig)
	);
	stream = Mix.fill(3, { |i|
		var modF;
		modF = (toneFreq * (i + 2) * LFNoise1.kr(flowRate.clip(0.2, 14)).range(0.75, 1.35)).clip(180, 9500);
		BPF.ar(PinkNoise.ar(0.7), modF, 0.18) * 2.1
	});
	// Warm morning courtyard murmur ("rumor quente de vozes e pregoes")
	voices = Mix.fill(3, { |k|
		var fForm;
		fForm = ([480, 920, 1650].at(k) * LFNoise1.kr(1.4 + (k * 0.5)).range(0.82, 1.22)).clip(250, 4500);
		BPF.ar(Saw.ar((toneFreq * 0.5 * [1.0, 1.25, 1.5].at(k)).clip(70, 600), 0.18), fForm, 0.14) * 2.4
	}) * (1.0 - mistAmt.clip(0.0, 1.0)) * LFNoise1.kr(0.45).range(0.2, 0.85);
	// Fine drizzle ("garoa fina")
	mist = HPF.ar(PinkNoise.ar(0.32) + WhiteNoise.ar(0.12), 2600) * LFNoise2.kr(0.35).range(0.45, 1.0) * mistAmt.clip(0.0, 1.0);
	sig = drops + Pan2.ar((stream * (1.1 - (mistAmt * 0.55))) + (voices * 0.42), LFNoise1.kr(0.22).range(-0.4, 0.4)) + [mist, DelayC.ar(mist, 0.03, 0.017)];
	LeakDC.ar(sig) * amp;
});

// 5. Continuous Texture 2: Mar no Cais & Conchas Partidas (Sea chewing dock walls, rust & yellow lanterns)
Ndef(\marCaisFerrugem, { |amp=0.0, waveRate=0.14, rootFreq=73.42, shellAmt=0.35, lanternGlow=0.4|
	var swell, surf, shells,shellTrig, lanternChord, rustCreak, sig;
	swell = SinOsc.kr(waveRate.clip(0.04, 0.6), [0, 1.2]).range(0.08, 1.0);
	surf = RLPF.ar(
		BrownNoise.ar(0.65) + PinkNoise.ar(0.35),
		(swell.linexp(0.08, 1.0, 160, 1850)).clip(80, 9000),
		0.45
	) * swell * 0.75;
	// Broken shells clicking in receding undertow
	shellTrig = Dust.kr((swell.sum * 9 * shellAmt.clip(0, 1.5)).clip(0.2, 25));
	shells = Pan2.ar(
		Resonz.ar(WhiteNoise.ar(1.2), TExpRand.kr(1800, 7200, shellTrig), 0.06) * 6.5 * Decay2.kr(shellTrig, 0.001, 0.045),
		TRand.kr(-0.75, 0.75, shellTrig)
	) * shellAmt;
	// Oscillating yellow lanterns & rusty iron harmonics in D Dorian/Phrygian-inflected dusk
	lanternChord = Splay.ar(
		Mix.fill(4, { |i|
			var f, vib;
			f = (rootFreq * [1.0, 1.5, 2.0, 2.378].at(i)).clip(40, 4000);
			vib = SinOsc.kr(0.35 + (i * 0.11)).range(0.992, 1.008);
			RLPF.ar(Pulse.ar(f * vib, SinOsc.kr(0.18 + (i * 0.07)).range(0.25, 0.65), 0.18), (f * 3.2).clip(120, 4500), 0.35)
		})
	) * lanternGlow.clip(0.0, 1.0);
	rustCreak = BPF.ar(
		SyncSaw.ar((rootFreq * 2.01).clip(60, 1200), (rootFreq * LFNoise1.kr(0.25).range(3.1, 6.8)).clip(120, 5000), 0.14),
		LFNoise1.kr(0.3).range(650, 2400).clip(200, 8000),
		0.15
	) * 1.8 * LFNoise1.kr(0.28).range(0.0, 0.65) * shellAmt;
	sig = surf + shells + lanternChord + Pan2.ar(rustCreak, LFNoise1.kr(0.2).range(-0.6, 0.6));
	LeakDC.ar(sig) * amp;
});

// 6. Master Submix & Safety Limiter (Coexists cleanly with \frozenHooves, \glacialBreath, \iceBlades in D)
Ndef(\safetyLimiter, { |revMix=0.28, revRoom=0.72, spiralEcho=0.12|
	var dryDiscrete, tex1, tex2, sumSig, echoed, verb, wet, outSig;
	dryDiscrete = In.ar(~synthBus, 2);
	tex1 = Ndef.ar(\bicasGaroa, 2);
	tex2 = Ndef.ar(\marCaisFerrugem, 2);
	sumSig = dryDiscrete + tex1 + tex2;
	// Iron-spiral echo descending wet cobblestone slopes ("espirais de ferro pelas ladeiras")
	echoed = CombC.ar(sumSig, 0.6, [0.21, 0.315], 2.4) * spiralEcho.clip(0.0, 0.6);
	verb = FreeVerb2.ar(
		(sumSig + echoed).wrapAt(0),
		(sumSig + echoed).wrapAt(1),
		1.0,
		revRoom.clip(0.1, 0.98),
		0.38
	);
	wet = (sumSig * (1.0 - revMix.clip(0.0, 0.85))) + (echoed * 0.5) + (verb * revMix.clip(0.0, 0.85));
	outSig = Compander.ar(wet, wet, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(outSig), 0.78, 0.01);
}).play(0);

// 7. Narrative Arc Timeline (~32 seconds across 3 contrasting scenes + fadeout)
Tdef(\masterScore, {
	s.sync;

	Ndef(\bicasGaroa).fadeTime = 3.0;
	Ndef(\marCaisFerrugem).fadeTime = 4.0;
	Ndef(\safetyLimiter).fadeTime = 2.0;

	// === SECTION I (0s - 10s): Despertar do Cortico — Bicas d'agua & Roupas nos Tanques ===
	Ndef(\bicasGaroa).set(\amp, 0.19, \flowRate, 7.5, \dropDens, 18, \mistAmt, 0.10, \toneFreq, 293.66);
	Ndef(\marCaisFerrugem).set(\amp, 0.0);
	Ndef(\safetyLimiter).set(\revMix, 0.24, \revRoom, 0.62, \spiralEcho, 0.08);

	Pbindef(\corticoTanqueSeq,
		\instrument, \tanqueRoupa,
		\out, ~synthBus,
		\dur, Pseq([0.375, 0.375, 0.25, 0.5, 0.25, 0.25, 0.5], inf),
		\freq, Pseq([146.83, 164.81, 146.83, 110.0, 196.0, 164.81, 130.81], inf),
		\slap, Pseq([0.75, 0.35, 0.60, 0.85, 0.40, 0.55, 0.30], inf),
		\cutoff, Pseq([2200, 1500, 2800, 1900, 3200, 1700, 1400], inf),
		\rq, Pwhite(0.18, 0.36, inf),
		\atk, Pwhite(0.002, 0.008, inf),
		\rel, Pseq([0.32, 0.22, 0.26, 0.48, 0.20, 0.24, 0.42], inf),
		\amp, Pseq([0.23, 0.16, 0.18, 0.25, 0.15, 0.17, 0.21], inf),
		\pan, Pseq([-0.45, -0.25, 0.35, -0.5, 0.4, 0.2, -0.3], inf)
	).play;

	9.5.wait;

	// === SECTION II (9.5s - 20.5s): Climax Polirritmico — Pedreira, Dinamite & Marroes de Aco ===
	Ndef(\bicasGaroa).xset(\amp, 0.16, \flowRate, 10.5, \dropDens, 24, \mistAmt, 0.18);
	Ndef(\safetyLimiter).xset(\revMix, 0.34, \revRoom, 0.78, \spiralEcho, 0.18);

	// Accelerate washboard syncopation in 5/8 against 3/4 quarry hammers
	Pbindef(\corticoTanqueSeq,
		\dur, Pseq([0.25, 0.25, 0.125, 0.25, 0.375], inf),
		\slap, Pwhite(0.45, 0.9, inf),
		\amp, Pseq([0.21, 0.15, 0.14, 0.19, 0.22], inf)
	);

	// Polyrhythmic steel hammers + periodic muffled dynamite blasts (blast=1 every 7th hit)
	Pbindef(\pedreiraClimaxSeq,
		\instrument, \pedreiraAco,
		\out, ~synthBus,
		\dur, Pseq([0.333, 0.333, 0.334, 0.25, 0.25, 0.5, 1.0], inf),
		\blast, Pseq([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.95], inf),
		\freq, Pseq([1174.66, 1318.51, 880.0, 1567.98, 1174.66, 1760.0, 73.42], inf),
		\ringTime, Pseq([0.65, 0.5, 0.8, 0.45, 0.55, 0.9, 1.4], inf),
		\atk, Pseq([0.001, 0.001, 0.002, 0.001, 0.001, 0.002, 0.012], inf),
		\rel, Pseq([0.55, 0.45, 0.65, 0.38, 0.42, 0.75, 2.3], inf),
		\amp, Pseq([0.19, 0.16, 0.20, 0.17, 0.16, 0.21, 0.26], inf),
		\pan, Pseq([0.55, 0.35, -0.45, 0.65, -0.35, 0.45, 0.0], inf)
	).play;

	11.0.wait;

	// === SECTION III (20.5s - 32.5s): Transicao Dramatica — Crepusculo Portuario, Bronze & Mar no Cais ===
	Pbindef(\corticoTanqueSeq).stop;
	Pbindef(\pedreiraClimaxSeq).stop;

	// Spouting taps dissolve into fine port drizzle; ocean surf, broken shells & yellow lanterns rise
	Ndef(\bicasGaroa).xset(\amp, 0.13, \flowRate, 1.2, \dropDens, 7, \mistAmt, 0.88, \toneFreq, 146.83);
	Ndef(\marCaisFerrugem).xset(\amp, 0.21, \waveRate, 0.13, \rootFreq, 73.42, \shellAmt, 0.65, \lanternGlow, 0.48);
	Ndef(\safetyLimiter).xset(\revMix, 0.46, \revRoom, 0.88, \spiralEcho, 0.34);

	// Dark tower bronze bells descending wet cobblestone slopes in D minor / Dorian
	Pbindef(\portoBronzeSeq,
		\instrument, \bronzeTorre,
		\out, ~synthBus,
		\dur, Pseq([2.75, 2.25, 3.0, 3.5], inf),
		\freq, Pseq([293.66, 220.0, 174.61, 146.83], inf),
		\darkness, Pseq([0.35, 0.55, 0.70, 0.85], inf),
		\spiral, Pseq([0.35, 0.50, 0.65, 0.75], inf),
		\atk, 0.012,
		\rel, Pseq([4.2, 3.8, 4.8, 5.5], inf),
		\amp, Pseq([0.23, 0.20, 0.21, 0.22], inf),
		\pan, Pseq([-0.4, 0.45, -0.25, 0.15], inf)
	).play;

	11.5.wait;

	// === EPILOGUE FADEOUT: Cleanly release ONLY this block's patterns and Ndefs ===
	Pbindef(\portoBronzeSeq).stop;
	Pbindef(\corticoTanqueSeq).clear;
	Pbindef(\pedreiraClimaxSeq).clear;
	Pbindef(\portoBronzeSeq).clear;

	Ndef(\bicasGaroa).clear(5.5);
	Ndef(\marCaisFerrugem).clear(6.5);
	6.5.wait;
	Ndef(\safetyLimiter).clear(3.0);
	Tdef(\masterScore).clear;
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, tension1: 71,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, shimmer2: 1,
    fxMix: 91, fxDecay: 92, thunderAmt: 93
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

    ~ccVals = (
        vol1: 0.38, lpf1: 4200, hpf1: 75, pan1: -0.1, tension1: 0.55, min1: 24, max1: 84,
        vol2: 0.34, lpf2: 5200, hpf2: 140, pan2: 0.1, shimmer2: 0.50, min2: 36, max2: 96,
        aftertouch: 0.0,
        fxMix: 0.28, fxDecay: 2.8, thunderAmt: 0.65
    );

    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v|
        ~buses[k] = Bus.control(s, 1).set(v);
    };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: Corda Ressecada & Galhos de Mandacaru (parched cracking plucked string + brittle wood)
    SynthDef(\caatingaCordaVoice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=4200, hpf=75, pan=0.0, tension=0.55, touch=0.0|
        var env, exc, dly, decayT, str1, str2, crackle, body, sig, bendFreq;
        env = EnvGen.kr(Env.adsr(0.004, 0.35, 0.45, 0.9, 1.0, -3), gate, doneAction: 2);
        bendFreq = freq * (1.0 + (SinOsc.kr(5.5 + (touch * 4.0)) * (0.003 + (touch * 0.012))));
        dly = bendFreq.clip(28, 4000).reciprocal;
        decayT = tension.linlin(0.0, 1.0, 0.8, 4.5);
        exc = PinkNoise.ar(0.65) + (Impulse.ar(0) * 0.8) + (Dust2.ar(18 + (tension * 45)) * 0.55);
        str1 = Pluck.ar(exc, Impulse.ar(0) + Dust.ar(2.5 + (tension * 5)), 0.05, dly, decayT, tension.linlin(0.0, 1.0, 0.48, 0.12));
        str2 = Pluck.ar(exc * 0.8, Impulse.ar(0), 0.05, (dly * 0.996).clip(0.00025, 0.05), decayT * 0.85, 0.25);
        body = DynKlank.ar(Ref([
            [bendFreq * 1.0, bendFreq * 2.42, bendFreq * 3.85],
            [0.25, 0.15, 0.10],
            [0.14, 0.09, 0.06]
        ]), Dust2.ar(8 + (vel * 22)) * 0.18) * 0.35;
        crackle = BPF.ar(WhiteNoise.ar(0.6) * Decay2.ar(Dust.ar(6 + (tension * 18)), 0.001, 0.018), (bendFreq * 4.5).clip(300, 12000), 0.25) * 3.2;
        sig = ((str1 + str2) * 1.15) + body + crackle;
        sig = (sig * (1.2 + (tension * 0.8))).tanh * 0.52;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55);
        sig = RLPF.ar(sig, (lpf + (vel * 2200) + (touch * 2500)).clip(40, 18000), 0.32);
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1.0, 1.0)));
    }).add;

    // Zone 2: Miragem Termica do Mormaco (shimmering heat-haze harmonic pad modulated by shimmer & aftertouch/vel)
    SynthDef(\mormacoMiragemVoice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.34, lpf=5200, hpf=140, pan=0.0, shimmer=0.50, touch=0.0|
        var env, heatMod, wob1, wob2, oscA, oscB, fmGlass, gravelAir, sig, intensity;
        intensity = (shimmer + (touch * 0.65) + (vel * 0.35)).clip(0.0, 1.5);
        env = EnvGen.kr(Env.adsr(0.28, 0.6, 0.78, 1.6, 1.0, -2), gate, doneAction: 2);
        wob1 = LFNoise2.kr(2.2 + (intensity * 5.5)).range(0.991, 1.009);
        wob2 = SinOsc.kr(4.5 + (intensity * 6.0)).range(0.994, 1.006);
        oscA = VarSaw.ar(freq * wob1, 0, SinOsc.kr(0.35).range(0.2, 0.8)) * 0.45;
        oscB = Pulse.ar(freq * 1.004 * wob2, SinOsc.kr(0.5 + intensity).range(0.15, 0.85)) * 0.35;
        heatMod = SinOsc.ar(freq * 2.003) * (freq * intensity * 0.85);
        fmGlass = SinOsc.ar((freq * 2.0) + heatMod) * (0.28 + (intensity * 0.18));
        gravelAir = BPF.ar(PinkNoise.ar(0.5), (freq * 3.0 * wob2).clip(200, 14000), 0.18) * (1.8 + intensity);
        sig = (oscA + oscB + fmGlass + gravelAir) * (1 / 4.sqrt);
        sig = Fold.ar(sig * (1.0 + (intensity * 0.45)), -0.75, 0.75) * 0.68;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5);
        sig = RLPF.ar(sig, (lpf + (intensity * 3800)).clip(40, 18000), (0.38 - (intensity * 0.15)).clip(0.12, 0.8));
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, (pan + (SinOsc.kr(0.9 + intensity) * 0.25)).clip(-1.0, 1.0)));
    }).add;

    // One-Shot Explosive Sertao Dry Thunder (Trovoada Seca)
    SynthDef(\trovaoSecoShot, { |out=0, amp=0.65, pan=0.0, pitch=48|
        var crackEnv, rumbleEnv, tailEnv, crack, body, sub, rumble, sig;
        crackEnv = EnvGen.ar(Env.perc(0.001, 0.09, 1.0, -6));
        rumbleEnv = EnvGen.ar(Env.perc(0.015, 1.8, 1.0, -3));
        tailEnv = EnvGen.ar(Env.perc(0.04, 3.4, 1.0, -4), doneAction: 2);
        crack = RHPF.ar(WhiteNoise.ar(1.0), 950, 0.28) * crackEnv * 1.4;
        crack = crack + (BPF.ar(Latch.ar(WhiteNoise.ar, Impulse.ar(5500)), 2200, 0.35) * crackEnv * 1.8);
        sub = SinOsc.ar(XLine.kr(pitch * 3.2, pitch.clip(28, 90), 0.14)) * rumbleEnv * 0.85;
        body = LPF.ar(BrownNoise.ar(1.0) * LFNoise1.ar(28).range(0.2, 1.0), XLine.kr(1400, 130, 1.9)) * rumbleEnv * 1.1;
        rumble = CombC.ar(crack + (body * 0.6), 0.25, [0.073, 0.119], 2.2) * tailEnv * 0.55;
        sig = ((crack + sub + body) * 0.55) + rumble;
        sig = (sig * 1.5).tanh * 0.58 * amp;
        Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1.0, 1.0)) } { Pan2.ar(sig, pan.clip(-1.0, 1.0)) });
    }).add;

    // Master FX: Mirage Comb Shimmer + Parched Canyon Reverb + Calibrated Glue/Limiter
    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=2.8|
        var dry, wet, shimmerDly, sig;
        dry = In.ar(inBus, 2);
        shimmerDly = CombC.ar(dry, 0.2, [0.043, 0.067] + (SinOsc.kr([0.23, 0.31]) * 0.002), (fxDecay * 0.55).clip(0.2, 6.0)) * 0.35;
        wet = FreeVerb2.ar(
            dry[0] + shimmerDly[0],
            dry[1] + shimmerDly[1],
            1.0,
            (fxDecay / 5.0).clip(0.15, 0.95),
            0.38
        );
        sig = XFade2.ar(dry, wet, fxMix.clip(0.0, 1.0).linlin(0.0, 1.0, -1.0, 1.0));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index,
        \out, 0,
        \fxMix, ~buses[\fxMix].asMap,
        \fxDecay, ~buses[\fxDecay].asMap
    ]);

    ~notes = Array.fill(2, { Array.newClear(128) });
    ~guiSliders = IdentityDictionary.new;

    fireThunder = { |velScale=1.0|
        Synth.head(~synthGroup, \trovaoSecoShot, [
            \out, ~masterBus.index,
            \amp, (~ccVals[\thunderAmt] * velScale).clip(0.1, 0.95),
            \pan, rrand(-0.45, 0.45),
            \pitch, rrand(40.0, 56.0)
        ]);
    };
    ~fireCaatingaThunder = fireThunder;

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var vNorm;
        vNorm = (vel / 127.0).clip(0.01, 1.0);
        // Very low C1/C#1 (36 or 24 depending on controller: here MIDI note 24 or 25 triggers dry thunder!)
        if(num <= 25) {
            fireThunder.value(vNorm);
        };
        if(num >= ~ccVals[\min1] and: { num <= ~ccVals[\max1] }) {
            if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); };
            ~notes[0][num] = Synth.head(~synthGroup, \caatingaCordaVoice, [
                \out, ~masterBus.index,
                \freq, num.midicps,
                \vel, vNorm,
                \vol, ~buses[\vol1].asMap,
                \lpf, ~buses[\lpf1].asMap,
                \hpf, ~buses[\hpf1].asMap,
                \pan, ~buses[\pan1].asMap,
                \tension, ~buses[\tension1].asMap,
                \touch, ~buses[\aftertouch].asMap
            ]);
        };
        if(num >= ~ccVals[\min2] and: { num <= ~ccVals[\max2] }) {
            if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); };
            ~notes[1][num] = Synth.head(~synthGroup, \mormacoMiragemVoice, [
                \out, ~masterBus.index,
                \freq, num.midicps,
                \vel, vNorm,
                \vol, ~buses[\vol2].asMap,
                \lpf, ~buses[\lpf2].asMap,
                \hpf, ~buses[\hpf2].asMap,
                \pan, ~buses[\pan2].asMap,
                \shimmer, ~buses[\shimmer2].asMap,
                \touch, ~buses[\aftertouch].asMap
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

    MIDIdef.touch(\designTouch, { |val, chan, src|
        var norm;
        norm = (val / 127.0).clip(0.0, 1.0);
        ~ccVals[\aftertouch] = norm;
        ~buses[\aftertouch].set(norm);
        defer {
            if(~guiSliders[\aftertouch].notNil) { ~guiSliders[\aftertouch].value = norm; };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        var norm, mapped, targetKey, lo, hi;
        norm = (val / 127.0).clip(0.0, 1.0);
        [
            [\vol1, ~cc[\vol1], 0.0, 0.8, false],
            [\lpf1, ~cc[\lpf1], 120, 14000, true],
            [\hpf1, ~cc[\hpf1], 40, 2000, true],
            [\pan1, ~cc[\pan1], -1.0, 1.0, false],
            [\tension1, ~cc[\tension1], 0.0, 1.0, false],
            [\vol2, ~cc[\vol2], 0.0, 0.8, false],
            [\lpf2, ~cc[\lpf2], 180, 16000, true],
            [\hpf2, ~cc[\hpf2], 40, 2500, true],
            [\pan2, ~cc[\pan2], -1.0, 1.0, false],
            [\shimmer2, ~cc[\shimmer2], 0.0, 1.0, false],
            [\fxMix, ~cc[\fxMix], 0.0, 1.0, false],
            [\fxDecay, ~cc[\fxDecay], 0.3, 6.0, false],
            [\thunderAmt, ~cc[\thunderAmt], 0.1, 0.95, false]
        ].do { |spec|
            if(ccNum == spec[1]) {
                targetKey = spec[0];
                lo = spec[2];
                hi = spec[3];
                mapped = if(spec[4]) { norm.linexp(0.0, 1.0, lo, hi) } { norm.linlin(0.0, 1.0, lo, hi) };
                ~ccVals[targetKey] = mapped;
                ~buses[targetKey].set(mapped);
                defer {
                    if(~guiSliders[targetKey].notNil) { ~guiSliders[targetKey].value = norm; };
                };
            };
        };
        if(ccNum == 64 and: { val >= 100 }) {
            fireThunder.value(norm);
        };
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var pages, showPage, pageSpecs, tabBtns, padNotes;

        ~mainWin = Window("Caatinga & Trovoada Sertaneja - Improviso Tatil", Rect(90, 90, 650, 410)).front;
        ~mainWin.background = Color.fromHexString("#1A1A24");

        StaticText(~mainWin, Rect(16, 10, 420, 24))
            .string_("SOL A PINO // MANDACARU // MIRAGEM // TROVOADA")
            .font_(Font("Sans", 13, true))
            .stringColor_(Color.fromHexString("#E8A855"));

        tabBtns = Array.newClear(3);
        pages = Array.fill(3, {
            CompositeView(~mainWin, Rect(14, 76, 622, 268)).background_(Color.fromHexString("#23202E"))
        });

        showPage = { |idx|
            pages.do { |p, i| p.visible = (i == idx); };
            tabBtns.do { |b, i|
                b.states = [[
                    ["1: Corda Seca", "2: Miragem Mormaco", "3: Trovoada & FX"][i],
                    if(i == idx) { Color.black } { Color.fromHexString("#E0D6C8") },
                    if(i == idx) { Color.fromHexString("#E8A855") } { Color.fromHexString("#322C3D") }
                ]];
            };
        };

        3.do { |i|
            tabBtns[i] = Button(~mainWin, Rect(14 + (i * 210), 40, 202, 28))
                .font_(Font("Sans", 11, true))
                .action_({ showPage.value(i); });
        };

        pageSpecs = [
            [
                [\vol1, "Volume Corda (CC 7)", 0.0, 0.8, false],
                [\tension1, "Tensao / Estalo (CC 71)", 0.0, 1.0, false],
                [\lpf1, "Corte Sol LPF (CC 74)", 120, 14000, true],
                [\hpf1, " Filtro Seco HPF (CC 75)", 40, 2000, true],
                [\pan1, "Pan Mandacaru (CC 10)", -1.0, 1.0, false]
            ],
            [
                [\vol2, "Volume Miragem (CC 20)", 0.0, 0.8, false],
                [\shimmer2, "Mormaco Mod (CC 1)", 0.0, 1.0, false],
                [\aftertouch, "Aftertouch / Calor", 0.0, 1.0, false],
                [\lpf2, "Brilho Termico LPF (CC 21)", 180, 16000, true],
                [\pan2, "Deriva Horizonte (CC 23)", -1.0, 1.0, false]
            ],
            [
                [\fxMix, "Eco & Reverberacao (CC 91)", 0.0, 1.0, false],
                [\fxDecay, "Cauda do Sertao (CC 92)", 0.3, 6.0, false],
                [\thunderAmt, "Forca do Trovao (CC 93)", 0.1, 0.95, false]
            ]
        ];

        pageSpecs.do { |specs, pIdx|
            specs.do { |sp, row|
                var key, label, lo, hi, isExp, initNorm, valTxt, sld;
                key = sp[0]; label = sp[1]; lo = sp[2]; hi = sp[3]; isExp = sp[4];
                initNorm = if(isExp) {
                    ~ccVals[key].explin(lo, hi, 0.0, 1.0)
                } {
                    ~ccVals[key].linlin(lo, hi, 0.0, 1.0)
                };
                StaticText(pages[pIdx], Rect(16, 16 + (row * 46), 195, 24))
                    .string_(label)
                    .font_(Font("Sans", 11))
                    .stringColor_(Color.fromHexString("#E0D6C8"));
                valTxt = StaticText(pages[pIdx], Rect(535, 16 + (row * 46), 72, 24))
                    .string_(~ccVals[key].round(0.01).asString)
                    .font_(Font("Monospace", 11))
                    .stringColor_(Color.fromHexString("#E8A855"));
                sld = Slider(pages[pIdx], Rect(218, 18 + (row * 46), 305, 22))
                    .background_(Color.fromHexString("#16141E"))
                    .knobColor_(Color.fromHexString("#E8A855"))
                    .value_(initNorm)
                    .action_({ |sl|
                        var v;
                        v = if(isExp) { sl.value.linexp(0.0, 1.0, lo, hi) } { sl.value.linlin(0.0, 1.0, lo, hi) };
                        ~ccVals[key] = v;
                        ~buses[key].set(v);
                        valTxt.string = v.round(0.01).asString;
                    });
                ~guiSliders[key] = sld;
            };
        };

        Button(pages[2], Rect(16, 168, 588, 76))
            .states_([["DISPARAR TROVOADA SECA SERTANEJA (Nota <= C#1 / CC64 / Clique)", Color.black, Color.fromHexString("#D96B27")]])
            .font_(Font("Sans", 12, true))
            .action_({ fireThunder.value(1.0); });

        // Tactile audition pads along bottom bar (D Mixolydian / Nordeste modal notes + Thunder trigger)
        padNotes = [50, 53, 57, 60, 62, 64, 67];
        padNotes.do { |n, i|
            Button(~mainWin, Rect(14 + (i * 70), 354, 64, 42))
                .states_([
                    ["Nota " ++ n.asString, Color.fromHexString("#F0E6D8"), Color.fromHexString("#3A3148")],
                    ["Soltar " ++ n.asString, Color.black, Color.fromHexString("#E8A855")]
                ])
                .font_(Font("Sans", 10, true))
                .action_({ |btn|
                    if(btn.value == 1) {
                        MIDIdef(\designNoteOn).func.value(104, n, 0, ~myUid);
                    } {
                        MIDIdef(\designNoteOff).func.value(0, n, 0, ~myUid);
                    };
                });
        };

        Button(~mainWin, Rect(508, 354, 128, 42))
            .states_([["TROVAO!", Color.white, Color.fromHexString("#B84422")]])
            .font_(Font("Sans", 11, true))
            .action_({ fireThunder.value(1.0); });

        showPage.value(0);
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Layer 1: White lunar mists, veiled velvet voices & subterranean cello-guitar resonances
Ndef(\lunarVelvetMist).fadeTime = 6.0;
Ndef(\lunarVelvetMist, { |freq=73.42, cutoff=1350, rq=0.22, amp=0.19, pan=0.0, atk=2.4, rel=6.5, detune=0.008, incense=0.42, subDepth=0.55, t_trig=1|
    var env, breathLfo, microShift, baseFreqs, velvetPad, veiledVoices, subCavern, mistAir, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0) * 0.55 + 0.45;
    breathLfo = LFNoise1.kr(0.14).range(0.75, 1.25);
    microShift = LFNoise2.kr([0.09, 0.11]).range(1.0 - detune, 1.0 + detune);
    baseFreqs = [freq, freq * 1.498, freq * 2.003, freq * 3.01] * microShift.wrapAt([0, 1, 0, 1]);

    // Warm detuned PWM & triangle mist ("vozes veladas, veludosas vozes")
    velvetPad = Splay.ar(
        VarSaw.ar(baseFreqs, 0, LFNoise1.kr(0.18 ! 4).range(0.25, 0.75)) * 0.45
        + Pulse.ar(baseFreqs * 0.997, LFNoise1.kr(0.12 ! 4).range(0.15, 0.85)) * 0.30
    ) * 0.5;
    velvetPad = RLPF.ar(velvetPad, (cutoff * breathLfo).clip(90, 12000), rq.clip(0.08, 0.85));

    // Formant-like incense breath ("incensos dos turibulos de aras")
    mistAir = PinkNoise.ar([1, 1]) * incense;
    veiledVoices = (
        BPF.ar(mistAir, (freq * 4.0 * breathLfo).clip(180, 7000), 0.14) * 2.6
        + BPF.ar(mistAir, (freq * 6.5 / breathLfo).clip(280, 9500), 0.12) * 2.2
    ) * 0.35;

    // Subterranean low resonance ("ressonancias graves subterraneas / volupias dos violoes")
    subCavern = SinOsc.ar([freq * 0.5, freq * 0.5015], 0, subDepth * 0.55)
        + LPF.ar(Pluck.ar(BrownNoise.ar(0.35 ! 2), Impulse.ar([0.35, 0.42]) + t_trig, 0.05, (1 / freq.clip(35, 400)).clip(0.0025, 0.045), 5.5, 0.45), 650) * 0.45;

    sig = velvetPad + veiledVoices + subCavern;
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], (pan + LFNoise1.kr(0.08).range(-0.25, 0.25)).clip(-1, 1)) } { Pan2.ar(sig, (pan + LFNoise1.kr(0.08).range(-0.25, 0.25)).clip(-1, 1)) };
    sig = sig * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\lunarVelvetMistSeq,
    \dur, Pwhite(4.5, 8.0, inf),
    \freq, Prand([73.42, 82.41, 98.00, 110.00, 65.41, 87.31], inf),
    \cutoff, Pwhite(850, 2200, inf),
    \rq, Pwhite(0.16, 0.34, inf),
    \atk, Pwhite(2.2, 4.2, inf),
    \rel, Pwhite(5.5, 9.5, inf),
    \pan, Pwhite(-0.35, 0.35, inf),
    \amp, 0.19,
    \t_trig, 1
);
Ndef(\lunarVelvetMist)[1] = \set -> Pbindef(\lunarVelvetMistSeq);
Ndef(\lunarVelvetMist)[10] = \filter -> { |in|
    GVerb.ar(Mix(in) * 0.35, 42, 6.8, 0.42, 0.45, 15, 0.6, 0.45, 0.35)
};
Ndef(\lunarVelvetMist).set(\wet10, 0.42);
Ndef(\lunarVelvetMist)[11] = \filter -> { |in|
    AllpassC.ar(in, 0.6, [0.27, 0.34], 3.8)
};
Ndef(\lunarVelvetMist).set(\wet11, 0.24);

// Layer 2: Translucent crystalline chimes & constellation micro-shimmer ("formas cristalinas / brilhos errantes")
Ndef(\turibuloChimes).fadeTime = 5.0;
Ndef(\turibuloChimes, { |freq=880, cutoff=6800, rq=0.15, amp=0.17, pan=0.0, atk=0.015, rel=3.6, crystal=0.55, drift=0.012, shimmerRate=3.2, t_trig=1|
    var env, exciter, ratios, detunedFreqs, bells, grainDust, starlight, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
    ratios = [1.0, 1.503, 2.011, 2.756, 3.988];
    detunedFreqs = (freq * ratios * LFNoise2.kr(0.25 ! 5).range(1.0 - drift, 1.0 + drift)).clip(120, 15000);

    // Delicate struck glass/silver thurible chimes
    exciter = PinkNoise.ar(0.18) * EnvGen.ar(Env.perc(0.002, 0.045), t_trig, doneAction: 0)
        + Dust2.ar(shimmerRate) * 0.08;
    bells = DynKlank.ar(
        Ref([detunedFreqs, [0.45, 0.32, 0.25, 0.16, 0.11], [3.2, 2.6, 2.1, 1.5, 1.1]]),
        exciter
    ) * 0.22;

    // Autonomous crystalline micro-grains ("brilhos errantes, madidas frescuras")
    grainDust = Impulse.ar(shimmerRate) + Dust.ar(shimmerRate * 1.4);
    starlight = GrainFM.ar(
        2,
        grainDust,
        LFNoise1.kr(0.5).range(0.04, 0.16),
        (freq * Demand.ar(grainDust, 0, Drand([1.0, 1.5, 2.0, 2.5, 3.0], inf))).clip(180, 12000),
        (freq * 2.007).clip(200, 14000),
        crystal * 2.2,
        LFNoise1.kr(0.9).range(-0.75, 0.75)
    ) * 0.38;

    sig = RHPF.ar([bells, DelayC.ar(bells, 0.05, 0.017)] + starlight, 240, 0.5);
    sig = LPF.ar(sig, cutoff.clip(600, 16000)) * (1 / rq.clip(0.08, 0.9).sqrt).clip(1, 2.4) * 0.55;
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1, 1)) } { Pan2.ar(sig, pan.clip(-1, 1)) } * (env * 0.65 + 0.35) * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\turibuloChimesSeq,
    \dur, Pwrand([1.5, 2.25, 3.0, 4.5], [0.30, 0.35, 0.25, 0.10], inf),
    \freq, Prand([587.33, 659.25, 783.99, 880.00, 987.77, 1174.66, 1318.51], inf),
    \cutoff, Pwhite(4800, 11500, inf),
    \rq, Pwhite(0.12, 0.28, inf),
    \atk, Pwhite(0.008, 0.045, inf),
    \rel, Pwhite(2.8, 5.2, inf),
    \pan, Pwhite(-0.7, 0.7, inf),
    \amp, 0.17,
    \t_trig, 1
);
Ndef(\turibuloChimes)[1] = \set -> Pbindef(\turibuloChimesSeq);
Ndef(\turibuloChimes)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.55, 0.86, 0.22)
};
Ndef(\turibuloChimes).set(\wet10, 0.48);
Ndef(\turibuloChimes)[11] = \filter -> { |in|
    CombC.ar(in, 0.8, [0.31, 0.43], 3.4)
};
Ndef(\turibuloChimes).set(\wet11, 0.26);
)

// --- LIVE CODING TWEAKS ---
// === Unsequenced Ndef Parameters: \lunarVelvetMist ===
// Ndef(\lunarVelvetMist).xset(\detune, 0.024); // Wider microtonal beating & nebulous collision
// Ndef(\lunarVelvetMist).xset(\detune, 0.008); // Revert detune to pure subtle drift
// Ndef(\lunarVelvetMist).xset(\incense, 0.82); // Dense sacred incense breath & airy formants
// Ndef(\lunarVelvetMist).xset(\incense, 0.42); // Revert incense breath to balanced mist
// Ndef(\lunarVelvetMist).xset(\subDepth, 0.88); // Deeper subterranean bass & veiled guitar body
// Ndef(\lunarVelvetMist).xset(\subDepth, 0.55); // Revert subterranean depth
// === Sequenced Pbindef Keys: \lunarVelvetMistSeq ===
// Pbindef(\lunarVelvetMistSeq, \dur, Pwhite(7.0, 12.0, inf)); // Ultra-slow suspended lunar breathing
// Pbindef(\lunarVelvetMistSeq, \dur, Pwhite(4.5, 8.0, inf)); // Revert lunar mist durations
// Pbindef(\lunarVelvetMistSeq, \freq, Prand([55.0, 65.41, 73.42, 82.41], inf)); // Darker subterranean register
// Pbindef(\lunarVelvetMistSeq, \freq, Prand([73.42, 82.41, 98.00, 110.00, 65.41, 87.31], inf)); // Revert mist pitches
// Pbindef(\lunarVelvetMistSeq, \cutoff, Pwhite(420, 950, inf)); // Veiled, velvety nocturnal warmth
// Pbindef(\lunarVelvetMistSeq, \cutoff, Pwhite(850, 2200, inf)); // Revert mist filter brightness
// Pbindef(\lunarVelvetMistSeq, \rq, Pwhite(0.09, 0.15, inf)); // Singing resonant formant peaks
// Pbindef(\lunarVelvetMistSeq, \rq, Pwhite(0.16, 0.34, inf)); // Revert mist resonance
// Pbindef(\lunarVelvetMistSeq, \atk, Pwhite(4.0, 6.5, inf), \rel, Pwhite(8.0, 13.0, inf)); // Seamless overlapping clouds
// Pbindef(\lunarVelvetMistSeq, \atk, Pwhite(2.2, 4.2, inf), \rel, Pwhite(5.5, 9.5, inf)); // Revert mist envelope
// Pbindef(\lunarVelvetMistSeq, \pan, Pwhite(-0.75, 0.75, inf)); // Wide horizon mist drift
// Pbindef(\lunarVelvetMistSeq, \pan, Pwhite(-0.35, 0.35, inf)); // Revert mist stereo width
// Pbindef(\lunarVelvetMistSeq, \amp, 0.22); // Bring velvet mist forward
// Pbindef(\lunarVelvetMistSeq, \amp, 0.19); // Revert mist level
// Pbindef(\lunarVelvetMistSeq, \t_trig, Pwrand([1, 0], [0.6, 0.4], inf)); // Occasional un-retriggered drone holds
// Pbindef(\lunarVelvetMistSeq, \t_trig, 1); // Revert steady envelope breathing
// === Effect Slots: \lunarVelvetMist ===
// Ndef(\lunarVelvetMist).set(\wet10, 0.72); // Vast cathedral altar reverberation
// Ndef(\lunarVelvetMist).set(\wet10, 0.42); // Revert cathedral reverb
// Ndef(\lunarVelvetMist).set(\wet11, 0.48); // Floating lunar echo trails
// Ndef(\lunarVelvetMist).set(\wet11, 0.24); // Revert lunar echo trails
// Ndef(\lunarVelvetMist).set(\wet10, 0.0, \wet11, 0.0); // Dry reset for \lunarVelvetMist
// === Unsequenced Ndef Parameters: \turibuloChimes ===
// Ndef(\turibuloChimes).xset(\crystal, 0.95); // Brighter FM constellation harmonics
// Ndef(\turibuloChimes).xset(\crystal, 0.55); // Revert crystal FM index
// Ndef(\turibuloChimes).xset(\drift, 0.028); // Shimmering micro-detuned bell collisions
// Ndef(\turibuloChimes).xset(\drift, 0.012); // Revert chime micro-drift
// Ndef(\turibuloChimes).xset(\shimmerRate, 7.5); // Dense starlight dewdrop shower
// Ndef(\turibuloChimes).xset(\shimmerRate, 3.2); // Revert shimmer density
// === Sequenced Pbindef Keys: \turibuloChimesSeq ===
// Pbindef(\turibuloChimesSeq, \dur, Pexprand(0.6, 2.2, inf)); // Cascading crystalline wind chimes
// Pbindef(\turibuloChimesSeq, \dur, Pwrand([1.5, 2.25, 3.0, 4.5], [0.30, 0.35, 0.25, 0.10], inf)); // Revert chime rhythm
// Pbindef(\turibuloChimesSeq, \freq, Prand([1174.66, 1318.51, 1567.98, 1760.00, 1975.53], inf)); // High celestial constellation register
// Pbindef(\turibuloChimesSeq, \freq, Prand([587.33, 659.25, 783.99, 880.00, 987.77, 1174.66, 1318.51], inf)); // Revert chime register
// Pbindef(\turibuloChimesSeq, \cutoff, Pwhite(2400, 4500, inf)); // Softened frosted-glass chimes
// Pbindef(\turibuloChimesSeq, \cutoff, Pwhite(4800, 11500, inf)); // Revert chime brilliance
// Pbindef(\turibuloChimesSeq, \rq, Pwhite(0.08, 0.13, inf)); // Extra crystalline shimmer emphasis
// Pbindef(\turibuloChimesSeq, \rq, Pwhite(0.12, 0.28, inf)); // Revert chime resonance
// Pbindef(\turibuloChimesSeq, \atk, Pwhite(0.18, 0.55, inf), \rel, Pwhite(4.5, 7.5, inf)); // Bowed glass-harmonica swells
// Pbindef(\turibuloChimesSeq, \atk, Pwhite(0.008, 0.045, inf), \rel, Pwhite(2.8, 5.2, inf)); // Revert struck chime envelope
// Pbindef(\turibuloChimesSeq, \pan, Pseq([-0.85, 0.85, -0.45, 0.45], inf)); // Pendulum thurible swing across stereo field
// Pbindef(\turibuloChimesSeq, \pan, Pwhite(-0.7, 0.7, inf)); // Revert random chime panning
// Pbindef(\turibuloChimesSeq, \amp, 0.21); // Highlight translucent carillons
// Pbindef(\turibuloChimesSeq, \amp, 0.17); // Revert chime level
// Pbindef(\turibuloChimesSeq, \t_trig, Pwrand([1, 0], [0.7, 0.3], inf)); // Sparse distant chimes over continuous FM grains
// Pbindef(\turibuloChimesSeq, \t_trig, 1); // Revert chime triggers
// === Effect Slots: \turibuloChimes ===
// Ndef(\turibuloChimes).set(\wet10, 0.75); // Dissolve chimes into infinite white fog
// Ndef(\turibuloChimes).set(\wet10, 0.48); // Revert chime reverb
// Ndef(\turibuloChimes).set(\wet11, 0.52); // Crystalline prism comb reflections
// Ndef(\turibuloChimes).set(\wet11, 0.26); // Revert chime comb echoes
// Ndef(\turibuloChimes).set(\wet10, 0.0, \wet11, 0.0); // Dry reset for \turibuloChimes
// === Combined Scene Macro Variations ===
// (Ndef(\lunarVelvetMist).xset(\detune, 0.022, \incense, 0.78, \subDepth, 0.85); Ndef(\turibuloChimes).xset(\crystal, 0.88, \shimmerRate, 6.5); Ndef(\lunarVelvetMist).set(\wet10, 0.68); Ndef(\turibuloChimes).set(\wet10, 0.70);); // Scene: "Constelarmente Puras" (dense luminous fog + shimmering microtonal collision)
// (Ndef(\lunarVelvetMist).xset(\detune, 0.008, \incense, 0.42, \subDepth, 0.55); Ndef(\turibuloChimes).xset(\crystal, 0.55, \shimmerRate, 3.2); Ndef(\lunarVelvetMist).set(\wet10, 0.42, \wet11, 0.24); Ndef(\turibuloChimes).set(\wet10, 0.48, \wet11, 0.26);); // Revert Scene to initial equilibrium

