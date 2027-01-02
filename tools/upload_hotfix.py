#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把路线 C 热更包上传到服务器并公网校验（脚本包 + 本次重建的素材分块）。

依赖：build/version.json、build/_chunk_uploads.txt（publish_hotfix.sh 自动生成）、
OUT_DIR 下的 PCK 文件、环境变量 DESIGN_PASS（SSH 密码，绝不写进仓库/日志）。

SSH 主机密钥必须预先核对并加入 ~/.ssh/known_hosts 或 EVE_KNOWN_HOSTS 指定的文件。

用法：
  python tools/upload_hotfix.py --dry-run
  python tools/upload_hotfix.py --out-dir "<你的导出目录>" --host "<服务器IP>"
"""
import argparse
import hashlib
import json
import os
import posixpath
import shlex
import sys
import time
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)


def _local_export_dir():
    """读取本机 gitignored 的 tools/pipeline/paths.local.json 里的 export_dir。"""
    p = os.path.join(HERE, "pipeline", "paths.local.json")
    try:
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        return str(d.get("export_dir") or "")
    except Exception:
        return ""


def hash_stream(stream):
    digest = hashlib.sha256()
    size = 0
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(block)
        size += len(block)
    return digest.hexdigest(), size


def sha256_file(path):
    with open(path, "rb") as f:
        return hash_stream(f)[0]


def verify_public_pack(opener, pkg, sha, size):
    url = "https://xshy.top/update/pck/" + urllib.parse.quote(pkg)
    # 超时按 socket 无进展时间计算。600 MB 在 4 Mbps 下需二十多分钟。
    with opener.open(url, timeout=300) as response:
        actual_sha, actual_size = hash_stream(response)
    if actual_sha != sha or actual_size != size:
        raise RuntimeError("公网下载校验失败: " + pkg)


def _pkg_from_spec(spec, key="pkg"):
    if spec.get(key):
        return spec[key]
    urls = spec.get("urls") or []
    if urls:
        return posixpath.basename(urllib.parse.urlparse(urls[0]).path)
    return ""


def collect_uploads(manifest, out_dir, built_list, include_assets=False):
    """返回 [(本地路径, 清单里的 sha256, 大小)]；只含本次真要上传的文件。"""
    uploads = []
    scripts = manifest.get("scripts") or {}
    sp = _pkg_from_spec(scripts)
    if not sp:
        raise RuntimeError("manifest.scripts 没有可用下载地址/包名")
    uploads.append((sp, scripts.get("sha256", ""), int(scripts.get("size", 0))))
    chunks = (manifest.get("chunks") or {}).get("items") or []
    by_pkg = {c.get("pkg"): c for c in chunks if isinstance(c, dict) and c.get("pkg")}
    if built_list and os.path.isfile(built_list):
        with open(built_list, encoding="utf-8") as f:
            for line in f:
                pkg = line.strip()
                if not pkg:
                    continue
                item = by_pkg.get(pkg)
                if item is None:
                    raise RuntimeError("本次构建列表里的分块不在清单中: " + pkg)
                uploads.append((pkg, item.get("sha256", ""), int(item.get("size", 0))))
    if include_assets:
        assets = manifest.get("assets") or {}
        ap = _pkg_from_spec(assets)
        if ap:
            uploads.append((ap, assets.get("sha256", ""), int(assets.get("size", 0))))
    # 去重 + 校验本地文件存在且哈希/大小和清单一致
    seen = set()
    out = []
    for pkg, sha, size in uploads:
        if not pkg or "/" in pkg or "\\" in pkg or not pkg.endswith(".pck") or ":" in pkg:
            raise ValueError("无效的包名: " + pkg)
        if not sha or size <= 0:
            raise ValueError("清单缺少 SHA256 或大小: " + pkg)
        if pkg in seen:
            continue
        seen.add(pkg)
        path = os.path.join(out_dir, pkg)
        if not os.path.isfile(path):
            raise RuntimeError("本地缺少要上传的文件: " + path)
        real_size = os.path.getsize(path)
        if real_size != size:
            raise RuntimeError("大小不一致: %s 本地=%d 清单=%d" % (pkg, real_size, size))
        real_sha = sha256_file(path)
        if real_sha != sha.lower():
            raise RuntimeError("sha256 不一致: %s 本地=%s 清单=%s" % (pkg, real_sha, sha))
        out.append((path, pkg, sha.lower(), size))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--manifest", default=os.path.join(PROJ, "build", "version.json"))
    ap.add_argument("--out-dir", default="")
    ap.add_argument("--built-list", default=os.path.join(PROJ, "build", "_chunk_uploads.txt"))
    ap.add_argument("--host", default=os.environ.get("EVE_UPDATE_HOST", ""))
    ap.add_argument("--user", default="root")
    ap.add_argument("--remote-root", default="/var/www/eve/update")
    ap.add_argument("--full-assets", action="store_true", help="同时上传旧客户端用的全量素材包")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(argv)
    try:
        if not args.out_dir:
            args.out_dir = _local_export_dir()
        if not args.out_dir:
            raise RuntimeError("缺少 --out-dir（或写 export_dir 到 tools/pipeline/paths.local.json）")
        if not args.dry_run and not args.host:
            raise RuntimeError("缺少 --host（或设环境变量 EVE_UPDATE_HOST）")
        with open(args.manifest, encoding="utf-8") as f:
            manifest = json.load(f)
        uploads = collect_uploads(manifest, args.out_dir, args.built_list, args.full_assets)
        print("版本 %s / code %s · 上传 %d 个文件" % (manifest.get("version"), manifest.get("code"), len(uploads)))
        for path, pkg, sha, size in uploads:
            print("  %-58s %8.2f MB  %s" % (pkg, os.path.getsize(path) / 1048576.0, sha[:16]))
        if args.dry_run:
            print("DRY-RUN：只校验本地文件与清单，不连服务器。")
            return 0
        import paramiko
        pw = os.environ.get("DESIGN_PASS", "")
        if not pw:
            raise RuntimeError("缺少环境变量 DESIGN_PASS")
        op = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        ts = time.strftime("%Y%m%d-%H%M%S")
        with paramiko.SSHClient() as cli:
            cli.load_system_host_keys()
            if os.environ.get("EVE_KNOWN_HOSTS"):
                cli.load_host_keys(os.environ["EVE_KNOWN_HOSTS"])
            cli.set_missing_host_key_policy(paramiko.RejectPolicy())
            cli.connect(args.host, username=args.user, password=pw, allow_agent=False,
                        look_for_keys=False, timeout=30, banner_timeout=30, auth_timeout=30)
            cli.get_transport().set_keepalive(30)

            def run(cmd):
                _in, out, err = cli.exec_command(cmd, timeout=600)
                data = out.read().decode("utf-8", "replace").strip()
                error = err.read().decode("utf-8", "replace").strip()
                if out.channel.recv_exit_status() != 0:
                    raise RuntimeError("服务器操作失败: " + error)
                return data

            with cli.open_sftp() as sftp:
                sftp.get_channel().settimeout(300)
                for path, pkg, sha, size in uploads:
                    remote = args.remote_root + "/pck/" + pkg
                    tmp = remote + ".upload-" + ts
                    print("上传", pkg, "...")
                    sftp.put(path, tmp)
                    quoted = shlex.quote(tmp)
                    if run("sha256sum " + quoted).split()[:1] != [sha]:
                        raise RuntimeError("服务器校验失败: " + pkg)
                    run("chmod 644 %s && mv -f %s %s" % (quoted, quoted, shlex.quote(remote)))
                    verify_public_pack(op, pkg, sha, size)

                # 所有下载入口校验通过后才公开清单。
                remote_man = args.remote_root + "/version.json"
                tmp_man = remote_man + ".up-" + ts
                sftp.put(args.manifest, tmp_man)
                old, new = shlex.quote(remote_man), shlex.quote(tmp_man)
                run("if [ -f %s ]; then cp -p %s %s.bak-%s; fi" % (old, old, old, ts))
                run("chmod 644 %s && mv -f %s %s" % (new, new, old))

        with op.open("https://xshy.top/update/version.json?n=" + ts, timeout=30) as response:
            pub = json.load(response)
        if pub != manifest:
            raise RuntimeError("公网清单与本地清单不一致")
        print("公网校验通过：%s / code %s，%d 个文件 SHA256 与大小全部一致" % (
            pub.get("version"), pub.get("code"), len(uploads)))
        return 0
    except Exception as exc:
        print("✗ " + str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
