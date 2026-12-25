ScStepSeq {
	classvar <server;
	classvar <enabled = true;
	classvar <>forceTestMode = false;
	classvar <oscPort = 0;
	classvar oscAddr;
	classvar reconcileTask;
	classvar initialized = false;

	// Transport & Global Sequencer State
	classvar <playing = false;
	classvar seqClock;
	classvar seqRoutine;
	classvar seqGen = 0;
	classvar <bpm = 120.0;
	classvar <divIdx = 2;        // 0=1/4, 1=1/8, 2=1/16, 3=1/8T, 4=1/16T, 5=1/32
	classvar <numSteps = 4;      // 1 .. 16 (defaults to 4 steps)
	classvar <dirMode = 0;       // 0=Fwd, 1=Rev, 2=PingPong, 3=Rand, 4=Euclid
	classvar <swing = 0.0;       // 0.0 .. 0.75
	classvar <gateScale = 0.75;  // 0.1 .. 1.5
	classvar <octaveShift = 0;   // -3 .. +3
	classvar <midiChan = 0;      // 0 .. 15
	classvar <targetCcNum = 74;  // CC num for per-step CC modulation lane
	classvar <euclidHits = 5;    // used when dirMode == 4 or Euclidean preset

	// Step Array (16 steps)
	classvar <steps;
	classvar stepCursor = 0;
	classvar pingDir = 1;
	classvar stepPhaseToggle = 0;

	// 5 MIDI Effects
	classvar <fx;

	// Sounding Note Tracking for zero stuck notes
	classvar activeNoteCounts;    // IdentityDictionary: key "src|chan|note" -> Event(src, chan, note, count)
	classvar noteOffGen = 0;

	// Active Design Synth Context (scoped strictly to Design on X-Append)
	classvar <designActive = false;
	classvar <designLabel = "";
	classvar <designPrefix = "";
	classvar <targetDesignLabel = "";
	classvar <designZones;       // Array of [min, max] pairs
	classvar <designCcTargets;   // Array of [label, ccNum] pairs
	classvar xAppendDesignHint = false;
	classvar xAppendDesignLabel = "";
	classvar xAppendDesignPrefix = "";

	// MIDI Controller Selection for Design Synths
	classvar <preferredMidiUid = nil;
	classvar <preferredMidiLabel = "";
	classvar <preferredMidiOmni = false;
	classvar lastSyncSignature = "";
	classvar lastStepsSignature = "";

	// Parallel Per-Synth Sequencer Registry (one independent sequencer per active Design synth)
	classvar <instances;         // IdentityDictionary: keySymbol -> Event(state, clock, routine, steps, fx, activeNoteCounts, ...)
	classvar <instanceOrder;     // List of keySymbols in creation order
	classvar <selectedKey = nil; // Currently viewed/edited sequencer keySymbol in StepSeqWidget
	classvar xAppendPrefixes;    // IdentityDictionary: labelSymbol -> prefixString (e.g. "D8", "D13")

	// Observability & Scientific Traceability Telemetry
	classvar <totalStepsTriggered = 0;
	classvar <totalNotesEmitted = 0;
	classvar <totalCcEmitted = 0;
	classvar <totalEchoesEmitted = 0;
	classvar <lastBoundMidiInfo;
	classvar <lastTransformSummary = "";

	*initClass {
		Class.initClassTree(Server);
		Class.initClassTree(MIDIClient);
		activeNoteCounts = IdentityDictionary.new;
		designZones = [];
		designCcTargets = [];
		instances = IdentityDictionary.new;
		instanceOrder = List.new;
		xAppendPrefixes = IdentityDictionary.new;
		this.initDefaultSteps;
		this.initDefaultFx;
	}

	*makeDefaultSteps {
		var defaultNotes = #[48, 55, 60, 63, 67, 60, 58, 63, 48, 60, 67, 70, 63, 60, 55, 62];
		var defaultGates = #[1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1];
		^Array.fill(16, { |i|
			(
				active: (defaultGates[i] == 1),
				note: defaultNotes[i],
				vel: if((i % 4) == 0) { 112 } { 90 },
				gate: 1.0,
				prob: 1.0,
				ccVal: -1,
				ratchet: 1
			)
		})
	}

	*initDefaultSteps {
		steps = this.makeDefaultSteps;
	}

	*makeDefaultFx {
		^(
			scale: (
				enabled: true,
				root: 0,       // C
				scaleIdx: 1,   // Minor
				transpose: 0,  // -24..+24
				foldMin: 36,   // C2
				foldMax: 84    // C6
			),
			chord: (
				enabled: false,
				voicing: 2,    // 0=Oct, 1=5th, 2=Triad, 3=7th, 4=9th, 5=Sus4, 6=Cluster
				inversion: 0,  // -2..+2
				strumMs: 12.0, // 0..80 ms
				velDecay: 0.85 // 0.5..1.0
			),
			arp: (
				enabled: false,
				mode: 0,       // 0=Up, 1=Down, 2=UpDown, 3=Random, 4=Order
				octaves: 2,    // 1..4
				rateMult: 2,   // 1..4
				gate: 0.70     // 0.15..1.0
			),
			human: (
				enabled: false,
				timeJitterMs: 8.0, // 0..40 ms
				velRand: 14.0,     // 0..40
				accent: 0.35,      // 0..1.0
				prob: 1.0          // 0..1.0
			),
			echo: (
				enabled: false,
				repeats: 3,        // 1..6
				delayMs: 180.0,    // 40..600 ms
				velDecay: 0.65,    // 0.3..0.95
				pitchShift: 7      // -12..+12 semitones per echo
			)
		)
	}

	*initDefaultFx {
		fx = this.makeDefaultFx;
	}

	*pickDefaultCcNum { |ccTargets|
		var safeTargets, pool, pref;
		if(ccTargets.isNil or: { ccTargets.isEmpty }) { ^74 };
		safeTargets = ccTargets.select { |pair|
			var nm = pair[0].asString.toLower;
			nm.contains("vol").not and: { nm.contains("mute").not } and: { nm.contains("pan").not }
				and: { nm.contains("min").not } and: { nm.contains("max").not }
		};
		pool = if(safeTargets.notEmpty) { safeTargets } { ccTargets };
		pref = pool.detect { |pair|
			var nm = pair[0].asString.toLower;
			nm.contains("lpf") or: { nm.contains("cutoff") } or: { nm.contains("fx") }
		} ?? { pool.first };
		^pref[1].asInteger
	}

	*makeInstance { |keySym, labelStr, prefixStr = "", zonesArr, ccArr, srcUid = nil, envKey = nil|
		var z = zonesArr ? [];
		var cc = if(ccArr.notNil and: { ccArr.notEmpty }) { ccArr } { [["cutoff", 74], ["mod", 1]] };
		^(
			key: keySym,
			ekey: envKey,
			label: labelStr.asString,
			prefix: prefixStr.asString,
			srcUid: srcUid,
			zones: z,
			ccTargets: cc,
			playing: false,
			seqClock: nil,
			seqRoutine: nil,
			seqGen: 0,
			noteOffGen: 0,
			bpm: 120.0,
			divIdx: 2,
			numSteps: 4,
			dirMode: 0,
			swing: 0.0,
			gateScale: 0.75,
			octaveShift: 0,
			midiChan: 0,
			targetCcNum: this.pickDefaultCcNum(cc),
			euclidHits: 5,
			steps: this.makeDefaultSteps,
			fx: this.makeDefaultFx,
			stepCursor: 0,
			pingDir: 1,
			stepPhaseToggle: 0,
			activeNoteCounts: IdentityDictionary.new,
			totalStepsTriggered: 0,
			totalNotesEmitted: 0,
			totalCcEmitted: 0,
			totalEchoesEmitted: 0,
			lastTransformSummary: ""
		)
	}

	*currentInstance {
		if(selectedKey.notNil and: { instances[selectedKey].notNil }) {
			^instances[selectedKey]
		};
		if(instanceOrder.notEmpty) {
			var firstK = instanceOrder.detect { |k| instances[k].notNil };
			if(firstK.notNil) {
				selectedKey = firstK;
				^instances[firstK]
			};
		};
		^nil
	}

	*syncLegacyVarsFromSelected {
		var inst = this.currentInstance;
		if(inst.notNil) {
			designActive = true;
			designLabel = inst[\label].asString;
			designPrefix = inst[\prefix].asString;
			designZones = inst[\zones];
			designCcTargets = inst[\ccTargets];
			playing = inst[\playing].asBoolean;
			bpm = inst[\bpm].asFloat;
			divIdx = inst[\divIdx].asInteger;
			numSteps = inst[\numSteps].asInteger;
			dirMode = inst[\dirMode].asInteger;
			swing = inst[\swing].asFloat;
			gateScale = inst[\gateScale].asFloat;
			octaveShift = inst[\octaveShift].asInteger;
			midiChan = inst[\midiChan].asInteger;
			targetCcNum = inst[\targetCcNum].asInteger;
			euclidHits = inst[\euclidHits].asInteger;
			steps = inst[\steps];
			fx = inst[\fx];
			activeNoteCounts = inst[\activeNoteCounts];
		} {
			designActive = false;
			designLabel = "";
			designPrefix = "";
			designZones = [];
			designCcTargets = [];
			playing = false;
		};
	}

	*isIDEProcess {
		^forceTestMode or: { (Platform.ideName.asSymbol == \scqt) and: { ScIDE.connected } }
	}

	*initForIDE { |argServer|
		if(this.isIDEProcess.not) { ^this };
		server = argServer ?? { Server.default };
		if(server.isNil) { ^this };

		if(initialized.not) {
			initialized = true;
			ServerQuit.add({ this.onServerQuit }, server);
			CmdPeriod.add({ this.onCmdPeriod });
			this.startReconcileLoop;
		};

		this.reconcile;
	}

	*setOscPort { |port|
		oscPort = port.asInteger;
		if(oscPort > 0) {
			oscAddr = NetAddr("127.0.0.1", oscPort);
		} {
			oscAddr = nil;
		};
	}

	*onServerQuit {
		this.stopAll;
		instances.clear;
		instanceOrder.clear;
		selectedKey = nil;
		designActive = false;
		xAppendDesignHint = false;
		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
	}

	*onCmdPeriod {
		this.stopAll;
		this.allNotesOffAll;
		defer({
			this.reconcile;
			this.pushSync(force: true);
		}, 0.14);
	}

	*onDesignStopped {
		this.stopAll;
		this.allNotesOffAll;
		instances.clear;
		instanceOrder.clear;
		selectedKey = nil;
		xAppendDesignHint = false;
		targetDesignLabel = "";
		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
	}

	*startReconcileLoop {
		if(reconcileTask.notNil) { reconcileTask.stop };
		reconcileTask = Routine({
			loop {
				if(this.isIDEProcess and: { enabled }) {
					try { this.reconcile } { |err| };
				};
				0.35.wait;
			};
		}).play(AppClock);
	}

	*extractZonesFromDict { |dict|
		var zones = List.new;
		if(dict.notNil and: { dict.isKindOf(Dictionary) }) {
			var cv = if(dict[\ccVals].isKindOf(Dictionary)) { dict[\ccVals] } { dict };
			if(cv.isKindOf(Dictionary)) {
				(1..8).do { |z|
					var minK = ("min" ++ z).asSymbol;
					var maxK = ("max" ++ z).asSymbol;
					if(cv[minK].notNil and: { cv[maxK].notNil }) {
						zones.add([cv[minK].asInteger.clip(0, 127), cv[maxK].asInteger.clip(0, 127)]);
					};
				};
			};
			if(zones.isEmpty and: { dict[\zoneRanges].isKindOf(Collection) }) {
				dict[\zoneRanges].do { |zr|
					if(zr.isKindOf(Collection) and: { zr.size >= 2 }) {
						zones.add([zr[0].asInteger.clip(0, 127), zr[1].asInteger.clip(0, 127)]);
					};
				};
			};
		};
		^zones.asArray
	}

	*extractCcTargetsFromDict { |dict|
		var ccTargets = List.new;
		if(dict.notNil and: { dict.isKindOf(Dictionary) }) {
			var ccDict = if(dict[\cc].isKindOf(Dictionary)) { dict[\cc] } { nil };
			if(ccDict.notNil) {
				var keys = ccDict.keys.asArray.sort { |a, b| a.asString < b.asString };
				keys.do { |k|
					var num = ccDict[k];
					if(num.isNumber) {
						ccTargets.add([k.asString, num.asInteger.clip(0, 127)]);
					};
				};
			};
		};
		if(ccTargets.isEmpty) {
			ccTargets.add(["cutoff", 74]);
			ccTargets.add(["mod", 1]);
		};
		^ccTargets.asArray
	}

	*detectAllActiveDesignSynths {
		var env = currentEnvironment;
		var hasMidiDefs = false;
		var hasNoteOnMidi = false;
		var srcUid = nil;
		var results = List.new;
		var seenKeys = IdentitySet.new;
		var ndefDict;

		if(MIDIdef.all.notNil) {
			MIDIdef.all.values.do { |mdef|
				if(mdef.notNil and: { mdef.enabled }) {
					if(mdef.msgType == \noteOn or: { mdef.msgType == \control }) {
						hasMidiDefs = true;
						if(mdef.msgType == \noteOn) { hasNoteOnMidi = true };
						if(srcUid.isNil and: { mdef.srcID.notNil }) {
							srcUid = mdef.srcID;
						};
					};
				};
			};
		};

		if(env.notNil) {
			var sortedKeys = env.keys.asArray.sort { |a, b| a.asString < b.asString };

			// 1. Collect ALL active namespaced Design Event/Dictionary entries (parallel multi-Design coexistence)
			sortedKeys.do { |ekey|
				var eval = env[ekey];
				if(eval.isKindOf(Dictionary)) {
					var foundSynth = nil, foundGroup = nil;
					[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth].do { |sym|
						var dv = eval[sym];
						if(foundSynth.isNil and: { dv.isKindOf(Synth) }) {
							if(dv.isPlaying.not and: { dv.nodeID.notNil }) { NodeWatcher.register(dv, true) };
							if(dv.isPlaying or: { hasMidiDefs }) { foundSynth = dv };
						};
					};
					[\synthGroup, \fxGroup, \masterGroup].do { |sym|
						var dg = eval[sym];
						if(foundGroup.isNil and: { dg.isKindOf(Group) }) {
							if(dg.isPlaying.not and: { dg.nodeID.notNil }) { NodeWatcher.register(dg, true) };
							if(dg.isPlaying or: { hasMidiDefs }) { foundGroup = dg };
						};
					};
					if(foundSynth.notNil or: { foundGroup.notNil }) {
						var candLabel = if(foundSynth.notNil) { foundSynth.defName.asString } { ekey.asString };
						var keySym = candLabel.asSymbol;
						if(seenKeys.includes(keySym).not) {
							var pref = xAppendPrefixes[keySym] ?? { if(xAppendDesignLabel == candLabel) { xAppendDesignPrefix } { "" } };
							var dUid = eval[\uid] ?? { eval[\myUid] } ?? { srcUid };
							seenKeys.add(keySym);
							results.add((
								active: true,
								key: keySym,
								ekey: ekey,
								label: candLabel,
								prefix: pref.asString,
								srcUid: dUid,
								zones: this.extractZonesFromDict(eval),
								ccTargets: this.extractCcTargetsFromDict(eval),
								hasSubtractiveFallback: false
							));
						};
					};
				};
			};

			// 2. Top-level Design environment markers (legacy / single-synth scripts without namespace dict)
			if(results.isEmpty) {
				var hasTopEnv = false;
				var topLabel = "";
				[\masterFx, \fxSynth, \masterSynth, \globalFx, \synthGroup, \fxGroup, \masterGroup, \ccVals, \notes, \zoneNotes, \subSynth, \cc, \buses].do { |sym|
					var v = env[sym];
					if(v.notNil) {
						if(v.isKindOf(Synth) or: { v.isKindOf(Group) }) {
							if(v.isPlaying.not and: { v.nodeID.notNil }) { NodeWatcher.register(v, true) };
							if(v.isPlaying or: { hasMidiDefs }) { hasTopEnv = true };
						} {
							if(hasMidiDefs) { hasTopEnv = true };
						};
					};
				};
				if(hasMidiDefs and: { hasTopEnv or: { xAppendDesignHint } or: { hasNoteOnMidi } }) {
					[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth].do { |sym|
						var s = env[sym];
						if(topLabel.isEmpty and: { s.isKindOf(Synth) }) {
							topLabel = s.defName.asString;
						};
					};
					if(topLabel.isEmpty) {
						env.keysValuesDo { |k, v|
							if(topLabel.isEmpty and: { v.notNil } and: { v.class.name == \Window or: { v.respondsTo(\isClosed) and: { v.respondsTo(\name) } } }) {
								try {
									if(v.isClosed.not and: { v.name.asString.notEmpty }) {
										topLabel = v.name.asString;
									};
								} {};
							};
						};
					};
					if(topLabel.isEmpty and: { xAppendDesignLabel.notEmpty }) { topLabel = xAppendDesignLabel };
					if(topLabel.isEmpty) { topLabel = "Design Synth" };
					if(srcUid.isNil and: { env[\myUid].notNil }) { srcUid = env[\myUid] };
					{
						var keySym = topLabel.asSymbol;
						var pref = xAppendPrefixes[keySym] ?? { xAppendDesignPrefix };
						seenKeys.add(keySym);
						results.add((
							active: true,
							key: keySym,
							ekey: nil,
							label: topLabel,
							prefix: pref.asString,
							srcUid: srcUid,
							zones: this.extractZonesFromDict(env),
							ccTargets: this.extractCcTargetsFromDict(env),
							hasSubtractiveFallback: false
						));
					}.value;
				};
			};
		};

		// 3. Subtractive Design fallback Ndef
		if(server.notNil) {
			ndefDict = Ndef.dictFor(server);
			if(ndefDict.notNil and: { ndefDict[\subtractiveDesign].notNil } and: { ndefDict[\subtractiveDesign].isPlaying }) {
				var keySym = \subtractiveDesign;
				if(seenKeys.includes(keySym).not) {
					seenKeys.add(keySym);
					results.add((
						active: true,
						key: keySym,
						ekey: nil,
						label: "subtractiveDesign",
						prefix: (xAppendPrefixes[keySym] ? "DSN").asString,
						srcUid: srcUid,
						zones: [],
						ccTargets: [["cutoff", 74], ["mod", 1]],
						hasSubtractiveFallback: true
					));
				};
			};
		};

		^results.asArray
	}

	*detectActiveDesignSynth {
		var all = this.detectAllActiveDesignSynths;
		var chosen = nil;
		if(all.isEmpty) { ^nil };
		if(targetDesignLabel.notEmpty) {
			var normTarget = if(targetDesignLabel.beginsWith("design:")) { targetDesignLabel.copyToEnd(7) } { targetDesignLabel };
			chosen = all.detect { |c| c[\label] == normTarget or: { c[\ekey].notNil and: { c[\ekey].asString == normTarget } } };
		};
		if(chosen.isNil and: { selectedKey.notNil }) {
			chosen = all.detect { |c| c[\key] == selectedKey };
		};
		if(chosen.isNil and: { xAppendDesignLabel.notEmpty }) {
			chosen = all.detect { |c| c[\label] == xAppendDesignLabel };
		};
		^(chosen ?? { all.last })
	}

	*reconcile {
		var detected = this.detectAllActiveDesignSynths;
		var activeKeys = IdentitySet.new;
		var prevSelected = selectedKey;
		var structureChanged = false;

		detected.do { |info|
			var k = info[\key];
			activeKeys.add(k);
			if(instances[k].isNil) {
				// Spawn a brand-new, independent sequencer for this Design synth WITHOUT touching existing sequencers!
				var inst = this.makeInstance(k, info[\label], info[\prefix], info[\zones], info[\ccTargets], info[\srcUid], info[\ekey]);
				instances[k] = inst;
				if(instanceOrder.includes(k).not) { instanceOrder.add(k) };
				structureChanged = true;
			} {
				var inst = instances[k];
				inst[\zones] = info[\zones];
				inst[\ccTargets] = info[\ccTargets];
				if(info[\ekey].notNil) { inst[\ekey] = info[\ekey] };
				if(info[\prefix].asString.notEmpty) { inst[\prefix] = info[\prefix].asString };
				if(info[\srcUid].notNil) { inst[\srcUid] = info[\srcUid] };
				// Ensure targetCcNum is valid for this synth if it was never customized
				if(inst[\ccTargets].notEmpty) {
					var hasCur = inst[\ccTargets].any { |pair| pair[1] == inst[\targetCcNum] };
					if(hasCur.not) {
						inst[\targetCcNum] = this.pickDefaultCcNum(inst[\ccTargets]);
					};
				};
			};
		};

		// Cleanly stop & remove sequencers whose Design synths are no longer active
		instances.keys.copy.do { |k|
			if(activeKeys.includes(k).not) {
				var deadInst = instances.removeAt(k);
				instanceOrder.remove(k);
				if(deadInst.notNil) {
					this.stopInstance(deadInst, pushAfter: false);
					this.allNotesOffInstance(deadInst);
				};
				structureChanged = true;
			};
		};

		// Choose selectedKey for UI focus WITHOUT hijacking an already-focused active synth
		if(targetDesignLabel.notEmpty) {
			var normT = if(targetDesignLabel.beginsWith("design:")) { targetDesignLabel.copyToEnd(7) } { targetDesignLabel };
			var matchK = instanceOrder.detect { |k|
				var inst = instances[k];
				inst.notNil and: { inst[\label] == normT or: { k.asString == normT } }
			};
			if(matchK.notNil) { selectedKey = matchK };
		};
		if(selectedKey.isNil or: { instances[selectedKey].isNil }) {
			selectedKey = instanceOrder.detect { |k| instances[k].notNil };
		};

		this.syncLegacyVarsFromSelected;
		this.pushSync(force: structureChanged or: { prevSelected != selectedKey });
		if(prevSelected != selectedKey and: { selectedKey.notNil }) {
			this.pushStepsSync(force: true);
		};
	}

	// ========================================================================
	// MIDI Controller Enumeration & Live Rebinding for Design Synths
	// ========================================================================

	*getMidiSourcesPayload {
		var list = [];
		if(Platform.ideName.asSymbol == \scval) { ^[] };
		if(MIDIClient.initialized.not) {
			try { MIDIClient.init(verbose: false) } { ^[] };
		} {
			try { MIDIClient.list } {};
		};
		if(MIDIClient.sources.notNil) {
			list = MIDIClient.sources.collect { |src|
				[src.uid.asInteger, src.device.asString, src.name.asString]
			};
		};
		^list
	}

	*syncEnvMidiPreference {
		var env = currentEnvironment;
		if(env.notNil) {
			env[\scPreferredMidiUid] = preferredMidiUid;
			env[\scPreferredMidiLabel] = preferredMidiLabel;
			env[\scPreferredMidiOmni] = preferredMidiOmni;
		};
	}

	*resolvePreferredEndpoint {
		var srcs, dev;
		if(MIDIClient.initialized.not) {
			try { MIDIClient.init(verbose: false) } { ^nil };
		};
		srcs = MIDIClient.sources;
		if(srcs.isNil or: { srcs.isEmpty }) { ^nil };

		if(preferredMidiUid.notNil) {
			dev = srcs.detect { |src| src.uid == preferredMidiUid };
			if(dev.notNil) { ^dev };
		};
		if(preferredMidiLabel.notEmpty) {
			var pref = preferredMidiLabel.toLower;
			dev = srcs.detect { |src|
				(src.device.asString ++ " " ++ src.name.asString).toLower.contains(pref)
			};
			if(dev.notNil) { ^dev };
		};

		// Auto priority: loopMIDI -> BeatStep Pro (no MIDIIN2) -> external hardware -> first
		dev = srcs.detect { |src|
			(src.device.asString ++ " " ++ src.name.asString).toLower.contains("loopmidi")
		} ?? {
			srcs.detect { |src|
				var lbl = (src.device.asString ++ " " ++ src.name.asString).toLower;
				lbl.contains("beatstep") and: { lbl.contains("midiin2").not } and: { lbl.contains("midiin 2").not }
			}
		} ?? {
			srcs.detect { |src|
				var lbl = (src.device.asString ++ " " ++ src.name.asString).toLower;
				lbl.contains("bmt").not
					and: { lbl.contains("bome").not }
					and: { lbl.contains("midiin2").not }
					and: { lbl.contains("midiin 2").not }
					and: { lbl.contains("microsoft gs").not }
					and: { lbl.contains("wavetable").not }
					and: { lbl.contains("midi through").not }
					and: { lbl.contains("iac ").not }
			}
		} ?? {
			srcs.detect { |src|
				(src.device.asString ++ " " ++ src.name.asString).toLower.contains("midiin2").not
			}
		} ?? {
			srcs.first
		};
		^dev
	}

	*rebindActiveMidiDefs { |newSrcId, omni = false|
		var targetSrc = if(omni) { nil } { newSrcId };
		var keys, reboundCount = 0;
		if(MIDIdef.all.isNil or: { MIDIdef.all.isEmpty }) { ^0 };

		keys = MIDIdef.all.keys.asArray;
		keys.do { |k|
			var mdef = MIDIdef.all[k];
			// Never clobber a Design synth's custom per-track MIDI controller assignment in ScPerfMixer
			var hasCustomRoute = try { ScPerfMixer.hasCustomMidiRouteForKey(k) } { false };
			if(mdef.notNil and: { hasCustomRoute.not }) {
				var fn = mdef.func;
				var mNum = mdef.msgNum;
				var ch = mdef.chan;
				var mType = mdef.msgType;
				var argT = mdef.argTemplate;
				var disp = mdef.dispatcher;
				var wasEnabled = mdef.enabled;
				if(fn.notNil and: { mType.notNil }) {
					// Free and recreate so switching to nil (omni) clears old srcID cleanly
					try { mdef.free } {};
					try {
						var rebuilt = MIDIdef.new(k, fn, mNum, ch, mType, targetSrc, argT, disp);
						if(wasEnabled.not) { rebuilt.disable };
						reboundCount = reboundCount + 1;
					} {};
				};
			};
		};
		^reboundCount
	}

	*selectMidiSource { |specStr|
		var spec = specStr.asString.stripWhiteSpace;
		var dev, newUid = nil;
		var env = currentEnvironment;
		var boundMode = "auto", boundDev = "None", boundUidStr = "nil", reboundCount = 0;

		if(spec.isEmpty or: { spec == "auto" }) {
			preferredMidiUid = nil;
			preferredMidiLabel = "";
			preferredMidiOmni = false;
			boundMode = "auto";
		} {
			if(spec == "omni") {
				preferredMidiUid = nil;
				preferredMidiLabel = "";
				preferredMidiOmni = true;
				boundMode = "omni";
			} {
				if(spec.beginsWith("uid:")) {
					var rest = spec.copyToEnd(4);
					var parts = rest.split($|);
					preferredMidiUid = parts[0].asInteger;
					preferredMidiLabel = if(parts.size >= 2) { parts[1].asString } { "" };
					preferredMidiOmni = false;
					boundMode = "uid";
				} {
					preferredMidiUid = nil;
					preferredMidiLabel = spec;
					preferredMidiOmni = false;
					boundMode = "label";
				};
			};
		};

		this.syncEnvMidiPreference;

		if(Platform.ideName.asSymbol != \scval) {
			if(MIDIClient.initialized.not) {
				try { MIDIClient.init(verbose: false) } {};
			};
			if(preferredMidiOmni) {
				try {
					MIDIClient.externalSources.do { |src, idx|
						MIDIIn.connect(idx, src);
					};
				} {};
				if(env.notNil) {
					env[\myInDevice] = MIDIClient.sources !? { |srcs| srcs.first };
					env[\myUid] = nil;
				};
				reboundCount = this.rebindActiveMidiDefs(nil, true);
				boundDev = "All MIDI Controllers (Omni)";
				boundUidStr = "nil";
			} {
				dev = this.resolvePreferredEndpoint;
				if(dev.notNil) {
					try { MIDIIn.connect(0, dev) } {};
					newUid = dev.uid;
					if(env.notNil) {
						env[\myInDevice] = dev;
						env[\myUid] = newUid;
					};
					reboundCount = this.rebindActiveMidiDefs(newUid, false);
					boundDev = dev.device.asString ++ " (" ++ dev.name.asString ++ ")";
					boundUidStr = newUid.asString;
				} {
					if(env.notNil) {
						env[\myInDevice] = nil;
						env[\myUid] = nil;
					};
					reboundCount = this.rebindActiveMidiDefs(nil, true);
					boundDev = "None (Omni fallback)";
					boundUidStr = "nil";
				};
			};
		};

		lastBoundMidiInfo = (
			mode: boundMode,
			device: boundDev,
			uid: boundUidStr,
			reboundCount: reboundCount
		);
		if(this.isIDEProcess and: { ScIDE.connected }) {
			ScIDE.send(\designMidiBound, [boundMode, boundDev, boundUidStr, reboundCount]);
		};
	}

	// ========================================================================
	// Scale, Chord, Arp, Humanizer, Echo MIDI Effects Engine
	// ========================================================================

	*scaleIntervals { |idx|
		^switch(idx.asInteger.clip(0, 10),
			0, { #[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] }, // Chromatic
			1, { #[0, 2, 3, 5, 7, 8, 10] },                 // Natural Minor
			2, { #[0, 2, 4, 5, 7, 9, 11] },                 // Major
			3, { #[0, 2, 3, 5, 7, 9, 10] },                 // Dorian
			4, { #[0, 1, 3, 5, 7, 8, 10] },                 // Phrygian
			5, { #[0, 2, 4, 6, 7, 9, 11] },                 // Lydian
			6, { #[0, 2, 4, 5, 7, 9, 10] },                 // Mixolydian
			7, { #[0, 3, 5, 7, 10] },                       // Minor Pentatonic
			8, { #[0, 2, 4, 7, 9] },                        // Major Pentatonic
			9, { #[0, 2, 3, 7, 8] },                        // Hirajoshi
			10, { #[0, 2, 4, 6, 8, 10] },                   // Whole Tone
			{ #[0, 2, 3, 5, 7, 8, 10] }
		)
	}

	*quantizeNoteToScale { |midiNote|
		^this.quantizeNoteToScaleFor(this.currentInstance, midiNote)
	}

	*quantizeNoteToScaleFor { |inst, midiNote|
		var instFx = if(inst.notNil) { inst[\fx] } { fx };
		var instOct = if(inst.notNil) { inst[\octaveShift].asInteger } { octaveShift.asInteger };
		var sc = instFx[\scale];
		var root = sc[\root].asInteger.mod(12);
		var intervals = this.scaleIntervals(sc[\scaleIdx]);
		var raw = midiNote.asInteger + sc[\transpose].asInteger + (instOct * 12);
		var foldMin = sc[\foldMin].asInteger.clip(0, 120);
		var foldMax = sc[\foldMax].asInteger.clip(foldMin + 7, 127);
		var bestNote = raw, bestDist = 999;

		if(sc[\enabled].asBoolean) {
			var octBase = ((raw - root) / 12.0).floor.asInteger * 12 + root;
			(-1..1).do { |octOff|
				intervals.do { |iv|
					var cand = octBase + (octOff * 12) + iv;
					var d = (cand - raw).abs;
					if(d < bestDist) {
						bestDist = d;
						bestNote = cand;
					};
				};
			};
		};

		while { bestNote < foldMin } { bestNote = bestNote + 12 };
		while { bestNote > foldMax } { bestNote = bestNote - 12 };
		^bestNote.clip(0, 127).asInteger
	}

	*buildChordNotes { |rootNote|
		^this.buildChordNotesFor(this.currentInstance, rootNote)
	}

	*buildChordNotesFor { |inst, rootNote|
		var instFx = if(inst.notNil) { inst[\fx] } { fx };
		var ch = instFx[\chord];
		var vId = ch[\voicing].asInteger.clip(0, 12);
		var rawOffsets = switch(vId,
			0,  { #[0, 12] },           // Octave
			1,  { #[0, 7, 12] },        // 5th (Power)
			2,  { #[0, 4, 7] },         // Maj Triad
			3,  { #[0, 4, 7, 11] },     // Maj7
			4,  { #[0, 4, 7, 11, 14] }, // Maj9
			5,  { #[0, 5, 7, 12] },     // Sus4
			6,  { #[0, 2, 5, 7, 11] },  // Cluster
			7,  { #[0, 3, 7] },         // Min Triad
			8,  { #[0, 3, 6] },         // Dim Triad
			9,  { #[0, 4, 8] },         // Aug Triad
			10, { #[0, 3, 7, 10] },     // Min7
			11, { #[0, 4, 7, 10] },     // Dom7
			12, { #[0, 4, 7] },         // Scale Triad (diatonic to active scale)
			{ #[0, 4, 7] }
		);
		var snapToScale = instFx[\scale][\enabled].asBoolean and: { #[6, 12].includes(vId) };
		var notes;
		if(ch[\enabled].asBoolean.not) { ^[rootNote.clip(0, 127).asInteger] };

		notes = rawOffsets.collect { |off|
			var n = rootNote + off;
			if(snapToScale) {
				// Snap diatonic / cluster intervals to active scale when Scale FX is active
				var sc = instFx[\scale];
				var root = sc[\root].asInteger.mod(12);
				var intervals = this.scaleIntervals(sc[\scaleIdx]);
				var octBase = ((n - root) / 12.0).floor.asInteger * 12 + root;
				var best = n, bestD = 999;
				(-1..1).do { |octOff|
					intervals.do { |iv|
						var cand = octBase + (octOff * 12) + iv;
						var d = (cand - n).abs;
						if(d < bestD) { bestD = d; best = cand };
					};
				};
				best.clip(0, 127).asInteger
			} {
				n.clip(0, 127).asInteger
			};
		};

		// Apply chord inversion (-2..+2)
		{
			var inv = ch[\inversion].asInteger.clip(-2, 2);
			if(inv > 0 and: { notes.size > 1 }) {
				inv.do {
					var first = notes.removeAt(0) + 12;
					if(first <= 127) { notes = notes.add(first) };
				};
			};
			if(inv < 0 and: { notes.size > 1 }) {
				inv.abs.do {
					var last = notes.pop - 12;
					if(last >= 0) { notes = [last] ++ notes };
				};
			};
		}.value;

		^notes.select { |n| (n >= 0) and: { n <= 127 } }
	}

	*buildArpSequence { |chordNotes|
		^this.buildArpSequenceFor(this.currentInstance, chordNotes)
	}

	*buildArpSequenceFor { |inst, chordNotes|
		var instFx = if(inst.notNil) { inst[\fx] } { fx };
		var ap = instFx[\arp];
		var pool = List.new;
		var octs = ap[\octaves].asInteger.clip(1, 4);
		var mode = ap[\mode].asInteger.clip(0, 4);
		var base = chordNotes.copy;
		var sorted;

		octs.do { |o|
			base.do { |n|
				var cand = n + (o * 12);
				if((cand >= 0) and: { cand <= 127 }) { pool.add(cand) };
			};
		};
		if(pool.isEmpty) { ^base };

		sorted = pool.asArray.sort;
		^switch(mode,
			0, { sorted }, // Up
			1, { sorted.reverse }, // Down
			2, { // Up-Down
				if(sorted.size > 2) {
					sorted ++ sorted.copyRange(1, sorted.size - 2).reverse
				} {
					sorted
				}
			},
			3, { sorted.scramble }, // Random
			4, { pool.asArray }, // Order
			{ sorted }
		)
	}

	*isEuclideanHit { |stepIdx, totalSteps, hits|
		var n = totalSteps.asInteger.max(1);
		var k = hits.asInteger.clip(0, n);
		var prev, cur;
		if(k <= 0) { ^false };
		if(k >= n) { ^true };
		prev = (((stepIdx - 1).max(-1) + 1) * k / n).floor;
		cur = ((stepIdx + 1) * k / n).floor;
		if(stepIdx == 0) { ^true };
		^(cur > prev)
	}

	*resolveDesignSrcID {
		^this.resolveDesignSrcIDFor(this.currentInstance)
	}

	*resolveDesignSrcIDFor { |inst|
		var env = currentEnvironment;
		var src = nil;
		var targetName = if(inst.notNil) { inst[\label].asString } { if(targetDesignLabel.notEmpty) { targetDesignLabel } { designLabel } };
		if(targetName.notEmpty and: { MIDIdef.all.notNil }) {
			var ownedKeys = try { ScPerfMixer.getMidiDefKeysForDesign(targetName) } { [] };
			ownedKeys.do { |k|
				var mdef = MIDIdef.all[k];
				if(src.isNil and: { mdef.notNil } and: { mdef.enabled } and: { mdef.msgType == \noteOn }) {
					if(mdef.srcID.notNil) { src = mdef.srcID };
				};
			};
		};
		if(src.isNil and: { inst.notNil } and: { inst[\srcUid].notNil }) {
			src = inst[\srcUid];
		};
		if(src.isNil and: { MIDIdef.all.notNil }) {
			MIDIdef.all.values.do { |mdef|
				if(src.isNil and: { mdef.notNil } and: { mdef.enabled } and: { mdef.msgType == \noteOn }) {
					if(mdef.srcID.notNil) { src = mdef.srcID };
				};
			};
		};
		if(src.isNil and: { env.notNil } and: { env[\myUid].notNil }) {
			src = env[\myUid];
		};
		^(src ? 0)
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

	*midiDefKeyMatchesInstance { |midiKey, inst|
		var kLower, lbl, stem, ek;
		if(inst.isNil) { ^false };
		kLower = midiKey.asString.toLower;
		lbl = (inst[\label] ? "").asString.toLower;
		stem = this.designStemFromLabel(lbl);
		ek = if(inst[\ekey].notNil) { inst[\ekey].asString.toLower } { "" };
		if(lbl.size >= 3 and: { kLower.contains(lbl) }) { ^true };
		if(stem.size >= 3 and: { kLower.contains(stem) }) { ^true };
		if(ek.size >= 3 and: { kLower.contains(ek) }) { ^true };
		^false
	}

	// Resolve MIDIdef keys owned strictly by `inst` (independent of ScPerfMixer timing)
	*resolveOwnedMidiDefKeysFor { |inst|
		var targetName, mixerKeys, filtered, directKeys;
		if(inst.isNil or: { MIDIdef.all.isNil }) { ^[] };
		targetName = inst[\label].asString;

		// 1. Direct stem/label/envKey match across MIDIdef.all (works even before ScPerfMixer reconciles)
		directKeys = MIDIdef.all.keys.asArray.select { |k|
			this.midiDefKeyMatchesInstance(k, inst)
		};
		if(directKeys.notEmpty) { ^directKeys };

		// 2. Fallback to ScPerfMixer ownership registry, filtering out any key that explicitly matches another instance
		if(targetName.notEmpty) {
			mixerKeys = try { ScPerfMixer.getMidiDefKeysForDesign(targetName) } { [] };
			if(mixerKeys.notEmpty) {
				filtered = mixerKeys.select { |k|
					var matchesOther = instances.values.any { |other|
						(other !== inst) and: { this.midiDefKeyMatchesInstance(k, other) }
					};
					matchesOther.not
				};
				if(filtered.notEmpty) { ^filtered };
			};
		};

		^[]
	}

	// Direct per-synth MIDIdef dispatch: invokes ONLY the MIDIdefs owned by `inst`
	// so parallel sequencers never cross-trigger each other even when synths share a MIDI controller.
	*dispatchOwnedMidiDef { |inst, msgTypeSym, val, num, chan, srcID|
		var ownedKeys, dispatched = false;
		if(inst.isNil or: { MIDIdef.all.isNil }) { ^false };
		ownedKeys = this.resolveOwnedMidiDefKeysFor(inst);
		if(ownedKeys.isEmpty) { ^false };
		ownedKeys.do { |k|
			var mdef = MIDIdef.all[k];
			if(mdef.notNil and: { mdef.enabled } and: { mdef.msgType == msgTypeSym }) {
				var chanOk = mdef.chan.isNil or: {
					if(mdef.chan.isKindOf(Collection)) { mdef.chan.includes(chan) } { mdef.chan == chan }
				};
				var numOk = mdef.msgNum.isNil or: {
					if(mdef.msgNum.isKindOf(Collection)) { mdef.msgNum.includes(num) } { mdef.msgNum == num }
				};
				if(chanOk and: { numOk }) {
					dispatched = true;
					try {
						mdef.func.value(val, num, chan, srcID);
					} {};
				};
			};
		};
		^dispatched
	}

	*emitNoteOn { |srcID, chan, note, vel|
		this.emitNoteOnFor(this.currentInstance, srcID, chan, note, vel);
	}

	*emitNoteOnFor { |inst, srcID, chan, note, vel|
		var counts = if(inst.notNil) { inst[\activeNoteCounts] } { activeNoteCounts };
		var key = (srcID.asString ++ "|" ++ chan.asString ++ "|" ++ note.asString).asSymbol;
		var rec = counts[key];
		var n = note.asInteger.clip(0, 127);
		var v = vel.asInteger.clip(1, 127);
		if(rec.isNil) {
			counts[key] = (src: srcID, chan: chan, note: n, count: 1);
		} {
			rec[\count] = rec[\count] + 1;
		};
		totalNotesEmitted = totalNotesEmitted + 1;
		if(inst.notNil) { inst[\totalNotesEmitted] = inst[\totalNotesEmitted] + 1 };
		if(this.dispatchOwnedMidiDef(inst, \noteOn, v, n, chan, srcID).not) {
			// NEVER broadcast via global MIDIIn when 2+ Design synths coexist (would trigger all synths at once!)
			if(instances.size <= 1) {
				try {
					MIDIIn.doNoteOnAction(srcID, chan, n, v);
				} {};
			};
		};
	}

	*emitNoteOff { |srcID, chan, note|
		this.emitNoteOffFor(this.currentInstance, srcID, chan, note);
	}

	*emitNoteOffFor { |inst, srcID, chan, note|
		var counts = if(inst.notNil) { inst[\activeNoteCounts] } { activeNoteCounts };
		var key = (srcID.asString ++ "|" ++ chan.asString ++ "|" ++ note.asString).asSymbol;
		var rec = counts[key];
		var n = note.asInteger.clip(0, 127);
		if(rec.notNil) {
			rec[\count] = (rec[\count] - 1).max(0);
			if(rec[\count] <= 0) {
				counts.removeAt(key);
				if(this.dispatchOwnedMidiDef(inst, \noteOff, 0, n, chan, srcID).not) {
					if(instances.size <= 1) {
						try {
							MIDIIn.doNoteOffAction(srcID, chan, n, 0);
						} {};
					};
				};
			};
		};
	}

	*emitCcFor { |inst, srcID, chan, ccNum, val|
		var v = val.asInteger.clip(0, 127);
		totalCcEmitted = totalCcEmitted + 1;
		if(inst.notNil) { inst[\totalCcEmitted] = inst[\totalCcEmitted] + 1 };
		if(this.dispatchOwnedMidiDef(inst, \control, v, ccNum, chan, srcID).not) {
			if(instances.size <= 1) {
				try {
					MIDIIn.doControlAction(srcID, chan, ccNum, v);
				} {};
			};
		};
	}

	*debugActiveNoteCount {
		var total = 0;
		instances.values.do { |inst| total = total + inst[\activeNoteCounts].size };
		if(instances.isEmpty) { ^activeNoteCounts.size };
		^total
	}

	*debugStats {
		^(
			steps: totalStepsTriggered,
			notes: totalNotesEmitted,
			cc: totalCcEmitted,
			echoes: totalEchoesEmitted,
			activeVoices: this.debugActiveNoteCount,
			activeSequencers: instances.size,
			playingSequencers: instances.values.count { |inst| inst[\playing].asBoolean },
			lastBoundMidi: lastBoundMidiInfo,
			lastTransform: lastTransformSummary
		)
	}

	*allNotesOffInstance { |inst|
		var counts, entries;
		if(inst.isNil) { ^this };
		inst[\noteOffGen] = inst[\noteOffGen] + 1;
		counts = inst[\activeNoteCounts];
		entries = counts.values.copy;
		counts.clear;
		entries.do { |rec|
			if(this.dispatchOwnedMidiDef(inst, \noteOff, 0, rec[\note], rec[\chan], rec[\src]).not) {
				if(instances.size <= 1) {
					try {
						MIDIIn.doNoteOffAction(rec[\src], rec[\chan], rec[\note], 0);
					} {};
				};
			};
		};
	}

	*allNotesOffAll {
		noteOffGen = noteOffGen + 1;
		instances.values.do { |inst|
			this.allNotesOffInstance(inst);
		};
		if(activeNoteCounts.notNil and: { activeNoteCounts.notEmpty }) {
			var entries = activeNoteCounts.values.copy;
			activeNoteCounts.clear;
			entries.do { |rec|
				try { MIDIIn.doNoteOffAction(rec[\src], rec[\chan], rec[\note], 0) } {};
			};
		};
	}

	*allNotesOff {
		var inst = this.currentInstance;
		if(inst.notNil) {
			this.allNotesOffInstance(inst);
		} {
			this.allNotesOffAll;
		};
	}

	*scheduleSingleMidiNoteFor { |inst, srcID, chan, note, vel, durSec, myPlayGen, myNoteGen|
		var safeDur = durSec.clip(0.02, 8.0);
		var clk;
		if(inst.isNil or: { inst[\playing].not } or: { inst[\seqGen] != myPlayGen } or: { inst[\noteOffGen] != myNoteGen }) { ^this };
		this.emitNoteOnFor(inst, srcID, chan, note, vel);
		clk = inst[\seqClock];
		if(clk.notNil) {
			clk.sched(safeDur * clk.tempo, {
				if(inst[\noteOffGen] == myNoteGen) {
					this.emitNoteOffFor(inst, srcID, chan, note);
				};
				nil
			});
		};
	}

	*triggerNoteWithEchoFor { |inst, srcID, chan, note, vel, durSec, delayOffsetSec, myPlayGen, myNoteGen|
		var ec = inst[\fx][\echo];
		var clk = inst[\seqClock];
		var scheduleFn = { |n, v, d, offSec|
			if(offSec <= 0.0005) {
				this.scheduleSingleMidiNoteFor(inst, srcID, chan, n, v, d, myPlayGen, myNoteGen);
			} {
				if(clk.notNil) {
					clk.sched(offSec * clk.tempo, {
						this.scheduleSingleMidiNoteFor(inst, srcID, chan, n, v, d, myPlayGen, myNoteGen);
						nil
					});
				};
			};
		};

		scheduleFn.(note, vel, durSec, delayOffsetSec);

		if(ec[\enabled].asBoolean) {
			var reps = ec[\repeats].asInteger.clip(1, 6);
			var dMs = ec[\delayMs].asFloat.clip(40.0, 600.0) / 1000.0;
			var vDec = ec[\velDecay].asFloat.clip(0.3, 0.95);
			var pShift = ec[\pitchShift].asInteger.clip(-12, 12);
			var curV = vel.asFloat;
			var curN = note.asInteger;
			reps.do { |rIdx|
				var eOff = delayOffsetSec + ((rIdx + 1) * dMs);
				curV = (curV * vDec).clip(1.0, 127.0);
				curN = (curN + pShift).clip(0, 127);
				totalEchoesEmitted = totalEchoesEmitted + 1;
				inst[\totalEchoesEmitted] = inst[\totalEchoesEmitted] + 1;
				scheduleFn.(curN, curV.round(1).asInteger, durSec * 0.85, eOff);
			};
		};
	}

	*stepDurationBeatsFor { |inst|
		var dIdx = if(inst.notNil) { inst[\divIdx].asInteger } { divIdx.asInteger };
		^switch(dIdx.clip(0, 5),
			0, { 1.0 },         // 1/4
			1, { 0.5 },         // 1/8
			2, { 0.25 },        // 1/16
			3, { 1.0 / 3.0 },   // 1/8T
			4, { 1.0 / 6.0 },   // 1/16T
			5, { 0.125 },       // 1/32
			{ 0.25 }
		)
	}

	*stepDurationBeats {
		^this.stepDurationBeatsFor(this.currentInstance)
	}

	*nextStepIndexFor { |inst|
		var n = inst[\numSteps].asInteger.clip(1, 16);
		var chosen = inst[\stepCursor].clip(0, n - 1);
		switch(inst[\dirMode].asInteger.clip(0, 4),
			0, { // Forward
				inst[\stepCursor] = (chosen + 1) % n;
			},
			1, { // Reverse
				inst[\stepCursor] = (chosen - 1 + n) % n;
			},
			2, { // Ping-Pong
				if(n <= 1) {
					inst[\stepCursor] = 0;
				} {
					inst[\stepCursor] = chosen + inst[\pingDir];
					if(inst[\stepCursor] >= n) {
						inst[\pingDir] = -1;
						inst[\stepCursor] = (n - 2).max(0);
					} {
						if(inst[\stepCursor] < 0) {
							inst[\pingDir] = 1;
							inst[\stepCursor] = 1.min(n - 1);
						};
					};
				};
			},
			3, { // Random
				inst[\stepCursor] = n.rand;
			},
			4, { // Euclidean forward
				inst[\stepCursor] = (chosen + 1) % n;
			}
		);
		^chosen
	}

	*processStepFor { |inst, idx, stepDurSec, myPlayGen, myNoteGen|
		var instSteps, instFx, st, hm, ap, ch;
		var srcID, activeFlag, rawNote, baseNote, baseVel, stepGateSec, chordNotes;
		var globalProb, jitterSec, ccSent = -1, outNotesCount = 0, firstOutNote = -1;
		var txDesc, instLabel, instChan, instCcNum, instVoices;

		if(inst.isNil) { ^this };
		instSteps = inst[\steps];
		instFx = inst[\fx];
		st = instSteps[idx];
		if(st.isNil) { ^this };
		hm = instFx[\human];
		ap = instFx[\arp];
		ch = instFx[\chord];
		instLabel = inst[\label].asString;
		instChan = inst[\midiChan].asInteger;
		instCcNum = inst[\targetCcNum].asInteger;
		rawNote = st[\note].asInteger;

		// Stop subtractive fallback Pbindef if this instance targets subtractiveDesign
		if(instLabel == "subtractiveDesign" and: { Pbindef.all.notNil } and: { Pbindef.all[\subtractiveDesignSeq].notNil } and: { Pbindef(\subtractiveDesignSeq).isPlaying }) {
			try { Pbindef(\subtractiveDesignSeq).stop } {};
		};

		srcID = this.resolveDesignSrcIDFor(inst);

		// Optional per-step CC modulation (isolated to this synth)
		if(st[\ccVal].asInteger >= 0) {
			ccSent = st[\ccVal].asInteger.clip(0, 127);
			this.emitCcFor(inst, srcID, instChan, instCcNum, ccSent);
		};

		activeFlag = st[\active].asBoolean;
		if(inst[\dirMode] == 4) {
			activeFlag = activeFlag and: { this.isEuclideanHit(idx, inst[\numSteps], inst[\euclidHits]) };
		};
		instVoices = inst[\activeNoteCounts].size;
		if(activeFlag.not) {
			if(oscAddr.notNil) {
				oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, 0, -1, ccSent, instVoices, totalNotesEmitted, totalCcEmitted, 1, instLabel);
			};
			^this
		};

		// Probability check (step prob * humanizer global prob)
		globalProb = if(hm[\enabled].asBoolean) { hm[\prob].asFloat.clip(0.0, 1.0) } { 1.0 };
		if((st[\prob].asFloat.clip(0.0, 1.0) * globalProb).coin.not) {
			if(oscAddr.notNil) {
				oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, 0, -1, ccSent, instVoices, totalNotesEmitted, totalCcEmitted, 1, instLabel);
			};
			^this
		};

		totalStepsTriggered = totalStepsTriggered + 1;
		inst[\totalStepsTriggered] = inst[\totalStepsTriggered] + 1;

		// Base velocity + Humanizer accent/randomization
		baseVel = st[\vel].asFloat;
		if(hm[\enabled].asBoolean) {
			var vr = hm[\velRand].asFloat.clip(0.0, 40.0);
			var acc = if((idx % 4) == 0) { hm[\accent].asFloat * 24.0 } { 0.0 };
			baseVel = (baseVel + acc + vr.rand2).clip(1.0, 127.0);
		};

		// Timing jitter
		jitterSec = if(hm[\enabled].asBoolean) {
			(hm[\timeJitterMs].asFloat.clip(0.0, 40.0) / 1000.0).rand
		} { 0.0 };

		// Scale & Transpose + Chord Expansion
		baseNote = this.quantizeNoteToScaleFor(inst, rawNote);
		chordNotes = this.buildChordNotesFor(inst, baseNote);
		stepGateSec = (stepDurSec * inst[\gateScale].asFloat * st[\gate].asFloat).clip(0.025, 4.0);

		if(ap[\enabled].asBoolean) {
			var seqNotes = this.buildArpSequenceFor(inst, chordNotes);
			var rateM = ap[\rateMult].asInteger.clip(1, 4);
			var subDur = stepDurSec / rateM;
			var arpGate = (subDur * ap[\gate].asFloat.clip(0.15, 1.0)).clip(0.02, 2.0);
			outNotesCount = rateM;
			firstOutNote = seqNotes[0];
			rateM.do { |k|
				var n = seqNotes[k % seqNotes.size];
				var v = (baseVel * (0.94 ** k)).clip(1.0, 127.0).round(1).asInteger;
				this.triggerNoteWithEchoFor(inst, srcID, instChan, n, v, arpGate, jitterSec + (k * subDur), myPlayGen, myNoteGen);
			};
		} {
			var ratch = st[\ratchet].asInteger.clip(1, 4);
			outNotesCount = chordNotes.size * ratch;
			firstOutNote = if(chordNotes.notEmpty) { chordNotes[0] } { baseNote };
			if(ratch > 1) {
				var rDur = stepDurSec / ratch;
				var rGate = (rDur * 0.72).clip(0.02, 1.5);
				ratch.do { |r|
					chordNotes.do { |cn, cIdx|
						var strumOff = if(ch[\enabled].asBoolean) { (cIdx * ch[\strumMs].asFloat / 1000.0) } { 0.0 };
						var v = (baseVel * (ch[\velDecay].asFloat ** cIdx)).clip(1.0, 127.0).round(1).asInteger;
						this.triggerNoteWithEchoFor(inst, srcID, instChan, cn, v, rGate, jitterSec + (r * rDur) + strumOff, myPlayGen, myNoteGen);
					};
				};
			} {
				chordNotes.do { |cn, cIdx|
					var strumOff = if(ch[\enabled].asBoolean) { (cIdx * ch[\strumMs].asFloat / 1000.0) } { 0.0 };
					var v = (baseVel * (ch[\velDecay].asFloat ** cIdx)).clip(1.0, 127.0).round(1).asInteger;
					this.triggerNoteWithEchoFor(inst, srcID, instChan, cn, v, stepGateSec, jitterSec + strumOff, myPlayGen, myNoteGen);
				};
			};
		};

		txDesc = "S" ++ (idx + 1).asString.padLeft(2, "0")
			++ " raw=" ++ rawNote
			++ "->sc=" ++ baseNote
			++ " notes=" ++ chordNotes.asString
			++ if(ap[\enabled].asBoolean) { " arp=" ++ ap[\rateMult] ++ "x" } { "" }
			++ if(instFx[\echo][\enabled].asBoolean) { " echo=" ++ instFx[\echo][\repeats] ++ "x(" ++ instFx[\echo][\pitchShift] ++ "st)" } { "" }
			++ if(ccSent >= 0) { " cc" ++ instCcNum ++ "=" ++ ccSent } { "" }
			++ " vel=" ++ baseVel.round(1).asInteger;
		inst[\lastTransformSummary] = txDesc;
		lastTransformSummary = txDesc;

		if(oscAddr.notNil) {
			oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, outNotesCount.asInteger, firstOutNote.asInteger, ccSent.asInteger, inst[\activeNoteCounts].size, totalNotesEmitted, totalCcEmitted, 1, instLabel);
			oscAddr.sendMsg('/sq/evt', idx.asInteger, txDesc, instLabel);
		};
	}

	*startInstance { |inst|
		var myPlayGen, myNoteGen, clk;
		if(inst.isNil) { ^this };
		if(inst[\playing].asBoolean) { ^this };

		inst[\seqGen] = inst[\seqGen] + 1;
		myPlayGen = inst[\seqGen];
		myNoteGen = inst[\noteOffGen];
		inst[\playing] = true;
		inst[\stepCursor] = if(inst[\dirMode] == 1) { inst[\numSteps] - 1 } { 0 };
		inst[\pingDir] = 1;
		inst[\stepPhaseToggle] = 0;

		if(inst[\seqClock].notNil) { try { inst[\seqClock].stop } {} };
		clk = TempoClock(inst[\bpm].asFloat.clip(40.0, 240.0) / 60.0);
		inst[\seqClock] = clk;

		inst[\seqRoutine] = Routine({
			while { inst[\playing].asBoolean and: { inst[\seqGen] == myPlayGen } } {
				var idx = this.nextStepIndexFor(inst);
				var baseBeats = this.stepDurationBeatsFor(inst);
				var swingVal = inst[\swing].asFloat;
				var swingFactor = if(inst[\stepPhaseToggle] == 0) { 1.0 + (swingVal * 0.5) } { 1.0 - (swingVal * 0.5) };
				var waitBeats = (baseBeats * swingFactor).max(0.03);
				var waitSec = waitBeats / clk.tempo;

				inst[\stepPhaseToggle] = 1 - inst[\stepPhaseToggle];
				this.processStepFor(inst, idx, waitSec, myPlayGen, myNoteGen);
				waitBeats.wait;
			};
		}).play(clk);

		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
	}

	*stopInstance { |inst, pushAfter = true|
		if(inst.isNil) { ^this };
		inst[\seqGen] = inst[\seqGen] + 1;
		inst[\playing] = false;
		if(inst[\seqRoutine].notNil) { try { inst[\seqRoutine].stop } {}; inst[\seqRoutine] = nil };
		if(inst[\seqClock].notNil) { try { inst[\seqClock].stop } {}; inst[\seqClock] = nil };
		this.allNotesOffInstance(inst);
		if(oscAddr.notNil) {
			oscAddr.sendMsg('/sq/step', -1, 60, 0, -1, -1, 0, totalNotesEmitted, totalCcEmitted, 0, inst[\label].asString);
		};
		if(pushAfter) {
			this.syncLegacyVarsFromSelected;
			this.pushSync(force: true);
		};
	}

	*stopAll {
		instances.values.do { |inst|
			this.stopInstance(inst, pushAfter: false);
		};
		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
	}

	*start {
		var inst;
		this.reconcile;
		inst = this.currentInstance;
		if(inst.isNil) {
			"ScStepSeq: Cannot start — no Design synthesizer active.".warn;
			this.pushSync(force: true);
			^this;
		};
		this.startInstance(inst);
	}

	*stop {
		var inst = this.currentInstance;
		if(inst.notNil) {
			this.stopInstance(inst, pushAfter: true);
		} {
			playing = false;
			this.pushSync(force: true);
		};
	}

	// ========================================================================
	// Adaptive Design Calibration & Generative Pattern Presets
	// ========================================================================

	*selectTargetDesign { |labelOrId|
		var clean = labelOrId.asString.stripWhiteSpace;
		var matchK;
		if(clean.beginsWith("design:")) { clean = clean.copyToEnd(7) };
		targetDesignLabel = clean;
		this.reconcile;
		matchK = instanceOrder.detect { |k|
			var inst = instances[k];
			inst.notNil and: { inst[\label] == clean or: { k.asString == clean } }
		};
		if(matchK.notNil) {
			selectedKey = matchK;
		};
		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
		this.pushStepsSync(force: true);
	}

	*adaptToDesign {
		var inst, zones, instFx, instSteps;
		var gMin = 36, gMax = 84;
		// Reconcile FIRST so zones & ccTargets reflect the currently targeted synth!
		this.reconcile;
		inst = this.currentInstance;
		if(inst.isNil) { ^this };
		zones = inst[\zones];
		instFx = inst[\fx];
		instSteps = inst[\steps];

		if(zones.notEmpty) {
			var mins = zones.collect { |z| z[0] };
			var maxs = zones.collect { |z| z[1] };
			gMin = mins.minItem.clip(24, 72);
			gMax = maxs.maxItem.clip(gMin + 12, 108);
			if(gMin < 36 and: { gMax > 48 }) { gMin = 36 };
			if(gMax > 96 and: { gMin < 84 }) { gMax = 90 };
		};

		instFx[\scale][\foldMin] = gMin;
		instFx[\scale][\foldMax] = gMax;

		instSteps.do { |st|
			var n = st[\note].asInteger;
			while { n < gMin } { n = n + 12 };
			while { n > gMax } { n = n - 12 };
			st[\note] = n.clip(0, 127);
			if(st[\ccVal].asInteger >= 0 and: { st[\ccVal].asInteger < 18 }) {
				st[\ccVal] = 36;
			};
		};

		// Auto-select most musical non-destructive CC target (NEVER pick vol/mute/pan!)
		if(inst[\ccTargets].notEmpty) {
			inst[\targetCcNum] = this.pickDefaultCcNum(inst[\ccTargets]);
		};

		this.syncLegacyVarsFromSelected;
		this.pushSync(force: true);
		this.pushStepsSync(force: true);
	}

	*applyPatternPreset { |presetName|
		var inst = this.currentInstance;
		var instFx, instSteps, instNumSteps, instEuclidHits;
		var name = presetName.asString.toLower;
		var gMin, gMax, center, scaleIvs;

		if(inst.isNil) { ^this };
		instFx = inst[\fx];
		instSteps = inst[\steps];
		instNumSteps = inst[\numSteps].asInteger;
		instEuclidHits = inst[\euclidHits].asInteger;
		gMin = instFx[\scale][\foldMin].asInteger;
		gMax = instFx[\scale][\foldMax].asInteger;
		center = ((gMin + gMax) * 0.5).round(1).asInteger.clip(36, 72);
		scaleIvs = this.scaleIntervals(instFx[\scale][\scaleIdx]);

		switch(name,
			"euclidean", {
				16.do { |i|
					var hit = this.isEuclideanHit(i, instNumSteps, instEuclidHits);
					var iv = scaleIvs[i % scaleIvs.size];
					instSteps[i][\active] = hit;
					instSteps[i][\note] = (center + iv).clip(gMin, gMax);
					instSteps[i][\vel] = if((i % 4) == 0) { 116 } { 88 };
					instSteps[i][\ratchet] = if(hit and: { (i % 7) == 5 }) { 2 } { 1 };
				};
			},
			"bass", {
				var bassPattern = #[0, 0, -1, 0, 3, -1, 5, 0, 0, 0, 7, -1, 5, 3, 0, -1];
				var bassBase = gMin.clip(24, 60);
				16.do { |i|
					var p = bassPattern[i];
					instSteps[i][\active] = (p >= 0);
					if(p >= 0) {
						instSteps[i][\note] = (bassBase + p).clip(gMin, gMax.max(gMin + 12));
						instSteps[i][\vel] = if((i % 4) == 0) { 118 } { 92 };
						instSteps[i][\ccVal] = (40 + ((i * 13) % 70)).clip(20, 115);
					} {
						instSteps[i][\ccVal] = -1;
					};
					instSteps[i][\ratchet] = 1;
				};
			},
			"arp", {
				16.do { |i|
					var iv = scaleIvs[i % scaleIvs.size];
					var oct = ((i / 4).floor.asInteger % 2) * 12;
					instSteps[i][\active] = true;
					instSteps[i][\note] = (center + iv + oct).clip(gMin, gMax);
					instSteps[i][\vel] = 84 + ((i * 7) % 32);
					instSteps[i][\gate] = 0.7;
					instSteps[i][\ratchet] = 1;
				};
			},
			"ambient", {
				16.do { |i|
					var hit = ((i % 4) == 0) or: { i == 10 };
					var iv = scaleIvs[(i * 2) % scaleIvs.size];
					instSteps[i][\active] = hit;
					instSteps[i][\note] = (center + iv).clip(gMin, gMax);
					instSteps[i][\vel] = 75 + (i % 25);
					instSteps[i][\gate] = 1.35;
					instSteps[i][\prob] = if((i % 4) == 0) { 1.0 } { 0.7 };
					instSteps[i][\ratchet] = 1;
				};
			},
			"mutate", {
				16.do { |i|
					if(0.35.coin) { instSteps[i][\active] = instSteps[i][\active].not };
					if(0.45.coin) {
						var iv = scaleIvs.choose;
						var oct = #[0, 12, -12].choose;
						instSteps[i][\note] = (center + iv + oct).clip(gMin, gMax);
					};
					if(0.3.coin) { instSteps[i][\vel] = rrand(68, 122) };
					instSteps[i][\ratchet] = if(0.15.coin) { #[2, 3].choose } { 1 };
				};
			},
			"clear", {
				16.do { |i|
					instSteps[i][\active] = false;
					instSteps[i][\ccVal] = -1;
					instSteps[i][\ratchet] = 1;
				};
			},
			"randomize", {
				var anyActive = false;
				var rootNote = (center - (center % 12)) + (instFx[\scale][\root].asInteger % 12);
				16.do { |i|
					var act = 0.65.coin;
					var iv = scaleIvs.choose;
					var oct = #[-12, 0, 0, 12].choose;
					if(act) { anyActive = true };
					instSteps[i][\active] = act;
					instSteps[i][\note] = (rootNote + iv + oct).clip(gMin, gMax);
					instSteps[i][\vel] = rrand(48, 127);
					instSteps[i][\gate] = rrand(0.25, 1.35).round(0.05);
					instSteps[i][\prob] = #[0.5, 0.7, 0.85, 1.0, 1.0].choose;
					instSteps[i][\ccVal] = if(0.6.coin) { rrand(15, 120) } { -1 };
					instSteps[i][\ratchet] = if(0.2.coin) { #[2, 3, 4].choose } { 1 };
				};
				if(anyActive.not) {
					instSteps[0][\active] = true;
				};
			}
		);

		this.syncLegacyVarsFromSelected;
		this.pushStepsSync(force: true);
	}

	// ========================================================================
	// IDE Sync Payloads
	// ========================================================================

	*instancesSummaryPayload {
		^instanceOrder.asArray.select { |k| instances[k].notNil }.collect { |k|
			var inst = instances[k];
			[
				inst[\label].asString,
				inst[\prefix].asString,
				if(inst[\playing].asBoolean) { 1 } { 0 },
				inst[\bpm].asFloat,
				inst[\numSteps].asInteger,
				inst[\activeNoteCounts].size.asInteger
			]
		}
	}

	*pushSync { |force = false|
		var payload, sig;
		if(this.isIDEProcess.not) { ^this };
		this.syncLegacyVarsFromSelected;

		payload = [
			if(designActive) { 1 } { 0 },
			designLabel.asString,
			designPrefix.asString,
			if(playing) { 1 } { 0 },
			bpm.asFloat,
			divIdx.asInteger,
			numSteps.asInteger,
			dirMode.asInteger,
			swing.asFloat,
			gateScale.asFloat,
			octaveShift.asInteger,
			midiChan.asInteger,
			targetCcNum.asInteger,
			euclidHits.asInteger,
			designZones,
			designCcTargets,
			[
				if(fx[\scale][\enabled]) { 1 } { 0 },
				fx[\scale][\root].asInteger,
				fx[\scale][\scaleIdx].asInteger,
				fx[\scale][\transpose].asInteger,
				fx[\scale][\foldMin].asInteger,
				fx[\scale][\foldMax].asInteger
			],
			[
				if(fx[\chord][\enabled]) { 1 } { 0 },
				fx[\chord][\voicing].asInteger,
				fx[\chord][\inversion].asInteger,
				fx[\chord][\strumMs].asFloat,
				fx[\chord][\velDecay].asFloat
			],
			[
				if(fx[\arp][\enabled]) { 1 } { 0 },
				fx[\arp][\mode].asInteger,
				fx[\arp][\octaves].asInteger,
				fx[\arp][\rateMult].asInteger,
				fx[\arp][\gate].asFloat
			],
			[
				if(fx[\human][\enabled]) { 1 } { 0 },
				fx[\human][\timeJitterMs].asFloat,
				fx[\human][\velRand].asFloat,
				fx[\human][\accent].asFloat,
				fx[\human][\prob].asFloat
			],
			[
				if(fx[\echo][\enabled]) { 1 } { 0 },
				fx[\echo][\repeats].asInteger,
				fx[\echo][\delayMs].asFloat,
				fx[\echo][\velDecay].asFloat,
				fx[\echo][\pitchShift].asInteger
			],
			this.instancesSummaryPayload
		];

		sig = payload.asString;
		if(force or: { sig != lastSyncSignature }) {
			lastSyncSignature = sig;
			if(ScIDE.connected) {
				ScIDE.send(\stepSeqSync, payload);
			};
		};
	}

	*pushStepsSync { |force = false|
		var inst, curSteps, list, sig;
		if(this.isIDEProcess.not) { ^this };
		inst = this.currentInstance;
		curSteps = if(inst.notNil) { inst[\steps] } { steps };

		list = curSteps.collect { |st, idx|
			[
				idx.asInteger,
				if(st[\active]) { 1 } { 0 },
				st[\note].asInteger,
				st[\vel].asInteger,
				st[\gate].asFloat,
				st[\prob].asFloat,
				st[\ccVal].asInteger,
				st[\ratchet].asInteger
			]
		};

		sig = (if(inst.notNil) { inst[\label].asString } { "" } ++ "|" ++ list.asString);
		if(force or: { sig != lastStepsSignature }) {
			lastStepsSignature = sig;
			if(ScIDE.connected) {
				ScIDE.send(\stepSeqStepsSync, list);
			};
		};
	}

	// ========================================================================
	// ScIDE.request Entry Points
	// ========================================================================

	*requestInit { |id, data|
		this.initForIDE(Server.default);
		if(data.notNil and: { data.size > 0 }) {
			this.setOscPort(data.asInteger);
		};
		this.pushSync(force: true);
		this.pushStepsSync(force: true);
		if(ScIDE.connected) {
			ScIDE.send(\designMidiSources, this.getMidiSourcesPayload);
		};
	}

	*requestSyncNow { |id, data|
		this.reconcile;
		this.pushSync(force: true);
		this.pushStepsSync(force: true);
	}

	*requestSetOscPort { |id, data|
		this.setOscPort(data.asInteger);
	}

	*requestSetPlaying { |id, data|
		var on = (data == "1" or: { data == "true" });
		if(on) { this.start } { this.stop };
	}

	*requestSetPlayingFor { |id, data|
		// label|1 or label|0
		var parts = data.asString.split($|);
		if(parts.size >= 2) {
			var lbl = parts[0].asString.stripWhiteSpace;
			var on = (parts[1] == "1" or: { parts[1] == "true" });
			var matchK;
			if(lbl.beginsWith("design:")) { lbl = lbl.copyToEnd(7) };
			this.reconcile;
			matchK = instanceOrder.detect { |k|
				var inst = instances[k];
				inst.notNil and: { inst[\label] == lbl or: { k.asString == lbl } }
			};
			if(matchK.notNil) {
				if(on) { this.startInstance(instances[matchK]) } { this.stopInstance(instances[matchK], pushAfter: true) };
			};
		};
	}

	*requestSetTransport { |id, data|
		// bpm|divIdx|numSteps|dirMode|swing|gateScale|octaveShift|midiChan|targetCcNum|euclidHits
		var parts = data.asString.split($|);
		var inst = this.currentInstance;
		if(parts.size >= 10) {
			var newBpm = parts[0].asFloat.clip(40.0, 240.0);
			if(inst.notNil) {
				inst[\bpm] = newBpm;
				if(inst[\seqClock].notNil) { inst[\seqClock].tempo = newBpm / 60.0 };
				inst[\divIdx] = parts[1].asInteger.clip(0, 5);
				inst[\numSteps] = parts[2].asInteger.clip(1, 16);
				inst[\dirMode] = parts[3].asInteger.clip(0, 4);
				inst[\swing] = parts[4].asFloat.clip(0.0, 0.75);
				inst[\gateScale] = parts[5].asFloat.clip(0.1, 1.5);
				inst[\octaveShift] = parts[6].asInteger.clip(-3, 3);
				inst[\midiChan] = parts[7].asInteger.clip(0, 15);
				inst[\targetCcNum] = parts[8].asInteger.clip(0, 127);
				inst[\euclidHits] = parts[9].asInteger.clip(1, 16);
				this.syncLegacyVarsFromSelected;
			} {
				bpm = newBpm;
				divIdx = parts[1].asInteger.clip(0, 5);
				numSteps = parts[2].asInteger.clip(1, 16);
				dirMode = parts[3].asInteger.clip(0, 4);
				swing = parts[4].asFloat.clip(0.0, 0.75);
				gateScale = parts[5].asFloat.clip(0.1, 1.5);
				octaveShift = parts[6].asInteger.clip(-3, 3);
				midiChan = parts[7].asInteger.clip(0, 15);
				targetCcNum = parts[8].asInteger.clip(0, 127);
				euclidHits = parts[9].asInteger.clip(1, 16);
			};
			this.pushSync(force: false);
		};
	}

	*requestSetStep { |id, data|
		// idx|active|note|vel|gate|prob|ccVal|ratchet
		var parts = data.asString.split($|);
		var inst = this.currentInstance;
		var curSteps = if(inst.notNil) { inst[\steps] } { steps };
		if(parts.size >= 8) {
			var idx = parts[0].asInteger;
			if((idx >= 0) and: { idx < 16 }) {
				var st = curSteps[idx];
				st[\active] = (parts[1] == "1");
				st[\note] = parts[2].asInteger.clip(0, 127);
				st[\vel] = parts[3].asInteger.clip(1, 127);
				st[\gate] = parts[4].asFloat.clip(0.1, 1.5);
				st[\prob] = parts[5].asFloat.clip(0.0, 1.0);
				st[\ccVal] = parts[6].asInteger.clip(-1, 127);
				st[\ratchet] = parts[7].asInteger.clip(1, 4);
			};
		};
	}

	*requestSetFx { |id, data|
		// slot|param|value
		var parts = data.asString.split($|);
		var inst = this.currentInstance;
		var curFx = if(inst.notNil) { inst[\fx] } { fx };
		if(parts.size >= 3) {
			var slot = parts[0].asSymbol;
			var param = parts[1].asSymbol;
			var val = parts[2].asFloat;
			if(curFx[slot].notNil) {
				if(param == \enabled) {
					curFx[slot][\enabled] = (val > 0.5);
				} {
					if(#[root, scaleIdx, transpose, foldMin, foldMax, voicing, inversion, mode, octaves, rateMult, repeats, pitchShift].includes(param)) {
						curFx[slot][param] = val.round(1).asInteger;
					} {
						curFx[slot][param] = val;
					};
				};
			};
		};
	}

	*requestSetDesignContext { |id, data|
		// mode|prefix|label
		var parts = data.asString.split($|);
		var mode = if(parts.size >= 1) { parts[0].asString } { "" };
		if(mode == "design") {
			var pref = if(parts.size >= 2) { parts[1].asString } { "" };
			var lbl = if(parts.size >= 3) { parts[2].asString } { "" };
			xAppendDesignHint = true;
			xAppendDesignPrefix = pref;
			xAppendDesignLabel = lbl;
			if(lbl.notEmpty and: { pref.notEmpty }) {
				xAppendPrefixes[lbl.asSymbol] = pref;
			};
			defer({
				this.reconcile;
				this.pushSync(force: true);
				this.pushStepsSync(force: true);
			}, 0.25);
		};
	}

	*requestAdaptToDesign { |id, data|
		this.adaptToDesign;
	}

	*requestSelectTarget { |id, data|
		this.selectTargetDesign(data.asString);
	}

	*requestPreset { |id, data|
		this.applyPatternPreset(data.asString);
	}

	*requestListMidiSources { |id, data|
		if(ScIDE.connected) {
			ScIDE.send(\designMidiSources, this.getMidiSourcesPayload);
		};
	}

	*requestSelectMidiSource { |id, data|
		this.selectMidiSource(data.asString);
	}
}
