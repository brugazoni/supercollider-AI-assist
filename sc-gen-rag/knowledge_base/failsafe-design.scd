// Source: chimichango-carcara-synth.scd [Block 4]
// MODE: design
// THEME: Get the UID safely to lock incoming MIDIdefs
// KEYWORDS: combl, design, freeverb, get, incoming, lock, mididefs, rlpf, safely, saw, sinosc, the, uid
(
// Get the UID safely to lock incoming MIDIdefs
~myUid = if(~targetIn.notNil) { ~targetIn.uid } { nil };

// 1. Setup global control buses for dynamic CC modulation
~fmIndexBus = Bus.control(s, 1);
~fmIndexBus.set(1.5); // Default FM Index

~cutoffBus = Bus.control(s, 1);
~cutoffBus.set(1200); // Default Subtractive Cutoff

// 2. Create an array to keep track of playing polyphonic synths
~notes = Array.newClear(128);

// 3. Global CC Controls (Mod Wheel and Filter Cutoff)
MIDIdef.cc(\chimangoCC, {
	|val, num|
	// CC 1 (Mod Wheel) controls the intelligence/complexity of the FM layer
	if(num == 1) { ~fmIndexBus.set(val.linexp(0, 127, 0.1, 8.0)) };

	// CC 74 controls the earthy subtractive filter cutoff
	if(num == 74) { ~cutoffBus.set(val.linexp(0, 127, 200, 6000)) };
}, srcID: ~myUid);

// 4. Note ON: Instantiate the hybrid synth and store it
MIDIdef.noteOn(\chimangoOn,
	{
		|val, num, chan, src|

		// Safety check: release existing note if re-triggered
		if(~notes[num].notNil) { ~notes[num].set(\gate, 0) };

		~notes[num] = {
			arg fmIndex = 1.5, cutoff = 1200, gate = 1, freqMult = 1, ampMod = 1;
			var freq, amp, env, lagIndex, lagCutoff, mod, fm, sub, mix, panned, echo, verb, out;

			freq = num.midicps * freqMult;
			amp = val.linexp(1, 127, 0.01, 0.25) * ampMod;

			// Lag to prevent CC zipper noise
			lagIndex = Lag.kr(fmIndex, 0.1);
			lagCutoff = Lag.kr(cutoff, 0.1);

			// Raptor-like sharp attack and soaring release
			env = EnvGen.ar(Env.adsr(attackTime: 0.05, decayTime: 0.2, sustainLevel: 0.6, releaseTime: 1.2), gate, doneAction: 2);

			// --- The Raptor's Cry (FM Layer) ---
			// High-frequency vocal intelligence using pure SinOsc
			mod = SinOsc.ar(freq * 2.01) * freq * lagIndex;
			fm = SinOsc.ar(freq + mod);

			// --- Earthy Plumage (Subtractive Layer) ---
			// Warm, grounded sawtooth wave, passed through an RLPF
			sub = Saw.ar(freq * 0.5);
			sub = RLPF.ar(sub, lagCutoff, 0.3);

			// Mix the two distinct layers (FM bypasses the filter)
			mix = (fm * 0.5) + (sub * 0.5);

			// Stereo placement
			panned = Pan2.ar(mix * env * amp, 0);

			// --- Post-Filter Effects (Simulating Puerto Varas environments) ---
			// Spatial echoing
			echo = CombL.ar(panned, 0.3, 0.15, 2.5);

			// Atmospheric depth (100% wet internally)
			verb = FreeVerb.ar(panned + (echo * 0.4), 1.0, 0.85, 0.2);

			// Dynamically mix the dry/echo signal with the wet atmospheric reverb
			out = XFade2.ar(panned + (echo * 0.3), verb, -0.3);

			out;

		}.play(args: [\fmIndex, ~fmIndexBus.asMap, \cutoff, ~cutoffBus.asMap]);
	}, srcID: ~myUid
);

// 5. Note OFF: Find the active synth and release it gracefully
MIDIdef.noteOff(\chimangoOff,
	{
		|val, num, chan, src|
		if(~notes[num].notNil) {
			~notes[num].set(\gate, 0);
			~notes[num] = nil;
		}
	}, srcID: ~myUid
);
)

// Source: design-synth-butterfly-dance-MIDI.scd [Block 3]
// MODE: design
// THEME: A. CONTROL BUSES & INITIAL STATE DICTIONARY
// KEYWORDS: bpf, buses, control, design, dictionary, dynklank, freeverb2, fx_GroupA, fx_GroupB, fx_GroupC, fx_Master, hpf, initial, ringz, rlpf, state, zone1_Drum, zone2_Flicker, zone3_Flute, zone4_Drone, zone5_Pandean, zone6_Flutter
(
s.options.memSize = 131072;
s.boot;

s.waitForBoot({

    // A. CONTROL BUSES & INITIAL STATE DICTIONARY
    ~ccVals = (
        // Volumes (Conservative Headroom)
        vol1: 0.2, vol2: 0.3, vol3: 0.3, vol4: 0.2, vol5: 0.3, vol6: 0.3,
        // Panning Spread
        pan1: -0.2, pan2: 0.0, pan3: 0.2, pan4: 0.0, pan5: 0.0, pan6: 0.0,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0, mute5: 0.0, mute6: 0.0,

        // Key Ranges
        min1: 0, max1: 60, min2: 0, max2: 127, min3: 48, max3: 96,
        min4: 24, max4: 72, min5: 36, max5: 96, min6: 60, max6: 127,

        // Filters (Bracketed)
        hpf1: 20, hpf2: 150, hpf3: 300, hpf4: 80, hpf5: 200, hpf6: 1000,
        lpf1: 800, lpf2: 5000, lpf3: 10000, lpf4: 4000, lpf5: 8000, lpf6: 16000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0, rq5: 1.0, rq6: 1.0,

        // ADSR Defaults
        atk1: 0.01, dec1: 1.0, sus1: 1.0, rls1: 2.0,
        atk2: 0.01, dec2: 0.5, sus2: 0.2, rls2: 0.5,
        atk3: 1.5, dec3: 1.0, sus3: 1.0, rls3: 2.0,
        atk4: 0.8, dec4: 1.0, sus4: 1.0, rls4: 2.5,
        atk5: 2.0, dec5: 1.0, sus5: 1.0, rls5: 3.0,
        atk6: 0.5, dec6: 1.0, sus6: 1.0, rls6: 1.5,

        // Unique FX
        resDecay1: 0.5, grainDens2: 1.0, breathAmt3: 0.0,
        harmShift4: 1.0, formShift5: 1.0, flutterSpd6: 0.1,

        // Global FX (All start at 0.0 wet)
        mixA: 0.0, mixB: 0.0, mixC: 0.0,
        masterVerb: 0.0, masterDelay: 0.0, masterDelTime: 0.5
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // B. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroupA = Group.after(~synthGroup);
    ~fxGroupB = Group.after(~fxGroupA);
    ~fxGroupC = Group.after(~fxGroupB);
    ~masterGroup = Group.after(~fxGroupC);

    ~busA = Bus.audio(s, 2);
    ~busB = Bus.audio(s, 2);
    ~busC = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // C. SYNTHDEFS

    // ZONE 1: Great Drum Resonator (Mono, Physical Modeling)
    SynthDef(\zone1_Drum, { arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.2, pan=(-0.2), mute=0, hpf=20, lpf=800, rq=1, atk=0.01, dec=1.0, sus=1.0, rls=2.0, resDecay=0.5;
        var lagFreq = Lag.kr(freq, 0.2);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exciter = EnvGen.ar(Env.perc(0.001, 0.05)) * PinkNoise.ar;
        var freqs = [1.0, 1.5, 2.3, 3.5, 4.2] * lagFreq;
        var amps = [1.0, 0.6, 0.4, 0.2, 0.1];
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * resDecay;
        var sig = DynKlank.ar(`[freqs, amps, rings], exciter);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 2: Hand Drum Flicker (Poly, Granular/Noise)
    SynthDef(\zone2_Flicker, { arg out=0, freq=261.6, gate=1, vel=0.8, zoneVol=0.3, pan=0, mute=0, hpf=150, lpf=5000, rq=1, atk=0.01, dec=0.5, sus=0.2, rls=0.5, grainDens=1.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var trig = Dust.ar(grainDens);
        var exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.05), trig);
        var sig = Ringz.ar(exciter, freq, 0.1);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig, sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Small Flute Breath (Poly, Subtractive)
    SynthDef(\zone3_Flute, { arg out=0, freq=523.25, gate=1, vel=0.8, zoneVol=0.3, pan=0.2, mute=0, hpf=300, lpf=10000, rq=1, atk=1.5, dec=1.0, sus=1.0, rls=2.0, breathAmt=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var noise = BPF.ar(PinkNoise.ar, freq, 0.1) * breathAmt * 4.0;
        var sig = SinOsc.ar(freq) + noise;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig, sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 4: Great Flute Drone (Mono, FM Synthesis)
    SynthDef(\zone4_Drone, { arg out=0, freq=130.8, gate=1, vel=0.8, zoneVol=0.2, pan=0, mute=0, hpf=80, lpf=4000, rq=1, atk=0.8, dec=1.0, sus=1.0, rls=2.5, harmShift=1.0;
        var lagFreq = Lag.kr(freq, 0.3);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var mod = SinOsc.ar(lagFreq * harmShift) * (harmShift * 300);
        var sig = SinOsc.ar(lagFreq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 5: Pandean Whisper (Poly/Paraphonic-feel, Formant)
    SynthDef(\zone5_Pandean, { arg out=0, freq=349.2, gate=1, vel=0.8, zoneVol=0.3, pan=0, mute=0, hpf=200, lpf=8000, rq=1, atk=2.0, dec=1.0, sus=1.0, rls=3.0, formShift=1.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Formant.ar(freq, freq * formShift, 400);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig, sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 6: Butterfly Flutter (Poly, Additive/Phasor)
    SynthDef(\zone6_Flutter, { arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.3, pan=0, mute=0, hpf=1000, lpf=16000, rq=1, atk=0.5, dec=1.0, sus=1.0, rls=1.5, flutterSpd=0.1;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var flutter = LFSaw.kr(flutterSpd).range(0.2, 1.0);
        var sig = Mix(Pulse.ar(freq * [1.0, 1.01, 0.99], 0.5)) * flutter * 0.3;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig, sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // FX SYNTHS
    SynthDef(\fx_GroupA, { |in, out, mixBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        sig = Compander.ar(sig, sig, 0.5, 1.0, 0.5, 0.01, 0.1);
        sig = sig + (FreeVerb2.ar(sig[0], sig[1], mix, 0.3, 0.8) * mix);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_GroupB, { |in, out, mixBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var chor = DelayC.ar(sig, 0.05, SinOsc.kr([0.5, 0.6]).range(0.01, 0.02));
        sig = sig + (chor * 0.5);
        sig = sig + (FreeVerb2.ar(sig[0], sig[1], mix, 0.6, 0.5) * mix);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_GroupC, { |in, out, mixBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var wide = [sig[0] + (sig[1]*0.5), sig[1] + (sig[0]*0.5)] * 0.7;
        sig = sig + (FreeVerb2.ar(wide[0], wide[1], mix, 0.8, 0.2) * mix);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_Master, { |in, out=0, verbBus, delMixBus, delTimeBus|
        var sig = In.ar(in, 2);
        var vMix = In.kr(verbBus);
        var dMix = In.kr(delMixBus);
        var dTime = Lag.kr(In.kr(delTimeBus), 0.1);
        var del;

        sig = sig + (FreeVerb2.ar(sig[0], sig[1], vMix, 0.9, 0.1) * vMix);
        del = CombC.ar(sig, 2.0, dTime, dTime * 4);
        sig = sig + (del * dMix);

        sig = HPF.ar(sig, 20);
        sig = LPF.ar(sig, 18000);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // D. INSTANTIATE EFFECTS
    ~fxA = Synth(\fx_GroupA, [\in, ~busA, \out, ~masterBus, \mixBus, ~buses.mixA], ~fxGroupA, \addToTail);
    ~fxB = Synth(\fx_GroupB, [\in, ~busB, \out, ~masterBus, \mixBus, ~buses.mixB], ~fxGroupB, \addToTail);
    ~fxC = Synth(\fx_GroupC, [\in, ~busC, \out, ~masterBus, \mixBus, ~buses.mixC], ~fxGroupC, \addToTail);
    ~fxM = Synth(\fx_Master, [\in, ~masterBus, \out, 0, \verbBus, ~buses.masterVerb, \delMixBus, ~buses.masterDelay, \delTimeBus, ~buses.masterDelTime], ~masterGroup, \addToTail);

    // E. SYNTH STATE & MIDI
    ~notes = Array.newClear(128);

    MIDIdef.cc(\kochoMaiCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.matchRegexp("lpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { key == \resDecay1 } { mapped.linexp(0, 1, 0.1, 4.0) }
                    { key == \grainDens2 } { mapped.linexp(0, 1, 1.0, 50.0) }
                    { key == \breathAmt3 } { mapped }
                    { key == \harmShift4 } { mapped.linexp(0, 1, 1.0, 10.0) }
                    { key == \formShift5 } { mapped.linexp(0, 1, 1.0, 10.0) }
                    { key == \flutterSpd6 } { mapped.linexp(0, 1, 0.1, 20.0) }
                    { key == \masterDelTime } { mapped.linexp(0, 1, 0.05, 2.0) }
                    { mapped }; // Default for vol, mixes

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\kochoMaiOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        // ZONE 1 (Mono - Kill previous Z1 synths)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes.do { |arr| if(arr.notNil) { arr.do { |syn| if(syn.defName == \zone1_Drum) { syn.set(\gate, 0) } } } };
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone1_Drum, [
                \out, ~busA, \freq, freq, \vel, vel, \gate, 1, \resDecay, ~buses.resDecay1.asMap,
                \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \hpf, ~buses.hpf1.asMap, \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        // ZONE 2 (Poly)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Flicker, [
                \out, ~busA, \freq, freq, \vel, vel, \gate, 1, \grainDens, ~buses.grainDens2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \hpf, ~buses.hpf2.asMap, \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // ZONE 3 (Poly)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone3_Flute, [
                \out, ~busB, \freq, freq, \vel, vel, \gate, 1, \breathAmt, ~buses.breathAmt3.asMap,
                \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \hpf, ~buses.hpf3.asMap, \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        // ZONE 4 (Mono - Kill previous Z4 synths)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes.do { |arr| if(arr.notNil) { arr.do { |syn| if(syn.defName == \zone4_Drone) { syn.set(\gate, 0) } } } };
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Drone, [
                \out, ~busB, \freq, freq, \vel, vel, \gate, 1, \harmShift, ~buses.harmShift4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \hpf, ~buses.hpf4.asMap, \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };

        // ZONE 5 (Poly)
        if((noteNum >= ~ccVals[\min5]) and: { noteNum <= ~ccVals[\max5] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone5_Pandean, [
                \out, ~busB, \freq, freq, \vel, vel, \gate, 1, \formShift, ~buses.formShift5.asMap,
                \zoneVol, ~buses.vol5.asMap, \pan, ~buses.pan5.asMap, \mute, ~buses.mute5.asMap,
                \hpf, ~buses.hpf5.asMap, \lpf, ~buses.lpf5.asMap, \rq, ~buses.rq5.asMap,
                \atk, ~buses.atk5.asMap, \dec, ~buses.dec5.asMap, \sus, ~buses.sus5.asMap, \rls, ~buses.rls5.asMap
            ], target: ~synthGroup));
        };

        // ZONE 6 (Poly)
        if((noteNum >= ~ccVals[\min6]) and: { noteNum <= ~ccVals[\max6] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone6_Flutter, [
                \out, ~busC, \freq, freq, \vel, vel, \gate, 1, \flutterSpd, ~buses.flutterSpd6.asMap,
                \zoneVol, ~buses.vol6.asMap, \pan, ~buses.pan6.asMap, \mute, ~buses.mute6.asMap,
                \hpf, ~buses.hpf6.asMap, \lpf, ~buses.lpf6.asMap, \rq, ~buses.rq6.asMap,
                \atk, ~buses.atk6.asMap, \dec, ~buses.dec6.asMap, \sus, ~buses.sus6.asMap, \rls, ~buses.rls6.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\kochoMaiOff, { |vel, noteNum|
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };
    }, srcID: ~myUid);

    "kocho-Mai Butterfly Ensemble Initialized.".postln;
});
)

// Source: design-synth-butterfly-dance-MIDI.scd [Block 4]
// MODE: design
// THEME: STEP 4: PAGINATED GUI GENERATION
// KEYWORDS: design, generation, gui, hpf, paginated, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(6);
    var tabButtons = Array.newClear(6);
    var zoneNames = ["1: G. Drum", "2: H. Drum", "3: S. Flute", "4: G. Flute", "5: Pandean", "6: Flutter"];

    if(~kochoWin.notNil and: { ~kochoWin.isClosed.not }) { ~kochoWin.close };
    ~ui = ();

    ~kochoWin = Window("kocho-Mai Butterfly Ensemble", Rect(100, 100, 460, 800));
    ~kochoWin.view.background = Color.fromHexString("#2A2226");

    ~tabContainer = CompositeView(~kochoWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 2@0));
    ~pagesContainer = CompositeView(~kochoWin, Rect(15, 65, 430, 540));
    ~fxContainer = CompositeView(~kochoWin, Rect(15, 615, 430, 160));

    // --- 1. TAB CONTROLS ---
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#FFB6C1"), Color.gray(0.3));
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    zoneNames.do { |name, i|
        tabButtons[i] = Button(~tabContainer, 70@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // --- 2. PAGINATED ZONE BUILDER ---
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.8)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.fromHexString("#FFB6C1")).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@8).background_(Color.gray(0.3));

        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.green(0.8));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.green(0.8));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.green(0.8));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.green(0.8));

        extraKnobs.value(box, kSize);
    };

    makeZone.value("Great Drum", 1, 0, { |box, kSize|
        ~ui[\resDecay1] = EZKnob(box, kSize, "ResDec " ++ ~cc[\resDecay1], ControlSpec(0.1, 4.0, \exp), { |kn| ~buses.resDecay1.set(kn.value); ~ccVals[\resDecay1] = kn.value; }, ~ccVals[\resDecay1]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });
    makeZone.value("Hand Drum", 2, 1, { |box, kSize|
        ~ui[\grainDens2] = EZKnob(box, kSize, "GrnDen " ++ ~cc[\grainDens2], ControlSpec(1.0, 50.0, \exp), { |kn| ~buses.grainDens2.set(kn.value); ~ccVals[\grainDens2] = kn.value; }, ~ccVals[\grainDens2]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });
    makeZone.value("Small Flute", 3, 2, { |box, kSize|
        ~ui[\breathAmt3] = EZKnob(box, kSize, "Breath " ++ ~cc[\breathAmt3], \amp, { |kn| ~buses.breathAmt3.set(kn.value); ~ccVals[\breathAmt3] = kn.value; }, ~ccVals[\breathAmt3]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });
    makeZone.value("Great Flute", 4, 3, { |box, kSize|
        ~ui[\harmShift4] = EZKnob(box, kSize, "HrmShf " ++ ~cc[\harmShift4], ControlSpec(1.0, 10.0, \exp), { |kn| ~buses.harmShift4.set(kn.value); ~ccVals[\harmShift4] = kn.value; }, ~ccVals[\harmShift4]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });
    makeZone.value("Pandean", 5, 4, { |box, kSize|
        ~ui[\formShift5] = EZKnob(box, kSize, "FrmShf " ++ ~cc[\formShift5], ControlSpec(1.0, 10.0, \exp), { |kn| ~buses.formShift5.set(kn.value); ~ccVals[\formShift5] = kn.value; }, ~ccVals[\formShift5]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });
    makeZone.value("Flutter", 6, 5, { |box, kSize|
        ~ui[\flutterSpd6] = EZKnob(box, kSize, "FlutSp " ++ ~cc[\flutterSpd6], ControlSpec(0.1, 20.0, \exp), { |kn| ~buses.flutterSpd6.set(kn.value); ~ccVals[\flutterSpd6] = kn.value; }, ~ccVals[\flutterSpd6]).setColors(stringColor: Color.fromHexString("#FFB6C1"));
    });

    switchTab.value(0);

    // --- 3. BOTTOM: GLOBAL FX ---
    ~fxContainer.background_(Color.gray(0.12, 0.4)).decorator_(FlowLayout(Rect(0,0,430,160), 15@10, 10@10));
    StaticText(~fxContainer, 400@20).string_("ENSEMBLE EFFECTS").stringColor_(Color.fromHexString("#FFB6C1")).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\mixA] = EZSlider(~fxContainer, 190@30, "GrpA Mx " ++ ~cc[\mixA], \amp, { |sl| ~buses.mixA.set(sl.value); ~ccVals[\mixA] = sl.value; }, ~ccVals[\mixA], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\masterVerb] = EZSlider(~fxContainer, 190@30, "M.Verb " ++ ~cc[\masterVerb], \amp, { |sl| ~buses.masterVerb.set(sl.value); ~ccVals[\masterVerb] = sl.value; }, ~ccVals[\masterVerb], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\mixB] = EZSlider(~fxContainer, 190@30, "GrpB Mx " ++ ~cc[\mixB], \amp, { |sl| ~buses.mixB.set(sl.value); ~ccVals[\mixB] = sl.value; }, ~ccVals[\mixB], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\masterDelay] = EZSlider(~fxContainer, 190@30, "M.Dly Mx " ++ ~cc[\masterDelay], \amp, { |sl| ~buses.masterDelay.set(sl.value); ~ccVals[\masterDelay] = sl.value; }, ~ccVals[\masterDelay], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\mixC] = EZSlider(~fxContainer, 190@30, "GrpC Mx " ++ ~cc[\mixC], \amp, { |sl| ~buses.mixC.set(sl.value); ~ccVals[\mixC] = sl.value; }, ~ccVals[\mixC], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\masterDelTime] = EZSlider(~fxContainer, 190@30, "M.Dly Tm " ++ ~cc[\masterDelTime], ControlSpec(0.05, 2.0, \exp), { |sl| ~buses.masterDelTime.set(sl.value); ~ccVals[\masterDelTime] = sl.value; }, ~ccVals[\masterDelTime], labelWidth: 80).setColors(stringColor: Color.white);

    ~kochoWin.front;

    // --- 4. DATA POLLING ---
    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~kochoWin.onClose = {
        ~guiRoutine.stop; ~kochoWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-butterfly-dance-MIDI.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~kochoWin.notNil and: { ~kochoWin.isClosed.not }) { ~kochoWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do(_.set(\gate, 0)) } });
    ~notes = nil;
};

~fxA.free; ~fxB.free; ~fxC.free; ~fxM.free;
~buses.keysValuesDo { |key, bus| bus.free };
~busA.free; ~busB.free; ~busC.free; ~masterBus.free;
~synthGroup.free; ~fxGroupA.free; ~fxGroupB.free; ~fxGroupC.free; ~masterGroup.free;

"kocho-Mai cleanup complete.".postln;
)

// Source: design-synth-dominostein-MIDI.scd [Block 3]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, freeverb2, fx_GroupReverbDelay, fx_Master, hpf, rlpf, saw, sinosc, zone1_Lebkuchen, zone2_Jelly, zone3_Marzipan, zone4_Chocolate
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. BUFFERS
    ~grainBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~grainBuf.sine1([1.0, 0.5, 0.25, 0.125], true, true, true);
    s.sync;

    ~wtBuf = Buffer.allocConsecutive(2, s, 2048, 1);
    s.sync;
    ~wtBuf[0].sine1([1], true, true, true); // Sine
    ~wtBuf[1].sine1((1..10).reciprocal, true, true, true); // Saw
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Adjusted volumes for ample headroom
        vol1: 0.2, vol2: 0.2, vol3: 0.2, vol4: 0.3,
        pan1: -0.2, pan2: 0.15, pan3: 0.0, pan4: 0.0,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Frequency bracketed key ranges
        min1: 0, max1: 127,
        min2: 0, max2: 127,
        min3: 0, max3: 127,
        min4: 0, max4: 127,

        lpf1: 8000, lpf2: 6000, lpf3: 10000, lpf4: 800,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 200, hpf2: 150, hpf3: 80, hpf4: 40,

        // ADSR Defaults
        atk1: 0.1, dec1: 0.3, sus1: 0.7, rls1: 0.5,
        atk2: 0.05, dec2: 0.2, sus2: 0.6, rls2: 0.8,
        atk3: 0.8, dec3: 0.5, sus3: 0.8, rls3: 2.0,
        atk4: 0.1, dec4: 0.3, sus4: 0.9, rls4: 1.0,

        // Specific Mods & Unique FX
        spice1: 0.0, wobble2: 0.0, glide3: 0.0, depth4: 0.0,

        // Global FX (Mixes at 0.0, Drive neutral at 1.0, Tone flat at 0.5)
        verbMix: 0.0, verbDec: 0.5, dlyMix: 0.0, dlyFb: 0.5, drive: 1.0, tone: 0.5
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS

    // GROUP FX: Reverb & Delay
    SynthDef(\fx_GroupReverbDelay, { |in, out, verbMixBus, verbDecBus, dlyMixBus, dlyFbBus|
        var sig = In.ar(in, 2);
        var verbMix = In.kr(verbMixBus);
        var verb = FreeVerb2.ar(sig[0], sig[1], verbMix, In.kr(verbDecBus), 0.5);
        var dlyMix = In.kr(dlyMixBus);
        var dlyFb = In.kr(dlyFbBus).linexp(0, 1, 0.1, 4.0);
        var dly = CombL.ar(verb, 1.0, [0.33, 0.44], dlyFb);
        Out.ar(out, verb + (dly * dlyMix));
    }).add;

    // MASTER FX: Drive, Tone (Tilt EQ), Limiter
    SynthDef(\fx_Master, { |in, out=0, driveBus, toneBus|
        var sig = In.ar(in, 2);
        var drive = In.kr(driveBus);
        var tone = In.kr(toneBus);
        var low, high;

        // Master Drive
        sig = (sig * drive).tanh / drive.max(1);

        // Master Tone (Tilt EQ Approximation around 800Hz)
        low = LPF.ar(sig, 800) * (1.0 - tone).linexp(0, 1, 0.5, 2.0);
        high = HPF.ar(sig, 800) * tone.linexp(0, 1, 0.5, 2.0);
        sig = low + high;

        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Lebkuchen Crumb Base (Granular)
    SynthDef(\zone1_Lebkuchen, { arg out=0, freq=440, gate=1, vel=0.8, bufnum, spice=0,
        vol=0.2, pan= -0.2, mute=0, atk=0.1, dec=0.3, sus=0.7, rls=0.5, hpf=200, lpf=8000, rq=1;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var trigRate = spice.linexp(0, 1, 5, 50);
        var trig = Impulse.ar(trigRate);
        var pos = LFNoise2.kr(0.1).range(0, 1);
        var rate = 1.0 + (spice * LFNoise1.kr(10).range(-0.5, 0.5));
        var sig = GrainBuf.ar(1, trig, 1.5/trigRate, bufnum, rate, pos, 2, 0);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * vol * (1 - mute)));
    }).add;

    // ZONE 2: Jelly Core (FM)
    SynthDef(\zone2_Jelly, { arg out=0, freq=440, gate=1, vel=0.8, wobble=0,
        vol=0.2, pan=0.15, mute=0, atk=0.05, dec=0.2, sus=0.6, rls=0.8, hpf=150, lpf=6000, rq=1;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var lfo = SinOsc.kr(wobble.linexp(0, 1, 0.1, 5)) * wobble;
        var mod = SinOsc.ar(freq * 2) * freq * (1 + (lfo * 2));
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * vol * (1 - mute)));
    }).add;

    // ZONE 3: Marzipan Smoothness (Wavetable)
    SynthDef(\zone3_Marzipan, { arg out=0, freq=440, gate=1, vel=0.8, bufnum, glide=0,
        vol=0.2, pan=0, mute=0, atk=0.8, dec=0.5, sus=0.8, rls=2.0, hpf=80, lpf=10000, rq=1;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var lfo = SinOsc.kr(glide.linexp(0, 1, 0.05, 2));
        var phase = glide * lfo * pi;
        var sig = COsc.ar(bufnum, freq * [0.99, 1.01], 1.0 + phase);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * vel * vol * (1 - mute)));
    }).add;

    // ZONE 4: Dark Chocolate Shell (Subtractive, Monophonic with Portamento)
    SynthDef(\zone4_Chocolate, { arg out=0, freq=65.4, gate=1, vel=0.8, depth=0,
        vol=0.3, pan=0, mute=0, atk=0.1, dec=0.3, sus=0.9, rls=1.0, hpf=40, lpf=800, rq=1;
        var lagFreq = Lag.kr(freq, 0.1);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Saw.ar(lagFreq) + Pulse.ar(lagFreq * 0.5, 0.5);
        var fold = sin(sig * depth.linexp(0, 1, 1, 5)) * 0.5;
        sig = SelectX.ar(depth, [sig, fold]);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf * depth.linexp(0, 1, 1.0, 0.2), rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * vol * (1 - mute)));
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~groupFx = Synth(\fx_GroupReverbDelay, [
        \in, ~groupBus, \out, ~masterBus,
        \verbMixBus, ~buses.verbMix, \verbDecBus, ~buses.verbDec,
        \dlyMixBus, ~buses.dlyMix, \dlyFbBus, ~buses.dlyFb
    ], ~fxGroup, \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus, \out, 0,
        \driveBus, ~buses.drive, \toneBus, ~buses.tone
    ], ~masterGroup, \addToTail);

    // F. SYNTH STATE & MIDI
    ~notes = Array.newClear(128);
    ~chocoNotes = [];
    ~chocoSynth = nil;

    MIDIdef.cc(\dominoCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { key == \drive } { mapped.linexp(0, 1, 1.0, 10.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\dominoOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Polyphonic Zones (1, 2, 3)
        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone1_Lebkuchen, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \bufnum, ~grainBuf, \spice, ~buses.spice1.asMap,
                \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Jelly, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \wobble, ~buses.wobble2.asMap,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone3_Marzipan, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \bufnum, ~wtBuf[0].bufnum, \glide, ~buses.glide3.asMap,
                \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        // Monophonic Zone (4)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~chocoNotes = ~chocoNotes.add(noteNum);
            if(~chocoSynth.isNil) {
                ~chocoSynth = Synth(\zone4_Chocolate, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \depth, ~buses.depth4.asMap,
                    \vol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                    \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                    \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
                ], target: ~synthGroup);
            } {
                ~chocoSynth.set(\freq, freq, \gate, 1);
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\dominoOff, { |vel, noteNum|
        // Polyphonic Release
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };

        // Monophonic Release Track
        if(~chocoNotes.includes(noteNum)) {
            ~chocoNotes.remove(noteNum);
            if(~chocoNotes.size > 0) {
                ~chocoSynth.set(\freq, ~chocoNotes.last.midicps);
            } {
                if(~chocoSynth.notNil) {
                    ~chocoSynth.set(\gate, 0);
                    ~chocoSynth = nil;
                };
            };
        };
    }, srcID: ~myUid);

    "Dominostein Ensemble Engine Initialized.".postln;
});
)

// Source: design-synth-dominostein-MIDI.scd [Block 4]
// MODE: design
// THEME: FIX: Added .notNil checks in the polling loop to prevent EZSlider/EZKnob from attempting to cast nil to float
// KEYWORDS: added, attempting, cast, checks, design, ezknob, ezslider, fix, float, hpf, loop, nil, notnil, polling, prevent, the
(
// FIX: Added .notNil checks in the polling loop to prevent EZSlider/EZKnob from attempting to cast nil to float
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(4);
    var tabButtons = Array.newClear(4);

    if(~dominoWin.notNil and: { ~dominoWin.isClosed.not }) { ~dominoWin.close };
    ~ui = ();

    ~dominoWin = Window("Dominostein Ensemble", Rect(100, 100, 460, 800));
    ~dominoWin.view.background = Color.fromHexString("#2C1D11");

    ~tabContainer = CompositeView(~dominoWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 10@0));
    ~pagesContainer = CompositeView(~dominoWin, Rect(15, 65, 430, 540));
    ~fxContainer = CompositeView(~dominoWin, Rect(15, 615, 430, 160));

    // --- 1. TAB CONTROLS ---
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D2A679"), Color.gray(0.3));
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["LEBKUCHEN", "JELLY", "MARZIPAN", "CHOCOLATE"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 95@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // --- 2. PAGINATED ZONE BUILDER ---
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 75@90;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.8)).decorator_(FlowLayout(box.bounds, 15@15, 10@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        // Header & Mute
        StaticText(box, 230@30).string_("LAYER " ++ pref ++ ": " ++ name).stringColor_(Color.fromHexString("#F4D03F")).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        // Horizontal Mix & Mapping
        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@8).background_(Color.gray(0.3)); // Divider

        // Filters
        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        StaticText(box, 390@8).background_(Color.gray(0.3)); // Divider

        // Envelopes & Unique FX
        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#A9DFBF"));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#A9DFBF"));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#A9DFBF"));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#A9DFBF"));

        extraKnobs.value(box, kSize);
    };

    // Inject unique UI controls
    makeZone.value("Lebkuchen Crumb Base", 1, 0, { |box, kSize|
        ~ui[\spice1] = EZKnob(box, kSize, "Spice " ++ ~cc[\spice1], \amp, { |kn| ~buses.spice1.set(kn.value); ~ccVals[\spice1] = kn.value; }, ~ccVals[\spice1]).setColors(stringColor: Color.fromHexString("#F39C12"));
    });

    makeZone.value("Jelly Core", 2, 1, { |box, kSize|
        ~ui[\wobble2] = EZKnob(box, kSize, "Wobble " ++ ~cc[\wobble2], \amp, { |kn| ~buses.wobble2.set(kn.value); ~ccVals[\wobble2] = kn.value; }, ~ccVals[\wobble2]).setColors(stringColor: Color.fromHexString("#E74C3C"));
    });

    makeZone.value("Marzipan Smoothness", 3, 2, { |box, kSize|
        ~ui[\glide3] = EZKnob(box, kSize, "Glide " ++ ~cc[\glide3], \amp, { |kn| ~buses.glide3.set(kn.value); ~ccVals[\glide3] = kn.value; }, ~ccVals[\glide3]).setColors(stringColor: Color.fromHexString("#F1C40F"));
    });

    makeZone.value("Dark Chocolate Shell", 4, 3, { |box, kSize|
        ~ui[\depth4] = EZKnob(box, kSize, "Depth " ++ ~cc[\depth4], \amp, { |kn| ~buses.depth4.set(kn.value); ~ccVals[\depth4] = kn.value; }, ~ccVals[\depth4]).setColors(stringColor: Color.fromHexString("#8E44AD"));
    });

    switchTab.value(0);

    // --- 3. BOTTOM: GLOBAL FX ---
    ~fxContainer.background_(Color.gray(0.1, 0.4)).decorator_(FlowLayout(Rect(0,0,430,160), 15@10, 10@8));
    StaticText(~fxContainer, 400@20).string_("GLOBAL ENSEMBLE EFFECTS").stringColor_(Color.fromHexString("#F4D03F")).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\verbMix] = EZSlider(~fxContainer, 190@35, "Verb Mix (CC" ++ ~cc[\verbMix] ++ ")", \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 105).setColors(stringColor: Color.white);
    ~ui[\verbDecay] = EZSlider(~fxContainer, 190@35, "Verb Dec (CC" ++ ~cc[\verbDecay] ++ ")", \amp, { |sl| ~buses.verbDecay.set(sl.value); ~ccVals[\verbDecay] = sl.value; }, ~ccVals[\verbDecay], labelWidth: 105).setColors(stringColor: Color.white);
    ~ui[\dlyMix] = EZSlider(~fxContainer, 190@35, "Dly Mix (CC" ++ ~cc[\dlyMix] ++ ")", \amp, { |sl| ~buses.dlyMix.set(sl.value); ~ccVals[\dlyMix] = sl.value; }, ~ccVals[\dlyMix], labelWidth: 105).setColors(stringColor: Color.white);
    ~ui[\dlyFb] = EZSlider(~fxContainer, 190@35, "Dly Fb (CC" ++ ~cc[\dlyFb] ++ ")", \amp, { |sl| ~buses.dlyFb.set(sl.value); ~ccVals[\dlyFb] = sl.value; }, ~ccVals[\dlyFb], labelWidth: 105).setColors(stringColor: Color.white);
    ~ui[\drive] = EZSlider(~fxContainer, 190@35, "Drive (CC" ++ ~cc[\drive] ++ ")", ControlSpec(1.0, 10.0, \exp), { |sl| ~buses.drive.set(sl.value); ~ccVals[\drive] = sl.value; }, ~ccVals[\drive], labelWidth: 105).setColors(stringColor: Color.white);
    ~ui[\tone] = EZSlider(~fxContainer, 190@35, "Tone (CC" ++ ~cc[\tone] ++ ")", \amp, { |sl| ~buses.tone.set(sl.value); ~ccVals[\tone] = sl.value; }, ~ccVals[\tone], labelWidth: 105).setColors(stringColor: Color.white);

    ~dominoWin.front;

    // --- 4. DATA POLLING ---
    ~guiRoutine = Routine({
        loop {
            if(~ccVals.notNil) {
                ~ui.keysValuesDo { |key, widget|
                    var pref;
                    if(widget.notNil) {
                        if(key.asString.contains("range")) {
                            pref = key.asString.last.asString;
                            if(~ccVals[("min"++pref).asSymbol].notNil and: { ~ccVals[("max"++pref).asSymbol].notNil }) {
                                widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                            };
                        } {
                            if(~ccVals[key].notNil) {
                                widget.value = ~ccVals[key];
                            };
                        };
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~dominoWin.onClose = {
        ~guiRoutine.stop; ~dominoWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-dominostein-MIDI.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~dominoWin.notNil and: { ~dominoWin.isClosed.not }) { ~dominoWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do(_.set(\gate, 0)) } });
    ~notes = nil;
};

if(~chocoSynth.notNil) {
    ~chocoSynth.set(\gate, 0);
    ~chocoSynth = nil;
};

~groupFx.free; ~masterFx.free;
~buses.keysValuesDo { |key, bus| bus.free };
~groupBus.free; ~masterBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

if(~wtBuf.notNil) { ~wtBuf.do(_.free); ~wtBuf = nil; };
if(~grainBuf.notNil) { ~grainBuf.free };

"Dominostein Ensemble cleanup complete.".postln;
)

// Source: design-synth-example.scd [Block 1]
// MODE: design
// THEME: PASTE YOUR DEVICE NAME HERE:
// KEYWORDS: design, device, here, name, paste, your
(
// PASTE YOUR DEVICE NAME HERE:
var targetDeviceName = "loopMIDI Port";

~myInDevice = MIDIClient.sources.detect { |src| src.device == targetDeviceName };

~outIndex = MIDIClient.destinations.indexOf(
    MIDIClient.destinations.detect { |dest| dest.device == targetDeviceName }
);

// Connect MIDI In
if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    "MIDI IN connected successfully to: ".post; ~myInDevice.device.postln;

    // Store the UID globally so the Synth block can use it
    ~myUid = ~myInDevice.uid;
} {
    "Warning: MIDI IN device not found! Check the name string.".warn;
    ~myUid = nil;
};

// Connect MIDI Out
if(~outIndex.notNil) {
    ~mOut = MIDIOut(~outIndex);
    "MIDI OUT connected successfully.".postln;
} {
    "Warning: MIDI OUT device not found!".warn;
};
)

// Source: design-synth-example.scd [Block 2]
// MODE: design
// THEME: Wait for the server to boot before proceeding
// KEYWORDS: before, boot, design, for, proceeding, pulse, rlpf, server, the, wait
(
s.boot;

// Wait for the server to boot before proceeding
s.waitForBoot({

    // --- SYNTH STATE & BUSES ---
    // Array to store active Synth instances for polyphony
    ~notes = Array.newClear(128);

    // Control Bus for filter cutoff
    ~filterCutoffBus = Bus.control(s, 1);
    ~filterCutoffBus.set(5000); // Default CC value


    // --- MIDI CONTROLS (LOCKED TO ~myUid) ---
    // CC 74: Filter Cutoff
    MIDIdef.cc(\polySynthFilterCutoff, { |value, ccNum, channel, src|
        var mappedCutoff = value.linlin(0, 127, 80, 10000);
        ~filterCutoffBus.set(mappedCutoff);
    }, ccNum: 74, srcID: ~myUid);


    // Note ON: Instantiate the inline synth and store it
    MIDIdef.noteOn(\polySynthOn, { |velocity, noteNum, channel, src|
        var freq = noteNum.midicps;
        var amp = velocity / 127.0;

        // Safety check: release existing note if re-triggered
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].set(\gate, 0);
        };

        // Compile and play the synth inline
        ~notes[noteNum] = {
            arg freq=440, amp=0.5, gate=1,
            attack=0.01, decay=0.1, sustain=0.8, release=0.5,
            osc2Detune=0.002, pulseWidth=0.5, filterCutoff=5000,
            filterRes=0.1, pan=0.0;

            var env, osc1, osc2, mixedSig, filteredSig, panned;
            var cutoffLagged;

            // Smooth CC changes
            cutoffLagged = Lag.kr(filterCutoff, 0.02);

            // Oscillators
            osc1 = Pulse.ar(freq, pulseWidth);
            osc2 = Pulse.ar(freq * (1 + osc2Detune), pulseWidth);
            mixedSig = (osc1 + osc2) * 0.4;

            // Filter
            filteredSig = RLPF.ar(mixedSig, cutoffLagged, filterRes);

            // ADSR Envelope
            env = EnvGen.ar(Env.adsr(attack, decay, sustain, release), gate, doneAction: 2);

            // Panning & output formatting
            panned = Pan2.ar(filteredSig * env * amp, pan);

            panned;

        }.play(args: [
            \freq, freq,
            \amp, amp,
            \gate, 1,
            \filterCutoff, ~filterCutoffBus.asMap,
            \pan, (noteNum - 60) / 36.0.clip(-1.0, 1.0)
        ]);

    }, srcID: ~myUid);


    // Note OFF: Find the active synth and release it gracefully
    MIDIdef.noteOff(\polySynthOff, { |velocity, noteNum, channel, src|
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].set(\gate, 0); // Trigger release
            ~notes[noteNum] = nil;        // Clear reference
        };
    }, srcID: ~myUid);

    "PolySynth initialized and locked to UID: ".post; ~myUid.postln;
});
)

// Source: design-synth-example.scd [Block 3]
// MODE: design
// THEME: Free all MIDIdef functions
// KEYWORDS: all, design, free, functions, mididef
(
// Free all MIDIdef functions
MIDIdef.noteOn(\polySynthOn).free;
MIDIdef.noteOff(\polySynthOff).free;
MIDIdef.cc(\polySynthFilterCutoff).free;

// Release any currently active synths
if(~notes.notNil) {
    ~notes.do({ |synth, i|
        if(synth.notNil) {
            synth.set(\gate, 0);
        }
    });
    ~notes = nil;
};

// Free the control bus
if(~filterCutoffBus.notNil) {
    ~filterCutoffBus.free;
    ~filterCutoffBus = nil;
};

"PolySynth cleanup complete: MIDIdefs, active synths, and control buses have been freed.".postln;
)

// Source: design-synth-ragu-OSC.scd [Block 3]
// MODE: design
// THEME: A. CONTROL BUSES & STATE DICTIONARY
// KEYWORDS: bpf, buses, control, design, dictionary, fold, freeverb2, fx_GroupComp, fx_GroupVerb, fx_MasterDelay, fx_MasterEQ, fx_MasterLimiter, hpf, rlpf, saw, state, zone1_Meat, zone2_Tomato, zone3_Sauce, zone4_Pasta
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Volumes set to provide headroom
        vol1: 0.25, vol2: 0.3, vol3: 0.2, vol4: 0.15,
        pan1: 0.0, pan2: 0.15, pan3: 0.0, pan4: 0.0,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 48,
        min2: 49, max2: 72,
        min3: 36, max3: 96,
        min4: 73, max4: 127,

        // Filter Bracketing
        lpf1: 800, lpf2: 5000, lpf3: 10000, lpf4: 18000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 150, hpf3: 100, hpf4: 1000,

        // ADSR Defaults
        atk1: 0.5, dec1: 1.0, sus1: 1.0, rls1: 2.0,
        atk2: 0.1, dec2: 0.5, sus2: 0.7, rls2: 1.0,
        atk3: 2.0, dec3: 1.0, sus3: 1.0, rls3: 3.0,
        atk4: 0.01, dec4: 0.2, sus4: 0.0, rls4: 0.2,

        // Unique FX Default States
        maillard1: 0.0, zest2: 0.0, density3: 0.0, grains4: 0.0,

        // Global FX Default States (CRITICAL: Mixes at 0.0)
        verbMix: 0.0, verbDecay: 0.5,
        compThresh: 0.25, compRatio: 1.0, // Thresh 0.25 = -12dB, Ratio 1.0 = 1:1
        eqFreq: 1000.0, eqGain: 0.0,
        delayMix: 0.0, delayTime: 0.1
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // B. AUDIO ROUTING GROUPS & BUSES
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~verbBus = Bus.audio(s, 2);
    ~compBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);
    ~eqBus = Bus.audio(s, 2);
    ~delayBus = Bus.audio(s, 2);

    // C. SYNTHDEFS

    // FX: Stew Pot Reverb
    SynthDef(\fx_GroupVerb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        var verb = FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.3);
        Out.ar(out, verb);
    }).add;

    // FX: Slow Cooker Compressor
    SynthDef(\fx_GroupComp, { |in, out, threshBus, ratioBus|
        var sig = In.ar(in, 2);
        var slope = 1.0 / max(1.0, In.kr(ratioBus));
        var comp = Compander.ar(sig, sig, In.kr(threshBus), 1.0, slope, 0.01, 0.1);
        Out.ar(out, comp);
    }).add;

    // FX: Master Mid-Range EQ
    SynthDef(\fx_MasterEQ, { |in, out, freqBus, gainBus|
        var sig = In.ar(in, 2);
        var eq = BPeakEQ.ar(sig, In.kr(freqBus), 1.0, In.kr(gainBus));
        Out.ar(out, eq);
    }).add;

    // FX: Steam Haze Delay
    SynthDef(\fx_MasterDelay, { |in, out, mixBus, timeBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var del = CombC.ar(sig, 1.0, In.kr(timeBus), 1.5);
        Out.ar(out, XFade2.ar(sig, del, mix * 2 - 1));
    }).add;

    // FX: Master Limiter
    SynthDef(\fx_MasterLimiter, { |in, out=0|
        var sig = In.ar(in, 2);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Braised Meat Base (Monophonic, Subtractive, Wavefolder)
    SynthDef(\zone1_Meat, {
        arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0,
            lpf=800, rq=1, hpf=20, atk=0.5, dec=1.0, sus=1.0, rls=2.0, maillard=0.0;
        var lagFreq = Lag.kr(freq, 0.1);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var osc1 = Saw.ar(lagFreq);
        var osc2 = Pulse.ar(lagFreq * 0.99, 0.5);
        var sig = (osc1 + osc2) * 0.5;
        // Maillard Reaction: Wavefolding saturation
        sig = Fold.ar(sig * (1 + (maillard * 4.0)), -0.8, 0.8);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 2: Tomato Purée Core (Polyphonic, FM, Zest Modulation)
    SynthDef(\zone2_Tomato, {
        arg out=0, freq=261.6, gate=1, vel=0.8, zoneVol=0.3, pan=0.15, mute=0,
            lpf=5000, rq=1, hpf=150, atk=0.1, dec=0.5, sus=0.7, rls=1.0, zest=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Zest adds acidic LFO movement to the FM index
        var modLfo = SinOsc.kr(zest.linexp(0, 1, 0.1, 10)) * zest * 3.0;
        var mod = SinOsc.ar(freq * 2.01) * freq * (1.5 + modLfo);
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Thickening Sauce Texture (Paraphonic, Granular/Noise)
    SynthDef(\zone3_Sauce, {
        arg out=0, freq=130.8, gate=1, vel=0.8, zoneVol=0.2, pan=0, mute=0,
            lpf=10000, rq=1, hpf=100, atk=2.0, dec=1.0, sus=1.0, rls=3.0, density=0.0;
        var lagFreq = Lag.kr(freq, 0.5);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Simmer Density controls trigger rate and noise amount
        var trig = Dust.ar(density.linexp(0, 1, 2, 60));
        var exciter = PinkNoise.ar * Decay.ar(trig, 0.05);
        var body = Resonz.ar(exciter, lagFreq * [1, 1.5, 2.0], 0.1).sum;
        var wash = WhiteNoise.ar * density * 0.1;
        var sig = body + wash;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Spread wide using Balance2
        Out.ar(out, Balance2.ar(sig, sig, pan, env * zoneVol * (1 - mute) * 4.0));
    }).add;

    // ZONE 4: Pasta & Bubbles Detail (Polyphonic, Percussive Noise)
    SynthDef(\zone4_Pasta, {
        arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.15, pan=0, mute=0,
            lpf=18000, rq=1, hpf=1000, atk=0.01, dec=0.2, sus=0.0, rls=0.2, grains=0.0;
        // Pasta grains lengthens the decay to simulate larger bubbles
        var actualDec = dec + (grains * 0.5);
        var actualRls = rls + (grains * 0.5);
        var env = EnvGen.kr(Env.adsr(atk, actualDec, sus, actualRls), gate, doneAction: 2);
        var sig = BPF.ar(WhiteNoise.ar, freq, 0.1);
        // Random pan per note within a narrow field
        var randPan = pan + Rand(-0.3, 0.3);
        Out.ar(out, Pan2.ar(sig, randPan, env * vel * zoneVol * 15.0 * (1 - mute)));
    }).add;

    s.sync;

    // D. INSTANTIATE EFFECTS
    ~verbFx = Synth(\fx_GroupVerb, [\in, ~groupBus, \out, ~verbBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~compFx = Synth(\fx_GroupComp, [\in, ~verbBus, \out, ~masterBus, \threshBus, ~buses.compThresh, \ratioBus, ~buses.compRatio], ~fxGroup, \addToTail);

    ~eqFx = Synth(\fx_MasterEQ, [\in, ~masterBus, \out, ~delayBus, \freqBus, ~buses.eqFreq, \gainBus, ~buses.eqGain], ~masterGroup, \addToTail);
    ~delayFx = Synth(\fx_MasterDelay, [\in, ~delayBus, \out, ~compBus, \mixBus, ~buses.delayMix, \timeBus, ~buses.delayTime], ~masterGroup, \addToTail);
    ~limiterFx = Synth(\fx_MasterLimiter, [\in, ~compBus, \out, 0], ~masterGroup, \addToTail);

    // E. SYNTH STATE & OSC
    ~notes = Array.newClear(128); // Polyphonic tracking (Zones 2 & 4)
    ~z1ActiveNotes = []; // Monophonic tracking (Zone 1)
    ~z3ActiveNotes = []; // Paraphonic tracking (Zone 3)
    ~z1Synth = nil;
    ~z3Synth = nil;

    OSCdef(\globalCC, { |msg|
        var num = msg[1].asInteger;
        var val = msg[2].asFloat;
        var mapped = val / 127.0;

        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { key == \verbDecay } { mapped.linlin(0, 1, 0.1, 5.0) }
                    { key == \compThresh } { mapped.linexp(0, 1, 0.001, 1.0) } // -60dB to 0dB amplitude
                    { key == \compRatio } { mapped.linlin(0, 1, 1.0, 10.0) }
                    { key == \eqFreq } { mapped.linexp(0, 1, 200, 5000) }
                    { key == \eqGain } { mapped.linlin(0, 1, -12.0, 12.0) }
                    { key == \delayTime } { mapped.linexp(0, 1, 0.01, 1.0) }
                    { mapped }; // Default 0-1 for Volumes, Unique FX, Mixes

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, '/ragu/cc');

    OSCdef(\raguOn, { |msg|
        var noteNum = msg[1].asInteger;
        var velRaw = msg[2].asFloat;
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Polyphonic Cleanup
        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        // ZONE 1 (Mono)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~z1ActiveNotes = ~z1ActiveNotes.add(noteNum);
            if(~z1Synth.isNil) {
                ~z1Synth = Synth(\zone1_Meat, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \maillard, ~buses.maillard1.asMap,
                    \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
                ], target: ~synthGroup);
            } {
                ~z1Synth.set(\freq, freq);
            };
        };

        // ZONE 2 (Poly)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Tomato, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \zest, ~buses.zest2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // ZONE 3 (Paraphonic)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~z3ActiveNotes = ~z3ActiveNotes.add(noteNum);
            if(~z3Synth.isNil) {
                ~z3Synth = Synth(\zone3_Sauce, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \density, ~buses.density3.asMap,
                    \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                    \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                    \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
                ], target: ~synthGroup);
            } {
                ~z3Synth.set(\freq, freq);
            };
        };

        // ZONE 4 (Poly)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Pasta, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \grains, ~buses.grains4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, '/ragu/noteOn');

    OSCdef(\raguOff, { |msg|
        var noteNum = msg[1].asInteger;

        // Poly Cleanup
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };

        // Mono Cleanup (Zone 1)
        ~z1ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z1ActiveNotes.isEmpty) {
            if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        } {
            if(~z1Synth.notNil) { ~z1Synth.set(\freq, ~z1ActiveNotes.last.midicps); };
        };

        // Paraphonic Cleanup (Zone 3)
        ~z3ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z3ActiveNotes.isEmpty) {
            if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };
        } {
            if(~z3Synth.notNil) { ~z3Synth.set(\freq, ~z3ActiveNotes.last.midicps); };
        };
    }, '/ragu/noteOff');

    "Neapolitan Ragù (OSC) Engine Initialized.".postln;
});
)

// Source: design-synth-ragu-OSC.scd [Block 4]
// MODE: design
// THEME: STEP 4: PAGINATED GUI
// KEYWORDS: design, gui, hpf, paginated, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(4);
    var tabButtons = Array.newClear(4);

    if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
    ~ui = ();

    ~raguWin = Window("Neapolitan Ragù Synthesizer (OSC)", Rect(100, 100, 460, 800));
    ~raguWin.view.background = Color.fromHexString("#2C1D11"); // Deep rich brown

    ~tabContainer = CompositeView(~raguWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 10@0));
    ~pagesContainer = CompositeView(~raguWin, Rect(15, 65, 430, 500));
    ~fxContainer = CompositeView(~raguWin, Rect(15, 575, 430, 200));

    // 1. TAB CONTROLS
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D23B22"), Color.gray(0.3)); // Tomato Red
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["MEAT", "TOMATO", "SAUCE", "PASTA"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 95@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // 2. PAGINATED ZONE BUILDER
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.white).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(80, 80, 80)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@5).background_(Color.gray(0.3));

        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#F4A460"));

        extraKnobs.value(box, kSize);
    };

    makeZone.value("BRAISED MEAT BASE", 1, 0, { |box, kSize|
        ~ui[\maillard1] = EZKnob(box, kSize, "Maillard " ++ ~cc[\maillard1], \amp, { |kn| ~buses.maillard1.set(kn.value); ~ccVals[\maillard1] = kn.value; }, ~ccVals[\maillard1]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("TOMATO PURÉE CORE", 2, 1, { |box, kSize|
        ~ui[\zest2] = EZKnob(box, kSize, "Zest " ++ ~cc[\zest2], \amp, { |kn| ~buses.zest2.set(kn.value); ~ccVals[\zest2] = kn.value; }, ~ccVals[\zest2]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("THICKENING SAUCE", 3, 2, { |box, kSize|
        ~ui[\density3] = EZKnob(box, kSize, "Density " ++ ~cc[\density3], \amp, { |kn| ~buses.density3.set(kn.value); ~ccVals[\density3] = kn.value; }, ~ccVals[\density3]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("PASTA & BUBBLES", 4, 3, { |box, kSize|
        ~ui[\grains4] = EZKnob(box, kSize, "Grains " ++ ~cc[\grains4], \amp, { |kn| ~buses.grains4.set(kn.value); ~ccVals[\grains4] = kn.value; }, ~ccVals[\grains4]).setColors(stringColor: Color.red(0.8));
    });

    switchTab.value(0);

    // 3. BOTTOM: GLOBAL FX
    ~fxContainer.background_(Color.gray(0.1, 0.6)).decorator_(FlowLayout(Rect(0,0,430,200), 10@10, 8@8));
    StaticText(~fxContainer, 400@20).string_("POT & MASTER EFFECTS").stringColor_(Color.white).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\verbMix] = EZSlider(~fxContainer, 200@30, "Verb Mix " ++ ~cc[\verbMix], \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\verbDecay] = EZSlider(~fxContainer, 200@30, "Verb Dec " ++ ~cc[\verbDecay], ControlSpec(0.1, 5.0, \exp), { |sl| ~buses.verbDecay.set(sl.value); ~ccVals[\verbDecay] = sl.value; }, ~ccVals[\verbDecay], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\compThresh] = EZSlider(~fxContainer, 200@30, "Cmp Thr " ++ ~cc[\compThresh], ControlSpec(0.001, 1.0, \exp), { |sl| ~buses.compThresh.set(sl.value); ~ccVals[\compThresh] = sl.value; }, ~ccVals[\compThresh], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\compRatio] = EZSlider(~fxContainer, 200@30, "Cmp Rat " ++ ~cc[\compRatio], ControlSpec(1.0, 10.0, \lin), { |sl| ~buses.compRatio.set(sl.value); ~ccVals[\compRatio] = sl.value; }, ~ccVals[\compRatio], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\eqFreq] = EZSlider(~fxContainer, 200@30, "EQ Freq " ++ ~cc[\eqFreq], ControlSpec(200, 5000, \exp), { |sl| ~buses.eqFreq.set(sl.value); ~ccVals[\eqFreq] = sl.value; }, ~ccVals[\eqFreq], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\eqGain] = EZSlider(~fxContainer, 200@30, "EQ Gain " ++ ~cc[\eqGain], ControlSpec(-12.0, 12.0, \lin), { |sl| ~buses.eqGain.set(sl.value); ~ccVals[\eqGain] = sl.value; }, ~ccVals[\eqGain], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\delayMix] = EZSlider(~fxContainer, 200@30, "Dly Mix " ++ ~cc[\delayMix], \amp, { |sl| ~buses.delayMix.set(sl.value); ~ccVals[\delayMix] = sl.value; }, ~ccVals[\delayMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\delayTime] = EZSlider(~fxContainer, 200@30, "Dly Time " ++ ~cc[\delayTime], ControlSpec(0.01, 1.0, \exp), { |sl| ~buses.delayTime.set(sl.value); ~ccVals[\delayTime] = sl.value; }, ~ccVals[\delayTime], labelWidth: 80).setColors(stringColor: Color.white);

    ~raguWin.front;

    // 4. DATA POLLING
    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~raguWin.onClose = {
        ~guiRoutine.stop; ~raguWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-ragu-v2-OSC.scd [Block 3]
// MODE: design
// THEME: A. CONTROL BUSES & STATE DICTIONARY
// KEYWORDS: bpf, buses, control, design, dictionary, fold, freeverb2, fx_GroupComp, fx_GroupVerb, fx_MasterDelay, fx_MasterEQ, fx_MasterLimiter, hpf, rlpf, saw, state, zone1_Meat, zone2_Tomato, zone3_Sauce, zone4_Pasta
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Volumes set to provide headroom
        vol1: 0.25, vol2: 0.3, vol3: 0.2, vol4: 0.15,
        pan1: 0.0, pan2: 0.15, pan3: 0.0, pan4: 0.0,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 48,
        min2: 49, max2: 72,
        min3: 36, max3: 96,
        min4: 73, max4: 127,

        // Filter Bracketing
        lpf1: 800, lpf2: 5000, lpf3: 10000, lpf4: 18000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 150, hpf3: 100, hpf4: 1000,

        // ADSR Defaults
        atk1: 0.5, dec1: 1.0, sus1: 1.0, rls1: 2.0,
        atk2: 0.1, dec2: 0.5, sus2: 0.7, rls2: 1.0,
        atk3: 2.0, dec3: 1.0, sus3: 1.0, rls3: 3.0,
        atk4: 0.01, dec4: 0.2, sus4: 0.0, rls4: 0.2,

        // Unique FX Default States
        maillard1: 0.0, zest2: 0.0, density3: 0.0, grains4: 0.0,

        // Global FX Default States (CRITICAL: Mixes at 0.0)
        verbMix: 0.0, verbDecay: 0.5,
        compThresh: 0.25, compRatio: 1.0, // Thresh 0.25 = -12dB, Ratio 1.0 = 1:1
        eqFreq: 1000.0, eqGain: 0.0,
        delayMix: 0.0, delayTime: 0.1
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // B. AUDIO ROUTING GROUPS & BUSES
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~verbBus = Bus.audio(s, 2);
    ~compBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);
    ~eqBus = Bus.audio(s, 2);
    ~delayBus = Bus.audio(s, 2);

    // C. SYNTHDEFS

    // FX: Stew Pot Reverb
    SynthDef(\fx_GroupVerb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        var verb = FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.3);
        Out.ar(out, verb);
    }).add;

    // FX: Slow Cooker Compressor
    SynthDef(\fx_GroupComp, { |in, out, threshBus, ratioBus|
        var sig = In.ar(in, 2);
        var slope = 1.0 / max(1.0, In.kr(ratioBus));
        var comp = Compander.ar(sig, sig, In.kr(threshBus), 1.0, slope, 0.01, 0.1);
        Out.ar(out, comp);
    }).add;

    // FX: Master Mid-Range EQ
    SynthDef(\fx_MasterEQ, { |in, out, freqBus, gainBus|
        var sig = In.ar(in, 2);
        var eq = BPeakEQ.ar(sig, In.kr(freqBus), 1.0, In.kr(gainBus));
        Out.ar(out, eq);
    }).add;

    // FX: Steam Haze Delay
    SynthDef(\fx_MasterDelay, { |in, out, mixBus, timeBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var del = CombC.ar(sig, 1.0, In.kr(timeBus), 1.5);
        Out.ar(out, XFade2.ar(sig, del, mix * 2 - 1));
    }).add;

    // FX: Master Limiter
    SynthDef(\fx_MasterLimiter, { |in, out=0|
        var sig = In.ar(in, 2);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Braised Meat Base (Monophonic, Subtractive, Wavefolder)
    SynthDef(\zone1_Meat, {
        arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0,
            lpf=800, rq=1, hpf=20, atk=0.5, dec=1.0, sus=1.0, rls=2.0, maillard=0.0;
        var lagFreq = Lag.kr(freq, 0.1);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var osc1 = Saw.ar(lagFreq);
        var osc2 = Pulse.ar(lagFreq * 0.99, 0.5);
        var sig = (osc1 + osc2) * 0.5;
        // Maillard Reaction: Wavefolding saturation
        sig = Fold.ar(sig * (1 + (maillard * 4.0)), -0.8, 0.8);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 2: Tomato Purée Core (Polyphonic, FM, Zest Modulation)
    SynthDef(\zone2_Tomato, {
        arg out=0, freq=261.6, gate=1, vel=0.8, zoneVol=0.3, pan=0.15, mute=0,
            lpf=5000, rq=1, hpf=150, atk=0.1, dec=0.5, sus=0.7, rls=1.0, zest=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Zest adds acidic LFO movement to the FM index
        var modLfo = SinOsc.kr(zest.linexp(0, 1, 0.1, 10)) * zest * 3.0;
        var mod = SinOsc.ar(freq * 2.01) * freq * (1.5 + modLfo);
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Thickening Sauce Texture (Paraphonic, Granular/Noise)
    SynthDef(\zone3_Sauce, {
        arg out=0, freq=130.8, gate=1, vel=0.8, zoneVol=0.2, pan=0, mute=0,
            lpf=10000, rq=1, hpf=100, atk=2.0, dec=1.0, sus=1.0, rls=3.0, density=0.0;
        var lagFreq = Lag.kr(freq, 0.5);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Simmer Density controls trigger rate and noise amount
        var trig = Dust.ar(density.linexp(0, 1, 2, 60));
        var exciter = PinkNoise.ar * Decay.ar(trig, 0.05);
        var body = Resonz.ar(exciter, lagFreq * [1, 1.5, 2.0], 0.1).sum;
        var wash = WhiteNoise.ar * density * 0.1;
        var sig = body + wash;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Spread wide using Balance2
        Out.ar(out, Balance2.ar(sig, sig, pan, env * zoneVol * (1 - mute) * 4.0));
    }).add;

    // ZONE 4: Pasta & Bubbles Detail (Polyphonic, Percussive Noise)
    SynthDef(\zone4_Pasta, {
        arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.15, pan=0, mute=0,
            lpf=18000, rq=1, hpf=1000, atk=0.01, dec=0.2, sus=0.0, rls=0.2, grains=0.0;
        // Pasta grains lengthens the decay to simulate larger bubbles
        var actualDec = dec + (grains * 0.5);
        var actualRls = rls + (grains * 0.5);
        var env = EnvGen.kr(Env.adsr(atk, actualDec, sus, actualRls), gate, doneAction: 2);
        var sig = BPF.ar(WhiteNoise.ar, freq, 0.1);
        // Random pan per note within a narrow field
        var randPan = pan + Rand(-0.3, 0.3);
        Out.ar(out, Pan2.ar(sig, randPan, env * vel * zoneVol * 15.0 * (1 - mute)));
    }).add;

    s.sync;

    // D. INSTANTIATE EFFECTS
    ~verbFx = Synth(\fx_GroupVerb, [\in, ~groupBus, \out, ~verbBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~compFx = Synth(\fx_GroupComp, [\in, ~verbBus, \out, ~masterBus, \threshBus, ~buses.compThresh, \ratioBus, ~buses.compRatio], ~fxGroup, \addToTail);

    ~eqFx = Synth(\fx_MasterEQ, [\in, ~masterBus, \out, ~delayBus, \freqBus, ~buses.eqFreq, \gainBus, ~buses.eqGain], ~masterGroup, \addToTail);
    ~delayFx = Synth(\fx_MasterDelay, [\in, ~delayBus, \out, ~compBus, \mixBus, ~buses.delayMix, \timeBus, ~buses.delayTime], ~masterGroup, \addToTail);
    ~limiterFx = Synth(\fx_MasterLimiter, [\in, ~compBus, \out, 0], ~masterGroup, \addToTail);

    // E. SYNTH STATE & OSC
    ~notes = Array.newClear(128); // Polyphonic tracking (Zones 2 & 4)
    ~z1ActiveNotes = []; // Monophonic tracking (Zone 1)
    ~z3ActiveNotes = []; // Paraphonic tracking (Zone 3)
    ~z1Synth = nil;
    ~z3Synth = nil;

    OSCdef(\globalCC, { |msg|
        var num = msg[1].asInteger;
        var val = msg[2].asFloat;
        var mapped = val / 127.0;

        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { key == \verbDecay } { mapped.linlin(0, 1, 0.1, 5.0) }
                    { key == \compThresh } { mapped.linexp(0, 1, 0.001, 1.0) } // -60dB to 0dB amplitude
                    { key == \compRatio } { mapped.linlin(0, 1, 1.0, 10.0) }
                    { key == \eqFreq } { mapped.linexp(0, 1, 200, 5000) }
                    { key == \eqGain } { mapped.linlin(0, 1, -12.0, 12.0) }
                    { key == \delayTime } { mapped.linexp(0, 1, 0.01, 1.0) }
                    { mapped }; // Default 0-1 for Volumes, Unique FX, Mixes

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, '/ragu/cc');

    OSCdef(\raguOn, { |msg|
        var noteNum = msg[1].asInteger;
        var velRaw = msg[2].asFloat;
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Polyphonic Cleanup
        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        // ZONE 1 (Mono)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~z1ActiveNotes = ~z1ActiveNotes.add(noteNum);
            if(~z1Synth.isNil) {
                ~z1Synth = Synth(\zone1_Meat, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \maillard, ~buses.maillard1.asMap,
                    \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
                ], target: ~synthGroup);
            } {
                ~z1Synth.set(\freq, freq);
            };
        };

        // ZONE 2 (Poly)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Tomato, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \zest, ~buses.zest2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // ZONE 3 (Paraphonic)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~z3ActiveNotes = ~z3ActiveNotes.add(noteNum);
            if(~z3Synth.isNil) {
                ~z3Synth = Synth(\zone3_Sauce, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \density, ~buses.density3.asMap,
                    \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                    \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                    \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
                ], target: ~synthGroup);
            } {
                ~z3Synth.set(\freq, freq);
            };
        };

        // ZONE 4 (Poly)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Pasta, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \grains, ~buses.grains4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, '/ragu/noteOn');

    OSCdef(\raguOff, { |msg|
        var noteNum = msg[1].asInteger;

        // Poly Cleanup
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };

        // Mono Cleanup (Zone 1)
        ~z1ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z1ActiveNotes.isEmpty) {
            if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        } {
            if(~z1Synth.notNil) { ~z1Synth.set(\freq, ~z1ActiveNotes.last.midicps); };
        };

        // Paraphonic Cleanup (Zone 3)
        ~z3ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z3ActiveNotes.isEmpty) {
            if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };
        } {
            if(~z3Synth.notNil) { ~z3Synth.set(\freq, ~z3ActiveNotes.last.midicps); };
        };
    }, '/ragu/noteOff');

    // NEW: Master Panic OSC Listener
    OSCdef(\raguPanic, { |msg|
        // Clear Polyphonic Notes
        if(~notes.notNil) {
            ~notes.do { |arr, i|
                if(arr.notNil) {
                    arr.do(_.set(\gate, 0));
                    ~notes[i] = nil;
                }
            };
        };
        // Clear Monophonic Zone 1
        if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        ~z1ActiveNotes = [];
        // Clear Paraphonic Zone 3
        if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };
        ~z3ActiveNotes = [];

        "OSC: Master Note Off triggered.".postln;
    }, '/ragu/panic');

    "Neapolitan Ragù (OSC) Engine Initialized.".postln;
});
)

// Source: design-synth-ragu-v2-OSC.scd [Block 4]
// MODE: design
// THEME: STEP 4: PAGINATED GUI
// KEYWORDS: design, gui, hpf, paginated, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(4);
    var tabButtons = Array.newClear(4);

    if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
    ~ui = ();

    ~raguWin = Window("Neapolitan Ragù Synthesizer (OSC)", Rect(100, 100, 460, 800));
    ~raguWin.view.background = Color.fromHexString("#2C1D11"); // Deep rich brown

    ~tabContainer = CompositeView(~raguWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 10@0));
    ~pagesContainer = CompositeView(~raguWin, Rect(15, 65, 430, 500));
    ~fxContainer = CompositeView(~raguWin, Rect(15, 575, 430, 200));

    // 1. TAB CONTROLS
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D23B22"), Color.gray(0.3)); // Tomato Red
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["MEAT", "TOMATO", "SAUCE", "PASTA"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 95@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // 2. PAGINATED ZONE BUILDER
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.white).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(80, 80, 80)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@5).background_(Color.gray(0.3));

        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#F4A460"));

        extraKnobs.value(box, kSize);
    };

    makeZone.value("BRAISED MEAT BASE", 1, 0, { |box, kSize|
        ~ui[\maillard1] = EZKnob(box, kSize, "Maillard " ++ ~cc[\maillard1], \amp, { |kn| ~buses.maillard1.set(kn.value); ~ccVals[\maillard1] = kn.value; }, ~ccVals[\maillard1]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("TOMATO PURÉE CORE", 2, 1, { |box, kSize|
        ~ui[\zest2] = EZKnob(box, kSize, "Zest " ++ ~cc[\zest2], \amp, { |kn| ~buses.zest2.set(kn.value); ~ccVals[\zest2] = kn.value; }, ~ccVals[\zest2]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("THICKENING SAUCE", 3, 2, { |box, kSize|
        ~ui[\density3] = EZKnob(box, kSize, "Density " ++ ~cc[\density3], \amp, { |kn| ~buses.density3.set(kn.value); ~ccVals[\density3] = kn.value; }, ~ccVals[\density3]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("PASTA & BUBBLES", 4, 3, { |box, kSize|
        ~ui[\grains4] = EZKnob(box, kSize, "Grains " ++ ~cc[\grains4], \amp, { |kn| ~buses.grains4.set(kn.value); ~ccVals[\grains4] = kn.value; }, ~ccVals[\grains4]).setColors(stringColor: Color.red(0.8));
    });

    switchTab.value(0);

    // 3. BOTTOM: GLOBAL FX
    ~fxContainer.background_(Color.gray(0.1, 0.6)).decorator_(FlowLayout(Rect(0,0,430,200), 10@10, 8@8));

    StaticText(~fxContainer, 280@20).string_("POT & MASTER EFFECTS").stringColor_(Color.white).font_(Font("Arial", 14, true)).align_(\right);

    // NEW: GUI Master Note Off Button
    Button(~fxContainer, 110@20).states_([
        ["PANIC (ALL OFF)", Color.white, Color.red(0.6)]
    ]).action_({
        // Clear Polyphonic
        if(~notes.notNil) {
            ~notes.do { |arr, i|
                if(arr.notNil) {
                    arr.do(_.set(\gate, 0));
                    ~notes[i] = nil;
                }
            };
        };
        // Clear Monophonic
        if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        ~z1ActiveNotes = [];
        // Clear Paraphonic
        if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };
        ~z3ActiveNotes = [];

        "GUI: Master Note Off triggered.".postln;
    });

    ~ui[\verbMix] = EZSlider(~fxContainer, 200@30, "Verb Mix " ++ ~cc[\verbMix], \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\verbDecay] = EZSlider(~fxContainer, 200@30, "Verb Dec " ++ ~cc[\verbDecay], ControlSpec(0.1, 5.0, \exp), { |sl| ~buses.verbDecay.set(sl.value); ~ccVals[\verbDecay] = sl.value; }, ~ccVals[\verbDecay], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\compThresh] = EZSlider(~fxContainer, 200@30, "Cmp Thr " ++ ~cc[\compThresh], ControlSpec(0.001, 1.0, \exp), { |sl| ~buses.compThresh.set(sl.value); ~ccVals[\compThresh] = sl.value; }, ~ccVals[\compThresh], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\compRatio] = EZSlider(~fxContainer, 200@30, "Cmp Rat " ++ ~cc[\compRatio], ControlSpec(1.0, 10.0, \lin), { |sl| ~buses.compRatio.set(sl.value); ~ccVals[\compRatio] = sl.value; }, ~ccVals[\compRatio], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\eqFreq] = EZSlider(~fxContainer, 200@30, "EQ Freq " ++ ~cc[\eqFreq], ControlSpec(200, 5000, \exp), { |sl| ~buses.eqFreq.set(sl.value); ~ccVals[\eqFreq] = sl.value; }, ~ccVals[\eqFreq], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\eqGain] = EZSlider(~fxContainer, 200@30, "EQ Gain " ++ ~cc[\eqGain], ControlSpec(-12.0, 12.0, \lin), { |sl| ~buses.eqGain.set(sl.value); ~ccVals[\eqGain] = sl.value; }, ~ccVals[\eqGain], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\delayMix] = EZSlider(~fxContainer, 200@30, "Dly Mix " ++ ~cc[\delayMix], \amp, { |sl| ~buses.delayMix.set(sl.value); ~ccVals[\delayMix] = sl.value; }, ~ccVals[\delayMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\delayTime] = EZSlider(~fxContainer, 200@30, "Dly Time " ++ ~cc[\delayTime], ControlSpec(0.01, 1.0, \exp), { |sl| ~buses.delayTime.set(sl.value); ~ccVals[\delayTime] = sl.value; }, ~ccVals[\delayTime], labelWidth: 80).setColors(stringColor: Color.white);

    ~raguWin.front;

    // 4. DATA POLLING
    ~guiRoutine = Routine({
        loop {
            // Added safety check to prevent KeysValuesDo crash on close
            if(~ui.notNil and: { ~raguWin.isClosed.not }) {
                ~ui.keysValuesDo { |key, widget|
                    var pref;
                    if(widget.notNil) {
                        if(key.asString.contains("range")) {
                            pref = key.asString.last.asString;
                            widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                        } {
                            widget.value = ~ccVals[key];
                        };
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~raguWin.onClose = {
        ~guiRoutine.stop; ~raguWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-ragu-v3-MIDI.scd [Block 3]
// MODE: design
// THEME: A. CONTROL BUSES & STATE DICTIONARY
// KEYWORDS: bpf, buses, control, design, dictionary, freeverb2, fx_Del, fx_Master, fx_Sat, fx_Verb, hpf, rlpf, saw, sinosc, state, z1_Meat, z2_Sizzle, z3_Filter, z3_Osc, z4_Sauce, z5_Crown
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({
    // A. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Volumes (Headroom adjusted)
        vol1: 0.25, vol2: 0.3, vol3: 0.3, vol4: 0.2, vol5: 0.3,
        // Panning (Evenly distributed)
        pan1: 0.0, pan2: 0.1, pan3: -0.2, pan4: 0.2, pan5: 0.0,
        // Mutes
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0, mute5: 0.0,

        // Key Ranges
        min1: 0, max1: 48,
        min2: 49, max2: 127,
        min3: 49, max3: 72,
        min4: 49, max4: 84,
        min5: 72, max5: 127,

        // Filters
        lpf1: 8000, rq1: 1.0, hpf1: 20,
        lpf2: 20000, rq2: 1.0, hpf2: 4000,
        lpf3: 6000, rq3: 1.0, hpf3: 300,
        lpf4: 5000, rq4: 1.0, hpf4: 80,
        lpf5: 20000, rq5: 1.0, hpf5: 5000,

        // ADSR Envelopes
        atk1: 0.1, dec1: 0.3, sus1: 0.7, rls1: 1.0,
        atk2: 0.05, dec2: 0.2, sus2: 0.5, rls2: 0.5,
        atk3: 0.5, dec3: 0.5, sus3: 0.8, rls3: 1.0,
        atk4: 0.4, dec4: 0.5, sus4: 0.7, rls4: 1.5,
        atk5: 0.2, dec5: 0.3, sus5: 0.5, rls5: 2.0,

        // Unique FX
        fx1: 1.0, fx2: 0.0, fx3: 0.0, fx4: 0.0, fx5: 0.0,

        // Global FX (All wet mixes initialized to 0.0 for clean start)
        verbMix: 0.0, verbDec: 0.5, delMix: 0.0, delTime: 0.3, delFB: 0.3, satMix: 0.0, satDrive: 1.0
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // B. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~z3Bus = Bus.audio(s, 2);
    ~groupBus = Bus.audio(s, 2);
    ~satBus = Bus.audio(s, 2);
    ~delBus = Bus.audio(s, 2);
    ~verbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // C. SYNTHDEFS
    // Zone 1: Braised Meat (Monophonic, FM, Maillard Reaction)
    SynthDef(\z1_Meat, { arg out=0, freq=440, gate=1, vel=0.8, vol=0.25, pan=0, mute=0, lpf=8000, rq=1, hpf=20, atk=0.1, dec=0.3, sus=0.7, rls=1.0, fx=1.0;
        var lagFreq = Lag.kr(freq, 0.2);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var mod2 = SinOsc.ar(lagFreq * 3) * fx * 300;
        var mod1 = SinOsc.ar(lagFreq * 0.5 + mod2) * fx * 600;
        var sig = SinOsc.ar(lagFreq + mod1) + Pulse.ar(lagFreq, 0.5, 0.2);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vol * vel * (1 - mute)));
    }).add;

    // Zone 2: Sizzling Fat (Polyphonic, Noise, Dry Herb Crackle)
    SynthDef(\z2_Sizzle, { arg out=0, freq=440, gate=1, vel=0.8, vol=0.3, pan=0.1, mute=0, lpf=20000, rq=1, hpf=4000, atk=0.05, dec=0.2, sus=0.5, rls=0.5, fx=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var crackleSig = Dust.ar(fx * 20 + 2);
        var noise = WhiteNoise.ar * Decay.ar(crackleSig, 0.1) * (fx * 2 + 1);
        var steady = PinkNoise.ar * 0.2;
        var sig = BPF.ar(noise + steady, freq * 2, 0.5);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Balance2.ar(sig, sig, pan, env * vol * vel * (1 - mute)));
    }).add;

    // Zone 3: Tomato Purée (Paraphonic Source)
    SynthDef(\z3_Osc, { arg out=0, freq=440, gate=1;
        var env = EnvGen.kr(Env.asr(0.05, 1.0, 0.1), gate, doneAction: 2);
        var sig = SinOsc.ar(freq) + Pulse.ar(freq, 0.2, 0.3);
        Out.ar(out, Pan2.ar(sig * env, 0));
    }).add;

    // Zone 3: Tomato Purée (Paraphonic Filter, Acidic Zest)
    SynthDef(\z3_Filter, { arg in, out=0, gate=1, vol=0.3, pan=(-0.2), mute=0, lpf=6000, rq=1, hpf=300, atk=0.5, dec=0.5, sus=0.8, rls=1.0, fx=0.0;
        var sig = In.ar(in, 2);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var fRq = (rq - (fx * 0.8)).clip(0.05, 1.0);
        // Fix: Use collect to apply BPFs across the stereo array without collapsing to mono
        var formants = [0.5, 1.0, 2.0].collect({ |m| BPF.ar(sig, lpf * m, fRq) }).sum;
        sig = formants * (1 + (fx * 2));
        sig = HPF.ar(sig, hpf);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * vol * (1 - mute)));
    }).add;

    // Zone 4: Thickening Sauce (Polyphonic, Detuned Saws, Viscosity)
    SynthDef(\z4_Sauce, { arg out=0, freq=440, gate=1, vel=0.8, vol=0.2, pan=0.2, mute=0, lpf=5000, rq=1, hpf=80, atk=0.4, dec=0.5, sus=0.7, rls=1.5, fx=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var lfo = SinOsc.kr(fx * 5 + 0.1) * fx * 0.02;
        var sig = Saw.ar([freq * (1 - lfo), freq, freq * (1 + lfo)]);
        sig = Splay.ar(sig);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf * (1 + (lfo * 5)), rq);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * vol * vel * (1 - mute)));
    }).add;

    // Zone 5: Queen's Crown (Polyphonic, Additive, Truffle Shimmer)
    SynthDef(\z5_Crown, { arg out=0, freq=440, gate=1, vel=0.8, vol=0.3, pan=0, mute=0, lpf=20000, rq=1, hpf=5000, atk=0.2, dec=0.3, sus=0.5, rls=2.0, fx=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = SinOsc.ar(freq * [1, 2, 3, 4]) * [1, 0.5, 0.25, 0.125];
        var trem = SinOsc.kr(fx * 2 + 0.1).range(1 - fx, 1);
        var panMod = SinOsc.kr(fx + 0.05) * fx;
        sig = Mix(sig) * trem;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, (pan + panMod).clip(-1.0, 1.0), env * vol * vel * (1 - mute)));
    }).add;

    // Global FX Chain
    SynthDef(\fx_Sat, { arg in, out=0, mix=0, drive=1;
        var sig = In.ar(in, 2);
        var wet = (sig * drive).tanh / drive.max(1);
        Out.ar(out, XFade2.ar(sig, wet, mix * 2 - 1));
    }).add;

    SynthDef(\fx_Del, { arg in, out=0, mix=0, time=0.3, fb=0.3;
        var sig = In.ar(in, 2);
        var wet = CombC.ar(sig, 2.0, time, fb * 5);
        Out.ar(out, XFade2.ar(sig, wet, mix * 2 - 1));
    }).add;

    SynthDef(\fx_Verb, { arg in, out=0, mix=0, dec=0.5;
        var sig = In.ar(in, 2);
        var wet = FreeVerb2.ar(sig[0], sig[1], 1.0, dec, 0.5);
        Out.ar(out, XFade2.ar(sig, wet, mix * 2 - 1));
    }).add;

    SynthDef(\fx_Master, { arg in, out=0;
        var sig = In.ar(in, 2);
        sig = LPF.ar(sig, 18000);
        sig = Compander.ar(sig, sig, 0.9, 1.0, 0.1, 0.01, 0.1);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // D. INSTANTIATE EFFECTS
    ~satFx = Synth(\fx_Sat, [\in, ~groupBus, \out, ~satBus, \mix, ~buses.satMix.asMap, \drive, ~buses.satDrive.asMap], ~fxGroup, \addToTail);
    ~delFx = Synth(\fx_Del, [\in, ~satBus, \out, ~delBus, \mix, ~buses.delMix.asMap, \time, ~buses.delTime.asMap, \fb, ~buses.delFB.asMap], ~fxGroup, \addToTail);
    ~verbFx = Synth(\fx_Verb, [\in, ~delBus, \out, ~masterBus, \mix, ~buses.verbMix.asMap, \dec, ~buses.verbDec.asMap], ~fxGroup, \addToTail);
    ~masterFx = Synth(\fx_Master, [\in, ~masterBus, \out, 0], ~masterGroup, \addToTail);

    // E. SYNTH STATE & MIDI
    ~notes = Array.fill(6, { Array.newClear(128) });
    ~z1Notes = List.new;
    ~z1Synth = nil;
    ~z3Notes = List.new;
    ~z3FilterSynth = nil;

    MIDIdef.cc(\raguCC, { |val, num|
        var mapped = val / 127.0;
        ~ccVals.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { key == \fx1 } { mapped.linexp(0, 1, 1.0, 10.0) }
                    { key == \satDrive } { mapped.linexp(0, 1, 1.0, 15.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\raguOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Zone 1 (Mono)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~z1Notes.add(noteNum);
            if(~z1Synth.isNil) {
                ~z1Synth = Synth(\z1_Meat, [
                    \freq, freq, \vel, vel, \gate, 1, \out, ~groupBus,
                    \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap, \fx, ~buses.fx1.asMap
                ], target: ~synthGroup);
            } {
                ~z1Synth.set(\freq, freq, \vel, vel);
            };
        };

        // Zone 2 (Poly)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            if(~notes[2][noteNum].notNil) { ~notes[2][noteNum].do(_.set(\gate, 0)) };
            ~notes[2][noteNum] = ~notes[2][noteNum].add(Synth(\z2_Sizzle, [
                \freq, freq, \vel, vel, \gate, 1, \out, ~groupBus,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap, \fx, ~buses.fx2.asMap
            ], target: ~synthGroup));
        };

        // Zone 3 (Para)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            if(~z3Notes.isEmpty) {
                ~z3FilterSynth = Synth(\z3_Filter, [
                    \in, ~z3Bus, \out, ~groupBus, \gate, 1,
                    \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                    \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                    \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap, \fx, ~buses.fx3.asMap
                ], target: ~synthGroup, addAction: \addToTail);
            };
            ~z3Notes.add(noteNum);
            if(~notes[3][noteNum].notNil) { ~notes[3][noteNum].do(_.set(\gate, 0)) };
            ~notes[3][noteNum] = ~notes[3][noteNum].add(Synth(\z3_Osc, [
                \freq, freq, \gate, 1, \out, ~z3Bus
            ], target: ~synthGroup));
        };

        // Zone 4 (Poly)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            if(~notes[4][noteNum].notNil) { ~notes[4][noteNum].do(_.set(\gate, 0)) };
            ~notes[4][noteNum] = ~notes[4][noteNum].add(Synth(\z4_Sauce, [
                \freq, freq, \vel, vel, \gate, 1, \out, ~groupBus,
                \vol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap, \fx, ~buses.fx4.asMap
            ], target: ~synthGroup));
        };

        // Zone 5 (Poly)
        if((noteNum >= ~ccVals[\min5]) and: { noteNum <= ~ccVals[\max5] }) {
            if(~notes[5][noteNum].notNil) { ~notes[5][noteNum].do(_.set(\gate, 0)) };
            ~notes[5][noteNum] = ~notes[5][noteNum].add(Synth(\z5_Crown, [
                \freq, freq, \vel, vel, \gate, 1, \out, ~groupBus,
                \vol, ~buses.vol5.asMap, \pan, ~buses.pan5.asMap, \mute, ~buses.mute5.asMap,
                \lpf, ~buses.lpf5.asMap, \rq, ~buses.rq5.asMap, \hpf, ~buses.hpf5.asMap,
                \atk, ~buses.atk5.asMap, \dec, ~buses.dec5.asMap, \sus, ~buses.sus5.asMap, \rls, ~buses.rls5.asMap, \fx, ~buses.fx5.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\raguOff, { |velRaw, noteNum|
        // Zone 1
        ~z1Notes.remove(noteNum);
        if(~z1Notes.isEmpty) {
            if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        } {
            if(~z1Synth.notNil) { ~z1Synth.set(\freq, ~z1Notes.last.midicps); };
        };

        // Zones 2, 4, 5
        [2, 4, 5].do { |idx|
            if(~notes[idx][noteNum].notNil) {
                ~notes[idx][noteNum].do(_.set(\gate, 0));
                ~notes[idx][noteNum] = nil;
            };
        };

        // Zone 3
        ~z3Notes.remove(noteNum);
        if(~notes[3][noteNum].notNil) {
            ~notes[3][noteNum].do(_.set(\gate, 0));
            ~notes[3][noteNum] = nil;
        };
        if(~z3Notes.isEmpty) {
            if(~z3FilterSynth.notNil) { ~z3FilterSynth.set(\gate, 0); ~z3FilterSynth = nil; };
        };
    }, srcID: ~myUid);

    "Neapolitan Ragù Engine Initialized.".postln;
});
)

// Source: design-synth-ragu-v3-MIDI.scd [Block 4]
// MODE: design
// THEME: STEP 4: ADVANCED UI
// KEYWORDS: advanced, design, hpf, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(5);
    var tabButtons = Array.newClear(5);

    if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
    ~ui = ();

    ~raguWin = Window("Neapolitan Ragù Synthesizer", Rect(100, 100, 460, 800));
    ~raguWin.view.background = Color.fromHexString("#2A1E1E");

    ~tabContainer = CompositeView(~raguWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 5@0));
    ~pagesContainer = CompositeView(~raguWin, Rect(15, 65, 430, 540));
    ~fxContainer = CompositeView(~raguWin, Rect(15, 615, 430, 160));

    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.red(0.8), Color.gray(0.3));
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["MEAT", "FAT", "TOMATO", "SAUCE", "CROWN"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 82@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    makeZone = { |name, idx, pageIndex, uniqueName|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey, fxKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.12, 0.8)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol; maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol; pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol; lKey = ("lpf"++pref).asSymbol; rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol; dKey = ("dec"++pref).asSymbol; sKey = ("sus"++pref).asSymbol; rlsKey = ("rls"++pref).asSymbol;
        fxKey = ("fx"++pref).asSymbol;

        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.red(0.8)).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 100).setColors(stringColor: Color.white);

        StaticText(box, 390@8).background_(Color.gray(0.3));

        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.green(0.8));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.green(0.8));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.green(0.8));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.green(0.8));

        ~ui[fxKey] = EZKnob(box, kSize, uniqueName ++ " " ++ ~cc[fxKey], if(idx==1, ControlSpec(1.0, 10.0, \exp), \amp), { |kn| ~buses[fxKey].set(kn.value); ~ccVals[fxKey] = kn.value; }, ~ccVals[fxKey]).setColors(stringColor: Color.yellow);
    };

    makeZone.value("Braised Meat", 1, 0, "Maillard");
    makeZone.value("Sizzling Fat", 2, 1, "Crackle");
    makeZone.value("Tomato Purée", 3, 2, "Acid Zest");
    makeZone.value("Thickening Sauce", 4, 3, "Viscosity");
    makeZone.value("Queen's Crown", 5, 4, "Truffle");

    switchTab.value(0);

    // GLOBAL FX
    ~fxContainer.background_(Color.gray(0.1, 0.4)).decorator_(FlowLayout(Rect(0,0,430,160), 10@10, 10@5));
    StaticText(~fxContainer, 410@20).string_("GLOBAL EFFECTS").stringColor_(Color.red(0.8)).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\verbMix] = EZSlider(~fxContainer, 200@25, "VerbMx "++~cc[\verbMix], \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\verbDec] = EZSlider(~fxContainer, 200@25, "VerbDc "++~cc[\verbDec], \amp, { |sl| ~buses.verbDec.set(sl.value); ~ccVals[\verbDec] = sl.value; }, ~ccVals[\verbDec], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\delMix] = EZSlider(~fxContainer, 200@25, "DelMix "++~cc[\delMix], \amp, { |sl| ~buses.delMix.set(sl.value); ~ccVals[\delMix] = sl.value; }, ~ccVals[\delMix], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\delTime] = EZSlider(~fxContainer, 200@25, "DelTim "++~cc[\delTime], \amp, { |sl| ~buses.delTime.set(sl.value); ~ccVals[\delTime] = sl.value; }, ~ccVals[\delTime], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\delFB] = EZSlider(~fxContainer, 200@25, "DelFB "++~cc[\delFB], \amp, { |sl| ~buses.delFB.set(sl.value); ~ccVals[\delFB] = sl.value; }, ~ccVals[\delFB], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\satMix] = EZSlider(~fxContainer, 200@25, "SatMix "++~cc[\satMix], \amp, { |sl| ~buses.satMix.set(sl.value); ~ccVals[\satMix] = sl.value; }, ~ccVals[\satMix], labelWidth: 70).setColors(stringColor: Color.white);
    ~ui[\satDrive] = EZSlider(~fxContainer, 200@25, "SatDrv "++~cc[\satDrive], ControlSpec(1.0, 15.0, \exp), { |sl| ~buses.satDrive.set(sl.value); ~ccVals[\satDrive] = sl.value; }, ~ccVals[\satDrive], labelWidth: 70).setColors(stringColor: Color.white);

    ~raguWin.front;

    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~raguWin.onClose = {
        ~guiRoutine.stop; ~raguWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-ragu-v3-MIDI.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do { |s| if(s.notNil) { s.set(\gate, 0) } } } });
    ~notes = nil;
};

if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
if(~z3FilterSynth.notNil) { ~z3FilterSynth.set(\gate, 0); ~z3FilterSynth = nil; };

~satFx.free; ~delFx.free; ~verbFx.free; ~masterFx.free;
~buses.keysValuesDo { |key, bus| bus.free };
~groupBus.free; ~z3Bus.free; ~satBus.free; ~delBus.free; ~verbBus.free; ~masterBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

"Neapolitan Ragù cleanup complete.".postln;
)

// Source: design-synth-ragu-v4-MIDI.scd [Block 4]
// MODE: design
// THEME: STEP 4: ADVANCED UI
// KEYWORDS: advanced, design, hpf, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(4);
    var tabButtons = Array.newClear(4);
    var kSize = 80@95;

    if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
    ~ui = ();

    ~raguWin = Window("Neapolitan Ragù Synthesizer", Rect(100, 100, 460, 850));
    ~raguWin.view.background = Color.fromHexString("#2C1E16"); // Deep warm brown

    ~tabContainer = CompositeView(~raguWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 10@0));
    ~pagesContainer = CompositeView(~raguWin, Rect(15, 65, 430, 480));
    ~globalContainer = CompositeView(~raguWin, Rect(15, 555, 430, 270));

    // --- 1. TAB CONTROLS ---
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D35400"), Color.gray(0.3)); // Orange-red active tab
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["MEAT", "TOMATO", "SAUCE", "PASTA"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 95@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // --- 2. PAGINATED ZONE BUILDER ---
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        // Header & Mute
        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.fromHexString("#F39C12")).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        // Horizontal Mix & Mapping
        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@8).background_(Color.gray(0.3)); // Divider

        // Filters
        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        // Envelopes
        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.green(0.8));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.green(0.8));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.green(0.8));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.green(0.8));

        StaticText(box, 390@8).background_(Color.gray(0.3)); // Divider

        extraKnobs.value(box);
    };

    // Inject unique UI controls
    makeZone.value("BRAISED MEAT", 1, 0, { |box|
        ~ui[\tenderizer] = EZKnob(box, kSize, "Tender " ++ ~cc[\tenderizer], \amp, { |kn| ~buses.tenderizer.set(kn.value); ~ccVals[\tenderizer] = kn.value; }, ~ccVals[\tenderizer]).setColors(stringColor: Color.fromHexString("#E74C3C"));
    });

    makeZone.value("TOMATO PUREE", 2, 1, { |box|
        ~ui[\sparkle] = EZKnob(box, kSize, "Sparkle " ++ ~cc[\sparkle], \amp, { |kn| ~buses.sparkle.set(kn.value); ~ccVals[\sparkle] = kn.value; }, ~ccVals[\sparkle]).setColors(stringColor: Color.fromHexString("#E74C3C"));
    });

    makeZone.value("THICKENING SAUCE", 3, 2, { |box|
        ~ui[\bubble] = EZKnob(box, kSize, "Bubble " ++ ~cc[\bubble], \amp, { |kn| ~buses.bubble.set(kn.value); ~ccVals[\bubble] = kn.value; }, ~ccVals[\bubble]).setColors(stringColor: Color.fromHexString("#E74C3C"));
    });

    makeZone.value("PASTA BODY", 4, 3, { |box|
        ~ui[\alDente] = EZKnob(box, kSize, "AlDente " ++ ~cc[\alDente], \amp, { |kn| ~buses.alDente.set(kn.value); ~ccVals[\alDente] = kn.value; }, ~ccVals[\alDente]).setColors(stringColor: Color.fromHexString("#E74C3C"));
    });

    switchTab.value(0);

    // --- 3. BOTTOM: GLOBAL FX ---
    ~globalContainer.background_(Color.gray(0.1, 0.4)).decorator_(FlowLayout(Rect(0,0,430,270), 15@15, 10@10));
    StaticText(~globalContainer, 400@20).string_("GLOBAL & GROUP EFFECTS").stringColor_(Color.fromHexString("#F39C12")).font_(Font("Arial", 14, true)).align_(\center);

    // Master Vol & Tune
    ~ui[\masterVol] = EZSlider(~globalContainer, 190@35, "M.Vol " ++ ~cc[\masterVol], \amp, { |sl| ~buses.masterVol.set(sl.value); ~ccVals[\masterVol] = sl.value; }, ~ccVals[\masterVol], labelWidth: 60).setColors(stringColor: Color.white);
    ~ui[\masterTune] = EZSlider(~globalContainer, 190@35, "Tune " ++ ~cc[\masterTune], ControlSpec(-12, 12, \lin, 1), { |sl| ~buses.masterTune.set(sl.value); ~ccVals[\masterTune] = sl.value; }, ~ccVals[\masterTune], labelWidth: 60).setColors(stringColor: Color.white);

    // Reducing Pot & Warm Glow
    ~ui[\drive] = EZKnob(~globalContainer, kSize, "Drive " ++ ~cc[\drive], \amp, { |kn| ~buses.drive.set(kn.value); ~ccVals[\drive] = kn.value; }, ~ccVals[\drive]).setColors(stringColor: Color.yellow(0.8));
    ~ui[\tone] = EZKnob(~globalContainer, kSize, "Tone " ++ ~cc[\tone], \amp, { |kn| ~buses.tone.set(kn.value); ~ccVals[\tone] = kn.value; }, ~ccVals[\tone]).setColors(stringColor: Color.yellow(0.8));
    ~ui[\glowMix] = EZKnob(~globalContainer, kSize, "GlwMix " ++ ~cc[\glowMix], \amp, { |kn| ~buses.glowMix.set(kn.value); ~ccVals[\glowMix] = kn.value; }, ~ccVals[\glowMix]).setColors(stringColor: Color.yellow(0.8));
    ~ui[\glowWidth] = EZKnob(~globalContainer, kSize, "GlwWdt " ++ ~cc[\glowWidth], \amp, { |kn| ~buses.glowWidth.set(kn.value); ~ccVals[\glowWidth] = kn.value; }, ~ccVals[\glowWidth]).setColors(stringColor: Color.yellow(0.8));

    // Master Reverb & EQ
    ~ui[\verbMix] = EZKnob(~globalContainer, kSize, "RevMix " ++ ~cc[\verbMix], \amp, { |kn| ~buses.verbMix.set(kn.value); ~ccVals[\verbMix] = kn.value; }, ~ccVals[\verbMix]).setColors(stringColor: Color.cyan(0.8));
    ~ui[\verbDecay] = EZKnob(~globalContainer, kSize, "RevDec " ++ ~cc[\verbDecay], \amp, { |kn| ~buses.verbDecay.set(kn.value); ~ccVals[\verbDecay] = kn.value; }, ~ccVals[\verbDecay]).setColors(stringColor: Color.cyan(0.8));
    ~ui[\hiShelf] = EZKnob(~globalContainer, kSize, "HiShlf " ++ ~cc[\hiShelf], ControlSpec(-12, 12, \lin), { |kn| ~buses.hiShelf.set(kn.value); ~ccVals[\hiShelf] = kn.value; }, ~ccVals[\hiShelf]).setColors(stringColor: Color.cyan(0.8));
    ~ui[\loShelf] = EZKnob(~globalContainer, kSize, "LoShlf " ++ ~cc[\loShelf], ControlSpec(-12, 12, \lin), { |kn| ~buses.loShelf.set(kn.value); ~ccVals[\loShelf] = kn.value; }, ~ccVals[\loShelf]).setColors(stringColor: Color.cyan(0.8));

    ~raguWin.front;

    // --- 4. DATA POLLING ---
    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~raguWin.onClose = {
        ~guiRoutine.stop; ~raguWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-ragu-v4-MIDI.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do(_.set(\gate, 0)) } });
    ~notes = nil;
};

~groupFx.free; ~masterFx.free;
~buses.keysValuesDo { |key, bus| bus.free };
~groupBus.free; ~masterBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

if(~sauceBuf.notNil) { ~sauceBuf.free };

"Neapolitan Ragù cleanup complete.".postln;
)

// Source: design-synth-ragu.scd [Block 3]
// MODE: design
// THEME: A. CONTROL BUSES & STATE DICTIONARY
// KEYWORDS: bpf, buses, control, design, dictionary, fold, freeverb2, fx_GroupComp, fx_GroupVerb, fx_MasterDelay, fx_MasterEQ, fx_MasterLimiter, hpf, rlpf, saw, state, zone1_Meat, zone2_Tomato, zone3_Sauce, zone4_Pasta
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Volumes set to provide headroom
        vol1: 0.25, vol2: 0.3, vol3: 0.2, vol4: 0.15,
        pan1: 0.0, pan2: 0.15, pan3: 0.0, pan4: 0.0,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 48,
        min2: 49, max2: 72,
        min3: 36, max3: 96,
        min4: 73, max4: 127,

        // Filter Bracketing
        lpf1: 800, lpf2: 5000, lpf3: 10000, lpf4: 18000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 150, hpf3: 100, hpf4: 1000,

        // ADSR Defaults
        atk1: 0.5, dec1: 1.0, sus1: 1.0, rls1: 2.0,
        atk2: 0.1, dec2: 0.5, sus2: 0.7, rls2: 1.0,
        atk3: 2.0, dec3: 1.0, sus3: 1.0, rls3: 3.0,
        atk4: 0.01, dec4: 0.2, sus4: 0.0, rls4: 0.2,

        // Unique FX Default States
        maillard1: 0.0, zest2: 0.0, density3: 0.0, grains4: 0.0,

        // Global FX Default States (CRITICAL: Mixes at 0.0)
        verbMix: 0.0, verbDecay: 0.5,
        compThresh: 0.25, compRatio: 1.0, // Thresh 0.25 = -12dB, Ratio 1.0 = 1:1
        eqFreq: 1000.0, eqGain: 0.0,
        delayMix: 0.0, delayTime: 0.1
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // B. AUDIO ROUTING GROUPS & BUSES
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~verbBus = Bus.audio(s, 2);
    ~compBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);
    ~eqBus = Bus.audio(s, 2);
    ~delayBus = Bus.audio(s, 2);

    // C. SYNTHDEFS

    // FX: Stew Pot Reverb
    SynthDef(\fx_GroupVerb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        var verb = FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.3);
        Out.ar(out, verb);
    }).add;

    // FX: Slow Cooker Compressor
    SynthDef(\fx_GroupComp, { |in, out, threshBus, ratioBus|
        var sig = In.ar(in, 2);
        var slope = 1.0 / max(1.0, In.kr(ratioBus));
        var comp = Compander.ar(sig, sig, In.kr(threshBus), 1.0, slope, 0.01, 0.1);
        Out.ar(out, comp);
    }).add;

    // FX: Master Mid-Range EQ
    SynthDef(\fx_MasterEQ, { |in, out, freqBus, gainBus|
        var sig = In.ar(in, 2);
        var eq = BPeakEQ.ar(sig, In.kr(freqBus), 1.0, In.kr(gainBus));
        Out.ar(out, eq);
    }).add;

    // FX: Steam Haze Delay
    SynthDef(\fx_MasterDelay, { |in, out, mixBus, timeBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var del = CombC.ar(sig, 1.0, In.kr(timeBus), 1.5);
        Out.ar(out, XFade2.ar(sig, del, mix * 2 - 1));
    }).add;

    // FX: Master Limiter
    SynthDef(\fx_MasterLimiter, { |in, out=0|
        var sig = In.ar(in, 2);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Braised Meat Base (Monophonic, Subtractive, Wavefolder)
    SynthDef(\zone1_Meat, {
        arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0,
            lpf=800, rq=1, hpf=20, atk=0.5, dec=1.0, sus=1.0, rls=2.0, maillard=0.0;
        var lagFreq = Lag.kr(freq, 0.1);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var osc1 = Saw.ar(lagFreq);
        var osc2 = Pulse.ar(lagFreq * 0.99, 0.5);
        var sig = (osc1 + osc2) * 0.5;
        // Maillard Reaction: Wavefolding saturation
        sig = Fold.ar(sig * (1 + (maillard * 4.0)), -0.8, 0.8);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 2: Tomato Purée Core (Polyphonic, FM, Zest Modulation)
    SynthDef(\zone2_Tomato, {
        arg out=0, freq=261.6, gate=1, vel=0.8, zoneVol=0.3, pan=0.15, mute=0,
            lpf=5000, rq=1, hpf=150, atk=0.1, dec=0.5, sus=0.7, rls=1.0, zest=0.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Zest adds acidic LFO movement to the FM index
        var modLfo = SinOsc.kr(zest.linexp(0, 1, 0.1, 10)) * zest * 3.0;
        var mod = SinOsc.ar(freq * 2.01) * freq * (1.5 + modLfo);
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        Out.ar(out, Pan2.ar(sig, pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Thickening Sauce Texture (Paraphonic, Granular/Noise)
    SynthDef(\zone3_Sauce, {
        arg out=0, freq=130.8, gate=1, vel=0.8, zoneVol=0.2, pan=0, mute=0,
            lpf=10000, rq=1, hpf=100, atk=2.0, dec=1.0, sus=1.0, rls=3.0, density=0.0;
        var lagFreq = Lag.kr(freq, 0.5);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Simmer Density controls trigger rate and noise amount
        var trig = Dust.ar(density.linexp(0, 1, 2, 60));
        var exciter = PinkNoise.ar * Decay.ar(trig, 0.05);
        var body = Resonz.ar(exciter, lagFreq * [1, 1.5, 2.0], 0.1).sum;
        var wash = WhiteNoise.ar * density * 0.1;
        var sig = body + wash;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Spread wide using Balance2
        Out.ar(out, Balance2.ar(sig, sig, pan, env * zoneVol * (1 - mute) * 4.0));
    }).add;

    // ZONE 4: Pasta & Bubbles Detail (Polyphonic, Percussive Noise)
    SynthDef(\zone4_Pasta, {
        arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.15, pan=0, mute=0,
            lpf=18000, rq=1, hpf=1000, atk=0.01, dec=0.2, sus=0.0, rls=0.2, grains=0.0;
        // Pasta grains lengthens the decay to simulate larger bubbles
        var actualDec = dec + (grains * 0.5);
        var actualRls = rls + (grains * 0.5);
        var env = EnvGen.kr(Env.adsr(atk, actualDec, sus, actualRls), gate, doneAction: 2);
        var sig = BPF.ar(WhiteNoise.ar, freq, 0.1);
        // Random pan per note within a narrow field
        var randPan = pan + Rand(-0.3, 0.3);
        Out.ar(out, Pan2.ar(sig, randPan, env * vel * zoneVol * 15.0 * (1 - mute)));
    }).add;

    s.sync;

    // D. INSTANTIATE EFFECTS
    ~verbFx = Synth(\fx_GroupVerb, [\in, ~groupBus, \out, ~verbBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~compFx = Synth(\fx_GroupComp, [\in, ~verbBus, \out, ~masterBus, \threshBus, ~buses.compThresh, \ratioBus, ~buses.compRatio], ~fxGroup, \addToTail);

    ~eqFx = Synth(\fx_MasterEQ, [\in, ~masterBus, \out, ~delayBus, \freqBus, ~buses.eqFreq, \gainBus, ~buses.eqGain], ~masterGroup, \addToTail);
    ~delayFx = Synth(\fx_MasterDelay, [\in, ~delayBus, \out, ~compBus, \mixBus, ~buses.delayMix, \timeBus, ~buses.delayTime], ~masterGroup, \addToTail);
    ~limiterFx = Synth(\fx_MasterLimiter, [\in, ~compBus, \out, 0], ~masterGroup, \addToTail);

    // E. SYNTH STATE & MIDI
    ~notes = Array.newClear(128); // Polyphonic tracking (Zones 2 & 4)
    ~z1ActiveNotes = []; // Monophonic tracking (Zone 1)
    ~z3ActiveNotes = []; // Paraphonic tracking (Zone 3)
    ~z1Synth = nil;
    ~z3Synth = nil;

    MIDIdef.cc(\raguCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { key == \verbDecay } { mapped.linlin(0, 1, 0.1, 5.0) }
                    { key == \compThresh } { mapped.linexp(0, 1, 0.001, 1.0) } // -60dB to 0dB amplitude
                    { key == \compRatio } { mapped.linlin(0, 1, 1.0, 10.0) }
                    { key == \eqFreq } { mapped.linexp(0, 1, 200, 5000) }
                    { key == \eqGain } { mapped.linlin(0, 1, -12.0, 12.0) }
                    { key == \delayTime } { mapped.linexp(0, 1, 0.01, 1.0) }
                    { mapped }; // Default 0-1 for Volumes, Unique FX, Mixes

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\raguOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Polyphonic Cleanup
        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        // ZONE 1 (Mono)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~z1ActiveNotes = ~z1ActiveNotes.add(noteNum);
            if(~z1Synth.isNil) {
                ~z1Synth = Synth(\zone1_Meat, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \maillard, ~buses.maillard1.asMap,
                    \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
                ], target: ~synthGroup);
            } {
                ~z1Synth.set(\freq, freq);
            };
        };

        // ZONE 2 (Poly)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Tomato, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \zest, ~buses.zest2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // ZONE 3 (Paraphonic)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~z3ActiveNotes = ~z3ActiveNotes.add(noteNum);
            if(~z3Synth.isNil) {
                ~z3Synth = Synth(\zone3_Sauce, [
                    \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \density, ~buses.density3.asMap,
                    \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                    \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                    \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
                ], target: ~synthGroup);
            } {
                ~z3Synth.set(\freq, freq);
            };
        };

        // ZONE 4 (Poly)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Pasta, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \grains, ~buses.grains4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\raguOff, { |vel, noteNum|
        // Poly Cleanup
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };

        // Mono Cleanup (Zone 1)
        ~z1ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z1ActiveNotes.isEmpty) {
            if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
        } {
            if(~z1Synth.notNil) { ~z1Synth.set(\freq, ~z1ActiveNotes.last.midicps); };
        };

        // Paraphonic Cleanup (Zone 3)
        ~z3ActiveNotes.removeAllSuchThat({ |n| n == noteNum });
        if(~z3ActiveNotes.isEmpty) {
            if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };
        } {
            if(~z3Synth.notNil) { ~z3Synth.set(\freq, ~z3ActiveNotes.last.midicps); };
        };
    }, srcID: ~myUid);

    "Neapolitan Ragù Engine Initialized.".postln;
});
)

// Source: design-synth-ragu.scd [Block 4]
// MODE: design
// THEME: STEP 4: PAGINATED GUI
// KEYWORDS: design, gui, hpf, paginated, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(4);
    var tabButtons = Array.newClear(4);

    if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
    ~ui = ();

    ~raguWin = Window("Neapolitan Ragù Synthesizer", Rect(100, 100, 460, 800));
    ~raguWin.view.background = Color.fromHexString("#2C1D11"); // Deep rich brown

    ~tabContainer = CompositeView(~raguWin, Rect(15, 15, 430, 40)).decorator_(FlowLayout(Rect(0,0,430,40), 0@0, 10@0));
    ~pagesContainer = CompositeView(~raguWin, Rect(15, 65, 430, 500));
    ~fxContainer = CompositeView(~raguWin, Rect(15, 575, 430, 200));

    // 1. TAB CONTROLS
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D23B22"), Color.gray(0.3)); // Tomato Red
            b.states_([[b.states[0][0], textColor, bgColor]]);
        };
    };

    ["MEAT", "TOMATO", "SAUCE", "PASTA"].do { |name, i|
        tabButtons[i] = Button(~tabContainer, 95@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // 2. PAGINATED ZONE BUILDER
    makeZone = { |name, idx, pageIndex, extraKnobs|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 12@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        StaticText(box, 230@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.white).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(80, 80, 80)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 390@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 100).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 390@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 80).setColors(stringColor: Color.white);

        StaticText(box, 390@5).background_(Color.gray(0.3));

        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#F4A460"));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#F4A460"));

        extraKnobs.value(box, kSize);
    };

    makeZone.value("BRAISED MEAT BASE", 1, 0, { |box, kSize|
        ~ui[\maillard1] = EZKnob(box, kSize, "Maillard " ++ ~cc[\maillard1], \amp, { |kn| ~buses.maillard1.set(kn.value); ~ccVals[\maillard1] = kn.value; }, ~ccVals[\maillard1]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("TOMATO PURÉE CORE", 2, 1, { |box, kSize|
        ~ui[\zest2] = EZKnob(box, kSize, "Zest " ++ ~cc[\zest2], \amp, { |kn| ~buses.zest2.set(kn.value); ~ccVals[\zest2] = kn.value; }, ~ccVals[\zest2]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("THICKENING SAUCE", 3, 2, { |box, kSize|
        ~ui[\density3] = EZKnob(box, kSize, "Density " ++ ~cc[\density3], \amp, { |kn| ~buses.density3.set(kn.value); ~ccVals[\density3] = kn.value; }, ~ccVals[\density3]).setColors(stringColor: Color.red(0.8));
    });

    makeZone.value("PASTA & BUBBLES", 4, 3, { |box, kSize|
        ~ui[\grains4] = EZKnob(box, kSize, "Grains " ++ ~cc[\grains4], \amp, { |kn| ~buses.grains4.set(kn.value); ~ccVals[\grains4] = kn.value; }, ~ccVals[\grains4]).setColors(stringColor: Color.red(0.8));
    });

    switchTab.value(0);

    // 3. BOTTOM: GLOBAL FX
    ~fxContainer.background_(Color.gray(0.1, 0.6)).decorator_(FlowLayout(Rect(0,0,430,200), 10@10, 8@8));
    StaticText(~fxContainer, 400@20).string_("POT & MASTER EFFECTS").stringColor_(Color.white).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\verbMix] = EZSlider(~fxContainer, 200@30, "Verb Mix " ++ ~cc[\verbMix], \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\verbDecay] = EZSlider(~fxContainer, 200@30, "Verb Dec " ++ ~cc[\verbDecay], ControlSpec(0.1, 5.0, \exp), { |sl| ~buses.verbDecay.set(sl.value); ~ccVals[\verbDecay] = sl.value; }, ~ccVals[\verbDecay], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\compThresh] = EZSlider(~fxContainer, 200@30, "Cmp Thr " ++ ~cc[\compThresh], ControlSpec(0.001, 1.0, \exp), { |sl| ~buses.compThresh.set(sl.value); ~ccVals[\compThresh] = sl.value; }, ~ccVals[\compThresh], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\compRatio] = EZSlider(~fxContainer, 200@30, "Cmp Rat " ++ ~cc[\compRatio], ControlSpec(1.0, 10.0, \lin), { |sl| ~buses.compRatio.set(sl.value); ~ccVals[\compRatio] = sl.value; }, ~ccVals[\compRatio], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\eqFreq] = EZSlider(~fxContainer, 200@30, "EQ Freq " ++ ~cc[\eqFreq], ControlSpec(200, 5000, \exp), { |sl| ~buses.eqFreq.set(sl.value); ~ccVals[\eqFreq] = sl.value; }, ~ccVals[\eqFreq], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\eqGain] = EZSlider(~fxContainer, 200@30, "EQ Gain " ++ ~cc[\eqGain], ControlSpec(-12.0, 12.0, \lin), { |sl| ~buses.eqGain.set(sl.value); ~ccVals[\eqGain] = sl.value; }, ~ccVals[\eqGain], labelWidth: 80).setColors(stringColor: Color.white);

    ~ui[\delayMix] = EZSlider(~fxContainer, 200@30, "Dly Mix " ++ ~cc[\delayMix], \amp, { |sl| ~buses.delayMix.set(sl.value); ~ccVals[\delayMix] = sl.value; }, ~ccVals[\delayMix], labelWidth: 80).setColors(stringColor: Color.white);
    ~ui[\delayTime] = EZSlider(~fxContainer, 200@30, "Dly Time " ++ ~cc[\delayTime], ControlSpec(0.01, 1.0, \exp), { |sl| ~buses.delayTime.set(sl.value); ~ccVals[\delayTime] = sl.value; }, ~ccVals[\delayTime], labelWidth: 80).setColors(stringColor: Color.white);

    ~raguWin.front;

    // 4. DATA POLLING
    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~raguWin.onClose = {
        ~guiRoutine.stop; ~raguWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-ragu.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~raguWin.notNil and: { ~raguWin.isClosed.not }) { ~raguWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do(_.set(\gate, 0)) } });
    ~notes = nil;
};

if(~z1Synth.notNil) { ~z1Synth.set(\gate, 0); ~z1Synth = nil; };
if(~z3Synth.notNil) { ~z3Synth.set(\gate, 0); ~z3Synth = nil; };

~verbFx.free; ~compFx.free; ~eqFx.free; ~delayFx.free; ~limiterFx.free;

~buses.keysValuesDo { |key, bus| bus.free };
~groupBus.free; ~verbBus.free; ~compBus.free; ~masterBus.free; ~eqBus.free; ~delayBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

"Neapolitan Ragù cleanup complete.".postln;
)

// Source: design-synth-sursock-MIDI.scd [Block 3]
// MODE: design
// THEME: A. INITIAL STATES DICTIONARY
// KEYWORDS: combl, design, dictionary, freeverb2, fx_Ancient, fx_Celestial, fx_Master, hpf, initial, rlpf, saw, sinosc, states, z1_Sol, z2_Luna, z3_Mars, z4_Merc, z5_Jup, z6_Juno, z7_Saturn
(
s.options.memSize = 131072;
s.boot;

s.waitForBoot({
    var i;

    // A. INITIAL STATES DICTIONARY
    ~ccVals = (
        // Volumes (Conservative for headroom)
        vol1: 0.3, vol2: 0.35, vol3: 0.25, vol4: 0.3, vol5: 0.2, vol6: 0.28, vol7: 0.25,
        // Panning (Distributed)
        pan1: 0.0, pan2: -0.4, pan3: 0.4, pan4: -0.2, pan5: 0.0, pan6: 0.2, pan7: 0.0,
        // Mutes (Off)
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0, mute5: 0.0, mute6: 0.0, mute7: 0.0,
        // Ranges
        min1: 0, min2: 0, min3: 0, min4: 0, min5: 0, min6: 0, min7: 0,
        max1: 127, max2: 127, max3: 127, max4: 127, max5: 127, max6: 127, max7: 127,
        // Filters
        lpf1: 12000, lpf2: 8000, lpf3: 5000, lpf4: 7000, lpf5: 10000, lpf6: 9000, lpf7: 5000,
        rq1: 0.2, rq2: 0.1, rq3: 0.5, rq4: 0.3, rq5: 0.3, rq6: 0.1, rq7: 0.4,
        hpf1: 80, hpf2: 200, hpf3: 150, hpf4: 300, hpf5: 60, hpf6: 100, hpf7: 40,
        // Envelopes
        atk1: 0.05, dec1: 0.4, sus1: 0.7, rls1: 0.5,
        atk2: 0.1, dec2: 0.8, sus2: 0.5, rls2: 1.0,
        atk3: 0.01, dec3: 0.1, sus3: 0.0, rls3: 0.2,
        atk4: 0.02, dec4: 0.3, sus4: 0.6, rls4: 0.4,
        atk5: 0.15, dec5: 0.6, sus5: 0.8, rls5: 0.8,
        atk6: 0.2, dec6: 1.0, sus6: 0.7, rls6: 1.2,
        atk7: 0.4, dec7: 2.0, sus7: 0.9, rls7: 3.0,
        // Unique FX (All 0.0)
        fxSol: 0.0, fxLuna: 0.0, fxMars: 0.0, fxMerc: 0.0, fxJup: 0.0, fxJuno: 0.0, fxSat: 0.0,
        // Group & Master FX (All wet mixes 0.0)
        celDelMix: 0.0, celDelTime: 0.33, celDelFb: 0.4,
        celVerbMix: 0.0, celVerbDec: 0.6,
        ancChoMix: 0.0, ancVerbMix: 0.0, ancVerbDec: 0.5,
        masterLpf: 18000, masterLim: 0.95, tapeDrive: 0.0
    );

    // B. CONTROL BUSES
    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~celestialBus = Bus.audio(s, 2);
    ~ancientBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS
    // Zone 1: Sol (FM - Bright/Bell)
    SynthDef(\z1_Sol, { arg out, freq=440, gate=1, vol=0.3, pan=0, mute=0, lpf=12000, rq=0.2, hpf=80, atk=0.05, dec=0.4, sus=0.7, rls=0.5, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var modIdx = 1 + (uniqueFx * 4);
        var modRatio = 1 + uniqueFx;
        var mod = SinOsc.ar(freq * modRatio) * freq * modIdx;
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 2: Luna (Granular/Ethereal)
    SynthDef(\z2_Luna, { arg out, freq=440, gate=1, vol=0.35, pan=0, mute=0, lpf=8000, rq=0.1, hpf=200, atk=0.1, dec=0.8, sus=0.5, rls=1.0, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var trig = Dust.ar(15 + (uniqueFx * 30));
        var drift = LFNoise2.kr(2) * uniqueFx * 0.1;
        var sig = GrainSin.ar(1, trig, 0.08, freq * (1 + drift), 0);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 3: Mars (Plucked/Metallic impact)
    SynthDef(\z3_Mars, { arg out, freq=440, gate=1, vol=0.25, pan=0, mute=0, lpf=5000, rq=0.5, hpf=150, atk=0.01, dec=0.1, sus=0, rls=0.2, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exc = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.05));
        var sig = CombL.ar(exc, 0.05, freq.reciprocal, rls);
        sig = (sig * (1 + (uniqueFx * 4))).tanh; // Impact Grit
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 4: Mercury (Wavetable/Complex Jitter)
    SynthDef(\z4_Merc, { arg out, freq=440, gate=1, vol=0.3, pan=0, mute=0, lpf=7000, rq=0.3, hpf=300, atk=0.02, dec=0.3, sus=0.6, rls=0.4, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var jitter = LFNoise0.kr(12) * uniqueFx * 0.05;
        var sig = Pulse.ar(freq * (1 + jitter), 0.5 + (uniqueFx * 0.3)) + Saw.ar(freq * 1.01);
        sig = sig * (1 - (LFNoise1.kr(20) * uniqueFx * 0.5)); // Amp jitter
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.5));
    }).add;

    // Zone 5: Jupiter (Supersaw Cosmic)
    SynthDef(\z5_Jup, { arg out, freq=440, gate=1, vol=0.2, pan=0, mute=0, lpf=10000, rq=0.3, hpf=60, atk=0.15, dec=0.6, sus=0.8, rls=0.8, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var detune = 0.01 + (uniqueFx * 0.03);
        var sig = Splay.ar(Saw.ar(freq * [1 - detune, 1, 1 + detune]));
        var orbitPan = pan + (SinOsc.kr(0.2) * uniqueFx);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Balance2.ar(sig[0], sig[1], orbitPan, env * vol * (1 - mute)));
    }).add;

    // Zone 6: Juno (Phase Mod Pad)
    SynthDef(\z6_Juno, { arg out, freq=440, gate=1, vol=0.28, pan=0, mute=0, lpf=9000, rq=0.1, hpf=100, atk=0.2, dec=1.0, sus=0.7, rls=1.2, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var shimmer = SinOsc.kr(0.5) * uniqueFx;
        var mod = SinOsc.ar(freq * 2.01) * (1 + shimmer);
        var sig = SinOsc.ar(freq + (mod * 300));
        var dynamicLpf = lpf * (1 + (shimmer * 0.5));
        sig = RLPF.ar(HPF.ar(sig, hpf), dynamicLpf.clip(20, 20000), 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 7: Saturn (Monophonic Deep FM)
    SynthDef(\z7_Saturn, { arg out, freq=110, gate=1, vol=0.25, pan=0, mute=0, lpf=5000, rq=0.4, hpf=40, atk=0.4, dec=2.0, sus=0.9, rls=3.0, uniqueFx=0;
        var lagFreq = Lag.kr(freq, 0.2);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var timeShift = SinOsc.kr(0.02) * uniqueFx;
        var mod = SinOsc.ar(lagFreq * (2 + timeShift)) * lagFreq * (1 + uniqueFx);
        var sig = SinOsc.ar(lagFreq * 0.5) + SinOsc.ar(lagFreq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.5));
    }).add;

    // FX Synths
    SynthDef(\fx_Celestial, { arg in, out, delMix, delTime, delFb, verbMix, verbDec;
        var sig = In.ar(in, 2);
        var delay = CombC.ar(sig, 2.0, delTime, delFb * 5);
        sig = (sig * (1 - delMix)) + (delay * delMix);
        sig = FreeVerb2.ar(sig[0], sig[1], verbMix, verbDec, 0.8);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_Ancient, { arg in, out, choMix, verbMix, verbDec;
        var sig = In.ar(in, 2);
        var chorus = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.5).range(0.01, 0.02));
        sig = (sig * (1 - choMix)) + (chorus * choMix);
        sig = FreeVerb2.ar(sig[0], sig[1], verbMix, verbDec, 0.2); // Damped, ancient verb
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_Master, { arg in, out, lpf, lim, drive;
        var sig = In.ar(in, 2);
        sig = LPF.ar(sig, lpf);
        sig = (sig * (1 + (drive * 5))).tanh / (1 + (drive * 2));
        sig = Limiter.ar(sig, lim, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~celestialFx = Synth(\fx_Celestial, [
        \in, ~celestialBus, \out, ~masterBus,
        \delMix, ~buses.celDelMix, \delTime, ~buses.celDelTime, \delFb, ~buses.celDelFb,
        \verbMix, ~buses.celVerbMix, \verbDec, ~buses.celVerbDec
    ], ~fxGroup, \addToTail);

    ~ancientFx = Synth(\fx_Ancient, [
        \in, ~ancientBus, \out, ~masterBus,
        \choMix, ~buses.ancChoMix, \verbMix, ~buses.ancVerbMix, \verbDec, ~buses.ancVerbDec
    ], ~fxGroup, \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus, \out, 0,
        \lpf, ~buses.masterLpf, \lim, ~buses.masterLim, \drive, ~buses.tapeDrive
    ], ~masterGroup, \addToTail);

    // F. SYNTH STATE & MIDI
    ~notes = Array.fill(6, { Array.newClear(128) }); // Polyphonic zones 1-6
    ~saturnSynth = nil;
    ~saturnNote = nil;

    MIDIdef.cc(\sursockCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { kStr.contains("Time") } { mapped.linexp(0, 1, 0.01, 2.0) }
                    { kStr.contains("masterLim") } { mapped.linlin(0, 1, 0.5, 1.0) }
                    { mapped }; // Default 0-1 for Volumes, FX mixes, Drive, etc.

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\sursockOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        // Zone 1: Sol (Ancient Bus)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[0][noteNum] = ~notes[0][noteNum].add(Synth(\z1_Sol, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxSol.asMap,
                \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        // Zone 2: Luna (Celestial Bus)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[1][noteNum] = ~notes[1][noteNum].add(Synth(\z2_Luna, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxLuna.asMap,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // Zone 3: Mars (Ancient Bus)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[2][noteNum] = ~notes[2][noteNum].add(Synth(\z3_Mars, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxMars.asMap,
                \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        // Zone 4: Mercury (Celestial Bus)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[3][noteNum] = ~notes[3][noteNum].add(Synth(\z4_Merc, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxMerc.asMap,
                \vol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };

        // Zone 5: Jupiter (Ancient Bus)
        if((noteNum >= ~ccVals[\min5]) and: { noteNum <= ~ccVals[\max5] }) {
            ~notes[4][noteNum] = ~notes[4][noteNum].add(Synth(\z5_Jup, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxJup.asMap,
                \vol, ~buses.vol5.asMap, \pan, ~buses.pan5.asMap, \mute, ~buses.mute5.asMap,
                \lpf, ~buses.lpf5.asMap, \rq, ~buses.rq5.asMap, \hpf, ~buses.hpf5.asMap,
                \atk, ~buses.atk5.asMap, \dec, ~buses.dec5.asMap, \sus, ~buses.sus5.asMap, \rls, ~buses.rls5.asMap
            ], target: ~synthGroup));
        };

        // Zone 6: Juno (Celestial Bus)
        if((noteNum >= ~ccVals[\min6]) and: { noteNum <= ~ccVals[\max6] }) {
            ~notes[5][noteNum] = ~notes[5][noteNum].add(Synth(\z6_Juno, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxJuno.asMap,
                \vol, ~buses.vol6.asMap, \pan, ~buses.pan6.asMap, \mute, ~buses.mute6.asMap,
                \lpf, ~buses.lpf6.asMap, \rq, ~buses.rq6.asMap, \hpf, ~buses.hpf6.asMap,
                \atk, ~buses.atk6.asMap, \dec, ~buses.dec6.asMap, \sus, ~buses.sus6.asMap, \rls, ~buses.rls6.asMap
            ], target: ~synthGroup));
        };

        // Zone 7: Saturn (Monophonic, Ancient Bus)
        if((noteNum >= ~ccVals[\min7]) and: { noteNum <= ~ccVals[\max7] }) {
            if(~saturnSynth.isNil) {
                ~saturnSynth = Synth(\z7_Saturn, [
                    \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxSat.asMap,
                    \vol, ~buses.vol7.asMap, \pan, ~buses.pan7.asMap, \mute, ~buses.mute7.asMap,
                    \lpf, ~buses.lpf7.asMap, \rq, ~buses.rq7.asMap, \hpf, ~buses.hpf7.asMap,
                    \atk, ~buses.atk7.asMap, \dec, ~buses.dec7.asMap, \sus, ~buses.sus7.asMap, \rls, ~buses.rls7.asMap
                ], target: ~synthGroup);
            } {
                ~saturnSynth.set(\freq, freq, \gate, 1);
            };
            ~saturnNote = noteNum;
        };

    }, srcID: ~myUid);

    MIDIdef.noteOff(\sursockOff, { |vel, noteNum|
        // Polyphonic Zones
        ~notes.do { |zoneArray|
            if(zoneArray[noteNum].notNil) {
                zoneArray[noteNum].do(_.set(\gate, 0));
                zoneArray[noteNum] = nil;
            };
        };
        // Monophonic Saturn
        if(~saturnNote == noteNum) {
            if(~saturnSynth.notNil) {
                ~saturnSynth.set(\gate, 0);
                ~saturnSynth = nil;
            };
        };
    }, srcID: ~myUid);

    "Sursock Bronze V1.0 Engine Initialized.".postln;
});
)

// Source: design-synth-sursock-MIDI.scd [Block 4]
// MODE: design
// THEME: STEP 4: ADVANCED UI
// KEYWORDS: advanced, design, hpf, limiter, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(7);
    var tabButtons = Array.newClear(7);
    var zoneNames = ["Sol", "Luna", "Mars", "Mercury", "Jupiter", "Juno", "Saturn"];
    var uniqueFxNames = ["Radiance Spread", "Grain Drift", "Impact Grit", "Prophecy Jitter", "Planetary Orbit", "Veil Shimmer", "Temporal Shift"];
    var uniqueFxKeys = [\fxSol, \fxLuna, \fxMars, \fxMerc, \fxJup, \fxJuno, \fxSat];

    if(~surWin.notNil and: { ~surWin.isClosed.not }) { ~surWin.close };
    ~ui = ();

    // FIX 1: Increased window height from 800 to 860 to prevent clipping
    ~surWin = Window("The Sursock Bronze Control", Rect(100, 100, 680, 860));
    ~surWin.view.background = Color.fromHexString("#2C241B"); // Bronze-ish dark

    ~tabContainer = CompositeView(~surWin, Rect(15, 15, 650, 40)).decorator_(FlowLayout(Rect(0,0,650,40), 0@0, 5@0));
    ~pagesContainer = CompositeView(~surWin, Rect(15, 65, 650, 540));
    // FIX 2: Increased FX container height from 170 to 220
    ~fxContainer = CompositeView(~surWin, Rect(15, 615, 650, 220));

    // --- 1. TAB CONTROLS ---
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D4AF37"), Color.gray(0.3)); // Gold active
            b.states_([[zoneNames[i], textColor, bgColor]]);
        };
    };

    zoneNames.do { |name, i|
        tabButtons[i] = Button(~tabContainer, 88@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // --- 2. PAGINATED ZONE BUILDER ---
    makeZone = { |name, idx, pageIndex, fxName, fxKey|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 15@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        // Header & Mute
        StaticText(box, 450@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 18, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        // Horizontal Mix & Mapping
        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 600@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 120).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 600@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 120).setColors(stringColor: Color.white);

        StaticText(box, 600@8).background_(Color.gray(0.3)); // Divider

        // Filters
        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        // Envelopes
        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.green(0.8));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.green(0.8));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.green(0.8));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.green(0.8));

        // Unique FX
        StaticText(box, 600@8).background_(Color.gray(0.3)); // Divider
        ~ui[fxKey] = EZSlider(box, 600@40, fxName ++ " (" ++ ~cc[fxKey] ++ ")", \amp, { |sl| ~buses[fxKey].set(sl.value); ~ccVals[fxKey] = sl.value; }, ~ccVals[fxKey], labelWidth: 180).setColors(stringColor: Color.fromHexString("#D4AF37"));
    };

    7.do { |i| makeZone.value(zoneNames[i], i+1, i, uniqueFxNames[i], uniqueFxKeys[i]); };
    switchTab.value(0);

    // --- 3. BOTTOM: GLOBAL FX ---
    // FIX 3: Container uses the new 220 height in its internal layout bounds
    ~fxContainer.background_(Color.gray(0.1, 0.4)).decorator_(FlowLayout(Rect(0,0,650,220), 15@10, 10@10));
    StaticText(~fxContainer, 620@20).string_("CELESTIAL & ANCIENT GROUP FX").stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\celDelMix] = EZSlider(~fxContainer, 300@25, "Cel Delay (CC" ++ ~cc[\celDelMix] ++ ")", \amp, { |sl| ~buses.celDelMix.set(sl.value); ~ccVals[\celDelMix] = sl.value; }, ~ccVals[\celDelMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\celVerbMix] = EZSlider(~fxContainer, 300@25, "Cel Verb (CC" ++ ~cc[\celVerbMix] ++ ")", \amp, { |sl| ~buses.celVerbMix.set(sl.value); ~ccVals[\celVerbMix] = sl.value; }, ~ccVals[\celVerbMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\ancChoMix] = EZSlider(~fxContainer, 300@25, "Anc Chorus (CC" ++ ~cc[\ancChoMix] ++ ")", \amp, { |sl| ~buses.ancChoMix.set(sl.value); ~ccVals[\ancChoMix] = sl.value; }, ~ccVals[\ancChoMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\ancVerbMix] = EZSlider(~fxContainer, 300@25, "Anc Verb (CC" ++ ~cc[\ancVerbMix] ++ ")", \amp, { |sl| ~buses.ancVerbMix.set(sl.value); ~ccVals[\ancVerbMix] = sl.value; }, ~ccVals[\ancVerbMix], labelWidth: 120).setColors(stringColor: Color.white);

    StaticText(~fxContainer, 620@20).string_("MASTER FX").stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 14, true)).align_(\center);

    // FIX 4: Widened Master knobs slightly to prevent label text from overlapping on certain OS fonts
    ~ui[\masterLpf] = EZKnob(~fxContainer, 160@40, "Master LPF " ++ ~cc[\masterLpf], ControlSpec(20, 20000, \exp), { |kn| ~buses.masterLpf.set(kn.value); ~ccVals[\masterLpf] = kn.value; }, ~ccVals[\masterLpf], layout: \horz).setColors(stringColor: Color.white);
    ~ui[\masterLim] = EZKnob(~fxContainer, 160@40, "Limiter " ++ ~cc[\masterLim], ControlSpec(0.5, 1.0, \lin), { |kn| ~buses.masterLim.set(kn.value); ~ccVals[\masterLim] = kn.value; }, ~ccVals[\masterLim], layout: \horz).setColors(stringColor: Color.white);
    ~ui[\tapeDrive] = EZKnob(~fxContainer, 160@40, "Tape Drive " ++ ~cc[\tapeDrive], \amp, { |kn| ~buses.tapeDrive.set(kn.value); ~ccVals[\tapeDrive] = kn.value; }, ~ccVals[\tapeDrive], layout: \horz).setColors(stringColor: Color.white);

    ~surWin.front;

    // --- 4. DATA POLLING ---
    ~guiRoutine = Routine({
        loop {
            ~ui.keysValuesDo { |key, widget|
                var pref;
                if(widget.notNil) {
                    if(key.asString.contains("range")) {
                        pref = key.asString.last.asString;
                        widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                    } {
                        widget.value = ~ccVals[key];
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~surWin.onClose = {
        ~guiRoutine.stop; ~surWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: design-synth-sursock-MIDI.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~surWin.notNil and: { ~surWin.isClosed.not }) { ~surWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do { |zoneArray|
        if(zoneArray.notNil) {
            zoneArray.do { |synths|
                if(synths.notNil) { synths.do(_.set(\gate, 0)) };
            };
        };
    };
    ~notes = nil;
};

if(~saturnSynth.notNil) { ~saturnSynth.set(\gate, 0); ~saturnSynth = nil; };

~celestialFx.free; ~ancientFx.free; ~masterFx.free;
~buses.keysValuesDo { |key, bus| bus.free };
~celestialBus.free; ~ancientBus.free; ~masterBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

"Sursock Bronze cleanup complete.".postln;
)

// Source: design-synth-sursock-OSC.scd [Block 3]
// MODE: design
// THEME: A. INITIAL STATES DICTIONARY
// KEYWORDS: combl, design, dictionary, freeverb2, fx_Ancient, fx_Celestial, fx_Master, hpf, initial, rlpf, saw, sinosc, states, z1_Sol, z2_Luna, z3_Mars, z4_Merc, z5_Jup, z6_Juno, z7_Saturn
(
s.options.memSize = 131072;
s.boot;

s.waitForBoot({
    var i;

    // A. INITIAL STATES DICTIONARY
    ~ccVals = (
        // Volumes (Conservative for headroom)
        vol1: 0.3, vol2: 0.35, vol3: 0.25, vol4: 0.3, vol5: 0.2, vol6: 0.28, vol7: 0.25,
        // Panning (Distributed)
        pan1: 0.0, pan2: -0.4, pan3: 0.4, pan4: -0.2, pan5: 0.0, pan6: 0.2, pan7: 0.0,
        // Mutes (Off)
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0, mute5: 0.0, mute6: 0.0, mute7: 0.0,
        // Ranges
        min1: 0, min2: 0, min3: 0, min4: 0, min5: 0, min6: 0, min7: 0,
        max1: 127, max2: 127, max3: 127, max4: 127, max5: 127, max6: 127, max7: 127,
        // Filters
        lpf1: 12000, lpf2: 8000, lpf3: 5000, lpf4: 7000, lpf5: 10000, lpf6: 9000, lpf7: 5000,
        rq1: 0.2, rq2: 0.1, rq3: 0.5, rq4: 0.3, rq5: 0.3, rq6: 0.1, rq7: 0.4,
        hpf1: 80, hpf2: 200, hpf3: 150, hpf4: 300, hpf5: 60, hpf6: 100, hpf7: 40,
        // Envelopes
        atk1: 0.05, dec1: 0.4, sus1: 0.7, rls1: 0.5,
        atk2: 0.1, dec2: 0.8, sus2: 0.5, rls2: 1.0,
        atk3: 0.01, dec3: 0.1, sus3: 0.0, rls3: 0.2,
        atk4: 0.02, dec4: 0.3, sus4: 0.6, rls4: 0.4,
        atk5: 0.15, dec5: 0.6, sus5: 0.8, rls5: 0.8,
        atk6: 0.2, dec6: 1.0, sus6: 0.7, rls6: 1.2,
        atk7: 0.4, dec7: 2.0, sus7: 0.9, rls7: 3.0,
        // Unique FX (All 0.0)
        fxSol: 0.0, fxLuna: 0.0, fxMars: 0.0, fxMerc: 0.0, fxJup: 0.0, fxJuno: 0.0, fxSat: 0.0,
        // Group & Master FX (All wet mixes 0.0)
        celDelMix: 0.0, celDelTime: 0.33, celDelFb: 0.4,
        celVerbMix: 0.0, celVerbDec: 0.6,
        ancChoMix: 0.0, ancVerbMix: 0.0, ancVerbDec: 0.5,
        masterLpf: 18000, masterLim: 0.95, tapeDrive: 0.0
    );

    // B. CONTROL BUSES
    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~celestialBus = Bus.audio(s, 2);
    ~ancientBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS
    SynthDef(\z1_Sol, { arg out, freq=440, gate=1, vol=0.3, pan=0, mute=0, lpf=12000, rq=0.2, hpf=80, atk=0.05, dec=0.4, sus=0.7, rls=0.5, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var modIdx = 1 + (uniqueFx * 4);
        var modRatio = 1 + uniqueFx;
        var mod = SinOsc.ar(freq * modRatio) * freq * modIdx;
        var sig = SinOsc.ar(freq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.7));
    }).add;

    SynthDef(\z2_Luna, { arg out, freq=440, gate=1, vol=0.35, pan=0, mute=0, lpf=8000, rq=0.1, hpf=200, atk=0.1, dec=0.8, sus=0.5, rls=1.0, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var trig = Dust.ar(15 + (uniqueFx * 30));
        var drift = LFNoise2.kr(2) * uniqueFx * 0.1;
        var sig = GrainSin.ar(1, trig, 0.08, freq * (1 + drift), 0);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.7));
    }).add;

    SynthDef(\z3_Mars, { arg out, freq=440, gate=1, vol=0.25, pan=0, mute=0, lpf=5000, rq=0.5, hpf=150, atk=0.01, dec=0.1, sus=0, rls=0.2, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exc = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.05));
        var delayTime = freq.reciprocal.clip(0.0001, 0.19);
        var sig = CombL.ar(exc, 0.2, delayTime, rls);
        sig = (sig * (1 + (uniqueFx * 4))).tanh;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.7));
    }).add;

    SynthDef(\z4_Merc, { arg out, freq=440, gate=1, vol=0.3, pan=0, mute=0, lpf=7000, rq=0.3, hpf=300, atk=0.02, dec=0.3, sus=0.6, rls=0.4, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var jitter = LFNoise0.kr(12) * uniqueFx * 0.05;
        var sig = Pulse.ar(freq * (1 + jitter), 0.5 + (uniqueFx * 0.3)) + Saw.ar(freq * 1.01);
        sig = sig * (1 - (LFNoise1.kr(20) * uniqueFx * 0.5));
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.4));
    }).add;

    SynthDef(\z5_Jup, { arg out, freq=440, gate=1, vol=0.2, pan=0, mute=0, lpf=10000, rq=0.3, hpf=60, atk=0.15, dec=0.6, sus=0.8, rls=0.8, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var detune = 0.01 + (uniqueFx * 0.03);
        var sig = Splay.ar(Saw.ar(freq * [1 - detune, 1, 1 + detune]));
        var orbitPan = pan + (SinOsc.kr(0.2) * uniqueFx);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Balance2.ar(sig[0], sig[1], orbitPan, env * vol * (1 - mute) * 0.7));
    }).add;

    SynthDef(\z6_Juno, { arg out, freq=440, gate=1, vol=0.28, pan=0, mute=0, lpf=9000, rq=0.1, hpf=100, atk=0.2, dec=1.0, sus=0.7, rls=1.2, uniqueFx=0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var lfo = SinOsc.kr(1 + (uniqueFx * 4));
        var mod = SinOsc.ar(freq * 2.01);
        var modIndex = 0.5 + (uniqueFx * 1.5) + (lfo * uniqueFx * 0.5);
        var sig = SinOsc.ar(freq, mod * modIndex);
        var octLayer = SinOsc.ar(freq * 4, mod * modIndex) * uniqueFx * 0.4;
        var dynamicLpf = lpf * (1 + (lfo * uniqueFx * 0.3));

		sig = sig + octLayer;
        sig = RLPF.ar(HPF.ar(sig, hpf), dynamicLpf.clip(20, 20000), 1.0 - rq.clip(0, 0.95));

        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.6));
    }).add;

    SynthDef(\z7_Saturn, { arg out, freq=110, gate=1, vol=0.25, pan=0, mute=0, lpf=5000, rq=0.4, hpf=40, atk=0.4, dec=2.0, sus=0.9, rls=3.0, uniqueFx=0;
        var lagFreq = Lag.kr(freq, 0.2);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var timeShift = SinOsc.kr(0.02) * uniqueFx;
        var mod = SinOsc.ar(lagFreq * (2 + timeShift)) * lagFreq * (1 + uniqueFx);
        var sig = SinOsc.ar(lagFreq * 0.5) + SinOsc.ar(lagFreq + mod);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, 1.0 - rq.clip(0, 0.95));
        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute) * 0.5));
    }).add;

    SynthDef(\fx_Celestial, { arg in, out, delMix, delTime, delFb, verbMix, verbDec;
        var sig = In.ar(in, 2);
        var delay = CombC.ar(sig, 2.0, delTime, delFb * 5);
        sig = (sig * (1 - delMix)) + (delay * delMix);
        sig = FreeVerb2.ar(sig[0], sig[1], verbMix, verbDec, 0.8);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_Ancient, { arg in, out, choMix, verbMix, verbDec;
        var sig = In.ar(in, 2);
        var chorus = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.5).range(0.01, 0.02));
        sig = (sig * (1 - choMix)) + (chorus * choMix);
        sig = FreeVerb2.ar(sig[0], sig[1], verbMix, verbDec, 0.2);
        Out.ar(out, sig);
    }).add;

    SynthDef(\fx_Master, { arg in, out, lpf, lim, drive;
        var sig = In.ar(in, 2);
        sig = LPF.ar(sig, lpf);
        sig = LeakDC.ar(sig);
        sig = (sig * (1 + (drive * 5))).tanh / (1 + (drive * 2));
        sig = Limiter.ar(sig, lim, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~celestialFx = Synth(\fx_Celestial, [
        \in, ~celestialBus, \out, ~masterBus,
        \delMix, ~buses.celDelMix.asMap, \delTime, ~buses.celDelTime.asMap, \delFb, ~buses.celDelFb.asMap,
        \verbMix, ~buses.celVerbMix.asMap, \verbDec, ~buses.celVerbDec.asMap
    ], ~fxGroup, \addToTail);

    ~ancientFx = Synth(\fx_Ancient, [
        \in, ~ancientBus, \out, ~masterBus,
        \choMix, ~buses.ancChoMix.asMap, \verbMix, ~buses.ancVerbMix.asMap, \verbDec, ~buses.ancVerbDec.asMap
    ], ~fxGroup, \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus, \out, 0,
        \lpf, ~buses.masterLpf.asMap, \lim, ~buses.masterLim.asMap, \drive, ~buses.tapeDrive.asMap
    ], ~masterGroup, \addToTail);

    // F. SYNTH STATE & OSC
    ~notes = Array.fill(6, { Array.newClear(128) }); // Polyphonic zones 1-6
    ~saturnSynth = nil;
    ~saturnNote = nil;

    OSCdef(\sursockCC, { |msg|
        var num = msg[1].asInteger;
        var val = msg[2].asFloat;
        var mapped = val / 127.0;

        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { kStr.contains("Time") } { mapped.linexp(0, 1, 0.01, 2.0) }
                    { kStr.contains("masterLim") } { mapped.linlin(0, 1, 0.5, 1.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, '/sursock/cc');

    OSCdef(\sursockOn, { |msg|
        var noteNum = msg[1].asInteger;
        var freq = noteNum.midicps;

        // Zone 1: Sol (Ancient Bus)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[0][noteNum] = ~notes[0][noteNum].add(Synth(\z1_Sol, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxSol.asMap,
                \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        // Zone 2: Luna (Celestial Bus)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[1][noteNum] = ~notes[1][noteNum].add(Synth(\z2_Luna, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxLuna.asMap,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        // Zone 3: Mars (Ancient Bus)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[2][noteNum] = ~notes[2][noteNum].add(Synth(\z3_Mars, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxMars.asMap,
                \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        // Zone 4: Mercury (Celestial Bus)
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[3][noteNum] = ~notes[3][noteNum].add(Synth(\z4_Merc, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxMerc.asMap,
                \vol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };

        // Zone 5: Jupiter (Ancient Bus)
        if((noteNum >= ~ccVals[\min5]) and: { noteNum <= ~ccVals[\max5] }) {
            ~notes[4][noteNum] = ~notes[4][noteNum].add(Synth(\z5_Jup, [
                \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxJup.asMap,
                \vol, ~buses.vol5.asMap, \pan, ~buses.pan5.asMap, \mute, ~buses.mute5.asMap,
                \lpf, ~buses.lpf5.asMap, \rq, ~buses.rq5.asMap, \hpf, ~buses.hpf5.asMap,
                \atk, ~buses.atk5.asMap, \dec, ~buses.dec5.asMap, \sus, ~buses.sus5.asMap, \rls, ~buses.rls5.asMap
            ], target: ~synthGroup));
        };

        // Zone 6: Juno (Celestial Bus)
        if((noteNum >= ~ccVals[\min6]) and: { noteNum <= ~ccVals[\max6] }) {
            ~notes[5][noteNum] = ~notes[5][noteNum].add(Synth(\z6_Juno, [
                \out, ~celestialBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxJuno.asMap,
                \vol, ~buses.vol6.asMap, \pan, ~buses.pan6.asMap, \mute, ~buses.mute6.asMap,
                \lpf, ~buses.lpf6.asMap, \rq, ~buses.rq6.asMap, \hpf, ~buses.hpf6.asMap,
                \atk, ~buses.atk6.asMap, \dec, ~buses.dec6.asMap, \sus, ~buses.sus6.asMap, \rls, ~buses.rls6.asMap
            ], target: ~synthGroup));
        };

        // Zone 7: Saturn (Monophonic, Ancient Bus)
        if((noteNum >= ~ccVals[\min7]) and: { noteNum <= ~ccVals[\max7] }) {
            if(~saturnSynth.isNil) {
                ~saturnSynth = Synth(\z7_Saturn, [
                    \out, ~ancientBus, \freq, freq, \gate, 1, \uniqueFx, ~buses.fxSat.asMap,
                    \vol, ~buses.vol7.asMap, \pan, ~buses.pan7.asMap, \mute, ~buses.mute7.asMap,
                    \lpf, ~buses.lpf7.asMap, \rq, ~buses.rq7.asMap, \hpf, ~buses.hpf7.asMap,
                    \atk, ~buses.atk7.asMap, \dec, ~buses.dec7.asMap, \sus, ~buses.sus7.asMap, \rls, ~buses.rls7.asMap
                ], target: ~synthGroup);
            } {
                ~saturnSynth.set(\freq, freq, \gate, 1);
            };
            ~saturnNote = noteNum;
        };

    }, '/sursock/noteOn');

    OSCdef(\sursockOff, { |msg|
        var noteNum = msg[1].asInteger;
        // Polyphonic Zones
        ~notes.do { |zoneArray|
            if(zoneArray[noteNum].notNil) {
                zoneArray[noteNum].do(_.set(\gate, 0));
                zoneArray[noteNum] = nil;
            };
        };
        // Monophonic Saturn
        if(~saturnNote == noteNum) {
            if(~saturnSynth.notNil) {
                ~saturnSynth.set(\gate, 0);
                ~saturnSynth = nil;
            };
        };
    }, '/sursock/noteOff');

    // Master Panic OSC Listener
    OSCdef(\sursockPanic, { |msg|
        if(~notes.notNil) {
            ~notes.do { |zoneArray|
                if(zoneArray.notNil) {
                    zoneArray.do { |synths, i|
                        if(synths.notNil) {
                            synths.do(_.set(\gate, 0));
                            zoneArray[i] = nil;
                        };
                    };
                };
            };
        };
        if(~saturnSynth.notNil) { ~saturnSynth.set(\gate, 0); ~saturnSynth = nil; };
        "OSC: Master Note Off triggered.".postln;
    }, '/sursock/panic');

    "Sursock Bronze V1.0 (OSC) Engine Initialized.".postln;
});
)

// Source: design-synth-sursock-OSC.scd [Block 4]
// MODE: design
// THEME: STEP 4: ADVANCED UI
// KEYWORDS: advanced, design, hpf, limiter, step
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(7);
    var tabButtons = Array.newClear(7);
    var zoneNames = ["Sol", "Luna", "Mars", "Mercury", "Jupiter", "Juno", "Saturn"];
    var uniqueFxNames = ["Radiance Spread", "Grain Drift", "Impact Grit", "Prophecy Jitter", "Planetary Orbit", "Veil Shimmer", "Temporal Shift"];
    var uniqueFxKeys = [\fxSol, \fxLuna, \fxMars, \fxMerc, \fxJup, \fxJuno, \fxSat];
    var screen, actualHeight, bounds;

    if(~surWin.notNil and: { ~surWin.isClosed.not }) { ~surWin.close };
    ~ui = ();

    screen = Window.availableBounds;
    actualHeight = min(860, screen.height - 50);
    bounds = Rect(0, 0, 680, actualHeight).center_(screen.center);

    ~surWin = Window("The Sursock Bronze Control (OSC)", bounds, scroll: true);
    ~surWin.view.background = Color.fromHexString("#2C241B"); // Bronze-ish dark

    ~tabContainer = CompositeView(~surWin, Rect(15, 15, 650, 40)).decorator_(FlowLayout(Rect(0,0,650,40), 0@0, 5@0));
    ~pagesContainer = CompositeView(~surWin, Rect(15, 65, 650, 540));
    ~fxContainer = CompositeView(~surWin, Rect(15, 615, 650, 220));

    // --- 1. TAB CONTROLS ---
    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#D4AF37"), Color.gray(0.3)); // Gold active
            b.states_([[zoneNames[i], textColor, bgColor]]);
        };
    };

    zoneNames.do { |name, i|
        tabButtons[i] = Button(~tabContainer, 88@35).states_([[name, Color.white, Color.gray(0.3)]]).action_({ switchTab.value(i) });
    };

    // --- 2. PAGINATED ZONE BUILDER ---
    makeZone = { |name, idx, pageIndex, fxName, fxKey|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;
        var rLabel, vLabel;

        pref = idx.asString;
        kSize = 80@95;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.15, 0.9)).decorator_(FlowLayout(box.bounds, 15@15, 15@10)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        minKey = ("min"++pref).asSymbol;
        maxKey = ("max"++pref).asSymbol;
        vKey = ("vol"++pref).asSymbol;
        pKey = ("pan"++pref).asSymbol;
        hKey = ("hpf"++pref).asSymbol;
        lKey = ("lpf"++pref).asSymbol;
        rKey = ("rq"++pref).asSymbol;
        aKey = ("atk"++pref).asSymbol;
        dKey = ("dec"++pref).asSymbol;
        sKey = ("sus"++pref).asSymbol;
        rlsKey = ("rls"++pref).asSymbol;

        // Header & Mute
        StaticText(box, 450@30).string_("ZONE " ++ pref ++ ": " ++ name).stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 18, true));
        ~ui[mKey] = Button(box, 140@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(60, 60, 60)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.red(0.6)]
        ]).action_({ |b| ~buses[mKey].set(b.value); ~ccVals[mKey] = b.value; });

        // Horizontal Mix & Mapping
        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 600@35, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 120).setColors(stringColor: Color.white);

        vLabel = "Vol (CC" ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 600@35, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value; }, ~ccVals[vKey], labelWidth: 120).setColors(stringColor: Color.white);

        StaticText(box, 600@8).background_(Color.gray(0.3)); // Divider

        // Filters
        ~ui[pKey] = EZKnob(box, kSize, "Pan " ++ ~cc[pKey], \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value; }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF " ++ ~cc[hKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value; }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF " ++ ~cc[lKey], ControlSpec(20, 20000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value; }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res " ++ ~cc[rKey], ControlSpec(1.0, 0.05, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value; }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        // Envelopes
        ~ui[aKey] = EZKnob(box, kSize, "Atk " ++ ~cc[aKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value; }, ~ccVals[aKey]).setColors(stringColor: Color.green(0.8));
        ~ui[dKey] = EZKnob(box, kSize, "Dec " ++ ~cc[dKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value; }, ~ccVals[dKey]).setColors(stringColor: Color.green(0.8));
        ~ui[sKey] = EZKnob(box, kSize, "Sus " ++ ~cc[sKey], \amp, { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value; }, ~ccVals[sKey]).setColors(stringColor: Color.green(0.8));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls " ++ ~cc[rlsKey], ControlSpec(0.01, 10.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value; }, ~ccVals[rlsKey]).setColors(stringColor: Color.green(0.8));

        // Unique FX
        StaticText(box, 600@8).background_(Color.gray(0.3)); // Divider
        ~ui[fxKey] = EZSlider(box, 600@40, fxName ++ " (" ++ ~cc[fxKey] ++ ")", \amp, { |sl| ~buses[fxKey].set(sl.value); ~ccVals[fxKey] = sl.value; }, ~ccVals[fxKey], labelWidth: 180).setColors(stringColor: Color.fromHexString("#D4AF37"));
    };

    7.do { |i| makeZone.value(zoneNames[i], i+1, i, uniqueFxNames[i], uniqueFxKeys[i]); };
    switchTab.value(0);

    // --- 3. BOTTOM: GLOBAL FX & PANIC ---
    ~fxContainer.background_(Color.gray(0.1, 0.4)).decorator_(FlowLayout(Rect(0,0,650,220), 15@10, 10@10));

    StaticText(~fxContainer, 500@20).string_("CELESTIAL & ANCIENT GROUP FX").stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 14, true)).align_(\center);

    Button(~fxContainer, 110@20).states_([
        ["PANIC (ALL OFF)", Color.white, Color.red(0.6)]
    ]).action_({
        if(~notes.notNil) {
            ~notes.do { |zoneArray|
                if(zoneArray.notNil) {
                    zoneArray.do { |synths, i|
                        if(synths.notNil) {
                            synths.do(_.set(\gate, 0));
                            zoneArray[i] = nil;
                        };
                    };
                };
            };
        };
        if(~saturnSynth.notNil) { ~saturnSynth.set(\gate, 0); ~saturnSynth = nil; };
        "GUI: Master Note Off triggered.".postln;
    });

    ~ui[\celDelMix] = EZSlider(~fxContainer, 300@25, "Cel Delay (CC" ++ ~cc[\celDelMix] ++ ")", \amp, { |sl| ~buses.celDelMix.set(sl.value); ~ccVals[\celDelMix] = sl.value; }, ~ccVals[\celDelMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\celVerbMix] = EZSlider(~fxContainer, 300@25, "Cel Verb (CC" ++ ~cc[\celVerbMix] ++ ")", \amp, { |sl| ~buses.celVerbMix.set(sl.value); ~ccVals[\celVerbMix] = sl.value; }, ~ccVals[\celVerbMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\ancChoMix] = EZSlider(~fxContainer, 300@25, "Anc Chorus (CC" ++ ~cc[\ancChoMix] ++ ")", \amp, { |sl| ~buses.ancChoMix.set(sl.value); ~ccVals[\ancChoMix] = sl.value; }, ~ccVals[\ancChoMix], labelWidth: 120).setColors(stringColor: Color.white);
    ~ui[\ancVerbMix] = EZSlider(~fxContainer, 300@25, "Anc Verb (CC" ++ ~cc[\ancVerbMix] ++ ")", \amp, { |sl| ~buses.ancVerbMix.set(sl.value); ~ccVals[\ancVerbMix] = sl.value; }, ~ccVals[\ancVerbMix], labelWidth: 120).setColors(stringColor: Color.white);

    StaticText(~fxContainer, 620@20).string_("MASTER FX").stringColor_(Color.fromHexString("#D4AF37")).font_(Font("Arial", 14, true)).align_(\center);

    ~ui[\masterLpf] = EZKnob(~fxContainer, 160@40, "Master LPF " ++ ~cc[\masterLpf], ControlSpec(20, 20000, \exp), { |kn| ~buses.masterLpf.set(kn.value); ~ccVals[\masterLpf] = kn.value; }, ~ccVals[\masterLpf], layout: \horz).setColors(stringColor: Color.white);
    ~ui[\masterLim] = EZKnob(~fxContainer, 160@40, "Limiter " ++ ~cc[\masterLim], ControlSpec(0.5, 1.0, \lin), { |kn| ~buses.masterLim.set(kn.value); ~ccVals[\masterLim] = kn.value; }, ~ccVals[\masterLim], layout: \horz).setColors(stringColor: Color.white);
    ~ui[\tapeDrive] = EZKnob(~fxContainer, 160@40, "Tape Drive " ++ ~cc[\tapeDrive], \amp, { |kn| ~buses.tapeDrive.set(kn.value); ~ccVals[\tapeDrive] = kn.value; }, ~ccVals[\tapeDrive], layout: \horz).setColors(stringColor: Color.white);

    ~surWin.front;

    // --- 4. DATA POLLING ---
    ~guiRoutine = Routine({
        loop {
            if(~ui.notNil and: { ~surWin.isClosed.not }) {
                ~ui.keysValuesDo { |key, widget|
                    var pref;
                    if(widget.notNil) {
                        if(key.asString.contains("range")) {
                            pref = key.asString.last.asString;
                            widget.value = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                        } {
                            widget.value = ~ccVals[key];
                        };
                    };
                };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~surWin.onClose = {
        ~guiRoutine.stop; ~surWin = nil; ~ui = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: palmhouse-synth-v2.scd [Block 3]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, dynklank, freeverb2, fx_GroupReverb, fx_GroupTremolo, fx_Master, pulse, rlpf, sinosc, zone1_Earth, zone2_Iron, zone3_Foliage, zone4_Glass
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. BUFFERS
    ~wtBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~wtBuf.sine1([1, 0.6, 0.3, 0.15, 0.08, 0.04], true, true, true);
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        vol1: 0.8, vol2: 0.8, vol3: 0.8, vol4: 0.8,
        bassRes: 0.5, ironDecay: 0.5, folLfoRate: 2.0, folLfoDepth: 0.1,
        tremRate: 5.0, tremDepth: 0.5, verbMix: 0.3, verbDecay: 0.6
    );

    // Generate buses dynamically from the dictionary
    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~reverbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS

    // --- EFFECTS ---
    SynthDef(\fx_GroupTremolo, { |in, out, rateBus, depthBus|
        var sig = In.ar(in, 2);
        var rate = In.kr(rateBus);
        var depth = In.kr(depthBus);
        var mod = SinOsc.kr(rate).range(1.0 - depth, 1.0);
        Out.ar(out, sig * mod);
    }).add;

    SynthDef(\fx_GroupReverb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var decay = In.kr(decayBus);
        var verb = FreeVerb2.ar(sig[0], sig[1], mix, decay, 0.2);
        Out.ar(out, verb);
    }).add;

    SynthDef(\fx_Master, { |in, out=0|
        var sig = In.ar(in, 2);
        sig = LPF.ar(sig, 14000);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // --- GENERATORS ---

    // Zone 1: Deep Earth (Velocity -> Sub Amplitude Exponentially)
    SynthDef(\zone1_Earth, { arg out=0, freq=65.41, gate=1, vel=0.8, resBus, zoneVol=1.0;
        var lagFreq = Lag.kr(freq, 0.3);
        var res = In.kr(resBus).linexp(0, 1, 1.0, 0.1);
        var env = EnvGen.kr(Env.asr(0.8, 1.0, 1.5), gate, doneAction: 2);
        var sig = Pulse.ar([lagFreq * 0.99, lagFreq * 1.01], 0.5) * 0.3;

        // VELOCITY MAPPING: Exponential curve for the sub oscillator
        var subVel = vel.pow(2);
        var sub = SinOsc.ar(lagFreq * 0.5) * 0.8 * subVel;

        sig = RLPF.ar(sig + sub, lagFreq * 4, res);
        sig = (sig * 1.5).tanh;
        Out.ar(out, Pan2.ar(sig * env * zoneVol, 0));
    }).add;

    // Zone 2: Cast Iron (Velocity -> Decay Time)
    SynthDef(\zone2_Iron, { arg out=0, freq=261.6, gate=1, vel=0.8, decayBus, zoneVol=1.0;
        // VELOCITY MAPPING: Harder strikes ring out longer
        var baseDecay = In.kr(decayBus).linlin(0, 1, 0.1, 4.0);
        var velDecay = vel.linlin(0.01, 1.0, 0.2, 1.5);
        var env = EnvGen.kr(Env.asr(0.01, 1.0, 1.0), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.05));
        var freqs = [1, 2.76, 5.4, 8.9, 13.3] * freq;
        var amps = [1.0, 0.6, 0.3, 0.15, 0.05];
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * baseDecay * velDecay;
        var sig = DynKlank.ar(`[freqs, amps, rings], exciter);
        sig = sig + CombC.ar(sig, 0.1, 0.02, 0.4, 0.3);
        Out.ar(out, Pan2.ar(sig * env * vel * zoneVol, 0));
    }).add;

    // Zone 3: Foliage Pad (Velocity Ignored + Internal LFO)
    SynthDef(\zone3_Foliage, { arg out=0, freq=523.25, gate=1, vel=0.8, rateBus, depthBus, bufnum, zoneVol=1.0;
        // INTERNAL MODULATION: LFO applied to the wavetable read frequency
        var lfo = SinOsc.kr(In.kr(rateBus)).range(1.0 - In.kr(depthBus), 1.0 + In.kr(depthBus));
        var env = EnvGen.kr(Env.asr(1.2, 1.0, 2.0), gate, doneAction: 2);

        // VELOCITY MAPPING: Ignored. Fixed amplitude used instead.
        var fixedAmp = 0.4;

        var sig = COsc.ar(bufnum, freq * [0.995, 1.005] * lfo, 1.0);
        sig = LPF.ar(sig, 3000);
        sig = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.3).range(0.015, 0.025), 0.6);
        Out.ar(out, Pan2.ar(sig * env * fixedAmp * zoneVol, 0));
    }).add;

    // Zone 4: Sparkling Glass (Internal Pitch Envelope)
    SynthDef(\zone4_Glass, { arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=1.0;
        var env = EnvGen.kr(Env.asr(0.05, 1.0, 1.5), gate, doneAction: 2);

        // INTERNAL MODULATION: Rapid transient pitch envelope
        var pitchEnv = EnvGen.kr(Env([2.5, 1.0], [0.08], \exp));

        var exciter = PinkNoise.ar;
        var sig = Resonz.ar(exciter, freq * [1, 2.01, 3.05] * pitchEnv, 0.005).sum;
        sig = sig + CombL.ar(sig, 0.2, 0.04, 1.5, 0.6);
        Out.ar(out, Pan2.ar(sig * env * vel * zoneVol * 25.0, 0));
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~tremoloFx = Synth(\fx_GroupTremolo, [
        \in, ~groupBus, \out, ~reverbBus,
        \rateBus, ~buses.tremRate, \depthBus, ~buses.tremDepth
    ], target: ~fxGroup, addAction: \addToTail);

    ~reverbFx = Synth(\fx_GroupReverb, [
        \in, ~reverbBus, \out, ~masterBus,
        \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay
    ], target: ~fxGroup, addAction: \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus, \out, 0
    ], target: ~masterGroup, addAction: \addToTail);

    // F. SYNTH STATE & MIDI
    ~notes = Array.newClear(128);
    ~monoBassSynth = nil;
    ~monoBassNote = nil;

    MIDIdef.cc(\globalCC, { |val, num|
        var mapped = val / 127.0;
        case
            { num == ~cc.vol1 } { ~buses.vol1.set(mapped); ~ccVals[\vol1] = mapped; }
            { num == ~cc.vol2 } { ~buses.vol2.set(mapped); ~ccVals[\vol2] = mapped; }
            { num == ~cc.vol3 } { ~buses.vol3.set(mapped); ~ccVals[\vol3] = mapped; }
            { num == ~cc.vol4 } { ~buses.vol4.set(mapped); ~ccVals[\vol4] = mapped; }
            { num == ~cc.bassRes } { ~buses.bassRes.set(mapped); ~ccVals[\bassRes] = mapped; }
            { num == ~cc.ironDecay } { ~buses.ironDecay.set(mapped); ~ccVals[\ironDecay] = mapped; }
            { num == ~cc.folLfoRate } { var r = mapped.linlin(0,1,0.1,10); ~buses.folLfoRate.set(r); ~ccVals[\folLfoRate] = r; }
            { num == ~cc.folLfoDepth } { ~buses.folLfoDepth.set(mapped); ~ccVals[\folLfoDepth] = mapped; }
            { num == ~cc.tremRate } { var r = mapped.linlin(0,1,0.1,15); ~buses.tremRate.set(r); ~ccVals[\tremRate] = r; }
            { num == ~cc.tremDepth } { ~buses.tremDepth.set(mapped); ~ccVals[\tremDepth] = mapped; }
            { num == ~cc.verbMix } { ~buses.verbMix.set(mapped); ~ccVals[\verbMix] = mapped; }
            { num == ~cc.verbDecay } { ~buses.verbDecay.set(mapped); ~ccVals[\verbDecay] = mapped; };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\palmHouseOn, { |velocity, noteNum, channel, src|
        var freq = noteNum.midicps;
        var vel = velocity / 127.0; // Pass raw velocity

        if(noteNum <= ~splits.earthMax) {
            if(~monoBassSynth.isNil) {
                ~monoBassSynth = Synth(\zone1_Earth, [
                    \out, ~masterBus, \freq, freq, \vel, vel, \gate, 1,
                    \resBus, ~buses.bassRes, \zoneVol, ~buses.vol1.asMap
                ], target: ~synthGroup);
            } {
                ~monoBassSynth.set(\freq, freq, \vel, vel);
            };
            ~monoBassNote = noteNum;
        } {
            if(~notes[noteNum].notNil) { ~notes[noteNum].set(\gate, 0); };

            ~notes[noteNum] = case
                { noteNum <= ~splits.ironMax } {
                    Synth(\zone2_Iron, [
                        \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1,
                        \decayBus, ~buses.ironDecay, \zoneVol, ~buses.vol2.asMap
                    ], target: ~synthGroup);
                }
                { noteNum <= ~splits.foliageMax } {
                    Synth(\zone3_Foliage, [
                        \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1,
                        \rateBus, ~buses.folLfoRate, \depthBus, ~buses.folLfoDepth, \bufnum, ~wtBuf,
                        \zoneVol, ~buses.vol3.asMap
                    ], target: ~synthGroup);
                }
                { noteNum > ~splits.foliageMax } {
                    Synth(\zone4_Glass, [
                        \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1,
                        \zoneVol, ~buses.vol4.asMap
                    ], target: ~synthGroup);
                };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\palmHouseOff, { |velocity, noteNum, channel, src|
        if(noteNum <= ~splits.earthMax) {
            if(noteNum == ~monoBassNote) {
                if(~monoBassSynth.notNil) {
                    ~monoBassSynth.set(\gate, 0);
                    ~monoBassSynth = nil;
                    ~monoBassNote = nil;
                };
            };
        } {
            if(~notes[noteNum].notNil) {
                ~notes[noteNum].set(\gate, 0);
                ~notes[noteNum] = nil;
            };
        };
    }, srcID: ~myUid);

    "Palm House V2 Engine Initialized.".postln;
});
)

// Source: palmhouse-synth-v2.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~palmWin.notNil and: { ~palmWin.isClosed.not }) { ~palmWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |synth, i| if(synth.notNil) { synth.set(\gate, 0); } });
    ~notes = nil;
};

if(~monoBassSynth.notNil) {
    ~monoBassSynth.set(\gate, 0);
    ~monoBassSynth = nil;
    ~monoBassNote = nil;
};

~tremoloFx.free;
~reverbFx.free;
~masterFx.free;

~buses.keysValuesDo { |key, bus| bus.free };

~groupBus.free;
~reverbBus.free;
~masterBus.free;

~synthGroup.free;
~fxGroup.free;
~masterGroup.free;

if(~wtBuf.notNil) { ~wtBuf.free };

"Palm House V2 cleanup complete.".postln;
)

// Source: palmhouse-synth-v3-OSC.scd [Block 3]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, dynklank, freeverb2, fx_GroupReverb, fx_GroupTremolo, fx_Master, hpf, rlpf, sinosc, zone1_Earth, zone2_Iron, zone3_Foliage, zone4_Glass
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. BUFFERS
    ~wtBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~wtBuf.sine1([1, 0.6, 0.3, 0.15, 0.08, 0.04], true, true, true);
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Adjusted volumes for better initial mix
        vol1: 0.3, vol2: 0.02, vol3: 0.3, vol4: 0.3,
        pan1: -0.75, pan2: -0.25, pan3: 0.25, pan4: 0.75,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 47,
        min2: 48, max2: 64,
        min3: 65, max3: 80,
        min4: 81, max4: 127,

        lpf1: 1500, lpf2: 15000, lpf3: 8000, lpf4: 15000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 100, hpf3: 150, hpf4: 300,

        // ADSR Defaults
        atk1: 0.8, dec1: 1.0, sus1: 1.0, rls1: 1.5,
        atk2: 0.01, dec2: 1.0, sus2: 1.0, rls2: 1.0,
        atk3: 1.2, dec3: 1.0, sus3: 1.0, rls3: 2.0,
        atk4: 0.05, dec4: 1.0, sus4: 1.0, rls4: 1.5,

        // Specific Mods & Unique FX
        ironDecay: 0.5, folLfoRate: 2.0, folLfoDepth: 0.0,
        drive1: 1.5, inharm2: 1.0, chorus3: 0.005, combDec4: 0.6,

        // Global FX
        tremRate: 5.0, tremDepth: 0.0, verbMix: 0.0, verbDecay: 0.6
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~reverbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS
    SynthDef(\fx_GroupTremolo, { |in, out, rateBus, depthBus|
        var sig = In.ar(in, 2);
        var mod = SinOsc.kr(In.kr(rateBus)).range(1.0 - In.kr(depthBus), 1.0);
        Out.ar(out, sig * mod);
    }).add;

    SynthDef(\fx_GroupReverb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        Out.ar(out, FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.2));
    }).add;

    SynthDef(\fx_Master, { |in, out=0|
        var sig = Limiter.ar(LPF.ar(In.ar(in, 2), 14000), 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Deep Earth (Unique FX: Drive Saturation)
    SynthDef(\zone1_Earth, { arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=1500, rq=1, hpf=20, atk=0.8, dec=1.0, sus=1.0, rls=1.5, drive=1.5;
        var lagFreq = Lag.kr(freq, 0.3);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Pulse.ar([lagFreq * 0.99, lagFreq * 1.01], 0.5) * 0.3;
        sig = sig + (SinOsc.ar(lagFreq * 0.5) * 0.8 * vel.pow(2));
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Drive applied before tanh limiter for saturation
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * zoneVol * (1 - mute) * (sig * drive).tanh * 1.5));
    }).add;

    // ZONE 2: Cast Iron (Unique FX: Inharmonicity)
    SynthDef(\zone2_Iron, { arg out=0, freq=261.6, gate=1, vel=0.8, decay=0.5, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=100, atk=0.01, dec=1.0, sus=1.0, rls=1.0, inharm=1.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * (EnvGen.ar(Env.perc(0.001, 0.05)) + env);
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * decay.linlin(0, 1, 0.1, 4.0) * vel.linlin(0.01, 1.0, 0.2, 1.5);
        // Inharm multiplier stretches the upper partials out of tune
        var freqs = [1, 2.76 * inharm, 5.4 * inharm, 8.9 * inharm, 13.3 * inharm] * freq;
        var sig = DynKlank.ar(`[freqs, [1.0, 0.6, 0.3, 0.15, 0.05], rings], exciter);
        sig = sig + CombC.ar(sig, 0.1, 0.02, 0.4, 0.3);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sig, hpf), lpf, rq), pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Foliage Pad (Unique FX: Chorus Spread)
    SynthDef(\zone3_Foliage, { arg out=0, freq=523.25, gate=1, vel=0.8, rate=2.0, depth=0.0, bufnum, zoneVol=0.25, pan=0, mute=0, lpf=8000, rq=1, hpf=150, atk=1.2, dec=1.0, sus=1.0, rls=2.0, chorus=0.005;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Chorus determines the tuning offset of the stereo wavetable
        var sig = COsc.ar(bufnum, freq * [1.0 - chorus, 1.0 + chorus] * SinOsc.kr(rate).range(1.0 - depth, 1.0 + depth), 1.0);
        sig = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.3).range(0.015, 0.025), 0.6);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * 0.4 * zoneVol * (1 - mute)));
    }).add;

    // ZONE 4: Sparkling Glass (Unique FX: Comb Decay Time)
    SynthDef(\zone4_Glass, { arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=300, atk=0.05, dec=1.0, sus=1.0, rls=1.5, combDec=0.6;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Resonz.ar(PinkNoise.ar, freq * [1, 2.01, 3.05] * EnvGen.kr(Env([2.5, 1.0], [0.08], \exp)), 0.005).sum;
        // CombDec allows the metallic ringing echo to be shortened or vastly extended
        var sigComb = sig + CombL.ar(sig, 0.2, 0.04, combDec, 0.6);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sigComb, hpf), lpf, rq), pan, env * vel * zoneVol * 25.0 * (1 - mute)));
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~tremoloFx = Synth(\fx_GroupTremolo, [\in, ~groupBus, \out, ~reverbBus, \rateBus, ~buses.tremRate, \depthBus, ~buses.tremDepth], ~fxGroup, \addToTail);
    ~reverbFx = Synth(\fx_GroupReverb, [\in, ~reverbBus, \out, ~masterBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~masterFx = Synth(\fx_Master, [\in, ~masterBus, \out, 0], ~masterGroup, \addToTail);

    // F. SYNTH STATE & OSC
    ~notes = Array.newClear(128);

    OSCdef(\globalCC, { |msg|
        var num = msg[1].asInteger;
        var val = msg[2].asFloat;
        var mapped = val / 127.0;

        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { key == \folLfoRate } { mapped.linlin(0, 1, 0.1, 10) }
                    { key == \tremRate } { mapped.linlin(0, 1, 0.1, 15) }
                    { key == \drive1 } { mapped.linexp(0, 1, 1.0, 15.0) }
                    { key == \inharm2 } { mapped.linlin(0, 1, 1.0, 2.0) }
                    { key == \chorus3 } { mapped.linexp(0, 1, 0.001, 0.05) }
                    { key == \combDec4 } { mapped.linexp(0, 1, 0.1, 5.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, '/palm/cc');

    OSCdef(\palmHouseOn, { |msg|
        var noteNum = msg[1].asInteger;
        var velRaw = msg[2].asFloat;
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone1_Earth, [
                \out, ~masterBus, \freq, freq, \vel, vel, \gate, 1, \drive, ~buses.drive1.asMap,
                \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Iron, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \decay, ~buses.ironDecay.asMap, \inharm, ~buses.inharm2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone3_Foliage, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \bufnum, ~wtBuf, \chorus, ~buses.chorus3.asMap,
                \rate, ~buses.folLfoRate.asMap, \depth, ~buses.folLfoDepth.asMap,
                \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Glass, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \combDec, ~buses.combDec4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, '/palm/noteOn');

    OSCdef(\palmHouseOff, { |msg|
        var noteNum = msg[1].asInteger;
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };
    }, '/palm/noteOff');

    "Palm House V4.4 (OSC) Engine Initialized.".postln;
});
)

// Source: palmhouse-synth-v3.scd [Block 3]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, dynklank, freeverb2, fx_GroupReverb, fx_GroupTremolo, fx_Master, hpf, rlpf, sinosc, zone1_Earth, zone2_Iron, zone3_Foliage, zone4_Glass
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. BUFFERS
    ~wtBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~wtBuf.sine1([1, 0.6, 0.3, 0.15, 0.08, 0.04], true, true, true);
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Adjusted volumes for better initial mix
        vol1: 0.3, vol2: 0.02, vol3: 0.3, vol4: 0.3,
        pan1: -0.75, pan2: -0.25, pan3: 0.25, pan4: 0.75,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 47,
        min2: 48, max2: 64,
        min3: 65, max3: 80,
        min4: 81, max4: 127,

        lpf1: 1500, lpf2: 15000, lpf3: 8000, lpf4: 15000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 100, hpf3: 150, hpf4: 300,

        // ADSR Defaults
        atk1: 0.8, dec1: 1.0, sus1: 1.0, rls1: 1.5,
        atk2: 0.01, dec2: 1.0, sus2: 1.0, rls2: 1.0,
        atk3: 1.2, dec3: 1.0, sus3: 1.0, rls3: 2.0,
        atk4: 0.05, dec4: 1.0, sus4: 1.0, rls4: 1.5,

        // Specific Mods & Unique FX
        ironDecay: 0.5, folLfoRate: 2.0, folLfoDepth: 0.0,
        drive1: 1.5, inharm2: 1.0, chorus3: 0.005, combDec4: 0.6,

        // Global FX
        tremRate: 5.0, tremDepth: 0.0, verbMix: 0.0, verbDecay: 0.6
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~reverbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS
    SynthDef(\fx_GroupTremolo, { |in, out, rateBus, depthBus|
        var sig = In.ar(in, 2);
        var mod = SinOsc.kr(In.kr(rateBus)).range(1.0 - In.kr(depthBus), 1.0);
        Out.ar(out, sig * mod);
    }).add;

    SynthDef(\fx_GroupReverb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        Out.ar(out, FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.2));
    }).add;

    SynthDef(\fx_Master, { |in, out=0|
        var sig = Limiter.ar(LPF.ar(In.ar(in, 2), 14000), 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Deep Earth (Unique FX: Drive Saturation)
    SynthDef(\zone1_Earth, { arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=1500, rq=1, hpf=20, atk=0.8, dec=1.0, sus=1.0, rls=1.5, drive=1.5;
        var lagFreq = Lag.kr(freq, 0.3);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Pulse.ar([lagFreq * 0.99, lagFreq * 1.01], 0.5) * 0.3;
        sig = sig + (SinOsc.ar(lagFreq * 0.5) * 0.8 * vel.pow(2));
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Drive applied before tanh limiter for saturation
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * zoneVol * (1 - mute) * (sig * drive).tanh * 1.5));
    }).add;

    // ZONE 2: Cast Iron (Unique FX: Inharmonicity)
    SynthDef(\zone2_Iron, { arg out=0, freq=261.6, gate=1, vel=0.8, decay=0.5, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=100, atk=0.01, dec=1.0, sus=1.0, rls=1.0, inharm=1.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * (EnvGen.ar(Env.perc(0.001, 0.05)) + env);
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * decay.linlin(0, 1, 0.1, 4.0) * vel.linlin(0.01, 1.0, 0.2, 1.5);
        // Inharm multiplier stretches the upper partials out of tune
        var freqs = [1, 2.76 * inharm, 5.4 * inharm, 8.9 * inharm, 13.3 * inharm] * freq;
        var sig = DynKlank.ar(`[freqs, [1.0, 0.6, 0.3, 0.15, 0.05], rings], exciter);
        sig = sig + CombC.ar(sig, 0.1, 0.02, 0.4, 0.3);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sig, hpf), lpf, rq), pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Foliage Pad (Unique FX: Chorus Spread)
    SynthDef(\zone3_Foliage, { arg out=0, freq=523.25, gate=1, vel=0.8, rate=2.0, depth=0.0, bufnum, zoneVol=0.25, pan=0, mute=0, lpf=8000, rq=1, hpf=150, atk=1.2, dec=1.0, sus=1.0, rls=2.0, chorus=0.005;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Chorus determines the tuning offset of the stereo wavetable
        var sig = COsc.ar(bufnum, freq * [1.0 - chorus, 1.0 + chorus] * SinOsc.kr(rate).range(1.0 - depth, 1.0 + depth), 1.0);
        sig = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.3).range(0.015, 0.025), 0.6);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * 0.4 * zoneVol * (1 - mute)));
    }).add;

    // ZONE 4: Sparkling Glass (Unique FX: Comb Decay Time)
    SynthDef(\zone4_Glass, { arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=300, atk=0.05, dec=1.0, sus=1.0, rls=1.5, combDec=0.6;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Resonz.ar(PinkNoise.ar, freq * [1, 2.01, 3.05] * EnvGen.kr(Env([2.5, 1.0], [0.08], \exp)), 0.005).sum;
        // CombDec allows the metallic ringing echo to be shortened or vastly extended
        sig = sig + CombL.ar(sig, 0.2, 0.04, combDec, 0.6);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sig, hpf), lpf, rq), pan, env * vel * zoneVol * 25.0 * (1 - mute)));
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~tremoloFx = Synth(\fx_GroupTremolo, [\in, ~groupBus, \out, ~reverbBus, \rateBus, ~buses.tremRate, \depthBus, ~buses.tremDepth], ~fxGroup, \addToTail);
    ~reverbFx = Synth(\fx_GroupReverb, [\in, ~reverbBus, \out, ~masterBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~masterFx = Synth(\fx_Master, [\in, ~masterBus, \out, 0], ~masterGroup, \addToTail);

    // F. SYNTH STATE & MIDI
    ~notes = Array.newClear(128);

    MIDIdef.cc(\globalCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { key == \folLfoRate } { mapped.linlin(0, 1, 0.1, 10) }
                    { key == \tremRate } { mapped.linlin(0, 1, 0.1, 15) }
                    { key == \drive1 } { mapped.linexp(0, 1, 1.0, 15.0) }
                    { key == \inharm2 } { mapped.linlin(0, 1, 1.0, 2.0) }
                    { key == \chorus3 } { mapped.linexp(0, 1, 0.001, 0.05) }
                    { key == \combDec4 } { mapped.linexp(0, 1, 0.1, 5.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\palmHouseOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone1_Earth, [
                \out, ~masterBus, \freq, freq, \vel, vel, \gate, 1, \drive, ~buses.drive1.asMap,
                \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Iron, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \decay, ~buses.ironDecay.asMap, \inharm, ~buses.inharm2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone3_Foliage, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \bufnum, ~wtBuf, \chorus, ~buses.chorus3.asMap,
                \rate, ~buses.folLfoRate.asMap, \depth, ~buses.folLfoDepth.asMap,
                \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Glass, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \combDec, ~buses.combDec4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\palmHouseOff, { |vel, noteNum|
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };
    }, srcID: ~myUid);

    "Palm House V4.4 Engine Initialized.".postln;
});
)

// Source: palmhouse-synth-v3.scd [Block 5]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~palmWin.notNil and: { ~palmWin.isClosed.not }) { ~palmWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.freeAll;

if(~notes.notNil) {
    ~notes.do({ |arr| if(arr.notNil) { arr.do(_.set(\gate, 0)) } });
    ~notes = nil;
};

~tremoloFx.free; ~reverbFx.free; ~masterFx.free;
~buses.keysValuesDo { |key, bus| bus.free };
~groupBus.free; ~reverbBus.free; ~masterBus.free;
~synthGroup.free; ~fxGroup.free; ~masterGroup.free;

if(~wtBuf.notNil) { ~wtBuf.free };

"Palm House V4.4 cleanup complete.".postln;
)

// Source: palmhouse-synth-v4-OSC.scd [Block 3]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, dynklank, freeverb2, fx_GroupReverb, fx_GroupTremolo, fx_Master, hpf, rlpf, sinosc, zone1_Earth, zone2_Iron, zone3_Foliage, zone4_Glass
(
s.options.memSize = 65536;
s.boot;

s.waitForBoot({

    // A. BUFFERS
    ~wtBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~wtBuf.sine1([1, 0.6, 0.3, 0.15, 0.08, 0.04], true, true, true);
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY
    ~ccVals = (
        // Adjusted volumes for better initial mix
        vol1: 0.3, vol2: 0.02, vol3: 0.3, vol4: 0.3,
        pan1: -0.75, pan2: -0.25, pan3: 0.25, pan4: 0.75,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0,

        // Split Ranges
        min1: 0, max1: 47,
        min2: 48, max2: 64,
        min3: 65, max3: 80,
        min4: 81, max4: 127,

        lpf1: 1500, lpf2: 15000, lpf3: 8000, lpf4: 15000,
        rq1: 1.0, rq2: 1.0, rq3: 1.0, rq4: 1.0,
        hpf1: 20, hpf2: 100, hpf3: 150, hpf4: 300,

        // ADSR Defaults
        atk1: 0.8, dec1: 1.0, sus1: 1.0, rls1: 1.5,
        atk2: 0.01, dec2: 1.0, sus2: 1.0, rls2: 1.0,
        atk3: 1.2, dec3: 1.0, sus3: 1.0, rls3: 2.0,
        atk4: 0.05, dec4: 1.0, sus4: 1.0, rls4: 1.5,

        // Specific Mods & Unique FX
        ironDecay: 0.5, folLfoRate: 2.0, folLfoDepth: 0.0,
        drive1: 1.5, inharm2: 1.0, chorus3: 0.005, combDec4: 0.6,

        // Global FX
        tremRate: 5.0, tremDepth: 0.0, verbMix: 0.0, verbDecay: 0.6
    );

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~reverbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS
    SynthDef(\fx_GroupTremolo, { |in, out, rateBus, depthBus|
        var sig = In.ar(in, 2);
        var mod = SinOsc.kr(In.kr(rateBus)).range(1.0 - In.kr(depthBus), 1.0);
        Out.ar(out, sig * mod);
    }).add;

    SynthDef(\fx_GroupReverb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        Out.ar(out, FreeVerb2.ar(sig[0], sig[1], In.kr(mixBus), In.kr(decayBus), 0.2));
    }).add;

    SynthDef(\fx_Master, { |in, out=0|
        var sig = Limiter.ar(LPF.ar(In.ar(in, 2), 14000), 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // ZONE 1: Deep Earth (Unique FX: Drive Saturation)
    SynthDef(\zone1_Earth, { arg out=0, freq=65.41, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=1500, rq=1, hpf=20, atk=0.8, dec=1.0, sus=1.0, rls=1.5, drive=1.5;
        var lagFreq = Lag.kr(freq, 0.3);
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Pulse.ar([lagFreq * 0.99, lagFreq * 1.01], 0.5) * 0.3;
        sig = sig + (SinOsc.ar(lagFreq * 0.5) * 0.8 * vel.pow(2));
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq);
        // Drive applied before tanh limiter for saturation
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * zoneVol * (1 - mute) * (sig * drive).tanh * 1.5));
    }).add;

    // ZONE 2: Cast Iron (Unique FX: Inharmonicity)
    SynthDef(\zone2_Iron, { arg out=0, freq=261.6, gate=1, vel=0.8, decay=0.5, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=100, atk=0.01, dec=1.0, sus=1.0, rls=1.0, inharm=1.0;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * (EnvGen.ar(Env.perc(0.001, 0.05)) + env);
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * decay.linlin(0, 1, 0.1, 4.0) * vel.linlin(0.01, 1.0, 0.2, 1.5);
        // Inharm multiplier stretches the upper partials out of tune
        var freqs = [1, 2.76 * inharm, 5.4 * inharm, 8.9 * inharm, 13.3 * inharm] * freq;
        var sig = DynKlank.ar(`[freqs, [1.0, 0.6, 0.3, 0.15, 0.05], rings], exciter);
        sig = sig + CombC.ar(sig, 0.1, 0.02, 0.4, 0.3);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sig, hpf), lpf, rq), pan, env * vel * zoneVol * (1 - mute)));
    }).add;

    // ZONE 3: Foliage Pad (Unique FX: Chorus Spread)
    SynthDef(\zone3_Foliage, { arg out=0, freq=523.25, gate=1, vel=0.8, rate=2.0, depth=0.0, bufnum, zoneVol=0.25, pan=0, mute=0, lpf=8000, rq=1, hpf=150, atk=1.2, dec=1.0, sus=1.0, rls=2.0, chorus=0.005;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        // Chorus determines the tuning offset of the stereo wavetable
        var sig = COsc.ar(bufnum, freq * [1.0 - chorus, 1.0 + chorus] * SinOsc.kr(rate).range(1.0 - depth, 1.0 + depth), 1.0);
        sig = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.3).range(0.015, 0.025), 0.6);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan, env * 0.4 * zoneVol * (1 - mute)));
    }).add;

    // ZONE 4: Sparkling Glass (Unique FX: Comb Decay Time)
    SynthDef(\zone4_Glass, { arg out=0, freq=1046.5, gate=1, vel=0.8, zoneVol=0.25, pan=0, mute=0, lpf=15000, rq=1, hpf=300, atk=0.05, dec=1.0, sus=1.0, rls=1.5, combDec=0.6;
        var env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        var sig = Resonz.ar(PinkNoise.ar, freq * [1, 2.01, 3.05] * EnvGen.kr(Env([2.5, 1.0], [0.08], \exp)), 0.005).sum;
        // CombDec allows the metallic ringing echo to be shortened or vastly extended
        var sigComb = sig + CombL.ar(sig, 0.2, 0.04, combDec, 0.6);
        Out.ar(out, Pan2.ar(RLPF.ar(HPF.ar(sigComb, hpf), lpf, rq), pan, env * vel * zoneVol * 25.0 * (1 - mute)));
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    ~tremoloFx = Synth(\fx_GroupTremolo, [\in, ~groupBus, \out, ~reverbBus, \rateBus, ~buses.tremRate, \depthBus, ~buses.tremDepth], ~fxGroup, \addToTail);
    ~reverbFx = Synth(\fx_GroupReverb, [\in, ~reverbBus, \out, ~masterBus, \mixBus, ~buses.verbMix, \decayBus, ~buses.verbDecay], ~fxGroup, \addToTail);
    ~masterFx = Synth(\fx_Master, [\in, ~masterBus, \out, 0], ~masterGroup, \addToTail);

    // F. SYNTH STATE & OSC
    ~notes = Array.newClear(128);

    OSCdef(\globalCC, { |msg|
        var num = msg[1].asInteger;
        var val = msg[2].asFloat;
        var mapped = val / 127.0;

        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|rls") } { mapped.linexp(0, 1, 0.01, 10.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { (val > 63).asInteger }
                    { key == \folLfoRate } { mapped.linlin(0, 1, 0.1, 10) }
                    { key == \tremRate } { mapped.linlin(0, 1, 0.1, 15) }
                    { key == \drive1 } { mapped.linexp(0, 1, 1.0, 15.0) }
                    { key == \inharm2 } { mapped.linlin(0, 1, 1.0, 2.0) }
                    { key == \chorus3 } { mapped.linexp(0, 1, 0.001, 0.05) }
                    { key == \combDec4 } { mapped.linexp(0, 1, 0.1, 5.0) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, '/palm/cc');

    OSCdef(\palmHouseOn, { |msg|
        var noteNum = msg[1].asInteger;
        var velRaw = msg[2].asFloat;
        var freq = noteNum.midicps;
        var vel = velRaw / 127.0;

        if(~notes[noteNum].notNil) { ~notes[noteNum].do(_.set(\gate, 0)) };
        ~notes[noteNum] = [];

        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone1_Earth, [
                \out, ~masterBus, \freq, freq, \vel, vel, \gate, 1, \drive, ~buses.drive1.asMap,
                \zoneVol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap, \hpf, ~buses.hpf1.asMap,
                \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone2_Iron, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \decay, ~buses.ironDecay.asMap, \inharm, ~buses.inharm2.asMap,
                \zoneVol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap, \hpf, ~buses.hpf2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone3_Foliage, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \bufnum, ~wtBuf, \chorus, ~buses.chorus3.asMap,
                \rate, ~buses.folLfoRate.asMap, \depth, ~buses.folLfoDepth.asMap,
                \zoneVol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap, \hpf, ~buses.hpf3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap
            ], target: ~synthGroup));
        };

        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) {
            ~notes[noteNum] = ~notes[noteNum].add(Synth(\zone4_Glass, [
                \out, ~groupBus, \freq, freq, \vel, vel, \gate, 1, \combDec, ~buses.combDec4.asMap,
                \zoneVol, ~buses.vol4.asMap, \pan, ~buses.pan4.asMap, \mute, ~buses.mute4.asMap,
                \lpf, ~buses.lpf4.asMap, \rq, ~buses.rq4.asMap, \hpf, ~buses.hpf4.asMap,
                \atk, ~buses.atk4.asMap, \dec, ~buses.dec4.asMap, \sus, ~buses.sus4.asMap, \rls, ~buses.rls4.asMap
            ], target: ~synthGroup));
        };
    }, '/palm/noteOn');

    OSCdef(\palmHouseOff, { |msg|
        var noteNum = msg[1].asInteger;
        if(~notes[noteNum].notNil) {
            ~notes[noteNum].do(_.set(\gate, 0));
            ~notes[noteNum] = nil;
        };
    }, '/palm/noteOff');

    // NEW: Master Panic OSC Listener
    OSCdef(\palmHousePanic, { |msg|
        if(~notes.notNil) {
            ~notes.do { |arr, i|
                if(arr.notNil) {
                    arr.do(_.set(\gate, 0));
                    ~notes[i] = nil;
                }
            };
            "OSC: Master Note Off triggered.".postln;
        };
    }, '/palm/panic');

    "Palm House V4.4 (OSC) Engine Initialized.".postln;
});
)

// Source: palmhouse-synth.scd [Block 2]
// MODE: design
// THEME: A. BUFFERS
// KEYWORDS: buffers, combl, design, dynklank, freeverb2, fx_GroupReverb, fx_GroupTremolo, fx_Master, pulse, rlpf, sinosc, zone1_Earth, zone2_Iron, zone3_Foliage, zone4_Glass
(
s.options.memSize = 65536; // Increased memory pool for reverb and buffers
s.boot;

s.waitForBoot({

    // A. BUFFERS
    // Generate an evolving wavetable for Zone 3 (Foliage Pad)
    ~wtBuf = Buffer.alloc(s, 2048, 1);
    s.sync;
    ~wtBuf.sine1([1, 0.6, 0.3, 0.15, 0.08, 0.04], true, true, true);
    s.sync;

    // B. CONTROL BUSES & STATE DICTIONARY (For safe GUI threading)
    ~ccVals = (
        vol1: 1.0, vol2: 1.0, vol3: 1.0, vol4: 1.0,
        bassRes: 0.5, ironDecay: 1.0, foliageCutoff: 2000, glassFb: 0.5,
        tremRate: 5.0, tremDepth: 0.5, verbMix: 0.3, verbDecay: 0.6
    );

    // Zone Mixer Volumes
    ~volZone1Bus = Bus.control(s, 1).set(~ccVals[\vol1]);
    ~volZone2Bus = Bus.control(s, 1).set(~ccVals[\vol2]);
    ~volZone3Bus = Bus.control(s, 1).set(~ccVals[\vol3]);
    ~volZone4Bus = Bus.control(s, 1).set(~ccVals[\vol4]);

    // Local & Global FX Parameters
    ~bassResBus = Bus.control(s, 1).set(~ccVals[\bassRes]);
    ~ironDecayBus = Bus.control(s, 1).set(~ccVals[\ironDecay]);
    ~foliageCutoffBus = Bus.control(s, 1).set(~ccVals[\foliageCutoff]);
    ~glassFbBus = Bus.control(s, 1).set(~ccVals[\glassFb]);

    ~tremoloRateBus = Bus.control(s, 1).set(~ccVals[\tremRate]);
    ~tremoloDepthBus = Bus.control(s, 1).set(~ccVals[\tremDepth]);
    ~verbMixBus = Bus.control(s, 1).set(~ccVals[\verbMix]);
    ~verbDecayBus = Bus.control(s, 1).set(~ccVals[\verbDecay]);

    // C. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus = Bus.audio(s, 2);
    ~reverbBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // D. SYNTHDEFS

    // --- EFFECTS ---
    SynthDef(\fx_GroupTremolo, { |in, out, rateBus, depthBus|
        var sig = In.ar(in, 2);
        var rate = In.kr(rateBus);
        var depth = In.kr(depthBus);
        var mod = SinOsc.kr(rate).range(1.0 - depth, 1.0);
        Out.ar(out, sig * mod);
    }).add;

    SynthDef(\fx_GroupReverb, { |in, out, mixBus, decayBus|
        var sig = In.ar(in, 2);
        var mix = In.kr(mixBus);
        var decay = In.kr(decayBus);
        var verb = FreeVerb2.ar(sig[0], sig[1], mix, decay, 0.2);
        Out.ar(out, verb);
    }).add;

    SynthDef(\fx_Master, { |in, out=0|
        var sig = In.ar(in, 2);
        sig = LPF.ar(sig, 14000); // Global EQ roll-off
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    // --- GENERATORS ---
    // Zone 1: Deep Earth & Warmth (Monophonic Pad)
    SynthDef(\zone1_Earth, { arg out=0, freq=65.41, gate=1, amp=0.5, resBus, zoneVol=1.0;
        var lagFreq = Lag.kr(freq, 0.3); // Portamento
        var res = In.kr(resBus).linexp(0, 1, 1.0, 0.1); // Map 0-1 to 1.0-0.1 (rq)
        var env = EnvGen.kr(Env.asr(0.8, 1.0, 1.5), gate, doneAction: 2);
        var sig = Pulse.ar([lagFreq * 0.99, lagFreq * 1.01], 0.5) * 0.3;
        var sub = SinOsc.ar(lagFreq * 0.5) * 0.5;
        sig = RLPF.ar(sig + sub, lagFreq * 4, res);
        sig = (sig * 1.5).tanh; // Local FX: Saturation warmth
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol, 0));
    }).add;

    // Zone 2: Cast Iron Resonances (Polyphonic Resonator)
    SynthDef(\zone2_Iron, { arg out=0, freq=261.6, gate=1, amp=0.5, decayBus, zoneVol=1.0;
        var decay = In.kr(decayBus).linlin(0, 1, 0.1, 3.0);
        var env = EnvGen.kr(Env.asr(0.01, 1.0, 1.0), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.05));
        var freqs = [1, 2.76, 5.4, 8.9, 13.3] * freq;
        var amps = [1.0, 0.6, 0.3, 0.15, 0.05];
        var rings = [1.0, 0.8, 0.6, 0.4, 0.2] * decay;
        var sig = DynKlank.ar(`[freqs, amps, rings], exciter);
        // Local FX: Short metallic CombC
        sig = sig + CombC.ar(sig, 0.1, 0.02, 0.4, 0.3);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol, 0));
    }).add;

    // Zone 3: Lush Tropical Foliage Pad (Polyphonic Wavetable)
    SynthDef(\zone3_Foliage, { arg out=0, freq=523.25, gate=1, amp=0.5, cutoffBus, bufnum, zoneVol=1.0;
        var cutoff = In.kr(cutoffBus).linexp(0, 1, 400, 8000);
        var env = EnvGen.kr(Env.asr(1.2, 1.0, 2.0), gate, doneAction: 2);
        var sig = COsc.ar(bufnum, freq * [0.995, 1.005], 1.0);
        sig = LPF.ar(sig, cutoff);
        // Local FX: Chorus
        sig = sig + DelayC.ar(sig, 0.05, SinOsc.kr(0.3).range(0.015, 0.025), 0.6);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol, 0));
    }).add;

    // Zone 4: Sparkling Glass & Air (Polyphonic Modal)
    SynthDef(\zone4_Glass, { arg out=0, freq=1046.5, gate=1, amp=0.5, fbBus, zoneVol=1.0;
        var fb = In.kr(fbBus).linexp(0, 1, 0.1, 2.5);
        var env = EnvGen.kr(Env.asr(0.05, 1.0, 1.5), gate, doneAction: 2);
        var exciter = PinkNoise.ar;
        var sig = Resonz.ar(exciter, freq * [1, 2.01, 3.05], 0.005).sum;
        // Local FX: CombL Shimmer
        sig = sig + CombL.ar(sig, 0.2, 0.04, fb, 0.6);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol * 25.0, 0)); // Resonz needs makeup gain
    }).add;

    s.sync;

    // E. INSTANTIATE EFFECTS
    // THE FIX: Added \addToTail so they execute in the correct chronological order!
    ~tremoloFx = Synth(\fx_GroupTremolo, [
        \in, ~groupBus,
        \out, ~reverbBus,
        \rateBus, ~tremoloRateBus,
        \depthBus, ~tremoloDepthBus
    ], target: ~fxGroup, addAction: \addToTail);

    ~reverbFx = Synth(\fx_GroupReverb, [
        \in, ~reverbBus,
        \out, ~masterBus,
        \mixBus, ~verbMixBus,
        \decayBus, ~verbDecayBus
    ], target: ~fxGroup, addAction: \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus,
        \out, 0
    ], target: ~masterGroup, addAction: \addToTail);

    // F. SYNTH STATE & MIDI
    ~notes = Array.newClear(128);
    ~monoBassSynth = nil;
    ~monoBassNote = nil;

    // CC Mappings
    MIDIdef.cc(\mixerCC, { |val, num|
        var mapped = val.linlin(0, 127, 0.0, 1.0);
        case
            { num == 81 } { ~volZone1Bus.set(mapped); ~ccVals[\vol1] = mapped; }
            { num == 82 } { ~volZone2Bus.set(mapped); ~ccVals[\vol2] = mapped; }
            { num == 83 } { ~volZone3Bus.set(mapped); ~ccVals[\vol3] = mapped; }
            { num == 84 } { ~volZone4Bus.set(mapped); ~ccVals[\vol4] = mapped; };
    }, srcID: ~myUid);

    MIDIdef.cc(\paramsCC, { |val, num|
        var mapped = val.linlin(0, 127, 0.0, 1.0);
        var mappedRate = val.linlin(0, 127, 0.1, 15.0);
        case
            { num == 71 } { ~bassResBus.set(mapped); ~ccVals[\bassRes] = mapped; }
            { num == 72 } { ~ironDecayBus.set(mapped); ~ccVals[\ironDecay] = mapped; }
            { num == 73 } { ~foliageCutoffBus.set(mapped); ~ccVals[\foliageCutoff] = mapped; }
            { num == 74 } { ~glassFbBus.set(mapped); ~ccVals[\glassFb] = mapped; }
            { num == 75 } { ~tremoloRateBus.set(mappedRate); ~ccVals[\tremRate] = mappedRate; }
            { num == 76 } { ~tremoloDepthBus.set(mapped); ~ccVals[\tremDepth] = mapped; }
            { num == 77 } { ~verbMixBus.set(mapped); ~ccVals[\verbMix] = mapped; }
            { num == 78 } { ~verbDecayBus.set(mapped); ~ccVals[\verbDecay] = mapped; };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\palmHouseOn, { |velocity, noteNum, channel, src|
        var freq = noteNum.midicps;
        var amp = velocity / 127.0;

        // Zone 1: Deep Earth (Monophonic, <= 47)
        if(noteNum <= 47) {
            if(~monoBassSynth.isNil) {
                ~monoBassSynth = Synth(\zone1_Earth, [
                    \out, ~masterBus, // Bypasses group FX
                    \freq, freq, \amp, amp, \gate, 1,
                    \resBus, ~bassResBus, \zoneVol, ~volZone1Bus.asMap
                ], target: ~synthGroup);
            } {
                ~monoBassSynth.set(\freq, freq, \amp, amp);
            };
            ~monoBassNote = noteNum;
        } {
            // Polyphonic Zones (48 - 127)
            if(~notes[noteNum].notNil) { ~notes[noteNum].set(\gate, 0); };

            ~notes[noteNum] = case
                { noteNum >= 48 and: { noteNum <= 64 } } {
                    Synth(\zone2_Iron, [
                        \out, ~groupBus, \freq, freq, \amp, amp, \gate, 1,
                        \decayBus, ~ironDecayBus, \zoneVol, ~volZone2Bus.asMap
                    ], target: ~synthGroup);
                }
                { noteNum >= 65 and: { noteNum <= 80 } } {
                    Synth(\zone3_Foliage, [
                        \out, ~groupBus, \freq, freq, \amp, amp, \gate, 1,
                        \cutoffBus, ~foliageCutoffBus, \bufnum, ~wtBuf,
                        \zoneVol, ~volZone3Bus.asMap
                    ], target: ~synthGroup);
                }
                { noteNum >= 81 } {
                    Synth(\zone4_Glass, [
                        \out, ~groupBus, \freq, freq, \amp, amp, \gate, 1,
                        \fbBus, ~glassFbBus, \zoneVol, ~volZone4Bus.asMap
                    ], target: ~synthGroup);
                };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\palmHouseOff, { |velocity, noteNum, channel, src|
        if(noteNum <= 47) {
            if(noteNum == ~monoBassNote) {
                if(~monoBassSynth.notNil) {
                    ~monoBassSynth.set(\gate, 0);
                    ~monoBassSynth = nil;
                    ~monoBassNote = nil;
                };
            };
        } {
            if(~notes[noteNum].notNil) {
                ~notes[noteNum].set(\gate, 0);
                ~notes[noteNum] = nil;
            };
        };
    }, srcID: ~myUid);

    "Palm House Conservatory Engine Initialized.".postln;
});
)

// Source: palmhouse-synth.scd [Block 3]
// MODE: design
// THEME: STEP 4: SUPERCOLLIDER GUI
// KEYWORDS: design, gui, step, supercollider
(
defer {
    if(~palmWin.notNil and: { ~palmWin.isClosed.not }) { ~palmWin.close };

    ~palmWin = Window("Palm House Conservatory Control", Rect(100, 100, 500, 800));
    ~palmWin.view.decorator = FlowLayout(~palmWin.view.bounds, 15@15, 0@15);
    ~palmWin.view.background = Color.fromHexString("#1E2A22"); // Deep foliage green

    // --- KEYBOARD ZONES VISUAL GUIDE ---
    StaticText(~palmWin, 470@25)
        .string_("PALM HOUSE HABITAT ZONES")
        .stringColor_(Color.green(0.8))
        .font_(Font("Arial", 16, true));

    StaticText(~palmWin, 470@80)
        .string_(
            "   Zone 1 [ <= 47 ]    Deep Earth & Warmth (Mono)\n" ++
            "   Zone 2 [ 48 - 64 ]  Cast Iron Resonances\n" ++
            "   Zone 3 [ 65 - 80 ]  Lush Tropical Foliage Pad\n" ++
            "   Zone 4 [ >= 81 ]    Sparkling Glass & Air"
        )
        .stringColor_(Color.white)
        .font_(Font("Courier", 13, true));

    // --- MIXER ---
    StaticText(~palmWin, 470@25)
        .string_("ZONE MIXER (CC 81-84)")
        .stringColor_(Color.green(0.8))
        .font_(Font("Arial", 14, true));

    ~slVol1 = EZSlider(~palmWin, 470@25, "Z1 Earth Vol", \amp, { |sl| ~volZone1Bus.set(sl.value); ~ccVals[\vol1] = sl.value; }, ~ccVals[\vol1], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slVol2 = EZSlider(~palmWin, 470@25, "Z2 Iron Vol", \amp, { |sl| ~volZone2Bus.set(sl.value); ~ccVals[\vol2] = sl.value; }, ~ccVals[\vol2], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slVol3 = EZSlider(~palmWin, 470@25, "Z3 Foliage Vol", \amp, { |sl| ~volZone3Bus.set(sl.value); ~ccVals[\vol3] = sl.value; }, ~ccVals[\vol3], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slVol4 = EZSlider(~palmWin, 470@25, "Z4 Glass Vol", \amp, { |sl| ~volZone4Bus.set(sl.value); ~ccVals[\vol4] = sl.value; }, ~ccVals[\vol4], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);

    // --- LOCAL PARAMS ---
    StaticText(~palmWin, 470@25)
        .string_("LOCAL TIMBRE CONTROLS (CC 71-74)")
        .stringColor_(Color.green(0.8))
        .font_(Font("Arial", 14, true));

    ~slBassRes = EZSlider(~palmWin, 470@25, "Z1 Bass Res", \amp, { |sl| ~bassResBus.set(sl.value); ~ccVals[\bassRes] = sl.value; }, ~ccVals[\bassRes], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slIronDec = EZSlider(~palmWin, 470@25, "Z2 Iron Decay", \amp, { |sl| ~ironDecayBus.set(sl.value); ~ccVals[\ironDecay] = sl.value; }, ~ccVals[\ironDecay], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slFolCut = EZSlider(~palmWin, 470@25, "Z3 Cutoff", \amp, { |sl| ~foliageCutoffBus.set(sl.value); ~ccVals[\foliageCutoff] = sl.value; }, ~ccVals[\foliageCutoff], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slGlassFb = EZSlider(~palmWin, 470@25, "Z4 Glass Shimmer", \amp, { |sl| ~glassFbBus.set(sl.value); ~ccVals[\glassFb] = sl.value; }, ~ccVals[\glassFb], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);

    // --- GLOBAL FX ---
    StaticText(~palmWin, 470@25)
        .string_("GROUP EFFECTS (CC 75-78)")
        .stringColor_(Color.green(0.8))
        .font_(Font("Arial", 14, true));

    ~slTremRate = EZSlider(~palmWin, 470@25, "Tremolo Rate", ControlSpec(0.1, 15.0, \exp), { |sl| ~tremoloRateBus.set(sl.value); ~ccVals[\tremRate] = sl.value; }, ~ccVals[\tremRate], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slTremDepth = EZSlider(~palmWin, 470@25, "Tremolo Depth", \amp, { |sl| ~tremoloDepthBus.set(sl.value); ~ccVals[\tremDepth] = sl.value; }, ~ccVals[\tremDepth], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slVerbMix = EZSlider(~palmWin, 470@25, "Reverb Mix", \amp, { |sl| ~verbMixBus.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);
    ~slVerbDec = EZSlider(~palmWin, 470@25, "Reverb Decay", \amp, { |sl| ~verbDecayBus.set(sl.value); ~ccVals[\verbDecay] = sl.value; }, ~ccVals[\verbDecay], labelWidth: 120)
        .setColors(stringColor: Color.white, numNormalColor: Color.white);

    ~palmWin.front;

    // Routine to safely update GUI from MIDIdef changes
    ~guiRoutine = Routine({
        loop {
            if(~slVol1.notNil) { ~slVol1.value = ~ccVals[\vol1] };
            if(~slVol2.notNil) { ~slVol2.value = ~ccVals[\vol2] };
            if(~slVol3.notNil) { ~slVol3.value = ~ccVals[\vol3] };
            if(~slVol4.notNil) { ~slVol4.value = ~ccVals[\vol4] };
            if(~slBassRes.notNil) { ~slBassRes.value = ~ccVals[\bassRes] };
            if(~slIronDec.notNil) { ~slIronDec.value = ~ccVals[\ironDecay] };
            if(~slFolCut.notNil) { ~slFolCut.value = ~ccVals[\foliageCutoff] };
            if(~slGlassFb.notNil) { ~slGlassFb.value = ~ccVals[\glassFb] };
            if(~slTremRate.notNil) { ~slTremRate.value = ~ccVals[\tremRate] };
            if(~slTremDepth.notNil) { ~slTremDepth.value = ~ccVals[\tremDepth] };
            if(~slVerbMix.notNil) { ~slVerbMix.value = ~ccVals[\verbMix] };
            if(~slVerbDec.notNil) { ~slVerbDec.value = ~ccVals[\verbDecay] };
            0.05.wait; // 20 fps
        }
    }).play(AppClock);

    ~palmWin.onClose = {
        ~guiRoutine.stop;
        ~palmWin = nil;
        ~slVol1 = nil; ~slVol2 = nil; ~slVol3 = nil; ~slVol4 = nil;
        ~slBassRes = nil; ~slIronDec = nil; ~slFolCut = nil; ~slGlassFb = nil;
        ~slTremRate = nil; ~slTremDepth = nil; ~slVerbMix = nil; ~slVerbDec = nil;
        "GUI Closed.".postln;
    };
};
)

// Source: palmhouse-synth.scd [Block 4]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~palmWin.notNil and: { ~palmWin.isClosed.not }) { ~palmWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop };

MIDIdef.noteOn(\palmHouseOn).free;
MIDIdef.noteOff(\palmHouseOff).free;
MIDIdef.cc(\mixerCC).free;
MIDIdef.cc(\paramsCC).free;

if(~notes.notNil) {
    ~notes.do({ |synth, i| if(synth.notNil) { synth.set(\gate, 0); } });
    ~notes = nil;
};

if(~monoBassSynth.notNil) {
    ~monoBassSynth.set(\gate, 0);
    ~monoBassSynth = nil;
    ~monoBassNote = nil;
};

~tremoloFx.free;
~reverbFx.free;
~masterFx.free;

~volZone1Bus.free; ~volZone2Bus.free; ~volZone3Bus.free; ~volZone4Bus.free;
~bassResBus.free; ~ironDecayBus.free; ~foliageCutoffBus.free; ~glassFbBus.free;
~tremoloRateBus.free; ~tremoloDepthBus.free; ~verbMixBus.free; ~verbDecayBus.free;

~groupBus.free;
~reverbBus.free;
~masterBus.free;

~synthGroup.free;
~fxGroup.free;
~masterGroup.free;

if(~wtBuf.notNil) { ~wtBuf.free };

"Palm House cleanup complete.".postln;
)

// Source: rossoidae-synth.scd [Block 2]
// MODE: design
// THEME: A. CONTROL BUSES
// KEYWORDS: abyssFx, bpf, buses, control, design, dynklank, gverb, pinknoise, pulse, sinosc, tideFx, zone1_Crevice, zone2_Gravel, zone3_Algae, zone4_Operculum
(
s.options.memSize = 65536; // Increased memory pool to prevent alloc errors
s.boot;

s.waitForBoot({

    // A. CONTROL BUSES
    ~gravelDensityBus = Bus.control(s, 1).set(40);
    ~algaeCurrentBus = Bus.control(s, 1).set(0.5);
    ~tideMixBus = Bus.control(s, 1).set(0.4);
    ~abyssMixBus = Bus.control(s, 1).set(0.5);

    // NEW: Volume Control Buses for the Mixer
    ~volZone1Bus = Bus.control(s, 1).set(1.0);
    ~volZone2Bus = Bus.control(s, 1).set(1.0);
    ~volZone3Bus = Bus.control(s, 1).set(1.0);
    ~volZone4Bus = Bus.control(s, 1).set(1.0);

    // B. AUDIO ROUTING
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~tideBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    // C. SYNTHDEFS

    // -- EFFECTS --
    SynthDef(\tideFx, { |out=0, mixBus, inBus|
        var sig = In.ar(inBus, 2);
        var mix = In.kr(mixBus);
        var chorus = DelayC.ar(sig, 0.1, SinOsc.kr(0.2).range(0.01, 0.04));
        var delay = CombC.ar(chorus, 1.0, 0.4, 3.0);
        Out.ar(out, sig + ((delay + chorus) * mix * 0.5));
    }).add;

    SynthDef(\abyssFx, { |out=0, mixBus, inBus|
        var sig = In.ar(inBus, 2);
        var mix = In.kr(mixBus);
        // maxroomsize capped at 100 to prevent massive memory overallocation
        var verb = GVerb.ar(sig.sum, roomsize: 90, revtime: 6.0, damping: 0.9, drylevel: 0, maxroomsize: 100);
        var outSig = (sig * (1 - mix)) + (verb * mix * 0.8);
        Out.ar(out, Limiter.ar(outSig, 0.9, 0.01));
    }).add;

    // -- GENERATORS (Added zoneVol argument to all) --
    SynthDef(\zone1_Crevice, { arg out=0, freq=440, amp=0.5, gate=1, vel=0.5, zoneVol=1.0;
        var laggedFreq = Lag.kr(freq, 0.3);
        var laggedVel = Lag.kr(vel, 0.1);
        var mod = SinOsc.ar(laggedFreq * 0.5) * laggedFreq * 1.5;
        var car = SinOsc.ar(laggedFreq + mod);
        var env = EnvGen.ar(Env.asr(0.3, 1.0, 0.8), gate, doneAction: 2);
        var cutoff = laggedVel.linlin(0, 1, 60, 600);
        var sig = LPF.ar(car, cutoff);
        Out.ar(out, Pan2.ar((sig * 3.0).tanh * env * amp * zoneVol * 1.5, 0));
    }).add;

    SynthDef(\zone2_Gravel, { arg out=0, freq=440, amp=0.5, gate=1, densityBus, zoneVol=1.0;
        var density = In.kr(densityBus);
        var env = EnvGen.ar(Env.asr(0.1, 1.0, 0.4), gate, doneAction: 2);
        var exciter = Dust.ar(density) + (PinkNoise.ar * 0.05);
        var fastLfo = SinOsc.kr(18).range(0.1, 1.0);
        var sig = RHPF.ar(exciter, freq, 0.2) * fastLfo;
        sig = sig.round(0.08);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol * 4.0, 0));
    }).add;

    SynthDef(\zone3_Algae, { arg out=0, freq=440, amp=0.5, gate=1, currentBus, zoneVol=1.0;
        var current = In.kr(currentBus);
        var env = EnvGen.ar(Env.asr(1.2, 1.0, 1.5), gate, doneAction: 2);
        var pwm1 = SinOsc.kr(current).range(0.1, 0.9);
        var pwm2 = SinOsc.kr(current * 0.8).range(0.1, 0.9);
        var sig = Pulse.ar([freq * 0.99, freq * 1.01], [pwm1, pwm2]).sum;
        var bpfSweep = SinOsc.kr(current * 0.4).exprange(freq * 0.6, freq * 3.0);
        sig = BPF.ar(sig, bpfSweep, 0.5);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol * 0.7, 0));
    }).add;

    SynthDef(\zone4_Operculum, { arg out=0, freq=440, amp=0.5, gate=1, zoneVol=1.0;
        var env = EnvGen.ar(Env.asr(0.001, 1.0, 0.1), gate, doneAction: 2);
        var exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.015));
        var freqs = [freq, freq * 2.1, freq * 3.4, freq * 5.2];
        var amps = [1.0, 0.6, 0.3, 0.1];
        var decays = [0.15, 0.08, 0.04, 0.02];
        var sig = DynKlank.ar(`[freqs, amps, decays], exciter);
        sig = BHiShelf.ar(sig, 4000, 1.0, 8);
        Out.ar(out, Pan2.ar(sig * env * amp * zoneVol * 0.5, 0));
    }).add;

    s.sync;


    // D. INSTANTIATE EFFECTS
    ~tideGroupFx = Synth(\tideFx, [
        \out, ~masterBus,
        \inBus, ~tideBus,
        \mixBus, ~tideMixBus
    ], target: ~fxGroup);

    ~abyssMasterFx = Synth(\abyssFx, [
        \out, 0,
        \inBus, ~masterBus,
        \mixBus, ~abyssMixBus
    ], target: ~masterGroup);


    // E. SYNTH STATE & MIDI
    ~rissoidaeNotes = Array.newClear(128);
    ~creviceBass = nil;
    ~creviceNote = nil;

    MIDIdef.cc(\gravelDensityCC, { |val|
        var mapped = val.linlin(0, 127, 5, 150);
        ~gravelDensityBus.set(mapped);
        if(~slGravel.notNil) { defer { ~slGravel.value = mapped } };
    }, ccNum: 71, srcID: ~myUid);

    MIDIdef.cc(\algaeCurrentCC, { |val|
        var mapped = val.linlin(0, 127, 0.1, 5.0);
        ~algaeCurrentBus.set(mapped);
        if(~slAlgae.notNil) { defer { ~slAlgae.value = mapped } };
    }, ccNum: 72, srcID: ~myUid);

    MIDIdef.cc(\tideMixCC, { |val|
        var mapped = val.linlin(0, 127, 0.0, 1.0);
        ~tideMixBus.set(mapped);
        if(~slTide.notNil) { defer { ~slTide.value = mapped } };
    }, ccNum: 73, srcID: ~myUid);

    MIDIdef.cc(\abyssMixCC, { |val|
        var mapped = val.linlin(0, 127, 0.0, 1.0);
        ~abyssMixBus.set(mapped);
        if(~slAbyss.notNil) { defer { ~slAbyss.value = mapped } };
    }, ccNum: 74, srcID: ~myUid);


    MIDIdef.noteOn(\rissoidaeOn, { |velocity, noteNum, channel, src|
        var freq = noteNum.midicps;
        var amp = velocity / 127.0;

        // ZONE 1: Monophonic
        if(noteNum <= 47) {
            if(~creviceBass.isNil) {
                ~creviceBass = Synth(\zone1_Crevice, [
                    \out, ~masterBus, \freq, freq, \amp, amp, \gate, 1, \vel, amp,
                    \zoneVol, ~volZone1Bus.asMap // Map volume bus
                ], target: ~synthGroup);
            } {
                ~creviceBass.set(\freq, freq, \amp, amp, \vel, amp);
            };
            ~creviceNote = noteNum;

        } {
            // Polyphonic Zones
            if(~rissoidaeNotes[noteNum].notNil) { ~rissoidaeNotes[noteNum].set(\gate, 0); };

            ~rissoidaeNotes[noteNum] = case
                { noteNum >= 48 and: { noteNum <= 60 } } {
                    Synth(\zone2_Gravel, [
                        \out, ~tideBus, \freq, freq, \amp, amp, \gate, 1,
                        \densityBus, ~gravelDensityBus, \zoneVol, ~volZone2Bus.asMap
                    ], target: ~synthGroup);
                }
                { noteNum >= 61 and: { noteNum <= 76 } } {
                    Synth(\zone3_Algae, [
                        \out, ~tideBus, \freq, freq, \amp, amp, \gate, 1,
                        \currentBus, ~algaeCurrentBus, \zoneVol, ~volZone3Bus.asMap
                    ], target: ~synthGroup);
                }
                { noteNum >= 77 } {
                    Synth(\zone4_Operculum, [
                        \out, ~masterBus, \freq, freq, \amp, amp, \gate, 1,
                        \zoneVol, ~volZone4Bus.asMap
                    ], target: ~synthGroup);
                };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\rissoidaeOff, { |velocity, noteNum, channel, src|
        if(noteNum <= 47) {
            if(noteNum == ~creviceNote) {
                if(~creviceBass.notNil) {
                    ~creviceBass.set(\gate, 0);
                    ~creviceBass = nil;
                    ~creviceNote = nil;
                };
            };
        } {
            if(~rissoidaeNotes[noteNum].notNil) {
                ~rissoidaeNotes[noteNum].set(\gate, 0);
                ~rissoidaeNotes[noteNum] = nil;
            };
        };
    }, srcID: ~myUid);

    "Rissoidae Synthesis Engine Initialized. Ready for DAW input.".postln;
});
)

// Source: rossoidae-synth.scd [Block 4]
// MODE: design
// THEME: STEP 5: CLEANUP
// KEYWORDS: cleanup, design, step
(
if(~rissoidaeWin.notNil and: { ~rissoidaeWin.isClosed.not }) { ~rissoidaeWin.close };

MIDIdef.noteOn(\rissoidaeOn).free;
MIDIdef.noteOff(\rissoidaeOff).free;
MIDIdef.cc(\gravelDensityCC).free;
MIDIdef.cc(\algaeCurrentCC).free;
MIDIdef.cc(\tideMixCC).free;
MIDIdef.cc(\abyssMixCC).free;

if(~rissoidaeNotes.notNil) {
    ~rissoidaeNotes.do({ |synth, i| if(synth.notNil) { synth.set(\gate, 0); } });
    ~rissoidaeNotes = nil;
};

if(~creviceBass.notNil) {
    ~creviceBass.set(\gate, 0);
    ~creviceBass = nil;
    ~creviceNote = nil;
};

~tideGroupFx.free;
~abyssMasterFx.free;

~gravelDensityBus.free;
~algaeCurrentBus.free;
~tideMixBus.free;
~abyssMixBus.free;
~volZone1Bus.free;
~volZone2Bus.free;
~volZone3Bus.free;
~volZone4Bus.free;

~tideBus.free;
~masterBus.free;

~synthGroup.free;
~fxGroup.free;
~masterGroup.free;

"Rissoidae cleanup complete: All MIDIdefs, Synths, FX, Buses, Groups, and GUI cleared.".postln;
)

// Source: 2026-11-04_12-01-59.scd [Block 1]
// MODE: design
// THEME: ABYSSAL RUVETTUS (Ruvettus pretiosus) SYNTHESIZER
// KEYWORDS: abyssal, allpassc, combl, design, fold, freeverb2, fx_abyssalReverb, fx_bathyalDelay, fx_masterLimiter, hpf, pretiosus, rlpf, ruvettus, synthesizer, z1_sub, z2_spine, z3_drifter
(
// ==========================================
// ABYSSAL RUVETTUS (Ruvettus pretiosus) SYNTHESIZER
// A Deep-Water Mesopelagic Sound Engine
// ==========================================

// STEP 0: GLOBAL CONFIGURATION (CC MAP)
~cc = (
    // Key Ranges (Min, Max)
    min1: 104, max1: 105,
    min2: 106, max2: 107,
    min3: 108, max3: 109,

    // Mixer (Vol, Pan, Mute)
    vol1: 80, vol2: 81, vol3: 82,
    pan1: 83, pan2: 84, pan3: 85,
    mute1: 100, mute2: 101, mute3: 102,

    // Filters (HPF, LPF, Res)
    hpf1: 86, hpf2: 87, hpf3: 88,
    lpf1: 89, lpf2: 90, lpf3: 91,
    rq1: 92,  rq2: 93,  rq3: 94,

    // ADSR Envelopes
    atk1: 20, dec1: 21, sus1: 22, rls1: 23,
    atk2: 24, dec2: 25, sus2: 26, rls2: 27,
    atk3: 28, dec3: 29, sus3: 30, rls3: 31,

    // Unique Zone FX
    fxPressure: 32, // Zone 1: Hydrostatic Pressure
    fxFriction: 33, // Zone 2: Scale Friction
    fxLipid: 34,    // Zone 3: Lipid Damping

    // Global FX Bus
    delTime: 74, delMix: 75,
    verbDec: 76, verbMix: 77,

    // Master / Panic
    panic: 120
);

// STEP 1 & 2: MIDI INITIALIZATION & DEVICE LOCKING
MIDIClient.init;
// Explicitly target device without connectAll
if(MIDIClient.initialized.not) { MIDIClient.init };
~myInDevice = MIDIClient.sources.detect { |src|
    var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
    label.contains("loopmidi")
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
if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
    ~myUid = ~myInDevice.uid;
} {
    "Warning: No MIDI input devices detected.".warn;
    ~myUid = nil;
};

// STEP 3: AUDIO SERVER, ROUTING & SYNTHESIS
s.options.memSize = 131072;
s.waitForBoot({
    // A. INITIAL PARAMETER STATES
    ~ccVals = (
        // Headroom Allocation & Gains
        vol1: 0.30, vol2: 0.18, vol3: 0.22,
        pan1: 0.0,  pan2: -0.35, pan3: 0.35,
        mute1: 0,   mute2: 0,    mute3: 0,

        // Key Ranges (Defaults: Full Overlap across 128 keys)
        min1: 0,   max1: 65,
        min2: 36,  max2: 100,
        min3: 30,  max3: 127,

        // Filters (Frequency Bracketing)
        hpf1: 25,    hpf2: 350,   hpf3: 160,
        lpf1: 180,   lpf2: 6500,  lpf3: 3200,
        rq1: 0.2,    rq2: 0.3,    rq3: 0.25,

        // Envelopes
        atk1: 0.08, dec1: 0.4, sus1: 0.8, rls1: 0.6,
        atk2: 0.01, dec2: 0.2, sus2: 0.1, rls2: 0.35,
        atk3: 0.50, dec3: 1.2, sus3: 0.7, rls3: 1.80,

        // Local Zone FX (Boots to 0.0 clean)
        fxPressure: 0.0,
        fxFriction: 0.0,
        fxLipid: 0.0,

        // Tiered Bus FX (Boots to 0.0 mix)
        delTime: 0.375, delMix: 0.0,
        verbDec: 0.75,  verbMix: 0.0
    );

    // B. CONTROL BUSES
    ~buses = ();
    ~ccVals.keysValuesDo { |key, val|
        ~buses[key] = Bus.control(s, 1).set(val);
    };

    // C. NODE HIERARCHY & AUDIO BUSES
    ~synthGroup  = Group.new(s);
    ~fxGroup     = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus   = Bus.audio(s, 2);
    ~delayBus   = Bus.audio(s, 2);
    ~reverbBus  = Bus.audio(s, 2);
    ~masterBus  = Bus.audio(s, 2);

    // D. SYNTHDEFS

    // Zone 1: Bathypelagic Sub (FM Glissando Bass + Wavefolding Diode Clipper)
    SynthDef(\z1_sub, {
        arg out, freq=55, gate=1, vol=0.3, pan=0.0, mute=0,
            hpf=25, lpf=180, rq=0.2,
            atk=0.08, dec=0.4, sus=0.8, rls=0.6,
            fxPressure=0.0;
        var lagFreq, env, mod, car, sig, drive, foldThresh;

        lagFreq = Lag.kr(freq, 0.2); // Mesopelagic heavy glide
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);

        // 2-Operator FM Foundation
        mod = SinOsc.ar(lagFreq * 0.5) * (lagFreq * 0.75);
        car = SinOsc.ar(lagFreq + mod);

        // Hydrostatic Pressure Wave-Folding (CC 32)
        drive = 1.0 + (fxPressure * 5.0);
        foldThresh = 1.0 - (fxPressure * 0.55);
        sig = Fold.ar(car * drive, foldThresh.neg, foldThresh);

        // Sub Bracketing Filters
        sig = HPF.ar(sig, hpf.clip(10, 500));
        sig = RLPF.ar(sig, lpf.clip(40, 2000), rq.clip(0.05, 1.0));

        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 2: Spiny Dermis (Plucked Comb Delay + Allpass Dispersion Friction)
    SynthDef(\z2_spine, {
        arg out, freq=440, gate=1, vol=0.18, pan=(-0.35), mute=0,
            hpf=350, lpf=6500, rq=0.3,
            atk=0.01, dec=0.2, sus=0.1, rls=0.35,
            fxFriction=0.0;
        var env, exciter, delayTime, sig, left, right;

        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.02));
        delayTime = freq.reciprocal.clip(0.0001, 0.05);

        // Tuned Resonant Pluck
        sig = CombL.ar(exciter, 0.05, delayTime, rls * 3.5);

        // Scale Friction: Allpass Dispersion Chain (CC 33)
        sig = AllpassC.ar(sig, 0.02, (fxFriction * 0.008) + 0.0005, 0.08);
        sig = (sig * (1.0 + (fxFriction * 1.5))).softclip;

        // Stereo Decorrelation
        left = HPF.ar(sig, hpf.clip(100, 4000));
        right = HPF.ar(DelayC.ar(sig, 0.01, 0.003), hpf.clip(100, 4000));
        left = RLPF.ar(left, lpf.clip(500, 18000), rq.clip(0.05, 1.0));
        right = RLPF.ar(right, lpf.clip(500, 18000), rq.clip(0.05, 1.0));

        Out.ar(out, Balance2.ar(left, right, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 3: Pelagic Solitude (Morphing Additive Pad + Lipid Damping)
    SynthDef(\z3_drifter, {
        arg out, freq=220, gate=1, vol=0.22, pan=0.35, mute=0,
            hpf=160, lpf=3200, rq=0.25,
            atk=0.5, dec=1.2, sus=0.7, rls=1.8,
            fxLipid=0.0;
        var env, lfo, oscA, oscB, sig, left, right, lipidShelf;

        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        lfo = SinOsc.kr(0.12).range(0.995, 1.005);

        // Dual detuned complex wavetable synthesis
        oscA = Saw.ar(freq * lfo) * 0.5 + Pulse.ar(freq * 0.501, 0.35, 0.4);
        oscB = Saw.ar(freq * (2.0 - lfo)) * 0.5 + Pulse.ar(freq * 0.499, 0.65, 0.4);

        sig = [oscA, oscB];

        // Filtering
        sig = HPF.ar(sig, hpf.clip(40, 3000));
        sig = RLPF.ar(sig, lpf.clip(200, 15000), rq.clip(0.05, 1.0));

        // Lipid Damping: Multi-stage Soft-Saturation Attenuator (CC 34)
        lipidShelf = (1.0 - (fxLipid * 0.75)).clip(0.15, 1.0);
        sig = LPF.ar(sig, (lpf * lipidShelf).clip(150, 18000));
        sig = (sig * (1.0 + (fxLipid * 2.0))).tanh * (1.0 / (1.0 + fxLipid));

        left = sig[0];
        right = sig[1];

        Out.ar(out, Balance2.ar(left, right, pan, env * vol * (1 - mute)));
    }).add;

    // Effects: Bathyal Ping-Pong Delay
    SynthDef(\fx_bathyalDelay, {
        arg in, out, delTime=0.375, delMix=0.0;
        var dry, wet, dL, dR;
        dry = In.ar(in, 2);
        dL = CombC.ar(dry[0] + (LocalIn.ar(2)[1] * 0.4), 1.5, delTime.clip(0.05, 1.4), 3.0);
        dR = CombC.ar(dry[1] + (dL * 0.35), 1.5, (delTime * 1.33).clip(0.05, 1.4), 3.0);
        LocalOut.ar(LPF.ar([dL, dR], 2800));
        wet = [dL, dR];
        Out.ar(out, (dry * (1 - delMix)) + (wet * delMix));
    }).add;

    // Effects: Abyssal Plate/Freeverb
    SynthDef(\fx_abyssalReverb, {
        arg in, out, verbDec=0.75, verbMix=0.0;
        var sig, wet;
        sig = In.ar(in, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1.0, verbDec.clip(0.1, 0.98), 0.65);
        Out.ar(out, (sig * (1 - verbMix)) + (wet * verbMix));
    }).add;

    // Effects: Master Safety Limiter
    SynthDef(\fx_masterLimiter, {
        arg in, out=0;
        var sig = In.ar(in, 2);
        sig = LeakDC.ar(sig);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // E. INSTANTIATE TIERED EFFECTS WITH TAIL ORDERING
    ~delaySynth = Synth(\fx_bathyalDelay, [
        \in, ~groupBus, \out, ~delayBus,
        \delTime, ~buses.delTime.asMap,
        \delMix, ~buses.delMix.asMap
    ], ~fxGroup, \addToTail);

    ~reverbSynth = Synth(\fx_abyssalReverb, [
        \in, ~delayBus, \out, ~masterBus,
        \verbDec, ~buses.verbDec.asMap,
        \verbMix, ~buses.verbMix.asMap
    ], ~fxGroup, \addToTail);

    ~limiterSynth = Synth(\fx_masterLimiter, [
        \in, ~masterBus, \out, 0
    ], ~masterGroup, \addToTail);

    // F. MULTITIMBRAL ALLOCATION & MIDI RESPONDERS
    ~spineNotes = Array.newClear(128);
    ~drifterNotes = Array.newClear(128);
    ~subSynth = nil;
    ~subCurrentNote = nil;

    // CC Processing
    MIDIdef.cc(\ruvettusCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.005, 8.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { kStr.contains("delTime") } { mapped.linexp(0, 1, 0.05, 1.4) }
                    { kStr.contains("verbDec") } { mapped.linlin(0, 1, 0.1, 0.98) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    // Note On Processing
    MIDIdef.noteOn(\ruvettusOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;

        // Zone 1: Bathypelagic Sub (Monophonic with glissando)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            if(~subSynth.isNil) {
                ~subSynth = Synth(\z1_sub, [
                    \out, ~masterBus, \freq, freq, \gate, 1,
                    \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \hpf, ~buses.hpf1.asMap, \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap,
                    \fxPressure, ~buses.fxPressure.asMap
                ], target: ~synthGroup);
            } {
                ~subSynth.set(\freq, freq, \gate, 1);
            };
            ~subCurrentNote = noteNum;
        };

        // Zone 2: Spiny Dermis (Polyphonic)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~spineNotes[noteNum] = ~spineNotes[noteNum].add(Synth(\z2_spine, [
                \out, ~groupBus, \freq, freq, \gate, 1,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \hpf, ~buses.hpf2.asMap, \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap,
                \fxFriction, ~buses.fxFriction.asMap
            ], target: ~synthGroup));
        };

        // Zone 3: Pelagic Solitude (Polyphonic Pad)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~drifterNotes[noteNum] = ~drifterNotes[noteNum].add(Synth(\z3_drifter, [
                \out, ~groupBus, \freq, freq, \gate, 1,
                \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \hpf, ~buses.hpf3.asMap, \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap,
                \fxLipid, ~buses.fxLipid.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    // Note Off Processing
    MIDIdef.noteOff(\ruvettusOff, { |vel, noteNum|
        // Zone 1 Mono Release
        if(~subCurrentNote == noteNum) {
            if(~subSynth.notNil) {
                ~subSynth.set(\gate, 0);
                ~subSynth = nil;
                ~subCurrentNote = nil;
            };
        };

        // Zone 2 Polyphonic Release
        if(~spineNotes[noteNum].notNil) {
            ~spineNotes[noteNum].do(_.set(\gate, 0));
            ~spineNotes[noteNum] = nil;
        };

        // Zone 3 Polyphonic Release
        if(~drifterNotes[noteNum].notNil) {
            ~drifterNotes[noteNum].do(_.set(\gate, 0));
            ~drifterNotes[noteNum] = nil;
        };
    }, srcID: ~myUid);

    // MIDI Panic CC Listener
    MIDIdef.cc(\ruvettusPanic, { |val|
        if(val > 0) {
            if(~subSynth.notNil) { ~subSynth.set(\gate, 0); ~subSynth = nil; };
            ~spineNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~spineNotes[i] = nil; } };
            ~drifterNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~drifterNotes[i] = nil; } };
            "Abyssal Ruvettus: All Voices Silenced via Panic CC.".postln;
        };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    "Abyssal Ruvettus Synthesizer Audio Engine Initialized.".postln;


    // STEP 4: PAGINATED GRAPHICAL INTERFACE
defer {
    var makeZoneTab, switchTab;
    var pages = Array.newClear(3);
    var tabButtons = Array.newClear(3);
    var zoneTitles = ["Zone 1: Bathypelagic Sub", "Zone 2: Spiny Dermis", "Zone 3: Pelagic Solitude"];
    var screenBounds, winHeight, winRect;

    if(~ruvWin.notNil and: { ~ruvWin.isClosed.not }) { ~ruvWin.close };
    ~ui = ();

    screenBounds = Window.availableBounds;
    winHeight = min(800, screenBounds.height - 60);
    winRect = Rect(0, 0, 680, winHeight).center_(screenBounds.center);

    ~ruvWin = Window("Abyssal Ruvettus — Mesopelagic Synthesizer", winRect, scroll: true);
    ~ruvWin.view.background = Color.fromHexString("#0A121A"); // Deep oceanic abyss

    // UI Regions
    ~tabContainer = CompositeView(~ruvWin, Rect(20, 15, 640, 40)).decorator_(FlowLayout(Rect(0,0,640,40), 0@0, 8@0));
    ~pagesContainer = CompositeView(~ruvWin, Rect(20, 65, 640, 520));
    ~footerContainer = CompositeView(~ruvWin, Rect(20, 595, 640, 160));

    // Tab Switching Routine
    switchTab = { |idx|
        pages.do { |pg, i| if(pg.notNil) { pg.visible = (i == idx) } };
        tabButtons.do { |btn, i|
            var activeText = if(i == idx, Color.black, Color.white);
            var activeBg = if(i == idx, Color.fromHexString("#4682B4"), Color.gray(0.2)); // Steel blue active
            btn.states_([[zoneTitles[i], activeText, activeBg]]);
        };
    };

    zoneTitles.do { |title, i|
        tabButtons[i] = Button(~tabContainer, 205@36)
            .states_([[title, Color.white, Color.gray(0.25)]])
            .action_({ switchTab.value(i) });
    };

    // Zone Page Builder
    makeZoneTab = { |idx, name, fxName, fxKey|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;

        pref = idx.asString;
        kSize = 85@90;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.12, 0.95)).decorator_(FlowLayout(box.bounds, 15@15, 14@10)).visible_(false);
        pages[idx-1] = box;

        mKey = ("mute" ++ pref).asSymbol;
        minKey = ("min" ++ pref).asSymbol;
        maxKey = ("max" ++ pref).asSymbol;
        vKey = ("vol" ++ pref).asSymbol;
        pKey = ("pan" ++ pref).asSymbol;
        hKey = ("hpf" ++ pref).asSymbol;
        lKey = ("lpf" ++ pref).asSymbol;
        rKey = ("rq" ++ pref).asSymbol;
        aKey = ("atk" ++ pref).asSymbol;
        dKey = ("dec" ++ pref).asSymbol;
        sKey = ("sus" ++ pref).asSymbol;
        rlsKey = ("rls" ++ pref).asSymbol;

        // Header & Mute Button
        StaticText(box, 430@30).string_(name).stringColor_(Color.fromHexString("#5dade2")).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 160@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(35, 75, 45)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(130, 40, 40)]
        ]).action_({ |b|
            ~buses[mKey].set(b.value);
            ~ccVals[mKey] = b.value;
        });

        // Key Split Bounds Ranger
        ~ui[("range" ++ pref).asSymbol] = EZRanger(box, 600@32, "Keys (CC " ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")",
            [0, 127, \lin, 1, 0], { |sl|
                ~ccVals[minKey] = sl.value[0];
                ~ccVals[maxKey] = sl.value[1];
            }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 140
        ).setColors(stringColor: Color.white);

        // Amplitude Slider
        ~ui[vKey] = EZSlider(box, 600@32, "Volume (CC " ++ ~cc[vKey] ++ ")",
            \amp, { |sl|
                ~buses[vKey].set(sl.value);
                ~ccVals[vKey] = sl.value;
            }, ~ccVals[vKey], labelWidth: 140
        ).setColors(stringColor: Color.white);

        StaticText(box, 600@4).background_(Color.gray(0.25)); // Visual divider

        // Stereo & Filter Knobs
        ~ui[pKey] = EZKnob(box, kSize, "Pan (CC " ++ ~cc[pKey] ++ ")", \bipolar, { |kn|
            ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value;
        }, ~ccVals[pKey]).setColors(stringColor: Color.white);

        ~ui[hKey] = EZKnob(box, kSize, "HPF (CC " ++ ~cc[hKey] ++ ")", ControlSpec(20, 20000, \exp), { |kn|
            ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value;
        }, ~ccVals[hKey]).setColors(stringColor: Color.white);

        ~ui[lKey] = EZKnob(box, kSize, "LPF (CC " ++ ~cc[lKey] ++ ")", ControlSpec(20, 20000, \exp), { |kn|
            ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value;
        }, ~ccVals[lKey]).setColors(stringColor: Color.white);

        ~ui[rKey] = EZKnob(box, kSize, "Res (CC " ++ ~cc[rKey] ++ ")", ControlSpec(1.0, 0.05, \exp), { |kn|
            ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value;
        }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        // Envelope Knobs
        ~ui[aKey] = EZKnob(box, kSize, "A (CC " ++ ~cc[aKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value;
        }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[dKey] = EZKnob(box, kSize, "D (CC " ++ ~cc[dKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value;
        }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[sKey] = EZKnob(box, kSize, "S (CC " ++ ~cc[sKey] ++ ")", \amp, { |kn|
            ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value;
        }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[rlsKey] = EZKnob(box, kSize, "R (CC " ++ ~cc[rlsKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value;
        }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        StaticText(box, 600@4).background_(Color.gray(0.25)); // Visual divider

        // Local Highlighted Signature Effect
        ~ui[fxKey] = EZSlider(box, 600@40, fxName ++ " (CC " ++ ~cc[fxKey] ++ ")",
            \amp, { |sl|
                ~buses[fxKey].set(sl.value);
                ~ccVals[fxKey] = sl.value;
            }, ~ccVals[fxKey], labelWidth: 200
        ).setColors(stringColor: Color.fromHexString("#f39c12"));
    };

    // Construct 3 Tab Pages
    makeZoneTab.value(1, "Zone 1: Bathypelagic Sub", "Hydrostatic Pressure", \fxPressure);
    makeZoneTab.value(2, "Zone 2: Spiny Dermis", "Scale Friction", \fxFriction);
    makeZoneTab.value(3, "Zone 3: Pelagic Solitude", "Lipid Damping", \fxLipid);
    switchTab.value(0);

    // Persistent Footer: Global Multi-Tier FX & Panic
    ~footerContainer.background_(Color.gray(0.08, 0.9)).decorator_(FlowLayout(~footerContainer.bounds, 15@10, 12@8));

    StaticText(~footerContainer, 460@24)
        .string_("BATHYAL DELAY & ABYSSAL REVERB (GLOBAL BUS)")
        .stringColor_(Color.fromHexString("#5dade2"))
        .font_(Font("Arial", 13, true));

    // Panic Button
    Button(~footerContainer, 130@24).states_([
        ["PANIC (CC 120)", Color.white, Color.red(0.55)]
    ]).action_({
        if(~subSynth.notNil) { ~subSynth.set(\gate, 0); ~subSynth = nil; };
        ~spineNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~spineNotes[i] = nil; } };
        ~drifterNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~drifterNotes[i] = nil; } };
        "Panic: All Voices Silenced from GUI.".postln;
    });

    ~ui[\delMix] = EZSlider(~footerContainer, 290@28, "Delay Mix (CC " ++ ~cc[\delMix] ++ ")",
        \amp, { |sl| ~buses.delMix.set(sl.value); ~ccVals[\delMix] = sl.value; }, ~ccVals[\delMix], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\delTime] = EZSlider(~footerContainer, 290@28, "Delay Time (CC " ++ ~cc[\delTime] ++ ")",
        ControlSpec(0.05, 1.4, \exp), { |sl| ~buses.delTime.set(sl.value); ~ccVals[\delTime] = sl.value; }, ~ccVals[\delTime], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\verbMix] = EZSlider(~footerContainer, 290@28, "Verb Mix (CC " ++ ~cc[\verbMix] ++ ")",
        \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\verbDec] = EZSlider(~footerContainer, 290@28, "Verb Decay (CC " ++ ~cc[\verbDec] ++ ")",
        ControlSpec(0.1, 0.98, \lin), { |sl| ~buses.verbDec.set(sl.value); ~ccVals[\verbDec] = sl.value; }, ~ccVals[\verbDec], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ruvWin.front;

    // Asynchronous GUI Poller (20 FPS)
    ~guiRoutine = Routine({
        loop {
            if(~ui.notNil and: { ~ruvWin.isClosed.not }) {
                ~ui.keysValuesDo { |key, widget|
                    var pref;
                    if(widget.notNil) {
                        if(key.asString.contains("range")) {
                            pref = key.asString.last.asString;
                            widget.value = [~ccVals[("min" ++ pref).asSymbol], ~ccVals[("max" ++ pref).asSymbol]];
                        } {
                            widget.value = ~ccVals[key];
                        };
                    };
                };
            };
            0.05.wait;
        };
    }).play(AppClock);

    ~ruvWin.onClose = {
        if(~guiRoutine.notNil) { ~guiRoutine.stop };
        ~ruvWin = nil;
        ~ui = nil;
        "Abyssal Ruvettus GUI Window closed.".postln;
    };
};
});
)

// Source: xappend-museta.scd [Block 1]
// MODE: design
// THEME: ABYSSAL RUVETTUS (Ruvettus pretiosus) SYNTHESIZER
// KEYWORDS: abyssal, allpassc, combl, design, fold, freeverb2, fx_abyssalReverb, fx_bathyalDelay, fx_masterLimiter, hpf, pretiosus, rlpf, ruvettus, synthesizer, z1_sub, z2_spine, z3_drifter
(
// ==========================================
// ABYSSAL RUVETTUS (Ruvettus pretiosus) SYNTHESIZER
// A Deep-Water Mesopelagic Sound Engine
// ==========================================

// STEP 0: GLOBAL CONFIGURATION (CC MAP)
~cc = (
    // Key Ranges (Min, Max)
    min1: 104, max1: 105,
    min2: 106, max2: 107,
    min3: 108, max3: 109,

    // Mixer (Vol, Pan, Mute)
    vol1: 80, vol2: 81, vol3: 82,
    pan1: 83, pan2: 84, pan3: 85,
    mute1: 100, mute2: 101, mute3: 102,

    // Filters (HPF, LPF, Res)
    hpf1: 86, hpf2: 87, hpf3: 88,
    lpf1: 89, lpf2: 90, lpf3: 91,
    rq1: 92,  rq2: 93,  rq3: 94,

    // ADSR Envelopes
    atk1: 20, dec1: 21, sus1: 22, rls1: 23,
    atk2: 24, dec2: 25, sus2: 26, rls2: 27,
    atk3: 28, dec3: 29, sus3: 30, rls3: 31,

    // Unique Zone FX
    fxPressure: 32, // Zone 1: Hydrostatic Pressure
    fxFriction: 33, // Zone 2: Scale Friction
    fxLipid: 34,    // Zone 3: Lipid Damping

    // Global FX Bus
    delTime: 74, delMix: 75,
    verbDec: 76, verbMix: 77,

    // Master / Panic
    panic: 120
);

// STEP 1 & 2: MIDI INITIALIZATION & DEVICE LOCKING
MIDIClient.init;
// Explicitly target device without connectAll
if(MIDIClient.initialized.not) { MIDIClient.init };
~myInDevice = MIDIClient.sources.detect { |src|
    var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
    label.contains("loopmidi")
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
if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
    ~myUid = ~myInDevice.uid;
} {
    "Warning: No MIDI input devices detected.".warn;
    ~myUid = nil;
};

// STEP 3: AUDIO SERVER, ROUTING & SYNTHESIS
s.options.memSize = 131072;
s.waitForBoot({
    // A. INITIAL PARAMETER STATES
    ~ccVals = (
        // Headroom Allocation & Gains
        vol1: 0.30, vol2: 0.18, vol3: 0.22,
        pan1: 0.0,  pan2: -0.35, pan3: 0.35,
        mute1: 0,   mute2: 0,    mute3: 0,

        // Key Ranges (Defaults: Full Overlap across 128 keys)
        min1: 0,   max1: 65,
        min2: 36,  max2: 100,
        min3: 30,  max3: 127,

        // Filters (Frequency Bracketing)
        hpf1: 25,    hpf2: 350,   hpf3: 160,
        lpf1: 180,   lpf2: 6500,  lpf3: 3200,
        rq1: 0.2,    rq2: 0.3,    rq3: 0.25,

        // Envelopes
        atk1: 0.08, dec1: 0.4, sus1: 0.8, rls1: 0.6,
        atk2: 0.01, dec2: 0.2, sus2: 0.1, rls2: 0.35,
        atk3: 0.50, dec3: 1.2, sus3: 0.7, rls3: 1.80,

        // Local Zone FX (Boots to 0.0 clean)
        fxPressure: 0.0,
        fxFriction: 0.0,
        fxLipid: 0.0,

        // Tiered Bus FX (Boots to 0.0 mix)
        delTime: 0.375, delMix: 0.0,
        verbDec: 0.75,  verbMix: 0.0
    );

    // B. CONTROL BUSES
    ~buses = ();
    ~ccVals.keysValuesDo { |key, val|
        ~buses[key] = Bus.control(s, 1).set(val);
    };

    // C. NODE HIERARCHY & AUDIO BUSES
    ~synthGroup  = Group.new(s);
    ~fxGroup     = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~groupBus   = Bus.audio(s, 2);
    ~delayBus   = Bus.audio(s, 2);
    ~reverbBus  = Bus.audio(s, 2);
    ~masterBus  = Bus.audio(s, 2);

    // D. SYNTHDEFS

    // Zone 1: Bathypelagic Sub (FM Glissando Bass + Wavefolding Diode Clipper)
    SynthDef(\z1_sub, {
        arg out, freq=55, gate=1, vol=0.3, pan=0.0, mute=0,
            hpf=25, lpf=180, rq=0.2,
            atk=0.08, dec=0.4, sus=0.8, rls=0.6,
            fxPressure=0.0;
        var lagFreq, env, mod, car, sig, drive, foldThresh;

        lagFreq = Lag.kr(freq, 0.2); // Mesopelagic heavy glide
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);

        // 2-Operator FM Foundation
        mod = SinOsc.ar(lagFreq * 0.5) * (lagFreq * 0.75);
        car = SinOsc.ar(lagFreq + mod);

        // Hydrostatic Pressure Wave-Folding (CC 32)
        drive = 1.0 + (fxPressure * 5.0);
        foldThresh = 1.0 - (fxPressure * 0.55);
        sig = Fold.ar(car * drive, foldThresh.neg, foldThresh);

        // Sub Bracketing Filters
        sig = HPF.ar(sig, hpf.clip(10, 500));
        sig = RLPF.ar(sig, lpf.clip(40, 2000), rq.clip(0.05, 1.0));

        Out.ar(out, Pan2.ar(sig, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 2: Spiny Dermis (Plucked Comb Delay + Allpass Dispersion Friction)
    SynthDef(\z2_spine, {
        arg out, freq=440, gate=1, vol=0.18, pan=(-0.35), mute=0,
            hpf=350, lpf=6500, rq=0.3,
            atk=0.01, dec=0.2, sus=0.1, rls=0.35,
            fxFriction=0.0;
        var env, exciter, delayTime, sig, left, right;

        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        exciter = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.02));
        delayTime = freq.reciprocal.clip(0.0001, 0.05);

        // Tuned Resonant Pluck
        sig = CombL.ar(exciter, 0.05, delayTime, rls * 3.5);

        // Scale Friction: Allpass Dispersion Chain (CC 33)
        sig = AllpassC.ar(sig, 0.02, (fxFriction * 0.008) + 0.0005, 0.08);
        sig = (sig * (1.0 + (fxFriction * 1.5))).softclip;

        // Stereo Decorrelation
        left = HPF.ar(sig, hpf.clip(100, 4000));
        right = HPF.ar(DelayC.ar(sig, 0.01, 0.003), hpf.clip(100, 4000));
        left = RLPF.ar(left, lpf.clip(500, 18000), rq.clip(0.05, 1.0));
        right = RLPF.ar(right, lpf.clip(500, 18000), rq.clip(0.05, 1.0));

        Out.ar(out, Balance2.ar(left, right, pan, env * vol * (1 - mute)));
    }).add;

    // Zone 3: Pelagic Solitude (Morphing Additive Pad + Lipid Damping)
    SynthDef(\z3_drifter, {
        arg out, freq=220, gate=1, vol=0.22, pan=0.35, mute=0,
            hpf=160, lpf=3200, rq=0.25,
            atk=0.5, dec=1.2, sus=0.7, rls=1.8,
            fxLipid=0.0;
        var env, lfo, oscA, oscB, sig, left, right, lipidShelf;

        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        lfo = SinOsc.kr(0.12).range(0.995, 1.005);

        // Dual detuned complex wavetable synthesis
        oscA = Saw.ar(freq * lfo) * 0.5 + Pulse.ar(freq * 0.501, 0.35, 0.4);
        oscB = Saw.ar(freq * (2.0 - lfo)) * 0.5 + Pulse.ar(freq * 0.499, 0.65, 0.4);

        sig = [oscA, oscB];

        // Filtering
        sig = HPF.ar(sig, hpf.clip(40, 3000));
        sig = RLPF.ar(sig, lpf.clip(200, 15000), rq.clip(0.05, 1.0));

        // Lipid Damping: Multi-stage Soft-Saturation Attenuator (CC 34)
        lipidShelf = (1.0 - (fxLipid * 0.75)).clip(0.15, 1.0);
        sig = LPF.ar(sig, (lpf * lipidShelf).clip(150, 18000));
        sig = (sig * (1.0 + (fxLipid * 2.0))).tanh * (1.0 / (1.0 + fxLipid));

        left = sig[0];
        right = sig[1];

        Out.ar(out, Balance2.ar(left, right, pan, env * vol * (1 - mute)));
    }).add;

    // Effects: Bathyal Ping-Pong Delay
    SynthDef(\fx_bathyalDelay, {
        arg in, out, delTime=0.375, delMix=0.0;
        var dry, wet, dL, dR;
        dry = In.ar(in, 2);
        dL = CombC.ar(dry[0] + (LocalIn.ar(2)[1] * 0.4), 1.5, delTime.clip(0.05, 1.4), 3.0);
        dR = CombC.ar(dry[1] + (dL * 0.35), 1.5, (delTime * 1.33).clip(0.05, 1.4), 3.0);
        LocalOut.ar(LPF.ar([dL, dR], 2800));
        wet = [dL, dR];
        Out.ar(out, (dry * (1 - delMix)) + (wet * delMix));
    }).add;

    // Effects: Abyssal Plate/Freeverb
    SynthDef(\fx_abyssalReverb, {
        arg in, out, verbDec=0.75, verbMix=0.0;
        var sig, wet;
        sig = In.ar(in, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1.0, verbDec.clip(0.1, 0.98), 0.65);
        Out.ar(out, (sig * (1 - verbMix)) + (wet * verbMix));
    }).add;

    // Effects: Master Safety Limiter
    SynthDef(\fx_masterLimiter, {
        arg in, out=0;
        var sig = In.ar(in, 2);
        sig = LeakDC.ar(sig);
        sig = Limiter.ar(sig, 0.95, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // E. INSTANTIATE TIERED EFFECTS WITH TAIL ORDERING
    ~delaySynth = Synth(\fx_bathyalDelay, [
        \in, ~groupBus, \out, ~delayBus,
        \delTime, ~buses.delTime.asMap,
        \delMix, ~buses.delMix.asMap
    ], ~fxGroup, \addToTail);

    ~reverbSynth = Synth(\fx_abyssalReverb, [
        \in, ~delayBus, \out, ~masterBus,
        \verbDec, ~buses.verbDec.asMap,
        \verbMix, ~buses.verbMix.asMap
    ], ~fxGroup, \addToTail);

    ~limiterSynth = Synth(\fx_masterLimiter, [
        \in, ~masterBus, \out, 0
    ], ~masterGroup, \addToTail);

    // F. MULTITIMBRAL ALLOCATION & MIDI RESPONDERS
    ~spineNotes = Array.newClear(128);
    ~drifterNotes = Array.newClear(128);
    ~subSynth = nil;
    ~subCurrentNote = nil;

    // CC Processing
    MIDIdef.cc(\ruvettusCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString;
                var finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 20, 20000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.05) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|dec|sus|rls") } { mapped.linexp(0, 1, 0.005, 8.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.contains("mute") } { if(val > 63, 1, 0) }
                    { kStr.contains("delTime") } { mapped.linexp(0, 1, 0.05, 1.4) }
                    { kStr.contains("verbDec") } { mapped.linlin(0, 1, 0.1, 0.98) }
                    { mapped };

                ~ccVals[key] = finalVal;
                if(~buses[key].notNil) { ~buses[key].set(finalVal) };
            };
        };
    }, srcID: ~myUid);

    // Note On Processing
    MIDIdef.noteOn(\ruvettusOn, { |velRaw, noteNum|
        var freq = noteNum.midicps;

        // Zone 1: Bathypelagic Sub (Monophonic with glissando)
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            if(~subSynth.isNil) {
                ~subSynth = Synth(\z1_sub, [
                    \out, ~masterBus, \freq, freq, \gate, 1,
                    \vol, ~buses.vol1.asMap, \pan, ~buses.pan1.asMap, \mute, ~buses.mute1.asMap,
                    \hpf, ~buses.hpf1.asMap, \lpf, ~buses.lpf1.asMap, \rq, ~buses.rq1.asMap,
                    \atk, ~buses.atk1.asMap, \dec, ~buses.dec1.asMap, \sus, ~buses.sus1.asMap, \rls, ~buses.rls1.asMap,
                    \fxPressure, ~buses.fxPressure.asMap
                ], target: ~synthGroup);
            } {
                ~subSynth.set(\freq, freq, \gate, 1);
            };
            ~subCurrentNote = noteNum;
        };

        // Zone 2: Spiny Dermis (Polyphonic)
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~spineNotes[noteNum] = ~spineNotes[noteNum].add(Synth(\z2_spine, [
                \out, ~groupBus, \freq, freq, \gate, 1,
                \vol, ~buses.vol2.asMap, \pan, ~buses.pan2.asMap, \mute, ~buses.mute2.asMap,
                \hpf, ~buses.hpf2.asMap, \lpf, ~buses.lpf2.asMap, \rq, ~buses.rq2.asMap,
                \atk, ~buses.atk2.asMap, \dec, ~buses.dec2.asMap, \sus, ~buses.sus2.asMap, \rls, ~buses.rls2.asMap,
                \fxFriction, ~buses.fxFriction.asMap
            ], target: ~synthGroup));
        };

        // Zone 3: Pelagic Solitude (Polyphonic Pad)
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) {
            ~drifterNotes[noteNum] = ~drifterNotes[noteNum].add(Synth(\z3_drifter, [
                \out, ~groupBus, \freq, freq, \gate, 1,
                \vol, ~buses.vol3.asMap, \pan, ~buses.pan3.asMap, \mute, ~buses.mute3.asMap,
                \hpf, ~buses.hpf3.asMap, \lpf, ~buses.lpf3.asMap, \rq, ~buses.rq3.asMap,
                \atk, ~buses.atk3.asMap, \dec, ~buses.dec3.asMap, \sus, ~buses.sus3.asMap, \rls, ~buses.rls3.asMap,
                \fxLipid, ~buses.fxLipid.asMap
            ], target: ~synthGroup));
        };
    }, srcID: ~myUid);

    // Note Off Processing
    MIDIdef.noteOff(\ruvettusOff, { |vel, noteNum|
        // Zone 1 Mono Release
        if(~subCurrentNote == noteNum) {
            if(~subSynth.notNil) {
                ~subSynth.set(\gate, 0);
                ~subSynth = nil;
                ~subCurrentNote = nil;
            };
        };

        // Zone 2 Polyphonic Release
        if(~spineNotes[noteNum].notNil) {
            ~spineNotes[noteNum].do(_.set(\gate, 0));
            ~spineNotes[noteNum] = nil;
        };

        // Zone 3 Polyphonic Release
        if(~drifterNotes[noteNum].notNil) {
            ~drifterNotes[noteNum].do(_.set(\gate, 0));
            ~drifterNotes[noteNum] = nil;
        };
    }, srcID: ~myUid);

    // MIDI Panic CC Listener
    MIDIdef.cc(\ruvettusPanic, { |val|
        if(val > 0) {
            if(~subSynth.notNil) { ~subSynth.set(\gate, 0); ~subSynth = nil; };
            ~spineNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~spineNotes[i] = nil; } };
            ~drifterNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~drifterNotes[i] = nil; } };
            "Abyssal Ruvettus: All Voices Silenced via Panic CC.".postln;
        };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    "Abyssal Ruvettus Synthesizer Audio Engine Initialized.".postln;


    // STEP 4: PAGINATED GRAPHICAL INTERFACE
defer {
    var makeZoneTab, switchTab;
    var pages = Array.newClear(3);
    var tabButtons = Array.newClear(3);
    var zoneTitles = ["Zone 1: Bathypelagic Sub", "Zone 2: Spiny Dermis", "Zone 3: Pelagic Solitude"];
    var screenBounds, winHeight, winRect;

    if(~ruvWin.notNil and: { ~ruvWin.isClosed.not }) { ~ruvWin.close };
    ~ui = ();

    screenBounds = Window.availableBounds;
    winHeight = min(800, screenBounds.height - 60);
    winRect = Rect(0, 0, 680, winHeight).center_(screenBounds.center);

    ~ruvWin = Window("Abyssal Ruvettus — Mesopelagic Synthesizer", winRect, scroll: true);
    ~ruvWin.view.background = Color.fromHexString("#0A121A"); // Deep oceanic abyss

    // UI Regions
    ~tabContainer = CompositeView(~ruvWin, Rect(20, 15, 640, 40)).decorator_(FlowLayout(Rect(0,0,640,40), 0@0, 8@0));
    ~pagesContainer = CompositeView(~ruvWin, Rect(20, 65, 640, 520));
    ~footerContainer = CompositeView(~ruvWin, Rect(20, 595, 640, 160));

    // Tab Switching Routine
    switchTab = { |idx|
        pages.do { |pg, i| if(pg.notNil) { pg.visible = (i == idx) } };
        tabButtons.do { |btn, i|
            var activeText = if(i == idx, Color.black, Color.white);
            var activeBg = if(i == idx, Color.fromHexString("#4682B4"), Color.gray(0.2)); // Steel blue active
            btn.states_([[zoneTitles[i], activeText, activeBg]]);
        };
    };

    zoneTitles.do { |title, i|
        tabButtons[i] = Button(~tabContainer, 205@36)
            .states_([[title, Color.white, Color.gray(0.25)]])
            .action_({ switchTab.value(i) });
    };

    // Zone Page Builder
    makeZoneTab = { |idx, name, fxName, fxKey|
        var box, pref, kSize;
        var mKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey;

        pref = idx.asString;
        kSize = 85@90;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0,0));
        box.background_(Color.gray(0.12, 0.95)).decorator_(FlowLayout(box.bounds, 15@15, 14@10)).visible_(false);
        pages[idx-1] = box;

        mKey = ("mute" ++ pref).asSymbol;
        minKey = ("min" ++ pref).asSymbol;
        maxKey = ("max" ++ pref).asSymbol;
        vKey = ("vol" ++ pref).asSymbol;
        pKey = ("pan" ++ pref).asSymbol;
        hKey = ("hpf" ++ pref).asSymbol;
        lKey = ("lpf" ++ pref).asSymbol;
        rKey = ("rq" ++ pref).asSymbol;
        aKey = ("atk" ++ pref).asSymbol;
        dKey = ("dec" ++ pref).asSymbol;
        sKey = ("sus" ++ pref).asSymbol;
        rlsKey = ("rls" ++ pref).asSymbol;

        // Header & Mute Button
        StaticText(box, 430@30).string_(name).stringColor_(Color.fromHexString("#5dade2")).font_(Font("Arial", 16, true));
        ~ui[mKey] = Button(box, 160@30).states_([
            ["ACTIVE (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(35, 75, 45)],
            ["MUTED (CC " ++ ~cc[mKey] ++ ")", Color.white, Color.new255(130, 40, 40)]
        ]).action_({ |b|
            ~buses[mKey].set(b.value);
            ~ccVals[mKey] = b.value;
        });

        // Key Split Bounds Ranger
        ~ui[("range" ++ pref).asSymbol] = EZRanger(box, 600@32, "Keys (CC " ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")",
            [0, 127, \lin, 1, 0], { |sl|
                ~ccVals[minKey] = sl.value[0];
                ~ccVals[maxKey] = sl.value[1];
            }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 140
        ).setColors(stringColor: Color.white);

        // Amplitude Slider
        ~ui[vKey] = EZSlider(box, 600@32, "Volume (CC " ++ ~cc[vKey] ++ ")",
            \amp, { |sl|
                ~buses[vKey].set(sl.value);
                ~ccVals[vKey] = sl.value;
            }, ~ccVals[vKey], labelWidth: 140
        ).setColors(stringColor: Color.white);

        StaticText(box, 600@4).background_(Color.gray(0.25)); // Visual divider

        // Stereo & Filter Knobs
        ~ui[pKey] = EZKnob(box, kSize, "Pan (CC " ++ ~cc[pKey] ++ ")", \bipolar, { |kn|
            ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value;
        }, ~ccVals[pKey]).setColors(stringColor: Color.white);

        ~ui[hKey] = EZKnob(box, kSize, "HPF (CC " ++ ~cc[hKey] ++ ")", ControlSpec(20, 20000, \exp), { |kn|
            ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value;
        }, ~ccVals[hKey]).setColors(stringColor: Color.white);

        ~ui[lKey] = EZKnob(box, kSize, "LPF (CC " ++ ~cc[lKey] ++ ")", ControlSpec(20, 20000, \exp), { |kn|
            ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value;
        }, ~ccVals[lKey]).setColors(stringColor: Color.white);

        ~ui[rKey] = EZKnob(box, kSize, "Res (CC " ++ ~cc[rKey] ++ ")", ControlSpec(1.0, 0.05, \exp), { |kn|
            ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value;
        }, ~ccVals[rKey]).setColors(stringColor: Color.white);

        // Envelope Knobs
        ~ui[aKey] = EZKnob(box, kSize, "A (CC " ++ ~cc[aKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value;
        }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[dKey] = EZKnob(box, kSize, "D (CC " ++ ~cc[dKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value;
        }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[sKey] = EZKnob(box, kSize, "S (CC " ++ ~cc[sKey] ++ ")", \amp, { |kn|
            ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value;
        }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        ~ui[rlsKey] = EZKnob(box, kSize, "R (CC " ++ ~cc[rlsKey] ++ ")", ControlSpec(0.005, 8.0, \exp), { |kn|
            ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value;
        }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#85e35d"));

        StaticText(box, 600@4).background_(Color.gray(0.25)); // Visual divider

        // Local Highlighted Signature Effect
        ~ui[fxKey] = EZSlider(box, 600@40, fxName ++ " (CC " ++ ~cc[fxKey] ++ ")",
            \amp, { |sl|
                ~buses[fxKey].set(sl.value);
                ~ccVals[fxKey] = sl.value;
            }, ~ccVals[fxKey], labelWidth: 200
        ).setColors(stringColor: Color.fromHexString("#f39c12"));
    };

    // Construct 3 Tab Pages
    makeZoneTab.value(1, "Zone 1: Bathypelagic Sub", "Hydrostatic Pressure", \fxPressure);
    makeZoneTab.value(2, "Zone 2: Spiny Dermis", "Scale Friction", \fxFriction);
    makeZoneTab.value(3, "Zone 3: Pelagic Solitude", "Lipid Damping", \fxLipid);
    switchTab.value(0);

    // Persistent Footer: Global Multi-Tier FX & Panic
    ~footerContainer.background_(Color.gray(0.08, 0.9)).decorator_(FlowLayout(~footerContainer.bounds, 15@10, 12@8));

    StaticText(~footerContainer, 460@24)
        .string_("BATHYAL DELAY & ABYSSAL REVERB (GLOBAL BUS)")
        .stringColor_(Color.fromHexString("#5dade2"))
        .font_(Font("Arial", 13, true));

    // Panic Button
    Button(~footerContainer, 130@24).states_([
        ["PANIC (CC 120)", Color.white, Color.red(0.55)]
    ]).action_({
        if(~subSynth.notNil) { ~subSynth.set(\gate, 0); ~subSynth = nil; };
        ~spineNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~spineNotes[i] = nil; } };
        ~drifterNotes.do { |synths, i| if(synths.notNil) { synths.do(_.set(\gate, 0)); ~drifterNotes[i] = nil; } };
        "Panic: All Voices Silenced from GUI.".postln;
    });

    ~ui[\delMix] = EZSlider(~footerContainer, 290@28, "Delay Mix (CC " ++ ~cc[\delMix] ++ ")",
        \amp, { |sl| ~buses.delMix.set(sl.value); ~ccVals[\delMix] = sl.value; }, ~ccVals[\delMix], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\delTime] = EZSlider(~footerContainer, 290@28, "Delay Time (CC " ++ ~cc[\delTime] ++ ")",
        ControlSpec(0.05, 1.4, \exp), { |sl| ~buses.delTime.set(sl.value); ~ccVals[\delTime] = sl.value; }, ~ccVals[\delTime], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\verbMix] = EZSlider(~footerContainer, 290@28, "Verb Mix (CC " ++ ~cc[\verbMix] ++ ")",
        \amp, { |sl| ~buses.verbMix.set(sl.value); ~ccVals[\verbMix] = sl.value; }, ~ccVals[\verbMix], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ui[\verbDec] = EZSlider(~footerContainer, 290@28, "Verb Decay (CC " ++ ~cc[\verbDec] ++ ")",
        ControlSpec(0.1, 0.98, \lin), { |sl| ~buses.verbDec.set(sl.value); ~ccVals[\verbDec] = sl.value; }, ~ccVals[\verbDec], labelWidth: 120
    ).setColors(stringColor: Color.white);

    ~ruvWin.front;

    // Asynchronous GUI Poller (20 FPS)
    ~guiRoutine = Routine({
        loop {
            if(~ui.notNil and: { ~ruvWin.isClosed.not }) {
                ~ui.keysValuesDo { |key, widget|
                    var pref;
                    if(widget.notNil) {
                        if(key.asString.contains("range")) {
                            pref = key.asString.last.asString;
                            widget.value = [~ccVals[("min" ++ pref).asSymbol], ~ccVals[("max" ++ pref).asSymbol]];
                        } {
                            widget.value = ~ccVals[key];
                        };
                    };
                };
            };
            0.05.wait;
        };
    }).play(AppClock);

    ~ruvWin.onClose = {
        if(~guiRoutine.notNil) { ~guiRoutine.stop };
        ~ruvWin = nil;
        ~ui = nil;
        "Abyssal Ruvettus GUI Window closed.".postln;
    };
};
});
)


// Source: session_2026-11-18_16-59-58
// MODE: design
// THEME: Ruvettus pretiosus é uma espécie de peixe pertencente à família Gempylidae com distribuição cosmopolita nos oceanos tropicais e temperados. Pode ser encontra...
(
~cc = IdentityDictionary.new;
~ccVals = IdentityDictionary.new;
~buses = IdentityDictionary.new;
~zoneMeta = [
    (title: "Ruvettus — Bathyal body", keys: [\vol1, \pan1, \mute1, \min1, \max1, \hpf1, \lpf1, \rq1, \atk1, \dec1, \sus1, \rls1, \fxPressure]),
    (title: "Ruvettus — Oil-slick dorsal", keys: [\vol2, \pan2, \mute2, \min2, \max2, \hpf2, \lpf2, \rq2, \atk2, \dec2, \sus2, \rls2, \fxIridescence])
];
~zoneMeta.do { |zm|
    zm[\keys].do { |key|
        ~ccVals[key] = case
            { key.asString.contains("vol") } { 0.2 }
            { key.asString.contains("pan") } { if(key == \pan1, 0.0, 0.35) }
            { key.asString.contains("mute") } { 0.0 }
            { key.asString.contains("min") } { if(key == \min1, 0, 36) }
            { key.asString.contains("max") } { if(key == \max1, 72, 127) }
            { key.asString.contains("hpf") } { if(key == \hpf1, 25, 350) }
            { key.asString.contains("lpf") } { if(key == \lpf1, 180, 6500) }
            { key.asString.contains("rq") } { 0.5 }
            { key.asString.contains("atk") } { 0.03 }
            { key.asString.contains("dec") } { 0.35 }
            { key.asString.contains("sus") } { 0.65 }
            { key.asString.contains("rls") } { 0.8 }
            { true } { 0.0 };
    };
};
[\delMix, \verbMix].do { |key| ~ccVals[key] = 0.0 };
~ccVals.keys.do { |key, idx| ~cc[key] = idx + 20 };

MIDIClient.init;
if(MIDIClient.initialized.not) { MIDIClient.init };
~ruvInDevice = MIDIClient.sources.detect { |src|
    var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
    label.contains("loopmidi")
} ?? {
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("beatstep") and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("bmt").not and: { label.contains("bome").not } and: { label.contains("midiin2").not }
            and: { label.contains("midiin 2").not } and: { label.contains("microsoft gs").not }
            and: { label.contains("wavetable").not } and: { label.contains("midi through").not }
            and: { label.contains("iac ").not }
    }
} ?? {
    MIDIClient.sources.detect { |src|
        (src.device.asString ++ " " ++ src.name.asString).toLower.contains("midiin2").not
    }
} ?? { MIDIClient.sources.first };
if(~ruvInDevice.notNil) {
    MIDIIn.connect(0, ~ruvInDevice);
    ("MIDI IN connected to: " ++ ~ruvInDevice.device ++ " (" ++ ~ruvInDevice.name ++ ")").postln;
    ~ruvUid = ~ruvInDevice.uid;
} {
    "Warning: No MIDI input devices detected.".warn;
    ~ruvUid = nil;
};

s.waitForBoot({
    var keys, defaults;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };
    ~ruvAudio = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    SynthDef(\ruvBathyal, { |out=0, freq=110, gate=1, vol=0.2, pan=0, mute=0, hpf=25, lpf=180, rq=0.5, atk=0.03, dec=0.35, sus=0.65, rls=0.8, fxPressure=0|
        var env, mod, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        mod = SinOsc.ar(freq * 0.5, 0, freq * (1 + (fxPressure * 3)));
        sig = SinOsc.ar((freq + mod).max(20)) * 0.7 + SinOsc.ar(freq * 0.5) * 0.3;
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq.clip(0.05, 1));
        sig = (sig * (1 + (fxPressure * 3))).tanh;
        Out.ar(out, Pan2.ar(sig, pan, vol * env * (1 - mute)));
    }).add;

    SynthDef(\ruvOilskin, { |out=0, freq=440, gate=1, vol=0.2, pan=0.35, mute=0, hpf=350, lpf=6500, rq=0.5, atk=0.03, dec=0.35, sus=0.65, rls=0.8, fxIridescence=0|
        var env, exc, reson, sig;
        env = EnvGen.kr(Env.adsr(atk, dec, sus, rls), gate, doneAction: 2);
        exc = WhiteNoise.ar * EnvGen.kr(Env.perc(0.001, 0.025));
        reson = CombL.ar(exc, 0.05, freq.max(30).reciprocal.clip(0.0001, 0.05), 0.25 + (fxIridescence * 2));
        sig = SinOsc.ar(freq * 2.71, 0, 0.18) + reson;
        sig = AllpassC.ar(sig, 0.02, (fxIridescence * 0.008) + 0.0005, 0.08);
        sig = RLPF.ar(HPF.ar(sig, hpf), lpf, rq.clip(0.05, 1));
        Out.ar(out, Pan2.ar(sig, pan, vol * env * (1 - mute)));
    }).add;

    SynthDef(\ruvSpace, { |inbus=0, out=0, delMix=0, verbMix=0|
        var dry, delayed, wet, sig;
        dry = In.ar(inbus, 2);
        delayed = CombL.ar(dry, 1, 0.37, 2.4);
        wet = FreeVerb2.ar(dry[0], dry[1], 1, 0.72, 0.3);
        sig = dry + (delayed * delMix) + (wet * verbMix);
        Out.ar(out, sig);
    }).add;
    SynthDef(\ruvSafety, { |in=0|
        var sig;
        sig = LeakDC.ar(In.ar(in, 2));
        ReplaceOut.ar(0, Limiter.ar(sig, 0.92, 0.01));
    }).add;
    s.sync;

    Synth.tail(~fxGroup, \ruvSpace, [\inbus, ~ruvAudio, \delMix, 0.0, \verbMix, 0.0]);
    Synth.tail(~masterGroup, \ruvSafety, [\in, 0]);
    ~ruvVoices = Array.fill(128, { List.new });

    MIDIdef.cc(\ruvCC, { |val, num|
        var norm;
        norm = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var ks, v;
                ks = key.asString;
                v = case
                    { ks.matchRegexp("lpf|hpf") } { norm.linexp(0, 1, 20, 18000) }
                    { ks.contains("rq") } { norm.linlin(0, 1, 1.0, 0.05) }
                    { ks.contains("pan") } { norm.linlin(0, 1, -1.0, 1.0) }
                    { ks.matchRegexp("atk|dec|sus|rls") } { norm.linexp(0, 1, 0.005, 5.0) }
                    { ks.matchRegexp("min|max") } { val }
                    { ks.contains("mute") } { if(val > 63, 1.0, 0.0) }
                    { ks.contains("vol") } { norm * 0.35 }
                    { true } { norm };
                ~ccVals[key] = v;
                if(~buses[key].notNil) { ~buses[key].set(v) };
            };
        };
    }, srcID: ~ruvUid);
    MIDIdef.noteOn(\ruvOn, { |vel, noteNum|
        var freq;
        freq = noteNum.midicps;
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) {
            ~ruvVoices[noteNum].add(Synth.head(~synthGroup, \ruvBathyal, [
                \out, ~ruvAudio, \freq, freq, \vol, ~buses[\vol1].asMap, \pan, ~buses[\pan1].asMap,
                \mute, ~buses[\mute1].asMap, \hpf, ~buses[\hpf1].asMap, \lpf, ~buses[\lpf1].asMap,
                \rq, ~buses[\rq1].asMap, \atk, ~buses[\atk1].asMap, \dec, ~buses[\dec1].asMap,
                \sus, ~buses[\sus1].asMap, \rls, ~buses[\rls1].asMap, \fxPressure, ~buses[\fxPressure].asMap
            ]));
        };
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) {
            ~ruvVoices[noteNum].add(Synth.head(~synthGroup, \ruvOilskin, [
                \out, ~ruvAudio, \freq, freq, \vol, ~buses[\vol2].asMap, \pan, ~buses[\pan2].asMap,
                \mute, ~buses[\mute2].asMap, \hpf, ~buses[\hpf2].asMap, \lpf, ~buses[\lpf2].asMap,
                \rq, ~buses[\rq2].asMap, \atk, ~buses[\atk2].asMap, \dec, ~buses[\dec2].asMap,
                \sus, ~buses[\sus2].asMap, \rls, ~buses[\rls2].asMap, \fxIridescence, ~buses[\fxIridescence].asMap
            ]));
        };
    }, srcID: ~ruvUid);
    MIDIdef.noteOff(\ruvOff, { |vel, noteNum|
        ~ruvVoices[noteNum].do { |voice| voice.set(\gate, 0) };
        ~ruvVoices[noteNum].clear;
    }, srcID: ~ruvUid);
    MIDIdef.cc(\ruvPanic, { |val|
        if(val > 0) {
            ~ruvVoices.do { |voices| voices.do { |voice| voice.set(\gate, 0) }; voices.clear };
        };
    }, ccNum: ~cc[\panic] ? 119, srcID: ~ruvUid);

    defer {
        var screen, bounds, width, height, x, y, pages, bottom, pageButtons;
        ~mainWin.tryPerform(\close);
        screen = Window.availableBounds;
        width = 720;
        height = (screen.height - 60).min(780);
        x = screen.left + ((screen.width - width) / 2);
        y = screen.top + ((screen.height - height) / 2);
        ~mainWin = Window("Ruvettus pretiosus — bathyal instrument", Rect(x, y, width, height), scroll: true);
        ~ui = IdentityDictionary.new;
        pages = List.new;
        pageButtons = List.new;
        ~zoneMeta.do { |zm, idx|
            var page, title, row, col, key, label, widget, spec;
            page = CompositeView(~mainWin, Rect(10, 42, width - 30, height - 132));
            pages.add(page);
            page.visible = (idx == 0);
            title = StaticText(page, Rect(12, 6, 550, 24)).string_(zm[\title]);
            zm[\keys].do { |param, k|
                row = (k / 3).floor;
                col = k % 3;
                label = param.asString ++ "  CC" ++ ~cc[param].asString;
                spec = case
                    { param.asString.contains("min") } { [0, 127, \linear, 1, 0] }
                    { param.asString.contains("max") } { [0, 127, \linear, 1, 127] }
                    { param.asString.contains("pan") } { [-1, 1, \linear, 0.01, ~ccVals[param]] }
                    { param.asString.contains("vol") } { [0, 0.35, \linear, 0.005, ~ccVals[param]] }
                    { param.asString.contains("mute") } { [0, 1, \linear, 1, ~ccVals[param]] }
                    { param.asString.contains("hpf") } { [20, 18000, \exp, 1, ~ccVals[param]] }
                    { param.asString.contains("lpf") } { [20, 18000, \exp, 1, ~ccVals[param]] }
                    { param.asString.contains("rq") } { [0.05, 1, \linear, 0.01, ~ccVals[param]] }
                    { param.asString.matchRegexp("atk|dec|sus|rls") } { [0.005, 5, \exp, 0.01, ~ccVals[param]] }
                    { true } { [0, 1, \linear, 0.01, ~ccVals[param]] };
                widget = EZSlider(page, Rect(12 + (col * 225), 42 + (row * 76), 210, 62), label, spec, { |sl|
                    ~ccVals[param] = sl.value;
                    ~buses[param].set(sl.value);
                }, ~ccVals[param], labelWidth: 115, numberWidth: 55);
                ~ui[param] = widget;
            };
            pageButtons.add(Button(~mainWin, Rect(12 + (idx * 170), 8, 160, 28))
                .states_([[zm[\title]]]
                ).action_({ pages.do { |pg| pg.visible = false }; page.visible = true }));
        };
        bottom = CompositeView(~mainWin, Rect(10, height - 76, width - 30, 60));
        EZSlider(bottom, Rect(4, 0, 220, 52), "Delay wet", [0, 1, \linear, 0.01, 0], { |sl|
            ~ccVals[\delMix] = sl.value;
            ~buses[\delMix].set(sl.value);
        }, 0);
        EZSlider(bottom, Rect(235, 0, 220, 52), "Reverb wet", [0, 1, \linear, 0.01, 0], { |sl|
            ~ccVals[\verbMix] = sl.value;
            ~buses[\verbMix].set(sl.value);
        }, 0);
        Button(bottom, Rect(480, 7, 190, 40)).states_([["PANIC (ALL OFF)", Color.white, Color.red]])
            .action_({ ~ruvVoices.do { |voices| voices.do { |voice| voice.set(\gate, 0) }; voices.clear } });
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


// Source: session_2026-11-18_18-41-04
// MODE: design
// THEME: Finalize todas as camadas dentro de uma caverna.
(
~cc = (
    vol1: 10, pan1: 11, mute1: 12, min1: 13, max1: 14, hpf1: 15, lpf1: 16, rq1: 17, atk1: 18, dec1: 19, sus1: 20, rls1: 21, fx1: 22,
    vol2: 30, pan2: 31, mute2: 32, min2: 33, max2: 34, hpf2: 35, lpf2: 36, rq2: 37, atk2: 38, dec2: 39, sus2: 40, rls2: 41, fx2: 42,
    vol3: 50, pan3: 51, mute3: 52, min3: 53, max3: 54, hpf3: 55, lpf3: 56, rq3: 57, atk3: 58, dec3: 59, sus3: 60, rls3: 61, fx3: 62,
    delMix: 70, delTime: 71, delFb: 72, verbMix: 73, verbRoom: 74, verbDamp: 75, panic: 123
);

MIDIClient.init;
if(MIDIClient.initialized.not) { MIDIClient.init };
~myInDevice = MIDIClient.sources.detect { |src|
    var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
    label.contains("loopmidi")
} ?? {
    MIDIClient.sources.detect { |src|
        var label = (src.device.asString ++ " " ++ src.name.asString).toLower;
        label.contains("beatstep") and: { label.contains("midiin2").not } and: { label.contains("midiin 2").not }
    }
} ?? {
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

if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    ("MIDI IN connected to: " ++ ~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
    ~myUid = ~myInDevice.uid;
} {
    "Warning: No MIDI input devices detected.".warn;
    ~myUid = nil;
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


// Source: session_2026-11-24_11-47-28
// MODE: design
// THEME: Ah! plangentes violões dormentes, mornos, soluços ao luar, choros ao vento... Tristes perfis, os mais vagos contornos, bocas murmurejantes de lamento. Sutis ...
(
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
            d.contains("loopmidi").not
            and: { d.contains("microsoft").not }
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
    var vals, buses, notes, specs, controls, readouts, setValue;
    var noteOn, noteOff, panic, voiceGroup, audioBus, sourceID, midiLabel;

    ~ccVals = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    vals = ~ccVals;
    ~buses = IdentityDictionary.new;
    buses = ~buses;
    vals.keysValuesDo { |k, v|
        buses[k] = Bus.control(s, 1).set(v);
    };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    voiceGroup = ~synthGroup;
    audioBus = ~masterBus;
    sourceID = ~myUid;
    midiLabel = if(~myInDevice.notNil) {
        (~myInDevice.device ? "") ++ " / " ++ (~myInDevice.name ? "")
    } {
        "Omni / available MIDI inputs"
    };

    // Zone 1: warm, weeping strings; velocity opens the wooden body.
    SynthDef(\zone1Voice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, attack, pitch, string, body, sig;
        env = EnvGen.kr(Env.adsr(0.006, 0.75, 0.52, 1.6), gate, doneAction: 2);
        attack = EnvGen.kr(Env.perc(0.001, 0.025));
        pitch = (freq * SinOsc.kr(4.7, Rand(0, 6.28)).range(0.9985, 1.0015)).clip(25, 12000);
        string = Pluck.ar(
            WhiteNoise.ar(0.55) * attack,
            Impulse.kr(0), 0.05, pitch.reciprocal,
            5.5, (0.62 - (vel * 0.22)).clip(0.1, 0.8)
        );
        body = BPF.ar(string, [110, 205, 410], [0.25, 0.22, 0.3].clip(0.05, 1.0)).sum;
        sig = (string * 0.85) + (body * 0.65);
        sig = sig + (SinOsc.ar(pitch, 0, 0.10) * EnvGen.kr(Env.perc(0.004, 0.65)));
        sig = LPF.ar(sig, (lpf.lag(0.08) * (0.65 + vel)).clip(40, 18000));
        sig = HPF.ar(sig, hpf.lag(0.08).clip(40, 18000));
        Out.ar(out, Pan2.ar(LeakDC.ar(sig), pan.lag(0.08).clip(-1, 1),
            env * vel.pow(1.3) * vol.lag(0.05) * 0.85));
    }).add;

    // Zone 2: murmuring mouths and a faint silver harmonic in the wind.
    SynthDef(\zone2Voice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, pitch, source, vowels, breath, harmonic, sig;
        env = EnvGen.kr(Env.adsr(0.32, 0.8, 0.68, 2.8), gate, doneAction: 2);
        pitch = freq * SinOsc.kr(5.1, Rand(0, 6.28)).range(0.997, 1.003);
        source = Saw.ar(pitch * [0.998, 1.002]).sum * 0.18;
        vowels = BPF.ar(source,
            [
                SinOsc.kr(0.13).range(420, 610),
                SinOsc.kr(0.09, 1).range(1050, 1450),
                SinOsc.kr(0.07, 2).range(2200, 2700)
            ].clip(40, 18000),
            [0.17, 0.12, 0.1].clip(0.05, 1.0)
        ).sum * 2.2;
        breath = BPF.ar(PinkNoise.ar(0.12), 1600, 0.45.clip(0.05, 1.0));
        harmonic = SinOsc.ar(pitch * 2.001, 0, 0.10)
            + SinOsc.ar(pitch, 0, 0.12);
        sig = (vowels + breath + harmonic) * SinOsc.kr(0.8).range(0.86, 1);
        sig = LPF.ar(sig, lpf.lag(0.1).clip(40, 18000));
        sig = HPF.ar(sig, hpf.lag(0.1).clip(40, 18000));
        Out.ar(out, Pan2.ar(sig, pan.lag(0.08).clip(-1, 1),
            env * vel.pow(1.15) * vol.lag(0.05) * 0.7));
    }).add;

    // Only this instrument enters this chain; existing session layers are untouched.
    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echoes, wet, mix, decay, sig;
        dry = In.ar(inBus, 2);
        mix = fxMix.lag(0.12).clip(0, 1);
        decay = fxDecay.lag(0.2).clip(0.2, 8);
        echoes = CombC.ar(dry, 0.5, [0.281, 0.367], decay) * 0.32;
        wet = FreeVerb2.ar(
            dry[0] + echoes[0], dry[1] + echoes[1],
            1, decay.linlin(0.2, 8, 0.45, 0.95).clip(0, 1), 0.58
        );
        wet = LPF.ar(wet + echoes, 6200);
        sig = (dry * (1 - mix)) + (wet * mix);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, audioBus.index, \out, 0,
        \fxMix, buses[\fxMix].asMap,
        \fxDecay, buses[\fxDecay].asMap
    ]);

    ~notes = Array.fill(2, { |zone| Array.newClear(128) });
    notes = ~notes;
    controls = IdentityDictionary.new;
    readouts = IdentityDictionary.new;
    specs = IdentityDictionary.new;
    [\vol1, \vol2, \fxMix].do { |k, i|
        specs[k] = ControlSpec(0, 1, \lin);
    };
    [\lpf1, \lpf2].do { |k, i|
        specs[k] = ControlSpec(100, 18000, \exp);
    };
    [\hpf1, \hpf2].do { |k, i|
        specs[k] = ControlSpec(40, 4000, \exp);
    };
    [\pan1, \pan2].do { |k, i|
        specs[k] = ControlSpec(-1, 1, \lin);
    };
    [\min1, \max1, \min2, \max2].do { |k, i|
        specs[k] = ControlSpec(0, 127, \lin, 1);
    };
    specs[\fxDecay] = ControlSpec(0.2, 8, \exp);

    setValue = { |key, value|
        var mapped;
        mapped = specs[key].constrain(value);
        vals[key] = mapped;
        buses[key].set(mapped);
        {
            if(controls[key].notNil) {
                controls[key].value_(specs[key].unmap(mapped));
                readouts[key].string_(mapped.round(0.01).asString);
            };
        }.defer;
    };

    noteOff = { |vel, num, chan, src|
        var identity;
        identity = src.asString ++ ":" ++ chan.asString;
        notes.do { |zoneNotes, zone|
            var held, node;
            held = zoneNotes[num];
            if(held.notNil) {
                node = held.removeAt(identity);
                if(node.notNil) { node.set(\gate, 0); };
            };
        };
    };

    noteOn = { |vel, num, chan, src|
        var identity;
        identity = src.asString ++ ":" ++ chan.asString;
        if(vel == 0) {
            noteOff.value(vel, num, chan, src);
        } {
            // A retrigger releases the previous voice, including after a range edit.
            noteOff.value(0, num, chan, src);
            2.do { |zone|
                var suffix, low, high, held, defName;
                suffix = (zone + 1).asString;
                low = vals[("min" ++ suffix).asSymbol];
                high = vals[("max" ++ suffix).asSymbol];
                if((num >= low) and: { num <= high }) {
                    held = notes[zone][num];
                    if(held.isNil) {
                        held = Dictionary.new;
                        notes[zone][num] = held;
                    };
                    defName = [\zone1Voice, \zone2Voice][zone];
                    held[identity] = Synth.head(voiceGroup, defName, [
                        \out, audioBus.index,
                        \freq, num.midicps, \vel, vel / 127,
                        \vol, buses[("vol" ++ suffix).asSymbol].asMap,
                        \lpf, buses[("lpf" ++ suffix).asSymbol].asMap,
                        \hpf, buses[("hpf" ++ suffix).asSymbol].asMap,
                        \pan, buses[("pan" ++ suffix).asSymbol].asMap
                    ]);
                };
            };
        };
    };

    panic = {
        notes.do { |zoneNotes, zone|
            zoneNotes.do { |held, num|
                if(held.notNil) {
                    held.values.do { |node, i| node.set(\gate, 0); };
                    held.clear;
                };
            };
        };
    };

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        noteOn.value(vel, num, chan, src);
    }, srcID: sourceID);
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        noteOff.value(vel, num, chan, src);
    }, srcID: sourceID);
    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        if((ccNum == 123) or: { ccNum == 120 }) { panic.value; };
        ~cc.keysValuesDo { |key, number|
            if(ccNum == number) {
                setValue.value(key, specs[key].map(val / 127));
            };
        };
    }, srcID: sourceID);

    {
        var win, pages, titles, pageKeys, labels, background, foreground, accent;
        background = Color.fromHexString("#1A1A24");
        foreground = Color.fromHexString("#DDDDE8");
        accent = Color.fromHexString("#9EADD8");
        titles = ["I  Violões dormentes", "II  Bocas de lamento", "III  Rua ao luar"];
        pageKeys = [
            [\vol1, \lpf1, \hpf1, \pan1, \min1, \max1],
            [\vol2, \lpf2, \hpf2, \pan2, \min2, \max2],
            [\fxMix, \fxDecay]
        ];
        labels = (
            vol1: "Warm strings / level", lpf1: "Moonlit brightness",
            hpf1: "Wood / low cut", pan1: "Position",
            min1: "Lowest MIDI note", max1: "Highest MIDI note",
            vol2: "Murmuring choir / level", lpf2: "Veil / brightness",
            hpf2: "Wind / low cut", pan2: "Position",
            min2: "Lowest MIDI note", max2: "Highest MIDI note",
            fxMix: "Distance / wet mix", fxDecay: "Echo memory / seconds"
        );

        ~mainWin = Window("Violões chorosos — moonlit lament", Rect(100, 100, 620, 360));
        win = ~mainWin;
        win.background_(background);
        StaticText(win, Rect(18, 8, 584, 25))
            .string_("CORDAS VIVAS  /  two overlapping MIDI zones")
            .stringColor_(foreground);
        StaticText(win, Rect(18, 34, 584, 20))
            .string_("MIDI: " ++ midiLabel)
            .stringColor_(accent);

        pages = Array.fill(3, { |pageIndex|
            var page;
            page = CompositeView(win, Rect(12, 96, 596, 216));
            page.background_(background);
            pageKeys[pageIndex].do { |key, row|
                var y, ccText;
                y = row * 35;
                ccText = if(~cc[key].notNil) { "  CC " ++ ~cc[key] } { "" };
                StaticText(page, Rect(6, y + 4, 220, 24))
                    .string_(labels[key] ++ ccText)
                    .stringColor_(foreground);
                controls[key] = Slider(page, Rect(230, y + 5, 264, 22))
                    .value_(specs[key].unmap(vals[key]))
                    .action_({ |slider|
                        setValue.value(key, specs[key].map(slider.value));
                    });
                readouts[key] = StaticText(page, Rect(505, y + 4, 82, 24))
                    .string_(vals[key].round(0.01).asString)
                    .stringColor_(accent);
            };
            if(pageIndex == 2) {
                StaticText(page, Rect(6, 91, 574, 76))
                    .string_("Strings: MIDI 24–84   /   Murmurs: MIDI 36–96\nOverlapping notes blend both voices. All MIDI channels accepted.\nRange edits affect new notes. Release notes normally to hear their tails.")
                    .stringColor_(foreground);
            };
            page.visible_(pageIndex == 0);
            page;
        });

        titles.do { |title, index|
            Button(win, Rect(18 + (index * 198), 63, 190, 27))
                .states_([[title, foreground, Color.fromHexString("#303044")]])
                .action_({ |button|
                    pages.do { |page, pIdx| page.visible_(pIdx == index); };
                });
        };

        Button(win, Rect(18, 321, 160, 26))
            .states_([["Audition / hold", foreground, Color.fromHexString("#303044")]])
            .mouseDownAction_({ |view, x, y, modifiers, buttonNumber, clickCount|
                noteOn.value(94, 60, 0, -1);
            })
            .mouseUpAction_({ |view, x, y, modifiers, buttonNumber|
                noteOff.value(0, 60, 0, -1);
            });
        Button(win, Rect(190, 321, 140, 26))
            .states_([["Release all notes", foreground, Color.fromHexString("#403044")]])
            .action_({ |button| panic.value; });
        StaticText(win, Rect(345, 322, 260, 23))
            .string_("No sequencer — play softly, let it linger.")
            .stringColor_(accent);
        win.front;
    }.defer;
});
)


// Source: session_2026-11-29_17-09-37
// MODE: design
// THEME: Cara Maria Tereza, obrigada por ter lido Dias de Abandono. Não acho que arte, como a senhora diz, possa prescindir de seu artílice.
(
// Dias de Abandono: a presença de quem escreve.
// Zona 1: cordas íntimas e tensas. Zona 2: tinta, voz e ressonância.
// As camadas já em execução permanecem intactas.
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
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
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
        var env, breath, drift, sig, cutoff;
        env = EnvGen.kr(Env.adsr(0.12, 0.65, 0.68, 1.7), gate, doneAction: 2);
        breath = EnvGen.kr(Env.perc(0.035, 1.4));
        drift = SinOsc.kr(4.7, Rand(0, 6.28)).range(0.998, 1.002);
        sig = Mix(Saw.ar(freq * drift * [0.996, 1, 1.005])) * 0.20;
        sig = sig + (SinOsc.ar(freq * 0.5) * 0.15);
        sig = sig + (BPF.ar(PinkNoise.ar(0.07), (freq * 3).clip(40, 18000), 0.4.clip(0.05, 1)) * breath);
        cutoff = (Lag.kr(lpf, 0.12) * (0.55 + (env * 0.45)) * (0.6 + vel)).clip(40, 18000);
        sig = RLPF.ar(sig, cutoff, 0.48.clip(0.05, 1));
        sig = HPF.ar(sig, Lag.kr(hpf, 0.12).clip(40, 18000));
        sig = sig + (DelayC.ar(sig, 0.04, SinOsc.kr(0.23).range(0.009, 0.016)) * 0.18);
        Out.ar(out, Pan2.ar(sig * env * vel * Lag.kr(vol, 0.08) * 0.32, Lag.kr(pan, 0.08).clip(-1, 1)));
    }).add;

    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, ink, mod, sig;
        env = EnvGen.kr(Env.adsr(0.009, 0.9, 0.28, 2.2), gate, doneAction: 2);
        ink = EnvGen.kr(Env.perc(0.004, 0.8));
        mod = SinOsc.ar(freq * 2.01) * freq * (0.08 + (ink * vel * 1.7));
        sig = SinOsc.ar(freq + mod) * 0.65;
        sig = sig + (SinOsc.ar(freq * 3.003, 0, 0.14) * ink);
        sig = sig + (BPF.ar(WhiteNoise.ar(0.045), (freq * 5).clip(40, 18000), 0.25.clip(0.05, 1)) * ink);
        sig = LPF.ar(sig, Lag.kr(lpf, 0.10).clip(40, 18000));
        sig = HPF.ar(sig, Lag.kr(hpf, 0.10).clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel.sqrt * Lag.kr(vol, 0.08) * 0.27, Lag.kr(pan, 0.08).clip(-1, 1)));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echo, wet, sig, decay, mix;
        dry = In.ar(inBus, 2);
        decay = Lag.kr(fxDecay, 0.2).clip(0.2, 8);
        mix = Lag.kr(fxMix, 0.1).clip(0, 1);
        echo = CombC.ar(dry, 0.5, [0.31, 0.43], decay) * 0.28;
        wet = FreeVerb2.ar(dry[0] + echo[0], dry[1] + echo[1], 1,
            decay.linlin(0.2, 8, 0.35, 0.94), 0.5);
        wet = LPF.ar(wet, 6500.clip(40, 18000));
        sig = (dry * (1 - mix)) + (wet * mix);
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { |i| Array.newClear(128) });
    ~zoneKeys = [
        [\vol1, \lpf1, \hpf1, \pan1, \min1, \max1],
        [\vol2, \lpf2, \hpf2, \pan2, \min2, \max2]
    ];
    ~releaseNote = { |num|
        2.do { |z|
            if(~notes[z][num].notNil) {
                ~notes[z][num].set(\gate, 0);
                ~notes[z][num] = nil;
            };
        };
    };
    ~playNote = { |vel, num|
        ~releaseNote.value(num);
        if(vel > 0) {
            2.do { |z|
                var keys = ~zoneKeys[z];
                if((num >= ~ccVals[keys[4]]) and: { num <= ~ccVals[keys[5]] }) {
                    ~notes[z][num] = Synth.head(~synthGroup, [\zone1Voice, \zone2Voice][z], [
                        \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                        \vol, ~buses[keys[0]].asMap, \lpf, ~buses[keys[1]].asMap,
                        \hpf, ~buses[keys[2]].asMap, \pan, ~buses[keys[3]].asMap
                    ]);
                };
            };
        };
    };
    ~pages = [
        [
            [\vol1, "Presença / volume (CC 7)", 0, 0.8, \lin],
            [\lpf1, "Luz / passa-baixas (CC 74)", 40, 18000, \exp],
            [\hpf1, "Distância / passa-altas (CC 75)", 40, 18000, \exp],
            [\pan1, "Posição (CC 10)", -1, 1, \lin],
            [\min1, "Nota mínima", 0, 127, \lin],
            [\max1, "Nota máxima", 0, 127, \lin]
        ], [
            [\vol2, "Escrita / volume (CC 20)", 0, 0.8, \lin],
            [\lpf2, "Brilho / passa-baixas (CC 21)", 40, 18000, \exp],
            [\hpf2, "Papel / passa-altas (CC 22)", 40, 18000, \exp],
            [\pan2, "Posição (CC 23)", -1, 1, \lin],
            [\min2, "Nota mínima", 0, 127, \lin],
            [\max2, "Nota máxima", 0, 127, \lin]
        ], [
            [\fxMix, "Memória / mistura (CC 91)", 0, 1, \lin],
            [\fxDecay, "Persistência / segundos (CC 92)", 0.2, 8, \exp]
        ]
    ];
    ~specs = IdentityDictionary.new;
    ~sliders = IdentityDictionary.new;
    ~readouts = IdentityDictionary.new;
    ~pages.do { |page, pIdx|
        page.do { |item, i|
            ~specs[item[0]] = ControlSpec(item[2], item[3], item[4],
                if(i >= 4) { 1 } { 0 });
        };
    };
    ~setParam = { |k, value|
        ~ccVals[k] = value;
        ~buses[k].set(value);
    };
    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        ~playNote.value(vel, num);
    }, srcID: ~myUid);
    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        ~releaseNote.value(num);
    }, srcID: ~myUid);
    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        ~cc.keysValuesDo { |k, number|
            if(number == ccNum) {
                var value = ~specs[k].map(val / 127);
                ~setParam.value(k, value);
                defer {
                    if(~mainWin.notNil and: { ~mainWin.isClosed.not }) {
                        ~sliders[k].value_(~specs[k].unmap(value));
                        ~readouts[k].string_(value.round(0.01).asString);
                    };
                };
            };
        };
    }, srcID: ~myUid);

    defer {
        var panels, bg, fg;
        bg = Color.fromHexString("#1A1A24");
        fg = Color.fromHexString("#E5DDCF");
        ~mainWin = Window("Dias de Abandono — arte e artífice", Rect(100, 100, 620, 360)).front;
        ~mainWin.view.background_(bg);
        StaticText(~mainWin, Rect(18, 10, 580, 25))
            .string_("A arte guarda a presença de quem a faz.  •  MIDI polifônico")
            .stringColor_(fg);
        panels = Array.fill(3, { |pIdx|
            CompositeView(~mainWin, Rect(12, 78, 596, 222)).background_(bg).visible_(pIdx == 0);
        });
        ["1 · Presença", "2 · Escrita", "3 · Memória"].do { |title, pIdx|
            Button(~mainWin, Rect(18 + (pIdx * 196), 42, 188, 27))
                .states_([[title, fg, Color.fromHexString("#353545")]])
                .action_({ |button|
                    panels.do { |panel, i| panel.visible_(i == pIdx); };
                });
        };
        ~pages.do { |page, pIdx|
            page.do { |item, i|
                var k, spec, y;
                k = item[0]; spec = ~specs[k]; y = i * 35;
                StaticText(panels[pIdx], Rect(6, y, 260, 27))
                    .string_(item[1]).stringColor_(fg);
                ~readouts[k] = StaticText(panels[pIdx], Rect(520, y, 70, 27))
                    .string_(~ccVals[k].round(0.01).asString).stringColor_(fg);
                ~sliders[k] = Slider(panels[pIdx], Rect(265, y + 4, 245, 20))
                    .value_(spec.unmap(~ccVals[k]))
                    .action_({ |slider|
                        var value = spec.map(slider.value);
                        ~setParam.value(k, value);
                        ~readouts[k].string_(value.round(0.01).asString);
                    });
            };
        };
        // Alternativa sem hardware: botões de nota sustentada, ligar/desligar.
        [60, 67, 72].do { |num, i|
            Button(~mainWin, Rect(18 + (i * 125), 310, 118, 28))
                .states_([["Ouvir " ++ num, fg, bg], ["Soltar " ++ num, bg, fg]])
                .action_({ |button|
                    if(button.value == 1) { ~playNote.value(85, num); } { ~releaseNote.value(num); };
                });
        };
        StaticText(~mainWin, Rect(400, 308, 205, 35)).stringColor_(fg)
            .string_(if(~myInDevice.notNil) { ~myInDevice.name } { "MIDI omni / audição local" });
    };
});
)


// Source: session_2026-11-29_17-13-59
// MODE: design
// THEME: Faça com que as sequências de bateria e as notas de baixo fiquem mais rápidas e atonais.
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
});
}.value;
)


// Source: session_2026-11-29_17-13-59
// MODE: design
// THEME: Alegria na chuva. Wax acrílico sobre linho. 152,5 por 127.
(
{
var cc, vals, buses, masterBus, voiceGroup, fxGroup, masterFx, notes;
var device, uid, voiceNames, fxName, token, specs, sliders, labels;
var setParam, releaseNote, playNote, win, pages, bg, ink, accent;

cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
vals = (
    vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
    vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
    fxMix: 0.25, fxDecay: 2.5
);
// Unique names and captured resources leave existing composition layers untouched.
token = UniqueID.next.asString;
voiceNames = [("rainWaxVoice" ++ token).asSymbol, ("rainLinenVoice" ++ token).asSymbol];
fxName = ("rainJoyFx" ++ token).asSymbol;
sliders = IdentityDictionary.new;
labels = IdentityDictionary.new;
specs = [
    [\vol1, "Wax / volume — CC 7", 0, 0.8, \lin, 0],
    [\lpf1, "Pigment / low-pass — CC 74", 40, 18000, \exp, 0],
    [\hpf1, "Transparency / high-pass — CC 75", 40, 18000, \exp, 0],
    [\pan1, "Canvas position — CC 10", -1, 1, \lin, 0],
    [\min1, "Lowest MIDI note", 0, 127, \lin, 1],
    [\max1, "Highest MIDI note", 0, 127, \lin, 1],
    [\vol2, "Rain / volume — CC 20", 0, 0.8, \lin, 0],
    [\lpf2, "Sparkle / low-pass — CC 21", 40, 18000, \exp, 0],
    [\hpf2, "Droplet clarity / high-pass — CC 22", 40, 18000, \exp, 0],
    [\pan2, "Rain position — CC 23", -1, 1, \lin, 0],
    [\min2, "Lowest MIDI note", 0, 127, \lin, 1],
    [\max2, "Highest MIDI note", 0, 127, \lin, 1],
    [\fxMix, "Wet canvas — CC 91", 0, 1, \lin, 0],
    [\fxDecay, "Rain trails / seconds — CC 92", 0.2, 8, \exp, 0]
];

MIDIClient.init;
device = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    uid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
device = if(~scPreferredMidiUid.notNil) {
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
    if(device.isNil and: { ~scPreferredMidiLabel.notNil }) {
        device = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(device.isNil) {
        device = MIDIClient.sources.detect { |src|
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not }
            and: { d.contains("wavetable").not }
        };
    };
    if(device.isNil) {
        device = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(device.isNil and: { MIDIClient.sources.notEmpty }) {
        device = MIDIClient.sources.first;
    };
    if(device.notNil) {
        try {
            try { MIDIIn.connect(0, device); } {};
            uid = device.uid;
        } {
            MIDIIn.connectAll;
            uid = nil;
        };
    } {
        MIDIIn.connectAll;
        uid = nil;
    };
};

s.waitForBoot({
    buses = IdentityDictionary.new;
    vals.keysValuesDo { |k, v| buses[k] = Bus.control(s, 1).set(v) };
    masterBus = Bus.audio(s, 2);
    voiceGroup = Group.new(s);
    fxGroup = Group.after(voiceGroup);
    // Each pitch holds separate channel entries: overlapping MIDI channels are independent.
    notes = Array.fill(2, { |z|
        Array.fill(128, { |n| IdentityDictionary.new })
    });

    SynthDef(voiceNames[0], { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0|
        var env, bloom, wobble, wax, linen, sig;
        env = EnvGen.kr(Env.adsr(0.045, 0.35, 0.65, 1.3), gate, doneAction: 2);
        bloom = EnvGen.kr(Env.adsr(0.02, 0.7, 0.22, 0.8), gate);
        wobble = SinOsc.kr(4.3, Rand(0, 6.28)).range(0.998, 1.002);
        wax = Mix(VarSaw.ar(freq * wobble * [0.997, 1, 1.004], 0, 0.36)) * 0.22;
        wax = (wax * (1.3 + (vel * 1.2))).tanh;
        linen = BPF.ar(PinkNoise.ar(0.035), (freq * 3).clip(40, 18000), 0.5.clip(0.05, 1));
        sig = wax + linen + SinOsc.ar(freq, 0, 0.15);
        sig = RLPF.ar(sig, (lpf.lag(0.08) * (0.55 + bloom)).clip(40, 18000), 0.6.clip(0.05, 1));
        sig = HPF.ar(sig, hpf.lag(0.08).clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel.sqrt * vol.lag(0.05) * 0.28, pan.lag(0.08)));
    }).add;

    SynthDef(voiceNames[1], { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0|
        var env, strike, mod, drops, shimmer, sig;
        env = EnvGen.kr(Env.adsr(0.006, 0.85, 0.3, 1.8), gate, doneAction: 2);
        strike = EnvGen.kr(Env.perc(0.002, 0.65));
        mod = SinOsc.ar(freq * 2.01, 0, freq * strike * (0.35 + vel));
        drops = SinOsc.ar(freq + mod, 0, 0.5);
        shimmer = SinOsc.ar(freq * 3.005, 0, 0.13) * (0.2 + strike);
        sig = drops + shimmer;
        sig = sig + (BPF.ar(WhiteNoise.ar(0.1), (freq * 5).clip(40, 18000), 0.3.clip(0.05, 1)) * strike);
        sig = LPF.ar(sig, lpf.lag(0.08).clip(40, 18000));
        sig = HPF.ar(sig, hpf.lag(0.08).clip(40, 18000));
        Out.ar(out, Pan2.ar(sig * env * vel * vol.lag(0.05) * 0.3, pan.lag(0.08)));
    }).add;

    SynthDef(fxName, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, trails, wet, sig, decay;
        dry = In.ar(inBus, 2);
        decay = fxDecay.lag(0.15).clip(0.2, 8);
        trails = CombC.ar(dry, 0.5, [0.191, 0.257], decay) * 0.32;
        wet = FreeVerb2.ar(dry[0] + trails[0], dry[1] + trails[1],
            1, decay.linlin(0.2, 8, 0.25, 0.92), 0.42);
        wet = LPF.ar(wet, 10500);
        sig = (dry * (1 - fxMix.lag(0.1).clip(0, 1)))
            + (wet * fxMix.lag(0.1).clip(0, 1));
        Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
    }).add;
    s.sync;
    masterFx = Synth.tail(fxGroup, fxName, [
        \inBus, masterBus.index, \out, 0,
        \fxMix, buses[\fxMix].asMap, \fxDecay, buses[\fxDecay].asMap
    ]);

    setParam = { |key, value|
        var entry, spec, v;
        entry = specs.detect { |item| item[0] == key };
        spec = ControlSpec(entry[2], entry[3], entry[4], entry[5]);
        v = spec.constrain(value);
        vals[key] = v;
        buses[key].set(v);
        defer {
            if(sliders[key].notNil) {
                sliders[key].value = spec.unmap(v);
                labels[key].string = entry[1] ++ "    " ++ v.round(0.01).asString;
            };
        };
    };
    releaseNote = { |num, chan|
        notes.do { |zone, z|
            var node;
            node = zone[num].removeAt(chan);
            if(node.notNil) { node.set(\gate, 0) };
        };
    };
    playNote = { |vel, num, chan|
        releaseNote.value(num, chan);
        if(vel > 0) {
            2.do { |z|
                var suffix, lo, hi, key;
                suffix = (z + 1).asString;
                key = { |stem| (stem ++ suffix).asSymbol };
                lo = vals[key.value("min")];
                hi = vals[key.value("max")];
                if((num >= lo) and: { num <= hi }) {
                    notes[z][num][chan] = Synth.head(voiceGroup, voiceNames[z], [
                        \out, masterBus.index, \freq, num.midicps, \vel, vel / 127,
                        \vol, buses[key.value("vol")].asMap,
                        \lpf, buses[key.value("lpf")].asMap,
                        \hpf, buses[key.value("hpf")].asMap,
                        \pan, buses[key.value("pan")].asMap
                    ]);
                };
            };
        };
    };
    MIDIdef.noteOn(("rainOn" ++ token).asSymbol, { |vel, num, chan, src|
        playNote.value(vel, num, chan);
    }, srcID: uid);
    MIDIdef.noteOff(("rainOff" ++ token).asSymbol, { |vel, num, chan, src|
        releaseNote.value(num, chan);
    }, srcID: uid);
    MIDIdef.cc(("rainCC" ++ token).asSymbol, { |val, ccNum, chan, src|
        cc.keysValuesDo { |key, number|
            var entry, spec;
            if(number == ccNum) {
                entry = specs.detect { |item| item[0] == key };
                spec = ControlSpec(entry[2], entry[3], entry[4], entry[5]);
                setParam.value(key, spec.map(val / 127));
            };
        };
    }, srcID: uid);

    ~rainJoyDesign = (
        values: vals, buses: buses, masterBus: masterBus,
        voiceGroup: voiceGroup, fxGroup: fxGroup, masterFx: masterFx,
        notes: notes, midiUid: uid
    );
    defer {
        bg = Color.fromHexString("#1A1A24");
        ink = Color.fromHexString("#E8E5DC");
        accent = Color.fromHexString("#53C9C0");
        win = Window("Alegria na chuva — Wax acrílico sobre linho — 152,5 × 127",
            Rect(100, 100, 620, 360)).front;
        win.view.background = bg;
        StaticText(win, Rect(18, 10, 584, 24))
            .string_("ALEGRIA NA CHUVA  /  play MIDI • overlapping zones layer")
            .stringColor_(ink);
        pages = Array.fill(3, { |p|
            CompositeView(win, Rect(12, 78, 596, 270)).background_(bg)
        });
        ["1 · Wax & linen", "2 · Joyful rain", "3 · Master trails"].do { |title, p|
            Button(win, Rect(18 + (p * 196), 42, 188, 26))
                .states_([[title, ink, Color.fromHexString("#343449")]])
                .action_({ |button|
                    pages.do { |page, j| page.visible = (j == p) };
                });
        };
        specs.do { |entry, i|
            var key, spec, pageIdx, row, label, slider;
            key = entry[0];
            spec = ControlSpec(entry[2], entry[3], entry[4], entry[5]);
            pageIdx = if(i < 6) { 0 } { if(i < 12) { 1 } { 2 } };
            row = if(i < 12) { i % 6 } { i - 12 };
            label = StaticText(pages[pageIdx], Rect(6, row * 42, 570, 18))
                .string_(entry[1] ++ "    " ++ vals[key].round(0.01).asString)
                .stringColor_(ink);
            slider = Slider(pages[pageIdx], Rect(6, (row * 42) + 20, 570, 18))
                .knobColor_(accent).value_(spec.unmap(vals[key]))
                .action_({ |view| setParam.value(key, spec.map(view.value)) });
            sliders[key] = slider;
            labels[key] = label;
        };
        StaticText(pages[2], Rect(6, 110, 570, 90))
            .string_("Warm wax blooms under bright FM droplets.\nHold chords for linen; tap keys for splashes.\nZone bounds are inclusive; min > max disables that zone.\nHardware MIDI preferred; virtual / omni fallback enabled.")
            .stringColor_(ink);
        pages.do { |page, p| page.visible = (p == 0) };
        ~rainJoyDesign[\window] = win;
    };
});
}.value;
)


// Source: session_2026-11-30_09-28-19
// MODE: design
// THEME: O 9 na quinta posição significa aperceber...
(
var n;

// ============================================================
// STEP 0: GLOBAL CONFIGURATION — independent namespace
// ============================================================

// Re-evaluation only cleans up this design.
if(~aperceber9Q.notNil) {
    if(~aperceber9Q[\cleanup].notNil) {
        ~aperceber9Q[\cleanup].value;
    };
};

n = ();
~aperceber9Q = n;

~cc = (
    vol: 20, pan: 21, mute: 22,
    min: 23, max: 24,
    atk: 25, dec: 26, sus: 27, rls: 28,
    hpf: 29, lpf: 30, resonance: 31,
    shimmerMix: 32,
    delayMix: 33, reverbMix: 34, reverbDecay: 35,
    masterVol: 36, page: 37,
    panic: 120
);
n[\cc] = ~cc.copy;

n[\specs] = (
    vol: ControlSpec(0, 0.3, \lin),
    pan: ControlSpec(-1, 1, \lin),
    mute: ControlSpec(0, 1, \lin, 1),
    min: ControlSpec(0, 127, \lin, 1),
    max: ControlSpec(0, 127, \lin, 1),
    atk: ControlSpec(0.001, 4, \exp),
    dec: ControlSpec(0.01, 6, \exp),
    sus: ControlSpec(0, 1, \lin),
    rls: ControlSpec(0.02, 10, \exp),
    hpf: ControlSpec(20, 18000, \exp),
    lpf: ControlSpec(20, 18000, \exp),
    resonance: ControlSpec(0, 1, \lin),
    shimmerMix: ControlSpec(0, 1, \lin),
    delayMix: ControlSpec(0, 1, \lin),
    reverbMix: ControlSpec(0, 1, \lin),
    reverbDecay: ControlSpec(0.2, 10, \exp),
    masterVol: ControlSpec(0, 1, \lin),
    page: ControlSpec(0, 127, \lin, 1),
    panic: ControlSpec(0, 1, \lin, 1)
);

// ============================================================
// STEP 1: SMART MIDI DISCOVERY
// ============================================================

MIDIClient.init;
MIDIClient.sources.do { |src, i|
    [i, src.device, src.name, src.uid].postln;
};

~myInDevice = nil;

if(~scPreferredMidiOmni != true) {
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
            var label;
            label = (
                if(src.device.isNil, "", src.device.asString)
                ++ " "
                ++ if(src.name.isNil, "", src.name.asString)
            );
            label.containsi(~scPreferredMidiLabel.asString);
        };
    };

    if(~myInDevice.isNil) {
        ~myInDevice = MIDIClient.sources.detect { |src|
            var label;
            label = (
                if(src.device.isNil, "", src.device.asString)
                ++ " "
                ++ if(src.name.isNil, "", src.name.asString)
            ).toLower;

            label.contains("loopmidi").not
            and: { label.contains("virtual").not }
            and: { label.contains("microsoft").not }
            and: { label.contains("wavetable").not }
            and: { label.contains("iac").not };
        };
    };
};

// ============================================================
// STEP 2: MIDI CONNECTION AND SOURCE LOCK
// ============================================================

if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~myUid = nil;
} {
    if(~myInDevice.notNil) {
        try {
            try { MIDIIn.connect(0, ~myInDevice); } {};
            ~myUid = ~myInDevice.uid;
        } {
            MIDIIn.connectAll;
            ~myUid = ~myInDevice.uid;
        };
    } {
        MIDIIn.connectAll;
        ~myUid = nil;
    };
};

n[\uid] = ~myUid;
n[\alive] = true;

// ============================================================
// STEP 3: SERVER, ROUTING, SYNTHESIS AND PERFORMANCE
// ============================================================

s.options.memSize = s.options.memSize.max(131072);

s.waitForBoot({
    if(n[\alive]) {

        // Conservative metallic level; first stereo position.
        ~ccVals = (
            vol: 0.02, pan: -0.75, mute: 0.0,
            min: 48, max: 96,
            atk: 0.02, dec: 0.4, sus: 0.15, rls: 2.4,
            hpf: 180, lpf: 6500, resonance: 0.1,
            shimmerMix: 0.0,
            delayMix: 0.0,
            reverbMix: 0.0,
            reverbDecay: 2.5,
            masterVol: 0.7,
            page: 0, panic: 0
        );
        n[\ccVals] = ~ccVals;

        n[\buses] = ();
        n[\ccVals].keysValuesDo { |key, value|
            if((key != \page) and: { key != \panic }) {
                n[\buses][key] = Bus.control(s, 1).set(value);
            };
        };

        n[\groupBus] = Bus.audio(s, 2);
        n[\reverbBus] = Bus.audio(s, 2);
        n[\masterBus] = Bus.audio(s, 2);

        ~synthGroup = Group.new(s);
        ~fxGroup = Group.after(~synthGroup);
        ~masterGroup = Group.after(~fxGroup);

        n[\synthGroup] = ~synthGroup;
        n[\fxGroup] = ~fxGroup;
        n[\masterGroup] = ~masterGroup;

        SynthDef(\aperceber9Q_voice, {
            |out=0, freq=440, gate=1, velocity=0.5,
            vol=0.02, pan=0, mute=0,
            atk=0.02, dec=0.4, sus=0.15, rls=2.4,
            hpf=180, lpf=6500, resonance=0.1, shimmerMix=0|
            var env, ratios, amplitudes, partials, dry, shifted, sig, rq;

            env = EnvGen.kr(
                Env.adsr(
                    atk.max(0.001), dec.max(0.01),
                    sus.clip(0, 1), rls.max(0.02)
                ),
                gate,
                doneAction: 2
            );

            ratios = [1, 2.01, 2.98, 4.03, 5, 6.02, 7.07, 8.01, 9.13];
            amplitudes = [1, 0.42, 0.25, 0.16, 0.11, 0.08, 0.06, 0.045, 0.03];

            partials = Array.fill(9, { |i|
                var damping;
                damping = EnvGen.kr(
                    Env([1, 0.35], [0.5 + ((8 - i) * 0.16)], \exp)
                );
                SinOsc.ar(
                    (freq * ratios[i]).clip(20, 18000),
                    0,
                    amplitudes[i] * damping
                );
            });

            dry = Mix(partials) / amplitudes.sum;
            shifted = FreqShift.ar(
                dry,
                (freq * 0.5) + SinOsc.kr(0.19, 0, 2)
            ) * 0.6;

            sig = (
                dry * (1 - shimmerMix.clip(0, 1))
            ) + (
                shifted * shimmerMix.clip(0, 1)
            );

            rq = (1 - (resonance.clip(0, 1) * 0.8)).clip(0.05, 1);
            sig = HPF.ar(sig, hpf.clip(20, 18000));
            sig = RLPF.ar(sig, lpf.clip(20, 18000), rq);
            sig = LeakDC.ar(sig);

            Out.ar(
                out,
                Pan2.ar(
                    sig,
                    pan.clip(-1, 1),
                    env * velocity.clip(0, 1)
                    * Lag.kr(vol, 0.03)
                    * (1 - mute.clip(0, 1))
                )
            );
        }).add;

        SynthDef(\aperceber9Q_delay, {
            |in=0, out=0, mix=0|
            var dry, wet, sig, amount;
            dry = In.ar(in, 2);
            amount = Lag.kr(mix.clip(0, 1), 0.05);

            // Fixed, conservative feedback; delayed signal only.
            wet = CombC.ar(dry, 0.25, 0.12, 0.35);
            sig = (dry * (1 - amount)) + (wet * amount);

            Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0) } { Pan2.ar(sig, 0) });
        }).add;

        SynthDef(\aperceber9Q_reverb, {
            |in=0, out=0, mix=0, decay=2.5|
            var dry, wet, sig, amount;
            dry = In.ar(in, 2);
            amount = Lag.kr(mix.clip(0, 1), 0.05);

            wet = GVerb.ar(
                (dry[0] + dry[1]) * 0.5,
                roomsize: 35,
                revtime: decay.clip(0.2, 10),
                damping: 0.65,
                inputbw: 0.7,
                spread: 15,
                drylevel: 0,
                earlyreflevel: 0,
                taillevel: 0.35,
                maxroomsize: 50
            );

            sig = (dry * (1 - amount)) + (wet * amount);
            Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0) } { Pan2.ar(sig, 0) });
        }).add;

        SynthDef(\aperceber9Q_master, {
            |in=0, out=0, gain=0.7|
            var sig;
            sig = In.ar(in, 2);
            Out.ar(
                out,
                if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0,
                    Lag.kr(gain.clip(0, 1), 0.03)
                ) } { Pan2.ar(sig, 0,
                    Lag.kr(gain.clip(0, 1), 0.03)
                ) }
            );
        }).add;

        s.sync;

        n[\startFx] = {
            n[\delaySynth] = Synth(
                \aperceber9Q_delay,
                [
                    \in, n[\groupBus].index,
                    \out, n[\reverbBus].index,
                    \mix, n[\buses][\delayMix].asMap
                ],
                target: n[\fxGroup],
                addAction: \addToTail
            );

            n[\reverbSynth] = Synth(
                \aperceber9Q_reverb,
                [
                    \in, n[\reverbBus].index,
                    \out, n[\masterBus].index,
                    \mix, n[\buses][\reverbMix].asMap,
                    \decay, n[\buses][\reverbDecay].asMap
                ],
                target: n[\fxGroup],
                addAction: \addToTail
            );

            n[\masterSynth] = Synth(
                \aperceber9Q_master,
                [
                    \in, n[\masterBus].index,
                    \out, 0,
                    \gain, n[\buses][\masterVol].asMap
                ],
                target: n[\masterGroup],
                addAction: \addToTail
            );
        };
        n[\startFx].value;

        ~notes = Array.newClear(128);
        n[\notes] = ~notes;
        n[\voices] = List.new;
        n[\voiceLimit] = 8;

        n[\forgetVoice] = { |voice, noteNum|
            n[\voices].remove(voice);
            if(n[\notes][noteNum].notNil) {
                n[\notes][noteNum] = n[\notes][noteNum].reject { |item|
                    item === voice
                };
                if(n[\notes][noteNum].isEmpty) {
                    n[\notes][noteNum] = nil;
                };
            };
        };

        n[\noteOff] = { |noteNum|
            if(n[\notes][noteNum].notNil) {
                n[\notes][noteNum].do { |voice|
                    voice.set(\gate, 0);
                };
                n[\notes][noteNum] = nil;
            };
        };

        n[\noteOn] = { |noteNum, velocity|
            var voice, oldest, args, result;
            result = [];

            if(n[\alive] and: { velocity > 0 }) {
                if(
                    (noteNum >= n[\ccVals][\min])
                    and: { noteNum <= n[\ccVals][\max] }
                ) {
                    if(n[\voices].size >= n[\voiceLimit]) {
                        oldest = n[\voices].first;
                        n[\forgetVoice].value(oldest, oldest[\aperceberNote]);
                        oldest.free;
                    };

                    args = [
                        \out, n[\groupBus].index,
                        \freq, noteNum.midicps,
                        \velocity, velocity.clip(0, 1),
                        \gate, 1
                    ];

                    [
                        \vol, \pan, \mute,
                        \atk, \dec, \sus, \rls,
                        \hpf, \lpf, \resonance, \shimmerMix
                    ].do { |key|
                        args = args.add(key).add(n[\buses][key].asMap);
                    };

                    voice = Synth(
                        \aperceber9Q_voice,
                        args,
                        target: n[\synthGroup],
                        addAction: \addToTail
                    );

                    // Store the note alongside the node in a separate lookup.
                    n[\voiceNotes][voice.nodeID] = noteNum;
                    n[\notes][noteNum] = n[\notes][noteNum].add(voice);
                    n[\voices].add(voice);

                    NodeWatcher.register(voice);
                    voice.onFree {
                        n[\forgetVoice].value(voice, noteNum);
                        n[\voiceNotes].removeAt(voice.nodeID);
                    };
                    result = [voice];
                };
            };
            result;
        };

        // Replace the stealing lookup with a nodeID-based lookup.
        n[\voiceNotes] = Dictionary.new;
        n[\noteOn] = { |noteNum, velocity|
            var voice, oldest, oldestNote, args, result;
            result = [];

            if(n[\alive] and: { velocity > 0 }) {
                if(
                    (noteNum >= n[\ccVals][\min])
                    and: { noteNum <= n[\ccVals][\max] }
                ) {
                    if(n[\voices].size >= n[\voiceLimit]) {
                        oldest = n[\voices].first;
                        oldestNote = n[\voiceNotes][oldest.nodeID];
                        n[\forgetVoice].value(oldest, oldestNote);
                        n[\voiceNotes].removeAt(oldest.nodeID);
                        oldest.free;
                    };

                    args = [
                        \out, n[\groupBus].index,
                        \freq, noteNum.midicps,
                        \velocity, velocity.clip(0, 1),
                        \gate, 1
                    ];

                    [
                        \vol, \pan, \mute,
                        \atk, \dec, \sus, \rls,
                        \hpf, \lpf, \resonance, \shimmerMix
                    ].do { |key|
                        args = args.add(key).add(n[\buses][key].asMap);
                    };

                    voice = Synth(
                        \aperceber9Q_voice,
                        args,
                        target: n[\synthGroup],
                        addAction: \addToTail
                    );

                    n[\voiceNotes][voice.nodeID] = noteNum;
                    n[\notes][noteNum] = n[\notes][noteNum].add(voice);
                    n[\voices].add(voice);

                    NodeWatcher.register(voice);
                    voice.onFree {
                        n[\forgetVoice].value(voice, noteNum);
                        n[\voiceNotes].removeAt(voice.nodeID);
                    };

                    result = [voice];
                };
            };
            result;
        };

        n[\panic] = {
            if(n[\phraseRoutine].notNil) {
                n[\phraseRoutine].stop;
                n[\phraseRoutine] = nil;
            };

            n[\synthGroup].freeAll;
            n[\notes].fill(nil);
            n[\voices].clear;
            n[\voiceNotes].clear;

            // Clear only this design's effect tails.
            n[\fxGroup].freeAll;
            n[\masterGroup].freeAll;
            n[\startFx].value;

            "aperceber9Q: PANIC — vozes e caudas interrompidas.".postln;
        };

        n[\setValue] = { |key, value|
            var actual;
            actual = n[\specs][key].constrain(value);

            if(key == \min) {
                actual = actual.round(1).min(n[\ccVals][\max]);
            };
            if(key == \max) {
                actual = actual.round(1).max(n[\ccVals][\min]);
            };
            if(key == \mute) {
                actual = if(actual >= 0.5, 1, 0);
            };
            if(key == \page) {
                actual = 0; // One page now; prepared for additional zones.
            };

            if(key == \panic) {
                if(actual > 0) { n[\panic].value };
                actual = 0;
            };

            n[\ccVals][key] = actual;
            if(n[\buses][key].notNil) {
                n[\buses][key].set(actual);
            };
        };

        n[\playPhrase] = {
            if(n[\phraseRoutine].notNil) {
                n[\phraseRoutine].stop;
            };

            n[\phraseRoutine] = Routine({
                var pitches, strengths;
                pitches = [72, 74, 72, 74, 81, 79, 76, 74, 72];
                strengths = [42, 46, 42, 46, 58, 42, 32, 22, 12] / 127;

                pitches.do { |pitch, i|
                    var spawned;
                    spawned = n[\noteOn].value(pitch, strengths[i]);
                    0.24.wait;
                    spawned.do { |voice|
                        if(n[\voices].includes(voice)) {
                            voice.set(\gate, 0);
                        };
                    };
                    0.51.wait;
                };
            }).play(SystemClock);
        };

        MIDIdef.noteOn(\aperceber9Q_on, { |velocity, noteNum|
            if(velocity == 0) {
                n[\noteOff].value(noteNum);
            } {
                n[\noteOn].value(noteNum, velocity / 127);
            };
        }, srcID: ~myUid);

        MIDIdef.noteOff(\aperceber9Q_off, { |velocity, noteNum|
            n[\noteOff].value(noteNum);
        }, srcID: ~myUid);

        MIDIdef.cc(\aperceber9Q_cc, { |value, number|
            n[\cc].keysValuesDo { |key, ccNumber|
                if((number == ccNumber) and: { key != \panic }) {
                    n[\setValue].value(
                        key,
                        n[\specs][key].map(value / 127)
                    );
                };
            };
        }, srcID: ~myUid);

        MIDIdef.cc(\aperceber9Q_panic, { |value|
            if(value > 0) { n[\panic].value };
        }, ccNum: n[\cc][\panic], srcID: ~myUid);

        // ====================================================
        // STEP 4: PAGINATED GUI — AppClock-only updates
        // ====================================================

        defer {
            var window, pages, tabs, page, bottom, widgets;
            var zoneControls, labels, switchPage, makeKnob;

            if(n[\alive]) {
                widgets = ();
                pages = Array.newClear(1);
                tabs = Array.newClear(1);

                window = Window(
                    "Aperceber — Nove na Quinta",
                    Rect(100, 100, 720, 560),
                    scroll: true
                );
                n[\window] = window;
                n[\widgets] = widgets;
                window.view.background_(Color.gray(0.12));

                switchPage = { |index|
                    pages.do { |view, i|
                        view.visible_(i == index);
                    };
                    tabs.do { |button, i|
                        button.states_([[
                            "Percepção (CC 37)",
                            Color.white,
                            if(i == index, Color.gray(0.4), Color.gray(0.2))
                        ]]);
                    };
                };

                tabs[0] = Button(window, Rect(15, 12, 230, 30))
                    .states_([["Percepção (CC 37)"]])
                    .action_({
                        n[\setValue].value(\page, 0);
                        switchPage.value(0);
                    });

                page = CompositeView(window, Rect(15, 55, 690, 320));
                page.background_(Color.gray(0.18));
                pages[0] = page;

                StaticText(page, Rect(12, 8, 475, 28))
                    .string_("Percepção Suspensa — nove parciais / oito vozes")
                    .stringColor_(Color.white);

                widgets[\mute] = Button(page, Rect(515, 8, 160, 28))
                    .states_([
                        ["Ativa (CC 22)", Color.white, Color.gray(0.3)],
                        ["Mute (CC 22)", Color.white, Color.red(0.5)]
                    ])
                    .action_({ |button|
                        n[\setValue].value(\mute, button.value);
                    });

                makeKnob = { |parent, rect, key, label|
                    widgets[key] = EZKnob(
                        parent,
                        rect,
                        label ++ " (CC " ++ n[\cc][key] ++ ")",
                        n[\specs][key],
                        { |knob|
                            n[\setValue].value(key, knob.value);
                        },
                        n[\ccVals][key],
                        layout: \vert
                    );
                    widgets[key].setColors(stringColor: Color.white);
                };

                zoneControls = [
                    \vol, \pan, \min, \max, \hpf, \lpf,
                    \atk, \dec, \sus, \rls, \resonance
                ];
                labels = [
                    "Vol", "Pan", "Min", "Max", "HPF", "LPF",
                    "Attack", "Decay", "Sustain", "Release", "Res"
                ];

                zoneControls.do { |key, i|
                    makeKnob.value(
                        page,
                        Rect(
                            12 + ((i % 6) * 112),
                            43 + ((i.div(6)) * 112),
                            100, 105
                        ),
                        key,
                        labels[i]
                    );
                };

                widgets[\shimmerMix] = EZSlider(
                    page,
                    Rect(12, 278, 660, 30),
                    "Cintilação (CC 32)",
                    n[\specs][\shimmerMix],
                    { |slider|
                        n[\setValue].value(\shimmerMix, slider.value);
                    },
                    n[\ccVals][\shimmerMix],
                    labelWidth: 155
                );
                widgets[\shimmerMix].setColors(stringColor: Color.white);

                bottom = CompositeView(window, Rect(15, 390, 690, 155));
                bottom.background_(Color.gray(0.16));

                StaticText(bottom, Rect(12, 5, 650, 22))
                    .string_("Delay de grupo • Reverb global • Master independente")
                    .stringColor_(Color.white);

                [
                    [\delayMix, "Delay"],
                    [\reverbMix, "Reverb"],
                    [\reverbDecay, "Decay"],
                    [\masterVol, "Master"]
                ].do { |pair, i|
                    makeKnob.value(
                        bottom,
                        Rect(12 + (i * 112), 32, 100, 110),
                        pair[0],
                        pair[1]
                    );
                };

                Button(bottom, Rect(475, 43, 195, 35))
                    .states_([["Ouvir nove acontecimentos"]])
                    .action_({ n[\playPhrase].value });

                Button(bottom, Rect(475, 92, 195, 35))
                    .states_([[
                        "PANIC (CC 120)",
                        Color.white,
                        Color.red(0.5)
                    ]])
                    .action_({ n[\panic].value });

                switchPage.value(0);
                window.front;

                n[\guiRoutine] = Routine({
                    var lastPage;
                    lastPage = -1;
                    loop {
                        widgets.keysValuesDo { |key, widget|
                            if(widget.value != n[\ccVals][key]) {
                                widget.value = n[\ccVals][key];
                            };
                        };

                        if(lastPage != n[\ccVals][\page]) {
                            lastPage = n[\ccVals][\page];
                            switchPage.value(lastPage);
                        };
                        0.05.wait;
                    };
                }).play(AppClock);

                window.onClose_({
                    if(n[\guiRoutine].notNil) {
                        n[\guiRoutine].stop;
                    };
                    n[\window] = nil;
                    n[\widgets] = nil;
                });
            };
        };

        // ====================================================
        // STEP 5: CLEANUP FUNCTION — not executed here
        // Manual use: ~aperceber9Q[\cleanup].value;
        // ====================================================

        n[\cleanup] = {
            n[\alive] = false;

            if(n[\phraseRoutine].notNil) {
                n[\phraseRoutine].stop;
            };
            if(n[\guiRoutine].notNil) {
                n[\guiRoutine].stop;
            };

            [
                \aperceber9Q_on, \aperceber9Q_off,
                \aperceber9Q_cc, \aperceber9Q_panic
            ].do { |name|
                if(MIDIdef(name).notNil) {
                    MIDIdef(name).free;
                };
            };

            n[\synthGroup].free;
            n[\fxGroup].free;
            n[\masterGroup].free;

            n[\buses].keysValuesDo { |key, bus| bus.free };
            n[\groupBus].free;
            n[\reverbBus].free;
            n[\masterBus].free;

            defer {
                if(n[\window].notNil) {
                    n[\window].close;
                };
            };
        };

        n[\playPhrase].value;
        "aperceber9Q: pronto — o quinto ataque revela a quinta justa.".postln;
    };
});

// s.boot; // handled by s.waitForBoot
)


// Source: session_2026-12-01_07-21-56
// MODE: design
// THEME: Molho de salada fermentado. Pique todos os ingredientes como no vinaigre tradicional e acondicione no pote de fermentação ou faça de forma análoga ao molho d...
(
/* ============================================================
   0. VINAGRETE FERMENTADO — configuração isolada
   Não altera os Ndefs / Pbindefs existentes.
   Ganhos normalizados; efeitos inicialmente secos.
   ============================================================ */

~cc = if(~cc.isNil, { Dictionary.new }, { ~cc });
~cc[\saladaFerment] = (
    vol1: 20, pan1: 21, mute1: 22, min1: 23, max1: 24,
    atk1: 25, dec1: 26, sus1: 27, rls1: 28,
    hpf1: 29, lpf1: 30, res1: 31, local1: 32,

    vol2: 33, pan2: 34, mute2: 35, min2: 36, max2: 37,
    atk2: 38, dec2: 39, sus2: 40, rls2: 41,
    hpf2: 42, lpf2: 43, res2: 44, local2: 45,

    vol3: 46, pan3: 47, mute3: 48, min3: 49, max3: 50,
    atk3: 51, dec3: 52, sus3: 53, rls3: 54,
    hpf3: 55, lpf3: 56, res3: 57, local3: 58,

    tab1: 59, tab2: 60, tab3: 61,
    delayMix: 62, delayTime: 63, verbMix: 64, verbDecay: 65,
    panic: 120
);

~saladaFerment = (
    cc: ~cc[\saladaFerment],
    tab: 0,
    epoch: 0,
    ready: false,
    status: "Preparando o pote..."
);

/* ============================================================
   1. MIDI — descoberta
   ============================================================ */

MIDIClient.init;
MIDIClient.sources.do { |source, i|
    [i, source.device, source.name, source.uid].postln;
};

~saladaFerment.device = nil;

/* ============================================================
   2. MIDI — conexão inteligente
   ============================================================ */

if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~myUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
        ~saladaFerment.device = if(~scPreferredMidiUid.notNil) {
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

    if(~saladaFerment.device.isNil and: {
        ~scPreferredMidiLabel.notNil
    }) {
        ~saladaFerment.device = MIDIClient.sources.detect { |source|
            var label;
            label = source.device.asString ++ " " ++ source.name.asString;
            label.containsi(~scPreferredMidiLabel.asString)
        };
    };

    if(~saladaFerment.device.isNil) {
        ~saladaFerment.device = MIDIClient.sources.detect { |source|
            var label;
            label = (
                source.device.asString ++ " " ++ source.name.asString
            ).toLower;
            label.contains("loopmidi").not
            and: { label.contains("virtual").not }
            and: { label.contains("microsoft").not }
            and: { label.contains("wavetable").not }
            and: { label.contains("iac").not }
        };
    };

    if(~saladaFerment.device.notNil) {
        try {
            try { MIDIIn.connect(0, ~saladaFerment.device); } {};
            ~myUid = ~saladaFerment.device.uid;
        } {
            MIDIIn.connectAll;
            ~myUid = nil;
        };
    } {
        MIDIIn.connectAll;
        ~myUid = nil;
    };
};

~saladaFerment.uid = ~myUid;

/* ============================================================
   3. SERVIDOR, VOZES, ROTEAMENTO E COMPOSIÇÃO
   ============================================================ */

s.options.memSize = s.options.memSize.max(131072);

s.waitForBoot({
    var patch, fields, defaults, names;

    patch = ~saladaFerment;
    fields = [
        \vol, \pan, \mute, \min, \max,
        \atk, \dec, \sus, \rls,
        \hpf, \lpf, \res, \local
    ];

    // Volumes comuns após normalização; panorama distribuído.
    defaults = [
        [0.34, -0.75, 0, 48, 88, 0.002, 0.06, 0, 0.08,
            450, 6500, 0.15, 0.0],
        [0.32, 0.0, 0, 36, 76, 0.15, 0.30, 0.55, 0.70,
            100, 1800, 0.20, 0.0],
        [0.30, 0.75, 0, 60, 100, 0.005, 0.18, 0, 0.25,
            900, 9000, 0.10, 0.0]
    ];
    names = [
        \saladaFerment_picados,
        \saladaFerment_liquido,
        \saladaFerment_bolhas
    ];

    patch.vals = Dictionary.new;
    patch.specs = Dictionary.new;
    patch.buses = Dictionary.new;
    patch.notes = Array.newClear(128);
    patch.held = List.new;
    patch.mono = nil;

    3.do { |zone|
        fields.do { |field, i|
            var key, spec;
            key = (field.asString ++ (zone + 1)).asSymbol;
            spec = case
            { field == \vol } { ControlSpec(0, 0.6, \lin) }
            { field == \pan } { ControlSpec(-1, 1, \lin) }
            { field == \mute } { ControlSpec(0, 1, \lin, 1) }
            { [\min, \max].includes(field) } {
                ControlSpec(0, 127, \lin, 1)
            }
            { [\atk, \dec, \rls].includes(field) } {
                ControlSpec(0.001, 8, \exp)
            }
            { [\hpf, \lpf].includes(field) } {
                ControlSpec(20, 18000, \exp)
            }
            { field == \res } { ControlSpec(0, 0.95, \lin) }
            { ControlSpec(0, 1, \lin) };

            patch.vals[key] = defaults[zone][i];
            patch.specs[key] = spec;
        };
    };

    patch.vals.putAll((
        delayMix: 0.0, delayTime: 0.17,
        verbMix: 0.0, verbDecay: 1.2
    ));
    patch.specs.putAll((
        delayMix: ControlSpec(0, 1, \lin),
        delayTime: ControlSpec(0.01, 1.5, \exp),
        verbMix: ControlSpec(0, 1, \lin),
        verbDecay: ControlSpec(0.15, 5, \exp)
    ));

    // Initial states remain namespaced inside ~ccVals.
    ~ccVals = if(~ccVals.isNil, { Dictionary.new }, { ~ccVals });
    ~ccVals[\saladaFerment] = patch.vals;

    patch.vals.keysValuesDo { |key, value|
        patch.buses[key] = Bus.control(s, 1).set(value);
    };

    patch.setValue = { |key, value|
        var finalValue, text, partner;
        finalValue = patch.specs[key].constrain(value);
        text = key.asString;

        if(text.beginsWith("min")) {
            partner = ("max" ++ text.last.asString).asSymbol;
            finalValue = finalValue.min(patch.vals[partner]);
        };
        if(text.beginsWith("max")) {
            partner = ("min" ++ text.last.asString).asSymbol;
            finalValue = finalValue.max(patch.vals[partner]);
        };

        patch.vals[key] = finalValue;
        patch.buses[key].set(finalValue);
    };

    // Dedicated groups: sources -> group delay -> global/master.
    patch.synthGroup = Group.new(s);
    patch.fxGroup = Group.after(patch.synthGroup);
    patch.masterGroup = Group.after(patch.fxGroup);

    patch.groupBus = Bus.audio(s, 2);
    patch.reverbBus = Bus.audio(s, 2);
    patch.masterBus = Bus.audio(s, 2);

    SynthDef(\saladaFerment_picados, {
        |out=0, freq=440, gate=1, velocity=1,
        vol=0.34, pan=0, mute=0,
        atk=0.002, dec=0.06, sus=0, rls=0.08,
        hpf=450, lpf=6500, res=0.15, local=0|
        var env, excitation, sig, wet, mix, filterRq, gain;

        env = EnvGen.kr(
            Env.adsr(atk.max(0.001), dec.max(0.001),
                sus.clip(0, 1), rls.max(0.001)),
            gate, doneAction: 2
        );
        excitation = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.012));
        sig = Mix(
            Ringz.ar(
                excitation,
                (freq * [1, 1.47, 2.09, 2.83]).clip(20, 18000),
                [0.055, 0.043, 0.031, 0.024]
            ) * [1, 0.75, 0.5, 0.3]
        ) / 4.sqrt;

        sig = (sig * 3).tanh;
        filterRq = (1 - (Lag.kr(res, 0.05) * 0.95)).clip(0.05, 1);
        sig = RLPF.ar(
            HPF.ar(sig, Lag.kr(hpf, 0.05).clip(20, 18000)),
            Lag.kr(lpf, 0.05).clip(20, 18000), filterRq
        ).tanh;
        mix = Lag.kr(local, 0.05).clip(0, 1);
        wet = (sig * 4).tanh;
        sig = (sig * (1 - mix)) + (wet * mix);
        gain = Lag.kr(vol * (1 - mute), 0.025) * velocity * env;
        Out.ar(out, Pan2.ar(LeakDC.ar(sig), Lag.kr(pan, 0.05), gain));
    }).add;

    SynthDef(\saladaFerment_liquido, {
        |out=0, freq=110, gate=0, velocity=1,
        vol=0.32, pan=0, mute=0,
        atk=0.15, dec=0.30, sus=0.55, rls=0.70,
        hpf=100, lpf=1800, res=0.20, local=0|
        var pitch, env, sig, wet, mix, filterRq, gain;

        pitch = Lag.kr(freq, 0.12);
        env = EnvGen.kr(
            Env.adsr(atk.max(0.001), dec.max(0.001),
                sus.clip(0, 1), rls.max(0.001)),
            gate, doneAction: 0
        );
        sig = Pulse.ar(pitch, 0.23);
        filterRq = (1 - (Lag.kr(res, 0.05) * 0.95)).clip(0.05, 1);
        sig = RLPF.ar(
            HPF.ar(sig, Lag.kr(hpf, 0.05).clip(20, 18000)),
            Lag.kr(lpf, 0.05).clip(20, 18000), filterRq
        );
        sig = (sig * 1.35).tanh;
        mix = Lag.kr(local, 0.05).clip(0, 1);
        wet = (sig * 3).fold2(1).tanh;
        sig = (sig * (1 - mix)) + (wet * mix);
        gain = Lag.kr(vol * (1 - mute), 0.025)
            * Lag.kr(velocity, 0.025) * env;
        Out.ar(out, Pan2.ar(LeakDC.ar(sig), Lag.kr(pan, 0.05), gain));
    }).add;

    SynthDef(\saladaFerment_bolhas, {
        |out=0, freq=880, gate=1, velocity=1,
        vol=0.30, pan=0, mute=0,
        atk=0.005, dec=0.18, sus=0, rls=0.25,
        hpf=900, lpf=9000, res=0.10, local=0|
        var env, fall, mod, extra, sig, filterRq, gain;

        env = EnvGen.kr(
            Env.adsr(atk.max(0.001), dec.max(0.001),
                sus.clip(0, 1), rls.max(0.001)),
            gate, doneAction: 2
        );
        fall = EnvGen.kr(Env([1.7, 1], [dec.max(0.01)], \exp));
        mod = SinOsc.ar(freq * 1.51) * freq * 0.65 * env;
        extra = SinOsc.ar(freq * 3.07) * freq
            * Lag.kr(local, 0.05).clip(0, 1) * 1.5;
        sig = SinOsc.ar((freq * fall) + mod + extra);
        filterRq = (1 - (Lag.kr(res, 0.05) * 0.95)).clip(0.05, 1);
        sig = RLPF.ar(
            HPF.ar(sig, Lag.kr(hpf, 0.05).clip(20, 18000)),
            Lag.kr(lpf, 0.05).clip(20, 18000), filterRq
        );
        sig = (sig * 1.5).tanh;
        gain = Lag.kr(vol * (1 - mute), 0.025) * velocity * env;
        Out.ar(out, Pan2.ar(LeakDC.ar(sig), Lag.kr(pan, 0.05), gain));
    }).add;

    SynthDef(\saladaFerment_delay, {
        |in=0, out=0, mix=0, time=0.17|
        var sig, delayed, wet;
        sig = In.ar(in, 2);
        wet = Lag.kr(mix, 0.08).clip(0, 1);
        delayed = CombC.ar(
            sig, 1.6,
            (Lag.kr(time, 0.12) * [1, 1.07]).clip(0.01, 1.6),
            0.65
        );
        Out.ar(out, (sig * (1 - wet)) + (delayed * wet));
    }).add;

    SynthDef(\saladaFerment_reverb, {
        |in=0, out=0, mix=0, decay=1.2|
        var sig, reverberated, wet, duration;
        sig = In.ar(in, 2);
        wet = Lag.kr(mix, 0.08).clip(0, 1);
        duration = Lag.kr(decay, 0.1).clip(0.15, 5);
        reverberated = Mix(Array.fill(4, { |i|
            CombC.ar(
                sig, 0.12,
                [0.027, 0.033, 0.041, 0.053][i] * [1, 1.13],
                duration
            )
        })) / 4.sqrt;
        reverberated = AllpassC.ar(
            reverberated, 0.08, [0.013, 0.017], 0.2
        );
        Out.ar(out,
            (sig * (1 - wet)) + (reverberated.tanh * wet)
        );
    }).add;

    SynthDef(\saladaFerment_master, { |in=0, out=0|
        var sig;
        sig = In.ar(in, 2);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        sig = Limiter.ar(sig, 0.80, 0.01);
        Out.ar(out, sig);
    }).add;

    s.sync;

    // Retrieve Event functions with [] so .value receives the intended arguments.
    patch.voiceArgs = { |zone|
        var pairs;
        pairs = [\out, patch.groupBus.index];
        [
            \vol, \pan, \mute, \atk, \dec, \sus, \rls,
            \hpf, \lpf, \res, \local
        ].do { |field, i|
            var key;
            key = (field.asString ++ zone).asSymbol;
            pairs = pairs ++ [field, patch.buses[key].asMap];
        };
        pairs;
    };

    patch.makeMono = {
        patch.mono = Synth(
            \saladaFerment_liquido,
            patch[\voiceArgs].value(2) ++ [\gate, 0],
            target: patch.synthGroup,
            addAction: \addToTail
        );
    };

    patch.makeEffects = {
        patch.delay = Synth(
            \saladaFerment_delay, [
                \in, patch.groupBus.index,
                \out, patch.reverbBus.index,
                \mix, patch.buses[\delayMix].asMap,
                \time, patch.buses[\delayTime].asMap
            ], target: patch.fxGroup, addAction: \addToTail
        );
        patch.reverb = Synth(
            \saladaFerment_reverb, [
                \in, patch.reverbBus.index,
                \out, patch.masterBus.index,
                \mix, patch.buses[\verbMix].asMap,
                \decay, patch.buses[\verbDecay].asMap
            ], target: patch.masterGroup, addAction: \addToTail
        );
        patch.master = Synth(
            \saladaFerment_master, [
                \in, patch.masterBus.index, \out, 0
            ], target: patch.masterGroup, addAction: \addToTail
        );
    };

    patch[\makeMono].value;
    patch[\makeEffects].value;

    patch.noteOff = { |noteNum|
        var voices, last;
        voices = patch.notes[noteNum];
        if(voices.notNil) {
            voices.do { |voice, i| voice.set(\gate, 0) };
            patch.notes[noteNum] = nil;
        };

        patch.held = patch.held.reject { |entry, i|
            entry[0] == noteNum
        };
        if(patch.held.isEmpty) {
            patch.mono.set(\gate, 0);
        } {
            last = patch.held.last;
            patch.mono.set(
                \freq, last[0].midicps, \velocity, last[1], \gate, 1
            );
        };
    };

    patch.noteOn = { |noteNum, velocity=0.8, zones|
        var selected;
        selected = if(zones.isNil, { [1, 2, 3] }, { zones });

        selected.do { |zone, i|
            var minKey, maxKey, voice;
            minKey = ("min" ++ zone).asSymbol;
            maxKey = ("max" ++ zone).asSymbol;

            if((noteNum >= patch.vals[minKey]) and: {
                noteNum <= patch.vals[maxKey]
            }) {
                if(zone == 2) {
                    patch.held = patch.held.reject { |entry, j|
                        entry[0] == noteNum
                    };
                    patch.held = patch.held.add([noteNum, velocity]);
                    patch.mono.set(
                        \freq, noteNum.midicps,
                        \velocity, velocity, \gate, 1
                    );
                } {
                    voice = Synth(
                        names[zone - 1],
                        patch[\voiceArgs].value(zone) ++ [
                            \freq, noteNum.midicps,
                            \velocity, velocity, \gate, 1
                        ],
                        target: patch.synthGroup,
                        addAction: \addToTail
                    );
                    if(patch.notes[noteNum].isNil) {
                        patch.notes[noteNum] = Array.new;
                    };
                    patch.notes[noteNum] = patch.notes[noteNum].add(voice);
                    voice.register;
                    voice.onFree {
                        if(patch.notes[noteNum].notNil) {
                            patch.notes[noteNum] =
                                patch.notes[noteNum].reject { |item, j|
                                    item === voice
                                };
                            if(patch.notes[noteNum].isEmpty) {
                                patch.notes[noteNum] = nil;
                            };
                        };
                    };
                };
            };
        };
    };

    // Scheduled releases are invalidated by panic / a new performance.
    patch.hit = { |noteNum, velocity, duration, zones|
        var epoch;
        epoch = patch.epoch;
        patch[\noteOn].value(noteNum, velocity, zones);
        SystemClock.sched(duration, {
            if(patch.epoch == epoch) {
                patch[\noteOff].value(noteNum);
            };
            nil;
        });
    };

    patch.panic = {
        patch.epoch = patch.epoch + 1;
        if(patch.timeline.notNil) { patch.timeline.stop };
        patch.synthGroup.freeAll;
        patch.fxGroup.freeAll;
        patch.masterGroup.freeAll;
        patch.notes = Array.newClear(128);
        patch.held = List.new;
        patch[\makeMono].value;
        patch[\makeEffects].value;
        patch.status = "Pânico: vozes e caudas interrompidas.";
    };

    patch.start = {
        patch[\panic].value;
        patch.status = "0–12 s: picar";
        patch.timeline = Routine({
            180.do { |tick|
                var seconds, chance;
                seconds = tick * 0.25;
                chance = case
                { seconds < 12 } { 0.38 }
                { seconds < 28 } { 0.20 }
                { (45 - seconds).linlin(0, 17, 0.025, 0.14) };

                if(chance.coin) {
                    patch[\hit].value(
                        [60, 64, 67, 72, 76].choose,
                        rrand(0.55, 0.88), 0.18, [1]
                    );
                };

                if((seconds >= 12) and: { seconds < 28 }) {
                    patch.status = "12–28 s: misturar";
                    if((tick % 16) == 0) {
                        patch[\hit].value(
                            [48, 52, 55, 60].choose, 0.62, 3.2, [2]
                        );
                    };
                };

                if(seconds >= 28) {
                    patch.status = "28–45 s: fermentar";
                    if(0.34.coin) {
                        patch[\hit].value(
                            [72, 76, 79, 84, 88].choose,
                            rrand(0.45, 0.80),
                            rrand(0.18, 0.35), [3]
                        );
                    };
                    if((seconds < 39) and: { (tick % 24) == 0 }) {
                        patch[\hit].value([48, 55].choose, 0.45, 1.8, [2]);
                    };
                };
                0.25.wait;
            };
            patch.status = "Pote pronto. Teclado MIDI disponível.";
        }).play(SystemClock);
    };

    MIDIdef.noteOn(\saladaFerment_noteOn, { |velocity, noteNum|
        if(velocity == 0) {
            patch[\noteOff].value(noteNum);
        } {
            patch[\noteOn].value(noteNum, velocity / 127);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\saladaFerment_noteOff, { |velocity, noteNum|
        patch[\noteOff].value(noteNum);
    }, srcID: ~myUid);

    MIDIdef.cc(\saladaFerment_controls, { |value, number|
        patch.cc.keysValuesDo { |key, ccNumber|
            if(number == ccNumber) {
                if(patch.specs[key].notNil) {
                    patch[\setValue].value(
                        key, patch.specs[key].map(value / 127)
                    );
                };
                if([\tab1, \tab2, \tab3].includes(key) and: {
                    value > 0
                }) {
                    patch.tab = [\tab1, \tab2, \tab3].indexOf(key);
                };
                if((key == \panic) and: { value > 0 }) {
                    patch[\panic].value;
                };
            };
        };
    }, srcID: ~myUid);

    patch.ready = true;

    /* ========================================================
       4. GUI — abas, controles fixos e polling a 20 fps
       ======================================================== */

    defer {
        var win, pages, buttons, ui, globalBox;
        var zoneLabels, labels, localLabels, switchTab, addKnob;
        var status, shownTab;

        zoneLabels = ["Picados", "Líquido", "Bolhas"];
        labels = [
            "Vol", "Pan", "Mute", "Nota mín.", "Nota máx.",
            "Ataque", "Decaimento", "Sustent.", "Release",
            "HPF", "LPF", "Res. LPF", "Local"
        ];
        localLabels = ["Crocância", "Acidez", "Efervesc."];
        pages = Array.newClear(3);
        buttons = Array.newClear(3);
        ui = Dictionary.new;
        shownTab = -1;

        win = Window(
            "Vinagrete Fermentado",
            Rect(100, 70, 760, 635),
            scroll: true
        );
        win.view.background = Color.gray(0.12);
        patch.window = win;

        switchTab = { |index|
            pages.do { |page, i| page.visible = (i == index) };
            buttons.do { |button, i|
                button.states = [[
                    zoneLabels[i] ++ " (CC " ++ patch.cc[
                        ("tab" ++ (i + 1)).asSymbol
                    ] ++ ")",
                    if(i == index, { Color.black }, { Color.white }),
                    if(i == index, {
                        Color.new255(175, 210, 105)
                    }, {
                        Color.gray(0.3)
                    })
                ]];
            };
            shownTab = index;
        };

        addKnob = { |parent, key, label, x, y|
            ui[key] = EZKnob(
                parent, Rect(x, y, 96, 112),
                label ++ " (CC " ++ patch.cc[key] ++ ")",
                patch.specs[key],
                { |widget|
                    patch[\setValue].value(key, widget.value);
                },
                patch.vals[key],
                layout: \vert
            );
            ui[key].setColors(stringColor: Color.white);
        };

        3.do { |zone|
            buttons[zone] = Button(
                win, Rect(15 + (zone * 244), 12, 236, 32)
            ).action_({ patch.tab = zone });

            pages[zone] = CompositeView(
                win, Rect(15, 55, 730, 365)
            ).background_(Color.gray(0.18));

            StaticText(pages[zone], Rect(14, 8, 700, 28))
                .string_(
                    (zone + 1).asString ++ " — " ++ zoneLabels[zone]
                    ++ if(zone == 1, {
                        " / mono legato"
                    }, {
                        " / polifônico"
                    })
                )
                .stringColor_(Color.new255(190, 220, 130))
                .font_(Font.default.size_(17));

            fields.do { |field, i|
                var key, label, x, y;
                key = (field.asString ++ (zone + 1)).asSymbol;
                label = if(field == \local, {
                    localLabels[zone]
                }, {
                    labels[i]
                });
                x = 14 + ((i % 7) * 102);
                y = 48 + ((i.div(7)) * 135);
                addKnob.value(pages[zone], key, label, x, y);
            };

            StaticText(pages[zone], Rect(14, 323, 700, 26))
                .string_("Faixas independentes e sobrepostas; efeitos locais começam em zero.")
                .stringColor_(Color.gray(0.8));
        };

        globalBox = CompositeView(
            win, Rect(15, 432, 730, 183)
        ).background_(Color.gray(0.16));

        [
            [\delayMix, "Delay mix"],
            [\delayTime, "Delay tempo"],
            [\verbMix, "Reverb mix"],
            [\verbDecay, "Reverb dec."]
        ].do { |entry, i|
            addKnob.value(
                globalBox, entry[0], entry[1], 12 + (i * 104), 8
            );
        };

        Button(globalBox, Rect(438, 16, 278, 36))
            .states_([["Picar → misturar → fermentar / 45 s"]])
            .action_({ patch[\start].value });

        Button(globalBox, Rect(438, 62, 278, 36))
            .states_([[
                "PANIC (CC " ++ patch.cc[\panic] ++ ")",
                Color.white, Color.red(0.6)
            ]])
            .action_({ patch[\panic].value });

        status = StaticText(globalBox, Rect(12, 137, 704, 30))
            .stringColor_(Color.new255(190, 220, 130));

        switchTab.value(patch.tab);

        patch.guiRoutine = Routine({
            loop {
                if(shownTab != patch.tab) {
                    switchTab.value(patch.tab);
                };
                ui.keysValuesDo { |key, widget|
                    if(widget.value != patch.vals[key]) {
                        widget.value = patch.vals[key];
                    };
                };
                status.string = patch.status;
                0.05.wait;
            };
        }).play(AppClock);

        win.onClose = {
            patch.guiRoutine.stop;
            patch.window = nil;
            // Fechar a GUI não interrompe o instrumento.
        };
        win.front;
    };

    // Primeira execução: miniatura de 45 s, completamente seca.
    patch[\start].value;

    /* ========================================================
       5. LIMPEZA MANUAL — desativada
       ======================================================== */
    // ~saladaFerment[\panic].value;
    // if(~saladaFerment.window.notNil) { ~saladaFerment.window.close };
    // MIDIdef(\saladaFerment_noteOn).free;
    // MIDIdef(\saladaFerment_noteOff).free;
    // MIDIdef(\saladaFerment_controls).free;
    // ~saladaFerment.synthGroup.free;
    // ~saladaFerment.fxGroup.free;
    // ~saladaFerment.masterGroup.free;
    // ~saladaFerment.buses.values.do { |bus, i| bus.free };
    // ~saladaFerment.groupBus.free;
    // ~saladaFerment.reverbBus.free;
    // ~saladaFerment.masterBus.free;
});

// s.boot; // handled by s.waitForBoot
)


// Source: session_2026-12-01_07-24-18
// MODE: design
// THEME: Meu velho, faz muito tempo que não tenho notícias sensacionais sobre isso.
(
{
var p;

//// STEP 0: ISOLATED GLOBAL CONFIGURATION
// All patch state lives here; existing Ndefs, patterns and MIDIdefs are untouched.
if(~noticiasLonge.notNil) {
    if(~noticiasLonge[\cleanup].notNil) { ~noticiasLonge[\cleanup].value };
};
~noticiasLonge = ();
p = ~noticiasLonge;

p[\cc] = (
    vol1: 20, pan1: 21, mute1: 22, min1: 23, max1: 24,
    atk1: 25, dec1: 26, sus1: 27, rls1: 28,
    hpf1: 29, lpf1: 30, rq1: 31, localMix1: 32,
    vol2: 33, pan2: 34, mute2: 35, min2: 36, max2: 37,
    atk2: 38, dec2: 39, sus2: 40, rls2: 41,
    hpf2: 42, lpf2: 43, rq2: 44, localMix2: 45,
    tab1: 46, tab2: 47,
    delayMix: 70, delayTime: 71,
    reverbMix: 72, reverbDecay: 73, masterVol: 74,
    panic: 120
);
p[\specs] = IdentityDictionary.new;
p[\fields] = [
    \vol, \pan, \mute, \min, \max,
    \atk, \dec, \sus, \rls, \hpf, \lpf, \rq, \localMix
];
p[\key] = { |field, zone| (field.asString ++ zone).asSymbol };

2.do { |i|
    var zone;
    zone = i + 1;
    p[\fields].do { |field|
        var spec;
        spec = switch(field,
            \vol, { ControlSpec(0, 0.6, \lin) },
            \pan, { ControlSpec(-1, 1, \lin) },
            \mute, { ControlSpec(0, 1, \lin, 1) },
            \min, { ControlSpec(0, 127, \lin, 1) },
            \max, { ControlSpec(0, 127, \lin, 1) },
            \atk, { ControlSpec(0.002, 5, \exp) },
            \dec, { ControlSpec(0.01, 5, \exp) },
            \sus, { ControlSpec(0, 1, \lin) },
            \rls, { ControlSpec(0.05, 10, \exp) },
            \hpf, { ControlSpec(20, 18000, \exp) },
            \lpf, { ControlSpec(20, 18000, \exp) },
            \rq, { ControlSpec(0.05, 1, \exp) },
            \localMix, { ControlSpec(0, 1, \lin) }
        );
        p[\specs][p[\key].value(field, zone)] = spec;
    };
};
p[\specs][\delayMix] = ControlSpec(0, 1);
p[\specs][\delayTime] = ControlSpec(0.02, 1.5, \exp);
p[\specs][\reverbMix] = ControlSpec(0, 1);
p[\specs][\reverbDecay] = ControlSpec(0.2, 8, \exp);
p[\specs][\masterVol] = ControlSpec(0, 1);
p[\tab] = 0;
p[\ready] = false;
p[\alive] = true;

//// STEP 1: SMART MIDI DISCOVERY
MIDIClient.init;
p[\device] = nil;
p[\uid] = nil;

if(~scPreferredMidiOmni != true) {
    if(~scPreferredMidiUid.notNil) {
        p[\device] = MIDIClient.sources.detect { |src|
            src.uid == ~scPreferredMidiUid
        };
    };
    if(p[\device].isNil and: { ~scPreferredMidiLabel.notNil }) {
        p[\device] = MIDIClient.sources.detect { |src|
            var label;
            label = src.device.asString ++ " " ++ src.name.asString;
            label.toLower.contains(~scPreferredMidiLabel.asString.toLower)
        };
    };
    if(p[\device].isNil) {
        p[\device] = MIDIClient.sources.detect { |src|
            var label;
            label = (src.device.asString ++ " " ++ src.name.asString).toLower;
            label.contains("loopmidi").not
            and: { label.contains("virtual").not }
            and: { label.contains("microsoft").not }
            and: { label.contains("wavetable").not }
        };
    };
};

//// STEP 2: MIDI CONNECTION — DO NOT DISCONNECT OTHER PATCHES
if(p[\device].notNil) {
    p[\uid] = p[\device].uid;
    try {
        try { MIDIIn.connect(0, p[\device].uid); } {};
    } {
        MIDIIn.connectAll;
    };
    ("Notícias de Longe MIDI: " ++ p[\device].name).postln;
} {
    MIDIIn.connectAll;
    "Notícias de Longe MIDI: omni / available sources.".postln;
};

//// STEP 3: SERVER, ROUTING, SYNTHESIS AND PERFORMANCE
s.waitForBoot({
    if(p[\alive]) {
        // Calibrated voice gains; master leaves room for the existing textures.
        p[\ccVals] = (
            vol1: 0.32, pan1: -0.75, mute1: 0,
            min1: 36, max1: 76,
            atk1: 0.8, dec1: 0.6, sus1: 0.65, rls1: 3.5,
            hpf1: 70, lpf1: 1200, rq1: 0.8, localMix1: 0.0,
            vol2: 0.30, pan2: 0.75, mute2: 0,
            min2: 60, max2: 96,
            atk2: 0.005, dec2: 0.7, sus2: 0.0, rls2: 1.2,
            hpf2: 700, lpf2: 7000, rq2: 0.8, localMix2: 0.0,
            delayMix: 0.0, delayTime: 0.23,
            reverbMix: 0.0, reverbDecay: 2.5, masterVol: 0.65,
            tab1: 1, tab2: 0, panic: 0
        );

        p[\buses] = IdentityDictionary.new;
        p[\specs].keysValuesDo { |key, spec|
            p[\buses][key] = Bus.control(s, 1).set(p[\ccVals][key]);
        };

        p[\groupBus] = Bus.audio(s, 2);
        p[\reverbBus] = Bus.audio(s, 2);
        p[\masterBus] = Bus.audio(s, 2);
        p[\synthGroup] = Group.new(s);
        p[\fxGroup] = Group.after(p[\synthGroup]);
        p[\masterGroup] = Group.after(p[\fxGroup]);

        SynthDef(\noticiasLonge_fundo, {
            |out=0, freq=110, gate=1, velocity=1, vol=0.32,
            pan=0, mute=0, atk=0.8, dec=0.6, sus=0.65, rls=3.5,
            hpf=70, lpf=1200, rq=0.8, localMix=0|
            var pitch, env, sig, worn, wet, amp;
            pitch = Lag.kr(freq, 0.12).clip(8, 18000);
            env = EnvGen.kr(
                Env.adsr(atk, dec, sus, rls), gate, doneAction: 2
            );
            sig = (LFTri.ar(pitch) + (Saw.ar(pitch * 1.002) * 0.22))
                / 2.sqrt;
            sig = RLPF.ar(
                HPF.ar(sig, Lag.kr(hpf, 0.08).clip(20, 18000)),
                Lag.kr(lpf, 0.08).clip(20, 18000),
                Lag.kr(rq, 0.08).clip(0.05, 1)
            );
            sig = (sig * 1.7).tanh;
            worn = (sig * 3.5).tanh * 0.8;
            wet = Lag.kr(localMix, 0.08).clip(0, 1);
            sig = (sig * (1 - wet)) + (worn * wet);
            amp = env * Lag.kr(vol, 0.05) * Lag.kr(velocity, 0.05)
                * (1 - Lag.kr(mute, 0.02));
            Out.ar(out, Pan2.ar(LeakDC.ar(sig) * amp,
                Lag.kr(pan, 0.08).clip(-1, 1)));
        }).add;

        SynthDef(\noticiasLonge_sinal, {
            |out=0, freq=2400, gate=1, velocity=1, vol=0.30,
            pan=0, mute=0, atk=0.005, dec=0.7, sus=0, rls=1.2,
            hpf=700, lpf=7000, rq=0.8, localMix=0|
            var env, indexEnv, pitch, mod, sig, shifted, wet, amp;
            pitch = freq.clip(8, 18000);
            env = EnvGen.kr(
                Env.adsr(atk, dec, sus, rls), gate, doneAction: 2
            );
            indexEnv = EnvGen.kr(Env.perc(0.002, 0.65));
            mod = SinOsc.ar((pitch * 2.013).clip(8, 18000))
                * (0.25 + (indexEnv * 1.5));
            sig = (
                SinOsc.ar(pitch, mod)
                + (SinOsc.ar((pitch * 3.01).clip(8, 18000), mod * 0.4) * 0.2)
            ) / 2.sqrt;
            sig = RLPF.ar(
                HPF.ar(sig, Lag.kr(hpf, 0.08).clip(20, 18000)),
                Lag.kr(lpf, 0.08).clip(20, 18000),
                Lag.kr(rq, 0.08).clip(0.05, 1)
            );
            sig = (sig * 1.5).tanh;
            shifted = FreqShift.ar(sig, SinOsc.kr(0.19).range(7, 19));
            wet = Lag.kr(localMix, 0.08).clip(0, 1);
            sig = (sig * (1 - wet)) + (shifted * wet);
            amp = env * Lag.kr(vol, 0.05) * velocity
                * (1 - Lag.kr(mute, 0.02));
            Out.ar(out, Pan2.ar(LeakDC.ar(sig) * amp,
                Lag.kr(pan, 0.08).clip(-1, 1)));
        }).add;

        SynthDef(\noticiasLonge_delay, {
            |in=0, out=0, mix=0, time=0.23|
            var sig, echo, wet;
            sig = In.ar(in, 2);
            echo = CombC.ar(sig, 1.5,
                Lag.kr(time, 0.15).clip(0.02, 1.5), 1.4);
            wet = Lag.kr(mix, 0.1).clip(0, 1);
            sig = (sig * (1 - wet)) + (echo * wet);
            Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0) } { Pan2.ar(sig, 0) });
        }).add;

        SynthDef(\noticiasLonge_reverb, {
            |in=0, out=0, mix=0, decay=2.5|
            var sig, reverberated, wet, room;
            sig = In.ar(in, 2);
            room = Lag.kr(decay, 0.15).linlin(0.2, 8, 0.2, 0.95)
                .clip(0.2, 0.95);
            reverberated = FreeVerb2.ar(sig[0], sig[1], 1, room, 0.55);
            wet = Lag.kr(mix, 0.1).clip(0, 1);
            sig = (sig * (1 - wet)) + (reverberated * wet);
            Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0) } { Pan2.ar(sig, 0) });
        }).add;

        SynthDef(\noticiasLonge_master, {
            |in=0, out=0, vol=0.65|
            var sig;
            sig = In.ar(in, 2) * Lag.kr(vol, 0.08).clip(0, 1);
            sig = LeakDC.ar(sig);
            sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
            sig = (sig * 1.15).tanh;
            sig = Limiter.ar(sig, 0.80, 0.01);
            Out.ar(out, if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], 0) } { Pan2.ar(sig, 0) });
        }).add;

        s.sync;

        p[\makeFX] = {
            p[\delaySynth] = Synth(\noticiasLonge_delay, [
                \in, p[\groupBus], \out, p[\reverbBus],
                \mix, p[\buses][\delayMix].asMap,
                \time, p[\buses][\delayTime].asMap
            ], target: p[\fxGroup], addAction: \addToTail);
            p[\reverbSynth] = Synth(\noticiasLonge_reverb, [
                \in, p[\reverbBus], \out, p[\masterBus],
                \mix, p[\buses][\reverbMix].asMap,
                \decay, p[\buses][\reverbDecay].asMap
            ], target: p[\fxGroup], addAction: \addToTail);
        };
        p[\makeFX].value;
        p[\masterSynth] = Synth(\noticiasLonge_master, [
            \in, p[\masterBus], \out, 0,
            \vol, p[\buses][\masterVol].asMap
        ], target: p[\masterGroup], addAction: \addToTail);

        p[\notes] = Array.newClear(128);
        p[\bellVoices] = List.new;
        p[\held] = List.new;
        p[\mono] = nil;

        p[\setValue] = { |key, value|
            var finalValue;
            finalValue = p[\specs][key].constrain(value);
            p[\ccVals][key] = finalValue;
            if(p[\buses][key].notNil) {
                p[\buses][key].set(finalValue);
            };
        };
        p[\voiceArgs] = { |zone, note, velocity|
            var args;
            args = [
                \out, p[\groupBus], \freq, note.midicps,
                \gate, 1, \velocity, velocity
            ];
            [\vol, \pan, \mute, \atk, \dec, \sus, \rls,
                \hpf, \lpf, \rq, \localMix].do { |field|
                args = args ++ [
                    field, p[\buses][p[\key].value(field, zone)].asMap
                ];
            };
            args
        };
        p[\release] = { |note|
            var last;
            if(p[\notes][note].notNil) {
                p[\notes][note].do { |voice| voice.set(\gate, 0) };
                p[\notes][note] = nil;
            };
            p[\held] = p[\held].reject { |entry| entry[0] == note };
            if(p[\held].isEmpty) {
                if(p[\mono].notNil) {
                    p[\mono].set(\gate, 0);
                    p[\mono] = nil;
                };
            } {
                last = p[\held].last;
                if(p[\mono].notNil) {
                    p[\mono].set(\freq, last[0].midicps,
                        \velocity, last[1]);
                };
            };
        };

        p[\playNote] = { |note, velocity=0.75|
            var voice, stolen;
            if(p[\ready] and: { p[\alive] }) {
                if((note >= p[\ccVals][\min1])
                    and: { note <= p[\ccVals][\max1] }) {
                    p[\held] = p[\held].reject { |entry| entry[0] == note };
                    p[\held].add([note, velocity]);
                    if(p[\mono].isNil) {
                        p[\mono] = Synth(\noticiasLonge_fundo,
                            p[\voiceArgs].value(1, note, velocity),
                            target: p[\synthGroup]);
                    } {
                        p[\mono].set(\freq, note.midicps,
                            \velocity, velocity);
                    };
                };
                if((note >= p[\ccVals][\min2])
                    and: { note <= p[\ccVals][\max2] }) {
                    // The six-voice limit includes release tails.
                    if(p[\bellVoices].size >= 6) {
                        stolen = p[\bellVoices].removeAt(0);
                        p[\notes].do { |voices, noteIndex|
                            if(voices.notNil) {
                                p[\notes][noteIndex] = voices.reject { |item|
                                    item === stolen
                                };
                            };
                        };
                        stolen.free;
                    };
                    voice = Synth(\noticiasLonge_sinal,
                        p[\voiceArgs].value(2, note, velocity),
                        target: p[\synthGroup]);
                    p[\notes][note] = p[\notes][note].add(voice);
                    p[\bellVoices].add(voice);
                    NodeWatcher.register(voice);
                    voice.onFree {
                        p[\bellVoices].remove(voice);
                        if(p[\notes][note].notNil) {
                            p[\notes][note] = p[\notes][note].reject { |item|
                                item === voice
                            };
                        };
                    };
                };
            };
        };

        p[\panic] = {
            if(p[\gesture].notNil) {
                p[\gesture].stop;
                p[\gesture] = nil;
            };
            p[\synthGroup].freeAll;
            p[\notes] = Array.newClear(128);
            p[\bellVoices].clear;
            p[\held].clear;
            p[\mono] = nil;
            // Recreate only this patch's effects to discard their tails.
            p[\fxGroup].freeAll;
            p[\makeFX].value;
            "Notícias de Longe: silêncio / panic.".postln;
        };

        p[\startGesture] = {
            p[\panic].value;
            p[\gesture] = Routine({
                p[\playNote].value(48, 0.72);
                5.wait;
                p[\playNote].value(79, 0.68);
                0.45.wait;
                p[\release].value(79);
                5.55.wait;
                p[\playNote].value(84, 0.58);
                0.45.wait;
                p[\release].value(84);
                6.55.wait;
                p[\playNote].value(81, 0.64);
                0.5.wait;
                p[\release].value(81);
                5.5.wait;
                p[\release].value(48);
                p[\playNote].value(86, 0.52);
                2.wait;
                p[\release].value(86);
                4.wait;
                p[\gesture] = nil;
                "Notícias de Longe: a última notícia se distancia.".postln;
            }).play(TempoClock.new(1));
        };

        MIDIdef.noteOn(\noticiasLonge_noteOn, { |velocity, note|
            if(velocity == 0) {
                p[\release].value(note);
            } {
                p[\playNote].value(note, velocity / 127);
            };
        }, srcID: p[\uid]);

        MIDIdef.noteOff(\noticiasLonge_noteOff, { |velocity, note|
            p[\release].value(note);
        }, srcID: p[\uid]);

        MIDIdef.cc(\noticiasLonge_controls, { |value, number|
            p[\cc].keysValuesDo { |key, ccNumber|
                if(number == ccNumber) {
                    if(key == \panic) {
                        if(value > 0) { p[\panic].value };
                    } {
                        if((key == \tab1) or: { key == \tab2 }) {
                            if(value > 63) {
                                p[\tab] = if(key == \tab1, 0, 1);
                            };
                        } {
                            p[\setValue].value(key,
                                p[\specs][key].map(value / 127));
                        };
                    };
                };
            };
        }, srcID: p[\uid]);

        p[\ready] = true;

        //// STEP 4: PAGINATED GUI — MIDI NEVER TOUCHES QT
        defer {
            var window, pages, tabs, footer, makeKnob, labels, switchTab;
            var fxKeys, fxNames;

            if(p[\alive]) {
                p[\ui] = IdentityDictionary.new;
                window = Window("Notícias de Longe", Rect(100, 100, 780, 580));
                p[\window] = window;
                window.view.background = Color.gray(0.12);
                pages = Array.newClear(2);
                tabs = Array.newClear(2);
                labels = [
                    "Vol", "Pan", "Mute", "Min", "Max",
                    "Attack", "Decay", "Sustain", "Release",
                    "HPF", "LPF", "RQ", "Local"
                ];

                switchTab = { |index|
                    pages.do { |page, i| page.visible = (i == index) };
                    tabs.do { |button, i|
                        button.value = if(i == index, 1, 0);
                    };
                    p[\tab] = index;
                };

                ["Fundo (CC 46)", "Sinal (CC 47)"].do { |name, i|
                    tabs[i] = Button(window, Rect(15 + (i * 190), 12, 180, 32))
                        .states_([
                            [name, Color.white, Color.gray(0.3)],
                            [name, Color.black, Color.new255(215, 181, 119)]
                        ])
                        .action_({ switchTab.value(i) });
                };

                makeKnob = { |parent, rect, label, key|
                    p[\ui][key] = EZKnob(
                        parent, rect,
                        label ++ " (CC " ++ p[\cc][key] ++ ")",
                        p[\specs][key],
                        { |widget| p[\setValue].value(key, widget.value) },
                        p[\ccVals][key],
                        layout: \vert
                    ).setColors(stringColor: Color.white);
                };

                2.do { |i|
                    var page, zone;
                    zone = i + 1;
                    page = CompositeView(window, Rect(15, 55, 750, 270));
                    page.background = Color.gray(0.18);
                    pages[i] = page;
                    StaticText(page, Rect(12, 8, 720, 24))
                        .string_(if(i == 0,
                            "Fundo distante — mono / legato 0.12 s",
                            "Sinal luminoso — FM / seis vozes"))
                        .stringColor_(Color.new255(230, 202, 150));
                    p[\fields].do { |field, j|
                        var label, key, col, row;
                        key = p[\key].value(field, zone);
                        label = labels[j];
                        if(field == \localMix) {
                            label = if(i == 0, "Desgaste", "Cintilação");
                        };
                        col = j % 7;
                        row = (j / 7).floor;
                        makeKnob.value(page,
                            Rect(12 + (col * 104), 40 + (row * 110), 100, 100),
                            label, key);
                    };
                };

                footer = CompositeView(window, Rect(15, 337, 750, 226));
                footer.background = Color.gray(0.16);
                StaticText(footer, Rect(12, 8, 720, 24))
                    .string_("FX comuns — todos os mixes começam secos")
                    .stringColor_(Color.new255(230, 202, 150));

                fxKeys = [\delayMix, \delayTime, \reverbMix,
                    \reverbDecay, \masterVol];
                fxNames = ["Delay Mix", "Delay Time", "Reverb Mix",
                    "Reverb Decay", "Master Vol"];
                fxKeys.do { |key, i|
                    makeKnob.value(footer, Rect(12 + (i * 143), 40, 135, 105),
                        fxNames[i], key);
                };
                Button(footer, Rect(12, 164, 240, 36))
                    .states_([["Ouvir novamente — arco de 30 s"]])
                    .action_({ p[\startGesture].value });
                Button(footer, Rect(270, 164, 210, 36))
                    .states_([["PANIC (CC 120)", Color.white, Color.red(0.55)]])
                    .action_({ p[\panic].value });

                switchTab.value(0);
                p[\guiRoutine] = Routine({
                    loop {
                        if(p[\alive] and: { window.isClosed.not }) {
                            switchTab.value(p[\tab]);
                            p[\ui].keysValuesDo { |key, widget|
                                if(widget.value != p[\ccVals][key]) {
                                    widget.value = p[\ccVals][key];
                                };
                            };
                        };
                        0.05.wait;
                    };
                }).play(AppClock);
                window.onClose = {
                    if(p[\guiRoutine].notNil) { p[\guiRoutine].stop };
                    p[\window] = nil;
                };
                window.front;
            };
        };

        // Defined, not executed: exclusively frees Notícias de Longe.
        p[\cleanup] = {
            p[\alive] = false;
            p[\ready] = false;
            if(p[\gesture].notNil) { p[\gesture].stop };
            if(p[\guiRoutine].notNil) { p[\guiRoutine].stop };
            [\noticiasLonge_noteOn, \noticiasLonge_noteOff,
                \noticiasLonge_controls].do { |name|
                if(MIDIdef(name).notNil) { MIDIdef(name).free };
            };
            p[\synthGroup].free;
            p[\fxGroup].free;
            p[\masterGroup].free;
            p[\buses].values.do { |bus| bus.free };
            [\groupBus, \reverbBus, \masterBus].do { |key| p[key].free };
            defer {
                if(p[\window].notNil) { p[\window].close };
            };
        };

        p[\startGesture].value;
        "Notícias de Longe: um fundo quente, pequenos sinais ao longe.".postln;
    };
});
// s.boot; // handled by s.waitForBoot

// STEP 5: OPTIONAL MANUAL CLEANUP — NOT EXECUTED
// ~noticiasLonge[\cleanup].value;
}.value;
)


// Source: session_2026-12-01_15-33-29
// MODE: design
// THEME: A presente dissertação avalia a relação entre cobertura de saneamento básico e internações hospitalares por doenças de veiculação hídrica no semiárido nordes...
(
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
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    SynthDef(\saneamentoAguaVoice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var sig, env, flow, drift;
        env = EnvGen.kr(Env.adsr(0.55, 0.35, 0.72, 3.8), gate, doneAction: 2);
        drift = LFNoise1.kr(0.17).range(0.994, 1.006);
        flow = Saw.ar(freq * drift) + Pulse.ar(freq * 0.5, 0.42) + SinOsc.ar(freq * 2.002);
        sig = flow / 3.sqrt;
        sig = RLPF.ar(sig, (lpf * LFNoise1.kr(0.09).range(0.82, 1.18)).clip(40, 18000), 0.48);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65);
        sig = (sig * 1.25).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\saneamentoGotaVoice, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var sig, env, exc, pluck, bell;
        env = EnvGen.kr(Env.adsr(0.006, 0.32, 0.24, 2.0), gate, doneAction: 2);
        exc = PinkNoise.ar(0.7) + (WhiteNoise.ar(0.3) * EnvGen.kr(Env.perc(0.001, 0.035)));
        pluck = Pluck.ar(exc, Impulse.kr(0), 0.06, freq.reciprocal.clip(0.0001, 0.06), 1.8, 0.32);
        bell = SinOsc.ar(freq * 2.01, 0, EnvGen.kr(Env.perc(0.002, 0.45))) * 0.18;
        sig = (pluck * 1.8 + bell).tanh * 0.5;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.28);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55);
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\saneamentoMasterFx, {
        |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, wet, sig;
        dry = In.ar(inBus, 2);
        wet = FreeVerb2.ar(dry[0], dry[1], 1.0, fxDecay.linlin(0.2, 8.0, 0.35, 0.92).clip(0.2, 0.95), 0.32);
        wet = wet + CombC.ar(wet, 1.0, 0.375, fxDecay.clip(0.1, 8.0), 0.32);
        sig = (dry * (1.0 - fxMix.clip(0, 1))) + (wet * fxMix.clip(0, 1) * 0.8);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \saneamentoMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\saneamentoNoteOn, { |vel, num, chan, src|
        var zone;
        zone = if((num >= ~ccVals[\min1]) and: { num <= ~ccVals[\max1] }) { 0 } {
            if((num >= ~ccVals[\min2]) and: { num <= ~ccVals[\max2] }) { 1 } { -1 }
        };
        if(zone >= 0 and: { vel > 0 }) {
            if(~notes[zone][num].notNil) { ~notes[zone][num].set(\gate, 0); };
            ~notes[zone][num] = Synth(~synthGroup,
                if(zone == 0) { \saneamentoAguaVoice } { \saneamentoGotaVoice }, [
                    \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                    \vol, ~buses[if(zone == 0) { \vol1 } { \vol2 }].asMap,
                    \lpf, ~buses[if(zone == 0) { \lpf1 } { \lpf2 }].asMap,
                    \hpf, ~buses[if(zone == 0) { \hpf1 } { \hpf2 }].asMap,
                    \pan, ~buses[if(zone == 0) { \pan1 } { \pan2 }].asMap
                ]
            );
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\saneamentoNoteOff, { |vel, num, chan, src|
        2.do { |zone|
            if(~notes[zone][num].notNil) {
                ~notes[zone][num].set(\gate, 0);
                ~notes[zone][num] = nil;
            };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\saneamentoCC, { |val, ccNum|
        var key;
        key = ~cc.keys.detect { |k| ~cc[k] == ccNum };
        if(key.notNil) {
            ~ccVals[key] = case
                { [\vol1, \vol2].includes(key) } { val.linlin(0, 127, 0, 0.8) }
                { [\lpf1, \lpf2].includes(key) } { val.linexp(1, 127, 80, 14000) }
                { [\hpf1, \hpf2].includes(key) } { val.linexp(1, 127, 20, 2400) }
                { [\pan1, \pan2].includes(key) } { val.linlin(0, 127, -1, 1) }
                { key == \fxMix } { val / 127 }
                { key == \fxDecay } { val.linexp(1, 127, 0.25, 8.0) }
                { ~ccVals[key] };
            ~buses[key].set(~ccVals[key]);
        };
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var pages, specs1, specs2, specs3, makePage, selectPage;
        ~mainWin = Window("Saneamento e Saude | Semiarido 2015-2024", Rect(100, 100, 650, 390)).front;
        ~mainWin.background_(Color.fromHexString("#1A1A24"));
        StaticText(~mainWin, Rect(20, 12, 610, 38))
            .string_("AGUA, ESGOTO E INTERNACOES - painel polifonico MIDI")
            .font_(Font("Helvetica", 17, true)).stringColor_(Color.fromHexString("#A8E6E1"));
        specs1 = [
            [\vol1, "Volume agua (CC 7)", 0.0, 0.8, \lin],
            [\lpf1, "Transparencia LPF (CC 74)", 80, 14000, \exp],
            [\hpf1, "Leito HPF (CC 75)", 20, 2400, \exp],
            [\pan1, "Bacia Pan (CC 10)", -1, 1, \lin]
        ];
        specs2 = [
            [\vol2, "Volume gotas (CC 20)", 0.0, 0.8, \lin],
            [\lpf2, "Claridade LPF (CC 21)", 80, 14000, \exp],
            [\hpf2, "Corpo HPF (CC 22)", 20, 2400, \exp],
            [\pan2, "Dispersao Pan (CC 23)", -1, 1, \lin]
        ];
        specs3 = [
            [\fxMix, "Mistura FX (CC 91)", 0.0, 1.0, \lin],
            [\fxDecay, "Memoria FX (CC 92)", 0.25, 8.0, \exp]
        ];
        makePage = { |pageSpecs|
            var page;
            page = CompositeView(~mainWin, Rect(15, 100, 620, 225));
            pageSpecs.do { |item, row|
                var key, label, minVal, maxVal, warp, spec, slider, number;
                key = item[0]; label = item[1]; minVal = item[2]; maxVal = item[3]; warp = item[4];
                spec = ControlSpec(minVal, maxVal, warp);
                StaticText(page, Rect(8, 12 + (row * 48), 235, 26))
                    .string_(label).stringColor_(Color.white);
                slider = Slider(page, Rect(248, 16 + (row * 48), 270, 22))
                    .background_(Color.fromHexString("#343447"))
                    .value_(spec.unmap(~ccVals[key]));
                number = NumberBox(page, Rect(530, 12 + (row * 48), 80, 28))
                    .value_(~ccVals[key]).decimals_(3)
                    .normalColor_(Color.fromHexString("#A8E6E1"))
                    .background_(Color.fromHexString("#242434"));
                slider.action = {
                    ~ccVals[key] = spec.map(slider.value);
                    ~buses[key].set(~ccVals[key]);
                    number.value_(~ccVals[key]);
                };
                number.action = {
                    ~ccVals[key] = number.value.clip(minVal, maxVal);
                    ~buses[key].set(~ccVals[key]);
                    slider.value_(spec.unmap(~ccVals[key]));
                };
            };
            page;
        };
        pages = [makePage.value(specs1), makePage.value(specs2), makePage.value(specs3)];
        selectPage = { |index|
            pages.do { |page, i| page.visible_(i == index); };
        };
        ["1 - Cobertura de agua", "2 - Gotas / internacoes", "3 - Painel e reverb"].do { |label, i|
            Button(~mainWin, Rect(18 + (i * 205), 58, 195, 30))
                .states_([[label, Color.white, Color.fromHexString("#343447")],
                    [label, Color.black, Color.fromHexString("#79C7C0")]])
                .action = { |button|
                    3.do { |j| };
                    selectPage.value(i);
                };
        };
        selectPage.value(0);
        StaticText(~mainWin, Rect(20, 337, 610, 38))
            .string_("Zona 1: notas 24-84 | Zona 2: 36-96 | 10% mais esgoto: textura hospitalar reduzida 7.4%")
            .stringColor_(Color.fromHexString("#B8B8C8")).font_(Font("Helvetica", 11));
    };
    };
    ~cc[\openGui].value;
});
)


// Source: session_2026-12-01_15-52-14
// MODE: design
// THEME: A passagem de uma frente fria pelo litoral provoca queda acentuada nas temperaturas entre esta quinta e sexta-feira no Sul e Sudeste. Em Porto Alegre, mínima...
(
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
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~ccSpecs = (
        vol1: ControlSpec(0, 0.8, \lin), lpf1: ControlSpec(80, 18000, \exp),
        hpf1: ControlSpec(20, 2500, \exp), pan1: ControlSpec(-1, 1, \lin),
        vol2: ControlSpec(0, 0.8, \lin), lpf2: ControlSpec(80, 18000, \exp),
        hpf2: ControlSpec(20, 2500, \exp), pan2: ControlSpec(-1, 1, \lin),
        fxMix: ControlSpec(0, 0.85, \lin), fxDecay: ControlSpec(0.2, 8, \exp)
    );
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    SynthDef(\frenteFriaVento, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, vib, osc, wind, sig;
        env = EnvGen.kr(Env.adsr(0.45, 0.35, 0.72, 2.8), gate, doneAction: 2);
        vib = SinOsc.kr(0.17).range(0.985, 1.015);
        osc = (Saw.ar(freq * vib) + Pulse.ar(freq * 1.005, SinOsc.kr(0.11).range(0.25, 0.75)) + SinOsc.ar(freq * 0.5)) / 3.sqrt;
        wind = BPF.ar(PinkNoise.ar(0.7), (freq * 4 + SinOsc.kr(0.23).range(100, 600)).clip(80, 9000), 0.35, 2.2);
        sig = (osc + (wind * 0.12)) * 0.72;
        sig = RLPF.ar(sig, (lpf + (env * 1800)).clip(40, 18000), 0.35.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan));
    }).add;

    SynthDef(\frenteFriaChuva, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, strike, mod, glass, rain, gust, sig;
        env = EnvGen.kr(Env.adsr(0.008, 0.18, 0.35, 1.8), gate, doneAction: 2);
        strike = EnvGen.kr(Env.perc(0.002, 0.5), gate);
        mod = SinOsc.ar(freq * 2.01) * (freq * 1.4 * strike);
        glass = (SinOsc.ar(freq + mod) + (SinOsc.ar(freq * 1.5) * 0.3)) / 2.sqrt;
        rain = BPF.ar(WhiteNoise.ar(0.8), (freq * 3).clip(400, 14000), 0.18.clip(0.05, 1.0), 3.0).tanh;
        gust = Resonz.ar(PinkNoise.ar(0.6), (freq * 0.75).clip(80, 6000), 0.3.clip(0.05, 1.0), 2.0);
        sig = ((glass * 0.35) + (rain * 0.35) + (gust * 0.2)).tanh * 0.8;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.28.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.45.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan));
    }).add;

    SynthDef(\frenteFriaMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, dly, wet;
        sig = In.ar(inBus, 2);
        dly = CombC.ar(sig, 0.75, [0.31, 0.47], fxDecay.clip(0.2, 8.0));
        wet = FreeVerb2.ar(dly[0], dly[1], 0.65, 0.78, 0.25);
        sig = (sig * (1 - fxMix)) + (wet * fxMix);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \frenteFriaMasterFx, [
        \inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
    ]);
    ~notes = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\frenteFriaNoteOn, { |vel, num, chan, src|
        var z, old, defName, prefix;
        z = if(chan == 1) { 1 } { if(chan == 0) { 0 } { if(num < 72) { 0 } { 1 } } };
        if((vel > 0) and: { num >= ~ccVals[if(z == 0) { \min1 } { \min2 }] } and: { num <= ~ccVals[if(z == 0) { \max1 } { \max2 }] }) {
            old = ~notes[z][num];
            if(old.notNil) { old.set(\gate, 0); };
            defName = if(z == 0) { \frenteFriaVento } { \frenteFriaChuva };
            prefix = if(z == 0) { "1" } { "2" };
            ~notes[z][num] = Synth(defName, [
                \out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
                \vol, ~buses[("vol" ++ prefix).asSymbol].asMap,
                \lpf, ~buses[("lpf" ++ prefix).asSymbol].asMap,
                \hpf, ~buses[("hpf" ++ prefix).asSymbol].asMap,
                \pan, ~buses[("pan" ++ prefix).asSymbol].asMap
            ], ~synthGroup);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\frenteFriaNoteOff, { |vel, num, chan, src|
        var z, old;
        z = if(chan == 1) { 1 } { if(chan == 0) { 0 } { if(num < 72) { 0 } { 1 } } };
        old = ~notes[z][num];
        if(old.notNil) {
            old.set(\gate, 0);
            ~notes[z][num] = nil;
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\frenteFriaCC, { |val, ccNum|
        var key, mapped;
        key = switch(ccNum,
            ~cc[\vol1], { \vol1 }, ~cc[\lpf1], { \lpf1 },
            ~cc[\hpf1], { \hpf1 }, ~cc[\pan1], { \pan1 },
            ~cc[\vol2], { \vol2 }, ~cc[\lpf2], { \lpf2 },
            ~cc[\hpf2], { \hpf2 }, ~cc[\pan2], { \pan2 },
            ~cc[\fxMix], { \fxMix }, ~cc[\fxDecay], { \fxDecay }
        );
        if(key.notNil) {
            mapped = ~ccSpecs[key].map(val / 127);
            ~ccVals[key] = mapped;
            ~buses[key].set(mapped);
        };
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var specs1, specs2, specsFx, header, prev, next;
        specs1 = [[\vol1, "Vento / Vol CC7"], [\lpf1, "Frente / LPF CC74"], [\hpf1, "Ar frio / HPF CC75"], [\pan1, "Litoral / Pan CC10"]];
        specs2 = [[\vol2, "Chuva / Vol CC20"], [\lpf2, "Nuvens / LPF CC21"], [\hpf2, "Pancadas / HPF CC22"], [\pan2, "Rajadas / Pan CC23"]];
        specsFx = [[\fxMix, "Garoa / FX Mix CC91"], [\fxDecay, "Frente / Decay CC92"]];
        ~pageNames = ["PORTO ALEGRE - vento 11/19 C", "SAO PAULO - chuva e rajadas", "FRENTE FRIA - master"];
        ~pageIndex = 0;
        ~buildPage = { |specs|
            var view;
            view = View();
            view.layout_(VLayout(*specs.collect({ |spec|
                var key, label, cs, row, slider, readout;
                key = spec[0];
                label = spec[1];
                cs = ~ccSpecs[key];
                readout = StaticText().string_(~ccVals[key].round(0.01).asString).minWidth_(70);
                slider = Slider().orientation_(\horizontal).value_(cs.unmap(~ccVals[key]));
                slider.action_({ |sl|
                    var value;
                    value = cs.map(sl.value);
                    ~ccVals[key] = value;
                    ~buses[key].set(value);
                    readout.string_(value.round(0.01).asString);
                });
                row = View().layout_(HLayout(StaticText().string_(label).minWidth_(210), slider, readout));
                row;
            })));
            view;
        };
        ~pageViews = [~buildPage.(specs1), ~buildPage.(specs2), ~buildPage.(specsFx)];
        ~mainWin = Window("Frente Fria no Litoral", Rect(100, 100, 660, 360));
        ~mainWin.background_(Color.fromHexString("#1A1A24"));
        header = StaticText().string_(~pageNames[0]).stringColor_(Color.fromHexString("#B9DDF2")).align_(\center);
        prev = Button().states_([["< Zona anterior"]]);
        next = Button().states_([["Proxima zona >"]]);
        ~pageStack = StackLayout(~pageViews[0], ~pageViews[1], ~pageViews[2]).index_(0);
        prev.action_({
            ~pageIndex = (~pageIndex + 2) % 3;
            ~pageStack.index_(~pageIndex);
            header.string_(~pageNames[~pageIndex]);
        });
        next.action_({
            ~pageIndex = (~pageIndex + 1) % 3;
            ~pageStack.index_(~pageIndex);
            header.string_(~pageNames[~pageIndex]);
        });
        ~mainWin.layout = VLayout(header, View().layout_(~pageStack), HLayout(prev, next));
        ~mainWin.front;
    };
    };
    ~cc[\openGui].value;
});
)


// Source: session_2026-12-01_16-39-04
// MODE: design
// THEME: Meu bem, desde que você partiu para aquela temporada fora, até o silêncio da casa ganhou outro peso. Guardo no bolso do casaco o bilhete que você deixou em c...
(
~bilheteNoBolso = Event.new;
~bilheteNoBolso[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~bilheteInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~bilheteUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~bilheteInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~bilheteInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~bilheteInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~bilheteInDevice.isNil) {
        ~bilheteInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~bilheteInDevice.isNil) {
        ~bilheteInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~bilheteInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~bilheteInDevice = MIDIClient.sources.first;
    };
    if(~bilheteInDevice.notNil) {
        try { MIDIIn.connect(0, ~bilheteInDevice); } { MIDIIn.connectAll; };
        ~bilheteUid = ~bilheteInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~bilheteUid = nil;
    };
};

s.waitForBoot({
    ~bilheteNoBolso[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~bilheteNoBolso[\buses] = IdentityDictionary.new;
    ~bilheteNoBolso[\ccVals].keysValuesDo { |k, v|
        ~bilheteNoBolso[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~bilheteNoBolso[\masterBus] = Bus.audio(s, 2);
    ~bilheteNoBolso[\synthGroup] = Group.new(s);
    ~bilheteNoBolso[\fxGroup] = Group.after(~bilheteNoBolso[\synthGroup]);

    SynthDef(\bilheteVoice1, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, vibrato, osc, body, sig;
        env = EnvGen.kr(Env.adsr(0.32, 0.38, 0.76, 2.4), gate, doneAction: 2);
        vibrato = SinOsc.kr(4.7, 0, 0.0025) * env;
        osc = Mix(Saw.ar(freq * (1 + vibrato) * [0.985, 0.995, 1.0, 1.005, 1.015])) / 5.sqrt;
        body = SinOsc.ar(freq * 0.5) * 0.18 + Pulse.ar(freq * (1 + vibrato), 0.42) * 0.17;
        sig = (osc * 0.52 + body) * 0.72;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.48.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        sig = sig.softclip;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    SynthDef(\bilheteVoice2, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, strikeEnv, exciter, string, fm, sig;
        env = EnvGen.kr(Env.adsr(0.018, 0.6, 0.48, 2.8), gate, doneAction: 2);
        strikeEnv = EnvGen.kr(Env.perc(0.003, 1.1), gate);
        exciter = WhiteNoise.ar(0.35) + PinkNoise.ar(0.18);
        string = Pluck.ar(exciter, Impulse.kr(0), freq.reciprocal, freq.reciprocal, 5.2, 0.32) * 1.8;
        fm = SinOsc.ar(freq + (SinOsc.ar(freq * 2.01) * freq * 1.4 * strikeEnv)) * 0.38;
        sig = (string * 0.62 + fm).tanh * 0.62;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.36.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    SynthDef(\bilheteMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, echoes, wet, mix;
        sig = In.ar(inBus, 2);
        echoes = [
            CombC.ar(sig[0], 0.6, 0.237, fxDecay.clip(0.2, 7.0)),
            CombC.ar(sig[1], 0.6, 0.311, fxDecay.clip(0.2, 7.0))
        ];
        wet = FreeVerb2.ar(echoes[0], echoes[1], 0.72, 0.82, 0.28);
        mix = fxMix.clip(0.0, 0.85);
        sig = (sig * (1 - mix)) + (wet * mix);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~bilheteNoBolso[\masterFx] = Synth.tail(~bilheteNoBolso[\fxGroup], \bilheteMasterFx, [
        \inBus, ~bilheteNoBolso[\masterBus].index, \out, 0,
        \fxMix, ~bilheteNoBolso[\buses][\fxMix].asMap,
        \fxDecay, ~bilheteNoBolso[\buses][\fxDecay].asMap
    ]);
    ~bilheteNoBolso[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\bilheteNoteOn, { |vel, num, chan, src|
        var layers, defName;
        if(vel == 0) {
            ~bilheteNoBolso[\notes].do { |layer|
                var old;
                old = layer[num];
                if(old.notNil) { old.set(\gate, 0); layer[num] = nil; };
            };
        } {
            layers = if(chan == 1) { [1] } { if(chan == 2) { [0, 1] } { [0] } };
            layers.do { |layerIndex|
                var old, minKey, maxKey;
                minKey = if(layerIndex == 0) { \min1 } { \min2 };
                maxKey = if(layerIndex == 0) { \max1 } { \max2 };
                if(num >= ~bilheteNoBolso[\ccVals][minKey] and: { num <= ~bilheteNoBolso[\ccVals][maxKey] }) {
                    old = ~bilheteNoBolso[\notes][layerIndex][num];
                    if(old.notNil) { old.set(\gate, 0); };
                    defName = if(layerIndex == 0) { \bilheteVoice1 } { \bilheteVoice2 };
                    ~bilheteNoBolso[\notes][layerIndex][num] = Synth(defName, [
                        \out, ~bilheteNoBolso[\masterBus].index,
                        \freq, num.midicps, \vel, vel / 127,
                        \vol, ~bilheteNoBolso[\buses][if(layerIndex == 0) { \vol1 } { \vol2 }].asMap,
                        \lpf, ~bilheteNoBolso[\buses][if(layerIndex == 0) { \lpf1 } { \lpf2 }].asMap,
                        \hpf, ~bilheteNoBolso[\buses][if(layerIndex == 0) { \hpf1 } { \hpf2 }].asMap,
                        \pan, ~bilheteNoBolso[\buses][if(layerIndex == 0) { \pan1 } { \pan2 }].asMap
                    ], ~bilheteNoBolso[\synthGroup]);
                };
            };
        };
    }, srcID: ~bilheteUid);

    MIDIdef.noteOff(\bilheteNoteOff, { |vel, num, chan, src|
        ~bilheteNoBolso[\notes].do { |layer|
            var old;
            old = layer[num];
            if(old.notNil) { old.set(\gate, 0); layer[num] = nil; };
        };
    }, srcID: ~bilheteUid);

    MIDIdef.cc(\bilheteCC, { |val, ccNum|
        var key, newVal;
        key = ~bilheteNoBolso[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            newVal = switch(key,
                \vol1, { val.linlin(0, 127, 0.0, 0.8) },
                \vol2, { val.linlin(0, 127, 0.0, 0.8) },
                \lpf1, { val.linexp(1, 127, 80, 14000) },
                \lpf2, { val.linexp(1, 127, 80, 16000) },
                \hpf1, { val.linexp(1, 127, 30, 3000) },
                \hpf2, { val.linexp(1, 127, 30, 4000) },
                \pan1, { val.linlin(0, 127, -1, 1) },
                \pan2, { val.linlin(0, 127, -1, 1) },
                \fxMix, { val.linlin(0, 127, 0.0, 0.8) },
                \fxDecay, { val.linlin(0, 127, 0.25, 6.0) }
            );
            if(newVal.notNil) {
                ~bilheteNoBolso[\ccVals][key] = newVal;
                ~bilheteNoBolso[\buses][key].set(newVal);
            };
        };
    }, srcID: ~bilheteUid);

    ~bilheteNoBolso[\pageIndex] = 0;
    ~bilheteNoBolso[\openGui] = {
        defer {
            var specs, pages, buildPage, titleFont;
            specs = [
                [\vol1, "Zona 1 - Vol (CC7)", 0.0, 0.8, 0.001],
                [\lpf1, "Zona 1 - Lowpass (CC74)", 80, 14000, 1],
                [\hpf1, "Zona 1 - Highpass (CC75)", 30, 3000, 1],
                [\pan1, "Zona 1 - Pan (CC10)", -1, 1, 0.01],
                [\min1, "Zona 1 - Nota minima", 0, 127, 1],
                [\max1, "Zona 1 - Nota maxima", 0, 127, 1],
                [\vol2, "Zona 2 - Vol (CC20)", 0.0, 0.8, 0.001],
                [\lpf2, "Zona 2 - Lowpass (CC21)", 80, 16000, 1],
                [\hpf2, "Zona 2 - Highpass (CC22)", 30, 4000, 1],
                [\pan2, "Zona 2 - Pan (CC23)", -1, 1, 0.01],
                [\min2, "Zona 2 - Nota minima", 0, 127, 1],
                [\max2, "Zona 2 - Nota maxima", 0, 127, 1],
                [\fxMix, "Saudade - FX Mix (CC91)", 0.0, 0.8, 0.001],
                [\fxDecay, "Metro distante - FX Decay (CC92)", 0.25, 6.0, 0.01]
            ];
            pages = [specs[0..5], specs[6..11], specs[12..13]];
            ~bilheteNoBolso[\mainWin] = Window("Bilhete no Bolso | polifonia MIDI", Rect(100, 100, 690, 470));
            ~bilheteNoBolso[\mainWin].view.background = Color.fromHexString("#1A1A24");
            titleFont = Font("Helvetica", 18, true);
            buildPage = { |pageIndex|
                var container, grid;
                container = View().background = Color.fromHexString("#1A1A24");
                grid = GridLayout.new;
                pages[pageIndex].do { |spec, row|
                    var key, label, low, high, step, current, valueText, slider;
                    key = spec[0]; label = spec[1]; low = spec[2]; high = spec[3]; step = spec[4];
                    current = ~bilheteNoBolso[\ccVals][key];
                    valueText = StaticText().stringColor_(Color.fromHexString("#D9C8B4")).fixedWidth_(85);
                    valueText.string = if(step == 1) { current.round(1).asInteger.asString } { current.round(step).asString };
                    slider = Slider().orientation_(\horizontal).value_((current - low) / (high - low));
                    slider.action = { |sl|
                        var v;
                        v = sl.value.linlin(0, 1, low, high);
                        if(step == 1) { v = v.round(1); };
                        ~bilheteNoBolso[\ccVals][key] = v;
                        ~bilheteNoBolso[\buses][key].set(v);
                        valueText.string = if(step == 1) { v.asInteger.asString } { v.round(step).asString };
                    };
                    grid.add(StaticText().string_(label).stringColor_(Color.fromHexString("#EEE7DF")), row, 0);
                    grid.add(slider, row, 1);
                    grid.add(valueText, row, 2);
                };
                grid.setColumnStretch(1, 1);
                container.layout = grid;
                container
            };
            ~bilheteNoBolso[\pageView] = buildPage.(~bilheteNoBolso[\pageIndex]);
            ~bilheteNoBolso[\pageLabel] = StaticText().string_("1 / 3").align_(\center).stringColor_(Color.white);
            ~bilheteNoBolso[\mainWin].layout = VLayout(
                StaticText().string_("Bilhete no Bolso").font_(titleFont).stringColor_(Color.fromHexString("#E8C9A9")).align_(\center),
                StaticText().string_("CH1: casaco e memoria | CH2: metal e multidao | CH3: ambas").stringColor_(Color.fromHexString("#AAA7B8")).align_(\center),
                ~bilheteNoBolso[\pageView],
                HLayout(
                    Button().states_([["< Anterior"]]).action_({
                        ~bilheteNoBolso[\pageIndex] = (~bilheteNoBolso[\pageIndex] - 1).clip(0, 2);
                        ~bilheteNoBolso[\pageView].remove;
                        ~bilheteNoBolso[\pageView] = buildPage.(~bilheteNoBolso[\pageIndex]);
                        ~bilheteNoBolso[\mainWin].layout.insert(~bilheteNoBolso[\pageView], 2);
                        ~bilheteNoBolso[\pageLabel].string = (~bilheteNoBolso[\pageIndex] + 1).asString ++ " / 3";
                    }),
                    ~bilheteNoBolso[\pageLabel],
                    Button().states_([["Proxima >"]]).action_({
                        ~bilheteNoBolso[\pageIndex] = (~bilheteNoBolso[\pageIndex] + 1).clip(0, 2);
                        ~bilheteNoBolso[\pageView].remove;
                        ~bilheteNoBolso[\pageView] = buildPage.(~bilheteNoBolso[\pageIndex]);
                        ~bilheteNoBolso[\mainWin].layout.insert(~bilheteNoBolso[\pageView], 2);
                        ~bilheteNoBolso[\pageLabel].string = (~bilheteNoBolso[\pageIndex] + 1).asString ++ " / 3";
                    })
                )
            );
            ~bilheteNoBolso[\mainWin].front;
        };
    };
    ~bilheteNoBolso[\openGui].value;
});
)


// Source: session_2026-12-01_16-44-32
// MODE: design
// THEME: Imagem industrial dramática do interior de um alto-forno siderúrgico, onde uma torrente incandescente de aço líquido alaranjado é despejada de um cadinho gig...
(
~paranapiacabaSynth = Event.new;
~paranapiacabaSynth[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~paranapiacabaDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~paranapiacabaUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~paranapiacabaDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~paranapiacabaDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~paranapiacabaDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~paranapiacabaDevice.isNil) {
        ~paranapiacabaDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~paranapiacabaDevice.isNil) {
        ~paranapiacabaDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~paranapiacabaDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~paranapiacabaDevice = MIDIClient.sources.first;
    };
    if(~paranapiacabaDevice.notNil) {
        try { MIDIIn.connect(0, ~paranapiacabaDevice.uid); } { MIDIIn.connectAll; };
        ~paranapiacabaUid = ~paranapiacabaDevice.uid;
    } {
        MIDIIn.connectAll;
        ~paranapiacabaUid = nil;
    };
};

s.waitForBoot({
    var n = ~paranapiacabaSynth;

    n[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0,
        min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0,
        min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    n[\buses] = IdentityDictionary.new;
    n[\ccVals].keysValuesDo { |k, v| n[\buses][k] = Bus.control(s, 1).set(v); };
    n[\masterBus] = Bus.audio(s, 2);
    n[\synthGroup] = Group.new(s);
    n[\fxGroup] = Group.after(n[\synthGroup]);
    n[\notes] = Array.fill(2, { Array.newClear(128) });
    n[\sliders] = IdentityDictionary.new;
    n[\valueLabels] = IdentityDictionary.new;
    n[\specs] = IdentityDictionary.new;

    // Zone 1: the station clock, struck bronze and inharmonic steel.
    SynthDef(\paranapiacabaVoice1, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, vib, core, strike, sig;
        env = EnvGen.kr(Env.adsr(0.012, 0.38, 0.52, 1.5), gate, doneAction: 2);
        vib = SinOsc.kr(4.7, 0, freq * 0.0018);
        core = Mix.new([
            SinOsc.ar(freq + vib, 0, 0.72),
            SinOsc.ar((freq * 2.756) + vib, 0, 0.34),
            SinOsc.ar(freq * 5.404, 0, 0.17),
            SinOsc.ar(freq * 8.933, 0, 0.08)
        ]) / 4.sqrt;
        strike = BPF.ar(PinkNoise.ar(0.6), (freq * 7.2).clip(100, 14000), 0.18.clip(0.05, 1.0));
        strike = strike * EnvGen.kr(Env.perc(0.001, 0.16), gate) * 2.2;
        sig = ((core * 0.85) + (strike * 0.32)).tanh * 0.72;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = Pan2.ar(sig, pan.clip(-1, 1));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    // Zone 2: wet Atlantic fog moving through funicular cables.
    SynthDef(\paranapiacabaVoice2, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, drift, fog, cables, sig;
        env = EnvGen.kr(Env.adsr(0.65, 1.1, 0.72, 2.8), gate, doneAction: 2);
        drift = SinOsc.kr(0.17, 0, freq * 0.006) + LFNoise1.kr(0.3, freq * 0.003);
        cables = Mix.new([
            Saw.ar(freq + drift),
            Pulse.ar((freq * 0.997) + drift, SinOsc.kr(0.11).range(0.32, 0.68)),
            Saw.ar((freq * 1.504) + drift, 0.38)
        ]) / 3.sqrt;
        fog = LPF.ar(PinkNoise.ar(0.22), SinOsc.kr(0.09).range(500, 1800));
        sig = ((cables * 0.75) + (fog * 0.28)).tanh * 0.72;
        sig = RLPF.ar(sig, (lpf * SinOsc.kr(0.07).range(0.72, 1.15)).clip(40, 18000), 0.48.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.75.clip(0.05, 1.0));
        sig = Pan2.ar(sig, (pan + SinOsc.kr(0.05, 0, 0.16)).clip(-1, 1));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\paranapiacabaMasterFx, {
        |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echo, wet, sig, mix, decay;
        dry = In.ar(inBus, 2);
        mix = fxMix.clip(0, 0.85);
        decay = fxDecay.clip(0.2, 8.0);
        echo = CombC.ar(dry, 0.65, [0.173, 0.227], decay.clip(0.2, 5.5));
        wet = GVerb.ar((dry + (echo * 0.24)).sum, 85, decay, 0.55, 0.5, 15, 0.35, 0.25);
        sig = dry + (echo * mix * 0.20) + (wet * mix * 0.42);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    n[\masterFx] = Synth.tail(n[\fxGroup], \paranapiacabaMasterFx, [
        \inBus, n[\masterBus].index, \out, 0,
        \fxMix, n[\buses][\fxMix].asMap,
        \fxDecay, n[\buses][\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\paranapiacabaNoteOn, { |vel, num, chan, src|
        var zone, old, freq, defName;
        zone = if(chan == 1) { 1 } { 0 };
        old = n[\notes][zone][num];
        if(old.notNil) { old.set(\gate, 0); };
        freq = num.midicps;
        defName = if(zone == 0) { \paranapiacabaVoice1 } { \paranapiacabaVoice2 };
        n[\notes][zone][num] = Synth(n[\synthGroup], defName, [
            \out, n[\masterBus].index, \freq, freq, \vel, vel / 127,
            \vol, n[\buses][("vol" ++ (zone + 1)).asSymbol].asMap,
            \lpf, n[\buses][("lpf" ++ (zone + 1)).asSymbol].asMap,
            \hpf, n[\buses][("hpf" ++ (zone + 1)).asSymbol].asMap,
            \pan, n[\buses][("pan" ++ (zone + 1)).asSymbol].asMap
        ]);
    }, srcID: ~paranapiacabaUid);

    MIDIdef.noteOff(\paranapiacabaNoteOff, { |vel, num, chan, src|
        var zone, voice;
        zone = if(chan == 1) { 1 } { 0 };
        voice = n[\notes][zone][num];
        if(voice.notNil) {
            voice.set(\gate, 0);
            n[\notes][zone][num] = nil;
        };
    }, srcID: ~paranapiacabaUid);

    MIDIdef.cc(\paranapiacabaCC, { |val, ccNum|
        n[\cc].keysValuesDo { |key, number|
            var mapped;
            if(ccNum == number) {
                mapped = case
                    { key.asString.beginsWith("vol") } { val.linlin(0, 127, 0, 0.8) }
                    { key.asString.beginsWith("lpf") } { val.linexp(1, 127, 80, 12000) }
                    { key.asString.beginsWith("hpf") } { val.linexp(1, 127, 20, 4000) }
                    { key.asString.beginsWith("pan") } { val.linlin(0, 127, -1, 1) }
                    { key == \fxMix } { val.linlin(0, 127, 0, 0.8) }
                    { val.linexp(1, 127, 0.2, 8.0) };
                n[\ccVals][key] = mapped;
                n[\buses][key].set(mapped);
                defer {
                    if(n[\sliders][key].notNil) {
                        n[\sliders][key].value_(n[\specs][key].unmap(mapped));
                        n[\valueLabels][key].string_(mapped.round(0.01).asString);
                    };
                };
            };
        };
    }, srcID: ~paranapiacabaUid);

    n[\openGui] = {
        defer {
            var pages, stack, buttons, specs;
            if(n[\mainWin].notNil and: { n[\mainWin].isClosed.not }) {
                n[\mainWin].front;
            } {
                n[\mainWin] = Window("Paranapiacaba - Clock, Steel and Fog", Rect(100, 100, 640, 390)).front;
                n[\mainWin].background_(Color.fromHexString("#1A1A24"));
                pages = Array.fill(3, { View().background_(Color.fromHexString("#1A1A24")) });
                pages.do { |page| page.layout_(VLayout().spacing_(7).margins_(12)); };
                buttons = ["1  Station Clock", "2  Funicular Fog", "3  Master Mist"].collect { |name, i|
                    Button().states_([[name, Color.white, Color.fromHexString("#414152")]])
                        .action_({ stack.index = i; });
                };
                specs = [
                    [\vol1, "Clock level / CC 7", ControlSpec(0, 0.8), 0],
                    [\lpf1, "Metal brilliance / CC 74", ControlSpec(80, 12000, \exp), 0],
                    [\hpf1, "Clock body cut / CC 75", ControlSpec(20, 4000, \exp), 0],
                    [\pan1, "Clock panorama / CC 10", ControlSpec(-1, 1), 0],
                    [\vol2, "Fog level / CC 20", ControlSpec(0, 0.8), 1],
                    [\lpf2, "Mist opening / CC 21", ControlSpec(80, 12000, \exp), 1],
                    [\hpf2, "Cable depth / CC 22", ControlSpec(20, 4000, \exp), 1],
                    [\pan2, "Fog panorama / CC 23", ControlSpec(-1, 1), 1],
                    [\fxMix, "Atlantic reverb / CC 91", ControlSpec(0, 0.8), 2],
                    [\fxDecay, "Station decay / CC 92", ControlSpec(0.2, 8, \exp), 2]
                ];
                specs.do { |item|
                    var key, label, spec, pageIndex, row, slider, valueText;
                    key = item[0]; label = item[1]; spec = item[2]; pageIndex = item[3];
                    n[\specs][key] = spec;
                    pages[pageIndex].layout.add(StaticText().string_(label).stringColor_(Color.fromHexString("#D8D8E8")));
                    valueText = StaticText().string_(n[\ccVals][key].round(0.01).asString)
                        .stringColor_(Color.fromHexString("#AEBED0")).fixedWidth_(70);
                    slider = Slider().orientation_(\horizontal).value_(spec.unmap(n[\ccVals][key]))
                        .action_({ |sl|
                            var mapped;
                            mapped = spec.map(sl.value);
                            n[\ccVals][key] = mapped;
                            n[\buses][key].set(mapped);
                            valueText.string_(mapped.round(0.01).asString);
                        });
                    row = HLayout(slider, valueText);
                    pages[pageIndex].layout.add(row);
                    n[\sliders][key] = slider;
                    n[\valueLabels][key] = valueText;
                };
                pages.do { |page| page.layout.add(nil, 1); };
                stack = StackLayout(pages[0], pages[1], pages[2]);
                n[\mainWin].layout_(VLayout(HLayout(*buttons), stack));
            };
        };
    };
    n[\openGui].value;
});
)


// Source: session_2026-12-02_07-29-03
// MODE: design
// THEME: E agora vou te revelar que justamente cabeças como a tua constituem a população do inferno. Não é muito fácil entrar ali.
(
// "Cabecas como a tua": um coro claustrofobico e o bronze de uma porta estreita.
~cabecaInferno = Event.new;
~cabecaInferno[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~cabecaInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~cabecaUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~cabecaInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~cabecaInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~cabecaInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~cabecaInDevice.isNil) {
        ~cabecaInDevice = MIDIClient.sources.detect { |src|
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~cabecaInDevice.isNil) {
        ~cabecaInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~cabecaInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~cabecaInDevice = MIDIClient.sources.first;
    };
    if(~cabecaInDevice.notNil) {
        try { MIDIIn.connect(0, ~cabecaInDevice); } { MIDIIn.connectAll; };
        ~cabecaUid = ~cabecaInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~cabecaUid = nil;
    };
};

s.waitForBoot({
    ~cabecaInferno[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~cabecaInferno[\buses] = IdentityDictionary.new;
    ~cabecaInferno[\ccVals].keysValuesDo { |k, v|
        ~cabecaInferno[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~cabecaInferno[\masterBus] = Bus.audio(s, 2);
    ~cabecaInferno[\synthGroup] = Group.new(s);
    ~cabecaInferno[\fxGroup] = Group.after(~cabecaInferno[\synthGroup]);
    ~cabecaInferno[\notes] = Array.fill(2, { Array.newClear(128) });
    ~cabecaInferno[\widgets] = IdentityDictionary.new;
    ~cabecaInferno[\voiceDefs] = [\cabecaInfernoVoice1, \cabecaInfernoVoice2];
    ~cabecaInferno[\zoneKeys] = [
        [\vol1, \lpf1, \hpf1, \pan1],
        [\vol2, \lpf2, \hpf2, \pan2]
    ];
    ~cabecaInferno[\rangeKeys] = [[\min1, \max1], [\min2, \max2]];

    // Zona 1: cabecas aglomeradas, desafinadas, respirando no escuro.
    SynthDef(\cabecaInfernoVoice1, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var env, pitch, osc, breath, sig, cutoff;
        env = EnvGen.kr(Env.adsr(0.08, 0.35, 0.68, 1.8), gate, doneAction: 2);
        pitch = Lag.kr(freq, 0.035);
        osc = Mix([
            Saw.ar(pitch * 0.997),
            Saw.ar(pitch * 1.004),
            Pulse.ar(pitch * 0.5, SinOsc.kr(0.17).range(0.2, 0.8)),
            SinOsc.ar(pitch * 1.5)
        ]) / 4.sqrt;
        breath = BPF.ar(PinkNoise.ar(0.5), (pitch * 3.1).clip(40, 18000), 0.3) * 1.8;
        sig = (osc + (breath * 0.12)) * 0.72;
        cutoff = (lpf * (0.38 + (env * 0.62))).clip(40, 18000);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = RLPF.ar(sig, cutoff, 0.38.clip(0.05, 1.0));
        sig = (sig * 1.4).tanh;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    // Zona 2: ressoancias inarmonicas; a porta responde, mas quase nao se abre.
    SynthDef(\cabecaInfernoVoice2, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var env, pitch, metal, body, sig;
        env = EnvGen.kr(Env.adsr(0.006, 0.22, 0.45, 1.5), gate, doneAction: 2);
        pitch = Lag.kr(freq, 0.012);
        metal = Klank.ar(
            Ref([
                [pitch, pitch * 2.756, pitch * 4.07, pitch * 5.43],
                [0.55, 0.32, 0.22, 0.12],
                [1.6, 1.1, 0.7, 0.4]
            ]),
            PinkNoise.ar(0.35)
        );
        metal = (metal * 4.5).tanh;
        body = SinOsc.ar(pitch + (SinOsc.ar(pitch * 1.414) * pitch * 0.32)) * 0.5;
        sig = ((metal * 0.62) + (body * 0.38)).tanh;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55.clip(0.05, 1.0));
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.32.clip(0.05, 1.0));
        sig = (sig * 1.25).tanh;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan.clip(-1, 1)));
    }).add;

    SynthDef(\cabecaInfernoMasterFx, {
        |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, dry, echo, wet, mix, room;
        sig = In.ar(inBus, 2);
        dry = sig;
        echo = CombC.ar(dry, 0.5, [0.173, 0.229], fxDecay.clip(0.1, 8.0));
        room = (fxDecay / 8).clip(0.2, 0.95);
        wet = FreeVerb2.ar(echo[0], echo[1], 1.0, room, 0.4);
        mix = fxMix.clip(0.0, 0.9);
        sig = (dry * (1 - mix)) + (wet * mix);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    ~cabecaInferno[\mapCc] = { |key, val|
        var norm, result;
        norm = val / 127;
        result = switch(key,
            \vol1, { norm * 0.8 },
            \vol2, { norm * 0.8 },
            \lpf1, { norm.linexp(0, 1, 80, 12000) },
            \lpf2, { norm.linexp(0, 1, 80, 12000) },
            \hpf1, { norm.linexp(0, 1, 20, 4000) },
            \hpf2, { norm.linexp(0, 1, 20, 4000) },
            \pan1, { (norm * 2) - 1 },
            \pan2, { (norm * 2) - 1 },
            \fxMix, { norm * 0.85 },
            \fxDecay, { norm.linexp(0, 1, 0.3, 8.0) },
            { norm }
        );
        result;
    };

    s.sync;
    ~cabecaInferno[\masterFx] = Synth.tail(~cabecaInferno[\fxGroup], \cabecaInfernoMasterFx, [
        \inBus, ~cabecaInferno[\masterBus].index,
        \out, 0,
        \fxMix, ~cabecaInferno[\buses][\fxMix].asMap,
        \fxDecay, ~cabecaInferno[\buses][\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\cabecaInfernoNoteOn, { |vel, num, chan, src|
        var frequency, velocity;
        frequency = num.midicps;
        velocity = (vel / 127).clip(0.01, 1.0);
        2.do { |zone|
            var range, keys, old, buses;
            range = ~cabecaInferno[\rangeKeys][zone];
            if((num >= ~cabecaInferno[\ccVals][range[0]]) and: {
                num <= ~cabecaInferno[\ccVals][range[1]]
            }) {
                keys = ~cabecaInferno[\zoneKeys][zone];
                buses = ~cabecaInferno[\buses];
                old = ~cabecaInferno[\notes][zone][num];
                if(old.notNil) { old.set(\gate, 0); };
                ~cabecaInferno[\notes][zone][num] = Synth(
                    ~cabecaInferno[\voiceDefs][zone],
                    [
                        \out, ~cabecaInferno[\masterBus].index,
                        \freq, frequency, \gate, 1, \vel, velocity,
                        \vol, buses[keys[0]].asMap,
                        \lpf, buses[keys[1]].asMap,
                        \hpf, buses[keys[2]].asMap,
                        \pan, buses[keys[3]].asMap
                    ],
                    ~cabecaInferno[\synthGroup]
                );
            };
        };
    }, srcID: ~cabecaUid);

    MIDIdef.noteOff(\cabecaInfernoNoteOff, { |vel, num, chan, src|
        2.do { |zone|
            var voice;
            voice = ~cabecaInferno[\notes][zone][num];
            if(voice.notNil) {
                voice.set(\gate, 0);
                ~cabecaInferno[\notes][zone][num] = nil;
            };
        };
    }, srcID: ~cabecaUid);

    MIDIdef.cc(\cabecaInfernoCC, { |val, ccNum, chan, src|
        ~cabecaInferno[\cc].keysValuesDo { |key, number|
            var mapped;
            if(ccNum == number) {
                mapped = ~cabecaInferno[\mapCc].value(key, val);
                ~cabecaInferno[\ccVals][key] = mapped;
                ~cabecaInferno[\buses][key].set(mapped);
                defer {
                    var item;
                    item = ~cabecaInferno[\widgets][key];
                    if(item.notNil and: { ~cabecaInferno[\mainWin].notNil }) {
                        item[0].value_(item[1].unmap(mapped));
                        item[2].string_(mapped.round(0.01).asString);
                    };
                };
            };
        };
    }, srcID: ~cabecaUid);

    ~cabecaInferno[\openGui] = {
        defer {
            var win, pages, specs, titles, pageIndex, header, previous, next;
            if(~cabecaInferno[\mainWin].notNil) {
                ~cabecaInferno[\mainWin].front;
            } {
                pageIndex = 0;
                titles = [
                    "01 / ZONA 1 - A MULTIDAO",
                    "02 / ZONA 2 - A PORTA ESTREITA",
                    "03 / MASTER - O LIMIAR"
                ];
                specs = [
                    [
                        [\vol1, "Vol 1 (CC 7)", ControlSpec(0, 0.8)],
                        [\lpf1, "LPF 1 (CC 74)", ControlSpec(80, 12000, \exp)],
                        [\hpf1, "HPF 1 (CC 75)", ControlSpec(20, 4000, \exp)],
                        [\pan1, "Pan 1 (CC 10)", ControlSpec(-1, 1)],
                        [\min1, "Nota minima 1", ControlSpec(0, 127, \lin, 1)],
                        [\max1, "Nota maxima 1", ControlSpec(0, 127, \lin, 1)]
                    ],
                    [
                        [\vol2, "Vol 2 (CC 20)", ControlSpec(0, 0.8)],
                        [\lpf2, "LPF 2 (CC 21)", ControlSpec(80, 12000, \exp)],
                        [\hpf2, "HPF 2 (CC 22)", ControlSpec(20, 4000, \exp)],
                        [\pan2, "Pan 2 (CC 23)", ControlSpec(-1, 1)],
                        [\min2, "Nota minima 2", ControlSpec(0, 127, \lin, 1)],
                        [\max2, "Nota maxima 2", ControlSpec(0, 127, \lin, 1)]
                    ],
                    [
                        [\fxMix, "Inferno Mix (CC 91)", ControlSpec(0, 0.85)],
                        [\fxDecay, "Decay (CC 92)", ControlSpec(0.3, 8, \exp)]
                    ]
                ];
                win = Window("CABECAS DO INFERNO | Poly MIDI", Rect(100, 100, 620, 360));
                win.background_(Color.fromHexString("#1A1A24"));
                ~cabecaInferno[\mainWin] = win;
                header = StaticText(win, Rect(70, 14, 480, 30))
                    .string_(titles[0])
                    .align_(\center)
                    .stringColor_(Color.fromHexString("#E66A55"))
                    .font_(Font("Helvetica", 15, true));
                previous = Button(win, Rect(20, 14, 40, 30)).states_([["<"]]);
                next = Button(win, Rect(560, 14, 40, 30)).states_([[">"]]);
                pages = 3.collect { |pIdx|
                    var page;
                    page = View(win, Rect(20, 55, 580, 255));
                    specs[pIdx].do { |rowSpec, row|
                        var key, label, spec, slider, readout, y;
                        key = rowSpec[0];
                        label = rowSpec[1];
                        spec = rowSpec[2];
                        y = 8 + (row * 39);
                        StaticText(page, Rect(8, y, 155, 25))
                            .string_(label)
                            .stringColor_(Color.fromHexString("#D8D3CF"));
                        slider = Slider(page, Rect(170, y, 300, 25))
                            .value_(spec.unmap(~cabecaInferno[\ccVals][key]));
                        readout = StaticText(page, Rect(480, y, 90, 25))
                            .string_(~cabecaInferno[\ccVals][key].round(0.01).asString)
                            .stringColor_(Color.fromHexString("#C79A62"));
                        slider.action_ { |sl|
                            var value;
                            value = spec.map(sl.value);
                            ~cabecaInferno[\ccVals][key] = value;
                            ~cabecaInferno[\buses][key].set(value);
                            readout.string_(value.round(0.01).asString);
                        };
                        ~cabecaInferno[\widgets][key] = [slider, spec, readout];
                    };
                    page.visible_(pIdx == 0);
                    page;
                };
                previous.action_ {
                    pageIndex = (pageIndex + 2) % 3;
                    pages.do { |page, idx| page.visible_(idx == pageIndex); };
                    header.string_(titles[pageIndex]);
                };
                next.action_ {
                    pageIndex = (pageIndex + 1) % 3;
                    pages.do { |page, idx| page.visible_(idx == pageIndex); };
                    header.string_(titles[pageIndex]);
                };
                StaticText(win, Rect(25, 322, 570, 24))
                    .string_("Zonas sobrepostas: cada nota alimenta a multidao e faz a porta responder.")
                    .align_(\center)
                    .stringColor_(Color.fromHexString("#8F8996"));
                win.onClose_({
                    ~cabecaInferno[\mainWin] = nil;
                    ~cabecaInferno[\widgets].clear;
                });
                win.front;
            };
        };
    };
    ~cabecaInferno[\openGui].value;
    "Cabecas do Inferno pronto: MIDI polifonico, duas zonas, GUI paginada.".postln;
});
)


// Source: session_2026-12-02_07-36-52
// MODE: design
// THEME: Neste conto, a ânima simboliza um sonho irreal de amor, de felicidade, de calor materno, um ninho, um sonho que afasta o homem da realidade.
(
~animaNinho = Event.new;
~animaNinho[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~animaNinho[\inDevice] = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~animaNinho[\uid] = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        ~animaNinho[\inDevice] = MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid };
    };
    if(~animaNinho[\inDevice].isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~animaNinho[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~animaNinho[\inDevice].isNil) {
        ~animaNinho[\inDevice] = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~animaNinho[\inDevice].isNil) {
        ~animaNinho[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~animaNinho[\inDevice].isNil and: { MIDIClient.sources.notEmpty }) {
        ~animaNinho[\inDevice] = MIDIClient.sources.first;
    };
    if(~animaNinho[\inDevice].notNil) {
        try { MIDIIn.connect(0, ~animaNinho[\inDevice]); } { MIDIIn.connectAll; };
        ~animaNinho[\uid] = ~animaNinho[\inDevice].uid;
    } {
        MIDIIn.connectAll;
        ~animaNinho[\uid] = nil;
    };
};

s.waitForBoot({
    ~animaNinho[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~animaNinho[\buses] = IdentityDictionary.new;
    ~animaNinho[\ccVals].keysValuesDo { |k, v|
        ~animaNinho[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~animaNinho[\masterBus] = Bus.audio(s, 2);
    ~animaNinho[\synthGroup] = Group.new(s);
    ~animaNinho[\fxGroup] = Group.after(~animaNinho[\synthGroup]);

    // Zone 1: a warm, sheltered pulse; the nest as an enveloping harmonic body.
    SynthDef(\animaNinhoVoice1, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var base, osc, tone, sub, sig, env, cut;
        env = EnvGen.kr(Env.adsr(0.18, 0.32, 0.72, 2.6), gate, doneAction: 2);
        base = freq * (1 + SinOsc.kr(0.09).range(-0.002, 0.002));
        osc = Mix(Saw.ar(base * [0.997, 1.0, 1.003])) / 3.sqrt;
        tone = LFTri.ar(base * 2.002, 0.15);
        sub = SinOsc.ar(base * 0.5);
        sig = (osc + (tone * 0.55) + (sub * 0.4)) / 1.4;
        cut = (lpf * (0.45 + (env * 0.8))).clip(40, 18000);
        sig = RLPF.ar(sig, cut, 0.52.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = (sig * 1.15).tanh;
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan));
    }).add;

    // Zone 2: distant modal glass, radiant at the attack but impossible to hold.
    SynthDef(\animaNinhoVoice2, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var burst, exc, modes, sig, env, cut;
        env = EnvGen.kr(Env.adsr(0.012, 0.22, 0.48, 2.8), gate, doneAction: 2);
        burst = EnvGen.kr(Env.perc(0.001, 0.018), 1);
        exc = (Impulse.ar(0) * 0.45) + (PinkNoise.ar(0.12) * burst);
        modes = Ref([
            [freq, freq * 2.01, freq * 2.76, freq * 4.08],
            [0.65, 0.28, 0.18, 0.10],
            [2.8, 1.9, 1.4, 0.9]
        ]);
        sig = (DynKlank.ar(modes, exc) * 2.6).tanh;
        sig = sig + (SinOsc.ar(freq * 0.5) * 0.12);
        cut = (lpf * (0.55 + (env * 0.65))).clip(40, 18000);
        sig = RLPF.ar(sig, cut, 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan));
    }).add;

    SynthDef(\animaNinhoMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, echo, rev, wet, mix, decay;
        sig = In.ar(inBus, 2);
        mix = fxMix.clip(0.0, 0.85);
        decay = fxDecay.clip(0.2, 6.0);
        echo = CombC.ar(sig, 0.9, [0.317, 0.431], decay);
        rev = FreeVerb2.ar(sig[0], sig[1], 0.78, 0.86, 0.22);
        wet = (rev * 0.72) + (echo * 0.28);
        sig = (sig * (1 - mix)) + (wet * mix);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~animaNinho[\masterFx] = Synth.tail(~animaNinho[\fxGroup], \animaNinhoMasterFx, [
        \inBus, ~animaNinho[\masterBus].index,
        \out, 0,
        \fxMix, ~animaNinho[\buses][\fxMix].asMap,
        \fxDecay, ~animaNinho[\buses][\fxDecay].asMap
    ]);
    ~animaNinho[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\animaNinhoNoteOn, { |vel, num, chan, src|
        var zone, old, split;
        if(vel > 0) {
            split = ((~animaNinho[\ccVals][\max1] + ~animaNinho[\ccVals][\min2]) * 0.5).round.asInteger;
            zone = if(chan == 1) { 1 } { if(num <= split) { 0 } { 1 } };
            old = ~animaNinho[\notes][zone][num];
            if(old.notNil) { old.set(\gate, 0); };
            ~animaNinho[\notes][zone][num] = Synth(
                [\animaNinhoVoice1, \animaNinhoVoice2][zone],
                [
                    \out, ~animaNinho[\masterBus].index,
                    \freq, num.midicps,
                    \gate, 1,
                    \vel, vel / 127,
                    \vol, ~animaNinho[\buses][if(zone == 0) { \vol1 } { \vol2 }].asMap,
                    \lpf, ~animaNinho[\buses][if(zone == 0) { \lpf1 } { \lpf2 }].asMap,
                    \hpf, ~animaNinho[\buses][if(zone == 0) { \hpf1 } { \hpf2 }].asMap,
                    \pan, ~animaNinho[\buses][if(zone == 0) { \pan1 } { \pan2 }].asMap
                ],
                ~animaNinho[\synthGroup]
            );
        } {
            2.do { |z|
                old = ~animaNinho[\notes][z][num];
                if(old.notNil) {
                    old.set(\gate, 0);
                    ~animaNinho[\notes][z][num] = nil;
                };
            };
        };
    }, srcID: ~animaNinho[\uid]);

    MIDIdef.noteOff(\animaNinhoNoteOff, { |vel, num, chan, src|
        var old;
        2.do { |z|
            old = ~animaNinho[\notes][z][num];
            if(old.notNil) {
                old.set(\gate, 0);
                ~animaNinho[\notes][z][num] = nil;
            };
        };
    }, srcID: ~animaNinho[\uid]);

    MIDIdef.cc(\animaNinhoCC, { |val, ccNum, chan, src|
        var key, norm, v;
        key = ~animaNinho[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            norm = val / 127;
            v = case
                { [\vol1, \vol2].includes(key) } { norm * 0.8 }
                { [\lpf1, \lpf2].includes(key) } { norm.linexp(0, 1, 80, 12000) }
                { [\hpf1, \hpf2].includes(key) } { norm.linexp(0, 1, 20, 2400) }
                { [\pan1, \pan2].includes(key) } { (norm * 2) - 1 }
                { key == \fxMix } { norm * 0.75 }
                { key == \fxDecay } { norm.linexp(0, 1, 0.4, 6.0) }
                { norm };
            ~animaNinho[\ccVals][key] = v;
            ~animaNinho[\buses][key].set(v);
        };
    }, srcID: ~animaNinho[\uid]);

    ~animaNinho[\openGui] = {
        defer {
            var win, header, footer, nav, stack, pages, makePage;
            if(~animaNinho[\mainWin].notNil) {
                ~animaNinho[\mainWin].front;
            } {
                makePage = { |pageSpecs, title|
                    var page, layout;
                    page = View.new;
                    layout = VLayout.new;
                    layout.add(StaticText(page).string_(title).stringColor_(Color.fromHexString("#E6CFE8")).font_(Font("Sans", 13, true)));
                    pageSpecs.do { |item|
                        var row, nameLabel, valueLabel, slider, cspec;
                        row = View.new(page);
                        cspec = ControlSpec(item[2], item[3], \lin);
                        nameLabel = StaticText(row).string_(item[1]).stringColor_(Color.fromHexString("#D8D8E4")).fixedWidth_(190);
                        valueLabel = StaticText(row).string_(~animaNinho[\ccVals][item[0]].round(0.001).asString).stringColor_(Color.fromHexString("#A9D8CB")).fixedWidth_(76);
                        slider = Slider(row).orientation_(\horizontal).value_(cspec.unmap(~animaNinho[\ccVals][item[0]]));
                        slider.action_({
                            var v;
                            v = cspec.map(slider.value);
                            if([\min1, \max1, \min2, \max2].includes(item[0])) { v = v.round(1); };
                            ~animaNinho[\ccVals][item[0]] = v;
                            ~animaNinho[\buses][item[0]].set(v);
                            valueLabel.string_(v.round(0.001).asString);
                        });
                        row.layout_(HLayout(nameLabel, slider, valueLabel));
                        layout.add(row);
                    };
                    page.layout_(layout);
                    page;
                };
                win = Window("ANIMA / NINHO - MIDI Dream Instrument", Rect(120, 120, 660, 410));
                win.view.background_(Color.fromHexString("#1A1A24"));
                header = StaticText(win).string_("ANIMA / NINHO    love, shelter, and the distance from reality").align_(\center).stringColor_(Color.fromHexString("#F0DCEC")).font_(Font("Sans", 15, true));
                pages = [
                    makePage.value([
                        [\vol1, "Volume (CC 7)", 0.0, 0.8],
                        [\lpf1, "Warmth / LPF (CC 74)", 120, 12000],
                        [\hpf1, "Body / HPF (CC 75)", 20, 2400],
                        [\pan1, "Pan (CC 10)", -1.0, 1.0],
                        [\min1, "Low note", 0, 127],
                        [\max1, "Split reference", 0, 127]
                    ], "ZONE 1 - THE NEST / lower keys"),
                    makePage.value([
                        [\vol2, "Volume (CC 20)", 0.0, 0.8],
                        [\lpf2, "Radiance / LPF (CC 21)", 120, 12000],
                        [\hpf2, "Distance / HPF (CC 22)", 20, 2400],
                        [\pan2, "Pan (CC 23)", -1.0, 1.0],
                        [\min2, "Split reference", 0, 127],
                        [\max2, "High note", 0, 127]
                    ], "ZONE 2 - THE ANIMA / upper keys or MIDI channel 2"),
                    makePage.value([
                        [\fxMix, "Dream mixture (CC 91)", 0.0, 0.75],
                        [\fxDecay, "Vanishing time (CC 92)", 0.4, 6.0]
                    ], "MASTER FX - ECHOES OF AN UNREAL HOME")
                ];
                stack = StackLayout.new;
                pages.do { |page| stack.add(page); };
                nav = HLayout(
                    Button(win).states_([["1  Ninho"]]).action_({ stack.index = 0; }),
                    Button(win).states_([["2  Anima"]]).action_({ stack.index = 1; }),
                    Button(win).states_([["3  Master FX"]]).action_({ stack.index = 2; })
                );
                footer = StaticText(win).string_("Channel 1: split keyboard  |  Channel 2: glass voice  |  Note ranges are editable").align_(\center).stringColor_(Color.fromHexString("#AAAABC"));
                win.layout_(VLayout(header, nav, stack, footer));
                win.onClose_({ ~animaNinho[\mainWin] = nil; });
                ~animaNinho[\mainWin] = win;
                win.front;
            };
        };
    };
    ~animaNinho[\openGui].value;
});
)


// Source: session_2026-12-03_07-39-43
// MODE: design
// THEME: O petróleo ocupa uma posição central...
(
~petroleoCentral = Event.new;
~petroleoCentral[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
~petroleoCentral[\ccVals] = (
    vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
    vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
    fxMix: 0.25, fxDecay: 2.5
);
~petroleoCentral[\ranges] = (
    vol1: [0.0, 0.8], lpf1: [80, 16000], hpf1: [20, 3000], pan1: [-1, 1],
    min1: [0, 127], max1: [0, 127],
    vol2: [0.0, 0.8], lpf2: [80, 16000], hpf2: [20, 3000], pan2: [-1, 1],
    min2: [0, 127], max2: [0, 127],
    fxMix: [0.0, 1.0], fxDecay: [0.1, 8.0]
);
MIDIClient.init;
~petroleoInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~petroleoUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~petroleoInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~petroleoInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~petroleoInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~petroleoInDevice.isNil) {
        ~petroleoInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~petroleoInDevice.isNil) {
        ~petroleoInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~petroleoInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~petroleoInDevice = MIDIClient.sources.first;
    };
    if(~petroleoInDevice.notNil) {
        try { MIDIIn.connect(0, ~petroleoInDevice); } { MIDIIn.connectAll; };
        ~petroleoUid = ~petroleoInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~petroleoUid = nil;
    };
};
s.waitForBoot({
    ~petroleoCentral[\buses] = IdentityDictionary.new;
    ~petroleoCentral[\ccVals].keysValuesDo { |k, v|
        ~petroleoCentral[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~petroleoCentral[\masterBus] = Bus.audio(s, 2);
    ~petroleoCentral[\synthGroup] = Group.new(s);
    ~petroleoCentral[\fxGroup] = Group.after(~petroleoCentral[\synthGroup]);

    SynthDef(\petroleoCentralVoice1, { |out=0, freq=110, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0|
        var env, f, drift, sig, cutoff;
        env = EnvGen.kr(Env.adsr(0.08, 0.32, 0.68, 2.8), gate, doneAction: 2);
        f = Lag.kr(freq, 0.06);
        drift = SinOsc.kr(0.16).range(0.997, 1.003);
        sig = Mix([
            Saw.ar(f * drift),
            Pulse.ar(f * 1.006, SinOsc.kr(0.23).range(0.28, 0.72)),
            SinOsc.ar(f * 0.5)
        ]) / 3.sqrt;
        cutoff = (lpf * (0.35 + (env * 0.9))).clip(40, 18000);
        sig = RLPF.ar(sig, cutoff, 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.6.clip(0.05, 1.0));
        sig = (sig * 1.35).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\petroleoCentralVoice2, { |out=0, freq=330, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0|
        var env, trig, exciter, pluck, rings, sig;
        env = EnvGen.kr(Env.adsr(0.004, 0.22, 0.32, 1.5), gate, doneAction: 2);
        trig = Impulse.kr(0);
        exciter = WhiteNoise.ar(0.45) + (Impulse.ar(0) * 0.4);
        pluck = Pluck.ar(exciter, trig, 0.1, freq.reciprocal.clip(0.0001, 0.08), 2.8, 0.38);
        rings = Mix([
            Ringz.ar(exciter * 0.18, freq * 2.01, 0.55),
            Ringz.ar(exciter * 0.14, freq * 3.97, 0.38),
            Ringz.ar(exciter * 0.10, freq * 6.13, 0.24)
        ]) / 3.sqrt;
        sig = ((pluck * 1.8) + (rings * 2.4)) / 2.sqrt;
        sig = RLPF.ar(sig, (lpf * (0.55 + (env * 0.65))).clip(40, 18000), 0.4.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        sig = (sig * 1.5).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\petroleoCentralMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, verb, echo, wet;
        sig = In.ar(inBus, 2);
        verb = FreeVerb2.ar(sig[0], sig[1], 0.75, 0.78, 0.28);
        echo = CombC.ar(verb, 1.0, [0.373, 0.529], fxDecay.clip(0.1, 8.0), 0.55);
        wet = verb + (echo * 0.45);
        sig = (sig * (1 - fxMix.clip(0, 1))) + (wet * fxMix.clip(0, 1));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~petroleoCentral[\masterFx] = Synth.tail(~petroleoCentral[\fxGroup], \petroleoCentralMasterFx, [
        \inBus, ~petroleoCentral[\masterBus].index, \out, 0,
        \fxMix, ~petroleoCentral[\buses][\fxMix].asMap,
        \fxDecay, ~petroleoCentral[\buses][\fxDecay].asMap
    ]);
    ~petroleoCentral[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\petroleoCentralNoteOn, { |vel, num, chan, src|
        var zone, old, defName, prefix;
        zone = if(chan == 1) { 1 } {
            if(chan == 0) { 0 } {
                if(num >= ~petroleoCentral[\ccVals][\min1] and: { num <= ~petroleoCentral[\ccVals][\max1] }) { 0 } { 1 }
            }
        };
        prefix = if(zone == 0) { "1" } { "2" };
        old = ~petroleoCentral[\notes][zone][num];
        if(old.notNil) { old.set(\gate, 0) };
        defName = if(zone == 0) { \petroleoCentralVoice1 } { \petroleoCentralVoice2 };
        ~petroleoCentral[\notes][zone][num] = Synth(defName, [
            \out, ~petroleoCentral[\masterBus].index,
            \freq, num.midicps, \vel, vel / 127, \gate, 1,
            \vol, ~petroleoCentral[\buses][("vol" ++ prefix).asSymbol].asMap,
            \lpf, ~petroleoCentral[\buses][("lpf" ++ prefix).asSymbol].asMap,
            \hpf, ~petroleoCentral[\buses][("hpf" ++ prefix).asSymbol].asMap,
            \pan, ~petroleoCentral[\buses][("pan" ++ prefix).asSymbol].asMap
        ], ~petroleoCentral[\synthGroup]);
    }, srcID: ~petroleoUid);

    MIDIdef.noteOff(\petroleoCentralNoteOff, { |vel, num, chan, src|
        2.do { |zone|
            var note = ~petroleoCentral[\notes][zone][num];
            if(note.notNil) {
                note.set(\gate, 0);
                ~petroleoCentral[\notes][zone][num] = nil;
            };
        };
    }, srcID: ~petroleoUid);

    MIDIdef.cc(\petroleoCentralCC, { |val, ccNum, chan, src|
        var key, range, n, mapped;
        key = ~petroleoCentral[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            range = ~petroleoCentral[\ranges][key];
            n = val / 127;
            mapped = if(key.asString.beginsWith("lpf") or: { key.asString.beginsWith("hpf") }) {
                range[0] * ((range[1] / range[0]) ** n)
            } { range[0] + (n * (range[1] - range[0])) };
            ~petroleoCentral[\ccVals][key] = mapped;
            ~petroleoCentral[\buses][key].set(mapped);
        };
    }, srcID: ~petroleoUid);

    ~petroleoCentral[\openGui] = {
        defer {
            var win, pages, pageButtons, pageSpecs, dark, accent;
            if(~petroleoCentral[\mainWin].notNil and: { ~petroleoCentral[\mainWin].isClosed.not }) {
                ~petroleoCentral[\mainWin].front;
            } {
                dark = Color.fromHexString("#1A1A24");
                accent = Color.fromHexString("#D39A3B");
                win = Window("PETROLEO CENTRAL - MIDI 1: Crude / MIDI 2: Derrick", Rect(100, 100, 620, 360));
                win.background = dark;
                ~petroleoCentral[\mainWin] = win;
                win.onClose = { ~petroleoCentral[\mainWin] = nil };
                pageSpecs = [
                    ["ZONE 1 - CRUDE", [
                        [\vol1, "Vol 1 (CC 7)", \lin], [\lpf1, "LPF 1 (CC 74)", \exp],
                        [\hpf1, "HPF 1 (CC 75)", \exp], [\pan1, "Pan 1 (CC 10)", \lin],
                        [\min1, "Low Note", \int], [\max1, "High Note", \int]
                    ]],
                    ["ZONE 2 - DERRICK", [
                        [\vol2, "Vol 2 (CC 20)", \lin], [\lpf2, "LPF 2 (CC 21)", \exp],
                        [\hpf2, "HPF 2 (CC 22)", \exp], [\pan2, "Pan 2 (CC 23)", \lin],
                        [\min2, "Low Note", \int], [\max2, "High Note", \int]
                    ]],
                    ["MASTER FX", [
                        [\fxMix, "Mix (CC 91)", \lin], [\fxDecay, "Decay (CC 92)", \lin]
                    ]]
                ];
                pages = Array.newClear(3);
                pageButtons = Array.newClear(3);
                win.layout = VLayout(
                    HLayout(*Array.fill(3, { |i|
                        Button().states_([[pageSpecs[i][0], Color.white, Color.gray(0.2)]]).action_({ |b|
                            3.do { |j| pages[j].visible = (i == j) };
                        })
                    })),
                    HLayout(*Array.fill(3, { |pageIdx|
                        var view;
                        view = View().background = dark;
                        view.layout = VLayout(*pageSpecs[pageIdx][1].collect({ |spec, itemIdx|
                            var key, title, shape, range, row, valueText, initial, slider;
                            key = spec[0]; title = spec[1]; shape = spec[2];
                            range = ~petroleoCentral[\ranges][key];
                            valueText = StaticText().stringColor_(accent).fixedWidth_(90);
                            initial = ~petroleoCentral[\ccVals][key];
                            slider = Slider().orientation_(\horizontal).value_(
                                if(shape == \exp) { (initial / range[0]).log / (range[1] / range[0]).log } {
                                    (initial - range[0]) / (range[1] - range[0])
                                }
                            ).action_({ |sl|
                                var mapped = if(shape == \exp) {
                                    range[0] * ((range[1] / range[0]) ** sl.value)
                                } { range[0] + (sl.value * (range[1] - range[0])) };
                                if(shape == \int) { mapped = mapped.round(1) };
                                ~petroleoCentral[\ccVals][key] = mapped;
                                ~petroleoCentral[\buses][key].set(mapped);
                                valueText.string = if(shape == \int) { mapped.asInteger.asString } { mapped.round(0.001).asString };
                            });
                            valueText.string = if(shape == \int) { initial.asInteger.asString } { initial.round(0.001).asString };
                            row = HLayout(StaticText().string_(title).stringColor_(Color.white).fixedWidth_(145), slider, valueText);
                            row
                        }));
                        pages[pageIdx] = view;
                        view.visible = (pageIdx == 0);
                        view
                    })),
                    StaticText().string_("Polyphonic | Zone 1: viscous bass | Zone 2: metallic pumps | Hardware MIDI with automatic fallback").stringColor_(Color.gray(0.75))
                );
                win.front;
            };
        };
    };
    ~petroleoCentral[\openGui].value;
});
)


// Source: session_2026-12-03_07-45-41
// MODE: design
// THEME: Sintetizador de percussão metálico e também com peles.
(
~ferroPele = Event.new;
~ferroPele[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~ferroPele[\inDevice] = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~ferroPele[\uid] = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        ~ferroPele[\inDevice] = MIDIClient.sources.detect { |src| src.uid == ~scPreferredMidiUid };
    };
    if(~ferroPele[\inDevice].isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~ferroPele[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~ferroPele[\inDevice].isNil) {
        ~ferroPele[\inDevice] = MIDIClient.sources.detect { |src|
            var d;
            d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~ferroPele[\inDevice].isNil) {
        ~ferroPele[\inDevice] = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~ferroPele[\inDevice].isNil and: { MIDIClient.sources.notEmpty }) {
        ~ferroPele[\inDevice] = MIDIClient.sources.first;
    };
    if(~ferroPele[\inDevice].notNil) {
        try { MIDIIn.connect(0, ~ferroPele[\inDevice]); } { MIDIIn.connectAll; };
        ~ferroPele[\uid] = ~ferroPele[\inDevice].uid;
    } {
        MIDIIn.connectAll;
        ~ferroPele[\uid] = nil;
    };
};

s.waitForBoot({
    ~ferroPele[\ccVals] = (
        vol1: 0.38, lpf1: 8500, hpf1: 180, pan1: 0.0, min1: 36, max1: 96,
        vol2: 0.42, lpf2: 4200, hpf2: 35, pan2: 0.0, min2: 24, max2: 84,
        fxMix: 0.22, fxDecay: 2.8
    );
    ~ferroPele[\buses] = IdentityDictionary.new;
    ~ferroPele[\ccVals].keysValuesDo { |k, v| ~ferroPele[\buses][k] = Bus.control(s, 1).set(v); };
    ~ferroPele[\masterBus] = Bus.audio(s, 2);
    ~ferroPele[\synthGroup] = Group.new(s);
    ~ferroPele[\fxGroup] = Group.after(~ferroPele[\synthGroup]);
    ~ferroPele[\notes] = Array.fill(2, { Array.newClear(128) });

    // Zona 1: laminas, sinos e barras de metal com modos inarmonicos.
    SynthDef(\ferroPeleMetal, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=8500, hpf=180, pan=0.0|
        var env, exc, clang, ping, sig;
        env = EnvGen.kr(Env.adsr(0.002, 0.75, 0.0, 1.5), gate, doneAction: 2);
        exc = PinkNoise.ar(0.35) * Decay2.ar(Impulse.ar(0), 0.0004, 0.035);
        clang = Klank.ar(Ref([
            freq * [1.0, 2.01, 2.756, 4.07, 5.43, 6.79],
            [1.0, 0.65, 0.48, 0.3, 0.2, 0.12],
            [2.4, 1.7, 1.25, 0.85, 0.55, 0.35]
        ]), exc);
        clang = (clang * 7.0).tanh;
        ping = SinOsc.ar(freq * 2.003) * Decay2.ar(Impulse.ar(0), 0.001, 0.22) * 0.35;
        sig = ((clang * 0.65) + ping) * 0.72;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.32.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.55.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)) * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    // Zona 2: pele tensionada, modos de membrana, ataque e corpo grave.
    SynthDef(\ferroPelePele, { |out=0, freq=110, gate=1, vel=0.7, vol=0.42, lpf=4200, hpf=35, pan=0.0|
        var env, drop, f0, exc, modes, body, snap, sig;
        env = EnvGen.kr(Env.adsr(0.001, 0.48, 0.0, 0.45), gate, doneAction: 2);
        drop = EnvGen.kr(Env.perc(0.001, 0.085));
        f0 = freq * (1 + (drop * 0.75));
        exc = PinkNoise.ar(0.55) * Decay2.ar(Impulse.ar(0), 0.0005, 0.025);
        modes = Klank.ar(Ref([
            f0 * [1.0, 1.593, 2.136, 2.295, 2.653],
            [1.0, 0.55, 0.34, 0.25, 0.16],
            [0.75, 0.52, 0.34, 0.28, 0.18]
        ]), exc);
        modes = (modes * 6.0).tanh;
        body = SinOsc.ar(f0) * Decay2.ar(Impulse.ar(0), 0.001, 0.38) * 0.8;
        snap = BPF.ar(WhiteNoise.ar, (freq * 7).clip(40, 18000), 0.2.clip(0.05, 1.0));
        snap = snap * Decay2.ar(Impulse.ar(0), 0.0003, 0.018) * 1.2;
        sig = ((modes * 0.55) + body + snap) * 0.62;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.4.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        Out.ar(out, Pan2.ar(sig.tanh, pan.clip(-1, 1)) * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\ferroPeleMasterFx, { |inBus=0, out=0, fxMix=0.22, fxDecay=2.8|
        var sig, wet, room;
        sig = In.ar(inBus, 2);
        room = (fxDecay / 4.5).clip(0.15, 0.92);
        wet = FreeVerb2.ar(sig[0], sig[1], 0.9, room, 0.32);
        wet = wet + CombC.ar(wet, 0.18, [0.071, 0.093], (fxDecay * 0.35).clip(0.1, 2.0), 0.18);
        sig = (sig * (1 - fxMix.clip(0, 1))) + (wet * fxMix.clip(0, 1));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~ferroPele[\masterFx] = Synth.tail(~ferroPele[\fxGroup], \ferroPeleMasterFx, [
        \inBus, ~ferroPele[\masterBus].index, \out, 0,
        \fxMix, ~ferroPele[\buses][\fxMix].asMap,
        \fxDecay, ~ferroPele[\buses][\fxDecay].asMap
    ]);

    ~ferroPele[\setParam] = { |key, value|
        ~ferroPele[\ccVals][key] = value;
        ~ferroPele[\buses][key].set(value);
    };

    MIDIdef.noteOn(\ferroPeleNoteOn, { |vel, num, chan, src|
        var z, defName, old;
        z = if(chan == 1) { 1 } { 0 };
        if((num < ~ferroPele[\ccVals][if(z == 0) { \min1 } { \min2 }]) or:
            { num > ~ferroPele[\ccVals][if(z == 0) { \max1 } { \max2 }] }) { z = 1 - z; };
        if((num >= ~ferroPele[\ccVals][if(z == 0) { \min1 } { \min2 }]) and:
            { num <= ~ferroPele[\ccVals][if(z == 0) { \max1 } { \max2 }] }) {
            old = ~ferroPele[\notes][z][num];
            if(old.notNil) { old.set(\gate, 0); };
            defName = if(z == 0) { \ferroPeleMetal } { \ferroPelePele };
            ~ferroPele[\notes][z][num] = Synth(defName, [
                \out, ~ferroPele[\masterBus].index, \freq, num.midicps,
                \vel, vel / 127, \gate, 1,
                \vol, ~ferroPele[\buses][if(z == 0) { \vol1 } { \vol2 }].asMap,
                \lpf, ~ferroPele[\buses][if(z == 0) { \lpf1 } { \lpf2 }].asMap,
                \hpf, ~ferroPele[\buses][if(z == 0) { \hpf1 } { \hpf2 }].asMap,
                \pan, ~ferroPele[\buses][if(z == 0) { \pan1 } { \pan2 }].asMap
            ], ~ferroPele[\synthGroup]);
        };
    }, srcID: ~ferroPele[\uid]);

    MIDIdef.noteOff(\ferroPeleNoteOff, { |vel, num, chan, src|
        2.do { |z|
            var note;
            note = ~ferroPele[\notes][z][num];
            if(note.notNil) {
                note.set(\gate, 0);
                ~ferroPele[\notes][z][num] = nil;
            };
        };
    }, srcID: ~ferroPele[\uid]);

    MIDIdef.cc(\ferroPeleCC, { |val, ccNum, chan, src|
        var key, n, mapped;
        key = ~ferroPele[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            n = val / 127;
            mapped = switch(key,
                \vol1, { n * 0.8 }, \vol2, { n * 0.8 },
                \lpf1, { n.linexp(0, 1, 120, 16000) },
                \lpf2, { n.linexp(0, 1, 100, 12000) },
                \hpf1, { n.linexp(0, 1, 40, 4000) },
                \hpf2, { n.linexp(0, 1, 20, 1200) },
                \pan1, { n.linlin(0, 1, -1, 1) },
                \pan2, { n.linlin(0, 1, -1, 1) },
                \fxMix, { n }, \fxDecay, { n.linlin(0, 1, 0.3, 7.0) },
                { n }
            );
            ~ferroPele[\setParam].value(key, mapped);
            defer {
                if(~ferroPele[\guiSliders].notNil and: { ~ferroPele[\guiSliders][key].notNil }) {
                    ~ferroPele[\guiSliders][key].value_(~ferroPele[\guiSpecs][key].unmap(mapped));
                    ~ferroPele[\guiValues][key].string_(mapped.round(0.01).asString);
                };
            };
        };
    }, srcID: ~ferroPele[\uid]);

    ~ferroPele[\openGui] = {
        defer {
            var win, pages, makePage, z1, z2, fx, tabs, hint;
            if(~ferroPele[\mainWin].notNil) { ~ferroPele[\mainWin].close; };
            ~ferroPele[\guiSliders] = IdentityDictionary.new;
            ~ferroPele[\guiValues] = IdentityDictionary.new;
            ~ferroPele[\guiSpecs] = IdentityDictionary.new;
            makePage = { |specs|
                var view, grid;
                view = CompositeView.new;
                grid = GridLayout.new;
                specs.do { |item, row|
                    var key, text, cs, slider, valueText, ccNumber;
                    key = item[0];
                    ccNumber = ~ferroPele[\cc][key];
                    text = item[1] ++ if(ccNumber.notNil) { " (CC " ++ ccNumber ++ ")" } { "" };
                    cs = ControlSpec(item[2], item[3], item[4] ? \lin);
                    ~ferroPele[\guiSpecs][key] = cs;
                    slider = Slider.new.orientation_(\horizontal)
                        .value_(cs.unmap(~ferroPele[\ccVals][key]));
                    valueText = StaticText.new.string_(~ferroPele[\ccVals][key].round(0.01).asString)
                        .fixedWidth_(68).stringColor_(Color(0.72, 0.9, 0.86));
                    slider.action_({ |sl|
                        var mapped;
                        mapped = cs.map(sl.value);
                        if((key == \min1) or: { key == \max1 } or: { key == \min2 } or: { key == \max2 }) {
                            mapped = mapped.round(1);
                        };
                        ~ferroPele[\setParam].value(key, mapped);
                        valueText.string_(mapped.round(0.01).asString);
                    });
                    ~ferroPele[\guiSliders][key] = slider;
                    ~ferroPele[\guiValues][key] = valueText;
                    grid.add(StaticText.new.string_(text).stringColor_(Color.white), row, 0);
                    grid.add(slider, row, 1);
                    grid.add(valueText, row, 2);
                };
                view.layout_(grid);
                view
            };
            z1 = [[\vol1, "Metal volume", 0, 0.8], [\lpf1, "Metal brilho", 120, 16000, \exp],
                [\hpf1, "Metal corpo", 40, 4000, \exp], [\pan1, "Metal panorama", -1, 1],
                [\min1, "Nota minima", 0, 127], [\max1, "Nota maxima", 0, 127]];
            z2 = [[\vol2, "Pele volume", 0, 0.8], [\lpf2, "Pele brilho", 100, 12000, \exp],
                [\hpf2, "Pele corpo", 20, 1200, \exp], [\pan2, "Pele panorama", -1, 1],
                [\min2, "Nota minima", 0, 127], [\max2, "Nota maxima", 0, 127]];
            fx = [[\fxMix, "Mistura da sala", 0, 1], [\fxDecay, "Cauda da sala", 0.3, 7.0]];
            pages = StackLayout.new;
            pages.add(makePage.value(z1));
            pages.add(makePage.value(z2));
            pages.add(makePage.value(fx));
            tabs = ["1 - METAIS", "2 - PELES", "3 - SALA"].collect { |name, i|
                Button.new.states_([[name]]).action_({ pages.index_(i); });
            };
            hint = StaticText.new.string_("Canal MIDI 1: metais | Canal MIDI 2: peles | Altura define tensao e afinacao")
                .stringColor_(Color(0.65, 0.72, 0.78));
            win = Window("FERRO & PELE - Percussao MIDI", Rect(100, 100, 680, 355));
            win.view.background_(Color.fromHexString("#1A1A24"));
            win.layout_(VLayout(HLayout(*tabs), pages, hint));
            ~ferroPele[\mainWin] = win;
            win.front;
        };
    };
    ~ferroPele[\openGui].value;
});
)


// Source: session_2026-12-03_18-59-02
// MODE: design
// THEME: Depois de ver os quadros, sai-se triste, mas correnovar a coragem. Mas como seria isso possível?
(
~coragemRenovada = Event.new;
~coragemRenovada[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~coragemInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~coragemUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~coragemInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~coragemInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~coragemInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~coragemInDevice.isNil) {
        ~coragemInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~coragemInDevice.isNil) {
        ~coragemInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~coragemInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~coragemInDevice = MIDIClient.sources.first;
    };
    if(~coragemInDevice.notNil) {
        try { MIDIIn.connect(0, ~coragemInDevice); } { MIDIIn.connectAll; };
        ~coragemUid = ~coragemInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~coragemUid = nil;
    };
};

s.waitForBoot({
    ~coragemRenovada[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~coragemRenovada[\buses] = IdentityDictionary.new;
    ~coragemRenovada[\ccVals].keysValuesDo { |k, v|
        ~coragemRenovada[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~coragemRenovada[\masterBus] = Bus.audio(s, 2);
    ~coragemRenovada[\synthGroup] = Group.new(s);
    ~coragemRenovada[\fxGroup] = Group.after(~coragemRenovada[\synthGroup]);

    // Zone 1: sombra contida, cordas escuras e respiracao lenta.
    SynthDef(\coragemRenovadaSombra, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, drift, sig, chorus;
        env = EnvGen.kr(Env.adsr(0.38, 0.45, 0.68, 2.8), gate, doneAction: 2);
        drift = SinOsc.kr(0.19).range(0.994, 1.006);
        sig = Saw.ar(freq * drift) + LFTri.ar(freq * 0.501) + Pulse.ar(freq * 1.003, 0.43);
        sig = (sig / 3.sqrt) * 0.78;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.48.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        chorus = DelayC.ar(sig, 0.04, SinOsc.kr(0.31).range(0.008, 0.018));
        sig = ((sig + chorus) * 0.62).tanh;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1.0, 1.0)));
    }).add;

    // Zone 2: impulso luminoso, metal sincronizado e octava nascente.
    SynthDef(\coragemRenovadaCoragem, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, sweep, sync, octave, air, sig;
        env = EnvGen.kr(Env.adsr(0.018, 0.24, 0.48, 1.15), gate, doneAction: 2);
        sweep = EnvGen.kr(Env([0.4, 1.8, 0.75], [0.08, 0.5], \exp), gate);
        sync = SyncSaw.ar(freq, freq * sweep * 2.01);
        octave = Pulse.ar(freq * 2.004, SinOsc.kr(0.7).range(0.3, 0.7));
        air = BPF.ar(PinkNoise.ar(0.5), (freq * 5).clip(40, 18000), 0.35.clip(0.05, 1.0)) * 1.8;
        sig = ((sync + octave + air) / 3.sqrt) * 0.9;
        sig = MoogFF.ar(sig, lpf.clip(40, 18000), 0.7);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        sig = (sig * 1.25).tanh;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1.0, 1.0)));
    }).add;

    SynthDef(\coragemRenovadaMasterFx, {
        |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var dry, echo, wet, sig;
        dry = In.ar(inBus, 2);
        echo = CombC.ar(dry, 0.8, [0.273, 0.347], fxDecay.clip(0.2, 6.0));
        wet = FreeVerb2.ar(echo[0], echo[1], 0.9, 0.78, 0.38);
        sig = (dry * (1 - fxMix.clip(0, 0.85))) + (wet * fxMix.clip(0, 0.85));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~coragemRenovada[\masterFx] = Synth.tail(~coragemRenovada[\fxGroup], \coragemRenovadaMasterFx, [
        \inBus, ~coragemRenovada[\masterBus].index, \out, 0,
        \fxMix, ~coragemRenovada[\buses][\fxMix].asMap,
        \fxDecay, ~coragemRenovada[\buses][\fxDecay].asMap
    ]);
    ~coragemRenovada[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\coragemRenovadaNoteOn, { |vel, num, chan, src|
        [\coragemRenovadaSombra, \coragemRenovadaCoragem].do { |defName, z|
            var old, syn, prefix;
            prefix = (z + 1).asString;
            if(num >= ~coragemRenovada[\ccVals][("min" ++ prefix).asSymbol] and: {
                num <= ~coragemRenovada[\ccVals][("max" ++ prefix).asSymbol]
            }) {
                old = ~coragemRenovada[\notes][z][num];
                if(old.notNil) { old.set(\gate, 0) };
                syn = Synth(defName, [
                    \out, ~coragemRenovada[\masterBus].index,
                    \freq, num.midicps, \vel, vel / 127,
                    \vol, ~coragemRenovada[\buses][("vol" ++ prefix).asSymbol].asMap,
                    \lpf, ~coragemRenovada[\buses][("lpf" ++ prefix).asSymbol].asMap,
                    \hpf, ~coragemRenovada[\buses][("hpf" ++ prefix).asSymbol].asMap,
                    \pan, ~coragemRenovada[\buses][("pan" ++ prefix).asSymbol].asMap
                ], ~coragemRenovada[\synthGroup]);
                ~coragemRenovada[\notes][z][num] = syn;
            };
        };
    }, srcID: ~coragemUid);

    MIDIdef.noteOff(\coragemRenovadaNoteOff, { |vel, num, chan, src|
        2.do { |z|
            var syn = ~coragemRenovada[\notes][z][num];
            if(syn.notNil) {
                syn.set(\gate, 0);
                ~coragemRenovada[\notes][z][num] = nil;
            };
        };
    }, srcID: ~coragemUid);

    MIDIdef.cc(\coragemRenovadaCC, { |val, ccNum|
        var key, mapped, ui;
        key = ~coragemRenovada[\cc].keys.detect { |k| ~coragemRenovada[\cc][k] == ccNum };
        if(key.notNil) {
            mapped = switch(key,
                \vol1, { val.linlin(0, 127, 0, 0.8) },
                \vol2, { val.linlin(0, 127, 0, 0.8) },
                \lpf1, { val.linexp(0, 127, 80, 16000) },
                \lpf2, { val.linexp(0, 127, 80, 16000) },
                \hpf1, { val.linexp(0, 127, 20, 2000) },
                \hpf2, { val.linexp(0, 127, 20, 2000) },
                \pan1, { val.linlin(0, 127, -1, 1) },
                \pan2, { val.linlin(0, 127, -1, 1) },
                \fxMix, { val.linlin(0, 127, 0, 0.85) },
                \fxDecay, { val.linlin(0, 127, 0.2, 6.0) }
            );
            ~coragemRenovada[\ccVals][key] = mapped;
            ~coragemRenovada[\buses][key].set(mapped);
            ui = ~coragemRenovada[\guiSliders];
            if(ui.notNil and: { ui[key].notNil }) {
                defer {
                    ui[key][0].value = ui[key][1].unmap(mapped);
                    ui[key][2].string = mapped.round(0.01).asString;
                };
            };
        };
    }, srcID: ~coragemUid);

    ~coragemRenovada[\openGui] = {
        defer {
            var win, stack, specs, pages, pageButtons, dark, textColor;
            if(~coragemRenovada[\mainWin].notNil and: { ~coragemRenovada[\mainWin].isClosed.not }) {
                ~coragemRenovada[\mainWin].front;
            } {
                dark = Color.fromHexString("#1A1A24");
                textColor = Color.fromHexString("#DDD8C8");
                ~coragemRenovada[\guiSliders] = IdentityDictionary.new;
                specs = [
                    [
                        [\vol1, "Sombra Vol (CC 7)", 0, 0.8, \lin],
                        [\lpf1, "Sombra LPF (CC 74)", 80, 16000, \exp],
                        [\hpf1, "Sombra HPF (CC 75)", 20, 2000, \exp],
                        [\pan1, "Sombra Pan (CC 10)", -1, 1, \lin]
                    ],
                    [
                        [\vol2, "Coragem Vol (CC 20)", 0, 0.8, \lin],
                        [\lpf2, "Coragem LPF (CC 21)", 80, 16000, \exp],
                        [\hpf2, "Coragem HPF (CC 22)", 20, 2000, \exp],
                        [\pan2, "Coragem Pan (CC 23)", -1, 1, \lin]
                    ],
                    [
                        [\fxMix, "Eco e Luz Mix (CC 91)", 0, 0.85, \lin],
                        [\fxDecay, "Memoria Decay (CC 92)", 0.2, 6.0, \lin]
                    ]
                ];
                pages = specs.collect { |pageSpecs, pageIndex|
                    var page;
                    page = CompositeView().background_(dark);
                    page.layout = VLayout(
                        StaticText().string_(["1 - A TRISTEZA", "2 - RENOVAR A CORAGEM", "3 - O ESPACO ENTRE AS DUAS"][pageIndex])
                            .stringColor_(textColor),
                        *pageSpecs.collect { |pSpec|
                            var key, label, cs, slider, valueText, row;
                            key = pSpec[0];
                            label = pSpec[1];
                            cs = ControlSpec(pSpec[2], pSpec[3], pSpec[4]);
                            valueText = StaticText().string_(~coragemRenovada[\ccVals][key].round(0.01).asString)
                                .stringColor_(textColor).fixedWidth_(70);
                            slider = Slider().orientation_(\horizontal).value_(cs.unmap(~coragemRenovada[\ccVals][key]));
                            slider.action = { |sl|
                                var mapped = cs.map(sl.value);
                                ~coragemRenovada[\ccVals][key] = mapped;
                                ~coragemRenovada[\buses][key].set(mapped);
                                valueText.string = mapped.round(0.01).asString;
                            };
                            ~coragemRenovada[\guiSliders][key] = [slider, cs, valueText];
                            row = CompositeView().layout_(HLayout(
                                StaticText().string_(label).stringColor_(textColor).fixedWidth_(190), slider, valueText
                            ));
                            row.fixedHeight = 48;
                            row
                        }
                    );
                    page
                };
                stack = StackLayout.new.mode_(\stackOne);
                pages.do { |page| stack.add(page) };
                pageButtons = ["Tristeza", "Coragem", "Master FX"].collect { |name, i|
                    Button().states_([[name, textColor, Color.fromHexString("#343445")]])
                        .action_({ stack.index = i });
                };
                win = Window("Depois dos quadros: Tristeza / Coragem Renovada", Rect(100, 100, 660, 390));
                win.background = dark;
                win.layout = VLayout(HLayout(*pageButtons), stack);
                ~coragemRenovada[\mainWin] = win.front;
            };
        };
    };
    ~coragemRenovada[\openGui].value;
});
)


// Source: session_2026-12-03_19-00-10
// MODE: design
// THEME: Tambores, arpas, clarone.
(
~tamborArpaClarone = Event.new;
~tamborArpaClarone[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~tacInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~tacUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~tacInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~tacInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~tacInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~tacInDevice.isNil) {
        ~tacInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~tacInDevice.isNil) {
        ~tacInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~tacInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~tacInDevice = MIDIClient.sources.first;
    };
    if(~tacInDevice.notNil) {
        try { MIDIIn.connect(0, ~tacInDevice); } { MIDIIn.connectAll; };
        ~tacUid = ~tacInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~tacUid = nil;
    };
};

s.waitForBoot({
    var ns = ~tamborArpaClarone;

    ns[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 45, pan1: 0.0, min1: 24, max1: 72,
        vol2: 0.30, lpf2: 4800, hpf2: 90, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.28, fxDecay: 3.2
    );
    ns[\specs] = [
        [[\vol1, "Tambores Vol (CC 7)", 0.0, 0.8, 0.001],
         [\lpf1, "Tambores LPF (CC 74)", 120, 16000, 1],
         [\hpf1, "Tambores HPF (CC 75)", 20, 1800, 1],
         [\pan1, "Tambores Pan (CC 10)", -1.0, 1.0, 0.001],
         [\min1, "Zona 1 Min", 0, 127, 1],
         [\max1, "Zona 1 Max", 0, 127, 1]],
        [[\vol2, "Arpa/Clarone Vol (CC 20)", 0.0, 0.8, 0.001],
         [\lpf2, "Arpa/Clarone LPF (CC 21)", 120, 16000, 1],
         [\hpf2, "Arpa/Clarone HPF (CC 22)", 20, 1800, 1],
         [\pan2, "Arpa/Clarone Pan (CC 23)", -1.0, 1.0, 0.001],
         [\min2, "Zona 2 Min", 0, 127, 1],
         [\max2, "Zona 2 Max", 0, 127, 1]],
        [[\fxMix, "Reverb Mix (CC 91)", 0.0, 0.85, 0.001],
         [\fxDecay, "Reverb Decay (CC 92)", 0.3, 8.0, 0.01]]
    ];
    ns[\buses] = IdentityDictionary.new;
    ns[\ccVals].keysValuesDo { |k, v| ns[\buses][k] = Bus.control(s, 1).set(v); };
    ns[\masterBus] = Bus.audio(s, 2);
    ns[\synthGroup] = Group.new(s);
    ns[\fxGroup] = Group.after(ns[\synthGroup]);

    SynthDef(\tacTamborMemoria, { |out=0, freq=110, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=45, pan=0.0|
        var env, hitEnv, pitchEnv, skin, wood, rim, sig;
        env = EnvGen.kr(Env.adsr(0.002, 0.10, 0.24, 0.30, 1, -4), gate, doneAction: 2);
        hitEnv = EnvGen.kr(Env.perc(0.001, 0.065), gate);
        pitchEnv = EnvGen.kr(Env([2.8, 1.08, 1.0], [0.018, 0.09], \exp), gate);
        skin = SinOsc.ar(freq.clip(28, 900) * pitchEnv) * 0.85;
        wood = Ringz.ar(PinkNoise.ar(0.7), freq.clip(35, 1200) * [1.51, 2.17], [0.08, 0.045]).sum * 0.8;
        rim = HPF.ar(WhiteNoise.ar(0.65), 2400) * hitEnv;
        sig = ((skin + wood + rim) / 2.2.sqrt).tanh * 0.72;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.42.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.6.clip(0.05, 1.0));
        sig = Pan2.ar(sig, pan.clip(-1, 1));
        Out.ar(out, sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\tacArpaClarone, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4800, hpf=90, pan=0.0|
        var env, pluckEnv, f, arpa, clarone, breath, reed, drift, sig, stereo;
        env = EnvGen.kr(Env.adsr(0.018, 0.32, 0.58, 1.15, 1, -3), gate, doneAction: 2);
        pluckEnv = EnvGen.kr(Env.perc(0.002, 2.4, 1, -4), gate);
        f = freq.clip(40, 2200);
        drift = LFNoise1.kr(0.32).range(0.998, 1.002);
        arpa = Pluck.ar(WhiteNoise.ar(0.7), gate, 0.08, (1 / f).clip(0.0004, 0.025), 2.8, 0.32) * 2.2;
        arpa = arpa + (SinOsc.ar(f * 2.01) * pluckEnv * 0.13);
        breath = BPF.ar(PinkNoise.ar(0.4), (f * 4).clip(100, 7000), 0.32) * 1.4;
        reed = Pulse.ar(f * drift, SinOsc.kr(0.21).range(0.32, 0.52)) * 0.55;
        reed = reed + (SinOsc.ar(f) * 0.55) + (SinOsc.ar(f * 3.003) * 0.17);
        clarone = (reed + breath).tanh * 0.62;
        sig = (arpa * pluckEnv) + (clarone * 0.58);
        sig = (sig / 1.7).tanh * 0.85;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.35.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        stereo = sig + DelayC.ar(sig, 0.04, SinOsc.kr([0.31, 0.37]).range(0.008, 0.018));
        stereo = Splay.ar(stereo) * 0.72;
        stereo = if(stereo.isKindOf(Collection)) { Balance2.ar(stereo[0], stereo[1], pan.clip(-1, 1)) } { Pan2.ar(stereo, pan.clip(-1, 1)) };
        Out.ar(out, stereo * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol);
    }).add;

    SynthDef(\tacMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=3.2|
        var dry, wet, sig, mix;
        dry = In.ar(inBus, 2);
        wet = FreeVerb2.ar(dry[0], dry[1], 1.0, 0.82, 0.32);
        wet = wet + AllpassC.ar(wet, 0.12, [0.037, 0.053], fxDecay.clip(0.3, 8.0) * 0.32);
        mix = fxMix.clip(0.0, 0.85);
        sig = (dry * (1 - mix)) + (wet * mix);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ns[\masterFx] = Synth.tail(ns[\fxGroup], \tacMasterFx, [
        \inBus, ns[\masterBus].index, \out, 0,
        \fxMix, ns[\buses][\fxMix].asMap,
        \fxDecay, ns[\buses][\fxDecay].asMap
    ]);
    ns[\notes] = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\tacNoteOn, { |vel, num, chan, src|
        var zones;
        zones = if(chan == 0) { [0] } { if(chan == 1) { [1] } { [0, 1] } };
        zones.do { |z|
            var loKey, hiKey, defName;
            loKey = if(z == 0) { \min1 } { \min2 };
            hiKey = if(z == 0) { \max1 } { \max2 };
            if(num >= ns[\ccVals][loKey] and: { num <= ns[\ccVals][hiKey] }) {
                if(ns[\notes][z][num].notNil) { ns[\notes][z][num].set(\gate, 0); };
                defName = if(z == 0) { \tacTamborMemoria } { \tacArpaClarone };
                ns[\notes][z][num] = Synth(defName, [
                    \out, ns[\masterBus].index, \freq, num.midicps,
                    \vel, (vel / 127).clip(0.01, 1.0), \gate, 1,
                    \vol, ns[\buses][if(z == 0) { \vol1 } { \vol2 }].asMap,
                    \lpf, ns[\buses][if(z == 0) { \lpf1 } { \lpf2 }].asMap,
                    \hpf, ns[\buses][if(z == 0) { \hpf1 } { \hpf2 }].asMap,
                    \pan, ns[\buses][if(z == 0) { \pan1 } { \pan2 }].asMap
                ], ns[\synthGroup]);
            };
        };
    }, srcID: ~tacUid);

    MIDIdef.noteOff(\tacNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(ns[\notes][z][num].notNil) {
                ns[\notes][z][num].set(\gate, 0);
                ns[\notes][z][num] = nil;
            };
        };
    }, srcID: ~tacUid);

    MIDIdef.cc(\tacCC, { |val, ccNum|
        ns[\cc].keysValuesDo { |key, num|
            var spec, v;
            if(ccNum == num) {
                spec = ns[\specs].flatten.detect { |sp| sp[0] == key };
                v = spec[2] + ((val / 127) * (spec[3] - spec[2]));
                if(spec[4] == 1) { v = v.round(1) };
                ns[\ccVals][key] = v;
                ns[\buses][key].set(v);
                if(ns[\mainWin].notNil and: { ns[\mainWin].isClosed.not }) {
                    defer {
                        if(ns[\sliders][key].notNil) { ns[\sliders][key].value = v };
                        if(ns[\valueLabels][key].notNil) {
                            ns[\valueLabels][key].string = if(spec[4] == 1) { v.asInteger.asString } { v.round(0.001).asString };
                        };
                    };
                };
            };
        };
    }, srcID: ~tacUid);

    ns[\openGui] = {
        defer {
            var win, pageStack, pageIndex, pageTitle, pages, names;
            pages = Array.new;
            names = ["Tambores", "Arpas e Clarone", "Espaco Master"];
            pageIndex = 0;
            ns[\sliders] = IdentityDictionary.new;
            ns[\valueLabels] = IdentityDictionary.new;
            win = Window("Tambores, Arpas, Clarone", Rect(120, 120, 650, 390));
            win.background = Color.fromHexString("#1A1A24");
            ns[\mainWin] = win;
            win.layout = VLayout(
                StaticText().string_("TAMBORES  /  ARPAS  /  CLARONE").align_(\center)
                    .stringColor_(Color.fromHexString("#E7C891")).font_(Font("Helvetica", 18, true)),
                HLayout(
                    Button().states_([["< Pagina"]]).action_({
                        pageIndex = (pageIndex + 2) % 3;
                        pageStack.index = pageIndex;
                        pageTitle.string = names[pageIndex];
                    }),
                    [pageTitle = StaticText().string_(names[0]).align_(\center)
                        .stringColor_(Color.white).font_(Font("Helvetica", 14)), stretch: 1],
                    Button().states_([["Pagina >"]]).action_({
                        pageIndex = (pageIndex + 1) % 3;
                        pageStack.index = pageIndex;
                        pageTitle.string = names[pageIndex];
                    })
                ),
                View().layout_(StackLayout())
            );
            pageStack = win.view.children.last.layout;
            3.do { |pIdx|
                var page;
                page = View().layout_(VLayout());
                ns[\specs][pIdx].do { |spec|
                    var k, label, slider, valueLabel, row;
                    k = spec[0];
                    row = HLayout();
                    label = StaticText().string_(spec[1]).stringColor_(Color.fromHexString("#D8D8E4"))
                        .font_(Font("Helvetica", 12)).fixedWidth_(230);
                    slider = Slider().orientation_(\horizontal)
                        .background_(Color.fromHexString("#303044"))
                        .knobColor_(Color.fromHexString("#D99A5B"));
                    slider.minWidth = 270;
                    slider.value = ns[\ccVals][k];
                    valueLabel = StaticText().fixedWidth_(80).align_(\right).stringColor_(Color.white);
                    valueLabel.string = if(spec[4] == 1) { ns[\ccVals][k].asInteger.asString } { ns[\ccVals][k].round(0.001).asString };
                    slider.action = { |sl|
                        var v;
                        v = sl.value;
                        if(spec[4] == 1) { v = v.round(1); sl.value = v };
                        ns[\ccVals][k] = v;
                        ns[\buses][k].set(v);
                        valueLabel.string = if(spec[4] == 1) { v.asInteger.asString } { v.round(0.001).asString };
                    };
                    row.add(label); row.add(slider, 1); row.add(valueLabel);
                    page.layout.add(row);
                    ns[\sliders][k] = slider;
                    ns[\valueLabels][k] = valueLabel;
                };
                page.layout.add(nil, 1);
                pageStack.add(page);
            };
            pageStack.index = 0;
            win.front;
        };
    };
    ns[\openGui].value;
});
)


// Source: session_2026-12-03_19-06-56
// MODE: design
// THEME: Ataque percussivo e corpo extremamente expressivo.
(
~corpoAtaque = Event.new;
~corpoAtaque[\cc] = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92
);
MIDIClient.init;
~corpoAtaqueInDevice = nil;
if(~scPreferredMidiOmni == true) {
    MIDIIn.connectAll;
    ~corpoAtaqueUid = nil;
} {
    if(~scPreferredMidiUid.notNil) {
        if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
~corpoAtaqueInDevice = if(~scPreferredMidiUid.notNil) {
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
    if(~corpoAtaqueInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
        ~corpoAtaqueInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
        };
    };
    if(~corpoAtaqueInDevice.isNil) {
        ~corpoAtaqueInDevice = MIDIClient.sources.detect { |src|
            var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
            d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
        };
    };
    if(~corpoAtaqueInDevice.isNil) {
        ~corpoAtaqueInDevice = MIDIClient.sources.detect { |src|
            ((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
        };
    };
    if(~corpoAtaqueInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
        ~corpoAtaqueInDevice = MIDIClient.sources.first;
    };
    if(~corpoAtaqueInDevice.notNil) {
        try { MIDIIn.connect(0, ~corpoAtaqueInDevice); } { MIDIIn.connectAll; };
        ~corpoAtaqueUid = ~corpoAtaqueInDevice.uid;
    } {
        MIDIIn.connectAll;
        ~corpoAtaqueUid = nil;
    };
};

s.waitForBoot({
    ~corpoAtaque[\ccVals] = (
        vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5
    );
    ~corpoAtaque[\buses] = IdentityDictionary.new;
    ~corpoAtaque[\ccVals].keysValuesDo { |k, v|
        ~corpoAtaque[\buses][k] = Bus.control(s, 1).set(v);
    };
    ~corpoAtaque[\masterBus] = Bus.audio(s, 2);
    ~corpoAtaque[\synthGroup] = Group.new(s);
    ~corpoAtaque[\fxGroup] = Group.after(~corpoAtaque[\synthGroup]);
    ~corpoAtaque[\notes] = Array.fill(2, { Array.newClear(128) });

    SynthDef(\corpoAtaquePele, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0.0|
        var env, pluck, snap, thump, sig, cut, pitchEnv;
        env = EnvGen.kr(Env.adsr(0.002, 0.16, 0.52, 1.25, 1, -3), gate, doneAction: 2);
        pitchEnv = EnvGen.kr(Env([2.5, 1], [0.045], \exp));
        pluck = Pluck.ar(
            WhiteNoise.ar(0.8), 1, 0.08,
            freq.reciprocal.clip(0.0005, 0.08),
            0.7 + (vel * 3.2),
            (0.18 + (vel * 0.52)).clip(-0.95, 0.95)
        );
        snap = BPF.ar(WhiteNoise.ar, (freq * 13).clip(80, 16000), 0.28.clip(0.05, 1.0)) * 5;
        snap = snap * EnvGen.kr(Env.perc(0.001, 0.055));
        thump = SinOsc.ar(freq * pitchEnv) * EnvGen.kr(Env.perc(0.001, 0.20));
        sig = ((pluck * 1.35) + (snap * 0.32) + (thump * 0.65)).tanh;
        cut = (lpf * (0.55 + (vel * 0.9))).clip(40, 18000);
        sig = RLPF.ar(sig, cut, (0.48 - (vel * 0.20)).clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7.clip(0.05, 1.0));
        sig = sig * 0.62 * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\corpoAtaqueCarne, { |out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0|
        var env, hit, exc, modes, mod, carrier, sig, cut;
        env = EnvGen.kr(Env.adsr(0.003, 0.24, 0.62, 1.8, 1, -2), gate, doneAction: 2);
        hit = EnvGen.kr(Env.perc(0.001, 0.12));
        exc = WhiteNoise.ar * Decay2.ar(Impulse.ar(0), 0.001, 0.045);
        modes = DynKlank.ar(
            Ref([[1, 2.02, 3.91, 5.43], [0.5, 0.27, 0.14, 0.08], [1.2, 0.85, 0.55, 0.32]]),
            exc, freq
        ) * 3.2;
        mod = SinOsc.ar(freq * (1.5 + vel)) * freq * (0.25 + (vel * 1.7)) * (0.3 + hit);
        carrier = SinOsc.ar(freq + mod);
        sig = ((carrier * 0.7) + (modes * 0.8) + (hit * carrier * 0.35)).tanh;
        cut = (lpf * (0.45 + (vel * 1.1)) * (1 + (hit * 0.8))).clip(40, 18000);
        sig = RLPF.ar(sig, cut, (0.38 - (vel * 0.16)).clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.65.clip(0.05, 1.0));
        sig = sig * 0.58 * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    SynthDef(\corpoAtaqueMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, wet;
        sig = In.ar(inBus, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1, (fxDecay / 6).clip(0.15, 0.95), 0.28);
        sig = (sig * (1 - fxMix.clip(0, 0.9))) + (wet * fxMix.clip(0, 0.9));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;
    s.sync;

    ~corpoAtaque[\masterFx] = Synth.tail(~corpoAtaque[\fxGroup], \corpoAtaqueMasterFx, [
        \inBus, ~corpoAtaque[\masterBus].index, \out, 0,
        \fxMix, ~corpoAtaque[\buses][\fxMix].asMap,
        \fxDecay, ~corpoAtaque[\buses][\fxDecay].asMap
    ]);

    MIDIdef.noteOn(\corpoAtaqueNoteOn, { |vel, num, chan, src|
        var v, zone;
        v = vel / 127;
        if(vel == 0) {
            2.do { |z|
                if(~corpoAtaque[\notes][z][num].notNil) {
                    ~corpoAtaque[\notes][z][num].set(\gate, 0);
                    ~corpoAtaque[\notes][z][num] = nil;
                };
            };
        } {
            if(num >= ~corpoAtaque[\ccVals][\min1] and: { num <= ~corpoAtaque[\ccVals][\max1] }) {
                zone = 0;
                if(~corpoAtaque[\notes][zone][num].notNil) { ~corpoAtaque[\notes][zone][num].set(\gate, 0); };
                ~corpoAtaque[\notes][zone][num] = Synth(\corpoAtaquePele, [
                    \out, ~corpoAtaque[\masterBus], \freq, num.midicps, \vel, v,
                    \vol, ~corpoAtaque[\buses][\vol1].asMap, \lpf, ~corpoAtaque[\buses][\lpf1].asMap,
                    \hpf, ~corpoAtaque[\buses][\hpf1].asMap, \pan, ~corpoAtaque[\buses][\pan1].asMap
                ], ~corpoAtaque[\synthGroup]);
            };
            if(num >= ~corpoAtaque[\ccVals][\min2] and: { num <= ~corpoAtaque[\ccVals][\max2] }) {
                zone = 1;
                if(~corpoAtaque[\notes][zone][num].notNil) { ~corpoAtaque[\notes][zone][num].set(\gate, 0); };
                ~corpoAtaque[\notes][zone][num] = Synth(\corpoAtaqueCarne, [
                    \out, ~corpoAtaque[\masterBus], \freq, num.midicps, \vel, v,
                    \vol, ~corpoAtaque[\buses][\vol2].asMap, \lpf, ~corpoAtaque[\buses][\lpf2].asMap,
                    \hpf, ~corpoAtaque[\buses][\hpf2].asMap, \pan, ~corpoAtaque[\buses][\pan2].asMap
                ], ~corpoAtaque[\synthGroup]);
            };
        };
    }, srcID: ~corpoAtaqueUid);

    MIDIdef.noteOff(\corpoAtaqueNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~corpoAtaque[\notes][z][num].notNil) {
                ~corpoAtaque[\notes][z][num].set(\gate, 0);
                ~corpoAtaque[\notes][z][num] = nil;
            };
        };
    }, srcID: ~corpoAtaqueUid);

    MIDIdef.cc(\corpoAtaqueCC, { |val, ccNum|
        var key, norm, mapped;
        key = ~corpoAtaque[\cc].findKeyForValue(ccNum);
        if(key.notNil) {
            norm = val / 127;
            mapped = case
            { key.asString.contains("vol") } { norm * 0.8 }
            { key.asString.contains("lpf") } { norm.linexp(0, 1, 80, 14000) }
            { key.asString.contains("hpf") } { norm.linexp(0, 1, 20, 3000) }
            { key.asString.contains("pan") } { norm.linlin(0, 1, -1, 1) }
            { key == \fxMix } { norm * 0.85 }
            { key == \fxDecay } { norm.linlin(0, 1, 0.3, 6.0) }
            { norm };
            ~corpoAtaque[\ccVals][key] = mapped;
            ~corpoAtaque[\buses][key].set(mapped);
        };
    }, srcID: ~corpoAtaqueUid);

    ~corpoAtaque[\openGui] = {
        defer {
            var win, pages, stack, pageLabel, specs, buildPage, pageIndex;
            if(~corpoAtaque[\mainWin].notNil and: { ~corpoAtaque[\mainWin].isClosed.not }) {
                ~corpoAtaque[\mainWin].front;
            } {
                specs = [
                    [\vol1, "Pele Vol (CC 7)", 0.0, 0.8, \lin], [\lpf1, "Pele LPF (CC 74)", 80, 14000, \exp],
                    [\hpf1, "Pele HPF (CC 75)", 20, 3000, \exp], [\pan1, "Pele Pan (CC 10)", -1, 1, \lin],
                    [\min1, "Pele Nota Min", 0, 127, \lin], [\max1, "Pele Nota Max", 0, 127, \lin],
                    [\vol2, "Carne Vol (CC 20)", 0.0, 0.8, \lin], [\lpf2, "Carne LPF (CC 21)", 80, 14000, \exp],
                    [\hpf2, "Carne HPF (CC 22)", 20, 3000, \exp], [\pan2, "Carne Pan (CC 23)", -1, 1, \lin],
                    [\min2, "Carne Nota Min", 0, 127, \lin], [\max2, "Carne Nota Max", 0, 127, \lin],
                    [\fxMix, "Reverb Mix (CC 91)", 0, 0.85, \lin], [\fxDecay, "Reverb Decay (CC 92)", 0.3, 6, \lin]
                ];
                buildPage = { |items|
                    var view;
                    view = View();
                    view.layout = VLayout();
                    items.do { |spec|
                        var key, label, cs, row, readout, slider;
                        key = spec[0]; label = spec[1];
                        cs = ControlSpec(spec[2], spec[3], spec[4]);
                        row = View(); readout = StaticText().fixedWidth_(76);
                        slider = Slider().orientation_(\horizontal).value_(cs.unmap(~corpoAtaque[\ccVals][key]));
                        readout.string = if(~corpoAtaque[\ccVals][key] >= 100) {
                            ~corpoAtaque[\ccVals][key].round(1).asString
                        } { ~corpoAtaque[\ccVals][key].round(0.001).asString };
                        slider.action = { |widget|
                            var value;
                            value = cs.map(widget.value);
                            if([\min1, \max1, \min2, \max2].includes(key)) { value = value.round(1); };
                            ~corpoAtaque[\ccVals][key] = value;
                            ~corpoAtaque[\buses][key].set(value);
                            readout.string = if(value >= 100) { value.round(1).asString } { value.round(0.001).asString };
                        };
                        row.layout = HLayout(StaticText().string_(label).fixedWidth_(190), slider, readout);
                        view.layout.add(row);
                    };
                    view.layout.add(nil, 1);
                    view
                };
                pages = [buildPage.(specs[0..5]), buildPage.(specs[6..11]), buildPage.(specs[12..13])];
                pageIndex = 0;
                win = Window("Corpo Ataque | Percussao Expressiva", Rect(100, 100, 650, 360));
                win.background = Color.fromHexString("#1A1A24");
                stack = StackLayout(pages[0], pages[1], pages[2]);
                pageLabel = StaticText().string_("1 / 3  PELE").align_(\center).stringColor_(Color.white);
                win.layout = VLayout(
                    StaticText().string_("ATAQUE PERCUSSIVO / CORPO EXTREMAMENTE EXPRESSIVO").align_(\center).stringColor_(Color.fromHexString("#E8B86D")),
                    HLayout(
                        Button().states_([["<"]]).action = {
                            pageIndex = (pageIndex - 1).wrap(0, 2); stack.index = pageIndex;
                            pageLabel.string = (pageIndex + 1).asString ++ " / 3  " ++ ["PELE", "CARNE", "MASTER FX"][pageIndex];
                        },
                        pageLabel,
                        Button().states_([[">"]]).action = {
                            pageIndex = (pageIndex + 1).wrap(0, 2); stack.index = pageIndex;
                            pageLabel.string = (pageIndex + 1).asString ++ " / 3  " ++ ["PELE", "CARNE", "MASTER FX"][pageIndex];
                        }
                    ),
                    stack
                );
                ~corpoAtaque[\mainWin] = win;
                win.front;
            };
        };
    };
    ~corpoAtaque[\openGui].value;
});
)


// Source: session_2026-12-04_16-51-46
// MODE: design
// THEME: Qual era o assunto da ópera que você planejou com Dylan Thomas? Não penso que se possa dizer que o projeto jamais foi além da escolha de um assunto, mas Dyla...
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


// Source: session_2026-12-04_16-52-01
// MODE: design
// THEME: A boa fortuna e o infortúnio, o arrependimento e a humilhação surgem do movimento.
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


// Source: session_2026-12-04_16-55-02
// MODE: design
// THEME: Vamos chamar esse mecanismo de reconhecimento de processador central de alturas. A principal função dessa unidade neural é transformar o padrão de atividade ...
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


// Source: session_2026-12-04_16-58-52
// MODE: design
// THEME: Percussão atonal.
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


// Source: session_2026-12-04_17-06-14
// MODE: design
// THEME: Orgão.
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
