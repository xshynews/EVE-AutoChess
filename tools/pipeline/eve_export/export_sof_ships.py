# -*- coding: utf-8 -*-
"""EVE 舰船 SOF / 1P 皮肤 / 3P SKINR 离线导出管线。

用法示例：
  python tools/pipeline/eve_export/export_sof_ships.py --ships abaddon,caracal,tristan,rifter --max-skins 8 --max-tex-size 1024
  python tools/pipeline/eve_export/export_sof_ships.py --all --max-skins 0 --max-tex-size 512
  python tools/pipeline/eve_export/export_sof_ships.py --shared-only
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))
from _paths import (  # noqa: E402
    EVE_ASSETS_DIR,
    GRASSROOT_DIR,
    ROOT,
    SHIP_MANIFEST,
    SOF_SHIPS_DIR,
    TYPEIDS_JSON,
    node_bin,
    texconv,
    work,
)
from cfsd_reader import (  # noqa: E402
    ResFileIndex,
    TypeGraphicSource,
    load_first_party_skins,
    load_skinr_components,
    normalize_res_uri,
)
from tex_convert import (  # noqa: E402
    convert_dds_or_png,
    convert_normal_rg,
    pack_ship_rmpg,
    write_solid_png,
)

# 17 派系 AREA_MAPS（ShipCosmeticsDefinitions.cpp:21-39）
FACTION_AREA_MAPS = {
    "500001": [3, 2, 4, 1],  # Caldari
    "500002": [4, 3, 2, 1],  # Minmatar
    "500003": [4, 1, 2, 3],  # Amarr
    "500004": [4, 3, 1, 2],  # Gallente
    "500014": [4, 2, 3, 1],  # ORE
    "500010": [3, 4, 2, 1],  # Guristas
    "500019": [3, 4, 1, 2],  # Sansha
    "500011": [1, 2, 4, 3],  # Angel
    "500012": [3, 4, 1, 2],  # Blood Raiders
    "500020": [3, 4, 1, 2],  # Serpentis
    "500016": [3, 4, 1, 2],  # Sisters of EVE
    "500018": [3, 4, 1, 2],  # Mordu's Legion
    "500026": [3, 4, 2, 1],  # Triglavian
    "500027": [3, 2, 4, 1],  # EDENCOM
    "500017": [3, 2, 4, 1],  # SoCT
    "500029": [3, 4, 2, 1],  # Deathless
    "500034": [3, 2, 4, 1],  # Solarflare
}

RACE_TO_FACTION = {
    1: 500001,  # Caldari
    2: 500002,  # Minmatar
    4: 500003,  # Amarr
    8: 500004,  # Gallente
}

CLI_MJS = os.path.join(_HERE, "black_and_sof_cli.mjs")


def to_res_path(disk_path: str) -> str:
    rel = os.path.relpath(disk_path, ROOT).replace("\\", "/")
    return "res://" + rel


def slugify(s: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9_.-]+", "_", s.strip().lower()).strip("_")
    return s or "unnamed"


def run_node_cli(cmd: str, payload: dict, tag: str) -> dict:
    in_p = work("sof_export", f"{tag}_in.json")
    out_p = work("sof_export", f"{tag}_out.json")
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


def shader_kind_from_uri(uri: str) -> str:
    fn = (uri or "").lower().replace("\\", "/").split("/")[-1]
    if fn.startswith("skinned_"):
        fn = fn[len("skinned_"):]
    if fn.endswith(".fx"):
        fn = fn[:-3]
    if fn in ("quadv5", "quadenvironmentv5", "quadwreckv5"):
        return "quad"
    if fn == "quaddetailv5":
        return "quad_detail"
    if fn in ("quadheatv5", "quadheatdetailv5"):
        return "quad_heat"
    if fn == "quadsailsv5":
        return "quad_sails"
    if fn == "quadglassv5":
        return "quad_glass"
    if fn == "quadoilv5":
        return "quad_oil"
    if fn in ("fxv5", "fxdirectionalv5", "fxdistortionv5"):
        return "fx_skip"
    return "quad"


def blend_mode_from_options(opts: dict) -> str:
    bm = (opts or {}).get("BLEND_MODE", "BLEND_MODE_OVERLAY").upper()
    mapping = {
        "BLEND_MODE_OVERLAY": "overlay",
        "BLEND_MODE_SUBTRACT": "subtract",
        "BLEND_MODE_EXCLUSION": "exclusion",
        "BLEND_MODE_NESTED": "nested",
        "BLEND_MODE_NESTED_INVERTED": "nested_inverted",
    }
    return mapping.get(bm, "overlay")


def addr_mode_from_override(overrides: list, sampler_name: str, default="clamp") -> str:
    # ProjectionTypeToAddressMode: 4=Clamp(TA_BORDER), 1=Repeat(TA_WRAP), 3=Border(TA_CLAMP)
    for ov in overrides or []:
        if (ov.get("name") or "").lower() == sampler_name.lower():
            u = ov.get("addressUMode", 4)
            v = ov.get("addressVMode", 4)
            conv = lambda m: "repeat" if m == 1 else ("border" if m == 3 else "clamp")
            return conv(u), conv(v)
    return default, default


def extract_mtl_slots(vp: dict) -> dict:
    out = {}
    for i in (1, 2, 3, 4):
        d = vp.get(f"Mtl{i}DiffuseColor")
        fr = vp.get(f"Mtl{i}FresnelColor")
        gl = vp.get(f"Mtl{i}Gloss")
        du = vp.get(f"Mtl{i}DustDiffuseColor")
        hg = vp.get(f"Mtl{i}HeatGlowData")
        if d is not None or fr is not None or gl is not None:
            entry = {}
            if d is not None:
                entry["diffuse"] = [round(float(x), 6) for x in d[:3]]
            if fr is not None:
                entry["fresnel"] = [round(float(x), 6) for x in fr[:3]]
            if gl is not None:
                entry["gloss"] = round(float(gl[0] if isinstance(gl, list) else gl), 6)
            if du is not None:
                entry["dust"] = [round(float(x), 6) for x in du[:3]]
            if hg is not None:
                entry["heat_glow"] = [round(float(x), 6) for x in hg[:4]]
            out[str(i)] = entry
    return out


def extract_pmtl(vp: dict, idx_1_or_2: int) -> dict:
    d = vp.get(f"PMtl{idx_1_or_2}DiffuseColor")
    fr = vp.get(f"PMtl{idx_1_or_2}FresnelColor")
    gl = vp.get(f"PMtl{idx_1_or_2}Gloss")
    entry = {}
    if d is not None:
        entry["diffuse"] = [round(float(x), 6) for x in d[:3]]
    if fr is not None:
        entry["fresnel"] = [round(float(x), 6) for x in fr[:3]]
    if gl is not None:
        entry["gloss"] = round(float(gl[0] if isinstance(gl, list) else gl), 6)
    return entry


def tex_map_dict(textures: list) -> dict:
    return {t["name"]: t["resourceURI"] for t in (textures or []) if t.get("name") and t.get("resourceURI")}


def export_shared_pattern(idx: ResFileIndex, uri: str, patterns_dir: str, max_size: int, tc: str, cache: dict) -> str:
    if not uri:
        return ""
    norm = normalize_res_uri(uri)
    if norm in ("res:/texture/global/black.dds", "res:/texture/global/stub.dds"):
        return ""
    if norm in cache:
        return cache[norm]
    if not idx.exists(norm):
        cache[norm] = ""
        return ""
    stem = slugify(os.path.splitext(norm.split("/")[-1])[0])
    h = hashlib.md5(norm.encode("utf-8")).hexdigest()[:6]
    fn = f"{stem}_{h}.png"
    out_p = os.path.join(patterns_dir, fn)
    if not os.path.isfile(out_p):
        convert_dds_or_png(idx.read(norm), out_p, max_size=max_size, mode="RGBA", texconv_exe=tc)
    res_p = to_res_path(out_p)
    cache[norm] = res_p
    return res_p


def export_shared_assets(idx: ResFileIndex, max_pattern_tex: int, max_skinr_patterns: int, tc: str):
    shared_dir = os.path.join(SOF_SHIPS_DIR, "_shared")
    tex_dir = os.path.join(shared_dir, "textures")
    pat_dir = os.path.join(shared_dir, "patterns")
    os.makedirs(tex_dir, exist_ok=True)
    os.makedirs(pat_dir, exist_ok=True)

    # 公共贴图
    common = {
        "dirtdetailnoise.png": "res:/dx9/model/shared/dirtdetailnoise.dds",
        "noise.png": "res:/texture/global/noise.dds",
        "oil_film_lut.png": "res:/texture/global/oilfilm.dds",
    }
    exported_common = {}
    for fn, uri in common.items():
        out_p = os.path.join(tex_dir, fn)
        if not os.path.isfile(out_p):
            if idx.exists(uri):
                try:
                    convert_dds_or_png(idx.read(uri), out_p, max_size=512, mode="RGBA", texconv_exe=tc)
                except Exception:
                    write_solid_png((128, 128, 128, 255), out_p)
            else:
                write_solid_png((128, 128, 128, 255), out_p)
        exported_common[fn] = to_res_path(out_p)

    # 4 张暗壳/纯色占位（DarkhullTextureForMaterialIndex）
    for fn, rgba in [
        ("black.png", (0, 0, 0, 255)),
        ("dark_gray.png", (85, 85, 85, 255)),
        ("light_gray.png", (170, 170, 170, 255)),
        ("white.png", (255, 255, 255, 255)),
        ("flat_normal.png", (128, 128, 255, 255)),
    ]:
        p = os.path.join(tex_dir, fn)
        if not os.path.isfile(p):
            write_solid_png(rgba, p)
        exported_common[fn] = to_res_path(p)

    # 导出 SOF / SKINR 材质库（来自 data.black + materials/*.black）
    mat_dump = run_node_cli("sof-materials", {}, "sof_materials")
    raw_mats = mat_dump["materials"]
    slim_mats = {}
    for k, m in raw_mats.items():
        entry = {}
        if m.get("diffuse") is not None:
            entry["diffuse"] = [round(float(x), 6) for x in m["diffuse"]]
        if m.get("fresnel") is not None:
            entry["fresnel"] = [round(float(x), 6) for x in m["fresnel"]]
        if m.get("gloss") is not None:
            entry["gloss"] = round(float(m["gloss"]), 6)
        if m.get("dust") is not None:
            entry["dust"] = [round(float(x), 6) for x in m["dust"]]
        if entry:
            slim_mats[k] = entry

    # 读取 SKINR 设计组件（材料与图案）
    comps = load_skinr_components(idx)
    skinr_materials = []
    skinr_patterns = []
    pat_cache = {}
    exported_pat_count = 0
    for c in comps:
        if not c["published"]:
            continue
        if c["category"] in ("material", "metallic"):
            ref_key = slugify(os.path.splitext(c["resource_path"].split("/")[-1])[0]) if c["resource_path"] else ""
            # 优先直接匹配 data.black/materials/*.black 的精确名
            exact_key = os.path.splitext(c["resource_path"].split("/")[-1])[0].lower() if c["resource_path"] else ""
            mat_key = exact_key if exact_key in slim_mats else (ref_key if ref_key in slim_mats else "")
            if mat_key:
                skinr_materials.append({
                    "component_id": c["component_id"],
                    "id": c["internal_name"],
                    "ref": mat_key,
                    "category": c["category"],
                    "finish": c["finish"],
                    "hex": c["hex_color"],
                })
        elif c["category"] == "pattern":
            uri = c["resource_path"]
            if not uri:
                continue
            res_p = ""
            if max_skinr_patterns < 0 or exported_pat_count < max_skinr_patterns:
                try:
                    res_p = export_shared_pattern(idx, uri, pat_dir, max_pattern_tex, tc, pat_cache)
                    if res_p:
                        exported_pat_count += 1
                except Exception:
                    res_p = ""
            if res_p:
                skinr_patterns.append({
                    "component_id": c["component_id"],
                    "id": c["internal_name"],
                    "texture": res_p,
                    "projection_u": c["projection_u"],
                    "projection_v": c["projection_v"],
                })

    # 若没有任何 SKINR 图案被导出，再补导出几张常见 1P 图案便于立即体验
    catalog = {
        "schema_version": 1,
        "faction_area_maps": FACTION_AREA_MAPS,
        "common_textures": exported_common,
        "materials": slim_mats,
        "skinr_materials": skinr_materials,
        "skinr_patterns": skinr_patterns,
        "default_env_map": "res://assets/backgrounds/amarr-a03-nebula-4096.png",
        "ships": {},
    }
    cat_path = os.path.join(shared_dir, "catalog.json")
    if os.path.isfile(cat_path):
        try:
            old = json.load(open(cat_path, "r", encoding="utf-8"))
            catalog["ships"] = old.get("ships", {})
        except Exception:
            pass
    with open(cat_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"[shared] materials={len(slim_mats)} skinr_mats={len(skinr_materials)} skinr_patterns={len(skinr_patterns)}")
    return catalog, pat_cache


def build_area_textures(idx: ResFileIndex, tmap: dict, tex_dir: str, prefix: str, max_size: int, tc: str, exported_tex_cache: dict) -> dict:
    """导出一个 area 的核心贴图（按源 URI 去重），返回 res:// 路径字典。"""
    out = {}
    alb_uri = tmap.get("AlbedoMap")
    if alb_uri and idx.exists(alb_uri):
        k = ("alb", normalize_res_uri(alb_uri))
        if k not in exported_tex_cache:
            stem = slugify(os.path.splitext(alb_uri.split("/")[-1])[0])
            p = os.path.join(tex_dir, f"{stem}_albedo.png")
            convert_dds_or_png(idx.read(alb_uri), p, max_size=max_size, mode="RGBA", texconv_exe=tc, strip_opaque_alpha=True)
            exported_tex_cache[k] = to_res_path(p)
        out["albedo"] = exported_tex_cache[k]

    nrm_uri = tmap.get("NormalMap")
    if nrm_uri and idx.exists(nrm_uri):
        k = ("nrm", normalize_res_uri(nrm_uri))
        if k not in exported_tex_cache:
            stem = slugify(os.path.splitext(nrm_uri.split("/")[-1])[0])
            p = os.path.join(tex_dir, f"{stem}_normal.png")
            convert_normal_rg(idx.read(nrm_uri), p, max_size=max_size, texconv_exe=tc)
            exported_tex_cache[k] = to_res_path(p)
        out["normal"] = exported_tex_cache[k]

    r_u = tmap.get("RoughnessMap")
    m_u = tmap.get("MaterialMap")
    p_u = tmap.get("PaintMaskMap")
    g_u = tmap.get("GlowMap")
    rk = ("rmpg", *(normalize_res_uri(u) if u else "" for u in (r_u, m_u, p_u, g_u)))
    if rk not in exported_tex_cache:
        h = hashlib.md5("|".join(rk[1:]).encode("utf-8")).hexdigest()[:6]
        p = os.path.join(tex_dir, f"{prefix}_{h}_rmpg.png")
        pack_ship_rmpg(
            idx.read(r_u) if (r_u and idx.exists(r_u)) else None,
            idx.read(m_u) if (m_u and idx.exists(m_u)) else None,
            idx.read(p_u) if (p_u and idx.exists(p_u)) else None,
            idx.read(g_u) if (g_u and idx.exists(g_u)) else None,
            p,
            max_size=max_size,
            texconv_exe=tc,
        )
        exported_tex_cache[rk] = to_res_path(p)
    out["rmpg"] = exported_tex_cache[rk]

    dirt_uri = tmap.get("DirtMap")
    if dirt_uri and idx.exists(dirt_uri):
        k = ("dirt", normalize_res_uri(dirt_uri))
        if k not in exported_tex_cache:
            stem = slugify(os.path.splitext(dirt_uri.split("/")[-1])[0])
            p = os.path.join(tex_dir, f"{stem}_dirt.png")
            convert_dds_or_png(idx.read(dirt_uri), p, max_size=min(max_size, 512), mode="L", texconv_exe=tc)
            exported_tex_cache[k] = to_res_path(p)
        out["dirt"] = exported_tex_cache[k]

    # 可选细节贴图（quaddetailv5 / quadsailsv5）
    for slot_name, out_key in [
        ("Detail1Map", "detail1"),
        ("Detail2Map", "detail2"),
        ("Detail3Map", "detail3"),
        ("SailsDetailMap", "sails_detail"),
        ("OilFilmLookupMap", "oil_lut"),
    ]:
        u = tmap.get(slot_name)
        if u and idx.exists(u):
            k = (out_key, normalize_res_uri(u))
            if k not in exported_tex_cache:
                stem = slugify(os.path.splitext(u.split("/")[-1])[0])
                p = os.path.join(tex_dir, f"{stem}_{out_key}.png")
                convert_dds_or_png(idx.read(u), p, max_size=min(max_size, 512), mode="RGBA", texconv_exe=tc)
                exported_tex_cache[k] = to_res_path(p)
            out[out_key] = exported_tex_cache[k]
    return out


def extract_patterns_from_assembled(idx: ResFileIndex, assembled: dict, first_mat: dict, pat_dir: str, max_pat_tex: int, tc: str, pat_cache: dict) -> list:
    vp = first_mat.get("vectorParameters") or {}
    tmap = tex_map_dict(first_mat.get("textures") or [])
    overrides = first_mat.get("samplerOverrides") or []
    masks = assembled.get("customMasks") or []
    patterns = []
    for i in (0, 1):
        slot = i + 1
        uri = tmap.get(f"PatternMask{slot}Map")
        res_p = export_shared_pattern(idx, uri, pat_dir, max_pat_tex, tc, pat_cache) if uri else ""
        if not res_p:
            continue
        cm = masks[i] if i < len(masks) else {}
        pu, pv = addr_mode_from_override(overrides, f"PatternMask{slot}Map", "clamp")
        pat = {
            "texture": res_p,
            "material": extract_pmtl(vp, slot),
            "target_areas": [round(float(x), 4) for x in (cm.get("targetMaterials") or [1, 1, 1, 1])[:4]],
            "mirrored": bool(cm.get("isMirrored", False)),
            "projection_u": pu,
            "projection_v": pv,
            "clamp_uv": bool(cm.get("clampUV", False)),
            "transform": {
                "position": [round(float(x), 5) for x in (cm.get("position") or [0, 0, 0])[:3]],
                "rotation": [round(float(x), 6) for x in (cm.get("rotation") or [0, 0, 0, 1])[:4]],
                "scaling": [round(float(x), 5) for x in (cm.get("scaling") or [1, 1, 1])[:3]],
            },
        }
        patterns.append(pat)
    return patterns


def export_ships(ship_ids: list, max_tex: int, max_pat_tex: int, max_skins: int, max_skinr_patterns: int, shared_only: bool):
    idx = ResFileIndex(EVE_ASSETS_DIR)
    tc = texconv()
    catalog, pat_cache = export_shared_assets(idx, max_pat_tex, max_skinr_patterns, tc)
    if shared_only:
        return

    typeids = {}
    if os.path.isfile(TYPEIDS_JSON):
        typeids.update(json.load(open(TYPEIDS_JSON, "r", encoding="utf-8")).get("typeid", {}))
    if os.path.isfile(SHIP_MANIFEST):
        for entry in json.load(open(SHIP_MANIFEST, "r", encoding="utf-8")).get("ships", []):
            if entry.get("id") and entry.get("typeid"):
                typeids[str(entry["id"])] = int(entry["typeid"])
    if not ship_ids:
        ship_ids = sorted(typeids.keys())
    unknown = [s for s in ship_ids if s not in typeids]
    if unknown:
        raise SystemExit(f"Unknown ship_id(s): {unknown}")

    tgs = TypeGraphicSource(idx)
    skins_by_ship, skin_mats = load_first_party_skins(idx)
    pat_dir = os.path.join(SOF_SHIPS_DIR, "_shared", "patterns")

    # 1. 组装所有请求舰船的基础 DNA + 1P 皮肤 DNA（一次加载 data.black）
    sof_reqs = []
    ship_base_info = {}
    ship_skin_meta = {}
    for sid in ship_ids:
        tid = int(typeids[sid])
        info = tgs.resolve_type(tid)
        if not info.get("dna"):
            print(f"[skip] {sid} ({tid}): no SOF DNA")
            continue
        ship_base_info[sid] = info
        sof_reqs.append({"id": f"base:{sid}", "dna": info["dna"], "includeDecals": True, "includeLocators": True})

        if max_skins != 0:
            raw_skins = sorted(skins_by_ship.get(tid, []), key=lambda x: int(x["skinID"]))
            if max_skins > 0:
                raw_skins = raw_skins[:max_skins]
            for sk in raw_skins:
                sk_id = int(sk["skinID"])
                sm_id = int(sk.get("skinMaterialID") or 0)
                sm = skin_mats.get(sm_id)
                if not sm or not sm.get("materialSetID"):
                    continue
                ms_id = int(sm["materialSetID"])
                sk_info = tgs.resolve_type(tid, material_set_id=ms_id)
                if not sk_info.get("dna"):
                    continue
                key = f"skin:{sid}:{sk_id}"
                sof_reqs.append({"id": key, "dna": sk_info["dna"], "includeDecals": False})
                ship_skin_meta[key] = {
                    "ship_id": sid,
                    "skin_id": sk_id,
                    "skin_material_id": sm_id,
                    "material_set_id": ms_id,
                    "internal_name": sk.get("internalName") or f"skin_{sk_id}",
                    "dna": sk_info["dna"],
                }

    print(f"[sof] assembling {len(sof_reqs)} DNA(s)...")
    sof_resp = run_node_cli("sof-assemble", {"items": sof_reqs}, "sof_batch")
    sof_map = {r["id"]: r for r in sof_resp["results"]}

    # 2. 批量导出 hull.glb
    gr2_tasks = []
    for sid in ship_ids:
        base = sof_map.get(f"base:{sid}")
        if not base or not base.get("ok") or not base.get("geometryURI"):
            print(f"[warn] base SOF failed for {sid}: {base.get('error') if base else 'missing'}")
            continue
        out_glb = os.path.join(SOF_SHIPS_DIR, sid, "hull.glb")
        gr2_tasks.append({"id": sid, "uri": base["geometryURI"], "out": out_glb, "mode": "ship", "mesh_index": 0})
    print(f"[gr2] exporting {len(gr2_tasks)} hull.glb(s)...")
    gr2_resp = run_node_cli("gr2-to-glb", {"tasks": gr2_tasks}, "gr2_ships")
    gr2_map = {r["id"]: r for r in gr2_resp["results"]}

    # 3. 导出贴图、ship.json 与 1P skin JSON
    for sid in ship_ids:
        base = sof_map.get(f"base:{sid}")
        gr2 = gr2_map.get(f"{sid}")
        if not base or not base.get("ok") or not gr2 or not gr2.get("ok"):
            continue
        info = ship_base_info[sid]
        ship_dir = os.path.join(SOF_SHIPS_DIR, sid)
        tex_dir = os.path.join(ship_dir, "textures")
        skins_dir = os.path.join(ship_dir, "skins")
        os.makedirs(tex_dir, exist_ok=True)
        os.makedirs(skins_dir, exist_ok=True)

        tex_cache = {}
        areas_out = []
        primary_hull_mat = None
        for ai, a in enumerate(base["areas"]):
            if a.get("meshIndex", 0) != 0:
                continue
            mat = a.get("material") or {}
            skind = shader_kind_from_uri(mat.get("effectURI", ""))
            if skind == "fx_skip":
                continue
            vp = mat.get("vectorParameters") or {}
            tmap = tex_map_dict(mat.get("textures") or [])
            textures = build_area_textures(idx, tmap, tex_dir, f"{sid}_a{ai}", max_tex, tc, tex_cache)
            extra_vecs = {}
            for k in (
                "DetailSelector",
                "Detail1Data",
                "Detail2Data",
                "Detail3Data",
                "DetailAlbedoColor",
                "DetailFresnelColor",
                "SailsDetailData",
                "SailsDetailMask",
            ):
                if k in vp:
                    extra_vecs[k] = [round(float(x), 6) for x in vp[k][:4]]
            area_rec = {
                "area_index": int(a.get("areaIndex", ai)),
                "area_count": int(a.get("areaCount", 1)),
                "batch": a.get("batch", "Opaque"),
                "shader": skind,
                "source_effect": mat.get("effectURI", ""),
                "alpha_cutout": bool(a.get("alphaCutout", False)),
                "blend_mode": blend_mode_from_options(mat.get("options")),
                "textures": textures,
                "materials": extract_mtl_slots(vp),
                "general_data": [round(float(x), 5) for x in (vp.get("GeneralData") or [1, 1, 0, 0])[:4]],
                "glow_color": [round(float(x), 5) for x in (vp.get("GeneralGlowColor") or [1, 1, 1, 1])[:4]],
                "heat_glow_color": [round(float(x), 5) for x in (vp.get("GeneralHeatGlowColor") or [0, 0, 0, 1])[:4]],
                "extra_vectors": extra_vecs,
            }
            areas_out.append(area_rec)
            if primary_hull_mat is None and skind in ("quad", "quad_detail", "quad_sails", "quad_oil"):
                primary_hull_mat = mat
        if primary_hull_mat is None and base["areas"]:
            primary_hull_mat = base["areas"][0].get("material") or {}

        # 当前运行时不挂载投影式贴花盒，不再导出未被引用的 decal_*.png 与 decals 列表。
        faction_id = info.get("faction_id") or RACE_TO_FACTION.get(info.get("race_id"), 500003)
        base_patterns = extract_patterns_from_assembled(idx, base, primary_hull_mat, pat_dir, max_pat_tex, tc, pat_cache)
        bmin = gr2["meta"]["boundsMin"]
        bmax = gr2["meta"]["boundsMax"]
        dims = [round(bmax[k] - bmin[k], 4) for k in range(3)]
        ship_json = {
            "schema_version": 1,
            "id": sid,
            "type_id": info["type_id"],
            "graphic_id": info["graphic_id"],
            "faction_id": faction_id,
            "sof_hull": info.get("sof_hull", ""),
            "sof_faction": info.get("sof_faction", ""),
            "sof_race": info.get("sof_race", ""),
            "dna": info["dna"],
            "hull_glb": to_res_path(gr2["out"]),
            "canonical_bow": [0, 0, 1],
            "canonical_up": [0, 1, 0],
            "bounds_min": [round(x, 4) for x in bmin],
            "bounds_max": [round(x, 4) for x in bmax],
            "dims": dims,
            "max_dim": round(max(dims), 4),
            "ellipsoid_center": [round(float(x), 4) for x in base["shapeEllipsoidCenter"]],
            "ellipsoid_radius": [round(float(x), 4) for x in base["shapeEllipsoidRadius"]],
            "initial_dirt_level": round(float(base.get("initialDirtLevel", -0.5)), 4),
            "is_skinned_source": bool(base.get("isSkinned", False)),
            "surfaces": gr2["meta"]["meshes"][0]["surfaces"] if gr2["meta"]["meshes"] else [],
            "areas": areas_out,
            "patterns": base_patterns,
            "skins": [],
        }

        # 导出 1P 皮肤 JSON（只记录与默认不同的材质/发光/图案/area 贴图覆盖，体积极小！）
        skin_entries = []
        base_vp = primary_hull_mat.get("vectorParameters") or {}
        for key, smeta in ship_skin_meta.items():
            if smeta["ship_id"] != sid:
                continue
            sr = sof_map.get(key)
            if not sr or not sr.get("ok") or not sr.get("areas"):
                continue
            s_primary = None
            for sa in sr["areas"]:
                if sa.get("meshIndex", 0) != 0:
                    continue
                sk = shader_kind_from_uri((sa.get("material") or {}).get("effectURI", ""))
                if sk in ("quad", "quad_detail", "quad_sails", "quad_oil"):
                    s_primary = sa.get("material") or {}
                    break
            if s_primary is None:
                s_primary = sr["areas"][0].get("material") or {}
            svp = s_primary.get("vectorParameters") or {}
            skin_slug = slugify(f"{smeta['skin_id']}_{smeta['internal_name']}")
            skin_pats = extract_patterns_from_assembled(idx, sr, s_primary, pat_dir, max_pat_tex, tc, pat_cache)
            # 若 1P 皮肤带有 respathinsert 替换了 hull 贴图，写入 area_overrides
            area_overrides = []
            for sa in sr["areas"]:
                if sa.get("meshIndex", 0) != 0:
                    continue
                smat = sa.get("material") or {}
                sk_kind = shader_kind_from_uri(smat.get("effectURI", ""))
                if sk_kind == "fx_skip":
                    continue
                stmap = tex_map_dict(smat.get("textures") or [])
                a_idx = int(sa.get("areaIndex", 0))
                base_area = next((ba for ba in base["areas"] if ba.get("meshIndex", 0) == 0 and int(ba.get("areaIndex", -1)) == a_idx), None)
                base_tmap = tex_map_dict((base_area.get("material") or {}).get("textures") or []) if base_area else {}
                diff_keys = [k for k in ("AlbedoMap", "NormalMap", "RoughnessMap", "MaterialMap", "PaintMaskMap", "GlowMap") if stmap.get(k) != base_tmap.get(k)]
                ov = {}
                if diff_keys:
                    ov["textures"] = build_area_textures(idx, stmap, tex_dir, f"{sid}_s{smeta['skin_id']}_a{a_idx}", max_tex, tc, tex_cache)
                if base_area and sk_kind != shader_kind_from_uri((base_area.get("material") or {}).get("effectURI", "")):
                    ov["shader"] = sk_kind
                if ov:
                    ov["area_index"] = a_idx
                    area_overrides.append(ov)

            skin_obj = {
                "schema_version": 1,
                "id": skin_slug,
                "name": smeta["internal_name"],
                "kind": "first_party",
                "skin_id": smeta["skin_id"],
                "skin_material_id": smeta["skin_material_id"],
                "material_set_id": smeta["material_set_id"],
                "ship_ids": [sid],
                "dna": smeta["dna"],
                "blend_mode": blend_mode_from_options(s_primary.get("options")),
                "general_data": [round(float(x), 5) for x in (svp.get("GeneralData") or base_vp.get("GeneralData") or [1, 1, 0, 0])[:4]],
                "glow_color": [round(float(x), 5) for x in (svp.get("GeneralGlowColor") or [1, 1, 1, 1])[:4]],
                "heat_glow_color": [round(float(x), 5) for x in (svp.get("GeneralHeatGlowColor") or [0, 0, 0, 1])[:4]],
                "materials": extract_mtl_slots(svp),
                "patterns": skin_pats,
            }
            if area_overrides:
                skin_obj["area_overrides"] = area_overrides
            sp = os.path.join(skins_dir, f"{skin_slug}.json")
            with open(sp, "w", encoding="utf-8", newline="\n") as f:
                json.dump(skin_obj, f, ensure_ascii=False, indent=2)
                f.write("\n")
            skin_entries.append({"id": skin_slug, "name": smeta["internal_name"], "skin_id": smeta["skin_id"], "path": to_res_path(sp)})

        ship_json["skins"] = skin_entries
        ship_json_path = os.path.join(ship_dir, "ship.json")
        with open(ship_json_path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(ship_json, f, ensure_ascii=False, indent=2)
            f.write("\n")
        catalog["ships"][sid] = {
            "id": sid,
            "type_id": info["type_id"],
            "faction_id": faction_id,
            "path": to_res_path(ship_json_path),
            "skin_count": len(skin_entries),
        }
        print(f"[ship] {sid}: {gr2['bytes']//1024} KB glb, {len(areas_out)} areas, {len(skin_entries)} skins, dims={dims}")

    cat_path = os.path.join(SOF_SHIPS_DIR, "_shared", "catalog.json")
    with open(cat_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"[done] exported {len(ship_ids)} ship(s) -> {SOF_SHIPS_DIR}")


def main():
    ap = argparse.ArgumentParser(description="Export EVE SOF ships & 1P/SKINR skins to Godot native assets.")
    ap.add_argument("--ships", default="", help="Comma-separated ship IDs (e.g. abaddon,caracal,tristan,rifter)")
    ap.add_argument("--all", action="store_true", help="Export all ships in _ship_manifest.json (fallback _typeids.json)")
    ap.add_argument("--shared-only", action="store_true", help="Only export shared material/pattern catalog")
    ap.add_argument("--max-tex-size", type=int, default=1024, help="Max texture dimension for hull maps (default 1024)")
    ap.add_argument("--max-pattern-size", type=int, default=512, help="Max texture dimension for pattern masks (default 512)")
    ap.add_argument("--max-skins", type=int, default=6, help="Max 1P skins per ship (-1 = all, 0 = none)")
    ap.add_argument("--max-skinr-patterns", type=int, default=24, help="Max published SKINR patterns to export (-1 = all)")
    args = ap.parse_args()
    if not args.shared_only and not args.all and not args.ships:
        ap.error("Specify --ships, --all, or --shared-only")
    ids = [] if (args.all or args.shared_only) else [s.strip() for s in args.ships.split(",") if s.strip()]
    export_ships(ids, args.max_tex_size, args.max_pattern_size, args.max_skins, args.max_skinr_patterns, args.shared_only)


if __name__ == "__main__":
    main()
