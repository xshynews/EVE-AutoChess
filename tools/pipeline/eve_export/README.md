# EVE 原生资产离线导出工具（`eve_export`）

将 EVE Online Serenity 24.01（`ResFiles/`）中的舰船（SOF / 1P 皮肤 / 3P SKINR）与人物服装（PaperDoll）导出为 Godot 4.7 原生资产（`.glb` + PNG + JSON），**零 C#/DLL 运行时依赖**。

## 前置条件

1. `Node.js >= 20`（用于复用 `GrassRootAI/tools/space-assets` 的 GR2/BLACK/SOF 纯 JS 解析器）。
2. Python 3.9+（需 `Pillow`、`numpy`、`PyYAML`；如用 Anaconda 可在 `paths.local.json` 里指定 `python`）。
3. 在 `tools/pipeline/paths.local.json`（参考 `paths.local.example.json`，已 `.gitignore`）中配置 `grassroot_dir` 与 `eve_assets_dir`（或通过环境变量 `EVE_GRASSROOT_DIR` / `EVE_ASSETS_DIR` 传入）。

## 常用命令

```powershell
# 1. 导出全部 52 艘舰船（读取 tools/pipeline/_manifest/_ship_manifest.json 唯一真源）
#    仓库内随 PR 附带的 52 船采用分级分辨率：4–5 费（20 艘）--max-tex-size 1024，1–3 费（32 艘）--max-tex-size 512，
#    每艘最多 8 套 1P 皮肤，24 张 SKINR 图案；也可一次性全量按统一分辨率重导：
& <python> tools/pipeline/eve_export/export_sof_ships.py `
  --all --max-skins 8 --max-tex-size 1024 --max-skinr-patterns 24

# 或按需单船/小批重导
& <python> tools/pipeline/eve_export/export_sof_ships.py `
  --ships abaddon,ferox,myrmidon --max-skins 8 --max-tex-size 1024 --max-skinr-patterns 24

# 仅更新公共材质/图案库
& <python> tools/pipeline/eve_export/export_sof_ships.py --shared-only

# 2. 导出人物预设与额外服装（不含捏脸雕刻，含动态布料/长发示例）
& <python> tools/pipeline/eve_export/export_paperdoll.py `
  --presets amarrfemaleclothing,civiremaleclothing `
  --extra female:topouter/bodysuitau,female:hair/hair_bob_02,female:outer/robef01,female:bottomouter/skirtmilf01,female:hair/hair_long_01 `
  --max-tex-size 512

# 3. 原创舰船皮肤 DCC 创作包拆包 / 回灌
& <python> tools/pipeline/eve_export/skin_kit.py unpack `
  --ship abaddon --base-skin 2180_abaddon_blood_raiders `
  --out .pipeline_work/abaddon_kit --uv-size 2048

& <python> tools/pipeline/eve_export/skin_kit.py pack `
  --kit .pipeline_work/abaddon_kit --id custom_abaddon_my_skin

# 4. 校验自定义皮肤 / 穿搭 JSON 配方
& <python> tools/pipeline/eve_export/validate_custom_assets.py `
  assets/sof_ships/abaddon/skins assets/paperdoll/presets
```

完整规范与自定义创作指南见 [`docs/eve-native-pipeline-spec.md`](../../../docs/eve-native-pipeline-spec.md)。
