extends Node3D

var game_state: GameState
var map_builder: MapBuilder3D
var camera_rig: CameraRig
var hud: HUD
var sun_light: DirectionalLight3D

func _ready() -> void:
	# Lighting & sky (balanced so ground, props, and walls share a cohesive budget)
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-52, -32, 0)
	sun_light.light_energy = 1.12
	sun_light.light_color = Color(1.0, 0.97, 0.91)
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.65
	add_child(sun_light)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.14, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.72, 0.78)
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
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
