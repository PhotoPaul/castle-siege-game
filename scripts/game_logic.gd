class_name GameLogic
extends RefCounted

# Castle Siege — core game rules, map layout, combat, morale, supplies,
# line-of-sight fog of war, and attacker/defender AIs.
# Ported directly from client/src/game.ts (single-battle focus, no campaign).

static var COLS: int = 12
static var ROWS: int = 16
const RELIEF_TURN: int = 14
const KEEP_POS := Vector2i(5, 0)
const KEEP_TILES: Array[Vector2i] = [Vector2i(4, 0), Vector2i(5, 0), Vector2i(6, 0)]
const GATE_TILES: Array[Vector2i] = [Vector2i(5, 4), Vector2i(6, 4)]

static var custom_map_rows: Array = []
static var custom_units: Array = []

const MAP_ROWS: Array[String] = [
	"CCCCKKKCCCCC",
	"CCCCCCCCCCCC",
	"CCCCCCCCCCCC",
	"CCCCCCCCCCCC",
	"T####GG####T",
	"~ss~~rr~~ss~",
	".f...rr...f.",
	"..f.^rr^.f..",
	"vv...rr...vv",
	"...f.rr.f...",
	".^..FrrF..^.",
	"..m..rr..m..",
	"f...mrrm...f",
	".FF.frrf.FF.",
	".....rr.....",
	".....rr.....",
]

const TERRAIN: Dictionary = {
	"C": {"name": "Courtyard", "def_bonus": 0, "move_cost": 1},
	"K": {"name": "Keep", "def_bonus": 1, "move_cost": 1},
	"#": {"name": "Wall", "def_bonus": 2, "move_cost": -1},
	"T": {"name": "Tower", "def_bonus": 2, "move_cost": -1},
	"G": {"name": "Gate", "def_bonus": 0, "move_cost": -1},
	"~": {"name": "Moat", "def_bonus": 0, "move_cost": -1},
	"s": {"name": "Shallow ford", "def_bonus": -1, "move_cost": 2},
	"r": {"name": "Road", "def_bonus": 0, "move_cost": 1},
	"f": {"name": "Forest", "def_bonus": 1, "move_cost": 2},
	"^": {"name": "Hill", "def_bonus": 1, "move_cost": 2},
	"m": {"name": "Mud", "def_bonus": -1, "move_cost": 3},
	"v": {"name": "Village", "def_bonus": 2, "move_cost": 1},
	"F": {"name": "Wheat field", "def_bonus": 1, "move_cost": 2},
	"R": {"name": "Rubble", "def_bonus": 1, "move_cost": 2},
	".": {"name": "Grass", "def_bonus": 0, "move_cost": 1},
}

const CLASS_STATS: Dictionary = {
	"soldier": {"hp": 24, "atk": 9, "armor": 3, "wear": 3, "mov": 3, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 4},
	"knight": {"hp": 34, "atk": 13, "armor": 6, "wear": 4, "mov": 2, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 4},
	"archer": {"hp": 16, "atk": 9, "armor": 1, "wear": 2, "mov": 3, "min_range": 1, "max_range": 4, "ammo": 8, "vision": 5},
	"captain": {"hp": 42, "atk": 15, "armor": 6, "wear": 5, "mov": 2, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 5},
	"medic": {"hp": 16, "atk": 4, "armor": 1, "wear": 2, "mov": 4, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 4},
	"ram": {"hp": 38, "atk": 18, "armor": 5, "wear": 4, "mov": 1, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 3},
	"catapult": {"hp": 24, "atk": 16, "armor": 2, "wear": 3, "mov": 1, "min_range": 3, "max_range": 7, "ammo": 6, "vision": 4},
	"tower": {"hp": 40, "atk": 7, "armor": 6, "wear": 5, "mov": 1, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 5},
	"messenger": {"hp": 14, "atk": 5, "armor": 1, "wear": 2, "mov": 5, "min_range": 1, "max_range": 1, "ammo": -1, "vision": 5},
}

const TRAITS: Array[String] = ["Brave", "Eagle-eyed", "Tough", "Swift", "Steady", "Fierce"]

const WINDS: Array[String] = ["N", "E", "S", "W"]

static func tile_key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]

static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

static func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y >= 0 and y < ROWS

static func is_gate_tile(x: int, y: int) -> bool:
	return get_gate_tiles().has(Vector2i(x, y))

static func inside_castle(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y >= 0 and y < 4

static func terrain_char(x: int, y: int, destroyed_walls: Dictionary = {}) -> String:
	if not in_bounds(x, y):
		return "#"
	var k := tile_key(x, y)
	if destroyed_walls.has(k):
		return "R"
	if custom_map_rows.size() == ROWS:
		return str(custom_map_rows[y])[x]
	return MAP_ROWS[y][x]

static func get_keep_tiles() -> Array[Vector2i]:
	if custom_map_rows.is_empty():
		return KEEP_TILES
	var out: Array[Vector2i] = []
	for y in range(ROWS):
		for x in range(COLS):
			if terrain_char(x, y) == "K":
				out.append(Vector2i(x, y))
	return out if out.size() > 0 else KEEP_TILES

static func get_gate_tiles() -> Array[Vector2i]:
	if custom_map_rows.is_empty():
		return GATE_TILES
	var out: Array[Vector2i] = []
	for y in range(ROWS):
		for x in range(COLS):
			if terrain_char(x, y) == "G":
				out.append(Vector2i(x, y))
	return out if out.size() > 0 else GATE_TILES

static func terrain_info(ch: String) -> Dictionary:
	return TERRAIN.get(ch, TERRAIN["."])

static func on_battlements(x: int, y: int, destroyed_walls: Dictionary = {}) -> bool:
	var ch := terrain_char(x, y, destroyed_walls)
	return ch == "#" or ch == "T"

static func is_elevated(x: int, y: int, destroyed_walls: Dictionary = {}) -> bool:
	var ch := terrain_char(x, y, destroyed_walls)
	return ch == "#" or ch == "T" or ch == "^"

static func blocks_los(x: int, y: int, destroyed_walls: Dictionary, burning: Dictionary, viewer_elevated: bool, viewer_is_defender: bool = false) -> bool:
	var ch := terrain_char(x, y, destroyed_walls)
	var k := tile_key(x, y)
	if burning.has(k):
		return true
	if ch == "#" or ch == "T":
		return true
	if ch == "G" and not viewer_is_defender and not viewer_elevated:
		return true
	if ch == "f":
		return true
	if ch == "^" and not viewer_elevated:
		return true
	return false

static func has_line_of_sight(from: Vector2i, to: Vector2i, destroyed_walls: Dictionary, burning: Dictionary, viewer_is_defender: bool = false) -> bool:
	if from == to:
		return true
	var viewer_elevated := is_elevated(from.x, from.y, destroyed_walls)
	var x0 := from.x
	var y0 := from.y
	var x1 := to.x
	var y1 := to.y
	var dx: int = abs(x1 - x0)
	var dy: int = abs(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var cx := x0
	var cy := y0
	while cx != x1 or cy != y1:
		var e2 := err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
		if cx == x1 and cy == y1:
			break
		if blocks_los(cx, cy, destroyed_walls, burning, viewer_elevated, viewer_is_defender):
			return false
	return true

static func unit_vision_range(unit: Dictionary, destroyed_walls: Dictionary, weather: String, is_night: bool) -> int:
	var stats: Dictionary = CLASS_STATS.get(unit.cls, CLASS_STATS["soldier"])
	var base: int = stats.vision
	if unit.trait == "Eagle-eyed":
		base += 1
	var ch := terrain_char(unit.x, unit.y, destroyed_walls)
	if ch == "#" or ch == "T":
		base += 2
	elif ch == "^":
		base += 1
	if is_night:
		base -= 1
	if weather == "fog":
		base -= 2
	elif weather == "rain":
		base -= 1
	return max(2, base)

static func compute_visibility(
	units: Array,
	viewer_faction: String,
	destroyed_walls: Dictionary,
	burning: Dictionary,
	weather: String,
	is_night: bool
) -> Dictionary:
	var vis: Dictionary = {}
	for u in units:
		if u.faction != viewer_faction or u.hp <= 0:
			continue
		var vr := unit_vision_range(u, destroyed_walls, weather, is_night)
		var origin := Vector2i(u.x, u.y)
		vis[tile_key(u.x, u.y)] = true
		for dy in range(-vr, vr + 1):
			for dx in range(-vr, vr + 1):
				var tx: int = u.x + dx
				var ty: int = u.y + dy
				if not in_bounds(tx, ty):
					continue
				if abs(dx) + abs(dy) > vr:
					continue
				var target := Vector2i(tx, ty)
				if has_line_of_sight(origin, target, destroyed_walls, burning):
					vis[tile_key(tx, ty)] = true
	return vis

static func effective_max_range(unit: Dictionary, destroyed_walls: Dictionary) -> int:
	var r: int = unit.max_range
	if unit.cls == "archer":
		var ch := terrain_char(unit.x, unit.y, destroyed_walls)
		if ch == "#" or ch == "T" or ch == "^":
			r += 1
	return r

static func make_unit(
	id: String,
	uname: String,
	cls: String,
	faction: String,
	x: int,
	y: int,
	skill_mod: int = 0,
	garrison: bool = false
) -> Dictionary:
	var st: Dictionary = CLASS_STATS[cls]
	var unit_trait: String = TRAITS[abs(id.hash()) % TRAITS.size()]
	var hp_bonus := 3 if unit_trait == "Tough" else 0
	var mov_bonus := 1 if unit_trait == "Swift" else 0
	return {
		"id": id,
		"name": uname,
		"cls": cls,
		"faction": faction,
		"x": x,
		"y": y,
		"hp": st.hp + hp_bonus,
		"max_hp": st.hp + hp_bonus,
		"atk": st.atk + (1 if unit_trait == "Fierce" else 0),
		"armor": st.armor,
		"max_armor": st.armor,
		"armor_wear": 0,
		"wear_max": st.wear,
		"mov": st.mov + mov_bonus,
		"mov_left": st.mov + mov_bonus,
		"min_range": st.min_range,
		"max_range": st.max_range,
		"ammo": st.ammo,
		"max_ammo": st.ammo + (4 if st.ammo > 0 else 0),
		"braced": false,
		"overwatch": false,
		"bandages": 3 if cls == "medic" else 1 if faction == "player" else 0,
		"shaken": false,
		"skill_mod": skill_mod,
		"acted": false,
		"morale": 95 if unit_trait == "Brave" else 80,
		"stamina": 100,
		"bleeding": false,
		"trait": unit_trait,
		"fire_shot": false,
		"shot_mode": "boulder",
		"ammo_types": {"boulder": 4, "scatter": 3, "fire": 2} if cls == "catapult" else {},
		"routed": false,
		"garrison": garrison,
	}
	if cls == "catapult":
		var u_res: Dictionary = {
			"id": id,
			"name": uname,
			"cls": cls,
			"faction": faction,
			"x": x,
			"y": y,
			"hp": st.hp + hp_bonus,
			"max_hp": st.hp + hp_bonus,
			"atk": st.atk + (1 if unit_trait == "Fierce" else 0),
			"armor": st.armor,
			"max_armor": st.armor,
			"armor_wear": 0,
			"wear_max": st.wear,
			"mov": st.mov + mov_bonus,
			"mov_left": st.mov + mov_bonus,
			"min_range": st.min_range,
			"max_range": st.max_range,
			"ammo": 4,
			"max_ammo": 4,
			"braced": false,
			"overwatch": false,
			"bandages": 0,
			"shaken": false,
			"skill_mod": skill_mod,
			"acted": false,
			"morale": 95 if unit_trait == "Brave" else 80,
			"stamina": 100,
			"bleeding": false,
			"trait": unit_trait,
			"fire_shot": false,
			"shot_mode": "boulder",
			"ammo_types": {"boulder": 4, "scatter": 3, "fire": 2},
			"routed": false,
			"garrison": garrison,
		}
		return u_res

static func create_initial_units(difficulty: String) -> Array:
	if not custom_units.is_empty():
		return custom_units.duplicate(true)
	var diff_mod := -1 if difficulty == "squire" else (1 if difficulty == "warlord" else 0)
	var units: Array = [
		# Besiegers (player faction)
		make_unit("p_k1", "Sir Aldric", "knight", "player", 4, 14, 0, false),
		make_unit("p_k2", "Sir Bren", "knight", "player", 7, 14, 0, false),
		make_unit("p_s1", "Hal", "soldier", "player", 3, 13, 0, false),
		make_unit("p_s2", "Toma", "soldier", "player", 5, 13, 0, false),
		make_unit("p_s3", "Garrick", "soldier", "player", 6, 13, 0, false),
		make_unit("p_s4", "Rowan", "soldier", "player", 8, 13, 0, false),
		make_unit("p_a1", "Lyra", "archer", "player", 2, 14, 0, false),
		make_unit("p_a2", "Caleb", "archer", "player", 9, 14, 0, false),
		make_unit("p_m1", "Sister Maeve", "medic", "player", 5, 15, 0, false),
		make_unit("p_ram", "Oak Ram", "ram", "player", 5, 12, 0, false),
		make_unit("p_cat", "Iron Sling", "catapult", "player", 6, 15, 0, false),
		# Garrison (enemy faction)
		make_unit("e_cap", "Capt. Morvain", "captain", "enemy", 5, 0, diff_mod, true),
		make_unit("e_k1", "Warden Oric", "knight", "enemy", 5, 2, diff_mod, true),
		make_unit("e_s1", "Guard Bram", "soldier", "enemy", 4, 3, diff_mod, true),
		make_unit("e_s2", "Guard Fenn", "soldier", "enemy", 6, 3, diff_mod, true),
		make_unit("e_s3", "Guard Dax", "soldier", "enemy", 7, 3, diff_mod, true),
		make_unit("e_a1", "Bowman Soren", "archer", "enemy", 2, 4, diff_mod, true),
		make_unit("e_a2", "Bowman Vera", "archer", "enemy", 3, 4, diff_mod, true),
		make_unit("e_a3", "Bowman Ivo", "archer", "enemy", 8, 4, diff_mod, true),
		make_unit("e_a4", "Bowman Tamsin", "archer", "enemy", 9, 4, diff_mod, true),
		make_unit("e_m1", "Friar Ansel", "medic", "enemy", 6, 1, diff_mod, true),
		make_unit("e_msg", "Outrider", "messenger", "enemy", 4, 1, diff_mod, true),
	]
	if difficulty == "warlord":
		units.append(make_unit("e_k2", "Iron Guard", "knight", "enemy", 6, 2, diff_mod, true))
	return units

static func unit_at(units: Array, x: int, y: int) -> Variant:
	for u in units:
		if u.hp > 0 and u.x == x and u.y == y:
			return u
	return null

static func is_keep_tile(x: int, y: int) -> bool:
	for k in get_keep_tiles():
		if k.x == x and k.y == y:
			return true
	return false

static func can_enter(unit: Dictionary, x: int, y: int, units: Array, destroyed_walls: Dictionary, ladders: Dictionary, gate_hp: int, keep_hp: int = 24) -> bool:
	if not in_bounds(x, y):
		return false
	var occ = unit_at(units, x, y)
	if occ != null and occ.faction != unit.faction:
		return false
	var ch := terrain_char(x, y, destroyed_walls)
	var k := tile_key(x, y)
	if ch == "~":
		return false
	if ch == "G":
		return gate_hp <= 0 or unit.faction == "enemy" or on_battlements(unit.x, unit.y, destroyed_walls)
	if ch == "K":
		if unit.faction == "enemy":
			return unit.cls != "ram" and unit.cls != "catapult" and unit.cls != "tower"
		if unit.faction == "player":
			if keep_hp <= 0 or ladders.has(k) or destroyed_walls.has(k) or is_keep_tile(unit.x, unit.y):
				return unit.cls != "ram" and unit.cls != "catapult"
		return false
	if ch == "#" or ch == "T":
		if unit.faction == "enemy" and unit.cls != "ram" and unit.cls != "catapult" and unit.cls != "tower":
			return true
		if unit.faction == "player" and (ladders.has(k) or destroyed_walls.has(k) or on_battlements(unit.x, unit.y, destroyed_walls)):
			return unit.cls != "ram" and unit.cls != "catapult"
		return false
	var info := terrain_info(ch)
	return info.move_cost != -1

static func reachable_tiles(unit: Dictionary, units: Array, destroyed_walls: Dictionary, ladders: Dictionary, gate_hp: int) -> Dictionary:
	var result: Dictionary = {}
	if unit.acted or unit.routed:
		return result
	var max_mov: int = unit.mov_left
	if max_mov <= 0:
		return result
	if unit.stamina < 30:
		max_mov = max(1, max_mov - 1)
	var best_cost: Dictionary = {tile_key(unit.x, unit.y): 0}
	var queue: Array = [{"x": unit.x, "y": unit.y, "cost": 0}]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while queue.size() > 0:
		var cur: Dictionary = queue.pop_front()
		for d in dirs:
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if not can_enter(unit, nx, ny, units, destroyed_walls, ladders, gate_hp):
				continue
			var ch := terrain_char(nx, ny, destroyed_walls)
			var step_cost: int = terrain_info(ch).move_cost
			if step_cost < 1:
				step_cost = 1
			var new_cost: int = cur.cost + step_cost
			if new_cost > max_mov:
				continue
			var nk := tile_key(nx, ny)
			if not best_cost.has(nk) or new_cost < best_cost[nk]:
				best_cost[nk] = new_cost
				if unit_at(units, nx, ny) == null and not (ch == "G" and gate_hp > 0):
					result[nk] = Vector2i(nx, ny)
				queue.append({"x": nx, "y": ny, "cost": new_cost})
	return result

static func reachable_costs(unit: Dictionary, units: Array, destroyed_walls: Dictionary, ladders: Dictionary, gate_hp: int, budget_override: int = -1) -> Dictionary:
	var costs: Dictionary = {}
	if unit.acted or unit.routed:
		return costs
	var max_mov: int = budget_override if budget_override >= 0 else unit.mov_left
	if max_mov <= 0:
		return costs
	if unit.stamina < 30:
		max_mov = max(1, max_mov - 1)
	var best_cost: Dictionary = {tile_key(unit.x, unit.y): 0}
	var queue: Array = [{"x": unit.x, "y": unit.y, "cost": 0}]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while queue.size() > 0:
		var cur: Dictionary = queue.pop_front()
		for d in dirs:
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if not can_enter(unit, nx, ny, units, destroyed_walls, ladders, gate_hp):
				continue
			var ch := terrain_char(nx, ny, destroyed_walls)
			var step_cost: int = terrain_info(ch).move_cost
			if step_cost < 1:
				step_cost = 1
			var new_cost: int = cur.cost + step_cost
			if new_cost > max_mov:
				continue
			var nk := tile_key(nx, ny)
			if not best_cost.has(nk) or new_cost < best_cost[nk]:
				best_cost[nk] = new_cost
				if unit_at(units, nx, ny) == null and not (ch == "G" and gate_hp > 0):
					costs[nk] = new_cost
				queue.append({"x": nx, "y": ny, "cost": new_cost})
	return costs

static func targets_from(unit: Dictionary, units: Array, destroyed_walls: Dictionary, burning: Dictionary, ladders: Dictionary = {}, keep_hp: int = 24) -> Array:
	var targets: Array = []
	if unit.cls == "archer" or unit.cls == "catapult":
		if unit.ammo == 0:
			return targets
	var max_r := effective_max_range(unit, destroyed_walls)
	var min_r: int = unit.min_range
	for other in units:
		if other.hp <= 0 or other.faction == unit.faction:
			continue
		var dist := manhattan(Vector2i(unit.x, unit.y), Vector2i(other.x, other.y))
		if dist < min_r or dist > max_r:
			continue
		# Ground units cannot melee-attack defenders on intact walls/towers/Keep unless a ladder is placed there
		var ok := tile_key(other.x, other.y)
		var other_on_wall := on_battlements(other.x, other.y, destroyed_walls)
		var other_on_keep := is_keep_tile(other.x, other.y) and keep_hp > 0
		if dist == 1 and not on_battlements(unit.x, unit.y, destroyed_walls) and not is_keep_tile(unit.x, unit.y):
			if (other_on_wall or other_on_keep) and not ladders.has(ok):
				continue
		if unit.cls != "catapult" and dist > 1:
			if not has_line_of_sight(Vector2i(unit.x, unit.y), Vector2i(other.x, other.y), destroyed_walls, burning):
				continue
		targets.append(other)
	return targets

static func forecast_attack(attacker: Dictionary, defender: Dictionary, destroyed_walls: Dictionary, weather: String, is_night: bool) -> Dictionary:
	var dist := manhattan(Vector2i(attacker.x, attacker.y), Vector2i(defender.x, defender.y))
	var hit: int = 78 + attacker.skill_mod * 6
	var def_ch := terrain_char(defender.x, defender.y, destroyed_walls)
	var atk_ch := terrain_char(attacker.x, attacker.y, destroyed_walls)
	var def_bonus: int = terrain_info(def_ch).def_bonus
	if def_ch == "#" or def_ch == "T":
		hit -= 12
	elif def_ch == "f" or def_ch == "v":
		hit -= 8
	if atk_ch == "#" or atk_ch == "T" or atk_ch == "^":
		hit += 8
	if dist > 2:
		hit -= (dist - 2) * 5
		if weather == "rain":
			hit -= 8
		if weather == "fog":
			hit -= 14
		if is_night:
			hit -= 8
	if attacker.shaken:
		hit -= 12
	if attacker.stamina < 30:
		hit -= 8
	if attacker.hp < attacker.max_hp * 0.5:
		hit -= 6
	hit = clamp(hit, 20, 95)

	var block_chance := 18 if defender.braced else 8
	if defender.cls == "knight":
		block_chance += 10
	block_chance = clamp(block_chance, 0, 50)

	var crit_chance := 10
	if attacker.trait == "Fierce":
		crit_chance += 5
	if attacker.hp < attacker.max_hp * 0.5:
		crit_chance -= 4
	crit_chance = clamp(crit_chance, 2, 25)

	var total_armor: int = defender.armor + max(0, def_bonus)
	var eff_atk: int = attacker.atk
	var weapon_name := ""
	if attacker.cls == "archer" and dist == 1:
		eff_atk = 5 # fallback dagger: weaker than bow (9) and soldier (9)
		weapon_name = "Dagger"
	var dmg: int = max(1, eff_atk - total_armor)
	if defender.braced:
		dmg = max(1, int(floor(dmg * 0.65)))
	if attacker.cls == "catapult":
		dmg += 4
	return {
		"hit": hit,
		"block": block_chance,
		"crit": crit_chance,
		"damage": dmg,
		"armor_total": total_armor,
		"weapon": weapon_name,
	}

static func resolve_attack(attacker: Dictionary, defender: Dictionary, destroyed_walls: Dictionary, weather: String, is_night: bool, rng: RandomNumberGenerator) -> Dictionary:
	var dist := manhattan(Vector2i(attacker.x, attacker.y), Vector2i(defender.x, defender.y))
	var fc := forecast_attack(attacker, defender, destroyed_walls, weather, is_night)
	if attacker.ammo > 0 and not (attacker.cls == "archer" and dist == 1):
		attacker.ammo -= 1
	attacker.stamina = max(0, attacker.stamina - 14)

	var roll := rng.randi_range(1, 100)
	if roll > fc.hit:
		return {"outcome": "miss", "damage": 0, "text": "MISS", "kind": "miss"}

	var block_roll := rng.randi_range(1, 100)
	if block_roll <= fc.block:
		return {"outcome": "block", "damage": 0, "text": "BLOCKED", "kind": "block"}

	var crit: bool = rng.randi_range(1, 100) <= fc.crit
	var dmg: int = fc.damage
	if crit:
		dmg = max(2, int(round(attacker.atk * 1.4 - defender.armor * 0.5)))

	defender.hp = max(0, defender.hp - dmg)
	defender.armor_wear += 2 if crit else 1
	if defender.armor > 0 and defender.armor_wear >= defender.wear_max:
		defender.armor -= 1
		defender.armor_wear = 0
	if crit and rng.randi_range(1, 100) <= 45:
		defender.bleeding = true
	if crit or dmg >= 10:
		defender.morale = max(0, defender.morale - 18)
		defender.shaken = defender.morale < 45
	else:
		defender.morale = max(0, defender.morale - 6)
		defender.shaken = defender.morale < 40
	if defender.morale <= 15 and defender.hp > 0:
		defender.routed = true

	var kind := "crit" if crit else "hit"
	var text := "CRIT -%d" % dmg if crit else "-%d" % dmg
	return {"outcome": kind, "damage": dmg, "text": text, "kind": kind, "crit": crit, "killed": defender.hp <= 0}

static func check_end(units: Array, role: String) -> String:
	var besiegers := 0
	var garrison := 0
	var captain_alive := false
	var seized_keep := false
	for u in units:
		if u.hp <= 0:
			continue
		if u.faction == "player":
			besiegers += 1
			if get_keep_tiles().has(Vector2i(u.x, u.y)):
				seized_keep = true
		elif u.faction == "enemy":
			if u.cls != "messenger":
				garrison += 1
			if u.cls == "captain":
				captain_alive = true
	if role == "defender":
		if not captain_alive or seized_keep or garrison == 0:
			return "lost"
		if besiegers == 0:
			return "won"
		return ""
	if besiegers == 0:
		return "lost"
	if not captain_alive or seized_keep:
		return "won"
	return ""

static func plan_ai_action(unit: Dictionary, units: Array, destroyed_walls: Dictionary, burning: Dictionary, ladders: Dictionary, gate_hp: int, difficulty: String = "knight", keep_hp: int = 24) -> Dictionary:
	var targets := targets_from(unit, units, destroyed_walls, burning, ladders, keep_hp)
	var is_defender: bool = (unit.faction == "enemy")
	var diff := difficulty.to_lower()
	var intact: bool = (gate_hp > 0 and destroyed_walls.is_empty())

	if targets.size() > 0:
		if is_defender and diff == "warlord":
			# Option 3: target priority scoring
			targets.sort_custom(func(a, b):
				return _ai_target_score(unit, a) > _ai_target_score(unit, b)
			)
		else:
			targets.sort_custom(func(a, b): return a.hp < b.hp)
		return {"action": "attack", "target": targets[0]}

	var enemies: Array = []
	for other in units:
		if other.hp > 0 and other.faction != unit.faction:
			enemies.append(other)
	if enemies.is_empty():
		return {"action": "wait"}

	var reach := reachable_tiles(unit, units, destroyed_walls, ladders, gate_hp)
	if reach.is_empty():
		return {"action": "brace"}

	if is_defender and unit.cls == "captain":
		return {"action": "brace"}

	# Squire: original greedy charge AI
	if not is_defender or diff == "squire":
		var goal: Vector2i = KEEP_POS if unit.faction == "player" else Vector2i(enemies[0].x, enemies[0].y)
		var best_pos := Vector2i(unit.x, unit.y)
		var best_dist := manhattan(best_pos, goal)
		for k in reach:
			var pos: Vector2i = reach[k]
			var d := manhattan(pos, goal)
			if d < best_dist:
				best_dist = d
				best_pos = pos
		if best_pos != Vector2i(unit.x, unit.y):
			return {"action": "move", "to": best_pos}
		return {"action": "brace"}

	# Knight (Option 1: Garrison Stance) & Warlord (Options 1 + 2 + 3)
	var best_p := Vector2i(unit.x, unit.y)
	var best_s: float = -9999.0
	var candidates: Array = [Vector2i(unit.x, unit.y)]
	for k in reach:
		candidates.append(reach[k])
	for pos in candidates:
		if intact and pos.y > 4:
			continue # Hold the castle while gate & walls are intact
		var ch := terrain_char(pos.x, pos.y, destroyed_walls)
		var score: float = 0.0
		if diff == "warlord" and burning.has(tile_key(pos.x, pos.y)):
			score -= 30.0
		if unit.cls == "archer":
			if ch == "#" or ch == "T" or ch == "K":
				score += 25.0 # Hold high ground / battlements / Keep
		elif diff == "warlord" and unit.cls == "medic":
			for ally in units:
				if ally.hp > 0 and ally.faction == unit.faction and ally.hp < ally.max_hp:
					score -= float(manhattan(pos, Vector2i(ally.x, ally.y))) * 2.0
		else:
			var goal_g := Vector2i(5, 3) if intact else Vector2i(enemies[0].x, enemies[0].y)
			score -= float(manhattan(pos, goal_g)) * 2.0
			if not intact and ch == "K":
				score += 6.0 # Defend the Keep once breached
		if score > best_s:
			best_s = score
			best_p = pos
	if best_p != Vector2i(unit.x, unit.y):
		return {"action": "move", "to": best_p}
	return {"action": "brace"}

static func _ai_target_score(attacker: Dictionary, target: Dictionary) -> float:
	var score: float = 0.0
	if target.hp <= attacker.atk:
		score += 100.0 # Lethal finish bonus
	if target.cls == "ram":
		score += 45.0
	elif target.cls == "catapult":
		score += 35.0
	elif target.cls == "medic":
		score += 25.0
	score += max(0.0, 20.0 - float(target.hp))
	return score
