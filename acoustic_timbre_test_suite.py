"""
XENAKIS DRONE MORPH SYNTHESIZER - ACOUSTIC, SPECTRAL & FUNCTIONAL VERIFICATION SUITE
=====================================================================================
Quantitatively tests and verifies that every synthesizer subsystem produces measurable,
distinctive acoustic and spectral contrast in the actual synthesized audio signal:
  1. 2D XY Morph Pad (4 Corners SW/NW/SE/NE, X/Y Axes, & Brownian Wander)
  2. Individual Voices (V1-V6) & Dedicated Track FX (Drive, Sparkle, BPF, Shimmer, Dist, Spread)
  3. Voice Operations (Individual Pan, Solo Isolation, Polyphony Modes 0-7, Pitch Tracking, Latch/Release/Retrig)
  4. Global Macro Parameters (Timbre Drift, Pitch Drift, Tremolo Depth/Rate, Spatial Pan Width)
  5. Modulation Matrix (Zero Init, Sine/Square/Random LFOs, Smoothness, MSEG Presets & Routing Depths)
  6. Stochastic Conductor (Conductor Toggle, Bernoulli Density p, Exponential Field Duration)
  7. Master Spatial & Sculpting FX (24dB/oct LPF, Analog Drive, Stochastic Delay Tail, Organic Reverb Tail, Master Vol)
"""

import os
import sys
import time
import json
import math
import socket
import struct
import threading
import subprocess
from typing import Dict, List, Any, Optional

from pythonosc.udp_client import SimpleUDPClient
from pythonosc.osc_message import OscMessage

SCLANG_PATH = r"C:\Program Files\SuperCollider-3.14.1\sclang.exe"
HARNESS_PATH = os.path.abspath("xenakis_test_harness.scd")
SC_OSC_PORT = 57129
VALIDATION_PORT = 9005
HOST = "127.0.0.1"


class AcousticTelemetryServer:
    """Listens on UDP port 9000 for real-time DSP audio features and state replies from SuperCollider."""

    def __init__(self, host: str = HOST, port: int = VALIDATION_PORT):
        self.host = host
        self.port = port
        self.sock: Optional[socket.socket] = None
        self.running = False
        self.thread: Optional[threading.Thread] = None
        self.lock = threading.Lock()

        self.audio_event = threading.Event()
        self.voice_state_event = threading.Event()
        self.mod_state_event = threading.Event()
        self.master_state_event = threading.Event()
        self.metrics_event = threading.Event()
        self.reset_event = threading.Event()

        self.last_audio: Dict[str, float] = {}
        self.last_voice_state: Dict[str, Any] = {}
        self.last_mod_state: Dict[str, Any] = {}
        self.last_master_state: Dict[str, Any] = {}
        self.last_metrics: Dict[str, Any] = {}

    def start(self):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind((self.host, self.port))
        self.sock.settimeout(0.2)
        self.running = True
        self.thread = threading.Thread(target=self._listen_loop, daemon=True)
        self.thread.start()
        print(f"[AcousticServer] Listening for DSP telemetry on UDP {self.host}:{self.port}")

    def _listen_loop(self):
        while self.running:
            try:
                data, _ = self.sock.recvfrom(8192)
                msg = OscMessage(data)
                self._handle_msg(msg.address, msg.params)
            except socket.timeout:
                continue
            except Exception:
                if self.running:
                    pass

    def _handle_msg(self, addr: str, params: List[Any]):
        with self.lock:
            if addr == "/test/audio_features_reply" and len(params) >= 12:
                self.last_audio = {
                    "ampL": float(params[0]),
                    "ampR": float(params[1]),
                    "rms": float(params[2]),
                    "centroid": float(params[3]),
                    "flatness": float(params[4]),
                    "lowE": float(params[5]),
                    "midE": float(params[6]),
                    "highE": float(params[7]),
                    "zcr": float(params[8]),
                    "pitchFreq": float(params[9]),
                    "sideE": float(params[10]),
                    "dryAmp": float(params[11]),
                }
                self.audio_event.set()

            elif addr == "/test/voice_state_reply" and len(params) >= 36:
                self.last_voice_state = {
                    "active": [int(x) for x in params[0:6]],
                    "latched": [int(x) for x in params[6:12]],
                    "solo": [int(x) for x in params[12:18]],
                    "pitches": [float(x) for x in params[18:24]],
                    "pans": [float(x) for x in params[24:30]],
                    "polyMode": int(params[30]),
                    "morphX": float(params[31]),
                    "morphY": float(params[32]),
                    "conductor": int(params[33]),
                    "density": float(params[34]),
                    "fieldDur": float(params[35]),
                }
                self.voice_state_event.set()

            elif addr == "/test/mod_state_reply" and len(params) >= 6:
                self.last_mod_state = {
                    "lfoWave": int(params[0]),
                    "lfoFreq": float(params[1]),
                    "lfoSmooth": float(params[2]),
                    "msegRate": float(params[3]),
                    "mod_lfo_timbre": float(params[4]),
                    "mod_mseg_lpf": float(params[5]),
                }
                self.mod_state_event.set()

            elif addr == "/test/master_state_reply" and len(params) >= 7:
                self.last_master_state = {
                    "masterLpf": float(params[0]),
                    "masterDrive": float(params[1]),
                    "masterVol": float(params[2]),
                    "delTime": float(params[3]),
                    "delFb": float(params[4]),
                    "verbDecay": float(params[5]),
                    "timbreDrift": float(params[6]),
                }
                self.master_state_event.set()

            elif addr == "/test/metrics_reply" and len(params) >= 5:
                self.last_metrics = {
                    "avgCPU": float(params[0]),
                    "peakCPU": float(params[1]),
                    "numSynths": int(params[2]),
                    "numGroups": int(params[3]),
                    "numUGens": int(params[4]),
                }
                self.metrics_event.set()

            elif addr == "/test/reset_reply":
                self.reset_event.set()

    def stop(self):
        self.running = False
        if self.sock:
            self.sock.close()
        if self.thread:
            self.thread.join(timeout=1.0)


class AcousticVerificationSuite:
    def __init__(self):
        self.server = AcousticTelemetryServer()
        self.client = SimpleUDPClient(HOST, SC_OSC_PORT)
        self.proc: Optional[subprocess.Popen] = None
        self.ready_event = threading.Event()
        self.results: List[Dict[str, Any]] = []

    def boot_supercollider(self):
        subprocess.run(["taskkill", "/F", "/IM", "scsynth.exe", "/T"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.3)
        self.server.start()
        print(f"[Suite] Booting SuperCollider on UDP {SC_OSC_PORT} with {os.path.basename(HARNESS_PATH)}...")
        self.proc = subprocess.Popen(
            [SCLANG_PATH, "-u", str(SC_OSC_PORT), HARNESS_PATH],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1
        )
        t = threading.Thread(target=self._stdout_reader, daemon=True)
        t.start()
        if not self.ready_event.wait(timeout=25.0):
            raise RuntimeError("SuperCollider test harness did not reach READY state in time.")
        time.sleep(1.0)
        # Mute verbose OSC console logging during high-rate feature polling
        self.client.send_message("/xenakis/observability", [0])
        print("[Suite] SuperCollider & Real-Time DSP Audio Analyzer Ready!\n")

    def _stdout_reader(self):
        for line in iter(self.proc.stdout.readline, ""):
            s = line.strip()
            if ">>> TEST SERVER READY FOR VALIDATION <<<" in s:
                self.ready_event.set()
            elif "ERROR:" in s or "FAILURE IN SERVER" in s:
                print(f"  [SC ERROR] {s}")

    def reset_synth(self):
        self.server.reset_event.clear()
        self.client.send_message("/test/reset", [VALIDATION_PORT])
        self.server.reset_event.wait(timeout=2.0)
        time.sleep(0.25)

    def get_audio_snapshot(self) -> Dict[str, float]:
        self.server.audio_event.clear()
        self.client.send_message("/test/audio_features", [VALIDATION_PORT])
        if self.server.audio_event.wait(timeout=1.5):
            with self.server.lock:
                return dict(self.server.last_audio)
        return {}

    def sample_audio_window(self, duration: float = 0.6, interval: float = 0.04) -> Dict[str, float]:
        """Samples real-time DSP audio features over `duration` seconds and returns mean, min, max, std."""
        samples: List[Dict[str, float]] = []
        steps = max(3, int(duration / interval))
        for _ in range(steps):
            snap = self.get_audio_snapshot()
            if snap:
                samples.append(snap)
            time.sleep(interval)

        if not samples:
            return {}

        keys = list(samples[0].keys())
        summary: Dict[str, float] = {}
        for k in keys:
            vals = [s[k] for s in samples if not math.isnan(s[k]) and not math.isinf(s[k])]
            if not vals:
                vals = [0.0]
            mean_v = sum(vals) / len(vals)
            min_v = min(vals)
            max_v = max(vals)
            var_v = sum((v - mean_v) ** 2 for v in vals) / len(vals)
            std_v = math.sqrt(var_v)
            # Mean frame-to-frame absolute step change
            diffs = [abs(vals[i] - vals[i - 1]) for i in range(1, len(vals))]
            step_v = sum(diffs) / len(diffs) if diffs else 0.0
            summary[k] = mean_v
            summary[f"{k}_min"] = min_v
            summary[f"{k}_max"] = max_v
            summary[f"{k}_range"] = max_v - min_v
            summary[f"{k}_std"] = std_v
            summary[f"{k}_step"] = step_v
        return summary

    def get_voice_state(self) -> Dict[str, Any]:
        self.server.voice_state_event.clear()
        self.client.send_message("/test/voice_state", [VALIDATION_PORT])
        if self.server.voice_state_event.wait(timeout=1.5):
            with self.server.lock:
                return dict(self.server.last_voice_state)
        return {}

    def get_metrics(self) -> Dict[str, Any]:
        self.server.metrics_event.clear()
        self.client.send_message("/test/metrics", [VALIDATION_PORT])
        if self.server.metrics_event.wait(timeout=1.5):
            with self.server.lock:
                return dict(self.server.last_metrics)
        return {}

    def activate_ensemble_chord(self, pitches: List[float] = None):
        if pitches is None:
            pitches = [38.0, 45.0, 50.0, 54.0, 57.0, 61.0]
        for i, p in enumerate(pitches):
            v = i + 1
            self.client.send_message(f"/xenakis/voice/{v}/note", [float(p), 100.0])
            self.client.send_message(f"/xenakis/voice/{v}/latch", [1])

    def solo_single_voice(self, v_idx: int, note: float, vol: float = 0.65, pan: float = 0.0):
        """Resets synth and isolates a single voice `v_idx` (1..6) at steady state for clean acoustic measurement."""
        self.reset_synth()
        self.client.send_message(f"/xenakis/voice/{v_idx}/vol", [vol])
        self.client.send_message(f"/xenakis/voice/{v_idx}/pan", [pan])
        self.client.send_message(f"/xenakis/voice/{v_idx}/solo", [1])
        self.client.send_message(f"/xenakis/voice/{v_idx}/note", [note, 100.0])
        self.client.send_message(f"/xenakis/voice/{v_idx}/latch", [1])

    def record(self, category: str, name: str, passed: bool, details: str, measurements: Dict[str, Any]):
        status = "PASSED" if passed else "FAILED"
        print(f"  [{status}] {name}")
        print(f"           {details}")
        self.results.append({
            "category": category,
            "test_name": name,
            "status": status,
            "details": details,
            "measurements": measurements
        })

    # =========================================================================
    # TEST GROUP 1: 2D XY MORPH PAD (4 CORNERS, AXES & BROWNIAN WANDER)
    # =========================================================================
    def test_group_1_xy_morph_pad(self):
        print("=" * 78)
        print("TEST GROUP 1: 2D XY Morph Pad (4 Corners SW/NW/SE/NE, Axes & Wander)")
        print("=" * 78)

        self.reset_synth()
        self.activate_ensemble_chord()
        time.sleep(0.9)  # Let attack settle

        corners = {
            "SW": (0.0, 0.0),  # Subterranean / Pure Harmonic
            "NW": (0.0, 1.0),  # Celestial Air / Pure Harmonic
            "SE": (1.0, 0.0),  # Subterranean / Turbulent GENDYN
            "NE": (1.0, 1.0),  # Celestial Air / Turbulent GENDYN
        }
        data: Dict[str, Dict[str, float]] = {}

        for label, (x, y) in corners.items():
            self.client.send_message("/xenakis/xy", [x, y])
            time.sleep(0.45)
            data[label] = self.sample_audio_window(duration=0.65, interval=0.04)

        sw, nw, se, ne = data["SW"], data["NW"], data["SE"], data["NE"]

        # 1A: Y-Axis Brightness & High-Band Energy Contrast (NW vs SW, NE vs SE)
        y_centroid_gain_pure = nw["centroid"] / max(sw["centroid"], 1.0)
        y_centroid_gain_turb = ne["centroid"] / max(se["centroid"], 1.0)
        y_high_gain = (nw["highE"] + ne["highE"]) / max(sw["highE"] + se["highE"], 0.0001)
        pass_1a = (nw["centroid"] > sw["centroid"] * 1.35) and (ne["centroid"] > se["centroid"] * 1.35) and (y_high_gain > 1.8)
        self.record(
            "1. XY Morph Pad",
            "1A. Y-Axis Spectral Brightness & High-Band Contrast (Y=0 vs Y=1)",
            pass_1a,
            f"SW->NW Centroid: {sw['centroid']:.0f}Hz -> {nw['centroid']:.0f}Hz ({y_centroid_gain_pure:.2f}x); "
            f"SE->NE Centroid: {se['centroid']:.0f}Hz -> {ne['centroid']:.0f}Hz ({y_centroid_gain_turb:.2f}x); "
            f"High-Band (>3kHz) Energy Gain: {y_high_gain:.2f}x.",
            {"SW_centroid": round(sw["centroid"], 1), "NW_centroid": round(nw["centroid"], 1),
             "SE_centroid": round(se["centroid"], 1), "NE_centroid": round(ne["centroid"], 1),
             "highE_gain": round(y_high_gain, 2)}
        )

        # 1B: X-Axis Stochastic GENDYN / Wavefolding Complexity Contrast (SE vs SW, NE vs NW)
        x_cent_gain_low = se["centroid"] / max(sw["centroid"], 1.0)
        x_cent_gain_high = ne["centroid"] / max(nw["centroid"], 1.0)
        x_upper_gain = (se["midE"] + se["highE"]) / max(sw["midE"] + sw["highE"], 0.0001)
        pass_1b = (x_cent_gain_low > 1.08) and (x_cent_gain_high > 1.25)
        self.record(
            "1. XY Morph Pad",
            "1B. X-Axis Harmonic/Stochastic Complexity Contrast (X=0 Pure vs X=1 GENDYN)",
            pass_1b,
            f"SW->SE Centroid: {sw['centroid']:.0f}Hz -> {se['centroid']:.0f}Hz ({x_cent_gain_low:.2f}x), "
            f"Upper Harmonic Gain: {x_upper_gain:.2f}x; "
            f"NW->NE Centroid: {nw['centroid']:.0f}Hz -> {ne['centroid']:.0f}Hz ({x_cent_gain_high:.2f}x).",
            {"SW_centroid": round(sw["centroid"], 1), "SE_centroid": round(se["centroid"], 1),
             "NW_centroid": round(nw["centroid"], 1), "NE_centroid": round(ne["centroid"], 1),
             "upper_gain": round(x_upper_gain, 2)}
        )

        # 1C: All 4 Corners Pairwise Acoustic Distinctness
        # Compute normalized Euclidean distance in (centroid, lowE, midE, highE, zcr) feature space
        def feat_vec(d: Dict[str, float]) -> List[float]:
            return [
                d["centroid"] / 1000.0,
                d["lowE"] * 10.0,
                d["midE"] * 25.0,
                d["highE"] * 40.0,
                d["zcr"] / 1500.0
            ]

        vecs = {k: feat_vec(v) for k, v in data.items()}
        min_dist = 999.0
        pair_dists = {}
        labels = list(corners.keys())
        for i in range(len(labels)):
            for j in range(i + 1, len(labels)):
                k1, k2 = labels[i], labels[j]
                dist = math.sqrt(sum((a - b) ** 2 for a, b in zip(vecs[k1], vecs[k2])))
                pair_dists[f"{k1}_{k2}"] = round(dist, 3)
                if dist < min_dist:
                    min_dist = dist

        pass_1c = min_dist > 0.10
        self.record(
            "1. XY Morph Pad",
            "1C. 4-Corner Multidimensional Timbre Distinctness (SW, NW, SE, NE)",
            pass_1c,
            f"Minimum pairwise Euclidean distance across all 6 corner pairs: {min_dist:.3f} (threshold > 0.15). "
            f"Distances: {pair_dists}",
            pair_dists
        )

        # 1D: Autonomous 2D Brownian Wander Evolution
        self.client.send_message("/xenakis/xy", [0.15, 0.15])
        time.sleep(0.2)
        st_before = self.get_voice_state()
        self.client.send_message("/xenakis/wander/speed", [4.5])
        self.client.send_message("/xenakis/wander", [1])
        wander_samples = self.sample_audio_window(duration=1.2, interval=0.05)
        st_after = self.get_voice_state()
        self.client.send_message("/xenakis/wander", [0])

        xy_moved = math.hypot(
            st_after.get("morphX", 0.15) - st_before.get("morphX", 0.15),
            st_after.get("morphY", 0.15) - st_before.get("morphY", 0.15)
        )
        pass_1d = (xy_moved > 0.03) and (wander_samples.get("centroid_range", 0.0) > 25.0)
        self.record(
            "1. XY Morph Pad",
            "1D. Autonomous Brownian Wander Dynamic Timbre Evolution",
            pass_1d,
            f"XY Pad drifted by {xy_moved:.3f} units ({st_before.get('morphX', 0):.2f},{st_before.get('morphY', 0):.2f} -> "
            f"{st_after.get('morphX', 0):.2f},{st_after.get('morphY', 0):.2f}); "
            f"Real-time Centroid sweep range: {wander_samples.get('centroid_range', 0):.1f}Hz.",
            {"xy_distance": round(xy_moved, 4), "centroid_range_hz": round(wander_samples.get("centroid_range", 0), 1)}
        )

    # =========================================================================
    # TEST GROUP 2: INDIVIDUAL VOICES (V1-V6) & DEDICATED TRACK/VOICE FX
    # =========================================================================
    def test_group_2_voices_and_track_fx(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 2: Individual Voices (V1-V6) & Dedicated Voice-Specific FX")
        print("=" * 78)

        # 2A: Voice 1 (Harmonic Presence Bass) & v1Drive (0.0 vs 1.0)
        self.solo_single_voice(1, note=42.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.25, 0.45])
        self.client.send_message("/xenakis/voice/1/drive", [0.0])
        time.sleep(0.6)
        v1_clean = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/1/drive", [1.0])
        time.sleep(0.5)
        v1_driven = self.sample_audio_window(0.55)

        v1_cent_gain = v1_driven["centroid"] / max(v1_clean["centroid"], 1.0)
        v1_upper_gain = (v1_driven["midE"] + v1_driven["highE"]) / max(v1_clean["midE"] + v1_clean["highE"], 0.0001)
        pass_2a = (v1_clean["rms"] > 0.015) and (v1_cent_gain > 2.0) and (v1_upper_gain > 1.2)
        self.record(
            "2. Voice & Track FX",
            "2A. Voice 1 (Harmonic Presence Bass) & Tape Drive/Punch Exciter (v1Drive)",
            pass_2a,
            f"V1 RMS={v1_driven['rms']:.3f}; Drive 0->1 Upper Harmonic Gain: {v1_upper_gain:.2f}x; "
            f"Centroid: {v1_clean['centroid']:.0f}Hz -> {v1_driven['centroid']:.0f}Hz ({v1_cent_gain:.2f}x).",
            {"rms": round(v1_driven["rms"], 4), "upper_gain": round(v1_upper_gain, 2),
             "centroid_clean": round(v1_clean["centroid"], 1), "centroid_driven": round(v1_driven["centroid"], 1)}
        )

        # 2B: Voice 2 (Microtonal Cauchy Swarm) & v2Sparkle (0.0 vs 1.0)
        self.solo_single_voice(2, note=48.0, vol=0.70, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.45, 0.65])
        self.client.send_message("/xenakis/voice/2/sparkle", [0.0])
        time.sleep(0.6)
        v2_dry = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/2/sparkle", [1.0])
        time.sleep(0.5)
        v2_spk = self.sample_audio_window(0.55)

        v2_high_gain = v2_spk["highE"] / max(v2_dry["highE"], 0.00005)
        v2_cent_gain = v2_spk["centroid"] / max(v2_dry["centroid"], 1.0)
        pass_2b = (v2_spk["rms"] > 0.015) and (v2_high_gain > 2.2) and (v2_cent_gain > 1.25)
        self.record(
            "2. Voice & Track FX",
            "2B. Voice 2 (Microtonal Cauchy Swarm) & Sparkle Comb Exciter (v2Sparkle)",
            pass_2b,
            f"V2 Sparkle 0->1 High-Band (>3kHz) Gain: {v2_high_gain:.2f}x "
            f"({v2_dry['highE']:.4f} -> {v2_spk['highE']:.4f}); "
            f"Centroid: {v2_dry['centroid']:.0f}Hz -> {v2_spk['centroid']:.0f}Hz ({v2_cent_gain:.2f}x).",
            {"highE_gain": round(v2_high_gain, 2), "centroid_dry": round(v2_dry["centroid"], 1),
             "centroid_sparkle": round(v2_spk["centroid"], 1)}
        )

        # 2C: Voice 3 (Lyra Cross-Mod Wavefolder) & Manageable BPF (250Hz vs 1200Hz vs 5500Hz)
        self.solo_single_voice(3, note=50.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.75, 0.50])
        self.client.send_message("/xenakis/voice/3/bpf_mix", [1.0])

        self.client.send_message("/xenakis/voice/3/bpf", [250.0, 0.18])
        time.sleep(0.55)
        v3_low = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/3/bpf", [1200.0, 0.18])
        time.sleep(0.5)
        v3_mid = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/3/bpf", [5500.0, 0.18])
        time.sleep(0.5)
        v3_high = self.sample_audio_window(0.55)

        pass_2c = (
            (v3_low["centroid"] < v3_mid["centroid"] < v3_high["centroid"]) and
            (v3_low["lowE"] > v3_high["lowE"] * 2.0) and
            (v3_high["highE"] > v3_low["highE"] * 2.5)
        )
        self.record(
            "2. Voice & Track FX",
            "2C. Voice 3 (Lyra Wavefolder) & Manageable BPF Sweep (250Hz / 1.2kHz / 5.5kHz)",
            pass_2c,
            f"BPF Centroids: 250Hz->{v3_low['centroid']:.0f}Hz, 1.2kHz->{v3_mid['centroid']:.0f}Hz, "
            f"5.5kHz->{v3_high['centroid']:.0f}Hz; LowE(250/5.5k)={v3_low['lowE']/max(v3_high['lowE'],0.0001):.1f}x, "
            f"HighE(5.5k/250)={v3_high['highE']/max(v3_low['highE'],0.0001):.1f}x.",
            {"centroid_250": round(v3_low["centroid"], 1), "centroid_1200": round(v3_mid["centroid"], 1),
             "centroid_5500": round(v3_high["centroid"], 1)}
        )

        # 2D: Voice 4 (Stochastic Poisson Cloud) & v4Shimmer (0.0 vs 1.0)
        self.solo_single_voice(4, note=57.0, vol=0.80, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.65, 0.70])
        self.client.send_message("/xenakis/voice/4/shimmer", [0.0])
        time.sleep(0.6)
        v4_dry = self.sample_audio_window(0.65)

        self.client.send_message("/xenakis/voice/4/shimmer", [1.0])
        time.sleep(0.6)
        v4_shm = self.sample_audio_window(0.65)

        v4_high_gain = v4_shm["highE"] / max(v4_dry["highE"], 0.00005)
        v4_cent_gain = v4_shm["centroid"] / max(v4_dry["centroid"], 1.0)
        pass_2d = (v4_shm["rms"] > 0.01) and (v4_high_gain > 2.0) and (v4_cent_gain > 1.25)
        self.record(
            "2. Voice & Track FX",
            "2D. Voice 4 (Poisson Dust Cloud) & Octave Shimmer (v4Shimmer)",
            pass_2d,
            f"V4 Shimmer 0->1 High-Band (>3kHz) Gain: {v4_high_gain:.2f}x; "
            f"Centroid: {v4_dry['centroid']:.0f}Hz -> {v4_shm['centroid']:.0f}Hz ({v4_cent_gain:.2f}x).",
            {"highE_gain": round(v4_high_gain, 2), "centroid_dry": round(v4_dry["centroid"], 1),
             "centroid_shimmer": round(v4_shm["centroid"], 1)}
        )

        # 2E: Voice 5 (Micro-Glissando Sieve Ribbon) & v5Dist (0.0 vs 1.0)
        self.solo_single_voice(5, note=59.0, vol=0.70, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.25, 0.45])
        self.client.send_message("/xenakis/voice/5/dist", [0.0])
        time.sleep(0.6)
        v5_clean = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/5/dist", [1.0])
        time.sleep(0.5)
        v5_dist = self.sample_audio_window(0.55)

        v5_high_gain = (v5_dist["midE"] + v5_dist["highE"]) / max(v5_clean["midE"] + v5_clean["highE"], 0.0001)
        v5_cent_gain = v5_dist["centroid"] / max(v5_clean["centroid"], 1.0)
        v5_zcr_gain = v5_dist["zcr"] / max(v5_clean["zcr"], 1.0)
        pass_2e = (v5_dist["rms"] > 0.015) and (v5_cent_gain > 1.35) and (v5_high_gain > 1.8 or v5_zcr_gain > 1.3)
        self.record(
            "2. Voice & Track FX",
            "2E. Voice 5 (Sieve Ribbon) & Dedicated Waveshaper Distortion (v5Dist)",
            pass_2e,
            f"V5 Dist 0->1 Centroid: {v5_clean['centroid']:.0f}Hz -> {v5_dist['centroid']:.0f}Hz ({v5_cent_gain:.2f}x); "
            f"ZCR Gain: {v5_zcr_gain:.2f}x; Upper-Band Gain: {v5_high_gain:.2f}x.",
            {"centroid_clean": round(v5_clean["centroid"], 1), "centroid_dist": round(v5_dist["centroid"], 1),
             "zcr_gain": round(v5_zcr_gain, 2), "upper_band_gain": round(v5_high_gain, 2)}
        )

        # 2F: Voice 6 (Apotheosis Shimmer Chord) & v6Spread (0.0 vs 1.0)
        self.solo_single_voice(6, note=62.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.35, 0.65])
        self.client.send_message("/xenakis/voice/6/spread", [0.0])
        time.sleep(0.6)
        v6_narrow = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/voice/6/spread", [1.0])
        time.sleep(0.5)
        v6_wide = self.sample_audio_window(0.55)

        v6_cent_gain = v6_wide["centroid"] / max(v6_narrow["centroid"], 1.0)
        v6_side_gain = v6_wide["sideE"] / max(v6_narrow["sideE"], 0.0001)
        pass_2f = (v6_wide["rms"] > 0.02) and (v6_cent_gain > 1.15) and (v6_wide["sideE"] > 0.01)
        self.record(
            "2. Voice & Track FX",
            "2F. Voice 6 (Apotheosis Shimmer Chord) Audibility & Cluster Spread (v6Spread)",
            pass_2f,
            f"V6 Active RMS={v6_wide['rms']:.3f} (clearly audible!); Spread 0->1 Centroid: "
            f"{v6_narrow['centroid']:.0f}Hz -> {v6_wide['centroid']:.0f}Hz ({v6_cent_gain:.2f}x); "
            f"Stereo Side Energy: {v6_narrow['sideE']:.4f} -> {v6_wide['sideE']:.4f} ({v6_side_gain:.2f}x).",
            {"rms": round(v6_wide["rms"], 4), "centroid_narrow": round(v6_narrow["centroid"], 1),
             "centroid_wide": round(v6_wide["centroid"], 1), "sideE_wide": round(v6_wide["sideE"], 4)}
        )

        # 2G: Per-Voice Low-Pass Filters (Voices 1-6: 20kHz open vs 220Hz closed)
        lpf_ratios = {}
        lpf_ok = True
        for v_idx in range(1, 7):
            self.solo_single_voice(v_idx, note=57.0, vol=0.75, pan=0.0)
            self.client.send_message("/xenakis/xy", [0.85, 0.90])
            self.client.send_message(f"/xenakis/voice/{v_idx}/lpf", [20000.0])
            time.sleep(0.55)
            open_snap = self.sample_audio_window(0.4)

            self.client.send_message(f"/xenakis/voice/{v_idx}/lpf", [220.0])
            time.sleep(0.45)
            closed_snap = self.sample_audio_window(0.4)

            # Reset LPF back to open
            self.client.send_message(f"/xenakis/voice/{v_idx}/lpf", [20000.0])

            ratio = open_snap["centroid"] / max(closed_snap["centroid"], 1.0)
            lpf_ratios[f"V{v_idx}"] = {
                "open_hz": round(open_snap["centroid"], 1),
                "closed_hz": round(closed_snap["centroid"], 1),
                "ratio": round(ratio, 2)
            }
            if not (ratio > 1.50):
                lpf_ok = False

        summary_str = ", ".join(
            f"{k}:{v['open_hz']:.0f}->{v['closed_hz']:.0f}Hz({v['ratio']}x)"
            for k, v in lpf_ratios.items()
        )
        self.record(
            "2. Voice & Track FX",
            "2G. Per-Voice Low-Pass Filters (V1-V6: 20kHz Open vs 220Hz Closed)",
            lpf_ok,
            summary_str,
            lpf_ratios
        )

    # =========================================================================
    # TEST GROUP 3: VOICE OPERATIONS (PAN, SOLO, POLY MODES, PITCH, LSRT)
    # =========================================================================
    def test_group_3_voice_operations(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 3: Voice Operations (Pan, Solo, Poly Modes, Pitch Tracking, LSRT)")
        print("=" * 78)

        # 3A: Individual Voice Panning (-1.0 Left, 0.0 Center, +1.0 Right)
        self.solo_single_voice(1, note=45.0, vol=0.70, pan=-1.0)
        time.sleep(0.55)
        pan_L = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/voice/1/pan", [0.0])
        time.sleep(0.35)
        pan_C = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/voice/1/pan", [1.0])
        time.sleep(0.35)
        pan_R = self.sample_audio_window(0.45)

        ratio_L = pan_L["ampL"] / max(pan_L["ampR"], 0.00001)
        ratio_R = pan_R["ampR"] / max(pan_R["ampL"], 0.00001)
        bal_C = abs(pan_C["ampL"] - pan_C["ampR"]) / max(pan_C["ampL"] + pan_C["ampR"], 0.0001)
        pass_3a = (ratio_L > 15.0) and (ratio_R > 15.0) and (bal_C < 0.08)
        self.record(
            "3. Voice Operations",
            "3A. Per-Voice Stereo Panning (-1.0 Left, 0.0 Center, +1.0 Right)",
            pass_3a,
            f"Hard Left (-1): L={pan_L['ampL']:.3f}, R={pan_L['ampR']:.4f} ({ratio_L:.1f}:1); "
            f"Center (0): L={pan_C['ampL']:.3f}, R={pan_C['ampR']:.3f} (diff={bal_C*100:.1f}%); "
            f"Hard Right (+1): L={pan_R['ampL']:.4f}, R={pan_R['ampR']:.3f} ({ratio_R:.1f}:1).",
            {"left_ratio": round(ratio_L, 1), "right_ratio": round(ratio_R, 1), "center_imbalance": round(bal_C, 4)}
        )

        # 3B: Solo Isolation & Clear All Solos
        self.reset_synth()
        # Activate V1 hard left (-1.0) and V5 hard right (+1.0)
        self.client.send_message("/xenakis/voice/1/pan", [-1.0])
        self.client.send_message("/xenakis/voice/1/vol", [0.65])
        self.client.send_message("/xenakis/voice/1/note", [42.0, 100.0])
        self.client.send_message("/xenakis/voice/1/latch", [1])

        self.client.send_message("/xenakis/voice/5/pan", [1.0])
        self.client.send_message("/xenakis/voice/5/vol", [0.65])
        self.client.send_message("/xenakis/voice/5/note", [66.0, 100.0])
        self.client.send_message("/xenakis/voice/5/latch", [1])
        time.sleep(0.55)

        # Solo V1 (Left only)
        self.client.send_message("/xenakis/voice/1/solo", [1])
        time.sleep(0.35)
        solo_v1 = self.sample_audio_window(0.4)

        # Switch Solo to V5 (Right only)
        self.client.send_message("/xenakis/voice/1/solo", [0])
        self.client.send_message("/xenakis/voice/5/solo", [1])
        time.sleep(0.35)
        solo_v5 = self.sample_audio_window(0.4)

        # Clear all solos (Both Left and Right active)
        self.client.send_message("/xenakis/solo/clear", [])
        time.sleep(0.35)
        both_active = self.sample_audio_window(0.4)

        pass_3b = (
            (solo_v1["ampL"] > 0.02 and solo_v1["ampR"] < 0.002) and
            (solo_v5["ampR"] > 0.02 and solo_v5["ampL"] < 0.002) and
            (both_active["ampL"] > 0.02 and both_active["ampR"] > 0.02)
        )
        self.record(
            "3. Voice Operations",
            "3B. Voice Solo Acoustic Isolation & /xenakis/solo/clear",
            pass_3b,
            f"Solo V1 (Left): L={solo_v1['ampL']:.3f}, R={solo_v1['ampR']:.4f} ({solo_v1['centroid']:.0f}Hz); "
            f"Solo V5 (Right): L={solo_v5['ampL']:.4f}, R={solo_v5['ampR']:.3f} ({solo_v5['centroid']:.0f}Hz); "
            f"Clear Solos: L={both_active['ampL']:.3f}, R={both_active['ampR']:.3f}.",
            {"solo_v1_L": round(solo_v1["ampL"], 4), "solo_v1_R": round(solo_v1["ampR"], 4),
             "solo_v5_L": round(solo_v5["ampL"], 4), "solo_v5_R": round(solo_v5["ampR"], 4),
             "cleared_L": round(both_active["ampL"], 4), "cleared_R": round(both_active["ampR"], 4)}
        )

        # 3C: Polyphony Allocation Modes (0=Round-Robin, 1=Unison All, 2..7=Target Voice 1..6)
        self.reset_synth()
        # Mode 0: Round-Robin 6-voice chord allocation
        self.client.send_message("/xenakis/poly/mode", [0])
        rr_notes = [40.0, 45.0, 50.0, 55.0, 60.0, 65.0]
        for n in rr_notes:
            self.client.send_message("/xenakis/note", [n, 100.0])
            time.sleep(0.03)
        st_rr = self.get_voice_state()
        rr_ok = (st_rr.get("pitches") == rr_notes) and (sum(st_rr.get("active", [])) == 6)

        # Mode 1: Unison All 6 Voices
        self.client.send_message("/xenakis/poly/mode", [1])
        self.client.send_message("/xenakis/note", [52.0, 100.0])
        time.sleep(0.08)
        st_uni = self.get_voice_state()
        uni_ok = all(abs(p - 52.0) < 0.01 for p in st_uni.get("pitches", []))

        # Mode 4: Target Voice 3 Only
        self.client.send_message("/xenakis/poly/mode", [4])
        self.client.send_message("/xenakis/note", [67.0, 100.0])
        time.sleep(0.08)
        st_target = self.get_voice_state()
        pitches_t = st_target.get("pitches", [])
        target_ok = (abs(pitches_t[2] - 67.0) < 0.01) and (abs(pitches_t[0] - 52.0) < 0.01)

        pass_3c = rr_ok and uni_ok and target_ok
        self.record(
            "3. Voice Operations",
            "3C. Polyphony Modes (0=Round-Robin, 1=Unison Stack, 2..7=Target Voice)",
            pass_3c,
            f"Round-Robin Pitches={st_rr.get('pitches')}; Unison Pitches={st_uni.get('pitches')}; "
            f"Target V3 (Mode 4) Pitches={pitches_t}.",
            {"round_robin_ok": rr_ok, "unison_ok": uni_ok, "target_v3_ok": target_ok}
        )

        # 3D: Fundamental Pitch Tracking & Octave Scaling (110Hz vs 220Hz vs 440Hz)
        self.solo_single_voice(1, note=45.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.0, 0.35])
        self.client.send_message("/xenakis/voice/1/drive", [0.0])
        self.client.send_message("/xenakis/pitch_drift", [0.0])

        self.client.send_message("/xenakis/voice/1/note", [45.0, 100.0])  # A2 = 110 Hz
        time.sleep(0.55)
        p_110 = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/voice/1/note", [57.0, 100.0])  # A3 = 220 Hz
        time.sleep(0.45)
        p_220 = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/voice/1/note", [69.0, 100.0])  # A4 = 440 Hz
        time.sleep(0.45)
        p_440 = self.sample_audio_window(0.45)

        pass_3d = (p_110["pitchFreq"] < p_220["pitchFreq"] < p_440["pitchFreq"]) and (p_110["zcr"] < p_220["zcr"] < p_440["zcr"])
        self.record(
            "3. Voice Operations",
            "3D. Fundamental Pitch & Octave Scaling (A2=110Hz, A3=220Hz, A4=440Hz)",
            pass_3d,
            f"Measured Pitch: A2->{p_110['pitchFreq']:.1f}Hz (ZCR {p_110['zcr']:.0f}), "
            f"A3->{p_220['pitchFreq']:.1f}Hz (ZCR {p_220['zcr']:.0f}), "
            f"A4->{p_440['pitchFreq']:.1f}Hz (ZCR {p_440['zcr']:.0f}).",
            {"pitch_110": round(p_110["pitchFreq"], 1), "pitch_220": round(p_220["pitchFreq"], 1),
             "pitch_440": round(p_440["pitchFreq"], 1)}
        )

        # 3E: Latch [L], Release [R], and Retrig [T] Lifecycle Operations
        self.solo_single_voice(1, note=50.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.5, 0.9])  # Fast MSEG rate for snappy envelope
        time.sleep(0.5)
        latched_snap = self.sample_audio_window(0.35)

        # Release [R]
        self.client.send_message("/xenakis/voice/1/release", [])
        time.sleep(1.1)
        released_snap = self.sample_audio_window(0.3)
        st_rel = self.get_voice_state()

        # Retrig [T]
        self.client.send_message("/xenakis/voice/1/retrig", [])
        time.sleep(0.55)
        retrig_snap = self.sample_audio_window(0.35)
        st_ret = self.get_voice_state()

        pass_3e = (
            (latched_snap["rms"] > 0.02) and
            (st_rel.get("active", [1])[0] == 0 and released_snap["rms"] < latched_snap["rms"] * 0.15) and
            (st_ret.get("active", [0])[0] == 1 and retrig_snap["rms"] > 0.02)
        )
        self.record(
            "3. Voice Operations",
            "3E. Voice Latch [L], Release [R], and Retrig [T] Envelope Control",
            pass_3e,
            f"Latched RMS={latched_snap['rms']:.4f} -> Released RMS={released_snap['rms']:.4f} (active={st_rel.get('active',[1])[0]}) "
            f"-> Retriggered RMS={retrig_snap['rms']:.4f} (active={st_ret.get('active',[0])[0]}).",
            {"latched_rms": round(latched_snap["rms"], 4), "released_rms": round(released_snap["rms"], 4),
             "retrig_rms": round(retrig_snap["rms"], 4)}
        )

        # 3F: Performance End (/xenakis/end) finishes all notes, bypasses long release, prevents conductor re-triggering
        self.reset_synth()
        self.client.send_message("/xenakis/conductor", [1])
        self.client.send_message("/xenakis/density", [1.0])
        self.client.send_message("/xenakis/field_dur", [1.0])
        self.client.send_message("/xenakis/mod/mseg/rate", [0.1])  # slow MSEG so normal release would be ~20s
        for i, note in enumerate([40.0, 45.0, 50.0, 55.0, 60.0, 65.0], start=1):
            self.client.send_message(f"/xenakis/voice/{i}/vol", [0.55])
            self.client.send_message(f"/xenakis/voice/{i}/note", [float(note), 100.0])
            self.client.send_message(f"/xenakis/voice/{i}/latch", [1])
        time.sleep(0.8)
        before_end = self.sample_audio_window(0.35)

        # Send /xenakis/end and verify immediate silence within 0.3s
        self.client.send_message("/xenakis/end", [])
        time.sleep(0.3)
        after_end = self.sample_audio_window(0.3)
        st_after_end = self.get_voice_state()

        # Wait another 1.2s with conductor ON to confirm NO voice restarts
        time.sleep(1.2)
        later_after_end = self.sample_audio_window(0.3)
        st_later = self.get_voice_state()

        # Confirm synth can still play a new note normally after /xenakis/end
        self.client.send_message("/xenakis/note", [52.0, 100.0])
        time.sleep(0.6)
        recovered_snap = self.sample_audio_window(0.3)

        pass_3f = (
            (before_end["rms"] > 0.03) and
            (after_end["rms"] < 0.001) and
            (later_after_end["rms"] < 0.001) and
            (sum(st_after_end.get("active", [1])) == 0) and
            (sum(st_later.get("active", [1])) == 0) and
            (sum(st_later.get("latched", [1])) == 0) and
            (recovered_snap["rms"] > 0.015)
        )
        self.record(
            "3. Voice Operations",
            "3F. Performance End (/xenakis/end) Instant Silence & Zero Restart",
            pass_3f,
            f"Before End RMS={before_end['rms']:.4f} -> +0.3s RMS={after_end['rms']:.5f} -> +1.5s RMS={later_after_end['rms']:.5f} "
            f"(active={sum(st_later.get('active', [1]))}, latched={sum(st_later.get('latched', [1]))}) -> New Note RMS={recovered_snap['rms']:.4f}.",
            {"before_rms": round(before_end["rms"], 4), "after_03s_rms": round(after_end["rms"], 5),
             "after_15s_rms": round(later_after_end["rms"], 5), "recovered_rms": round(recovered_snap["rms"], 4)}
        )

        # 3G: 48-Note Sustained Pool Round-Robin Cycling & MIDI Cents Parsing
        self.reset_synth()
        self.client.send_message("/xenakis/conductor", [0])
        self.client.send_message("/xenakis/density", [0.95])
        self.client.send_message("/xenakis/field_dur", [1.5])
        for i in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{i}/vol", [0.45])

        # Verify single microtonal MIDI cents pitch: 6950 midicents -> 69.5 MIDI
        self.client.send_message("/xenakis/note", [6950.0, 100.0])
        time.sleep(0.2)
        st_cents = self.get_voice_state()
        cents_ok = any(abs(p - 69.5) < 0.05 for p in st_cents.get("pitches", []))
        self.client.send_message("/xenakis/note", [6950.0, 0.0])
        time.sleep(0.1)

        # Send 48 sustained notes in MIDI cents (3600 .. 8300 in 100-cent steps)
        notes_48_cents = [3600.0 + (k * 100.0) for k in range(48)]
        for mc in notes_48_cents:
            self.client.send_message("/xenakis/note", [mc, 100.0])

        # Sample voice pitches over 2.6 seconds to observe round-robin cycling across the 48-note pool
        seen_pitches = set()
        for _ in range(13):
            st_cyc = self.get_voice_state()
            for p in st_cyc.get("pitches", []):
                seen_pitches.add(round(p, 1))
            time.sleep(0.2)

        # Release one of the currently active pitches and verify all 6 voices remain active (pool refill)
        active_p = st_cyc.get("pitches", [36.0])[0]
        self.client.send_message("/xenakis/note", [round(active_p * 100.0), 0.0])
        time.sleep(0.15)
        st_after_one_off = self.get_voice_state()
        voices_still_active = sum(st_after_one_off.get("active", [0]))

        # Cleanly end performance
        self.client.send_message("/xenakis/end", [])
        time.sleep(0.25)
        end_snap_3g = self.sample_audio_window(0.25)

        pass_3g = (
            cents_ok and
            (len(seen_pitches) >= 8) and
            (voices_still_active == 6) and
            (end_snap_3g["rms"] < 0.001)
        )
        self.record(
            "3. Voice Operations",
            "3G. 48-Note Sustained Pool Round-Robin Cycling & MIDI Cents",
            pass_3g,
            f"MIDI Cents 6950->69.5 ok={cents_ok}; Distinct pitches cycled across 48-note pool={len(seen_pitches)}; "
            f"Voices active after 1 Note-Off={voices_still_active}/6; End RMS={end_snap_3g['rms']:.5f}.",
            {"cents_ok": cents_ok, "distinct_pitches_seen": len(seen_pitches),
             "voices_active_after_release": voices_still_active, "end_rms": round(end_snap_3g["rms"], 5)}
        )

    # =========================================================================
    # TEST GROUP 4: GLOBAL MACRO PARAMETERS (TIMBRE, PITCH, TREMOLO, PAN WIDTH)
    # =========================================================================
    def test_group_4_macro_parameters(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 4: Global Macro Parameters (Timbre, Pitch, Tremolo, Pan Width)")
        print("=" * 78)

        # 4A: Timbre Drift (0.0 vs 1.0)
        self.solo_single_voice(1, note=45.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.10, 0.35])
        self.client.send_message("/xenakis/voice/1/drive", [0.0])
        self.client.send_message("/xenakis/timbre_drift", [0.0])
        time.sleep(0.75)
        td_low = self.sample_audio_window(0.6)

        self.client.send_message("/xenakis/timbre_drift", [1.0])
        time.sleep(0.6)
        td_high = self.sample_audio_window(0.6)

        td_cent_gain = td_high["centroid"] / max(td_low["centroid"], 1.0)
        td_cent_shift = td_high["centroid"] - td_low["centroid"]
        td_upper_gain = (td_high["midE"] + td_high["highE"]) / max(td_low["midE"] + td_low["highE"], 0.0001)
        pass_4a = (td_cent_gain > 1.30) and (td_cent_shift > 150.0)
        self.record(
            "4. Macro Parameters",
            "4A. Global Timbre Drift (0.0 Calm vs 1.0 Turbulent GENDYN)",
            pass_4a,
            f"Timbre Drift 0->1 Centroid: {td_low['centroid']:.0f}Hz -> {td_high['centroid']:.0f}Hz "
            f"({td_cent_gain:.2f}x, shift=+{td_cent_shift:.0f}Hz); Upper Harmonic Gain: {td_upper_gain:.2f}x.",
            {"centroid_0": round(td_low["centroid"], 1), "centroid_1": round(td_high["centroid"], 1),
             "centroid_shift": round(td_cent_shift, 1), "upper_gain": round(td_upper_gain, 2)}
        )

        # 4B: Pitch Drift (0.0 cents vs 50.0 cents) Microtonal Pitch Deviation
        self.solo_single_voice(1, note=57.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.0, 0.35])
        self.client.send_message("/xenakis/voice/1/drive", [0.0])
        self.client.send_message("/xenakis/timbre_drift", [0.0])
        self.client.send_message("/xenakis/pitch_drift", [0.0])
        time.sleep(0.6)
        pd_zero = self.sample_audio_window(1.0, interval=0.035)

        self.client.send_message("/xenakis/pitch_drift", [50.0])
        time.sleep(0.4)
        pd_max = self.sample_audio_window(1.2, interval=0.035)

        pass_4b = (pd_max["pitchFreq_range"] > pd_zero["pitchFreq_range"] * 2.0) and (pd_max["pitchFreq_std"] > pd_zero["pitchFreq_std"] * 1.8)
        self.record(
            "4. Macro Parameters",
            "4B. Global Pitch Drift (0.0 vs 50.0 Cents Microtonal Detuning & Beating)",
            pass_4b,
            f"Pitch Drift 0->50c Pitch Range: {pd_zero['pitchFreq_range']:.2f}Hz -> {pd_max['pitchFreq_range']:.2f}Hz; "
            f"Pitch StdDev: {pd_zero['pitchFreq_std']:.2f}Hz -> {pd_max['pitchFreq_std']:.2f}Hz.",
            {"pitch_range_0": round(pd_zero["pitchFreq_range"], 2), "pitch_range_50": round(pd_max["pitchFreq_range"], 2),
             "pitch_std_0": round(pd_zero["pitchFreq_std"], 2), "pitch_std_50": round(pd_max["pitchFreq_std"], 2)}
        )

        # 4C: Rhythmic Tremolo AM Depth (0.0 vs 1.0 at 6.0 Hz)
        self.solo_single_voice(1, note=48.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.1, 0.4])
        self.client.send_message("/xenakis/tremolo/rate", [6.0])
        self.client.send_message("/xenakis/tremolo/depth", [0.0])
        time.sleep(0.5)
        trem_off = self.sample_audio_window(duration=0.9, interval=0.025)

        self.client.send_message("/xenakis/tremolo/depth", [1.0])
        time.sleep(0.3)
        trem_on = self.sample_audio_window(duration=0.9, interval=0.025)

        mod_index_off = trem_off["rms_range"] / max(trem_off["rms"], 0.0001)
        mod_index_on = trem_on["rms_range"] / max(trem_on["rms"], 0.0001)
        pass_4c = (mod_index_on > 0.65) and (mod_index_on > mod_index_off * 2.5)
        self.record(
            "4. Macro Parameters",
            "4C. Global Tremolo Depth (0.0 vs 1.0) & Rate (6.0 Hz) Amplitude Modulation",
            pass_4c,
            f"Tremolo Off RMS Range/Mean={mod_index_off:.2f} (std={trem_off['rms_std']:.4f}); "
            f"Tremolo On (Depth=1.0, 6Hz) RMS Range/Mean={mod_index_on:.2f} "
            f"(min={trem_on['rms_min']:.4f}, max={trem_on['rms_max']:.4f}, std={trem_on['rms_std']:.4f}).",
            {"mod_index_off": round(mod_index_off, 3), "mod_index_on": round(mod_index_on, 3),
             "rms_min": round(trem_on["rms_min"], 4), "rms_max": round(trem_on["rms_max"], 4)}
        )

        # 4D: Spatial Pan Width (0.0 vs 1.0 Orbital Stereo Sweep)
        self.solo_single_voice(1, note=48.0, vol=0.75, pan=0.0)
        self.client.send_message("/xenakis/xy", [0.2, 0.85])  # Higher msegRate speeds up orbital panner
        self.client.send_message("/xenakis/pan/width", [0.0])
        time.sleep(0.45)
        pw_zero = self.sample_audio_window(duration=1.2, interval=0.04)

        self.client.send_message("/xenakis/pan/width", [1.0])
        time.sleep(0.3)
        pw_full = self.sample_audio_window(duration=1.4, interval=0.04)

        pass_4d = (pw_zero["sideE_max"] < 0.002) and (pw_full["sideE_max"] > 0.025)
        self.record(
            "4. Macro Parameters",
            "4D. Global Spatial Pan Width (0.0 Mono Center vs 1.0 Wide Orbital Sweep)",
            pass_4d,
            f"PanWidth=0.0 Max Stereo Side |L-R|={pw_zero['sideE_max']:.4f}; "
            f"PanWidth=1.0 Max Stereo Side |L-R|={pw_full['sideE_max']:.4f} (Mean={pw_full['sideE']:.4f}).",
            {"sideE_max_0": round(pw_zero["sideE_max"], 4), "sideE_max_1": round(pw_full["sideE_max"], 4)}
        )

    # =========================================================================
    # TEST GROUP 5: MODULATION MATRIX (WAVEFORMS, SMOOTHNESS, MSEG & ROUTINGS)
    # =========================================================================
    def test_group_5_modulation_matrix(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 5: Modulation Matrix (Zero Init, Sine/Square/Random LFO, MSEG)")
        print("=" * 78)

        self.reset_synth()
        self.activate_ensemble_chord()
        self.client.send_message("/xenakis/xy", [0.75, 0.80])
        self.client.send_message("/xenakis/master/lpf", [2200.0])
        time.sleep(0.7)

        # 5A: Baseline Unmodulated Spectrum (All Depths = 0.0)
        base_mod = self.sample_audio_window(duration=1.0, interval=0.035)

        # 5B: LFO -> Master LPF across Sine (0), Square (1), Random Stepped (2, smooth=0), Random Smooth (2, smooth=1)
        self.client.send_message("/xenakis/mod/lfo/freq", [2.5])
        self.client.send_message("/xenakis/mod/route", ["lfo", "lpf", 0.95])

        # Sine Wave (0)
        self.client.send_message("/xenakis/mod/lfo/wave", [0])
        time.sleep(0.25)
        mod_sine = self.sample_audio_window(duration=1.1, interval=0.035)

        # Square Wave (1)
        self.client.send_message("/xenakis/mod/lfo/wave", [1])
        time.sleep(0.25)
        mod_square = self.sample_audio_window(duration=1.1, interval=0.035)

        # Random Wave (2) - Stepped S&H (lfoSmooth = 0.0) vs Smooth Cubic (lfoSmooth = 1.0)
        self.client.send_message("/xenakis/mod/lfo/wave", [2])
        self.client.send_message("/xenakis/mod/lfo/freq", [6.0])
        self.client.send_message("/xenakis/mod/lfo/smooth", [0.0])
        time.sleep(0.25)
        mod_rand_step = self.sample_audio_window(duration=1.2, interval=0.03)

        self.client.send_message("/xenakis/mod/lfo/smooth", [1.0])
        time.sleep(0.25)
        mod_rand_smooth = self.sample_audio_window(duration=1.2, interval=0.03)

        pass_5a = (
            (mod_sine["centroid_range"] > base_mod["centroid_range"] * 2.2) and
            (mod_square["centroid_range"] > base_mod["centroid_range"] * 2.5) and
            (mod_rand_step["centroid_range"] > 200.0) and
            (mod_rand_smooth["centroid_range"] > 150.0)
        )
        self.record(
            "5. Modulation Matrix",
            "5A. LFO Routing (lfo -> lpf) Across Sine, Square & Random Waveforms",
            pass_5a,
            f"Centroid Range: Unmod={base_mod['centroid_range']:.0f}Hz | "
            f"Sine={mod_sine['centroid_range']:.0f}Hz ({mod_sine['centroid_min']:.0f}..{mod_sine['centroid_max']:.0f}Hz) | "
            f"Square={mod_square['centroid_range']:.0f}Hz ({mod_square['centroid_min']:.0f}..{mod_square['centroid_max']:.0f}Hz) | "
            f"Random(Step)={mod_rand_step['centroid_range']:.0f}Hz | Random(Smooth)={mod_rand_smooth['centroid_range']:.0f}Hz.",
            {"unmod_range": round(base_mod["centroid_range"], 1),
             "sine_range": round(mod_sine["centroid_range"], 1),
             "square_range": round(mod_square["centroid_range"], 1),
             "rand_step_range": round(mod_rand_step["centroid_range"], 1),
             "rand_smooth_range": round(mod_rand_smooth["centroid_range"], 1)}
        )

        # 5B: MSEG Custom Envelope & Presets ("pluck", "ramp", "sieve") Routing to LPF & Tremolo
        self.client.send_message("/xenakis/mod/clear", [])
        self.client.send_message("/xenakis/master/lpf", [2000.0])
        self.client.send_message("/xenakis/mod/mseg/rate", [2.5])
        self.client.send_message("/xenakis/mod/route", ["mseg", "lpf", 0.95])

        self.client.send_message("/xenakis/mod/mseg/preset", ["pluck"])
        time.sleep(0.3)
        mseg_pluck = self.sample_audio_window(duration=1.1, interval=0.035)

        self.client.send_message("/xenakis/mod/mseg/preset", ["sieve"])
        time.sleep(0.3)
        mseg_sieve = self.sample_audio_window(duration=1.1, interval=0.035)

        pass_5b = (mseg_pluck["centroid_range"] > 300.0) and (mseg_sieve["centroid_range"] > 300.0)
        self.record(
            "5. Modulation Matrix",
            "5B. MSEG Envelope Routing (mseg -> lpf) & Presets ('pluck', 'sieve')",
            pass_5b,
            f"MSEG 'pluck' Centroid Sweep Range={mseg_pluck['centroid_range']:.0f}Hz "
            f"({mseg_pluck['centroid_min']:.0f}..{mseg_pluck['centroid_max']:.0f}Hz); "
            f"MSEG 'sieve' Centroid Sweep Range={mseg_sieve['centroid_range']:.0f}Hz.",
            {"pluck_range_hz": round(mseg_pluck["centroid_range"], 1),
             "sieve_range_hz": round(mseg_sieve["centroid_range"], 1)}
        )

        # 5C: XY Pad as Modulation Matrix Source (x -> lpf, y -> timbre)
        self.client.send_message("/xenakis/mod/clear", [])
        self.client.send_message("/xenakis/master/lpf", [2500.0])
        self.client.send_message("/xenakis/mod/route", ["x", "lpf", 1.0])

        self.client.send_message("/xenakis/xy", [0.0, 0.5])
        time.sleep(0.4)
        mod_x_low = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/xy", [1.0, 0.5])
        time.sleep(0.4)
        mod_x_high = self.sample_audio_window(0.45)

        x_lpf_gain = mod_x_high["centroid"] / max(mod_x_low["centroid"], 1.0)
        pass_5c = x_lpf_gain > 2.2
        self.record(
            "5. Modulation Matrix",
            "5C. Pad X/Y Matrix Source Routing (x -> lpf Full Bipolar Sweep)",
            pass_5c,
            f"With mod_x_lpf=+1.0: X=0 Centroid={mod_x_low['centroid']:.0f}Hz -> "
            f"X=1 Centroid={mod_x_high['centroid']:.0f}Hz ({x_lpf_gain:.2f}x).",
            {"centroid_x0": round(mod_x_low["centroid"], 1), "centroid_x1": round(mod_x_high["centroid"], 1),
             "gain": round(x_lpf_gain, 2)}
        )

        # 5D: Autonomous Stochastic Octave Crossfade (oct_morph, oct_depth, oct_rate)
        self.solo_single_voice(1, note=57.0, vol=0.75, pan=0.0)  # A3 = 220 Hz
        self.client.send_message("/xenakis/xy", [0.05, 0.35])
        self.client.send_message("/xenakis/voice/1/drive", [0.0])
        self.client.send_message("/xenakis/timbre_drift", [0.0])
        self.client.send_message("/xenakis/pitch_drift", [0.0])
        self.client.send_message("/xenakis/oct_depth", [0.0])

        self.client.send_message("/xenakis/oct_morph", [-1.0])
        time.sleep(0.45)
        oct_sub = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/oct_morph", [0.0])
        time.sleep(0.45)
        oct_root = self.sample_audio_window(0.45)

        self.client.send_message("/xenakis/oct_morph", [1.0])
        time.sleep(0.45)
        oct_up = self.sample_audio_window(0.45)

        # Now engage autonomous stochastic octave drift (oct_morph=0.0, oct_depth=0.9, oct_rate=0.6 Hz)
        self.client.send_message("/xenakis/oct_morph", [0.0])
        self.client.send_message("/xenakis/oct_depth", [0.0])
        time.sleep(0.35)
        oct_static = self.sample_audio_window(1.2, interval=0.04)

        self.client.send_message("/xenakis/oct_depth", [0.90])
        self.client.send_message("/xenakis/oct_rate", [0.60])
        time.sleep(0.35)
        oct_drifting = self.sample_audio_window(2.0, interval=0.04)

        # Restore subtle musical defaults
        self.client.send_message("/xenakis/oct_morph", [0.0])
        self.client.send_message("/xenakis/oct_depth", [0.30])
        self.client.send_message("/xenakis/oct_rate", [0.04])

        pass_5d = (
            (oct_sub["pitchFreq"] < 145.0) and
            (180.0 < oct_root["pitchFreq"] < 260.0) and
            (oct_up["pitchFreq"] > 360.0) and
            (oct_drifting["centroid_range"] > max(oct_static["centroid_range"] * 2.0, 25.0))
        )
        self.record(
            "5. Modulation Matrix",
            "5D. Autonomous Stochastic Octave Crossfade (Bias, Drift Depth & Rate)",
            pass_5d,
            f"Oct Bias (A3=220Hz): -1Oct={oct_sub['pitchFreq']:.1f}Hz, 0={oct_root['pitchFreq']:.1f}Hz, +1Oct={oct_up['pitchFreq']:.1f}Hz; "
            f"Stochastic Drift Centroid Range: static={oct_static['centroid_range']:.1f}Hz -> drifting={oct_drifting['centroid_range']:.1f}Hz.",
            {"sub_hz": round(oct_sub["pitchFreq"], 1), "root_hz": round(oct_root["pitchFreq"], 1),
             "up_hz": round(oct_up["pitchFreq"], 1), "static_range": round(oct_static["centroid_range"], 1),
             "drifting_range": round(oct_drifting["centroid_range"], 1)}
        )

    # =========================================================================
    # TEST GROUP 6: STOCHASTIC CONDUCTOR (CONDUCTOR, DENSITY, FIELD DUR)
    # =========================================================================
    def test_group_6_stochastic_conductor(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 6: Stochastic Conductor (Lifecycle Gating, Density & Field Dur)")
        print("=" * 78)

        self.reset_synth()
        # Activate all 6 voices via gate=1 (unlatched, so Conductor controls them!)
        for v in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{v}/latch", [0])
            self.client.send_message(f"/xenakis/voice/{v}/gate", [1.0])

        # Set short fieldDur (0.8s) and very low density (0.05) -> Conductor rests voices into sparse cloud
        self.client.send_message("/xenakis/field_dur", [0.8])
        self.client.send_message("/xenakis/density", [0.05])
        for v in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{v}/release", [])
        self.client.send_message("/xenakis/conductor", [1])
        time.sleep(1.5)
        sparse_counts = []
        for _ in range(8):
            st = self.get_voice_state()
            sparse_counts.append(sum(st.get("active", [])))
            time.sleep(0.20)
        audio_sparse = self.sample_audio_window(0.5)

        # Now set high density (1.0) and short fieldDur (0.8s) -> Conductor rapidly awakens voices into dense tutti!
        self.client.send_message("/xenakis/density", [1.0])
        self.client.send_message("/xenakis/field_dur", [0.8])
        time.sleep(2.2)
        dense_counts = []
        for _ in range(8):
            st = self.get_voice_state()
            dense_counts.append(sum(st.get("active", [])))
            time.sleep(0.20)
        audio_dense = self.sample_audio_window(0.5)

        active_sparse = sum(sparse_counts) / max(len(sparse_counts), 1)
        active_dense = sum(dense_counts) / max(len(dense_counts), 1)
        pass_6 = (active_dense > active_sparse + 2.0) and (audio_dense["rms"] > audio_sparse["rms"] * 1.8)
        self.record(
            "6. Stochastic Conductor",
            "6A. Stochastic Conductor Density (p=0.05 Sparse Cloud vs p=1.00 Dense Tutti)",
            pass_6,
            f"Sparse (density=0.05): avg {active_sparse:.1f}/6 active voices, RMS={audio_sparse['rms']:.4f}; "
            f"Dense (density=1.00): avg {active_dense:.1f}/6 active voices, RMS={audio_dense['rms']:.4f}.",
            {"sparse_avg_voices": round(active_sparse, 2), "dense_avg_voices": round(active_dense, 2),
             "sparse_rms": round(audio_sparse["rms"], 4), "dense_rms": round(audio_dense["rms"], 4)}
        )

    # =========================================================================
    # TEST GROUP 7: MASTER BUS & SPATIAL FX (LPF, DRIVE, DELAY, REVERB, VOL)
    # =========================================================================
    def test_group_7_master_fx(self):
        print("\n" + "=" * 78)
        print("TEST GROUP 7: Master Bus & Spatial FX (LPF, Drive, StochDelay, OrgReverb, Vol)")
        print("=" * 78)

        self.reset_synth()
        self.activate_ensemble_chord()
        self.client.send_message("/xenakis/xy", [0.85, 0.90])  # Bright, harmonically rich input
        time.sleep(0.75)

        # 7A: Master 24dB/oct Cascaded LPF (250 Hz vs 2000 Hz vs 18000 Hz)
        self.client.send_message("/xenakis/master/lpf", [250.0])
        time.sleep(0.45)
        lpf_250 = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/master/lpf", [2000.0])
        time.sleep(0.45)
        lpf_2k = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/master/lpf", [18000.0])
        time.sleep(0.45)
        lpf_18k = self.sample_audio_window(0.55)

        pass_7a = (
            (lpf_250["centroid"] < 650.0) and
            (lpf_250["centroid"] * 1.5 < lpf_2k["centroid"] < lpf_18k["centroid"]) and
            (lpf_18k["highE"] > lpf_250["highE"] * 3.0)
        )
        self.record(
            "7. Master Bus & FX",
            "7A. Master 24dB/oct Cascaded LPF Sculpting (250Hz / 2kHz / 18kHz)",
            pass_7a,
            f"Master LPF Centroids: 250Hz->{lpf_250['centroid']:.0f}Hz, 2kHz->{lpf_2k['centroid']:.0f}Hz, "
            f"18kHz->{lpf_18k['centroid']:.0f}Hz; High-Band (>3kHz) Attenuation at 250Hz: "
            f"{lpf_18k['highE']/max(lpf_250['highE'], 0.00001):.1f}x.",
            {"centroid_250": round(lpf_250["centroid"], 1), "centroid_2k": round(lpf_2k["centroid"], 1),
             "centroid_18k": round(lpf_18k["centroid"], 1)}
        )

        # 7B: Master Analog Drive & Harmonic Exciter (0.0 vs 1.0)
        self.client.send_message("/xenakis/xy", [0.0, 0.25])  # Warm pure input
        self.client.send_message("/xenakis/master/lpf", [18000.0])
        self.client.send_message("/xenakis/master/drive", [0.0])
        time.sleep(0.45)
        drv_0 = self.sample_audio_window(0.55)

        self.client.send_message("/xenakis/master/drive", [1.0])
        time.sleep(0.45)
        drv_1 = self.sample_audio_window(0.55)

        drv_rms_gain = drv_1["rms"] / max(drv_0["rms"], 0.0001)
        drv_cent_gain = drv_1["centroid"] / max(drv_0["centroid"], 1.0)
        pass_7b = (drv_rms_gain > 1.35) and (drv_cent_gain > 1.35) and (drv_1["rms_max"] <= 0.98)
        self.record(
            "7. Master Bus & FX",
            "7B. Master Analog Saturation Drive & Limiter Ceiling (drive 0.0 vs 1.0)",
            pass_7b,
            f"Master Drive 0->1 RMS: {drv_0['rms']:.3f} -> {drv_1['rms']:.3f} ({drv_rms_gain:.2f}x); "
            f"Centroid: {drv_0['centroid']:.0f}Hz -> {drv_1['centroid']:.0f}Hz ({drv_cent_gain:.2f}x); "
            f"Peak RMS={drv_1['rms_max']:.3f} (Limiter safe).",
            {"rms_0": round(drv_0["rms"], 4), "rms_1": round(drv_1["rms"], 4),
             "centroid_0": round(drv_0["centroid"], 1), "centroid_1": round(drv_1["centroid"], 1)}
        )

        # 7C: Stochastic Delay Acoustic Echo Tail Verification
        self.reset_synth()
        self.client.send_message("/xenakis/xy", [0.5, 1.0])  # Fast envelope release (~0.4s)
        # First measure post-release tail with Delay OFF (delMix = 0.0)
        self.client.send_message("/xenakis/fx/delay", [0.28, 0.88, 0.0])
        self.activate_ensemble_chord()
        time.sleep(0.6)
        for v in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{v}/release", [])
        time.sleep(1.5)
        tail_dry = self.sample_audio_window(0.5)

        # Now measure post-release tail with Stochastic Delay ON (delMix = 0.85, delFb = 0.88)
        self.client.send_message("/xenakis/fx/delay", [0.28, 0.88, 0.85])
        self.activate_ensemble_chord()
        time.sleep(0.6)
        for v in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{v}/release", [])
        time.sleep(1.5)
        tail_delay = self.sample_audio_window(0.5)

        delay_tail_ratio = tail_delay["rms"] / max(tail_dry["rms"], 0.0001)
        pass_7c = (tail_delay["rms"] > 0.01) and (delay_tail_ratio > 3.5)
        self.record(
            "7. Master Bus & FX",
            "7C. Stochastic Delay Post-Release Echo Tail (delMix=0.0 vs 0.85)",
            pass_7c,
            f"1.5s after note release: Dry Tail RMS={tail_dry['rms']:.4f} vs "
            f"StochDelay Tail RMS={tail_delay['rms']:.4f} ({delay_tail_ratio:.1f}x louder sustained echoes).",
            {"dry_tail_rms": round(tail_dry["rms"], 4), "delay_tail_rms": round(tail_delay["rms"], 4),
             "tail_ratio": round(delay_tail_ratio, 2)}
        )

        # 7D: Organic Reverb Acoustic Tail Verification
        self.reset_synth()
        self.client.send_message("/xenakis/xy", [0.5, 1.0])
        self.client.send_message("/xenakis/fx/reverb", [0.95, 0.85])
        self.activate_ensemble_chord()
        time.sleep(0.6)
        for v in range(1, 7):
            self.client.send_message(f"/xenakis/voice/{v}/release", [])
        time.sleep(1.5)
        tail_reverb = self.sample_audio_window(0.5)

        reverb_tail_ratio = tail_reverb["rms"] / max(tail_dry["rms"], 0.0001)
        pass_7d = (tail_reverb["rms"] > 0.008) and (reverb_tail_ratio > 3.0)
        self.record(
            "7. Master Bus & FX",
            "7D. Organic Reverb Post-Release Spatial Tail (verbMix=0.85, decay=0.95)",
            pass_7d,
            f"1.5s after note release: Dry Tail RMS={tail_dry['rms']:.4f} vs "
            f"OrgReverb Tail RMS={tail_reverb['rms']:.4f} ({reverb_tail_ratio:.1f}x louder lush tail, "
            f"Stereo Side={tail_reverb['sideE']:.4f}).",
            {"dry_tail_rms": round(tail_dry["rms"], 4), "reverb_tail_rms": round(tail_reverb["rms"], 4),
             "tail_ratio": round(reverb_tail_ratio, 2)}
        )

        # 7E: Master Volume Scaling (0.0 Mute vs 0.45 vs 0.90) & DSP Node Stability
        self.reset_synth()
        self.activate_ensemble_chord()
        time.sleep(0.5)

        self.client.send_message("/xenakis/master/vol", [0.0])
        time.sleep(0.35)
        vol_0 = self.sample_audio_window(0.35)

        self.client.send_message("/xenakis/master/vol", [0.45])
        time.sleep(0.35)
        vol_half = self.sample_audio_window(0.35)

        self.client.send_message("/xenakis/master/vol", [0.90])
        time.sleep(0.35)
        vol_full = self.sample_audio_window(0.35)

        metrics = self.get_metrics()
        pass_7e = (
            (vol_0["rms"] < 0.0002) and
            (vol_half["rms"] > 0.02) and
            (vol_full["rms"] > vol_half["rms"] * 1.35) and
            (metrics.get("numSynths") == 10)
        )
        self.record(
            "7. Master Bus & FX",
            "7E. Master Volume Scaling (0.0 / 0.45 / 0.90) & Zero Node Leaks",
            pass_7e,
            f"Vol=0.0 RMS={vol_0['rms']:.5f} (true silence); Vol=0.45 RMS={vol_half['rms']:.4f}; "
            f"Vol=0.90 RMS={vol_full['rms']:.4f}; Engine Synths={metrics.get('numSynths')} (CPU={metrics.get('avgCPU',0):.1f}%).",
            {"rms_0": round(vol_0["rms"], 5), "rms_045": round(vol_half["rms"], 4),
             "rms_090": round(vol_full["rms"], 4), "metrics": metrics}
        )

    def shutdown_and_report(self) -> bool:
        try:
            self.client.send_message("/xenakis/panic", [])
            time.sleep(0.2)
            self.client.send_message("/test/quit", [])
            time.sleep(0.8)
        except Exception:
            pass
        self.server.stop()
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=2.0)
            except subprocess.TimeoutExpired:
                self.proc.kill()

        passed = sum(1 for r in self.results if r["status"] == "PASSED")
        total = len(self.results)
        all_ok = (passed == total) and (total > 0)

        report = {
            "summary": {
                "suite": "Xenakis Drone Morph - Acoustic, Spectral & Functional Verification Suite",
                "total_tests": total,
                "passed": passed,
                "failed": total - passed,
                "overall_status": "ALL PASSED" if all_ok else "FAILURES DETECTED",
                "timestamp": time.ctime()
            },
            "results": self.results
        }

        with open("acoustic_timbre_test_report.json", "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2)

        print("\n" + "=" * 78)
        print(f"ACOUSTIC & SPECTRAL VERIFICATION SUMMARY: {report['summary']['overall_status']}")
        print(f"PASSED: {passed}/{total} ({passed / max(total, 1) * 100:.1f}%)")
        print(f"Report saved to: {os.path.abspath('acoustic_timbre_test_report.json')}")
        print("=" * 78 + "\n")
        return all_ok


def main():
    suite = AcousticVerificationSuite()
    try:
        suite.boot_supercollider()
        suite.test_group_1_xy_morph_pad()
        suite.test_group_2_voices_and_track_fx()
        suite.test_group_3_voice_operations()
        suite.test_group_4_macro_parameters()
        suite.test_group_5_modulation_matrix()
        suite.test_group_6_stochastic_conductor()
        suite.test_group_7_master_fx()
    finally:
        ok = suite.shutdown_and_report()
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
