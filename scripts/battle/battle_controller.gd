extends Node
## 回合制战斗控制器（3v3）：队伍上场、共享灵力、换宠、状态与驱散。
## 只推进规则与状态，界面通过信号订阅；规则数值一律来自 data/。

signal log_line(text: String)
signal state_changed(state: String)
signal hud_changed()
signal battle_finished(result: Dictionary)

const CombatRules = preload("res://rules/combat_rules.gd")
const BattleUnit = preload("res://scripts/battle/battle_unit.gd")
const EnemyAI = preload("res://scripts/battle/enemy_ai.gd")

const STATE_IDLE := "idle"
const STATE_AWAITING := "awaiting_player"
const STATE_FINISHED := "finished"

## 出战上限：与 data/balance.json 的 battle.party_size 一致。
const MAX_PARTY := 3

var player_team: Array = []
var enemy_team: Array = []
var player_index: int = 0
var enemy_index: int = 0
## 灵力共享：整队共用一个池，换宠不清空、也不按角色拆分。
var player_spirit: int = 0
var player_spirit_max: int = 0
var enemy_spirit: int = 0
var enemy_spirit_max: int = 0
var tier: String = "normal"
var state: String = STATE_IDLE
var turn_index: int = 0
var earned_exp: int = 0
var last_result: Dictionary = {}
var last_capture_chance: float = 0.0
var captured_ids: Array[String] = []
var defeated_ids: Array[String] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 追击递归层数，防止连锁追击无限展开。
var _pursuit_depth: int = 0
var _enemy_order: Array[String] = []
var _enemy_levels: Dictionary = {}


## 当前出战单位：队伍下标的只读视图，界面与测试都从这里取。
var player: RefCounted:
	get:
		if player_index < 0 or player_index >= player_team.size():
			return null
		return player_team[player_index]

var enemy: RefCounted:
	get:
		if enemy_index < 0 or enemy_index >= enemy_team.size():
			return null
		return enemy_team[enemy_index]


func setup(
	player_units: Variant,
	enemy_units: Variant,
	seed_value: int = 0,
	battle_tier: String = "normal"
) -> void:
	player_team = _normalize_team(player_units)
	enemy_team = _normalize_team(enemy_units)
	player_index = 0
	enemy_index = 0
	tier = battle_tier
	player_spirit_max = _pool_max(player_team)
	player_spirit = player_spirit_max
	enemy_spirit_max = _pool_max(enemy_team)
	enemy_spirit = enemy_spirit_max
	_rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	turn_index = 1
	earned_exp = 0
	state = STATE_AWAITING
	last_result = {}
	last_capture_chance = 0.0
	captured_ids = []
	defeated_ids = []
	_enemy_order = []
	_enemy_levels = {}
	for unit: RefCounted in enemy_team:
		_enemy_order.append(unit.creature_id)
		_enemy_levels[unit.creature_id] = unit.level


func begin() -> void:
	if player == null or enemy == null:
		return
	var names: Array = []
	for unit: RefCounted in enemy_team:
		names.append("%s Lv.%d" % [unit.display_name(), unit.level])
	_log("log.team_appear", {"names": "、".join(names)})
	# v3.1 被动 battle_start（如土墙开场护体）。
	for unit: RefCounted in player_team + enemy_team:
		unit.on_battle_start()
	_log("log.turn_player", {})
	state_changed.emit(state)
	hud_changed.emit()


## --- 玩家指令 ---

func player_attack() -> bool:
	if state != STATE_AWAITING or player == null or enemy == null:
		return false
	_log("log.player_attack", {"actor": player.display_name()})
	_resolve_attack(
		player, enemy, CombatRules.BASIC_ATTACK_POWER, _first_element(player),
		CombatRules.BASIC_ATTACK_ACCURACY
	)
	if _handle_enemy_down():
		_finish("win")
		return true
	_after_player_action()
	return true


func player_skill(skill_id: String) -> bool:
	if state != STATE_AWAITING or player == null:
		return false
	if not player.skill_ids().has(skill_id):
		return false
	var skill: Dictionary = DataRegistry.get_skill(skill_id)
	if skill.is_empty():
		return false
	var cost: int = int(skill.get("cost", {}).get("spirit", 0))
	if player_spirit < cost:
		_log("log.spirit_low", {"actor": player.display_name()})
		hud_changed.emit()
		return false

	player_spirit -= cost
	AudioManager.play_sfx("skill")
	_log("log.use_skill", {
		"actor": player.display_name(),
		"skill": tr(str(skill.get("name_key", skill_id))),
		"cost": cost,
	})
	_resolve_skill(player, skill, _player_targets(skill))
	if _handle_enemy_down():
		_finish("win")
		return true
	_after_player_action()
	return true


## 换宠：消耗一次行动，换完后敌方照常行动。
func player_switch(index: int) -> bool:
	if state != STATE_AWAITING or player == null:
		return false
	if index < 0 or index >= player_team.size() or index == player_index:
		return false
	if player_team[index].is_down():
		return false
	player_index = index
	_log("log.switch_in", {"actor": player.display_name()})
	hud_changed.emit()
	_after_player_action()
	return true


## 画符捕捉：scoring 来自 rules/talisman_scoring.gd。符纸在尝试时消耗。
## 捕获成功后该敌人离场；场上还有敌人则战斗继续。
## 1.21：成功画符扣神血 -8（首缚固定 -24）；引导战覆盖率 <0.6 不扣符不扣血。
func player_capture(scoring: Dictionary, talisman_id: String) -> bool:
	if state != STATE_AWAITING or enemy == null:
		return false
	var talisman: Dictionary = DataRegistry.get_talisman(talisman_id)
	if talisman.is_empty():
		return false
	if int(GameState.talismans.get(talisman_id, 0)) <= 0:
		_log("log.no_talisman", {})
		return false

	var target: RefCounted = enemy
	var coverage: float = float(scoring.get("coverage", 0.0))
	var draw_ok: bool = bool(scoring.get("success", false)) \
		or (target.capture_guaranteed and coverage >= 0.6)
	if not draw_ok:
		# 引导战不消耗符纸与神血，也不进入敌方回合，允许原地重画。
		if target.tutorial:
			_log("ui.talisman.retry", {})
			hud_changed.emit()
			return false
		GameState.consume_talisman(talisman_id, 1)
		QuestManager.notify("talisman", {"id": talisman_id})
		_log("log.draw_fail", {"target": target.display_name()})
		hud_changed.emit()
		_after_player_action()
		return false

	GameState.consume_talisman(talisman_id, 1)
	# 任务目标：使用符纸（无论捕获成功与否都算消耗）。
	QuestManager.notify("talisman", {"id": talisman_id})
	# 画符以神血为墨：首缚走剧情固定消耗，普通画符 -8。
	var blood_cost: int = GameState.BLOOD_FIRST_BIND if target.capture_guaranteed \
		else GameState.BLOOD_DRAW_COST
	if target.capture_guaranteed:
		GameState.first_bind_blood()
	else:
		GameState.spend_blood(blood_cost)
	_log("ui.blood.cost", {"n": blood_cost})
	hud_changed.emit()

	_log("log.draw_quality", {
		"coverage": int(round(coverage * 100.0)),
		"order": int(round(float(scoring.get("stroke_order_score", 0.0)) * 100.0)),
		"quality": int(round(float(scoring.get("quality", 0.0)) * 100.0)),
	})

	var info: Dictionary = CombatRules.capture_chance(
		target.data(), target.hp, target.max_hp, target.status_count(), talisman,
		float(scoring.get("quality", 0.0))
	)
	last_capture_chance = float(info.get("chance", 0.0))
	_log("log.capture_attempt", {
		"target": target.display_name(),
		"pct": int(round(last_capture_chance * 100.0)),
	})
	var caught: bool = target.capture_guaranteed or _rng.randf() <= last_capture_chance
	if caught:
		AudioManager.play_sfx("capture")
		_log("log.capture_success", {"target": target.display_name()})
		captured_ids.append(target.creature_id)
		earned_exp += CombatRules.exp_reward(target.level, int(target.data().get("rarity", 1)))
		if target.capture_guaranteed:
			GameState.flags["first_bind_done"] = true
			GameState.flags["no_encounter_until_rest"] = true
		_remove_active_enemy()
		if _enemy_all_down():
			_finish("captured", {"scoring": scoring, "talisman": talisman_id})
			return true
		_log("log.capture_team_left", {
			"target": target.display_name(),
			"count": _alive(enemy_team).size(),
		})
		_announce_enemy_switch(target.display_name())
		_after_player_action()
		return true

	_log("log.capture_fail", {"target": enemy.display_name()})
	_after_player_action()
	return false


func player_flee() -> bool:
	if state != STATE_AWAITING or player == null or enemy == null:
		return false
	var speed_gap: float = player.stat("spd") - enemy.stat("spd")
	var chance: float = clampf(0.5 + speed_gap / 200.0, 0.15, 0.9)
	if _rng.randf() <= chance:
		_log("log.flee_success", {})
		_finish("fled")
		return true
	_log("log.flee_fail", {})
	_after_player_action()
	return false


## --- 回合推进 ---

func _after_player_action() -> void:
	hud_changed.emit()
	if not _ensure_player_standing():
		_log("log.all_down", {})
		_finish("lose")
		return
	_enemy_turn()
	if _handle_enemy_down():
		_finish("win")
		return
	if not _ensure_player_standing():
		_log("log.all_down", {})
		_finish("lose")
		return
	_end_of_round()


## 出战单位倒下时自动换下一只；全员倒下返回 false。
func _ensure_player_standing() -> bool:
	if player != null and not player.is_down():
		return true
	var fallen: String = player.display_name() if player != null else ""
	if player != null:
		_log("log.player_down", {"actor": fallen})
	for index: int in player_team.size():
		if not player_team[index].is_down():
			player_index = index
			_log("log.auto_switch", {"actor": fallen, "next": player.display_name()})
			hud_changed.emit()
			return true
	return false


## 敌方出战单位倒下：记经验、移除、换下一只；全灭返回 true。
func _handle_enemy_down() -> bool:
	var target: RefCounted = enemy
	if target == null or not target.is_down():
		return false
	_log("log.enemy_down", {"target": target.display_name()})
	defeated_ids.append(target.creature_id)
	earned_exp += CombatRules.exp_reward(target.level, int(target.data().get("rarity", 1)))
	_remove_active_enemy()
	if _enemy_all_down():
		_log("log.enemies_clear", {})
		return true
	_announce_enemy_switch(target.display_name())
	return false


func _announce_enemy_switch(fallen_name: String) -> void:
	if enemy == null:
		return
	_log("log.enemy_auto_switch", {"actor": fallen_name, "next": enemy.display_name()})


func _enemy_turn() -> void:
	if enemy == null or player == null:
		return
	# 1.21：受伤毕方每回合只有 50% 概率行动。
	if enemy.action_chance < 1.0 and _rng.randf() > enemy.action_chance:
		_log("log.enemy_hesitate", {"actor": enemy.display_name()})
		hud_changed.emit()
		return
	_log("log.turn_enemy", {"actor": enemy.display_name()})
	var profile_id: String = EnemyAI.resolve_profile(enemy, tier)
	var decision: Dictionary = EnemyAI.choose(enemy, player, profile_id, _rng)
	if str(decision.get("action", "")) == "skill":
		var skill: Dictionary = DataRegistry.get_skill(str(decision.get("skill", "")))
		var cost: int = int(skill.get("cost", {}).get("spirit", 0))
		if not skill.is_empty() and enemy_spirit >= cost:
			enemy_spirit -= cost
			_log("log.enemy_skill", {
				"actor": enemy.display_name(),
				"skill": tr(str(skill.get("name_key", ""))),
			})
			_resolve_skill(enemy, skill, _enemy_targets(skill))
			hud_changed.emit()
			return

	_log("log.enemy_attack", {"actor": enemy.display_name()})
	_resolve_attack(
		enemy, player, CombatRules.BASIC_ATTACK_POWER, _first_element(enemy),
		CombatRules.BASIC_ATTACK_ACCURACY
	)
	hud_changed.emit()


func _end_of_round() -> void:
	for unit: RefCounted in _alive(player_team) + _alive(enemy_team):
		var tick: Dictionary = unit.tick_damage("turn_end")
		if int(tick.get("damage", 0)) > 0:
			var status_ids: Array = tick.get("status_ids", [])
			var status_id: String = str(status_ids[0]) if not status_ids.is_empty() else ""
			_log("log.status_tick", {
				"target": unit.display_name(),
				"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
				"dmg": int(tick.get("damage", 0)),
			})
		if unit.hp <= 0 and unit.try_survive():
			_log("log.passive_survive", {"target": unit.display_name()})
	# 被动 on_turn_end：回血在单位内结算，回灵加到共享灵力池。
	for unit: RefCounted in _alive(player_team) + _alive(enemy_team):
		var passive: Dictionary = unit.passive_turn_end()
		var gain: int = int(passive.get("spirit", 0))
		if gain > 0:
			if player_team.has(unit):
				player_spirit = mini(player_spirit_max, player_spirit + gain)
			else:
				enemy_spirit = mini(enemy_spirit_max, enemy_spirit + gain)
	for unit: RefCounted in player_team + enemy_team:
		unit.advance_statuses()

	if _handle_enemy_down():
		_finish("win")
		return
	if not _ensure_player_standing():
		_log("log.all_down", {})
		_finish("lose")
		return

	turn_index += 1
	state = STATE_AWAITING
	_log("log.turn_player", {})
	state_changed.emit(state)
	hud_changed.emit()


## --- 招式结算 ---

func _resolve_skill(caster: RefCounted, skill: Dictionary, targets: Array) -> void:
	var mode: String = str(skill.get("target", "single"))
	var power: int = int(skill.get("power", 0))
	var element: String = str(skill.get("element", ""))
	var accuracy: int = int(skill.get("accuracy", 100))
	var hits: Array = targets
	if mode == "single":
		hits = [] if targets.is_empty() else [targets[0]]

	if power > 0:
		var crit: Dictionary = skill.get("crit", {})
		for target: RefCounted in hits:
			_resolve_attack(
				caster, target, power, element, accuracy,
				float(crit.get("chance", 0.0)),
				float(crit.get("mult", 0.0)),
				str(skill.get("category", "physical")),
			)
	# 1.21：治疗技能（青鸟·春生）按最大生命百分比回血；此前只写了数值没有结算。
	var heal_percent: float = float(skill.get("heal_percent", 0.0))
	if heal_percent > 0.0:
		for target: RefCounted in hits:
			if target == null or target.is_down():
				continue
			var heal: int = maxi(1, int(round(float(target.max_hp) * heal_percent / 100.0)))
			var actual: int = mini(heal, target.max_hp - target.hp)
			if actual <= 0:
				continue
			target.hp += actual
			_log("log.heal", {"target": target.display_name(), "hp": actual})
	for target: RefCounted in hits:
		if power > 0 and target.is_down():
			continue
		# 1.21：剧情重伤的毕方不挂灼烧。
		if caster.no_status:
			continue
		_apply_effects(caster, target, skill)
	hud_changed.emit()


func _resolve_attack(
	attacker: RefCounted,
	defender: RefCounted,
	power: int,
	element: String,
	accuracy: int,
	crit_chance: float = 0.0,
	crit_mult: float = 0.0,
	category: String = "physical"
) -> void:
	if power <= 0 or defender == null or defender.is_down():
		return
	var combat: Dictionary = DataRegistry.balance_section("combat")
	var hit_range: Array = combat.get("hit_clamp", [5, 100])
	var hit_chance: float = clampf(
		float(accuracy) - defender.evasion(),
		float(hit_range[0]),
		float(hit_range[1]),
	)
	if _rng.randf() * 100.0 > hit_chance:
		_log("log.miss", {"actor": attacker.display_name(), "target": defender.display_name()})
		return
	var damage: int
	var mult: float = 1.0
	if attacker.fixed_damage.x > 0:
		# 1.21：序章受伤毕方按剧情固定伤害 8–12，不走五行倍率。
		damage = _rng.randi_range(attacker.fixed_damage.x, attacker.fixed_damage.y)
	else:
		mult = CombatRules.element_multiplier([element], defender.element_keys())
		var roll: Dictionary = CombatRules.damage_roll(
			attacker.level, attacker.stat("atk"), defender.stat("def"), power, mult, defender.hp, _rng
		)
		damage = int(roll.get("damage", 1))
	# 暴击：基础 + 技能 + 被动 crit_percent - 守方暴击抗性，受上限约束。
	var chance: float = float(combat.get("crit_chance_base", 5.0)) + crit_chance \
		+ attacker.crit_chance_bonus() - defender.crit_resist()
	chance = clampf(chance, 0.0, float(combat.get("crit_chance_cap", 60.0)))
	if attacker.no_crit:
		chance = 0.0
	var is_crit: bool = _rng.randf() * 100.0 < chance
	if is_crit:
		var ratio: float = crit_mult if crit_mult > 0.0 else float(combat.get("crit_mult_default", 1.5))
		ratio = minf(ratio, float(combat.get("crit_mult_cap", 3.0)))
		damage = maxi(1, int(round(float(damage) * ratio)))
	# 被动：攻方 on_hit（额外伤害 / 破盾 / 附带状态），守方 on_damaged（减伤 / 反伤）。
	var offense: Dictionary = {"damage": damage, "statuses": []}
	if not attacker.no_status:
		offense = attacker.passive_on_hit(damage, defender, category, _rng)
	damage = int(offense.get("damage", damage))
	var guard: Dictionary = defender.passive_on_damaged(damage, category)
	damage = int(guard.get("damage", damage))
	defender.hp = maxi(0, defender.hp - damage)
	if defender.hp <= 0 and defender.try_survive():
		_log("log.passive_survive", {"target": defender.display_name()})
	var reflect: int = int(guard.get("reflect", 0))
	if reflect > 0 and not attacker.is_down():
		var reflect_cap: float = float(combat.get("reflect_cap", 0.5))
		reflect = mini(reflect, maxi(1, int(round(float(damage) * reflect_cap))))
		attacker.hp = maxi(0, attacker.hp - reflect)
	_log("log.damage", {
		"actor": attacker.display_name(),
		"target": defender.display_name(),
		"dmg": damage,
	})
	if is_crit:
		_log("log.crit", {"target": defender.display_name(), "dmg": damage})
	if mult > 1.05:
		_log("log.element_strong", {})
	elif mult < 0.95:
		_log("log.element_weak", {})
	for status: Dictionary in offense.get("statuses", []):
		var status_id: String = str(status.get("id", ""))
		if status_id.is_empty() or defender.is_down():
			continue
		if defender.add_status(status_id, int(status.get("turns", 1)), _rng):
			_log("log.status_added", {
				"target": defender.display_name(),
				"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
			})
	if defender.is_down():
		_trigger_faint_passives(attacker, defender)


## 倒下触发：亡语伤害（fire_ash）与追击（metal_pursuit），最多递归两层。
func _trigger_faint_passives(attacker: RefCounted, defender: RefCounted) -> void:
	var on_faint: Dictionary = defender.passive_on_faint()
	var death_damage: float = float(on_faint.get("death_damage", 0.0))
	if death_damage > 0.0 and attacker != null and not attacker.is_down():
		var damage: int = maxi(1, int(round(float(defender.max_hp) * death_damage / 100.0)))
		attacker.hp = maxi(0, attacker.hp - damage)
		_log("log.damage", {
			"actor": defender.display_name(),
			"target": attacker.display_name(),
			"dmg": damage,
		})
		if attacker.hp <= 0 and attacker.try_survive():
			_log("log.passive_survive", {"target": attacker.display_name()})
	var extra_attack: int = int(attacker.passive_on_faint().get("extra_attack", 0)) if attacker != null else 0
	if extra_attack <= 0 or attacker.is_down() or _pursuit_depth >= 2:
		return
	var next_target: RefCounted = _next_opponent(attacker)
	if next_target == null:
		return
	_pursuit_depth += 1
	_resolve_attack(
		attacker, next_target, CombatRules.BASIC_ATTACK_POWER, _first_element(attacker),
		CombatRules.BASIC_ATTACK_ACCURACY
	)
	_pursuit_depth -= 1


func _next_opponent(unit: RefCounted) -> RefCounted:
	var pool: Array = enemy_team if player_team.has(unit) else player_team
	for candidate: RefCounted in pool:
		if not candidate.is_down():
			return candidate
	return null


## 技能附加效果：状态与驱散。命中/概率都走 rng，界面只读结果。
func _apply_effects(_caster: RefCounted, target: RefCounted, skill: Dictionary) -> void:
	for effect: Dictionary in skill.get("effects", []):
		if _rng.randf() * 100.0 >= float(effect.get("chance", 100)):
			continue
		match str(effect.get("type", "")):
			"status":
				var status_id: String = str(effect.get("id", ""))
				if target.add_status(status_id, int(effect.get("turns", 1)), _rng):
					_log("log.status_added", {
						"target": target.display_name(),
						"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
					})
			"dispel":
				var removed: Array = target.dispel(effect.get("tags", []))
				if removed.is_empty():
					_log("log.dispel_none", {"target": target.display_name()})
				for status_id: String in removed:
					_log("log.dispel", {
						"target": target.display_name(),
						"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
					})
	hud_changed.emit()


## --- 工具 ---

func _player_targets(skill: Dictionary) -> Array:
	match str(skill.get("target", "single")):
		"self":
			return [player]
		"all_enemies":
			return _alive(enemy_team)
		"all_allies":
			return _alive(player_team)
		_:
			return [] if enemy == null else [enemy]


func _enemy_targets(skill: Dictionary) -> Array:
	match str(skill.get("target", "single")):
		"self":
			return [enemy]
		"all_enemies":
			return _alive(player_team)
		"all_allies":
			return _alive(enemy_team)
		_:
			return [] if player == null else [player]


func _remove_active_enemy() -> void:
	if enemy_index >= 0 and enemy_index < enemy_team.size():
		enemy_team.remove_at(enemy_index)
	if enemy_index >= enemy_team.size():
		enemy_index = enemy_team.size() - 1
	for index: int in enemy_team.size():
		if not enemy_team[index].is_down():
			enemy_index = index
			break


func _enemy_all_down() -> bool:
	return _alive(enemy_team).is_empty()


func _alive(team: Array) -> Array:
	var result: Array = []
	for unit: RefCounted in team:
		if not unit.is_down():
			result.append(unit)
	return result


func _pool_max(team: Array) -> int:
	var total: int = 0
	for unit: RefCounted in team:
		total += unit.max_spirit
	return total


func _normalize_team(value: Variant) -> Array:
	var result: Array = []
	if typeof(value) == TYPE_ARRAY:
		for unit: Variant in value:
			if unit != null:
				result.append(unit)
	elif value != null:
		result.append(value)
	if result.size() > MAX_PARTY:
		result = result.slice(0, MAX_PARTY)
	return result


func _first_element(unit: RefCounted) -> String:
	var elements: Array = unit.element_keys()
	return str(elements[0]) if not elements.is_empty() else ""


func _finish(outcome: String, extra: Dictionary = {}) -> void:
	if state == STATE_FINISHED:
		return
	state = STATE_FINISHED
	var exp_value: int = earned_exp if (outcome == "win" or outcome == "captured") else 0
	last_result = {
		"outcome": outcome,
		"player": player.creature_id if player != null else "",
		"player_level": player.level if player != null else 1,
		"enemy": _enemy_order[0] if not _enemy_order.is_empty() else "",
		"enemy_level": enemy.level if enemy != null else 1,
		"enemy_levels": _enemy_levels.duplicate(),
		"enemies": _enemy_order.duplicate(),
		"captured": captured_ids.duplicate(),
		"defeated": defeated_ids.duplicate(),
		"exp": exp_value,
		"caught": not captured_ids.is_empty(),
		"turns": turn_index,
	}
	for key: String in extra:
		last_result[key] = extra[key]
	state_changed.emit(state)
	hud_changed.emit()
	battle_finished.emit(last_result)


func _log(key: String, args: Dictionary = {}) -> void:
	var resolved: Dictionary = {}
	for arg_key: String in args:
		resolved[arg_key] = _wild_label(str(args[arg_key]))
	var text: String = tr(key)
	if not resolved.is_empty():
		text = text.format(resolved)
	log_line.emit(text)


## 同种对同种时给敌方名字加“野生”前缀，伤害行也要能分清谁是谁。
func _wild_label(display: String) -> String:
	if display.is_empty():
		return display
	for enemy_unit: RefCounted in enemy_team:
		if str(enemy_unit.display_name()) != display:
			continue
		for ally: RefCounted in player_team:
			if str(ally.creature_id) == str(enemy_unit.creature_id):
				return tr("ui.battle.wild_prefix").format({"name": display})
	return display
