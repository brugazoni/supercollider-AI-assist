"""
Comprehensive unit, integration, and live-sclang stress test suite for:
  1. C3 (luaVapor) silent-audio fix:
     - Group.head(RootNode(s)) -> Group.after(s.defaultGroup)
     - Misordered 5-arg Ndef.play(out, numCh, vol, fade, group) -> keyword form
     - In.ar(~recBuses.<ndef>, 2) inside Ndef mixer -> Ndef.ar(\\<ndef>, 2)
     - Prompt guards in implement-v3.md & compose-lean-v1.md
  2. Failsafes preserve Design synthesizers & their sequencing:
     - runRagFailsafeCode selective reset (preserves MIDIdefs, Windows, Design groups/buses,
       ScStepSeq, subtractiveDesignSeq, subtractiveDesign)
     - cmd_reset_composition_state(preserve_design=True)
     - _rag_failsafe_lookup scopes global teardowns for non-design modes
     - cmd_rag_lookup(mode="design") does not tear down active design by default
     - Live sclang execution of the exact failsafe resetScript
  3. Per-block checkboxes for shutdown RAG feeding (all checked by default):
     - C++ QDialog + QListWidget with Qt::ItemIsUserCheckable & Qt::Checked default
     - Select All / Deselect All + dynamic summary
     - Backend filtering via selected_rag_hashes / selected_rag_indices + filtered extra_rag_candidates
"""

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import pytest

TESTS_DIR = Path(__file__).resolve().parent
SC_GEN_RAG_DIR = TESTS_DIR.parent
REPO_ROOT = SC_GEN_RAG_DIR.parent

if str(SC_GEN_RAG_DIR) not in sys.path:
    sys.path.insert(0, str(SC_GEN_RAG_DIR))

import code_validator
import config
import gui_backend


# ---------------------------------------------------------------------------
# Minimal reproduction of the exact C3 luaVapor bug from 2026-11-22_11-44.md
# ---------------------------------------------------------------------------
C3_LUAVAPOR_SNIPPET = r"""
(
~enableRecording = false;
s.waitForBoot({
    SynthDef(\safetyLimiter, {
        var sig = Limiter.ar(LeakDC.ar(In.ar(0, 2)), 0.85, 0.01);
        ReplaceOut.ar(0, sig);
    }).add;
    SynthDef(\luaOutput, { |inBus=0|
        Out.ar(0, In.ar(inBus, 2));
    }).add;
    s.sync;

    ~luaPrivateGroup = Group.head(RootNode(s));
    ~luaSourceGroup = Group.head(~luaPrivateGroup);
    ~luaMixGroup = Group.after(~luaSourceGroup);
    ~luaOutputGroup = Group.after(~luaMixGroup);
    ~luaRecordGroup = Group.after(~luaOutputGroup);

    Synth.tail(RootNode(s), \safetyLimiter);

    ~synthBus = Bus.audio(s, 2);
    ~recBuses = (
        luaVapor: Bus.audio(s, 2),
        poeiraSuspensa: Bus.audio(s, 2),
        master: Bus.audio(s, 2)
    );

    Ndef(\luaVapor, { |freq=110, amp=0.1|
        Pan2.ar(SinOsc.ar(freq) * amp, 0);
    });
    Ndef(\poeiraSuspensa, { |amp=0.05|
        Pan2.ar(PinkNoise.ar(amp), 0);
    });
    Ndef(\masterMix, {
        var dry;
        dry = In.ar(~synthBus, 2)
            + In.ar(~recBuses.luaVapor, 2)
            + In.ar(~recBuses.poeiraSuspensa, 2);
        dry;
    });

    Tdef(\luaScore, {
        Ndef(\luaVapor).play(~recBuses.luaVapor, 2, 1, nil, ~luaSourceGroup);
        Ndef(\poeiraSuspensa).play(~recBuses.poeiraSuspensa, 2, 1, nil, ~luaSourceGroup);
        Ndef(\masterMix).play(~recBuses.master, 2, 1, nil, ~luaMixGroup);
        Synth.tail(~luaOutputGroup, \luaOutput, [\inBus, ~recBuses.master]);
        s.sync;
        1.wait;
    }).play;
});
)
"""


# ===========================================================================
# 1. C3 (luaVapor) SILENT-AUDIO FIXES
# ===========================================================================

def test_c3_fix_group_head_rootnode():
    fixed, fixes = code_validator._fix_group_head_rootnode(C3_LUAVAPOR_SNIPPET)
    assert "Group.head(RootNode(s))" not in fixed
    assert "~luaPrivateGroup = Group.after(s.defaultGroup);" in fixed
    assert any("Group.after(s.defaultGroup)" in f for f in fixes)


def test_c3_fix_ndef_play_misordered_args():
    fixed, fixes = code_validator._fix_ndef_play_misordered_args(C3_LUAVAPOR_SNIPPET)
    assert "Ndef(\\luaVapor).play(out: ~recBuses.luaVapor, numChannels: 2, group: ~luaSourceGroup, vol: 1);" in fixed
    assert "Ndef(\\poeiraSuspensa).play(out: ~recBuses.poeiraSuspensa, numChannels: 2, group: ~luaSourceGroup, vol: 1);" in fixed
    assert "Ndef(\\masterMix).play(out: ~recBuses.master, numChannels: 2, group: ~luaMixGroup, vol: 1);" in fixed
    assert any("misordered Ndef.play" in f for f in fixes)

    # Also test numeric fadeTime in 4th arg is preserved
    code_fade = "Ndef(\\pad).play(~bus, 2, 0.8, 2.5, ~fxGroup);"
    fixed_fade, _ = code_validator._fix_ndef_play_misordered_args(code_fade)
    assert "out: ~bus, numChannels: 2, group: ~fxGroup, vol: 0.8, fadeTime: 2.5" in fixed_fade

    # Normal 1-arg or already-valid calls must not be altered
    ok_code = "Ndef(\\pad).play(~recBuses.pad);\nNdef(\\masterMix).play;"
    fixed_ok, ok_fixes = code_validator._fix_ndef_play_misordered_args(ok_code)
    assert fixed_ok == ok_code
    assert ok_fixes == []


def test_c3_fix_ndef_recbus_mix_order():
    fixed, fixes = code_validator._fix_ndef_recbus_mix_order(C3_LUAVAPOR_SNIPPET)
    assert "Ndef.ar(\\luaVapor, 2)" in fixed
    assert "Ndef.ar(\\poeiraSuspensa, 2)" in fixed
    # In.ar(~synthBus, 2) must remain untouched because ~synthBus is not an Ndef recBus
    assert "In.ar(~synthBus, 2)" in fixed
    assert any("Ndef.ar" in f for f in fixes)


def test_c3_validate_and_fix_full_pipeline():
    fixed, fixes = code_validator.validate_and_fix(C3_LUAVAPOR_SNIPPET)
    assert "Group.head(RootNode(s))" not in fixed
    assert "Group.after(s.defaultGroup)" in fixed
    assert "Ndef.ar(\\luaVapor, 2)" in fixed
    assert "Ndef.ar(\\poeiraSuspensa, 2)" in fixed
    assert "group: ~luaMixGroup, vol: 1" in fixed
    assert "WARNING: brackets are unbalanced" not in fixes


def test_c3_prompts_contain_node_order_and_ndef_play_guards():
    impl_v3 = (SC_GEN_RAG_DIR / "system_messages" / "compose" / "implement-v3.md").read_text(encoding="utf-8")
    lean_v1 = (SC_GEN_RAG_DIR / "system_messages" / "xappend_lean" / "compose-lean-v1.md").read_text(encoding="utf-8")
    assert "Group.head(RootNode(s))" in impl_v3
    assert "Group.after(s.defaultGroup)" in impl_v3
    assert "Ndef.ar(" in impl_v3
    assert "Group.head(RootNode(s))" in lean_v1


# ===========================================================================
# 2. FAILSAFES PRESERVE DESIGN SYNTHESIZERS & THEIR SEQUENCING
# ===========================================================================

def test_cpp_runRagFailsafeCode_preserves_design_synths_and_sequencing():
    cpp_path = REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp"
    cpp_text = cpp_path.read_text(encoding="utf-8")

    m = re.search(
        r"void AiAssistWidget::runRagFailsafeCode\b(.*?)\n// --- Parallel Validation Server",
        cpp_text,
        flags=re.DOTALL,
    )
    assert m, "runRagFailsafeCode not found in ai_assist_widget.cpp"
    fn_body = m.group(1)

    # Must NOT contain design-destroying teardown calls
    for forbidden in [
        "Window.closeAll",
        "MIDIdef.freeAll",
        "~guiRoutine.stop",
        "~synthGroup",
        "~fxGroup",
        "~masterGroup",
        "~mainWin",
        "~subSynth",
        "~notes",
        "Pdef.removeAll",
        "Tdef.removeAll",
    ]:
        assert forbidden not in fn_body, f"runRagFailsafeCode must not contain {forbidden!r}"

    # Must skip design & stepseq Pdefs/Tdefs/Ndefs
    assert "subtractiveDesignSeq" in fn_body
    assert "subtractiveDesign" in fn_body
    assert 'ks.contains(\\"design\\")' in fn_body
    assert 'ks.contains(\\"stepseq\\")' in fn_body

    # Must preserve design in daemon state reset
    assert 'cmd["preserve_design"] = true;' in fn_body
    assert 'cmd["reset_design_tracker"] = false;' in fn_body


def test_cmd_reset_composition_state_preserves_design_when_requested():
    file_key = "failsafe_preserve_design_test.scd"
    gui_backend._composition_states.pop(file_key, None)
    gui_backend._design_ran_in_session.pop(file_key, None)

    design_code = """
    (
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~fxBus = Bus.audio(s, 2);
    SynthDef(\\myDesignLead, { |out=0, freq=440, gate=1, amp=0.2|
        var env = EnvGen.ar(Env.adsr(0.01, 0.2, 0.6, 0.3), gate, doneAction: 2);
        Out.ar(out, Pan2.ar(Saw.ar(freq) * env * amp, 0));
    }).add;
    MIDIdef.noteOn(\\designOn, { |vel, num| Synth(\\myDesignLead, [\\freq, num.midicps], ~synthGroup) });
    ~mainWin = Window("Design Lead", Rect(100, 100, 400, 200)).front;
    )
    """
    append_code = """
    (
    Ndef(\\oldPad, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;
    Pbindef(\\oldSeq, \\dur, 0.5).play;
    )
    """
    failsafe_code = """
    (
    Ndef(\\safeFallbackDrone, { Pan2.ar(SinOsc.ar(110) * 0.1, 0) }).play;
    )
    """

    # 1. Seed Design + Append state
    gui_backend.cmd_reset_composition_state({
        "code": design_code,
        "active_file": file_key,
        "mode": "design",
    })
    assert gui_backend._design_ran_in_session[file_key] is True
    assert "myDesignLead" in gui_backend._composition_states[file_key]

    import sc_state_parser
    gui_backend._composition_states[file_key] = sc_state_parser.update_composition_state(
        gui_backend._composition_states[file_key], append_code
    )
    assert "oldPad" in gui_backend._composition_states[file_key]

    # 2. Apply non-design failsafe with preserve_design=True
    res = gui_backend.cmd_reset_composition_state({
        "code": failsafe_code,
        "active_file": file_key,
        "mode": "append",
        "preserve_design": True,
        "reset_design_tracker": False,
    })
    state_after = res["composition_state"]
    pj = res["patch_state_json"]

    # New failsafe Ndef is present, old non-design Ndef/Pbindef are gone
    assert "safeFallbackDrone" in state_after
    assert "oldPad" not in state_after
    assert "oldSeq" not in state_after

    # Design synthesizer state & tracker MUST be preserved!
    assert gui_backend._design_ran_in_session[file_key] is True
    assert pj["design"]["active"] is True
    assert "myDesignLead" in pj["synthdefs"]
    assert "designOn" in pj["design"]["mididefs"]


def test_cmd_rag_lookup_design_does_not_inject_cleanup_by_default(monkeypatch):
    file_key = "design_failsafe_no_cleanup.scd"
    gui_backend._design_ran_in_session[file_key] = True
    monkeypatch.setattr(
        gui_backend,
        "_design_failsafe_lookup",
        lambda prompt="": "(\nSynthDef(\\fbDesign, { Out.ar(0, SinOsc.ar(220) * 0.1 ! 2) }).add;\n)",
    )

    res = gui_backend.cmd_rag_lookup({
        "mode": "design",
        "prompt": "warm pad",
        "active_file": file_key,
    })
    assert "MIDIdef.freeAll" not in res["code"]
    assert "Window.closeAll" not in res["code"]
    assert "\\fbDesign" in res["code"]


def test_rag_failsafe_lookup_scopes_global_teardowns_for_non_design(monkeypatch, tmp_path):
    """Verify that a failsafe block containing s.freeAll / Pbindef.removeAll / Tdef.removeAll
    is automatically scoped when returned by _rag_failsafe_lookup(mode='compose'),
    so it cannot kill an active Design synth or its sequencing."""
    fake_kb = tmp_path / "failsafe-compose.scd"
    fake_kb.write_text(
        "// Source: test_piece\n"
        "// MODE: compose\n"
        "(\n"
        "Ndef(\\pieceDrone, { Pan2.ar(SinOsc.ar(110) * 0.1, 0) }).play;\n"
        "Pbindef(\\pieceSeq, \\dur, 0.5).play;\n"
        "Tdef(\\pieceScore, {\n"
        "    1.wait;\n"
        "    Pbindef.removeAll;\n"
        "    Tdef.removeAll;\n"
        "    Ndef.clear;\n"
        "    s.freeAll;\n"
        "}).play;\n"
        ")\n",
        encoding="utf-8",
    )

    class DummyDoc:
        def __init__(self, content, source):
            self.page_content = content
            self.metadata = {"source": source, "filename": "failsafe-compose.scd"}

    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(tmp_path))
    import rag_engine
    monkeypatch.setattr(
        rag_engine,
        "get_retriever",
        lambda *a, **kw: (lambda q: [DummyDoc("Ndef(\\pieceDrone", str(fake_kb))]),
    )

    out = gui_backend._rag_failsafe_lookup("drone piece", mode="compose")
    assert out.strip()
    assert "Ndef(\\pieceDrone)" in out
    # Global destructive calls must be scoped / blocked
    assert not re.search(r'(?m)^\s*s\.freeAll\s*;', out)
    assert not re.search(r'(?m)^\s*Pbindef\.removeAll\s*;', out)
    assert not re.search(r'(?m)^\s*Tdef\.removeAll\s*;', out)


def test_live_sclang_failsafe_reset_preserves_design_and_clears_others():
    """Run the exact sclang selective reset script from runRagFailsafeCode in real sclang.exe
    (-i scval headless mode) and verify Design MIDIdefs, Design Pdef/Tdef, and ~synthGroup
    survive while non-design Tdef/Pdef are cleared."""
    import threading
    import time

    sclang_exe = code_validator._find_sclang_executable()
    if not sclang_exe or not os.path.exists(sclang_exe):
        pytest.skip("sclang.exe not found")

    sc_test = r"""
    (
    var ok = true;
    ~designAlive = true;
    ~synthGroup = \mockDesignGroup;
    MIDIdef.noteOn(\designSynthNoteOn, { |vel, num| });
    Pdef(\subtractiveDesignSeq, Pbind(\dur, 0.5));
    Pdef(\myDesignArp, Pbind(\dur, 0.25));
    Tdef(\designStepSeqTask, { inf.do { 1.wait } });
    Pdef(\oldAppendSeq, Pbind(\dur, 0.5));
    Tdef(\oldComposeScore, { inf.do { 1.wait } });

    try {
        Tdef.all.keysValuesDo { |k, t|
            var ks = k.asString.toLower;
            if(ks.contains("design").not and: { ks.contains("stepseq").not }) {
                try { t.stop } {};
                try { t.clear } {};
            };
        };
    } {};
    try {
        Pdef.all.keysValuesDo { |k, p|
            var ks = k.asString.toLower;
            if(k != \subtractiveDesignSeq and: { ks.contains("design").not } and: { ks.contains("stepseq").not }) {
                try { p.stop } {};
                try { p.clear } {};
            };
        };
    } {};

    if(MIDIdef.all[\designSynthNoteOn].isNil) { "FAIL: MIDIdef removed".postln; ok = false };
    if(~synthGroup != \mockDesignGroup) { "FAIL: ~synthGroup cleared".postln; ok = false };
    if(Pdef.all[\subtractiveDesignSeq].source.isNil) { "FAIL: subtractiveDesignSeq cleared".postln; ok = false };
    if(Pdef.all[\myDesignArp].source.isNil) { "FAIL: myDesignArp cleared".postln; ok = false };
    if(Tdef.all[\designStepSeqTask].source.isNil) { "FAIL: designStepSeqTask cleared".postln; ok = false };
    if(Pdef.all[\oldAppendSeq].source.notNil) { "FAIL: oldAppendSeq NOT cleared".postln; ok = false };
    if(Tdef.all[\oldComposeScore].source.notNil) { "FAIL: oldComposeScore NOT cleared".postln; ok = false };

    if(ok) { "PASS_LIVE_SCLANG_FAILSAFE_PRESERVE_DESIGN".postln };
    "DONE_LIVE_SCLANG_TEST".postln;
    )
    """
    proc = subprocess.Popen(
        [str(sclang_exe), "-i", "scval", "-u", "57135"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        cwd=os.path.dirname(str(sclang_exe)),
    )
    out_lines = []
    lock = threading.Lock()

    def _reader():
        while True:
            line = proc.stdout.readline()
            if not line:
                break
            with lock:
                out_lines.append(line.decode("utf-8", errors="replace"))

    t = threading.Thread(target=_reader, daemon=True)
    t.start()
    try:
        # Wait up to 12s for class library compile
        deadline = time.time() + 12.0
        ready = False
        while time.time() < deadline:
            with lock:
                joined = "".join(out_lines)
            if "Welcome to SuperCollider" in joined or "compile done" in joined:
                ready = True
                break
            time.sleep(0.1)
        assert ready, f"sclang -i scval did not boot in time:\n{''.join(out_lines)}"

        proc.stdin.write((sc_test + "\x0c").encode("utf-8"))
        proc.stdin.flush()

        deadline = time.time() + 8.0
        done = False
        while time.time() < deadline:
            with lock:
                joined = "".join(out_lines)
            if "DONE_LIVE_SCLANG_TEST" in joined:
                done = True
                break
            time.sleep(0.1)
        with lock:
            combined = "".join(out_lines)
        assert done, f"sclang test did not finish:\n{combined}"
        assert "PASS_LIVE_SCLANG_FAILSAFE_PRESERVE_DESIGN" in combined, f"sclang output:\n{combined}"
    finally:
        try:
            proc.kill()
        except Exception:
            pass


# ===========================================================================
# 3. PER-BLOCK CHECKBOXES FOR SHUTDOWN RAG FEEDING
# ===========================================================================

def test_cpp_shutdown_rag_dialog_has_per_block_checkboxes_checked_by_default():
    cpp_path = REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp"
    cpp_text = cpp_path.read_text(encoding="utf-8")

    m = re.search(
        r"void AiAssistWidget::handleIdeShutdown\b(.*?)\nvoid AiAssistWidget::",
        cpp_text,
        flags=re.DOTALL,
    )
    assert m, "handleIdeShutdown not found in ai_assist_widget.cpp"
    fn_body = m.group(1)

    assert "QDialog ragDlg;" in fn_body
    assert "QListWidget* blockList" in fn_body
    assert "Qt::ItemIsUserCheckable" in fn_body
    assert "item->setCheckState(Qt::Checked);" in fn_body
    assert 'tr("Select All")' in fn_body
    assert 'tr("Deselect All")' in fn_body
    assert 'tr("Feed Selected (%1)")' in fn_body
    assert 'data["selected_rag_hashes"] = selectedRagHashes;' in fn_body
    assert 'data["selected_rag_indices"] = selectedRagIndices;' in fn_body


def test_shutdown_rag_feeding_partial_checkbox_selection(monkeypatch, tmp_path):
    """Simulate 4 pending session blocks (Append, Generate, Compose C3, Design),
    uncheck Compose C3 (index 2), and verify ONLY the 3 checked blocks are fed into
    their per-mode failsafe-<mode>.scd files and indexed into ChromaDB."""
    logs_dir = tmp_path / "use-logs"
    kb_dir = tmp_path / "knowledge_base"
    logs_dir.mkdir(exist_ok=True)
    kb_dir.mkdir(exist_ok=True)

    monkeypatch.setattr(gui_backend.utils, "LOGS_DIR", str(logs_dir))
    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(kb_dir))

    # Skip sclang subprocess validation & ChromaDB embedding in unit test
    monkeypatch.setattr(code_validator, "verify_blocks_with_sclang_scval", lambda entries, **kw: entries)
    indexed_docs = []
    import rag_engine
    monkeypatch.setattr(
        rag_engine,
        "ingest_documents_incrementally",
        lambda docs: (indexed_docs.extend(docs) or len(docs)),
    )

    blocks = [
        ("append", "A1 warm pad", "(\nNdef(\\a1Pad, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n)"),
        ("generate", "G2 bell arpeggio", "(\nNdef(\\g2Bell, { Pan2.ar(SinOsc.ar(440) * 0.1, 0) }).play;\n)"),
        ("compose", "C3 silent luaVapor", "(\nNdef(\\c3Lua, { Pan2.ar(SinOsc.ar(110) * 0.1, 0) }).play;\n)"),
        ("design", "D4 bass synth", "(\nSynthDef(\\d4Bass, { Out.ar(0, Pan2.ar(Saw.ar(55) * 0.1, 0)) }).add;\n)"),
    ]
    hashes = []
    for mode, prompt, code in blocks:
        r = gui_backend.cmd_queue_rag_block({
            "code": code,
            "prompt": prompt,
            "origin_mode": mode,
            "detected_mode": mode,
            "executable_blocks": [code],
            "val_server_verified": True,
        })
        assert r["status"] == "queued"
        hashes.append(r["content_hash"])

    # Uncheck index 2 (C3 silent luaVapor) -> keep indices 0, 1, 3
    res = gui_backend.cmd_save_session_log({
        "process_fixes": False,
        "process_rag_blocks": True,
        "sync_to_docs": False,
        "selected_rag_hashes": [hashes[0], hashes[1], hashes[3]],
        "selected_rag_indices": [0, 1, 3],
    })

    assert res["rag_summary"]["processed"] == 3
    assert len(indexed_docs) == 3
    assert (kb_dir / "failsafe-append.scd").exists()
    assert (kb_dir / "failsafe-generate.scd").exists()
    assert (kb_dir / "failsafe-design.scd").exists()
    # Unchecked C3 compose block MUST NOT be written!
    assert not (kb_dir / "failsafe-compose.scd").exists()
    # Pending file cleaned up
    assert not (logs_dir / ".pending_rag_blocks.json").exists()


def test_shutdown_rag_feeding_with_extra_candidates_and_uncheck(monkeypatch, tmp_path):
    """Verify mixed selection: 2 pending blocks (1 unchecked) + 1 checked extra_rag_candidate."""
    logs_dir = tmp_path / "use-logs"
    kb_dir = tmp_path / "knowledge_base"
    logs_dir.mkdir(exist_ok=True)
    kb_dir.mkdir(exist_ok=True)

    monkeypatch.setattr(gui_backend.utils, "LOGS_DIR", str(logs_dir))
    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(kb_dir))
    monkeypatch.setattr(code_validator, "verify_blocks_with_sclang_scval", lambda entries, **kw: entries)
    indexed_docs = []
    import rag_engine
    monkeypatch.setattr(
        rag_engine,
        "ingest_documents_incrementally",
        lambda docs: (indexed_docs.extend(docs) or len(docs)),
    )

    r0 = gui_backend.cmd_queue_rag_block({
        "code": "(\nNdef(\\keepMe, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n)",
        "prompt": "keep me",
        "origin_mode": "append",
        "detected_mode": "append",
        "executable_blocks": ["(\nNdef(\\keepMe, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n)"],
        "val_server_verified": True,
    })
    gui_backend.cmd_queue_rag_block({
        "code": "(\nNdef(\\dropMe, { Pan2.ar(SinOsc.ar(330) * 0.1, 0) }).play;\n)",
        "prompt": "drop me",
        "origin_mode": "compose",
        "detected_mode": "compose",
        "executable_blocks": ["(\nNdef(\\dropMe, { Pan2.ar(SinOsc.ar(330) * 0.1, 0) }).play;\n)"],
        "val_server_verified": True,
    })

    extra_code = "(\nNdef(\\extraChecked, { Pan2.ar(SinOsc.ar(550) * 0.1, 0) }).play;\n)"
    res = gui_backend.cmd_save_session_log({
        "process_fixes": False,
        "process_rag_blocks": True,
        "sync_to_docs": False,
        "selected_rag_hashes": [r0["content_hash"]],
        "selected_rag_indices": [0],
        "extra_rag_candidates": [{
            "code": extra_code,
            "prompt": "extra checked block",
            "hint_mode": "generate",
            "val_server_verified": True,
        }],
    })

    assert res["rag_summary"]["processed"] == 2
    assert len(indexed_docs) == 2
    combined_content = "\n".join(d.page_content for d in indexed_docs)
    assert "keepMe" in combined_content
    assert "extraChecked" in combined_content
    assert "dropMe" not in combined_content


def test_shutdown_rag_feeding_none_selected_writes_nothing(monkeypatch, tmp_path):
    """When user unchecks all blocks or clicks Skip, nothing is written and pending file is cleared."""
    logs_dir = tmp_path / "use-logs"
    kb_dir = tmp_path / "knowledge_base"
    logs_dir.mkdir(exist_ok=True)
    kb_dir.mkdir(exist_ok=True)

    monkeypatch.setattr(gui_backend.utils, "LOGS_DIR", str(logs_dir))
    monkeypatch.setattr(config, "CONTEXT_FOLDER", str(kb_dir))

    gui_backend.cmd_queue_rag_block({
        "code": "(\nNdef(\\skipAll, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n)",
        "prompt": "skip all",
        "origin_mode": "append",
        "detected_mode": "append",
        "executable_blocks": ["(\nNdef(\\skipAll, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n)"],
        "val_server_verified": True,
    })

    res = gui_backend.cmd_save_session_log({
        "process_fixes": False,
        "process_rag_blocks": True,
        "sync_to_docs": False,
        "selected_rag_hashes": [],
        "selected_rag_indices": [],
    })
    assert res["rag_summary"]["processed"] == 0
    assert not (kb_dir / "failsafe-append.scd").exists()
    assert not (logs_dir / ".pending_rag_blocks.json").exists()
