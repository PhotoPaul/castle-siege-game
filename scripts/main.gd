extends Node3D

var game_state: GameState
var map_builder: MapBuilder3D
var camera_rig: CameraRig
var hud: HUD
var sun_light: DirectionalLight3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _bg_music: AudioStreamPlayer
const SETTINGS_PATH := "user://settings.cfg"
var _music_enabled := true

func _ready() -> void:
	if OS.get_name() == "Android":
		Engine.max_fps = 60
	# Lighting & dynamic sky
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-48, -32, 0)
	sun_light.light_energy = 0.88
	sun_light.light_color = Color(1.0, 0.96, 0.88)
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.55
	add_child(sun_light)

	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_curve = 0.20
	_sky_mat.ground_curve = 0.12
	_sky_mat.sun_angle_max = 10.0
	_sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.58, 0.68, 0.80)
	_env.ambient_light_energy = 0.42
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.92
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 34.0
	_env.fog_depth_end = 96.0
	_env.fog_depth_curve = 1.4
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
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
	_setup_music()
	hud.toggle_music_requested.connect(func(btn: Button):
		if _bg_music == null:
			return
		if _bg_music.playing:
			_bg_music.stop()
			_music_enabled = false
			btn.text = "♪ Off"
		else:
			_bg_music.play(0.0)
			_music_enabled = true
			btn.text = "♪ On"
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("audio", "music_enabled", _music_enabled)
		cfg.save(SETTINGS_PATH)
	)

	game_state.state_changed.connect(_sync_lighting)
	game_state.unit_focused.connect(func(x: int, y: int): camera_rig.focus_on_tile(x, y))

	var updater := AppUpdater.new()
	updater.status_message.connect(func(t: String, b: String):
		game_state.emit_signal("event_message", t, b)
		if OS.get_name() == "Android":
			if t == "App Update" or t == "Update Check":
				hud.hide_startup_log()
			else:
				hud.set_startup_log(t, "%s: %s" % [t, b])
	)
	add_child(updater)

	var asset_sync := AssetSync.new()
	asset_sync.status_message.connect(func(t: String, b: String):
		game_state.emit_signal("event_message", t, b)
		if OS.get_name() == "Android":
			hud.set_startup_log(t, "%s: %s" % [t, b])
	)
	asset_sync.pack_ready.connect(func(_pname: String): map_builder.reload_units())
	asset_sync.sync_finished.connect(func():
		if OS.get_name() == "Android":
			hud.hide_startup_log()
	)
	if OS.get_name() == "Android":
		hud.set_startup_log("Checking for updates...", "Contacting GitHub Pages asset manifest...")
	add_child(asset_sync)

	if not GameLogic.custom_map_rows.is_empty():
		hud._menu_overlay.visible = false
		game_state.start_battle("attacker", "knight")

func _setup_music() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_music_enabled = bool(cfg.get_value("audio", "music_enabled", true))
	_bg_music = AudioStreamPlayer.new()
	_bg_music.volume_db = -12.0
	var path := "res://assets/audio/bg_music.ogg"
	if ResourceLoader.exists(path):
		var stream := load(path)
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		_bg_music.stream = stream
		_bg_music.autoplay = _music_enabled
	add_child(_bg_music)

	_sync_lighting()

func _sync_lighting() -> void:
	if game_state.is_night:
		sun_light.rotation_degrees = Vector3(-38, 140, 0)
		sun_light.light_energy = 0.45
		sun_light.light_color = Color(0.62, 0.72, 1.0)
		_sky_mat.sky_top_color = Color(0.05, 0.08, 0.16)
		_sky_mat.sky_horizon_color = Color(0.14, 0.19, 0.30)
		_sky_mat.ground_horizon_color = Color(0.12, 0.16, 0.24)
		_sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.10)
		_env.ambient_light_color = Color(0.36, 0.44, 0.62)
		_env.ambient_light_energy = 0.55
		_env.fog_light_color = Color(0.14, 0.19, 0.30)
		_env.fog_density = 0.011
	elif game_state.weather == "rain":
		sun_light.rotation_degrees = Vector3(-58, -28, 0)
		sun_light.light_energy = 0.78
		sun_light.light_color = Color(0.80, 0.86, 0.94)
		_sky_mat.sky_top_color = Color(0.36, 0.42, 0.49)
		_sky_mat.sky_horizon_color = Color(0.58, 0.63, 0.69)
		_sky_mat.ground_horizon_color = Color(0.42, 0.46, 0.50)
		_sky_mat.ground_bottom_color = Color(0.22, 0.25, 0.26)
		_env.ambient_light_color = Color(0.62, 0.67, 0.74)
		_env.ambient_light_energy = 0.65
		_env.fog_light_color = Color(0.58, 0.63, 0.69)
		_env.fog_density = 0.014
	elif game_state.weather == "fog":
		sun_light.rotation_degrees = Vector3(-50, -32, 0)
		sun_light.light_energy = 0.85
		sun_light.light_color = Color(0.88, 0.90, 0.92)
		_sky_mat.sky_top_color = Color(0.68, 0.72, 0.76)
		_sky_mat.sky_horizon_color = Color(0.80, 0.83, 0.86)
		_sky_mat.ground_horizon_color = Color(0.66, 0.69, 0.70)
		_sky_mat.ground_bottom_color = Color(0.38, 0.41, 0.40)
		_env.ambient_light_color = Color(0.74, 0.77, 0.80)
		_env.ambient_light_energy = 0.75
		_env.fog_light_color = Color(0.80, 0.83, 0.86)
		_env.fog_density = 0.024
	else:
		sun_light.rotation_degrees = Vector3(-48, -32, 0)
		sun_light.light_energy = 0.88
		sun_light.light_color = Color(1.0, 0.96, 0.88)
		_sky_mat.sky_top_color = Color(0.20, 0.54, 0.88)
		_sky_mat.sky_horizon_color = Color(0.62, 0.82, 0.95)
		_sky_mat.ground_horizon_color = Color(0.46, 0.58, 0.42)
		_sky_mat.ground_bottom_color = Color(0.22, 0.30, 0.18)
		_env.ambient_light_color = Color(0.58, 0.68, 0.80)
		_env.ambient_light_energy = 0.42
		_env.fog_light_color = Color(0.62, 0.82, 0.95)
		_env.fog_depth_begin = 34.0
		_env.fog_depth_end = 96.0
