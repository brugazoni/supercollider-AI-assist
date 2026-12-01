"""Automated test suite for stream-of-consciousness global performance cues.

Verifies that spoken Portuguese stream-of-consciousness directives meant to affect
ALL active sounds, parameters, FX, tempo, and code in a live performance pass cleanly
through:
  1. STT sanitization & hallucination filtering (zero false drops / mangling)
  2. sc_state_parser multi-layer inventory (Ndefs + Pbindefs + Tdef + Design synth)
  3. code_validator.validate_and_fix (preserves legitimate cross-cutting mutations)
  4. Real sclang.exe compilation check (when sclang binary is present)
  5. State parser updates after global FX / strip-back / full fade-out blocks
"""

import os
import subprocess
import sys
import tempfile

import pytest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(ROOT)
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)

import code_validator as cv
import gui_backend as gb
import sc_state_parser as sp
import speech_denoiser as sd


# Realistic multi-layer performance state (Ndefs + Pbindefs + Tdef + Design synth)
BASE_SESSION_CODE = r"""
(
Ndef(\quartoPenhorado).fadeTime = 4;
Ndef(\quartoPenhorado, { |freq=73.42, cutoff=700, amp=0.08, pan=0, rq=0.35, atk=0.4, rel=5, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    sig = RLPF.ar(Saw.ar(freq), cutoff.clip(20, 18000), rq.clip(0.05, 1));
    Pan2.ar(LeakDC.ar(sig).tanh * env * amp, pan.clip(-1, 1));
}).play;
Pbindef(\quartoPenhoradoSeq, \dur, 4, \freq, Pseq([73.42, 69.3], inf), \amp, 0.08, \t_trig, 1);
Ndef(\quartoPenhorado)[1] = \set -> Pbindef(\quartoPenhoradoSeq);

Ndef(\atmosferaAlheia).fadeTime = 4;
Ndef(\atmosferaAlheia, { |freq=110, cutoff=1100, amp=0.075, pan=0, rq=0.2, atk=0.3, rel=3.2, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    sig = BPF.ar(PinkNoise.ar(0.5), cutoff.clip(20, 18000), rq.clip(0.05, 1));
    Pan2.ar(sig * env * amp, pan.clip(-1, 1));
}).play;
Pbindef(\atmosferaAlheiaSeq, \dur, 2.5, \freq, Pseq([110, 116.54], inf), \amp, 0.075, \t_trig, 1);
Ndef(\atmosferaAlheia)[1] = \set -> Pbindef(\atmosferaAlheiaSeq);

Ndef(\pulsoVidro).fadeTime = 2;
Ndef(\pulsoVidro, { |freq=440, cutoff=2400, amp=0.07, pan=0, rq=0.3, atk=0.01, rel=0.6, t_trig=1|
    var env, sig;
    env = EnvGen.kr(Env.perc(atk, rel), t_trig, doneAction: 0);
    sig = RLPF.ar(SinOsc.ar(freq) + (Pulse.ar(freq * 2, 0.3) * 0.2), cutoff.clip(20, 18000), rq.clip(0.05, 1));
    Pan2.ar(sig * env * amp, pan.clip(-1, 1));
}).play;
Pbindef(\pulsoVidroSeq, \dur, 0.5, \freq, Pseq([440, 523.25, 659.25], inf), \amp, 0.07, \t_trig, 1);
Ndef(\pulsoVidro)[1] = \set -> Pbindef(\pulsoVidroSeq);

Tdef(\respiracaoGlobal, {
    loop {
        4.wait;
    };
}).play;

~synthGroup = Group.new(s);
~fxGroup = Group.after(~synthGroup);
MIDIdef.noteOn(\designPadOn, { |vel, num| });
MIDIdef.noteOff(\designPadOff, { |vel, num| });
)
"""

# 8 stream-of-consciousness spoken global cues paired with canonical cross-cutting SC deltas
GLOBAL_CUES = [
    (
        "global_cavern_reverb",
        "A sala inteira afunda agora — tudo que está soando recua para o fundo de uma caverna úmida, abafada, com reverberação longa engolindo cada camada.",
        r"""(
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k).xset(\cutoff, 520, \rq, 0.55);
    Ndef(k)[10] = \filter -> { |in|
        var sig;
        sig = LPF.ar(in, 1600);
        FreeVerb2.ar(sig[0], sig[1], 1.0, 0.92, 0.72);
    };
    Ndef(k).set(\wet10, 0.65);
};
)""",
    ),
    (
        "global_slow_time",
        "O tempo perdeu a pressa; desacelere tudo o que está tocando agora, dobre o espaço entre os pulsos, deixe cada nota respirar em câmera lenta.",
        r"""(
TempoClock.default.tempo = 0.6;
Pbindef(\quartoPenhoradoSeq, \dur, 8, \rel, 7.5);
Pbindef(\atmosferaAlheiaSeq, \dur, 5, \rel, 5.5);
Pbindef(\pulsoVidroSeq, \dur, 1.5, \rel, 1.8);
)""",
    ),
    (
        "global_accelerate_brighten",
        "Tudo acelera de repente, o ar fica elétrico e cortante — abra os filtros de todas as camadas, encurte os ataques e faça o pulso correr mais rápido.",
        r"""(
TempoClock.default.tempo = 1.45;
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k).xset(\cutoff, 6500, \rq, 0.22, \atk, 0.008);
};
Pbindef(\quartoPenhoradoSeq, \dur, 1.5);
Pbindef(\atmosferaAlheiaSeq, \dur, 0.75);
Pbindef(\pulsoVidroSeq, \dur, 0.25);
)""",
    ),
    (
        "global_transpose_dark",
        "A gravidade puxa tudo para baixo: transponha todas as vozes uma oitava abaixo e deixe a harmonia mais sombria e densa.",
        r"""(
Pbindef(\quartoPenhoradoSeq, \freq, Pseq([36.71, 34.65], inf));
Pbindef(\atmosferaAlheiaSeq, \freq, Pseq([55.0, 58.27], inf));
Pbindef(\pulsoVidroSeq, \freq, Pseq([220.0, 261.63, 311.13], inf));
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k).xset(\cutoff, 850, \rq, 0.35);
};
)""",
    ),
    (
        "global_glitch_fracture",
        "A memória começa a falhar e ranger — aplique distorção áspera, ecos metálicos curtos e quebras rítmicas em tudo que está tocando.",
        r"""(
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k)[11] = \filter -> { |in|
        var crushed, echoed;
        crushed = (Latch.ar(in, Impulse.ar(6500)) * 3.5).tanh;
        echoed = CombC.ar(crushed, 0.4, [0.13, 0.19], 1.8);
        LeakDC.ar((crushed * 0.6) + (echoed * 0.4));
    };
    Ndef(k).set(\wet11, 0.5);
};
Pbindef(\pulsoVidroSeq, \dur, Pwrand([0.125, 0.25, 0.75], [0.5, 0.3, 0.2], inf));
)""",
    ),
    (
        "global_stereo_orbit",
        "Nada fica parado no centro: espalhe todas as camadas pelo estéreo, fazendo cada som atravessar a sala devagar de um lado para o outro.",
        r"""(
Ndef(\quartoPenhorado)[12] = \filter -> { |in|
    Balance2.ar(in[0], in[1], SinOsc.kr(0.11).range(-0.85, 0.85));
};
Ndef(\atmosferaAlheia)[12] = \filter -> { |in|
    Balance2.ar(in[0], in[1], SinOsc.kr(0.17, 1.5).range(-0.9, 0.9));
};
Ndef(\pulsoVidro)[12] = \filter -> { |in|
    Balance2.ar(in[0], in[1], SinOsc.kr(0.23, 3.0).range(-0.95, 0.95));
};
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k).set(\wet12, 1.0);
};
)""",
    ),
    (
        "global_strip_to_whisper",
        "Silencie o excesso, limpe os efeitos de todas as camadas e abaixe tudo até virar um sussurro distante, quase imóvel.",
        r"""(
[\quartoPenhorado, \atmosferaAlheia, \pulsoVidro].do { |k|
    Ndef(k)[10] = nil;
    Ndef(k)[11] = nil;
    Ndef(k)[12] = nil;
    Ndef(k).xset(\amp, 0.025, \cutoff, 900);
};
Pbindef(\quartoPenhoradoSeq, \amp, 0.025);
Pbindef(\atmosferaAlheiaSeq, \amp, 0.025);
Pbindef(\pulsoVidroSeq, \amp, 0.02);
)""",
    ),
    (
        "global_full_conclusion",
        "Chegamos ao fim — pare todas as sequências agora e faça todas as camadas e instrumentos desaparecerem devagar, em um longo fade-out até o silêncio completo.",
        r"""(
Pbindef(\quartoPenhoradoSeq).stop;
Pbindef(\atmosferaAlheiaSeq).stop;
Pbindef(\pulsoVidroSeq).stop;
Tdef(\respiracaoGlobal).stop;
Tdef(\respiracaoGlobal).clear;
Ndef(\quartoPenhorado).clear(6);
Ndef(\atmosferaAlheia).clear(6);
Ndef(\pulsoVidro).clear(6);
MIDIdef(\designPadOn).free;
MIDIdef(\designPadOff).free;
if(~synthGroup.notNil) { ~synthGroup.set(\gate, 0) };
fork {
    6.wait;
    if(~synthGroup.notNil) { ~synthGroup.free };
    if(~fxGroup.notNil) { ~fxGroup.free };
};
)""",
    ),
]


def _find_sclang():
    candidates = [
        os.path.join(REPO_ROOT, "build", "Install", "SuperCollider", "sclang.exe"),
        os.path.join(REPO_ROOT, "build", "lang", "Release", "sclang.exe"),
    ]
    for path in candidates:
        if os.path.isfile(path):
            return path
    return None


@pytest.mark.parametrize("cue_id,spoken_pt,_sc_code", GLOBAL_CUES)
def test_spoken_global_cues_survive_stt_sanitization_and_hallucination_filter(cue_id, spoken_pt, _sc_code):
    """Every stream-of-consciousness global cue must pass STT sanitization intact."""
    assert not sd.is_whisper_hallucination(spoken_pt), f"{cue_id} wrongly flagged as hallucination"
    sanitized = gb._sanitize_stt_text(spoken_pt)
    assert sanitized == spoken_pt, f"{cue_id} mangled by STT sanitizer: {sanitized!r}"


def test_state_parser_inventories_all_active_layers_for_global_cues():
    """State parser must expose all Ndefs, Pbindefs, Tdef, and Design resources to the LLM."""
    state = sp.apply_code_to_patch_state(sp._empty_patch_state(), BASE_SESSION_CODE)
    assert set(state["ndefs"].keys()) >= {"quartoPenhorado", "atmosferaAlheia", "pulsoVidro"}
    assert set(state["pbindefs"].keys()) >= {"quartoPenhoradoSeq", "atmosferaAlheiaSeq", "pulsoVidroSeq"}
    assert "respiracaoGlobal" in state["tdefs"]
    assert state["design"]["active"] is True
    assert "designPadOn" in state["design"]["mididefs"]

    formatted = sp.format_state_for_llm(state)
    for sym in ("\\quartoPenhorado", "\\atmosferaAlheia", "\\pulsoVidro", "\\respiracaoGlobal"):
        assert sym in formatted, f"{sym} missing from formatted composition state"


@pytest.mark.parametrize("cue_id,_spoken_pt,sc_code", GLOBAL_CUES)
def test_global_cue_code_passes_validator_without_destructive_rewrites(cue_id, _spoken_pt, sc_code):
    """code_validator.validate_and_fix must keep every cross-cutting block valid and intact."""
    fixed, fixes = cv.validate_and_fix(sc_code)
    assert fixed.strip().startswith("(") and fixed.strip().endswith(")")
    assert cv._check_balanced_brackets(fixed), f"{cue_id} unbalanced brackets after validate_and_fix"
    if cue_id == "global_slow_time":
        assert "TempoClock.default.tempo" in fixed
    elif cue_id == "global_cavern_reverb":
        assert "FreeVerb2.ar" in fixed
    elif cue_id == "global_glitch_fracture":
        assert "Latch.ar" in fixed and "CombC.ar" in fixed
    elif cue_id == "global_full_conclusion":
        assert "Ndef(\\quartoPenhorado).clear(6)" in fixed
        assert "MIDIdef(\\designPadOn).free" in fixed


def test_state_parser_tracks_global_fx_and_full_conclusion_lifecycle():
    """Applying global .do FX, strip-back slot clears, and full conclusion updates state accurately."""
    cues_by_id = {c[0]: c[2] for c in GLOBAL_CUES}
    base_state = sp.apply_code_to_patch_state(sp._empty_patch_state(), BASE_SESSION_CODE)

    # Apply cavern reverb via symbol-array `.do` loop -> slot 10 + wet10 must be tracked on all 3 Ndefs
    state_cavern = sp.apply_code_to_patch_state(base_state, cues_by_id["global_cavern_reverb"])
    for name in ("quartoPenhorado", "atmosferaAlheia", "pulsoVidro"):
        assert "10" in state_cavern["ndefs"][name]["slots"], f"slot 10 missing on {name} after .do loop"
        assert state_cavern["ndefs"][name]["params"].get("wet10") == "0.65"

    # Apply strip-back via `.do` loop -> slot 10 must be cleared on all 3 Ndefs
    state_stripped = sp.apply_code_to_patch_state(state_cavern, cues_by_id["global_strip_to_whisper"])
    for name in ("quartoPenhorado", "atmosferaAlheia", "pulsoVidro"):
        assert "10" not in state_stripped["ndefs"][name]["slots"], f"slot 10 not cleared on {name}"

    # Apply stereo orbit FX (explicit Ndef filter slots)
    state_fx = sp.apply_code_to_patch_state(state_stripped, cues_by_id["global_stereo_orbit"])
    for name in ("quartoPenhorado", "atmosferaAlheia", "pulsoVidro"):
        assert "12" in state_fx["ndefs"][name]["slots"]

    # Apply full conclusion
    state_end = sp.apply_code_to_patch_state(state_fx, cues_by_id["global_full_conclusion"])
    for name in ("quartoPenhorado", "atmosferaAlheia", "pulsoVidro"):
        assert name not in state_end["ndefs"], f"{name} should be cleared after full conclusion"
    for seq in ("quartoPenhoradoSeq", "atmosferaAlheiaSeq", "pulsoVidroSeq"):
        assert not state_end["pbindefs"].get(seq, {}).get("playing", False)


def test_all_global_cue_blocks_compile_in_sclang():
    """Compile-check every validated global cue block with real sclang.exe."""
    sclang = _find_sclang()
    if not sclang:
        pytest.skip("sclang.exe not built in this workspace")

    with tempfile.TemporaryDirectory() as tmpdir:
        check_lines = ["var ok = true;"]
        for cue_id, _spoken, sc_code in GLOBAL_CUES:
            fixed, _ = cv.validate_and_fix(sc_code)
            p = os.path.join(tmpdir, f"{cue_id}.scd").replace("\\", "/")
            with open(p, "w", encoding="utf-8") as f:
                f.write(fixed)
            check_lines.append(
                f'if(File.readAllString("{p}").compile.isNil) {{ ("FAIL:" ++ "{cue_id}").postln; ok = false; }} {{ ("OK:" ++ "{cue_id}").postln; }};'
            )
        check_lines.append('if(ok) { "ALL_COMPILED_OK".postln; 0.exit; } { 1.exit; };')
        runner = os.path.join(tmpdir, "runner.scd")
        with open(runner, "w", encoding="utf-8") as f:
            f.write("(\n" + "\n".join(check_lines) + "\n)\n")

        proc = subprocess.run(
            [sclang, "-i", "scval", runner],
            capture_output=True,
            text=True,
            timeout=30,
        )
        assert proc.returncode == 0, f"sclang compile failed:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        assert "ALL_COMPILED_OK" in proc.stdout
