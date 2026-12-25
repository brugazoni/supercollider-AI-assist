ScPerfMixer {
	classvar <server;
	classvar <enabled = true;
	classvar <>forceTestMode = false;
	classvar <meterPort = 0;
	classvar meterAddr;
	classvar meterOscFunc;
	classvar reconcileTask;
	classvar tracks;          // IdentityDictionary: idSymbol -> IdentityDictionary
	classvar controllers;     // IdentityDictionary: idSymbol -> SimpleController / Function
	classvar pbindOrigState;  // IdentityDictionary: key -> (out: ..., group: ..., bus: ...)
	classvar freedDesignIds;  // IdentitySet of nodeIDs already freed via /n_end
	classvar pbindSourceGroup;
	classvar pbindReturnGroup;
	classvar masterGroup;
	classvar masterSafetySynth;
	classvar nextMeterId = 1;
	classvar lastSyncSignature = "";
	classvar synthDefsLoaded = false;
	classvar initialized = false;
	classvar <isRecording = false;
	classvar <recDir = "";
	classvar <recStartTime = 0.0;
	classvar <recSampleRate = 48000;
	classvar recTrackActive;
	classvar recMasterActive;
	classvar recHistory;
	classvar recTakeCounter = 0;
	classvar <designMidiRoutes; // IdentityDictionary: trackId -> (spec: ..., midiDefKeys: IdentitySet)
	classvar <voiceEnabled = false;
	classvar <voiceGain = 1.0;
	classvar <voiceInBus = 0;
	classvar voiceSourceGroup;
	classvar voiceSourceSynth;
	classvar voiceBus;

	*initClass {
		Class.initClassTree(Server);
		Class.initClassTree(NodeWatcher);
		Class.initClassTree(Pdef);
		tracks = IdentityDictionary.new;
		controllers = IdentityDictionary.new;
		pbindOrigState = IdentityDictionary.new;
		freedDesignIds = IdentitySet.new;
		recTrackActive = IdentityDictionary.new;
		recHistory = List.new;
		designMidiRoutes = IdentityDictionary.new;
	}

	*isIDEProcess {
		^forceTestMode or: { (Platform.ideName.asSymbol == \scqt) and: { ScIDE.connected } }
	}

	*initForIDE { |argServer|
		if(this.isIDEProcess.not) { ^this };
		server = argServer ?? { Server.default };
		if(server.isNil) { ^this };

		// Ensure enough RT memory for multiple concurrent track Reverbs/Companders
		// and at least 2 hardware input channels for Performer Voice (SoundIn)
		// if the server hasn't booted yet.
		if(server.serverRunning.not) {
			if(server.options.memSize < 65536) {
				server.options.memSize = 65536;
			};
			if(server.options.numInputBusChannels < 2) {
				server.options.numInputBusChannels = 2;
			};
		};

		if(initialized.not) {
			initialized = true;
			ServerBoot.add({ this.onServerBoot }, server);
			ServerTree.add({ this.onServerTree }, server);
			ServerQuit.add({ this.onServerQuit }, server);
			CmdPeriod.add({ this.onCmdPeriod });
			this.startReconcileLoop;
		};

		if(server.serverRunning) {
			this.onServerBoot;
			this.onServerTree;
		};
	}

	*setMeterPort { |port|
		meterPort = port.asInteger;
		if(meterPort > 0) {
			meterAddr = NetAddr("127.0.0.1", meterPort);
			if(meterOscFunc.isNil and: { server.notNil }) {
				this.setupMeterForwarder;
			};
		} {
			meterAddr = nil;
		};
	}

	*setEnabled { |flag|
		enabled = flag.asBoolean;
		if(enabled.not) {
			this.teardownAllTracks(restoreRouting: true);
			this.pushSync(force: true);
		} {
			if(server.notNil and: { server.serverRunning }) {
				this.ensureSynthDefs;
				this.ensureGroups;
				this.reconcile;
			};
		};
	}

	*onServerBoot {
		if(this.isIDEProcess.not) { ^this };
		synthDefsLoaded = false;
		this.ensureSynthDefs;
		this.setupMeterForwarder;
	}

	*onServerTree {
		if(this.isIDEProcess.not) { ^this };
		if(enabled.not) { ^this };
		defer({
			if(server.notNil and: { server.serverRunning }) {
				this.ensureGroups;
				this.reconcile;
			};
		}, 0.05);
	}

	*onServerQuit {
		if(isRecording) {
			this.abortRecordingOnServerQuit;
		};
		this.teardownAllTracks(restoreRouting: false);
		pbindOrigState.clear;
		freedDesignIds.clear;
		pbindSourceGroup = nil;
		pbindReturnGroup = nil;
		voiceSourceGroup = nil;
		voiceSourceSynth = nil;
		voiceBus = nil;
		masterGroup = nil;
		masterSafetySynth = nil;
		synthDefsLoaded = false;
		this.pushSync(force: true);
	}

	*onCmdPeriod {
		// Close any active DiskOut buffers cleanly before CmdPeriod teardown,
		// keeping isRecording + recStartTime alive so recording resumes seamlessly
		// when new tracks attach (avoiding trailing all-silent master_mix takes).
		if(isRecording) {
			this.closeAllActiveRecorders;
		};
		// Reconcile shortly after CmdPeriod so persistent ServerTree/Ndefs & Performer Voice settle
		defer({
			this.teardownAllTracks(restoreRouting: false);
			pbindOrigState.clear;
			freedDesignIds.clear;
			pbindSourceGroup = nil;
			pbindReturnGroup = nil;
			voiceSourceGroup = nil;
			voiceSourceSynth = nil;
			masterGroup = nil;
			masterSafetySynth = nil;
			if(server.notNil and: { server.serverRunning } and: { enabled }) {
				this.ensureGroups;
				this.reconcile;
			} {
				this.pushSync(force: true);
			};
		}, 0.12);
	}

	*setupMeterForwarder {
		if(meterOscFunc.notNil) { meterOscFunc.free };
		meterOscFunc = OSCFunc({ |msg|
			if(meterAddr.notNil and: { msg.size >= 7 }) {
				// msg: ['/perfMixerMeter', nodeID, replyID, peakL, rmsL, peakR, rmsR]
				meterAddr.sendMsg('/pm/m',
					msg[2].asInteger,
					msg[3].asFloat,
					msg[4].asFloat,
					msg[5].asFloat,
					msg[6].asFloat
				);
			} {
				if(meterAddr.notNil and: { msg.size >= 5 }) {
					meterAddr.sendMsg('/pm/m',
						msg[2].asInteger,
						msg[3].asFloat,
						msg[4].asFloat,
						msg[3].asFloat,
						msg[4].asFloat
					);
				};
			};
		}, '/perfMixerMeter', server.addr).permanent_(true);
	}

	*ensureGroups {
		if(server.isNil or: { server.serverRunning.not }) { ^this };
		if(pbindSourceGroup.isNil or: { pbindSourceGroup.isPlaying.not }) {
			pbindSourceGroup = Group.head(server.defaultGroup);
			NodeWatcher.register(pbindSourceGroup);
		};
		if(pbindReturnGroup.isNil or: { pbindReturnGroup.isPlaying.not }) {
			pbindReturnGroup = Group.after(pbindSourceGroup);
			NodeWatcher.register(pbindReturnGroup);
		};
		if(voiceSourceGroup.isNil or: { voiceSourceGroup.isPlaying.not }) {
			voiceSourceGroup = Group.before(pbindReturnGroup);
			NodeWatcher.register(voiceSourceGroup);
		};
		if(masterGroup.isNil or: { masterGroup.isPlaying.not }) {
			masterGroup = Group.tail(RootNode(server));
			NodeWatcher.register(masterGroup);
		};
		if(synthDefsLoaded and: { masterSafetySynth.isNil or: { masterSafetySynth.isPlaying.not } }) {
			masterSafetySynth = Synth.head(masterGroup, \scPerfMixerMasterSafety);
			NodeWatcher.register(masterSafetySynth);
		};
	}

	*ensureSynthDefs {
		if(server.isNil or: { server.serverRunning.not }) { ^this };
		if(synthDefsLoaded) { ^this };
		synthDefsLoaded = true;

		// Core Stereo In-Place Strip
		SynthDef(\scPerfMixerCore2, {
			|bus=0, amp=1.0, pan=0.0, mute=0.0, soloDim=1.0, meterId=0|
			var sig = Sanitize.ar(LeakDC.ar(In.ar(bus, 2)));
			var gain = Lag.kr(amp.clip(0.0, 4.0) * (1.0 - mute.clip(0.0, 1.0)) * soloDim.clip(0.0, 1.0), 0.015);
			sig = Balance2.ar(sig[0], sig[1], Lag.kr(pan.clip(-1.0, 1.0), 0.02), gain);
			SendPeakRMS.kr(sig, 15, 3, '/perfMixerMeter', meterId);
			ReplaceOut.ar(bus, sig);
		}).send(server);

		// Core Stereo Bus-Out Strip (for Pbindef / Design)
		SynthDef(\scPerfMixerCoreOut2, {
			|bus=0, outBus=0, amp=1.0, pan=0.0, mute=0.0, soloDim=1.0, meterId=0|
			var sig = Sanitize.ar(LeakDC.ar(In.ar(bus, 2)));
			var gain = Lag.kr(amp.clip(0.0, 4.0) * (1.0 - mute.clip(0.0, 1.0)) * soloDim.clip(0.0, 1.0), 0.015);
			sig = Balance2.ar(sig[0], sig[1], Lag.kr(pan.clip(-1.0, 1.0), 0.02), gain);
			SendPeakRMS.kr(sig, 15, 3, '/perfMixerMeter', meterId);
			ReplaceOut.ar(bus, sig);
			Out.ar(outBus, sig);
		}).send(server);

		// Core Mono In-Place Strip (safe for 1-ch Ndefs)
		SynthDef(\scPerfMixerCore1, {
			|bus=0, amp=1.0, pan=0.0, mute=0.0, soloDim=1.0, meterId=0|
			var sig = Sanitize.ar(LeakDC.ar(In.ar(bus, 1)));
			var gain = Lag.kr(amp.clip(0.0, 4.0) * (1.0 - mute.clip(0.0, 1.0)) * soloDim.clip(0.0, 1.0), 0.015);
			sig = sig * gain;
			SendPeakRMS.kr([sig, sig], 15, 3, '/perfMixerMeter', meterId);
			ReplaceOut.ar(bus, sig);
		}).send(server);

		// Master Bus 0 Safety Strip: removes NaN/Inf/DC and prevents speaker blowups across 20-40+ live layers
		SynthDef(\scPerfMixerMasterSafety, {
			var sig = In.ar(0, 2);
			sig = Limiter.ar(Sanitize.ar(LeakDC.ar(sig)), 0.95, 0.01);
			ReplaceOut.ar(0, sig);
		}).send(server);

		// Persistent Performer Voice Live Input (Mono SoundIn -> HPF 80Hz -> Limiter -> Stereo Track Bus)
		SynthDef(\scPerfMixerVoiceIn2, {
			|inBus=0, outBus=0, gate=1|
			var raw = SoundIn.ar(inBus);
			var clean = Sanitize.ar(LeakDC.ar(HPF.ar(raw, 80)));
			var env = Linen.kr(gate, 0.015, 1.0, 0.02, doneAction: 2);
			var sig = Limiter.ar(clean, 0.95, 0.005) * env;
			Out.ar(outBus, [sig, sig]);
		}).send(server);

		// Multitrack DiskOut Recorders (Stereo & Mono, post-FX / post-fader)
		SynthDef(\scPerfMixerRec2, {
			|bus=0, bufnum=0|
			DiskOut.ar(bufnum, In.ar(bus, 2));
		}).send(server);

		SynthDef(\scPerfMixerRec1, {
			|bus=0, bufnum=0|
			DiskOut.ar(bufnum, In.ar(bus, 1));
		}).send(server);

		// FX 1: Distortion (Stereo)
		SynthDef(\scPerfFxDist2, {
			|bus=0, gate=1, mode=0, drive=3.0, tone=6000, mix=0.5, outGain=1.0|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var drv = Lag.kr(drive.clip(1.0, 25.0), 0.02);
			var tube = LeakDC.ar((dry * drv + 0.1).tanh);
			var hard = (dry * drv).clip2(0.95);
			var fold = (dry * drv).fold2(0.85);
			var crush = Latch.ar(dry, Impulse.ar((18000 - (drv * 600)).clip(800, 22050))).round(0.5 ** (12 - (drv * 0.35)).clip(2, 12));
			var dist = Select.ar(mode.clip(0, 3), [tube, hard, fold, crush]);
			var compGain = drv.max(1.0).sqrt.reciprocal * Lag.kr(outGain.clip(0.05, 4.0), 0.02);
			var wet = LPF.ar(dist, Lag.kr(tone.clip(300, 18000), 0.02)) * compGain;
			var outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// FX 1b: Filter (Stereo — LPF / HPF / BPF / Notch)
		SynthDef(\scPerfFxFilter2, {
			|bus=0, gate=1, mode=0, freq=2400, res=0.25, drive=1.0, mix=1.0|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var f = Lag.kr(freq.clip(20, 18000), 0.02);
			var rq = Lag.kr((1.0 - res.clip(0.0, 0.94)).clip(0.06, 1.0), 0.02);
			var drv = Lag.kr(drive.clip(1.0, 4.0), 0.02);
			var pre = (dry * drv).tanh * drv.sqrt.reciprocal;
			var lp = RLPF.ar(pre, f, rq);
			var hp = RHPF.ar(pre, f, rq);
			var bp = BPF.ar(pre, f, rq) * (1.0 / rq.sqrt).clip(1.0, 3.0);
			var br = BRF.ar(pre, f, rq);
			var wet = LeakDC.ar(Select.ar(mode.clip(0, 3), [lp, hp, bp, br]));
			var outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// FX 2: Compressor (Stereo)
		SynthDef(\scPerfFxComp2, {
			|bus=0, gate=1, thresh=(-18), ratio=4.0, attack=0.01, release=0.15, makeup=1.0, mix=1.0|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var wet = Compander.ar(
				dry, dry,
				thresh.clip(-50, 0).dbamp,
				1.0,
				ratio.clip(1.0, 20.0).reciprocal,
				attack.clip(0.001, 0.25),
				release.clip(0.01, 1.5)
			) * Lag.kr(makeup.clip(0.25, 16.0), 0.02);
			var outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// FX 3: Delay (Stereo, Non-RT Buffers for 0 KB memSize usage)
		SynthDef(\scPerfFxDelay2, {
			|bus=0, gate=1, bufL=0, bufR=0, time=0.35, feedback=0.4, damp=4500, spread=0.35, mix=0.3|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var fbIn = LocalIn.ar(2);
			var fbFilt = LPF.ar(LeakDC.ar(fbIn), Lag.kr(damp.clip(300, 18000), 0.03));
			var fbScaled = (fbFilt * Lag.kr(feedback.clip(0.0, 0.92), 0.02)).tanh;
			var spr = Lag.kr(spread.clip(0.0, 1.0), 0.03);
			var fbPing = [
				(fbScaled[0] * (1.0 - spr)) + (fbScaled[1] * spr),
				(fbScaled[1] * (1.0 - spr)) + (fbScaled[0] * spr)
			];
			var dTime = Lag.kr(time.clip(0.01, 1.95), 0.08);
			var delL = BufDelayC.ar(bufL, dry[0] + fbPing[0], dTime);
			var delR = BufDelayC.ar(bufR, dry[1] + fbPing[1], dTime);
			var del = Sanitize.ar([delL, delR]);
			var outSig = XFade2.ar(dry, del, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			LocalOut.ar(del);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// FX 4: Reverb (Stereo)
		SynthDef(\scPerfFxReverb2, {
			|bus=0, gate=1, room=0.65, damp=0.4, preDelay=0.015, lowCut=120, mix=0.3|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var pre = DelayN.ar(dry, 0.2, preDelay.clip(0.0, 0.18));
			var verb = FreeVerb2.ar(pre[0], pre[1], 1.0, room.clip(0.0, 1.0), damp.clip(0.0, 1.0));
			var wet = HPF.ar(verb, Lag.kr(lowCut.clip(20, 1000), 0.03));
			var outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// Creative FX 1: Stutter / Micro-Looper (Stereo, Non-RT Buffers, 0 KB memSize)
		SynthDef(\scPerfFxStutter2, {
			|bus=0, gate=1, bufL=0, bufR=0, hold=0, slice=0.125, rate=1.0, jitter=0.0, mix=1.0|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var frames = BufFrames.kr(bufL).max(2048);
			var sr = BufSampleRate.kr(bufL).max(44100);
			var isHeld = (hold > 0.5);
			var recRun = 1.0 - isHeld;
			var wrPos = Phasor.ar(0, recRun, 0, frames);
			var sliceSamps = (Lag.kr(slice.clip(0.02, 0.8), 0.02) * sr).clip(512, frames * 0.45);
			var trig = Impulse.ar((sr / sliceSamps).clip(1.0, 60.0));
			var jitOff = TRand.ar(0.0, jitter.clip(0.0, 1.0) * sliceSamps * 1.5, trig);
			var anchor = (Latch.ar(wrPos, isHeld) - sliceSamps - jitOff).wrap(0, frames);
			var rSpeed = Lag.kr(rate.clip(-2.0, 2.0), 0.02);
			var safeRate = Select.kr(rSpeed.abs < 0.08, [rSpeed, 0.08]);
			var localPhase = Phasor.ar(trig, safeRate, 0, sliceSamps);
			var normPos = (localPhase / sliceSamps).clip(0.0, 1.0);
			var win = (normPos * 14.0).min((1.0 - normPos) * 14.0).clip(0.0, 1.0);
			var rdPos = (anchor + localPhase).wrap(0, frames);
			var rdL, rdR, wet, activeMix, outSig;

			BufWr.ar(dry[0], bufL, wrPos, loop: 1);
			BufWr.ar(dry[1], bufR, wrPos, loop: 1);
			rdL = BufRd.ar(1, bufL, rdPos, loop: 1, interpolation: 4) * win;
			rdR = BufRd.ar(1, bufR, rdPos, loop: 1, interpolation: 4) * win;
			wet = [rdL, rdR];
			// When hold=0, pass dry cleanly; when hold=1, crossfade into live stutter slice
			activeMix = Lag.kr(isHeld * mix.clip(0.0, 1.0), 0.015);
			outSig = XFade2.ar(dry, wet, (activeMix * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// Creative FX 2: Spectral Freeze / Smear / Scramble (Stereo 1024-pt FFT, Non-RT Buffers)
		SynthDef(\scPerfFxSpectral2, {
			|bus=0, gate=1, bufL=0, bufR=0, freeze=0, smear=0.25, scramble=0.0, tone=8000, mix=0.6|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var frz = (freeze > 0.5);
			var smBins = (smear.clip(0.0, 1.0) * 16.0).round(1);
			var scr = scramble.clip(0.0, 1.0);
			var scrTrig = Impulse.kr(6);
			var cL = FFT(bufL, dry[0] + WhiteNoise.ar(1e-5), 0.5, 1);
			var cR = FFT(bufR, dry[1] + WhiteNoise.ar(1e-5), 0.5, 1);
			var wet, outSig;

			cL = PV_MagFreeze(cL, frz);
			cR = PV_MagFreeze(cR, frz);
			cL = PV_Diffuser(cL, Dust.kr(12) * frz);
			cR = PV_Diffuser(cR, Dust.kr(12) * frz);
			cL = PV_MagSmear(cL, smBins);
			cR = PV_MagSmear(cR, smBins);
			cL = PV_BinScramble(cL, scr, 0.25, scrTrig);
			cR = PV_BinScramble(cR, scr, 0.25, scrTrig);
			wet = [IFFT(cL, 1), IFFT(cR, 1)];
			wet = wet * (1.0 + (Lag.kr(frz, 0.04) * 0.6));
			wet = LPF.ar(LeakDC.ar(wet), Lag.kr(tone.clip(300, 18000), 0.03));
			outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// Creative FX 3: Pitch / Frequency Shifter + Shimmer Feedback (Stereo)
		SynthDef(\scPerfFxPitch2, {
			|bus=0, gate=1, semis=12.0, freqShift=0.0, disp=0.1, feedback=0.25, mix=0.4|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var fbIn = LocalIn.ar(2);
			var fb = LPF.ar(LeakDC.ar(fbIn), 8500) * Lag.kr(feedback.clip(0.0, 0.65), 0.02);
			var ratio = Lag.kr(semis.clip(-24.0, 24.0).midiratio, 0.04);
			var d = disp.clip(0.0, 1.0);
			var shifted = PitchShift.ar(dry + fb, 0.15, ratio, d * 0.08, d * 0.12);
			var outSig;
			shifted = FreqShift.ar(shifted, Lag.kr(freqShift.clip(-450.0, 450.0), 0.03));
			shifted = shifted.tanh;
			LocalOut.ar(shifted);
			outSig = XFade2.ar(dry, shifted, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);

		// Creative FX 4: Rhythmic Gate / Tremolo / Auto-Pan / Ring-Mod (Stereo, 0 KB RT RAM)
		SynthDef(\scPerfFxGate2, {
			|bus=0, gate=1, mode=0, rate=4.0, depth=0.8, duty=0.5, chaos=0.0|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var baseR = Lag.kr(rate.clip(0.25, 24.0), 0.02);
			var r = (baseR * (1.0 + (LFNoise0.kr(baseR.clip(0.5, 16.0)) * chaos.clip(0.0, 1.0) * 0.6))).clip(0.15, 32.0);
			var dep = Lag.kr(depth.clip(0.0, 1.0), 0.02);
			var gateEnv = Lag.kr(LFPulse.kr(r, 0, duty.clip(0.08, 0.92)), 0.008);
			var sigGate = dry * ((1.0 - dep) + (dep * gateEnv));
			var sigTrem = dry * SinOsc.kr(r).range(1.0 - dep, 1.0);
			var sigPan = Balance2.ar(dry[0], dry[1], SinOsc.kr(r) * dep);
			var ringCar = SinOsc.ar((r * 40.0).clip(20.0, 2000.0));
			var sigRing = (dry * (1.0 - dep)) + ((dry * ringCar) * dep);
			var wet = Select.ar(mode.clip(0, 3), [sigGate, sigTrem, sigPan, sigRing]);
			XOut.ar(bus, env, wet);
		}).send(server);

		// Creative FX 5: Modal Chord Resonator (Stereo, Minor / Major / Fifths / Metal)
		SynthDef(\scPerfFxReson2, {
			|bus=0, gate=1, mode=0, pitch=57.0, decay=0.6, sweep=0.15, mix=0.45|
			var dry = In.ar(bus, 2);
			var env = Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2);
			var sw = sweep.clip(0.0, 1.0);
			var lfo = SinOsc.kr(0.35 + (sw * 2.5)).range(1.0 - (sw * 0.04), 1.0 + (sw * 0.04));
			var baseF = Lag.kr(pitch.clip(24.0, 96.0).midicps, 0.03) * lfo;
			var dec = Lag.kr(decay.clip(0.04, 3.0), 0.04);
			var exc = dry * 0.12;
			var makeChord = { |ratios|
				var l = ratios.collect { |rt| Ringz.ar(exc[0], (baseF * rt).clip(30, 14000), dec) }.sum * 0.32;
				var r = ratios.collect { |rt| Ringz.ar(exc[1], (baseF * rt * 1.004).clip(30, 14000), dec) }.sum * 0.32;
				[l, r];
			};
			var minor = makeChord.([1.0, 1.1892, 1.4983, 2.0]);
			var major = makeChord.([1.0, 1.2599, 1.4983, 2.0]);
			var fifths = makeChord.([1.0, 1.4983, 2.0, 2.9966]);
			var metal = makeChord.([1.0, 1.732, 2.714, 4.131]);
			var wet = LeakDC.ar(Select.ar(mode.clip(0, 3), [minor, major, fifths, metal])).tanh;
			var outSig = XFade2.ar(dry, wet, (Lag.kr(mix.clip(0.0, 1.0), 0.02) * 2.0) - 1.0);
			XOut.ar(bus, env, outSig);
		}).send(server);
	}

	*startReconcileLoop {
		if(reconcileTask.notNil) { reconcileTask.stop };
		reconcileTask = Routine({
			loop {
				if(this.isIDEProcess and: { enabled } and: { server.notNil } and: { server.serverRunning }) {
					try { this.reconcile } { |err| };
				};
				0.25.wait;
			};
		}).play(AppClock);
	}

	*reconcile {
		var desired = IdentityDictionary.new;
		var boundPbindefs = IdentitySet.new;
		var ndefDict, designInfo;
		var changed = false;

		if(server.isNil or: { server.serverRunning.not } or: { enabled.not }) { ^this };
		this.ensureSynthDefs;
		this.ensureGroups;

		// 1. Scan active Ndefs (Append, Generate, Compose continuous & masterMix)
		ndefDict = Ndef.dictFor(server);
		if(ndefDict.notNil) {
			ndefDict.keysValuesDo { |key, proxy|
				if(proxy.isKindOf(NodeProxy)
					and: { proxy.isPlaying }
					and: { proxy.bus.notNil }
					and: { proxy.bus.rate == \audio }
					and: { proxy.objects.notEmpty }
					and: { proxy.group.notNil }
					and: { proxy.group.isPlaying }
				) {
					var id = ("ndef:" ++ key).asSymbol;
					var keyLower = key.asString.toLower;
					var kind = if(keyLower.contains("mastermix")) { "submix" } { "ndef" };

					// Collect any Pbindef bound to this Ndef via \set -> Pbindef(...)
					proxy.objects.do { |ctrl|
						var src = ctrl.tryPerform(\source);
						if(src.isKindOf(Pbindef)) {
							boundPbindefs.add(src.key);
						};
					};

					desired[id] = (
						id: id,
						label: key.asString,
						kind: kind,
						proxy: proxy,
						numChannels: proxy.numChannels.clip(1, 2),
						busIndex: proxy.bus.index
					);
				};
			};
		};

		// 2. Scan standalone playing Pbindefs (Compose discrete SynthDef patterns)
		if(Pdef.all.notNil) {
			Pdef.all.keysValuesDo { |key, pdef|
				if(pdef.isKindOf(Pbindef)
					and: { pdef.isPlaying }
					and: { boundPbindefs.includes(key).not }
				) {
					var src = pdef.source;
					var hasInstr = false;
					if(src.isKindOf(PbindProxy)) {
						hasInstr = src.at(\instrument).notNil;
					};
					if(hasInstr) {
						var id = ("pbindef:" ++ key).asSymbol;
						desired[id] = (
							id: id,
							label: key.asString,
							kind: "pbindef",
							pdef: pdef,
							pkey: key,
							numChannels: 2
						);
					};
				};
			};
		};

		// 3. Scan ALL active Design synthesizers in currentEnvironment (multi-Design coexistence)
		this.detectActiveDesigns.do { |dInfo|
			if(dInfo.notNil) {
				desired[dInfo[\id]] = dInfo;
			};
		};

		// 3b. Persistent Performer Voice live audio track (survives "Obrigado." clears & CmdPeriod)
		if(voiceEnabled) {
			desired['voice:performer'] = (
				id: 'voice:performer',
				label: "Performer Voice",
				kind: "voice",
				inBus: voiceInBus,
				numChannels: 2
			);
		};

		// 4. Remove stale tracks
		tracks.keys.copy.do { |id|
			var tr = tracks[id];
			var stale = desired[id].isNil;
			var age = (Main.elapsedTime - (tr[\createdAt] ? 0.0)).max(0.0);
			if(stale.not) {
				// Also rebuild if busIndex or channel count changed on an Ndef,
				// or if a Design synthesizer was regenerated with the same defName / track ID.
				var d = desired[id];
				if(tr[\kind] == "ndef" or: { tr[\kind] == "submix" }) {
					if(tr[\busIndex] != d[\busIndex] or: { tr[\numChannels] != d[\numChannels] }) {
						stale = true;
					};
				};
				if(tr[\kind] == "voice") {
					if(tr[\inBus] != d[\inBus] or: { age > 0.6 and: { tr[\voiceSynth].isNil or: { tr[\voiceSynth].isPlaying.not } } }) {
						stale = true;
					};
				};
				if(tr[\kind] == "design") {
					if(tr[\designMode] != d[\mode]) {
						stale = true;
					} {
						if(tr[\designMode] == "outSynth") {
							if(tr[\designSynth] !== d[\synth]
								or: { tr[\designSynth].isNil }
								or: { freedDesignIds.includes(tr[\designSynth].nodeID) }
							) {
								stale = true;
							};
						} {
							if(tr[\designGroup] !== d[\group]
								or: { tr[\busIndex] != (d[\bus] !? { d[\bus].index }) }
							) {
								stale = true;
							};
						};
					};
				};
				// Grace period (0.6s) avoids false stale removal while waiting for scsynth /n_go.
				// If a Design stripGroup STILL failed to start after 0.6s, mark its target group/synth
				// as freed so detectActiveDesigns can NEVER thrash it in a 0.25s loop!
				if(tr[\stripGroup].isNil or: { age > 0.6 and: { tr[\stripGroup].isPlaying.not } }) {
					if(tr[\kind] == "design" and: { age > 0.6 }) {
						if(tr[\designGroup].notNil and: { tr[\designGroup].nodeID.notNil }) {
							freedDesignIds.add(tr[\designGroup].nodeID);
						};
						if(tr[\designSynth].notNil and: { tr[\designSynth].nodeID.notNil }) {
							freedDesignIds.add(tr[\designSynth].nodeID);
						};
					};
					stale = true;
				};
			};
			if(stale) {
				this.removeTrack(id, restoreRouting: true);
				changed = true;
			};
		};

		// 5. Attach new tracks
		desired.keysValuesDo { |id, spec|
			if(tracks[id].isNil) {
				if(this.attachTrack(spec)) {
					changed = true;
				};
			};
		};

		// 5b. Enforce live node ordering so Ndef/Design rebuilds never bypass track strips or master safety
		tracks.keysValuesDo { |id, tr|
			if((tr[\kind] == "ndef" or: { tr[\kind] == "submix" }) and: { tr[\proxy].notNil } and: { tr[\stripGroup].notNil } and: { tr[\stripGroup].isPlaying }) {
				var proxy = tr[\proxy];
				if(proxy.group.notNil and: { proxy.group.isPlaying }) {
					try { tr[\stripGroup].moveAfter(proxy.group) } {};
				};
				if(proxy.monitor.notNil and: { proxy.monitor.isPlaying } and: { proxy.monitor.group.notNil }) {
					try { proxy.monitor.group.moveAfter(tr[\stripGroup]) } {};
				};
			};
			if(tr[\kind] == "design" and: { tr[\stripGroup].notNil } and: { tr[\stripGroup].isPlaying }) {
				if(tr[\designMode] == "outSynth") {
					var tgt = tr[\designTargetGroup] ?? { tr[\designSynth].tryPerform(\group) };
					if(tgt.notNil) {
						try { tr[\stripGroup].moveAfter(tgt) } {};
					};
				} {
					if(tr[\designGroup].notNil and: { tr[\busIndex] != 0 }) {
						try { tr[\stripGroup].moveBefore(tr[\designGroup]) } {};
					};
				};
			};
		};
		if(voiceSourceGroup.notNil and: { voiceSourceGroup.isPlaying } and: { pbindReturnGroup.notNil } and: { pbindReturnGroup.isPlaying }) {
			try { voiceSourceGroup.moveBefore(pbindReturnGroup) } {};
		};
		if(masterGroup.notNil and: { masterGroup.isPlaying }) {
			try { masterGroup.moveToTail(RootNode(server)) } {};
		};

		this.syncDesignMidiOwnership;

		if(changed or: { tracks.values.any { |tr| tr[\kind] == "design" } }) {
			this.pushSync(force: false);
		};
	}

	*resolveDesignLabel { |env|
		var lbl = "";
		if(env.notNil) {
			[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth, \limiterSynth].do { |sym|
				var s = env[sym];
				if(lbl.isEmpty and: { s.isKindOf(Synth) }) {
					lbl = s.defName.asString;
				};
			};
			if(lbl.isEmpty) {
				env.keysValuesDo { |k, v|
					if(lbl.isEmpty and: { v.notNil } and: { v.class.name == \Window or: { v.respondsTo(\isClosed) and: { v.respondsTo(\name) } } }) {
						try {
							if(v.isClosed.not and: { v.name.asString.notEmpty }) {
								lbl = v.name.asString;
							};
						} {};
					};
				};
			};
		};
		if(lbl.isEmpty and: { MIDIdef.all.notNil }) {
			MIDIdef.all.values.do { |mdef|
				if(lbl.isEmpty and: { mdef.notNil } and: { mdef.enabled } and: { mdef.msgType == \noteOn }) {
					lbl = mdef.key.asString;
				};
			};
		};
		if(lbl.isEmpty) { lbl = "Design Synth" };
		^lbl;
	}

	*hasActiveDesignMarkers { |env|
		var hasMidi = false;
		if(MIDIdef.all.notNil) {
			MIDIdef.all.values.do { |mdef|
				if(mdef.notNil and: { mdef.enabled } and: { mdef.msgType == \noteOn or: { mdef.msgType == \control } }) {
					hasMidi = true;
				};
			};
		};
		if(hasMidi) { ^true };
		if(env.notNil) {
			[\ccVals, \cc, \buses, \notes, \zoneNotes, \mainWin, \surWin, \win, \guiWin, \synthWin].do { |sym|
				if(env[sym].notNil) { ^true };
			};
		};
		^false;
	}

	*findWindowInDict { |dict|
		var found = nil;
		if(dict.isNil or: { dict.isKindOf(Dictionary).not }) { ^nil };
		[\window, \win, \mainWin, \guiWin, \synthWin, \designWin, \surWin].do { |wsym|
			var w = dict[wsym];
			if(found.isNil and: { w.notNil } and: { w.class.name == \Window or: { w.respondsTo(\isClosed) and: { w.respondsTo(\front) } } }) {
				found = w;
			};
		};
		if(found.isNil) {
			dict.keysValuesDo { |k, v|
				if(found.isNil and: { v.notNil } and: { v.class.name == \Window or: { v.respondsTo(\isClosed) and: { v.respondsTo(\front) } } }) {
					found = v;
				};
			};
		};
		^found
	}

	*findOpenGuiFn { |dict|
		var fn = nil, sub;
		if(dict.isNil or: { dict.isKindOf(Dictionary).not }) { ^nil };
		fn = dict[\openGui] ?? { dict[\showGui] } ?? { dict[\reopenGui] };
		if(fn.isNil) {
			sub = dict[\cc];
			if(sub.isKindOf(Dictionary)) {
				fn = sub[\openGui] ?? { sub[\showGui] } ?? { sub[\reopenGui] };
			};
		};
		^fn
	}

	*resolveSynthOutArg { |synth|
		var synthDesc, outArg = \out, hasOut = false;
		if(synth.isNil) { ^[false, \out] };
		synthDesc = SynthDescLib.global[synth.defName.asSymbol];
		if(synthDesc.notNil) {
			if(synthDesc.controls.any { |c| c.name == \out }) {
				hasOut = true;
				outArg = \out;
			} {
				if(synthDesc.controls.any { |c| c.name == \outBus }) {
					hasOut = true;
					outArg = \outBus;
				};
			};
		} {
			// SynthDef sent via .send(s) rather than .add is absent from SynthDescLib;
			// standard terminal master synths expose \out, so allow outSynth routing.
			hasOut = true;
			outArg = \out;
		};
		^[hasOut, outArg]
	}

	*detectActiveDesign {
		^this.detectActiveDesigns.first
	}

	*detectActiveDesigns {
		var env = currentEnvironment;
		var results = List.new;
		var termSynth, termGroup, busCandidate;
		var termSynthKeys = [\masterFx, \fxSynth, \masterSynth, \master, \globalFx, \outSynth, \limiterSynth, \mainFx, \finalSynth, \outFx];
		var groupKeys = [\masterGroup, \fxGroup, \synthGroup, \voiceGroup, \sourceGroup];
		var busKeys = [\masterBus, \fxBus, \cavernaBus, \celestialBus, \ancientBus, \reverbBus, \delayBus, \auxBus, \modBus];

		if(env.isNil) { ^results.asArray };

		// 1. Scan ALL custom Design Event/IdentityDictionary entries in currentEnvironment
		// (e.g. ~saladaFerment, ~noticiasLonge, ~rainJoyDesign) so multiple Design synths coexist!
		env.keysValuesDo { |ekey, eval|
			if(eval.isKindOf(Dictionary)) {
				var dictSynth = nil, dictGroup = nil, dictBus = nil, dictLabel = nil;
				var dictWin, dictOpenGui, dictCleanup;
				var hasFreedTermSynth = false;

				termSynthKeys.do { |sym|
					var candidate = eval[sym];
					if(candidate.isKindOf(Synth) and: { candidate.server === server }) {
						if(freedDesignIds.includes(candidate.nodeID)) {
							hasFreedTermSynth = true;
						} {
							if(dictSynth.isNil) {
								if(candidate.isPlaying.not) {
									NodeWatcher.register(candidate, true);
									candidate.onFree({ freedDesignIds.add(candidate.nodeID) });
								};
								dictSynth = candidate;
								dictLabel = candidate.defName.asString;
							};
						};
					};
				};

				// Fallback: scan any Synth in eval whose defName looks like a terminal master/fx/out synth
				if(dictSynth.isNil) {
					eval.keysValuesDo { |sk, sv|
						if(dictSynth.isNil
							and: { sv.isKindOf(Synth) }
							and: { sv.server === server }
							and: { freedDesignIds.includes(sv.nodeID).not }
						) {
							var dn = sv.defName.asString.toLower;
							if(dn.contains("master") or: { dn.contains("limiter") } or: { dn.contains("out") } or: { dn.contains("globalfx") }) {
								if(sv.isPlaying.not) {
									NodeWatcher.register(sv, true);
									sv.onFree({ freedDesignIds.add(sv.nodeID) });
								};
								dictSynth = sv;
								dictLabel = sv.defName.asString;
							};
						};
					};
				};

				groupKeys.do { |gsym|
					var g = eval[gsym];
					if(dictGroup.isNil
						and: { g.isKindOf(Group) }
						and: { g.server === server }
						and: { freedDesignIds.includes(g.nodeID).not }
					) {
						if(g.isPlaying.not) {
							NodeWatcher.register(g, true);
							g.onFree({ freedDesignIds.add(g.nodeID) });
						};
						dictGroup = g;
						if(dictLabel.isNil) { dictLabel = ekey.asString };
					};
				};

				if(dictSynth.notNil or: { dictGroup.notNil and: { hasFreedTermSynth.not } }) {
					busKeys.do { |bsym|
						var b = eval[bsym];
						if(dictBus.isNil and: { b.isKindOf(Bus) } and: { b.rate == \audio } and: { b.index.notNil }) {
							dictBus = b;
						};
					};
					dictWin = this.findWindowInDict(eval);
					dictOpenGui = this.findOpenGuiFn(eval);
					dictCleanup = eval[\cleanup] ?? { eval[\free] };

					if(dictSynth.notNil) {
						var outCheck = this.resolveSynthOutArg(dictSynth);
						if(outCheck[0]) {
							results.add((
								id: ("design:" ++ dictSynth.defName).asSymbol,
								label: dictLabel ?? { dictSynth.defName.asString },
								kind: "design",
								mode: "outSynth",
								synth: dictSynth,
								outArg: outCheck[1],
								group: dictGroup,
								envKey: ekey,
								envDict: eval,
								window: dictWin,
								openGuiFn: dictOpenGui,
								cleanupFn: dictCleanup,
								numChannels: 2
							));
						} {
							if(dictGroup.notNil and: { dictBus.notNil }) {
								results.add((
									id: ("design:" ++ (dictLabel ?? { ekey.asString })).asSymbol,
									label: dictLabel ?? { ekey.asString },
									kind: "design",
									mode: "inPlaceBus",
									group: dictGroup,
									bus: dictBus,
									envKey: ekey,
									envDict: eval,
									window: dictWin,
									openGuiFn: dictOpenGui,
									cleanupFn: dictCleanup,
									numChannels: dictBus.numChannels.clip(1, 2)
								));
							};
						};
					} {
						if(dictGroup.notNil and: { dictBus.notNil }) {
							results.add((
								id: ("design:" ++ ekey.asString).asSymbol,
								label: dictLabel ?? { ekey.asString },
								kind: "design",
								mode: "inPlaceBus",
								group: dictGroup,
								bus: dictBus,
								envKey: ekey,
								envDict: eval,
								window: dictWin,
								openGuiFn: dictOpenGui,
								cleanupFn: dictCleanup,
								numChannels: dictBus.numChannels.clip(1, 2)
							));
						};
					};
				};
			};
		};

		// 2. Also scan top-level legacy Design variables (~masterFx, ~masterGroup, etc.)
		termSynthKeys.do { |sym|
			var candidate = env[sym];
			if(termSynth.isNil
				and: { candidate.isKindOf(Synth) }
				and: { candidate.server === server }
				and: { freedDesignIds.includes(candidate.nodeID).not }
			) {
				if(candidate.isPlaying.not) {
					NodeWatcher.register(candidate, true);
					candidate.onFree({ freedDesignIds.add(candidate.nodeID) });
				};
				termSynth = candidate;
			};
		};

		if(termSynth.notNil) {
			var outCheck = this.resolveSynthOutArg(termSynth);
			var topWin = this.findWindowInDict(env);
			var topOpenGui = this.findOpenGuiFn(env);
			var topCleanup = env[\cleanup];
			if(outCheck[0]) {
				results.add((
					id: ("design:" ++ termSynth.defName).asSymbol,
					label: termSynth.defName.asString,
					kind: "design",
					mode: "outSynth",
					synth: termSynth,
					outArg: outCheck[1],
					envKey: nil,
					envDict: env,
					window: topWin,
					openGuiFn: topOpenGui,
					cleanupFn: topCleanup,
					numChannels: 2
				));
				^results.asArray
			};
		};

		groupKeys.do { |gsym|
			var g = env[gsym];
			if(termGroup.isNil
				and: { g.isKindOf(Group) }
				and: { g.server === server }
				and: { freedDesignIds.includes(g.nodeID).not }
			) {
				if(g.isPlaying.not) {
					NodeWatcher.register(g, true);
					g.onFree({ freedDesignIds.add(g.nodeID) });
				};
				termGroup = g;
			};
		};

		if(termGroup.notNil) {
			var topWin = this.findWindowInDict(env);
			var topOpenGui = this.findOpenGuiFn(env);
			var topCleanup = env[\cleanup];
			busKeys.do { |bsym|
				var b = env[bsym];
				if(busCandidate.isNil and: { b.isKindOf(Bus) } and: { b.rate == \audio } and: { b.index.notNil }) {
					busCandidate = b;
				};
			};
			if(busCandidate.isNil) {
				env.keysValuesDo { |k, b|
					if(busCandidate.isNil
						and: { k != \synthBus }
						and: { b.isKindOf(Bus) }
						and: { b.rate == \audio }
						and: { b.index.notNil }
					) {
						busCandidate = b;
					};
				};
			};
			if(busCandidate.notNil) {
				results.add((
					id: \design_instrument,
					label: this.resolveDesignLabel(env),
					kind: "design",
					mode: "inPlaceBus",
					group: termGroup,
					bus: busCandidate,
					envKey: nil,
					envDict: env,
					window: topWin,
					openGuiFn: topOpenGui,
					cleanupFn: topCleanup,
					numChannels: busCandidate.numChannels.clip(1, 2)
				));
			} {
				if(results.isEmpty and: { this.hasActiveDesignMarkers(env) }) {
					results.add((
						id: \design_instrument,
						label: this.resolveDesignLabel(env),
						kind: "design",
						mode: "inPlaceBus",
						group: termGroup,
						bus: Bus(\audio, 0, 2, server),
						envKey: nil,
						envDict: env,
						window: topWin,
						openGuiFn: topOpenGui,
						cleanupFn: topCleanup,
						numChannels: 2
					));
				};
			};
		};

		^results.asArray
	}

	*attachTrack { |spec|
		var id = spec[\id];
		var kind = spec[\kind];
		var stripGroup, coreSynth, meterId;
		var trackBus, origOut = 0, origGroup;
		var coreDefName, targetGroup;

		meterId = nextMeterId;
		nextMeterId = nextMeterId + 1;

		if(kind == "ndef" or: { kind == "submix" }) {
			var proxy = spec[\proxy];
			if(proxy.group.isNil or: { proxy.group.isPlaying.not } or: { proxy.bus.isNil }) { ^false };
			stripGroup = Group.after(proxy.group);
			NodeWatcher.register(stripGroup);
			coreDefName = if(spec[\numChannels] == 1) { \scPerfMixerCore1 } { \scPerfMixerCore2 };
			coreSynth = Synth.tail(stripGroup, coreDefName, [
				\bus, spec[\busIndex],
				\amp, 1.0,
				\pan, 0.0,
				\mute, 0.0,
				\soloDim, 1.0,
				\meterId, meterId
			]);
			NodeWatcher.register(coreSynth);

			tracks[id] = (
				id: id,
				label: spec[\label],
				kind: kind,
				proxy: proxy,
				busIndex: spec[\busIndex],
				numChannels: spec[\numChannels],
				stripGroup: stripGroup,
				coreSynth: coreSynth,
				meterId: meterId,
				createdAt: Main.elapsedTime,
				fxSynths: IdentityDictionary.new,
				fxBuffers: IdentityDictionary.new
			);
			this.attachProxyController(id, proxy);
			if(isRecording) { this.startTrackRecordingWhenReady(id, tracks[id]) };
			^true;
		};

		if(kind == "pbindef") {
			var pdef = spec[\pdef];
			var pkey = spec[\pkey];
			var src = pdef.source;
			var curOut, curGroup, outBusIndex;

			this.ensureGroups;
			trackBus = Bus.audio(server, 2);
			if(trackBus.isNil) { ^false };

			curOut = src.at(\out);
			if(curOut.isKindOf(PatternProxy)) { curOut = curOut.source };
			curGroup = src.at(\group);
			if(curGroup.isKindOf(PatternProxy)) { curGroup = curGroup.source };
			if(pbindOrigState[pkey].isNil) {
				origOut = curOut ?? { 0 };
				origGroup = curGroup;
				pbindOrigState[pkey] = (out: origOut, group: origGroup, trackBus: trackBus);
			} {
				origOut = pbindOrigState[pkey][\out] ?? { 0 };
				pbindOrigState[pkey][\trackBus] = trackBus;
			};

			outBusIndex = if(origOut.isKindOf(Bus)) { origOut.index ? 0 } {
				if(origOut.isNumber) { origOut.asInteger } { 0 }
			};

			// Redirect pattern events onto private trackBus inside pbindSourceGroup.
			// IMPORTANT: Use Pbindef(pkey, \out, ..., \group, ...) to override keys inside pdef.source
			// (PbindProxy); pdef.set(...) only mutates pdef.envir and is shadowed by explicit \out keys!
			Pbindef(pkey, \out, trackBus.index, \group, pbindSourceGroup.nodeID);

			stripGroup = Group.tail(pbindReturnGroup);
			NodeWatcher.register(stripGroup);
			coreSynth = Synth.tail(stripGroup, \scPerfMixerCoreOut2, [
				\bus, trackBus.index,
				\outBus, outBusIndex,
				\amp, 1.0,
				\pan, 0.0,
				\mute, 0.0,
				\soloDim, 1.0,
				\meterId, meterId
			]);
			NodeWatcher.register(coreSynth);

			tracks[id] = (
				id: id,
				label: spec[\label],
				kind: kind,
				pdef: pdef,
				pkey: pkey,
				trackBus: trackBus,
				origOut: origOut,
				busIndex: trackBus.index,
				numChannels: 2,
				stripGroup: stripGroup,
				coreSynth: coreSynth,
				meterId: meterId,
				createdAt: Main.elapsedTime,
				fxSynths: IdentityDictionary.new,
				fxBuffers: IdentityDictionary.new
			);
			if(isRecording) { this.startTrackRecordingWhenReady(id, tracks[id]) };
			^true;
		};

		if(kind == "voice") {
			var inBusIdx = (spec[\inBus] ? voiceInBus).asInteger.max(0);
			var vSynth;

			this.ensureGroups;
			if(voiceBus.isNil or: { voiceBus.index.isNil }) {
				voiceBus = Bus.audio(server, 2);
			};
			if(voiceBus.isNil) { ^false };

			if(voiceSourceSynth.notNil and: { voiceSourceSynth.isPlaying }) {
				try { voiceSourceSynth.set(\gate, 0) } {};
			};
			vSynth = Synth.head(voiceSourceGroup, \scPerfMixerVoiceIn2, [
				\inBus, inBusIdx,
				\outBus, voiceBus.index,
				\gate, 1
			]);
			NodeWatcher.register(vSynth);
			voiceSourceSynth = vSynth;

			stripGroup = Group.tail(pbindReturnGroup);
			NodeWatcher.register(stripGroup);
			coreSynth = Synth.tail(stripGroup, \scPerfMixerCoreOut2, [
				\bus, voiceBus.index,
				\outBus, 0,
				\amp, voiceGain.clip(0.0, 4.0),
				\pan, 0.0,
				\mute, 0.0,
				\soloDim, 1.0,
				\meterId, meterId
			]);
			NodeWatcher.register(coreSynth);

			tracks[id] = (
				id: id,
				label: spec[\label],
				kind: kind,
				inBus: inBusIdx,
				voiceSynth: vSynth,
				busIndex: voiceBus.index,
				numChannels: 2,
				stripGroup: stripGroup,
				coreSynth: coreSynth,
				meterId: meterId,
				createdAt: Main.elapsedTime,
				fxSynths: IdentityDictionary.new,
				fxBuffers: IdentityDictionary.new
			);
			if(isRecording) { this.startTrackRecordingWhenReady(id, tracks[id]) };
			^true;
		};

		if(kind == "design") {
			if(spec[\mode] == "outSynth") {
				var synth = spec[\synth];
				var env = currentEnvironment;
				var outArg = spec[\outArg] ? \out;
				var outTarget = spec[\group] ?? { env[\masterGroup] } ?? { env[\fxGroup] } ?? { synth.group };
				trackBus = Bus.audio(server, 2);
				if(trackBus.isNil) { ^false };
				synth.set(outArg, trackBus.index);
				stripGroup = Group.after(outTarget);
				NodeWatcher.register(stripGroup);
				coreSynth = Synth.tail(stripGroup, \scPerfMixerCoreOut2, [
					\bus, trackBus.index,
					\outBus, 0,
					\amp, 1.0,
					\pan, 0.0,
					\mute, 0.0,
					\soloDim, 1.0,
					\meterId, meterId
				]);
				NodeWatcher.register(coreSynth);

				tracks[id] = (
					id: id,
					label: spec[\label],
					kind: kind,
					designMode: "outSynth",
					designSynth: synth,
					designOutArg: outArg,
					designTargetGroup: outTarget,
					envKey: spec[\envKey],
					envDict: spec[\envDict],
					window: spec[\window],
					openGuiFn: spec[\openGuiFn],
					cleanupFn: spec[\cleanupFn],
					trackBus: trackBus,
					busIndex: trackBus.index,
					numChannels: 2,
					stripGroup: stripGroup,
					coreSynth: coreSynth,
					meterId: meterId,
					createdAt: Main.elapsedTime,
					fxSynths: IdentityDictionary.new,
					fxBuffers: IdentityDictionary.new
				);
				if(isRecording) { this.startTrackRecordingWhenReady(id, tracks[id]) };
				^true;
			} {
				var grp = spec[\group];
				var bus = spec[\bus];
				// If processing an internal private bus (bus.index != 0), place stripGroup BEFORE
				// grp so FX & fader run BEFORE any terminal master synth inside grp writes to bus 0.
				stripGroup = if(bus.index != 0) { Group.before(grp) } { Group.after(grp) };
				NodeWatcher.register(stripGroup);
				coreDefName = if(spec[\numChannels] == 1) { \scPerfMixerCore1 } { \scPerfMixerCore2 };
				coreSynth = Synth.tail(stripGroup, coreDefName, [
					\bus, bus.index,
					\amp, 1.0,
					\pan, 0.0,
					\mute, 0.0,
					\soloDim, 1.0,
					\meterId, meterId
				]);
				NodeWatcher.register(coreSynth);

				tracks[id] = (
					id: id,
					label: spec[\label],
					kind: kind,
					designMode: "inPlaceBus",
					designGroup: grp,
					envKey: spec[\envKey],
					envDict: spec[\envDict],
					window: spec[\window],
					openGuiFn: spec[\openGuiFn],
					cleanupFn: spec[\cleanupFn],
					busIndex: bus.index,
					numChannels: spec[\numChannels],
					stripGroup: stripGroup,
					coreSynth: coreSynth,
					meterId: meterId,
					createdAt: Main.elapsedTime,
					fxSynths: IdentityDictionary.new,
					fxBuffers: IdentityDictionary.new
				);
				if(isRecording) { this.startTrackRecordingWhenReady(id, tracks[id]) };
				^true;
			};
		};

		^false
	}

	*attachProxyController { |id, proxy|
		var ctrl;
		if(controllers[id].notNil) { controllers[id].remove };
		ctrl = SimpleController(proxy)
			.put(\clear, { defer { this.removeTrack(id, restoreRouting: false); this.pushSync(force: false); } })
			.put(\stop, { defer { this.removeTrack(id, restoreRouting: false); this.pushSync(force: false); } })
			.put(\end, { defer { this.removeTrack(id, restoreRouting: false); this.pushSync(force: false); } });
		controllers[id] = ctrl;
	}

	*removeTrack { |id, restoreRouting = true|
		var tr = tracks.removeAt(id);
		if(tr.isNil) { ^this };

		if(tr[\recReadyCtrl].notNil) {
			try { tr[\recReadyCtrl].remove } {};
			tr[\recReadyCtrl] = nil;
		};
		this.stopTrackRecording(id);

		if(controllers[id].notNil) {
			controllers[id].remove;
			controllers.removeAt(id);
		};

		if(tr[\kind] == "voice") {
			if(tr[\voiceSynth].notNil) {
				try { tr[\voiceSynth].set(\gate, 0) } {};
				if(voiceSourceSynth === tr[\voiceSynth]) { voiceSourceSynth = nil };
			};
		};

		if(restoreRouting and: { tr[\kind] == "pbindef" }) {
			var pkey = tr[\pkey];
			var orig = pbindOrigState.removeAt(pkey);
			var pdef = Pdef.all !? { Pdef.all[pkey] };
			if(pdef.notNil and: { orig.notNil }) {
				try {
					Pbindef(pkey, \out, orig[\out], \group, orig[\group]);
				} {};
			};
		};

		if(restoreRouting and: { tr[\kind] == "design" } and: { tr[\designMode] == "outSynth" }) {
			var syn = tr[\designSynth];
			if(syn.notNil and: { syn.isPlaying }) {
				try { syn.set(\out, 0) } {};
			};
		};

		if(tr[\fxBuffers].notNil) {
			var recs = tr[\fxBuffers].values.copy;
			tr[\fxBuffers].clear;
			recs.do { |rec|
				if(rec.isKindOf(Event)) {
					rec[\cancelled] = true;
				};
			};
			if(tr[\stripGroup].notNil and: { tr[\stripGroup].isPlaying }) {
				try { tr[\stripGroup].free } {};
			};
			defer({
				recs.do { |rec|
					if(rec.isKindOf(Event)) {
						if(rec[\freed].not) {
							if(rec[\synth].notNil and: { rec[\synth].isPlaying }) {
								try { rec[\synth].free } {};
							};
							defer({ rec[\freeFn].value }, 0.05);
						};
					} {
						if(rec.notNil) { try { rec.free } {} };
					};
				};
			}, 0.35);
		} {
			if(tr[\stripGroup].notNil and: { tr[\stripGroup].isPlaying }) {
				try { tr[\stripGroup].free } {};
			};
		};

		if(tr[\trackBus].notNil) {
			var tb = tr[\trackBus];
			defer({
				if(tb.notNil) { try { tb.free } {} };
			}, 0.4);
		};
	}

	*teardownAllTracks { |restoreRouting = true|
		tracks.keys.copy.do { |id|
			this.removeTrack(id, restoreRouting: restoreRouting);
		};
	}

	*setFxEnabled { |idStr, fxSlotStr, enableFlag|
		var id = idStr.asSymbol;
		var slot = fxSlotStr.asSymbol;
		var tr = tracks[id];
		var enable = enableFlag.asBoolean;
		// Creative FX first, then Core FX (so Filter/Dist/Comp/Delay/Reverb process Stutter/Spectral/etc.)
		var fxOrder = #[\stutter, \spectral, \pitch, \gate, \reson, \dist, \filter, \comp, \delay, \reverb];
		var defMap = (
			dist: \scPerfFxDist2,
			filter: \scPerfFxFilter2,
			comp: \scPerfFxComp2,
			gate: \scPerfFxGate2,
			reson: \scPerfFxReson2,
			pitch: \scPerfFxPitch2,
			stutter: \scPerfFxStutter2,
			spectral: \scPerfFxSpectral2,
			delay: \scPerfFxDelay2,
			reverb: \scPerfFxReverb2
		);
		var bufBacked = #[\delay, \stutter, \spectral];
		var existing;

		if(tr.isNil or: { tr[\stripGroup].isNil } or: { tr[\stripGroup].isPlaying.not }) { ^this };
		if(tr[\numChannels] == 1) { ^this }; // stereo FX only on stereo tracks
		if(defMap[slot].isNil) { ^this };

		existing = tr[\fxSynths][slot];

		if(enable.not) {
			var bufRec = tr[\fxBuffers].removeAt(slot);
			if(existing.notNil) {
				tr[\fxSynths].removeAt(slot);
				if(bufRec.notNil) {
					bufRec[\cancelled] = true;
					if(existing.isPlaying) {
						try { existing.set(\gate, 0) } {};
					};
					// Safety fallback if /n_go never arrives (e.g. targetNode freed in flight)
					defer({
						if(bufRec[\freed].not) {
							if(existing.isPlaying) {
								try { existing.set(\gate, 0) } {};
							} {
								if(bufRec[\started].not) {
									bufRec[\freeFn].value;
								};
							};
						};
					}, 0.35);
				} {
					try { existing.set(\gate, 0) } {};
				};
				this.pushSync(force: true);
			};
			^this;
		};

		if(existing.notNil and: {
			existing.isPlaying or: {
				tr[\fxBuffers][slot].notNil and: { tr[\fxBuffers][slot][\cancelled].not }
			}
		}) {
			^this;
		};

		// Determine insertion target to preserve strict DAW chain order
		{
			var targetNode = tr[\coreSynth];
			var addAct = \addBefore;
			var idx = fxOrder.indexOf(slot);
			var args = [\bus, tr[\busIndex], \gate, 1];
			var newSynth;

			if(idx.notNil) {
				(idx + 1 .. fxOrder.size - 1).do { |laterIdx|
					var laterSyn = tr[\fxSynths][fxOrder[laterIdx]];
					if(targetNode === tr[\coreSynth] and: { laterSyn.notNil } and: { laterSyn.isPlaying }) {
						targetNode = laterSyn;
					};
				};
			};

			if(bufBacked.includes(slot)) {
				var sr = server.sampleRate ? 48000;
				var bufFrames = if(slot == \spectral) { 1024 } { (sr * 2.0).asInteger };
				var bL = Buffer.new(server, bufFrames, 1);
				var bR = Buffer.new(server, bufFrames, 1);
				var bufRec, ctrl, freeBufsOnce, spawnMsg;

				newSynth = Synth.basicNew(defMap[slot], server);
				NodeWatcher.register(newSynth);

				bufRec = (
					bL: bL,
					bR: bR,
					synth: newSynth,
					freed: false,
					cancelled: false,
					started: false
				);
				freeBufsOnce = {
					if(bufRec[\freed].not) {
						bufRec[\freed] = true;
						if(ctrl.notNil) { ctrl.remove; ctrl = nil };
						if(bL.notNil) { try { bL.free } {} };
						if(bR.notNil) { try { bR.free } {} };
					};
				};
				bufRec[\freeFn] = freeBufsOnce;

				ctrl = SimpleController(newSynth)
					.put(\n_go, {
						bufRec[\started] = true;
						if(bufRec[\cancelled]) {
							try { newSynth.set(\gate, 0) } {};
						} {
							defer({ this.pushSync(force: true) }, 0.01);
						};
					})
					.put(\n_end, {
						// Release non-RT buffers strictly after scsynth confirms node termination
						defer({ freeBufsOnce.value }, 0.03);
					});

				tr[\fxSynths][slot] = newSynth;
				tr[\fxBuffers][slot] = bufRec;

				args = args ++ [\bufL, bL.bufnum, \bufR, bR.bufnum];
				spawnMsg = newSynth.newMsg(targetNode, args, addAct);

				// Atomic server-side completion chain: alloc bL -> alloc bR -> spawn Synth
				bL.alloc({ bR.allocMsg({ spawnMsg }) });

				// Watchdog: if targetNode disappeared before alloc finished, never leak bL/bR buffers
				defer({
					if(bufRec[\started].not and: { bufRec[\freed].not }) {
						bufRec[\cancelled] = true;
						freeBufsOnce.value;
					};
				}, 1.0);
			} {
				newSynth = Synth(defMap[slot], args, targetNode, addAct);
				NodeWatcher.register(newSynth);
				tr[\fxSynths][slot] = newSynth;
				this.pushSync(force: true);
			};
		}.value;
	}

	*freeNestedSynths { |item|
		if(item.isNil) { ^this };
		if(item.isKindOf(Synth) or: { item.isKindOf(Group) }) {
			if(item.nodeID.notNil) { freedDesignIds.add(item.nodeID) };
			try { item.free } {};
		} {
			if(item.isKindOf(Collection)) {
				item.do { |sub| this.freeNestedSynths(sub) };
			};
		};
	}

	*clearDesignSynth {
		var env = currentEnvironment;
		var designTrackIds = List.new;

		try { ScStepSeq.onDesignStopped } {};

		// 1. Stop any Design GUI/polling routines
		if(env.notNil) {
			[\guiRoutine, \pollRoutine, \meterRoutine, \animRoutine, \updateRoutine].do { |rsym|
				if(env[rsym].notNil) {
					try { env[rsym].stop } {};
					env[rsym] = nil;
				};
			};
		};

		// 2. Close all Design GUI windows (both known symbols and any Window instance in currentEnvironment)
		if(env.notNil) {
			var winKeys = IdentitySet.new;
			[\mainWin, \surWin, \win, \guiWin, \synthWin, \designWin].do { |wSym|
				if(env[wSym].notNil) { winKeys.add(wSym) };
			};
			env.keysValuesDo { |k, v|
				if(v.notNil and: { v.class.name == \Window or: { v.respondsTo(\isClosed) and: { v.respondsTo(\close) } } }) {
					winKeys.add(k);
				};
			};
			winKeys.do { |wSym|
				var w = env[wSym];
				env[wSym] = nil;
				if(w.notNil) {
					defer {
						try { if(w.isClosed.not) { w.close } } {};
					};
				};
			};
		};

		// 3. Free all MIDIdefs
		try { MIDIdef.freeAll } {};

		if(env.notNil) {
			// 4. Release/free active note arrays & voice slots
			if(env[\releaseAll].notNil) { try { env[\releaseAll].value } {} };
			[\notes, \zoneNotes, \activeNotes, \voices, \polyNotes].do { |nsym|
				if(env[nsym].notNil) {
					this.freeNestedSynths(env[nsym]);
					env[nsym] = nil;
				};
			};

			// 5. Free monophonic synths, FX synths, and groups
			[\subSynth, \saturnSynth, \monoSynth, \leadSynth, \droneSynth, \synth,
			 \fxSynth, \masterFx, \masterSynth, \globalFx, \outSynth, \limiterSynth,
			 \celestialFx, \ancientFx, \reverbSynth, \delaySynth,
			 \synthGroup, \fxGroup, \masterGroup, \sourceGroup].do { |sym|
				var node = env[sym];
				if(node.notNil) {
					if(node.respondsTo(\nodeID) and: { node.nodeID.notNil }) {
						freedDesignIds.add(node.nodeID);
					};
					try { node.free } {};
					env[sym] = nil;
				};
			};

			// 6. Free control buses dictionary (~buses)
			if(env[\buses].notNil) {
				try {
					env[\buses].do { |b|
						if(b.isKindOf(Bus)) { try { b.free } {} };
					};
				} {};
				env[\buses] = nil;
			};

			// 7. Free Design audio buses (preserving ~synthBus if shared with Compose)
			[\celestialBus, \ancientBus, \masterBus, \fxBus, \cavernaBus,
			 \reverbBus, \delayBus, \modBus, \auxBus].do { |bsym|
				var b = env[bsym];
				if(b.isKindOf(Bus)) {
					try { b.free } {};
					env[bsym] = nil;
				};
			};

			// 8. Clear Design state dictionaries (and any custom dictionary-wrapped Design synth like ~rainJoyDesign)
			[\cc, \ccVals, \ui, \zoneRanges, \patchState, \saturnNote, \releaseAll].do { |dsym|
				env[dsym] = nil;
			};
			env.keys.copy.do { |ekey|
				var eval = env[ekey];
				if(eval.isKindOf(Dictionary) and: {
					[\masterFx, \fxSynth, \fxGroup, \voiceGroup, \synthGroup, \masterBus].any { |k| eval[k].notNil }
				}) {
					if(eval[\window].notNil) {
						var dw = eval[\window];
						defer { try { if(dw.isClosed.not) { dw.close } } {} };
					};
					if(eval[\notes].notNil) {
						this.freeNestedSynths(eval[\notes]);
					};
					[\masterFx, \fxSynth, \fxGroup, \voiceGroup, \synthGroup, \masterGroup, \sourceGroup].do { |nsym|
						var node = eval[nsym];
						if(node.notNil) {
							if(node.respondsTo(\nodeID) and: { node.nodeID.notNil }) {
								freedDesignIds.add(node.nodeID);
							};
							try { node.free } {};
						};
					};
					if(eval[\buses].notNil) {
						try {
							eval[\buses].do { |b|
								if(b.isKindOf(Bus)) { try { b.free } {} };
							};
						} {};
					};
					[\masterBus, \fxBus, \reverbBus, \delayBus].do { |bsym|
						var b = eval[bsym];
						if(b.isKindOf(Bus)) { try { b.free } {} };
					};
					env[ekey] = nil;
				};
			};
		};

		// 9. Clear Design subtractive fallback Ndef if running
		if(server.notNil) {
			var ndefDict = Ndef.dictFor(server);
			if(ndefDict.notNil and: { ndefDict[\subtractiveDesign].notNil }) {
				try { Pbindef(\subtractiveDesignSeq).stop; Pbindef(\subtractiveDesignSeq).clear; } {};
				try { Ndef(\subtractiveDesign).clear(0.15); } {};
			};
		};

		// 10. Remove all Design tracks from mixer and notify IDE
		tracks.keysValuesDo { |tid, tr|
			if(tr[\kind] == "design" or: { tid == 'ndef:subtractiveDesign' }) {
				designTrackIds.add(tid);
			};
		};
		designTrackIds.do { |tid|
			this.removeTrack(tid, restoreRouting: false);
		};
		designMidiRoutes.clear;
		this.pushSync(force: true);
		if(ScIDE.connected) {
			ScIDE.send(\perfMixerDesignCleared, ["ok"]);
		};
	}

	*stopDesignTrack { |id|
		var tr = tracks[id];
		var env = currentEnvironment;
		var dict, ekey, rt, win, cleanupFn;
		if(tr.isNil) { ^this };

		dict = tr[\envDict];
		ekey = tr[\envKey];
		cleanupFn = tr[\cleanupFn];

		// If this track is a legacy top-level ~ Design synth (no dedicated envKey), use global clearDesignSynth
		if(ekey.isNil and: { cleanupFn.isNil }) {
			this.clearDesignSynth;
			^this;
		};

		if(cleanupFn.notNil) {
			try { cleanupFn.value } {};
		} {
			if(dict.notNil and: { dict.isKindOf(Dictionary) }) {
				// Close only this synth's window
				win = this.findWindowInDict(dict) ?? { tr[\window] };
				if(win.notNil) {
					defer { try { if(win.isClosed.not) { win.close } } {} };
				};
				// Free only this synth's routines, nodes, groups, buses
				dict.keysValuesDo { |k, v|
					if(v.isKindOf(Routine) or: { v.isKindOf(Task) }) {
						try { v.stop } {};
					};
					if(v.isKindOf(Synth) or: { v.isKindOf(Group) }) {
						try { freedDesignIds.add(v.nodeID) } {};
						try { v.free } {};
					};
					if(v.isKindOf(Bus) and: { v.index.notNil } and: { v.index >= 2 }) {
						try { v.free } {};
					};
					if(k == \buses and: { v.isKindOf(Dictionary) }) {
						v.values.do { |b|
							if(b.isKindOf(Bus) and: { b.index.notNil }) {
								try { b.free } {};
							};
						};
					};
					if(v.isKindOf(Collection) and: { v.isKindOf(String).not } and: { v.isKindOf(Dictionary).not }) {
						this.freeNestedSynths(v);
					};
				};
			};
		};

		// Free only MIDIdefs owned by this Design synth
		rt = designMidiRoutes.removeAt(id);
		if(rt.notNil and: { rt[\midiDefKeys].notNil } and: { MIDIdef.all.notNil }) {
			rt[\midiDefKeys].do { |mk|
				var mdef = MIDIdef.all[mk];
				if(mdef.notNil) { try { mdef.free } {} };
			};
		};
		if(ekey.notNil and: { MIDIdef.all.notNil }) {
			var pfx = ekey.asString.toLower;
			MIDIdef.all.keys.copy.do { |mk|
				if(mk.asString.toLower.beginsWith(pfx)) {
					try { MIDIdef.all[mk].free } {};
				};
			};
		};

		if(ekey.notNil and: { env.notNil }) {
			try { env.removeAt(ekey) } {};
		};
		if(tr[\designSynth].notNil) {
			try { freedDesignIds.add(tr[\designSynth].nodeID) } {};
		};
		if(tr[\designGroup].notNil) {
			try { freedDesignIds.add(tr[\designGroup].nodeID) } {};
		};

		this.removeTrack(id, restoreRouting: false);
		this.pushSync(force: true);
	}

	*openDesignUi { |idStr|
		var id = idStr.asSymbol;
		var tr = tracks[id];
		var win, openFn;
		if(tr.isNil) { ^false };

		// Refresh live window reference from envDict
		win = if(tr[\envDict].notNil) { this.findWindowInDict(tr[\envDict]) } { nil };
		if(win.isNil) { win = tr[\window] };

		if(win.notNil) {
			var isClosed = false;
			try { isClosed = win.isClosed } { isClosed = true };
			if(isClosed.not) {
				defer {
					try {
						if(win.respondsTo(\unminimize)) { win.unminimize };
						win.visible_(true);
						win.front;
					} {};
				};
				^true;
			};
		};

		openFn = tr[\openGuiFn];
		if(openFn.isNil and: { tr[\envDict].notNil }) {
			openFn = this.findOpenGuiFn(tr[\envDict]);
		};
		if(openFn.notNil) {
			defer {
				var prevWins = try { Window.allWindows.copy } { [] };
				try { openFn.value } {};
				defer({
					var newWin = if(tr[\envDict].notNil) { this.findWindowInDict(tr[\envDict]) } { nil };
					var isStillClosed = if(newWin.notNil) { try { newWin.isClosed } { true } } { true };
					if(isStillClosed) {
						try {
							newWin = Window.allWindows.detect { |w|
								prevWins.includes(w).not and: { try { w.isClosed.not } { false } }
							};
						} {};
					};
					if(newWin.notNil) {
						tr[\window] = newWin;
						try {
							if(newWin.respondsTo(\unminimize)) { newWin.unminimize };
							newWin.visible_(true);
							newWin.front;
						} {};
					};
					this.pushSync(force: true);
				}, 0.25);
			};
			^true;
		};
		^false
	}

	*requestOpenDesignUi { |id, data|
		this.openDesignUi(data.asString);
	}

	*stopTrack { |idStr|
		var id = idStr.asSymbol;
		var tr = tracks[id];
		var sName = idStr.asString;

		if(sName == "design" or: { sName == "design:*" } or: { sName == "clear_design" }) {
			this.clearDesignSynth;
			^this;
		};

		if(tr.notNil) {
			var kind = tr[\kind];
			if(kind == "ndef" or: { kind == "submix" }) {
				var proxy = tr[\proxy];
				if(id == 'ndef:subtractiveDesign') {
					this.clearDesignSynth;
					^this;
				};
				if(proxy.notNil) {
					proxy.objects.do { |ctrl|
						var src = ctrl.tryPerform(\source);
						if(src.isKindOf(Pbindef) or: { src.isKindOf(PbindProxy) }) {
							try { src.stop } {};
						};
					};
					try {
						proxy.fadeTime = 1.5;
						proxy.clear(1.5);
					} {};
				};
			} {
				if(kind == "pbindef") {
					if(tr[\pdef].notNil) {
						try { tr[\pdef].stop } {};
					};
				} {
					if(kind == "design") {
						this.stopDesignTrack(id);
						^this;
					};
					if(kind == "voice") {
						this.setVoiceEnabled(false);
						^this;
					};
				};
			};
			this.removeTrack(id, restoreRouting: (kind == "pbindef"));
			this.pushSync(force: true);
			^this;
		};

		// Fallback by prefix if track already vanished
		if(sName.beginsWith("design:")) {
			this.clearDesignSynth;
			^this;
		};
		if(sName.beginsWith("ndef:")) {
			var key = sName.copyToEnd(5).asSymbol;
			if(key == \subtractiveDesign) {
				this.clearDesignSynth;
				^this;
			};
			try { Ndef(key).fadeTime = 1.5; Ndef(key).clear(1.5); } {};
		};
		if(sName.beginsWith("pbindef:")) {
			var key = sName.copyToEnd(8).asSymbol;
			try { Pbindef(key).stop; } {};
		};
	}

	*pushSync { |force = false|
		var list, sig;
		if(this.isIDEProcess.not) { ^this };

		list = tracks.values.asArray.sort { |a, b| a[\meterId] < b[\meterId] }.collect { |tr|
			var fx = tr[\fxSynths];
			var winOpen = 0, canReopen = 0, winTitle = tr[\label].asString;
			if(tr[\kind] == "design") {
				var win = if(tr[\envDict].notNil) { this.findWindowInDict(tr[\envDict]) } { nil };
				var openFn = tr[\openGuiFn] ?? { if(tr[\envDict].notNil) { this.findOpenGuiFn(tr[\envDict]) } { nil } };
				if(win.isNil or: { try { win.isClosed } { true } }) {
					if(tr[\window].notNil and: { try { tr[\window].isClosed.not } { false } }) {
						win = tr[\window];
					};
				};
				if(win.isNil) { win = tr[\window] };
				if(win.notNil) {
					try {
						if(win.isClosed.not) {
							winOpen = 1;
							if(win.name.asString.notEmpty) { winTitle = win.name.asString };
						};
					} {};
				};
				if(winOpen == 1 or: { openFn.notNil }) { canReopen = 1 };
			};
			[
				tr[\id].asString,
				tr[\label].asString,
				tr[\kind].asString,
				tr[\meterId].asInteger,
				tr[\numChannels].asInteger,
				tr[\busIndex].asInteger,
				tr[\coreSynth].tryPerform(\nodeID) ? -1,
				fx[\dist].tryPerform(\nodeID) ? -1,
				fx[\comp].tryPerform(\nodeID) ? -1,
				fx[\delay].tryPerform(\nodeID) ? -1,
				fx[\reverb].tryPerform(\nodeID) ? -1,
				fx[\filter].tryPerform(\nodeID) ? -1,
				fx[\stutter].tryPerform(\nodeID) ? -1,
				fx[\spectral].tryPerform(\nodeID) ? -1,
				fx[\pitch].tryPerform(\nodeID) ? -1,
				fx[\gate].tryPerform(\nodeID) ? -1,
				fx[\reson].tryPerform(\nodeID) ? -1,
				winOpen,
				canReopen,
				winTitle
			]
		};

		sig = list.asString;
		if(force or: { sig != lastSyncSignature }) {
			lastSyncSignature = sig;
			if(ScIDE.connected) {
				ScIDE.send(\perfMixerSync, list);
			};
		};
	}

	*debugTracks { ^tracks }
	*debugRecHistory { ^recHistory }

	// ========================================================================
	// Multitrack Performance Recording (DiskOut per voice + Master Mix)
	// ========================================================================

	*sanitizeFileName { |str|
		var out = "";
		str.asString.do { |ch|
			if(ch.isAlphaNum or: { ch == $_ } or: { ch == $- }) {
				out = out ++ ch;
			} {
				out = out ++ "_";
			};
		};
		if(out.isEmpty) { out = "track" };
		^out;
	}

	*startRecording { |dirPath|
		var cleanDir;
		if(server.isNil) {
			this.initForIDE(Server.default);
		};
		if(server.isNil or: { server.serverRunning.not }) {
			this.pushRecState(\perfMixerRecState);
			^false;
		};
		if(dirPath.isNil or: { dirPath.asString.isEmpty }) { ^false };
		cleanDir = dirPath.asString.replace("\\", "/");
		if(cleanDir.endsWith("/")) { cleanDir = cleanDir.copyRange(0, cleanDir.size - 2) };
		if(isRecording) {
			if(recMasterActive.isNil) {
				this.startMasterRecording;
			};
			this.pushRecState(\perfMixerRecState);
			^true;
		};

		this.ensureSynthDefs;
		this.ensureGroups;

		recDir = cleanDir;
		File.mkdir(recDir);
		recStartTime = Main.elapsedTime;
		recSampleRate = (server.sampleRate ? 48000).asFloat;
		recTakeCounter = 0;
		recTrackActive = IdentityDictionary.new;
		recMasterActive = nil;
		recHistory = List.new;
		isRecording = true;

		this.startMasterRecording;

		// Attach recorders to all currently active tracks immediately (offset = 0)
		tracks.values.asArray.sort { |a, b| a[\meterId] < b[\meterId] }.do { |tr|
			this.startTrackRecording(tr[\id], tr);
		};

		this.pushRecState(\perfMixerRecState);
		^true;
	}

	*startMasterRecording {
		var offsetSec, takeIdx, rawPath, buf, recSynth, entry, ctrl, closeBufOnce;
		if(isRecording.not or: { server.isNil } or: { server.serverRunning.not }) { ^this };
		if(recMasterActive.notNil) {
			this.stopRecEntry(recMasterActive);
			recMasterActive = nil;
		};

		offsetSec = (Main.elapsedTime - recStartTime).max(0.0);
		takeIdx = recTakeCounter;
		recTakeCounter = recTakeCounter + 1;

		rawPath = recDir ++ "/raw_" ++ takeIdx.asString.padLeft(2, "0") ++ "_master_mix.wav";
		buf = Buffer.new(server, 65536, 2);
		recSynth = Synth.basicNew(\scPerfMixerRec2, server);
		NodeWatcher.register(recSynth);

		entry = (
			takeIdx: takeIdx,
			id: \master_mix,
			label: "master_mix",
			kind: "master",
			rawPath: rawPath,
			offsetSec: offsetSec,
			startElapsed: Main.elapsedTime,
			endElapsed: nil,
			numChannels: 2,
			sampleRate: recSampleRate,
			buf: buf,
			synth: recSynth,
			started: false,
			cancelled: false,
			closed: false
		);

		closeBufOnce = {
			if(entry[\closed].not) {
				entry[\closed] = true;
				if(ctrl.notNil) { ctrl.remove; ctrl = nil };
				if(buf.notNil) { try { buf.close({ |b| b.freeMsg }) } {} };
			};
		};
		entry[\closeFn] = closeBufOnce;

		ctrl = SimpleController(recSynth)
			.put(\n_go, {
				entry[\started] = true;
				if(entry[\cancelled]) {
					try { recSynth.free } {};
				};
			})
			.put(\n_end, {
				if(entry[\endElapsed].isNil) { entry[\endElapsed] = Main.elapsedTime };
				defer({ closeBufOnce.value }, 0.03);
			});

		recMasterActive = entry;
		recHistory.add(entry);

		// Add at very tail of masterGroup (strictly after masterSafetySynth) so it captures post-limiter bus 0
		{
			var recTarget = if(masterGroup.notNil and: { masterGroup.isPlaying }) { masterGroup } { RootNode(server) };
			buf.alloc({
				buf.writeMsg(rawPath, "wav", "float", 0, 0, true, {
					recSynth.newMsg(recTarget, [\bus, 0, \bufnum, buf.bufnum], \addToTail)
				})
			});
		}.value;
	}

	*startTrackRecordingWhenReady { |id, tr|
		var grp;
		if(isRecording.not or: { tr.isNil } or: { tr[\coreSynth].isNil }) { ^this };
		// Lazily restart master_mix recording after CmdPeriod only once a real track attaches
		if(recMasterActive.isNil) {
			this.startMasterRecording;
		};
		grp = tr[\stripGroup];
		if(forceTestMode or: { grp.notNil and: { grp.isPlaying } }) {
			this.startTrackRecording(id, tr);
		} {
			if(grp.notNil) {
				var readyCtrl;
				if(tr[\recReadyCtrl].notNil) { try { tr[\recReadyCtrl].remove } {} };
				readyCtrl = SimpleController(grp).put(\n_go, {
					readyCtrl.remove;
					if(tr[\recReadyCtrl] === readyCtrl) { tr[\recReadyCtrl] = nil };
					defer {
						if(isRecording and: { tracks[id] === tr } and: { recTrackActive[id].isNil }) {
							this.startTrackRecording(id, tr);
						};
					};
				});
				tr[\recReadyCtrl] = readyCtrl;
			};
		};
	}

	*startTrackRecording { |id, tr|
		var offsetSec, takeIdx, safeLabel, rawPath, numCh, defName, buf, recSynth, entry, ctrl, closeBufOnce;
		if(isRecording.not or: { server.isNil } or: { server.serverRunning.not }) { ^this };
		if(tr.isNil or: { tr[\coreSynth].isNil }) { ^this };

		// Stop any previous recorder for the same track id
		if(recTrackActive[id].notNil) {
			this.stopTrackRecording(id);
		};

		offsetSec = (Main.elapsedTime - recStartTime).max(0.0);
		takeIdx = recTakeCounter;
		recTakeCounter = recTakeCounter + 1;

		safeLabel = this.sanitizeFileName(tr[\label]);
		rawPath = recDir ++ "/raw_" ++ takeIdx.asString.padLeft(2, "0") ++ "_" ++ safeLabel ++ ".wav";
		numCh = tr[\numChannels].clip(1, 2);
		defName = if(numCh == 1) { \scPerfMixerRec1 } { \scPerfMixerRec2 };

		buf = Buffer.new(server, 65536, numCh);
		recSynth = Synth.basicNew(defName, server);
		NodeWatcher.register(recSynth);

		entry = (
			takeIdx: takeIdx,
			id: id,
			label: tr[\label].asString,
			kind: tr[\kind].asString,
			rawPath: rawPath,
			offsetSec: offsetSec,
			startElapsed: Main.elapsedTime,
			endElapsed: nil,
			numChannels: numCh,
			sampleRate: recSampleRate,
			buf: buf,
			synth: recSynth,
			started: false,
			cancelled: false,
			closed: false
		);

		closeBufOnce = {
			if(entry[\closed].not) {
				entry[\closed] = true;
				if(ctrl.notNil) { ctrl.remove; ctrl = nil };
				if(buf.notNil) { try { buf.close({ |b| b.freeMsg }) } {} };
			};
		};
		entry[\closeFn] = closeBufOnce;

		ctrl = SimpleController(recSynth)
			.put(\n_go, {
				entry[\started] = true;
				if(entry[\cancelled]) {
					try { recSynth.free } {};
				};
			})
			.put(\n_end, {
				if(entry[\endElapsed].isNil) { entry[\endElapsed] = Main.elapsedTime };
				defer({ closeBufOnce.value }, 0.03);
			});

		recTrackActive[id] = entry;
		recHistory.add(entry);

		// Place strictly after coreSynth so we capture post-FX, post-fader, post-pan audio
		buf.alloc({
			buf.writeMsg(rawPath, "wav", "float", 0, 0, true, {
				recSynth.newMsg(tr[\coreSynth], [\bus, tr[\busIndex], \bufnum, buf.bufnum], \addAfter)
			})
		});

		this.pushRecState(\perfMixerRecState);
	}

	*stopRecEntry { |entry|
		var syn;
		if(entry.isNil) { ^this };
		entry[\cancelled] = true;
		if(entry[\endElapsed].isNil) { entry[\endElapsed] = Main.elapsedTime };
		syn = entry[\synth];
		if(syn.notNil and: { syn.isPlaying }) {
			try { syn.free } {};
		};
		// Safety fallback to ensure buffer is always closed & freed even if /n_end already passed or never arrives
		defer({
			if(entry[\closed].not) {
				entry[\closeFn].value;
			};
		}, 0.12);
	}

	*stopTrackRecording { |id|
		var entry = recTrackActive.removeAt(id);
		if(entry.notNil) {
			this.stopRecEntry(entry);
		};
	}

	*closeAllActiveRecorders {
		recTrackActive.keys.copy.do { |id|
			this.stopTrackRecording(id);
		};
		if(recMasterActive.notNil) {
			this.stopRecEntry(recMasterActive);
			recMasterActive = nil;
		};
	}

	*abortRecordingOnServerQuit {
		isRecording = false;
		recTrackActive.do { |entry|
			entry[\cancelled] = true;
			entry[\closed] = true;
			if(entry[\endElapsed].isNil) { entry[\endElapsed] = Main.elapsedTime };
		};
		recTrackActive.clear;
		if(recMasterActive.notNil) {
			recMasterActive[\cancelled] = true;
			recMasterActive[\closed] = true;
			if(recMasterActive[\endElapsed].isNil) { recMasterActive[\endElapsed] = Main.elapsedTime };
			recMasterActive = nil;
		};
		this.pushRecState(\perfMixerRecStopped);
	}

	*stopRecording {
		if(isRecording.not) {
			this.pushRecState(\perfMixerRecStopped);
			^this;
		};
		isRecording = false;
		this.closeAllActiveRecorders;
		// Allow scsynth ~0.25s to complete /b_close + /b_free and flush WAV headers
		defer({
			this.pushRecState(\perfMixerRecStopped);
		}, 0.25);
	}

	*recHistoryPayload {
		var now = Main.elapsedTime;
		^recHistory.asArray.collect { |e|
			var endT = e[\endElapsed] ? now;
			var dur = (endT - e[\startElapsed]).max(0.0);
			[
				e[\takeIdx].asInteger,
				e[\id].asString,
				e[\label].asString,
				e[\kind].asString,
				e[\rawPath].asString,
				e[\offsetSec].asFloat,
				dur.asFloat,
				e[\numChannels].asInteger,
				e[\sampleRate].asFloat
			]
		};
	}

	*pushRecState { |selector = \perfMixerRecState|
		var payload;
		if(this.isIDEProcess.not) { ^this };
		payload = [
			if(isRecording) { 1 } { 0 },
			recDir.asString,
			if(isRecording) { (Main.elapsedTime - recStartTime).max(0.0) } { 0.0 },
			this.recHistoryPayload
		];
		if(ScIDE.connected) {
			ScIDE.send(selector, payload);
		};
	}

	// ScIDE.request entry points
	*requestInit { |id, data|
		this.initForIDE(Server.default);
		if(data.notNil and: { data.size > 0 }) {
			this.setMeterPort(data.asInteger);
		};
		this.pushSync(force: true);
		this.pushVoiceState;
	}

	*requestSyncNow { |id, data|
		this.reconcile;
		this.pushSync(force: true);
	}

	*requestSetMeterPort { |id, data|
		this.setMeterPort(data.asInteger);
	}

	*requestSetEnabled { |id, data|
		this.setEnabled(data == "1" or: { data == "true" });
	}

	*requestSetFxEnabled { |id, data|
		var parts = data.asString.split($|);
		if(parts.size >= 3) {
			this.setFxEnabled(parts[0], parts[1], parts[2] == "1");
		};
	}

	*requestStopTrack { |id, data|
		this.stopTrack(data.asString);
	}

	*requestClearDesign { |id, data|
		this.clearDesignSynth;
	}

	// ========================================================================
	// Per-Track MIDI Controller Routing for Design Synthesizers
	// ========================================================================

	*isDesignTrack { |tid, tr|
		if(tr.isNil) { ^false };
		^(tr[\kind] == "design" or: { tid == 'ndef:subtractiveDesign' })
	}

	*hasCustomMidiRouteForKey { |midiDefKey|
		if(designMidiRoutes.isNil) { ^false };
		designMidiRoutes.keysValuesDo { |tid, rt|
			if(rt.notNil and: { rt[\midiDefKeys].notNil } and: { rt[\midiDefKeys].includes(midiDefKey) }) {
				var sp = (rt[\spec] ? "auto").asString;
				if(sp != "auto" and: { sp.notEmpty }) { ^true };
			};
		};
		^false
	}

	*getMidiDefKeysForDesign { |designIdOrLabel|
		var target = designIdOrLabel.asString;
		var stripped = if(target.beginsWith("design:")) { target.copyToEnd(7) } { target };
		var result = [];
		this.syncDesignMidiOwnership;
		if(designMidiRoutes.isNil) { ^result };
		designMidiRoutes.keysValuesDo { |tid, rt|
			var tr = tracks[tid];
			var lbl = if(tr.notNil) { tr[\label].asString } { "" };
			if(tid.asString == target or: { tid.asString == ("design:" ++ stripped) } or: { lbl == stripped } or: { lbl == target }) {
				if(rt.notNil and: { rt[\midiDefKeys].notNil }) {
					result = rt[\midiDefKeys].asArray;
				};
			};
		};
		^result
	}

	*designStemFromLabel { |labelStr|
		var stem = (labelStr ? "").asString.toLower;
		["masterfx", "fxsynth", "mastersynth", "globalfx", "master", "limiter", "outfx", "out"].do { |sfx|
			if(stem.endsWith(sfx) and: { stem.size > (sfx.size + 2) }) {
				stem = stem[0 .. (stem.size - sfx.size - 1)];
			};
		};
		^stem
	}

	*midiDefKeyMatchesDesign { |midiKey, labelStr, envKey = nil|
		var kLower = midiKey.asString.toLower;
		var lbl = (labelStr ? "").asString.toLower;
		var stem = this.designStemFromLabel(lbl);
		var ek = if(envKey.notNil) { envKey.asString.toLower } { "" };
		if(lbl.size >= 3 and: { kLower.contains(lbl) }) { ^true };
		if(stem.size >= 3 and: { kLower.contains(stem) }) { ^true };
		if(ek.size >= 3 and: { kLower.contains(ek) }) { ^true };
		^false
	}

	*midiDefKeyMatchesUnreconciledEnvDesign { |midiKey, activeDesignIds|
		var env = currentEnvironment;
		var activeEnvKeys = IdentitySet.new;
		var activeLabels = IdentitySet.new;
		var found = false;
		if(env.isNil) { ^false };
		activeDesignIds.do { |tid|
			var tr = tracks[tid];
			if(tr.notNil) {
				if(tr[\envKey].notNil) { activeEnvKeys.add(tr[\envKey]) };
				if(tr[\label].notNil) { activeLabels.add(tr[\label].asString.toLower.asSymbol) };
			};
		};
		env.keysValuesDo { |ekey, eval|
			if(found.not and: { eval.isKindOf(Dictionary) } and: { activeEnvKeys.includes(ekey).not }) {
				var looksLikeDesign = eval[\masterFx].notNil or: { eval[\fxSynth].notNil }
					or: { eval[\synthGroup].notNil } or: { eval[\fxGroup].notNil }
					or: { eval[\ccVals].notNil } or: { eval[\cc].notNil };
				if(looksLikeDesign) {
					var candLabel = "";
					[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth].do { |sym|
						var sv = eval[sym];
						if(candLabel.isEmpty and: { sv.isKindOf(Synth) }) {
							candLabel = sv.defName.asString;
						};
					};
					if(candLabel.isEmpty) { candLabel = ekey.asString };
					if(activeLabels.includes(candLabel.toLower.asSymbol).not) {
						if(this.midiDefKeyMatchesDesign(midiKey, candLabel, ekey)) {
							found = true;
						};
					};
				};
			};
		};
		^found
	}

	*syncDesignMidiOwnership {
		var activeDesignIds = List.new;
		var allKeys, claimedKeys = IdentitySet.new;

		tracks.keysValuesDo { |tid, tr|
			if(this.isDesignTrack(tid, tr)) {
				activeDesignIds.add(tid);
				if(designMidiRoutes[tid].isNil) {
					designMidiRoutes[tid] = (spec: "auto", midiDefKeys: IdentitySet.new);
				};
			};
		};

		// Prune routes for removed tracks whose MIDIdefs are no longer live
		designMidiRoutes.keys.copy.do { |tid|
			if(activeDesignIds.includes(tid).not) {
				var rt = designMidiRoutes[tid];
				var hasLiveDefs = rt.notNil and: { rt[\midiDefKeys].notNil } and: {
					rt[\midiDefKeys].any { |k| MIDIdef.all.notNil and: { MIDIdef.all[k].notNil } }
				};
				if(hasLiveDefs.not) {
					designMidiRoutes.removeAt(tid);
				};
			};
		};

		if(MIDIdef.all.isNil or: { MIDIdef.all.isEmpty } or: { activeDesignIds.isEmpty }) { ^this };

		allKeys = MIDIdef.all.keys.asArray;

		// Remove dead MIDIdef keys and repair any stolen/mis-assigned keys when a better owner exists
		designMidiRoutes.keysValuesDo { |tid, rt|
			var ks = rt[\midiDefKeys];
			var tr = tracks[tid];
			ks.copy.do { |k|
				if(MIDIdef.all[k].isNil) {
					ks.remove(k);
				} {
					var matchesSelf = tr.notNil and: { this.midiDefKeyMatchesDesign(k, tr[\label], tr[\envKey]) };
					if(matchesSelf.not) {
						var betterTid = activeDesignIds.detect { |otherTid|
							var otr = tracks[otherTid];
							(otherTid != tid) and: { otr.notNil } and: { this.midiDefKeyMatchesDesign(k, otr[\label], otr[\envKey]) }
						};
						if(betterTid.notNil) {
							ks.remove(k);
							designMidiRoutes[betterTid][\midiDefKeys].add(k);
						} {
							if(this.midiDefKeyMatchesUnreconciledEnvDesign(k, activeDesignIds)) {
								ks.remove(k);
							};
						};
					};
				};
			};
		};

		// Collect all live claimed keys after repair pass
		designMidiRoutes.keysValuesDo { |tid, rt|
			if(rt.notNil and: { rt[\midiDefKeys].notNil }) {
				rt[\midiDefKeys].do { |k| claimedKeys.add(k) };
			};
		};

		// Assign unclaimed MIDIdefs by label/stem/envKey match first; NEVER steal a key belonging
		// to a newly-evaluated Design synth in currentEnvironment whose track hasn't reconciled yet.
		allKeys.do { |k|
			if(claimedKeys.includes(k).not) {
				var matchedTid = nil;
				activeDesignIds.do { |tid|
					var tr = tracks[tid];
					if(matchedTid.isNil and: { tr.notNil } and: { this.midiDefKeyMatchesDesign(k, tr[\label], tr[\envKey]) }) {
						matchedTid = tid;
					};
				};
				if(matchedTid.isNil) {
					if(this.midiDefKeyMatchesUnreconciledEnvDesign(k, activeDesignIds).not) {
						matchedTid = activeDesignIds.last;
					};
				};
				if(matchedTid.notNil and: { designMidiRoutes[matchedTid].notNil }) {
					designMidiRoutes[matchedTid][\midiDefKeys].add(k);
					claimedKeys.add(k);
				};
			};
		};
	}

	*connectMidiEndpointByUid { |uid|
		var foundDev = nil;
		if(forceTestMode or: { Platform.ideName.asSymbol == \scval }) { ^nil };
		if(MIDIClient.initialized.not) {
			try { MIDIClient.init(verbose: false) } {};
		};
		if(MIDIClient.sources.notNil) {
			MIDIClient.sources.do { |src, idx|
				if(foundDev.isNil and: { src.uid == uid }) {
					foundDev = src;
					try { MIDIIn.connect(idx, src) } {};
				};
			};
		};
		^foundDev
	}

	*rebindTrackMidiDefs { |tid, newSrcId, omni = false, disabled = false|
		var rt, targetKeys, targetSrc, reboundCount = 0;
		this.syncDesignMidiOwnership;

		rt = designMidiRoutes[tid];
		if(rt.isNil) {
			rt = (spec: "auto", midiDefKeys: IdentitySet.new);
			designMidiRoutes[tid] = rt;
		};

		targetKeys = rt[\midiDefKeys].asArray;
		if(targetKeys.isEmpty and: { MIDIdef.all.notNil }) {
			// Fallback when a single Design track owns all current MIDIdefs
			targetKeys = MIDIdef.all.keys.asArray;
			targetKeys.do { |k| rt[\midiDefKeys].add(k) };
		};

		targetSrc = if(omni) { nil } { newSrcId };

		targetKeys.do { |k|
			var mdef = MIDIdef.all !? { |d| d[k] };
			if(mdef.notNil) {
				if(disabled) {
					try { mdef.disable } {};
					reboundCount = reboundCount + 1;
				} {
					var fn = mdef.func;
					var mNum = mdef.msgNum;
					var ch = mdef.chan;
					var mType = mdef.msgType;
					var argT = mdef.argTemplate;
					var disp = mdef.dispatcher;
					if(fn.notNil and: { mType.notNil }) {
						try { mdef.free } {};
						try {
							var rebuilt = MIDIdef.new(k, fn, mNum, ch, mType, targetSrc, argT, disp);
							rebuilt.enable;
							reboundCount = reboundCount + 1;
						} {};
					};
				};
			};
		};
		^reboundCount
	}

	*setTrackMidiSource { |idStr, specStr|
		var tid = idStr.asSymbol;
		var spec = specStr.asString.stripWhiteSpace;
		var boundDev = "Auto", boundUidStr = "nil", reboundCount = 0;
		var dev, uid;

		if(spec.isEmpty) { spec = "auto" };
		if(designMidiRoutes[tid].isNil) {
			designMidiRoutes[tid] = (spec: spec, midiDefKeys: IdentitySet.new);
		} {
			designMidiRoutes[tid][\spec] = spec;
		};

		if(spec == "none") {
			reboundCount = this.rebindTrackMidiDefs(tid, nil, false, true);
			boundDev = "None (Off)";
			boundUidStr = "none";
		} {
			if(spec == "omni") {
				if(forceTestMode.not and: { Platform.ideName.asSymbol != \scval }) {
					if(MIDIClient.initialized.not) { try { MIDIClient.init(verbose: false) } {} };
					try {
						MIDIClient.externalSources.do { |src, idx| MIDIIn.connect(idx, src) };
					} {};
				};
				reboundCount = this.rebindTrackMidiDefs(tid, nil, true, false);
				boundDev = "All MIDI Controllers (Omni)";
				boundUidStr = "nil";
			} {
				if(spec.beginsWith("uid:")) {
					var rest = spec.copyToEnd(4);
					var parts = rest.split($|);
					uid = parts[0].asInteger;
					dev = this.connectMidiEndpointByUid(uid);
					reboundCount = this.rebindTrackMidiDefs(tid, uid, false, false);
					boundDev = if(dev.notNil) {
						dev.device.asString ++ " (" ++ dev.name.asString ++ ")"
					} {
						if(parts.size >= 2) { parts[1].asString } { "UID " ++ uid.asString }
					};
					boundUidStr = uid.asString;
				} {
					// "auto" -> use ScStepSeq preferred endpoint if available, else omni
					dev = try { ScStepSeq.resolvePreferredEndpoint } { nil };
					if(dev.notNil) {
						this.connectMidiEndpointByUid(dev.uid);
						reboundCount = this.rebindTrackMidiDefs(tid, dev.uid, false, false);
						boundDev = dev.device.asString ++ " (" ++ dev.name.asString ++ ")";
						boundUidStr = dev.uid.asString;
					} {
						reboundCount = this.rebindTrackMidiDefs(tid, nil, true, false);
						boundDev = "Auto (Omni)";
						boundUidStr = "nil";
					};
				};
			};
		};

		if(Platform.ideName.asSymbol == \scqt and: { ScIDE.connected }) {
			ScIDE.send(\perfMixerTrackMidiRoute, [tid.asString, spec, boundDev, boundUidStr, reboundCount]);
		};
		^reboundCount
	}

	*requestSetTrackMidi { |id, data|
		var str = data.asString;
		var sep = str.find("|");
		if(sep.notNil) {
			var tid = str.copyRange(0, sep - 1);
			var spec = str.copyToEnd(sep + 1);
			this.setTrackMidiSource(tid, spec);
		};
	}

	*requestStartRec { |id, data|
		if(server.isNil) {
			this.initForIDE(Server.default);
		};
		this.startRecording(data.asString);
	}

	*requestStopRec { |id, data|
		this.stopRecording;
	}

	// ========================================================================
	// Persistent Performer Voice Live Audio Track (X-Append / Performance Mixer)
	// ========================================================================

	*setVoiceEnabled { |flag|
		var defsWereLoaded;
		voiceEnabled = flag.asBoolean;
		if(server.isNil) {
			this.initForIDE(Server.default);
		};
		if(server.notNil and: { server.serverRunning } and: { enabled }) {
			defsWereLoaded = synthDefsLoaded;
			this.ensureSynthDefs;
			if(voiceEnabled and: { defsWereLoaded.not }) {
				// Give scsynth a brief moment to compile newly sent SynthDefs before spawning \scPerfMixerVoiceIn2
				defer({
					if(server.notNil and: { server.serverRunning } and: { enabled }) {
						this.ensureGroups;
						this.reconcile;
						this.pushSync(force: true);
						this.pushVoiceState;
					};
				}, 0.08);
				this.pushVoiceState;
				^this;
			};
			this.ensureGroups;
			this.reconcile;
		} {
			if(voiceEnabled.not) {
				this.removeTrack('voice:performer', restoreRouting: false);
			};
		};
		this.pushSync(force: true);
		this.pushVoiceState;
	}

	*setVoiceGain { |amp|
		var tr;
		voiceGain = amp.asFloat.clip(0.0, 4.0);
		tr = tracks['voice:performer'];
		if(tr.notNil and: { tr[\coreSynth].notNil }) {
			try { tr[\coreSynth].set(\amp, voiceGain) } {};
		};
		this.pushVoiceState;
	}

	*setVoiceInBus { |ch|
		var tr;
		voiceInBus = ch.asInteger.max(0);
		tr = tracks['voice:performer'];
		if(tr.notNil and: { tr[\voiceSynth].notNil }) {
			tr[\inBus] = voiceInBus;
			try { tr[\voiceSynth].set(\inBus, voiceInBus) } {};
		};
		this.pushVoiceState;
	}

	*pushVoiceState {
		if(this.isIDEProcess.not) { ^this };
		if(ScIDE.connected) {
			ScIDE.send(\perfMixerVoiceState, [
				if(voiceEnabled) { 1 } { 0 },
				voiceGain.asFloat,
				voiceInBus.asInteger
			]);
		};
	}

	*requestSetVoiceEnabled { |id, data|
		var s = data.asString.stripWhiteSpace.toLower;
		this.setVoiceEnabled(s == "1" or: { s == "true" });
	}

	*requestSetVoiceGain { |id, data|
		this.setVoiceGain(data.asFloat);
	}

	*requestSetVoiceInBus { |id, data|
		this.setVoiceInBus(data.asInteger);
	}
}
