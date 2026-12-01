// PERFORMANCE BENCHMARK: Claude Sonnet 5.5 (openrouter:anthropic/claude-sonnet-5.5)
// Date: 2026-12-01T16:13:58.428909+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// === PLANICIE DE GELO: hipopotamo invisivel galopando sobre espelho congelado ===

// Vento glacial: monotona cancao da eternidade, sopro harmonico
Ndef(\glacialWind).fadeTime = 4;
Ndef(\glacialWind, { |freq=196, amp=0.18, pan=0.0, cutoff=1400, rq=0.2, atk=1.5, rel=6, t_trig=1|
	var env, noise, wind, harm, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.05, 6), rel.clip(0.2, 12)), t_trig, doneAction: 0);
	noise = PinkNoise.ar(0.5) + (WhiteNoise.ar(0.1));
	wind = BPF.ar(noise, (cutoff * LFNoise1.kr(0.13).range(0.6, 1.5)).clip(80, 9000), rq.clip(0.05, 1.0));
	wind = wind * (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6) * 0.6;
	harm = Mix.fill(4, { |i|
		SinOsc.ar(freq * (i + 1) * LFNoise1.kr(0.2 + (i * 0.05)).range(0.995, 1.005), 0, 0.5 / (i + 1))
	}) / 4.sqrt;
	harm = harm * SinOsc.kr(0.07).range(0.3, 1.0);
	sig = (wind + harm) * env.max(0.35);
	sig = Pan2.ar(sig, pan + LFNoise1.kr(0.1).range(-0.3, 0.3));
	Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Ndef(\glacialWind)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.5, 0.9, 0.3)
};
Ndef(\glacialWind).set(\wet10, 0.4);

Pbindef(\glacialWindSeq,
	\dur, Pseq([8, 10, 7, 12], inf),
	\freq, Pseq([196, 293.66, 233.08, 174.61], inf),
	\cutoff, Pseq([1100, 1800, 900, 1500], inf),
	\rq, Pwhite(0.15, 0.35, inf),
	\atk, Pwhite(1.5, 3.5, inf),
	\rel, Pwhite(5, 9, inf),
	\amp, Pwhite(0.16, 0.22, inf),
	\pan, Pwhite(-0.4, 0.4, inf),
	\t_trig, 1
);
Ndef(\glacialWind).quant = 1;
Ndef(\glacialWind)[1] = \set -> Pbindef(\glacialWindSeq);

// Laminas de gelo raspando num cristal instavel
Ndef(\iceBlades).fadeTime = 2;
Ndef(\iceBlades, { |freq=2800, amp=0.2, pan=0.0, cutoff=5000, rq=0.3, atk=0.08, rel=0.9, t_trig=1|
	var env, scrape, modes, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.005, 2), rel.clip(0.05, 4), 1, 2), t_trig, doneAction: 0);
	scrape = HPF.ar(WhiteNoise.ar(0.5) * LFNoise2.kr(40).range(0.2, 1.0), 2500);
	scrape = RLPF.ar(scrape, (cutoff * LFNoise1.kr(3).range(0.6, 1.3)).clip(1000, 12000), rq.clip(0.05, 1.0));
	modes = DynKlank.ar(
		Ref([[1, 1.47, 2.09, 2.86, 3.93], [1, 0.6, 0.4, 0.25, 0.15], [0.8, 0.6, 0.5, 0.4, 0.3]]),
		scrape * 0.15,
		freq * LFNoise1.kr(2).range(0.98, 1.02)
	);
	modes = modes * 3;
	sig = (modes + (scrape * 0.3)) * env;
	sig = Pan2.ar(sig.tanh, pan);
	Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Ndef(\iceBlades)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.6, 0.85, 0.25)
};
Ndef(\iceBlades).set(\wet10, 0.35);

Pbindef(\iceBladesSeq,
	\dur, Pseq([3, 2.5, 4, 1.5, 3.5], inf),
	\freq, Pexprand(1800, 4800, inf),
	\cutoff, Pwhite(3500, 8000, inf),
	\rq, Pwhite(0.2, 0.5, inf),
	\atk, Pwhite(0.05, 0.4, inf),
	\rel, Pwhite(0.6, 1.8, inf),
	\amp, Pwhite(0.16, 0.22, inf),
	\pan, Pwhite(-0.8, 0.8, inf),
	\t_trig, 1
);
Ndef(\iceBlades).quant = 1;
Ndef(\iceBlades)[1] = \set -> Pbindef(\iceBladesSeq);

// Cascos num espelho congelado: estalidos granulares que aceleram e se dissolvem
Ndef(\iceHooves).fadeTime = 2;
Ndef(\iceHooves, { |freq=1800, amp=0.2, pan=0.0, cutoff=3000, rq=0.25, atk=0.001, rel=0.12, t_trig=1|
	var env, click, body, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.0005, 0.05), rel.clip(0.02, 1.0), 1, -6), t_trig, doneAction: 0);
	click = Decay2.ar(K2A.ar(t_trig), 0.0005, 0.01) * WhiteNoise.ar;
	body = SinOsc.ar(freq * 0.08 * Line.kr(1.2, 0.9, 0.1), 0, 0.5) * env;
	click = BPF.ar(click, freq.clip(300, 10000), rq.clip(0.05, 1.0)) * (1 / rq.clip(0.05, 1.0).sqrt).clip(1, 6);
	sig = (click * 1.5) + body + (Ringz.ar(click, freq * 1.5, 0.08) * 0.15);
	sig = Pan2.ar((sig * env.max(0.2)).tanh, pan);
	Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Ndef(\iceHooves)[10] = \filter -> { |in|
	FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.45, 0.8, 0.4)
};
Ndef(\iceHooves).set(\wet10, 0.3);

// Gestos que aceleram (dur decrescente) e se dissolvem com resto/silencio
Pbindef(\iceHoovesSeq,
	\dur, Pseq([0.5, 0.45, 0.4, 0.34, 0.28, 0.22, 0.17, 0.13, 0.1, 0.08, 0.06, 0.05, Rest(3), 0.7, 0.5, 0.3, Rest(5)], inf),
	\freq, Pexprand(900, 4200, inf),
	\rq, Pwhite(0.15, 0.5, inf),
	\rel, Pwhite(0.05, 0.2, inf),
	\amp, Pwhite(0.16, 0.24, inf),
	\pan, Pwhite(-0.7, 0.7, inf),
	\t_trig, 1
);
Ndef(\iceHooves).quant = 1;
Ndef(\iceHooves)[1] = \set -> Pbindef(\iceHoovesSeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
// Cortico ao amanhecer -> pedreira -> porto crepuscular
var tdefDummy;

if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// Gota/bica de agua e roupa batida: pluck de madeira molhada
SynthDef(\corticoBica, { |out=0, freq=900, amp=0.2, pan=0, atk=0.005, rel=0.4, glide=1.8|
	var env, sig, n;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.2), rel.clip(0.05, 3), 1, -4), doneAction: 2);
	n = 3;
	sig = Mix.fill(n, { |i|
		SinOsc.ar(freq * (1 + (i * 0.51)) * XLine.kr(1, glide, 0.12), 0, 0.5 / (i + 1))
	}) / n.sqrt;
	sig = sig * 2.5;
	sig = BPF.ar(sig, (freq * 1.5).clip(40, 18000), 0.4) * 2;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Bater ritmado de roupa e marroes de aco
SynthDef(\corticoMarrao, { |out=0, freq=1800, amp=0.2, pan=0, atk=0.001, rel=0.5, wood=0.5|
	var env, click, ring, thud, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.0005, 0.05), rel.clip(0.05, 3), 1, -5), doneAction: 2);
	click = WhiteNoise.ar * EnvGen.ar(Env.perc(0.0005, 0.02));
	thud = SinOsc.ar(freq * 0.1 * XLine.kr(1.5, 1, 0.05)) * wood;
	ring = Klank.ar(`[[freq, freq * 2.76, freq * 5.4], [0.5, 0.3, 0.2], [0.6, 0.4, 0.2]], click * 0.3);
	sig = (ring * 2.5) + thud + (BPF.ar(click, freq.clip(40, 18000), 0.3) * 2);
	sig = sig.tanh * 0.8;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Sino de bronze
SynthDef(\corticoSino, { |out=0, freq=220, amp=0.2, pan=0, atk=0.005, rel=6, bright=1.0|
	var env, sig, parts;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 1), rel.clip(0.5, 12), 1, -3), doneAction: 2);
	parts = [0.5, 1, 1.19, 1.56, 2, 2.51, 3.01, 4.1];
	sig = Mix.fill(8, { |i|
		SinOsc.ar(freq * parts[i] * (1 + (i * 0.0007)), 0, (1 / (i + 1)) * (bright.clip(0.3, 2) ** (i * 0.2)))
	}) / 8.sqrt;
	sig = sig * 2.2;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Textura 1: murmurio de vozes, bicas, mar
Ndef(\corticoManha, {
	var voices, water, rumble, sig, swell;
	swell = SinOsc.kr(0.07).range(0.4, 1.0);
	voices = BPF.ar(PinkNoise.ar(0.5), [420, 780, 1250], [0.3, 0.25, 0.2]).sum * 0.6;
	voices = voices * LFNoise1.kr(3).range(0.3, 1);
	water = HPF.ar(BPF.ar(WhiteNoise.ar(0.2), 3200, 0.5), 1200) * LFNoise1.kr(7).range(0.2, 1);
	rumble = LPF.ar(BrownNoise.ar(0.5), 160) * Line.kr(0.3, 1.0, 20);
	sig = (voices * 0.5 * swell) + (water * 0.35) + (rumble * 0.4);
	Splay.ar([sig, DelayC.ar(sig, 0.05, 0.021), sig * 0.8]) * 0.5;
});

// Textura 2: mar no cais
Ndef(\corticoMar, {
	var wave, sig, lfo;
	lfo = SinOsc.kr(0.11).range(0.15, 1);
	wave = LPF.ar(PinkNoise.ar(0.6), 700 * lfo + 150) * lfo;
	sig = wave + (SinOsc.ar([55, 55.4], 0, 0.06) * lfo);
	sig * 0.5;
});

Ndef(\pieceMix_cortico, {
	var in, tex, sig, wet;
	in = In.ar(~synthBus, 2);
	tex = Ndef.ar(\corticoManha, 2) * 0.5 + (Ndef.ar(\corticoMar, 2) * 0.55);
	sig = in + tex;
	wet = GVerb.ar(Mix(sig) * 0.4, 40, 2.5, 0.6, 0.5, 15, 0, 0.7, 0.5, 60);
	sig = sig + (wet * 0.25);
	sig = Compander.ar(sig, sig, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play(0);

Ndef(\safetyLimiter, {
	var s2 = In.ar(0, 2);
	ReplaceOut.ar(0, Limiter.ar(s2, 0.9, 0.01));
});

Tdef(\masterScore, {
	s.sync;
	Ndef(\corticoManha).fadeTime = 3.0;
	Ndef(\corticoMar).fadeTime = 4.0;

	// Secao 1: despertar liquido
	Pbindef(\corticoBicaSeq,
		\instrument, \corticoBica, \out, ~synthBus,
		\dur, Pwhite(0.15, 0.7, inf),
		\freq, Pexprand(500, 2200, inf),
		\rel, Pwhite(0.15, 0.5, inf),
		\amp, Pwhite(0.1, 0.2, inf),
		\pan, Pwhite(-0.8, 0.8, inf)
	).play;
	Pbindef(\corticoRoupaSeq,
		\instrument, \corticoMarrao, \out, ~synthBus,
		\dur, Pseq([0.5, 0.25, 0.25, 0.5, 0.5], inf),
		\freq, Pseq([380, 330, 330, 420, 300], inf),
		\wood, 0.9, \rel, 0.18,
		\amp, Pseq([0.25, 0.15, 0.18, 0.22, 0.16], inf),
		\pan, Pwhite(-0.5, 0.5, inf)
	).play;
	Ndef(\corticoManha).fadeTime = 3.0;
	12.wait;

	// Secao 2: climax polirritmico
	Pbindef(\corticoMarraoSeq,
		\instrument, \corticoMarrao, \out, ~synthBus,
		\dur, Pseq([0.3, 0.3, 0.3, 0.3, 0.2, 0.2, 0.4], inf),
		\freq, Pseq([2400, 2900, 2600, 3300], inf),
		\wood, 0.2, \rel, 0.6,
		\amp, Pwhite(0.14, 0.22, inf),
		\pan, Pwhite(-0.7, 0.7, inf)
	).play;
	Pbindef(\corticoDinamiteSeq,
		\instrument, \corticoMarrao, \out, ~synthBus,
		\dur, Pseq([1.5, 2.5, 1.0, 3.0], inf),
		\freq, Pseq([140, 110, 90, 120], inf),
		\wood, 2.5, \rel, 1.8,
		\amp, 0.32, \pan, Pwhite(-0.3, 0.3, inf)
	).play;
	Pbindef(\corticoRoupaSeq, \dur, Pseq([0.333, 0.333, 0.334], inf), \amp, Pwhite(0.15, 0.25, inf));
	Pbindef(\corticoBicaSeq, \dur, Pwhite(0.08, 0.3, inf));
	12.wait;

	// Secao 3: crepusculo portuario
	Pbindef(\corticoMarraoSeq).stop;
	Pbindef(\corticoDinamiteSeq).stop;
	Pbindef(\corticoRoupaSeq).stop;
	Pbindef(\corticoBicaSeq).stop;
	Ndef(\corticoManha).clear(5);
	Pbindef(\corticoSinoSeq,
		\instrument, \corticoSino, \out, ~synthBus,
		\dur, Pseq([4, 4, 5, 7], inf),
		\freq, Pseq([110, 98, 82.4, 73.4], inf),
		\rel, Pwhite(6, 9, inf),
		\amp, 0.22, \pan, Pwhite(-0.4, 0.4, inf)
	).play;
	Pbindef(\corticoLanternaSeq,
		\instrument, \corticoBica, \out, ~synthBus,
		\dur, Pwhite(1.5, 3.5, inf),
		\freq, Pexprand(300, 700, inf),
		\rel, 1.5, \glide, 0.9,
		\amp, 0.08, \pan, Pwhite(-0.9, 0.9, inf)
	).play;
	14.wait;

	// Final
	Pbindef(\corticoSinoSeq).stop;
	Pbindef(\corticoLanternaSeq).stop;
	4.wait;
	Ndef(\corticoMar).clear(6);
	Ndef(\pieceMix_cortico).clear(8);
	Ndef(\safetyLimiter).clear(2);
	9.wait;
	Pbindef(\corticoBicaSeq).clear;
	Pbindef(\corticoRoupaSeq).clear;
	Pbindef(\corticoMarraoSeq).clear;
	Pbindef(\corticoDinamiteSeq).clear;
	Pbindef(\corticoSinoSeq).clear;
	Pbindef(\corticoLanternaSeq).clear;
	Tdef(\masterScore).clear;
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
// CAATINGA SERTANEJA: dry string / heat mirage / dry thunder
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    fxMix: 91, fxDecay: 92, mod: 1, thunder: 64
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
        fxMix: 0.25, fxDecay: 2.5, mod: 0.0, thunder: 0.6);
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: dry brittle string under tension
    SynthDef(\zone1Voice, { |out=0, freq=220, gate=1, vel=0.7, vol=0.38, lpf=3500, hpf=60, pan=0.0, mod=0.0|
        var env, exc, sig, crack, n;
        env = EnvGen.kr(Env.adsr(0.002, 0.3, 0.5, 0.6), gate, doneAction: 2);
        exc = LPF.ar(WhiteNoise.ar, 6000) * EnvGen.kr(Env.perc(0.001, 0.02));
        sig = Pluck.ar(exc, 1, 0.05, (freq.clip(30, 4000)).reciprocal, 3 + (mod * 4), 0.2 + (vel * 0.3));
        sig = sig + (Pulse.ar(freq * (1 + LFNoise2.kr(9, 0.002 * (1 + mod * 3))), 0.12) * 0.15);
        crack = Dust2.ar(20 + (mod * 80)) * 0.3;
        crack = BPF.ar(crack, 3500, 0.5) * 2;
        sig = (sig * 2.5) + crack;
        sig = RLPF.ar(sig, lpf.clip(40, 18000), 0.4.clip(0.05, 1.0));
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5);
        sig = sig.tanh * 0.5;
        sig = Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan);
        Out.ar(out, sig);
    }).add;

    // Zone 2: shimmering heat mirage (mod = shimmer depth, vel = brightness)
    SynthDef(\zone2Voice, { |out=0, freq=440, gate=1, vel=0.7, vol=0.30, lpf=4500, hpf=120, pan=0.0, mod=0.0|
        var env, wob, sig, n = 5;
        env = EnvGen.kr(Env.adsr(0.4, 0.5, 0.7, 2.0), gate, doneAction: 2);
        wob = LFNoise2.kr(6 + (mod * 12)).range(0.994, 1.006) ;
        sig = Mix.fill(n, { |i|
            var f = freq * wob * (1 + (i * 0.003 * (1 + mod * 4)));
            SinOsc.ar(f * [1, 2, 3][i % 3]) * (1 / ((i % 3) + 1));
        }) / n.sqrt;
        sig = sig * (1 + (SinOsc.ar(7 + (mod * 10)) * (0.3 + mod * 0.6)));
        sig = sig + (BPF.ar(PinkNoise.ar, (freq * 4).clip(200, 12000), 0.3) * 0.5);
        sig = RLPF.ar(sig, (lpf * (0.5 + vel)).clip(40, 18000), 0.5);
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.5);
        sig = (sig * 1.2).tanh * 0.5;
        sig = Pan2.ar(sig * env * vel.linexp(0.01, 1.0, 0.25, 1.0) * vol, pan + LFNoise1.kr(2, 0.3));
        Out.ar(out, sig);
    }).add;

    // Dry thunder, one-shot
    SynthDef(\thunderVoice, { |out=0, vel=0.8, vol=0.6, lpf=900|
        var env, sig, rumble;
        env = EnvGen.kr(Env.new([0, 1, 0.4, 0], [0.01, 0.6, 3.5], [0, -3, -4]), 1, doneAction: 2);
        sig = LPF.ar(WhiteNoise.ar, 2500 * env + 120) * EnvGen.kr(Env.perc(0.001, 0.15));
        rumble = RLPF.ar(BrownNoise.ar, (lpf * env + 60).clip(40, 18000), 0.5) * 2;
        rumble = rumble + (SinOsc.ar(XLine.kr(70, 30, 3)) * 0.5);
        sig = ((sig * 1.5) + rumble).tanh * 0.5;
        sig = sig * env * vel.linexp(0.01, 1.0, 0.3, 1.0) * vol;
        Out.ar(out, Splay.ar([sig, DelayC.ar(sig, 0.05, 0.013), sig * 0.7]));
    }).add;

    SynthDef(\designMasterFx, { |inBus=0, out=0, fxMix=0.25, fxDecay=2.5|
        var sig, wet;
        sig = In.ar(inBus, 2);
        wet = FreeVerb2.ar(sig[0], sig[1], 1.0, (fxDecay / 8).clip(0.1, 0.98), 0.4);
        sig = XFade2.ar(sig, wet, (fxMix * 2) - 1);
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [\inBus, ~masterBus.index, \out, 0,
        \fxMix, ~buses[\fxMix].asMap, \fxDecay, ~buses[\fxDecay].asMap]);
    ~notes = Array.fill(2, { Array.newClear(128) });

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var z, name, v;
        v = vel / 127;
        z = if(num < 60) { 0 } { 1 };
        if(num >= 108) {
            Synth(\thunderVoice, [\out, ~masterBus, \vel, v, \vol, ~ccVals[\thunder], \lpf, ~ccVals[\lpf2] * 0.3], ~synthGroup);
        } {
            name = if(z == 0) { \zone1Voice } { \zone2Voice };
            if(~notes[z][num].notNil) { ~notes[z][num].set(\gate, 0) };
            ~notes[z][num] = Synth(name, [\out, ~masterBus, \freq, num.midicps, \vel, v,
                \vol, ~buses[if(z == 0) { \vol1 } { \vol2 }].asMap,
                \lpf, ~buses[if(z == 0) { \lpf1 } { \lpf2 }].asMap,
                \hpf, ~buses[if(z == 0) { \hpf1 } { \hpf2 }].asMap,
                \pan, ~buses[if(z == 0) { \pan1 } { \pan2 }].asMap,
                \mod, ~buses[\mod].asMap], ~synthGroup);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        2.do { |z|
            if(~notes[z][num].notNil) { ~notes[z][num].set(\gate, 0); ~notes[z][num] = nil; };
        };
    }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum|
        var x = val / 127;
        var map = (
            7: [\vol1, x * 0.8], 74: [\lpf1, x.linexp(0, 1, 100, 12000)],
            75: [\hpf1, x.linexp(0, 1, 40, 4000)], 10: [\pan1, (x * 2) - 1],
            20: [\vol2, x * 0.8], 21: [\lpf2, x.linexp(0, 1, 100, 14000)],
            22: [\hpf2, x.linexp(0, 1, 40, 4000)], 23: [\pan2, (x * 2) - 1],
            91: [\fxMix, x], 92: [\fxDecay, x * 6 + 0.3], 1: [\mod, x]
        );
        var m = map[ccNum.asInteger];
        if(m.notNil) {
            ~ccVals[m[0]] = m[1];
            ~buses[m[0]].set(m[1]);
        };
    }, srcID: ~myUid);

    // Aftertouch drives mirage shimmer
    MIDIdef.touch(\designTouch, { |val|
        ~buses[\mod].set(val / 127);
        ~ccVals[\mod] = val / 127;
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var specs, pages, y;
        ~mainWin = Window("Caatinga - Mandacaru / Mormaco / Trovoada", Rect(100, 100, 620, 400)).front;
        ~mainWin.background = Color.fromHexString("#1A1A24");
        specs = [
            [\vol1, "Corda Vol (CC7)", 0.0, 0.8],
            [\lpf1, "Corda LPF (CC74)", 100, 12000],
            [\hpf1, "Corda HPF (CC75)", 40, 4000],
            [\pan1, "Corda Pan (CC10)", -1.0, 1.0],
            [\vol2, "Miragem Vol (CC20)", 0.0, 0.8],
            [\lpf2, "Miragem LPF (CC21)", 100, 14000],
            [\hpf2, "Miragem HPF (CC22)", 40, 4000],
            [\pan2, "Miragem Pan (CC23)", -1.0, 1.0],
            [\mod, "Mormaco Mod (CC1/AT)", 0.0, 1.0],
            [\thunder, "Trovao Vol (nota 108+)", 0.0, 1.0],
            [\fxMix, "FX Mix (CC91)", 0.0, 1.0],
            [\fxDecay, "FX Decay (CC92)", 0.3, 6.0]
        ];
        specs.do { |sp, i|
            var col = i % 2, row = (i / 2).floor;
            var lbl, sl;
            lbl = StaticText(~mainWin, Rect(15 + (col * 300), 15 + (row * 48), 280, 16))
                .string_(sp[1]).stringColor_(Color.fromHexString("#E8C070"));
            sl = Slider(~mainWin, Rect(15 + (col * 300), 32 + (row * 48), 280, 18))
                .value_(((~ccVals[sp[0]] - sp[2]) / (sp[3] - sp[2])).clip(0, 1))
                .action_({ |sld|
                    var val = sp[2] + (sld.value * (sp[3] - sp[2]));
                    ~ccVals[sp[0]] = val;
                    ~buses[sp[0]].set(val);
                });
        };
        Button(~mainWin, Rect(15, 325, 590, 40))
            .states_([["TROVOADA SECA!", Color.white, Color.fromHexString("#7A2A1A")]])
            .action_({
                Synth(\thunderVoice, [\out, ~masterBus, \vel, 0.95, \vol, ~ccVals[\thunder], \lpf, ~ccVals[\lpf2] * 0.3], ~synthGroup);
            });
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Formas alvas: nevoas, carrilhoes translucidos sobre ressonancias graves subterraneas
Ndef(\alvaNevoa).fadeTime = 4.0;
Ndef(\alvaNevoa, { |freq=55, amp=0.2, pan=0.0, cutoff=900, rq=0.4, atk=3.0, rel=8.0, t_trig=1, drift=0.3|
    var env, mod, n, subs, mist, sig, l, r;
    n = 5;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -2), t_trig, doneAction: 0);
    env = env.max(0.35);
    mod = LFNoise1.kr(0.07 + drift).range(0.995, 1.005);
    subs = Mix.fill(n, { |i|
        var det = 1 + ((i - 2) * 0.0023 * (1 + LFNoise1.kr(0.05).range(0, 1)));
        SinOsc.ar(freq * det * mod * [1, 1.0031], i * 0.7) * (1 / (i + 1))
    });
    subs = subs / n.sqrt;
    mist = PinkNoise.ar(0.5 ! 2);
    mist = BPF.ar(mist, (cutoff * LFNoise1.kr(0.11 ! 2).range(0.6, 1.5)).clip(120, 9000), rq.clip(0.08, 0.9));
    mist = mist * (1 / rq.clip(0.08, 0.9).sqrt).clip(1, 6) * 0.35;
    sig = subs + mist;
    sig = LPF.ar(sig, 5000);
    l = sig[0]; r = sig[1];
    sig = Balance2.ar(l, r, pan + LFNoise1.kr(0.05).range(-0.3, 0.3)) * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\carrilhaoLunar).fadeTime = 3.0;
Ndef(\carrilhaoLunar, { |freq=880, amp=0.16, pan=0.0, atk=0.01, rel=7.0, t_trig=1, bright=1.0, detune=1.004|
    var env, ratios, amps, ring, exc, sig, l, r;
    env = EnvGen.kr(Env.perc(atk, rel, 1, -4), t_trig, doneAction: 0);
    ratios = [1, 2.01, 2.76, 4.07, 5.4];
    amps = [1, 0.6, 0.4, 0.25, 0.15];
    exc = Decay2.ar(Impulse.ar(0) * 0 + K2A.ar(t_trig), 0.001, 0.02) * PinkNoise.ar(1);
    l = Mix.fill(5, { |i|
        SinOsc.ar(freq * ratios[i] * LFNoise1.kr(0.1).range(0.998, 1.002), 0) * amps[i] * (bright.clip(0.2, 2) ** i).clip(0.1, 2)
    });
    r = Mix.fill(5, { |i|
        SinOsc.ar(freq * detune * ratios[i] * LFNoise1.kr(0.1).range(0.998, 1.002), 1) * amps[i] * (bright.clip(0.2, 2) ** i).clip(0.1, 2)
    });
    l = (l / 5.sqrt) + (exc * 0.1);
    r = (r / 5.sqrt) + (exc * 0.1);
    sig = Balance2.ar(l, r, pan) * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Pbindef(\alvaNevoaSeq,
    \dur, Pwhite(7.0, 12.0, inf),
    \freq, Pseq([55, 55.4, 41.2, 49, 55.8, 36.7], inf),
    \cutoff, Pwhite(400, 2200, inf),
    \rq, Pwhite(0.2, 0.6, inf),
    \atk, Pwhite(2.5, 5.0, inf),
    \rel, Pwhite(7.0, 11.0, inf),
    \pan, Pwhite(-0.5, 0.5, inf),
    \amp, 0.2,
    \t_trig, 1
);
Ndef(\alvaNevoa)[1] = \set -> Pbindef(\alvaNevoaSeq);

Pbindef(\carrilhaoLunarSeq,
    \dur, Pwhite(1.5, 5.0, inf),
    \freq, Pseq([880, 1318.5, 1046.5, 1568, 987.8, 1174.7, 1396.9], inf) * Pwhite(0.997, 1.004, inf),
    \bright, Pwhite(0.6, 1.2, inf),
    \detune, Pwhite(1.001, 1.009, inf),
    \rel, Pwhite(5.0, 9.0, inf),
    \pan, Pwhite(-0.8, 0.8, inf),
    \amp, Pwhite(0.12, 0.18, inf),
    \t_trig, 1
);
Ndef(\carrilhaoLunar)[1] = \set -> Pbindef(\carrilhaoLunarSeq);

Ndef(\alvaNevoa)[10] = \filter -> { |in| GVerb.ar(Mix(in), 40, 8, 0.6, 0.5, 15, 0, 0.7, 0.5, 60) * 0.6 };
Ndef(\alvaNevoa).set(\wet10, 0.4);
Ndef(\carrilhaoLunar)[10] = \filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.5, 0.9, 0.3) };
Ndef(\carrilhaoLunar).set(\wet10, 0.45);
)

// --- LIVE CODING TWEAKS ---
// Ndef(\alvaNevoa).xset(\freq, 41.2); // deeper
// Ndef(\alvaNevoa).xset(\freq, 55); // revert
// Ndef(\alvaNevoa).xset(\amp, 0.24); // louder
// Ndef(\alvaNevoa).xset(\amp, 0.2); // revert
// Ndef(\alvaNevoa).xset(\pan, 0.5); // pan right
// Ndef(\alvaNevoa).xset(\pan, 0.0); // revert
// Ndef(\alvaNevoa).xset(\cutoff, 2500); // brighter mist
// Ndef(\alvaNevoa).xset(\cutoff, 900); // revert
// Ndef(\alvaNevoa).xset(\rq, 0.15); // narrower mist
// Ndef(\alvaNevoa).xset(\rq, 0.4); // revert
// Ndef(\alvaNevoa).xset(\atk, 1.0); // faster swell
// Ndef(\alvaNevoa).xset(\atk, 3.0); // revert
// Ndef(\alvaNevoa).xset(\rel, 12.0); // longer tail
// Ndef(\alvaNevoa).xset(\rel, 8.0); // revert
// Ndef(\alvaNevoa).xset(\drift, 0.8); // more drift
// Ndef(\alvaNevoa).xset(\drift, 0.3); // revert
// Ndef(\alvaNevoa).set(\t_trig, 1); // retrigger
// Ndef(\carrilhaoLunar).xset(\freq, 1318.5); // higher bell
// Ndef(\carrilhaoLunar).xset(\freq, 880); // revert
// Ndef(\carrilhaoLunar).xset(\amp, 0.2); // louder
// Ndef(\carrilhaoLunar).xset(\amp, 0.16); // revert
// Ndef(\carrilhaoLunar).xset(\pan, -0.6); // pan left
// Ndef(\carrilhaoLunar).xset(\pan, 0.0); // revert
// Ndef(\carrilhaoLunar).xset(\atk, 0.05); // softer strike
// Ndef(\carrilhaoLunar).xset(\atk, 0.01); // revert
// Ndef(\carrilhaoLunar).xset(\rel, 12.0); // longer ring
// Ndef(\carrilhaoLunar).xset(\rel, 7.0); // revert
// Ndef(\carrilhaoLunar).xset(\bright, 1.8); // glassier
// Ndef(\carrilhaoLunar).xset(\bright, 1.0); // revert
// Ndef(\carrilhaoLunar).xset(\detune, 1.015); // wide microtuning beats
// Ndef(\carrilhaoLunar).xset(\detune, 1.004); // revert
// Ndef(\carrilhaoLunar).set(\t_trig, 1); // retrigger
// Pbindef(\alvaNevoaSeq, \dur, Pwhite(4.0, 7.0, inf)); // faster
// Pbindef(\alvaNevoaSeq, \dur, Pwhite(7.0, 12.0, inf)); // revert
// Pbindef(\alvaNevoaSeq, \freq, Pseq([48.9, 55, 61.7, 43.7], inf)); // new roots
// Pbindef(\alvaNevoaSeq, \freq, Pseq([55, 55.4, 41.2, 49, 55.8, 36.7], inf)); // revert
// Pbindef(\alvaNevoaSeq, \cutoff, Pwhite(1500, 4000, inf)); // brighter
// Pbindef(\alvaNevoaSeq, \cutoff, Pwhite(400, 2200, inf)); // revert
// Pbindef(\alvaNevoaSeq, \rq, Pwhite(0.1, 0.3, inf)); // tighter
// Pbindef(\alvaNevoaSeq, \rq, Pwhite(0.2, 0.6, inf)); // revert
// Pbindef(\alvaNevoaSeq, \atk, Pwhite(1.0, 2.0, inf)); // quicker
// Pbindef(\alvaNevoaSeq, \atk, Pwhite(2.5, 5.0, inf)); // revert
// Pbindef(\alvaNevoaSeq, \rel, Pwhite(10.0, 14.0, inf)); // longer
// Pbindef(\alvaNevoaSeq, \rel, Pwhite(7.0, 11.0, inf)); // revert
// Pbindef(\alvaNevoaSeq, \pan, Pwhite(-0.9, 0.9, inf)); // wide
// Pbindef(\alvaNevoaSeq, \pan, Pwhite(-0.5, 0.5, inf)); // revert
// Pbindef(\alvaNevoaSeq, \amp, 0.15); // quieter
// Pbindef(\alvaNevoaSeq, \amp, 0.2); // revert
// Pbindef(\alvaNevoaSeq, \t_trig, 1); // keep
// Pbindef(\carrilhaoLunarSeq, \dur, Pwhite(0.5, 1.5, inf)); // denser
// Pbindef(\carrilhaoLunarSeq, \dur, Pwhite(1.5, 5.0, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \freq, Pseq([1760, 2093, 1975.5, 2349], inf)); // higher
// Pbindef(\carrilhaoLunarSeq, \freq, Pseq([880, 1318.5, 1046.5, 1568, 987.8, 1174.7, 1396.9], inf) * Pwhite(0.997, 1.004, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \bright, Pwhite(1.2, 1.8, inf)); // glassy
// Pbindef(\carrilhaoLunarSeq, \bright, Pwhite(0.6, 1.2, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \detune, Pwhite(1.01, 1.02, inf)); // wide beating
// Pbindef(\carrilhaoLunarSeq, \detune, Pwhite(1.001, 1.009, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \rel, Pwhite(9.0, 13.0, inf)); // longer
// Pbindef(\carrilhaoLunarSeq, \rel, Pwhite(5.0, 9.0, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \pan, Pwhite(-1.0, 1.0, inf)); // widest
// Pbindef(\carrilhaoLunarSeq, \pan, Pwhite(-0.8, 0.8, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \amp, Pwhite(0.08, 0.12, inf)); // softer
// Pbindef(\carrilhaoLunarSeq, \amp, Pwhite(0.12, 0.18, inf)); // revert
// Pbindef(\carrilhaoLunarSeq, \t_trig, 1); // keep
// Ndef(\alvaNevoa).set(\wet10, 0.7); // deep fog
// Ndef(\carrilhaoLunar).set(\wet10, 0.7); // bells drowned in haze
// Ndef(\alvaNevoa).set(\wet10, 0.4, \amp, 0.22); Ndef(\carrilhaoLunar).set(\wet10, 0.6, \freq, 1046.5); // scene
// Ndef(\alvaNevoa).set(\wet10, 0.0); Ndef(\carrilhaoLunar).set(\wet10, 0.0); // dry reset

