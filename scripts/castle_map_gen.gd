extends Node3D

# Standalone Debug Scene: Procedural Medieval Castle, Village & Farmland Generator
# Launch directly:
#   Godot_v4.8-stable_win64.exe --path . res://scenes/castle_map_gen.tscn

const GRID := 28
const TILE := 1.0

var _cam: Camera3D
var _yaw := 0.55
var _pitch := -0.68
var _dist := 28.0
var _target := Vector3(GRID * 0.5, 0.0, GRID * 0.5)
var _orbiting := false
var _panning := false

var _world: Node3D
var _info_label: Label
var _rng := RandomNumberGenerator.new()
var _last_grid: Array = []
var _last_atk_spawns: Array = []
var _last_def_spawns: Array = []

# Grid cell types
enum T { GRASS, COURTYARD, HILL, WATER, SHALLOW, WALL, TOWER, KEEP, GATE, ROAD, VILLAGE, FIELD_GOLD, FIELD_PLOW, FIELD_GREEN, FOREST }

func _ready() -> void:
	_setup_env()
	_setup_camera()
	_setup_ui()
	_world = Node3D.new()
	add_child(_world)
	_generate_map()

func _setup_env() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.05
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.shadow_enabled = true
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.54, 0.88)
	sky_mat.sky_horizon_color = Color(0.72, 0.84, 0.95)
	sky_mat.ground_horizon_color = Color(0.45, 0.52, 0.42)
	sky_mat.ground_bottom_color = Color(0.20, 0.25, 0.20)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.64, 0.72, 0.82)
	env.ambient_light_energy = 0.52
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 48.0
	_cam.near = 0.1
	_cam.far = 180.0
	_cam.current = true
	add_child(_cam)
	_update_cam()

func _update_cam() -> void:
	var offset := Vector3(
		sin(_yaw) * cos(_pitch) * _dist,
		sin(-_pitch) * _dist,
		cos(_yaw) * cos(_pitch) * _dist
	)
	_cam.global_position = _target + offset
	_cam.look_at(_target, Vector3.UP)

func _setup_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.offset_left = 12
	panel.offset_top = 12
	panel.offset_right = 240
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.88)
	style.border_color = Color(0.45, 0.60, 0.85, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Castle Map Generator"
	title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(title)

	var hint := Label.new()
	hint.text = "L-Drag: Orbit | R-Drag: Pan\nScroll: Zoom"
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(0.75, 0.82, 0.90)
	vbox.add_child(hint)

	var new_btn := Button.new()
	new_btn.text = "New Map"
	new_btn.custom_minimum_size = Vector2(180, 38)
	new_btn.pressed.connect(_generate_map)
	vbox.add_child(new_btn)

	var play_btn := Button.new()
	play_btn.text = "Play This Map"
	play_btn.custom_minimum_size = Vector2(180, 38)
	play_btn.pressed.connect(_on_play_this_map)
	vbox.add_child(play_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Camera"
	reset_btn.pressed.connect(func():
		_yaw = 0.55; _pitch = -0.68; _dist = 28.0
		_target = Vector3(GRID * 0.5, 0.0, GRID * 0.5)
		_update_cam()
	)
	vbox.add_child(reset_btn)

	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.modulate = Color(0.84, 0.90, 0.96)
	vbox.add_child(_info_label)

func _generate_map() -> void:
	for c in _world.get_children():
		c.queue_free()
	_rng.randomize()
	var seed_val := _rng.randi_range(1000, 999999)
	_rng.seed = seed_val

	var grid := []
	var elev := []
	for z in range(GRID):
		var row := []
		var erow := []
		for x in range(GRID):
			row.append(T.GRASS)
			erow.append(0.0)
		grid.append(row)
		elev.append(erow)

	# 1. Defensible castle plateau in the northern half
	var cw := _rng.randi_range(9, 13)
	var ch := _rng.randi_range(7, 9)
	var cx0 := _rng.randi_range(5, GRID - cw - 5)
	var cz0 := _rng.randi_range(2, 5)
	var cx1 := cx0 + cw - 1
	var cz1 := cz0 + ch - 1
	var castle_elev := 0.55

	for z in range(cz0, cz1 + 1):
		for x in range(cx0, cx1 + 1):
			elev[z][x] = castle_elev
			if z > cz0 and z < cz1 and x > cx0 and x < cx1:
				grid[z][x] = T.COURTYARD

	# 2. Curtain walls & corner towers
	for x in range(cx0, cx1 + 1):
		grid[cz0][x] = T.WALL
		grid[cz1][x] = T.WALL
	for z in range(cz0, cz1 + 1):
		grid[z][cx0] = T.WALL
		grid[z][cx1] = T.WALL
	for corner in [Vector2i(cx0, cz0), Vector2i(cx1, cz0), Vector2i(cx0, cz1), Vector2i(cx1, cz1)]:
		grid[corner.y][corner.x] = T.TOWER

	# 3. Main Gatehouse on the south wall
	var gate_x := _rng.randi_range(cx0 + 2, cx1 - 2)
	grid[cz1][gate_x] = T.GATE
	if gate_x - 1 > cx0:
		grid[cz1][gate_x - 1] = T.TOWER
	if gate_x + 1 < cx1:
		grid[cz1][gate_x + 1] = T.TOWER

	# 4. Inner Keep at the highest northern edge of the bailey
	var kw := 3
	var kh := 2
	var kx0 := clampi(gate_x - 1 + _rng.randi_range(-1, 1), cx0 + 2, cx1 - kw - 1)
	var kz0 := cz0 + 1
	for z in range(kz0, kz0 + kh):
		for x in range(kx0, kx0 + kw):
			grid[z][x] = T.KEEP
			elev[z][x] = castle_elev + 0.15

	# 5. Winding main road leading south from the gatehouse
	var rx := gate_x
	for z in range(cz1 + 1, GRID):
		grid[z][rx] = T.ROAD
		if z > cz1 + 2 and z < GRID - 1 and _rng.randf() < 0.35:
			var step := _rng.randi_range(-1, 1)
			rx = clampi(rx + step, 3, GRID - 4)
			grid[z][rx] = T.ROAD

	# 5b. Moat around outer castle perimeter with scarce shallow ford tiles
	var moat_candidates: Array[Vector2i] = []
	for x in range(cx0 - 1, cx1 + 2):
		for mz in [cz0 - 1, cz1 + 1]:
			if x >= 0 and x < GRID and mz >= 0 and mz < GRID and grid[mz][x] == T.GRASS:
				grid[mz][x] = T.WATER
				if mz == cz1 + 1 and x != gate_x:
					moat_candidates.append(Vector2i(x, mz))
	for z in range(cz0, cz1 + 1):
		for mx in [cx0 - 1, cx1 + 1]:
			if mx >= 0 and mx < GRID and z >= 0 and z < GRID and grid[z][mx] == T.GRASS:
				grid[z][mx] = T.WATER
				moat_candidates.append(Vector2i(mx, z))
	# Leave exactly 2 scarce shallow crossing tiles for tactical ladder approaches
	moat_candidates.shuffle()
	for si in range(mini(2, moat_candidates.size())):
		var sp: Vector2i = moat_candidates[si]
		grid[sp.y][sp.x] = T.SHALLOW

	# 6. Village cottages clustered along the road outside the gate
	var houses := 0
	var v_start := cz1 + 2
	var v_end: int = min(cz1 + 8, GRID - 4)
	for z in range(v_start, v_end + 1):
		for x in range(3, GRID - 3):
			if grid[z][x] != T.GRASS:
				continue
			var near_road := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var nz: int = z + d.y
				if nx >= 0 and nx < GRID and nz >= 0 and nz < GRID and grid[nz][nx] == T.ROAD:
					near_road = true
			if near_road and _rng.randf() < 0.42:
				grid[z][x] = T.VILLAGE
				houses += 1

	# 7. Patchwork farmland fields on the flat outer lowlands
	var field_types := [T.FIELD_GOLD, T.FIELD_PLOW, T.FIELD_GREEN]
	var fields := 0
	for _i in range(9):
		var fw := _rng.randi_range(3, 5)
		var fh := _rng.randi_range(2, 4)
		var fx0 := _rng.randi_range(1, GRID - fw - 1)
		var fz0 := _rng.randi_range(cz1 + 2, GRID - fh - 1)
		var ok := true
		for z in range(fz0, fz0 + fh):
			for x in range(fx0, fx0 + fw):
				if grid[z][x] != T.GRASS:
					ok = false
		if ok:
			var ft: int = field_types[_rng.randi_range(0, 2)]
			for z in range(fz0, fz0 + fh):
				for x in range(fx0, fx0 + fw):
					grid[z][x] = ft
			fields += 1

	# 8. Woodlands framing the edges and flanks away from castle/roads/fields
	for z in range(GRID):
		for x in range(GRID):
			if grid[z][x] != T.GRASS:
				continue
			var edge_dist: int = min(min(x, GRID - 1 - x), min(z, GRID - 1 - z))
			if (edge_dist <= 2 and _rng.randf() < 0.48) or (z < cz0 and _rng.randf() < 0.35):
				grid[z][x] = T.FOREST

	# 9. Balanced starting armies
	var def_spawns := []
	var atk_spawns := []
	# Defenders: archers on south wall & towers, infantry in bailey/gate, medic near keep
	for x in range(cx0, cx1 + 1):
		if grid[cz1][x] == T.TOWER:
			def_spawns.append([x, cz1, "archer", castle_elev + 2.15])
		elif grid[cz1][x] == T.WALL and def_spawns.size() < 4:
			def_spawns.append([x, cz1, "archer", castle_elev + 1.45])
	for x in range(cx0 + 1, cx1):
		if grid[cz1 - 1][x] == T.GRASS and def_spawns.size() < 7:
			def_spawns.append([x, cz1 - 1, "knight" if def_spawns.size() % 2 == 0 else "soldier", castle_elev + 0.15])
	if grid[kz0 + kh][kx0] == T.GRASS:
		def_spawns.append([kx0, kz0 + kh, "medic", castle_elev + 0.15])

	# Attackers: vanguard on southern road/open grass, siege (ram + catapult) on road, archers on flanks
	var atk_row := mini(GRID - 4, cz1 + 7)
	var atk_classes := ["ram", "catapult", "knight", "knight", "soldier", "soldier", "archer", "archer", "medic"]
	var placed := 0
	for z in range(atk_row, GRID - 2):
		if placed >= atk_classes.size():
			break
		for off in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
			if placed >= atk_classes.size():
				break
			var ax: int = clampi(gate_x + off, 2, GRID - 3)
			if grid[z][ax] == T.GRASS or grid[z][ax] == T.ROAD:
				atk_spawns.append([ax, z, atk_classes[placed], 0.12])
				placed += 1

	_last_grid = grid
	_last_atk_spawns = atk_spawns
	_last_def_spawns = def_spawns
	_render_grid(grid, elev)
	_render_units(def_spawns, false)
	_render_units(atk_spawns, true)
	_info_label.text = "Seed: %d\nCastle: %dx%d\nHouses: %d | Fields: %d\nAtk: %d | Def: %d" % [seed_val, cw, ch, houses, fields, atk_spawns.size(), def_spawns.size()]

func _on_play_this_map() -> void:
	# Pass the full 28x28 generated layout 1:1 (no downsampling!)
	var rows: Array = []
	for gz in range(GRID):
		var line := ""
		for gx in range(GRID):
			var t: int = _last_grid[gz][gx] if gz < _last_grid.size() and gx < _last_grid[gz].size() else T.GRASS
			var ch := "."
			match t:
				T.COURTYARD: ch = "C"
				T.WATER: ch = "~"
				T.SHALLOW: ch = "s"
				T.WALL: ch = "#"
				T.TOWER: ch = "T"
				T.KEEP: ch = "K"
				T.GATE: ch = "G"
				T.ROAD: ch = "r"
				T.VILLAGE: ch = "v"
				T.FIELD_GOLD, T.FIELD_PLOW, T.FIELD_GREEN: ch = "f"
				T.FOREST: ch = "F"
			line += ch
		rows.append(line)

	var unit_list: Array = []
	var idx := 0
	for sp in _last_atk_spawns:
		var cls: String = sp[2]
		unit_list.append(GameLogic.make_unit("p_%d" % idx, cls.capitalize(), cls, "player", int(sp[0]), int(sp[1]), 0, false))
		idx += 1
	var has_captain := false
	for sp in _last_def_spawns:
		var cls: String = sp[2]
		if not has_captain and (cls == "knight" or cls == "soldier"):
			cls = "captain"
			has_captain = true
		unit_list.append(GameLogic.make_unit("e_%d" % idx, cls.capitalize(), cls, "enemy", int(sp[0]), int(sp[1]), 0, true))
		idx += 1
	if not has_captain and _last_def_spawns.size() > 0:
		var last_sp = _last_def_spawns[_last_def_spawns.size() - 1]
		unit_list[unit_list.size() - 1] = GameLogic.make_unit("e_%d" % (idx - 1), "Captain", "captain", "enemy", int(last_sp[0]), int(last_sp[1]), 0, true)

	GameLogic.COLS = GRID
	GameLogic.ROWS = GRID
	GameLogic.custom_map_rows = rows
	GameLogic.custom_units = unit_list
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _render_units(spawns: Array, is_attacker: bool) -> void:
	var base_mat := _mat(Color(0.20, 0.52, 0.96) if is_attacker else Color(0.92, 0.24, 0.22), 0.5)
	var body_mat := _mat(Color(0.32, 0.62, 0.98) if is_attacker else Color(0.95, 0.36, 0.32), 0.55)
	var siege_mat := _mat(Color(0.46, 0.30, 0.16), 0.85)
	for sp in spawns:
		var ux: float = float(sp[0]) + 0.5
		var uz: float = float(sp[1]) + 0.5
		var cls: String = sp[2]
		var uy: float = float(sp[3])
		_world.add_child(_cyl(0.38, 0.40, 0.06, 12, base_mat, Vector3(ux, uy + 0.03, uz)))
		if cls == "ram" or cls == "catapult":
			_world.add_child(_box(Vector3(0.55, 0.36, 0.72), siege_mat, Vector3(ux, uy + 0.24, uz)))
		else:
			_world.add_child(_cyl(0.16, 0.20, 0.62, 8, body_mat, Vector3(ux, uy + 0.37, uz)))
			_world.add_child(_cyl(0.12, 0.12, 0.20, 8, body_mat, Vector3(ux, uy + 0.76, uz)))

func _render_grid(grid: Array, elev: Array) -> void:
	var grass_mat := _mat(Color(0.36, 0.56, 0.25), 0.94)
	var stone_mat := _mat(Color(0.68, 0.65, 0.60), 0.90)
	var stone_dark := _mat(Color(0.52, 0.50, 0.47), 0.92)
	var roof_red := _mat(Color(0.76, 0.28, 0.22), 0.86)
	var roof_slate := _mat(Color(0.34, 0.38, 0.44), 0.86)
	var roof_brown := _mat(Color(0.50, 0.36, 0.24), 0.88)
	var road_mat := _mat(Color(0.58, 0.49, 0.36), 0.95)
	var water_mat := _mat(Color(0.16, 0.38, 0.68), 0.35)
	var shallow_mat := _mat(Color(0.28, 0.56, 0.72), 0.45)
	var wood_mat := _mat(Color(0.42, 0.28, 0.16), 0.90)
	var plaster_mat := _mat(Color(0.86, 0.82, 0.72), 0.92)
	var gold_mat := _mat(Color(0.82, 0.68, 0.26), 0.94)
	var plow_mat := _mat(Color(0.40, 0.30, 0.20), 0.96)
	var crop_mat := _mat(Color(0.42, 0.66, 0.28), 0.94)
	var pine_mat := _mat(Color(0.18, 0.38, 0.18), 0.92)

	for z in range(GRID):
		for x in range(GRID):
			var t: int = grid[z][x]
			var h: float = elev[z][x]
			var pos := Vector3(x + 0.5, 0.0, z + 0.5)
			var base_mat := grass_mat
			if t == T.ROAD:
				base_mat = road_mat
			elif t == T.WATER:
				base_mat = water_mat
			elif t == T.SHALLOW:
				base_mat = shallow_mat
			elif t == T.FIELD_GOLD:
				base_mat = gold_mat
			elif t == T.FIELD_PLOW:
				base_mat = plow_mat
			elif t == T.FIELD_GREEN:
				base_mat = crop_mat
			elif t == T.WALL or t == T.TOWER or t == T.KEEP or t == T.GATE:
				base_mat = stone_dark

			_world.add_child(_box(Vector3(TILE, 0.2 + h, TILE), base_mat, Vector3(pos.x, (0.2 + h) * 0.5 - 0.1, pos.z)))

			if t == T.WALL:
				_world.add_child(_box(Vector3(TILE, 1.35, TILE), stone_mat, Vector3(pos.x, h + 0.77, pos.z)))
			elif t == T.GATE:
				_world.add_child(_box(Vector3(0.75, 0.85, 0.25), wood_mat, Vector3(pos.x, h + 0.52, pos.z)))
				_world.add_child(_box(Vector3(TILE, 0.45, TILE), stone_mat, Vector3(pos.x, h + 1.15, pos.z)))
			elif t == T.TOWER:
				_world.add_child(_box(Vector3(1.08, 2.05, 1.08), stone_mat, Vector3(pos.x, h + 1.12, pos.z)))
				var roof := _cyl(0.0, 0.88, 1.05, 4, roof_red, Vector3(pos.x, h + 2.65, pos.z))
				roof.rotation_degrees = Vector3(0, 45, 0)
				_world.add_child(roof)
			elif t == T.KEEP:
				_world.add_child(_box(Vector3(1.06, 2.8, 1.06), stone_mat, Vector3(pos.x, h + 1.5, pos.z)))
				var k_roof := _cyl(0.0, 0.86, 1.15, 4, roof_slate, Vector3(pos.x, h + 3.45, pos.z))
				k_roof.rotation_degrees = Vector3(0, 45, 0)
				_world.add_child(k_roof)
			elif t == T.VILLAGE:
				_world.add_child(_box(Vector3(0.68, 0.48, 0.62), plaster_mat, Vector3(pos.x, h + 0.34, pos.z)))
				var hroof := _cyl(0.0, 0.58, 0.42, 4, roof_brown if _rng.randf() < 0.6 else roof_red, Vector3(pos.x, h + 0.78, pos.z))
				hroof.rotation_degrees = Vector3(0, 45, 0)
				_world.add_child(hroof)
			elif t == T.FOREST:
				_world.add_child(_cyl(0.05, 0.07, 0.45, 6, wood_mat, Vector3(pos.x, h + 0.32, pos.z)))
				_world.add_child(_cyl(0.0, 0.36, 0.95, 6, pine_mat, Vector3(pos.x, h + 0.92, pos.z)))

func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m

func _box(size: Vector3, mat: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi

func _cyl(top_r: float, bot_r: float, h: float, segs: int, mat: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	return mi

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_dist = clamp(_dist - 2.0, 8.0, 60.0)
			_update_cam()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_dist = clamp(_dist + 2.0, 8.0, 60.0)
			_update_cam()
	elif event is InputEventMouseMotion:
		if _orbiting:
			_yaw -= event.relative.x * 0.008
			_pitch = clamp(_pitch - event.relative.y * 0.008, -1.45, -0.15)
			_update_cam()
		elif _panning:
			var right := _cam.global_transform.basis.x
			var up := _cam.global_transform.basis.y
			_target += (-right * event.relative.x + up * event.relative.y) * 0.003 * _dist
			_update_cam()
