#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Audacious (Lean) ZDR-Only Live-Performance X-Append Benchmark Suite
===================================================================

Benchmarks 8 flagship / Better-tier Zero Data Retention (ZDR) OpenRouter models
— including `openai/gpt-6.2-sol`, `openai/gpt-6.1-sol`, `anthropic/claude-sonnet-5.5`,
`anthropic/claude-opus-5.5`, `google/gemini-4-neon`, `google/gemini-4-carbon`,
`qwen/qwen3.8-2.4t-a95b`, and `moonshotai/kimi-k3.1-pro` — across all 4 X-Append
modes (`append`, `compose`, `design`, `generate`) with:
  - `lean_prompt=True`
  - `use_kb=True`
  - `max_fix_attempts=2`
  - Strict ZDR enforcement (`OPENROUTER_STRICT_ZDR=True`, `allow_fallbacks=False`)
  - Real `sclang.exe` validation via `SclangParallelValidator`
  - Automatic `benchmark_report_for_judge.json` generation (stripping RAG fallback
    templates so the blind qualitative judge evaluates only genuine LLM code).
"""

from __future__ import annotations

import argparse
import concurrent.futures
import copy
from datetime import datetime, timezone
import json
import os
import sys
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
from test_xappend_lean_stress import SclangParallelValidator
from test_xappend_multi_provider_benchmark import format_comparative_markdown
from test_xappend_performance_benchmark import (
    ThreadSafeSclangValidator,
    _install_thread_locks,
    build_performance_schedule,
    run_single_model,
)

AUDACIOUS_ZDR_MODELS = [
    {
        "id": "openrouter:openai/gpt-6.2-sol",
        "name": "OpenAI GPT-6.2 Sol",
        "slug": "gpt-6.2-sol",
        "provider_group": "OpenAI",
        "tier": "Better (New)",
        "openrouter_model": "openai/gpt-6.2-sol",
    },
    {
        "id": "openrouter:openai/gpt-6.1-sol",
        "name": "OpenAI GPT-6.1 Sol",
        "slug": "gpt-6.1-sol",
        "provider_group": "OpenAI",
        "tier": "Better (Baseline)",
        "openrouter_model": "openai/gpt-6.1-sol",
    },
    {
        "id": "openrouter:anthropic/claude-sonnet-5.5",
        "name": "Claude Sonnet 5.5",
        "slug": "claude-sonnet-5.5",
        "provider_group": "Anthropic",
        "tier": "Better (Baseline)",
        "openrouter_model": "anthropic/claude-sonnet-5.5",
    },
    {
        "id": "openrouter:anthropic/claude-opus-5.5",
        "name": "Claude Opus 5.5",
        "slug": "claude-opus-5.5",
        "provider_group": "Anthropic",
        "tier": "Flagship",
        "openrouter_model": "anthropic/claude-opus-5.5",
    },
    {
        "id": "openrouter:google/gemini-4-neon",
        "name": "Gemini 4 Neon",
        "slug": "gemini-4-neon",
        "provider_group": "Google",
        "tier": "Better (New)",
        "openrouter_model": "google/gemini-4-neon",
    },
    {
        "id": "openrouter:google/gemini-4-carbon",
        "name": "Gemini 4 Carbon",
        "slug": "gemini-4-carbon",
        "provider_group": "Google",
        "tier": "Flagship",
        "openrouter_model": "google/gemini-4-carbon",
    },
    {
        "id": "openrouter:qwen/qwen3.8-2.4t-a95b",
        "name": "Qwen 3.8 2.4T",
        "slug": "qwen3.8-2.4t-a95b",
        "provider_group": "Qwen (ZDR Sub)",
        "tier": "Better",
        "openrouter_model": "qwen/qwen3.8-2.4t-a95b",
    },
    {
        "id": "openrouter:moonshotai/kimi-k3.1-pro",
        "name": "Kimi K3.1 Pro",
        "slug": "kimi-k3.1-pro",
        "provider_group": "Moonshot (ZDR Sub)",
        "tier": "Better",
        "openrouter_model": "moonshotai/kimi-k3.1-pro",
    },
]


def build_judge_safe_report(report_payload: dict[str, Any]) -> dict[str, Any]:
    """Strip RAG fallback templates on failed/timed-out rounds so the blind judge scores only real LLM output."""
    cleaned = copy.deepcopy(report_payload)
    for m in cleaned.get("models", []):
        rounds_by_idx = {r["round_index"]: r for r in m.get("rounds", [])}
        for g in m.get("generated_codes", []):
            r = rounds_by_idx.get(g["round_index"], {})
            if r.get("fallback_triggered") or r.get("api_timed_out"):
                err = r.get("initial_error") or "Generation failed/timed out"
                stub = f"// API Timeout: {err}" if r.get("api_timed_out") else f"// Fallback stripped: {err}"
                g["final_code"] = stub
                g["initial_code"] = stub
                g["final_valid"] = False
    return cleaned


def run_benchmark(
    outdir: str = "",
    workers: int = 4,
    use_kb: bool = True,
    max_fix: int = 2,
) -> dict[str, Any]:
    # Enforce strict ZDR privacy routing globally
    config.OPENROUTER_STRICT_ZDR = True
    config.OPENROUTER_ZDR_ALLOW_FALLBACKS = False

    if not outdir:
        ts = datetime.now().strftime("%Y%m%d_%H%M%S")
        outdir = os.path.join(TESTS_DIR, "multi_provider_benchmark_output", f"audacious_zdr_{ts}")
    elif not os.path.isabs(outdir):
        outdir = os.path.abspath(os.path.join(CALLER_CWD, outdir))
    os.makedirs(outdir, exist_ok=True)
    utils.LOGS_DIR = os.path.join(outdir, "_bench_logs")
    os.makedirs(utils.LOGS_DIR, exist_ok=True)

    print("Fetching live OpenRouter models, pricing & ZDR endpoint registry...", flush=True)
    or_res = gui_backend.cmd_list_openrouter_models({})
    or_models = {m["id"]: m for m in or_res.get("models", [])}
    if not or_models:
        raise RuntimeError(f"Failed to fetch OpenRouter models: {or_res.get('error')}")

    missing = [m["openrouter_model"] for m in AUDACIOUS_ZDR_MODELS if m["openrouter_model"] not in or_models]
    if missing:
        raise RuntimeError(f"Missing models on OpenRouter: {missing}")

    non_zdr = [
        m["openrouter_model"]
        for m in AUDACIOUS_ZDR_MODELS
        if not or_models[m["openrouter_model"]].get("zdr_supported", False)
    ]
    if non_zdr:
        raise RuntimeError(f"Non-ZDR models rejected by strict ZDR gate: {non_zdr}")

    pricing_snapshot: dict[str, Any] = {}
    print(f"\nVerified {len(AUDACIOUS_ZDR_MODELS)} ZDR-ONLY Audacious (Lean) candidates:")
    for m in AUDACIOUS_ZDR_MODELS:
        oid = m["openrouter_model"]
        info = or_models[oid]
        pricing_snapshot[oid] = {
            "in": info["price_in"],
            "out": info["price_out"],
            "context_length": info["context_length"],
            "zdr_supported": info["zdr_supported"],
            "zdr_endpoint_count": info["zdr_endpoint_count"],
        }
        print(
            f"  - {m['name']:22s} ({oid:34s}) | in=${info['price_in']:6.3f} | "
            f"out=${info['price_out']:6.3f} | zdr_ep={info['zdr_endpoint_count']} | ctx={info['context_length']}"
        )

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
                for m in AUDACIOUS_ZDR_MODELS
            }
            for fut in concurrent.futures.as_completed(fut_map):
                m = fut_map[fut]
                summaries_by_slug[m["slug"]] = fut.result()
    finally:
        raw_validator.stop()

    ordered_summaries = [summaries_by_slug[m["slug"]] for m in AUDACIOUS_ZDR_MODELS]

    md_report = format_comparative_markdown(ordered_summaries, schedule)
    md_path = os.path.join(outdir, "benchmark_report.md")
    with open(md_path, "w", encoding="utf-8") as f:
        f.write(md_report)

    report_payload = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "preset_target": "Audacious (Lean)",
        "zdr_only": True,
        "use_kb": use_kb,
        "lean_prompt": True,
        "max_fix_attempts": max_fix,
        "pricing_snapshot": pricing_snapshot,
        "schedule": schedule,
        "models": ordered_summaries,
    }
    json_path = os.path.join(outdir, "benchmark_report.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(report_payload, f, ensure_ascii=False, indent=2)

    judge_payload = build_judge_safe_report(report_payload)
    judge_json_path = os.path.join(outdir, "benchmark_report_for_judge.json")
    with open(judge_json_path, "w", encoding="utf-8") as f:
        json.dump(judge_payload, f, ensure_ascii=False, indent=2)

    print(f"\n[COMPLETE] Audacious (Lean) ZDR Benchmark saved to: {outdir}", flush=True)
    print(f"JSON      : {json_path}", flush=True)
    print(f"JUDGE JSON: {judge_json_path}", flush=True)
    print(f"MD        : {md_path}", flush=True)
    return {
        "outdir": outdir,
        "json_path": json_path,
        "judge_json_path": judge_json_path,
        "md_path": md_path,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Audacious (Lean) ZDR-Only Live-Performance X-Append Benchmark")
    parser.add_argument("--outdir", default="", help="Output directory")
    parser.add_argument("--workers", type=int, default=4, help="Concurrent model workers")
    parser.add_argument("--no-kb", action="store_true", help="Disable knowledge base")
    parser.add_argument("--max-fix", type=int, default=2, help="Max auto-fix attempts")
    args = parser.parse_args()
    run_benchmark(outdir=args.outdir, workers=args.workers, use_kb=not args.no_kb, max_fix=args.max_fix)
    return 0


if __name__ == "__main__":
    sys.exit(main())
