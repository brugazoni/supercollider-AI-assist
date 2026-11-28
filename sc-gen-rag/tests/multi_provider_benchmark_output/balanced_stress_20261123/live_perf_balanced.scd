// SIMULATED 12-ROUND LIVE PERFORMANCE STRESS TEST (Balanced Preset)


// R01 GENERATE [openrouter:minimax/minimax-m3.1-flash] PASS
(
// Névoas alvas: sopros cristalinos e camadas estocásticas
Ndef(\formasAlvas).fadeTime = 5;
Ndef(\formasAlvas, { |amp=0.11, cutoff=1800, pan=0, breath=0.08, t_trig=1|
	var env, drift, air, crystal, sig;
	env = EnvGen.kr(Env.perc(0.08, 2.8, 1, -3), t_trig, doneAction: 0);
	drift = LFNoise1.kr(0.07).range(0.82, 1.18);
	air = PinkNoise.ar(breath) * drift;
	air = LPF.ar(air, cutoff * LFNoise1.kr(0.11).range(0.7, 1.3));
	crystal = BPF.ar(air, LFNoise1.kr(0.19).range(900, 4200), 0.18) * 2.4;
	crystal = crystal + (BPF.ar(WhiteNoise.ar, 6200, 0.08) * 0.35);
	sig = LeakDC.ar(air + crystal) * env;
	Pan2.ar(sig * amp, pan);
}).play;

Ndef(\formasAlvas)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.86, 0.32)
};
Ndef(\formasAlvas)[11] = \filter -> { |in|
	CombC.ar(in, 0.82, [0.31, 0.43, 0.57], 2.6)
};
Ndef(\formasAlvas).set(\wet10, 0.34, \wet11, 0.18);

Pbindef(\formasAlvasSeq,
	\dur, Pwrand([1.8, 2.6, 3.4, 4.2], [0.3, 0.3, 0.22, 0.18], inf),
	\amp, Pwhite(0.055, 0.105, inf),
	\cutoff, Pwhite(900, 3200, inf),
	\breath, Pwhite(0.035, 0.11, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\formasAlvas).quant = 1;
Ndef(\formasAlvas)[1] = \set -> Pbindef(\formasAlvasSeq);

// Formas do Amor: vozes veladas, ressonantes e lunares
Ndef(\formasAmor).fadeTime = 4;
Ndef(\formasAmor, { |freq=220, amp=0.12, pan=0, t_trig=1, decay=2.2, vowel=0.5|
	var env, body, f1, f2, f3, formants, veil, sig;
	env = EnvGen.kr(Env.perc(0.12, decay.clip(0.4, 4.0), 1, -4), t_trig, doneAction: 0);
	body = Saw.ar([freq, freq * 1.006]).sum * 0.5;
	body = body + (SinOsc.ar(freq * 0.5) * 0.25);
	f1 = LinExp.kr(vowel.clip(0, 1), 0, 1, 260, 720);
	f2 = LinExp.kr(vowel.clip(0, 1), 0, 1, 680, 1900);
	f3 = LinExp.kr(vowel.clip(0, 1), 0, 1, 2100, 3200);
	formants = BPF.ar(body, [f1, f2, f3], 0.16).sum * 3.2;
	veil = BPF.ar(PinkNoise.ar(0.025), f2, 0.3) * 1.8;
	sig = LeakDC.ar(formants + veil).tanh;
	Pan2.ar(sig * env * amp, pan);
}).play;

Ndef(\formasAmor)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.28)
};
Ndef(\formasAmor)[11] = \filter -> { |in|
	AllpassC.ar(in, 0.72, 0.003, 0.82)
};
Ndef(\formasAmor).set(\wet10, 0.42, \wet11, 0.12);

Pbindef(\formasAmorSeq,
	\dur, Pwrand([1.2, 1.8, 2.4, 3.2], [0.28, 0.3, 0.24, 0.18], inf),
	\scale, Scale.aeolian,
	\root, 9,
	\octave, 4,
	\degree, Pseq([0, 2, 4, 6, 4, 2, 1, 0], inf),
	\decay, Pwhite(1.4, 3.2, inf),
	\vowel, Pwhite(0.12, 0.88, inf),
	\amp, Pwhite(0.075, 0.135, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\formasAmor).quant = 1;
Ndef(\formasAmor)[1] = \set -> Pbindef(\formasAmorSeq);
)

// R02 APPEND [openrouter:z-ai/glm-5.3-flash] PASS
(
// --- ADD_INSTRUMENT: hipopotamoGelo — invisible hippo gallop over an infinite ice plain ---
// Gallop pulse (asymmetric 3+2), glacial wind, shattering metallic harmonics; lead-grey drone continues beneath
Ndef(\hipopotamoGelo, { |freq=110, amp=0.15, pan=0, t_trig=0, crack=0.5, metal=1.0, decay=0.9|
	var trig, env, hoof, ice, shards, klank, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.006, decay.clip(0.15, 2.5));

	// Heavy muffled hoof impact: sub thud + body
	hoof = SinOsc.ar(freq * 0.5, 0, 0.7) + (SinOsc.ar(freq * 1.01, 0, 0.3));
	hoof = LPF.ar(hoof, 320) * env;

	// Ice plain crackle: filtered noise burst
	ice = BPF.ar(WhiteNoise.ar, (freq * 8 * (1 + crack)).clip(400, 8000), 0.25) * Decay2.ar(trig, 0.001, 0.12) * 0.5;

	// Shattering metallic harmonics: inharmonic ring struck by each gallop
	klank = DynKlank.ar(`[
		[(freq * 5.17), (freq * 7.93), (freq * 11.31), (freq * 14.77)],
		[0.5, 0.35, 0.22, 0.12],
		[0.4, 0.55, 0.8, 1.2]
	], WhiteNoise.ar * env * metal * 0.4);

	shards = HPF.ar(klank, 800) * crack;

	sig = LeakDC.ar(hoof + ice + shards);
	sig = Pan2.ar(sig * amp, pan);
	sig;
}).fadeTime_(3).play;

// Lead-grey drone beneath: céu cor de chumbo (slow, cold, unmoving)
Ndef(\ceuChumbo, { |amp=0.1, pan=0, cutoff=420, drift=0.03|
	var grey, wind, sig;
	grey = Saw.ar([49, 49.3]).sum * 0.4 + (SinOsc.ar(24.5) * 0.3);
	grey = LPF.ar(grey, cutoff * SinOsc.kr(drift).range(0.7, 1.2));
	wind = BPF.ar(PinkNoise.ar(0.3), SinOsc.kr(0.05).range(900, 2400), 0.18) * 0.5;
	sig = LeakDC.ar(grey + wind).tanh * amp;
	Pan2.ar(sig, pan);
}).fadeTime_(6).play;

// Gallop rhythm: da-DUM da-DUM, accelerating hooves on ice
Pbindef(\hipopotamoGeloSeq,
	\dur, Pseq([0.375, 0.25, 0.625, 0.375, 0.25, 0.625], inf),
	\freq, Pseq([110, 110, 98, 110, 110, 110], inf),
	\crack, Pwhite(0.3, 0.9, inf),
	\metal, Pwhite(0.6, 1.4, inf),
	\decay, Pseq([0.7, 0.5, 1.2, 0.7, 0.5, 1.6], inf),
	\amp, Pexprand(0.12, 0.19, inf),
	\pan, Pseq([-0.25, 0.25, -0.15, 0.15], inf),
	\t_trig, 1
);
Ndef(\hipopotamoGelo).quant = 1;
Ndef(\hipopotamoGelo)[1] = \set -> Pbindef(\hipopotamoGeloSeq);

// Cold metallic sheen on the gallop, no reverb wash (ice stays dry and brittle)
Ndef(\hipopotamoGelo)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.6, 0.4, 0.15)
};
Ndef(\hipopotamoGelo).set(\wet10, 0.14);

// Pbindef(\hipopotamoGeloSeq).stop; Ndef(\hipopotamoGelo).fadeTime = 2; Ndef(\hipopotamoGelo).clear(2); // Rollback: remove this instrument
// Ndef(\ceuChumbo).fadeTime = 2; Ndef(\ceuChumbo).clear(2); // Rollback: remove this instrument
)

// R03 DESIGN [openrouter:openai/gpt-6.1-sol] PASS
(
~cc = (
	vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
	vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
	fxMix: 91, fxDecay: 92, dobrao: 1, tension: 71, caxixi: 76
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
		fxMix: 0.25, fxDecay: 2.5, dobrao: 0.25, tension: 0.5, caxixi: 0.35
	);
	~buses = IdentityDictionary.new;
	~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
	~masterBus = Bus.audio(s, 2);
	~synthGroup = Group.new(s);
	~fxGroup = Group.after(~synthGroup);

	// Struck steel wire, bending tension, metallic contact and gourd cavity.
	SynthDef(\zone1Voice, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60,
		pan=0, dobrao=0.25, tension=0.5|
		var env, hit, pitch, contact, wire, cavity, buzz, sig;
		env = EnvGen.kr(Env.adsr(0.001, 0.6, 0.22, 0.35), gate, doneAction: 2);
		hit = EnvGen.ar(Env.perc(0.0005, 0.014));
		contact = Lag.kr(dobrao.clip(0, 1), 0.08);
		pitch = (freq * Lag.kr(tension.linexp(0, 1, 0.97, 1.04), 0.12)
			* (2 ** (contact * 2 / 12))).clip(20, 12000);
		wire = Pluck.ar(
			WhiteNoise.ar(hit * vel), Impulse.kr(0),
			0.06, pitch.reciprocal.clip(0.00008, 0.06),
			3.5 - (contact * 2.5), 0.35 - (contact * 0.25)
		);
		buzz = BPF.ar(
			(wire * (3 + (contact * 22))).clip2(0.4),
			(pitch * 6).clip(40, 18000), 0.22.clip(0.05, 1)
		) * contact;
		cavity = BPF.ar(wire, (420 + (contact * 450)).clip(40, 18000),
			0.18.clip(0.05, 1)) * 2.8;
		sig = (wire * 0.8) + cavity + buzz
			+ (BPF.ar(WhiteNoise.ar(hit), 1800, 0.4) * 0.12);
		sig = HPF.ar(LPF.ar(sig, Lag.kr(lpf, 0.05).clip(40, 18000)),
			Lag.kr(hpf, 0.05).clip(40, 18000));
		Out.ar(out, Pan2.ar(LeakDC.ar(sig).tanh * env * vel * Lag.kr(vol, 0.03), pan.clip(-1, 1)));
	}).add;

	// Caxixi seed grains and woody baqueta: velocity controls the initial shake.
	SynthDef(\zone2Voice, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.3, lpf=4500, hpf=120,
		pan=0, caxixi=0.35|
		var env, strike, grains, seeds, wood, sig, amount;
		env = EnvGen.kr(Env.adsr(0.002, 0.28, 0.12, 0.18), gate, doneAction: 2);
		strike = EnvGen.kr(Env.perc(0.001, 0.24));
		amount = Lag.kr(caxixi.clip(0, 1), 0.05);
		grains = Decay2.ar(Dust.ar(25 + (amount * 260)), 0.0005, 0.008);
		seeds = BPF.ar(WhiteNoise.ar * grains,
			(freq * [8.1, 12.7, 18.2]).clip(40, 18000),
			0.24.clip(0.05, 1)).sum * 2;
		wood = SinOsc.ar(freq * [1, 2.63, 4.17], 0, [0.5, 0.2, 0.08]).sum;
		wood = wood * EnvGen.ar(Env.perc(0.001, 0.13));
		sig = (wood * 0.5) + (seeds * (0.25 + amount) * (strike + 0.18));
		sig = HPF.ar(LPF.ar(sig, Lag.kr(lpf, 0.05).clip(40, 18000)),
			Lag.kr(hpf, 0.05).clip(40, 18000));
		Out.ar(out, Pan2.ar(sig.tanh * env * vel * Lag.kr(vol, 0.03), pan.clip(-1, 1)));
	}).add;

	SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
		var dry, echo, wet, sig, decay;
		dry = In.ar(inBus, 2);
		decay = Lag.kr(fxDecay, 0.1).clip(0.1, 8);
		echo = CombC.ar(dry, 0.5, [0.187, 0.293], decay) * 0.22;
		wet = FreeVerb2.ar(
			dry[0] + echo[0], dry[1] + echo[1], 1,
			decay.linlin(0.1, 8, 0.2, 0.9), 0.58
		);
		sig = XFade2.ar(dry, wet + echo, Lag.kr(fxMix, 0.1).clip(0, 1) * 2 - 1);
		Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
	}).add;
	s.sync;
	~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
		\inBus, ~masterBus.index, \out, 0,
		\fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap
	]);

	~specs = IdentityDictionary.new;
	[\vol1, \vol2, \fxMix, \dobrao, \tension, \caxixi].do { |k|
		~specs[k] = ControlSpec(0, 1);
	};
	[\lpf1, \lpf2].do { |k| ~specs[k] = ControlSpec(40, 18000, \exp); };
	[\hpf1, \hpf2].do { |k| ~specs[k] = ControlSpec(40, 4000, \exp); };
	[\pan1, \pan2].do { |k| ~specs[k] = ControlSpec(-1, 1); };
	[\min1, \max1, \min2, \max2].do { |k| ~specs[k] = ControlSpec(0, 127, \lin, 1); };
	~specs[\fxDecay] = ControlSpec(0.1, 8, \exp);
	~widgets = IdentityDictionary.new;
	~readouts = IdentityDictionary.new;
	~setControl = { |k, value|
		~ccVals[k] = value;
		~buses[k].set(value);
		defer {
			if(~mainWin.notNil and: { ~mainWin.isClosed.not }) {
				if(~widgets[k].notNil) {
					~widgets[k].value_(~specs[k].unmap(value));
					~readouts[k].string_(value.round(0.01).asString);
				};
			};
		};
	};

	~notes = Array.fill(2, { |i| Array.fill(128, { |n| IdentityDictionary.new }) });
	~releaseNote = { |num, chan|
		2.do { |z|
			var node;
			node = ~notes[z][num].removeAt(chan);
			if(node.notNil) { node.set(\gate, 0); };
		};
	};
	MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
		if(vel == 0) {
			~releaseNote.(num, chan);
		} {
			~releaseNote.(num, chan);
			2.do { |z|
				var suffix, lo, hi, args;
				suffix = (z + 1).asString;
				lo = ~ccVals[("min" ++ suffix).asSymbol];
				hi = ~ccVals[("max" ++ suffix).asSymbol];
				if((num >= lo) and: { num <= hi }) {
					args = [\out, ~masterBus.index, \freq, num.midicps, \vel, vel / 127,
						\vol, ~buses[("vol" ++ suffix).asSymbol].asMap,
						\lpf, ~buses[("lpf" ++ suffix).asSymbol].asMap,
						\hpf, ~buses[("hpf" ++ suffix).asSymbol].asMap,
						\pan, ~buses[("pan" ++ suffix).asSymbol].asMap,
						\dobrao, ~buses[\dobrao].asMap,
						\tension, ~buses[\tension].asMap,
						\caxixi, ~buses[\caxixi].asMap];
					~notes[z][num][chan] = Synth.head(~synthGroup,
						[\zone1Voice, \zone2Voice][z], args);
				};
			};
		};
	}, srcID: ~myUid);
	MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
		~releaseNote.(num, chan);
	}, srcID: ~myUid);
	MIDIdef.cc(\designCC, { |val, ccNum|
		~cc.keysValuesDo { |k, number|
			if(number == ccNum) { ~setControl.(k, ~specs[k].map(val / 127)); };
		};
		if((ccNum == 123) or: { ccNum == 120 }) {
			~notes.do { |zone|
				zone.do { |voices|
					voices.values.do { |node| node.set(\gate, 0); };
					voices.clear;
				};
			};
		};
	}, srcID: ~myUid);

	defer {
		var pages, titles, rows, bg, ink, accent;
		bg = Color.fromHexString("#1A1A24");
		ink = Color.fromHexString("#E8DFCB");
		accent = Color.fromHexString("#B9A16A");
		~mainWin = Window("Berimbau | Verga, Dobrão e Caxixi", Rect(100, 100, 620, 450)).front;
		~mainWin.view.background_(bg);
		StaticText(~mainWin, Rect(20, 10, 580, 28))
			.string_("BERIMBAU DE BARRIGA").stringColor_(accent)
			.font_(Font.default.copy.size_(20));
		StaticText(~mainWin, Rect(20, 40, 580, 24))
			.string_("MIDI: " ++ if(~myInDevice.isNil) { "Omni / todas as entradas" } { ~myInDevice.name })
			.stringColor_(ink);
		titles = ["Verga / Arame", "Caxixi / Madeira", "Espaço / FX"];
		rows = [
			[\vol1, \lpf1, \hpf1, \pan1, \min1, \max1, \dobrao, \tension],
			[\vol2, \lpf2, \hpf2, \pan2, \min2, \max2, \caxixi],
			[\fxMix, \fxDecay]
		];
		pages = Array.fill(3, { |i|
			CompositeView(~mainWin, Rect(15, 110, 590, 290)).background_(bg).visible_(i == 0)
		});
		titles.do { |title, i|
			Button(~mainWin, Rect(20 + (i * 195), 74, 185, 26))
				.states_([[title, ink, Color.fromHexString("#36323C")]])
				.action_({ |button|
					pages.do { |page, j| page.visible_(i == j); };
				});
		};
		rows.do { |keys, pageIdx|
			keys.do { |k, row|
				var y, label;
				y = row * 34;
				label = k.asString;
				if(~cc[k].notNil) { label = label ++ "  CC" ++ ~cc[k]; };
				StaticText(pages[pageIdx], Rect(5, y, 145, 26))
					.string_(label).stringColor_(ink);
				~widgets[k] = Slider(pages[pageIdx], Rect(150, y + 3, 340, 22))
					.value_(~specs[k].unmap(~ccVals[k]))
					.action_({ |slider| ~setControl.(k, ~specs[k].map(slider.value)); });
				~readouts[k] = StaticText(pages[pageIdx], Rect(500, y, 80, 26))
					.string_(~ccVals[k].round(0.01).asString).stringColor_(accent);
			};
		};
		StaticText(~mainWin, Rect(20, 411, 580, 24))
			.string_("Zonas sobrepostas • CC1: dobrão deslizante • CC71: tensão • CC76: sementes")
			.stringColor_(ink);
	};
});
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

// R04 COMPOSE [openrouter:google/gemini-3.8-flash] FIXED
(
var busInit;

if(~corticoBus.isNil or: { ~corticoBus.index.isNil }) {
	~corticoBus = Bus.audio(s, 2);
};

// 1. SynthDef: Bater ritmado de roupas ensaboadas nas pedras
SynthDef(\corticoRoupaBatida, { |out=0, freq=110, amp=0.18, pan=0, wetness=0.6, decay=0.32|
	var env, slap, stone, waterFoam, sig;
	env = EnvGen.ar(Env.perc(0.003, decay, 1, -6), doneAction: 2);
	// Slap: impacto úmido e cavo da trouxa de pano
	slap = SinOsc.ar(XLine.ar(freq * 1.8, freq * 0.7, 0.04)) * EnvGen.ar(Env.perc(0.001, 0.07));
	// Ressonância da pedra do tanque sob o tecido
	stone = BPF.ar(WhiteNoise.ar, freq * 2.2, 0.28) * 2.5;
	// Espuma e respingos d'água saboada
	waterFoam = HPF.ar(PinkNoise.ar, 1800) * EnvGen.ar(Env.perc(0.008, decay * 0.85)) * (wetness * 2.0);
	sig = (slap + (stone * 0.4) + (waterFoam * 0.35)).tanh;
	sig = LPF.ar(sig, 4500);
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// 2. SynthDef: Marrões de aço contra o granito vivo da pedreira
SynthDef(\corticoMarraoAco, { |out=0, freq=3200, amp=0.12, pan=0.4, ring=0.45|
	var env, strike, modal, sig;
	env = EnvGen.ar(Env.perc(0.0008, ring, 1, -7), doneAction: 2);
	strike = Decay2.ar(Impulse.ar(0), 0.0005, 0.01) * WhiteNoise.ar * 0.8;
	modal = DynKlank.ar(
		Ref([
			[freq, freq * 1.58, freq * 2.76, freq * 3.42],
			[1.0, 0.65, 0.38, 0.2],
			[ring, ring * 0.75, ring * 0.5, ring * 0.25]
		]),
		strike
	);
	sig = LeakDC.ar(modal * 0.35);
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// 3. SynthDef: Estrondo surdo de dinamite na pedreira vizinha
SynthDef(\corticoDinamite, { |out=0, amp=0.32, pan=(0 - 0.35), subBoom=46, rumbleDecay=3.2|
	var env, sub, blast, ground, sig;
	env = EnvGen.ar(Env.perc(0.015, rumbleDecay, 1, -4), doneAction: 2);
	sub = SinOsc.ar(XLine.ar(subBoom * 2.4, subBoom * 0.65, 0.4)) * 0.75;
	blast = BPF.ar(BrownNoise.ar, XLine.ar(480, 85, 0.35), 0.55) * 4.2;
	ground = LPF.ar(PinkNoise.ar, 120) * 2.4;
	sig = ((sub + blast + ground) * 1.5).distort;
	sig = LeakDC.ar(sig);
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// Textura contínua 1: Bicas d'água jorrando e borbulhando nos tanques de pedra
Ndef(\corticoBicas, { |amp=0, flowCutoff=1400, gushRate=0.18, pan=0|
	var water, stream, bubbles, left, right;
	stream = PinkNoise.ar(0.3) + BrownNoise.ar(0.2);
	stream = BPF.ar(stream, SinOsc.kr(gushRate).range(600, flowCutoff), 0.45) * 2.4;
	bubbles = Dust.ar(18) * Decay2.ar(Dust.ar(22), 0.002, 0.04) * SinOsc.ar(LFNoise1.kr(12).range(700, 2400));
	water = stream + (bubbles * 0.45);
	left = DelayC.ar(water, 0.05, SinOsc.kr(0.09).range(0.005, 0.025));
	right = DelayC.ar(water, 0.05, SinOsc.kr(0.13).range(0.005, 0.025));
	[left, right] * amp;
});

// Textura contínua 2: Rumor quente, vozes, risadas e pregões da manhã carioca
Ndef(\corticoRumor, { |amp=0, form1=520, form2=1680, panSpread=0.5|
	var noiseBase, v1, v2, v3, speechMurmur, sig;
	noiseBase = PinkNoise.ar(0.25) * LFNoise2.kr(1.6).range(0.6, 1.4);
	v1 = BPF.ar(noiseBase, form1 * LFNoise1.kr(0.7).range(0.85, 1.2), 0.14) * 3.8;
	v2 = BPF.ar(noiseBase, form2 * LFNoise1.kr(0.9).range(0.9, 1.15), 0.16) * 3.0;
	v3 = BPF.ar(noiseBase, 2800 * LFNoise2.kr(1.2).range(0.8, 1.25), 0.2) * 1.8;
	speechMurmur = LeakDC.ar(v1 + v2 + v3);
	sig = Pan2.ar(speechMurmur, panSpread * (0 - 0.6)) + Pan2.ar(speechMurmur, panSpread * 0.6);
	sig * amp;
});

// Submix estéreo com reverberação e limitador protetor
Ndef(\pieceMix_Cortico, {
	var dryBus, bicas, rumor, sig, rev;
	dryBus = In.ar(~corticoBus, 2);
	bicas = Ndef.ar(\corticoBicas, 2);
	rumor = Ndef.ar(\corticoRumor, 2);
	sig = dryBus + bicas + rumor;
	rev = FreeVerb2.ar(sig[0], sig[1], 0.26, 0.75, 0.35);
	Limiter.ar(LeakDC.ar(rev), 0.85);
}).play;

// Sequências musicais (Pbindefs)
Pbindef(\corticoRoupaSeq,
	\instrument, \corticoRoupaBatida,
	\out, ~corticoBus,
	\dur, Pseq([0.38, 0.38, 0.76, 0.38, 0.38, 0.38, 0.76], inf),
	\freq, Pseq([95, 110, 82, 105, 112, 98, 88], inf),
	\wetness, Pwhite(0.4, 0.85, inf),
	\decay, Pwhite(0.22, 0.42, inf),
	\amp, Pseq([0.15, 0.12, 0.2, 0.14, 0.13, 0.16, 0.22], inf),
	\pan, Pwhite(-0.55, 0.15, inf)
);

Pbindef(\corticoMarraoSeq,
	\instrument, \corticoMarraoAco,
	\out, ~corticoBus,
	\dur, Pseq([0.45, 0.9, 0.45, 0.45, 1.35, 0.9], inf),
	\freq, Pseq([2850, 3420, 3100, 3780, 2920, 3600], inf),
	\ring, Pwhite(0.35, 0.75, inf),
	\amp, Pwhite(0.06, 0.12, inf),
	\pan, Pwhite(0.35, 0.85, inf)
);

// Arco formal autônomo em 3 seções (~28s)
Tdef(\pieceScore_Cortico, {
	s.sync;

	// === Seção 1: O Amanhecer no Cortiço (Bicas d'água e bater de roupas) ===
	Ndef(\corticoBicas).fadeTime = 3.0;
	Ndef(\corticoBicas).xset(\amp, 0.18, \flowCutoff, 1500, \gushRate, 0.2);
	Pbindef(\corticoRoupaSeq).play;
	7.5.wait;

	// === Seção 2: A Pedreira Desperta (Marrões e Detonação de Dinamite) ===
	Pbindef(\corticoMarraoSeq).play;
	2.0.wait;

	// Detonação primária na pedreira vizinha
	Synth(\corticoDinamite, [\out, ~corticoBus, \amp, 0.36, \subBoom, 44, \rumbleDecay, 3.6, \pan, -0.4]);
	Ndef(\corticoBicas).xset(\amp, 0.14, \flowCutoff, 1100);
	4.5.wait;

	// Segunda detonação mais afastada
	Synth(\corticoDinamite, [\out, ~corticoBus, \amp, 0.26, \subBoom, 48, \rumbleDecay, 2.8, \pan, -0.2]);
	2.5.wait;

	// === Seção 3: Rumor Quente da Manhã Carioca Dispersando ===
	Ndef(\corticoRumor).fadeTime = 3.5;
	Ndef(\corticoRumor).xset(\amp, 0.16, \form1, 560, \form2, 1780);
	Pbindef(\corticoRoupaSeq).set(\dur, Pseq([0.5, 0.5, 1.0], inf), \amp, 0.1);
	Pbindef(\corticoMarraoSeq).set(\amp, 0.04);
	5.5.wait;

	// Fade out e limpeza estrita dos componentes criados nesta peça
	Pbindef(\corticoRoupaSeq).stop;
	Pbindef(\corticoMarraoSeq).stop;
	Ndef(\corticoBicas).fadeTime = 4.0;
	Ndef(\corticoRumor).fadeTime = 4.0;
	Ndef(\corticoBicas).clear(4.0);
	Ndef(\corticoRumor).clear(4.0);
	Ndef(\pieceMix_Cortico).fadeTime = 5.0;
	Ndef(\pieceMix_Cortico).clear(5.0);
	5.5.wait;

	Tdef(\pieceScore_Cortico).stop;
}).play;
)

// R05 APPEND [openrouter:z-ai/glm-5.3-flash] PASS
(
// --- ADD_INSTRUMENT: Ismália (Voz Velada Lunar + Subgrave Abissal) ---
// A voz sobe ao céu (glissando ascendente velado por formantes)
// enquanto o subgrave desce ao mar (plungée exp para o abismo)

Ndef(\vozIsmalia, { |freq=330, amp=0.13, pan=0, t_trig=0, rise=2.2, vowel=1.0, veil=0.55, decay=3.2|
	var trig, env, glide, osc, f1, f2, formants, sig;

	trig = K2A.ar(t_trig);
	env = EnvGen.ar(Env.perc(0.6, decay, 1, -2), trig, doneAction: 0);

	// Ascensão ao céu: varredura exponencial para cima a cada disparo
	glide = EnvGen.ar(Env([1, 2.1, 1.6], [rise.clip(0.5, 6), (decay * 0.5).clip(0.5, 6)], \exp), trig, doneAction: 0);

	// Voz velada: senos suaves com leve realimentação respirada
	osc = SinOsc.ar(freq * glide)
		+ (SinOsc.ar(freq * glide * 1.5, 0, 0.3))
		+ (SinOscFB.ar(freq * glide * 0.5, 0.22) * 0.2);

	// Formantes lunares filtram o canto (o véu)
	f1 = (freq * vowel.clip(0.6, 3.0) * 2.2).clip(280, 2400);
	f2 = (f1 * 2.4).clip(700, 6000);
	formants = (BPF.ar(osc, f1, 0.16) * 3.5) + (BPF.ar(osc, f2, 0.2) * 2.2);

	// Quanto maior o véu, mais abafada e etérea a voz
	sig = ((osc * 0.25) * (1 - veil)) + (formants * veil * 0.5);
	sig = LPF.ar(sig, (freq * glide * 4).clip(400, 8000));
	Pan2.ar(sig * env * amp, pan);
}).fadeTime_(4).play;

Pbindef(\vozIsmaliaSeq,
	\dur, Pseq([3, 2, 4.5, 2, 5.5, 3.5], inf),
	\scale, Scale.minor,
	\root, 9, // Lá menor — o desvario noturno
	\octave, 5,
	\degree, Pseq([0, 4, 7, 5, 9, 7, 4, 2], inf), // escalando a torre
	\rise, Pseq([1.8, 2.4, 3.2, 2.0, 4.0, 2.6], inf),
	\vowel, Pseq([0.9, 1.4, 2.1, 1.1, 2.4, 1.6], inf),
	\veil, Pseq([0.45, 0.6, 0.75, 0.5, 0.8, 0.65], inf),
	\decay, Pseq([3.0, 3.4, 4.2, 3.2, 4.8, 3.6], inf),
	\amp, Pexprand(0.1, 0.16, inf),
	\pan, Pseq([-0.3, 0.25, 0.35, -0.2, 0.1, -0.35], inf),
	\t_trig, 1
);
Ndef(\vozIsmalia)[1] = \set -> Pbindef(\vozIsmaliaSeq);

Ndef(\vozIsmalia)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.88, 0.3)
};
Ndef(\vozIsmalia).set(\wet10, 0.5);

// O subgrave aquático puxa para o abismo do mar
Ndef(\abismoLua, { |freq=44, amp=0.2, pan=0, t_trig=0, sink=4.5, wobble=0.13, decay=5.5|
	var trig, env, plunge, sub, wash, sig;

	trig = K2A.ar(t_trig);
	env = EnvGen.ar(Env.perc(1.2, decay, 1, -1), trig, doneAction: 0);

	// Descida ao mar: mergulho exponencial para as profundezas
	plunge = EnvGen.ar(Env([1, 0.58], [sink.clip(1, 8)], \exp), trig, doneAction: 0);

	sub = SinOsc.ar(freq * plunge) + (SinOsc.ar(freq * plunge * 1.5, 0, 0.4));

	// Água escura: lavagem grave pulsando devagar
	wash = LPF.ar(PinkNoise.ar(0.1), 220) * SinOsc.kr(wobble).range(0.3, 1.0);

	sig = LeakDC.ar((sub * 0.7) + wash);
	Pan2.ar(sig * env * amp, pan);
}).fadeTime_(5).play;

Pbindef(\abismoLuaSeq,
	\dur, Pseq([7, 5, 9, 6.5], inf),
	\freq, Pseq([44, 41, 46, 38], inf),
	\sink, Pseq([4.5, 5.5, 6.5, 4.0], inf),
	\decay, Pseq([5.5, 6.5, 7.5, 5.0], inf),
	\wobble, Pseq([0.13, 0.09, 0.17, 0.11], inf),
	\amp, Pseq([0.2, 0.22, 0.18, 0.24], inf),
	\pan, 0,
	\t_trig, 1
);
Ndef(\abismoLua)[1] = \set -> Pbindef(\abismoLuaSeq);

// Pbindef(\vozIsmaliaSeq).stop; Ndef(\vozIsmalia).fadeTime = 2; Ndef(\vozIsmalia).clear(2); // Rollback: remove this instrument
// Pbindef(\abismoLuaSeq).stop; Ndef(\abismoLua).fadeTime = 2; Ndef(\abismoLua).clear(2); // Rollback: remove this instrument
)

// R06 GENERATE [openrouter:minimax/minimax-m3.1-flash] PASS
(
// Pantanal: horizonte incandescente e reflexo imóvel no corixo
Ndef(\pantanalHorizonte).fadeTime = 5;
Ndef(\pantanalHorizonte, { |amp=0.1, cutoff=620, tide=0.035, shimmer=0.45, pan=0.0|
	var sun, water, ripple, left, right, sig;
	sun = SinOsc.kr(tide).range(0.65, 1.0);
	water = PinkNoise.ar(0.22) + (BrownNoise.ar(0.10));
	water = LPF.ar(water, cutoff * SinOsc.kr(0.021).range(0.75, 1.25));
	ripple = SinOsc.ar([92, 92.7], 0, 0.06) + (BPF.ar(water, 310, 0.32) * 1.6);
	left = water + ripple[0];
	right = DelayC.ar(water, 0.11, SinOsc.kr(0.08).range(0.012, 0.045)) + ripple[1];
	sig = [left, right] * sun * amp;
	sig = sig + (BPF.ar(water, 2100, 0.18) * shimmer * sun);
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) };
}).play;

Ndef(\pantanalHorizonte)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.86, 0.30);
};
Ndef(\pantanalHorizonte).set(\wet10, 0.26);

// Araras-azuis: asas cruzando o céu crepuscular em nuvens granulares
Ndef(\pantanalAraras).fadeTime = 4;
Ndef(\pantanalAraras, { |amp=0.12, freq=680, pan=0.0, t_trig=1, decay=0.55, wingRate=7.0, grain=0.035|
	var trig, env, flutter, noise, sig, panSig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.012, decay.clip(0.15, 2.0));
	flutter = LFPulse.kr(wingRate, 0.48).range(0.25, 1.0);
	noise = PinkNoise.ar(0.34) + (WhiteNoise.ar(0.10));
	noise = BPF.ar(noise, freq, 0.42) * flutter;
	noise = noise + (BPF.ar(noise, freq * 2.1, 0.28) * 0.35);
	sig = noise * env * amp;
	sig = sig + (GrainSin.ar(2, grain, freq * 0.5, LFNoise1.kr(0.4).bipolar(0.5)) * env * 0.12);
	panSig = Pan2.ar(sig, pan);
	panSig;
}).play;

Ndef(\pantanalAraras)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.85, 0.72, 0.24);
};
Ndef(\pantanalAraras)[11] = \filter -> { |in|
	CombC.ar(in, 0.76, [0.23, 0.37, 0.51], 2.2);
};
Ndef(\pantanalAraras).set(\wet10, 0.22, \wet11, 0.14);

Pbindef(\pantanalHorizonteSeq,
	\dur, Pseq([6.0, 8.0, 7.0, 9.0], inf),
	\amp, Pseq([0.095, 0.11, 0.085, 0.10], inf),
	\cutoff, Pseq([560, 720, 610, 680], inf),
	\tide, Pseq([0.028, 0.041, 0.033, 0.037], inf),
	\shimmer, Pwhite(0.35, 0.60, inf),
	\pan, Pseq([-0.08, 0.08, -0.04, 0.04], inf)
);
Ndef(\pantanalHorizonte)[1] = \set -> Pbindef(\pantanalHorizonteSeq);

Pbindef(\pantanalArarasSeq,
	\dur, Pseq([0.18, 0.14, 0.22, 0.16, 0.20, 0.13, 0.18, 0.15], inf),
	\freq, Pseq([620, 760, 680, 840, 710, 590, 730, 660], inf),
	\amp, Pwhite(0.08, 0.15, inf),
	\pan, Pseq([-0.7, -0.35, 0.05, 0.42, 0.72, 0.28, -0.18, -0.55], inf),
	\decay, Pwhite(0.35, 0.75, inf),
	\wingRate, Pwhite(5.0, 9.0, inf),
	\grain, Pwhite(0.025, 0.055, inf),
	\t_trig, 1
);
Ndef(\pantanalAraras)[1] = \set -> Pbindef(\pantanalArarasSeq);

Ndef(\pantanalHorizonte).quant = 2;
Ndef(\pantanalAraras).quant = 1;
)

// R07 DESIGN [openrouter:openai/gpt-6.1-sol] PASS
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
var cc, vals, buses, masterBus, voiceGroup, fxGroup, masterFx;
var notes, device, uid, specs, sliders, setParam, releaseNote;
var win, pages, status;

cc = (
	vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
	vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
	fxMix: 91, fxDecay: 92,
	fold: 71, vactrol: 73, orbitRate: 76, orbitDepth: 77
);
vals = (
	vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0,
	min1: 24, max1: 84,
	vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0,
	min2: 36, max2: 96,
	fxMix: 0.25, fxDecay: 2.5,
	fold: 2.8, vactrol: 0.65, orbitRate: 0.23, orbitDepth: 0.35
);
specs = (
	vol1: ControlSpec(0, 0.8), vol2: ControlSpec(0, 0.8),
	lpf1: ControlSpec(40, 18000, \exp), lpf2: ControlSpec(40, 18000, \exp),
	hpf1: ControlSpec(40, 18000, \exp), hpf2: ControlSpec(40, 18000, \exp),
	pan1: ControlSpec(-1, 1), pan2: ControlSpec(-1, 1),
	min1: ControlSpec(0, 127, \lin, 1), max1: ControlSpec(0, 127, \lin, 1),
	min2: ControlSpec(0, 127, \lin, 1), max2: ControlSpec(0, 127, \lin, 1),
	fxMix: ControlSpec(0, 1), fxDecay: ControlSpec(0.2, 8, \exp),
	fold: ControlSpec(1, 8, \exp), vactrol: ControlSpec(0.06, 3, \exp),
	orbitRate: ControlSpec(0.02, 8, \exp), orbitDepth: ControlSpec(0, 1)
);
sliders = IdentityDictionary.new;

// Prefer hardware; honor the session's explicit MIDI selection.
MIDIClient.init;
device = nil;
uid = nil;
if(~scPreferredMidiOmni == true) {
	MIDIIn.connectAll;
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
			var label;
			label = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
			label.contains("loopmidi").not
			and: { label.contains("microsoft").not }
			and: { label.contains("wavetable").not }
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
	};
};

s.waitForBoot({
	buses = IdentityDictionary.new;
	vals.keysValuesDo { |key, value|
		buses[key] = Bus.control(s, 1).set(value);
	};
	masterBus = Bus.audio(s, 2);
	voiceGroup = Group.new(s);
	fxGroup = Group.after(voiceGroup);
	// Each zone stores independent notes for all sixteen MIDI channels.
	notes = Array.fill(2, { |i| Array.newClear(2048) });

	SynthDef(\westPhosphorFold, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.35,
		lpf=3500, hpf=60, pan=0, fold=2.8, vactrol=0.65,
		orbitRate=0.23, orbitDepth=0.35|
		var env, strike, orbit, mod, source, folded, cutoff, sig;
		env = EnvGen.kr(Env.adsr(0.006, 0.3, 0.55, 0.5), gate, doneAction: 2);
		strike = EnvGen.kr(Env.perc(0.003, vactrol.clip(0.06, 3)));
		orbit = SinOsc.kr(orbitRate.clip(0.02, 8), 0).range(0, 1);
		mod = SinOsc.ar((freq * 1.501).clip(15, 18000),
			SinOsc.kr(orbitRate * 0.73) * orbitDepth * 2);
		source = SinOsc.ar(
			(freq + (mod * freq * orbitDepth * (0.15 + strike))).clip(15, 18000)
		) + (LFTri.ar(freq * 0.5) * 0.2);
		folded = Fold.ar(
			source * Lag.kr(fold, 0.04) * (0.6 + (strike * vel) + (orbit * orbitDepth)),
			-1, 1
		);
		cutoff = (Lag.kr(lpf, 0.04) * (0.16 + (strike * 1.5))).clip(40, 18000);
		sig = RLPF.ar(folded, cutoff, 0.65.clip(0.05, 1.0));
		sig = HPF.ar(sig, Lag.kr(hpf, 0.04).clip(40, 18000));
		sig = sig * (0.2 + (strike * 0.8));
		Out.ar(out, Pan2.ar(sig, Lag.kr(pan, 0.04).clip(-1, 1),
			env * vel * Lag.kr(vol, 0.04) * 0.25));
	}).add;

	SynthDef(\westPhosphorOrbit, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.30,
		lpf=4500, hpf=120, pan=0, fold=2.8, vactrol=0.65,
		orbitRate=0.23, orbitDepth=0.35|
		var env, strike, phase, x, y, sig, cutoff, position;
		env = EnvGen.kr(Env.adsr(0.015, 0.6, 0.35, 1.3), gate, doneAction: 2);
		strike = EnvGen.kr(Env.perc(0.002, (vactrol * 1.7).clip(0.06, 5)));
		phase = SinOsc.kr(orbitRate.clip(0.02, 8)) * 3.14159;
		x = SinOsc.ar(freq, phase * orbitDepth);
		y = SinOsc.ar((freq * 2.003).clip(15, 18000),
			x * (0.4 + (orbitDepth * 5)) + phase);
		sig = Fold.ar((x + (y * 0.65)) * Lag.kr(fold, 0.05) * 0.65, -1, 1);
		sig = sig + (SinOsc.ar((freq * 3.01).clip(15, 18000)) * strike * 0.12);
		cutoff = (Lag.kr(lpf, 0.05) * (0.25 + strike)).clip(40, 18000);
		sig = RLPF.ar(sig, cutoff, 0.7.clip(0.05, 1.0));
		sig = HPF.ar(sig, Lag.kr(hpf, 0.05).clip(40, 18000));
		position = (Lag.kr(pan, 0.05)
			+ (SinOsc.kr(orbitRate * 0.5, 1.5708) * orbitDepth * 0.4)).clip(-1, 1);
		Out.ar(out, Pan2.ar(sig, position,
			env * (0.25 + (strike * 0.75)) * vel * Lag.kr(vol, 0.05) * 0.22));
	}).add;

	SynthDef(\westPhosphorMaster, {
		|inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
		var dry, echoes, wet, sig, decay, mix;
		dry = In.ar(inBus, 2);
		decay = Lag.kr(fxDecay, 0.15).clip(0.2, 8);
		mix = Lag.kr(fxMix, 0.1).clip(0, 1);
		echoes = CombC.ar(dry, 0.5, [0.239, 0.317], decay);
		wet = FreeVerb2.ar(
			dry[0] + (echoes[1] * 0.3),
			dry[1] + (echoes[0] * 0.3),
			1, decay.linlin(0.2, 8, 0.25, 0.92), 0.45
		);
		sig = (dry * (1 - mix)) + ((wet + (echoes * 0.3)) * mix);
		Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
	}).add;

	s.sync;
	masterFx = Synth.tail(fxGroup, \westPhosphorMaster, [
		\inBus, masterBus.index, \out, 0,
		\fxMix, buses[\fxMix].asMap, \fxDecay, buses[\fxDecay].asMap
	]);

	setParam = { |key, value|
		var clean;
		clean = specs[key].constrain(value);
		vals[key] = clean;
		buses[key].set(clean);
		{
			var widgets;
			widgets = sliders[key];
			if(widgets.notNil) {
				widgets[0].value_(specs[key].unmap(clean));
				widgets[1].string_(clean.round(0.01).asString);
			};
		}.defer;
	};
	releaseNote = { |num, chan|
		var index;
		index = (chan * 128) + num;
		2.do { |zone|
			if(notes[zone][index].notNil) {
				notes[zone][index].set(\gate, 0);
				notes[zone][index] = nil;
			};
		};
	};

	// Unique names leave the pre-existing design and composition untouched.
	MIDIdef.noteOn(\westPhosphorOn, { |vel, num, chan, src|
		var index;
		index = (chan * 128) + num;
		releaseNote.value(num, chan);
		if(vel > 0) {
			2.do { |zone|
				var suffix, low, high, defName;
				suffix = (zone + 1).asString;
				low = vals[("min" ++ suffix).asSymbol];
				high = vals[("max" ++ suffix).asSymbol];
				defName = [\westPhosphorFold, \westPhosphorOrbit][zone];
				if((num >= low) and: { num <= high }) {
					notes[zone][index] = Synth.head(voiceGroup, defName, [
						\out, masterBus.index, \freq, num.midicps, \vel, vel / 127,
						\vol, buses[("vol" ++ suffix).asSymbol].asMap,
						\lpf, buses[("lpf" ++ suffix).asSymbol].asMap,
						\hpf, buses[("hpf" ++ suffix).asSymbol].asMap,
						\pan, buses[("pan" ++ suffix).asSymbol].asMap,
						\fold, buses[\fold].asMap, \vactrol, buses[\vactrol].asMap,
						\orbitRate, buses[\orbitRate].asMap,
						\orbitDepth, buses[\orbitDepth].asMap
					]);
				};
			};
		};
	}, srcID: uid);

	MIDIdef.noteOff(\westPhosphorOff, { |vel, num, chan, src|
		releaseNote.value(num, chan);
	}, srcID: uid);

	MIDIdef.cc(\westPhosphorCC, { |val, ccNum, chan, src|
		cc.keysValuesDo { |key, number|
			if(ccNum == number) {
				setParam.value(key, specs[key].map(val / 127));
			};
		};
		if((ccNum == 123) or: { ccNum == 120 }) {
			128.do { |num| releaseNote.value(num, chan) };
		};
	}, srcID: uid);

	~westPhosphor = (
		buses: buses, values: vals, notes: notes, masterBus: masterBus,
		voiceGroup: voiceGroup, fxGroup: fxGroup, masterFx: masterFx
	);

	{
		var background, ink, accent, makeRow, pageData;
		background = Color.fromHexString("#1A1A24");
		ink = Color.fromHexString("#DDDDDF");
		accent = Color.fromHexString("#75FF9A");
		win = Window("FOSFORO / West Coast — MIDI", Rect(100, 100, 620, 440)).front;
		win.view.background_(background);
		StaticText(win, Rect(20, 12, 580, 25))
			.string_("F O S F O R O   /   FOLD • VACTROL • LISSAJOUS")
			.stringColor_(accent);
		status = StaticText(win, Rect(20, 39, 580, 20))
			.string_("MIDI: " ++ if(uid.isNil) { "Omni / fallback" } {
				device.device ++ " / " ++ device.name
			})
			.stringColor_(ink);
		pages = Array.fill(3, { |i|
			CompositeView(win, Rect(12, 102, 596, 292)).background_(background).visible_(i == 0)
		});
		["01 / FOLD", "02 / ORBIT", "03 / PATCH + FX"].do { |title, i|
			Button(win, Rect(20 + (i * 195), 69, 187, 25))
				.states_([[title, ink, Color.fromHexString("#30303D")]])
				.action_({ |button|
					pages.do { |page, j| page.visible_(i == j) };
				});
		};
		makeRow = { |page, key, label, row|
			var y, slider, readout, ccLabel;
			y = 8 + (row * 34);
			ccLabel = if(cc[key].notNil) { "  CC " ++ cc[key] } { "" };
			StaticText(page, Rect(8, y, 190, 24))
				.string_(label ++ ccLabel).stringColor_(ink);
			slider = Slider(page, Rect(204, y + 2, 284, 20))
				.value_(specs[key].unmap(vals[key]))
				.action_({ |view| setParam.value(key, specs[key].map(view.value)) });
			readout = StaticText(page, Rect(500, y, 84, 24))
				.string_(vals[key].round(0.01).asString).stringColor_(accent);
			sliders[key] = [slider, readout];
		};
		pageData = [
			[
				[\vol1, "Level"], [\lpf1, "Low-pass Hz"], [\hpf1, "High-pass Hz"],
				[\pan1, "Pan"], [\min1, "Lowest MIDI note"], [\max1, "Highest MIDI note"]
			],
			[
				[\vol2, "Level"], [\lpf2, "Low-pass Hz"], [\hpf2, "High-pass Hz"],
				[\pan2, "Pan"], [\min2, "Lowest MIDI note"], [\max2, "Highest MIDI note"]
			],
			[
				[\fold, "Wavefold drive"], [\vactrol, "Vactrol decay / s"],
				[\orbitRate, "Lissajous rate / Hz"], [\orbitDepth, "Phase / FM depth"],
				[\fxMix, "Space mix"], [\fxDecay, "Echo decay / s"]
			]
		];
		pageData.do { |rows, pageIndex|
			rows.do { |entry, row|
				makeRow.value(pages[pageIndex], entry[0], entry[1], row);
			};
			StaticText(pages[pageIndex], Rect(8, 232, 575, 44))
				.string_([
					"Sine core → folding diodes → vactrol low-pass gate.\nOverlapping note ranges layer both circuits.",
					"Rotating 1:2 phase trajectories, folded into evolving partials.\nVelocity excites the optical gate; note-off releases it.",
					"Shared patch controls affect both circuits in real time.\nCC 120 / 123 releases notes on its MIDI channel."
				][pageIndex]).stringColor_(accent);
		};
		Button(win, Rect(20, 401, 150, 25))
			.states_([["Release this patch", ink, Color.fromHexString("#383845")]])
			.action_({ |button|
				16.do { |chan|
					128.do { |num| releaseNote.value(num, chan) };
				};
			});
		StaticText(win, Rect(185, 400, 420, 27))
			.string_("No sequencer • play MIDI • existing layers preserved")
			.stringColor_(ink);
		~westPhosphor[\window] = win;
	}.defer;
});
}.value;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

// R08 APPEND [openrouter:z-ai/glm-5.3-flash] PASS
(
// --- ADD_INSTRUMENT: Sítio do Sossego — violão caipira dedilhado, grilos e sapos-martelo ---

// 1. Violão caipira: cordas de nylon dedilhadas tortas, ressonância de taipa
Ndef(\sitioViolao, { |freq=220, amp=0.2, pan=0, t_trig=0, decay=1.6, bright=0.5, woodCut=1600|
	var trig, env, pluck, body, taipa, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.003, decay.clip(0.3, 4.0));
	// Corda pinçada: Karplus-like com pulsos curtos e corpo ressonante
	pluck = Latch.ar(WhiteNoise.ar, trig) * 0.6;
	pluck = pluck + (Saw.ar(freq * [1, 2.003, 3.01]).sum * 0.22);
	body = (pluck * SinOsc.ar(freq * 0.5, 0, 0.3)) + pluck;
	body = RLPF.ar(body, (woodCut * (1 + bright)).clip(300, 8000), 0.35);
	// Parede de taipa: absorção abafada e ressonância grave da sala
	taipa = LPF.ar(body, 1400) + (SinOsc.ar(freq * 0.5) * env * 0.18);
	sig = LeakDC.ar(taipa * 2.0).tanh;
	sig = Pan2.ar(sig * env * amp, pan);
	sig;
}).play;

Ndef(\sitioViolao)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.72, 0.68, 0.3)
};
Ndef(\sitioViolao).set(\wet10, 0.28);

Pbindef(\sitioViolaoSeq,
	// Dedilhado torto: compasso assimétrico de violão caipira
	\dur, Pseq([0.5, 0.25, 0.25, 0.75, 0.25, 0.5, 1.0], inf),
	\scale, Scale.major,
	\root, 7, // G maior aberto, cordas soltas do violão
	\octave, Pwrand([3, 4], [0.3, 0.7], inf),
	\degree, Pseq([0, 4, 2, 5, 3, 0, 4, 7, 2, 5], inf),
	\decay, Pseq([1.6, 1.2, 1.2, 2.2, 1.1, 1.5, 2.8], inf),
	\bright, Pwhite(0.3, 0.75, inf),
	\woodCut, Pseq([1600, 1400, 1750, 1200, 1600, 1900, 1100], inf),
	\amp, Pseq([0.3, 0.18, 0.16, 0.26, 0.17, 0.22, 0.31], inf),
	\pan, Pseq([-0.3, 0.2, 0.1, -0.15, 0.25, 0.0, -0.2], inf),
	\t_trig, 1
);
Ndef(\sitioViolao)[1] = \set -> Pbindef(\sitioViolaoSeq);

// 2. Grilos: stridulation aguda e contínua, polirrítmica
Ndef(\sitioGrilos, { |freq=4200, amp=0.07, pan=0, t_trig=0, chirpRate=18, ringDecay=0.4|
	var trig, env, chirp, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.001, ringDecay.clip(0.05, 1.2));
	chirp = SinOsc.ar(freq + (SinOsc.kr(6.3).range(0, 220)));
	chirp = BPF.ar(chirp, freq.clip(2500, 6500), 0.4);
	sig = LeakDC.ar(chirp * env * amp);
	Pan2.ar(sig, pan);
}).play;

Ndef(\sitioGrilos)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.9, 0.8, 0.2)
};
Ndef(\sitioGrilos).set(\wet10, 0.4);

Pbindef(\sitioGrilosSeq,
	\dur, Pseq([0.11, 0.11, 0.11, 0.33, 0.11, 0.11, 0.55, 0.11], inf),
	\freq, Pexprand(3900, 4800, inf),
	\chirpRate, Pwhite(14, 22, inf),
	\ringDecay, Pwhite(0.15, 0.5, inf),
	\amp, Pwhite(0.04, 0.08, inf),
	\pan, Pwhite(-0.9, -0.2, inf), // Grilos dominam o lado esquerdo, lá fora
	\t_trig, 1
);
Ndef(\sitioGrilos)[1] = \set -> Pbindef(\sitioGrilosSeq);

// 3. Sapos-martelo: coaxos percussivos de madeira, graves e polirrítmicos
Ndef(\sitioSapos, { |freq=180, amp=0.18, pan=0, t_trig=0, knock=0.7, croakCut=900|
	var trig, env, croak, knockTone, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.006, 0.28);
	croak = SinOscFB.ar(freq, 1.4) + (Pulse.ar(freq * 0.5, 0.3) * 0.4);
	croak = LPF.ar(croak, croakCut.clip(300, 2200));
	// O "martelo": batida seca de madeira oca no início do coaxo
	knockTone = BPF.ar(WhiteNoise.ar, 2400, 0.3) * Decay2.ar(trig, 0.001, 0.03) * knock;
	sig = LeakDC.ar((croak * env) + knockTone);
	sig = Pan2.ar(sig * env * amp, pan);
	sig;
}).play;

Ndef(\sitioSapos)[10] = \filter -> { |in|
	CombC.ar(LPF.ar(in, 1100), 0.7, [0.41, 0.53], 2.8)
};
Ndef(\sitioSapos).set(\wet10, 0.5);

Pbindef(\sitioSaposSeq,
	// Polirritmia dos sapos: ciclo cruzado com o dedilhado e os grilos
	\dur, Pseq([1.3, 0.4, 0.9, 2.1, 0.4, 0.4, 1.7, 0.6], inf),
	\freq, Pseq([175, 160, 195, 150, 185, 168, 155, 200], inf),
	\croakCut, Pwhite(600, 1200, inf),
	\knock, Pwhite(0.4, 0.9, inf),
	\amp, Pwhite(0.14, 0.22, inf),
	\pan, Pwhite(0.2, 0.9, inf), // Sapos dominam o lado direito, no brejo
	\t_trig, 1
);
Ndef(\sitioSapos)[1] = \set -> Pbindef(\sitioSaposSeq);

// Rollback:
// Pbindef(\sitioViolaoSeq).stop; Ndef(\sitioViolao).fadeTime = 2; Ndef(\sitioViolao).clear(2);
// Pbindef(\sitioGrilosSeq).stop; Ndef(\sitioGrilos).fadeTime = 2; Ndef(\sitioGrilos).clear(2);
// Pbindef(\sitioSaposSeq).stop; Ndef(\sitioSapos).fadeTime = 2; Ndef(\sitioSapos).clear(2);
)

// R09 COMPOSE [openrouter:google/gemini-3.8-flash] PASS
(
var bronzeBus;

if(~portoBronzeBus.isNil or: { ~portoBronzeBus.index.isNil }) {
	~portoBronzeBus = Bus.audio(s, 2);
};
bronzeBus = ~portoBronzeBus;

// SynthDef 1: Bronze da Torre Escura — Sino modal inarmônico com corpo pesado e reverberação metálica
SynthDef(\torreBronze, { |out=0, freq=110, amp=0.22, pan=0, atk=0.005, rel=4.8, ringDecay=4.5|
	var env, strike, modes, partials, amps, rings, bell, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	strike = PinkNoise.ar * EnvGen.ar(Env.perc(0.001, 0.03)) * 0.45;
	partials = [1.0, 1.414, 2.01, 2.76, 3.42, 4.88, 6.12];
	amps = [0.65, 0.42, 0.35, 0.28, 0.18, 0.12, 0.08];
	rings = [1.0, 0.85, 0.72, 0.58, 0.45, 0.32, 0.2] * ringDecay;
	modes = partials.collect({ |ratio, i|
		SinOsc.ar(freq * ratio) * amps[i] * Decay2.ar(Impulse.ar(0), 0.002, rings[i])
	}).sum;
	bell = (modes + strike) * 0.7;
	bell = HPF.ar(bell, 45);
	sig = Pan2.ar(bell * env * amp, pan);
	Out.ar(out, sig);
}).add;

// SynthDef 2: Espirais de Ferro nas Pedras — Granulação metálica ressonante descendente
SynthDef(\ferroPedra, { |out=0, freq=440, amp=0.14, pan=0, atk=0.02, rel=1.8, spiralSpeed=3.2|
	var env, exciter, comb, spiral, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -3), doneAction: 2);
	spiral = XLine.kr(freq * 1.8, freq * 0.45, rel);
	exciter = Dust.ar(spiralSpeed * 18) * WhiteNoise.ar(0.3);
	exciter = exciter + (Impulse.ar(spiralSpeed) * 0.4);
	comb = CombC.ar(exciter, 0.08, (spiral.reciprocal).clip(0.0005, 0.06), 0.85);
	comb = BPF.ar(comb, spiral.clip(100, 9000), 0.18) * 4.2;
	sig = HPF.ar(comb, 90);
	sig = Pan2.ar(sig * env * amp, pan.clip(-1, 1));
	Out.ar(out, sig);
}).add;

// SynthDef 3: Conchas e Ferrugem no Cais — Micro-estalos ásperos e texturas ríspidas mastigadas
SynthDef(\conchasFerrugem, { |out=0, freq=1800, amp=0.12, pan=0, atk=0.01, rel=0.9|
	var env, burst, rustFilter, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	burst = Dust2.ar(85) * BrownNoise.ar(0.7);
	burst = burst + (Crackle.ar(1.88) * 0.2);
	rustFilter = Resonz.ar(burst, freq.clip(250, 6500), 0.12) * 5.0;
	sig = LeakDC.ar(rustFilter);
	sig = Pan2.ar(sig * env * amp, pan.clip(-1, 1));
	Out.ar(out, sig);
}).add;

// Ndef 1: Mar nas Muralhas & Garoa Fina sob Lanternas Amarelas (Textura contínua de fundo)
Ndef(\marMuralha, { |amp=0.15, surgeRate=0.08, lanternFlicker=0.22, seaCut=680|
	var tideLfo, swell, surge, drizzle, lantern, sigLeft, sigRight, sig;
	tideLfo = SinOsc.kr(surgeRate).range(0.3, 1.0);
	swell = LPF.ar(PinkNoise.ar(0.35) + BrownNoise.ar(0.4), seaCut * tideLfo);
	surge = BPF.ar(swell, [68, 72.5], 0.28).sum * 1.8;
	drizzle = HPF.ar(WhiteNoise.ar(0.04), 3800) * LFNoise2.kr(0.5).range(0.5, 1.2);
	lantern = SinOsc.ar([124, 125.2], 0, 0.04) * (1 + (SinOsc.kr(lanternFlicker) * 0.35));
	sigLeft = swell + surge + drizzle + lantern[0];
	sigRight = DelayC.ar(swell, 0.05, SinOsc.kr(0.07).range(0.005, 0.035)) + surge + drizzle + lantern[1];
	sig = [sigLeft, sigRight] * tideLfo * amp;
	sig;
});

// Ndef Master: Espacialização e Submix com Limitador Failsafe
Ndef(\pieceMix_PortoBronze, { |amp=0.88|
	var inBus, drone, mixed, wet;
	inBus = In.ar(bronzeBus, 2);
	drone = Ndef.ar(\marMuralha, 2);
	mixed = inBus + drone;
	wet = FreeVerb2.ar(mixed[0], mixed[1], 0.38, 0.82, 0.25);
	Limiter.ar(LeakDC.ar(wet * amp), 0.85);
}).play;

// Timeline de Execução (~32 segundos) com transição de seções e desfecho orgânico
Tdef(\pieceScore_PortoBronze, {
	s.sync;

	Ndef(\marMuralha).fadeTime = 3.5;
	Ndef(\pieceMix_PortoBronze).fadeTime = 2.0;

	// Inicia a maré nas muralhas e a garoa
	Ndef(\marMuralha).set(\amp, 0.16, \surgeRate, 0.09, \seaCut, 720);

	// Seção 1: O Bronze da Torre ecoa (badaladas graves e distantes)
	Pbindef(\torreSeq,
		\instrument, \torreBronze,
		\out, bronzeBus,
		\dur, Pseq([3.2, 2.8, 3.6, 2.4], inf),
		\freq, Pseq([92.5, 77.78, 87.31, 69.3], inf),
		\amp, Pseq([0.22, 0.26, 0.24, 0.28], inf),
		\ringDecay, Pwhite(4.0, 5.5, inf),
		\pan, Pseq([0 - 0.3, 0.25, 0 - 0.15, 0.3], inf)
	).play;

	4.5.wait;

	// Seção 2: As espirais de ferro descem pelas ladeiras de pedra molhada
	Pbindef(\espiraisFerroSeq,
		\instrument, \ferroPedra,
		\out, bronzeBus,
		\dur, Pseq([0.35, 0.45, 0.25, 0.6, 0.3], inf),
		\freq, Pseq([540, 480, 620, 390, 710, 330], inf),
		\spiralSpeed, Pwhite(2.5, 5.5, inf),
		\amp, Pexprand(0.11, 0.17, inf),
		\pan, Pwhite(0 - 0.7, 0.7, inf)
	).play;

	Pbindef(\conchasSeq,
		\instrument, \conchasFerrugem,
		\out, bronzeBus,
		\dur, Pseq([0.8, 1.4, 0.6, 1.1, 0.4], inf),
		\freq, Pseq([2200, 1650, 3100, 1890, 2600], inf),
		\amp, Pwhite(0.09, 0.14, inf),
		\pan, Pwhite(0 - 0.5, 0.5, inf)
	).play;

	8.5.wait;

	// Seção 3: O porto adormecido sob as lanternas amarelas, o mar avança sobre o cais
	Ndef(\marMuralha).xset(\seaCut, 1150, \amp, 0.21, \surgeRate, 0.13);

	Pbindef(\torreSeq,
		\dur, Pseq([4.0, 4.5], inf),
		\freq, Pseq([61.74, 55.0], inf),
		\amp, 0.31,
		\ringDecay, 6.2
	);

	Pbindef(\espiraisFerroSeq,
		\dur, Pseq([0.65, 0.85, 0.5], inf),
		\freq, Pseq([310, 260, 220], inf),
		\amp, 0.12
	);

	9.0.wait;

	// Resolução e dissolução no nevoeiro e no bater das conchas
	Pbindef(\espiraisFerroSeq).stop;
	Pbindef(\torreSeq).stop;

	Ndef(\marMuralha).xset(\seaCut, 480, \amp, 0.10, \surgeRate, 0.06);

	4.0.wait;

	Pbindef(\conchasSeq).stop;

	// Fade out dos elementos próprios desta peça
	Ndef(\marMuralha).clear(6);
	Ndef(\pieceMix_PortoBronze).clear(7);

	7.5.wait;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

// R10 DESIGN [openrouter:openai/gpt-6.1-sol] PASS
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
var buses, vals, ccMap, uid, device, masterBus, voices, fxGroup, masterFx;
var notes, sliders, specs, setValue, releaseNote, win, pages;

ccMap = (
	vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
	vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
	fxMix: 91, fxDecay: 92
);
~cc = ccMap;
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
			d.contains("loopmidi").not
			and: { d.contains("microsoft").not }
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
		try { MIDIIn.connect(0, device); } { MIDIIn.connectAll; };
		uid = device.uid;
	} {
		MIDIIn.connectAll;
		uid = nil;
	};
};
~myInDevice = device;
~myUid = uid;

s.waitForBoot({
	vals = (
		vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
		vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
		fxMix: 0.25, fxDecay: 2.5
	);
	buses = IdentityDictionary.new;
	vals.keysValuesDo { |k, v| buses[k] = Bus.control(s, 1).set(v); };
	masterBus = Bus.audio(s, 2);
	voices = Group.new(s);
	fxGroup = Group.after(voices);
	sliders = IdentityDictionary.new;
	specs = (
		vol1: ControlSpec(0, 0.8), lpf1: ControlSpec(40, 18000, \exp),
		hpf1: ControlSpec(40, 18000, \exp), pan1: ControlSpec(-1, 1),
		min1: ControlSpec(0, 127, \lin, 1), max1: ControlSpec(0, 127, \lin, 1),
		vol2: ControlSpec(0, 0.8), lpf2: ControlSpec(40, 18000, \exp),
		hpf2: ControlSpec(40, 18000, \exp), pan2: ControlSpec(-1, 1),
		min2: ControlSpec(0, 127, \lin, 1), max2: ControlSpec(0, 127, \lin, 1),
		fxMix: ControlSpec(0, 1), fxDecay: ControlSpec(0.15, 8, \exp)
	);
	setValue = { |key, value|
		vals[key] = value;
		buses[key].set(value);
		{
			var pair;
			pair = sliders[key];
			if(pair.notNil and: { win.notNil and: { win.isClosed.not } }) {
				pair[0].value_(specs[key].unmap(value));
				pair[1].string_(value.round(0.01).asString);
			};
		}.defer;
	};

	// Terra rachada: ataque de cascalho, madeira seca e miragem em cents.
	SynthDef(\caatingaMiragemVoice, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=3500, hpf=60, pan=0|
		var env, strike, cents, tone, grit, sig;
		env = EnvGen.kr(Env.adsr(0.008, 0.65, 0.38, 1.1), gate, doneAction: 2);
		strike = EnvGen.kr(Env.perc(0.001, 0.12));
		cents = SinOsc.kr(4.7, Rand(0, 6.28)).range(-7, 7)
			+ LFNoise1.kr(0.65).range(-4, 4);
		tone = SinOsc.ar(freq * (cents / 100).midiratio)
			+ (SinOsc.ar(freq * 2.013 * ((cents * 0.6) / 100).midiratio) * 0.28);
		grit = BPF.ar(WhiteNoise.ar, (freq * 5.7).clip(40, 18000), 0.24.clip(0.05, 1));
		sig = (tone * 0.48) + (grit * strike * 2);
		sig = sig + (Ringz.ar(grit * strike, (freq * 1.487).clip(40, 18000), 0.09) * 0.12);
		sig = HPF.ar(LPF.ar(sig, lpf.lag(0.06).clip(40, 18000)), hpf.lag(0.06).clip(40, 18000));
		Out.ar(out, Pan2.ar(sig * env * vel.squared * vol.lag(0.04) * 0.32, pan.lag(0.04)));
	}).add;

	// Trovoada seca: velocidade abre o estalo; notas graves tornam o corpo mais profundo.
	SynthDef(\caatingaTrovoadaVoice, {
		|out=0, freq=220, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0|
		var env, impact, fall, noise, body, crack, sig;
		env = EnvGen.kr(Env.adsr(0.002, 1.8, 0.16, 2.2), gate, doneAction: 2);
		impact = EnvGen.kr(Env.perc(0.001, 0.075));
		fall = EnvGen.kr(Env([1.8, 1, 0.78], [0.035, 1.5]));
		noise = BrownNoise.ar + (PinkNoise.ar * 0.45);
		body = LPF.ar(noise, (freq * 2.2 * fall).clip(40, 18000));
		body = body + (SinOsc.ar((freq * 0.38 * fall).clip(25, 18000)) * 0.4);
		crack = BPF.ar(WhiteNoise.ar, (freq * 9).clip(40, 18000), 0.5.clip(0.05, 1)) * impact;
		sig = (body * (1 + LFNoise2.kr(13).range(0, 0.5))) + (crack * vel * 2.5);
		sig = (sig * 1.6).tanh;
		sig = HPF.ar(LPF.ar(sig, lpf.lag(0.06).clip(40, 18000)), hpf.lag(0.06).clip(40, 18000));
		Out.ar(out, Pan2.ar(sig * env * vel.squared * vol.lag(0.04) * 0.38, pan.lag(0.04)));
	}).add;

	SynthDef(\caatingaMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
		var dry, echoes, wet, sig, decay;
		dry = In.ar(inBus, 2);
		decay = fxDecay.lag(0.15).clip(0.15, 8);
		echoes = CombC.ar(dry, 0.5, [0.173, 0.237], decay) * 0.23;
		wet = FreeVerb2.ar(
			dry[0] + echoes[0], dry[1] + echoes[1], 1,
			decay.linlin(0.15, 8, 0.25, 0.92), 0.62
		);
		sig = XFade2.ar(dry, wet, fxMix.lag(0.08).clip(0, 1) * 2 - 1);
		Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.9));
	}).add;
	s.sync;
	masterFx = Synth.tail(fxGroup, \caatingaMasterFx, [
		\inBus, masterBus.index, \out, 0,
		\fxMix, buses[\fxMix].asMap, \fxDecay, buses[\fxDecay].asMap
	]);
	notes = Array.fill(2, { |i| Array.newClear(128) });
	releaseNote = { |num, chan|
		2.do { |zone|
			var held;
			held = notes[zone][num];
			if(held.notNil) {
				held[chan].notNil.if {
					held[chan].set(\gate, 0);
					held.removeAt(chan);
				};
			};
		};
	};
	MIDIdef.noteOn(\caatingaNoteOn, { |vel, num, chan, src|
		if(vel == 0) {
			releaseNote.value(num, chan);
		} {
			releaseNote.value(num, chan);
			2.do { |zone|
				var suffix, minKey, maxKey, held, node;
				suffix = (zone + 1).asString;
				minKey = ("min" ++ suffix).asSymbol;
				maxKey = ("max" ++ suffix).asSymbol;
				if((num >= vals[minKey]) and: { num <= vals[maxKey] }) {
					held = notes[zone][num];
					if(held.isNil) {
						held = IdentityDictionary.new;
						notes[zone][num] = held;
					};
					node = Synth.head(voices,
						[\caatingaMiragemVoice, \caatingaTrovoadaVoice][zone], [
							\out, masterBus.index, \freq, num.midicps, \vel, vel / 127,
							\vol, buses[("vol" ++ suffix).asSymbol].asMap,
							\lpf, buses[("lpf" ++ suffix).asSymbol].asMap,
							\hpf, buses[("hpf" ++ suffix).asSymbol].asMap,
							\pan, buses[("pan" ++ suffix).asSymbol].asMap
						]);
					held[chan] = node;
				};
			};
		};
	}, srcID: uid);
	MIDIdef.noteOff(\caatingaNoteOff, { |vel, num, chan, src|
		releaseNote.value(num, chan);
	}, srcID: uid);
	MIDIdef.cc(\caatingaCC, { |val, ccNum|
		ccMap.keysValuesDo { |key, number|
			if(ccNum == number) { setValue.value(key, specs[key].map(val / 127)); };
		};
	}, srcID: uid);

	{
		var bg, ink, accent, pageKeys, pageLabels;
		bg = Color.fromHexString("#1A1A24");
		ink = Color.fromHexString("#E8D9B4");
		accent = Color.fromHexString("#CA8F48");
		win = Window("Caatinga | Terra, miragem e trovoada", Rect(100, 100, 620, 390)).front;
		win.view.background_(bg);
		StaticText(win, Rect(20, 10, 580, 28))
			.string_("SOL A PINO  /  CAATINGA").stringColor_(accent);
		StaticText(win, Rect(20, 40, 580, 22))
			.string_("MIDI: " ++ if(device.isNil) { "Omni / aguardando entrada" } { device.name })
			.stringColor_(ink);
		pageKeys = [
			[\vol1, \lpf1, \hpf1, \pan1, \min1, \max1],
			[\vol2, \lpf2, \hpf2, \pan2, \min2, \max2],
			[\fxMix, \fxDecay]
		];
		pageLabels = [
			["Volume", "Passa-baixas Hz", "Passa-altas Hz", "Pan", "Nota minima", "Nota maxima"],
			["Volume", "Passa-baixas Hz", "Passa-altas Hz", "Pan", "Nota minima", "Nota maxima"],
			["Horizonte / mix", "Cauda / segundos"]
		];
		pages = Array.fill(3, { |idx|
			var view;
			view = CompositeView(win, Rect(10, 110, 600, 260)).background_(bg);
			pageKeys[idx].do { |key, row|
				var label, slider, readout;
				label = StaticText(view, Rect(10, row * 34, 145, 26))
					.string_(pageLabels[idx][row]).stringColor_(ink);
				slider = Slider(view, Rect(160, row * 34, 330, 24))
					.value_(specs[key].unmap(vals[key]))
					.action_({ |widget| setValue.value(key, specs[key].map(widget.value)); });
				readout = StaticText(view, Rect(500, row * 34, 85, 26))
					.string_(vals[key].asString).stringColor_(accent);
				sliders[key] = [slider, readout];
			};
			view.visible_(idx == 0);
			view;
		});
		["1 Terra / Miragem", "2 Trovoada seca", "3 Horizonte / FX"].do { |title, idx|
			Button(win, Rect(20 + (idx * 195), 75, 185, 27))
				.states_([[title, ink, bg]])
				.action_({ |button|
					pages.do { |page, n| page.visible_(n == idx); };
				});
		};
		StaticText(pages[2], Rect(10, 95, 575, 80))
			.string_("Toque suave: calor suspenso. Toque forte: pedra e estalo.\nZonas sobrepostas por padrao; ajuste as notas minima/maxima.\nCC 7/74/75/10: Terra  |  20/21/22/23: Trovoada  |  91/92: FX")
			.stringColor_(ink);
		~caatingaWindow = win;
	}.defer;
});
}.value;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

// R11 GENERATE [openrouter:minimax/minimax-m3.1-flash] PASS
(
// ===========================================================================
// "Ora, direis, ouvir estrelas!" — fluxo estrelado contínuo
// Cintilações agudas conversando em contraponto lento com ressonâncias
// profundas. Duas camadas novas,空间 discretas, somando-se ao conjunto.
// ===========================================================================

// ---------------------------------------------------------------------------
// 1) ESTRELAS-CINTILANTES: faíscas agudas de luz, ritmo irregular
// ---------------------------------------------------------------------------
Ndef(\estrelasCintilacao, { |freq=2600, amp=0.05, pan=0, t_trig=0, decay=0.32, bright=1.0|
	var trig, env, spark, sigL, sigR;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.003, decay.clip(0.04, 1.6));

	// núcleo cristalino + sopro de poeira luminosa
	spark = (SinOsc.ar(freq) * 0.55) + (BPF.ar(WhiteNoise.ar, freq * 1.6, 0.4) * 2.2 * bright.clip(0.2, 2.0));
	spark = LPF.ar(spark, (freq * 3.5).clip(2500, 13000));

	// pequena abertura estéreo para o brilho parecer "conversar" no espaço
	sigL = Pan2.ar(spark * env * amp, (pan - 0.14).clip(-1, 1));
	sigR = Pan2.ar(spark * env * amp, (pan + 0.14).clip(-1, 1));
	[sigL, sigR];
});
Ndef(\estrelasCintilacao).fadeTime = 3;
Ndef(\estrelasCintilacao).play;

Ndef(\estrelasCintilacao)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.9, 0.28)
};
Ndef(\estrelasCintilacao)[11] = \filter -> { |in|
	AllpassC.ar(in, 0.6, [0.011, 0.017], 0.9)
};
Ndef(\estrelasCintilacao).set(\wet10, 0.45, \wet11, 0.12);

Pbindef(\estrelasCintilacaoSeq,
	\dur, Pseq([0.75, 0.35, 1.1, 0.25, 0.5, 1.4, 0.3, 0.9, 0.4, 1.2, 0.6, 0.85], inf),
	\freq, Pseq([2637, 3136, 2093, 3520, 2349, 4186, 2794, 3136, 1976, 3951, 2637, 3520], inf),
	\decay, Pwhite(0.18, 0.70, inf),
	\bright, Pwhite(0.6, 1.4, inf),
	\amp, Pwhite(0.028, 0.060, inf),
	\pan, Pwhite(-0.9, 0.9, inf),
	\t_trig, 1
);
Ndef(\estrelasCintilacao)[1] = \set -> Pbindef(\estrelasCintilacaoSeq);

// ---------------------------------------------------------------------------
// 2) VIA LÁCTEA: leito de ressonâncias profundas + sinos graves esparsos
// ---------------------------------------------------------------------------
Ndef(\viaLacteaRessonancia, { |bedAmp=0.09, base=55, pan=0, drift=0.012, t_trig=0,
	bellFreq=98, bellAmp=0.07, bellDecay=4.5, bellPan=0, air=0.016|
	var trig, bellEnv, breath, baseF, low, mid, bell, bedL, bedR, airSig, sigL, sigR;
	trig = K2A.ar(t_trig);
	bellEnv = Decay2.ar(trig, 0.006, bellDecay.clip(0.5, 9.0));
	breath = SinOsc.kr(0.055).range(0.40, 1.0);

	baseF = base * (1 + (LFNoise1.kr(0.028) * drift));

	// ressonâncias profundas: fundamental grave + quintas e oitavas
	low = SinOsc.ar([baseF, baseF * 1.005], 0, [0.62, 0.56]);
	mid = SinOsc.ar([baseF * 3.0, baseF * 4.02], 0, [0.10, 0.07]);

	// sino grave esparso (a estrela que se apaga e reacende)
	bell = (SinOsc.ar(bellFreq) * 0.70) + (SinOsc.ar(bellFreq * 2.01) * 0.24) + (SinOsc.ar(bellFreq * 3.02) * 0.09);
	bell = bell * bellEnv;

	bedL = (low[0] + mid[0]) * breath * SinOsc.kr(0.083).range(0.60, 1.0);
	bedR = (low[1] + mid[1]) * breath * SinOsc.kr(0.107).range(0.60, 1.0);

	// ar da noite entrando pelas janelas abertas
	airSig = LPF.ar(PinkNoise.ar(0.3), 420) * SinOsc.kr(0.041).range(0.20, 1.0) * air;

	sigL = (bedL * bedAmp) + (bell * bellAmp * (0.5 + (0.5 * bellPan))) + (airSig * 0.9);
	sigR = (bedR * bedAmp) + (bell * bellAmp * (0.5 - (0.5 * bellPan))) + airSig;

	[sigL, sigR];
});
Ndef(\viaLacteaRessonancia).fadeTime = 5;
Ndef(\viaLacteaRessonancia).play;

Ndef(\viaLacteaRessonancia)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.93, 0.34)
};
Ndef(\viaLacteaRessonancia)[11] = \filter -> { |in|
	CombC.ar(in, 0.9, [0.13, 0.19, 0.27], 3.2)
};
Ndef(\viaLacteaRessonancia).set(\wet10, 0.30, \wet11, 0.12);

Pbindef(\viaLacteaBellsSeq,
	\dur, Pseq([4.5, 6.0, 3.5, 7.0, 5.0, 4.0, 6.5], inf),
	\bellFreq, Pseq([98, 87.31, 110, 73.42, 98, 130.81, 82.41], inf),
	\bellDecay, Pwhite(3.5, 7.5, inf),
	\bellAmp, Pwhite(0.05, 0.095, inf),
	\bellPan, Pwhite(-0.6, 0.6, inf),
	\base, Pseq([55, 55, 58.27, 55, 49, 55, 61.74], inf),
	\bedAmp, Pseq([0.085, 0.100, 0.090, 0.075, 0.095, 0.088, 0.105], inf),
	\air, Pseq([0.012, 0.018, 0.014, 0.022, 0.016, 0.020, 0.013], inf),
	\t_trig, 1
);
Ndef(\viaLacteaRessonancia)[1] = \set -> Pbindef(\viaLacteaBellsSeq);

// ---------------------------------------------------------------------------
// início do fluxo estrelado
// ---------------------------------------------------------------------------
Pbindef(\estrelasCintilacaoSeq).play;
Pbindef(\viaLacteaBellsSeq).play;

// Rollback:
// Pbindef(\estrelasCintilacaoSeq).stop; Pbindef(\viaLacteaBellsSeq).stop;
// Ndef(\estrelasCintilacao).fadeTime = 2; Ndef(\estrelasCintilacao).clear(2);
// Ndef(\viaLacteaRessonancia).fadeTime = 2; Ndef(\viaLacteaRessonancia).clear(2);
)

// R12 COMPOSE [openrouter:google/gemini-3.8-flash] PASS
(
var sScoreBus;

if(~ouroPretoBus.isNil or: { ~ouroPretoBus.index.isNil }) {
    ~ouroPretoBus = Bus.audio(s, 2);
};
sScoreBus = ~ouroPretoBus;

SynthDef(\ouroSinoBadalada, { |out=0, freq=196, amp=0.22, pan=0, ring=6.5, strike=0.8|
    var env, hammer, modes, freqs, amps, rings, strikeNoise, sig;
    env = EnvGen.ar(Env.perc(0.002, ring, 1, -4), doneAction: 2);
    hammer = Decay2.ar(Impulse.ar(0), 0.001, 0.015) * WhiteNoise.ar;
    strikeNoise = BPF.ar(WhiteNoise.ar, freq * 4.2, 0.2) * EnvGen.ar(Env.perc(0.0005, 0.04)) * strike;
    freqs = [1.0, 1.503, 1.984, 2.61, 3.12, 3.89, 4.41] * freq;
    amps = [1.0, 0.65, 0.45, 0.32, 0.22, 0.15, 0.08];
    rings = [ring, ring * 0.85, ring * 0.68, ring * 0.52, ring * 0.4, ring * 0.28, ring * 0.18];
    modes = DynKlank.ar(`[freqs, amps, rings], hammer);
    sig = (modes * 0.4) + (strikeNoise * 0.3);
    sig = HPF.ar(sig, 45);
    sig = Limiter.ar(sig * env * amp, 0.8);
    Out.ar(out, Pan2.ar(sig, pan));
}).add;

SynthDef(\claraVozRecitativo, { |out=0, freq=310, amp=0.15, pan=0, atk=0.03, rel=0.45, formant=1800, rough=0.35|
    var env, pulse, vibrato, jitter, formFilt, flutter, sig;
    env = EnvGen.ar(Env.perc(atk, rel, 1, -3), doneAction: 2);
    vibrato = SinOsc.kr(6.2 + LFNoise1.kr(2).range(0 - 0.8, 0.8)).range(0.97, 1.03);
    jitter = LFNoise2.ar(30).range(0.985, 1.015);
    pulse = Saw.ar(freq * vibrato * jitter);
    flutter = BPF.ar(PinkNoise.ar, freq * 2, 0.25) * rough;
    formFilt = BPF.ar(pulse + flutter, formant.clip(250, 4800), 0.14) * 3.8;
    formFilt = formFilt + (BPF.ar(pulse, (formant * 0.55).clip(150, 3200), 0.2) * 2.2);
    sig = (formFilt * 0.7) + (pulse * 0.12);
    sig = RLPF.ar(sig, 3800, 0.7);
    Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

SynthDef(\claraAriaBronze, { |out=0, freq=440, amp=0.18, pan=0, atk=0.15, rel=1.8, shimmer=0.4|
    var env, sine, sub, metallic, air, sig;
    env = EnvGen.ar(Env.perc(atk, rel, 1, -2), doneAction: 2);
    sine = SinOsc.ar(freq + (SinOsc.ar(freq * 3.01) * (freq * 0.08 * shimmer)));
    sub = SinOsc.ar(freq * 0.5) * 0.35;
    metallic = BPF.ar(WhiteNoise.ar, freq * 4.02, 0.08) * EnvGen.ar(Env.perc(0.01, rel * 0.4)) * shimmer;
    air = HPF.ar(PinkNoise.ar, 2500) * 0.08 * EnvGen.ar(Env.perc(atk * 0.5, rel * 0.8));
    sig = (sine + sub + metallic + air) * env * amp;
    sig = LeakDC.ar(sig);
    Out.ar(out, Pan2.ar(sig, pan));
}).add;

Ndef(\ouroPenumbraNevoina, { |amp=0.08, cutoff=550, drift=0.06|
    var slow, bed, crackle, sig;
    slow = SinOsc.kr(drift).range(0.5, 1.0);
    bed = BPF.ar(BrownNoise.ar(0.35), SinOsc.kr(0.04).range(180, 480), 0.45) * 1.5;
    bed = bed + (LPF.ar(PinkNoise.ar(0.12), cutoff) * slow);
    crackle = Dust.ar(1.8) * 0.04;
    sig = [bed + crackle, DelayC.ar(bed, 0.05, 0.027) + crackle];
    sig * amp;
});

Ndef(\ouroLustreRessonante, { |amp=0.06, base=130.81|
    var partials, air, sig;
    partials = Mix.fill(4, { |i|
        var f = base * (i + 1) * 1.002;
        SinOsc.ar([f, f * 1.006]) * (0.28 / (i + 1)) * LFNoise1.kr(0.1 + (i * 0.05)).range(0.4, 1.0);
    });
    air = BPF.ar(WhiteNoise.ar(0.05), 1800, 0.3);
    sig = (partials + air) * amp;
    sig;
});

Ndef(\pieceMix_OuroPreto, {
    var dryBus, envVoice, reverb, outSig;
    dryBus = In.ar(~ouroPretoBus, 2);
    dryBus = dryBus + Ndef.ar(\ouroPenumbraNevoina, 2) + Ndef.ar(\ouroLustreRessonante, 2);
    reverb = FreeVerb2.ar(dryBus[0], dryBus[1], 0.38, 0.86, 0.32);
    outSig = dryBus + (reverb * 0.65);
    Limiter.ar(LeakDC.ar(outSig), 0.85);
}).play;

Pbindef(\ouroSinoSeq,
    \instrument, \ouroSinoBadalada,
    \out, ~ouroPretoBus,
    \dur, Pseq([3.2, 3.2, 3.1, 3.2, 3.3, 4.0], 1),
    \freq, Pseq([130.81, 130.81, 130.81, 130.81, 130.81, 130.81], 1),
    \strike, Pseq([0.9, 0.85, 0.88, 0.82, 0.85, 1.0], 1),
    \ring, Pseq([5.5, 5.8, 6.0, 5.8, 6.2, 8.0], 1),
    \amp, Pseq([0.22, 0.20, 0.21, 0.19, 0.22, 0.25], 1),
    \pan, 0.15
);

Pbindef(\claraRecitativoSeq,
    \instrument, \claraVozRecitativo,
    \out, ~ouroPretoBus,
    \dur, Pseq([0.22, 0.18, 0.32, 0.24, 0.28, 0.19, 0.45, 0.22, 0.26, 0.38, 0.52], inf),
    \freq, Pseq([293.66, 311.13, 329.63, 293.66, 349.23, 369.99, 329.63, 277.18, 293.66, 311.13, 261.63], inf),
    \atk, 0.02,
    \rel, Pwhite(0.25, 0.52, inf),
    \formant, Pseq([1400, 1950, 1600, 2200, 1750, 2400, 1500, 1850], inf),
    \rough, Pwhite(0.2, 0.45, inf),
    \amp, Pwhite(0.08, 0.14, inf),
    \pan, Pwhite(0 - 0.35, 0.15, inf)
);

Pbindef(\claraAriaSeq,
    \instrument, \claraAriaBronze,
    \out, ~ouroPretoBus,
    \dur, Pseq([1.4, 1.1, 1.8, 2.2, 1.6, 2.8], inf),
    \freq, Pseq([392.00, 440.00, 523.25, 493.88, 440.00, 392.00], inf),
    \atk, Pseq([0.18, 0.12, 0.25, 0.22, 0.16, 0.32], inf),
    \rel, Pseq([1.6, 1.4, 2.1, 2.4, 1.8, 3.4], inf),
    \shimmer, Pwhite(0.35, 0.7, inf),
    \amp, Pseq([0.11, 0.13, 0.16, 0.14, 0.12, 0.18], inf),
    \pan, Pseq([0 - 0.2, 0.2, 0 - 0.1, 0.1, 0 - 0.05, 0], inf)
);

Tdef(\pieceScore_OuroPreto, {
    s.sync;
    "Gabinete penumbroso: sino distante desfecha seis badaladas solenes.".postln;
    Ndef(\ouroPenumbraNevoina).fadeTime = 3.5;
    Ndef(\ouroLustreRessonante).fadeTime = 4.0;
    Ndef(\ouroPenumbraNevoina).xset(\amp, 0.075, \cutoff, 480);
    Ndef(\ouroLustreRessonante).xset(\amp, 0.045, \base, 130.81);

    Pbindef(\ouroSinoSeq).play;
    1.5.wait;

    "CLARA (recitativo agitado): O tempo desfaz a pedra e o engano...".postln;
    Pbindef(\claraRecitativoSeq).play;
    7.5.wait;

    "O recitativo convulsiona; os passos na madeira estalam com o bronze.".postln;
    Pbindef(\claraRecitativoSeq).set(\dur, Pseq([0.16, 0.14, 0.22, 0.18, 0.26, 0.3], inf));
    Pbindef(\claraRecitativoSeq).set(\rough, 0.5);
    Ndef(\ouroPenumbraNevoina).xset(\cutoff, 850, \drift, 0.12);
    6.0.wait;

    "CLARA (Ária, cantabile): Ó campana de bronze, responde se há descanso...".postln;
    Pbindef(\claraRecitativoSeq).stop;
    Pbindef(\claraAriaSeq).play;
    Ndef(\ouroLustreRessonante).xset(\amp, 0.075, \base, 196.00);
    Ndef(\ouroPenumbraNevoina).xset(\cutoff, 380, \amp, 0.05);
    8.5.wait;

    "A sexta badalada ecoa; dissipação final das sombras em silêncio limpo.".postln;
    Pbindef(\claraAriaSeq).stop;
    Pbindef(\claraRecitativoSeq).stop;
    Pbindef(\ouroSinoSeq).stop;
    Ndef(\ouroPenumbraNevoina).fadeTime = 4.0;
    Ndef(\ouroLustreRessonante).fadeTime = 4.0;
    Ndef(\ouroPenumbraNevoina).xset(\amp, 0.001);
    Ndef(\ouroLustreRessonante).xset(\amp, 0.001);
    4.5.wait;

    Pbindef(\claraAriaSeq).clear;
    Pbindef(\claraRecitativoSeq).clear;
    Pbindef(\ouroSinoSeq).clear;
    Ndef(\ouroPenumbraNevoina).clear(3.0);
    Ndef(\ouroLustreRessonante).clear(3.0);
    Ndef(\pieceMix_OuroPreto).clear(3.5);

    "Score finalizado: silêncio absoluto no gabinete de Ouro Preto.".postln;
    Tdef(\pieceScore_OuroPreto).stop;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;
