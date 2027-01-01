# 手机竖屏 UI 规范（2027-01-01 起）

> 手机端 UI 的唯一设计基准：**1080 × 2340（19.5:9 竖屏）**。  
> 桌面端继续使用 1920×1080，一个像素都不改。代码入口：`scripts/mobile/eve_mobile_portrait.gd`（`EveMobilePortrait`）。

## 为什么选 19.5:9

数据来自 StatCounter「Mobile Screen Resolution Stats」2026-12 中国区：

| 分辨率（CSS px） | 份额 | 比例 |
|---|---:|---|
| 414×896 | 15.61% | 19.5:9 |
| 360×800 | 8.42% | 20:9 |
| 390×844 | 5.02% | 19.5:9 |
| 361×801 | 3.43% | 20:9 |
| 360×792 | 3.15% | 19.8:9 |
| 412×915 | 2.69% | 20:9 |

- **19.5:9 是份额最高的单一比例**（414×896 + 390×844 + 360×792 合计超过 24%），也是 iPhone 与大量国产安卓机的常见比例。
- 20:9（1080×2400）紧随其后。项目用 `canvas_items + expand`：20:9 屏多出的高度直接给内容，不拉伸；16:9 屏（1080×1920）会多出宽度；不会出现黑边或变形。
- 设计基准取 **1080×2340**（19.5:9 的 1080p 版，真机 1:1 物理像素，1px ≈ 0.33dp）。

## 硬参数（设计像素）

| 项 | 值 | 说明 |
|---|---:|---|
| 设计基准 | 1080×2340 | `REF` / `REF_SIZE`，比例 19.5:9 |
| 缩放 | canvas_items + expand | 运行时由 `apply_portrait()` 切换 |
| 左右页边距 | 48 | `MARGIN`；再加安全区 inset |
| 栅格间距 | 24 | `GUTTER` |
| 圆角 | 28 | `RADIUS` |
| 最小触控高度 | **112** | `TOUCH_MIN`，≈44dp；旧 1920 线的 44px 在竖屏里只有约 11dp，⛔不能沿用 |
| 主操作高度 | **136** | `TOUCH_PRIMARY` |
| 正文字号 | **38** | `FS_BODY`（标题 64 / 副标题 48 / 小字 30 / 极小说明 24） |
| 隐藏刘海/挖孔 | `safe_rect()` | 用 `DisplayServer.get_display_safe_area()` 换算，页面必须留出 |

配色常量也集中在模块里（深空青蓝 + 香槟金：`C_PANEL` / `C_ACCENT` / `C_GOLD` / `C_PRIMARY_BG` 等）。

## 标准页面骨架

1. **顶栏**（高 ≥112）：左品牌/标题，右 1–2 个次要按钮（设置、反馈）。
2. **模式 Tab / 分段**：按钮高度 ≥112；2 列网格或横向等分，禁止小胶囊。
3. **可滚动主体**：单列卡片；每张卡片整块可点，卡片高度按内容自适应（最小 ≥206）。
4. **吸底操作区**：提示文字 → 次级按钮（继续上局）→ 主按钮（高 136，全宽）。
5. **安全区**：外层 `MarginContainer` 四边加上 `safe_rect()` 的 inset；不要用绝对坐标贴边。

参考实现：`scripts/eve_main_menu.gd` 的 `_ready_portrait()` 与 `_pt_*` 函数。

## 当前迁移状态

| 界面 | 状态 | 说明 |
|---|---|---|
| 主菜单（`eve_main_menu.gd`） | ✅ 竖屏标准 | 模式 Tab、子 Tab、卡片、底部主按钮、设置窗、版权页、提示条 |
| 星舰大厅 / 星舰战场 / 单机自走棋 / 牌桌 / 开场 / 更新页 | ⏳ 暂保持 1920×1080 横屏 | 主菜单 `_exit_tree()` 自动调用 `restore_legacy()` 恢复横屏，避免未迁移页面被裁坏；迁移到下个场景时删掉这段回退并在新场景 `_ready()` 调 `apply_portrait()` |

## 接入步骤（迁移下一个场景）

1. 场景根节点（Control）`_ready()` 最前面：
   ```gdscript
   const PORTRAIT := preload("res://scripts/mobile/eve_mobile_portrait.gd")
   if PORTRAIT.is_active():
       PORTRAIT.apply_portrait(get_window())
       # 走本场景的竖屏构建分支；⛔ 不要复用 1920×1080 坐标
   ```
2. 竖屏分支里强制 `FONT.set_scale(1.0)`（竖屏字号已经按 1080×2340 设计像素写死，⛔ 不要叠移动端 110%）。
3. 用 `PORTRAIT.safe_rect()` / `content_rect()` 排安全区，用 `PORTRAIT.MARGIN/GUTTER/TOUCH_*/FS_*` 取值。
4. 不要改动桌面分支；所有竖屏分支必须包在 `if PORTRAIT.is_active()` 里。
5. 在 `tools/verify_mobile_portrait.gd` 里补断言（含 PC 端不受影响、离开场景恢复基准）。

## 验收命令

```bash
"C:/godot/Godot_v4.8-stable_win64_console.exe" --headless --path "F:/evezzq/EVE-AutoChess" --script "res://tools/verify_mobile_portrait.gd"
```

已加入 `tools/run_verifies.sh` 的 `SCRIPT_SUITE`。  
桌面回归：`verify_menu.tscn`、`verify_mobile_touch.gd` 必须继续通过。

## 已知注意点

- `EveMobileLayout`（旧 L1 文件）是 1920×1080 横屏时代的换算工具；竖屏新页面**只用** `EveMobilePortrait`，不要再读旧的 `BASE`。
- 竖屏主菜单离场恢复横屏是**过渡性兼容**，不是长期方案；每迁移一个场景，少一个横屏回退。
- 屏幕方向在 `project.godot` 的 `display/window/handheld/orientation=1` 与 Android 导出预设 `handheld/orientation=1`，运行时由 `apply_portrait()` / `restore_legacy()` 显式切换。
- 热更不能改 autoload / class_name 注册表：竖屏模块通过 `preload` 被场景脚本引用，不依赖全局类名；场景脚本本身会随热更包覆盖。
