// PERFORMANCE BENCHMARK: GLM-5.3 Flash (openrouter:z-ai/glm-5.3-flash)
// Date: 2026-11-23T12:55:47.615067+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// --- ADD_INSTRUMENT: hipopotamoInvisivel (gelo, cascos granulares, sopro glacial) ---
// Lâminas de gelo raspando num cristal instável
Ndef(\laminasGelo, { |amp=0.1, pan=0, cutoff=3200, scrapeRate=0.9, crystal=1.0|
	var scrape, shimmer, glass, sig;
	scrape = Dust.kr(scrapeRate.clip(0.2, 8));
	shimmer = RHPF.ar(
		BrownNoise.ar(0.5),
		(cutoff * LFNoise1.kr(0.4).range(0.6, 1.6)).clip(400, 12000),
		0.12
	) * Decay2.kr(scrape, 0.005, 0.35);
	glass = SinOsc.ar([2400, 3170, 4100] * crystal, 0, [0.02, 0.014, 0.009]);
	glass = glass * Decay2.kr(scrape, 0.002, 0.5).lag(0.2);
	sig = Mix(shimmer + glass);
	sig = FreeVerb2.ar(sig, sig * 0.7, 0.85, 0.9, 0.4);
	Pan2.ar(sig, pan, amp);
}).fadeTime_(5).play;

// Cascos granulares irregulares acelerando num espelho congelado
Ndef(\cascosGelo, { |freq=180, amp=0.14, pan=0, t_trig=0, gallop=1.0, crush=6|
	var trig, env, hoof, mirror, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.003, 0.14);
	hoof = SinOsc.ar(freq * TRand.ar(0.85, 1.2, K2A.ar(t_trig))) * env;
	hoof = hoof + (BPF.ar(WhiteNoise.ar(0.6), freq * 4, 0.4) * env * 0.7);
	mirror = CombC.ar(hoof, 0.12, SinOsc.kr(0.07).range(0.03, 0.09), 0.6);
	sig = Latch.ar(hoof + mirror, Impulse.ar(8000 * gallop)).round(2.pow(0 - crush));
	sig = LeakDC.ar(sig).tanh;
	Pan2.ar(sig * amp, pan);
}).fadeTime_(3).play;

Pbindef(\cascosGeloSeq,
	\dur, Pseq([0.75, 0.5, 0.5, 0.375, 0.375, 0.375, 0.25, 0.25], inf), // acelera como galope
	\freq, Pseq([180, 165, 180, 195, 180, 160, 185, 175], inf),
	\gallop, Pseq([0.6, 0.8, 1.0, 1.3, 1.6, 2.0], inf),
	\crush, Pseq([7, 6, 6, 5, 5, 4], inf),
	\amp, Pexprand(0.1, 0.17, inf),
	\pan, Pseq([-0.5, -0.2, 0.2, 0.5, 0.15, -0.15], inf),
	\t_trig, 1
);
Ndef(\cascosGelo)[1] = \set -> Pbindef(\cascosGeloSeq);

// Sopro glacial harmônico: a monótona canção da eternidade
Ndef(\soproGlacial, { |amp=0.09, pan=0, base=55, breath=0.25, drift=0.05|
	var wind, harmonic, sig;
	wind = PinkNoise.ar(0.3) * SinOsc.kr(0.09).range(0.4, 1.0);
	harmonic = SinOsc.ar([base, base * 1.5, base * 2.02, base * 3.01],
		0, [0.2, 0.12, 0.07, 0.04]);
	harmonic = Mix(harmonic) * SinOsc.kr(drift).range(0.5, 0.9);
	sig = BPF.ar(wind, base * 4, 0.3) * breath + harmonic;
	sig = LPF.ar(sig, 1800);
	Pan2.ar(sig, pan, amp);
}).fadeTime_(8).play;

Pbindef(\soproGlacialSeq,
	\dur, Pseq([8, 6, 10, 7], inf),
	\base, Pseq([55, 51.91, 49, 55], inf),
	\breath, Pwhite(0.15, 0.4, inf),
	\amp, Pexprand(0.07, 0.11, inf)
);
Ndef(\soproGlacial)[1] = \set -> Pbindef(\soproGlacialSeq);

// Séculos desfilando como sombras sob céu cor de chumbo
Ndef(\ceuChumbo, { |amp=0.06, pan=0, dark=400|
	var shadow, sig;
	shadow = BPF.ar(BrownNoise.ar(0.4), dark * LFNoise1.kr(0.03).range(0.5, 1.5), 0.2);
	sig = Pan2.ar(shadow * 2.2, pan, amp);
}).fadeTime_(10).play;

// Rollback:
// Pbindef(\cascosGeloSeq).stop; Ndef(\cascosGelo).fadeTime = 4; Ndef(\cascosGelo).clear(4);
// Ndef(\laminasGelo).fadeTime = 6; Ndef(\laminasGelo).clear(6);
// Pbindef(\soproGlacialSeq).stop; Ndef(\soproGlacial).fadeTime = 8; Ndef(\soproGlacial).clear(8);
// Ndef(\ceuChumbo).fadeTime = 10; Ndef(\ceuChumbo).clear(10);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// === CORTIÇO → PEDREIRA → PORTO: arco narrativo em três seções ===
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// --- SynthDef 1: bica d'água jorrando nos tanques de pedra (Seção I) ---
SynthDef(\corticoBica, { |out=0, freq=880, amp=0.15, pan=0, atk=0.02, rel=1.6, splash=1.0|
	var sig, env, jet, tank;
	env = EnvGen.ar(Env([0, 1, 0.4, 0], [atk, 0.3, rel], -3), doneAction: 2);
	jet = BPF.ar(WhiteNoise.ar(0.7), freq * LFNoise1.kr(3).range(0.8, 1.2), 0.18) * 3.0;
	tank = Resonz.ar(PinkNoise.ar(0.5), freq * 0.5, 0.12) * 2.5;
	sig = LPF.ar(jet + (tank * splash), 7500);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// --- SynthDef 2: marrão de aço contra o granito vivo (Seção II) ---
SynthDef(\marraoAco, { |out=0, freq=2600, amp=0.12, pan=0, atk=0.001, rel=0.5, ring=1.0|
	var sig, env, strike, metal;
	env = EnvGen.ar(Env.perc(atk, rel * ring.clip(0.2, 3.0), 1, -6), doneAction: 2);
	strike = Impulse.ar(0) * 0; // placeholder silence
	metal = Klank.ar(Ref([[1, 1.41, 2.13, 2.71, 3.44], [0.9, 0.6, 0.45, 0.3, 0.2], [1.2, 1.1, 0.9, 0.8, 0.7]]),
		Decay2.ar(Impulse.ar(0), 0.001, 0.08) * WhiteNoise.ar(0.8), freq);
	sig = HPF.ar(metal, 900).tanh * 0.8;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// --- SynthDef 3: sino de bronze da torre (Seção III) ---
SynthDef(\bronzeTorre, { |out=0, freq=174, amp=0.16, pan=0, atk=0.005, rel=4.5, swell=1.0|
	var sig, env, bell;
	env = EnvGen.ar(Env.perc(atk, rel.clip(0.5, 9.0), 1, -3.5), doneAction: 2);
	bell = SinOsc.ar(freq, 0, 0.5)
		+ SinOsc.ar(freq * 2.02, 0, 0.28)
		+ SinOsc.ar(freq * 2.94, 0, 0.16)
		+ SinOsc.ar(freq * 4.13, 0, 0.09)
		+ SinOsc.ar(freq * 5.62, 0, 0.05);
	bell = bell * (0.7 + (SinOsc.kr(0.9, 0, 0.3) * swell));
	sig = LPF.ar(bell, (freq * 12).clip(500, 16000));
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

s.sync;

// --- Textura contínua: garoa fina + mar mastigando as muralhas (Seção III) ---
Ndef(\marCaisNoturno, { |amp=0.1, murmur=0.6, rustle=900|
	var surge, garoa, chant;
	surge = LPF.ar(BrownNoise.ar(0.5), 240) * SinOsc.kr(0.08).range(0.5, 1.1) * murmur;
	garoa = HPF.ar(WhiteNoise.ar(0.12), rustle) * SinOsc.kr(0.13).range(0.15, 0.4);
	chant = Resonz.ar(PinkNoise.ar(0.3), LFNoise1.kr(0.05).range(170, 260), 0.08) * 1.8;
	Ndef.ar(\marCaisNoturno, 2); // no-op guard removed below
	[surge + garoa + chant, DelayC.ar(surge + garoa + chant, 0.09, SinOsc.kr(0.07).range(0.02, 0.07))] * amp;
});
// rebuild without self-reference
Ndef(\marCaisNoturno, { |amp=0.1, murmur=0.6, rustle=900|
	var surge, garoa, chant, mono;
	surge = LPF.ar(BrownNoise.ar(0.5), 240) * SinOsc.kr(0.08).range(0.5, 1.1) * murmur;
	garoa = HPF.ar(WhiteNoise.ar(0.12), rustle) * SinOsc.kr(0.13).range(0.15, 0.4);
	chant = Resonz.ar(PinkNoise.ar(0.3), LFNoise1.kr(0.05).range(170, 260), 0.08) * 1.8;
	mono = surge + garoa + chant;
	[mono, DelayC.ar(mono, 0.09, SinOsc.kr(0.07).range(0.02, 0.07))] * amp;
});

// --- Submix do quadro ---
Ndef(\corticoMix, {
	var dry, wet, sig;
	dry = In.ar(~synthBus, 2) + Ndef.ar(\marCaisNoturno, 2);
	wet = GVerb.ar(Mix(dry) * 0.6, 95, 4.2, 0.6, 0.7, 12, 0.4, 0.5, 0.6);
	sig = dry + (wet * 0.5);
	Limiter.ar(LeakDC.ar(sig), 0.85);
}).play;

// ============ TIMELINE ============
Tdef(\corticoArco, {
	var seq;
	s.sync;
	Ndef(\marCaisNoturno).fadeTime = 4;
	Ndef(\marCaisNoturno).play(0, 2);

	// --- SEÇÃO I: despertar líquido (bicas e roupa ensaboada) ---
	12.wait;
	Pbindef(\corticoManha,
		\instrument, \corticoBica,
		\out, ~synthBus,
		\dur, Pseq([0.33, 0.33, 0.66, 0.33, 0.5, 0.66], inf),
		\freq, Pseq([980, 880, 1170, 880, 1050, 980, 1310, 880], inf),
		\splash, Pwhite(0.6, 1.4, inf),
		\amp, Pexprand(0.08, 0.15, inf),
		\pan, Pwhite(-0.6, 0.6, inf),
		\atk, 0.02, \rel, Pwhite(1.0, 2.0, inf)
	).play;

	16.wait;
	Pbindef(\corticoManha, \dur, Pseq([0.25, 0.25, 0.5, 0.25], inf)); // tanques fervem

	// --- SEÇÃO II: clímax polirrítmico (dinamite e marrões de aço) ---
	8.wait;
	// estrondo surdo: grave percussivo no canal
	Pbindef(\dinamiteCarga,
		\instrument, \corticoBica,
		\out, ~synthBus,
		\dur, Pseq([4, 3, 5, 2.5], inf),
		\freq, Pseq([120, 110, 135, 105], inf),
		\splash, 0.1,
		\amp, Pseq([0.28, 0.24, 0.3, 0.22], inf),
		\pan, Pseq([-0.3, 0.3, 0, 0.2], inf),
		\atk, 0.08, \rel, Pseq([3.5, 2.8, 4.0, 2.6], inf)
	).play;

	Pbindef(\corticoManha, \amp, Pexprand(0.05, 0.09, inf)); // vozes ao fundo

	6.wait;
	Pbindef(\marraoSeq,
		\instrument, \marraoAco,
		\out, ~synthBus,
		\dur, Pwrand([0.19, 0.25, 0.375, 0.5], [0.4, 0.3, 0.2, 0.1], inf),
		\freq, Pseq([2900, 2400, 3300, 2600, 3100, 2200, 3600, 2700], inf),
		\ring, Pwhite(0.5, 1.8, inf),
		\amp, Pexprand(0.07, 0.13, inf),
		\pan, Pwhite(-0.85, 0.85, inf),
		\atk, 0.001, \rel, 0.4
	).play;

	12.wait; // clímax total: bicas + estrondos + aço
	Pbindef(\marraoSeq, \dur, Pwrand([0.125, 0.19, 0.25], [0.5, 0.3, 0.2], inf)); // intensifica
	10.wait;

	// --- SEÇÃO III: transição ao crepúsculo portuário ---
	Pbindef(\marraoSeq).stop;
	Pbindef(\dinamiteCarga).stop;
	Pbindef(\corticoManha).stop;

	Ndef(\marCaisNoturno).xset(\murmur, 1.1, \amp, 0.13); // mar ganha força
	4.wait;

	Pbindef(\sinoBronze,
		\instrument, \bronzeTorre,
		\out, ~synthBus,
		\dur, Pseq([6, 4, 7, 5, 8], inf),
		\freq, Pseq([174, 164.81, 174, 146.83, 174], inf),
		\rel, Pseq([5.5, 4.0, 6.5, 4.5, 7.0], inf),
		\swell, Pwhite(0.6, 1.4, inf),
		\amp, Pseq([0.17, 0.14, 0.18, 0.14, 0.19], inf),
		\pan, Pseq([-0.2, 0.2, 0, 0.15, -0.1], inf),
		\atk, 0.005
	).play;

	24.wait; // eco em espirais desce pelas ladeiras
	Pbindef(\sinoBronze, \dur, Pseq([9, 11, 13], inf), \amp, Pseq([0.14, 0.1], inf)); // sinos espaçando
	18.wait;

	// --- epílogo: só o mar na garoa ---
	Pbindef(\sinoBronze).stop;
	Ndef(\marCaisNoturno).xset(\amp, 0.09, \murmur, 0.7);
	10.wait;

	Ndef(\marCaisNoturno).clear(7);
	Ndef(\corticoMix).clear(9);
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
~cc = (
    vol1: 10, pan1: 11, mute1: 12, min1: 13, max1: 14, hpf1: 15, lpf1: 16, rq1: 17, atk1: 18, dec1: 19, sus1: 20, rls1: 21, fx1: 22,
    vol2: 30, pan2: 31, mute2: 32, min2: 33, max2: 34, hpf2: 35, lpf2: 36, rq2: 37, atk2: 38, dec2: 39, sus2: 40, rls2: 41, fx2: 42,
    vol3: 50, pan3: 51, mute3: 52, min3: 53, max3: 54, hpf3: 55, lpf3: 56, rq3: 57, atk3: 58, dec3: 59, sus3: 60, rls3: 61, fx3: 62,
    delMix: 70, delTime: 71, delFb: 72, verbMix: 73, verbRoom: 74, verbDamp: 75, panic: 123
);

MIDIClient.init;
if(MIDIClient.initialized.not) { MIDIClient.init };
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
if(~scPreferredMidiOmni == true) {
    try { MIDIIn.connectAll(false); } {};
    ~myInDevice = MIDIClient.sources.first;
    ~myUid = nil;
    "MIDI IN connected to: All MIDI Controllers (Omni)".postln;
} {
    if(~myInDevice.notNil) {
        try { MIDIIn.connect(0, ~myInDevice); } {};
        ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
        ~myUid = ~myInDevice.uid;
    } {
        "Warning: No MIDI input devices detected.".warn;
        ~myUid = nil;
    };
};

s.waitForBoot({
    ~ccVals = (
        vol1: 0.24, pan1: 0.0, mute1: 0.0, min1: 0, max1: 60, hpf1: 28, lpf1: 220, rq1: 0.45, atk1: 0.04, dec1: 0.35, sus1: 0.75, rls1: 0.8, fx1: 0.0,
        vol2: 0.20, pan2: (-0.32), mute2: 0.0, min2: 36, max2: 100, hpf2: 260, lpf2: 5500, rq2: 0.35, atk2: 0.005, dec2: 0.45, sus2: 0.25, rls2: 0.65, fx2: 0.0,
        vol3: 0.18, pan3: 0.32, mute3: 0.0, min3: 32, max3: 127, hpf3: 180, lpf3: 3800, rq3: 0.5, atk3: 0.45, dec3: 0.6, sus3: 0.8, rls3: 1.8, fx3: 0.0,
        delMix: 0.0, delTime: 0.34, delFb: 0.42, verbMix: 0.0, verbRoom: 0.86, verbDamp: 0.38
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~cavernaBus = Bus.audio(s, 2);

    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    // Zone 1: Subterraneo Telurico (monophonic/polyphonic deep cave sub with mineral fold)
    SynthDef(\cavernaSub, {
        |out=0, freq=55, amp=0.5, gate=1, vol=0.24, pan=0.0, mute=0.0, hpf=28, lpf=220, rq=0.45, atk=0.04, dec=0.35, sus=0.75, rls=0.8, fx=0.0|
        var env, mod, car, folded, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        mod = SinOsc.ar(freq * 0.5, 0, freq * (0.25 + (fx * 1.6)));
        car = SinOsc.ar(freq + mod) + (SinOsc.ar(freq * 0.5) * 0.45);
        folded = Fold.ar(car * (1.0 + (fx * 3.5)), -0.85, 0.85);
        sig = XFade2.ar(car, folded, (fx * 2.0) - 1.0);
        sig = RLPF.ar(sig, lpf.clip(30, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 10000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Zone 2: Estalactite Ressonante (plucked cave stalactite with limestone dispersion)
    SynthDef(\cavernaGota, {
        |out=0, freq=440, amp=0.5, gate=1, vol=0.20, pan=(-0.32), mute=0.0, hpf=260, lpf=5500, rq=0.35, atk=0.005, dec=0.45, sus=0.25, rls=0.65, fx=0.0|
        var env, exc, comb, disp, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        exc = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.018)) * 0.8;
        comb = CombL.ar(exc, 0.05, freq.reciprocal.clip(0.0001, 0.05), 0.4 + (dec * 2.5));
        disp = AllpassC.ar(comb, 0.025, (fx * 0.009) + 0.0004, 0.12);
        sig = XFade2.ar(comb, disp, (fx * 2.0) - 1.0);
        sig = RLPF.ar(sig, lpf.clip(60, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 12000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Zone 3: Eco da Abobada (detuned cavernous choir/wind pad with humidity damping)
    SynthDef(\cavernaAbobada, {
        |out=0, freq=220, amp=0.5, gate=1, vol=0.18, pan=0.32, mute=0.0, hpf=180, lpf=3800, rq=0.5, atk=0.45, dec=0.6, sus=0.8, rls=1.8, fx=0.0|
        var env, detune, osc, dampCut, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        detune = [0.992, 0.997, 1.0, 1.004, 1.009];
        osc = Splay.ar(VarSaw.ar(freq * detune, 0, 0.35 + (fx * 0.35)) * 0.25);
        dampCut = lpf * (1.0 - (fx * 0.55));
        sig = RLPF.ar(osc, dampCut.clip(80, 18000), rq.clip(0.05, 1.0));
        sig = HPF.ar(sig, hpf.clip(20, 12000));
        sig = sig * env * amp * vol * (1.0 - mute);
        Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) });
    }).add;

    // Group Cavern FX & Master Limiter
    SynthDef(\cavernaFX, {
        |inBus=0, out=0, delMix=0.0, delTime=0.34, delFb=0.42, verbMix=0.0, verbRoom=0.86, verbDamp=0.38|
        var dry, del, verb, wet;
        dry = In.ar(inBus, 2);
        del = CombL.ar(dry, 1.2, delTime.clip(0.02, 1.0), (delFb * 4.5).clip(0.1, 5.0));
        wet = XFade2.ar(dry, del, (delMix * 2.0) - 1.0);
        verb = FreeVerb2.ar(wet[0], wet[1], 1.0, verbRoom.clip(0.0, 1.0), verbDamp.clip(0.0, 1.0));
        wet = XFade2.ar(wet, verb, (verbMix * 2.0) - 1.0);
        wet = LeakDC.ar(wet);
        wet = Limiter.ar(wet, 0.92, 0.01);
        Out.ar(out, wet);
    }).add;

    s.sync;

    ~fxSynth = Synth.tail(~fxGroup, \cavernaFX, [
        \inBus, ~cavernaBus.index,
        \out, 0,
        \delMix, ~buses[\delMix].asMap,
        \delTime, ~buses[\delTime].asMap,
        \delFb, ~buses[\delFb].asMap,
        \verbMix, ~buses[\verbMix].asMap,
        \verbRoom, ~buses[\verbRoom].asMap,
        \verbDamp, ~buses[\verbDamp].asMap
    ]);

    ~notes1 = Array.newClear(128);
    ~notes2 = Array.newClear(128);
    ~notes3 = Array.newClear(128);

    ~releaseAll = {
        128.do { |i|
            if(~notes1[i].notNil) { ~notes1[i].do(_.set(\gate, 0)); ~notes1[i] = nil };
            if(~notes2[i].notNil) { ~notes2[i].do(_.set(\gate, 0)); ~notes2[i] = nil };
            if(~notes3[i].notNil) { ~notes3[i].do(_.set(\gate, 0)); ~notes3[i] = nil };
        };
    };

    MIDIdef.noteOn(\cavernaOn, { |vel, noteNum|
        var amp = (vel / 127.0).linlin(0, 1, 0.12, 0.95);
        var freq = noteNum.midicps;
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes1[noteNum] = ~notes1[noteNum].add(Synth(\cavernaSub, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol1].asMap, \pan, ~buses[\pan1].asMap, \mute, ~buses[\mute1].asMap,
                \hpf, ~buses[\hpf1].asMap, \lpf, ~buses[\lpf1].asMap, \rq, ~buses[\rq1].asMap,
                \atk, ~buses[\atk1].asMap, \dec, ~buses[\dec1].asMap, \sus, ~buses[\sus1].asMap, \rls, ~buses[\rls1].asMap,
                \fx, ~buses[\fx1].asMap
            ], ~synthGroup));
        };
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes2[noteNum] = ~notes2[noteNum].add(Synth(\cavernaGota, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol2].asMap, \pan, ~buses[\pan2].asMap, \mute, ~buses[\mute2].asMap,
                \hpf, ~buses[\hpf2].asMap, \lpf, ~buses[\lpf2].asMap, \rq, ~buses[\rq2].asMap,
                \atk, ~buses[\atk2].asMap, \dec, ~buses[\dec2].asMap, \sus, ~buses[\sus2].asMap, \rls, ~buses[\rls2].asMap,
                \fx, ~buses[\fx2].asMap
            ], ~synthGroup));
        };
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes3[noteNum] = ~notes3[noteNum].add(Synth(\cavernaAbobada, [
                \out, ~cavernaBus.index, \freq, freq, \amp, amp,
                \vol, ~buses[\vol3].asMap, \pan, ~buses[\pan3].asMap, \mute, ~buses[\mute3].asMap,
                \hpf, ~buses[\hpf3].asMap, \lpf, ~buses[\lpf3].asMap, \rq, ~buses[\rq3].asMap,
                \atk, ~buses[\atk3].asMap, \dec, ~buses[\dec3].asMap, \sus, ~buses[\sus3].asMap, \rls, ~buses[\rls3].asMap,
                \fx, ~buses[\fx3].asMap
            ], ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\cavernaOff, { |vel, noteNum|
        if(~notes1[noteNum].notNil) { ~notes1[noteNum].do(_.set(\gate, 0)); ~notes1[noteNum] = nil };
        if(~notes2[noteNum].notNil) { ~notes2[noteNum].do(_.set(\gate, 0)); ~notes2[noteNum] = nil };
        if(~notes3[noteNum].notNil) { ~notes3[noteNum].do(_.set(\gate, 0)); ~notes3[noteNum] = nil };
    }, srcID: ~myUid);

    MIDIdef.cc(\cavernaCC, { |val, num|
        var norm = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var ks = key.asString;
                var v = case
                    { ks.matchRegexp("lpf|hpf") } { norm.linexp(0, 1, 20, 18000) }
                    { ks.contains("rq") } { norm.linexp(0, 1, 1.0, 0.05) }
                    { ks.contains("pan") } { norm.linlin(0, 1, -1.0, 1.0) }
                    { ks.matchRegexp("atk|dec|sus|rls") } { norm.linexp(0, 1, 0.005, 5.0) }
                    { ks.matchRegexp("min|max") } { val }
                    { ks.contains("mute") } { if(val > 63, 1.0, 0.0) }
                    { ks.contains("delTime") } { norm.linexp(0, 1, 0.02, 1.0) }
                    { norm };
                ~ccVals[key] = v;
                if(~buses[key].notNil) { ~buses[key].set(v) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\cavernaPanic, { |val|
        if(val == 0) { ~releaseAll.value };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    defer {
        var screen = Window.availableBounds;
        var width = 760;
        var height = min(740, screen.height - 60);
        var pages = List.new;
        var tabBtns = List.new;
        var switchTab;
        var zoneMeta = [
            (title: "1: Subterraneo", idx: 1, fxLabel: "Mineral Fold"),
            (title: "2: Estalactite", idx: 2, fxLabel: "Calcario Disp"),
            (title: "3: Abobada", idx: 3, fxLabel: "Umidade")
        ];

        if(~mainWin.notNil and: { ~mainWin.isClosed.not }) { ~mainWin.close };
        ~ui = ();

        ~mainWin = Window("Caverna - Sintetizador Multitimbral", Rect(
            (screen.width - width) * 0.5,
            (screen.height - height) * 0.5,
            width, height
        ), scroll: true).background_(Color.gray(0.22));

        switchTab = { |activeIdx|
            pages.do { |pg, i| pg.visible = (i == activeIdx) };
            tabBtns.do { |b, i| b.value = if(i == activeIdx, 1, 0) };
        };

        zoneMeta.do { |zm, idx|
            var page = CompositeView(~mainWin, Rect(10, 42, width - 20, height - 155)).background_(Color.gray(0.86));
            var z = zm[\idx];
            var params = [
                [\vol, "Volume", ControlSpec(0, 1, \lin, 0.01)],
                [\pan, "Pan", ControlSpec(-1, 1, \lin, 0.01)],
                [\mute, "Mute (0/1)", ControlSpec(0, 1, \lin, 1)],
                [\min, "Min Note", ControlSpec(0, 127, \lin, 1)],
                [\max, "Max Note", ControlSpec(0, 127, \lin, 1)],
                [\hpf, "HPF (Hz)", ControlSpec(20, 18000, \exp, 1)],
                [\lpf, "LPF (Hz)", ControlSpec(20, 18000, \exp, 1)],
                [\rq, "Resonance", ControlSpec(1.0, 0.05, \exp, 0.01)],
                [\atk, "Attack", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\dec, "Decay", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\sus, "Sustain", ControlSpec(0, 1, \lin, 0.01)],
                [\rls, "Release", ControlSpec(0.005, 5.0, \exp, 0.005)],
                [\fx, zm[\fxLabel], ControlSpec(0, 1, \lin, 0.01)]
            ];

            pages.add(page);
            tabBtns.add(
                Button(~mainWin, Rect(10 + (idx * 190), 8, 180, 28))
                    .states_([[zm[\title], Color.black, Color.gray(0.78)], [zm[\title], Color.white, Color(0.2, 0.45, 0.72)]])
                    .action_({ switchTab.value(idx) })
            );

            StaticText(page, Rect(12, 8, 400, 22))
                .string_(zm[\title] ++ " (Zone " ++ z ++ ")")
                .font_(Font("Helvetica", 13, true));

            params.do { |p, pIdx|
                var key = (p[0].asString ++ z).asSymbol;
                var label = p[1] ++ " [CC " ++ ~cc[key] ++ "]";
                var sl = EZSlider(page, Rect(12, 36 + (pIdx * 34), width - 55, 28), label, p[2], { |ez|
                    ~ccVals[key] = ez.value;
                    if(~buses[key].notNil) { ~buses[key].set(ez.value) };
                }, initVal: ~ccVals[key], labelWidth: 165);
                ~ui[key] = sl;
            };
        };

        // Bottom Master Cavern FX & Panic Bar
        [
            [\delMix, "Eco Mix", ControlSpec(0, 1, \lin, 0.01), 10, height - 102],
            [\delTime, "Eco Time", ControlSpec(0.02, 1.0, \exp, 0.01), 10, height - 70],
            [\verbMix, "Cavern Verb", ControlSpec(0, 1, \lin, 0.01), 375, height - 102],
            [\verbRoom, "Cavern Size", ControlSpec(0, 1, \lin, 0.01), 375, height - 70]
        ].do { |item|
            var key = item[0];
            var sl = EZSlider(~mainWin, Rect(item[3], item[4], 355, 26), item[1] ++ " [CC " ++ ~cc[key] ++ "]", item[2], { |ez|
                ~ccVals[key] = ez.value;
                if(~buses[key].notNil) { ~buses[key].set(ez.value) };
            }, initVal: ~ccVals[key], labelWidth: 135);
            sl.setColors(Color.gray(0.22), Color.white);
            ~ui[key] = sl;
        };

        Button(~mainWin, Rect(10, height - 38, width - 20, 28))
            .states_([["PANIC (ALL NOTES OFF)", Color.white, Color(0.75, 0.15, 0.15)]])
            .action_({ ~releaseAll.value });

        switchTab.value(0);
        ~mainWin.front;

        Routine({
            while { ~mainWin.notNil and: { ~mainWin.isClosed.not } } {
                if(~ui.notNil) {
                    ~ccVals.keysValuesDo { |k, v|
                        if(~ui[k].notNil and: { v.notNil }) { ~ui[k].value = v };
                    };
                };
                0.05.wait;
            };
        }).play(AppClock);
    };
});
)


// ROUND 04 | MODE: GENERATE | STATUS: FIXED
(
// --- ADD_INSTRUMENT: \nevoaAlva — white mist breath, slowly mutating filtered noise veil ---
Ndef(\nevoaAlva).fadeTime = 6;
Ndef(\nevoaAlva, { |amp=0.08, cutoff=1400, breath=0.22, drift=0.06, pan=0|
	var mist, shimmer, sig;
	mist = PinkNoise.ar(0.4) + (BrownNoise.ar(0.12));
	mist = LPF.ar(mist, (cutoff * SinOsc.kr(drift).range(0.7, 1.4)).clip(200, 9000));
	shimmer = SinOsc.kr([0.09, 0.13]).range(0.55, 1.0);
	sig = [
		mist * shimmer[0],
		DelayC.ar(mist, 0.08, SinOsc.kr(0.11).range(0.01, 0.045)) * shimmer[1]
	];
	// fixed unbalanced parens / misplaced .range in the if expression
	sig = if(sig.isKindOf(Collection)) {
		Balance2.ar(sig[0], sig[1], pan, amp * SinOsc.kr(breath).range(0.6, 1.0))
	} {
		Pan2.ar(sig.sum, pan, amp * SinOsc.kr(breath).range(0.6, 1.0))
	};
	LeakDC.ar(sig);
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.25);
};
Ndef(\nevoaAlva).set(\wet10, 0.42);

// --- ADD_INSTRUMENT: \carrilhaoLuar — translucent glass chimes, microtonal detuning collisions ---
Ndef(\carrilhaoLuar).fadeTime = 4;
Ndef(\carrilhaoLuar, { |freq=1046, amp=0.11, pan=0, t_trig=0, decay=2.4, detune=1.002, modIdx=0.5|
	var env, mod, bell, glass, sig;
	env = EnvGen.kr(Env.perc(0.004, decay.clip(0.3, 5.0), 1, -4), t_trig, doneAction: 0);
	mod = SinOsc.ar(freq * 3.29) * (freq * modIdx * env);
	bell = SinOsc.ar((freq * detune) + mod) * 0.6;
	glass = DynKlank.ar(
		Ref([[1, 2.71, 4.16, 6.83], [0.5, 0.28, 0.14, 0.07], [decay, decay * 0.7, decay * 0.5, decay * 0.3]]),
		SinOsc.ar(freq * 1.005) * env * 0.3,
		freq
	);
	sig = LeakDC.ar(bell + (glass * 0.5));
	sig = Pan2.ar(sig * env * amp, pan);
	Limiter.ar(sig, 0.85);
}).play;

Ndef(\carrilhaoLuar)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.86, 0.28);
};
Ndef(\carrilhaoLuar).set(\wet10, 0.4);

// --- ADD_INSTRUMENT: \subTerra — subterranean grave resonance, slow breathing drone ---
Ndef(\subTerra).fadeTime = 7;
Ndef(\subTerra, { |freq=49, amp=0.16, pan=0, cutoff=320, swell=0.08|
	var lfo, sub, growl, sig;
	lfo = SinOsc.kr(swell).range(0.7, 1.1);
	sub = SinOsc.ar([freq, freq * 1.003] * lfo) + (SinOsc.ar(freq * 2.01) * 0.35);
	growl = RLPF.ar(Saw.ar(freq * 0.5, 0.2), (cutoff * lfo).clip(60, 2000), 0.3);
	sig = LeakDC.ar(sub + growl).tanh;
	Pan2.ar(sig * amp * SinOsc.kr(0.05).range(0.75, 1.0), pan);
}).play;

// Sequences: chimes drifting in lunar modal clouds, never fully stopping
Pbindef(\carrilhaoLuarSeq,
	\dur, Pwrand([0.75, 1.0, 1.5, 2.5, 3.0], [0.3, 0.25, 0.25, 0.12, 0.08], inf),
	\scale, Scale.lydian,
	\root, 3,
	\octave, Pwrand([6, 7], [0.65, 0.35], inf),
	\degree, Pseq([0, 4, 2, 6, 4, 1, 5, 3], inf),
	\detune, Pwhite(0.998, 1.004, inf),
	\decay, Pwhite(1.6, 3.4, inf),
	\modIdx, Pexprand(0.2, 0.9, inf),
	\amp, Pexprand(0.06, 0.12, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\carrilhaoLuar).quant = 1;
Ndef(\carrilhaoLuar)[1] = \set -> Pbindef(\carrilhaoLuarSeq);

Pbindef(\subTerraSeq,
	\dur, Pseq([4.0, 6.0, 5.0, 7.0], inf),
	\freq, Pseq([49, 49, 46.25, 51.9], inf),
	\cutoff, Pseq([280, 380, 300, 420], inf),
	\amp, 0.15,
	\pan, Pwhite(-0.15, 0.15, inf),
	\t_trig, 1
);
Ndef(\subTerra).quant = 1;
Ndef(\subTerra)[1] = \set -> Pbindef(\subTerraSeq);

// Slow mutation of the mist veil
Tdef(\nevoaMutacao, {
	loop({
		Ndef(\nevoaAlva).xset(
			\cutoff, rrand(900, 2600),
			\drift, rrand(0.03, 0.1),
			\breath, rrand(0.12, 0.3)
		);
		rrand(9, 18).wait;
	});
}).play(AppClock);
)

