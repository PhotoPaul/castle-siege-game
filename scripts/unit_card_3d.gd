class_name UnitCard3D
extends Node3D

var unit_id: String = ""
var tile_pos := Vector2i.ZERO
var sprite: Sprite3D
var bars_sprite: Sprite3D
var status_label: Label3D
var ring: MeshInstance3D
var sel_ring: MeshInstance3D
var hitbox: Area3D

var _current_tile := Vector2i.ZERO
var _move_tween: Tween
var _is_selected := false
var _pulse_time := 0.0
var _last_hp := -1
var _last_max_hp := -1
var _last_armor := -1
var _last_max_armor := -1
var _last_mov_left := -1
var _last_mov := -1
var _last_acted := false
var _last_ammo := -1
var _last_max_ammo := -1

func setup(unit: Dictionary, tile_world_pos: Vector3) -> void:
	unit_id = unit.id
	tile_pos = Vector2i(unit.x, unit.y)
	_current_tile = tile_pos
	position = tile_world_pos

	# Standing 2D card that always faces the camera (upright Y-billboard)
	sprite = Sprite3D.new()
	var tex_path := "res://assets/sprites/%s_%s.svg" % [unit.cls, unit.faction]
	if ResourceLoader.exists(tex_path):
		sprite.texture = load(tex_path)
	sprite.pixel_size = 0.0038
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.position = Vector3(0, 0.58, 0)
	add_child(sprite)

	# Full-height click/tap hitbox so clicking anywhere on the vertical card selects/attacks it
	hitbox = Area3D.new()
	hitbox.collision_layer = 2
	hitbox.collision_mask = 0
	hitbox.set_meta("tile_x", unit.x)
	hitbox.set_meta("tile_y", unit.y)
	hitbox.set_meta("unit_id", unit.id)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.68, 1.15, 0.68)
	col.shape = shape
	col.position = Vector3(0, 0.58, 0)
	hitbox.add_child(col)
	add_child(hitbox)

	# Ground faction ring
	ring = MeshInstance3D.new()
	var r_mesh := CylinderMesh.new()
	r_mesh.top_radius = 0.42
	r_mesh.bottom_radius = 0.44
	r_mesh.height = 0.04
	ring.mesh = r_mesh
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.2, 0.5, 1.0, 0.85) if unit.faction == "player" else Color(0.9, 0.2, 0.2, 0.85)
	r_mat.emission_enabled = true
	r_mat.emission = r_mat.albedo_color * 0.4
	ring.material_override = r_mat
	ring.position = Vector3(0, 0.03, 0)
	add_child(ring)

	# Pulsing gold selection ring around the base (only visible when selected)
	sel_ring = MeshInstance3D.new()
	var t_mesh := TorusMesh.new()
	t_mesh.inner_radius = 0.45
	t_mesh.outer_radius = 0.54
	t_mesh.rings = 24
	t_mesh.ring_segments = 8
	sel_ring.mesh = t_mesh
	var s_mat := StandardMaterial3D.new()
	s_mat.albedo_color = Color(1.0, 0.86, 0.18, 0.95)
	s_mat.emission_enabled = true
	s_mat.emission = Color(1.0, 0.80, 0.12)
	s_mat.emission_energy_multiplier = 1.4
	sel_ring.material_override = s_mat
	sel_ring.position = Vector3(0, 0.05, 0)
	sel_ring.visible = false
	add_child(sel_ring)

	# Segmented HP + Armor + MOV + Ammo bars always face flat toward the camera
	bars_sprite = Sprite3D.new()
	bars_sprite.pixel_size = 0.008
	bars_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bars_sprite.position = Vector3(0, 1.26, 0)
	add_child(bars_sprite)

	# Status badge icons above bars (Brace, Overwatch, Bleeding, Shaken, Routed, Fire Pot)
	status_label = Label3D.new()
	status_label.font_size = 32
	status_label.outline_size = 8
	status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_label.position = Vector3(0, 1.48, 0)
	add_child(status_label)

	update_from_unit(unit, tile_world_pos, false, false)

func _rebuild_bars(hp: int, max_hp: int, armor: int, max_armor: int, mov_left: int, max_mov: int, acted: bool, ammo: int, max_ammo: int) -> void:
	var w := 96
	var h := 35 if max_ammo > 0 else 28
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Armor bar on top (y = 1..6)
	if max_armor > 0:
		var seg_w: float = float(w - 4) / float(max_armor)
		for i in range(max_armor):
			var x0 := int(round(2 + i * seg_w))
			var x1 := int(round(2 + (i + 1) * seg_w)) - 2
			if x1 <= x0:
				x1 = x0 + 1
			var c := Color(0.75, 0.86, 0.98, 1.0) if i < armor else Color(0.16, 0.18, 0.22, 0.85)
			img.fill_rect(Rect2i(x0, 1, x1 - x0, 5), c)

	# Clean solid HP bar with subtle 10-HP notch marks (prevents moire/banding on high-HP units)
	if max_hp > 0:
		var ratio: float = clamp(float(hp) / float(max_hp), 0.0, 1.0)
		var hp_color := Color(0.22, 0.86, 0.34, 1.0)
		if ratio <= 0.3:
			hp_color = Color(0.95, 0.22, 0.20, 1.0)
		elif ratio <= 0.6:
			hp_color = Color(0.96, 0.76, 0.14, 1.0)
		var bar_w: int = w - 4
		img.fill_rect(Rect2i(2, 8, bar_w, 8), Color(0.12, 0.12, 0.14, 0.90))
		var fill_w: int = int(round(bar_w * ratio))
		if fill_w > 0:
			img.fill_rect(Rect2i(2, 8, fill_w, 8), hp_color)
		# Subtle tick every 10 HP for easy reading without visual noise
		var step_hp := 10
		var hp_mark := step_hp
		while hp_mark < max_hp:
			var tx: int = 2 + int(round(float(bar_w) * float(hp_mark) / float(max_hp)))
			img.fill_rect(Rect2i(tx, 8, 1, 8), Color(0.08, 0.10, 0.12, 0.55))
			hp_mark += step_hp

	# Action / Movement pips row below HP (y = 19..25) — bright gold = left, dark = spent
	if max_mov > 0:
		var pip_w: int = 12
		var gap: int = 4
		var total_w: int = max_mov * pip_w + (max_mov - 1) * gap
		var start_x: int = max(2, int((w - total_w) / 2))
		for i in range(max_mov):
			var px := start_x + i * (pip_w + gap)
			var active := (not acted) and (i < mov_left)
			var pc := Color(1.0, 0.82, 0.16, 1.0) if active else Color(0.18, 0.18, 0.22, 0.82)
			img.fill_rect(Rect2i(px, 19, pip_w, 6), pc)

	# Segmented Ammo bar (arrows / catapult rocks) at bottom (y = 28..33)
	if max_ammo > 0:
		var aseg_w: float = float(w - 4) / float(max_ammo)
		for i in range(max_ammo):
			var ax0 := int(round(2 + i * aseg_w))
			var ax1 := int(round(2 + (i + 1) * aseg_w)) - 2
			if ax1 <= ax0:
				ax1 = ax0 + 1
			var ac := Color(0.96, 0.56, 0.18, 1.0) if i < ammo else Color(0.16, 0.14, 0.12, 0.82)
			img.fill_rect(Rect2i(ax0, 28, ax1 - ax0, 5), ac)

	bars_sprite.texture = ImageTexture.create_from_image(img)

func update_from_unit(unit: Dictionary, tile_world_pos: Vector3, is_selected: bool, visible_to_human: bool) -> void:
	visible = visible_to_human and unit.hp > 0
	hitbox.monitoring = visible
	hitbox.monitorable = visible
	if not visible:
		return

	tile_pos = Vector2i(unit.x, unit.y)
	hitbox.set_meta("tile_x", unit.x)
	hitbox.set_meta("tile_y", unit.y)

	if tile_pos != _current_tile:
		_current_tile = tile_pos
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		_move_tween = create_tween()
		_move_tween.tween_property(self, "position", tile_world_pos, 0.62).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	elif _move_tween == null or not _move_tween.is_running():
		position = tile_world_pos

	if unit.hp != _last_hp or unit.max_hp != _last_max_hp or unit.armor != _last_armor or unit.max_armor != _last_max_armor or unit.mov_left != _last_mov_left or unit.mov != _last_mov or unit.acted != _last_acted or unit.ammo != _last_ammo or unit.max_ammo != _last_max_ammo:
		_last_hp = unit.hp
		_last_max_hp = unit.max_hp
		_last_armor = unit.armor
		_last_max_armor = unit.max_armor
		_last_mov_left = unit.mov_left
		_last_mov = unit.mov
		_last_acted = unit.acted
		_last_ammo = unit.ammo
		_last_max_ammo = unit.max_ammo
		_rebuild_bars(unit.hp, unit.max_hp, unit.armor, unit.max_armor, unit.mov_left, unit.mov, unit.acted, unit.ammo, unit.max_ammo)

	# Update status badges
	var badges: Array[String] = []
	if unit.braced:
		badges.append("🛡")
	if unit.overwatch:
		badges.append("👁")
	if unit.bleeding:
		badges.append("🩸")
	if unit.routed:
		badges.append("🏳")
	elif unit.shaken:
		badges.append("!")
	if unit.cls == "catapult" and unit.fire_shot:
		badges.append("🔥")
	status_label.text = " ".join(badges)

	var out_of_actions: bool = unit.acted or unit.routed
	_is_selected = is_selected
	sel_ring.visible = is_selected
	if is_selected:
		ring.scale = Vector3(1.05, 1.2, 1.05)
		sprite.modulate = Color(1.15, 1.15, 1.0, 1.0)
	elif out_of_actions:
		# Visually muted/faded when out of action points
		ring.scale = Vector3(0.95, 0.9, 0.95)
		sprite.modulate = Color(0.45, 0.45, 0.50, 0.72)
	else:
		ring.scale = Vector3(1.0, 1.0, 1.0)
		sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _process(delta: float) -> void:
	if _is_selected and sel_ring != null:
		_pulse_time += delta * 4.5
		var s: float = 1.0 + 0.09 * sin(_pulse_time)
		sel_ring.scale = Vector3(s, 1.0, s)
		var sm: StandardMaterial3D = sel_ring.material_override
		sm.emission_energy_multiplier = 1.2 + 0.7 * (0.5 + 0.5 * sin(_pulse_time))

func play_melee_bounce(target_world_pos: Vector3) -> void:
	var home := position
	var lunge_pos := home.lerp(target_world_pos, 0.58)
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_property(self, "position", lunge_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position", home, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
