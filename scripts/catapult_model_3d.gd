class_name CatapultModel3D
extends Node3D

# Procedural Medieval Torsion Catapult (Onager / Mangonel)
# Built in heroic tabletop proportions with NO attached base/plinth (wheels sit on Y = 0).

const WHEEL_RADIUS := 0.17
const WHEEL_WIDTH := 0.08
const ARM_REST_PITCH := -0.06     # resting forward against cushion
const ARM_LOADED_PITCH := -1.62   # pulled back toward rear winch (radians around +X tilts back)

var chassis: Node3D
var front_wheels: Node3D
var rear_wheels: Node3D
var front_right_wheel: Node3D
var throwing_arm: Node3D
var winch_drum: Node3D
var banner: Node3D
var rope_bundle: Node3D
var projectile_socket: Marker3D
var impact_vfx: Marker3D
var ground_dust: Marker3D
var anim_player: AnimationPlayer
var loaded_stone: MeshInstance3D

func setup(faction: String = "player") -> void:
	var oak := _mat(Color(0.28, 0.18, 0.11), 0.86, 0.04)
	var oak_light := _mat(Color(0.38, 0.25, 0.15), 0.82, 0.04)
	var oak_worn := _mat(Color(0.45, 0.31, 0.19), 0.78, 0.05)
	var iron := _mat(Color(0.22, 0.24, 0.27), 0.38, 0.82)
	var iron_hi := _mat(Color(0.42, 0.45, 0.50), 0.30, 0.88)
	var rope := _mat(Color(0.62, 0.50, 0.33), 0.94, 0.0)
	var leather := _mat(Color(0.44, 0.28, 0.16), 0.72, 0.05)
	var stone := _mat(Color(0.48, 0.48, 0.46), 0.90, 0.0)
	var banner_col := Color(0.18, 0.42, 0.82) if faction == "player" else Color(0.76, 0.18, 0.16)
	var cloth := _mat(banner_col, 0.88, 0.0)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Ground dust socket directly under the wheels at Y = 0
	ground_dust = Marker3D.new()
	ground_dust.name = "Ground_Dust"
	ground_dust.position = Vector3(0.0, 0.02, 0.0)
	add_child(ground_dust)

	# Chassis pivot (sits slightly above axle height so rocking feels weighty)
	chassis = Node3D.new()
	chassis.name = "Chassis"
	add_child(chassis)

	# --- WHEELS (sit directly on Y = 0) ---
	front_wheels = Node3D.new()
	front_wheels.name = "Front_Wheels"
	front_wheels.position = Vector3(0.0, WHEEL_RADIUS, 0.42)
	chassis.add_child(front_wheels)

	rear_wheels = Node3D.new()
	rear_wheels.name = "Rear_Wheels"
	rear_wheels.position = Vector3(0.0, WHEEL_RADIUS, -0.44)
	chassis.add_child(rear_wheels)

	var fl := _build_wheel(oak, oak_worn, iron, iron_hi)
	fl.position = Vector3(-0.43, 0.0, 0.0)
	front_wheels.add_child(fl)

	front_right_wheel = _build_wheel(oak, oak_worn, iron, iron_hi)
	front_right_wheel.name = "Front_Right_Wheel"
	front_right_wheel.position = Vector3(0.43, 0.0, 0.0)
	front_wheels.add_child(front_right_wheel)

	var rl := _build_wheel(oak, oak_worn, iron, iron_hi)
	rl.position = Vector3(-0.43, 0.0, 0.0)
	rear_wheels.add_child(rl)

	var rr := _build_wheel(oak, oak_worn, iron, iron_hi)
	rr.position = Vector3(0.43, 0.0, 0.0)
	rear_wheels.add_child(rr)

	# Axles
	for az in [0.42, -0.44]:
		var axle := _cyl(0.042, 0.042, 0.96, 10, oak, Vector3(0.0, WHEEL_RADIUS, az), Vector3(0, 0, 90))
		chassis.add_child(axle)

	# --- HEAVY OAK BASE FRAME (20-30% heroic tabletop thickness) ---
	for sx in [-0.30, 0.30]:
		# Main side beam
		chassis.add_child(_box(Vector3(0.13, 0.14, 1.18), oak, Vector3(sx, 0.27, -0.01)))
		# Top bevel / worn rail trim
		chassis.add_child(_box(Vector3(0.14, 0.025, 1.14), oak_worn, Vector3(sx, 0.345, -0.01)))
		# Iron corner brackets + bolt heads
		for bz in [-0.52, -0.10, 0.36, 0.52]:
			chassis.add_child(_box(Vector3(0.155, 0.16, 0.065), iron, Vector3(sx, 0.27, bz)))
			for by in [0.22, 0.32]:
				chassis.add_child(_cyl(0.016, 0.016, 0.175, 6, iron_hi, Vector3(sx, by, bz), Vector3(0, 0, 90)))
		# Faction-colored trim stripe painted on outer side beam
		chassis.add_child(_box(Vector3(0.012, 0.065, 0.34), cloth, Vector3(sx * 1.24, 0.27, -0.06)))

	# Crossbeams (front, torsion-mid, rear)
	for cz in [0.46, 0.18, -0.22, -0.50]:
		chassis.add_child(_box(Vector3(0.74, 0.12, 0.11), oak_light, Vector3(0.0, 0.27, cz)))

	# --- UPRIGHT A-FRAME & PADDED CROSSBAR ---
	for sx in [-0.30, 0.30]:
		# Front upright post
		var post := _box(Vector3(0.12, 0.72, 0.12), oak, Vector3(sx, 0.64, 0.28))
		chassis.add_child(post)
		# Angled rear strut
		var strut := _box(Vector3(0.10, 0.78, 0.10), oak_light, Vector3(sx, 0.59, -0.06))
		strut.rotation_degrees = Vector3(44, 0, 0)
		chassis.add_child(strut)
		# Iron top joint bracket
		chassis.add_child(_box(Vector3(0.145, 0.12, 0.145), iron, Vector3(sx, 0.96, 0.28)))
		chassis.add_child(_cyl(0.018, 0.018, 0.165, 6, iron_hi, Vector3(sx, 0.96, 0.28), Vector3(0, 0, 90)))

	# Top crossbar where throwing arm slams
	chassis.add_child(_box(Vector3(0.76, 0.13, 0.13), oak, Vector3(0.0, 0.96, 0.28)))
	# Padded leather/straw cushion on crossbar
	var cushion := _box(Vector3(0.28, 0.14, 0.18), leather, Vector3(0.0, 0.95, 0.22))
	chassis.add_child(cushion)
	for bx in [-0.10, 0.10]:
		chassis.add_child(_box(Vector3(0.025, 0.15, 0.19), rope, Vector3(bx, 0.95, 0.22)))

	# Impact VFX socket at the crossbar cushion
	impact_vfx = Marker3D.new()
	impact_vfx.name = "Impact_VFX"
	impact_vfx.position = Vector3(0.0, 0.95, 0.16)
	chassis.add_child(impact_vfx)

	# --- THICK TWISTED HEMP TORSION ROPE BUNDLE ---
	rope_bundle = Node3D.new()
	rope_bundle.name = "Torsion_Rope"
	rope_bundle.position = Vector3(0.0, 0.34, 0.24)
	chassis.add_child(rope_bundle)
	var main_rope := _cyl(0.095, 0.095, 0.54, 12, rope, Vector3.ZERO, Vector3(0, 0, 90))
	rope_bundle.add_child(main_rope)
	for rx in [-0.20, -0.10, 0.0, 0.10, 0.20]:
		var twist := _cyl(0.106, 0.106, 0.042, 10, rope, Vector3(rx, 0, 0), Vector3(0, 0, 90))
		rope_bundle.add_child(twist)
	# Iron tension ratchets on outer sides of torsion bundle
	for sx in [-0.30, 0.30]:
		rope_bundle.add_child(_cyl(0.11, 0.11, 0.05, 8, iron, Vector3(sx * 1.18, 0, 0), Vector3(0, 0, 90)))

	# --- THROWING ARM & WIDE DEEP SPOON ---
	throwing_arm = Node3D.new()
	throwing_arm.name = "Throwing_Arm"
	throwing_arm.position = Vector3(0.0, 0.34, 0.24)
	chassis.add_child(throwing_arm)

	# Tapered beam extending upward/slightly forward from torsion axle
	var arm_beam := _cyl(0.042, 0.072, 0.98, 8, oak_worn, Vector3(0.0, 0.49, 0.0), Vector3.ZERO)
	throwing_arm.add_child(arm_beam)
	# Iron reinforcement collars along the arm
	for ay in [0.16, 0.48, 0.82]:
		var r := lerpf(0.074, 0.048, ay / 0.98)
		throwing_arm.add_child(_cyl(r, r, 0.05, 8, iron, Vector3(0.0, ay, 0.0), Vector3.ZERO))

	# Wide, deep wooden cup/spoon at the tip so projectiles read clearly from above
	var spoon := Node3D.new()
	spoon.name = "Spoon"
	spoon.position = Vector3(0.0, 1.00, 0.0)
	throwing_arm.add_child(spoon)
	# Bowl base (wide opening faces +Z so it faces UP when arm is pulled back)
	spoon.add_child(_cyl(0.16, 0.10, 0.08, 12, oak, Vector3(0, 0, 0.04), Vector3(-90, 0, 0)))
	# Deep lip rim
	spoon.add_child(_cyl(0.175, 0.175, 0.045, 12, iron, Vector3(0, 0, 0.09), Vector3(-90, 0, 0)))
	# Hollow cup interior ring visual
	spoon.add_child(_cyl(0.12, 0.10, 0.05, 10, oak_light, Vector3(0, 0, 0.085), Vector3(-90, 0, 0)))

	# Projectile Socket inside the spoon
	projectile_socket = Marker3D.new()
	projectile_socket.name = "Projectile_Socket"
	projectile_socket.position = Vector3(0.0, 0.0, 0.14)
	spoon.add_child(projectile_socket)

	# Boulder preview inside spoon (visible when loaded)
	loaded_stone = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	sm.radial_segments = 10
	sm.rings = 6
	loaded_stone.mesh = sm
	loaded_stone.material_override = stone
	loaded_stone.visible = false
	projectile_socket.add_child(loaded_stone)

	# --- REAR RATCHETING WINDLASS / WINCH ---
	winch_drum = Node3D.new()
	winch_drum.name = "Winch_Drum"
	winch_drum.position = Vector3(0.0, 0.36, -0.44)
	chassis.add_child(winch_drum)

	winch_drum.add_child(_cyl(0.068, 0.068, 0.56, 10, oak_light, Vector3.ZERO, Vector3(0, 0, 90)))
	# Coiled rope on winch
	winch_drum.add_child(_cyl(0.078, 0.078, 0.28, 10, rope, Vector3.ZERO, Vector3(0, 0, 90)))
	# Ratchet gear + iron crank handles on sides
	for sx in [-0.36, 0.36]:
		winch_drum.add_child(_cyl(0.115, 0.115, 0.03, 8, iron, Vector3(sx, 0, 0), Vector3(0, 0, 90)))
		var spoke := _box(Vector3(0.03, 0.26, 0.03), iron_hi, Vector3(sx * 1.12, 0.0, 0.0))
		winch_drum.add_child(spoke)

	# --- CUSTOMIZABLE FACTION BANNER ---
	banner = Node3D.new()
	banner.name = "Banner"
	banner.position = Vector3(-0.34, 0.35, -0.34)
	chassis.add_child(banner)
	banner.add_child(_cyl(0.018, 0.022, 0.72, 6, iron, Vector3(0, 0.36, 0), Vector3.ZERO))
	banner.add_child(_box(Vector3(0.014, 0.24, 0.30), cloth, Vector3(0.0, 0.60, -0.15)))

	# Build AnimationPlayer with all 8 requested animations
	_build_animations()
	play_anim("Idle_Unloaded")

func play_anim(anim_name: String) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if loaded_stone != null:
		loaded_stone.visible = (anim_name == "Idle_Loaded" or anim_name == "Reload_Winch")
	anim_player.play(anim_name, 0.12)

func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)

	var lib := AnimationLibrary.new()
	lib.add_animation("Idle_Unloaded", _make_idle_unloaded())
	lib.add_animation("Idle_Loaded", _make_idle_loaded())
	lib.add_animation("Move_Roll", _make_move_roll())
	lib.add_animation("Reload_Winch", _make_reload_winch())
	lib.add_animation("Fire", _make_fire())
	lib.add_animation("Hit_React", _make_hit_react())
	anim_player.add_animation_library("", lib)

func _make_idle_unloaded() -> Animation:
	var a := Animation.new()
	a.length = 2.4
	a.loop_mode = Animation.LOOP_LINEAR
	_track_vec(a, "Chassis:position", [[0.0, Vector3.ZERO], [1.2, Vector3(0, 0.008, 0)], [2.4, Vector3.ZERO]])
	_track_vec(a, "Chassis/Throwing_Arm:rotation", [[0.0, Vector3(ARM_REST_PITCH, 0, 0)], [2.4, Vector3(ARM_REST_PITCH, 0, 0)]])
	_track_vec(a, "Chassis/Banner:rotation", [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(0.06, 0.14, 0.04)], [1.6, Vector3(-0.04, -0.10, -0.02)], [2.4, Vector3(0, 0, 0)]])
	return a

func _make_idle_loaded() -> Animation:
	var a := Animation.new()
	a.length = 0.8
	a.loop_mode = Animation.LOOP_LINEAR
	_track_vec(a, "Chassis/Throwing_Arm:rotation", [
		[0.0, Vector3(ARM_LOADED_PITCH, 0, 0)],
		[0.2, Vector3(ARM_LOADED_PITCH + 0.022, 0, 0)],
		[0.4, Vector3(ARM_LOADED_PITCH - 0.015, 0, 0)],
		[0.6, Vector3(ARM_LOADED_PITCH + 0.018, 0, 0)],
		[0.8, Vector3(ARM_LOADED_PITCH, 0, 0)],
	])
	_track_vec(a, "Chassis/Torsion_Rope:scale", [
		[0.0, Vector3(1.04, 0.96, 1.04)],
		[0.4, Vector3(1.07, 0.93, 1.07)],
		[0.8, Vector3(1.04, 0.96, 1.04)],
	])
	_track_vec(a, "Chassis/Banner:rotation", [[0.0, Vector3(0, 0, 0)], [0.4, Vector3(0.04, 0.10, 0.02)], [0.8, Vector3(0, 0, 0)]])
	return a

func _make_move_roll() -> Animation:
	var a := Animation.new()
	a.length = 0.9
	a.loop_mode = Animation.LOOP_LINEAR
	_track_vec(a, "Chassis/Front_Wheels:rotation", [[0.0, Vector3.ZERO], [0.9, Vector3(TAU, 0, 0)]])
	_track_vec(a, "Chassis/Rear_Wheels:rotation", [[0.0, Vector3.ZERO], [0.9, Vector3(TAU, 0, 0)]])
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.22, Vector3(0, 0.024, 0)],
		[0.45, Vector3.ZERO],
		[0.68, Vector3(0, 0.020, 0)],
		[0.9, Vector3.ZERO],
	])
	_track_vec(a, "Chassis:rotation", [
		[0.0, Vector3(0, 0, 0.02)],
		[0.22, Vector3(0.025, 0, -0.025)],
		[0.45, Vector3(-0.015, 0, 0.025)],
		[0.68, Vector3(0.02, 0, -0.02)],
		[0.9, Vector3(0, 0, 0.02)],
	])
	return a

func _make_move_hop() -> Animation:
	var a := Animation.new()
	a.length = 0.65
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.10, Vector3(0, -0.03, 0)],
		[0.28, Vector3(0, 0.36, 0)],
		[0.46, Vector3(0, 0.0, 0)],
		[0.54, Vector3(0, 0.05, 0)],
		[0.65, Vector3.ZERO],
	])
	_track_vec(a, "Chassis:rotation", [
		[0.0, Vector3.ZERO],
		[0.10, Vector3(0.08, 0, 0)],
		[0.28, Vector3(-0.14, 0, 0)],
		[0.46, Vector3(0.10, 0, 0)],
		[0.65, Vector3.ZERO],
	])
	return a

func _make_reload_winch() -> Animation:
	var a := Animation.new()
	a.length = 1.15
	_track_vec(a, "Chassis/Winch_Drum:rotation", [
		[0.0, Vector3.ZERO],
		[0.25, Vector3(1.8, 0, 0)],
		[0.32, Vector3(1.72, 0, 0)],
		[0.60, Vector3(3.8, 0, 0)],
		[0.67, Vector3(3.7, 0, 0)],
		[0.95, Vector3(5.8, 0, 0)],
		[1.15, Vector3(TAU, 0, 0)],
	])
	_track_vec(a, "Chassis/Throwing_Arm:rotation", [
		[0.0, Vector3(ARM_REST_PITCH, 0, 0)],
		[0.30, Vector3(-0.52, 0, 0)],
		[0.62, Vector3(-1.08, 0, 0)],
		[0.96, Vector3(ARM_LOADED_PITCH - 0.08, 0, 0)],
		[1.06, Vector3(ARM_LOADED_PITCH + 0.03, 0, 0)],
		[1.15, Vector3(ARM_LOADED_PITCH, 0, 0)],
	])
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.96, Vector3(0, -0.025, 0)],
		[1.05, Vector3(0, 0.015, 0)],
		[1.15, Vector3.ZERO],
	])
	return a

func _make_fire() -> Animation:
	var a := Animation.new()
	a.length = 0.85
	# 2-frame anticipation tug -> ultra-fast 3-frame whip forward -> weighty recoil
	_track_vec(a, "Chassis/Throwing_Arm:rotation", [
		[0.0, Vector3(ARM_LOADED_PITCH, 0, 0)],
		[0.07, Vector3(ARM_LOADED_PITCH - 0.14, 0, 0)],
		[0.17, Vector3(ARM_REST_PITCH + 0.06, 0, 0)],
		[0.24, Vector3(ARM_REST_PITCH - 0.16, 0, 0)],
		[0.36, Vector3(ARM_REST_PITCH + 0.04, 0, 0)],
		[0.52, Vector3(ARM_REST_PITCH, 0, 0)],
		[0.85, Vector3(ARM_REST_PITCH, 0, 0)],
	])
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.17, Vector3(0, 0.04, 0.05)],
		[0.26, Vector3(0, 0.16, -0.08)],
		[0.44, Vector3(0, 0.0, -0.04)],
		[0.58, Vector3(0, 0.04, 0.0)],
		[0.85, Vector3.ZERO],
	])
	_track_vec(a, "Chassis:rotation", [
		[0.0, Vector3.ZERO],
		[0.17, Vector3(-0.06, 0, 0)],
		[0.28, Vector3(-0.22, 0, 0)],
		[0.46, Vector3(0.06, 0, 0)],
		[0.64, Vector3(-0.03, 0, 0)],
		[0.85, Vector3.ZERO],
	])
	return a

func _make_hit_react() -> Animation:
	var a := Animation.new()
	a.length = 0.55
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.10, Vector3(0, 0.06, -0.14)],
		[0.28, Vector3(0, 0.0, -0.08)],
		[0.42, Vector3(0, 0.02, -0.02)],
		[0.55, Vector3.ZERO],
	])
	_track_vec(a, "Chassis:rotation", [
		[0.0, Vector3.ZERO],
		[0.12, Vector3(-0.26, 0.06, 0.12)],
		[0.30, Vector3(0.06, -0.02, -0.04)],
		[0.55, Vector3.ZERO],
	])
	return a

func _make_death_collapse() -> Animation:
	var a := Animation.new()
	a.length = 1.0
	_track_vec(a, "Chassis/Throwing_Arm:rotation", [
		[0.0, Vector3(ARM_REST_PITCH, 0, 0)],
		[0.25, Vector3(0.65, 0.25, 0.45)],
		[0.60, Vector3(1.42, 0.35, 0.85)],
		[1.0, Vector3(1.42, 0.35, 0.85)],
	])
	_track_vec(a, "Chassis/Front_Wheels/Front_Right_Wheel:position", [
		[0.0, Vector3(0.43, 0.0, 0.0)],
		[0.35, Vector3(0.82, 0.12, 0.26)],
		[0.75, Vector3(1.12, -0.04, 0.48)],
		[1.0, Vector3(1.12, -0.04, 0.48)],
	])
	_track_vec(a, "Chassis/Front_Wheels/Front_Right_Wheel:rotation", [
		[0.0, Vector3.ZERO],
		[0.75, Vector3(3.4, 0.5, 1.35)],
		[1.0, Vector3(3.4, 0.5, 1.35)],
	])
	_track_vec(a, "Chassis:position", [
		[0.0, Vector3.ZERO],
		[0.45, Vector3(0.0, -0.14, 0.0)],
		[1.0, Vector3(0.0, -0.18, 0.0)],
	])
	_track_vec(a, "Chassis:rotation", [
		[0.0, Vector3.ZERO],
		[0.45, Vector3(0.18, 0.08, -0.28)],
		[1.0, Vector3(0.22, 0.08, -0.34)],
	])
	return a

func _track_vec(a: Animation, path: String, keys: Array) -> void:
	var idx := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(idx, NodePath(path))
	for k in keys:
		a.track_insert_key(idx, float(k[0]), k[1])

func _build_wheel(oak: StandardMaterial3D, worn: StandardMaterial3D, iron: StandardMaterial3D, iron_hi: StandardMaterial3D) -> Node3D:
	var wh := Node3D.new()
	# Outer dark oak wheel body
	wh.add_child(_cyl(WHEEL_RADIUS - 0.012, WHEEL_RADIUS - 0.012, WHEEL_WIDTH, 14, oak, Vector3.ZERO, Vector3(0, 0, 90)))
	# Forged iron wheel rim
	wh.add_child(_cyl(WHEEL_RADIUS, WHEEL_RADIUS, WHEEL_WIDTH + 0.008, 14, iron, Vector3.ZERO, Vector3(0, 0, 90)))
	# Thick wooden cross spokes
	for rx in [0.0, 60.0, 120.0]:
		var spoke := _box(Vector3(WHEEL_WIDTH + 0.012, WHEEL_RADIUS * 1.72, 0.042), worn, Vector3.ZERO)
		spoke.rotation_degrees = Vector3(rx, 0, 0)
		wh.add_child(spoke)
	# Oversized iron hub & bolt cap
	wh.add_child(_cyl(0.056, 0.056, WHEEL_WIDTH + 0.026, 8, iron_hi, Vector3.ZERO, Vector3(0, 0, 90)))
	return wh

func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _box(size: Vector3, mat: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi

func _cyl(top_r: float, bot_r: float, h: float, segs: int, mat: StandardMaterial3D, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	return mi
