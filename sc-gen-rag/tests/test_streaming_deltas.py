"""Unit tests for cosmetic token streaming in llm_engine and gui_backend."""

import json
import os
import sys
import threading

import pytest

SC_GEN_RAG_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

from llm_engine import _StreamFenceFilter, strip_code_fences


def test_stream_fence_filter_strips_opening_fence():
    chunks = []
    flt = _StreamFenceFilter(chunks.append)
    flt.feed("```supercollider\n")
    flt.feed("Ndef(\\a, { SinOsc.ar(220) }).play;\n")
    flt.feed("```")
    flt.flush()
    assert "".join(chunks).startswith("Ndef(\\a")
    assert "```supercollider" not in "".join(chunks)


def test_stream_fence_filter_plain_text_passes_through():
    chunks = []
    flt = _StreamFenceFilter(chunks.append)
    flt.feed("1. Intro\n")
    flt.feed("2. Pad")
    flt.flush()
    assert "".join(chunks) == "1. Intro\n2. Pad"


def test_plan_streams_only_when_not_cross_append(monkeypatch):
    import io
    import gui_backend

    buf = io.StringIO()
    monkeypatch.setattr(gui_backend, "_daemon_stdout", buf)

    class StreamMockLLM:
        def __init__(self, provider, model_name):
            pass

        def generate(self, user_prompt, full_sys, temperature=0.7, thinking_budget=0, on_delta=None):
            if on_delta is not None:
                on_delta("Step 1\n")
                on_delta("Step 2")
            return "Step 1\nStep 2", {"time_s": 0.1, "cost": 0.0, "in_tokens": 10, "out_tokens": 5}

    import llm_engine
    monkeypatch.setattr(llm_engine, "LLMClient", StreamMockLLM)
    monkeypatch.setattr(gui_backend, "_resolve_model", lambda k: ("gemini", "gemini-test"))
    monkeypatch.setattr(gui_backend.utils, "append_to_session_log", lambda *a, **kw: None)

    ctx = gui_backend._CancellationContext(1, request_id=42)
    gui_backend._tls.cancel_ctx = ctx
    try:
        # Non-X-Append: plan SHOULD stream
        res1 = gui_backend.cmd_generate_plan({"prompt": "test", "is_cross_append": False})
        assert res1["plan"] == "Step 1\nStep 2"
        lines1 = [json.loads(ln) for ln in buf.getvalue().strip().splitlines() if ln.strip()]
        assert [m["delta"] for m in lines1] == ["Step 1\n", "Step 2"]
        assert all(m["type"] == "stream_delta" and m["target"] == "plan" and m["request_id"] == 42 for m in lines1)

        # X-Append: plan MUST NOT stream (still returned & persisted)
        buf.truncate(0)
        buf.seek(0)
        res2 = gui_backend.cmd_generate_plan({"prompt": "test", "is_cross_append": True})
        assert res2["plan"] == "Step 1\nStep 2"
        assert buf.getvalue().strip() == ""
    finally:
        gui_backend._tls.cancel_ctx = None
