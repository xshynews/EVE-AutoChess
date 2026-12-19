# -*- coding: utf-8 -*-
"""EVE 贴图转换与打包工具（DDS/PNG -> Godot PNG，保留 PaperDoll cutout / L8 / L8A8 元数据）。"""
import io
import os
import shutil
import struct
import subprocess
import tempfile

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None


def inspect_png_metadata(raw: bytes) -> dict:
    """读取 PNG IHDR/oFFs/pHYs，提取 Tr2PngHandler 等价的 cutout 与 L8/L8A8 标记。"""
    meta = {"cutout": [0.0, 0.0, 1.0, 1.0], "l8": False, "l8a8": False, "color_type": -1}
    if len(raw) < 29 or raw[:8] != b"\x89PNG\r\n\x1a\n":
        return meta
    pos = 8
    while pos + 12 <= len(raw):
        length = struct.unpack_from(">I", raw, pos)[0]
        ctype = raw[pos + 4 : pos + 8]
        cdata = raw[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR" and len(cdata) >= 13:
            ct = cdata[9]
            meta["color_type"] = ct
            meta["l8"] = ct == 0
            meta["l8a8"] = ct == 4
        elif ctype == b"oFFs" and len(cdata) >= 9:
            x, y, _unit = struct.unpack_from(">iiB", cdata, 0)
            if x >= 0 and y >= 0:
                meta["cutout"][0] = x / 1_000_000.0
                meta["cutout"][1] = y / 1_000_000.0
        elif ctype == b"pHYs" and len(cdata) >= 9:
            rx, ry, unit = struct.unpack_from(">IIB", cdata, 0)
            # EVE PaperDoll 将归一化宽高乘 1e6 存进 pHYs（unit=0）；保留常规保护避免 0 宽高
            if unit == 0 and 0 < rx <= 1_000_000 and 0 < ry <= 1_000_000:
                meta["cutout"][2] = rx / 1_000_000.0
                meta["cutout"][3] = ry / 1_000_000.0
        elif ctype == b"IDAT" or ctype == b"IEND":
            break
    return meta


def is_dds_cubemap(raw: bytes) -> bool:
    if len(raw) < 128 or raw[:4] != b"DDS ":
        return False
    caps2 = struct.unpack_from("<I", raw, 112)[0]
    return bool(caps2 & 0x200)


def _decode_with_texconv(raw: bytes, texconv_exe: str, out_format: str = "R8G8B8A8_UNORM") -> Image.Image:
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, "in.dds")
        with open(src, "wb") as f:
            f.write(raw)
        cmd = [texconv_exe, "-y", "-nologo", "-m", "1", "-f", out_format, "-ft", "png", "-o", td, src]
        r = subprocess.run(cmd, capture_output=True)
        if r.returncode != 0:
            raise RuntimeError(f"texconv failed: {r.stderr.decode('utf-8', 'replace')}")
        dst = os.path.join(td, "in.png")
        return Image.open(dst).copy()


def decode_image_bytes(raw: bytes, texconv_exe: str = "") -> Image.Image:
    """解码 DDS 或 PNG 字节为 PIL Image（优先 Pillow 11.3，失败时退回 texconv）。"""
    try:
        img = Image.open(io.BytesIO(raw))
        img.load()
        return img
    except Exception:
        if texconv_exe and os.path.isfile(texconv_exe) and raw[:4] == b"DDS ":
            return _decode_with_texconv(raw, texconv_exe)
        raise


def _resize_cap(img: Image.Image, max_size: int) -> Image.Image:
    if max_size <= 0:
        return img
    w, h = img.size
    if w <= max_size and h <= max_size:
        return img
    scale = max_size / float(max(w, h))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    return img.resize((nw, nh), Image.Resampling.LANCZOS)


def save_png(img: Image.Image, out_path: str, max_size: int = 0, mode: str = None, strip_opaque_alpha: bool = False):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    im = _resize_cap(img, max_size)
    if mode and im.mode != mode:
        im = im.convert(mode)
    if strip_opaque_alpha and im.mode == "RGBA":
        a_min, _a_max = im.getextrema()[3]
        if a_min == 255:
            im = im.convert("RGB")
    im.save(out_path, format="PNG", optimize=True)


def convert_dds_or_png(raw: bytes, out_path: str, max_size: int = 1024, mode: str = None, texconv_exe: str = "", strip_opaque_alpha: bool = False):
    img = decode_image_bytes(raw, texconv_exe=texconv_exe)
    save_png(img, out_path, max_size=max_size, mode=mode, strip_opaque_alpha=strip_opaque_alpha)
    return img.size


def convert_paperdoll_texture(raw: bytes, out_path: str, max_size: int = 1024, texconv_exe: str = "") -> dict:
    """转换 PaperDoll 贴图并返回 {l8, l8a8, cutout}。

    为了在 D3D12 与 GLES3 下与 D3D11 R8_UNORM / R8G8_UNORM 完全一致：
      - L8A8（PNG color_type=4 或 LA）按 R=L, G=A, B=0, A=A 写出 RGBA，
        使 tex.rg == (L, A) 与 R8G8_UNORM 一致，同时 tex.a == A。
      - L8（PNG color_type=0 或 L）写出 RGB/RGBA（R=G=B=L, A=255）。
    """
    meta = inspect_png_metadata(raw)
    img = decode_image_bytes(raw, texconv_exe=texconv_exe)
    if img.mode == "L" and meta["color_type"] < 0:
        meta["l8"] = True
    elif img.mode == "LA" and meta["color_type"] < 0:
        meta["l8a8"] = True

    if meta["l8a8"] or img.mode == "LA":
        la = _resize_cap(img.convert("LA"), max_size)
        arr = np.array(la, dtype=np.uint8)
        out = np.zeros((arr.shape[0], arr.shape[1], 4), dtype=np.uint8)
        out[..., 0] = arr[..., 0]
        out[..., 1] = arr[..., 1]
        out[..., 2] = 0
        out[..., 3] = arr[..., 1]
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        Image.fromarray(out, mode="RGBA").save(out_path, format="PNG", optimize=False)
        meta["l8a8"] = True
    elif meta["l8"] or img.mode == "L":
        l_im = _resize_cap(img.convert("L"), max_size)
        arr = np.array(l_im, dtype=np.uint8)
        out = np.empty((arr.shape[0], arr.shape[1], 4), dtype=np.uint8)
        out[..., 0] = arr
        out[..., 1] = arr
        out[..., 2] = arr
        out[..., 3] = 255
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        Image.fromarray(out, mode="RGBA").save(out_path, format="PNG", optimize=False)
        meta["l8"] = True
    else:
        save_png(img, out_path, max_size=max_size, mode="RGBA")
    return {"l8": bool(meta["l8"]), "l8a8": bool(meta["l8a8"]), "cutout": meta["cutout"]}


def _load_single_channel(raw, default_val: int, size, texconv_exe: str = "") -> np.ndarray:
    w, h = size
    if raw is None:
        return np.full((h, w), default_val, dtype=np.uint8)
    img = decode_image_bytes(raw, texconv_exe=texconv_exe)
    if img.mode != "L":
        # DDS BC4/BC5/BC1/RGBA: take R channel directly (never luma-average MaterialMap!)
        img = img.convert("RGBA").split()[0]
    if img.size != (w, h):
        img = img.resize((w, h), Image.Resampling.BILINEAR)
    return np.array(img, dtype=np.uint8)


def pack_ship_rmpg(
    rough_raw,
    mat_raw,
    paint_raw,
    glow_raw,
    out_path: str,
    max_size: int = 1024,
    texconv_exe: str = "",
):
    """打包舰船 4 张单通道贴图为 RMPG RGBA PNG:
       R = RoughnessMap (光泽乘子, 缺省 255)
       G = MaterialMap  (4 槽分区, 缺省 0)
       B = PaintMaskMap (漆面遮罩, 缺省 0)
       A = GlowMap      (自发光,   缺省 0)
    """
    base_size = None
    for raw in (mat_raw, rough_raw, paint_raw, glow_raw):
        if raw is not None:
            im = decode_image_bytes(raw, texconv_exe=texconv_exe)
            if base_size is None or (im.size[0] * im.size[1] > base_size[0] * base_size[1]):
                base_size = im.size
    if base_size is None:
        base_size = (64, 64)
    if max_size > 0 and max(base_size) > max_size:
        s = max_size / float(max(base_size))
        base_size = (max(1, int(round(base_size[0] * s))), max(1, int(round(base_size[1] * s))))

    r = _load_single_channel(rough_raw, 255, base_size, texconv_exe)
    g = _load_single_channel(mat_raw, 0, base_size, texconv_exe)
    b = _load_single_channel(paint_raw, 0, base_size, texconv_exe)
    a = _load_single_channel(glow_raw, 0, base_size, texconv_exe)
    packed = np.stack([r, g, b, a], axis=-1)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    Image.fromarray(packed, mode="RGBA").save(out_path, format="PNG", optimize=False)
    return base_size


def convert_normal_rg(raw: bytes, out_path: str, max_size: int = 1024, texconv_exe: str = ""):
    """将 EVE BC5/RG 切线法线（x, y）转为标准 RGB PNG（重构 Z 以方便查看，着色器仍直接读 RG）。"""
    img = decode_image_bytes(raw, texconv_exe=texconv_exe).convert("RGBA")
    img = _resize_cap(img, max_size)
    arr = np.array(img, dtype=np.float32) / 255.0
    nx = arr[..., 0] * 2.0 - 1.0
    ny = arr[..., 1] * 2.0 - 1.0
    nz = np.sqrt(np.clip(1.0 - nx * nx - ny * ny, 0.0, 1.0))
    out = np.empty((arr.shape[0], arr.shape[1], 3), dtype=np.uint8)
    out[..., 0] = np.clip(np.round(arr[..., 0] * 255.0), 0, 255).astype(np.uint8)
    out[..., 1] = np.clip(np.round(arr[..., 1] * 255.0), 0, 255).astype(np.uint8)
    out[..., 2] = np.clip(np.round((nz * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    Image.fromarray(out, mode="RGB").save(out_path, format="PNG", optimize=False)
    return img.size


def _parse_dds_cubemap_faces_uncompressed_or_bc(raw: bytes, texconv_exe: str = ""):
    """尽力把简单 cubemap DDS 转为 (6, H, W, 3) float32 [0,1]；若无法直接解码则用 Pillow 读首面。"""
    # 若有 texconv，先转 R32G32B32A32_FLOAT 再按 eve_neb.py 同逻辑切 6 面
    if texconv_exe and os.path.isfile(texconv_exe):
        with tempfile.TemporaryDirectory() as td:
            src = os.path.join(td, "cube.dds")
            with open(src, "wb") as f:
                f.write(raw)
            r = subprocess.run(
                [texconv_exe, "-y", "-nologo", "-m", "1", "-f", "R32G32B32A32_FLOAT", "-ft", "dds", "-o", td, src],
                capture_output=True,
            )
            if r.returncode == 0:
                d = open(src, "rb").read()
                h, w = struct.unpack_from("<II", d, 12)
                fourcc = d[84:88]
                hdr = 148 if fourcc == b"DX10" else 128
                arr = np.frombuffer(d, dtype=np.float32, offset=hdr, count=6 * h * w * 4).reshape(6, h, w, 4)[..., :3]
                return np.clip(arr, 0.0, 1.0)
    # Pillow 对普通 cubemap DDS 会解出第 0 面；生成 6 面近似（或用 texconv 获精确 6 面）
    im = decode_image_bytes(raw, texconv_exe=texconv_exe).convert("RGB")
    face = np.array(im, dtype=np.float32) / 255.0
    return np.stack([face] * 6, axis=0)


def cubemap_to_equirect(raw: bytes, out_path: str, width: int = 512, height: int = 256, texconv_exe: str = ""):
    """把 cubemap DDS 投影为 2:1 等距柱状 PNG（兼容 D3D12 与 GLES3）。"""
    faces = _parse_dds_cubemap_faces_uncompressed_or_bc(raw, texconv_exe=texconv_exe)
    fh, fw = faces.shape[1], faces.shape[2]
    u = (np.arange(width, dtype=np.float32) + 0.5) / width
    v = (np.arange(height, dtype=np.float32) + 0.5) / height
    lon = (u * 2.0 - 1.0) * np.pi
    lat = (0.5 - v) * np.pi
    lon, lat = np.meshgrid(lon, lat)
    dx = np.cos(lat) * np.sin(lon)
    dy = np.sin(lat)
    dz = np.cos(lat) * np.cos(lon)
    ax, ay, az = np.abs(dx), np.abs(dy), np.abs(dz)
    out = np.zeros((height, width, 3), dtype=np.float32)

    def sample(mask, fi, uc, vc):
        if not np.any(mask):
            return
        px = np.clip(((uc[mask] * 0.5 + 0.5) * (fw - 1)).astype(np.int32), 0, fw - 1)
        py = np.clip(((vc[mask] * 0.5 + 0.5) * (fh - 1)).astype(np.int32), 0, fh - 1)
        out[mask] = faces[fi, py, px]

    m_x = (ax >= ay) & (ax >= az)
    m_y = (~m_x) & (ay >= az)
    m_z = (~m_x) & (~m_y)
    sample(m_x & (dx > 0), 0, -dz / np.maximum(ax, 1e-6), -dy / np.maximum(ax, 1e-6))
    sample(m_x & (dx <= 0), 1, dz / np.maximum(ax, 1e-6), -dy / np.maximum(ax, 1e-6))
    sample(m_y & (dy > 0), 2, dx / np.maximum(ay, 1e-6), dz / np.maximum(ay, 1e-6))
    sample(m_y & (dy <= 0), 3, dx / np.maximum(ay, 1e-6), -dz / np.maximum(ay, 1e-6))
    sample(m_z & (dz > 0), 4, dx / np.maximum(az, 1e-6), -dy / np.maximum(az, 1e-6))
    sample(m_z & (dz <= 0), 5, -dx / np.maximum(az, 1e-6), -dy / np.maximum(az, 1e-6))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    Image.fromarray(np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8), mode="RGB").save(out_path, format="PNG")


def write_solid_png(rgba, out_path: str, size=(4, 4)):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    Image.new("RGBA", size, tuple(int(c) for c in rgba)).save(out_path, format="PNG")
