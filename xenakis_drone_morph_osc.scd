// ==========================================
// STEP 0: GLOBAL OSC NETWORKING CONFIGURATION
// ==========================================

//Run this to reference the default options of SuperCollider:
o = Server.default.options;

//Run this command to see all available output devices:
ServerOptions.outDevices.inspect;

//Then, set the exact name of the output device you'd like to use here:
o.outDevice_("your-output-here");

//Do the same for input devices:
// ServerOptions.inDevices.inspect;
//o.inDevice_("your-input-here");

//Then, reboot the server
Server.default.reboot;

// If you run into too much trouble with sample rate mismatch and won't use inputs like a microphone, just the output, you can ignore the input bus for a quick work around:
//o.numInputBusChannels_(0);
Server.default.reboot;

(
~scOscPort = NetAddr.langPort; // Standard sclang port: 57120

// Remote Target: Cycling '74 Max 9 (Default: 127.0.0.1:9000)
~maxHost = "127.0.0.1";
~maxPort = 9000;
~maxAddr = NetAddr(~maxHost, ~maxPort);

("Step 0: SuperCollider OSC listening on port: " ++ ~scOscPort).postln;
("Step 0: Bidirectional Telemetry targeting Max 9 at: " ++ ~maxHost ++ ":" ++ ~maxPort).postln;
);

// ==========================================
// STEP 1: AUDIO SERVER BOOT & SYNTHESIS ENGINE
// ==========================================
(
s.options.memSize = 262144;
s.boot;

s.waitForBoot({
    // ----------------------------------------------------
    // Global State Dictionary
    // ----------------------------------------------------
    ~state = (
        morphX: 0.50,
        morphY: 0.50,
        timbreDrift: 0.25,
        pitchDrift: 4.0,
        tremDepth: 0.0,
        tremRate: 3.5,
        panWidth: 0.40,
        conductor: 1,
        density: 0.65,
        fieldDur: 12.0,
        wander: 0,
        wanderSpeed: 1.0,
        delTime: 0.42,
        delFb: 0.32,
        delMix: 0.16,
        verbDecay: 0.62,
        verbMix: 0.18,
        masterLpf: 16000,
        masterVol: 0.85,
        masterDrive: 0.15,
        octMorph: 0.0,
        octDepth: 0.30,
        octRate: 0.04
    );

    // ----------------------------------------------------
    // 6 Voices Internal State Tracking
    // ----------------------------------------------------
    ~numVoices = 6;
    ~voiceNames = [
        "V1: Harmonic Presence Bass",
        "V2: Microtonal Cauchy Swarm",
        "V3: Lyra Cross-Mod Wavefolder",
        "V4: Stochastic Poisson Dust",
        "V5: Micro-Glissando Sieve Ribbon",
        "V6: Apotheosis Shimmer Cloud"
    ];

    // Initial chord: D2 (38), A2 (45), D3 (50), F#3 (54), A3 (57), C#4 (61) [Dmaj7 drone]
    ~droneStarted = false; // Drone starts in silent STANDBY; activates only upon receiving notes!
    ~voiceTargetPitches = [38.0, 45.0, 50.0, 54.0, 57.0, 61.0];
    ~voiceActive = Array.fill(~numVoices, { 0 });         // Starts 0 (Silent)
    ~voiceLatched = Array.fill(~numVoices, { 0 });
    ~voiceSolo = Array.fill(~numVoices, { 0 });           // 0 = Normal, 1 = Solo active
    ~voiceOscHeld = Array.fill(~numVoices, { nil });      // Tracks note holding voice
    ~voiceHasReceivedNote = Array.fill(~numVoices, { false }); // Tracks deliberate note activation
    ~voiceTimers = Array.fill(~numVoices, { rrand(8.0, 24.0) });
    ~voiceVols = [0.28, 0.22, 0.20, 0.18, 0.20, 0.26];
    ~voicePans = [-0.75, -0.45, -0.15, 0.15, 0.45, 0.60]; // Individually pannable
    ~voiceLpfs = Array.fill(~numVoices, { 20000.0 });     // Per-voice low-pass filter cutoff (Hz)
    ~voicePanPhases = [0.0, 0.33, 0.66, 0.50, 0.85, 0.15];
    ~voiceAmps = Array.fill(~numVoices, { 0.0 });
    ~polyMode = 0; // 0 = Round-Robin, 1 = All Voices (Unison Stack), 2..7 = Target Voice 1..6
    ~sustainedNotes = List.new; // Unlimited pool of sustained MIDI notes (e.g. 48+ notes)
    ~sustainedNoteCursor = 0;
    ~rrVoicePtr = 0;

    // Converts incoming pitch value to MIDI note: values > 127.0 are treated as MIDI cents (e.g. 6000 -> 60.0, 6050 -> 60.5)
    ~parseNoteToMidi = { |rawVal|
        var v = rawVal.asFloat;
        if(v > 127.0, { v / 100.0 }, { v });
    };

    // Formats a MIDI note (including microtonal cents) as e.g. "C4" or "F#3 +50c"
    ~midiToNoteName = { |midi|
        var names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
        var nearest = midi.round(1).asInteger;
        var cents = ((midi - nearest) * 100.0).round(1).asInteger;
        var pc = nearest.mod(12);
        var oct = (nearest.div(12)) - 1;
        var baseStr = names[pc] ++ oct.asString;
        if(cents.abs >= 2) {
            baseStr ++ (if(cents > 0, "+", "")) ++ cents.asString ++ "c"
        } {
            baseStr
        };
    };

    // Voice-Specific Effects Initial Parameters
    ~voiceFxParams = (
        v1Drive: 0.30,     // Voice 1 Analog Tape Saturation & Punch Exciter
        v2Sparkle: 0.30,   // Voice 2 High-Frequency Harmonic Comb Exciter
        v3BpfFreq: 1200.0, // Voice 3 Manageable Band-Pass Filter Cutoff (Hz)
        v3BpfRq: 0.35,     // Voice 3 Manageable BPF Resonance / Bandwidth
        v3BpfMix: 0.80,    // Voice 3 BPF Blend (Folded <-> Formant Peak)
        v4Shimmer: 0.35,   // Voice 4 Octave-Up Celestial Shimmer
        v5Dist: 0.28,      // Voice 5 Dedicated Sieve Waveshaper Distortion
        v6Spread: 0.35     // Voice 6 Harmonic Chord Cluster Dispersion
    );

    // ----------------------------------------------------
    // Modulation Matrix Internal State (ALL START AT 0.0)
    // ----------------------------------------------------
    ~modState = (
        lfoWave: 0,        // 0 = Sine, 1 = Square, 2 = Random
        lfoFreq: 0.50,     // Hz (0.01 .. 30.0)
        lfoSmooth: 0.35,   // Random curve smoothness (0.0 .. 1.0)
        msegRate: 0.25,    // Cycling rate in Hz (0.01 .. 20.0)
        msegPoints: [
            [0.0, 0.15, 0.35, 0.65, 0.85, 1.0],
            [0.0, 0.85, 0.25, 0.95, 0.15, 0.0]
        ],

        // Matrix Routing Depths (-1.0 .. +1.0) - All initialized to 0.0
        mod_lfo_timbre: 0.0,   mod_mseg_timbre: 0.0,   mod_x_timbre: 0.0,   mod_y_timbre: 0.0,
        mod_lfo_pitch: 0.0,    mod_mseg_pitch: 0.0,    mod_x_pitch: 0.0,    mod_y_pitch: 0.0,
        mod_lfo_tremRate: 0.0, mod_mseg_tremRate: 0.0, mod_x_tremRate: 0.0, mod_y_tremRate: 0.0,
        mod_lfo_tremDepth: 0.0,mod_mseg_tremDepth: 0.0,mod_x_tremDepth: 0.0,mod_y_tremDepth: 0.0,
        mod_lfo_panWidth: 0.0, mod_mseg_panWidth: 0.0, mod_x_panWidth: 0.0, mod_y_panWidth: 0.0,
        mod_lfo_lpf: 0.0,      mod_mseg_lpf: 0.0,      mod_x_lpf: 0.0,      mod_y_lpf: 0.0,
        mod_lfo_delMix: 0.0,   mod_mseg_delMix: 0.0,   mod_x_delMix: 0.0,   mod_y_delMix: 0.0,
        mod_lfo_verbMix: 0.0,  mod_mseg_verbMix: 0.0,  mod_x_verbMix: 0.0,  mod_y_verbMix: 0.0
    );

    // Pre-cleanup if re-evaluating
    if(~conductorTask.notNil) { ~conductorTask.stop; ~conductorTask = nil };
    if(~sustainedCycleTask.notNil) { ~sustainedCycleTask.stop; ~sustainedCycleTask = nil };
    if(~wanderTask.notNil) { ~wanderTask.stop; ~wanderTask = nil };
    if(~oscTelemetryTask.notNil) { ~oscTelemetryTask.stop; ~oscTelemetryTask = nil };
    if(~guiUpdater.notNil) { ~guiUpdater.stop; ~guiUpdater = nil };
    if(~modSynth.notNil) { s.listSendBundle(nil, [[\error, -1], ~modSynth.freeMsg, [\error, -2]]); ~modSynth = nil };
    if(~voiceSynths.notNil) { ~voiceSynths.do { |syn| if(syn.notNil) { s.listSendBundle(nil, [[\error, -1], syn.freeMsg, [\error, -2]]) } }; ~voiceSynths = nil };
    if(~fxDelay.notNil) { s.listSendBundle(nil, [[\error, -1], ~fxDelay.freeMsg, [\error, -2]]); ~fxDelay = nil };
    if(~fxReverb.notNil) { s.listSendBundle(nil, [[\error, -1], ~fxReverb.freeMsg, [\error, -2]]); ~fxReverb = nil };
    if(~masterSynth.notNil) { s.listSendBundle(nil, [[\error, -1], ~masterSynth.freeMsg, [\error, -2]]); ~masterSynth = nil };
    if(~voiceGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~voiceGroup.freeMsg, [\error, -2]]); ~voiceGroup = nil };
    if(~fxGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~fxGroup.freeMsg, [\error, -2]]); ~fxGroup = nil };
    if(~masterGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~masterGroup.freeMsg, [\error, -2]]); ~masterGroup = nil };
    if(~modGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~modGroup.freeMsg, [\error, -2]]); ~modGroup = nil };

    if(~buses.notNil) { ~buses.keysValuesDo { |k, b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~envLevelBuses.notNil) { ~envLevelBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~modVisualBuses.notNil) { ~modVisualBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~msegBuffer.notNil) { ~msegBuffer.free; ~msegBuffer = nil };

    // Allocate Control and Audio Buses
    ~buses = ();
    ~state.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v) };

    ~voiceBuses = Array.fill(~numVoices, { |i|
        (
            freq: Bus.control(s, 1).set(~voiceTargetPitches[i].midicps),
            gate: Bus.control(s, 1).set(0.0), // Starts with gate = 0.0 (SILENT STANDBY)
            vol: Bus.control(s, 1).set(~voiceVols[i]),
            pan: Bus.control(s, 1).set(~voicePans[i]),
            lpf: Bus.control(s, 1).set(~voiceLpfs[i]),
            msegRate: Bus.control(s, 1).set(1.0)
        )
    });

    // Voice-Specific FX Control Buses
    ~voiceBuses[0][\v1Drive] = Bus.control(s, 1).set(~voiceFxParams[\v1Drive]);
    ~voiceBuses[1][\v2Sparkle] = Bus.control(s, 1).set(~voiceFxParams[\v2Sparkle]);
    ~voiceBuses[2][\v3BpfFreq] = Bus.control(s, 1).set(~voiceFxParams[\v3BpfFreq]);
    ~voiceBuses[2][\v3BpfRq] = Bus.control(s, 1).set(~voiceFxParams[\v3BpfRq]);
    ~voiceBuses[2][\v3BpfMix] = Bus.control(s, 1).set(~voiceFxParams[\v3BpfMix]);
    ~voiceBuses[3][\v4Shimmer] = Bus.control(s, 1).set(~voiceFxParams[\v4Shimmer]);
    ~voiceBuses[4][\v5Dist] = Bus.control(s, 1).set(~voiceFxParams[\v5Dist]);
    ~voiceBuses[5][\v6Spread] = Bus.control(s, 1).set(~voiceFxParams[\v6Spread]);

    ~envLevelBuses = Array.fill(~numVoices, { Bus.control(s, 1).set(0.0) });
    ~modVisualBuses = (
        lfo: Bus.control(s, 1).set(0.0),
        mseg: Bus.control(s, 1).set(0.0)
    );

    ~msegBuffer = Buffer.alloc(s, 1024, 1);

    ~updateMsegBuffer = { |xs, ys|
        var dts, levels, env, sig;
        var order = xs.order;
        var oxs = xs[order];
        var oys = ys[order];

        if(oxs.first > 0.0) { oxs = [0.0] ++ oxs; oys = [oys.first] ++ oys };
        if(oxs.last < 1.0) { oxs = oxs ++ [1.0]; oys = oys ++ [oys.last] };

        dts = oxs.differentiate.drop(1);
        dts = dts.collect { |dt| dt.max(0.001) };
        levels = oys;

        env = Env(levels, dts, \lin);
        sig = env.asSignal(1024);
        ~msegBuffer.loadCollection(sig.as(Array));
    };

    // MSEG Shape Preset Handler (Updates state, buffer, and redraws GUI)
    ~setMsegPreset = { |name|
        var pts;
        switch(name.asString.toLower,
            "ramp", {
                pts = [[0.0, 1.0], [0.0, 1.0]];
            },
            "ramp_dn", {
                pts = [[0.0, 1.0], [1.0, 0.0]];
            },
            "tri", {
                pts = [[0.0, 0.5, 1.0], [0.0, 1.0, 0.0]];
            },
            "pluck", {
                pts = [[0.0, 0.06, 0.35, 1.0], [0.0, 1.0, 0.20, 0.0]];
            },
            "sieve", {
                // Xenakis stochastic sieve envelope
                pts = [
                    [0.0, 0.12, 0.28, 0.45, 0.62, 0.78, 0.90, 1.0],
                    [0.0, 0.90, 0.15, 0.85, 0.30, 0.95, 0.10, 0.0]
                ];
            },
            {
                pts = [[0.0, 0.5, 1.0], [0.0, 1.0, 0.0]];
            }
        );
        ~modState[\msegPoints] = pts;
        ~updateMsegBuffer.value(pts[0], pts[1]);
        if(~msegView.notNil) {
            {
                ~msegView.value = pts;
                ~msegView.refresh;
            }.defer;
        };
    };

    ~updateMsegBuffer.value(~modState[\msegPoints][0], ~modState[\msegPoints][1]);

    // Volume & Solo Synchronization Engine
    ~updateVoiceVolumes = {
        var hasSolo = ~voiceSolo.includes(1);
        ~numVoices.do { |i|
            var effectiveVol;
            if(hasSolo) {
                effectiveVol = if(~voiceSolo[i] == 1, { ~voiceVols[i] }, { 0.0 });
            } {
                effectiveVol = ~voiceVols[i];
            };
            ~voiceBuses[i][\vol].set(effectiveVol);
        };
    };

    ~setVoiceSolo = { |idx, state|
        ~voiceSolo[idx] = state.asInteger;
        ~updateVoiceVolumes.value;
        if(~voiceSoloBtns.notNil and: { ~voiceSoloBtns[idx].notNil }) {
            { ~voiceSoloBtns[idx].value = state.asInteger }.defer;
        };
        ~logOsc.value(["/xenakis/voice/" ++ (idx + 1) ++ "/solo", state], "Voice " ++ (idx + 1) ++ " Solo: " ++ (if(state > 0, "ON", "OFF")));
    };

    ~clearAllSolos = {
        ~numVoices.do { |i|
            ~voiceSolo[i] = 0;
            if(~voiceSoloBtns.notNil and: { ~voiceSoloBtns[i].notNil }) {
                { ~voiceSoloBtns[i].value = 0 }.defer;
            };
        };
        ~updateVoiceVolumes.value;
        ~logOsc.value(["/xenakis/solo/clear"], "All voice solos cleared.");
    };

    // End Performance / Panic: Immediately stops all voices and prevents conductor re-triggering
    ~endPerformance = {
        ~droneStarted = false;
        ~sustainedNotes.clear;
        ~sustainedNoteCursor = 0;
        ~numVoices.do { |i|
            ~voiceLatched[i] = 0;
            ~voiceSolo[i] = 0;
            ~voiceOscHeld[i] = nil;
            ~voiceHasReceivedNote[i] = false;
            ~voiceActive[i] = 0;
            // Forced fast 50ms release (-1.05) bypasses long MSEG release tails cleanly
            ~voiceBuses[i][\gate].set(-1.05);
            if(~voiceLatchedBtns.notNil and: { ~voiceLatchedBtns[i].notNil }) {
                { ~voiceLatchedBtns[i].value = 0 }.defer;
            };
            if(~voiceSoloBtns.notNil and: { ~voiceSoloBtns[i].notNil }) {
                { ~voiceSoloBtns[i].value = 0 }.defer;
            };
        };
        ~updateVoiceVolumes.value;
        // Return gate bus to silent standby (0.0) after forced release completes
        SystemClock.sched(0.08, {
            ~numVoices.do { |i|
                if(~voiceActive[i] == 0 and: { ~voiceLatched[i] == 0 }) {
                    ~voiceBuses[i][\gate].set(0.0);
                };
            };
            nil
        });
    };

    // Shared Audio Buses & Cross-Modulation Feed
    ~voiceMixBus = Bus.audio(s, 2);
    ~delaySendBus = Bus.audio(s, 2);
    ~reverbSendBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);
    ~xmodBus = Bus.audio(s, 1);

    // Node Execution Hierarchy
    ~modGroup = Group.new(s);
    ~voiceGroup = Group.after(~modGroup);
    ~fxGroup = Group.after(~voiceGroup);
    ~masterGroup = Group.after(~fxGroup);

    // ----------------------------------------------------
    // MASTER FX SYNTH DEFS
    // ----------------------------------------------------
    SynthDef(\xen_Master, {
        arg inBus, out=0, lpf=16000, drive=0.15, vol=0.85;
        var sig, dVal, sat, exciter, dMix, lpfFreq;

        sig = In.ar(inBus, 2);

        // 1. Master Analog Saturation & Harmonic Exciter (before LPF so LPF sculpts total spectrum)
        dVal = Lag.kr(drive.clip(0.0, 1.0), 0.08);
        sat = (sig * (1.0 + (dVal * 10.0))).tanh;
        exciter = HPF.ar((sig * (1.0 + (dVal * 12.0))).tanh, 700) * (0.45 + (dVal * 0.50));
        dMix = (sat * 0.70) + exciter;
        sig = SelectX.ar(dVal, [sig, dMix]);

        // 1b. Anti-Stridency Ear-Fatigue Smoothing (tames harsh 3-7 kHz peaks on dense chords)
        sig = BPeakEQ.ar(sig, 3600, 1.3, -3.5);
        sig = BHiShelf.ar(sig, 6800, 1.0, -3.5);

        // 2. 24dB/oct Cascaded Master Low-Pass Filter
        lpfFreq = Lag.kr(lpf.clip(200, 20000), 0.10);
        sig = LPF.ar(LPF.ar(sig, lpfFreq), lpfFreq);

        // 3. Master Volume & Safety Brickwall Limiter
        sig = Limiter.ar(sig * Lag.kr(vol.clip(0.0, 1.2), 0.08), 0.95);
        Out.ar(out, Sanitize.ar(sig));
    }).add;

    SynthDef(\xen_StochDelay, {
        arg inBus, outBus, time=0.42, fb=0.50, mix=0.35;
        var inSig, dTime, dDecay, combSig, wet, dry, m;

        inSig = In.ar(inBus, 2);
        dTime = Lag.kr(time.clip(0.02, 1.8), 0.15);
        dDecay = Lag.kr(fb.clip(0.0, 0.95), 0.1).linlin(0, 0.95, 0.08, 9.0);

        // Extract pure delayed echoes by subtracting immediate t=0 feedforward path
        combSig = CombC.ar(
            inSig, 2.0,
            [dTime, (dTime * 1.13).clip(0.02, 1.95)] + LFNoise2.kr(0.25).bipolar(0.005),
            dDecay
        );
        wet = LPF.ar(HPF.ar(combSig - inSig, 90), 6500);
        wet = Sanitize.ar(wet);
        dry = inSig;
        m = Lag.kr(mix.clip(0, 1), 0.08);
        Out.ar(outBus, (dry * (1.0 - (m * 0.35))) + (wet * m * 1.25));
    }).add;

    SynthDef(\xen_OrgReverb, {
        arg inBus, outBus, decay=0.82, mix=0.38;
        var inSig, dec, wet, dry, m;

        inSig = In.ar(inBus, 2);
        dec = Lag.kr(decay.clip(0.1, 0.98), 0.1);

        wet = DelayN.ar(inSig, 0.05, [0.023, 0.037]);
        wet = AllpassN.ar(wet, 0.08, [0.047, 0.053], dec * 3.5);
        wet = AllpassN.ar(wet, 0.10, [0.063, 0.071], dec * 2.8);
        wet = AllpassN.ar(wet, 0.12, [0.091, 0.097], dec * 2.4);
        wet = FreeVerb2.ar(wet[0], wet[1], 1.0, dec, 0.45);

        wet = Sanitize.ar(wet);
        dry = inSig;
        m = Lag.kr(mix.clip(0, 1), 0.08);
        Out.ar(outBus, (dry * (1.0 - (m * 0.45))) + (wet * m * 1.35));
    }).add;

    // Shared DSP Builder: Looping MSEG, Pitch Drift, Tremolo AM, Panning, and Morph Pad Impact
    ~buildSharedDSP = { |targetFreq, gate, msegRate, rlsTime, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, basePan, panWidth, panPhaseOffset, morphX, morphY|
        var rate, levels, times, curves, env, pDriftCents, actualFreq;
        var tDepth, tRate, tremLfo, pWidth, panLfo, actualPan;

        rate = Lag.kr(msegRate.clip(0.05, 10.0), 0.15);
        levels = [0.0, 0.85, 0.35, 0.95, 0.20, 0.75, 0.0];
        times  = [0.8, 1.4, 0.9, 1.8, 1.1, rlsTime.clip(0.2, 8.0)] * (1.0 / rate);
        curves = [2, -2, 2, -2, 1, -4];
        env = EnvGen.kr(Env(levels, times, curves, releaseNode: 5, loopNode: 1), gate: gate, doneAction: 0);
        Out.kr(envBus, env);

        pDriftCents = Lag.kr(pitchDrift.clip(0.0, 50.0), 0.15);
        actualFreq = Lag.kr(targetFreq.clip(16.0, 12000.0), 0.06) * (2 ** (LFNoise2.kr(0.6).bipolar(pDriftCents / 1200.0)));

        // Linear full-range Tremolo AM: tDepth=0 -> 1.0, tDepth=1 -> 0.0..1.0 at tRate Hz
        tDepth = Lag.kr(tremDepth.clip(0.0, 1.0), 0.08);
        tRate = Lag.kr(tremRate.clip(0.1, 24.0), 0.08);
        tremLfo = 1.0 - (tDepth * (0.5 - (0.5 * SinOsc.kr(tRate))));

        // Dynamic Stereo Orbital Panning
        pWidth = Lag.kr(panWidth.clip(0.0, 1.0), 0.12);
        panLfo = SinOsc.kr(0.35 + (rate * 0.15), panPhaseOffset * 2 * pi).bipolar(pWidth * 0.85);
        actualPan = (Lag.kr(basePan.clip(-1.0, 1.0), 0.08) + panLfo).clip(-1.0, 1.0);

        [env, actualFreq, tremLfo, actualPan, Lag.kr(timbreDrift.clip(0.0, 1.0), 0.15)];
    };

    // Autonomous Stochastic Octave Crossfade Helper:
    // Each voice drifts very gradually and independently via LFDNoise3 across -1 Oct (-1), Root (0), +1 Oct (+1)
    ~buildOctaveXFade = { |sig, actualF, octMorph, octDepth, octRate, mx, my, tDrift|
        var drift = LFDNoise3.kr(Lag.kr(octRate.clip(0.005, 1.0), 0.20)) * Lag.kr(octDepth.clip(0.0, 1.0), 0.15) * 0.85;
        var oIdx = (Lag.kr(octMorph.clip(-1.0, 1.0), 0.15) + drift).clip(-1.0, 1.0) + 1.0;
        var fSub = (actualF * 0.5).clip(24.0, 4000.0);
        var fUp  = (actualF * 2.0).clip(40.0, 4200.0);
        var subTone = (SinOsc.ar(fSub) * 0.68) + (VarSaw.ar(fSub, 0, 0.25 + (mx * 0.30)) * 0.32);
        var upTone  = (SinOsc.ar(fUp) * 0.72) + (SinOsc.ar(fUp * 1.5) * (0.12 * my)) + (VarSaw.ar(fUp, 0, 0.30) * (0.16 * (mx + tDrift).clip(0, 1)));
        subTone = LPF.ar(subTone, (fSub * (3.5 + (my * 7.0))).clip(180, 5500));
        upTone  = LPF.ar(upTone, (fUp * (2.5 + (my * 4.5))).clip(400, 5200)) * 0.75;
        if(sig.isArray) {
            [
                SelectX.ar(oIdx, [subTone + (sig[0] * 0.12), sig[0], upTone + (sig[0] * 0.12)]),
                SelectX.ar(oIdx, [subTone + (sig[1] * 0.12), sig[1], upTone + (sig[1] * 0.12)])
            ]
        } {
            SelectX.ar(oIdx, [subTone + (sig * 0.12), sig, upTone + (sig * 0.12)])
        };
    };

    // ----------------------------------------------------
    // VOICE 1: Harmonic Presence Bass (Punch & Tape Saturation)
    // ----------------------------------------------------
    SynthDef(\xen_Voice1_Sub, {
        arg outBus, xmodOut, envBus,
            freq=38, gate=0, vol=0.28, pan= -0.75,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v1Drive=0.30, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, drv, pDev, pureBass, coreSaw, gendy, rawBass, punch, satBass, folded, toneF, sig;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 3.0, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.0, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);
        drv = Lag.kr(v1Drive.clip(0, 1), 0.08);
        pDev = (Lag.kr(pitchDrift.clip(0, 50), 0.1) / 1200.0).max(0.0005);

        // X=0: Pure harmonic presence bass | X=1 & tDrift=1: Gritty GENDYN & Sawtooth growl
        pureBass = (SinOsc.ar(actualF) * 0.75) + (SinOsc.ar(actualF * 2.0) * 0.25);
        coreSaw = VarSaw.ar(actualF, 0, 0.10 + (mx * 0.45) + (tDrift * 0.35)) * 0.55;
        gendy = Gendy1.ar(2, 1, 0.2 + (tDrift * 0.6), 0.2 + (tDrift * 0.6), actualF * (1.0 - pDev), actualF * (1.0 + pDev), 0.03 + (tDrift * 0.40), 0.03 + (tDrift * 0.40), 12) * (0.15 + (mx * 0.55) + (tDrift * 0.55));
        rawBass = SelectX.ar((mx * 0.60 + (tDrift * 0.55)).clip(0, 1), [pureBass, coreSaw + gendy]);

    // Presence bass: audible fundamental + rich VarSaw core + Xenakis GENDYN
        punch = MidEQ.ar(rawBass, (actualF * 7.5).clip(300, 2400), 0.60, 2.0 + (drv * 16.0) + (tDrift * 3.0));
        satBass = (punch * (1.0 + (drv * 6.5) + (mx * 3.0) + (tDrift * 3.0))).tanh;
        folded = (satBass * (1.0 + (drv * 2.5) + (tDrift * 1.2))).fold2(0.80) * 1.15;
        satBass = SelectX.ar((drv * 0.90 + (tDrift * 0.25)).clip(0, 1), [rawBass, folded]);

        toneF = (actualF * (2.2 + (mx * 8.0) + (my * 12.0) + (drv * 12.0) + (tDrift * 4.0))).clip(90, 9000);
        sig = LPF.ar(satBass, toneF);
        sig = ~buildOctaveXFade.value(sig, actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sig = LPF.ar(sig, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));

        sig = LeakDC.ar(Sanitize.ar(sig)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(xmodOut, sig * 0.65);
        Out.ar(outBus, Pan2.ar(sig, actualPan));
    }).add;

    // ----------------------------------------------------
    // VOICE 2: Microtonal Cauchy Swarm (Glittering Sparkle Exciter)
    // ----------------------------------------------------
    SynthDef(\xen_Voice2_Cluster, {
        arg outBus, envBus,
            freq=110, gate=0, vol=0.22, pan= -0.45,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v2Sparkle=0.30, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, spk, beatDev, fL, fR, pureL, pureR, gendyL, gendyR, swarmL, swarmR, sparklesL, sparklesR, combSparkles, sigL, sigR;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 2.2, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.33, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);
        spk = Lag.kr(v2Sparkle.clip(0, 1), 0.08);

        beatDev = 2 ** (Lag.kr(pitchDrift.clip(0, 50), 0.1).linlin(0, 50, 0.05, 18.0) / 1200.0);
        fL = actualF * beatDev;
        fR = actualF / beatDev;

        pureL = SinOsc.ar([fL, fL * 1.5, fL * 2.0], 0, [0.72, 0.20 * my, 0.14 * my]).sum;
        pureR = SinOsc.ar([fR, fR * 1.5, fR * 2.0], 0, [0.72, 0.20 * my, 0.14 * my]).sum;

        gendyL = Gendy1.ar(1, 1, 0.25 + (tDrift * 0.5), 0.35 + (tDrift * 0.5), fL * (1.0 - (0.001 + (tDrift * 0.010))), fL * (1.0 + (0.001 + (tDrift * 0.010))), 0.05 + (tDrift * 0.40) + (mx * 0.25), 0.05 + (tDrift * 0.40), 16);
        gendyR = Gendy1.ar(1, 1, 0.35 + (tDrift * 0.5), 0.25 + (tDrift * 0.5), fR * (1.0 - (0.001 + (tDrift * 0.010))), fR * (1.0 + (0.001 + (tDrift * 0.010))), 0.05 + (tDrift * 0.40) + (mx * 0.25), 0.05 + (tDrift * 0.40), 16);

        swarmL = LPF.ar(SelectX.ar((mx * 0.55 + (tDrift * 0.45)).clip(0, 1), [pureL, (pureL * 0.40) + (gendyL * 0.60)]), (actualF * (1.8 + (mx * 5.0) + (my * 10.0) + (tDrift * 5.0))).clip(150, 7500));
        swarmR = LPF.ar(SelectX.ar((mx * 0.55 + (tDrift * 0.45)).clip(0, 1), [pureR, (pureR * 0.40) + (gendyR * 0.60)]), (actualF * (1.8 + (mx * 5.0) + (my * 10.0) + (tDrift * 5.0))).clip(150, 7500));

        // Specific FX: Controlled Warm Sparkle Resonators & Comb Diffuser (tamed ceiling to prevent stridency)
        sparklesL = Ringz.ar(gendyL + Dust2.ar(10 + (spk * 35) * 0.25), ([fL * 4.0, fL * 6.0, fL * 8.0]).clip(1600, 6200), 0.045).sum * 0.14;
        sparklesR = Ringz.ar(gendyR + Dust2.ar(10 + (spk * 35) * 0.25), ([fR * 4.0, fR * 6.0, fR * 8.0]).clip(1600, 6200), 0.045).sum * 0.14;
        combSparkles = LPF.ar(HPF.ar(CombC.ar([sparklesL, sparklesR], 0.05, [0.011, 0.016], 0.22 + (spk * 0.40)), 2000), 6200).tanh;

        sigL = (swarmL * 0.72) + (combSparkles[0] * spk * (0.28 + (my * 0.80)));
        sigR = (swarmR * 0.72) + (combSparkles[1] * spk * (0.28 + (my * 0.80)));
        #sigL, sigR = ~buildOctaveXFade.value([sigL, sigR], actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sigL = HPF.ar(sigL, 75);
        sigR = HPF.ar(sigR, 75);
        sigL = LPF.ar(sigL, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));
        sigR = LPF.ar(sigR, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));

        sigL = LeakDC.ar(Sanitize.ar(sigL)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        sigR = LeakDC.ar(Sanitize.ar(sigR)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(outBus, Balance2.ar(sigL, sigR, actualPan));
    }).add;

    // ----------------------------------------------------
    // VOICE 3: Lyra Cross-Mod Wavefolder (Manageable BPF)
    // ----------------------------------------------------
    SynthDef(\xen_Voice3_Xmod, {
        arg outBus, xmodIn, envBus,
            freq=180, gate=0, vol=0.20, pan= -0.15,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v3BpfFreq=1200.0, v3BpfRq=0.35, v3BpfMix=0.80, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, xIn, selfMod, modF, carrier, gendy, foldGain, foldSig, bpfF, bpfQ, bpfSig, sig;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 2.5, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.66, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);

        xIn = Sanitize.ar(InFeedback.ar(xmodIn, 1));
        selfMod = SinOsc.ar(actualF * 2.0) * (0.10 + (tDrift * 0.65) + (mx * 0.45));
        modF = actualF * (1.0 + ((xIn + selfMod) * (0.10 + (tDrift * 0.75) + (mx * 0.55))));

        carrier = (SinOsc.ar(modF) * 0.60) + (VarSaw.ar(modF * 1.5, 0, 0.2) * (0.15 + (mx * 0.35) + (tDrift * 0.35)));
        gendy = Gendy1.ar(2, 2, 0.3 + (tDrift * 0.5), 0.3 + (tDrift * 0.5), modF * 0.992, modF * 1.008, 0.06 + (tDrift * 0.4) + (mx * 0.35), 0.06 + (tDrift * 0.35), 16);
        foldGain = 1.0 + (mx * 4.5) + (tDrift * 4.0);
        foldSig = Fold.ar((carrier + (gendy * (0.15 + (mx * 0.65) + (tDrift * 0.55)))) * foldGain, -0.70, 0.70);

        // Specific FX: Manageable Band-Pass Filter (Formant Resonance, soft-limited to avoid piercing whistle)
        bpfF = Lag.kr((v3BpfFreq.clip(80, 12000) * (2 ** ((my - 0.5) * 2.0))).clip(80, 10000), 0.08);
        bpfQ = Lag.kr(v3BpfRq.clip(0.08, 1.0), 0.08);
        bpfSig = (BPF.ar(foldSig, bpfF, bpfQ) * (1.25 / bpfQ.sqrt)).tanh;
        bpfSig = LPF.ar(bpfSig, 7800);

        sig = SelectX.ar(Lag.kr(v3BpfMix.clip(0.0, 1.0), 0.08), [LPF.ar(foldSig + (SinOsc.ar(actualF) * 0.25), (actualF * (2.8 + (mx * 5.0) + (my * 10.0))).clip(250, 8500)) * 0.85, bpfSig]);
        sig = ~buildOctaveXFade.value(sig, actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sig = LPF.ar(sig, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));
        sig = LeakDC.ar(Sanitize.ar(sig)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(outBus, Pan2.ar(sig, actualPan));
    }).add;

    // ----------------------------------------------------
    // VOICE 4: Stochastic Poisson Cloud (High-Register Shimmer)
    // ----------------------------------------------------
    SynthDef(\xen_Voice4_Dust, {
        arg outBus, envBus,
            freq=260, gate=0, vol=0.18, pan=0.15,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v4Shimmer=0.35, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, shm, dustRate, dustRaw, dustSmooth, ring, diff, air, pitchedBody, shimmerPitch1, shimmerPitch2, shimmerHarm, highAir, sigL, sigR;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 1.8, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.50, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);
        shm = Lag.kr(v4Shimmer.clip(0, 1), 0.08);

        dustRate = 3.0 + (tDrift * 45.0) + (mx * 45.0);
        dustRaw = Dust.ar(dustRate);
        dustSmooth = Decay2.ar(dustRaw, 0.004, 0.032);
        dustSmooth = LPF.ar(dustSmooth, (actualF * (2.0 + (my * 10.0) + (tDrift * 5.0))).clip(250, 10000));

        ring = Ringz.ar(
            dustSmooth,
            [actualF, actualF * 2.0, actualF * 3.0],
            [0.35, 0.25, 0.18] * (0.7 + (tDrift * 0.8))
        ).sum * 0.24;

        diff = AllpassC.ar(ring, 0.05, [0.017, 0.026], 0.25 + (tDrift * 0.25));
        diff = AllpassC.ar(diff, 0.08, [0.034, 0.047], 0.20 + (tDrift * 0.20));
        diff = FreeVerb2.ar(diff[0], diff[1], mix: 0.20, room: 0.48, damp: 0.65);

        air = BPF.ar(
            Gendy1.ar(3, 2, 0.4, 0.5, actualF * 0.995, actualF * 1.005, 0.03 + (tDrift * 0.30) + (mx * 0.25), 0.03 + (tDrift * 0.30), 14),
            (actualF * (2.0 + (tDrift * 1.5))).clip(200, 5500),
            0.35
        ) * (0.08 + (mx * 0.20) + (tDrift * 0.20));

        // Clear pitched harmonic core so chord tones are immediately discernible
        pitchedBody = (SinOsc.ar(actualF) * 0.48) + (SinOsc.ar(actualF * 2.0) * (0.16 * my));

        // Specific FX: Controlled High-Register Shimmer (+12st stereo, capped below piercing ceiling)
        shimmerPitch1 = PitchShift.ar(diff[0] + (pitchedBody * 0.35), 0.12, 2.0, 0.015, 0.03);
        shimmerPitch2 = PitchShift.ar(diff[1] + (pitchedBody * 0.35), 0.15, 2.005, 0.020, 0.04);
        shimmerHarm = Ringz.ar(dustSmooth, ([actualF * 3.0, actualF * 4.0, actualF * 6.0]).clip(1200, 6200), 0.08).sum * 0.16;
        highAir = LPF.ar(HPF.ar([shimmerPitch1 + shimmerHarm, shimmerPitch2 + shimmerHarm], (actualF * 2.5).clip(1000, 4200)), 6500).tanh * shm * (0.40 + (my * 0.95));

        sigL = LPF.ar(pitchedBody + (ring * 0.35) + (diff[0] * 0.45) + air, (actualF * (2.0 + (my * 8.0) + (tDrift * 3.5))).clip(300, 7200)) + highAir[0];
        sigR = LPF.ar(pitchedBody + (ring * 0.35) + (diff[1] * 0.45) + air, (actualF * (2.0 + (my * 8.0) + (tDrift * 3.5))).clip(300, 7200)) + highAir[1];
        #sigL, sigR = ~buildOctaveXFade.value([sigL, sigR], actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sigL = LPF.ar(sigL, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));
        sigR = LPF.ar(sigR, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));

        sigL = LeakDC.ar(Sanitize.ar(sigL)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        sigR = LeakDC.ar(Sanitize.ar(sigR)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(outBus, Balance2.ar(sigL, sigR, actualPan));
    }).add;

    // ----------------------------------------------------
    // VOICE 5: Micro-Glissando Sieve Ribbon (Dedicated Sieve Distortion)
    // ----------------------------------------------------
    SynthDef(\xen_Voice5_Gliss, {
        arg outBus, envBus,
            freq=350, gate=0, vol=0.20, pan=0.45,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v5Dist=0.28, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, dst, microVib, fVib, pureRibbon, gendy, cleanRes, distDrive, shaped, sieveHarm, distSig, sig;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 2.2, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.85, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);
        dst = Lag.kr(v5Dist.clip(0, 1), 0.08);

        microVib = LFNoise2.kr(0.8 + (tDrift * 3.5) + (my * 2.5)).bipolar(Lag.kr(pitchDrift.clip(0, 50), 0.1) / 1200.0);
        fVib = actualF * (2 ** microVib);

        // Silky harmonic sieve ribbon core (clear fundamental pitch presence)
        pureRibbon = SinOsc.ar([fVib, fVib * 2.0, fVib * 3.0], 0, [0.75, 0.18 * my, 0.07 * my]).sum;
        gendy = Gendy1.ar(1, 5, 0.35, 0.55, fVib * 0.996, fVib * 1.004, 0.05 + (tDrift * 0.35) + (mx * 0.30), 0.05 + (tDrift * 0.35), 14);
        cleanRes = (pureRibbon * (1.0 - (mx * 0.35))) + (Resonz.ar(gendy, fVib * (1.0 + (tDrift * 1.2)), 0.18 + (tDrift * 0.30)) * (0.30 + (mx * 0.85) + (tDrift * 0.65)));

        // Specific FX: Dedicated Xenakis Sieve Waveshaper & Warm Distortion (tamed high ceiling)
        distDrive = 1.0 + (dst * 10.0) + (mx * 3.5) + (tDrift * 2.5);
        shaped = cleanRes * distDrive;
        sieveHarm = SinOsc.ar((fVib * 3.0).clip(80, 5200), shaped * 2.0) * 0.32 * dst * (0.50 + (my * 0.55));
        distSig = (shaped.tanh * 0.72) + (shaped.fold2(0.45) * 0.65) + sieveHarm;
        distSig = LPF.ar(distSig, (fVib * (3.0 + (my * 10.0) + (dst * 6.0) + (tDrift * 4.5))).clip(450, 7200)) * 1.15;

        sig = SelectX.ar(dst, [LPF.ar(cleanRes, (fVib * (2.0 + (mx * 4.0) + (my * 7.0) + (tDrift * 3.5))).clip(300, 6800)), distSig]);
        sig = ~buildOctaveXFade.value(sig, actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sig = LPF.ar(sig, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));
        sig = LeakDC.ar(Sanitize.ar(sig)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(outBus, Pan2.ar(sig, actualPan));
    }).add;

    // ----------------------------------------------------
    // VOICE 6: Apotheosis Shimmer Cloud (Harmonic Chord Cluster)
    // ----------------------------------------------------
    SynthDef(\xen_Voice6_Apotheosis, {
        arg outBus, envBus,
            freq=580, gate=0, vol=0.26, pan=0.60,
            timbreDrift=0.35, pitchDrift=12.0, tremDepth=0, tremRate=3.5, panWidth=0.4, msegRate=1.0,
            morphX=0.5, morphY=0.5, v6Spread=0.35, vLpf=20000.0, octMorph=0.0, octDepth=0.30, octRate=0.04;
        var env, actualF, tremLfo, actualPan, tDrift;
        var mx, my, spr, detune, chordRatios, cF, pureClusterL, pureClusterR, g1, g2, g3, g4, gendyL, gendyR;
        var shimmerL, shimmerR, sigL, sigR, lpfFreq, hpfFreq;

        #env, actualF, tremLfo, actualPan, tDrift = ~buildSharedDSP.value(
            freq, gate, msegRate, 1.8, envBus, pitchDrift, timbreDrift, tremDepth, tremRate, pan, panWidth, 0.15, morphX, morphY
        );

        mx = Lag.kr(morphX.clip(0, 1), 0.08);
        my = Lag.kr(morphY.clip(0, 1), 0.08);
        spr = Lag.kr(v6Spread.clip(0, 1), 0.08);

        // Harmonic Cluster anchored cleanly on actualF (Root + Octave dominant; upper cluster scales with spread)
        detune = (spr * 0.022) + (mx * 0.012) + (tDrift * 0.010);
        chordRatios = [1.0, 1.4983 * (1.0 + detune), 2.0 * (1.0 - (detune * 0.3)), 2.245 * (1.0 + detune), 2.996 * (1.0 - detune), 3.0 * (1.0 + detune)];
        cF = (actualF * chordRatios).clip(40, 5500);

        // Radiant harmonic voice with strong root fundamental and controlled spread overtones
        pureClusterL = (SinOsc.ar(cF[0]) * 0.72) +
                       (SinOsc.ar(cF[2]) * (0.28 + (spr * 0.14))) +
                       (SinOsc.ar(cF[1] * (1.0 + (detune * 0.5))) * (0.14 + (spr * 0.30))) +
                       (SinOsc.ar(cF[3] * (1.0 + detune)) * (0.08 + (spr * 0.24))) +
                       (SinOsc.ar(cF[5] * (1.0 + (detune * 1.2))) * (0.06 + (spr * 0.22)));

        pureClusterR = (SinOsc.ar(cF[0] * 1.002) * 0.72) +
                       (SinOsc.ar(cF[2] * 0.998) * (0.28 + (spr * 0.14))) +
                       (SinOsc.ar(cF[1] * 1.003) * (0.14 + (spr * 0.30))) +
                       (SinOsc.ar(cF[4] * 0.997) * (0.08 + (spr * 0.24))) +
                       (SinOsc.ar(cF[5] * 1.004) * (0.06 + (spr * 0.22)));

        // Controlled Xenakis GENDYN textures
        g1 = Gendy1.ar(3, 2, 0.4, 0.5, cF[0] * 0.996, cF[0] * 1.004, 0.16 + (tDrift * 0.30) + (mx * 0.25), 0.16 + (tDrift * 0.30), 14) * 0.50;
        g2 = Gendy1.ar(3, 2, 0.4, 0.5, cF[1] * 0.996, cF[1] * 1.004, 0.12 + (tDrift * 0.25), 0.12, 14) * (0.18 + (spr * 0.32));
        g3 = Gendy1.ar(3, 2, 0.4, 0.5, cF[2] * 0.996, cF[2] * 1.004, 0.16 + (tDrift * 0.30) + (mx * 0.25), 0.16 + (tDrift * 0.30), 14) * 0.42;
        g4 = Gendy1.ar(3, 2, 0.4, 0.5, cF[4] * 0.996, cF[4] * 1.004, 0.12 + (tDrift * 0.25), 0.12, 14) * (0.15 + (spr * 0.28));

        gendyL = (g1 * 0.50) + (g2 * 0.30) + (g4 * 0.20);
        gendyR = (g1 * 0.50) + (g3 * 0.30) + (g4 * 0.20);

        sigL = SelectX.ar((mx * 0.55 + (tDrift * 0.40)).clip(0, 1), [pureClusterL, (pureClusterL * 0.35) + (gendyL * 0.65)]);
        sigR = SelectX.ar((mx * 0.55 + (tDrift * 0.40)).clip(0, 1), [pureClusterR, (pureClusterR * 0.35) + (gendyR * 0.65)]);

        // Warm +1 Octave Shimmer Engine (capped to avoid +4-octave piercing squeals)
        shimmerL = LPF.ar(PitchShift.ar(sigL, 0.14, 2.0, 0.02, 0.04), 6200) * (0.22 + (spr * 0.45)) * (0.40 + (my * 0.70));
        shimmerR = LPF.ar(PitchShift.ar(sigR, 0.18, 2.008, 0.03, 0.05), 6200) * (0.20 + (spr * 0.45)) * (0.40 + (my * 0.70));

        sigL = sigL + shimmerL;
        sigR = sigR + shimmerR;

        // Clean sub-rumble filter that NEVER cuts off the fundamental
        hpfFreq = (actualF * 0.45).clip(30, 250);
        sigL = HPF.ar(sigL, hpfFreq);
        sigR = HPF.ar(sigR, hpfFreq);

        // Warm open low-pass filter with anti-stridency ceiling (7.8 kHz max)
        lpfFreq = (2400 + (actualF * 3.5) + (my * 4200) + (spr * 3200) + (mx * 2000)).clip(1200, 7800);
        sigL = LPF.ar(sigL, lpfFreq);
        sigR = LPF.ar(sigR, lpfFreq);

        // Soft analog saturation to prevent harsh clipping and ensure warm, full body
        sigL = (sigL * (1.0 + (spr * 0.55))).tanh;
        sigR = (sigR * (1.0 + (spr * 0.55))).tanh;
        #sigL, sigR = ~buildOctaveXFade.value([sigL, sigR], actualF, octMorph, octDepth, octRate, mx, my, tDrift);
        sigL = LPF.ar(sigL, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));
        sigR = LPF.ar(sigR, Lag.kr(vLpf.clip(60.0, 20000.0), 0.08));

        sigL = LeakDC.ar(Sanitize.ar(sigL)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        sigR = LeakDC.ar(Sanitize.ar(sigR)) * env * tremLfo * Lag.kr(vol.clip(0, 1), 0.08);
        Out.ar(outBus, Balance2.ar(sigL, sigR, actualPan));
    }).add;

    // ----------------------------------------------------
    // MODULATION MATRIX ENGINE (Control Rate DSP)
    // ----------------------------------------------------
    SynthDef(\xen_ModMatrix, {
        arg outTimbreBus, outPitchBus, outTremRateBus, outTremDepthBus,
            outPanWidthBus, outLpfBus, outDelMixBus, outVerbMixBus,
            outLfoVisBus, outMsegVisBus,
            baseTimbre=0.25, basePitch=4.0, baseTremRate=3.5, baseTremDepth=0.0,
            basePanWidth=0.40, baseLpf=16000, baseDelMix=0.16, baseVerbMix=0.18,
            morphX=0.5, morphY=0.5,
            lfoWave=0, lfoFreq=0.5, lfoSmooth=0.35,
            msegBuf=0, msegRate=0.25,
            mod_lfo_timbre=0, mod_mseg_timbre=0, mod_x_timbre=0, mod_y_timbre=0,
            mod_lfo_pitch=0, mod_mseg_pitch=0, mod_x_pitch=0, mod_y_pitch=0,
            mod_lfo_tremRate=0, mod_mseg_tremRate=0, mod_x_tremRate=0, mod_y_tremRate=0,
            mod_lfo_tremDepth=0, mod_mseg_tremDepth=0, mod_x_tremDepth=0, mod_y_tremDepth=0,
            mod_lfo_panWidth=0, mod_mseg_panWidth=0, mod_x_panWidth=0, mod_y_panWidth=0,
            mod_lfo_lpf=0, mod_mseg_lpf=0, mod_x_lpf=0, mod_y_lpf=0,
            mod_lfo_delMix=0, mod_mseg_delMix=0, mod_x_delMix=0, mod_y_delMix=0,
            mod_lfo_verbMix=0, mod_mseg_verbMix=0, mod_x_verbMix=0, mod_y_verbMix=0;

        var lfoSine, lfoSquare, lfoRandomStep, lfoRandomSmooth, lfoRandomSig, lfoSig;
        var msegPhase, msegSig;
        var modTimbre, modPitch, modTremRate, modTremDepth, modPanWidth, modLpf, modDelMix, modVerbMix;

        // 1. LFO Source Generation (Sine, Square, Stepped-to-Smooth Random)
        lfoSine = SinOsc.kr(lfoFreq);
        lfoSquare = LFPulse.kr(lfoFreq, 0, 0.5).linlin(0, 1, -1.0, 1.0);
        lfoRandomStep = LFNoise0.kr(lfoFreq);
        lfoRandomSmooth = LFNoise2.kr(lfoFreq);
        lfoRandomSig = SelectX.kr(lfoSmooth.clip(0.0, 1.0), [lfoRandomStep, lfoRandomSmooth]);
        lfoSig = Select.kr(lfoWave.clip(0, 2), [lfoSine, lfoSquare, lfoRandomSig]);
        Out.kr(outLfoVisBus, lfoSig);

        // 2. MSEG Wavetable Source Generation
        msegPhase = Phasor.ar(0, (msegRate.clip(0.01, 20.0) / SampleRate.ir), 0.0, 1.0);
        msegSig = BufRd.ar(1, msegBuf, msegPhase * 1024.0, loop: 1, interpolation: 2);
        msegSig = A2K.kr(msegSig).clip(0.0, 1.0);
        Out.kr(outMsegVisBus, msegSig);

        // 3. Modulation Matrix Summation
        modTimbre = (lfoSig * mod_lfo_timbre) + ((msegSig - 0.5) * 2.0 * mod_mseg_timbre) + ((morphX - 0.5) * 2.0 * mod_x_timbre) + ((morphY - 0.5) * 2.0 * mod_y_timbre);
        modPitch  = (lfoSig * mod_lfo_pitch)  + ((msegSig - 0.5) * 2.0 * mod_mseg_pitch)  + ((morphX - 0.5) * 2.0 * mod_x_pitch)  + ((morphY - 0.5) * 2.0 * mod_y_pitch);
        modTremRate = (lfoSig * mod_lfo_tremRate) + ((msegSig - 0.5) * 2.0 * mod_mseg_tremRate) + ((morphX - 0.5) * 2.0 * mod_x_tremRate) + ((morphY - 0.5) * 2.0 * mod_y_tremRate);
        modTremDepth= (lfoSig * mod_lfo_tremDepth)+ ((msegSig - 0.5) * 2.0 * mod_mseg_tremDepth)+ ((morphX - 0.5) * 2.0 * mod_x_tremDepth)+ ((morphY - 0.5) * 2.0 * mod_y_tremDepth);
        modPanWidth = (lfoSig * mod_lfo_panWidth) + ((msegSig - 0.5) * 2.0 * mod_mseg_panWidth) + ((morphX - 0.5) * 2.0 * mod_x_panWidth) + ((morphY - 0.5) * 2.0 * mod_y_panWidth);
        modLpf   = (lfoSig * mod_lfo_lpf)   + ((msegSig - 0.5) * 2.0 * mod_mseg_lpf)   + ((morphX - 0.5) * 2.0 * mod_x_lpf)   + ((morphY - 0.5) * 2.0 * mod_y_lpf);
        modDelMix= (lfoSig * mod_lfo_delMix)+ ((msegSig - 0.5) * 2.0 * mod_mseg_delMix)+ ((morphX - 0.5) * 2.0 * mod_x_delMix)+ ((morphY - 0.5) * 2.0 * mod_y_delMix);
        modVerbMix=(lfoSig * mod_lfo_verbMix)+ ((msegSig - 0.5) * 2.0 * mod_mseg_verbMix)+ ((morphX - 0.5) * 2.0 * mod_x_verbMix)+ ((morphY - 0.5) * 2.0 * mod_y_verbMix);

        // 4. Output Modulated Bounded Control Signals
        Out.kr(outTimbreBus,   (baseTimbre + (modTimbre * 0.85)).clip(0.0, 1.0));
        Out.kr(outPitchBus,    (basePitch + (modPitch * 35.0)).clip(0.0, 50.0));
        Out.kr(outTremRateBus, (baseTremRate * (2 ** (modTremRate * 2.5))).clip(0.1, 24.0));
        Out.kr(outTremDepthBus,(baseTremDepth + (modTremDepth * 0.85)).clip(0.0, 1.0));
        Out.kr(outPanWidthBus, (basePanWidth + (modPanWidth * 0.85)).clip(0.0, 1.0));
        Out.kr(outLpfBus,      (baseLpf * (2 ** (modLpf * 3.5))).clip(200, 20000));
        Out.kr(outDelMixBus,   (baseDelMix + (modDelMix * 0.85)).clip(0.0, 1.0));
        Out.kr(outVerbMixBus,  (baseVerbMix + (modVerbMix * 0.85)).clip(0.0, 1.0));
    }).add;


    // ----------------------------------------------------
    // INSTANTIATE SYNTHESIZERS
    // ----------------------------------------------------
    s.sync;
    ~modSynth = Synth.head(~modGroup, \xen_ModMatrix, [
        \outTimbreBus, ~buses[\timbreDrift],
        \outPitchBus, ~buses[\pitchDrift],
        \outTremRateBus, ~buses[\tremRate],
        \outTremDepthBus, ~buses[\tremDepth],
        \outPanWidthBus, ~buses[\panWidth],
        \outLpfBus, ~buses[\masterLpf],
        \outDelMixBus, ~buses[\delMix],
        \outVerbMixBus, ~buses[\verbMix],
        \outLfoVisBus, ~modVisualBuses[\lfo],
        \outMsegVisBus, ~modVisualBuses[\mseg],
        \baseTimbre, ~state[\timbreDrift],
        \basePitch, ~state[\pitchDrift],
        \baseTremRate, ~state[\tremRate],
        \baseTremDepth, ~state[\tremDepth],
        \basePanWidth, ~state[\panWidth],
        \baseLpf, ~state[\masterLpf],
        \baseDelMix, ~state[\delMix],
        \baseVerbMix, ~state[\verbMix],
        \morphX, ~state[\morphX],
        \morphY, ~state[\morphY],
        \lfoWave, ~modState[\lfoWave],
        \lfoFreq, ~modState[\lfoFreq],
        \lfoSmooth, ~modState[\lfoSmooth],
        \msegBuf, ~msegBuffer,
        \msegRate, ~modState[\msegRate],
        \mod_lfo_timbre, ~modState[\mod_lfo_timbre],
        \mod_mseg_timbre, ~modState[\mod_mseg_timbre],
        \mod_x_timbre, ~modState[\mod_x_timbre],
        \mod_y_timbre, ~modState[\mod_y_timbre],
        \mod_lfo_pitch, ~modState[\mod_lfo_pitch],
        \mod_mseg_pitch, ~modState[\mod_mseg_pitch],
        \mod_x_pitch, ~modState[\mod_x_pitch],
        \mod_y_pitch, ~modState[\mod_y_pitch],
        \mod_lfo_tremRate, ~modState[\mod_lfo_tremRate],
        \mod_mseg_tremRate, ~modState[\mod_mseg_tremRate],
        \mod_x_tremRate, ~modState[\mod_x_tremRate],
        \mod_y_tremRate, ~modState[\mod_y_tremRate],
        \mod_lfo_tremDepth, ~modState[\mod_lfo_tremDepth],
        \mod_mseg_tremDepth, ~modState[\mod_mseg_tremDepth],
        \mod_x_tremDepth, ~modState[\mod_x_tremDepth],
        \mod_y_tremDepth, ~modState[\mod_y_tremDepth],
        \mod_lfo_panWidth, ~modState[\mod_lfo_panWidth],
        \mod_mseg_panWidth, ~modState[\mod_mseg_panWidth],
        \mod_x_panWidth, ~modState[\mod_x_panWidth],
        \mod_y_panWidth, ~modState[\mod_y_panWidth],
        \mod_lfo_lpf, ~modState[\mod_lfo_lpf],
        \mod_mseg_lpf, ~modState[\mod_mseg_lpf],
        \mod_x_lpf, ~modState[\mod_x_lpf],
        \mod_y_lpf, ~modState[\mod_y_lpf],
        \mod_lfo_delMix, ~modState[\mod_lfo_delMix],
        \mod_mseg_delMix, ~modState[\mod_mseg_delMix],
        \mod_x_delMix, ~modState[\mod_x_delMix],
        \mod_y_delMix, ~modState[\mod_y_delMix],
        \mod_lfo_verbMix, ~modState[\mod_lfo_verbMix],
        \mod_mseg_verbMix, ~modState[\mod_mseg_verbMix],
        \mod_x_verbMix, ~modState[\mod_x_verbMix],
        \mod_y_verbMix, ~modState[\mod_y_verbMix]
    ]);

    ~fxDelay = Synth.tail(~fxGroup, \xen_StochDelay, [
        \inBus, ~voiceMixBus,
        \outBus, ~delaySendBus,
        \time, ~state[\delTime],
        \fb, ~state[\delFb],
        \mix, ~buses[\delMix].asMap
    ]);

    ~fxReverb = Synth.tail(~fxGroup, \xen_OrgReverb, [
        \inBus, ~delaySendBus,
        \outBus, ~masterBus,
        \decay, ~state[\verbDecay],
        \mix, ~buses[\verbMix].asMap
    ]);

    ~masterSynth = Synth.tail(~masterGroup, \xen_Master, [
        \inBus, ~masterBus,
        \out, 0,
        \lpf, ~buses[\masterLpf].asMap,
        \drive, ~state[\masterDrive],
        \vol, ~state[\masterVol]
    ]);

    ~voiceDefNames = [
        \xen_Voice1_Sub,
        \xen_Voice2_Cluster,
        \xen_Voice3_Xmod,
        \xen_Voice4_Dust,
        \xen_Voice5_Gliss,
        \xen_Voice6_Apotheosis
    ];

    ~voiceSynths = Array.fill(~numVoices, { |i|
        var args = [
            \outBus, ~voiceMixBus,
            \envBus, ~envLevelBuses[i],
            \freq, ~voiceBuses[i][\freq].asMap,
            \gate, ~voiceBuses[i][\gate].asMap,
            \vol, ~voiceBuses[i][\vol].asMap,
            \pan, ~voiceBuses[i][\pan].asMap,
            \timbreDrift, ~buses[\timbreDrift].asMap,
            \pitchDrift, ~buses[\pitchDrift].asMap,
            \tremDepth, ~buses[\tremDepth].asMap,
            \tremRate, ~buses[\tremRate].asMap,
            \panWidth, ~buses[\panWidth].asMap,
            \msegRate, ~voiceBuses[i][\msegRate].asMap,
            \vLpf, ~voiceBuses[i][\lpf].asMap,
            \octMorph, ~buses[\octMorph].asMap,
            \octDepth, ~buses[\octDepth].asMap,
            \octRate, ~buses[\octRate].asMap,
            \morphX, ~buses[\morphX].asMap,
            \morphY, ~buses[\morphY].asMap
        ];
        if(i == 0) { args = args ++ [\xmodOut, ~xmodBus, \v1Drive, ~voiceBuses[0][\v1Drive].asMap] };
        if(i == 1) { args = args ++ [\v2Sparkle, ~voiceBuses[1][\v2Sparkle].asMap] };
        if(i == 2) { args = args ++ [\xmodIn, ~xmodBus, \v3BpfFreq, ~voiceBuses[2][\v3BpfFreq].asMap, \v3BpfRq, ~voiceBuses[2][\v3BpfRq].asMap, \v3BpfMix, ~voiceBuses[2][\v3BpfMix].asMap] };
        if(i == 3) { args = args ++ [\v4Shimmer, ~voiceBuses[3][\v4Shimmer].asMap] };
        if(i == 4) { args = args ++ [\v5Dist, ~voiceBuses[4][\v5Dist].asMap] };
        if(i == 5) { args = args ++ [\v6Spread, ~voiceBuses[5][\v6Spread].asMap] };

        Synth.head(~voiceGroup, ~voiceDefNames[i], args);
    });

    // ==========================================
    // STOCHASTIC HELPERS & STATE EVALUATOR
    // ==========================================
    ~sampleExp = { |lambda|
        var u = rrand(0.0001, 0.9999);
        ((-1.0 * u.log) / lambda.max(0.001)).max(0.1);
    };

    ~setMorph2D = { |newX, newY, notifyMax=true|
        var x = newX.clip(0.0, 1.0);
        var y = newY.clip(0.0, 1.0);
        ~state[\morphX] = x;
        ~state[\morphY] = y;
        ~buses[\morphX].set(x);
        ~buses[\morphY].set(y);

        if(~modSynth.notNil) {
            ~modSynth.set(
                \morphX, x,
                \morphY, y
            );
        };

        ~numVoices.do { |i|
            var mRate = y.linexp(0, 1, 0.25, 4.0);
            ~voiceBuses[i][\msegRate].set(mRate);
        };

        if(notifyMax and: { ~maxAddr.notNil }) {
            ~maxAddr.sendMsg("/xenakis/state", x, y, ~state[\density], ~state[\timbreDrift], ~state[\pitchDrift], ~state[\conductor].asInteger, ~state[\wander].asInteger);
        };
    };

    ~setVoiceNote = { |idx, midinote|
        var p = midinote.clip(16.0, 120.0);
        ~voiceTargetPitches[idx] = p;
        ~voiceBuses[idx][\freq].set(p.midicps);
    };

    // ==========================================
    // STOCHASTIC VOICE LIFE-CYCLE CONDUCTOR (TASK)
    // ==========================================
    ~conductorTask = Task({
        var dt = 0.1;
        loop {
            if((~state[\conductor] > 0.5) and: { ~droneStarted }) {
                var p = ~state[\density].clip(0.05, 1.0);
                var meanDur = ~state[\fieldDur].max(0.5);
                var soundMean = (meanDur * (0.35 + (p * 0.95))).max(0.25);
                var restMean  = (meanDur * (1.45 - (p * 1.10))).max(0.25);
                var lambdaSound = 1.0 / soundMean;
                var lambdaRest  = 1.0 / restMean;
                var minS = (soundMean * 0.30).max(0.20);
                var maxS = (soundMean * 2.20).max(0.60);
                var minR = (restMean * 0.30).max(0.20);
                var maxR = (restMean * 2.20).max(0.60);

                ~numVoices.do { |i|
                    if(~voiceHasReceivedNote[i]) {
                        ~voiceTimers[i] = ~voiceTimers[i] - dt;

                        if(~voiceTimers[i] <= 0) {
                            if(~voiceLatched[i] == 0 and: { ~voiceOscHeld[i].isNil }) {
                                if(~voiceActive[i] == 1) {
                                    if(1.0.rand < (p * 0.5)) {
                                        // Sustain active state for another stochastic quantum
                                        ~voiceTimers[i] = ~sampleExp.value(lambdaSound).clip(minS, maxS);
                                    } {
                                        ~voiceActive[i] = 0;
                                        ~voiceBuses[i][\gate].set(0.0);
                                        ~voiceTimers[i] = ~sampleExp.value(lambdaRest).clip(minR, maxR);
                                    };
                                } {
                                    if(1.0.rand < p) {
                                        if(~polyMode == 0 and: { ~sustainedNotes.size > ~numVoices }) {
                                            var nextNote;
                                            ~sustainedNoteCursor = (~sustainedNoteCursor + 1) % ~sustainedNotes.size;
                                            nextNote = ~sustainedNotes[~sustainedNoteCursor];
                                            ~voiceOscHeld[i] = nextNote;
                                            ~setVoiceNote.value(i, nextNote);
                                        };
                                        ~voiceActive[i] = 1;
                                        ~voiceBuses[i][\gate].set(1.0);
                                        ~voiceTimers[i] = ~sampleExp.value(lambdaSound).clip(minS, maxS);
                                    } {
                                        ~voiceTimers[i] = ~sampleExp.value(lambdaRest).clip(minR, maxR);
                                    };
                                };
                            } {
                                ~voiceTimers[i] = meanDur.clip(1.0, 10.0);
                            };
                        };
                    };
                };
            };
            dt.wait;
        }
    }).play(SystemClock);

    // ==========================================
    // SUSTAINED NOTE POOL ROUND-ROBIN CYCLER (48+ NOTES, XENAKIS EXPONENTIAL TIMING)
    // ==========================================
    ~sustainedCycleTask = Task({
        loop {
            var p = ~state[\density].clip(0.05, 1.0);
            var meanStep = ((~state[\fieldDur].max(0.5) / ~numVoices) * (1.35 - (p * 0.65))).clip(0.18, 4.0);
            var minWait = (meanStep * 0.25).max(0.12);
            var maxWait = (meanStep * 2.80).max(0.45);
            var expWait = ~sampleExp.value(1.0 / meanStep).clip(minWait, maxWait);

            if(~droneStarted and: { ~polyMode == 0 } and: { ~sustainedNotes.size > ~numVoices }) {
                // Bernoulli gate keeps note rotations organic and non-metronomic
                if(1.0.rand < (0.45 + (p * 0.50))) {
                    var chosenV = nil;
                    var attempts = 0;
                    while({ chosenV.isNil and: { attempts < ~numVoices } }, {
                        var cand = ~rrVoicePtr % ~numVoices;
                        ~rrVoicePtr = ~rrVoicePtr + 1;
                        if(~voiceLatched[cand] == 0) { chosenV = cand };
                        attempts = attempts + 1;
                    });
                    if(chosenV.notNil) {
                        var nextNote;
                        ~sustainedNoteCursor = (~sustainedNoteCursor + 1) % ~sustainedNotes.size;
                        nextNote = ~sustainedNotes[~sustainedNoteCursor];
                        ~voiceHasReceivedNote[chosenV] = true;
                        ~voiceOscHeld[chosenV] = nextNote;
                        ~setVoiceNote.value(chosenV, nextNote);
                        if(~state[\conductor] <= 0.5) {
                            ~voiceActive[chosenV] = 1;
                            ~voiceBuses[chosenV][\gate].set(1.0);
                        };
                    };
                };
            };
            expWait.wait;
        }
    }).play(SystemClock);

    // ==========================================
    // AUTONOMOUS 2D BROWNIAN WANDER TASK
    // ==========================================
    ~wanderVx = 0.0;
    ~wanderVy = 0.0;
    ~wanderTrail = List.new;

    ~wanderTask = Task({
        var dt = 0.05;
        loop {
            if(~state[\wander] > 0.5) {
                var speed = ~state[\wanderSpeed];
                var curX = ~state[\morphX];
                var curY = ~state[\morphY];
                var noiseScale = 0.008 * speed;

                ~wanderVx = (~wanderVx * 0.94) + (noiseScale * (1.0.rand2));
                ~wanderVy = (~wanderVy * 0.94) + (noiseScale * (1.0.rand2));

                curX = curX + ~wanderVx;
                curY = curY + ~wanderVy;

                if(curX <= 0.01) { curX = 0.01; ~wanderVx = ~wanderVx.abs * 0.8 };
                if(curX >= 0.99) { curX = 0.99; ~wanderVx = ~wanderVx.abs.neg * 0.8 };
                if(curY <= 0.01) { curY = 0.01; ~wanderVy = ~wanderVy.abs * 0.8 };
                if(curY >= 0.99) { curY = 0.99; ~wanderVy = ~wanderVy.abs.neg * 0.8 };

                if(curX < 0.25) { ~wanderVx = ~wanderVx + (0.001 * speed) };
                if(curX > 0.75) { ~wanderVx = ~wanderVx - (0.001 * speed) };
                if(curY < 0.25) { ~wanderVy = ~wanderVy + (0.001 * speed) };
                if(curY > 0.75) { ~wanderVy = ~wanderVy - (0.001 * speed) };

                ~wanderTrail.add(Point(curX, curY));
                if(~wanderTrail.size > 35) { ~wanderTrail.removeAt(0) };

                ~setMorph2D.value(curX, curY, true);
            };
            dt.wait;
        }
    }).play(SystemClock);

    // ==========================================
    // BIDIRECTIONAL OSC TELEMETRY BROADCAST TO MAX 9 (20 FPS)
    // ==========================================
    ~oscTelemetryTask = Task({
        var dt = 0.05;
        loop {
            if(~maxAddr.notNil) {
                ~maxAddr.sendMsg(
                    "/xenakis/state",
                    ~state[\morphX],
                    ~state[\morphY],
                    ~state[\density],
                    ~state[\timbreDrift],
                    ~state[\pitchDrift],
                    ~state[\conductor].asInteger,
                    ~state[\wander].asInteger
                );

                ~numVoices.do { |i|
                    ~envLevelBuses[i].get({ |val|
                        ~voiceAmps[i] = val;
                        ~maxAddr.sendMsg(
                            ("/xenakis/voice/" ++ (i + 1) ++ "/status").asSymbol,
                            ~voiceActive[i].asInteger,
                            ~voiceLatched[i].asInteger,
                            val.clip(0, 1),
                            ~voiceTargetPitches[i].midicps
                        );
                    });
                };
            };
            dt.wait;
        }
    }).play(SystemClock);

    // ==========================================
    // STEP 2: BIDIRECTIONAL OSC RECEIVERS & OBSERVABILITY
    // ==========================================
    ~oscObservability = true;

    ~setOscObservability = { |enable|
        ~oscObservability = enable.asBoolean;
        if(~oscObservabilityBtn.notNil) {
            { ~oscObservabilityBtn.value = if(~oscObservability, 1, 0) }.defer;
        };
        if(~oscObservability) {
            "".postln;
            "=========================================================================".postln;
            ">>> [OSC OBSERVABILITY] ACTIVE: Logging incoming OSC messages to Post Window.".postln;
            ">>> Listening on UDP Port 57120. (Send /xenakis/ping to test handshake)".postln;
            "=========================================================================".postln;
        } {
            ">>> [OSC OBSERVABILITY] MUTED: Post Window OSC logging turned OFF.".postln;
        };
    };

    ~logOsc = { |msg, detail=""|
        if(~oscObservability) {
            var timeStr = Date.getDate.format("%H:%M:%S");
            var addr = msg[0].asString;
            var args = msg[1..];
            var line = ">>> [OSC IN " ++ timeStr ++ "] " ++ addr;
            if(args.size > 0) {
                line = line ++ " | args: " ++ args.asString;
            };
            if(detail.notEmpty) {
                line = line ++ " -> " ++ detail;
            };
            line.postln;
        };
    };

    // Diagnostic Handshake & Observability Remote Controls
    OSCdef(\xenOscPing, { |msg, time, addr|
        var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
        var senderIp = if(addr.notNil, { addr.ip }, { "127.0.0.1" });
        var replyAddr = NetAddr(senderIp, replyPort);
        var timeStr = Date.getDate.format("%H:%M:%S");

        (">>> [OSC PING " ++ timeStr ++ "] Connection verified from " ++ senderIp ++ ":" ++ (if(addr.notNil, { addr.port }, { "unknown" })) ++ " | Replying /xenakis/pong to port " ++ replyPort).postln;

        replyAddr.sendMsg('/xenakis/pong', 1, "PONG", timeStr);
    }, '/xenakis/ping');

    OSCdef(\xenOscObservability, { |msg|
        var val = if(msg[1].asFloat > 0.5, true, false);
        ~setOscObservability.value(val);
    }, '/xenakis/observability');

    OSCdef(\xenOscDebug, { |msg|
        var val = if(msg[1].asFloat > 0.5, true, false);
        ~setOscObservability.value(val);
    }, '/xenakis/debug');

    // 2D Stochastic Morph Pad Commands
    OSCdef(\xenOscXY, { |msg|
        var x = msg[1].asFloat.clip(0.0, 1.0);
        var y = msg[2].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Pad XY -> X=" ++ x.round(0.01) ++ ", Y=" ++ y.round(0.01));
        ~setMorph2D.value(x, y, true);
    }, '/xenakis/xy');

    OSCdef(\xenOscX, { |msg|
        var x = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Pad X -> " ++ x.round(0.01));
        ~setMorph2D.value(x, ~state[\morphY], true);
    }, '/xenakis/x');

    OSCdef(\xenOscY, { |msg|
        var y = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Pad Y -> " ++ y.round(0.01));
        ~setMorph2D.value(~state[\morphX], y, true);
    }, '/xenakis/y');

    // Timbre & Pitch Drift Calibration
    OSCdef(\xenOscTimbreDrift, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Timbre Drift=" ++ val.round(0.01));
        ~state[\timbreDrift] = val;
        if(~modSynth.notNil) { ~modSynth.set(\baseTimbre, val) };
    }, '/xenakis/timbre_drift');

    OSCdef(\xenOscTimbreAlias, { |msg| OSCdef(\xenOscTimbreDrift).func.value(msg) }, '/xenakis/timbre');

    OSCdef(\xenOscPitchDrift, { |msg|
        var cents = msg[1].asFloat.clip(0.0, 50.0);
        ~logOsc.value(msg, "Pitch Drift=" ++ cents.round(0.1) ++ " cents");
        ~state[\pitchDrift] = cents;
        if(~modSynth.notNil) { ~modSynth.set(\basePitch, cents) };
    }, '/xenakis/pitch_drift');

    // Rhythmic Tremolo AM & Panning
    OSCdef(\xenOscTremDepth, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Tremolo Depth=" ++ val.round(0.01));
        ~state[\tremDepth] = val;
        if(~modSynth.notNil) { ~modSynth.set(\baseTremDepth, val) };
    }, '/xenakis/tremolo/depth');

    OSCdef(\xenOscTremRate, { |msg|
        var val = msg[1].asFloat.clip(0.1, 24.0);
        ~logOsc.value(msg, "Tremolo Rate=" ++ val.round(0.1) ++ " Hz");
        ~state[\tremRate] = val;
        if(~modSynth.notNil) { ~modSynth.set(\baseTremRate, val) };
    }, '/xenakis/tremolo/rate');

    OSCdef(\xenOscPanWidth, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Spatial Pan Width=" ++ val.round(0.01));
        ~state[\panWidth] = val;
        if(~modSynth.notNil) { ~modSynth.set(\basePanWidth, val) };
    }, '/xenakis/pan/width');

    // Macro Conductor & Brownian Wander
    OSCdef(\xenOscDensity, { |msg|
        var p = msg[1].asFloat.clip(0.05, 1.0);
        ~logOsc.value(msg, "Conductor Density=" ++ p.round(0.01));
        ~state[\density] = p;
        ~buses[\density].set(p);
    }, '/xenakis/density');

    OSCdef(\xenOscFieldDur, { |msg|
        var dur = msg[1].asFloat.clip(0.5, 120.0);
        ~logOsc.value(msg, "Conductor Field Duration=" ++ dur.round(0.1) ++ "s");
        ~state[\fieldDur] = dur;
        ~buses[\fieldDur].set(dur);
        ~numVoices.do { |i|
            if(~voiceTimers[i] > (dur * 1.5)) {
                ~voiceTimers[i] = rrand(dur * 0.25, dur * 1.2);
            };
        };
    }, '/xenakis/field_dur');

    OSCdef(\xenOscConductor, { |msg|
        var st = if(msg[1].asFloat > 0.5, 1, 0);
        ~logOsc.value(msg, "Conductor " ++ (if(st == 1, "ACTIVE", "STOPPED")));
        ~state[\conductor] = st;
        ~buses[\conductor].set(st);
    }, '/xenakis/conductor');

    OSCdef(\xenOscWander, { |msg|
        var st = if(msg[1].asFloat > 0.5, 1, 0);
        ~logOsc.value(msg, "Autonomous Wander " ++ (if(st == 1, "ON", "OFF")));
        ~state[\wander] = st;
        ~buses[\wander].set(st);
        if(st == 0) { ~wanderTrail.clear };
    }, '/xenakis/wander');

    OSCdef(\xenOscWanderSpeed, { |msg|
        var spd = msg[1].asFloat.clip(0.1, 5.0);
        ~logOsc.value(msg, "Wander Speed=" ++ spd.round(0.1));
        ~state[\wanderSpeed] = spd;
        ~buses[\wanderSpeed].set(spd);
    }, '/xenakis/wander/speed');

    // Polyphony Allocation Mode
    OSCdef(\xenOscPolyMode, { |msg|
        var mode = msg[1].asInteger.clip(0, 7);
        ~polyMode = mode;
        ~logOsc.value(msg, "Polyphony Mode set to " ++ mode);
        if(~polyModeMenu.notNil) { { ~polyModeMenu.value = mode }.defer };
    }, '/xenakis/poly/mode');

    // Clear All Solos
    OSCdef(\xenOscSoloClear, { |msg|
        ~clearAllSolos.value;
    }, '/xenakis/solo/clear');

    // Per-Voice Individual OSC Endpoints
    ~numVoices.do { |i|
        var vIdx = i + 1;
        var prefix = "/xenakis/voice/" ++ vIdx;

        OSCdef(( "xenOscNote" ++ vIdx ).asSymbol, { |msg|
            var note = ~parseNoteToMidi.value(msg[1]);
            var vel = if(msg.size > 2, { msg[2].asFloat }, { 100.0 });
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Note " ++ note.round(0.1) ++ " (" ++ note.midicps.round(0.1) ++ " Hz), Vel=" ++ vel.round(0.1));
            ~droneStarted = true;
            ~voiceHasReceivedNote[i] = true;
            ~voiceOscHeld[i] = if(vel > 0, { note }, { nil });
            ~setVoiceNote.value(i, note);
            if(vel > 0) {
                ~voiceActive[i] = 1;
                ~voiceBuses[i][\gate].set(1.0);
                ~voiceTimers[i] = ~sampleExp.value(0.06).clip(6.0, 45.0);
            } {
                if(~voiceLatched[i] == 0) {
                    ~voiceActive[i] = 0;
                    ~voiceBuses[i][\gate].set(0.0);
                };
            };
        }, (prefix ++ "/note").asSymbol);

        OSCdef(( "xenOscFreq" ++ vIdx ).asSymbol, { |msg|
            var hz = msg[1].asFloat.clip(16.0, 12000.0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Frequency=" ++ hz.round(0.1) ++ " Hz");
            ~droneStarted = true;
            ~voiceHasReceivedNote[i] = true;
            ~voiceTargetPitches[i] = hz.cpsmidi;
            ~voiceBuses[i][\freq].set(hz);
        }, (prefix ++ "/freq").asSymbol);

        OSCdef(( "xenOscGate" ++ vIdx ).asSymbol, { |msg|
            var gate = msg[1].asFloat.clip(0.0, 1.0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Gate=" ++ gate.round(0.01));
            if(gate > 0.5) {
                ~droneStarted = true;
                ~voiceHasReceivedNote[i] = true;
            };
            ~voiceActive[i] = gate.asInteger;
            ~voiceBuses[i][\gate].set(gate);
        }, (prefix ++ "/gate").asSymbol);

        OSCdef(( "xenOscLatch" ++ vIdx ).asSymbol, { |msg|
            var latched = if(msg[1].asFloat > 0.5, 1, 0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Latch=" ++ latched);
            ~voiceLatched[i] = latched;
            if(latched == 1) {
                ~droneStarted = true;
                ~voiceHasReceivedNote[i] = true;
                ~voiceActive[i] = 1;
                ~voiceBuses[i][\gate].set(1.0);
            };
        }, (prefix ++ "/latch").asSymbol);

        OSCdef(( "xenOscSolo" ++ vIdx ).asSymbol, { |msg|
            var st = if(msg[1].asFloat > 0.5, 1, 0);
            ~setVoiceSolo.value(i, st);
        }, (prefix ++ "/solo").asSymbol);

        OSCdef(( "xenOscPan" ++ vIdx ).asSymbol, { |msg|
            var p = msg[1].asFloat.clip(-1.0, 1.0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Pan=" ++ p.round(0.01));
            ~voicePans[i] = p;
            ~voiceBuses[i][\pan].set(p);
        }, (prefix ++ "/pan").asSymbol);

        OSCdef(( "xenOscRelease" ++ vIdx ).asSymbol, { |msg|
            var meanDur = ~state[\fieldDur].max(0.5);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Release / Rest");
            ~voiceLatched[i] = 0;
            ~voiceOscHeld[i] = nil;
            ~voiceActive[i] = 0;
            ~voiceBuses[i][\gate].set(0.0);
            ~voiceTimers[i] = ~sampleExp.value(1.0 / meanDur).clip((meanDur * 0.25).max(0.25), (meanDur * 2.5).max(2.0));
        }, (prefix ++ "/release").asSymbol);

        OSCdef(( "xenOscRetrig" ++ vIdx ).asSymbol, { |msg|
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Retrigger");
            ~droneStarted = true;
            ~voiceHasReceivedNote[i] = true;
            ~voiceActive[i] = 1;
            ~voiceBuses[i][\gate].set(0.0);
            AppClock.sched(0.04, { if(~droneStarted and: { ~voiceActive[i] == 1 }) { ~voiceBuses[i][\gate].set(1.0) }; nil });
        }, (prefix ++ "/retrigger").asSymbol);

        OSCdef(( "xenOscRetrigAlias" ++ vIdx ).asSymbol, { |msg|
            OSCdef(( "xenOscRetrig" ++ vIdx ).asSymbol).func.value(msg);
        }, (prefix ++ "/retrig").asSymbol);

        OSCdef(( "xenOscVol" ++ vIdx ).asSymbol, { |msg|
            var vol = msg[1].asFloat.clip(0.0, 1.0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " Vol=" ++ vol.round(0.01));
            ~voiceVols[i] = vol;
            ~updateVoiceVolumes.value;
        }, (prefix ++ "/vol").asSymbol);

        OSCdef(( "xenOscLpf" ++ vIdx ).asSymbol, { |msg|
            var lpf = msg[1].asFloat.clip(60.0, 20000.0);
            ~logOsc.value(msg, "Voice " ++ vIdx ++ " LPF=" ++ lpf.round(1) ++ " Hz");
            ~voiceLpfs[i] = lpf;
            ~voiceBuses[i][\lpf].set(lpf);
            if(~voiceLpfSliders.notNil and: { ~voiceLpfSliders[i].notNil }) {
                { ~voiceLpfSliders[i].value = lpf }.defer;
            };
        }, (prefix ++ "/lpf").asSymbol);
    };

    // Voice-Specific Effects OSC Endpoints
    OSCdef(\xenOscV1Drive, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V1 Tape Drive=" ++ val.round(0.01));
        ~voiceFxParams[\v1Drive] = val;
        ~voiceBuses[0][\v1Drive].set(val);
    }, '/xenakis/voice/1/drive');

    OSCdef(\xenOscV2Sparkle, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V2 Cauchy Sparkle=" ++ val.round(0.01));
        ~voiceFxParams[\v2Sparkle] = val;
        ~voiceBuses[1][\v2Sparkle].set(val);
    }, '/xenakis/voice/2/sparkle');

    OSCdef(\xenOscV3Bpf, { |msg|
        var freq = msg[1].asFloat.clip(80.0, 16000.0);
        var rq = if(msg.size > 2, { msg[2].asFloat.clip(0.05, 1.0) }, { ~voiceFxParams[\v3BpfRq] });
        ~logOsc.value(msg, "V3 Lyra BPF Freq=" ++ freq.round(1) ++ " Hz, RQ=" ++ rq.round(0.01));
        ~voiceFxParams[\v3BpfFreq] = freq;
        ~voiceFxParams[\v3BpfRq] = rq;
        ~voiceBuses[2][\v3BpfFreq].set(freq);
        ~voiceBuses[2][\v3BpfRq].set(rq);
    }, '/xenakis/voice/3/bpf');

    OSCdef(\xenOscV3BpfFreq, { |msg|
        var freq = msg[1].asFloat.clip(80.0, 16000.0);
        ~logOsc.value(msg, "V3 Lyra BPF Freq=" ++ freq.round(1) ++ " Hz");
        ~voiceFxParams[\v3BpfFreq] = freq;
        ~voiceBuses[2][\v3BpfFreq].set(freq);
    }, '/xenakis/voice/3/bpf_freq');

    OSCdef(\xenOscV3BpfRq, { |msg|
        var rq = msg[1].asFloat.clip(0.05, 1.0);
        ~logOsc.value(msg, "V3 Lyra BPF RQ=" ++ rq.round(0.01));
        ~voiceFxParams[\v3BpfRq] = rq;
        ~voiceBuses[2][\v3BpfRq].set(rq);
    }, '/xenakis/voice/3/bpf_rq');

    OSCdef(\xenOscV3BpfMix, { |msg|
        var mix = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V3 Lyra BPF Mix=" ++ mix.round(0.01));
        ~voiceFxParams[\v3BpfMix] = mix;
        ~voiceBuses[2][\v3BpfMix].set(mix);
    }, '/xenakis/voice/3/bpf_mix');

    OSCdef(\xenOscV4Shimmer, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V4 Poisson Shimmer=" ++ val.round(0.01));
        ~voiceFxParams[\v4Shimmer] = val;
        ~voiceBuses[3][\v4Shimmer].set(val);
    }, '/xenakis/voice/4/shimmer');

    OSCdef(\xenOscV5Dist, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V5 Sieve Distortion=" ++ val.round(0.01));
        ~voiceFxParams[\v5Dist] = val;
        ~voiceBuses[4][\v5Dist].set(val);
    }, '/xenakis/voice/5/dist');

    OSCdef(\xenOscV6Spread, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "V6 Apotheosis Spread=" ++ val.round(0.01));
        ~voiceFxParams[\v6Spread] = val;
        ~voiceBuses[5][\v6Spread].set(val);
    }, '/xenakis/voice/6/spread');

    // Polyphonic Global Note Handling for External Max / Sequencer / Python
    ~oscVoicePtr = 0;
    OSCdef(\xenOscPolyNote, { |msg|
        var note = ~parseNoteToMidi.value(msg[1]);
        var vel = if(msg.size > 2, { msg[2].asFloat }, { 100.0 });

        if(vel > 0) {
            // Note On: add to sustained pool (if not already present)
            ~droneStarted = true;
            if(~sustainedNotes.any({ |n| (n - note).abs < 0.0001 }).not) {
                ~sustainedNotes.add(note);
            };
            case
            { ~polyMode == 1 } {
                // UNISON ALL VOICES
                ~logOsc.value(msg, "Allocated ALL Voices (Unison Stack) -> Note " ++ note.round(0.01) ++ " (" ++ note.midicps.round(0.1) ++ " Hz), Vel=" ++ vel.round(0.1));
                ~numVoices.do { |i|
                    ~voiceHasReceivedNote[i] = true;
                    ~voiceOscHeld[i] = note;
                    ~setVoiceNote.value(i, note);
                    ~voiceActive[i] = 1;
                    ~voiceBuses[i][\gate].set(1.0);
                    ~voiceTimers[i] = ~sampleExp.value(0.06).clip(6.0, 45.0);
                };
            }
            { ~polyMode >= 2 } {
                // TARGET SPECIFIC VOICE (Mode 2 -> Voice 1, Mode 3 -> Voice 2, etc.)
                var targetV = (~polyMode - 2).clip(0, ~numVoices - 1);
                ~logOsc.value(msg, "Allocated Target Voice " ++ (targetV + 1) ++ " -> Note " ++ note.round(0.01) ++ " (" ++ note.midicps.round(0.1) ++ " Hz), Vel=" ++ vel.round(0.1));
                ~voiceHasReceivedNote[targetV] = true;
                ~voiceOscHeld[targetV] = note;
                ~setVoiceNote.value(targetV, note);
                ~voiceActive[targetV] = 1;
                ~voiceBuses[targetV][\gate].set(1.0);
                ~voiceTimers[targetV] = ~sampleExp.value(0.06).clip(6.0, 45.0);
            }
            {
                // DEFAULT: ROUND-ROBIN POLYPHONIC CHORD ALLOCATION (with 48+ Sustained Pool)
                var targetV = nil;
                ~numVoices.do { |i|
                    if(targetV.isNil and: { ~voiceActive[i] == 0 } and: { ~voiceLatched[i] == 0 }) {
                        targetV = i;
                    };
                };
                if(targetV.isNil) {
                    targetV = ~oscVoicePtr % ~numVoices;
                    ~oscVoicePtr = ~oscVoicePtr + 1;
                };

                ~logOsc.value(msg, "Allocated Voice " ++ (targetV + 1) ++ " -> Note " ++ note.round(0.01) ++ " (" ++ note.midicps.round(0.1) ++ " Hz), Sustained=" ++ ~sustainedNotes.size ++ ", Vel=" ++ vel.round(0.1));
                ~voiceHasReceivedNote[targetV] = true;
                ~voiceOscHeld[targetV] = note;
                ~setVoiceNote.value(targetV, note);
                ~voiceActive[targetV] = 1;
                ~voiceBuses[targetV][\gate].set(1.0);
                ~voiceTimers[targetV] = ~sampleExp.value(0.06).clip(6.0, 45.0);
            };
        } {
            // Note Off: remove from sustained pool, and cycle any released voice to the next sustained note
            ~sustainedNotes.removeAllSuchThat({ |n| (n - note).abs < 0.0001 });
            ~logOsc.value(msg, "Note Off " ++ note.round(0.01) ++ " (Remaining Sustained=" ++ ~sustainedNotes.size ++ ")");
            ~numVoices.do { |i|
                if(~voiceOscHeld[i].notNil and: { (~voiceOscHeld[i] - note).abs < 0.0001 }) {
                    if(~polyMode == 0 and: { ~sustainedNotes.size > 0 }) {
                        var nextNote;
                        ~sustainedNoteCursor = (~sustainedNoteCursor + 1) % ~sustainedNotes.size;
                        nextNote = ~sustainedNotes[~sustainedNoteCursor];
                        ~voiceOscHeld[i] = nextNote;
                        ~setVoiceNote.value(i, nextNote);
                        ~voiceActive[i] = 1;
                        ~voiceBuses[i][\gate].set(1.0);
                    } {
                        ~voiceOscHeld[i] = nil;
                        if(~voiceLatched[i] == 0) {
                            ~voiceActive[i] = 0;
                            ~voiceBuses[i][\gate].set(0.0);
                        };
                    };
                };
            };
        };
    }, '/xenakis/note');

    // Note aliases for Max 9 flexibility
    OSCdef(\xenOscPolyNoteAlias1, { |msg| OSCdef(\xenOscPolyNote).func.value(msg) }, '/xenakis/poly/note');
    OSCdef(\xenOscPolyNoteAlias2, { |msg| OSCdef(\xenOscPolyNote).func.value(msg) }, '/xenakis/midinote');

    // Master Spatial FX & Controls
    OSCdef(\xenOscDelTime, { |msg| var val = msg[1].asFloat.clip(0.02, 1.8); ~logOsc.value(msg, "Delay Time=" ++ val.round(0.01) ++ "s"); ~state[\delTime] = val; if(~fxDelay.notNil) { ~fxDelay.set(\time, val) }; }, '/xenakis/delay/time');
    OSCdef(\xenOscDelFb, { |msg| var val = msg[1].asFloat.clip(0.0, 0.95); ~logOsc.value(msg, "Delay FB=" ++ val.round(0.01)); ~state[\delFb] = val; if(~fxDelay.notNil) { ~fxDelay.set(\fb, val) }; }, '/xenakis/delay/fb');
    OSCdef(\xenOscDelMix, { |msg| var val = msg[1].asFloat.clip(0.0, 1.0); ~logOsc.value(msg, "Delay Mix=" ++ val.round(0.01)); ~state[\delMix] = val; if(~modSynth.notNil) { ~modSynth.set(\baseDelMix, val) }; }, '/xenakis/delay/mix');
    OSCdef(\xenOscFxDelay, { |msg|
        var t = msg[1].asFloat.clip(0.02, 1.8);
        var fb = if(msg.size > 2, { msg[2].asFloat.clip(0.0, 0.95) }, { ~state[\delFb] });
        var mx = if(msg.size > 3, { msg[3].asFloat.clip(0.0, 1.0) }, { ~state[\delMix] });
        ~logOsc.value(msg, "FX Delay Time=" ++ t.round(0.01) ++ "s, FB=" ++ fb.round(0.01) ++ ", Mix=" ++ mx.round(0.01));
        ~state[\delTime] = t; ~state[\delFb] = fb; ~state[\delMix] = mx;
        if(~fxDelay.notNil) { ~fxDelay.set(\time, t, \fb, fb) };
        if(~modSynth.notNil) { ~modSynth.set(\baseDelMix, mx) };
    }, '/xenakis/fx/delay');

    OSCdef(\xenOscVerbDecay, { |msg| var val = msg[1].asFloat.clip(0.1, 0.98); ~logOsc.value(msg, "Reverb Decay=" ++ val.round(0.01)); ~state[\verbDecay] = val; if(~fxReverb.notNil) { ~fxReverb.set(\decay, val) }; }, '/xenakis/reverb/decay');
    OSCdef(\xenOscVerbMix, { |msg| var val = msg[1].asFloat.clip(0.0, 1.0); ~logOsc.value(msg, "Reverb Mix=" ++ val.round(0.01)); ~state[\verbMix] = val; if(~modSynth.notNil) { ~modSynth.set(\baseVerbMix, val) }; }, '/xenakis/reverb/mix');
    OSCdef(\xenOscFxReverb, { |msg|
        var dec = msg[1].asFloat.clip(0.1, 0.98);
        var mx = if(msg.size > 2, { msg[2].asFloat.clip(0.0, 1.0) }, { ~state[\verbMix] });
        ~logOsc.value(msg, "FX Reverb Decay=" ++ dec.round(0.01) ++ ", Mix=" ++ mx.round(0.01));
        ~state[\verbDecay] = dec; ~state[\verbMix] = mx;
        if(~fxReverb.notNil) { ~fxReverb.set(\decay, dec) };
        if(~modSynth.notNil) { ~modSynth.set(\baseVerbMix, mx) };
    }, '/xenakis/fx/reverb');
    OSCdef(\xenOscMasterDrive, { |msg| var val = msg[1].asFloat.clip(0.0, 1.0); ~logOsc.value(msg, "Master Drive=" ++ val.round(0.01)); ~state[\masterDrive] = val; if(~masterSynth.notNil) { ~masterSynth.set(\drive, val) }; }, '/xenakis/master/drive');
    OSCdef(\xenOscMasterLpf, { |msg| var val = msg[1].asFloat.clip(200.0, 20000.0); ~logOsc.value(msg, "Master LPF=" ++ val.round(1) ++ " Hz"); ~state[\masterLpf] = val; if(~modSynth.notNil) { ~modSynth.set(\baseLpf, val) }; }, '/xenakis/master/lpf');
    OSCdef(\xenOscMasterVol, { |msg| var val = msg[1].asFloat.clip(0.0, 1.2); ~logOsc.value(msg, "Master Vol=" ++ val.round(0.01)); ~state[\masterVol] = val; if(~masterSynth.notNil) { ~masterSynth.set(\vol, val) }; }, '/xenakis/master/vol');
    OSCdef(\xenOscOctMorph, { |msg|
        var val = msg[1].asFloat.clip(-1.0, 1.0);
        ~logOsc.value(msg, "Octave Bias=" ++ val.round(0.01));
        ~state[\octMorph] = val;
        ~buses[\octMorph].set(val);
        if(~octMorphSlider.notNil) { { ~octMorphSlider.value = val }.defer };
    }, '/xenakis/oct_morph');

    OSCdef(\xenOscOctDepth, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Octave Stochastic Drift Depth=" ++ val.round(0.01));
        ~state[\octDepth] = val;
        ~buses[\octDepth].set(val);
        if(~octDepthSlider.notNil) { { ~octDepthSlider.value = val }.defer };
    }, '/xenakis/oct_depth');

    OSCdef(\xenOscOctRate, { |msg|
        var val = msg[1].asFloat.clip(0.005, 1.0);
        ~logOsc.value(msg, "Octave Stochastic Drift Rate=" ++ val.round(0.001) ++ " Hz");
        ~state[\octRate] = val;
        ~buses[\octRate].set(val);
        if(~octRateSlider.notNil) { { ~octRateSlider.value = val }.defer };
    }, '/xenakis/oct_rate');

    OSCdef(\xenOscPanic, { |msg|
        ~logOsc.value(msg, "PANIC: Silence all voices immediately");
        ~endPerformance.value;
    }, '/xenakis/panic');

    OSCdef(\xenOscEnd, { |msg|
        ~logOsc.value(msg, "END PERFORMANCE: Finish all notes & silence synth");
        ~endPerformance.value;
    }, '/xenakis/end');

    OSCdef(\xenOscCorner, { |msg|
        var corner = msg[1].asString.toUpper;
        ~logOsc.value(msg, "Quick Jump -> Corner " ++ corner);
        case
        { corner == "NW" } { ~setMorph2D.value(0.05, 0.95, true) }
        { corner == "NE" } { ~setMorph2D.value(0.95, 0.95, true) }
        { corner == "SW" } { ~setMorph2D.value(0.05, 0.05, true) }
        { corner == "SE" } { ~setMorph2D.value(0.95, 0.05, true) }
        { corner == "CENTER" or: { corner == "C" } } { ~setMorph2D.value(0.50, 0.50, true) };
    }, '/xenakis/corner');

    // Modulation Matrix OSC Endpoints
    OSCdef(\xenOscModLfoWave, { |msg|
        var val = msg[1].asInteger.clip(0, 2);
        ~logOsc.value(msg, "Mod Matrix LFO Wave=" ++ val);
        ~modState[\lfoWave] = val;
        if(~modSynth.notNil) { ~modSynth.set(\lfoWave, val) };
    }, '/xenakis/mod/lfo/wave');

    OSCdef(\xenOscModLfoFreq, { |msg|
        var val = msg[1].asFloat.clip(0.01, 30.0);
        ~logOsc.value(msg, "Mod Matrix LFO Freq=" ++ val.round(0.01) ++ " Hz");
        ~modState[\lfoFreq] = val;
        if(~modSynth.notNil) { ~modSynth.set(\lfoFreq, val) };
    }, '/xenakis/mod/lfo/freq');

    OSCdef(\xenOscModLfoSmooth, { |msg|
        var val = msg[1].asFloat.clip(0.0, 1.0);
        ~logOsc.value(msg, "Mod Matrix LFO Smooth=" ++ val.round(0.01));
        ~modState[\lfoSmooth] = val;
        if(~modSynth.notNil) { ~modSynth.set(\lfoSmooth, val) };
    }, '/xenakis/mod/lfo/smooth');

    OSCdef(\xenOscModMsegRate, { |msg|
        var val = msg[1].asFloat.clip(0.01, 20.0);
        ~logOsc.value(msg, "Mod Matrix MSEG Rate=" ++ val.round(0.01) ++ " Hz");
        ~modState[\msegRate] = val;
        if(~modSynth.notNil) { ~modSynth.set(\msegRate, val) };
    }, '/xenakis/mod/mseg/rate');

    OSCdef(\xenOscModMsegPreset, { |msg|
        var name = msg[1].asString.toLower;
        ~logOsc.value(msg, "Mod Matrix MSEG Preset=" ++ name);
        ~setMsegPreset.value(name);
    }, '/xenakis/mod/mseg/preset');

    ~clearModMatrix = {
        var args = [];
        [\timbre, \pitch, \tremRate, \tremDepth, \panWidth, \lpf, \delMix, \verbMix].do { |dest|
            [\lfo, \mseg, \x, \y].do { |src|
                var key = ("mod_" ++ src ++ "_" ++ dest).asSymbol;
                ~modState[key] = 0.0;
                args = args ++ [key, 0.0];
            };
        };
        if(~modSynth.notNil) {
            ~modSynth.set(*args);
        };
        if(~matrixGrid.notNil) {
            {
                ~matrixGrid.do { |col| col.do { |item| item.value = 0.0 } };
            }.defer;
        };
        ~logOsc.value(["/xenakis/mod/clear"], "Mod Matrix cleared to 0.0");
    };

    OSCdef(\xenOscModClear, { |msg|
        ~clearModMatrix.value;
    }, '/xenakis/mod/clear');

    ~setModRoute = { |a, b, amt|
        var val = amt.asFloat.clip(-1.0, 1.0);
        var srcKey, destKey, paramKey;
        var aSym = a.asSymbol;
        var bSym = b.asSymbol;
        var sources = [\lfo, \mseg, \x, \y];

        if(sources.includes(aSym)) {
            srcKey = aSym;
            destKey = bSym;
        } {
            srcKey = bSym;
            destKey = aSym;
        };

        case
            { destKey == \tremrate } { destKey = \tremRate }
            { destKey == \tremdepth } { destKey = \tremDepth }
            { destKey == \panwidth } { destKey = \panWidth }
            { destKey == \delmix } { destKey = \delMix }
            { destKey == \verbmix } { destKey = \verbMix }
            { true } { destKey = destKey };

        paramKey = ("mod_" ++ srcKey ++ "_" ++ destKey).asSymbol;
        ~modState[paramKey] = val;
        if(~modSynth.notNil) { ~modSynth.set(paramKey, val) };
    };

    OSCdef(\xenOscModRoute, { |msg|
        var a = msg[1].asString;
        var b = msg[2].asString;
        var amt = msg[3].asFloat.clip(-1.0, 1.0);
        ~logOsc.value(msg, "Mod Route " ++ a ++ " -> " ++ b ++ " (amt=" ++ amt.round(0.01) ++ ")");
        ~setModRoute.value(a, b, amt);
    }, '/xenakis/mod/route');

    // Direct endpoints: /xenakis/mod/<dest>/<src> AND /xenakis/mod/<src>/<dest>
    [\timbre, \pitch, \tremRate, \tremDepth, \panWidth, \lpf, \delMix, \verbMix].do { |dest|
        [\lfo, \mseg, \x, \y].do { |src|
            var pathDestSrc = ("/xenakis/mod/" ++ dest.asString.toLower ++ "/" ++ src.asString).asSymbol;
            var pathSrcDest = ("/xenakis/mod/" ++ src.asString ++ "/" ++ dest.asString.toLower).asSymbol;
            var paramKey = ("mod_" ++ src ++ "_" ++ dest).asSymbol;
            var handler = { |msg|
                var val = msg[1].asFloat.clip(-1.0, 1.0);
                ~logOsc.value(msg, "Mod Direct Route " ++ src ++ " -> " ++ dest ++ " (amt=" ++ val.round(0.01) ++ ")");
                ~modState[paramKey] = val;
                if(~modSynth.notNil) { ~modSynth.set(paramKey, val) };
            };
            OSCdef(pathDestSrc, handler, pathDestSrc);
            OSCdef(pathSrcDest, handler, pathSrcDest);
        };
    };

    // ==========================================

    // Dynamic GUI Scale OSC Endpoint (/xenakis/gui/scale <float 0.5..2.0>)
    OSCdef(\xenOscGuiScale, { |msg|
        var scale = msg[1].asFloat.clip(0.5, 2.0);
        ~logOsc.value(msg, "GUI Scale requested: " ++ (scale * 100).round ++ "%");
        AppClock.sched(0.05, { ~openDroneGui.value(scale); nil });
    }, '/xenakis/gui/scale');
// ==========================================
    // STEP 3: UNIFIED GRAPHICAL USER INTERFACE (SCALABLE & AUTO-FITTING)
    // ==========================================
    ~openDroneGui = { |scaleFactor|
        var screen = Window.screenBounds;
        // Auto-detect optimal scale so UI fits on any laptop or desktop screen:
        var autoScale = ((screen.height - 90) / 860).min((screen.width - 40) / 1500).clip(0.65, 1.6).round(0.05);
        var s = (scaleFactor ? ~guiScale ? autoScale).asFloat.clip(0.5, 2.0);
        var r = { |x, y, w, h| Rect(x * s, y * s, w * s, h * s) };
        var f = { |name, size, bold=false| Font(name, (size * s).clip(7, 36).round, bold) };
        var winW = (1500 * s).round;
        var winH = (860 * s).round;
        var winX = ((screen.width - winW) * 0.5).max(10).round;
        var winY = ((screen.height - winH) * 0.5).max(25).round;

        var win, leftPane, centerPane, rightPane, bottomBar;
        var padView, wanderBtn, wanderSpeedKnob;
        var timbreDriftSlider, pitchDriftSlider;
        var voiceLeds, voiceMeters, voicePitchLabels, voiceLatchedBtns, voiceSoloBtns, voiceLpfSliders;
        var lfoBox, msegBox, matrixBox;
        var lfoFreqKnob, lfoSmoothKnob, lfoIndicator;
        var msegView, msegRateKnob, msegIndicator;
        var conductorBtn, panicBtn;
        var styleControl;

        // High-contrast white label & readout styling helper for all EZ widgets
        styleControl = { |ctrl|
            if(ctrl.notNil) {
                if(ctrl.labelView.notNil) {
                    ctrl.labelView.stringColor_(Color.white);
                };
                if(ctrl.numberView.notNil) {
                    ctrl.numberView.normalColor_(Color.white);
                    ctrl.numberView.background_(Color(0.12, 0.14, 0.18));
                };
                if(ctrl.unitView.notNil) {
                    ctrl.unitView.stringColor_(Color.white);
                };
            };
            ctrl
        };

        win = Window("XENAKIS DRONE MORPH MASTER // SCALABLE GUI (OSC EDITION) // Zoom: " ++ (s * 100).round ++ "%", Rect(winX, winY, winW, winH), resizable: true)
            .background_(Color(0.09, 0.10, 0.12));
        ~droneWindow = win;

        // ----------------------------------------------------
        // LEFT PANE: 2D Stochastic Morphing Pad & Macros
        // ----------------------------------------------------
        leftPane = CompositeView(win, r.(15, 15, 450, 640))
            .background_(Color(0.13, 0.14, 0.17));

        // Dynamic UI Scale / Zoom Selector
        PopUpMenu(leftPane, r.(265, 7, 170, 22))
            .items_([
                "Zoom: 70%",
                "Zoom: 80%",
                "Zoom: 85%",
                "Zoom: 90% (Laptop)",
                "Zoom: 100% (Full HD)",
                "Zoom: 115%",
                "Zoom: 130% (1440p)",
                "Zoom: 150% (4K)",
                "Zoom: Auto-Fit"
            ])
            .value_(
                case
                { (s - 0.70).abs < 0.02 } { 0 }
                { (s - 0.80).abs < 0.02 } { 1 }
                { (s - 0.85).abs < 0.02 } { 2 }
                { (s - 0.90).abs < 0.02 } { 3 }
                { (s - 1.00).abs < 0.02 } { 4 }
                { (s - 1.15).abs < 0.02 } { 5 }
                { (s - 1.30).abs < 0.02 } { 6 }
                { (s - 1.50).abs < 0.02 } { 7 }
                { true } { 8 }
            )
            .background_(Color(0.20, 0.22, 0.26))
            .stringColor_(Color.white)
            .font_(f.("Arial", 8, true))
            .action_({ |menu|
                var targetScale = switch(menu.value,
                    0, 0.70,
                    1, 0.80,
                    2, 0.85,
                    3, 0.90,
                    4, 1.00,
                    5, 1.15,
                    6, 1.30,
                    7, 1.50,
                    8, autoScale
                );
                AppClock.sched(0.05, { ~openDroneGui.value(targetScale); nil });
            });

        StaticText(leftPane, r.(15, 8, 245, 22))
            .string_("2D STOCHASTIC TIMBRE MORPHING PAD")
            .stringColor_(Color(0.0, 0.85, 1.0))
            .font_(f.("Arial", 11, true));

        padView = UserView(leftPane, r.(15, 34, 420, 360))
            .background_(Color(0.07, 0.08, 0.10));

        padView.drawFunc = { |v|
            var w = v.bounds.width;
            var h = v.bounds.height;
            var curX = ~state[\morphX] * w;
            var curY = (1.0 - ~state[\morphY]) * h;

            // Grid Lines
            Pen.strokeColor = Color(0.2, 0.25, 0.3, 0.4);
            Pen.width = 1;
            Pen.line(Point(w * 0.5, 0), Point(w * 0.5, h));
            Pen.line(Point(0, h * 0.5), Point(w, h * 0.5));
            Pen.stroke;

            // Corner Labels
            Pen.font = f.("Arial", 9);
            Pen.fillColor = Color.cyan;
            Pen.stringAtPoint("NW: Crystalline Air", Point(8 * s, 6 * s));
            Pen.fillColor = Color.yellow;
            Pen.stringAtPoint("NE: Swarm Apotheosis", Point(w - (140 * s), 6 * s));
            Pen.fillColor = Color.green;
            Pen.stringAtPoint("SW: Bass Anchor", Point(8 * s, h - (18 * s)));
            Pen.fillColor = Color.red;
            Pen.stringAtPoint("SE: Wavefold & Drive", Point(w - (140 * s), h - (18 * s)));

            // Brownian Wander Trail
            if(~wanderTrail.size > 1) {
                Pen.strokeColor = Color(0.0, 0.9, 0.4, 0.35);
                Pen.width = 1.5 * s;
                ~wanderTrail.do { |pt, idx|
                    var px = pt.x * w;
                    var py = (1.0 - pt.y) * h;
                    if(idx == 0) { Pen.moveTo(Point(px, py)) } { Pen.lineTo(Point(px, py)) };
                };
                Pen.stroke;
            };

            // Morph Puck
            Pen.fillColor = Color(0.0, 0.85, 1.0, 0.25);
            Pen.addArc(Point(curX, curY), 16 * s, 0, 2 * pi);
            Pen.fill;

            Pen.fillColor = Color(0.0, 0.95, 1.0);
            Pen.addArc(Point(curX, curY), 7 * s, 0, 2 * pi);
            Pen.fill;

            Pen.strokeColor = Color.white;
            Pen.width = 2 * s;
            Pen.addArc(Point(curX, curY), 7 * s, 0, 2 * pi);
            Pen.stroke;
        };

        padView.mouseDownAction = { |v, x, y|
            var nx = (x / v.bounds.width).clip(0.0, 1.0);
            var ny = (1.0 - (y / v.bounds.height)).clip(0.0, 1.0);
            ~setMorph2D.value(nx, ny, true);
            v.refresh;
        };

        padView.mouseMoveAction = padView.mouseDownAction;

        // Quick Jump Corner Buttons
        Button(leftPane, r.(15, 400, 78, 24)).states_([["NW: Cryst", Color.cyan, Color(0.18, 0.2, 0.24)]]).action_({ ~setMorph2D.value(0.05, 0.95, true); padView.refresh });
        Button(leftPane, r.(98, 400, 78, 24)).states_([["NE: Swarm", Color.yellow, Color(0.18, 0.2, 0.24)]]).action_({ ~setMorph2D.value(0.95, 0.95, true); padView.refresh });
        Button(leftPane, r.(181, 400, 78, 24)).states_([["SW: Anchor", Color.green, Color(0.18, 0.2, 0.24)]]).action_({ ~setMorph2D.value(0.05, 0.05, true); padView.refresh });
        Button(leftPane, r.(264, 400, 78, 24)).states_([["SE: Fold", Color.red, Color(0.18, 0.2, 0.24)]]).action_({ ~setMorph2D.value(0.95, 0.05, true); padView.refresh });
        Button(leftPane, r.(347, 400, 88, 24)).states_([["Center", Color.white, Color(0.25, 0.28, 0.32)]]).action_({ ~setMorph2D.value(0.5, 0.5, true); padView.refresh });

        // Brownian Wander Controls
        wanderBtn = Button(leftPane, r.(15, 432, 165, 26))
            .states_([["Brownian Wander: OFF", Color.white, Color(0.25, 0.28, 0.32)], ["Brownian Wander: ACTIVE", Color.black, Color(0.0, 0.9, 0.4)]])
            .value_(~state[\wander])
            .action_({ |b|
                ~state[\wander] = b.value;
                ~buses[\wander].set(b.value);
                if(b.value == 0) { ~wanderTrail.clear; padView.refresh };
            });

        wanderSpeedKnob = styleControl.(EZSlider(leftPane, r.(186, 434, 158, 22), "Spd", ControlSpec(0.1, 4.0, \lin, 0.1, 1.0), { |sl|
            ~state[\wanderSpeed] = sl.value;
        }, ~state[\wanderSpeed], false, labelWidth: (28 * s).round, numberWidth: (30 * s).round));

        Button(leftPane, r.(350, 432, 85, 26))
            .states_([["Clear Trail", Color.white, Color(0.25, 0.28, 0.32)]])
            .action_({ ~wanderTrail.clear; padView.refresh });

        // Base Macro Sliders & Knobs (with high-contrast white labels)
        timbreDriftSlider = styleControl.(EZSlider(leftPane, r.(15, 470, 420, 22), "Timbre Drift", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\timbreDrift]), { |sl|
            ~state[\timbreDrift] = sl.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseTimbre, sl.value) };
        }, ~state[\timbreDrift], false, labelWidth: (85 * s).round, numberWidth: (38 * s).round));

        pitchDriftSlider = styleControl.(EZSlider(leftPane, r.(15, 498, 420, 22), "Pitch Drift (¢)", ControlSpec(0.0, 50.0, \lin, 0.5, ~state[\pitchDrift]), { |sl|
            ~state[\pitchDrift] = sl.value;
            if(~modSynth.notNil) { ~modSynth.set(\basePitch, sl.value) };
        }, ~state[\pitchDrift], false, labelWidth: (85 * s).round, numberWidth: (38 * s).round));

        styleControl.(EZKnob(leftPane, r.(15, 530, 76, 84), "Trem Dep", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\tremDepth]), { |k|
            ~state[\tremDepth] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseTremDepth, k.value) };
        }, ~state[\tremDepth], true));

        styleControl.(EZKnob(leftPane, r.(98, 530, 76, 84), "Trem Rate", ControlSpec(0.1, 24.0, \exp, 0.1, ~state[\tremRate]), { |k|
            ~state[\tremRate] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseTremRate, k.value) };
        }, ~state[\tremRate], true));

        styleControl.(EZKnob(leftPane, r.(181, 530, 76, 84), "Pan Width", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\panWidth]), { |k|
            ~state[\panWidth] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\basePanWidth, k.value) };
        }, ~state[\panWidth], true));

        styleControl.(EZKnob(leftPane, r.(264, 530, 76, 84), "Drive", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\masterDrive]), { |k|
            ~state[\masterDrive] = k.value;
            if(~masterSynth.notNil) { ~masterSynth.set(\drive, k.value) };
        }, ~state[\masterDrive], true));

        styleControl.(EZKnob(leftPane, r.(347, 530, 82, 84), "VOLUME", ControlSpec(0.0, 1.2, \lin, 0.01, ~state[\masterVol]), { |k|
            ~state[\masterVol] = k.value;
            if(~masterSynth.notNil) { ~masterSynth.set(\vol, k.value) };
        }, ~state[\masterVol], true));

        // ----------------------------------------------------
        // CENTER PANE: 6-Voice Polyphonic Cloud & Individual FX
        // ----------------------------------------------------
        centerPane = CompositeView(win, r.(475, 15, 495, 640))
            .background_(Color(0.13, 0.14, 0.17));

        StaticText(centerPane, r.(15, 6, 260, 20))
            .string_("6-VOICE POLYPHONIC STOCHASTIC CLOUD")
            .stringColor_(Color(0.0, 0.85, 1.0))
            .font_(f.("Arial", 11, true));

        // Polyphony Mode Selector
        ~polyModeMenu = PopUpMenu(centerPane, r.(15, 27, 230, 20))
            .items_([
                "Poly: Round-Robin (Chord)",
                "Poly: All Voices (Unison Stack)",
                "Poly: Target Voice 1",
                "Poly: Target Voice 2",
                "Poly: Target Voice 3",
                "Poly: Target Voice 4",
                "Poly: Target Voice 5",
                "Poly: Target Voice 6"
            ])
            .value_(~polyMode)
            .action_({ |menu|
                ~polyMode = menu.value;
                ~logOsc.value(["/poly/mode", menu.value], "Poly Mode -> " ++ menu.item);
            });

        Button(centerPane, r.(255, 27, 105, 20))
            .states_([["Clear All Solos", Color.white, Color(0.35, 0.22, 0.22)]])
            .action_({ ~clearAllSolos.value });

        ~sustainedPoolLabel = StaticText(centerPane, r.(365, 27, 125, 20))
            .string_("Pool: 0 notes")
            .stringColor_(Color(0.25, 0.95, 1.0))
            .align_(\right)
            .font_(f.("Arial", 9, true));

        voiceLeds = Array.newClear(~numVoices);
        voiceMeters = Array.newClear(~numVoices);
        voicePitchLabels = Array.newClear(~numVoices);
        voiceLatchedBtns = Array.newClear(~numVoices);
        voiceSoloBtns = Array.newClear(~numVoices);
        voiceLpfSliders = Array.newClear(~numVoices);
        ~voiceLatchedBtns = voiceLatchedBtns;
        ~voiceSoloBtns = voiceSoloBtns;
        ~voiceLpfSliders = voiceLpfSliders;

        ~numVoices.do { |i|
            var yOffset = 52 + (i * 97);
            var card = CompositeView(centerPane, r.(10, yOffset, 475, 93))
                .background_(Color(0.16, 0.18, 0.22));

            // Row 1: Status LED, Name, Target Pitch
            voiceLeds[i] = StaticText(card, r.(6, 4, 68, 18))
                .string_("STANDBY")
                .stringColor_(Color.white)
                .background_(Color(0.20, 0.22, 0.25))
                .align_(\center)
                .font_(f.("Arial", 8, true));

            StaticText(card, r.(78, 3, 185, 20))
                .string_(~voiceNames[i])
                .stringColor_(Color.white)
                .font_(f.("Arial", 9, true));

            voicePitchLabels[i] = StaticText(card, r.(266, 2, 202, 21))
                .string_("--- (Play Note)")
                .stringColor_(Color(1.0, 0.85, 0.4))
                .background_(Color(0.09, 0.11, 0.15))
                .align_(\center)
                .font_(f.("Arial", 10, true));

            // Row 2: MSEG indicator, Latch, Solo, Release, Retrig, Pan, Voice-Specific FX
            voiceMeters[i] = LevelIndicator(card, r.(6, 26, 68, 18)).style_(\continuous).value_(0.0);

            voiceLatchedBtns[i] = Button(card, r.(78, 25, 28, 20))
                .states_([["L", Color.white, Color(0.25, 0.28, 0.32)], ["L", Color.black, Color(1.0, 0.8, 0.0)]])
                .value_(~voiceLatched[i])
                .toolTip_("L: Latch voice ON permanently (holds envelope indefinitely)")
                .action_({ |b|
                    ~voiceLatched[i] = b.value;
                    if(b.value > 0.5) {
                        ~droneStarted = true;
                        ~voiceHasReceivedNote[i] = true;
                        ~voiceActive[i] = 1;
                        ~voiceBuses[i][\gate].set(1.0);
                    };
                });

            voiceSoloBtns[i] = Button(card, r.(109, 25, 28, 20))
                .states_([["S", Color.white, Color(0.20, 0.22, 0.25)], ["S", Color.black, Color(1.0, 0.85, 0.0)]])
                .value_(~voiceSolo[i])
                .toolTip_("S: Solo this voice (mutes non-soloed voices)")
                .action_({ |b|
                    ~setVoiceSolo.value(i, b.value);
                });

            Button(card, r.(140, 25, 28, 20))
                .states_([["R", Color.white, Color(0.35, 0.22, 0.22)]])
                .toolTip_("R: Release voice smoothly (exponential fade-out)")
                .action_({
                    ~voiceLatched[i] = 0;
                    ~voiceOscHeld[i] = nil;
                    ~voiceActive[i] = 0;
                    ~voiceBuses[i][\gate].set(0.0);
                    ~voiceTimers[i] = ~sampleExp.value(0.12).clip(3.0, 25.0);
                    voiceLatchedBtns[i].value = 0;
                });

            Button(card, r.(171, 25, 28, 20))
                .states_([["T", Color.white, Color(0.22, 0.35, 0.28)]])
                .toolTip_("T: Trigger / Re-trigger voice cycling envelope")
                .action_({
                    ~droneStarted = true;
                    ~voiceHasReceivedNote[i] = true;
                    ~voiceActive[i] = 1;
                    ~voiceBuses[i][\gate].set(0.0);
                    AppClock.sched(0.04, { if(~droneStarted and: { ~voiceActive[i] == 1 }) { ~voiceBuses[i][\gate].set(1.0) }; nil });
                });

            // Individual Voice Pan Slider
            styleControl.(EZSlider(card, r.(202, 25, 118, 20), "Pan", ControlSpec(-1.0, 1.0, \lin, 0.05, ~voicePans[i]), { |sl|
                ~voicePans[i] = sl.value;
                ~voiceBuses[i][\pan].set(sl.value);
            }, ~voicePans[i], false, labelWidth: (24 * s).round, numberWidth: (32 * s).round));

            // Voice-Specific Effects Control
            case
            { i == 0 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "Drive", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v1Drive]), { |sl|
                    ~voiceFxParams[\v1Drive] = sl.value;
                    ~voiceBuses[0][\v1Drive].set(sl.value);
                }, ~voiceFxParams[\v1Drive], false, labelWidth: (36 * s).round, numberWidth: (30 * s).round));
            }
            { i == 1 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "Spark", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v2Sparkle]), { |sl|
                    ~voiceFxParams[\v2Sparkle] = sl.value;
                    ~voiceBuses[1][\v2Sparkle].set(sl.value);
                }, ~voiceFxParams[\v2Sparkle], false, labelWidth: (36 * s).round, numberWidth: (30 * s).round));
            }
            { i == 2 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "BPF", ControlSpec(100, 12000, \exp, 10, ~voiceFxParams[\v3BpfFreq]), { |sl|
                    ~voiceFxParams[\v3BpfFreq] = sl.value;
                    ~voiceBuses[2][\v3BpfFreq].set(sl.value);
                }, ~voiceFxParams[\v3BpfFreq], false, labelWidth: (28 * s).round, numberWidth: (38 * s).round));
            }
            { i == 3 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "Shim", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v4Shimmer]), { |sl|
                    ~voiceFxParams[\v4Shimmer] = sl.value;
                    ~voiceBuses[3][\v4Shimmer].set(sl.value);
                }, ~voiceFxParams[\v4Shimmer], false, labelWidth: (36 * s).round, numberWidth: (30 * s).round));
            }
            { i == 4 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "Dist", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v5Dist]), { |sl|
                    ~voiceFxParams[\v5Dist] = sl.value;
                    ~voiceBuses[4][\v5Dist].set(sl.value);
                }, ~voiceFxParams[\v5Dist], false, labelWidth: (32 * s).round, numberWidth: (30 * s).round));
            }
            { i == 5 } {
                styleControl.(EZSlider(card, r.(324, 25, 144, 20), "Spread", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v6Spread]), { |sl|
                    ~voiceFxParams[\v6Spread] = sl.value;
                    ~voiceBuses[5][\v6Spread].set(sl.value);
                }, ~voiceFxParams[\v6Spread], false, labelWidth: (44 * s).round, numberWidth: (30 * s).round));
            };

            // Row 3: Volume & Per-Voice Low-Pass Filter Sliders
            styleControl.(EZSlider(card, r.(6, 52, 226, 20), "Vol", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceVols[i]), { |sl|
                ~voiceVols[i] = sl.value;
                ~updateVoiceVolumes.value;
            }, ~voiceVols[i], false, labelWidth: (26 * s).round, numberWidth: (32 * s).round));

            voiceLpfSliders[i] = styleControl.(EZSlider(card, r.(237, 52, 230, 20), "LPF", ControlSpec(60, 20000, \exp, 10, ~voiceLpfs[i]), { |sl|
                ~voiceLpfs[i] = sl.value;
                ~voiceBuses[i][\lpf].set(sl.value);
            }, ~voiceLpfs[i], false, labelWidth: (28 * s).round, numberWidth: (42 * s).round));
        };

        // ----------------------------------------------------
        // RIGHT PANE: Multi-Source Modulation Matrix
        // ----------------------------------------------------
        rightPane = CompositeView(win, r.(985, 15, 500, 640))
            .background_(Color(0.13, 0.14, 0.17));

        StaticText(rightPane, r.(15, 8, 470, 22))
            .string_("MULTI-SOURCE MODULATION MATRIX")
            .stringColor_(Color(0.0, 0.85, 1.0))
            .font_(f.("Arial", 11, true));

        // SUB-PANEL 1: FLEXIBLE LFO
        lfoBox = CompositeView(rightPane, r.(10, 32, 485, 95))
            .background_(Color(0.16, 0.18, 0.22));

        StaticText(lfoBox, r.(10, 6, 200, 18))
            .string_("MOD SOURCE 1: FLEXIBLE LFO")
            .stringColor_(Color(0.9, 0.7, 0.2))
            .font_(f.("Arial", 9, true));

        Button(lfoBox, r.(10, 36, 128, 28))
            .states_([
                ["Wave: SINE", Color.white, Color(0.2, 0.25, 0.35)],
                ["Wave: SQUARE", Color.white, Color(0.35, 0.2, 0.25)],
                ["Wave: RANDOM", Color.white, Color(0.2, 0.35, 0.25)]
            ])
            .value_(~modState[\lfoWave])
            .action_({ |b|
                ~modState[\lfoWave] = b.value;
                if(~modSynth.notNil) { ~modSynth.set(\lfoWave, b.value) };
            });

        lfoFreqKnob = styleControl.(EZKnob(lfoBox, r.(150, 22, 68, 68), "Freq", ControlSpec(0.02, 20.0, \exp, 0.01, ~modState[\lfoFreq]), { |k|
            ~modState[\lfoFreq] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\lfoFreq, k.value) };
        }, ~modState[\lfoFreq], true));

        lfoSmoothKnob = styleControl.(EZKnob(lfoBox, r.(225, 22, 68, 68), "Smooth", ControlSpec(0.0, 1.0, \lin, 0.01, ~modState[\lfoSmooth]), { |k|
            ~modState[\lfoSmooth] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\lfoSmooth, k.value) };
        }, ~modState[\lfoSmooth], true));

        StaticText(lfoBox, r.(305, 26, 85, 16)).string_("LFO Output:").stringColor_(Color.white).font_(f.("Arial", 9));
        lfoIndicator = LevelIndicator(lfoBox, r.(305, 46, 168, 16)).style_(\continuous).value_(0.5);

        // SUB-PANEL 2: DRAWABLE MSEG ENVELOPE
        msegBox = CompositeView(rightPane, r.(10, 134, 485, 166))
            .background_(Color(0.16, 0.18, 0.22));

        StaticText(msegBox, r.(10, 6, 250, 18))
            .string_("MOD SOURCE 2: DRAWABLE MSEG ENVELOPE")
            .stringColor_(Color(0.0, 0.9, 0.4))
            .font_(f.("Arial", 9, true));

        msegView = EnvelopeView(msegBox, r.(10, 26, 325, 98))
            .drawLines_(true)
            .selectionColor_(Color(1.0, 0.8, 0.0))
            .drawRects_(true)
            .thumbSize_(10)
            .background_(Color(0.08, 0.09, 0.11))
            .strokeColor_(Color(0.0, 0.9, 0.4))
            .fillColor_(Color(0.0, 0.9, 0.4, 0.25))
            .value_(~modState[\msegPoints])
            .action_({ |v|
                var val = v.value;
                ~modState[\msegPoints] = val;
                ~updateMsegBuffer.value(val[0], val[1]);
            });
        ~msegView = msegView; // Expose for external preset redraws

        msegRateKnob = styleControl.(EZKnob(msegBox, r.(345, 15, 65, 75), "Rate", ControlSpec(0.02, 10.0, \exp, 0.01, ~modState[\msegRate]), { |k|
            ~modState[\msegRate] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\msegRate, k.value) };
        }, ~modState[\msegRate], true));

        StaticText(msegBox, r.(345, 96, 45, 16)).string_("Phase:").stringColor_(Color.white).font_(f.("Arial", 8));
        msegIndicator = LevelIndicator(msegBox, r.(392, 97, 80, 14)).style_(\continuous).value_(0.0);

        // MSEG Presets Bar (Updates buffer and automatically redraws GUI graphics)
        Button(msegBox, r.(10, 132, 85, 24)).states_([["Ramp Up", Color.white, Color(0.22, 0.25, 0.30)]]).action_({ ~setMsegPreset.value("ramp") });
        Button(msegBox, r.(100, 132, 85, 24)).states_([["Ramp Down", Color.white, Color(0.22, 0.25, 0.30)]]).action_({ ~setMsegPreset.value("ramp_dn") });
        Button(msegBox, r.(190, 132, 85, 24)).states_([["Triangle", Color.white, Color(0.22, 0.25, 0.30)]]).action_({ ~setMsegPreset.value("tri") });
        Button(msegBox, r.(280, 132, 85, 24)).states_([["Pluck/Exp", Color.white, Color(0.22, 0.25, 0.30)]]).action_({ ~setMsegPreset.value("pluck") });
        Button(msegBox, r.(370, 132, 102, 24)).states_([["Stoch Sieve", Color.white, Color(0.22, 0.25, 0.30)]]).action_({ ~setMsegPreset.value("sieve") });

        // SUB-PANEL 3: MODULATION ROUTING MATRIX
        matrixBox = CompositeView(rightPane, r.(10, 308, 485, 324))
            .background_(Color(0.16, 0.18, 0.22));

        StaticText(matrixBox, r.(10, 6, 350, 18))
            .string_("MODULATION ROUTING MATRIX (Dbl-Click resets to 0.0)")
            .stringColor_(Color(0.0, 0.85, 1.0))
            .font_(f.("Arial", 9, true));

        // Header Row
        StaticText(matrixBox, r.(10, 26, 130, 18)).string_("DESTINATION").stringColor_(Color.white).font_(f.("Arial", 9, true));
        StaticText(matrixBox, r.(145, 26, 75, 18)).string_("LFO").stringColor_(Color(0.9, 0.7, 0.2)).align_(\center).font_(f.("Arial", 9, true));
        StaticText(matrixBox, r.(225, 26, 75, 18)).string_("MSEG").stringColor_(Color(0.0, 0.9, 0.4)).align_(\center).font_(f.("Arial", 9, true));
        StaticText(matrixBox, r.(305, 26, 75, 18)).string_("PAD X").stringColor_(Color(0.0, 0.85, 1.0)).align_(\center).font_(f.("Arial", 9, true));
        StaticText(matrixBox, r.(385, 26, 75, 18)).string_("PAD Y").stringColor_(Color(1.0, 0.4, 0.7)).align_(\center).font_(f.("Arial", 9, true));

        // Matrix Rows
        [
            [\timbre, "Timbre Drift"],
            [\pitch, "Pitch Drift"],
            [\tremRate, "Tremolo Rate"],
            [\tremDepth, "Tremolo Depth"],
            [\panWidth, "Pan Width"],
            [\lpf, "Master LPF"],
            [\delMix, "Delay Mix"],
            [\verbMix, "Reverb Mix"]
        ].do { |rowItem, rowIdx|
            var destKey = rowItem[0];
            var destLabel = rowItem[1];
            var yPos = 46 + (rowIdx * 32);

            StaticText(matrixBox, r.(10, yPos + 3, 130, 22))
                .string_(destLabel)
                .stringColor_(Color.white)
                .font_(f.("Arial", 9));

            [\lfo, \mseg, \x, \y].do { |srcKey, colIdx|
                var paramKey = ("mod_" ++ srcKey ++ "_" ++ destKey).asSymbol;
                var xPos = 145 + (colIdx * 80);

                NumberBox(matrixBox, r.(xPos, yPos + 2, 75, 22))
                    .clipLo_(-1.0)
                    .clipHi_(1.0)
                    .step_(0.05)
                    .scroll_step_(0.05)
                    .align_(\center)
                    .font_(f.("Arial", 10))
                    .normalColor_(Color.white)
                    .background_(Color(0.12, 0.14, 0.18))
                    .value_(~modState[paramKey])
                    .action_({ |nb|
                        ~modState[paramKey] = nb.value;
                        if(~modSynth.notNil) { ~modSynth.set(paramKey, nb.value) };
                    })
                    .mouseDownAction_({ |nb, x, y, modifiers, buttonNumber, clickCount|
                        if(clickCount >= 2) {
                            nb.value = 0.0;
                            nb.doAction;
                        };
                    });
            };
        };

        // ----------------------------------------------------
        // BOTTOM BAR: Conductor, Panic & Spatial FX Controls
        // ----------------------------------------------------
        bottomBar = CompositeView(win, r.(15, 665, 1470, 180))
            .background_(Color(0.13, 0.14, 0.17));

        conductorBtn = Button(bottomBar, r.(15, 15, 140, 36))
            .states_([["Conductor: STOP", Color.white, Color(0.3, 0.2, 0.2)], ["Conductor: ACTIVE", Color.black, Color(0.0, 0.9, 0.4)]])
            .value_(~state[\conductor])
            .action_({ |b| ~state[\conductor] = b.value; ~buses[\conductor].set(b.value) });

        panicBtn = Button(bottomBar, r.(15, 60, 140, 48))
            .states_([["PANIC / END", Color.white, Color(0.7, 0.1, 0.1)]])
            .action_({
                ~endPerformance.value;
            });

        // OSC Observability Button
        ~oscObservabilityBtn = Button(bottomBar, r.(15, 116, 140, 38))
            .states_([
                ["OSC Log: OFF", Color.white, Color(0.25, 0.28, 0.32)],
                ["OSC Log: ON", Color.black, Color(0.0, 0.9, 0.4)]
            ])
            .value_(if(~oscObservability, 1, 0))
            .action_({ |b|
                ~setOscObservability.value(b.value == 1);
            });

        styleControl.(EZKnob(bottomBar, r.(170, 15, 75, 95), "Density", ControlSpec(0.05, 1.0, \lin, 0.01, ~state[\density]), { |k|
            ~state[\density] = k.value;
            ~buses[\density].set(k.value);
        }, ~state[\density], true));

        styleControl.(EZKnob(bottomBar, r.(260, 15, 75, 95), "Field Dur", ControlSpec(1.0, 60.0, \lin, 1.0, ~state[\fieldDur]), { |k|
            ~state[\fieldDur] = k.value;
            ~buses[\fieldDur].set(k.value);
        }, ~state[\fieldDur], true));

        // Lyra Voice 3 Advanced BPF Controls
        styleControl.(EZKnob(bottomBar, r.(355, 15, 75, 95), "Lyra RQ", ControlSpec(0.05, 1.0, \lin, 0.01, ~voiceFxParams[\v3BpfRq]), { |k|
            ~voiceFxParams[\v3BpfRq] = k.value;
            ~voiceBuses[2][\v3BpfRq].set(k.value);
        }, ~voiceFxParams[\v3BpfRq], true));

        styleControl.(EZKnob(bottomBar, r.(445, 15, 75, 95), "Lyra Mix", ControlSpec(0.0, 1.0, \lin, 0.01, ~voiceFxParams[\v3BpfMix]), { |k|
            ~voiceFxParams[\v3BpfMix] = k.value;
            ~voiceBuses[2][\v3BpfMix].set(k.value);
        }, ~voiceFxParams[\v3BpfMix], true));

        styleControl.(EZKnob(bottomBar, r.(545, 15, 70, 95), "Del Time", ControlSpec(0.02, 1.8, \lin, 0.01, ~state[\delTime]), { |k|
            ~state[\delTime] = k.value;
            if(~fxDelay.notNil) { ~fxDelay.set(\time, k.value) };
        }, ~state[\delTime], true));

        styleControl.(EZKnob(bottomBar, r.(625, 15, 70, 95), "Del FB", ControlSpec(0.0, 0.95, \lin, 0.01, ~state[\delFb]), { |k|
            ~state[\delFb] = k.value;
            if(~fxDelay.notNil) { ~fxDelay.set(\fb, k.value) };
        }, ~state[\delFb], true));

        styleControl.(EZKnob(bottomBar, r.(705, 15, 70, 95), "Del Mix", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\delMix]), { |k|
            ~state[\delMix] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseDelMix, k.value) };
        }, ~state[\delMix], true));

        styleControl.(EZKnob(bottomBar, r.(785, 15, 70, 95), "Verb Dec", ControlSpec(0.1, 0.98, \lin, 0.01, ~state[\verbDecay]), { |k|
            ~state[\verbDecay] = k.value;
            if(~fxReverb.notNil) { ~fxReverb.set(\decay, k.value) };
        }, ~state[\verbDecay], true));

        styleControl.(EZKnob(bottomBar, r.(865, 15, 70, 95), "Rev Mix", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\verbMix]), { |k|
            ~state[\verbMix] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseVerbMix, k.value) };
        }, ~state[\verbMix], true));

        styleControl.(EZKnob(bottomBar, r.(945, 15, 75, 95), "Master LPF", ControlSpec(200, 20000, \exp, 10, ~state[\masterLpf]), { |k|
            ~state[\masterLpf] = k.value;
            if(~modSynth.notNil) { ~modSynth.set(\baseLpf, k.value) };
        }, ~state[\masterLpf], true));

        styleControl.(EZKnob(bottomBar, r.(1030, 15, 75, 95), "Drive", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\masterDrive]), { |k|
            ~state[\masterDrive] = k.value;
            if(~masterSynth.notNil) { ~masterSynth.set(\drive, k.value) };
        }, ~state[\masterDrive], true));

        styleControl.(EZKnob(bottomBar, r.(1115, 15, 75, 95), "VOLUME", ControlSpec(0.0, 1.2, \lin, 0.01, ~state[\masterVol]), { |k|
            ~state[\masterVol] = k.value;
            if(~masterSynth.notNil) { ~masterSynth.set(\vol, k.value) };
        }, ~state[\masterVol], true));

        // Master Global Action Buttons
        Button(bottomBar, r.(1210, 25, 155, 36))
            .states_([["Clear All Solos", Color.white, Color(0.35, 0.22, 0.22)]])
            .toolTip_("Clear all active voice solos and restore ensemble mix")
            .action_({ ~clearAllSolos.value });

        Button(bottomBar, r.(1210, 75, 155, 36))
            .states_([["Clear Mod Matrix", Color.white, Color(0.22, 0.28, 0.38)]])
            .toolTip_("Reset all 32 modulation routing depths back to 0.0")
            .action_({ ~clearModMatrix.value });

        // Dedicated Autonomous Stochastic Octave Crossfade Controls
        StaticText(bottomBar, r.(170, 120, 195, 22))
            .string_("STOCHASTIC OCTAVE XFADE:")
            .stringColor_(Color(0.25, 0.95, 1.0))
            .font_(f.("Arial", 9, true));

        ~octMorphSlider = styleControl.(EZSlider(bottomBar, r.(375, 120, 290, 22), "Oct Bias", ControlSpec(-1.0, 1.0, \lin, 0.01, ~state[\octMorph]), { |sl|
            ~state[\octMorph] = sl.value;
            ~buses[\octMorph].set(sl.value);
        }, ~state[\octMorph], false, labelWidth: (56 * s).round, numberWidth: (40 * s).round));

        ~octDepthSlider = styleControl.(EZSlider(bottomBar, r.(685, 120, 290, 22), "Oct Drift", ControlSpec(0.0, 1.0, \lin, 0.01, ~state[\octDepth]), { |sl|
            ~state[\octDepth] = sl.value;
            ~buses[\octDepth].set(sl.value);
        }, ~state[\octDepth], false, labelWidth: (56 * s).round, numberWidth: (40 * s).round));

        ~octRateSlider = styleControl.(EZSlider(bottomBar, r.(995, 120, 370, 22), "Oct Rate", ControlSpec(0.005, 0.50, \exp, 0.005, ~state[\octRate]), { |sl|
            ~state[\octRate] = sl.value;
            ~buses[\octRate].set(sl.value);
        }, ~state[\octRate], false, labelWidth: (60 * s).round, numberWidth: (46 * s).round));

        // GUI Updater (25 FPS)
        ~guiUpdater = Routine({
            loop {
                padView.refresh;
                if(~sustainedPoolLabel.notNil) {
                    ~sustainedPoolLabel.string = "Pool: " ++ ~sustainedNotes.size ++ " notes";
                };
                ~numVoices.do { |i|
                    var hasNote = ~voiceHasReceivedNote[i];
                    var isActive = (~voiceActive[i] == 1);
                    var isLatched = (~voiceLatched[i] == 1);
                    var isHeld = ~voiceOscHeld[i].notNil;
                    var isSoloed = (~voiceSolo[i] == 1);
                    var anySolo = ~voiceSolo.includes(1);

                    if(hasNote.not) {
                        voiceLeds[i].string = "STANDBY";
                        voiceLeds[i].stringColor = Color.white;
                        voiceLeds[i].background = Color(0.20, 0.22, 0.25);
                        voicePitchLabels[i].string = "--- (Play Note)";
                        voicePitchLabels[i].stringColor = Color(1.0, 0.85, 0.4);
                        voicePitchLabels[i].background = Color(0.09, 0.11, 0.15);
                    } {
                        var noteName = ~midiToNoteName.value(~voiceTargetPitches[i]);
                        if(anySolo and: { isSoloed.not }) {
                            voiceLeds[i].string = "MUTED (SOLO)";
                            voiceLeds[i].stringColor = Color.white;
                            voiceLeds[i].background = Color(0.35, 0.20, 0.20);
                        } {
                            if(isActive) {
                                voiceLeds[i].string = if(isHeld, { "HELD" }, { if(isLatched, { "LATCHED" }, { "ACTIVE" }) });
                                voiceLeds[i].stringColor = Color.black;
                                voiceLeds[i].background = if(isHeld, { Color(0.2, 0.8, 1.0) }, { if(isLatched, { Color(1.0, 0.8, 0.0) }, { Color(0.0, 0.9, 0.4) }) });
                            } {
                                voiceLeds[i].string = "REST (" ++ ~voiceTimers[i].round(0.1) ++ "s)";
                                voiceLeds[i].stringColor = Color.white;
                                voiceLeds[i].background = Color(0.28, 0.30, 0.35);
                            };
                        };
                        voicePitchLabels[i].string = noteName ++ "  |  " ++ ~voiceTargetPitches[i].round(0.1).asString ++ " (" ++ ~voiceTargetPitches[i].midicps.round(0.1) ++ " Hz)";
                        voicePitchLabels[i].stringColor = if(isActive, { Color(0.25, 0.98, 1.0) }, { Color(0.75, 0.78, 0.82) });
                        voicePitchLabels[i].background = if(isActive, { Color(0.07, 0.18, 0.24) }, { Color(0.11, 0.12, 0.15) });
                    };

                    ~envLevelBuses[i].get({ |val|
                        AppClock.sched(0, { if(voiceMeters[i].notNil) { voiceMeters[i].value = val.clip(0, 1) } });
                    });
                };

                // Realtime Modulation Matrix Visual Feedback
                ~modVisualBuses[\lfo].get({ |val|
                    AppClock.sched(0, { if(lfoIndicator.notNil) { lfoIndicator.value = (val * 0.5) + 0.5 } });
                });
                ~modVisualBuses[\mseg].get({ |val|
                    AppClock.sched(0, { if(msegIndicator.notNil) { msegIndicator.value = val.clip(0, 1) } });
                });

                0.04.wait;
            }
        }).play(AppClock);

        win.onClose = {
            if(~guiUpdater.notNil) { ~guiUpdater.stop; ~guiUpdater = nil };
            ~droneWindow = nil;
        };

        ">>> XENAKIS DRONE MORPH MASTER ENGINE LOADED <<<".postln;

        win.front;
        ">>> XENAKIS DRONE MORPH GUI OPENED (Scale: " ++ (s * 100).round ++ "%) <<<".postln;
    };

    // Automatically launch GUI with optimal screen scale
    AppClock.sched(0.1, {
        ~openDroneGui.value();
        nil;
    });


});
);
