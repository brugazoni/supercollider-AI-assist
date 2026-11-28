"""
Stress & regression tests for the error consumption and system improvement pipeline
using OpenRouter + openai/gpt-6-luna with per-item and overall deadline timers.
"""
import json
import os
import shutil
import sys
import threading
import time

SC_GEN_RAG_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import config
import gui_backend
import llm_engine
import utils


def _setup_isolated_env(tmp_path, monkeypatch):
    sys_msgs_dir = os.path.join(SC_GEN_RAG_DIR, "system_messages")
    tmp_sys_dir = tmp_path / "system_messages"
    shutil.copytree(sys_msgs_dir, tmp_sys_dir)

    tmp_imp_file = str(tmp_sys_dir / "improvements" / "system-improvements.md")
    tmp_logs_dir = str(tmp_path / "use-logs")
    os.makedirs(tmp_logs_dir, exist_ok=True)

    monkeypatch.setattr(config, "IMPROVEMENTS_FILE", tmp_imp_file)
    monkeypatch.setattr(utils, "LOGS_DIR", tmp_logs_dir)

    orig_apply_lean = utils.apply_short_improvement_to_lean_prompts
    monkeypatch.setattr(
        utils,
        "apply_short_improvement_to_lean_prompts",
        lambda raw_lesson, mode="all", max_lean_bullets=12, sys_msgs_dir=None: orig_apply_lean(
            raw_lesson, mode=mode, max_lean_bullets=max_lean_bullets, sys_msgs_dir=str(tmp_sys_dir)
        ),
    )
    return tmp_sys_dir, tmp_imp_file, tmp_logs_dir


def test_config_and_model_resolution_uses_openrouter_gpt_luna():
    assert config.SYSTEM_IMPROVEMENT_MODEL == "openrouter:openai/gpt-6-luna"
    provider, model_name = gui_backend._resolve_model(config.SYSTEM_IMPROVEMENT_MODEL)
    assert provider == "openrouter"
    assert model_name == "openai/gpt-6-luna"


def test_error_consumption_ignores_stale_gemini_model_keys(tmp_path, monkeypatch):
    _, tmp_imp_file, tmp_logs_dir = _setup_isolated_env(tmp_path, monkeypatch)

    seen_clients = []

    class RecordingLLM:
        def __init__(self, provider="", model_name="", cancel_event=None):
            seen_clients.append((provider, model_name))
            self.cancel_event = cancel_event

        def generate(self, prompt, sys_prompt="", cancel_event=None):
            return (
                "- **Server Sync Guard**: Always call `s.sync` inside `s.waitForBoot` before instantiating synths.",
                {"in_tokens": 100, "out_tokens": 20, "time_s": 0.05, "cost": 0.0001},
            )

    monkeypatch.setattr(llm_engine, "LLMClient", RecordingLLM)

    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(
            [
                {
                    "source": "fix_tab",
                    "mode": "fix",
                    "block": "Ndef(\\a, { SinOsc.ar }).play;",
                    "error": "ERROR: Server not booted",
                    "code": "s.waitForBoot({ s.sync; Ndef(\\a, { SinOsc.ar }).play; });",
                    "model_key": "gemini/gemini-2.5-flash",
                },
                {
                    "source": "xappend_auto_fix",
                    "mode": "append",
                    "lean_prompt": True,
                    "block": "Ndef(\\b, { BadUGen.ar }).play;",
                    "error": "ERROR: Class not defined",
                    "code": "Ndef(\\b, { Saw.ar(110) * 0.1 }).play;",
                    "model_key": "",
                },
            ],
            f,
        )

    res = gui_backend.cmd_save_session_log(
        {"process_fixes": True, "process_rag_blocks": False, "sync_to_docs": False}
    )
    summary = res["fix_learning_summary"]
    assert summary["model"] == "openrouter/openai/gpt-6-luna"
    assert summary["processed"] == 2
    assert summary["skipped_errors"] == 0
    assert summary["timed_out"] is False
    assert seen_clients == [
        ("openrouter", "openai/gpt-6-luna"),
        ("openrouter", "openai/gpt-6-luna"),
    ]
    assert "- **Server Sync Guard**:" in open(tmp_imp_file, "r", encoding="utf-8").read()
    assert not os.path.exists(pending_path)


def test_error_consumption_timer_cancels_hung_request(tmp_path, monkeypatch):
    _, tmp_imp_file, tmp_logs_dir = _setup_isolated_env(tmp_path, monkeypatch)

    cancel_called = threading.Event()

    class HangingLLM:
        def __init__(self, provider="", model_name="", cancel_event=None):
            self.cancel_event = cancel_event or threading.Event()

        def cancel(self):
            cancel_called.set()
            self.cancel_event.set()

        def generate(self, prompt, sys_prompt="", cancel_event=None):
            ev = cancel_event or self.cancel_event
            ev.wait(timeout=5.0)
            return ("// API error: Request cancelled", {"error": "Request cancelled"})

    monkeypatch.setattr(llm_engine, "LLMClient", HangingLLM)

    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(
            [
                {
                    "source": "fix_tab",
                    "mode": "fix",
                    "block": "SynthDef(\\x, { Out.ar(0, SinOsc.ar) }).add;",
                    "error": "ERROR: hang test",
                    "code": "SynthDef(\\x, { |out=0| Out.ar(out, SinOsc.ar * 0.1) }).add;",
                    "model_key": "gemini/gemini-2.5-flash",
                }
            ],
            f,
        )

    t0 = time.monotonic()
    res = gui_backend.cmd_save_session_log(
        {
            "process_fixes": True,
            "process_rag_blocks": False,
            "sync_to_docs": False,
            "fix_item_timeout_s": 0.15,
            "max_fix_seconds": 1.0,
        }
    )
    elapsed = time.monotonic() - t0

    assert elapsed < 1.0, f"Expected timer to abort hung call quickly, took {elapsed:.2f}s"
    assert cancel_called.is_set()
    summary = res["fix_learning_summary"]
    assert summary["timed_out"] is True
    assert summary["processed"] == 0
    assert summary["skipped_errors"] == 1
    assert "// API error" not in open(tmp_imp_file, "r", encoding="utf-8").read()


def test_error_consumption_skips_api_error_responses(tmp_path, monkeypatch):
    _, tmp_imp_file, tmp_logs_dir = _setup_isolated_env(tmp_path, monkeypatch)

    class ErrorReturningLLM:
        def __init__(self, provider="", model_name="", cancel_event=None):
            pass

        def generate(self, prompt, sys_prompt="", cancel_event=None):
            return ("// API error: 404 model not found", {"error": "404 model not found"})

    monkeypatch.setattr(llm_engine, "LLMClient", ErrorReturningLLM)

    assert utils.normalize_short_improvement_bullet("// API error: 404 model not found") == ""

    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(
            [
                {
                    "source": "fix_tab",
                    "mode": "compose",
                    "block": "bad",
                    "error": "err",
                    "code": "good",
                }
            ],
            f,
        )

    res = gui_backend.cmd_save_session_log(
        {"process_fixes": True, "process_rag_blocks": False, "sync_to_docs": False}
    )
    summary = res["fix_learning_summary"]
    assert summary["processed"] == 0
    assert summary["skipped_errors"] == 1
    assert "404 model not found" not in open(tmp_imp_file, "r", encoding="utf-8").read()


def test_error_consumption_stress_10_items_and_deadline_budget(tmp_path, monkeypatch):
    tmp_sys_dir, tmp_imp_file, tmp_logs_dir = _setup_isolated_env(tmp_path, monkeypatch)

    class StressLLM:
        def __init__(self, provider="", model_name="", cancel_event=None):
            assert provider == "openrouter"
            assert model_name == "openai/gpt-6-luna"
            self.idx = 0

        def generate(self, prompt, sys_prompt="", cancel_event=None):
            # Extract mode from prompt to generate distinct lessons
            marker = "mode="
            mode_tag = prompt.split(marker, 1)[1].split(")", 1)[0] if marker in prompt else "all"
            tag = abs(hash(prompt)) % 10000
            return (
                f"- **Rule {mode_tag} {tag}**: Always guard UGen inputs in {mode_tag} mode ({tag}).",
                {"in_tokens": 90, "out_tokens": 18, "time_s": 0.01, "cost": 0.00005},
            )

    monkeypatch.setattr(llm_engine, "LLMClient", StressLLM)

    modes = ["append", "compose", "design", "generate", "fix"]
    items = []
    for i in range(10):
        m = modes[i % len(modes)]
        items.append(
            {
                "source": "xappend_auto_fix" if m != "fix" else "fix_tab",
                "mode": m,
                "lean_prompt": m != "fix",
                "block": f"Ndef(\\bad{i}, {{ BadUGen{i}.ar }}).play;",
                "error": f"ERROR: BadUGen{i} not defined",
                "code": f"Ndef(\\good{i}, {{ SinOsc.ar({220 + i}) * 0.1 }}).play;",
                "model_key": "gemini/gemini-2.5-flash",
            }
        )

    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(items, f)

    res = gui_backend.cmd_save_session_log(
        {"process_fixes": True, "process_rag_blocks": False, "sync_to_docs": False}
    )
    summary = res["fix_learning_summary"]
    assert summary["processed"] == 10
    assert summary["skipped_errors"] == 0
    assert summary["timed_out"] is False
    assert summary["model"] == "openrouter/openai/gpt-6-luna"
    assert len(summary["system_updated"]) >= 1
    assert len(summary["lean_updated"]) >= 1
    assert not os.path.exists(pending_path)


def test_error_consumption_skips_unverified_and_propagates_general_errors_to_all_lean(tmp_path, monkeypatch):
    tmp_sys_dir, tmp_imp_file, tmp_logs_dir = _setup_isolated_env(tmp_path, monkeypatch)

    seen_prompts = []

    class VerifyingLLM:
        def __init__(self, provider="", model_name="", cancel_event=None):
            pass

        def generate(self, prompt, sys_prompt="", cancel_event=None):
            seen_prompts.append(prompt)
            return (
                "- **Use max Function**: Always write `max(a, b)` instead of nonexistent `Max.ar(a, b)`.",
                {"in_tokens": 80, "out_tokens": 20, "time_s": 0.02, "cost": 0.0001},
            )

    monkeypatch.setattr(llm_engine, "LLMClient", VerifyingLLM)

    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    with open(pending_path, "w", encoding="utf-8") as f:
        json.dump(
            [
                {
                    "source": "xappend_auto_fix",
                    "mode": "append",
                    "lean_prompt": True,
                    "verified": False,
                    "block": "Ndef(\\bad, { in.wrapAt(0, 1) }).play;",
                    "error": "ERROR: Message 'at' not understood.",
                    "code": "Ndef(\\stillBad, { in.wrapAt(0, 1) }).play;",
                },
                {
                    "source": "xappend_auto_fix",
                    "mode": "generate",
                    "lean_prompt": True,
                    "verified": True,
                    "block": "Ndef(\\g, { Max.ar(K2A.ar(1), 0) }).play;",
                    "error": "ERROR: Class not defined.\n  Max.ar",
                    "code": "Ndef(\\g, { max(K2A.ar(1), 0) }).play;",
                },
            ],
            f,
        )

    res = gui_backend.cmd_save_session_log(
        {"process_fixes": True, "process_rag_blocks": False, "sync_to_docs": False}
    )
    summary = res["fix_learning_summary"]
    assert summary["processed"] == 1
    assert summary["skipped_unverified"] == 1
    assert summary["skipped_errors"] == 0
    assert len(seen_prompts) == 1
    assert "Max.ar" in seen_prompts[0]
    assert "wrapAt" not in seen_prompts[0]
    for rel in utils.LEAN_PROMPT_FILES_BY_MODE["all"]:
        assert rel in summary["lean_updated"], f"Expected {rel} to receive general Class not defined rule"
    assert not os.path.exists(pending_path)

