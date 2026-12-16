#!/usr/bin/env python3
"""数据校验器：校验 data/ 下的 JSON schema、交叉引用与 i18n 覆盖。

用法：
    python3 tools/validate_data.py            # 校验，出错返回码 1
    python3 tools/validate_data.py --quiet    # 只输出错误与汇总

只依赖标准库，方便进 CI 和本地 Git hook。
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
from pathlib import Path

DATA_ROOT = Path(__file__).resolve().parent.parent / "data"

KINDS = {
    "creature": "creatures",
    "skill": "skills",
    "element": "elements",
    "status": "statuses",
    "talisman": "talismans",
    "pattern": "patterns",
    "level": "levels",
    "quest": "quests",
    "map": "maps",
    "encounter": "encounters",
    "ai_profile": "ai_profiles",
}

## id 前缀约定：人类可读优先，不强制等同种类名。
ID_PREFIXES = {
    "creature": "creature.",
    "skill": "skill.",
    "element": "element.",
    "status": "status.",
    "talisman": "talisman.",
    "pattern": "pattern.",
    "level": "level.",
    "quest": "quest.",
    "map": "map.",
    "encounter": "enc.",
    "ai_profile": "ai.",
}

PHASES = {"dawn", "day", "dusk", "night"}
WEATHERS = {"clear", "rain", "fog", "storm", "snow"}
STAT_KEYS = {"hp", "atk", "def", "spd", "spirit"}
SKILL_CATEGORIES = {"physical", "special", "status"}
SKILL_TARGETS = {"single", "self", "all_enemies", "all_allies"}
OBJECTIVE_TYPES = {"capture", "talk", "reach"}

errors: list[str] = []
warnings: list[str] = []


def error(message: str) -> None:
    errors.append(message)


def warn(message: str) -> None:
    warnings.append(message)


def need(obj: dict, key: str, expected: type | tuple[type, ...], ctx: str):
    """取必填字段并检查类型，返回取到的值（缺失时返回 None）。"""
    if key not in obj:
        error(f"{ctx}: 缺少字段 {key}")
        return None
    value = obj[key]
    if not isinstance(value, expected) or isinstance(value, bool) and expected is not bool:
        error(f"{ctx}: 字段 {key} 类型应为 {expected}，实际为 {type(value).__name__}")
        return None
    return value


def opt(obj: dict, key: str, expected: type, default):
    value = obj.get(key, default)
    return value if isinstance(value, expected) else default


def load_collection(kind: str) -> dict[str, dict]:
    folder = DATA_ROOT / KINDS[kind]
    table: dict[str, dict] = {}
    if not folder.is_dir():
        error(f"缺少目录 data/{KINDS[kind]}")
        return table
    for path in sorted(folder.rglob("*.json")):
        try:
            with path.open(encoding="utf-8") as handle:
                payload = json.load(handle)
        except json.JSONDecodeError as exc:
            error(f"{path.relative_to(DATA_ROOT.parent)}: JSON 语法错误 -> {exc}")
            continue
        if not isinstance(payload, dict):
            error(f"{path.relative_to(DATA_ROOT.parent)}: 顶层必须是对象")
            continue
        entry_id = payload.get("id")
        if not isinstance(entry_id, str) or not entry_id:
            error(f"{path.relative_to(DATA_ROOT.parent)}: 缺少字符串 id")
            continue
        if not entry_id.startswith(ID_PREFIXES[kind]):
            error(f"{entry_id}: id 前缀应为 {ID_PREFIXES[kind]}")
        if entry_id in table:
            error(f"{entry_id}: id 重复（{path.name}）")
            continue
        payload["_source"] = str(path.relative_to(DATA_ROOT.parent))
        table[entry_id] = payload
    return table


def check_elements(table: dict[str, dict], elements: dict[str, dict]) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        for field in ("strong", "weak"):
            mapping = need(entry, field, dict, ctx)
            if not mapping:
                continue
            for target, mult in mapping.items():
                if f"element.{target}" not in elements:
                    error(f"{ctx}.{field}: 引用了不存在的属性 {target}")
                if not isinstance(mult, (int, float)):
                    error(f"{ctx}.{field}.{target}: 倍率必须是数字")
        need(entry, "color", str, ctx)


def check_creatures(table, elements, skills, talismans, ai_profiles) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        element_list = need(entry, "elements", list, ctx) or []
        for element in element_list:
            if f"element.{element}" not in elements:
                error(f"{ctx}.elements: 不存在的属性 {element}")
        rarity = need(entry, "rarity", int, ctx)
        if rarity is not None and not 1 <= rarity <= 5:
            error(f"{ctx}.rarity: 应在 1..5")
        for field in ("stats", "growth"):
            values = need(entry, field, dict, ctx)
            if not values:
                continue
            missing = STAT_KEYS - set(values)
            if missing:
                error(f"{ctx}.{field}: 缺少 {sorted(missing)}")
            for stat, value in values.items():
                if stat in STAT_KEYS and not isinstance(value, (int, float)):
                    error(f"{ctx}.{field}.{stat}: 必须是数字")
        for slot in opt(entry, "skill_pool", list, []):
            if not isinstance(slot, dict):
                error(f"{ctx}.skill_pool: 每项必须是对象")
                continue
            skill_id = slot.get("id", "")
            if skill_id not in skills:
                error(f"{ctx}.skill_pool: 不存在的技能 {skill_id}")
            if not isinstance(slot.get("lv"), int) or slot.get("lv", 0) < 1:
                error(f"{ctx}.skill_pool: lv 必须 >= 1")
        passive = entry.get("passive")
        if passive is not None:
            if not isinstance(passive, dict):
                error(f"{ctx}.passive: 必须是对象")
            else:
                need(passive, "id", str, f"{ctx}.passive")
                need(passive, "name_key", str, f"{ctx}.passive")
                for modifier in opt(passive, "modifiers", list, []):
                    if not isinstance(modifier, dict):
                        error(f"{ctx}.passive.modifiers: 每项必须是对象")
                        continue
                    if modifier.get("stat") not in STAT_KEYS:
                        error(f"{ctx}.passive.modifiers: 未知属性 {modifier.get('stat')}")
                    if modifier.get("mode") not in {"flat", "percent"}:
                        error(f"{ctx}.passive.modifiers: mode 应为 flat / percent")
                    if not isinstance(modifier.get("value"), (int, float)):
                        error(f"{ctx}.passive.modifiers: value 必须是数字")
        capture = need(entry, "capture", dict, ctx)
        if capture:
            base = need(capture, "base", int, f"{ctx}.capture")
            if base is not None and not 0 <= base <= 255:
                error(f"{ctx}.capture.base: 应在 0..255")
            for talisman_id in capture.get("prefer_talisman", []):
                if talisman_id not in talismans:
                    error(f"{ctx}.capture.prefer_talisman: 不存在的符 {talisman_id}")
            for weather in capture.get("prefer_weather", []):
                if weather not in WEATHERS:
                    error(f"{ctx}.capture.prefer_weather: 未知天气 {weather}")
        for step in opt(entry, "evolution", list, []):
            if not isinstance(step, dict):
                error(f"{ctx}.evolution: 每项必须是对象")
                continue
            if step.get("to") not in table:
                error(f"{ctx}.evolution: 不存在的进化目标 {step.get('to')}")
            if not isinstance(step.get("lv"), int):
                error(f"{ctx}.evolution: lv 必须是整数")
        if entry.get("ai_profile") not in ai_profiles:
            error(f"{ctx}.ai_profile: 不存在的 AI 配置 {entry.get('ai_profile')}")


def check_skills(table, elements, statuses) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        if f"element.{entry.get('element')}" not in elements:
            error(f"{ctx}.element: 不存在的属性 {entry.get('element')}")
        if entry.get("category") not in SKILL_CATEGORIES:
            error(f"{ctx}.category: 应为 {sorted(SKILL_CATEGORIES)}")
        power = need(entry, "power", int, ctx)
        if power is not None and power < 0:
            error(f"{ctx}.power: 不能为负")
        accuracy = need(entry, "accuracy", int, ctx)
        if accuracy is not None and not 0 <= accuracy <= 100:
            error(f"{ctx}.accuracy: 应在 0..100")
        cost = need(entry, "cost", dict, ctx)
        if cost and not isinstance(cost.get("spirit"), int):
            error(f"{ctx}.cost.spirit: 必须是整数")
        need(entry, "priority", int, ctx)
        if entry.get("target") not in SKILL_TARGETS:
            error(f"{ctx}.target: 应为 {sorted(SKILL_TARGETS)}")
        for effect in opt(entry, "effects", list, []):
            if not isinstance(effect, dict):
                error(f"{ctx}.effects: 每项必须是对象")
                continue
            if effect.get("type") == "status" and effect.get("id") not in statuses:
                error(f"{ctx}.effects: 不存在的状态 {effect.get('id')}")


def check_statuses(table, elements) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        stack_max = need(entry, "stack_max", int, ctx)
        if stack_max is not None and stack_max < 1:
            error(f"{ctx}.stack_max: 必须 >= 1")
        if entry.get("tick") not in {"turn_start", "turn_end", "none"}:
            error(f"{ctx}.tick: 应为 turn_start / turn_end / none")
        for modifier in opt(entry, "modifiers", list, []):
            if not isinstance(modifier, dict):
                error(f"{ctx}.modifiers: 每项必须是对象")
                continue
            if modifier.get("stat") not in STAT_KEYS:
                error(f"{ctx}.modifiers: 未知属性 {modifier.get('stat')}")
            if modifier.get("mode") not in {"flat", "percent"}:
                error(f"{ctx}.modifiers: mode 应为 flat / percent")
            if not isinstance(modifier.get("value"), (int, float)):
                error(f"{ctx}.modifiers: value 必须是数字")
        if f"element.{entry.get('element')}" not in elements:
            error(f"{ctx}.element: 不存在的属性 {entry.get('element')}")


def check_talismans(table, patterns, elements) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        grade = need(entry, "grade", int, ctx)
        if grade is not None and not 1 <= grade <= 4:
            error(f"{ctx}.grade: 应在 1..4")
        if entry.get("pattern") not in patterns:
            error(f"{ctx}.pattern: 不存在的笔画模板 {entry.get('pattern')}")
        mult = need(entry, "capture_mult", (int, float), ctx)
        if mult is not None and mult <= 0:
            error(f"{ctx}.capture_mult: 必须大于 0")
        for element, bonus in opt(entry, "element_bonus", dict, {}).items():
            if f"element.{element}" not in elements:
                error(f"{ctx}.element_bonus: 不存在的属性 {element}")
            if not isinstance(bonus, (int, float)):
                error(f"{ctx}.element_bonus.{element}: 必须是数字")
        need(entry, "consume", bool, ctx)
        scoring = need(entry, "scoring", dict, ctx)
        if scoring:
            shape = scoring.get("shape")
            order = scoring.get("stroke_order")
            if not isinstance(shape, (int, float)) or not isinstance(order, (int, float)):
                error(f"{ctx}.scoring: shape / stroke_order 必须是数字")
            elif abs(shape + order - 1.0) > 0.01:
                error(f"{ctx}.scoring: shape + stroke_order 应等于 1.0")
        need(entry, "allow_simple_mode", bool, ctx)


def check_patterns(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        tolerance = need(entry, "tolerance", (int, float), ctx)
        if tolerance is not None and not 0 < tolerance < 1:
            error(f"{ctx}.tolerance: 应在 (0, 1)")
        time_limit = need(entry, "time_limit", (int, float), ctx)
        if time_limit is not None and time_limit <= 0:
            error(f"{ctx}.time_limit: 必须大于 0")
        resample = need(entry, "resample_points", int, ctx)
        if resample is not None and resample < 8:
            error(f"{ctx}.resample_points: 至少 8")
        strokes = need(entry, "strokes", list, ctx) or []
        if not strokes:
            error(f"{ctx}.strokes: 至少一笔")
        seen_orders: set[int] = set()
        for stroke in strokes:
            if not isinstance(stroke, dict):
                error(f"{ctx}.strokes: 每笔必须是对象")
                continue
            order = stroke.get("order")
            if not isinstance(order, int) or order < 1:
                error(f"{ctx}.strokes: order 必须是 >=1 的整数")
            elif order in seen_orders:
                error(f"{ctx}.strokes: order {order} 重复")
            else:
                seen_orders.add(order)
            if not isinstance(stroke.get("weight", 1.0), (int, float)):
                error(f"{ctx}.strokes: weight 必须是数字")
            points = stroke.get("points", [])
            if not isinstance(points, list) or len(points) < 2:
                error(f"{ctx}.strokes: 每笔至少 2 个点")
                continue
            for point in points:
                if (
                    not isinstance(point, list)
                    or len(point) != 2
                    or not all(isinstance(value, (int, float)) for value in point)
                    or not all(0.0 <= value <= 1.0 for value in point)
                ):
                    error(f"{ctx}.strokes: 点必须是 [x, y] 且取值 0..1")


def check_levels(table, maps, encounters, creatures, talismans) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        floor = need(entry, "floor", int, ctx)
        if floor is not None and floor < 1:
            error(f"{ctx}.floor: 必须 >= 1")
        if entry.get("map") not in maps:
            error(f"{ctx}.map: 不存在的地图 {entry.get('map')}")
        if entry.get("encounter") not in encounters:
            error(f"{ctx}.encounter: 不存在的遇敌表 {entry.get('encounter')}")
        for wave in opt(entry, "waves", list, []):
            if not isinstance(wave, dict):
                error(f"{ctx}.waves: 每项必须是对象")
                continue
            if wave.get("creature") not in creatures:
                error(f"{ctx}.waves: 不存在的生物 {wave.get('creature')}")
            if not isinstance(wave.get("level"), int) or wave.get("level", 0) < 1:
                error(f"{ctx}.waves: level 必须是 >=1 的整数")
            if not isinstance(wave.get("count"), int) or wave.get("count", 0) < 1:
                error(f"{ctx}.waves: count 必须是 >=1 的整数")
        boss = entry.get("boss", "")
        if boss and boss not in creatures:
            error(f"{ctx}.boss: 不存在的生物 {boss}")
        for reward in opt(entry, "reward_pool", list, []):
            if not isinstance(reward, dict):
                error(f"{ctx}.reward_pool: 每项必须是对象")
                continue
            if reward.get("type") == "talisman" and reward.get("id") not in talismans:
                error(f"{ctx}.reward_pool: 不存在的符 {reward.get('id')}")
            if not isinstance(reward.get("weight"), (int, float)):
                error(f"{ctx}.reward_pool: weight 必须是数字")
        for target in opt(entry, "next", list, []):
            if target not in table:
                error(f"{ctx}.next: 不存在的下一层 {target}")
        for weather in opt(entry, "weather_pool", dict, {}):
            if weather not in WEATHERS:
                error(f"{ctx}.weather_pool: 未知天气 {weather}")
        time_range = opt(entry, "time_range", list, [])
        if time_range:
            if len(time_range) != 2 or not all(isinstance(v, int) for v in time_range):
                error(f"{ctx}.time_range: 应为 [开始分钟, 结束分钟]")
            elif not 0 <= time_range[0] < time_range[1] <= 1440:
                error(f"{ctx}.time_range: 应在 0..1440 且开始 < 结束")


def check_quests(table, creatures, talismans, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        need(entry, "giver", str, ctx)
        for prereq in opt(entry, "prereq", list, []):
            if prereq not in table:
                error(f"{ctx}.prereq: 不存在的前置任务 {prereq}")
        stages = need(entry, "stages", list, ctx) or []
        if not stages:
            error(f"{ctx}.stages: 至少一个阶段")
        stage_ids = {stage.get("id") for stage in stages if isinstance(stage, dict)}
        for stage in stages:
            if not isinstance(stage, dict):
                error(f"{ctx}.stages: 每项必须是对象")
                continue
            stage_id = stage.get("id")
            if not isinstance(stage_id, str) or not stage_id:
                error(f"{ctx}.stages: 缺少 id")
                continue
            objective = need(stage, "objective", dict, f"{ctx}.{stage_id}")
            if objective:
                obj_type = objective.get("type")
                if obj_type not in OBJECTIVE_TYPES:
                    error(f"{ctx}.{stage_id}.objective: 应为 {sorted(OBJECTIVE_TYPES)}")
                if obj_type == "capture" and objective.get("creature") not in creatures:
                    error(f"{ctx}.{stage_id}.objective: 不存在的生物 {objective.get('creature')}")
                if not isinstance(objective.get("count", 1), int):
                    error(f"{ctx}.{stage_id}.objective: count 必须是整数")
            dialogue_key = stage.get("dialogue_key", "")
            if dialogue_key and dialogue_key not in i18n_keys:
                error(f"{ctx}.{stage_id}.dialogue_key: i18n 中不存在 {dialogue_key}")
            next_stage = stage.get("next", "")
            if next_stage and next_stage not in stage_ids:
                error(f"{ctx}.{stage_id}.next: 不存在的阶段 {next_stage}")
        for reward in opt(entry, "rewards", list, []):
            if not isinstance(reward, dict):
                error(f"{ctx}.rewards: 每项必须是对象")
                continue
            if reward.get("type") == "talisman" and reward.get("id") not in talismans:
                error(f"{ctx}.rewards: 不存在的符 {reward.get('id')}")
            if not isinstance(reward.get("n", 1), int):
                error(f"{ctx}.rewards: n 必须是整数")


def check_maps(table, encounters, quests, i18n_keys, repo_root: Path) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        chunk_size = need(entry, "chunk_size", int, ctx)
        if chunk_size is not None and chunk_size <= 0:
            error(f"{ctx}.chunk_size: 必须大于 0")
        bounds = need(entry, "bounds", list, ctx)
        if bounds and (len(bounds) != 4 or not all(isinstance(v, int) for v in bounds)):
            error(f"{ctx}.bounds: 应为 [x, y, w, h]")
        for chunk in opt(entry, "chunks", list, []):
            if not isinstance(chunk, str) or not chunk.startswith("res://"):
                error(f"{ctx}.chunks: 场景路径必须以 res:// 开头")
                continue
            if not (repo_root / chunk.replace("res://", "")).exists():
                warn(f"{ctx}.chunks: 场景尚未创建 {chunk}")
        if entry.get("encounter_table") not in encounters:
            error(f"{ctx}.encounter_table: 不存在的遇敌表 {entry.get('encounter_table')}")
        weather_table = need(entry, "weather_table", dict, ctx)
        if weather_table:
            for weather, weight in weather_table.items():
                if weather not in WEATHERS:
                    error(f"{ctx}.weather_table: 未知天气 {weather}")
                if not isinstance(weight, (int, float)) or weight < 0:
                    error(f"{ctx}.weather_table.{weather}: 权重必须是非负数字")
        day_length = need(entry, "day_length_sec", (int, float), ctx)
        if day_length is not None and day_length <= 0:
            error(f"{ctx}.day_length_sec: 必须大于 0")
        need(entry, "music", str, ctx)
        for quest_id in opt(entry, "quest_hooks", list, []):
            if quest_id not in quests:
                error(f"{ctx}.quest_hooks: 不存在的任务 {quest_id}")


def check_encounters(table, creatures) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        zones = need(entry, "zones", list, ctx) or []
        if not zones:
            error(f"{ctx}.zones: 至少一个区域")
        zone_ids: set[str] = set()
        for zone in zones:
            if not isinstance(zone, dict):
                error(f"{ctx}.zones: 每项必须是对象")
                continue
            zone_id = zone.get("id")
            if zone_id in zone_ids:
                error(f"{ctx}.zones: 区域 id 重复 {zone_id}")
            zone_ids.add(zone_id)
            for slot in opt(zone, "creatures", list, []):
                if not isinstance(slot, dict):
                    error(f"{ctx}.{zone_id}.creatures: 每项必须是对象")
                    continue
                if slot.get("id") not in creatures:
                    error(f"{ctx}.{zone_id}.creatures: 不存在的生物 {slot.get('id')}")
                if not isinstance(slot.get("w"), (int, float)) or slot.get("w", 0) <= 0:
                    error(f"{ctx}.{zone_id}.creatures: 权重必须大于 0")
            level_range = zone.get("level", [])
            if (
                len(level_range) != 2
                or not all(isinstance(v, int) for v in level_range)
                or level_range[0] > level_range[1]
            ):
                error(f"{ctx}.{zone_id}.level: 应为 [最小等级, 最大等级]")
            team_range = zone.get("team", [1, 1])
            if (
                len(team_range) != 2
                or not all(isinstance(v, int) for v in team_range)
                or not 1 <= team_range[0] <= team_range[1] <= 3
            ):
                error(f"{ctx}.{zone_id}.team: 应为 [最小只数, 最大只数]，取值 1..3")
            tier = zone.get("tier", "normal")
            if tier not in {"normal", "elite", "boss"}:
                error(f"{ctx}.{zone_id}.tier: 应为 normal / elite / boss")
            for phase in opt(zone, "time", list, []):
                if phase not in PHASES:
                    error(f"{ctx}.{zone_id}.time: 未知时段 {phase}")
            for weather in opt(zone, "weather", list, []):
                if weather not in WEATHERS:
                    error(f"{ctx}.{zone_id}.weather: 未知天气 {weather}")


def check_ai_profiles(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        if entry.get("knowledge") not in {"full", "partial", "none"}:
            error(f"{ctx}.knowledge: 应为 full / partial / none")
        noise = need(entry, "noise", (int, float), ctx)
        if noise is not None and not 0 <= noise <= 1:
            error(f"{ctx}.noise: 应在 0..1")
        weights = need(entry, "weights", dict, ctx)
        if weights:
            for key, value in weights.items():
                if not isinstance(value, (int, float)):
                    error(f"{ctx}.weights.{key}: 必须是数字")


def check_balance() -> None:
    path = DATA_ROOT / "balance.json"
    if not path.exists():
        error("缺少 data/balance.json")
        return
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        error(f"data/balance.json: JSON 语法错误 -> {exc}")
        return
    for section in ("capture", "talisman", "damage", "growth", "element", "battle"):
        if section not in payload:
            error(f"data/balance.json: 缺少 {section} 段")
    battle = payload.get("battle", {})
    if battle:
        if battle.get("party_size") != 3:
            error("data/balance.json: battle.party_size 当前应为 3")
        if battle.get("skill_slots") != 3:
            error("data/balance.json: battle.skill_slots 当前应为 3")


def check_save_sample(i18n_keys) -> None:
    path = DATA_ROOT / "samples" / "save.example.json"
    if not path.exists():
        warn("缺少 data/samples/save.example.json，跳过存档样例校验")
        return
    payload = json.loads(path.read_text(encoding="utf-8"))
    for key in ("schema_version", "meta", "world"):
        if key not in payload:
            error(f"save.example.json: 缺少 {key}")
    if payload.get("schema_version") != 2:
        error("save.example.json: schema_version 当前应为 2")
    meta = payload.get("meta", {})
    for key in ("slot", "party", "box", "talismans", "dex", "quests", "flags", "roster"):
        if key not in meta:
            error(f"save.example.json.meta: 缺少 {key}")
    world = payload.get("world", {})
    for key in ("day", "minute", "weather"):
        if key not in world:
            error(f"save.example.json.world: 缺少 {key}")
    if world.get("weather") not in WEATHERS:
        error(f"save.example.json.world.weather: 未知天气 {world.get('weather')}")


def load_i18n() -> dict[str, dict[str, str]]:
    path = DATA_ROOT / "i18n" / "strings.csv"
    table: dict[str, dict[str, str]] = {}
    if not path.exists():
        error("缺少 data/i18n/strings.csv")
        return table
    with path.open(encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle)
        rows = list(reader)
    if not rows:
        error("strings.csv: 文件为空")
        return table
    header = rows[0]
    if not header or header[0].strip().lower() != "keys":
        error("strings.csv: 第一列表头必须是 keys")
        return table
    locales = [name.strip() for name in header[1:]]
    for required in ("zh", "en"):
        if required not in locales:
            error(f"strings.csv: 缺少语言列 {required}")
    for line_no, row in enumerate(rows[1:], start=2):
        if not row or not row[0].strip():
            continue
        key = row[0].strip()
        if key in table:
            error(f"strings.csv:{line_no}: key 重复 {key}")
            continue
        values = {}
        for index, locale in enumerate(locales, start=1):
            text = row[index].strip() if index < len(row) else ""
            if not text:
                error(f"strings.csv:{line_no}: {key} 的 {locale} 为空")
            values[locale] = text
        table[key] = values
    return table


def collect_key_references(tables: dict[str, dict[str, dict]]) -> set[str]:
    used: set[str] = set()
    for table in tables.values():
        for entry in table.values():
            stack = [entry]
            while stack:
                node = stack.pop()
                if isinstance(node, dict):
                    for key, value in node.items():
                        if key.endswith("_key") or key == "dialogue_key":
                            if isinstance(value, str) and value:
                                used.add(value)
                        else:
                            stack.append(value)
                elif isinstance(node, list):
                    stack.extend(node)
    return used


def main() -> int:
    parser = argparse.ArgumentParser(description="校验 data/ 下的数据与 i18n")
    parser.add_argument("--quiet", action="store_true", help="只输出错误与汇总")
    args = parser.parse_args()

    repo_root = DATA_ROOT.parent
    tables = {kind: load_collection(kind) for kind in KINDS}
    i18n = load_i18n()

    check_elements(tables["element"], tables["element"])
    check_creatures(
        tables["creature"],
        tables["element"],
        tables["skill"],
        tables["talisman"],
        tables["ai_profile"],
    )
    check_skills(tables["skill"], tables["element"], tables["status"])
    check_statuses(tables["status"], tables["element"])
    check_talismans(tables["talisman"], tables["pattern"], tables["element"])
    check_patterns(tables["pattern"])
    check_levels(
        tables["level"],
        tables["map"],
        tables["encounter"],
        tables["creature"],
        tables["talisman"],
    )
    check_quests(tables["quest"], tables["creature"], tables["talisman"], i18n)
    check_maps(tables["map"], tables["encounter"], tables["quest"], i18n, repo_root)
    check_encounters(tables["encounter"], tables["creature"])
    check_ai_profiles(tables["ai_profile"])
    check_balance()
    check_save_sample(i18n)

    used_keys = collect_key_references(tables)
    for key in sorted(used_keys):
        if key not in i18n:
            error(f"i18n: 数据里引用了不存在的 key {key}")
    unused = set(i18n) - used_keys
    code_keys = {key for key in i18n if key.startswith(("app.", "ui.", "log.", "weather."))}
    if unused - code_keys:
        warn(f"i18n: {len(unused - code_keys)} 个 key 未被数据引用（可能只用于代码）")

    total_entries = sum(len(table) for table in tables.values())
    if not args.quiet:
        print(f"数据条目：{total_entries}")
        for kind in KINDS:
            print(f"  {kind:<12} {len(tables[kind])}")
        print(f"i18n key：{len(i18n)}")

    for message in warnings:
        print(f"[warn] {message}")
    for message in errors:
        print(f"[error] {message}")
    print(f"\n结果：{len(errors)} 个错误，{len(warnings)} 个警告")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
