import copy
import json
import re


DESIGN_PRE_CLEANUP_MARKER = "// [Pre-Design Cleanup: freeing previous Design synthesizer resources]"
LEGACY_DESIGN_PRE_CLEANUP_MARKER = "// --- Pre-Design Synthesizer Cleanup ---"


def _empty_patch_state() -> dict:
    return {
        "version": 2,
        "ndefs": {},
        "pbindefs": {},
        "synthdefs": {},
        "tdefs": {},
        "design": {
            "active": False,
            "gui_vars": [],
            "groups": [],
            "mididefs": [],
            "cc_keys": [],
            "synthdefs": [],
            "buses": [],
        },
        "buses": [],
        "timbre_ledger": {
            "paradigms": [],
            "ugens": {},
        },
    }


_PARADIGM_SIGNATURES: dict[str, tuple[str, ...]] = {
    "stochastic_gendyn": ("Gendy1", "Gendy2", "Gendy3", "Gendy4", "Gendy5"),
    "chaos_nonlinear": ("LorenzL", "HenonL", "LatoocarfianL", "FBSineL", "Crackle", "Logistic", "StandardL", "CuspL", "QuadL"),
    "ecosystemic_feedback": ("LocalIn", "LocalOut", "InFeedback", "ZeroCrossing", "Amplitude", "Slope"),
    "spectral_fft": ("FFT", "IFFT", "PV_BinScramble", "PV_MagFreeze", "PV_ConformalMap", "PV_MagSmear", "PV_RandComb", "PV_Diffuser"),
    "microsound_granular": ("GrainSin", "GrainFM", "GrainBuf", "GrainIn", "TGrains", "Warp1", "Formant", "Blip"),
    "demand_microseq": ("Demand", "Duty", "TDuty", "Dseq", "Dbrown", "Dwrand", "Dgeom", "Dswitch1"),
    "physical_modal": ("Spring", "Ball", "TBall", "Pluck", "DynKlank", "Klank", "Ringz", "Resonz"),
    "waveshaping_fm": ("SinOscFB", "PMOsc", "Fold", "Wrap", "MantissaMask", "FreqShift", "Shaper", "Hasher"),
    "subtractive_basic": ("SinOsc", "Saw", "Pulse", "LFTri", "RLPF", "LPF", "BPF", "WhiteNoise", "PinkNoise"),
}

_TRACKED_TIMBRE_UGENS = {
    u for ugens in _PARADIGM_SIGNATURES.values() for u in ugens
} | {"FreeVerb2", "Pseq", "Pwhite"}


def classify_code_paradigms(code: str) -> tuple[list[str], dict[str, int]]:
    """Detect active synthesis/sequencing paradigms and count tracked UGens in a SC code block."""
    if not code:
        return [], {}
    clean = _strip_comments_and_strings(code)
    tokens = re.findall(r"\b([A-Z][A-Za-z0-9_]+)\b", clean)
    counts: dict[str, int] = {}
    for tok in tokens:
        if tok in _TRACKED_TIMBRE_UGENS:
            counts[tok] = counts.get(tok, 0) + 1
    found_set = set(counts.keys())
    paradigms = [
        pname for pname, sigs in _PARADIGM_SIGNATURES.items()
        if any(s in found_set for s in sigs)
    ]
    # Only tag subtractive_basic if no richer avant-garde paradigm is present or SinOsc/RLPF dominates
    if "subtractive_basic" in paradigms and len(paradigms) > 1:
        if counts.get("SinOsc", 0) + counts.get("RLPF", 0) < 3:
            paradigms.remove("subtractive_basic")
    return paradigms, counts


def _strip_pre_design_cleanup_section(code: str) -> tuple[str, bool]:
    """
    If `code` contains an injected Pre-Design Synthesizer Cleanup block, strip that
    cleanup block from `code` so its teardown references (~synthGroup = nil, bus freeing,
    Ndef(\\subtractiveDesign).clear) are not misparsed as new definitions, and return
    (remaining_code, True). Otherwise return (code, False).
    """
    if DESIGN_PRE_CLEANUP_MARKER not in code:
        return code, False

    marker_idx = code.find(DESIGN_PRE_CLEANUP_MARKER)
    prefix = code[:marker_idx]
    rest = code[marker_idx:]

    # The pre-design cleanup block ends right after the subtractiveDesign clear block
    # or after `~synthGroup = nil; ~fxGroup = nil; ~masterGroup = nil;`
    end_patterns = [
        r'Ndef\(\\subtractiveDesign\)\.clear\([^)]*\);\s*\};',
        r'~synthGroup\s*=\s*nil;\s*~fxGroup\s*=\s*nil;\s*~masterGroup\s*=\s*nil;',
    ]
    cut_end = -1
    for pat in end_patterns:
        m = re.search(pat, rest)
        if m and m.end() > cut_end:
            cut_end = m.end()

    if cut_end != -1:
        return prefix + "\n" + rest[cut_end:], True
    return code, True


def _strip_comments_and_strings(code: str) -> str:
    """Strip SuperCollider comments while preserving code structure."""
    clean = re.sub(r'//.*', '', code)
    clean = re.sub(r'/\*.*?\*/', '', clean, flags=re.DOTALL)
    return clean


def _find_matching_brace(text: str, open_pos: int) -> int:
    """Return index of matching '}' for '{' at open_pos, or -1."""
    if open_pos < 0 or open_pos >= len(text) or text[open_pos] != '{':
        return -1
    depth = 0
    in_line = False
    in_block = False
    in_str = False
    str_ch = ''
    i = open_pos
    n = len(text)
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ''
        if in_line:
            if c == '\n':
                in_line = False
            i += 1
            continue
        if in_block:
            if c == '*' and nxt == '/':
                in_block = False
                i += 2
                continue
            i += 1
            continue
        if in_str:
            if c == '\\' and i + 1 < n:
                i += 2
                continue
            if c == str_ch:
                in_str = False
            i += 1
            continue
        if c == '/' and nxt == '/':
            in_line = True
            i += 2
            continue
        if c == '/' and nxt == '*':
            in_block = True
            i += 2
            continue
        if c in ('"', "'"):
            in_str = True
            str_ch = c
            i += 1
            continue
        if c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def _extract_func_args(body: str) -> list[str]:
    """Extract |a=1, b=2| or arg a=1, b=2; parameter declarations from the top of a SC closure."""
    stripped = body.lstrip()
    if stripped.startswith('|'):
        end_pipe = stripped.find('|', 1)
        if end_pipe != -1:
            raw_args = stripped[1:end_pipe]
            return [a.strip() for a in raw_args.split(',') if a.strip()]
    m_arg = re.match(r'\s*arg\s+([^;]+);', stripped, re.DOTALL)
    if m_arg:
        return [a.strip() for a in m_arg.group(1).split(',') if a.strip()]
    return []


def _extract_paren_body(text: str, open_paren_pos: int) -> str:
    """Extract content inside balanced (...) starting at open_paren_pos."""
    if open_paren_pos < 0 or open_paren_pos >= len(text) or text[open_paren_pos] != '(':
        return ""
    depth = 0
    in_str = False
    str_ch = ''
    i = open_paren_pos
    n = len(text)
    while i < n:
        c = text[i]
        if in_str:
            if c == '\\':
                i += 2
                continue
            if c == str_ch:
                in_str = False
            i += 1
            continue
        if c in ('"', "'"):
            in_str = True
            str_ch = c
            i += 1
            continue
        if c == '(':
            depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                return text[open_paren_pos + 1:i]
        i += 1
    return ""


def _normalize_loaded_state(loaded: dict) -> dict:
    state = _empty_patch_state()
    for k in state:
        if k in loaded and isinstance(loaded[k], type(state[k])):
            state[k] = copy.deepcopy(loaded[k])
    if isinstance(loaded.get("design"), dict):
        for dk, dv in _empty_patch_state()["design"].items():
            if dk not in state["design"]:
                state["design"][dk] = copy.deepcopy(dv)
    return state


def clear_design_from_patch_state(state: dict) -> dict:
    """
    Remove all Design synthesizer resources (MIDIdefs, groups, GUI windows, ~ccVals,
    Design-owned SynthDefs, Design-owned buses, and subtractiveDesign fallback)
    from a patch state dict while preserving Append/Generate/Compose Ndefs & Pbindefs.
    """
    design = state.get("design", {})
    for sdef in list(design.get("synthdefs", [])):
        state.get("synthdefs", {}).pop(sdef, None)
    for bvar in list(design.get("buses", [])):
        if bvar != "~synthBus" and bvar in state.get("buses", []):
            state["buses"].remove(bvar)

    # Also remove well-known Design audio buses if present
    for known_bus in ("~celestialBus", "~ancientBus", "~masterBus", "~fxBus", "~reverbBus", "~delayBus", "~modBus", "~auxBus", "~cavernaBus"):
        if known_bus in state.get("buses", []):
            state["buses"].remove(known_bus)

    state.get("ndefs", {}).pop("subtractiveDesign", None)
    state.get("pbindefs", {}).pop("subtractiveDesignSeq", None)
    state["design"] = _empty_patch_state()["design"]
    return state


def parse_state_to_dict(previous_state: str | dict) -> dict:
    """Parse previous state (dict, embedded Patch JSON, raw JSON, compact LLM format, or legacy text) into a canonical dict."""
    if isinstance(previous_state, dict):
        return _normalize_loaded_state(previous_state)

    state = _empty_patch_state()
    if not previous_state or not isinstance(previous_state, str) or previous_state.strip() in ("", "(Empty)"):
        return state

    # 1. Fast path: embedded Patch JSON block
    m_json = re.search(r'(?m)^Patch JSON:\s*\n(\{.*\})\s*$', previous_state)
    if m_json:
        try:
            loaded = json.loads(m_json.group(1))
            if isinstance(loaded, dict):
                return _normalize_loaded_state(loaded)
        except Exception:
            pass

    # 2. Pure JSON string
    stripped = previous_state.strip()
    if stripped.startswith('{') and stripped.endswith('}'):
        try:
            loaded = json.loads(stripped)
            if isinstance(loaded, dict):
                return _normalize_loaded_state(loaded)
        except Exception:
            pass

    # 3. Bullet-list / Compact text format parser (backward compatibility)
    current_ndef = None
    current_section = None
    for raw_line in previous_state.split('\n'):
        line = raw_line.strip()
        if not line:
            continue

        # Single-line compact sections: e.g. "Active Tdefs: \masterScore" or "Shared Buses: ~synthBus"
        if line.startswith("Active Tdefs:"):
            current_section = "tdefs"
            current_ndef = None
            rest = line[len("Active Tdefs:"):].strip()
            for tm in re.finditer(r'\\(\w+)', rest):
                state["tdefs"].setdefault(tm.group(1), {"playing": True})
            continue
        elif line.startswith("Shared Buses:"):
            current_section = "buses"
            current_ndef = None
            rest = line[len("Shared Buses:"):].strip()
            for bm in re.finditer(r'(~[a-zA-Z_]\w*)', rest):
                bname = bm.group(1)
                if bname not in state["buses"]:
                    state["buses"].append(bname)
            continue
        elif line.startswith("Active Design Synth:"):
            current_section = "design"
            current_ndef = None
            state["design"]["active"] = True
            rest = line[len("Active Design Synth:"):].strip()
            if rest:
                m_md = re.search(r'mididefs=\[([^\]]*)\]', rest)
                if m_md:
                    for md in re.findall(r'\\(\w+)', m_md.group(1)):
                        if md not in state["design"]["mididefs"]:
                            state["design"]["mididefs"].append(md)
                m_gr = re.search(r'groups=\[(.*?)\](?:;|$)', rest)
                if m_gr:
                    for gr in re.findall(r'(~[a-zA-Z_]\w*(?:\[\\\w+\])?)', m_gr.group(1)):
                        if gr not in state["design"]["groups"]:
                            state["design"]["groups"].append(gr)
                m_wn = re.search(r'windows=\[(.*?)\](?:;|$)', rest)
                if m_wn:
                    for wn in re.findall(r'(~[a-zA-Z_]\w*(?:\[\\\w+\])?)', m_wn.group(1)):
                        if wn not in state["design"]["gui_vars"]:
                            state["design"]["gui_vars"].append(wn)
            continue
        elif line.startswith("Active Ndefs"):
            current_section = "ndefs"
            current_ndef = None
            continue
        elif line.startswith("Active Pbindefs"):
            current_section = "pbindefs"
            current_ndef = None
            continue
        elif line.startswith("Loaded SynthDefs"):
            current_section = "synthdefs"
            current_ndef = None
            continue

        m_item = re.match(r'-\s*\\(\w+)(?:\s*\((.*)\))?$', line)
        if m_item:
            name = m_item.group(1)
            meta_str = m_item.group(2) or ""
            if current_section == "ndefs":
                current_ndef = name
                entry = state["ndefs"].setdefault(name, {
                    "args": [],
                    "playing": True,
                    "bound_pbindef": None,
                    "slots": {},
                    "params": {},
                })
                if meta_str:
                    m_args = re.search(r'args:\s*([^;]+)', meta_str)
                    if m_args:
                        entry["args"] = [a.strip() for a in m_args.group(1).split(',') if a.strip()]
                    m_seq = re.search(r'seq:\s*\\(\w+)', meta_str)
                    if m_seq:
                        entry["bound_pbindef"] = m_seq.group(1)
                    m_slots = re.search(r'slots:\s*\[([^\]]+)\]', meta_str)
                    if m_slots:
                        for sm in re.finditer(r'(\d+):([^,;]+)', m_slots.group(1)):
                            entry["slots"][sm.group(1)] = sm.group(2).strip()
                    m_set = re.search(r'set:\s*([^;]+)', meta_str)
                    if m_set:
                        for pm in re.finditer(r'\\?(\w+)=([^,\s;]+)', m_set.group(1)):
                            entry["params"][pm.group(1)] = pm.group(2).strip()
            elif current_section == "pbindefs":
                entry = state["pbindefs"].setdefault(name, {"keys": [], "out_bus": None, "playing": True})
                if meta_str:
                    m_keys = re.search(r'keys:\s*([^;]+)', meta_str)
                    if m_keys:
                        entry["keys"] = [k.strip().lstrip('\\') for k in m_keys.group(1).split(',') if k.strip()]
                    m_out = re.search(r'out:\s*(~[a-zA-Z_]\w*|0)', meta_str)
                    if m_out:
                        entry["out_bus"] = m_out.group(1)
            elif current_section == "synthdefs":
                entry = state["synthdefs"].setdefault(name, {"args": []})
                if meta_str:
                    m_args = re.search(r'args:\s*([^;]+)', meta_str)
                    if m_args:
                        entry["args"] = [a.strip() for a in m_args.group(1).split(',') if a.strip()]
            elif current_section == "tdefs":
                state["tdefs"].setdefault(name, {"playing": True})
            continue

        if current_section == "buses" and line.startswith("- ~"):
            bname = line[2:].strip()
            if bname not in state["buses"]:
                state["buses"].append(bname)
            continue

        if current_section == "design":
            if line.startswith("- MIDIdefs:"):
                for md in re.findall(r'\\(\w+)', line):
                    if md not in state["design"]["mididefs"]:
                        state["design"]["mididefs"].append(md)
            elif line.startswith("- Groups:"):
                for gr in re.findall(r'(~[a-zA-Z_]\w*(?:\[\\\w+\])?)', line):
                    if gr not in state["design"]["groups"]:
                        state["design"]["groups"].append(gr)
            elif line.startswith("- Windows:"):
                for wn in re.findall(r'(~[a-zA-Z_]\w*(?:\[\\\w+\])?)', line):
                    if wn not in state["design"]["gui_vars"]:
                        state["design"]["gui_vars"].append(wn)
            elif line.startswith("- CC/Bus params:"):
                raw_params = line.split(":", 1)[1]
                state["design"]["cc_keys"] = [p.strip() for p in raw_params.split(",") if p.strip()]
            continue

        if current_ndef and line.startswith('- Slot'):
            m_slot = re.search(r'Slot\s+(\d+):\s*(.*)', line)
            if m_slot:
                state["ndefs"][current_ndef]["slots"][m_slot.group(1)] = m_slot.group(2).strip()
                continue

        if current_ndef and (line.startswith('- wet') or line.startswith('- \\')):
            m_param = re.search(r'-?\s*\\?([a-zA-Z_]\w*):\s*(.*)', line)
            if m_param:
                state["ndefs"][current_ndef]["params"][m_param.group(1)] = m_param.group(2).strip()

    return state


def _expand_symbol_array_do_loops(clean_code: str) -> str:
    """Expand cross-cutting symbol-array `.do` loops so downstream Ndef/Pbindef/Tdef parsers
    track filter slots, slot clears, `.xset`/`.set`, `.stop`, and `.clear` applied across
    multiple active layers, e.g.:
        [\\layerA, \\layerB].do({ |k| Ndef(k)[10] = \\filter -> { ... }; Ndef(k).set(\\wet10, 0.6); });
    """
    if ".do" not in clean_code:
        return clean_code

    pattern = re.compile(
        r'#?\[((?:\s*\\\w+\s*,?)+)\]\s*\.do\s*\(?\s*\{'
    )
    expansions: list[str] = []
    for m in pattern.finditer(clean_code):
        syms = re.findall(r'\\(\w+)', m.group(1))
        if not syms:
            continue
        brace_pos = m.end() - 1
        close_brace = _find_matching_brace(clean_code, brace_pos)
        if close_brace == -1:
            continue
        body = clean_code[brace_pos + 1:close_brace]
        arg_m = re.match(r'\s*(?:\|\s*([a-zA-Z_]\w*)(?:\s*,\s*[a-zA-Z_]\w*)*\s*\||arg\s+([a-zA-Z_]\w*)\s*(?:,\s*[a-zA-Z_]\w*)*\s*;)', body)
        if not arg_m:
            continue
        var_name = arg_m.group(1) or arg_m.group(2)
        loop_body = body[arg_m.end():]
        var_ref = re.compile(rf'\b(Ndef|Pbindef|Pdef|Tdef)\(\s*{re.escape(var_name)}\s*\)')
        if not var_ref.search(loop_body):
            continue
        for sym in syms:
            expansions.append(var_ref.sub(rf'\1(\\{sym})', loop_body))

    if not expansions:
        return clean_code
    return clean_code + "\n" + "\n".join(expansions)


def apply_code_to_patch_state(state: dict, new_code: str) -> dict:
    """Update a canonical patch state dict deterministically from newly generated SC code."""
    if not new_code or not new_code.strip():
        return state

    # 0. Handle explicit Pre-Design Synthesizer Cleanup block first
    code_after_pre_cleanup, had_pre_design_cleanup = _strip_pre_design_cleanup_section(new_code)
    if had_pre_design_cleanup:
        clear_design_from_patch_state(state)

    clean_code = _expand_symbol_array_do_loops(_strip_comments_and_strings(code_after_pre_cleanup))

    # Track global wipes and their positions so additions after them still take effect
    global_ndef_clears = [m.end() for m in re.finditer(r'\bNdef\.(?:clear|all\.do)\b', clean_code)]
    global_pbind_clears = [m.end() for m in re.finditer(r'\bP(?:bindef|def)\.(?:removeAll|clear)\b', clean_code)]
    global_tdef_clears = [m.end() for m in re.finditer(r'\bTdef\.(?:removeAll|clear)\b', clean_code)]
    global_midi_clears = [m.end() for m in re.finditer(r'\bMIDIdef\.freeAll\b', clean_code)]

    last_global_ndef_clear = max(global_ndef_clears) if global_ndef_clears else -1
    last_global_pbind_clear = max(global_pbind_clears) if global_pbind_clears else -1
    last_global_tdef_clear = max(global_tdef_clears) if global_tdef_clears else -1
    last_global_midi_clear = max(global_midi_clears) if global_midi_clears else -1

    if last_global_ndef_clear != -1:
        state["ndefs"] = {}
    if last_global_pbind_clear != -1:
        state["pbindefs"] = {}
    if last_global_tdef_clear != -1:
        state["tdefs"] = {}
    if last_global_midi_clear != -1:
        clear_design_from_patch_state(state)
        # Only parse definitions that appear AFTER MIDIdef.freeAll if MIDIdef.freeAll was a pre-block teardown
        # unless definitions occurred before a trailing cleanup.

    # Detect whether this block is a Design synthesizer block (supports both top-level and namespaced ~ns[\key] synths)
    design_mididefs = [
        m.group(1)
        for m in re.finditer(r'\bMIDIdef\.(?:noteOn|noteOff|cc|polytouch|bend|program)\s*\(\s*\\(\w+)', clean_code)
        if m.start() > last_global_midi_clear
    ]
    design_groups = []
    for m in re.finditer(
        r'(~[a-zA-Z_]\w*\[\s*\\(?:synthGroup|fxGroup|masterGroup|sourceGroup|voiceGroup)\s*\]|~(?:synthGroup|fxGroup|masterGroup|sourceGroup|voiceGroup))\s*=\s*Group\.',
        clean_code,
    ):
        if m.start() > last_global_midi_clear:
            grp_expr = re.sub(r'\s+', '', m.group(1))
            if grp_expr not in design_groups:
                design_groups.append(grp_expr)

    design_wins = []
    for m in re.finditer(
        r'(~[a-zA-Z_]\w*\[\s*\\(?:mainWin|win|window|guiWin|synthWin|designWin|surWin)\s*\]|~[a-zA-Z_]\w*(?:Win|win|Window|Gui|gui))\s*=\s*(?:Window(?:\.new)?\s*\(|win\b)',
        clean_code,
    ):
        if m.start() > last_global_midi_clear:
            win_expr = re.sub(r'\s+', '', m.group(1))
            if win_expr not in design_wins:
                design_wins.append(win_expr)

    m_cc = re.search(r'(?:~[a-zA-Z_]\w*\[\s*\\ccVals\s*\]|~ccVals)\s*=\s*\(', clean_code)
    if m_cc and m_cc.start() < last_global_midi_clear:
        m_cc = None

    has_cc_dict = bool(re.search(r'(?:~[a-zA-Z_]\w*\[\s*\\(?:cc|buses)\s*\]|~(?:cc|buses))\s*=', clean_code[max(0, last_global_midi_clear):]))

    is_design_block = bool(
        design_mididefs
        or design_groups
        or design_wins
        or m_cc
        or has_cc_dict
    )

    # 1. Ndef(\name, { ... }) definitions
    ndef_additions = {}
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*,\s*\{', clean_code):
        if m.start() < last_global_ndef_clear:
            continue
        ndef = m.group(1)
        brace_pos = m.end() - 1
        close_brace = _find_matching_brace(clean_code, brace_pos)
        body = clean_code[brace_pos + 1:close_brace] if close_brace != -1 else ""
        args = _extract_func_args(body)

        entry = state["ndefs"].setdefault(ndef, {
            "args": [],
            "playing": True,
            "bound_pbindef": None,
            "slots": {},
            "params": {},
        })
        if args:
            entry["args"] = args
        entry["playing"] = True
        ndef_additions[ndef] = m.end()

    # 2. Pbindef(\name, ...) definitions & updates
    pbindef_additions = {}
    for m in re.finditer(r'\bPbindef\(\s*\\(\w+)\s*,', clean_code):
        if m.start() < last_global_pbind_clear:
            continue
        pbindef = m.group(1)
        open_paren = clean_code.find('(', m.start())
        body = _extract_paren_body(clean_code, open_paren)
        keys = []
        for km in re.finditer(r'\\([a-zA-Z_]\w*)\s*,', body):
            k = km.group(1)
            if k != pbindef and k not in keys:
                keys.append(k)
        out_bus = None
        m_out = re.search(r'\\out\s*,\s*(~[a-zA-Z_]\w*|0)\b', body)
        if m_out:
            out_bus = m_out.group(1)

        entry = state["pbindefs"].setdefault(pbindef, {"keys": [], "out_bus": None, "playing": True})
        for k in keys:
            if k not in entry["keys"]:
                entry["keys"].append(k)
        if out_bus is not None:
            entry["out_bus"] = out_bus
        entry["playing"] = True
        pbindef_additions[pbindef] = m.end()

    # 3. JITLib slot bindings: Ndef(\name)[1] = \set -> Pbindef(\seq)
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\s*\[\s*\d+\s*\]\s*=\s*\\set(?:src)?\s*->\s*Pbindef\(\s*\\(\w+)', clean_code):
        if m.start() < last_global_ndef_clear:
            continue
        ndef, pseq = m.group(1), m.group(2)
        if ndef in state["ndefs"]:
            state["ndefs"][ndef]["bound_pbindef"] = pseq

    # 4a. Effect slots: Ndef(\name)[N] = \filter -> { ... }
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\s*\[\s*(\d+)\s*\]\s*=\s*\\filter\s*->\s*\{', clean_code):
        if m.start() < last_global_ndef_clear:
            continue
        ndef = m.group(1)
        slot = m.group(2)
        brace_pos = m.end() - 1
        close_brace = _find_matching_brace(clean_code, brace_pos)
        func = clean_code[brace_pos + 1:close_brace].strip() if close_brace != -1 else ""
        summary = re.search(r'(\w+\.ar[^\)]*\))', func)
        desc = summary.group(1) if summary else "effect filter"
        entry = state["ndefs"].setdefault(ndef, {
            "args": [],
            "playing": True,
            "bound_pbindef": None,
            "slots": {},
            "params": {},
        })
        entry["slots"][slot] = desc

    # 4b. Effect slots via method syntax: Ndef(\name).filter(N, { ... })
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\.filter\(\s*(\d+)\s*,\s*\{', clean_code):
        if m.start() < last_global_ndef_clear:
            continue
        ndef = m.group(1)
        slot = m.group(2)
        brace_pos = m.end() - 1
        close_brace = _find_matching_brace(clean_code, brace_pos)
        func = clean_code[brace_pos + 1:close_brace].strip() if close_brace != -1 else ""
        summary = re.search(r'(\w+\.ar[^\)]*\))', func)
        desc = summary.group(1) if summary else "effect filter"
        entry = state["ndefs"].setdefault(ndef, {
            "args": [],
            "playing": True,
            "bound_pbindef": None,
            "slots": {},
            "params": {},
        })
        entry["slots"][slot] = desc

    # 4c. Clearing an effect slot: Ndef(\name)[N] = nil
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\s*\[\s*(\d+)\s*\]\s*=\s*nil\b', clean_code):
        ndef, slot = m.group(1), m.group(2)
        if ndef in state["ndefs"]:
            state["ndefs"][ndef]["slots"].pop(slot, None)

    # 5. Parameter updates: Ndef(\name).set(...) / .xset(...)
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\.[x]?set\(', clean_code):
        if m.start() < last_global_ndef_clear:
            continue
        ndef = m.group(1)
        open_paren = clean_code.find('(', m.end() - 1)
        args_body = _extract_paren_body(clean_code, open_paren)
        if ndef in state["ndefs"] or m.end() > last_global_ndef_clear:
            entry = state["ndefs"].setdefault(ndef, {
                "args": [],
                "playing": True,
                "bound_pbindef": None,
                "slots": {},
                "params": {},
            })
            for pm in re.finditer(r'\\([a-zA-Z_]\w*)\s*,\s*([^,\)\n]+)', args_body):
                entry["params"][pm.group(1)] = pm.group(2).strip()

    # 6. SynthDef(\name, { ... })
    for m in re.finditer(r'\bSynthDef\(\s*\\(\w+)\s*,\s*\{', clean_code):
        if last_global_midi_clear != -1 and m.start() < last_global_midi_clear:
            continue
        sdef = m.group(1)
        if sdef in ("safetyLimiter", "diskRecorder"):
            continue
        brace_pos = m.end() - 1
        close_brace = _find_matching_brace(clean_code, brace_pos)
        body = clean_code[brace_pos + 1:close_brace] if close_brace != -1 else ""
        args = _extract_func_args(body)
        state["synthdefs"][sdef] = {"args": args}
        if is_design_block:
            state["design"].setdefault("synthdefs", [])
            if sdef not in state["design"]["synthdefs"]:
                state["design"]["synthdefs"].append(sdef)

    # 7. Tdef(\name, { ... })
    tdef_additions = {}
    for m in re.finditer(r'\bTdef\(\s*\\(\w+)\s*,\s*\{', clean_code):
        if m.start() < last_global_tdef_clear:
            continue
        tname = m.group(1)
        state["tdefs"][tname] = {"playing": True}
        tdef_additions[tname] = m.end()

    # 8. Shared audio buses: ~varName = Bus.audio(...) or ~ns[\masterBus] = Bus.audio(...)
    bus_additions = {}
    for m in re.finditer(r'(~[a-zA-Z_]\w*(?:\[\s*\\\w+\s*\])?)\s*=\s*Bus\.audio\s*\(', clean_code):
        if last_global_midi_clear != -1 and m.start() < last_global_midi_clear:
            continue
        bvar = re.sub(r'\s+', '', m.group(1))
        if bvar not in state["buses"]:
            state["buses"].append(bvar)
        bus_additions[bvar] = m.end()
        if is_design_block and bvar != "~synthBus":
            state["design"].setdefault("buses", [])
            if bvar not in state["design"]["buses"]:
                state["design"]["buses"].append(bvar)

    for m in re.finditer(r'(~[a-zA-Z_]\w*(?:\[\s*\\\w+\s*\])?)\.free\b', clean_code):
        bvar = re.sub(r'\s+', '', m.group(1))
        if bvar in state["buses"] and (bvar not in bus_additions or m.end() > bus_additions[bvar]):
            state["buses"].remove(bvar)
        if bvar in state["design"].get("groups", []) and bvar not in design_groups:
            state["design"]["groups"].remove(bvar)

    # Individual MIDIdef(\name).free removals
    for m in re.finditer(r'\bMIDIdef\(\s*\\(\w+)\s*\)\.free\b', clean_code):
        md_name = m.group(1)
        if md_name in state["design"].get("mididefs", []) and md_name not in design_mididefs:
            state["design"]["mididefs"].remove(md_name)

    # 9. Design synthesizer resources (MIDIdefs, Groups, Windows, ~cc / ~ccVals)
    for md in design_mididefs:
        if md not in state["design"]["mididefs"]:
            state["design"]["mididefs"].append(md)
    for grp in design_groups:
        if grp not in state["design"]["groups"]:
            state["design"]["groups"].append(grp)
    for w in design_wins:
        if w not in state["design"]["gui_vars"]:
            state["design"]["gui_vars"].append(w)
    if m_cc:
        cc_body = _extract_paren_body(clean_code, m_cc.end() - 1)
        cc_keys = re.findall(r'\b([a-zA-Z_]\w*)\s*:', cc_body)
        if cc_keys:
            state["design"]["cc_keys"] = cc_keys[:24]

    if is_design_block:
        state["design"]["active"] = True

    # If a design teardown (close windows + freeAll + group free) ran after the last addition
    if last_global_midi_clear != -1 and not is_design_block:
        clear_design_from_patch_state(state)

    # 10. Individual removals (Ndef.clear/stop/free/end, Pbindef.stop/clear/free, Tdef.stop/clear/free)
    for m in re.finditer(r'\bNdef\(\s*\\(\w+)\s*\)\.(?:clear|stop|free|end)\b', clean_code):
        ndef = m.group(1)
        if ndef not in ndef_additions or m.end() > ndef_additions[ndef]:
            state["ndefs"].pop(ndef, None)

    for m in re.finditer(r'\bP(?:bindef|def)\(\s*\\(\w+)\s*\)\.(?:stop|clear|free)\b', clean_code):
        pbindef = m.group(1)
        if pbindef not in pbindef_additions or m.end() > pbindef_additions[pbindef]:
            state["pbindefs"].pop(pbindef, None)

    for m in re.finditer(r'\bTdef\(\s*\\(\w+)\s*\)\.(?:stop|clear|free)\b', clean_code):
        tname = m.group(1)
        # Keep Tdef if its .stop is inside its own closure (fixed-timeline self-stop)
        if tname not in tdef_additions:
            state["tdefs"].pop(tname, None)

    # 11. Update Timbral / Paradigm Anti-Repetition Ledger
    ledger = state.setdefault("timbre_ledger", {"paradigms": [], "ugens": {}})
    if not (state["ndefs"] or state["pbindefs"] or state["synthdefs"] or state["tdefs"] or state["design"].get("active")):
        ledger["paradigms"] = []
        ledger["ugens"] = {}
    else:
        new_paradigms, new_ugens = classify_code_paradigms(clean_code)
        for p in new_paradigms:
            if p not in ledger["paradigms"]:
                ledger["paradigms"].append(p)
        for u, cnt in new_ugens.items():
            ledger["ugens"][u] = ledger["ugens"].get(u, 0) + cnt

    return state


def format_patch_state(state: dict, include_json: bool = True) -> str:
    """Format canonical patch state dict into human-readable sections + compact Patch JSON."""
    ndefs = state.get("ndefs", {})
    pbindefs = state.get("pbindefs", {})
    synthdefs = state.get("synthdefs", {})
    tdefs = state.get("tdefs", {})
    design = state.get("design", {})
    buses = state.get("buses", [])

    has_any = bool(ndefs or pbindefs or synthdefs or tdefs or buses or design.get("active"))
    if not has_any:
        return "(Empty)"

    out = []

    if ndefs:
        out.append("Active Ndefs:")
        for ndef in sorted(ndefs.keys()):
            info = ndefs[ndef]
            args = info.get("args") or []
            bound = info.get("bound_pbindef")
            meta_parts = []
            if args:
                meta_parts.append(f"args: {', '.join(args[:8])}")
            if bound:
                meta_parts.append(f"seq: \\{bound}")
            suffix = f" ({'; '.join(meta_parts)})" if meta_parts else ""
            out.append(f"- \\{ndef}{suffix}")

            slots = info.get("slots", {})
            for slot_id in sorted(slots.keys(), key=lambda x: int(x) if str(x).isdigit() else 0):
                out.append(f"  - Slot {slot_id}: {slots[slot_id]}")

            params = info.get("params", {})
            for p_name in sorted(params.keys()):
                out.append(f"  - \\{p_name}: {params[p_name]}")

    if pbindefs:
        if out:
            out.append("")
        out.append("Active Pbindefs:")
        for pb in sorted(pbindefs.keys()):
            info = pbindefs[pb]
            keys = info.get("keys") or []
            out_bus = info.get("out_bus")
            details = []
            if keys:
                details.append(f"keys: {', '.join('\\' + k for k in keys[:8])}")
            if out_bus:
                details.append(f"out: {out_bus}")
            suffix = f" ({'; '.join(details)})" if details else ""
            out.append(f"- \\{pb}{suffix}")

    if synthdefs:
        if out:
            out.append("")
        out.append("Loaded SynthDefs:")
        for sd in sorted(synthdefs.keys()):
            args = synthdefs[sd].get("args") or []
            suffix = f" (args: {', '.join(args[:8])})" if args else ""
            out.append(f"- \\{sd}{suffix}")

    if tdefs:
        if out:
            out.append("")
        out.append("Active Tdefs:")
        for td in sorted(tdefs.keys()):
            out.append(f"- \\{td}")

    if design.get("active"):
        if out:
            out.append("")
        out.append("Active Design Synth:")
        if design.get("mididefs"):
            out.append(f"- MIDIdefs: {', '.join('\\' + m for m in design['mididefs'])}")
        if design.get("groups"):
            out.append(f"- Groups: {', '.join(design['groups'])}")
        if design.get("gui_vars"):
            out.append(f"- Windows: {', '.join(design['gui_vars'])}")
        if design.get("cc_keys"):
            out.append(f"- CC/Bus params: {', '.join(design['cc_keys'][:16])}")

    if buses:
        if out:
            out.append("")
        out.append("Shared Buses:")
        for b in sorted(buses):
            out.append(f"- {b}")

    if include_json:
        out.append("")
        out.append("Patch JSON:")
        out.append(json.dumps(state, separators=(",", ":")))

    return "\n".join(out)


def format_state_for_llm(state_or_str: str | dict) -> str:
    """
    Format the JSON-backed composition state into an ultra-compact, single-representation
    block optimized for LLM prompts (eliminating the redundant duplicate `Patch JSON:` tail
    and folding slot/param/Tdef/Bus/Design metadata onto compact lines to save ~55-65% of
    state tokens).
    """
    if isinstance(state_or_str, str):
        stripped = state_or_str.strip()
        if not stripped or stripped == "(Empty)":
            return "(Empty)"
        state = parse_state_to_dict(stripped)
        # If arbitrary mock string was passed in a test (no parsed structures), preserve as-is
        has_any = bool(
            state.get("ndefs")
            or state.get("pbindefs")
            or state.get("synthdefs")
            or state.get("tdefs")
            or state.get("buses")
            or state.get("design", {}).get("active")
        )
        if not has_any:
            return stripped
    elif isinstance(state_or_str, dict):
        state = _normalize_loaded_state(state_or_str)
    else:
        return "(Empty)"

    ndefs = state.get("ndefs", {})
    pbindefs = state.get("pbindefs", {})
    synthdefs = state.get("synthdefs", {})
    tdefs = state.get("tdefs", {})
    design = state.get("design", {})
    buses = state.get("buses", [])

    if not (ndefs or pbindefs or synthdefs or tdefs or buses or design.get("active")):
        return "(Empty)"

    out = []
    if ndefs:
        out.append("Active Ndefs:")
        for ndef in sorted(ndefs.keys()):
            info = ndefs[ndef]
            args = info.get("args") or []
            bound = info.get("bound_pbindef")
            slots = info.get("slots") or {}
            params = info.get("params") or {}
            meta = []
            if args:
                meta.append(f"args: {', '.join(args[:8])}")
            if bound:
                meta.append(f"seq: \\{bound}")
            if slots:
                slot_items = [
                    f"{sid}:{slots[sid]}"
                    for sid in sorted(slots.keys(), key=lambda x: int(x) if str(x).isdigit() else 0)
                ]
                meta.append(f"slots: [{', '.join(slot_items)}]")
            if params:
                param_items = [f"\\{k}={params[k]}" for k in sorted(params.keys())]
                meta.append(f"set: {', '.join(param_items)}")
            suffix = f" ({'; '.join(meta)})" if meta else ""
            out.append(f"- \\{ndef}{suffix}")

    if pbindefs:
        out.append("Active Pbindefs:")
        for pb in sorted(pbindefs.keys()):
            info = pbindefs[pb]
            keys = info.get("keys") or []
            out_bus = info.get("out_bus")
            details = []
            if keys:
                details.append(f"keys: {', '.join('\\' + k for k in keys[:8])}")
            if out_bus:
                details.append(f"out: {out_bus}")
            suffix = f" ({'; '.join(details)})" if details else ""
            out.append(f"- \\{pb}{suffix}")

    if synthdefs:
        out.append("Loaded SynthDefs:")
        for sd in sorted(synthdefs.keys()):
            args = synthdefs[sd].get("args") or []
            suffix = f" (args: {', '.join(args[:8])})" if args else ""
            out.append(f"- \\{sd}{suffix}")

    if tdefs:
        tdef_list = ", ".join("\\" + td for td in sorted(tdefs.keys()))
        out.append(f"Active Tdefs: {tdef_list}")

    if design.get("active"):
        dparts = []
        if design.get("mididefs"):
            dparts.append(f"mididefs=[{', '.join('\\' + m for m in design['mididefs'])}]")
        if design.get("groups"):
            dparts.append(f"groups=[{', '.join(design['groups'])}]")
        if design.get("gui_vars"):
            dparts.append(f"windows=[{', '.join(design['gui_vars'])}]")
        if design.get("cc_keys"):
            dparts.append(f"params=[{', '.join(design['cc_keys'][:12])}]")
        out.append(f"Active Design Synth: {'; '.join(dparts)}" if dparts else "Active Design Synth: true")

    if buses:
        out.append(f"Shared Buses: {', '.join(sorted(buses))}")

    ledger = state.get("timbre_ledger") or {}
    paradigms = ledger.get("paradigms") or []
    ugen_counts = ledger.get("ugens") or {}
    if paradigms or ugen_counts:
        if paradigms:
            out.append(f"Active Synthesis Paradigms: {', '.join(paradigms[-6:])}")
        overused = [
            u for u, c in sorted(ugen_counts.items(), key=lambda kv: (-kv[1], kv[0]))
            if c >= 2
        ][:4]
        if overused:
            out.append(
                f"AVOID REPEATING (overused this session): {', '.join(overused)} "
                f"— choose a contrasting synthesis paradigm & timescale!"
            )

    return "\n".join(out)


def extract_compact_recent_code(
    full_scd_text: str,
    has_structured_state: bool = True,
    max_chars_with_state: int = 1200,
    max_chars_without_state: int = 3500,
) -> str:
    """
    Extract a token-efficient slice of `=== PREVIOUS CODE ===` from a session `.scd` file:
      1. Strips trailing rollback/stop-all comment blocks (`/* === STOP ALL ... === */`).
      2. Strips injected `// --- Pre-Design Synthesizer Cleanup ---` boilerplate blocks.
      3. Strips repetitive IDE divider banners (`// --- Appended by AI Assist ---`, etc.).
      4. When `has_structured_state=True` (active structures are already represented in
         `=== CURRENT COMPOSITION STATE ===`), caps the code window to `max_chars_with_state`
         (default 1,200 chars, ~1 recent block) instead of sending 4,000-6,000 chars of
         redundant historical code every turn.
    """
    if not full_scd_text or not full_scd_text.strip():
        return ""

    text = full_scd_text

    # 1. Strip trailing STOP ALL / ROLLBACK block
    text = re.sub(
        r'/\*\s*===\s*(?:STOP ALL|\[ROLLBACK).*?\*/\s*$',
        '',
        text,
        flags=re.DOTALL | re.IGNORECASE,
    )
    text = re.sub(
        r'//\s*===\s*\[ROLLBACK\s*/\s*STOP ALL\].*$',
        '',
        text,
        flags=re.DOTALL | re.IGNORECASE,
    )

    # 2. Strip any injected Pre-Design Synthesizer Cleanup blocks
    while DESIGN_PRE_CLEANUP_MARKER in text:
        new_text, stripped = _strip_pre_design_cleanup_section(text)
        if not stripped or new_text == text:
            break
        text = new_text

    # 3. Strip repetitive IDE append headers
    text = re.sub(r'(?m)^//\s*---\s*(?:Appended by AI Assist|X-Append|Auto-Fix).*$\n?', '', text)
    text = re.sub(r'\n{3,}', '\n\n', text).strip()

    limit = max_chars_with_state if has_structured_state else max_chars_without_state
    if len(text) <= limit:
        return text

    # Prefer slicing at a top-level `(` block boundary within the budget if available
    tail = text[-limit:]
    block_start = re.search(r'(?m)^\(\s*$', tail)
    if block_start and (len(tail) - block_start.start()) >= min(350, limit // 3):
        return tail[block_start.start():].strip()
    return tail.strip()


def get_patch_state_json(state_str: str | dict) -> dict:
    """Return the structured dict representation of a composition state string."""
    return parse_state_to_dict(state_str)


def update_composition_state(previous_state: str | dict, new_code: str) -> str:
    """
    Deterministically update the composition state by parsing the generated SC code
    across all X-Append use cases (append, generate, compose, design) into both
    human-readable summary sections and structured Patch JSON (<5ms, zero LLM calls).
    """
    state = parse_state_to_dict(previous_state)
    state = apply_code_to_patch_state(state, new_code)
    return format_patch_state(state, include_json=True)
