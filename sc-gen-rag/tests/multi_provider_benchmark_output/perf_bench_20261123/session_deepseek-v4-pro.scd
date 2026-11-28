// PERFORMANCE BENCHMARK: DeepSeek V4 Pro (openrouter:deepseek/deepseek-v4-pro)
// Date: 2026-11-23T12:50:55.940842+00:00


// ROUND 01 | MODE: APPEND | STATUS: PASS
(
Ndef(\planicieGelo, { |amp=0.15, pan=0, scrapeCut=1400, scrapeQ=0.15, grainRate=7, grainPitch=620, grainDecay=0.07, breathFreq=65, breathDetune=0.25, breathAmp=0.35, windAmp=0.3|
	var scrape, crackle, dust, grainEnv, grains, breath, wind, sig;

	// Ice blades scraping on unstable crystal: resonant noise with micro-jitter
	scrape = WhiteNoise.ar(0.22) * 0.5;
	scrape = scrape + (Saw.ar(scrapeCut * 0.5, 0.07) * 0.1);
	scrape = BPF.ar(scrape, scrapeCut.clip(400, 9500), scrapeQ.clip(0.03, 0.7));
	scrape = scrape * LFNoise0.kr(9).range(0.25, 1.0);

	// Irregular granular crackles like hooves: dust-triggered micro-grains
	dust = Dust.ar(grainRate.clip(0.5, 80));
	grainEnv = Decay2.ar(dust, 0.001, grainDecay.clip(0.005, 0.3));
	grains = SinOsc.ar(grainPitch * TRand.ar(0.92, 1.08, dust)) * grainEnv;
	grains = grains + (BPF.ar(WhiteNoise.ar, 2800, 0.18) * Decay2.ar(dust, 0.0005, 0.02) * 0.7);

	// Harmonic glacial breath: slowly swelling detuned sines
	breath = SinOsc.ar(breathFreq * (1 + (0 - breathDetune))) * 0.32;
	breath = breath + (SinOsc.ar(breathFreq * (1 + breathDetune)) * 0.32);
	breath = breath + (SinOsc.ar(breathFreq * 2.003) * 0.14);
	breath = breath * LFTri.kr(0.04).range(0.25, 0.95);

	// Icy wind bed
	wind = PinkNoise.ar(0.08) * LFNoise1.kr(0.08).range(0.3, 0.8);

	sig = LeakDC.ar((scrape * 0.12) + (grains * 0.8) + (breath * breathAmp) + (wind * windAmp));
	Pan2.ar(sig * amp, pan);
}).fadeTime_(3).play;

Pbindef(\planicieGeloSeq,
	\dur, Pseq([0.75, 0.5, 0.25, 0.5, 0.25, 0.125, 0.375, 0.125], inf),
	\scrapeCut, Pseq([700, 950, 1300, 1800, 2400, 3300, 4700, 6200], inf),
	\scrapeQ, Pseq([0.5, 0.42, 0.35, 0.28, 0.22, 0.18, 0.14, 0.11], inf),
	\grainRate, Pseq([3, 5, 8, 12, 18, 26, 38, 52], inf),
	\grainPitch, Pseq([380, 440, 560, 720, 910, 1200, 1600, 2100], inf),
	\grainDecay, Pseq([0.16, 0.12, 0.09, 0.07, 0.055, 0.04, 0.03, 0.02], inf),
	\breathFreq, Pseq([52, 55, 58, 61, 65, 70, 76, 82], inf),
	\breathDetune, Pwhite(0.12, 0.45, inf),
	\breathAmp, Pseq([0.1, 0.14, 0.18, 0.22, 0.28, 0.34, 0.4, 0.48], inf),
	\windAmp, Pwhite(0.18, 0.42, inf),
	\amp, Pseq([0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.22, 0.25], inf),
	\pan, Pwhite(-0.5, 0.5, inf)
);
Ndef(\planicieGelo)[1] = \set -> Pbindef(\planicieGeloSeq);

// Pbindef(\planicieGeloSeq).stop; Ndef(\planicieGelo).fadeTime = 2; Ndef(\planicieGelo).clear(2); // Rollback: remove this instrument
)


// ROUND 02 | MODE: COMPOSE | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 03 | MODE: DESIGN | STATUS: FALLBACK
(
Ndef(\safe, { SinOsc.ar(220) * 0.05!2 }).play;
)


// ROUND 04 | MODE: GENERATE | STATUS: PASS
(
// --- ADD_INSTRUMENT: \nevoaAlva (autonomous white mist + deep subterranean resonance, slowly mutating) ---
Ndef(\nevoaAlva).fadeTime = 6;
Ndef(\nevoaAlva, { |amp=0.18, pan=0, mistCut=1400, mistQ=0.25, subFreq=45, subAmp=0.12, shimmer=0.5|
    var lagCut = Lag.kr(mistCut, 5);
    var lagQ = Lag.kr(mistQ, 5);
    var lagSub = Lag.kr(subFreq, 5);
    var lagSubAmp = Lag.kr(subAmp, 5);
    var lagShimmer = Lag.kr(shimmer, 5);
    var mistL, mistR, sub, shimmerL, shimmerR, sigL, sigR, sig;

    mistL = BPF.ar(WhiteNoise.ar(0.38), lagCut * SinOsc.kr(0.09).range(0.85, 1.15), lagQ.clip(0.05, 0.9));
    mistR = DelayC.ar(mistL, 0.06, SinOsc.kr(0.07).range(0.008, 0.035));

    sub = SinOsc.ar(lagSub) + (SinOsc.ar(lagSub * 2.0) * 0.25);

    shimmerL = SinOsc.ar(lagSub * 9.01, 0, 0.08 * lagShimmer) * SinOsc.kr(0.05).range(0, 1);
    shimmerR = SinOsc.ar(lagSub * 11.07, 0, 0.07 * lagShimmer) * SinOsc.kr(0.08).range(0, 1);

    sigL = mistL + (sub * lagSubAmp) + shimmerL;
    sigR = mistR + (sub * lagSubAmp) + shimmerR;

    sig = LeakDC.ar([sigL, sigR]);
    if(sig.isKindOf(Collection)) { Balance2.ar(sig[0], sig[1], pan, amp) } { Pan2.ar(sig, pan, amp) };
}).play;

Ndef(\nevoaAlva)[10] = \filter -> { |in|
    FreeVerb2.ar(in[0], in[1], 1.0, 0.68, 0.22);
};
Ndef(\nevoaAlva).set(\wet10, 0.18);

Pbindef(\nevoaSeq,
    \dur, Pseq([8, 6, 10, 7], inf),
    \mistCut, Pexprand(700, 2600, inf),
    \mistQ, Pwhite(0.12, 0.4, inf),
    \subFreq, Pseq([45, 49, 42, 52], inf),
    \subAmp, Pwhite(0.05, 0.18, inf),
    \shimmer, Pwhite(0.3, 0.9, inf)
);
Ndef(\nevoaAlva)[1] = \set -> Pbindef(\nevoaSeq);

// --- ADD_INSTRUMENT: \carrilhaoLunar (translucent lunar chimes with microtonal collisions) ---
Ndef(\carrilhaoLunar).fadeTime = 4;
Ndef(\carrilhaoLunar, { |freq=440, amp=0.12, pan=0, t_trig=0, decay=3.0, brightness=1.0, modIdx=0.6|
    var exciter, partials, amps, dtimes, bell, shimmerPart, sig;

    exciter = EnvGen.ar(Env.perc(0.001, 0.035), t_trig);
    partials = [1.0, 1.503, 2.113, 2.956, 4.23];
    amps = [1.0, 0.65, 0.4, 0.2, 0.1];
    dtimes = [1.0, 0.75, 0.5, 0.3, 0.2]; // normalized decay scaling

    bell = DynKlank.ar(Ref([partials, amps, dtimes]), exciter, freq, 0, decay);
    bell = bell * brightness;

    shimmerPart = SinOsc.ar(freq * 3.01, 0, 0.12 * EnvGen.ar(Env.perc(0.02, decay * 0.4), t_trig)) * (1 + SinOsc.kr(0.2, 0, modIdx));

    sig = bell + shimmerPart;
    sig = LeakDC.ar(sig).tanh;
    Pan2.ar(sig * amp, pan);
}).play;

Ndef(\carrilhaoLunar)[10] = \filter -> { |in|
    FreeVerb2.ar(in[0], in[1], 1.0, 0.82, 0.3);
};
Ndef(\carrilhaoLunar).set(\wet10, 0.3);

Pbindef(\carrilhaoLunarSeq,
    \dur, Pwrand([0.75, 1.5, 2.25, 3.0], [0.3, 0.3, 0.25, 0.15], inf),
    \midinote, Pseq([60, 62, 64, 67, 69, 71, 74, 76], inf),
    \scale, Scale.harmonicMinor,
    \root, 2,
    \octave, Pwrand([5, 6], [0.7, 0.3], inf),
    \detune, Pwhite(-0.12, 0.12, inf),
    \decay, Pwhite(2.0, 5.0, inf),
    \brightness, Pwhite(0.7, 1.2, inf),
    \modIdx, Pwhite(0.2, 0.8, inf),
    \amp, Pwhite(0.08, 0.14, inf),
    \pan, Pwhite(-0.7, 0.7, inf),
    \t_trig, 1
);
Ndef(\carrilhaoLunar)[1] = \set -> Pbindef(\carrilhaoLunarSeq);
)

