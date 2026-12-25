// =====================================================================
// ACHORRIPSIS-GENDYN // COMPLETE MASTER SYNTHESIZER SCRIPT
// Features: loopMIDI / Multi-port MIDI, Hardened DSP, 2D MSEG,
//           Lyra-8 / Elmyra Matrix, 1D/2D Snapshot Morpher,
//           and Achorripsis Stochastic Conductor.
// Optimized & Hardened Edition (with UI Layout & Ergonomics Fixes)
// =====================================================================

// ==========================================
// STEP 0: GLOBAL CONFIGURATION (CC MAP)
// ==========================================
(
~cc = (
    vol1: 14, vol2: 15, vol3: 16, vol4: 17, vol5: 18, vol6: 19,
    pan1: 20, pan2: 21, pan3: 22, pan4: 23, pan5: 24, pan6: 25,
    mute1: 26, mute2: 27, mute3: 28, mute4: 29, mute5: 30, mute6: 31,

    min1: 32, min2: 33, min3: 34, min4: 35, min5: 36, min6: 37,
    max1: 38, max2: 39, max3: 40, max4: 41, max5: 42, max6: 43,

    lpf1: 44, lpf2: 45, lpf3: 46, lpf4: 47, lpf5: 48, lpf6: 49,
    rq1: 50, rq2: 51, rq3: 52, rq4: 53, rq5: 54, rq6: 55,
    hpf1: 56, hpf2: 57, hpf3: 58, hpf4: 59, hpf5: 60, hpf6: 61,

    atk1: 62, atk2: 63, atk3: 64, atk4: 65, atk5: 66, atk6: 67,
    dec1: 68, dec2: 69, dec3: 70, dec4: 71, dec5: 72, dec6: 73,
    sus1: 74, sus2: 75, sus3: 76, sus4: 77, sus5: 78, sus6: 79,
    rls1: 80, rls2: 81, rls3: 82, rls4: 83, rls5: 84, rls6: 85,

    hold1: 86, hold2: 87, hold3: 88, hold4: 89, hold5: 90, hold6: 91,
    retrig1: 92, retrig2: 93, retrig3: 94, retrig4: 95, retrig5: 96, retrig6: 97,

    fxZ1: 98, fxZ2: 99, fxZ3: 100, fxZ4: 101, fxZ5: 102, fxZ6: 103,

    stochDelTime: 104, stochDelFb: 105, stochDelMix: 106,
    orgCombMix: 107, orgVerbDec: 108, orgVerbMix: 109,
    masterExpDepth: 110, masterLpf: 111, masterLim: 112, masterDrive: 113,

    xmod1: 114, xmod2: 115, xmod3: 116, xmod4: 117, xmod5: 118, xmod6: 121,
    xmodBal: 122,

    conductor: 119,
    panic: 120,
    morph: 123,
    morphX: 124,
    morphY: 125
);
"Step 0: Global CC Map configured.".postln;
)

// ==========================================
// STEP 1 & 2: MIDI DISCOVERY & ROBUST CONNECTION
// ==========================================
(
MIDIClient.init;

~myInDevice = MIDIClient.sources.detect { |src|
    (src.device == "loopMIDI Port") or: { src.device.containsi("loopMIDI") } or: { src.name.containsi("loopMIDI") }
};

if(~myInDevice.notNil) {
    MIDIIn.connect(0, ~myInDevice);
    "MIDI IN locked to loopMIDI port: ".post; (~myInDevice.device ++ " (" ++ ~myInDevice.name ++ ")").postln;
    ~myUid = ~myInDevice.uid;
} {
    "Warning: 'loopMIDI Port' not found! Connecting to all available MIDI sources...".warn;
    MIDIIn.connectAll;
    ~myUid = nil;
};
)

// ==========================================
// STEP 3: AUDIO SERVER, ROUTING & SYNTHESIS
// ==========================================
(
s.options.memSize = 262144;
s.boot;

s.waitForBoot({
    ~ccVals = (
        vol1: 0.22, vol2: 0.05, vol3: 0.20, vol4: 0.25, vol5: 0.18, vol6: 0.04,
        pan1: -0.75, pan2: -0.45, pan3: -0.15, pan4: 0.15, pan5: 0.45, pan6: 0.75,
        mute1: 0.0, mute2: 0.0, mute3: 0.0, mute4: 0.0, mute5: 0.0, mute6: 0.0,
        min1: 0,  min2: 48, min3: 36, min4: 0,  min5: 43, min6: 55,
        max1: 64, max2: 127, max3: 84, max4: 55, max5: 96, max6: 127,
        lpf1: 4500, lpf2: 12000, lpf3: 6500, lpf4: 1800, lpf5: 8000, lpf6: 14000,
        rq1: 0.30, rq2: 0.25, rq3: 0.35, rq4: 0.40, rq5: 0.25, rq6: 0.20,
        hpf1: 40, hpf2: 350, hpf3: 120, hpf4: 25, hpf5: 180, hpf6: 500,
        atk1: 0.6, dec1: 0.35, sus1: 0.65, rls1: 2.0,
        atk2: 0.3, dec2: 0.55, sus2: 0.85, rls2: 1.5,
        atk3: 0.9, dec3: 0.25, sus3: 0.50, rls3: 2.5,
        atk4: 1.2, dec4: 0.20, sus4: 0.35, rls4: 3.0,
        atk5: 0.8, dec5: 0.40, sus5: 0.70, rls5: 2.2,
        atk6: 0.25, dec6: 0.65, sus6: 1.00, rls6: 1.2,
        hold1: 0.0, hold2: 0.0, hold3: 0.0, hold4: 0.0, hold5: 0.0, hold6: 0.0,
        cycle1: 1.0, cycle2: 1.0, cycle3: 1.0, cycle4: 1.0, cycle5: 1.0, cycle6: 1.0,
        solo1: 0.0, solo2: 0.0, solo3: 0.0, solo4: 0.0, solo5: 0.0, solo6: 0.0,
        retrig1: 0.0, retrig2: 0.0, retrig3: 0.0, retrig4: 0.0, retrig5: 0.0, retrig6: 0.0,
        fxZ1: 0.0, fxZ2: 0.0, fxZ3: 0.0, fxZ4: 0.0, fxZ5: 0.0, fxZ6: 0.0,
        xmod1: 0.0, xmod2: 0.0, xmod3: 0.0, xmod4: 0.0, xmod5: 0.0, xmod6: 0.0,
        xmodBal: 0.5,
        stochDelTime: 0.38, stochDelFb: 0.45, stochDelMix: 0.0,
        orgCombMix: 0.0, orgVerbDec: 0.75, orgVerbMix: 0.0,
        masterExpDepth: 0.0, masterLpf: 18500, masterLim: 0.95, masterDrive: 0.0,
        conductor: 0.0, morph: 0.0, morphX: 0.0, morphY: 0.0
    );

    ~msegShapes = [
        [0.0, 0.95, 0.35, 0.80, 0.20, 1.00, 0.45, 0.70, 0.0],
        [0.0, 0.60, 1.00, 0.15, 0.85, 0.30, 0.90, 0.40, 0.0],
        [0.0, 0.85, 0.50, 0.95, 0.40, 0.75, 0.60, 0.90, 0.0],
        [0.0, 1.00, 0.70, 0.85, 0.55, 0.90, 0.40, 0.80, 0.0],
        [0.0, 0.45, 0.90, 0.30, 0.95, 0.50, 0.85, 0.65, 0.0],
        [0.0, 1.00, 0.10, 0.90, 0.20, 0.80, 0.15, 0.95, 0.0]
    ];
    ~msegTimes = [
        [0.25, 0.60, 0.40, 0.85, 0.30, 0.70, 0.50, 1.0],
        [0.15, 0.35, 0.20, 0.55, 0.25, 0.45, 0.30, 1.0],
        [0.45, 0.80, 0.55, 0.70, 0.60, 0.90, 0.40, 1.0],
        [0.60, 1.10, 0.80, 0.95, 0.70, 1.20, 0.65, 1.0],
        [0.35, 0.65, 0.50, 0.80, 0.45, 0.75, 0.55, 1.0],
        [0.10, 0.25, 0.15, 0.40, 0.20, 0.35, 0.25, 1.0]
    ];
    ~zoneLastPitch = [48, 60, 55, 36, 62, 67];

    // Xenakis Achorripsis Pitch Bounds Matrix (Fixes nil crash in conductor)
    ~achorPitchBounds = [
        [24, 72],  // Zone 1: Gendy1 Walk
        [48, 108], // Zone 2: Poisson Cloud
        [36, 84],  // Zone 3: Lyra FM
        [24, 60],  // Zone 4: Elmyra Sub
        [43, 96],  // Zone 5: Gliss Swarm
        [55, 115]  // Zone 6: Lehmer Tekton
    ];

    // Pre-cleanup any running instances if Step 3 is re-evaluated on a live server
    if(~achorMacroRoutine.notNil) { ~achorMacroRoutine.stop; ~achorMacroRoutine = nil };
    if(~achorDriftRoutine.notNil) { ~achorDriftRoutine.stop; ~achorDriftRoutine = nil };
    if(~modBridgeSynth.notNil) { s.listSendBundle(nil, [[\error, -1], ~modBridgeSynth.freeMsg, [\error, -2]]); ~modBridgeSynth = nil };
    if(~stochFx.notNil) { s.listSendBundle(nil, [[\error, -1], ~stochFx.freeMsg, [\error, -2]]); ~stochFx = nil };
    if(~orgFx.notNil) { s.listSendBundle(nil, [[\error, -1], ~orgFx.freeMsg, [\error, -2]]); ~orgFx = nil };
    if(~masterFx.notNil) { s.listSendBundle(nil, [[\error, -1], ~masterFx.freeMsg, [\error, -2]]); ~masterFx = nil };
    if(~synthGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~synthGroup.freeMsg, [\error, -2]]); ~synthGroup = nil };
    if(~fxGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~fxGroup.freeMsg, [\error, -2]]); ~fxGroup = nil };
    if(~masterGroup.notNil) { s.listSendBundle(nil, [[\error, -1], ~masterGroup.freeMsg, [\error, -2]]); ~masterGroup = nil };
    if(~buses.notNil) { ~buses.keysValuesDo { |k, b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~msegLevelBuses.notNil) { ~msegLevelBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~msegTimeBuses.notNil) { ~msegTimeBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } } };
    if(~modRawBusZ1.notNil and: { ~modRawBusZ1.index.notNil }) { ~modRawBusZ1.free };
    if(~modRawBusZ4.notNil and: { ~modRawBusZ4.index.notNil }) { ~modRawBusZ4.free };
    if(~crossModBus.notNil and: { ~crossModBus.index.notNil }) { ~crossModBus.free };
    if(~stochBus.notNil and: { ~stochBus.index.notNil }) { ~stochBus.free };
    if(~orgBus.notNil and: { ~orgBus.index.notNil }) { ~orgBus.free };
    if(~masterBus.notNil and: { ~masterBus.index.notNil }) { ~masterBus.free };

    ~buses = ();
    ~ccVals.keysValuesDo { |key, val| ~buses[key] = Bus.control(s, 1).set(val) };

    ~msegLevelBuses = Array.fill(6, { |zIdx|
        var b = Bus.control(s, 7);
        b.setn(~msegShapes[zIdx][1..7]);
        b
    });

    ~msegTimeBuses = Array.fill(6, { |zIdx|
        var b = Bus.control(s, 7);
        b.setn(~msegTimes[zIdx][0..6]);
        b
    });

    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterGroup = Group.after(~fxGroup);

    ~stochBus = Bus.audio(s, 2);
    ~orgBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);

    ~modRawBusZ1 = Bus.audio(s, 1);
    ~modRawBusZ4 = Bus.audio(s, 1);
    ~crossModBus = Bus.audio(s, 2);

    SynthDef(\lyra_ModBridge, { arg inZ1, inZ4, outMod, stochBus, orgBus, masterBus;
        var mod1, mod4;
        mod1 = Sanitize.ar(LeakDC.ar(InFeedback.ar(inZ1, 1))).clip2(1.0);
        mod4 = Sanitize.ar(LeakDC.ar(InFeedback.ar(inZ4, 1))).clip2(1.0);
        ReplaceOut.ar(outMod, [mod1, mod4]);
        ReplaceOut.ar(inZ1, Silent.ar(1));
        ReplaceOut.ar(inZ4, Silent.ar(1));
        ReplaceOut.ar(stochBus, Silent.ar(2));
        ReplaceOut.ar(orgBus, Silent.ar(2));
        ReplaceOut.ar(masterBus, Silent.ar(2));
    }).add;

    // Shared MSEG Envelope Builder: supports Cycling (Looping) & One-Shot Sustain Modes
    ~makeZoneMSEG = { |msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, curves|
        var numSegs = sus.clip(0, 1).linlin(0, 1, 2, 7).round(1);
        var mLvls = In.kr(msegLvlBus, 7).clip(0.0, 1.0);
        var mTms  = In.kr(msegTimeBus, 7).clip(0.04, 4.0);
        var atkScale = atk.clip(0.05, 8.0);
        var rlsTime  = rls.clip(0.05, 10.0);
        var isCycle  = (cycle > 0.5);
        var lastLvl  = Select.kr(numSegs - 2, [mLvls[1], mLvls[2], mLvls[3], mLvls[4], mLvls[5], mLvls[6]]);
        var envLevels = [
            0.0,
            mLvls[0],
            mLvls[1],
            Select.kr(numSegs >= 3, [lastLvl, mLvls[2]]),
            Select.kr(numSegs >= 4, [lastLvl, mLvls[3]]),
            Select.kr(numSegs >= 5, [lastLvl, mLvls[4]]),
            Select.kr(numSegs >= 6, [lastLvl, mLvls[5]]),
            Select.kr(numSegs >= 7, [lastLvl, mLvls[6]]),
            Select.kr(isCycle, [lastLvl, 0.0]),
            0.0
        ];
        var durs = [
            mTms[0] * atkScale,
            mTms[1] * atkScale,
            mTms[2] * atkScale * (numSegs >= 3),
            mTms[3] * atkScale * (numSegs >= 4),
            mTms[4] * atkScale * (numSegs >= 5),
            mTms[5] * atkScale * (numSegs >= 6),
            mTms[6] * atkScale * (numSegs >= 7),
            Select.kr(isCycle, [0.0, rlsTime * 0.35]),
            rlsTime
        ];
        var reTrigPulse = Trig1.kr(retrig + Changed.kr(isCycle) + Changed.kr(numSegs), ControlDur.ir);
        var effGate = Select.kr(gate > 0, [gate, gate * (1.0 - reTrigPulse)]);
        EnvGen.kr(
            Env(envLevels, durs, curves ++ [-4], releaseNode: 8, loopNode: Select.kr(isCycle, [-99, 0])),
            gate: effGate,
            doneAction: 2
        );
    };

    SynthDef(\z1_GendyWalk, {
        arg out, modInBus, modOutBus, msegLvlBus, msegTimeBus, freq=110, gate=1, retrig=0, cycle=1,
            vol=0.22, pan= -0.75, mute=0, lpf=4500, rq=0.3, hpf=40,
            atk=0.6, dec=0.35, sus=0.65, rls=2.0, uniqueFx=0, xmod=0;
        var lagFreq, modPair, fmMod, modFreq, minF, maxF, env;
        var uRand, alpha, expPres, distParam, gendyL, gendyR, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        fmMod = (modPair[1] * xmod.clip(0, 1) * 1.5).clip(-0.75, 2.0);
        lagFreq = Lag.kr(freq.clip(20, 4000), 0.25);
        modFreq = (lagFreq * (1 + fmMod)).clip(24, 8000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [-3, 2, -2, 3, -4, 2, -2, -4]);

        uRand = LFNoise2.kr(0.4 + (dec.clip(0, 1) * 2.5)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        distParam = uniqueFx.clip(0, 1).linlin(0, 1, 0.15, 0.85);
        minF = (modFreq * (0.98 - (uniqueFx.clip(0, 1) * 0.12))).clip(20, 7500);
        maxF = (modFreq * (1.02 + (uniqueFx.clip(0, 1) * 0.12))).clip(minF + 2, 12000);

        gendyL = Gendy1.ar(1, 1, distParam, distParam, minF, maxF, 0.15 + (uniqueFx * 0.4), 0.1 + (uniqueFx * 0.35), 10);
        gendyR = Gendy1.ar(1, 1, distParam, distParam, minF * 0.997, maxF * 1.003, 0.15 + (uniqueFx * 0.4), 0.1 + (uniqueFx * 0.35), 10);
        sig = Sanitize.ar([gendyL, gendyR]) * 0.5;

        Out.ar(modOutBus, Sanitize.ar((sig[0] + sig[1]) * 0.5 * env));

        sig = RLPF.ar(HPF.ar(sig, hpf.clip(25, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.42));
    }).add;

    SynthDef(\z2_PoissonCloud, {
        arg out, modInBus, msegLvlBus, msegTimeBus, freq=440, gate=1, retrig=0, cycle=1,
            vol=0.05, pan= -0.45, mute=0, lpf=12000, rq=0.25, hpf=350,
            atk=0.3, dec=0.55, sus=0.85, rls=1.5, uniqueFx=0, xmod=0, xmodBal=0.5;
        var modPair, modSig, modFreq, env;
        var uRand, alpha, expPres, lambda, dustTrig, ringSig, gendyAir, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        modSig = SelectX.ar(xmodBal.clip(0, 1), [modPair[0], modPair[1]]);
        modFreq = (freq.clip(30, 8000) * (2 ** (modSig * xmod.clip(0, 1) * 1.8))).clip(40, 12000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [3, -3, 4, -2, 3, -4, 2, -4]);

        uRand = LFNoise2.kr(0.8 + (dec.clip(0, 1) * 3.5)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        lambda = 4 + (uniqueFx.clip(0, 1) * 38);
        dustTrig = Dust2.ar(lambda ! 2);
        ringSig = Ringz.ar(dustTrig * 0.12, modFreq * [1, 1.498], 0.06 + (uniqueFx.clip(0, 1) * 0.18));
        gendyAir = Gendy3.ar(1, 1, 0.4, 0.4, modFreq * [1, 1.003], 0.1 + (uniqueFx.clip(0, 1) * 0.35), 0.1, 8) * 0.3;
        sig = Sanitize.ar(ringSig + gendyAir).tanh;
        sig = RLPF.ar(HPF.ar(sig, hpf.clip(25, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.38));
    }).add;

    SynthDef(\z3_LyraFM, {
        arg out, modInBus, msegLvlBus, msegTimeBus, freq=220, gate=1, retrig=0, cycle=1,
            vol=0.20, pan= -0.15, mute=0, lpf=6500, rq=0.35, hpf=120,
            atk=0.9, dec=0.25, sus=0.50, rls=2.5, uniqueFx=0, xmod=0, xmodBal=0.5;
        var modPair, modSig, modFreq, env;
        var uRand, alpha, expPres, fbIn, oscA, oscB, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        modSig = SelectX.ar(xmodBal.clip(0, 1), [modPair[0], modPair[1]]);
        modFreq = (freq.clip(25, 6000) * (2 ** (modSig * xmod.clip(0, 1) * 1.6))).clip(25, 12000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [-2, 2, -3, 3, -2, 2, -2, -4]);

        uRand = LFNoise2.kr(0.3 + (dec.clip(0, 1) * 2.0)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        fbIn = Sanitize.ar(LocalIn.ar(2)).clip2(1.0);
        oscA = SinOscFB.ar((modFreq * (1 + (fbIn[1] * uniqueFx.clip(0, 1) * 0.65))).clip(20, 16000), 0.25 + (uniqueFx.clip(0, 1) * 0.75));
        oscB = VarSaw.ar(((modFreq * 1.498) * (1 + (oscA * uniqueFx.clip(0, 1) * 0.5))).clip(20, 16000), 0, 0.3 + (uniqueFx.clip(0, 1) * 0.4));
        LocalOut.ar(Sanitize.ar([oscA, oscB]));

        sig = [oscA + (oscB * 0.5), oscB + (oscA * 0.5)] * 0.45;
        sig = RLPF.ar(HPF.ar(sig, hpf.clip(25, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.42));
    }).add;

    SynthDef(\z4_ElmyraSub, {
        arg out, modInBus, modOutBus, msegLvlBus, msegTimeBus, freq=65.4, gate=1, retrig=0, cycle=1,
            vol=0.25, pan=0.15, mute=0, lpf=1800, rq=0.4, hpf=25,
            atk=1.2, dec=0.20, sus=0.35, rls=3.0, uniqueFx=0, xmod=0;
        var lagFreq, modPair, fmMod, modFreq, env;
        var uRand, alpha, expPres, rawOsc, folded, crushed, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        fmMod = (modPair[0] * xmod.clip(0, 1) * 1.4).clip(-0.75, 2.0);
        lagFreq = Lag.kr(freq.clip(18, 2000), 0.18);
        modFreq = (lagFreq * (1 + fmMod)).clip(18, 6000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [-3, 2, -2, 2, -3, 3, -2, -4]);

        uRand = LFNoise2.kr(0.25 + (dec.clip(0, 1) * 1.5)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        rawOsc = LFTri.ar(modFreq * [1, 1.002]) + (Pulse.ar(modFreq * 0.5, 0.5) * 0.6);
        folded = Fold.ar(rawOsc * (1 + (uniqueFx.clip(0, 1) * 4.5)), -0.8, 0.8);
        crushed = Latch.ar(folded, Impulse.ar((SampleRate.ir / (1 + (uniqueFx.clip(0, 1) * 12))).clip(800, 48000)));
        sig = SelectX.ar(uniqueFx.clip(0, 1), [rawOsc * 0.6, crushed]);

        Out.ar(modOutBus, Sanitize.ar((sig[0] + sig[1]) * 0.5 * env));

        sig = RLPF.ar(HPF.ar(sig, hpf.clip(20, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.45));
    }).add;

    SynthDef(\z5_GlissSwarm, {
        arg out, modInBus, msegLvlBus, msegTimeBus, freq=330, gate=1, retrig=0, cycle=1,
            vol=0.18, pan=0.45, mute=0, lpf=8000, rq=0.25, hpf=180,
            atk=0.8, dec=0.40, sus=0.70, rls=2.2, uniqueFx=0, xmod=0, xmodBal=0.5;
        var modPair, modSig, modFreq, env;
        var uRand, alpha, expPres, glissWalk, swarm, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        modSig = SelectX.ar(xmodBal.clip(0, 1), [modPair[0], modPair[1]]);
        modFreq = (freq.clip(30, 6000) * (2 ** (modSig * xmod.clip(0, 1) * 1.8))).clip(30, 10000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [2, -2, 3, -3, 2, -2, 3, -4]);

        uRand = LFNoise2.kr(0.5 + (dec.clip(0, 1) * 2.5)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        glissWalk = LFNoise2.kr([0.2, 0.27, 0.33]).exprange(
            1 - (uniqueFx.clip(0, 1) * 0.30), 1 + (uniqueFx.clip(0, 1) * 0.45)
        );
        swarm = Gendy3.ar(
            ampdist: 1, durdist: 1, adparam: 0.35, ddparam: 0.35,
            freq: (modFreq * [0.996, 1.004, 1.498] * glissWalk).clip(30, 14000),
            ampscale: 0.12 + (uniqueFx.clip(0, 1) * 0.3), durscale: 0.08 + (uniqueFx.clip(0, 1) * 0.25), initCPs: 7
        );
        sig = Splay.ar(Sanitize.ar(swarm), 0.8);
        sig = RLPF.ar(HPF.ar(sig, hpf.clip(25, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.40));
    }).add;

    SynthDef(\z6_LehmerTekton, {
        arg out, modInBus, msegLvlBus, msegTimeBus, freq=520, gate=1, retrig=0, cycle=1,
            vol=0.04, pan=0.75, mute=0, lpf=14000, rq=0.2, hpf=500,
            atk=0.25, dec=0.65, sus=1.00, rls=1.2, uniqueFx=0, xmod=0, xmodBal=0.5;
        var modPair, modSig, modFreq, minF, maxF, env;
        var uRand, alpha, expPres, gendyExc, combSig, sig;

        modPair = Sanitize.ar(In.ar(modInBus, 2));
        modSig = SelectX.ar(xmodBal.clip(0, 1), [modPair[0], modPair[1]]);
        modFreq = (freq.clip(40, 8000) * (2 ** (modSig * xmod.clip(0, 1) * 2.0))).clip(45, 12000);

        env = ~makeZoneMSEG.value(msegLvlBus, msegTimeBus, atk, sus, rls, gate, retrig, cycle, [-4, 4, -3, 3, -4, 4, -2, -4]);

        uRand = LFNoise2.kr(0.9 + (dec.clip(0, 1) * 3.5)).range(0.08, 0.98);
        alpha = dec.clip(0, 1).linlin(0, 1, 2.5, 0.65);
        expPres = ((-1 * uRand.log) / alpha).clip(0.15, 1.6);
        expPres = SelectX.kr(dec.clip(0, 1), [DC.kr(1.0), expPres]);

        minF = (modFreq * 0.85).clip(35, 9000);
        maxF = (modFreq * 1.20).clip(minF + 5, 14000);
        gendyExc = Gendy2.ar(
            ampdist: 1, durdist: 1, adparam: 0.4 + (uniqueFx.clip(0, 1) * 0.45), ddparam: 0.3 + (uniqueFx.clip(0, 1) * 0.5),
            minfreq: minF, maxfreq: maxF,
            ampscale: 0.25, durscale: 0.18, initCPs: 8,
            a: 1.15 + (uniqueFx.clip(0, 1) * 8.0), c: 0.15 + (uniqueFx.clip(0, 1) * 3.0)
        );
        gendyExc = Sanitize.ar(gendyExc).clip2(1.0);
        combSig = CombC.ar(gendyExc ! 2, 0.05, (modFreq * [1, 1.007]).reciprocal.clip(0.0002, 0.04), 0.12 + (uniqueFx.clip(0, 1) * 0.85));
        sig = Sanitize.ar(combSig * 0.35).tanh;
        sig = RLPF.ar(HPF.ar(sig, hpf.clip(25, 16000)), lpf.clip(40, 18000), rq.clip(0.1, 1.0));
        sig = Sanitize.ar(sig).clip2(1.5);
        Out.ar(out, Balance2.ar(sig[0], sig[1], pan.clip(-1, 1), env * expPres * vol.clip(0, 1) * (1 - mute) * 0.38));
    }).add;

    SynthDef(\fx_Stochastic, { arg in, out, delTime=0.38, delFb=0.45, delMix=0.0;
        var sig, localFb, modTime, delayed;
        sig = Sanitize.ar(In.ar(in, 2));
        localFb = Sanitize.ar(LocalIn.ar(2)).clip2(1.0);
        modTime = (delTime.clip(0.01, 1.9) + (Amplitude.kr(localFb) * 0.03 * delFb.clip(0, 0.95))).clip(0.01, 1.95);
        delayed = DelayC.ar(sig + (localFb.reverse * delFb.clip(0, 0.92)), 2.0, [modTime[0], (modTime[1] * 1.18).clip(0.01, 1.95)]);
        delayed = Sanitize.ar(delayed * 1.1).tanh;
        LocalOut.ar(delayed);
        sig = SelectX.ar(delMix.clip(0, 1), [sig, delayed]);
        Out.ar(out, Sanitize.ar(sig));
    }).add;

    SynthDef(\fx_Organismic, { arg in, out, combMix=0.0, verbDec=0.75, verbMix=0.0;
        var sig, combs;
        sig = Sanitize.ar(In.ar(in, 2));
        combs = Mix.fill(4, { |i|
            CombL.ar(sig, 0.05, (55 * (i + 1) * [1, 1.004]).reciprocal, 0.5) * 0.18
        });
        sig = SelectX.ar(combMix.clip(0, 1), [sig, Sanitize.ar(sig + combs).tanh]);
        sig = FreeVerb2.ar(sig[0], sig[1], verbMix.clip(0, 1), verbDec.clip(0.1, 0.98), 0.35);
        Out.ar(out, Sanitize.ar(sig));
    }).add;

    SynthDef(\fx_Master, { arg in, out, expDepth=0.0, lpf=18500, lim=0.95, drive=0.0;
        var sig, uGlobal, expMod, ceil;
        sig = Sanitize.ar(In.ar(in, 2)) * 0.65;
        uGlobal = LFNoise2.kr(0.35).range(0.08, 0.99);
        expMod = ((-1 * uGlobal.log) / 1.4).clip(0.2, 1.5);
        sig = sig * SelectX.kr(expDepth.clip(0, 1), [DC.kr(1.0), expMod]);
        sig = LPF.ar(LeakDC.ar(sig), lpf.clip(40, 19500));
        sig = (sig * (1 + (drive.clip(0, 1) * 5.0))).tanh / (1 + (drive.clip(0, 1) * 2.0));
        sig = Compander.ar(sig, sig, thresh: 0.45, slopeBelow: 1.0, slopeAbove: 0.35, clampTime: 0.005, relaxTime: 0.12);
        ceil = lim.clip(0.2, 0.92);
        sig = Limiter.ar(Sanitize.ar(sig), ceil, 0.01).clip2(ceil);
        ReplaceOut.ar(out, Sanitize.ar(sig));
    }).add;

    s.sync;

    ~modBridgeSynth = Synth(\lyra_ModBridge, [
        \inZ1, ~modRawBusZ1, \inZ4, ~modRawBusZ4, \outMod, ~crossModBus,
        \stochBus, ~stochBus, \orgBus, ~orgBus, \masterBus, ~masterBus
    ], ~synthGroup, \addToHead);

    ~stochFx = Synth(\fx_Stochastic, [
        \in, ~stochBus, \out, ~masterBus,
        \delTime, ~buses.stochDelTime.asMap, \delFb, ~buses.stochDelFb.asMap, \delMix, ~buses.stochDelMix.asMap
    ], ~fxGroup, \addToTail);

    ~orgFx = Synth(\fx_Organismic, [
        \in, ~orgBus, \out, ~masterBus,
        \combMix, ~buses.orgCombMix.asMap, \verbDec, ~buses.orgVerbDec.asMap, \verbMix, ~buses.orgVerbMix.asMap
    ], ~fxGroup, \addToTail);

    ~masterFx = Synth(\fx_Master, [
        \in, ~masterBus, \out, 0,
        \expDepth, ~buses.masterExpDepth.asMap, \lpf, ~buses.masterLpf.asMap,
        \lim, ~buses.masterLim.asMap, \drive, ~buses.masterDrive.asMap
    ], ~masterGroup, \addToTail);

    ~notes = Array.fill(6, { Array.newClear(128) });
    ~activeVoiceQueue = Array.fill(6, { List.new });
    ~maxZonePoly = 3;
    ~monoSynths = Array.newClear(6);
    ~monoNotes = Array.newClear(6);
    ~liveNodes = IdentitySet.new;
    ~synthNames = [\z1_GendyWalk, \z2_PoissonCloud, \z3_LyraFM, \z4_ElmyraSub, \z5_GlissSwarm, \z6_LehmerTekton];
    ~fxKeys = [\fxZ1, \fxZ2, \fxZ3, \fxZ4, \fxZ5, \fxZ6];
    ~targetBuses = [~stochBus, ~stochBus, ~orgBus, ~orgBus, ~orgBus, ~stochBus];

    ~safeSet = { |node ... args|
        if(node.notNil and: { ~liveNodes.includes(node) }) {
            s.listSendBundle(nil, [
                [\error, -1],
                node.setMsg(*args),
                [\error, -2]
            ]);
        };
    };

    ~safeRelease = { |node, relTime = nil|
        if(node.notNil and: { ~liveNodes.includes(node) }) {
            var gateVal = if(relTime.notNil, { -1.0 - relTime.max(0.02) }, { 0.0 });
            ~liveNodes.remove(node);
            s.listSendBundle(nil, [
                [\error, -1],
                node.setMsg(\gate, gateVal),
                [\error, -2]
            ]);
        };
    };

    // Recomputes effective mute bus state per zone from individual Mute + Solo states
    ~updateMuteAndSolo = {
        var anySolo = (1..6).any { |idx| ~ccVals[("solo" ++ idx).asSymbol] > 0.5 };
        (1..6).do { |idx|
            var mKey = ("mute" ++ idx).asSymbol;
            var sKey = ("solo" ++ idx).asSymbol;
            var isMuted = (~ccVals[mKey] > 0.5);
            var isSoloed = (~ccVals[sKey] > 0.5);
            var effectiveMute = if(anySolo, {
                if(isSoloed, 0.0, 1.0)
            }, {
                if(isMuted, 1.0, 0.0)
            });
            if(~buses[mKey].notNil) { ~buses[mKey].set(effectiveMute) };
        };
    };

    ~spawnVoice = { |zIdx, noteNum|
        var pref, freq, args, newSynth, oldest;
        pref = (zIdx + 1).asString;
        freq = noteNum.midicps;
        ~zoneLastPitch[zIdx] = noteNum;

        args = [
            \out, ~targetBuses[zIdx],
            \modInBus, ~crossModBus,
            \msegLvlBus, ~msegLevelBuses[zIdx].index,
            \msegTimeBus, ~msegTimeBuses[zIdx].index,
            \freq, freq, \gate, 1,
            \retrig, ~buses[("retrig"++pref).asSymbol].asMap,
            \cycle, ~buses[("cycle"++pref).asSymbol].asMap,
            \uniqueFx, ~buses[~fxKeys[zIdx]].asMap,
            \xmod, ~buses[("xmod"++pref).asSymbol].asMap,
            \xmodBal, ~buses.xmodBal.asMap,
            \vol, ~buses[("vol"++pref).asSymbol].asMap,
            \pan, ~buses[("pan"++pref).asSymbol].asMap,
            \mute, ~buses[("mute"++pref).asSymbol].asMap,
            \lpf, ~buses[("lpf"++pref).asSymbol].asMap,
            \rq, ~buses[("rq"++pref).asSymbol].asMap,
            \hpf, ~buses[("hpf"++pref).asSymbol].asMap,
            \atk, ~buses[("atk"++pref).asSymbol].asMap,
            \dec, ~buses[("dec"++pref).asSymbol].asMap,
            \sus, ~buses[("sus"++pref).asSymbol].asMap,
            \rls, ~buses[("rls"++pref).asSymbol].asMap
        ];

        if(zIdx == 0) { args = args ++ [\modOutBus, ~modRawBusZ1] };
        if(zIdx == 3) { args = args ++ [\modOutBus, ~modRawBusZ4] };

        if((zIdx == 0) or: { zIdx == 3 }) {
            if(~monoSynths[zIdx].isNil or: { ~liveNodes.includes(~monoSynths[zIdx]).not }) {
                newSynth = Synth(~synthNames[zIdx], args, target: ~synthGroup, addAction: \addToTail);
                ~liveNodes.add(newSynth);
                ~monoSynths[zIdx] = newSynth;
                newSynth.onFree({
                    ~liveNodes.remove(newSynth);
                    if(~monoSynths.notNil and: { ~monoSynths[zIdx] === newSynth }) {
                        ~monoSynths[zIdx] = nil;
                    };
                });
            } {
                ~safeSet.value(~monoSynths[zIdx], \freq, freq, \gate, 1);
            };
            ~monoNotes[zIdx] = noteNum;
        } {
            if(~notes[zIdx][noteNum].notNil) {
                ~notes[zIdx][noteNum].do { |oldSyn|
                    ~activeVoiceQueue[zIdx].remove(oldSyn);
                    ~safeRelease.value(oldSyn, 0.05);
                };
                ~notes[zIdx][noteNum] = nil;
            };
            while { ~activeVoiceQueue[zIdx].size >= ~maxZonePoly } {
                oldest = ~activeVoiceQueue[zIdx].removeAt(0);
                if(oldest.notNil) {
                    ~notes[zIdx].do { |synList, nIdx|
                        if(synList.notNil and: { synList.includes(oldest) }) {
                            synList.remove(oldest);
                            if(synList.isEmpty) { ~notes[zIdx][nIdx] = nil };
                        };
                    };
                    ~safeRelease.value(oldest, 0.08);
                };
            };
            newSynth = Synth(~synthNames[zIdx], args, target: ~synthGroup, addAction: \addToTail);
            ~liveNodes.add(newSynth);
            ~notes[zIdx][noteNum] = ~notes[zIdx][noteNum].add(newSynth);
            ~activeVoiceQueue[zIdx].add(newSynth);
            newSynth.onFree({
                ~liveNodes.remove(newSynth);
                if(~activeVoiceQueue.notNil and: { ~activeVoiceQueue[zIdx].notNil }) {
                    ~activeVoiceQueue[zIdx].remove(newSynth);
                };
                if(~notes.notNil and: { ~notes[zIdx].notNil } and: { ~notes[zIdx][noteNum].notNil }) {
                    ~notes[zIdx][noteNum].remove(newSynth);
                    if(~notes[zIdx][noteNum].isEmpty) { ~notes[zIdx][noteNum] = nil };
                };
            });
        };
    };

    ~releaseZone = { |zIdx|
        if((zIdx == 0) or: { zIdx == 3 }) {
            if(~monoSynths[zIdx].notNil) {
                ~safeRelease.value(~monoSynths[zIdx]);
                ~monoSynths[zIdx] = nil;
            };
        } {
            ~notes[zIdx].do { |synths, n|
                if(synths.notNil) {
                    synths.do { |syn| ~safeRelease.value(syn) };
                    ~notes[zIdx][n] = nil;
                };
            };
            ~activeVoiceQueue[zIdx].clear;
        };
    };

    // Full audio panic & feedback quenching function
    ~panicFunc = {
        6.do { |zIdx|
            var pref = (zIdx + 1).asString;
            ~ccVals[("hold" ++ pref).asSymbol] = 0.0;
            if(~buses[("hold" ++ pref).asSymbol].notNil) { ~buses[("hold" ++ pref).asSymbol].set(0.0) };
            ~releaseZone.value(zIdx);
        };
        if(~buses.stochDelFb.notNil) { ~buses.stochDelFb.set(0.0); ~ccVals[\stochDelFb] = 0.0 };
        if(~buses.stochDelMix.notNil) { ~buses.stochDelMix.set(0.0); ~ccVals[\stochDelMix] = 0.0 };
        if(~buses.orgCombMix.notNil) { ~buses.orgCombMix.set(0.0); ~ccVals[\orgCombMix] = 0.0 };
        "PANIC: Voices released and delay loops quenched.".postln;
    };

    // Snapshot Morpher Data Structures & Functions
    ~snapshots = Array.newClear(4);
    ~excludeFromMorph = [
        \min1, \min2, \min3, \min4, \min5, \min6,
        \max1, \max2, \max3, \max4, \max5, \max6,
        \mute1, \mute2, \mute3, \mute4, \mute5, \mute6,
        \solo1, \solo2, \solo3, \solo4, \solo5, \solo6,
        \cycle1, \cycle2, \cycle3, \cycle4, \cycle5, \cycle6,
        \hold1, \hold2, \hold3, \hold4, \hold5, \hold6,
        \retrig1, \retrig2, \retrig3, \retrig4, \retrig5, \retrig6,
        \conductor, \morph, \morphX, \morphY, \panic
    ];

    ~expBlend = { |a, b, frac|
        var safeA = a.max(0.001), safeB = b.max(0.001);
        safeA * ((safeB / safeA) ** frac.clip(0.0, 1.0));
    };

    ~isExpKey = { |key| key.asString.matchRegexp("lpf|hpf|rq|atk|rls|stochDelTime") };

    ~saveSnapshot = { |slotIdx|
        ~snapshots[slotIdx] = (
            name: "User State " ++ (slotIdx + 1),
            ccVals: ~ccVals.copy,
            msegShapes: ~msegShapes.deepCopy,
            msegTimes: ~msegTimes.deepCopy
        );
        ("[Snapshot Morpher] Saved live state to Slot S" ++ (slotIdx + 1)).postln;
    };

    ~randomizeSnapshotSlot = { |slotIdx|
        var newCC = ~ccVals.copy;
        var newShapes, newTimes;

        6.do { |zIdx|
            var pref = (zIdx + 1).asString;
            newCC[("vol"++pref).asSymbol] = if((zIdx == 1) or: { zIdx == 5 }, { rrand(0.02, 0.08) }, { rrand(0.14, 0.28) });
            newCC[("pan"++pref).asSymbol] = rrand(-0.85, 0.85);
            newCC[("lpf"++pref).asSymbol] = exprand(600, 16500);
            newCC[("hpf"++pref).asSymbol] = if((zIdx == 0) or: { zIdx == 3 }, { exprand(25, 110) }, { exprand(90, 650) });
            newCC[("rq"++pref).asSymbol]  = exprand(0.15, 0.65);
            newCC[("atk"++pref).asSymbol] = exprand(0.12, 2.40);
            newCC[("dec"++pref).asSymbol] = rrand(0.15, 0.90);
            newCC[("sus"++pref).asSymbol] = rrand(0.25, 1.00);
            newCC[("rls"++pref).asSymbol] = exprand(0.60, 4.50);
            newCC[~fxKeys[zIdx]]          = rrand(0.05, 0.85);
            newCC[("xmod"++pref).asSymbol] = (exprand(0.02, 0.75) - 0.02).clip(0.0, 0.75);
        };

        newCC[\xmodBal]        = rrand(0.1, 0.9);
        newCC[\stochDelTime]   = exprand(0.06, 1.25);
        newCC[\stochDelFb]     = rrand(0.25, 0.85);
        newCC[\stochDelMix]    = rrand(0.05, 0.55);
        newCC[\orgCombMix]     = rrand(0.05, 0.60);
        newCC[\orgVerbDec]     = rrand(0.50, 0.94);
        newCC[\orgVerbMix]     = rrand(0.15, 0.65);
        newCC[\masterExpDepth] = rrand(0.10, 0.80);
        newCC[\masterLpf]      = exprand(5500, 19000);
        newCC[\masterDrive]    = rrand(0.05, 0.50);

        newShapes = Array.fill(6, { [0.0] ++ Array.fill(7, { rrand(0.08, 0.98) }) ++ [0.0] });
        newTimes  = Array.fill(6, { Array.fill(7, { exprand(0.08, 1.35) }) ++ [1.0] });

        ~snapshots[slotIdx] = (
            name: "Xenakis Rand S" ++ (slotIdx + 1),
            ccVals: newCC,
            msegShapes: newShapes,
            msegTimes: newTimes
        );
        ("[Snapshot Morpher] Generated stochastic state in Slot S" ++ (slotIdx + 1)).postln;
    };

    // Factory Defaults for Slots 0..3
    ~saveSnapshot.value(0);
    ~snapshots[1] = (
        name: "Cauchy / Lyra FM",
        ccVals: ~ccVals.copy.putAll((fxZ1: 0.45, fxZ3: 0.65, xmod1: 0.25, xmod3: 0.50, stochDelMix: 0.35, orgVerbMix: 0.40)),
        msegShapes: Array.fill(6, { [0.0, 0.30, 0.95, 0.20, 0.85, 0.40, 1.00, 0.60, 0.0] }),
        msegTimes:  Array.fill(6, { [0.18, 0.35, 0.22, 0.50, 0.28, 0.40, 0.30, 1.0] })
    );
    ~snapshots[2] = (
        name: "Elmyra Cathedral",
        ccVals: ~ccVals.copy.putAll((lpf1: 1800, fxZ4: 0.85, xmod1: 0.60, stochDelTime: 0.72, orgCombMix: 0.65, orgVerbDec: 0.92)),
        msegShapes: Array.fill(6, { [0.0, 1.00, 0.80, 0.30, 0.90, 0.75, 0.25, 0.95, 0.0] }),
        msegTimes:  Array.fill(6, { [0.80, 1.40, 0.95, 1.20, 0.85, 1.50, 0.90, 1.0] })
    );
    ~snapshots[3] = (
        name: "Gendy Storm",
        ccVals: ~ccVals.copy.putAll((atk1: 0.18, dec1: 0.85, fxZ6: 0.85, xmod6: 0.80, stochDelFb: 0.82, masterDrive: 0.60)),
        msegShapes: Array.fill(6, { [0.0, 0.95, 0.10, 0.90, 0.15, 0.85, 0.10, 1.00, 0.0] }),
        msegTimes:  Array.fill(6, { [0.08, 0.14, 0.09, 0.18, 0.11, 0.15, 0.10, 1.0] })
    );

    ~morphSnapshots1D = { |pos|
        var scaled = pos.clip(0.0, 1.0) * 3.0;
        var idxA = scaled.floor.asInteger.clip(0, 2);
        var idxB = (idxA + 1).clip(1, 3);
        var frac = scaled - idxA;
        var snapA = ~snapshots[idxA], snapB = ~snapshots[idxB];

        ~ccVals[\morph] = pos.clip(0.0, 1.0);
        case
            { idxA == 0 } { ~ccVals[\morphX] = frac; ~ccVals[\morphY] = 0.0 }
            { idxA == 1 } { ~ccVals[\morphX] = 1.0 - frac; ~ccVals[\morphY] = frac }
            { idxA == 2 } { ~ccVals[\morphX] = frac; ~ccVals[\morphY] = 1.0 };

        if(snapA.notNil and: { snapB.notNil }) {
            snapA[\ccVals].keysValuesDo { |key, valA|
                var valB, interp;
                if(~excludeFromMorph.includes(key).not) {
                    valB = snapB[\ccVals][key];
                    if(valA.notNil and: { valB.notNil }) {
                        interp = if(~isExpKey.value(key), { ~expBlend.value(valA, valB, frac) }, { valA.blend(valB, frac) });
                        ~ccVals[key] = interp;
                        if(~buses[key].notNil) { ~buses[key].set(interp) };
                    };
                };
            };
            6.do { |zIdx|
                var lvlsA = snapA[\msegShapes][zIdx], lvlsB = snapB[\msegShapes][zIdx];
                var tmsA = snapA[\msegTimes][zIdx], tmsB = snapB[\msegTimes][zIdx];
                var newLvls = Array.fill(7, { |i| lvlsA[i + 1].blend(lvlsB[i + 1], frac) });
                var newTms  = Array.fill(7, { |i| ~expBlend.value(tmsA[i], tmsB[i], frac) });
                ~msegShapes[zIdx] = [0.0] ++ newLvls ++ [0.0];
                ~msegTimes[zIdx]  = newTms ++ [1.0];
                ~msegLevelBuses[zIdx].setn(newLvls);
                ~msegTimeBuses[zIdx].setn(newTms);
            };
        };
    };
    ~morphSnapshots = ~morphSnapshots1D;

    ~morphSnapshots2D = { |xPos, yPos|
        var x = xPos.clip(0.0, 1.0), y = yPos.clip(0.0, 1.0);
        var s1 = ~snapshots[0], s2 = ~snapshots[1], s3 = ~snapshots[2], s4 = ~snapshots[3];
        ~ccVals[\morphX] = x; ~ccVals[\morphY] = y;
        ~ccVals[\morph]  = ((x + (y * 2.0)) / 3.0).clip(0.0, 1.0);

        if(s1.notNil and: { s2.notNil } and: { s3.notNil } and: { s4.notNil }) {
            s1[\ccVals].keysValuesDo { |key, v1|
                var v2, v3, v4, topVal, botVal, finalVal;
                if(~excludeFromMorph.includes(key).not) {
                    v2 = s2[\ccVals][key]; v3 = s3[\ccVals][key]; v4 = s4[\ccVals][key];
                    if(v1.notNil and: { v2.notNil } and: { v3.notNil } and: { v4.notNil }) {
                        if(~isExpKey.value(key)) {
                            topVal = ~expBlend.value(v1, v2, x);
                            botVal = ~expBlend.value(v3, v4, x);
                            finalVal = ~expBlend.value(topVal, botVal, y);
                        } {
                            topVal = v1.blend(v2, x);
                            botVal = v3.blend(v4, x);
                            finalVal = topVal.blend(botVal, y);
                        };
                        ~ccVals[key] = finalVal;
                        if(~buses[key].notNil) { ~buses[key].set(finalVal) };
                    };
                };
            };
            6.do { |zIdx|
                var l1 = s1[\msegShapes][zIdx], l2 = s2[\msegShapes][zIdx], l3 = s3[\msegShapes][zIdx], l4 = s4[\msegShapes][zIdx];
                var t1 = s1[\msegTimes][zIdx], t2 = s2[\msegTimes][zIdx], t3 = s3[\msegTimes][zIdx], t4 = s4[\msegTimes][zIdx];
                var newLvls = Array.fill(7, { |i|
                    var topL = l1[i + 1].blend(l2[i + 1], x);
                    var botL = l3[i + 1].blend(l4[i + 1], x);
                    topL.blend(botL, y);
                });
                var newTms = Array.fill(7, { |i|
                    var topT = ~expBlend.value(t1[i], t2[i], x);
                    var botT = ~expBlend.value(t3[i], t4[i], x);
                    ~expBlend.value(topT, botT, y);
                });
                ~msegShapes[zIdx] = [0.0] ++ newLvls ++ [0.0];
                ~msegTimes[zIdx]  = newTms ++ [1.0];
                ~msegLevelBuses[zIdx].setn(newLvls);
                ~msegTimeBuses[zIdx].setn(newTms);
            };
        };
    };

    ~exportSnapshots = { Dialog.savePanel({ |path| ~snapshots.writeArchive(path); ("Exported snapshots to: " + path).postln }) };
    ~importSnapshots = { Dialog.openPanel({ |path|
        var loaded = Object.readArchive(path);
        if(loaded.notNil and: { loaded.size == 4 }) {
            ~snapshots = loaded;
            ~morphSnapshots2D.value(~ccVals[\morphX], ~ccVals[\morphY]);
            ("Imported snapshots from: " + path).postln;
        };
    }) };

    // Achorripsis Stochastic Conductor (Poisson Macro-Triggers + Exponential Durations)
    ~achorLambda = 1.65; ~achorAlpha = 0.22; ~achorDriftStep = 0.015; ~achorMorphWalk = true;
    ~sampleExp = { |alpha| (-1.0 * rrand(0.001, 0.999).log) / alpha.max(0.01) };
    ~samplePoisson = { |lambda|
        var lLimit = exp(-1.0 * lambda), kCount = 0, pAcc = 1.0;
        while { pAcc > lLimit } { kCount = kCount + 1; pAcc = pAcc * rrand(0.0001, 1.0) };
        (kCount - 1).max(0);
    };

    ~toggleAchorripsisConductor = { |state|
        if(state > 0.5) {
            ~ccVals[\conductor] = 1.0;
            if(~achorMacroRoutine.notNil) { ~achorMacroRoutine.stop };
            ~achorMacroRoutine = Routine({
                loop {
                    var kEvents = ~samplePoisson.value(~achorLambda).clip(0, 6);
                    var zoneOrder = (0..5).scramble;
                    var activeCount = (0..5).count { |idx| ~ccVals[("hold" ++ (idx + 1)).asSymbol] > 0.5 };
                    if(kEvents == 0) {
                        var rIdx = 6.rand;
                        ~buses[("retrig" ++ (rIdx + 1)).asSymbol].set(1.0);
                        s.sched(0.06, { ~buses[("retrig" ++ (rIdx + 1)).asSymbol].set(0.0); nil });
                    } {
                        kEvents.do { |i|
                            var zIdx = zoneOrder[i], pref = (zIdx + 1).asString, holdKey = ("hold" ++ pref).asSymbol;
                            var isHeld = (~ccVals[holdKey] > 0.5);
                            var latchProb = case { activeCount <= 1 } { 0.85 } { activeCount >= 5 } { 0.25 } { 0.58 };
                            if(latchProb.coin) {
                                var pBounds = ~achorPitchBounds[zIdx];
                                var minN = max(pBounds[0], ~ccVals[("min" ++ pref).asSymbol]);
                                var maxN = min(pBounds[1], ~ccVals[("max" ++ pref).asSymbol]);
                                var lo = min(minN, maxN);
                                var hi = max(minN, maxN);
                                var step = [-12, -7, -5, -2, 0, 2, 5, 7, 12].choose;
                                var newPitch = (~zoneLastPitch[zIdx] + step).fold(lo, hi).round(1).asInteger;
                                ~ccVals[holdKey] = 1.0; ~buses[holdKey].set(1.0);
                                if((zIdx != 0) and: { zIdx != 3 } and: { isHeld } and: { 0.65.coin }) { ~releaseZone.value(zIdx) };
                                ~spawnVoice.value(zIdx, newPitch);
                                activeCount = activeCount + (if(isHeld, 0, 1));
                            } {
                                if(isHeld and: { activeCount > 1 }) {
                                    ~ccVals[holdKey] = 0.0; ~buses[holdKey].set(0.0);
                                    ~releaseZone.value(zIdx);
                                    activeCount = activeCount - 1;
                                };
                            };
                        };
                    };
                    ~sampleExp.value(~achorAlpha).clip(2.5, 16.0).wait;
                }
            }).play(SystemClock);

            if(~achorDriftRoutine.notNil) { ~achorDriftRoutine.stop };
            ~achorDriftRoutine = Routine({
                var vx = 0.009, vy = 0.007;
                var lvlVel = Array.fill(6, { Array.fill(7, { rrand(-0.007, 0.007) }) });
                var tmVel  = Array.fill(6, { Array.fill(7, { rrand(-0.010, 0.010) }) });
                loop {
                    if(~achorMorphWalk) {
                        var nx, ny;
                        vx = (vx + rrand(-0.0035, 0.0035)).clip(-0.018, 0.018);
                        vy = (vy + rrand(-0.0035, 0.0035)).clip(-0.018, 0.018);
                        nx = ~ccVals[\morphX] + vx; ny = ~ccVals[\morphY] + vy;
                        if((nx < 0.02) or: { nx > 0.98 }) { vx = vx * -0.9; nx = nx.fold(0.02, 0.98) };
                        if((ny < 0.02) or: { ny > 0.98 }) { vy = vy * -0.9; ny = ny.fold(0.02, 0.98) };
                        ~morphSnapshots2D.value(nx, ny);
                    };
                    6.do { |zIdx|
                        var newLvls = Array.fill(7, { |bIdx|
                            var cur = ~msegShapes[zIdx][bIdx + 1];
                            var v = (lvlVel[zIdx][bIdx] + rrand(-0.015, 0.015)).clip(-0.02, 0.02);
                            var nxt = cur + v;
                            if((nxt < 0.08) or: { nxt > 0.98 }) { v = v * -0.85; nxt = nxt.fold(0.08, 0.98) };
                            lvlVel[zIdx][bIdx] = v; ~msegShapes[zIdx][bIdx + 1] = nxt; nxt;
                        });
                        var newTms = Array.fill(7, { |bIdx|
                            var cur = ~msegTimes[zIdx][bIdx];
                            var v = (tmVel[zIdx][bIdx] + rrand(-0.012, 0.012)).clip(-0.03, 0.03);
                            var nxt = cur + v;
                            if((nxt < 0.08) or: { nxt > 1.80 }) { v = v * -0.85; nxt = nxt.fold(0.08, 1.80) };
                            tmVel[zIdx][bIdx] = v; ~msegTimes[zIdx][bIdx] = nxt; nxt;
                        });
                        ~msegLevelBuses[zIdx].setn(newLvls);
                        ~msegTimeBuses[zIdx].setn(newTms);
                    };
                    0.1.wait;
                }
            }).play(SystemClock);
        } {
            ~ccVals[\conductor] = 0.0;
            if(~achorMacroRoutine.notNil) { ~achorMacroRoutine.stop; ~achorMacroRoutine = nil };
            if(~achorDriftRoutine.notNil) { ~achorDriftRoutine.stop; ~achorDriftRoutine = nil };
        };
    };

    MIDIdef.cc(\xenakisMorph2DCC, { |val, num|
        var norm = val / 127.0;
        case
            { num == ~cc[\morph] }  { ~morphSnapshots1D.value(norm) }
            { num == ~cc[\morphX] } { ~morphSnapshots2D.value(norm, ~ccVals[\morphY]) }
            { num == ~cc[\morphY] } { ~morphSnapshots2D.value(~ccVals[\morphX], norm) }
            { num == ~cc[\conductor] } {
                var st = if(val > 63, 1.0, 0.0);
                if(st != ~ccVals[\conductor]) { ~toggleAchorripsisConductor.value(st) };
            };
    }, ccNum: [~cc[\morph], ~cc[\morphX], ~cc[\morphY], ~cc[\conductor]], srcID: ~myUid);

    MIDIdef.cc(\xenakisCC, { |val, num|
        var mapped = val / 127.0;
        ~cc.keysValuesDo { |key, ccNum|
            if(num == ccNum) {
                var kStr = key.asString, finalVal, zIdx;
                finalVal = case
                    { kStr.matchRegexp("lpf|hpf") } { mapped.linexp(0, 1, 25, 18000) }
                    { kStr.contains("rq") } { mapped.linexp(0, 1, 1.0, 0.1) }
                    { kStr.contains("pan") } { mapped.linlin(0, 1, -1.0, 1.0) }
                    { kStr.matchRegexp("atk|rls") } { mapped.linexp(0, 1, 0.05, 8.0) }
                    { kStr.matchRegexp("min|max") } { val }
                    { kStr.matchRegexp("mute|hold") } { (val > 63).asInteger }
                    { kStr.contains("retrig") } { (val > 63).asInteger }
                    { kStr.contains("Time") } { mapped.linexp(0, 1, 0.01, 1.95) }
                    { kStr.contains("masterLim") } { mapped.linlin(0, 1, 0.5, 0.98) }
                    { mapped };
                ~ccVals[key] = finalVal;
                if(kStr.contains("mute")) {
                    ~updateMuteAndSolo.value;
                } {
                    if(~buses[key].notNil) { ~buses[key].set(finalVal) };
                };
                if(kStr.contains("hold")) {
                    zIdx = kStr.last.digit - 1;
                    if(finalVal > 0.5) { ~spawnVoice.value(zIdx, ~zoneLastPitch[zIdx]) } { ~releaseZone.value(zIdx) };
                };
                if(kStr.contains("retrig") and: { finalVal > 0 }) {
                    s.sched(0.06, { if(~buses[key].notNil) { ~buses[key].set(0.0) }; nil });
                };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.noteOn(\xenakisOn, { |velRaw, noteNum|
        if((noteNum >= ~ccVals[\min1]) and: { noteNum <= ~ccVals[\max1] }) { ~spawnVoice.value(0, noteNum) };
        if((noteNum >= ~ccVals[\min2]) and: { noteNum <= ~ccVals[\max2] }) { ~spawnVoice.value(1, noteNum) };
        if((noteNum >= ~ccVals[\min3]) and: { noteNum <= ~ccVals[\max3] }) { ~spawnVoice.value(2, noteNum) };
        if((noteNum >= ~ccVals[\min4]) and: { noteNum <= ~ccVals[\max4] }) { ~spawnVoice.value(3, noteNum) };
        if((noteNum >= ~ccVals[\min5]) and: { noteNum <= ~ccVals[\max5] }) { ~spawnVoice.value(4, noteNum) };
        if((noteNum >= ~ccVals[\min6]) and: { noteNum <= ~ccVals[\max6] }) { ~spawnVoice.value(5, noteNum) };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\xenakisOff, { |vel, noteNum|
        6.do { |zIdx|
            var holdKey = ("hold" ++ (zIdx + 1)).asSymbol;
            if(~ccVals[holdKey] < 0.5) {
                if((zIdx == 0) or: { zIdx == 3 }) {
                    if((~monoNotes[zIdx] == noteNum) and: { ~monoSynths[zIdx].notNil }) {
                        ~safeRelease.value(~monoSynths[zIdx]);
                        ~monoSynths[zIdx] = nil;
                    };
                } {
                    if(~notes[zIdx][noteNum].notNil) {
                        ~notes[zIdx][noteNum].do { |syn|
                            ~activeVoiceQueue[zIdx].remove(syn);
                            ~safeRelease.value(syn);
                        };
                        ~notes[zIdx][noteNum] = nil;
                    };
                };
            };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\xenakisPanic, { |val|
        if(val > 0) { ~panicFunc.value };
    }, ccNum: ~cc[\panic], srcID: ~myUid);

    "Master Engine Fully Initialized.".postln;
});
)

// ==========================================
// STEP 4: PAGINATED GUI WITH 2D MORPH PAD & 2D MSEG
// ==========================================
(
defer {
    var makeZone, switchTab;
    var pages = Array.newClear(6);
    var tabButtons = Array.newClear(6);
    var envViews = Array.newClear(6);
    var morphPadView;
    var zoneNames = [
        "1: Gendy1 Walk", "2: Poisson Cloud", "3: Lyra Cross-FM",
        "4: Elmyra Folder", "5: Gliss Swarm", "6: Lehmer Tekton"
    ];
    var uniqueFxNames = [
        "Cauchy Mirror Warp", "Poisson Dust Density", "Lyra Cross-FM Total",
        "Elmyra Wavefold/Crush", "Glissando Tangents", "Lehmer Perturbation"
    ];
    var xmodLabels = [
        "Z4 -> Z1 Cross-FM", "Z1/Z4 -> Z2 Cross-FM", "Z1/Z4 -> Z3 Cross-FM",
        "Z1 -> Z4 Cross-FM", "Z1/Z4 -> Z5 Cross-FM", "Z1/Z4 -> Z6 Cross-FM"
    ];
    var uniqueFxKeys = [\fxZ1, \fxZ2, \fxZ3, \fxZ4, \fxZ5, \fxZ6];
    var screen, actualHeight, bounds, animPhase = 0.0;

    if(~xenWin.notNil and: { ~xenWin.isClosed.not }) { ~xenWin.close };
    ~ui = ();

    screen = Window.availableBounds;
    actualHeight = min(980, screen.height - 35);
    // Width set to 730 to prevent native vertical scrollbar overlapping controls
    bounds = Rect(0, 0, 730, actualHeight).center_(screen.center);

    ~xenWin = Window("ACHORRIPSIS-GENDYN // Master Synthesizer Control Interface", bounds, scroll: true);
    ~xenWin.view.background = Color.fromHexString("#14181D");

    ~tabContainer = CompositeView(~xenWin, Rect(15, 10, 680, 36)).decorator_(FlowLayout(Rect(0, 0, 680, 36), 0@0, 6@0));
    ~pagesContainer = CompositeView(~xenWin, Rect(15, 50, 680, 595));
    ~fxContainer = CompositeView(~xenWin, Rect(15, 650, 680, 305));

    switchTab = { |idx|
        pages.do { |p, i| if(p.notNil) { p.visible = (i == idx) } };
        tabButtons.do { |b, i|
            var textColor = if(i == idx, Color.black, Color.white);
            var bgColor = if(i == idx, Color.fromHexString("#E09F3E"), Color.gray(0.25));
            b.states_([[zoneNames[i], textColor, bgColor]]);
        };
    };

    zoneNames.do { |name, i|
        tabButtons[i] = Button(~tabContainer, 108@32)
            .states_([[name, Color.white, Color.gray(0.25)]])
            .font_(Font("Arial", 11, true))
            .action_({ switchTab.value(i) });
    };

    makeZone = { |name, idx, pageIndex, fxName, fxKey, xmLabel|
        var box, pref, kSize;
        var mKey, soloKey, cycleKey, holdKey, retrigKey, minKey, maxKey, vKey, pKey, hKey, lKey, rKey, aKey, dKey, sKey, rlsKey, xmKey;
        var rLabel, vLabel, uView;
        var cachedPts, dragNodeIdx, dragStartX, dragStartDur;

        pref = idx.asString;
        // Knob width adjusted to 70 to ensure all 8 knobs fit on one single row (no wrapping!)
        kSize = 70@84;
        cachedPts = List.new;
        dragNodeIdx = nil;
        dragStartX = 0.0;
        dragStartDur = 0.5;

        box = CompositeView(~pagesContainer, ~pagesContainer.bounds.moveTo(0, 0));
        box.background_(Color.fromHexString("#1E242B")).decorator_(FlowLayout(box.bounds, 14@10, 6@6)).visible_(false);
        pages[pageIndex] = box;

        mKey = ("mute"++pref).asSymbol;
        soloKey = ("solo"++pref).asSymbol;
        cycleKey = ("cycle"++pref).asSymbol;
        holdKey = ("hold"++pref).asSymbol;
        retrigKey = ("retrig"++pref).asSymbol;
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
        xmKey = ("xmod"++pref).asSymbol;

        // Header elements sized cleanly so all 6 fit on a single row without wrapping
        StaticText(box, 168@26).string_("ZONE " ++ name)
            .stringColor_(Color.fromHexString("#E09F3E")).font_(Font("Arial", 13, true));

        ~ui[holdKey] = Button(box, 102@26).states_([
            ["HOLD (CC " ++ ~cc[holdKey] ++ ")", Color.white, Color.fromHexString("#2B3A4A")],
            ["LATCHED", Color.black, Color.fromHexString("#4ECDC4")]
        ]).font_(Font("Arial", 9, true)).action_({ |b|
            ~ccVals[holdKey] = b.value; ~buses[holdKey].set(b.value);
            if(b.value > 0.5) { ~spawnVoice.value(pageIndex, ~zoneLastPitch[pageIndex]) } { ~releaseZone.value(pageIndex) };
        });

        ~ui[cycleKey] = Button(box, 96@26).states_([
            ["ENV: SUSTAIN", Color.white, Color.fromHexString("#2B3A4A")],
            ["ENV: CYCLING", Color.black, Color.fromHexString("#E09F3E")]
        ]).font_(Font("Arial", 9, true)).value_(~ccVals[cycleKey].asInteger).action_({ |b|
            ~ccVals[cycleKey] = b.value;
            ~buses[cycleKey].set(b.value);
            uView.refresh;
        });

        Button(box, 92@26).states_([["RE-SEED (" ++ ~cc[retrigKey] ++ ")", Color.white, Color.fromHexString("#3D5A80")]]).font_(Font("Arial", 9, true)).action_({
            var newLvls = Array.fill(7, { rrand(0.10, 1.0) });
            var newTms  = Array.fill(7, { exprand(0.12, 1.25) });
            ~msegShapes[pageIndex] = [0.0] ++ newLvls ++ [0.0];
            ~msegTimes[pageIndex]  = newTms ++ [1.0];
            ~msegLevelBuses[pageIndex].setn(newLvls);
            ~msegTimeBuses[pageIndex].setn(newTms);
            ~buses[retrigKey].set(1.0);
            AppClock.sched(0.06, { ~buses[retrigKey].set(0.0); nil });
            uView.refresh;
        });

        ~ui[soloKey] = Button(box, 80@26).states_([
            ["SOLO", Color.white, Color.gray(0.28)],
            ["SOLOED", Color.black, Color.fromHexString("#FFD166")]
        ]).font_(Font("Arial", 9, true)).value_(~ccVals[soloKey].asInteger).action_({ |b|
            ~ccVals[soloKey] = b.value;
            ~updateMuteAndSolo.value;
        });

        ~ui[mKey] = Button(box, 80@26).states_([
            ["ACTIVE", Color.white, Color.gray(0.3)],
            ["MUTED", Color.white, Color.red(0.65)]
        ]).font_(Font("Arial", 9, true)).value_(~ccVals[mKey].asInteger).action_({ |b|
            ~ccVals[mKey] = b.value;
            ~updateMuteAndSolo.value;
        });

        uView = UserView(box, 650@112).background_(Color.fromHexString("#0F1317"));
        uView.drawFunc = { |v|
            var w = v.bounds.width, h = v.bounds.height;
            var numPts = ~ccVals[sKey].linlin(0, 1, 2, 7).round(1).asInteger;
            var isCycle = (~ccVals[cycleKey] > 0.5);
            var levels = ~msegShapes[pageIndex], times = ~msegTimes[pageIndex];
            var alpha = ~ccVals[dKey].linlin(0, 1, 2.5, 0.6), rlsTime = ~ccVals[rlsKey];
            var totalTime = 0.001, xAcc, pts, curX, modeStr, susPt;

            Pen.strokeColor = Color.gray(0.22); Pen.width = 1;
            4.do { |g| var gy = (g + 1) * (h / 5); Pen.line(0@gy, w@gy) }; Pen.stroke;

            // Mode badge in upper-left corner of MSEG view
            modeStr = if(isCycle, {
                "MODE: CYCLING LOOP (" ++ numPts ++ " pts -> 0.0)"
            }, {
                "MODE: ONE-SHOT SUSTAIN (Hold Pt " ++ numPts ++ ")"
            });
            Pen.stringAtPoint(modeStr, 14@4, Font("Arial", 9, true),
                if(isCycle, Color.fromHexString("#E09F3E"), Color.fromHexString("#4ECDC4")));

            // Exponential probability density curve preview
            Pen.strokeColor = Color.fromHexString("#4ECDC4").alpha_(0.45); Pen.width = 1.5;
            Pen.moveTo((w * 0.78)@(h - 12));
            30.do { |step|
                var normX = step / 29.0;
                var expY = (alpha * exp(-1 * alpha * normX * 2.5)).clip(0, 2.5) / 2.5;
                Pen.lineTo(((w * 0.78) + (normX * (w * 0.20)))@((h - 12) - (expY * (h - 28))));
            };
            Pen.stroke;

            numPts.do { |k| totalTime = totalTime + (times[k] * ~ccVals[aKey]) };
            totalTime = totalTime + (if(isCycle, { rlsTime * 0.35 }, { rlsTime }));

            pts = List.new; pts.add(12@(h - 12)); xAcc = 0.0;
            numPts.do { |k|
                xAcc = xAcc + (times[k] * ~ccVals[aKey]);
                pts.add((12 + ((xAcc / totalTime) * (w * 0.72)))@((h - 12) - (levels[k + 1] * (h - 28))));
            };
            pts.add((12 + (w * 0.72))@(h - 12));
            cachedPts = pts;

            // If in One-Shot Sustain mode, highlight the sustain breakpoint
            if(isCycle.not and: { pts.size > 2 }) {
                susPt = pts[pts.size - 2];
                Pen.strokeColor = Color.fromHexString("#4ECDC4").alpha_(0.6); Pen.width = 1.2;
                Pen.line(susPt.x@8, susPt.x@(h - 12)); Pen.stroke;
            };

            Pen.fillColor = Color.fromHexString("#E09F3E").alpha_(0.18);
            Pen.moveTo(pts[0]); pts.do { |pt| Pen.lineTo(pt) }; Pen.fill;

            Pen.strokeColor = Color.fromHexString("#E09F3E"); Pen.width = 2.2;
            Pen.moveTo(pts[0]); pts.do { |pt| Pen.lineTo(pt) }; Pen.stroke;

            pts.do { |pt, k|
                var isBoundary = ((k == 0) or: { k == (pts.size - 1) }), isSelected = (dragNodeIdx == k);
                var isSustainNode = (isCycle.not and: { k == numPts });
                var radius = if(isSelected or: isSustainNode, 6.5, 4.5);
                Pen.fillColor = if(isBoundary, Color.red(0.8),
                    if(isSelected, Color.white,
                        if(isSustainNode, Color.fromHexString("#FFD166"), Color.fromHexString("#4ECDC4"))));
                Pen.fillOval(Rect(pt.x - radius, pt.y - radius, radius * 2, radius * 2));
            };

            // Floating value HUD on active drag
            if(dragNodeIdx.notNil and: { dragNodeIdx >= 1 } and: { dragNodeIdx <= numPts }) {
                var dragPt = pts[dragNodeIdx];
                var lvlText = "Lvl: " ++ levels[dragNodeIdx].round(0.01) ++ " | Dur: " ++ times[dragNodeIdx - 1].round(0.01) ++ "s";
                Pen.stringAtPoint(lvlText, (dragPt.x - 45).clip(10, w - 120)@(dragPt.y - 20).clip(4, h - 25), Font("Arial", 9, true), Color.yellow);
            };

            // Animated playhead indicator across the envelope
            if((~ccVals[holdKey] > 0.5) or: { ~monoSynths[pageIndex].notNil } or: { ~notes[pageIndex].any(_.notNil) }) {
                if(isCycle) {
                    curX = 12 + ((animPhase * (1.2 / totalTime.max(0.15))).wrap(0.0, 1.0) * (w * 0.72));
                } {
                    curX = if(pts.size > 2, { pts[pts.size - 2].x }, { 12 + (w * 0.5) });
                };
                Pen.strokeColor = Color.white.alpha_(0.85); Pen.width = 1.5;
                Pen.line(curX@8, curX@(h - 8)); Pen.stroke;
            };
        };

        uView.mouseDownAction = { |v, x, y|
            var minDist = 16.0, hitIdx = nil;
            if(cachedPts.size > 2) {
                (1 .. (cachedPts.size - 2)).do { |k|
                    var dist = cachedPts[k].dist(x@y);
                    if(dist < minDist) { minDist = dist; hitIdx = k };
                };
            };
            dragNodeIdx = hitIdx;
            if(dragNodeIdx.notNil) { dragStartX = x; dragStartDur = ~msegTimes[pageIndex][dragNodeIdx - 1] };
            v.refresh;
        };

        uView.mouseMoveAction = { |v, x, y|
            if(dragNodeIdx.notNil) {
                var w = v.bounds.width, h = v.bounds.height;
                var newLvl = ((h - 12 - y) / (h - 28)).clip(0.0, 1.0);
                var dxNorm = (x - dragStartX) / (w * 0.35);
                var newDur = (dragStartDur + (dxNorm * 1.2)).clip(0.04, 2.50);
                ~msegShapes[pageIndex][dragNodeIdx] = newLvl;
                ~msegLevelBuses[pageIndex].setAt(dragNodeIdx - 1, newLvl);
                ~msegTimes[pageIndex][dragNodeIdx - 1] = newDur;
                ~msegTimeBuses[pageIndex].setAt(dragNodeIdx - 1, newDur);
                v.refresh;
            };
        };

        uView.mouseUpAction = { |v| dragNodeIdx = nil; v.refresh };
        envViews[pageIndex] = uView;

        rLabel = "Keys (CC" ++ ~cc[minKey] ++ "/" ++ ~cc[maxKey] ++ ")";
        ~ui[("range"++pref).asSymbol] = EZRanger(box, 650@28, rLabel, [0, 127, \lin, 1, 0], { |sl|
            ~ccVals[minKey] = sl.value[0]; ~ccVals[maxKey] = sl.value[1];
        }, [~ccVals[minKey], ~ccVals[maxKey]], labelWidth: 130).setColors(stringColor: Color.white);

        vLabel = "Vol (CC " ++ ~cc[vKey] ++ ")";
        ~ui[vKey] = EZSlider(box, 650@28, vLabel, \amp, { |sl| ~buses[vKey].set(sl.value); ~ccVals[vKey] = sl.value }, ~ccVals[vKey], labelWidth: 130).setColors(stringColor: Color.white);

        // 8 Knobs cleanly arrayed on a single row
        ~ui[pKey] = EZKnob(box, kSize, "Pan (" ++ ~cc[pKey] ++ ")", \bipolar, { |kn| ~buses[pKey].set(kn.value); ~ccVals[pKey] = kn.value }, ~ccVals[pKey]).setColors(stringColor: Color.white);
        ~ui[hKey] = EZKnob(box, kSize, "HPF (" ++ ~cc[hKey] ++ ")", ControlSpec(25, 16000, \exp), { |kn| ~buses[hKey].set(kn.value); ~ccVals[hKey] = kn.value }, ~ccVals[hKey]).setColors(stringColor: Color.white);
        ~ui[lKey] = EZKnob(box, kSize, "LPF (" ++ ~cc[lKey] ++ ")", ControlSpec(40, 18000, \exp), { |kn| ~buses[lKey].set(kn.value); ~ccVals[lKey] = kn.value }, ~ccVals[lKey]).setColors(stringColor: Color.white);
        ~ui[rKey] = EZKnob(box, kSize, "Res (" ++ ~cc[rKey] ++ ")", ControlSpec(1.0, 0.1, \exp), { |kn| ~buses[rKey].set(kn.value); ~ccVals[rKey] = kn.value }, ~ccVals[rKey]).setColors(stringColor: Color.white);
        ~ui[aKey] = EZKnob(box, kSize, "Scale (" ++ ~cc[aKey] ++ ")", ControlSpec(0.05, 5.0, \exp), { |kn| ~buses[aKey].set(kn.value); ~ccVals[aKey] = kn.value }, ~ccVals[aKey]).setColors(stringColor: Color.fromHexString("#4ECDC4"));
        ~ui[dKey] = EZKnob(box, kSize, "Alpha (" ++ ~cc[dKey] ++ ")", ControlSpec(0.0, 1.0, \lin), { |kn| ~buses[dKey].set(kn.value); ~ccVals[dKey] = kn.value }, ~ccVals[dKey]).setColors(stringColor: Color.fromHexString("#4ECDC4"));
        ~ui[sKey] = EZKnob(box, kSize, "Pts (" ++ ~cc[sKey] ++ ")", ControlSpec(0.0, 1.0, \lin), { |kn| ~buses[sKey].set(kn.value); ~ccVals[sKey] = kn.value }, ~ccVals[sKey]).setColors(stringColor: Color.fromHexString("#4ECDC4"));
        ~ui[rlsKey] = EZKnob(box, kSize, "Rls (" ++ ~cc[rlsKey] ++ ")", ControlSpec(0.05, 8.0, \exp), { |kn| ~buses[rlsKey].set(kn.value); ~ccVals[rlsKey] = kn.value }, ~ccVals[rlsKey]).setColors(stringColor: Color.fromHexString("#4ECDC4"));

        ~ui[fxKey] = EZSlider(box, 320@32, fxName ++ " (" ++ ~cc[fxKey] ++ ")", \amp, { |sl| ~buses[fxKey].set(sl.value); ~ccVals[fxKey] = sl.value }, ~ccVals[fxKey], labelWidth: 145).setColors(stringColor: Color.fromHexString("#E09F3E"));
        ~ui[xmKey] = EZSlider(box, 320@32, xmLabel ++ " (" ++ ~cc[xmKey] ++ ")", \amp, { |sl| ~buses[xmKey].set(sl.value); ~ccVals[xmKey] = sl.value }, ~ccVals[xmKey], labelWidth: 145).setColors(stringColor: Color.fromHexString("#FF6B6B"));
    };

    6.do { |i| makeZone.value(zoneNames[i], i + 1, i, uniqueFxNames[i], uniqueFxKeys[i], xmodLabels[i]) };
    switchTab.value(0);

    ~fxContainer.background_(Color.fromHexString("#1A1F26"));
    ~morphPanel = CompositeView(~fxContainer, Rect(8, 6, 225, 293)).background_(Color.fromHexString("#12161B"));
    StaticText(~morphPanel, Rect(8, 4, 210, 16)).string_("2D SNAPSHOT MORPHER").stringColor_(Color.fromHexString("#4ECDC4")).font_(Font("Arial", 10, true));

    morphPadView = UserView(~morphPanel, Rect(8, 22, 209, 130)).background_(Color.fromHexString("#0B0E11"));
    morphPadView.drawFunc = { |v|
        var w = v.bounds.width, h = v.bounds.height;
        var rx = ~ccVals[\morphX].clip(0, 1) * (w - 16) + 8;
        var ry = ~ccVals[\morphY].clip(0, 1) * (h - 16) + 8;
        Pen.strokeColor = Color.gray(0.25); Pen.width = 1;
        Pen.line((w * 0.5)@0, (w * 0.5)@h); Pen.line(0@(h * 0.5), w@(h * 0.5)); Pen.stroke;
        Pen.stringAtPoint("S1:Init", 6@4, Font("Arial", 9, true), Color.white);
        Pen.stringAtPoint("S2:Lyra", (w - 50)@4, Font("Arial", 9, true), Color.white);
        Pen.stringAtPoint("S3:Elmyra", 6@(h - 16), Font("Arial", 9, true), Color.white);
        Pen.stringAtPoint("S4:Gendy", (w - 52)@(h - 16), Font("Arial", 9, true), Color.white);
        Pen.fillColor = Color.white; Pen.fillOval(Rect(rx - 6, ry - 6, 12, 12));
    };
    morphPadView.mouseDownAction = { |v, x, y|
        ~morphSnapshots2D.value(((x - 8) / (v.bounds.width - 16)).clip(0, 1), ((y - 8) / (v.bounds.height - 16)).clip(0, 1));
        v.refresh;
    };
    morphPadView.mouseMoveAction = morphPadView.mouseDownAction;

    ~ui[\morph] = EZSlider(~morphPanel, Rect(8, 156, 209, 20), "1D Morph", \amp, { |sl| ~morphSnapshots1D.value(sl.value) }, ~ccVals[\morph], labelWidth: 52).setColors(stringColor: Color.fromHexString("#E09F3E"));

    4.do { |sIdx|
        var yOff = 180 + (sIdx * 22);
        Button(~morphPanel, Rect(8, yOff, 65, 19)).states_([["LOAD S" ++ (sIdx + 1), Color.white, Color.fromHexString("#2B3A4A")]]).font_(Font("Arial", 9, true)).action_({
            var coords = [[0, 0], [1, 0], [0, 1], [1, 1]][sIdx]; ~morphSnapshots2D.value(coords[0], coords[1]);
        });
        Button(~morphPanel, Rect(77, yOff, 65, 19)).states_([["SAVE S" ++ (sIdx + 1), Color.black, Color.fromHexString("#4ECDC4")]]).font_(Font("Arial", 9, true)).action_({ ~saveSnapshot.value(sIdx) });
        Button(~morphPanel, Rect(146, yOff, 71, 19)).states_([["RAND S" ++ (sIdx + 1), Color.black, Color.fromHexString("#E09F3E")]]).font_(Font("Arial", 9, true)).action_({
            var coords = [[0, 0], [1, 0], [0, 1], [1, 1]][sIdx]; ~randomizeSnapshotSlot.value(sIdx); ~morphSnapshots2D.value(coords[0], coords[1]);
        });
    };

    Button(~morphPanel, Rect(8, 270, 100, 19)).states_([["EXPORT", Color.white, Color.gray(0.3)]]).font_(Font("Arial", 9, true)).action_({ ~exportSnapshots.value });
    Button(~morphPanel, Rect(117, 270, 100, 19)).states_([["IMPORT", Color.white, Color.gray(0.3)]]).font_(Font("Arial", 9, true)).action_({ ~importSnapshots.value });

    ~rightFx = CompositeView(~fxContainer, Rect(240, 6, 432, 293));
    ~rightFx.decorator_(FlowLayout(Rect(0, 0, 432, 293), 6@4, 6@5));

    StaticText(~rightFx, 175@20).string_("GROUP & MASTER FX").stringColor_(Color.fromHexString("#E09F3E")).font_(Font("Arial", 11, true));
    ~ui[\conductor] = Button(~rightFx, 130@20).states_([["CONDUCTOR OFF", Color.white, Color.fromHexString("#2B3A4A")], ["ACHORRIPSIS ON", Color.black, Color.fromHexString("#E09F3E")]]).font_(Font("Arial", 9, true)).action_({ |b| ~toggleAchorripsisConductor.value(b.value) });
    Button(~rightFx, 95@20).states_([["PANIC", Color.white, Color.red(0.65)]]).font_(Font("Arial", 9, true)).action_({ ~panicFunc.value });

    ~ui[\stochDelTime] = EZSlider(~rightFx, 415@22, "HyperDel Time", ControlSpec(0.01, 1.95, \exp), { |sl| ~buses.stochDelTime.set(sl.value); ~ccVals[\stochDelTime] = sl.value }, ~ccVals[\stochDelTime], labelWidth: 140).setColors(stringColor: Color.white);
    ~ui[\stochDelFb] = EZSlider(~rightFx, 415@22, "HyperDel FB", \amp, { |sl| ~buses.stochDelFb.set(sl.value); ~ccVals[\stochDelFb] = sl.value }, ~ccVals[\stochDelFb], labelWidth: 140).setColors(stringColor: Color.white);
    ~ui[\stochDelMix] = EZSlider(~rightFx, 415@22, "HyperDel Mix", \amp, { |sl| ~buses.stochDelMix.set(sl.value); ~ccVals[\stochDelMix] = sl.value }, ~ccVals[\stochDelMix], labelWidth: 140).setColors(stringColor: Color.white);
    ~ui[\orgCombMix] = EZSlider(~rightFx, 415@22, "Comb Body Mix", \amp, { |sl| ~buses.orgCombMix.set(sl.value); ~ccVals[\orgCombMix] = sl.value }, ~ccVals[\orgCombMix], labelWidth: 140).setColors(stringColor: Color.white);
    ~ui[\orgVerbDec] = EZSlider(~rightFx, 415@22, "Abyss Verb Dec", \amp, { |sl| ~buses.orgVerbDec.set(sl.value); ~ccVals[\orgVerbDec] = sl.value }, ~ccVals[\orgVerbDec], labelWidth: 140).setColors(stringColor: Color.white);
    ~ui[\orgVerbMix] = EZSlider(~rightFx, 415@22, "Abyss Verb Mix", \amp, { |sl| ~buses.orgVerbMix.set(sl.value); ~ccVals[\orgVerbMix] = sl.value }, ~ccVals[\orgVerbMix], labelWidth: 140).setColors(stringColor: Color.white);

    StaticText(~rightFx, 415@16).string_("LYRA MOD BALANCE & MASTER STOCHASTIC GRIT").stringColor_(Color.fromHexString("#4ECDC4")).font_(Font("Arial", 10, true)).align_(\center);

    ~ui[\xmodBal] = EZKnob(~rightFx, 78@68, "Z1<>Z4", \amp, { |kn| ~buses.xmodBal.set(kn.value); ~ccVals[\xmodBal] = kn.value }, ~ccVals[\xmodBal]).setColors(stringColor: Color.fromHexString("#FF6B6B"));
    ~ui[\masterExpDepth] = EZKnob(~rightFx, 78@68, "ExpDep", \amp, { |kn| ~buses.masterExpDepth.set(kn.value); ~ccVals[\masterExpDepth] = kn.value }, ~ccVals[\masterExpDepth]).setColors(stringColor: Color.white);
    ~ui[\masterLpf] = EZKnob(~rightFx, 78@68, "MstLPF", ControlSpec(40, 19500, \exp), { |kn| ~buses.masterLpf.set(kn.value); ~ccVals[\masterLpf] = kn.value }, ~ccVals[\masterLpf]).setColors(stringColor: Color.white);
    ~ui[\masterDrive] = EZKnob(~rightFx, 78@68, "Grunge", \amp, { |kn| ~buses.masterDrive.set(kn.value); ~ccVals[\masterDrive] = kn.value }, ~ccVals[\masterDrive]).setColors(stringColor: Color.white);
    ~ui[\masterLim] = EZKnob(~rightFx, 78@68, "Limit", ControlSpec(0.5, 0.98, \lin), { |kn| ~buses.masterLim.set(kn.value); ~ccVals[\masterLim] = kn.value }, ~ccVals[\masterLim]).setColors(stringColor: Color.white);

    ~xenWin.front;

    // Optimized GUI routine: dirty checking avoids overwriting active typing/dragging
    ~guiRoutine = Routine({
        loop {
            animPhase = (animPhase + 0.05).wrap(0.0, 1000.0);
            if(~ui.notNil and: { ~xenWin.isClosed.not }) {
                ~ui.keysValuesDo { |key, widget|
                    var targetVal, isFocused = false;
                    if(widget.notNil) {
                        isFocused = case
                            { widget.respondsTo(\hasFocus) } { widget.hasFocus }
                            { widget.respondsTo(\knobView) } { widget.knobView.hasFocus or: { widget.numberView.hasFocus } }
                            { widget.respondsTo(\sliderView) } { widget.sliderView.hasFocus or: { widget.numberView.hasFocus } }
                            { widget.respondsTo(\rangeSlider) } { widget.rangeSlider.hasFocus or: { widget.loBox.hasFocus } or: { widget.hiBox.hasFocus } }
                            { false };

                        if(isFocused.not) {
                            if(key.asString.contains("range")) {
                                var pref = key.asString.last.asString;
                                targetVal = [~ccVals[("min"++pref).asSymbol], ~ccVals[("max"++pref).asSymbol]];
                                if(widget.value != targetVal) { widget.value = targetVal };
                            } {
                                targetVal = ~ccVals[key];
                                if(targetVal.notNil) {
                                    if(widget.isKindOf(Button)) {
                                        var intTarget = targetVal.asInteger;
                                        if(widget.value != intTarget) { widget.value = intTarget };
                                    } {
                                        if((widget.value != targetVal) and: { (widget.value - targetVal).abs > 0.0005 }) {
                                            widget.value = targetVal;
                                        };
                                    };
                                };
                            };
                        };
                    };
                };
                envViews.do { |uv, idx| if(uv.notNil and: { pages[idx].visible }) { uv.refresh } };
                if(morphPadView.notNil) { morphPadView.refresh };
            };
            0.05.wait;
        }
    }).play(AppClock);

    ~xenWin.onClose = { ~guiRoutine.stop; ~xenWin = nil; ~ui = nil };
};
)

// ==========================================
// STEP 5: IDEMPOTENT CLEANUP & RESET
// ==========================================
(
if(~xenWin.notNil and: { ~xenWin.isClosed.not }) { ~xenWin.close };
if(~guiRoutine.notNil) { ~guiRoutine.stop; ~guiRoutine = nil };
if(~achorMacroRoutine.notNil) { ~achorMacroRoutine.stop; ~achorMacroRoutine = nil };
if(~achorDriftRoutine.notNil) { ~achorDriftRoutine.stop; ~achorDriftRoutine = nil };
MIDIdef.freeAll;
if(~releaseZone.notNil) { 6.do { |zIdx| ~releaseZone.value(zIdx) } };
~notes = nil; ~monoSynths = nil;
if(~modBridgeSynth.notNil) { ~modBridgeSynth.free; ~modBridgeSynth = nil };
if(~stochFx.notNil) { ~stochFx.free; ~stochFx = nil };
if(~orgFx.notNil) { ~orgFx.free; ~orgFx = nil };
if(~masterFx.notNil) { ~masterFx.free; ~masterFx = nil };
if(~buses.notNil) {
    ~buses.keysValuesDo { |key, bus| if(bus.notNil and: { bus.index.notNil }) { bus.free } };
    ~buses = nil;
};
if(~msegLevelBuses.notNil) { ~msegLevelBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } }; ~msegLevelBuses = nil };
if(~msegTimeBuses.notNil) { ~msegTimeBuses.do { |b| if(b.notNil and: { b.index.notNil }) { b.free } }; ~msegTimeBuses = nil };
if(~modRawBusZ1.notNil and: { ~modRawBusZ1.index.notNil }) { ~modRawBusZ1.free; ~modRawBusZ1 = nil };
if(~modRawBusZ4.notNil and: { ~modRawBusZ4.index.notNil }) { ~modRawBusZ4.free; ~modRawBusZ4 = nil };
if(~crossModBus.notNil and: { ~crossModBus.index.notNil }) { ~crossModBus.free; ~crossModBus = nil };
if(~stochBus.notNil and: { ~stochBus.index.notNil }) { ~stochBus.free; ~stochBus = nil };
if(~orgBus.notNil and: { ~orgBus.index.notNil }) { ~orgBus.free; ~orgBus = nil };
if(~masterBus.notNil and: { ~masterBus.index.notNil }) { ~masterBus.free; ~masterBus = nil };
if(~synthGroup.notNil) { ~synthGroup.free; ~synthGroup = nil };
if(~fxGroup.notNil) { ~fxGroup.free; ~fxGroup = nil };
if(~masterGroup.notNil) { ~masterGroup.free; ~masterGroup = nil };
"Achorripsis-Gendyn complete cleanup finished.".postln;
)
