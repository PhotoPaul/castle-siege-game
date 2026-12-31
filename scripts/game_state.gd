class_name GameState
extends Node

signal state_changed
signal visibility_updated
signal floating_text(x: int, y: int, text: String, kind: String)
signal attack_played(attacker_id: String, attacker_cls: String, from_pos: Vector2i, to_pos: Vector2i, shot_mode: String)
signal oil_poured
signal unit_focused(x: int, y: int)
signal event_message(title: String, body: String)
signal log_added(entry: String)
signal battle_ended(result: String, turns: int)

var role: String = "attacker" # "attacker" or "defender"
var difficulty: String = "knight" # "squire", "knight", "warlord"
var phase: String = "menu" # "menu", "player", "enemy", "won", "lost"
var turn: int = 1
var weather: String = "clear" # "clear", "rain", "fog"
var wind: String = "E"
var is_night: bool = false
var gate_hp: int = 30
var max_gate_hp: int = 30
var keep_hp: int = 24
var max_keep_hp: int = 24
var supply_wagon: int = 18
var castle_stores: int = 20

var units: Array = []
var selected_unit_id: String = ""
var pending_attack_target_id: String = ""
var reachable: Dictionary = {}
var reachable_costs: Dictionary = {}
var attack_targets: Array = []
var heal_targets: Array = []
var battle_log: Array[String] = []

var destroyed_walls: Dictionary = {}
var burning: Dictionary = {}
var ladders: Dictionary = {}
var arrow_piles: Dictionary = {} # "x,y" -> int arrows

# Fog of war: currently visible tiles + frozen last-known snapshots of discovered tiles
var visible_tiles: Dictionary = {}
var discovered: Dictionary = {} # "x,y" -> {"destroyed": bool, "burning": bool, "has_ladder": bool, "gate_hp": int}

var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()

func human_faction() -> String:
	return "player" if role == "attacker" else "enemy"

func ai_faction() -> String:
	return "enemy" if role == "attacker" else "player"

func add_log(msg: String) -> void:
	var line := "[T%d] %s" % [turn, msg]
	battle_log.append(line)
	if battle_log.size() > 80:
		battle_log.pop_front()
	emit_signal("log_added", line)

func get_pending_target() -> Variant:
	if pending_attack_target_id == "":
		return null
	for u in units:
		if u.id == pending_attack_target_id and u.hp > 0:
			return u
	return null

func confirm_pending_attack() -> void:
	var sel = get_selected_unit()
	var pid := pending_attack_target_id
	var tgt = get_pending_target()
	pending_attack_target_id = ""
	if sel != null and pid == "__GATE__":
		if sel.cls == "ram":
			ram_gate_selected()
		else:
			_catapult_attack_gate(sel, GameLogic.get_gate_tiles()[0])
	elif sel != null and tgt != null:
		_perform_attack(sel, tgt)
	else:
		emit_signal("state_changed")

func cancel_pending_attack() -> void:
	pending_attack_target_id = ""
	emit_signal("state_changed")

func start_battle(p_role: String, p_difficulty: String) -> void:
	role = p_role
	difficulty = p_difficulty
	phase = "player"
	turn = 1
	weather = "clear"
	wind = GameLogic.WINDS[rng.randi_range(0, 3)]
	is_night = false
	gate_hp = 30
	max_gate_hp = 30
	keep_hp = 24
	max_keep_hp = 24
	supply_wagon = 18
	castle_stores = 20
	destroyed_walls.clear()
	burning.clear()
	ladders.clear()
	discovered.clear()
	visible_tiles.clear()
	selected_unit_id = ""
	reachable.clear()
	attack_targets.clear()
	units = GameLogic.create_initial_units(difficulty)
	# Pre-discover each side's territory up to and including the castle wall (row 4)
	# Fog of war remains active: enemies & live changes stay hidden until sighted.
	var y_start := 4 if role == "attacker" else 0
	var y_end := GameLogic.ROWS if role == "attacker" else 5
	for y in range(y_start, y_end):
		for x in range(GameLogic.COLS):
			discovered[GameLogic.tile_key(x, y)] = {
				"destroyed": false,
				"burning": false,
				"has_ladder": false,
				"gate_hp": max_gate_hp,
			}
	_recompute_visibility()
	emit_signal("event_message", "Battle Begins", "Command the %s (%s). Use LOS to scout the field." % [role, difficulty.capitalize()])
	emit_signal("state_changed")

func get_selected_unit() -> Variant:
	if selected_unit_id == "":
		return null
	for u in units:
		if u.id == selected_unit_id and u.hp > 0:
			return u
	return null

func _recompute_visibility() -> void:
	visible_tiles = GameLogic.compute_visibility(units, human_faction(), destroyed_walls, burning, weather, is_night)
	for k in visible_tiles:
		discovered[k] = {
			"destroyed": destroyed_walls.has(k),
			"burning": burning.has(k),
			"has_ladder": ladders.has(k),
			"ladder_rot": float(ladders.get(k, 0.0)),
			"gate_hp": gate_hp,
		}
	emit_signal("visibility_updated")

func tile_visibility(x: int, y: int) -> String:
	var k := GameLogic.tile_key(x, y)
	if visible_tiles.has(k):
		return "visible"
	if discovered.has(k):
		return "discovered"
	return "unexplored"

func tile_snapshot(x: int, y: int) -> Dictionary:
	var k := GameLogic.tile_key(x, y)
	if discovered.has(k):
		return discovered[k]
	return {"destroyed": false, "burning": false, "has_ladder": false, "gate_hp": max_gate_hp}

func is_unit_visible_to_human(unit: Dictionary) -> bool:
	if unit.faction == human_faction():
		return true
	return visible_tiles.has(GameLogic.tile_key(unit.x, unit.y))

func select_tile(x: int, y: int) -> void:
	if phase != "player":
		return
	var clicked_unit = GameLogic.unit_at(units, x, y)
	var sel = get_selected_unit()
	var k := GameLogic.tile_key(x, y)

	# Medic heal: clicking an adjacent injured friendly unit heals them
	if sel != null and sel.cls == "medic" and not sel.acted and sel.bandages > 0 and clicked_unit != null and clicked_unit.faction == human_faction() and clicked_unit.id != sel.id:
		for ht in heal_targets:
			if ht.id == clicked_unit.id:
				emit_signal("attack_played", sel.id, sel.cls, Vector2i(sel.x, sel.y), Vector2i(clicked_unit.x, clicked_unit.y), "heal")
				sel.bandages -= 1
				clicked_unit.hp = min(clicked_unit.max_hp, clicked_unit.hp + 10)
				clicked_unit.bleeding = false
				sel.acted = true
				emit_signal("floating_text", clicked_unit.x, clicked_unit.y, "+10 HP", "heal")
				add_log("%s heals %s (+10 HP)." % [sel.name, clicked_unit.name])
				_refresh_selection_overlays()
				emit_signal("state_changed")
				return

	# Ram gate OR catapult bombard gate directly by clicking a gate tile
	if sel != null and not sel.acted and gate_hp > 0 and GameLogic.is_gate_tile(x, y):
		var gdist := GameLogic.manhattan(Vector2i(sel.x, sel.y), Vector2i(x, y))
		if sel.cls == "ram" and gdist == 1:
			if pending_attack_target_id == "__GATE__":
				pending_attack_target_id = ""
				ram_gate_selected()
			else:
				pending_attack_target_id = "__GATE__"
				emit_signal("state_changed")
			return
		if sel.cls == "catapult" and sel.ammo != 0 and gdist >= sel.min_range and gdist <= sel.max_range:
			if pending_attack_target_id == "__GATE__":
				pending_attack_target_id = ""
				_catapult_attack_gate(sel, Vector2i(x, y))
			else:
				pending_attack_target_id = "__GATE__"
				emit_signal("state_changed")
			return

	# Attack: first tap opens combat forecast; tapping same target again confirms
	if sel != null and clicked_unit != null and clicked_unit.faction == ai_faction():
		for t in attack_targets:
			if t.id == clicked_unit.id:
				if pending_attack_target_id == clicked_unit.id:
					pending_attack_target_id = ""
					_perform_attack(sel, clicked_unit)
				else:
					pending_attack_target_id = clicked_unit.id
					emit_signal("state_changed")
				return

	# Breach the Keep directly by clicking a Keep tile (catapult in range, ram adjacent, or regular unit adjacent)
	if sel != null and not sel.acted and sel.faction == "player" and keep_hp > 0 and GameLogic.is_keep_tile(x, y):
		var kdist := GameLogic.manhattan(Vector2i(sel.x, sel.y), Vector2i(x, y))
		if sel.cls == "catapult" and sel.ammo != 0 and kdist >= sel.min_range and kdist <= sel.max_range:
			_catapult_attack_keep(sel, Vector2i(x, y))
			return
		if sel.cls == "ram" and kdist == 1:
			_attack_keep(sel, Vector2i(x, y))
			return
		if kdist == 1 and sel.cls != "catapult" and sel.cls != "archer" and not ladders.has(GameLogic.tile_key(x, y)):
			_attack_keep(sel, Vector2i(x, y))
			return

	# Move if clicking a reachable tile (spend actual BFS path cost shown on the tile)
	if sel != null and reachable.has(k):
		var world_dist: float = Vector2(x - sel.x, y - sel.y).length() * 1.2
		var move_dur: float = clamp(world_dist / (1.15 if sel.cls == "ram" else 2.2), 0.95 if sel.cls == "ram" else 0.48, 4.2 if sel.cls == "ram" else 2.4)
		var cost: int = max(1, int(reachable_costs.get(k, GameLogic.manhattan(Vector2i(sel.x, sel.y), Vector2i(x, y)))))
		var is_march: bool = cost > int(sel.mov_left)
		var start_x: int = sel.x
		var start_y: int = sel.y
		var seen_before: Dictionary = {}
		for eu in units:
			if eu.hp > 0 and eu.faction != human_faction() and is_unit_visible_to_human(eu):
				seen_before[eu.id] = true
		var final_x: int = x
		var final_y: int = y
		var interrupted := false
		var spent_cost: int = cost
		# Step along path for multi-tile moves and halt if a hidden enemy enters line of sight
		var mdist := GameLogic.manhattan(Vector2i(start_x, start_y), Vector2i(x, y))
		if mdist >= 2:
			var cx: int = start_x
			var cy: int = start_y
			var steps_taken := 0
			var prev_x: int = start_x
			var prev_y: int = start_y
			while (cx != x or cy != y) and steps_taken < 32:
				if cx != x:
					cx += 1 if x > cx else -1
				elif cy != y:
					cy += 1 if y > cy else -1
				var occ = GameLogic.unit_at(units, cx, cy)
				if occ != null and occ.faction != sel.faction:
					# Never step onto or stop on an enemy unit's tile
					final_x = prev_x
					final_y = prev_y
					interrupted = true
					spent_cost = mini(cost, steps_taken)
					break
				steps_taken += 1
				prev_x = cx
				prev_y = cy
				sel.x = cx
				sel.y = cy
				_recompute_visibility()
				var spotted := false
				for eu in units:
					if eu.hp > 0 and eu.faction != human_faction() and not seen_before.has(eu.id) and is_unit_visible_to_human(eu):
						spotted = true
						break
				if spotted and (cx != x or cy != y):
					final_x = cx
					final_y = cy
					interrupted = true
					spent_cost = mini(cost, steps_taken)
					break
		sel.x = final_x
		sel.y = final_y
		if interrupted:
			sel.mov_left = max(0, sel.mov_left - spent_cost)
			sel.acted = false
			emit_signal("floating_text", final_x, final_y, "SPOTTED!", "warn")
			add_log("%s stops — enemy spotted!" % sel.name)
		elif is_march:
			sel.mov_left = 0
			sel.acted = true
			emit_signal("floating_text", final_x, final_y, "MARCH", "buff")
		else:
			sel.mov_left = max(0, sel.mov_left - cost)
		sel.stamina = max(0, sel.stamina - 4 * cost)
		sel.braced = false
		# Loot arrow pile if standing on one
		var mk := GameLogic.tile_key(x, y)
		if sel.cls == "archer" and arrow_piles.has(mk):
			var gained: int = min(int(arrow_piles[mk]), sel.max_ammo - sel.ammo)
			if gained > 0:
				sel.ammo += gained
				arrow_piles.erase(mk)
				emit_signal("floating_text", x, y, "+%d ARROWS" % gained, "buff")
				add_log("%s loots %d arrows." % [sel.name, gained])
		# Forage villages / wheat fields
		var tch := GameLogic.terrain_char(x, y, destroyed_walls)
		if (tch == "v" or tch == "F") and rng.randi_range(1, 100) <= 35:
			if sel.faction == "player":
				supply_wagon += 2
			else:
				castle_stores += 2
			emit_signal("floating_text", x, y, "FORAGE +2", "heal")
			add_log("%s forages supplies (+2)." % sel.name)
		_recompute_visibility()
		_refresh_selection_overlays()
		_check_victory()
		if sel.mov_left <= 0 and not sel.acted:
			_check_auto_finish(sel, move_dur + 0.30)
		emit_signal("state_changed")
		return

	# Select friendly unit
	if clicked_unit != null and clicked_unit.faction == human_faction():
		selected_unit_id = clicked_unit.id
		_refresh_selection_overlays()
		emit_signal("state_changed")
	else:
		selected_unit_id = ""
		reachable.clear()
		attack_targets.clear()
		emit_signal("state_changed")

func _refresh_selection_overlays() -> void:
	reachable.clear()
	reachable_costs.clear()
	attack_targets.clear()
	heal_targets.clear()
	var sel = get_selected_unit()
	if sel == null or sel.faction != human_faction() or sel.acted:
		return
	reachable_costs = GameLogic.reachable_costs(sel, units, destroyed_walls, ladders, gate_hp, sel.mov_left + sel.mov)
	reachable.clear()
	for rk in reachable_costs.keys():
		reachable[rk] = true
	attack_targets = GameLogic.targets_from(sel, units, destroyed_walls, burning, ladders, keep_hp).filter(func(t): return is_unit_visible_to_human(t))
	if sel.cls == "medic" and sel.bandages > 0:
		for u in units:
			if u.hp > 0 and u.faction == human_faction() and u.id != sel.id:
				if (u.hp < u.max_hp or u.bleeding) and GameLogic.manhattan(Vector2i(sel.x, sel.y), Vector2i(u.x, u.y)) == 1:
					heal_targets.append(u)

func _catapult_attack_gate(attacker: Dictionary, gate_pos: Vector2i) -> void:
	attacker.acted = true
	var mode: String = attacker.shot_mode
	if int(attacker.ammo_types.get(mode, 0)) > 0:
		attacker.ammo_types[mode] = int(attacker.ammo_types[mode]) - 1
	attacker.ammo = int(attacker.ammo_types.get(mode, 0))
	emit_signal("attack_played", attacker.id, attacker.cls, Vector2i(attacker.x, attacker.y), gate_pos, mode)
	emit_signal("state_changed")
	await get_tree().create_timer(get_action_impact_delay("catapult", GameLogic.manhattan(Vector2i(attacker.x, attacker.y), gate_pos), mode)).timeout
	var dmg: int = (12 + rng.randi_range(0, 4)) if mode == "boulder" else (4 if mode == "scatter" else 6)
	gate_hp = max(0, gate_hp - dmg)
	emit_signal("floating_text", gate_pos.x, gate_pos.y, "GATE -%d" % dmg, "crit")
	add_log("%s [%s] hits the gate for %d (%d/%d left)!" % [attacker.name, mode.capitalize(), dmg, gate_hp, max_gate_hp])
	if mode == "fire":
		burning[GameLogic.tile_key(gate_pos.x, gate_pos.y)] = 3
		emit_signal("floating_text", gate_pos.x, gate_pos.y, "FIRE!", "fire")
	if gate_hp <= 0:
		emit_signal("event_message", "Gate Breached!", "The castle gate has been smashed open!")
		add_log("The castle gate is BREACHED!")
	_recompute_visibility()
	_refresh_selection_overlays()
	emit_signal("state_changed")

func _attack_keep(attacker: Dictionary, keep_pos: Vector2i) -> void:
	attacker.acted = true
	attacker.mov_left = 0
	var dmg: int = (12 + rng.randi_range(0, 4)) if attacker.cls == "ram" else max(4, int(attacker.atk) - 2 + rng.randi_range(0, 2))
	keep_hp = max(0, keep_hp - dmg)
	emit_signal("attack_played", attacker.id, attacker.cls, Vector2i(attacker.x, attacker.y), keep_pos, "melee")
	emit_signal("floating_text", keep_pos.x, keep_pos.y, "KEEP -%d" % dmg, "crit")
	add_log("%s strikes the Keep for %d (%d/%d left)!" % [attacker.name, dmg, keep_hp, max_keep_hp])
	if keep_hp <= 0:
		emit_signal("event_message", "Keep Breached!", "The Keep doors have been smashed open!")
		add_log("The Keep is BREACHED!")
	_recompute_visibility()
	_refresh_selection_overlays()
	emit_signal("state_changed")

func _catapult_attack_keep(attacker: Dictionary, keep_pos: Vector2i) -> void:
	attacker.acted = true
	var mode: String = attacker.shot_mode
	if int(attacker.ammo_types.get(mode, 0)) > 0:
		attacker.ammo_types[mode] = int(attacker.ammo_types[mode]) - 1
	attacker.ammo = int(attacker.ammo_types.get(mode, 0))
	emit_signal("attack_played", attacker.id, attacker.cls, Vector2i(attacker.x, attacker.y), keep_pos, mode)
	emit_signal("state_changed")
	await get_tree().create_timer(get_action_impact_delay("catapult", GameLogic.manhattan(Vector2i(attacker.x, attacker.y), keep_pos), mode)).timeout
	var dmg: int = (12 + rng.randi_range(0, 4)) if mode == "boulder" else (4 if mode == "scatter" else 6)
	keep_hp = max(0, keep_hp - dmg)
	emit_signal("floating_text", keep_pos.x, keep_pos.y, "KEEP -%d" % dmg, "crit")
	add_log("%s [%s] hits the Keep for %d (%d/%d left)!" % [attacker.name, mode.capitalize(), dmg, keep_hp, max_keep_hp])
	if mode == "fire":
		burning[GameLogic.tile_key(keep_pos.x, keep_pos.y)] = 3
		emit_signal("floating_text", keep_pos.x, keep_pos.y, "FIRE!", "fire")
	if keep_hp <= 0:
		emit_signal("event_message", "Keep Breached!", "The Keep doors have been smashed open!")
		add_log("The Keep is BREACHED!")
	_recompute_visibility()
	_refresh_selection_overlays()
	emit_signal("state_changed")

func cycle_ready_unit(dir: int) -> Variant:
	var ready_units: Array = []
	for u in units:
		if u.hp > 0 and u.faction == human_faction() and not u.acted and not u.routed:
			ready_units.append(u)
	if ready_units.is_empty():
		return null
	var idx := -1
	for i in range(ready_units.size()):
		if ready_units[i].id == selected_unit_id:
			idx = i
			break
	var next_idx := (idx + dir) % ready_units.size()
	if next_idx < 0:
		next_idx += ready_units.size()
	var chosen = ready_units[next_idx]
	selected_unit_id = chosen.id
	pending_attack_target_id = ""
	_refresh_selection_overlays()
	emit_signal("state_changed")
	return chosen

func _perform_attack(attacker: Dictionary, defender: Dictionary) -> void:
	var dist := GameLogic.manhattan(Vector2i(attacker.x, attacker.y), Vector2i(defender.x, defender.y))
	var delay := 0.24
	attacker.acted = true
	var shot_mode: String = attacker.shot_mode if attacker.cls == "catapult" else ""
	delay = get_action_impact_delay(attacker.cls, dist, shot_mode)
	if attacker.cls == "catapult" and int(attacker.ammo_types.get(shot_mode, 0)) > 0:
		attacker.ammo_types[shot_mode] = int(attacker.ammo_types[shot_mode]) - 1
		attacker.ammo = int(attacker.ammo_types[shot_mode])
	emit_signal("attack_played", attacker.id, attacker.cls, Vector2i(attacker.x, attacker.y), Vector2i(defender.x, defender.y), shot_mode)
	emit_signal("state_changed")
	await get_tree().create_timer(delay).timeout
	var res := GameLogic.resolve_attack(attacker, defender, destroyed_walls, weather, is_night, rng)
	emit_signal("floating_text", defender.x, defender.y, res.text, res.kind)
	add_log("%s -> %s: %s" % [attacker.name, defender.name, res.text])
	if attacker.cls == "catapult":
		if shot_mode == "scatter":
			for other in units:
				if other.hp > 0 and other.id != defender.id and GameLogic.manhattan(Vector2i(other.x, other.y), Vector2i(defender.x, defender.y)) == 1:
					other.hp = max(0, other.hp - 6)
					emit_signal("floating_text", other.x, other.y, "SCATTER -6", "hit")
					add_log("Scattershot hits %s for 6" % other.name)
		elif shot_mode == "fire":
			var dk := GameLogic.tile_key(defender.x, defender.y)
			burning[dk] = 3
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = defender.x + d.x
				var ny: int = defender.y + d.y
				if GameLogic.in_bounds(nx, ny):
					burning[GameLogic.tile_key(nx, ny)] = 2
			emit_signal("floating_text", defender.x, defender.y, "FIRE!", "fire")
			add_log("%s sets (%d,%d) and surroundings ablaze!" % [attacker.name, defender.x, defender.y])
	if defender.hp <= 0:
		emit_signal("floating_text", defender.x, defender.y, "SLAIN", "kill")
		add_log("%s is slain!" % defender.name)
		if defender.cls == "archer" and defender.ammo > 0:
			var pk := GameLogic.tile_key(defender.x, defender.y)
			arrow_piles[pk] = int(arrow_piles.get(pk, 0)) + defender.ammo
			add_log("%s dropped %d arrows." % [defender.name, defender.ammo])
	_recompute_visibility()
	_refresh_selection_overlays()
	_check_victory()
	_auto_select_next(1.55)
	emit_signal("state_changed")

func _has_other_action(u: Dictionary) -> bool:
	if attack_targets.size() > 0 or heal_targets.size() > 0:
		return true
	if u.cls == "ram" and gate_hp > 0:
		for g: Vector2i in GameLogic.get_gate_tiles():
			if GameLogic.manhattan(Vector2i(u.x, u.y), g) == 1:
				return true
	if u.cls == "catapult":
		var any_ammo := int(u.ammo_types.get("boulder", 0)) + int(u.ammo_types.get("scatter", 0)) + int(u.ammo_types.get("fire", 0))
		if any_ammo > 0:
			if gate_hp > 0:
				for g: Vector2i in GameLogic.get_gate_tiles():
					var gd := GameLogic.manhattan(Vector2i(u.x, u.y), g)
					if gd >= u.min_range and gd <= u.max_range:
						return true
			if u.ammo == 0:
				return true # still has other ammo types to switch to
	if u.faction == "player" and u.cls != "ram" and u.cls != "catapult":
		for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var nx: int = u.x + d.x
			var ny: int = u.y + d.y
			if GameLogic.in_bounds(nx, ny) and GameLogic.terrain_char(nx, ny, destroyed_walls) == "#" and not ladders.has(GameLogic.tile_key(nx, ny)):
				return true
	if role == "defender":
		for eu in units:
			if eu.hp > 0 and eu.faction == "player" and eu.y >= 4 and eu.y <= 5 and eu.x >= 4 and eu.x <= 7:
				return true
	if u.bandages > 0 and (u.hp < u.max_hp or u.bleeding):
		return true
	if u.cls == "archer" and u.ammo != 0:
		return true
	return false

func _check_auto_finish(_u: Dictionary, _delay_sec: float = 0.70) -> void:
	# Auto-brace now happens only during end_player_turn() for units with leftover actions
	return

var _ai_running: bool = false

func _auto_select_next(delay_sec: float = 0.45) -> void:
	if delay_sec > 0.0:
		await get_tree().create_timer(delay_sec).timeout
	selected_unit_id = ""
	reachable.clear()
	reachable_costs.clear()
	attack_targets.clear()
	emit_signal("state_changed")

func brace_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted:
		return
	sel.braced = true
	sel.acted = true
	sel.stamina = min(100, sel.stamina + 15)
	sel.morale = min(100, sel.morale + 5)
	emit_signal("floating_text", sel.x, sel.y, "BRACED", "buff")
	add_log("%s braces." % sel.name)
	_refresh_selection_overlays()
	_auto_select_next(0.35)
	emit_signal("state_changed")

func heal_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted or sel.bandages <= 0:
		return
	sel.bandages -= 1
	sel.hp = min(sel.max_hp, sel.hp + 10)
	sel.bleeding = false
	sel.acted = true
	emit_signal("floating_text", sel.x, sel.y, "+10 HP", "heal")
	_refresh_selection_overlays()
	emit_signal("state_changed")

# Single source of truth for sequential Action Pipeline impact delay (windup + projectile flight)
func get_action_impact_delay(cls: String, dist: int, shot_mode: String = "") -> float:
	if cls == "archer" and dist > 1:
		return 1.03 + 0.80
	if cls == "catapult" and dist > 1:
		var flight := 0.95 if shot_mode == "scatter" else 1.05
		return 0.34 + flight
	if cls == "ram":
		return 0.64
	return 0.28

func set_catapult_mode(mode: String) -> void:
	var sel = get_selected_unit()
	if sel == null or sel.cls != "catapult":
		return
	var max_map := {"boulder": 4, "scatter": 3, "fire": 2}
	if not max_map.has(mode):
		return
	sel.shot_mode = mode
	sel.fire_shot = (mode == "fire")
	sel.ammo = int(sel.ammo_types.get(mode, 0))
	sel.max_ammo = int(max_map[mode])
	emit_signal("state_changed")

func toggle_fire_pot() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.cls != "catapult":
		return
	var order := ["boulder", "scatter", "fire"]
	var i := order.find(sel.shot_mode)
	set_catapult_mode(order[(i + 1) % order.size()])

func overwatch_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted or sel.cls != "archer":
		return
	sel.overwatch = true
	sel.acted = true
	emit_signal("floating_text", sel.x, sel.y, "OVERWATCH", "buff")
	_refresh_selection_overlays()
	_auto_select_next(0.35)
	emit_signal("state_changed")

func wait_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted:
		return
	sel.acted = true
	sel.mov_left = 0
	emit_signal("floating_text", sel.x, sel.y, "WAIT", "buff")
	add_log("%s waits." % sel.name)
	_refresh_selection_overlays()
	emit_signal("state_changed")

func raise_ladder_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted or sel.faction != "player":
		return
	for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nx: int = sel.x + d.x
		var ny: int = sel.y + d.y
		var nk := GameLogic.tile_key(nx, ny)
		if GameLogic.in_bounds(nx, ny) and (GameLogic.terrain_char(nx, ny, destroyed_walls) == "#" or (GameLogic.terrain_char(nx, ny, destroyed_walls) == "K" and keep_hp > 0)) and not ladders.has(nk):
			var rot_y := 0.0
			if d == Vector2i(0, 1):
				rot_y = 180.0
			elif d == Vector2i(-1, 0):
				rot_y = 90.0
			elif d == Vector2i(1, 0):
				rot_y = -90.0
			ladders[nk] = rot_y
			sel.acted = true
			emit_signal("floating_text", nx, ny, "LADDER UP", "buff")
			add_log("%s raises a siege ladder at (%d,%d)!" % [sel.name, nx, ny])
			_refresh_selection_overlays()
			emit_signal("state_changed")
			return

func ram_gate_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted or sel.cls != "ram" or gate_hp <= 0:
		return
	var gtiles := GameLogic.get_gate_tiles()
	var gpos := gtiles[0]
	for gt in gtiles:
		if GameLogic.manhattan(Vector2i(sel.x, sel.y), gt) < GameLogic.manhattan(Vector2i(sel.x, sel.y), gpos):
			gpos = gt
	sel.acted = true
	emit_signal("attack_played", sel.id, sel.cls, Vector2i(sel.x, sel.y), gpos, "")
	await get_tree().create_timer(get_action_impact_delay("ram", 1)).timeout
	var dmg: int = 12 + rng.randi_range(0, 4)
	gate_hp = max(0, gate_hp - dmg)
	emit_signal("floating_text", gpos.x, gpos.y, "GATE -%d" % dmg, "crit")
	add_log("%s batters the gate for %d (%d/%d left)!" % [sel.name, dmg, gate_hp, max_gate_hp])
	if gate_hp <= 0:
		emit_signal("event_message", "Gate Breached!", "The castle gate has been smashed open!")
		add_log("The castle gate is BREACHED!")
	_refresh_selection_overlays()
	emit_signal("state_changed")

func boiling_oil_selected() -> void:
	var sel = get_selected_unit()
	if sel == null or sel.acted or role != "defender":
		return
	var hit_any := false
	for u in units:
		if u.hp > 0 and u.faction == "player" and u.y >= 4 and u.y <= 5 and u.x >= 4 and u.x <= 7:
			u.hp = max(0, u.hp - 7)
			hit_any = true
			emit_signal("floating_text", u.x, u.y, "OIL -7", "fire")
			add_log("Boiling oil burns %s for 7!" % u.name)
	if hit_any:
		emit_signal("oil_poured")
		sel.acted = true
		_refresh_selection_overlays()
		_check_victory()
		_auto_select_next(0.55)
		emit_signal("state_changed")

func end_player_turn() -> void:
	if phase != "player":
		return
	# Auto-brace all player units that still have leftover action points
	for u in units:
		if u.hp > 0 and u.faction == human_faction() and not u.acted and not u.routed:
			u.braced = true
			u.acted = true
			u.stamina = min(100, u.stamina + 15)
			u.morale = min(100, u.morale + 5)
			emit_signal("floating_text", u.x, u.y, "AUTO BRACE", "buff")
	phase = "enemy"
	selected_unit_id = ""
	reachable.clear()
	attack_targets.clear()
	emit_signal("state_changed")
	_run_ai_turn()

func _run_ai_turn() -> void:
	if _ai_running:
		return
	_ai_running = true
	var faction := ai_faction()
	for u in units:
		if u.hp <= 0 or u.faction != faction or u.routed:
			continue
		u.acted = false
		u.braced = false
		var was_vis: bool = is_unit_visible_to_human(u)
		var plan := GameLogic.plan_ai_action(u, units, destroyed_walls, burning, ladders, gate_hp, difficulty, keep_hp)
		if plan.action == "attack":
			var target: Dictionary = plan.target
			var vis_any: bool = was_vis or is_unit_visible_to_human(target)
			if vis_any:
				var fx: int = u.x if was_vis else target.x
				var fy: int = u.y if was_vis else target.y
				emit_signal("unit_focused", fx, fy)
				await get_tree().create_timer(0.30).timeout
				var dist := GameLogic.manhattan(Vector2i(u.x, u.y), Vector2i(target.x, target.y))
				var is_ranged: bool = (u.cls == "archer" or u.cls == "catapult") and dist > 1
				var impact_delay: float = get_action_impact_delay(u.cls, dist, str(u.get("shot_mode", "")))
				emit_signal("attack_played", u.id, u.cls, Vector2i(u.x, u.y), Vector2i(target.x, target.y), str(u.get("shot_mode", "")))
				await get_tree().create_timer(impact_delay).timeout
				var res := GameLogic.resolve_attack(u, target, destroyed_walls, weather, is_night, rng)
				emit_signal("floating_text", target.x, target.y, res.text, res.kind)
				emit_signal("state_changed")
				await get_tree().create_timer(0.45).timeout
			else:
				GameLogic.resolve_attack(u, target, destroyed_walls, weather, is_night, rng)
		elif plan.action == "move":
			var to: Vector2i = plan.to
			u.x = to.x
			u.y = to.y
			var now_vis: bool = was_vis or is_unit_visible_to_human(u)
			if now_vis:
				emit_signal("unit_focused", u.x, u.y)
				emit_signal("state_changed")
				await get_tree().create_timer(0.65).timeout
			var ow_fired := await _trigger_overwatch(u)
			if ow_fired:
				emit_signal("state_changed")
				await get_tree().create_timer(0.42).timeout
		elif plan.action == "brace":
			u.braced = true
		u.acted = true

	_ai_running = false
	_advance_turn()

func _trigger_overwatch(moving_enemy: Dictionary) -> bool:
	var fired := false
	for ow in units:
		if ow.hp <= 0 or ow.faction != human_faction() or not ow.overwatch or ow.ammo == 0:
			continue
		var dist := GameLogic.manhattan(Vector2i(ow.x, ow.y), Vector2i(moving_enemy.x, moving_enemy.y))
		var max_r := GameLogic.effective_max_range(ow, destroyed_walls)
		if dist >= ow.min_range and dist <= max_r:
			if GameLogic.has_line_of_sight(Vector2i(ow.x, ow.y), Vector2i(moving_enemy.x, moving_enemy.y), destroyed_walls, burning):
				ow.overwatch = false
				fired = true
				emit_signal("attack_played", ow.id, ow.cls, Vector2i(ow.x, ow.y), Vector2i(moving_enemy.x, moving_enemy.y), "")
				await get_tree().create_timer(get_action_impact_delay(ow.cls, 2)).timeout
				var res := GameLogic.resolve_attack(ow, moving_enemy, destroyed_walls, weather, is_night, rng)
				emit_signal("floating_text", moving_enemy.x, moving_enemy.y, "OW: %s" % res.text, res.kind)
				add_log("OVERWATCH! %s shoots %s: %s" % [ow.name, moving_enemy.name, res.text])
				emit_signal("state_changed")
				if moving_enemy.hp <= 0:
					emit_signal("floating_text", moving_enemy.x, moving_enemy.y, "SLAIN", "kill")
					add_log("%s is slain by overwatch!" % moving_enemy.name)
					break
	return fired

func _advance_turn() -> void:
	turn += 1
	is_night = (turn % 8) >= 5
	if rng.randi_range(1, 100) <= 22:
		var weathers: Array[String] = ["clear", "rain", "fog"]
		weather = weathers[rng.randi_range(0, 2)]
	if rng.randi_range(1, 100) <= 30:
		wind = GameLogic.WINDS[rng.randi_range(0, 3)]

	# Tick burning tiles & spread with wind
	var wind_dir := Vector2i(0, -1) if wind == "N" else (Vector2i(1, 0) if wind == "E" else (Vector2i(0, 1) if wind == "S" else Vector2i(-1, 0)))
	var to_ignite: Array = []
	var expired: Array = []
	for k in burning:
		burning[k] -= 1
		if rng.randi_range(1, 100) <= 22:
			var parts := str(k).split(",")
			var nx := int(parts[0]) + wind_dir.x
			var ny := int(parts[1]) + wind_dir.y
			var nk := GameLogic.tile_key(nx, ny)
			if GameLogic.in_bounds(nx, ny) and not burning.has(nk):
				to_ignite.append(nk)
		if burning[k] <= 0:
			expired.append(k)
	for k in expired:
		burning.erase(k)
	for nk in to_ignite:
		burning[nk] = 2
		add_log("Wind (%s) spreads fire to (%s)!" % [wind, nk])

	# Reset human units and tick bleeding / stamina
	for u in units:
		if u.hp <= 0:
			continue
		if u.bleeding:
			u.hp = max(0, u.hp - 2)
			if is_unit_visible_to_human(u):
				emit_signal("floating_text", u.x, u.y, "BLEED -2", "hit")
		if u.faction == human_faction():
			u.mov_left = u.mov
			u.acted = false
			u.braced = false
			u.overwatch = false
		u.stamina = min(100, u.stamina + 10)

	# Relief army check (defender wins if holding until turn 14)
	if role == "defender" and turn >= GameLogic.RELIEF_TURN:
		phase = "won"
		StatsStore.record_result(true, role, turn)
		emit_signal("battle_ended", "won", turn)
		emit_signal("state_changed")
		return

	_recompute_visibility()
	if not _check_victory():
		phase = "player"
	emit_signal("state_changed")

func _check_victory() -> bool:
	var res := GameLogic.check_end(units, role)
	if res == "won" or res == "lost":
		phase = res
		StatsStore.record_result(res == "won", role, turn)
		emit_signal("battle_ended", res, turn)
		return true
	return false
