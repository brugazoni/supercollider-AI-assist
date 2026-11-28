// PERFORMANCE BENCHMARK: MiniMax M3.1 Flash (openrouter:minimax/minimax-m3.1-flash)
// Date: 2026-11-23T12:56:19.205790+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
Ndef(\hipopotamoGelo, { |amp=0.16, pan=0, t_trig=0, freq=55, grainRate=8, iceCut=1800, wind=0.5, atk=0.01, rel=0.6, shimmer=0.35|
	var trig, env, ice, grains, harmonic, windSig, sig;
	trig = K2A.ar(t_trig);
	env = EnvGen.kr(Env.perc(atk, rel), trig, doneAction: 0);

	ice = WhiteNoise.ar(0.22) + (PinkNoise.ar(0.18));
	ice = RLPF.ar(ice, iceCut.clip(120, 12000), 0.28);

	grains = Dust.ar(grainRate.clip(0.5, 80));
	grains = grains * Decay2.ar(grains, 0.002, 0.045);
	grains = SinOsc.ar(TRand.ar(0.7, 2.6, grains) * freq * 4) * grains;

	harmonic = SinOsc.ar(freq) * 0.35 + SinOsc.ar(freq * 2.01) * 0.18 + SinOsc.ar(freq * 3.99) * 0.09;
	harmonic = harmonic * (0.65 + (SinOsc.kr(0.09).range(0, 0.7)));

	windSig = LPF.ar(WhiteNoise.ar(0.15), 900 + (SinOsc.kr(0.13).range(0, 1400)));
	windSig = windSig * (0.4 + (SinOsc.kr(0.07).range(0, 0.9)));

	sig = (ice * 0.55 + grains * shimmer + harmonic + windSig * wind) * env * amp;
	Pan2.ar(LeakDC.ar(sig), pan);
}).fadeTime_(4).play;

Pbindef(\hipopotamoGeloSeq,
	\dur, Pseq([1.5, 0.75, 1.25, 0.5, 2, 0.375, 1.75, 0.5], inf),
	\freq, Pseq([55, 55, 58.27, 49, 55, 61.74, 55, 43.65], inf),
	\grainRate, Pseq([4, 7, 12, 22, 5, 34, 9, 48], inf),
	\iceCut, Pseq([900, 1400, 2200, 3200, 1100, 4800, 1800, 6500], inf),
	\wind, Pseq([0.25, 0.35, 0.5, 0.7, 0.3, 0.9, 0.45, 1.0], inf),
	\shimmer, Pseq([0.15, 0.25, 0.4, 0.55, 0.2, 0.7, 0.35, 0.8], inf),
	\amp, Pexprand(0.11, 0.2, inf),
	\pan, Pseq([-0.2, 0.15, -0.35, 0.3, 0, 0.45, -0.25, 0.2], inf),
	\t_trig, 1
);

Ndef(\hipopotamoGelo)[1] = \set -> Pbindef(\hipopotamoGeloSeq);

Ndef(\hipopotamoGelo)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.95, 0.88, 0.42)
};
Ndef(\hipopotamoGelo).set(\wet10, 0.42);
)


// ROUND 02 | MODE: COMPOSE | STATUS: FALLBACK
(
s.waitForBoot({
    ~enableRecording = false;
    if (~synthBus.isNil) { ~synthBus = Bus.audio(s, 2); };

    SynthDef(\medSafetyLimiter, {
        var sig = In.ar(0, 2);
        sig = LeakDC.ar(sig);
        sig = Limiter.ar(sig, 0.85, 0.01);
        ReplaceOut.ar(0, sig);
    }).add;
    s.sync;
    ServerTree.add({ Synth.tail(RootNode(s), \medSafetyLimiter) });
    if (s.serverRunning) { Synth.tail(RootNode(s), \medSafetyLimiter); };

    SynthDef(\medGlassBuoy, { |out=0, freq=660, amp=0.1, pan=0, decay=1|
        var env = EnvGen.ar(Env.perc(0.002, decay), doneAction: 2);
        var mod = SinOsc.ar(freq * 2.71) * (freq * 0.7 * env);
        var sig = SinOsc.ar(freq + mod) + (SinOsc.ar(freq * 1.51) * 0.35);
        Out.ar(out, Pan2.ar(sig * env, pan, amp));
    }).add;

    SynthDef(\medSaltSnap, { |out=0, freq=1800, amp=0.08, pan=0, decay=0.18|
        var env = EnvGen.ar(Env.perc(0.001, decay), doneAction: 2);
        var noise = BPF.ar(WhiteNoise.ar, freq, 0.18) * 7;
        var tone = SinOsc.ar(freq * 0.52);
        var sig = (noise + tone * 0.25) * env;
        Out.ar(out, Pan2.ar(sig, pan, amp));
    }).add;

    SynthDef(\medTideThump, { |out=0, freq=72, amp=0.1, pan=0, decay=1.2|
        var env = EnvGen.ar(Env.perc(0.01, decay), doneAction: 2);
        var body = SinOsc.ar(freq * [1, 2.03], 0, [0.65, 0.3]).sum;
        var grit = LPF.ar(WhiteNoise.ar, 280) * 0.12;
        Out.ar(out, Pan2.ar((body + grit) * env, pan, amp));
    }).add;
    s.sync;

    Ndef(\medOceanSwell, { |amp=0, cutoff=900, rate=0.09|
        var breath = SinOsc.kr(rate).range(0.12, 1);
        var wash = PinkNoise.ar(0.22) + (SinOsc.ar([47, 48.3]) * 0.12);
        var filtered = LPF.ar(wash, cutoff);
        [filtered, DelayC.ar(filtered, 0.08, SinOsc.kr(0.13).range(0.012, 0.06))] * breath * amp;
    });

    Ndef(\medStraitCurrent, { |amp=0, drift=0.12, tone=430|
        var pulse = SinOsc.kr(drift).range(0.25, 1);
        var current = BPF.ar(PinkNoise.ar(0.35), tone, 0.42) * 3;
        var low = SinOsc.ar([55, 55.7], 0, 0.12);
        [current + low[0], current + low[1]] * pulse * amp;
    });

    Ndef(\medMasterMix, {
        var dry = In.ar(~synthBus, 2);
        var sea = Ndef.ar(\medOceanSwell, 2);
        var strait = Ndef.ar(\medStraitCurrent, 2);
        dry + sea + strait;
    });
    Ndef(\medMasterMix)[10] = \filter -> { |in|
        FreeVerb2.ar(in[0], in[1], 1.0, 0.86, 0.24)
    };
    Ndef(\medMasterMix)[11] = \filter -> { |in|
        AllpassC.ar(in, 0.18, [0.11, 0.14], 1.2)
    };
    Ndef(\medMasterMix).set(\wet10, 0, \wet11, 0);
    Ndef(\medMasterMix).play;
    s.sync;

    Pbindef(\medBuoySeq,
        \instrument, \medGlassBuoy, \out, ~synthBus,
        \dur, Pseq([1.5, 0.75, 1.25, 2, 0.5, 1], inf),
        \freq, Pseq([659, 784, 880, 988, 784, 698], inf),
        \decay, Pseq([1.1, 0.7, 1.4, 0.8], inf),
        \amp, 0.075, \pan, Pwhite(-0.7, 0.7)
    );

    Pbindef(\medSaltSeq,
        \instrument, \medSaltSnap, \out, ~synthBus,
        \dur, Pseq([0.25, 0.75, 0.5, 1.25, 0.25, 0.5], inf),
        \freq, Pexprand(900, 4200),
        \decay, Pwhite(0.06, 0.22),
        \amp, 0.035, \pan, Pwhite(-0.9, 0.9)
    );

    Pbindef(\medTideSeq,
        \instrument, \medTideThump, \out, ~synthBus,
        \dur, Pseq([2, 1, 1.5, 2.5], inf),
        \freq, Pseq([73, 82, 73, 65], inf),
        \decay, 1.35, \amp, 0.07, \pan, 0
    );

    Tdef(\masterScore, {
        0.5.wait;
        "0:00 - A bacia respira; a linha costeira emerge.".postln;
        Ndef(\medOceanSwell).fadeTime = 4;
        Ndef(\medOceanSwell).xset(\amp, 0.19, \cutoff, 750, \rate, 0.08);
        Pbindef(\medBuoySeq).play;
        5.wait;

        "0:06 - O estreito de Gibraltar: corrente estreita, passagem atlântica.".postln;
        Ndef(\medStraitCurrent).fadeTime = 2;
        Ndef(\medStraitCurrent).xset(\amp, 0.12, \drift, 0.16, \tone, 680);
        Pbindef(\medSaltSeq).play;
        4.do { |i|
            Ndef(\medStraitCurrent).xset(\tone, [680, 1100, 520, 1450][i]);
            2.wait;
        };

        "0:18 - Mar interior em movimento; águas e margens se entrelaçam.".postln;
        Pbindef(\medTideSeq).play;
        Ndef(\medOceanSwell).xset(\cutoff, 1800, \rate, 0.13);
        Ndef(\medMasterMix).set(\wet10, 0.26, \wet11, 0.14);
        4.do { |i|
            Pbindef(\medSaltSeq, \dur, Pseq([[0.25, 0.5, 0.25, 1][i], 0.75, 0.5], inf));
            Ndef(\medOceanSwell).xset(\cutoff, [1200, 2600, 900, 1900][i]);
            2.wait;
        };

        "0:27 - Flashback: a superfície rareia, restam boias distantes.".postln;
        Pbindef(\medSaltSeq).stop;
        Pbindef(\medTideSeq).stop;
        Ndef(\medStraitCurrent).fadeTime = 3;
        Ndef(\medStraitCurrent).xset(\amp, 0.025, \tone, 360);
        Ndef(\medOceanSwell).xset(\amp, 0.09, \cutoff, 520);
        Ndef(\medMasterMix).set(\wet10, 0.12, \wet11, 0.08);
        5.wait;

        "0:32 - Retorno ao pulso inicial; a bacia se fecha em calma.".postln;
        Pbindef(\medBuoySeq, \freq, Pseq([659, 784, 880, 988, 784, 698], inf));
        Pbindef(\medBuoySeq).play;
        Ndef(\medOceanSwell).xset(\amp, 0.12, \cutoff, 820, \rate, 0.08);
        5.wait;

        "0:37 - Corte final: o Mediterrâneo permanece entre três continentes.".postln;
        Pbindef(\medBuoySeq).stop;
        Pbindef(\medSaltSeq).stop;
        Pbindef(\medTideSeq).stop;
        Ndef(\medOceanSwell).clear(2);
        Ndef(\medStraitCurrent).clear(2);
        Ndef(\medMasterMix).clear(2);
        Pbindef(\medBuoySeq).clear;
        Pbindef(\medSaltSeq).clear;
        Pbindef(\medTideSeq).clear;
        "Score Complete.".postln;
        Tdef(\masterScore).stop;
    });
    Tdef(\masterScore).play;
});
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// ============================================================
// ROUND 04 — Paisagem: "Ó Formas alvas, brancas..."
// Névoas alvas + carrilhões translúcidos sobre ressonâncias graves
// ============================================================

// --- Layer 1: \nevoaAlva — névoa contínua + subs underground ---
Ndef(\nevoaAlva).fadeTime = 6;
Ndef(\nevoaAlva, { |amp=0.12, cutoff=900, subFreq=41.2, fog=0.55, drift=0.05, breath=0.09|
	var lfo, fogSig, sub, shimmer, sig;
	// deriva lenta: nunca estático, nunca interrompido
	lfo = LFNoise1.kr(drift).range(0.65, 1.35);
	fogSig = (PinkNoise.ar(fog) + BrownNoise.ar(fog * 0.65)) * lfo;
	fogSig = LPF.ar(fogSig, (cutoff * lfo).clip(180, 6000));
	// ressonância subterrânea com batimento lento (micro-afinação)
	sub = SinOsc.ar(subFreq * (1 + (LFNoise1.kr(0.021) * 0.0035)));
	sub = sub + (SinOsc.ar(subFreq * 2.004) * 0.42);
	sub = sub + (SinOsc.ar(subFreq * 3.01) * 0.14);
	// véus harmônicos constelares, levemente desafinados entre si
	shimmer = SinOsc.ar([329.63, 329.63 * 1.0037, 493.88 * 0.9989, 659.25], 0, [0.10, 0.09, 0.05, 0.03]).sum;
	shimmer = shimmer * (0.6 + (SinOsc.kr(0.037).range(0, 0.7)));
	sig = LeakDC.ar((fogSig * 0.42) + (sub * 0.34) + (shimmer * 0.16));
	sig = sig + (BPF.ar(WhiteNoise.ar, 2400 * lfo, 0.4) * breath);
	Pan2.ar(sig * amp, 0);
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
	var wet;
	wet = FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.32);
	wet = CombC.ar(wet, 0.4, [0.31, 0.43], 2.4);
	wet;
};
Ndef(\nevoaAlva).set(\wet10, 0.36);

// --- Layer 2: \carrilhoTranslucido — carrilhões de vidro, incenso, vozes veladas ---
Ndef(\carrilhoTranslucido).fadeTime = 5;
Ndef(\carrilhoTranslucido, { |freq=523.25, amp=0.09, pan=0, t_trig=1, decay=2.6, modIdx=0.7, mist=0.35|
	var trig, env, mod1, mod2, bell, breath, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.006, decay.clip(0.2, 6.0));
	// FM cristalina: parciales entre si micro-afinados
	mod1 = SinOsc.ar(freq * 2.71) * (freq * modIdx * env);
	mod2 = SinOsc.ar(freq * 3.53) * (freq * 0.42 * env);
	bell = SinOsc.ar(freq + mod1 + mod2) * 0.6;
	bell = bell + (SinOsc.ar(freq * 1.5013) * 0.22 * env);
	bell = bell + (SinOsc.ar(freq * 2.0021) * 0.11 * env);
	// sopro de incenso / neblina: respiração filtrada
	breath = BPF.ar(PinkNoise.ar(0.22), freq * 1.6, 0.3) * mist * env;
	sig = LeakDC.ar(bell + breath).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;

Ndef(\carrilhoTranslucido)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.86, 0.3);
};
Ndef(\carrilhoTranslucido).set(\wet10, 0.34);

// --- Fluxo: carrilhões flutuando, respirando sobre a névoa ---
Pbindef(\carrilhoSeq,
	\dur, Pseq([2.4, 1.6, 3.2, 2.0, 1.2, 4.0, 2.8, 1.8], inf),
	\scale, Scale.mixolydian,
	\root, 2,
	\octave, 5,
	\degree, Pseq([0, 4, 2, 6, 4, 7, 3, 1], inf),
	\decay, Pwhite(2.0, 4.2, inf),
	\modIdx, Pexprand(0.35, 1.1, inf),
	\mist, Pwhite(0.2, 0.6, inf),
	\amp, Pwhite(0.055, 0.105, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\carrilhoTranslucido).quant = 1;
Ndef(\carrilhoTranslucido)[1] = \set -> Pbindef(\carrilhoSeq);

// --- Deriva contínua da névoa (mutação lenta, sem cortes) ---
Ndef(\nevoaAlva).quant = 1;
Ndef(\nevoaAlva)[1] = \set -> Pbindef(\nevoaDeriva,
	\dur, Pseq([8.0, 12.0, 10.0, 16.0], inf),
	\cutoff, Pseq([620, 980, 760, 1240], inf),
	\subFreq, Pseq([41.2, 43.65, 38.89, 46.25], inf),
	\fog, Pseq([0.42, 0.62, 0.5, 0.72], inf),
	\drift, Pseq([0.035, 0.055, 0.045, 0.07], inf),
	\breath, Pseq([0.05, 0.11, 0.08, 0.14], inf),
	\amp, Pseq([0.10, 0.14, 0.11, 0.13], inf)
);
)

