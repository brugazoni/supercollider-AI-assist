"""Regression & stress test suite for the 2026-12-01 X-Append session fixes:
1. STT transient filter: pre-roll energy + audio_copy measurement + realtime partial protection
2. Multi-Design synth preservation (no auto Window.closeAll / MIDIdef.freeAll) + openGui auto-wrap
3. ScPerfMixer multi-Design detection (\master & \masterSynth), Track FX outSynth routing, per-synth stop
4. Instant RAG priority Validation Server queue & pre-block insertion with stream offset shifting
5. Performance Mixer Synths tab & SC Window UI re-open wiring
"""

import os
import sys
import numpy as np
import pytest

SC_GEN_RAG = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
REPO_ROOT = os.path.abspath(os.path.join(SC_GEN_RAG, ".."))
if SC_GEN_RAG not in sys.path:
    sys.path.insert(0, SC_GEN_RAG)

import speech_denoiser as sd
import code_validator as cv


def test_stt_measure_audio_active_ms_accepts_short_preroll_speech_and_rejects_click():
    sr = 16000
    # 1. 20ms physical mic-switch click inside 1.5s silence -> should be < 60ms
    click_buf = np.zeros(int(sr * 1.5), dtype=np.float32)
    click_buf[4000:4320] = 0.25  # 20ms click
    click_ms = sd.measure_audio_active_ms(click_buf, sample_rate=sr)
    assert click_ms is not None
    assert click_ms < sd.DenoisedMicFeeder.MIN_VOICED_UTTERANCE_MS

    # 2. Short 1-2 word Portuguese command ("Finaliza.") captured mostly in 1.0s pre-roll
    speech_buf = np.zeros(int(sr * 3.55), dtype=np.float32)
    t = np.arange(int(sr * 0.45), dtype=np.float32) / sr
    # Soft -36 dBFS speech (0.016 amplitude) during pre-roll (0.2s..0.65s)
    speech_buf[int(sr * 0.2):int(sr * 0.65)] = 0.016 * np.sin(2 * np.pi * 220 * t)
    speech_ms = sd.measure_audio_active_ms(speech_buf, sample_rate=sr)
    assert speech_ms is not None
    assert speech_ms >= 400.0
    assert speech_ms >= sd.DenoisedMicFeeder.MIN_VOICED_UTTERANCE_MS


def test_stt_feeder_thresholds_and_gui_backend_realtime_guard():
    assert sd.DenoisedMicFeeder.MIN_VOICED_UTTERANCE_MS <= 60.0
    assert sd.DenoisedMicFeeder.ACTIVE_SPEECH_RMS_DB <= -52.0

    gb_path = os.path.join(SC_GEN_RAG, "gui_backend.py")
    with open(gb_path, encoding="utf-8") as f:
        src = f.read()
    assert "_saw_realtime_speech" in src
    assert "measure_audio_active_ms" in src


def test_design_reopenable_gui_wraps_salada_and_noticias_patterns():
    sample_design = """(
s.waitForBoot({
    var patch = (~saladaFerment = (
        masterBus: Bus.audio(s, 2),
        masterGroup: Group.tail(s)
    ));
    patch.master = Synth(\\saladaFerment_master, [\\in, patch.masterBus.index, \\out, 0], patch.masterGroup);
    defer {
        var win = Window("Vinagrete Fermentado", Rect(100, 100, 720, 520));
        patch.win = win;
        win.front;
    };
});
)"""
    out, fixes = cv.normalize_for_xappend(sample_design, mode="design", cleanup_previous_design=False)
    assert "~saladaFerment[\\openGui] = {" in out
    assert "~saladaFerment[\\openGui].value;" in out
    assert "Window.closeAll" not in out
    assert "MIDIdef.freeAll" not in out
    assert any("openGui" in fx for fx in fixes)

    # Idempotency: running again should not double-wrap
    out2, wrapped2 = cv.ensure_design_reopenable_gui(out)
    assert wrapped2 is False
    assert out2 == out


def test_gui_backend_preserves_multiple_design_synths_by_default():
    gb_path = os.path.join(SC_GEN_RAG, "gui_backend.py")
    with open(gb_path, encoding="utf-8") as f:
        src = f.read()
    assert 'data.get("cleanup_previous_design", False)' in src


def test_cpp_instant_rag_validation_queue_and_pre_block_insertion():
    hpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(hpp_path, encoding="utf-8") as f:
        hpp = f.read()
    with open(cpp_path, encoding="utf-8") as f:
        cpp = f.read()

    assert "QList<ValidationRequest> mValidationQueue;" in hpp
    assert "void processValidationQueue();" in hpp
    assert "void shiftActiveStreamOffsets(Document* doc, int insertPos, int deltaLen);" in hpp
    assert "bool highPriority = false" in hpp
    assert "shiftActiveStreamOffsets(doc, activeBlockStart, chunk.length());" in cpp
    assert "true /* highPriority */" in cpp
    assert "processValidationQueue();" in cpp


def test_cpp_and_sc_perf_mixer_synths_tab_and_multi_design_fx():
    sc_mixer = os.path.join(REPO_ROOT, "SCClassLibrary", "scide_scqt", "ScPerfMixer.sc")
    sc_ide = os.path.join(REPO_ROOT, "SCClassLibrary", "scide_scqt", "ScIDE.sc")
    pm_hpp = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "perf_mixer_widget.hpp")
    pm_cpp = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "perf_mixer_widget.cpp")

    with open(sc_mixer, encoding="utf-8") as f:
        mixer_src = f.read()
    with open(sc_ide, encoding="utf-8") as f:
        ide_src = f.read()
    with open(pm_hpp, encoding="utf-8") as f:
        hpp_src = f.read()
    with open(pm_cpp, encoding="utf-8") as f:
        cpp_src = f.read()

    assert "*detectActiveDesigns {" in mixer_src
    assert "\\master, \\globalFx" in mixer_src
    assert "*stopDesignTrack {" in mixer_src
    assert "*openDesignUi {" in mixer_src
    assert "*requestOpenDesignUi {" in mixer_src
    assert "Group.before(grp)" in mixer_src
    assert "*perfMixerOpenDesignUi" in ide_src
    assert "QTabWidget* mViewTabs" in hpp_src
    assert "void rebuildSynthsTab();" in hpp_src
    assert 'perfMixerOpenDesignUi' in cpp_src
    assert 'Synths (%1)' in cpp_src


def test_default_preset_is_audacious_lean_on_boot():
    import json
    slots_path = os.path.join(SC_GEN_RAG, "openrouter_slots.json")
    with open(slots_path, encoding="utf-8") as f:
        slots = json.load(f)
    assert slots.get("active_x_preset") == "Audacious (Lean)"

    cpp_path = os.path.join(REPO_ROOT, "editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    with open(cpp_path, encoding="utf-8") as f:
        cpp = f.read()
    assert 'mActiveXPresetName = QStringLiteral("Audacious (Lean)");' in cpp
    assert 'else if (mXLeanPromptCheck && mXUseKbCheck)' in cpp

