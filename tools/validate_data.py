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
REPO_ROOT = DATA_ROOT.parent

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
    "sigil": "sigils",
    "sigil_set": "sigil_sets",
    "rogue_map": "rogue/maps",
    "rogue_modifier": "rogue/modifiers",
    "rogue_reward": "rogue/rewards",
    "dialogue": "dialogue",
    "weather": "weather",
    "time": "time",
    "passive": "passives",
    "boss_phase": "bosses",
    "evolution_cutscene": "cutscenes",
    "story_cutscene": "story",
    "item": "items",
    "npc": "npcs",
    "shop": "shops",
    "sigil_recipe": "sigil_recipes",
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
    "sigil": "sigil.",
    "sigil_set": "sigil_set.",
    "rogue_map": "rogue_map.",
    "rogue_modifier": "rogue_mod.",
    "rogue_reward": "rogue_reward.",
    "dialogue": "dialogue.",
    "weather": "weather.",
    "time": "time.",
    "passive": "passive.",
    "boss_phase": "boss_phase.",
    "evolution_cutscene": "cutscene.",
    "story_cutscene": "cutscene.",
    "item": "item.",
    "npc": "npc.",
    "shop": "shop.",
    "sigil_recipe": "sigil_recipe.",
}

PHASES = {"dawn", "day", "dusk", "night"}
WEATHERS = {"clear", "rain", "fog", "storm", "snow"}
## 由 data/weather/ 实际内容覆盖，用于校验跨文件引用。
WEATHER_IDS: set[str] = set(WEATHERS)
STAT_KEYS = {"hp", "atk", "def", "spd", "spirit"}
SKILL_CATEGORIES = {"physical", "special", "status"}
SKILL_TARGETS = {"single", "self", "all_enemies", "all_allies"}
OBJECTIVE_TYPES = {"capture", "defeat", "talk", "reach", "dex", "talisman"}
QUEST_TYPES = {"main", "side", "dex"}
NODE_TYPES = {"battle", "elite", "event", "shop", "rest", "boss"}
AI_TARGET_POLICIES = {"lowest_hp", "highest_threat", "random", "lowest_def"}
AI_ITEM_POLICIES = {"never", "low_hp", "always"}
AI_SWITCH_POLICIES = {"never", "on_disadvantage", "on_faint"}
DAMAGE_TYPES = {"physical", "special"}
FORCE_TARGETS = {"", "self", "random_enemy", "random_ally", "lowest_hp_ally"}
PASSIVE_TRIGGERS = {"battle_start", "turn_start", "turn_end", "on_hit", "on_faint", "on_capture"}
REWARD_TYPES = {"talisman", "item", "currency", "exp", "sigil", "unlock", "flag"}
REWARD_SCOPES = {"party", "all", "instance"}
PHASE_ENTRY_TYPES = {"hp_ratio_below", "hp_ratio_above", "turn_reached", "always"}
CUTSCENE_STEPS = {"fade", "sprite_swap", "text", "shake", "flash", "sfx", "bgm", "wait", "hold"}
# 1.21 序章播放器支持的步骤类型（叠化、标题、出处、神血、镜头、简单特效等）。
STORY_STEPS = {
    "fade_in", "fade_out", "text", "title", "source", "sprite", "blood", "tint",
    "backdrop", "flash", "shake", "sfx", "bgm", "camera", "fx", "gameplay", "hold", "wait",
}
SHOP_ITEM_TYPES = {"talisman", "item", "sigil"}
SHOP_CURRENCIES = {"spirit"}
SHOP_REFRESH = {"daily", "weekly", "never"}
NPC_ROLES = {"quest_giver", "merchant", "wanderer", "boss_gate", "dex_keeper"}
ACTION_TYPES = {
    "start_quest",
    "set_flag",
    "give_talisman",
    "give_talisman_once",
    "give_item",
    "add_currency",
    "notify",
    "start_run",
    "unlock",
    "buy",
    "rest",
}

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


def check_creatures(table, elements, skills, talismans, ai_profiles, passives, cutscenes) -> None:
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
        check_defense(entry.get("defense", {}), elements, ctx)
        for passive_id in opt(entry, "passives", list, []):
            if passive_id not in passives:
                error(f"{ctx}.passives: 不存在的被动 {passive_id}")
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
                if weather not in WEATHER_IDS:
                    error(f"{ctx}.capture.prefer_weather: 未知天气 {weather}")
        for step in opt(entry, "evolution", list, []):
            if not isinstance(step, dict):
                error(f"{ctx}.evolution: 每项必须是对象")
                continue
            if step.get("to") not in table:
                error(f"{ctx}.evolution: 不存在的进化目标 {step.get('to')}")
            if not isinstance(step.get("lv"), int):
                error(f"{ctx}.evolution: lv 必须是整数")
            cutscene_id = step.get("cutscene", "")
            if cutscene_id:
                if cutscenes and cutscene_id not in cutscenes:
                    error(f"{ctx}.evolution: 不存在的进化演出 {cutscene_id}")
                elif not cutscenes:
                    warn(f"{ctx}.evolution: 进化演出 {cutscene_id} 尚未定义")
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
        crit = need(entry, "crit", dict, ctx)
        if crit:
            chance = crit.get("chance")
            if not isinstance(chance, int) or not 0 <= chance <= 100:
                error(f"{ctx}.crit.chance: 应为 0..100 的整数")
            mult = crit.get("mult")
            if not isinstance(mult, (int, float)) or not 1.0 <= mult <= 3.0:
                error(f"{ctx}.crit.mult: 应在 1.0..3.0")
        for tag in opt(entry, "hit_tags", list, []):
            if tag not in {"sure_hit", "ignore_evasion", "cannot_crit"}:
                error(f"{ctx}.hit_tags: 未知标签 {tag}")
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
        check_flags(entry.get("flags", {}), ctx)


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
            if weather not in WEATHER_IDS:
                error(f"{ctx}.weather_pool: 未知天气 {weather}")
        time_range = opt(entry, "time_range", list, [])
        if time_range:
            if len(time_range) != 2 or not all(isinstance(v, int) for v in time_range):
                error(f"{ctx}.time_range: 应为 [开始分钟, 结束分钟]")
            elif not 0 <= time_range[0] < time_range[1] <= 1440:
                error(f"{ctx}.time_range: 应在 0..1440 且开始 < 结束")


def check_quests(table, creatures, talismans, sigils, dialogues, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        need(entry, "giver", str, ctx)
        if entry.get("type") not in QUEST_TYPES:
            error(f"{ctx}.type: 应为 {sorted(QUEST_TYPES)}")
        if not isinstance(entry.get("chain", ""), str):
            error(f"{ctx}.chain: 必须是字符串")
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
            stage_ctx = f"{ctx}.{stage_id}"
            objectives = need(stage, "objectives", list, stage_ctx)
            if isinstance(objectives, list):
                if not objectives:
                    error(f"{stage_ctx}.objectives: 至少一个目标")
                for index, objective in enumerate(objectives):
                    obj_ctx = f"{stage_ctx}.objectives[{index}]"
                    if not isinstance(objective, dict):
                        error(f"{obj_ctx}: 必须是对象")
                        continue
                    obj_type = objective.get("type")
                    if obj_type not in OBJECTIVE_TYPES:
                        error(f"{obj_ctx}.type: 应为 {sorted(OBJECTIVE_TYPES)}")
                        continue
                    if not isinstance(objective.get("count", 1), int):
                        error(f"{obj_ctx}.count: 必须是整数")
                    if obj_type in {"capture", "defeat"}:
                        if objective.get("creature") not in creatures:
                            error(f"{obj_ctx}.creature: 不存在的生物 {objective.get('creature')}")
                    elif obj_type == "talisman":
                        if objective.get("id") not in talismans:
                            error(f"{obj_ctx}.id: 不存在的符 {objective.get('id')}")
                    elif obj_type == "talk":
                        if not isinstance(objective.get("npc", ""), str):
                            error(f"{obj_ctx}.npc: 必须是字符串")
                    elif obj_type == "reach":
                        if not isinstance(objective.get("map", ""), str):
                            error(f"{obj_ctx}.map: 必须是字符串")
                    elif obj_type == "dex":
                        species = objective.get("creature", "")
                        distinct = objective.get("distinct", 0)
                        if species and species not in creatures:
                            error(f"{obj_ctx}.creature: 不存在的生物 {species}")
                        if not species and not isinstance(distinct, int):
                            error(f"{obj_ctx}: 图鉴目标需要 creature 或 distinct")
            dialogue_id = stage.get("dialogue", "")
            if dialogue_id and dialogue_id not in dialogues:
                error(f"{stage_ctx}.dialogue: 不存在的对话 {dialogue_id}")
            next_stage = stage.get("next", "")
            if next_stage and next_stage not in stage_ids:
                error(f"{stage_ctx}.next: 不存在的阶段 {next_stage}")
        rewards = opt(entry, "rewards", list, [])
        for index, reward in enumerate(rewards):
            check_reward(reward, talismans, sigils, i18n_keys, f"{ctx}.rewards[{index}]")


def check_maps(table, encounters, quests, shops, i18n_keys, repo_root: Path) -> None:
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
                if weather not in WEATHER_IDS:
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
        # 区域定义：大地图按 zone.bounds 分区加载 chunk、切换区域与出生点。
        zones = opt(entry, "zones", list, [])
        zone_ids: set[str] = set()
        for index, zone in enumerate(zones):
            if not isinstance(zone, dict):
                error(f"{ctx}.zones[{index}]: 必须是对象")
                continue
            zone_id = zone.get("id")
            if not isinstance(zone_id, str) or not zone_id:
                error(f"{ctx}.zones[{index}]: 缺少 id")
                continue
            if zone_id in zone_ids:
                error(f"{ctx}.zones: 区域 id 重复 {zone_id}")
            zone_ids.add(zone_id)
            zone_ctx = f"{ctx}.{zone_id}"
            name_key = need(zone, "name_key", str, zone_ctx)
            if name_key and name_key not in i18n_keys:
                error(f"{zone_ctx}.name_key: i18n 中不存在 {name_key}")
            zone_bounds = need(zone, "bounds", list, zone_ctx)
            if zone_bounds and (
                len(zone_bounds) != 4 or not all(isinstance(v, int) for v in zone_bounds)
            ):
                error(f"{zone_ctx}.bounds: 应为 [x, y, w, h]")
            spawn = opt(zone, "spawn", list, [])
            if spawn and (
                len(spawn) != 2
                or not all(isinstance(v, (int, float)) for v in spawn)
            ):
                error(f"{zone_ctx}.spawn: 应为 [x, y]")
            if not isinstance(zone.get("encounter", ""), str):
                error(f"{zone_ctx}.encounter: 必须是字符串（遇敌区域 id 前缀）")
            quest_map = zone.get("quest_map", "")
            if quest_map and quest_map not in table:
                error(f"{zone_ctx}.quest_map: 不存在的地图 {quest_map}")
        shop_id = entry.get("shop", "")
        if shop_id:
            if shops and shop_id not in shops:
                error(f"{ctx}.shop: 不存在的商店 {shop_id}")
            elif not shops:
                warn(f"{ctx}.shop: 商店 {shop_id} 尚未定义")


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
                if weather not in WEATHER_IDS:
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
        tier = need(entry, "tier", int, ctx)
        if tier is not None and tier < 1:
            error(f"{ctx}.tier: 应为 >=1 的整数")
        aggression = need(entry, "aggression", (int, float), ctx)
        if aggression is not None and not 0 <= aggression <= 1:
            error(f"{ctx}.aggression: 应在 0..1")
        if entry.get("target_policy") not in AI_TARGET_POLICIES:
            error(f"{ctx}.target_policy: 应为 {sorted(AI_TARGET_POLICIES)}")
        if entry.get("item_use") not in AI_ITEM_POLICIES:
            error(f"{ctx}.item_use: 应为 {sorted(AI_ITEM_POLICIES)}")
        if entry.get("switch_policy") not in AI_SWITCH_POLICIES:
            error(f"{ctx}.switch_policy: 应为 {sorted(AI_SWITCH_POLICIES)}")
        flee_ratio = need(entry, "flee_hp_ratio", (int, float), ctx)
        if flee_ratio is not None and not 0 <= flee_ratio <= 1:
            error(f"{ctx}.flee_hp_ratio: 应在 0..1")
        memory = need(entry, "memory_turns", int, ctx)
        if memory is not None and memory < 0:
            error(f"{ctx}.memory_turns: 不能为负")
        weights = need(entry, "weights", dict, ctx)
        if weights:
            for key, value in weights.items():
                if not isinstance(value, (int, float)):
                    error(f"{ctx}.weights.{key}: 必须是数字")


def check_sigils(table, sigil_sets, elements) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        if entry.get("set_id") not in sigil_sets:
            error(f"{ctx}.set_id: 不存在的契印套 {entry.get('set_id')}")
        slot = need(entry, "slot", int, ctx)
        if slot is not None and not 1 <= slot <= 3:
            error(f"{ctx}.slot: 应在 1..3")
        rarity = need(entry, "rarity", int, ctx)
        if rarity is not None and not 1 <= rarity <= 5:
            error(f"{ctx}.rarity: 应在 1..5")
        for effect in opt(entry, "effects", list, []):
            if not isinstance(effect, dict):
                error(f"{ctx}.effects: 每项必须是对象")
                continue
            if effect.get("stat") not in STAT_KEYS:
                error(f"{ctx}.effects: 未知属性 {effect.get('stat')}")
            if effect.get("mode") not in {"flat", "percent"}:
                error(f"{ctx}.effects: mode 应为 flat / percent")
            if not isinstance(effect.get("value"), (int, float)):
                error(f"{ctx}.effects: value 必须是数字")
        for tag in opt(entry, "tags", list, []):
            if not isinstance(tag, str):
                error(f"{ctx}.tags: 必须是字符串")
        upgrade = opt(entry, "upgrade", dict, {})
        if upgrade:
            max_level = need(upgrade, "max_level", int, f"{ctx}.upgrade")
            if max_level is not None and max_level < 1:
                error(f"{ctx}.upgrade.max_level: 必须 >= 1")
            costs = need(upgrade, "cost_per_level", list, f"{ctx}.upgrade") or []
            if max_level is not None and len(costs) != max_level - 1:
                error(f"{ctx}.upgrade.cost_per_level: 长度应为 max_level - 1")
            for index, cost in enumerate(costs):
                if not isinstance(cost, dict) or not isinstance(cost.get("currency", 0), int):
                    error(f"{ctx}.upgrade.cost_per_level[{index}]: 应为 {{currency:int}}")
            for effect in opt(upgrade, "effects_per_level", list, []):
                if not isinstance(effect, dict):
                    error(f"{ctx}.upgrade.effects_per_level: 每项必须是对象")
                    continue
                if effect.get("stat") not in STAT_KEYS:
                    error(f"{ctx}.upgrade.effects_per_level: 未知属性 {effect.get('stat')}")
                if not isinstance(effect.get("value"), (int, float)):
                    error(f"{ctx}.upgrade.effects_per_level: value 必须是数字")


def check_sigil_sets(table, sigils) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        pieces = need(entry, "pieces", int, ctx)
        if pieces is not None and pieces < 2:
            error(f"{ctx}.pieces: 套装至少 2 件")
        bonuses = need(entry, "bonuses", list, ctx) or []
        if not bonuses:
            error(f"{ctx}.bonuses: 至少一档套装效果")
        owned_pieces = 0
        for sigil_id, sigil in sigils.items():
            if sigil.get("set_id") == entry_id:
                owned_pieces += 1
        if pieces is not None and owned_pieces > pieces:
            error(f"{ctx}: 套装定义了 {pieces} 件，但已有 {owned_pieces} 枚契印")
        for bonus in bonuses:
            if not isinstance(bonus, dict):
                error(f"{ctx}.bonuses: 每项必须是对象")
                continue
            threshold = bonus.get("pieces")
            if not isinstance(threshold, int) or threshold < 2:
                error(f"{ctx}.bonuses: pieces 应为 >=2 的整数")
            elif pieces is not None and threshold > pieces:
                error(f"{ctx}.bonuses: 生效件数 {threshold} 超过套装件数 {pieces}")
            for effect in opt(bonus, "effects", list, []):
                if not isinstance(effect, dict):
                    error(f"{ctx}.bonuses.effects: 每项必须是对象")
                    continue
                if effect.get("stat") not in STAT_KEYS:
                    error(f"{ctx}.bonuses.effects: 未知属性 {effect.get('stat')}")



def check_flags(flags, ctx: str, cap: float = 0.5) -> None:
    """状态/被动的行为 flags：skip_turn / force_target / reflect。"""
    if not isinstance(flags, dict):
        error(f"{ctx}.flags: 必须是对象")
        return
    skip_turn = need(flags, "skip_turn", bool, f"{ctx}.flags")
    force_target = need(flags, "force_target", str, f"{ctx}.flags")
    if force_target is not None and force_target not in FORCE_TARGETS:
        error(f"{ctx}.flags.force_target: 应为 {sorted(FORCE_TARGETS)}")
    reflect = need(flags, "reflect", dict, f"{ctx}.flags")
    if not reflect:
        return
    ratio = need(reflect, "ratio", (int, float), f"{ctx}.flags.reflect")
    if ratio is not None and not 0 <= ratio <= cap:
        error(f"{ctx}.flags.reflect.ratio: 应在 0..{cap}")
    for tag in opt(reflect, "tags", list, []):
        if tag not in DAMAGE_TYPES:
            error(f"{ctx}.flags.reflect.tags: 应为 {sorted(DAMAGE_TYPES)}")
    _ = skip_turn  # 已通过 need() 校验类型


def check_defense(defense, elements, ctx: str) -> None:
    if not isinstance(defense, dict):
        error(f"{ctx}.defense: 必须是对象")
        return
    evasion = need(defense, "evasion", (int, float), f"{ctx}.defense")
    if evasion is not None and not 0 <= evasion <= 50:
        error(f"{ctx}.defense.evasion: 应在 0..50")
    crit_resist = need(defense, "crit_resist", (int, float), f"{ctx}.defense")
    if crit_resist is not None and not 0 <= crit_resist <= 100:
        error(f"{ctx}.defense.crit_resist: 应在 0..100")
    resist = need(defense, "resist", dict, f"{ctx}.defense")
    if not resist:
        return
    element_names = {element_id.removeprefix("element.") for element_id in elements}
    for key, value in resist.items():
        if key not in DAMAGE_TYPES and key not in element_names:
            error(f"{ctx}.defense.resist: 键应为 physical/special 或属性短名，收到 {key}")
        if not isinstance(value, (int, float)):
            error(f"{ctx}.defense.resist.{key}: 必须是数字")
        elif not -1 <= value <= 1:
            error(f"{ctx}.defense.resist.{key}: 应在 -1..1")


def check_reward(reward, talismans, sigils, i18n_keys, ctx: str) -> None:
    """任务奖励字段：type / id / n / scope / text_key。"""
    if not isinstance(reward, dict):
        error(f"{ctx}: 每项必须是对象")
        return
    reward_type = need(reward, "type", str, ctx)
    if reward_type not in REWARD_TYPES:
        error(f"{ctx}.type: 应为 {sorted(REWARD_TYPES)}")
        return
    amount = need(reward, "n", int, ctx)
    if amount is not None and amount < 1:
        error(f"{ctx}.n: 必须 >= 1")
    reward_id = reward.get("id", "")
    if not isinstance(reward_id, str):
        error(f"{ctx}.id: 必须是字符串")
        return
    if reward_type == "talisman" and reward_id not in talismans:
        error(f"{ctx}.id: 不存在的符 {reward_id}")
    elif reward_type == "sigil" and reward_id not in sigils:
        error(f"{ctx}.id: 不存在的契印 {reward_id}")
    elif reward_type in {"item", "unlock", "flag"} and not reward_id:
        error(f"{ctx}.id: {reward_type} 类型必须给 id")
    elif reward_type in {"currency", "exp"} and reward_id:
        error(f"{ctx}.id: {reward_type} 类型不需要 id，请留空")
    scope = reward.get("scope", "")
    if reward_type == "exp":
        if scope not in REWARD_SCOPES:
            error(f"{ctx}.scope: exp 奖励应为 {sorted(REWARD_SCOPES)}")
        if scope == "instance" and not reward_id:
            error(f"{ctx}.id: scope=instance 时必须给个体 id")
    elif scope:
        error(f"{ctx}.scope: 只有 exp 奖励使用 scope")
    text_key = reward.get("text_key", "")
    if text_key and text_key not in i18n_keys:
        error(f"{ctx}.text_key: i18n 中不存在 {text_key}")


def check_action(action, quests, talismans, maps, i18n_keys, ctx: str) -> None:
    """对话动作字段：type 及各自必填项。"""
    if not isinstance(action, dict):
        error(f"{ctx}: 必须是对象")
        return
    action_type = action.get("type", "")
    if not action_type:
        return
    if action_type not in ACTION_TYPES:
        error(f"{ctx}.type: 应为 {sorted(ACTION_TYPES)}")
        return
    if action_type == "start_quest":
        if action.get("id") not in quests:
            error(f"{ctx}.id: 不存在的任务 {action.get('id')}")
    elif action_type in {"give_talisman", "give_item", "give_talisman_once"}:
        if action_type in {"give_talisman", "give_talisman_once"} \
                and action.get("id") not in talismans:
            error(f"{ctx}.id: 不存在的符 {action.get('id')}")
        if not action.get("id"):
            error(f"{ctx}.id: 必须给 id")
        if not isinstance(action.get("n", 1), int):
            error(f"{ctx}.n: 必须是整数")
        if action_type == "give_talisman_once" and not isinstance(action.get("flag", ""), str):
            error(f"{ctx}.flag: 必须是字符串")
    elif action_type == "rest":
        if not action.get("heal_to") and not action.get("heal"):
            error(f"{ctx}: rest 动作需要 heal_to 或 heal")
        if not isinstance(action.get("minutes", 0), (int, float)):
            error(f"{ctx}.minutes: 必须是数字")
    elif action_type == "add_currency":
        if not isinstance(action.get("n"), int):
            error(f"{ctx}.n: 必须是整数")
    elif action_type == "set_flag":
        if not isinstance(action.get("id", ""), str) or not action.get("id"):
            error(f"{ctx}.id: 旗标必须有 id")
    elif action_type == "notify":
        if not action.get("objective"):
            error(f"{ctx}.objective: 必须给目标类型")
        if not isinstance(action.get("payload", {}), dict):
            error(f"{ctx}.payload: 必须是对象")
    elif action_type == "start_run":
        map_id = action.get("map", "")
        if map_id and map_id not in maps:
            error(f"{ctx}.map: 不存在的爬塔图 {map_id}")
    elif action_type == "unlock":
        if not action.get("id"):
            error(f"{ctx}.id: 解锁必须有 id")
    elif action_type == "buy":
        if not isinstance(action.get("id"), str) or not action.get("id"):
            error(f"{ctx}.id: 购买动作需要道具 id")
        if not isinstance(action.get("price"), int) or action.get("price", -1) < 0:
            error(f"{ctx}.price: 应为 >=0 的整数")
        if not isinstance(action.get("n", 1), int) or action.get("n", 0) < 1:
            error(f"{ctx}.n: 应为 >=1 的整数")


def check_passives(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        triggers = need(entry, "triggers", list, ctx) or []
        if not triggers:
            error(f"{ctx}.triggers: 至少一个触发时机")
        for trigger in triggers:
            if trigger not in PASSIVE_TRIGGERS:
                error(f"{ctx}.triggers: 未知触发时机 {trigger}")
        check_flags(entry.get("flags", {}), ctx)
        for effect in opt(entry, "effects", list, []):
            if not isinstance(effect, dict):
                error(f"{ctx}.effects: 每项必须是对象")
                continue
            if effect.get("stat") not in STAT_KEYS:
                error(f"{ctx}.effects: 未知属性 {effect.get('stat')}")
            if effect.get("mode") not in {"flat", "percent"}:
                error(f"{ctx}.effects: mode 应为 flat / percent")
            if not isinstance(effect.get("value"), (int, float)):
                error(f"{ctx}.effects: value 必须是数字")

def check_rogue_maps(table, levels, rewards, modifiers) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        layers = need(entry, "layers", int, ctx)
        if layers is not None and layers < 1:
            error(f"{ctx}.layers: 必须 >= 1")
        nodes = need(entry, "nodes", list, ctx) or []
        if not nodes:
            error(f"{ctx}.nodes: 至少一个节点")
        node_ids = {node.get("id") for node in nodes if isinstance(node, dict)}
        entry_nodes = need(entry, "entry", list, ctx) or []
        if not entry_nodes:
            error(f"{ctx}.entry: 至少一个入口节点")
        for node_id in entry_nodes:
            if node_id not in node_ids:
                error(f"{ctx}.entry: 不存在的节点 {node_id}")
        for node in nodes:
            if not isinstance(node, dict):
                error(f"{ctx}.nodes: 每项必须是对象")
                continue
            node_id = node.get("id")
            if not isinstance(node_id, str) or not node_id:
                error(f"{ctx}.nodes: 缺少 id")
                continue
            node_ctx = f"{ctx}.{node_id}"
            layer = node.get("layer")
            if not isinstance(layer, int) or layer < 1:
                error(f"{node_ctx}.layer: 应为 >=1 的整数")
            elif layers is not None and layer > layers:
                error(f"{node_ctx}.layer: 超过层数 {layers}")
            node_type = node.get("type")
            if node_type not in NODE_TYPES:
                error(f"{node_ctx}.type: 应为 {sorted(NODE_TYPES)}")
            level_id = node.get("level", "")
            if level_id and level_id not in levels:
                error(f"{node_ctx}.level: 不存在的关卡 {level_id}")
            if node_type in {"battle", "elite", "boss"} and not level_id:
                error(f"{node_ctx}.level: 战斗类节点必须指定关卡")
            for next_id in opt(node, "next", list, []):
                if next_id not in node_ids:
                    error(f"{node_ctx}.next: 不存在的节点 {next_id}")
        last_layer_nodes = [
            node for node in nodes
            if isinstance(node, dict) and isinstance(layers, int) and node.get("layer") == layers
        ]
        if not last_layer_nodes:
            error(f"{ctx}: 没有第 {layers} 层的节点")
        for pool_id in opt(entry, "reward_pools", list, []):
            if pool_id not in rewards:
                error(f"{ctx}.reward_pools: 不存在的奖励池 {pool_id}")
        for modifier_id in opt(entry, "modifier_pool", list, []):
            if modifier_id not in modifiers:
                error(f"{ctx}.modifier_pool: 不存在的词条 {modifier_id}")
        choices = need(entry, "reward_choices", int, ctx)
        if choices is not None and choices < 1:
            error(f"{ctx}.reward_choices: 必须 >= 1")


def check_rogue_modifiers(table, elements) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        rarity = need(entry, "rarity", int, ctx)
        if rarity is not None and not 1 <= rarity <= 5:
            error(f"{ctx}.rarity: 应在 1..5")
        stack_max = need(entry, "stack_max", int, ctx)
        if stack_max is not None and stack_max < 1:
            error(f"{ctx}.stack_max: 必须 >= 1")
        if entry.get("scope") not in {"run", "battle", "floor"}:
            error(f"{ctx}.scope: 应为 run / battle / floor")
        effects = need(entry, "effects", list, ctx) or []
        if not effects:
            error(f"{ctx}.effects: 至少一条效果")
        for effect in effects:
            if not isinstance(effect, dict):
                error(f"{ctx}.effects: 每项必须是对象")
                continue
            if effect.get("stat") not in STAT_KEYS:
                error(f"{ctx}.effects: 未知属性 {effect.get('stat')}")
            if effect.get("mode") not in {"flat", "percent"}:
                error(f"{ctx}.effects: mode 应为 flat / percent")
            if not isinstance(effect.get("value"), (int, float)):
                error(f"{ctx}.effects: value 必须是数字")


def check_rogue_rewards(table, modifiers, sigils, talismans) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        node_types = need(entry, "node_types", list, ctx) or []
        if not node_types:
            error(f"{ctx}.node_types: 至少一类节点")
        for node_type in node_types:
            if node_type not in NODE_TYPES:
                error(f"{ctx}.node_types: 未知节点类型 {node_type}")
        options_min = need(entry, "options_min", int, ctx)
        options_max = need(entry, "options_max", int, ctx)
        if isinstance(options_min, int) and options_min < 1:
            error(f"{ctx}.options_min: 必须 >= 1")
        if isinstance(options_min, int) and isinstance(options_max, int) and options_min > options_max:
            error(f"{ctx}.options_min/options_max: 最小值不能大于最大值")
        options = need(entry, "options", list, ctx) or []
        if len(options) < 2:
            error(f"{ctx}.options: 至少 2 个候选项（三选一需要）")
        for option in options:
            if not isinstance(option, dict):
                error(f"{ctx}.options: 每项必须是对象")
                continue
            option_type = option.get("type")
            option_id = option.get("id")
            if option_type == "modifier" and option_id not in modifiers:
                error(f"{ctx}.options: 不存在的词条 {option_id}")
            elif option_type == "sigil" and option_id not in sigils:
                error(f"{ctx}.options: 不存在的契印 {option_id}")
            elif option_type == "talisman" and option_id not in talismans:
                error(f"{ctx}.options: 不存在的符 {option_id}")
            elif option_type not in {"modifier", "sigil", "talisman"}:
                error(f"{ctx}.options: 未知奖励类型 {option_type}")
            weight = option.get("weight")
            if not isinstance(weight, (int, float)) or weight <= 0:
                error(f"{ctx}.options: weight 必须大于 0")


def check_dialogues(table, quests, talismans, maps, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        nodes = need(entry, "nodes", list, ctx) or []
        if not nodes:
            error(f"{ctx}.nodes: 至少一句")
        node_ids = {node.get("id") for node in nodes if isinstance(node, dict)}
        start = need(entry, "start", str, ctx)
        if start and start not in node_ids:
            error(f"{ctx}.start: 不存在的起始节点 {start}")
        for node in nodes:
            if not isinstance(node, dict):
                error(f"{ctx}.nodes: 每项必须是对象")
                continue
            node_id = node.get("id")
            if not isinstance(node_id, str) or not node_id:
                error(f"{ctx}.nodes: 缺少 id")
                continue
            node_ctx = f"{ctx}.{node_id}"
            text_key = node.get("text_key")
            if text_key not in i18n_keys:
                error(f"{node_ctx}.text_key: i18n 中不存在 {text_key}")
            node_action = node.get("action", {})
            if node_action:
                check_action(node_action, quests, talismans, maps, i18n_keys, f"{node_ctx}.action")
            for action in node.get("actions", []):
                check_action(action, quests, talismans, maps, i18n_keys, f"{node_ctx}.actions")
            next_node = node.get("next", "")
            if next_node and next_node not in node_ids:
                error(f"{node_ctx}.next: 不存在的节点 {next_node}")
            choices = node.get("choices", [])
            if not isinstance(choices, list):
                error(f"{node_ctx}.choices: 必须是数组")
                continue
            for index, choice in enumerate(choices):
                if not isinstance(choice, dict):
                    error(f"{node_ctx}.choices: 每项必须是对象")
                    continue
                choice_key = choice.get("text_key")
                if choice_key not in i18n_keys:
                    error(f"{node_ctx}.choices: i18n 中不存在 {choice_key}")
                choice_next = choice.get("next", "")
                if choice_next and choice_next not in node_ids:
                    error(f"{node_ctx}.choices: 不存在的 next {choice_next}")
                action = choice.get("action")
                if action:
                    check_action(action, quests, talismans, maps, i18n_keys, f"{node_ctx}.choices[{index}].action")



def check_boss_phases(table, creatures, skills, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        if entry.get("boss") not in creatures:
            error(f"{ctx}.boss: 不存在的生物 {entry.get('boss')}")
        phases = need(entry, "phases", list, ctx) or []
        if len(phases) < 1:
            error(f"{ctx}.phases: 至少一个阶段")
        seen_indices: set[int] = set()
        for position, phase in enumerate(phases):
            phase_ctx = f"{ctx}.phases[{position}]"
            if not isinstance(phase, dict):
                error(f"{phase_ctx}: 必须是对象")
                continue
            index = need(phase, "index", int, phase_ctx)
            if index is not None:
                if index < 1:
                    error(f"{phase_ctx}.index: 必须 >= 1")
                if index in seen_indices:
                    error(f"{phase_ctx}.index: 阶段号重复 {index}")
                seen_indices.add(index)
            entry_when = need(phase, "enter_when", dict, phase_ctx)
            if entry_when:
                entry_type = entry_when.get("type")
                if entry_type not in PHASE_ENTRY_TYPES:
                    error(f"{phase_ctx}.enter_when.type: 应为 {sorted(PHASE_ENTRY_TYPES)}")
                value = entry_when.get("value", 0)
                if entry_type == "hp_ratio_below" and not (isinstance(value, (int, float)) and 0 < value <= 1):
                    error(f"{phase_ctx}.enter_when.value: 血量比例应为 (0, 1]")
                if entry_type == "turn_reached" and not (isinstance(value, int) and value >= 1):
                    error(f"{phase_ctx}.enter_when.value: 回合数应为 >=1 的整数")
            axis = need(phase, "skill_axis", list, phase_ctx) or []
            for step in axis:
                if not isinstance(step, dict):
                    error(f"{phase_ctx}.skill_axis: 每项必须是对象")
                    continue
                turn = step.get("turn")
                if not isinstance(turn, int) or turn < 1:
                    error(f"{phase_ctx}.skill_axis.turn: 应为 >=1 的整数")
                if step.get("skill") not in skills:
                    error(f"{phase_ctx}.skill_axis.skill: 不存在的技能 {step.get('skill')}")
            pool = opt(phase, "skill_pool", list, [])
            for option in pool:
                if not isinstance(option, dict):
                    error(f"{phase_ctx}.skill_pool: 每项必须是对象")
                    continue
                if option.get("id") not in skills:
                    error(f"{phase_ctx}.skill_pool: 不存在的技能 {option.get('id')}")
                weight = option.get("weight")
                if not isinstance(weight, (int, float)) or weight <= 0:
                    error(f"{phase_ctx}.skill_pool.weight: 必须大于 0")
            if not axis and not pool:
                error(f"{phase_ctx}: skill_axis 与 skill_pool 至少要有一个")
            text_key = phase.get("text_key", "")
            if text_key and text_key not in i18n_keys:
                error(f"{phase_ctx}.text_key: i18n 中不存在 {text_key}")
            transition = opt(phase, "transition", dict, {})
            if transition:
                target = transition.get("to")
                if not isinstance(target, int):
                    error(f"{phase_ctx}.transition.to: 必须是阶段号")
                elif target not in {p.get("index") for p in phases if isinstance(p, dict)}:
                    error(f"{phase_ctx}.transition.to: 不存在的阶段 {target}")
                if transition.get("on") not in PHASE_ENTRY_TYPES:
                    error(f"{phase_ctx}.transition.on: 应为 {sorted(PHASE_ENTRY_TYPES)}")


def check_cutscenes(table, creatures, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        if entry.get("from") not in creatures:
            error(f"{ctx}.from: 不存在的生物 {entry.get('from')}")
        if entry.get("to") not in creatures:
            error(f"{ctx}.to: 不存在的生物 {entry.get('to')}")
        timeline = need(entry, "timeline", list, ctx) or []
        if not timeline:
            error(f"{ctx}.timeline: 至少一个步骤")
        total = need(entry, "total_duration", (int, float), ctx)
        if total is not None and total <= 0:
            error(f"{ctx}.total_duration: 必须大于 0")
        last_at: float = -1.0
        for position, step in enumerate(timeline):
            step_ctx = f"{ctx}.timeline[{position}]"
            if not isinstance(step, dict):
                error(f"{step_ctx}: 必须是对象")
                continue
            at = need(step, "at", (int, float), step_ctx)
            if at is not None:
                if at < 0:
                    error(f"{step_ctx}.at: 不能为负")
                if at < last_at:
                    error(f"{step_ctx}.at: 时间轴必须递增（{at} < {last_at}）")
                last_at = at
                if isinstance(total, (int, float)) and at > total:
                    error(f"{step_ctx}.at: 超过 total_duration {total}")
            step_type = step.get("type")
            if step_type not in CUTSCENE_STEPS:
                error(f"{step_ctx}.type: 应为 {sorted(CUTSCENE_STEPS)}")
            if step_type == "text" and step.get("text_key") not in i18n_keys:
                error(f"{step_ctx}.text_key: i18n 中不存在 {step.get('text_key')}")
            if step_type in {"fade", "wait", "hold", "shake", "flash"}:
                duration = step.get("duration")
                if not isinstance(duration, (int, float)) or duration < 0:
                    error(f"{step_ctx}.duration: 必须是非负数字")
        if not isinstance(entry.get("skippable", True), bool):
            error(f"{ctx}.skippable: 必须是布尔值")


def check_items(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        restore = entry.get("restore_blood")
        if restore is not None:
            if not isinstance(restore, int) or restore <= 0 or restore > 100:
                error(f"{ctx}.restore_blood: 应为 1..100 的整数")
        if entry.get("kind") not in {"food", "material", "quest"}:
            error(f"{ctx}.kind: 应为 food / material / quest")


def check_story_cutscenes(table, creatures, i18n_keys) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        timeline = need(entry, "timeline", list, ctx) or []
        if not timeline:
            error(f"{ctx}.timeline: 至少一个步骤")
        total = need(entry, "total_duration", (int, float), ctx)
        if total is not None and total <= 0:
            error(f"{ctx}.total_duration: 必须大于 0")
        backdrop = entry.get("backdrop", "")
        if backdrop:
            if not isinstance(backdrop, str) or not backdrop.startswith("res://"):
                error(f"{ctx}.backdrop: 必须是 res:// 路径")
            elif not (REPO_ROOT / backdrop.removeprefix("res://")).exists():
                error(f"{ctx}.backdrop: 文件不存在 {backdrop}")
        last_at: float = -1.0
        for position, step in enumerate(timeline):
            step_ctx = f"{ctx}.timeline[{position}]"
            if not isinstance(step, dict):
                error(f"{step_ctx}: 必须是对象")
                continue
            at = need(step, "at", (int, float), step_ctx)
            if at is not None:
                if at < 0:
                    error(f"{step_ctx}.at: 不能为负")
                if at < last_at:
                    error(f"{step_ctx}.at: 时间轴必须递增（{at} < {last_at}）")
                last_at = at
                if isinstance(total, (int, float)) and at > total:
                    error(f"{step_ctx}.at: 超过 total_duration {total}")
            step_type = step.get("type")
            if step_type not in STORY_STEPS:
                error(f"{step_ctx}.type: 应为 {sorted(STORY_STEPS)}")
            if step_type in {"text", "title", "source"} \
                    and step.get("text_key") not in i18n_keys:
                error(f"{step_ctx}.text_key: i18n 中不存在 {step.get('text_key')}")
            if step_type == "sprite" and step.get("creature") not in creatures:
                error(f"{step_ctx}.creature: 不存在的生物 {step.get('creature')}")
            if step_type == "backdrop":
                path = step.get("file", "")
                if not isinstance(path, str) or not path.startswith("res://"):
                    error(f"{step_ctx}.file: 必须是 res:// 路径")
                elif not (REPO_ROOT / path.removeprefix("res://")).exists():
                    error(f"{step_ctx}.file: 文件不存在 {path}")
            if step_type == "blood":
                value = step.get("to")
                if not isinstance(value, int) or not 1 <= value <= 100:
                    error(f"{step_ctx}.to: 神血应为 1..100 的整数")
        if not isinstance(entry.get("skippable", True), bool):
            error(f"{ctx}.skippable: 必须是布尔值")


def check_prologue_content(tables) -> None:
    """1.21 硬性内容：毕方火系、火弱水、青鸟初始、食物与首缚奖励。"""
    bifang = tables["creature"].get("creature.bifang", {})
    if bifang.get("elements") != ["fire"]:
        error("1.21: creature.bifang 必须是火属性")
    pool = [entry.get("id") for entry in bifang.get("skill_pool", [])]
    if pool != ["skill.fire_claw", "skill.fire_field", "skill.fire_soul"]:
        error(f"1.21: 毕方技能应为 fire_claw/fire_field/fire_soul，实际 {pool}")
    if bifang.get("passives") != ["passive.fire_ember"]:
        error("1.21: 毕方被动应为 passive.fire_ember")
    fire = tables["element"].get("element.fire", {})
    if not isinstance(fire.get("weak"), dict) or "water" not in fire["weak"] \
            or "wood" in fire["weak"]:
        error("1.21: element.fire 的 weak 应改为 water")
    qingniao = tables["creature"].get("creature.qingniao", {})
    if not qingniao:
        error("1.21: 缺少 creature.qingniao")
    elif qingniao.get("elements") != ["wood"] or qingniao.get("evolution"):
        error("1.21: 青鸟应为木系、不接进化链")
    expected_food = {"item.ration": 15, "item.herb": 25, "item.soup_cake": 30}
    for item_id, restore in expected_food.items():
        entry = tables["item"].get(item_id, {})
        if int(entry.get("restore_blood", 0)) != restore:
            error(f"1.21: {item_id} 应回复 {restore} 神血")
    quest = tables["quest"].get("quest.first_bind", {})
    dialogues = [stage.get("dialogue") for stage in quest.get("stages", [])]
    if "dialogue.hermit_after_bind" not in dialogues:
        error("1.21: quest.first_bind s2 应改用 dialogue.hermit_after_bind")
    rewards = quest.get("rewards", [])
    if not any(r.get("type") == "talisman" and r.get("n") == 3 for r in rewards) \
            or not any(r.get("type") == "currency" and r.get("n") == 80 for r in rewards):
        error("1.21: quest.first_bind 奖励应为 3 符 + 80 灵钱")


def check_npcs(table, maps, dialogues, quests, shops) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        if entry.get("role") not in NPC_ROLES:
            error(f"{ctx}.role: 应为 {sorted(NPC_ROLES)}")
        need(entry, "zone", str, ctx)
        placements = need(entry, "placements", list, ctx) or []
        if not placements:
            error(f"{ctx}.placements: 至少一个放置点")
        for position, placement in enumerate(placements):
            place_ctx = f"{ctx}.placements[{position}]"
            if not isinstance(placement, dict):
                error(f"{place_ctx}: 必须是对象")
                continue
            if placement.get("map") not in maps:
                error(f"{place_ctx}.map: 不存在的地图 {placement.get('map')}")
            coords = placement.get("pos", [])
            if len(coords) != 2 or not all(isinstance(v, (int, float)) for v in coords):
                error(f"{place_ctx}.pos: 应为 [x, y]")
            if not isinstance(placement.get("facing", "down"), str):
                error(f"{place_ctx}.facing: 必须是字符串")
        dialogue_id = entry.get("dialogue", "")
        if dialogue_id and dialogue_id not in dialogues:
            error(f"{ctx}.dialogue: 不存在的对话 {dialogue_id}")
        for quest_id in opt(entry, "quest_hooks", list, []):
            if quest_id not in quests:
                error(f"{ctx}.quest_hooks: 不存在的任务 {quest_id}")
        shop_id = entry.get("shop", "")
        if shop_id:
            if shops and shop_id not in shops:
                error(f"{ctx}.shop: 不存在的商店 {shop_id}")
            elif not shops:
                warn(f"{ctx}.shop: 商店 {shop_id} 尚未定义")


def check_shops(table, talismans, sigils) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        if entry.get("currency") not in SHOP_CURRENCIES:
            error(f"{ctx}.currency: 应为 {sorted(SHOP_CURRENCIES)}")
        if entry.get("refresh") not in SHOP_REFRESH:
            error(f"{ctx}.refresh: 应为 {sorted(SHOP_REFRESH)}")
        items = need(entry, "items", list, ctx) or []
        if not items:
            error(f"{ctx}.items: 至少一件商品")
        for index, item in enumerate(items):
            item_ctx = f"{ctx}.items[{index}]"
            if not isinstance(item, dict):
                error(f"{item_ctx}: 必须是对象")
                continue
            item_type = item.get("type")
            if item_type not in SHOP_ITEM_TYPES:
                error(f"{item_ctx}.type: 应为 {sorted(SHOP_ITEM_TYPES)}")
                continue
            item_id = item.get("id")
            if item_type == "talisman" and item_id not in talismans:
                error(f"{item_ctx}.id: 不存在的符 {item_id}")
            if item_type == "sigil" and item_id not in sigils:
                error(f"{item_ctx}.id: 不存在的契印 {item_id}")
            if not isinstance(item_id, str) or not item_id:
                error(f"{item_ctx}.id: 必须给 id")
            price = need(item, "price", int, item_ctx)
            if price is not None and price < 1:
                error(f"{item_ctx}.price: 必须 >= 1")
            stock = need(item, "stock", int, item_ctx)
            if stock is not None and stock < -1:
                error(f"{item_ctx}.stock: -1 表示无限，其余必须 >= 0")
            if not isinstance(item.get("unlock_flag", ""), str):
                error(f"{item_ctx}.unlock_flag: 必须是字符串")


def check_sigil_recipes(table, sigils) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        need(entry, "desc_key", str, ctx)
        if entry.get("output") not in sigils:
            error(f"{ctx}.output: 不存在的契印 {entry.get('output')}")
        output_n = need(entry, "output_n", int, ctx)
        if output_n is not None and output_n < 1:
            error(f"{ctx}.output_n: 必须 >= 1")
        inputs = need(entry, "inputs", list, ctx) or []
        if not inputs:
            error(f"{ctx}.inputs: 至少一种材料")
        for index, material in enumerate(inputs):
            material_ctx = f"{ctx}.inputs[{index}]"
            if not isinstance(material, dict):
                error(f"{material_ctx}: 必须是对象")
                continue
            material_type = material.get("type")
            if material_type not in SHOP_ITEM_TYPES:
                error(f"{material_ctx}.type: 应为 {sorted(SHOP_ITEM_TYPES)}")
            if material_type == "sigil" and material.get("id") not in sigils:
                error(f"{material_ctx}.id: 不存在的契印 {material.get('id')}")
            if not isinstance(material.get("id", ""), str) or not material.get("id"):
                error(f"{material_ctx}.id: 必须给 id")
            amount = need(material, "n", int, material_ctx)
            if amount is not None and amount < 1:
                error(f"{material_ctx}.n: 必须 >= 1")
        cost = need(entry, "cost", dict, ctx)
        if cost and not isinstance(cost.get("currency", 0), int):
            error(f"{ctx}.cost.currency: 必须是整数")
        rate = need(entry, "success_rate", (int, float), ctx)
        if rate is not None and not 0 < rate <= 1:
            error(f"{ctx}.success_rate: 应在 (0, 1]")
        if not isinstance(entry.get("unlock_flag", ""), str):
            error(f"{ctx}.unlock_flag: 必须是字符串")

def check_weathers(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        for field in ("capture_mult", "encounter_weight_mult"):
            value = need(entry, field, (int, float), ctx)
            if value is not None and value <= 0:
                error(f"{ctx}.{field}: 必须大于 0")
        for effect in opt(entry, "stat_modifiers", list, []):
            if not isinstance(effect, dict):
                error(f"{ctx}.stat_modifiers: 每项必须是对象")
                continue
            if effect.get("stat") not in STAT_KEYS:
                error(f"{ctx}.stat_modifiers: 未知属性 {effect.get('stat')}")
            if effect.get("mode") not in {"flat", "percent"}:
                error(f"{ctx}.stat_modifiers: mode 应为 flat / percent")
            if effect.get("scope", "all") not in {"all", "enemy", "ally"}:
                error(f"{ctx}.stat_modifiers: scope 应为 all / enemy / ally")


def check_time_tables(table) -> None:
    for entry_id, entry in table.items():
        ctx = entry_id
        need(entry, "name_key", str, ctx)
        minutes_per_day = need(entry, "minutes_per_day", int, ctx)
        if minutes_per_day is not None and minutes_per_day <= 0:
            error(f"{ctx}.minutes_per_day: 必须大于 0")
        phases = need(entry, "phases", list, ctx) or []
        if not phases:
            error(f"{ctx}.phases: 至少一个时段")
        seen_ids: set[str] = set()
        for phase in phases:
            if not isinstance(phase, dict):
                error(f"{ctx}.phases: 每项必须是对象")
                continue
            phase_id = phase.get("id")
            if phase_id not in PHASES:
                error(f"{ctx}.phases: 未知时段 {phase_id}")
            if phase_id in seen_ids:
                error(f"{ctx}.phases: 时段重复 {phase_id}")
            seen_ids.add(phase_id)
            start = phase.get("start")
            end = phase.get("end")
            if not isinstance(start, int) or not isinstance(end, int):
                error(f"{ctx}.{phase_id}: start / end 必须是整数分钟")
                continue
            if isinstance(minutes_per_day, int):
                limit = minutes_per_day * 2
                if not 0 <= start < limit or not start < end <= limit:
                    error(f"{ctx}.{phase_id}: 时间区间非法（支持跨午夜，end 可超过一天）")
            for effect in opt(phase, "stat_modifiers", list, []):
                if not isinstance(effect, dict):
                    error(f"{ctx}.{phase_id}.stat_modifiers: 每项必须是对象")
                    continue
                if effect.get("stat") not in STAT_KEYS:
                    error(f"{ctx}.{phase_id}.stat_modifiers: 未知属性 {effect.get('stat')}")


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
    for section in (
        "capture",
        "talisman",
        "damage",
        "growth",
        "element",
        "party",
        "meta",
        "weather_time",
        "rogue",
        "combat",
    ):
        if section not in payload:
            error(f"data/balance.json: 缺少 {section} 段")
    party = payload.get("party", {})
    if isinstance(party, dict):
        max_active = party.get("max_active")
        if not isinstance(max_active, int) or not 1 <= max_active <= 6:
            error("data/balance.json.party.max_active: 应为 1..6 的整数")
    meta_rules = payload.get("meta", {})
    if isinstance(meta_rules, dict):
        slots = meta_rules.get("sigil_slots")
        if not isinstance(slots, int) or slots < 1:
            error("data/balance.json.meta.sigil_slots: 应为 >=1 的整数")


def check_save_sample(i18n_keys) -> None:
    path = DATA_ROOT / "samples" / "save.example.json"
    if not path.exists():
        warn("缺少 data/samples/save.example.json，跳过存档样例校验")
        return
    payload = json.loads(path.read_text(encoding="utf-8"))
    for key in ("schema_version", "meta", "world"):
        if key not in payload:
            error(f"save.example.json: 缺少 {key}")
    if payload.get("schema_version") != 3:
        error("save.example.json: schema_version 当前应为 3")
    meta = payload.get("meta", {})
    for key in ("slot", "party", "box", "roster", "talismans", "dex", "quests", "flags"):
        if key not in meta:
            error(f"save.example.json.meta: 缺少 {key}")
    for instance_id in meta.get("party", []):
        if instance_id not in meta.get("roster", {}):
            error(f"save.example.json.meta.party: {instance_id} 不在 roster 中")
    for quest_id, state in meta.get("quests", {}).items():
        if not isinstance(state, dict) or "stage" not in state:
            error(f"save.example.json.meta.quests.{quest_id}: 应为 {{stage, counts}}")
    world = payload.get("world", {})
    for key in ("day", "minute", "weather", "daycycle"):
        if key not in world:
            error(f"save.example.json.world: 缺少 {key}")
    if world.get("weather") not in WEATHER_IDS:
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
        # 1.14.1：列数必须等于表头语言数。英文里有多余逗号就会多出列，
        # 这种文案必须用双引号把整格包住，否则导入后会串列/截断。
        if len(row) != len(header):
            error(f"strings.csv:{line_no}: 列数 {len(row)} 与表头列数 {len(header)} 不一致"
                  f"（{row[0].strip()}；含逗号的文案请用英文双引号包住整格）")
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
    # 天气引用写短名（rain / fog…），这里从 weather.* 的 id 里取短名做校验集合。
    global WEATHER_IDS
    if tables["weather"]:
        WEATHER_IDS = {entry_id.removeprefix("weather.") for entry_id in tables["weather"]}
    else:
        WEATHER_IDS = set(WEATHERS)

    check_elements(tables["element"], tables["element"])
    check_creatures(
        tables["creature"],
        tables["element"],
        tables["skill"],
        tables["talisman"],
        tables["ai_profile"],
        tables["passive"],
        tables["evolution_cutscene"],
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
    check_passives(tables["passive"])
    check_dialogues(
        tables["dialogue"],
        tables["quest"],
        tables["talisman"],
        tables["rogue_map"],
        i18n,
    )
    check_quests(
        tables["quest"],
        tables["creature"],
        tables["talisman"],
        tables["sigil"],
        tables["dialogue"],
        i18n,
    )
    check_maps(tables["map"], tables["encounter"], tables["quest"], tables["shop"], i18n, repo_root)
    check_encounters(tables["encounter"], tables["creature"])
    check_ai_profiles(tables["ai_profile"])
    check_sigils(tables["sigil"], tables["sigil_set"], tables["element"])
    check_sigil_sets(tables["sigil_set"], tables["sigil"])
    check_rogue_maps(
        tables["rogue_map"],
        tables["level"],
        tables["rogue_reward"],
        tables["rogue_modifier"],
    )
    check_rogue_modifiers(tables["rogue_modifier"], tables["element"])
    check_rogue_rewards(
        tables["rogue_reward"],
        tables["rogue_modifier"],
        tables["sigil"],
        tables["talisman"],
    )
    for empty_kind in ("boss_phase", "evolution_cutscene", "npc"):
        if not tables[empty_kind]:
            warn(f"{empty_kind}: 内容尚未填充（schema 与校验已就绪）")
    check_boss_phases(tables["boss_phase"], tables["creature"], tables["skill"], i18n)
    check_cutscenes(tables["evolution_cutscene"], tables["creature"], i18n)
    check_story_cutscenes(tables["story_cutscene"], tables["creature"], i18n)
    check_items(tables["item"])
    check_prologue_content(tables)
    check_npcs(
        tables["npc"],
        tables["map"],
        tables["dialogue"],
        tables["quest"],
        tables["shop"],
    )
    check_shops(tables["shop"], tables["talisman"], tables["sigil"])
    check_sigil_recipes(tables["sigil_recipe"], tables["sigil"])
    check_weathers(tables["weather"])
    check_time_tables(tables["time"])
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
