// PERFORMANCE BENCHMARK: Qwen 3.8 2.4T (openrouter:qwen/qwen3.8-2.4t-a95b)
// Date: 2026-12-01T16:15:51.266741+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// === LÂMINAS DE GELO RASPANDO EM CRISTAL INSTÁVEL ===
Ndef(\iceScrape).fadeTime = 3;
Ndef(\iceScrape, { |freq=1800, amp=0.2, pan=0.0, atk=0.01, rel=0.6, cutoff=3200, rq=0.08, t_trig=1|
    var env, sig, scrape, crystal;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    scrape = BPF.ar(WhiteNoise.ar, (cutoff * LFNoise1.kr(0.3).range(0.5, 1.8)).clip(200, 12000), rq.clip(0.05, 1.0));
    scrape = scrape * (1 / rq.sqrt).clip(1, 6);
    crystal = Ringz.ar(Dust.ar(4), freq * LFNoise1.kr(2).range(0.98, 1.02), 0.35);
    crystal = crystal + Ringz.ar(Dust.ar(6), freq * 2.31, 0.18);
    crystal = (crystal * 2.5).tanh;
    sig = (scrape * 0.6) + (crystal * 0.4);
    sig = sig * env;
    sig = Pan2.ar(sig, pan);
    Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Pbindef(\iceScrapeSeq,
    \dur, Pseq([0.4, 0.7, 0.2, 1.1, 0.3, 0.9, 0.15, 0.6, 1.4, 0.25], inf),
    \freq, Pexprand(1200, 4800, inf),
    \cutoff, Pexprand(1800, 7000, inf),
    \rq, Pwhite(0.05, 0.15, inf),
    \amp, Pexprand(0.12, 0.22, inf),
    \pan, Pwhite(-0.8, 0.8, inf),
    \rel, Pwhite(0.2, 0.8, inf),
    \t_trig, 1
);
Ndef(\iceScrape).quant = 1;
Ndef(\iceScrape)[1] = \set -> Pbindef(\iceScrapeSeq);

// === ESTALIDOS GRANULARES QUE ACELERAM COMO CASCOS NUM ESPELHO CONGELADO ===
Ndef(\hoofCrackle).fadeTime = 2;
Ndef(\hoofCrackle, { |freq=800, amp=0.2, pan=0.0, atk=0.001, rel=0.08, t_trig=1|
    var env, sig, grain, click;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    grain = BPF.ar(WhiteNoise.ar, freq.clip(200, 14000), 0.3);
    grain = grain * (1 / 0.3.sqrt).clip(1, 6);
    click = Decay2.ar(K2A.ar(t_trig), 0.0005, 0.008) * 0.5;
    sig = (grain + click) * env;
    sig = Pan2.ar(sig, pan);
    Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Pbindef(\hoofCrackleSeq,
    \dur, Pseq([1.2, 0.9, 0.7, 0.5, 0.35, 0.22, 0.14, 0.09, 0.06, 0.04, 0.03, Rest(2.5)], inf),
    \freq, Pexprand(600, 3500, inf),
    \amp, Pseq([0.14, 0.15, 0.16, 0.17, 0.18, 0.19, 0.2, 0.21, 0.22, 0.22, 0.2, 0.18], inf),
    \pan, Pwhite(-0.9, 0.9, inf),
    \rel, Pwhite(0.03, 0.12, inf),
    \t_trig, 1
);
Ndef(\hoofCrackle).quant = 1;
Ndef(\hoofCrackle)[1] = \set -> Pbindef(\hoofCrackleSeq);

// === SOPRO GLACIAL HARMÔNICO — A MONÓTONA CANÇÃO DA ETERNIDADE ===
Ndef(\glacialBreath).fadeTime = 6;
Ndef(\glacialBreath, { |freq=110, amp=0.2, pan=0.0, atk=2.0, rel=6.0, cutoff=800, t_trig=1|
    var env, sig, harmonics, breath;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    harmonics = Mix.fill(5, { |i|
        SinOsc.ar(freq * (i + 1) * LFNoise1.kr(0.08 + (i * 0.02)).range(0.998, 1.002), 0, 1.0 / (i + 1))
    }) / 5.sqrt;
    breath = LPF.ar(PinkNoise.ar(0.15), cutoff.clip(100, 4000));
    breath = breath * SinOsc.kr(0.06).range(0.3, 1.0);
    sig = (harmonics * 0.7) + (breath * 0.3);
    sig = sig * env;
    sig = Splay.ar([sig, DelayC.ar(sig, 0.15, 0.03)]);
    Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Pbindef(\glacialBreathSeq,
    \dur, Pseq([8.0, 10.0, 7.0, 12.0], inf),
    \freq, Pseq([82.41, 98, 73.42, 87.31], inf),
    \cutoff, Pwhite(400, 1200, inf),
    \amp, Pwhite(0.16, 0.22, inf),
    \pan, Pwhite(-0.3, 0.3, inf),
    \atk, Pwhite(1.5, 3.5, inf),
    \rel, Pwhite(4.0, 8.0, inf),
    \t_trig, 1
);
Ndef(\glacialBreath).quant = 1;
Ndef(\glacialBreath)[1] = \set -> Pbindef(\glacialBreathSeq);

// === CÉU COR DE CHUMBO — SÉCULOS DESFILANDO COMO SOMBRAS ===
Ndef(\leadSky).fadeTime = 8;
Ndef(\leadSky, { |freq=55, amp=0.18, pan=0.0, atk=3.0, rel=9.0, cutoff=300, t_trig=1|
    var env, sig, sub, shadow;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    sub = SinOsc.ar(freq) + SinOsc.ar(freq * 1.003);
    sub = sub / 2.sqrt;
    shadow = LPF.ar(BrownNoise.ar(0.3), cutoff.clip(60, 2000));
    shadow = shadow * LFNoise1.kr(0.04).range(0.2, 0.8);
    sig = (sub * 0.65) + (shadow * 0.35);
    sig = sig * env;
    sig = sig + CombC.ar(sig, 0.4, 0.37, 4, 0.2);
    sig = Splay.ar([sig, DelayC.ar(sig, 0.2, 0.06)]);
    Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Pbindef(\leadSkySeq,
    \dur, Pseq([12.0, 15.0, 10.0, 18.0], inf),
    \freq, Pseq([55, 49, 61.74, 43.65], inf),
    \cutoff, Pwhite(150, 500, inf),
    \amp, Pwhite(0.14, 0.2, inf),
    \pan, Pwhite(-0.2, 0.2, inf),
    \atk, Pwhite(2.5, 5.0, inf),
    \rel, Pwhite(6.0, 12.0, inf),
    \t_trig, 1
);
Ndef(\leadSky).quant = 1;
Ndef(\leadSky)[1] = \set -> Pbindef(\leadSkySeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// === O CORTIÇO: ARCO NARRATIVO COMPLETO ===
// Despertar líquido → Clímax polirrítmico → Epílogo noturno portuário

if(~corticoBus.isNil or: { ~corticoBus.index.isNil }) { ~corticoBus = Bus.audio(s, 2); };

// --- SynthDef 1: Bica d'água / Roupa batida ---
SynthDef(\corticoWaterBeat, { |out=0, freq=800, amp=0.2, pan=0, atk=0.005, rel=0.3, cutoff=2000, rq=0.15, mode=0|
    var env, sig, noise, reson, drop;
    env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.1), rel.clip(0.05, 2.0)), doneAction: 2);
    noise = Select.ar(mode.clip(0, 1), [
        WhiteNoise.ar(1.0),
        PinkNoise.ar(0.7) + (Impulse.ar(freq * 0.5) * 0.25)
    ]);
    reson = BPF.ar(noise, cutoff.clip(80, 12000), rq.clip(0.05, 1.0)) * 3.5;
    drop = SinOsc.ar(freq.clip(100, 6000)) * 0.12;
    sig = (reson + drop) * env;
    Out.ar(out, Pan2.ar(sig, pan) * amp);
}).add;

// --- SynthDef 2: Dinamite / Estrondo surdo ---
SynthDef(\corticoDynamite, { |out=0, freq=40, amp=0.35, pan=0, atk=0.001, rel=2.5, boomAmt=0.7|
    var env, sig, sub, crack, body;
    env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.05), rel.clip(0.5, 6.0), curve: (0 - 6)), doneAction: 2);
    sub = SinOsc.ar(freq.clip(20, 120)) + (SinOsc.ar(freq.clip(20, 120) * 1.5) * 0.4);
    sub = sub / 2.sqrt;
    crack = HPF.ar(WhiteNoise.ar(1.0), 3000) * Decay2.ar(Impulse.ar(0), 0.001, 0.06);
    body = LPF.ar(BrownNoise.ar(0.6), 400);
    sig = (sub * boomAmt.clip(0.0, 1.0)) + (crack * 0.35) + (body * (1.0 - boomAmt.clip(0.0, 1.0)));
    sig = sig.fold2(0.85);
    sig = sig * env;
    Out.ar(out, Pan2.ar(sig, pan) * amp);
}).add;

// --- SynthDef 3: Sino de bronze ---
SynthDef(\corticoBellBronze, { |out=0, freq=220, amp=0.25, pan=0, atk=0.002, rel=4.0, bright=1.0|
    var env, sig, partials, strike, echo;
    env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.05), rel.clip(0.5, 8.0), curve: (0 - 4)), doneAction: 2);
    partials = Mix.fill(6, { |i|
        var ratio = [1.0, 2.0, 2.74, 3.76, 4.07, 5.41].at(i);
        var pAmp = [1.0, 0.6, 0.45, 0.3, 0.2, 0.12].at(i);
        SinOsc.ar(freq.clip(60, 2000) * ratio * bright.clip(0.5, 2.0)) * pAmp
    });
    partials = partials / 6.sqrt;
    strike = HPF.ar(WhiteNoise.ar(0.4), 2000) * Decay2.ar(Impulse.ar(0), 0.001, 0.03);
    sig = (partials * 0.85) + (strike * 0.15);
    echo = CombC.ar(sig, 0.35, 0.31, 3, 0.18);
    sig = (sig + echo) * env;
    Out.ar(out, Pan2.ar(sig, pan) * amp);
}).add;

// --- SynthDef 4: Marrão de aço contra granito ---
SynthDef(\corticoSteelGranite, { |out=0, freq=3000, amp=0.2, pan=0, atk=0.001, rel=0.15, metallic=0.5|
    var env, sig, ring, noise, clink;
    env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.02), rel.clip(0.03, 0.6), curve: (0 - 8)), doneAction: 2);
    ring = Ringz.ar(Impulse.ar(0), freq.clip(500, 15000), 0.08) * 2.5;
    noise = BPF.ar(WhiteNoise.ar(0.6), freq.clip(500, 15000) * 0.7, 0.3);
    clink = SinOsc.ar(freq.clip(500, 15000) * 1.33) * Decay2.ar(Impulse.ar(0), 0.001, 0.04);
    sig = ((ring + clink) * metallic.clip(0.0, 1.0)) + (noise * (1.0 - metallic.clip(0.0, 1.0)));
    sig = sig * env;
    Out.ar(out, Pan2.ar(sig, pan) * amp);
}).add;

// --- Ndef textura: Manhã carioca (água, vozes, calor) ---
Ndef(\corticoMorningTex, { |warmth=0.5, flowRate=0.08, cutoff=600, voiceAmt=0.15|
    var sig, water, drone, voices, lfo;
    lfo = LFNoise1.kr(flowRate.clip(0.01, 0.5)).range(0.3, 1.0);
    water = BPF.ar(PinkNoise.ar(0.3), cutoff.clip(100, 4000), 0.2) * lfo;
    drone = (SinOsc.ar(110) * 0.08) + (SinOsc.ar(165) * 0.05);
    drone = drone * LFNoise1.kr(0.03).range(0.4, 1.0);
    voices = BPF.ar(PinkNoise.ar(0.2), 900, 0.4) * LFNoise1.kr(0.2).range(0.0, voiceAmt.clip(0.0, 0.5));
    sig = (water * warmth.clip(0.0, 1.0)) + (drone * 0.4) + voices;
    sig = LPF.ar(sig, 3500);
    Splay.ar([sig, DelayC.ar(sig, 0.15, 0.04)]);
}).fadeTime_(3);

// --- Ndef textura: Mar noturno no cais ---
Ndef(\corticoSeaNightTex, { |seaDepth=0.6, waveRate=0.05, rustAmt=0.2, shellAmt=0.1|
    var sig, waves, deep, rust, shells;
    waves = LPF.ar(BrownNoise.ar(0.4), 350) * SinOsc.kr(waveRate.clip(0.01, 0.3)).range(0.2, 0.9);
    deep = (SinOsc.ar(38) * 0.12) + (SinOsc.ar(55) * 0.06);
    deep = deep * LFNoise1.kr(0.02).range(0.3, 0.8);
    rust = BPF.ar(WhiteNoise.ar(0.08), 2800, 0.08) * LFNoise1.kr(0.15).range(0.0, rustAmt.clip(0.0, 0.5));
    shells = BPF.ar(WhiteNoise.ar(0.06), 5500, 0.05) * LFNoise1.kr(0.3).range(0.0, shellAmt.clip(0.0, 0.4));
    sig = (waves * seaDepth.clip(0.0, 1.0)) + (deep * 0.3) + rust + shells;
    sig = sig + CombC.ar(sig, 0.5, 0.45, 5, 0.2);
    Splay.ar([sig, DelayC.ar(sig, 0.2, 0.07)]);
}).fadeTime_(4);

// --- Master submix ---
Ndef(\pieceMix_Cortico, {
    var synthIn, morning, sea, sig, verb;
    synthIn = In.ar(~corticoBus, 2);
    morning = Ndef.ar(\corticoMorningTex, 2);
    sea = Ndef.ar(\corticoSeaNightTex, 2);
    sig = synthIn + (morning * 0.45) + (sea * 0.45);
    verb = FreeVerb2.ar(sig[0], sig[1], 0.38, 0.72, 0.42);
    sig = sig + (verb * 0.28);
    sig = Compander.ar(sig, sig, 0.35, 1.0, 0.4, 0.01, 0.15);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

// --- Timeline ---
Tdef(\pieceScore_Cortico, {
    s.sync;

    // ========== SEÇÃO 1: DESPERTAR LÍQUIDO (0–10s) ==========
    Ndef(\corticoMorningTex).set(\warmth, 0.75, \flowRate, 0.14, \cutoff, 900, \voiceAmt, 0.0);
    Ndef(\corticoSeaNightTex).set(\seaDepth, 0.0, \waveRate, 0.05, \rustAmt, 0.0, \shellAmt, 0.0);

    Pbindef(\corticoWaterSeq,
        \instrument, \corticoWaterBeat,
        \out, ~corticoBus,
        \dur, Pseq([0.4, 0.3, 0.55, 0.35, 0.6, 0.25, 0.45, 0.5], inf),
        \freq, Pexprand(600, 2200, inf),
        \cutoff, Pexprand(1200, 5500, inf),
        \rq, Pwhite(0.08, 0.22, inf),
        \mode, 0,
        \atk, Pwhite(0.002, 0.008, inf),
        \rel, Pwhite(0.15, 0.45, inf),
        \amp, Pexprand(0.07, 0.16, inf),
        \pan, Pwhite(-0.6, 0.6, inf)
    ).play;

    Pbindef(\corticoBeatSeq,
        \instrument, \corticoWaterBeat,
        \out, ~corticoBus,
        \dur, Pseq([0.5, 0.5, 0.25, 0.25, 1.0, 0.5, 0.25, 0.75], inf),
        \freq, Pexprand(180, 550, inf),
        \cutoff, Pexprand(350, 1400, inf),
        \rq, Pwhite(0.2, 0.5, inf),
        \mode, 1,
        \atk, 0.003,
        \rel, Pwhite(0.06, 0.18, inf),
        \amp, Pexprand(0.09, 0.2, inf),
        \pan, Pwhite(-0.4, 0.4, inf)
    ).play;

    4.wait;
    // Vozes começam a surgir
    Ndef(\corticoMorningTex).set(\voiceAmt, 0.12);

    6.wait;

    // ========== SEÇÃO 2: CLÍMAX POLIRRÍTMICO (10–22s) ==========
    Pbindef(\corticoWaterSeq).stop;
    Pbindef(\corticoBeatSeq).stop;

    Ndef(\corticoMorningTex).set(\warmth, 0.15, \flowRate, 0.03, \cutoff, 250, \voiceAmt, 0.3);

    Pbindef(\corticoDynSeq,
        \instrument, \corticoDynamite,
        \out, ~corticoBus,
        \dur, Pseq([3.0, 2.2, 3.8, 1.8, 2.8], inf),
        \freq, Pexprand(28, 65, inf),
        \boomAmt, Pwhite(0.55, 0.9, inf),
        \atk, 0.001,
        \rel, Pwhite(1.5, 3.5, inf),
        \amp, Pexprand(0.18, 0.32, inf),
        \pan, Pwhite(-0.5, 0.5, inf)
    ).play;

    Pbindef(\corticoSteelSeq,
        \instrument, \corticoSteelGranite,
        \out, ~corticoBus,
        \dur, Pseq([0.25, 0.25, 0.5, 0.25, 0.25, 0.25, 0.75, 0.25, 0.5], inf),
        \freq, Pexprand(2200, 9000, inf),
        \metallic, Pwhite(0.45, 0.9, inf),
        \atk, 0.001,
        \rel, Pwhite(0.06, 0.22, inf),
        \amp, Pexprand(0.08, 0.2, inf),
        \pan, Pwhite(-0.7, 0.7, inf)
    ).play;

    6.wait;
    // Intensificação: pregões e risadas
    Ndef(\corticoMorningTex).set(\voiceAmt, 0.45, \warmth, 0.1);

    6.wait;

    // ========== SEÇÃO 3: EPÍLOGO NOTURNO (22–35s) ==========
    Pbindef(\corticoDynSeq).stop;
    Pbindef(\corticoSteelSeq).stop;

    Ndef(\corticoMorningTex).fadeTime = 5;
    Ndef(\corticoMorningTex).set(\warmth, 0.0, \voiceAmt, 0.0);
    Ndef(\corticoSeaNightTex).fadeTime = 4;
    Ndef(\corticoSeaNightTex).set(\seaDepth, 0.85, \waveRate, 0.035, \rustAmt, 0.35, \shellAmt, 0.2);

    Pbindef(\corticoBellSeq,
        \instrument, \corticoBellBronze,
        \out, ~corticoBus,
        \dur, Pseq([2.5, 3.5, 2.0, 4.5, 3.0, 5.0], inf),
        \freq, Pseq([185, 220, 165, 196, 147, 131], inf),
        \bright, Pwhite(0.8, 1.25, inf),
        \atk, 0.002,
        \rel, Pwhite(3.0, 5.5, inf),
        \amp, Pexprand(0.1, 0.2, inf),
        \pan, Pwhite(-0.3, 0.3, inf)
    ).play;

    8.wait;
    // Sinos se afastam, mar domina
    Pbindef(\corticoBellSeq, \amp, Pexprand(0.05, 0.12, inf), \dur, Pseq([4.0, 5.5, 6.0], inf));
    Ndef(\corticoSeaNightTex).set(\seaDepth, 1.0, \shellAmt, 0.35, \rustAmt, 0.45);

    5.wait;

    // ========== FADE OUT ==========
    Pbindef(\corticoBellSeq).stop;
    Ndef(\corticoSeaNightTex).fadeTime = 6;
    Ndef(\corticoSeaNightTex).set(\seaDepth, 0.0);
    Ndef(\corticoMorningTex).clear(6);
    Ndef(\corticoSeaNightTex).clear(7);
    Ndef(\pieceMix_Cortico).clear(8);
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
{
// Bateria acelerada e cromática; baixo sem centro tonal.
// Os demais Ndefs e efeitos da composição permanecem intactos.
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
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
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not }
            and: { d.contains("wavetable").not }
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
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, strike, sweep, sig;
        env = EnvGen.kr(Env.adsr(0.003, 0.14, 0.35, 0.12), gate, doneAction: 2);
        strike = EnvGen.kr(Env.perc(0.001, 0.065));
        sweep = freq * (1 + (strike * 1.8 * vel));
        sig = SinOsc.ar(sweep) * 0.65;
        sig = sig + (Pulse.ar(freq * 1.003, 0.38) * 0.24);
        sig = sig + (BPF.ar(WhiteNoise.ar(0.3), (freq * 7.13).clip(40, 18000), 0.4.clip(0.05, 1)) * strike);
        sig = RLPF.ar(sig, Lag.kr(lpf, 0.04).clip(40, 18000), 0.48.clip(0.05, 1));
        sig = HPF.ar(sig, Lag.kr(hpf, 0.04).clip(40, 18000));
        Out.ar(out, Pan2.ar(LeakDC.ar(sig).tanh * env * vel * Lag.kr(vol, 0.03) * 0.35, Lag.kr(pan, 0.03)));
    }).add;

    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, impact, mod, sig;
        env = EnvGen.kr(Env.adsr(0.004, 0.18, 0.42, 0.22), gate, doneAction: 2);
        impact = EnvGen.kr(Env.perc(0.002, 0.21));
        mod = SinOsc.ar(freq * 1.414) * freq * (0.12 + (impact * vel * 1.6));
        sig = SinOsc.ar(freq + mod) * 0.65;
        sig = sig + (SinOsc.ar(freq * 2.731) * impact * 0.22);
        sig = sig + (Saw.ar(freq * 0.999) * 0.12);
        sig = RLPF.ar(sig, Lag.kr(lpf, 0.04).clip(40, 18000), 0.55.clip(0.05, 1));
        sig = HPF.ar(sig, Lag.kr(hpf, 0.04).clip(40, 18000));
        Out.ar(out, Pan2.ar(LeakDC.ar(sig).tanh * env * vel * Lag.kr(vol, 0.03) * 0.3, Lag.kr(pan, 0.03)));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echoes, wet, sig, decay;
        dry = In.ar(inBus, 2);
        decay = Lag.kr(fxDecay, 0.1).clip(0.15, 6);
        echoes = CombC.ar(dry, 0.4, [0.113, 0.173], decay) * 0.25;
        wet = FreeVerb2.ar(dry[0] + echoes[0], dry[1] + echoes[1],
            1, decay.linlin(0.15, 6, 0.2, 0.88), 0.55);
        sig = XFade2.ar(dry, wet, Lag.kr(fxMix, 0.05).clip(0, 1) * 2 - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { |zone| Array.newClear(128) });
    ~sliders = IdentityDictionary.new;
    ~specs = IdentityDictionary.new;
    [
        [\vol1, 0, 0.8, \lin], [\lpf1, 40, 18000, \exp],
        [\hpf1, 40, 18000, \exp], [\pan1, -1, 1, \lin],
        [\min1, 0, 127, \lin], [\max1, 0, 127, \lin],
        [\vol2, 0, 0.8, \lin], [\lpf2, 40, 18000, \exp],
        [\hpf2, 40, 18000, \exp], [\pan2, -1, 1, \lin],
        [\min2, 0, 127, \lin], [\max2, 0, 127, \lin],
        [\fxMix, 0, 1, \lin], [\fxDecay, 0.15, 6, \exp]
    ].do { |item, i|
        ~specs[item[0]] = ControlSpec(item[1], item[2], item[3]);
    };
    ~setDesignParam = { |key, value|
        var v;
        v = value;
        if([\min1, \max1, \min2, \max2].includes(key)) { v = v.round };
        ~ccVals[key] = v;
        ~buses[key].set(v);
        defer {
            if(~mainWin.notNil and: { ~mainWin.isClosed.not }) {
                if(~sliders[key].notNil) { ~sliders[key].value_(~specs[key].unmap(v)); };
            };
        };
    };
    ~releaseDesignNote = { |num, chan|
        2.do { |zone|
            var held, voice;
            held = ~notes[zone][num];
            if(held.notNil) {
                voice = held.removeAt(chan);
                if(voice.notNil) { voice.set(\gate, 0); };
            };
        };
    };
    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        if(vel == 0) {
            ~releaseDesignNote.(num, chan);
        } {
            2.do { |zone|
                var suffix, lo, hi, held, previous;
                suffix = (zone + 1).asString;
                lo = ~ccVals[("min" ++ suffix).asSymbol];
                hi = ~ccVals[("max" ++ suffix).asSymbol];
                held = ~notes[zone][num];
                if(held.isNil) { held = IdentityDictionary.new; ~notes[zone][num] = held; };
                previous = held.removeAt(chan);
                if(previous.notNil) { previous.set(\gate, 0); };
                if((num >= lo) and: { num <= hi }) {
                    held[chan] = Synth.head(~synthGroup, [\zone1Voice, \zone2Voice][zone], [
                        \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                        \vol, ~buses[("vol" ++ suffix).asSymbol].asMap,
                        \lpf, ~buses[("lpf" ++ suffix).asSymbol].asMap,
                        \hpf, ~buses[("hpf" ++ suffix).asSymbol].asMap,
                        \pan, ~buses[("pan" ++ suffix).asSymbol].asMap
                    ]);
                };
            };
        };
    }, srcID: ~myUid);
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        ~releaseDesignNote.(num, chan);
    }, srcID: ~myUid);
    MIDIdef.cc(\designCC, { |val, ccNum|
        ~cc.keysValuesDo { |key, number|
            if(number == ccNum) { ~setDesignParam.(key, ~specs[key].map(val / 127)); };
        };
    }, srcID: ~myUid);

    // Alterações nas sequências existentes, sem substituir seus timbres.
    Pbindef(\drumCallSeq,
        \dur, Pseq([0.125, 0.125, 0.0625, 0.1875, 0.125, 0.0625], inf),
        \freq, Pwhite(28, 61, inf).collect { |note| note.midicps },
        \cutoff, Pexprand(700, 6000, inf),
        \punch, Pwhite(0.55, 0.95, inf), \snap, Pwhite(0.2, 0.7, inf),
        \rel, Pwhite(0.07, 0.18, inf), \amp, Pwhite(0.16, 0.25, inf), \t_trig, 1
    );
    // skepticThought assume a região grave; saltos cromáticos, sem escala.
    Pbindef(\skepticThoughtSeq,
        \dur, Pseq([0.125, 0.1875, 0.0625, 0.125, 0.25], inf),
        \freq, Pwhite(28, 47, inf).collect { |note| note.midicps },
        \atk, 0.006, \rel, Pwhite(0.09, 0.22, inf),
        \cutoff, Pexprand(500, 2600, inf), \amp, Pwhite(0.08, 0.13, inf), \t_trig, 1
    );
    // Mantém o estado de volume atual de orchStrain, inclusive se estiver mudo.
    Pbindef(\orchStrainSeq,
        \dur, Pseq([0.25, 0.125, 0.125, 0.1875], inf),
        \freq, Pwhite(26, 46, inf).collect { |note| note.midicps },
        \atk, 0.015, \rel, 0.24, \t_trig, 1
    );

    ~cc[\openGui] = {
        defer {
        var pages, titles, labels;
        ~mainWin = Window("Pulso atonal — MIDI / bateria / baixo", Rect(100, 100, 620, 360));
        ~mainWin.background_(Color.fromHexString("#1A1A24"));
        titles = ["Zona 1: impacto", "Zona 2: metal / FM", "Master FX"];
        labels = [
            [[\vol1, "Volume (CC 7)"], [\lpf1, "LPF Hz (CC 74)"], [\hpf1, "HPF Hz (CC 75)"],
             [\pan1, "Pan (CC 10)"], [\min1, "Nota mínima"], [\max1, "Nota máxima"]],
            [[\vol2, "Volume (CC 20)"], [\lpf2, "LPF Hz (CC 21)"], [\hpf2, "HPF Hz (CC 22)"],
             [\pan2, "Pan (CC 23)"], [\min2, "Nota mínima"], [\max2, "Nota máxima"]],
            [[\fxMix, "Mix (CC 91)"], [\fxDecay, "Cauda / segundos (CC 92)"]]
        ];
        pages = Array.fill(3, { |pageIdx|
            CompositeView(~mainWin, Rect(10, 54, 600, 258)).visible_(pageIdx == 0)
        });
        titles.do { |title, pageIdx|
            Button(~mainWin, Rect(10 + (pageIdx * 202), 12, 194, 30))
            .states_([[title, Color.white, Color.fromHexString("#35354B")]])
            .action_({ |button|
                pages.do { |page, idx| page.visible_(idx == pageIdx); };
            });
            labels[pageIdx].do { |item, row|
                var key, slider;
                key = item[0];
                StaticText(pages[pageIdx], Rect(8, 8 + (row * 40), 170, 28))
                .string_(item[1]).stringColor_(Color.white);
                slider = Slider(pages[pageIdx], Rect(182, 12 + (row * 40), 400, 22));
                slider.value_(~specs[key].unmap(~ccVals[key]));
                slider.action_({ |view| ~setDesignParam.(key, ~specs[key].map(view.value)); });
                ~sliders[key] = slider;
            };
        };
        StaticText(~mainWin, Rect(18, 320, 584, 25))
        .string_("Zonas sobrepostas por faixa MIDI • CC em tempo real • sequências aceleradas")
        .stringColor_(Color.gray(0.8));
        ~mainWin.front;
    };
    };
    ~cc[\openGui].value;


    }.value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: FIXED
(
{
// === alvaMist: continuous white mist over subterranean resonance ===
Ndef(\alvaMist).fadeTime = 10.0;
Ndef(\alvaMist, { |amp=0.20, cutoff=450, depth=0.012, pan=0.0|
    var sig, lfo, drones, noise, comb;
    lfo = SinOsc.kr(0.025).range(0.55, 1.0);
    drones = Mix([
        SinOsc.ar(55, 0, 0.30),
        SinOsc.ar(55.35, 0, 0.25),
        SinOsc.ar(82.41, 0, 0.22),
        SinOsc.ar(82.9, 0, 0.18),
        SinOsc.ar(110 * (1 + (depth * SinOsc.kr(0.013))), 0, 0.15),
        SinOsc.ar(164.81 * (1 + (depth * LFNoise1.kr(0.008).range(-1, 1))), 0, 0.10)
    ]) / 6.sqrt;
    noise = BPF.ar(WhiteNoise.ar(0.06), cutoff * SinOsc.kr(0.035).range(0.6, 1.4), 0.35);
    sig = (drones * lfo * 2.5) + noise;
    sig = LPF.ar(sig, cutoff * 2.5);
    comb = CombC.ar(sig, 0.4, 0.18, 5.0) * 0.25;
    sig = sig + comb;
    sig = [sig, DelayC.ar(sig, 0.4, 0.025)];
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

// === cristalCarillon: translucent bell tones with micro-beating ===
Ndef(\cristalCarillon).fadeTime = 6.0;
Ndef(\cristalCarillon, { |freq=880, amp=0.20, pan=0.0, rel=5.0, bright=0.45, t_trig=1|
    var env, envP, sig, mod, car, partial;
    env = EnvGen.kr(Env.perc(0.004, rel, 1, -5), t_trig, doneAction: 0);
    envP = EnvGen.kr(Env.perc(0.002, rel * 0.55, 1, -4), t_trig, doneAction: 0);
    mod = SinOsc.ar(freq * 3.51) * (freq * bright * env * 1.8);
    car = SinOsc.ar(freq + mod);
    partial = SinOsc.ar(freq * 2.76, 0, 0.35) * envP;
    sig = (car + partial) / 2.sqrt;
    sig = [sig, DelayC.ar(sig, 0.25, 0.007)];
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\cristalCarillonSeq,
    \dur, Pseq([2.5, Rest(2.0), 3.5, Rest(1.5), 2.0, Rest(4.5), 5.0, Rest(2.5)], inf),
    \freq, Pseq([880, 1046.5, 1318.5, 1568, 1760, 2093, 1174.66, 987.77], inf),
    \rel, Pwhite(3.5, 8.0, inf),
    \bright, Pwhite(0.2, 0.65, inf),
    \pan, Pwhite(-0.6, 0.6, inf),
    \amp, Pwhite(0.12, 0.22, inf),
    \t_trig, 1
);
Ndef(\cristalCarillon)[1] = \set -> Pbindef(\cristalCarillonSeq);

// Spatial effects
Ndef(\alvaMist)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.45, 0.85, 0.5) };
Ndef(\alvaMist).set(\wet10, 0.35);
Ndef(\cristalCarillon)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.55, 0.92, 0.3) };
Ndef(\cristalCarillon).set(\wet10, 0.5);
}.value;
)

