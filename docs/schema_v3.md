# 数据 Schema v3（系统框架）

> v3.1 已补充：状态/被动 flags、命中/暴击/抗性、任务奖励与对话动作完整字段、boss_phases、进化演出、NPC、商店、契印强化与铸造。见 [schema_v3_1.md](schema_v3_1.md)。

在 v1 骨架基础上补齐：契印 3 件套、爬塔肉鸽（3 层节点 / 词条 / 奖励）、任务与对话、出战 3 人、天气与昼夜表、AI 字段扩展。
基础约定（id 前缀、`*_key` 文案、引用写 id、UTF-8）沿用 [data_schema.md](data_schema.md)，本篇只写新增与变更。

校验：`python3 tools/validate_data.py`（0 错误才可提交）。

---

## 1. 契印 `data/sigils/` + 套装 `data/sigil_sets/`

契印按“件”存，套装加成按“件数档位”存在套装里，避免每件重复写套装效果。

**契印（sigil.）**

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` / `name_key` / `desc_key` | string | 是 | |
| `set_id` | string | 是 | 所属套装 `sigil_set.*` |
| `slot` | int | 是 | 1–3，同一灵兽身上槽位不可重复 |
| `rarity` | int | 是 | 1–5 |
| `effects` | object[] | 是 | `{stat, mode:"flat"/"percent", value}`，`stat` ∈ hp/atk/def/spd/spirit |
| `tags` | string[] | 否 | 检索与掉落过滤用 |

**套装（sigil_set.）**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` / `desc_key` | string | |
| `pieces` | int | 套装总件数（≥2） |
| `bonuses` | object[] | `{pieces, effects[]}`，`pieces` 为生效所需件数，不得超过 `pieces` 总数 |

规则：件数达到 2 / 3 时对应档位生效；`SigilSystem.stat_totals()` 会把“单件效果 + 已生效套装效果”合并。

## 2. 爬塔肉鸽 `data/rogue/`

**节点图（rogue_map.）** `data/rogue/maps/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | |
| `layers` | int | 层数（第一版 3） |
| `entry` | string[] | 入口节点 id |
| `nodes` | object[] | `{id, layer, type, level, next[]}` |
| `nodes[].type` | string | `battle` / `elite` / `event` / `shop` / `rest` / `boss` |
| `nodes[].level` | string | 战斗类节点必填，引用 `level.*` |
| `reward_pools` | string[] | 引用 `rogue_reward.*` |
| `modifier_pool` | string[] | 引用 `rogue_mod.*` |
| `reward_choices` | int | 三选一的数量（≥1） |

**词条（rogue_mod.）** `data/rogue/modifiers/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` / `desc_key` | string | |
| `rarity` | int | 1–5 |
| `stack_max` | int | 可叠加层数 |
| `scope` | string | `run` / `battle` / `floor` |
| `effects` | object[] | 同契印的修饰器形态，进 `RunContext.modifiers` |

**奖励池（rogue_reward.）** `data/rogue/rewards/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | |
| `node_types` | string[] | 该池适用于哪些节点类型 |
| `options` | object[] | `{type:"modifier"/"sigil"/"talisman", id, weight}`，至少 2 项 |
| `options_min` / `options_max` | int | 一次抽几个 |

## 3. 任务与对话

**任务（quest.）** 变更点：

| 字段 | 变化 | 说明 |
|---|---|---|
| `type` | 新增 | `main` / `side` / `dex` |
| `chain` | 新增 | 章节标识，空串表示无章节 |
| `stages[].objectives` | **替代 v2 的 `objective`** | 数组，一个阶段可多目标 |
| `stages[].objectives[].type` | 扩展 | `capture` / `defeat` / `talk` / `reach` / `dex` / `talisman` |
| `stages[].dialogue` | **替代 `dialogue_key`** | 引用 `dialogue.*`；不再直接写文案 key |
| `rewards[].type` | 扩展 | `talisman` / `item` / `currency` |

图鉴任务的 `dex` 目标：给 `creature` 表示“捕获该物种”，或给 `distinct` 表示“已捕获物种数达到 N”。

**对话（dialogue.）** `data/dialogue/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | |
| `speaker_default` | string | 节点没写 speaker 时的默认说话人 |
| `start` | string | 起始节点 id |
| `nodes` | object[] | `{id, speaker, text_key, next, choices[]}` |
| `nodes[].choices[]` | object[] | `{text_key, next, action}` |
| `action.type` | string | `start_quest` / `set_flag` / `give_talisman` / `notify` |

## 4. 天气 `data/weather/` 与昼夜 `data/time/`

**天气（weather.）**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` | string | 存档里存短名（`rain`），数据 id 为 `weather.rain` |
| `capture_mult` | number | 捕捉倍率 |
| `encounter_weight_mult` | number | 遇敌权重倍率 |
| `stat_modifiers` | object[] | `{stat, mode, value, scope:"all"/"enemy"/"ally"}` |
| `tags` | string[] | 玩法标签（wet / cold…） |
| `vfx` | string | 表现层预留，可为空 |

**昼夜（time.）** 目前只有 `time.daycycle`：

| 字段 | 类型 | 说明 |
|---|---|---|
| `minutes_per_day` | int | 一天的游戏内分钟数 |
| `phases[]` | object[] | `{id, start, end, spawn_tags[], stat_modifiers[]}` |
| `phases[].id` | string | `dawn` / `day` / `dusk` / `night` |
| 跨午夜 | — | `end` 可超过 `minutes_per_day`，按环形判断（如 night 1140→1740） |

## 5. 出战队伍与灵兽个体（存档结构）

`GameState.party` 从“物种 id 数组”改为“个体 id 数组”，新增 `roster` 存个体养成数据：

```json
"party": ["inst_0001", "inst_0002", "inst_0003"],
"roster": {
  "inst_0001": {
    "species": "creature.bifang",
    "level": 5,
    "exp": 40,
    "skills": { "skill.vine_snare": 1 },
    "affinity": 12,
    "sigils": ["sigil.kunlun_guard_1"],
    "evolved": false
  }
}
```

出战上限 3，真源在 `data/balance.json → party.max_active`，`GameState.MAX_PARTY` 只做安全上限。
任务进度结构同步改为 `quests[quest_id] = {stage, counts}`。

## 6. AI 字段扩展 `data/ai_profiles/`

| 字段 | 类型 | 说明 |
|---|---|---|
| `tier` | int | 难度档位，≥1 |
| `aggression` | number | 0–1，进攻倾向 |
| `target_policy` | string | `lowest_hp` / `highest_threat` / `random` / `lowest_def` |
| `item_use` | string | `never` / `low_hp` / `always` |
| `switch_policy` | string | `never` / `on_disadvantage` / `on_faint` |
| `flee_hp_ratio` | number | 0–1，低于该血量比例考虑逃跑 |
| `memory_turns` | int | 记住玩家行为多少回合 |
| `knowledge` / `noise` / `weights` | — | 沿用 v1，含义不变 |

## 7. balance.json 新增段

| 段 | 内容 |
|---|---|
| `party` | `max_active`、`max_bench`、`switch_cost`、`first_slot_bonus` |
| `meta` | `level_cap`、`exp_base`、`exp_growth`、`affinity_max`、`skill_upgrade_max`、`skill_upgrade_cost[]`、`sigil_slots` |
| `weather_time` | 天气持续区间、过渡时长、战斗内时间倍率 |
| `rogue` | 重抽次数、失败保留比例、每节点经验/货币 |

## 8. 模块与接口（给策划 / 开发的调用面）

| 模块 | 关键方法 | 说明 |
|---|---|---|
| `QuestManager` | `start(id)` / `notify(type, payload)` / `stage_of(id)` / `is_completed(id)` / `track/untrack` | `notify` 是唯一目标推进入口：`capture`/`defeat` 传 `{creature}`，`talk` 传 `{npc}`，`reach` 传 `{map}`，`talisman` 传 `{id}` |
| `DialogueRunner` | `start(id)` / `advance()` / `choose(index)` / `choices()` / `end()` | 只派发 `dialogue_*` 信号，UI 负责渲染 |
| `RunManager` | `start_run(map_id, seed)` / `available_nodes()` / `enter_node(id)` / `complete_node(result)` / `pick_reward(index)` / `fail(reason)` / `finish()` | 三选一由 `complete_node` 产出、`pick_reward` 应用 |
| `MetaProgression` | `create_instance(species, level)` / `gain_exp(id, n)` / `evolve(id)` / `learn_skill` / `upgrade_skill` / `add_affinity` / `effective_stats(id)` / `settle_run(packet)` | `effective_stats` = 种族值+成长+契印 |
| `SigilSystem` | `equip(id, sigil)` / `unequip` / `equipped` / `set_counts` / `active_set_bonuses` / `stat_totals` / `validate` | 返回 `{ok, reason}`，不抛错 |
| `WorldClock` | `set_weather(id)` / `set_time(day, minute)` / `weather_modifiers(stat, scope)` / `phase_modifiers(stat)` / `capture_multiplier()` / `encounter_multiplier()` | 天气/时段与玩法的唯一挂钩点 |
| `rules/stat_modifier.gd` | `StatModifier.sum/group/apply/apply_to_stats` | 纯函数，无节点依赖，可单测 |
| `EventBus` | `quest_*` / `dialogue_*` / `run_*` / `meta_*` / `sigil_*` / `party_changed` | 系统与 UI 的唯一通信方式 |

## 9. 自检

```bash
python3 tools/validate_data.py                          # 数据 + i18n
godot --headless --path . -- --smoke                    # 启动自检
godot --headless --path . res://tests/system_smoke.tscn # 系统框架自检（60 项）
```
