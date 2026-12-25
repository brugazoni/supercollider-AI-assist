# Technical Rider — *antologIA* (AIMC 2027 Music and Sound Art)

> **Status:** Working Draft (update affiliation, bio, final video link, and confirm stereo vs. multichannel routing before Feb 28, 2027).

---

## 1. Contributor Information
- **Name:** Bruno Gazoni
- **Affiliation:** *[Add affiliation / independent artist]*
- **Biography (≤ 150 words):** *[Add short biography, max 150 words]*

---

## 2. Performance Overview
- **Title:** *antologIA*
- **Proposed Duration:** **12 minutes** (flexible between 10 and 14 minutes to fit concert programming)
- **Instrumentation & Performers:** 1 solo performer — spoken voice (live microphone), MIDI keyboard/controller, and live-coded computer electronics (custom SuperCollider IDE with real-time speech-to-text and cloud LLM synthesis).
- **Documentation / Links:** *[Insert link to 10–13 min video recording showing performer, live IDE projection, and stereo audio]*

---

## 3. Technical Equipment Provided by the Artist
1. Performance laptop (Windows, CUDA-enabled GPU for local `RealtimeSTT` Whisper + `GTCRN` speech denoising, running custom-built SuperCollider AI-assist IDE).
2. Audio interface: **Steinberg UR44C** (USB-C, 2–4 balanced TRS line outputs, phantom-powered XLR mic preamp).
3. Compact MIDI keyboard/controller (e.g., 25–49 key USB MIDI controller with 8+ rotary knobs, or Novation Launchkey if transported).
4. USB-C hub, power supplies, and short XLR/TRS patch cables.

---

## 4. Technical Equipment Requested from the Organizers (CIRMMT Multimedia Room)
1. **Audio System:** Stereo PA system (2 × balanced XLR or TRS line inputs from artist's audio interface). *(Optional: 4-channel quadraphonic routing if available and compatible with concert changeover; stereo fallback is 100% self-contained.)*
2. **Vocal Microphone:** 1 × cardioid/supercardioid dynamic or condenser vocal microphone (e.g., Shure SM58 / Beta 58A) on a boom stand, with XLR cable to reach the artist's audio interface on stage (for low-latency live STT input). *(Note: voice can also be routed via house console direct-out or split if preferred by venue engineers, so the audience hears both the live spoken text and the synthesized output.)*
3. **Video Projection:** 1 × HDMI (or USB-C to HDMI) connection from the artist's laptop to the house projector/screen (`1920×1080`, 60 Hz) to project the live SuperCollider IDE, speech transcription, code generation, and real-time environmental/cost telemetry.
4. **Network Connectivity (Essential):** Reliable **wired Ethernet** connection (with RJ45 cable at the stage table; artist brings USB-C Ethernet adapter) or dedicated high-stability venue Wi-Fi for cloud LLM API calls (OpenRouter).
   - *Resilience Note:* The system includes zero-latency local RAG failsafe beds and local fallback capability so audio playback never stops even in the event of a transient network drop.
5. **Stage Furniture & Power:** 1 × sturdy table (approx. 120 × 60 cm) for laptop, audio interface, and MIDI controller; 1 × chair/stool (optional); 1 × AC power strip (2–3 outlets, North American 120V).

---

## 5. Stage Layout & Setup Time
- **Stage Layout:** Center or slightly off-center table facing the audience (or angled 45°), vocal mic on boom stand positioned beside the MIDI controller, projection screen clearly visible behind or above the performer.
- **Setup / Soundcheck Time:**
  - Technical rehearsal / soundcheck: ~15–20 minutes (verify wired Ethernet/API connectivity, mic gain & denoiser threshold against room PA, HDMI projection resolution, and stereo/quad levels).
  - Concert changeover: ~5 minutes (plug in power, Ethernet, HDMI, and 2× balanced audio outputs).

---

## 6. Accessibility Requirements
- *[Specify any accessibility accommodations needed, or state "None required."]*
