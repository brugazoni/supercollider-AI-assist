"""Comprehensive stress test suite for X-Append Instant Performance RAG Triggers,
Validation Server gating/retry, Append exhaustion fallback, and end-of-performance Dirty RAG labeling.
"""

import json
import os
import statistics
import sys
import threading
import time
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
SC_GEN_RAG_DIR = REPO_ROOT / "sc-gen-rag"
if str(SC_GEN_RAG_DIR) not in sys.path:
    sys.path.insert(0, str(SC_GEN_RAG_DIR))

import config
import gui_backend
import rag_engine
import utils


def _make_scd_section(title: str, body: str) -> str:
    return (
        "////////////////////////////////////////////////////////////////////////////////\n"
        f"// {title}\n"
        "////////////////////////////////////////////////////////////////////////////////\n"
        f"(\n{body}\n)\n\n"
    )


def _setup_synthetic_kbs(tmp_path, monkeypatch):
    kb_dir = tmp_path / "knowledge_base"
    dirty_dir = tmp_path / "dirty_rag"
    logs_dir = tmp_path / "use-logs"
    kb_dir.mkdir(parents=True, exist_ok=True)
    logs_dir.mkdir(parents=True, exist_ok=True)

    # 5 append blocks
    append_text = "".join(
        _make_scd_section(
            f"Append Texture #{i}",
            f"Ndef(\\appTex{i}, {{ SinOsc.ar({200 + i * 45}, 0, 0.08)!2 }}).play;",
        )
        for i in range(1, 6)
    )
    (kb_dir / "failsafe-append.scd").write_text(append_text, encoding="utf-8")

    # 3 compose blocks
    compose_text = "".join(
        _make_scd_section(
            f"Compose Movement #{i}",
            f"Ndef(\\masterMix, {{ SinOsc.ar({110 * i}, 0, 0.1)!2 }}).play;\n"
            f"Tdef(\\masterScore, {{ 4.do {{ 0.5.wait }}; }}).play;",
        )
        for i in range(1, 4)
    )
    (kb_dir / "failsafe-compose.scd").write_text(compose_text, encoding="utf-8")

    # 2 design blocks
    design_text = "".join(
        _make_scd_section(
            f"Design Synth #{i}",
            f"SynthDef(\\designVoice{i}, {{ |out=0, freq=220, amp=0.1|\n"
            f"    Out.ar(out, Saw.ar(freq, amp) * EnvGen.kr(Env.perc, doneAction: 2)!2);\n"
            f"}}).add;\n"
            f"Ndef(\\designPreview{i}, {{ Saw.ar({180 + i * 50}, 0.05)!2 }}).play;",
        )
        for i in range(1, 3)
    )
    (kb_dir / "failsafe-design.scd").write_text(design_text, encoding="utf-8")

    # 2 generate blocks
    generate_text = "".join(
        _make_scd_section(
            f"Generate Live Block #{i}",
            f"Ndef(\\genLive{i}, {{ LPF.ar(Saw.ar({90 + i * 33}), 900) * 0.09!2 }}).play;",
        )
        for i in range(1, 3)
    )
    (kb_dir / "failsafe-generate.scd").write_text(generate_text, encoding="utf-8")

    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(kb_dir))
    monkeypatch.setattr(config, "DIRTY_RAG_FOLDER", str(dirty_dir))
    monkeypatch.setattr(utils, "LOGS_DIR", str(logs_dir))

    with gui_backend._failsafe_section_cache_lock:
        gui_backend._failsafe_section_cache.clear()
        gui_backend._known_dirty_fp_cache.clear()
        gui_backend._instant_rag_rank_cache.clear()
    with gui_backend._used_failsafe_lock:
        gui_backend._used_failsafe_fingerprints.clear()
        gui_backend._dirty_failsafe_fingerprints.clear()
        gui_backend._last_sent_prompts.clear()

    return kb_dir, dirty_dir, logs_dir


def test_instant_pick_non_repeating_and_append_fallback(tmp_path, monkeypatch):
    """Randomly picks without repeats from each dedicated KB; falls back to Append when exhausted;
    returns exhausted=True once Append is also completely used."""
    _setup_synthetic_kbs(tmp_path, monkeypatch)
    active = str(tmp_path / "perf.scd")
    all_seen_fps = set()

    # 1. Compose has 3 blocks -> first 3 are compose, next 2 fall back to append
    compose_fps = set()
    for i in range(3):
        res = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": active})
        assert not res["exhausted"]
        assert res["effective_mode"] == "compose"
        assert res["fell_back_to_append"] is False
        assert res["fingerprint"] not in compose_fps
        assert res["fingerprint"] not in all_seen_fps
        # Compose collision tags applied dynamically
        assert "_fb" in res["code"]
        compose_fps.add(res["fingerprint"])
        all_seen_fps.add(res["fingerprint"])

    for i in range(2):
        res = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": active})
        assert not res["exhausted"]
        assert res["requested_mode"] == "compose"
        assert res["effective_mode"] == "append"
        assert res["fell_back_to_append"] is True
        assert res["fingerprint"] not in all_seen_fps
        all_seen_fps.add(res["fingerprint"])

    # 2. Design has 2 blocks -> first 2 are design, next 2 fall back to append (4 of 5 append used)
    for i in range(2):
        res = gui_backend.cmd_instant_rag_pick({"mode": "design", "active_file": active})
        assert not res["exhausted"]
        assert res["effective_mode"] == "design"
        assert res["fell_back_to_append"] is False
        assert res["fingerprint"] not in all_seen_fps
        all_seen_fps.add(res["fingerprint"])

    for i in range(2):
        res = gui_backend.cmd_instant_rag_pick({"mode": "design", "active_file": active})
        assert not res["exhausted"]
        assert res["effective_mode"] == "append"
        assert res["fell_back_to_append"] is True
        assert res["fingerprint"] not in all_seen_fps
        all_seen_fps.add(res["fingerprint"])

    # 3. Generate has 2 blocks -> first 2 are generate, 3rd pulls last (5th) append, 4th is exhausted
    for i in range(2):
        res = gui_backend.cmd_instant_rag_pick({"mode": "generate", "active_file": active})
        assert not res["exhausted"]
        assert res["effective_mode"] == "generate"
        assert res["fingerprint"] not in all_seen_fps
        all_seen_fps.add(res["fingerprint"])

    last_append = gui_backend.cmd_instant_rag_pick({"mode": "generate", "active_file": active})
    assert not last_append["exhausted"]
    assert last_append["effective_mode"] == "append"
    assert last_append["fell_back_to_append"] is True
    assert last_append["fingerprint"] not in all_seen_fps
    all_seen_fps.add(last_append["fingerprint"])

    # Total unique blocks across all 4 KBs = 5 + 3 + 2 + 2 = 12
    assert len(all_seen_fps) == 12

    exhausted = gui_backend.cmd_instant_rag_pick({"mode": "generate", "active_file": active})
    assert exhausted["exhausted"] is True
    assert exhausted["code"] == ""


def test_validation_failure_retries_same_use_case_and_records_dirty_rag(tmp_path, monkeypatch):
    """When a picked block fails Validation Server checks:
    - It is recorded in .pending_dirty_rag_blocks.json
    - Another block from the SAME use case is chosen immediately
    - If all blocks in that use case fail, it falls back to Append and validates that.
    """
    _setup_synthetic_kbs(tmp_path, monkeypatch)
    active = str(tmp_path / "live_retry.scd")

    # Simulate validation server: only Compose Movement #3 passes among compose blocks
    def fake_val_server(code: str):
        if "SinOsc.ar(330" in code or "appTex" in code:
            return True, ""
        return False, "__VAL_ERROR__: Message 'badUGen' not understood"

    def simulate_instant_trigger(mode: str):
        tried = []
        retries = 0
        while retries < 25:
            pick = gui_backend.cmd_instant_rag_pick({
                "mode": mode,
                "active_file": active,
                "exclude_fingerprints": tried,
            })
            if pick["exhausted"] or not pick["code"]:
                return None, retries
            ok, err = fake_val_server(pick["code"])
            if ok:
                return pick, retries
            gui_backend.cmd_record_dirty_rag({
                "mode": pick["effective_mode"],
                "requested_mode": mode,
                "fingerprint": pick["fingerprint"],
                "source_file": pick["source_file"],
                "header_preview": pick["header_preview"],
                "error": err,
                "code": pick["code"],
                "raw_section": pick["raw_section"],
                "active_file": active,
            })
            tried.append(pick["fingerprint"])
            retries += 1
        return None, retries

    # First compose trigger must eventually land on the valid Compose #3 (never falling back to append yet)
    winner, retries = simulate_instant_trigger("compose")
    assert winner is not None
    assert winner["effective_mode"] == "compose"
    assert "SinOsc.ar(330" in winner["code"]

    # Second compose trigger: all remaining compose blocks fail validation -> must fall back to append!
    winner2, retries2 = simulate_instant_trigger("compose")
    assert winner2 is not None
    assert winner2["effective_mode"] == "append"
    assert winner2["fell_back_to_append"] is True

    # Verify failed compose blocks (Compose #1 and #2) are pending in .pending_dirty_rag_blocks.json
    pending_path = Path(gui_backend._pending_dirty_rag_path())
    assert pending_path.exists()
    pending = json.loads(pending_path.read_text(encoding="utf-8"))
    assert len(pending) == 2
    assert all(p["mode"] == "compose" for p in pending)
    assert all("badUGen" in p["error"] for p in pending)


def test_dirty_rag_shutdown_user_choice_skip_vs_label_and_future_skip(tmp_path, monkeypatch):
    """End-of-performance Dirty RAG choice:
    - Skip (process_dirty_rag_blocks=False): cleans up pending file and writes NO dirty_rag files.
    - Label Selected: writes ONLY selected blocks to dirty_rag/dirty-failsafe-<mode>.scd,
      deduplicates, keeps them out of ChromaDB, and skips them automatically in future sessions.
    """
    kb_dir, dirty_dir, logs_dir = _setup_synthetic_kbs(tmp_path, monkeypatch)
    monkeypatch.setattr(utils, "finalize_session_log", lambda *a, **kw: "session.md")
    active = str(tmp_path / "set1.scd")

    # Pick 2 compose blocks and flag both as dirty
    p1 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": active})
    p2 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": active})
    for p in (p1, p2):
        gui_backend.cmd_record_dirty_rag({
            "mode": "compose",
            "fingerprint": p["fingerprint"],
            "source_file": p["source_file"],
            "header_preview": p["header_preview"],
            "error": "__VAL_ERROR__: syntax error",
            "code": p["code"],
            "active_file": active,
        })

    # Case 1: User clicks Skip
    res_skip = gui_backend.cmd_save_session_log({
        "process_fixes": False,
        "process_rag_blocks": False,
        "process_dirty_rag_blocks": False,
        "sync_to_docs": False,
    })
    assert res_skip["dirty_rag_summary"]["labeled"] == 0
    assert not Path(gui_backend._pending_dirty_rag_path()).exists()
    assert not (dirty_dir / "dirty-failsafe-compose.scd").exists()

    # Case 2: Re-record both, user selects ONLY p1 to label
    for p in (p1, p2):
        gui_backend.cmd_record_dirty_rag({
            "mode": "compose",
            "fingerprint": p["fingerprint"],
            "source_file": p["source_file"],
            "header_preview": p["header_preview"],
            "error": "__VAL_ERROR__: syntax error",
            "code": p["code"],
            "active_file": active,
        })

    res_label = gui_backend.cmd_save_session_log({
        "process_fixes": False,
        "process_rag_blocks": False,
        "process_dirty_rag_blocks": True,
        "selected_dirty_rag_fingerprints": [p1["fingerprint"]],
        "sync_to_docs": False,
    })
    assert res_label["dirty_rag_summary"]["labeled"] == 1
    dirty_file = dirty_dir / "dirty-failsafe-compose.scd"
    assert dirty_file.exists()
    dirty_text = dirty_file.read_text(encoding="utf-8")
    assert p1["fingerprint"] in dirty_text
    assert p2["fingerprint"] not in dirty_text

    # Verify ChromaDB loader ignores dirty_rag (lives outside CONTEXT_FOLDER) AND ignores dirty-* even if placed inside
    (kb_dir / "dirty-should-never-load.scd").write_text(dirty_text, encoding="utf-8")
    loaded_docs = rag_engine.load_documents(str(kb_dir), "scd", "knowledge-base")
    loaded_names = {d.metadata["filename"] for d in loaded_docs}
    assert "dirty-should-never-load.scd" not in loaded_names

    # Case 3: New performance session -> p1 must be skipped automatically, leaving only 2 compose blocks
    new_session = str(tmp_path / "set2.scd")
    picked_in_new = []
    for _ in range(3):
        r = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": new_session})
        picked_in_new.append(r)
    compose_picks = [r for r in picked_in_new if r["effective_mode"] == "compose"]
    append_fallbacks = [r for r in picked_in_new if r["fell_back_to_append"]]
    assert len(compose_picks) == 2
    assert len(append_fallbacks) == 1
    assert all(r["fingerprint"] != p1["fingerprint"] for r in compose_picks)


def test_real_kb_stress_latency_and_zero_repeats():
    """Stress test against the REAL on-disk failsafe-*.scd KBs:
    200 rapid triggers across all 4 modes -> warm p95 latency < 5 ms and zero repeated fingerprints.
    """
    kb_dir = SC_GEN_RAG_DIR / "knowledge_base"
    if not (kb_dir / "failsafe-append.scd").exists():
        pytest.skip("Real knowledge_base/failsafe-append.scd not found")

    orig_ctx = config.CONTEXT_FOLDER
    config.CONTEXT_FOLDER = str(kb_dir)
    try:
        with gui_backend._failsafe_section_cache_lock:
            gui_backend._failsafe_section_cache.clear()
            gui_backend._known_dirty_fp_cache.clear()
        state_key = "__stress_real_kb_session__"
        gui_backend._clear_used_failsafes(state_key)
        gui_backend._clear_dirty_failsafes(state_key)

        modes = ["append", "compose", "design", "generate"]
        # Cold warm-up (1 pick per mode)
        seen_fps = set()
        cold_ms = {}
        for m in modes:
            t0 = time.perf_counter()
            r = gui_backend.cmd_instant_rag_pick({
                "mode": m,
                "active_file": state_key,
                "skip_known_dirty": False,
            })
            cold_ms[m] = (time.perf_counter() - t0) * 1000.0
            assert not r["exhausted"], f"Real KB for {m} should have at least 1 block"
            assert r["fingerprint"] not in seen_fps
            seen_fps.add(r["fingerprint"])

        # Burst of 200 warm rapid triggers across all 4 modes
        warm_latencies_ms = []
        non_exhausted_count = 0
        for i in range(200):
            m = modes[i % len(modes)]
            t0 = time.perf_counter()
            r = gui_backend.cmd_instant_rag_pick({
                "mode": m,
                "active_file": state_key,
                "skip_known_dirty": False,
            })
            elapsed_ms = (time.perf_counter() - t0) * 1000.0
            warm_latencies_ms.append(elapsed_ms)
            if not r["exhausted"]:
                non_exhausted_count += 1
                assert r["fingerprint"] not in seen_fps, f"Duplicate fingerprint returned on trigger #{i}!"
                seen_fps.add(r["fingerprint"])

        warm_latencies_ms.sort()
        p50 = statistics.median(warm_latencies_ms)
        p95 = warm_latencies_ms[int(len(warm_latencies_ms) * 0.95)]
        p_max = warm_latencies_ms[-1]
        print(
            f"\n[STRESS REAL KB] cold_ms={ {k: round(v, 1) for k, v in cold_ms.items()} } | "
            f"warm_200: p50={p50:.3f}ms, p95={p95:.3f}ms, max={p_max:.3f}ms | "
            f"unique_blocks={len(seen_fps)}"
        )
        assert non_exhausted_count >= 10
        assert p95 < 5.0, f"Warm instant pick p95 too slow: {p95:.3f}ms"
    finally:
        config.CONTEXT_FOLDER = orig_ctx
        gui_backend._clear_used_failsafes("__stress_real_kb_session__")


def test_concurrent_burst_instant_triggers_thread_safety(tmp_path, monkeypatch):
    """Fire 16 concurrent instant_rag_pick threads simultaneously; verify zero duplicate blocks,
    zero exceptions, and exact conservation of the 12 synthetic KB blocks."""
    _setup_synthetic_kbs(tmp_path, monkeypatch)
    active = str(tmp_path / "concurrent_perf.scd")
    # Pre-warm caches
    for m in ("append", "compose", "design", "generate"):
        gui_backend._load_failsafe_sections_cached(m)

    results = []
    errors = []
    barrier = threading.Barrier(16)

    def worker(idx: int):
        try:
            mode = ["append", "compose", "design", "generate"][idx % 4]
            barrier.wait(timeout=5.0)
            t0 = time.perf_counter()
            res = gui_backend.cmd_instant_rag_pick({"mode": mode, "active_file": active})
            dt_ms = (time.perf_counter() - t0) * 1000.0
            results.append((res, dt_ms))
        except Exception as exc:
            errors.append(exc)

    threads = [threading.Thread(target=worker, args=(i,)) for i in range(16)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(timeout=10.0)

    assert not errors, f"Concurrent errors: {errors}"
    assert len(results) == 16
    picked_fps = [r["fingerprint"] for r, _ in results if not r["exhausted"]]
    exhausted_count = sum(1 for r, _ in results if r["exhausted"])
    # Exactly 12 unique blocks in synthetic KB, so 12 unique picks + 4 exhausted
    assert len(picked_fps) == 12
    assert len(set(picked_fps)) == 12, "Race condition produced duplicate failsafe block!"
    assert exhausted_count == 4
    max_ms = max(dt for _, dt in results)
    assert max_ms < 50.0, f"Concurrent pick took {max_ms:.2f}ms"


def test_cpp_and_backend_contract_wiring():
    """Verify C++ UI + backend daemon control-command contracts are cleanly wired."""
    hpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.hpp").read_text(encoding="utf-8")
    cpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp").read_text(encoding="utf-8")
    py = (SC_GEN_RAG_DIR / "gui_backend.py").read_text(encoding="utf-8")

    # Backend control_commands include instant_rag_pick, record_dirty_rag, reset_composition_state
    assert '"instant_rag_pick"' in py
    assert '"record_dirty_rag"' in py
    assert "process_dirty_rag_blocks" in py

    # C++ declares priority side-channel and instant RAG queue
    assert "runPriorityBackendCommand" in hpp
    assert "mXInstantRagQueue" in hpp
    assert "runInstantRagTrigger" in hpp

    # C++ wires validation gate, dirty RAG recording, same-use-case retry, and shutdown dialog
    assert 'runPriorityBackendCommand("instant_rag_pick"' in cpp
    assert "validateCodeOnParallelServer(code, effectiveMode" in cpp
    assert 'runPriorityBackendCommand("record_dirty_rag"' in cpp
    assert "runInstantRagTrigger(mode, triggeredAtMs, attempt + 1" in cpp
    assert "Label Dirty RAG Blocks" in cpp
    assert 'data["process_dirty_rag_blocks"] = processDirtyRagBlocks;' in cpp
    assert "const int settleDelayMs = ranResetScript ? 300 : 0;" in cpp
    assert "mXLastSentPrompt" in hpp
    assert 'data["prompt"] = mXLastSentPrompt.trimmed();' in cpp


def test_last_prompt_rag_ranked_walk_and_random_when_no_prompt(tmp_path, monkeypatch):
    """Verify:
    1. When NO prompt has been sent before, instant trigger selects randomly (`random_no_prompt`).
    2. When a prompt HAS been sent (explicitly or remembered in session), instant trigger selects
       RAG rank #1 -> #2 -> #3 in strict rank order without repeating.
    3. When the primary mode's RAG candidates are exhausted, Append fallback ALSO ranks by the last prompt.
    """
    kb_dir, _, _ = _setup_synthetic_kbs(tmp_path, monkeypatch)

    # Write themed compose & append sections with clear distinct keywords
    compose_themed = (
        _make_scd_section("Metallic Bell Resonance", "Ndef(\\masterMix, { Klank.ar(`[[800, 1200], nil, [1, 1]], Impulse.ar(1))!2 }).play;")
        + _make_scd_section("Ocean Storm Wind Drone", "Ndef(\\masterMix, { LPF.ar(PinkNoise.ar(0.2), 400)!2 }).play;")
        + _make_scd_section("Sub Bass Pulse", "Ndef(\\masterMix, { SinOsc.ar(55, 0, 0.2)!2 }).play;")
    )
    (kb_dir / "failsafe-compose.scd").write_text(compose_themed, encoding="utf-8")

    append_themed = (
        _make_scd_section("Quiet Ambient Pad", "Ndef(\\appPad, { SinOsc.ar(300, 0, 0.05)!2 }).play;")
        + _make_scd_section("Metallic Chime Shimmer", "Ndef(\\appBell, { Ringz.ar(Dust.ar(2), 1400, 0.8, 0.1)!2 }).play;")
    )
    (kb_dir / "failsafe-append.scd").write_text(append_themed, encoding="utf-8")

    with gui_backend._failsafe_section_cache_lock:
        gui_backend._failsafe_section_cache.clear()
        gui_backend._instant_rag_rank_cache.clear()

    # Mock ChromaDB ranked docs to return deterministic semantic order for "bronze bell"
    class _FakeDoc:
        def __init__(self, text):
            self.page_content = text

    def _fake_ranked_docs(query, mode, k=25):
        if mode == "compose" and ("bell" in query.lower() or "sino" in query.lower()):
            return [
                _FakeDoc("Metallic Bell Resonance\nNdef(\\masterMix, { Klank.ar"),
                _FakeDoc("Sub Bass Pulse\nNdef(\\masterMix, { SinOsc.ar(55"),
                _FakeDoc("Ocean Storm Wind Drone\nNdef(\\masterMix, { LPF.ar(PinkNoise"),
            ]
        if mode == "append" and ("bell" in query.lower() or "sino" in query.lower()):
            return [
                _FakeDoc("Metallic Chime Shimmer\nNdef(\\appBell, { Ringz.ar"),
                _FakeDoc("Quiet Ambient Pad\nNdef(\\appPad, { SinOsc.ar(300"),
            ]
        return []

    monkeypatch.setattr(rag_engine, "get_ranked_failsafe_docs", _fake_ranked_docs)

    # 1. Fresh session with NO prior prompt -> random_no_prompt
    fresh_file = str(tmp_path / "no_prompt_yet.scd")
    r0 = gui_backend.cmd_instant_rag_pick({"mode": "design", "active_file": fresh_file})
    assert not r0["exhausted"]
    assert r0["selection_strategy"] == "random_no_prompt"
    assert r0["rag_rank"] == 0

    # 2. Session with a remembered last prompt ("sino de bronze")
    prompt_file = str(tmp_path / "prompted_perf.scd")
    gui_backend._record_last_sent_prompt(prompt_file, "sino de bronze metálico")

    # 1st trigger -> Rank #1 (Metallic Bell Resonance)
    r1 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": prompt_file})
    assert r1["selection_strategy"] == "rag_ranked"
    assert r1["rag_rank"] == 1
    assert "Klank.ar" in r1["code"]

    # 2nd trigger (same last prompt, #1 already used!) -> automatically promotes to Rank #2 (Sub Bass Pulse)
    r2 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": prompt_file})
    assert r2["selection_strategy"] == "rag_ranked"
    assert r2["rag_rank"] == 2
    assert "SinOsc.ar(55" in r2["code"]
    assert r2["fingerprint"] != r1["fingerprint"]

    # 3rd trigger -> Rank #3 (Ocean Storm Wind Drone)
    r3 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": prompt_file})
    assert r3["selection_strategy"] == "rag_ranked"
    assert r3["rag_rank"] == 3
    assert "PinkNoise" in r3["code"]

    # 4th trigger -> compose exhausted -> falls back to Append, STILL ranked by last prompt (Metallic Chime Shimmer first!)
    r4 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": prompt_file})
    assert r4["fell_back_to_append"] is True
    assert r4["effective_mode"] == "append"
    assert r4["selection_strategy"] == "rag_ranked"
    assert r4["rag_rank"] == 1
    assert "Ringz.ar" in r4["code"]

    # 5th trigger -> Append Rank #2 (Quiet Ambient Pad)
    r5 = gui_backend.cmd_instant_rag_pick({"mode": "compose", "active_file": prompt_file})
    assert r5["fell_back_to_append"] is True
    assert r5["rag_rank"] == 2
    assert "appPad" in r5["code"]

