# 存档 Schema v5 客户端会签单

| 项 | 值 |
|---|---|
| 规范 | [shanhai-save-v5-spec.md](shanhai-save-v5-spec.md)（v5-FINAL，2026-12-19 冻结） |
| 规范 md5 | `d5a3c46544bd1b60ace3df70603f9d5a`（与 `SaveValidate.SPEC_MD5` 一致） |
| 仓库/分支 | TRAE `2.0`，基线 `a7f1dc5` |
| 会签角色 | 客户端开发 |
| 结论 | **有条件签署**：A 结构级全部接受；B/C 中客户端职责项接受；跨角色项不代签。冲突见 §3，均给出实现口径，未默认同意。 |

---

## 1. 会签条目数核对

用户指令要求“按 §13 的 21 条逐项确认”，但规范 §13 实际是 **24 条**：

| 分组 | 条目 | 数量 |
|---|---|---|
| §13.1 A 结构级 | A1–A6 | 6 |
| §13.2 B 字段级 | B1–B10 | 10 |
| §13.3 C 规则级 | C1–C8 | 8 |
| 合计 | | **24** |

**冲突 X01**：21 与 24 不一致。本单按规范正文实际 24 条逐项确认；若“21 条”另有所指（例如排除 B9/B10 留档项与某一条跨角色项），请给出权威编号，否则以本单 24 条为准。

---

## 2. 逐项确认

### 2.1 A 结构级（客户端主签）

| # | 决策点 | 结论 | 客户端落地口径 |
|---|---|---|---|
| A1 | `map/zone/pos` 从 `meta` 搬到 `world` | **同意** | 写侧只写 `world.*`；读侧仅迁移时读 `meta.*` 回退；`meta` 写回不含这三个字段 |
| A2 | 战斗态拆分文件 | **同意** | 只实现 `prebattle.json` 写/覆盖/删；`battle.json` 永不生成，读到即删除 |
| A3 | 未知字段严格丢弃 | **同意** | 顶层、`meta`、`roster`、`world`、`deltas` 块、`legacy_import` 全部白名单重建，写回不保留 |
| A4 | `schema_version > 5` 拒读 | **同意（2.0 侧）** | 2.0 实现 E03 拒读、不写、不覆盖；**1.21.x 补丁不在 2.0 分支完成**，见 X09 |
| A5 | 单一全局 `revision` | **同意** | 每次成功写入 +1，无块级 rev；写入前自增，回读校验 |
| A6 | 键排序 + tab 缩进 | **同意** | `JSON.stringify(data, "\t", true)`，读回按规范化字节比对 |

### 2.2 B 字段级

| # | 字段 | 结论 | 说明 |
|---|---|---|---|
| B1 | `world.pos` float，ε=0.01 | **同意** | `[x,y]` 数组，读入夹到 `0..81920 / 0..64512` |
| B2 | `world.minute` float `[0,1440)` | **接受，游戏开发签署** | 客户端只负责存取与取模夹紧，不定义时钟推进 |
| B3 | `world.spawn_seed` 新增 int | **接受，游戏开发签署** | 客户端持久化字段，不定义明雷抖动算法 |
| B4 | `unit_px_per_m/chunk_px` 自校验 | **同意** | 与运行时 32/1024 不一致 → E05 拒读（见 X03） |
| B5 | `player_hp` 1–100，写入 clamp | **接受，主策划签署** | 客户端实现 `clamp(v,1,100)`，越界按 E05 修正不报错 |
| B6 | `flags` 仅 bool/int/str | **接受，游戏开发签署** | 嵌套 dict/数组/float 丢弃并记 E05 |
| B7 | `deltas.props` 依赖 `gen_version` | **同意** | `gen_version` 变更整份丢 `deltas` |
| B8 | `deltas.events/uniques` 永不淘汰 | **同意** | 超限 E07 阻断写盘，不淘汰这两类 |
| B9 | `battle.atb` 结构留档 | **同意（不实现）** | Q1 已决，2.0 不生成 `battle.json` |
| B10 | `battle.pending` 结构留档 | **同意（不实现）** | 同上 |

### 2.3 C 规则级

| # | 规则 | 结论 | 说明 |
|---|---|---|---|
| C1 | 跨界不写盘 | **同意** | 存档只由显式 `save_meta`/篝火/剧情节点触发，移动不落盘 |
| C2 | `gen_version` 变化整份丢 `deltas` | **同意** | 保留 `meta`，`legacy_import.deltas_reset=true`，暴露一次性 notice 给 UI |
| C3 | `deltas` 超限只淘汰最久未访问块的 `props` | **同意** | 淘汰到 80% 阈值；`events/uniques` 不动；被淘汰块若无其他内容则整块删除 |
| C4 | `once` 事件必须带 `persist_flag` | **接受，游戏开发签署** | 2.0 分支无事件 schema 文件，客户端无法落地该必填项，见 X08 |
| C5 | v4→v5 位置丢弃，落 `entry_spawn` | **接受，主策划签署** | 客户端按 `regions.json` 落点 |
| C6 | 位置型任务回退阶段起点 | **接受，主策划签署** | 2.0 无任务数据，客户端按 reach/position 关键字做保守回退，见 X18 |
| C7 | 时钟重置第 1 天 08:00 | **接受，主策划签署** | 2.0 无 WorldClock 运行时，只写 `world.day=1, minute=480` |
| C8 | `run.json` 丢弃并记录 | **接受，主策划签署** | 导入时若有 `run.json`，删除并记 `legacy_import.dropped += "run"` |

### 2.4 签收栏

| 签署方 | A 结构级 | B 字段级 | C 规则级 | 签字 | 日期 |
|---|---|---|---|---|---|
| 客户端开发 | ✅ A1–A6 | ✅ B1/B4/B7/B8；接受其余待签项 | ✅ C1–C3；接受 C5/C8 | 客户端开发 | 2026-12-19 |
| 游戏开发 | — | 待签 B2/B3/B6 | 待签 C4 | | |
| 主策划 | — | 待签 B5 | 待签 C6/C7 | | |

> 客户端“接受”不等于代签：B2/B3/B6/C4 的语义真源在游戏开发，B5/C6/C7 在策划；客户端只保证按本单口径存取与兼容。

---

## 3. 冲突与待决项（不默认同意）

| # | 规范位置 | 冲突 | 证据 | 本实现口径 |
|---|---|---|---|---|
| X01 | §13 | 用户说 21 条，正文 24 条 | §13.1 6 + §13.2 10 + §13.3 8 | 按 24 条确认；请求权威编号 |
| X02 | §16.1 F07 | “原样读写字节级一致”与 §9.1“每次成功写入 revision+1”、写入刷新 `saved_at*` 冲突 | §4/§9.1 与 F07 | 写入照常 +1 并刷新时间；F07 只断言 `meta`+`world` 规范化字节与键序一致，顶层易变字段除外 |
| X03 | §6.1 / §11 | `unit_px_per_m/chunk_px` 不一致写“拒读（E05）”，但 §11 定义 E05 为 warn→fix | §6.1、B4、§11 | 坐标系常量不一致按**拒读 E05**；数值越界仍按 warn→fix |
| X04 | §3.4 / §6.2 | 全部键字典序 vs `deltas` 块键按 `(cx,cy)` 排序 | §3.4、§6.2 | 落盘统一字典序（字节可复现优先）；`(cx,cy)` 只用于内存遍历 |
| X05 | §5.2 | “roster 继承 v3 不改”，但真实 v3/v4 roster 是 `skills` 字典 + `affinity/evolved`，无 `hp/mp`；v5 样例是 `skills` 数组 + `passives + hp/hp_max/mp/mp_max` | 1.21.10 `game_state.gd` 与 §17.A | v4→v5 归一：`skills` 字典取键为数组（技能等级丢失）、`affinity`→`bond`、`evolved` 丢弃、缺失 `hp/mp` 用 1/1/0/0 占位；**战斗前需游戏开发按物种数据重算 hp/mp**，否则旧档灵兽只有 1 HP |
| X06 | §16.1 F01–F03 | 号称“1.21.6/7/8 真档 v1/v2/v3”，但仓库 1.21.6–1.21.10 全部写 `schema_version=4` | `3652ae5/a267f8e/8d22648/d77fcbb/d875d72` 的 `SCHEMA_VERSION := 4` | 夹具改用真实历史结构：v1=`b079544`、v2=`3290da3`、v3=`1f7d229`、v4=`d875d72`，并在 `expected.json` 标注真实来源 |
| X07 | §16.1 | 无任何玩家真档文件随仓库提供，“真档脱敏”无法字面满足 | 仓库无 `*.save`/玩家档 | 夹具按各版本真实序列化代码重建并脱敏（名称“测试”、固定时间）；如需字面真档，请提供原始文件 |
| X08 | §11 E06 / C4 | 2.0 分支无 `DataRegistry`、物种/道具/任务/事件 schema，悬空引用与 `persist_flag` 无法校验 | 2.0 仅 B1 世界流式 | 校验器保留 `content_provider` 注入口；无注册表时只做结构/区域/网格校验并记 `content_registry_unavailable`，不冒充通过 |
| X09 | §13 A4 / §14 B4 | 要求 1.21.10 同步加版本超前闸门，但本任务限定 2.0 分支且不得破坏 1.x | 用户指令 4、分支 `2.0` | 2.0 侧实现闸门；1.x 补丁单列，不在本分支改 |
| X10 | §10.5 | `legacy_zone_map` 未定义来源与内容 | 规范仅给名字 | 以 `data/world/regions.json` 的 `zone → region` 为唯一真源（当前 5 区） |
| X11 | §10.5 / §5.4 | 正文要求 `meta.battle` 记入 `dropped`、`meta.map` 被丢弃，样例 `dropped` 只列 `pos/clock/run` | §10.5 表 vs §5.4 样例 | 按实际存在记录：`pos/clock` 恒记；存在 `map` 记 `map`；存在 `battle` 记 `battle`；有 `run.json` 记 `run`，不虚构 |
| X12 | §7.3 | `prebattle.json` 是否带 `integrity` 未写明；“与主档同构”与样例头不一致 | §3.5、§7.3 | 按样例：仅 `schema_version/captured_unix/meta/world`；复用同一套 meta/world 校验，不含 integrity |
| X13 | §9.2 | 同时存在 `meta.json` 与 `prebattle.json` 时优先级未定义 | §9.2、§6.6 | 比较 `prebattle.captured_unix` 与主档 `saved_at_unix`：快照较新才回滚；主档较新则删除过期快照并走主档 |
| X14 | §11 | “`party/box ↔ roster` 双向一致”含义不明：roster 未被引用是否算悬空 | §5.1、§11 | 按 `party/box ⊆ roster` 校验并剔悬空；roster 中暂未上阵个体保留，不静默塞进 box |
| X15 | §7.1/§16 F10 | 回滚后是否删除 `prebattle.json` 未写 | §7.1、F10 | 成功回滚后删除，避免每次启动重复回滚 |
| X16 | §5.4/§6.3 | `legacy_import.deltas_reset` 被要求写入，但 §5.4 字段表没有该字段 | §5.4、§6.3 | 作为 `legacy_import` 的受控扩展字段保留；严格白名单需同步规范 |
| X17 | §4/`data/version.json` | 样例 `content_version="2.0.0"`，仓库运行值 `"2.0.0-b1"` | `data/version.json` | 写入运行期 `data/version.json` 的值；常量回退 `"2.0.0"` |
| X18 | §10.5 C6 | 位置型任务判定依赖 `stage.objectives`，2.0 无任务数据 | 2.0 仅 B1 | 保守启发式：quest id 或 counts 键含 `reach/arrive/location/pos` 即清零该计数并记 `remapped_quests`；任务不判失败 |
| X19 | §13 C7 | 2.0 无 WorldClock 运行时 | 2.0 autoload 仅 WorldData/WorldState/PerfProbe | 只保证存档 `world.day/minute` 写为 1/480；运行期时钟接入待世界层 |
| X20 | §16.1 F08 | “20k 条 / >256KB”与 §6.4 的全局 props 上限 20,000 组合，读取时已在上限 | §6.4、F08 | 夹具用 20,000 条 uid 且 tab 缩进后 >256KB；写入前按 C3 淘汰到 80% |
| X21 | §13.5 | CI 要校验规范 md5，但规范不在仓库内 | §13.5 | 将冻结规范原样纳入 `docs/save-v5/`，`SaveValidate.SPEC_MD5` 与 CI 测试双重校验 |

---

## 4. 客户端交付边界

- 只改存档、世界状态序列化、测试与 CI；**不改战斗、UI、剧情、B1 流式核心**。
- 不改 `origin/1.x` 分支；1.21.10 版本闸门补丁另立任务（X09）。
- `battle.json` 永不生成；`prebattle.json` 只做战前快照与回滚。
- 所有未知字段严格丢弃；`schema_version > 5` 拒读且不写盘。
- 迁移链 v1→v5 按 §10 实现；v4→v5 为传承导入，位置落 `region.entry_spawn`。

---

## 5. 会签后实现与自检（2026-12-19）

| 项 | 结果 |
|---|---|
| 规范 md5 | `d5a3c46544bd1b60ace3df70603f9d5a`，与 `SaveValidate.SPEC_MD5` 一致 |
| §16 夹具 | F01–F12 全部通过 |
| 断言总数 | 145 PASS / 0 FAIL（含跨切面：md5、原子写失败、640KB/256KB 容量、损坏回退、迁移幂等、revision、版本闸门、E05 夹紧、tmp 恢复、过期 prebattle） |
| B1 回归 | 51 PASS / 0 FAIL |
| 报告 | `reports/save_v5/save_tests.json` |
| 世界落位 | 通过 `SaveManager.apply_to_world(WorldRoot)` 接入（内部 `prewarm` 后校验 `is_warm`）；B1 场景与流式核心未改 |
| 说明 | 存档为 headless 子系统，未改 UI；按要求不提供界面截图，自检以 JSON 报告与夹具为准 |

