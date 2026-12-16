extends RefCounted
## 战斗结算的纯函数：属性克制、伤害、捕获率、经验曲线。
## 不依赖场景节点，headless 可直接单测；数值参数一律从 data/balance.json 读取。

const BALANCE_PATH := "res://data/balance.json"

## 基础攻击（不消耗灵力）的威力，相当于一招最低阶的体术。
const BASIC_ATTACK_POWER := 40
const BASIC_ATTACK_ACCURACY := 95

static var _balance_cache: Dictionary = {}


## 读取并缓存平衡参数。数据是静态配置，运行期只读。
static func balance() -> Dictionary:
	if _balance_cache.is_empty():
		var text: String = FileAccess.get_file_as_string(BALANCE_PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		_balance_cache = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	return _balance_cache


static func section(section_name: String) -> Dictionary:
	var value: Variant = balance().get(section_name, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 五行克制倍率：攻击方属性克防守方 -> advantage（1.5）；被防守方克 -> disadvantage（0.75）。
## 倍率优先取属性数据里的 strong 值，数据缺失时回落到 balance.element。
static func element_multiplier(attacker_elements: Array, defender_elements: Array) -> float:
	var element_config: Dictionary = section("element")
	var default_mult: float = float(element_config.get("default_mult", 1.0))
	var advantage: float = float(element_config.get("advantage", 1.5))
	var disadvantage: float = float(element_config.get("disadvantage", 0.75))
	for attacker: String in attacker_elements:
		var strong: Dictionary = DataRegistry.get_element("element.%s" % attacker).get("strong", {})
		for defender: String in defender_elements:
			if strong.has(defender):
				var value: float = float(strong[defender])
				return value if value > 0.0 else advantage
	for defender: String in defender_elements:
		var strong: Dictionary = DataRegistry.get_element("element.%s" % defender).get("strong", {})
		for attacker: String in attacker_elements:
			if strong.has(attacker):
				return disadvantage
	return default_mult


## 期望伤害（不含随机浮动），供敌方 AI 打分用。
## 用 atk/(atk+def) 压缩攻防差距，避免高防单位完全免疫；等级按 balance.damage.level_scale 放大。
static func expected_damage(level: int, attack_stat: float, defense_stat: float, power: int, element_mult: float) -> float:
	if power <= 0:
		return 0.0
	var level_scale: float = float(section("damage").get("level_scale", 0.1))
	var ratio: float = attack_stat / maxf(attack_stat + defense_stat, 1.0)
	var level_factor: float = 0.5 + float(level) * level_scale
	return float(power) * ratio * level_factor * element_mult


## 实伤：期望伤害 × 随机浮动，至少 1 点。返回 {damage, variance, element_mult, lethal}。
static func damage_roll(
	level: int,
	attack_stat: float,
	defense_stat: float,
	power: int,
	element_mult: float,
	target_hp: int,
	rng: RandomNumberGenerator
) -> Dictionary:
	var random_range: Array = section("damage").get("random_range", [0.85, 1.0])
	var low: float = float(random_range[0]) if random_range.size() > 0 else 0.85
	var high: float = float(random_range[1]) if random_range.size() > 1 else 1.0
	var variance: float = rng.randf_range(low, high)
	var raw: float = expected_damage(level, attack_stat, defense_stat, power, element_mult) * variance
	var damage: int = maxi(1, int(round(raw)))
	return {
		"damage": damage,
		"variance": variance,
		"element_mult": element_mult,
		"lethal": damage >= target_hp,
	}


## 捕获率 = 基础捕获率 × 血量系数 × 状态系数 × 符品系数，最后钳制在 balance 区间内。
## 返回 {chance, base_rate, hp_factor, status_factor, talisman_factor}。
static func capture_chance(
	creature_data: Dictionary,
	hp: int,
	max_hp: int,
	status_count: int,
	talisman_data: Dictionary,
	quality: float
) -> Dictionary:
	var capture_config: Dictionary = section("capture")
	var talisman_config: Dictionary = section("talisman")

	var base_value: int = int(creature_data.get("capture", {}).get("base", 128))
	var base_rate: float = clampf(1.0 - float(base_value) / 255.0, 0.0, 1.0)

	var hp_ratio: float = clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	var hp_factor: float = lerpf(
		float(capture_config.get("hp_factor_max", 2.0)),
		float(capture_config.get("hp_factor_min", 0.3)),
		hp_ratio
	)

	var status_factor: float = 1.0 + float(capture_config.get("status_bonus", 0.15)) * float(maxi(status_count, 0))

	# 符品系数：符本身的捕获倍率 × 属性亲和 × 画符质量（越接近完美系数越高）。
	var quality_mult: float = lerpf(
		float(talisman_config.get("quality_min", 0.5)),
		float(talisman_config.get("quality_max", 1.5)),
		clampf(quality, 0.0, 1.0)
	)
	var element_bonus: float = 1.0
	var bonus_table: Dictionary = talisman_data.get("element_bonus", {})
	for element: String in creature_data.get("elements", []):
		if bonus_table.has(element):
			element_bonus = maxf(element_bonus, float(bonus_table[element]))
	var talisman_factor: float = float(talisman_data.get("capture_mult", 1.0)) * element_bonus * quality_mult

	var chance: float = base_rate * hp_factor * status_factor * talisman_factor
	# 稀有度上限：越稀有越难一符拿下，首领不会因为残血就被轻松收服。
	var rarity: int = clampi(int(creature_data.get("rarity", 1)), 1, 5)
	var cap_table: Dictionary = capture_config.get("rarity_cap", {})
	var rarity_cap: float = float(cap_table.get(str(rarity), float(capture_config.get("clamp_max", 0.95))))
	var chance_cap: float = minf(float(capture_config.get("clamp_max", 0.95)), rarity_cap)
	chance = clampf(
		chance,
		float(capture_config.get("clamp_min", 0.02)),
		chance_cap
	)
	return {
		"chance": chance,
		"base_rate": base_rate,
		"hp_factor": hp_factor,
		"status_factor": status_factor,
		"talisman_factor": talisman_factor,
		"cap": chance_cap,
	}


## 升到下一级所需经验：与 MetaProgression 同一条幂曲线（基数 × 等级^1.42）。
static func exp_to_next(level: int) -> int:
	var config: Dictionary = section("growth")
	var base: float = float(config.get("exp_base", 18))
	var power: float = float(config.get("exp_power", 1.42))
	return maxi(1, int(round(base * pow(float(maxi(level, 1)), power))))


## 击败/捕获一只生物的经验奖励，随等级线性成长、稀有度额外加成。
## 系数略高于早期版本，配合任务经验让 30 级主线不必长时间刷野。
static func exp_reward(enemy_level: int, rarity: int) -> int:
	return maxi(1, int(round(float(enemy_level) * 10.0 + float(rarity) * 15.0)))
