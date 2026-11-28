# X-Append Live Performance Model Benchmark, 20-Minute Budget Projections & Preset Guide

**Generated**: 2026-11-23  
**Benchmark Output**: [`perf_bench_20261123`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/perf_bench_20261123/benchmark_report.md)  
**Blind Qualitative Audit**: [`qualitative_eval_report.md`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/perf_bench_20261123/qualitative_eval_report.md) (`anthropic/claude-sonnet-5.5` judge)  
**Balanced Preset Stress Test**: [`stress_test_report.json`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/balanced_stress_20261123/stress_test_report.json)  

---

## 1. Benchmark Scope & Methodology

We evaluated **14 OpenRouter models** (2 per core provider: Google, Anthropic, OpenAI, DeepSeek + 6 OpenRouter challengers discovered via live OpenRouter catalog pricing & coding leaderboards) across all four X-Append use cases (`APPEND`, `COMPOSE`, `DESIGN`, `GENERATE`) with `use_kb=True`, `lean_prompt=True`, `max_fix_attempts=2`, a 120s timeout guard, and real `sclang.exe` (`3.14.1`) compilation validation.

To keep qualitative scoring honest, RAG fallback templates on failed or timed-out rounds were stripped in [`benchmark_report_for_judge.json`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/perf_bench_20261123/benchmark_report_for_judge.json) so the blind judge scored only actual LLM output (`0.0` on API timeouts).

### Performance Prompt Schedule (Literary Books + Improvisatory Gestures + Stream of Consciousness)
1. **`APPEND`**: Machado de Assis (*Memórias Póstumas de Brás Cubas — Delírio*) + live stream-of-consciousness gesture (ice scraping, metallic shattering, harmonic breath dissolution).
2. **`COMPOSE`**: Aluísio Azevedo (*O Cortiço*) transitioning into Pedro Kilkerry (*Horas Ígneas*) — dramatic 3-act timeline arc (water tanks -> quarry dynamite & steel hammers -> nocturnal bronze harbor bells).
3. **`DESIGN`**: Euclides da Cunha (*Os Sertões*) + tactile MIDI/GUI performance gesture (brittle plucked string, heat-mirage shimmer on modulation/aftertouch, dry thunderclap).
4. **`GENERATE`**: Cruz e Sousa (*Antífona*) + continuous stream-of-consciousness autonomous soundscape (crystalline vapors, subterranean resonance, stochastic micro-voices).

---

## 2. Unified 14-Model Quantitative & Qualitative Leaderboard

| Rank | Model | Provider / Tier | OpenRouter ID | Live Price ($/1M In/Out) | 1st-Pass | LLM + Auto-Fix | Mean LLM Time | Qual Overall | Audacity | Tech Depth | Variety | Unique UGens | 4-Rnd Cost |
|:---:|:---|:---|:---|---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|---:|
| #1 | **Gemini 4 Carbon** | Google (`Better`) | `google/gemini-4-carbon` | $2.00 / $10.00 | 2/4 | **4/4** | 70.1s | **6.27** | **5.88** | 5.38 | **6.88** | **28** | $0.40731 |
| #2 | **OpenAI GPT-6.1 Sol** | OpenAI (`Better`) | `openai/gpt-6.1-sol` | $2.00 / $10.00 | 3/4 | **4/4** | 34.5s | **5.83** | 5.25 | **5.50** | 5.62 | 17 | $0.21517 |
| #3 | **Qwen 4 Max** | Challenger (`Better`) | `qwen/qwen4-max` | $1.425 / $4.275 | 3/4 | **4/4** | 70.7s | **5.69** | 4.88 | 5.25 | 5.75 | 18 | $0.24653 |
| #4 | **Gemini 3.8 Flash** | Google (`Fast`) | `google/gemini-3.8-flash` | $0.75 / $3.75 | **4/4** | **4/4** | 29.2s | **5.17** | 4.62 | 4.62 | 5.75 | 19 | $0.08406 |
| #5 | **Claude Sonnet 5.5** | Anthropic (`Better`) | `anthropic/claude-sonnet-5.5` | $2.00 / $10.00 | **4/4** | **4/4** | **17.0s** | 5.00 | 4.38 | 4.62 | 5.25 | 19 | $0.23026 |
| #6 | **GLM-5.3 Flash** | Challenger (`Fast`) | `z-ai/glm-5.3-flash` | $0.04 / $0.074 | 2/4 | 3/4 | **15.3s** | 5.00 | 4.50 | 4.25 | 5.25 | 21 | **$0.01149** |
| #7 | **Claude Haiku 5.5** | Anthropic (`Fast`) | `anthropic/claude-haiku-5.5` | $0.10 / $0.50 | **4/4** | **4/4** | 41.6s | 4.65 | 3.75 | 4.75 | 4.88 | 17 | $0.02640 |
| #8 | **OpenAI GPT-6 Luna** | OpenAI (`Fast`) | `openai/gpt-6-luna` | $0.10 / $0.50 | 3/4 | 3/4 | 18.0s | 4.21 | 3.50 | 4.12 | 4.25 | 14 | $0.01562 |
| #9 | **MiniMax M3.1 Flash** | Challenger (`Fast`) | `minimax/minimax-m3.1-flash` | $0.135 / $0.54 | 2/4 | 2/4 | 40.1s | 3.75 (5.00*) | 3.12 | 3.25 | 3.75 | 12 | $0.01673 |
| #10 | **Kimi K2.7 Code** | Challenger (`Better`) | `moonshotai/kimi-k2.7-code` | $0.60 / $3.00 | 2/4 | 2/4 | 77.8s | 2.77 (5.54*) | 2.38 | 2.50 | 2.75 | 14 | $0.05245 |
| #11 | **DeepSeek V4 Pro** | DeepSeek (`Better`) | `deepseek/deepseek-v4-pro` | $0.90 / $1.50 | 2/4 | 2/4 | 117.7s | 2.44 (4.88*) | 2.12 | 2.38 | 2.38 | 12 | $0.07367 |
| #12 | **DeepSeek V4.1 Flash** | DeepSeek (`Fast`) | `deepseek/deepseek-v4.1-flash` | $0.05 / $0.199 | 2/4 | 2/4 | 72.7s | 2.29 (4.58*) | 2.00 | 2.00 | 2.62 | 11 | $0.01345 |
| #13 | **Qwen 3.8 Flash** | Challenger (`Fast`) | `qwen/qwen3.8-flash` | $0.15 / $0.47 | 0/4 | 0/4 | 120.0s (TO) | 0.00 | 0.00 | 0.00 | 0.00 | 0 | $0.00000 |
| #14 | **Mistral Large 4.0** | Challenger (`Better`) | `mistralai/mistral-large-4-0` | $0.70 / $2.10 | 0/4 | 0/4 | 120.0s (TO) | 0.00 | 0.00 | 0.00 | 0.00 | 0 | $0.00000 |

*\*Parentheses show mean score across non-timed-out rounds only.*

---

## 3. Mode-by-Mode Breakdown & Synthesis Highlights

### `APPEND` (Live Mutation & Stream-of-Consciousness Gestures)
- **Better Winner**: `openai/gpt-6.1-sol` (**6.50** qual, **17.9s**, 1st-PASS, `$0.03497`) — accelerating `Pbindef` durations morphing ice scrapes (`Dust` + `Ringz`) into harmonic breath. Close #2: `google/gemini-4-carbon` (**6.42**, 55.1s, 28 UGens portfolio, `DynKlank` inharmonic ice blades, Audacity **6.5**).
- **Fast Challenger Winner**: **`z-ai/glm-5.3-flash`** (**5.67** qual, **11.1s**, 1st-PASS, **`$0.00174`**) — bitcrushed sample-and-hold hoof transients with comb mirror accelerating via `Pbindef`; outperformed `Gemini 3.8 Flash` (`4.83`), `GPT-6 Luna` (`4.83`), and `Claude Haiku 5.5` (`4.50`) at ~1/8 the price of Flash!
- **Ultra-Fast Speed Option**: `minimax/minimax-m3.1-flash` completed `APPEND` in **3.5s** (`$0.00211`, 1st-PASS, qual `4.17`).

### `COMPOSE` (Multi-Section Literary Narrative Arcs)
- **Better Winner**: `google/gemini-4-carbon` (**6.92** qual, 80.1s, 1st-PASS, `$0.06976`) — single-`SynthDef` morphing from laundry-slap water bursts into steel-on-granite `DynKlank` strikes, `SinOscFB` harbor drones, and `Crackle` textures (`Variety 7.0`, `Arcs 7.5`, `Coherence 8.0`).
- **Fast Winner**: `google/gemini-3.8-flash` (**5.92** qual, **20.7s**, 1st-PASS, `$0.01950`) — placed **#2 overall in `COMPOSE`**, ahead of `GPT-6.1 Sol` (`5.75`), `Qwen 4 Max` (`5.67`), and `Claude Sonnet 5.5` (`4.83`), using inharmonic `DynKlank` bronze bells & steel-hammer sections.
- **Budget Challenger**: `z-ai/glm-5.3-flash` (**5.33** qual, **15.3s**, 1st-PASS, **`$0.00091`**) — escalating polyrhythmic `Pbindef` timeline + bronze bell epilogue under a tenth of a cent.

### `DESIGN` (Playable MIDI + Paginated GUI Synthesizer)
- **Better Winner (Reliability + Quality)**: `openai/gpt-6.1-sol` (**6.00** qual, **55.2s**, **1st-PASS**, `$0.06791`) — `Pluck` brittle string with `HPZ1`/`BPF`/`tanh` rasp, FM heat-shimmer mirage, and layered noise thunder. (`Gemini 4 Carbon` scored `6.17` but took `113.4s` + `102.5s` auto-fix = `$0.20494`.)
- **Fast Reliable Options**: `google/gemini-3.8-flash` (**4.75** qual, 68.0s, 1st-PASS, `$0.03582`) and `anthropic/claude-haiku-5.5` (**4.50** qual, 95.6s, 1st-PASS, `$0.01337`). `anthropic/claude-sonnet-5.5` was fastest (`23.0s`, 1st-PASS, `$0.07186`, qual `4.00`).
- **Pitfall Note**: `GLM-5.3 Flash`, `GPT-6 Luna`, `MiniMax M3.1 Flash`, `Kimi K2.7 Code`, and both `DeepSeek` models either failed compilation or hit the 120s timeout in `DESIGN` — confirming `DESIGN` should be routed to `GPT-6.1 Sol`, `Sonnet 5.5`, `Gemini 3.8 Flash`, or `Haiku 5.5`.

### `GENERATE` (Autonomous Evolving Soundscapes)
- **Better Winner**: `google/gemini-4-carbon` (**5.58** qual, 31.6s + 25.1s fix, `$0.08207`) — detuned `DynKlank` chime pairs, `Pluck` resonance, and `SinOscFB`/formant mist. (`Claude Sonnet 5.5` scored `5.42` 1st-PASS in `15.6s`; `Qwen 4 Max` scored `5.25` 1st-PASS in `34.1s`.)
- **Fast Challenger Winner**: **`minimax/minimax-m3.1-flash`** (**5.42** qual, **7.8s**, **1st-PASS**, **`$0.00273`**) — tied #2 overall in `GENERATE` (`Audacity 4.5`, `Tech Depth 5.0`, `Variety 5.5`), delivering sub-8-second lush evolving textures at a quarter of a cent!

---

## 4. Recommended Per-Mode Fast & Better Winners & Installed UI Presets

| Mode | Recommended `Fast` Slot | Recommended `Better` Slot |
|:---|:---|:---|
| **`APPEND`** | `z-ai/glm-5.3-flash` *(or `minimax/minimax-m3.1-flash` for 3.5s speed)* | `openai/gpt-6.1-sol` |
| **`COMPOSE`** | `google/gemini-3.8-flash` *(or `z-ai/glm-5.3-flash` for $0.0009 budget)* | `google/gemini-4-carbon` |
| **`DESIGN`** | `google/gemini-3.8-flash` *(or `anthropic/claude-haiku-5.5` for budget)* | `openai/gpt-6.1-sol` *(or `anthropic/claude-sonnet-5.5` for 23s speed)* |
| **`GENERATE`** | `minimax/minimax-m3.1-flash` | `google/gemini-4-carbon` |

### Four Built-In UI Presets (Installed in `sc-gen-rag/openrouter_slots.json` & `AiAssistWidget`)
1. **`Budget`** — Ultra-low-cost reliable rehearsal & long-set preset:
   - `Append` [Fast]: `z-ai/glm-5.3-flash` | `Compose` [Fast]: `z-ai/glm-5.3-flash` | `Design` [Fast]: `anthropic/claude-haiku-5.5` | `Generate` [Fast]: `minimax/minimax-m3.1-flash`
2. **`Balanced`** *(Default Active)* — Best quality & musical audacity per dollar:
   - `Append` [Fast]: `z-ai/glm-5.3-flash` | `Compose` [Fast]: `google/gemini-3.8-flash` | `Design` [Better]: `openai/gpt-6.1-sol` | `Generate` [Fast]: `minimax/minimax-m3.1-flash`
3. **`Audacious`** — Peak electroacoustic ambition, physical modeling & UGen variety:
   - `Append` [Better]: `openai/gpt-6.1-sol` | `Compose` [Better]: `google/gemini-4-carbon` | `Design` [Better]: `openai/gpt-6.1-sol` | `Generate` [Better]: `google/gemini-4-carbon`
4. **`Speed / Live`** — Minimum latency for rapid improvisatory gestures (~10s/prompt):
   - `Append` [Fast]: `minimax/minimax-m3.1-flash` | `Compose` [Fast]: `z-ai/glm-5.3-flash` | `Design` [Better]: `anthropic/claude-sonnet-5.5` | `Generate` [Fast]: `minimax/minimax-m3.1-flash`

---

## 5. 20-Minute Live Performance Budget Projections

Projections use empirical per-mode token/fix costs from the benchmark plus `~$0.00007`/prompt for Jev Auto-Switch (`~typesafe/jev-latest` at `$0.042/1M` input tokens), across three 20-minute pacing densities:
- **Relaxed (15 prompts)**: `6 APPEND, 4 GENERATE, 3 COMPOSE, 2 DESIGN`
- **Active (25 prompts)**: `10 APPEND, 6 GENERATE, 5 COMPOSE, 4 DESIGN`
- **Intense (40 prompts)**: `18 APPEND, 10 GENERATE, 8 COMPOSE, 4 DESIGN`

| Preset | Weighted Qual (Active 25) | Avg LLM Wait / Prompt | Relaxed (15) Cost (+15% buf) | Active (25) Cost (+15% buf) | Intense (40) Cost (+15% buf) | Total AI Wait (Active 25) |
|:---|:---:|:---:|---:|---:|---:|:---:|
| **`Budget`** | 5.35 | 24.7s | \$0.052 (\$0.060) | **\$0.094 (\$0.108)** | \$0.122 (\$0.141) | 10.3 min |
| **`Balanced`** | **5.71** | 19.3s | \$0.217 (\$0.249) | **\$0.405 (\$0.465)** | \$0.489 (\$0.562) | 8.0 min |
| **`Audacious`** | **6.28** | 39.6s | \$0.884 (\$1.017) | **\$1.464 (\$1.684)** | \$2.283 (\$2.625) | 16.5 min |
| **`Speed / Live`** | 4.67 | **10.0s** | \$0.171 (\$0.197) | **\$0.331 (\$0.381)** | \$0.363 (\$0.417) | **4.2 min** |

### Single-Model Baseline Comparison (Active 25 Prompts)
- `OpenAI GPT-6.1 Sol` only: **\$1.249** (12.6m wait, Weighted Qual 5.93) — **`Balanced` achieves 96% of Sol's quality (5.71 vs 5.93) at 1/3 the cost (\$0.405 vs \$1.249)**!
- `Gemini 4 Carbon` only: **\$2.166** (26.6m wait — exceeds 20-minute performance window!)
- `Claude Sonnet 5.5` only: **\$1.364** (6.5m wait, Weighted Qual 5.21)
- `Gemini 3.8 Flash` only: **\$0.466** (10.1m wait, Weighted Qual 5.12)

---

## 6. Simulated 12-Round `Balanced` Preset Stress Test Verification

Verified with [`test_xappend_presets_and_perf_stress.py`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/test_xappend_presets_and_perf_stress.py) (`--stress --preset Balanced`) across 12 interleaved rounds (`3 APPEND, 3 COMPOSE, 3 DESIGN, 3 GENERATE`) mixing literary excerpts, stream of consciousness, and repeated `DESIGN` cleanup:
- **1st-Pass Compilation**: **11/12 (91.7%)**
- **LLM + Auto-Fix Compilation**: **12/12 (100.0%)** (`R04 COMPOSE` auto-fixed on attempt #1; **0 fallbacks**)
- **Mean LLM Latency**: **24.0s** (`3.3s`–`50.8s` Generate, `5.6s`–`35.7s` Append, `16.5s`–`21.7s` Compose, `38.5s`–`45.9s` Design)
- **Actual 12-Round Cost**: **\$0.2927** (reflecting 3 `DESIGN` calls = 25% of rounds; scaled to Active 25-prompt ratio `10/6/5/4`, empirical average is **\$0.4402**, matching the **\$0.405–\$0.465** projection).

---

## 7. Using Presets in the SuperCollider IDE UI

In the **X-Append** tab of the AI Assist docklet ([`ai_assist_widget.cpp`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/editors/sc-ide/widgets/ai_assist_widget.cpp)):
- **Quick-Switch Dropdown (`Preset:`)**: Directly above the 4 mode columns (`Append | Compose | Design | Generate`). Selecting any preset updates all 4 modes' `Fast`/`Better` OpenRouter models and active slots in one click, logs the switch in the X-Append log, and persists immediately to [`openrouter_slots.json`](file:///C:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/openrouter_slots.json) (and per-document `.ai-session.json`).
- **`New...`**: Opens `XAppendPresetDialog`, pre-filled with the current 4-mode UI state (`Capture Current Modes`), allowing you to name and save a custom preset with per-mode OpenRouter browsing.
- **`Edit...`**: Modifies the selected preset's name, description, active slot (`Fast` / `Better` / `Global`), and Fast/Better OpenRouter models for all 4 modes (also offers **Restore Built-in Presets**).
- **`Del`**: Deletes the selected preset after confirmation.
- **Live Tweaking**: Clicking any individual mode's `Fast`/`Better` toggle or `...` button during a show switches the dropdown to `Custom (unsaved)` until you either select a preset again or click `New...` to save it.
