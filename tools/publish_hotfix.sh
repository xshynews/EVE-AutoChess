#!/usr/bin/env bash
# =============================================================================
#  发布热更包（路线 C：脚本包 + 素材分块）
#
#  ── 路线 C（2026-12-31 起默认）────────────────────────────────────
#  客户端启动时会挂 user://update.pck + user://asset_chunks/*.pck：
#      scripts        ← 脚本包：scripts/ + data/ + build_info.json
#      chunks.items   ← 素材分块：模型/舰船/音频等 130+ 个静止小 PCK，
#                       每块有独立 code / sha256 / size / urls；客户端只下 code 变高的块。
#      assets         ← 旧的全量素材包，只给不支持分块的 ≤0.16.1.4 客户端回退用。
#  默认 PART=chunks：自动扫描 asset_chunks.py 的 content_sha，只重打并上传变化的素材块；
#  没改素材就只发 6MB 脚本包。models/<目录> 与 ships3d/<舰船> 各自成块，改一个模型只下几 MB。
#  ⛔ 不要再用 PART=assets 当日常发布；那是给老客户端的 600MB 全量兜底包。
#
#  ── 历史：双包（2026-11-28）──────────────────────────────────────
#      user://update.pck   ← 脚本包：scripts/ + data/ + build_info.json
#      user://assets.pck   ← 素材包：assets/* + .godot/imported/*
#  两者路径互斥，挂载是叠加语义。路线 C 客户端已不再挂全量 assets.pck，
#  改用 user://asset_chunks/ 下的小分块；旧客户端仍兼容 assets 字段。
#
#  ⚠️ 老客户端（基础包 ≤ b49 / 0.15.x）的 autoload 只会挂一个包，旧界面下载
#     超时只有 60 秒，拿不到新完整包的大体积素材 ⇒ 本清单**故意不提供 `pck`**
#     （写成空对象），老客户端旧界面会静默忽略，继续玩旧版不崩不黑屏；
#     新客户端用 `scripts` + `assets` 两段（顶层 code = 脚本包 code）。
#     老玩家需下载新完整包；之后的新完整包客户端才走双包清单。
#
#  ── 三种模式 ──────────────────────────────────────────────────────
#      PART=chunks  (默认)  脚本包 + 只重打变化的素材分块（推荐日常使用）
#      PART=scripts        只打脚本包；清单里的素材分块沿用上次状态
#      PART=assets         另发旧客户端用的全量素材包（600MB+），同时更新变化分块
#      PART=both           旧全量素材包 + 脚本包 + 变化分块（仅兼容旧客户端时用）
#
#  ⚠️ 为什么素材相关模式也重打脚本包：顶层 `code` 每次发布 +1，客户端靠它
#     判断脚本更新；脚本包只有几 MB，重打一次让版本号对齐。
#
#  素材分块的 code 与脚本包 code **共用同一个顶层 code**；未变化的块保留旧
#  code/sha/urls，客户端不会重下。缺少 build/pack_state.json 时必须恢复上次账本。
#  仅首次发布完整包时，用 asset_chunks.py build --init-baseline 建立基线。
#
#  用法：
#      tools/publish_hotfix.sh                    # 脚本 + 变化的素材分块（推荐）
#      PART=scripts tools/publish_hotfix.sh       # 强制只发脚本
#      PART=chunks  tools/publish_hotfix.sh       # 同上（默认）
#      PART=assets  tools/publish_hotfix.sh       # 兼容旧客户端：全量素材包
#      PART=both    tools/publish_hotfix.sh       # 兼容旧客户端：全量素材包+脚本
#      DRY_RUN=1 tools/publish_hotfix.sh          # 仅在 build/.hotfix-dry-run.* 内打包，不上传
#
#  产出：
#      <OUT_DIR>/EVE-hotfix[-assets]-<版本>.pck   （本地留档）
#      build/version.json                          （服务器要的那份清单）
#      build/pack_state.json                       （两包各自的元信息，非 DRY_RUN 才写）
#      GitHub Release `hotfix-<版本>-b<code>` 上的同名 asset（part=both 时双包）
#
#  上传完之后还要让服务器拉下来（这一步需要 lighthouse 通道，见 docs/联机部署指南）
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="$(cd "${SCRIPT_DIR}/.." && pwd)"

local_cfg() {
  local f="${SCRIPT_DIR}/pipeline/paths.local.json" key="$1"
  [ -f "${f}" ] || return 0
  sed -n "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "${f}" | head -1
}

GODOT="${GODOT_BIN:-$(local_cfg godot_bin)}"
GODOT="${GODOT:-C:/godot/Godot_v4.8-stable_win64_console.exe}"
if ! engine_version=$("${GODOT}" --version); then
  echo "✗ 找不到可运行的 Godot 4.8，请指定 GODOT_BIN" >&2
  exit 2
fi
if [[ ! "${engine_version}" =~ ^4\.8(\.|$) ]]; then
  echo "⚠️ 热更要求 Godot 4.8，当前为 ${engine_version} (${GODOT})" >&2
  [[ "${ALLOW_GODOT_MISMATCH:-0}" == 1 ]] || exit 2
fi
export GODOT_BIN="${GODOT}"   # check_hotfix_safe.py 也要用同一个 4.8 引擎
OUT_DIR="${OUT_DIR:-$(local_cfg export_dir)}"
REPO="${REPO:-xshynews/EVE-AutoChess}"
# 分发节点的公网地址（只出现在**运行时**的清单里，不入库成配置）
# [SRC] 2026-11-28 接入备案生效后切回标准 443（迁移当天临时绕行的 :8443 已弃用）。
PUBLIC_BASE="${PUBLIC_BASE:-https://xshy.top}"

PYBIN="${PYBIN:-C:/Users/Administrator/.workbuddy/binaries/python/envs/default/Scripts/python.exe}"
[ -x "${PYBIN}" ] || PYBIN="python"
DRY_RUN="${DRY_RUN:-0}"

VER="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "${PROJ}/project.godot" | head -1)"
[ -n "${VER}" ] || { echo "✗ 读不到 config/version" >&2; exit 2; }
CODE="$(sed -n 's/^version\/code=\([0-9]*\)/\1/p' "${PROJ}/export_presets.cfg" | head -1)"
[ -n "${CODE}" ] || { echo "✗ 读不到 export_presets.cfg 的 version/code" >&2; exit 2; }

# ── 模式开关 ─────────────────────────────────────────────────────────
PART="${PART:-chunks}"
case "${PART}" in
  chunks|scripts|assets|both) ;;
  *) echo "✗ PART 只能是 chunks / scripts / assets / both，收到：${PART}" >&2; exit 2 ;;
esac
# 兼容旧习惯：ASSETS=1 等价于 PART=both（旧版 ASSETS 包是脚本+素材全量）
if [ "${ASSETS:-0}" = "1" ]; then
  PART="both"
fi

SCRIPT_PKG="EVE-hotfix-${VER}-b${CODE}.pck"
ASSET_PKG="EVE-hotfix-assets-${VER}-b${CODE}.pck"
BUILD_DIR="${PROJ}/build"
STATE="${BUILD_DIR}/pack_state.json"
if [[ ! -s "${STATE}" ]]; then
  echo "✗ 缺少 ${STATE}，请恢复发布账本。完整包首次建档请用 asset_chunks.py build --init-baseline" >&2
  exit 2
fi
if [ "${DRY_RUN}" = "1" ]; then
  STAGE=$(mktemp -d "${BUILD_DIR}/.hotfix-dry-run.XXXXXX")
  BUILD_DIR="${STAGE}"
  OUT_DIR="${STAGE}"
else
  [ -n "${OUT_DIR}" ] || { echo "✗ 没指定输出目录：设 OUT_DIR 或写 export_dir 到 paths.local.json" >&2; exit 2; }
  mkdir -p "${OUT_DIR}"
  STAGE=$(mktemp -d "${BUILD_DIR}/.hotfix.XXXXXX")
fi
cleanup() {
  if [ "${DRY_RUN}" = "1" ]; then
    # 保留试打包产物供检查，清掉工程副本和候选账本。
    rm -rf -- "${STAGE:?}/project"
    rm -f "${STAGE}/pack_state.json"
  else
    rm -f "${ASSETS_INFO}" "${STAGE}/pack_state.json" "${STAGE}/remote.tsv"
    rmdir "${STAGE}"
  fi
}
trap cleanup EXIT

if [ "${DRY_RUN}" = "1" ]; then
  # Godot 从 res:// 读取版本文件。导入、导出和素材分块都用独立副本，
  # 避免改写原工程（包括已有的 assets/build_info.json）。
  "${PYBIN}" - "${PROJ}" "${STAGE}/project" <<'PY'
import shutil, sys

src, dst = sys.argv[1:]
shutil.copytree(src, dst, ignore=lambda path, names: {".git", "build"} if path == src else set())
PY
  PROJ="${STAGE}/project"
  mkdir -p "${PROJ}/build"
  cp "${STATE}" "${PROJ}/build/pack_state.json"
  STATE="${PROJ}/build/pack_state.json"
fi
ASSETS_INFO="${PROJ}/assets/build_info.json"

echo "版本 : ${VER} (code ${CODE})"
echo "模式 : PART=${PART}"
echo "输出 : ${OUT_DIR}/${SCRIPT_PKG}"
if [ "${PART}" = "assets" ] || [ "${PART}" = "both" ]; then echo "       ${OUT_DIR}/${ASSET_PKG}"; fi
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
if [ "${DRY_RUN}" = "1" ]; then
  cp "${PROJ}/build_info.json" "${STAGE}/build_info.json"
fi
rm -f "${ASSETS_INFO}"
if [ "${PART}" = "assets" ] || [ "${PART}" = "both" ]; then
  mkdir -p "${PROJ}/assets"
  cat > "${ASSETS_INFO}" <<EOF
{
  "_note": "旧版全量素材包版本。由 tools/publish_hotfix.sh 导出素材包前重写，导出后删除，别手改。",
  "version": "${VER}",
  "code": ${CODE}
}
EOF
fi

# ══════════════════════════════════════════════════════════════════
#  ★★ 2026-11-07 事故闸门：证明这份 pck 挂到**最老的客户端**上不会黑屏
# ══════════════════════════════════════════════════════════════════
if ! "${PYBIN}" "${PROJ}/tools/check_hotfix_safe.py"; then
  echo "" >&2
  echo "✗ 兼容性闸门不通过 —— 这份 pck 会让老客户端黑屏，已拒绝发布。" >&2
  echo "  背景：docs/事故-b39黑屏-2026-11-07.md" >&2
  rm -f "${ASSETS_INFO}"
  exit 1
fi
echo ""

# ── 公共：导出 + 瘦身 + 体积闸 ──────────────────────────────────────
# $1 = preset, $2 = 输出 pck, $3 = 瘦身参数串, $4 = 体积上限, $5 = 标签
pack_one() {
  local preset="$1" pck="$2" strip_args="$3" max_size="$4" label="$5"
  local log="/tmp/hotfix_pack_${label}.log"
  if [ "${DRY_RUN}" = "1" ]; then log="${STAGE}/hotfix_pack_${label}.log"; fi
  rm -f "${pck}" || return 1
  if ! "${GODOT}" --headless --path "${PROJ}" --export-pack "${preset}" "${pck}" \
      > "${log}" 2>&1 || [ ! -s "${pck}" ]; then
    echo "✗ ${label} 打包失败：" >&2
    tail -20 "${log}" >&2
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
  mv -f "${pck}.tmp" "${pck}" || return 1
  # ⚠️ 用 stat 直接读文件大小，不走命令替换捕获 python 输出 —— 诊断信息
  # 混进 stdout 会污染变量（2026-11-28 踩过：int('输入 : ...') 直接崩）。
  local size
  size=$(stat -c%s "${pck}") || return 1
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
#  状态文件记录 scripts / chunks / assets 各自的元信息：只发脚本包时，清单里
#  的素材分块和 assets 字段沿用上次状态（玩家不会每次都被要求重下素材）。
#  ⚠️ DRY_RUN 不写状态文件：测试打包不能污染真实发布状态。
#  ⚠️ 包**不放自己的服务器**了（2026-10-30 定）：分发节点只有 4 Mbps 出网。
#  ⚠️ `url` 单值给 0.14.10 那批老客户端（只读单值），必须指向自建。
#  ⚠️ `pck` 顶层 code 必须等于脚本包 code —— 老客户端靠它判更新（见头注）。
GH_BASE="https://gh-proxy.com/https://github.com/${REPO}/releases/download"
TAG="hotfix-${VER}-b${CODE}"

CHUNKS_JSON="${BUILD_DIR}/chunks_manifest.json"
CHUNK_UPLOADS_FILE="${BUILD_DIR}/_chunk_uploads.txt"
rm -f "${CHUNKS_JSON}" "${CHUNK_UPLOADS_FILE}"

# ── 2.5) 素材分块（路线 C：只重打 content_sha 变化的块；scripts 模式跳过）──
if [ "${PART}" != "scripts" ]; then
  # 只生成候选清单，账本由本脚本在远端验收后一次性替换。
  CHUNK_FLAGS="--dry-run"
  [ "${CHUNKS_FORCE:-0}" = "1" ] && CHUNK_FLAGS="${CHUNK_FLAGS} --force"
  "${PYBIN}" "${PROJ}/tools/asset_chunks.py" build \
    --out-dir "${OUT_DIR}" --code "${CODE}" --version "${VER}" \
    --state "${STATE}" --out-json "${CHUNKS_JSON}" \
    --built-list "${CHUNK_UPLOADS_FILE}" \
    --public-base "${PUBLIC_BASE}" --gh-base "${GH_BASE}" --tag "${TAG}" \
    ${CHUNK_FLAGS} || {
    echo "✗ 素材分块打包失败" >&2
    rm -f "${ASSETS_INFO}"
    exit 1
  }
  [ -f "${CHUNK_UPLOADS_FILE}" ] || : > "${CHUNK_UPLOADS_FILE}"
fi

export EV_PENDING="${STAGE}/pack_state.json" EV_STATE="${STATE}" EV_VER="${VER}" EV_CODE="${CODE}" \
       EV_SCRIPT_PKG="${SCRIPT_PKG}" EV_SCRIPT_SIZE="${SCRIPT_SIZE}" EV_SCRIPT_SHA="${SCRIPT_SHA}" \
       EV_ASSET_PKG="${ASSET_PKG}" EV_ASSET_SIZE="${ASSET_SIZE}" EV_ASSET_SHA="${ASSET_SHA}" \
       EV_CHUNKS_JSON="${CHUNKS_JSON}" \
       EV_GH_BASE="${GH_BASE}" EV_TAG="${TAG}" EV_PUBLIC_BASE="${PUBLIC_BASE}" \
       EV_OUT="${BUILD_DIR}/version.json"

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
chunks_json = env.get("EV_CHUNKS_JSON", "")

# 读失败必须终止，脚本模式也不能用空清单覆盖历史分块。
with open(state_path, encoding="utf-8") as f:
    st = json.load(f)
prev_assets = st.get("assets", {})
prev_chunks = st["chunks"]
if prev_chunks.get("schema", 1) != 1 or not isinstance(prev_chunks.get("items"), list) or not prev_chunks["items"]:
    raise SystemExit("无效的素材基线，请恢复上次发布账本")

# 本次是否打了旧客户端用的全量素材包
has_assets = bool(asset_size)
if has_assets:
    assets_info = {"code": code, "version": ver, "pkg": asset_pkg,
                   "size": int(asset_size), "sha256": asset_sha}
else:
    assets_info = prev_assets

# 路线 C 分块清单：本次跑过 asset_chunks.py 就用新生成的，否则沿用状态
if chunks_json and os.path.isfile(chunks_json):
    with open(chunks_json, encoding="utf-8") as f:
        chunks_spec = json.load(f)
else:
    chunks_spec = prev_chunks if isinstance(prev_chunks, dict) else {"schema": 1, "items": []}
items = chunks_spec.get("items", []) if isinstance(chunks_spec, dict) else []
changed_chunks = sum(1 for i in items if isinstance(i, dict) and i.get("pkg") and int(i.get("code", 0)) == code)

# 仅在同一文件系统的暂存目录里生成候选账本。
st["scripts"] = {"code": code, "version": ver, "pkg": script_pkg,
                 "size": script_size, "sha256": script_sha}
st["assets"] = assets_info
st["chunks"] = chunks_spec
with open(env["EV_PENDING"], "w", encoding="utf-8") as f:
    json.dump(st, f, ensure_ascii=False, indent=2)

def pack_meta(pkg, size, sha, c, version):
    tag_for = "hotfix-%s-b%d" % (version, int(c))
    return {"code": int(c), "urls": [base + "/update/pck/" + pkg, gh + "/" + tag_for + "/" + pkg],
            "url": base + "/update/pck/" + pkg, "size": int(size), "sha256": sha}

script_meta = pack_meta(script_pkg, script_size, script_sha, code, ver)

if assets_info:
    assets_meta = pack_meta(assets_info["pkg"], assets_info["size"],
                            assets_info["sha256"], int(assets_info.get("code", code)),
                            assets_info.get("version", ver))
    # 旧全量素材包 600MB，仍按原约定先走 gh-proxy、自建站兜底。
    tag_a = "hotfix-%s-b%d" % (assets_info.get("version", ver), int(assets_info.get("code", code)))
    assets_meta["urls"] = [gh + "/" + tag_a + "/" + assets_info["pkg"],
                           base + "/update/pck/" + assets_info["pkg"]]
else:
    assets_meta = {}

if changed_chunks:
    notes = "scripts and %d asset chunk(s) update" % changed_chunks
elif items:
    notes = "scripts update (asset chunks unchanged)"
else:
    notes = "scripts and data update (no assets)"

manifest = {"version": ver, "code": code, "channel": "stable", "notes": notes,
            "pck": {}, "scripts": script_meta, "assets": assets_meta,
            "chunks": chunks_spec, "relay": "xshy.top:27100"}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(manifest, f, ensure_ascii=False, indent=2)
print("assets.code in manifest =", assets_meta.get("code", 0),
      "| chunks =", len(items), "| changed chunks at code", code, "=", changed_chunks)
'
echo "清单 : ${EV_OUT}"

if [ "${DRY_RUN}" = "1" ]; then
  echo ""
  echo "DRY_RUN=1 ⇒ 产物仅保存在 ${STAGE}，未上传或更新发布账本。"
  exit 0
fi

# ── 5) 推到 GitHub Release ──────────────────────────────────────────
# ⚠️ 必须走代理：直连 github 经常 CONNECT tunnel failed（见项目记忆）。
export HTTPS_PROXY="${HTTPS_PROXY:-http://127.0.0.1:10808}"
export HTTP_PROXY="${HTTP_PROXY:-http://127.0.0.1:10808}"

uploads=("${OUT_DIR}/${SCRIPT_PKG}")
[ -z "${ASSET_SIZE}" ] || uploads+=("${OUT_DIR}/${ASSET_PKG}")
if [ -f "${CHUNK_UPLOADS_FILE}" ]; then
  while IFS= read -r pkg; do
    [ -n "${pkg}" ] && uploads+=("${OUT_DIR}/${pkg}")
  done < "${CHUNK_UPLOADS_FILE}"
fi

if gh release view "${TAG}" --repo "${REPO}" >/dev/null 2>&1; then
  echo "Release ${TAG} 已存在 ⇒ 覆盖上传 asset"
  gh release upload "${TAG}" "${uploads[@]}" --repo "${REPO}" --clobber || {
    echo "✗ Release 上传失败，保留旧账本" >&2
    exit 1
  }
else
  gh release create "${TAG}" "${uploads[@]}" --repo "${REPO}" \
    --title "热更包 V${VER}（PART=${PART}）" \
    --notes "本次 PART=${PART}：脚本包 + 素材分块（路线 C）。素材只上传本次变化的块。

脚本 SHA256: ${SCRIPT_SHA}
旧全量素材 SHA256: ${ASSET_SHA:-未发布}" --latest=false || {
    echo "✗ Release 创建失败，保留旧账本" >&2
    exit 1
  }
fi

# 分页取回远端所有 asset，逐一核对上传状态、字节数和 SHA256。
release_id=$(gh api "repos/${REPO}/releases/tags/${TAG}" --jq .id)
[[ "${release_id}" =~ ^[0-9]+$ ]] || { echo "✗ 无法读取 Release ID" >&2; exit 1; }
gh api --paginate "repos/${REPO}/releases/${release_id}/assets?per_page=100" \
  --jq '.[] | [.name, .state, .size, .digest] | @tsv' > "${STAGE}/remote.tsv"
"${PYBIN}" - "${STAGE}/remote.tsv" "${uploads[@]}" <<'PY'
import json, os, sys

with open(sys.argv[1], encoding="utf-8") as f:
    remote = dict((row[0], row[1:]) for row in (line.rstrip("\r\n").split("\t") for line in f))
with open(os.environ["EV_PENDING"], encoding="utf-8") as f:
    candidate = json.load(f)
entries = [candidate["scripts"], candidate["assets"], *candidate["chunks"]["items"]]
expected = {item["pkg"]: item for item in entries if item.get("pkg")}
for path in sys.argv[2:]:
    name = os.path.basename(path)
    spec = expected[name]
    if remote.get(name) != ["uploaded", str(spec["size"]), "sha256:" + spec["sha256"]]:
        raise SystemExit("✗ 远端文件缺失或校验失败，保留旧账本: " + name)
print("✓ GitHub 已核对 %d 个文件" % (len(sys.argv) - 2))
os.replace(os.environ["EV_PENDING"], os.environ["EV_STATE"])
PY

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
if [ -s "${CHUNK_UPLOADS_FILE}" ]; then
  echo "  1b) 本次新增/变化的素材分块（同样放到 /var/www/eve/update/pck/，逐个核对清单里的 sha256）："
  while IFS= read -r pkg; do
    [ -n "${pkg}" ] && echo "     ${OUT_DIR}/${pkg}"
  done < "${CHUNK_UPLOADS_FILE}"
fi
echo "     拉完必须对 SHA256（脚本 ${SCRIPT_SHA}；素材 ${ASSET_SHA:-无}；分块以 version.json 的 chunks.items 为准）"
echo "  2) 把 build/version.json 覆盖到 /var/www/eve/update/version.json"
echo "  3) 验收：curl -s https://xshy.top/update/version.json 应看到 code=${CODE}"
