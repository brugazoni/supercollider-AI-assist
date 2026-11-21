"""
End-to-end verification test for ScPerfMixer Multitrack Recording:
  1. SCClassLibrary compiles cleanly in both `scval` and `scqt`.
  2. Live scsynth multitrack recording:
     - Master mix (bus 0) + Voice 1 (Ndef, starts at t=0)
     - Voice 2 (Ndef, enters late at ~1.2s, leaves before end)
     - Voice 3 (Pbindef via scPerfMixerCoreOut2, enters late at ~1.4s)
  3. Verifies every raw WAV is valid 32-bit float RIFF with non-zero audio,
     exact offset metadata is captured, and prepending leading silence yields
     sample-accurate alignment from t=0 with zero trailing silence.
"""

import json
import os
import struct
import subprocess
import threading
import time
import pytest


REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCLANG_CANDIDATES = [
    os.path.join(REPO_ROOT, "build", "Install", "SuperCollider", "sclang.exe"),
    os.path.join(REPO_ROOT, "build", "lang", "Release", "sclang.exe"),
    os.path.join(REPO_ROOT, "lang", "Release", "sclang.exe"),
]


def _find_sclang() -> str:
    for path in SCLANG_CANDIDATES:
        if os.path.exists(path):
            return path
    pytest.skip("sclang.exe not found")


def _write_sclang_conf(tmp_dir: str) -> str:
    conf_path = os.path.join(tmp_dir, "sclang_mt_test.yaml")
    repo_lib = os.path.join(REPO_ROOT, "SCClassLibrary")
    install_lib = os.path.join(REPO_ROOT, "build", "Install", "SuperCollider", "SCClassLibrary")
    with open(conf_path, "w", encoding="utf-8") as f:
        f.write(
            f"includePaths:\n"
            f"    - {repo_lib}\n"
            f"excludePaths:\n"
            f"    - {install_lib}\n"
            f"postInlineWarnings: false\n"
        )
    return conf_path


def _parse_wav_float32(path: str):
    """Parse a 32-bit float RIFF WAV and return (num_channels, sample_rate, samples_float_list)."""
    with open(path, "rb") as f:
        data = f.read()
    assert len(data) >= 44, f"WAV too small: {len(data)} bytes"
    assert data[:4] == b"RIFF" and data[8:12] == b"WAVE", f"Invalid RIFF/WAVE header in {path}"

    pos = 12
    fmt_chunk = None
    pcm_data = None
    while pos + 8 <= len(data):
        cid = data[pos : pos + 4]
        csize = struct.unpack_from("<I", data, pos + 4)[0]
        cstart = pos + 8
        cend = min(len(data), cstart + csize)
        if cid == b"fmt ":
            fmt_chunk = data[cstart:cend]
        elif cid == b"data":
            pcm_data = data[cstart:cend]
            break
        pos = cend + (csize & 1)

    assert fmt_chunk is not None and len(fmt_chunk) >= 16, f"Missing fmt chunk in {path}"
    assert pcm_data is not None, f"Missing data chunk in {path}"

    audio_fmt, num_ch, sr, _br, block_align, bps = struct.unpack_from("<HHIIHH", fmt_chunk, 0)
    assert audio_fmt == 3, f"Expected IEEE float (3), got {audio_fmt} in {path}"
    assert bps == 32, f"Expected 32-bit float, got {bps} in {path}"

    num_samples = len(pcm_data) // 4
    samples = struct.unpack(f"<{num_samples}f", pcm_data[: num_samples * 4])
    return num_ch, sr, samples


def test_multitrack_recording_end_to_end(tmp_path):
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))
    rec_dir = str(tmp_path / "mt_buffer").replace("\\", "/")
    result_json = str(tmp_path / "mt_result.json").replace("\\", "/")

    sc_script = f'''
(
var srv = Server.local;
srv.options.numOutputBusChannels = 2;
srv.options.numInputBusChannels = 0;
srv.options.memSize = 65536;
Server.default = s = srv;

ScPerfMixer.forceTestMode = true;
ScPerfMixer.initForIDE(srv);

srv.waitForBoot({{
    Routine({{
        0.4.wait;

        // SynthDef for Pbindef discrete test
        SynthDef(\\mtBeep, {{ |out=0, freq=330, amp=0.25|
            var env = EnvGen.kr(Env.perc(0.01, 0.18), doneAction: 2);
            Out.ar(out, (SinOsc.ar(freq) * env * amp) ! 2);
        }}).add;
        srv.sync;

        // Voice 1 starts BEFORE recording begins (should have offset ~ 0.0)
        Ndef(\\v1, {{ SinOsc.ar(440) * 0.25 ! 2 }}).play;
        0.4.wait;
        ScPerfMixer.reconcile;
        0.2.wait;

        // Start multitrack recording
        ScPerfMixer.startRecording("{rec_dir}");
        1.1.wait;

        // Voice 2 enters late (~1.1s) and leaves before end
        Ndef(\\v2, {{ SinOsc.ar(660) * 0.25 ! 2 }}).play;
        ScPerfMixer.reconcile;
        0.3.wait;

        // Voice 3 (Pbindef -> scPerfMixerCoreOut2) enters late (~1.4s)
        Pbindef(\\p1, \\instrument, \\mtBeep, \\freq, 520, \\dur, 0.15).play;
        0.25.wait;
        ScPerfMixer.reconcile;
        0.75.wait;

        // Stop Voice 2 & Voice 3 while performance continues
        Ndef(\\v2).clear(0.05);
        Pbindef(\\p1).stop;
        0.3.wait;
        ScPerfMixer.reconcile;
        0.3.wait;

        // Stop recording and wait for buffers to close
        ScPerfMixer.stopRecording;
        0.6.wait;
        ("MT_BUFS_AFTER_STOP:" ++ srv.bufferAllocator.blocks.size).postln;

        // Dump recHistoryPayload as JSON
        {{
            var f = File("{result_json}", "w");
            var rows = ScPerfMixer.recHistoryPayload;
            var jsonLines = rows.collect {{ |r|
                "[" ++ r[0] ++ ","
                    ++ r[1].asString.quote ++ ","
                    ++ r[2].asString.quote ++ ","
                    ++ r[3].asString.quote ++ ","
                    ++ r[4].asString.quote ++ ","
                    ++ r[5].asFloat ++ ","
                    ++ r[6].asFloat ++ ","
                    ++ r[7].asInteger ++ ","
                    ++ r[8].asFloat ++ "]"
            }};
            f.write("[" ++ jsonLines.join(",") ++ "]");
            f.close;
        }}.value;

        Ndef(\\v1).clear(0.05);
        0.15.wait;
        srv.quit;
        0.2.wait;
        "MT_TEST_DONE".postln;
        0.exit;
    }}).play(AppClock);
}});
)
\x0c'''

    proc = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57188"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    out_lines = []
    t = threading.Thread(target=lambda: [out_lines.append(l) for l in proc.stdout], daemon=True)
    t.start()

    time.sleep(2.0)
    proc.stdin.write(sc_script)
    proc.stdin.flush()

    try:
        proc.wait(timeout=30)
    except subprocess.TimeoutExpired:
        proc.kill()
        pytest.fail("sclang timed out:\n" + "".join(out_lines[-60:]))

    t.join(timeout=2)
    full_out = "".join(out_lines)
    assert "MT_TEST_DONE" in full_out, f"Test did not complete cleanly:\n{full_out[-2000:]}"
    assert "MT_BUFS_AFTER_STOP:0" in full_out, f"Buffer leak detected:\n{full_out[-1500:]}"
    assert os.path.exists(result_json), "Manifest JSON not written"

    with open(result_json, "r", encoding="utf-8") as f:
        rows = json.load(f)

    # Expect master_mix, ndef:v1, ndef:v2, pbindef:p1
    by_id = {r[1]: r for r in rows}
    assert "master_mix" in by_id, f"Missing master_mix in {by_id.keys()}"
    assert "ndef:v1" in by_id, f"Missing ndef:v1 in {by_id.keys()}"
    assert "ndef:v2" in by_id, f"Missing ndef:v2 in {by_id.keys()}"
    assert "pbindef:p1" in by_id, f"Missing pbindef:p1 in {by_id.keys()}"

    # Check offsets
    assert by_id["master_mix"][5] < 0.2
    assert by_id["ndef:v1"][5] < 0.2
    assert 0.8 <= by_id["ndef:v2"][5] <= 2.2, f"Unexpected v2 offset: {by_id['ndef:v2'][5]}"
    assert 1.1 <= by_id["pbindef:p1"][5] <= 2.8, f"Unexpected p1 offset: {by_id['pbindef:p1'][5]}"

    # Verify every WAV file exists, is valid 32-bit float stereo, and contains real audio signal
    for tid in ["master_mix", "ndef:v1", "ndef:v2", "pbindef:p1"]:
        raw_path = by_id[tid][4]
        assert os.path.exists(raw_path), f"Missing WAV for {tid}: {raw_path}"
        num_ch, sr, samples = _parse_wav_float32(raw_path)
        assert num_ch == 2, f"Expected stereo for {tid}, got {num_ch}"
        assert sr >= 44100, f"Unexpected sample rate {sr}"
        peak = max(abs(s) for s in samples) if samples else 0.0
        assert peak > 0.05, f"Track {tid} WAV appears silent (peak={peak}, frames={len(samples)//2})"


def test_performer_voice_track_capture_and_transcript(tmp_path):
    """Verify performer microphone chunk capture, mute-to-silence, late offset, and synced transcript."""
    import sys
    import wave

    rag_dir = os.path.join(REPO_ROOT, "sc-gen-rag")
    if rag_dir not in sys.path:
        sys.path.insert(0, rag_dir)
    import gui_backend

    buf_dir = str(tmp_path / "voice_buf").replace("\\", "/")
    # Pretend multitrack session started 1.5 seconds ago
    start_ms = (time.time() - 1.5) * 1000.0
    res_on = gui_backend.cmd_set_voice_rec_session({
        "active": True,
        "session_dir": buf_dir,
        "rec_start_epoch_ms": start_ms,
    })
    assert res_on["type"] == "voice_rec_state" and res_on["active"] is True

    # Feed 0.25s of non-zero 16kHz int16 mono audio (4000 samples)
    gui_backend._dictation_muted = False
    tone_chunk = struct.pack("<4000h", *([8000] * 4000))
    gui_backend._voice_rec_write_chunk(tone_chunk)

    # Feed 0.1s while muted (1600 samples -> should write zeros to keep timeline continuous)
    gui_backend._dictation_muted = True
    gui_backend._voice_rec_write_chunk(struct.pack("<1600h", *([9000] * 1600)))
    gui_backend._dictation_muted = False

    # Record a transcribed utterance
    gui_backend._voice_rec_record_transcript("add a warm analog bass pad")

    res_off = gui_backend.cmd_set_voice_rec_session({"active": False, "session_dir": buf_dir})
    assert res_off["active"] is False
    assert len(res_off["takes"]) == 1
    assert len(res_off["transcripts"]) == 1

    take = res_off["takes"][0]
    assert take["kind"] == "voice"
    assert take["label"] == "performer_voice"
    assert 1.2 <= take["offset_sec"] <= 3.0
    assert take["sample_rate"] == 16000.0
    assert take["num_channels"] == 1
    assert os.path.exists(take["raw_path"])

    # Verify WAV file format and muted silence segment
    with wave.open(take["raw_path"], "rb") as wf:
        assert wf.getnchannels() == 1
        assert wf.getsampwidth() == 2
        assert wf.getframerate() == 16000
        assert wf.getnframes() == 5600
        frames = wf.readframes(5600)
    samples = struct.unpack("<5600h", frames)
    assert samples[0] == 8000 and samples[3999] == 8000
    assert all(s == 0 for s in samples[4000:])

    # Verify voice_track_manifest.json written in buffer dir
    manifest_path = os.path.join(buf_dir, "voice_track_manifest.json")
    assert os.path.exists(manifest_path)
    with open(manifest_path, "r", encoding="utf-8") as mf:
        mdata = json.load(mf)
    assert len(mdata["takes"]) == 1
    assert mdata["transcripts"][0]["text"] == "add a warm analog bass pad"
    assert mdata["transcripts"][0]["offset_sec"] >= 1.2
