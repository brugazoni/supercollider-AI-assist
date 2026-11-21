import json
import time
from pathlib import Path
import pytest

import gui_backend


@pytest.fixture(autouse=True)
def reset_dictation_state():
    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None
    gui_backend._dictation_muted = False
    yield
    gui_backend.cmd_stop_dictation({})
    t = gui_backend._dictation_thread
    if t and t.is_alive():
        t.join(timeout=2.0)
    gui_backend._dictation_active = False
    gui_backend._dictation_recorder = None
    gui_backend._dictation_thread = None


def test_stt_loading_event_and_streaming_partials_stress(monkeypatch, capture_daemon_stdout):
    """Stress test dictation_loading -> dictation_started -> rapid partial stream + revisions -> transcribing -> final."""
    captured_kwargs = {}
    callbacks = {}

    class FakeRecorder:
        def __init__(self, **kwargs):
            captured_kwargs.update(kwargs)
            callbacks["partial"] = kwargs.get("on_realtime_transcription_update")
            callbacks["transcribing"] = kwargs.get("on_transcription_start")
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
    import sys, types
    fake_mod = types.ModuleType("RealtimeSTT")
    fake_mod.AudioToTextRecorder = FakeRecorder
    monkeypatch.setitem(sys.modules, "RealtimeSTT", fake_mod)

    res = gui_backend.cmd_start_dictation({"model": "large-v3-turbo", "language": "pt"})
    assert res["status"] == "dictation_starting"

    deadline = time.time() + 3.0
    while "final" not in callbacks and time.time() < deadline:
        time.sleep(0.01)
    assert "final" in callbacks

    # Verify tightened realtime_processing_pause for responsive streaming
    assert captured_kwargs.get("enable_realtime_transcription") is True
    assert captured_kwargs.get("realtime_processing_pause") == pytest.approx(0.15)

    # Burst 40 partial updates including incremental growth, Whisper word revision, and blank skips
    partials = [
        "",
        "   ",
        "adiciona",
        "adiciona um",
        "adiciona um baixo",
        "adiciona um baixo grave",
        "adiciona um baixo profundo com filtro",  # revision of "grave" -> "profundo"
        "adiciona um baixo profundo com filtro ressonante",
    ] * 5
    for p in partials:
        callbacks["partial"](p)

    callbacks["transcribing"]()
    callbacks["final"]("adiciona um baixo profundo com filtro ressonante")

    gui_backend.cmd_stop_dictation({})
    t = gui_backend._dictation_thread
    if t:
        t.join(timeout=2.0)

    raw_lines = [l for l in capture_daemon_stdout.getvalue().splitlines() if l.strip()]
    events = [json.loads(l) for l in raw_lines]
    types_seen = [e.get("type") for e in events]

    assert "dictation_loading" in types_seen
    assert "dictation_started" in types_seen
    assert types_seen.index("dictation_loading") < types_seen.index("dictation_started")
    assert "dictation_partial" in types_seen
    assert "dictation_transcribing" in types_seen
    assert "dictation_final" in types_seen

    partial_events = [e for e in events if e.get("type") == "dictation_partial"]
    # Blank partials must be filtered out: 6 non-empty * 5 = 30
    assert len(partial_events) == 30
    assert partial_events[-1]["text"] == "adiciona um baixo profundo com filtro ressonante"

    final_events = [e for e in events if e.get("type") == "dictation_final"]
    assert len(final_events) == 1
    assert final_events[0]["text"] == "adiciona um baixo profundo com filtro ressonante"


def test_cpp_streaming_stt_and_boot_dim_wiring():
    repo_root = Path(__file__).resolve().parents[2]
    cpp = (repo_root / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.cpp").read_text(encoding="utf-8")
    hpp = (repo_root / "editors" / "sc-ide" / "widgets" / "ai_assist_widget.hpp").read_text(encoding="utf-8")

    for sym in (
        "mBootLoadingBanner",
        "mDictationLoading",
        "updateBootLoadingState",
        "updateLiveDictationPartial",
        "advanceLiveDictationReveal",
        "renderLiveDictationPreview",
        "commitLiveDictationFinal",
        "clearLiveDictationPreview",
    ):
        assert sym in hpp, f"Missing {sym} in ai_assist_widget.hpp"
        assert sym in cpp, f"Missing {sym} in ai_assist_widget.cpp"

    assert "QGraphicsOpacityEffect" in cpp
    assert 'type == "dictation_loading"' in cpp
