# 艾玛小型控制塔（Amarr Small Control Tower）模型 — 已内嵌 PBR 贴图

## 开箱即用
`amarr_small_control_tower.glb` **已内嵌全部 4 张 PBR 贴图**（baseColor / ORM / 法线 / 发光）并配好两套材质。直接拖进 Godot、Blender 或任何 glTF 查看器就能显示带贴图效果，**不会傻白、不需要手动挂材质**。

预览图（Godot 4.8 Forward+ 直接加载该 GLB 实拍，无任何脚本材质覆盖）：
- `preview.png`：正向 3/4（金饰顶冠与中部环饰、暖象牙船体、暗炮铜凹槽）
- `preview_back.png`：背面 3/4
- `preview_detail.png`：塔身细节特写

## 贴图是怎么配的（原版 quadv5 / SOF 参数，不是随便涂色）
- 通过 BLACK 解析器读取了 EVE 客户端自己的 SOF 定义：
  - `res:/dx9/model/spaceobjectfactory/hulls/act1_t1a.black`：category=`control_tower`，shader=`quad/quadv5.fx`，`isSkinned=true`，确认这座塔就是 SOF 船体。
  - `res:/dx9/model/spaceobjectfactory/factions/amarrbase.black`：艾玛派系材质映射 `Primary` → 四个材质槽。
  - `materials/*.black`：4 个材质槽的精确参数：
    - Mtl1 `white_ivory_matt`（暖象牙哑光）：diffuse `[0.780, 0.651, 0.514]`，gloss `0.348`
    - Mtl2 `grey_steel_brushed`（拉丝钢）：diffuse `[0.053, 0.058, 0.061]`，F0 `[0.412, 0.439, 0.482]`，gloss `0.683`
    - Mtl3 `black_gunmetal_metallic`（暗炮铜）：diffuse `0.0137`，gloss `0.683`
    - Mtl4 `gold_true_polished`（真金抛光）：F0 `[1.0, 0.708, 0.361]`，gloss `0.783`
- 按项目 `ship_sof_quad.gdshader` 中还原的原版 `quadv5` 公式逐像素计算：
  - `MaterialMap (_m)` 计算 4 槽材质权重，`PaintMaskMap (_p3)` 混合漆面，再乘 `_a` 的亮度细节，得到 baseColor 与 roughness。
  - 把原版 Spec-Gloss 转为标准 glTF Metallic-Roughness：金色 F0 写入 baseColor、金属度 0.96；象牙哑光金属度 0；暗钢/炮铜带适度金属度。
- 烘焙后的独立 PNG 也放在 `textures/pbr/`，方便你自己改色或换材质。

## 模型信息（GLB）
- 大小：**4,854,394 字节**；SHA256：`fa89ac10ebf9c1a0e6ffe4a71550ceaa8c7fb2c7e5d4d2e99dd13572719b138d`
- 网格 `polySurfaceShape11`：35,089 顶点 / 22,612 三角面，LOD0
- 顶点属性：POSITION、NORMAL、TANGENT、TEXCOORD_0、TEXCOORD_1
- 尺寸约 `2758 × 6807 × 1868`（右手系 +Y 上，与 GR2 1:1）
- 2 个材质图元：
  - `amarr_control_tower_decal`（248 面，横幅/贴花面，`alphaMode: MASK` 用 `_a.a` 裁切，`doubleSided: true`）
  - `amarr_control_tower_hull`（22,364 面，主船体面，OPAQUE，挂 baseColor + ORM + 法线 + 发光贴图）

## 目录内容
- `amarr_small_control_tower.glb`：内嵌贴图的主交付模型
- `textures/pbr/`：4 张独立 PBR PNG（baseColor RGBA、ORM、normal、emissive）
- `textures/act1_t1a_*.png`：从客户端 DDS 原样转出的原始通道图 + 之前打包的 `act1_t1a_rmpg.png`
- `icons/`：官方图标（2593 金白、3292 黑金涂装变体）
- `source/act1_t1a.gr2`（zip 内）：解压后的原始 Granny GR2
- `info.json`：来源、哈希、材质参数与烘焙公式等机器可读信息

## 坐标与朝向
右手系，+Y 朝上（塔高方向），与 EVE GR2 原坐标一致、未做镜像翻转。
