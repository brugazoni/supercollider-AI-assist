# SuperCollider System Improvements & Runtime Guardrails (Unified LLM Reference)

Strictly obey these high-signal SuperCollider (`sclang` / `scsynth`) rules. Every item below prevents a verified syntax, compilation, or runtime crash.

## 1. Syntax, Variables & Parser Invariants
- **All `var` Declarations First**: Declare ALL local `var` statements at the absolute top of every `(...)` block, `{ ... }` function, `SynthDef`, `Ndef`, `Tdef`, or `MIDIdef` closure before any executable statement.
- **No Unary Minus on Identifiers**: Never write `-freq`, `-amp`, or `-(expr)` directly on variables or expressions (`sclang` parse error). Always write `(0 - freq)` or `(freq * -1)`.
- **Reserved Keyword `pi`**: Never name any variable or argument `pi` (reserved float constant in `sclang`). Use `phase`, `pIdx`, or `panIdx`.
- **No Literal `#` on Dynamic Arrays**: Never prefix arrays containing variables, UGens, or expressions with `#` (e.g., `#[freq, freq * 2]` is a fatal syntax error). Only use `[...]` for dynamic arrays, and `Ref([freqs, amps, rings])` (or `` `[freqs, amps, rings] ``) for `Klank.ar` / `DynKlank.ar`.
- **Single Top-Level Block**: Wrap executable responses in a single top-level `( ... );` block with balanced parentheses, brackets, and braces.

## 2. Vanilla UGens & Classes Only (No `sc3-plugins`)
- **Forbidden Non-Vanilla UGens**: Never use `Decimator`, `SmoothDecimator`, `Disintegrator`, `CrossoverDistortion`, `WaveLoss`, `BMoog`, `DFM1`, `SVF`, `RLPFD`, `MoogLadder`, `Greyhole`, `JPverb`, `NHHall`, `NestedAllpassN`, `NestedAllpassL`, `NestedAllpassC`, `MdaPiano`, `MembraneCircle`, `VOSIM`, `SinGrain`, `FMGrain`, `BufGrain`, or `MonoGrain`.
- **Vanilla Substitutions**:
  - Bitcrush / Sample-rate reduction: `Latch.ar(sig, Impulse.ar(sampleRate)).round(2.pow(0 - bits))`
  - Filters: `RLPF.ar`, `RHPF.ar`, `BPF.ar`, `MoogFF.ar`, `Resonz.ar`, `Formlet.ar`, `LPF.ar`, `HPF.ar`
  - Reverbs / Delays: `FreeVerb2.ar`, `FreeVerb.ar`, `GVerb.ar`, `CombC.ar`, `CombL.ar`, `AllpassC.ar`, `AllpassL.ar`, `DelayC.ar`
  - Granular: `GrainSin.ar`, `GrainFM.ar`, `GrainBuf.ar`, `GrainIn.ar`, `TGrains.ar`
- **Valid `String` / `Collection` Methods**: `String` has NO `.repeat` method (use `String.fill(n, $x)` or `.dup(n).join`). Never use `List` inside UGen graphs (use `Array.fill` or `Mix.fill`).

## 3. JITLib (`Ndef`) & Audio Routing
- **Never Pre-Initialize Ndef Rate/Channels**: Do NOT call `Ndef(\name).ar(2)` or `Ndef(\name).kr(1)` before assigning a function (causes `WrapOut` channel/rate lock conflicts). Always assign `Ndef(\name, { ... }).play` directly.
- **No Cross-Ndef Control Buses in Source Closures**: Never read `Ndef.kr(\other)` inside another `Ndef(\main, { ... })` function if `\other` may later become audio-rate. Keep `LFNoise1.kr` / `SinOsc.kr` modulators internal or use `Ndef.ar(\other, 2)`.
- **Guaranteed Stereo Signals**: Always ensure audio Ndefs output 2 channels (`Pan2.ar(mono, pan)`, `Splay.ar(array)`, or `sig ! 2`). Watch out for `GVerb.ar(in)` which outputs stereo—pass a mono input (`Mix(in)` or `in[0]`) into `GVerb.ar` so it does not double to 4 channels.
- **Trigger Arguments (`t_trig`)**: When an `Ndef` is sequenced by `Ndef(\name)[1] = \set -> Pbindef(\seq)`, declare `t_trig=1` in the `Ndef` args, trigger envelopes with `EnvGen.kr(Env.perc(...), t_trig, doneAction: 0)` (NEVER `doneAction: 2` inside an `Ndef`!), and include `\t_trig, 1` in the `Pbindef`.
- **Filter Slots**: Use `Ndef(\name)[10] = \filter -> { |in| ... }` for insert effects and `Ndef(\name).set(\wet10, 0.4)` for dry/wet mix.

## 4. Patterns (`Pbindef`), `SynthDef` & `Tdef` Timelines
- **Forbidden Keys in `\set -> Pbindef`**: When a `Pbindef` drives an `Ndef` via `\set -> Pbindef(\seq)`, NEVER include `\instrument` or `\type` in the `Pbindef`.
- **Standalone `Pbindef` Voices**: When a `Pbindef` spawns discrete synths from a `SynthDef(\name, { |out=0, ...| Out.ar(out, ...) }).add`, include `\instrument, \name`, ensure the `SynthDef` has `doneAction: 2` on its main amplitude envelope, and call `s.sync;` inside `Tdef` / `Routine` / `s.waitForBoot` before spawning synths.
- **`.wait` Requires a Routine / `Tdef`**: Never call `1.wait;` at top level outside a `Tdef`, `Routine`, or `Task`.
- **Dynamic Argument Lists**: When calling `.set` or `.xset` with a dynamic array of key/value pairs, use `.performList(\xset, pairsArray)`.

## 5. DSP Stability, Gain Staging & Multichannel Expansion
- **Consistent Loudness & Gain Staging (CRITICAL)**: Normalize raw voice signals BEFORE applying `env * amp` so different synthesis methods match in perceived loudness (~ `-16` to `-12 dBFS` per layer, never whisper-quiet or clipping):
  - Divide additive/detuned/chorus oscillator sums by `n.sqrt` (or use `Splay.ar`).
  - Compensate narrow-band/resonant UGens (`BPF`, `Resonz`, `Formlet`, `Klank`, `DynKlank`, `Pluck`, `Ringz`) with makeup gain (e.g., `* (1 / rq.sqrt).clip(1, 6)` or gentle `(sig * gain).tanh`) so metallic/percussive voices are as audible as subtractive saws.
  - Keep nominal layer `amp` in `0.16..0.24` (after normalization) and wrap final outputs in `Limiter.ar(LeakDC.ar(sig), 0.78, 0.01)`.
  - For **Design synthesizers**, ALWAYS include a calibrated master dynamics stage on `~masterBus` (`LeakDC.ar` -> `Compander.ar(sig, sig, 0.35, 1.0, 0.35, 0.01, 0.15)` -> `(sig * 1.15).tanh` -> `Limiter.ar(sig, 0.80, 0.01)`) so single notes are clearly audible while polyphonic chords stay controlled without clipping.
- **Safe Filter Cutoffs & Resonance**: Always clamp dynamic filter frequencies with `.clip(20, 18000)` and resonance `rq` with `.clip(0.05, 1.0)` to prevent filter blow-ups and NaNs.
- **`Demand` Rate Matching**: `Demand.kr(trig, reset, dugen)` requires triggers at `.kr` (e.g., `Impulse.kr`), and `Demand.ar` requires `.ar` triggers. Wrap repeatable `Dseq` lists with `inf` repeats (`Dseq([1, 2, 3], inf)`).
- **`LocalBuf` Initialization**: Clear `LocalBuf` instances with `ClearBuf(LocalBuf(frames, channels))` before `RecordBuf`/`BufWr` or feedback loops to avoid reading uninitialized memory garbage.
- **`Env` Constructors**: Standard `Env([l0, l1, l2], [t1, t2], curve)` takes `N` levels and `N-1` times. Do not confuse it with `Env.xyc([[t, l, c], ...])`.
- **Explicit Closure Arguments in `.collect` / `.do`**: Always declare `|item, i|` inside `.collect({ |item, i| ... })` rather than referencing outer loop variables.

## 6. Design Synthesizers, MIDI & Qt GUI
- **Server Boot & Sync**: Wrap server resources (`Group`, `Bus`, `Buffer`, `SynthDef(...).add`, `s.sync`, `Synth.tail`) inside `s.waitForBoot({ ... })`.
- **Qt GUI Thread Safety**: Wrap all `Window`, `Slider`, `Knob`, `Button`, `StaticText`, and `.value_` updates inside `defer { ... }` (or `AppClock`).
- **Control Bus Mapping**: Map continuous synth parameters via `~buses[\key].asMap` (never call `.getSynchronous` on audio/control buses inside audio callbacks).

## LEARNED FIXES (AUTO-UPDATED)
<!-- LEARNED_FIXES_START -->
- **Ndef Array Args via Pbindef**: Wrap array arguments in an extra array (`[[f1, f2]]`) inside `Pbindef` when setting multi-element `Ndef`/`SynthDef` controls so `Pbindef` does not multicast across multiple synths.
- **Explicit Stereo Bus Sizing**: Always specify channel count explicitly in `In.ar(bus, 2)` and `Bus.audio(s, 2)` so submixes and FX buses maintain stereo width.
- **GrainSin Channel Trap**: Pass a positive integer `numChannels` as `GrainSin.ar`’s first argument; never use a signal-rate `Select` there.
- **Nested Block Trap**: Close each nested SuperCollider parenthesized block with `);` before starting the next block.
- **Unicode Lexing Trap**: Replace non-ASCII characters in SuperCollider code identifiers and source text with ASCII before interpreting.
- **Malformed MIDI Guard**: Use `if(condition) { ... }` for initialization and assign the selected source with `~saladaFerment.device = ...`; don’t call `.if` on the config Event.
- **Duplicate NamedControl Defaults**: Ensure each SynthDef control name has only one default value; avoid redeclaring the same control with conflicting defaults.
- **No `.asMap` on Non-Bus Values**: Only call `.asMap` on a valid `Bus` object (control bus); never call `.asMap` on a `Float`, `Integer`, or `nil` (pass numeric values directly or guard with `if(b.isKindOf(Bus))`).
- **Multi-Design Coexistence & Track FX**: Isolate each Design synth in its own unique `~<synthName> = (...)` dictionary with unique `MIDIdef` keys; NEVER call `Window.closeAll` or `MIDIdef.freeAll`. Expose `\out` on the terminal master SynthDef (stored under `\masterSynth` or `\masterFx`) so Performance Mixer Track FX intercept audio cleanly, and expose `~<synthName>[\openGui] = { ... };` so the Qt Window can be reopened if closed.
- **Boolean Negation Typo**: Use `.not` instead of `.no` when negating a Boolean in SuperCollider.
- **Double-Underscore Setter Trap**: Use `layout_(...)` or `layout = ...`; never call the nonexistent `layout__(...)` method.
- **Unsupported Selector**: Check the receiver’s class and replace `addStretch` with a method that class actually supports.
- **Unsupported Layout Method**: Replace `addLayout` with the supported `layout_(HLayout(...))` or `layout_(VLayout(...))` API for the target view.
- **Unicode Identifier Trap**: Use ASCII-only characters in SuperCollider identifiers; replace accented letters with unaccented equivalents.
- **Invalid View Conversion**: Call `.asView` only on GUI objects that implement it; use a valid `View` or `Window` as the receiver.
- **Mono Filter Input**: Convert filter input to a two-channel array before indexing it for stereo processing.
<!-- LEARNED_FIXES_END -->
