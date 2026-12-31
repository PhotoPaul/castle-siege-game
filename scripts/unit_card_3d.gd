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
var _model_root: Node3D
var _anim_player: AnimationPlayer
var _ram_log: Node3D
var _ram_wheels: Array[Node3D] = []
var _is_ram := false
var _is_catapult := false
var _catapult: CatapultModel3D
var _is_3d := false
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

	# Experimental 3D animated models for knights, archers, soldiers, medics, and battering ram
	if unit.cls == "knight" or unit.cls == "archer" or unit.cls == "soldier" or unit.cls == "medic":
		_setup_3d_model(unit.cls, unit.faction)
	elif unit.cls == "ram":
		_setup_ram_model(unit.faction)
	elif unit.cls == "catapult":
		_is_3d = true
		_is_catapult = true
		sprite.visible = false
		_catapult = CatapultModel3D.new()
		_catapult.rotation.y = PI if unit.faction == "player" else 0.0
		add_child(_catapult)
		_catapult.setup(unit.faction)
		_model_root = _catapult
		_anim_player = _catapult.anim_player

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
		var delta_tile := tile_pos - _current_tile
		_current_tile = tile_pos
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		var travel_dir := tile_world_pos - position
		var travel_dist := travel_dir.length()
		var is_heavy := _is_ram or _is_catapult
		var move_dur: float = clamp(travel_dist / (1.15 if is_heavy else 2.2), 0.95 if is_heavy else 0.48, 4.2 if is_heavy else 2.4)
		if _is_3d and _model_root != null:
			if travel_dist > 0.01:
				_model_root.rotation.y = atan2(travel_dir.x, travel_dir.z)
			if not _is_catapult:
				_play_anim("walk")
		_move_tween = create_tween()
		_move_tween.tween_property(self, "position", tile_world_pos, move_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if _is_ram and _ram_wheels.size() > 0:
			var spin_amt: float = travel_dist * 4.2
			for wh in _ram_wheels:
				_move_tween.parallel().tween_property(wh, "rotation:x", wh.rotation.x + spin_amt, move_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		elif _is_catapult and _catapult != null:
			var spin_amt: float = travel_dist * 4.2
			for wh in [_catapult.front_wheels, _catapult.rear_wheels]:
				if wh != null:
					_move_tween.parallel().tween_property(wh, "rotation:x", wh.rotation.x + spin_amt, move_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if _is_3d:
			var d := delta_tile
			_move_tween.tween_callback(func():
				if _model_root != null:
					# Round facing to dominant cardinal direction (ties go to North/South)
					if abs(d.x) > abs(d.y):
						_model_root.rotation.y = PI * 0.5 if d.x > 0 else -PI * 0.5
					else:
						_model_root.rotation.y = 0.0 if d.y > 0 else PI
				_play_anim("idle")
			)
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

func _setup_ram_model(faction: String) -> void:
	_is_3d = true
	_is_ram = true
	sprite.visible = false
	_model_root = Node3D.new()
	_model_root.position.y = 0.05 # flush on top of faction ring
	# Local +Z is forward (ram tip points +Z): attackers face North (PI), defenders South (0.0)
	_model_root.rotation.y = PI if faction == "player" else 0.0
	add_child(_model_root)

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.46, 0.30, 0.16)
	wood.roughness = 0.88
	var dark_wood := StandardMaterial3D.new()
	dark_wood.albedo_color = Color(0.30, 0.19, 0.10)
	dark_wood.roughness = 0.90
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.38, 0.25, 0.13)
	roof_mat.roughness = 0.92
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.76, 0.79, 0.84)
	metal.metallic = 0.82
	metal.roughness = 0.28

	# 4 turning wooden wheels with visible spokes & metal hub caps
	var wh_mesh := CylinderMesh.new()
	wh_mesh.top_radius = 0.16
	wh_mesh.bottom_radius = 0.16
	wh_mesh.height = 0.07
	wh_mesh.radial_segments = 10
	var spoke_mesh := BoxMesh.new()
	spoke_mesh.size = Vector3(0.085, 0.28, 0.032)
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.045
	hub_mesh.bottom_radius = 0.045
	hub_mesh.height = 0.095
	hub_mesh.radial_segments = 8
	_ram_wheels.clear()
	for wx in [-0.36, 0.36]:
		for wz in [-0.32, 0.32]:
			var wh_pivot := Node3D.new()
			wh_pivot.position = Vector3(wx, 0.16, wz)
			var rim := MeshInstance3D.new()
			rim.mesh = wh_mesh
			rim.rotation_degrees = Vector3(0, 0, 90)
			rim.material_override = dark_wood
			wh_pivot.add_child(rim)
			for rot_x in [0.0, 90.0]:
				var spoke := MeshInstance3D.new()
				spoke.mesh = spoke_mesh
				spoke.rotation_degrees = Vector3(rot_x, 0, 0)
				spoke.material_override = wood
				wh_pivot.add_child(spoke)
			var hub := MeshInstance3D.new()
			hub.mesh = hub_mesh
			hub.rotation_degrees = Vector3(0, 0, 90)
			hub.material_override = metal
			wh_pivot.add_child(hub)
			_model_root.add_child(wh_pivot)
			_ram_wheels.append(wh_pivot)

	# Chassis beams
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.68, 0.08, 0.92)
	base.mesh = bm
	base.position = Vector3(0, 0.19, 0)
	base.material_override = wood
	_model_root.add_child(base)

	# 4 corner posts
	for px in [-0.28, 0.28]:
		for pz in [-0.36, 0.36]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.07, 0.56, 0.07)
			post.mesh = pm
			post.position = Vector3(px, 0.50, pz)
			post.material_override = dark_wood
			_model_root.add_child(post)

	# Pitched protective roof
	for side in [-1.0, 1.0]:
		var plank := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.42, 0.05, 1.02)
		plank.mesh = rm
		plank.position = Vector3(side * 0.17, 0.84, 0)
		plank.rotation_degrees = Vector3(0, 0, -side * 28.0)
		plank.material_override = roof_mat
		_model_root.add_child(plank)

	# Hanging battering log with metal bands and pointed metal ram tip
	_ram_log = Node3D.new()
	_ram_log.position = Vector3(0, 0.44, 0)
	_model_root.add_child(_ram_log)

	var log_m := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.095
	lm.bottom_radius = 0.105
	lm.height = 1.08
	lm.radial_segments = 8
	log_m.mesh = lm
	log_m.rotation_degrees = Vector3(90, 0, 0)
	log_m.material_override = wood
	_ram_log.add_child(log_m)

	# Metal reinforcement bands
	for bz in [-0.28, 0.0, 0.28, 0.46]:
		var band := MeshInstance3D.new()
		var bdm := CylinderMesh.new()
		bdm.top_radius = 0.112
		bdm.bottom_radius = 0.112
		bdm.height = 0.06
		bdm.radial_segments = 8
		band.mesh = bdm
		band.position = Vector3(0, 0, bz)
		band.rotation_degrees = Vector3(90, 0, 0)
		band.material_override = metal
		_ram_log.add_child(band)

	# Pointed metallic ram tip facing forward (+Z)
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.118
	tm.height = 0.30
	tm.radial_segments = 8
	tip.mesh = tm
	tip.position = Vector3(0, 0, 0.68)
	tip.rotation_degrees = Vector3(90, 0, 0)
	tip.material_override = metal
	_ram_log.add_child(tip)

func _setup_3d_model(cls: String, faction: String) -> void:
	var dir := "paladin" if cls == "knight" else ("archer" if cls == "archer" else ("medic" if cls == "medic" else "soldier"))
	var model_path := "res://assets/models/%s/%s.fbx" % [dir, dir]
	if not ResourceLoader.exists(model_path):
		return
	var packed := load(model_path) as PackedScene
	if packed == null:
		return
	_is_3d = true
	sprite.visible = false
	_model_root = Node3D.new()
	if cls == "medic":
		_model_root.scale = Vector3.ONE * 52.0
		_model_root.position.y = 0.09
	else:
		_model_root.scale = Vector3.ONE * (0.73 if cls == "knight" else (0.59 if cls == "soldier" else 0.62))
		_model_root.position.y = 0.18 if cls == "soldier" else 0.05 # flush on top of faction ring
	# Mixamo faces +Z: defenders face South (0.0), attackers face North (PI)
	_model_root.rotation.y = PI if faction == "player" else 0.0
	add_child(_model_root)
	var inst := packed.instantiate()
	_model_root.add_child(inst)
	_fix_model_materials(inst)

	_anim_player = _find_anim_player(inst)
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		inst.add_child(_anim_player)

	var anim_dir := "archer" if (cls == "archer" or cls == "medic") else "paladin"
	var lib := AnimationLibrary.new()
	var pos_scale: float = 0.01 if cls == "medic" else 1.0
	_add_fbx_anim(lib, "idle", "res://assets/models/%s/idle.fbx" % anim_dir, true, pos_scale)
	_add_fbx_anim(lib, "walk", "res://assets/models/%s/walk.fbx" % anim_dir, true, pos_scale)
	if cls == "archer":
		_add_fbx_anim(lib, "draw", "res://assets/models/archer/draw.fbx", false, pos_scale)
		_add_fbx_anim(lib, "recoil", "res://assets/models/archer/recoil.fbx", false, pos_scale)
		_add_fbx_anim(lib, "melee", "res://assets/models/archer/melee.fbx", false, pos_scale)
	elif cls == "medic":
		_add_fbx_anim(lib, "heal", "res://assets/models/medic/heal.fbx", false, pos_scale)
		_add_fbx_anim(lib, "melee", "res://assets/models/archer/melee.fbx", false, pos_scale)
	else:
		_add_fbx_anim(lib, "slash", "res://assets/models/paladin/slash.fbx", false, pos_scale)
	if cls == "soldier":
		_attach_soldier_sword(inst)
	if _anim_player.has_animation_library("unit3d"):
		_anim_player.remove_animation_library("unit3d")
	_anim_player.add_animation_library("unit3d", lib)
	_play_anim("idle")

func _attach_soldier_sword(inst: Node) -> void:
	var skel := _find_skeleton(inst)
	if skel == null:
		return
	var pal_path := "res://assets/models/paladin/paladin.fbx"
	if not ResourceLoader.exists(pal_path):
		return
	var pal_packed := load(pal_path) as PackedScene
	if pal_packed == null:
		return
	var pal_tmp := pal_packed.instantiate()
	var sword_node := pal_tmp.find_child("Paladin_J_Nordstrom", true, false) as MeshInstance3D
	var pal_skel := _find_skeleton(pal_tmp)
	var bone_name := "mixamorig_RightHand"
	if skel.find_bone(bone_name) < 0:
		bone_name = "mixamorig:RightHand"
	if sword_node != null and sword_node.mesh != null and pal_skel != null and skel.find_bone(bone_name) >= 0:
		var pal_bone_idx := pal_skel.find_bone(bone_name)
		if pal_bone_idx < 0:
			pal_bone_idx = pal_skel.find_bone("mixamorig:RightHand")
		var attach := BoneAttachment3D.new()
		attach.bone_name = bone_name
		skel.add_child(attach)
		var clone := MeshInstance3D.new()
		clone.name = "SoldierSword"
		clone.mesh = sword_node.mesh
		# No skin: attach rigidly to Soldier's RightHand bone using Paladin's exact hand-local transform
		if pal_bone_idx >= 0:
			var pal_hand_rest: Transform3D = pal_skel.get_bone_global_rest(pal_bone_idx)
			clone.transform = pal_hand_rest.affine_inverse() * sword_node.transform
		attach.add_child(clone)
		_fix_model_materials(clone)
	pal_tmp.free()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _fix_model_materials(node: Node) -> void:
	# Enable true gleaming metallic sky reflections on all 3D models (uses REFLECTION_SOURCE_SKY)
	if node is MeshInstance3D and node.mesh != null:
		for si in range(node.mesh.get_surface_count()):
			var mat: Material = node.get_active_material(si)
			if mat is StandardMaterial3D:
				var m := mat.duplicate() as StandardMaterial3D
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
				var c: Color = m.albedo_color
				c.a = 1.0
				if m.metallic >= 0.25 or "armor" in m.resource_name.to_lower() or "paladin" in m.resource_name.to_lower() or "metal" in m.resource_name.to_lower() or "helmet" in m.resource_name.to_lower():
					m.metallic = 0.65
					m.roughness = 0.34
					m.albedo_color = Color(1.0, 1.0, 1.0, c.a)
				else:
					m.roughness = clamp(m.roughness, 0.35, 0.72)
					m.albedo_color = Color(1.0, 1.0, 1.0, c.a)
				node.set_surface_override_material(si, m)
	for child in node.get_children():
		_fix_model_materials(child)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null

func _add_fbx_anim(lib: AnimationLibrary, anim_name: String, fbx_path: String, should_loop: bool, pos_scale: float = 1.0) -> void:
	if not ResourceLoader.exists(fbx_path):
		return
	var packed := load(fbx_path) as PackedScene
	if packed == null:
		return
	var tmp := packed.instantiate()
	var ap := _find_anim_player(tmp)
	if ap != null:
		var list := ap.get_animation_list()
		if list.size() > 0:
			var anim := ap.get_animation(list[0]).duplicate() as Animation
			if anim != null:
				if anim_name == "heal":
					# Strip vertical/root hip position track so medic never sinks into the ground while healing
					for ti in range(anim.get_track_count() - 1, -1, -1):
						if anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
							anim.remove_track(ti)
				elif pos_scale != 1.0:
					for ti in range(anim.get_track_count()):
						if anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
							for ki in range(anim.track_get_key_count(ti)):
								var v: Vector3 = anim.track_get_key_value(ti, ki)
								anim.track_set_key_value(ti, ki, v * pos_scale)
				anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
				lib.add_animation(anim_name, anim)
	tmp.free()

func _play_anim(anim_name: String) -> void:
	if _is_catapult and _catapult != null:
		if anim_name == "walk":
			_catapult.play_anim("Move_Roll")
		elif anim_name == "fire":
			_catapult.play_anim("Fire")
		else:
			_catapult.play_anim("Idle_Loaded" if _last_ammo != 0 else "Idle_Unloaded")
		return
	if _anim_player == null:
		return
	var full := "unit3d/" + anim_name
	if _anim_player.has_animation(full):
		_anim_player.speed_scale = 1.45 if anim_name == "walk" else 1.0
		_anim_player.play(full, 0.15)

func play_ranged_shot(target_world_pos: Vector3) -> void:
	if not _is_3d or _model_root == null:
		return
	var dir := target_world_pos - position
	if dir.length() > 0.01:
		_model_root.rotation.y = atan2(dir.x, dir.z)
	if _is_catapult and _catapult != null:
		_catapult.play_anim("Fire")
		return
	_play_anim("draw")
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_interval(1.03)
	_move_tween.tween_callback(func(): _play_anim("recoil"))
	_move_tween.tween_interval(0.70)
	_move_tween.tween_callback(func(): _play_anim("idle"))

func play_heal_anim(target_world_pos: Vector3) -> void:
	if not _is_3d or _model_root == null or _anim_player == null:
		return
	var dir := target_world_pos - position
	if dir.length() > 0.01:
		_model_root.rotation.y = atan2(dir.x, dir.z)
	if _anim_player.has_animation("unit3d/heal"):
		_play_anim("heal")
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		_move_tween = create_tween()
		_move_tween.tween_interval(1.6)
		_move_tween.tween_callback(func(): _play_anim("idle"))

func play_melee_bounce(target_world_pos: Vector3) -> void:
	var home := position
	if _is_ram and _ram_log != null and _model_root != null:
		var dir := target_world_pos - home
		if dir.length() > 0.01:
			_model_root.rotation.y = atan2(dir.x, dir.z)
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		_move_tween = create_tween()
		# Heavy ram: slow pull back, solid slam forward into gate/target, slow rebound
		_move_tween.tween_property(_ram_log, "position:z", -0.26, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_move_tween.tween_property(_ram_log, "position:z", 0.34, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_move_tween.tween_property(_ram_log, "position:z", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		return
	if _is_3d and _model_root != null:
		var dir := target_world_pos - home
		if dir.length() > 0.01:
			_model_root.rotation.y = atan2(dir.x, dir.z)
		var anim_name := "slash" if _anim_player.has_animation("unit3d/slash") else "melee"
		var anim_dur: float = 1.50 if anim_name == "slash" else 2.40
		_play_anim(anim_name)
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		_move_tween = create_tween()
		_move_tween.tween_interval(anim_dur)
		_move_tween.tween_callback(func(): _play_anim("idle"))
		return
	var lunge_pos := home.lerp(target_world_pos, 0.58)
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_property(self, "position", lunge_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position", home, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
