# -*- coding: utf-8 -*-
"""EVE 原创舰船皮肤 DCC 美术创作包拆包（unpack）与回灌（pack）工具。

支持 Blender / Substance 3D Painter / Photoshop / Krita 等标准 DCC 工具链，
同时兼容 EVE 原版 4 槽 Spec-Gloss（`sof_4slot`）与全彩 Metal-Rough PBR（`full_pbr`）。

用法示例：
  # 拆出美术包（含 hull.glb、拆分后的 RMPG 四通道、UV 线框参考、材质分区图、Blender 启动脚本）
  python tools/pipeline/eve_export/skin_kit.py unpack `
    --ship abaddon --base-skin 2180_abaddon_blood_raiders --out .pipeline_work/my_skin_kit

  # 回灌进工程（默认写入 assets/sof_ships/<ship>/skins/<id>.json 与 textures/custom_<id>/）
  python tools/pipeline/eve_export/skin_kit.py pack `
    --kit .pipeline_work/my_skin_kit --id custom_my_skin

  # 回灌到任意独立目录（使用相对路径，便于测试或外部分发）
  python tools/pipeline/eve_export/skin_kit.py pack `
    --kit .pipeline_work/my_skin_kit --id custom_my_skin --out-dir .pipeline_work/packed_skin
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))
sys.path.insert(0, _HERE)
from _paths import ROOT, SOF_SHIPS_DIR  # noqa: E402
from validate_custom_assets import validate_ship_skin  # noqa: E402

ID_RE = re.compile(r"^[a-zA-Z0-9_.-]+$")
IMAGE_EXTS = (".png", ".jpg", ".jpeg", ".webp", ".tga")

RMPG_SPLIT_FILES = (
    ("rmpg_r_roughness.png", 255),
    ("rmpg_g_material_id.png", 0),
    ("rmpg_b_paint_mask.png", 0),
    ("rmpg_a_glow.png", 0),
)

ORM_SPLIT_FILES = (
    ("ao.png", 255),
    ("roughness.png", 128),
    ("metallic.png", 0),
)

# glTF 2.0 componentType -> (struct_fmt, byte_size)
_GLTF_COMP = {
    5120: ("b", 1),
    5121: ("B", 1),
    5122: ("h", 2),
    5123: ("H", 2),
    5125: ("I", 4),
    5126: ("f", 4),
}
_GLTF_COUNT = {
    "SCALAR": 1,
    "VEC2": 2,
    "VEC3": 3,
    "VEC4": 4,
    "MAT2": 4,
    "MAT3": 9,
    "MAT4": 16,
}


def res_to_disk(res_path):
    """将 `res://...` 转为本机绝对路径；非 `res://` 原样返回。"""
    if not res_path:
        return ""
    p = str(res_path).replace("\\", "/")
    if p.startswith("res://"):
        return os.path.join(ROOT, *p[6:].split("/"))
    return res_path


def disk_to_res(disk_path):
    """将位于仓库 ROOT 内的绝对路径转为 `res://...`；否则抛 ValueError。"""
    rel = os.path.relpath(os.path.abspath(disk_path), os.path.abspath(ROOT))
    if rel.startswith(".."):
        raise ValueError(f"路径不在仓库根目录内: {disk_path}")
    return "res://" + rel.replace("\\", "/")


def sha1_file(path):
    h = hashlib.sha1()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def save_json(path, data):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def _load_ship_def(ship_id):
    p = os.path.join(SOF_SHIPS_DIR, ship_id, "ship.json")
    if not os.path.isfile(p):
        raise SystemExit(f"✗ 找不到已导出的 SOF 舰船：{p}")
    return load_json(p)


def _find_skin_json(ship_id, base_skin):
    if not base_skin or base_skin == "default":
        return None
    if os.path.isfile(base_skin):
        return base_skin
    skins_dir = os.path.join(SOF_SHIPS_DIR, ship_id, "skins")
    cand = os.path.join(skins_dir, base_skin if base_skin.endswith(".json") else base_skin + ".json")
    if os.path.isfile(cand):
        return cand
    if os.path.isdir(skins_dir):
        for fn in sorted(os.listdir(skins_dir)):
            if not fn.endswith(".json"):
                continue
            fp = os.path.join(skins_dir, fn)
            try:
                d = load_json(fp)
            except Exception:
                continue
            if str(d.get("id", "")) == base_skin or str(d.get("skin_id", "")) == base_skin:
                return fp
    raise SystemExit(f"✗ 找不到基础皮肤 '{base_skin}'（舰船 {ship_id}）")


def _select_area(ship_def, area_index):
    areas = ship_def.get("areas", [])
    for a in areas:
        if int(a.get("area_index", -1)) == area_index:
            return a
    if areas:
        return areas[0]
    raise SystemExit("✗ ship.json 中没有任何 areas 定义")


def _related_hull_areas(ship_def, target_area):
    """找出与目标 area 共享同一张 base `rmpg` 的所有非玻璃/非油膜船体区域。"""
    base_rmpg = (target_area.get("textures") or {}).get("rmpg", "")
    out = []
    for a in ship_def.get("areas", []):
        sh = str(a.get("shader", "quad"))
        if sh in ("quad_glass", "quad_oil"):
            continue
        rmpg = (a.get("textures") or {}).get("rmpg", "")
        if base_rmpg and rmpg == base_rmpg:
            out.append(int(a.get("area_index", 0)))
    t_idx = int(target_area.get("area_index", 0))
    if t_idx not in out:
        out.insert(0, t_idx)
    return sorted(set(out))


def _read_gltf_accessor(gltf, bin_data, acc_idx):
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    fmt_c, c_size = _GLTF_COMP[acc["componentType"]]
    n_comp = _GLTF_COUNT[acc["type"]]
    count = acc["count"]
    elem_size = c_size * n_comp
    stride = bv.get("byteStride") or elem_size
    offset = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    fmt = "<" + fmt_c * n_comp
    if stride == elem_size:
        raw = struct.unpack_from("<" + fmt_c * (count * n_comp), bin_data, offset)
        arr = np.asarray(raw, dtype=np.float32 if fmt_c == "f" else np.int64)
        return arr.reshape((count, n_comp)) if n_comp > 1 else arr
    rows = [struct.unpack_from(fmt, bin_data, offset + i * stride) for i in range(count)]
    arr = np.asarray(rows, dtype=np.float32 if fmt_c == "f" else np.int64)
    return arr if n_comp > 1 else arr.reshape((count,))


def render_uv_wireframe(glb_path, out_path, size=(2048, 2048)):
    """解析 GLB 中的 `TEXCOORD_0` 与三角面索引，绘制透明 UV 线框参考图（支持非方形宽高比）。"""
    if isinstance(size, int):
        w, h = size, size
    else:
        w, h = int(size[0]), int(size[1])
    with open(glb_path, "rb") as f:
        data = f.read()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"无效 GLB 文件: {glb_path}")
    pos = 12
    gltf = None
    bin_data = b""
    while pos + 8 <= len(data):
        clen, ctype = struct.unpack_from("<II", data, pos)
        pos += 8
        chunk = data[pos : pos + clen]
        pos += clen
        if ctype == 0x4E4F534A:  # JSON
            gltf = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:  # BIN
            bin_data = chunk
    if gltf is None:
        raise ValueError(f"GLB 缺少 JSON chunk: {glb_path}")

    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    palette = [
        (0, 235, 255, 190),
        (255, 200, 60, 175),
        (120, 255, 140, 175),
        (255, 110, 200, 175),
    ]
    scale_x = float(w - 1)
    scale_y = float(h - 1)
    tri_total = 0
    for mesh in gltf.get("meshes", []):
        for pi, prim in enumerate(mesh.get("primitives", [])):
            attrs = prim.get("attributes", {})
            if "TEXCOORD_0" not in attrs:
                continue
            mode = prim.get("mode", 4)
            if mode != 4:  # TRIANGLES
                continue
            uvs = _read_gltf_accessor(gltf, bin_data, attrs["TEXCOORD_0"])
            if "indices" in prim:
                idx = _read_gltf_accessor(gltf, bin_data, prim["indices"])
            else:
                idx = np.arange(len(uvs), dtype=np.int64)
            n_tri = len(idx) // 3
            tri_total += n_tri
            col = palette[pi % len(palette)]
            xs = (uvs[:, 0] * scale_x).tolist()
            ys = (uvs[:, 1] * scale_y).tolist()
            idx_l = idx.tolist()
            for t in range(0, n_tri * 3, 3):
                a, b, c = idx_l[t], idx_l[t + 1], idx_l[t + 2]
                draw.line(
                    [(xs[a], ys[a]), (xs[b], ys[b]), (xs[c], ys[c]), (xs[a], ys[a])],
                    fill=col,
                    width=1,
                )
    img.save(out_path, "PNG")
    return tri_total


def render_material_slot_ref(mat_g_arr, out_path):
    """按 `sof_material_weights`（0, 1/3, 2/3, 1）生成 4 槽材质着色参考图。"""
    m = mat_g_arr.astype(np.float32) / 255.0
    centers = np.array([0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0], dtype=np.float32)
    w = np.clip(1.031915 - np.abs(m[..., None] - centers) * 3.191489, 0.0, 1.0)
    w_sum = np.maximum(w.sum(axis=-1, keepdims=True), 1e-6)
    w = w / w_sum
    # Mtl1=红, Mtl2=绿, Mtl3=蓝, Mtl4=黄
    colors = np.array(
        [
            [235, 65, 65],
            [65, 220, 95],
            [70, 135, 250],
            [250, 215, 55],
        ],
        dtype=np.float32,
    )
    rgb = np.clip(w @ colors, 0, 255).astype(np.uint8)
    Image.fromarray(rgb).save(out_path, "PNG")


def _read_channel_gray(path, target_size=None, nearest=False):
    im = Image.open(path)
    if im.mode == "L":
        ch = im
    elif im.mode == "LA":
        ch = im.split()[0]
    else:
        # 取 R 通道而非转 luminance，避免 MaterialMap 数值偏移
        ch = im.convert("RGB").split()[0]
    if target_size is not None and ch.size != target_size:
        resample = Image.Resampling.NEAREST if nearest else Image.Resampling.BILINEAR
        ch = ch.resize(target_size, resample)
    return ch


def _clamp_size(w, h, max_dim):
    if max_dim and max(w, h) > max_dim:
        s = float(max_dim) / float(max(w, h))
        return max(1, int(round(w * s))), max(1, int(round(h * s)))
    return w, h


def _resize_image_if_needed(src_path, dst_path, max_dim):
    im = Image.open(src_path)
    nw, nh = _clamp_size(im.width, im.height, max_dim)
    if (nw, nh) == (im.width, im.height) and src_path.lower().endswith(".png"):
        shutil.copy2(src_path, dst_path)
        return
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    im.save(dst_path, "PNG")


def _pack_channels_to_png(tex_dir, spec, out_path, max_dim, mode="RGBA", nearest_indices=()):
    """将多张单通道 PNG 合并为 RGBA/RGB PNG；若一张都不存在返回 False。"""
    loaded = []
    max_w, max_h = 0, 0
    found_any = False
    for fn, default_val in spec:
        fp = os.path.join(tex_dir, fn)
        if os.path.isfile(fp):
            with Image.open(fp) as im:
                max_w = max(max_w, im.width)
                max_h = max(max_h, im.height)
            loaded.append((fp, default_val))
            found_any = True
        else:
            loaded.append((None, default_val))
    if not found_any:
        return False
    tw, th = _clamp_size(max_w, max_h, max_dim)
    bands = []
    for idx, (fp, default_val) in enumerate(loaded):
        if fp is not None:
            bands.append(_read_channel_gray(fp, (tw, th), nearest=(idx in nearest_indices)))
        else:
            bands.append(Image.new("L", (tw, th), int(default_val)))
    Image.merge(mode, bands).save(out_path, "PNG")
    return True


def _write_readme_artist(path, ship_id, base_skin, area_indices):
    areas_str = ", ".join(str(i) for i in area_indices)
    text = f"""# EVE 原创舰船皮肤美术创作包 — `{ship_id}`

- 舰船 ID：`{ship_id}`
- 基础皮肤：`{base_skin or "default"}`
- 关联船体区域（`area_index`）：`{areas_str}`（共享同一张主 `RMPG` 贴图）

## 目录说明

- `hull.glb`：舰船原始米制网格（`+Y` 朝上、`+Z` 舰艏）。直接拖入 Blender 或 Substance 3D Painter。
- `skin.meta.json`：皮肤配方（4 槽材质、自发光颜色/强度、`pbr_mode`、模板/自定义 `shader_override`、`shader_params`、`patterns`、`attachments`）。
- `open_in_blender.py`：一键导入脚本（`blender --python open_in_blender.py` 或在 Blender Scripting 页运行）。
- `ref_uv_wireframe.png`：透明 UV 线框叠加参考图。
- `ref_material_slots.png`：4 槽材质分区着色参考图（**红=Mtl1，绿=Mtl2，蓝=Mtl3，黄=Mtl4**）。
- `textures/`：
  - `albedo.png`：基础色 / 细节明暗（sRGB）。
  - `normal.png`：切线空间法线（**线性 DirectX RG 约定**，无需翻转 Y）。
  - `dirt.png`：灰尘/做旧遮罩（`R` 通道，线性）。
  - `rmpg_r_roughness.png`：`R` 通道 — 光泽度乘子（默认 255 = 1.0）。
  - `rmpg_g_material_id.png`：`G` 通道 — 4 槽材质分区（`0=Mtl1, 85=Mtl2, 170=Mtl3, 255=Mtl4`）。
  - `rmpg_b_paint_mask.png`：`B` 通道 — 漆面覆盖遮罩（255 = 全吃涂装，0 = 保留原 `albedo`）。
  - `rmpg_a_glow.png`：`A` 通道 — 单色自发光遮罩（着以 `skin.meta.json` 的 `glow_color`）。

## 两种创作模式

### 模式 A：EVE 原版 4 槽 Spec-Gloss（`"pbr_mode": "sof_4slot"`，默认）
- 适合保留 EVE 细腻金属质感、并用 `skin.meta.json` 搭配 4 套内置特效 Shader（`iridescent` / `pulse_flow` / `galactic` / `hologram`）。
- 可自由编辑 `rmpg_r/g/b/a.png`、`albedo.png`、`normal.png`、`dirt.png`。
- 注意：不要在 `textures/` 里放旧版 `rmpg.png`，除非你想直接由自己打包的 `rmpg.png` 覆盖 4 张拆分灰度图。

### 模式 B：全彩 PBR Metal-Rough（`"pbr_mode": "full_pbr"`）
- 适合在 Substance 3D Painter / Blender 中完全自由手绘彩绘、痛船、全彩灯带与复杂金属度。
- 将 `skin.meta.json` 中的 `"pbr_mode"` 改为 `"full_pbr"`。
- 在 `textures/` 中放入：
  - `albedo.png`（全彩 BaseColor，sRGB）
  - `orm.png`（`R=AO, G=Roughness, B=Metallic`，线性），**或**分别放入 `ao.png`、`roughness.png`、`metallic.png`（预览与 `pack` 会自动合并）
  - `emissive_rgb.png`（可选，全彩 RGB 自发光，sRGB；使用时建议将 `glow_color` 设为 `[1, 1, 1, 1]` 并用 `glow_intensity` 控亮度，避免叠加染色）

## 实时热重载预览（无需先 pack）

1. 在 Godot 4.7 中运行 `res://scenes/dev/sof_ship_preview.tscn`，切换到 `{ship_id}`。
2. 在左侧面板 **DCC Kit 热重载** 栏填入本目录路径（或点 `浏览`），勾选 `自动热重载` 后点 `加载 Kit`。
3. 每次在 PS / SP / Blender 保存贴图、修改 `skin.meta.json` 或保存自定义 `.gdshader`，约 `0.8s` 内自动刷新（未改动的贴图不会被重复覆盖）。

## 回灌打包进仓库

```powershell
python tools/pipeline/eve_export/skin_kit.py pack --kit "<本目录>" --id custom_{ship_id}_my_skin
```

回灌会自动：
- 把 `rmpg_r/g/b/a.png` 合并为 `rmpg.png`（若存在 `ao/roughness/metallic.png` 也会合并为 `orm.png`）；
- 用 SHA-1 对比基础贴图，**仅复制真正被修改过的贴图**，避免仓库冗余；
- 写出 `assets/sof_ships/{ship_id}/skins/<id>.json` 并执行 `validate_custom_assets.py` 校验。
"""
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def _write_blender_script(path, ship_id):
    code = f"""# -*- coding: utf-8 -*-
\"\"\"Blender 一键导入脚本：加载 {ship_id} 船体与本 Kit 贴图。
用法：blender --python open_in_blender.py
\"\"\"
import os
import bpy

KIT_DIR = os.path.dirname(os.path.abspath(__file__))
GLB_PATH = os.path.join(KIT_DIR, "hull.glb")
TEX_DIR = os.path.join(KIT_DIR, "textures")


def _load_img(name, colorspace="Non-Color"):
    fp = os.path.join(TEX_DIR, name)
    if not os.path.isfile(fp):
        return None
    img = bpy.data.images.load(fp, check_existing=True)
    img.colorspace_settings.name = colorspace
    try:
        img.filepath = bpy.path.relpath(fp, start=KIT_DIR)
    except ValueError:
        pass
    return img


def main():
    bpy.ops.import_scene.gltf(filepath=GLB_PATH)
    mat = bpy.data.materials.new(name="{ship_id}_SkinKit_Preview")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb = _load_img("albedo.png", "sRGB")
    if alb:
        n_alb = nt.nodes.new("ShaderNodeTexImage")
        n_alb.image = alb
        n_alb.location = (-280, 260)
        nt.links.new(n_alb.outputs["Color"], bsdf.inputs["Base Color"])

    nrm = _load_img("normal.png", "Non-Color")
    if nrm:
        n_nrm = nt.nodes.new("ShaderNodeTexImage")
        n_nrm.image = nrm
        n_nrm.location = (-560, -220)
        # EVE 法线为 DirectX 约定，Blender 为 OpenGL，预览时反转 G 通道
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-300, -220)
        inv = nt.nodes.new("ShaderNodeMath")
        inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1.0
        inv.location = (-130, -260)
        comb = nt.nodes.new("ShaderNodeCombineColor")
        comb.location = (20, -220)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (20, -40)
        nt.links.new(n_nrm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Red"], comb.inputs["Red"])
        nt.links.new(sep.outputs["Green"], inv.inputs[1])
        nt.links.new(inv.outputs["Value"], comb.inputs["Green"])
        comb.inputs["Blue"].default_value = 1.0
        nt.links.new(comb.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    em_img = _load_img("emissive_rgb.png", "sRGB") or _load_img("emissive.png", "sRGB")
    em_is_mask = False
    if em_img is None:
        em_img = _load_img("rmpg_a_glow.png", "Non-Color")
        em_is_mask = True
    if em_img:
        n_em = nt.nodes.new("ShaderNodeTexImage")
        n_em.image = em_img
        n_em.location = (-280, -20)
        em_in = bsdf.inputs.get("Emission Color") or bsdf.inputs.get("Emission")
        if em_in is not None:
            nt.links.new(n_em.outputs["Color"], em_in)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 1.5 if not em_is_mask else 2.5

    for obj in bpy.context.selected_objects:
        if obj.type == "MESH":
            if obj.data.materials:
                for i in range(len(obj.data.materials)):
                    obj.data.materials[i] = mat
            else:
                obj.data.materials.append(mat)
    print("[SkinKit] 已导入 {ship_id}，材质:", mat.name)


if __name__ == "__main__":
    main()
"""
    with open(path, "w", encoding="utf-8") as f:
        f.write(code)


def cmd_unpack(args):
    ship_id = args.ship.strip()
    ship_def = _load_ship_def(ship_id)
    area = _select_area(ship_def, args.area)
    area_idx = int(area.get("area_index", 0))
    related_areas = _related_hull_areas(ship_def, area)

    base_skin_data = None
    if args.base_skin:
        sp = _find_skin_json(ship_id, args.base_skin)
        if sp:
            base_skin_data = load_json(sp)

    out_dir = os.path.abspath(args.out)
    tex_out = os.path.join(out_dir, "textures")
    os.makedirs(tex_out, exist_ok=True)

    # 1. 复制 hull.glb
    hull_src = res_to_disk(ship_def.get("hull_glb", ""))
    if not os.path.isfile(hull_src):
        raise SystemExit(f"✗ 找不到 hull.glb: {hull_src}")
    hull_dst = os.path.join(out_dir, "hull.glb")
    shutil.copy2(hull_src, hull_dst)

    # 2. 解析当前贴图（base_skin 的 area_override 优先）
    textures = dict(area.get("textures") or {})
    if base_skin_data:
        for ov in base_skin_data.get("area_overrides", []):
            if isinstance(ov, dict) and int(ov.get("area_index", -1)) == area_idx:
                for tk, tv in (ov.get("textures") or {}).items():
                    if tv:
                        textures[tk] = tv

    base_hashes = {}
    for key in ("albedo", "normal", "dirt"):
        src = res_to_disk(textures.get(key, ""))
        if src and os.path.isfile(src):
            dst = os.path.join(tex_out, f"{key}.png")
            shutil.copy2(src, dst)
            base_hashes[key] = sha1_file(src)

    # 复制 detail* / sails_detail* 供参考
    for key, val in textures.items():
        if key in ("albedo", "normal", "dirt", "rmpg"):
            continue
        if key.startswith(("detail", "sails_detail")):
            src = res_to_disk(val)
            if src and os.path.isfile(src):
                shutil.copy2(src, os.path.join(tex_out, f"{key}.png"))

    # 3. 拆分 RMPG 为 4 张 L8 灰度 PNG（不写出 rmpg.png，避免遮蔽热重载对拆分图的编辑）
    rmpg_src = res_to_disk(textures.get("rmpg", ""))
    if rmpg_src and os.path.isfile(rmpg_src):
        stale_rmpg = os.path.join(tex_out, "rmpg.png")
        if os.path.exists(stale_rmpg):
            os.remove(stale_rmpg)
        base_hashes["rmpg"] = sha1_file(rmpg_src)
        with Image.open(rmpg_src) as r_im:
            rgba = r_im.convert("RGBA")
            bands = rgba.split()
            for (fn, _), band in zip(RMPG_SPLIT_FILES, bands):
                band.save(os.path.join(tex_out, fn), "PNG")
            render_material_slot_ref(np.asarray(bands[1]), os.path.join(out_dir, "ref_material_slots.png"))
        # 同时记录回灌用规范化合并图 SHA-1，避免不同 zlib 压缩级别导致误判修改
        tmp_rmpg = os.path.join(tex_out, "_tmp_base_rmpg.png")
        _pack_channels_to_png(tex_out, RMPG_SPLIT_FILES, tmp_rmpg, 0, "RGBA", nearest_indices=(1,))
        base_hashes["rmpg_repacked"] = sha1_file(tmp_rmpg)
        os.remove(tmp_rmpg)

    # 4. 生成透明 UV 线框图（宽高比对齐主贴图，便于在 PS/Krita 直接叠层）
    ref_dim = None
    for cand in ("albedo.png", "rmpg_r_roughness.png"):
        cp = os.path.join(tex_out, cand)
        if os.path.isfile(cp):
            with Image.open(cp) as cim:
                ref_dim = cim.size
            break
    if ref_dim and ref_dim[0] > 0 and ref_dim[1] > 0:
        if ref_dim[0] >= ref_dim[1]:
            uv_w = args.uv_size
            uv_h = max(1, int(round(args.uv_size * float(ref_dim[1]) / float(ref_dim[0]))))
        else:
            uv_h = args.uv_size
            uv_w = max(1, int(round(args.uv_size * float(ref_dim[0]) / float(ref_dim[1]))))
    else:
        uv_w = uv_h = args.uv_size
    uv_tris = render_uv_wireframe(hull_dst, os.path.join(out_dir, "ref_uv_wireframe.png"), size=(uv_w, uv_h))

    # 5. 生成 skin.meta.json
    materials = dict(area.get("materials") or {})
    if base_skin_data and isinstance(base_skin_data.get("materials"), dict):
        materials.update(base_skin_data["materials"])
    glow_color = (base_skin_data or {}).get("glow_color") or area.get("glow_color") or [1.0, 1.0, 1.0, 1.0]
    if len(glow_color) == 3:
        glow_color = list(glow_color) + [1.0]
    general_data = (base_skin_data or {}).get("general_data") or area.get("general_data") or [1.0, 1.0, 0.0, 0.0]

    suggested_id = f"custom_{ship_id}_kit"
    meta = {
        "schema_version": 1,
        "id": suggested_id,
        "name": f"Custom {ship_id}",
        "kind": "custom",
        "ship_ids": [ship_id],
        "pbr_mode": (base_skin_data or {}).get("pbr_mode", "sof_4slot"),
        "shader_override": (base_skin_data or {}).get("shader_override", "standard"),
        "shader_params": dict((base_skin_data or {}).get("shader_params") or {}),
        "blend_mode": (base_skin_data or {}).get("blend_mode", area.get("blend_mode", "overlay")),
        "glow_color": glow_color,
        "glow_intensity": float((base_skin_data or {}).get("glow_intensity", 1.0)),
        "general_data": general_data,
        "dirt_level": float((base_skin_data or {}).get("dirt_level", ship_def.get("initial_dirt_level", -0.5))),
        "materials": materials,
        "patterns": list((base_skin_data or {}).get("patterns") or []),
        "attachments": list((base_skin_data or {}).get("attachments") or []),
        "_kit_ship": ship_id,
        "_kit_area": area_idx,
        "_kit_areas": related_areas,
        "_kit_base_skin": args.base_skin or "",
        "_kit_base_hashes": base_hashes,
    }
    if base_skin_data and "skinr_slots" in base_skin_data:
        meta["skinr_slots"] = base_skin_data["skinr_slots"]
    if base_skin_data and "heat_glow_color" in base_skin_data:
        meta["heat_glow_color"] = base_skin_data["heat_glow_color"]
    save_json(os.path.join(out_dir, "skin.meta.json"), meta)

    # 6. 写出 ARTIST 文档与 Blender 启动脚本
    _write_readme_artist(os.path.join(out_dir, "README_ARTIST.md"), ship_id, args.base_skin, related_areas)
    _write_blender_script(os.path.join(out_dir, "open_in_blender.py"), ship_id)

    print(f"✓ 已拆包 DCC 创作包：{out_dir}")
    print(f"  舰船={ship_id} 区域={related_areas} UV线框={uv_w}x{uv_h}px ({uv_tris} tris)")
    print(f"  基础贴图记录：{sorted(k for k in base_hashes if not k.endswith('_repacked'))}")


def _images_pixel_equal(path_a, path_b):
    if not (os.path.isfile(path_a) and os.path.isfile(path_b)):
        return False
    if sha1_file(path_a) == sha1_file(path_b):
        return True
    try:
        with Image.open(path_a) as ia, Image.open(path_b) as ib:
            if ia.size != ib.size:
                return False
            return np.array_equal(np.asarray(ia.convert("RGBA")), np.asarray(ib.convert("RGBA")))
    except Exception:
        return False


def _copy_if_relative_kit_file(ref_path, kit_dir, tex_dst_dir, use_res, json_out_dir):
    """若 ref_path 是指向 kit 内部文件的相对路径，则复制到 tex_dst_dir 并返回新路径。"""
    if not isinstance(ref_path, str):
        return ref_path
    p = ref_path.strip().replace("\\", "/")
    if not p or p.startswith(("res://", "user://")) or os.path.isabs(p):
        return ref_path
    src = os.path.normpath(os.path.join(kit_dir, *p.split("/")))
    if not os.path.isfile(src):
        return ref_path
    os.makedirs(tex_dst_dir, exist_ok=True)
    dst = os.path.join(tex_dst_dir, os.path.basename(src))
    if os.path.abspath(src) != os.path.abspath(dst):
        shutil.copy2(src, dst)
    if use_res:
        return disk_to_res(dst)
    return os.path.relpath(dst, json_out_dir).replace("\\", "/")


def cmd_pack(args):
    kit_dir = os.path.abspath(args.kit)
    meta_path = os.path.join(kit_dir, "skin.meta.json")
    if not os.path.isfile(meta_path):
        meta_path = os.path.join(kit_dir, "skin.json")
    if not os.path.isfile(meta_path):
        raise SystemExit(f"✗ 在 {kit_dir} 中找不到 skin.meta.json 或 skin.json")
    meta = load_json(meta_path)

    ship_id = args.ship or meta.get("_kit_ship") or (meta.get("ship_ids") or [""])[0]
    if not ship_id:
        raise SystemExit("✗ 无法确定舰船 ID，请通过 --ship 指定或在 skin.meta.json 中填写 ship_ids")
    ship_def = _load_ship_def(ship_id)

    skin_id = (args.id or meta.get("id") or "").strip()
    if not skin_id or not ID_RE.match(skin_id):
        raise SystemExit(f"✗ 非法皮肤 ID '{skin_id}'（必须匹配 ^[a-zA-Z0-9_.-]+$）")

    # 确定目标 area_indices
    if args.area_indices:
        area_indices = sorted({int(x.strip()) for x in args.area_indices.split(",") if x.strip()})
    elif meta.get("_kit_areas"):
        area_indices = sorted({int(x) for x in meta["_kit_areas"]})
    else:
        area0 = _select_area(ship_def, int(meta.get("_kit_area", 0)))
        area_indices = _related_hull_areas(ship_def, area0)

    # 确定输出路径
    use_res = not bool(args.out_dir)
    if use_res:
        json_out_dir = os.path.join(SOF_SHIPS_DIR, ship_id, "skins")
        json_out_path = os.path.join(json_out_dir, f"{skin_id}.json")
        tex_dst_dir = os.path.join(SOF_SHIPS_DIR, ship_id, "textures", f"custom_{skin_id}")
    else:
        json_out_dir = os.path.abspath(args.out_dir)
        json_out_path = os.path.join(json_out_dir, f"{skin_id}.json")
        tex_dst_dir = os.path.join(json_out_dir, f"{skin_id}_textures")
    os.makedirs(json_out_dir, exist_ok=True)

    # 参考该舰船默认贴图（用于 SHA-1/像素级去重）
    primary_area = _select_area(ship_def, area_indices[0])
    default_textures = dict(primary_area.get("textures") or {})
    tex_src_dir = os.path.join(kit_dir, "textures")
    packed_textures = {}  # slot -> exported path
    staging_tmp = os.path.join(json_out_dir, f"._tmp_pack_{skin_id}")
    if os.path.isdir(staging_tmp):
        shutil.rmtree(staging_tmp)
    os.makedirs(staging_tmp, exist_ok=True)

    def _commit_tex(slot, staged_file, default_res_path):
        def_disk = res_to_disk(default_res_path)
        if def_disk and os.path.isfile(def_disk) and _images_pixel_equal(staged_file, def_disk):
            return False
        os.makedirs(tex_dst_dir, exist_ok=True)
        dst = os.path.join(tex_dst_dir, f"{slot}.png")
        shutil.copy2(staged_file, dst)
        packed_textures[slot] = disk_to_res(dst) if use_res else os.path.relpath(dst, json_out_dir).replace("\\", "/")
        return True

    try:
        # 1. albedo / normal / dirt
        for key in ("albedo", "normal", "dirt"):
            src = os.path.join(tex_src_dir, f"{key}.png")
            if not os.path.isfile(src):
                continue
            def_disk = res_to_disk(default_textures.get(key, ""))
            if def_disk and os.path.isfile(def_disk) and sha1_file(src) == sha1_file(def_disk):
                continue
            staged = os.path.join(staging_tmp, f"{key}.png")
            _resize_image_if_needed(src, staged, args.max_tex_size)
            _commit_tex(key, staged, default_textures.get(key, ""))

        # 2. RMPG（若直接存在 rmpg.png 且不早于任意拆分图则直接用，否则合并 rmpg_r/g/b/a）
        rmpg_direct = os.path.join(tex_src_dir, "rmpg.png")
        split_mtimes = [
            os.path.getmtime(os.path.join(tex_src_dir, fn))
            for fn, _ in RMPG_SPLIT_FILES
            if os.path.isfile(os.path.join(tex_src_dir, fn))
        ]
        staged_rmpg = os.path.join(staging_tmp, "rmpg.png")
        have_rmpg = False
        if os.path.isfile(rmpg_direct) and (not split_mtimes or os.path.getmtime(rmpg_direct) >= max(split_mtimes)):
            _resize_image_if_needed(rmpg_direct, staged_rmpg, args.max_tex_size)
            have_rmpg = True
        elif split_mtimes:
            have_rmpg = _pack_channels_to_png(
                tex_src_dir, RMPG_SPLIT_FILES, staged_rmpg, args.max_tex_size, "RGBA", nearest_indices=(1,)
            )
        if have_rmpg:
            _commit_tex("rmpg", staged_rmpg, default_textures.get("rmpg", ""))

        # 3. ORM（full_pbr 可选：优先 orm.png，否则合并 ao/roughness/metallic）
        orm_direct = os.path.join(tex_src_dir, "orm.png")
        staged_orm = os.path.join(staging_tmp, "orm.png")
        have_orm = False
        if os.path.isfile(orm_direct):
            _resize_image_if_needed(orm_direct, staged_orm, args.max_tex_size)
            have_orm = True
        else:
            have_orm = _pack_channels_to_png(tex_src_dir, ORM_SPLIT_FILES, staged_orm, args.max_tex_size, "RGB")
        if have_orm:
            _commit_tex("orm", staged_orm, "")

        # 4. Emissive RGB（full_pbr 可选）
        for cand in ("emissive_rgb.png", "emissive.png"):
            src = os.path.join(tex_src_dir, cand)
            if os.path.isfile(src):
                staged_em = os.path.join(staging_tmp, "emissive.png")
                _resize_image_if_needed(src, staged_em, args.max_tex_size)
                _commit_tex("emissive", staged_em, "")
                break

        # 5. 组装最终配方（剔除 _kit_* 与 _base_dir 内部键）
        recipe = {k: v for k, v in meta.items() if not k.startswith("_kit_") and k != "_base_dir"}
        recipe["schema_version"] = 1
        recipe["id"] = skin_id
        recipe.setdefault("name", skin_id)
        recipe.setdefault("kind", "custom")
        if not recipe.get("ship_ids"):
            recipe["ship_ids"] = [ship_id]
        elif ship_id not in recipe["ship_ids"]:
            recipe["ship_ids"] = list(recipe["ship_ids"]) + [ship_id]

        # 复制相对路径引用的自定义 shader / pattern / shader_params 贴图
        if isinstance(recipe.get("shader_override"), str):
            so = recipe["shader_override"].strip()
            if so == "standard" or not so:
                recipe.pop("shader_override", None)
            elif so.endswith(".gdshader"):
                recipe["shader_override"] = _copy_if_relative_kit_file(
                    so, kit_dir, tex_dst_dir, use_res, json_out_dir
                )
        if isinstance(recipe.get("patterns"), list):
            new_pats = []
            for p in recipe["patterns"]:
                if isinstance(p, dict):
                    pc = dict(p)
                    if "texture" in pc:
                        pc["texture"] = _copy_if_relative_kit_file(
                            pc["texture"], kit_dir, tex_dst_dir, use_res, json_out_dir
                        )
                    new_pats.append(pc)
            recipe["patterns"] = new_pats
        if isinstance(recipe.get("shader_params"), dict):
            new_sp = {}
            for pk, pv in recipe["shader_params"].items():
                if isinstance(pv, str) and pv.lower().endswith(IMAGE_EXTS):
                    new_sp[pk] = _copy_if_relative_kit_file(pv, kit_dir, tex_dst_dir, use_res, json_out_dir)
                else:
                    new_sp[pk] = pv
            if new_sp:
                recipe["shader_params"] = new_sp
            else:
                recipe.pop("shader_params", None)
        if isinstance(recipe.get("attachments"), list) and not recipe["attachments"]:
            recipe.pop("attachments", None)

        # 仅当存在改动贴图时写入 area_overrides
        if packed_textures:
            recipe["area_overrides"] = [
                {"area_index": ai, "textures": dict(packed_textures)} for ai in area_indices
            ]
        elif "area_overrides" in recipe and not recipe["area_overrides"]:
            recipe.pop("area_overrides", None)

        save_json(json_out_path, recipe)

        # 6. 校验（含相对路径存在性检查）
        errs = validate_ship_skin(recipe, check_files=True)
        if not use_res:
            for ov in recipe.get("area_overrides", []):
                for tk, tv in (ov.get("textures") or {}).items():
                    if isinstance(tv, str) and not tv.startswith(("res://", "user://")):
                        disk = os.path.normpath(os.path.join(json_out_dir, *tv.split("/")))
                        if not os.path.isfile(disk):
                            errs.append(f"area_overrides.textures.{tk}: missing relative file {tv}")
            so = recipe.get("shader_override", "")
            if isinstance(so, str) and so.endswith(".gdshader") and not so.startswith(("res://", "user://")):
                disk = os.path.normpath(os.path.join(json_out_dir, *so.split("/")))
                if not os.path.isfile(disk):
                    errs.append(f"shader_override: missing relative file {so}")
        if errs:
            print(f"✗ 回灌校验失败（{len(errs)} 项）：")
            for e in errs:
                print(f"  - {e}")
            sys.exit(1)

        print(f"✓ 已回灌皮肤：{json_out_path}")
        print(f"  舰船={ship_id} 覆盖区域={area_indices} 写入改动贴图={sorted(packed_textures.keys())}")
    finally:
        if os.path.isdir(staging_tmp):
            shutil.rmtree(staging_tmp, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description="EVE 原创舰船皮肤 DCC 美术创作包拆包/回灌工具")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_un = sub.add_parser("unpack", help="拆出 DCC 美术创作包")
    p_un.add_argument("--ship", required=True, help="舰船 ID（如 abaddon）")
    p_un.add_argument("--base-skin", default="", help="可选：基于某套已有皮肤拆包")
    p_un.add_argument("--area", type=int, default=0, help="目标 area_index（默认 0）")
    p_un.add_argument("--out", required=True, help="输出目录")
    p_un.add_argument("--uv-size", type=int, default=2048, help="UV 线框参考图边长（默认 2048）")
    p_un.set_defaults(func=cmd_unpack)

    p_pk = sub.add_parser("pack", help="将 DCC 美术创作包回灌为皮肤 JSON 与贴图")
    p_pk.add_argument("--kit", required=True, help="美术创作包目录")
    p_pk.add_argument("--id", default="", help="目标皮肤 ID（默认读取 skin.meta.json）")
    p_pk.add_argument("--ship", default="", help="可选：覆盖舰船 ID")
    p_pk.add_argument("--out-dir", default="", help="可选：输出到独立目录（默认写入仓库 assets/sof_ships/）")
    p_pk.add_argument("--max-tex-size", type=int, default=2048, help="回灌贴图最大边长（默认 2048）")
    p_pk.add_argument("--area-indices", default="", help="可选：逗号分隔的目标 area_index 列表")
    p_pk.set_defaults(func=cmd_pack)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
