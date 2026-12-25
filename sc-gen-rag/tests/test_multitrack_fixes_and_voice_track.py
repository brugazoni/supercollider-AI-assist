r"""
Automated contract + live sclang.exe runtime tests for:
  1. Multitrack audio rendering & export bug fixes:
     - Bug 1: Design-track dead-group reconcile thrashing prevention (no fallthrough after freed masterFx,
       and dead stripGroup nodeID blacklisting after startup grace period).
     - Bug 2: Standalone Compose Pbindef routing via Pbindef(pkey, \out, ..., \group, ...) instead of
       shadowed pdef.set(...).
     - Bug 3: Startup grace period (0.6s) + startTrackRecordingWhenReady (/n_go gated DiskOut) +
       C++ wavHasNonSilentAudio filtering.
     - Bug 4: C++ disk-space pre-check, truncated file cleanup, non-destructive partial export return,
       and lazy post-CmdPeriod master recording restart.
  2. Persistent Performer Voice live audio track feature:
     - ScPerfMixer SynthDef \scPerfMixerVoiceIn2, setVoiceEnabled / setVoiceGain / setVoiceInBus,
       persistence across Ndef clears & CmdPeriod, and synchronized X-Append + PerfMixer UI controls.
"""

import os
import subprocess
import tempfile

import pytest

SC_GEN_RAG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(SC_GEN_RAG)


def _read_repo_file(*parts):
    with open(os.path.join(REPO_ROOT, *parts), "r", encoding="utf-8") as f:
        return f.read()


def test_multitrack_bug_fixes_contracts():
    sc_mixer = _read_repo_file("SCClassLibrary", "scide_scqt", "ScPerfMixer.sc")
    pm_cpp = _read_repo_file("editors", "sc-ide", "widgets", "perf_mixer_widget.cpp")

    # Bug 1: No fallthrough to dictGroup when terminal synth is already in freedDesignIds
    assert "var hasFreedTermSynth = false;" in sc_mixer
    assert "if(dictSynth.notNil or: { dictGroup.notNil and: { hasFreedTermSynth.not } })" in sc_mixer
    assert "age > 0.6 and: { tr[\\stripGroup].isPlaying.not }" in sc_mixer

    # Bug 2: Pbindef routing overrides PbindProxy keys directly (not shadowed pdef.envir)
    assert "Pbindef(pkey, \\out, trackBus.index, \\group, pbindSourceGroup.nodeID);" in sc_mixer
    assert "Pbindef(pkey, \\out, orig[\\out], \\group, orig[\\group]);" in sc_mixer

    # Bug 3: /n_go-gated DiskOut attachment + C++ all-silence WAV filter
    assert "*startTrackRecordingWhenReady { |id, tr|" in sc_mixer
    assert "bool wavHasNonSilentAudio(const QString& wavPath)" in pm_cpp
    assert "if (!wavHasNonSilentAudio(info.rawPath))" in pm_cpp

    # Bug 4: Disk-space pre-check, truncated WAV removal, non-destructive partial export return
    assert "QFile::remove(dstPath);" in pm_cpp
    assert "Insufficient Disk Space" in pm_cpp
    assert "// CRITICAL: Return false on partial failure so caller does NOT delete the raw buffer!" in pm_cpp


def test_performer_voice_feature_contracts():
    sc_ide = _read_repo_file("SCClassLibrary", "scide_scqt", "ScIDE.sc")
    sc_mixer = _read_repo_file("SCClassLibrary", "scide_scqt", "ScPerfMixer.sc")
    pm_hpp = _read_repo_file("editors", "sc-ide", "widgets", "perf_mixer_widget.hpp")
    pm_cpp = _read_repo_file("editors", "sc-ide", "widgets", "perf_mixer_widget.cpp")
    ai_hpp = _read_repo_file("editors", "sc-ide", "widgets", "ai_assist_widget.hpp")
    ai_cpp = _read_repo_file("editors", "sc-ide", "widgets", "ai_assist_widget.cpp")
    mw_cpp = _read_repo_file("editors", "sc-ide", "widgets", "main_window.cpp")

    # ScIDE handlers
    assert "*perfMixerSetVoiceEnabled" in sc_ide
    assert "*perfMixerSetVoiceGain" in sc_ide
    assert "*perfMixerSetVoiceInBus" in sc_ide

    # ScPerfMixer DSP + API
    assert "SynthDef(\\scPerfMixerVoiceIn2" in sc_mixer
    assert "SoundIn.ar(inBus)" in sc_mixer
    assert "*setVoiceEnabled { |flag|" in sc_mixer
    assert "*setVoiceGain { |amp|" in sc_mixer
    assert "*setVoiceInBus { |ch|" in sc_mixer
    assert "desired['voice:performer']" in sc_mixer

    # PerfMixerWidget controls & sync
    assert "void setPerformerVoiceEnabled(bool enabled);" in pm_hpp
    assert "void setPerformerVoiceVolumeDb(float db);" in pm_hpp
    assert "void setPerformerVoiceInputChannel(int ch);" in pm_hpp
    assert "void performerVoiceStateChanged(bool enabled, float volumeDb, int inputChannel);" in pm_hpp
    assert 'if (kind == QStringLiteral("voice"))' in pm_cpp
    assert 'QStringLiteral("VOX")' in pm_cpp

    # X-Append AiAssistWidget controls & MainWindow two-way wiring
    assert "mXVoiceOutBtn" in ai_hpp and "mXVoiceOutBtn" in ai_cpp
    assert "mXVoiceVolSlider" in ai_hpp and "mXVoiceVolSlider" in ai_cpp
    assert "performerVoiceEnabledRequested" in ai_hpp and "performerVoiceEnabledRequested" in mw_cpp
    assert "performerVoiceVolumeDbRequested" in ai_hpp and "performerVoiceVolumeDbRequested" in mw_cpp
    assert "performerVoiceStateChanged" in mw_cpp

    # Hardening contracts: auto-enable Voice Out on STT start, node ordering, dead voiceSynth recovery, boot resync
    assert "voiceSourceGroup.moveBefore(pbindReturnGroup)" in sc_mixer
    assert "tr[\\voiceSynth].isNil or: { tr[\\voiceSynth].isPlaying.not }" in sc_mixer
    assert "if (isNewTrack && id == QStringLiteral(\"voice:performer\"))" in pm_cpp
    assert "[VOICE OUT]</span> Live microphone routed to sound system" in ai_cpp


def test_rag_offline_first_and_stt_codegen_speedups(monkeypatch):
    """Verify offline-first RAG embedding load, shared HTTP/TLS pooling, and fast STT parameters."""
    import sys
    if SC_GEN_RAG not in sys.path:
        sys.path.insert(0, SC_GEN_RAG)
    import rag_engine
    import llm_engine

    # 1. RAG offline-first contract
    rag_src = _read_repo_file("sc-gen-rag", "rag_engine.py")
    assert '"local_files_only": True' in rag_src
    assert "_rag_init_lock" in rag_src

    calls = []

    class FakeEmbeddings:
        def __init__(self, model_name=None, model_kwargs=None):
            calls.append((model_name, model_kwargs))

    monkeypatch.setattr(rag_engine, "_cached_embedding_func", None)
    monkeypatch.setattr(rag_engine, "HuggingFaceEmbeddings", FakeEmbeddings)
    emb1 = rag_engine.get_embedding_function()
    emb2 = rag_engine.get_embedding_function()
    assert emb1 is emb2
    assert len(calls) == 1
    assert calls[0][1] == {"local_files_only": True}

    # 2. HTTP/TLS connection pool reuse & safe cancel (never closes shared pool)
    pool_a = llm_engine._get_pooled_httpx_client("openrouter")
    pool_b = llm_engine._get_pooled_httpx_client("openrouter")
    assert pool_a is not None and pool_a is pool_b

    monkeypatch.setattr(llm_engine.config, "OPENROUTER_API_KEY", "sk-test-pool")
    c1 = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6.1-sol")
    c2 = llm_engine.LLMClient(provider="openrouter", model_name="openai/gpt-6.1-sol")
    assert c1._uses_shared_http_pool is True
    assert c2._uses_shared_http_pool is True
    c1.cancel()
    assert not pool_a.is_closed

    # 3. Fast STT parameters (with early_transcription_on_silence=0 backlog invariant preserved)
    gb_src = _read_repo_file("sc-gen-rag", "gui_backend.py")
    assert "post_speech_silence_duration=1.15" in gb_src
    assert "early_transcription_on_silence=0" in gb_src
    assert "beam_size=1" in gb_src
    assert "batch_size=8" in gb_src


def test_sclang_multitrack_fixes_and_voice_track_runtime():
    """
    Live sclang.exe runtime verification:
      1. Compiles the full SCClassLibrary (verifying zero syntax/compile errors).
      2. Tests Bug 1 fix: freed masterFx in Design Event dict must NOT fall through to dictGroup/dictBus.
      3. Tests Bug 2 fix: Pbindef with explicit \\out key gets its PbindProxy \\out overridden and restored.
      4. Tests Performer Voice track state API: setVoiceEnabled, setVoiceGain, setVoiceInBus.
    """
    sclang_exe = os.path.join(REPO_ROOT, "build", "editors", "sc-ide", "Release", "sclang.exe")
    if not os.path.isfile(sclang_exe):
        pytest.skip(f"sclang.exe not found at {sclang_exe}")

    sc_script = r"""
(
try {
ScPerfMixer.forceTestMode = true;
ScPerfMixer.initForIDE(Server.default);

// 1. Test Bug 1 fix: Design Event with freed masterFx + leftover group/bus must NOT be detected!
~mockMaster = Synth.basicNew(\nucleoAlturasMasterFx, Server.default, 3001);
~mockGroup = Group.basicNew(Server.default, 3002);
~mockBus = Bus(\audio, 24, 2, Server.default);
~nucleoAlturas = (
    masterFx: ~mockMaster,
    fxGroup: ~mockGroup,
    masterBus: ~mockBus
);

// Before freeing masterFx, detectActiveDesigns should find 1 design (outSynth mode)
~dBefore = ScPerfMixer.detectActiveDesigns;
if(~dBefore.size != 1 or: { ~dBefore[0][\mode] != "outSynth" }) {
    ("FAIL: expected 1 outSynth design before free, got " ++ ~dBefore).postln;
    1.exit;
};

// Simulate masterFx being freed via NodeWatcher / freedDesignIds
~mockMaster.changed(\n_end);
// Verify detectActiveDesigns now returns 0 designs (NO fallthrough to dead fxGroup/inPlaceBus!)
~dAfter = ScPerfMixer.detectActiveDesigns;
if(~dAfter.size != 0) {
    ("FAIL: Bug 1 regression! Dead Design fell through to " ++ ~dAfter).postln;
    1.exit;
};

// 2. Test Bug 2 fix: Pbindef explicit \out key override via Pbindef(pkey, \out, ..., \group, ...)
Pbindef(\testComposeVoice, \instrument, \default, \out, 16, \dur, 0.5);
~origOut = Pbindef(\testComposeVoice).source.at(\out).source;
if(~origOut != 16) {
    ("FAIL: expected initial Pbindef out=16, got " ++ ~origOut).postln;
    1.exit;
};
Pbindef(\testComposeVoice, \out, 42, \group, 1005);
~newOut = Pbindef(\testComposeVoice).source.at(\out).source;
~newGrp = Pbindef(\testComposeVoice).source.at(\group).source;
if(~newOut != 42 or: { ~newGrp != 1005 }) {
    ("FAIL: Bug 2 regression! Pbindef out/group not overridden: " ++ [~newOut, ~newGrp]).postln;
    1.exit;
};
Pbindef(\testComposeVoice, \out, 16, \group, nil);
~restoredOut = Pbindef(\testComposeVoice).source.at(\out).source;
if(~restoredOut != 16) {
    ("FAIL: Pbindef out not restored to 16: " ++ ~restoredOut).postln;
    1.exit;
};

// 3. Test Performer Voice live audio track state API
if(ScPerfMixer.voiceEnabled != false) {
    "FAIL: voiceEnabled should default to false (feedback safety)".postln;
    1.exit;
};
ScPerfMixer.setVoiceEnabled(true);
ScPerfMixer.setVoiceGain(0.5);
ScPerfMixer.setVoiceInBus(1);
if(ScPerfMixer.voiceEnabled != true) { "FAIL: voiceEnabled did not turn on".postln; 1.exit };
if((ScPerfMixer.voiceGain - 0.5).abs > 0.001) { "FAIL: voiceGain did not update".postln; 1.exit };
if(ScPerfMixer.voiceInBus != 1) { "FAIL: voiceInBus did not update".postln; 1.exit };

// Verify voiceGain clipping safety (0.0..4.0) and negative inBus clamping (>= 0)
ScPerfMixer.setVoiceGain(99.0);
ScPerfMixer.setVoiceInBus(-3);
if((ScPerfMixer.voiceGain - 4.0).abs > 0.001) { "FAIL: voiceGain not clipped to 4.0".postln; 1.exit };
if(ScPerfMixer.voiceInBus != 0) { "FAIL: voiceInBus not clamped to 0".postln; 1.exit };

ScPerfMixer.setVoiceEnabled(false);
if(ScPerfMixer.voiceEnabled != false) { "FAIL: voiceEnabled did not turn off".postln; 1.exit };

"PASS: ALL_MULTITRACK_FIXES_AND_VOICE_TRACK_VERIFIED".postln;
0.exit;
} { |err|
    ("EXCEPTION: " ++ err.errorString).postln;
    1.exit;
};
)
"""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmpdir:
        script_path = os.path.join(tmpdir, "multitrack_fixes_and_voice_test.scd")
        out_path = os.path.join(tmpdir, "multitrack_fixes_and_voice_out.txt")
        with open(script_path, "w", encoding="utf-8") as tf:
            tf.write(sc_script)
        with open(out_path, "w", encoding="utf-8") as out_f:
            proc = subprocess.Popen(
                [sclang_exe, "-i", "scqt", script_path],
                cwd=os.path.dirname(sclang_exe),
                stdin=subprocess.DEVNULL,
                stdout=out_f,
                stderr=subprocess.STDOUT,
            )
            try:
                rc = proc.wait(timeout=25)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
                rc = -1
        with open(out_path, "r", encoding="utf-8", errors="replace") as f:
            out = f.read()
        assert rc == 0, f"sclang failed (rc={rc}):\n{out[-2000:]}"
        assert "PASS: ALL_MULTITRACK_FIXES_AND_VOICE_TRACK_VERIFIED" in out, f"Missing PASS marker:\n{out[-2000:]}"
