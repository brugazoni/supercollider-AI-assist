// PERFORMANCE BENCHMARK: Qwen 4 Max (openrouter:qwen/qwen4-max)
// Date: 2026-11-23T12:58:06.578741+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// === FLUXO DE CONSCIÊNCIA: borboleta → livro → ponta de cigarro → hipopótamo invisível sobre gelo infinito ===
// Camadas entrando sem cortar nada: lâminas de gelo, cascos granulares acelerando, sombras dos séculos, sopro glacial.

// 1) Lâminas de gelo raspando num cristal instável
Ndef(\laminaGelo, { |freq=1800, cutoff=3200, rq=0.12, amp=0.11, pan=0, atk=0.02, rel=1.2, t_trig=1, scrape=7, instability=0.35|
	var env, drift, blade, exc, crystal, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
	drift = LFNoise1.kr(0.4).range(0.8, 1.25);
	blade = BPF.ar(
		WhiteNoise.ar(0.6) * LFNoise1.kr(scrape.clip(0.5, 40)).range(0.1, 1.0),
		(cutoff * drift).clip(200, 12000),
		rq.clip(0.05, 1.0)
	) * 3.0;
	exc = Dust.ar(scrape.clip(0.5, 60) * 1.5) * instability.clip(0.0, 1.0);
	crystal = Ringz.ar(exc, [freq, freq * 2.76, freq * 5.41], [1.6, 0.9, 0.45]);
	crystal = Splay.ar(crystal, 0.7) * 0.45;
	sig = Pan2.ar(blade * env, pan) + crystal;
	sig = LeakDC.ar(sig).tanh * amp;
	sig;
}).fadeTime_(3).play;

Pbindef(\laminaGeloSeq,
	\dur, Pseq([0.75, 0.5, 0.25, 1.0, 0.375, 0.625, 0.25, 1.5], inf),
	\freq, Pseq([1800, 2350, 1560, 3100, 2050, 1240, 2780], inf),
	\cutoff, Pseq([2600, 4200, 1900, 5200, 3100, 1500], inf),
	\rq, Pwhite(0.06, 0.22, inf),
	\scrape, Pseq([4, 9, 16, 6, 24, 11, 30, 5], inf),
	\instability, Pwhite(0.15, 0.7, inf),
	\rel, Pwhite(0.5, 2.2, inf),
	\amp, Pexprand(0.06, 0.13, inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\t_trig, 1
);
Ndef(\laminaGelo)[1] = \set -> Pbindef(\laminaGeloSeq);

// 2) Estalidos granulares irregulares que aceleram como cascos num espelho congelado
Ndef(\cascosEspelho, { |freq=520, amp=0.13, pan=0, atk=0.005, rel=0.35, t_trig=1, hoofRate=6, grainDur=0.03, spread=0.8, mirror=0.25|
	var env, dust, pitch, grains, refl, sig, accent;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -6), t_trig, doneAction: 0);
	dust = Dust.ar(hoofRate.clip(0.5, 90));
	pitch = TRand.ar(freq * 0.5, freq * 2.4, dust).clip(60, 9000);
	grains = GrainSin.ar(2, dust, grainDur.clip(0.004, 0.2), pitch, TRand.ar(-1, 1, dust) * spread.clip(0.0, 1.0), -1, 512);
	accent = 0.55 + (env * 0.45);
	grains = grains * accent;
	refl = CombC.ar(grains, 0.06, LFNoise1.kr(0.2).range(0.012, 0.048), 0.55);
	sig = grains + (refl * mirror.clip(0.0, 0.9));
	sig = LeakDC.ar(sig).tanh;
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp) } { Pan2.ar(sig, pan, amp) };
}).fadeTime_(2).play;

Pbindef(\cascosEspelhoSeq,
	// galope que se adensa e depois rarefaz sobre o espelho
	\dur, Pseq([0.5, 0.5, 0.375, 0.25, 0.1875, 0.125, 0.125, 0.25, 0.5, 1.0], inf),
	\hoofRate, Pseq([4, 7, 12, 20, 34, 55, 70, 28, 9, 3], inf),
	\freq, Pseq([520, 640, 780, 910, 1180, 1460, 880, 610, 430, 320], inf),
	\grainDur, Pseq([0.05, 0.04, 0.03, 0.022, 0.016, 0.012, 0.01, 0.03, 0.06, 0.09], inf),
	\mirror, Pseq([0.15, 0.2, 0.3, 0.42, 0.5, 0.6, 0.55, 0.35, 0.2, 0.1], inf),
	\spread, Pwhite(0.5, 1.0, inf),
	\amp, Pexprand(0.07, 0.15, inf),
	\pan, Pwhite(-0.5, 0.5, inf),
	\t_trig, 1
);
Ndef(\cascosEspelho)[1] = \set -> Pbindef(\cascosEspelhoSeq);

// 3) Os séculos desfilando como sombras apressadas sob céu cor de chumbo
Ndef(\seculosSombra, { |freq=65.4, amp=0.12, pan=0, atk=0.06, rel=3.2, t_trig=1, cutoff=420, rq=0.3, shadow=0.3|
	var env, body, lead, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
	body = (SinOscFB.ar(freq, 0.3) * 0.5) + (Pulse.ar(freq * 0.5, 0.4) * 0.2);
	lead = BPF.ar(PinkNoise.ar(0.3), (cutoff * 2).clip(80, 8000), rq.clip(0.05, 1.0)) * shadow.clip(0.0, 1.0) * 3.0;
	sig = RLPF.ar(body + lead, cutoff.clip(60, 6000), rq.clip(0.05, 1.0));
	sig = Pan2.ar(sig * env * amp, pan);
	LeakDC.ar(sig);
}).fadeTime_(4).play;

Pbindef(\seculosSombraSeq,
	\dur, Pseq([2.0, 1.5, 1.0, 0.75, 1.5, 3.0], inf),
	\freq, Pseq([65.4, 61.7, 49.0, 73.4, 55.0, 43.65], inf),
	\cutoff, Pseq([380, 520, 300, 640, 440, 260], inf),
	\shadow, Pwhite(0.15, 0.55, inf),
	\rel, Pseq([2.4, 3.0, 1.8, 4.0], inf),
	\amp, Pexprand(0.08, 0.14, inf),
	\pan, Pseq([-0.6, 0.4, -0.2, 0.6, 0.0], inf),
	\t_trig, 1
);
Ndef(\seculosSombra)[1] = \set -> Pbindef(\seculosSombraSeq);

// 4) Dissolução num sopro glacial harmônico — a monótona canção da eternidade
Ndef(\soproGlacial, { |freq=110, amp=0.13, cutoff=900, rq=0.4, pan=0, breath=0.07, atk=0.6, rel=5.0, t_trig=1|
	var env, sweep, wind, harmonics, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
	sweep = SinOsc.kr(breath.clip(0.01, 1.0)).range(0.55, 1.4);
	wind = PinkNoise.ar(0.5) + BrownNoise.ar(0.35);
	wind = RLPF.ar(wind, (cutoff * sweep).clip(60, 12000), rq.clip(0.05, 1.0));
	wind = wind * (0.6 + LFNoise1.kr(0.9).range(0.0, 0.5));
	harmonics = Mix.fill(4, { |i|
		SinOsc.ar(
			freq * (i + 1) * (1 + LFNoise1.kr(0.06).range(0.0, 0.004)),
			0,
			0.16 / (i + 1)
		)
	});
	sig = Pan2.ar(wind * 0.9, SinOsc.kr(0.03).range(-0.6, 0.6)) + Pan2.ar(harmonics, pan, 0.8);
	sig = LeakDC.ar(sig) * amp * (0.5 + (env * 0.5));
	sig;
}).fadeTime_(6).play;

Pbindef(\soproGlacialSeq,
	\dur, Pseq([8, 6, 10, 7], inf),
	\freq, Pseq([110, 98, 146.83, 130.81], inf),
	\cutoff, Pseq([700, 1150, 520, 980], inf),
	\breath, Pseq([0.05, 0.08, 0.035, 0.06], inf),
	\rel, Pseq([5.0, 6.5, 4.0, 7.0], inf),
	\amp, Pexprand(0.09, 0.15, inf),
	\pan, Pwhite(-0.35, 0.35, inf),
	\t_trig, 1
);
Ndef(\soproGlacial)[1] = \set -> Pbindef(\soproGlacialSeq);

// === ESPAÇO: planície de gelo infinito ===
Ndef(\laminaGelo)[10] = \filter -> { |in| FreeVerb2.ar(in[0], in[1], 0.85, 0.8, 0.35) };
Ndef(\laminaGelo).set(\wet10, 0.32);

Ndef(\cascosEspelho)[10] = \filter -> { |in| FreeVerb2.ar(in[0], in[1], 0.7, 0.65, 0.45) };
Ndef(\cascosEspelho).set(\wet10, 0.28);

Ndef(\seculosSombra)[10] = \filter -> { |in| FreeVerb2.ar(in[0], in[1], 0.95, 0.85, 0.25) };
Ndef(\seculosSombra).set(\wet10, 0.4);

Ndef(\soproGlacial)[10] = \filter -> { |in| GVerb.ar(Mix(in), 90, 6, 0.5, 0.5, 15, 0.7, 0.25, 0.4, 120) };
Ndef(\soproGlacial).set(\wet10, 0.45);

// Rollback:
// Pbindef(\laminaGeloSeq).stop; Ndef(\laminaGelo).clear(4);
// Pbindef(\cascosEspelhoSeq).stop; Ndef(\cascosEspelho).clear(4);
// Pbindef(\seculosSombraSeq).stop; Ndef(\seculosSombra).clear(4);
// Pbindef(\soproGlacialSeq).stop; Ndef(\soproGlacial).clear(6);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// ============================================================================
// CORTIÇO AO AMANHECER → PEDREIRA EM CLÍMAX → CREPÚSCULO PORTUÁRIO
// Arco narrativo em três seções contrastantes (~33s + fades)
// Camadas novas coexistem com \cascosEspelho, \laminaGelo, \seculosSombra, \soproGlacial
// ============================================================================

// --- Roteamento compartilhado (idempotente) ---
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };
if(~corticoGrp.isNil or: { ~corticoGrp.nodeID.isNil }) { ~corticoGrp = Group.head(s.defaultGroup); };

// --- VOZ 1: bicas d'água nos tanques de pedra + roupa ensaboada batida na madeira ---
SynthDef(\tanqueBica, { |out=0, freq=320, amp=0.15, pan=0, atk=0.004, rel=0.4, splash=0.5, cutoff=2400, rq=0.3|
	var env, knockEnv, waterEnv, wood, water, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	knockEnv = EnvGen.ar(Env.perc(0.001, 0.07, 1, -7));
	waterEnv = EnvGen.ar(Env.perc(0.012, (rel * 1.6).clip(0.05, 6.0), 1, -3));
	wood = SinOsc.ar(freq, 0, 0.55)
		+ (BPF.ar(WhiteNoise.ar(0.7), (freq * 3.1).clip(40, 18000), rq.clip(0.05, 1.0)) * 1.6);
	water = RHPF.ar(PinkNoise.ar(0.5), cutoff.clip(40, 18000), rq.clip(0.05, 1.0)) * splash;
	sig = LeakDC.ar((wood * knockEnv) + (water * waterEnv * 0.7)).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

// --- VOZ 2: estrondo surdo das cargas de dinamite na pedreira ---
SynthDef(\pedreiraBoom, { |out=0, freq=52, amp=0.2, pan=0, atk=0.006, rel=2.4, cutoff=300, rq=0.4, dust=0.4|
	var env, crackEnv, rubbleEnv, sub, blast, crack, rubble, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	crackEnv = EnvGen.ar(Env.perc(0.001, 0.09, 1, -8));
	rubbleEnv = EnvGen.ar(Env.perc(0.06, (rel * 1.3).clip(0.1, 8.0), 1, -3));
	sub = SinOsc.ar(freq, 0, 0.7) + SinOsc.ar(freq * 1.5, 0, 0.28);
	blast = RLPF.ar(BrownNoise.ar(0.9) + WhiteNoise.ar(0.25), cutoff.clip(40, 18000), rq.clip(0.05, 1.0));
	crack = BPF.ar(WhiteNoise.ar(0.45), 1700, 0.3) * crackEnv;
	rubble = LPF.ar(PinkNoise.ar(0.5), 2600) * dust * rubbleEnv;
	sig = LeakDC.ar(((sub + blast) * env * 0.6) + crack + (rubble * env)).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

// --- VOZ 3: marrões de aço contra o granito (agudo) / bronze na torre escura (grave) ---
SynthDef(\bronzeMarrao, { |out=0, freq=440, amp=0.12, pan=0, atk=0.002, rel=2.0, shine=1.0, rq=0.2|
	var env, strikeEnv, ratios, partials, strike, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	strikeEnv = EnvGen.ar(Env.perc(0.001, 0.035, 1, -8));
	ratios = [1.0, 2.01, 2.98, 4.16, 5.43];
	partials = Array.fill(5, { |i|
		SinOsc.ar(freq * ratios[i], 0, 1.0 / (i + 1.7))
	}).sum;
	strike = BPF.ar(WhiteNoise.ar(0.5), (freq * 4.0).clip(40, 18000), rq.clip(0.05, 1.0)) * strikeEnv * shine;
	sig = LeakDC.ar((partials * 0.5) + strike).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env);
}).add;

// --- TEXTURA CONTÍNUA A: rumor quente de vozes, risadas e pregões ---
Ndef(\corticoRumor, { |amp=0.10, cutoff=900, murmur=3.5, warmth=1.0|
	var mur, voices, air, sig;
	mur = LFNoise1.kr(murmur).range(0.25, 1.0) * SinOsc.kr(0.06).range(0.7, 1.0);
	voices = Mix(BPF.ar(PinkNoise.ar(0.6), [380, 620, 900] * warmth.clip(0.5, 2.0), 0.12)) * 2.4;
	air = LPF.ar(BrownNoise.ar(0.35), cutoff.clip(40, 18000));
	sig = [voices + air, DelayC.ar(voices, 0.06, 0.023) + air];
	sig * mur * amp;
});

// --- TEXTURA CONTÍNUA B: garoa fina, lanternas amarelas e o mar mastigando o cais ---
Ndef(\garoaCais, { |amp=0.06, cutoff=700, tide=0.09, drizzle=0.3|
	var swell, sea, rain, sig;
	swell = SinOsc.kr(tide).range(0.3, 1.0);
	sea = RLPF.ar(
		BrownNoise.ar(0.5) + PinkNoise.ar(0.3),
		(cutoff * SinOsc.kr(0.05).range(0.7, 1.4)).clip(40, 18000),
		0.5
	);
	rain = RHPF.ar(WhiteNoise.ar(0.14), 3600, 0.6) * LFNoise1.kr(4.5).range(0.2, 1.0) * drizzle;
	sig = [sea + rain, DelayC.ar(sea, 0.08, SinOsc.kr(0.13).range(0.01, 0.05)) + rain];
	sig * swell * amp;
});

// --- SUBMIX MESTRE com espacialização e limitador de segurança ---
Ndef(\safetyLimiter, {
	var dry, texA, texB, sig, wet;
	dry = In.ar(~synthBus, 2);
	texA = Ndef.ar(\corticoRumor, 2);
	texB = Ndef.ar(\garoaCais, 2);
	sig = dry + texA + texB;
	wet = FreeVerb2.ar(sig[0], sig[1], 0.65, 0.82, 0.3);
	sig = sig + (wet * 0.35);
	Out.ar(0, Limiter.ar(LeakDC.ar(sig), 0.85));
}).play;

// --- LINHA DO TEMPO AUTO-CONCLUÍDA ---
Tdef(\masterScore, {
	s.sync;

	Ndef(\corticoRumor).fadeTime = 3.0;
	Ndef(\garoaCais).fadeTime = 4.0;
	Ndef(\safetyLimiter).fadeTime = 2.0;
	Ndef(\corticoRumor).set(\amp, 0.10, \murmur, 3.5, \warmth, 1.0, \cutoff, 900);
	Ndef(\garoaCais).set(\amp, 0.02, \drizzle, 0.10, \tide, 0.11, \cutoff, 800);

	// ===== SEÇÃO I — DESPERTAR LÍQUIDO: bicas e madeira batida (0–9s) =====
	Pbindef(\bicaTanqueSeq,
		\instrument, \tanqueBica,
		\out, ~synthBus,
		\group, ~corticoGrp,
		\dur, Pseq([0.5, 0.25, 0.25, 0.5, 0.75], inf),
		\freq, Pseq([320, 260, 392, 294, 220, 349], inf),
		\splash, Pwhite(0.3, 0.85, inf),
		\cutoff, Pseq([2200, 3000, 1800, 2600], inf),
		\rel, Pseq([0.35, 0.25, 0.3, 0.5], inf),
		\amp, Pexprand(0.10, 0.18, inf),
		\pan, Pwhite(-0.6, 0.6, inf)
	).play;
	9.0.wait;

	// ===== SEÇÃO II — CLÍMAX POLIRRÍTMICO: dinamite + marrões de aço (9–19s) =====
	Pbindef(\pedreiraSeq,
		\instrument, \pedreiraBoom,
		\out, ~synthBus,
		\group, ~corticoGrp,
		\dur, Pseq([3.0, 2.0, 4.0, 2.5], inf),
		\freq, Pseq([48, 55, 41.2, 52], inf),
		\cutoff, Pseq([260, 420, 190, 340], inf),
		\rq, 0.4,
		\dust, Pwhite(0.3, 0.7, inf),
		\rel, Pseq([2.6, 2.0, 3.4, 2.2], inf),
		\amp, Pexprand(0.16, 0.24, inf),
		\pan, Pwhite(-0.3, 0.3, inf)
	).play;

	Pbindef(\marraoSeq,
		\instrument, \bronzeMarrao,
		\out, ~synthBus,
		\group, ~corticoGrp,
		\dur, Pseq([0.375, 0.375, 0.25, 0.5, 0.375], inf),
		\freq, Pseq([1560, 2093, 1760, 2349, 1975], inf),
		\rel, Pwhite(0.25, 0.6, inf),
		\shine, Pwhite(0.8, 1.6, inf),
		\amp, Pexprand(0.05, 0.10, inf),
		\pan, Pwhite(-0.85, 0.85, inf)
	).play;

	Pbindef(\bicaTanqueSeq,
		\dur, Pseq([0.25, 0.25, 0.125, 0.25, 0.5], inf),
		\amp, Pexprand(0.12, 0.20, inf),
		\splash, Pwhite(0.5, 1.0, inf)
	);
	Ndef(\corticoRumor).xset(\amp, 0.12, \murmur, 6.0, \warmth, 1.35, \cutoff, 1400);
	Ndef(\garoaCais).xset(\amp, 0.05, \drizzle, 0.2);
	10.0.wait;

	// ===== SEÇÃO III — EPÍLOGO NOTURNO: bronze na torre e mar no cais (19–29s) =====
	Pbindef(\pedreiraSeq).stop;
	Pbindef(\marraoSeq,
		\dur, Pseq([3.0, 2.0, 4.0], inf),
		\freq, Pseq([196, 146.83, 164.81, 130.81], inf),
		\rel, Pseq([4.5, 3.5, 5.0, 4.0], inf),
		\shine, 0.22,
		\amp, 0.11,
		\pan, Pseq([-0.2, 0.25, 0.0], inf)
	);
	Pbindef(\bicaTanqueSeq,
		\dur, Pseq([1.5, 2.0, 2.5], inf),
		\freq, Pseq([220, 174.6, 196], inf),
		\splash, 0.9,
		\cutoff, 1500,
		\rel, 1.2,
		\amp, Pexprand(0.03, 0.06, inf)
	);
	Ndef(\corticoRumor).xset(\amp, 0.04, \murmur, 1.2, \warmth, 0.7, \cutoff, 620);
	Ndef(\garoaCais).xset(\amp, 0.11, \drizzle, 0.65, \tide, 0.07, \cutoff, 620);
	10.0.wait;

	// ===== DISSOLUÇÃO: apenas as camadas deste bloco =====
	Pbindef(\bicaTanqueSeq).stop;
	Pbindef(\marraoSeq).stop;
	Pbindef(\pedreiraSeq).stop;
	Ndef(\corticoRumor).clear(6);
	Ndef(\garoaCais).clear(6);
	6.0.wait;
	Ndef(\safetyLimiter).clear(4);
	4.5.wait;
	if(~corticoGrp.notNil) { ~corticoGrp.free; ~corticoGrp = nil; };
}).play;

// Rollback manual:
// Tdef(\masterScore).stop;
// Pbindef(\bicaTanqueSeq).stop; Pbindef(\pedreiraSeq).stop; Pbindef(\marraoSeq).stop;
// Ndef(\corticoRumor).clear(4); Ndef(\garoaCais).clear(4); Ndef(\safetyLimiter).clear(4);
)


// ROUND 03 | MODE: DESIGN | STATUS: FIXED
(
// =====================================================================
// CAATINGA A PINO — corda ressecada (Zona 1), miragem de mormaço (Zona 2)
// e trovoada seca disparável. MIDI polifônico + GUI paginada.
// =====================================================================
~cc = (
	vol1: 7, lpf1: 74, hpf1: 75, pan1: 10, tension1: 71,
	vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, shimmer2: 72,
	heat: 1, thunderVol: 73, thunderDecay: 76,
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

	~ccVals = (
		vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84, tension1: 0.55,
		vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96, shimmer2: 0.45,
		heat: 0.5, thunderVol: 0.5, thunderDecay: 2.2,
		fxMix: 0.25, fxDecay: 2.5
	);

	~specs = (
		vol1: ControlSpec(0, 1, \lin, 0.001),
		lpf1: ControlSpec(120, 14000, \exp, 1),
		hpf1: ControlSpec(20, 2000, \exp, 1),
		pan1: ControlSpec(-1, 1, \lin, 0.01),
		tension1: ControlSpec(0, 1, \lin, 0.001),
		min1: ControlSpec(0, 127, \lin, 1),
		max1: ControlSpec(0, 127, \lin, 1),
		vol2: ControlSpec(0, 1, \lin, 0.001),
		lpf2: ControlSpec(120, 14000, \exp, 1),
		hpf2: ControlSpec(20, 2000, \exp, 1),
		pan2: ControlSpec(-1, 1, \lin, 0.01),
		shimmer2: ControlSpec(0, 1, \lin, 0.001),
		min2: ControlSpec(0, 127, \lin, 1),
		max2: ControlSpec(0, 127, \lin, 1),
		heat: ControlSpec(0, 1, \lin, 0.001),
		thunderVol: ControlSpec(0, 1, \lin, 0.001),
		thunderDecay: ControlSpec(0.3, 7.0, \lin, 0.01),
		fxMix: ControlSpec(0, 1, \lin, 0.001),
		fxDecay: ControlSpec(0.2, 8.0, \lin, 0.01)
	);

	~buses = IdentityDictionary.new;
	~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
	~masterBus = Bus.audio(s, 2);
	~synthGroup = Group.new(s);
	~fxGroup = Group.after(~synthGroup);

	// ---------- ZONA 1: corda ressecada e estaladiça sob tensão ----------
	SynthDef(\cordaSecaVoice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35,
		lpf=3500, hpf=60, pan=0.0, tension=0.55, heat=0.5|
		var env, burst, dt, decayT, coef, strA, strB, crack, sig, rq, wobble, amp;
		env = EnvGen.kr(Env.adsr(0.001, 0.28, 0.42, 0.85), gate, doneAction: 2);
		wobble = SinOsc.kr(0.7 + (heat * 5.0)).range(1.0 - (heat * 0.006), 1.0 + (heat * 0.006));
		dt = freq.clip(28, 4000).reciprocal * wobble;
		decayT = (0.12 + (tension * 1.5)).clip(0.05, 3.0);
		coef = (0.02 + ((1.0 - tension) * 0.35)).clip(0.01, 0.6);
		burst = WhiteNoise.ar(1) * EnvGen.kr(Env.perc(0.0004, 0.006 + (tension * 0.02)));
		strA = Pluck.ar(burst, Impulse.kr(0), 0.1, dt, decayT, coef);
		strB = Pluck.ar(burst * 0.7, Impulse.kr(0), 0.1, dt * 1.004, decayT * 0.7, coef);
		crack = BPF.ar(WhiteNoise.ar(1), (freq * 6.3).clip(200, 11000), 0.18)
			* EnvGen.kr(Env.perc(0.0006, 0.022 + (tension * 0.03))) * (1.2 + (tension * 2.4));
		sig = ((strA + strB) * 3.2) + (crack * 0.35);
		sig = (sig * (1.0 + (tension * 1.4))).tanh;
		rq = (0.55 - (tension * 0.4)).clip(0.05, 1.0);
		sig = RHPF.ar(sig, hpf.clip(20, 4000), 0.75);
		sig = RLPF.ar(sig, lpf.clip(40, 18000), rq);
		sig = LeakDC.ar(sig);
		amp = vol * vel.linlin(0, 1, 0.35, 1.0) * env;
		Out.ar(out, Pan2.ar(sig * amp, pan.clip(-1, 1)));
	}).add;

	// ---------- ZONA 2: miragem térmica cintilante (FM + tremor) ----------
	SynthDef(\miragemVoice, { |out=0, freq=440, gate=1, vel=0.7, vol=0.30,
		lpf=4500, hpf=120, pan=0.0, shimmer=0.45, heat=0.5|
		var env, idx, mod, car, air, trem, drift, sig, amp, rq;
		env = EnvGen.kr(Env.adsr(0.55, 0.5, 0.72, 2.4), gate, doneAction: 2);
		idx = (shimmer * 2.6) + (vel * 1.8) + (heat * 0.8);
		mod = SinOsc.ar(freq * 1.4142) * (freq * idx)
			* SinOsc.kr(0.31 + (heat * 3.4)).range(0.35, 1.0);
		car = SinOsc.ar(freq + mod)
			+ (SinOsc.ar((freq * 2.004) + (mod * 0.5)) * 0.28)
			+ (SinOsc.ar(freq * 0.5) * 0.18);
		air = BPF.ar(PinkNoise.ar(0.3), (freq * 3.1).clip(200, 12000), 0.28)
			* (1.5 + (shimmer * 4.0));
		trem = SinOsc.kr(3.5 + (heat * 11.0)).range(0.5, 1.0);
		drift = SinOsc.kr(0.13 + (heat * 0.4)).range(-0.25, 0.25);
		sig = (car + air) * trem;
		rq = (0.8 - (shimmer * 0.5)).clip(0.05, 1.0);
		sig = RHPF.ar(sig, hpf.clip(20, 4000), 0.8);
		sig = RLPF.ar(sig, (lpf * (0.75 + (shimmer * 0.6))).clip(40, 18000), rq);
		sig = LeakDC.ar(sig).tanh;
		amp = vol * vel.linlin(0, 1, 0.4, 1.0) * env;
		Out.ar(out, Pan2.ar(sig * amp, (pan + drift).clip(-1, 1)));
	}).add;

	// ---------- TROVOADA SECA: estalo + ronco de cascalho ----------
	SynthDef(\trovaoSeco, { |out=0, amp=0.5, decay=2.2, vel=0.9, pan=0.0, tone=1.0|
		var crackEnv, bodyEnv, sweep, crack, rumble, sub, sig, total;
		total = decay.clip(0.3, 7.0);
		crackEnv = EnvGen.ar(Env.perc(0.0008, 0.055 + (vel * 0.05), 1, -6));
		bodyEnv = EnvGen.ar(Env([0, 1, 0.42, 0.0], [0.012, total * 0.32, total * 0.66], [-3, -4]),
			doneAction: 2);
		sweep = EnvGen.ar(Env([1600, 110], [total * 0.9], \exp)).clip(40, 18000);
		crack = HPF.ar(WhiteNoise.ar(1), (1400 * tone).clip(40, 18000)) * crackEnv * 1.1;
		rumble = LPF.ar(BrownNoise.ar(0.9) + PinkNoise.ar(0.5), sweep) * bodyEnv * 2.2;
		sub = SinOsc.ar(EnvGen.ar(Env([78, 38], [total * 0.7], \exp)).clip(20, 200))
			* bodyEnv * 0.55;
		sig = (crack + rumble + sub).tanh;
		sig = LeakDC.ar(sig);
		Out.ar(out, Pan2.ar(sig * amp * vel.linlin(0, 1, 0.5, 1.0), pan.clip(-1, 1)));
	}).add;

	// ---------- MASTER FX ----------
	SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
		var dry, room, wet, air, sig;
		dry = In.ar(inBus, 2);
		room = (fxDecay / 8.0).clip(0.05, 0.98);
		wet = FreeVerb2.ar(dry[0], dry[1], 1.0, room, 0.45);
		air = AllpassC.ar(wet, 0.06, [0.017, 0.023], 0.9);
		wet = (wet * 0.75) + (air * 0.25);
		sig = (dry * (1.0 - fxMix.clip(0, 1))) + (wet * fxMix.clip(0, 1) * 1.1);
		sig = Limiter.ar(LeakDC.ar(sig), 0.9, 0.01);
		Out.ar(out, sig);
	}).add;

	s.sync;

	~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
		\inBus, ~masterBus.index, \out, 0,
		\fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
	]);

	~notes = Array.fill(2, { Array.newClear(128) });

	~zoneFor = { |num, chan|
		if(chan == 1) { 1 } {
			if(chan == 0) { 0 } {
				if(num < 60) { 0 } { 1 }
			}
		}
	};

	~fireThunder = { |vel, pan|
		Synth.head(~synthGroup, \trovaoSeco, [
			\out, ~masterBus.index,
			\amp, ~buses[\thunderVol].asMap,
			\decay, ~buses[\thunderDecay].asMap,
			\vel, vel.clip(0.05, 1.0),
			\pan, pan ? 0.0,
			\tone, 0.7 + 0.9.rand
		]);
	};

	~startNote = { |num, vel, chan|
		var zone, syn, v;
		v = (vel / 127).clip(0.02, 1.0);
		if((chan == 9) or: { num < ~ccVals[\min1] }) {
			~fireThunder.(v, 0.5.rand2);
		} {
			zone = ~zoneFor.(num, chan);
			if(~notes[zone][num].notNil) { ~notes[zone][num].set(\gate, 0); };
			if(zone == 0) {
				syn = Synth.head(~synthGroup, \cordaSecaVoice, [
					\out, ~masterBus.index, \freq, num.midicps, \gate, 1, \vel, v,
					\vol, ~buses[\vol1].asMap, \lpf, ~buses[\lpf1].asMap,
					\hpf, ~buses[\hpf1].asMap, \pan, ~buses[\pan1].asMap,
					\tension, ~buses[\tension1].asMap, \heat, ~buses[\heat].asMap
				]);
			} {
				syn = Synth.head(~synthGroup, \miragemVoice, [
					\out, ~masterBus.index, \freq, num.midicps, \gate, 1, \vel, v,
					\vol, ~buses[\vol2].asMap, \lpf, ~buses[\lpf2].asMap,
					\hpf, ~buses[\hpf2].asMap, \pan, ~buses[\pan2].asMap,
					\shimmer, ~buses[\shimmer2].asMap, \heat, ~buses[\heat].asMap
				]);
			};
			~notes[zone][num] = syn;
		};
	};

	~stopNote = { |num|
		~notes.do { |arr, z|
			if(arr[num].notNil) { arr[num].set(\gate, 0); arr[num] = nil; };
		};
	};

	~panicLocal = {
		~notes.do { |arr, z|
			arr.do { |syn, i| if(syn.notNil) { syn.set(\gate, 0); }; };
			~notes[z] = Array.newClear(128);
		};
	};

	MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
		~startNote.(num, vel, chan);
	}, srcID: ~myUid);

	MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
		~stopNote.(num);
	}, srcID: ~myUid);

	MIDIdef.touch(\designTouch, { |val, chan, src|
		var v;
		v = (val / 127).clip(0, 1);
		if(chan == 0) {
			~ccVals[\tension1] = v; ~buses[\tension1].set(v);
		} {
			~ccVals[\shimmer2] = v; ~buses[\shimmer2].set(v);
		};
		~ccVals[\heat] = v; ~buses[\heat].set(v);
		defer {
			[\tension1, \shimmer2, \heat].do { |k, i|
				if(~widgets.notNil and: { ~widgets[k].notNil }) {
					~widgets[k].do { |pair, j|
						pair[0].value_(~specs[k].unmap(~ccVals[k]));
						pair[1].string_(~ccVals[k].round(0.01).asString);
					};
				};
			};
		};
	}, srcID: ~myUid);

	// FIX: MIDIdef has no *polyTouch convenience constructor in vanilla SC;
	// use the generic constructor with msgType \polyTouch instead.
	MIDIdef(\designPolyTouch, { |val, num, chan, src|
		var v;
		v = (val / 127).clip(0, 1);
		if(~notes[0][num].notNil) { ~notes[0][num].set(\tension, v); };
		if(~notes[1][num].notNil) { ~notes[1][num].set(\shimmer, v); };
	}, \polyTouch, ~myUid);

	~ccKeyByNum = IdentityDictionary.new;
	~cc.keysValuesDo { |k, n| ~ccKeyByNum[n] = k; };

	MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
		var key, spec, v;
		key = ~ccKeyByNum[ccNum];
		if(key.notNil) {
			spec = ~specs[key];
			v = spec.map(val / 127);
			~ccVals[key] = v;
			~buses[key].set(v);
			defer {
				if(~widgets.notNil and: { ~widgets[key].notNil }) {
					~widgets[key].do { |pair, i|
						pair[0].value_(spec.unmap(v));
						pair[1].string_(v.round(0.01).asString);
					};
				};
			};
		};
	}, srcID: ~myUid);

	// ================= GUI PAGINADA =================
	defer {
		var win, pages, pageBtns, showPage, mkSlider, mkNoteBtn, mkTitle, noteSets;

		~widgets = IdentityDictionary.new;

		win = Window("CAATINGA A PINO — corda seca / miragem / trovoada", Rect(90, 90, 660, 430));
		~mainWin = win;
		win.view.background_(Color.fromHexString("#1A1A24"));

		mkTitle = { |parent, txt, rect, size, col|
			StaticText(parent, rect).string_(txt).stringColor_(col)
				.font_(Font("Helvetica", size, true));
		};

		mkTitle.(win.view, "SOL A PINO  ·  mandacaru crispado  ·  mormaço trêmulo",
			Rect(12, 6, 630, 22), 13, Color.fromHexString("#E8B04B"));

		pageBtns = ["1 · CORDA SECA", "2 · MIRAGEM", "3 · TROVOADA / FX"].collect { |label, i|
			var b;
			b = Button(win.view, Rect(12 + (i * 210), 32, 200, 26));
			b.states_([
				[label, Color.fromHexString("#DDDDDD"), Color.fromHexString("#2C2C3A")],
				[label, Color.fromHexString("#14141C"), Color.fromHexString("#E8B04B")]
			]);
			b;
		};

		pages = 3.collect { |i|
			CompositeView(win.view, Rect(0, 66, 660, 364)).background_(Color.fromHexString("#1A1A24"));
		};

		mkSlider = { |parent, key, label, y|
			var spec, lbl, sl, txt;
			spec = ~specs[key];
			lbl = StaticText(parent, Rect(16, y, 150, 22)).string_(label)
				.stringColor_(Color.fromHexString("#C9C9D6")).font_(Font("Helvetica", 11));
			sl = Slider(parent, Rect(170, y, 380, 22)).value_(spec.unmap(~ccVals[key]));
			sl.background_(Color.fromHexString("#2C2C3A"));
			sl.knobColor_(Color.fromHexString("#E8B04B"));
			txt = StaticText(parent, Rect(558, y, 86, 22)).string_(~ccVals[key].round(0.01).asString)
				.stringColor_(Color.fromHexString("#8FD6C0")).font_(Font("Helvetica", 11));
			sl.action_({ |v|
				var mapped;
				mapped = spec.map(v.value);
				~ccVals[key] = mapped;
				~buses[key].set(mapped);
				if(~widgets[key].notNil) {
					~widgets[key].do { |pair, i|
						pair[0].value_(spec.unmap(mapped));
						pair[1].string_(mapped.round(0.01).asString);
					};
				};
			});
			~widgets[key] = (~widgets[key] ? []) ++ [[sl, txt]];
			sl;
		};

		mkNoteBtn = { |parent, num, chan, x, y, label|
			var b;
			b = Button(parent, Rect(x, y, 92, 34));
			b.states_([[label, Color.fromHexString("#EDEDED"), Color.fromHexString("#3A3A4C")]]);
			b.action_({ |v|
				~startNote.(num, 100, chan);
				AppClock.sched(0.75, { ~stopNote.(num); nil });
			});
			b;
		};

		// ---- PÁGINA 1 ----
		mkTitle.(pages[0], "ZONA 1 · corda ressecada sob tensão (canal 1 / notas < 60)",
			Rect(16, 6, 620, 20), 12, Color.fromHexString("#8FD6C0"));
		mkSlider.(pages[0], \vol1, "Volume", 36);
		mkSlider.(pages[0], \lpf1, "LPF (secura)", 66);
		mkSlider.(pages[0], \hpf1, "HPF (poeira)", 96);
		mkSlider.(pages[0], \pan1, "Pan", 126);
		mkSlider.(pages[0], \tension1, "Tensão / estalo", 156);
		mkSlider.(pages[0], \heat, "Mormaço (global)", 186);
		mkTitle.(pages[0], "Toque (fallback sem hardware MIDI):", Rect(16, 222, 400, 18), 11,
			Color.fromHexString("#C9C9D6"));
		[36, 43, 48, 55, 60].do { |num, i|
			mkNoteBtn.(pages[0], num, 0, 16 + (i * 100), 246, num.asString);
		};
		mkTitle.(pages[0], "CC 7/74/75/10/71/1  ·  aftertouch canal 1 = tensão",
			Rect(16, 296, 620, 18), 10, Color.fromHexString("#7A7A8C"));

		// ---- PÁGINA 2 ----
		mkTitle.(pages[1], "ZONA 2 · miragem térmica cintilante (canal 2 / notas >= 60)",
			Rect(16, 6, 620, 20), 12, Color.fromHexString("#8FD6C0"));
		mkSlider.(pages[1], \vol2, "Volume", 36);
		mkSlider.(pages[1], \lpf2, "LPF (brilho)", 66);
		mkSlider.(pages[1], \hpf2, "HPF (ar rarefeito)", 96);
		mkSlider.(pages[1], \pan2, "Pan", 126);
		mkSlider.(pages[1], \shimmer2, "Cintilação FM", 156);
		mkSlider.(pages[1], \heat, "Mormaço (global)", 186);
		mkTitle.(pages[1], "Toque (velocity/aftertouch moldam o tremor):", Rect(16, 222, 460, 18), 11,
			Color.fromHexString("#C9C9D6"));
		[60, 64, 67, 72, 79].do { |num, i|
			mkNoteBtn.(pages[1], num, 1, 16 + (i * 100), 246, num.asString);
		};
		mkTitle.(pages[1], "CC 20/21/22/23/72/1  ·  aftertouch canal 2 = cintilação",
			Rect(16, 296, 620, 18), 10, Color.fromHexString("#7A7A8C"));

		// ---- PÁGINA 3 ----
		mkTitle.(pages[2], "TROVOADA SERTANEJA · trovão seco (canal 10 ou notas < 24)",
			Rect(16, 6, 620, 20), 12, Color.fromHexString("#E8B04B"));
		mkSlider.(pages[2], \thunderVol, "Volume trovão", 36);
		mkSlider.(pages[2], \thunderDecay, "Cauda do ronco", 66);
		mkSlider.(pages[2], \fxMix, "FX mix (reverb)", 96);
		mkSlider.(pages[2], \fxDecay, "FX decay (cascalho)", 126);
		Button(pages[2], Rect(16, 172, 300, 60))
			.states_([["TROVOADA SECA  ⚡", Color.fromHexString("#14141C"), Color.fromHexString("#E8B04B")]])
			.action_({ |v| ~fireThunder.(0.95, 0.4.rand2); });
		Button(pages[2], Rect(330, 172, 150, 60))
			.states_([["silenciar notas", Color.fromHexString("#EDEDED"), Color.fromHexString("#3A3A4C")]])
			.action_({ |v| ~panicLocal.(); });
		mkTitle.(pages[2], "CC 73/76/91/92  ·  dispare o trovão sobre a miragem sustentada",
			Rect(16, 250, 620, 18), 10, Color.fromHexString("#7A7A8C"));
		mkTitle.(pages[2], "Nenhuma camada anterior é interrompida por este instrumento.",
			Rect(16, 274, 620, 18), 10, Color.fromHexString("#7A7A8C"));

		showPage = { |idx|
			pages.do { |p, j| p.visible_(j == idx); };
			pageBtns.do { |b, j| b.value_(if(j == idx) { 1 } { 0 }); };
		};
		pageBtns.do { |b, i| b.action_({ |v| showPage.(i); }); };
		showPage.(0);

		win.front;
	};

	"CAATINGA A PINO pronto: canal 1 = corda seca, canal 2 = miragem, canal 10 / notas < 24 = trovoada.".postln;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// =====================================================================
// FORMAS ALVAS — névoas brancas, carrilhões translúcidos, luas veladas
// Fluxo contínuo: nada é interrompido, tudo respira e colide em micro-afinações.
// Camadas novas somam-se a \cascosEspelho, \laminaGelo, \seculosSombra, \soproGlacial.
// =====================================================================

// --- CAMADA 1: \nevoaAlva — brancura suspensa (névoa + sub grave subterrâneo) ---
Ndef(\nevoaAlva).fadeTime = 9;
Ndef(\nevoaAlva).quant = 4;
Ndef(\nevoaAlva, { |amp=0.12, cutoff=1600, drift=0.045, spread=0.006, sub=48.0, subAmp=0.10, breath=0.075, tilt=0.5|
	var detune, freqs, tones, mist, mistCut, low, lowTide, sig;

	// micro-afinações que colidem lentamente entre si (nunca em uníssono exato)
	detune = LFNoise1.kr([0.061, 0.083, 0.097, 0.113]).range((1 - spread), (1 + spread));
	freqs = [220.0, 277.18, 329.63, 440.0] * detune;
	freqs = freqs * (1 + SinOsc.kr(drift).range(0.0, 0.004));

	tones = SinOsc.ar(freqs, 0, [0.50, 0.30, 0.24, 0.16]);
	tones = tones + (SinOsc.ar(freqs * 2.003, 0, [0.10, 0.07, 0.05, 0.04]));
	tones = Splay.ar(tones, 0.85);

	// neblina: ruído rosa filtrado, respirando em duas derivas independentes
	mistCut = (cutoff * LFNoise1.kr([0.037, 0.051]).range(0.55, 1.45)).clip(180, 12000);
	mist = LPF.ar(PinkNoise.ar(breath.dup(2)), mistCut);
	mist = HPF.ar(mist, 140);
	mist = mist * LFNoise1.kr([0.029, 0.041]).range(0.35, 1.0);

	// ressonância grave subterrânea, maré lenta
	lowTide = SinOsc.kr(0.021).range(0.45, 1.0);
	low = SinOsc.ar([sub, sub * 1.004]) + (SinOsc.ar(sub * 2.0) * 0.35);
	low = LPF.ar(low, 260) * subAmp * lowTide;

	sig = (tones * (0.35 + (tilt * 0.4))) + (mist * (1.0 - (tilt * 0.4))) + low;
	sig = LeakDC.ar(sig).tanh;
	sig = sig * amp * LFNoise1.kr(0.033).range(0.7, 1.0);
	Limiter.ar(sig, 0.7);
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.92, 0.28);
};
Ndef(\nevoaAlva)[11] = \filter -> { |in|
	AllpassC.ar(in, 0.2, SinOsc.kr([0.017, 0.023]).range(0.02, 0.09), 2.5);
};
Ndef(\nevoaAlva).set(\wet10, 0.42, \wet11, 0.22);

// mutação lentíssima: brancura que nunca cessa, apenas muda de temperatura
Pbindef(\nevoaAlvaSeq,
	\dur, Pseq([8, 10, 12, 9], inf),
	\cutoff, Pwhite(900, 3200, inf),
	\spread, Pwhite(0.002, 0.013, inf),
	\drift, Pwhite(0.025, 0.075, inf),
	\sub, Pseq([48.0, 48.0, 43.0, 45.0, 41.2, 48.0], inf),
	\subAmp, Pwhite(0.07, 0.13, inf),
	\breath, Pwhite(0.05, 0.10, inf),
	\tilt, Pseq([0.35, 0.6, 0.45, 0.75, 0.5], inf),
	\amp, Pwhite(0.10, 0.14, inf)
);
Ndef(\nevoaAlva)[1] = \set -> Pbindef(\nevoaAlvaSeq);

// --- CAMADA 2: \carrilhaoLua — carrilhões translúcidos, lírios e rosas veladas ---
Ndef(\carrilhaoLua).fadeTime = 6;
Ndef(\carrilhaoLua).quant = 4;
Ndef(\carrilhaoLua, { |freq=880, amp=0.10, pan=0.0, t_trig=1, decay=3.2, modIdx=0.7, cents=0.0, velvet=0.5, shimmer=0.3|
	var f, env, veil, mod1, mod2, bell, glass, mallet, sig;

	f = freq * (1 + (cents * 0.0005776));
	env = EnvGen.kr(Env.perc(0.006, decay.clip(0.4, 8.0), 1, -4), t_trig, doneAction: 0);
	veil = EnvGen.kr(Env.perc(0.9, (decay * 1.4).clip(1.0, 12.0), 1, -2), t_trig, doneAction: 0);

	mod1 = SinOsc.ar(f * 2.713) * (f * modIdx * env);
	mod2 = SinOsc.ar(f * 3.517) * (f * 0.32 * env);
	bell = SinOsc.ar(f + mod1 + mod2) * 0.6;

	// vidro translúcido: parcial desafinado que bate com a névoa
	glass = SinOsc.ar(f * 1.5023, 0, shimmer) * veil;
	glass = glass + (SinOsc.ar(f * 4.021, 0, 0.10) * env);

	// toque de baqueta abafada (veludo)
	mallet = BPF.ar(WhiteNoise.ar(0.5), (f * 3.1).clip(200, 9000), 0.22);
	mallet = mallet * EnvGen.kr(Env.perc(0.001, 0.05), t_trig, doneAction: 0) * velvet;

	sig = LeakDC.ar(bell + glass + mallet).tanh;
	sig = LPF.ar(sig, (f * (5 + (velvet * 6))).clip(500, 14000));
	Pan2.ar(sig * env * amp, pan);
}).play;

Ndef(\carrilhaoLua)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.3);
};
Ndef(\carrilhaoLua)[11] = \filter -> { |in|
	var wet;
	wet = CombC.ar(in, 0.8, [0.431, 0.577], 3.4);
	HPF.ar(wet, 180);
};
Ndef(\carrilhaoLua).set(\wet10, 0.45, \wet11, 0.2);

// brilhos errantes: constelações que se dispersam sem nunca parar
Pbindef(\carrilhaoLuaSeq,
	\dur, Pwrand([0.75, 1.25, 2.0, 3.0, 4.5], [0.28, 0.26, 0.22, 0.16, 0.08], inf),
	\scale, Scale.major,
	\root, 2,
	\octave, Pwrand([5, 6, 7], [0.3, 0.5, 0.2], inf),
	\degree, Pseq([0, 4, 6, 2, 7, 4, 1, 5, 0, 6, 3, 2], inf),
	\cents, Pwhite(-14.0, 14.0, inf),
	\decay, Pwhite(2.2, 5.5, inf),
	\modIdx, Pexprand(0.25, 1.1, inf),
	\shimmer, Pwhite(0.12, 0.42, inf),
	\velvet, Pwhite(0.25, 0.8, inf),
	\amp, Pexprand(0.055, 0.11, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\carrilhaoLua)[1] = \set -> Pbindef(\carrilhaoLuaSeq);

// Rollback (não executado — o fluxo permanece):
// Pbindef(\carrilhaoLuaSeq).stop; Ndef(\carrilhaoLua).clear(6);
// Pbindef(\nevoaAlvaSeq).stop; Ndef(\nevoaAlva).clear(9);
)

