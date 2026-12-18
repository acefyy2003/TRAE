extends Node
## 事件总线：只声明信号，不承载业务逻辑。
## 所有跨系统通信走这里，避免系统之间直接持有对方引用。

# --- 启动与数据 ---
signal data_loaded(summary: Dictionary)
signal locale_changed(locale: String)

# --- 存档 ---
signal game_saved(slot: int)
signal game_loaded(slot: int)

# --- 世界 ---
signal time_changed(minute_of_day: float, day: int)
signal day_phase_changed(phase: String)
signal weather_changed(weather_id: String)

# --- 1.21 主角神血 ---
signal player_hp_changed(hp: int, hp_max: int)

# --- 战斗 ---
signal battle_started(context: Dictionary)
signal battle_ended(result: Dictionary)
signal talisman_drawn(result: Dictionary)

# --- 局内肉鸽 ---
signal run_started(seed_value: int)
signal run_ended(result: Dictionary)
signal floor_cleared(level_id: String)

# --- 爬塔节点与三选一（v3） ---
signal run_node_entered(node_id: String, node_type: String)
signal run_node_cleared(node_id: String, result: Dictionary)
signal run_rewards_offered(options: Array)
signal run_reward_picked(option: Dictionary)
signal run_failed(payload: Dictionary)

# --- 任务与对话（v3） ---
signal quest_started(quest_id: String)
signal quest_stage_changed(quest_id: String, stage_id: String)
signal quest_objective_progress(quest_id: String, stage_id: String, index: int, count: int, required: int)
signal quest_completed(quest_id: String)
signal dialogue_started(dialogue_id: String)
signal dialogue_line(speaker: String, text_key: String)
signal dialogue_choices(choices: Array)
signal dialogue_ended(dialogue_id: String)

# --- 养成与契印（v3） ---
signal meta_level_up(instance_id: String, level: int)
signal meta_evolve_ready(instance_id: String, target_species: String)
signal creature_evolved(instance_id: String, species: String)
signal meta_skill_upgraded(instance_id: String, skill_id: String, level: int)
signal affinity_changed(instance_id: String, value: int)
signal sigil_equipped(instance_id: String, sigil_id: String)
signal sigil_unequipped(instance_id: String, sigil_id: String)
signal sigil_set_changed(instance_id: String, set_id: String, pieces: int)
signal sigil_upgraded(sigil_id: String, level: int)
signal sigil_crafted(recipe_id: String, success: bool)
signal party_changed()
