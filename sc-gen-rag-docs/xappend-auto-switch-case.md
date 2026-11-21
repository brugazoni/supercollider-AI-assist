# X-Append Auto Switch Case: Jev (OpenRouter Decisions API) Integration, Queue Architecture & Stress Report

## 1. Overview & Motivation

The **X-Append** tab in the SuperCollider AI Assist IDE unifies four distinct generative SuperCollider workflows behind a single voice-dictation, preset, and text-input console:

| Use Case | Primary Output Architecture | Typical Musical / Textual Intent |
|---|---|---|
| **Append** (`append`) | Single incremental `Ndef` / `Pbindef` / effect slot `[10..12]` / `.xset` / fade-out block | Adding one layer, modifying FX/tempo/cutoff, muting/fading out, or ending an already running composition |
| **Generate** (`generate`) | Open-ended multi-layer JITLib soundscape (`Ndef` + `Pbindef`, 2–4 layers, no fixed ending) | Continuous grooves, evolving ambient textures, static scenes, environmental/descriptive prompts |
| **Compose** (`compose`) | Fixed-timeline multi-movement piece (`\safetyLimiter`, `Tdef(\masterScore)`, chronological cues, scoped cleanup) | Narrative pieces, dramatic arcs, timed movements, stories/chronicles with temporal progression and ending |
| **Design** (`design`) | Playable multitimbral MIDI synthesizer (`SynthDef`s + `MIDIdef`s + paginated Qt/SC GUI with zones & character FX) | Playable keyboard/MIDI instruments, sound-sculptures with sliders/knobs, interactive patches |

Previously, the performer had to manually click the corresponding radio button (`Append`, `Compose`, `Design`, `Generate`) before speaking or submitting a prompt. During live performance with continuous voice dictation, switching modes manually breaks flow.

**Auto Switch Case** solves this by placing an **`Auto Switch Case`** checkbox in the X-Append controls row (alongside `Use KB`, `Lean Prompt`, `Auto Fix`, and `Multitrack Rec`). When checked, each incoming prompt—whether from **voice typing** (`dictation_final`), **preset buttons** (`Send Append` / `Send Compose` / `Send Design` / `Send Generate`), or manual **Submit**—is first classified by **TypeSafe Jev** (`~typesafe/jev-latest`) via OpenRouter's **Decisions API**, and then automatically routed through the chosen mode's system messages, Lean Prompt setting, per-mode OpenRouter model override, and `Use KB` RAG pipeline.

---

## 2. Why TypeSafe Jev (OpenRouter Decisions API)

Unlike generative LLMs queried via `/api/v1/chat/completions`, **Jev** is a "System One" structured decision model exposed on OpenRouter at:

- **Endpoint**: `POST https://openrouter.ai/api/alpha/decisions` (configured via `config.OPENROUTER_DECISIONS_URL`)
- **Model**: `~typesafe/jev-latest` (configured via `config.JEV_DECISION_MODEL`; resolves upstream to e.g. `typesafe/jev-1.14-20261014`)

Instead of generating free-form prose tokens, Jev evaluates a structured `state` object against a typed `choice` question (`use_case`) and returns:
- The winning discrete decision (`"append"`, `"compose"`, `"design"`, or `"generate"`),
- A calibrated probability distribution (`probabilities`) across all four modes,
- A confidence score (`confidence` in `[0.0, 1.0]`),
- Token usage and exact OpenRouter cost (`usage.input_tokens`, `usage.output_tokens`, `usage.cost`).

Because Jev performs non-generative classification over a persistent keep-alive `httpx.Client` pool (`_acquire_jev_http_client`, eliminating per-call TLS handshakes), decisions complete in **~0.39 s median** at **~$0.000032 per classification** (~0.0008 kWh / ~0.40 g CO2eq heuristic footprint), adding negligible overhead compared to downstream LLM generation (typically 5–25 s and \$0.0005–\$0.02+).

---

## 3. End-to-End Architecture & Queue Synchronization

```
Voice Dictation (dictation_final) ─┐
Preset Button (onXTestSendClicked) ─┼─► XAppendJob { prompt, mode, kind, enqueuedAtMs, autoSwitch }
Manual Submit (onXAppendClicked)   ─┘            │
                                                 ▼
                                       mXAppendQueue (FIFO)
                                                 │
                                  dequeued ONLY when daemon & validation are idle
                                                 │
                              ┌──────────────────┴──────────────────┐
                              │ autoSwitch == true                  │ autoSwitch == false
                              ▼                                     ▼
                classifyAndSubmitCrossAppend()           submitCrossAppendForBlock(mode)
                  1. startXPromptTimer()
                  2. log [AUTO-SWITCH] to console
                  3. daemon cmd: classify_xappend_mode
                     (reads live _composition_states)
                  4. selectXAppendModeRadio(chosenMode)  ◄── updates UI radio for CURRENT active prompt
                  5. log [JEV -> MODE] conf & probs to console
                  6. submitCrossAppendForBlock(chosenMode, reuseActiveTimer=true)
                              │
                              ▼
                  cross_append (uses chosenMode's):
                    - effectiveXAppendModelKey(chosenMode) (per-mode OR Fast/Better or Global)
                    - lean_prompt (if chosenMode != "append" && Lean Prompt checked)
                    - use_kb (Use KB checkbox)
                    - system messages (mAppendSysMsgs or Plan/Code sys_msgs for chosenMode)
                              │
                              ▼
                  Parallel sclang Validation -> Auto-Fix / RAG Failsafe -> Main Server Eval
                              │
                              ▼
                  processXAppendQueue() dequeues next prompt in queue
```

### 3.1 Why Classification Happens at Dequeue Time (Not Enqueue Time)

When multiple prompts are queued (for example, the performer speaks 3 phrases while the first prompt is still generating and validating):

1. **Accurate UI Radio Reflection**: Only the prompt **currently being generated** is classified, so `selectXAppendModeRadio(chosenMode)` switches the UI radio button (`Append` / `Compose` / `Design` / `Generate`) to match the active prompt without being overwritten by queued items behind it.
2. **Fresh Composition State Awareness**: Queued Prompt #2 is classified *after* Prompt #1 finishes generating and updates `_composition_states[active_file]` (and waits on `_composition_state_events[active_file]` if a background state update is in flight). Thus, if Prompt #1 creates an initial soundscape (`(Empty)` → `Active Ndefs: \oceanDrone`), Prompt #2 ("add reverb to the drone") sees the updated state and is accurately classified as `append`.
3. **Serialized Single-Daemon Execution**: In `AiAssistWidget::handleDaemonResponse()`, `cb(result)` runs *before* `processXAppendQueue()` is called. Because `classifyAndSubmitCrossAppend`'s callback synchronously invokes `submitCrossAppendForBlock()` → `runBackendCommand("cross_append", ...)`, `mDaemonBusy` returns immediately to `true` before `processXAppendQueue()` checks the queue—guaranteeing strict FIFO serialization of `(Jev Classify → Generate → Validate → Error Check)` per queued prompt.

---

## 4. Component Breakdown

### 4.1 Configuration (`sc-gen-rag/config.py`)

- `JEV_DECISION_MODEL = "~typesafe/jev-latest"`
- `OPENROUTER_DECISIONS_URL = "https://openrouter.ai/api/alpha/decisions"`
- Added fallback pricing and `1,000,000`-token context window bounds in `PRICING_PER_1M_TOKENS` and `CONTEXT_WINDOW_SIZES` for `~typesafe/jev-latest`, `typesafe/jev-1.14`, and `typesafe/jev-1.14-20261014`.

### 4.2 Python Backend (`sc-gen-rag/gui_backend.py`)

- **`_JEV_XAPPEND_INSTRUCTIONS` & `_JEV_XAPPEND_CRITERIA`**: Carefully calibrated bilingual criteria distinguishing:
  - `append`: incremental additions/tweaks/FX/fade-outs on an existing composition,
  - `generate`: open-ended continuous `Ndef` + `Pbindef` soundscapes and static scene descriptions,
  - `compose`: fixed-timeline `Tdef(\masterScore)` compositions, movements, narratives, and chronicles,
  - `design`: playable MIDI `SynthDef` + `MIDIdef` + GUI instruments.
- **`_acquire_jev_http_client` / `_CancellableHttpxClient`**: Reuses a thread-safe keep-alive `httpx.Client` connection pool to avoid per-prompt TCP/TLS handshakes (cutting median classification latency from `0.703 s` to `0.390 s`), while immediately closing the client on daemon cancellation to abort stalled sockets and raise `RequestCancelledError`.
- **`_read_shared_composition_state(active_file, fallback_state)`**: Shared helper used by both `cmd_classify_xappend_mode` and `cmd_cross_append` to wait cleanly on `_composition_state_events` and read the latest `_composition_states` (truncated to 600 chars in Jev's state payload to minimize input tokens).
- **`classify_xappend_mode_with_jev(...)`**:
  - Runs inside `_observability_scope("classify_xappend_mode", active_file=active_file)`.
  - Retries once on transient HTTP 5xx/network errors (respecting cancellation).
  - Validates the returned `choice` against `("append", "compose", "design", "generate")`, falling back to probability `argmax` if `choice` is missing, or `fallback_mode` if empty.
  - Computes full environmental impacts via `llm_engine._compute_ecologits_impacts("openrouter", resolved_model, in_tok, out_tok, elapsed, None)` (`energy_kwh`, `gwp_kg`, `adpe_kg`, `pe_mj`, `wcf_l`, `environmental_estimated_flag`, `eco_source`, `eco_fb`), extracts OpenRouter `cost_details` (`prompt_cost`, `completion_cost`, `is_byok`), injects LangSmith `usage_metadata` + impact metadata, and writes the full `USE CASE: CLASSIFY_XAPPEND_MODE` entry (including `**Environmental Impact:**`, `**Provenance:**`, and `**Cost & Token Usage:**`) via `utils.append_to_session_log(...)`.
- **`cmd_classify_xappend_mode(data)`**: Registered in `COMMANDS` as `"classify_xappend_mode"`. Wraps `classify_xappend_mode_with_jev` with graceful error fallback (`fallback: True`, `jev_error: ...`) so transient network errors during live performance never trigger a blocking modal error dialog and instead fall back to the active UI radio mode.
- **`cmd_cross_append(data)`**: Also supports `"auto_switch": True` directly for Python/CLI callers (attaching `resolved_mode` and `jev_classification` to the response, merging `jev_stats` into `last_stats` via `_merge_stats`, and resolving `per_mode_sys_msgs` or clearing stale mode-specific `sys_msgs` when Jev switches away from the initial mode).

### 4.3 C++ Qt IDE (`editors/sc-ide/widgets/ai_assist_widget.hpp` & `.cpp`)

- **UI Checkbox (`btnRow` in `createCrossAppendTab`)**:
  - `mXAutoSwitchCheck = new QCheckBox(tr("Auto Switch Case"));` placed directly in `btnRow` alongside `Use KB`, `Lean Prompt`, `Auto Fix`, and `Multitrack Rec`.
  - Persisted per-document in session sidecar JSON under `"x_append_auto_switch"`, restored in `restoreSessionFor()`, and reset in `clearSessionFields()`.
- **Queue & Entry Points**:
  - `XAppendJob` gains `bool autoSwitch = false;`, captured at enqueue time from `mXAutoSwitchCheck->isChecked()` across `dictation_final` (voice typing), `onXTestSendClicked` (presets), and `onXAppendClicked` (manual Submit).
  - `onXDictateToggled`, `onXAppendClicked`, and `onXTestSendClicked` verify that `OPENROUTER_API_KEY` is configured (`openrouter:~typesafe/jev-latest`) whenever Auto Switch Case is checked.
  - `processXAppendQueue()` routes dequeued `autoSwitch` jobs through `classifyAndSubmitCrossAppend()`.
- **UI Radio & Console Feedback**:
  - `selectXAppendModeRadio(const QString& mode)` checks `mXAppendRadio`, `mXComposeRadio`, `mXDesignRadio`, or `mXGenerateRadio` immediately after Jev returns its decision.
  - Console (`mXAutoAppendLog`) logs:
    - `[AUTO-SWITCH] [⏱ #N: 0.0s] Classifying prompt with Jev: ...`
    - `[JEV → MODE] conf=XX% (gen:.. des:.. cmp:.. app:.. | 0.XXs | $0.0000XX | 0.000XX kWh / 0.XXXg CO2)` (or `[JEV FALLBACK → MODE]` on transient error)
    - `[SENDING - MODE (· LEAN)] [model] ...` sharing the same continuous live timer badge (`reuseActiveTimer = true`).
  - `handleDaemonResponse` guards `mStatusBtn->setText(tr("Ready"))` with `if (!mDaemonBusy)` so the classification callback's `"Processing Cross-Append..."` status isn't overwritten when `classify_xappend_mode` completes.

---

## 5. Verification & Stress Test Results

### 5.1 C++ IDE Build Verification
Rebuilt the `SuperCollider` IDE target (`cmake --build build --config Release --target SuperCollider`) producing `build/editors/sc-ide/Release/scide.exe` with **0 errors** and **0 warnings** in `ai_assist_widget.cpp/hpp`.

### 5.2 Automated Pytest Suite (`sc-gen-rag/tests/test_xappend_auto_switch.py`)
**24/24 tests passed** (`pytest tests/test_xappend_auto_switch.py -v`), covering:
- Decision parsing, session logging, and probability `argmax` fallback
- Verified `**Environmental Impact:**` block in `use-logs/*.md` and `total_energy`/`total_gwp` updates in `.stats_*.json`
- Persistent keep-alive `httpx.Client` connection reuse across consecutive calls
- Empty prompt and missing `OPENROUTER_API_KEY` guards
- HTTP 503 graceful fallback in `cmd_classify_xappend_mode`
- Immediate socket abort (`RequestCancelledError`) when cancelling a stalled Jev HTTP request
- Daemon `_composition_states` / `_composition_state_events` synchronization across queued prompts
- Parametrized matrix (`4 modes × 2 lean_prompt × 2 use_kb = 16 combinations`) verifying `cmd_cross_append(..., auto_switch=True)` routes through the chosen mode's system messages, Lean Prompt path, and KB RAG path

### 5.3 Live OpenRouter Jev Stress Test (`~typesafe/jev-latest`)
Executed `python tests/test_xappend_auto_switch.py --corpus-n 40 --seed 42 --burst-n 16` against the live OpenRouter Decisions API (see `sc-gen-rag/tests/xappend_auto_switch_output/xappend_auto_switch_stress_report.md` and `.json`):

| Metric | Result |
|---|---|
| **Total Live Jev Calls** | 106 (0 fallbacks / 0 errors) |
| **Labeled Ground-Truth Benchmark (EN + pt-BR)** | **40 / 40 (100.0%)** (`append` 10/10, `compose` 10/10, `design` 10/10, `generate` 10/10) |
| **Multi-Turn Queued Session Simulation** | **6 / 6 (100.0%)** (tracking evolving composition state from `(Empty)` → soundscape → FX/layer tweaks → MIDI synth → timeline score → fade-out) |
| **Presets (`xappend_test_prompts.json`) + Corpus Sample (`n=40`)** | 44 / 44 classified cleanly (`generate`: 26, `compose`: 13, `design`: 1 on corpus) |
| **Concurrent Burst Stress (16 calls, 8 worker threads)** | **0.921 s wall-clock**, **16 / 16 (100.0%) accurate**, 0 fallbacks |
| **Classification Latency (mean / median / p95 / max)** | **0.384 s / 0.390 s / 0.532 s / 0.781 s** (with keep-alive pooling) |
| **Mean Decision Confidence** | **86.4%** |
| **Total API Cost (all 106 calls)** | **\$0.003387** (~\$0.000032 / call) |
| **Total Environmental Impact (EcoLogits heuristic, 106 calls)** | **0.085515 kWh \| 0.042757 kgCO2eq** (~0.000807 kWh / ~0.40 g CO2eq / call) |
