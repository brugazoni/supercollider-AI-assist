// =====================================================================
// XENAKIS DRONE MORPH // AUTOMATED DSP ACOUSTIC, SPECTRAL & STRESS TEST HARNESS
// Integrates with Python Test Suites via OSC (57120 / 9000) and loopMIDI
// Includes Real-Time Server-Side FFT & Filterbank Audio Feature Extraction
// =====================================================================

(
~oscScriptPath = "c:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/xenakis_drone_morph_osc.scd";

s.options.memSize = 262144;
s.options.numInputBusChannels = 0;

"Harness: Loading Master OSC Engine...".postln;
load(~oscScriptPath);

// Wait on SystemClock until the engine's s.waitForBoot constructs groups and synths
fork {
    while { ~masterSynth.isNil or: { ~voiceSynths.isNil } } { 0.1.wait };

    "Harness: Master Engine confirmed loaded. Building DSP Audio Analyzer...".postln;

        // 12-Channel Real-Time Audio Feature Control Bus:
        // [0] ampL, [1] ampR, [2] rms, [3] centroid, [4] flatness,
        // [5] lowE (<320Hz), [6] midE (1200Hz), [7] highE (>3000Hz),
        // [8] zcr, [9] pitchFreq, [10] sideE (|L-R|), [11] dryAmp
        ~testFeatureBus = Bus.control(s, 12);
        ~testAnalyzerGroup = Group.after(~masterGroup);

        SynthDef(\test_AudioAnalyzer, {
            arg inBus=0, dryBus=0, outFeatureBus=0;
            var sig, drySig, mono, dryMono, ampL, ampR, rms, dryAmp;
            var fft, centroid, flatness, lowE, midE, highE, zcr, pitchFreq, hasPitch, sideE;

            sig = Sanitize.ar(In.ar(inBus, 2));
            drySig = Sanitize.ar(In.ar(dryBus, 2));
            mono = (sig[0] + sig[1]) * 0.5;
            dryMono = (drySig[0] + drySig[1]) * 0.5;

            ampL = Amplitude.kr(sig[0], 0.01, 0.05);
            ampR = Amplitude.kr(sig[1], 0.01, 0.05);
            rms = (RunningSum.rms(sig[0], 1024) + RunningSum.rms(sig[1], 1024)) * 0.5;
            dryAmp = Amplitude.kr(dryMono, 0.01, 0.05);

            // Add microscopic noise floor (-120 dB) so FFT Centroid/Flatness never divide by zero
            fft = FFT(LocalBuf(2048), mono + WhiteNoise.ar(0.000001));
            centroid = Lag.kr(SpecCentroid.kr(fft).clip(20, 20000), 0.04);
            flatness = Lag.kr(SpecFlatness.kr(fft).clip(0.0, 1.0), 0.04);

            // 3-Band 24dB/oct Acoustic Filterbank Energy
            lowE  = Amplitude.kr(LPF.ar(LPF.ar(mono, 320), 320), 0.01, 0.05);
            midE  = Amplitude.kr(BPF.ar(mono, 1200, 0.7), 0.01, 0.05);
            highE = Amplitude.kr(HPF.ar(HPF.ar(mono, 3000), 3000), 0.01, 0.05);

            // Zero-Crossing Rate & Autocorrelation Pitch Tracker
            zcr = Lag.kr(A2K.kr(ZeroCrossing.ar(mono)).clip(0, 20000), 0.05);
            #pitchFreq, hasPitch = Pitch.kr(mono, 220, 30, 4000, execFreq: 100, median: 5);

            // Stereo Side Energy |L - R|
            sideE = Amplitude.kr(sig[0] - sig[1], 0.01, 0.05);

            Out.kr(outFeatureBus, [
                ampL, ampR, rms, centroid, flatness,
                lowE, midE, highE, zcr, pitchFreq, sideE, dryAmp
            ]);
        }).add;

        s.sync;

        ~testAnalyzerSynth = Synth.tail(~testAnalyzerGroup, \test_AudioAnalyzer, [
            \inBus, 0,
            \dryBus, ~voiceMixBus,
            \outFeatureBus, ~testFeatureBus
        ]);

        s.sync;
        "Harness: Real-Time DSP Audio Analyzer active. Installing test endpoints...".postln;

        // 1. Metric Query Endpoint: returns CPU, engine synth count, group count, UGen count
        OSCdef(\testMetrics, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            var engineSynths = s.numSynths - (if(~testAnalyzerSynth.notNil, 1, 0));
            var engineGroups = s.numGroups - (if(~testAnalyzerGroup.notNil, 1, 0));
            replyAddr.sendMsg("/test/metrics_reply",
                s.avgCPU.asFloat,
                s.peakCPU.asFloat,
                engineSynths.asInteger,
                engineGroups.asInteger,
                s.numUGens.asInteger
            );
        }, '/test/metrics');

        // 2. Real-Time DSP Audio Features Query Endpoint
        OSCdef(\testAudioFeatures, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            ~testFeatureBus.getn(12, { |vals|
                replyAddr.sendMsg("/test/audio_features_reply",
                    vals[0].asFloat,  // ampL
                    vals[1].asFloat,  // ampR
                    vals[2].asFloat,  // rms
                    vals[3].asFloat,  // centroid (Hz)
                    vals[4].asFloat,  // flatness (0..1)
                    vals[5].asFloat,  // lowE (<320Hz)
                    vals[6].asFloat,  // midE (~1200Hz)
                    vals[7].asFloat,  // highE (>3000Hz)
                    vals[8].asFloat,  // zcr (Hz)
                    vals[9].asFloat,  // pitchFreq (Hz)
                    vals[10].asFloat, // sideE (|L-R|)
                    vals[11].asFloat  // dryAmp
                );
            });
        }, '/test/audio_features');

        // 3. Voice & Conductor State Query Endpoint
        OSCdef(\testVoiceState, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            replyAddr.sendMsg("/test/voice_state_reply",
                ~voiceActive[0].asInteger, ~voiceActive[1].asInteger, ~voiceActive[2].asInteger,
                ~voiceActive[3].asInteger, ~voiceActive[4].asInteger, ~voiceActive[5].asInteger,
                ~voiceLatched[0].asInteger, ~voiceLatched[1].asInteger, ~voiceLatched[2].asInteger,
                ~voiceLatched[3].asInteger, ~voiceLatched[4].asInteger, ~voiceLatched[5].asInteger,
                ~voiceSolo[0].asInteger, ~voiceSolo[1].asInteger, ~voiceSolo[2].asInteger,
                ~voiceSolo[3].asInteger, ~voiceSolo[4].asInteger, ~voiceSolo[5].asInteger,
                ~voiceTargetPitches[0].asFloat, ~voiceTargetPitches[1].asFloat, ~voiceTargetPitches[2].asFloat,
                ~voiceTargetPitches[3].asFloat, ~voiceTargetPitches[4].asFloat, ~voiceTargetPitches[5].asFloat,
                ~voicePans[0].asFloat, ~voicePans[1].asFloat, ~voicePans[2].asFloat,
                ~voicePans[3].asFloat, ~voicePans[4].asFloat, ~voicePans[5].asFloat,
                ~polyMode.asInteger,
                ~state[\morphX].asFloat, ~state[\morphY].asFloat,
                ~state[\conductor].asInteger, ~state[\density].asFloat, ~state[\fieldDur].asFloat
            );
        }, '/test/voice_state');

        // 4. Mod State Query Endpoint: returns live parameters of Modulation Matrix
        OSCdef(\testModState, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            replyAddr.sendMsg("/test/mod_state_reply",
                ~modState[\lfoWave].asInteger,
                ~modState[\lfoFreq].asFloat,
                ~modState[\lfoSmooth].asFloat,
                ~modState[\msegRate].asFloat,
                ~modState[\mod_lfo_timbre].asFloat,
                ~modState[\mod_mseg_lpf].asFloat
            );
        }, '/test/mod_state');

        // 5. Master State Query Endpoint: returns live base parameters of Master & FX
        OSCdef(\testMasterState, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            replyAddr.sendMsg("/test/master_state_reply",
                ~state[\masterLpf].asFloat,
                ~state[\masterDrive].asFloat,
                ~state[\masterVol].asFloat,
                ~state[\delTime].asFloat,
                ~state[\delFb].asFloat,
                ~state[\verbDecay].asFloat,
                ~state[\timbreDrift].asFloat
            );
        }, '/test/master_state');

        // 6. Clean Baseline Reset Endpoint for deterministic test isolation
        OSCdef(\testReset, { |msg|
            var replyPort = if(msg.size > 1, { msg[1].asInteger }, { 9000 });
            var replyAddr = NetAddr("127.0.0.1", replyPort);
            var defaultPitches = [38.0, 45.0, 50.0, 54.0, 57.0, 61.0];
            var defaultVols = [0.28, 0.22, 0.20, 0.18, 0.20, 0.16];
            var defaultPans = [-0.75, -0.45, -0.15, 0.15, 0.45, 0.75];

            ~state[\conductor] = 0; ~buses[\conductor].set(0);
            ~state[\wander] = 0; ~buses[\wander].set(0);
            ~state[\density] = 0.65; ~buses[\density].set(0.65);
            ~state[\fieldDur] = 16.0; ~buses[\fieldDur].set(16.0);
            ~state[\timbreDrift] = 0.20;
            ~state[\pitchDrift] = 4.0;
            ~state[\tremDepth] = 0.0;
            ~state[\tremRate] = 3.5;
            ~state[\panWidth] = 0.0;
            ~state[\masterLpf] = 18000.0;
            ~state[\masterDrive] = 0.10;
            ~state[\masterVol] = 0.90;
            ~state[\delTime] = 0.35;
            ~state[\delFb] = 0.25;
            ~state[\delMix] = 0.0;
            ~state[\verbDecay] = 0.50;
            ~state[\verbMix] = 0.0;
            ~polyMode = 0;
            ~oscVoicePtr = 0;

            ~setMorph2D.value(0.5, 0.5, false);

            if(~masterSynth.notNil) {
                ~masterSynth.set(\drive, ~state[\masterDrive], \vol, ~state[\masterVol]);
            };
            if(~fxDelay.notNil) {
                ~fxDelay.set(\time, ~state[\delTime], \fb, ~state[\delFb]);
            };
            if(~fxReverb.notNil) {
                ~fxReverb.set(\decay, ~state[\verbDecay]);
            };

            if(~clearModMatrix.notNil) { ~clearModMatrix.value };
            if(~modSynth.notNil) {
                ~modSynth.set(
                    \baseTimbre, ~state[\timbreDrift],
                    \basePitch, ~state[\pitchDrift],
                    \baseTremDepth, ~state[\tremDepth],
                    \baseTremRate, ~state[\tremRate],
                    \basePanWidth, ~state[\panWidth],
                    \baseLpf, ~state[\masterLpf],
                    \baseDelMix, ~state[\delMix],
                    \baseVerbMix, ~state[\verbMix],
                    \lfoWave, 0, \lfoFreq, 1.0, \lfoSmooth, 0.35, \msegRate, 0.5
                );
            };

            ~voiceFxParams[\v1Drive] = 0.35;   ~voiceBuses[0][\v1Drive].set(0.35);
            ~voiceFxParams[\v2Sparkle] = 0.50; ~voiceBuses[1][\v2Sparkle].set(0.50);
            ~voiceFxParams[\v3BpfFreq] = 1200.0; ~voiceBuses[2][\v3BpfFreq].set(1200.0);
            ~voiceFxParams[\v3BpfRq] = 0.22;   ~voiceBuses[2][\v3BpfRq].set(0.22);
            ~voiceFxParams[\v3BpfMix] = 0.90;  ~voiceBuses[2][\v3BpfMix].set(0.90);
            ~voiceFxParams[\v4Shimmer] = 0.55; ~voiceBuses[3][\v4Shimmer].set(0.55);
            ~voiceFxParams[\v5Dist] = 0.40;    ~voiceBuses[4][\v5Dist].set(0.40);
            ~voiceFxParams[\v6Spread] = 0.50;  ~voiceBuses[5][\v6Spread].set(0.50);

            ~numVoices.do { |i|
                ~voiceSolo[i] = 0;
                ~voiceLatched[i] = 0;
                ~voiceActive[i] = 0;
                ~voiceOscHeld[i] = nil;
                ~voiceVols[i] = defaultVols[i];
                ~voicePans[i] = defaultPans[i];
                ~voiceBuses[i][\pan].set(defaultPans[i]);
                ~voiceBuses[i][\gate].set(0.0);
                ~setVoiceNote.value(i, defaultPitches[i]);
            };
            ~updateVoiceVolumes.value;

            replyAddr.sendMsg("/test/reset_reply", 1);
        }, '/test/reset');

        // 7. Clean Shutdown Endpoint
        OSCdef(\testQuit, { |msg|
            fork {
                "Harness: Shutdown command received from test suite. Cleaning up...".postln;
                if(~guiUpdater.notNil) { ~guiUpdater.stop };
                if(~wanderTask.notNil) { ~wanderTask.stop };
                if(~conductorTask.notNil) { ~conductorTask.stop };
                if(~oscTelemetryTask.notNil) { ~oscTelemetryTask.stop };
                s.quit;
                0.4.wait;
                0.exit;
            };
        }, '/test/quit');

        0.5.wait;
        ">>> TEST SERVER READY FOR VALIDATION <<<".postln;
};
)
