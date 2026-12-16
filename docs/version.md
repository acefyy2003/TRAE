# 版本与工程基线

## 引擎

| 项 | 值 |
|---|---|
| 引擎 | Godot 4.7.2 stable |
| 版本串 | `4.7.2.stable.official.ed1daf0bf` |
| 渲染后端 | `gl_compatibility`（Compatibility / OpenGL） |
| 脚本 | GDScript |
| 窗口基准 | 1280×720 逻辑分辨率，`canvas_items` 拉伸 + `keep` 宽高比（1920×1080 下 UI 等比放大） |
| 世界渲染 | 320×180 `SubViewport` + `SubViewportContainer.stretch_shrink = 4`，整数 4× 铺满 1280×720；1920×1080 窗口下等效整数 6× |
| 像素资产 | `assets/sprites/pixel/`，`assets/sprites/manifest.json` 指向该目录：主角/NPC 32×48、脚底锚点 (16,44)、1:1 贴图、最近邻采样 |
| 像素 | 2D 变换与顶点对齐像素，Canvas 纹理默认最近邻 |

## 1.4 像素基线

- 世界只画 320×180 个逻辑像素，再整体 4× 放大；HUD 与各面板仍是 1280×720 层（星露谷式分层），保证像素字可读。
- 主角 26 帧（四方向行走 6 / 待机 4 + 战斗 3）、NPC 5 个职责各 2 帧、道具 7 类 102 张（5 区 + 山海兜底）、灵兽 30 只各 2 帧，全部由 `tools/bake_pixel_assets.gd` 逐像素生成。
- 重烘焙：`godot --headless --path . res://tools/bake_pixel_assets.tscn`（会重写 manifest）；预览对照图：`res://tools/pixel_preview.tscn`。
- 手绘替换：把同名 PNG 覆盖到 `assets/sprites/pixel/` 即可，尺寸与锚点按 manifest 走，不需要改代码。
- 调试用高清帧（1.3 的 384px 烘焙）仍留在 `assets/sprites/{player,npc,prop,creature}`，仅供对照，运行时不引用。

## 升级规则

- 里程碑进行中**不升级**引擎，避免 API 与导出模板漂移。
- 升级必须独立分支：先全量跑 `tools/validate_data.py` 与 `--headless -- --smoke`，再验证 Windows / Web 导出。
- 升级后同步更新本文件与 `README.md` 的版本说明。

## 已知未验证项

沙盒环境已验证：无界面启动、数据加载、i18n、中文字形、存档读写、PCK 打包。
**未验证**：真实 Windows / Web 可执行包导出——需要安装与引擎同版本的导出模板（`4.7.2.stable`），沙盒内未安装。
