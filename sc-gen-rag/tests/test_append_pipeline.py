import pytest
import json
import time

@pytest.fixture
def mock_llm_client(monkeypatch):
    class MockClient:
        def __init__(self, *args, **kwargs):
            pass
        def generate(self, prompt, sys_prompt, *args, **kwargs):
            return "(\nNdef(\\testTone, { SinOsc.ar(440) * 0.1 ! 2 }).play;\n)", {"tokens": 50}
            
    import gui_backend
    monkeypatch.setattr(gui_backend, '_resolve_model', lambda x: ("mock", "mock-model"))
    
    import sys
    import types
    fake_module = types.ModuleType("llm_engine")
    fake_module.LLMClient = MockClient
    sys.modules["llm_engine"] = fake_module
    
    yield MockClient
    if "llm_engine" in sys.modules:
        del sys.modules["llm_engine"]


def test_append_returns_code(mock_llm_client, capture_daemon_stdout, monkeypatch):
    import gui_backend
    monkeypatch.setattr(gui_backend, 'config', type('obj', (object,), {'AVAILABLE_MODELS': {}}))
    monkeypatch.setattr(gui_backend, 'utils', type('obj', (object,), {'append_to_session_log': lambda *args, **kwargs: None}))
    monkeypatch.setattr(gui_backend, '_read_scd', lambda x: "")
    
    res = gui_backend.cmd_append({
        "prompt": "test",
        "active_file": "test.scd",
        "use_kb": False
    })
    
    assert "Ndef(\\testTone" in res["code"]
    assert "last_stats" in res


def test_append_with_composition_state_caching(mock_llm_client, capture_daemon_stdout, monkeypatch):
    import gui_backend
    monkeypatch.setattr(gui_backend, 'config', type('obj', (object,), {'AVAILABLE_MODELS': {}}))
    monkeypatch.setattr(gui_backend, 'utils', type('obj', (object,), {'append_to_session_log': lambda *args, **kwargs: None}))
    monkeypatch.setattr(gui_backend, '_read_scd', lambda x: "")
    
    # Pre-populate cache with an existing Ndef
    gui_backend._composition_states["test.scd"] = "Active Ndefs:\n- \\cachedPad"
    
    res = gui_backend.cmd_append({
        "prompt": "test",
        "active_file": "test.scd",
        "composition_state": "Active Ndefs:\n- \\kick",
        "use_kb": False,
    })
    
    # Should preserve the cached state (\cachedPad) rather than the overridden payload (\kick), plus add \testTone
    assert "\\cachedPad" in res["new_composition_state"]
    assert "\\testTone" in res["new_composition_state"]
    assert "\\kick" not in res["new_composition_state"]


def test_append_fires_deterministic_state_update(mock_llm_client, capture_daemon_stdout, monkeypatch):
    import gui_backend
    monkeypatch.setattr(gui_backend, 'config', type('obj', (object,), {'AVAILABLE_MODELS': {}}))
    monkeypatch.setattr(gui_backend, 'utils', type('obj', (object,), {'append_to_session_log': lambda *args, **kwargs: None}))
    monkeypatch.setattr(gui_backend, '_read_scd', lambda x: "")
    
    gui_backend._composition_states.clear()
    
    gui_backend.cmd_append({
        "prompt": "test",
        "active_file": "test2.scd",
        "use_kb": False
    })
    
    assert "test2.scd" in gui_backend._composition_states
    assert "\\testTone" in gui_backend._composition_states["test2.scd"]
