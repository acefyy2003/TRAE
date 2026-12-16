# 数据 Schema（v1 基础）

> 版本说明：本篇描述 v1 骨架的基础类型。v3 新增的契印、爬塔肉鸽、对话、天气昼夜等见 [schema_v3.md](schema_v3.md)；其中任务结构与存档结构有变更，以 v3 为准。

所有游戏内容都以 JSON 存在 `data/` 下，运行期由 `autoload/data_registry.gd` 一次性读入内存并只读访问。
改完数据必须跑 `python3 tools/validate_data.py`，有错误不进包。

## 通用约定

| 约定 | 说明 |
|---|---|
| 编码 | UTF-8，无 BOM；一个文件一个实体，文件名即 id（如 `creature.bifang.json`） |
| id | 全局唯一，带种类前缀：`creature.` `skill.` `element.` `status.` `talisman.` `pattern.` `level.` `quest.` `map.` `enc.` `ai.` |
| 文案 | 只写 `*_key`（如 `name_key`），**不写死中英文**；文案统一在 `data/i18n/strings.csv` |
| 引用 | 一律写目标 id，不内联复制；校验器负责检查引用是否存在 |
| 数值 | 全部为整数或浮点，禁止字符串型数值 |
| 扩展 | 允许加字段；删改字段必须同步改本文件、校验器与迁移逻辑 |

`_source` 字段由 `data_registry.gd` 在加载时注入，**不要手写进 JSON**。

---

## 1. 生物 `data/creatures/`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | 是 | `creature.*` |
| `name_key` / `desc_key` | string | 是 | i18n key |
| `elements` | string[] | 是 | 属性短名，如 `["wood"]`，对应 `element.<name>` |
| `rarity` | int | 是 | 1–5，影响图鉴展示与遇敌权重参考 |
| `stats` | object | 是 | 初始五维：`hp/atk/def/spd/spirit` |
| `growth` | object | 是 | 每级成长，键同 `stats` |
| `skill_pool` | object[] | 是 | `{id, lv}`，`lv` 为可学等级；战斗最多取前 3 个已解锁技能 |
| `passive` | object | 否 | 被动：`{id, name_key, modifiers}`，`modifiers` 结构同状态，整场生效且不可驱散 |
| `capture.base` | int | 是 | 基础捕获难度 0–255，越大越难 |
| `capture.prefer_talisman` | string[] | 否 | 对它更有效的符 id |
| `capture.prefer_weather` | string[] | 否 | 提升捕获率的天气 |
| `evolution` | object[] | 否 | `{to, lv, cutscene}`；`to` 必须是已存在的生物 |
| `ai_profile` | string | 是 | `ai.*` |
| `spawn_tags` | string[] | 否 | 生成标签（地形/时段/是否 boss） |
| `body_size` | int | 否 | 1–3，影响战斗站位与演出 |

```json
{
  "id": "creature.bifang",
  "name_key": "creature.bifang.name",
  "desc_key": "creature.bifang.desc",
  "elements": ["wood"],
  "rarity": 2,
  "stats": { "hp": 54, "atk": 44, "def": 40, "spd": 66, "spirit": 52 },
  "growth": { "hp": 5.0, "atk": 3.8, "def": 3.2, "spd": 4.8, "spirit": 3.6 },
  "skill_pool": [
    { "id": "skill.vine_snare", "lv": 1 },
    { "id": "skill.swift_claw", "lv": 1 },
    { "id": "skill.wind_howl", "lv": 5 }
  ],
  "passive": {
    "id": "passive.bifang.windstep",
    "name_key": "passive.bifang.windstep.name",
    "modifiers": [{ "stat": "spd", "mode": "percent", "value": 12 }]
  },
  "capture": { "base": 55, "prefer_talisman": ["talisman.bind"], "prefer_weather": ["fog"] },
  "evolution": [],
  "ai_profile": "ai.aggressive",
  "spawn_tags": ["forest", "day"],
  "body_size": 1
}
```

## 2. 技能 `data/skills/`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` / `name_key` / `desc_key` | string | 是 | |
| `element` | string | 是 | 属性短名 |
| `category` | string | 是 | `physical` / `special` / `status` |
| `power` | int | 是 | 0 表示无直接伤害 |
| `accuracy` | int | 是 | 0–100 |
| `cost.spirit` | int | 是 | 灵力消耗 |
| `priority` | int | 是 | 越大越先行动 |
| `target` | string | 是 | `single` / `self` / `all_enemies` / `all_allies` |
| `effects` | object[] | 是 | `{type:"status", id, chance, turns}` 或 `{type:"dispel", tags, chance}`；`status.id` 必须是已有状态，`dispel.tags` 命中状态的 `dispel` 字段即被驱散 |
| `fx` | string | 否 | 表现层资源标识，不参与结算 |

## 3. 属性 `data/elements/`

五行相克表。`strong` / `weak` 的键用属性短名，值是该属性对它的伤害倍率。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `element.*` |
| `strong` | object | 我克谁：`{"earth": 1.5}` |
| `weak` | object | 谁克我：`{"metal": 0.5}`（作为受击方倍率，当前仅展示用） |
| `color` | string | 十六进制色，UI 与特效统一取用 |

**战斗克制判定**：只读 `strong`。攻击方属性出现在防守方 `strong` 表里 → `1.5`；反之防守方克攻击方 → `balance.element.disadvantage`（`0.75`）；其余 `balance.element.default_mult`（`1.0`）。这样倍率始终由数据里的克制关系驱动，不会出现两份互相矛盾的数值。

## 4. 状态 `data/statuses/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `status.*` |
| `stack_max` | int | ≥1，叠加上限 |
| `tick` | string | `turn_start` / `turn_end` / `none` |
| `modifiers` | object[] | `{stat, mode:"flat"/"percent", value}`，与 `RunContext` 的修饰器同构 |
| `dispel` | string[] | 可解除它的标签 |
| `element` | string | 来源属性，用于抗性与表现 |

## 5. 符 `data/talismans/` 与笔画模板 `data/patterns/`

符是“画符捕捉”的实际道具，模板是可复用的笔画形状，两者分开便于多种符共用一套图形。

**符**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` / `desc_key` | string | `talisman.*` |
| `grade` | int | 1–4，品阶 |
| `pattern` | string | 引用的笔画模板 id |
| `capture_mult` | float | 捕获倍率 |
| `element_bonus` | object | 属性亲和加成，键为属性短名 |
| `consume` | bool | 失败是否也消耗 |
| `on_fail` | object | `{aggro}`：失败时激怒值 |
| `scoring.shape` / `scoring.stroke_order` | float | 轨迹形状分与笔顺分的权重，两者之和必须为 1.0 |
| `allow_simple_mode` | bool | 是否允许简易模式（自动成功，供无障碍使用） |

**笔画模板**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `pattern.*` |
| `tolerance` | float | (0,1)，判定容差 |
| `time_limit` | float | 限时（秒） |
| `resample_points` | int | 重采样点数，≥8，用于相似度比对 |
| `strokes` | object[] | `{order, weight, points}`；`points` 为归一化 `[x,y]`（0–1），每笔至少 2 点；`order` 唯一 |

```json
{
  "id": "pattern.bind_01",
  "name_key": "pattern.bind_01.name",
  "tolerance": 0.12,
  "time_limit": 5.0,
  "resample_points": 64,
  "strokes": [
    { "order": 1, "weight": 1.0, "points": [[0.5, 0.08], [0.5, 0.92]] },
    { "order": 2, "weight": 0.8, "points": [[0.2, 0.35], [0.8, 0.3]] }
  ]
}
```

**画符判定（约定，实现在 `rules/talisman_scoring.gd`）**：玩家轨迹按 `resample_points` 重采样后与模板比形状相似度得 `shape_score`；按笔序错位程度得 `stroke_score`；两者按 `scoring` 权重加权得 `total`（同时作为 `quality`），覆盖率 `coverage` 单独统计，超过 `1 - tolerance` 视为成功。简易模式直接取 `balance.talisman.simple_mode_score`，不读笔迹。

符品系数 = `capture_mult × element_bonus × lerp(quality_min, quality_max, quality)`，其中 `quality_min/max` 取自 `balance.talisman`。

## 6. 关卡（爬塔）`data/levels/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `level.*` |
| `floor` | int | 层数，≥1 |
| `map` / `encounter` | string | 所属地图与遇敌表 |
| `waves` | object[] | `{creature, level, count}`，按顺序生成 |
| `boss` | string | 空串表示无 boss |
| `reward_pool` | object[] | `{type:"talisman", id, weight}` |
| `modifiers` | object[] | 本层全局修饰器（可带 `scope`） |
| `next` | string[] | 可通往的下一层 |
| `weather_pool` | object | 天气 → 权重 |
| `time_range` | int[2] | 本层允许的时段（分钟，0–1440） |

## 7. 任务 `data/quests/`

> v3 变更：`stages[].objective` 已改为 `objectives` 数组，`dialogue_key` 改为引用 `dialogue.*` 的 `dialogue`，并新增 `type`/`chain`。字段以 [schema_v3.md](schema_v3.md) 为准。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` / `desc_key` | string | `quest.*` |
| `giver` | string | 发布 NPC 标识 |
| `prereq` | string[] | 前置任务 id |
| `stages` | object[] | `{id, objective, dialogue_key, next}`，阶段内 `id` 唯一 |
| `stages[].objective.type` | string | `capture` / `talk` / `reach` |
| `rewards` | object[] | `{type, id, n}` |

## 8. 地图 `data/maps/` 与遇敌表 `data/encounters/`

**地图**：一大张手工摆放的地图，按 `chunk_size` 切成多个场景，运行时按相机周围按需加载。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `map.*` |
| `chunk_size` | int | 单块像素尺寸 |
| `bounds` | int[4] | `[x, y, w, h]`，世界边界 |
| `chunks` | string[] | `res://` 场景路径（未创建时校验器只警告） |
| `player_spawn` | int[2] | 首次进入坐标 |
| `encounter_table` | string | 引用遇敌表 |
| `weather_table` | object | 天气 → 权重，`WorldClock.roll_weather` 使用 |
| `day_length_sec` | number | 游戏内一天对应的现实秒数 |
| `music` | string | BGM 资源路径，可空 |
| `quest_hooks` | string[] | 进入该地图时检查的任务 |

**遇敌表**：按区域给生物池，带时段与天气过滤。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `enc.*` |
| `zones[].id` | string | 区域标识，表内唯一 |
| `zones[].creatures` | object[] | `{id, w}`，权重 >0 |
| `zones[].level` | int[2] | `[最小等级, 最大等级]` |
| `zones[].team` | int[2] | `[最少只数, 最多只数]`，取值 1..3，决定敌方出场数量 |
| `zones[].tier` | string | `normal` / `elite` / `boss`，对应 `ai.<tier>` 权重 |
| `zones[].time` | string[] | `dawn` / `day` / `dusk` / `night` |
| `zones[].weather` | string[] | `clear` / `rain` / `fog` / `storm` / `snow` |

## 9. AI `data/ai_profiles/`

第一版用效用打分，不引入行为树。难度差异靠权重与信息可见度。

三档预留配置：`ai.normal`（普通）、`ai.elite`（精英）、`ai.boss`（BOSS），由遇敌区的 `tier` 决定；档位缺失时回落到生物自带的 `ai_profile`，再回落到 `ai.normal`。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | `ai.*` |
| `knowledge` | string | `full` / `partial` / `none`：AI 知道多少玩家信息（暂未参与打分） |
| `noise` | float | 0–1，随机扰动，避免出招呆板 |
| `weights` | object | `lethal/damage/element_advantage/status/cleanse/self_preserve/resource_save` 的评分权重 |

## 10. 全局平衡 `data/balance.json`

不分条，整份一个对象，由 `rules/` 读取；改动不需要重启工程结构。

| 段 | 说明 |
|---|---|
| `capture` | 捕获公式参数：血量系数上下限、异常与天气加成、概率钳制区间 |
| `talisman` | 画符：形状/笔顺权重、简易模式得分、符品系数上下限 |
| `damage` | 伤害：等级系数、随机浮动区间 |
| `growth` | 经验曲线类型与基数 |
| `element` | 属性倍率：默认值、克制 `advantage`、被克 `disadvantage` |
| `battle` | 队伍配置：`party_size`（3）、`skill_slots`（3） |

捕获率 = 基础捕获率 `1 - capture.base / 255` × 血量系数（满血取 `hp_factor_min`，残血逼近 `hp_factor_max`）× 状态系数（`1 + status_bonus × 状态数`）× 符品系数，最后钳制在 `clamp_min..clamp_max`。

---

## 11. 存档

两份，都在 `user://saves/slot_<N>/` 下，写入采用「临时文件 + 重命名」防止半截档。

| 文件 | 内容 | 生命周期 |
|---|---|---|
| `meta.json` | 局外长期状态（队伍、图鉴、符、任务、旗标、队伍成长 `roster`）+ 世界时间 + 语言 | 长期 |
| `run.json` | 局内肉鸽状态（种子、层数、遗物、修饰器） | 可中途退出续玩，通关或失败即删 |

```json
{
  "schema_version": 2,
  "locale": "zh",
  "meta": {
    "slot": 1,
    "play_time": 1264.5,
    "map": "map.kunlun",
    "pos": [256, 256],
    "party": ["creature.bifang", "creature.baize", "creature.qiongqi"],
    "box": ["creature.qiongqi_king"],
    "talismans": { "talisman.bind": 4 },
    "items": { "item.herb": 2 },
    "currency": 120,
    "dex": { "creature.bifang": { "seen": true, "caught": true, "count": 2 } },
    "quests": { "quest.first_bind": "s1" },
    "flags": { "met_hermit": true },
    "roster": { "creature.bifang": { "lv": 5, "exp": 12 } }
  },
  "world": { "day": 2, "minute": 812.5, "weather": "rain" },
  "run": {
    "active": true,
    "seed": 20261216,
    "floor": 2,
    "level": "level.floor_02",
    "relics": ["relic.wood_charm"],
    "modifiers": [{ "stat": "atk", "mode": "percent", "value": 8, "source": "relic.wood_charm" }]
  }
}
```

规则：

- 存档只存**状态**，不存静态配置；生物、技能等一律存 id。
- 任何结构改动都要把 `schema_version` 加 1，并在 `save_manager.gd::_migrate` 里补一级迁移函数。
- `meta.roster` 是 v2 新增：`creature_id -> {lv, exp}`，记录队伍成员的等级与经验；v1 老档迁移时补空表，读取时按默认等级起步。
- 完整样例见 `data/samples/save.example.json`（校验器会检查它的结构）。

## 12. i18n `data/i18n/strings.csv`

- 表头固定 `keys,zh,en`，第一列是 key；中文与英文都必须非空。
- 数据只写 `*_key`，代码一律 `tr(key)`；带参用 `tr(key).format({...})`，不拼字符串。
- 新增实体时必须同时补 CSV 行，否则校验失败。

## 13. 新增一类数据时要改的地方

1. `data/<新目录>/` 放样例；
2. `autoload/data_registry.gd` 的 `COLLECTIONS` 与 `ID_PREFIXES`；
3. `tools/validate_data.py` 的 `KINDS`、`ID_PREFIXES` 与对应 `check_*`；
4. 本文件补字段表。
