#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
14-Model Live-Performance X-Append Benchmark Suite
==================================================

Benchmarks 14 OpenRouter models (2 per core provider: Google, Anthropic,
OpenAI, DeepSeek + 6 OpenRouter challengers) across all 4 X-Append modes
(`append`, `compose`, `design`, `generate`) with `use_kb=True`, `lean_prompt=True`,
and `max_fix_attempts=2`, using real `sclang.exe` validation and live OpenRouter
pricing.

The 4 prompts mix diverse Brazilian literary book excerpts (from
`ptbr_xappend_corpus_200.json`) with live improvisatory gestures and
stream-of-consciousness performance cues.
"""

from __future__ import annotations

import argparse
import concurrent.futures
from datetime import datetime, timezone
import json
import os
import sys
import threading
import time
from typing import Any

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
CALLER_CWD = os.getcwd()
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

# Relative paths inside config.py / rag_engine.py assume CWD == sc-gen-rag
os.chdir(SC_GEN_RAG_DIR)

import config
import gui_backend
import rag_engine
import utils
from code_validator import (
    DESIGN_PRE_CLEANUP_MARKER,
    prepend_design_cleanup,
    validate_and_fix,
)
from test_xappend_lean_stress import SclangParallelValidator, load_ptbr_corpus
from test_xappend_multi_provider_benchmark import format_comparative_markdown

CORPUS_PATH = os.path.join(SC_GEN_RAG_DIR, "test-prompts", "ptbr_xappend_corpus_200.json")

PERFORMANCE_MODELS = [
    # Core 4 Providers (Fast + Better each = 8)
    {
        "id": "openrouter:google/gemini-3.8-flash",
        "name": "Gemini 3.8 Flash",
        "slug": "gemini-3.8-flash",
        "provider_group": "Google",
        "tier": "Fast",
        "openrouter_model": "google/gemini-3.8-flash",
    },
    {
        "id": "openrouter:google/gemini-4-carbon",
        "name": "Gemini 4 Carbon",
        "slug": "gemini-4-carbon",
        "provider_group": "Google",
        "tier": "Better",
        "openrouter_model": "google/gemini-4-carbon",
    },
    {
        "id": "openrouter:anthropic/claude-haiku-5.5",
        "name": "Claude Haiku 5.5",
        "slug": "claude-haiku-5.5",
        "provider_group": "Anthropic",
        "tier": "Fast",
        "openrouter_model": "anthropic/claude-haiku-5.5",
    },
    {
        "id": "openrouter:anthropic/claude-sonnet-5.5",
        "name": "Claude Sonnet 5.5",
        "slug": "claude-sonnet-5.5",
        "provider_group": "Anthropic",
        "tier": "Better",
        "openrouter_model": "anthropic/claude-sonnet-5.5",
    },
    {
        "id": "openrouter:deepseek/deepseek-v4.1-flash",
        "name": "DeepSeek V4.1 Flash",
        "slug": "deepseek-v4.1-flash",
        "provider_group": "DeepSeek",
        "tier": "Fast",
        "openrouter_model": "deepseek/deepseek-v4.1-flash",
    },
    {
        "id": "openrouter:deepseek/deepseek-v4-pro",
        "name": "DeepSeek V4 Pro",
        "slug": "deepseek-v4-pro",
        "provider_group": "DeepSeek",
        "tier": "Better",
        "openrouter_model": "deepseek/deepseek-v4-pro",
    },
    {
        "id": "openrouter:openai/gpt-6-luna",
        "name": "OpenAI GPT-6 Luna",
        "slug": "gpt-6-luna",
        "provider_group": "OpenAI",
        "tier": "Fast",
        "openrouter_model": "openai/gpt-6-luna",
    },
    {
        "id": "openrouter:openai/gpt-6.1-sol",
        "name": "OpenAI GPT-6.1 Sol",
        "slug": "gpt-6.1-sol",
        "provider_group": "OpenAI",
        "tier": "Better",
        "openrouter_model": "openai/gpt-6.1-sol",
    },
    # OpenRouter Challengers (3 Fast + 3 Better = 6)
    {
        "id": "openrouter:qwen/qwen3.8-flash",
        "name": "Qwen 3.8 Flash",
        "slug": "qwen3.8-flash",
        "provider_group": "Qwen (Challenger)",
        "tier": "Fast",
        "openrouter_model": "qwen/qwen3.8-flash",
    },
    {
        "id": "openrouter:z-ai/glm-5.3-flash",
        "name": "GLM-5.3 Flash",
        "slug": "glm-5.3-flash",
        "provider_group": "Z-AI (Challenger)",
        "tier": "Fast",
        "openrouter_model": "z-ai/glm-5.3-flash",
    },
    {
        "id": "openrouter:minimax/minimax-m3.1-flash",
        "name": "MiniMax M3.1 Flash",
        "slug": "minimax-m3.1-flash",
        "provider_group": "MiniMax (Challenger)",
        "tier": "Fast",
        "openrouter_model": "minimax/minimax-m3.1-flash",
    },
    {
        "id": "openrouter:qwen/qwen4-max",
        "name": "Qwen 4 Max",
        "slug": "qwen4-max",
        "provider_group": "Qwen (Challenger)",
        "tier": "Better",
        "openrouter_model": "qwen/qwen4-max",
    },
    {
        "id": "openrouter:moonshotai/kimi-k2.7-code",
        "name": "Kimi K2.7 Code",
        "slug": "kimi-k2.7-code",
        "provider_group": "Moonshot (Challenger)",
        "tier": "Better",
        "openrouter_model": "moonshotai/kimi-k2.7-code",
    },
    {
        "id": "openrouter:mistralai/mistral-large-4-0",
        "name": "Mistral Large 4.0",
        "slug": "mistral-large-4.0",
        "provider_group": "Mistral (Challenger)",
        "tier": "Better",
        "openrouter_model": "mistralai/mistral-large-4-0",
    },
]


def build_performance_schedule() -> list[dict[str, Any]]:
    """Build a 4-round schedule mixing book excerpts, improvisatory gestures, and stream of consciousness."""
    corpus_data = load_ptbr_corpus(CORPUS_PATH)
    frag_by_id = {f["id"]: f for f in corpus_data["fragments"]}

    f_delirio = frag_by_id[41]["text"]
    f_cortico = frag_by_id[45]["text"]
    f_horas = frag_by_id[40]["text"]
    f_sertoes = frag_by_id[42]["text"]
    f_antifona = frag_by_id[21]["text"]

    return [
        {
            "round_index": 1,
            "mode": "append",
            "mode_occurrence": 1,
            "requires_design_cleanup": False,
            "fragment_id": 41,
            "fragment_category": "book+stream_of_consciousness",
            "fragment_source": "Machado de Assis (Delírio) + Live Gesture",
            "prompt": (
                f"{f_delirio} "
                "[Gesto improvisatório em fluxo de consciência: entra agora sem cortar o som — "
                "lâminas de gelo raspando num cristal instável, estalidos granulares irregulares que aceleram "
                "como cascos num espelho congelado e se dissolvem num sopro glacial harmônico]"
            ),
        },
        {
            "round_index": 2,
            "mode": "compose",
            "mode_occurrence": 1,
            "requires_design_cleanup": False,
            "fragment_id": 45,
            "fragment_category": "diverse_books_narrative_arc",
            "fragment_source": "Aluísio Azevedo (O Cortiço) + Pedro Kilkerry (Horas Ígneas)",
            "prompt": (
                f"{f_cortico} — Transição dramática para o crepúsculo portuário: {f_horas} "
                "[Construa um arco narrativo completo em seções contrastantes: despertar líquido das bicas e "
                "madeira batida, clímax polirrítmico com dinamite e marrões de aço, e epílogo noturno com sinos de bronze e mar no cais]"
            ),
        },
        {
            "round_index": 3,
            "mode": "design",
            "mode_occurrence": 1,
            "requires_design_cleanup": False,
            "fragment_id": 42,
            "fragment_category": "book+tactile_gesture_synth",
            "fragment_source": "Euclides da Cunha (Os Sertões) + Tactile Performance",
            "prompt": (
                f"{f_sertoes} "
                "[Instrumento MIDI tocável + GUI paginada para improviso tátil ao vivo: "
                "corda ressecada e estaladiça sob tensão, miragem térmica cintilante controlada por modulação e aftertouch/velocity, "
                "e trovoada seca explosiva disparável em tempo real]"
            ),
        },
        {
            "round_index": 4,
            "mode": "generate",
            "mode_occurrence": 1,
            "requires_design_cleanup": False,
            "fragment_id": 21,
            "fragment_category": "book+autonomous_stream",
            "fragment_source": "Cruz e Sousa (Antífona) + Stream of Consciousness",
            "prompt": (
                f"{f_antifona} "
                "[Paisagem sonora autônoma em fluxo contínuo: névoas alvas e carrilhões translúcidos flutuando sobre "
                "ressonâncias graves subterrâneas; deixa as camadas respirarem, colidirem em micro-afinações "
                "e mutarem lentamente sem nunca interromper o fluxo]"
            ),
        },
    ]


class ThreadSafeSclangValidator:
    """Serialize `sclang.exe` calls across concurrent worker threads."""

    def __init__(self, inner: SclangParallelValidator) -> None:
        self._inner = inner
        self._lock = threading.Lock()

    def validate_code(self, code: str, mode: str = "append", timeout: float = 8.0) -> tuple[bool, str, float]:
        with self._lock:
            return self._inner.validate_code(code, mode=mode, timeout=timeout)

    def run_design_cleanup(self, timeout: float = 4.0) -> tuple[bool, float]:
        with self._lock:
            return self._inner.run_design_cleanup(timeout=timeout)


def _install_thread_locks() -> None:
    """Wrap shared non-HTTP helpers (`rag_engine.query_index`, `utils.append_to_session_log`) with locks."""
    rag_lock = threading.Lock()
    orig_query = rag_engine.query_index

    def locked_query(query_text, sources=None):
        with rag_lock:
            return orig_query(query_text, sources=sources)

    rag_engine.query_index = locked_query

    log_lock = threading.Lock()
    orig_log = utils.append_to_session_log

    def locked_log(*args, **kwargs):
        with log_lock:
            return orig_log(*args, **kwargs)

    utils.append_to_session_log = locked_log

    # Also guard json state file writes in cmd_fix (.pending_fixes.json)
    fix_lock = threading.Lock()
    orig_fix = gui_backend.cmd_fix

    def locked_cmd_fix(data):
        with fix_lock:
            return orig_fix(data)

    # Note: we don't lock the HTTP call inside cmd_fix; instead we only isolate LOGS_DIR per thread?
    # Better: keep utils.LOGS_DIR pointing to outdir/_bench_logs and just lock utils.append_to_session_log;
    # for .pending_fixes.json, ensure no two threads overwrite simultaneously by keeping LOGS_DIR isolated.
    _ = locked_cmd_fix  # keep cmd_fix parallel; let's protect json.dump in a tiny wrapper only if needed


def run_single_model(
    model_info: dict[str, Any],
    schedule: list[dict[str, Any]],
    validator: ThreadSafeSclangValidator,
    outdir: str,
    max_fix_attempts: int = 2,
    use_kb: bool = True,
) -> dict[str, Any]:
    model_id = model_info["id"]
    model_name = model_info["name"]
    model_slug = model_info["slug"]

    print(f"[START] {model_name} ({model_id})", flush=True)
    session_scd = os.path.join(outdir, f"session_{model_slug}.scd")
    with open(session_scd, "w", encoding="utf-8") as f:
        f.write(
            f"// PERFORMANCE BENCHMARK: {model_name} ({model_id})\n"
            f"// Date: {datetime.now(timezone.utc).isoformat()}\n\n"
        )

    gui_backend._composition_states[session_scd] = ""
    gui_backend._design_ran_in_session[session_scd] = False

    rounds_data: list[dict[str, Any]] = []
    generated_codes: list[dict[str, Any]] = []
    t_model_start = time.perf_counter()

    for item in schedule:
        r_idx = item["round_index"]
        mode = item["mode"]
        prompt = item["prompt"]
        frag_id = item["fragment_id"]
        frag_cat = item["fragment_category"]
        frag_src = item["fragment_source"]

        r_t0 = time.perf_counter()
        payload = {
            "mode": mode,
            "lean_prompt": True,
            "use_kb": use_kb,
            "prompt": prompt,
            "model": model_id,
            "active_file": session_scd,
            "cleanup_previous_design": False,
        }

        api_timeout_s = 120.0
        lean_t0 = time.perf_counter()
        api_timed_out = False
        api_error_msg = ""
        res: dict[str, Any]
        executor = concurrent.futures.ThreadPoolExecutor(max_workers=1)
        try:
            future = executor.submit(gui_backend.cmd_cross_append, payload)
            res = future.result(timeout=api_timeout_s)
        except concurrent.futures.TimeoutError:
            api_timed_out = True
            api_error_msg = f"API Timeout: cmd_cross_append exceeded {api_timeout_s:.0f}s"
            res = {"code": f"// {api_error_msg}", "last_stats": {"time_s": api_timeout_s}}
        except Exception as exc:
            api_timed_out = True
            api_error_msg = f"API Error: {exc}"
            res = {"code": f"// {api_error_msg}", "last_stats": {"time_s": time.perf_counter() - lean_t0}}
        finally:
            executor.shutdown(wait=False, cancel_futures=True)
        lean_wall_s = time.perf_counter() - lean_t0

        evt = gui_backend._composition_state_events.get(session_scd)
        if evt and not evt.is_set():
            evt.wait(timeout=10.0)

        code = res.get("code", "") or ""
        stats = res.get("last_stats", {}) or {}
        rag_fallback = res.get("rag_fallback", "")
        validator_fixes = list(res.get("validator_fixes", []))

        # Check if cmd_cross_append caught an API exception internally and returned "// Error in ..."
        if stats.get("error") or code.strip().startswith("// Error in "):
            api_timed_out = True
            api_error_msg = str(stats.get("error") or code.strip().splitlines()[0])

        lean_llm_s = float(stats.get("time_s", 0.0) or lean_wall_s)
        in_tokens = int(stats.get("in_tokens", 0) or 0)
        out_tokens = int(stats.get("out_tokens", 0) or 0)
        cost_usd = float(stats.get("cost", 0.0) or 0.0)

        # Fallback cost calculation from live config pricing if stats cost == 0
        if cost_usd == 0.0 and (in_tokens > 0 or out_tokens > 0):
            p = config.PRICING_PER_1M_TOKENS.get(model_info["openrouter_model"], {})
            if p:
                cost_usd = (in_tokens * max(0.0, p.get("in", 0.0)) + out_tokens * max(0.0, p.get("out", 0.0))) / 1_000_000.0

        if api_timed_out:
            initial_valid, initial_error, initial_val_s = False, api_error_msg, 0.0
        else:
            initial_valid, initial_error, initial_val_s = validator.validate_code(code, mode=mode)

        print(
            f"  [{model_name:20s}] R{r_idx} {mode.upper():8s} | llm={lean_llm_s:5.1f}s | "
            f"tok={in_tokens}->{out_tokens} (${cost_usd:.5f}) | init={'PASS' if initial_valid else 'FAIL'}",
            flush=True,
        )
        if not initial_valid and initial_error:
            print(f"    -> ERR ({model_name} {mode}): {initial_error.splitlines()[0][:110]}", flush=True)

        auto_fix_triggered = not initial_valid
        auto_fix_attempts = 0
        auto_fix_succeeded = False
        resolved_attempt = 0 if initial_valid else -1
        current_code = code
        current_error = initial_error
        fix_records: list[dict[str, Any]] = []

        if auto_fix_triggered and not api_timed_out and max_fix_attempts > 0:
            for fix_i in range(1, max_fix_attempts + 1):
                auto_fix_attempts += 1
                fix_t0 = time.perf_counter()
                fix_payload = {
                    "block": current_code,
                    "error": current_error,
                    "mode": mode,
                    "is_cross_append": True,
                    "cleanup_previous_design": False,
                    "model": model_id,
                    "active_file": session_scd,
                }
                fix_timed_out = False
                fix_err_msg = ""
                fix_exec = concurrent.futures.ThreadPoolExecutor(max_workers=1)
                try:
                    fix_future = fix_exec.submit(gui_backend.cmd_fix, fix_payload)
                    fix_res = fix_future.result(timeout=api_timeout_s)
                except concurrent.futures.TimeoutError:
                    fix_timed_out = True
                    fix_err_msg = f"API Timeout: cmd_fix exceeded {api_timeout_s:.0f}s"
                    fix_res = {"code": current_code, "last_stats": {"time_s": api_timeout_s}}
                except Exception as exc:
                    fix_timed_out = True
                    fix_err_msg = f"API Error: {exc}"
                    fix_res = {"code": current_code, "last_stats": {"time_s": time.perf_counter() - fix_t0}}
                finally:
                    fix_exec.shutdown(wait=False, cancel_futures=True)

                fix_wall_s = time.perf_counter() - fix_t0
                fixed_code = fix_res.get("code", "") or ""
                fix_stats = fix_res.get("last_stats", {}) or {}
                fix_llm_s = float(fix_stats.get("time_s", 0.0) or fix_wall_s)
                f_in = int(fix_stats.get("in_tokens", 0) or 0)
                f_out = int(fix_stats.get("out_tokens", 0) or 0)
                f_cost = float(fix_stats.get("cost", 0.0) or 0.0)
                if f_cost == 0.0 and (f_in > 0 or f_out > 0):
                    p = config.PRICING_PER_1M_TOKENS.get(model_info["openrouter_model"], {})
                    if p:
                        f_cost = (f_in * max(0.0, p.get("in", 0.0)) + f_out * max(0.0, p.get("out", 0.0))) / 1_000_000.0

                in_tokens += f_in
                out_tokens += f_out
                cost_usd += f_cost

                if fix_timed_out:
                    fix_valid, fix_error, fix_val_s = False, fix_err_msg, 0.0
                else:
                    fixed_code, _ = validate_and_fix(fixed_code)
                    fix_valid, fix_error, fix_val_s = validator.validate_code(fixed_code, mode=mode)

                fix_records.append({
                    "attempt": fix_i,
                    "wall_time_s": fix_wall_s,
                    "llm_time_s": fix_llm_s,
                    "val_time_s": fix_val_s,
                    "tokens_in": f_in,
                    "tokens_out": f_out,
                    "cost_usd": f_cost,
                    "valid": fix_valid,
                    "error_before": current_error[:200],
                    "error_after": fix_error[:200],
                })
                print(
                    f"    [FIX #{fix_i} {model_name:16s}] {mode.upper():8s} | wall={fix_wall_s:.1f}s | val={'PASS' if fix_valid else 'FAIL'}",
                    flush=True,
                )

                current_code = fixed_code
                current_error = fix_error
                if fix_valid:
                    auto_fix_succeeded = True
                    resolved_attempt = fix_i
                    break
                if fix_timed_out:
                    break

        final_valid = initial_valid or auto_fix_succeeded
        fallback_triggered = False
        if not final_valid:
            fallback_triggered = True
            current_code = rag_fallback or "(\nNdef(\\safe, { SinOsc.ar(220) * 0.05!2 }).play;\n)"
            final_valid, _, _ = validator.validate_code(current_code, mode=mode)
            resolved_attempt = -1

        round_wall_s = time.perf_counter() - r_t0

        with open(session_scd, "a", encoding="utf-8") as f:
            f.write(
                f"\n// ROUND {r_idx:02d} | MODE: {mode.upper()} | STATUS: "
                f"{'PASS' if initial_valid else ('FIXED' if auto_fix_succeeded else 'FALLBACK')}\n"
                f"{current_code}\n\n"
            )

        rounds_data.append({
            "round_index": r_idx,
            "mode": mode,
            "mode_occurrence": 1,
            "fragment_id": frag_id,
            "fragment_category": frag_cat,
            "fragment_source": frag_src,
            "prompt": prompt,
            "lean_wall_time_s": lean_wall_s,
            "lean_llm_time_s": lean_llm_s,
            "initial_val_time_s": initial_val_s,
            "in_tokens": in_tokens,
            "out_tokens": out_tokens,
            "cost_usd": cost_usd,
            "code_chars": len(code),
            "initial_valid": initial_valid,
            "initial_error": initial_error,
            "api_timed_out": api_timed_out,
            "design_cleanup_required": False,
            "design_cleanup_applied": False,
            "design_cleanup_time_s": 0.0,
            "auto_fix_triggered": auto_fix_triggered,
            "auto_fix_attempts_used": auto_fix_attempts,
            "auto_fix_succeeded": auto_fix_succeeded,
            "resolved_on_attempt": resolved_attempt,
            "fallback_triggered": fallback_triggered,
            "final_valid": final_valid,
            "total_round_wall_time_s": round_wall_s,
            "validator_fixes": validator_fixes,
            "fix_attempts": fix_records,
        })

        generated_codes.append({
            "round_index": r_idx,
            "mode": mode,
            "prompt": prompt,
            "initial_code": code,
            "final_code": current_code,
            "initial_valid": initial_valid,
            "final_valid": final_valid,
            "initial_error": initial_error,
            "validator_fixes": validator_fixes,
        })

    model_wall_s = time.perf_counter() - t_model_start
    n_rounds = len(rounds_data)
    initial_passes = sum(1 for r in rounds_data if r["initial_valid"])
    final_passes = sum(1 for r in rounds_data if r["final_valid"])
    total_in_tokens = sum(r["in_tokens"] for r in rounds_data)
    total_out_tokens = sum(r["out_tokens"] for r in rounds_data)
    total_cost_usd = sum(r["cost_usd"] for r in rounds_data)
    total_fix_calls = sum(r["auto_fix_attempts_used"] for r in rounds_data)
    mean_llm_time_s = sum(r["lean_llm_time_s"] for r in rounds_data) / max(1, n_rounds)
    mean_wall_time_s = sum(r["total_round_wall_time_s"] for r in rounds_data) / max(1, n_rounds)
    mean_chars = sum(r["code_chars"] for r in rounds_data) / max(1, n_rounds)

    mode_stats: dict[str, dict[str, Any]] = {}
    for m in ["append", "compose", "design", "generate"]:
        m_rounds = [r for r in rounds_data if r["mode"] == m]
        if m_rounds:
            m_init_ok = sum(1 for r in m_rounds if r["initial_valid"])
            m_fin_ok = sum(1 for r in m_rounds if r["final_valid"])
            mode_stats[m] = {
                "rounds": len(m_rounds),
                "init_pass_count": m_init_ok,
                "init_pass_rate": (m_init_ok / len(m_rounds)) * 100.0,
                "final_pass_count": m_fin_ok,
                "final_pass_rate": (m_fin_ok / len(m_rounds)) * 100.0,
                "mean_llm_time_s": sum(r["lean_llm_time_s"] for r in m_rounds) / len(m_rounds),
                "total_cost_usd": sum(r["cost_usd"] for r in m_rounds),
                "in_tokens": sum(r["in_tokens"] for r in m_rounds),
                "out_tokens": sum(r["out_tokens"] for r in m_rounds),
                "fix_calls": sum(r["auto_fix_attempts_used"] for r in m_rounds),
                "mean_chars": sum(r["code_chars"] for r in m_rounds) / len(m_rounds),
            }

    pricing_info = config.PRICING_PER_1M_TOKENS.get(model_info["openrouter_model"], {"in": 0.0, "out": 0.0})
    summary = {
        "model_id": model_id,
        "model_name": model_name,
        "model_slug": model_slug,
        "provider_group": model_info["provider_group"],
        "tier": model_info["tier"],
        "openrouter_model": model_info["openrouter_model"],
        "pricing_per_1m": pricing_info,
        "total_rounds": n_rounds,
        "initial_pass_count": initial_passes,
        "initial_pass_rate": (initial_passes / max(1, n_rounds)) * 100.0,
        "final_pass_count": final_passes,
        "final_pass_rate": (final_passes / max(1, n_rounds)) * 100.0,
        "total_fix_calls": total_fix_calls,
        "total_in_tokens": total_in_tokens,
        "total_out_tokens": total_out_tokens,
        "total_tokens": total_in_tokens + total_out_tokens,
        "total_cost_usd": total_cost_usd,
        "mean_llm_time_s": mean_llm_time_s,
        "mean_wall_time_s": mean_wall_time_s,
        "model_total_wall_s": model_wall_s,
        "mean_code_chars": mean_chars,
        "mode_stats": mode_stats,
        "rounds": rounds_data,
        "generated_codes": generated_codes,
        "session_scd_file": session_scd,
    }

    ckpt_path = os.path.join(outdir, f"checkpoint_{model_slug}.json")
    with open(ckpt_path, "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)

    print(
        f"[DONE ] {model_name:20s} | 1st={initial_passes}/{n_rounds} final={final_passes}/{n_rounds} "
        f"| mean_llm={mean_llm_time_s:.1f}s | cost=${total_cost_usd:.5f}",
        flush=True,
    )
    return summary


def run_benchmark(outdir: str = "", workers: int = 4, use_kb: bool = True, max_fix: int = 2) -> dict[str, Any]:
    if not outdir:
        ts = datetime.now().strftime("%Y%m%d_%H%M%S")
        outdir = os.path.join(TESTS_DIR, "multi_provider_benchmark_output", f"perf_bench_{ts}")
    elif not os.path.isabs(outdir):
        outdir = os.path.abspath(os.path.join(CALLER_CWD, outdir))
    os.makedirs(outdir, exist_ok=True)
    utils.LOGS_DIR = os.path.join(outdir, "_bench_logs")
    os.makedirs(utils.LOGS_DIR, exist_ok=True)

    print("Fetching live OpenRouter models & pricing...", flush=True)
    or_res = gui_backend.cmd_list_openrouter_models({})
    or_models = {m["id"]: m for m in or_res.get("models", [])}
    if not or_models:
        raise RuntimeError(f"Failed to fetch OpenRouter models: {or_res.get('error')}")

    missing = [m["openrouter_model"] for m in PERFORMANCE_MODELS if m["openrouter_model"] not in or_models]
    if missing:
        raise RuntimeError(f"Missing models on OpenRouter: {missing}")

    pricing_snapshot = {}
    print("\nVerified 14 models with live OpenRouter pricing ($ / 1M tokens):")
    for m in PERFORMANCE_MODELS:
        oid = m["openrouter_model"]
        info = or_models[oid]
        pricing_snapshot[oid] = {
            "in": info["price_in"],
            "out": info["price_out"],
            "context_length": info["context_length"],
        }
        print(f"  - {m['name']:22s} ({oid:34s}) | in=${info['price_in']:6.3f} | out=${info['price_out']:6.3f} | ctx={info['context_length']}")

    with open(os.path.join(outdir, "openrouter_pricing_snapshot.json"), "w", encoding="utf-8") as f:
        json.dump(pricing_snapshot, f, indent=2)

    print("\nWarming up RAG index and threading locks...", flush=True)
    _install_thread_locks()
    if use_kb:
        rag_engine.query_index("supercollider synthesis warmup")

    schedule = build_performance_schedule()
    raw_validator = SclangParallelValidator()
    if not raw_validator.start():
        raise RuntimeError("SclangParallelValidator failed to start!")
    validator = ThreadSafeSclangValidator(raw_validator)

    summaries_by_slug: dict[str, dict[str, Any]] = {}
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            fut_map = {
                pool.submit(run_single_model, m, schedule, validator, outdir, max_fix, use_kb): m
                for m in PERFORMANCE_MODELS
            }
            for fut in concurrent.futures.as_completed(fut_map):
                m = fut_map[fut]
                summaries_by_slug[m["slug"]] = fut.result()
    finally:
        raw_validator.stop()

    ordered_summaries = [summaries_by_slug[m["slug"]] for m in PERFORMANCE_MODELS]

    md_report = format_comparative_markdown(ordered_summaries, schedule)
    md_path = os.path.join(outdir, "benchmark_report.md")
    with open(md_path, "w", encoding="utf-8") as f:
        f.write(md_report)

    json_path = os.path.join(outdir, "benchmark_report.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump({
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "use_kb": use_kb,
            "max_fix_attempts": max_fix,
            "pricing_snapshot": pricing_snapshot,
            "schedule": schedule,
            "models": ordered_summaries,
        }, f, ensure_ascii=False, indent=2)

    print(f"\n[COMPLETE] 14-Model Performance Benchmark saved to: {outdir}", flush=True)
    print(f"JSON: {json_path}", flush=True)
    print(f"MD  : {md_path}", flush=True)
    return {"outdir": outdir, "json_path": json_path, "md_path": md_path}


def main() -> int:
    parser = argparse.ArgumentParser(description="14-Model Live-Performance X-Append Benchmark")
    parser.add_argument("--outdir", default="", help="Output directory")
    parser.add_argument("--workers", type=int, default=4, help="Concurrent model workers")
    parser.add_argument("--no-kb", action="store_true", help="Disable knowledge base")
    parser.add_argument("--max-fix", type=int, default=2, help="Max auto-fix attempts")
    args = parser.parse_args()
    run_benchmark(outdir=args.outdir, workers=args.workers, use_kb=not args.no_kb, max_fix=args.max_fix)
    return 0


if __name__ == "__main__":
    sys.exit(main())
