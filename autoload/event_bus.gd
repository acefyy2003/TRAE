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

# --- 战斗 ---
signal battle_started(context: Dictionary)
signal battle_ended(result: Dictionary)
signal talisman_drawn(result: Dictionary)

# --- 局内肉鸽 ---
signal run_started(seed_value: int)
signal run_ended(result: Dictionary)
signal floor_cleared(level_id: String)
