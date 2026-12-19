# -*- coding: utf-8 -*-
"""校验舰船皮肤（SOF/SKINR）与人物穿搭（PaperDoll）自定义 JSON 配方（零第三方依赖）。"""
import json
import os
import re
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))
from _paths import ROOT  # noqa: E402

ID_RE = re.compile(r"^[a-zA-Z0-9_.-]+$")
BLEND_MODES = {"overlay", "subtract", "exclusion", "nested", "nested_inverted"}
PROJ_TYPES = {"clamp", "repeat", "border"}
SKIN_KINDS = {"default", "first_party", "skinr", "custom"}
PBR_MODES = {"sof_4slot", "full_pbr"}
SHADER_ALIASES = {
    "", "standard", "quad", "quad_detail", "quad_heat", "quad_sails", "quad_glass", "quad_oil",
    "iridescent", "pulse_flow", "galactic", "hologram",
}
SKINR_SLOTS = {
    "primary_nanocoating",
    "secondary_nanocoating",
    "tertiary_nanocoating",
    "tech_area",
    "pattern_material",
    "secondary_pattern_material",
}


def _is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _check_vec(v, n_min, n_max, label, errs):
    if not isinstance(v, list) or not (n_min <= len(v) <= n_max) or not all(_is_num(x) for x in v):
        errs.append(f"{label}: expected array of {n_min}..{n_max} numbers")


def _check_res_path(p, label, errs, check_files):
    if not isinstance(p, str):
        errs.append(f"{label}: expected string path")
        return
    if not check_files or not p:
        return
    if p.startswith("res://"):
        disk = os.path.join(ROOT, *p[6:].split("/"))
        if not os.path.isfile(disk):
            errs.append(f"{label}: missing referenced file {p}")


def _check_material(m, label, errs):
    if not isinstance(m, dict):
        errs.append(f"{label}: expected object")
        return
    if "diffuse" in m:
        _check_vec(m["diffuse"], 3, 4, f"{label}.diffuse", errs)
    if "fresnel" in m:
        _check_vec(m["fresnel"], 3, 4, f"{label}.fresnel", errs)
    if "dust" in m:
        _check_vec(m["dust"], 3, 4, f"{label}.dust", errs)
    if "heat_glow" in m:
        _check_vec(m["heat_glow"], 4, 4, f"{label}.heat_glow", errs)
    if "gloss" in m and (not _is_num(m["gloss"]) or not (0.0 <= m["gloss"] <= 2.0)):
        errs.append(f"{label}.gloss: expected number in [0, 2]")


def validate_ship_skin(data, check_files=True):
    errs = []
    if data.get("schema_version") != 1:
        errs.append("schema_version must be 1")
    sid = data.get("id")
    if not isinstance(sid, str) or not ID_RE.match(sid):
        errs.append("id must match ^[a-zA-Z0-9_.-]+$")
    if data.get("kind") not in SKIN_KINDS:
        errs.append(f"kind must be one of {sorted(SKIN_KINDS)}")
    if "blend_mode" in data and data["blend_mode"] not in BLEND_MODES:
        errs.append(f"blend_mode must be one of {sorted(BLEND_MODES)}")
    if "pbr_mode" in data and data["pbr_mode"] not in PBR_MODES:
        errs.append(f"pbr_mode must be one of {sorted(PBR_MODES)}")
    if "shader_override" in data:
        so = data["shader_override"]
        if not isinstance(so, str):
            errs.append("shader_override must be string")
        elif so not in SHADER_ALIASES:
            if so.startswith("res://"):
                _check_res_path(so, "shader_override", errs, check_files)
            elif not so.endswith(".gdshader"):
                errs.append(f"shader_override '{so}' is neither a built-in alias nor a .gdshader path")
    if "shader_params" in data and not isinstance(data["shader_params"], dict):
        errs.append("shader_params must be object")
    if "glow_intensity" in data and (not _is_num(data["glow_intensity"]) or not (0.0 <= data["glow_intensity"] <= 16.0)):
        errs.append("glow_intensity: expected number in [0, 16]")
    for k in ("glow_color", "heat_glow_color"):
        if k in data:
            _check_vec(data[k], 3, 4, k, errs)
    if "general_data" in data:
        _check_vec(data["general_data"], 4, 4, "general_data", errs)
    if "materials" in data:
        mats = data["materials"]
        if not isinstance(mats, dict):
            errs.append("materials must be object")
        else:
            for k, v in mats.items():
                if k not in ("1", "2", "3", "4"):
                    errs.append(f"materials.{k}: key must be '1'..'4'")
                else:
                    _check_material(v, f"materials.{k}", errs)
    if "skinr_slots" in data:
        slots = data["skinr_slots"]
        if not isinstance(slots, dict):
            errs.append("skinr_slots must be object")
        else:
            for k, v in slots.items():
                if k not in SKINR_SLOTS:
                    errs.append(f"skinr_slots.{k}: unknown slot")
                else:
                    _check_material(v, f"skinr_slots.{k}", errs)
    if "patterns" in data:
        pats = data["patterns"]
        if not isinstance(pats, list) or len(pats) > 2:
            errs.append("patterns must be array of length <= 2")
        else:
            for i, p in enumerate(pats):
                if not isinstance(p, dict):
                    errs.append(f"patterns[{i}] must be object")
                    continue
                if "texture" in p:
                    _check_res_path(p["texture"], f"patterns[{i}].texture", errs, check_files)
                if "material" in p:
                    _check_material(p["material"], f"patterns[{i}].material", errs)
                if "target_areas" in p:
                    _check_vec(p["target_areas"], 4, 4, f"patterns[{i}].target_areas", errs)
                for ax in ("projection_u", "projection_v"):
                    if ax in p and p[ax] not in PROJ_TYPES:
                        errs.append(f"patterns[{i}].{ax} must be one of {sorted(PROJ_TYPES)}")
                if "transform" in p:
                    tr = p["transform"]
                    if not isinstance(tr, dict):
                        errs.append(f"patterns[{i}].transform must be object")
                    else:
                        _check_vec(tr.get("position"), 3, 3, f"patterns[{i}].transform.position", errs)
                        _check_vec(tr.get("rotation"), 4, 4, f"patterns[{i}].transform.rotation", errs)
                        _check_vec(tr.get("scaling"), 3, 3, f"patterns[{i}].transform.scaling", errs)
    if "area_overrides" in data:
        ovs = data["area_overrides"]
        if not isinstance(ovs, list):
            errs.append("area_overrides must be array")
        else:
            for i, ov in enumerate(ovs):
                if not isinstance(ov, dict):
                    errs.append(f"area_overrides[{i}] must be object")
                    continue
                if "pbr_mode" in ov and ov["pbr_mode"] not in PBR_MODES:
                    errs.append(f"area_overrides[{i}].pbr_mode must be one of {sorted(PBR_MODES)}")
                if "shader_override" in ov and isinstance(ov["shader_override"], str) and ov["shader_override"].startswith("res://"):
                    _check_res_path(ov["shader_override"], f"area_overrides[{i}].shader_override", errs, check_files)
                if "textures" in ov and isinstance(ov["textures"], dict):
                    for tk, tv in ov["textures"].items():
                        if isinstance(tv, str) and tv.startswith("res://"):
                            _check_res_path(tv, f"area_overrides[{i}].textures.{tk}", errs, check_files)
    if "attachments" in data:
        atts = data["attachments"]
        if not isinstance(atts, list):
            errs.append("attachments must be array")
        else:
            for i, at in enumerate(atts):
                if not isinstance(at, dict):
                    errs.append(f"attachments[{i}] must be object")
                    continue
                sc = at.get("scene")
                if not isinstance(sc, str) or not sc:
                    errs.append(f"attachments[{i}].scene must be non-empty string")
                elif sc.startswith("res://"):
                    _check_res_path(sc, f"attachments[{i}].scene", errs, check_files)
                for vk in ("position", "rotation_deg", "scale"):
                    if vk in at:
                        _check_vec(at[vk], 3, 3, f"attachments[{i}].{vk}", errs)
    return errs


def validate_character_outfit(data, check_files=True):
    errs = []
    if data.get("schema_version") != 1:
        errs.append("schema_version must be 1")
    cid = data.get("id")
    if not isinstance(cid, str) or not ID_RE.match(cid):
        errs.append("id must match ^[a-zA-Z0-9_.-]+$")
    if data.get("gender") not in ("female", "male"):
        errs.append("gender must be 'female' or 'male'")
    mods = data.get("modifiers")
    if not isinstance(mods, list):
        errs.append("modifiers must be array")
        return errs
    for i, m in enumerate(mods):
        if not isinstance(m, dict):
            errs.append(f"modifiers[{i}] must be object")
            continue
        if not isinstance(m.get("path"), str) or not m["path"]:
            errs.append(f"modifiers[{i}].path must be non-empty string")
        if "colors" in m:
            if not isinstance(m["colors"], list) or not (1 <= len(m["colors"]) <= 3):
                errs.append(f"modifiers[{i}].colors must be array of 1..3 vec4")
            else:
                for j, c in enumerate(m["colors"]):
                    _check_vec(c, 4, 4, f"modifiers[{i}].colors[{j}]", errs)
        if "specular_colors" in m:
            if not isinstance(m["specular_colors"], list) or not (1 <= len(m["specular_colors"]) <= 3):
                errs.append(f"modifiers[{i}].specular_colors must be array of 1..3 vec4")
            else:
                for j, c in enumerate(m["specular_colors"]):
                    _check_vec(c, 4, 4, f"modifiers[{i}].specular_colors[{j}]", errs)
        if "pattern_transform" in m:
            _check_vec(m["pattern_transform"], 4, 4, f"modifiers[{i}].pattern_transform", errs)
    return errs


def validate_file(path, check_files=True):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception as e:
        return [f"JSON parse error: {e}"]
    if not isinstance(data, dict):
        return ["root must be JSON object"]
    if "modifiers" in data and "gender" in data:
        return validate_character_outfit(data, check_files)
    if "kind" in data and data.get("kind") in SKIN_KINDS:
        return validate_ship_skin(data, check_files)
    # Try inferring from folder name
    norm = path.replace("\\", "/")
    if "/skins/" in norm or "/custom_skins/" in norm:
        return validate_ship_skin(data, check_files)
    if "/presets/" in norm or "/custom_characters/" in norm:
        return validate_character_outfit(data, check_files)
    return ["unrecognized recipe type (expected ship skin or character outfit)"]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    check_files = "--no-check-files" not in flags
    if not args:
        print("Usage: validate_custom_assets.py [--no-check-files] <file_or_dir>...")
        sys.exit(2)
    files = []
    for a in args:
        if os.path.isdir(a):
            for dp, _, fns in os.walk(a):
                for fn in sorted(fns):
                    if fn.endswith(".json"):
                        files.append(os.path.join(dp, fn))
        elif os.path.isfile(a):
            files.append(a)
    failed = 0
    for fp in files:
        errs = validate_file(fp, check_files=check_files)
        if errs:
            failed += 1
            print(f"FAIL {fp}")
            for e in errs:
                print(f"  - {e}")
    print(f"Validated {len(files)} file(s): {len(files) - failed} passed, {failed} failed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
