# Audacious (Lean) ZDR-Only Qualitative & Live-Performance Benchmark Report

**Execution Date**: 2026-12-01  
**Target Preset**: `Audacious (Lean)` (`lean_prompt=True`, `use_kb=True`, `max_fix_attempts=2`, 120s timeout guard)  
**Privacy Policy**: **100% Zero Data Retention (ZDR) Enforced** (`OPENROUTER_STRICT_ZDR=True`, `data_collection="deny"`, `zdr=True`, `allow_fallbacks=False`) across both generation and blind evaluation.  
**Benchmark Script**: [`test_xappend_audacious_zdr_benchmark.py`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/test_xappend_audacious_zdr_benchmark.py)  
**Raw Quantitative Output**: [`benchmark_report.md`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/audacious_zdr_20261201/benchmark_report.md)  
**Blind Qualitative Audit**: [`qualitative_eval_report.md`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/multi_provider_benchmark_output/audacious_zdr_20261201/qualitative_eval_report.md) (`anthropic/claude-sonnet-5.5` blind judge, strict ZDR, apples-to-apples with `perf_bench_20261123`)

---

## 1. Methodology & Refined Qualitative Metrics

We evaluated **8 flagship / Better-tier ZDR-verified OpenRouter models** (all verified live against `/api/v1/endpoints/zdr` with `zdr_endpoint_count >= 1`) on the exact 4-mode live-performance literary + stream-of-consciousness prompt schedule (`APPEND`, `COMPOSE`, `DESIGN`, `GENERATE`), using the recently refined lean system prompts (consistent gain staging, DSP hazard guards, top-level `~masterFx` handles) and `sclang.exe` (`3.14.1`) parallel compilation validation.

Qualitative scoring used our refined 2-stage blind evaluation suite ([`evaluate_qualitative_benchmark.py`](file:///c:/Users/Bruno%20Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/tests/evaluate_qualitative_benchmark.py)):
1. **Stage 1 (Per-Round Blind Critique, 1.0–10.0)**: `Variety`, `Technical Depth`, `Compositional Audacity`, `Prompt Coherence`, `Compositional Arcs`, and `Creativity`. Failed/timed-out rounds have RAG fallback templates stripped and receive `0.0` in all-rounds averages (completed-only averages are shown in parentheses).
2. **Stage 2 (Cross-Round Portfolio Audit)**: `Portfolio Variety` score, artistic signature, strengths, and systemic blind spots.
3. **Deterministic DSP & Live-Readiness Telemetry**: Unique synthesis UGens, SuperCollider architectural constructs, mean LOC, gain-staging hygiene (`Limiter.ar` / `LeakDC.ar`), and per-mode live latency.

---

## 2. Unified 8-Model ZDR Leaderboard

| Rank | Model | OpenRouter ID (ZDR EPs) | Price ($/1M In/Out) | 1st-Pass | Mean LLM | Max LLM | 4-Rnd Cost | Qual Overall | Portfolio Var | Unique UGens | Limiter / LeakDC |
|:---:|:---|:---|---:|:---:|:---:|:---:|---:|:---:|:---:|:---:|:---:|
| #1 | **Gemini 4 Carbon** | `google/gemini-4-carbon` (2) | $4.00 / $20.00 | **4/4** | 70.9s | 93.1s | $0.6168 | **6.46** | **5.0** | **33** | 4/4 |
| #2 | **Gemini 4 Neon** | `google/gemini-4-neon` (2) | $3.00 / $15.00 | **4/4** | 45.9s | 62.8s | $0.4216 | **5.64** | 4.5 | 22 | 4/4 |
| #3 | **Kimi K3.1 Pro** | `moonshotai/kimi-k3.1-pro` (**28**) | $0.25 / $8.80 | **4/4** | **25.9s** | **28.9s** | **$0.1480** | **5.38** | 4.5 | 20 | 4/4 |
| #4 | **Claude Opus 5.5** | `anthropic/claude-opus-5.5` (2) | $4.00 / $20.00 | **4/4** | 27.1s | 38.8s | $0.5330 | **5.33** | 4.5 | 25 | 4/4 |
| #5 | **OpenAI GPT-6.1 Sol** | `openai/gpt-6.1-sol` (1) | $2.00 / $10.00 | **4/4** | 40.4s | 58.2s | $0.1944 | **5.27** | 3.5 | 16 | 4/4 |
| #6 | **Claude Sonnet 5.5** | `anthropic/claude-sonnet-5.5` (2) | $2.00 / $10.00 | **4/4** | **24.3s** | 31.0s | $0.2934 | **5.17** | 4.5 | 21 | 4/4 |
| #7 | **Qwen 3.8 2.4T** | `qwen/qwen3.8-2.4t-a95b` (2) | $2.00 / $6.00 | 2/4 | 35.5s | 44.7s | $0.4303 | **3.64** (4.86*) | 3.0 | 13 | 3/3 |
| #8 | **OpenAI GPT-6.2 Sol** | `openai/gpt-6.2-sol` (1) | $2.00 / $10.00 | 1/4† | 70.9s† | 120.0s† | $0.0862 | **2.73** (5.46*) | 3.0 | 16 | 2/2 |

*\*Parentheses show mean qualitative score across completed (non-timed-out) rounds only.*  
*†`openai/gpt-6.2-sol` hit **10 upstream HTTP 429 rate-limit responses** across 4 rounds on its single OpenRouter ZDR endpoint, timing out `APPEND` and `GENERATE` even with 12s/24s/36s/48s backoff.*

---

## 3. Mode-by-Mode Qualitative Score & Live Latency

| Model | `APPEND` (Qual / Latency) | `COMPOSE` (Qual / Latency) | `DESIGN` (Qual / Latency) | `GENERATE` (Qual / Latency) |
|:---|:---:|:---:|:---:|:---:|
| **Gemini 4 Carbon** | **6.33** (37.8s) | **7.20** (93.1s) | **6.25** (69.8s) | **6.08** (83.1s) |
| **Gemini 4 Neon** | 5.67 (27.1s) | **6.83** (50.1s) | 5.17 (62.8s) | **4.92** (43.7s) |
| **Kimi K3.1 Pro** | **5.92** (28.9s) | 5.83 (**21.5s**) | **5.67** (**27.5s**) | 4.08 (25.8s) |
| **Claude Opus 5.5** | **6.08** (**25.3s**) | 5.92 (24.3s) | 4.83 (38.8s) | 4.50 (**19.8s**) |
| **OpenAI GPT-6.1 Sol** | 5.75 (18.5s) | 5.58 (43.4s) | 4.92 (58.2s) | 4.83 (41.5s) |
| **Claude Sonnet 5.5** | 5.50 (**16.4s**) | 5.83 (22.6s) | 4.83 (27.1s) | 4.50 (31.0s) |
| **Qwen 3.8 2.4T** | 4.75 (24.3s) | 5.67 (35.7s) | 0.00 (FAIL) | 4.17 (44.7s) |
| **OpenAI GPT-6.2 Sol** | 0.00 (429 TO) | 5.67 (**20.9s** / 16.8s*) | 5.25 (**22.8s**) | 0.00 (429 TO) |

*\*`GPT-6.2 Sol` passed `COMPOSE` 1st-try in 16.8s on the initial pass and completed `DESIGN` 1st-try in 22.8s on the retry pass.*

---

## 4. Key Findings

### 1. `OpenAI GPT-6.2 Sol` Assessment
- **Raw Speed & Quality Potential**: When requests clear OpenRouter's upstream queue, `GPT-6.2 Sol` is **~2.5× faster than `GPT-6.1 Sol`** (`16.8s–20.9s` on `COMPOSE`, `22.8s` on `DESIGN` vs. `43.4s` / `58.2s`) and scored higher on those two completed modes (**5.46** completed mean: `COMPOSE` 5.67, `DESIGN` 5.25 vs. `GPT-6.1 Sol`'s 5.58 / 4.92).
- **Live-Performance Dealbreaker (Currently)**: On OpenRouter ZDR, `openai/gpt-6.2-sol` currently routes through **1 single ZDR endpoint** that is aggressively rate-limited (10 HTTP 429s across 4 rounds). It is **unsafe for live performance** under strict ZDR until OpenRouter expands ZDR capacity or unless paired with a dedicated OpenAI BYOK key.
- **Timbral Limitation**: Even on completed rounds, `GPT-6.2 Sol` remained tied to OpenAI's narrow ~16-UGen palette (mostly filtered noise + `SinOsc` + basic `Compander`), trailing `Gemini 4 Carbon`, `Gemini 4 Neon`, `Kimi K3.1 Pro`, and `Claude Opus 5.5` in UGen diversity.

### 2. Impact of Refined Lean Prompts & Validator Hardening
- **100% 1st-Pass Compilation**: All 6 non-rate-limited top ZDR models (`Gemini 4 Carbon`, `Gemini 4 Neon`, `Kimi K3.1 Pro`, `Claude Opus 5.5`, `GPT-6.1 Sol`, `Claude Sonnet 5.5`) achieved **4/4 (100%) 1st-pass `sclang` compilation** with **0 auto-fixes** and **4/4 `Limiter.ar` + `LeakDC.ar`** compliance.
- **`Gemini 4 Carbon`** improved from 2/4 1st-pass (6.27 qual) on Nov 23 to **4/4 1st-pass (6.46 qual, 33 unique UGens)**!

### 3. Breakout ZDR Performers
- **`Kimi K3.1 Pro` (`moonshotai/kimi-k3.1-pro`)**: Massive surprise — **28 ZDR endpoints**, **4/4 1st-pass**, **25.9s mean latency (max 28.9s)**, **$0.1480 / 4 rounds** (cheapest of all 8!), and **#2 overall in `DESIGN` (5.67 in 27.5s)**, beating `GPT-6.1 Sol`, `GPT-6.2 Sol`, `Gemini 4 Neon`, `Opus 5.5`, and `Sonnet 5.5`. Only weak in `GENERATE` (4.08).
- **`Gemini 4 Neon` (`google/gemini-4-neon`)**: Strong middle ground between Carbon and fast models — **#2 overall (5.64)**, **#2 in `COMPOSE` (6.83 in 50.1s)**, **#2 in `GENERATE` (4.92 in 43.7s)**, cutting ~25s off Carbon's mean latency.
- **`Claude Opus 5.5` (`anthropic/claude-opus-5.5`)**: **#2 in `APPEND` (6.08 in 25.3s)** and **#3 in `COMPOSE` (5.92 in 24.3s)** with **25 unique UGens** (#2 diversity overall).

---

## 5. Recommended `Audacious (Lean)` ZDR Preset Configurations

### Option A — Live-Calibrated `Audacious (Lean)` (Recommended for Stage)
Balances peak ZDR artistic quality with bounded live-performance latency (~25–45s, zero 90s stalls, high ZDR endpoint resilience):

| Mode | Recommended ZDR Model | Qual Score | Live Latency | Why |
|:---|:---|:---:|:---:|:---|
| **`APPEND`** | `anthropic/claude-opus-5.5` | **6.08** | **25.3s** | Fastest 6.0+ `APPEND` score; 25-UGen diversity; 2 ZDR EPs |
| **`COMPOSE`** | `google/gemini-4-neon` | **6.83** | 50.1s | Huge +1.25 qual jump over `GPT-6.1 Sol` (5.58) with ~43s less wait than Carbon |
| **`DESIGN`** | `moonshotai/kimi-k3.1-pro` | **5.67** | **27.5s** | #2 `DESIGN` overall, 2× faster than `GPT-6.1 Sol` (58.2s), 28 ZDR EPs, $0.044/prompt |
| **`GENERATE`** | `google/gemini-4-neon` *(or `openai/gpt-6.1-sol`)* | **4.92** *(4.83)* | 43.7s *(41.5s)* | Beats `Claude Sonnet 5.5` (4.50) while staying well under Carbon's 83.1s |

- **Projected Active-25 Weighted Qual**: **~5.85** (up from **~5.33** for the current `GPT-6.1 Sol` + `Sonnet 5.5` Audacious Lean mix on this same run) at **~34.8s** average latency.

### Option B — Studio / Max-Audacity `Audacious (Lean)` (No Latency Cap)
If 60–95s waits are acceptable (studio composition / non-real-time rehearsal):
- **`APPEND` / `COMPOSE` / `DESIGN` / `GENERATE`**: `google/gemini-4-carbon` (**6.46** overall, **33 UGens**, 4/4 1st-pass, ~71s mean wait).
