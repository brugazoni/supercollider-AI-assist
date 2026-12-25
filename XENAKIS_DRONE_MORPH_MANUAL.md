# XENAKIS DRONE MORPH: MASTER TECHNICAL MANUAL & ARCHITECTURAL REFERENCE
**Unified 2D Stochastic Drone Synthesizer (Definite Pitches, Dynamic Timbre & Modulation Matrix Edition)**  
*Theoretical Foundations, Calibrated Microtonal Drift, Timbral Flux, Rhythmic Tremolo, Cycling MSEGs, Multi-Source Modulation Matrix, loopMIDI, and Max 9 OSC Integration*

---

## 1. THEORETICAL & MATHEMATICAL FOUNDATIONS

This synthesizer is modeled upon the composition-theoretical principles developed by **Iannis Xenakis** and comprehensively analyzed in **Peter Hoffmann’s dissertation** (*Music Out of Nothing? A Rigorous Approach to Algorithmic Composition by Iannis Xenakis*, Technische Universität Berlin, 2009).

### 1.1 Dynamic Stochastic Synthesis (GENDYN) with Contained Pitch Identity
In Xenakis's GENDYN, the time-domain waveform is generated directly through **second-order random walks** of amplitude ($y_i$) and duration ($x_i$) breakpoints:

$$x_{i}(t) = x_{i}(t-1) + \Delta x_{i}(t)$$
$$y_{i}(t) = y_{i}(t-1) + \Delta y_{i}(t)$$

Where stepwidths $\Delta x_i$ and $\Delta y_i$ are drawn from continuous probability distribution functions bounded by **elastic mirrors**.

#### The Definite Note & Microtonal Bounding Architecture
In musical practice, when performing with external sequencers, DAWs, keyboards, or Max patches, the drone must frequently sound **definite, recognizable musical notes or chords** while still exploiting Xenakis's timbral richness. 
- In this revised edition, the average period $T = \sum \Delta x_i$ is **strictly anchored** to the target pitch $f_0$ sent via MIDI or OSC:
  $$\Delta x_{\text{avg}} = \frac{f_s}{N \cdot f_0}$$
- **Calibrated Microtonal Drift**: Pitch drift is strictly bounded within an adjustable microtonal window ($\pm \text{pitchDrift}$ cents, $0 \dots 50\text{ cents}$, default $12\text{ cents}$):
  $$f_{\text{actual}} = f_{\text{target}} \cdot 2^{\frac{\Delta \text{cents}}{1200}}$$
  This produces organic acoustic beating, chorusing, and harmonic friction without losing sight of the musical chord.
- **Calibrated Timbre Drift**: The intensity of waveform mutation, stepwidth expansion, and wavefolding is decoupled from pitch through a dedicated **Timbre Drift Intensity** macro ($0.0 \dots 1.0$), allowing the performer to dial between frozen, glassy organum and turbulent, metallic textures mid-performance.
- **Poisson Cloud Diffusion**: The granular dust spatter in Voice 4 is rounded and softened by routing through an internal high-diffusion feedback tank, eliminating harsh clicking artifacts and producing a velvety, deliberate atmospheric halo.

### 1.2 Continuous Probability Distributions in the Engine

| Distribution Type | Enum | Formula / Density Function $f(x)$ | Sonic Character |
| :--- | :---: | :--- | :--- |
| **Linear (Uniform)** | `0` | $f(x) = \frac{1}{b - a}$ | Flat white noise, maximum entropy |
| **Cauchy** | `1` | $f(x) = \frac{\alpha}{\pi (\alpha^2 + x^2)}$ | Heavy-tailed; occasional microtonal bursts |
| **Logistic** | `2` | $f(x) = \frac{\alpha e^{-\alpha x}}{(1 + e^{-\alpha x})^2}$ | S-shaped sigmoid dispersion, organic warmth |
| **Hyperbolic Cosine** | `3` | $f(x) = \frac{2 \alpha}{\pi (e^{\alpha x} + e^{-\alpha x})}$ | Steep center concentration; crystalline stability |
| **Arcus Sine** | `4` | $f(x) = \frac{1}{\pi \sqrt{1 - x^2}}$ | Pushes values toward mirror limits; bistable crunch |
| **Exponential** | `5` | $f(x) = \alpha e^{-\alpha x}$ | Asymmetric decays, granular Poisson spatter |

---

## 2. UNIFIED USER INTERFACE (NO TABS)

The synthesizer features a single, performative 3-pane layout ($1500 \times 860$ pixels) with zero tab switching:

```
+----------------------------------------------------------------------------------------------------------------------------------------+
|                                      XENAKIS DRONE MORPH MASTER // MODULATION MATRIX EDITION                                            |
+------------------------------------+-------------------------------------------+-------------------------------------------------------+
| LEFT PANE: 2D MORPH & BASE MACROS  | CENTER PANE: 6-VOICE POLYPHONIC CLOUD     | RIGHT PANE: MULTI-SOURCE MODULATION MATRIX            |
| ---------------------------------- | ----------------------------------------- | ----------------------------------------------------- |
| 2D STOCHASTIC MORPHING PAD         | Poly Mode: [Round-Robin|Unison|Target 1-6]| [MOD SOURCE 1: FLEXIBLE LFO]                          |
|   NW: Crystalline Pure (Glassy)    | [V1: Presence Bass]  [S] [Pan] MIDI: D2   |  [WAVE: SINE|SQUARE|RANDOM] [Freq] [Smooth] [Level]    |
|   NE: Swarm Apotheosis (Sparkles)  | [V2: Cauchy Sparkle] [S] [Pan] MIDI: A2   | [MOD SOURCE 2: DRAWABLE MSEG ENVELOPE]                |
|   SW: Punch Bass / Low Filter      | [V3: Lyra BPF Fold]  [S] [Pan] MIDI: D3   |  [Interactive EnvelopeView (1024-pt Wavetable)]       |
|   SE: Sieve Distortion / Spread    | [V4: Shimmer Cloud]  [S] [Pan] MIDI: F#3  |  [Rate Knob] [Phase Indicator]                        |
|                                    | [V5: Sieve Ribbon]   [S] [Pan] MIDI: A3   |  Presets: [Ramp Up] [Ramp Down] [Triangle] [Pluck]    |
| Quick Jump: [NW] [NE] [SW] [SE] [C]| [V6: Shimmer Chord]  [S] [Pan] MIDI: C#4  |           [Stochastic Sieve] (Auto-Redraws Graphic)   |
| [Wander Toggle] [Speed] [Clear]    |                                           |                                                       |
| [Timbre Drift] [Pitch Drift]       | (Per-Voice LED: STANDBY/ACTIVE/HELD/LATCH)| [MODULATION ROUTING MATRIX (-1.0 .. +1.0)]            |
| [Tremolo Depth] [Tremolo Rate]     | [S] = Voice Solo (Mutes non-soloed)       | (All depths start at 0.0; Double-Click resets to 0.0) |
| [Pan Width] [Drive] [VOLUME]       | [Pan] = Dedicated Voice Stereo Panning    |   DESTINATION     | LFO   | MSEG  | PAD X | PAD Y     |
|                                    |                                           |   Timbre Drift    | [num] | [num] | [num] | [num]     |
| (Direct XY Timbre Impact on all    | (Per-Voice Dedicated Effects:             |   Pitch Drift     | [num] | [num] | [num] | [num]     |
|  6 voices: drive, fold, sparkles,  |  V1 Drive, V2 Sparkles, V3 Manageable     |   Tremolo Rate    | [num] | [num] | [num] | [num]     |
|  shimmer, BPF, sieve distortion)   |  BPF, V4 Shimmer, V5 Distortion, V6 Spread|   Tremolo Depth   | [num] | [num] | [num] | [num]     |
|                                    |                                           |   Pan Width       | [num] | [num] | [num] | [num]     |
|                                    | (Starts in SILENT STANDBY on boot;        |   Master LPF      | [num] | [num] | [num] | [num]     |
|                                    |  awakens only upon incoming note arrival) |   Delay Mix       | [num] | [num] | [num] | [num]     |
|                                    |                                           |   Reverb Mix      | [num] | [num] | [num] | [num]     |
+------------------------------------+-------------------------------------------+-------------------------------------------------------+
| BOTTOM BAR: MACRO CONDUCTOR & MASTER SPATIAL FX                                                                                        |
| [Conductor ON/OFF] [Density p] [Field Dur Lambda] [Delay Time/FB/Mix] [Organic Reverb Dec/Mix] [Master LPF] [PANIC / STANDBY]         |
+----------------------------------------------------------------------------------------------------------------------------------------+
```

### 2.1 The Master 2D Stochastic Morphing Pad & Direct Timbral Impact

The 2D Morphing Pad is wired directly into the DSP synthesis cores of all 6 voices, providing dramatic, palpable timbral shifts whenever the crosshair moves across the 4 corners:

- **Horizontal Axis ($X \in [0.0, 1.0]$) — Spectral Order $\leftrightarrow$ Nonlinear Chaos**:
  - $X \to 0.0$ (Left): Pure hyperbolic distributions, minimal drive, gentle wavefolding, delicate sparkles, clean micro-glissando ribbons.
  - $X \to 1.0$ (Right): Saturated tape drive on V1, maximum Cauchy sparkles on V2, deep wavefolding on V3, high shimmer intensity on V4, aggressive asymmetric waveshaping distortion on V5, and wide harmonic spread on V6.
- **Vertical Axis ($Y \in [0.0, 1.0]$) — Spectral Register & Resonant Sculpting**:
  - $Y \to 0.0$ (Bottom): Deep resonant low frequencies, lower Lyra BPF cutoff ($300\text{ Hz}$), dense warm bass presence, extended slow breathing MSEG cycles ($8\text{s} \dots 25\text{s}$).
  - $Y \to 1.0$ (Top): Crystalline high-register excitation, elevated Lyra BPF cutoff ($6500\text{ Hz}$), intense high-register pitch-shifted shimmer, rapid micro-modulations ($0.15\text{s} \dots 1.2\text{s}$).

#### Morphing Pad Corner Characters:
- **North-West (`NW`, $X=0.0, Y=1.0$)**: *Crystalline Glassy Organum* — High-register clarity, transparent sine presence, subtle harmonic sparkles, clean resonant ribbons.
- **North-East (`NE`, $X=1.0, Y=1.0$)**: *Swarm Apotheosis* — Maximum Cauchy sparkles, wide open BPF, high pitch-shift shimmer cluster, and sizzling sieve distortion.
- **South-West (`SW`, $X=0.0, Y=0.0$)**: *Deep Sub-Bass Anchor* — Warm, rounded low presence, low-pass damped, soothing Poisson atmospheric halo.
- **South-East (`SE`, $X=1.0, Y=0.0$)**: *Turbulent Heavy Wavefold* — Crushing asymmetric distortion on Voice 5, heavy tape saturation on Voice 1, intense cross-modulation on Voice 3, wide detuned chord spread on Voice 6.
- **Center (`C`, $X=0.5, Y=0.5$)**: *Balanced Stochastic Equilibrium*.

### 2.2 Voice Solo System & Individual Voice Panning
- **Voice Solo (`[S]` Button / OSC `/xenakis/voice/<id>/solo`)**:
  - Clicking `[S]` solos that voice, instantly muting all non-soloed voices.
  - Multiple voices can be soloed simultaneously to audition sub-ensembles (e.g. Bass + Shimmer).
  - Clicking an active solo button toggles it off. If no voices are soloed, all unmuted voices return to normal playback.
  - Clear all solos globally via `/xenakis/solo/clear` or GUI.
- **Individual Voice Panning (`Pan` Slider / OSC `/xenakis/voice/<id>/pan`)**:
  - Each voice features an independent stereo pan slider ($-1.0$ full left, $0.0$ center, $+1.0$ full right).
  - Voice signals are panned via `Pan2.ar(sig, pan)` before summing into `~voiceMixBus`, allowing distinct spatial separation of each layer.
- **Polyphony Allocation Modes (`~polyMode`)**:
  - `0 = Round-Robin (Default)`: Incoming notes are sequentially distributed across voices 1 to 6.
  - `1 = Unison Stack`: Incoming notes trigger all 6 voices simultaneously at the target pitch or chord cluster.
  - `2..7 = Target Voice 1..6`: Incoming notes specifically trigger and control only that chosen voice (Voice 1 through Voice 6).

### 2.3 Modulation Matrix Features & Ergonomics
- **Zero-Depth Default**: The Modulation Matrix starts up with all 32 routing depths set strictly to `0.0`, ensuring total transparency until deliberately dialed in.
- **Double-Click Reset to 0.0**: Double-clicking any number box in the Modulation Matrix immediately resets its routing depth back to `0.0`.
- **Dynamic MSEG Visual Redraw**: Clicking any MSEG shape preset (`Ramp Up`, `Ramp Down`, `Triangle`, `Pluck`, `Stochastic Sieve`) or recalling via OSC instantly updates the internal 1024-point wavetable buffer and automatically redraws the curve graphics in the `EnvelopeView` widget.

### 2.4 Dynamic Scalable GUI & Auto-Fitting Architecture
- **Automatic Screen Resolution Detection**: On boot, the GUI inspects `Window.screenBounds`. For example, on a standard 1080p laptop display with Windows 125% DPI scaling (reporting $1536 \times 864$ pixels), the engine automatically scales the interface by **`0.90x`** ($1350 \times 774$ px), ensuring the full 3-pane interface and bottom bar fit comfortably on screen with ample taskbar clearance.
- **Dynamic Zoom Dropdown Menu**: A dedicated scaling menu is integrated directly into the upper-right corner of the Left Pane:
  - Presets: `70%`, `80%`, `85%`, `90% (Laptop)`, `100% (Full HD)`, `115%`, `130% (1440p)`, `150% (4K)`, and `Auto-Fit`.
  - Switching zoom instantly redraws the window, proportioning all coordinates, fonts, knobs, sliders, pads, and meters.
  - Re-scaling the GUI **does not interrupt the audio engine or stop background routines**.
- **Remote OSC Scaling**: Send `/xenakis/gui/scale <float 0.5 .. 2.0>` from Max or Python to dynamically resize the interface remotely.

### 2.2 Global Master FX Serial Insert Architecture & Wandering Decoupling

Master effects are applied **globally across the entire sound stage** in a deterministic serial chain on top of all 6 voices and all modulations:

```mermaid
flowchart LR
    subgraph Voices["Voices (~voiceGroup)"]
        V1["Voice 1 (Sub)"]
        V2["Voice 2 (Cluster)"]
        V3["Voice 3 (Wavefold)"]
        V4["Voice 4 (Poisson)"]
        V5["Voice 5 (Gliss)"]
        V6["Voice 6 (Apotheosis)"]
    end

    subgraph MixBus["~voiceMixBus (Stereo Audio)"]
        MIX["All 6 Voices Summed"]
    end

    subgraph FXGroup["Master FX (~fxGroup)"]
        DLY["~fxDelay (\xen_StochDelay)<br/>In: ~voiceMixBus<br/>Out: ~delayToRevBus<br/>Dry/Wet Mix & Feedback"]
        REV["~fxReverb (\xen_OrgReverb)<br/>In: ~delayToRevBus<br/>Out: ~masterAudioBus<br/>Organic Reverb Space"]
    end

    subgraph MasterGroup["Master Output (~masterGroup)"]
        MST["~masterSynth (\xen_Master)<br/>In: ~masterAudioBus<br/>1. HPF (25 Hz)<br/>2. Master LPF (~buses[\\masterLpf])<br/>3. Master Drive (tanh saturation)<br/>4. Master Volume & Limiter<br/>Out: Hardware Bus 0/1"]
    end

    V1 & V2 & V3 & V4 & V5 & V6 --> MIX
    MIX --> DLY
    DLY --> REV
    REV --> MST
```

#### Key Architecture Principles:
1. **Total Master FX Immersion**: Delay repeats feed directly into the organic Reverb space, and Master LPF / Drive / Limiter operate on the **entire composite signal** (dry voices + delay echoes + reverb tails). Master LPF filters the complete sound stage; Master Drive glues the mix together.
2. **Strict Decoupling from 2D Wandering**: In `~setMorph2D`, coordinates $X$ and $Y$ update `\morphX` and `\morphY` in the Modulation Matrix and the voice MSEG rate. **Wandering never touches or resets** `~state[\masterLpf]`, `~state[\masterDrive]`, `~state[\masterVol]`, `\baseLpf`, `\baseTimbre`, or any base effect setting.
3. **Modulation Matrix Integration**: The user's Master LPF knob sets the base frequency (`baseLpf`). If an LFO or MSEG route is assigned to `lpf` in the matrix, the modulation moves symmetrically around the user's base frequency without ever resetting or fighting the manual knob position.

---

## 3. MULTI-SOURCE MODULATION MATRIX ARCHITECTURE

The synthesizer features a centralized, control-rate **Modulation Matrix Synth** (`\xen_ModMatrix`) executing at the head of the SuperCollider node tree (`~modGroup`), directly preceding voice generation. This guarantees **zero audio-block phase lag** (< 0.7 ms latency at 44.1 kHz).

```mermaid
flowchart LR
    subgraph Sources["Modulation Sources"]
        LFO["Source 1: Flexible LFO<br/>(Sine / Square / Random S&H / Slew)"]
        MSEG["Source 2: Drawable MSEG<br/>(1024-pt Wavetable BufRd)"]
        PADX["Source 3: Morph Pad X<br/>(-1.0 .. +1.0)"]
        PADY["Source 4: Morph Pad Y<br/>(-1.0 .. +1.0)"]
    end

    subgraph Matrix["SynthDef(\xen_ModMatrix) in ~modGroup"]
        MM["Cross-Point Matrix<br/>(8 Destinations x 4 Sources)<br/>Bipolar Depth: -1.0 .. +1.0"]
    end

    subgraph Buses["Control Buses (~buses)"]
        B_TIM["~buses[\\timbreDrift]"]
        B_PIT["~buses[\\pitchDrift]"]
        B_TR["~buses[\\tremRate]"]
        B_TD["~buses[\\tremDepth]"]
        B_PAN["~buses[\\panWidth]"]
        B_LPF["~buses[\\masterLpf]"]
        B_DEL["~buses[\\delMix]"]
        B_REV["~buses[\\verbMix]"]
    end

    subgraph Synths["Audio Generators & Processing"]
        VOICES["6 Polyphonic Voices<br/>(~voiceGroup)<br/>.asMap bindings"]
        FX["Stochastic Delay & Reverb<br/>(~fxGroup)"]
        MASTER["Master Stage & LPF<br/>(~masterGroup)"]
    end

    LFO --> MM
    MSEG --> MM
    PADX --> MM
    PADY --> MM

    MM --> B_TIM --> VOICES
    MM --> B_PIT --> VOICES
    MM --> B_TR --> VOICES
    MM --> B_TD --> VOICES
    MM --> B_PAN --> VOICES
    MM --> B_LPF --> MASTER
    MM --> B_DEL --> FX
    MM --> B_REV --> FX
```

### 3.1 Modulation Sources

#### Source 1: Flexible LFO
- **Waveforms**:
  - `0 = Sine`: Pure continuous sinusoidal oscillation via `SinOsc.kr`.
  - `1 = Square`: Bipolar square wave $[-1.0, +1.0]$ with 50% duty cycle via `LFPulse.kr`.
  - `2 = Random`: Xenakis-inspired stochastic random walk. Combines zero-order sample-and-hold (`LFNoise0.kr`) with variable slew-rate smoothing (`VarLag.kr` with `\sine` curvature) crossfaded by `lfoSmooth` ($0.0 \dots 1.0$).
- **Frequency**: $0.01 \dots 30.0\text{ Hz}$ (exponential scaling).
- **Smoothness**: $0.0$ (stepped staircase S&H) $\to 1.0$ (smooth continuous Brownian wander).

#### Source 2: Drawable MSEG Envelope
- **Interactive UI**: Users can click, drag, and draw arbitrary multi-segment envelope shapes directly on the `EnvelopeView` widget in the interface.
- **Dynamic 1024-Point Wavetable Buffer**: When the user draws or loads a preset, SuperCollider re-samples the piecewise curve into `~msegBuffer` (1024 samples, single-channel).
- **Playback Engine**: The buffer is read in real time via `BufRd.kr` driven by an audio/control-rate `Phasor.kr` running at `msegRate` ($0.01 \dots 20.0\text{ Hz}$).
- **Instant Geometric Presets**:
  - `Ramp Up`: Linear rising sawtooth ($0 \to 1$).
  - `Ramp Down`: Exponential falling decay ($1 \to 0$).
  - `Triangle`: Symmetric bidirectional sweep ($0 \to 1 \to 0$).
  - `Pluck/Exp`: Rapid attack followed by dual-slope exponential decay.
  - `Stochastic Sieve`: Irregular, multi-modal Xenakis sieve rhythm with 7 distinct inflection peaks.

#### Source 3 & 4: 2D Morph Pad (X & Y)
- The instantaneous coordinate position of the 2D Morph Pad ($0.0 \dots 1.0$) is normalized to bipolar $[-1.0 \dots +1.0]$ and smoothed with $50\text{ ms}$ anti-zipper slew filters (`Lag.kr`), enabling gestural modulation alongside LFO and MSEG sources.

### 3.2 Destination Calculations & Mathematical Formulas

All modulation calculations are performed within `SynthDef(\xen_ModMatrix)`. Each destination is computed as its base parameter plus the weighted sum of active modulation sources:

$$\text{ModSum} = \sum_{s \in \{\text{LFO}, \text{MSEG}, X, Y\}} \text{Source}_s \cdot \text{Depth}_{\text{dest}, s}$$

| Destination | Base Control | Scaling Formula | Bounded Range |
| :--- | :--- | :--- | :--- |
| **Timbre Drift** | `baseTimbre` ($0 \dots 1$) | $\text{Base} + \text{ModSum} \cdot 0.45$ | $[0.0, 1.0]$ |
| **Pitch Drift** | `basePitch` ($0 \dots 50$¢) | $\text{Base} + \text{ModSum} \cdot 20.0\text{ cents}$ | $[0.0, 50.0\text{ cents}]$ |
| **Tremolo Rate** | `baseTremRate` ($0.1 \dots 24$Hz)| $\text{Base} + \text{ModSum} \cdot 6.0\text{ Hz}$ | $[0.1, 24.0\text{ Hz}]$ |
| **Tremolo Depth**| `baseTremDepth` ($0 \dots 1$) | $\text{Base} + \text{ModSum} \cdot 0.50$ | $[0.0, 1.0]$ |
| **Pan Width** | `basePanWidth` ($0 \dots 1$) | $\text{Base} + \text{ModSum} \cdot 0.50$ | $[0.0, 1.0]$ |
| **Master LPF** | `baseLpf` ($200 \dots 20000$Hz)| $\text{Base} \cdot 2^{\text{ModSum} \cdot 2.0}$ *(octaves)* | $[200.0, 20000.0\text{ Hz}]$ |
| **Delay Mix** | `baseDelMix` ($0 \dots 1$) | $\text{Base} + \text{ModSum} \cdot 0.50$ | $[0.0, 1.0]$ |
| **Reverb Mix** | `baseVerbMix` ($0 \dots 1$) | $\text{Base} + \text{ModSum} \cdot 0.50$ | $[0.0, 1.0]$ |

---

## 4. CYCLING MSEG ARCHITECTURE & VOICE LIFE-CYCLE

### 4.1 Looping Envelope Topology
Each voice runs an `EnvGen` configured with looping segments (`loopNode: 1, releaseNode: 5, doneAction: 0`):
- **Looping Phase (`gate = 1`)**: Attacks to level 1 ($0.85$), then cycles through levels $0.85 \to 0.35 \to 0.95 \to 0.20 \to 0.75 \to 0.85$ indefinitely.
- **Smooth Release Phase (`gate = 0`)**: Executes a graceful exponential ramp to silence over $2.0 \dots 3.0\text{s}$.
- **Zero-CPU Dormancy**: Synths stay allocated on the server, avoiding node allocation overhead and eliminating `/n_set Node not found` errors.

### 4.2 Stochastic Conductor & Polyphonic Allocation
- **Entering & Exiting**: Unlatched voices enter and exit based on Bernoulli trials ($p(\text{density})$) and exponential field durations ($\lambda$).
- **Definite Revival**: When a voice revives, it re-opens on its **assigned musical pitch** rather than jumping to unrelated frequencies.
- **Polyphonic MIDI/OSC Keyboard**: Playing keys on a MIDI controller or sending `/xenakis/note` allocates incoming notes dynamically across free voices.
- **Silent Standby on Boot**: The synthesizer boots into a quiescent, silent standby state with 0 active voices. Voices awaken only upon receiving external musical note commands.

---

## 5. THE 6 STOCHASTIC VOICE ENGINES & DEDICATED VOICE EFFECTS

Each of the 6 stochastic voices possesses a distinct physical/mathematical synthesis model paired with its own **dedicated voice-specific effect unit**:

### 5.1 Voice 1: Punch & Presence Bass (`\xen_Voice1_Sub`)
- **Synthesis Model**: Re-engineered from an inaudible sub-rumble into an articulate, presence-based low-end anchor. Generates a core harmonic foundation consisting of fundamental $f_0$, an octave sub-sine, and a 2nd harmonic sine wave modulated by soft GENDYN stochastic stepwidths.
- **Dedicated Effect — Analog Tape Drive & Mid-Presence Exciter (`v1Drive`)**:
  - Routes the bass foundation through a warm soft-clipping tape drive:
    $$\text{sig}_{\text{driven}} = \tanh(\text{sig} \cdot (1.0 + \text{v1Drive} \cdot 3.5))$$
  - Augmented by a mid-presence peak EQ (`MidEQ.ar(sig, 800\text{ Hz}, 0.8, +4\text{ dB})`) and low-end contouring (`BLowShelf.ar(sig, 120\text{ Hz}, 0.7, +3\text{ dB})`).
  - Delivers an authoritative, punchy bass that remains audible on monitors and small speakers.
  - Feeds the audio-rate cross-modulation bus (`~xmodBus`).
  - **Mappable Parameter**: `v1Drive` ($0.0 \dots 1.0$), controllable via OSC `/xenakis/voice/1/drive` and influenced directly by Pad X ($+0.35 \cdot X$).

### 5.2 Voice 2: Cauchy Swarm with Resonant Sparkles (`\xen_Voice2_Cluster`)
- **Synthesis Model**: Dual-channel stereo Cauchy GENDYN with heavy-tailed stepwidth distributions (`adparam: 0.1, ddparam: 0.1`). Centered strictly on the target pitch with calibrated microtonal detuning ($f_0 \cdot 2^{\pm \Delta/1200}$).
- **Dedicated Effect — High-Frequency Resonant Sparkles (`v2Sparkle`)**:
  - High-frequency harmonic comb resonators (`CombC.ar`) tuned to the 4th, 6th, and 8th upper harmonics of $f_0$.
  - Modulated by an internal decorrelated stereo diffuser to introduce crystalline, twinkling high-frequency sparkles over the dense Cauchy swarm.
  - **Mappable Parameter**: `v2Sparkle` ($0.0 \dots 1.0$), controllable via OSC `/xenakis/voice/2/sparkle` and boosted by Pad X and Y.

### 5.3 Voice 3: Lyra Cross-Mod Wavefolder with Manageable BPF (`\xen_Voice3_Xmod`)
- **Synthesis Model**: Nonlinear feedback frequency modulation cross-modulated by Voice 1 (`~xmodBus`), driven through a non-linear folding transfer function (`Fold.ar`) to produce metallic Lyra-8 style overtones.
- **Dedicated Effect — Manageable Band-Pass Resonator (`v3BpfFreq`, `v3BpfRq`, `v3BpfMix`)**:
  - Features a fully controllable 2-pole resonant Band-Pass Filter (`BPF.ar`) with variable center frequency ($300 \dots 8000\text{ Hz}$), adjustable resonance Q ($0.15 \dots 1.0$), and dry/wet blend.
  - The BPF frequency is directly shaped by Pad Y:
    $$f_{\text{BPF}} = \text{v3BpfFreq} \cdot (0.6 + 0.8 \cdot Y)$$
  - Allows the performer to focus in on piercing vocal formants or sweep through rich formant bands mid-performance.
  - **Mappable Parameters**: `v3BpfFreq` ($300 \dots 8000\text{ Hz}$), `v3BpfRq` ($0.15 \dots 1.0$), `v3BpfMix` ($0.0 \dots 1.0$), controllable via OSC `/xenakis/voice/3/bpf_freq`, `/xenakis/voice/3/bpf_rq`, `/xenakis/voice/3/bpf_mix`.

### 5.4 Voice 4: Poisson Cloud with High-Register Shimmer (`\xen_Voice4_Dust`)
- **Synthesis Model**: Stochastic Poisson dust impulses exciting resonant bandpass filters tuned to integer harmonics of the target note. Transients are smoothed through an internal multi-tap diffusion delay, eliminating click artifacts.
- **Dedicated Effect — High-Register Shimmer (`v4Shimmer`)**:
  - Feeds the granular dust output into a dual-tap pitch-shift feedback shimmer network (+12 semitones and +24 semitones pitch shifts via `PitchShift.ar`).
  - Infuses the high register with an ethereal, shining crystalline aura that elevates above the drone.
  - **Mappable Parameter**: `v4Shimmer` ($0.0 \dots 1.0$), controllable via OSC `/xenakis/voice/4/shimmer` and Pad Y.

### 5.5 Voice 5: Micro-Glissando Sieve Ribbon with Asymmetric Distortion (`\xen_Voice5_Gliss`)
- **Synthesis Model**: Xenakis integer sieve ribbons undulating within the bounded microtonal drift window. Generates multi-voiced microtonal glissandi with logistic probability stepwidths.
- **Dedicated Effect — Dedicated Asymmetric Waveshaping Distortion (`v5Dist`)**:
  - An asymmetric transfer curve combining quadratic soft saturation with hard clipping:
    $$\text{sig}_{\text{dist}} = \frac{\text{sig} + 0.35 \cdot \text{sig}^2}{1.0 + |\text{sig}| \cdot (1.0 + \text{v5Dist} \cdot 4.0)}$$
  - Transforms smooth sinusoidal ribbons into a gritty, biting industrial timbre with rich even and odd harmonic teeth.
  - **Mappable Parameter**: `v5Dist` ($0.0 \dots 1.0$), controllable via OSC `/xenakis/voice/5/dist` and Pad X.

### 5.6 Voice 6: Apotheosis Shimmer Chord Cluster (`\xen_Voice6_Apotheosis`)
- **Synthesis Model & Silence Root Cause Resolution**:
  - *Silence Bug Analysis*: Voice 6 was previously inaudible due to three compounding DSP bottlenecks:
    1. **Choked LPF Cutoff**: The cascaded LPF formula was written as `(actualF * (2.2 + ...)).clip(450, 16000)`. For low-to-mid pitches ($60\text{ Hz} \dots 280\text{ Hz}$), this evaluated to under $600\text{ Hz}$, completely filtering out all chord harmonics above the octave (Ninth, Twelfth, Double Octave) as well as the high GENDYN textures and pitch-shifted shimmer.
    2. **Destructive HPF**: The highpass filter was parameterized as `HPF.ar(sig, actualF * (0.5 + my * 0.8))`. As $my$ increased above $0.65$, the cutoff rose to $1.15 \dots 1.30 \times \text{actualF}$, actively attenuating the fundamental root note itself.
    3. **Low Amplitude & Extreme Panning**: The default volume in `~voiceVols` was set to $0.16$ (the lowest of all voices) and panned hard right ($+0.75$) with `Balance2.ar`, muting the left ear and leaving a barely audible signal in the right.
  - *Complete Synthesis Overhaul*:
    1. **Radiant Open LPF**: Re-engineered with an adaptive wideband ceiling `(3500 + (actualF * 4.0) + (my * 12000) + (spr * 6000) + (mx * 4000)).clip(1200, 20000)`, allowing the entire harmonic chord cluster and celestial shimmer to resonate freely.
    2. **Clean Sub-Rumble HPF**: Repositioned to `(actualF * 0.45).clip(30, 250)`, guaranteeing that the fundamental root is never attenuated.
    3. **Dual-Stage Octave Shimmer Engine**: Features two pitch-shifters (`+12 semitones` and `+24 semitones` via `PitchShift.ar`) blended with the harmonic cluster.
    4. **Full Harmonic Cluster**: Stacks Root ($1.0$), Fifth ($1.4983$), Octave ($2.0$), Major 9th ($2.245$), Twelfth ($2.996$), and Double Octave ($4.0$) with micro-detuning driven by `v6Spread`.
    5. **Volume & Pan Optimization**: Default volume raised to $0.26$ with a centered stereo pan of $+0.60$ and soft analog saturation (`.tanh`) preventing clipping while delivering rich, powerful acoustic presence ($0.189\text{ RMS}$).
- **Dedicated Effect — Stereo Spread & Cluster Shimmer (`v6Spread`)**:
  - Simultaneously controls micro-detuning dispersion across all 6 chord intervals, the mix of the dual pitch-shifted shimmer engine, and the stereo decorrelation between left and right channels.
  - **Mappable Parameter**: `v6Spread` ($0.0 \dots 1.0$), controllable via GUI slider, OSC `/xenakis/voice/6/spread`, and MIDI CC 65.

---

## 6. MIDI SPECIFICATION & loopMIDI GUIDE

The MIDI edition (`xenakis_drone_morph_midi.scd`) automatically binds to **`loopMIDI Port`**.

### 6.1 Continuous Controller (CC) Map

| Parameter | CC # | Value Range | Mapped Range in DSP |
| :--- | :---: | :---: | :--- |
| **Morph Pad X** | `124` | 0 – 127 | 0.0 – 1.0 (Order $\leftrightarrow$ Chaos) |
| **Morph Pad Y** | `125` | 0 – 127 | 0.0 – 1.0 (Register & MSEG Rate) |
| **Autonomous Wander** | `17` | 0 – 127 | $\le 63$: OFF, $\ge 64$: ACTIVE |
| **Wander Speed** | `18` | 0 – 127 | 0.1x – 4.0x speed multiplier |
| **Stochastic Conductor** | `119` | 0 – 127 | $\le 63$: STOP, $\ge 64$: ACTIVE |
| **Density $p$** | `14` | 0 – 127 | 0.10 – 1.00 Bernoulli sound probability |
| **Field Duration $\lambda$** | `15` | 0 – 127 | 2.0s – 60.0s exponential mean duration |
| **Timbre Drift Intensity** | `16` | 0 – 127 | 0.00 – 1.00 timbral mutation depth |
| **Pitch Drift Boundary** | `19` | 0 – 127 | 0.0 – 50.0 cents microtonal limit |
| **Tremolo AM Depth** | `102` | 0 – 127 | 0.00 – 1.00 amplitude modulation depth |
| **Tremolo AM Rate** | `103` | 0 – 127 | 0.1 – 24.0 Hz modulation frequency |
| **Spatial Pan Width** | `107` | 0 – 127 | 0.00 – 1.00 dynamic stereo orbit width |
| **Panic / Silence All** | `120` | 0 – 127 | $\ge 64$: Immediate release of all voices |
| **Voice 1–6 Volumes** | `20 – 25` | 0 – 127 | 0.0 – 1.0 individual gain |
| **Voice 1–6 Stereo Panning** | `44 – 49` | 0 – 127 | -1.0 (Full Left) to +1.0 (Full Right) |
| **Voice 1–6 Solo Toggle** | `50 – 55` | 0 – 127 | $\le 63$: Normal, $\ge 64$: Soloed |
| **Polyphony Mode** | `56` | 0 – 127 | 0: Round-Robin, 1: Unison Stack, 2..7: Target V1..V6 |
| **Voice 1–6 Latch Toggle** | `26 – 31` | 0 – 127 | $\le 63$: Free life-cycle, $\ge 64$: Latched ON |
| **Voice 1–6 Manual Release** | `32 – 37` | 0 – 127 | $\ge 64$: Smooth release fade-out |
| **Voice 1–6 Re-Trigger** | `38 – 43` | 0 – 127 | $\ge 64$: Re-triggers MSEG cycle |
| **V1 Bass Drive / Exciter** | `60` | 0 – 127 | 0.0 – 1.0 saturation depth |
| **V2 Cauchy Sparkle** | `61` | 0 – 127 | 0.0 – 1.0 comb resonator mix |
| **V3 Lyra BPF Cutoff** | `62` | 0 – 127 | $300\text{ Hz} \dots 8000\text{ Hz}$ bandpass frequency |
| **V4 Poisson Shimmer** | `63` | 0 – 127 | 0.0 – 1.0 dual-octave shimmer mix |
| **V5 Sieve Distortion** | `64` | 0 – 127 | 0.0 – 1.0 asymmetric distortion amount |
| **V6 Apotheosis Spread**| `65` | 0 – 127 | 0.0 – 1.0 air chorus & stereo spread |
| **Delay Time, FB, Mix** | `104–106` | 0 – 127 | $0.02\text{s} \dots 1.8\text{s}$, $0 \dots 0.95$, $0 \dots 1.0$ |
| **Reverb Decay, Mix** | `108–109` | 0 – 127 | $0.10 \dots 0.98$, $0 \dots 1.0$ |
| **Master LPF, Vol, Drive** | `111–113` | 0 – 127 | $200\text{Hz} \dots 20\text{kHz}$, $0 \dots 1.2$, $0 \dots 1.0$ |
| **Mod LFO Waveform** | `70` | 0 – 127 | $0 \dots 42$: Sine, $43 \dots 85$: Square, $86 \dots 127$: Random |
| **Mod LFO Frequency** | `71` | 0 – 127 | $0.02 \dots 20.0\text{ Hz}$ (exponential) |
| **Mod LFO Smoothness** | `72` | 0 – 127 | $0.0 \dots 1.0$ (Random curve slew) |
| **Mod MSEG Rate** | `73` | 0 – 127 | $0.02 \dots 10.0\text{ Hz}$ (exponential) |
| **Mod LFO $\to$ Timbre Drift**| `74`| 0 – 127 | $-1.00 \dots +1.00$ depth |
| **Mod MSEG $\to$ Timbre Drift**|`75`| 0 – 127 | $-1.00 \dots +1.00$ depth |
| **Mod LFO $\to$ Master LPF** | `76` | 0 – 127 | $-1.00 \dots +1.00$ depth |
| **Mod MSEG $\to$ Master LPF**| `77` | 0 – 127 | $-1.00 \dots +1.00$ depth |
| **Mod LFO $\to$ Tremolo Rate**|`78` | 0 – 127 | $-1.00 \dots +1.00$ depth |
| **Mod MSEG $\to$ Tremolo Depth**|`79`| 0 – 127 | $-1.00 \dots +1.00$ depth |

### 6.2 Polyphonic MIDI Note Playback
- Sending **Note On** (notes 16–120) dynamically allocates the note to the next available voice, sounds the definite pitch, and engages the cycling MSEG.
- Sending **Note Off** releases the voice to rest (unless latched).

---

## 7. OSC SPECIFICATION & MAX 9 INTEGRATION GUIDE

- **SuperCollider Inbound Port**: `57120` (UDP)
- **Max 9 Telemetry Target**: `127.0.0.1:9000` (UDP)

### 7.1 Complete Inbound OSC Commands

| OSC Address | Arguments | Description |
| :--- | :--- | :--- |
| `/xenakis/xy` | `float x`, `float y` | Sets both pad coordinates ($[0.0, 1.0]$) |
| `/xenakis/timbre_drift` | `float amount` | Sets timbre drift intensity ($0.0 \dots 1.0$) |
| `/xenakis/pitch_drift` | `float cents` | Sets microtonal pitch drift ($0.0 \dots 50.0\text{ cents}$) |
| `/xenakis/tremolo/depth`| `float depth` | Sets tremolo AM depth ($0.0 \dots 1.0$) |
| `/xenakis/tremolo/rate` | `float hz` | Sets tremolo frequency ($0.1 \dots 24.0\text{ Hz}$) |
| `/xenakis/pan/width` | `float width` | Sets dynamic stereo pan width ($0.0 \dots 1.0$) |
| `/xenakis/density` | `float p` | Sets Bernoulli activity probability ($0.1 \dots 1.0$) |
| `/xenakis/field_dur` | `float secs` | Sets mean exponential field duration ($2.0 \dots 60.0\text{s}$) |
| `/xenakis/conductor` | `int state` | `1` = Conductor Active, `0` = Stopped |
| `/xenakis/wander` | `int state` | `1` = Autonomous Brownian Motion ON, `0` = OFF |
| `/xenakis/wander/speed` | `float speed` | Sets wander momentum speed ($0.1 \dots 5.0$) |
| `/xenakis/voice/<id>/note`| `float midi`| Sets definite note for voice (e.g. `60.0`) |
| `/xenakis/voice/<id>/freq`| `float hz` | Sets definite frequency in Hz |
| `/xenakis/voice/<id>/gate`| `int gate` | `1` = Trigger voice, `0` = Release voice |
| `/xenakis/voice/<id>/latch`| `int latch`| `1` = Lock voice ON permanently, `0` = Free cycle |
| `/xenakis/voice/<id>/release`| *(none)* | Immediately initiates smooth release |
| `/xenakis/voice/<id>/retrig` | *(none)* | Forces re-trigger of cycling MSEG envelope |
| `/xenakis/note` | `float note`, `float vel` | Polyphonic note allocation from external sequencer |
| `/xenakis/panic` | *(none)* | Immediately silences all voices to standby |
| `/xenakis/corner` | `string corner` | Instantly recalls corner preset (`"NW"`, `"NE"`, `"SW"`, `"SE"`, `"CENTER"`) |
| **Voice Spatial Panning, Solo & Polyphony Commands** | | |
| `/xenakis/voice/<id>/pan` | `float pan` | Sets voice stereo panning ($-1.0$ full left to $+1.0$ full right) |
| `/xenakis/voice/<id>/solo`| `int state` | `1` = Solo voice (mutes non-soloed voices), `0` = Un-solo |
| `/xenakis/solo/clear` | *(none)* | Clears all voice solos, returning all active voices to normal |
| `/xenakis/poly/mode` | `int mode` | Sets polyphony mode (`0`=Round-Robin, `1`=Unison Stack, `2..7`=Target Voice 1..6) |
| **Per-Voice Dedicated Effect Commands** | | |
| `/xenakis/voice/1/drive` | `float amount` | Sets Voice 1 Presence Bass tape drive / punch saturation ($0.0 \dots 1.0$) |
| `/xenakis/voice/2/sparkle` | `float amount` | Sets Voice 2 Cauchy resonant sparkles & comb mix ($0.0 \dots 1.0$) |
| `/xenakis/voice/3/bpf_freq` | `float hz` | Sets Voice 3 Lyra manageable BPF center frequency ($300 \dots 8000\text{ Hz}$) |
| `/xenakis/voice/3/bpf_rq` | `float rq` | Sets Voice 3 Lyra BPF resonance Q ($0.15 \dots 1.0$) |
| `/xenakis/voice/3/bpf_mix` | `float mix` | Sets Voice 3 Lyra BPF dry/wet mix ($0.0 \dots 1.0$) |
| `/xenakis/voice/4/shimmer` | `float amount` | Sets Voice 4 Poisson high-register dual-octave shimmer mix ($0.0 \dots 1.0$) |
| `/xenakis/voice/5/dist` | `float amount` | Sets Voice 5 Sieve ribbon asymmetric waveshaper distortion ($0.0 \dots 1.0$) |
| `/xenakis/voice/6/spread` | `float amount` | Sets Voice 6 Apotheosis Shimmer chord air chorus & stereo spread ($0.0 \dots 1.0$) |
| **OSC Observability & Handshake Commands** | | |
| `/xenakis/observability` | `int state` | `1` = Enable Post Window logging, `0` = Mute logging |
| `/xenakis/debug` | `int state` | Alias for `/xenakis/observability` |
| `/xenakis/ping` | `int tag` | Handshake ping. SuperCollider logs confirmation and replies with `/xenakis/pong 1 "PONG" <tag>` to port 9000 |
| `/xenakis/poly/note` | `float note`, `float vel` | Polyphonic note trigger (alias for `/xenakis/note`) |
| `/xenakis/midinote` | `float note`, `float vel` | MIDI note trigger (alias for `/xenakis/note`) |
| **Modulation Matrix Commands** | | |
| `/xenakis/mod/lfo/wave` | `int wave` | Sets LFO wave (`0`=Sine, `1`=Square, `2`=Random) |
| `/xenakis/mod/lfo/freq` | `float hz` | Sets LFO rate ($0.01 \dots 30.0\text{ Hz}$) |
| `/xenakis/mod/lfo/smooth`| `float amt` | Sets Random LFO slew smoothness ($0.0 \dots 1.0$) |
| `/xenakis/mod/mseg/rate`| `float hz` | Sets MSEG cycling frequency ($0.01 \dots 20.0\text{ Hz}$) |
| `/xenakis/mod/mseg/preset`| `string name`| Recalls MSEG shape preset (`"ramp"`, `"ramp_dn"`, `"tri"`, `"pluck"`, `"sieve"`) |
| `/xenakis/mod/route` | `string a`, `string b`, `float amt` | Bipolar routing depth between any source and destination |
| `/xenakis/mod/<dest>/<src>`| `float amt` | Direct depth control for specific cross-point (or `/xenakis/mod/<src>/<dest>`) |

### 7.2 Outbound Telemetry (SuperCollider $\to$ Max 9 at 20 FPS)
```
/xenakis/state <float x> <float y> <float density> <float timbreDrift> <float pitchDrift> <int conductor> <int wander>
/xenakis/voice/<id>/status <int active> <int latched> <float amp> <float freq_hz>
```

### 7.3 Max 9 Integration Patch Example

In Cycling '74 Max 9, create an `udpsend 127.0.0.1 57120` object to transmit control messages, and an `udpreceive 9000` object to receive real-time telemetry.

```text
----------begin_max5_patcher----------
[nodes] (2D XY Morph Pad)
   |
[pak 0. 0.]
   |
[prepend /xenakis/xy]
   |
[udpsend 127.0.0.1 57120]

[live.dial @min 0. @max 1.] (Timbre Drift)
   |
[prepend /xenakis/timbre_drift]
   |
[udpsend 127.0.0.1 57120]

[live.tab @items Sine Square Random] (LFO Wave)
   |
[prepend /xenakis/mod/lfo/wave]
   |
[udpsend 127.0.0.1 57120]

[live.dial @min -1. @max 1.] (LFO -> Timbre Depth)
   |
[prepend /xenakis/mod/timbre/lfo]
   |
[udpsend 127.0.0.1 57120]

[udpreceive 9000]
   |
[route /xenakis/state /xenakis/voice]
   |                 |
[unpack 0. 0. 0. 0. 0. 0 0]  (Unpacks X, Y, Density, Timbre, Pitch, Conductor, Wander)
-----------end_max5_patcher-----------
```

### 7.4 OSC Observability, Handshake & Max 9 Integration Bridge

To streamline debugging and verify communication without relying on noisy global traces (`OSCFunc.trace(true)`), a dedicated **OSC Observability Subsystem** is integrated into `xenakis_drone_morph_osc.scd`:

#### 1. Real-Time SuperCollider Post Window Logging
When Observability is active (`~oscObservability = true`, default ON), every inbound `/xenakis/...` command prints a concise, human-readable log with timestamp, address, raw arguments, and musical action:
```text
[14:30:15 OSC RECV] /xenakis/poly/note | Args: [ 60, 100 ] | Action: Poly Note -> Voice 1 (C4, vel=100)
[14:30:16 OSC RECV] /xenakis/xy | Args: [ 0.45, 0.72 ] | Action: Pad Morph -> X=0.45, Y=0.72
[14:30:17 OSC RECV] /xenakis/timbre_drift | Args: [ 0.85 ] | Action: Timbre Drift -> 0.85
[14:30:18 OSC RECV] /xenakis/ping | Args: [ 1 ] | Action: [HANDSHAKE PING] -> Sending PONG to 127.0.0.1:9000
```

#### 2. Three Easy Toggling Mechanisms
- **GUI Button**: A dedicated button `[OSC Log: ON]` / `[OSC Log: OFF]` is located in the GUI `bottomBar`. Clicking toggles logging and updates visual state immediately.
- **Remote OSC Command**: Send `/xenakis/observability 1` (or `0`) or `/xenakis/debug 1` (or `0`) from Max 9.
- **Language Function**: Call `~setOscObservability.value(true)` or `~setOscObservability.value(false)` in `sclang`.

#### 3. Bidirectional Handshake Ping/Pong
- Send `/xenakis/ping <tag>` to SuperCollider (UDP 57120).
- SuperCollider logs `[OSC HANDSHAKE] Ping received...` to the Post Window.
- SuperCollider replies back to Max on UDP 9000 with `/xenakis/pong 1 "PONG" <tag>`.

#### 4. Max 9 Subpatcher Bridge (`p supercollider_osc_bridge`)
In the Max patch `Instrumento_satélite_MIDI.maxpat`, a dedicated subpatcher box (`obj-500: p supercollider_osc_bridge`) is wired directly to `notein` (`obj-158`):
- **Inlet 1 (Pitch)** & **Inlet 2 (Velocity)**: Connected from `notein` outlets 0 and 1, automatically packaging notes into `/xenakis/poly/note <pitch> <vel>` sent to `udpsend 127.0.0.1 57120`.
- **Toggle Control**: Switches SC Post Window logging ON/OFF remotely via `/xenakis/observability $1`.
- **Handshake Button**: Sends `/xenakis/ping 1` to verify connectivity.
- **Pong Listener**: An internal `udpreceive 9000` routes `/xenakis/pong`, flashing an LED and printing `[SC->Max] SuperCollider Connected!` to the Max Console.
- **Panic Button**: Sends `/xenakis/panic` to instantly release all active voices to silent standby.

---

## 8. AUTOMATED VALIDATION SUITE & TEST REPORT

The entire system was subjected to a rigorous 11-scenario stress testing suite executed by `stress_test_plan.py` over bidirectional UDP OSC and loopMIDI.

| Scenario | Objective | Observed Result | Status |
| :--- | :--- | :--- | :---: |
| **Scenario 1** | Silent Standby on Boot & Note Wakeup | 0/6 active voices on boot $\to$ 6/6 active upon note arrival | **PASSED** |
| **Scenario 2** | Definite Pitch Stability & Bounding | C-Major chord verified (error: 0.0 Hz) | **PASSED** |
| **Scenario 3** | Timbre Drift & Rhythmic AM | Calibrated Timbre to 0.85, Tremolo to 4.5Hz / 0.75 depth | **PASSED** |
| **Scenario 4** | Latency & State Synchronization | Round-trip latency: **15.57 ms**, 0 convergence errors | **PASSED** |
| **Scenario 5** | High-Frequency Parameter Flood | 300 msgs at 257.6 msgs/sec; peak CPU: 7.0% | **PASSED** |
| **Scenario 6** | Boundary & Pathological Fuzzing | 12 extreme inputs injected; zero audio dropouts, NaN=False | **PASSED** |
| **Scenario 7** | Voice Life-Cycle & Churn | 4 chord cycles streamed; 10 synths stable, zero leaks | **PASSED** |
| **Scenario 8** | loopMIDI Polyphonic Stream | 170 MIDI events streamed in 0.30s (568.5 events/sec) | **PASSED** |
| **Scenario 8b**| Modulation Matrix Routing | LFO Random wave, 3.5Hz, Sieve preset, LFO/MSEG routes verified | **PASSED** |
| **Scenario 8c**| Master FX & Wandering Decoupling | LPF (2450Hz), Drive, Vol & Timbre strictly preserved during 2D wandering | **PASSED** |
| **Scenario 9** | Panic & Clean Shutdown | Smooth release to silence; graceful sclang teardown | **PASSED** |

**Overall Stress Test Result: 11/11 Tests Passed (100.0%)**.

---

## 9. ACOUSTIC TIMBRE VARIETY & DSP SPECTRAL VERIFICATION SUITE

To mathematically prove and guarantee that every synthesis module, matrix modulation, conductor density, master and dedicated voice effect, and spatial parameter produces distinctive, perceptible contrasts in timbre and acoustic behavior, a specialized real-time DSP audio feature extraction harness and Python test suite was developed:
- **SuperCollider Harness**: [`xenakis_test_harness.scd`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/xenakis_test_harness.scd) — Includes a 12-channel real-time audio feature analyzer running at control rate:
  1. `rms`: Overall RMS signal amplitude
  2. `centroid`: Real-time Spectral Centroid ($Hz$) via `SpecCentroid.kr(FFT)`
  3. `flatness`: Spectral Flatness measure (tonal harmonicity vs noise entropy) via `SpecFlatness.kr(FFT)`
  4. `lowE`: Sub-bass & low band energy ($< 350\text{ Hz}$, 24dB/oct cascaded filterbank)
  5. `midE`: Mid band formant energy ($350\text{ Hz} \dots 3000\text{ Hz}$)
  6. `highE`: High-frequency air & sparkle energy ($> 3000\text{ Hz}$)
  7. `zcr`: Audio Zero Crossing Rate ($Hz$) via `ZeroCrossing.ar`
  8. `pitchFreq`: Fundamental pitch tracking ($Hz$) via `Pitch.kr`
  9. `pitchHasFreq`: Pitch confidence boolean
  10. `sideE`: Stereo difference / side energy ($|L - R|$)
  11. `dryAmp`: Pre-master bus amplitude
- **Automated Acoustic Test Suite**: [`acoustic_timbre_test_suite.py`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/acoustic_timbre_test_suite.py) — 28 quantitative verification scenarios across 7 testing groups.

### 9.1 Summary of Acoustic Test Results (28/28 PASSED, 100.0%)

```
==============================================================================
ACOUSTIC & SPECTRAL VERIFICATION SUMMARY: ALL PASSED
PASSED: 28/28 (100.0%)
==============================================================================
```

#### Detailed Test Group Breakdown:

| Test Group | Test Name & Target | Observed Measurements & Acoustic Metric | Status |
| :--- | :--- | :--- | :---: |
| **Group 1: 2D XY Morph Pad** | **1A. Y-Axis Spectral Brightness (Y=0 vs Y=1)** | SW $\to$ NW: $602\text{ Hz} \to 1441\text{ Hz}$ ($2.39\times$); SE $\to$ NE: $855\text{ Hz} \to 2038\text{ Hz}$ ($2.38\times$); High-Band ($>3\text{kHz}$) Gain: $8.04\times$ | **PASSED** |
| | **1B. X-Axis Complexity Contrast (X=0 vs X=1)** | SW $\to$ SE Centroid: $602\text{ Hz} \to 855\text{ Hz}$ ($1.42\times$); NW $\to$ NE: $1441\text{ Hz} \to 2038\text{ Hz}$ ($1.41\times$); Upper Harmonic Gain: $1.11\times$ | **PASSED** |
| | **1C. 4-Corner Timbre Distinctness (SW, NW, SE, NE)** | Min pairwise Euclidean distance: $0.388$ ($> 0.20$ threshold); SW-NW=$1.073$, SW-NE=$1.926$, NW-NE=$0.969$, SE-NE=$1.698$ | **PASSED** |
| | **1D. Brownian Wander Evolution** | Pad drifted by $0.371$ units; Real-time dynamic centroid sweep range: $886.1\text{ Hz}$ | **PASSED** |
| **Group 2: Dedicated Voice FX** | **2A. V1 Bass Tape Drive (`v1Drive`)** | RMS: $0.135$; Drive 0 $\to$ 1 Upper Harmonic Gain: $2.18\times$; Centroid: $234\text{ Hz} \to 1471\text{ Hz}$ ($6.30\times$) | **PASSED** |
| | **2B. V2 Cauchy Sparkle (`v2Sparkle`)** | Sparkle 0 $\to$ 1 High-Band ($>3\text{kHz}$) Gain: $35.65\times$ ($0.0007 \to 0.0240$); Centroid: $632\text{ Hz} \to 2228\text{ Hz}$ ($3.53\times$) | **PASSED** |
| | **2C. V3 Lyra BPF Cutoff Sweep (`v3BpfFreq`)** | Cutoffs $250\text{Hz} \to 1.2\text{kHz} \to 5.5\text{kHz}$; Centroids: $1154\text{Hz} \to 2132\text{Hz} \to 5296\text{Hz}$; HighE Gain: $41.6\times$ | **PASSED** |
| | **2D. V4 Poisson Dust Shimmer (`v4Shimmer`)** | Shimmer 0 $\to$ 1 High-Band Gain: $6.89\times$; Centroid: $500\text{ Hz} \to 1070\text{ Hz}$ ($2.14\times$) | **PASSED** |
| | **2E. V5 Sieve Distortion (`v5Dist`)** | Dist 0 $\to$ 1 Centroid: $535\text{ Hz} \to 2770\text{ Hz}$ ($5.17\times$); Upper-Band Gain: $4.26\times$; ZCR Gain: $1.82\times$ | **PASSED** |
| | **2F. V6 Apotheosis Chord Spread (`v6Spread`)** | Clear audibility (RMS $0.073$); Spread 0 $\to$ 1 Centroid: $688\text{ Hz} \to 1161\text{ Hz}$ ($1.69\times$); Stereo Side: $0.0909 \to 0.1405$ ($1.55\times$) | **PASSED** |
| **Group 3: Voice Operations** | **3A. Per-Voice Stereo Panning** | Hard Left ($-1.0$): $L:R = 17152:1$; Center ($0.0$): $L=R$ ($0.0\%$ diff); Hard Right ($+1.0$): $R:L = 10183:1$ | **PASSED** |
| | **3B. Voice Solo & Clear Solos** | Solo V1: isolates hard left ($936\text{ Hz}$); Solo V5: isolates hard right ($2363\text{ Hz}$); Clear Solos restores all | **PASSED** |
| | **3C. Polyphony Modes (0, 1, 2..7)** | Mode 0 Round-Robin pitches $[40, 45, 50, 55, 60, 65]$; Mode 1 Unison $[52 \times 6]$; Mode 4 Target V3 $[52, 52, 67, 52, 52, 52]$ | **PASSED** |
| | **3D. Pitch Tracking (A2, A3, A4)** | Measured frequencies: A2 $\to 107.2\text{ Hz}$ (ZCR 110), A3 $\to 220.2\text{ Hz}$ (ZCR 220), A4 $\to 440.3\text{ Hz}$ (ZCR 440) | **PASSED** |
| | **3E. LSRT Envelope Control** | Latched (RMS $0.0772$) $\to$ Released (RMS $0.0000$, active=0) $\to$ Retriggered (RMS $0.0471$, active=1) | **PASSED** |
| **Group 4: Global Macros** | **4A. Global Timbre Drift** | Drift 0 $\to$ 1 Centroid: $868\text{ Hz} \to 1096\text{ Hz}$ ($+228\text{ Hz}$, $1.26\times$); Upper Harmonic Gain: $1.37\times$ | **PASSED** |
| | **4B. Global Pitch Drift** | Drift 0 $\to$ 50 cents: Pitch range expands $0.05\text{ Hz} \to 4.27\text{ Hz}$; StdDev expands $0.01\text{ Hz} \to 1.24\text{ Hz}$ | **PASSED** |
| | **4C. Tremolo AM & Rate (6.0 Hz)** | Tremolo OFF std: $0.0145$; Tremolo ON ($1.0$ depth, $6\text{ Hz}$) modulation depth: $2.11\times$ (min $0.0013 \to$ max $0.0798$) | **PASSED** |
| | **4D. Spatial Pan Width Orbit** | Pan Width 0.0 Side $|L-R| = 0.0000$; Pan Width 1.0 Side $|L-R| = 0.2423$ (Mean $= 0.0697$) | **PASSED** |
| **Group 5: Modulation Matrix** | **5A. LFO Routing (Sine/Square/Random)** | Centroid Sweeps into LPF: Sine $= 1715\text{ Hz}$ ($197 \dots 1912\text{ Hz}$); Square $= 2167\text{ Hz}$; Random Smooth $= 1511\text{ Hz}$ | **PASSED** |
| | **5B. MSEG Presets ('pluck', 'sieve')** | 'pluck' sweep: $1495\text{ Hz}$ ($195 \dots 1690\text{ Hz}$); 'sieve' multi-segment stochastic sweep: $1225\text{ Hz}$ | **PASSED** |
| | **5C. Pad X/Y Routing into LPF** | Full bipolar sweep with $\text{mod\_x\_lpf} = +1.0$: $X=0 \to 172\text{ Hz}$, $X=1 \to 1406\text{ Hz}$ ($8.17\times$) | **PASSED** |
| **Group 6: Conductor** | **6A. Stochastic Density ($p=0.05$ vs $1.00$)** | Sparse ($p=0.05$): $0.0/6$ active voices (RMS $0.0055$); Dense ($p=1.00$): $4.6/6$ active voices (RMS $0.1432$, $26\times$ gain) | **PASSED** |
| **Group 7: Master Bus & FX** | **7A. Master 24dB/oct Cascaded LPF** | Cutoff $250\text{Hz} \to 193\text{Hz}$, $2\text{kHz} \to 864\text{Hz}$, $18\text{kHz} \to 1931\text{Hz}$; High-Band Attenuation at 250Hz: $1510.6\times$ | **PASSED** |
| | **7B. Master Analog Saturation Drive** | Drive 0 $\to$ 1 RMS: $0.110 \to 0.418$ ($3.81\times$); Centroid: $761\text{ Hz} \to 2834\text{ Hz}$ ($3.73\times$); Peak RMS safe ($0.464$) | **PASSED** |
| | **7C. Stochastic Delay Echo Tail** | $1.5\text{s}$ post-release: Dry Tail RMS $= 0.0000$ vs StochDelay Tail RMS $= 0.0347$ ($347.2\times$ louder sustained echoes) | **PASSED** |
| | **7D. Organic Reverb Spatial Tail** | $1.5\text{s}$ post-release: Dry Tail RMS $= 0.0000$ vs OrgReverb Tail RMS $= 0.0262$ ($261.5\times$ louder lush tail, Side $0.0274$) | **PASSED** |
| | **7E. Master Volume & Node Stability** | Vol 0.0: RMS $= 0.00000$ (true silence); Vol 0.45: $0.0565$; Vol 0.90: $0.0951$; Active Synths $= 10$ ($7.6\%$ CPU, zero leaks) | **PASSED** |
