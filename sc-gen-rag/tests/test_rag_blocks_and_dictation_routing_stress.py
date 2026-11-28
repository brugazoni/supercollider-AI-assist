import glob
import os
import re
import subprocess
import sys
import tempfile
import threading
import time

import pytest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SC_GEN_RAG = os.path.join(REPO_ROOT, "sc-gen-rag")
if SC_GEN_RAG not in sys.path:
    sys.path.insert(0, SC_GEN_RAG)

import code_validator
import gui_backend


SESSION_BLOCKS_WITH_TRAILING_SEMI = [
    """(
Ndef(\\formaAlienada).fadeTime = 4;
Ndef(\\formaAlienada, { |freq=220, amp=0.1, pan=0, cutoff=1800, rq=0.3, atk=0.03, rel=1.8, tension=0.3, t_trig=1|
    var env, bow, body, glass, sig;
    env = EnvGen.kr(
        Env.perc(atk.clip(0.005, 2), rel.clip(0.1, 8), 1, -4),
        t_trig,
        doneAction: 0
    );
    bow = VarSaw.ar(freq * [0.998, 1.003], 0, LFNoise1.kr(0.3).range(0.28, 0.58)).sum * 0.22;
    bow = RLPF.ar(bow, (cutoff * (1 + (env * tension))).clip(20, 18000), rq.clip(0.05, 1));
    body = SinOsc.ar(freq, SinOsc.ar(freq * 1.003) * tension) * 0.4;
    glass = (SinOsc.ar(freq * 2.73, 0, 0.12) + SinOsc.ar(freq * 5.19, 0, 0.035)) * env.squared * tension;
    sig = LeakDC.ar(bow + body + glass) * env * amp;
    Pan2.ar(sig.tanh, pan.clip(-1, 1));
}).play;

Pbindef(\\formaAlienadaSeq,
    \\dur, Pseq([0.5, 0.25, 1.25], inf),
    \\freq, Pseq([57, 58, 64].midicps, inf),
    \\amp, 0.08,
    \\t_trig, 1
);
Ndef(\\formaAlienada)[1] = \\set -> Pbindef(\\formaAlienadaSeq);

Ndef(\\formaAlienada)[10] = \\filter -> { |in|
    FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.68, 0.48);
};
Ndef(\\formaAlienada).set(\\wet10, 0.23);
);""",
    """(
Ndef(\\cocleaCortex, { |freq=440, amp=0.075, pan=0, cutoff=3200, rq=0.3, atk=0.004, rel=0.65, t_trig=1|
    var env, modulation, tone, breath, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    modulation = SinOsc.ar(freq * 2.01) * freq * 0.22 * env;
    tone = SinOsc.ar(freq + modulation) * 0.7 + (SinOsc.ar(freq * 3.005) * 0.15);
    breath = BPF.ar(PinkNoise.ar(0.12), (freq * 2).clip(20, 18000), rq.clip(0.05, 1));
    sig = LPF.ar(tone + breath, cutoff.clip(20, 18000));
    Pan2.ar(sig * env * amp, pan.clip(-1, 1));
}).fadeTime_(3).play;

Pbindef(\\cocleaCortexSeq, \\dur, Pseq([0.18, 0.27], inf), \\freq, Pseq([330, 495], inf), \\t_trig, 1);
Ndef(\\cocleaCortex)[1] = \\set -> Pbindef(\\cocleaCortexSeq);
Ndef(\\cocleaCortex)[10] = \\filter -> { |in| FreeVerb2.ar(in.asArray.wrapAt(0), in.asArray.wrapAt(1), 1, 0.72, 0.45) };
Ndef(\\cocleaCortex).set(\\wet10, 0.2);
);""",
    """(
Ndef(\\perspectivaCotidiana, { |freq=330, amp=0.065, pan=0, cutoff=2200, rq=0.4, atk=0.012, rel=2.4, t_trig=1|
    var env, drift, tone, breath, sig, position;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    drift = LFNoise1.kr(0.09).range(0.998, 1.002);
    tone = SinOsc.ar(freq * drift, 0, 0.65) + SinOsc.ar(freq * 2.003, 0, 0.19);
    breath = BPF.ar(PinkNoise.ar(0.12), (freq * 3).clip(20, 18000), rq.clip(0.05, 1));
    sig = LPF.ar(tone + breath, cutoff.clip(20, 18000));
    position = (pan + SinOsc.kr(0.037).range(-0.18, 0.18)).clip(-1, 1);
    Pan2.ar(sig * env * amp, position);
}).fadeTime_(5).play;

Pbindef(\\perspectivaCotidianaSeq, \\dur, Pseq([2, 3], inf), \\freq, Pseq([329.63, 293.66], inf), \\t_trig, 1);
Ndef(\\perspectivaCotidiana)[1] = \\set -> Pbindef(\\perspectivaCotidianaSeq);
);""",
]


def test_trailing_and_between_semicolons_do_not_produce_bogus_rag_blocks():
    for idx, src in enumerate(SESSION_BLOCKS_WITH_TRAILING_SEMI):
        prep = gui_backend.cmd_prepare_rag_block({"code": src, "mode": "append"})
        assert prep["is_rag_eligible"] is True, f"Block {idx} unexpectedly ineligible"
        exec_blocks = prep["executable_blocks"]
        assert len(exec_blocks) == 1, f"Block {idx} produced {len(exec_blocks)} blocks: {exec_blocks}"
        assert not re.search(r"(?m)^\s*;\s*$", exec_blocks[0]), f"Bare semicolon in exec block {idx}"
        assert not re.search(r"(?m)^\s*;\s*$", prep["consolidated_block"]), f"Bare semicolon in consolidated block {idx}"

    # Multi-block with bare semicolons between and after blocks
    multi = (
        "(\nNdef(\\a, { Pan2.ar(SinOsc.ar(220) * 0.1, 0) }).play;\n);\n"
        ";;; // stray punctuation\n"
        "(\nNdef(\\b, { Pan2.ar(SinOsc.ar(330) * 0.1, 0) }).play;\n);  /* trailing */ ;\n"
    )
    blocks = code_validator.extract_executable_rag_blocks(multi, mode="append")
    assert len(blocks) == 2
    for b in blocks:
        assert not code_validator._is_non_executable_fragment(b[1:-1])

    # normalize_for_xappend must not comment out a bare trailing `;` as live tweaks
    norm, fixes = code_validator.normalize_for_xappend(SESSION_BLOCKS_WITH_TRAILING_SEMI[0], mode="append")
    assert "Live tweaks kept commented" not in norm
    assert not any("trailing unparenthesized" in f for f in fixes)


def test_session_blocks_pass_real_sclang_scval_verification():
    exe = code_validator._find_sclang_executable()
    if not exe:
        pytest.skip("sclang executable not available")

    entries = []
    for idx, src in enumerate(SESSION_BLOCKS_WITH_TRAILING_SEMI):
        prep = gui_backend.cmd_prepare_rag_block({"code": src, "mode": "append"})
        assert prep["is_rag_eligible"] is True
        assert len(prep["executable_blocks"]) == 1
        entries.append({
            "detected_mode": prep["detected_mode"],
            "executable_blocks": prep["executable_blocks"],
            "val_server_verified": False,
            "prompt": f"session_block_{idx}",
        })

    verified = code_validator.verify_blocks_with_sclang_scval(entries, sclang_path=exe, timeout_per_entry=8.0)
    assert len(verified) == len(entries), f"Expected all {len(entries)} session blocks to pass scval, got {len(verified)}"
    assert all(e.get("val_server_verified") is True for e in verified)


def test_all_knowledge_base_rag_blocks_compile_cleanly_in_sclang():
    exe = code_validator._find_sclang_executable()
    if not exe:
        pytest.skip("sclang executable not available")

    kb_files = sorted(glob.glob(os.path.join(SC_GEN_RAG, "knowledge_base", "*.scd")))
    assert kb_files, "No knowledge base .scd files found"

    all_blocks = []
    for path in kb_files:
        fname = os.path.basename(path)
        with open(path, encoding="utf-8") as f:
            text = f.read()
        segs = code_validator._extract_top_level_blocks_and_segments(text)
        b_idx = 0
        for seg in segs:
            if seg.get("type") == "block":
                all_blocks.append((fname, b_idx, seg["text"]))
                b_idx += 1

    assert len(all_blocks) >= 400

    proc = subprocess.Popen(
        [exe, "-i", "scval", "-u", "57137"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        cwd=os.path.dirname(exe),
    )
    output_buf = []
    buf_lock = threading.Lock()

    def _reader():
        while True:
            line = proc.stdout.readline()
            if not line:
                break
            with buf_lock:
                output_buf.append(line.decode("utf-8", errors="replace"))

    threading.Thread(target=_reader, daemon=True).start()

    try:
        deadline = time.time() + 15.0
        while time.time() < deadline:
            with buf_lock:
                if "Welcome to SuperCollider" in "".join(output_buf) or "compile done" in "".join(output_buf):
                    break
            time.sleep(0.1)

        failures = []
        with tempfile.TemporaryDirectory(prefix="kb_stress_") as tmpdir:
            for fname, b_idx, code in all_blocks:
                b_path = os.path.join(tmpdir, f"{fname}_{b_idx}.scd").replace("\\", "/")
                with open(b_path, "w", encoding="utf-8") as bf:
                    bf.write(code)
                cmd = (
                    f'var fn = thisProcess.interpreter.compileFile("{b_path}");\n'
                    f'if(fn.isNil) {{ "__KB_FAIL__".postln }} {{ "__KB_OK__".postln }};\n\x0c'
                )
                with buf_lock:
                    output_buf.clear()
                proc.stdin.write(cmd.encode("utf-8"))
                proc.stdin.flush()

                end = time.time() + 5.0
                status = "TIMEOUT"
                out = ""
                while time.time() < end:
                    with buf_lock:
                        out = "".join(output_buf)
                    if "__KB_OK__" in out:
                        status = "OK"
                        break
                    if "__KB_FAIL__" in out:
                        status = "FAIL"
                        break
                    time.sleep(0.01)

                if status != "OK":
                    failures.append(f"{fname} #{b_idx}: {status} -> {out.strip()[:200]}")

        assert not failures, f"{len(failures)} KB blocks failed sclang compilation:\n" + "\n".join(failures[:15])
    finally:
        try:
            proc.stdin.write(b"0.exit\n\x0c")
            proc.stdin.flush()
            proc.wait(timeout=2)
        except Exception:
            proc.kill()


def test_cpp_dictation_routing_and_transcription_safety_invariants():
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")

    with open(hpp_path, encoding="utf-8") as f:
        hpp = f.read()
    with open(cpp_path, encoding="utf-8") as f:
        cpp = f.read()

    # 1. Dictation routing is pinned to the tab that started dictation
    assert "bool mDictationTargetIsXAppend" in hpp
    assert "mDictationTargetIsXAppend = true;" in cpp
    assert "mDictationTargetIsXAppend = false;" in cpp
    assert cpp.count("mDictating\n        ? mDictationTargetIsXAppend") + cpp.count("mDictating\n                ? mDictationTargetIsXAppend") >= 2

    # 2. X-Append callback no longer blindly overwrites mAppendPrompt with setPlainText(prompt)
    assert "mAppendPrompt->setPlainText(prompt);" not in cpp

    # 3. appendXHistoryBlock detaches and re-anchors active live dictation preview
    assert "hadLivePreview" in cpp

    # 4. RAG-Feeder log distinguishes verified vs pending shutdown validation
    assert 'qRes["val_server_verified"].toBool(false)' in cpp

    # 5. Design fallback passes preserve_non_design so running Append voices are never wiped from context
    assert 'cmd["preserve_non_design"] = (mode == QStringLiteral("design"));' in cpp


def test_design_failsafe_preserves_running_append_voices_in_composition_state():
    """Reproduces the 13:35 session bug: after 4 Append voices were playing and a Design
    fallback ran, cmd_reset_composition_state wiped all Append Ndefs/Pbindefs so
    'Finalize todas as camadas' only saw the Design synth.
    """
    file_key = "test_design_failsafe_preserves_append_voices.scd"
    gui_backend._composition_states.pop(file_key, None)
    gui_backend._design_ran_in_session.pop(file_key, None)

    import sc_state_parser

    append_blocks = [
        "(\nNdef(\\cantoArcano, { |freq=220, amp=0.15, t_trig=1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;\n"
        "Pbindef(\\cantoArcanoSeq, \\dur, 1.0, \\freq, 220, \\t_trig, 1);\n"
        "Ndef(\\cantoArcano)[1] = \\set -> Pbindef(\\cantoArcanoSeq);\n)",
        "(\nNdef(\\luzRetorno, { |freq=330, amp=0.12, t_trig=1| Pan2.ar(SinOsc.ar(freq) * amp, 0) }).play;\n"
        "Pbindef(\\luzRetornoSeq, \\dur, 2.0, \\freq, 330, \\t_trig, 1);\n"
        "Ndef(\\luzRetorno)[1] = \\set -> Pbindef(\\luzRetornoSeq);\n)",
        "(\nNdef(\\mitoMaquina, { |freq=110, amp=0.16, t_trig=1| Pan2.ar(Saw.ar(freq) * amp, 0) }).play;\n"
        "Pbindef(\\mitoMaquinaSeq, \\dur, 0.5, \\freq, 110, \\t_trig, 1);\n"
        "Ndef(\\mitoMaquina)[1] = \\set -> Pbindef(\\mitoMaquinaSeq);\n)",
    ]
    state = "(Empty)"
    for blk in append_blocks:
        state = sc_state_parser.update_composition_state(state, blk)
    gui_backend._composition_states[file_key] = state

    design_fallback = """
    (
    ~synthGroup = Group.new(s);
    ~fxGroup = Group.after(~synthGroup);
    ~masterBus = Bus.audio(s, 2);
    SynthDef(\\zone1Voice, { |out=0, freq=220, gate=1|
        var env = EnvGen.kr(Env.adsr(0.01, 0.2, 0.5, 0.4), gate, doneAction: 2);
        Out.ar(out, Pan2.ar(Saw.ar(freq) * env * 0.2, 0));
    }).add;
    SynthDef(\\designMasterFx, { |inBus=0, out=0| Out.ar(out, In.ar(inBus, 2)); }).add;
    MIDIdef.noteOn(\\designNoteOn, { |vel, num| Synth(\\zone1Voice, [\\freq, num.midicps], ~synthGroup) });
    MIDIdef.noteOff(\\designNoteOff, { |vel, num| });
    ~mainWin = Window("Design Synth", Rect(100, 100, 400, 200)).front;
    )
    """

    res = gui_backend.cmd_reset_composition_state({
        "code": design_fallback,
        "active_file": file_key,
        "mode": "design",
        "preserve_design": True,
        "preserve_non_design": True,
        "reset_design_tracker": False,
    })
    new_state = res["composition_state"]
    pj = res["patch_state_json"]

    # ALL running Append Ndefs and Pbindefs MUST still be tracked!
    for nd in ("cantoArcano", "luzRetorno", "mitoMaquina"):
        assert nd in pj["ndefs"], f"Missing running Ndef {nd} after Design failsafe"
    for pb in ("cantoArcanoSeq", "luzRetornoSeq", "mitoMaquinaSeq"):
        assert pb in pj["pbindefs"], f"Missing running Pbindef {pb} after Design failsafe"

    # AND the new Design synth MUST ALSO be tracked!
    assert pj["design"]["active"] is True
    assert "zone1Voice" in pj["synthdefs"]
    assert "designNoteOn" in pj["design"]["mididefs"]
    assert "cantoArcano" in new_state and "Active Design Synth" in new_state

    # Cleanup
    gui_backend._composition_states.pop(file_key, None)
    gui_backend._design_ran_in_session.pop(file_key, None)


def test_design_timeouts_and_generate_tweak_system_messages():
    # 1. Verify gui_backend uses generous mode-aware timeouts for Design (150s) and Plan (75s)
    gb_path = os.path.join(SC_GEN_RAG, "gui_backend.py")
    with open(gb_path, encoding="utf-8") as f:
        gb = f.read()
    assert 'default_lean_timeout = 150.0 if mode == "design" else 90.0' in gb
    assert 'plan_data["timeout"] = data.get("plan_timeout", 75.0)' in gb
    assert 'default_code_timeout = 150.0 if mode == "design" else 110.0' in gb

    # 2. Verify Generate system messages require at least one tweak per possible parameter
    gen_msgs = [
        os.path.join(SC_GEN_RAG, "system_messages", "base", "system-instruction.md"),
        os.path.join(SC_GEN_RAG, "system_messages", "generate", "system-instruction-oneshot-plan.md"),
        os.path.join(SC_GEN_RAG, "system_messages", "generate", "system-instruction-oneshot-gen.md"),
        os.path.join(SC_GEN_RAG, "system_messages", "xappend_lean", "generate-lean-v1.md"),
    ]
    for p in gen_msgs:
        with open(p, encoding="utf-8") as f:
            txt = f.read().lower()
        assert "every possible parameter" in txt or "per possible parameter" in txt, (
            f"Missing per-parameter tweak requirement in {os.path.basename(p)}"
        )

    # 3. Verify Append fade-out instructions cover both Ndefs/Pbindefs AND Active Design Synth
    app_msg = os.path.join(SC_GEN_RAG, "system_messages", "append", "system-instruction-incremental-v3.md")
    with open(app_msg, encoding="utf-8") as f:
        app_txt = f.read()
    assert "Active Design Synth" in app_txt and ".clear(6)" in app_txt

