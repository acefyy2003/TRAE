# 山海驯灵（TRAE）

国风水墨像素风、山海经题材的 2D 单机抓宠游戏。重战斗，核心操作是**画符捕捉**；局内肉鸽 + 局外养成，含天气时间、剧情任务、中英双语。

当前状态：**1.1 可玩版**。3v3 战斗、画符捕捉、图鉴/队伍/背包、存读档、中英双语、65 条任务与异境均已跑通；美术为程序化水墨像素风（宣纸底、墨线、朱砂/石青/赭石点色，30 只生物剪影、5 区地表、纸纹面板与印章按钮，全部代码生成，无外链素材），战斗/异境/进化演出共用同一套背景与特效；经验曲线、捕获率、Boss 倍率与灵币收支已做过一轮验收。

1.1 画面与地形升级：

- **3/4 斜俯视角（星露谷式）**：相机保持 2D 斜俯视，能看到房屋的正面墙与屋顶、树有树干与树冠的厚度、石头有顶面和侧面；天空/远山等纯侧视元素全部移除。
- **1280×720 逻辑分辨率**（原 640×360），全部 UI 与字号同步放大，1280×720 与 1920×1080 下文字清晰、不裁切、不叠字。
- **y-sort 深度**：玩家与树/屋/石/围栏在同一个 y-sort 容器里，站到物件北侧会走到后面，南侧则挡在前面。
- **三级地形**：水面（0 级，不可进入）/ 平地（1 级）/ 高台（2 级）。高台四边是悬崖，用 StaticBody2D 阻挡，只有南侧一段台阶坡道可以走上去；玩家每帧记录所在高度层。
- **可碰撞道具**：树、石头、房屋、围栏、水面都由 `WorldProp` / `ZoneTerrain` 生成独立节点，带 StaticBody2D 碰撞，玩家不能穿过。

## 核心循环（切片范围）

1. **行走**：主菜单「新游戏」进入测试地图，WASD/方向键移动，四周有边界碰撞。
2. **遇敌**：走进绿色草丛后按移动距离滚动，命中则进入战斗；敌人按当前时段/天气从 `data/encounters/enc.kunlun_outer.json` 加权抽取，区域配置决定敌方 1–3 只与难度档位（normal / elite / boss）。
3. **战斗**：双方各最多 3 只，玩家指令为攻击 / 技能 / 画符 / 换宠 / 遁走。每只生物 1 个被动 + 3 个出战主动技能，技能从 `data/skills/` 读取并按等级解锁；灵力**全队共享**；换宠消耗一回合，出战倒下自动换下一只；五行克制 1.5x / 0.75x；状态可被「净灵符」等驱散；敌方用效用打分 AI，权重按 `ai.normal` / `ai.elite` / `ai.boss` 三档区分。
4. **画符**：选择符纸后弹出纸面，按住鼠标沿灰色引导线描画；结算覆盖率、形状分（按笔顺权重）、笔顺分，换算符品系数，再按「基础捕获率 × 血量系数 × 状态系数 × 符品系数」掷骰。可勾选「简易画符」跳过笔迹。捕获成功的那只立即离场，敌方还有剩员则继续战斗。
5. **结算**：经验按全队逐只入 `meta.roster`，捕获写入图鉴（队伍满 3 只后进背包），随后经 `SaveManager` 自动存档。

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

# 直接跑（主菜单 → 新游戏 → 测试地图）
godot --path .

# 切片自检（无界面；覆盖数据、克制、画符评分、战斗、捕捉、结算、存读档、界面）
godot --headless --path . res://tests/slice_test.tscn

# 系统框架自检：任务/对话/爬塔/养成/契印/天气时间/存档迁移
godot --headless --path . res://tests/system_smoke.tscn

# 无界面自检（CI 用；启动探针）
godot --headless --path . -- --smoke
```

自检全部通过返回 0，失败返回 1 并打印 `[FAIL]` 行。

首次从仓库拉取后如果没有 `.godot/` 缓存，先导入一次资源（i18n 翻译与字体靠它生成）：

```bash
godot --headless --path . --import
```

操作：WASD / 方向键移动；战斗中鼠标点按钮；画符时按住左键沿引导线描画，松开结束一笔，画完点「结符」。

## 数据校验

改完 `data/` 下任何 JSON 或 i18n CSV 后必须跑：

```bash
python3 tools/validate_data.py
```

校验内容：JSON 语法、必填字段与类型、id 前缀与唯一性、跨文件引用（技能/属性/状态/符/模板/生物/关卡/任务/AI/契印/爬塔/天气时间）、i18n key 覆盖与中英非空。有错误返回非 0。

## 导出

导出预设已入库：`Windows Desktop`、`Web`。需要先安装**同版本**导出模板：

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/shanhai-taming.exe
godot --headless --path . --export-release "Web" build/web/index.html
```

## 已知问题（切片阶段）

- 美术/音效未接入：角色、敌人、符纸、按钮都是占位色块，无动画、无 BGM/SFX（`AudioManager` 只留通道）。
- 只有 3v3 的简化版：双方各最多 3 只，但出手顺序固定为「玩家 → 敌方」，`priority`/速度只参与逃跑判定；敌方不会主动换宠。
- 被动目前只做属性修饰（`passive.modifiers`），没有触发式效果；驱散只按 `cleanse` 标签清负面状态，护体等增益需要 `pierce` 标签的技能才能破。
- 群体技能一次结算全部目标；状态在回合末对双方所有存活单位（含替补）结算伤害与回合数。
- 测试地图是内置 640×360 单屏场景，未使用 `map.kunlun` 的 chunk 场景（校验器仍会提示 chunk 未创建）；草丛判定用代码里的矩形区域，没走 Area2D。
- 画符笔顺分按「第 i 笔对第 i 笔」粗判，未做全局最优匹配；允许反向描画；简易模式固定得分。
- 捕获率上限被钳制为 0.95，即使画得完美也可能失败（设计如此）；失败会消耗符纸并让敌方行动。
- 敌方 AI 只用了权重与噪声，未使用 `knowledge`（信息可见度）；天气只影响遇敌表筛选，暂不影响捕获率。
- 只有 1 个存档槽（slot 1），无删档/多槽 UI；存档结构为 v3（队伍存个体 id，`meta.roster` 存个体），v1/v2 老档可自动迁移。
- 系统框架（任务/对话/爬塔/契印/养成）已跑通逻辑与自检，尚未接入正式玩法内容与 UI。
- 未验证 Windows / Web 导出——需要安装同版本导出模板。

## 文档

- [docs/data_schema.md](docs/data_schema.md)：v1 基础数据字段定义
- [docs/schema_v3.md](docs/schema_v3.md)：v3 新增类型（契印/爬塔/对话/天气昼夜）与模块接口
- [docs/schema_v3_1.md](docs/schema_v3_1.md)：v3.1 flags/命中暴击抗性/奖励动作/商店/契印强化铸造
- [docs/battle_contract.md](docs/battle_contract.md)：BattleUnit 接口契约（仅契约，未实现）
- [docs/migration_v3.md](docs/migration_v3.md)：存档 v1→v2→v3 迁移说明
- [docs/version.md](docs/version.md)：版本锁定与升级规则

## 字体授权

中文像素字体使用 Fusion Pixel Font（12px proportional，zh_hans），SIL OFL 1.1，见 `assets/fonts/OFL-fusion-pixel.txt` 与 `OFL-ark-pixel.txt`。
