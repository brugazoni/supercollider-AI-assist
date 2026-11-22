import json
import os
import subprocess
import sys
import tempfile
import time
import types
from pathlib import Path

import pytest

import gui_backend


REPO_ROOT = Path(__file__).resolve().parents[2]
SCLANG_EXE = REPO_ROOT / "build" / "editors" / "sc-ide" / "Release" / "sclang.exe"
if not SCLANG_EXE.exists():
    SCLANG_EXE = REPO_ROOT / "build" / "lang" / "Release" / "sclang.exe"


def test_sclang_per_track_midi_routing_multi_controller_and_multi_synth():
    """Live sclang stress test: independent multi-controller & shared-controller routing across 2 Design synths."""
    assert SCLANG_EXE.exists(), f"sclang.exe not found at {SCLANG_EXE}"

    sc_script = r"""
    (
        try {
            var padHits = List.new, bassHits = List.new;
            var ok = true;
            var check = { |cond, label|
                if(cond.not) {
                    ("FAIL: " ++ label).postln;
                    ok = false;
                } {
                    ("PASS: " ++ label).postln;
                };
            };

            ScPerfMixer.forceTestMode = true;

            MIDIdef.freeAll;
            MIDIdef.noteOn(\padSynth_noteOn, { |vel, num, chan, src| padHits.add([src, num]) });
            MIDIdef.cc(\padSynth_cc, { |val, num, chan, src| });
            MIDIdef.noteOn(\bassSynth_noteOn, { |vel, num, chan, src| bassHits.add([src, num]) });
            MIDIdef.cc(\bassSynth_cc, { |val, num, chan, src| });

            ScPerfMixer.designMidiRoutes['design:padSynth'] = (
                spec: "auto",
                midiDefKeys: IdentitySet.newFrom([\padSynth_noteOn, \padSynth_cc])
            );
            ScPerfMixer.designMidiRoutes['design:bassSynth'] = (
                spec: "auto",
                midiDefKeys: IdentitySet.newFrom([\bassSynth_noteOn, \bassSynth_cc])
            );

            // 1) Independent routing: Controller A (1001) -> padSynth, Controller B (2002) -> bassSynth
            ScPerfMixer.requestSetTrackMidi(0, "design:padSynth|uid:1001|Controller A");
            ScPerfMixer.requestSetTrackMidi(0, "design:bassSynth|uid:2002|Controller B");

            MIDIIn.doNoteOnAction(1001, 0, 60, 100);
            MIDIIn.doNoteOnAction(2002, 0, 36, 110);
            check.(padHits.size == 1 and: { padHits[0] == [1001, 60] }, "independent_pad_only_ctrlA");
            check.(bassHits.size == 1 and: { bassHits[0] == [2002, 36] }, "independent_bass_only_ctrlB");

            // 2) Shared single controller: Controller A (1001) -> BOTH padSynth and bassSynth
            padHits.clear; bassHits.clear;
            ScPerfMixer.requestSetTrackMidi(0, "design:bassSynth|uid:1001|Controller A");
            MIDIIn.doNoteOnAction(1001, 0, 64, 90);
            MIDIIn.doNoteOnAction(2002, 0, 48, 90);
            check.(padHits.size == 1 and: { padHits[0] == [1001, 64] }, "shared_ctrlA_hits_pad");
            check.(bassHits.size == 1 and: { bassHits[0] == [1001, 64] }, "shared_ctrlA_hits_bass");

            // 3) Mute/disconnect bassSynth MIDI ("none") while padSynth stays on Controller A
            padHits.clear; bassHits.clear;
            ScPerfMixer.requestSetTrackMidi(0, "design:bassSynth|none");
            MIDIIn.doNoteOnAction(1001, 0, 67, 80);
            check.(padHits.size == 1, "none_keeps_pad_active");
            check.(bassHits.size == 0, "none_blocks_bass");

            // 4) Re-enable bassSynth in Omni mode -> responds to BOTH Controller A and Controller B
            padHits.clear; bassHits.clear;
            ScPerfMixer.requestSetTrackMidi(0, "design:bassSynth|omni");
            MIDIIn.doNoteOnAction(1001, 0, 50, 80);
            MIDIIn.doNoteOnAction(2002, 0, 52, 80);
            check.(padHits.size == 1 and: { padHits[0] == [1001, 50] }, "omni_bass_does_not_affect_pad");
            check.(bassHits.size == 2, "omni_bass_receives_both_controllers");

            MIDIdef.freeAll;
            if(ok) { "ALL_MIDI_ROUTE_TESTS_PASSED".postln; 0.exit } { "MIDI_ROUTE_TESTS_FAILED".postln; 1.exit };
        } { |err|
            err.reportError;
            1.exit;
        };
    )
    """

    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp_dir:
        sc_path = os.path.join(tmp_dir, "midi_route_test.scd")
        out_path = os.path.join(tmp_dir, "sclang_out.txt")
        with open(sc_path, "w", encoding="utf-8") as tf:
            tf.write(sc_script)

        # Redirect stdout/stderr to a file rather than a pipe so child scsynth
        # processes spawned by startup.scd cannot hold the pipe open after sclang exits.
        with open(out_path, "w", encoding="utf-8") as out_f:
            proc = subprocess.Popen(
                [str(SCLANG_EXE), "-i", "scqt", sc_path],
                cwd=str(SCLANG_EXE.parent),
                stdin=subprocess.DEVNULL,
                stdout=out_f,
                stderr=subprocess.STDOUT,
            )
            try:
                rc = proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
                rc = -1

        combined = Path(out_path).read_text(encoding="utf-8", errors="replace")
        assert rc == 0, f"sclang failed (rc={rc}):\n{combined}"
        assert "ALL_MIDI_ROUTE_TESTS_PASSED" in combined, f"Missing pass marker:\n{combined}"


def test_english_stt_plugged_in_and_pt_br_remains_default(monkeypatch, capture_daemon_stdout):
    """Verify English STT ('en') works end-to-end in gui_backend while UI defaults to Portuguese (BR) ('pt')."""
    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None
    gui_backend._dictation_muted = False

    captured_kwargs = {}
    callbacks = {}

    class FakeRecorder:
        def __init__(self, **kwargs):
            captured_kwargs.update(kwargs)
            callbacks["partial"] = kwargs.get("on_realtime_transcription_update")
            self._stopped = False

        def text(self, on_final):
            callbacks["final"] = on_final
            while not self._stopped and gui_backend._dictation_active:
                time.sleep(0.01)

        def stop(self):
            self._stopped = True

        def shutdown(self):
            self._stopped = True

    monkeypatch.setattr(gui_backend, "_select_best_microphone_device_index", lambda req=None: (0, "Test Mic"))
    fake_mod = types.ModuleType("RealtimeSTT")
    fake_mod.AudioToTextRecorder = FakeRecorder
    monkeypatch.setitem(sys.modules, "RealtimeSTT", fake_mod)

    try:
        res = gui_backend.cmd_start_dictation({"model": "large-v3-turbo", "language": "en"})
        assert res["status"] == "dictation_starting"

        deadline = time.time() + 10.0
        while "final" not in callbacks and time.time() < deadline:
            time.sleep(0.02)
        assert "final" in callbacks
        assert captured_kwargs.get("language") == "en"

        callbacks["partial"]("add a warm analog bass")
        callbacks["final"]("add a warm analog bass with filter sweep")
    finally:
        gui_backend.cmd_stop_dictation({})
        t = gui_backend._dictation_thread
        if t and t.is_alive():
            t.join(timeout=2.0)

    events = [json.loads(l) for l in capture_daemon_stdout.getvalue().splitlines() if l.strip()]
    started = [e for e in events if e.get("type") == "dictation_started"]
    finals = [e for e in events if e.get("type") == "dictation_final"]
    assert started and started[0]["language"] == "en"
    assert finals and finals[0]["text"] == "add a warm analog bass with filter sweep"

    # Verify UI keeps pt-BR as default (index 0) and exposes English ('en') on both Append and X-Append
    ai_cpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp").read_text(encoding="utf-8")
    assert 'mDictLangCombo->addItem(tr("Português (BR)"), QStringLiteral("pt"));' in ai_cpp
    assert 'mDictLangCombo->addItem(tr("English"), QStringLiteral("en"));' in ai_cpp
    assert 'mDictLangCombo->setCurrentIndex(0);' in ai_cpp
    assert 'mXDictLangCombo->addItem(tr("Português (BR)"), QStringLiteral("pt"));' in ai_cpp
    assert 'mXDictLangCombo->addItem(tr("English"), QStringLiteral("en"));' in ai_cpp
    assert 'mXDictLangCombo->setCurrentIndex(0);' in ai_cpp


def test_cpp_mixer_midi_routing_wiring():
    pm_cpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "perf_mixer_widget.cpp").read_text(encoding="utf-8")
    mw_cpp = (REPO_ROOT / "editors" / "sc-ide" / "widgets" / "main_window.cpp").read_text(encoding="utf-8")
    scide_sc = (REPO_ROOT / "SCClassLibrary" / "scide_scqt" / "ScIDE.sc").read_text(encoding="utf-8")

    for sym in ("perfMixerSetTrackMidi", "perfMixerTrackMidiRoute", "setMidiSourcesList", "setTrackMidiSource", "mMidiRefreshBtn"):
        assert sym in pm_cpp, f"Missing {sym} in perf_mixer_widget.cpp"
    assert "designMidiSourcesUpdated" in mw_cpp and "setMidiSourcesList" in mw_cpp
    assert "refreshMidiControllersRequested" in mw_cpp
    assert "*perfMixerSetTrackMidi" in scide_sc
