extends Node3D

var game_state: GameState
var map_builder: MapBuilder3D
var camera_rig: CameraRig
var hud: HUD
var sun_light: DirectionalLight3D

func _ready() -> void:
	# Lighting & sky
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-52, -32, 0)
	sun_light.light_energy = 1.25
	sun_light.shadow_enabled = true
	add_child(sun_light)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.13, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Core nodes
	game_state = GameState.new()
	add_child(game_state)

	map_builder = MapBuilder3D.new()
	add_child(map_builder)
	map_builder.setup(game_state)

	camera_rig = CameraRig.new()
	camera_rig.game_state = game_state
	add_child(camera_rig)
	camera_rig.tile_clicked.connect(func(x: int, y: int): game_state.select_tile(x, y))

	hud = HUD.new()
	add_child(hud)
	hud.setup(game_state, camera_rig)
	hud.start_requested.connect(func(r: String, d: String):
		game_state.start_battle(r, d)
		camera_rig.recenter()
	)
	hud.toggle_ground_requested.connect(func(btn: Button):
		var is_smooth := map_builder.toggle_smooth_ground()
		btn.text = "Grid" if is_smooth else "Smooth"
	)

	game_state.state_changed.connect(_sync_lighting)
	game_state.unit_focused.connect(func(x: int, y: int): camera_rig.focus_on_tile(x, y))

	var updater := AppUpdater.new()
	updater.status_message.connect(func(t: String, b: String): game_state.emit_signal("event_message", t, b))
	add_child(updater)

func _sync_lighting() -> void:
	if game_state.is_night:
		sun_light.light_energy = 0.45
		sun_light.light_color = Color(0.62, 0.72, 1.0)
	elif game_state.weather == "rain":
		sun_light.light_energy = 0.78
		sun_light.light_color = Color(0.80, 0.86, 0.94)
	elif game_state.weather == "fog":
		sun_light.light_energy = 0.85
		sun_light.light_color = Color(0.88, 0.90, 0.92)
	else:
		sun_light.light_energy = 1.25
		sun_light.light_color = Color(1.0, 0.97, 0.90)
