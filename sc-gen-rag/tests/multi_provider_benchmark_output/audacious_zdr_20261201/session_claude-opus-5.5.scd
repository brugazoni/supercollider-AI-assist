// PERFORMANCE BENCHMARK: Claude Opus 5.5 (openrouter:anthropic/claude-opus-5.5)
// Date: 2026-12-01T16:13:58.429408+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// === DELIRIO DE BRAS CUBAS: HIPOPOTAMO INVISIVEL NA PLANICIE DE GELO ===
// Laminas de gelo raspando cristal instavel, estalidos granulares que aceleram
// como cascos num espelho congelado, dissolvendo-se num sopro glacial harmonico.

// --- 1. Laminas de gelo raspando cristal instavel ---
Ndef(\iceBlades).fadeTime = 4;
Ndef(\iceBlades, { |freq=1800, amp=0.2, pan=0.0, cutoff=4200, rq=0.12, atk=0.05, rel=1.6, scrape=0.6, t_trig=1|
	var env, noise, rasp, modes, sig, gain;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -3), t_trig, doneAction: 0);
	gain = (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6);
	noise = WhiteNoise.ar * LFNoise2.kr(LFNoise1.kr(0.3).range(8, 40)).range(0.1, 1.0);
	rasp = BPF.ar(noise, (cutoff * LFNoise1.kr(3).range(0.7, 1.4)).clip(200, 16000), rq.clip(0.05, 1.0)) * gain;
	modes = Ringz.ar(rasp * 0.05,
		[freq, freq * 1.47, freq * 2.13, freq * 3.31] * LFNoise1.kr(0.7).range(0.985, 1.015),
		[0.4, 0.3, 0.2, 0.12]);
	modes = Mix(modes) / 4.sqrt;
	sig = (rasp * scrape) + ((modes * 2).tanh * (1 - scrape));
	sig = HPF.ar(sig, 400);
	sig = Pan2.ar(sig * env * amp, (pan + LFNoise1.kr(0.5).range(-0.3, 0.3)).clip(-1, 1));
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\iceBladesSeq,
	\dur, Pseq([2.5, 1.5, 3.0, 2.0, 4.0], inf),
	\freq, Pseq([1760, 2093, 1568, 2349, 1975], inf),
	\cutoff, Pexprand(2500, 7500, inf),
	\rq, Pwhite(0.08, 0.2, inf),
	\scrape, Pwhite(0.4, 0.8, inf),
	\atk, Pwhite(0.03, 0.4, inf),
	\rel, Pwhite(1.2, 3.0, inf),
	\amp, Pwhite(0.17, 0.22, inf),
	\pan, Pwhite(-0.6, 0.6, inf),
	\t_trig, 1
);
Ndef(\iceBlades).quant = 1;
Ndef(\iceBlades)[1] = \set -> Pbindef(\iceBladesSeq);

// --- 2. Estalidos granulares: cascos que aceleram no espelho congelado ---
Ndef(\frozenHooves).fadeTime = 3;
Ndef(\frozenHooves, { |freq=900, amp=0.2, pan=0.0, rate=3, accel=6, atk=0.001, rel=2.5, t_trig=1|
	var env, ramp, clickRate, trig, grains, sig;
	env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
	ramp = EnvGen.kr(Env([0, 1], [rel], 2), t_trig);
	clickRate = (rate * (1 + (ramp * accel))).clip(0.5, 60);
	trig = Impulse.ar(clickRate * LFNoise1.kr(4).range(0.8, 1.2)) + Dust.ar(clickRate * 0.5);
	grains = GrainSin.ar(2, trig, LFNoise1.kr(5).range(0.004, 0.02),
		TExpRand.ar(freq * 0.6, freq * 3.5, trig),
		TRand.ar(-0.9, 0.9, trig));
	sig = grains + (Pan2.ar(Ringz.ar(Decay.ar(trig, 0.002) * PinkNoise.ar, freq * 0.25, 0.08) * 0.4, pan));
	sig = HPF.ar(sig, 120);
	sig = (sig * 1.5).tanh;
	Limiter.ar(LeakDC.ar(sig * env * amp), 0.78, 0.01);
}).play;

Pbindef(\frozenHoovesSeq,
	\dur, Pseq([3.0, 2.0, 2.5, 4.0], inf),
	\freq, Pexprand(500, 1600, inf),
	\rate, Pwhite(1.5, 4.0, inf),
	\accel, Pwhite(3.0, 9.0, inf),
	\rel, Pkey(\dur) * 0.95,
	\amp, Pwhite(0.17, 0.23, inf),
	\pan, Pwhite(-0.5, 0.5, inf),
	\t_trig, 1
);
Ndef(\frozenHooves).quant = 1;
Ndef(\frozenHooves)[1] = \set -> Pbindef(\frozenHoovesSeq);

// --- 3. Sopro glacial harmonico: a monotona cancao da eternidade ---
Ndef(\eternityWind).fadeTime = 6;
Ndef(\eternityWind, { |freq=110, amp=0.18, pan=0.0, cutoff=1400, rq=0.06, atk=3.0, rel=8.0, t_trig=1|
	var env, noise, partials, sig, gain, n;
	n = 6;
	env = EnvGen.kr(Env.perc(atk, rel, 1, 0), t_trig, doneAction: 0);
	gain = (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6);
	noise = PinkNoise.ar * LFNoise2.kr(0.2).range(0.5, 1.0);
	partials = Array.fill(n, { |i|
		BPF.ar(noise,
			(freq * (i + 1) * LFNoise1.kr(0.05 + (i * 0.02)).range(0.995, 1.005)).clip(20, 16000),
			rq.clip(0.05, 1.0)) * (1 / (i + 1).sqrt)
	});
	sig = Splay.ar(partials, 0.8) * gain / n.sqrt;
	sig = sig + (HPF.ar(BPF.ar(WhiteNoise.ar ! 2, LFNoise1.kr(0.1).range(2500, 6000), 0.3), 1500) * 0.15);
	sig = LPF.ar(sig, cutoff.clip(200, 12000)) * 2;
	sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) };
	Limiter.ar(LeakDC.ar(sig * env * amp), 0.78, 0.01);
}).play;

Pbindef(\eternityWindSeq,
	\dur, Pseq([8, 10, 7, 9], inf),
	\freq, Pseq([110, 98, 82.41, 103.83], inf),
	\cutoff, Pwhite(900, 2600, inf),
	\rq, Pwhite(0.05, 0.1, inf),
	\atk, Pwhite(2.0, 4.0, inf),
	\rel, Pwhite(7.0, 11.0, inf),
	\amp, Pwhite(0.17, 0.21, inf),
	\pan, Pwhite(-0.3, 0.3, inf),
	\t_trig, 1
);
Ndef(\eternityWind).quant = 1;
Ndef(\eternityWind)[1] = \set -> Pbindef(\eternityWindSeq);

// --- Espaco: planicie de gelo infinito sob ceu cor de chumbo ---
Ndef(\iceBlades)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.6, 0.9, 0.4) };
Ndef(\iceBlades).set(\wet10, 0.4);
Ndef(\frozenHooves)[10] = \filter -> { |in| in + (CombC.ar(in, 0.5, [0.27, 0.31], 2.5) * 0.3) };
Ndef(\frozenHooves).set(\wet10, 0.35);
Ndef(\eternityWind)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.7, 0.95, 0.5) };
Ndef(\eternityWind).set(\wet10, 0.5);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// Cortico ao amanhecer -> pedreira em climax -> crepusculo portuario (sinos de bronze e mar no cais)
var dummy;
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// Madeira batida / roupa ensaboada contra pedra
SynthDef(\corticoRoupaBatida, { |out=0, freq=220, amp=0.2, pan=0, atk=0.002, rel=0.25, wet=0.5|
	var env, sig, body, slap;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -6), doneAction: 2);
	slap = BPF.ar(WhiteNoise.ar, (freq * 6).clip(40, 18000), 0.4) * 3;
	body = SinOsc.ar(freq * XLine.ar(1.6, 1, 0.03)) * 0.8;
	sig = (slap * wet) + body;
	sig = LPF.ar(sig, 5000).tanh * 0.8;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Marrao de aco contra granito (metal inarmonico)
SynthDef(\pedreiraMarrao, { |out=0, freq=1200, amp=0.2, pan=0, atk=0.001, rel=1.2|
	var env, sig, ratios, n;
	ratios = [1, 2.76, 5.4, 8.93];
	n = ratios.size;
	env = EnvGen.ar(Env.perc(atk, rel, 1, -5), doneAction: 2);
	sig = Mix.fill(n, { |i| SinOsc.ar((freq * ratios[i]).clip(40, 18000)) * EnvGen.ar(Env.perc(0.001, rel / (i + 1))) }) / n.sqrt;
	sig = sig + (HPF.ar(WhiteNoise.ar, 3000) * EnvGen.ar(Env.perc(0.001, 0.02)) * 0.6);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Dinamite surda / Sino de bronze (modo via 'bell')
SynthDef(\portoBronzeEstrondo, { |out=0, freq=110, amp=0.2, pan=0, atk=0.005, rel=4.0, bell=0|
	var env, boom, bronze, sig, partials;
	partials = [0.5, 1, 1.19, 1.56, 2, 2.51, 3.01];
	env = EnvGen.ar(Env.perc(atk, rel, 1, -4), doneAction: 2);
	boom = SinOsc.ar(freq * XLine.ar(3, 0.5, 0.4)) + (LPF.ar(BrownNoise.ar, 300) * 1.5);
	boom = (boom * 2).tanh * 0.7;
	bronze = Klank.ar(`[partials, [1, 0.8, 0.6, 0.5, 0.4, 0.3, 0.2], [6, 4, 3, 2.5, 2, 1.5, 1]],
		Impulse.ar(0) * 0.3, freq) * 0.6;
	sig = SelectX.ar(bell.clip(0, 1), [boom, bronze]);
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Bicas d'agua jorrando -> mar no cais
Ndef(\corticoBicasMar, { |amp=0.18, water=1.0, sea=0.0|
	var bicas, mar, sig;
	bicas = Mix.fill(4, { |i|
		RLPF.ar(Dust.ar(30 + (i * 15)), LFNoise1.kr(8 + i).range(900, 3800).clip(40, 18000), 0.08) * 1.5
	}) + (BPF.ar(PinkNoise.ar, 1800, 0.5) * 0.3);
	mar = LPF.ar(BrownNoise.ar, LFNoise1.kr(0.15).range(250, 900).clip(40, 18000)) * SinOsc.kr(0.11).range(0.2, 1.0);
	mar = mar + (HPF.ar(Dust.ar(12), 4000) * 0.4);
	sig = (bicas * water) + (mar * sea * 1.6);
	[sig, DelayC.ar(sig, 0.03, 0.017)] * amp;
});

// Rumor de vozes e pregoes (formantes murmurados)
Ndef(\corticoVozesRumor, { |amp=0.0|
	var src, sig;
	src = Saw.ar(LFNoise1.kr([3, 4.1]).range(140, 260)) * LFNoise1.kr([2, 2.7]).range(0, 1);
	sig = BPF.ar(src, LFNoise1.kr([1.3, 1.7]).range(500, 1400).clip(40, 18000), 0.15) * 3;
	sig * amp;
});

Ndef(\pieceMix_cortico, { |wet=0.3|
	var sig, verb;
	sig = In.ar(~synthBus, 2) + Ndef.ar(\corticoBicasMar, 2) + Ndef.ar(\corticoVozesRumor, 2);
	verb = FreeVerb2.ar(sig[0], sig[1], wet, 0.85, 0.4);
	sig = Compander.ar(verb, verb, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play(0);

Tdef(\pieceScore_cortico, {
	s.sync;
	Ndef(\corticoBicasMar).fadeTime = 3.0;
	Ndef(\corticoVozesRumor).fadeTime = 3.0;

	// I. Despertar liquido
	Pbindef(\corticoRoupaSeq, \instrument, \corticoRoupaBatida, \out, ~synthBus,
		\dur, Pseq([0.5, 0.25, 0.25, 1.0], inf), \freq, Pseq([140, 180, 160, 120], inf),
		\amp, Pseq([0.22, 0.12, 0.15, 0.2], inf), \pan, Pwhite(-0.5, 0.5), \rel, 0.3).play;
	Ndef(\corticoVozesRumor).set(\amp, 0.06);
	8.wait;

	// II. Climax polirritmico: dinamite e marroes
	Ndef(\corticoVozesRumor).set(\amp, 0.1);
	Pbindef(\corticoRoupaSeq, \dur, Pseq([0.25, 0.25, 0.125, 0.125, 0.25], inf));
	Pbindef(\pedreiraMarraoSeq, \instrument, \pedreiraMarrao, \out, ~synthBus,
		\dur, Pseq([1/3, 1/3, 1/3, 2/3], inf), \freq, Pseq([1200, 1500, 1350, 1800], inf),
		\amp, Pwhite(0.1, 0.17), \pan, Pwhite(-0.7, 0.7), \rel, 0.9).play;
	Pbindef(\portoBronzeSeq, \instrument, \portoBronzeEstrondo, \out, ~synthBus,
		\dur, Pseq([2.5, 1.5, 3], inf), \freq, 45, \bell, 0, \amp, 0.24, \rel, 2.5, \pan, Pwhite(-0.3, 0.3)).play;
	10.wait;

	// III. Epilogo noturno: bronze e mar no cais
	Pbindef(\corticoRoupaSeq).stop;
	Pbindef(\pedreiraMarraoSeq).stop;
	Ndef(\corticoVozesRumor).set(\amp, 0.0);
	Ndef(\corticoBicasMar).set(\water, 0.1, \sea, 1.0);
	Ndef(\pieceMix_cortico).set(\wet, 0.6);
	Pbindef(\portoBronzeSeq, \dur, Pseq([3, 4], inf), \freq, Pseq([196, 146.83, 174.61], inf),
		\bell, 1, \amp, 0.2, \rel, 6, \atk, 0.002);
	12.wait;

	Pbindef(\portoBronzeSeq).stop;
	Ndef(\corticoBicasMar).clear(6);
	Ndef(\corticoVozesRumor).clear(6);
	6.wait;
	Ndef(\pieceMix_cortico).clear(8);
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
// CAATINGA: corda ressecada (zone1), miragem termica (zone2), trovoada seca (pad trigger)
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92, mirage: 1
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
    ~ccVals = (vol1: 0.35, lpf1: 3500, hpf1: 60, pan1: 0.0, min1: 24, max1: 84,
        vol2: 0.30, lpf2: 4500, hpf2: 120, pan2: 0.0, min2: 36, max2: 96,
        fxMix: 0.25, fxDecay: 2.5, mirage: 0.4, press: 0.0);
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: corda ressecada e estaladica sob tensao
    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0|
        var env, exc, str, crackle, sig;
        env = EnvGen.kr(Env.adsr(0.002, 0.4, 0.5, 0.6), gate, doneAction: 2);
        exc = WhiteNoise.ar * EnvGen.ar(Env.perc(0.001, 0.02));
        str = Pluck.ar(exc + (Dust.ar(30) * 0.3), Impulse.kr(0), 0.05, freq.reciprocal, 3.5, 0.35);
        str = str + (Pluck.ar(exc, Impulse.kr(0), 0.05, (freq * 1.004).reciprocal, 2.5, 0.5) * 0.6);
        crackle = BPF.ar(Dust2.ar(45 * vel + 5), 3200, 0.4) * 2.5 * EnvGen.kr(Env.perc(0.001, 1.2));
        sig = ((str * 2.2) + crackle).tanh * 0.5;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.6);
        sig = HPF.ar(sig, hpf.clip(40, 18000));
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1, 1)));
    }).add;

    // Zone 2: miragem termica cintilante (mod wheel + aftertouch)
    SynthDef(\zone2Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0, mirage=0.4, press=0.0|
        var env, shimmer, wob, oscs, sig;
        env = EnvGen.kr(Env.adsr(0.8, 0.5, 0.8, 2.5), gate, doneAction: 2);
        shimmer = (mirage + press).clip(0, 1.5);
        wob = LFNoise2.kr([3.1, 4.7, 6.3]) * shimmer * 0.012;
        oscs = [SinOsc.ar(freq * (1 + wob[0])), LFTri.ar(freq * 2.002 * (1 + wob[1])) * 0.4,
            SinOsc.ar(freq * 3.01 * (1 + wob[2])) * 0.25];
        sig = oscs.sum / 3.sqrt;
        sig = sig * (1 - (shimmer * 0.4) + (LFNoise1.kr(9) * shimmer * 0.4));
        sig = sig + (BPF.ar(PinkNoise.ar, (freq * 4).clip(40, 18000), 0.2) * shimmer * 0.8);
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.5);
        sig = HPF.ar(sig, hpf.clip(40, 18000)) * 0.6;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, Pan2.ar(sig, (pan + (SinOsc.kr(0.2) * shimmer * 0.3)).clip(-1, 1)));
    }).add;

    // Trovoada seca explosiva (one-shot)
    SynthDef(\caatingaTrovao, { |out=0, vel=0.8, vol=0.5|
        var env, crack, rumble, sig;
        env = EnvGen.kr(Env.perc(0.003, 4.5, 1, -5), doneAction: 2);
        crack = HPF.ar(WhiteNoise.ar, 1800) * EnvGen.ar(Env.perc(0.001, 0.12)) * 1.5;
        rumble = LPF.ar(BrownNoise.ar * (1 + (Dust.kr(14) * 3)), XLine.kr(900, 70, 3.5)) * 3;
        sig = ((crack + rumble) * 1.5).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol;
        Out.ar(out, [DelayN.ar(sig, 0.05, 0.013), sig]);
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, wet;
        sig = In.ar(inBus, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1.0, (fxDecay / 6).clip(0.1, 0.98), 0.5);
        wet = wet + CombC.ar(sig, 0.4, [0.29, 0.37], fxDecay.clip(0.1, 10)) * 0.3;
        sig = XFade2.ar(sig, wet, (fxMix.clip(0, 1) * 2) - 1);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [\inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap]);
    ~notes = Array.fill(2, { Array.newClear(128) });

    ~fireThunder = { |v=0.9|
        Synth(\caatingaTrovao, [\out, ~masterBus.index, \vel, v, \vol, 0.55], ~synthGroup);
    };

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var z, def, v, args;
        v = vel / 127;
        if(chan == 9 or: { num < 24 }) {
            ~fireThunder.(v);
        } {
            z = if((num >= ~ccVals[\min2]) and: { num > ~ccVals[\max1] }) { 1 } { 0 };
            def = [\zone1Voice, \zone2Voice][z];
            if(~notes[z][num].notNil) { ~notes[z][num].release; };
            args = [\out, ~masterBus.index, \freq, num.midicps, \vel, v,
                \vol, ~buses[("vol" ++ (z + 1)).asSymbol].asMap,
                \lpf, ~buses[("lpf" ++ (z + 1)).asSymbol].asMap,
                \hpf, ~buses[("hpf" ++ (z + 1)).asSymbol].asMap,
                \pan, ~buses[("pan" ++ (z + 1)).asSymbol].asMap];
            if(z == 1) { args = args ++ [\mirage, ~buses[\mirage].asMap, \press, ~buses[\press].asMap]; };
            ~notes[z][num] = Synth(def, args, ~synthGroup);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        2.do { |z| if(~notes[z][num].notNil) { ~notes[z][num].release; ~notes[z][num] = nil; }; };
    }, srcID: ~myUid);

    MIDIdef.touch(\designTouch, { |val| ~buses[\press].set(val / 127); }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum|
        var key, n, v;
        key = ~cc.findKeyForValue(ccNum);
        if(key.notNil) {
            n = val / 127;
            v = switch(key,
                \lpf1, { n.linexp(0, 1, 200, 12000) }, \lpf2, { n.linexp(0, 1, 200, 12000) },
                \hpf1, { n.linexp(0, 1, 40, 2000) }, \hpf2, { n.linexp(0, 1, 40, 2000) },
                \pan1, { (n * 2) - 1 }, \pan2, { (n * 2) - 1 },
                \fxDecay, { n.linlin(0, 1, 0.2, 8) },
                \vol1, { n * 0.8 }, \vol2, { n * 0.8 },
                { n });
            ~ccVals[key] = v;
            ~buses[key].set(v);
            defer { if(~sliders.notNil and: { ~sliders[key].notNil }) { ~sliders[key][1].value_(v) }; };
        };
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var specs, pageNames, pages, x;
        ~sliders = IdentityDictionary.new;
        ~mainWin = Window("Caatinga - Corda, Miragem, Trovoada", Rect(100, 100, 620, 360)).front;
        ~mainWin.background = Color.fromHexString("#1A1A24");
        specs = [
            [[\vol1, "Vol 1 (CC 7)", 0.0, 0.8], [\lpf1, "LPF 1 (CC 74)", 200, 12000], [\hpf1, "HPF 1 (CC 75)", 40, 2000], [\pan1, "Pan 1 (CC 10)", -1, 1]],
            [[\vol2, "Vol 2 (CC 20)", 0.0, 0.8], [\lpf2, "LPF 2 (CC 21)", 200, 12000], [\hpf2, "HPF 2 (CC 22)", 40, 2000], [\pan2, "Pan 2 (CC 23)", -1, 1], [\mirage, "Miragem (CC 1)", 0, 1]],
            [[\fxMix, "FX Mix (CC 91)", 0, 1], [\fxDecay, "FX Decay (CC 92)", 0.2, 8]]
        ];
        pageNames = ["Corda Seca", "Miragem", "Ceu / FX"];
        pages = specs.collect({ |page, pIdx|
            var v = CompositeView(~mainWin, Rect(10, 50, 600, 300)).visible_(pIdx == 0);
            page.do({ |sp, i|
                var key = sp[0], lo = sp[2], hi = sp[3], st, sl, nb;
                st = StaticText(v, Rect(10, 10 + (i * 50), 140, 20)).string_(sp[1]).stringColor_(Color.fromHexString("#E8C070"));
                sl = Slider(v, Rect(150, 10 + (i * 50), 360, 22)).value_(~ccVals[key].linlin(lo, hi, 0, 1));
                nb = NumberBox(v, Rect(520, 10 + (i * 50), 70, 22)).value_(~ccVals[key]);
                sl.action = { |me|
                    var val = me.value.linlin(0, 1, lo, hi);
                    ~ccVals[key] = val; ~buses[key].set(val); nb.value_(val.round(0.001));
                };
                ~sliders[key] = [sl, nb];
            });
            v;
        });
        pageNames.do({ |nm, i|
            Button(~mainWin, Rect(10 + (i * 120), 10, 110, 28))
                .states_([[nm, Color.white, Color.fromHexString("#5A3A20")]])
                .action_({ pages.do({ |p, j| p.visible_(i == j) }); });
        });
        Button(~mainWin, Rect(440, 10, 170, 28))
            .states_([["TROVOADA!", Color.black, Color.fromHexString("#E0A030")]])
            .action_({ ~fireThunder.(0.95); });
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Formas alvas: nevoas brancas, carrilhoes translucidos, ressonancias graves subterraneas
Ndef(\albaNevoa).fadeTime = 4.0;
Ndef(\albaNevoa, { |freq=196, cutoff=2400, rq=0.25, amp=0.18, pan=0.0, atk=0.01, rel=5.0, detune=1.003, drone=0.5, t_trig=1|
    var env, mod, bell, mist, sub, partials, amps, sig, rqc, gain;
    rqc = rq.clip(0.05, 0.9);
    gain = (1 / rqc.sqrt).clip(1, 6);
    env = EnvGen.kr(Env.perc(atk, rel, 1, -5), t_trig, doneAction: 0);
    mod = LFNoise1.kr(0.15).range(0.997, 1.003);
    partials = [1, 2.76, 5.4, 8.93];
    amps = [0.5, 0.3, 0.2, 0.12];
    bell = Mix.fill(4, { |k|
        SinOsc.ar([freq * partials[k] * mod, freq * partials[k] * detune], 0, amps[k])
    }) / 2.sqrt;
    bell = bell * env;
    mist = BPF.ar(PinkNoise.ar([1, 1]), (cutoff * LFNoise1.kr([0.07, 0.09]).range(0.7, 1.3)).clip(80, 12000), rqc) * gain * 0.25;
    mist = mist * LFNoise1.kr(0.05).range(0.3, 1.0);
    sub = SinOsc.ar([freq * 0.25, freq * 0.25 * detune] * LFNoise1.kr(0.03).range(0.995, 1.005), 0, 0.5);
    sub = (sub + RLPF.ar(Saw.ar(freq * 0.125 * [1, detune]), 180, 0.3) * 0.2) * drone;
    sig = (bell + mist + sub) / 3.sqrt;
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan) } { Pan2.ar(sig, pan) } * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\albaNevoaSeq,
    \dur, Pwhite(1.5, 4.5, inf),
    \freq, Pxrand([196, 220, 261.63, 293.66, 329.63, 392.0, 440.0], inf),
    \cutoff, Pwhite(1200, 5200, inf),
    \rq, Pwhite(0.15, 0.4, inf),
    \rel, Pwhite(3.5, 8.0, inf),
    \pan, Pwhite(-0.5, 0.5, inf),
    \amp, 0.18,
    \t_trig, 1
);
Ndef(\albaNevoa)[1] = \set -> Pbindef(\albaNevoaSeq);

Ndef(\albaNevoa)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.6, 0.9, 0.4) };
Ndef(\albaNevoa).set(\wet10, 0.45);
Ndef(\albaNevoa)[11] = \filter -> { |in| CombC.ar(in, 1.0, [0.41, 0.53], 6) * 0.5 };
Ndef(\albaNevoa).set(\wet11, 0.2);
Ndef(\albaNevoa)[12] = \filter -> { |in| GVerb.ar(Mix(in), 40, 8, 0.5, 0.5, 15, 0, 0.5, 0.4) * 0.5 };
Ndef(\albaNevoa).set(\wet12, 0.15);
)

// --- LIVE CODING TWEAKS ---
// Ndef(\albaNevoa).xset(\detune, 1.012); // micro-afinacoes colidindo, batimentos fortes
// Ndef(\albaNevoa).xset(\detune, 1.003); // revert
// Ndef(\albaNevoa).xset(\drone, 1.0); // subterraneo mais presente
// Ndef(\albaNevoa).xset(\drone, 0.5); // revert
// Ndef(\albaNevoa).xset(\atk, 0.5); // carrilhoes velados, ataque suave
// Ndef(\albaNevoa).xset(\atk, 0.01); // revert
// Pbindef(\albaNevoaSeq, \dur, Pwhite(0.3, 1.2, inf)); // chuva de brilhos errantes
// Pbindef(\albaNevoaSeq, \dur, Pwhite(1.5, 4.5, inf)); // revert
// Pbindef(\albaNevoaSeq, \freq, Pxrand([392, 523.25, 587.33, 659.25, 783.99], inf)); // luares altos
// Pbindef(\albaNevoaSeq, \freq, Pxrand([196, 220, 261.63, 293.66, 329.63, 392.0, 440.0], inf)); // revert
// Pbindef(\albaNevoaSeq, \cutoff, Pwhite(300, 900, inf)); // neblina escura
// Pbindef(\albaNevoaSeq, \cutoff, Pwhite(1200, 5200, inf)); // revert
// Pbindef(\albaNevoaSeq, \rq, 0.06); // nevoa assobiante estreita
// Pbindef(\albaNevoaSeq, \rq, Pwhite(0.15, 0.4, inf)); // revert
// Pbindef(\albaNevoaSeq, \rel, Pwhite(9.0, 14.0, inf)); // ressonancias infinitas
// Pbindef(\albaNevoaSeq, \rel, Pwhite(3.5, 8.0, inf)); // revert
// Pbindef(\albaNevoaSeq, \pan, Pseq([-0.8, 0.8], inf)); // carrilhoes alternando lados
// Pbindef(\albaNevoaSeq, \pan, Pwhite(-0.5, 0.5, inf)); // revert
// Pbindef(\albaNevoaSeq, \amp, 0.12); // distante
// Pbindef(\albaNevoaSeq, \amp, 0.18); // revert
// Ndef(\albaNevoa).set(\wet10, 0.8); // incenso denso
// Ndef(\albaNevoa).set(\wet11, 0.5); // ecos de turibulo
// Ndef(\albaNevoa).set(\wet12, 0.5); // catedral de neve
// Ndef(\albaNevoa).set(\wet10, 0.7, \wet12, 0.4); Ndef(\albaNevoa).xset(\detune, 1.008, \drone, 0.9); // cena: santas vaporosas
// Ndef(\albaNevoa).set(\wet10, 0, \wet11, 0, \wet12, 0); // dry
// Ndef(\albaNevoa).set(\wet10, 0.45, \wet11, 0.2, \wet12, 0.15); // revert fx

