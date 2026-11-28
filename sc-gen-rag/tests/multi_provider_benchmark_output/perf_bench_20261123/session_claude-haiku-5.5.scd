// PERFORMANCE BENCHMARK: Claude Haiku 5.5 (openrouter:anthropic/claude-haiku-5.5)
// Date: 2026-11-23T12:48:58.205041+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// ADD_INSTRUMENT: Gelo Infinito (lâminas de gelo, estalidos granulares e sopro glacial harmônico)
// Lâminas de gelo raspando em cristal instável
Ndef(\glacierBlades, { |amp=0.08, cutoff=2200, rq=0.2, drift=0.15, pan=0|
	var lfo, cut, scrape, sig;
	lfo = LFNoise1.kr(drift).range(0.6, 1.4);
	cut = (cutoff * lfo).clip(400, 6000);
	scrape = BPF.ar(PinkNoise.ar(0.5), cut, rq.clip(0.05, 1.0));
	scrape = scrape * LFNoise1.kr(7).range(0.2, 1.0);
	sig = [scrape, DelayC.ar(scrape, 0.05, SinOsc.kr(0.09).range(0.004, 0.02))];
	sig * amp;
}).fadeTime_(4).play;

// Estalidos granulares irregulares que aceleram como cascos num espelho congelado
Ndef(\glacierClicks, { |freq=1800, amp=0.1, pan=0, t_trig=0, ring=0.03|
	var trig, env, tick, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.0005, ring.clip(0.005, 0.1));
	tick = BPF.ar(WhiteNoise.ar, freq.clip(400, 6000), 0.15) + (SinOsc.ar(freq * 1.37) * 0.3);
	sig = tick * env;
	Pan2.ar(sig * amp, pan);
}).fadeTime_(2).play;

Pbindef(\glacierClicksSeq,
	\dur, Pseq([0.5, 0.4, 0.3, 0.22, 0.16, 0.12, 0.09, 0.07, 0.05], inf),
	\freq, Pwhite(900, 3200, inf),
	\ring, 0.03,
	\amp, Pexprand(0.06, 0.12, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\glacierClicks)[1] = \set -> Pbindef(\glacierClicksSeq);

// Sopro glacial harmônico que se dissolve no fim do gesto
Ndef(\glacierBreath, { |freq=110, amp=0.05, breath=0.2|
	var swell, tones, sig;
	swell = SinOsc.kr(breath).range(0.3, 1.0);
	tones = SinOsc.ar(freq * [1, 1.5, 2, 3], 0, 0.06);
	sig = Splay.ar(tones);
	sig * swell * amp;
}).fadeTime_(6).play;

// Pbindef(\glacierClicksSeq).stop; Ndef(\glacierClicks).fadeTime = 2; Ndef(\glacierClicks).clear(2); // Rollback: remove this instrument
// Ndef(\glacierBlades).fadeTime = 2; Ndef(\glacierBlades).clear(2); // Rollback: remove this instrument
// Ndef(\glacierBreath).fadeTime = 2; Ndef(\glacierBreath).clear(2); // Rollback: remove this instrument
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// X-APPEND: Cortiço carioca (bicas, madeira, dinamite, marrões) → porto noturno (bronze e mar)
// Arco: despertar líquido / clímax polirrítmico / epílogo noturno (~42 s)

if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// --- Vozes discretas (SynthDefs com doneAction: 2) ---

SynthDef(\corticoBica, { |out=0, freq=900, amp=0.1, pan=0, atk=0.002, rel=0.3|
	var env, noise, jet, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	noise = BPF.ar(WhiteNoise.ar, freq.clip(200, 5000), 0.12);
	jet = Ringz.ar(noise, freq.clip(200, 4000), 0.08) * 2.5;
	sig = (jet + (SinOsc.ar(freq * 0.5) * 0.05)) * env;
	Out.ar(out, Pan2.ar(sig.tanh * amp, pan));
}).add;

SynthDef(\corticoMadeira, { |out=0, freq=160, amp=0.15, pan=0, atk=0.001, rel=0.15|
	var env, click, body, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
	body = SinOsc.ar(freq.clip(80, 400), 0, 0.5);
	click = BPF.ar(WhiteNoise.ar, 1400, 0.2) * 0.6;
	sig = (body + click) * env;
	Out.ar(out, Pan2.ar(sig * amp, pan));
}).add;

SynthDef(\corticoDinamite, { |out=0, amp=0.25, pan=0, rel=2.2|
	var env, rumble, crack, sig;
	env = EnvGen.ar(Env.perc(0.005, rel, 1, -3), doneAction: 2);
	rumble = LPF.ar(BrownNoise.ar, LFNoise1.kr(3).range(90, 260).clip(40, 18000));
	crack = HPF.ar(WhiteNoise.ar, 2400) * EnvGen.kr(Env.perc(0.001, 0.05));
	sig = (rumble * 0.9 + (crack * 0.4)) * env;
	Out.ar(out, Pan2.ar(sig.tanh * amp, pan));
}).add;

SynthDef(\corticoMarrao, { |out=0, freq=2600, amp=0.12, pan=0, rel=0.35|
	var env, strike, ring, sig;
	env = EnvGen.ar(Env.perc(0.001, rel, 1, -5), doneAction: 2);
	strike = BPF.ar(WhiteNoise.ar, freq.clip(800, 6000), 0.05) * 3;
	ring = SinOsc.ar(freq * 1.52) * 0.25;
	sig = (strike + ring) * env;
	Out.ar(out, Pan2.ar(sig * amp, pan));
}).add;

SynthDef(\corticoBronze, { |out=0, freq=196, amp=0.12, pan=0, rel=6|
	var env, partials, sig;
	env = EnvGen.ar(Env.perc(0.004, rel, 1, -3), doneAction: 2);
	partials = SinOsc.ar(freq * [1, 2.0, 2.76, 5.4, 8.93], 0, [0.5, 0.3, 0.2, 0.12, 0.06]);
	sig = Mix(partials) * env;
	Out.ar(out, Pan2.ar(sig * amp, pan));
}).add;

// --- Sequências (Pbindefs standalone com \instrument) ---

Pbindef(\corticoBicaSeq,
	\instrument, \corticoBica,
	\out, ~synthBus,
	\dur, Pseq([0.5, 0.35, 0.25, 0.5, 0.7], inf),
	\freq, Pwhite(700, 2600, inf),
	\amp, Pexprand(0.05, 0.1, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\rel, Pwhite(0.15, 0.4, inf)
);

Pbindef(\corticoMadeiraSeq,
	\instrument, \corticoMadeira,
	\out, ~synthBus,
	\dur, Pseq([0.5, 0.5, 0.5, 0.75], inf),
	\freq, Pseq([140, 165, 140, 120], inf),
	\amp, 0.12,
	\pan, Pwhite(-0.4, 0.4, inf)
);

// Polirritmo: ciclos de 3, 2.25, 1.5, 0.75 e 1.125 s
Pbindef(\corticoDinaSeq,
	\instrument, \corticoDinamite,
	\out, ~synthBus,
	\dur, Pseq([3.0, 2.25, 1.5, 0.75, 1.125], inf),
	\amp, Pexprand(0.18, 0.3, inf),
	\rel, Pwhite(1.6, 2.8, inf),
	\pan, Pwhite(-0.5, 0.5, inf)
);

Pbindef(\corticoMarraoSeq,
	\instrument, \corticoMarrao,
	\out, ~synthBus,
	\dur, Pseq([0.25, 0.25, 0.375, 0.125, 0.25], inf),
	\freq, Pwhite(1800, 5200, inf),
	\rel, Pwhite(0.2, 0.45, inf),
	\amp, Pexprand(0.07, 0.13, inf),
	\pan, Pwhite(-0.9, 0.9, inf)
);

Pbindef(\corticoBronzeSeq,
	\instrument, \corticoBronze,
	\out, ~synthBus,
	\dur, Pseq([4, 6, 5, 7], inf),
	\freq, Pseq([196, 146.83, 130.81, 164.81], inf),
	\rel, Pwhite(5, 8, inf),
	\amp, 0.11,
	\pan, Pwhite(-0.3, 0.3, inf)
);

// --- Texturas contínuas (played at safe levels) ---

Ndef(\corticoTank, { |amp=0.1, cutoff=900|
	var sway, murmur, l, r;
	sway = SinOsc.kr(0.13).range(0.5, 1.0);
	murmur = LPF.ar(PinkNoise.ar(0.3) + BrownNoise.ar(0.1),
		(cutoff * SinOsc.kr(0.05).range(0.8, 1.2)).clip(40, 18000));
	l = murmur;
	r = DelayC.ar(murmur, 0.05, SinOsc.kr(0.17).range(0.005, 0.03));
	[l, r] * sway * amp;
}).fadeTime_(3).play;

Ndef(\corticoMar, { |amp=0, swell=0.3|
	var wave, sig;
	wave = SinOsc.kr(0.06).range(swell, 1.0);
	sig = LPF.ar(BrownNoise.ar(0.4), LFNoise1.kr(0.2).range(300, 900));
	[sig, DelayC.ar(sig, 0.08, 0.04)] * wave * amp;
}).fadeTime_(4).play;

// --- Timeline mestre ---

Tdef(\masterScore, {
	var secDawn = 14, secClimax = 14, secEpilogue = 12;

	s.sync;

	// Submix mestre com reverb leve e \safetyLimiter (filter slot 10)
	Ndef(\pieceMix_corticoRoom, { var sig; sig = In.ar(~synthBus, 2); FreeVerb2.ar(sig[0], sig[1], 0.22, 0.7, 0.3) }).play;
	Ndef(\pieceMix_corticoRoom)[10] = \filter -> { |in| Limiter.ar(LeakDC.ar(in), 0.85) };

	Ndef(\corticoTank).fadeTime = 3;
	Ndef(\corticoMar).fadeTime = 4;

	// Seção 1: despertar líquido das bicas e madeira batida
	Pbindef(\corticoBicaSeq).play;
	Pbindef(\corticoMadeiraSeq).play;
	secDawn.wait;

	// Seção 2: clímax polirrítmico (dinamite e marrões de aço)
	Pbindef(\corticoMadeiraSeq).stop;
	Pbindef(\corticoDinaSeq).play;
	Pbindef(\corticoMarraoSeq).play;
	Ndef(\corticoTank).xset(\amp, 0.12);
	secClimax.wait;

	// Seção 3: epílogo noturno (sinos de bronze e mar no cais)
	Pbindef(\corticoDinaSeq).stop;
	Pbindef(\corticoMarraoSeq).stop;
	Pbindef(\corticoBicaSeq).stop;
	Pbindef(\corticoBronzeSeq).play;
	Ndef(\corticoTank).xset(\amp, 0.06);
	Ndef(\corticoMar).xset(\amp, 0.09);
	secEpilogue.wait;

	// Encerramento: apenas as peças deste bloco
	Pbindef(\corticoBronzeSeq).stop;
	Ndef(\corticoMar).clear(6);
	Ndef(\corticoTank).clear(5);
	Ndef(\pieceMix_corticoRoom).clear(6);
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
// === Caatinga X-Append: corda ressecada, miragem termica e trovoada seca ===
// Zona 1 (notas 36-59): corda ressecada e estalante sob tensao
// Zona 2 (notas 60+): miragem termica tremula (aftertouch e mod wheel)
// Notas abaixo de 36: trovoada seca explosiva (disparo one-shot)

~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92,
    tension: 76, mirage: 77, thunder: 78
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

// CC number -> parameter key lookup (used by MIDIdef.cc)
~ccMap = Dictionary.new;
~cc.keysValuesDo { |k, v| ~ccMap[v] = k };

s.waitForBoot({
    var ccScale, ccInv;

    // Default parameter values (sound-facing units)
    ~ccVals = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0,
        fxMix: 0.25, fxDecay: 2.5,
        tension: 0.5, mirage: 0.4, thunder: 0.6
    );

    // Raw CC (0..127) -> sound-facing value
    ccScale = { |k, raw|
        var n = (raw / 127.0).clip(0, 1);
        var str = k.asString;
        case
        { str.beginsWith("lpf") } { n.linexp(0, 1, 40, 18000) }
        { str.beginsWith("hpf") } { n.linexp(0, 1, 20, 1200) }
        { str.beginsWith("pan") } { n.linlin(0, 1, -1, 1) }
        { str == "fxDecay" } { n.linexp(0, 1, 0.5, 8) }
        { true } { n };
    };

    // Sound-facing value -> slider position (0..1)
    ccInv = { |k, val|
        var str = k.asString;
        case
        { str.beginsWith("lpf") } { val.explin(40, 18000, 0, 1) }
        { str.beginsWith("hpf") } { val.explin(20, 1200, 0, 1) }
        { str.beginsWith("pan") } { val.linlin(-1, 1, 0, 1) }
        { str == "fxDecay" } { val.explin(0.5, 8, 0, 1) }
        { true } { val.clip(0, 1) };
    };

    // Control buses (all parameters are mapped live into Synths)
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v|
        ~buses[k] = Bus.control(s, 1);
        ~buses[k].set(v);
    };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: dry tensioned string with brittle crack
    SynthDef(\zone1Voice, { |out=0, freq=110, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0, tension=0.5|
        var env, tens, exc, string, crack, sig;
        tens = tension.clip(0, 1);
        env = EnvGen.kr(Env.adsr(0.002, 0.3, 0.75, 1.4), gate, doneAction: 2);
        exc = PinkNoise.ar(0.6) * Decay.ar(Impulse.ar(0), 0.004 + (tens * 0.01));
        string = Pluck.ar(exc, Impulse.ar(0), 0.1, freq.reciprocal, 2.2 + (tens * 1.5), 0.25);
        crack = HPF.ar(Dust.ar(2 + (tens * 18)), 1400) * (0.25 + tens) * 0.9;
        sig = (string * (1 - (tens * 0.35)) + crack) * env * vel.clip(0, 1) * vol * 1.5;
        sig = HPF.ar(LPF.ar(sig, lpf.clip(40, 18000)), hpf.clip(20, 2000));
        Out.ar(out, Pan2.ar(sig.tanh, pan));
    }).add;

    // Zone 2: shimmering thermal mirage (depth driven by aftertouch / mod wheel)
    SynthDef(\zone2Voice, { |out=0, freq=440, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0, mirage=0.4|
        var env, depth, trem, heat, shimmer, body, sig;
        depth = mirage.clip(0, 1);
        env = EnvGen.kr(Env.adsr(0.35, 0.25, 0.85, 2.5), gate, doneAction: 2);
        trem = SinOsc.kr(0.5 + (depth * 6)).range(1 - (depth * 0.55), 1);
        shimmer = SinOsc.ar(freq + (SinOsc.ar(freq * 0.5) * freq * depth * 0.12));
        body = SinOsc.ar(freq * [1, 1.006, 0.994], 0, [0.4, 0.3, 0.3]).sum;
        heat = BPF.ar(PinkNoise.ar(0.2), freq * 3, 0.08) * (0.3 + depth);
        sig = ((shimmer * 0.5) + body + heat) * trem * env * vel.clip(0, 1) * vol * 1.6;
        sig = LPF.ar(sig, (lpf * (1 - (depth * 0.4))).clip(40, 18000));
        sig = HPF.ar(sig, hpf.clip(20, 2000));
        Out.ar(out, Pan2.ar(sig.tanh, pan));
    }).add;

    // Dry explosive thunder (sharp crack plus short rolling rumble)
    SynthDef(\sertaoTrovao, { |out=0, amp=0.5, pan=0, rel=2.2, thunder=0.6|
        var env, crack, roll, rumble, lvl, sig;
        env = EnvGen.kr(Env.perc(0.003, rel), doneAction: 2);
        crack = HPF.ar(WhiteNoise.ar, 1100) * Decay.ar(Impulse.ar(0), 0.012) * 2.2;
        roll = LPF.ar(BrownNoise.ar, (210 + LFNoise1.kr(7).range(0, 90)).clip(40, 18000)) * env * 1.4;
        rumble = LPF.ar(BrownNoise.ar, 60) * env * 1.6;
        lvl = amp * thunder.clip(0, 1);
        sig = ((crack + roll + rumble) * lvl).tanh;
        Out.ar(out, Pan2.ar(sig, pan));
    }).add;

    // Master FX: room reverb with dry/wet crossfade and safety limiter
    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, wet;
        sig = In.ar(inBus, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1.0, (fxDecay / 8).clip(0.1, 0.95), 0.35);
        sig = XFade2.ar(sig, wet, fxMix.clip(0, 1) * 2 - 1);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index,
        \out, 0,
        \fxMix, ~buses[\fxMix].asMap,
        \fxDecay, ~buses[\fxDecay].asMap
    ]);

    // Polyphonic note state: zone 0 = corda, zone 1 = miragem
    ~notes = Array.fill(2, { Array.newClear(128) });
    ~sliders = IdentityDictionary.new;

    // Thunder trigger (shared by MIDI and GUI)
    ~fireThunder = { |amp|
        Synth(\sertaoTrovao, [
            \out, ~masterBus.index,
            \amp, amp,
            \pan, 0,
            \rel, 2.2,
            \thunder, ~buses[\thunder].asMap
        ], ~synthGroup);
    };

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var zone, freq, amp, syn;
        amp = vel / 127.0;
        if(num < 36) {
            ~fireThunder.value(amp);
        } {
            zone = if(num < 60, 0, 1);
            freq = num.midicps;
            if(~notes[zone][num].notNil) { ~notes[zone][num].set(\gate, 0) };
            if(zone == 0) {
                syn = Synth(\zone1Voice, [
                    \out, ~masterBus.index,
                    \freq, freq,
                    \vel, amp,
                    \vol, ~buses[\vol1].asMap,
                    \lpf, ~buses[\lpf1].asMap,
                    \hpf, ~buses[\hpf1].asMap,
                    \pan, ~buses[\pan1].asMap,
                    \tension, ~buses[\tension].asMap
                ], ~synthGroup);
            } {
                syn = Synth(\zone2Voice, [
                    \out, ~masterBus.index,
                    \freq, freq,
                    \vel, amp,
                    \vol, ~buses[\vol2].asMap,
                    \lpf, ~buses[\lpf2].asMap,
                    \hpf, ~buses[\hpf2].asMap,
                    \pan, ~buses[\pan2].asMap,
                    \mirage, ~buses[\mirage].asMap
                ], ~synthGroup);
            };
            ~notes[zone][num] = syn;
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        var zone;
        if(num >= 36) {
            zone = if(num < 60, 0, 1);
            if(~notes[zone][num].notNil) { ~notes[zone][num].set(\gate, 0) };
            ~notes[zone][num] = nil;
        };
    }, srcID: ~myUid);

    // Channel aftertouch drives the mirage depth
    MIDIdef.touch(\designTouch, { |val, chan, src|
        var v = val / 127.0;
        ~buses[\mirage].set(v);
        ~ccVals[\mirage] = v;
        defer {
            if(~sliders[\mirage].notNil) { ~sliders[\mirage].value_(v) };
        };
    }, srcID: ~myUid);

    // CC handler: mapped parameters, mod wheel (CC1) drives string tension
    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        var key, scaled;
        key = if(ccNum == 1, { \tension }, { ~ccMap[ccNum] });
        if(key.notNil) {
            scaled = ccScale.(key, val);
            ~ccVals[key] = scaled;
            ~buses[key].set(scaled);
            defer {
                if(~sliders[key].notNil) { ~sliders[key].value_(ccInv.(key, scaled)) };
            };
        };
    }, srcID: ~myUid);

    // Paginated Qt GUI (all widget work on the defer thread)
    defer {
        var win, pages, pageNames, mkSlider, navBtn, thunderBtn;

        pageNames = ["CORDA", "MIRAGEM", "TROVAO / FX"];

        win = Window("Caatinga - Corda, Miragem e Trovao", Rect(100, 100, 640, 380)).front;
        win.background = Color.fromHexString("#1A1A24");

        pages = Array.fill(3, { CompositeView(win, Rect(10, 56, 620, 310)) });
        pages.do { |p| p.background = Color.fromHexString("#22222E") };

        // Slider row helper (label + slider wired to bus and ~ccVals)
        mkSlider = { |parent, key, lbl, x, y|
            var st, sl;
            st = StaticText(parent, Rect(x, y, 260, 20)).string_(lbl).stringColor_(Color.white);
            sl = Slider(parent, Rect(x, y + 22, 300, 24));
            sl.background_(Color.gray(0.3));
            sl.value_(ccInv.(key, ~ccVals[key]));
            sl.action_({ |v|
                var raw, sc;
                raw = v.value * 127;
                sc = ccScale.(key, raw);
                ~ccVals[key] = sc;
                ~buses[key].set(sc);
            });
            ~sliders[key] = sl;
            sl;
        };

        // Page 1: corda
        mkSlider.(pages[0], \vol1, "Corda: volume", 20, 8);
        mkSlider.(pages[0], \lpf1, "Corda: brilho (LPF)", 20, 66);
        mkSlider.(pages[0], \hpf1, "Corda: corte grave (HPF)", 20, 124);
        mkSlider.(pages[0], \pan1, "Corda: pan", 20, 182);
        mkSlider.(pages[0], \tension, "Tensao (ressecamento e estalo)", 20, 240);

        // Page 2: miragem
        mkSlider.(pages[1], \vol2, "Miragem: volume", 20, 8);
        mkSlider.(pages[1], \lpf2, "Miragem: brilho (LPF)", 20, 66);
        mkSlider.(pages[1], \hpf2, "Miragem: corte grave (HPF)", 20, 124);
        mkSlider.(pages[1], \pan2, "Miragem: pan", 20, 182);
        mkSlider.(pages[1], \mirage, "Miragem: tremulacao (aftertouch)", 20, 240);

        // Page 3: trovao e FX
        mkSlider.(pages[2], \thunder, "Trovao: intensidade", 20, 8);
        mkSlider.(pages[2], \fxMix, "FX: mistura (wet)", 20, 66);
        mkSlider.(pages[2], \fxDecay, "FX: decaimento da sala", 20, 124);

        thunderBtn = Button(pages[2], Rect(20, 200, 300, 60));
        thunderBtn.states_([["TROVAO SECO - DISPARAR", Color.white, Color.fromHexString("#8B4513")]]);
        thunderBtn.action_({ ~fireThunder.value(0.9) });

        // Page navigation
        3.do { |i|
            navBtn = Button(win, Rect(10 + (i * 210), 10, 200, 36));
            navBtn.states_([[pageNames[i], Color.white, Color.fromHexString("#3A3A4C")]]);
            navBtn.action_({
                pages.do { |p, j| p.visible_(j == i) };
            });
        };

        pages.do { |p, j| p.visible_(j == 0) };
    };
});
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Layer 1: \nevoaAlva — white mist drones floating over subterranean low resonances
Ndef(\nevoaAlva).fadeTime = 6;
Ndef(\nevoaAlva, { |freq=196, amp=0.09, pan=0, cutoff=3200, drift=0.12, breath=0.25|
	var lfo, air, mist, sub, sig;
	lfo = SinOsc.kr([drift, drift * 1.013]).range(0.94, 1.06);
	air = BPF.ar(PinkNoise.ar(breath), (cutoff * SinOsc.kr(0.05).range(0.7, 1.2)).clip(400, 9000), 0.5) * 2.2;
	mist = Saw.ar([freq, freq * 1.004] * lfo, 0.04).sum * 0.12;
	mist = LPF.ar(mist, cutoff * 0.6);
	sub = SinOsc.ar(freq * 0.5, 0, 0.22) + SinOsc.ar(freq * 0.25, 0, 0.12);
	sig = LeakDC.ar(air + mist + sub).tanh;
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp) } { Pan2.ar(sig, pan, amp) };
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.3);
};
Ndef(\nevoaAlva).set(\wet10, 0.4);

Pbindef(\nevoaAlvaSeq,
	\dur, Pseq([3.0, 2.0, 4.0, 2.5], inf),
	\freq, Pseq([196, 220, 174.61, 207.65], inf),
	\cutoff, Pwhite(2400, 5200, inf),
	\drift, Pwhite(0.05, 0.2, inf),
	\breath, Pwhite(0.18, 0.32, inf),
	\amp, Pwhite(0.07, 0.1, inf),
	\pan, Pwhite(-0.5, 0.5, inf)
);
Ndef(\nevoaAlva)[1] = \set -> Pbindef(\nevoaAlvaSeq);

// Layer 2: \carrilhaoTranslucido — translucent chime bells drifting in fluid, unresolved tones
Ndef(\carrilhaoTranslucido).fadeTime = 5;
Ndef(\carrilhaoTranslucido, { |freq=587.33, amp=0.06, pan=0, t_trig=1, decay=3.2, shimmer=0.3|
	var env, exc, modes, glass, sig;
	env = EnvGen.kr(Env.perc(0.005, decay.clip(0.5, 6.0), 1, -4), t_trig);
	exc = Decay2.ar(Impulse.ar(0), 0.001, 0.02) * PinkNoise.ar(0.5);
	modes = DynKlank.ar(
		Ref([[1, 2.32, 4.25, 6.63], [1, 0.6, 0.3, 0.12], [decay, decay * 0.8, decay * 0.55, decay * 0.3]]),
		exc,
		freq * SinOsc.kr(0.11).range(0.997, 1.003)
	);
	glass = SinOsc.ar(freq * 2.003, 0, shimmer * 0.2 * env);
	sig = LeakDC.ar((modes * 0.6) + glass).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;

Ndef(\carrilhaoTranslucido)[10] = \filter -> { |in|
	CombC.ar(in, 0.5, [0.31, 0.43], 3.5);
};
Ndef(\carrilhaoTranslucido).set(\wet10, 0.3);

Pbindef(\carrilhaoSeq,
	\dur, Pseq([1.5, 2.5, 1.0, 3.5, 2.0], inf),
	\freq, Pseq([587.33, 659.25, 783.99, 698.46, 523.25], inf),
	\decay, Pwhite(2.2, 4.5, inf),
	\shimmer, Pwhite(0.15, 0.5, inf),
	\amp, Pexprand(0.035, 0.07, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\carrilhaoTranslucido)[1] = \set -> Pbindef(\carrilhaoSeq);

// Layer 3: \ressonanciaSubterranea — deep underground resonance that breathes and slowly mutates
Ndef(\ressonanciaSubterranea).fadeTime = 8;
Ndef(\ressonanciaSubterranea, { |freq=55, amp=0.12, pan=0, cutoff=420, swell=0.04|
	var breathe, root, body, sig;
	breathe = SinOsc.kr(swell).range(0.6, 1.0);
	root = SinOsc.ar([freq, freq * 1.5, freq * 2.01], 0, [0.5, 0.2, 0.1]).sum;
	body = RLPF.ar(Saw.ar(freq * [1, 1.002]) * 0.08, cutoff * breathe, 0.3);
	sig = LeakDC.ar((root * breathe) + body).tanh;
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp) } { Pan2.ar(sig, pan, amp) };
}).play;

Ndef(\ressonanciaSubterranea)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.85, 0.25);
};
Ndef(\ressonanciaSubterranea).set(\wet10, 0.25);

Pbindef(\ressonanciaSeq,
	\dur, Pseq([4.0, 3.0, 5.0, 4.0], inf),
	\freq, Pseq([55, 61.74, 49, 58.27], inf),
	\cutoff, Pwhite(300, 650, inf),
	\swell, Pwhite(0.02, 0.06, inf),
	\amp, Pwhite(0.1, 0.14, inf),
	\pan, Pwhite(-0.3, 0.3, inf)
);
Ndef(\ressonanciaSubterranea)[1] = \set -> Pbindef(\ressonanciaSeq);
)

