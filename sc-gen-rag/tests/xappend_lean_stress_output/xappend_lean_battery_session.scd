// X-Append Lean Prompt 20-Round Stress Test Session


// === Round 01 [GENERATE] Frag #115 (poema) ===
(
Ndef(\quimeraLodo).fadeTime = 5;
Ndef(\quimeraLodo, { |freq=43, amp=0.16, pan=0, t_trig=0, cutoff=190, drift=0.08|
	var trig, env, sway, body, grit, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.08, 3.2);
	sway = SinOsc.kr(drift).range(0.94, 1.06);
	body = SinOsc.ar(freq * sway) + (SinOsc.ar(freq * 2.01 * sway) * 0.42);
	grit = LPF.ar(BrownNoise.ar(0.12), cutoff * 1.8);
	sig = MoogFF.ar(body + grit, (cutoff * sway).clip(90, 480), 1.4);
	sig = LeakDC.ar(sig).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;
Ndef(\quimeraLodo)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.78, 0.28)
};
Ndef(\quimeraLodo).set(\wet10, 0.24);

Pbindef(\quimeraLodoSeq,
	\dur, Pseq([2.5, 1.5, 3, 2], inf),
	\freq, Pseq([43, 38, 41, 35], inf),
	\cutoff, Pseq([170, 230, 155, 205], inf),
	\drift, Pwhite(0.06, 0.12, inf),
	\amp, 0.16,
	\pan, Pwhite(-0.12, 0.12, inf),
	\t_trig, 1
);
Ndef(\quimeraLodo).quant = 1;
Ndef(\quimeraLodo)[1] = \set -> Pbindef(\quimeraLodoSeq);

Ndef(\panteraIngrata).fadeTime = 3;
Ndef(\panteraIngrata, { |freq=155, amp=0.12, pan=0, t_trig=0, bite=0.7, decay=0.42|
	var trig, env, pulse, growl, snap, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.003, decay.clip(0.08, 1.2));
	pulse = Pulse.ar(freq * [0.985, 1.015], 0.38).sum * 0.22;
	growl = SinOsc.ar(freq + (SinOsc.ar(freq * 1.47) * freq * bite * env));
	snap = BPF.ar(WhiteNoise.ar(0.2), (freq * 8).clip(700, 3200), 0.3) * 1.6;
	sig = LeakDC.ar((growl * 0.55) + pulse + (snap * env)).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;
Ndef(\panteraIngrata)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.62, 0.22)
};
Ndef(\panteraIngrata).set(\wet10, 0.16);

Pbindef(\panteraIngrataSeq,
	\dur, Pwrand([0.25, 0.5, 0.75, 1.25], [0.34, 0.34, 0.22, 0.1], inf),
	\freq, Pseq([155, 174, 130, 196, 146, 116], inf),
	\bite, Pwhite(0.35, 0.85, inf),
	\decay, Pwhite(0.22, 0.58, inf),
	\amp, Pwhite(0.075, 0.12, inf),
	\pan, Pwhite(-0.65, 0.65, inf),
	\t_trig, 1
);
Ndef(\panteraIngrata).quant = 1;
Ndef(\panteraIngrata)[1] = \set -> Pbindef(\panteraIngrataSeq);

Ndef(\fosforoEscarro).fadeTime = 2;
Ndef(\fosforoEscarro, { |freq=2400, amp=0.075, pan=0, t_trig=0, decay=0.24, tone=0.4|
	var trig, env, flame, ember, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.002, decay.clip(0.06, 0.8));
	flame = BPF.ar(WhiteNoise.ar(0.28), freq, 0.22) * 5.5;
	ember = SinOsc.ar(freq * 0.5 + (SinOsc.kr(0.7).range(0, 30))) * tone;
	sig = LeakDC.ar((flame + ember) * env).tanh;
	Pan2.ar(sig * amp, pan);
}).play;
Ndef(\fosforoEscarro)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.72, 0.3)
};
Ndef(\fosforoEscarro).set(\wet10, 0.28);

Pbindef(\fosforoEscarroSeq,
	\dur, Pseq([0.5, 1.5, 0.25, 2, 0.75, 1.25], inf),
	\freq, Pexprand(1100, 3800, inf),
	\decay, Pwhite(0.12, 0.38, inf),
	\tone, Pwhite(0.15, 0.55, inf),
	\amp, Pwhite(0.045, 0.075, inf),
	\pan, Pwhite(-0.85, 0.85, inf),
	\t_trig, 1
);
Ndef(\fosforoEscarro).quant = 1;
Ndef(\fosforoEscarro)[1] = \set -> Pbindef(\fosforoEscarroSeq);
)

// Ndef(\quimeraLodo).xset(\cutoff, 320); // Bring the mud forward | Revert: Ndef(\quimeraLodo).xset(\cutoff, 190);
// Pbindef(\panteraIngrataSeq, \dur, 0.25); // Tighten the stalking pulse | Revert: Pbindef(\panteraIngrataSeq, \dur, Pwrand([0.25, 0.5, 0.75, 1.25], [0.34, 0.34, 0.22, 0.1], inf));
// Pbindef(\quimeraLodoSeq).stop; Ndef(\quimeraLodo).fadeTime = 4; Ndef(\quimeraLodo).clear(4); // Rollback
// Pbindef(\panteraIngrataSeq).stop; Ndef(\panteraIngrata).fadeTime = 4; Ndef(\panteraIngrata).clear(4); // Rollback
// Pbindef(\fosforoEscarroSeq).stop; Ndef(\fosforoEscarro).fadeTime = 4; Ndef(\fosforoEscarro).clear(4); // Rollback

// === Round 02 [COMPOSE] Frag #26 (poema) ===
(
s.waitForBoot({
    ~enableRecording = false;
    if (~synthBus.isNil) { ~synthBus = Bus.audio(s, 2); };

    SynthDef(\safetyLimiter, {
        var sig;
        sig = In.ar(0, 2);
        sig = LeakDC.ar(sig);
        sig = Limiter.ar(sig, 0.85, 0.01);
        ReplaceOut.ar(0, sig);
    }).add;
    s.sync;
    ServerTree.add({ Synth.tail(RootNode(s), \safetyLimiter) });
    if (s.serverRunning) { Synth.tail(RootNode(s), \safetyLimiter); };

    SynthDef(\marConstellation, { |out=0, freq=660, amp=0.06, pan=0, decay=1|
        var env, mod, bell, spray, sig;
        env = EnvGen.ar(Env.perc(0.003, decay), doneAction: 2);
        mod = SinOsc.ar(freq * 2.71) * (freq * 0.55 * env);
        bell = SinOsc.ar(freq + mod) * 0.55;
        bell = bell + (SinOsc.ar(freq * 3.51) * 0.12);
        spray = BPF.ar(WhiteNoise.ar(0.18), (freq * 5).clip(900, 7000), 0.16) * env * 1.6;
        sig = LeakDC.ar((bell + spray) * env);
        Out.ar(out, Pan2.ar(sig, pan, amp));
    }).add;

    SynthDef(\marVaga, { |out=0, freq=110, amp=0.05, pan=0, decay=0.22|
        var env, snap, body, sig;
        env = EnvGen.ar(Env.perc(0.001, decay), doneAction: 2);
        snap = BPF.ar(WhiteNoise.ar(0.25), (freq * 9).clip(500, 5000), 0.22) * 3;
        body = SinOsc.ar(freq) + (SinOsc.ar(freq * 2.03) * 0.3);
        sig = LeakDC.ar((snap + (body * 0.35)) * env).tanh;
        Out.ar(out, Pan2.ar(sig, pan, amp));
    }).add;
    s.sync;

    Ndef(\marArdentia, { |amp=0, cutoff=1800, drift=0.08|
        var glimmer, swell, water;
        glimmer = WhiteNoise.ar(0.18) + PinkNoise.ar(0.12);
        swell = SinOsc.kr(drift).range(0.25, 0.95);
        water = BPF.ar(glimmer, SinOsc.kr(0.11).range(700, cutoff), 0.3) * 2.2;
        [water, DelayC.ar(water, 0.08, SinOsc.kr(0.13).range(0.015, 0.065))] * swell * amp;
    }).fadeTime_(4);

    Ndef(\marLuar, { |amp=0, freq=55, shimmer=0.12|
        var tide, low, glint;
        tide = SinOsc.kr(0.065).range(0.45, 0.9);
        low = SinOsc.ar([freq, freq * 1.013], 0, 0.12);
        glint = SinOsc.ar([freq * 2.01, freq * 2.03], 0, shimmer * 0.18);
        [low[0] + glint[0], low[1] + glint[1]] * tide * amp;
    }).fadeTime_(5);

    Ndef(\marMasterMix, {
        var dry, ardentia, luar;
        dry = In.ar(~synthBus, 2);
        ardentia = Ndef.ar(\marArdentia, 2);
        luar = Ndef.ar(\marLuar, 2);
        dry + ardentia + luar;
    });
    Ndef(\marMasterMix)[10] = \filter -> { |in|
        FreeVerb2.ar(in[0], in[1], 1.0, 0.82, 0.24)
    };
    Ndef(\marMasterMix)[11] = \filter -> { |in|
        AllpassC.ar(in, 0.18, [0.11, 0.145], 1.1)
    };
    Ndef(\marMasterMix).set(\wet10, 0, \wet11, 0);
    Ndef(\marMasterMix).play;
    s.sync;

    Pbindef(\marAstrosSeq,
        \instrument, \marConstellation, \out, ~synthBus,
        \dur, Pseq([1.5, 0.75, 1.25, 0.5, 2, 0.75], inf),
        \freq, Pseq([659, 784, 988, 880, 1175, 784, 659, 1047], inf),
        \decay, Pwhite(0.55, 1.35, inf),
        \amp, Pwhite(0.035, 0.06, inf),
        \pan, Pwhite(-0.85, 0.85, inf)
    );

    Pbindef(\marInfantesSeq,
        \instrument, \marVaga, \out, ~synthBus,
        \dur, Pwrand([0.25, 0.375, 0.5, 0.75], [0.34, 0.26, 0.28, 0.12], inf),
        \freq, Pseq([110, 130.81, 146.83, 123.47, 164.81, 146.83, 110, 98], inf),
        \decay, Pwhite(0.1, 0.3, inf),
        \amp, Pwhite(0.025, 0.05, inf),
        \pan, Pwhite(-0.8, 0.8, inf)
    );

    Tdef(\masterScore, {
        var idx;
        0.5.wait;
        "0:00 - Pleno mar: a lua abre uma superfície lenta.".postln;
        Ndef(\marLuar).xset(\amp, 0.14, \freq, 55, \shimmer, 0.08);
        Ndef(\marArdentia).xset(\amp, 0, \cutoff, 1300);
        4.do { |i|
            Ndef(\marLuar).xset(\shimmer, 0.06 + (i * 0.025));
            2.wait;
        };

        "0:08 - Borboleta dourada: luz em saltos sobre as vagas.".postln;
        Pbindef(\marAstrosSeq).play;
        Pbindef(\marInfantesSeq).play;
        4.do { |i|
            Ndef(\marArdentia).xset(\amp, 0.035 + (i * 0.018), \cutoff, 1200 + (i * 530));
            2.wait;
        };

        "0:16 - A turba corre, acelera e se desfaz na espuma.".postln;
        Pbindef(\marInfantesSeq, \dur, Pseq([0.25, 0.25, 0.375, 0.5, 0.25, 0.75], inf));
        4.do { |i|
            Ndef(\marArdentia).xset(\cutoff, 2500 + (i * 600));
            2.wait;
        };

        "0:24 - Limite: o firmamento incendeia o tesouro líquido.".postln;
        Ndef(\marArdentia).xset(\amp, 0.12, \cutoff, 5200);
        Pbindef(\marAstrosSeq,
            \dur, Pseq([0.5, 0.5, 0.75, 0.25, 1, 0.5], inf),
            \amp, Pwhite(0.025, 0.05, inf)
        );
        5.do { |i|
            Ndef(\marArdentia).xset(\cutoff, (5200 - (i * 800)).max(900));
            2.wait;
        };

        "0:34 - Assentamento: resta apenas a maré sob a memória do luar.".postln;
        Pbindef(\marInfantesSeq).stop;
        Ndef(\marArdentia).xset(\amp, 0);
        Ndef(\marLuar).xset(\amp, 0.12, \freq, 55, \shimmer, 0.04);
        4.do {
            Pbindef(\marAstrosSeq, \dur, Pseq([2, 1.5, 2.5, 1], inf));
            2.wait;
        };

        "0:42 - Resolução: o brilho retorna ao primeiro pulso.".postln;
        Pbindef(\marAstrosSeq,
            \dur, Pseq([1.5, 0.75, 1.25, 0.5, 2, 0.75], inf),
            \freq, Pseq([659, 784, 988, 880, 1175, 784, 659, 1047], inf)
        );
        3.do { |i|
            Ndef(\marLuar).xset(\shimmer, 0.05 + (i * 0.015));
            2.wait;
        };

        "0:48 - Corte final: constelações apagam-se sobre o mar.".postln;
        Pbindef(\marAstrosSeq).stop;
        Pbindef(\marInfantesSeq).stop;
        Ndef(\marArdentia).clear(2);
        Ndef(\marLuar).clear(3);
        Ndef(\marMasterMix).clear(3);
        Pbindef(\marAstrosSeq).clear;
        Pbindef(\marInfantesSeq).clear;
        "Score Complete.".postln;
        Tdef(\masterScore).stop;
    });
    Tdef(\masterScore).play;
});
)

// === Round 03 [DESIGN] Frag #282 (academic_scientific_philosophical) ===
(
~cc = IdentityDictionary.new;
~cc[\panic] = 120;
if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll(false);
    ~myInDevice = MIDIClient.sources.first;
    ~myUid = nil;
    "MIDI IN connected to: All MIDI Controllers (Omni)".postln;
} {
    ~myInDevice = if(~scPreferredMidiUid.notNil) {
        MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid }
    } ?? {
        if(~scPreferredMidiLabel.notNil and: { ~scPreferredMidiLabel.asString.size > 0 }) {
            var pref;
            pref = ~scPreferredMidiLabel.asString.toLower;
            MIDIClient.sources.detect { |src|
                (src.device.asString ++ " " ++ src.name.asString).toLower.contains(pref)
            }
        }
    } ?? {
        MIDIClient.sources.detect { |src|
            (src.device.asString ++ " " ++ src.name.asString).toLower.contains("loopmidi")
        }
    } ?? {
        MIDIClient.sources.detect { |src|
            var label;
            label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("beatstep") and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
        }
    } ?? {
        MIDIClient.sources.detect { |src|
            var label;
            label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("bmt").not and: { label.contains("bome").not }
                and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
                and: { label.contains("microsoft gs").not } and: { label.contains("wavetable").not }
                and: { label.contains("midi through").not } and: { label.contains("iac ").not }
        }
    } ?? {
        MIDIClient.sources.detect { |src|
            (src.device.asString ++ " " ++ src.name.asString).toLower.contains("midiin2").not
        }
    } ?? { MIDIClient.sources.first };
    if(~myInDevice.notNil) {
        MIDIIn.connect(0, ~myInDevice);
        ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
        ~myUid = ~myInDevice.uid;
    } {
        "Warning: No MIDI input devices detected.".warn;
        ~myUid = nil;
    };
};

s.waitForBoot({
    var controlNames, defaults, addControls;
    ~zoneMeta = [
        (id: 1, title: "Mangrove Clay • body", synth: \vixClay, range: [0, 72]),
        (id: 2, title: "Open Fire • memory", synth: \vixFire, range: [36, 112])
    ];
    ~ccVals = IdentityDictionary.new;
    controlNames = [\vol, \pan, \mute, \min, \max, \hpf, \lpf, \rq, \atk, \dec, \sus, \rls, \fxEmber];
    defaults = [
        [0.22, 0.0, 0.0, 0, 72, 25, 900, 0.35, 0.02, 0.5, 0.72, 1.0, 0.0],
        [0.18, 0.28, 0.0, 36, 112, 350, 6500, 0.3, 0.005, 1.2, 0.0, 1.4, 0.0]
    ];
    addControls = { |idx|
        controlNames.do { |nm, j|
            var key;
            key = (nm.asString ++ idx.asString).asSymbol;
            ~cc[key] = 20 + ((idx - 1) * controlNames.size) + j;
            ~ccVals[key] = defaults[idx - 1][j];
        };
    };
    2.do { |i| addControls.value(i + 1) };
    ~cc[\delMix] = 80; ~cc[\verbMix] = 81;
    ~ccVals[\delMix] = 0.0; ~ccVals[\verbMix] = 0.0;
    ~buses = ();
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    SynthDef(\vixClay, { |out=0, freq=220, vol=0.22, pan=0, mute=0, hpf=25, lpf=900, rq=0.35, atk=0.02, dec=0.5, sus=0.72, rls=1, fxEmber=0, gate=1|
        var env, pulse, body, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        pulse = SinOsc.ar(freq * 0.5, 0, 0.25) + (Saw.ar(freq * [0.997, 1.003]).sum * 0.15);
        body = SinOsc.ar(freq) * 0.32 + SinOsc.ar(freq * 2.01) * 0.12;
        sig = (pulse + body + (BPF.ar(WhiteNoise.ar(0.12), 800, 0.3) * fxEmber)) * (1 + (fxEmber * 2));
        sig = LPF.ar(HPF.ar(sig, hpf), lpf).tanh;
        Out.ar(out, Pan2.ar(sig * env * vol * (1 - mute), pan));
    }).add;

    SynthDef(\vixFire, { |out=0, freq=440, vol=0.18, pan=0.28, mute=0, hpf=350, lpf=6500, rq=0.3, atk=0.005, dec=1.2, sus=0, rls=1.4, fxEmber=0, gate=1|
        var env, mod, bell, noise, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        mod = SinOsc.ar(freq * 2.71) * (freq * (0.2 + fxEmber));
        bell = SinOsc.ar(freq + mod) * 0.5 + SinOsc.ar(freq * 2.01) * 0.2 + SinOsc.ar(freq * 3.97) * 0.08;
        noise = BPF.ar(WhiteNoise.ar(0.1), (freq * 3).clip(500, 7000), 0.25) * fxEmber;
        sig = LPF.ar(HPF.ar(bell + noise, hpf), lpf);
        Out.ar(out, Pan2.ar(sig * env * vol * (1 - mute), pan));
    }).add;

    SynthDef(\vixDelay, { |inBus=0, out=0, mix=0|
        var dry, wet;
        dry = In.ar(inBus, 2);
        wet = CombL.ar(dry, 0.8, [0.31, 0.39], 2.0);
        Out.ar(out, wet * mix);
    }).add;
    SynthDef(\vixVerb, { |inBus=0, out=0, mix=0|
        var dry, wet;
        dry = In.ar(inBus, 2);
        wet = FreeVerb2.ar(dry[0], dry[1], 1.0, 0.75, 0.35);
        Out.ar(out, wet * mix);
    }).add;
    SynthDef(\vixMaster, { |inBus=0, out=0|
        var sig;
        sig = LeakDC.ar(In.ar(inBus, 2));
        Out.ar(out, Limiter.ar(sig, 0.92, 0.01));
    }).add;
    s.sync;

    ~instrumentBus = Bus.audio(s, 2);
    ~synthGroup.free;
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);
    Synth.tail(~fxGroup, \vixDelay, [\inBus, ~instrumentBus, \out, 0, \mix, ~buses[\delMix].asMap], addAction: \addToTail);
    Synth.tail(~fxGroup, \vixVerb, [\inBus, ~instrumentBus, \out, 0, \mix, ~buses[\verbMix].asMap], addAction: \addToTail);
    Synth.tail(~masterGroup, \vixMaster, [\inBus, ~instrumentBus, \out, 0], addAction: \addToTail);
    // Route each voice to the shared dry/FX bus; the master handles clean output.
    ~zoneNotes = Array.fill(128, { List.new });

    MIDIdef.cc(\vixCC, { |val, num|
        var norm;
        norm = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum and: { key != \panic }) {
                var ks, v;
                ks = key.asString;
                v = case
                    { ks.contains("lpf") or: { ks.contains("hpf") } } { norm.linexp(0, 1, 20, 18000) }
                    { ks.contains("rq") } { norm.linexp(0, 1, 1.0, 0.05) }
                    { ks.contains("pan") } { norm.linlin(0, 1, -1, 1) }
                    { ks.contains("atk") or: { ks.contains("dec") } or: { ks.contains("rls") } } { norm.linexp(0, 1, 0.005, 5) }
                    { ks.contains("min") or: { ks.contains("max") } } { val }
                    { ks.contains("mute") } { if(val > 63, 1.0, 0.0) }
                    { true } { norm };
                ~ccVals[key] = v;
                if(~buses[key].notNil) { ~buses[key].set(v) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\vixOn, { |vel, noteNum|
        ~zoneMeta.do { |zm|
            var idx, lo, hi, args, names;
            idx = zm[\id]; lo = ~ccVals[("min" ++ idx).asSymbol]; hi = ~ccVals[("max" ++ idx).asSymbol];
            if((noteNum >= lo) and: { noteNum <= hi }) {
                names = controlNames;
                args = [\out, ~instrumentBus, \freq, noteNum.midicps];
                names.do { |nm|
                    var key;
                    key = (nm.asString ++ idx.asString).asSymbol;
                    args = args ++ [nm, ~buses[key].asMap];
                };
                args = args ++ [\gate, 1];
                ~zoneNotes[noteNum].add(Synth.head(~synthGroup, zm[\synth], args));
            };
        };
    }, srcID: ~myUid);
    MIDIdef.noteOff(\vixOff, { |vel, noteNum|
        ~zoneNotes[noteNum].do { |syn| syn.set(\gate, 0) };
        ~zoneNotes[noteNum].clear;
    }, srcID: ~myUid);
    MIDIdef.cc(\vixPanic, { |val|
        if(val > 0) {
            ~zoneNotes.do { |list| list.do { |syn| syn.set(\gate, 0) }; list.clear };
        };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    defer {
        var bounds, width, height, pages, tabBtns, switchTab, sliderNames, ui;
        if(~mainWin.notNil) { ~mainWin.close };
        bounds = Window.availableBounds;
        width = 700; height = 510.min(bounds.height - 60);
        ~mainWin = Window("VITÓRIA • Barro, mangue e fogo", Rect(bounds.left + ((bounds.width - width) / 2), bounds.top + ((bounds.height - height) / 2), width, height), scroll: true);
        ~ui = IdentityDictionary.new; ui = ~ui;
        pages = List.new; tabBtns = List.new;
        sliderNames = controlNames;
        switchTab = { |activeIdx|
            pages.do { |pg, i| pg.visible = (i == activeIdx) };
            tabBtns.do { |b, i| b.value = if(i == activeIdx, 1, 0) };
        };
        ~zoneMeta.do { |zm, idx|
            var page, zoneId;
            zoneId = zm[\id];
            page = CompositeView(~mainWin, Rect(10, 44, width - 30, height - 126)).background_(Color.gray(0.86));
            pages.add(page);
            tabBtns.add(Button(~mainWin, Rect(10 + (idx * 220), 8, 205, 28))
                .states_([[zm[\title], Color.black, Color.gray(0.78)], [zm[\title], Color.white, Color(0.2, 0.45, 0.75)]])
                .action_({ switchTab.value(idx) }));
            sliderNames.do { |nm, j|
                var key, row, col, label, range, ez;
                key = (nm.asString ++ zoneId.asString).asSymbol;
                row = j div: 2; col = j % 2;
                label = nm.asString ++ "  CC" ++ ~cc[key].asString;
                range = if([ \min, \max ].includes(nm)) { ControlSpec(0, 127, \lin, 1) } {
                    if(nm == \pan) { ControlSpec(-1, 1, \lin) } {
                        if(nm == \lpf or: { nm == \hpf }) { ControlSpec(20, 18000, \exp) } {
                            if(nm == \atk or: { nm == \dec } or: { nm == \rls }) { ControlSpec(0.005, 5, \exp) } { ControlSpec(0, 1, \lin) }
                        }
                    }
                };
                ez = EZSlider(page, Rect(12 + (col * 325), 12 + (row * 62), 300, 50), label, range, { |view| ~ccVals[key] = view.value; ~buses[key].set(view.value) }, ~ccVals[key]);
                ui[key] = ez;
            };
        };
        Button(~mainWin, Rect(10, height - 70, 175, 28))
            .states_([["PANIC (ALL OFF)", Color.white, Color.red]])
            .action_({ ~zoneNotes.do { |list| list.do { |syn| syn.set(\gate, 0) }; list.clear } });
        [\delMix, \verbMix].do { |key, i|
            var ez;
            ez = EZSlider(~mainWin, Rect(205 + (i * 220), height - 78, 205, 44), key.asString, ControlSpec(0, 1, \lin), { |view| ~ccVals[key] = view.value; ~buses[key].set(view.value) }, ~ccVals[key]);
            ui[key] = ez;
        };
        switchTab.value(0);
        ~mainWin.front;
        Routine({
            while { ~ui.notNil and: { ~mainWin.notNil and: { ~mainWin.isClosed.not } } } {
                ~ccVals.keysValuesDo { |k, v|
                    if(~ui[k].notNil and: { v.notNil }) { ~ui[k].value = v };
                };
                0.05.wait;
            };
        }).play(AppClock);
    };
});
)

// === Round 04 [GENERATE] Frag #251 (literature_creative_writing) ===
(
// Luz âmbar baixa: foco imóvel sobre a mesa
 Ndef(\luzMesa, { |freq=110, amp=0.09, pan=0, t_trig=0, warmth=0.3|
  var drift, tone, harmonics, sig;
  drift = SinOsc.kr(0.035).range(0.985, 1.015);
  tone = SinOsc.ar(freq * drift) * 0.55;
  harmonics = SinOsc.ar(freq * 2.01 * drift) * 0.22;
  sig = (tone + harmonics) * (1 + (SinOsc.kr(0.08).range(0, warmth)));
  Pan2.ar(sig * amp, pan);
 }).fadeTime_(5).play;

 Ndef(\luzMesa)[10] = \filter -> { |in|
  FreeVerb2.ar(in[0], in[1], 1, 0.72, 0.18);
 };
 Ndef(\luzMesa).set(\wet10, 0.16);

 // Chuva discreta contra a janela basculante
 Ndef(\chuvaJanela, { |amp=0.055, cutoff=2700, t_trig=0, sway=0.12|
  var rain, gust, drops, left, right;
  gust = SinOsc.kr(0.055).range(0.55, 1);
  rain = LPF.ar(HPF.ar(PinkNoise.ar(0.28), 420), cutoff);
  drops = BPF.ar(WhiteNoise.ar(0.2), [1350, 2180], 0.24).sum * 2.2;
  left = rain + drops;
  right = DelayC.ar(rain + (drops * 0.8), 0.06, SinOsc.kr(0.09).range(0.012, 0.045));
  Balance2.ar(left, right, SinOsc.kr(0.07).range(sway.neg, sway), amp * gust);
 }).fadeTime_(4).play;

 Ndef(\chuvaJanela)[10] = \filter -> { |in|
  FreeVerb2.ar(in[0], in[1], 1, 0.78, 0.24);
 };
 Ndef(\chuvaJanela).set(\wet10, 0.22);

 Pbindef(\chuvaJanelaSeq,
  \dur, Pwrand([0.25, 0.5, 0.75], [0.45, 0.4, 0.15], inf),
  \cutoff, Pwhite(2100, 3300, inf),
  \sway, Pwhite(0.06, 0.18, inf),
  \amp, Pexprand(0.042, 0.06, inf),
  \t_trig, 1
 );
 Ndef(\chuvaJanela).quant = 1;
 Ndef(\chuvaJanela)[1] = \set -> Pbindef(\chuvaJanelaSeq);

 // Mariana pousa o violino; a primeira voz emerge após seis segundos
 Ndef(\violinoFeltro, { |freq=440, amp=0.09, pan=(-0.25), t_trig=0, decay=1.8, bow=0.18|
  var trig, env, body, bowNoise, sig;
  trig = K2A.ar(t_trig);
  env = Decay2.ar(trig, 0.025, decay.clip(0.2, 3.5));
  body = SinOsc.ar(freq) * 0.55;
  body = body + (SinOsc.ar(freq * 2.006) * 0.24);
  body = body + (SinOsc.ar(freq * 3.01) * 0.1);
  bowNoise = BPF.ar(WhiteNoise.ar(0.12), (freq * 3).clip(700, 5000), 0.28) * 1.8;
  sig = (body + (bowNoise * bow)) * env;
  Pan2.ar(sig * amp, pan);
 }).fadeTime_(3).play;

 Ndef(\violinoFeltro)[10] = \filter -> { |in|
  FreeVerb2.ar(in[0], in[1], 1, 0.76, 0.2);
 };
 Ndef(\violinoFeltro).set(\wet10, 0.19);

 Pbindef(\violinoFeltroSeq,
  \dur, Pseq([Rest(6), 1.5, 0.75, 1.25, 2, 1, 1.5], inf),
  \scale, Scale.minor,
  \root, 9,
  \octave, 4,
  \degree, Pseq([0, 2, 4, 5, 4, 2, 0, -1], inf),
  \decay, Pseq([2.2, 1.1, 1.8, 2.6], inf),
  \bow, Pwhite(0.12, 0.23, inf),
  \amp, Pexprand(0.065, 0.095, inf),
  \pan, Pwhite(-0.42, 0.12, inf),
  \t_trig, 1
 );
 Ndef(\violinoFeltro).quant = 1;
 Ndef(\violinoFeltro)[1] = \set -> Pbindef(\violinoFeltroSeq);
)

// Ndef(\luzMesa).xset(\warmth, 0.65); // Enrich amber | Revert: Ndef(\luzMesa).xset(\warmth, 0.3);
// Pbindef(\violinoFeltroSeq, \dur, 0.75); // Quicken the phrase | Revert: Pbindef(\violinoFeltroSeq, \dur, Pseq([Rest(6), 1.5, 0.75, 1.25, 2, 1, 1.5], inf));
// Pbindef(\luzMesaSeq).stop; Ndef(\luzMesa).fadeTime = 4; Ndef(\luzMesa).clear(4); // Rollback
// Pbindef(\chuvaJanelaSeq).stop; Ndef(\chuvaJanela).fadeTime = 4; Ndef(\chuvaJanela).clear(4); // Rollback
// Pbindef(\violinoFeltroSeq).stop; Ndef(\violinoFeltro).fadeTime = 4; Ndef(\violinoFeltro).clear(4); // Rollback

// === Round 05 [APPEND] Frag #229 (literature_creative_writing) ===
(
 // ADD_INSTRUMENT: abafado de madeira e feltro, dó central suspenso na poeira dourada
 Ndef(\teclaFeltro, { |freq=261.63, amp=0.11, pan=0, t_trig=0, decay=1.1, wood=0.22|
  var trig, env, thump, modes, breath, sig;
  trig = K2A.ar(t_trig);
  env = Decay2.ar(trig, 0.012, decay.clip(0.2, 2.5));
  thump = SinOsc.ar(freq * 0.5, 0, 0.18) + SinOsc.ar(freq, 0, 0.42);
  modes = Mix(Ringz.ar(Impulse.ar(0) + (WhiteNoise.ar(0.012) * env), [freq * 1.01, freq * 2.72, freq * 4.18], [0.55, 0.28, 0.16]));
  breath = BPF.ar(WhiteNoise.ar(0.08), (freq * 2.4).clip(500, 1800), 0.42) * env;
  sig = (thump * env) + (modes * wood) + (breath * 0.35);
  sig = LPF.ar(sig, 1700);
  Pan2.ar(sig * amp, pan);
 }).fadeTime_(2).play;

 Pbindef(\teclaFeltroSeq,
  \dur, Pseq([4], inf),
  \freq, Pseq([261.63], inf),
  \decay, 1.1,
  \wood, 0.22,
  \amp, 0.11,
  \pan, -0.08,
  \t_trig, 1
 );
 Ndef(\teclaFeltro).quant = 1;
 Ndef(\teclaFeltro)[1] = \set -> Pbindef(\teclaFeltroSeq);

 // Pbindef(\teclaFeltroSeq).stop; Ndef(\teclaFeltro).fadeTime = 2; Ndef(\teclaFeltro).clear(2); // Rollback: remove this instrument
)

// === Round 06 [COMPOSE] Frag #143 (conto_cronica) ===
(
s.waitForBoot({
    ~enableRecording = false;
    if (~synthBus.isNil) { ~synthBus = Bus.audio(s, 2); };

    SynthDef(\rioAmareloSafetyLimiter, {
        var sig = In.ar(0, 2);
        sig = LeakDC.ar(sig);
        sig = Limiter.ar(sig, 0.85, 0.01);
        ReplaceOut.ar(0, sig);
    }).add;
    s.sync;
    ServerTree.add({ Synth.tail(RootNode(s), \rioAmareloSafetyLimiter) });
    if (s.serverRunning) { Synth.tail(RootNode(s), \rioAmareloSafetyLimiter); };

    SynthDef(\rioTaxiHonk, { |out=0, freq=440, amp=0.05, pan=0, decay=0.22|
        var env = EnvGen.ar(Env.perc(0.004, decay.clip(0.05, 0.8), 1, -5), doneAction: 2);
        var bend = XLine.kr(1.08, 0.94, decay.clip(0.05, 0.8));
        var sig = (Saw.ar(freq * bend) * 0.45) + (Pulse.ar(freq * 1.51 * bend, 0.42) * 0.22);
        sig = RLPF.ar(sig, (freq * 5).clip(500, 5200), 0.16) * env;
        Out.ar(out, Pan2.ar(sig, pan, amp));
    }).add;

    SynthDef(\rioGlassInk, { |out=0, freq=880, amp=0.04, pan=0, decay=0.6|
        var env = EnvGen.ar(Env.perc(0.002, decay.clip(0.08, 2), 1, -6), doneAction: 2);
        var modes = Mix(Ringz.ar(Impulse.ar(0) + (WhiteNoise.ar(0.018) * env),
            [freq, freq * 2.71, freq * 4.13], [0.45, 0.2, 0.12]));
        var sig = (SinOsc.ar(freq * 0.5) * 0.12) + modes;
        Out.ar(out, Pan2.ar(sig * env, pan, amp));
    }).add;

    SynthDef(\rioAsphaltSnap, { |out=0, freq=2100, amp=0.025, pan=0, decay=0.12|
        var env = EnvGen.ar(Env.perc(0.001, decay.clip(0.04, 0.5), 1, -7), doneAction: 2);
        var grit = BPF.ar(WhiteNoise.ar, freq, 0.18) * 6;
        var sig = (grit + (SinOsc.ar(freq * 0.38) * 0.2)) * env;
        Out.ar(out, Pan2.ar(sig, pan, amp));
    }).add;
    s.sync;

    Ndef(\rioAvenidaWash, { |amp=0, cutoff=1500, rate=0.12|
        var traffic, exhaust, gust, left, right;
        gust = SinOsc.kr(rate).range(0.45, 1);
        traffic = PinkNoise.ar(0.24) + (BrownNoise.ar(0.12));
        traffic = LPF.ar(HPF.ar(traffic, 90), cutoff);
        exhaust = SinOsc.ar([48, 49.1], 0, 0.09) + (BPF.ar(traffic, 260, 0.35) * 1.2);
        left = traffic + exhaust[0];
        right = DelayC.ar(traffic, 0.06, SinOsc.kr(0.17).range(0.012, 0.042)) + exhaust[1];
        [left, right] * gust * amp;
    });

    Ndef(\rioJanelaAsa, { |amp=0, freq=1760, flutter=8|
        var flutterEnv, wing, air, shimmer;
        flutterEnv = SinOsc.kr(flutter).range(0.35, 1);
        wing = SinOsc.ar(freq * [1, 1.006], 0, 0.16) + SinOsc.ar(freq * 2.03, 0, 0.045);
        air = BPF.ar(PinkNoise.ar(0.1), freq * 1.8, 0.22) * 0.7;
        shimmer = LPF.ar(wing + air, 5200);
        [shimmer, DelayC.ar(shimmer, 0.04, 0.019)] * flutterEnv * amp;
    });

    Ndef(\rioAvenidaMix, {
        var dry, wash, wing;
        dry = In.ar(~synthBus, 2);
        wash = Ndef.ar(\rioAvenidaWash, 2);
        wing = Ndef.ar(\rioJanelaAsa, 2);
        dry + wash + wing;
    });
    Ndef(\rioAvenidaMix)[10] = \filter -> { |in|
        FreeVerb2.ar(in[0], in[1], 1.0, 0.82, 0.22);
    };
    Ndef(\rioAvenidaMix)[11] = \filter -> { |in|
        AllpassC.ar(in, 0.18, [0.11, 0.14], 0.8);
    };
    Ndef(\rioAvenidaMix).set(\wet10, 0, \wet11, 0);
    Ndef(\rioAvenidaMix).play;
    s.sync;

    Pbindef(\rioBuzinas,
        \instrument, \rioTaxiHonk, \out, ~synthBus,
        \dur, Pwrand([0.25, 0.375, 0.5, 0.75], [0.3, 0.25, 0.3, 0.15], inf),
        \freq, Pseq([392, 440, 523, 466, 349, 587, 440, 494], inf),
        \decay, Pwhite(0.09, 0.28, inf),
        \amp, Pexprand(0.018, 0.035, inf),
        \pan, Pwhite(-0.85, 0.85, inf)
    );
    Pbindef(\rioPoeira,
        \instrument, \rioAsphaltSnap, \out, ~synthBus,
        \dur, Pseq([0.25, 0.125, 0.375, 0.5, 0.25, 0.75], inf),
        \freq, Pexprand(1000, 5200, inf),
        \decay, Pwhite(0.045, 0.16, inf),
        \amp, Pexprand(0.009, 0.021, inf),
        \pan, Pwhite(-0.9, 0.9, inf)
    );
    Pbindef(\rioTinteiro,
        \instrument, \rioGlassInk, \out, ~synthBus,
        \dur, Pseq([1, 0.5, 1.5, 0.75, 1.25], inf),
        \freq, Pseq([659, 784, 880, 988, 784, 698, 587, 659], inf),
        \decay, Pseq([0.65, 0.8, 0.55, 1.0], inf),
        \amp, 0.032,
        \pan, Pwhite(-0.55, 0.55, inf)
    );

    Tdef(\masterScore, {
        0.5.wait;
        "0:00 - Avenida: o trânsito ocupa a sala; buzinas cortam a fumaça.".postln;
        Ndef(\rioAvenidaWash).fadeTime = 3;
        Ndef(\rioAvenidaWash).xset(\amp, 0.14, \cutoff, 1500, \rate, 0.12);
        Pbindef(\rioBuzinas).play;
        Pbindef(\rioPoeira).play;
        5.wait;

        "0:05 - Pela janela aberta, a asa amarela atravessa o ruído.".postln;
        Ndef(\rioJanelaAsa).fadeTime = 2;
        Ndef(\rioJanelaAsa).xset(\amp, 0.075, \freq, 1760, \flutter, 8);
        Pbindef(\rioBuzinas, \amp, Pexprand(0.012, 0.024, inf));
        4.do { |i|
            Ndef(\rioJanelaAsa).xset(\freq, [1568, 1760, 1976, 1760][i], \flutter, 7 + i);
            2.wait;
        };

        "0:17 - Hesitação sobre os processos: o ruído se recolhe; resta poeira e pulso.".postln;
        Pbindef(\rioBuzinas).stop;
        Ndef(\rioAvenidaWash).fadeTime = 4;
        Ndef(\rioAvenidaWash).xset(\amp, 0.055, \cutoff, 640);
        Ndef(\rioJanelaAsa).xset(\amp, 0.045, \freq, 1760);
        2.wait;

        "0:19 - Três segundos no tinteiro de vidro.".postln;
        Pbindef(\rioPoeira).stop;
        Pbindef(\rioTinteiro).play;
        3.wait;
        Pbindef(\rioTinteiro).stop;

        "0:22 - O tinteiro responde; a borboleta torna-se um breve sol.".postln;
        Ndef(\rioJanelaAsa).xset(\amp, 0.09, \freq, 2093, \flutter, 11);
        Pbindef(\rioTinteiro, \dur, Pseq([0.5, 0.375, 0.75, 0.5], inf),
            \freq, Pseq([988, 1175, 1318, 1568, 1318, 1175], inf), \amp, 0.038);
        Pbindef(\rioTinteiro).play;
        4.do { |i|
            Ndef(\rioJanelaAsa).xset(\freq, [2093, 2349, 2637, 3136][i], \flutter, 12 + i);
            2.wait;
        };

        "0:34 - Partida para o céu de verão: a avenida regressa, menos áspera.".postln;
        Pbindef(\rioTinteiro).stop;
        Ndef(\rioAvenidaWash).fadeTime = 5;
        Ndef(\rioAvenidaWash).xset(\amp, 0.085, \cutoff, 2100);
        Ndef(\rioJanelaAsa).xset(\amp, 0.05, \freq, 1760, \flutter, 6);
        Pbindef(\rioBuzinas, \dur, Pseq([0.5, 0.75, 1, 0.5], inf),
            \freq, Pseq([392, 440, 523, 392], inf), \amp, 0.012);
        Pbindef(\rioBuzinas).play;
        3.do { |i|
            Ndef(\rioAvenidaWash).xset(\cutoff, [2100, 1450, 900][i]);
            2.wait;
        };

        "0:40 - As mãos imóveis; volta o silêncio dourado da janela.".postln;
        Pbindef(\rioBuzinas).stop;
        Ndef(\rioAvenidaWash).fadeTime = 4;
        Ndef(\rioJanelaAsa).fadeTime = 4;
        Ndef(\rioAvenidaWash).xset(\amp, 0);
        Ndef(\rioJanelaAsa).xset(\amp, 0);
        4.wait;

        Pbindef(\rioBuzinas).stop; Pbindef(\rioBuzinas).clear;
        Pbindef(\rioPoeira).stop; Pbindef(\rioPoeira).clear;
        Pbindef(\rioTinteiro).stop; Pbindef(\rioTinteiro).clear;
        Ndef(\rioAvenidaWash).clear(2);
        Ndef(\rioJanelaAsa).clear(2);
        Ndef(\rioAvenidaMix).clear(2);
        "Score Complete.".postln;
        Tdef(\masterScore).stop;
    });
    Tdef(\masterScore).play;
});
)

// === Round 07 [DESIGN] Frag #105 (wikipedia) ===
(
// [Pre-Design Cleanup: freeing previous Design synthesizer resources]
{
    if(~guiRoutine.notNil) { try { ~guiRoutine.stop } {}; ~guiRoutine = nil };
    [~mainWin, ~surWin, ~win, ~guiWin, ~synthWin].do { |w|
        if(w.notNil) { try { w.close } {} };
    };
    ~mainWin = nil; ~surWin = nil; ~win = nil; ~guiWin = nil; ~synthWin = nil;
    try { Window.closeAll } {};
    try { MIDIdef.freeAll } {};
    if(~notes.notNil) {
        try {
            ~notes.do { |item|
                if(item.notNil) {
                    if(item.isKindOf(Collection)) {
                        item.do { |sn| if(sn.notNil) { try { sn.free } {} } };
                    } {
                        try { item.free } {};
                    };
                };
            };
        } {};
        ~notes = nil;
    };
    if(~zoneNotes.notNil) {
        try {
            ~zoneNotes.do { |zone|
                if(zone.notNil) {
                    zone.do { |sn| if(sn.notNil) { try { sn.free } {} } };
                };
            };
        } {};
        ~zoneNotes = nil;
    };
    ~activeCount = 0;
    [
        ~subSynth, ~monoSynth, ~leadSynth, ~droneSynth, ~synth,
        ~fxSynth, ~masterFx, ~celestialFx, ~ancientFx, ~reverbSynth, ~delaySynth,
        ~synthGroup, ~fxGroup, ~masterGroup, ~sourceGroup
    ].do { |node|
        if(node.notNil) { try { node.free } {} };
    };
    ~subSynth = nil; ~monoSynth = nil; ~leadSynth = nil; ~droneSynth = nil; ~synth = nil;
    ~fxSynth = nil; ~masterFx = nil; ~celestialFx = nil; ~ancientFx = nil; ~reverbSynth = nil; ~delaySynth = nil;
    ~synthGroup = nil; ~fxGroup = nil; ~masterGroup = nil; ~sourceGroup = nil;
    if(~buses.notNil) {
        try { ~buses.do { |b| if(b.notNil) { try { b.free } {} } } } {};
        ~buses = nil;
    };
    [~fxBus, ~celestialBus, ~ancientBus, ~reverbBus, ~delayBus].do { |b|
        if(b.notNil) { try { b.free } {} };
    };
    ~fxBus = nil; ~celestialBus = nil; ~ancientBus = nil; ~reverbBus = nil; ~delayBus = nil;
    try {
        if(Pbindef.all.notNil and: { Pbindef.all[\subtractiveDesignSeq].notNil }) {
            Pbindef(\subtractiveDesignSeq).stop;
            Pbindef(\subtractiveDesignSeq).clear;
        };
    } {};
    try {
        if(Ndef.dictFor(s).notNil and: { Ndef.dictFor(s)[\subtractiveDesign].notNil }) {
            Ndef(\subtractiveDesign).clear(0.1);
        };
    } {};
}.value;
{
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
    MIDIIn.connectAll(false);
    ~myInDevice = MIDIClient.sources.first;
    ~myUid = nil;
    "MIDI IN connected to: All MIDI Controllers (Omni)".postln;
} {
    if(~myInDevice.notNil) {
        MIDIIn.connect(0, ~myInDevice);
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
}.value;
)

// === Round 08 [APPEND] Frag #559 (high_temp_llm) ===
(
Ndef(\cavernaCristal, {
    |freq=880, amp=0.12, t_trig=0, pan=0, ringTime=2|
    var env = EnvGen.ar(Env.perc(0.002, ringTime), t_trig);
    var excite = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.025), t_trig);
    var modes = [1, 1.414, 2.236, 3.01] * freq;
    var levels = [1, 0.55, 0.3, 0.16];
    var rings = [1, 0.7, 0.45, 0.25];
    var sig = DynKlank.ar(`[modes, levels, rings], excite, decayscale: ringTime);
    Pan2.ar(sig * env * amp, pan);
}).fadeTime = 3;

Ndef(\cavernaCristal).play;

Pbindef(\cavernaCristalSeq,
    \dur, Pseq([2, 3, 1.5, 4], inf),
    \degree, Pseq([0, 2, 5, 9, 7], inf),
    \scale, Scale.minor,
    \octave, 5,
    \freq, Pfunc({ |event| event[\degree].midicps }),
    \t_trig, 1,
    \ringTime, Pseq([2.5, 3.5, 1.8, 4], inf),
    \amp, 0.12,
    \pan, Pwhite(-0.7, 0.7, inf)
);

Ndef(\cavernaCristal)[1] = \set -> Pbindef(\cavernaCristalSeq);
Pbindef(\cavernaCristalSeq).play;

// Pbindef(\cavernaCristalSeq).stop; Ndef(\cavernaCristal).fadeTime = 2; Ndef(\cavernaCristal).clear(2); // Rollback: remove this instrument
)
