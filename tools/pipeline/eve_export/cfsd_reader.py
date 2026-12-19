# -*- coding: utf-8 -*-
"""EVE Serenity 24.01 (3557205) ResFileIndex 与 cFSD 二进制表读取器（纯 Python 标准库）。

忠实移植自 GrassRootAI:
  - include/System/NativeCFSD.h
  - src/SpaceV2/Resources/OriginalTypeGraphicSource.cpp
  - src/SpaceV2/Scene/Native/ShipCosmetics/ShipCosmeticsStaticData.cpp
  - include/SpaceV2/Scene/Native/PaperDoll/PaperDollCFSD.h
"""
import json
import os
import sqlite3
import struct


def normalize_res_uri(uri: str) -> str:
    s = uri.strip().replace("\\", "/")
    while s.lower().startswith("res://"):
        s = "res:/" + s[6:]
    if not s.lower().startswith("res:/"):
        raise ValueError(f"Expected res:/ URI, got: {uri!r}")
    parts = []
    for p in s[5:].split("/"):
        if p == "..":
            if parts:
                parts.pop()
        elif p and p != ".":
            parts.append(p.lower())
    return "res:/" + "/".join(parts)


class ResFileIndex:
    """读取 serenity/resfileindex_{prefetch,,Windows}.txt 并映射到 ResFiles/。"""

    def __init__(self, assets_root: str):
        self.assets_root = assets_root
        self.cache_root = os.path.join(assets_root, "ResFiles")
        self.entries = {}  # canonical_uri -> (cache_rel, md5, size)
        self.index_files = []
        for sub in ("serenity", "tq"):
            cands = [
                os.path.join(assets_root, sub, "resfileindex_prefetch.txt"),
                os.path.join(assets_root, sub, "resfileindex.txt"),
                os.path.join(assets_root, sub, "resfileindex_Windows.txt"),
            ]
            found = [p for p in cands if os.path.isfile(p)]
            if found:
                self.index_files = found
                break
        if not self.index_files:
            raise FileNotFoundError(f"No resfileindex*.txt found under {assets_root}")
        for idx_path in self.index_files:
            with open(idx_path, "r", encoding="utf-8", errors="replace") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    parts = line.split(",")
                    if len(parts) < 4:
                        continue
                    uri = normalize_res_uri(parts[0])
                    self.entries[uri] = (parts[1], parts[2].lower(), int(parts[3]))

    def exists(self, uri: str) -> bool:
        try:
            k = normalize_res_uri(uri)
        except ValueError:
            return False
        info = self.entries.get(k)
        return bool(info and os.path.isfile(os.path.join(self.cache_root, *info[0].split("/"))))

    def resolve(self, uri: str) -> str:
        k = normalize_res_uri(uri)
        info = self.entries.get(k)
        if not info:
            raise FileNotFoundError(f"Resource not indexed: {uri}")
        p = os.path.join(self.cache_root, *info[0].split("/"))
        if not os.path.isfile(p):
            raise FileNotFoundError(f"Resource missing on disk: {uri} -> {p}")
        return p

    def read(self, uri: str) -> bytes:
        with open(self.resolve(uri), "rb") as f:
            return f.read()

    def iter_prefix(self, prefix: str):
        p = normalize_res_uri(prefix)
        if not p.endswith("/"):
            p += "/"
        for k in self.entries:
            if k.startswith(p):
                yield k


class CFSDReader:
    """NativeCFSD::Reader 精确端口。"""

    def __init__(self, data: bytes):
        self.data = data

    def u8(self, p: int) -> int:
        return self.data[p]

    def u32(self, p: int) -> int:
        return struct.unpack_from("<I", self.data, p)[0]

    def i32(self, p: int) -> int:
        return struct.unpack_from("<i", self.data, p)[0]

    def u64(self, p: int) -> int:
        return struct.unpack_from("<Q", self.data, p)[0]

    def f64(self, p: int) -> float:
        return struct.unpack_from("<d", self.data, p)[0]

    def ptr(self, field: int) -> int:
        return 32 + self.u64(field)

    def validate(self, s0: int, s1: int, label: str = ""):
        if self.u64(0) != s0 or self.u64(8) != s1 or self.u64(24) != len(self.data) - 32:
            raise ValueError(
                f"cFSD schema/size mismatch ({label}): "
                f"got ({hex(self.u64(0))}, {hex(self.u64(8))}) expected ({hex(s0)}, {hex(s1)})"
            )

    def text(self, field: int) -> str:
        p = self.ptr(field)
        n = self.u64(p - 8)
        return self.data[p : p + n].decode("utf-8", errors="replace")

    def strings(self, field: int):
        p = self.ptr(field)
        n = self.u64(p - 8)
        return [self.text(p + i * 8) for i in range(n)]

    def i32_list(self, field: int):
        p = self.ptr(field)
        n = self.u64(p - 8)
        return [self.i32(p + i * 4) for i in range(n)]

    def find(self, key: int, stride: int, value_offset: int = 8) -> int:
        buckets = self.ptr(32)
        count = self.u64(48)
        entries = self.ptr(buckets + ((key & 0xFFFFFFFF) % count) * 8)
        n = self.u64(entries - 8)
        for i in range(n):
            p = entries + i * stride
            if self.u32(p) == (key & 0xFFFFFFFF):
                return p + value_offset
        return 0

    def iter_root(self, stride: int, value_offset: int = 8):
        buckets = self.ptr(32)
        count = self.u64(48)
        for b in range(count):
            entries = self.ptr(buckets + b * 8)
            n = self.u64(entries - 8)
            for i in range(n):
                p = entries + i * stride
                yield self.i32(p), p + value_offset


class TypeGraphicSource:
    """解析 types / groups / categories / graphicIDs / graphicMaterialSets。"""

    def __init__(self, idx: ResFileIndex):
        self.types = CFSDReader(idx.read("res:/staticdata/types.fsdbinary"))
        self.types.validate(0x4B861541F6D0254F, 0x58179CA08DF5C4D8, "types")
        self.groups = CFSDReader(idx.read("res:/staticdata/groups.fsdbinary"))
        self.groups.validate(0xF00C70975A732E12, 0x433606163DCE6A46, "groups")
        self.categories = CFSDReader(idx.read("res:/staticdata/categories.fsdbinary"))
        self.categories.validate(0x3E50D9A3DB77DEC5, 0x7AD45DC178639BB6, "categories")
        self.graphics = CFSDReader(idx.read("res:/staticdata/graphicIDs.fsdbinary"))
        self.graphics.validate(0xFBDAC5A9A509E464, 0xE518F3EF7E283764, "graphicIDs")
        self.material_sets = CFSDReader(idx.read("res:/staticdata/graphicMaterialSets.fsdbinary"))
        self.material_sets.validate(0x9F8429EAE014BED4, 0x66419F7BB10C7711, "graphicMaterialSets")

    def resolve_type(self, type_id: int, material_set_id: int = None, graphic_id: int = None) -> dict:
        t = self.types.find(type_id, 152)
        if not t:
            raise KeyError(f"typeID {type_id} not found")
        t_flags = self.types.u32(t + 140)
        group_id = self.types.i32(t + 76)
        g_row = self.groups.find(group_id, 32, 4)
        cat_id = self.groups.i32(g_row) if g_row else 0
        cat_row = self.categories.find(cat_id, 40) if cat_id else 0
        sof_build_class = None
        if cat_row and (self.categories.u32(cat_row + 24) & 2):
            sof_build_class = self.categories.text(cat_row)
        faction_id = None
        if (t_flags & 0x20) and self.types.u32(t + 68) <= 1:
            faction_id = self.types.i32(t + 64)
        race_id = self.types.i32(t + 108) if (t_flags & 0x40000) else None
        radius = self.types.f64(t + 40) if (t_flags & 0x80000) else None
        out = {
            "type_id": type_id,
            "group_id": group_id,
            "category_id": cat_id,
            "faction_id": faction_id,
            "race_id": race_id,
            "radius": radius,
            "graphic_id": None,
            "material_set_id": material_set_id,
            "dna": None,
        }
        if not (t_flags & 64) and graphic_id is None:
            return out
        gid = graphic_id if graphic_id is not None else self.types.i32(t + 72)
        out["graphic_id"] = gid
        gr = self.graphics.find(gid, 160)
        if not gr:
            return out
        gf = self.graphics.u32(gr + 148)
        opt = lambda bit, off: self.graphics.text(gr + off) if (gf & bit) else ""
        fac = opt(0x200, 56)
        hull = opt(0x400, 64)
        race = opt(0x2000, 80)
        layouts = self.graphics.strings(gr + 72) if (gf & 0x800) else []
        out["sof_hull"] = hull
        out["sof_faction"] = fac
        out["sof_race"] = race
        if material_set_id is None and (gf & 0x1000):
            material_set_id = self.graphics.i32(gr + 144)
        out["material_set_id"] = material_set_id
        if not hull or not fac or not race:
            return out
        addition = []
        if material_set_id is not None:
            ms = self.material_sets.find(material_set_id, 168)
            if ms:
                mm = self.material_sets.u32(ms + 152)
                txt = lambda bit, off, fb: (self.material_sets.text(ms + off) or fb) if (mm & bit) else fb
                fac = txt(0x1000, 64, fac)
                addition.append(
                    "material?"
                    + ";".join([
                        txt(0x80, 24, "none"),
                        txt(0x100, 32, "none"),
                        txt(0x200, 40, "none"),
                        txt(0x400, 48, "none"),
                    ])
                )
                ins = txt(0x800, 56, "")
                if ins:
                    addition.append("respathinsert?" + ins)
                pat = txt(0x2000, 72, "")
                if pat:
                    addition.append(f"pattern?{pat};{txt(0x10, 0, 'none')};{txt(0x20, 8, 'none')}")
        if layouts:
            addition.append("layout?" + ";".join(layouts))
        if sof_build_class:
            addition.append("class?" + sof_build_class)
        dna = f"{hull}:{fac}:{race}"
        if addition:
            dna += ":" + ":".join(addition)
        out["dna"] = dna
        return out


def iter_fsd_lite_sqlite(path: str):
    """读取 skins.static / skinmaterials.static SQLite cache表。"""
    con = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    try:
        cur = con.execute("SELECT key, value FROM cache")
        for k, v in cur:
            if isinstance(v, bytes):
                v = v.decode("utf-8", errors="replace")
            try:
                yield k, json.loads(v)
            except Exception:
                continue
    finally:
        con.close()


def load_first_party_skins(idx: ResFileIndex):
    """返回 (skins_by_ship_type, skin_materials_by_id)。"""
    mats = {}
    for _, row in iter_fsd_lite_sqlite(idx.resolve("res:/staticdata/skinmaterials.static")):
        if isinstance(row, dict) and row.get("skinMaterialID"):
            mats[int(row["skinMaterialID"])] = row
    by_ship = {}
    for _, row in iter_fsd_lite_sqlite(idx.resolve("res:/staticdata/skins.static")):
        if not isinstance(row, dict) or not row.get("skinID"):
            continue
        if row.get("isStructureSkin"):
            continue
        for tid in row.get("types") or []:
            by_ship.setdefault(int(tid), []).append(row)
    return by_ship, mats


def load_skinr_components(idx: ResFileIndex):
    """读取 ship_skin_design_components.fsdbinary 与 post_process hex 颜色。"""
    hex_colors = {}
    pp = CFSDReader(idx.read("res:/staticdata/ship_skin_design_components_post_process.fsdbinary"))
    pp.validate(0x1572EEEDEF6F7F88, 0x3D1A7309DBF478C1, "post_process")
    for cid, v in pp.iter_root(16, 8):
        hex_colors[cid] = pp.text(v)

    comps = CFSDReader(idx.read("res:/staticdata/ship_skin_design_components.fsdbinary"))
    comps.validate(0xE6BAE01B43B91B7D, 0xEFD05DA24F76E457, "components")
    cat_names = {1: "material", 2: "pattern", 3: "metallic"}
    out = []
    for cid, v in comps.iter_root(112, 8):
        flags = comps.u32(v + 0x60)
        cat = comps.i32(v + 0x40)
        out.append({
            "component_id": cid,
            "internal_name": comps.text(v + 0x20),
            "category": cat_names.get(cat, str(cat)),
            "finish": comps.text(v + 0x10),
            "projection_u": (comps.text(v + 0x28) or "Clamp").lower(),
            "projection_v": (comps.text(v + 0x30) or "Clamp").lower(),
            "resource_path": comps.text(v + 0x38),
            "hex_color": hex_colors.get(cid, ""),
            "published": bool((flags & 4) and comps.u8(v + 0x5C)),
            "rarity": comps.i32(v + 0x50),
        })
    out.sort(key=lambda x: x["component_id"])
    return out


def load_paperdoll_static(idx: ResFileIndex):
    """读取 character_resources.fsdbinary 与 character_modifierlocations.fsdbinary。"""
    locs = {}
    lr = CFSDReader(idx.read("res:/staticdata/character_modifierlocations.fsdbinary"))
    lr.validate(0x6EDF7A135DE44E1D, 0xDF91B04A949F50B7, "modifierlocations")
    for lid, v in lr.iter_root(24, 8):
        locs[lid] = {
            "id": lid,
            "modifier_key": lr.text(v + 0).lower(),
            "variation_key": lr.text(v + 8).lower(),
        }

    resources = []
    cr = CFSDReader(idx.read("res:/staticdata/character_resources.fsdbinary"))
    cr.validate(0x1AA57D997C86DFFC, 0x72F14BF67DF22045, "character_resources")
    for rid, v in cr.iter_root(56, 8):
        mask = cr.u32(v + 40)
        rec = {
            "resource_id": rid,
            "res_path": cr.text(v + 8).lower(),
            "gender": ("male" if cr.u8(v + 37) == 1 else "female") if (mask & 0x40) else None,
            "clothing_rule_exception": bool((mask & 0x10) and cr.u8(v + 36)),
        }
        if mask & 0x01:
            rec["also_covers"] = cr.i32(v + 16)
        if mask & 0x02:
            rec["also_covers2"] = cr.i32(v + 20)
        if mask & 0x04:
            rec["removes"] = cr.i32(v + 24)
        if mask & 0x08:
            rec["removes2"] = cr.i32(v + 28)
        if mask & 0x80:
            rec["type_id"] = cr.i32(v + 32)
        resources.append(rec)
    return locs, resources
