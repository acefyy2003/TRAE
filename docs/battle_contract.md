# BattleUnit 接口契约（v3.1，仅契约，未实现）

战斗实现尚未开始。本文只固定**边界与数据契约**，保证策划按 v3.1 schema 配的数据能被战斗侧直接消费，也保证系统侧（养成/契印/天气）不必为战斗改接口。

## 1. 职责边界

| 归属 | 做什么 | 不做什么 |
|---|---|---|
| `BattleUnit`（战斗侧） | 持有单个上场单位的战斗态、按顺序结算一次行动、对外发事件 | 不读 `data/` 原始 JSON，不推进世界时间，不改 `GameState.roster` 的养成字段 |
| `rules/*`（纯函数） | 命中/暴击/克制/抗性/反射的公式 | 不持有状态、不发信号 |
| 系统侧（已有） | 提供 `MetaProgression.effective_stats()`、`SigilSystem.effects()`、`RunContext.modifiers`、`WorldClock.weather_modifiers()` | 不参与回合流程 |

## 2. 构造与数据来源

```gdscript
# 战斗侧应通过这几个入口取数，不要自己读 JSON
var base_stats: Dictionary = MetaProgression.effective_stats(instance_id)   # 种族值+成长+契印
var species: Dictionary = DataRegistry.get_creature(species_id)             # defense / passives / skill_pool
var skills: Dictionary = ...                                                # DataRegistry.get_skill(skill_id)
var run_modifiers: Array = RunContext.modifiers                             # 肉鸽词条
var weather: Dictionary = WorldClock.weather_data()                         # 天气修正
var phase: Dictionary = WorldClock.phase_data()                             # 时段修正
var boss_phases: Dictionary = DataRegistry.get_boss_phase("boss_phase.*")   # 仅 BOSS 单位
```

## 3. 战斗态字段（建议结构）

| 字段 | 类型 | 来源 |
|---|---|---|
| `instance_id` | string | 个体 id，回写养成时用 |
| `species_id` | string | 当前物种（进化后变化） |
| `level` | int | `GameState.roster` |
| `stats` | Dictionary | `MetaProgression.effective_stats()` + 局内修饰器 + 天气/时段修正叠加后的**本场值** |
| `hp` / `spirit` | int | 本场当前值，不回写存档 |
| `skills` | Array[String] | `roster.skills` 的键 + 等级 |
| `statuses` | Array[Dictionary] | `{id, stacks, remaining_turns}` |
| `flags` | Dictionary | 由状态与被动汇总出的运行期 flags（见 §4） |
| `boss_phase` | int | 仅 BOSS，当前阶段号 |

## 4. flags 消费点（v3.1）

| flags | 消费时机 | 行为 |
|---|---|---|
| `skip_turn` | 回合开始、行动队列生成前 | 该单位本次跳过行动，但仍结算 `tick: turn_start` 的状态 |
| `force_target` | 该单位选择目标时 | 覆盖默认选目标逻辑，不改敌方 AI 的目标策略 |
| `reflect` | 受击伤害结算后 | 按 `ratio` 反弹给攻击方，`tags` 限制物理/特殊 |

汇总规则：`skip_turn` 取或，`force_target` 取最先生效，`reflect` 取 `ratio` 最大。汇总代码应在 `BattleUnit` 内，不改状态/被动数据。

## 5. 伤害管线顺序（约定，实现在 rules/）

1. **命中**：技能 `accuracy` + `hit_tags`（`sure_hit` 免判定） − 目标 `defense.evasion`，钳制到 `balance.combat.hit_clamp`。
2. **暴击**：技能 `crit.chance` × 暴击率修正 − 目标 `defense.crit_resist`，命中则取 `crit.mult`，受 `crit_mult_cap` 限制。
3. **属性克制**：`element.*` 的 `strong`/`weak` 倍率。
4. **抗性**：目标 `defense.resist`（`physical`/`special` + 属性短名），受 `resist_cap` 限制。
5. **其他修饰**：`RunContext.modifiers`、天气/时段修正、状态修饰器。
6. **反射**：按 `reflect` 回敬攻击方（不再次触发反射）。
7. **落地**：扣血、判定倒伏、发事件。

每一步都应是 `rules/` 下的纯函数，输入数值、输出数值，便于批量模拟调平衡。

## 6. BOSS 阶段消费

```gdscript
# 每回合开始调用，返回是否需要切换演出/技能轴
var next_phase: int = BossPhaseResolver.check(battle_unit, boss_phase_data)
```

规则：

- `enter_when.type` 为 `hp_ratio_below/above` 时按当前血量比例判断，`turn_reached` 按回合数判断。
- `transition` 是显式覆盖条件，优先于 `enter_when`。
- 切阶段时执行 `on_enter` 动作（动作字段与对话动作一致），并播放 `text_key` 台词。
- `skill_axis` 优先于 `skill_pool`：该回合有轴条目按轴出招，否则按权重抽池。

## 7. 事件与表现层

`BattleUnit` 不直接操作 UI/动画，只发事件；表现层订阅后播特效、演进化。

| 事件 | 载荷 |
|---|---|
| `damage_dealt` | `{source, target, amount, crit, resisted, reflected}` |
| `unit_fainted` | `{instance_id}` |
| `status_applied` / `status_expired` | `{instance_id, status_id, stacks}` |
| `boss_phase_changed` | `{instance_id, from_phase, to_phase}` |
| `capture_resolved` | `{instance_id, talisman_id, success, score}` |

进化演出由 `cutscene.*` 驱动，播放器只读 `timeline`，不参与战斗结算。

## 8. 不变量（实现时必须守住）

- 战斗结束不回写 `GameState.roster` 的 `level/exp/skills/sigils`，只通过 `MetaProgression.gain_exp()` 等显式接口改。
- 局内修正只存在 `RunContext`，退出即清。
- `BattleUnit` 不得调用 `DirAccess` / `FileAccess` 读数据。
- 所有随机都走 `RunContext.rng` 或显式传入的 RNG，保证种子可复现。
