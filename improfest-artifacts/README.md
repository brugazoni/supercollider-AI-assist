# Improfest — X-Append Live Performance Documentation (December 4, 2026)

> **Performance File:** `xappend-improfest.scd` (2,475 lines)  
> **Date & Time:** Friday, December 4, 2026 · `16:48:55` – `17:08:34` (BRT / UTC−3)  
> **Recorded Audio Span:** `19 min 22 sec` (`1,162.14 s`, `t0 = 16:49:10.828`)  
> **Multitrack Export Folder (External):** `D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58` (3.51 GB, 32 WAV files on disk)  
> **Multitrack Audio Glitch Forensic Report:** [`MULTITRACK_AUDIO_GLITCH_REPORT.md`](./MULTITRACK_AUDIO_GLITCH_REPORT.md)

---

## 1. Executive Summary

The December 4, 2026 **Improfest** performance was a 19-minute, 22-second live human–AI electroacoustic improvisation driven by spoken Portuguese prompts captured in real time via `RealtimeSTT` (`whisper large-v3-turbo` on CUDA + `GTCRN ONNX` concert denoiser), orchestrated across **three frontier LLMs** via OpenRouter (`openai/gpt-6.1-sol`, `moonshotai/kimi-k3.1-pro`, and `anthropic/claude-opus-5.5`), and performed live in SuperCollider with a **Novation Launchkey 61** MIDI controller and the IDE's adaptive **Performance Mixer** and **Step Sequencer**.

### Key Performance Metrics
| Metric | Value |
|---|---|
| Total X-Append Code Blocks | **31** (`25` Append, `5` Design, `1` Compose) |
| LLM-Generated vs. Failsafe Blocks | **27** LLM-generated + **4** Failsafe Append beds (`A8`, `A9`, `A20`, `A29`) |
| Spoken Portuguese Utterances (STT) | **30** finalized utterances (`16:49:10` – `17:06:27`) |
| Total LLM API Calls | **29** (`22` GPT-6.1-Sol, `6` Kimi-K3.1-Pro, `1` Claude Opus 5.5) |
| Live Self-Healing Auto-Fixes | **2** (`fix_design_xappend` on `D4`, `fix_append_xappend` on `A18`) — 100% recovered |
| Design Synthesizers Built & Bound | **5** (`operaDylan`, `movimentoSorte`, `nucleoAlturas`, `percussaoAtonal`, `orgaoVivo`) |
| Step Sequencer Output | **5,584** MIDI notes · **2,040** CC messages · **11** live randomizations · **1** chord FX toggle |
| Master Mix Audio Active Window | `00:13.34` – `18:51.90` (`1,118.56 s` active audio, peak `0.9500`, RMS `0.1451`) |
| Total LLM API Cost | **\$1.1509** (\$0.6312 prompt + \$0.5197 completion) |
| Cumulative LLM Inference Time | **562.73 s** (parallelized across live performance) |
| Estimated Environmental Footprint | **0.1455 kWh** · **67.24 g CO₂eq** · **0.553 MJ PE** · **205.6 mL water** |
| Post-Session RAG & Fix Learning | **23** blocks ingested (**40** new vector chunks) · **2** fixes distilled by `gpt-6-luna` into 6 system prompt files |

---

## 2. Technical Stack & Live Setup

- **Audio & Server:** SuperCollider (`44,100 Hz`, 32-bit float multitrack `DiskOut` via `ScPerfMixer`; temporary raw buffer anchored at `E:/sc-multitrack-buffer/session_2026-12-04_16-49-10`, exported to `D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58`).
- **Audio Hardware Detected (`proxy_stdout.log`):** Steinberg UR44C (`Input 1/2`, `Voice`, `Streaming`), Realtek Microphone Array (index `17`, auto-selected for STT), ASIOVADPRO virtual mixes, VB-Audio Cable.
- **Speech-to-Text (STT):** `RealtimeSTT` running `large-v3-turbo` on `cuda`, language `pt`, `concert` noise reduction via `gtcrn_onnx`.
- **MIDI Hardware:** Novation **Launchkey 61** (`uid=3`, bound directly to each Design synthesizer's 2 keyboard zones and 10 CC targets).
- **LLM Routing:**
  - **Append (`append`, `fix_append_xappend`):** `openrouter/openai/gpt-6.1-sol` (OpenAI upstream) — fast incremental `Ndef` + `Pbindef` textures (`3.5s`–`15.7s`, avg `11.5s`).
  - **Design (`cross_append_design_lean`, `fix_design_xappend`):** `openrouter/moonshotai/kimi-k3.1-pro` (Relace upstream) — full multitimbral 2-zone MIDI + paginated Qt GUI synthesizers (`22.3s`–`69.0s`, avg `41.9s`).
  - **Compose (`cross_append_compose_lean`):** `openrouter/anthropic/claude-opus-5.5` (Amazon Bedrock upstream) — multi-voice `SynthDef` + `Pbindef` + `Tdef(\masterScore)` mini-piece (`58.5s`).
  - **Post-Session Fix Learning:** `openrouter/openai/gpt-6-luna`.

---

## 3. Dramaturgical & Structural Map (Four Movements)

The performer shaped the 19-minute improvisation into **four distinct movements**, using the spoken cue **`"Obrigado."`** as a structural cadence to fade out and clear active `Ndef` layers, immediately followed by **Failsafe Append** beds (`A8/A9`, `A20`, `A29`) to establish instant sonic continuity for the next movement while new spoken prompts were generated.

```mermaid
flowchart LR
    M1["Movement I (00:00-03:20)<br/>Epigenetic Clocks, Acrylic Morning,<br/>Cashew Paste, Dylan Thomas & Fortune<br/>A1-A3, D4-D5 -> A6 Perc -> A7 Obrigado"]
    M2["Movement II (03:23-08:58)<br/>Goya Prism, Mucosa, Conflict, Virtue,<br/>Pitch Processor + StepSeq, Peonies,<br/>Scarlet Sentinel, 'E ai' Compose, Brutal Grey<br/>A8-A11, D12, A13-A15, C16, A17 -> A18 Cloud -> A19 Obrigado"]
    M3["Movement III (09:04-15:07)<br/>Atonal Percussion + StepSeq,<br/>Expansive 11th/13th Chords,<br/>Heavy Rain & Violent Thunder<br/>A20, D21, A22-A26 -> A27 Faster -> A28 Obrigado"]
    M4["Movement IV / Coda (15:08-19:22)<br/>Sala 5, Borrowed Words &<br/>Living Pipe/Farfisa Organ<br/>A29-A30, D31 + Final 'E ai'"]

    M1 --> M2 --> M3 --> M4
```

### Movement I (`00:00` – `03:20` · `16:49:10` – `16:52:28`)
- **Opening Texts:** Scientific (DNA methylation / epigenetic clocks), visual art (*Manhã de quarta-feira, guache/acrílico sobre tela*), culinary recipe (fermented cashew paste), literary/operatic (Stravinsky/Dylan Thomas unrealized opera), and philosophical/I Ching (*boa fortuna e infortúnio surgem do movimento*).
- **Sonic Arc:** Three layered `Ndef`+`Pbindef` voices (`relogioEpigenetico`, `manhaAcrilica`, `castanhaFermentada`) joined at `02:34`–`02:49` by two playable Design synths (`operaDylanMasterFx` after a 22.3s live GUI auto-fix, and `movimentoSorteMasterFx`). At `03:00` (`A6`), all three textures are transformed into atonal percussion; at `03:09` (`A7: "Obrigado."`), the Movement I layers fade and clear (`197.08s` in the audio stems).

### Movement II (`03:23` – `08:58` · `16:52:33` – `16:58:09`)
- **Texts:** War/inner conflict (*"contra qualquer guerra, externa ou interna"*), psychoacoustics (central pitch processor), Montaigne on cruelty and virtue, Tang poetry / wine among peonies, scarlet sentinel on a grey tower with a gleaming rifle, and the casual Brazilian greeting **`"E aí."`**.
- **Sonic Arc:** Anchored immediately by two failsafe beds (`goyaPrisma`, `tratoMucosa`), expanding to **8 simultaneous `Ndef` layers** plus **Design 12 (`nucleoAlturasMasterFx`)** — which becomes the centerpiece of the Step Sequencer (`06:20`–`09:03`, 10 live randomizations, Chord FX enabled at `07:18`). At `06:49`, **Compose 16 (`E aí.`)** by Claude Opus 5.5 enters as a 33-second D-centered call-and-response (`eAiCalor` + `eAiChamadaSeq` / `eAiRespostaSeq` / `eAiTapaSeq` through `safetyLimiter`). At `08:23`, `A18` (*"Todas as camadas em nuvem."*) dissolves all active layers into a cloud (after a 13.9s auto-fix), and `A19` (`"Obrigado."`) clears all 8 layers at `t = 537.60s`.
- **Technical Inflection Point (`t = 543.78s`):** When `nucleoAlturasMasterFx` stops 6 seconds after `A19`, `ScPerfMixer.detectActiveDesigns` enters the **0.25s dead-group thrashing loop** (`1,233` ghost takes of `nucleoAlturas`), which later causes disk exhaustion during multitrack export.

### Movement III (`09:04` – `15:07` · `16:58:15` – `17:04:17`)
- **Texts:** Direct musical & atmospheric cues: *"Percussão atonal."*, *"Grandes acordes expansivos."*, harmonic theory on 11th/13th sonorities, *"Chuva forte."*, *"Trovões."*, *"Trovões próximos e violentos."*, *"Tudo mais rápido."*.
- **Sonic Arc:** Opens with failsafe bed `fantasiaLeve` (`A20`) and **Design 21 (`percussaoAtonalMasterFx`)**, targeted by the Step Sequencer at `11:21` (120 BPM, 4-step pattern, randomized at `11:24`, running until `15:01`). Over this metallic/skin atonal percussion, the performer builds an expansive harmonic storm (`acordesHorizonte`, `ornamentosExtensos`, `chuvaForte`, `trovoesDistantes`), intensifies the thunder (`A26`), accelerates all 5 layers (`A27`), and clears the movement with `"Obrigado."` (`A28`).

### Movement IV / Coda (`15:08` – `19:22` · `17:04:18` – `17:08:33`)
- **Texts:** Reflective literary quote (*"Minha incerteza e meu senso de dever são igualmente grandes..."*), *"Orgão."*, and two final spoken `"E aí."` utterances (`16:52`, `17:16`).
- **Sonic Arc:** Failsafe bed `sala5` (`A29`), poetic layer `palavrasAlheias` (`A30`), and **Design 31 (`orgaoVivoMasterFx`)** — a dual-zone Farfisa + Pipe Organ synthesizer evaluated at `17:03` (`17:06:14`) and played live on the Launchkey 61 until `18:52`, closing the performance.

---

## 4. Complete 31-Block Performance Ledger

| # | Mode | Eval Time (Offset) | Spoken Prompt / Cue | Model / Source | Gen Time / Cost | SuperCollider Symbols | Exported WAV Status |
|---:|---|---|---|---|---|---|---|
| 1 | `APPEND` | `16:49:24` (`00:13`) | *Os relógios epigenéticos funcionam analisando marcas de metilação no DNA.* | `gpt-6.1-sol` | `11.8s` / \$0.0327 | `Ndef(\relogioEpigenetico)` + `Seq` | `01_A1_relogioEpigenetico.wav` — **Active** (`183.8s`, pk `0.162`) |
| 2 | `APPEND` | `16:49:49` (`00:38`) | *Manhã de quarta-feira, o Acha Acrílico sobre tela.* | `gpt-6.1-sol` | `12.7s` / \$0.0354 | `Ndef(\manhaAcrilica)` + `Seq` | `02_A2_manhaAcrilica.wav` — **Active** (`158.9s`, pk `0.820`) |
| 3 | `APPEND` | `16:50:19` (`01:08`) | *Pasta de castanha de caju fermentada, 200g de castanha de caju crua...* | `gpt-6.1-sol` | `11.5s` / \$0.0342 | `Ndef(\castanhaFermentada)` + `Seq` | `03` (1ms silent ghost) + `04_A3_castanhaFermentada.wav` — **Active** (`129.2s`, pk `0.208`) |
| 4 | `DESIGN` | `16:51:45` (`02:34`) | *Qual era o assunto da ópera que você planejou com Dylan Thomas?...* | `kimi-k3.1-pro` (+`fix`) | `45.5s` + `22.3s` / \$0.0793 | `~operaDylan` (`Voice1/2`, `MasterFx`) | `05`/`06` (silent ghosts) + `07_D4_operaDylanMasterFx.wav` — **Active** (`20.0s`, pk `0.274`) |
| 5 | `DESIGN` | `16:52:00` (`02:49`) | *A boa fortuna e o infortúnio, o arrependimento e a humilhação surgem do movimento.* | `kimi-k3.1-pro` | `37.9s` / \$0.0450 | `~movimentoSorte` (`Voice1/2`, `MasterFx`) | `08_D5_movimentoSorteMasterFx.wav` — **Active** (`22.6s`, pk `0.453`) |
| 6 | `APPEND` | `16:52:22` (`03:11`) | *Transforme as texturas em percussão latonal.* | `gpt-6.1-sol` | `11.4s` / \$0.0343 | Modulates `A1`–`A3` `Pbindef`s | Modulated in-place on `01`, `02`, `04` |
| 7 | `APPEND` | `16:52:28` (`03:17`) | *Obrigado.* | `gpt-6.1-sol` | `6.6s` / \$0.0355 | Clears `A1`–`A3` | Ends `01`, `02`, `04` at `03:17` |
| 8 | `APPEND` | `16:52:33` (`03:23`) | *(Failsafe Append preset)* | `failsafe` | `0s` / \$0 | `Ndef(\goyaPrisma)` + `Seq` | `09_A8_goyaPrisma.wav` — **Active** (`333.9s`, pk `1.092`) |
| 9 | `APPEND` | `16:52:37` (`03:27`) | *(Failsafe Append preset)* | `failsafe` | `0s` / \$0 | `Ndef(\tratoMucosa)` + `Seq` | `10` (1.5ms silent ghost) + `11_A9_tratoMucosa.wav` — **Active** (`330.8s`, pk `0.920`) |
| 10 | `APPEND` | `16:53:27` (`04:16`) | *Mas contra quem? Contra qualquer pessoa, qualquer guerra, externa ou interna.* | `gpt-6.1-sol` | `15.7s` / \$0.0346 | `Ndef(\conflitoInterior)` + `Seq` | `12_A10_conflitoInterior.wav` — **Active** (`281.6s`, pk `0.149`) |
| 11 | `APPEND` | `16:54:53` (`05:42`) | *Da crueldade, parece-me que a virtude é coisa diferente e mais nobre...* | `gpt-6.1-sol` | `12.8s` / \$0.0328 | `Ndef(\virtudeFirme)` + `Seq` | `13_A11_virtudeFirme.wav` — **Active** (`195.4s`, pk `0.147`) |
| 12 | `DESIGN` | `16:55:02` (`05:51`) | *Vamos chamar esse mecanismo de reconhecimento de processador central de alturas...* | `kimi-k3.1-pro` | `44.5s` / \$0.0483 | `~nucleoAlturas` (`Periferica`, `Central`, `MasterFx`) | `14_D12_nucleoAlturasMasterFx.wav` — **Active** (`171.7s`, pk `0.711`); **thrashed after `09:04`** |
| 13 | `APPEND` | `16:55:15` (`06:04`) | *Entre as peônias, um jarro de vinho. Eu bebo, vejo, bebo até o vermelho.* | `gpt-6.1-sol` | `12.8s` / \$0.0379 | `Ndef(\peoniasVinho)` + `Seq` | `15` (1.7ms silent ghost) + `16_A13_peoniasVinho.wav` — **Active** (`173.8s`, pk `0.201`) |
| 14 | `APPEND` | `16:55:30` (`06:19`) | *Na velha torre cinza, uma guarita e a sentinela de escarlate...* | `gpt-6.1-sol` | `14.7s` / \$0.0375 | `Ndef(\sentinelaEscarlate)` + `Seq` | `17_A14_sentinelaEscarlate.wav` — **Active** (`158.3s`, pk `0.150`) |
| 15 | `APPEND` | `16:55:44` (`06:33`) | *Maneja o fuzil como a fim de que faísque ao sol vermelho.* | `gpt-6.1-sol` | `13.5s` / \$0.0371 | `Ndef(\faiscaSolar)` + `Seq` | `18_A15_faiscaSolar.wav` — **Active** (`144.7s`, pk `0.168`) |
| 16 | `COMPOSE` | `16:56:00` (`06:49`) | *E aí.* | `claude-opus-5.5` | `58.5s` / \$0.1941 | `Ndef(\eAiCalor)`, `Ndef(\safetyLimiter)`, `Pbindef(\eAiChamadaSeq/TapaSeq/RespostaSeq)`, `Tdef(\masterScore)` | `19` & `20` **Active** (`33.6s`/`31.6s`); **`21`–`23` 100% SILENT (Bug 2)** |
| 17 | `APPEND` | `16:57:30` (`08:19`) | *Percussão cinza, fuzil, crueldade.* | `gpt-6.1-sol` | `12.1s` / \$0.0373 | `Ndef(\cinzaBrutal)` + `Seq` | `24` (2.3ms silent ghost) + `25_A17_cinzaBrutal.wav` — **Active** (`38.7s`, pk `0.128`) |
| 18 | `APPEND` | `16:58:01` (`08:50`) | *Todas as camadas em nuvem.* | `gpt-6.1-sol` (+`fix`) | `13.5s` + `13.9s` / \$0.0547 | Transforms all Movement II layers | Modulated in-place before `08:58` |
| 19 | `APPEND` | `16:58:09` (`08:58`) | *Obrigado.* | `gpt-6.1-sol` | `7.7s` / \$0.0092 | Clears all 8 Movement II `Ndef`s + `masterScore` | Ends `09`–`18`, `25` at `08:58` (`537.6s`) |
| 20 | `APPEND` | `16:58:15` (`09:04`) | *(Failsafe Append preset)* | `failsafe` | `0s` / \$0 | `Ndef(\fantasiaLeve)` + `Seq` | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 21 | `DESIGN` | `16:58:51` (`09:41`) | *Percussão atonal.* | `kimi-k3.1-pro` | `32.2s` / \$0.0413 | `~percussaoAtonal` (`Metal`, `Pele`, `MasterFx`) | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 22 | `APPEND` | `17:00:00` (`10:49`) | *Grandes acordes expansivos.* | `gpt-6.1-sol` | `13.5s` / \$0.0400 | `Ndef(\acordesHorizonte)` + `Seq` | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 23 | `APPEND` | `17:00:38` (`11:27`) | *Em geral, as sonoridades de 11ª e 13ª são criadas por pedais...* | `gpt-6.1-sol` | `11.6s` / \$0.0327 | `Ndef(\ornamentosExtensos)` + `Seq` | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 24 | `APPEND` | `17:02:35` (`13:24`) | *Chuva forte.* | `gpt-6.1-sol` | `9.8s` / \$0.0351 | `Ndef(\chuvaForte)` + `Seq` | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 25 | `APPEND` | `17:03:04` (`13:53`) | *Trovões.* | `gpt-6.1-sol` | `15.7s` / \$0.0386 | `Ndef(\trovoesDistantes)` + `Seq` | Lost to disk-full export failure (present in `00_master_mix.wav`) |
| 26 | `APPEND` | `17:03:28` (`14:17`) | *Trovões próximos e violentos.* | `gpt-6.1-sol` | `8.1s` / \$0.0317 | Modulates `Ndef(\trovoesDistantes)` | Modulated in-place |
| 27 | `APPEND` | `17:04:13` (`15:02`) | *Tudo mais rápido.* | `gpt-6.1-sol` | `6.7s` / \$0.0310 | Accelerates `A20`, `A22`–`A25` `Pbindef`s | Modulated in-place |
| 28 | `APPEND` | `17:04:17` (`15:06`) | *Obrigado.* | `gpt-6.1-sol` | `3.5s` / \$0.0048 | Clears `A20`, `A22`–`A25` | Ends Movement III |
| 29 | `APPEND` | `17:04:20` (`15:09`) | *(Failsafe Append preset)* | `failsafe` | `0s` / \$0 | `Ndef(\sala5)` + `Seq` | `1259`/`1260_A29_sala5.wav` — **44 B Truncated (Bug 1)** |
| 30 | `APPEND` | `17:05:10` (`15:59`) | *Minha incerteza e meu senso de dever são igualmente grandes...* | `gpt-6.1-sol` | `13.2s` / \$0.0331 | `Ndef(\palavrasAlheias)` + `Seq` | `1261_A30_palavrasAlheias.wav` — **44 B Truncated (Bug 1)** |
| 31 | `DESIGN` | `17:06:14` (`17:03`) | *Orgão.* | `kimi-k3.1-pro` | `69.0s` / \$0.0425 | `~orgaoVivo` (`Farfisa`, `Tubos`, `MasterFx`) | `1262_D31_orgaoVivoMasterFx.wav` — **44 B Truncated (Bug 1)** |

*(Note: Two additional spoken utterances `"E aí."` at `17:06:02` and `17:06:27` were transcribed before dictation stopped at `17:06:28`, without spawning new code blocks. Note also that `00_master_mix.wav` captured the **entire** `19m 22s` performance intact from `00:13.34` to `18:51.90`!)*

---

## 5. Step Sequencer & Design Synthesizer Telemetry

Captured in [`multitrack-metadata/step_seq_trace.json`](./multitrack-metadata/step_seq_trace.json) (44 events, `5,584` notes, `2,040` CC messages):

1. **`D4: operaDylanMasterFx`** (`02:34.8`): Evaluated (`11,551` chars after auto-fix), bound to Launchkey 61 (`uid=3`), 2 zones / 10 CC targets. Active audio `02:59.8`–`03:19.8`.
2. **`D5: movimentoSorteMasterFx`** (`02:49.8`): Evaluated (`13,239` chars), bound to Launchkey 61 (`uid=3`, 3 MIDIdefs rebound). Active audio `02:59.8`–`03:22.4`; deactivated at `03:37.6`.
3. **`D12: nucleoAlturasMasterFx`** (`05:51.3`): Evaluated (`13,750` chars), bound to Launchkey 61. Targeted by Step Sequencer at `06:19.7`, started @ 120 BPM (`10` steps, `div_idx=2`) at `06:27.0`, randomized **10 times** between `06:24` and `07:31`, with **Chord FX** enabled (`voicing=5`, `enabled=1`) at `07:17.8`–`07:18.9`. Active audio `06:11.9`–`09:03.6`.
4. **`D21: percussaoAtonalMasterFx`** (`09:40.7`): Evaluated (`12,430` chars), bound to Launchkey 61. Step Sequencer switched from `nucleoAlturasMasterFx` to `percussaoAtonalMasterFx` at `11:21.0` (2 parallel sequencers), started @ 120 BPM (`4` steps, `div_idx=2`) at `11:21.5`, randomized at `11:24.0`, deactivated at `15:01.3`.
5. **`D31: orgaoVivoMasterFx`** (`17:03.2`): Evaluated (`10,240` chars), bound to Launchkey 61 (`2` zones: Farfisa + Pipe Organ, 10 CC targets), played live through the coda until `18:52`.

---

## 6. Live Self-Healing & Post-Session Learning

- **Live Auto-Fix #1 (`16:51:45`, `fix_design_xappend`, `kimi-k3.1-pro`, `22.34s`, \$0.0351):**  
  Caught `__VAL_ERROR__: ERROR: Message 'asView' not understood.` during `DESIGN 4 (operaDylanMasterFx)` Qt GUI generation and repaired it live before evaluation.
- **Live Auto-Fix #2 (`16:58:01`, `fix_append_xappend`, `gpt-6.1-sol`, `13.92s`, \$0.0184):**  
  Caught `__VAL_ERROR__: ERROR: Message 'at' not understood.` during `APPEND 18 (Todas as camadas em nuvem.)` when indexing `~nucleoAlturas[\fxGroup]` and repaired it live.
- **Post-Session Knowledge Ingestion (`17:08:47`, `proxy_stdout.log`):**  
  - **RAG Vector DB:** `23` blocks processed → `40` new chunks added to `vectordb_knowledge_base`.
  - **Fix Learning (`openrouter/openai/gpt-6-luna`):** `2` verified fixes distilled and appended to `system-improvements.md`, `sys-improvements-v2.md`, `system-instruction-incremental-v3.md`, `compose-lean-v1.md`, `design-lean-v1.md`, and `generate-lean-v1.md`.

---

## 7. Cost, Token & Environmental Footprint Breakdown

| Model | Upstream | Calls | Input Tokens | Output Tokens (Reasoning) | Total Time | Cost (USD) | Energy (Wh) | CO₂eq (g) | Water (mL) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `openai/gpt-6.1-sol` | OpenAI | 22 | 246,140 | 14,231 (1,679) | 252.75 s | \$0.7004 | 25.90 | 10.61 | 93.4 |
| `moonshotai/kimi-k3.1-pro` | Relace | 6 | 59,959 | 29,684 (6,830) | 251.47 s | \$0.2564 | 89.64* | 44.82* | 0.0* |
| `anthropic/claude-opus-5.5` | Amazon Bedrock | 1 | 14,676 | 6,770 (3,334) | 58.51 s | \$0.1941 | 29.92 | 11.81 | 112.2 |
| **Total** | | **29** | **320,775** | **50,685 (11,843)** | **562.73 s** | **\$1.1509** | **145.46** | **67.24** | **205.6** |

*\*`kimi-k3.1-pro` environmental figures use EcoLogits fallback heuristic; `gpt-6.1-sol` and `claude-opus-5.5` use EcoLogits v0.11.3.*

---

## 8. Artifact Inventory in `improfest-artifacts/`

| Path | Size | Original Source & Description |
|---|---:|---|
| [`README.md`](./README.md) | — | This master performance map & documentation |
| [`MULTITRACK_AUDIO_GLITCH_REPORT.md`](./MULTITRACK_AUDIO_GLITCH_REPORT.md) | — | Deep forensic report on the 4 multitrack audio rendering/export bugs |
| [`code/xappend-improfest.scd`](./code/xappend-improfest.scd) | 103.4 KB | `sc-gen-rag/sc-files/xappend-improfest.scd` — Complete 31-block SuperCollider performance code |
| [`code/xappend-improfest.scd.ai-session.json`](./code/xappend-improfest.scd.ai-session.json) | 1.16 MB | `sc-gen-rag/sc-files/xappend-improfest.scd.ai-session.json` — Full IDE AI session state |
| [`code/session-recording_2026-12-04_16-49-10.scd`](./code/session-recording_2026-12-04_16-49-10.scd) | 102.3 KB | `sc-gen-rag/sc-files/session-recordings/2026-12-04_16-49-10.scd` — Formatted SuperCollider `History` replay |
| [`code/HistoryLog_261204_164910.scd`](./code/HistoryLog_261204_164910.scd) | 103.9 KB | `%LOCALAPPDATA%\SuperCollider\HistoryLogs\log_History_261204_164910.scd` — Raw SC `History` log |
| [`logs-and-traces/2026-12-04_16-46.md`](./logs-and-traces/2026-12-04_16-46.md) | 1.06 MB | `sc-gen-rag/use-logs/2026-12-04_16-46.md` — Full prompt, RAG retrieval, and LLM output transcript |
| [`logs-and-traces/trace_2026-12-04_16-46.jsonl`](./logs-and-traces/trace_2026-12-04_16-46.jsonl) | 25.8 KB | `sc-gen-rag/use-logs/.trace_2026-12-04_16-46.jsonl` — 75-event structured JSONL performance trace |
| [`logs-and-traces/stats_2026-12-04_16-46.json`](./logs-and-traces/stats_2026-12-04_16-46.json) | 46.5 KB | `sc-gen-rag/use-logs/.stats_2026-12-04_16-46.json` — Per-generation latency, tokens, cost & EcoLogits stats |
| [`logs-and-traces/session_map_snapshot.json`](./logs-and-traces/session_map_snapshot.json) | 12.5 KB | `sc-gen-rag/use-logs/.session_map.json` — Session-to-log mapping snapshot |
| [`logs-and-traces/proxy_stdout.log`](./logs-and-traces/proxy_stdout.log) | 2.76 MB | `sc-gen-rag/proxy_stdout.log` — Backend IPC, audio device list, and post-session RAG/fix-learning log |
| [`logs-and-traces/dictation_debug.log`](./logs-and-traces/dictation_debug.log) | 273.7 KB | `sc-gen-rag/dictation_debug.log` — RealtimeSTT & GTCRN denoiser debug log |
| [`logs-and-traces/dictation_on_final.log`](./logs-and-traces/dictation_on_final.log) | 172.6 KB | `sc-gen-rag/dictation_on_final.log` — Finalized STT utterance callback log |
| [`logs-and-traces/gui_backend_env.log`](./logs-and-traces/gui_backend_env.log) | 4.7 KB | `gui_backend_env.log` — Backend runtime environment variables |
| [`logs-and-traces/child_spawn_debug.log`](./logs-and-traces/child_spawn_debug.log) | 15.6 KB | `child_spawn_debug.log` — Worker process spawn trace |
| [`logs-and-traces/mp_child_debug_startup.log`](./logs-and-traces/mp_child_debug_startup.log) | 237.8 KB | `sc-gen-rag/mp_child_debug_startup.log` — Multiprocessing child startup trace |
| [`logs-and-traces/module_import_debug.log`](./logs-and-traces/module_import_debug.log) | 741.7 KB | `sc-gen-rag/module_import_debug.log` — Python backend invocation & import trace |
| [`multitrack-metadata/multitrack_manifest.json`](./multitrack-metadata/multitrack_manifest.json) | 41.9 KB | `D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58\multitrack_manifest.json` |
| [`multitrack-metadata/step_seq_trace.json`](./multitrack-metadata/step_seq_trace.json) | 17.8 KB | `D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58\step_seq_trace.json` |
| [`multitrack-metadata/performer_voice_transcript.txt`](./multitrack-metadata/performer_voice_transcript.txt) | 2.0 KB | `D:\ensaios supercollider\improfest\multitrack_2026-12-04_17-08-58\performer_voice_transcript.txt` |
| [`multitrack-metadata/wav_audio_audit.json`](./multitrack-metadata/wav_audio_audit.json) | — | Programmatic audio-level audit (size, duration, active window, peak, RMS, status) of all 32 exported WAVs on `D:` |
