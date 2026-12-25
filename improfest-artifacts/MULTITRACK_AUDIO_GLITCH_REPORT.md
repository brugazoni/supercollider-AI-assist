# Multitrack Audio Rendering & Export Glitch — Forensic Report

**Investigation Date:** 2026-12-06  
**Scope:** Last six X-Append multitrack sessions (`2026-11-27` through `2026-12-04` Improfest)  
**Affected Components:**
- [`SCClassLibrary/scide_scqt/ScPerfMixer.sc`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc) (SuperCollider live mixer, track discovery, and `DiskOut` multitrack recorder)
- [`editors/sc-ide/widgets/perf_mixer_widget.cpp`](../editors/sc-ide/widgets/perf_mixer_widget.cpp) (Qt IDE multitrack export, leading-silence WAV alignment, and buffer cleanup)

---

## Executive Summary

A programmatic audit of every exported WAV file and `multitrack_manifest.json` across the last six X-Append sessions revealed **four distinct, compounding bugs** that produce empty (44-byte header-only) or completely silent (12 MB – 428 MB of all-zero float32 samples) multitrack WAV files:

1. **Bug 1 (Critical — Data Loss): Design-Track `reconcile` Thrashing Loop → Disk Exhaustion → 44-Byte Truncated WAVs & Deleted Raw Buffer**  
   When a dictionary-wrapped Design synthesizer's terminal master synth (`masterFx`) is freed, `ScPerfMixer.detectActiveDesigns` falls through to its stale `Group` + `Bus` and blindly marks the dead `Group` as playing (`NodeWatcher.register(g, true)`). Because `Group.before(grp)` fails on `scsynth`, `stripGroup.isPlaying` remains `false`, causing `reconcile` (running every `0.25s`) to tear down and re-spawn a new `DiskOut` take **4 times per second** for the rest of the performance (**268 ghost takes** on Dec 3 PM; **1,233 ghost takes** on Dec 4 Improfest). At export time, padding each ghost take with 190–320 MB of leading silence exhausted `D:`, truncating all subsequent real tracks to **44-byte WAV headers**, and `promptAndSaveMultitrackBuffer` then **permanently deleted the raw buffer** because `exportMultitrackToDirectory` still returned `true`.
2. **Bug 2 (Critical — 100% Silent Stems): Standalone Compose `Pbindef` Routing Ignored (`pdef.set` vs `PbindProxy`)**  
   Every single standalone `Pbindef` track across all sessions (15 out of 15 audited `Seq` tracks) exported as **100% digital silence (`peak = 0.0`)** despite running for 18–72 seconds. `ScPerfMixer.attachTrack` uses `pdef.set(\out, trackBus.index, \group, pbindSourceGroup.nodeID)`, which only modifies `pdef.envir` (event defaults) and is **overridden** by the explicit `\out, ~synthBus` key inside the `Pbindef`'s `PbindProxy`.
3. **Bug 3 (High — Multi-GB Silent Duplicates): `NodeWatcher` Race & Design Init Transition Ghost Takes**  
   `attachTrack` registers `stripGroup` with `NodeWatcher.register(stripGroup)` (`assumePlaying = false`). If `reconcile` fires within the 1–5 ms UDP round-trip before `/n_go` arrives, `stripGroup.isPlaying.not` falsely marks the brand-new track stale, closes a 1–2 ms silent WAV (~3.6 KB), and immediately re-attaches it. Similarly, Design synths are briefly attached in `inPlaceBus` mode for ~60 ms before `masterFx` finishes spawning. Because export only checks `fileSize > 44`, each 3.6 KB silent ghost take gets padded with **24–387 MB of leading silence**.
4. **Bug 4 (Medium): Post-`CmdPeriod` Silent `master_mix` & Missing SC Audio Session (Dec 2)**  
   `ScPerfMixer.onCmdPeriod` automatically restarts `startMasterRecording` on a silent bus `0` when the user stops audio at the end of a session, exporting a 300–400 MB all-silent trailing `master_mix.wav` (Nov 27, Dec 1). On Dec 2 (`multitrack_2026-12-02_07-41-00`), zero SuperCollider tracks were captured (only `00_performer_voice.wav`).

---

## Cross-Session Audit Summary (Nov 27 – Dec 4, 2026)

| Session Export Folder | Manifest Tracks | Empty (44 B) WAVs | 100% Silent WAVs (On Disk) | Primary Glitches Observed |
|---|---:|---:|---:|---|
| `multitrack_2026-11-27_13-52-05` | 24 | 0 | **7** | 3 silent Compose `Pbindef` tracks (`orquideaGotas`, `orquideaCasca`); 3 init ghost takes; 1 post-`CmdPeriod` silent `22_master_mix.wav` (318 MB) |
| `multitrack_2026-12-01_07-31-25` | 23 | 0 | **8** | 3 silent Compose `Pbindef` tracks (`habito_pontoSeq`, `habito_fmSeq`, `habito_bellSeq`); 4 init ghost takes; 1 post-`CmdPeriod` silent `21_master_mix.wav` (401 MB) |
| `multitrack_2026-12-02_07-41-00` | 1 | 0 | 0 | **0 SuperCollider tracks recorded** (only `00_performer_voice.wav` captured) |
| `multitrack_2026-12-03_07-56-11` | 29 | 0 | **9** | 3 silent Compose `Pbindef` tracks (`firmeMaleadoHasteSeq/GotaSeq/SinoSeq`); 6 init/transition ghost takes (`salarioMinimo`, `espantoInterrogativo`, `petroleoCentralMasterFx` ×2, `animaNinho`, `respostaCoral`) |
| `multitrack_2026-12-03_19-10-34` | **298** | 0 | **10** (after manual cleanup of 266 ghost takes) | **268 thrashing ghost takes** of `coragemRenovada` (every `0.26s`, ~85 GB of leading silence before manual deletion on Dec 5); 6 silent Compose `Pbindef` tracks (`impulsoCriador*Seq` ×3, `bestificante*Seq` ×3); 2 init ghost takes |
| `improfest/multitrack_2026-12-04_17-08-58` | 99 (of **1,264** total takes!) | **5** (44 B) + **1** (872 B) | **9** | **1,233 thrashing ghost takes** of `nucleoAlturas` (`takeIdx 26..1258`, every `0.25s`) → filled `D:` after take 98 (~14.2 GB) → truncated takes `99..1263` including real late tracks (`A29_sala5`, `A30_palavrasAlheias`, `D31_orgaoVivoMasterFx`, `performer_voice`) to 44 B / 872 B → **raw buffer deleted**; 3 silent Compose `Pbindef` tracks (`eAi*Seq`); 6 init ghost takes |

---

## Detailed Root-Cause Analysis

### Bug 1: Design-Track `reconcile` Thrashing Loop & Destructive Export Failure

#### Mechanism in `ScPerfMixer.sc`
1. During the Dec 4th Improfest performance, `DESIGN 12` (`~nucleoAlturas`, terminal synth `nucleoAlturasMasterFx`) ran cleanly from `t = 350.44s` until `t = 543.78s` (`14_D12_nucleoAlturasMasterFx.wav`, 171.7s active audio, peak `0.7111`).
2. At `t = 543.78s`, `~nucleoAlturas[\masterFx]` was freed (adding its `nodeID` to `freedDesignIds`), **but `currentEnvironment[\nucleoAlturas]` still held references to `synthGroup`/`fxGroup` and `masterBus`**, even though those server-side groups were already dead.
3. On the very next `reconcile` tick (`t = 543.787s`), `detectActiveDesigns` ([`ScPerfMixer.sc:766-889`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc#L766-L889)) skipped `dictSynth` (because `freedDesignIds.includes(candidate.nodeID)` was true), **fell through to `groupKeys`** (`line 808`), and executed:
   ```supercollider
   // ScPerfMixer.sc:815-818
   if(g.isPlaying.not) {
       NodeWatcher.register(g, true); // BUG: blindly assumes dead group g is playing!
       g.onFree({ freedDesignIds.add(g.nodeID) });
   };
   ```
4. Because `dictGroup` and `dictBus` were non-nil, lines 872–887 returned a desired track `design:nucleoAlturas` in `inPlaceBus` mode.
5. `attachTrack` ([`ScPerfMixer.sc:1166-1199`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc#L1166-L1199)) then executed:
   ```supercollider
   stripGroup = if(bus.index != 0) { Group.before(grp) } { Group.after(grp) };
   NodeWatcher.register(stripGroup);
   ...
   if(isRecording) { this.startTrackRecording(id, tracks[id]) };
   ```
   Because `grp` no longer existed on `scsynth`, `/g_new` failed (`Group not found`), so `stripGroup.isPlaying` **never became `true`**. Meanwhile, `startTrackRecording` allocated a 65,536-frame `Buffer`, incremented `recTakeCounter`, and opened `raw_XX_nucleoAlturas.wav` on disk.
6. Exactly `0.25s` later (`reconcileTask` loop at [`ScPerfMixer.sc:473`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc#L473)), `reconcile` checked:
   ```supercollider
   // ScPerfMixer.sc:591-593
   if(tr[\stripGroup].isNil or: { tr[\stripGroup].isPlaying.not }) {
       stale = true;
   };
   ```
   It removed the track, closed the silent `raw_XX_nucleoAlturas.wav`, and **immediately re-attached `design:nucleoAlturas` in step 5 (`line 602`)** — repeating **1,233 times** (`takeIdx 26` through `1258`) from `t = 543.79s` until the performance ended!
7. The exact same loop occurred on Dec 3 PM with `design:coragemRenovada` (**268 times**, `takeIdx 29..296`, every `0.26s`).

#### Catastrophic Cascade in `perf_mixer_widget.cpp`
1. At export time (`17:08:58` on Dec 4), `exportMultitrackToDirectory` ([`perf_mixer_widget.cpp:3237-3374`](../editors/sc-ide/widgets/perf_mixer_widget.cpp#L3237-L3374)) called `prependSilenceToWav` for every take with `offsetSec >= 543.79s`. Each ghost take required **~192–200 MB of leading zero bytes** (`544s × 44100 Hz × 2 ch × 4 bytes`).
2. `D:` was already heavily occupied by Dec 3 PM's 268 `coragemRenovada` ghost takes (~85 GB, which weren't deleted until Dec 5). After writing takes `26..98` (73 ghost takes ≈ **14.2 GB**), **`D:` ran completely out of free space**.
3. Inside `prependSilenceToWav` ([`perf_mixer_widget.cpp:160-186`](../editors/sc-ide/widgets/perf_mixer_widget.cpp#L160-L186)):
   - Lines 160–173 wrote the **44-byte RIFF/WAVE header** (`RIFF` + size + `WAVE` + `fmt ` + 16-byte fmt + `data` + size = 44 bytes).
   - Line 182 attempted to write the first 1 MB block of leading silence (`zeros`), failed with disk-full, and returned `false` — **leaving a 44-byte truncated WAV file on disk** (and for `1263_performer_voice.wav`, 44 bytes + 828 bytes of tiny 0.025s offset silence = **872 bytes**).
4. **Data Loss Bug** ([`perf_mixer_widget.cpp:3365-3370, 3471-3472`](../editors/sc-ide/widgets/perf_mixer_widget.cpp#L3365-L3370)):
   ```cpp
   if (!failedFiles.isEmpty()) {
       QMessageBox::warning(parent, tr("Partial Multitrack Export"), ...);
       return exportedCount > 0; // <-- RETURNS TRUE EVEN WHEN 1,165 FILES FAILED!
   }
   ...
   if (exportMultitrackToDirectory(finalDir, parent)) {
       cleanupSessionBufferDir(); // <-- PERMANENTLY DELETES RAW BUFFER ON E:!
   ```
   Because `exportedCount` was 99 (`> 0`), the IDE permanently deleted `E:/sc-multitrack-buffer/session_2026-12-04_16-49-10`, destroying the valid raw recordings of Movement III–IV tracks (`A29_sala5`, `A30_palavrasAlheias`, `D31_orgaoVivoMasterFx`, `performer_voice`, etc.).

---

### Bug 2: Standalone Compose `Pbindef` Tracks Are 100% Silent

- **Evidence:** Every single Compose `Pbindef` stem across all audited sessions had `peak = 0.0` (100% digital zeros), including:
  - Dec 4 Improfest: `21_C16_eAiChamadaSeq.wav` (153.8 MB), `22_C16_eAiTapaSeq.wav` (153.8 MB), `23_C16_eAiRespostaSeq.wav` (154.4 MB)
  - Dec 3 PM: `impulsoCriadorPulsoSeq`, `impulsoCriadorSoproSeq`, `impulsoCriadorFaiscaSeq`, `bestificanteCaixinhaSeq`, `bestificanteCarrosselSeq`, `bestificanteSussurroSeq`
  - Dec 3 AM: `firmeMaleadoHasteSeq`, `firmeMaleadoGotaSeq`, `firmeMaleadoSinoSeq`
  - Dec 1: `habito_pontoSeq`, `habito_fmSeq`, `habito_bellSeq`
  - Nov 27: `orquideaGotas`, `orquideaCasca`
- **Root Cause (`ScPerfMixer.sc:1080`):**
  ```supercollider
  // ScPerfMixer.sc:1079-1080
  // Redirect pattern events onto private trackBus inside pbindSourceGroup
  pdef.set(\out, trackBus.index, \group, pbindSourceGroup.nodeID);
  ```
  In SuperCollider, `Pbindef(\eAiChamadaSeq, \instrument, \eAiChamada, \out, ~synthBus, ...)` stores `\out` inside `pdef.source` (a `PbindProxy`). Calling `pdef.set(\out, ...)` only mutates `pdef.envir` (the fallback default event environment), which is **always shadowed** by explicit keys in `pdef.source`. Consequently, synths spawned by the `Pbindef` continued writing directly to `~synthBus` (captured only inside `safetyLimiter` and `master_mix`), while `trackBus` received zero audio.

---

### Bug 3: 1–60 ms Duplicate Silent Ghost Takes on Initial Track Spawn

- **Evidence (Dec 4 Improfest):**
  - `03_A3_castanhaFermentada.wav`: `duration_sec = 0.0012s` → 23.9 MB all-silence (followed 1.4 ms later by real `04_A3_castanhaFermentada.wav`)
  - `05_operaDylan.wav` (`0.059s`, 54.3 MB silence) + `06_D4_operaDylanMasterFx.wav` (`0.0016s`, 54.3 MB silence) → followed by real `07_D4_operaDylanMasterFx.wav`
  - `10_A9_tratoMucosa.wav` (`0.0015s`, 72.9 MB silence) → followed by real `11_A9_tratoMucosa.wav`
  - `15_A13_peoniasVinho.wav` (`0.0018s`, 128.3 MB silence) → followed by real `16_A13_peoniasVinho.wav`
  - `24_A17_cinzaBrutal.wav` (`0.0023s`, 176.0 MB silence) → followed by real `25_A17_cinzaBrutal.wav`
- **Leftover Raw Buffer Confirmation (`D:\sc-multitrack-buffer\session_2026-12-01_16-34-20`):**  
  Raw files `raw_01..raw_06` are all exactly **3,672 bytes** (~7 audio control blocks of zeros), created in the same second before the real takes `raw_07..raw_09`.
- **Root Causes:**
  1. `ScPerfMixer.sc:1022, 1083, 1125, 1167`: `NodeWatcher.register(stripGroup)` defaults to `assumePlaying = false`. When `reconcile` runs again within 1–5 ms (before `scsynth` returns `/n_go`), line 591 (`tr[\stripGroup].isPlaying.not`) prematurely marks the track stale, tears it down, and re-creates it.
  2. `ScPerfMixer.sc:872-887`: While a Design synth is mid-evaluation (`s.sync`), `detectActiveDesigns` momentarily sees `dictGroup` + `dictBus` (`inPlaceBus` mode) before `masterFx` spawns (`outSynth` mode), creating a ~59 ms ghost take.
  3. `perf_mixer_widget.cpp:3250`: Export only filters `fi.size() > 44`, padding every 3.6 KB silent ghost take with tens or hundreds of megabytes of leading silence.

---

### Bug 4: Post-`CmdPeriod` Silent `master_mix` & Dec 2 Missing SC Tracks

- `ScPerfMixer.onCmdPeriod` ([`ScPerfMixer.sc:148-150`](../SCClassLibrary/scide_scqt/ScPerfMixer.sc#L148-L150)) immediately calls `this.startMasterRecording` 0.12s after `CmdPeriod`. When the performer presses `Cmd+.` to end a performance and then stops recording 30s later, this writes a 300–400 MB all-silent trailing `master_mix.wav` (`Nov 27: 22_master_mix.wav`, `Dec 1: 21_master_mix.wav`).

---

## Recommended Fixes

1. **Fix `detectActiveDesigns` dead-group thrashing (`ScPerfMixer.sc:766-889`):**
   - Never fall through to `inPlaceBus` mode for a Design dictionary `eval` if its `masterFx`/`fxSynth` was already freed (`freedDesignIds.includes(candidate.nodeID)`). If the terminal synth is dead, treat the whole Design entry as dead and skip it.
   - Track a `createdAt = Main.elapsedTime` timestamp on every attached track in `tracks[id]` and give `stripGroup` a **0.5s grace period** before `reconcile` checks `tr[\stripGroup].isPlaying.not` (this eliminates **Bug 3a** immediately).
   - If a track fails to enter `isPlaying` after the 0.5s grace period, add its target `designGroup.nodeID` to `freedDesignIds` so it can **never** thrash in a loop!
   - Delay `startTrackRecording` until `stripGroup` actually receives `/n_go` (or debounce Design `inPlaceBus` attachment by 0.2s so `masterFx` finishes spawning first).
2. **Fix Compose `Pbindef` routing (`ScPerfMixer.sc:1080` & `1233`):**
   - Replace `pdef.set(\out, trackBus.index, \group, pbindSourceGroup.nodeID)` with `pdef.source.set(\out, trackBus.index, \group, pbindSourceGroup.nodeID)` (i.e. `Pbindef(pkey, \out, trackBus.index, \group, pbindSourceGroup.nodeID)`), and restore via `Pbindef(pkey, \out, orig[\out], \group, orig[\group])`.
3. **Fix Export Safety, Disk-Space Pre-Check & Silent-Take Filtering (`perf_mixer_widget.cpp`):**
   - **Never call `cleanupSessionBufferDir()` if `!failedFiles.isEmpty()`!** Return `false` (or a tri-state result) on partial failure so raw buffers are preserved for recovery.
   - **Remove truncated partial output files** if `prependSilenceToWav` returns `false` (`QFile::remove(dstPath)`).
   - **Pre-check `QStorageInfo(destDir).bytesAvailable()`** against the estimated total export size (including leading silence) before starting export, warning the user if space is insufficient.
   - **Skip zero-audio / sub-50ms ghost takes** (or check peak amplitude of `rawPath` before padding with hundreds of MB of leading silence).
   - **Defer `startMasterRecording` after `CmdPeriod`** until at least one active track exists, or skip exporting all-zero trailing `master_mix` takes.
