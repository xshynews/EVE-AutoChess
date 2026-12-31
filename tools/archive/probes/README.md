# 历史 probe 归档

这里保存 2026-12-31 从 `tools/probe_*` 根目录移出的旧探测脚本。

归档规则：
- 被 `run_verifies.sh`、代码、文档或其它保留的 probe 引用的脚本仍留在 `tools/` 根目录；
- 其余无人引用的 `probe_*` 按组（`.gd` / `.tscn` / `.uid`）整体移到这里，保留 git 历史；
- 移入后已把文件内对同批归档探针的 `res://tools/probe_*` 引用改写为对应归档路径；
- 这些是历史调试工具，不参与游戏运行、热更打包或验收；需要时可用 `godot --headless --path . res://tools/archive/probes/<名称>.tscn` 单独运行。

清单见 `ARCHIVE_MANIFEST.txt`。
