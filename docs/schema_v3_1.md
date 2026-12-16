# 数据 Schema v3.1（补字段与集合）

在 v3 系统框架上补齐三块：**行为 flags（被动/状态）**、**命中/暴击/抗性**、**任务奖励与对话动作的完整字段**；并新增三块**空集合**（schema 与校验就绪，内容未填）。

沿用 v3 约定（id 前缀、`*_key` 文案、引用写 id）。存档结构未变，仍是 `schema_version = 3`；本次只改数据 schema。

校验：`python3 tools/validate_data.py`。

---

## 1. 行为 flags（状态与被动共用）

`status.flags` 与 `passive.flags` 结构完全一致：

| 字段 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `skip_turn` | bool | false | 携带者跳过行动（缠绕/眩晕类） |
| `force_target` | string | "" | 强制出手目标：`""`（不强制）/`self`/`random_enemy`/`random_ally`/`lowest_hp_ally` |
| `reflect` | object | `{"ratio":0,"tags":[]}` | 受击反弹：`ratio` 为 0–0.5 的比例，`tags` ∈ `physical`/`special`，空表示不反弹 |

语义约定：

- `skip_turn` 由战斗侧在回合开始时读取，命中则跳过该单位行动，但仍结算状态 tick。
- `force_target` 只在“该单位出手”时覆盖其目标选择，不改变敌方 AI 的目标策略。
- `reflect` 在伤害结算后按比例把伤害回敬给攻击方；`tags` 限制只对物理/特殊生效。
- flags 不叠加：同一单位多条来源时，`skip_turn` 取逻辑或，`force_target` 取最先生效者，`reflect` 取 `ratio` 最大的一条。

**被动**（新增类型 `passive.`，`data/passives/`）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` / `name_key` / `desc_key` | string | |
| `triggers` | string[] | `battle_start` / `turn_start` / `turn_end` / `on_hit` / `on_faint` / `on_capture` |
| `flags` | object | 同上 |
| `effects` | object[] | `{stat, mode, value}`，与契印/词条同构 |

生物通过 `passives: ["passive.*"]` 引用，可为空数组。

## 2. 命中 / 暴击 / 抗性

**技能**新增两个字段（`accuracy` 保留为命中基础值）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `crit` | object | `{chance: 0–100, mult: 1.0–3.0}`；状态类技能写 `chance: 0` |
| `hit_tags` | string[] | `sure_hit` / `ignore_evasion` / `cannot_crit` |

**生物**新增 `defense`：

| 字段 | 类型 | 说明 |
|---|---|---|
| `defense.evasion` | number | 0–50，闪避百分数 |
| `defense.crit_resist` | number | 0–100，降低被暴击概率 |
| `defense.resist` | object | 抗性表：键为 `physical`/`special` 或属性短名（`fire`/`water`…），值 -1..1；负数表示弱点 |

**balance.combat** 提供全局上下限：`hit_clamp`、`evasion_cap`、`crit_chance_base`、`crit_chance_cap`、`crit_mult_default`、`crit_mult_cap`、`resist_cap`、`reflect_cap`。

## 3. 任务奖励完整字段

`quest.rewards[]`：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `type` | string | 是 | `talisman` / `item` / `currency` / `exp` / `sigil` / `unlock` / `flag` |
| `id` | string | 视类型 | `talisman`/`sigil`/`item`/`unlock`/`flag` 必填；`currency`/`exp` 必须留空 |
| `n` | int | 是 | 数量，≥1（经验/货币为大数） |
| `scope` | string | 仅 exp | `party`（默认）/`all`/`instance`；`instance` 时 `id` 填个体 id |
| `text_key` | string | 否 | 奖励提示文案 key，须存在于 i18n |

发放行为：`sigil` 进背包（`items`），由养成界面装备；`unlock` 写入 `flags.unlocks[id]`；`flag` 写入 `flags[id]`；`exp` 走 `MetaProgression.gain_exp()`。

## 4. 对话动作完整字段

两处可用：`nodes[].choices[].action`（选项触发）与 `nodes[].actions[]`（进入节点即触发，v3.1 新增）。

| 动作 `type` | 必填字段 | 可选 | 说明 |
|---|---|---|---|
| `start_quest` | `id`（`quest.*`） | — | 启动任务 |
| `notify` | `objective` | `payload` | 推进任务目标，等价 `QuestManager.notify(type, payload)` |
| `set_flag` | `id` | `value`（默认 true） | 置剧情旗标 |
| `give_talisman` | `id`（`talisman.*`） | `n` | 发符 |
| `give_item` | `id` | `n` | 发物品 |
| `add_currency` | `n` | — | 加货币 |
| `start_run` | — | `map`（`rogue_map.*`）、`seed` | 进入爬塔 |
| `unlock` | `id` | — | 解锁标记 |

## 5. BOSS 阶段 `boss_phase.*`（`data/bosses/`，内容未填）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | string | `boss_phase.*` |
| `boss` | string | 引用 `creature.*` |
| `phases` | object[] | 至少一个阶段 |
| `phases[].index` | int | 阶段号，≥1 且唯一 |
| `phases[].enter_when` | object | `{type, value}`；`type` ∈ `hp_ratio_below`/`hp_ratio_above`/`turn_reached`/`always` |
| `phases[].skill_axis` | object[] | 技能轴：`{turn, skill}`，按回合固定出招 |
| `phases[].skill_pool` | object[] | 随机池：`{id, weight}`；与 `skill_axis` 至少有一个 |
| `phases[].text_key` | string | 阶段台词 key，可为空 |
| `phases[].transition` | object | `{on, to}` 显式转阶段条件，`to` 必须是已存在的阶段号 |
| `phases[].on_enter` | object[] | 进场动作，复用第 4 节动作字段 |

`skill_axis` 优先于 `skill_pool`：该回合有轴条目就按轴出招，否则从池里按权重抽。

## 6. 进化演出 `cutscene.*`（`data/cutscenes/`，内容未填）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | string | `cutscene.*` |
| `name_key` | string | |
| `from` / `to` | string | 引用 `creature.*` |
| `timeline` | object[] | 时序步骤，`at` 必须递增且不超过 `total_duration` |
| `timeline[].type` | string | `fade`/`sprite_swap`/`text`/`shake`/`flash`/`sfx`/`bgm`/`wait`/`hold` |
| `timeline[].at` | number | 相对秒 |
| `timeline[].duration` | number | `fade`/`wait`/`hold`/`shake`/`flash` 必填 |
| `timeline[].text_key` | string | `text` 步骤必填，须在 i18n |
| `timeline[].fx` | string | 特效资源标识 |
| `total_duration` | number | >0 |
| `skippable` | bool | 是否可跳过 |

生物的 `evolution[].cutscene` 应引用 `cutscene.*`；该集合为空时校验器只警告，不判错。

## 7. NPC `npc.*`（`data/npcs/`，内容未填）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | string | `npc.*` |
| `name_key` / `desc_key` | string | |
| `role` | string | `quest_giver`/`merchant`/`wanderer`/`boss_gate`/`dex_keeper` |
| `zone` | string | 所属区域标识（5 区划分由内容侧定义） |
| `placements` | object[] | `{map, pos:[x,y], facing}`，`map` 须存在 |
| `dialogue` | string | 默认对话 `dialogue.*`，可空 |
| `quest_hooks` | string[] | 关联任务 `quest.*` |

## 8. 运行时接口

| 组件 | 接口 | 说明 |
|---|---|---|
| `DataRegistry` | `get_passive(id)` / `get_boss_phase(id)` / `get_cutscene(id)` / `get_npc(id)` | 只读查询 |
| `QuestManager` | `_apply_reward(reward)`（内部统一入口）/ `_grant_exp(amount, scope, target)` | 奖励类型集中在一处，新增类型改这里 + 校验器 |
| `DialogueRunner` | `nodes[].actions` 自动执行；`_run_action(action)` | 动作集合见第 4 节 |
| `BattleUnit` | 见 [battle_contract.md](battle_contract.md) | 只定义契约，未实现 |

## 9. 自检

```bash
python3 tools/validate_data.py
godot --headless --path . res://tests/system_smoke.tscn
```

`system_smoke` 已覆盖：状态/被动 flags、技能暴击、生物抗性、exp/unlock 奖励、对话节点动作。
