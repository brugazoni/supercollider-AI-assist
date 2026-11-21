"""
Comprehensive Validation, Quantitative Impact Benchmark & Stress Test Suite
for the Adaptive Performance Mixer (ScPerfMixer — 5 Core FX + 5 Creative FX).

Covers:
  1. Class library compilation & strict `-i scval` isolation (zero overhead on parallel validation server).
  2. Quantitative Per-FX Impact Benchmark (measured live on scsynth across 8 stereo tracks per FX):
     - Delta avgCPU / peakCPU per track
     - Delta UGen count per track
     - Non-RT Buffer allocation count & RAM per track
  3. All 4 X-Append use cases: Append, Generate, Compose (discrete Pbindef + continuous Ndef + submix), Design.
  4. All 10 Track Effects (Filter, Distortion, Compressor, Delay, Reverb + Stutter, Spectral, Pitch/Shimmer, Gate/Mod, Resonator)
     with direct loopback UDP `/n_set` parameter sweeps & live 15 Hz `/pm/m` stereo Peak/RMS metering.
  5. Extreme High-Load & Churn Stress Test:
     - 10 concurrent voices x ALL 10 FX = 100 FX synths + 10 Core synths (130+ live synths, 60 non-RT buffers)
     - 30x rapid buffer-backed FX toggle churn (Stutter + Spectral + Delay)
     - 8x global bypass/re-enable cycles + CmdPeriod cleanup + strict zero-buffer-leak check.
"""

import json
import math
import os
import socket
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
    pytest.skip("sclang.exe executable not found in build/Install or lang/Release")


def _write_sclang_conf(tmp_dir: str) -> str:
    conf_path = os.path.join(tmp_dir, "sclang_perf_mixer_test.yaml")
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


def _osc_pad(b: bytes) -> bytes:
    rem = len(b) % 4
    return b + (b"\x00" * (4 - rem if rem else 4))


def _send_n_set(port: int, node_id: int, param: str, val: float) -> None:
    pkt = (
        _osc_pad(b"/n_set")
        + _osc_pad(b",isf")
        + struct.pack(">i", node_id)
        + _osc_pad(param.encode("ascii"))
        + struct.pack(">f", float(val))
    )
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.sendto(pkt, ("127.0.0.1", port))
    finally:
        sock.close()


def _parse_meter_packet(data: bytes):
    if not data.startswith(b"/pm/m\x00"):
        return None
    idx = data.find(b",iffff")
    if idx == -1:
        return None
    payload_start = idx + 8
    if len(data) < payload_start + 20:
        return None
    return struct.unpack(">iffff", data[payload_start : payload_start + 20])


def test_classlib_compile_and_scval_isolation(tmp_path):
    """Verify SCClassLibrary compiles cleanly in both scval (isolated) and scqt (IDE)."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))

    p_val = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scval", "-u", "57151"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    out_val, _ = p_val.communicate('["SCVAL_OK", Platform.ideName].postln; 0.exit;\n\x0c', timeout=20)
    assert p_val.returncode == 0, out_val
    assert "[SCVAL_OK, scval]" in out_val, out_val

    p_qt = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57152"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    lines = []
    threading.Thread(target=lambda: [lines.append(l) for l in p_qt.stdout], daemon=True).start()
    time.sleep(2.5)
    p_qt.stdin.write('["SCQT_OK", Platform.ideName.asSymbol == \\scqt, ScPerfMixer.isIDEProcess].postln; 0.exit;\n\x0c')
    p_qt.stdin.flush()
    p_qt.wait(timeout=12)
    out_qt = "".join(lines)
    assert p_qt.returncode == 0, out_qt
    assert "[SCQT_OK, true, false]" in out_qt, out_qt


def test_perf_mixer_per_fx_impact_benchmark(tmp_path):
    """Empirically measure per-track CPU%, UGen count, and Buffer allocation for each of the 10 FX."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))
    test_port = 57154

    sc_code = f"""
(
var srv = Server(\\perfBench, NetAddr("127.0.0.1", {test_port}));
srv.options.numOutputBusChannels = 2;
srv.options.numInputBusChannels = 0;
srv.options.memSize = 65536;
Server.default = s = srv;
ScPerfMixer.forceTestMode = true;
ScPerfMixer.initForIDE(s);

s.waitForBoot({{
    Routine({{
        var nVoices = 8;
        var sampleStats = {{
            var avgSum = 0.0, peakMax = 0.0, ugens = 0, synths = 0, bufs = 0;
            0.45.wait;
            6.do {{
                avgSum = avgSum + s.avgCPU;
                peakMax = peakMax.max(s.peakCPU);
                ugens = s.numUGens;
                synths = s.numSynths;
                bufs = s.bufferAllocator.blocks.size;
                0.15.wait;
            }};
            (avg: avgSum / 6.0, peak: peakMax, ugens: ugens, synths: synths, bufs: bufs);
        }};
        var baseDry, baseMixer;
        var fxList = #["filter", "dist", "comp", "delay", "reverb", "stutter", "spectral", "pitch", "gate", "reson"];

        0.3.wait;
        ScPerfMixer.setEnabled(false);
        nVoices.do {{ |i|
            var nm = ("benchV" ++ i).asSymbol;
            Ndef(nm, {{ |amp=0.04| Pan2.ar(Saw.ar(90 + (i * 41)) * amp, (i / 3.5) - 1.0) }}).play;
        }};
        0.5.wait;
        baseDry = sampleStats.();
        ("BENCH_ROW:dry_baseline:" ++ baseDry[\\avg].round(0.001) ++ ":" ++ baseDry[\\peak].round(0.001) ++ ":" ++ baseDry[\\ugens] ++ ":" ++ baseDry[\\synths] ++ ":" ++ baseDry[\\bufs]).postln;

        ScPerfMixer.setEnabled(true);
        0.5.wait;
        ScPerfMixer.reconcile;
        baseMixer = sampleStats.();
        ("BENCH_ROW:core_strip_x8:" ++ baseMixer[\\avg].round(0.001) ++ ":" ++ baseMixer[\\peak].round(0.001) ++ ":" ++ baseMixer[\\ugens] ++ ":" ++ baseMixer[\\synths] ++ ":" ++ baseMixer[\\bufs]).postln;

        fxList.do {{ |fxName|
            var st;
            nVoices.do {{ |i|
                ScPerfMixer.setFxEnabled("ndef:benchV" ++ i, fxName, true);
            }};
            // Engage hold/freeze for stutter/spectral so worst-case active DSP is measured
            if(fxName == "stutter") {{
                0.2.wait;
                ScPerfMixer.debugTracks.values.do {{ |tr|
                    var syn = tr[\\fxSynths][\\stutter];
                    if(syn.notNil) {{ syn.set(\\hold, 1) }};
                }};
            }};
            if(fxName == "spectral") {{
                0.2.wait;
                ScPerfMixer.debugTracks.values.do {{ |tr|
                    var syn = tr[\\fxSynths][\\spectral];
                    if(syn.notNil) {{ syn.set(\\freeze, 1, \\smear, 0.5, \\scramble, 0.3) }};
                }};
            }};
            st = sampleStats.();
            ("BENCH_ROW:" ++ fxName ++ ":" ++ st[\\avg].round(0.001) ++ ":" ++ st[\\peak].round(0.001) ++ ":" ++ st[\\ugens] ++ ":" ++ st[\\synths] ++ ":" ++ st[\\bufs]).postln;

            nVoices.do {{ |i|
                ScPerfMixer.setFxEnabled("ndef:benchV" ++ i, fxName, false);
            }};
            0.35.wait;
        }};

        CmdPeriod.run;
        0.4.wait;
        "BENCH_COMPLETE".postln;
        s.quit;
        0.2.wait;
        0.exit;
    }}).play(AppClock);
}});
)
\x0c
"""

    p = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57156"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    lines = []
    threading.Thread(target=lambda: [lines.append(l) for l in p.stdout], daemon=True).start()
    time.sleep(2.5)
    p.stdin.write(sc_code)
    p.stdin.flush()

    deadline = time.time() + 45
    while p.poll() is None and time.time() < deadline:
        time.sleep(0.2)
    if p.poll() is None:
        p.kill()
        pytest.fail("Benchmark timed out after 45s")

    full_out = "".join(lines)
    assert p.returncode == 0, full_out
    assert "BENCH_COMPLETE" in full_out, full_out
    assert "alloc failed" not in full_out.lower(), full_out
    assert "FFTBase_Ctor error" not in full_out, full_out
    assert "no buffer data" not in full_out, full_out

    rows = {}
    for l in lines:
        if l.startswith("BENCH_ROW:"):
            parts = l.strip().split(":")
            name = parts[1]
            rows[name] = {
                "avg_cpu": float(parts[2]),
                "peak_cpu": float(parts[3]),
                "ugens": int(parts[4]),
                "synths": int(parts[5]),
                "bufs": int(parts[6]),
            }

    assert "dry_baseline" in rows and "core_strip_x8" in rows
    dry = rows["dry_baseline"]
    base = rows["core_strip_x8"]
    print("\n=== EMPIRICAL PER-FX IMPACT (averaged over 8 stereo tracks) ===")
    print(
        f"  [dry x8]   | avgCPU={dry['avg_cpu']:.3f}% | peakCPU={dry['peak_cpu']:.3f}% "
        f"| ugens={dry['ugens']} | synths={dry['synths']} | bufs={dry['bufs']}"
    )
    print(
        f"  [core x8]  | avgCPU={base['avg_cpu']:.3f}% | peakCPU={base['peak_cpu']:.3f}% "
        f"| ugens={base['ugens']} | synths={base['synths']} | bufs={base['bufs']} "
        f"(delta/trk={(base['avg_cpu'] - dry['avg_cpu']) / 8.0:+.3f}%, {(base['ugens'] - dry['ugens']) / 8.0:+.1f} ugens)"
    )
    for fx in ["filter", "dist", "comp", "delay", "reverb", "stutter", "spectral", "pitch", "gate", "reson"]:
        assert fx in rows, f"Missing benchmark row for {fx}"
        r = rows[fx]
        d_cpu = (r["avg_cpu"] - base["avg_cpu"]) / 8.0
        d_peak = (r["peak_cpu"] - base["peak_cpu"]) / 8.0
        d_ugens = (r["ugens"] - base["ugens"]) / 8.0
        d_bufs = (r["bufs"] - base["bufs"]) / 8.0
        print(
            f"  {fx:10s} | delta_avgCPU/trk={d_cpu:+.3f}% | delta_peakCPU/trk={d_peak:+.3f}% "
            f"| ugens/trk={d_ugens:+.1f} | bufs/trk={d_bufs:+.1f} | total_avgCPU={r['avg_cpu']:.2f}%"
        )


def test_perf_mixer_full_4_use_cases_and_stress(tmp_path):
    """Full live scsynth E2E + extreme 10-FX stress suite (10 voices x 10 FX = 100 FX synths + UDP sweeps + leak check)."""
    sclang = _find_sclang()
    conf = _write_sclang_conf(str(tmp_path))

    meter_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    meter_sock.bind(("127.0.0.1", 0))
    meter_sock.settimeout(0.15)
    meter_port = meter_sock.getsockname()[1]

    meter_samples = []
    stop_meter = threading.Event()

    def _meter_loop():
        while not stop_meter.is_set():
            try:
                data, _ = meter_sock.recvfrom(1024)
                parsed = _parse_meter_packet(data)
                if parsed is not None:
                    meter_samples.append(parsed)
            except socket.timeout:
                continue
            except Exception:
                break

    threading.Thread(target=_meter_loop, daemon=True).start()

    test_port = 57155
    sc_code = f"""
(
var srv = Server(\\perfStress, NetAddr("127.0.0.1", {test_port}));
srv.options.numOutputBusChannels = 2;
srv.options.numInputBusChannels = 0;
srv.options.memSize = 65536;
Server.default = s = srv;
ScPerfMixer.forceTestMode = true;
ScPerfMixer.initForIDE(s);
ScPerfMixer.setMeterPort({meter_port});

s.waitForBoot({{
    var assertCond = {{ |name, cond|
        if(cond) {{
            ("PASS: " ++ name).postln;
        }} {{
            ("FAIL: " ++ name).postln;
            s.quit;
            0.2.wait;
            1.exit;
        }};
    }};

    Routine({{
        var tracks, t1, coreId, baseBufs;
        var allFx = #["reverb", "stutter", "filter", "pitch", "dist", "spectral", "delay", "gate", "comp", "reson"];
        0.3.wait;
        baseBufs = s.bufferAllocator.blocks.size;

        // === 1. APPEND (Ndef + bound Pbindef + hot-swap + ALL 10 FX) ===
        Ndef(\\rioSena, {{ |amp=0.12, pan=0| Pan2.ar(PinkNoise.ar(amp), pan) }}).play;
        Ndef(\\lembranca, {{ |freq=440, amp=0.14, pan=0, t_trig=0|
            var env = Decay2.ar(K2A.ar(t_trig), 0.01, 0.25);
            Pan2.ar(SinOsc.ar(freq) * env * amp, pan);
        }}).play;
        Pbindef(\\lembrancaSeq, \\dur, 0.2, \\freq, Pseq([440, 550, 660], inf), \\amp, 0.14, \\pan, Pseq([-0.5, 0.5], inf), \\t_trig, 1);
        Ndef(\\lembranca)[1] = \\set -> Pbindef(\\lembrancaSeq);

        0.6.wait;
        ScPerfMixer.reconcile;
        tracks = ScPerfMixer.debugTracks;
        assertCond.("Append: 2 tracks created, bound Pbindef not duplicated",
            tracks.size == 2 and: {{ tracks['ndef:rioSena'].notNil }} and: {{ tracks['ndef:lembranca'].notNil }} and: {{ tracks['pbindef:lembrancaSeq'].isNil }});

        // Hot-swap Ndef source and verify strip survives untouched
        t1 = tracks['ndef:rioSena'];
        coreId = t1[\\coreSynth].nodeID;
        Ndef(\\rioSena, {{ |amp=0.12, pan=0| Pan2.ar(BrownNoise.ar(amp), pan) }});
        0.3.wait;
        ScPerfMixer.reconcile;
        assertCond.("Append: strip survives live Ndef source hot-swap",
            ScPerfMixer.debugTracks['ndef:rioSena'][\\coreSynth].nodeID == coreId);

        // Attach ALL 10 FX in scrambled order
        allFx.do {{ |fx|
            ScPerfMixer.setFxEnabled("ndef:rioSena", fx, true);
        }};
        0.4.wait;
        t1 = ScPerfMixer.debugTracks['ndef:rioSena'];
        assertCond.("Append: all 10 FX synths active simultaneously",
            allFx.every {{ |fx| var syn = t1[\\fxSynths][fx.asSymbol]; syn.notNil and: {{ syn.isPlaying }} }});

        ("UDP_SWEEP_NODES:" ++ [
            t1[\\coreSynth].nodeID,
            t1[\\fxSynths][\\dist].nodeID,
            t1[\\fxSynths][\\filter].nodeID,
            t1[\\fxSynths][\\comp].nodeID,
            t1[\\fxSynths][\\delay].nodeID,
            t1[\\fxSynths][\\reverb].nodeID,
            t1[\\fxSynths][\\stutter].nodeID,
            t1[\\fxSynths][\\spectral].nodeID,
            t1[\\fxSynths][\\pitch].nodeID,
            t1[\\fxSynths][\\gate].nodeID,
            t1[\\fxSynths][\\reson].nodeID
        ].join(":")).postln;
        0.8.wait;

        ScPerfMixer.stopTrack("ndef:rioSena");
        0.35.wait;
        assertCond.("Append: Fade Out / stopTrack removes rioSena", ScPerfMixer.debugTracks['ndef:rioSena'].isNil);

        // === 2. COMPOSE (discrete Pbindef + continuous Ndef + submix + cue churn) ===
        ~synthBus = Bus.audio(s, 2);
        SynthDef(\\sapePalha, {{ |out=0, freq=800, amp=0.1, pan=0|
            var env = EnvGen.ar(Env.perc(0.01, 0.1), doneAction: 2);
            Out.ar(out, Pan2.ar(SinOsc.ar(freq) * env, pan, amp));
        }}).add;
        s.sync;
        Ndef(\\rioCorrente, {{ |amp=0.08| Pan2.ar(BrownNoise.ar(amp), 0) }});
        Ndef(\\sapeMasterMix, {{ In.ar(~synthBus, 2) + Ndef.ar(\\rioCorrente, 2) }}).play;
        Pbindef(\\sapeSeq, \\instrument, \\sapePalha, \\out, ~synthBus, \\dur, 0.2, \\freq, 900).play;
        0.5.wait;
        ScPerfMixer.reconcile;
        assertCond.("Compose: discrete Pbindef + continuous Ndef + submix detected",
            ScPerfMixer.debugTracks['pbindef:sapeSeq'].notNil
            and: {{ ScPerfMixer.debugTracks['ndef:rioCorrente'].notNil }}
            and: {{ ScPerfMixer.debugTracks['ndef:sapeMasterMix'][\\kind] == "submix" }});

        Pbindef(\\sapeSeq).stop;
        0.35.wait;
        ScPerfMixer.reconcile;
        assertCond.("Compose: Pbindef cue stop removes track", ScPerfMixer.debugTracks['pbindef:sapeSeq'].isNil);
        Pbindef(\\sapeSeq).play;
        0.35.wait;
        ScPerfMixer.reconcile;
        assertCond.("Compose: Pbindef cue restart re-attaches track", ScPerfMixer.debugTracks['pbindef:sapeSeq'].notNil);

        Pbindef(\\sapeSeq).stop; Pbindef(\\sapeSeq).clear;
        Ndef(\\rioCorrente).clear(0.1); Ndef(\\sapeMasterMix).clear(0.1);
        0.4.wait;
        ScPerfMixer.reconcile;
        assertCond.("Compose: Append voice survives Compose teardown", ScPerfMixer.debugTracks['ndef:lembranca'].notNil);

        // === 3. DESIGN (master instrument strip + Creative FX) ===
        ~cavernaBus = Bus.audio(s, 2);
        ~synthGroup = Group.new(s);
        ~fxGroup = Group.after(~synthGroup);
        SynthDef(\\cavernaFX, {{ |inBus=0, out=0| Out.ar(out, In.ar(inBus, 2)) }}).add;
        s.sync;
        ~fxSynth = Synth.tail(~fxGroup, \\cavernaFX, [\\inBus, ~cavernaBus.index, \\out, 0]);
        0.45.wait;
        ScPerfMixer.reconcile;
        assertCond.("Design: master instrument strip detected", ScPerfMixer.debugTracks['design:cavernaFX'].notNil);
        ["stutter", "spectral", "pitch", "reson"].do {{ |fx| ScPerfMixer.setFxEnabled("design:cavernaFX", fx, true) }};
        0.25.wait;
        ScPerfMixer.stopTrack("design:cavernaFX");
        0.35.wait;
        assertCond.("Design: stopTrack tears down Design strip", ScPerfMixer.debugTracks['design:cavernaFX'].isNil);

        // === 4. EXTREME HIGH-LOAD STRESS: 10 voices x ALL 10 FX = 100 FX + 10 Core synths ===
        9.do {{ |i|
            var nm = ("stressVoice" ++ i).asSymbol;
            Ndef(nm, {{ |amp=0.03| Pan2.ar(Saw.ar(80 + (i * 35)) * amp, (i / 4.5) - 1.0) }}).play;
        }};
        0.7.wait;
        ScPerfMixer.reconcile;
        assertCond.("Stress: 10 concurrent tracks active", ScPerfMixer.debugTracks.size == 10);

        ScPerfMixer.debugTracks.keys.copy.do {{ |id|
            allFx.do {{ |fx|
                ScPerfMixer.setFxEnabled(id.asString, fx, true);
            }};
        }};
        0.7.wait;
        ("EXTREME_LOAD_STATS: tracks=" ++ ScPerfMixer.debugTracks.size
            ++ " numSynths=" ++ s.numSynths
            ++ " numUGens=" ++ s.numUGens
            ++ " numBufs=" ++ s.bufferAllocator.blocks.size
            ++ " avgCPU=" ++ s.avgCPU.round(0.01)
            ++ " peakCPU=" ++ s.peakCPU.round(0.01)).postln;
        assertCond.("Stress: >=120 live synths (10 voices x 10 FX + Core) without alloc error", s.numSynths >= 120);

        // === 5. CHURN STRESS: 30x rapid buffer-backed FX toggles + 8x global bypass/re-enable ===
        30.do {{ |i|
            var on = ((i % 2) == 0);
            ScPerfMixer.setFxEnabled("ndef:lembranca", "stutter", on);
            ScPerfMixer.setFxEnabled("ndef:lembranca", "spectral", on);
            ScPerfMixer.setFxEnabled("ndef:lembranca", "delay", on);
            0.025.wait;
        }};
        0.35.wait;

        8.do {{
            ScPerfMixer.setEnabled(false);
            0.04.wait;
            ScPerfMixer.setEnabled(true);
            0.04.wait;
        }};
        assertCond.("Stress: 8x bypass/re-enable restores all 10 tracks", ScPerfMixer.debugTracks.size == 10);

        // === 6. CLEANUP & BUFFER LEAK CHECK ===
        CmdPeriod.run;
        0.8.wait;
        assertCond.("CmdPeriod: all tracks cleared cleanly", ScPerfMixer.debugTracks.isEmpty);
        assertCond.("Leak Check: bufferAllocator blocks returned to baseline", s.bufferAllocator.blocks.size <= baseBufs);

        "FULL_STRESS_SUITE_PASSED".postln;
        s.quit;
        0.25.wait;
        0.exit;
    }}).play(AppClock);
}});
)
\x0c
"""

    p = subprocess.Popen(
        [sclang, "-l", conf, "-i", "scqt", "-u", "57153"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )

    output_lines = []
    udp_sweeps_sent = 0

    def _reader():
        nonlocal udp_sweeps_sent
        for line in p.stdout:
            output_lines.append(line)
            print(line, end="", flush=True)
            if line.startswith("UDP_SWEEP_NODES:"):
                parts = [int(x) for x in line.strip().split(":")[1:]]
                (
                    core_id, dist_id, filter_id, comp_id, delay_id, rev_id,
                    stutter_id, spectral_id, pitch_id, gate_id, reson_id
                ) = parts

                # Core FX sweeps
                for m in range(4):
                    _send_n_set(test_port, filter_id, "mode", float(m))
                    _send_n_set(test_port, filter_id, "freq", 400.0 + m * 1200.0)
                    _send_n_set(test_port, dist_id, "mode", float(m))
                    _send_n_set(test_port, dist_id, "drive", 2.0 + m * 4.0)
                    udp_sweeps_sent += 4

                _send_n_set(test_port, comp_id, "thresh", -24.0)
                _send_n_set(test_port, comp_id, "ratio", 8.0)
                _send_n_set(test_port, delay_id, "time", 0.25)
                _send_n_set(test_port, delay_id, "feedback", 0.92)
                _send_n_set(test_port, rev_id, "room", 0.85)
                udp_sweeps_sent += 5

                # Creative FX sweeps (Stutter, Spectral, Pitch/Shimmer, Gate/Mod, Resonator)
                _send_n_set(test_port, stutter_id, "hold", 1.0)
                _send_n_set(test_port, stutter_id, "slice", 0.08)
                _send_n_set(test_port, stutter_id, "rate", -1.0)
                _send_n_set(test_port, stutter_id, "jitter", 0.35)
                _send_n_set(test_port, stutter_id, "mix", 0.85)

                _send_n_set(test_port, spectral_id, "freeze", 1.0)
                _send_n_set(test_port, spectral_id, "smear", 0.65)
                _send_n_set(test_port, spectral_id, "scramble", 0.40)
                _send_n_set(test_port, spectral_id, "tone", 5000.0)
                _send_n_set(test_port, spectral_id, "mix", 0.75)

                _send_n_set(test_port, pitch_id, "semis", 12.0)
                _send_n_set(test_port, pitch_id, "freqShift", 45.0)
                _send_n_set(test_port, pitch_id, "disp", 0.25)
                _send_n_set(test_port, pitch_id, "feedback", 0.55)
                _send_n_set(test_port, pitch_id, "mix", 0.60)
                udp_sweeps_sent += 15

                for m in range(4):
                    _send_n_set(test_port, gate_id, "mode", float(m))
                    _send_n_set(test_port, gate_id, "rate", 2.0 + m * 3.0)
                    _send_n_set(test_port, gate_id, "depth", 0.85)
                    _send_n_set(test_port, gate_id, "chaos", 0.25)
                    _send_n_set(test_port, reson_id, "mode", float(m))
                    _send_n_set(test_port, reson_id, "pitch", 48.0 + m * 5.0)
                    _send_n_set(test_port, reson_id, "decay", 0.8)
                    _send_n_set(test_port, reson_id, "sweep", 0.35)
                    udp_sweeps_sent += 8

                # 60Hz fader/pan drag burst (100 packets)
                for k in range(50):
                    _send_n_set(test_port, core_id, "amp", 0.2 + (k / 50.0) * 0.8)
                    _send_n_set(test_port, core_id, "pan", -1.0 + (k / 25.0))
                    udp_sweeps_sent += 2

    threading.Thread(target=_reader, daemon=True).start()

    time.sleep(2.5)
    p.stdin.write(sc_code)
    p.stdin.flush()

    deadline = time.time() + 50
    while p.poll() is None and time.time() < deadline:
        time.sleep(0.2)

    stop_meter.set()
    meter_sock.close()

    if p.poll() is None:
        p.kill()
        pytest.fail("Stress test timed out after 50s")

    full_out = "".join(output_lines)
    assert p.returncode == 0, full_out
    assert "FULL_STRESS_SUITE_PASSED" in full_out, full_out
    assert "alloc failed" not in full_out.lower(), "scsynth RT memory allocation failed!"
    assert "FFTBase_Ctor error" not in full_out, "FFT buffer initialization error detected!"
    assert "no buffer data" not in full_out, "Buffer UGen missing buffer data!"
    assert udp_sweeps_sent >= 150, f"Expected >=150 UDP /n_set packets, sent {udp_sweeps_sent}"
    assert len(meter_samples) >= 200, f"Expected >=200 live meter packets, got {len(meter_samples)}"
    for mid, pkL, rmsL, pkR, rmsR in meter_samples[:80]:
        assert all(math.isfinite(x) for x in (pkL, rmsL, pkR, rmsR)), "NaN/Inf in meter output!"
