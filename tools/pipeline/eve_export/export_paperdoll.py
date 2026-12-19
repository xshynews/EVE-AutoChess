# -*- coding: utf-8 -*-
"""EVE PaperDoll 人物模型、服装、骨架与预设离线导出管线（不含捏脸雕刻）。

用法示例：
  python tools/pipeline/eve_export/export_paperdoll.py --presets amarrfemaleclothing,civiremaleclothing --extra female:topouter/bodysuitau,female:hair/hair_bob_02 --max-tex-size 512
"""
import argparse
import ast
import json
import os
import pickle
import re
import subprocess
import sys

import yaml

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))
from _paths import (  # noqa: E402
    EVE_ASSETS_DIR,
    GRASSROOT_DIR,
    PAPERDOLL_DIR,
    ROOT,
    node_bin,
    texconv,
    work,
)
from cfsd_reader import (  # noqa: E402
    ResFileIndex,
    load_paperdoll_static,
    normalize_res_uri,
)
from tex_convert import (  # noqa: E402
    convert_dds_or_png,
    convert_paperdoll_texture,
    cubemap_to_equirect,
    write_solid_png,
)

CLI_MJS = os.path.join(_HERE, "black_and_sof_cli.mjs")

MASTER_SKELETONS = {
    "female": "res:/graphics/character/female/skeleton/masterskeletonfemale.gr2",
    "male": "res:/graphics/character/male/skeleton/masterskeletonmale.gr2",
}

DEFAULT_NUDE_PARTS = [
    "head/head_generic",
    "bottominner/legs_nude",
    "feet/feet_nude",
    "hands/hands_nude",
    "dependants/sleeveslower/standard",
    "dependants/sleevesupper/standard",
    "topinner/torso_nude",
]

DESIRED_ORDER = [
    "skin", "head", "dependants", "archetypes", "bodyshapes", "skintype", "skintone",
    "tattoo", "makeup", "scars", "beard", "bottominner", "topinner",
    "bottomunderweartucked", "bottomunderwear", "bottomtight", "topunderweartucked",
    "sockstucked", "bottommiddle", "topunderwear", "socks", "handsinner",
    "feettucked", "bottomoutertucked", "toptight", "topmiddle", "bottomouter",
    "feet", "accessories", "hands", "topouter", "hair", "outer",
]

MAKEUP_GROUPS = [
    "implants", "eyes", "eyeshadow", "eyebrowbase", "eyebrows",
    "scarring", "freckles", "blush", "eyelashes", "augmentations",
]

TUCK_MAPPING = {
    "topmiddle": {"dependant": "dependants/drape", "targets": ["topmiddle"], "default_var": "standard"},
    "outer": {"dependant": "dependants/hood", "targets": ["outer"], "default_var": "robeam1"},
    "feet": {"dependant": "dependants/boottucking", "targets": ["bottomouter"], "default_var": "standard"},
    "bottomouter": {"dependant": "dependants/waisttucking", "targets": ["topmiddle", "topouter"], "default_var": "standard"},
}

SKIN_TYPE_COLORS = {
    "c1": [0.678431, 0.580392, 0.552941, 1.0],
    "c2": [0.721569, 0.556863, 0.470588, 1.0],
    "c3": [0.631373, 0.525490, 0.415686, 1.0],
    "c4": [0.560784, 0.458824, 0.407843, 1.0],
    "c5": [0.580392, 0.443137, 0.356863, 1.0],
    "c6": [0.509804, 0.400000, 0.337255, 1.0],
    "c7": [0.505882, 0.372549, 0.325490, 1.0],
    "c8": [0.466667, 0.360784, 0.286275, 1.0],
    "c9": [0.407843, 0.309804, 0.247059, 1.0],
    "c10": [0.349020, 0.254902, 0.227451, 1.0],
    "c11": [0.278431, 0.200000, 0.180392, 1.0],
    "c12": [0.227451, 0.160784, 0.141176, 1.0],
    "c13": [0.180392, 0.137255, 0.121569, 1.0],
    "c14": [0.156863, 0.117647, 0.113725, 1.0],
}

DOLL_PARTS_ORDER = ("hair", "head", "body", "accessories")


class _SafeEveYamlLoader(yaml.SafeLoader):
    pass


def _ctor_tuple(loader, node):
    return list(loader.construct_sequence(node, deep=True))


def _ctor_object(loader, suffix, node):
    data = loader.construct_mapping(node, deep=True)
    data["__class__"] = suffix
    return data


_SafeEveYamlLoader.add_constructor("tag:yaml.org,2002:python/tuple", _ctor_tuple)
_SafeEveYamlLoader.add_constructor("tag:yaml.org,2002:python/unicode", lambda l, n: str(l.construct_scalar(n)))
_SafeEveYamlLoader.add_constructor("tag:yaml.org,2002:python/str", lambda l, n: str(l.construct_scalar(n)))
_SafeEveYamlLoader.add_constructor("tag:yaml.org,2002:python/long", lambda l, n: int(l.construct_scalar(n)))
_SafeEveYamlLoader.add_multi_constructor("tag:yaml.org,2002:python/object:", _ctor_object)
_SafeEveYamlLoader.add_multi_constructor("tag:yaml.org,2002:python/name:", lambda l, s, n: s)


def parse_eve_yaml(raw: bytes):
    try:
        return yaml.load(raw.decode("utf-8", errors="replace"), Loader=_SafeEveYamlLoader)
    except Exception:
        return None


def to_res_path(disk_path: str) -> str:
    return "res://" + os.path.relpath(disk_path, ROOT).replace("\\", "/")


def slugify(s: str) -> str:
    return re.sub(r"[^a-zA-Z0-9_.-]+", "_", s.strip().lower()).strip("_") or "unnamed"


def run_node_cli(cmd: str, payload: dict, tag: str) -> dict:
    in_p = work("pd_export", f"{tag}_in.json")
    out_p = work("pd_export", f"{tag}_out.json")
    with open(in_p, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False)
    args = [node_bin(), CLI_MJS, cmd, "--in", in_p, "--out", out_p]
    if GRASSROOT_DIR:
        args += ["--grassroot", GRASSROOT_DIR]
    if EVE_ASSETS_DIR:
        args += ["--assets", EVE_ASSETS_DIR]
    r = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        raise RuntimeError(f"Node CLI {cmd} failed:\n{r.stderr}\n{r.stdout}")
    with open(out_p, "r", encoding="utf-8") as f:
        return json.load(f)


def part_type_from_filename(fn: str, fallback_cat: str) -> str:
    low = fn.lower()
    # 顺序: hair, head, body, accessories（与 PaperDollDefinitions.h DollParts::ALL 一致，
    # 保证 headwear 命中 hair 而 genericfembody_m 命中 body）
    for p in DOLL_PARTS_ORDER:
        if p in low:
            return p
    if fallback_cat in ("head", "archetypes", "makeup", "facemodifiers"):
        return "head"
    if fallback_cat in ("hair", "beard"):
        return "hair"
    if fallback_cat in ("accessories", "sleeveslower", "sleevesupper"):
        return "accessories"
    return "body"


def classify_map_slot(fn: str):
    low = fn.lower()
    stem, ext = os.path.splitext(low)
    if ext not in (".png", ".dds", ".tga"):
        return None
    if "_4k" in stem or "_512" in stem or "_256" in stem:
        return None
    if "_loda" in stem or "_lod1" in stem or "_lod2" in stem or "_lod3" in stem:
        return None
    # 按 PaperDollDataManagement.cpp:1028-1046 精确顺序
    for suf, key in [
        ("_drgb", "drgb"), ("_lrgb", "lrgb"), ("_la", "la"), ("_da", "da"),
        ("_l", "l"), ("_z", "z"), ("_o", "o"), ("_d", "d"),
        ("_mn", "mn"), ("_tn", "tn"), ("_n", "n"),
        ("_sr", "sr"), ("_s", "s"), ("_ao", "ao"), ("_mm", "mm"),
        ("_mask", "mask"), ("_m", "mask"),
    ]:
        if stem.endswith(suf):
            return key
    return None


def parse_color_list(val):
    if val is None:
        return None
    if isinstance(val, str):
        try:
            val = ast.literal_eval(val)
        except Exception:
            return None
    if isinstance(val, (list, tuple)):
        out = []
        for item in val:
            if isinstance(item, (list, tuple)) and len(item) >= 3:
                c = [round(float(x), 6) for x in item[:4]]
                if len(c) == 3:
                    c.append(1.0)
                out.append(c)
        return out if out else None
    return None


def normalize_color_variation(raw_dict):
    if not isinstance(raw_dict, dict):
        return None
    out = {}
    cols = parse_color_list(raw_dict.get("colors"))
    if cols:
        out["colors"] = cols[:3]
    scols = parse_color_list(raw_dict.get("specularColors"))
    if scols:
        out["specular_colors"] = scols[:3]
    if raw_dict.get("pattern"):
        out["pattern"] = str(raw_dict["pattern"])
    pcols = raw_dict.get("patternColors")
    if isinstance(pcols, (list, tuple)) and len(pcols) >= 5:
        pc = parse_color_list(pcols[:5])
        if pc:
            out["pattern_colors"] = pc
        if len(pcols) >= 6 and isinstance(pcols[5], (list, tuple)) and len(pcols[5]) == 4:
            out["pattern_transform"] = [float(x) for x in pcols[5]]
        if len(pcols) >= 7 and isinstance(pcols[6], (int, float)):
            out["pattern_rotation"] = float(pcols[6])
    return out or None


def export_shared_paperdoll(idx: ResFileIndex, tc: str):
    shared_dir = os.path.join(PAPERDOLL_DIR, "_shared")
    tex_dir = os.path.join(shared_dir, "textures")
    os.makedirs(tex_dir, exist_ok=True)

    # 1. 导出男女主骨架 .glb
    skel_tasks = []
    for g, uri in MASTER_SKELETONS.items():
        if idx.exists(uri):
            skel_tasks.append({"id": g, "uri": uri, "out": os.path.join(shared_dir, f"skeleton_{g}.glb"), "mode": "skeleton"})
    skel_resp = run_node_cli("gr2-to-glb", {"tasks": skel_tasks}, "pd_skeletons")
    for r in skel_resp["results"]:
        if not r["ok"]:
            raise RuntimeError(f"Skeleton export failed for {r['id']}: {r['error']}")
        print(f"[skel] {r['id']}: {r['meta']['boneCount']} bones, {r['bytes']//1024} KB")

    # 2. 导出全局 LUT 与占位贴图
    global_tex = {
        "brdflibrary.png": ("res:/texture/global/brdflibrary.dds", 0, "RGBA"),
        "ndotllibrary.png": ("res:/texture/global/ndotllibrary.png", 0, "RGBA"),
        "headtangents.png": ("res:/texture/global/headtangents.dds", 512, "RGBA"),
        "flatnormal.png": ("res:/texture/global/flatnormal.dds", 64, "RGBA"),
        "50gray.png": ("res:/texture/global/50gray.dds", 64, "RGBA"),
        "stub.png": ("res:/texture/global/stub.dds", 16, "RGBA"),
        "noise1d.png": ("res:/texture/global/noise1d.dds", 256, "RGBA"),
    }
    exported = {}
    for fn, (uri, cap, mode) in global_tex.items():
        out_p = os.path.join(tex_dir, fn)
        if not os.path.isfile(out_p):
            if idx.exists(uri):
                try:
                    convert_dds_or_png(idx.read(uri), out_p, max_size=cap, mode=mode, texconv_exe=tc)
                except Exception:
                    write_solid_png((128, 128, 128, 255), out_p)
            else:
                write_solid_png((0, 0, 0, 0) if fn == "stub.png" else (128, 128, 128, 255), out_p)
        exported[fn] = to_res_path(out_p)

    # 3. 反射贴图（cubemap -> equirect PNG）
    for fn, uri in [
        ("generic_reflection.png", "res:/texture/global/genericreflection_cube.dds"),
        ("eye_reflection.png", "res:/texture/global/eyereflection_cube.dds"),
        ("glass_reflection.png", "res:/texture/global/glassreflection_cube.dds"),
    ]:
        out_p = os.path.join(tex_dir, fn)
        if not os.path.isfile(out_p):
            if idx.exists(uri):
                try:
                    cubemap_to_equirect(idx.read(uri), out_p, 256, 128, texconv_exe=tc)
                except Exception:
                    write_solid_png((180, 190, 200, 255), out_p)
            else:
                write_solid_png((180, 190, 200, 255), out_p)
        exported[fn] = to_res_path(out_p)

    # 4. 加载 cFSD 静态表（modifierLocations + clothingRules）
    locs, char_res = load_paperdoll_static(idx)
    loc_key_by_id = {lid: rec["modifier_key"] for lid, rec in locs.items()}
    clothing_rules = {}
    for rec in char_res:
        rp = rec["res_path"]
        g = rec["gender"] or "any"
        rule = {}
        for fld in ("also_covers", "also_covers2", "removes", "removes2"):
            if fld in rec:
                rule[fld] = loc_key_by_id.get(rec[fld], str(rec[fld]))
        if rec.get("clothing_rule_exception"):
            rule["exception"] = True
        if rule:
            clothing_rules[f"{g}:{rp}"] = rule

    cat_path = os.path.join(shared_dir, "catalog.json")
    existing_parts = {}
    if os.path.isfile(cat_path):
        try:
            existing_parts = json.load(open(cat_path, "r", encoding="utf-8")).get("parts", {})
        except Exception:
            pass

    catalog = {
        "schema_version": 1,
        "skeletons": {
            "female": "res://assets/paperdoll/_shared/skeleton_female.glb",
            "male": "res://assets/paperdoll/_shared/skeleton_male.glb",
        },
        "textures": exported,
        "atlas_uvs": {
            "body": [0.0, 0.0, 0.5, 1.0],
            "head": [0.5, 0.0, 1.0, 0.5],
            "hair": [0.5, 0.5, 0.75, 1.0],
            "accessories": [0.75, 0.5, 1.0, 1.0],
        },
        "default_nude_parts": DEFAULT_NUDE_PARTS,
        "desired_order": DESIRED_ORDER,
        "makeup_groups": MAKEUP_GROUPS,
        "tuck_mapping": TUCK_MAPPING,
        "masking_categories": ["feet", "outer", "topinner", "topmiddle", "toptight", "topouter", "hands", "bottominner", "bottomouter", "dependants"],
        "clean_material_categories": ["outer", "topouter", "feet", "bottomouter", "hands", "accessories"],
        "skin_type_colors": SKIN_TYPE_COLORS,
        "clothing_rules": clothing_rules,
        "parts": existing_parts,
    }
    return catalog, cat_path


def find_part_files(idx: ResFileIndex, gender: str, respath: str):
    """扫描 res:/graphics/character/<gender>/paperdoll/<respath>/ 下所有直接文件与子目录。"""
    base = normalize_res_uri(f"res:/graphics/character/{gender}/paperdoll/{respath}")
    prefix = base + "/"
    direct = []
    subdirs = {}
    for uri in idx.iter_prefix(base):
        rel = uri[len(prefix):]
        if "/" not in rel:
            direct.append((rel, uri))
        else:
            sub, rest = rel.split("/", 1)
            subdirs.setdefault(sub, []).append((rest, uri))
    return base, direct, subdirs


def pick_primary_black(direct: list):
    blacks = [(fn, u) for fn, u in direct if fn.endswith(".black")]
    if not blacks:
        return None
    # 优先不含 _lod1/_lod2/_lod3/_stubble/_shader/_cloth/_loda 的主 .black
    def score(fn):
        s = 0
        if "stubble" in fn: s += 100
        if "shader" in fn: s += 90
        if "cloth" in fn: s += 80
        if "_lod3" in fn: s += 70
        if "_lod2" in fn: s += 60
        if "_lod1" in fn: s += 50
        if "_loda" in fn: s += 40
        if "_lod0" in fn: s += 5
        return (s, len(fn))
    blacks.sort(key=lambda x: score(x[0]))
    if any(k in blacks[0][0] for k in ("stubble", "shader")):
        return None
    return blacks[0][1]


def load_paperdoll_pickle_cache(idx: ResFileIndex):
    """加载 paperDollCache.pickle（若存在），用于补充 metadata.yaml / .color。"""
    uri = "res:/graphics/character/paperdollcache.pickle"
    if not idx.exists(uri):
        return {}
    # 使用自定义 Unpickler 防止缺 paperDoll 模块
    class _DummyObj:
        def __setstate__(self, state):
            if isinstance(state, dict):
                self.__dict__.update(state)

    class _SafeUnpickler(pickle.Unpickler):
        def find_class(self, module, name):
            if module == "builtins":
                return super().find_class(module, name)
            return _DummyObj

    try:
        data = _SafeUnpickler(open(idx.resolve(uri), "rb")).load()
        if isinstance(data, dict):
            return {normalize_res_uri(k): v for k, v in data.items() if isinstance(k, str) and k.lower().startswith("res:/")}
    except Exception:
        pass
    return {}


def export_paperdoll(preset_names: list, extra_parts: list, max_tex: int):
    idx = ResFileIndex(EVE_ASSETS_DIR)
    tc = texconv()
    catalog, cat_path = export_shared_paperdoll(idx, tc)
    pkl_cache = load_paperdoll_pickle_cache(idx)

    # 需要导出的 (gender, respath) 集合
    wanted = set()
    # 默认男女裸模 + 基础肤色/血统肤质/眼球/睫毛（.prs 仅含服装与妆容）
    default_bloodline_skin = {"female": "skintype/aa", "male": "skintype/cc"}
    for g in ("female", "male"):
        for np_path in DEFAULT_NUDE_PARTS:
            wanted.add((g, np_path))
        wanted.add((g, "skintone/basic"))
        wanted.add((g, default_bloodline_skin[g]))
        wanted.add((g, "makeup/eyes/eyes_01"))
        wanted.add((g, "makeup/eyelashes/eyelashes_01"))

    # 1. 解析 .prs 预设文件
    presets_dir = os.path.join(PAPERDOLL_DIR, "presets")
    os.makedirs(presets_dir, exist_ok=True)
    parsed_presets = []
    for pname in preset_names:
        uri = pname if pname.lower().startswith("res:/") else f"res:/graphics/character/dnafiles/characterselect/{pname}.prs"
        if not idx.exists(uri):
            print(f"[warn] preset missing: {uri}")
            continue
        doc = parse_eve_yaml(idx.read(uri))
        if not isinstance(doc, list) or not doc:
            print(f"[warn] preset invalid YAML: {uri}")
            continue
        gender = str(doc[0]).strip().lower()
        if gender not in ("female", "male"):
            continue
        mods_out = []
        bloodline = ""
        for entry in doc[1:]:
            if not isinstance(entry, dict):
                continue
            rp = str(entry.get("path") or "").strip().lower().replace("\\", "/")
            if not rp:
                continue
            cat = str(entry.get("category") or rp.split("/")[0]).strip().lower()
            # 跳过纯捏脸雕刻修饰器（用户明确不需要捏脸）
            if cat in ("facemodifiers", "archetypes", "bodyshapes", "utilityshapes"):
                continue
            if cat == "head" and rp != "head/head_generic":
                bloodline = rp.split("/")[-1]
                # 血统 head 与 head_generic 同样导出（作为血统固有头型）
            m_rec = {
                "path": rp,
                "category": cat,
                "weight": round(float(entry.get("weight", 1.0)), 4),
                "tuck": bool(entry.get("tuck", True)),
            }
            if entry.get("variation"):
                m_rec["variation"] = str(entry["variation"]).lower()
            if entry.get("colorvariation"):
                m_rec["color_variation"] = str(entry["colorvariation"]).lower()
            cols = parse_color_list(entry.get("colors"))
            if cols:
                m_rec["colors"] = cols[:3]
            scols = parse_color_list(entry.get("specularcolors"))
            if scols:
                m_rec["specular_colors"] = scols[:3]
            if entry.get("pattern"):
                m_rec["pattern"] = str(entry["pattern"])
            mods_out.append(m_rec)
            wanted.add((gender, rp))
        pid = slugify(os.path.splitext(uri.split("/")[-1])[0])
        # 若 .prs 未包含 skintone/skintype/eyes，自动按血统补齐基础皮肤与眼球
        bl_skin_map = {
            "amarr": ("skintype/aa", "c5"), "khanid": ("skintype/ak", "c3"), "nikunni": ("skintype/an", "c9"),
            "civire": ("skintype/cc", "c6"), "deteis": ("skintype/cd", "c7"), "achura": ("skintype/ca", "c5"),
            "gallente": ("skintype/gg", "c7"), "intaki": ("skintype/gi", "c4"), "jinmei": ("skintype/gjm", "c8"),
            "sebiestor": ("skintype/ms", "c4"), "brutor": ("skintype/mb", "c12"), "vherokior": ("skintype/mv", "c8"),
        }
        st_path, st_tone = ("skintype/aa", "c5")
        for bk, bv in bl_skin_map.items():
            if bk in pid or bk in bloodline:
                st_path, st_tone = bv
                break
        has_cats = {m["category"] for m in mods_out}
        has_eyes = any(m["path"].startswith("makeup/eyes/") for m in mods_out)
        if "skintype" not in has_cats:
            mods_out.insert(0, {"path": st_path, "category": "skintype", "weight": 1.0, "tuck": True})
            wanted.add((gender, st_path))
        if "skintone" not in has_cats:
            tc_rgba = SKIN_TYPE_COLORS.get(st_tone, SKIN_TYPE_COLORS["c5"])
            mods_out.insert(0, {"path": "skintone/basic", "category": "skintone", "weight": 1.0, "tuck": True, "colors": [tc_rgba, tc_rgba, tc_rgba]})
            wanted.add((gender, "skintone/basic"))
        if not has_eyes:
            mods_out.insert(0, {"path": "makeup/eyes/eyes_01", "category": "makeup", "weight": 1.0, "tuck": True})
            wanted.add((gender, "makeup/eyes/eyes_01"))
        preset_obj = {
            "schema_version": 1,
            "id": pid,
            "name": pid,
            "gender": gender,
            "bloodline": bloodline or f"{gender}_generic",
            "skin_tone": st_tone,
            "hair_darkness": 0.25,
            "auto_fill_nude": True,
            "modifiers": mods_out,
        }
        parsed_presets.append(preset_obj)

    # 额外指定部件（格式 gender:category/name）
    for item in extra_parts:
        if ":" not in item:
            continue
        g, rp = item.split(":", 1)
        g = g.strip().lower()
        rp = rp.strip().lower().replace("\\", "/")
        if g in ("female", "male") and rp:
            wanted.add((g, rp))

    # 2. 扫描每个部件目录，收集 .black 与 metadata / variations / color_variations / textures
    part_scans = {}
    black_uris = set()
    # 一次扩张：若 metadata 含 dependantModifiers 或 alternativeTextureSourcePath 则自动纳入
    queue = list(sorted(wanted))
    seen = set()
    while queue:
        key = queue.pop(0)
        if key in seen:
            continue
        seen.add(key)
        gender, rp = key
        base, direct, subdirs = find_part_files(idx, gender, rp)
        if not direct and not subdirs:
            print(f"[warn] part not found in ResFileIndex: {gender}:{rp}")
            continue
        b_uri = pick_primary_black(direct)
        if b_uri:
            black_uris.add(b_uri)
        # 解析 metadata.yaml
        meta = {}
        meta_uri = next((u for fn, u in direct if fn == "metadata.yaml"), None)
        if meta_uri:
            raw_m = parse_eve_yaml(idx.read(meta_uri))
            if isinstance(raw_m, dict):
                raw_m.pop("__class__", None)
                meta = raw_m
        # 父级 colors/ 与目录内 *.color
        color_vars = {}
        for fn, u in direct:
            if fn.endswith(".color"):
                cv = normalize_color_variation(parse_eve_yaml(idx.read(u)))
                if cv:
                    color_vars[fn[:-6].lower()] = cv
        parent_rp = "/".join(rp.split("/")[:-1])
        if parent_rp:
            _, p_direct, _ = find_part_files(idx, gender, parent_rp + "/colors")
            for fn, u in p_direct:
                if fn.endswith(".color") and fn[:-6].lower() not in color_vars:
                    cv = normalize_color_variation(parse_eve_yaml(idx.read(u)))
                    if cv:
                        color_vars[fn[:-6].lower()] = cv

        # 跟踪 alternativeTextureSourcePath & dependantModifiers
        alt = meta.get("alternativeTextureSourcePath")
        if isinstance(alt, str) and alt.strip():
            ak = (gender, alt.strip().lower().replace("\\", "/"))
            if ak not in seen:
                queue.append(ak)
        for dm in (meta.get("dependantModifiers") or []):
            if isinstance(dm, str) and "/" in dm:
                clean_dm = dm.split("#", 1)[0].strip().lower().replace("\\", "/")
                dm_cat = clean_dm.split("/", 1)[0]
                if not clean_dm or dm_cat in ("utilityshapes", "archetypes", "bodyshapes", "facemodifiers"):
                    continue
                dk = (gender, clean_dm)
                if dk not in seen:
                    queue.append(dk)

        part_scans[key] = {
            "gender": gender,
            "respath": rp,
            "base": base,
            "direct": direct,
            "subdirs": subdirs,
            "black_uri": b_uri,
            "meta": meta,
            "color_vars": color_vars,
        }

    # 3. 批量解析 .black
    print(f"[black] dumping {len(black_uris)} PaperDoll .black file(s)...")
    black_resp = run_node_cli("black-dump", {"uris": sorted(black_uris)}, "pd_blacks") if black_uris else {"results": {}}
    black_map = black_resp["results"]

    # 4. 收集所有需要导出的 .gr2 任务
    gr2_tasks = []
    gr2_task_keys = {}
    for key, sc in part_scans.items():
        gender, rp = key
        cat = rp.split("/")[0]
        slug = slugify("__".join(rp.split("/")[1:]))
        part_dir = os.path.join(PAPERDOLL_DIR, "parts", gender, cat, slug)
        b_uri = sc["black_uri"]
        if not b_uri:
            continue
        br = black_map.get(b_uri)
        if not br or not br.get("ok"):
            print(f"[warn] black-dump failed for {gender}:{rp}: {br.get('error') if br else 'missing'}")
            continue
        bdata = br["data"]
        geo_uris = sorted({normalize_res_uri(m["geometry_res_path"]) for m in bdata["meshes"] if m.get("geometry_res_path")})
        for gi, gu in enumerate(geo_uris):
            if not idx.exists(gu):
                print(f"[warn] missing gr2 {gu} for {gender}:{rp}")
                continue
            out_glb = os.path.join(part_dir, "mesh.glb" if len(geo_uris) == 1 else f"mesh_{gi}.glb")
            tid = f"{gender}:{rp}#{gi}"
            gr2_tasks.append({
                "id": tid,
                "uri": gu,
                "out": out_glb,
                "mode": "character",
                "master_skeleton_uri": MASTER_SKELETONS[gender],
                "skip_face_morphs": True,
            })
            gr2_task_keys[tid] = (gu, out_glb)

    print(f"[gr2] exporting {len(gr2_tasks)} character/apparel .glb file(s)...")
    gr2_resp = run_node_cli("gr2-to-glb", {"tasks": gr2_tasks}, "pd_gr2") if gr2_tasks else {"results": []}
    gr2_map = {r["id"]: r for r in gr2_resp["results"]}

    # 5. 导出贴图并写 part.json
    pat_out_dir = os.path.join(PAPERDOLL_DIR, "_shared", "patterns")
    os.makedirs(pat_out_dir, exist_ok=True)
    exported_patterns = {}

    def ensure_pattern(pat_name: str):
        if not pat_name:
            return
        k = pat_name.strip().lower()
        if k in exported_patterns:
            return
        for ext in ("_z.dds", "_z.png", ".dds", ".png"):
            u = f"res:/graphics/character/global/patterns/{k}{ext}"
            if idx.exists(u):
                op = os.path.join(pat_out_dir, f"{slugify(k)}.png")
                if not os.path.isfile(op):
                    convert_paperdoll_texture(idx.read(u), op, max_size=min(max_tex, 512), texconv_exe=tc)
                exported_patterns[k] = to_res_path(op)
                return

    for key, sc in sorted(part_scans.items()):
        gender, rp = key
        parts_seg = rp.split("/")
        cat = parts_seg[0]
        group = parts_seg[1] if len(parts_seg) > 2 else ""
        slug = slugify("__".join(parts_seg[1:]))
        part_dir = os.path.join(PAPERDOLL_DIR, "parts", gender, cat, slug)
        tex_dir = os.path.join(part_dir, "textures")
        os.makedirs(part_dir, exist_ok=True)

        # 导出源贴图
        maps = {}  # slot -> { bodyPart: {path, l8, l8a8, cutout} }
        colorize = False
        for fn, u in sorted(sc["direct"]):
            slot = classify_map_slot(fn)
            if not slot:
                continue
            if "colorize_" in fn.lower():
                colorize = True
            bp = part_type_from_filename(fn, cat)
            out_png = os.path.join(tex_dir, slugify(os.path.splitext(fn)[0]) + ".png")
            if not os.path.isfile(out_png):
                tmeta = convert_paperdoll_texture(idx.read(u), out_png, max_size=max_tex, texconv_exe=tc)
            else:
                tmeta = convert_paperdoll_texture(idx.read(u), out_png, max_size=max_tex, texconv_exe=tc)
            tmeta["path"] = to_res_path(out_png)
            maps.setdefault(slot, {})[bp] = tmeta

        # 若 .color 里有 pattern，一并导出
        for cv in sc["color_vars"].values():
            if cv.get("pattern"):
                ensure_pattern(cv["pattern"])

        # 组装 mesh & 区域 shader 参数
        meshes_out = []
        b_uri = sc["black_uri"]
        if b_uri and black_map.get(b_uri, {}).get("ok"):
            bdata = black_map[b_uri]["data"]
            geo_uris = sorted({normalize_res_uri(m["geometry_res_path"]) for m in bdata["meshes"] if m.get("geometry_res_path")})
            glb_by_geo = {}
            for gi, gu in enumerate(geo_uris):
                gr = gr2_map.get(f"{gender}:{rp}#{gi}")
                if gr and gr.get("ok"):
                    glb_by_geo[gu] = (to_res_path(gr["out"]), gr["meta"])
            for bm in bdata["meshes"]:
                gu = normalize_res_uri(bm["geometry_res_path"]) if bm.get("geometry_res_path") else ""
                if gu not in glb_by_geo:
                    continue
                glb_res, gmeta = glb_by_geo[gu]
                # 导出非图集固有贴图（如 NormalDetailMap）
                areas_out = []
                for ar in bm["areas"]:
                    extra_tex = {}
                    for tn, tu in (ar.get("textures") or {}).items():
                        if tn in ("NormalDetailMap", "TangentMap", "GlowMap") and idx.exists(tu):
                            fn = slugify(os.path.splitext(tu.split("/")[-1])[0]) + ".png"
                            op = os.path.join(tex_dir, fn)
                            if not os.path.isfile(op):
                                try:
                                    convert_dds_or_png(idx.read(tu), op, max_size=min(max_tex, 512), mode="RGBA", texconv_exe=tc)
                                except Exception:
                                    continue
                            extra_tex[tn] = to_res_path(op)
                    areas_out.append({
                        "batch": ar["batch"],
                        "name": ar["name"],
                        "index": ar["index"],
                        "count": ar["count"],
                        "effect_name": ar["effect_name"],
                        "effect_path": ar["effect_path"],
                        "params": ar["params"],
                        "extra_textures": extra_tex,
                    })
                # 找对应的导出 glTF mesh nodeName
                src_mi = bm["mesh_index"]
                m_info = next((mm for mm in gmeta["meshes"] if mm["sourceMeshIndex"] == src_mi), None)
                meshes_out.append({
                    "name": bm["name"],
                    "node_name": m_info["nodeName"] if m_info else bm["name"],
                    "glb": glb_res,
                    "source_mesh_index": src_mi,
                    "surfaces": m_info["surfaces"] if m_info else [],
                    "morph_names": m_info["morphNames"] if m_info else [],
                    "areas": areas_out,
                })

        # 检测配件贴图尺寸标记（如 *.256.256）
        acce_size = None
        for fn, _ in sc["direct"]:
            m_sz = re.search(r"\.(\d+)\.(\d+)$", fn)
            if m_sz:
                acce_size = [int(m_sz.group(1)), int(m_sz.group(2))]
                break

        meta_clean = {}
        for mk in ("occludesModifiers", "hidesBootShin", "swapTops", "swapBottom", "swapSocks", "drapes", "alternativeTextureSourcePath", "dependantModifiers", "ulUVs", "lrUVs", "useSkin"):
            if mk in sc["meta"]:
                meta_clean[mk] = sc["meta"][mk]

        part_json = {
            "schema_version": 1,
            "gender": gender,
            "respath": rp,
            "category": cat,
            "group": group,
            "colorize": colorize,
            "maps": maps,
            "meshes": meshes_out,
            "color_variations": sc["color_vars"],
            "metadata": meta_clean,
        }
        if acce_size:
            part_json["accessory_map_size"] = acce_size
        pj_path = os.path.join(part_dir, "part.json")
        with open(pj_path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(part_json, f, ensure_ascii=False, indent=2)
            f.write("\n")
        catalog["parts"][f"{gender}:{rp}"] = {
            "path": to_res_path(pj_path),
            "gender": gender,
            "respath": rp,
            "category": cat,
            "has_mesh": len(meshes_out) > 0,
            "colorize": colorize,
        }

    # 6. 写出预设 JSON（过滤掉未成功导出的 modifier）
    for pr in parsed_presets:
        g = pr["gender"]
        kept = []
        for m in pr["modifiers"]:
            if m.get("pattern"):
                ensure_pattern(m["pattern"])
            if f"{g}:{m['path']}" in catalog["parts"]:
                kept.append(m)
            else:
                print(f"[preset] {pr['id']}: dropped unavailable modifier {m['path']}")
        pr["modifiers"] = kept
        pp = os.path.join(presets_dir, f"{pr['id']}.json")
        with open(pp, "w", encoding="utf-8", newline="\n") as f:
            json.dump(pr, f, ensure_ascii=False, indent=2)
            f.write("\n")
        print(f"[preset] {pr['id']} ({g}): {len(kept)} modifiers -> {pp}")

    if exported_patterns:
        catalog.setdefault("patterns", {}).update(exported_patterns)
    with open(cat_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"[done] exported {len(part_scans)} PaperDoll part(s) -> {PAPERDOLL_DIR}")


def main():
    ap = argparse.ArgumentParser(description="Export EVE PaperDoll characters & apparel to Godot native assets.")
    ap.add_argument("--presets", default="amarrfemaleclothing,civiremaleclothing", help="Comma-separated .prs names or res:/ paths")
    ap.add_argument("--extra", default="", help="Comma-separated gender:respath extras")
    ap.add_argument("--max-tex-size", type=int, default=512, help="Max source texture dimension (default 512)")
    args = ap.parse_args()
    presets = [s.strip() for s in args.presets.split(",") if s.strip()]
    extras = [s.strip() for s in args.extra.split(",") if s.strip()]
    export_paperdoll(presets, extras, args.max_tex_size)


if __name__ == "__main__":
    main()
