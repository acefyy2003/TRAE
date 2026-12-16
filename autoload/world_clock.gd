extends Node
## 世界时钟：时间与天气的唯一数据源。
## 表现层只监听信号（阴晴昼夜调色、雨雪粒子），不自己推进时间。

## 游戏内分钟 / 现实秒。地图可以通过 set_minutes_per_second 覆盖。
const DEFAULT_MINUTES_PER_SECOND := 1.2
const MINUTES_PER_DAY := 1440.0

var day: int = 1
var minute_of_day: float = 480.0           # 0..1440，默认早上 8:00
var minutes_per_second: float = DEFAULT_MINUTES_PER_SECOND
var paused: bool = false
var phase: String = "day"                  # dawn / day / dusk / night
var weather_id: String = "clear"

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
	var hour: float = minute / 60.0
	if hour < 5.0 or hour >= 19.0:
		return "night"
	if hour < 7.0:
		return "dawn"
	if hour < 17.0:
		return "day"
	return "dusk"


func clock_text() -> String:
	var hour: int = int(minute_of_day) / 60
	var minute: int = int(minute_of_day) % 60
	return "%02d:%02d" % [hour, minute]


func to_dict() -> Dictionary:
	return {
		"day": day,
		"minute": minute_of_day,
		"weather": weather_id,
	}


func from_dict(data: Dictionary) -> void:
	set_time(int(data.get("day", 1)), float(data.get("minute", 480.0)))
	weather_id = str(data.get("weather", "clear"))
	EventBus.weather_changed.emit(weather_id)
