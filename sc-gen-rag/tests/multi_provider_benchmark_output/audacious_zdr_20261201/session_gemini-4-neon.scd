// PERFORMANCE BENCHMARK: Gemini 4 Neon (openrouter:google/gemini-4-neon)
// Date: 2026-12-01T16:14:25.886073+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
// 1. Sopro glacial harmonico e ceu cor de chumbo (vento eterno)
Ndef(\glacialWind).fadeTime = 4;
Ndef(\glacialWind, { |freq=110, cutoff=900, rq=0.22, amp=0.2, pan=0.0|
	var noise, body, harmonics, wind, sig, drift;
	drift = LFNoise1.kr(0.08).range(0.85, 1.18);
	noise = PinkNoise.ar(0.6) + BrownNoise.ar(0.4);
	wind = BPF.ar(noise, (cutoff * drift).clip(120, 6000), rq.clip(0.08, 0.8));
	wind = wind * (1 / rq.clip(0.08, 0.8).sqrt).clip(1, 5);
	harmonics = Mix.fill(4, { |i|
		var ratio = [1, 1.5, 2.01, 3.02].at(i);
		var lfo = SinOsc.kr(0.05 + (i * 0.03)).range(0.2, 1.0);
		SinOsc.ar(freq * ratio * LFNoise1.kr(0.15).range(0.996, 1.004)) * lfo * (0.5 ** i)
	}) / 2.0;
	body = RLPF.ar(harmonics + (wind * 0.45), (cutoff * 1.6).clip(200, 8000), 0.35);
	sig = Splay.ar([body, DelayC.ar(body, 0.08, LFNoise1.kr(0.2).range(0.01, 0.04))]);
	sig = FreeVerb2.ar(sig[0], sig[1], 0.45, 0.88, 0.35);
	Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

// 2. Laminas de gelo raspando num cristal instavel
Ndef(\iceBlades).fadeTime = 2;
Ndef(\iceBlades, { |freq=880, cutoff=2800, rq=0.15, amp=0.19, pan=0.0, atk=0.02, rel=1.4, t_trig=1|
	var env, exc, modes, grains, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.005, 1.5), rel.clip(0.1, 4.0), 1, -3), t_trig, doneAction: 0);
	exc = HPF.ar(WhiteNoise.ar(0.5), 1800) * EnvGen.kr(Env.perc(0.005, 0.12), t_trig, doneAction: 0);
	modes = DynKlank.ar(
		Ref([
			[1.0, 1.414, 2.13, 3.07, 4.49],
			[0.9, 0.65, 0.45, 0.25, 0.15],
			[0.6, 0.45, 0.35, 0.22, 0.15]
		]),
		exc,
		(freq * LFNoise1.kr(3.5).range(0.985, 1.015)).clip(200, 6000)
	);
	grains = GrainSin.ar(2, Dust.ar(18), 0.055, (freq * 2.0).clip(400, 9000), LFNoise1.kr(2).range(-0.7, 0.7)) * 0.25;
	sig = BPF.ar(modes, cutoff.clip(400, 12000), rq.clip(0.08, 0.9)) * (1 / rq.clip(0.08, 0.9).sqrt).clip(1, 5);
	sig = (sig * 0.45).tanh;
	sig = Pan2.ar(sig, pan) + (grains * 0.6);
	sig = FreeVerb2.ar(sig[0], sig[1], 0.4, 0.85, 0.25);
	Limiter.ar(LeakDC.ar(sig * env * amp), 0.78, 0.01);
}).play;

Pbindef(\iceBladesSeq,
	\dur, Pseq([1.75, 1.25, 2.5, 0.75, 2.0], inf),
	\freq, Pexprand(660, 2200, inf),
	\cutoff, Pexprand(1800, 6500, inf),
	\rq, Pwhite(0.12, 0.3, inf),
	\atk, Pwhite(0.015, 0.12, inf),
	\rel, Pwhite(0.9, 2.4, inf),
	\amp, Pwhite(0.16, 0.22, inf),
	\pan, Pwhite(-0.75, 0.75, inf),
	\t_trig, 1
);
Ndef(\iceBlades).quant = 1;
Ndef(\iceBlades)[1] = \set -> Pbindef(\iceBladesSeq);

// 3. Estalidos granulares irregulares que aceleram como cascos no espelho congelado
Ndef(\hoofClicks).fadeTime = 2;
Ndef(\hoofClicks, { |freq=190, cutoff=1600, rq=0.2, amp=0.21, pan=0.0, atk=0.002, rel=0.14, t_trig=1|
	var env, click, body, crack, sig;
	env = EnvGen.kr(Env.perc(atk.clip(0.001, 0.05), rel.clip(0.03, 0.6), 1, -6), t_trig, doneAction: 0);
	click = Impulse.ar(0) + (WhiteNoise.ar(0.7) * EnvGen.kr(Env.perc(0.0005, 0.018), t_trig, doneAction: 0));
	body = SinOsc.ar(freq * EnvGen.kr(Env([2.4, 1.0, 0.75], [0.012, 0.08], \exp), t_trig, doneAction: 0)) * 0.65;
	crack = BPF.ar(click, cutoff.clip(300, 9000), rq.clip(0.08, 0.8)) * (1 / rq.clip(0.08, 0.8).sqrt).clip(1, 5);
	sig = ((body + (crack * 0.85)) * 1.4).tanh;
	sig = Pan2.ar(sig * env, pan);
	sig = sig + CombC.ar(sig, 0.25, 0.11, 0.8, 0.22);
	Limiter.ar(LeakDC.ar(sig * amp), 0.78, 0.01);
}).play;

Pbindef(\hoofClicksSeq,
	\dur, Pseq([0.5, 0.375, 0.25, 0.1875, 0.125, 0.125, 0.09, 0.09, Rest(0.35), 0.25, 0.15, 0.1], inf),
	\freq, Pseq([165, 220, 146, 260, 196, 310, 180], inf),
	\cutoff, Pexprand(900, 5200, inf),
	\rq, Pwhite(0.14, 0.32, inf),
	\rel, Pwhite(0.06, 0.22, inf),
	\amp, Pwhite(0.16, 0.23, inf),
	\pan, Pwhite(-0.85, 0.85, inf),
	\t_trig, 1
);
Ndef(\hoofClicks).quant = 1;
Ndef(\hoofClicks)[1] = \set -> Pbindef(\hoofClicksSeq);
)


// ROUND 02 | MODE: COMPOSE | STATUS: PASS
(
if(~synthBus.isNil or: { ~synthBus.index.isNil }) { ~synthBus = Bus.audio(s, 2); };

// 1. SynthDef: Rhythmic slapping of soapy clothes on stone tanks
SynthDef(\roupaBatida, { |out=0, freq=140, amp=0.22, pan=0, atk=0.003, rel=0.22, cutoff=1400, rq=0.35|
	var env, body, slap, splash, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.05), rel.clip(0.05, 0.8), 1, -5), doneAction: 2);
	body = SinOsc.ar(freq * EnvGen.kr(Env([2.2, 1.0, 0.65], [0.015, 0.09], \exp))) * 0.7;
	slap = BPF.ar(WhiteNoise.ar(0.8), cutoff.clip(250, 9000), rq.clip(0.08, 0.9)) * 2.2;
	splash = HPF.ar(PinkNoise.ar(0.35), 2400) * EnvGen.kr(Env.perc(0.005, rel * 0.7));
	sig = (body + (slap * 0.6) + (splash * 0.45)).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 2. SynthDef: Steel sledgehammer striking live granite
SynthDef(\marraoGranito, { |out=0, freq=1680, amp=0.18, pan=0, atk=0.001, rel=0.9, ring=0.6|
	var env, exc, clink, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.0005, 0.02), rel.clip(0.15, 2.5), 1, -6), doneAction: 2);
	exc = Impulse.ar(0) + (HPF.ar(WhiteNoise.ar(0.5), 3000) * EnvGen.kr(Env.perc(0.0005, 0.015)));
	clink = DynKlank.ar(
		Ref([
			[freq, freq * 1.47, freq * 2.31, freq * 3.18],
			[0.45, 0.32, 0.22, 0.14],
			[ring, ring * 0.75, ring * 0.5, ring * 0.35]
		]),
		exc
	);
	sig = (clink * 0.45).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 3. SynthDef: Quarry dynamite blast (deep sub-rumble + rock debris)
SynthDef(\dinamiteEstrondo, { |out=0, freq=52, amp=0.28, pan=0, atk=0.01, rel=2.4, cutoff=320|
	var env, sub, rumble, debris, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.005, 0.1), rel.clip(0.6, 5.0), 1, -4), doneAction: 2);
	sub = SinOsc.ar(freq * EnvGen.kr(Env([1.8, 0.9, 0.55], [0.08, 0.9], \exp))) * 0.85;
	rumble = RLPF.ar(BrownNoise.ar(0.9), cutoff.clip(60, 1200), 0.45);
	debris = BPF.ar(WhiteNoise.ar(0.4), LFNoise1.kr(12).range(600, 2600).clip(200, 8000), 0.35) * EnvGen.kr(Env.perc(0.04, rel * 0.65));
	sig = ((sub + (rumble * 0.75) + (debris * 0.4)) * 1.3).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// 4. SynthDef: Dark tower bronze bell with spiraling iron echoes
SynthDef(\sinoBronze, { |out=0, freq=220, amp=0.22, pan=0, atk=0.004, rel=5.5, damp=0.4|
	var env, partials, bell, echo, sig;
	env = EnvGen.ar(Env.perc(atk.clip(0.001, 0.05), rel.clip(1.5, 9.0), 1, -4), doneAction: 2);
	partials = Mix.fill(6, { |i|
		var ratios, amps, decs, pEnv;
		ratios = [0.5, 1.0, 1.19, 1.5, 2.0, 2.76];
		amps = [0.35, 0.5, 0.32, 0.25, 0.18, 0.12];
		decs = [1.0, 0.9, 0.72, 0.6, 0.45, 0.32];
		pEnv = EnvGen.kr(Env.perc(0.002, (rel * decs[i]).clip(0.3, 8.0), 1, -4));
		SinOsc.ar(freq * ratios[i]) * amps[i] * pEnv;
	}) / (6.sqrt);
	bell = LPF.ar(partials, (freq * 8 * (1.2 - damp.clip(0.1, 0.9))).clip(400, 14000));
	echo = CombC.ar(bell, 0.6, 0.37, 3.2, 0.35);
	sig = ((bell + echo) * 1.4).tanh;
	Out.ar(out, Pan2.ar(sig, pan) * env * amp);
}).add;

// Continuous Texture 1: Water spouts into stone tanks + warm morning voice murmur
Ndef(\bicasCortico, { |amp=0.18, waterCut=1200, voiceAmt=0.0|
	var stream, drops, tank, murmur, sig;
	stream = BPF.ar(PinkNoise.ar(0.6), (waterCut + (SinOsc.kr(0.18) * 260)).clip(200, 6000), 0.38) * 1.8;
	drops = Dust.ar(9);
	tank = Ringz.ar(drops, TRand.ar(480, 1350, drops), 0.09) * 0.25;
	murmur = Mix.fill(3, { |i|
		var fForm;
		fForm = LFNoise1.kr(0.35 + (i * 0.12)).range(340 + (i * 220), 920 + (i * 380)).clip(180, 3600);
		BPF.ar(Saw.ar(115 + (i * 37) + (LFNoise1.kr(2.5) * 8)), fForm, 0.16) * 1.4;
	}) / (3.sqrt);
	sig = Splay.ar([stream + tank, (stream * 0.85) + (murmur * voiceAmt.clip(0.0, 1.0))]);
	LeakDC.ar(sig * amp);
});

// Continuous Texture 2: Harbor twilight sea chewing on pier walls, drizzle, shells and rust
Ndef(\marCaisNoturno, { |amp=0.0, swellRate=0.09, drizzleAmt=0.35|
	var swell, surf, drizzle, rust, sig;
	swell = SinOsc.kr(swellRate).range(0.25, 1.0);
	surf = RLPF.ar(BrownNoise.ar(0.75) + PinkNoise.ar(0.35), (180 + (swell * 520)).clip(80, 4000), 0.55) * swell;
	drizzle = HPF.ar(WhiteNoise.ar(0.18), 4200) * LFNoise1.kr(0.4).range(0.5, 1.0) * drizzleAmt;
	rust = BPF.ar(PinkNoise.ar(0.35), LFNoise1.kr(0.22).range(620, 1850).clip(200, 5000), 0.08) * 1.6;
	sig = Splay.ar([surf + drizzle, (surf * 0.9) + rust]);
	LeakDC.ar(sig * amp);
});

// Master Submix & Safety Limiter
Ndef(\safetyLimiter, { |wet=0.28, room=0.72|
	var dry, rev, sig;
	dry = In.ar(~synthBus, 2) + Ndef.ar(\bicasCortico, 2) + Ndef.ar(\marCaisNoturno, 2);
	rev = FreeVerb2.ar(dry[0], dry[1], wet.clip(0.0, 0.8), room.clip(0.2, 0.95), 0.45);
	sig = Compander.ar(rev, rev, 0.35, 1.0, 0.4, 0.01, 0.15);
	Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play(0);

// Self-Completing Master Narrative Score (~33 seconds)
Tdef(\masterScore, {
	s.sync;

	Ndef(\bicasCortico).fadeTime = 3.0;
	Ndef(\marCaisNoturno).fadeTime = 4.0;
	Ndef(\safetyLimiter).fadeTime = 2.0;

	// SECTION 1 (0-10s): Liquid awakening - water spouts & rhythmic laundry slapping
	Ndef(\bicasCortico).xset(\amp, 0.18, \waterCut, 1150, \voiceAmt, 0.05);
	Pbindef(\roupaBatidaSeq,
		\instrument, \roupaBatida,
		\out, ~synthBus,
		\dur, Pseq([0.375, 0.25, 0.375, 0.5, 0.25, 0.25], inf),
		\freq, Pseq([130, 165, 145, 120, 180, 150], inf),
		\cutoff, Pexprand(850, 2600, inf),
		\rel, Pwhite(0.14, 0.28, inf),
		\amp, Pwhite(0.16, 0.24, inf),
		\pan, Pwhite(-0.55, 0.55, inf)
	).play;

	10.wait;

	// SECTION 2 (10-21s): Polyrhythmic quarry climax - dynamite, steel hammers & rising voices
	Ndef(\bicasCortico).xset(\amp, 0.22, \waterCut, 1650, \voiceAmt, 0.55);
	Ndef(\safetyLimiter).xset(\wet, 0.34, \room, 0.78);

	Pbindef(\marraoSeq,
		\instrument, \marraoGranito,
		\out, ~synthBus,
		\dur, Pseq([0.3, 0.3, 0.2, 0.4, 0.2, 0.6], inf),
		\freq, Pseq([1520, 1890, 1680, 2140, 1760], inf),
		\ring, Pwhite(0.45, 0.85, inf),
		\rel, Pwhite(0.55, 1.1, inf),
		\amp, Pwhite(0.13, 0.20, inf),
		\pan, Pwhite(-0.75, 0.75, inf)
	).play;

	Pbindef(\dinamiteSeq,
		\instrument, \dinamiteEstrondo,
		\out, ~synthBus,
		\dur, Pseq([2.6, 3.2, 2.2, 3.0], inf),
		\freq, Pseq([48, 56, 44, 52], inf),
		\cutoff, Pwhite(220, 420, inf),
		\rel, Pwhite(1.8, 2.8, inf),
		\amp, Pwhite(0.24, 0.30, inf),
		\pan, Pwhite(-0.3, 0.3, inf)
	).play;

	11.wait;

	// SECTION 3 (21-33s): Dramatic transition to harbor twilight - bronze bell & nocturnal sea
	Pbindef(\roupaBatidaSeq).stop;
	Pbindef(\marraoSeq).stop;
	Pbindef(\dinamiteSeq).stop;

	Ndef(\bicasCortico).xset(\amp, 0.0, \voiceAmt, 0.0);
	Ndef(\marCaisNoturno).xset(\amp, 0.20, \swellRate, 0.085, \drizzleAmt, 0.42);
	Ndef(\safetyLimiter).xset(\wet, 0.48, \room, 0.88);

	Pbindef(\sinoBronzeSeq,
		\instrument, \sinoBronze,
		\out, ~synthBus,
		\dur, Pseq([3.2, 3.8, 4.5], 1),
		\freq, Pseq([220, 196, 164.81], 1),
		\rel, Pseq([5.2, 5.8, 6.8], 1),
		\damp, Pseq([0.35, 0.45, 0.55], 1),
		\amp, Pseq([0.22, 0.20, 0.18], 1),
		\pan, Pseq([-0.25, 0.2, 0.0], 1)
	).play;

	12.wait;

	// Graceful cleanup of ONLY resources created in this block
	Pbindef(\sinoBronzeSeq).stop;
	Ndef(\bicasCortico).clear(4);
	Ndef(\marCaisNoturno).clear(6);
	Ndef(\safetyLimiter).clear(7);
	Tdef(\masterScore).stop;
}).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: PASS
(
~cc = (
    vol1: 7, lpf1: 74, hpf1: 75, pan1: 10,
    vol2: 20, lpf2: 21, hpf2: 22, pan2: 23,
    mirageMod: 1, fxMix: 91, fxDecay: 92, thunderTrig: 64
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
    ~ccVals = (
        vol1: 0.42, lpf1: 4200, hpf1: 80, pan1: -0.15, min1: 24, max1: 84,
        vol2: 0.34, lpf2: 5200, hpf2: 180, pan2: 0.15, min2: 36, max2: 96,
        mirageMod: 0.35, fxMix: 0.28, fxDecay: 2.8, thunderVol: 0.55
    );

    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };

    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);

    // Zone 1: Corda ressecada e estaladica sob tensao (parched cracking string)
    SynthDef(\caatingaCorda, {
        |out=0, freq=220, gate=1, vel=0.7, vol=0.42, lpf=4200, hpf=80, pan=0.0|
        var env, exc, crackle, pluckSig, body, sig, velGain;
        env = EnvGen.kr(Env.adsr(0.004, 0.35, 0.45, 0.65), gate, doneAction: 2);
        exc = PinkNoise.ar(0.8) * EnvGen.ar(Env.perc(0.001, 0.018), gate);
        crackle = BPF.ar(WhiteNoise.ar(1.0), (freq * 3.5).clip(400, 9000), 0.25)
            * EnvGen.ar(Env.perc(0.0005, 0.012), gate) * 2.2;
        pluckSig = Pluck.ar(exc + (crackle * 0.4), gate, 0.05, freq.clip(30, 4000).reciprocal, 3.2, 0.38);
        body = Ringz.ar(exc * 0.25, (freq * 1.5).clip(80, 6000), 0.12) * 0.35;
        sig = ((pluckSig * 1.4) + body + (crackle * 0.35)).tanh * 0.55;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.7);
        sig = RLPF.ar(sig, (lpf * vel.linexp(0.01, 1.0, 0.45, 1.25)).clip(40, 18000), 0.45);
        velGain = vel.linexp(0.01, 1.0, 0.25, 1.0);
        sig = Pan2.ar(sig * env * velGain * vol, pan.clip(-1.0, 1.0));
        Out.ar(out, sig);
    }).add;

    // Zone 2: Miragem termica cintilante (shimmering heat-haze pad)
    SynthDef(\miragemMormaco, {
        |out=0, freq=330, gate=1, vel=0.7, vol=0.34, lpf=5200, hpf=180, pan=0.0, mirageMod=0.35|
        var env, hazeLfo, shimmerAmt, modOsc, osc1, osc2, osc3, sig, velGain;
        env = EnvGen.kr(Env.adsr(0.35, 0.6, 0.75, 1.6), gate, doneAction: 2);
        shimmerAmt = (mirageMod + (vel * 0.45)).clip(0.05, 1.3);
        hazeLfo = SinOsc.kr(shimmerAmt.linlin(0.05, 1.3, 1.8, 7.5)).range(0.992, 1.008);
        modOsc = SinOsc.ar(freq * 2.01) * (freq * shimmerAmt * 0.65);
        osc1 = SinOsc.ar((freq * hazeLfo) + modOsc);
        osc2 = LFTri.ar((freq * 1.004) + (modOsc * 0.5));
        osc3 = Pulse.ar(freq * 0.5, SinOsc.kr(0.35).range(0.25, 0.75)) * 0.45;
        sig = (osc1 + osc2 + osc3) / (3.0.sqrt);
        sig = sig * 0.5;
        sig = RHPF.ar(sig, hpf.clip(40, 18000), 0.75);
        sig = RLPF.ar(sig, (lpf * (0.55 + (shimmerAmt * 0.5))).clip(40, 18000), 0.35);
        velGain = vel.linexp(0.01, 1.0, 0.25, 1.0);
        sig = Pan2.ar(sig * env * velGain * vol, (pan + (SinOsc.kr(0.4) * 0.25)).clip(-1.0, 1.0));
        Out.ar(out, sig);
    }).add;

    // Triggerable Dry Thunder: Trovoada seca explosiva
    SynthDef(\trovoadaSeca, {
        |out=0, vol=0.55, pan=0.0|
        var crackEnv, boomEnv, rollEnv, crack, boom, roll, sig;
        crackEnv = EnvGen.ar(Env.perc(0.002, 0.14, 1.0, -4));
        boomEnv = EnvGen.ar(Env.perc(0.015, 2.8, 1.0, -3));
        rollEnv = EnvGen.ar(Env.linen(0.08, 1.4, 3.2, 1.0, -2), doneAction: 2);
        crack = HPF.ar(WhiteNoise.ar(1.0) * crackEnv, 1400) * 0.65;
        boom = SinOsc.ar(XLine.kr(92, 34, 1.4)) * boomEnv * 0.75;
        roll = RLPF.ar(BrownNoise.ar(1.0) + (PinkNoise.ar(0.45)),
            LFNoise1.kr(3.5).range(120, 680).clip(40, 18000), 0.45) * rollEnv * 0.85;
        sig = (crack + boom + roll).tanh * 0.65 * vol;
        Out.ar(out, Pan2.ar(sig, pan.clip(-1.0, 1.0)));
    }).add;

    // Master FX: Dry heat shimmer delay + open sertao space + calibrated glue
    SynthDef(\designMasterFx, {
        |inBus=0, out=0, fxMix=0.28, fxDecay=2.8|
        var dry, wetDelay, verb, sig;
        dry = In.ar(inBus, 2);
        dry = LeakDC.ar(dry);
        wetDelay = CombC.ar(dry, 0.6, [0.23, 0.31], fxDecay.clip(0.2, 6.0) * 0.5) * 0.35;
        verb = FreeVerb2.ar(dry[0] + wetDelay[0], dry[1] + wetDelay[1], 1.0,
            fxDecay.linlin(0.2, 6.0, 0.35, 0.92).clip(0.1, 0.95), 0.45);
        sig = XFade2.ar(dry, verb, fxMix.clip(0.0, 1.0).linlin(0.0, 1.0, -1.0, 1.0));
        sig = LeakDC.ar(sig);
        sig = Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15);
        sig = (sig * 1.15).tanh;
        Out.ar(out, Limiter.ar(sig, 0.80, 0.01));
    }).add;

    s.sync;

    ~masterFx = Synth.tail(~fxGroup, \designMasterFx, [
        \inBus, ~masterBus.index,
        \out, 0,
        \fxMix, ~buses[\fxMix].asMap,
        \fxDecay, ~buses[\fxDecay].asMap
    ]);

    ~notes = Array.fill(2, { Array.newClear(128) });
    ~sliders = IdentityDictionary.new;

    ~triggerThunder = {
        Synth.head(~synthGroup, \trovoadaSeca, [
            \out, ~masterBus.index,
            \vol, ~buses[\thunderVol].asMap,
            \pan, rrand(-0.35, 0.35)
        ]);
    };

    MIDIdef.noteOn(\designNoteOn, { |vel, num, chan, src|
        var vNorm = (vel / 127.0).clip(0.02, 1.0);
        if(num >= ~ccVals[\min1] and: { num <= ~ccVals[\max1] }) {
            if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); };
            ~notes[0][num] = Synth.head(~synthGroup, \caatingaCorda, [
                \out, ~masterBus.index, \freq, num.midicps, \vel, vNorm,
                \vol, ~buses[\vol1].asMap, \lpf, ~buses[\lpf1].asMap,
                \hpf, ~buses[\hpf1].asMap, \pan, ~buses[\pan1].asMap
            ]);
        };
        if(num >= ~ccVals[\min2] and: { num <= ~ccVals[\max2] }) {
            if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); };
            ~notes[1][num] = Synth.head(~synthGroup, \miragemMormaco, [
                \out, ~masterBus.index, \freq, num.midicps, \vel, vNorm,
                \vol, ~buses[\vol2].asMap, \lpf, ~buses[\lpf2].asMap,
                \hpf, ~buses[\hpf2].asMap, \pan, ~buses[\pan2].asMap,
                \mirageMod, ~buses[\mirageMod].asMap
            ]);
        };
    }, srcID: ~myUid);

    MIDIdef.noteOff(\designNoteOff, { |vel, num, chan, src|
        if(~notes[0][num].notNil) { ~notes[0][num].set(\gate, 0); ~notes[0][num] = nil; };
        if(~notes[1][num].notNil) { ~notes[1][num].set(\gate, 0); ~notes[1][num] = nil; };
    }, srcID: ~myUid);

    MIDIdef.touch(\designAftertouch, { |val, chan, src|
        var norm = (val / 127.0).clip(0.0, 1.0);
        ~ccVals[\mirageMod] = norm;
        ~buses[\mirageMod].set(norm);
        defer { if(~sliders[\mirageMod].notNil) { ~sliders[\mirageMod].value_(norm); }; };
    }, srcID: ~myUid);

    MIDIdef.cc(\designCC, { |val, ccNum, chan, src|
        var norm = (val / 127.0).clip(0.0, 1.0);
        var setParam = { |key, mapped|
            ~ccVals[key] = mapped;
            ~buses[key].set(mapped);
            defer { if(~sliders[key].notNil) { ~sliders[key].value_(norm); }; };
        };
        switch(ccNum,
            ~cc[\vol1], { setParam.(\vol1, norm * 0.8); },
            ~cc[\lpf1], { setParam.(\lpf1, norm.linexp(0.0, 1.0, 200, 14000)); },
            ~cc[\hpf1], { setParam.(\hpf1, norm.linexp(0.0, 1.0, 40, 2000)); },
            ~cc[\pan1], { setParam.(\pan1, norm.linlin(0.0, 1.0, -1.0, 1.0)); },
            ~cc[\vol2], { setParam.(\vol2, norm * 0.8); },
            ~cc[\lpf2], { setParam.(\lpf2, norm.linexp(0.0, 1.0, 300, 14000)); },
            ~cc[\hpf2], { setParam.(\hpf2, norm.linexp(0.0, 1.0, 60, 2500)); },
            ~cc[\pan2], { setParam.(\pan2, norm.linlin(0.0, 1.0, -1.0, 1.0)); },
            ~cc[\mirageMod], { setParam.(\mirageMod, norm); },
            ~cc[\fxMix], { setParam.(\fxMix, norm); },
            ~cc[\fxDecay], { setParam.(\fxDecay, norm.linlin(0.0, 1.0, 0.3, 5.5)); },
            ~cc[\thunderTrig], { if(val > 63) { ~triggerThunder.value; }; }
        );
    }, srcID: ~myUid);

    ~cc[\openGui] = {
        defer {
        var bgCol, accentCol, panelCol, pages, tabBtns, showPage, buildSliders;
        bgCol = Color.fromHexString("#1A1A24");
        panelCol = Color.fromHexString("#242230");
        accentCol = Color.fromHexString("#D97736");

        ~mainWin = Window("Caatinga Sol a Pino - MIDI Synth", Rect(100, 100, 620, 380)).front;
        ~mainWin.background_(bgCol);

        StaticText(~mainWin, Rect(16, 10, 400, 24))
            .string_("CAATINGA: CORDA SECA, MIRAGEM & TROVOADA")
            .stringColor_(accentCol)
            .font_(Font("Helvetica", 13, true));

        Button(~mainWin, Rect(435, 8, 170, 28))
            .states_([["DISPARAR TROVOADA", Color.white, Color.fromHexString("#9E3A26")]])
            .action_({ ~triggerThunder.value; });

        pages = Array.fill(3, {
            CompositeView(~mainWin, Rect(16, 80, 588, 282)).background_(panelCol).visible_(false);
        });

        showPage = { |idx|
            pages.do { |p, i| p.visible_(i == idx); };
        };

        tabBtns = ["1: Corda Ressecada", "2: Miragem Termica", "3: Master FX & Trovao"].collect { |label, i|
            Button(~mainWin, Rect(16 + (i * 198), 44, 190, 28))
                .states_([[label, Color.white, Color.fromHexString("#322F42")]])
                .action_({ showPage.value(i); });
        };

        buildSliders = { |parent, specs|
            specs.do { |spec, i|
                var key, lbl, minV, maxV, isExp, yPos, initNorm, valTxt, sl;
                key = spec[0]; lbl = spec[1]; minV = spec[2]; maxV = spec[3]; isExp = spec[4];
                yPos = 18 + (i * 46);
                initNorm = if(isExp) {
                    ~ccVals[key].explin(minV, maxV, 0.0, 1.0);
                } {
                    ~ccVals[key].linlin(minV, maxV, 0.0, 1.0);
                };
                StaticText(parent, Rect(16, yPos, 170, 24)).string_(lbl).stringColor_(Color.white);
                valTxt = StaticText(parent, Rect(500, yPos, 74, 24))
                    .string_(~ccVals[key].round(0.01).asString)
                    .stringColor_(accentCol);
                sl = Slider(parent, Rect(192, yPos, 298, 24))
                    .value_(initNorm.clip(0.0, 1.0))
                    .action_({ |sObj|
                        var mapped = if(isExp) {
                            sObj.value.linexp(0.0, 1.0, minV, maxV);
                        } {
                            sObj.value.linlin(0.0, 1.0, minV, maxV);
                        };
                        ~ccVals[key] = mapped;
                        ~buses[key].set(mapped);
                        valTxt.string_(mapped.round(0.01).asString);
                    });
                ~sliders[key] = sl;
            };
        };

        buildSliders.value(pages[0], [
            [\vol1, "Vol Corda (CC 7)", 0.0, 0.8, false],
            [\lpf1, "Brilho LPF (CC 74)", 200, 14000, true],
            [\hpf1, "Corte HPF (CC 75)", 40, 2000, true],
            [\pan1, "Pan Corda (CC 10)", -1.0, 1.0, false]
        ]);

        buildSliders.value(pages[1], [
            [\vol2, "Vol Miragem (CC 20)", 0.0, 0.8, false],
            [\mirageMod, "Cintilacao (CC 1/AT)", 0.0, 1.0, false],
            [\lpf2, "Calor LPF (CC 21)", 300, 14000, true],
            [\hpf2, "Ar HPF (CC 22)", 60, 2500, true],
            [\pan2, "Pan Miragem (CC 23)", -1.0, 1.0, false]
        ]);

        buildSliders.value(pages[2], [
            [\fxMix, "Espaco Mix (CC 91)", 0.0, 1.0, false],
            [\fxDecay, "Eco Sertao (CC 92)", 0.3, 5.5, false],
            [\thunderVol, "Forca Trovoada", 0.1, 0.95, false]
        ]);

        showPage.value(0);
    };
    };
    ~cc[\openGui].value;
});
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// Nevoa Alva: nevoas brancas, ressonancias graves subterraneas e micro-afinacoes lentas
Ndef(\nevoaAlva).fadeTime = 4.0;
Ndef(\nevoaAlva, { |freq=65.41, mistCutoff=1400, mistRq=0.28, subAmp=0.55, drift=0.006, amp=0.20, pan=0.0|
    var breath, subMod, subSig, ratios, mistFreqs, partials, noise, mist, sig;
    breath = SinOsc.kr(0.07).range(0.55, 1.0) * LFNoise1.kr(0.11).range(0.75, 1.0);
    subMod = LFNoise1.kr(0.09).range(0.992, 1.008);
    subSig = SinOsc.ar([freq, freq * 1.003] * subMod) + (RLPF.ar(LFTri.ar([freq * 0.5, freq * 0.502] * subMod), (freq * 3.5).clip(60, 800), 0.5) * 0.45);
    subSig = (subSig / 1.45) * subAmp;

    ratios = [1.0, 1.0 + drift, 1.498, 2.0 + (drift * 1.3), 2.996, 4.012];
    partials = Mix.fill(ratios.size, { |i|
        var detune, voicePan, osc;
        detune = LFNoise1.kr(0.08 + (i * 0.03)).range(0.995, 1.005);
        voicePan = LFNoise1.kr(0.06 + (i * 0.02)).range(-0.7, 0.7);
        osc = SinOsc.ar((freq * 2.0 * ratios[i] * detune).clip(40, 10000)) * (1.0 / (i + 1.5));
        Pan2.ar(osc, voicePan);
    }) / ratios.size.sqrt;

    mistFreqs = [mistCutoff * 0.72, mistCutoff * 1.18] * LFNoise1.kr([0.13, 0.17]).range(0.78, 1.25);
    noise = PinkNoise.ar([1.0, 1.0]);
    mist = BPF.ar(noise, mistFreqs.clip(180, 9000), mistRq.clip(0.08, 0.85)) * (1 / mistRq.clip(0.08, 0.85).sqrt).clip(1, 5) * 0.28;

    sig = (subSig + (partials * 0.65) + mist) * breath;
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1.0, 1.0)) } { Pan2.ar(sig, pan.clip(-1.0, 1.0)) } * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.55, 0.88, 0.35);
};
Ndef(\nevoaAlva).set(\wet10, 0.45);

// Carrilhao Luar: carrilhoes translucidos e harmonicos velados de violao
Ndef(\carrilhaoLuar).fadeTime = 3.5;
Ndef(\carrilhaoLuar, { |freq=523.25, cutoff=3600, rq=0.25, shimmer=1.4, atk=0.015, rel=3.8, amp=0.19, pan=0.0, t_trig=1|
    var env, fmEnv, mod, bellL, bellR, overtone, sig;
    env = EnvGen.kr(Env.perc(atk.clip(0.003, 1.5), rel.clip(0.2, 8.0), 1, -4), t_trig, doneAction: 0);
    fmEnv = EnvGen.kr(Env.perc(0.004, (rel * 0.35).clip(0.08, 2.5), 1, -5), t_trig, doneAction: 0);

    mod = SinOsc.ar((freq * 2.756).clip(40, 12000)) * (freq * shimmer.clip(0.1, 4.0) * fmEnv);
    bellL = SinOsc.ar((freq + mod).clip(40, 14000));
    bellR = SinOsc.ar(((freq * 1.004) + (mod * 0.92)).clip(40, 14000));
    overtone = SinOsc.ar([(freq * 2.002).clip(40, 14000), (freq * 3.005).clip(40, 14000)]) * 0.28 * fmEnv;

    sig = ([bellL, bellR] + overtone) / 1.5;
    sig = RLPF.ar(sig, cutoff.clip(200, 14000), rq.clip(0.1, 0.9));
    sig = if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan.clip(-1.0, 1.0)) } { Pan2.ar(sig, pan.clip(-1.0, 1.0)) } * env * amp;
    Limiter.ar(LeakDC.ar(sig), 0.78, 0.01);
}).play;

Ndef(\carrilhaoLuar)[10] = \filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 0.6, 0.9, 0.25);
};
Ndef(\carrilhaoLuar).set(\wet10, 0.50);

Ndef(\carrilhaoLuar)[11] = \filter -> { |in|
    var delL, delR;
    delL = CombC.ar(in[0], 1.2, 0.43, 3.8);
    delR = CombC.ar(in[1], 1.2, 0.61, 4.2);
    [delL, delR] * 0.5;
};
Ndef(\carrilhaoLuar).set(\wet11, 0.32);

Pbindef(\carrilhaoLuarSeq,
    \dur, Pwrand([0.75, 1.25, 2.0, 3.25], [0.25, 0.35, 0.25, 0.15], inf),
    \freq, Pseq([
        523.25, 587.33, 659.25, 783.99, 987.77,
        526.0, 662.5, 788.0, 1046.5, 493.88
    ], inf) * Pwhite(0.996, 1.004, inf),
    \cutoff, Pwhite(1800, 6200, inf),
    \rq, Pwhite(0.18, 0.45, inf),
    \shimmer, Pwhite(0.5, 2.2, inf),
    \atk, Pwhite(0.01, 0.08, inf),
    \rel, Pwhite(2.2, 5.2, inf),
    \pan, Pwhite(-0.75, 0.75, inf),
    \amp, 0.19,
    \t_trig, 1
);
Ndef(\carrilhaoLuar)[1] = \set -> Pbindef(\carrilhaoLuarSeq);
)

// --- LIVE CODING TWEAKS ---
// -- Ndef(\nevoaAlva) unsequenced parameters --
// Ndef(\nevoaAlva).xset(\freq, 55.0); // Deeper subterranean A1 resonance
// Ndef(\nevoaAlva).xset(\freq, 65.41); // Revert freq to C2
// Ndef(\nevoaAlva).xset(\mistCutoff, 2800); // Brighter, whiter lunar mist
// Ndef(\nevoaAlva).xset(\mistCutoff, 1400); // Revert mistCutoff
// Ndef(\nevoaAlva).xset(\mistRq, 0.12); // Narrower, whistling crystalline fog
// Ndef(\nevoaAlva).xset(\mistRq, 0.28); // Revert mistRq
// Ndef(\nevoaAlva).xset(\subAmp, 0.85); // Stronger subterranean floor
// Ndef(\nevoaAlva).xset(\subAmp, 0.55); // Revert subAmp
// Ndef(\nevoaAlva).xset(\drift, 0.022); // Wider microtonal beating
// Ndef(\nevoaAlva).xset(\drift, 0.006); // Revert drift
// Ndef(\nevoaAlva).xset(\amp, 0.24); // Bring mist forward
// Ndef(\nevoaAlva).xset(\amp, 0.20); // Revert amp
// Ndef(\nevoaAlva).xset(\pan, -0.35); // Drift mist left
// Ndef(\nevoaAlva).xset(\pan, 0.0); // Revert pan to center
// -- Pbindef(\carrilhaoLuarSeq) sequenced keys --
// Pbindef(\carrilhaoLuarSeq, \dur, Pwrand([0.25, 0.5, 0.75, 1.5], [0.3, 0.35, 0.2, 0.15], inf)); // Denser rain of chimes
// Pbindef(\carrilhaoLuarSeq, \dur, Pwrand([0.75, 1.25, 2.0, 3.25], [0.25, 0.35, 0.25, 0.15], inf)); // Revert dur
// Pbindef(\carrilhaoLuarSeq, \freq, Pseq([261.63, 329.63, 392.0, 493.88, 587.33], inf) * Pwhite(0.994, 1.006, inf)); // Lower velvety guitar harmonics
// Pbindef(\carrilhaoLuarSeq, \freq, Pseq([523.25, 587.33, 659.25, 783.99, 987.77, 526.0, 662.5, 788.0, 1046.5, 493.88], inf) * Pwhite(0.996, 1.004, inf)); // Revert freq
// Pbindef(\carrilhaoLuarSeq, \cutoff, Pwhite(900, 2400, inf)); // Veiled, nocturnal tone
// Pbindef(\carrilhaoLuarSeq, \cutoff, Pwhite(1800, 6200, inf)); // Revert cutoff
// Pbindef(\carrilhaoLuarSeq, \rq, Pwhite(0.12, 0.25, inf)); // More resonant glassy ping
// Pbindef(\carrilhaoLuarSeq, \rq, Pwhite(0.18, 0.45, inf)); // Revert rq
// Pbindef(\carrilhaoLuarSeq, \shimmer, Pwhite(2.0, 3.8, inf)); // Metallic incense-censer overtones
// Pbindef(\carrilhaoLuarSeq, \shimmer, Pwhite(0.5, 2.2, inf)); // Revert shimmer
// Pbindef(\carrilhaoLuarSeq, \atk, Pwhite(0.15, 0.45, inf)); // Soft bowed swell attack
// Pbindef(\carrilhaoLuarSeq, \atk, Pwhite(0.01, 0.08, inf)); // Revert atk
// Pbindef(\carrilhaoLuarSeq, \rel, Pwhite(4.5, 7.5, inf)); // Long cathedral decay
// Pbindef(\carrilhaoLuarSeq, \rel, Pwhite(2.2, 5.2, inf)); // Revert rel
// Pbindef(\carrilhaoLuarSeq, \pan, Pwhite(-0.25, 0.25, inf)); // Narrow central halo
// Pbindef(\carrilhaoLuarSeq, \pan, Pwhite(-0.75, 0.75, inf)); // Revert pan
// Pbindef(\carrilhaoLuarSeq, \amp, 0.23); // Louder chimes
// Pbindef(\carrilhaoLuarSeq, \amp, 0.19); // Revert amp
// Pbindef(\carrilhaoLuarSeq, \t_trig, Pwrand([1, 0], [0.65, 0.35], inf)); // Sparse breathing rests
// Pbindef(\carrilhaoLuarSeq, \t_trig, 1); // Revert t_trig
// -- Effect slots --
// Ndef(\nevoaAlva).set(\wet10, 0.75); // Deep misty reverb halo
// Ndef(\nevoaAlva).set(\wet10, 0.45); // Revert nevoaAlva wet10
// Ndef(\carrilhaoLuar).set(\wet10, 0.80); // Submerged lunar reverb
// Ndef(\carrilhaoLuar).set(\wet10, 0.50); // Revert carrilhaoLuar wet10
// Ndef(\carrilhaoLuar).set(\wet11, 0.65); // Cascading stereo echo trails
// Ndef(\carrilhaoLuar).set(\wet11, 0.32); // Revert carrilhaoLuar wet11
// -- Combined scene variation & dry reset --
// (Ndef(\nevoaAlva).xset(\freq, 49.0, \mistCutoff, 2400, \drift, 0.018); Ndef(\carrilhaoLuar).set(\wet10, 0.75, \wet11, 0.55); Pbindef(\carrilhaoLuarSeq, \dur, Pwhite(1.5, 4.0, inf), \atk, 0.2, \rel, 6.0);); // Vast lunar cathedral scene
// (Ndef(\nevoaAlva).set(\wet10, 0.0); Ndef(\carrilhaoLuar).set(\wet10, 0.0, \wet11, 0.0);); // Dry reset for both layers

