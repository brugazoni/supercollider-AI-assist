"""
Stress Test & Quantitative Token Benchmark for:
  1. X-Append Programmatic JSON State Tracking (`sc_state_parser.py` & `gui_backend.py`)
     - 24-turn multi-paradigm X-Append session (Append, Generate, Compose, Design replacement,
       Filter slots, Auto-Fix state recovery, UI Design clear, partial/full teardown).
     - Quantitative token & character savings benchmark: Legacy (Dual Text+JSON + 4000/6000 raw tail)
       vs. Optimized (`format_state_for_llm` + `extract_compact_recent_code`).
  2. Fix Summarization Pipeline + Unified System Improvements + Lean Prompt Self-Improvement:
     - Unified `improvements/system-improvements.md` referenced across all code-generating tabs.
     - Connection between X-Append Auto-Fix (`cmd_fix(is_cross_append=True)`) and `.pending_fixes.json`,
       including intermediate failed attempt deduplication and post-fix composition state repair.
     - Direct programmatic editing of Lean Prompts (`compose-lean-v1.md`, `design-lean-v1.md`,
       `generate-lean-v1.md`, `append/system-instruction-incremental-v3.md`) inside
       `<!-- LEAN_IMPROVEMENTS_START --> ... <!-- LEAN_IMPROVEMENTS_END -->`.
"""

import json
import os
import shutil
import sys
import pytest

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SC_GEN_RAG_DIR = os.path.join(REPO_ROOT, "sc-gen-rag")
if SC_GEN_RAG_DIR not in sys.path:
    sys.path.insert(0, SC_GEN_RAG_DIR)

import config
import gui_backend
import sc_state_parser
import utils
from code_validator import normalize_for_xappend


def _approx_tokens(text: str) -> int:
    """Standard ~3.6 chars/token estimate for SuperCollider code + structured markdown."""
    if not text:
        return 0
    return max(1, int(round(len(text) / 3.6)))


def test_24_turn_xappend_json_state_tracking_and_token_savings():
    """
    Simulate a realistic 24-turn X-Append live performance session across all 4 modes
    (append, generate, compose, design), testing structural accuracy and measuring exact
    token savings of the optimized JSON state pipeline.
    """
    turns = []

    # Turns 1-4: Append & Generate layers
    for i in range(1, 5):
        mode = "append" if i % 2 == 1 else "generate"
        code = f"""// --- Appended by AI Assist ---
(
Ndef(\\layer_{i}).fadeTime = 3.0;
Ndef(\\layer_{i}, {{ |freq={110 * i}, cutoff={1200 + i * 300}, rq=0.3, amp=0.14, pan=0.0, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(0.01, 0.5), t_trig, doneAction: 0);
    sig = RLPF.ar(Saw.ar([freq, freq * 1.005]), cutoff.clip(50, 16000), rq.clip(0.08, 0.9));
    Pan2.ar(Mix(sig) * env * amp, pan);
}}).play;
Pbindef(\\seq_{i}, \\dur, 0.25, \\freq, Pseq([{110 * i}, {130 * i}, {165 * i}], inf), \\amp, 0.14, \\t_trig, 1);
Ndef(\\layer_{i})[1] = \\set -> Pbindef(\\seq_{i});
)
"""
        turns.append((mode, code))

    # Turns 5-6: Add effects via bracket syntax and .filter() method syntax
    turns.append((
        "append",
        """(
Ndef(\\layer_1)[10] = \\filter -> { |in| FreeVerb2.ar(in[0], in[1], 0.45, 0.8, 0.3) };
Ndef(\\layer_1).set(\\wet10, 0.4);
)""",
    ))
    turns.append((
        "append",
        """(
Ndef(\\layer_2).filter(11, { |in| CombC.ar(in, 0.5, 0.25, 1.5) });
Ndef(\\layer_2).xset(\\wet11, 0.35, \\cutoff, 2400);
)""",
    ))

    # Turn 7: Design Synth #1 (Sursock-style with ~celestialBus, ~ancientBus, ~surWin, 3 SynthDefs)
    design_1 = """(
~cc = (vol1: 7, lpf1: 74, hpf1: 75, fxMix: 91);
MIDIClient.init;
~myUid = nil;
s.waitForBoot({
    ~ccVals = (vol1: 0.35, lpf1: 3200, hpf1: 80, min1: 36, max1: 84, fxMix: 0.25);
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~celestialBus = Bus.audio(s, 2);
    ~masterBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    SynthDef(\\d1_VoiceA, { |out=0, freq=220, gate=1, vol=0.3|
        var env = EnvGen.kr(Env.adsr(0.01, 0.1, 0.7, 0.2), gate, doneAction: 2);
        Out.ar(out, Pan2.ar(SinOsc.ar(freq) * env * vol, 0));
    }).add;
    SynthDef(\\d1_MasterFx, { |inBus=0, out=0| Out.ar(out, Limiter.ar(In.ar(inBus, 2), 0.9)); }).add;
    s.sync;
    ~masterFx = Synth.tail(~fxGroup, \\d1_MasterFx, [\\inBus, ~masterBus.index, \\out, 0]);
    ~notes = Array.fill(2, { Array.newClear(128) });
    MIDIdef.noteOn(\\d1NoteOn, { |vel, num| [vel, num].postln });
    MIDIdef.noteOff(\\d1NoteOff, { |vel, num| [vel, num].postln });
    MIDIdef.cc(\\d1CC, { |val, num| [val, num].postln });
    defer { ~surWin = Window("Design Synth 1", Rect(100, 100, 600, 360)).front; };
});
)"""
    d1_norm, _ = normalize_for_xappend(design_1, mode="design", cleanup_previous_design=False)
    turns.append(("design", d1_norm))

    # Turns 8-10: Compose blocks with SynthDefs, ~synthBus, discrete Pbindefs, continuous Ndefs, Tdefs
    for c_idx in range(1, 4):
        comp_code = f"""(
if(~synthBus.isNil) {{ ~synthBus = Bus.audio(s, 2); }};
SynthDef(\\safetyLimiter, {{ ReplaceOut.ar(0, Limiter.ar(In.ar(0, 2), 0.9)) }}).add;
SynthDef(\\compVoice_{c_idx}, {{ |out=0, freq=440, amp=0.12, pan=0|
    var env = EnvGen.ar(Env.perc(0.01, 0.25), doneAction: 2);
    Out.ar(out, Pan2.ar(Pulse.ar(freq, 0.4) * env * amp, pan));
}}).add;
Ndef(\\compDrone_{c_idx}, {{ |amp=0.08| Pan2.ar(PinkNoise.ar(amp), 0) }});
Ndef(\\compSubmix_{c_idx}, {{
    Limiter.ar(In.ar(~synthBus, 2) + Ndef.ar(\\compDrone_{c_idx}, 2), 0.85);
}}).play;
Tdef(\\compScore_{c_idx}, {{
    s.sync;
    Pbindef(\\compBeat_{c_idx}, \\instrument, \\compVoice_{c_idx}, \\out, ~synthBus, \\dur, 0.25, \\freq, Pseq([330, 440, 550], inf)).play;
    8.wait;
    Tdef(\\compScore_{c_idx}).stop;
}}).play;
)"""
        turns.append(("compose", comp_code))

    # Turn 11: Design Synth #2 WITH Pre-Design Cleanup (replaces Design Synth #1!)
    design_2 = """(
~cc = (vol1: 11, lpf1: 71, revMix: 93);
MIDIClient.init;
~myUid = nil;
s.waitForBoot({
    ~ccVals = (vol1: 0.4, lpf1: 2500, min1: 48, max1: 96, revMix: 0.3);
    ~buses = IdentityDictionary.new;
    ~ccVals.keysValuesDo { |k, v| ~buses[k] = Bus.control(s, 1).set(v); };
    ~fxBus = Bus.audio(s, 2);
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    SynthDef(\\d2_GlassLead, { |out=0, freq=440, gate=1, vol=0.3|
        var env = EnvGen.kr(Env.adsr(0.005, 0.15, 0.6, 0.3), gate, doneAction: 2);
        Out.ar(out, Pan2.ar(Saw.ar(freq) * env * vol, 0));
    }).add;
    MIDIdef.noteOn(\\d2LeadOn, { |vel, num| [vel, num].postln });
    MIDIdef.cc(\\d2LeadCC, { |val, num| [val, num].postln });
    defer { ~mainWin = Window.new("Design Synth 2", Rect(120, 120, 620, 380)).front; };
});
)"""
    d2_norm, _ = normalize_for_xappend(design_2, mode="design", cleanup_previous_design=True)
    turns.append(("design", d2_norm))

    # Turns 12-20: More Append/Generate layers, parameter tweaks, slot removals, partial fade-outs
    for i in range(5, 11):
        code = f"""(
Ndef(\\layer_{i}, {{ |freq={90 + i * 25}, cutoff=1800, amp=0.11, pan=0, t_trig=1|
    var env = EnvGen.kr(Env.perc(0.02, 0.4), t_trig, doneAction: 0);
    Pan2.ar(BPF.ar(WhiteNoise.ar(1), freq * 4, 0.2) * env * amp, pan);
}}).play;
Pbindef(\\seq_{i}, \\dur, 0.5, \\freq, {90 + i * 25}, \\t_trig, 1);
Ndef(\\layer_{i})[1] = \\set -> Pbindef(\\seq_{i});
)"""
        turns.append(("generate", code))

    # Turn 18: Remove slot 10 on layer_1 and fade out layer_2 & layer_3
    turns.append((
        "append",
        """(
Ndef(\\layer_1)[10] = nil;
Pbindef(\\seq_2).stop;
Ndef(\\layer_2).clear(3);
Pbindef(\\seq_3).clear;
Ndef(\\layer_3).free;
)""",
    ))

    # Turn 19-24: Cross-cutting directives and final layers
    for i in range(11, 17):
        turns.append((
            "append",
            f"""(
Ndef(\\layer_{i}, {{ |freq={200 + i * 15}, amp=0.1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }}).play;
Ndef(\\layer_1).xset(\\cutoff, {1500 + i * 100});
)""",
        ))

    assert len(turns) == 24

    state_str = "(Empty)"
    accumulated_scd = ""
    legacy_total_tokens = 0
    optimized_total_tokens = 0
    state_only_legacy_tokens = 0
    state_only_opt_tokens = 0

    for turn_idx, (mode, code_block) in enumerate(turns, start=1):
        # Measure prompt context BEFORE applying this turn's code
        # 1. Legacy context: full state_str (with duplicate Patch JSON) + raw last 6000/4000 chars
        legacy_tail_limit = 6000 if mode == "append" else 4000
        legacy_prev_code = accumulated_scd[-legacy_tail_limit:] if accumulated_scd else ""
        legacy_state_block = state_str if state_str != "(Empty)" else "(Empty — this is the first block)"
        legacy_prompt_ctx = (
            f"=== CURRENT COMPOSITION STATE ===\n{legacy_state_block}\n\n"
            f"=== PREVIOUS CODE ===\n{legacy_prev_code}"
        )

        # 2. Optimized context: format_state_for_llm (no duplicate JSON) + extract_compact_recent_code
        opt_state_block = sc_state_parser.format_state_for_llm(state_str)
        has_active = opt_state_block != "(Empty)"
        opt_prev_code = sc_state_parser.extract_compact_recent_code(
            accumulated_scd, has_structured_state=has_active, max_chars_with_state=1200
        )
        opt_prompt_ctx = (
            f"=== CURRENT COMPOSITION STATE ===\n{opt_state_block if has_active else '(Empty — this is the first block)'}\n\n"
            f"=== PREVIOUS CODE ===\n{opt_prev_code}"
        )

        legacy_total_tokens += _approx_tokens(legacy_prompt_ctx)
        optimized_total_tokens += _approx_tokens(opt_prompt_ctx)
        if state_str != "(Empty)":
            state_only_legacy_tokens += _approx_tokens(legacy_state_block)
            state_only_opt_tokens += _approx_tokens(opt_state_block)

        # Advance state and file
        state_str = sc_state_parser.update_composition_state(state_str, code_block)
        accumulated_scd += "\n\n" + code_block

        # Verify Design Synth #2 replacement at Turn 11 cleaned up Design Synth #1 artifacts!
        if turn_idx == 11:
            j = sc_state_parser.get_patch_state_json(state_str)
            assert j["design"]["active"] is True
            assert "d2LeadOn" in j["design"]["mididefs"]
            assert "d1NoteOn" not in j["design"]["mididefs"], "Stale MIDIdef from Design #1 leaked!"
            assert any("mainWin" in w for w in j["design"]["gui_vars"]), f"Expected mainWin in {j['design']['gui_vars']}"
            assert "~surWin" not in j["design"]["gui_vars"], "Stale GUI window from Design #1 leaked!"
            assert "d2_GlassLead" in j["synthdefs"]
            assert "d1_VoiceA" not in j["synthdefs"], "Stale SynthDef from Design #1 leaked!"
            assert "~celestialBus" not in j["buses"], "Stale Design #1 bus leaked!"
            assert "~synthBus" in j["buses"], "Compose shared ~synthBus must be preserved!"

        # Verify slot removal & Ndef/Pbindef clear/free at Turn 18
        if turn_idx == 18:
            j = sc_state_parser.get_patch_state_json(state_str)
            assert "10" not in j["ndefs"]["layer_1"]["slots"]
            assert "layer_2" not in j["ndefs"]
            assert "layer_3" not in j["ndefs"]
            assert "seq_2" not in j["pbindefs"]
            assert "seq_3" not in j["pbindefs"]

    # Check token savings
    total_saved_pct = (1.0 - (optimized_total_tokens / max(1, legacy_total_tokens))) * 100.0
    state_saved_pct = (1.0 - (state_only_opt_tokens / max(1, state_only_legacy_tokens))) * 100.0
    print(
        f"\n[24-TURN X-APPEND TOKEN BENCHMARK]\n"
        f"  Legacy context total tokens:    {legacy_total_tokens}\n"
        f"  Optimized context total tokens: {optimized_total_tokens} ({total_saved_pct:.1f}% reduction)\n"
        f"  State block only: legacy={state_only_legacy_tokens} vs optimized={state_only_opt_tokens} ({state_saved_pct:.1f}% reduction)"
    )
    assert total_saved_pct >= 55.0, f"Expected >=55% total context token reduction, got {total_saved_pct:.1f}%"
    assert state_saved_pct >= 45.0, f"Expected >=45% state-block token reduction, got {state_saved_pct:.1f}%"

    # Verify round-trip parse of compact LLM state format
    final_dict = sc_state_parser.get_patch_state_json(state_str)
    compact_llm_str = sc_state_parser.format_state_for_llm(state_str)
    assert "Patch JSON:" not in compact_llm_str
    reparsed = sc_state_parser.parse_state_to_dict(compact_llm_str)
    assert set(reparsed["ndefs"].keys()) == set(final_dict["ndefs"].keys())
    assert set(reparsed["pbindefs"].keys()) == set(final_dict["pbindefs"].keys())
    assert set(reparsed["synthdefs"].keys()) == set(final_dict["synthdefs"].keys())
    assert set(reparsed["tdefs"].keys()) == set(final_dict["tdefs"].keys())
    assert reparsed["design"]["active"] is True


def test_unified_system_improvements_and_xappend_autofix_lean_pipeline(tmp_path, monkeypatch):
    """
    Verify:
      1. All code-generating tabs reference unified `improvements/system-improvements.md`.
      2. X-Append Auto-Fix (`cmd_fix` with `is_cross_append=True`) updates `_composition_states`
         with the repaired code, overwrites failed intermediate attempts in `.pending_fixes.json`,
         and `cmd_save_session_log` propagates concise 1-line rules into BOTH the unified
         `system-improvements.md` and the target Lean Prompt file(s).
    """
    # 1. Verify sys_msgs_defaults.json and DEFAULT_SYS_MSGS_BY_KEY unification
    defaults_path = os.path.join(SC_GEN_RAG_DIR, "sys_msgs_defaults.json")
    with open(defaults_path, "r", encoding="utf-8") as f:
        cfg = json.load(f)

    for key in ("append", "compose_code", "design_code", "gen_code", "remake", "fix", "custom"):
        assert "improvements/system-improvements.md" in cfg[key], f"Missing unified improvements in sys_msgs_defaults[{key}]"
        assert "improvements/system-improvements.md" in gui_backend.DEFAULT_SYS_MSGS_BY_KEY[key]

    # 2. Verify all 4 lean prompts contain the structured auto-update markers above ## OUTPUT FORMAT
    sys_msgs_dir = os.path.join(SC_GEN_RAG_DIR, "system_messages")
    for rel in utils.LEAN_PROMPT_FILES_BY_MODE["all"]:
        full_p = os.path.join(sys_msgs_dir, rel)
        text = open(full_p, "r", encoding="utf-8").read()
        assert "<!-- LEAN_IMPROVEMENTS_START -->" in text, f"Missing start marker in {rel}"
        assert "<!-- LEAN_IMPROVEMENTS_END -->" in text, f"Missing end marker in {rel}"
        assert "## OUTPUT FORMAT" in text, f"Missing OUTPUT FORMAT section in {rel}"
        assert text.index("<!-- LEAN_IMPROVEMENTS_END -->") < text.index("## OUTPUT FORMAT")
        assert "[cite_start]" not in text, f"Found stale [cite_start] artifact in {rel}"

    # 3. Isolate temp system_messages and use-logs directories for live self-improvement test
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

    # Mock LLMClient for cmd_fix and cmd_save_session_log
    class MockFixAndSummaryLLM:
        def __init__(self, *a, **kw):
            pass

        def generate(self, user_prompt, sys_prompt="", *a, **kw):
            if "Analyze this SuperCollider bug fix" in user_prompt:
                return (
                    "- **Klank Dynamic Ref**: Always pass dynamic frequency arrays to `Klank.ar` using `Ref([freqs, amps, rings])` instead of literal `#[...]`. ",
                    {"in_tokens": 120, "out_tokens": 28, "time_s": 0.1, "cost": 0.0001},
                )
            if "ATTEMPT_1_STILL_BROKEN" in user_prompt:
                return (
                    "(\nNdef(\\brokenAttempt1, { UndefinedUGen.ar(220) }).play;\n)",
                    {"in_tokens": 200, "out_tokens": 40, "time_s": 0.2, "cost": 0.0002},
                )
            return (
                "(\nNdef(\\repairedBell, { |freq=440, amp=0.12| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;\n)",
                {"in_tokens": 210, "out_tokens": 50, "time_s": 0.2, "cost": 0.0002},
            )

    import llm_engine
    monkeypatch.setattr(llm_engine, "LLMClient", MockFixAndSummaryLLM)
    monkeypatch.setattr(gui_backend, "_resolve_model", lambda k: ("mock", "mock-model"))

    active_file = str(tmp_path / "xappend_autofix_test.scd")
    gui_backend._composition_states[active_file] = "Active Ndefs:\n- \\initialBroken"
    gui_backend._pre_turn_composition_states[active_file] = "Active Ndefs:\n- \\baseDrone"

    # Simulate Auto-Fix Attempt 1 (still broken)
    gui_backend.cmd_fix({
        "block": "(\n// ATTEMPT_1_STILL_BROKEN\nNdef(\\initialBroken, { Bad.ar }).play;\n)",
        "error": "ERROR: Class not defined",
        "mode": "compose",
        "is_cross_append": True,
        "lean_prompt": True,
        "prompt": "crie sinos metálicos",
        "active_file": active_file,
    })

    # Simulate Auto-Fix Attempt 2 (succeeds for the same prompt & mode)
    fix2_res = gui_backend.cmd_fix({
        "block": "(\nNdef(\\brokenAttempt1, { UndefinedUGen.ar(220) }).play;\n)",
        "error": "ERROR: Class not defined: UndefinedUGen",
        "mode": "compose",
        "is_cross_append": True,
        "lean_prompt": True,
        "prompt": "crie sinos metálicos",
        "active_file": active_file,
    })

    # Verify composition state was repaired from _pre_turn_composition_states + repairedBell (NOT initialBroken/brokenAttempt1)
    assert "baseDrone" in fix2_res["composition_state"]
    assert "repairedBell" in fix2_res["composition_state"]
    assert "brokenAttempt1" not in fix2_res["composition_state"]
    assert "initialBroken" not in fix2_res["composition_state"]

    # Verify .pending_fixes.json deduplicated Attempt 1 -> Attempt 2 into a single entry
    pending_path = os.path.join(tmp_logs_dir, ".pending_fixes.json")
    pending_items = json.loads(open(pending_path, "r", encoding="utf-8").read())
    assert len(pending_items) == 1
    assert pending_items[0]["source"] == "xappend_auto_fix"
    assert pending_items[0]["mode"] == "compose"
    assert pending_items[0]["lean_prompt"] is True
    assert "repairedBell" in pending_items[0]["code"]

    # Process offline learnings via cmd_save_session_log
    save_res = gui_backend.cmd_save_session_log({
        "process_fixes": True,
        "process_rag_blocks": False,
        "sync_to_docs": False,
    })
    summary = save_res["fix_learning_summary"]
    assert summary["processed"] == 1
    assert "xappend_lean/compose-lean-v1.md" in summary["lean_updated"]

    # Verify both system-improvements.md and compose-lean-v1.md received the new 1-line rule
    imp_content = open(tmp_imp_file, "r", encoding="utf-8").read()
    compose_lean_content = open(tmp_sys_dir / "xappend_lean" / "compose-lean-v1.md", "r", encoding="utf-8").read()
    assert "- **Klank Dynamic Ref**:" in imp_content
    assert "- **Klank Dynamic Ref**:" in compose_lean_content
    assert compose_lean_content.index("- **Klank Dynamic Ref**:") < compose_lean_content.index("## OUTPUT FORMAT")

    # Verify duplicate insertion is suppressed
    dup_res = utils.apply_short_improvement_to_lean_prompts(
        "- **Klank Dynamic Ref**: Always pass dynamic frequency arrays to `Klank.ar` using `Ref([freqs, amps, rings])`.",
        mode="compose",
        sys_msgs_dir=str(tmp_sys_dir),
    )
    assert dup_res["updated_files"] == [], "Duplicate rule should not be inserted twice!"
