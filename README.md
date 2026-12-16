# 山海驯灵（TRAE）

国风水墨像素风、山海经题材的 2D 单机抓宠游戏。重战斗，核心操作是**画符捕捉**；局内肉鸽 + 局外养成，含天气时间、剧情任务、中英双语。

当前状态：**工程骨架 + 系统框架已就位，战斗与内容尚未实现**。数据 schema v3、校验器、i18n、自动加载层、任务/对话/爬塔/养成/契印系统已跑通并有 headless 自检。

## 引擎版本

**Godot 4.7.2（锁定，不要升级）**，渲染后端 `gl_compatibility`。详见 [docs/version.md](docs/version.md)。

## 目录

```
autoload/    8 个全局单例（事件总线 + 数据/状态/时间/存档/语言/音频）
data/        纯数据：生物 技能 属性 状态 符 笔画模板 关卡 任务 地图 遇敌 AI；i18n CSV
scenes/      boot 启动自检 / world / battle / ui / cutscene / rogue
scripts/     玩法脚本（world / battle / rogue / quest / ui / save）
rules/       纯函数规则（伤害、克制、捕获判定），不依赖场景节点，可单测
assets/      美术、音频、字体（含 OFL 授权文件）
tools/       数据校验器
tests/       自检脚本
docs/        数据 schema 与版本记录
```

## 运行

```bash
# 用编辑器打开
godot --path . --editor

# 直接跑（启动自检场景）
godot --path .

# 无界面自检（CI 用；全部通过返回 0）
godot --headless --path . -- --smoke

# 系统框架自检：任务/对话/爬塔/养成/契印/天气时间/存档迁移
godot --headless --path . res://tests/system_smoke.tscn
```

自检会检查：引擎版本、渲染后端、i18n 是否生效、数据加载是否零错误、中文字形覆盖、双语切换、存档写入读回。

## 数据校验

改完 `data/` 下任何 JSON 或 i18n CSV 后必须跑：

```bash
python3 tools/validate_data.py
```

校验内容：JSON 语法、必填字段与类型、id 前缀与唯一性、跨文件引用（技能/属性/状态/符/模板/生物/关卡/任务/AI）、i18n key 覆盖与中英非空。有错误返回非 0。

## 导出

导出预设已入库：`Windows Desktop`、`Web`。需要先安装**同版本**导出模板：

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/shanhai-taming.exe
godot --headless --path . --export-release "Web" build/web/index.html
```

## 文档

- [docs/data_schema.md](docs/data_schema.md)：v1 基础数据字段定义
- [docs/schema_v3.md](docs/schema_v3.md)：v3 新增类型（契印/爬塔/对话/天气昼夜）与模块接口
- [docs/schema_v3_1.md](docs/schema_v3_1.md)：v3.1 flags/命中暴击抗性/奖励动作/商店/契印强化铸造
- [docs/battle_contract.md](docs/battle_contract.md)：BattleUnit 接口契约（仅契约，未实现）
- [docs/migration_v3.md](docs/migration_v3.md)：存档 v1→v2→v3 迁移说明
- [docs/version.md](docs/version.md)：版本锁定与升级规则

## 字体授权

中文像素字体使用 Fusion Pixel Font（12px proportional，zh_hans），SIL OFL 1.1，见 `assets/fonts/OFL-fusion-pixel.txt` 与 `OFL-ark-pixel.txt`。
