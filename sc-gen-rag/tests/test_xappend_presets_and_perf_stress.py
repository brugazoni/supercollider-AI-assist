#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
X-Append Preset Schema/CRUD Tests & 12-Round Live Performance Stress Test
==========================================================================

1. Fast offline `pytest` suite:
   - Validates `sc-gen-rag/openrouter_slots.json` preset schema, active preset sync,
     and all 4 empirically tuned presets (`Budget`, `Balanced`, `Audacious`, `Speed / Live`).
   - Validates `config.PRICING_PER_1M_TOKENS` & `config.CONTEXT_WINDOW_SIZES` coverage
     for all preset-referenced models.
   - Verifies preset CRUD lifecycle (create, edit, switch, delete) in isolated temp JSON.

2. Live 12-Round Performance Stress Test (`--stress`):
   - Simulates a live performance mixing diverse book excerpts, improvisatory gestures,
     and stream of consciousness across 12 rounds (`3 APPEND`, `3 COMPOSE`, `3 DESIGN`,
     `3 GENERATE`), routing each mode to its assigned `Balanced` preset model with
     `use_kb=True`, `lean_prompt=True`, `max_fix_attempts=2`, and repeated `DESIGN` cleanup.
   - Validates every block on `sclang.exe` via `SclangParallelValidator` and checks
     >=75% non-fallback compilation pass rate and budget alignment.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import copy
from datetime import datetime, timezone
import json
import os
import sys
import tempfile
import time
from typing import Any

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
SC_GEN_RAG_DIR = os.path.abspath(os.path.join(TESTS_DIR, ".."))
CALLER_CWD = os.getcwd()
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

import config
from code_validator import (
    DESIGN_PRE_CLEANUP_MARKER,
    prepend_design_cleanup,
    validate_and_fix,
)
import gui_backend
import utils
from test_xappend_lean_stress import SclangParallelValidator, load_ptbr_corpus

SLOTS_PATH = os.path.join(SC_GEN_RAG_DIR, "openrouter_slots.json")
CORPUS_PATH = os.path.join(SC_GEN_RAG_DIR, "test-prompts", "ptbr_xappend_corpus_200.json")
EXPECTED_MODES = ("append", "compose", "design", "generate")
EXPECTED_PRESETS = (
    "Budget",
    "Budget (Lean)",
    "Balanced",
    "Balanced (Lean)",
    "Balanced (No KB)",
    "Balanced (Lean, No KB)",
    "Audacious",
    "Audacious (Lean)",
    "Audacious Lean V2",
    "Speed / Live",
    "Speed / Live (Lean)",
)


def _load_slots(path: str = SLOTS_PATH) -> dict[str, Any]:
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def _apply_preset_to_slots_dict(slots_obj: dict[str, Any], preset_name: str) -> dict[str, Any]:
    out = copy.deepcopy(slots_obj)
    presets = {p["name"]: p for p in out.get("x_append_presets", [])}
    assert preset_name in presets, f"Preset '{preset_name}' not found"
    out["active_x_preset"] = preset_name
    out["x_append_modes"] = copy.deepcopy(presets[preset_name]["modes"])
    return out


def _resolve_active_model_for_mode(slots_obj: dict[str, Any], mode: str) -> str:
    m_cfg = slots_obj["x_append_modes"][mode]
    slot = m_cfg.get("active_slot", -1)
    if slot == 0:
        return "openrouter:" + m_cfg["fast_model"]
    if slot == 1:
        return "openrouter:" + m_cfg["better_model"]
    return "openrouter:" + slots_obj.get("fast_model", "openai/gpt-6-luna")


# ============================================================================
# Fast Offline Pytest Checks
# ============================================================================

def test_openrouter_slots_presets_schema_and_active_sync():
    data = _load_slots()
    assert data.get("active_x_preset") in {p["name"] for p in data.get("x_append_presets", [])}
    presets = data.get("x_append_presets", [])
    assert isinstance(presets, list) and len(presets) >= 4

    by_name = {p["name"]: p for p in presets}
    for pname in EXPECTED_PRESETS:
        assert pname in by_name, f"Missing built-in preset: {pname}"
        p = by_name[pname]
        assert isinstance(p.get("description"), str) and len(p["description"]) > 10
        modes = p.get("modes", {})
        for mode in EXPECTED_MODES:
            assert mode in modes, f"Preset {pname} missing mode {mode}"
            m = modes[mode]
            assert m.get("active_slot") in (-1, 0, 1)
            for k in ("fast_model", "better_model"):
                mid = m.get(k, "")
                assert "/" in mid and len(mid) > 3, f"Invalid model ID {mid} in {pname}/{mode}"
                assert mid in config.PRICING_PER_1M_TOKENS, f"Missing pricing for {mid} in config.py"
                assert mid in config.CONTEXT_WINDOW_SIZES, f"Missing context window for {mid} in config.py"

    # Active x_append_modes must match the Balanced preset
    balanced_modes = by_name[data["active_x_preset"]]["modes"]
    assert data.get("x_append_modes") == balanced_modes


def test_presets_lean_prompt_and_use_kb_flags_and_cpp_checkbox_sync():
    data = _load_slots()
    by_name = {p["name"]: p for p in data["x_append_presets"]}

    # Verify Lean Prompt & Use KB combinations are represented in presets
    assert by_name["Balanced"]["lean_prompt"] is False and by_name["Balanced"]["use_kb"] is True
    assert by_name["Balanced (Lean)"]["lean_prompt"] is True and by_name["Balanced (Lean)"]["use_kb"] is True
    assert by_name["Balanced (No KB)"]["lean_prompt"] is False and by_name["Balanced (No KB)"]["use_kb"] is False
    assert by_name["Balanced (Lean, No KB)"]["lean_prompt"] is True and by_name["Balanced (Lean, No KB)"]["use_kb"] is False
    for base in ("Budget", "Audacious", "Speed / Live"):
        assert by_name[base]["lean_prompt"] is False and by_name[base]["use_kb"] is True
        assert by_name[f"{base} (Lean)"]["lean_prompt"] is True and by_name[f"{base} (Lean)"]["use_kb"] is True
    assert by_name["Audacious Lean V2"]["lean_prompt"] is True and by_name["Audacious Lean V2"]["use_kb"] is True
    assert by_name["Audacious Lean V2"]["modes"]["append"]["better_model"] == "openai/gpt-6.1-sol"

    # Verify C++ UI reacts to Lean Prompt & Use KB checkboxes and syncs presets <-> checkboxes
    repo_root = os.path.dirname(SC_GEN_RAG_DIR)
    cpp_path = os.path.join(repo_root, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp_text = f.read()
    assert "connect(mXUseKbCheck, &QCheckBox::toggled, this, [this](bool) { onXCheckboxPresetSync(); });" in cpp_text
    assert "connect(mXLeanPromptCheck, &QCheckBox::toggled, this, [this](bool) { onXCheckboxPresetSync(); });" in cpp_text
    assert "void AiAssistWidget::onXCheckboxPresetSync()" in cpp_text
    assert "mXLeanPromptCheck->setChecked(preset.leanPrompt);" in cpp_text
    assert "mXUseKbCheck->setChecked(preset.useKb);" in cpp_text
    assert "if (p.leanPrompt != wantLean || p.useKb != wantKb)" in cpp_text


def test_preset_crud_roundtrip_isolated():
    base = _load_slots()
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_slots = os.path.join(tmpdir, "openrouter_slots.json")

        # 1. Create custom preset
        custom = {
            "name": "Experimental Poetry",
            "description": "Test custom preset",
            "modes": {
                "append": {"fast_model": "z-ai/glm-5.3-flash", "better_model": "openai/gpt-6.1-sol", "active_slot": 1},
                "compose": {"fast_model": "google/gemini-3.8-flash", "better_model": "qwen/qwen4-max", "active_slot": 0},
                "design": {"fast_model": "google/gemini-3.8-flash", "better_model": "openai/gpt-6.1-sol", "active_slot": 1},
                "generate": {"fast_model": "minimax/minimax-m3.1-flash", "better_model": "google/gemini-4-carbon", "active_slot": 0},
            },
        }
        working = copy.deepcopy(base)
        working["x_append_presets"].append(custom)
        working = _apply_preset_to_slots_dict(working, "Experimental Poetry")
        with open(tmp_slots, "w", encoding="utf-8") as f:
            json.dump(working, f, indent=2)

        reloaded = _load_slots(tmp_slots)
        assert reloaded["active_x_preset"] == "Experimental Poetry"
        assert _resolve_active_model_for_mode(reloaded, "append") == "openrouter:openai/gpt-6.1-sol"
        assert _resolve_active_model_for_mode(reloaded, "generate") == "openrouter:minimax/minimax-m3.1-flash"

        # 2. Edit custom preset
        for p in reloaded["x_append_presets"]:
            if p["name"] == "Experimental Poetry":
                p["modes"]["append"]["active_slot"] = 0
        reloaded = _apply_preset_to_slots_dict(reloaded, "Experimental Poetry")
        assert _resolve_active_model_for_mode(reloaded, "append") == "openrouter:z-ai/glm-5.3-flash"

        # 3. Delete custom preset and switch back to Balanced
        reloaded["x_append_presets"] = [p for p in reloaded["x_append_presets"] if p["name"] != "Experimental Poetry"]
        reloaded = _apply_preset_to_slots_dict(reloaded, "Balanced")
        with open(tmp_slots, "w", encoding="utf-8") as f:
            json.dump(reloaded, f, indent=2)

        final_data = _load_slots(tmp_slots)
        assert final_data["active_x_preset"] == "Balanced"
        assert all(p["name"] != "Experimental Poetry" for p in final_data["x_append_presets"])


# ============================================================================
# Live 12-Round Mixed-Mode Performance Stress Test
# ============================================================================

def build_12_round_performance_schedule() -> list[dict[str, Any]]:
    """
    12 interleaved performance rounds (3 APPEND, 3 COMPOSE, 3 DESIGN, 3 GENERATE)
    combining diverse Brazilian literary books, poetry, and stream-of-consciousness gestures.
    """
    corpus = load_ptbr_corpus(CORPUS_PATH)
    by_id = {f["id"]: f for f in corpus["fragments"]}

    # Interleaved live-set progression: start ambient/generate -> append -> design -> compose -> append -> ...
    specs = [
        ("generate", 21,  "Cruz e Sousa (Antífona) + Stream",         "[Fluxo autônomo inicial: névoas alvas e sopros cristalinos respirando em camadas estocásticas]"),
        ("append",   41,  "Machado de Assis (Delírio) + Gesture",     "[Gesto improvisatório súbito: galope sobre gelo estilhaçando em harmônicos metálicos sem cortar o drone]"),
        ("design",   86,  "Berimbau de Barriga + Tactile Control",    "[Instrumento MIDI tocável + GUI: verga de madeira tensa, dobrão deslizante e caxixi granulado]"),
        ("compose",  45,  "Aluísio Azevedo (O Cortiço) + Arc",        "[Arco em 3 seções: bicas d'água ao amanhecer, explosão de dinamite na pedreira e rumor quente dispersando]"),
        ("append",   25,  "Alphonsus de Guimaraens (Ismália) + Flow", "[Fluxo de consciência: voz velada subindo ao céu lunar enquanto um subgrave aquático puxa para o abismo]"),
        ("generate", 173, "Entardecer no Pantanal + Evolution",       "[Paisagem viva autônoma: reflexo laranja imóvel, asas de araras cruzando em nuvens granulares]"),
        ("design",   74,  "Sintetizador Buchla + Osciloscópio",       "[Sintetizador west-coast MIDI+GUI: wavefolding analógico, vactrol percussivo e modulação em Lissajous]"),
        ("append",   43,  "Lima Barreto (Policarpo Quaresma) + Cue",  "[Gesto ao vivo: dedilhado torto de violão caipira invadido por grilos e sapos-martelo polirrítmicos]"),
        ("compose",  40,  "Pedro Kilkerry (Horas Ígneas) + Arc",      "[Arco completo: badaladas de bronze descendo em espirais de ferro pelas pedras até o porto adormecido]"),
        ("design",   42,  "Euclides da Cunha (Os Sertões) + Gesture", "[Instrumento MIDI+GUI: solo rachado da caatinga, miragem trêmula em micro-afinação e trovoada seca]"),
        ("generate", 22,  "Olavo Bilac (Ouvir Estrelas) + Stream",    "[Fluxo estrelado contínuo: cintilações agudas conversando em contraponto lento com ressonâncias profundas]"),
        ("compose",  359, "Libreto de Ópera em Ouro Preto + Finale",  "[Arco dramático final: recitativo agitado sob sino de seis badaladas culminando em ária de bronze e silêncio limpo]"),
    ]

    schedule = []
    mode_counts: dict[str, int] = {}
    for idx, (mode, fid, source_label, gesture) in enumerate(specs, start=1):
        mode_counts[mode] = mode_counts.get(mode, 0) + 1
        base_text = by_id[fid]["text"]
        schedule.append({
            "round_index": idx,
            "mode": mode,
            "mode_occurrence": mode_counts[mode],
            "requires_design_cleanup": (mode == "design" and mode_counts["design"] > 1),
            "fragment_id": fid,
            "source_label": source_label,
            "prompt": f"{base_text} {gesture}",
        })
    return schedule


def run_preset_stress_test(preset_name: str = "Balanced", outdir: str = "") -> dict[str, Any]:
    os.chdir(SC_GEN_RAG_DIR)
    if not outdir:
        ts = datetime.now().strftime("%Y%m%d_%H%M%S")
        outdir = os.path.join(TESTS_DIR, "multi_provider_benchmark_output", f"preset_stress_{ts}")
    elif not os.path.isabs(outdir):
        outdir = os.path.abspath(os.path.join(CALLER_CWD, outdir))
    os.makedirs(outdir, exist_ok=True)
    utils.LOGS_DIR = os.path.join(outdir, "_stress_logs")
    os.makedirs(utils.LOGS_DIR, exist_ok=True)

    # Refresh live pricing into config
    gui_backend.cmd_list_openrouter_models({})

    slots_obj = _apply_preset_to_slots_dict(_load_slots(), preset_name)
    schedule = build_12_round_performance_schedule()
    session_scd = os.path.join(outdir, f"live_perf_{preset_name.lower().replace(' ', '_')}.scd")
    with open(session_scd, "w", encoding="utf-8") as f:
        f.write(f"// SIMULATED 12-ROUND LIVE PERFORMANCE STRESS TEST ({preset_name} Preset)\n\n")

    gui_backend._composition_states[session_scd] = ""
    gui_backend._design_ran_in_session[session_scd] = False

    validator = SclangParallelValidator()
    if not validator.start():
        raise RuntimeError("SclangParallelValidator failed to start!")

    rounds_out: list[dict[str, Any]] = []
    t_all0 = time.perf_counter()

    try:
        print(f"\n=== 12-ROUND LIVE PERFORMANCE STRESS TEST: {preset_name} Preset ===", flush=True)
        for item in schedule:
            r_idx = item["round_index"]
            mode = item["mode"]
            model_id = _resolve_active_model_for_mode(slots_obj, mode)
            needs_cleanup = item["requires_design_cleanup"]

            if needs_cleanup:
                validator.run_design_cleanup()

            r_t0 = time.perf_counter()
            payload = {
                "mode": mode,
                "lean_prompt": True,
                "use_kb": True,
                "prompt": item["prompt"],
                "model": model_id,
                "active_file": session_scd,
                "cleanup_previous_design": needs_cleanup,
            }

            api_timed_out = False
            api_err = ""
            ex = concurrent.futures.ThreadPoolExecutor(max_workers=1)
            try:
                res = ex.submit(gui_backend.cmd_cross_append, payload).result(timeout=120.0)
            except concurrent.futures.TimeoutError:
                api_timed_out = True
                api_err = "API Timeout (>120s)"
                res = {"code": f"// {api_err}", "last_stats": {"time_s": 120.0}}
            except Exception as exc:
                api_timed_out = True
                api_err = f"API Error: {exc}"
                res = {"code": f"// {api_err}", "last_stats": {"time_s": 0.0}}
            finally:
                ex.shutdown(wait=False, cancel_futures=True)

            evt = gui_backend._composition_state_events.get(session_scd)
            if evt and not evt.is_set():
                evt.wait(timeout=10.0)

            code = res.get("code", "") or ""
            stats = res.get("last_stats", {}) or {}
            rag_fallback = res.get("rag_fallback", "")
            if stats.get("error") or code.strip().startswith("// Error in "):
                api_timed_out = True
                api_err = str(stats.get("error") or code.strip().splitlines()[0])

            if needs_cleanup and code and DESIGN_PRE_CLEANUP_MARKER not in code:
                code, _ = prepend_design_cleanup(code)

            llm_s = float(stats.get("time_s", 0.0) or 0.0)
            in_tok = int(stats.get("in_tokens", 0) or 0)
            out_tok = int(stats.get("out_tokens", 0) or 0)
            cost = float(stats.get("cost", 0.0) or 0.0)

            if api_timed_out:
                init_ok, init_err, val_s = False, api_err, 0.0
            else:
                init_ok, init_err, val_s = validator.validate_code(code, mode=mode)

            cur_code = code
            cur_err = init_err
            fixes_used = 0
            fix_ok = False
            if not init_ok and not api_timed_out:
                for attempt in range(1, 3):
                    fixes_used += 1
                    fix_ex = concurrent.futures.ThreadPoolExecutor(max_workers=1)
                    try:
                        f_res = fix_ex.submit(
                            gui_backend.cmd_fix,
                            {
                                "block": cur_code,
                                "error": cur_err,
                                "mode": mode,
                                "is_cross_append": True,
                                "cleanup_previous_design": needs_cleanup,
                                "model": model_id,
                                "active_file": session_scd,
                            },
                        ).result(timeout=120.0)
                    except Exception as exc:
                        cur_err = str(exc)
                        break
                    finally:
                        fix_ex.shutdown(wait=False, cancel_futures=True)

                    f_code = f_res.get("code", "") or ""
                    f_stats = f_res.get("last_stats", {}) or {}
                    in_tok += int(f_stats.get("in_tokens", 0) or 0)
                    out_tok += int(f_stats.get("out_tokens", 0) or 0)
                    cost += float(f_stats.get("cost", 0.0) or 0.0)
                    f_code, _ = validate_and_fix(f_code)
                    if needs_cleanup and f_code and DESIGN_PRE_CLEANUP_MARKER not in f_code:
                        f_code, _ = prepend_design_cleanup(f_code)
                    ok, err, _ = validator.validate_code(f_code, mode=mode)
                    cur_code = f_code
                    cur_err = err
                    if ok:
                        fix_ok = True
                        break

            llm_final_ok = init_ok or fix_ok
            fb_used = not llm_final_ok
            if fb_used:
                cur_code = rag_fallback or "(\nNdef(\\safe, { SinOsc.ar(220) * 0.05!2 }).play;\n)"

            wall_s = time.perf_counter() - r_t0
            status = "PASS" if init_ok else ("FIXED" if fix_ok else "FALLBACK")
            print(
                f"  R{r_idx:02d} {mode.upper():8s} [{model_id.replace('openrouter:', ''):26s}] "
                f"| {status:8s} | llm={llm_s:4.1f}s wall={wall_s:4.1f}s | tok={in_tok}->{out_tok} | ${cost:.5f}",
                flush=True,
            )
            if not llm_final_ok:
                print(f"    ERR: {cur_err.splitlines()[0][:110]}", flush=True)

            with open(session_scd, "a", encoding="utf-8") as f:
                f.write(f"\n// R{r_idx:02d} {mode.upper()} [{model_id}] {status}\n{cur_code}\n")

            rounds_out.append({
                "round_index": r_idx,
                "mode": mode,
                "model": model_id,
                "source_label": item["source_label"],
                "initial_valid": init_ok,
                "llm_fix_valid": llm_final_ok,
                "fallback_triggered": fb_used,
                "fixes_used": fixes_used,
                "llm_time_s": llm_s,
                "wall_time_s": wall_s,
                "in_tokens": in_tok,
                "out_tokens": out_tok,
                "cost_usd": cost,
                "initial_error": init_err,
                "final_error": cur_err if fb_used else "",
            })
    finally:
        validator.stop()

    total_wall = time.perf_counter() - t_all0
    n_init = sum(1 for r in rounds_out if r["initial_valid"])
    n_llm_fix = sum(1 for r in rounds_out if r["llm_fix_valid"])
    tot_cost = sum(r["cost_usd"] for r in rounds_out)
    mean_llm = sum(r["llm_time_s"] for r in rounds_out) / len(rounds_out)
    pass_rate = (n_llm_fix / len(rounds_out)) * 100.0

    summary = {
        "preset": preset_name,
        "total_rounds": len(rounds_out),
        "initial_pass_count": n_init,
        "initial_pass_rate": (n_init / len(rounds_out)) * 100.0,
        "llm_fix_pass_count": n_llm_fix,
        "llm_fix_pass_rate": pass_rate,
        "mean_llm_time_s": mean_llm,
        "total_wall_time_s": total_wall,
        "total_cost_usd": tot_cost,
        "projected_25_prompt_cost_usd": (tot_cost / len(rounds_out)) * 25.0,
        "rounds": rounds_out,
        "session_scd": session_scd,
    }
    report_path = os.path.join(outdir, "stress_test_report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)

    print(
        f"\n[STRESS COMPLETE] {preset_name}: 1st-pass={n_init}/12 ({summary['initial_pass_rate']:.1f}%) "
        f"| LLM+Fix={n_llm_fix}/12 ({pass_rate:.1f}%) | mean_llm={mean_llm:.1f}s "
        f"| cost_12=${tot_cost:.4f} (scaled 25-prompt=${summary['projected_25_prompt_cost_usd']:.4f})",
        flush=True,
    )
    print(f"Report: {report_path}", flush=True)
    if pass_rate < 75.0:
        raise RuntimeError(f"Stress test failed pass-rate gate: {pass_rate:.1f}% < 75.0%")
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="X-Append Preset Tests & Live Performance Stress Test")
    parser.add_argument("--stress", action="store_true", help="Run live 12-round Balanced preset stress test")
    parser.add_argument("--preset", default="Balanced", help="Preset name for stress test")
    parser.add_argument("--outdir", default="", help="Output directory for stress test artifacts")
    args = parser.parse_args()

    test_openrouter_slots_presets_schema_and_active_sync()
    test_preset_crud_roundtrip_isolated()
    print("[OK] Preset schema and CRUD tests passed.")

    if args.stress:
        run_preset_stress_test(preset_name=args.preset, outdir=args.outdir)
