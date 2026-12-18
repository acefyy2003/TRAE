extends CanvasLayer
## 天气粒子：雨 / 雪 / 雾 / 暴风，屏幕空间覆盖，不随相机滚动。
## 只负责粒子与雾层；昼夜与天气色调由 world.gd 的 CanvasModulate 控制。

const WEATHER_IDS := ["clear", "rain", "fog", "storm", "snow"]

var _fog: ColorRect
var _rain: CPUParticles2D
var _snow: CPUParticles2D
var _lightning: ColorRect
var _storm_timer: Timer


func _ready() -> void:
	layer = 0
	_fog = ColorRect.new()
	_fog.name = "Fog"
	_fog.color = Color(0.82, 0.86, 0.88, 0.0)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fog)
	_fog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_rain = _make_particles("Rain", _streak_texture(Color(0.72, 0.82, 0.96, 0.85)), 280)
	_rain.position = Vector2(640.0, -16.0)
	_rain.emission_rect_extents = Vector2(660.0, 6.0)
	_rain.direction = Vector2(0.18, 1.0)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 420.0
	_rain.initial_velocity_max = 560.0
	_rain.gravity = Vector2(0.0, 260.0)
	_rain.scale_amount_min = 0.8
	_rain.scale_amount_max = 1.3

	_snow = _make_particles("Snow", _dot_texture(Color(0.95, 0.97, 1.0, 0.95)), 160)
	_snow.position = Vector2(640.0, -12.0)
	_snow.emission_rect_extents = Vector2(660.0, 4.0)
	_snow.direction = Vector2(0.1, 1.0)
	_snow.spread = 18.0
	_snow.initial_velocity_min = 26.0
	_snow.initial_velocity_max = 52.0
	_snow.gravity = Vector2(0.0, 14.0)
	_snow.scale_amount_min = 0.6
	_snow.scale_amount_max = 1.1

	_lightning = ColorRect.new()
	_lightning.name = "Lightning"
	_lightning.color = Color(1, 1, 1, 0)
	_lightning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lightning)
	_lightning.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_storm_timer = Timer.new()
	_storm_timer.one_shot = true
	_storm_timer.timeout.connect(_flash_lightning)
	add_child(_storm_timer)
	set_weather("clear")


func current_weather() -> String:
	if _rain.emitting:
		return "storm" if _lightning.visible else "rain"
	if _snow.emitting:
		return "snow"
	if _fog.color.a > 0.02:
		return "fog"
	return "clear"


## 按天气配置粒子与雾层；weather_id 支持 "rain" 或 "weather.rain"。
func set_weather(weather_id: String) -> void:
	var key: String = weather_id.replace("weather.", "")
	_rain.emitting = key == "rain" or key == "storm"
	_snow.emitting = key == "snow"
	_rain.amount = 420 if key == "storm" else 280
	var fog_alpha: float = 0.0
	match key:
		"fog":
			fog_alpha = 0.42
		"storm":
			fog_alpha = 0.16
		"rain":
			fog_alpha = 0.08
		"snow":
			fog_alpha = 0.12
	_fog.color.a = fog_alpha
	_lightning.visible = key == "storm"
	if key == "storm":
		_schedule_lightning()


func _make_particles(node_name: String, texture: Texture2D, amount: int) -> CPUParticles2D:
	var particles: CPUParticles2D = CPUParticles2D.new()
	particles.name = node_name
	particles.amount = amount
	particles.lifetime = 1.1 if node_name == "Rain" else 6.0
	particles.preprocess = 1.0
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.texture = texture
	particles.one_shot = false
	add_child(particles)
	return particles


func _streak_texture(color: Color) -> Texture2D:
	var image: Image = Image.create(2, 10, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _dot_texture(color: Color) -> Texture2D:
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(color.r, color.g, color.b, 0.0))
	for x: int in 4:
		for y: int in 4:
			var dx: float = float(x) - 1.5
			var dy: float = float(y) - 1.5
			if dx * dx + dy * dy <= 2.6:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


func _schedule_lightning() -> void:
	if not _lightning.visible:
		return
	_storm_timer.start(randf_range(2.2, 4.6))


func _flash_lightning() -> void:
	if not _lightning.visible:
		return
	var tween: Tween = create_tween()
	tween.tween_property(_lightning, "color:a", 0.55, 0.05)
	tween.tween_property(_lightning, "color:a", 0.0, 0.18)
	_schedule_lightning()
