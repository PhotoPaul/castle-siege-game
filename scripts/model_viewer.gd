extends Node3D

# Standalone 3D Model & Animation Viewer (Windows / desktop debug tool)
# Run directly without loading the game:
#   Godot_v4.8-stable_win64.exe --path . res://scenes/model_viewer.tscn

const MODELS := ["knight", "archer", "soldier", "medic", "ram", "catapult"]

var _cam: Camera3D
var _yaw: float = 0.45
var _pitch: float = -0.25
var _dist: float = 3.2
var _target := Vector3(0.0, 0.75, 0.0)
var _orbiting := false
var _panning := false

var _model_root: Node3D
var _current_card: UnitCard3D
var _anim_buttons: VBoxContainer
var _info_label: Label
var _speed_slider: HSlider
var _speed_label: Label
var _spinning_ram := false

func _ready() -> void:
	_setup_env_and_floor()
	_setup_camera()
	_setup_ui()
	_load_model("knight")

func _setup_env_and_floor() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 0.95
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.52, 0.86)
	sky_mat.sky_horizon_color = Color(0.68, 0.82, 0.94)
	sky_mat.ground_horizon_color = Color(0.42, 0.48, 0.44)
	sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.20)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.70, 0.82)
	env.ambient_light_energy = 0.50
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.28, 0.34, 0.28)
	fmat.roughness = 0.92
	floor_mi.material_override = fmat
	add_child(floor_mi)

	_model_root = Node3D.new()
	add_child(_model_root)

func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.near = 0.05
	_cam.far = 120.0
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

	# Left sidebar: model selector + animation triggers
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 10
	panel.offset_top = 10
	panel.offset_right = 230
	panel.offset_bottom = -10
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
	title.text = "3D Model Viewer"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	var hint := Label.new()
	hint.text = "L-Drag: Orbit | R-Drag: Pan\nScroll: Zoom"
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(0.75, 0.82, 0.90)
	vbox.add_child(hint)

	var m_lbl := Label.new()
	m_lbl.text = "Models"
	vbox.add_child(m_lbl)

	for m in MODELS:
		var btn := Button.new()
		btn.text = m.capitalize()
		var mm: String = m
		btn.pressed.connect(func(): _load_model(mm))
		vbox.add_child(btn)

	var a_lbl := Label.new()
	a_lbl.text = "Animations"
	vbox.add_child(a_lbl)

	_anim_buttons = VBoxContainer.new()
	_anim_buttons.add_theme_constant_override("separation", 5)
	vbox.add_child(_anim_buttons)

	_speed_label = Label.new()
	_speed_label.text = "Speed: 1.0x"
	vbox.add_child(_speed_label)

	_speed_slider = HSlider.new()
	_speed_slider.min_value = 0.1
	_speed_slider.max_value = 2.5
	_speed_slider.step = 0.1
	_speed_slider.value = 1.0
	_speed_slider.value_changed.connect(func(v: float):
		_speed_label.text = "Speed: %.1fx" % v
		if _current_card != null and _current_card._anim_player != null:
			_current_card._anim_player.speed_scale = v
	)
	vbox.add_child(_speed_slider)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Camera"
	reset_btn.pressed.connect(func():
		_yaw = 0.45
		_pitch = -0.25
		_dist = 3.2
		_target = Vector3(0.0, 0.75, 0.0)
		_update_cam()
	)
	vbox.add_child(reset_btn)

	_info_label = Label.new()
	_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.modulate = Color(0.82, 0.88, 0.94)
	vbox.add_child(_info_label)

func _load_model(cls: String) -> void:
	_spinning_ram = false
	for c in _model_root.get_children():
		c.queue_free()
	for c in _anim_buttons.get_children():
		c.queue_free()

	var fake_unit := {
		"id": "preview_" + cls,
		"cls": cls,
		"faction": "player",
		"x": 0, "y": 0,
		"hp": 20, "max_hp": 20,
		"armor": 4, "max_armor": 4,
		"mov_left": 3, "mov": 3,
		"acted": false, "routed": false,
		"braced": false, "overwatch": false,
		"bleeding": false, "shaken": false,
		"ammo": 6 if cls == "archer" else 0,
		"max_ammo": 6 if cls == "archer" else 0,
		"fire_shot": false,
	}
	if cls == "catapult":
		var cat := CatapultModel3D.new()
		_model_root.add_child(cat)
		cat.setup("player")
		_current_card = null
		_info_label.text = "Loaded: Catapult\n(Wheels on Y=0, no base)"
		var anim_list := cat.anim_player.get_animation_list()
		for aname in anim_list:
			var btn := Button.new()
			btn.text = str(aname)
			var full := str(aname)
			btn.pressed.connect(func():
				cat.anim_player.speed_scale = _speed_slider.value
				cat.play_anim(full)
				_info_label.text = "Model: Catapult\nPlaying: %s" % full
			)
			_anim_buttons.add_child(btn)
		return

	_current_card = UnitCard3D.new()
	_model_root.add_child(_current_card)
	_current_card.setup(fake_unit, Vector3.ZERO)
	_current_card.update_from_unit(fake_unit, Vector3.ZERO, false, true)
	# Hide 2D bars & status badges for cleaner inspection
	if _current_card.bars_sprite != null:
		_current_card.bars_sprite.visible = false
	if _current_card.status_label != null:
		_current_card.status_label.visible = false

	_info_label.text = "Loaded: %s" % cls.capitalize()
	if cls == "ram":
		var btn_ram := Button.new()
		btn_ram.text = "Ram Strike"
		btn_ram.pressed.connect(func(): _current_card.play_melee_bounce(Vector3(0, 0, -2)))
		_anim_buttons.add_child(btn_ram)
		var btn_spin := Button.new()
		btn_spin.text = "Toggle Wheel Spin"
		btn_spin.pressed.connect(func(): _spinning_ram = not _spinning_ram)
		_anim_buttons.add_child(btn_spin)
	elif _current_card._anim_player != null:
		var list := _current_card._anim_player.get_animation_list()
		for aname in list:
			var btn := Button.new()
			btn.text = str(aname).replace("unit3d/", "")
			var full := str(aname)
			btn.pressed.connect(func():
				_current_card._anim_player.speed_scale = _speed_slider.value
				_current_card._anim_player.play(full, 0.15)
				_info_label.text = "Model: %s\nPlaying: %s" % [cls.capitalize(), btn.text]
			)
			_anim_buttons.add_child(btn)
		if cls == "archer":
			var combo := Button.new()
			combo.text = "Shot (draw -> recoil)"
			combo.pressed.connect(func(): _current_card.play_ranged_shot(Vector3(0, 0, -4)))
			_anim_buttons.add_child(combo)

func _process(delta: float) -> void:
	if _spinning_ram and _current_card != null and _current_card._ram_wheels.size() > 0:
		for wh in _current_card._ram_wheels:
			wh.rotation.x += delta * 3.2

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_dist = clamp(_dist - 0.35, 1.0, 12.0)
			_update_cam()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_dist = clamp(_dist + 0.35, 1.0, 12.0)
			_update_cam()
	elif event is InputEventMouseMotion:
		if _orbiting:
			_yaw -= event.relative.x * 0.008
			_pitch = clamp(_pitch - event.relative.y * 0.008, -1.45, 0.45)
			_update_cam()
		elif _panning:
			var right := _cam.global_transform.basis.x
			var up := _cam.global_transform.basis.y
			_target += (-right * event.relative.x + up * event.relative.y) * 0.004 * _dist
			_update_cam()
