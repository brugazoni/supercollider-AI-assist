// PERFORMANCE BENCHMARK: OpenAI GPT-6.2 Sol (openrouter:openai/gpt-6.2-sol)
// Date: 2026-12-01T16:21:48.548360+00:00


// ROUND 01 | MODE: APPEND | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 02 | MODE: COMPOSE | STATUS: FIXED
(
// API error: openai/gpt-6.2-sol is temporarily rate-limited upstream. Please retry shortly, or add your own provider key to use your own limits: https://openrouter.ai/workspaces/default/byok
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
var specs;
~cc = (vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23, fxMix: 91, fxDecay: 92, shimmer: 1);
~ccVals = (vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0, min1: 24, max1: 84,
    vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0, min2: 36, max2: 96,
    fxMix: 0.25, fxDecay: 2.5, shimmer: 0.18);
specs = [
    [[\vol1, "Volume / CC7", 0, 0.8], [\lpf1, "Low pass / CC74", 200, 18000, true],
     [\hpf1, "High pass / CC75", 40, 2500, true], [\pan1, "Pan / CC10", -1, 1],
     [\min1, "Lowest MIDI note", 0, 127], [\max1, "Highest MIDI note", 0, 127]],
    [[\vol2, "Volume / CC20", 0, 0.8], [\lpf2, "Low pass / CC21", 200, 18000, true],
     [\hpf2, "High pass / CC22", 40, 2500, true], [\pan2, "Pan / CC23", -1, 1],
     [\min2, "Lowest MIDI note", 0, 127], [\max2, "Highest MIDI note", 0, 127],
     [\shimmer, "Heat shimmer / CC1", 0, 1]],
    [[\fxMix, "Space / CC91", 0, 1], [\fxDecay, "Tail seconds / CC92", 0.15, 8, true]]
];

~myUid = nil;
~myInDevice = nil;
try {
    MIDIClient.init;
    if(~scPreferredMidiOmni == true) {
        MIDIIn.connectAll;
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
                ((src.device ? "") ++ " " ++ (src.name ? "")).toLower.find(
                    ~scPreferredMidiLabel.asString.toLower).notNil
            };
        };
        ~myInDevice = ~myInDevice ?? {
            MIDIClient.sources.detect { |src|
                var label = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
                ["loopmidi", "microsoft", "wavetable"].every { |word| label.find(word).isNil }
            }
        };
        ~myInDevice = ~myInDevice ?? {
            MIDIClient.sources.detect { |src| ((src.device ? "") ++ " " ++ (src.name ? "")).toLower.find("loopmidi").notNil }
        };
        if(~myInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
            ~myInDevice = MIDIClient.sources.first;
        };
        if(~myInDevice.notNil) {
            try {
                try { MIDIIn.connect(0, ~myInDevice); } {};
                ~myUid = ~myInDevice.uid;
            } { |err| MIDIIn.connectAll };
        } { MIDIIn.connectAll };
    };
} { |err| "MIDI unavailable; use the GUI audition buttons.".postln };

s.waitForBoot {
    var slots, defs, keys, widgets, addresses, pressure, release, play, thunder, update;
    var ink, soil, pages;
    slots = [IdentityDictionary.new, IdentityDictionary.new];
    ~notes = slots;
    defs = [\caatingaCorda, \caatingaMiragem];
    keys = [[\vol1, \lpf1, \hpf1, \pan1, \min1, \max1],
            [\vol2, \lpf2, \hpf2, \pan2, \min2, \max2]];
    widgets = IdentityDictionary.new;
    addresses = Dictionary.new;
    pressure = Dictionary.new;
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    SynthDef(\caatingaCorda, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0|
        var env, snap, bend, string, grit, sig;
        env = EnvGen.kr(Env.adsr(0.003, 0.36, 0.30, 0.16), gate, doneAction: 2);
        snap = EnvGen.ar(Env.perc(0.001, 0.05));
        bend = EnvGen.kr(Env.perc(0.001, 0.085)) * vel * 0.04;
        string = Pluck.ar(WhiteNoise.ar, Impulse.kr(0), 0.1, freq.reciprocal, 1.05, 0.36);
        grit = BPF.ar(WhiteNoise.ar, (freq * 8).clip(40, 18000), 0.45) * snap * 4;
        sig = (string * 3) + (SinOsc.ar(freq * (1 + bend)) * 0.7) + (grit * vel);
        sig = HPF.ar(LPF.ar(sig, Lag.kr(lpf, 0.05).clip(40, 18000)), Lag.kr(hpf, 0.05).clip(40, 18000));
        sig = (sig / 3.sqrt).tanh * 0.57;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1, 0.25, 1) * Lag.kr(vol, 0.04), Lag.kr(pan, 0.05)));
    }).add;

    SynthDef(\caatingaMiragem, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0,
        shimmer=0.18, touch=0|
        var env, heat, drift, carrier, glint, sig;
        env = EnvGen.kr(Env.adsr(0.22, 0.7, 0.76, 0.65), gate, doneAction: 2);
        heat = (Lag.kr(shimmer, 0.09) + (Lag.kr(touch, 0.10) * 0.65) + (vel * 0.32)).clip(0, 1.5);
        drift = LFNoise2.kr(2.8).bipolar(0.013) * heat;
        carrier = SinOsc.ar(freq * (1 + drift), SinOsc.ar(freq * 2.01) * heat * 1.8);
        glint = SinOsc.ar(freq * 2.996, SinOsc.ar(freq * 1.49) * heat)
            * SinOsc.kr(5 + (heat * 8)).range(0.06, 0.40) * heat;
        sig = (carrier + glint) / 2.sqrt;
        sig = HPF.ar(LPF.ar(sig, Lag.kr(lpf, 0.05).clip(40, 18000)), Lag.kr(hpf, 0.05).clip(40, 18000));
        sig = (sig * 1.45).tanh * 0.55;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1, 0.25, 1) * Lag.kr(vol, 0.04),
            (Lag.kr(pan, 0.05) + (SinOsc.kr(0.63) * heat * 0.22)).clip(-1, 1)));
    }).add;

    SynthDef(\caatingaTrovao, { |out=0, strength=0.8|
        var crack, body, air, sig;
        crack = EnvGen.ar(Env.perc(0.001, 0.11, 1, -7));
        body = EnvGen.ar(Env.perc(0.009, 0.72, 1, -5), doneAction: 2);
        air = WhiteNoise.ar;
        sig = (HPF.ar(air, 1450) * crack * 1.8)
            + (BPF.ar(BrownNoise.ar, 95, 0.65) * body * 5)
            + (SinOsc.ar(XLine.kr(105, 42, 0.27)) * body * 0.65);
        sig = HPF.ar(sig, 40).tanh * strength * 0.48;
        Out.ar(out, [sig, (sig * 0.8) + (DelayC.ar(sig, 0.025, 0.013) * 0.2)]);
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, wet, sig;
        dry = In.ar(inBus, 2);
        wet = CombC.ar(dry.reverse, 0.22, [0.137, 0.193], Lag.kr(fxDecay, 0.12).clip(0.15, 8));
        wet = AllpassC.ar(wet, 0.06, [0.029, 0.041], 0.45);
        wet = LPF.ar(wet, 2800);
        sig = dry + (wet * Lag.kr(fxMix, 0.08) * 0.5);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;
    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [\inBus, ~masterBus.index,
        \out, 0, \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap]);

    update = { |k, value|
        if([\min1, \max1, \min2, \max2].includes(k)) { value = value.round };
        ~ccVals[k] = value;
        ~buses[k].set(value);
    };
    thunder = { |v| Synth.head(~synthGroup, \caatingaTrovao, [\out, ~masterBus.index, \strength, v]) };
    release = { |id|
        slots.do { |zone| zone.removeAt(id).tryPerform(\set, \gate, 0) };
    };
    play = { |v, n, id, touch=0, only|
        release.(id);
        keys.do { |k, z|
            var args;
            if((only.isNil or: { only == z }) and: { n.inclusivelyBetween(~ccVals[k[4]], ~ccVals[k[5]]) }) {
                args = [\out, ~masterBus.index, \freq, n.midicps, \vel, v,
                    \vol, ~buses[k[0]].asMap, \lpf, ~buses[k[1]].asMap,
                    \hpf, ~buses[k[2]].asMap, \pan, ~buses[k[3]].asMap];
                if(z == 1) { args = args ++ [\shimmer, ~buses[\shimmer].asMap, \touch, touch] };
                slots[z][id] = Synth.head(~synthGroup, defs[z], args);
            };
        };
    };
    MIDIdef.noteOn(\designNoteOn, { |v, n, ch, src|
        var address = [src, ch, n], id;
        if(v > 0) {
            if(n == 23) { thunder.(v / 127) } {
                id = addresses[address] ?? { Ref(address) };
                addresses[address] = id;
                play.(v / 127, n, id, pressure[[src, ch]] ? 0);
            };
        } { release.(addresses.removeAt(address)) };
    }, srcID: ~myUid);
    MIDIdef.noteOff(\designNoteOff, { |v, n, ch, src|
        release.(addresses.removeAt([src, ch, n]));
    }, srcID: ~myUid);
    MIDIdef.touch(\caatingaTouch, { |v, ch, src|
        var p = v / 127;
        pressure[[src, ch]] = p;
        addresses.keysValuesDo { |address, id|
            if((address[0] == src) and: { address[1] == ch }) {
                slots[1][id].tryPerform(\set, \touch, p);
            };
        };
    }, srcID: ~myUid);
    MIDIdef.polytouch(\caatingaPolyTouch, { |v, n, ch, src|
        var id = addresses[[src, ch, n]];
        if(id.notNil) { slots[1][id].tryPerform(\set, \touch, v / 127) };
    }, srcID: ~myUid);
    MIDIdef.cc(\designCC, { |v, num|
        specs.do { |page|
            page.do { |row|
                var k = row[0], x = v / 127, value;
                if(~cc[k] == num) {
                    value = if(row[4] == true) { x.linexp(0, 1, row[2], row[3]) } { x.linlin(0, 1, row[2], row[3]) };
                    update.(k, value);
                    defer { widgets[k].tryPerform(\value_, x) };
                };
            };
        };
        if((num == 64) and: { v >= 64 }) { thunder.(v / 127) };
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var tabs, labels = ["Corda", "Miragem", "Trovoada / FX"];
        soil = Color.fromHexString("#1A1A24");
        ink = Color.fromHexString("#F3D7AD");
        ~mainWin = Window("Caatinga | Sol a Pino", Rect(100, 100, 620, 360));
        ~mainWin.view.background_(soil);
        pages = specs.collect { |rows, z|
            var page = CompositeView(~mainWin, Rect(16, 54, 588, 245));
            rows.do { |row, i|
                var k = row[0], lo = row[2], hi = row[3], y = i * 30, sl;
                StaticText(page, Rect(0, y, 190, 23)).string_(row[1]).stringColor_(ink);
                sl = Slider(page, Rect(195, y, 387, 23));
                widgets[k] = sl;
                sl.value_(if(row[4] == true) { ~ccVals[k].explin(lo, hi, 0, 1) } {
                    ~ccVals[k].linlin(lo, hi, 0, 1)
                });
                sl.action_ { |view|
                    var x = view.value;
                    update.(k, if(row[4] == true) { x.linexp(0, 1, lo, hi) } { x.linlin(0, 1, lo, hi) });
                };
            };
            if(z < 2) {
                Button(page, Rect(0, 214, 185, 26)).states_([["Audition MIDI 60"]]).action_ {
                    var id = Ref.new;
                    play.(0.82, 60, id, 0.25, z);
                    AppClock.sched(0.8, { release.(id); nil });
                };
            };
            page.visible_(z == 0);
            page
        };
        tabs = PopUpMenu(~mainWin, Rect(16, 13, 220, 28)).items_(labels);
        tabs.action_ { |menu| pages.do { |page, i| page.visible_(i == menu.value) } };
        Button(~mainWin, Rect(425, 13, 179, 28))
            .states_([["TROVAO", soil, Color.fromHexString("#ECA05A")]])
            .action_ { thunder.(1) };
        StaticText(~mainWin, Rect(16, 310, 588, 28))
            .string_("Trovao: MIDI 23 / pedal CC64   |   Miragem: CC1 + pressure + velocity")
            .stringColor_(ink);
        ~mainWin.front;
    };
    };
    ~cc[\openGui].value;
};
)


// ROUND 04 | MODE: GENERATE | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)

