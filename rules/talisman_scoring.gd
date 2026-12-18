extends RefCounted
## 画符评分：把玩家轨迹与笔画模板比对，得出覆盖率、形状分、笔顺分与总评。
## 纯函数，不依赖场景；坐标一律是 0..1 的归一化值。

const CombatRules = preload("res://rules/combat_rules.gd")


## 结算一次画符。player_strokes 是若干笔，每笔为 PackedVector2Array 或 Vector2 数组（0..1）。
## 返回 {coverage, shape_score, stroke_order_score, total, success, quality, ...}。
static func evaluate(
	template: Dictionary,
	talisman: Dictionary,
	player_strokes: Array,
	simple_mode: bool = false
) -> Dictionary:
	var tolerance: float = clampf(float(template.get("tolerance", 0.12)), 0.01, 0.99)
	var sample_count: int = maxi(8, int(template.get("resample_points", 64)))
	var template_strokes: Array = _sorted_strokes(template)
	var scoring: Dictionary = talisman.get("scoring", {})

	if simple_mode:
		# 简易模式跳过笔迹判定，直接取平衡表里的固定得分，保证无障碍可用。
		var simple_score: float = clampf(
			float(CombatRules.section("talisman").get("simple_mode_score", 0.9)), 0.0, 1.0
		)
		return {
			"coverage": 1.0,
			"shape_score": simple_score,
			"stroke_order_score": 1.0,
			"total": simple_score,
			"success": simple_score >= 1.0 - tolerance,
			"quality": simple_score,
			"stroke_count": player_strokes.size(),
			"expected_strokes": template_strokes.size(),
			"simple_mode": true,
		}

	var shape_weight: float = float(scoring.get("shape", 0.8))
	var order_weight: float = float(scoring.get("stroke_order", 0.2))
	var weight_total: float = maxf(shape_weight + order_weight, 0.0001)

	var template_samples: Array = []
	for stroke: Dictionary in template_strokes:
		template_samples.append(_resample(_to_points(stroke.get("points", [])), sample_count))

	var player_samples: Array = []
	for stroke: Variant in player_strokes:
		player_samples.append(_resample(_to_points(stroke), sample_count))

	# 形状分：按模板笔序逐笔比对，用笔画权重加权。
	var shape_score: float = 0.0
	var weight_sum: float = 0.0
	for index: int in template_strokes.size():
		var stroke_weight: float = float(template_strokes[index].get("weight", 1.0))
		weight_sum += stroke_weight
		if index < player_samples.size():
			shape_score += _stroke_similarity(template_samples[index], player_samples[index], tolerance) * stroke_weight
	if weight_sum > 0.0:
		shape_score /= weight_sum

	# 笔顺分：每一笔是否被玩家用同一顺位画出。
	var correct_order: int = 0
	for index: int in template_strokes.size():
		var best_index: int = -1
		var best_score: float = -1.0
		for candidate: int in player_samples.size():
			var score: float = _stroke_similarity(template_samples[index], player_samples[candidate], tolerance)
			if score > best_score:
				best_score = score
				best_index = candidate
		if best_index == index:
			correct_order += 1
	var stroke_order_score: float = 0.0
	if template_strokes.size() > 0:
		stroke_order_score = float(correct_order) / float(template_strokes.size())

	var total: float = (shape_score * shape_weight + stroke_order_score * order_weight) / weight_total
	return {
		"coverage": _coverage(template_samples, player_samples, tolerance),
		"shape_score": clampf(shape_score, 0.0, 1.0),
		"stroke_order_score": clampf(stroke_order_score, 0.0, 1.0),
		"total": clampf(total, 0.0, 1.0),
		"success": total >= 1.0 - tolerance,
		"quality": clampf(total, 0.0, 1.0),
		"stroke_count": player_samples.size(),
		"expected_strokes": template_strokes.size(),
		"simple_mode": false,
	}


## 模板覆盖率：模板采样点中有多少落在玩家笔迹的容差范围内（0..1）。
static func _coverage(template_samples: Array, player_samples: Array, tolerance: float) -> float:
	var total_points: int = 0
	var covered: int = 0
	for stroke: PackedVector2Array in template_samples:
		for point: Vector2 in stroke:
			total_points += 1
			var hit: bool = false
			for player_stroke: PackedVector2Array in player_samples:
				for player_point: Vector2 in player_stroke:
					if point.distance_to(player_point) <= tolerance:
						hit = true
						break
				if hit:
					break
			if hit:
				covered += 1
	if total_points == 0:
		return 0.0
	return float(covered) / float(total_points)


## 单笔相似度 0..1。允许反向描画（比较正反两个方向取高者）；
## 平均点距在 2×tolerance 以上视为完全不像。
static func _stroke_similarity(a: PackedVector2Array, b: PackedVector2Array, tolerance: float) -> float:
	if a.is_empty() or b.is_empty() or a.size() != b.size():
		return 0.0
	var forward: float = 0.0
	var backward: float = 0.0
	for index: int in a.size():
		forward += a[index].distance_to(b[index])
		backward += a[index].distance_to(b[b.size() - 1 - index])
	var scale: float = maxf(tolerance * 2.0, 0.01)
	var avg: float = minf(forward, backward) / float(a.size())
	return clampf(1.0 - avg / scale, 0.0, 1.0)


## 按弧长等距重采样到固定点数，便于不同点数的笔迹互相比较。
static func _resample(points: PackedVector2Array, count: int) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	if points.is_empty():
		return result
	if points.size() == 1 or count < 2:
		for index: int in maxi(count, 1):
			result.append(points[0])
		return result
	var lengths: Array[float] = []
	var total_length: float = 0.0
	for index: int in points.size() - 1:
		var segment: float = points[index].distance_to(points[index + 1])
		lengths.append(segment)
		total_length += segment
	if total_length <= 0.0001:
		for index: int in count:
			result.append(points[0])
		return result

	var step: float = total_length / float(count - 1)
	result.append(points[0])
	var walked: float = 0.0
	var segment_index: int = 0
	for step_index: int in range(1, count):
		var target: float = step * float(step_index)
		while segment_index < lengths.size() - 1 and walked + lengths[segment_index] < target:
			walked += lengths[segment_index]
			segment_index += 1
		var local: float = (target - walked) / maxf(lengths[segment_index], 0.0001)
		result.append(points[segment_index].lerp(points[segment_index + 1], clampf(local, 0.0, 1.0)))
	return result


static func _sorted_strokes(template: Dictionary) -> Array:
	var strokes: Array = template.get("strokes", []).duplicate()
	strokes.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return int(left.get("order", 0)) < int(right.get("order", 0))
	)
	return strokes


## 把 [ [x,y], ... ] 或 Vector2 数组统一成 PackedVector2Array。
static func _to_points(value: Variant) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	if value is PackedVector2Array:
		result = value
	elif value is Array:
		for item: Variant in value:
			if item is Vector2:
				result.append(item)
			elif item is Array and item.size() >= 2:
				result.append(Vector2(float(item[0]), float(item[1])))
	return result
