class_name StatModifier
extends RefCounted
## 纯函数：修饰器聚合与生效值计算。养成、契印、肉鸽词条、天气共用。
## 不依赖任何节点，可在 headless 测试里直接调用。
##
## 修饰器统一形态：{"stat": "atk", "mode": "flat"|"percent", "value": 12.0}

## 返回 {"flat": float, "percent": float}；percent 是百分数（12 表示 +12%）。
static func sum(entries: Array, stat: String) -> Dictionary:
	var flat_total: float = 0.0
	var percent_total: float = 0.0
	for entry: Variant in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = entry
		if str(item.get("stat", "")) != stat:
			continue
		var value: float = float(item.get("value", 0.0))
		if str(item.get("mode", "flat")) == "percent":
			percent_total += value
		else:
			flat_total += value
	return {"flat": flat_total, "percent": percent_total}


## 应用顺序：先加固定值，再乘百分比加成。
static func apply(base_value: float, flat: float, percent: float) -> float:
	return (base_value + flat) * (1.0 + percent / 100.0)


## 把整组修饰器按属性聚合成 {stat: {flat, percent}}。
static func group(entries: Array) -> Dictionary:
	var grouped: Dictionary = {}
	for entry: Variant in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = entry
		var stat: String = str(item.get("stat", ""))
		if stat.is_empty():
			continue
		var bucket: Dictionary = grouped.get(stat, {"flat": 0.0, "percent": 0.0})
		if str(item.get("mode", "flat")) == "percent":
			bucket["percent"] = float(bucket["percent"]) + float(item.get("value", 0.0))
		else:
			bucket["flat"] = float(bucket["flat"]) + float(item.get("value", 0.0))
		grouped[stat] = bucket
	return grouped


## 对一组基础属性整体施加修饰器，返回新字典（不修改入参）。
static func apply_to_stats(base: Dictionary, entries: Array) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	var grouped: Dictionary = group(entries)
	for stat: String in grouped:
		if not result.has(stat):
			continue
		var bucket: Dictionary = grouped[stat]
		result[stat] = apply(float(result[stat]), float(bucket["flat"]), float(bucket["percent"]))
	return result
