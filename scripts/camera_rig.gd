class_name CameraRig
extends Node3D

signal tile_clicked(x: int, y: int)

@export var tile_size: float = 1.2
@export var min_zoom: float = 3.5
@export var max_zoom: float = 45.0
@export var pan_speed: float = 10.0
@export var yaw_speed: float = 1.8

var cam: Camera3D
var game_state: GameState
var yaw: float = 0.0
var pitch: float = -0.82 # original ~47 deg tactical tilt
var zoom: float = 16.5

var _dragging_pan: bool = false
var _dragging_orbit: bool = false
var _last_mouse := Vector2.ZERO
var _touches: Dictionary = {}
var _last_pinch_dist: float = 0.0
var _last_twist_angle: float = 0.0
var _last_pinch_mid := Vector2.ZERO
var _touch_moved: bool = false

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 220.0
	cam.current = true
	add_child(cam)
	position = Vector3(GameLogic.COLS * tile_size * 0.5, 0.0, GameLogic.ROWS * tile_size * 0.55)
	_apply_camera_transform()

func _apply_camera_transform() -> void:
	position.x = clamp(position.x, 0.0, GameLogic.COLS * tile_size)
	position.z = clamp(position.z, 0.0, GameLogic.ROWS * tile_size)
	pitch = clamp(pitch, -1.25, -0.14)
	zoom = clamp(zoom, min_zoom, max_zoom)
	rotation = Vector3(0.0, yaw, 0.0)
	var offset := Vector3(0.0, sin(-pitch) * zoom, cos(-pitch) * zoom)
	cam.position = offset
	cam.look_at(position, Vector3.UP)

func rotate_by(delta_rad: float) -> void:
	yaw += delta_rad
	_apply_camera_transform()

func zoom_by(delta: float) -> void:
	zoom += delta
	_apply_camera_transform()

func recenter() -> void:
	position = Vector3(GameLogic.COLS * tile_size * 0.5, 0.0, GameLogic.ROWS * tile_size * 0.5)
	yaw = PI if (game_state != null and game_state.role == "defender") else 0.0
	pitch = -0.82
	zoom = 16.5
	_apply_camera_transform()

func focus_on_tile(x: int, y: int) -> void:
	var target := Vector3((x + 0.5) * tile_size, 0.0, (y + 0.5) * tile_size)
	var tw := create_tween()
	tw.tween_method(func(p: Vector3):
		position = p
		_apply_camera_transform()
	, position, target, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _process(delta: float) -> void:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move += forward
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move -= forward
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move += right
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move -= right
	if move.length() > 0.0:
		position += move.normalized() * pan_speed * delta
	if Input.is_key_pressed(KEY_Q):
		yaw += yaw_speed * delta
	if Input.is_key_pressed(KEY_E):
		yaw -= yaw_speed * delta
	if move.length() > 0.0 or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E):
		_apply_camera_transform()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# Ignore mouse events emulated from touch on Android to prevent double-taps
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(-1.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(1.4)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_orbit = event.pressed
			_last_mouse = event.position
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_pan = event.pressed
			_last_mouse = event.position
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_pick_tile(event.position)
	elif event is InputEventMouseMotion:
		var rel: Vector2 = event.relative
		if _dragging_orbit:
			yaw -= rel.x * 0.008
			pitch = clamp(pitch - rel.y * 0.005, -1.32, -0.35)
			_apply_camera_transform()
		elif _dragging_pan:
			var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			position += (-right * rel.x + forward * rel.y) * 0.025 * (zoom / 14.0)
			_apply_camera_transform()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_touch_moved = false
			if _touches.size() == 2:
				var pts := _touches.values()
				_last_pinch_dist = pts[0].distance_to(pts[1])
				_last_twist_angle = (pts[1] - pts[0]).angle()
				_last_pinch_mid = (pts[0] + pts[1]) * 0.5
		else:
			if _touches.size() == 1 and not _touch_moved:
				_pick_tile(event.position)
			_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if event.relative.length() > 3.0:
			_touch_moved = true
		if _touches.size() == 1:
			var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			position += (-right * event.relative.x + forward * event.relative.y) * 0.022 * (zoom / 14.0)
			_apply_camera_transform()
		elif _touches.size() == 2:
			var pts := _touches.values()
			var dist: float = pts[0].distance_to(pts[1])
			var angle: float = (pts[1] - pts[0]).angle()
			var mid: Vector2 = (pts[0] + pts[1]) * 0.5
			var mid_delta: Vector2 = mid - _last_pinch_mid
			var dist_delta: float = dist - _last_pinch_dist
			var ang_delta: float = angle_diff(angle, _last_twist_angle)
			# Vertical 2-finger drag adjusts camera tilt cleanly
			if abs(mid_delta.y) > 1.2 and abs(mid_delta.y) > abs(dist_delta) * 0.6:
				pitch = clamp(pitch - mid_delta.y * 0.0055, -1.32, -0.14)
			# Pinch zooms in/out
			if abs(dist_delta) > 1.5:
				zoom -= dist_delta * 0.03
			# Twist rotates left/right (works smoothly whether fingers are close or far apart)
			if abs(ang_delta) > 0.004:
				yaw += ang_delta
			_last_pinch_dist = dist
			_last_twist_angle = angle
			_last_pinch_mid = mid
			_apply_camera_transform()

func angle_diff(a: float, b: float) -> float:
	var d := fmod(a - b + PI, TAU) - PI
	return d + TAU if d < -PI else d

func _pick_tile(screen_pos: Vector2) -> void:
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if abs(dir.y) < 0.0001:
		return
	# 1. Check vertical standing unit cards first.
	#    If a unit is already selected, let clicks pass through friendly unit cards
	#    so you can click tiles, gates, or enemies behind them!
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 60.0)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 2
	var hit_info := space.intersect_ray(q)
	if not hit_info.is_empty():
		var area: Area3D = hit_info.collider
		if area != null and area.has_meta("tile_x"):
			var utx := int(area.get_meta("tile_x"))
			var uty := int(area.get_meta("tile_y"))
			var pass_through := false
			if game_state != null and game_state.selected_unit_id != "":
				var u = GameLogic.unit_at(game_state.units, utx, uty)
				if u != null and u.faction == game_state.human_faction():
					var is_heal_tgt := false
					for ht in game_state.heal_targets:
						if ht.id == u.id:
							is_heal_tgt = true
							break
					if not is_heal_tgt:
						pass_through = true
			if not pass_through:
				emit_signal("tile_clicked", utx, uty)
				return

	# 2. Fallback: elevated planes first (intact walls/towers y=0.95, hills y=0.55), then ground y=0
	var destroyed: Dictionary = game_state.destroyed_walls if game_state != null else {}
	for h: float in [0.95, 0.55, 0.0]:
		var t: float = (h - origin.y) / dir.y
		if t <= 0.0:
			continue
		var hit: Vector3 = origin + dir * t
		var tx := int(floor(hit.x / tile_size))
		var ty := int(floor(hit.z / tile_size))
		if not GameLogic.in_bounds(tx, ty):
			continue
		var ch := GameLogic.terrain_char(tx, ty, destroyed)
		if h == 0.95 and ch != "#" and ch != "T":
			continue
		if h == 0.55 and ch != "^":
			continue
		emit_signal("tile_clicked", tx, ty)
		return
