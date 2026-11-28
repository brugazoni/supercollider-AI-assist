// PERFORMANCE BENCHMARK: Gemini 3.8 Flash (openrouter:google/gemini-3.8-flash)
// Date: 2026-11-23T12:48:58.204037+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// Planície de Gelo: lâminas raspando cristal, estalidos acelerados e sopro harmônico glacial
Ndef(\ventoGlacial, { |amp=0.22, cutoff=1200, res=0.18, pan=0.0|
	var windNoise, whistle, drift, sig;
	drift = SinOsc.kr(0.08).range(0.7, 1.4);
	windNoise = PinkNoise.ar(0.4) + BrownNoise.ar(0.2);
	windNoise = BPF.ar(windNoise, (cutoff * drift).clip(80, 8000), res.clip(0.05, 0.8)) * 2.5;
	whistle = SinOsc.ar([587.33, 880] * SinOsc.kr(0.12).range(0.98, 1.02), 0, 0.08);
	whistle = whistle + (SinOsc.ar([1174.66, 1760] * SinOsc.kr(0.07).range(0.99, 1.01), 0, 0.03));
	sig = windNoise + whistle;
	Pan2.ar(sig * amp, pan);
}).fadeTime_(4).play;

Ndef(\laminasCristal, { |freq=880, amp=0.18, pan=0.0, scrape=1.2, t_trig=1|
	var env, mod, crackle, blade, sig;
	env = EnvGen.kr(Env.perc(0.03, 1.8, curve: -4), t_trig, doneAction: 0);
	mod = SinOsc.ar(freq * 1.414) * (freq * scrape * env);
	blade = Pulse.ar(freq + mod, 0.25) * 0.25;
	blade = BPF.ar(blade, (freq * 2.5).clip(200, 12000), 0.15) * 3.0;
	crackle = HPF.ar(Dust2.ar(120), 2500) * env * 0.4;
	sig = HPF.ar(blade + crackle, 350);
	Pan2.ar(sig * env * amp, pan);
}).fadeTime_(2).play;

Pbindef(\laminasSeq,
	\dur, Pseq([2.5, 1.75, 3.0, 1.25, 2.0], inf),
	\freq, Pseq([523.25, 659.25, 783.99, 587.33, 987.77, 440], inf),
	\scrape, Pwhite(0.8, 2.2, inf),
	\amp, Pexprand(0.12, 0.2, inf),
	\pan, Pwhite(-0.6, 0.6, inf),
	\t_trig, 1
);
Ndef(\laminasCristal)[1] = \set -> Pbindef(\laminasSeq);

Ndef(\cascosGelo, { |freq=110, amp=0.2, pan=0.0, t_trig=1, click=2.5|
	var env, snap, body, sig;
	env = EnvGen.kr(Env.perc(0.001, 0.22, curve: -8), t_trig, doneAction: 0);
	snap = BPF.ar(WhiteNoise.ar, (freq * 8 * click).clip(800, 14000), 0.2) * 2.0;
	body = SinOsc.ar(XLine.ar(freq * 2.5, freq * 0.5, 0.04)) * 0.7;
	sig = (snap + body) * env;
	Pan2.ar(sig * amp, pan);
}).fadeTime_(1).play;

Pbindef(\cascosSeq,
	\dur, Pseq([0.4, 0.32, 0.24, 0.18, 0.12, 0.09, 0.08, 0.08, 0.16, 0.3], inf),
	\freq, Pseq([90, 95, 100, 110, 125, 140, 160, 150, 120, 90], inf),
	\click, Pwhite(1.5, 3.2, inf),
	\amp, Pexprand(0.14, 0.24, inf),
	\pan, Pseq([-0.3, 0.3, -0.4, 0.4, -0.2, 0.2, 0.0], inf),
	\t_trig, 1
);
Ndef(\cascosGelo)[1] = \set -> Pbindef(\cascosSeq);

Ndef(\laminasCristal)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 0.7, 0.88, 0.2)
};
Ndef(\laminasCristal).set(\wet10, 0.35);

Ndef(\cascosGelo)[10] = \filter -> { |in|
	CombC.ar(in, 0.2, 0.08, 1.2) + in
};
Ndef(\cascosGelo).set(\wet10, 0.25);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
var pieceName = \corticoToPorto;

if(~synthBus.isNil or: { ~synthBus.index.isNil }) {
	~synthBus = Bus.audio(s, 2);
};

// 1. SynthDefs: Tanques & Madeira, Marretas & Dinamite, Sinos de Bronze
SynthDef(\tanqueMadeira, { |out=0, freq=140, amp=0.18, pan=0, atk=0.003, rel=0.28, slap=1.8|
	var env, body, splash, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
	body = SinOsc.ar(XLine.ar(freq * 1.8, freq * 0.8, 0.03)) * 0.7;
	body = body + (BPF.ar(BrownNoise.ar, freq * 2.2, 0.25) * 1.5);
	splash = BPF.ar(WhiteNoise.ar, (freq * 12 * slap).clip(800, 14000), 0.35) * EnvGen.ar(Env.perc(0.001, 0.06));
	sig = LeakDC.ar((body * 0.6) + (splash * 0.8)) * env * amp;
	Out.ar(out, Pan2.ar(sig, pan));
}).add;

SynthDef(\marretaGranito, { |out=0, freq=1800, amp=0.14, pan=0, atk=0.001, rel=0.45, ring=3.2|
	var env, strike, metal, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -7), doneAction: 2);
	strike = HPF.ar(WhiteNoise.ar, 3000) * EnvGen.ar(Env.perc(0.0005, 0.015)) * 1.8;
	metal = DynKlank.ar(
		`[
			[freq, freq * 1.48, freq * 2.24, freq * 3.73],
			[0.6, 0.35, 0.2, 0.1],
			[ring * 0.25, ring * 0.2, ring * 0.12, ring * 0.08]
		],
		Impulse.ar(0) + (strike * 0.2)
	);
	sig = LeakDC.ar((strike * 0.3) + metal) * env * amp;
	Out.ar(out, Pan2.ar(sig, pan));
}).add;

SynthDef(\dinamiteSub, { |out=0, freq=45, amp=0.3, pan=0, atk=0.01, rel=2.2|
	var env, boom, crackle, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	boom = SinOsc.ar(XLine.ar(freq * 3.5, freq * 0.65, 0.18)) * 0.9;
	boom = boom + (LPF.ar(BrownNoise.ar, 180) * 1.4);
	crackle = BPF.ar(PinkNoise.ar, 450, 0.4) * EnvGen.ar(Env.perc(0.02, 0.7));
	sig = LeakDC.ar(boom + crackle).distort * env * amp;
	Out.ar(out, Pan2.ar(sig, pan));
}).add;

SynthDef(\bronzeTorre, { |out=0, freq=280, amp=0.18, pan=0, atk=0.005, rel=4.5|
	var env, bell, strike, sig;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -3), doneAction: 2);
	strike = Decay2.ar(Impulse.ar(0), 0.002, 0.04) * PinkNoise.ar(0.8);
	bell = DynKlank.ar(
		`[
			[freq * 0.5, freq, freq * 1.22, freq * 1.53, freq * 2.04, freq * 2.76],
			[0.4, 0.7, 0.5, 0.35, 0.25, 0.15],
			[rel * 0.9, rel, rel * 0.75, rel * 0.6, rel * 0.45, rel * 0.3]
		],
		strike + (SinOsc.ar(freq * 2, 0, 0.08) * EnvGen.ar(Env.perc(0.001, 0.08)))
	);
	sig = LeakDC.ar(bell) * env * amp;
	Out.ar(out, Pan2.ar(sig, pan));
}).add;

// 2. Continuous Textures: Bicas D'Água / Mar do Cais
Ndef(\corticoBicas, { |amp=0.12, flow=0.2, bright=1800, pan=0.0|
	var jet, drops, churn, sig;
	jet = PinkNoise.ar(0.3) + BrownNoise.ar(0.2);
	jet = BPF.ar(jet, SinOsc.kr(0.08).range(400, bright), 0.35);
	drops = Dust2.ar(18 + (flow * 45)) * 0.35;
	drops = Ringz.ar(drops, LFNoise1.kr(4).range(800, 3200), 0.03);
	churn = LPF.ar(BrownNoise.ar, 250) * SinOsc.kr(0.12).range(0.2, 0.7);
	sig = [jet + churn + (drops * 0.5), DelayC.ar(jet, 0.04, 0.02) + churn + (drops * 0.5)];
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp) } { Pan2.ar(sig, pan, amp) };
});

Ndef(\marCais, { |amp=0.0, tide=0.07, chop=600|
	var sea, wave, rust, sig;
	wave = SinOsc.kr(tide).range(0.25, 1.0);
	sea = PinkNoise.ar(0.35) + BrownNoise.ar(0.35);
	sea = LPF.ar(sea, (chop * SinOsc.kr(0.04).range(0.7, 1.4)).clip(120, 3000));
	rust = BPF.ar(WhiteNoise.ar, SinOsc.kr(0.15).range(1200, 4800), 0.18) * SinOsc.kr(tide * 2).range(0.0, 0.25);
	sig = [sea + rust, DelayC.ar(sea, 0.06, SinOsc.kr(0.08).range(0.01, 0.04)) + rust];
	sig * wave * amp;
});

// Master Submix & Limiter
Ndef(\pieceMix_cortico, { |amp=0.9|
	var busSig, bicasSig, marSig, mix, rev;
	busSig = In.ar(~synthBus, 2);
	bicasSig = Ndef.ar(\corticoBicas, 2);
	marSig = Ndef.ar(\marCais, 2);
	mix = busSig + bicasSig + marSig;
	rev = FreeVerb2.ar(mix[0], mix[1], mix: 0.38, room: 0.82, damp: 0.35);
	Limiter.ar(LeakDC.ar(rev * amp), 0.85);
}).play;

// 3. Sequencers & Evolutionary Timeline
Tdef(\pieceScore_cortico, {
	s.sync;

	Ndef(\corticoBicas).fadeTime = 3.0;
	Ndef(\marCais).fadeTime = 4.0;
	Ndef(\pieceMix_cortico).fadeTime = 2.0;

	// PARTE 1: O Despertar Líquido e a Madeira dos Tanques
	Ndef(\corticoBicas).xset(\amp, 0.16, \flow, 0.35, \bright, 2200);

	Pbindef(\seqBaterRoupas,
		\instrument, \tanqueMadeira,
		\out, ~synthBus,
		\dur, Pseq([0.35, 0.35, 0.7, 0.35, 0.525], inf),
		\freq, Pseq([130, 150, 115, 140, 175], inf),
		\slap, Pwhite(1.2, 2.8, inf),
		\amp, Pexprand(0.12, 0.22, inf),
		\pan, Pseq([-0.4, 0.3, -0.2, 0.45, 0.0], inf)
	).play;

	7.0.wait;

	// PARTE 2: Clímax na Pedreira - Marrões de Aço e Cargas de Dinamite
	Pbindef(\seqMarroesAco,
		\instrument, \marretaGranito,
		\out, ~synthBus,
		\dur, Pwrand([0.175, 0.35, 0.2625], [0.55, 0.3, 0.15], inf),
		\freq, Pseq([1420, 1850, 2240, 1680, 2600, 1920], inf),
		\ring, Pwhite(2.5, 4.5, inf),
		\amp, Pexprand(0.14, 0.25, inf),
		\pan, Pwhite(-0.75, 0.75, inf)
	).play;

	Pbindef(\seqDinamite,
		\instrument, \dinamiteSub,
		\out, ~synthBus,
		\dur, Pseq([2.8, 3.5, 2.1, 4.2], inf),
		\freq, Pseq([42, 38, 48, 35], inf),
		\amp, 0.28,
		\pan, Pseq([-0.3, 0.35, -0.1, 0.2], inf)
	).play;

	9.0.wait;

	// PARTE 3: Transição Dramática - O Crepúsculo Portuário & Mar no Cais
	Pbindef(\seqBaterRoupas).stop;
	Pbindef(\seqMarroesAco).stop;
	Pbindef(\seqDinamite).stop;

	Ndef(\corticoBicas).xset(\amp, 0.02, \flow, 0.05);
	Ndef(\marCais).xset(\amp, 0.18, \chop, 820);

	Pbindef(\seqBronzePorto,
		\instrument, \bronzeTorre,
		\out, ~synthBus,
		\dur, Pseq([2.8, 2.1, 3.5, 2.8, 4.2], inf),
		\freq, Pseq([196, 220, 164.8, 146.8, 174.6], inf),
		\rel, 5.2,
		\amp, Pexprand(0.18, 0.28, inf),
		\pan, Pseq([-0.5, 0.45, -0.3, 0.25, 0.0], inf)
	).play;

	10.0.wait;

	// PARTE 4: Epílogo Noturno - O Mar Engole as Lanternas
	Pbindef(\seqBronzePorto).stop;
	Ndef(\corticoBicas).clear(4.0);
	Ndef(\marCais).fadeTime = 6.0;
	Ndef(\marCais).xset(\amp, 0.06, \chop, 380);

	5.0.wait;

	// Encerramento Seguro e Isolado
	Ndef(\marCais).clear(4.0);
	Ndef(\pieceMix_cortico).clear(5.0);

	5.5.wait;
	Tdef(\pieceScore_cortico).stop;
}).play;
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
// ====================================================================
// SOL DE RACHA: INSTRUMENTO POLIFÔNICO SERTANEJO & MASTER TROVOADA FX
// Zona 1: Mandacaru Teso (Corda gretada, estaladiça, ataque percussivo)
// Zona 2: Mormaço Trêmulo (Miragem térmica ressonante com shimmer FM)
// One-Shot / CC Trigger: Trovoada Seca (Impacto explosivo sub-telúrico)
// ====================================================================

var myInDevice, myUid;

~cc = (
	vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
	vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
	fxMix: 91, fxDecay: 92
);

MIDIClient.init;
myInDevice = nil;
if(~scPreferredMidiOmni == true) {
	MIDIIn.connectAll;
	myUid = nil;
} {
	if(~scPreferredMidiUid.notNil) {
		if(MIDIClient.initialized.not) { MIDIClient.init(verbose: false) };
myInDevice = if(~scPreferredMidiUid.notNil) {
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
	if(myInDevice.isNil and: { ~scPreferredMidiLabel.notNil }) {
		myInDevice = MIDIClient.sources.detect { |src|
			((src.device ? "") ++ " " ++ (src.name ? "")).containsi(~scPreferredMidiLabel.asString)
		};
	};
	if(myInDevice.isNil) {
		myInDevice = MIDIClient.sources.detect { |src|
			var d = ((src.device ? "") ++ " " ++ (src.name ? "")).toLower;
			d.contains("loopmidi").not and: { d.contains("microsoft").not } and: { d.contains("wavetable").not }
		};
	};
	if(myInDevice.isNil) {
		myInDevice = MIDIClient.sources.detect { |src|
			((src.device ? "") ++ " " ++ (src.name ? "")).containsi("loopMIDI")
		};
	};
	if(myInDevice.isNil and: { MIDIClient.sources.notEmpty }) {
		myInDevice = MIDIClient.sources.first;
	};
	if(myInDevice.notNil) {
		try { MIDIIn.connect(0, myInDevice); } { MIDIIn.connectAll; };
		myUid = myInDevice.uid;
	} {
		MIDIIn.connectAll;
		myUid = nil;
	};
};

s.waitForBoot({
	var win, sliders, tabs, pages, pageButtons, updateGuiPage;
	var btnTrovao;

	~ccVals = (
		vol1: 0.38, lpf1: 4200, hpf1: 70, pan1: (0 - 0.2), min1: 24, max1: 84,
		vol2: 0.32, lpf2: 5500, hpf2: 140, pan2: 0.25, min2: 36, max2: 96,
		fxMix: 0.28, fxDecay: 3.2
	);

	~buses = IdentityDictionary.new;
	~ccVals.keysValuesDo { |k, v|
		~buses[k] = Bus.control(s, 1).set(v);
	};

	~masterBus = Bus.audio(s, 2);
	~synthGroup = Group.new(s);
	~fxGroup = Group.after(~synthGroup);

	// SynthDef 1: Mandacaru Teso (Corda seca sob tensão & percussão de espinho)
	SynthDef(\sertaoCorda, { |out=0, freq=220, gate=1, vel=0.7, vol=0.35, lpf=4200, hpf=70, pan=0.0|
		var env, pluck, exc, wood, sig, tension;
		env = EnvGen.kr(Env.adsr(0.002, 0.45, 0.28, 1.4), gate, doneAction: 2);
		tension = (freq * Line.kr(1.03, 1.0, 0.04)).clip(20, 8000);
		exc = Decay2.ar(Impulse.ar(0), 0.001, 0.035) * WhiteNoise.ar(1.2);
		pluck = Pluck.ar(exc, 1, 0.05, tension.reciprocal, 3.8, 0.45);
		wood = BPF.ar(exc * 0.4, (freq * 2.2).clip(80, 12000), 0.3) * 2.0;
		sig = pluck + wood + (SinOsc.ar(tension) * 0.2 * env);
		sig = HPF.ar(sig, hpf.clip(20, 2000));
		sig = RLPF.ar(sig, lpf.clip(80, 18000), 0.7);
		sig = LeakDC.ar(sig) * env * (vel.linlin(0, 1, 0.25, 1.0)) * vol;
		Out.ar(out, Pan2.ar(sig, pan.clip((0 - 1.0), 1.0)));
	}).add;

	// SynthDef 2: Mormaço Trêmulo (Miragem quente, difração cintilante & ardor)
	SynthDef(\sertaoMiragem, { |out=0, freq=440, gate=1, vel=0.7, vol=0.30, lpf=5500, hpf=140, pan=0.0|
		var env, flutter, shimmer, body, sig;
		env = EnvGen.kr(Env.adsr(0.18, 0.8, 0.65, 2.2), gate, doneAction: 2);
		flutter = SinOsc.kr(ExpRand(5.5, 9.2)).range(0.985, 1.015);
		shimmer = SinOsc.ar(freq * 3.01 * flutter) * (freq * 0.35 * EnvGen.kr(Env.perc(0.02, 0.6)));
		body = Saw.ar([freq * flutter, freq * 1.006 * flutter] + shimmer) * 0.25;
		body = body + (SinOsc.ar(freq * 0.5 * flutter) * 0.35);
		sig = MoogFF.ar(body.sum, lpf.clip(100, 18000), 1.4);
		sig = HPF.ar(sig, hpf.clip(20, 3000));
		sig = LeakDC.ar(sig) * env * (vel.linlin(0, 1, 0.3, 1.0)) * vol;
		Out.ar(out, Pan2.ar(sig, pan.clip((0 - 1.0), 1.0)));
	}).add;

	// SynthDef: Trovoada Seca Sertaneja (One-Shot percussivo no horizonte)
	SynthDef(\sertaoTrovao, { |out=0, amp=0.85, pan=0.0|
		var env, crack, rumble, boom, sig;
		env = EnvGen.kr(Env.perc(0.005, 4.2, 1, -4), doneAction: 2);
		crack = BPF.ar(WhiteNoise.ar, 1400, 0.4) * EnvGen.kr(Env.perc(0.001, 0.08)) * 3.5;
		rumble = BrownNoise.ar * EnvGen.kr(Env.perc(0.03, 3.8, 1, -2));
		rumble = RLPF.ar(rumble, Line.kr(380, 55, 3.2), 0.35);
		boom = SinOsc.ar(XLine.kr(85, 32, 1.8)) * EnvGen.kr(Env.perc(0.01, 2.5)) * 0.7;
		sig = (crack + (rumble * 1.8) + boom).tanh * amp * env;
		Out.ar(out, Pan2.ar(LeakDC.ar(sig), pan));
	}).add;

	// Master FX Chain (Cascalho Fervente & Convecção de Espaço)
	SynthDef(\sertaoMasterFx, { |inBus=0, out=0, fxMix=0.28, fxDecay=3.2|
		var dry, wet, sig;
		dry = In.ar(inBus, 2);
		wet = AllpassC.ar(dry, 0.2, [0.037, 0.051], fxDecay.clip(0.1, 8.0) * 0.4);
		wet = FreeVerb2.ar(wet[0], wet[1], 1.0, 0.88, 0.3);
		sig = (dry * (1.0 - fxMix)) + (wet * fxMix);
		Out.ar(out, Limiter.ar(LeakDC.ar(sig), 0.92));
	}).add;

	s.sync;

	~masterFx = Synth.tail(~fxGroup, \sertaoMasterFx, [
		\inBus, ~masterBus.index,
		\out, 0,
		\fxMix, ~buses[\fxMix].asMap,
		\fxDecay, ~buses[\fxDecay].asMap
	]);

	~notes = Array.fill(2, { Array.newClear(128) });

	MIDIdef.noteOn(\sertaoNoteOn, { |vel, num, chan, src|
		var vNorm = vel / 127.0;

		// Roteamento Zona 1 (Corda Seca)
		if(num >= ~ccVals[\min1] and: { num <= ~ccVals[\max1] }) {
			if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); };
			~notes[0][num] = Synth.head(~synthGroup, \sertaoCorda, [
				\out, ~masterBus.index,
				\freq, num.midicps,
				\vel, vNorm,
				\vol, ~buses[\vol1].asMap,
				\lpf, ~buses[\lpf1].asMap,
				\hpf, ~buses[\hpf1].asMap,
				\pan, ~buses[\pan1].asMap,
				\gate, 1
			]);
		};

		// Roteamento Zona 2 (Miragem Térmica)
		if(num >= ~ccVals[\min2] and: { num <= ~ccVals[\max2] }) {
			if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); };
			~notes[1][num] = Synth.head(~synthGroup, \sertaoMiragem, [
				\out, ~masterBus.index,
				\freq, num.midicps,
				\vel, vNorm,
				\vol, ~buses[\vol2].asMap,
				\lpf, ~buses[\lpf2].asMap,
				\hpf, ~buses[\hpf2].asMap,
				\pan, ~buses[\pan2].asMap,
				\gate, 1
			]);
		};
	}, srcID: myUid);

	MIDIdef.noteOff(\sertaoNoteOff, { |vel, num, chan, src|
		2.do { |z|
			if(~notes[z][num].notNil) {
				~notes[z][num].set(\gate, 0);
				~notes[z][num] = nil;
			};
		};
	}, srcID: myUid);

	MIDIdef.cc(\sertaoCC, { |val, ccNum|
		var norm = val / 127.0;
		switch(ccNum,
			~cc[\vol1], {
				var v = norm.linlin(0, 1, 0, 0.8);
				~ccVals[\vol1] = v; ~buses[\vol1].set(v);
				defer { if(sliders[\vol1].notNil) { sliders[\vol1].value = norm; }; };
			},
			~cc[\lpf1], {
				var v = norm.linexp(0, 1, 200, 16000);
				~ccVals[\lpf1] = v; ~buses[\lpf1].set(v);
				defer { if(sliders[\lpf1].notNil) { sliders[\lpf1].value = norm; }; };
			},
			~cc[\hpf1], {
				var v = norm.linexp(0, 1, 20, 1200);
				~ccVals[\hpf1] = v; ~buses[\hpf1].set(v);
				defer { if(sliders[\hpf1].notNil) { sliders[\hpf1].value = norm; }; };
			},
			~cc[\pan1], {
				var v = norm.linlin(0, 1, (0 - 1.0), 1.0);
				~ccVals[\pan1] = v; ~buses[\pan1].set(v);
				defer { if(sliders[\pan1].notNil) { sliders[\pan1].value = norm; }; };
			},
			~cc[\vol2], {
				var v = norm.linlin(0, 1, 0, 0.8);
				~ccVals[\vol2] = v; ~buses[\vol2].set(v);
				defer { if(sliders[\vol2].notNil) { sliders[\vol2].value = norm; }; };
			},
			~cc[\lpf2], {
				var v = norm.linexp(0, 1, 300, 18000);
				~ccVals[\lpf2] = v; ~buses[\lpf2].set(v);
				defer { if(sliders[\lpf2].notNil) { sliders[\lpf2].value = norm; }; };
			},
			~cc[\hpf2], {
				var v = norm.linexp(0, 1, 30, 1500);
				~ccVals[\hpf2] = v; ~buses[\hpf2].set(v);
				defer { if(sliders[\hpf2].notNil) { sliders[\hpf2].value = norm; }; };
			},
			~cc[\pan2], {
				var v = norm.linlin(0, 1, (0 - 1.0), 1.0);
				~ccVals[\pan2] = v; ~buses[\pan2].set(v);
				defer { if(sliders[\pan2].notNil) { sliders[\pan2].value = norm; }; };
			},
			~cc[\fxMix], {
				var v = norm.linlin(0, 1, 0, 0.85);
				~ccVals[\fxMix] = v; ~buses[\fxMix].set(v);
				defer { if(sliders[\fxMix].notNil) { sliders[\fxMix].value = norm; }; };
			},
			~cc[\fxDecay], {
				var v = norm.linlin(0, 1, 0.2, 7.5);
				~ccVals[\fxDecay] = v; ~buses[\fxDecay].set(v);
				defer { if(sliders[\fxDecay].notNil) { sliders[\fxDecay].value = norm; }; };
			}
		);
	}, srcID: myUid);

	// GUI Paginação Tátil (Qt Dark Caatinga Theme)
	defer {
		win = Window("CAATINGA // Mormaço & Trovoada", Rect(120, 120, 640, 390)).front;
		win.view.background = Color.fromHexString("#14110E");

		sliders = IdentityDictionary.new;
		tabs = View(win, Rect(15, 12, 610, 38));
		pages = Array.newClear(3);
		pageButtons = Array.newClear(3);

		// Painel 1: Corda Gretada (Mandacaru)
		pages[0] = CompositeView(win, Rect(15, 55, 610, 320)).visible_(true);
		// Painel 2: Miragem Térmica (Mormaço)
		pages[1] = CompositeView(win, Rect(15, 55, 610, 320)).visible_(false);
		// Painel 3: Master Convecção & Trovoada
		pages[2] = CompositeView(win, Rect(15, 55, 610, 320)).visible_(false);

		updateGuiPage = { |idx|
			3.do { |i|
				pages[i].visible = (i == idx);
				pageButtons[i].states = [
					[pageButtons[i].states[0][0],
					 if(i == idx) { Color.fromHexString("#FF7A29") } { Color.fromHexString("#A59682") },
					 if(i == idx) { Color.fromHexString("#2B1E14") } { Color.fromHexString("#1B1612") }]
				];
			};
		};

		["1: MANDACARU (CORDA)", "2: MORMAÇO (MIRAGEM)", "3: TROVOADA & FX"].do { |label, i|
			pageButtons[i] = Button(tabs, Rect(i * 203, 0, 198, 34))
			.states_([[label, Color.fromHexString("#A59682"), Color.fromHexString("#1B1612")]])
			.font_(Font("Helvetica-Bold", 11))
			.action_({ updateGuiPage.value(i) });
		};
		updateGuiPage.value(0);

		// ================= PÁGINA 1: MANDACARU =================
		StaticText(pages[0], Rect(10, 10, 580, 24))
		.string_("ZONA 1 — CORDA TESA SOB CALOR (PLUCK / CASCA GRETADA)")
		.stringColor_(Color.fromHexString("#E38C48")).font_(Font("Helvetica-Bold", 12));

		StaticText(pages[0], Rect(15, 45, 120, 18)).string_("VOLUME (CC 7)").stringColor_(Color.white);
		sliders[\vol1] = Slider(pages[0], Rect(15, 65, 260, 22))
		.value_(~ccVals[\vol1].linlin(0, 0.8, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, 0, 0.8);
			~ccVals[\vol1] = v; ~buses[\vol1].set(v);
		});

		StaticText(pages[0], Rect(315, 45, 120, 18)).string_("FILTRO LPF (CC 74)").stringColor_(Color.white);
		sliders[\lpf1] = Slider(pages[0], Rect(315, 65, 260, 22))
		.value_(~ccVals[\lpf1].explin(200, 16000, 0, 1))
		.action_({ |sl|
			var v = sl.value.linexp(0, 1, 200, 16000);
			~ccVals[\lpf1] = v; ~buses[\lpf1].set(v);
		});

		StaticText(pages[0], Rect(15, 115, 120, 18)).string_("CORTE HPF (CC 75)").stringColor_(Color.white);
		sliders[\hpf1] = Slider(pages[0], Rect(15, 135, 260, 22))
		.value_(~ccVals[\hpf1].explin(20, 1200, 0, 1))
		.action_({ |sl|
			var v = sl.value.linexp(0, 1, 20, 1200);
			~ccVals[\hpf1] = v; ~buses[\hpf1].set(v);
		});

		StaticText(pages[0], Rect(315, 115, 120, 18)).string_("PANORAMA (CC 10)").stringColor_(Color.white);
		sliders[\pan1] = Slider(pages[0], Rect(315, 135, 260, 22))
		.value_(~ccVals[\pan1].linlin((0 - 1.0), 1.0, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, (0 - 1.0), 1.0);
			~ccVals[\pan1] = v; ~buses[\pan1].set(v);
		});

		StaticText(pages[0], Rect(15, 195, 260, 20)).string_("FAIXA DE TECLAS (ZONA 1)").stringColor_(Color.fromHexString("#9C8E7D"));
		RangeSlider(pages[0], Rect(15, 220, 560, 26))
		.lo_(~ccVals[\min1] / 127.0).hi_(~ccVals[\max1] / 127.0)
		.action_({ |rs|
			~ccVals[\min1] = (rs.lo * 127).round;
			~ccVals[\max1] = (rs.hi * 127).round;
		});

		// ================= PÁGINA 2: MORMAÇO =================
		StaticText(pages[1], Rect(10, 10, 580, 24))
		.string_("ZONA 2 — MIRAGEM TÉRMICA ONDULANTE (RESSONÂNCIA & FLUTTER)")
		.stringColor_(Color.fromHexString("#F4B042")).font_(Font("Helvetica-Bold", 12));

		StaticText(pages[1], Rect(15, 45, 120, 18)).string_("VOLUME (CC 20)").stringColor_(Color.white);
		sliders[\vol2] = Slider(pages[1], Rect(15, 65, 260, 22))
		.value_(~ccVals[\vol2].linlin(0, 0.8, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, 0, 0.8);
			~ccVals[\vol2] = v; ~buses[\vol2].set(v);
		});

		StaticText(pages[1], Rect(315, 45, 120, 18)).string_("FILTRO LPF (CC 21)").stringColor_(Color.white);
		sliders[\lpf2] = Slider(pages[1], Rect(315, 65, 260, 22))
		.value_(~ccVals[\lpf2].explin(300, 18000, 0, 1))
		.action_({ |sl|
			var v = sl.value.linexp(0, 1, 300, 18000);
			~ccVals[\lpf2] = v; ~buses[\lpf2].set(v);
		});

		StaticText(pages[1], Rect(15, 115, 120, 18)).string_("CORTE HPF (CC 22)").stringColor_(Color.white);
		sliders[\hpf2] = Slider(pages[1], Rect(15, 135, 260, 22))
		.value_(~ccVals[\hpf2].explin(30, 1500, 0, 1))
		.action_({ |sl|
			var v = sl.value.linexp(0, 1, 30, 1500);
			~ccVals[\hpf2] = v; ~buses[\hpf2].set(v);
		});

		StaticText(pages[1], Rect(315, 115, 120, 18)).string_("PANORAMA (CC 23)").stringColor_(Color.white);
		sliders[\pan2] = Slider(pages[1], Rect(315, 135, 260, 22))
		.value_(~ccVals[\pan2].linlin((0 - 1.0), 1.0, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, (0 - 1.0), 1.0);
			~ccVals[\pan2] = v; ~buses[\pan2].set(v);
		});

		StaticText(pages[1], Rect(15, 195, 260, 20)).string_("FAIXA DE TECLAS (ZONA 2)").stringColor_(Color.fromHexString("#9C8E7D"));
		RangeSlider(pages[1], Rect(15, 220, 560, 26))
		.lo_(~ccVals[\min2] / 127.0).hi_(~ccVals[\max2] / 127.0)
		.action_({ |rs|
			~ccVals[\min2] = (rs.lo * 127).round;
			~ccVals[\max2] = (rs.hi * 127).round;
		});

		// ================= PÁGINA 3: TROVOADA & FX =================
		StaticText(pages[2], Rect(10, 10, 580, 24))
		.string_("AMBIÊNCIA DE CONVECÇÃO & IMPACTO DE TROVOADA")
		.stringColor_(Color.fromHexString("#FF5733")).font_(Font("Helvetica-Bold", 12));

		StaticText(pages[2], Rect(15, 45, 140, 18)).string_("REVERB MIX (CC 91)").stringColor_(Color.white);
		sliders[\fxMix] = Slider(pages[2], Rect(15, 65, 260, 22))
		.value_(~ccVals[\fxMix].linlin(0, 0.85, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, 0, 0.85);
			~ccVals[\fxMix] = v; ~buses[\fxMix].set(v);
		});

		StaticText(pages[2], Rect(315, 45, 140, 18)).string_("DECAY CALOR (CC 92)").stringColor_(Color.white);
		sliders[\fxDecay] = Slider(pages[2], Rect(315, 65, 260, 22))
		.value_(~ccVals[\fxDecay].linlin(0.2, 7.5, 0, 1))
		.action_({ |sl|
			var v = sl.value.linlin(0, 1, 0.2, 7.5);
			~ccVals[\fxDecay] = v; ~buses[\fxDecay].set(v);
		});

		btnTrovao = Button(pages[2], Rect(15, 125, 560, 120))
		.states_([
			["DISPARAR TROVOADA SECA (ESTALO & SUB-RUMBLE)", Color.white, Color.fromHexString("#6E2010")],
			["DISPARANDO TROVOADA...", Color.yellow, Color.fromHexString("#A82D13")]
		])
		.font_(Font("Helvetica-Bold", 14))
		.action_({
			Synth.head(~synthGroup, \sertaoTrovao, [
				\out, ~masterBus.index,
				\amp, 0.9,
				\pan, rrand((0 - 0.5), 0.5)
			]);
			AppClock.sched(0.25, {
				btnTrovao.value = 0;
				nil;
			});
		});

		StaticText(pages[2], Rect(15, 265, 560, 36))
		.string_("Controle ao vivo pronto: toques curtos produzem estalos secos de xique-xique; sustentação ativa mormaço cintilante; o botão acima evoca a súbita tempestade sertaneja.")
		.stringColor_(Color.fromHexString("#8F7E6B")).font_(Font("Helvetica-Oblique", 10));
	};
});
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// --- PAISAGEM SONORA: FORMAS ALVAS & TURÍBULOS CRISTALINOS ---
// Camada 1: \formasNuvens — Névoas brancas, incensos e vozes veladas flutuantes (coro espectral & turíbulos)
Ndef(\formasNuvens).fadeTime = 6.0;
Ndef(\formasNuvens, { |freq=110, amp=0.18, pan=0.0, vowel=0.5, breath=0.25, drift=0.12|
	var lfo, sub, body, f1, f2, f3, formants, vapor, sig;
	lfo = SinOsc.kr(drift * [1.0, 1.17]).range(0.985, 1.015);
	sub = SinOsc.ar([freq, freq * 1.004] * 0.5) * 0.45;
	body = (Saw.ar([freq, freq * 1.008] * lfo) * 0.4) + sub;

	// Formantes vocálicos aveludados ("vozes veladas, veludosas")
	f1 = LinExp.kr(vowel.clip(0, 1), 0, 1, 260, 680);
	f2 = LinExp.kr(vowel.clip(0, 1), 0, 1, 750, 1850);
	f3 = LinExp.kr(vowel.clip(0, 1), 0, 1, 2200, 3100);

	formants = BPF.ar(body, [f1, f2, f3], 0.16).sum * 2.8;
	vapor = BPF.ar(PinkNoise.ar(breath), SinOsc.kr(0.08).range(450, 2400), 0.3) * 1.8;

	sig = formants + vapor;
	sig = LeakDC.ar(sig).tanh;
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
}).play;

Ndef(\formasNuvens)[10] = \filter -> { |in|
	FreeVerb2.ar(in[0], in[1], 1.0, 0.92, 0.4)
};
Ndef(\formasNuvens)[11] = \filter -> { |in|
	CombL.ar(in, 1.2, [0.45, 0.62], 3.8)
};
Ndef(\formasNuvens).set(\wet10, 0.42, \wet11, 0.28);

Pbindef(\formasNuvensSeq,
	\dur, Pseq([6.0, 8.0, 7.0, 9.0], inf),
	\scale, Scale.lydian,
	\root, 4, // Mi Lídio límpido e transparente
	\octave, 3,
	\degree, Pseq([0, 2, 4, 6, 4, 2], inf),
	\vowel, Pwhite(0.2, 0.8, inf),
	\breath, Pwhite(0.18, 0.32, inf),
	\drift, Pwhite(0.08, 0.18, inf),
	\pan, Pwhite((0 - 0.4), 0.4, inf),
	\amp, 0.17
);
Ndef(\formasNuvens).quant = 1;
Ndef(\formasNuvens)[1] = \set -> Pbindef(\formasNuvensSeq);

// Camada 2: \turibuloCristal — Carrilhões translúcidos, gotas lunares e ressonância de cordas etéreas
Ndef(\turibuloCristal).fadeTime = 4.0;
Ndef(\turibuloCristal, { |freq=660, amp=0.14, pan=0.0, t_trig=1, decay=3.2, modIdx=0.65, shine=0.4|
	var env, trig, mod, bell, crystal, modes, exc, sig;
	trig = K2A.ar(t_trig);
	env = Decay2.ar(trig, 0.003, decay.clip(0.3, 6.0));

	// Modulação FM de vidro/prata
	mod = SinOsc.ar(freq * 3.1415) * (freq * modIdx * env);
	bell = SinOsc.ar([freq, freq * 1.002] + mod) * 0.55;

	// Excitação translúcida com DynKlank ("cristalinas, incensos")
	exc = Decay2.ar(trig, 0.001, 0.018) * WhiteNoise.ar(0.15);
	modes = DynKlank.ar(
		Ref([[1, 2.76, 5.4, 8.91], [0.6, 0.35, 0.2, 0.1], [decay, decay * 0.75, decay * 0.5, decay * 0.3]]),
		exc,
		freq
	);

	crystal = (bell + (modes * shine)).tanh;
	sig = LeakDC.ar(crystal);
	if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * env * amp;
}).play;

Ndef(\turibuloCristal)[10] = \filter -> { |in|
	var wet;
	wet = GVerb.ar(Mix(in), 180, 5.5, 0.75, 0.6, 15, 0, 0.7, 0.5);
	HPF.ar(wet, 140);
};
Ndef(\turibuloCristal).set(\wet10, 0.38);

Pbindef(\turibuloCristalSeq,
	\dur, Pwrand([0.75, 1.25, 1.75, 2.5, 3.25], [0.3, 0.25, 0.2, 0.15, 0.1], inf),
	\scale, Scale.lydian,
	\root, 4,
	\octave, Pwrand([5, 6, 7], [0.55, 0.35, 0.1], inf),
	\degree, Pseq([0, 1, 2, 4, 6, 7, 8, 11], inf),
	\decay, Pwhite(2.2, 4.5, inf),
	\modIdx, Pexprand(0.3, 1.1, inf),
	\shine, Pwhite(0.25, 0.65, inf),
	\pan, Pwhite((0 - 0.75), 0.75, inf),
	\amp, Pexprand(0.08, 0.14, inf),
	\t_trig, 1
);
Ndef(\turibuloCristal).quant = 1;
Ndef(\turibuloCristal)[1] = \set -> Pbindef(\turibuloCristalSeq);
)

// [Auto-Run: Live tweaks kept commented for manual evaluation]
// ;

