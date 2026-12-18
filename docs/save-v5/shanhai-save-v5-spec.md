# 存档 Schema v5 定稿（A3 会签版）

| 项 | 值 |
|---|---|
| 文档性质 | **规范定稿**，供客户端开发会签后冻结；不含存档代码 |
| 依据 | A1 冻结件（世界 81920×64512 px、32 px/m、chunk 1024 px、80×63=5040 块）、B1 验收结论 |
| 基线版本 | 1.21.10 现网 `schema_version = 4` |
| 目标版本 | `schema_version = 5`（2.0 全程不再升版，除非走 §10 迁移） |
| 冻结条件 | §13 会签清单已冻结（决议栏全部填定）；§14 不兼容点已接受；§15 开放问题 **Q1–Q6 已全部决议** |
| 冻结状态 | **v5-FINAL（2026-12-19）**：规范内容冻结，仅待 §13 三方签署；签署后不得再改字段 |
| 强制要求 | 任何字段增删必须同步本文件 + `validate_save` 校验器 + 夹具；否则 CI 拒绝合并 |

**签署栏**

| 角色 | 姓名 | 状态 | 日期 |
|---|---|---|---|
| 技术架构 | | 已签（本稿） | 2026-12-19 |
| 客户端开发 | | 待签（见 §13.4） | |
| 游戏开发 | | 待签（见 §13.4） | |
| 主策划 | | 待签（见 §13.4） | |

---

## 0. 结论摘要

| # | 决策 | 说明 |
|---|---|---|
| S1 | 主档 `meta.json`（内含 `meta` + `world`）+ `prebattle.json`（可选 `run.json`） | 战斗态不再落主档；`battle.json` 不生成 |
| S2 | `world.deltas` 为**稀疏增量**，键 `zone:cx:cy` | 只存"被改变"的块，全图 5040 块不逐个落盘 |
| S3 | **只存战前快照**：`battle.json` 在 2.0 永不生成（Q1 已决） | 战中退出回到战前重打；B 结构留档不实现 |
| S4 | v1→v4 沿既有迁移链；**v4→v5 不是坐标迁移，而是传承导入** | 位置丢弃，落 `region.entry_spawn` |
| S5 | 移动字段采用"**读双写一**" | 旧键可读、只写新键，给客户端一个版本缓冲 |
| S6 | 未知字段**严格丢弃**（Q2）；`schema_version` 超前一律拒读（Q5） | 单机不做降级回滚 |
| S7 | 容量硬上限：主档 ≤ 640 KB（其中 `deltas` ≤ 256 KB）；槽位目录 ≤ 2 MB | 超限走 §6.5 淘汰 |
| S8 | `player_hp` = 神血当前值，**1–100**，写入夹紧、上限 100（Q3） | 越界按 E05 修正，不报错 |
| S9 | 版本控制**最小实现**：仅顶层全局 `revision`，不引入块级 rev（Q6） | 单写者模型，无并发需求 |

---

## 1. 范围

### 1.1 本次定义

- 存档文件布局、命名、生命周期；
- 顶层与各段的**完整字段表**（类型/必填/默认/写入方/读取方）；
- `world.deltas` 的键、值、容量、淘汰、与 `gen_version` 的交互；
- `battle` / `prebattle` 两套战斗持久化结构；
- v1→v5 迁移链的逐跳契约与失败行为；
- 夹具矩阵与校验规则；
- 会签字段清单与不兼容点清单。

### 1.2 不在本次范围

- 存档 UI（槽位列表、缩略图、删除确认）；
- 云同步 / 跨设备（单机，无服务端）；
- `run.json`（异境肉鸽）内部结构 —— 沿用 1.21.10，不在 A3 冻结范围，只保证不被 v5 破坏；
- 具体 GDScript 实现。

### 1.3 不变项（必须保持）

| 项 | 约束 |
|---|---|
| 槽位数 | 3 槽，`user://saves/slot_1..3/` |
| 旧单档 | `user://` 根下的旧档仍并入槽 1 |
| 原子写 | 先写 `.tmp` 再 rename，绝不原地覆盖 |
| 只读数据 | 存档不写任何 `res://` 内容 |
| 时长语义 | `play_time` = 秒（float），累计游玩 |

---

## 2. 文件布局

```
user://saves/slot_N/
  meta.json          # 主档：进度 + 世界状态（含 deltas）
  meta.bak.json      # 上一次成功写入的主档（只留 1 份）
  meta.tmp           # 写入中间态（正常退出时不存在）
  battle.json        # 不生成（Q1 已否决战中存档；结构仅留档于 §7.2）
  prebattle.json     # 可选：战前快照（策略 A 必生成，战中退出用）
  run.json           # 可选：异境肉鸽（沿用 v4 结构）
```

| 文件 | 何时存在 | 上限 | 谁写 |
|---|---|---|---|
| `meta.json` | 始终 | 640 KB | SaveManager |
| `meta.bak.json` | 有成功写入后 | 640 KB | SaveManager |
| `meta.tmp` | 写入过程中 | — | SaveManager（异常残留） |
| `battle.json` | **永不生成**（Q1）；仅留占位说明 | 32 KB（结构留档） | BattleContext |
| `prebattle.json` | 进入战斗前 | 主档 + 8 KB（≤ 648 KB） | BattleContext |
| `run.json` | 在肉鸽局内 | 64 KB | RunContext |

**槽位目录总量** ≤ 2 MB（各项上限之和，含 `.bak`，不含 `.tmp`）。

---

## 3. 公共约定

### 3.1 类型

| 记号 | JSON 类型 | 说明 |
|---|---|---|
| `int` | number（整数） | 不得出现 `1.0` 形式；读取时 `int()` 强转 |
| `float` | number | 坐标、时长；比较用 ε = 0.01 |
| `str` | string | UTF-8；id 不含空格 |
| `bool` | true/false | |
| `id[]` | string 数组 | 必须来自 `DataRegistry` 或 `roster` |
| `dict` | object | 键为 `str` |

**数字精度**：Godot 4 的 `JSON.parse_string` 把数字解析为 float64。规则：
- 所有整数字段必须 ≤ 2^53（当前最大 `saved_at_unix` ≈ 1.8e9，安全）；
- 世界坐标最大 81920，float64 精确，落盘**不取整**，但读入后必须夹到 `[0, 81920]` / `[0, 64512]`；
- 禁止把 `Vector2` 直接序列化成引擎对象，一律 `[x, y]` 数组。

### 3.2 时间

| 字段 | 权威性 | 规则 |
|---|---|---|
| `saved_at_unix` | **权威** | UTC 秒，int |
| `saved_at` | 展示用 | 本地时间字符串，**禁止解析**（时区不可靠） |
| `play_time` | 权威 | 秒，float，累计值，不回退 |

### 3.3 未知字段与版本超前

| 情况 | 行为 |
|---|---|
| 读到未知字段 | **丢弃**，写回时不保留（Q2 已决） |
| `schema_version` > 5 | **拒绝载入**，提示"存档来自更新版本"，**不写入、不覆盖**（Q5 已决；1.21.10 及更早版本须同步加此闸门，见 §14 B4） |
| `schema_version` < 5 | 走 §10 迁移链 |
| `schema_version` 缺失 | 视为 1，走迁移链 |
| `content_version` 不匹配 | 允许载入，但校验引用；悬空引用走 §11 E06 降级 |

> `content_version` 不参与拒绝，只用于"引用了已删除内容"时的降级：丢失的 id 从 `party/box/dex` 中剔除并记日志（不静默改 `quests`）。

### 3.4 序列化顺序（写盘确定性）

`JSON.stringify(data, "\t", true)` 后按**字典序**排列键（含嵌套）。目的：同一状态两次存档字节一致，便于 diff、CRC 与夹具比对。

### 3.5 完整性

```json
"integrity": { "algo": "fnv1a32", "value": 3819238471 }
```

| 规则 | 说明 |
|---|---|
| 计算范围 | `meta` + `world` 两个子对象的规范化 JSON 字节（不含 `integrity` 自身） |
| 缺失 | 允许载入，记 warning（v5 前期兼容） |
| 不匹配 | 视为损坏：回退 `.bak`；`.bak` 也坏 → 报 E08 |

---

## 4. 顶层结构

```json
{
  "schema_version": 5,
  "content_version": "2.0.0",
  "gen_version": 3,
  "saved_at": "2026-12-19 10:00",
  "saved_at_unix": 1797700000,
  "revision": 12,
  "locale": "zh_CN",
  "integrity": { "algo": "fnv1a32", "value": 0 },
  "meta": { },
  "world": { },
  "legacy_import": { }
}
```

| 字段 | 类型 | 必填 | 默认 | 写入 | 读取 | 说明 |
|---|---|---|---|---|---|---|
| `schema_version` | int | 是 | — | SaveManager | 全部 | 恒 5 |
| `content_version` | str | 是 | `"0.0.0"` | SaveManager | 载入校验 | 数据版本，不参与拒读 |
| `gen_version` | int | 是 | 0 | SaveManager | WorldState | chunk 生成算法版本，决定 deltas 是否可用 |
| `saved_at` | str | 是 | — | SaveManager | UI 槽位 | 展示用，不解析 |
| `saved_at_unix` | int | 是 | 0 | SaveManager | UI 排序 | 权威时间 |
| `revision` | int | 是 | 0 | SaveManager | SaveManager | 单调 +1，用于检测"自动存档覆盖手动存档" |
| `locale` | str | 是 | `"zh_CN"` | SaveManager | UI | 仅影响默认展示 |
| `integrity` | dict | 否 | — | SaveManager | 载入校验 | 见 §3.5 |
| `meta` | dict | 是 | — | GameState | GameState | 进度，见 §5 |
| `world` | dict | 是 | — | WorldState | WorldState | 空间状态，见 §6 |
| `legacy_import` | dict | 否 | — | LegacyImporter | UI | 仅传承导入产生，见 §5.4 |

---

## 5. `meta` 段（进度）

### 5.1 字段表

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `slot` | int | 是 | 1 | 1..3，与目录一致，不一致以目录为准并纠正 |
| `save_name` | str | 是 | `""` | 空则 UI 显示"槽位 N" |
| `play_time` | float | 是 | 0.0 | 秒，累计，单调 |
| `party` | `id[]` | 是 | `[]` | **个体 id**（`roster` 的键），1..6 |
| `box` | `id[]` | 是 | `[]` | 个体 id，仓库 |
| `roster` | dict | 是 | `{}` | 个体 id → 个体数据（含 `sigils[]`） |
| `talismans` | dict | 是 | `{}` | 符 id → 数量 |
| `sigil_levels` | dict | 是 | `{}` | 契印 id → 等级（0..9） |
| `items` | dict | 是 | `{}` | 道具 id → 数量 |
| `currency` | int | 是 | 0 | 贝/币，≥ 0 |
| `dex` | dict | 是 | `{}` | 物种 id → `{seen, caught, count}` |
| `quests` | dict | 是 | `{}` | 任务 id → `{stage, counts}` |
| `flags` | dict | 是 | `{}` | 旗标名 → `bool`/`int`/`str` |
| `player_hp` | int | 是 | 100 | **神血当前值，范围 1–100，上限 100**；写入时 `clamp(v,1,100)`（Q3 已决） |

**v4 → v5 移除的字段**（搬家到 `world`，见 §14 B2）：

| 旧字段 | 新位置 |
|---|---|
| `map` | `world.region_id` 的推导输入（`map.shanhai` → 单值，不直接存） |
| `zone` | `world.zone_id` |
| `pos` | `world.pos`（**且值被重定，见 §10.5**） |
| `battle` | `battle.json`（v1→v2 迁移补的空 dict，若为空直接丢弃） |

### 5.2 `roster` 个体结构（继承 v3，不改）

```json
"inst_0001": {
  "species": "creature.bifang",
  "level": 12,
  "exp": 340,
  "hp": 31, "hp_max": 40,
  "mp": 4, "mp_max": 10,
  "skills": ["skill.ember", "skill.guard"],
  "passives": ["passive.thick_hide"],
  "sigils": ["sigil.fire_1", "sigil.fire_1"],
  "nickname_key": "",
  "bond": 3,
  "locked": false
}
```

| 约束 | 说明 |
|---|---|
| 键必须是 `inst_` 前缀 | 与 `party`/`box` 引用一一对应 |
| `sigils` 数量 | ≤ 该物种 `sigil_slots`（默认 3），超了截断并记 E06 |
| `hp` ≤ `hp_max`、`mp` ≤ `mp_max` | 越界夹紧 |
| `species` 必须存在 | 不存在 → 个体整个丢弃（记日志） |

### 5.3 `quests` 结构（继承 v3）

```json
"quest.first_bind": { "stage": "s2", "counts": { "obj.capture_1": 2 } }
```

| 约束 | 说明 |
|---|---|
| `stage` 必须是该任务合法阶段 | 非法 → 回退到第一阶（不判失败） |
| `counts` 键必须是该任务 objective id | 悬空键保留但不参与判定 |

### 5.4 `legacy_import`（仅传承导入产生）

```json
"legacy_import": {
  "from": "1.21.10",
  "src_schema": 4,
  "src_zone": "qingqiu",
  "at_unix": 1797700000,
  "dropped": ["pos", "clock", "run"],
  "remapped_quests": ["quest.reach_altar"]
}
```

| 字段 | 说明 |
|---|---|
| `from` / `src_schema` | 来源版本，用于问题排查 |
| `src_zone` | 玩家原来所在 zone，决定落点区域 |
| `dropped` | 已丢弃的段名清单，UI 提示用 |
| `remapped_quests` | 因位置失效被回退到阶段起点的任务 |

---

## 6. `world` 段（空间状态 + 增量）

### 6.1 字段表

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `unit_px_per_m` | int | 是 | 32 | 自校验；与运行时不一致 → 拒读（E05） |
| `chunk_px` | int | 是 | 1024 | 同上 |
| `origin_version` | int | 是 | 2 | 坐标系版本；1 = 旧 10240 世界，2 = A1 冻结 |
| `region_id` | str | 是 | `""` | `region.nan_shan` 等 |
| `zone_id` | str | 是 | `""` | 沿用 1.21.10 zone id |
| `chunk` | `int[2]` | 是 | `[0,0]` | `[cx, cy]`，范围 `0..79` / `0..62` |
| `pos` | `float[2]` | 是 | `[0,0]` | 世界像素，范围 `[0,81920]` / `[0,64512]` |
| `day` | int | 是 | 1 | 天数，≥1 |
| `minute` | float | 是 | 480.0 | 当日分钟 `[0,1440)` |
| `weather` | str | 是 | `"clear"` | 天气 id |
| `daycycle` | str | 是 | `"time.daycycle"` | 昼夜阶段 id |
| `spawn_seed` | int | 是 | 0 | 世界级随机种子（明雷/事件抖动） |
| `deltas` | dict | 是 | `{}` | 见 §6.2 |

**位置一致性规则**（载入时必须校验）：

```
cx = floor(pos.x / 1024), cy = floor(pos.y / 1024)
断言 0 <= cx <= 79, 0 <= cy <= 62
断言 [cx, cy] == chunk           // 不符则以 pos 重算 chunk 并纠正
断言 zone_id 落在 region_id 的 zones 列表内
```

### 6.2 `deltas` 结构与语义

```json
"deltas": {
  "qingqiu:3:17": {
    "props":   [12, 13, 40],
    "events":  ["event.qingqiu_first_bind"],
    "uniques": ["wild.elite_baize_01"]
  }
}
```

| 键 | 值类型 | 含义 | 生成时机 |
|---|---|---|---|
| `props` | `int[]` | 该块内**被消耗**的物件 `uid`（采集/开箱/破坏） | 交互成功时 |
| `events` | `str[]` | 该块内**已完成**的一次性事件 id | 事件 `once` 完成时 |
| `uniques` | `str[]` | 该块内**已击败**的一次性明雷/精英 id | 战斗胜利时 |

**键格式**：`"{zone_id}:{cx}:{cy}"`，全部十进制，无前导零，无空格。**这是技术命名，一旦冻结即成为存档契约**（见 §14 B5）。

| 规则 | 说明 |
|---|---|
| 只存"变化" | 未变化的块**不出现**在 `deltas` 里；全图 5040 块不逐个落盘 |
| 空块清理 | `props/events/uniques` 全空的块在写盘前删除 |
| 排序 | `props` 升序去重；`events`/`uniques` 字典序去重；块键按 `(cx, cy)` 排序 |
| `uid` 来源 | 烘焙期分配，块内唯一，**跨版本不稳定**（由 `gen_version` 兜底） |
| 块级 `rev` | **不设**（Q6 已决）：块内容无独立版本号；新旧判定与冲突检测统一走顶层 `revision` |
| `spawn_seed` 无关 | `deltas` 不存明雷随机状态；明雷按 `spawn_seed` + 时间重生 |

### 6.3 `gen_version` 交互（关键）

| 存档 `gen_version` | 运行时 `gen_version` | 处理 |
|---|---|---|
| 相同 | 相同 | 正常应用 `deltas` |
| 不同 | — | **丢弃整份 `deltas`**，保留 `meta` 全部进度；`legacy_import` 追加 `"deltas_reset": true`；UI 一次性提示"地图资源已重置，采集点会重新出现" |

**为什么整份丢弃而不是逐块**：`uid` 是烘焙期序号，重烘焙后序号含义改变，逐块保留会造成"采了别的东西"。整份丢弃是可解释的行为。

**代价**：玩家已开的一次性宝箱会重新出现。为控制损失，规定：

> **凡 `once = true` 的事件，必须同时写一个 `meta.flags` 旗标**（`persist_flag`，必填字段）。这样 `deltas` 被丢弃后，事件仍可由 flags 判定为"已完成"，只有纯资源类 `props` 会重置。

这条要求会反向修改事件 schema（`event.<id>.json` 增加必填 `persist_flag`），需游戏开发会签（见 §13 C4）。

### 6.4 容量

| 维度 | 上限 | 触发时 |
|---|---|---|
| 单块 `props` | 512 | 超出记 E07，截断保留前 512 |
| 全局 `props` | 20,000 | 走 §6.5 淘汰 |
| 全局 `events` | 2,000 | 同上 |
| 全局 `uniques` | 500 | 同上 |
| 序列化后 `deltas` | 256 KB | 走 §6.5 |

### 6.5 淘汰策略

```
若 deltas 序列化 > 256 KB 或 条目超限：
  1. 按"块最近访问时间"升序（WorldState 维护内存 LRU 时间戳）
  2. 整块删除最久未访问者，直到低于 80% 阈值
  3. 记 world.deltas_evicted += n（仅日志，不写存档字段）
  4. 被删块下次进入时按"未消耗"重建
```

**可接受的损失**：远古区域的开箱记录。**不可接受的损失**：`events`/`uniques` —— 因此这两类**永不参与淘汰**，只淘汰 `props`；若 `events`+`uniques` 自身超限，说明内容规模失控，按 E07 阻断存档并报错（开发期暴露，不带到线上）。

### 6.6 跨区与写盘时机

| 场景 | 行为 |
|---|---|
| 走路跨区 / 跨块 | **只更新内存**，不写盘、不触发存档 |
| 篝火 / 剧情节点 / 手动存档 | 写 `meta.json`（含当时全部 `deltas`） |
| 战斗前 | 写 `prebattle.json`，**不写** `meta.json` |
| 战斗后 | 更新内存；下一次存档统一落盘 |
| 退出游戏 | 若在安全点 → 写盘；否则只写 `prebattle.json`（若在战斗中） |

---

## 7. `battle` 段（策略 A / B）

> **Q1 已决：2.0 只做策略 A，`battle.json` 永不生成。** §7.2 的结构仅作留档，供未来重开"战中续战"时随 `battle.schema` 升版启用；实现方不得提前落地该文件。

### 7.1 两套策略

| | A（**最终，Q1 已决**） | B（**已否决，2.0 不实现**） |
|---|---|---|
| 战斗前 | 写 `prebattle.json` | 写 `prebattle.json` |
| 战斗中 | 不写 | 写 `battle.json`（每回合结束） |
| 战斗后 | 删除 `prebattle.json` | 删除两个文件 |
| 战中退出 | 回到战前状态，重打 | 从 `battle.json` 续战 |
| 本规范 | **实施** | **不实施**：结构留档，仅当未来重开"战中续战"需求时随 `battle.schema` 升版启用 |

### 7.2 `battle.json` 结构

```json
{
  "schema": 1,
  "encounter": "enc.nan_shan",
  "seed": 123456789,
  "tick": 1432,
  "turn": 7,
  "atb": { "tick_hz": 60, "full": 1000, "spd_div": 6 },
  "units": [
    {
      "iid": "inst_0001", "side": 0, "slot": 0,
      "hp": 31, "hp_max": 40, "mp": 4, "mp_max": 10,
      "gauge": 780, "state": "ready",
      "statuses": [ { "id": "status.burn", "stacks": 1, "ticks_left": 12 } ],
      "acted_tick": 1400
    }
  ],
  "queue": ["inst_0001"],
  "pending": { "side": 0, "iid": "inst_0001", "kind": "command" },
  "log": [ { "tick": 1400, "type": "damage", "from": "inst_0001", "to": "w2", "v": 12 } ],
  "prebattle": "prebattle.json"
}
```

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `schema` | int | 是 | 战斗结构版本，独立于 `schema_version` |
| `encounter` | str | 是 | 遇敌表 id；不存在 → E06，回退战前状态 |
| `seed` | int | 是 | 战斗 RNG 种子 |
| `tick` | int | 是 | 已推进 tick（60 Hz 整数） |
| `turn` | int | 是 | 回合序号（玩家操作次数），≥0 |
| `atb` | dict | 是 | 恒定值，写进存档用于自校验（改动即视为不兼容） |
| `units` | array | 是 | 顺序 = 出手序（`side` 升序、`slot` 升序） |
| `queue` | `str[]` | 是 | 同 tick 满条待行动队列 |
| `pending` | dict | 否 | 玩家待输入；存档时必有（否则无法续） |
| `log` | array | 否 | 最近 ≤ 50 条，仅 UI 回放，可丢 |
| `prebattle` | str | 是 | 固定 `"prebattle.json"` |

**单位引用规则**：`iid` 只能是 `meta.roster` 的键或 `"w{n}"`（敌方临时 id，`w1..w6`）。**禁止**存 `ObjectID` / `instance_id` / 节点路径。

**状态机约束**：`state ∈ {wait, ready, acting, dead}`；`gauge ∈ [0,1000]`；`ticks_left ≥ 0`。载入时做一次不变量修复（夹紧 + 非法 status 丢弃），并记 E05。

### 7.3 `prebattle.json`

**= `meta` + `world` 的完整快照**，加一个头：

```json
{
  "schema_version": 5,
  "captured_unix": 1797700000,
  "meta": { },
  "world": { }
}
```

| 规则 | 说明 |
|---|---|
| 内容 | 与主档同构（同样走 §11 校验），避免两套结构 |
| 大小 | ≈ 主档，≤ 648 KB |
| 覆盖 | 每次进战斗前**覆盖写**（不留多份） |
| 用途 | 策略 A 的"战中退出回滚"；策略 B 的失败兜底 |

---

## 8. `run.json`（肉鸽，非 A3 冻结范围）

沿用 1.21.10 的 `RunContext.to_dict()`。v5 只要求：

| 规则 | 说明 |
|---|---|
| 独立文件 | 不与 `meta.json` 合并 |
| 版本 | 自带 `schema` 字段，不与主档联动 |
| 丢弃 | 传承导入时整份丢弃（`legacy_import.dropped` 记 `"run"`） |
| 尺寸 | ≤ 64 KB |

---

## 9. 写入与读取流程

### 9.1 写入（原子）

```
1. 取写锁（同一槽同时只允许 1 个写入者；自动存档与手动存档互斥）
2. data = { schema_version:5, ... , meta, world, legacy_import? }
3. data.integrity = fnv1a32(canonical(meta) + canonical(world))
4. s = canonical_json(data)              # 键排序、tab 缩进
5. 断言 s.size() <= 640 KB                # 否则 E07，拒绝写
6. 写 meta.tmp（覆盖）
7. flush + close
8. 读回 meta.tmp → parse → 必填校验 + integrity 校验；失败 → E09，保留 .tmp，不删旧档
9. 若 meta.json 存在：复制为 meta.bak.json（覆盖）
10. rename meta.tmp → meta.json
11. revision += 1 已包含在 data 里（第 2 步之前自增）
12. 释放锁
```

| 规则 | 说明 |
|---|---|
| 失败即回滚 | 第 8 步失败时**绝不**进入第 10 步，旧档完好 |
| `revision` | 每次成功写入 +1；用于 UI 判断"新档/旧档"与冲突提示 |
| 并发 | 单线程游戏，但仍加内存锁，防自动存档与手动存档重入 |
| 断电 | 依赖 rename 原子性；`meta.tmp` 残留由下次启动清理 |

### 9.2 读取（带回退）

```
1. 尝试 meta.json：存在 → 读取 → JSON 解析
2. 解析失败 / 必填缺失 / integrity 不符 → 尝试 meta.bak.json
3. 仍失败 → 尝试 meta.tmp（仅当 .bak 不存在）
4. 全部失败 → 报 E02/E08，不创建空档，UI 给"删除槽位"选项（需二次确认）
5. schema_version > 5 → E03，拒读
6. schema_version < 5 → §10 迁移链
7. §11 校验（E04~E07）
8. world/gen_version 处理（§6.3）
9. 预建玩家 3×3 chunk（B1 `prewarm`）→ 落位
```

| 规则 | 说明 |
|---|---|
| 回退可见 | 用了 `.bak` 必须给一次提示"存档已从备份恢复" |
| 不静默修复 | 除 §5.2 / §7.2 明确列出的夹紧，其他异常一律报错，不猜 |
| 落位前预热 | `prewarm(pos)` 返回 false 时禁止落位（防掉进未建块） |

---

## 10. 迁移链 v1 → v5

### 10.1 总览

```
旧单档（无槽）─┐
v1 ─ v1→v2 ─ v2 ─ v2→v3 ─ v3 ─ v3→v4 ─ v4 ─ v4→v5（传承导入）─ v5
```

| 跳 | 函数（提案名） | 性质 | 幂等 |
|---|---|---|---|
| 0 | `adopt_legacy_slot()` | 旧单档并入槽 1 | 是（已存在则跳过） |
| 1 | `migrate_v1_v2()` | 补字段 | 是 |
| 2 | `migrate_v2_v3()` | 队伍物种 id→个体；任务字符串→结构 | **否**（见 §10.3） |
| 3 | `migrate_v3_v4()` | 补 `player_hp` | 是 |
| 4 | `migrate_v4_v5()` | 重定坐标 = 传承导入 | 是（版本闸门） |

**幂等定义**：同一份输入跑两次，第二次必须原样返回（靠 `schema_version` 闸门，不靠内容判断）。

### 10.2 v1 → v2

| 项 | 内容 |
|---|---|
| 前置 | `schema_version` 缺失或 =1 |
| 变换 | `meta.battle = {}`（若缺失） |
| 后置 | `schema_version = 2` |
| 失败 | 无（纯补默认值） |

### 10.3 v2 → v3

| 项 | 内容 |
|---|---|
| 前置 | `schema_version = 2` |
| 变换 1 | `party` / `box`：物种 id → 新 `inst_NNNN`，并在 `roster` 建个体（满血、1 级、默认技能） |
| 变换 2 | `quests`：`"quest.x": "s2"` → `"quest.x": {"stage":"s2","counts":{}}` |
| 后置 | `schema_version = 3` |
| 失败 | 物种 id 不存在 → 跳过该个体并计数；全空则保留空队伍（不阻断） |
| 非幂等原因 | 会生成新个体 id；因此**必须靠版本闸门**，禁止重复执行 |

### 10.4 v3 → v4

| 项 | 内容 |
|---|---|
| 前置 | `schema_version = 3` |
| 变换 | `meta.player_hp` 缺失 → 100 |
| 后置 | `schema_version = 4` |

### 10.5 v4 → v5（传承导入，不是迁移）

**核心变化：世界尺度重定，旧坐标无意义。**

| 旧值 | 新值 | 说明 |
|---|---|---|
| `meta.map`（如 `"shanhai"`） | 丢弃，推导 `world.region_id` | 由 `meta.zone` 查 `legacy_zone_map` |
| `meta.zone`（如 `"qingqiu"`） | `world.zone_id` | 同名沿用 |
| `meta.pos`（10240 世界坐标） | **丢弃**，写 `region.entry_spawn` | 唯一会丢的玩法数据 |
| `meta.battle`（v1→v2 补的空 dict） | **丢弃**，记入 `legacy_import.dropped`（Q1：不生成 `battle.json`） | 1.21.10 实际恒为空 |
| `world`（`{day,minute,weather,daycycle}`） | **保留**，重置为第 1 天 08:00 | 时钟与旧地图绑定，重置 |
| `world.deltas` | 新建 `{}` | 无旧值 |
| — | 新增 `unit_px_per_m=32`、`chunk_px=1024`、`origin_version=2`、`spawn_seed` | 自校验 |
| — | 新增顶层 `legacy_import` | 记录来源与丢弃项 |
| `run` | 丢弃 | `legacy_import.dropped += "run"` |

**字段搬运矩阵**（含"读双写一"）：

| 字段 | v4 位置 | v5 位置 | 兼容读取 |
|---|---|---|---|
| `zone` | `meta.zone` | `world.zone_id` | 读 `world.zone_id`，缺失回退 `meta.zone` |
| `pos` | `meta.pos` | `world.pos` | 同上（v5 的 `meta.pos` 若存在则忽略） |
| `map` | `meta.map` | 不存（推导 `region_id`） | 仅迁移时使用 |
| `battle` | `meta.battle` | `battle.json` | 不兼容读取（空则丢） |

**位置落点规则**：

```
region = legacy_zone_map[old_zone].region
pos    = region.entry_spawn          // 由 data/regions/*.json 提供
chunk  = [floor(pos.x/1024), floor(pos.y/1024)]
```

**任务修补**：`quests` 中 `stage.objectives` 含 `reach` 或位置条件的 → 回退到该任务**阶段起点**（`stage` 不变，`counts` 清零该 objective），记入 `legacy_import.remapped_quests`。

**失败行为**：

| 情况 | 行为 |
|---|---|
| `old_zone` 不在 `legacy_zone_map` | 落 `region.nan_shan` + 其 `entry_spawn`，记日志 |
| `roster` 里的物种 id 已删除 | 剔除该个体；`party` 同步剔除；若队伍空 → 给默认个体（避免空队崩） |
| 校验失败 | 中止导入，**不写盘**，UI 报 E09 |

---

## 11. 校验规则（`validate_save`）

| 码 | 级别 | 条件 | 处理 |
|---|---|---|---|
| E01 | error | 三份文件都不存在 | 不创建空档 |
| E02 | error | JSON 语法错误 | 回退 `.bak` |
| E03 | error | `schema_version > 5` | 拒读，不覆盖 |
| E04 | error | 必填字段缺失 / 类型错 | 回退 `.bak` |
| E05 | warn→fix | 数值越界（pos、gauge、hp、lv、`player_hp` 越出 1–100） | 夹紧 + 记日志 |
| E06 | warn→drop | 引用悬空（species/item/quest/encounter） | 丢弃该条 + 记日志 |
| E07 | error | 容量超限（主档 640 KB / deltas 256 KB / 单块 props 512） | 拒绝写；读时截断 props |
| E08 | error | integrity 不匹配且 `.bak` 也坏 | 报损坏 |
| E09 | error | 迁移/导入失败 | 中止，保留原文件 |
| E10 | warn | `content_version` 不匹配 | 允许载入，走 E06 |

**交叉校验（必须实现）**：

| 检查 | 规则 |
|---|---|
| `slot` 与目录 | 不一致 → 以目录为准 |
| `party`/`box` ↔ `roster` | 双向一致；`party` 中每个 id 必须在 `roster` |
| `chunk` ↔ `pos` | §6.1 公式 |
| `pos` ↔ 世界边界 | `0..81920` / `0..64512` |
| `zone_id` ↔ `region_id` | 必须在 `region.zones` 内 |
| `deltas` 键 ↔ 网格 | `cx ∈ 0..79`、`cy ∈ 0..62`，zone 前缀存在 |
| `deltas.events` ↔ events 数据 | 悬空 id 保留（可能是已删内容），不判错 |
| `battle.units` ↔ `roster` | `iid` 必须在 `roster` 或匹配 `w\d`（仅当 `battle.json` 存在；2.0 恒不存在） |

---

## 12. 性能与容量

| 指标 | 目标 | 采集 |
|---|---|---|
| 写 `meta.json`（≤640 KB） | ≤ 60 ms | 计时 |
| 读 + 迁移 + 校验 | ≤ 150 ms | 计时（含 v1 全链） |
| `deltas` 序列化（20k 条） | ≤ 15 ms | 计时 |
| 单槽目录总量 | ≤ 2 MB（主档 ≤ 640 KB） | 文件统计 |
| 8 h 游玩后增量 | `deltas` 增长 ≤ 60 KB | 压测采样 |

---

## 13. 会签清单（最终版 · 决议已冻结）

> 本表为**冻结版**：每条决议已定，不再接受"再讨论选项"。签署 = 确认按本表实现，不含重新设计。
> 标 **[Q]** 的条目由 Q1–Q6 决议直接确定，见 §15。

### 13.1 A 结构级（客户端主签）

| # | 决策点 | 最终决议 | 落地影响 | 签署方 |
|---|---|---|---|---|
| A1 | `map/zone/pos` 从 `meta` 搬到 `world` | **搬**；读侧兼容回退 1 版，写侧只写新位置 | `GameState.to_dict/from_dict`、`save_manager` 槽位摘要 3 处 | 客户端 |
| A2 | 战斗态拆分文件 | **只拆 `prebattle.json`**；`battle.json` 不生成 **[Q1]** | 新增 1 个文件的生命周期（写/覆盖/删） | 客户端 |
| A3 | 未知字段 | **严格丢弃** **[Q2]** | 不做降级回滚；版本只能前进 | 客户端 |
| A4 | `schema_version > 5` | **拒读、不写、不覆盖** **[Q5]** | 需 UI 文案 + "删除槽位"入口；1.21.10 同步加闸门 | 客户端 |
| A5 | `revision` | **顶层全局单调 +1**；不做块级 rev **[Q6]** | 自动/手动存档覆盖提示 | 客户端 |
| A6 | 写盘格式 | **键排序 + tab 缩进**，字节级可复现 | 夹具比对、CRC 稳定 | 客户端 |

### 13.2 B 字段级

| # | 字段 | 最终决议 | 签署方 |
|---|---|---|---|
| B1 | `world.pos` | **float**，ε=0.01，读入夹到世界边界 | 客户端 |
| B2 | `world.minute` | **float** `[0,1440)`，沿用 v4 语义 | 游戏开发 |
| B3 | `world.spawn_seed` | **新增**，int，明雷/事件抖动种子 | 游戏开发 |
| B4 | `world.unit_px_per_m` / `chunk_px` | **写入存档**，不一致即 E05 拒读 | 客户端 |
| B5 | `meta.player_hp` | **神血当前值，1–100，上限 100，写入 clamp** **[Q3]** | 主策划 |
| B6 | `meta.flags` | 值仅限 `bool/int/str`，嵌套 dict 禁止 | 游戏开发 |
| B7 | `deltas.props` | 块内 `uid`，**依赖 `gen_version`**，变则整份丢 | 客户端 |
| B8 | `deltas.events` / `uniques` | **永不淘汰**，超限报 E07 | 客户端 |
| B9 | `battle.atb` | 结构留档；2.0 不生成该文件，字段暂不落地 **[Q1]** | 客户端 |
| B10 | `battle.pending` | 同 B9，结构留档 | 客户端 |

### 13.3 C 规则级

| # | 规则 | 最终决议 | 签署方 |
|---|---|---|---|
| C1 | 跨界写盘 | **不写盘**（与 1.21.10 一致） | 客户端 |
| C2 | `gen_version` 变化 | **整份丢弃 `deltas`**，保留 `meta`，提示一次 | 客户端 + 主策划 |
| C3 | `deltas` 超限 | **只淘汰最久未访问块的 `props`**，删到 80% 阈值 **[Q4]** | 客户端 |
| C4 | `once` 事件 | **必须带 `persist_flag`**（事件 schema 新增必填） | 游戏开发 |
| C5 | v4→v5 位置 | **丢弃**，落 `region.entry_spawn` | 主策划 |
| C6 | 位置型任务 | **回退到阶段起点**，不判失败 | 主策划 |
| C7 | 时钟 | **重置第 1 天 08:00** | 主策划 |
| C8 | `run.json` | **丢弃**，记入 `legacy_import.dropped` | 主策划 |

### 13.4 签收表

| 签署方 | A 结构级 | B 字段级 | C 规则级 | 签字 | 日期 |
|---|---|---|---|---|---|
| 客户端开发 | ☐ | ☐ | ☐ | | |
| 游戏开发 | — | ☐ | ☐ | | |
| 主策划 | — | ☐（B5） | ☐ | | |

**签署即视为**：接受 §14 全部不兼容点，接受 §15 六项决议，按 §12 指标实现，按 §16 夹具验收。

### 13.5 变更控制

| 情况 | 处理 |
|---|---|
| 签署后发现缺陷 | 仅允许**增补字段**（带默认值）或**放宽校验**，不得改语义；同步升 §16 夹具 |
| 必须改语义 | 升 `schema_version` 到 6，重走 §10 迁移链 + 重新会签 |
| 任何人绕过 | CI 校验 `shanhai-save-v5-spec.md` 的 md5 与 `validate_save` 常量表一致，不一致拒绝合并 |

---

## 14. 不兼容点（Breaking，需明确接受）

| # | 变更 | 旧行为 | 新行为 | 影响面 | 缓解 |
|---|---|---|---|---|---|
| B1 | **世界坐标重定** | 10240×10240，pos 有意义 | 81920×64512，pos 无对应 | 所有位置数据 | 传承导入，落 `entry_spawn` |
| B2 | `meta.map/zone/pos` 搬家 | 读 `meta.*` | 读 `world.*`（兼容回退 1 版） | `GameState`、槽位摘要 | 读双写一 |
| B3 | `meta.battle` 丢弃 | 主档内空 dict | 不生成任何战斗文件 **[Q1]** | 战斗临时态 | 空则丢 |
| B4 | `schema_version` 4→5 | 旧客户端会 warning 后继续读 | 新档在旧客户端**会读出错位数据** | 降级玩家 | **Q5 已决**：旧版必须加"版本超前拒绝"闸门（1.21.10 需补丁） |
| B5 | `deltas` 键 `zone:cx:cy` | 无 | 成为存档契约 | 网格一旦调整即需迁移 | 冻结命名；改网格必须升 `gen_version` + 迁移 |
| B6 | `deltas` 新增 | 无 | 有 | 旧档无此段 | 迁移补 `{}` |
| B7 | 文件数 2→3 | `meta` + `run` | + `prebattle`（`battle` 不生成） | 存档目录、备份、云盘 | 缺文件按"无"处理 |
| B8 | 严格丢弃未知字段 | 宽松 | 严格 **[Q2]** | 降级回滚 | 不做回滚；文档写明 |
| B9 | `atb` 参数 | 不入档 | **不入档**（`battle.json` 不生成）**[Q1]** | 战斗常数可自由调 | 未来开 B 时才需 `battle.schema` |
| B10 | 时长/时间为双字段 | 单 `saved_at` | `saved_at` + `saved_at_unix` | UI 排序 | 只解析 unix |

---

## 15. 开放问题（**已全部决议 · 本节冻结**）

> 状态：Q1–Q6 于 2026-12-19 全部裁定，**六项均无遗留**。本节自此仅作决议记录，不再接受变更；
> 若未来必须改，走 §13.5（升 `schema_version` 到 6 + 重走 §10 + 重新会签）。

| # | 原问题 | **决议（最终）** | 落地位置 | 影响 |
|---|---|---|---|---|
| Q1 | 是否开战中存档 | **只存战前快照**：`battle.json` 不生成，战中退出回战前重打 | §0 S3、§2、§7.1、§13 A2/B9/B10 | 战斗态不落盘，省 32 KB 与续战状态机 |
| Q2 | 未知字段保留还是丢弃 | **严格丢弃**，写回不保留 | §3.3、§13 A3 | 版本只能前进，不做降级回滚 |
| Q3 | `player_hp` 语义与上限 | **神血当前值，范围 1–100，上限 100**；写入 `clamp(v,1,100)` | §5.1、§11 E05、§13 B5 | 超界按 E05 修正，不阻断载入 |
| Q4 | `deltas` 淘汰是否可接受 | **接受**：只淘汰最久未访问块的 `props`，删到 80% 阈值；`events`/`uniques` 永不淘汰 | §6.5、§13 C3 | 远古区域采集点重置，开箱记录可能丢 |
| Q5 | 旧客户端是否加拒读闸门 | **加**：`schema_version` 超前即拒读、不写、不覆盖（1.21.10 及更早版本同步补） | §3.3、§13 A4、§14 B4 | 旧版本读 v5 档会明确报错而非错位写入 |
| Q6 | 是否引入块级 `rev` | **不引入**：最小实现，仅顶层全局 `revision` | §0 S9、§4、§6.2、§13 A5 | 单写者模型，无并发检测需求 |

**决议后的净效果**

| 维度 | 变化 |
|---|---|
| 存档文件数 | 3 个（`meta` / `meta.bak` / `prebattle`）+ 可选 `run`；**无 `battle.json`** |
| 版本控制字段 | 仅 1 个全局 `revision`（原计划另加块级 rev，已砍） |
| 可丢数据面 | 仅 `deltas.props`（淘汰或 `gen_version` 变化时） |
| 不可丢数据面 | `meta` 全部进度 + `deltas.events` / `uniques` |

---

## 16. 夹具计划

### 16.1 夹具矩阵（12 例）

| ID | 来源 | 版本 | 特征 | 期望 | 关键断言 |
|---|---|---|---|---|---|
| F01 | 1.21.6 真档（脱敏） | 1（无槽） | 单文件、无 `save_name` | 并入槽 1，升到 v5 | 队伍/图鉴条数不变；`pos` = `entry_spawn` |
| F02 | 1.21.7 真档 | 2 | 队伍为物种 id | 升 v3 生成个体 | `roster` 条数 = 原队伍数；`party` 全为 `inst_` |
| F03 | 1.21.8 真档 | 3 | 任务为字符串 | 升 v4/v5 | `quests` 全为 `{stage,counts}` |
| F04 | 1.21.10 真档 | 4 | 有 `pos`/`zone` | 传承导入 | `legacy_import.src_zone` 正确；`world.deltas = {}` |
| F05 | F04 截断 | 4 | JSON 语法坏 | 回退 `.bak` | 提示一次；数据 = `.bak` |
| F06 | F04 加未知字段 | 4 | `meta.xxx`、`world.yyy` | 丢弃未知字段 | 写回不含 `xxx`/`yyy` |
| F07 | v5 标准档 | 5 | 3 块 deltas | 原样读写 | 字节级一致（键排序） |
| F08 | v5 大 deltas | 5 | 20k 条 / >256 KB | 淘汰到 80% | `events`/`uniques` 一条不少 |
| F09 | v5 `gen_version` 不符 | 5 | `gen_version=2` | 丢 `deltas` | `meta` 全保；提示一次 |
| F10 | v5 战中退出 | 5 | 只有 `prebattle.json` | 回滚战前重打 | 回滚后 `meta` 与快照逐字段一致；若存在 `battle.json` 则**忽略并删除**（Q1） |
| F11 | v5 版本超前 | 6 | `schema_version=6` | 拒读 | 不写盘；原文件字节不变 |
| F12 | 位置型任务档 | 4 | `quest.reach_altar` 进行中 | 回退阶段起点 | `remapped_quests` 含该 id；任务不判失败 |

### 16.2 断言规范

| 类别 | 断言 |
|---|---|
| 不丢进度 | `party`/`box`/`roster`/`dex`/`quests`/`flags`/`items`/`talismans`/`sigil_levels`/`currency`/`player_hp` 的**条目数**与导入前一致（允许 E06 剔除并有日志） |
| 坐标合法 | `chunk == [floor(x/1024), floor(y/1024)]`；`0≤cx≤79`、`0≤cy≤62` |
| 幂等 | 同档迁移两次，第二次输出字节不变 |
| 原子性 | 模拟第 8 步失败，`meta.json` 字节不变 |
| 容量 | 写入前断言 ≤ 640 KB，否则 E07 且不落盘 |
| 损坏 | 截断/翻转 1 字节，必须走 E02/E08 分支，不得静默通过 |

### 16.3 夹具管理

| 项 | 规则 |
|---|---|
| 位置 | `tests/fixtures/saves/<id>/`（只读） |
| 脱敏 | 玩家名替换为 `"测试"`；`saved_at` 固定；`play_time` 固定 |
| 期望 | 每例附 `expected.json`（关键字段摘要 + 错误码） |
| CI | 每次改动 `save_manager` / `game_state` / `world_state` 必须全跑 12 例 |
| 新增 | 任何新字段必须新增 1 例覆盖"缺失时默认值" |

---

## 17. 附录

### A. v5 完整样例

```json
{
  "schema_version": 5,
  "content_version": "2.0.0",
  "gen_version": 3,
  "saved_at": "2026-12-19 10:00",
  "saved_at_unix": 1797700000,
  "revision": 12,
  "locale": "zh_CN",
  "integrity": { "algo": "fnv1a32", "value": 0 },
  "meta": {
    "slot": 1,
    "save_name": "南山",
    "play_time": 3600.0,
    "party": ["inst_0001"],
    "box": [],
    "roster": {
      "inst_0001": {
        "species": "creature.bifang", "level": 12, "exp": 340,
        "hp": 31, "hp_max": 40, "mp": 4, "mp_max": 10,
        "skills": ["skill.ember"], "passives": [], "sigils": [],
        "nickname_key": "", "bond": 3, "locked": false
      }
    },
    "talismans": {}, "sigil_levels": {}, "items": { "item.herb": 3 },
    "currency": 0,
    "dex": { "creature.bifang": { "seen": true, "caught": true, "count": 1 } },
    "quests": { "quest.first_bind": { "stage": "s2", "counts": {} } },
    "flags": { "prologue_done": true },
    "player_hp": 100
  },
  "world": {
    "unit_px_per_m": 32,
    "chunk_px": 1024,
    "origin_version": 2,
    "region_id": "region.nan_shan",
    "zone_id": "qingqiu",
    "chunk": [3, 0],
    "pos": [3200.0, 512.0],
    "day": 1,
    "minute": 480.0,
    "weather": "clear",
    "daycycle": "time.daycycle",
    "spawn_seed": 20260101,
    "deltas": {
      "qingqiu:3:17": { "props": [12, 13], "events": ["event.qingqiu_first_bind"], "uniques": [] }
    }
  },
  "legacy_import": {
    "from": "1.21.10", "src_schema": 4, "src_zone": "qingqiu",
    "at_unix": 1797700000, "dropped": ["pos", "clock", "run"], "remapped_quests": []
  }
}
```

### B. 错误码速查

| 码 | 一句话 | 用户可见文案（中/英） |
|---|---|---|
| E01 | 存档不存在 | 存档不存在 / Save not found |
| E02 | JSON 损坏 | 存档已损坏 / Save file corrupted |
| E03 | 版本超前 | 存档来自更新版本 / Save from a newer version |
| E04 | 字段缺失 | 存档不完整 / Save incomplete |
| E05 | 数值越界 | 存档数据异常，已修正 / Data repaired |
| E06 | 引用失效 | 部分内容已更新，已跳过 / Some content skipped |
| E07 | 容量超限 | 存档过大，保存失败 / Save too large |
| E08 | 校验失败 | 存档校验失败 / Checksum mismatch |
| E09 | 迁移失败 | 进度导入失败 / Import failed |
| E10 | 内容版本不符 | 内容版本不一致 / Content version mismatch |

### C. 字段索引（跨段引用）

| 字段 | 段 | 被谁读 | 备注 |
|---|---|---|---|
| `world.chunk` | world | B1 流式、存档摘要 | 由 `pos` 校验 |
| `world.deltas` | world | WorldState | 唯一增量来源 |
| `world.gen_version`（实际在顶层） | 顶层 | WorldState | 决定 deltas 可用性 |
| `meta.party` | meta | 队伍 UI、战斗 | 引用 `roster` |
| `meta.quests` | meta | 任务系统 | 引用 `data/quests` |
| `battle.units[].iid` | battle（留档） | 战斗 | 2.0 不生成；启用时引用 `roster` 或 `w\d` |
| `legacy_import` | 顶层 | UI | 仅导入档有 |
