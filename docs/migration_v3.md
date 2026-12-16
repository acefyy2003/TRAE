# 存档迁移说明（v1 → v2 → v3）

## 版本线

| 版本 | 分支 | 内容 |
|---|---|---|
| v1 | `feat/bootstrap` | 数据骨架：队伍存物种 id、任务进度存字符串 |
| v2 | `feat/vertical-slice` | 垂直切片：战斗与画符落地，`meta.battle` 临时态 |
| v3 | `feat/systems` | 系统框架：灵兽个体、契印、爬塔、任务/对话结构、3 出战 |

代码位置：`autoload/save_manager.gd`，`SCHEMA_VERSION = 3`，迁移入口 `_migrate()`。

## 迁移链

`_migrate()` 按版本逐级升，任何旧档都会被补到最新结构：

### v1 → v2：只补字段

- `meta.battle` 若不存在则补空对象。
- 不改动已有内容，v1 存档可直接读。

### v2 → v3：结构升级

1. `meta.party` / `meta.box`：数组元素从**物种 id** 转为**个体 id**。
   - 每个物种 id 生成 `inst_XXXX` 个体，写入 `meta.roster`，字段为 `species/level(1)/exp(0)/skills{}/affinity(0)/sigils[]/evolved(false)`。
   - 若元素已经是 roster 里的个体 id，原样保留（可重复迁移不炸）。
2. `meta.quests`：`quest_id -> "s1"` 转为 `quest_id -> {stage: "s1", counts: {}}`。已是字典的原样保留。
3. `meta.currency` 缺失补 0。
4. `world.daycycle` 缺失补 `time.daycycle`。
5. `world.weather` 仍存短名（`rain`），无需改动；`WorldClock` 同时兼容短名与 `weather.rain`。

迁移是**幂等**的：同一份 v3 数据再走一遍迁移不会产生新个体。

## 不需要迁移的东西

- `data/` 下所有内容数据（生物、技能、契印、节点图…）不进存档，改数据不影响存档。
- `run.json`（局内肉鸽进度）本就短生命周期，字段变化按 v3 结构重写即可，不做历史兼容。

## 待对齐项（重要）

`feat/vertical-slice` 分支尚未出现在本仓库（本地与 origin 都没有）。因此：

- v2 的实际存档结构以该分支代码为准；本分支的 `_migrate_v1_to_v2` 只做了最小补齐（`meta.battle`）。
- 该分支合并进来后，需要核对两处：
  1. v2 是否新增了别的 `meta` 字段（若新增，补进 `_migrate_v1_to_v2`，否则 v1 存档迁移后缺字段）；
  2. v2 是否已经改过 `party` 结构（若已改，则 `_migrate_v2_to_v3` 的物种 id 转换要按实际结构改写）。
- 合并顺序建议：先合 `feat/systems`（纯新增数据与系统，冲突面小），再合 `feat/vertical-slice`，由战斗侧适配 `effective_stats()` 与 `RunContext.modifiers`。

## 自检

`tests/system_smoke.gd` 里的 `migrate.*` 四项直接对 v1 样例跑迁移，检查版本号、个体化、任务结构与昼夜字段。改动迁移逻辑后必须重跑：

```bash
godot --headless --path . res://tests/system_smoke.tscn
```
