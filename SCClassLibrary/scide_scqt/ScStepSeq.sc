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
		this.initDefaultSteps;
		this.initDefaultFx;
	}

	*initDefaultSteps {
		var defaultNotes = #[48, 55, 60, 63, 67, 60, 58, 63, 48, 60, 67, 70, 63, 60, 55, 62];
		var defaultGates = #[1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1];
		steps = Array.fill(16, { |i|
			(
				active: (defaultGates[i] == 1),
				note: defaultNotes[i],
				vel: if((i % 4) == 0) { 112 } { 90 },
				gate: 1.0,
				prob: 1.0,
				ccVal: -1,
				ratchet: 1
			)
		});
	}

	*initDefaultFx {
		fx = (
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
		);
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
		this.stop;
		designActive = false;
		xAppendDesignHint = false;
		this.pushSync(force: true);
	}

	*onCmdPeriod {
		this.stop;
		this.allNotesOff;
		defer({
			this.reconcile;
			this.pushSync(force: true);
		}, 0.14);
	}

	*onDesignStopped {
		this.stop;
		this.allNotesOff;
		xAppendDesignHint = false;
		designActive = false;
		designLabel = "";
		designPrefix = "";
		designZones = [];
		designCcTargets = [];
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

	*detectActiveDesignSynth {
		var env = currentEnvironment;
		var hasMidiDefs = false;
		var hasDesignEnv = false;
		var hasSubtractiveFallback = false;
		var label = "";
		var zones = List.new;
		var ccTargets = List.new;
		var srcUid = nil;
		var ndefDict;

		// Check live MIDIdefs (noteOn or control)
		if(MIDIdef.all.notNil) {
			MIDIdef.all.values.do { |mdef|
				if(mdef.notNil and: { mdef.enabled }) {
					if(mdef.msgType == \noteOn or: { mdef.msgType == \control }) {
						hasMidiDefs = true;
						if(srcUid.isNil and: { mdef.srcID.notNil }) {
							srcUid = mdef.srcID;
						};
					};
				};
			};
		};

		if(env.notNil) {
			var designDict = nil;
			// Check namespaced Design Event/Dictionary entries first (multi-Design coexistence)
			env.keysValuesDo { |ekey, eval|
				if(eval.isKindOf(Dictionary)) {
					[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth, \synthGroup, \fxGroup].do { |sym|
						var dv = eval[sym];
						if(dv.notNil and: { dv.isKindOf(Synth) or: { dv.isKindOf(Group) } }) {
							if(dv.isPlaying.not and: { dv.nodeID.notNil }) {
								NodeWatcher.register(dv, true);
							};
							if(dv.isPlaying or: { hasMidiDefs }) {
								hasDesignEnv = true;
								designDict = eval;
								if(dv.isKindOf(Synth) and: { label.isEmpty }) {
									label = dv.defName.asString;
								};
							};
						};
					};
				};
			};

			// Check top-level Design environment markers
			[\masterFx, \fxSynth, \masterSynth, \globalFx, \synthGroup, \fxGroup, \masterGroup, \ccVals, \notes, \zoneNotes, \subSynth, \cc, \buses].do { |sym|
				var v = env[sym];
				if(v.notNil) {
					if(v.isKindOf(Synth) or: { v.isKindOf(Group) }) {
						if(v.isPlaying.not and: { v.nodeID.notNil }) {
							NodeWatcher.register(v, true);
						};
						if(v.isPlaying or: { hasMidiDefs }) { hasDesignEnv = true };
					} {
						if(hasMidiDefs) { hasDesignEnv = true };
					};
				};
			};
			if(srcUid.isNil and: { env[\myUid].notNil }) {
				srcUid = env[\myUid];
			};
			[\masterFx, \fxSynth, \masterSynth, \globalFx, \outSynth].do { |sym|
				var s = env[sym];
				if(label.isEmpty and: { s.isKindOf(Synth) }) {
					label = s.defName.asString;
				};
			};
			if(label.isEmpty) {
				env.keysValuesDo { |k, v|
					if(label.isEmpty and: { v.notNil } and: { v.class.name == \Window or: { v.respondsTo(\isClosed) and: { v.respondsTo(\name) } } }) {
						try {
							if(v.isClosed.not and: { v.name.asString.notEmpty }) {
								label = v.name.asString;
							};
						} {};
					};
				};
			};

			// Extract zone ranges from namespaced designDict[\ccVals] or top-level ~ccVals
			{
				var cv = if(designDict.notNil and: { designDict[\ccVals].isKindOf(Dictionary) }) {
					designDict[\ccVals]
				} {
					if(env[\ccVals].isKindOf(Dictionary)) { env[\ccVals] } { nil }
				};
				if(cv.notNil) {
					(1..8).do { |z|
						var minK = ("min" ++ z).asSymbol;
						var maxK = ("max" ++ z).asSymbol;
						if(cv[minK].notNil and: { cv[maxK].notNil }) {
							zones.add([cv[minK].asInteger.clip(0, 127), cv[maxK].asInteger.clip(0, 127)]);
						};
					};
				};
			}.value;

			// Extract CC targets from namespaced designDict[\cc] or top-level ~cc
			{
				var ccDict = if(designDict.notNil and: { designDict[\cc].isKindOf(Dictionary) }) {
					designDict[\cc]
				} {
					if(env[\cc].isKindOf(Dictionary)) { env[\cc] } { nil }
				};
				if(ccDict.notNil) {
					var keys = ccDict.keys.asArray.sort { |a, b| a.asString < b.asString };
					keys.do { |k|
						var num = ccDict[k];
						if(num.isNumber) {
							ccTargets.add([k.asString, num.asInteger.clip(0, 127)]);
						};
					};
				};
			}.value;
		};

		// Check Design subtractive fallback Ndef
		if(server.notNil) {
			ndefDict = Ndef.dictFor(server);
			if(ndefDict.notNil and: { ndefDict[\subtractiveDesign].notNil } and: { ndefDict[\subtractiveDesign].isPlaying }) {
				hasSubtractiveFallback = true;
				if(label.isEmpty) { label = "subtractiveDesign" };
			};
		};

		// Treat as Design synth whenever live MIDIdefs exist (from Design tab, Custom tab, Remake, Fix, or X-Append) or Design fallback Ndef is active
		if((hasMidiDefs and: { hasDesignEnv or: { xAppendDesignHint } or: { hasSubtractiveFallback } or: { MIDIdef.all.values.any { |m| m.notNil and: { m.enabled } and: { m.msgType == \noteOn } } } }).not
			and: { hasSubtractiveFallback.not }
		) {
			^nil
		};

		// Extract zone ranges from ~ccVals or ~zoneRanges if not already populated
		if(zones.isEmpty and: { env.notNil } and: { env[\ccVals].isKindOf(Dictionary) }) {
			var cv = env[\ccVals];
			(1..8).do { |z|
				var minK = ("min" ++ z).asSymbol;
				var maxK = ("max" ++ z).asSymbol;
				if(cv[minK].notNil and: { cv[maxK].notNil }) {
					zones.add([cv[minK].asInteger.clip(0, 127), cv[maxK].asInteger.clip(0, 127)]);
				};
			};
		};
		if(zones.isEmpty and: { env.notNil } and: { env[\zoneRanges].isKindOf(Collection) }) {
			env[\zoneRanges].do { |zr|
				if(zr.isKindOf(Collection) and: { zr.size >= 2 }) {
					zones.add([zr[0].asInteger.clip(0, 127), zr[1].asInteger.clip(0, 127)]);
				};
			};
		};

		// Extract ~cc targets if not already populated
		if(ccTargets.isEmpty and: { env.notNil } and: { env[\cc].isKindOf(Dictionary) }) {
			var ccDict = env[\cc];
			var keys = ccDict.keys.asArray.sort { |a, b| a.asString < b.asString };
			keys.do { |k|
				var num = ccDict[k];
				if(num.isNumber) {
					ccTargets.add([k.asString, num.asInteger.clip(0, 127)]);
				};
			};
		};

		if(ccTargets.isEmpty) {
			ccTargets.add(["cutoff", 74]);
			ccTargets.add(["mod", 1]);
		};

		if(xAppendDesignLabel.notEmpty) {
			label = xAppendDesignLabel;
		} {
			if(label.isEmpty) { label = "Design Synth" };
		};

		^(
			active: true,
			label: label,
			prefix: xAppendDesignPrefix,
			srcUid: srcUid,
			zones: zones.asArray,
			ccTargets: ccTargets.asArray,
			hasSubtractiveFallback: hasSubtractiveFallback
		)
	}

	*reconcile {
		var info = this.detectActiveDesignSynth;
		if(info.notNil) {
			var prevActive = designActive;
			var prevLabel = designLabel;
			designActive = true;
			designLabel = info[\label];
			designPrefix = info[\prefix];
			designZones = info[\zones];
			designCcTargets = info[\ccTargets];
			if(prevActive and: { prevLabel != designLabel }) {
				// Prevent stuck notes when Design Synth A is replaced by Design Synth B
				this.allNotesOff;
			};
			if(prevActive.not or: { prevLabel != designLabel }) {
				// Keep current pattern, but if targetCcNum is missing from new synth's CC targets, update it
				if(designCcTargets.notEmpty) {
					var hasCur = designCcTargets.any { |pair| pair[1] == targetCcNum };
					if(hasCur.not) {
						var prefCc = designCcTargets.detect { |pair|
							var nm = pair[0].toLower;
							nm.contains("lpf") or: { nm.contains("cutoff") } or: { nm.contains("fx") }
						} ?? { designCcTargets.first };
						targetCcNum = prefCc[1].asInteger;
					};
				};
			};
		} {
			if(designActive) {
				this.stop;
				this.allNotesOff;
			};
			designActive = false;
			designLabel = "";
			designPrefix = "";
			designZones = [];
			designCcTargets = [];
		};
		this.pushSync(force: false);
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
			if(mdef.notNil) {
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
		var sc = fx[\scale];
		var root = sc[\root].asInteger.mod(12);
		var intervals = this.scaleIntervals(sc[\scaleIdx]);
		var raw = midiNote.asInteger + sc[\transpose].asInteger + (octaveShift.asInteger * 12);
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
		var ch = fx[\chord];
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
		var snapToScale = fx[\scale][\enabled].asBoolean and: { #[6, 12].includes(vId) };
		var notes;
		if(ch[\enabled].asBoolean.not) { ^[rootNote.clip(0, 127).asInteger] };

		notes = rawOffsets.collect { |off|
			var n = rootNote + off;
			if(snapToScale) {
				// Snap diatonic / cluster intervals to active scale when Scale FX is active
				var sc = fx[\scale];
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
		var ap = fx[\arp];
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
		var env = currentEnvironment;
		var src = nil;
		if(MIDIdef.all.notNil) {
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

	*emitNoteOn { |srcID, chan, note, vel|
		var key = (srcID.asString ++ "|" ++ chan.asString ++ "|" ++ note.asString).asSymbol;
		var rec = activeNoteCounts[key];
		var n = note.asInteger.clip(0, 127);
		var v = vel.asInteger.clip(1, 127);
		if(rec.isNil) {
			activeNoteCounts[key] = (src: srcID, chan: chan, note: n, count: 1);
		} {
			rec[\count] = rec[\count] + 1;
		};
		totalNotesEmitted = totalNotesEmitted + 1;
		try {
			MIDIIn.doNoteOnAction(srcID, chan, n, v);
		} {};
	}

	*emitNoteOff { |srcID, chan, note|
		var key = (srcID.asString ++ "|" ++ chan.asString ++ "|" ++ note.asString).asSymbol;
		var rec = activeNoteCounts[key];
		var n = note.asInteger.clip(0, 127);
		if(rec.notNil) {
			rec[\count] = (rec[\count] - 1).max(0);
			if(rec[\count] <= 0) {
				activeNoteCounts.removeAt(key);
				try {
					MIDIIn.doNoteOffAction(srcID, chan, n, 0);
				} {};
			};
		};
	}

	*debugActiveNoteCount { ^activeNoteCounts.size }

	*debugStats {
		^(
			steps: totalStepsTriggered,
			notes: totalNotesEmitted,
			cc: totalCcEmitted,
			echoes: totalEchoesEmitted,
			activeVoices: activeNoteCounts.size,
			lastBoundMidi: lastBoundMidiInfo,
			lastTransform: lastTransformSummary
		)
	}

	*allNotesOff {
		var entries;
		noteOffGen = noteOffGen + 1;
		entries = activeNoteCounts.values.copy;
		activeNoteCounts.clear;
		entries.do { |rec|
			try {
				MIDIIn.doNoteOffAction(rec[\src], rec[\chan], rec[\note], 0);
			} {};
		};
	}

	*scheduleSingleMidiNote { |srcID, chan, note, vel, durSec, myPlayGen, myNoteGen|
		var safeDur = durSec.clip(0.02, 8.0);
		if(playing.not or: { seqGen != myPlayGen } or: { noteOffGen != myNoteGen }) { ^this };
		this.emitNoteOn(srcID, chan, note, vel);
		if(seqClock.notNil) {
			seqClock.sched(safeDur * seqClock.tempo, {
				if(noteOffGen == myNoteGen) {
					this.emitNoteOff(srcID, chan, note);
				};
				nil
			});
		};
	}

	*triggerNoteWithEcho { |srcID, chan, note, vel, durSec, delayOffsetSec, myPlayGen, myNoteGen|
		var ec = fx[\echo];
		var scheduleFn = { |n, v, d, offSec|
			if(offSec <= 0.0005) {
				this.scheduleSingleMidiNote(srcID, chan, n, v, d, myPlayGen, myNoteGen);
			} {
				if(seqClock.notNil) {
					seqClock.sched(offSec * seqClock.tempo, {
						this.scheduleSingleMidiNote(srcID, chan, n, v, d, myPlayGen, myNoteGen);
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
				scheduleFn.(curN, curV.round(1).asInteger, durSec * 0.85, eOff);
			};
		};
	}

	*stepDurationBeats {
		^switch(divIdx.asInteger.clip(0, 5),
			0, { 1.0 },         // 1/4
			1, { 0.5 },         // 1/8
			2, { 0.25 },        // 1/16
			3, { 1.0 / 3.0 },   // 1/8T
			4, { 1.0 / 6.0 },   // 1/16T
			5, { 0.125 },       // 1/32
			{ 0.25 }
		)
	}

	*nextStepIndex {
		var n = numSteps.asInteger.clip(1, 16);
		var chosen = stepCursor.clip(0, n - 1);
		switch(dirMode.asInteger.clip(0, 4),
			0, { // Forward
				stepCursor = (chosen + 1) % n;
			},
			1, { // Reverse
				stepCursor = (chosen - 1 + n) % n;
			},
			2, { // Ping-Pong
				if(n <= 1) {
					stepCursor = 0;
				} {
					stepCursor = chosen + pingDir;
					if(stepCursor >= n) {
						pingDir = -1;
						stepCursor = (n - 2).max(0);
					} {
						if(stepCursor < 0) {
							pingDir = 1;
							stepCursor = 1.min(n - 1);
						};
					};
				};
			},
			3, { // Random
				stepCursor = n.rand;
			},
			4, { // Euclidean forward
				stepCursor = (chosen + 1) % n;
			}
		);
		^chosen
	}

	*processStep { |idx, stepDurSec, myPlayGen, myNoteGen|
		var st = steps[idx];
		var hm = fx[\human];
		var ap = fx[\arp];
		var ch = fx[\chord];
		var srcID, activeFlag, rawNote, baseNote, baseVel, stepGateSec, chordNotes;
		var globalProb, jitterSec, ccSent = -1, outNotesCount = 0, firstOutNote = -1;
		var txDesc;

		if(st.isNil) { ^this };
		rawNote = st[\note].asInteger;

		// Stop subtractive fallback Pbindef if it is running so sequencer owns the voice
		if(Pbindef.all.notNil and: { Pbindef.all[\subtractiveDesignSeq].notNil } and: { Pbindef(\subtractiveDesignSeq).isPlaying }) {
			try { Pbindef(\subtractiveDesignSeq).stop } {};
		};

		srcID = this.resolveDesignSrcID;

		// Optional per-step CC modulation
		if(st[\ccVal].asInteger >= 0) {
			ccSent = st[\ccVal].asInteger.clip(0, 127);
			totalCcEmitted = totalCcEmitted + 1;
			try {
				MIDIIn.doControlAction(srcID, midiChan, targetCcNum, ccSent);
			} {};
		};

		activeFlag = st[\active].asBoolean;
		if(dirMode == 4) {
			activeFlag = activeFlag and: { this.isEuclideanHit(idx, numSteps, euclidHits) };
		};
		if(activeFlag.not) {
			if(oscAddr.notNil) {
				oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, 0, -1, ccSent, activeNoteCounts.size, totalNotesEmitted, totalCcEmitted, 1);
			};
			^this
		};

		// Probability check (step prob * humanizer global prob)
		globalProb = if(hm[\enabled].asBoolean) { hm[\prob].asFloat.clip(0.0, 1.0) } { 1.0 };
		if((st[\prob].asFloat.clip(0.0, 1.0) * globalProb).coin.not) {
			if(oscAddr.notNil) {
				oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, 0, -1, ccSent, activeNoteCounts.size, totalNotesEmitted, totalCcEmitted, 1);
			};
			^this
		};

		totalStepsTriggered = totalStepsTriggered + 1;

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
		baseNote = this.quantizeNoteToScale(rawNote);
		chordNotes = this.buildChordNotes(baseNote);
		stepGateSec = (stepDurSec * gateScale * st[\gate].asFloat).clip(0.025, 4.0);

		if(ap[\enabled].asBoolean) {
			var seqNotes = this.buildArpSequence(chordNotes);
			var rateM = ap[\rateMult].asInteger.clip(1, 4);
			var subDur = stepDurSec / rateM;
			var arpGate = (subDur * ap[\gate].asFloat.clip(0.15, 1.0)).clip(0.02, 2.0);
			outNotesCount = rateM;
			firstOutNote = seqNotes[0];
			rateM.do { |k|
				var n = seqNotes[k % seqNotes.size];
				var v = (baseVel * (0.94 ** k)).clip(1.0, 127.0).round(1).asInteger;
				this.triggerNoteWithEcho(srcID, midiChan, n, v, arpGate, jitterSec + (k * subDur), myPlayGen, myNoteGen);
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
						this.triggerNoteWithEcho(srcID, midiChan, cn, v, rGate, jitterSec + (r * rDur) + strumOff, myPlayGen, myNoteGen);
					};
				};
			} {
				chordNotes.do { |cn, cIdx|
					var strumOff = if(ch[\enabled].asBoolean) { (cIdx * ch[\strumMs].asFloat / 1000.0) } { 0.0 };
					var v = (baseVel * (ch[\velDecay].asFloat ** cIdx)).clip(1.0, 127.0).round(1).asInteger;
					this.triggerNoteWithEcho(srcID, midiChan, cn, v, stepGateSec, jitterSec + strumOff, myPlayGen, myNoteGen);
				};
			};
		};

		txDesc = "S" ++ (idx + 1).asString.padLeft(2, "0")
			++ " raw=" ++ rawNote
			++ "->sc=" ++ baseNote
			++ " notes=" ++ chordNotes.asString
			++ if(ap[\enabled].asBoolean) { " arp=" ++ ap[\rateMult] ++ "x" } { "" }
			++ if(fx[\echo][\enabled].asBoolean) { " echo=" ++ fx[\echo][\repeats] ++ "x(" ++ fx[\echo][\pitchShift] ++ "st)" } { "" }
			++ if(ccSent >= 0) { " cc" ++ targetCcNum ++ "=" ++ ccSent } { "" }
			++ " vel=" ++ baseVel.round(1).asInteger;
		lastTransformSummary = txDesc;

		if(oscAddr.notNil) {
			oscAddr.sendMsg('/sq/step', idx.asInteger, rawNote, outNotesCount.asInteger, firstOutNote.asInteger, ccSent.asInteger, activeNoteCounts.size, totalNotesEmitted, totalCcEmitted, 1);
			oscAddr.sendMsg('/sq/evt', idx.asInteger, txDesc);
		};
	}

	*start {
		var myPlayGen, myNoteGen;
		if(playing) { ^this };
		this.reconcile;
		if(designActive.not) {
			"ScStepSeq: Cannot start — no Design synthesizer active.".warn;
			this.pushSync(force: true);
			^this;
		};

		seqGen = seqGen + 1;
		myPlayGen = seqGen;
		myNoteGen = noteOffGen;
		playing = true;
		stepCursor = if(dirMode == 1) { numSteps - 1 } { 0 };
		pingDir = 1;
		stepPhaseToggle = 0;

		if(seqClock.notNil) { try { seqClock.stop } {} };
		seqClock = TempoClock(bpm.clip(40.0, 240.0) / 60.0);

		seqRoutine = Routine({
			while { playing and: { seqGen == myPlayGen } } {
				var idx = this.nextStepIndex;
				var baseBeats = this.stepDurationBeats;
				var swingFactor = if(stepPhaseToggle == 0) { 1.0 + (swing * 0.5) } { 1.0 - (swing * 0.5) };
				var waitBeats = (baseBeats * swingFactor).max(0.03);
				var waitSec = waitBeats / seqClock.tempo;

				stepPhaseToggle = 1 - stepPhaseToggle;
				this.processStep(idx, waitSec, myPlayGen, myNoteGen);
				waitBeats.wait;
			};
		}).play(seqClock);

		this.pushSync(force: true);
	}

	*stop {
		seqGen = seqGen + 1;
		playing = false;
		if(seqRoutine.notNil) { try { seqRoutine.stop } {}; seqRoutine = nil };
		if(seqClock.notNil) { try { seqClock.stop } {}; seqClock = nil };
		this.allNotesOff;
		if(oscAddr.notNil) {
			oscAddr.sendMsg('/sq/step', -1, 60, 0, -1, -1, 0, totalNotesEmitted, totalCcEmitted, 0);
		};
		this.pushSync(force: true);
	}

	// ========================================================================
	// Adaptive Design Calibration & Generative Pattern Presets
	// ========================================================================

	*adaptToDesign {
		var zones = designZones;
		var gMin = 36, gMax = 84;
		var env = currentEnvironment;
		this.reconcile;

		if(zones.notEmpty) {
			var mins = zones.collect { |z| z[0] };
			var maxs = zones.collect { |z| z[1] };
			// Sweet spot overlapping range or spanning active zones cleanly
			gMin = mins.minItem.clip(24, 72);
			gMax = maxs.maxItem.clip(gMin + 12, 108);
			// Narrow overly wide 0..127 into musical play range while preserving zone overlap
			if(gMin < 36 and: { gMax > 48 }) { gMin = 36 };
			if(gMax > 96 and: { gMin < 84 }) { gMax = 90 };
		};

		fx[\scale][\foldMin] = gMin;
		fx[\scale][\foldMax] = gMax;

		// Re-center existing steps smoothly into the new Design synth's sweet spot
		steps.do { |st|
			var n = st[\note].asInteger;
			while { n < gMin } { n = n + 12 };
			while { n > gMax } { n = n - 12 };
			st[\note] = n.clip(0, 127);
		};

		// Auto-select most musical CC target on the Design synth
		if(designCcTargets.notEmpty) {
			var pref = designCcTargets.detect { |pair|
				var nm = pair[0].toLower;
				nm.contains("lpf") or: { nm.contains("cutoff") } or: { nm.contains("fx") }
			} ?? { designCcTargets.first };
			targetCcNum = pref[1].asInteger;
		};

		this.pushSync(force: true);
		this.pushStepsSync(force: true);
	}

	*applyPatternPreset { |presetName|
		var name = presetName.asString.toLower;
		var gMin = fx[\scale][\foldMin].asInteger;
		var gMax = fx[\scale][\foldMax].asInteger;
		var center = ((gMin + gMax) * 0.5).round(1).asInteger.clip(36, 72);
		var scaleIvs = this.scaleIntervals(fx[\scale][\scaleIdx]);

		switch(name,
			"euclidean", {
				16.do { |i|
					var hit = this.isEuclideanHit(i, numSteps, euclidHits);
					var iv = scaleIvs[i % scaleIvs.size];
					steps[i][\active] = hit;
					steps[i][\note] = (center + iv).clip(gMin, gMax);
					steps[i][\vel] = if((i % 4) == 0) { 116 } { 88 };
					steps[i][\ratchet] = if(hit and: { (i % 7) == 5 }) { 2 } { 1 };
				};
			},
			"bass", {
				var bassPattern = #[0, 0, -1, 0, 3, -1, 5, 0, 0, 0, 7, -1, 5, 3, 0, -1];
				var bassBase = gMin.clip(24, 60);
				16.do { |i|
					var p = bassPattern[i];
					steps[i][\active] = (p >= 0);
					if(p >= 0) {
						steps[i][\note] = (bassBase + p).clip(gMin, gMax.max(gMin + 12));
						steps[i][\vel] = if((i % 4) == 0) { 118 } { 92 };
						steps[i][\ccVal] = (40 + ((i * 13) % 70)).clip(20, 115);
					} {
						steps[i][\ccVal] = -1;
					};
					steps[i][\ratchet] = 1;
				};
			},
			"arp", {
				16.do { |i|
					var iv = scaleIvs[i % scaleIvs.size];
					var oct = ((i / 4).floor.asInteger % 2) * 12;
					steps[i][\active] = true;
					steps[i][\note] = (center + iv + oct).clip(gMin, gMax);
					steps[i][\vel] = 84 + ((i * 7) % 32);
					steps[i][\gate] = 0.7;
					steps[i][\ratchet] = 1;
				};
			},
			"ambient", {
				16.do { |i|
					var hit = ((i % 4) == 0) or: { i == 10 };
					var iv = scaleIvs[(i * 2) % scaleIvs.size];
					steps[i][\active] = hit;
					steps[i][\note] = (center + iv).clip(gMin, gMax);
					steps[i][\vel] = 75 + (i % 25);
					steps[i][\gate] = 1.35;
					steps[i][\prob] = if((i % 4) == 0) { 1.0 } { 0.7 };
					steps[i][\ratchet] = 1;
				};
			},
			"mutate", {
				16.do { |i|
					if(0.35.coin) { steps[i][\active] = steps[i][\active].not };
					if(0.45.coin) {
						var iv = scaleIvs.choose;
						var oct = #[0, 12, -12].choose;
						steps[i][\note] = (center + iv + oct).clip(gMin, gMax);
					};
					if(0.3.coin) { steps[i][\vel] = rrand(68, 122) };
					steps[i][\ratchet] = if(0.15.coin) { #[2, 3].choose } { 1 };
				};
			},
			"clear", {
				16.do { |i|
					steps[i][\active] = false;
					steps[i][\ccVal] = -1;
					steps[i][\ratchet] = 1;
				};
			},
			"randomize", {
				var anyActive = false;
				var rootNote = (center - (center % 12)) + (fx[\scale][\root].asInteger % 12);
				16.do { |i|
					var act = 0.65.coin;
					var iv = scaleIvs.choose;
					var oct = #[-12, 0, 0, 12].choose;
					if(act) { anyActive = true };
					steps[i][\active] = act;
					steps[i][\note] = (rootNote + iv + oct).clip(gMin, gMax);
					steps[i][\vel] = rrand(48, 127);
					steps[i][\gate] = rrand(0.25, 1.35).round(0.05);
					steps[i][\prob] = #[0.5, 0.7, 0.85, 1.0, 1.0].choose;
					steps[i][\ccVal] = if(0.6.coin) { rrand(15, 120) } { -1 };
					steps[i][\ratchet] = if(0.2.coin) { #[2, 3, 4].choose } { 1 };
				};
				if(anyActive.not) {
					steps[0][\active] = true;
				};
			}
		);

		this.pushStepsSync(force: true);
	}

	// ========================================================================
	// IDE Sync Payloads
	// ========================================================================

	*pushSync { |force = false|
		var payload, sig;
		if(this.isIDEProcess.not) { ^this };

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
			]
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
		var list, sig;
		if(this.isIDEProcess.not) { ^this };

		list = steps.collect { |st, idx|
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

		sig = list.asString;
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

	*requestSetTransport { |id, data|
		// bpm|divIdx|numSteps|dirMode|swing|gateScale|octaveShift|midiChan|targetCcNum|euclidHits
		var parts = data.asString.split($|);
		if(parts.size >= 10) {
			bpm = parts[0].asFloat.clip(40.0, 240.0);
			if(seqClock.notNil) { seqClock.tempo = bpm / 60.0 };
			divIdx = parts[1].asInteger.clip(0, 5);
			numSteps = parts[2].asInteger.clip(1, 16);
			dirMode = parts[3].asInteger.clip(0, 4);
			swing = parts[4].asFloat.clip(0.0, 0.75);
			gateScale = parts[5].asFloat.clip(0.1, 1.5);
			octaveShift = parts[6].asInteger.clip(-3, 3);
			midiChan = parts[7].asInteger.clip(0, 15);
			targetCcNum = parts[8].asInteger.clip(0, 127);
			euclidHits = parts[9].asInteger.clip(1, 16);
			this.pushSync(force: false);
		};
	}

	*requestSetStep { |id, data|
		// idx|active|note|vel|gate|prob|ccVal|ratchet
		var parts = data.asString.split($|);
		if(parts.size >= 8) {
			var idx = parts[0].asInteger;
			if((idx >= 0) and: { idx < 16 }) {
				var st = steps[idx];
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
		if(parts.size >= 3) {
			var slot = parts[0].asSymbol;
			var param = parts[1].asSymbol;
			var val = parts[2].asFloat;
			if(fx[slot].notNil) {
				if(param == \enabled) {
					fx[slot][\enabled] = (val > 0.5);
				} {
					if(#[root, scaleIdx, transpose, foldMin, foldMax, voicing, inversion, mode, octaves, rateMult, repeats, pitchShift].includes(param)) {
						fx[slot][param] = val.round(1).asInteger;
					} {
						fx[slot][param] = val;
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
			xAppendDesignHint = true;
			xAppendDesignPrefix = if(parts.size >= 2) { parts[1].asString } { "" };
			xAppendDesignLabel = if(parts.size >= 3) { parts[2].asString } { "" };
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
