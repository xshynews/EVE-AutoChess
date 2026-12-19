# EVE 原生渲染管线规范（舰船 SOF/SKINR + 人物 PaperDoll）

> 目标：在 `EVE-AutoChess`（Godot 4.7.2，纯 GDScript + `.gdshader`，零 C#/DLL）中按 **EVE Online Serenity 24.01 (build 3557205)** 原版着色器与资产语义实现**舰船皮肤（1P + 3P SKINR）**与**人物模型及服装（PaperDoll，不含捏脸）**两条原生管线，同时支持按同一标准自由创作新皮肤、新涂装与新穿搭。

---

## 1. 总体约束与兼容性

- **渲染后端**：同时兼容桌面 `Forward Plus`（D3D12/Vulkan）与移动端 `gl_compatibility`（GLES3，`etc2_astc`）。
  - 所有片元着色器严格控制在 GLES3 最小 **16 个纹理采样单元** 以内。
  - **D3D12 + Intel Arc 兼容（遵循提交 `91b4450` / `487c304`）**：所有透明着色器（`ship_sof_glass`、`pd_avatar_trans`、`pd_hair_trans`）均不使用 `discard`，改用 `alive` 遮罩乘入输出；不透明船体/人物着色器与原版 `ship_hull.gdshader` / `fx_debris.gdshader` 一致，保留 `discard` 用于击毁溶解与 `alpha_cutout` / `CutMaskMap` 以避免深度排序错叠。
  - PaperDoll 纹理合成器采用 **A/B 乒乓 `SubViewport` + `blend_disabled` 显式读写 `dst_tex`**，不依赖 D3D11 独立 Alpha 混合方程，保证 D3D12 与 GLES3 逐像素一致。
- **向后兼容**：保留旧 `assets/ships3d/<id>.glb` 与 `EveShipMaterial` 不动（保证 `tools/verify_ship_assets.tscn` 及 `_gen_ship_index.py` 回归全绿）。新管线资产全部放在 `assets/sof_ships/` 与 `assets/paperdoll/`；`EveShipModel.instantiate()` 优先启用 SOF 模型（可通过 `prefer_sof=false` 关闭）并在缺失时无缝退回旧 `.glb`。
- **路径与版权**：
  - 所有离线导出脚本禁止硬编码本机绝对路径，统一经 `tools/pipeline/_paths.py` 解析（优先级：环境变量 > `tools/pipeline/paths.local.json` > 默认值）。
  - 原始 `ResFiles` 缓存与中间产物留在 `.pipeline_work/`（已 `.gitignore`），不提交入库。EVE 相关美术素材著作权归 **Fenris Creations**（原 CCP Games）所有，遵循仓库根目录 `README.md` 版权声明。
  - 文本文件统一 UTF-8 + LF（`.editorconfig` / `.gitattributes`），导出生成的数据 JSON 与 `.import` 已在 `.gitattributes` 中标记为 `linguist-generated=true`。
- **已知边界**：
  - 不包含捏脸雕刻 UI 与面部骨骼表情编辑器（仍支持导出 `.gr2` 自带的 `TuckShape` / `DrapeShape` / `HairMeshShape` 与血统预设 BlendShape）。
  - 不包含投影式贴花盒（`decalv5` / `decalglowv5` / `decalcounterv5` 徽标与击杀标投影）与 `skinned_fx*v5` 特效子区。
  - EVE Serenity 24.01 `ResFiles` 中不含可复用的 `Tr2Cloth` / `NvCloth` / `APEX` 资产；动态布料与长发物理改由 Godot 原生纯 GDScript XPBD/Verlet 求解器 `EvePdCloth`（不依赖 `SoftBody3D`，兼容 `Jolt Physics` 及 D3D12/GLES3）实现，详见第 4.4 节。

---

## 2. 坐标系与尺度约定

- **EVE Trinity `.gr2`**：右手系、`+Y` 朝上、`+Z` 为舰艏/人物正面、`-Z` 为舰艉/背面，单位均为 **米**。
- **glTF 2.0 / Godot 4**：同样为右手系、`+Y` 朝上。导出器 `gr2_to_glb.mjs` **1:1 保留顶点、法线、切线、四元数与 `InverseWorldTransform`**，不做镜像翻转：
  - 舰船：原始米制尺寸，舰艏 `+Z`，船背 `+Y`。`EveCustomMask`（SKINR 图案投影矩阵）的局部坐标与 `.glb` 顶点完全重合。`EveShipVisual._build_hull_model()` 检测到节点元数据 `sof_canonical_axes = true` 时，跳过旧 `EveShipYawTable`，直接用 `(bow = +Z, up = +Y)` 烘焙 `_bow_align`。
  - 人物：站立高度约 `1.65~1.85 m`，脚底近 `y = 0`，面朝 `+Z`。
- **打包球面 TBN（舰船 `.gr2`）**：原版 `Tangent` 为 `u8x4` 归一化向量，离线导出时按 `quadv5` 顶点着色器反汇编公式精确展开为 glTF 标准 `NORMAL (vec3)` + `TANGENT (vec4, w = ±1 副切线手性)`：
  ```glsl
  vec4 a = v_tan_u8norm * 6.2831853 - 3.14159265;
  vec3 T = vec3(abs(sin(a.y)) * cos(a.x), abs(sin(a.y)) * sin(a.x), cos(a.y));
  vec3 B = vec3(abs(sin(a.w)) * cos(a.z), abs(sin(a.w)) * sin(a.z), cos(a.w));
  vec3 N = cross(T, B) * ((a.y > 0.0 && a.w > 0.0) ? 1.0 : -1.0);
  ```

---

## 3. 舰船 SOF / SKINR 管线规范

### 3.1 目录结构

```text
assets/sof_ships/
├── _shared/
│   ├── catalog.json          # SKINR 材质库、图案库、17 派系 AREA_MAPS、默认配置
│   ├── textures/             # 公共贴图（dirtdetailnoise.png, noise.png, 50gray.png, black.png, white.png, oil_lut.png 等）
│   └── patterns/             # SKINR / 1P 图案掩膜 PNG（灰度/RGBA）
└── <ship_id>/                # 与 _typeids.json / EveShip.ship_key 一致，如 abaddon
    ├── hull.glb              # LOD0（可选含骨架与多材质 surface，顺序对应 PrimaryTopology.Groups）
    ├── ship.json             # 船体元数据：type_id, dna, faction_id, ellipsoid, bounds, areas[], patterns[]
    ├── textures/
    │   ├── *_albedo.png      # sRGB（source_color）
    │   ├── *_normal.png      # 线性 RG 切线法线（hint_normal / 无 sRGB）
    │   ├── *_rmpg.png        # 线性通道打包：R=RoughnessMap(光泽乘子), G=MaterialMap, B=PaintMaskMap, A=GlowMap
    │   ├── *_dirt.png        # 可选：线性 DirtMap（R=灰尘遮罩）
    │   └── *_detail*.png     # 可选：quaddetailv5 / quadsailsv5 细节贴图
    └── skins/
        ├── default.json      # 基础涂装（可选，与 ship.json 默认参数一致）
        └── <skin_id>.json    # 1P 官方皮肤或自定义皮肤配方
```

### 3.2 `rmpg` 通道打包与 GLES3 采样器预算

| 通道 | 对应原版贴图 | 色彩空间 | 语义 |
| --- | --- | --- | --- |
| `R` | `RoughnessMap` | Linear | 光泽度乘子（`gloss = mtlGloss * rmpg.r`） |
| `G` | `MaterialMap` | Linear | 4 槽材质分区权重（0, 1/3, 2/3, 1） |
| `B` | `PaintMaskMap` | Linear | 漆面覆盖遮罩（`paint = rmpg.b * GeneralData.x`） |
| `A` | `GlowMap` | Linear | 自发光强度（`pow(rmpg.a, 2.4)`） |

单 Pass 采样器计数（均 `<= 10`，远低于 GLES3 下限 16）：
- `ship_sof_quad.gdshader`：`albedo`, `normal`, `rmpg`, `dirt`, `dust_noise`, `pattern1`, `pattern2`, `env_map`，以及可选 `orm_tex`、`emissive_tex` = **10**。
- `ship_sof_quad_detail.gdshader`：在基础 8 张上（去掉 `dust_noise` 合并进 `dirt`）加 `detail1..3` = **10**。
- `ship_sof_heat` / `sails` / `oil` / `glass`：均 `<= 9`。
- 4 套内置原创皮肤模板着色器（`scripts/visual/sof/templates/`）：`iridescent` / `pulse_flow` / `galactic` / `hologram` 均为 **9**。

### 3.3 皮肤 / 涂装 JSON 配方（`ship_skin.schema.json`）

同时支持 **1P 官方皮肤**、**3P SKINR 配方** 与 **用户自定义皮肤**，支持从 `res://assets/sof_ships/<id>/skins/*.json` 和 `user://custom_skins/*.json` 加载：

```json
{
  "schema_version": 1,
  "id": "custom_gold_crimson",
  "name": "赤金定制涂装",
  "kind": "custom",
  "ship_ids": ["abaddon"],
  "dna": "ab3_t1:amarrbase:amarr",
  "blend_mode": "overlay",
  "glow_color": [3.8, 1.4, 0.4, 1.0],
  "heat_glow_color": [4.5, 1.8, 0.3, 1.0],
  "dirt_level": -0.5,
  "general_data": [1.0, 1.0, 0.0, 0.0],
  "materials": {
    "1": { "diffuse": [0.35, 0.03, 0.03], "fresnel": [0.06, 0.02, 0.02], "gloss": 0.72, "dust": [0.08, 0.06, 0.05] },
    "2": { "ref": "gold_metallic_polished" },
    "3": { "diffuse": [0.04, 0.04, 0.05], "fresnel": [0.18, 0.18, 0.20], "gloss": 0.55 },
    "4": { "diffuse": [0.0, 0.0, 0.0], "fresnel": [1.0, 0.75, 0.35], "gloss": 0.88 }
  },
  "skinr_slots": {
    "primary_nanocoating": { "ref": "..." },
    "secondary_nanocoating": { "ref": "..." },
    "tertiary_nanocoating": { "ref": "..." },
    "tech_area": { "ref": "..." },
    "pattern_material": { "diffuse": [0.95, 0.78, 0.30], "fresnel": [1.0, 0.82, 0.40], "gloss": 0.90 },
    "secondary_pattern_material": { "diffuse": [0.02, 0.02, 0.02], "fresnel": [0.04, 0.04, 0.04], "gloss": 0.20 }
  },
  "patterns": [
    {
      "texture": "res://assets/sof_ships/_shared/patterns/stripes_01.png",
      "material": { "diffuse": [0.92, 0.72, 0.25], "fresnel": [1.0, 0.80, 0.38], "gloss": 0.88 },
      "target_areas": [1, 1, 0, 0],
      "mirrored": true,
      "projection_u": "repeat",
      "projection_v": "clamp",
      "projection": { "yaw": 0.5, "pitch": 0.0, "twist": 0.25, "offset_x": 0.0, "offset_y": 0.0, "scale_ratio": 0.45 }
    }
  ],
  "area_overrides": []
}
```

- `materials` 的键 `"1".."4"` 直接对应着色器 `Mtl1..4`（用于 1P 与精确微调）。
- `skinr_slots` 的 4 个船体槽位自动经原版 17 派系 `AREA_MAPS` 映射到 `Mtl1..4`（如艾玛 `[4,1,2,3]`、加达里 `[3,2,4,1]`）。
- `patterns[0..1]` 既支持 `projection`（SKINR 椭球参数 `yaw/pitch/twist/offset_x/offset_y/scale_ratio`），也支持原版 `transform: { position, rotation, scaling }` 直接指定 `EveCustomMask`。
- `projection_u / projection_v` 忠实沿用 CCP 映射：`"clamp"` → 越界返回 `0`（`TA_BORDER`）；`"repeat"` → 周期平铺（`TA_WRAP`）；`"border"` → 边缘夹取（`TA_CLAMP`）。
- `blend_mode` 支持全部 5 种原版模式：`overlay` (0)、`subtract` (1)、`exclusion` (2)、`nested` (3)、`nested_inverted` (4)。
- `materials` / `patterns` 中的 `diffuse` / `fresnel` / `dust` / `glow_color` 均为 **线性空间** 数值（与 EVE SOF `vectorParameters` 及 `.black` 材质一致）。

### 3.4 着色器映射与击毁溶解

| 原版 `.fx`（含 `skinned_` 前缀） | Godot `.gdshader`（`scripts/visual/sof/`） |
| --- | --- |
| `quadv5`, `quadenvironmentv5`, `quadwreckv5` | `ship_sof_quad.gdshader` |
| `quaddetailv5` | `ship_sof_quad_detail.gdshader` |
| `quadheatv5`, `quadheatdetailv5` | `ship_sof_heat.gdshader` |
| `quadsailsv5` | `ship_sof_sails.gdshader` |
| `quadglassv5` | `ship_sof_glass.gdshader` |
| `quadoilv5` | `ship_sof_oil.gdshader` |

所有船体着色器均 `#include "res://scripts/visual/fx_hull_destruction.gdshaderinc"` 并响应 `death_active / age / death_seed / death_center / death_extent`，无缝兼容 `EveBattleFx` 舰船爆毁溶解效果。

### 3.5 原创皮肤 DCC 工作流（`full_pbr` / `shader_override` / `attachments` / `skin_kit.py`）

除 1P 与 3P SKINR 4 槽换色外，`ship_skin.schema.json` 与 `EveSofShip` 额外提供面向美术原创新皮肤的 4 项扩展字段（均向后兼容）：

- `pbr_mode`：`"sof_4slot"`（默认，原版 4 槽 Spec-Gloss）或 `"full_pbr"`（全彩 Metal-Rough PBR 直通，配合 `area_overrides[].textures.orm`（`R=AO, G=Roughness, B=Metallic`）与可选 `emissive`（sRGB RGB 自发光）；无显式 `shader_override` 时非玻璃子区自动切到 `ship_sof_quad.gdshader` 以保持全船一致）。
- `shader_override` / `shader_params`：支持皮肤级与 `area_overrides` 子区级切换（皮肤级自动跳过 `quad_glass`）。可填别名或 `res://` / 相对 `.gdshader` 路径。内置 4 套模板（`scripts/visual/sof/templates/`，均含 `fx_hull_destruction` 溶解与 9 个采样器）：
  - `iridescent`（`ship_skin_iridescent.gdshader`）：薄膜干涉变色龙/极光漆。
  - `pulse_flow`（`ship_skin_pulse_flow.gdshader`）：滚动图案流光、轴向能量波与菲涅尔边缘光。
  - `galactic`（`ship_skin_galactic.gdshader`）：视差星云窗与双层程序化闪烁星点。
  - `hologram`（`ship_skin_hologram.gdshader`）：三平面六边形网格、扫描线、轴向扫光与轻微抖动。
- `attachments[]`：挂在船体 `_SkinAttachments` 下的 3D 挂件（`{ "name", "scene", "position", "rotation_deg", "scale" }`），切换皮肤或 `reset_to_default()` 时自动清理。
- **DCC 拆包/回灌 CLI（`tools/pipeline/eve_export/skin_kit.py`）**：
  - `unpack`：导出一套完整美术创作包（`hull.glb`、拆分为 4 张 L8 灰度的 `rmpg_r/g/b/a.png`、`albedo/normal/dirt.png`、透明 `ref_uv_wireframe.png`、4 槽着色 `ref_material_slots.png`、`skin.meta.json`、`README_ARTIST.md`、`open_in_blender.py`）。
  - `pack`：重新合并 `rmpg_r/g/b/a.png`（及可选 `ao/roughness/metallic.png` → `orm.png`），按 SHA-1 / 像素与基础贴图去重（仅复制改动贴图），剥离 `_kit_*` 内部键并自动执行 `validate_custom_assets.py` 校验。
  - **实时热重载**：`scenes/dev/sof_ship_preview.tscn` 支持直接加载 Kit 目录并在内存中打包通道（每 `0.8s` 轮询变更），无需先执行 `pack` 或重新导入 Godot 资源；同时提供 4 槽完整 `Diffuse / Fresnel / Gloss`、4 种质感预设、1,347 官方材质检索、对比原版开关与 `512×320` 缩略图导出。

---

## 4. 人物 PaperDoll 与服装管线规范

### 4.1 目录结构

```text
assets/paperdoll/
├── _shared/
│   ├── catalog.json           # DesiredOrder, MakeupGroups, TuckMapping, SkinTypeColors, clothingRules, parts 索引
│   ├── skeleton_female.glb    # masterSkeletonFemale（136 骨骼，根 Root）
│   ├── skeleton_male.glb      # masterSkeletonMale
│   ├── textures/              # brdflibrary.png, ndotllibrary.png, headtangents.png, flatnormal.png, 50gray.png, stub.png, noise1d.png, 反射贴图
│   └── patterns/              # 服装印花 *_z.png
├── parts/
│   └── <gender>/              # female | male
│       └── <category>/        # head, topinner, topouter, bottomouter, feet, hands, hair, makeup, ...
│           └── <part_slug>/   # 如 bodysuitau（含子组时用 _ 连接，如 eyeshadow__eyeshadow_10）
│               ├── part.json  # respath, category, group, colorize, mesh, areas[], maps{}, variations{}, color_variations{}, metadata{}
│               ├── mesh.glb   # 可选：蒙皮网格（含 UV0/UV1、remapped JOINTS_0、WEIGHTS_0、可选 MorphTargets）
│               └── textures/  # 转换后的 PNG；l8/l8a8/cutout 记录在 part.json
└── presets/
    └── <preset_id>.json       # 血统/套装预设（如 amarr_female, civire_male, custom_aura_female）
```

### 4.2 图集 UV 分区与贴图元数据

默认分辨率：桌面 `Diffuse / Specular / Normal = 1024×512`（移动端自动降档为 `512×256`），`CutMaskMap = 512×256`。

| 区域 | `[u0, v0, u1, v1]` |
| --- | --- |
| `body` | `[0.0, 0.0, 0.5, 1.0]` |
| `head` | `[0.5, 0.0, 1.0, 0.5]` |
| `hair` | `[0.5, 0.5, 0.75, 1.0]` |
| `accessories` | `[0.75, 0.5, 1.0, 1.0]`（再按部件 `ul_uvs`/`lr_uvs` 细分） |

`part.json` 中每张贴图记录为：
```json
{ "path": "res://assets/paperdoll/parts/.../colorize_body_z.png", "l8": true, "l8a8": false, "cutout": [0.0, 0.0, 1.0, 1.0] }
```
其中 `cutout = [oFFs.x/1e6, oFFs.y/1e6, pHYs.x/1e6, pHYs.y/1e6]`，保留原版 PNG 偏移/裁剪窗口及 `L8`/`L8A8` 格式语义（避免 Godot 导入成 RGBA 后丢失通道解包规则）。

### 4.3 人物穿搭 JSON 配方（`character_outfit.schema.json`）

支持从 `res://assets/paperdoll/presets/*.json` 和 `user://custom_characters/*.json` 加载：

```json
{
  "schema_version": 1,
  "id": "custom_pilot_01",
  "name": "艾玛女舰长",
  "gender": "female",
  "bloodline": "amarr_amarr",
  "skin_tone": "c5",
  "hair_darkness": 0.25,
  "auto_fill_nude": true,
  "modifiers": [
    { "path": "head/head_generic" },
    { "path": "skintype/aa" },
    { "path": "topouter/bodysuitau", "color_variation": "aura", "tuck": true, "weight": 1.0 },
    {
      "path": "hair/hair_bob_02",
      "colors": [[0.22, 0.14, 0.08, 1.0], [0.35, 0.24, 0.15, 1.0], [0.45, 0.34, 0.22, 1.0]]
    }
  ]
}
```

- 每个 `modifier` 支持 `path`、`weight`（默认 `1.0`）、`tuck`（默认 `true`）、`variation`、`color_variation`、`colors`（3 组 RGBA 0~1）、`specular_colors`（3 组 RGBA 0~1）、`pattern`（图案 id）、`pattern_colors`（5 组 RGBA）、`pattern_transform`（`[ox, oy, sx, sy]`）、`pattern_rotation`（角度），以及可选 `cloth` 物理覆写对象。
- 导出自 `.prs` 的预设会跳过 `facemodifiers`、`archetypes`、`bodyshapes`、`utilityshapes`（不导出捏脸雕刻），保留服装、发型、妆容、肤色与血统头部。

### 4.4 动态布料与长发物理（`EvePdCloth`）

- 实现位置：`scripts/visual/paperdoll/eve_pd_cloth.gd`（纯 GDScript XPBD/Verlet 求解器，不依赖 `SoftBody3D`，与 `Jolt Physics` 解耦）。
- 网格超过 950 个焊接顶点时自动构建粗空间代理网格（前开衩分桶 + 仅跨连通分量缝合边 + 3-最近邻 IDW 插值），并按类别自动生成测地线 `max_distance` / `inv_mass` 权重（`robe` / `coat` / `jacket` / `skirt` / `hair_long` / `hair_bob`），支持 `cloth.json` / `part["cloth"]` / DNA `modifier["cloth"]` 覆写。
- 内置 12 根锥形骨骼胶囊碰撞体（含 Rest-Pose 微缩与 `ImmediateMesh` 线框调试）、`AnimDrive`、`Backstop`、`tether`、地面钳位与瞬移保护（位移 `> 0.65 m` 自动复位）。
- 位移与平滑法线打包进单张 `FORMAT_RGBAH` 纹理，在 `pd_avatar_brdf` / `pd_avatar_trans` / `pd_hair_opaque` / `pd_hair_trans` 的 `vertex()` 中通过 `texelFetch` + `VERTEX_ID` 采样，D3D12 与 GLES3 表现一致。

---

## 5. 自定义新皮肤与新服装指南

1. **自定义舰船皮肤**：
   - 轻度换色/图案：复制任意 `assets/sof_ships/<id>/skins/*.json` 到 `user://custom_skins/<name>.json`（或在 `scenes/dev/sof_ship_preview.tscn` 中可视化编辑后保存），可替换 `materials["1".."4"]`、`skinr_slots`、`shader_override`、`patterns[]`。
   - 美术原创皮肤（DCC）：使用 `tools/pipeline/eve_export/skin_kit.py unpack` 拆包后在 Blender / Substance 3D Painter / PS 中绘制（支持 `sof_4slot` 或 `full_pbr`），通过预览台热重载实时查看，最后执行 `skin_kit.py pack` 回灌并校验。
2. **自定义人物服装与配色**：
   - 仅换色/印花：在穿搭 JSON 中直接改 `colors`（3 通道分区染色）、`specular_colors`（含高光粗糙度 A 通道）或指定 `pattern`。
   - 新建服装部件：将蒙皮到 `skeleton_female.glb` / `skeleton_male.glb`（骨骼名一致）的网格导出为 `mesh.glb`（保留局部 `[0, 1]` `UV0` 与 `UV1`，运行时由 `TransformUV0` 自动重映射到四区图集，对应原版 `UVCalculator::ApplyUVs`），提供 `_d.png`（或 `colorize_*_l.png` + `_z.png` + `_o.png`）、`_s.png`、`_n.png`、`_m.png`（防穿模遮罩），按 `part.json` 规范写入 `assets/paperdoll/parts/<gender>/<category>/<slug>/`。
3. **格式校验**：
   ```powershell
   & <python> tools/pipeline/eve_export/validate_custom_assets.py <path-to-json-or-dir>
   ```
