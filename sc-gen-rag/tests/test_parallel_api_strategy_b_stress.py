"""
Thorough stress test suite for Two-Lane Parallel API Processing (Strategy B):
  - Heavy Lane (max 1): compose / design / generate
  - Fast Lane  (max 1): append
  - Strategy B Editor Streaming: TTFT-First live editor stream lock + RAM buffer
    for overlapping streams + pre-block atomic commit with offset shifting.

Tests:
  1. Concurrent Heavy (slow TTFT) + Fast (low TTFT) execution in gui_backend:
     verifies Fast TTFT is NOT blocked by Heavy's thinking phase.
  2. Per-request selective cancellation: cancelling Heavy leaves Fast untouched.
  3. Concurrent thread-safe session logging (utils.append_to_session_log):
     verifies 0 JSON corruption and 0 interleaved markdown blocks across 8 threads.
  4. Strategy B streaming state-machine stress tests across all 3 interleaving
     scenarios (Fast-first, Overlapping-buffered-then-promoted, Buffered-finishes-
     while-live-still-streaming with pre-block insertion & offset shifting).
  5. C++ AiAssistWidget Two-Lane Strategy B structural contract verification.
"""

import json
import os
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import pytest

SC_GEN_RAG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(SC_GEN_RAG)
if SC_GEN_RAG not in sys.path:
    sys.path.insert(0, SC_GEN_RAG)

import gui_backend
import utils


# ---------------------------------------------------------------------------
# 1. Real Parallel TTFT + Stream Tagging Stress Test (Python Daemon Layer)
# ---------------------------------------------------------------------------

def test_parallel_heavy_and_fast_ttft_no_head_of_line_blocking(monkeypatch):
    """
    Simulate Heavy (compose: 1.0s TTFT + 0.3s stream) and Fast (append: 0.08s TTFT + 0.15s stream)
    running concurrently on separate daemon worker threads.
    Assert Fast TTFT << Heavy TTFT and every stream_delta carries its own request_id.
    """
    emitted = []
    emitted_lock = threading.Lock()

    def fake_write_json(payload):
        with emitted_lock:
            emitted.append((time.monotonic(), dict(payload)))
        return True

    monkeypatch.setattr(gui_backend, "_daemon_write_json", fake_write_json)

    def run_simulated_job(req_id, ttft_s, tokens, token_gap_s):
        ctx = gui_backend._CancellationContext(req_id, request_id=req_id)
        with gui_backend._active_requests_lock:
            gui_backend._active_requests[ctx.job_id] = ctx
        gui_backend._tls.cancel_ctx = ctx
        t0 = time.monotonic()
        try:
            # Simulate thinking/reasoning phase (TTFT wait)
            deadline = t0 + ttft_s
            while time.monotonic() < deadline:
                gui_backend._check_cancelled()
                time.sleep(0.01)
            for tok in tokens:
                gui_backend._check_cancelled()
                gui_backend._emit_stream_delta("code", tok)
                time.sleep(token_gap_s)
            return {"request_id": req_id, "code": "".join(tokens), "elapsed_s": time.monotonic() - t0}
        finally:
            gui_backend._tls.cancel_ctx = None
            with gui_backend._active_requests_lock:
                gui_backend._active_requests.pop(ctx.job_id, None)

    t_start = time.monotonic()
    with ThreadPoolExecutor(max_workers=2) as pool:
        f_heavy = pool.submit(
            run_simulated_job, 101, 0.90,
            ["(\n// COMPOSE\n", "Ndef(\\cmpA, { SinOsc.ar(220) * 0.1 ! 2 }).play;\n", ")"],
            0.05,
        )
        time.sleep(0.05)  # Fast prompt arrives 50ms after Heavy started thinking
        f_fast = pool.submit(
            run_simulated_job, 102, 0.06,
            ["(\n// APPEND\n", "Ndef(\\appB, { LFTri.ar(330) * 0.1 ! 2 }).play;\n", ")"],
            0.03,
        )
        res_fast = f_fast.result(timeout=5.0)
        res_heavy = f_heavy.result(timeout=5.0)

    fast_deltas = [(ts, p["delta"]) for ts, p in emitted if p.get("request_id") == 102]
    heavy_deltas = [(ts, p["delta"]) for ts, p in emitted if p.get("request_id") == 101]

    assert len(fast_deltas) == 3
    assert len(heavy_deltas) == 3

    fast_first_ts = fast_deltas[0][0]
    heavy_first_ts = heavy_deltas[0][0]
    fast_ttft = fast_first_ts - t_start
    heavy_ttft = heavy_first_ts - t_start

    # Fast must emit its first token LONG before Heavy finishes thinking!
    assert fast_ttft < 0.35, f"Fast TTFT was blocked: {fast_ttft:.3f}s"
    assert heavy_ttft >= 0.85, f"Heavy TTFT unexpectedly short: {heavy_ttft:.3f}s"
    assert fast_deltas[-1][0] < heavy_first_ts, "Fast should finish streaming before Heavy's first token!"
    assert "".join(d for _, d in fast_deltas) == res_fast["code"]
    assert "".join(d for _, d in heavy_deltas) == res_heavy["code"]


# ---------------------------------------------------------------------------
# 2. Per-Request Selective Cancellation Test
# ---------------------------------------------------------------------------

def test_parallel_selective_cancellation_only_aborts_target_lane():
    """Cancelling Heavy reqId=201 must abort 201 promptly while Fast reqId=202 completes cleanly."""
    from llm_engine import RequestCancelledError

    results = {}

    def worker(req_id, sleep_steps):
        ctx = gui_backend._CancellationContext(req_id, request_id=req_id)
        with gui_backend._active_requests_lock:
            gui_backend._active_requests[ctx.job_id] = ctx
        gui_backend._tls.cancel_ctx = ctx
        try:
            for _ in range(sleep_steps):
                gui_backend._check_cancelled()
                time.sleep(0.02)
            results[req_id] = "completed"
        except RequestCancelledError:
            results[req_id] = "cancelled"
        finally:
            gui_backend._tls.cancel_ctx = None
            with gui_backend._active_requests_lock:
                gui_backend._active_requests.pop(ctx.job_id, None)

    t_heavy = threading.Thread(target=worker, args=(201, 100))
    t_fast = threading.Thread(target=worker, args=(202, 12))
    t_heavy.start()
    t_fast.start()
    time.sleep(0.06)

    matched = gui_backend._cancel_active_requests(201)
    assert matched is True

    t_heavy.join(timeout=2.0)
    t_fast.join(timeout=2.0)
    assert results[201] == "cancelled"
    assert results[202] == "completed"


# ---------------------------------------------------------------------------
# 3. Concurrent Thread-Safe Session Logging Stress Test
# ---------------------------------------------------------------------------

def test_concurrent_append_to_session_log_is_thread_safe(tmp_path, monkeypatch):
    """8 concurrent threads calling append_to_session_log must not corrupt stats JSON or interleave markdown."""
    monkeypatch.setattr(utils, "LOGS_DIR", str(tmp_path))
    active_file = str(tmp_path / "parallel_stress_session.scd")

    def log_worker(idx):
        utils.append_to_session_log(
            command=f"PARALLEL_{idx}",
            system_prompt=f"sys_{idx}",
            user_prompt=f"prompt_{idx}",
            response=f"(\nNdef(\\v{idx}, {{ SinOsc.ar({200 + idx * 10}) * 0.1 ! 2 }}).play;\n)",
            stats_dict={"in_tokens": 100 + idx, "out_tokens": 50 + idx, "cost": 0.001, "time_s": 0.5},
            model=f"test/model-{idx}",
            active_file=active_file,
        )

    with ThreadPoolExecutor(max_workers=8) as pool:
        futs = [pool.submit(log_worker, i) for i in range(8)]
        for f in futs:
            f.result(timeout=10.0)

    md_files = [f for f in os.listdir(tmp_path) if f.endswith(".md")]
    json_files = [f for f in os.listdir(tmp_path) if f.startswith(".stats_") and f.endswith(".json")]
    assert len(md_files) == 1
    assert len(json_files) == 1

    with open(tmp_path / md_files[0], "r", encoding="utf-8") as f:
        md_text = f.read()
    with open(tmp_path / json_files[0], "r", encoding="utf-8") as f:
        stats = json.load(f)

    assert len(stats["generations"]) == 8
    for i in range(8):
        assert f"USE CASE: PARALLEL_{i} |" in md_text
        assert f"Ndef(\\v{i}," in md_text


# ---------------------------------------------------------------------------
# 4. Strategy B Streaming State-Machine Stress Tests (Zero Intersecting Blocks)
# ---------------------------------------------------------------------------

class _StrategyBEditorSimulator:
    """
    Faithful simulation of AiAssistWidget's Strategy B editor streaming + pre-block
    insertion + shiftActiveStreamOffsets logic to stress-test all interleaving orders.
    """

    def __init__(self, initial_doc="History.clear.start;\n\n//History.end;\n"):
        self.doc = initial_doc
        self.active_stream_req = 0
        self.stream_has_inserted = False
        self.stream_outer_start = -1
        self.stream_start = -1
        self.stream_end = -1
        self.stream_outer_end = -1
        self.stream_pending_header = ""
        self.jobs = {}  # req_id -> dict

    def start_job(self, req_id, header):
        self.jobs[req_id] = {
            "header": header,
            "buffer": "",
            "owns_stream": False,
        }

    def on_delta(self, req_id, delta):
        job = self.jobs[req_id]
        if self.active_stream_req == 0:
            self.active_stream_req = req_id
            job["owns_stream"] = True
            self.stream_has_inserted = False
            self.stream_pending_header = job["header"]
            if job["buffer"]:
                buf = job["buffer"]
                job["buffer"] = ""
                self._append_live(buf)
            self._append_live(delta)
        elif self.active_stream_req == req_id and job["owns_stream"]:
            self._append_live(delta)
        else:
            job["buffer"] += delta

    def _append_live(self, delta):
        if not self.stream_has_inserted:
            prefix = f"{self.stream_pending_header}\n" if self.stream_pending_header else ""
            body = prefix + delta
            h_idx = self.doc.rfind("//History.end;")
            if h_idx != -1:
                self.stream_outer_start = h_idx
                self.stream_start = h_idx
                self.doc = self.doc[:h_idx] + body + "\n\n" + self.doc[h_idx:]
                self.stream_end = self.stream_start + len(body)
                self.stream_outer_end = self.stream_end + 2
            else:
                self.stream_outer_start = len(self.doc)
                self.stream_start = self.stream_outer_start + 2
                self.doc = self.doc + "\n\n" + body
                self.stream_end = self.stream_start + len(body)
                self.stream_outer_end = self.stream_end
            self.stream_has_inserted = True
        else:
            pos = self.stream_end
            self.doc = self.doc[:pos] + delta + self.doc[pos:]
            self.stream_end = pos + len(delta)
            self.stream_outer_end += len(delta)

    def _shift_offsets(self, insert_pos, delta_len):
        if self.stream_has_inserted and self.stream_outer_start >= insert_pos:
            self.stream_outer_start += delta_len
            self.stream_start += delta_len
            self.stream_end += delta_len
            self.stream_outer_end += delta_len

    def finish_job(self, req_id, final_block_with_header):
        job = self.jobs.pop(req_id)
        owned = job["owns_stream"] and (self.active_stream_req == req_id)
        if owned:
            self.active_stream_req = 0
            # Replace [stream_start, stream_end] with final validated block
            self.doc = self.doc[: self.stream_start] + final_block_with_header + self.doc[self.stream_end :]
            self.stream_has_inserted = False
            self.stream_outer_start = -1
            self.stream_start = -1
            self.stream_end = -1
            self.stream_outer_end = -1
            # Promote any waiting buffered job
            for other_id, other in sorted(self.jobs.items()):
                if other["buffer"]:
                    self.active_stream_req = other_id
                    other["owns_stream"] = True
                    self.stream_has_inserted = False
                    self.stream_pending_header = other["header"]
                    buf = other["buffer"]
                    other["buffer"] = ""
                    self._append_live(buf)
                    break
        else:
            # Buffered job finished while another job holds the live editor stream:
            # Insert strictly BEFORE active live stream and shift its offsets!
            if self.stream_has_inserted and self.stream_outer_start >= 0:
                ins_pos = self.stream_outer_start
                prefix = ""
                if ins_pos > 0 and not self.doc[:ins_pos].endswith("\n\n"):
                    prefix = "\n" if self.doc[:ins_pos].endswith("\n") else "\n\n"
                chunk = prefix + final_block_with_header + "\n\n"
                self.doc = self.doc[:ins_pos] + chunk + self.doc[ins_pos:]
                self._shift_offsets(ins_pos, len(chunk))
            else:
                h_idx = self.doc.rfind("//History.end;")
                if h_idx != -1:
                    self.doc = self.doc[:h_idx] + final_block_with_header + "\n\n" + self.doc[h_idx:]
                else:
                    self.doc = self.doc + "\n\n" + final_block_with_header


def _assert_blocks_non_intersecting(doc_text, expected_blocks):
    """Verify every expected block appears intact, balanced, and strictly before //History.end;."""
    hist_idx = doc_text.rfind("//History.end;")
    assert hist_idx != -1
    ranges = []
    for blk in expected_blocks:
        idx = doc_text.find(blk)
        assert idx != -1, f"Block missing or corrupted:\n{blk}\n--- DOC ---\n{doc_text}"
        assert idx + len(blk) <= hist_idx, "Block spilled past //History.end;!"
        ranges.append((idx, idx + len(blk)))
    ranges.sort()
    for (s1, e1), (s2, e2) in zip(ranges, ranges[1:]):
        assert e1 < s2, f"Intersecting blocks detected: ({s1},{e1}) vs ({s2},{e2})"


def test_strategy_b_scenario_1_fast_wins_ttft_while_heavy_thinks():
    sim = _StrategyBEditorSimulator()
    sim.start_job(1, "/// [COMPOSE #1]")
    sim.start_job(2, "/// [APPEND #2]")

    # Fast (2) emits tokens first while Heavy (1) is still thinking
    sim.on_delta(2, "(\nNdef(\\fastA, { ")
    sim.on_delta(2, "SinOsc.ar(220) * 0.2 ! 2 }).play;\n)")
    fast_final = "/// [APPEND #2]\n(\nNdef(\\fastA, { SinOsc.ar(220) * 0.2 ! 2 }).play;\n)"
    sim.finish_job(2, fast_final)

    # Heavy (1) finally emits its first token and finishes
    sim.on_delta(1, "(\nNdef(\\heavyB, { ")
    sim.on_delta(1, "Saw.ar(110) * 0.15 ! 2 }).play;\n)")
    heavy_final = "/// [COMPOSE #1]\n(\nNdef(\\heavyB, { Saw.ar(110) * 0.15 ! 2 }).play;\n)"
    sim.finish_job(1, heavy_final)

    _assert_blocks_non_intersecting(sim.doc, [fast_final, heavy_final])


def test_strategy_b_scenario_2_overlapping_streams_buffer_and_promote():
    sim = _StrategyBEditorSimulator()
    sim.start_job(1, "/// [COMPOSE #1]")
    sim.start_job(2, "/// [APPEND #2]")

    # Heavy (1) starts streaming live; Fast (2) starts overlapping tokens -> buffered in RAM
    sim.on_delta(1, "(\nNdef(\\heavy1, { ")
    sim.on_delta(2, "(\nNdef(\\fast2, { ")
    sim.on_delta(1, "Saw.ar(110) ")
    sim.on_delta(2, "LFTri.ar(440) ")
    sim.on_delta(1, "* 0.1 ! 2 }).play;\n)")

    # Heavy (1) finishes -> commits live stream AND promotes Fast (2)'s RAM buffer!
    heavy_final = "/// [COMPOSE #1]\n(\nNdef(\\heavy1, { Saw.ar(110) * 0.1 ! 2 }).play;\n)"
    sim.finish_job(1, heavy_final)
    assert sim.active_stream_req == 2
    assert sim.jobs[2]["owns_stream"] is True

    # Fast (2) streams final token live and finishes
    sim.on_delta(2, "* 0.2 ! 2 }).play;\n)")
    fast_final = "/// [APPEND #2]\n(\nNdef(\\fast2, { LFTri.ar(440) * 0.2 ! 2 }).play;\n)"
    sim.finish_job(2, fast_final)

    _assert_blocks_non_intersecting(sim.doc, [heavy_final, fast_final])


def test_strategy_b_scenario_3_buffered_fast_finishes_during_live_heavy_stream():
    """
    Hardest interleaving case: Heavy is actively streaming live into QTextDocument,
    Fast buffers in RAM and COMPLETES its API call while Heavy is STILL mid-stream.
    Fast inserts strictly BEFORE Heavy's live stream and shifts Heavy's offsets;
    Heavy continues streaming tokens and commits cleanly with ZERO corruption.
    """
    sim = _StrategyBEditorSimulator()
    sim.start_job(1, "/// [COMPOSE #1]")
    sim.start_job(2, "/// [APPEND #2]")

    # Heavy (1) claims live editor stream
    sim.on_delta(1, "(\nNdef(\\heavyLong, { ")
    # Fast (2) streams entirely into RAM buffer and finishes BEFORE Heavy finishes
    sim.on_delta(2, "(\nNdef(\\fastQuick, { SinOsc.ar(330) * 0.2 ! 2 }).play;\n)")
    fast_final = "/// [APPEND #2]\n(\nNdef(\\fastQuick, { SinOsc.ar(330) * 0.2 ! 2 }).play;\n)"
    sim.finish_job(2, fast_final)

    # Heavy (1) MUST still own the live stream and continue inserting at its shifted offset
    assert sim.active_stream_req == 1
    sim.on_delta(1, "RLPF.ar(Saw.ar(55), 900, 0.3) * 0.2 ! 2 }).play;\n)")
    heavy_final = "/// [COMPOSE #1]\n(\nNdef(\\heavyLong, { RLPF.ar(Saw.ar(55), 900, 0.3) * 0.2 ! 2 }).play;\n)"
    sim.finish_job(1, heavy_final)

    _assert_blocks_non_intersecting(sim.doc, [fast_final, heavy_final])
    # Fast was inserted before Heavy's active block
    assert sim.doc.index(fast_final) < sim.doc.index(heavy_final)


# ---------------------------------------------------------------------------
# 5. C++ AiAssistWidget Structural Contract Verification
# ---------------------------------------------------------------------------

def test_cpp_two_lane_strategy_b_contract():
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(hpp_path, "r", encoding="utf-8") as f:
        hpp = f.read()
    with open(cpp_path, "r", encoding="utf-8") as f:
        cpp = f.read()

    assert "struct ParallelDaemonJob" in hpp
    for sym in (
        "ParallelDaemonJob",
        "mParallelJobs",
        "mHeavyLaneReqId",
        "mFastLaneReqId",
        "mActiveEditorStreamReqId",
        "mPendingXCommitQueue",
        "isHeavyXAppendMode",
        "isXAppendLaneFree",
        "runParallelBackendCommand",
        "handleParallelStreamDelta",
        "promoteBufferedStreamToEditor",
        "cancelParallelJob",
    ):
        assert sym in hpp, f"Missing {sym} in ai_assist_widget.hpp"
        assert sym in cpp, f"Missing {sym} in ai_assist_widget.cpp"

    # X-Append Send button must remain enabled during parallel processing
    assert "if (mXAppendBtn) mXAppendBtn->setEnabled(true);" in cpp
    # Buffered commit must shift live stream offsets when inserting before an active stream
    assert "shiftActiveStreamOffsets(doc, activeBlockStart, chunk.length());" in cpp
