extends Node
## 回合制战斗控制器：只推进规则与状态，界面通过信号订阅。
## 一只出战、一只敌方（后续扩多只）；指令为攻击 / 技能 / 画符 / 遁走。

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

var player: RefCounted
var enemy: RefCounted
var state: String = STATE_IDLE
var turn_index: int = 0
var last_result: Dictionary = {}
var last_capture_chance: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(player_unit: RefCounted, enemy_unit: RefCounted, seed_value: int = 0) -> void:
	player = player_unit
	enemy = enemy_unit
	_rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	turn_index = 1
	state = STATE_AWAITING
	last_result = {}
	last_capture_chance = 0.0


func begin() -> void:
	if player == null or enemy == null:
		return
	_log("log.battle_start", {"enemy": enemy.display_name(), "lv": enemy.level})
	_log("log.turn_player", {})
	state_changed.emit(state)
	hud_changed.emit()


## --- 玩家指令 ---

func player_attack() -> bool:
	if state != STATE_AWAITING:
		return false
	var element: String = str(player.element_keys()[0]) if not player.element_keys().is_empty() else ""
	_log("log.player_attack", {"actor": player.display_name()})
	_resolve_attack(
		player, enemy, CombatRules.BASIC_ATTACK_POWER, element, CombatRules.BASIC_ATTACK_ACCURACY
	)
	_after_player_action()
	return true


func player_skill(skill_id: String) -> bool:
	if state != STATE_AWAITING:
		return false
	if not player.skill_ids().has(skill_id):
		return false
	var skill: Dictionary = DataRegistry.get_skill(skill_id)
	if skill.is_empty():
		return false
	var cost: int = int(skill.get("cost", {}).get("spirit", 0))
	if player.spirit < cost:
		_log("log.spirit_low", {"actor": player.display_name()})
		hud_changed.emit()
		return false

	player.spirit -= cost
	_log("log.use_skill", {
		"actor": player.display_name(),
		"skill": tr(str(skill.get("name_key", skill_id))),
		"cost": cost,
	})
	var target_id: String = str(skill.get("target", "single"))
	if target_id == "self":
		_apply_effects(player, player, skill)
	else:
		_resolve_attack(
			player, enemy, int(skill.get("power", 0)), str(skill.get("element", "")),
			int(skill.get("accuracy", 100))
		)
		if not enemy.is_down():
			_apply_effects(player, enemy, skill)
	_after_player_action()
	return true


## 画符捕捉：scoring 来自 rules/talisman_scoring.gd。符纸在尝试时消耗。
func player_capture(scoring: Dictionary, talisman_id: String) -> bool:
	if state != STATE_AWAITING:
		return false
	var talisman: Dictionary = DataRegistry.get_talisman(talisman_id)
	if talisman.is_empty():
		return false
	if int(GameState.talismans.get(talisman_id, 0)) <= 0:
		_log("log.no_talisman", {})
		return false

	GameState.consume_talisman(talisman_id, 1)
	hud_changed.emit()

	if not bool(scoring.get("success", false)):
		_log("log.draw_fail", {"target": enemy.display_name()})
		_after_player_action()
		return false

	_log("log.draw_quality", {
		"coverage": int(round(float(scoring.get("coverage", 0.0)) * 100.0)),
		"order": int(round(float(scoring.get("stroke_order_score", 0.0)) * 100.0)),
		"quality": int(round(float(scoring.get("quality", 0.0)) * 100.0)),
	})

	var info: Dictionary = CombatRules.capture_chance(
		enemy.data(), enemy.hp, enemy.max_hp, enemy.status_count(), talisman,
		float(scoring.get("quality", 0.0))
	)
	last_capture_chance = float(info.get("chance", 0.0))
	_log("log.capture_attempt", {
		"target": enemy.display_name(),
		"pct": int(round(last_capture_chance * 100.0)),
	})
	if _rng.randf() <= last_capture_chance:
		_log("log.capture_success", {"target": enemy.display_name()})
		_finish("captured", {"scoring": scoring, "talisman": talisman_id})
		return true

	_log("log.capture_fail", {"target": enemy.display_name()})
	_after_player_action()
	return false


func player_flee() -> bool:
	if state != STATE_AWAITING:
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
	if enemy.is_down():
		_log("log.enemy_down", {"target": enemy.display_name()})
		_finish("win")
		return
	_enemy_turn()
	if player.is_down():
		_log("log.player_down", {"actor": player.display_name()})
		_finish("lose")
		return
	_end_of_round()


func _enemy_turn() -> void:
	_log("log.turn_enemy", {"actor": enemy.display_name()})
	var profile_id: String = str(enemy.data().get("ai_profile", "ai.aggressive"))
	var decision: Dictionary = EnemyAI.choose(enemy, player, profile_id, _rng)
	if str(decision.get("action", "")) == "skill":
		var skill: Dictionary = DataRegistry.get_skill(str(decision.get("skill", "")))
		var cost: int = int(skill.get("cost", {}).get("spirit", 0))
		if not skill.is_empty() and enemy.spirit >= cost:
			enemy.spirit -= cost
			_log("log.enemy_skill", {
				"actor": enemy.display_name(),
				"skill": tr(str(skill.get("name_key", ""))),
			})
			if str(skill.get("target", "single")) == "self":
				_apply_effects(enemy, enemy, skill)
			else:
				_resolve_attack(
					enemy, player, int(skill.get("power", 0)), str(skill.get("element", "")),
					int(skill.get("accuracy", 100))
				)
				if not player.is_down():
					_apply_effects(enemy, player, skill)
			hud_changed.emit()
			return

	var element: String = str(enemy.element_keys()[0]) if not enemy.element_keys().is_empty() else ""
	_log("log.enemy_attack", {"actor": enemy.display_name()})
	_resolve_attack(
		enemy, player, CombatRules.BASIC_ATTACK_POWER, element, CombatRules.BASIC_ATTACK_ACCURACY
	)
	hud_changed.emit()


func _resolve_attack(
	attacker: RefCounted,
	defender: RefCounted,
	power: int,
	element: String,
	accuracy: int
) -> void:
	if power <= 0 or defender.is_down():
		return
	if _rng.randf() * 100.0 > float(accuracy):
		_log("log.miss", {"actor": attacker.display_name(), "target": defender.display_name()})
		return
	var mult: float = CombatRules.element_multiplier([element], defender.element_keys())
	var roll: Dictionary = CombatRules.damage_roll(
		attacker.level, attacker.stat("atk"), defender.stat("def"), power, mult, defender.hp, _rng
	)
	var damage: int = int(roll.get("damage", 1))
	defender.hp = maxi(0, defender.hp - damage)
	_log("log.damage", {
		"actor": attacker.display_name(),
		"target": defender.display_name(),
		"dmg": damage,
	})
	if mult > 1.05:
		_log("log.element_strong", {})
	elif mult < 0.95:
		_log("log.element_weak", {})


func _apply_effects(attacker: RefCounted, defender: RefCounted, skill: Dictionary) -> void:
	for effect: Dictionary in skill.get("effects", []):
		if str(effect.get("type", "")) != "status":
			continue
		if _rng.randf() * 100.0 >= float(effect.get("chance", 100)):
			continue
		var status_id: String = str(effect.get("id", ""))
		if defender.add_status(status_id, int(effect.get("turns", 1))):
			_log("log.status_added", {
				"target": defender.display_name(),
				"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
			})
	hud_changed.emit()


func _end_of_round() -> void:
	for unit: RefCounted in [player, enemy]:
		if unit.is_down():
			continue
		var tick: Dictionary = unit.tick_damage("turn_end")
		if int(tick.get("damage", 0)) > 0:
			var status_id: String = str(tick.get("status_ids", [""])[0])
			_log("log.status_tick", {
				"target": unit.display_name(),
				"status": tr(str(DataRegistry.get_status(status_id).get("name_key", status_id))),
				"dmg": int(tick.get("damage", 0)),
			})
		unit.advance_statuses()

	if enemy.is_down():
		_log("log.enemy_down", {"target": enemy.display_name()})
		_finish("win")
		return
	if player.is_down():
		_log("log.player_down", {"actor": player.display_name()})
		_finish("lose")
		return

	turn_index += 1
	state = STATE_AWAITING
	_log("log.turn_player", {})
	state_changed.emit(state)
	hud_changed.emit()


func _finish(outcome: String, extra: Dictionary = {}) -> void:
	if state == STATE_FINISHED:
		return
	state = STATE_FINISHED
	var exp_value: int = 0
	if outcome == "win" or outcome == "captured":
		exp_value = CombatRules.exp_reward(enemy.level, int(enemy.data().get("rarity", 1)))
	last_result = {
		"outcome": outcome,
		"player": player.creature_id,
		"player_level": player.level,
		"enemy": enemy.creature_id,
		"enemy_level": enemy.level,
		"exp": exp_value,
		"caught": outcome == "captured",
	}
	for key: String in extra:
		last_result[key] = extra[key]
	state_changed.emit(state)
	hud_changed.emit()
	battle_finished.emit(last_result)


func _log(key: String, args: Dictionary = {}) -> void:
	var text: String = tr(key)
	if not args.is_empty():
		text = text.format(args)
	log_line.emit(text)
