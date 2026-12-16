extends Node
## 世界时钟：时间与天气的唯一数据源。
## 表现层只监听信号（阴晴昼夜调色、雨雪粒子），不自己推进时间。

## 游戏内分钟 / 现实秒。1 真实分钟 = 1 游戏小时，1440 分钟 = 24 真实分钟一天。
## 地图可以通过 set_minutes_per_second 覆盖；世界时间是全局唯一时间源。
const DEFAULT_MINUTES_PER_SECOND := 1.0
const MINUTES_PER_DAY := 1440.0

var day: int = 1
var minute_of_day: float = 480.0           # 0..1440，默认早上 8:00
var minutes_per_second: float = DEFAULT_MINUTES_PER_SECOND
var paused: bool = false
var phase: String = "day"                  # dawn / day / dusk / night
var weather_id: String = "clear"
## 昼夜表 id，来自 data/time/；换地图时可以换表。
var daycycle_id: String = "time.daycycle"

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_announced_minute: int = -1


func _ready() -> void:
	phase = _phase_for(minute_of_day)
	_rng.randomize()


func _process(delta: float) -> void:
	if paused:
		return
	advance(delta * minutes_per_second)


## 推进游戏时间；delta_minutes 为游戏内分钟。
func advance(delta_minutes: float) -> void:
	if delta_minutes <= 0.0:
		return
	minute_of_day += delta_minutes
	while minute_of_day >= MINUTES_PER_DAY:
		minute_of_day -= MINUTES_PER_DAY
		day += 1
	_announce()


func set_time(new_day: int, new_minute: float) -> void:
	day = maxi(1, new_day)
	minute_of_day = clampf(new_minute, 0.0, MINUTES_PER_DAY - 0.001)
	_last_announced_minute = -1
	_announce()


func set_minutes_per_second(value: float) -> void:
	minutes_per_second = maxf(0.0, value)


func set_weather(new_weather_id: String) -> void:
	if new_weather_id == weather_id:
		return
	weather_id = new_weather_id
	EventBus.weather_changed.emit(weather_id)


## 按权重表抽一个天气。weights 形如 {"clear": 60, "rain": 30, "fog": 10}。
## 权重表来自地图数据的 weather_table，运行期只读。
func roll_weather(weights: Dictionary) -> String:
	var total: float = 0.0
	for key: String in weights:
		total += maxf(0.0, float(weights[key]))
	if total <= 0.0:
		return weather_id
	var roll: float = _rng.randf() * total
	var cursor: float = 0.0
	for key: String in weights:
		cursor += maxf(0.0, float(weights[key]))
		if roll <= cursor:
			set_weather(key)
			return key
	return weather_id


func _announce() -> void:
	var current_minute: int = int(minute_of_day)
	if current_minute != _last_announced_minute:
		_last_announced_minute = current_minute
		EventBus.time_changed.emit(minute_of_day, day)
	var new_phase: String = _phase_for(minute_of_day)
	if new_phase != phase:
		phase = new_phase
		EventBus.day_phase_changed.emit(phase)


func _phase_for(minute: float) -> String:
	var table: Dictionary = DataRegistry.get_time_table(daycycle_id)
	var phases: Variant = table.get("phases", [])
	if typeof(phases) == TYPE_ARRAY and not phases.is_empty():
		var minutes_per_day: float = float(table.get("minutes_per_day", MINUTES_PER_DAY))
		for entry: Variant in phases:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var start: float = float(entry.get("start", 0))
			var end: float = float(entry.get("end", 0))
			# 支持跨午夜：end 大于一天的总分钟数时按环形判断。
			var in_range: bool
			if end > minutes_per_day:
				in_range = minute >= start or minute < (end - minutes_per_day)
			else:
				in_range = minute >= start and minute < end
			if in_range:
				return str(entry.get("id", ""))
	# 数据缺失时的兜底，保证不崩。
	var hour: float = minute / 60.0
	if hour < 5.0 or hour >= 19.0:
		return "night"
	if hour < 7.0:
		return "dawn"
	if hour < 17.0:
		return "day"
	return "dusk"


# --- 天气 / 时段 与玩法的挂钩（数据驱动，纯查询，不推进时间） ---

func weather_data() -> Dictionary:
	# weather_id 存档里存短名（rain/fog），数据 id 是 weather.rain，两种都兼容。
	var data: Dictionary = DataRegistry.get_weather(weather_id)
	if data.is_empty():
		data = DataRegistry.get_weather("weather.%s" % weather_id)
	return data


func phase_data() -> Dictionary:
	var table: Dictionary = DataRegistry.get_time_table(daycycle_id)
	for entry: Variant in table.get("phases", []):
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == phase:
			return entry
	return {}


## 天气给某属性带来的加成，返回 {"flat": float, "percent": float}。
func weather_modifiers(stat: String, scope: String = "all") -> Dictionary:
	return _sum_modifiers(weather_data().get("stat_modifiers", []), stat, scope)


## 时段给某属性带来的加成，返回 {"flat": float, "percent": float}。
func phase_modifiers(stat: String, scope: String = "all") -> Dictionary:
	return _sum_modifiers(phase_data().get("stat_modifiers", []), stat, scope)


## 当前天气下的捕获倍率（供画符捕捉结算读取）。
func capture_multiplier() -> float:
	return float(weather_data().get("capture_mult", 1.0))


## 当前天气下的遇敌权重倍率（供遇敌表抽样读取）。
func encounter_multiplier() -> float:
	return float(weather_data().get("encounter_weight_mult", 1.0))


func _sum_modifiers(entries: Variant, stat: String, scope: String) -> Dictionary:
	var result: Dictionary = {"flat": 0.0, "percent": 0.0}
	if typeof(entries) != TYPE_ARRAY:
		return result
	for entry: Variant in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("stat", "")) != stat:
			continue
		var entry_scope: String = str(entry.get("scope", "all"))
		if entry_scope != "all" and entry_scope != scope:
			continue
		if str(entry.get("mode", "flat")) == "percent":
			result["percent"] = float(result["percent"]) + float(entry.get("value", 0.0))
		else:
			result["flat"] = float(result["flat"]) + float(entry.get("value", 0.0))
	return result


func clock_text() -> String:
	var hour: int = int(minute_of_day) / 60
	var minute: int = int(minute_of_day) % 60
	return "%02d:%02d" % [hour, minute]


func to_dict() -> Dictionary:
	return {
		"day": day,
		"minute": minute_of_day,
		"weather": weather_id,
		"daycycle": daycycle_id,
	}


func from_dict(data: Dictionary) -> void:
	set_time(int(data.get("day", 1)), float(data.get("minute", 480.0)))
	weather_id = str(data.get("weather", "clear"))
	daycycle_id = str(data.get("daycycle", "time.daycycle"))
	EventBus.weather_changed.emit(weather_id)
