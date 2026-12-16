# 版本与工程基线

## 引擎

| 项 | 值 |
|---|---|
| 引擎 | Godot 4.7.2 stable |
| 版本串 | `4.7.2.stable.official.ed1daf0bf` |
| 渲染后端 | `gl_compatibility`（Compatibility / OpenGL） |
| 脚本 | GDScript |
| 窗口基准 | 1280×720 逻辑分辨率，`canvas_items` 拉伸 + `keep` 宽高比（1920×1080 下 UI 等比放大） |
| 像素 | 2D 变换与顶点对齐像素，Canvas 纹理默认最近邻 |

## 升级规则

- 里程碑进行中**不升级**引擎，避免 API 与导出模板漂移。
- 升级必须独立分支：先全量跑 `tools/validate_data.py` 与 `--headless -- --smoke`，再验证 Windows / Web 导出。
- 升级后同步更新本文件与 `README.md` 的版本说明。

## 已知未验证项

沙盒环境已验证：无界面启动、数据加载、i18n、中文字形、存档读写、PCK 打包。
**未验证**：真实 Windows / Web 可执行包导出——需要安装与引擎同版本的导出模板（`4.7.2.stable`），沙盒内未安装。
