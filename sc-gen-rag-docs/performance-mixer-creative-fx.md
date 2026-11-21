# Adaptive Performance Mixer — Creative Performance FX Architecture, Emulation, Impact & Stress Report

## 1. Motivation: Dynamizing Live X-Append Sessions

In **X-Append** live-coding sessions (`Append`, `Generate`, `Compose`, and `Design`), waiting 5–25 seconds for an LLM API round-trip and parallel validation (`-i scval`) can create static musical plateaus if existing voices simply loop unchanged.

The **Adaptive Performance Mixer** expands from 5 **Core Mixing FX** (`Filter`, `Distortion`, `Compressor`, `Delay`, `Reverb`) to **10 per-track insert FX** by adding **5 Creative Performance FX** purpose-built for live gesture manipulation during API wait windows and structural transitions:

1. **Stutter / Micro-Looper** (`\scPerfFxStutter2`)
2. **Spectral Freeze / Smear / Scramble** (`\scPerfFxSpectral2`)
3. **Pitch / Frequency Shifter + Shimmer** (`\scPerfFxPitch2`)
4. **Rhythmic Gate / Tremolo / Auto-Pan / Ring-Mod** (`\scPerfFxGate2`)
5. **Modal Chord Resonator** (`\scPerfFxReson2`)

All 10 FX run on **100% vanilla SuperCollider UGens** (zero `sc3-plugins` dependency), allocate zero overhead on the parallel validation server (`SCClassLibrary/scide_scqt/` is automatically excluded under `-i scval`), and accept parameter automation directly over loopback UDP `/n_set` from the native Qt C++ docklet (`< 0.2 ms` control latency, zero `sclang` interpreter blocking, zero `History` pollution).

---

## 2. Research & Vanilla-SuperCollider Emulation Plan

Each Creative FX was designed by mapping proven live electronic, DJ, and Eurorack performance processors onto built-in SuperCollider audio UGens:

| Creative FX | Live Hardware / DAW Inspiration | Vanilla SC DSP Architecture | Why It Excels During API Waits |
|---|---|---|---|
| **Stutter / Micro-Looper** | Ableton *Beat Repeat*, Roland *SP-404 DJFX Looper*, Chase Bliss *MOOD* | Continuous 2 s stereo non-RT circular `Buffer` (`BufWr` + `Phasor`); `hold` freezes write-head and loops a windowed (`BufRd`, cubic interpolation, 7% trapezoid fade) slice with reverse/varispeed (`-2x..+2x`) and randomized `TRand` read-offset jitter | Instant DJ-style beat-repeat risers, tape-stop/reverse glitches, and rhythmic fills before a new AI voice lands |
| **Spectral Freeze / Smear / Scramble** | Ableton *Spectral Time*, Mutable Instruments *Clouds*, *GRM Freeze* | Dual 1024-pt stereo `FFT` → `PV_MagFreeze` → `PV_MagSmear` (0–16 bins) → `PV_BinScramble` (6 Hz re-trigger) → `IFFT` → `LeakDC` + `LPF` tone control | One-click `FRZ` holds the current chord/timbre as an infinite crystalline drone bed while the next prompt generates |
| **Pitch / Freq Shifter + Shimmer** | Eventide *MicroPitch*, Valhalla *Shimmer*, *Bode Frequency Shifter* | Stereo `PitchShift` (`-24..+24 st`, 150 ms grain window, pitch/time dispersion) → `FreqShift` (`-450..+450 Hz` Hilbert SSB) → `.tanh` soft-clipped `LocalIn`/`LocalOut` feedback loop (`≤ 0.65`, 8.5 kHz LPF) | Harmonic +12 st octave shimmer washes, dark -12 st sub-drops, or metallic inharmonic Bode sweeps |
| **Rhythmic Gate / Mod** | Hardware *Trance Gate*, *Auto-Pan*, *Ring Modulator* | 4-mode `Select.ar` processor: `Gate` (smoothed `LFPulse` with variable duty), `Trem` (`SinOsc` AM), `AutoPan` (`Balance2`), `RingMod` (audio-rate `SinOsc` carrier `rate × 40 Hz`), plus `LFNoise0` stochastic rate `chaos` | Transforms static ambient drones or held chords into kinetic rhythmic pulses in one click |
| **Modal Chord Resonator** | Ableton *Resonators*, Mutable Instruments *Rings* | 4-voice stereo `Ringz` modal resonator bank per mode (`Minor`, `Major`, `Fifths`, `Metal`) with slight stereo detuning (`1.004×` on R), LFO pitch `sweep`, and `LeakDC` + `.tanh` output safety | Turns noise, percussion, or dry plucks into pitched harmonic pads and rising tension swells |

---

## 3. Signal Chain Architecture & Buffer Safety

### 3.1 Strict Per-Track Insert Ordering

Every active track (`Ndef`, `submix`, standalone `Pbindef`, or `Design` master channel strip) maintains its own `stripGroup` executing strictly in DAW signal-chain order before the core strip (`\scPerfMixerCore2` / `\scPerfMixerCoreOut2`):

```
Track Audio Bus (Stereo)
  └─► [1] Distortion       (\scPerfFxDist2)      — Core FX
  └─► [2] Filter           (\scPerfFxFilter2)    — Core FX
  └─► [3] Compressor       (\scPerfFxComp2)      — Core FX
  └─► [4] Gate / Mod       (\scPerfFxGate2)      — Creative FX (chops dynamics before resonators/time FX)
  └─► [5] Resonator        (\scPerfFxReson2)     — Creative FX (excites modal chords from gated transients)
  └─► [6] Pitch / Shimmer  (\scPerfFxPitch2)     — Creative FX (shifts pitched/resonant material)
  └─► [7] Stutter          (\scPerfFxStutter2)   — Creative FX (captures & glitches live phrase)
  └─► [8] Spectral         (\scPerfFxSpectral2)  — Creative FX (freezes/smears phrase before tail FX)
  └─► [9] Delay            (\scPerfFxDelay2)     — Core FX (echoes glitches & frozen swells)
  └─► [10] Reverb          (\scPerfFxReverb2)    — Core FX (washes entire chain in space)
  └─► [Core Strip]         (Gain, Balance2 Pan, Mute/SoloDim, 15 Hz SendPeakRMS)
```

Every FX SynthDef uses a clickless 15 ms `Linen.kr(gate, 0.015, 1.0, 0.015, doneAction: 2)` envelope driving `XOut.ar(bus, env, outSig)`, so toggling any insert on or off mid-performance never pops or clicks.

### 3.2 Atomic Non-RT Buffer Lifecycle (Zero Race / Zero Crash)

Three FX (`Delay`, `Stutter`, `Spectral`) allocate stereo non-real-time `Buffer`s so they consume **0 KB** of `scsynth`'s real-time `memSize` heap (which `ScPerfMixer` also floors to `64 MB` pre-boot).

Because `/b_alloc` runs asynchronously on `scsynth`'s NRT thread while `/s_new` runs synchronously on the RT audio thread, naive `Buffer.alloc` + `Synth(...)` causes two classic failure modes under rapid toggling:
- `FFTBase_Ctor error: Buffer N not initialised` / `buffer size (96000) not a power of two` (when `/s_new` executes before `/b_alloc` finishes, or aliases a recently freed buffer ID).
- Use-after-free `0xC0000005` crash if `Buffer.free` executes while an `FFT` / `BufRd` synth is still fading out.

`ScPerfMixer.setFxEnabled` eliminates both races completely:
1. **Atomic server-side completion chain**: allocates client `Buffer.new` + `Synth.basicNew` (giving immediate `nodeID` sync to Qt), then dispatches `bL.alloc({ bR.allocMsg({ spawnMsg }) })`. `scsynth` guarantees `bL` and `bR` are fully allocated and zeroed at the exact frame count (`1024` for `Spectral`, `sr * 2` for `Delay`/`Stutter`) before `/s_new` runs.
2. **`/n_end`-synchronized buffer release**: a `SimpleController` on `newSynth` listens for `\n_go` (immediately gating cancelled in-flight synths) and `\n_end` (releasing `bL` and `bR` 30 ms *after* `scsynth` confirms node termination), backed by an idempotent `freeBufsOnce` safety fallback for `CmdPeriod` or track teardown.

### 3.3 Native Qt C++ UI Layout

- **Channel Strip (`MixerChannelStrip`)**: displays prompt-indexed track badges (`A1 Capitu`, `C2 bassSeq`, `D1 cavernaFX`), vertical stereo Peak/RMS meter, volume fader, pan knob, Mute/Solo, `Fade Out` stop button, and **10 compact FX pills** arranged in two rows:
  - Row 0 (Core): `FL`, `DS`, `CM`, `DL`, `RV`
  - Row 1 (Creative): `ST`, `SP`, `PT`, `GT`, `RS` (clicking any Creative pill selects the track and switches the inspector to the Creative tab)
- **Tabbed FX Inspector (`MixerFxInspector`)**: houses a compact `QTabWidget` switching cleanly between **`Core FX (5)`** and **`Creative FX (5)`**, each presenting 5 compact 174 px 2-row-knob cards in a horizontal scroll area with dedicated instant **`HOLD`** (Stutter) and **`FRZ`** (Spectral) toggle buttons.
- **Sync Protocol**: `ScPerfMixer.pushSync` sends a 17-field YAML array per track (`[id, label, kind, meterId, numCh, busIdx, coreId, distId, compId, delayId, reverbId, filterId, stutterId, spectralId, pitchId, gateId, resonId]`).

---

## 4. Creative FX Parameter Reference

| FX Slot & SynthDef | Control | Range | Default | Behavior |
|---|---|---|---|---|
| **Stutter** (`\scPerfFxStutter2`) | `hold` | `0` / `1` | `0` | Instant `HOLD` latch: freezes circular buffer write head and loops captured slice |
| | `slice` | `0.02 – 0.80 s` | `0.125 s` | Loop slice length (20 ms rapid buzz to 800 ms phrase repeat) |
| | `rate` | `-2.0 – +2.0x` | `+1.0x` | Playback speed & direction (negative plays captured slice in reverse; deadband `< 0.08` clamped safely) |
| | `jitter` | `0.0 – 1.0` | `0.0` | Per-slice randomized read-head offset for micro-granular stutter textures |
| | `mix` | `0.0 – 1.0` | `1.0` | Dry/wet crossfade (passes 100% dry automatically while `hold = 0`) |
| **Spectral** (`\scPerfFxSpectral2`) | `freeze` | `0` / `1` | `0` | Instant `FRZ` latch (`PV_MagFreeze`): holds current 1024-bin spectrum indefinitely |
| | `smear` | `0.0 – 1.0` | `0.25` | Averages across `0..16` adjacent FFT magnitude bins (`PV_MagSmear`) for glass/pad blurring |
| | `scramble` | `0.0 – 1.0` | `0.0` | Randomizes spectral bin positions at 6 Hz (`PV_BinScramble`) for crystalline shimmer/glitch |
| | `tone` | `300 – 18000 Hz` | `8000 Hz` | Post-IFFT low-pass filter to tame upper-bin aliasing/brightness |
| | `mix` | `0.0 – 1.0` | `0.60` | Dry/wet blend (keep at 50–80% while frozen so live track plays over its own frozen ghost) |
| **Pitch / Shimmer** (`\scPerfFxPitch2`) | `semis` | `-24 – +24 st` | `+12 st` | Granular pitch shift (`PitchShift`, 150 ms window) |
| | `freqShift` | `-450 – +450 Hz` | `0 Hz` | Linear Hilbert SSB frequency shift (`FreqShift`) for metallic/bell detuning |
| | `disp` | `0.0 – 1.0` | `0.10` | Pitch & time grain dispersion for lush chorus/cloud diffusion |
| | `feedback` | `0.0 – 0.65` | `0.25` | Soft-clipped feedback loop for ascending/descending shimmer cascades |
| | `mix` | `0.0 – 1.0` | `0.40` | Dry/wet crossfade |
| **Gate / Mod** (`\scPerfFxGate2`) | `mode` | `0..3` | `0` (`Gate`) | `0 = Gate`, `1 = Trem` (sine AM), `2 = AutoPan`, `3 = RingMod` |
| | `rate` | `0.25 – 24 Hz` | `4.0 Hz` | Modulation frequency (RingMod carrier scales to `rate × 40 Hz` = `20..960 Hz`) |
| | `depth` | `0.0 – 1.0` | `0.80` | Modulation / chopping depth |
| | `duty` | `0.08 – 0.92` | `0.50` | Pulse width in `Gate` mode (staccato `0.15` to pumping `0.75`) |
| | `chaos` | `0.0 – 1.0` | `0.0` | `LFNoise0` stepped rate randomization (`±60%`) for generative broken rhythms |
| **Resonator** (`\scPerfFxReson2`) | `mode` | `0..3` | `0` (`Minor`) | `0 = Minor` (`1, 1.189, 1.498, 2`), `1 = Major`, `2 = Fifths`, `3 = Metal` (`1, 1.732, 2.714, 4.131`) |
| | `pitch` | `36 – 84` (`C2–C6`) | `57` (`A3`) | Root MIDI note of the 4-voice modal chord bank |
| | `decay` | `0.04 – 3.0 s` | `0.60 s` | Modal ring-out decay time (`Ringz`) |
| | `sweep` | `0.0 – 1.0` | `0.15` | Internal LFO frequency modulation depth & speed (`0.35–2.85 Hz`) |
| | `mix` | `0.0 – 1.0` | `0.45` | Dry/wet crossfade |

---

## 5. Live API-Wait Performance Recipes (5–25 s Transitions)

1. **The Spectral Freeze Bridge (10–20 s wait)**:
   - Enable **`SP`** on a harmonic pad/bell track → click **`FRZ`** on a pleasing chord → raise `Smear` (`0.55`) and `Mix` (`0.75`) → slowly sweep `Tone` down to `1.8 kHz` and back up as the new X-Append voice fades in → release **`FRZ`**.
2. **DJ Stutter Riser into New Voice Drop (4–8 s wait)**:
   - Enable **`ST`** on a percussion or lead track → click **`HOLD`** → sweep `Slice` from `250 ms` down to `35 ms` while dragging `Rate` to `+1.5x` or `-1.0x` → optionally add **`FL`** (HPF sweep up) → release **`HOLD`** the instant the new voice evaluates.
3. **Drone-to-Groove Kinetic Injection (10–25 s wait)**:
   - Enable **`GT`** (`Gate`, `Rate 6 Hz`, `Duty 0.30`, `Chaos 0.35`) followed by **`DL`** (`Time 0.375 s`, `Spread 0.70`) on a slow `Ndef` texture to synthesize an instant polyrhythmic groove without writing a single line of code.
4. **Celestial Shimmer Wash (10–20 s wait)**:
   - Enable **`PT`** (`Semis +12`, `Disp 0.35`, `Fdbk 0.50`, `Mix 0.45`) → **`RV`** (`Size 0.85`, `Mix 0.45`) on any melodic voice to bloom an orchestral halo over the mix while Compose/Append generates the next section.
5. **Modal Tension Swell (5–15 s wait)**:
   - Enable **`RS`** (`Fifths` or `Metal`, `Decay 1.8 s`, `Mix 0.50`) on a rhythmic or noisy voice and sweep `Pitch` up by fifths/octaves to build harmonic tension before resolving when the new AI block drops.

---

## 6. Empirical Resource, Memory & Latency Impact Analysis

Measured empirically on Windows WASAPI (`48 kHz`, `blockSize = 64`, `scsynth` 3.15.0-dev) via `sc-gen-rag/tests/test_perf_mixer_stress.py::test_perf_mixer_per_fx_impact_benchmark`. Each FX was enabled simultaneously across **8 active stereo `Ndef` voices** (with `Stutter` `hold = 1` and `Spectral` `freeze = 1, smear = 0.5, scramble = 0.3` engaged for worst-case active DSP) and averaged across 12 `scsynth` status samples (`0.1 s` intervals).

### 6.1 Per-Track Empirical Impact Table

| Component / FX | Group | `Δ avgCPU / track` | `Δ peakCPU / track` | `+UGens / track` | Non-RT Buffers / track | Non-RT RAM / track (@ 48 kHz) | RT `memSize` / track | Added Audio Latency |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| *Dry Baseline (8 voices)* | — | *(1.232% total)* | *(2.261% total)* | *(264 total)* | `0` | `0 KB` | `0 KB` | `0 ms` |
| **Core Channel Strip** | Core | `+0.030%` | `+0.045%` | `+14` | `0` | `0 KB` | `0 KB` | `0 ms` |
| **Filter** (`FL`) | Core | `+0.238%` | `+0.496%` | `+44` | `0` | `0 KB` | `0 KB` | `0 ms` |
| **Distortion** (`DS`) | Core | `+0.281%` | `+0.576%` | `+53` | `0` | `0 KB` | `0 KB` | `0 ms` |
| **Compressor** (`CM`) | Core | `+0.121%` | `+0.608%` | `+22` | `0` | `0 KB` | `~0.5 KB` | `0 ms` |
| **Delay** (`DL`) | Core | `+0.458%` | `+0.545%` | `+38` | `2 × 96,000 f` | `750 KB` | `0 KB` | `0 ms` (wet delayed) |
| **Reverb** (`RV`) | Core | `+0.336%` | `+0.630%` | `+20` | `0` | `0 KB` | `~140 KB` | `0 ms` (wet pre-delayed) |
| **Stutter** (`ST`) | Creative | `+0.317%` | `+0.555%` | `+55` | `2 × 96,000 f` | `750 KB` | `0 KB` | `0 ms` |
| **Spectral** (`SP`) | Creative | `+0.530%` | `+0.995%` | `+32` | `2 × 1,024 f` | `8 KB` | `~12 KB` | **`21.3 ms` wet** (1024-pt FFT @ 48 kHz) |
| **Pitch / Shimmer** (`PT`) | Creative | `+0.415%` | `+0.932%` | `+34` | `0` | `0 KB` | `~115 KB` | `0 ms` dry / ~75 ms grain wet |
| **Gate / Mod** (`GT`) | Creative | `+0.127%` | `+0.187%` | `+46` | `0` | `0 KB` | `0 KB` | `0 ms` |
| **Resonator** (`RS`) | Creative | `+0.844%` | `+1.423%` | `+155` | `0` | `0 KB` | `0 KB` | `0 ms` |

### 6.2 Scaling & Headroom Takeaways

- **Idle Core Strip overhead is negligible**: `+0.030%` avgCPU per track (`+0.24%` total for 8 active voices).
- **Typical Live Session (6 voices, 2–3 FX per voice)**: consumes roughly **`~5–8%` total `scsynth` CPU** and **`< 4 MB` non-RT buffer RAM**, leaving > 85% DSP headroom for AI-generated voices.
- **Heaviest Single FX**: **Modal Resonator** (`+0.844%` avgCPU, `+155` UGens/track) evaluates 4 parallel 4-voice stereo `Ringz` banks so switching modes (`Minor` / `Major` / `Fifths` / `Metal`) is 100% glitch-free. Even 8 simultaneous Resonators total only `8.23%` CPU.
- **Buffer Budget (`numBuffers = 1024` default)**: Each voice with all 3 buffer-backed FX (`Delay` + `Stutter` + `Spectral`) uses `6` buffers (`~1.51 MB` non-RT RAM, `0 KB` RT `memSize`). 10 fully loaded voices use `60 / 1024` buffers (`5.9%`) and `~15.1 MB` system RAM.
- **Validation Server Impact**: `0.000%` CPU, `0` UGens, `0` buffers on `-i scval` (`ScPerfMixer` class file is completely skipped during validation class-library compile).

---

## 7. Automated Stress Testing & Validation Summary

Full automated verification lives in [`sc-gen-rag/tests/test_perf_mixer_stress.py`](../sc-gen-rag/tests/test_perf_mixer_stress.py) (`pytest sc-gen-rag/tests/test_perf_mixer_stress.py -v -s`) alongside the core validator/parser regression suites (`29 passed`).

| Test Case | Verified Behaviors & Measured Results | Status |
|---|---|---|
| `test_classlib_compile_and_scval_isolation` | Compiles repo `SCClassLibrary` under `-i scqt` (`ScPerfMixer` loaded, `isIDEProcess == true`) and under `-i scval` (`ScPerfMixer` absent, zero validation overhead). | **PASSED** |
| `test_perf_mixer_per_fx_impact_benchmark` | Benchmarks all 10 FX across 8 stereo tracks vs. dry & core-strip baselines; asserts zero `alloc failed`, zero `FFTBase_Ctor error`, and zero `no buffer data`. | **PASSED** |
| `test_perf_mixer_full_4_use_cases_and_stress` | Exercises **Append/Generate** (hot-swap survival, bound `Pbindef` dedup, all 10 FX simultaneous, `Fade Out`), **Compose** (`Pbindef` + `Ndef` + `submix` lifecycle & cue restart), **Design** (`~fxSynth` master strip + 4 Creative FX + teardown), **160+ direct UDP `/n_set` sweeps** (all 10 FX modes/params + 60 Hz fader/pan burst), **200+ live 15 Hz finite meter packets**, **Extreme 10-track × 10-FX load** (`tracks=10`, `numSynths=140`, `numUGens=5464`, `numBufs=60`, `avgCPU=34.33%`, `peakCPU=40.43%`), **30× rapid buffer-backed FX toggle churn** (`stutter`/`spectral`/`delay` every 25 ms), **8× global bypass/re-enable cycles**, and **`CmdPeriod` zero-leak check** (`bufferAllocator.blocks.size` returns cleanly to baseline). | **PASSED** |

### Key Stress-Test Finding & Fix

During initial stress testing of the 30× rapid toggle churn + 8× bypass/re-enable phase, `scsynth` emitted `FFTBase_Ctor error: buffer size (96000) not a power of two` and exited with `0xC0000005` due to async `/b_alloc` racing `/s_new` and timed `defer(..., 0.15)` buffer frees racing active `FFT` synths. Upgrading `ScPerfMixer.sc` to **atomic nested completion messages** (`bL.alloc({ bR.allocMsg({ spawnMsg }) })`) plus **`\n_end`-synchronized buffer freeing** eliminated every buffer warning and crash permanently (now enforced by explicit assertions against `FFTBase_Ctor error` and `no buffer data` in both benchmark and stress tests).

---

## 8. Key Source Files

- **SuperCollider DSP & Sync Engine**: [`SCClassLibrary/scide_scqt/ScPerfMixer.sc`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc)
- **Native Qt C++ Performance Mixer Docklet**: [`editors/sc-ide/widgets/perf_mixer_widget.hpp`](../editors/sc-ide/widgets/perf_mixer_widget.hpp) & [`editors/sc-ide/widgets/perf_mixer_widget.cpp`](../editors/sc-ide/widgets/perf_mixer_widget.cpp)
- **Empirical Benchmark & Extreme Stress Suite**: [`sc-gen-rag/tests/test_perf_mixer_stress.py`](../sc-gen-rag/tests/test_perf_mixer_stress.py)
