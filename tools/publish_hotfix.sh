#!/usr/bin/env bash
# =============================================================================
#  发布热更包（双包：脚本包 + 素材包）
#
#  ── 为什么是两个包（2026-11-28 用户拍板）────────────────────────────
#  客户端启动时会挂**两个** pck（`EveUpdater._try_mount()`）：
#      user://update.pck   ← 脚本包：scripts/ + data/ + build_info.json
#      user://assets.pck   ← 素材包：assets/* + .godot/imported/*
#  两者**路径互斥**，挂载是叠加语义 ⇒ 互不覆盖。
#  ⇒ 修脚本只发 1.4 MB 小包；改美术才发 327 MB 素材包。玩家不会为了一行
#    脚本修复被迫重下 327 MB，也不会因为发了小包让新素材回退。
#
#  ⚠️ 老客户端（基础包 ≤ b49 / 0.15.x）的 autoload 只会挂一个包，旧界面下载
#     超时只有 60 秒，拿不到新完整包的大体积素材 ⇒ 本清单**故意不提供 `pck`**
#     （写成空对象），老客户端旧界面会静默忽略，继续玩旧版不崩不黑屏；
#     新客户端用 `scripts` + `assets` 两段（顶层 code = 脚本包 code）。
#     老玩家需下载新完整包；之后的新完整包客户端才走双包清单。
#
#  ── 三种模式 ──────────────────────────────────────────────────────
#      PART=scripts  (默认)  只打脚本包；清单里 assets 字段沿用上次的值
#      PART=assets              只打素材包；脚本包仍会重打（1.4 MB，见下）
#      PART=both                两个都打
#
#  ⚠️ 为什么 PART=assets 也重打脚本包：顶层 `code` 每次发布 +1，老客户端
#     靠它判断更新。若只发素材包而不动 pck，老客户端会一直看到 code 落后。
#     重打 1.4 MB 脚本包让 code 追上，代价可忽略。
#
#  素材包 code 与脚本包 code **共用同一个顶层 code**（同一版本的两半）。
#  客户端各自用 `res://build_info.json` 和 `res://assets/build_info.json`
#  记账，所以只发脚本包时玩家不会重下素材包。
#
#  用法：
#      tools/publish_hotfix.sh                    # 脚本包（默认）
#      PART=assets tools/publish_hotfix.sh        # 素材包
#      PART=both   tools/publish_hotfix.sh        # 双包
#      DRY_RUN=1 tools/publish_hotfix.sh          # 只打包+算哈希，不上传
#
#  产出：
#      <OUT_DIR>/EVE-hotfix[-assets]-<版本>.pck   （本地留档）
#      build/version.json                          （服务器要的那份清单）
#      build/pack_state.json                       （两包各自的元信息，非 DRY_RUN 才写）
#      GitHub Release `hotfix-<版本>-b<code>` 上的同名 asset（part=both 时双包）
#
#  上传完之后还要让服务器拉下来（这一步需要 lighthouse 通道，见 docs/联机部署指南）
# =============================================================================
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="$(cd "${SCRIPT_DIR}/.." && pwd)"

local_cfg() {
  local f="${SCRIPT_DIR}/pipeline/paths.local.json" key="$1"
  [ -f "${f}" ] || return 1
  sed -n "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "${f}" | head -1
}

GODOT="${GODOT_BIN:-$(local_cfg godot_bin)}"
GODOT="${GODOT:-C:/godot/Godot_v4.7.2-stable_win64_console.exe}"
OUT_DIR="${OUT_DIR:-$(local_cfg export_dir)}"
REPO="${REPO:-xshynews/EVE-AutoChess}"
# 分发节点的公网地址（只出现在**运行时**的清单里，不入库成配置）
# [SRC] 2026-11-28 接入备案生效后切回标准 443（迁移当天临时绕行的 :8443 已弃用）。
PUBLIC_BASE="${PUBLIC_BASE:-https://xshy.top}"

[ -n "${OUT_DIR}" ] || { echo "✗ 没指定输出目录：设 OUT_DIR 或写 export_dir 到 paths.local.json" >&2; exit 2; }
mkdir -p "${OUT_DIR}"

VER="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "${PROJ}/project.godot" | head -1)"
[ -n "${VER}" ] || { echo "✗ 读不到 config/version" >&2; exit 2; }
CODE="$(sed -n 's/^version\/code=\([0-9]*\)/\1/p' "${PROJ}/export_presets.cfg" | head -1)"
[ -n "${CODE}" ] || { echo "✗ 读不到 export_presets.cfg 的 version/code" >&2; exit 2; }

# ── 模式开关 ─────────────────────────────────────────────────────────
PART="${PART:-scripts}"
case "${PART}" in
  scripts|assets|both) ;;
  *) echo "✗ PART 只能是 scripts / assets / both，收到：${PART}" >&2; exit 2 ;;
esac
# 兼容旧习惯：ASSETS=1 等价于 PART=both（旧版 ASSETS 包是脚本+素材全量）
if [ "${ASSETS:-0}" = "1" ]; then
  PART="both"
fi

SCRIPT_PKG="EVE-hotfix-${VER}-b${CODE}.pck"
ASSET_PKG="EVE-hotfix-assets-${VER}-b${CODE}.pck"
SCRIPT_PCk_LOWER="${SCRIPT_PKG}"   # 占位：文件名大小写统一，GDScript 不读这些

echo "版本 : ${VER} (code ${CODE})"
echo "模式 : PART=${PART}"
echo "输出 : ${OUT_DIR}/${SCRIPT_PKG}"
[ "${PART}" = "scripts" ] || echo "       ${OUT_DIR}/${ASSET_PKG}"
echo ""

# ── 版本文件 ─────────────────────────────────────────────────────────
# 根 build_info.json → 脚本包；assets/build_info.json → 素材包。
# ⚠️ 两者都必须导出前写好，挂载后客户端各自读到新版本号。
# ⚠️ assets/build_info.json 导出后必须删掉：否则下次导完整包(EXE/APK)会把它
#    带进基础包，新玩家开局就"已有素材包"，反而不会拉取真正的最新素材。
cat > "${PROJ}/build_info.json" <<EOF
{
  "_note": "导出时由 tools/publish_hotfix.sh / export_release.sh 自动重写。客户端 EveUpdater 读它决定是否需要热更，别手改。",
  "version": "${VER}",
  "code": ${CODE}
}
EOF
mkdir -p "${PROJ}/assets"
ASSETS_INFO="${PROJ}/assets/build_info.json"
cat > "${ASSETS_INFO}" <<EOF
{
  "_note": "素材包版本。由 tools/publish_hotfix.sh 导出素材包前重写，导出后删除，别手改。",
  "version": "${VER}",
  "code": ${CODE}
}
EOF

# ══════════════════════════════════════════════════════════════════
#  ★★ 2026-11-07 事故闸门：证明这份 pck 挂到**最老的客户端**上不会黑屏
# ══════════════════════════════════════════════════════════════════
GATE_PY="${PYBIN:-C:/Users/Administrator/.workbuddy/binaries/python/envs/default/Scripts/python.exe}"
[ -x "${GATE_PY}" ] || GATE_PY="python"
if ! "${GATE_PY}" "${PROJ}/tools/check_hotfix_safe.py"; then
  echo "" >&2
  echo "✗ 兼容性闸门不通过 —— 这份 pck 会让老客户端黑屏，已拒绝发布。" >&2
  echo "  背景：docs/事故-b39黑屏-2026-11-07.md" >&2
  rm -f "${ASSETS_INFO}"
  exit 1
fi
echo ""

PYBIN="${PYBIN:-C:/Users/Administrator/.workbuddy/binaries/python/envs/default/Scripts/python.exe}"
[ -x "${PYBIN}" ] || PYBIN="python"

# ── 公共：导出 + 瘦身 + 体积闸 ──────────────────────────────────────
# $1 = preset, $2 = 输出 pck, $3 = 瘦身参数串, $4 = 体积上限, $5 = 标签
pack_one() {
  local preset="$1" pck="$2" strip_args="$3" max_size="$4" label="$5"
  rm -f "${pck}"
  "${GODOT}" --headless --path "${PROJ}" --export-pack "${preset}" "${pck}" > /tmp/hotfix_pack_${label}.log 2>&1
  if [ ! -f "${pck}" ]; then
    echo "✗ ${label} 打包失败：" >&2
    tail -20 /tmp/hotfix_pack_${label}.log >&2
    return 1
  fi
  # 剥掉引擎强塞的 icudt/icon；脚本包额外剥 .godot/imported/（素材专属）。
  # 素材包用 --keep-prefix 白名单，只留 assets/ 与 .godot/imported/，
  # ⛔ 这是双包互斥的最后一道闸：exclude_filter 控不住引擎强塞的文件。
  # ⚠️ strip 的诊断信息必须丢掉：pack_one 的 stdout 会被 $(...) 捕获当返回值，
  #    混进任何文字都会让 `int(SIZE)` 崩（2026-11-28 踩过两次）。
  "${PYBIN}" "${PROJ}/tools/pck_strip.py" "${pck}" "${pck}.tmp" ${strip_args} --list \
    > /dev/null || {
    echo "✗ ${label} 瘦身失败" >&2
    rm -f "${pck}.tmp"
    return 1
  }
  mv -f "${pck}.tmp" "${pck}"
  # ⚠️ 用 stat 直接读文件大小，不走命令替换捕获 python 输出 —— 诊断信息
  # 混进 stdout 会污染变量（2026-11-28 踩过：int('输入 : ...') 直接崩）。
  local size
  size=$(stat -c%s "${pck}")
  if [ "${size}" -gt "${max_size}" ]; then
    echo "✗ ${label} ${size} 字节 > $(( max_size / 1048576 ))MB 上限。" >&2
    echo "  自查：python tools/pck_ls.py \"${pck}\" 看前几名是谁" >&2
    return 1
  fi
  echo "${size}"
}

# ── 1) 脚本包（每次都打，见头部说明）────────────────────────────────
SCRIPT_SIZE=$(pack_one "Hotfix" "${OUT_DIR}/${SCRIPT_PKG}" \
  "--drop-prefix .godot/imported/" 8388608 "scripts") || { rm -f "${ASSETS_INFO}"; exit 1; }
SCRIPT_SHA=$(sha256sum "${OUT_DIR}/${SCRIPT_PKG}" | cut -d' ' -f1)

# ── 2) 素材包（PART=assets/both 才打）───────────────────────────────
ASSET_SIZE=""
ASSET_SHA=""
if [ "${PART}" = "assets" ] || [ "${PART}" = "both" ]; then
  # 白名单：只留 assets/ 与 .godot/imported/（贴图的 .ctex 在后者）。
  # 4.8 + 星舰万象棋新素材后 .godot/imported 已涨到 ~600MB，旧 400MB 上限会把
  # 正常素材包拦死；放宽到 800MB（脚本包仍保持 8MB 上限）。
  ASSET_SIZE=$(pack_one "HotfixAssetsOnly" "${OUT_DIR}/${ASSET_PKG}" \
    "--keep-prefix assets/,.godot/imported/" 838860800 "assets") || { rm -f "${ASSETS_INFO}"; exit 1; }
  ASSET_SHA=$(sha256sum "${OUT_DIR}/${ASSET_PKG}" | cut -d' ' -f1)
fi
# 素材包导出完就删版本文件：别让它混进下一次完整包导出。
rm -f "${ASSETS_INFO}"

echo "脚本包 : ${SCRIPT_SIZE} 字节  sha=${SCRIPT_SHA:0:16}"
[ -z "${ASSET_SIZE}" ] || echo "素材包 : ${ASSET_SIZE} 字节  sha=${ASSET_SHA:0:16}"
echo ""

# ── 3+4) 状态文件 + version.json 一次生成 ──────────────────────────
#  ⚠️⚠️ 2026-11-28 踩坑：别把拼好的 JSON 字符串当 argv 传给 python -c ——
#     Git Bash 会把 `{"code":...}` 里的引号/大括号转义破坏 ⇒ JSONDecodeError。
#     所有参数一律走**环境变量**，python 内部自己拼 JSON。
#
#  状态文件记录两包各自的元信息：只发脚本包时，清单里的 assets 字段沿用
#  上次素材包的信息（否则玩家每次脚本更新都会被要求重下 327MB）。
#  ⚠️ DRY_RUN 不写状态文件：测试打包不能污染真实发布状态。
#  ⚠️ 包**不放自己的服务器**了（2026-10-30 定）：分发节点只有 4 Mbps 出网。
#  ⚠️ `url` 单值给 0.14.10 那批老客户端（只读单值），必须指向自建。
#  ⚠️ `pck` 顶层 code 必须等于脚本包 code —— 老客户端靠它判更新（见头注）。
GH_BASE="https://gh-proxy.com/https://github.com/${REPO}/releases/download"
TAG="hotfix-${VER}-b${CODE}"

STATE="${PROJ}/build/pack_state.json"
mkdir -p "${PROJ}/build"

export EV_STATE="${STATE}" EV_VER="${VER}" EV_CODE="${CODE}" \
       EV_SCRIPT_PKG="${SCRIPT_PKG}" EV_SCRIPT_SIZE="${SCRIPT_SIZE}" EV_SCRIPT_SHA="${SCRIPT_SHA}" \
       EV_ASSET_PKG="${ASSET_PKG}" EV_ASSET_SIZE="${ASSET_SIZE}" EV_ASSET_SHA="${ASSET_SHA}" \
       EV_GH_BASE="${GH_BASE}" EV_TAG="${TAG}" EV_PUBLIC_BASE="${PUBLIC_BASE}" \
       EV_OUT="${PROJ}/build/version.json" EV_DRY="${DRY_RUN:-0}"

"${PYBIN}" -c '
import json, os

env = os.environ
state_path = env["EV_STATE"]
out_path   = env["EV_OUT"]
ver   = env["EV_VER"]
code  = int(env["EV_CODE"])
script_pkg, script_size, script_sha = env["EV_SCRIPT_PKG"], int(env["EV_SCRIPT_SIZE"]), env["EV_SCRIPT_SHA"]
asset_pkg  = env["EV_ASSET_PKG"]
asset_size = env["EV_ASSET_SIZE"]
asset_sha  = env["EV_ASSET_SHA"]
gh, tag, base = env["EV_GH_BASE"], env["EV_TAG"], env["EV_PUBLIC_BASE"]

# 读上次状态
try:
    st = json.load(open(state_path, encoding="utf-8"))
except Exception:
    st = {}
prev_assets = st.get("assets", {})

# 本次是否打了素材包
has_assets = bool(asset_size)
if has_assets:
    assets_info = {"code": code, "version": ver, "pkg": asset_pkg,
                   "size": int(asset_size), "sha256": asset_sha}
else:
    assets_info = prev_assets

# 写状态（DRY_RUN 跳过）
if env["EV_DRY"] != "1":
    st["scripts"] = {"code": code, "version": ver, "pkg": script_pkg,
                     "size": script_size, "sha256": script_sha}
    st["assets"] = assets_info
    json.dump(st, open(state_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

def pack_meta(pkg, size, sha, c, version):
    tag_for = "hotfix-%s-b%d" % (version, int(c))
    return {"code": int(c), "urls": [gh + "/" + tag_for + "/" + pkg, base + "/update/pck/" + pkg],
            "url": base + "/update/pck/" + pkg, "size": int(size), "sha256": sha}

script_meta = pack_meta(script_pkg, script_size, script_sha, code, ver)
# [WHY] 2026-12-29 实测：客户端直连 gh-proxy 下 6MB 脚本包 30 秒仍 0 字节，120 秒超时后才回退自建站；
#       脚本包很小，把自建站放第一候选、gh-proxy 留作备用，玩家点更新可数秒内完成。
script_meta["urls"] = [script_meta["url"], script_meta["urls"][0]]

if assets_info:
    assets_meta = pack_meta(assets_info["pkg"], assets_info["size"],
                            assets_info["sha256"], int(assets_info.get("code", code)),
                            assets_info.get("version", ver))
    notes = "scripts and assets update"
else:
    assets_meta = {}
    notes = "scripts and data update (no assets)"

manifest = {"version": ver, "code": code, "channel": "stable", "notes": notes,
            "pck": {}, "scripts": script_meta, "assets": assets_meta, "relay": "xshy.top:27100"}
json.dump(manifest, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print("assets.code in manifest =", assets_meta.get("code", 0))
'

echo "清单 : build/version.json"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo ""
  echo "DRY_RUN=1 ⇒ 不推 GitHub，也不写 pack_state.json。"
  exit 0
fi

# ── 5) 推到 GitHub Release ──────────────────────────────────────────
# ⚠️ 必须走代理：直连 github 经常 CONNECT tunnel failed（见项目记忆）。
export HTTPS_PROXY="${HTTPS_PROXY:-http://127.0.0.1:10808}"
export HTTP_PROXY="${HTTP_PROXY:-http://127.0.0.1:10808}"

uploads=("${OUT_DIR}/${SCRIPT_PKG}")
[ -z "${ASSET_SIZE}" ] || uploads+=("${OUT_DIR}/${ASSET_PKG}")

if gh release view "${TAG}" --repo "${REPO}" >/dev/null 2>&1; then
  echo "Release ${TAG} 已存在 ⇒ 覆盖上传 asset"
  gh release upload "${TAG}" "${uploads[@]}" --repo "${REPO}" --clobber
else
  gh release create "${TAG}" "${uploads[@]}" --repo "${REPO}" \
    --title "热更包 V${VER}（PART=${PART}）" \
    --notes "脚本包 + 素材包（本次 PART=${PART}）。老客户端只读 pck 字段。

脚本 SHA256: ${SCRIPT_SHA}
素材 SHA256: ${ASSET_SHA:-未发布}" --latest=false
fi

echo ""
echo "✓ 已上传 https://github.com/${REPO}/releases/tag/${TAG}"
echo ""
echo "下一步（把包和清单送到服务器）："
echo "  1) 服务器拉包（⛔ 别直连 github：实测只有 2.8 KB/s，必须走 gh-proxy.com）："
echo "     wget -O /var/www/eve/update/pck/${SCRIPT_PKG} \\"
echo "       ${GH_BASE}/${TAG}/${SCRIPT_PKG}"
[ -z "${ASSET_SIZE}" ] || {
  echo "     wget -O /var/www/eve/update/pck/${ASSET_PKG} \\"
  echo "       ${GH_BASE}/${TAG}/${ASSET_PKG}"
}
echo "     拉完必须对 SHA256（脚本 ${SCRIPT_SHA}；素材 ${ASSET_SHA:-无}）"
echo "  2) 把 build/version.json 覆盖到 /var/www/eve/update/version.json"
echo "  3) 验收：curl -s https://xshy.top/update/version.json 应看到 code=${CODE}"
