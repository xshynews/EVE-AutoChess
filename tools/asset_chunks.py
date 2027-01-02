#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""路线 C：素材分块热更工具（Godot 4 PCK 直接打包，不重导整个工程）。

设计目标：
  · 素材按稳定的路径规则拆成小块（模型一个目录一块，大目录按稳定哈希分片），
    每块记录 content_sha（由其包含的 PCK 条目路径+大小+内容哈希算出）。
  · 发布时只重建 content_sha 变化的分块；清单 version.json 的 chunks.items
    保存每一块的最新 code / sha256 / size / urls，客户端只下 code 变高的块。
  · PCK 里只放运行时真正需要的内容：*.import + .godot/imported 的导入产物，
    以及没有 .import 的原始文件（json/md 等）。这与 Godot 导出的素材包一致。
  · 分块之间路径不重叠；客户端按固定顺序叠加挂载即可。

用法：
  python tools/asset_chunks.py scan
  python tools/asset_chunks.py export-one --id models__amarr_small_control_tower --out x.pck
  # 首次随完整包建立基线才追加 --init-baseline。日常热更必须恢复上次发布的状态。
  python tools/asset_chunks.py build --out-dir DIR --code 57 --version 0.16.1.5 \
      --state build/pack_state.json --out-json build/chunks_manifest.json \
      --public-base https://xshy.top --gh-base ... --tag hotfix-...
"""

import argparse
import collections
import hashlib
import json
import os
import re
import struct
import sys


HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
CHUNK_SCHEMA = 1
PCK_HEADER = 112
# 大目录按稳定哈希分片；小块目录（models / sof_ships）按子目录拆。
SHARDS = {"vfx": 4, "audio_candidates": 2, "paperdoll": 2}
AUDIO_SKILL_SHARDS = 4


def slug(value):
    out = "".join(c if (c.isalnum() or c in "_-") else "_" for c in value)
    return out[:56] or "_"


def _bucket(rel, count):
    return int(hashlib.sha1(rel.encode("utf-8")).hexdigest()[:8], 16) % count


def chunk_for_asset(rel):
    """由 assets/ 下的相对路径得到稳定分块 id。新增/删除别的文件不影响它。"""
    parts = rel.split("/")
    top = parts[0]
    if top == "models":
        sub = parts[1] if len(parts) > 2 else "_root"
        return "models__" + slug(sub)
    if top == "sof_ships":
        sub = parts[1] if len(parts) > 2 else "_root"
        return "sof_ships__" + slug(sub)
    if top == "ships3d":
        # 3D 舰船按文件名前缀（舰船名）成组：改一艘船只重下这一艘的小块。
        stem = parts[-1].split(".")[0].lower()
        return "ships3d__" + slug(stem.split("_")[0])
    if top == "audio":
        sub = parts[1] if len(parts) > 2 else "_root"
        if sub == "skills":
            return "audio__skills_%d" % _bucket(rel, AUDIO_SKILL_SHARDS)
        return "audio__" + slug(sub)
    if top in SHARDS:
        return "%s__b%02d" % (top, _bucket(rel, SHARDS[top]))
    return slug(top)


def _import_dests(path):
    """从 .import 的 [deps] dest_files 取导入产物 res:// 路径列表。"""
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        txt = f.read()
    m = re.search(r"(?ms)^\s*dest_files\s*=\s*\[(.*?)\]", txt)
    if not m:
        return []
    return re.findall(r'"res://([^"]+)"', m.group(1))


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def scan(project=PROJ):
    """扫描 assets + .godot/imported，返回 [{id, content_sha, files, source_bytes}]。"""
    assets = os.path.join(project, "assets")
    if not os.path.isdir(assets):
        raise RuntimeError("找不到素材目录: " + assets)
    chunks = collections.defaultdict(set)
    owner = {}
    for dirpath, dirnames, filenames in os.walk(assets):
        dirnames.sort()
        filenames.sort()
        for fn in filenames:
            full = os.path.join(dirpath, fn)
            rel_root = os.path.relpath(full, project).replace(os.sep, "/")
            rel_assets = os.path.relpath(full, assets).replace(os.sep, "/")
            cid = chunk_for_asset(rel_assets)
            if fn.endswith(".import"):
                chunks[cid].add(rel_root)
                for dep in _import_dests(full):
                    dep_full = os.path.join(project, dep.replace("/", os.sep))
                    if not os.path.isfile(dep_full):
                        raise RuntimeError("导入缓存缺失: %s（来自 %s）—— 先跑一次 Godot --import" % (dep, rel_root))
                    prev = owner.get(dep)
                    if prev is not None and prev != cid:
                        raise RuntimeError("导入产物被多个分块引用: %s (%s / %s)" % (dep, prev, cid))
                    owner[dep] = cid
                    chunks[cid].add(dep)
            else:
                # 有 .import 的原始资源（glb/png/wav...）不进包：运行时靠 .import + 导入产物。
                if os.path.isfile(full + ".import"):
                    continue
                chunks[cid].add(rel_root)
    result = []
    for cid in sorted(chunks):
        files = sorted(chunks[cid])
        h = hashlib.sha256()
        total = 0
        for rel in files:
            full = os.path.join(project, rel.replace("/", os.sep))
            size = os.path.getsize(full)
            digest = sha256_file(full)
            h.update((rel + "\0" + str(size) + "\0" + digest + "\n").encode("utf-8"))
            total += size
        result.append({"id": cid, "content_sha": h.hexdigest(), "files": files, "source_bytes": total})
    return result


def write_pck(project, files, out_path):
    """把 files（项目相对路径）写成 Godot 4.8 pack_version=4 的相对基址 PCK。"""
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    tmp = out_path + ".tmp"
    header = bytearray(PCK_HEADER)
    struct.pack_into("<4sIIIIIQQ", header, 0, b"GDPC", 4, 4, 8, 0, 2, PCK_HEADER, 0)
    entries = []
    rel_off = 0
    with open(tmp, "wb") as out:
        out.write(header)
        for rel in sorted(files):
            full = os.path.join(project, rel.replace("/", os.sep))
            if not os.path.isfile(full):
                raise RuntimeError("打包条目不存在: " + rel)
            md5 = hashlib.md5()
            size = 0
            with open(full, "rb") as src:
                while True:
                    b = src.read(1 << 20)
                    if not b:
                        break
                    out.write(b)
                    md5.update(b)
                    size += len(b)
            entries.append((rel, rel_off, size, md5.digest()))
            rel_off += size
        diroff = PCK_HEADER + rel_off
        out.write(struct.pack("<I", len(entries)))
        for rel, off, size, digest in entries:
            nb = rel.encode("utf-8") + b"\x00"
            out.write(struct.pack("<I", len(nb)))
            out.write(nb)
            out.write(struct.pack("<QQ", off, size))
            out.write(digest)
            out.write(struct.pack("<I", 0))
        out.seek(32)
        out.write(struct.pack("<Q", diroff))
    os.replace(tmp, out_path)
    return len(entries)


def read_pck(path):
    """回读 PCK 并逐项校验 md5，返回 [(rel, size)]。"""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"GDPC":
        raise RuntimeError("不是 PCK: " + path)
    base, diroff = struct.unpack_from("<QQ", data, 24)
    cnt, = struct.unpack_from("<I", data, diroff)
    pos = diroff + 4
    out = []
    for _ in range(cnt):
        ln, = struct.unpack_from("<I", data, pos)
        pos += 4
        name = data[pos:pos + ln].rstrip(b"\x00").decode("utf-8")
        pos += ln
        off, size = struct.unpack_from("<QQ", data, pos)
        pos += 16
        md5 = data[pos:pos + 16]
        pos += 16
        flags, = struct.unpack_from("<I", data, pos)
        pos += 4
        if flags != 0:
            raise RuntimeError("意外的 entry flags: %d (%s)" % (flags, name))
        if hashlib.md5(data[base + off:base + off + size]).digest() != md5:
            raise RuntimeError("条目 md5 校验失败: " + name)
        out.append((name, size))
    return out


def _load_state(path):
    if not os.path.isfile(path):
        return {}
    with open(path, encoding="utf-8") as f:
        state = json.load(f)
    if not isinstance(state, dict):
        raise ValueError("无效的发布状态: " + path)
    return state


def _write_json(path, obj):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp, path)


def build(args):
    state = _load_state(args.state)
    chunks = state.get("chunks", {})
    if not isinstance(chunks, dict) or chunks.get("schema", CHUNK_SCHEMA) != CHUNK_SCHEMA:
        raise ValueError("无法识别分块账本: " + args.state)
    prev_items = chunks.get("items", [])
    if not isinstance(prev_items, list) or any(not isinstance(x, dict) or not x.get("id") for x in prev_items):
        raise ValueError("无效的分块记录: " + args.state)
    if not prev_items and not args.init_baseline:
        raise RuntimeError("缺少 pack_state.json 或素材基线，请恢复发布账本。仅完整包首次建档使用 --init-baseline")
    if args.init_baseline and (prev_items or args.force):
        raise RuntimeError("--init-baseline 仅用于首次建立完整包基线，不能覆盖已有分块或配合 --force")
    baseline = args.init_baseline
    prev_by_id = {x["id"]: x for x in prev_items}
    plan = scan(args.project)
    items = []
    built = []
    unchanged = 0
    for c in plan:
        cid = c["id"]
        p = prev_by_id.get(cid)
        if baseline:
            # 新完整包配套的初始基线：素材已在 EXE/APK 里，不需要上传任何分块。
            # code=0 = 只随完整包发布、没有单独下载版本；避免旧基础包客户端看到
            # 一个“更高 code 却没有 URL”的块而误判成更新。
            items.append({"id": cid, "code": 0, "content_sha": c["content_sha"],
                          "pkg": "", "size": 0, "sha256": "", "urls": [], "url": ""})
            continue
        if p is not None and p.get("content_sha") == c["content_sha"] and not args.force:
            item = dict(p)
            item["content_sha"] = c["content_sha"]
            items.append(item)
            unchanged += 1
            continue
        pkg = "EVE-chunk-%s-b%d.pck" % (cid, int(args.code))
        out_path = os.path.join(args.out_dir, pkg)
        n = write_pck(args.project, c["files"], out_path)
        check = read_pck(out_path)
        if len(check) != n:
            raise RuntimeError("PCK 回读条目数不一致: " + out_path)
        size = os.path.getsize(out_path)
        sha = sha256_file(out_path)
        server_url = args.public_base.rstrip("/") + "/update/pck/" + pkg
        item = {
            "id": cid, "code": int(args.code), "content_sha": c["content_sha"],
            "pkg": pkg, "size": size, "sha256": sha,
            "urls": [server_url, args.gh_base.rstrip("/") + "/" + args.tag + "/" + pkg],
            "url": server_url,
        }
        items.append(item)
        built.append(item)
        print("  重建 %-34s %7.2f MB  %d 项  %s" % (cid, size / 1048576.0, n, sha[:16]))
    chunks_spec = {"schema": CHUNK_SCHEMA, "items": items}
    _write_json(args.out_json, chunks_spec)
    if args.built_list:
        os.makedirs(os.path.dirname(os.path.abspath(args.built_list)), exist_ok=True)
        with open(args.built_list, "w", encoding="utf-8", newline="\n") as bf:
            for it in built:
                bf.write(it["pkg"] + "\n")
    if not args.dry_run:
        state["chunks"] = chunks_spec
        _write_json(args.state, state)
    print("素材分块: 共 %d 块，重建 %d 块，未变 %d 块%s" % (
          len(items), len(built), unchanged, "（初始基线：全部随完整包发布，不上传）" if baseline else ""))
    for cid in sorted(prev_by_id.keys() - {item["id"] for item in items}):
        print("  移除分块:", cid)
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sp = sub.add_parser("scan")
    sp.add_argument("--project", default=PROJ)
    sp.add_argument("--json", default="")
    ep = sub.add_parser("export-one")
    ep.add_argument("--id", required=True)
    ep.add_argument("--out", required=True)
    ep.add_argument("--project", default=PROJ)
    bp = sub.add_parser("build")
    bp.add_argument("--project", default=PROJ)
    bp.add_argument("--out-dir", required=True)
    bp.add_argument("--code", type=int, required=True)
    bp.add_argument("--version", default="")
    bp.add_argument("--state", required=True)
    bp.add_argument("--out-json", required=True)
    bp.add_argument("--built-list", default="")
    bp.add_argument("--public-base", default="https://xshy.top")
    bp.add_argument("--gh-base", required=True)
    bp.add_argument("--tag", required=True)
    bp.add_argument("--dry-run", action="store_true")
    bp.add_argument("--force", action="store_true")
    bp.add_argument("--init-baseline", action="store_true", help="首次完整包建档，登记随包素材（code=0）")
    args = ap.parse_args(argv)
    try:
        if args.cmd == "scan":
            plan = scan(args.project)
            if args.json:
                _write_json(args.json, {"schema": CHUNK_SCHEMA, "chunks": [
                    {"id": c["id"], "content_sha": c["content_sha"], "files": len(c["files"]),
                     "source_bytes": c["source_bytes"]} for c in plan]})
            for c in plan:
                print("%-36s %7.2f MB  %4d 项  %s" % (c["id"], c["source_bytes"] / 1048576.0,
                                                       len(c["files"]), c["content_sha"][:16]))
            print("共 %d 块，源+导入 %.1f MB" % (len(plan), sum(c["source_bytes"] for c in plan) / 1048576.0))
            return 0
        if args.cmd == "export-one":
            plan = scan(args.project)
            hit = [c for c in plan if c["id"] == args.id]
            if not hit:
                raise RuntimeError("没有这个分块: " + args.id)
            n = write_pck(args.project, hit[0]["files"], args.out)
            read_pck(args.out)
            print("已写 %s：%d 项，%.2f MB" % (args.out, n, os.path.getsize(args.out) / 1048576.0))
            return 0
        if args.cmd == "build":
            return build(args)
    except Exception as exc:
        print("✗ " + str(exc), file=sys.stderr)
        return 1
    return 2


if __name__ == "__main__":
    sys.exit(main())
