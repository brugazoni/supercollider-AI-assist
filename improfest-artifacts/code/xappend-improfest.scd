History.clear.start;



/// APPEND 1 [openrouter:openai/gpt-6.1-sol] Os relógios epigenéticos funcionam analisando (...)
(
Ndef(\relogioEpigenetico).fadeTime = 3;
Ndef(\relogioEpigenetico, { |freq=587.33, cutoff=4200, amp=0.19, pan=0, rq=0.25, atk=0.003, rel=0.3, t_trig=1, marking=0.4|
	var env, modulation, tone, trace, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	modulation = SinOsc.ar(freq * 2.01) * freq * marking * env;
	tone = (
		SinOsc.ar(freq + modulation)
		+ (SinOsc.ar(freq * 3.005) * 0.45)
	) / 2.sqrt;
	trace = BPF.ar(
		WhiteNoise.ar,
		cutoff.clip(20, 18000),
		rq.clip(0.05, 1)
	) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
	sig = LPF.ar(tone + (trace * 0.3), cutoff.clip(20, 18000));
	sig = Pan2.ar(sig * env * amp, pan);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\relogioEpigeneticoSeq,
	\dur, Pseq([0.25, 0.25, 0.5, 0.25, 0.75, 0.25, 0.25, 1.5], inf),
	\freq, Pseq([587.33, 587.33, 880, 587.33, 698.46, 880, 1174.66, 698.46], inf),
	\marking, Pseq([0.12, 0.18, 0.25, 0.32, 0.45, 0.6, 0.75, 0.9], inf),
	\cutoff, Pseq([2600, 3000, 3400, 3800, 4200, 4600, 5000, 3600], inf),
	\rq, 0.25,
	\atk, 0.003,
	\rel, Pseq([0.12, 0.16, 0.22, 0.12, 0.35, 0.18, 0.28, 0.65], inf),
	\amp, Pwhite(0.17, 0.22, inf),
	\pan, Pseq([-0.55, -0.3, 0.15, -0.55, 0.4, 0.15, 0.6, 0], inf),
	\t_trig, 1
);
Ndef(\relogioEpigenetico)[1] = \set -> Pbindef(\relogioEpigeneticoSeq);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\relogioEpigenetico).set(\amp, 0.03);

/// APPEND 2 [openrouter:openai/gpt-6.1-sol] Manhã de quarta-feira, o Acha (...)
(
Ndef(\manhaAcrilica).fadeTime = 5;
Ndef(\manhaAcrilica, { |freq=293.66, cutoff=2800, amp=0.19, pan=0, rq=0.45, atk=0.4, rel=4.5, t_trig=1|
    var env, pigmento, pincel, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);

    // Luz da manha em camadas de tinta e marcas de pincel.
    pigmento = Mix([
        SinOsc.ar(freq),
        VarSaw.ar(freq * 1.003, 0, 0.65) * 0.6,
        SinOsc.ar(freq * 2.002) * 0.35
    ]) / 3.sqrt;

    pincel = BPF.ar(
        PinkNoise.ar,
        (cutoff * LFNoise1.kr(0.23).range(0.7, 1.2)).clip(20, 18000),
        rq.clip(0.05, 1)
    ) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
    pincel = pincel * 0.3 * LFNoise1.kr(2.5).range(0.35, 1);

    sig = LPF.ar(pigmento + pincel, cutoff.clip(20, 18000));
    sig = Pan2.ar(sig * env * amp, pan);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\manhaAcrilicaSeq,
    \dur, Pseq([3, 2, 4, 3, 5, 3], inf),
    \freq, Pseq([293.66, 369.99, 440, 329.63, 246.94, 369.99], inf),
    \cutoff, Pseq([2400, 3400, 2900, 1900, 2600, 3800], inf),
    \rq, Pwhite(0.35, 0.65, inf),
    \atk, Pseq([0.4, 0.7, 0.25, 0.9], inf),
    \rel, Pseq([4.5, 3.8, 5.5, 4.8], inf),
    \amp, Pwhite(0.18, 0.22, inf),
    \pan, Pseq([-0.45, 0.2, 0.5, -0.15, -0.35, 0.35], inf),
    \t_trig, 1
);
Ndef(\manhaAcrilica)[1] = \set -> Pbindef(\manhaAcrilicaSeq);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\manhaAcrilica).set(\amp, 0.03);

/// APPEND 3 [openrouter:openai/gpt-6.1-sol] Pasta de castanha de caju (...)
(
Ndef(\castanhaFermentada).fadeTime = 4;
Ndef(\castanhaFermentada, {
    |freq=146.83, cutoff=1800, amp=0.2, pan=0, rq=0.35, atk=0.3, rel=3.8, t_trig=1|
    var env, cream, ferment, citrus, bubbles, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);

    // Creamy body, with a gently unstable fermentation.
    ferment = SinOsc.kr(0.17).range(0.995, 1.005);
    cream = Mix([
        SinOsc.ar(freq * ferment, SinOsc.ar(freq * 2.01) * 0.55),
        LFTri.ar(freq * 1.003),
        SinOsc.ar(freq * 0.5) * 0.6
    ]) / 3.sqrt;
    cream = RLPF.ar(cream, cutoff.clip(20, 18000), rq.clip(0.05, 1));

    // Lemon brightness and tiny salt-grain bubbles.
    bubbles = EnvGen.kr(Env.perc(0.002, 0.07), Dust.kr(5), doneAction: 0);
    citrus = BPF.ar(
        WhiteNoise.ar,
        (cutoff * LFNoise1.kr(0.7).range(1.3, 2.4)).clip(20, 18000),
        rq.clip(0.05, 1)
    ) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
    sig = (cream + (citrus * bubbles * 0.45)) / 1.1;
    sig = Pan2.ar(sig * env * amp, (pan + SinOsc.kr(0.09, 0, 0.15)).clip(-1, 1));
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\castanhaFermentadaSeq,
    \dur, Pseq([4, 3, 5, 4], inf),
    \freq, Pseq([146.83, 183.50, 220, 164.81], inf),
    \cutoff, Pwhite(1100, 2400, inf),
    \rq, 0.35,
    \atk, Pwhite(0.25, 0.65, inf),
    \rel, Pwhite(3.2, 4.8, inf),
    \amp, Pwhite(0.18, 0.22, inf),
    \pan, Pwhite(-0.35, 0.35, inf),
    \t_trig, 1
);
Ndef(\castanhaFermentada)[1] = \set -> Pbindef(\castanhaFermentadaSeq);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\castanhaFermentada).set(\amp, 0.03);

/// DESIGN 4 [openrouter:moonshotai/kimi-k3.1-pro] Qual era o assunto da (...)
(
// An opera that remained a beautiful subject: tidal chorus and glass bell.
~operaDylan = Event.new;
~operaDylan[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~operaInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~operaUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~operaInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~operaInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~operaInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~operaInDevice.isNil) {
        ~operaInDevice = MIDIClient.sources.detect { |src|
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~operaInDevice.isNil) {
        ~operaInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~operaInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~operaInDevice = MIDIClient.sources.first;
    };
    if(~operaInDevice.notNil) {
        try { MIDIIn.connect(0, ~operaInDevice); } { MIDIIn.connectAll; };
        ~operaUid = ~operaInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~operaUid = nil;
    };
};
s.waitForBoot({
    ~operaDylan[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~operaDylan[\buses] = IdentityDictionary.new;
    ~operaDylan[\ccVals].keysValuesDo { |k, v| ~operaDylan[\buses][k] = Bus.control(s, 1).set(v); };
    ~operaDylan[\masterBus] = Bus.audio(s, 2);
    ~operaDylan[\synthGroup] = Group.new(s);
    ~operaDylan[\fxGroup] = Group.after(~operaDylan[\synthGroup]);

    SynthDef(\operaDylanVoice1, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, vibrato, reed, breath, sig;
        env = EnvGen.kr(Env.adsr(0.035, 0.22, 0.72, 0.7), gate, doneAction: 2);
        vibrato = SinOsc.kr(LFNoise1.kr(0.25).range(4.4, 6.1)).range(0.996, 1.004);
        reed = (Saw.ar(freq * vibrato * [0.997, 1.003]) + Pulse.ar(freq * vibrato * 0.5, 0.42)).sum / 3.sqrt;
        breath = BPF.ar(PinkNoise.ar, (freq * 3).clip(100, 7000), 0.45) * 0.22;
        sig = RLPF.ar(reed + breath, lpf.clip(40, 18000), 0.38.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = Pan2.ar((sig * 1.2).tanh * 0.5, pan.clip(-1.0, 1.0));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\operaDylanVoice2, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, indexEnv, mod, bell, halo, sig;
        env = EnvGen.kr(Env.adsr(0.008, 0.45, 0.48, 1.4), gate, doneAction: 2);
        indexEnv = EnvGen.kr(Env([1.0, 0.32, 0.12], [0.35, 2.4]), gate);
        mod = SinOsc.ar(freq * 2.01) * (freq * 1.8 * indexEnv);
        bell = SinOsc.ar(freq + mod) + (SinOsc.ar(freq * 1.005 + (mod * 0.35)) * 0.65);
        halo = Resonz.ar(WhiteNoise.ar(0.08), freq * 3.98, 0.18) * indexEnv * 0.7;
        sig = RLPF.ar((bell / 1.65.sqrt) + halo, lpf.clip(40, 18000), 0.3.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = Pan2.ar((sig * 1.4).tanh * 0.5, pan.clip(-1.0, 1.0));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\operaDylanMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, early, wet, sig;
        dry = In.ar(inBus, 2);
        early = CombC.ar(dry, 0.12, [0.037, 0.043], fxDecay.clip(0.2, 8.0) * 0.28) * 0.32;
        wet = FreeVerb2.ar(dry[0] + early[0], dry[1] + early[1], 1.0, fxDecay.linlin(0.2, 8.0, 0.45, 0.96), 0.28);
        sig = (dry * (1.0 - fxMix.clip(0.0, 1.0))) + (wet * fxMix.clip(0.0, 1.0));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~operaDylan[\masterFx] = Synth.tail(~operaDylan[\fxGroup], \operaDylanMasterFx, [
        \inBus, ~operaDylan[\masterBus].index, \out, 0,
        \fxMix, ~operaDylan[\buses][\fxMix].asMap,
        \fxDecay, ~operaDylan[\buses][\fxDecay].asMap
    ]);
    ~operaDylan[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\operaDylanNoteOn, { |vel, num, chan, src|
        var f, v, defs, ranges;
        f = num.midicps;
        v = (vel / 127).max(0.01);
        defs = [\operaDylanVoice1, \operaDylanVoice2];
        ranges = [[\min1, \max1, 1], [\min2, \max2, 2]];
        ranges.do { |r, z|
            if(num >= ~operaDylan[\ccVals][r[0]] and: { num <= ~operaDylan[\ccVals][r[1]] }) {
                if(~operaDylan[\notes][z][num].notNil) { ~operaDylan[\notes][z][num].set(\gate, 0); };
                ~operaDylan[\notes][z][num] = Synth(defs[z], [
                    \out, ~operaDylan[\masterBus], \freq, f, \vel, v,
                    \vol, ~operaDylan[\buses][("vol" ++ r[2]).asSymbol].asMap,
                    \lpf, ~operaDylan[\buses][("lpf" ++ r[2]).asSymbol].asMap,
                    \hpf, ~operaDylan[\buses][("hpf" ++ r[2]).asSymbol].asMap,
                    \pan, ~operaDylan[\buses][("pan" ++ r[2]).asSymbol].asMap
                ], ~operaDylan[\synthGroup]);
            };
        };
    }, srcID: ~operaUid);

    MIDIdef.noteOff(\operaDylanNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~operaDylan[\notes][z][num].notNil) {
                ~operaDylan[\notes][z][num].set(\gate, 0);
                ~operaDylan[\notes][z][num] = nil;
            };
        };
    }, srcID: ~operaUid);

    MIDIdef.cc(\operaDylanCC, { |val, ccNum|
        var key, newVal;
        key = ~operaDylan[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            newVal = switch(key,
                \vol1, { val / 127 * 0.8 }, \vol2, { val / 127 * 0.8 },
                \lpf1, { val.linexp(0, 127, 100, 12000) }, \lpf2, { val.linexp(0, 127, 100, 14000) },
                \hpf1, { val.linexp(0, 127, 30, 1800) }, \hpf2, { val.linexp(0, 127, 40, 2400) },
                \pan1, { val.linlin(0, 127, -1.0, 1.0) }, \pan2, { val.linlin(0, 127, -1.0, 1.0) },
                \fxMix, { val / 127 }, \fxDecay, { val.linlin(0, 127, 0.2, 8.0) }, { val / 127 }
            );
            ~operaDylan[\ccVals][key] = newVal;
            ~operaDylan[\buses][key].set(newVal);
        };
    }, srcID: ~operaUid);

    ~operaDylan[\openGui] = {
        defer {
            var win, pages, specs, sliders, valueLabels;
            sliders = IdentityDictionary.new;
            valueLabels = IdentityDictionary.new;
            ~operaDylan[\sliders] = sliders;
            win = Window("The Unwritten Opera - Dylan Thomas", Rect(100, 100, 650, 370)).front;
            ~operaDylan[\mainWin] = win;
            win.background_(Color.fromHexString("#1A1A24"));
            pages = Array.fill(3, { View().background_(Color.fromHexString("#1A1A24")).layout_(VLayout()) });
            specs = [
                [\vol1, "I. Tidal Chorus - Volume (CC 7)", 0.0, 0.8, 0],
                [\lpf1, "Chorus - Lowpass (CC 74)", 100, 12000, 0],
                [\hpf1, "Chorus - Highpass (CC 75)", 30, 1800, 0],
                [\pan1, "Chorus - Pan (CC 10)", -1.0, 1.0, 0],
                [\vol2, "II. Glass Bell - Volume (CC 20)", 0.0, 0.8, 1],
                [\lpf2, "Bell - Lowpass (CC 21)", 100, 14000, 1],
                [\hpf2, "Bell - Highpass (CC 22)", 40, 2400, 1],
                [\pan2, "Bell - Pan (CC 23)", -1.0, 1.0, 1],
                [\fxMix, "III. Maritime Reverie - Mix (CC 91)", 0.0, 1.0, 2],
                [\fxDecay, "Reverie - Decay (CC 92)", 0.2, 8.0, 2]
            ];
            specs.do { |sp|
                var k, title, lo, hi, p, lab, readout, sl;
                k = sp[0]; title = sp[1]; lo = sp[2]; hi = sp[3]; p = sp[4];
                lab = StaticText().string_(title).stringColor_(Color.fromHexString("#DDD6C8"));
                readout = StaticText().string_(~operaDylan[\ccVals][k].asFloat.round(0.01).asString).stringColor_(Color.fromHexString("#8FCACA"));
                sl = Slider().orientation_(\horizontal).value_((~operaDylan[\ccVals][k] - lo) / (hi - lo));
                sl.action_({ |view|
                    var v;
                    v = view.value.linlin(0, 1, lo, hi);
                    ~operaDylan[\ccVals][k] = v;
                    ~operaDylan[\buses][k].set(v);
                    readout.string_(v.round(0.01).asString);
                });
                sliders[k] = sl; valueLabels[k] = readout;
                pages[p].layout.add(lab); pages[p].layout.add(sl); pages[p].layout.add(readout);
            };
            win.layout_(VLayout(
                HLayout(
                    ["I  CHORUS", "II  BELLS", "III  REVERIE"].collect { |name, i|
                        Button().states_([[name, Color.white, Color.fromHexString("#344454")]]).action_({
                            pages.do { |pg, j| pg.visible_(i == j); };
                        });
                    }
                ),
                StaticText().string_("A libretto heard only at the edge of the sea").align_(\center).stringColor_(Color.fromHexString("#C5B896")),
                pages[0], pages[1], pages[2]
            ));
            pages.do { |pg, i| pg.visible_(i == 0); };
        };
    };
    ~operaDylan[\openGui].value;
});
)

/// DESIGN 5 [openrouter:moonshotai/kimi-k3.1-pro] A boa fortuna e o (...)
(
~movimentoSorte = Event.new;
~movimentoSorte[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~movimentoSorteInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~movimentoSorteUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~movimentoSorteInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~movimentoSorteInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~movimentoSorteInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~movimentoSorteInDevice.isNil) {
        ~movimentoSorteInDevice = MIDIClient.sources.detect { |src|
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~movimentoSorteInDevice.isNil) {
        ~movimentoSorteInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~movimentoSorteInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~movimentoSorteInDevice = MIDIClient.sources.first;
    };
    if(~movimentoSorteInDevice.notNil) {
        try { MIDIIn.connect(0, ~movimentoSorteInDevice); } { MIDIIn.connectAll; };
        ~movimentoSorteUid = ~movimentoSorteInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~movimentoSorteUid = nil;
    };
};

s.waitForBoot({
    ~movimentoSorte[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~movimentoSorte[\buses] = IdentityDictionary.new;
    ~movimentoSorte[\ccVals].keysValuesDo { |k, v|
        ~movimentoSorte[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~movimentoSorte[\masterBus] = Bus.audio(s, 2);
    ~movimentoSorte[\synthGroup] = Group.new(s);
    ~movimentoSorte[\fxGroup] = Group.after(~movimentoSorte[\synthGroup]);

    SynthDef(\movimentoSorteVoice1, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, motion, drift, oscA, oscB, sig, cutoff;
        env = EnvGen.kr(Env.adsr(0.035, 0.24, 0.68, 1.4), gate, doneAction: 2);
        motion = SinOsc.kr(0.19).range(0.72, 1.28);
        drift = SinOsc.kr(5.1, 0, freq * 0.0025);
        oscA = Pulse.ar(freq + drift, SinOsc.kr(0.31).range(0.22, 0.78));
        oscB = LFTri.ar((freq * 1.006) - drift);
        sig = (oscA + oscB + (SinOsc.ar(freq * 0.5) * 0.65)) / 2.65.sqrt;
        cutoff = (lpf * motion * env.range(0.55, 1.35)).clip(40, 18000);
        sig = RLPF.ar(sig, cutoff, 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7);
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\movimentoSorteVoice2, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, strike, motion, plucked, metal, sig, cutoff;
        env = EnvGen.kr(Env.adsr(0.006, 0.45, 0.32, 1.8), gate, doneAction: 2);
        strike = EnvGen.kr(Env.perc(0.001, 0.16), gate);
        motion = SinOsc.kr(0.27).range(0.8, 1.2);
        plucked = Pluck.ar(
            PinkNoise.ar(0.8), Impulse.kr(0), 0.08,
            freq.reciprocal.clip(0.0001, 0.05), 3.8, 0.62
        );
        metal = SinOsc.ar(freq * 2.01, SinOsc.ar(freq * 0.51) * strike * 1.8);
        sig = ((plucked * 0.95) + (metal * 0.3)) / 1.25.sqrt;
        cutoff = (lpf * motion * (0.6 + (strike * 0.8))).clip(40, 18000);
        sig = RLPF.ar(sig, cutoff, 0.24.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65);
        sig = sig.tanh * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\movimentoSorteMasterFx, {
        |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echo, verb, sig;
        dry = In.ar(inBus, 2);
        echo = CombC.ar(dry, 0.8, [0.293, 0.397], fxDecay.clip(0.2, 8.0), 0.34);
        verb = FreeVerb2.ar(
            echo[0] + dry[0], echo[1] + dry[1],
            1.0, 0.82, 0.38
        );
        sig = XFade2.ar(dry, verb, (fxMix.clip(0, 1) * 2) - 1);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~movimentoSorte[\masterFx] = Synth.tail(~movimentoSorte[\fxGroup], \movimentoSorteMasterFx, [
        \inBus, ~movimentoSorte[\masterBus].index, \out, 0,
        \fxMix, ~movimentoSorte[\buses][\fxMix].asMap,
        \fxDecay, ~movimentoSorte[\buses][\fxDecay].asMap
    ]);
    ~movimentoSorte[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\movimentoSorteNoteOn, { |vel, num, chan, src|
        var defs, mins, maxs, amp;
        defs = [\movimentoSorteVoice1, \movimentoSorteVoice2];
        mins = [\min1, \min2];
        maxs = [\max1, \max2];
        amp = vel.max(1) / 127;
        2.do { |z|
            var n, old;
            n = z + 1;
            if((num >= ~movimentoSorte[\ccVals][mins[z]]) and: {
                num <= ~movimentoSorte[\ccVals][maxs[z]]
            }) {
                old = ~movimentoSorte[\notes][z][num];
                if(old.notNil) { old.set(\gate, 0); };
                ~movimentoSorte[\notes][z][num] = Synth(defs[z], [
                    \out, ~movimentoSorte[\masterBus].index,
                    \freq, num.midicps, \gate, 1, \vel, amp,
                    \vol, ~movimentoSorte[\buses][("vol" ++ n).asSymbol].asMap,
                    \lpf, ~movimentoSorte[\buses][("lpf" ++ n).asSymbol].asMap,
                    \hpf, ~movimentoSorte[\buses][("hpf" ++ n).asSymbol].asMap,
                    \pan, ~movimentoSorte[\buses][("pan" ++ n).asSymbol].asMap
                ], ~movimentoSorte[\synthGroup]);
            };
        };
    }, srcID: ~movimentoSorteUid);

    MIDIdef.noteOff(\movimentoSorteNoteOff, { |vel, num, chan, src|
        2.do { |z|
            var old;
            old = ~movimentoSorte[\notes][z][num];
            if(old.notNil) {
                old.set(\gate, 0);
                ~movimentoSorte[\notes][z][num] = nil;
            };
        };
    }, srcID: ~movimentoSorteUid);

    MIDIdef.cc(\movimentoSorteCC, { |val, ccNum, chan, src|
        ~movimentoSorte[\cc].keysValuesDo { |key, number|
            var v;
            if(ccNum == number) {
                v = val / 127;
                if(key.asString.beginsWith("vol")) { v = v * 0.8; };
                if(key.asString.beginsWith("lpf")) { v = v.linexp(0, 1, 40, 18000); };
                if(key.asString.beginsWith("hpf")) { v = v.linexp(0, 1, 20, 5000); };
                if(key.asString.beginsWith("pan")) { v = v.linlin(0, 1, -1, 1); };
                if(key == \fxDecay) { v = v.linlin(0, 1, 0.2, 8.0); };
                ~movimentoSorte[\ccVals][key] = v;
                ~movimentoSorte[\buses][key].set(v);
            };
        };
    }, srcID: ~movimentoSorteUid);

    ~movimentoSorte[\openGui] = {
        defer {
            var w, pages, pageViews, specs;
            if(~movimentoSorte[\mainWin].notNil) {
                ~movimentoSorte[\mainWin].front;
            } {
                specs = [
                    [
                        [\vol1, "Fortuna / Volume (CC 7)", 0.0, 0.8],
                        [\lpf1, "Abertura do ceu (CC 74)", 40, 18000],
                        [\hpf1, "Peso da terra (CC 75)", 20, 5000],
                        [\pan1, "Oscilacao (CC 10)", -1.0, 1.0],
                        [\min1, "Nota minima", 0, 127],
                        [\max1, "Nota maxima", 0, 127]
                    ],
                    [
                        [\vol2, "Infortunio / Volume (CC 20)", 0.0, 0.8],
                        [\lpf2, "Brilho do arrependimento (CC 21)", 40, 18000],
                        [\hpf2, "Corpo da corda (CC 22)", 20, 5000],
                        [\pan2, "Deslocamento (CC 23)", -1.0, 1.0],
                        [\min2, "Nota minima", 0, 127],
                        [\max2, "Nota maxima", 0, 127]
                    ],
                    [
                        [\fxMix, "Movimento / FX Mix (CC 91)", 0.0, 1.0],
                        [\fxDecay, "Memoria / Decay (CC 92)", 0.2, 8.0]
                    ]
                ];
                w = Window("Movimento: fortuna e infortunio", Rect(100, 100, 660, 410));
                w.background_(Color.fromHexString("#1A1A24"));
                ~movimentoSorte[\mainWin] = w;
                StaticText(w, Rect(20, 12, 620, 34))
                    .string_("A sorte nasce do movimento  |  MIDI polifonico em duas zonas")
                    .stringColor_(Color.fromHexString("#E7D7A8"))
                    .font_(Font("Helvetica", 16, true));
                pages = ["I  Fortuna", "II  Infortunio", "III  Destino"];
                pageViews = Array.newClear(3);
                pages.do { |name, i|
                    Button(w, Rect(20 + (i * 205), 54, 195, 30))
                        .states_([[name, Color.white, Color.fromHexString("#45445C")]])
                        .action_({
                            pageViews.do { |view, j| view.visible_(i == j); };
                        });
                };
                specs.do { |pageSpec, pageIdx|
                    var view;
                    view = View(w, Rect(20, 96, 620, 292));
                    view.visible_(pageIdx == 0);
                    pageViews[pageIdx] = view;
                    pageSpec.do { |spec, row|
                        var key, title, minV, maxV, y, slider, valueText;
                        key = spec[0];
                        title = spec[1];
                        minV = spec[2];
                        maxV = spec[3];
                        y = 8 + (row * 45);
                        StaticText(view, Rect(0, y, 330, 24))
                            .string_(title)
                            .stringColor_(Color.fromHexString("#C8C8D8"));
                        valueText = StaticText(view, Rect(500, y, 110, 24))
                            .string_(~movimentoSorte[\ccVals][key].round(0.01).asString)
                            .stringColor_(Color.fromHexString("#E7D7A8"));
                        slider = Slider(view, Rect(335, y + 3, 155, 20))
                            .value_((~movimentoSorte[\ccVals][key] - minV) / (maxV - minV));
                        slider.action_({ |sl|
                            var v;
                            v = sl.value.linlin(0, 1, minV, maxV);
                            if((key == \min1) or: { key == \max1 } or: { key == \min2 } or: { key == \max2 }) {
                                v = v.round(1);
                            };
                            ~movimentoSorte[\ccVals][key] = v;
                            ~movimentoSorte[\buses][key].set(v);
                            valueText.string_(v.round(0.01).asString);
                        });
                    };
                };
                w.onClose_({ ~movimentoSorte[\mainWin] = nil; });
                w.front;
            };
        };
    };
    ~movimentoSorte[\openGui].value;
});
)

/// APPEND 6 [openrouter:openai/gpt-6.1-sol] Transforme as texturas em percussão (...)
(
Pbindef(\castanhaFermentadaSeq,
    \dur, Pwrand([0.25, 0.5, 0.75, 1.5], [0.3, 0.35, 0.2, 0.15], inf),
    \freq, Pexprand(55.0, 430.0, inf),
    \cutoff, Pexprand(700.0, 5200.0, inf),
    \rq, Pwhite(0.12, 0.4, inf),
    \atk, 0.001,
    \rel, Pwhite(0.06, 0.19, inf),
    \amp, Pwhite(0.18, 0.23, inf),
    \pan, Pwhite(-0.65, 0.65, inf),
    \t_trig, 1
);

Pbindef(\manhaAcrilicaSeq,
    \dur, Pwrand([0.125, 0.25, 0.5, 1.0], [0.2, 0.35, 0.3, 0.15], inf),
    \freq, Pexprand(240.0, 3100.0, inf),
    \cutoff, Pexprand(1800.0, 11000.0, inf),
    \rq, Pwhite(0.08, 0.3, inf),
    \atk, 0.001,
    \rel, Pwhite(0.025, 0.12, inf),
    \amp, Pwhite(0.16, 0.22, inf),
    \pan, Pwhite(-0.85, 0.85, inf),
    \t_trig, 1
);

Pbindef(\relogioEpigeneticoSeq,
    \dur, Pwrand([0.125, 0.25, 0.375, 0.75], [0.35, 0.3, 0.25, 0.1], inf),
    \freq, Pexprand(470.0, 6700.0, inf),
    \cutoff, Pexprand(2200.0, 14000.0, inf),
    \rq, Pwhite(0.1, 0.45, inf),
    \atk, 0.001,
    \rel, Pwhite(0.02, 0.09, inf),
    \amp, Pwhite(0.16, 0.21, inf),
    \pan, Pwhite(-0.75, 0.75, inf),
    \t_trig, 1
);
)

/// APPEND 7 [openrouter:openai/gpt-6.1-sol] Obrigado. (...)
(
Pbindef(\castanhaFermentadaSeq).stop;
Pbindef(\manhaAcrilicaSeq).stop;
Pbindef(\relogioEpigeneticoSeq).stop;

Ndef(\castanhaFermentada).clear(6);
Ndef(\manhaAcrilica).clear(6);
Ndef(\relogioEpigenetico).clear(6);

[
    \operaDylanNoteOn, \operaDylanNoteOff, \operaDylanCC,
    \movimentoSorteNoteOn, \movimentoSorteNoteOff, \movimentoSorteCC
].do { |name|
    if(MIDIdef(name).notNil) { MIDIdef(name).free };
};

[~operaDylan, ~movimentoSorte].do { |ns|
    if(ns.notNil) {
        if(ns[\synthGroup].notNil) {
            ns[\synthGroup].set(\gate, 0);
        };
    };
};

fork {
    6.wait;
    [~operaDylan, ~movimentoSorte].do { |ns|
        if(ns.notNil) {
            if(ns[\synthGroup].notNil) { ns[\synthGroup].free };
            if(ns[\fxGroup].notNil) { ns[\fxGroup].free };
        };
    };
};
)

/// APPEND 8 [failsafe] MODE: append (...)
// [FAILSAFE APPLIED]
(
Ndef(\goyaPrisma, { |freq=147, cutoff=1900, amp=0.08, pan=0, rq=0.3, atk=0.3, rel=4.5, t_trig=1, perspectiva=0.5|
    var env, claro, sombra, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);

    // A mesma figura admite luz, sombra e leituras incompatíveis.
    claro = SinOsc.ar(freq)
        + (SinOsc.ar(freq * 2.01) * 0.28)
        + (SinOsc.ar(freq * 4.03) * 0.1);
    sombra = SinOsc.ar(
        freq + (SinOsc.ar(freq * 1.413) * freq * 0.32)
    ) * 0.65;
    sombra = sombra + (BPF.ar(
        PinkNoise.ar(0.15),
        (freq * 5.7).clip(20, 18000),
        rq.clip(0.05, 1)
    ) * 0.5);

    sig = XFade2.ar(claro, sombra, perspectiva.clip(0, 1) * 2 - 1);
    sig = RLPF.ar(sig, cutoff.clip(20, 18000), rq.clip(0.05, 1));
    Pan2.ar(LeakDC.ar(sig).tanh * env * amp, pan);
}).fadeTime_(4).play;

Pbindef(\goyaPrismaSeq,
    \dur, Pseq([2.5, 1.5, 4, 3, 5], inf),
    \freq, Pseq([147, 155.56, 196, 146.83, 207.65, 196, 138.59], inf),
    \perspectiva, Pseq([0.12, 0.85, 0.4, 0.95, 0.25, 0.6], inf),
    \cutoff, Pseq([2200, 850, 1700, 650, 2600], inf),
    \rq, Pwhite(0.3, 0.65, inf),
    \atk, Pseq([0.15, 0.7, 0.35, 1.2], inf),
    \rel, Pseq([3.8, 2.5, 5, 4.2], inf),
    \amp, Pwhite(0.055, 0.085, inf),
    \pan, Pseq([-0.55, 0.5, -0.2, 0.6, 0], inf),
    \t_trig, 1
);
Ndef(\goyaPrisma)[1] = \set -> Pbindef(\goyaPrismaSeq);

Ndef(\goyaPrisma)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.82, 0.48);
};
Ndef(\goyaPrisma).set(\wet10, 0.32);
)

/// APPEND 9 [failsafe] MODE: append (...)
// [FAILSAFE APPLIED]
(
// Nova camada: mucosa intestinal — gorgolejos úmidos, peristalse lenta, camadas sobrepostas
Ndef(\tratoMucosa).fadeTime = 4;
Ndef(\tratoMucosa, {
    |amp=0.1, baseFreq=55, cutoff=480, pan=0.0, atk=0.05, rel=1.6, t_trig=1|
    var env, peristalse, gurgle, bubbles, sig;
    env = EnvGen.ar(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
    // contração lenta do trato (peristalse): modula o pitch em ondas profundas
    peristalse = SinOsc.kr(0.13).range(0.85, 1.15);
    // gorgolejo: FM úmida e irregular
    gurgle = SinOsc.ar((baseFreq * peristalse) + (SinOsc.ar(baseFreq * 3.1) * (baseFreq * 0.4) * env));
    // bolhas de gás: blips filtrados aleatórios
    bubbles = BPF.ar(WhiteNoise.ar(0.4) * EnvGen.ar(Env.perc(0.001, 0.06), Dust.kr(5.5)), Latch.ar(WhiteNoise.ar, Impulse.ar(7)).range(300, 1400).clip(20, 18000), 0.35) * 4;
    sig = RLPF.ar(gurgle + bubbles, cutoff.clip(80, 8000), 0.55);
    sig = Pan2.ar(sig * env * amp, pan + (SinOsc.kr(0.07) * 0.3));
    LeakDC.ar(sig);
}).play;

Ndef(\tratoMucosa)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.8, 0.62, 0.4)
};
Ndef(\tratoMucosa).set(\wet10, 0.3);

// sequência irregular de gorgolejos
Pbindef(\tratoMucosaSeq,
    \dur, Pwrand([0.75, 1.5, 2.25, 3.5], [0.4, 0.3, 0.2, 0.1], inf),
    \freq, Pseq([55, 62, 49, 58, 70], inf),
    \cutoff, Pwhite(320, 720, inf),
    \amp, Pwhite(0.06, 0.13, inf),
    \pan, Pwhite(-0.6, 0.6, inf),
    \rel, Pwhite(0.8, 2.2, inf),
    \t_trig, 1
);
Ndef(\tratoMucosa).quant = 1;
Ndef(\tratoMucosa)[1] = \set -> Pbindef(\tratoMucosaSeq);
)

/// APPEND 10 [openrouter:openai/gpt-6.1-sol] Mas contra quem? Contra qualquer (...)
(
Ndef(\conflitoInterior).fadeTime = 4;
Ndef(\conflitoInterior, { |freq=110, cutoff=1800, amp=0.18, pan=0, rq=0.4, atk=0.015, rel=1.8, t_trig=1, tension=0.4|
    var env, strike, inner, outer, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    strike = EnvGen.kr(Env.perc(0.002, 0.18), t_trig, doneAction: 0);

    // Fora, o impacto; dentro, duas frequencias que nao concordam.
    inner = SinOsc.ar(freq * [1, 1.017]).sum / 2.sqrt;
    outer = SinOsc.ar(
        freq * 1.5,
        SinOsc.ar(freq * 1.413) * (0.3 + (strike * tension * 5))
    );
    sig = (inner + outer + (LFTri.ar(freq * 0.5) * 0.6)) / 3.sqrt;
    sig = RLPF.ar(
        sig,
        (cutoff * (0.45 + strike)).clip(20, 18000),
        rq.clip(0.05, 1)
    );
    sig = Pan2.ar(sig * env * amp, pan.clip(-1, 1));
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\conflitoInteriorSeq,
    \dur, Pseq([0.5, 0.5, 2.5, 0.75, 0.75, 4], inf),
    \freq, Pseq([73.42, 77.78, 110, 103.83, 73.42, 69.3], inf),
    \cutoff, Pseq([2200, 1400, 650, 1900, 1100, 480], inf),
    \tension, Pseq([0.8, 1, 0.2, 0.7, 0.5, 0.12], inf),
    \atk, Pseq([0.008, 0.012, 0.4, 0.02, 0.06, 0.8], inf),
    \rel, Pseq([0.4, 0.6, 2.8, 0.8, 1.3, 3.8], inf),
    \amp, Pseq([0.2, 0.18, 0.17, 0.21, 0.18, 0.16], inf),
    \pan, Pseq([-0.65, 0.65, 0, 0.4, -0.4, 0], inf),
    \t_trig, 1
);
Ndef(\conflitoInterior)[1] = \set -> Pbindef(\conflitoInteriorSeq);

Ndef(\conflitoInterior)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.76, 0.55);
};
Ndef(\conflitoInterior).set(\wet10, 0.25);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\conflitoInterior).set(\amp, 0.03);

/// APPEND 11 [openrouter:openai/gpt-6.1-sol] Da crueldade, parece-me que a (...)
(
Ndef(\virtudeFirme).fadeTime = 5;
Ndef(\virtudeFirme, { |freq=293.665, cutoff=2400, amp=0.18, pan=0, rq=0.35, atk=0.12, rel=4.8, t_trig=1|
	var env, resistance, partials, tone, grain, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	resistance = EnvGen.kr(Env.perc(0.008, 0.65), t_trig, doneAction: 0);
	partials = SinOsc.ar(
		freq * [1, 2.001, 3.002, 4.006],
		0,
		[1, 0.42, 0.23, 0.12]
	);
	tone = Mix(partials) / [1, 0.42, 0.23, 0.12].squared.sum.sqrt;
	grain = BPF.ar(
		PinkNoise.ar,
		(freq * 3.17).clip(20, 18000),
		rq.clip(0.05, 1)
	) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
	sig = tone + (grain * resistance * 0.35);
	sig = LPF.ar(sig, (cutoff * (1 + (resistance * 0.6))).clip(20, 18000));
	sig = Pan2.ar(sig * env * amp, pan);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\virtudeFirmeSeq,
	\dur, Pseq([3, 2, 3, 4, 2, 6], inf),
	\freq, Pseq([293.665, 349.228, 329.628, 440, 391.995, 293.665], inf),
	\cutoff, Pseq([1800, 2300, 1600, 3000, 2400, 2000], inf),
	\rq, 0.35,
	\atk, Pseq([0.18, 0.12, 0.25, 0.35, 0.18, 0.45], inf),
	\rel, Pseq([4.2, 3.5, 4.8, 5.5, 4, 6], inf),
	\amp, 0.18,
	\pan, Pseq([-0.2, 0.1, -0.1, 0.2, 0, 0], inf),
	\t_trig, 1
);
Ndef(\virtudeFirme)[1] = \set -> Pbindef(\virtudeFirmeSeq);

Ndef(\virtudeFirme)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.4, 0.78, 0.48);
};
Ndef(\virtudeFirme).set(\wet10, 0.3);
)

/// DESIGN 12 [openrouter:moonshotai/kimi-k3.1-pro] Vamos chamar esse mecanismo de (...)
(
~nucleoAlturas = Event.new;
~nucleoAlturas[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~nucleoAlturasInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~nucleoAlturasUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~nucleoAlturasInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~nucleoAlturasInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~nucleoAlturasInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~nucleoAlturasInDevice.isNil) {
        ~nucleoAlturasInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~nucleoAlturasInDevice.isNil) {
        ~nucleoAlturasInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~nucleoAlturasInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~nucleoAlturasInDevice = MIDIClient.sources.first;
    };
    if(~nucleoAlturasInDevice.notNil) {
        try { MIDIIn.connect(0, ~nucleoAlturasInDevice); } { MIDIIn.connectAll; };
        ~nucleoAlturasUid = ~nucleoAlturasInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~nucleoAlturasUid = nil;
    };
};
s.waitForBoot({
    ~nucleoAlturas[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~nucleoAlturas[\buses] = IdentityDictionary.new;
    ~nucleoAlturas[\ccVals].keysValuesDo { |k, v|
        ~nucleoAlturas[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~nucleoAlturas[\masterBus] = Bus.audio(s, 2);
    ~nucleoAlturas[\synthGroup] = Group.new(s);
    ~nucleoAlturas[\fxGroup] = Group.after(~nucleoAlturas[\synthGroup]);
    SynthDef(\nucleoAlturasPeriferica, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var f = Lag.kr(freq, 0.025);
        var cut = Lag.kr(lpf, 0.04).clip(40, 18000);
        var high = Lag.kr(hpf, 0.04).clip(40, 18000);
        var env = EnvGen.kr(Env.adsr(0.012, 0.18, 0.68, 1.15), gate, doneAction: 2);
        var src = Mix([Saw.ar(f * [0.994, 1.0, 1.006]), Pulse.ar(f * 0.5, 0.38)]) / 2;
        var neural = BPF.ar(src + (PinkNoise.ar(0.12)), (f * 4).clip(80, 12000), 0.16.clip(0.05, 1.0)) * 2.4;
        var sig = RLPF.ar(src + (neural * 0.28), cut, 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, high, 0.7.clip(0.05, 1.0));
        sig = (sig * 0.72).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, Lag.kr(pan, 0.03)));
    }).add;
    SynthDef(\nucleoAlturasCentral, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var f = Lag.kr(freq, 0.035);
        var env = EnvGen.kr(Env.adsr(0.06, 0.35, 0.58, 2.2), gate, doneAction: 2);
        var pattern = SinOsc.kr(0.37).range(0.25, 1.0);
        var mod = SinOsc.ar(f * 1.5) * f * (0.45 + pattern);
        var src = Mix([
            SinOsc.ar(f + mod),
            SinOsc.ar((f * 2.01) + (mod * 0.35)),
            LFTri.ar(f * 0.5),
            Pulse.ar(f * 3.005, 0.22) * 0.22
        ]) / 2;
        var sig = RLPF.ar(src, Lag.kr(lpf, 0.05).clip(40, 18000), 0.38.clip(0.05, 1.0));
        sig = RHPF.ar(sig, Lag.kr(hpf, 0.05).clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = (sig * 0.8).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, Lag.kr(pan, 0.03)));
    }).add;
    SynthDef(\nucleoAlturasMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig = In.ar(inBus, 2);
        var dry = sig;
        var echo = CombC.ar(sig, 0.6, [0.173, 0.229], fxDecay.clip(0.2, 6.0)) * 0.45;
        var wet = FreeVerb2.ar(sig[0] + echo[0], sig[1] + echo[1], 1, 0.82, 0.28);
        sig = (dry * (1 - fxMix)) + (wet * fxMix * 0.75);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;
    s.sync;
    ~nucleoAlturas[\masterFx] = Synth.tail(~nucleoAlturas[\fxGroup], \nucleoAlturasMasterFx, [
        \inBus, ~nucleoAlturas[\masterBus].index, \out, 0,
        \fxMix, ~nucleoAlturas[\buses][\fxMix].asMap,
        \fxDecay, ~nucleoAlturas[\buses][\fxDecay].asMap
    ]);
    ~nucleoAlturas[\notes] = Array.fill(2, { Array.newClear(128) });
    MIDIdef.noteOn(\nucleoAlturasNoteOn, { |vel, num, chan, src|
        var zone = nil;
        var defName;
        var args;
        if(vel == 0) {
            2.do { |z|
                if(~nucleoAlturas[\notes][z][num].notNil) {
                    ~nucleoAlturas[\notes][z][num].set(\gate, 0);
                    ~nucleoAlturas[\notes][z][num] = nil;
                };
            };
        } {
            if((num >= ~nucleoAlturas[\ccVals][\min1]) and: { num <= ~nucleoAlturas[\ccVals][\max1] }) { zone = 0 } {
                if((num >= ~nucleoAlturas[\ccVals][\min2]) and: { num <= ~nucleoAlturas[\ccVals][\max2] }) { zone = 1 };
            };
            if(zone.notNil) {
                if(~nucleoAlturas[\notes][zone][num].notNil) { ~nucleoAlturas[\notes][zone][num].set(\gate, 0) };
                defName = if(zone == 0) { \nucleoAlturasPeriferica } { \nucleoAlturasCentral };
                args = [
                    \out, ~nucleoAlturas[\masterBus].index, \freq, num.midicps, \vel, vel / 127,
                    \vol, ~nucleoAlturas[\buses][if(zone == 0) { \vol1 } { \vol2 }].asMap,
                    \lpf, ~nucleoAlturas[\buses][if(zone == 0) { \lpf1 } { \lpf2 }].asMap,
                    \hpf, ~nucleoAlturas[\buses][if(zone == 0) { \hpf1 } { \hpf2 }].asMap,
                    \pan, ~nucleoAlturas[\buses][if(zone == 0) { \pan1 } { \pan2 }].asMap
                ];
                ~nucleoAlturas[\notes][zone][num] = Synth(defName, args, ~nucleoAlturas[\synthGroup]);
            };
        };
    }, srcID: ~nucleoAlturasUid);
    MIDIdef.noteOff(\nucleoAlturasNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~nucleoAlturas[\notes][z][num].notNil) {
                ~nucleoAlturas[\notes][z][num].set(\gate, 0);
                ~nucleoAlturas[\notes][z][num] = nil;
            };
        };
    }, srcID: ~nucleoAlturasUid);
    MIDIdef.cc(\nucleoAlturasCC, { |val, ccNum, chan, src|
        var key = nil;
        var v;
        ~nucleoAlturas[\cc].keysValuesDo { |k, n| if(n == ccNum) { key = k } };
        if(key.notNil) {
            v = switch(key,
                \vol1, { val.linlin(0, 127, 0.0, 0.8) }, \vol2, { val.linlin(0, 127, 0.0, 0.8) },
                \lpf1, { val.linexp(0, 127, 80, 12000) }, \lpf2, { val.linexp(0, 127, 80, 12000) },
                \hpf1, { val.linexp(0, 127, 20, 4000) }, \hpf2, { val.linexp(0, 127, 20, 4000) },
                \pan1, { val.linlin(0, 127, -1.0, 1.0) }, \pan2, { val.linlin(0, 127, -1.0, 1.0) },
                \fxMix, { val.linlin(0, 127, 0.0, 0.85) }, \fxDecay, { val.linexp(0, 127, 0.2, 6.0) }
            );
            ~nucleoAlturas[\ccVals][key] = v;
            ~nucleoAlturas[\buses][key].set(v);
            defer {
                if(~nucleoAlturas[\mainWin].notNil and: { ~nucleoAlturas[\mainWin].isClosed.not }) {
                    if(~nucleoAlturas[\guiSliders][key].notNil) {
                        ~nucleoAlturas[\guiSliders][key].value = ~nucleoAlturas[\guiSpecs][key].unmap(v);
                        ~nucleoAlturas[\guiLabels][key].string = v.round(0.01).asString;
                    };
                };
            };
        };
    }, srcID: ~nucleoAlturasUid);
    ~nucleoAlturas[\openGui] = {
        defer {
            var win, pages, stack, nav, pageViews;
            if(~nucleoAlturas[\mainWin].notNil and: { ~nucleoAlturas[\mainWin].isClosed.not }) {
                ~nucleoAlturas[\mainWin].front;
            } {
                ~nucleoAlturas[\guiSliders] = IdentityDictionary.new;
                ~nucleoAlturas[\guiLabels] = IdentityDictionary.new;
                ~nucleoAlturas[\guiSpecs] = IdentityDictionary.new;
                pages = [
                    ["1 - Peripheral Pattern", [
                        [\vol1, "Vol 1 (CC 7)", 0.0, 0.8, \lin, 0], [\lpf1, "LPF 1 (CC 74)", 80, 12000, \exp, 0],
                        [\hpf1, "HPF 1 (CC 75)", 20, 4000, \exp, 0], [\pan1, "Pan 1 (CC 10)", -1, 1, \lin, 0],
                        [\min1, "Lowest note", 0, 127, \lin, 1], [\max1, "Highest note", 0, 127, \lin, 1]
                    ]],
                    ["2 - Central Transform", [
                        [\vol2, "Vol 2 (CC 20)", 0.0, 0.8, \lin, 0], [\lpf2, "LPF 2 (CC 21)", 80, 12000, \exp, 0],
                        [\hpf2, "HPF 2 (CC 22)", 20, 4000, \exp, 0], [\pan2, "Pan 2 (CC 23)", -1, 1, \lin, 0],
                        [\min2, "Lowest note", 0, 127, \lin, 1], [\max2, "Highest note", 0, 127, \lin, 1]
                    ]],
                    ["3 - Recognition Space", [
                        [\fxMix, "FX Mix (CC 91)", 0.0, 0.85, \lin, 0],
                        [\fxDecay, "FX Decay (CC 92)", 0.2, 6.0, \exp, 0]
                    ]]
                ];
                win = Window("Central Pitch Recognition Processor", Rect(100, 100, 620, 360));
                win.background = Color.fromHexString("#1A1A24");
                ~nucleoAlturas[\mainWin] = win;
                pageViews = pages.collect { |page, pageIndex|
                    var view = View.new;
                    var rows = [StaticText.new.string_(page[0]).stringColor_(Color.fromHexString("#8FE8D0")).font_(Font("Helvetica", 16, true))];
                    page[1].do { |spec|
                        var key = spec[0];
                        var cs = ControlSpec(spec[2], spec[3], spec[4], spec[5]);
                        var val = ~nucleoAlturas[\ccVals][key];
                        var valueLabel = StaticText.new.string_(val.round(0.01).asString).stringColor_(Color.white).fixedWidth_(62);
                        var slider = Slider.new.orientation_(\horizontal).value_(cs.unmap(val));
                        slider.action = { |sl|
                            var mapped = cs.map(sl.value);
                            ~nucleoAlturas[\ccVals][key] = mapped;
                            ~nucleoAlturas[\buses][key].set(mapped);
                            valueLabel.string = mapped.round(0.01).asString;
                        };
                        ~nucleoAlturas[\guiSpecs][key] = cs;
                        ~nucleoAlturas[\guiSliders][key] = slider;
                        ~nucleoAlturas[\guiLabels][key] = valueLabel;
                        rows = rows.add(HLayout(
                            StaticText.new.string_(spec[1]).stringColor_(Color.fromHexString("#D8D8E4")).fixedWidth_(150),
                            slider, valueLabel
                        ));
                    };
                    view.layout_(VLayout(*(rows ++ [nil])));
                    view;
                };
                stack = StackLayout(pageViews[0], pageViews[1], pageViews[2]);
                nav = HLayout(*pageViews.collect { |view, i|
                    Button.new.states_([[pages[i][0].split($-)[0], Color.white, Color.fromHexString("#343449")]]).action_({ stack.index = i })
                });
                win.layout_(VLayout(
                    StaticText.new.string_("Peripheral activity -> central harmonic pattern").stringColor_(Color.fromHexString("#B9A9FF")),
                    nav, stack
                ));
                win.front;
            };
        };
    };
    ~nucleoAlturas[\openGui].value;
});
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\virtudeFirme).set(\amp, 0.03);

/// APPEND 13 [openrouter:openai/gpt-6.1-sol] Entre as peônias, um jarro (...)
(
Ndef(\peoniasVinho).fadeTime = 5;
Ndef(\peoniasVinho, { |freq=196, cutoff=2100, amp=0.2, pan=0, rq=0.5, atk=0.3, rel=4.5, t_trig=1, rubor=0.4|
    var env, sway, petals, wine, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    sway = SinOsc.kr(0.19).range(0.996, 1.004);

    petals = (
        SinOsc.ar(freq * sway, SinOsc.ar(freq * 2.003) * 0.45)
        + (SinOsc.ar(freq * 1.501, 0) * 0.65)
        + (SinOsc.ar(freq * 3.002, 0) * 0.35)
    ) / 3.sqrt;

    wine = (
        LFTri.ar(freq * 0.5 * sway)
        + SinOsc.ar(freq, SinOsc.ar(freq * 0.501) * rubor * 3)
    ) / 2.sqrt;

    sig = XFade2.ar(petals, wine, rubor.clip(0, 1) * 2 - 1);
    sig = RLPF.ar(sig, cutoff.clip(20, 18000), rq.clip(0.05, 1));
    sig = (sig * (1 + rubor)).tanh;
    sig = Pan2.ar(sig * env * amp, (pan + SinOsc.kr(0.11).range(-0.12, 0.12)).clip(-1, 1));
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\peoniasVinhoSeq,
    \dur, Pseq([3, 1.5, 1.5, 4.5, 2, 5], inf),
    \freq, Pseq([196, 246.94, 293.66, 220, 196, 174.61], inf),
    \rubor, Pseq([0.15, 0.3, 0.5, 0.65, 0.85, 1, 0.7, 0.35], inf),
    \cutoff, Pseq([2800, 2400, 2100, 1700, 1300, 950], inf),
    \rq, 0.6,
    \atk, Pseq([0.5, 0.12, 0.18, 0.65], inf),
    \rel, Pseq([4.8, 2.8, 3.6, 5.5], inf),
    \amp, Pwhite(0.18, 0.22, inf),
    \pan, Pseq([-0.35, 0.15, 0.35, 0, -0.2, 0.2], inf),
    \t_trig, 1
);
Ndef(\peoniasVinho)[1] = \set -> Pbindef(\peoniasVinhoSeq);

Ndef(\peoniasVinho)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.78, 0.55);
};
Ndef(\peoniasVinho).set(\wet10, 0.28);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\peoniasVinho).set(\amp, 0.03);

/// APPEND 14 [openrouter:openai/gpt-6.1-sol] Na velha torre cinza, uma (...)
(
Ndef(\sentinelaEscarlate).fadeTime = 3;
Ndef(\sentinelaEscarlate, { |freq=146.832, cutoff=1600, amp=0.18, pan=0, rq=0.4, atk=0.008, rel=0.38, t_trig=1|
	var env, stepEnv, brass, boots, sig;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
	stepEnv = EnvGen.kr(Env.perc(0.002, 0.07), t_trig, doneAction: 0);

	brass = Mix([
		Pulse.ar(freq, 0.42),
		Saw.ar(freq * 1.004),
		SinOsc.ar(freq * 0.5)
	]) / 3.sqrt;
	brass = RLPF.ar(
		brass,
		(cutoff * (0.5 + env)).clip(20, 18000),
		rq.clip(0.05, 1)
	);
	brass = (brass * 1.3).tanh;

	boots = BPF.ar(
		BrownNoise.ar,
		(freq * 1.5).clip(20, 18000),
		rq.clip(0.05, 1)
	) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
	sig = ((brass * env) + (boots * stepEnv * 0.7)) * amp;
	sig = Pan2.ar(sig, pan);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\sentinelaEscarlateSeq,
	\dur, Pseq([0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 1.2], inf),
	\freq, Pseq([50, 50, 57, 50, 53, 53, 45, 49].midicps, inf),
	\cutoff, Pseq([1400, 1100, 1700, 1200, 1500, 1100, 1300, 900], inf),
	\rq, 0.4,
	\atk, 0.008,
	\rel, Pseq([0.32, 0.23, 0.32, 0.23, 0.32, 0.23, 0.32, 0.6], inf),
	\amp, Pseq([0.2, 0.17, 0.19, 0.17, 0.2, 0.17, 0.19, 0.18], inf),
	\pan, Pseq([-0.6, -0.4, -0.2, 0, 0.2, 0.4, 0.6, 0.4, 0.2, 0, -0.2, -0.4], inf),
	\t_trig, 1
);
Ndef(\sentinelaEscarlate)[1] = \set -> Pbindef(\sentinelaEscarlateSeq);

Ndef(\sentinelaEscarlate)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.7, 0.72, 0.6);
};
Ndef(\sentinelaEscarlate).set(\wet10, 0.22);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\sentinelaEscarlate).set(\amp, 0.03);

/// APPEND 15 [openrouter:openai/gpt-6.1-sol] Maneja o fuzil como a (...)
(
Ndef(\faiscaSolar).fadeTime = 3;
Ndef(\faiscaSolar, { |freq=587.33, cutoff=4200, amp=0.18, pan=0, rq=0.25, atk=0.003, rel=0.65, t_trig=1|
    var env, brilho, metal, calor, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    brilho = EnvGen.kr(Env.perc(0.001, 0.045), t_trig, doneAction: 0);

    // Metal em movimento: reflexos breves sobre um calor rubro.
    metal = Mix(SinOsc.ar(
        freq * [1, 2.013, 3.97],
        0,
        [1, 0.5, 0.25]
    )) / 3.sqrt;
    metal = metal + (
        BPF.ar(
            WhiteNoise.ar(1),
            (cutoff * 1.6).clip(20, 18000),
            rq.clip(0.05, 1)
        ) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6) * brilho
    );
    calor = SinOsc.ar(freq * 0.5, SinOsc.ar(freq * 0.25) * 0.8);
    sig = (metal + (calor * 0.5)) / 1.25.sqrt;
    sig = LPF.ar(sig, (cutoff * (1 + brilho)).clip(20, 18000));
    sig = Pan2.ar(sig * env * amp, pan);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\faiscaSolarSeq,
    \dur, Pseq([0.25, 0.25, 1.5, 0.5, 2, 0.25, 1.25, 2], inf),
    \freq, Pseq([587.33, 880, 1174.66, 622.25, 440, 1244.51, 880, 587.33], inf),
    \cutoff, Pseq([3600, 6200, 4800, 3000, 2400, 7000, 4200, 2800], inf),
    \rq, Pwhite(0.18, 0.4, inf),
    \atk, 0.003,
    \rel, Pseq([0.25, 0.35, 1.1, 0.45, 1.4, 0.2, 0.8, 1.2], inf),
    \amp, Pwhite(0.16, 0.2, inf),
    \pan, Pseq([-0.55, 0.25, 0.6, 0.1, -0.3, 0.5, -0.15, 0.3], inf),
    \t_trig, 1
);
Ndef(\faiscaSolar)[1] = \set -> Pbindef(\faiscaSolarSeq);

Ndef(\faiscaSolar)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.65, 0.35);
};
Ndef(\faiscaSolar).set(\wet10, 0.22);
)

/// COMPOSE 16 [openrouter:anthropic/claude-opus-5.5] E aí. (...)
(
// "E ai." -- a casual Brazilian greeting turned into a call-and-response.
// A rising "e a-I?" inflection is answered by plucked replies and a relaxed groove.
// The piece sits in D to sit inside the existing D/A field (55, 110, 147, 293.665 Hz).
var tonic = 293.66;

if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// --- VOICE 1: the greeting call. FM tone whose pitch lifts like a spoken question ---
SynthDef(\eAiChamada, { |out=0, freq=220, amp=0.20, pan=0, atk=0.01, rel=1.0, glide=1.06, index=1.2, cutoff=3200|
    var env, pitch, mod, sig;
    env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
    pitch = freq * EnvGen.ar(Env([1, glide], [rel * 0.4], \sin));
    mod = SinOsc.ar(pitch * 2) * pitch * index * env;
    sig = SinOsc.ar(pitch + mod);
    sig = RLPF.ar(sig, cutoff.clip(40, 18000), 0.6);
    sig = sig * 0.8;
    Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// --- VOICE 2: the answer. Plucked string reply with makeup gain ---
SynthDef(\eAiResposta, { |out=0, freq=220, amp=0.20, pan=0, atk=0.005, rel=1.5, coef=0.3, cutoff=4000|
    var env, exc, sig;
    env = EnvGen.ar(Env([0, 1, 1, 0], [atk, rel, 0.1]), doneAction: 2);
    exc = WhiteNoise.ar(0.8) * EnvGen.ar(Env.perc(0.001, 0.02));
    sig = Pluck.ar(exc, Impulse.ar(0), 0.05, freq.clip(30, 4000).reciprocal, rel, coef.clip(0.01, 0.95));
    sig = LPF.ar(sig, cutoff.clip(40, 18000)) * 2.5;
    sig = sig.tanh;
    Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// --- VOICE 3: a light, friendly tap (shoulder-pat percussion) ---
SynthDef(\eAiTapa, { |out=0, freq=900, amp=0.20, pan=0, atk=0.001, rel=0.18, rq=0.3|
    var env, noise, body, sig;
    env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
    noise = BPF.ar(WhiteNoise.ar, freq.clip(40, 18000), rq.clip(0.05, 1.0)) * 3.0;
    body = SinOsc.ar((freq * 0.25).clip(40, 18000) * EnvGen.ar(Env([1.5, 1], [0.03]))) * 0.7;
    sig = (noise + body) / 2.sqrt;
    Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// --- CONTINUOUS TEXTURE: warm open-fifth air on D ---
Ndef(\eAiCalor, { |amp=0.18, freq=73.42, cutoff=600, beat=1.004|
    var lfo, osc, sig, sub;
    lfo = LFNoise1.kr(0.1).range(0.7, 1.3);
    osc = Saw.ar([freq, freq * beat, freq * 1.5, freq * 1.5 * beat]);
    sig = [osc[0] + osc[2], osc[1] + osc[3]] / 2.sqrt;
    sig = RLPF.ar(sig, (cutoff * lfo).clip(40, 18000), 0.5);
    sub = SinOsc.ar([freq * 0.5, freq * 0.502]) * 0.4;
    sig = (sig * 0.5) + sub;
    sig * amp;
});

// --- MASTER SUBMIX / SAFETY LIMITER ---
Ndef(\safetyLimiter, { |revMix=0.3, room=0.7, damp=0.5|
    var dry, tex, sig, wet;
    dry = InFeedback.ar(~synthBus.index, 2);
    tex = Ndef.ar(\eAiCalor, 2);
    sig = dry + tex;
    wet = FreeVerb2.ar(sig[0], sig[1], 1, room, damp);
    sig = (sig * (1 - revMix)) + (wet * revMix);
    sig = Compander.ar(sig, sig, 0.35, 1.0, 0.4, 0.01, 0.15);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

// --- SCORE ---
Tdef(\masterScore, {
    s.sync;
    Ndef(\eAiCalor).fadeTime = 3.0;
    Ndef(\safetyLimiter).fadeTime = 2.0;
    Ndef(\eAiCalor).xset(\amp, 0.18, \cutoff, 500);

    // SECTION 1: "E ai?" -- the call alone, a short rising question
    Pbindef(\eAiChamadaSeq,
        \instrument, \eAiChamada,
        \out, ~synthBus,
        \dur, Pseq([0.25, 1.25, 0.25, 1.25, 0.25, 0.75, 0.5, 1.5], inf),
        \freq, Pseq([tonic, tonic * 1.5, 329.63, 493.88, tonic, 369.99, 440, 587.33], inf),
        \glide, Pseq([1.0, 1.06, 1.0, 1.08, 1.0, 1.03, 1.0, 1.12], inf),
        \index, Pwhite(0.6, 1.4, inf),
        \cutoff, Pwhite(2200, 3800, inf),
        \atk, 0.01,
        \rel, Pseq([0.3, 1.1, 0.3, 1.1, 0.3, 0.7, 0.4, 1.4], inf),
        \amp, Pwhite(0.15, 0.20, inf),
        \pan, Pwhite(-0.35, 0.1, inf)
    ).play;
    8.wait;

    // SECTION 2: "Tudo bem!" -- replies and an easygoing groove join in
    Ndef(\eAiCalor).xset(\amp, 0.2, \cutoff, 850);
    Pbindef(\eAiRespostaSeq,
        \instrument, \eAiResposta,
        \out, ~synthBus,
        \dur, Pseq([0.75, 0.25, 0.5, 0.5, 1.0, 0.5, 0.5], inf),
        \freq, Pseq([146.83, 220, 185, 246.94, 220, 164.81, 146.83], inf),
        \coef, Pwhite(0.2, 0.45, inf),
        \cutoff, Pwhite(2500, 5000, inf),
        \rel, Pwhite(0.8, 1.6, inf),
        \amp, Pwhite(0.16, 0.21, inf),
        \pan, Pwhite(0.0, 0.45, inf)
    ).play;
    Pbindef(\eAiTapaSeq,
        \instrument, \eAiTapa,
        \out, ~synthBus,
        \dur, Pseq([0.5, 0.25, 0.25, 0.5, 0.5], inf),
        \freq, Pseq([220, 2400, 1800, 900, 2400], inf),
        \rq, Pseq([0.4, 0.2, 0.25, 0.3, 0.2], inf),
        \rel, Pseq([0.25, 0.08, 0.1, 0.15, 0.08], inf),
        \amp, Pseq([0.18, 0.09, 0.11, 0.14, 0.09], inf),
        \pan, Pseq([0, -0.5, 0.5, 0.1, -0.3], inf)
    ).play;
    10.wait;

    // SECTION 3: conversation loosens -- call goes higher and brighter, room opens
    Pbindef(\eAiChamadaSeq,
        \freq, Pseq([440, 587.33, 493.88, 659.26, 440, 554.37, 587.33, 880], inf),
        \glide, Pseq([1.0, 1.1, 1.0, 1.05, 1.0, 1.08, 1.0, 0.94], inf),
        \cutoff, Pwhite(3000, 5200, inf)
    );
    Pbindef(\eAiRespostaSeq, \dur, Pseq([1.0, 0.5, 1.5, 1.0], inf));
    Ndef(\safetyLimiter).xset(\revMix, 0.42, \room, 0.85);
    Ndef(\eAiCalor).xset(\cutoff, 1100);
    8.wait;

    // CODA: "Falou!" -- groove drops, a last call and answer, then fade
    Pbindef(\eAiTapaSeq).stop;
    Pbindef(\eAiChamadaSeq).stop;
    2.wait;
    Pbindef(\eAiRespostaSeq).stop;
    Ndef(\eAiCalor).xset(\cutoff, 400, \amp, 0.14);
    3.wait;
    Ndef(\eAiCalor).clear(6);
    2.wait;
    Ndef(\safetyLimiter).clear(8);
    9.wait;
    Tdef(\masterScore).stop;
});
Tdef(\masterScore).play;
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\faiscaSolar).set(\amp, 0.03);

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\eAiCalor).set(\amp, 0.03);
//Ndef(\safetyLimiter).set(\amp, 0.03);

/// APPEND 17 [openrouter:openai/gpt-6.1-sol] Percussão cinza, fuzil, crueldade. (...)
(
Ndef(\cinzaBrutal).fadeTime = 2;
Ndef(\cinzaBrutal, { |freq=95, cutoff=2800, amp=0.2, pan=0, rq=0.32, atk=0.001, rel=0.16, t_trig=1|
    var env, impact, noise, metal, sig, pitchEnv;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -6), t_trig, doneAction: 0);
    pitchEnv = EnvGen.kr(Env.perc(0.001, 0.035), t_trig, doneAction: 0);
    impact = SinOsc.ar(freq * (1 + (pitchEnv * 3.5)));
    noise = HPF.ar(WhiteNoise.ar, 650);
    noise = BPF.ar(noise, cutoff.clip(20, 18000), rq.clip(0.05, 1))
        * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
    metal = Mix(SinOsc.ar(freq * [5.13, 8.71, 13.37])) / 3.sqrt;
    sig = ((impact * 0.8) + (noise * 1.4) + (metal * 0.3)) / 3.sqrt;
    sig = (sig * 2.2).tanh;
    sig = Pan2.ar(sig * env * amp, pan.clip(-1, 1));
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\cinzaBrutal)[1] = \set -> Pbindef(\cinzaBrutalSeq,
    \dur, Pseq([0.125, 0.125, 0.125, 0.625, 0.25, 0.125, 0.125, 1.5], inf),
    \freq, Pseq([82, 82, 95, 65, 110, 82, 73, 55], inf),
    \cutoff, Pseq([2600, 3100, 3700, 1800, 4200, 2900, 2400, 1400], inf),
    \rq, 0.32,
    \atk, 0.001,
    \rel, Pseq([0.09, 0.08, 0.13, 0.22, 0.12, 0.08, 0.11, 0.32], inf),
    \amp, Pseq([0.2, 0.18, 0.22, 0.24, 0.21, 0.18, 0.22, 0.24], inf),
    \pan, Pseq([-0.15, 0, 0.15, 0, -0.2, 0.1, -0.1, 0], inf),
    \t_trig, 1
);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\cinzaBrutal).set(\amp, 0.03);

/// APPEND 18 [openrouter:openai/gpt-6.1-sol] Todas as camadas em nuvem. (...)
(
[
    [\cinzaBrutal, \cinzaBrutalSeq],
    [\conflitoInterior, \conflitoInteriorSeq],
    [\faiscaSolar, \faiscaSolarSeq],
    [\goyaPrisma, \goyaPrismaSeq],
    [\peoniasVinho, \peoniasVinhoSeq],
    [\sentinelaEscarlate, \sentinelaEscarlateSeq],
    [\tratoMucosa, \tratoMucosaSeq],
    [\virtudeFirme, \virtudeFirmeSeq]
].do({ |pair|
    Ndef(pair[0]).fadeTime = 6;

    Pbindef(pair[1],
        \dur, Pwhite(3.5, 6.0, inf),
        \atk, Pwhite(1.4, 2.8, inf),
        \rel, Pwhite(7.0, 11.0, inf),
        \cutoff, Pexprand(900, 2600, inf),
        \amp, 0.16,
        \pan, Pwhite(-0.7, 0.7, inf),
        \t_trig, 1
    );

    Ndef(pair[0])[10] = \filter -> { |in|
        var sig;
        // Convert a possible mono UGen to a stereo array before indexing.
        sig = LPF.ar(in.asArray.wrapExtend(2), 3200);
        sig = FreeVerb2.ar(sig[0], sig[1], 1, 0.94, 0.65);
        Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
    };
    Ndef(pair[0]).set(\wet10, 0.72);

    Ndef(pair[0])[11] = \filter -> { |in|
        var sig;
        sig = AllpassC.ar(
            in, 0.6,
            SinOsc.kr([0.037, 0.043], [0, 2]).range(0.17, 0.43),
            4.5
        );
        Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
    };
    Ndef(pair[0]).set(\wet11, 0.3);
});

if(~nucleoAlturas.notNil) {
    if(~nucleoAlturas[\synthGroup].notNil) {
        ~nucleoAlturas[\synthGroup].set(\lpf, 2200);
    };
    if(~nucleoAlturas[\fxGroup].notNil) {
        ~nucleoAlturas[\fxGroup].set(\fxMix, 0.72, \fxDecay, 8.0);
    };
};
)

/// APPEND 19 [openrouter:openai/gpt-6.1-sol] Obrigado. (...)
(
Tdef(\masterScore).stop;
Tdef(\masterScore).clear;

Pbindef(\cinzaBrutalSeq).stop;
Pbindef(\conflitoInteriorSeq).stop;
Pbindef(\faiscaSolarSeq).stop;
Pbindef(\goyaPrismaSeq).stop;
Pbindef(\peoniasVinhoSeq).stop;
Pbindef(\sentinelaEscarlateSeq).stop;
Pbindef(\tratoMucosaSeq).stop;
Pbindef(\virtudeFirmeSeq).stop;

Ndef(\cinzaBrutal).clear(6);
Ndef(\conflitoInterior).clear(6);
Ndef(\faiscaSolar).clear(6);
Ndef(\goyaPrisma).clear(6);
Ndef(\peoniasVinho).clear(6);
Ndef(\sentinelaEscarlate).clear(6);
Ndef(\tratoMucosa).clear(6);
Ndef(\virtudeFirme).clear(6);

MIDIdef(\nucleoAlturasNoteOn).free;
MIDIdef(\nucleoAlturasNoteOff).free;
MIDIdef(\nucleoAlturasCC).free;

if(~nucleoAlturas.notNil) {
    if(~nucleoAlturas[\synthGroup].notNil) {
        ~nucleoAlturas[\synthGroup].set(\gate, 0);
    };
};

fork {
    6.wait;
    if(~nucleoAlturas.notNil) {
        if(~nucleoAlturas[\synthGroup].notNil) {
            ~nucleoAlturas[\synthGroup].free;
        };
        if(~nucleoAlturas[\fxGroup].notNil) {
            ~nucleoAlturas[\fxGroup].free;
        };
    };
};
)

/// APPEND 20 [failsafe] MODE: append (...)
// [FAILSAFE APPLIED]
(
// --- ADD_INSTRUMENT: FantasiaLeve (Caprichosas ideias — whimsical detuned chime whispers drifting off-attention) ---
Ndef(\fantasiaLeve).fadeTime = 2;
Ndef(\fantasiaLeve, { |freq=880, amp=0.1, pan=0.0, atk=0.001, rel=0.9, cutoff=7000, t_trig=1|
	var env, sig, bell, detune;
	env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);

	// Whimsical glassy bell: three detuned sines slipping out of focus
	detune = [1, 1.007, 0.994];
	sig = Mix(detune.collect({ |d| SinOsc.ar(freq * d) * 0.33 }))
	+ (SinOsc.ar(freq * 2.76) * 0.12);

	// A flicker of sparkle that "escapes" the attention
	sig = sig + (BPF.ar(WhiteNoise.ar(0.3), (freq * 4.2).clip(20, 18000), 0.08) * env * 0.5);

	sig = RLPF.ar(sig, cutoff.clip(20, 18000), 0.4);
	sig = Pan2.ar(LeakDC.ar(sig) * env * amp, pan);
	sig;
}).play;

Pbindef(\fantasiaLeveSeq,
	\dur, Pseq([0.75, 0.25, 1.5, 0.5, 0.25, 2.0, Rest(1.0), 0.5], inf),
	\scale, Scale.lydian,
	\root, 2,
	\octave, Pwrand([5, 6, 7], [0.55, 0.35, 0.1], inf),
	\degree, Pwrand([0, 2, 4, 6, 7, Pbrown(0, 11, 3, 3)], [0.2, 0.2, 0.2, 0.1, 0.1, 0.2], inf),
	\cutoff, Pexprand(3000, 9000, inf),
	\atk, 0.001,
	\rel, Pexprand(0.4, 1.4, inf),
	\amp, Pexprand(0.06, 0.12, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\fantasiaLeve)[1] = \set -> Pbindef(\fantasiaLeveSeq);

Ndef(\fantasiaLeve)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.7, 0.9, 0.4);
};
Ndef(\fantasiaLeve).set(\wet10, 0.5);

// Pbindef(\fantasiaLeveSeq).stop; Ndef(\fantasiaLeve).fadeTime = 2; Ndef(\fantasiaLeve).clear(2); // Rollback: remove this instrument
)

/// DESIGN 21 [openrouter:moonshotai/kimi-k3.1-pro] Percussão atonal. (...)
(
var uid = nil, inDevice = nil;
~percussaoAtonal = Event.new;
~percussaoAtonal[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    uid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
inDevice = if(~scPreferredMidiUid.notNil) {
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
    if(inDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        inDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(inDevice.isNil) {
        inDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(inDevice.isNil) {
        inDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(inDevice.isNil and: { MIDIClient.sources.notEmpty }) { inDevice = MIDIClient.sources.first };
    if(inDevice.notNil) {
        try { MIDIIn.connect(0, inDevice) } { MIDIIn.connectAll };
        uid = inDevice.uid;
    } {
        MIDIIn.connectAll;
        uid = nil;
    };
};

s.waitForBoot({
    ~percussaoAtonal[\ccVals] = (
        vol1: 0.35, lpf1: 5200, hpf1: 90, pan1: -0.18, min1: 24, max1: 60,
        vol2: 0.32, lpf2: 6800, hpf2: 300, pan2: 0.18, min2: 61, max2: 96,
        fxMix: 0.28, fxDecay: 1.8
    );
    ~percussaoAtonal[\buses] = IdentityDictionary.new;
    ~percussaoAtonal[\ccVals].keysValuesDo { |k, v|
        ~percussaoAtonal[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~percussaoAtonal[\masterBus] = Bus.audio(s, 2);
    ~percussaoAtonal[\synthGroup] = Group.new(s);
    ~percussaoAtonal[\fxGroup] = Group.after(~percussaoAtonal[\synthGroup]);
    ~percussaoAtonal[\notes] = Array.fill(2, { Array.newClear(128) });
    ~percussaoAtonal[\views] = IdentityDictionary.new;
    ~percussaoAtonal[\readouts] = IdentityDictionary.new;

    SynthDef(\percussaoAtonalPele, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=5200, hpf=90, pan=0.0|
        var env, exc, skin, grit, sig;
        env = EnvGen.kr(Env.adsr(0.001, 0.16, 0.18, 0.22), gate, doneAction: 2);
        exc = PinkNoise.ar * EnvGen.kr(Env.perc(0.001, 0.055));
        skin = Pluck.ar(exc, Impulse.ar(0), 0.08, (freq * 1.013).reciprocal.clip(0.0001, 0.08), 3.2, 0.32);
        grit = Resonz.ar(exc, (freq * [2.173, 3.731]).clip(40, 18000), 0.22).sum * 1.8;
        sig = ((skin * 1.4) + grit).tanh / 2.sqrt;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.8);
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        sig = Pan2.ar(sig * 0.72, pan);
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\percussaoAtonalMetal, { |out=0, freq=220, gate=1, vel=0.7, vol=0.32, lpf=6800, hpf=300, pan=0.0|
        var env, exc, metal, click, sig;
        env = EnvGen.kr(Env.adsr(0.001, 0.24, 0.12, 0.35), gate, doneAction: 2);
        exc = LPF.ar(WhiteNoise.ar, 9000) * EnvGen.kr(Env.perc(0.0005, 0.025));
        metal = DynKlank.ar(`[
            [freq, freq * 1.417, freq * 2.319, freq * 3.871, freq * 5.113],
            [1.0, 0.72, 0.5, 0.32, 0.18],
            [0.75, 0.58, 0.42, 0.29, 0.18]
        ], exc);
        click = Ringz.ar(exc, (freq * 7.117).clip(40, 18000), 0.045) * 2.0;
        sig = ((metal * 3.4) + click).tanh;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7);
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.5.clip(0.05, 1.0));
        sig = Pan2.ar(sig * 0.58, pan + LFNoise0.kr(9).range(-0.06, 0.06));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\percussaoAtonalMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=1.8|
        var sig, wet, echoes;
        sig = In.ar(inBus, 2);
        echoes = CombC.ar(sig, 0.7, [0.173, 0.229], fxDecay.clip(0.1, 5.0));
        wet = FreeVerb2.ar(echoes[0], echoes[1], 0.72, 0.78, 0.32);
        sig = (sig * (1 - fxMix)) + (wet * fxMix * 0.8);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~percussaoAtonal[\masterFx] = Synth.tail(~percussaoAtonal[\fxGroup], \percussaoAtonalMasterFx, [
        \inBus, ~percussaoAtonal[\masterBus].index, \out, 0,
        \fxMix, ~percussaoAtonal[\buses][\fxMix].asMap,
        \fxDecay, ~percussaoAtonal[\buses][\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\percussaoAtonalNoteOn, { |vel, num, chan, src|
        var zone, amp;
        amp = vel.max(1) / 127;
        zone = if((num >= ~percussaoAtonal[\ccVals][\min1]) and: { num <= ~percussaoAtonal[\ccVals][\max1] }) { 0 } { -1 };
        if(zone < 0 and: { (num >= ~percussaoAtonal[\ccVals][\min2]) and: { num <= ~percussaoAtonal[\ccVals][\max2] } }) { zone = 1 };
        if(zone >= 0) {
            if(~percussaoAtonal[\notes][zone][num].notNil) { ~percussaoAtonal[\notes][zone][num].set(\gate, 0) };
            ~percussaoAtonal[\notes][zone][num] = Synth(
                [\percussaoAtonalPele, \percussaoAtonalMetal][zone],
                [\out, ~percussaoAtonal[\masterBus].index, \freq, num.midicps, \vel, amp,
                    \vol, ~percussaoAtonal[\buses][[\vol1, \vol2][zone]].asMap,
                    \lpf, ~percussaoAtonal[\buses][[\lpf1, \lpf2][zone]].asMap,
                    \hpf, ~percussaoAtonal[\buses][[\hpf1, \hpf2][zone]].asMap,
                    \pan, ~percussaoAtonal[\buses][[\pan1, \pan2][zone]].asMap],
                ~percussaoAtonal[\synthGroup]
            );
        };
    }, srcID: uid);

    MIDIdef.noteOff(\percussaoAtonalNoteOff, { |vel, num, chan, src|
        2.do { |zone|
            if(~percussaoAtonal[\notes][zone][num].notNil) {
                ~percussaoAtonal[\notes][zone][num].set(\gate, 0);
                ~percussaoAtonal[\notes][zone][num] = nil;
            };
        };
    }, srcID: uid);

    MIDIdef.cc(\percussaoAtonalCC, { |val, ccNum|
        var k, v, spec;
        k = ~percussaoAtonal[\cc].findKeyForValue(ccNum);
        if(k.notNil) {
            spec = case
                { k.asString.beginsWith("vol") } { [0, 0.8] }
                { k.asString.beginsWith("lpf") } { [120, 14000, \exp] }
                { k.asString.beginsWith("hpf") } { [30, 5000, \exp] }
                { k.asString.beginsWith("pan") } { [-1, 1] }
                { k == \fxMix } { [0, 1] }
                { [0.2, 4.0, \exp] };
            v = if(spec[2] == \exp) { val.linexp(0, 127, spec[0], spec[1]) } { val.linlin(0, 127, spec[0], spec[1]) };
            ~percussaoAtonal[\ccVals][k] = v;
            ~percussaoAtonal[\buses][k].set(v);
            defer {
                if(~percussaoAtonal[\views][k].notNil) {
                    ~percussaoAtonal[\views][k].value_(v);
                    ~percussaoAtonal[\readouts][k].string_(v.round(0.01).asString);
                };
            };
        };
    }, srcID: uid);

    ~percussaoAtonal[\openGui] = {
        defer {
            var win, pages, pageLabel, pageIndex = 0, showPage;
            var specs = [
                [[\vol1, "Pele Vol / CC7", 0, 0.8], [\lpf1, "Pele LPF / CC74", 120, 14000], [\hpf1, "Pele HPF / CC75", 30, 5000], [\pan1, "Pele Pan / CC10", -1, 1], [\min1, "Pele Min MIDI", 0, 127], [\max1, "Pele Max MIDI", 0, 127]],
                [[\vol2, "Metal Vol / CC20", 0, 0.8], [\lpf2, "Metal LPF / CC21", 120, 14000], [\hpf2, "Metal HPF / CC22", 30, 5000], [\pan2, "Metal Pan / CC23", -1, 1], [\min2, "Metal Min MIDI", 0, 127], [\max2, "Metal Max MIDI", 0, 127]],
                [[\fxMix, "Eco Mix / CC91", 0, 1], [\fxDecay, "Eco Decay / CC92", 0.2, 4.0]]
            ];
            win = Window("Percussao Atonal - golpes sem altura fixa", Rect(120, 120, 650, 390));
            win.background = Color.fromHexString("#1A1A24");
            ~percussaoAtonal[\mainWin] = win;
            pageLabel = StaticText().stringColor_(Color.fromHexString("#E8C98A")).align_(\center);
            pages = specs.collect { |pageSpecs, pageNum|
                var view;
                view = CompositeView().background_(Color.fromHexString("#22222E"));
                view.layout_(VLayout(
                    *(pageSpecs.collect { |sp|
                        var k, title, lo, hi, readout, slider;
                        k = sp[0]; title = sp[1]; lo = sp[2]; hi = sp[3];
                        readout = StaticText().stringColor_(Color.white).fixedWidth_(70);
                        slider = Slider().orientation_(\horizontal).background_(Color.fromHexString("#353548"));
                        ~percussaoAtonal[\views][k] = slider;
                        ~percussaoAtonal[\readouts][k] = readout;
                        slider.value_(~percussaoAtonal[\ccVals][k]);
                        readout.string_(~percussaoAtonal[\ccVals][k].round(0.01).asString);
                        slider.action_({ |sl|
                            var v = sl.value.clip(lo, hi);
                            if(k.asString.beginsWith("min") or: { k.asString.beginsWith("max") }) { v = v.round(1) };
                            ~percussaoAtonal[\ccVals][k] = v;
                            ~percussaoAtonal[\buses][k].set(v);
                            readout.string_(v.round(0.01).asString);
                        });
                        HLayout(StaticText().string_(title).stringColor_(Color.white).fixedWidth_(180), slider, readout)
                    })
                ));
                view
            };
            showPage = { |idx|
                pageIndex = idx.wrap(0, pages.size - 1);
                pages.do { |pg, i| pg.visible_(i == pageIndex) };
                pageLabel.string_(["1 / 3  PELE - zona grave", "2 / 3  METAL - zona aguda", "3 / 3  ESPACO - ecos difusos"][pageIndex]);
            };
            win.layout_(VLayout(
                StaticText().string_("MIDI polifonico: pele nas notas graves, metal nas agudas").stringColor_(Color.white),
                pageLabel,
                HLayout(*pages),
                HLayout(
                    Button().states_([["< Anterior", Color.white, Color.gray(0.22)]]).action_({ showPage.(pageIndex - 1) }),
                    Button().states_([["Proxima >", Color.white, Color.gray(0.22)]]).action_({ showPage.(pageIndex + 1) })
                )
            ));
            showPage.(0);
            win.front;
        };
    };
    ~percussaoAtonal[\openGui].value;
});
)

/// APPEND 22 [openrouter:openai/gpt-6.1-sol] Grandes acordes expansivos. (...)
(
Ndef(\acordesHorizonte).fadeTime = 5;
Ndef(\acordesHorizonte, { |freq=130.81, amp=0.2, pan=0, cutoff=3200, rq=0.65, atk=1.8, rel=8, third=1.25, seventh=1.875, t_trig=1|
    var env, notes, voices, sig, sweep;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
    notes = freq * [1, third, 1.5, seventh, 2.25];
    voices = notes.collect({ |note, i|
        var tone;
        tone = Mix(Saw.ar(note * [0.997, 1, 1.003])) / 3.sqrt;
        tone = tone + (SinOsc.ar(note * 0.5) * 0.3);
        tone;
    });
    sig = Splay.ar(voices, 0.95, 1, pan);
    sweep = cutoff * (0.45 + (env * 0.8));
    sig = RLPF.ar(sig, sweep.clip(20, 18000), rq.clip(0.05, 1));
    sig = HPF.ar(sig, 55);
    sig = (sig + DelayC.ar(sig, 0.05,
        SinOsc.kr([0.11, 0.14], [0, 2]).range(0.012, 0.025)
    ) * 0.35) / 1.35;
    Limiter.ar(LeakDC.ar(sig * env * amp), 0.78, 0.01);
}).play;

Pbindef(\acordesHorizonteSeq,
    \dur, 8,
    \freq, Pseq([130.8128, 110, 87.3071, 97.9989], inf),
    \third, Pseq([1.25, 1.2, 1.25, 1.25], inf),
    \seventh, Pseq([1.875, 1.7818, 1.875, 1.7818], inf),
    \cutoff, Pseq([3200, 2600, 3800, 4400], inf),
    \atk, 1.8,
    \rel, 8,
    \amp, 0.2,
    \t_trig, 1
);
Ndef(\acordesHorizonte)[1] = \set -> Pbindef(\acordesHorizonteSeq);

Ndef(\acordesHorizonte)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.88, 0.48);
};
Ndef(\acordesHorizonte).set(\wet10, 0.35);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\acordesHorizonte).set(\amp, 0.03);

/// APPEND 23 [openrouter:openai/gpt-6.1-sol] Em geral, as sonoridades de (...)
(
Ndef(\ornamentosExtensos).fadeTime = 4;
Ndef(\ornamentosExtensos, { |freq=698.46, amp=0.18, pan=0, cutoff=4200, rq=0.65, atk=0.06, rel=1.8, t_trig=1|
    var env, vibrato, sig;
    env = EnvGen.kr(Env.perc(atk, rel, curve: -4), t_trig, doneAction: 0);
    vibrato = SinOsc.kr(4.7, 0, 0.002, 1);
    sig = (
        SinOsc.ar(freq * vibrato)
        + (LFTri.ar(freq * vibrato * 1.002) * 0.55)
        + (SinOsc.ar(freq * 2, 0, 0.2))
    ) / 3.sqrt;
    sig = RLPF.ar(sig, cutoff.clip(20, 18000), rq.clip(0.05, 1));
    sig = Pan2.ar(sig * env * amp, pan);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

// F e A prolongam a harmonia de C como 11a e 13a,
// entre notas de passagem da triade e da setima.
Ndef(\ornamentosExtensos)[1] = \set -> Pbindef(\ornamentosExtensosSeq,
    \dur, Pseq([0.5, 0.5, 2, 1, 0.5, 0.5, 2, 1], inf),
    \freq, Pseq([64, 67, 77, 76, 71, 74, 81, 79].midicps, inf),
    \atk, Pseq([0.04, 0.04, 0.18, 0.08, 0.04, 0.04, 0.22, 0.08], inf),
    \rel, Pseq([0.7, 0.8, 2.8, 1.4, 0.7, 0.8, 3.2, 1.6], inf),
    \amp, 0.2,
    \cutoff, Pwhite(3200, 4800),
    \pan, Pwhite(-0.35, 0.35),
    \t_trig, 1
);

Ndef(\ornamentosExtensos)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.45, 0.78, 0.45)
};
Ndef(\ornamentosExtensos).set(\wet10, 0.35);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\ornamentosExtensos).set(\amp, 0.03);

/// APPEND 24 [openrouter:openai/gpt-6.1-sol] Chuva forte. (...)
(
Ndef(\chuvaForte).fadeTime = 5;
Ndef(\chuvaForte, { |freq=1700, amp=0.22, pan=0, cutoff=11000, rq=0.5, atk=1.8, rel=9, t_trig=1, density=180|
	var env, wind, rain, drops, splash, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
	wind = LFNoise1.kr(0.23).range(0.65, 1.25);
	rain = HPF.ar(WhiteNoise.ar(1 ! 2), 450);
	rain = LPF.ar(rain, (cutoff * wind).clip(20, 18000));
	rain = rain * LFNoise2.kr(3 ! 2).range(0.75, 1.15);
	drops = Dust2.ar(density ! 2);
	splash = BPF.ar(
		drops,
		(freq * [1, 1.63]).clip(20, 18000),
		rq.clip(0.05, 1)
	) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
	splash = splash + (HPF.ar(drops, 3800) * 0.5);
	sig = ((rain * 1.8) + (splash * 3)).tanh;
	sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1, 1)) } { Pan2.ar(sig, pan.clip(-1, 1)) };
	sig = sig * env * amp;
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\chuvaForteSeq,
	\dur, Pwhite(6.0, 8.0, inf),
	\freq, Pwhite(1200, 2400, inf),
	\cutoff, Pwhite(8500, 13000, inf),
	\density, Pwhite(140, 260, inf),
	\rq, 0.5,
	\atk, Pwhite(1.4, 2.4, inf),
	\rel, 10,
	\amp, 0.22,
	\pan, Pwhite(-0.15, 0.15, inf),
	\t_trig, 1
);
Ndef(\chuvaForte)[1] = \set -> Pbindef(\chuvaForteSeq);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\chuvaForte).set(\amp, 0.03);

/// APPEND 25 [openrouter:openai/gpt-6.1-sol] Trovões. (...)
(
Ndef(\trovoesDistantes).fadeTime = 3;
Ndef(\trovoesDistantes, { |freq=48, amp=0.22, pan=0, cutoff=1100, rq=0.5, atk=0.025, rel=8, t_trig=1|
    var env, impact, rumble, debris, boom, motion, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
    impact = EnvGen.kr(Env.perc(0.002, 0.18), t_trig, doneAction: 0);
    motion = LFNoise2.kr(3.7).range(0.55, 1.35);

    rumble = LPF.ar(
        BrownNoise.ar,
        (cutoff * motion * 0.4).clip(20, 18000)
    );
    rumble = (rumble * 3).tanh;

    debris = BPF.ar(
        WhiteNoise.ar,
        (cutoff * motion).clip(20, 18000),
        rq.clip(0.05, 1)
    ) * (1 / rq.clip(0.05, 1).sqrt).clip(1, 6);
    debris = (debris * 2).tanh;

    boom = SinOsc.ar((freq * (1 + (impact * 1.8))).clip(20, 18000));
    sig = (rumble + (debris * 0.65) + (boom * 0.45)) / 3.sqrt;
    sig = sig + (HPF.ar(WhiteNoise.ar, 700) * impact * 0.65);
    sig = HPF.ar(sig, 25);
    sig = Pan2.ar(sig * env * amp, pan);
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\trovoesDistantesSeq,
    \dur, Pwhite(9.0, 18.0, inf),
    \freq, Pwhite(34.0, 58.0, inf),
    \cutoff, Pwhite(450.0, 1800.0, inf),
    \rq, Pwhite(0.35, 0.8, inf),
    \atk, Pwhite(0.008, 0.09, inf),
    \rel, Pwhite(5.5, 10.0, inf),
    \amp, Pwhite(0.18, 0.24, inf),
    \pan, Pwhite(-0.65, 0.65, inf),
    \t_trig, 1
);
Ndef(\trovoesDistantes)[1] = \set -> Pbindef(\trovoesDistantesSeq);

Ndef(\trovoesDistantes)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.94, 0.65)
};
Ndef(\trovoesDistantes).set(\wet10, 0.32);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\trovoesDistantes).set(\amp, 0.03);

/// APPEND 26 [openrouter:openai/gpt-6.1-sol] Trovões próximos e violentos. (...)
(
Pbindef(\trovoesDistantesSeq,
	\dur, Pwrand([2.5, 4, 6, 9], [0.15, 0.3, 0.35, 0.2], inf),
	\freq, Pwhite(35.0, 65.0, inf),
	\cutoff, Pexprand(3800, 8500, inf),
	\rq, 0.65,
	\atk, 0.002,
	\rel, Pwhite(4.5, 7.5, inf),
	\amp, Pwhite(0.28, 0.34, inf),
	\pan, Pwhite(-0.35, 0.35, inf),
	\t_trig, 1
);
Ndef(\trovoesDistantes).xset(\wet10, 0.12);
)

/// APPEND 27 [openrouter:openai/gpt-6.1-sol] Tudo mais rápido. (...)
(
Pbindef(\acordesHorizonteSeq, \stretch, 0.6);
Pbindef(\chuvaForteSeq, \stretch, 0.6);
Pbindef(\fantasiaLeveSeq, \stretch, 0.6);
Pbindef(\ornamentosExtensosSeq, \stretch, 0.6);
Pbindef(\trovoesDistantesSeq, \stretch, 0.6);
)

/// APPEND 28 [openrouter:openai/gpt-6.1-sol] Obrigado. (...)
(
Pbindef(\acordesHorizonteSeq).stop;
Pbindef(\chuvaForteSeq).stop;
Pbindef(\fantasiaLeveSeq).stop;
Pbindef(\ornamentosExtensosSeq).stop;
Pbindef(\trovoesDistantesSeq).stop;

Ndef(\acordesHorizonte).clear(6);
Ndef(\chuvaForte).clear(6);
Ndef(\fantasiaLeve).clear(6);
Ndef(\ornamentosExtensos).clear(6);
Ndef(\trovoesDistantes).clear(6);
)

/// APPEND 29 [failsafe] MODE: append (...)
// [FAILSAFE APPLIED]
(
// --- ADD_INSTRUMENT: Sala Fechada (5 Horas) ---
// Formal archetype: Settling (c) - an isolated, rhythmic ticking and muffled chamber resonance; the sound of an inaccessible interior
Ndef(\sala5, { |freq=330, amp=0.25, pan=0.2, t_trig=0, roomCut=650, damping=0.08|
	var trig, env, tick, woodRes, chamber, sig;

	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.002, 0.12);

	// Impulso seco de relógio / batimento na porta fechada
	tick = WhiteNoise.ar * Decay.ar(trig, 0.008);
	tick = HPF.ar(tick, 1200) * 1.8;

	// Ressonância modal de madeira/caixa confinada
	woodRes = DynKlank.ar(
		`[
			freq * [1, 2.14, 3.42, 5.12],
			[0.8, 0.4, 0.25, 0.1],
			[damping, damping * 0.7, damping * 0.5, damping * 0.3]
		],
		tick + (Impulse.ar(0) * env)
	);

	// Espaço abafado: reflexão através de anteparo/parede
	chamber = LPF.ar(woodRes + (SinOsc.ar(freq * 0.5) * env * 0.4), roomCut);
	sig = LeakDC.ar(chamber * 2.0);

	sig = Pan2.ar(sig * amp, pan);
	sig;
}).play;

Pbindef(\sala5Seq,
	// Ciclo de 5 batimentos com compasso assimétrico (o tempo das 5)
	\dur, Pseq([0.25, 0.25, 0.25, 0.25, 0.5], inf),
	\midinote, Pseq([
		69, 57, 57, 57, 60, // A4 com quatro batimentos abafados
		69, 57, 57, 57, 64  // Variação de quinto pulso
	], inf),
	\t_trig, 1,
	\roomCut, Pseq([450, 520, 480, 500, 780], inf),
	\damping, Pseq([0.06, 0.05, 0.05, 0.05, 0.14], inf),
	\amp, Pseq([0.32, 0.18, 0.16, 0.19, 0.28], inf),
	\pan, Pseq([0.35, 0.2, 0.25, 0.15, 0.4], inf)
);

Ndef(\sala5)[1] = \set -> Pbindef(\sala5Seq);

// Pbindef(\sala5Seq).stop; Ndef(\sala5).fadeTime = 2; Ndef(\sala5).clear(2); // Rollback: remove this instrument
)

/// APPEND 30 [openrouter:openai/gpt-6.1-sol] Minha incerteza e meu senso (...)
(
Ndef(\palavrasAlheias).fadeTime = 5;
Ndef(\palavrasAlheias, { |freq=164.81, cutoff=1800, amp=0.2, pan=0, rq=0.5, atk=0.4, rel=5, t_trig=1, hesitacao=0.5|
    var env, breath, steady, uncertain, sig;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -3), t_trig, doneAction: 0);
    breath = LFNoise1.kr(0.7).range(0.995, 1.005);

    // O dever sustenta; a palavra emprestada hesita.
    steady = SinOsc.ar(freq);
    uncertain = SinOsc.ar(
        freq * 1.006 * breath,
        SinOsc.ar(freq * 1.497) * hesitacao * 1.8
    );
    sig = (steady + uncertain) / 2.sqrt;
    sig = RLPF.ar(
        sig,
        (cutoff * LFNoise1.kr(0.18).range(0.75, 1.15)).clip(20, 18000),
        rq.clip(0.05, 1)
    );
    sig = Pan2.ar(
        sig * env * amp,
        (pan + (SinOsc.kr(0.09) * 0.12)).clip(-1, 1)
    );
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\palavrasAlheiasSeq,
    \dur, Pseq([3, 1.5, 4.5, 2, 5, 4], inf),
    \freq, Pseq([52, 59, 58, 55, 54, 52].midicps, inf),
    \cutoff, Pseq([1800, 2300, 1100, 1600, 1300, 1900], inf),
    \rq, 0.5,
    \hesitacao, Pseq([0.2, 0.7, 1.1, 0.45, 0.9, 0.3], inf),
    \atk, Pseq([0.4, 0.08, 0.8, 0.25, 1.1, 0.5], inf),
    \rel, Pseq([4, 2.5, 5.5, 3.5, 6, 5], inf),
    \amp, 0.2,
    \pan, Pseq([-0.25, 0.2, -0.1, 0.3, 0, -0.2], inf),
    \t_trig, 1
);
Ndef(\palavrasAlheias)[1] = \set -> Pbindef(\palavrasAlheiasSeq);

Ndef(\palavrasAlheias)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.78, 0.55)
};
Ndef(\palavrasAlheias).set(\wet10, 0.3);
)

// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---
//Ndef(\palavrasAlheias).set(\amp, 0.03);

/// DESIGN 31 [openrouter:moonshotai/kimi-k3.1-pro] Orgão. (...)
(
~orgaoVivo = Event.new;
~orgaoVivo[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~orgaoVivo[\inDevice] = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~orgaoVivo[\uid] = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        ~orgaoVivo[\inDevice] = MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid };
    };
    if(~orgaoVivo[\inDevice].isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~orgaoVivo[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~orgaoVivo[\inDevice].isNil) {
        ~orgaoVivo[\inDevice] = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~orgaoVivo[\inDevice].isNil) {
        ~orgaoVivo[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~orgaoVivo[\inDevice].isNil and: { MIDIClient.sources.notEmpty }) {
        ~orgaoVivo[\inDevice] = MIDIClient.sources.first;
    };
    if(~orgaoVivo[\inDevice].notNil) {
        try { MIDIIn.connect(0, ~orgaoVivo[\inDevice]); } { MIDIIn.connectAll; };
        ~orgaoVivo[\uid] = ~orgaoVivo[\inDevice].uid;
    } {
        MIDIIn.connectAll;
        ~orgaoVivo[\uid] = nil;
    };
};
s.waitForBoot({
    ~orgaoVivo[\ccVals] = (
        vol1: 0.35, lpf1: 5200, hpf1: 55, pan1: -0.18, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 6500, hpf2: 35, pan2: 0.18, min2: 36, max2: 96,
        fxMix: 0.28, fxDecay: 2.8
    );
    ~orgaoVivo[\buses] = IdentityDictionary.new;
    ~orgaoVivo[\ccVals].keysValuesDo { |k, v| ~orgaoVivo[\buses][k] = Bus.control(s, 1).set(v); };
    ~orgaoVivo[\masterBus] = Bus.audio(s, 2);
    ~orgaoVivo[\synthGroup] = Group.new(s);
    ~orgaoVivo[\fxGroup] = Group.after(~orgaoVivo[\synthGroup]);
    ~orgaoVivo[\notes] = Array.fill(2, { Array.newClear(128) });

    SynthDef(\orgaoVivoFarfisa, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=5200, hpf=55, pan=0|
        var env, vib, reeds, sig;
        env = EnvGen.kr(Env.adsr(0.008, 0.08, 0.88, 0.22), gate, doneAction: 2);
        vib = SinOsc.kr(6.2, 0, 2.4) + LFNoise2.kr(0.7, 0.35);
        reeds = Pulse.ar((freq + vib) * [0.5, 1, 2, 4], [0.5, 0.12, 0.5, 0.25], [0.42, 0.72, 0.30, 0.13]).sum;
        sig = RLPF.ar(reeds / 1.57.sqrt, lpf.clip(40, 18000), 0.48);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7);
        sig = (sig * 1.15).tanh * 0.5;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    SynthDef(\orgaoVivoTubos, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=6500, hpf=35, pan=0|
        var env, pipes, chiff, sig;
        env = EnvGen.kr(Env.adsr(0.045, 0.16, 0.9, 0.75), gate, doneAction: 2);
        pipes = SinOsc.ar(freq * [0.5, 1, 2, 3, 4, 8], 0, [0.45, 0.70, 0.30, 0.16, 0.12, 0.06]).sum;
        chiff = BPF.ar(PinkNoise.ar, (freq * 4).clip(80, 12000), 0.35, 0.10) * EnvGen.kr(Env.perc(0.002, 0.09), gate);
        sig = ((pipes / 1.79) + chiff) * 0.58;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.62);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.75).tanh * 0.5;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    SynthDef(\orgaoVivoMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=2.8|
        var dry, wet, sig;
        dry = In.ar(inBus, 2);
        wet = FreeVerb2.ar(dry[0], dry[1], 1.0, 0.88, 0.30);
        wet = AllpassC.ar(wet, 0.16, [0.071, 0.093], fxDecay.clip(0.05, 6.0));
        sig = XFade2.ar(dry, wet, fxMix.clip(0, 1) * 2 - 1);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;
    s.sync;

    ~orgaoVivo[\masterFx] = Synth.tail(~orgaoVivo[\fxGroup], \orgaoVivoMasterFx, [
        \inBus, ~orgaoVivo[\masterBus].index, \out, 0,
        \fxMix, ~orgaoVivo[\buses][\fxMix].asMap,
        \fxDecay, ~orgaoVivo[\buses][\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\orgaoVivoNoteOn, { |vel, num, chan, src|
        var defs, ranges;
        defs = [\orgaoVivoFarfisa, \orgaoVivoTubos];
        ranges = [[\min1, \max1], [\min2, \max2]];
        2.do { |z|
            var lo, hi, old, args;
            lo = ~orgaoVivo[\ccVals][ranges[z][0]];
            hi = ~orgaoVivo[\ccVals][ranges[z][1]];
            if(num >= lo and: { num <= hi }) {
                old = ~orgaoVivo[\notes][z][num];
                if(old.notNil) { old.set(\gate, 0); };
                args = [
                    \out, ~orgaoVivo[\masterBus].index, \freq, num.midicps,
                    \vel, vel / 127,
                    \vol, ~orgaoVivo[\buses][("vol" ++ (z + 1)).asSymbol].asMap,
                    \lpf, ~orgaoVivo[\buses][("lpf" ++ (z + 1)).asSymbol].asMap,
                    \hpf, ~orgaoVivo[\buses][("hpf" ++ (z + 1)).asSymbol].asMap,
                    \pan, ~orgaoVivo[\buses][("pan" ++ (z + 1)).asSymbol].asMap
                ];
                ~orgaoVivo[\notes][z][num] = Synth(defs[z], args, ~orgaoVivo[\synthGroup]);
            };
        };
    }, srcID: ~orgaoVivo[\uid]);

    MIDIdef.noteOff(\orgaoVivoNoteOff, { |vel, num, chan, src|
        2.do { |z|
            var note;
            note = ~orgaoVivo[\notes][z][num];
            if(note.notNil) {
                note.set(\gate, 0);
                ~orgaoVivo[\notes][z][num] = nil;
            };
        };
    }, srcID: ~orgaoVivo[\uid]);

    MIDIdef.cc(\orgaoVivoCC, { |val, ccNum|
        ~orgaoVivo[\cc].keysValuesDo { |key, num|
            var mapped;
            if(num == ccNum) {
                mapped = case
                    { key.asString.beginsWith("vol") } { val / 127 * 0.8 }
                    { key.asString.beginsWith("lpf") } { val.linexp(0, 127, 120, 16000) }
                    { key.asString.beginsWith("hpf") } { val.linexp(0, 127, 25, 2400) }
                    { key.asString.beginsWith("pan") } { val.linlin(0, 127, -1, 1) }
                    { key == \fxMix } { val / 127 }
                    { val.linexp(0, 127, 0.2, 6.0) };
                ~orgaoVivo[\ccVals][key] = mapped;
                ~orgaoVivo[\buses][key].set(mapped);
            };
        };
    }, srcID: ~orgaoVivo[\uid]);

    ~orgaoVivo[\openGui] = {
        defer {
            var win, header, title, prev, next, pageLabel, body, pages, specs, pageViews, currentPage, showPage;
            var bg = Color.fromHexString("#1A1A24");
            var fg = Color.fromHexString("#E8DFC8");
            win = Window("Orgao Vivo - Farfisa e Tubos", Rect(100, 100, 680, 410)).background_(bg);
            ~orgaoVivo[\mainWin] = win;
            title = StaticText().string_("ORGAO VIVO  |  MIDI polifonico, duas zonas sobrepostas").stringColor_(fg);
            prev = Button().states_([["<"]]);
            next = Button().states_([[">"]]);
            pageLabel = StaticText().stringColor_(fg).align_(\center);
            header = HLayout(prev, title, pageLabel, next);
            body = CompositeView().background_(bg);
            pages = ["Zone 1 - Farfisa", "Zone 2 - Tubos", "Master FX"];
            specs = [
                [
                    [\vol1, "Volume / CC 7", 0.0, 0.8], [\lpf1, "Brilho / CC 74", 120, 16000],
                    [\hpf1, "Corpo / CC 75", 25, 2400], [\pan1, "Pan / CC 10", -1, 1],
                    [\min1, "Nota minima", 0, 127], [\max1, "Nota maxima", 0, 127]
                ],
                [
                    [\vol2, "Volume / CC 20", 0.0, 0.8], [\lpf2, "Brilho / CC 21", 120, 16000],
                    [\hpf2, "Corpo / CC 22", 25, 2400], [\pan2, "Pan / CC 23", -1, 1],
                    [\min2, "Nota minima", 0, 127], [\max2, "Nota maxima", 0, 127]
                ],
                [[\fxMix, "Nave reverb / CC 91", 0.0, 1.0], [\fxDecay, "Cauda / CC 92", 0.2, 6.0]]
            ];
            pageViews = specs.collect { |pageSpecs, pageIdx|
                var view;
                view = CompositeView(body, body.bounds).background_(bg);
                view.layout_(VLayout(*pageSpecs.collect { |spec|
                    var key, name, lo, hi, slider, valueText, raw;
                    key = spec[0]; name = spec[1]; lo = spec[2]; hi = spec[3];
                    raw = ~orgaoVivo[\ccVals][key];
                    valueText = StaticText().string_(raw.round(0.01).asString).stringColor_(fg).minWidth_(70);
                    slider = Slider().orientation_(\horizontal).value_(raw.linlin(lo, hi, 0, 1));
                    slider.action = { |sl|
                        var value;
                        value = sl.value.linlin(0, 1, lo, hi);
                        if(key.asString.beginsWith("min") or: { key.asString.beginsWith("max") }) {
                            value = value.round(1).asInteger;
                        };
                        ~orgaoVivo[\ccVals][key] = value;
                        ~orgaoVivo[\buses][key].set(value);
                        valueText.string_(value.round(0.01).asString);
                    };
                    HLayout(StaticText().string_(name).stringColor_(fg).minWidth_(170), slider, valueText)
                }));
                view.visible_(pageIdx == 0);
                view
            };
            currentPage = 0;
            showPage = { |idx|
                currentPage = idx.wrap(0, pageViews.size - 1);
                pageViews.do { |view, i| view.visible_(i == currentPage); };
                pageLabel.string_(pages[currentPage]);
            };
            prev.action = { showPage.value(currentPage - 1); };
            next.action = { showPage.value(currentPage + 1); };
            win.layout_(VLayout(header, body));
            win.onClose = { ~orgaoVivo[\mainWin] = nil; };
            showPage.value(0);
            win.front;
        };
    };
    ~orgaoVivo[\openGui].value;
});
)

History.end;
History.saveStory("C:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/sc-files/session-recordings/2026-12-04_16-49-10.scd");
