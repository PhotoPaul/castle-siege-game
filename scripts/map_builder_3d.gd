class_name MapBuilder3D
extends Node3D

@export var tile_size: float = 1.2

var _tile_nodes: Dictionary = {} # "x,y" -> {"root", "base_mesh", "prop", "fog", "highlight", "fire"}
var _unit_nodes: Dictionary = {} # unit_id -> UnitCard3D
var _gate_hp_lbl: Label3D
var _game_state: GameState
var _ground_shader: Shader
var _arrow_mesh: Mesh

func setup(gs: GameState) -> void:
	_game_state = gs
	_build_grid()
	_build_backdrop()
	# Floating Gate HP label
	_gate_hp_lbl = Label3D.new()
	_gate_hp_lbl.font_size = 38
	_gate_hp_lbl.outline_size = 10
	_gate_hp_lbl.modulate = Color(1.0, 0.88, 0.45)
	_gate_hp_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_gate_hp_lbl.no_depth_test = true
	_gate_hp_lbl.position = Vector3((GameLogic.get_gate_tiles()[0].x + 1.0) * tile_size, 1.45, (GameLogic.get_gate_tiles()[0].y + 0.5) * tile_size)
	add_child(_gate_hp_lbl)
	_gs_connect()
	sync_all()

func _gs_connect() -> void:
	_game_state.state_changed.connect(sync_all)
	_game_state.visibility_updated.connect(sync_all)
	_game_state.floating_text.connect(_spawn_floating_text)
	_game_state.attack_played.connect(_play_attack_animation)
	_game_state.oil_poured.connect(_play_oil_splash)

func _play_oil_splash() -> void:
	var gx: float = (GameLogic.get_gate_tiles()[0].x + 1.0) * tile_size
	var gz: float = (GameLogic.get_gate_tiles()[0].y + 0.85) * tile_size
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(14):
		var drop := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.08, 0.16)
		sm.height = sm.radius * 1.8
		drop.mesh = sm
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color(0.95, rng.randf_range(0.28, 0.52), 0.06, 0.95)
		dm.emission_enabled = true
		dm.emission = Color(1.0, 0.42, 0.08) * 1.2
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		drop.material_override = dm
		var start_p := Vector3(gx + rng.randf_range(-0.9, 0.9), 1.55, gz + rng.randf_range(-0.2, 0.25))
		var end_p := Vector3(start_p.x + rng.randf_range(-0.45, 0.45), 0.06, start_p.z + rng.randf_range(0.15, 0.85))
		drop.position = start_p
		add_child(drop)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(drop, "position", end_p, rng.randf_range(0.45, 0.65)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(dm, "albedo_color:a", 0.0, 0.25).set_delay(0.42)
		tw.chain().tween_callback(drop.queue_free)

func _play_attack_animation(attacker_id: String, attacker_cls: String, from_pos: Vector2i, to_pos: Vector2i, shot_mode: String = "") -> void:
	var start_w := tile_world_pos(from_pos.x, from_pos.y)
	var end_w := tile_world_pos(to_pos.x, to_pos.y)
	var dist := GameLogic.manhattan(from_pos, to_pos)
	if (attacker_cls == "archer" or attacker_cls == "catapult") and dist > 1:
		if attacker_cls == "archer" and _unit_nodes.has(attacker_id):
			_unit_nodes[attacker_id].play_ranged_shot(end_w)
			# Wait for the exact draw.fbx duration (1.03s) before releasing the arrow with recoil.fbx
			await get_tree().create_timer(1.03).timeout
		elif attacker_cls == "catapult" and _unit_nodes.has(attacker_id):
			_unit_nodes[attacker_id].play_ranged_shot(end_w)
			# Release projectile at exact crossbar slam moment (0.17s at 0.5x speed = 0.34s)
			await get_tree().create_timer(0.34).timeout
		var p_start := start_w + Vector3(0, 0.75, 0)
		var p_end := end_w + Vector3(0, 0.65, 0)
		var arc_h: float = 1.1 + dist * 0.35
		if attacker_cls == "catapult" and shot_mode == "scatter":
			# Cluster of 6 gravel stones fanning out along the arc
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			for i in range(6):
				var pebble := MeshInstance3D.new()
				var pm := SphereMesh.new()
				pm.radius = 0.065
				pm.height = 0.13
				pebble.mesh = pm
				pebble.material_override = _make_mat(Color(0.46, 0.44, 0.40))
				pebble.position = p_start
				add_child(pebble)
				var spread := Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.1, 0.2), rng.randf_range(-0.55, 0.55))
				var pe_end := p_end + spread
				var twp := create_tween()
				twp.tween_method(func(t: float):
					var pos := p_start.lerp(pe_end, t)
					pos.y += sin(t * PI) * (arc_h + rng.randf_range(-0.15, 0.15))
					pebble.position = pos
				, 0.0, 1.0, rng.randf_range(0.85, 1.05))
				twp.tween_callback(pebble.queue_free)
			return
		# Single projectile: arrow, boulder, or flaming fire pot
		var proj := Node3D.new()
		var mesh_inst := MeshInstance3D.new()
		if attacker_cls == "archer":
			if _arrow_mesh == null and ResourceLoader.exists("res://assets/models/archer/archer.fbx"):
				var ap := (load("res://assets/models/archer/archer.fbx") as PackedScene).instantiate()
				var an := ap.find_child("Erika_Archer_Eyes_Mesh", true, false) as MeshInstance3D
				if an != null and an.mesh != null:
					_arrow_mesh = an.mesh
				ap.free()
			if _arrow_mesh != null:
				mesh_inst.mesh = _arrow_mesh
				mesh_inst.scale = Vector3.ONE * 0.85
			else:
				var shaft := CylinderMesh.new()
				shaft.top_radius = 0.025
				shaft.bottom_radius = 0.025
				shaft.height = 0.55
				mesh_inst.mesh = shaft
				mesh_inst.rotation_degrees = Vector3(90, 0, 0)
				mesh_inst.material_override = _make_mat(Color(0.88, 0.76, 0.48))
		elif shot_mode == "fire":
			var pot := SphereMesh.new()
			pot.radius = 0.15
			pot.height = 0.30
			mesh_inst.mesh = pot
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = Color(1.0, 0.45, 0.08)
			fmat.emission_enabled = true
			fmat.emission = Color(1.0, 0.38, 0.05) * 1.8
			mesh_inst.material_override = fmat
		else:
			var stone := SphereMesh.new()
			stone.radius = 0.17
			stone.height = 0.34
			mesh_inst.mesh = stone
			mesh_inst.material_override = _make_mat(Color(0.32, 0.32, 0.34))
		proj.add_child(mesh_inst)
		proj.position = p_start
		add_child(proj)
		var tw := create_tween()
		tw.tween_method(func(t: float):
			var pos := p_start.lerp(p_end, t)
			pos.y += sin(t * PI) * arc_h
			var next_t: float = min(1.0, t + 0.04)
			var next_pos := p_start.lerp(p_end, next_t)
			next_pos.y += sin(next_t * PI) * arc_h
			proj.position = pos
			if next_pos.distance_to(pos) > 0.001:
				proj.look_at(next_pos, Vector3.UP)
		, 0.0, 1.0, 0.80 if attacker_cls == "archer" else 1.15)
		tw.tween_callback(proj.queue_free)
	elif _unit_nodes.has(attacker_id):
		var card: UnitCard3D = _unit_nodes[attacker_id]
		if attacker_cls == "medic" and shot_mode == "heal":
			card.play_heal_anim(end_w)
		else:
			card.play_melee_bounce(end_w)

func _spawn_floating_text(x: int, y: int, text: String, kind: String) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 58
	lbl.outline_size = 14
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 20
	lbl.outline_render_priority = 19
	match kind:
		"crit": lbl.modulate = Color(1.0, 0.85, 0.15)
		"hit": lbl.modulate = Color(1.0, 0.35, 0.30)
		"miss": lbl.modulate = Color(0.92, 0.94, 0.98)
		"block": lbl.modulate = Color(0.55, 0.82, 1.0)
		"heal": lbl.modulate = Color(0.35, 1.0, 0.45)
		"fire": lbl.modulate = Color(1.0, 0.50, 0.10)
		"kill": lbl.modulate = Color(1.0, 0.18, 0.18)
		_: lbl.modulate = Color(1.0, 1.0, 1.0)
	var start_pos := tile_world_pos(x, y) + Vector3(0, 1.85, 0)
	lbl.position = start_pos
	add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", start_pos + Vector3(0, 1.05, 0), 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.9).set_delay(0.7)
	tw.chain().tween_callback(lbl.queue_free)

func tile_world_pos(x: int, y: int) -> Vector3:
	var ch := GameLogic.terrain_char(x, y, _game_state.destroyed_walls)
	var h := 0.0
	if ch == "#" or ch == "T":
		h = 0.95
	elif ch == "^":
		h = 0.60
	elif ch == "K":
		h = 1.65
	return Vector3((x + 0.5) * tile_size, h, (y + 0.5) * tile_size)

var _mat_cache: Dictionary = {}

func _make_mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	if color.a >= 0.999:
		var key := "%s_%.2f" % [color.to_html(false), roughness]
		if _mat_cache.has(key):
			return _mat_cache[key]
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_mat_cache[key] = m
		return m
	var m_alpha := StandardMaterial3D.new()
	m_alpha.albedo_color = color
	m_alpha.roughness = roughness
	return m_alpha

var _terrain_mats: Dictionary = {}

func _get_ground_shader() -> Shader:
	if _ground_shader != null:
		return _ground_shader
	_ground_shader = Shader.new()
	_ground_shader.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 fallback_color : source_color = vec4(0.28, 0.44, 0.24, 1.0);
uniform float use_texture = 1.0;
uniform float tile_size = 1.2;
uniform float saturation = 0.72;
uniform float value_scale = 0.78;
uniform float macro_strength = 0.08;
uniform float grid_opacity = 0.14;
uniform float grid_width = 0.032;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = use_texture > 0.5 ? texture(albedo_tex, UV).rgb : fallback_color.rgb;
	// Color & Value pass: desaturate and lower value for figure-ground separation
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation) * value_scale;
	// World-space macro variation to break up repeating tile stamps
	float n1 = value_noise(v_world_pos.xz * 0.42);
	float n2 = value_noise(v_world_pos.xz * 1.35 + vec2(11.3, 7.1));
	float macro = (n1 * 0.65 + n2 * 0.35 - 0.5) * 2.0 * macro_strength;
	col *= (1.0 + macro);
	// Separate thin low-opacity tactical grid overlay
	vec2 cell_uv = fract(v_world_pos.xz / tile_size);
	vec2 dist_edge = min(cell_uv, 1.0 - cell_uv);
	float edge = min(dist_edge.x, dist_edge.y);
	float grid_mask = 1.0 - smoothstep(0.0, grid_width, edge);
	col = mix(col, col * 0.35, grid_mask * grid_opacity);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
}
"""
	return _ground_shader

func _get_terrain_mat(ch: String) -> ShaderMaterial:
	if _terrain_mats.has(ch):
		return _terrain_mats[ch]
	var m := ShaderMaterial.new()
	m.shader = _get_ground_shader()
	m.set_shader_parameter("tile_size", tile_size)
	var path := _terrain_texture_path(ch)
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			m.set_shader_parameter("albedo_tex", tex)
			m.set_shader_parameter("use_texture", 1.0)
		else:
			m.set_shader_parameter("fallback_color", _terrain_color(ch))
			m.set_shader_parameter("use_texture", 0.0)
	else:
		m.set_shader_parameter("fallback_color", _terrain_color(ch))
		m.set_shader_parameter("use_texture", 0.0)
	_terrain_mats[ch] = m
	return m

func _terrain_texture_path(ch: String) -> String:
	match ch:
		"C": return "res://assets/textures/ground_courtyard.png"
		"K": return "res://assets/textures/ground_keep.png"
		"#": return "res://assets/textures/ground_wall.png"
		"T": return "res://assets/textures/ground_tower.png"
		"G": return "res://assets/textures/ground_gate.png"
		"~": return "res://assets/textures/ground_water.png"
		"s": return "res://assets/textures/ground_ford.png"
		"r": return "res://assets/textures/ground_road.png"
		"f": return "res://assets/textures/ground_forest.png"
		"^": return "res://assets/textures/ground_hill.png"
		"m": return "res://assets/textures/ground_mud.png"
		"v": return "res://assets/textures/ground_village.png"
		"F": return "res://assets/textures/ground_wheat.png"
		"R": return "res://assets/textures/ground_rubble.png"
		_: return "res://assets/textures/ground_grass.png"

func _build_grid() -> void:
	for y in range(GameLogic.ROWS):
		for x in range(GameLogic.COLS):
			var ch := GameLogic.terrain_char(x, y)
			var root := Node3D.new()
			root.position = Vector3((x + 0.5) * tile_size, 0.0, (y + 0.5) * tile_size)
			add_child(root)

			var base := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(tile_size, 0.16, tile_size)
			base.mesh = bmesh
			base.position = Vector3(0, -0.08, 0)
			base.material_override = _get_terrain_mat(ch)
			root.add_child(base)

			var prop := _build_prop(ch)
			if prop != null:
				if ch == "#":
					var wchars := ["#", "T", "G"]
					var ext_chars := ["~", "s", ".", "f", "F", "v", "r", "^", "m"]
					var has_ns: bool = wchars.has(GameLogic.terrain_char(x, y - 1)) or wchars.has(GameLogic.terrain_char(x, y + 1))
					var has_ew: bool = wchars.has(GameLogic.terrain_char(x - 1, y)) or wchars.has(GameLogic.terrain_char(x + 1, y))
					if has_ns and not has_ew:
						var east_out: bool = ext_chars.has(GameLogic.terrain_char(x + 1, y))
						var west_out: bool = ext_chars.has(GameLogic.terrain_char(x - 1, y))
						if east_out and not west_out:
							prop.rotation.y = PI * 0.5
						else:
							prop.rotation.y = -PI * 0.5
					else:
						var north_out: bool = ext_chars.has(GameLogic.terrain_char(x, y - 1))
						var south_out: bool = ext_chars.has(GameLogic.terrain_char(x, y + 1))
						if north_out and not south_out:
							prop.rotation.y = PI
						else:
							prop.rotation.y = 0.0
				root.add_child(prop)

			# Tile selection / reachable / attack highlight
			var hl := MeshInstance3D.new()
			var hmesh := BoxMesh.new()
			hmesh.size = Vector3(tile_size * 0.92, 0.04, tile_size * 0.92)
			hl.mesh = hmesh
			hl.position = Vector3(0, 0.04, 0)
			hl.visible = false
			root.add_child(hl)

			# Move cost number shown on reachable tiles (always faces camera upright)
			var cost_lbl := Label3D.new()
			cost_lbl.font_size = 56
			cost_lbl.outline_size = 12
			cost_lbl.modulate = Color(1.0, 0.96, 0.72)
			cost_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			cost_lbl.no_depth_test = true
			cost_lbl.position = Vector3(0, 0.22, 0)
			cost_lbl.visible = false
			root.add_child(cost_lbl)

			# Fog shroud (flat 2D overlay)
			var fog := MeshInstance3D.new()
			var fmesh := BoxMesh.new()
			fmesh.size = Vector3(tile_size * 1.0, 0.02, tile_size * 1.0)
			fog.mesh = fmesh
			fog.position = Vector3(0, 0.06, 0)
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = Color(0.05, 0.06, 0.08, 0.92)
			fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fog.material_override = fmat
			fog.visible = false
			root.add_child(fog)

			# Fire / Smoke marker
			var fire := MeshInstance3D.new()
			var cmesh := CylinderMesh.new()
			cmesh.top_radius = 0.05
			cmesh.bottom_radius = 0.28
			cmesh.height = 0.65
			fire.mesh = cmesh
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(1.0, 0.42, 0.08)
			cmat.emission_enabled = true
			cmat.emission = Color(1.0, 0.35, 0.05) * 1.4
			fire.material_override = cmat
			fire.position = Vector3(0, 0.45, 0)
			fire.visible = false
			root.add_child(fire)

			# 3D wooden siege ladder propped against wall or Keep face
			var ladder: Node3D = null
			if ch == "#" or ch == "K":
				ladder = Node3D.new()
				var lmat := _make_mat(Color(0.54, 0.36, 0.16))
				for rx in [-0.22, 0.22]:
					var rail := MeshInstance3D.new()
					var rm := BoxMesh.new()
					rm.size = Vector3(0.06, 1.18, 0.06)
					rail.mesh = rm
					rail.position = Vector3(rx, 0.52, 0.68)
					rail.rotation_degrees = Vector3(-12, 0, 0)
					rail.material_override = lmat
					ladder.add_child(rail)
				for i in range(4):
					var rung := MeshInstance3D.new()
					var rgm := BoxMesh.new()
					rgm.size = Vector3(0.46, 0.05, 0.05)
					rung.mesh = rgm
					var frac := float(i + 1) / 5.0
					rung.position = Vector3(0, 0.10 + frac * 0.88, 0.76 - frac * 0.17)
					rung.material_override = lmat
					ladder.add_child(rung)
				ladder.visible = false
				root.add_child(ladder)

			# Dropped arrow bundle / quiver marker
			var quiver := Node3D.new()
			var q_mat := _make_mat(Color(0.56, 0.34, 0.16), 0.78)
			var f_mat := _make_mat(Color(0.95, 0.85, 0.35), 0.65)
			var q_bag := MeshInstance3D.new()
			var qm := CylinderMesh.new()
			qm.top_radius = 0.08
			qm.bottom_radius = 0.065
			qm.height = 0.24
			q_bag.mesh = qm
			q_bag.position = Vector3(0.0, 0.10, 0.0)
			q_bag.rotation_degrees = Vector3(0, 0, 28)
			q_bag.material_override = q_mat
			quiver.add_child(q_bag)
			for ax in [-0.04, 0.0, 0.04]:
				var shaft := MeshInstance3D.new()
				var sm := CylinderMesh.new()
				sm.top_radius = 0.015
				sm.bottom_radius = 0.015
				sm.height = 0.34
				shaft.mesh = sm
				shaft.position = Vector3(ax - 0.06, 0.20, ax * 0.6)
				shaft.rotation_degrees = Vector3(0, 0, 28)
				shaft.material_override = f_mat
				quiver.add_child(shaft)
			quiver.visible = false
			root.add_child(quiver)

			var k := GameLogic.tile_key(x, y)
			_tile_nodes[k] = {
				"root": root,
				"base": base,
				"prop": prop,
				"fog": fog,
				"hl": hl,
				"cost_lbl": cost_lbl,
				"fire": fire,
				"ladder": ladder,
				"quiver": quiver,
				"ch": ch,
			}

func _build_backdrop() -> void:
	var backdrop := Node3D.new()
	backdrop.name = "WorldBackdrop"
	add_child(backdrop)

	var board_w: float = GameLogic.COLS * tile_size
	var board_h: float = GameLogic.ROWS * tile_size
	var center := Vector3(board_w * 0.5, 0.0, board_h * 0.5)

	# Seamless matte green ground apron continuing straight out with no border
	var apron := MeshInstance3D.new()
	var ap_mesh := PlaneMesh.new()
	ap_mesh.size = Vector2(200.0, 200.0)
	apron.mesh = ap_mesh
	apron.position = Vector3(center.x, -0.025, center.z)
	var ap_mat := _make_mat(Color(0.32, 0.48, 0.23), 0.96)
	ap_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	apron.material_override = ap_mat
	backdrop.add_child(apron)

	# Low-poly faceted rolling hills on left/right flanks (keeps center sky open!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg_x := 36
	var seg_z := 28
	var span_x := 92.0
	var span_z := 76.0
	var start_x := center.x - span_x * 0.5
	var start_z := center.z - span_z * 0.5 - 6.0
	var dx := span_x / seg_x
	var dz := span_z / seg_z
	var pts := []
	for iz in range(seg_z + 1):
		var row := []
		for ix in range(seg_x + 1):
			var wx := start_x + ix * dx
			var wz := start_z + iz * dz
			var h := _backdrop_hill_height(wx, wz, board_w, board_h, center)
			row.append(Vector3(wx, h, wz))
		pts.append(row)
	for iz in range(seg_z):
		for ix in range(seg_x):
			var p00: Vector3 = pts[iz][ix]
			var p10: Vector3 = pts[iz][ix + 1]
			var p01: Vector3 = pts[iz + 1][ix]
			var p11: Vector3 = pts[iz + 1][ix + 1]
			if p00.y <= -0.05 and p10.y <= -0.05 and p01.y <= -0.05 and p11.y <= -0.05:
				continue
			# Triangle 1 (flat normal)
			var n1 := (p11 - p00).cross(p10 - p00).normalized()
			var c1 := Color(0.32, 0.48, 0.22).lerp(Color(0.42, 0.56, 0.26), clamp((p00.y + p10.y + p11.y) / 14.0, 0.0, 1.0))
			st.set_normal(n1); st.set_color(c1); st.add_vertex(p00)
			st.set_normal(n1); st.set_color(c1); st.add_vertex(p10)
			st.set_normal(n1); st.set_color(c1); st.add_vertex(p11)
			# Triangle 2 (flat normal)
			var n2 := (p01 - p00).cross(p11 - p00).normalized()
			var c2 := Color(0.30, 0.46, 0.21).lerp(Color(0.40, 0.54, 0.25), clamp((p00.y + p11.y + p01.y) / 14.0, 0.0, 1.0))
			st.set_normal(n2); st.set_color(c2); st.add_vertex(p00)
			st.set_normal(n2); st.set_color(c2); st.add_vertex(p11)
			st.set_normal(n2); st.set_color(c2); st.add_vertex(p01)
	var hill_mesh := MeshInstance3D.new()
	hill_mesh.mesh = st.commit()
	var hmat := StandardMaterial3D.new()
	hmat.vertex_color_use_as_albedo = true
	hmat.roughness = 0.96
	hmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	hill_mesh.material_override = hmat
	backdrop.add_child(hill_mesh)

	# Outer castle skyline behind row 0 (only for the default siege map; custom generated maps are self-contained)
	if GameLogic.custom_map_rows.is_empty():
		var stone_mat := _make_mat(Color(0.68, 0.65, 0.60), 0.92)
		var dark_stone_mat := _make_mat(Color(0.50, 0.49, 0.47), 0.92)
		var roof_red_mat := _make_mat(Color(0.76, 0.28, 0.22), 0.88)
		var roof_slate_mat := _make_mat(Color(0.38, 0.42, 0.48), 0.88)
		var wall_parts := [
			[Vector3(center.x + 2.2, 2.2, -3.2), Vector3(3.4, 4.4, 2.6), stone_mat],
			[Vector3(center.x - 1.4, 1.5, -2.6), Vector3(2.8, 3.0, 2.2), dark_stone_mat],
			[Vector3(center.x - 4.8, 1.4, -2.2), Vector3(1.8, 2.8, 1.8), stone_mat],
			[Vector3(center.x + 5.8, 1.5, -2.2), Vector3(1.8, 3.0, 1.8), stone_mat],
			[Vector3(-0.6, 1.3, -1.8), Vector3(1.6, 2.6, 1.6), stone_mat],
			[Vector3(board_w + 0.6, 1.3, -1.8), Vector3(1.6, 2.6, 1.6), stone_mat],
			[Vector3(center.x, 1.0, -4.4), Vector3(board_w + 1.8, 2.0, 0.8), dark_stone_mat],
			# Perpendicular side curtain walls (areas 2 & 3) enclosing the courtyard
			[Vector3(0.05, 0.52, 1.75), Vector3(0.75, 1.04, 7.2), stone_mat],
			[Vector3(board_w - 0.05, 0.52, 1.75), Vector3(0.75, 1.04, 7.2), stone_mat],
		]
		for wp in wall_parts:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = wp[1]
			m.mesh = bm
			m.position = wp[0]
			m.material_override = wp[2]
			backdrop.add_child(m)
		# Battlements along both perpendicular side walls
		for sx in [0.05, board_w - 0.05]:
			for bi in range(8):
				var merlon := MeshInstance3D.new()
				var mm := BoxMesh.new()
				mm.size = Vector3(0.32, 0.28, 0.44)
				merlon.mesh = mm
				merlon.position = Vector3(sx, 1.16, -1.2 + bi * 0.88)
				merlon.material_override = stone_mat
				backdrop.add_child(merlon)
		var roof_specs := [
			[Vector3(center.x + 2.2, 4.9, -3.2), 2.3, 1.4, roof_slate_mat],
			[Vector3(center.x - 4.8, 3.35, -2.2), 1.35, 1.3, roof_red_mat],
			[Vector3(center.x + 5.8, 3.55, -2.2), 1.35, 1.3, roof_red_mat],
			[Vector3(-0.6, 3.15, -1.8), 1.25, 1.2, roof_red_mat],
			[Vector3(board_w + 0.6, 3.15, -1.8), 1.25, 1.2, roof_red_mat],
		]
		for rs in roof_specs:
			var r := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = rs[1]
			cm.height = rs[2]
			cm.radial_segments = 4
			r.mesh = cm
			r.position = rs[0]
			r.rotation_degrees = Vector3(0, 45, 0)
			r.material_override = rs[3]
			backdrop.add_child(r)

	# Low-poly puffy white clouds in the blue sky behind the castle
	var cloud_mat := _make_mat(Color(0.95, 0.97, 0.99), 0.98)
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cloud_centers := [
		Vector3(center.x - 16.0, 12.5, -28.0),
		Vector3(center.x - 2.0, 15.0, -34.0),
		Vector3(center.x + 16.0, 13.5, -30.0),
		Vector3(center.x + 28.0, 11.5, -26.0),
	]
	for cc in cloud_centers:
		var cnode := Node3D.new()
		cnode.position = cc
		for puff in [Vector4(0, 0, 0, 2.2), Vector4(-2.0, -0.35, 0.2, 1.5), Vector4(2.1, -0.3, -0.1, 1.65), Vector4(0.9, 0.6, 0.1, 1.4)]:
			var pm := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = puff.w
			sm.height = puff.w * 1.25
			sm.radial_segments = 8
			sm.rings = 5
			pm.mesh = sm
			pm.position = Vector3(puff.x, puff.y, puff.z)
			pm.material_override = cloud_mat
			cnode.add_child(pm)
		backdrop.add_child(cnode)

	# Varied low-poly trees (pine + broadleaf) and small grey boulders on flanking hills
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.10
	trunk_mesh.bottom_radius = 0.14
	trunk_mesh.height = 0.65
	var pine_mesh_1 := CylinderMesh.new()
	pine_mesh_1.top_radius = 0.0
	pine_mesh_1.bottom_radius = 0.62
	pine_mesh_1.height = 1.15
	var pine_mesh_2 := CylinderMesh.new()
	pine_mesh_2.top_radius = 0.0
	pine_mesh_2.bottom_radius = 0.45
	pine_mesh_2.height = 0.95
	var round_mesh := SphereMesh.new()
	round_mesh.radius = 0.52
	round_mesh.height = 0.95
	round_mesh.radial_segments = 7
	round_mesh.rings = 4
	var trunk_mat := _make_mat(Color(0.32, 0.22, 0.14), 0.95)
	var pine_mat := _make_mat(Color(0.18, 0.36, 0.18), 0.95)
	var round_mat := _make_mat(Color(0.28, 0.46, 0.20), 0.95)
	var rock_mat := _make_mat(Color(0.50, 0.51, 0.52), 0.96)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	for i in range(105):
		var side := i % 3
		var tx := 0.0
		var tz := 0.0
		if side == 0: # west
			tx = rng.randf_range(-19.0, -1.8)
			tz = rng.randf_range(-10.0, board_h + 12.0)
		elif side == 1: # east
			tx = rng.randf_range(board_w + 1.8, board_w + 19.0)
			tz = rng.randf_range(-10.0, board_h + 12.0)
		else: # south (area 1 — filled for when camera rotates)
			tx = rng.randf_range(-14.0, board_w + 14.0)
			tz = rng.randf_range(board_h + 1.8, board_h + 16.0)
		var ty: float = max(0.0, _backdrop_hill_height(tx, tz, board_w, board_h, center))
		var sc := rng.randf_range(0.85, 1.45)
		var tree := Node3D.new()
		tree.position = Vector3(tx, ty - 0.05, tz)
		tree.scale = Vector3.ONE * sc
		var tr := MeshInstance3D.new()
		tr.mesh = trunk_mesh
		tr.position = Vector3(0, 0.32, 0)
		tr.material_override = trunk_mat
		tree.add_child(tr)
		if i % 3 == 0:
			var bl := MeshInstance3D.new()
			bl.mesh = round_mesh
			bl.position = Vector3(0, 0.95, 0)
			bl.material_override = round_mat
			tree.add_child(bl)
		else:
			var p1 := MeshInstance3D.new()
			p1.mesh = pine_mesh_1
			p1.position = Vector3(0, 0.95, 0)
			p1.material_override = pine_mat
			tree.add_child(p1)
			var p2 := MeshInstance3D.new()
			p2.mesh = pine_mesh_2
			p2.position = Vector3(0, 1.50, 0)
			p2.material_override = pine_mat
			tree.add_child(p2)
		backdrop.add_child(tree)

	for i in range(18):
		var rx := rng.randf_range(-14.0, -1.5) if (i % 2 == 0) else rng.randf_range(board_w + 1.5, board_w + 14.0)
		var rz := rng.randf_range(-4.0, board_h + 4.0)
		var ry: float = max(0.0, _backdrop_hill_height(rx, rz, board_w, board_h, center))
		var rock := MeshInstance3D.new()
		var rm := SphereMesh.new()
		rm.radius = rng.randf_range(0.28, 0.55)
		rm.height = rm.radius * 1.1
		rm.radial_segments = 6
		rm.rings = 3
		rock.mesh = rm
		rock.position = Vector3(rx, ry + 0.08, rz)
		rock.material_override = rock_mat
		backdrop.add_child(rock)

func _backdrop_hill_height(wx: float, wz: float, board_w: float, board_h: float, _center: Vector3) -> float:
	# Keep the playable board and central castle sky corridor flat/open,
	# while rolling hills surround West, East, and South (area 1).
	var dist_x := 0.0
	if wx < -0.5:
		dist_x = -0.5 - wx
	elif wx > board_w + 0.5:
		dist_x = wx - (board_w + 0.5)
	var dist_s := 0.0
	if wz > board_h + 1.2:
		dist_s = wz - (board_h + 1.2)
	var dist_n := 0.0
	if wz < -5.2:
		dist_n = -5.2 - wz
	var d: float = max(max(dist_x, dist_s * 0.72), dist_n * 0.72)
	if d <= 0.0:
		return -0.2
	var rise: float = clamp(d / 18.0, 0.0, 1.0)
	var wave: float = 0.55 + 0.45 * sin(wx * 0.17 + wz * 0.13) + 0.25 * cos(wz * 0.23 - wx * 0.11)
	var h: float = rise * rise * 5.8 * wave
	return h
func _terrain_color(ch: String) -> Color:
	match ch:
		"C": return Color(0.56, 0.54, 0.48)
		"K": return Color(0.64, 0.60, 0.52)
		"#": return Color(0.42, 0.42, 0.44)
		"T": return Color(0.38, 0.38, 0.41)
		"G": return Color(0.38, 0.28, 0.18)
		"~": return Color(0.18, 0.40, 0.62)
		"s": return Color(0.30, 0.52, 0.66)
		"r": return Color(0.58, 0.50, 0.38)
		"f": return Color(0.20, 0.36, 0.18)
		"^": return Color(0.38, 0.44, 0.26)
		"m": return Color(0.36, 0.30, 0.22)
		"v": return Color(0.50, 0.46, 0.32)
		"F": return Color(0.76, 0.66, 0.28)
		"R": return Color(0.40, 0.38, 0.36)
		_: return Color(0.28, 0.48, 0.24)

func _build_prop(ch: String) -> Node3D:
	var n := Node3D.new()
	match ch:
		"#":
			var wall := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(tile_size * 0.96, 0.95, tile_size * 0.78)
			wall.mesh = wm
			wall.position = Vector3(0, 0.475, 0)
			wall.material_override = _make_mat(Color(0.52, 0.50, 0.47))
			n.add_child(wall)
			for ox in [-0.32, 0.0, 0.32]:
				var merlon := MeshInstance3D.new()
				var mm := BoxMesh.new()
				mm.size = Vector3(0.2, 0.22, 0.2)
				merlon.mesh = mm
				merlon.position = Vector3(ox, 1.05, 0.25)
				merlon.material_override = _make_mat(Color(0.48, 0.46, 0.43))
				n.add_child(merlon)
		"T":
			var tower := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(tile_size * 0.9, 1.45, tile_size * 0.9)
			tower.mesh = tm
			tower.position = Vector3(0, 0.725, 0)
			tower.material_override = _make_mat(Color(0.45, 0.43, 0.41))
			n.add_child(tower)
			# Flat battlemented merlons around all 4 edges (open top so archers stand cleanly)
			var m_mat := _make_mat(Color(0.55, 0.54, 0.52), 0.90)
			for side_z in [-tile_size * 0.42, tile_size * 0.42]:
				for mx in [-tile_size * 0.30, 0.0, tile_size * 0.30]:
					var m := MeshInstance3D.new()
					var mm := BoxMesh.new()
					mm.size = Vector3(tile_size * 0.18, 0.22, tile_size * 0.14)
					m.mesh = mm
					m.position = Vector3(mx, 1.56, side_z)
					m.material_override = m_mat
					n.add_child(m)
			for side_x in [-tile_size * 0.42, tile_size * 0.42]:
				var m2 := MeshInstance3D.new()
				var mm2 := BoxMesh.new()
				mm2.size = Vector3(tile_size * 0.14, 0.22, tile_size * 0.18)
				m2.mesh = mm2
				m2.position = Vector3(side_x, 1.56, 0.0)
				m2.material_override = m_mat
				n.add_child(m2)
		"K":
			var keep := MeshInstance3D.new()
			var km := BoxMesh.new()
			km.size = Vector3(tile_size * 0.92, 1.65, tile_size * 0.92)
			keep.mesh = km
			keep.position = Vector3(0, 0.825, 0)
			keep.material_override = _make_mat(Color(0.62, 0.58, 0.50))
			n.add_child(keep)
			var banner := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 0.85, 0.4)
			banner.mesh = bm
			banner.position = Vector3(0.0, 2.05, 0.0)
			banner.material_override = _make_mat(Color(0.75, 0.15, 0.15))
			n.add_child(banner)
		"G":
			var gate := MeshInstance3D.new()
			var gm := BoxMesh.new()
			gm.size = Vector3(tile_size * 0.94, 0.88, 0.28)
			gate.mesh = gm
			gate.position = Vector3(0, 0.44, 0)
			gate.material_override = _make_mat(Color(0.36, 0.22, 0.12))
			n.add_child(gate)
			var lintel := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(tile_size * 0.96, 0.26, tile_size * 0.78)
			lintel.mesh = lm
			lintel.position = Vector3(0, 0.84, 0)
			lintel.material_override = _make_mat(Color(0.52, 0.50, 0.47))
			n.add_child(lintel)
			for ox in [-0.32, 0.0, 0.32]:
				var gm2 := MeshInstance3D.new()
				var mm2 := BoxMesh.new()
				mm2.size = Vector3(0.2, 0.22, 0.2)
				gm2.mesh = mm2
				gm2.position = Vector3(ox, 1.07, 0.25)
				gm2.material_override = _make_mat(Color(0.48, 0.46, 0.43))
				n.add_child(gm2)
		"^":
			var hill := MeshInstance3D.new()
			var hm := CylinderMesh.new()
			hm.top_radius = 0.28
			hm.bottom_radius = tile_size * 0.56
			hm.height = 0.6
			hm.radial_segments = 6
			hill.mesh = hm
			hill.position = Vector3(0, 0.3, 0)
			hill.material_override = _make_mat(Color(0.42, 0.46, 0.30))
			n.add_child(hill)
		"f":
			for pos in [Vector3(-0.24, 0, -0.18), Vector3(0.22, 0, 0.16), Vector3(0.18, 0, -0.24)]:
				var trunk := MeshInstance3D.new()
				var trm := CylinderMesh.new()
				trm.top_radius = 0.06
				trm.bottom_radius = 0.08
				trm.height = 0.32
				trunk.mesh = trm
				trunk.position = pos + Vector3(0, 0.16, 0)
				trunk.material_override = _make_mat(Color(0.34, 0.22, 0.12))
				n.add_child(trunk)
				var foliage := MeshInstance3D.new()
				var fm := CylinderMesh.new()
				fm.top_radius = 0.03
				fm.bottom_radius = 0.26
				fm.height = 0.58
				fm.radial_segments = 6
				foliage.mesh = fm
				foliage.position = pos + Vector3(0, 0.52, 0)
				foliage.material_override = _make_mat(Color(0.14, 0.38, 0.16))
				n.add_child(foliage)
		"v":
			var house := MeshInstance3D.new()
			var hbm := BoxMesh.new()
			hbm.size = Vector3(0.62, 0.42, 0.56)
			house.mesh = hbm
			house.position = Vector3(0, 0.21, 0)
			house.material_override = _make_mat(Color(0.76, 0.68, 0.54))
			n.add_child(house)
			var roof := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.04
			rm.bottom_radius = 0.48
			rm.height = 0.34
			rm.radial_segments = 4
			roof.mesh = rm
			roof.position = Vector3(0, 0.58, 0)
			roof.rotation.y = PI * 0.25
			roof.material_override = _make_mat(Color(0.58, 0.28, 0.16))
			n.add_child(roof)
		_:
			n.queue_free()
			return null
	return n

func reload_units() -> void:
	for uid in _unit_nodes:
		var node: Node = _unit_nodes[uid]
		if node != null:
			node.queue_free()
	_unit_nodes.clear()
	sync_all()

func sync_all() -> void:
	if _game_state == null:
		return

	if _gate_hp_lbl != null:
		var gvis := _game_state.tile_visibility(GameLogic.get_gate_tiles()[0].x, GameLogic.get_gate_tiles()[0].y)
		if gvis == "unexplored":
			_gate_hp_lbl.visible = false
		else:
			var ghp: int = _game_state.gate_hp if gvis == "visible" else int(_game_state.tile_snapshot(GameLogic.get_gate_tiles()[0].x, GameLogic.get_gate_tiles()[0].y).gate_hp)
			_gate_hp_lbl.visible = ghp > 0
			_gate_hp_lbl.text = "GATE %d/%d" % [ghp, _game_state.max_gate_hp]

	var target_keys: Dictionary = {}
	for t in _game_state.attack_targets:
		target_keys[GameLogic.tile_key(t.x, t.y)] = true
	var heal_keys: Dictionary = {}
	for h in _game_state.heal_targets:
		heal_keys[GameLogic.tile_key(h.x, h.y)] = true

	for y in range(GameLogic.ROWS):
		for x in range(GameLogic.COLS):
			var k := GameLogic.tile_key(x, y)
			var tn: Dictionary = _tile_nodes[k]
			var vis := _game_state.tile_visibility(x, y)
			var snap := _game_state.tile_snapshot(x, y)

			var fog: MeshInstance3D = tn.fog
			var prop: Node3D = tn.prop
			var fire: MeshInstance3D = tn.fire
			var hl: MeshInstance3D = tn.hl
			var cost_lbl: Label3D = tn.cost_lbl
			var ladder: Node3D = tn.ladder
			var tile_top_y: float = tile_world_pos(x, y).y
			hl.position.y = tile_top_y + 0.02
			cost_lbl.position.y = tile_top_y + 0.22
			fire.position.y = tile_top_y + 0.35
			var quiver: Node3D = tn.quiver
			quiver.position.y = tile_top_y + 0.06

			if vis == "unexplored":
				fog.visible = true
				fog.material_override.albedo_color = Color(0.05, 0.06, 0.08, 0.94)
				fire.visible = false
				quiver.visible = false
				if ladder != null:
					ladder.visible = false
				if prop != null:
					prop.visible = false
			elif vis == "discovered":
				# Dimmed, showing FROZEN last-known snapshot
				fog.visible = true
				fog.material_override.albedo_color = Color(0.05, 0.06, 0.08, 0.48)
				if ladder != null:
					ladder.visible = bool(snap.has_ladder)
					ladder.rotation_degrees.y = float(snap.get("ladder_rot", 0.0))
				if prop != null:
					if tn.ch == "G":
						prop.visible = snap.gate_hp > 0
					else:
						prop.visible = not snap.destroyed
				fire.visible = snap.burning
				quiver.visible = false
			else:
				fog.visible = false
				if ladder != null:
					ladder.visible = _game_state.ladders.has(k)
					ladder.rotation_degrees.y = float(_game_state.ladders.get(k, 0.0))
				if prop != null:
					if tn.ch == "G":
						prop.visible = _game_state.gate_hp > 0
					else:
						prop.visible = not _game_state.destroyed_walls.has(k)
				fire.visible = _game_state.burning.has(k)
				quiver.visible = _game_state.arrow_piles.has(k)

			if target_keys.has(k) and vis == "visible":
				hl.visible = true
				hl.material_override = _make_mat(Color(0.95, 0.22, 0.22, 0.65))
				hl.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cost_lbl.visible = false
			elif heal_keys.has(k) and vis == "visible":
				hl.visible = true
				hl.material_override = _make_mat(Color(0.22, 0.90, 0.36, 0.62))
				hl.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cost_lbl.visible = false
			elif _game_state.reachable.has(k):
				hl.visible = true
				var tile_cost: int = int(_game_state.reachable_costs.get(k, 0))
				var sel_u = _game_state.get_selected_unit()
				var is_march: bool = sel_u != null and tile_cost > int(sel_u.mov_left)
				hl.material_override = _make_mat(Color(0.98, 0.68, 0.16, 0.56) if is_march else Color(0.22, 0.72, 0.98, 0.52))
				hl.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cost_lbl.text = str(tile_cost) if tile_cost > 0 else ""
				cost_lbl.visible = cost_lbl.text != ""
			else:
				hl.visible = false
				cost_lbl.visible = false

	# Sync unit billboard cards
	var alive_ids: Dictionary = {}
	for u in _game_state.units:
		alive_ids[u.id] = true
		var card: UnitCard3D
		if _unit_nodes.has(u.id):
			card = _unit_nodes[u.id]
		else:
			card = UnitCard3D.new()
			add_child(card)
			card.setup(u, tile_world_pos(u.x, u.y))
			_unit_nodes[u.id] = card
		var is_sel: bool = u.id == _game_state.selected_unit_id
		var vis_u := _game_state.is_unit_visible_to_human(u)
		card.update_from_unit(u, tile_world_pos(u.x, u.y), is_sel, vis_u)

	for uid in _unit_nodes.keys():
		if not alive_ids.has(uid):
			_unit_nodes[uid].queue_free()
			_unit_nodes.erase(uid)
