class_name HUD
extends CanvasLayer

signal start_requested(role: String, difficulty: String)
signal toggle_music_requested(btn: Button)

var _gs: GameState
var _cam: CameraRig

var _top_label: Label
var _unit_panel: PanelContainer
var _unit_label: Label
var _btn_brace: Button
var _btn_heal: Button
var _btn_overwatch: Button
var _btn_boulder: Button
var _btn_scatter: Button
var _btn_fire: Button
var _btn_ram_gate: Button
var _btn_ladder: Button
var _btn_oil: Button
var _btn_end: Button
var _menu_overlay: PanelContainer
var _stats_label: Label
var _role_opt: OptionButton
var _diff_opt: OptionButton
var _toast_label: Label
var _toast_timer: float = 0.0
var _forecast_panel: PanelContainer
var _forecast_label: Label
var _log_panel: PanelContainer
var _log_text: RichTextLabel
var _codex_panel: PanelContainer
var _codex_content: VBoxContainer
var _startup_panel: PanelContainer
var _startup_log: RichTextLabel
var _startup_title: Label

func setup(gs: GameState, cam: CameraRig) -> void:
	_gs = gs
	_cam = cam
	_build_ui()
	_gs.state_changed.connect(_refresh)
	_gs.event_message.connect(_show_toast)
	_gs.log_added.connect(_on_log_added)
	_gs.battle_ended.connect(_on_battle_ended)
	_refresh()

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

func _style_button(btn: Button, bg: Color, border: Color = Color(0.85, 0.90, 0.98, 0.65)) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate()
	hover.bg_color = bg.lightened(0.14)
	var pressed := normal.duplicate()
	pressed.bg_color = bg.darkened(0.18)
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.18, 0.19, 0.22, 0.55)
	disabled.border_color = Color(0.4, 0.42, 0.48, 0.35)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_disabled_color", Color(0.6, 0.62, 0.66))

func _build_ui() -> void:
	# Top status bar
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_left = 8
	top_bar.offset_right = -8
	top_bar.offset_top = 0
	top_bar.offset_bottom = 48
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 10)
	top_bar.add_child(top_hbox)

	_top_label = Label.new()
	_top_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_label.text = "Castle Siege"
	top_hbox.add_child(_top_label)

	var btn_rot_l := Button.new()
	btn_rot_l.text = "⟲"
	btn_rot_l.custom_minimum_size = Vector2(44, 36)
	_style_button(btn_rot_l, Color(0.20, 0.28, 0.40))
	btn_rot_l.pressed.connect(func(): _cam.rotate_by(0.45))
	top_hbox.add_child(btn_rot_l)

	var btn_rot_r := Button.new()
	btn_rot_r.text = "⟳"
	btn_rot_r.custom_minimum_size = Vector2(44, 36)
	_style_button(btn_rot_r, Color(0.20, 0.28, 0.40))
	btn_rot_r.pressed.connect(func(): _cam.rotate_by(-0.45))
	top_hbox.add_child(btn_rot_r)

	var btn_zin := Button.new()
	btn_zin.text = "+"
	btn_zin.custom_minimum_size = Vector2(40, 36)
	_style_button(btn_zin, Color(0.20, 0.28, 0.40))
	btn_zin.pressed.connect(func(): _cam.zoom_by(-2.0))
	top_hbox.add_child(btn_zin)

	var btn_zout := Button.new()
	btn_zout.text = "-"
	btn_zout.custom_minimum_size = Vector2(40, 36)
	_style_button(btn_zout, Color(0.20, 0.28, 0.40))
	btn_zout.pressed.connect(func(): _cam.zoom_by(2.0))
	top_hbox.add_child(btn_zout)

	var btn_center := Button.new()
	btn_center.text = "⌖"
	btn_center.custom_minimum_size = Vector2(40, 36)
	_style_button(btn_center, Color(0.20, 0.28, 0.40))
	btn_center.pressed.connect(func(): _cam.recenter())
	top_hbox.add_child(btn_center)

	var btn_log := Button.new()
	btn_log.text = "Log"
	btn_log.custom_minimum_size = Vector2(54, 36)
	_style_button(btn_log, Color(0.24, 0.34, 0.48))
	btn_log.pressed.connect(func(): _log_panel.visible = not _log_panel.visible)
	top_hbox.add_child(btn_log)

	var btn_codex := Button.new()
	btn_codex.text = "Codex"
	btn_codex.custom_minimum_size = Vector2(68, 36)
	_style_button(btn_codex, Color(0.46, 0.36, 0.18), Color(0.95, 0.85, 0.60, 0.8))
	btn_codex.pressed.connect(func(): _codex_panel.visible = not _codex_panel.visible)
	top_hbox.add_child(btn_codex)

	var btn_music := Button.new()
	var _mcfg := ConfigFile.new()
	var _mon := true
	if _mcfg.load("user://settings.cfg") == OK:
		_mon = bool(_mcfg.get_value("audio", "music_enabled", true))
	btn_music.text = "♪ On" if _mon else "♪ Off"
	btn_music.custom_minimum_size = Vector2(58, 36)
	_style_button(btn_music, Color(0.22, 0.36, 0.34))
	btn_music.pressed.connect(func(): emit_signal("toggle_music_requested", btn_music))
	top_hbox.add_child(btn_music)

	var btn_menu := Button.new()
	btn_menu.text = "Menu"
	btn_menu.custom_minimum_size = Vector2(64, 36)
	_style_button(btn_menu, Color(0.28, 0.26, 0.44))
	btn_menu.pressed.connect(func(): _menu_overlay.visible = not _menu_overlay.visible)
	top_hbox.add_child(btn_menu)

	# Toast message
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.2
	_toast_label.anchor_right = 0.8
	_toast_label.offset_top = 64
	_toast_label.offset_bottom = 96
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.visible = false
	add_child(_toast_label)

	# Combat Forecast Card (shown when clicking an attack target)
	_forecast_panel = PanelContainer.new()
	_forecast_panel.anchor_left = 0.30
	_forecast_panel.anchor_right = 0.70
	_forecast_panel.anchor_top = 0.72
	_forecast_panel.anchor_bottom = 0.72
	_forecast_panel.offset_top = -125
	_forecast_panel.offset_bottom = -8
	_forecast_panel.visible = false
	add_child(_forecast_panel)

	var fc_vbox := VBoxContainer.new()
	fc_vbox.add_theme_constant_override("separation", 6)
	_forecast_panel.add_child(fc_vbox)

	_forecast_label = Label.new()
	_forecast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_forecast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fc_vbox.add_child(_forecast_label)

	var cat_row := HBoxContainer.new()
	cat_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cat_row.add_theme_constant_override("separation", 8)
	fc_vbox.add_child(cat_row)

	_btn_boulder = Button.new()
	_btn_boulder.text = "Boulder"
	_btn_boulder.custom_minimum_size = Vector2(96, 36)
	_style_button(_btn_boulder, Color(0.36, 0.38, 0.42))
	_btn_boulder.pressed.connect(func(): _gs.set_catapult_mode("boulder"))
	cat_row.add_child(_btn_boulder)

	_btn_scatter = Button.new()
	_btn_scatter.text = "Scatter"
	_btn_scatter.custom_minimum_size = Vector2(96, 36)
	_style_button(_btn_scatter, Color(0.56, 0.44, 0.16))
	_btn_scatter.pressed.connect(func(): _gs.set_catapult_mode("scatter"))
	cat_row.add_child(_btn_scatter)

	_btn_fire = Button.new()
	_btn_fire.text = "Fire Pot"
	_btn_fire.icon = load("res://assets/icons/action_fire.svg")
	_btn_fire.expand_icon = true
	_btn_fire.custom_minimum_size = Vector2(104, 36)
	_style_button(_btn_fire, Color(0.72, 0.32, 0.12))
	_btn_fire.pressed.connect(func(): _gs.set_catapult_mode("fire"))
	cat_row.add_child(_btn_fire)

	var fc_btns := HBoxContainer.new()
	fc_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	fc_btns.add_theme_constant_override("separation", 12)
	fc_vbox.add_child(fc_btns)

	var btn_confirm_atk := Button.new()
	btn_confirm_atk.text = "Attack!"
	btn_confirm_atk.custom_minimum_size = Vector2(110, 38)
	btn_confirm_atk.pressed.connect(func(): _gs.confirm_pending_attack())
	fc_btns.add_child(btn_confirm_atk)

	var btn_cancel_atk := Button.new()
	btn_cancel_atk.text = "Cancel"
	btn_cancel_atk.custom_minimum_size = Vector2(90, 38)
	btn_cancel_atk.pressed.connect(func(): _gs.cancel_pending_attack())
	fc_btns.add_child(btn_cancel_atk)

	# Scrollable Battle Log Drawer
	_log_panel = PanelContainer.new()
	_log_panel.anchor_left = 0.68
	_log_panel.anchor_right = 0.99
	_log_panel.anchor_top = 0.10
	_log_panel.anchor_bottom = 0.68
	_log_panel.visible = false
	add_child(_log_panel)

	_log_text = RichTextLabel.new()
	_log_text.scroll_following = true
	_log_text.bbcode_enabled = false
	_log_panel.add_child(_log_text)

	# Codex (In-game Encyclopaedia)
	_codex_panel = PanelContainer.new()
	_codex_panel.anchor_left = 0.08
	_codex_panel.anchor_right = 0.92
	_codex_panel.anchor_top = 0.10
	_codex_panel.anchor_bottom = 0.86
	_codex_panel.visible = false
	add_child(_codex_panel)

	var cx_vbox := VBoxContainer.new()
	cx_vbox.add_theme_constant_override("separation", 8)
	_codex_panel.add_child(cx_vbox)
	_build_startup_overlay()

	var cx_header := HBoxContainer.new()
	cx_header.add_theme_constant_override("separation", 8)
	cx_vbox.add_child(cx_header)

	var cx_title := Label.new()
	cx_title.text = "CODEX"
	cx_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cx_header.add_child(cx_title)

	var tab_units := Button.new()
	tab_units.text = "Units"
	_style_button(tab_units, Color(0.20, 0.36, 0.56))
	tab_units.pressed.connect(func(): _fill_codex("units"))
	cx_header.add_child(tab_units)

	var tab_terrain := Button.new()
	tab_terrain.text = "Terrain"
	_style_button(tab_terrain, Color(0.20, 0.44, 0.28))
	tab_terrain.pressed.connect(func(): _fill_codex("terrain"))
	cx_header.add_child(tab_terrain)

	var tab_actions := Button.new()
	tab_actions.text = "Actions"
	_style_button(tab_actions, Color(0.52, 0.36, 0.16))
	tab_actions.pressed.connect(func(): _fill_codex("actions"))
	cx_header.add_child(tab_actions)

	var cx_close := Button.new()
	cx_close.text = "X"
	_style_button(cx_close, Color(0.58, 0.20, 0.20))
	cx_close.pressed.connect(func(): _codex_panel.visible = false)
	cx_header.add_child(cx_close)

	var cx_scroll := ScrollContainer.new()
	cx_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cx_vbox.add_child(cx_scroll)

	_codex_content = VBoxContainer.new()
	_codex_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_content.add_theme_constant_override("separation", 6)
	cx_scroll.add_child(_codex_content)
	_fill_codex("units")

	# Bottom unit panel
	_unit_panel = PanelContainer.new()
	_unit_panel.anchor_left = 0.0
	_unit_panel.anchor_right = 1.0
	_unit_panel.anchor_top = 1.0
	_unit_panel.anchor_bottom = 1.0
	_unit_panel.offset_left = 8
	_unit_panel.offset_right = -8
	_unit_panel.offset_top = -100
	_unit_panel.offset_bottom = 0
	add_child(_unit_panel)

	var bot_hbox := HBoxContainer.new()
	bot_hbox.add_theme_constant_override("separation", 10)
	_unit_panel.add_child(bot_hbox)

	_unit_label = Label.new()
	_unit_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bot_hbox.add_child(_unit_label)

	_btn_brace = Button.new()
	_btn_brace.text = "Brace"
	_btn_brace.icon = load("res://assets/icons/action_brace.svg")
	_btn_brace.expand_icon = true
	_btn_brace.custom_minimum_size = Vector2(92, 44)
	_style_button(_btn_brace, Color(0.18, 0.42, 0.68))
	_btn_brace.pressed.connect(func(): _gs.brace_selected())
	bot_hbox.add_child(_btn_brace)

	_btn_heal = Button.new()
	_btn_heal.text = "Heal"
	_btn_heal.icon = load("res://assets/icons/action_heal.svg")
	_btn_heal.expand_icon = true
	_btn_heal.custom_minimum_size = Vector2(86, 44)
	_style_button(_btn_heal, Color(0.16, 0.52, 0.28))
	_btn_heal.pressed.connect(func(): _gs.heal_selected())
	bot_hbox.add_child(_btn_heal)

	_btn_overwatch = Button.new()
	_btn_overwatch.text = "Overwatch"
	_btn_overwatch.icon = load("res://assets/icons/action_overwatch.svg")
	_btn_overwatch.expand_icon = true
	_btn_overwatch.custom_minimum_size = Vector2(110, 44)
	_style_button(_btn_overwatch, Color(0.42, 0.28, 0.62))
	_btn_overwatch.pressed.connect(func(): _gs.overwatch_selected())
	bot_hbox.add_child(_btn_overwatch)

	_btn_ram_gate = Button.new()
	_btn_ram_gate.text = "Ram Gate"
	_btn_ram_gate.icon = load("res://assets/icons/action_ram.svg")
	_btn_ram_gate.expand_icon = true
	_btn_ram_gate.custom_minimum_size = Vector2(108, 44)
	_style_button(_btn_ram_gate, Color(0.68, 0.40, 0.12))
	_btn_ram_gate.pressed.connect(func(): _gs.ram_gate_selected())
	bot_hbox.add_child(_btn_ram_gate)

	_btn_ladder = Button.new()
	_btn_ladder.text = "Ladder"
	_btn_ladder.icon = load("res://assets/icons/action_ladder.svg")
	_btn_ladder.expand_icon = true
	_btn_ladder.custom_minimum_size = Vector2(94, 44)
	_style_button(_btn_ladder, Color(0.56, 0.42, 0.20))
	_btn_ladder.pressed.connect(func(): _gs.raise_ladder_selected())
	bot_hbox.add_child(_btn_ladder)

	_btn_oil = Button.new()
	_btn_oil.text = "Boiling Oil"
	_btn_oil.icon = load("res://assets/icons/action_oil.svg")
	_btn_oil.expand_icon = true
	_btn_oil.custom_minimum_size = Vector2(114, 44)
	_style_button(_btn_oil, Color(0.76, 0.26, 0.10))
	_btn_oil.pressed.connect(func(): _gs.boiling_oil_selected())
	bot_hbox.add_child(_btn_oil)

	var btn_prev := Button.new()
	btn_prev.text = "◀"
	btn_prev.custom_minimum_size = Vector2(44, 44)
	_style_button(btn_prev, Color(0.24, 0.36, 0.52))
	btn_prev.pressed.connect(func():
		var u = _gs.cycle_ready_unit(-1)
		if u != null:
			_cam.focus_on_tile(u.x, u.y)
	)
	bot_hbox.add_child(btn_prev)

	var btn_next := Button.new()
	btn_next.text = "▶"
	btn_next.custom_minimum_size = Vector2(44, 44)
	_style_button(btn_next, Color(0.24, 0.36, 0.52))
	btn_next.pressed.connect(func():
		var u = _gs.cycle_ready_unit(1)
		if u != null:
			_cam.focus_on_tile(u.x, u.y)
	)
	bot_hbox.add_child(btn_next)

	_btn_end = Button.new()
	_btn_end.text = "End Turn"
	_btn_end.icon = load("res://assets/icons/action_end_turn.svg")
	_btn_end.expand_icon = true
	_btn_end.custom_minimum_size = Vector2(112, 44)
	_style_button(_btn_end, Color(0.68, 0.20, 0.20), Color(1.0, 0.78, 0.72, 0.85))
	_btn_end.pressed.connect(func(): _gs.end_player_turn())
	bot_hbox.add_child(_btn_end)

	# Menu / Start / End overlay
	_menu_overlay = PanelContainer.new()
	_menu_overlay.anchor_left = 0.25
	_menu_overlay.anchor_right = 0.75
	_menu_overlay.anchor_top = 0.22
	_menu_overlay.anchor_bottom = 0.78
	add_child(_menu_overlay)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "CASTLE SIEGE (3D)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var role_row := HBoxContainer.new()
	role_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var rl := Label.new()
	rl.text = "Role: "
	role_row.add_child(rl)
	_role_opt = OptionButton.new()
	_role_opt.add_item("Attacker")
	_role_opt.add_item("Defender")
	_style_button(_role_opt, Color(0.20, 0.30, 0.44))
	role_row.add_child(_role_opt)
	vbox.add_child(role_row)

	var diff_row := HBoxContainer.new()
	diff_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var dl := Label.new()
	dl.text = "Difficulty: "
	diff_row.add_child(dl)
	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Squire")
	_diff_opt.add_item("Knight")
	_diff_opt.add_item("Warlord")
	_diff_opt.selected = 1
	_style_button(_diff_opt, Color(0.20, 0.30, 0.44))
	diff_row.add_child(_diff_opt)
	vbox.add_child(diff_row)

	var start_btn := Button.new()
	start_btn.text = "Start Battle"
	start_btn.custom_minimum_size = Vector2(200, 50)
	_style_button(start_btn, Color(0.18, 0.56, 0.30), Color(0.82, 1.0, 0.86, 0.9))
	start_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(start_btn)

	var gen_btn := Button.new()
	gen_btn.text = "Generate Map"
	gen_btn.custom_minimum_size = Vector2(200, 42)
	_style_button(gen_btn, Color(0.24, 0.42, 0.62), Color(0.76, 0.88, 1.0, 0.85))
	gen_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/castle_map_gen.tscn"))
	vbox.add_child(gen_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Exit"
	exit_btn.custom_minimum_size = Vector2(200, 42)
	_style_button(exit_btn, Color(0.56, 0.18, 0.18), Color(1.0, 0.78, 0.72, 0.85))
	exit_btn.pressed.connect(func(): get_tree().quit())
	vbox.add_child(exit_btn)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_stats_label)

func _fill_codex(tab: String) -> void:
	for c in _codex_content.get_children():
		c.queue_free()
	if tab == "units":
		var unit_entries := [
			["soldier", "Soldier", "HP 22 | ATK 9 | ARM 3 | MOV 3 | Rng 1 | Melee infantry; holds the line and braces well."],
			["knight", "Knight", "HP 32 | ATK 13 | ARM 6 | MOV 4 | Rng 1 | Heavy armoured shock troop; high block chance."],
			["archer", "Archer", "HP 16 | ATK 9 | ARM 1 | MOV 3 | Rng 1-4 | Bow (2-4, uses arrows). At range 1 uses Dagger (ATK 5, free)."],
			["captain", "Captain", "HP 42 | ATK 15 | ARM 6 | MOV 3 | Rng 1 | Garrison commander. Falls = Attacker wins."],
			["medic", "Medic", "HP 16 | ATK 4 | ARM 1 | MOV 3 | Rng 1 | Starts with 3 bandages. Tap adjacent injured ally (green tile) to heal +10 HP."],
			["ram", "Oak Ram", "HP 36 | ATK 18 | ARM 5 | MOV 2 | Rng 1 | Batters down the castle gate when adjacent."],
			["catapult", "Catapult", "HP 26 | ATK 16 | ARM 2 | MOV 1 | Rng 3-7 | Stone shots deal splash damage. Fire Pot ignites tiles."],
			["messenger", "Messenger", "HP 14 | ATK 5 | ARM 1 | MOV 5 | Rng 1 | Fast garrison outrider."],
		]
		for e in unit_entries:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var icon := TextureRect.new()
			var path := "res://assets/sprites/%s_player.svg" % e[0]
			if ResourceLoader.exists(path):
				icon.texture = load(path)
			icon.custom_minimum_size = Vector2(44, 44)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon)
			var lbl := Label.new()
			lbl.text = "%s — %s" % [e[1], e[2]]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			_codex_content.add_child(row)
	elif tab == "terrain":
		var tile_entries := [
			["grass", "Grass", "Cost 1 | DEF 0 | Open ground."],
			["road", "Road", "Cost 1 | DEF 0 | Fast path to the castle gate."],
			["courtyard", "Courtyard", "Cost 1 | DEF 0 | Stone floor inside the castle."],
			["keep", "Keep", "Cost 1 | DEF +1 | Seize this tile to win as Attacker."],
			["wall", "Wall", "DEF +2 | Blocks sight. Elevated (+2 vision, +1 archer range)."],
			["tower", "Tower", "DEF +2 | Blocks sight. Elevated (+2 vision, +1 archer range)."],
			["gate", "Gate", "Impassable until battered open by the Oak Ram."],
			["moat", "Moat", "Impassable deep water."],
			["ford", "Shallow Ford", "Cost 2 | DEF -1 | Crossable moat tile."],
			["forest", "Forest", "Cost 2 | DEF +1 | Blocks sight. 3 pine trees."],
			["hill", "Hill", "Cost 2 | DEF +1 | Blocks sight from ground. +1 vision & archer range."],
			["mud", "Mud", "Cost 3 | DEF -1 | Heavy terrain."],
			["village", "Village", "Cost 1 | DEF +2 | Can forage +2 supplies."],
			["wheat", "Wheat Field", "Cost 2 | DEF +1 | Can forage +2 supplies."],
			["rubble", "Rubble", "Cost 2 | DEF +1 | Destroyed wall breach."],
		]
		for e in tile_entries:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var icon := TextureRect.new()
			var path := "res://assets/icons/terrain_%s.svg" % e[0]
			if ResourceLoader.exists(path):
				icon.texture = load(path)
			icon.custom_minimum_size = Vector2(40, 40)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon)
			var lbl := Label.new()
			lbl.text = "%s — %s" % [e[1], e[2]]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			_codex_content.add_child(row)
	else:
		var action_entries := [
			["brace", "Brace", "Raises defense/block, restores +15 stamina & +5 morale, ends turn."],
			["heal", "Heal", "Heals +10 HP and stops bleeding. Medics tap adjacent green allies."],
			["overwatch", "Overwatch", "Archers watch the field and stand ready."],
			["fire", "Fire Pot", "Catapult toggles between stone splash shots and fire pots (smoke blocks sight)."],
			["ram", "Ram Gate", "Oak Ram batters adjacent intact gate tiles until breached."],
			["ladder", "Ladder", "Raises a siege ladder against an adjacent intact wall."],
			["oil", "Boiling Oil", "Defenders pour boiling oil on besiegers in front of the gate."],
			["end_turn", "End Turn", "Passes control to the opposing side."],
		]
		for e in action_entries:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var icon := TextureRect.new()
			var path := "res://assets/icons/action_%s.svg" % e[0]
			if ResourceLoader.exists(path):
				icon.texture = load(path)
			icon.custom_minimum_size = Vector2(36, 36)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon)
			var lbl := Label.new()
			lbl.text = "%s — %s" % [e[1], e[2]]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			_codex_content.add_child(row)

func _on_start_pressed() -> void:
	var r := "attacker" if _role_opt.selected == 0 else "defender"
	var diffs := ["squire", "knight", "warlord"]
	var d: String = diffs[_diff_opt.selected]
	_menu_overlay.visible = false
	emit_signal("start_requested", r, d)

func _build_startup_overlay() -> void:
	_startup_panel = PanelContainer.new()
	_startup_panel.anchor_left = 0.18
	_startup_panel.anchor_right = 0.82
	_startup_panel.anchor_top = 0.28
	_startup_panel.anchor_bottom = 0.72
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.96)
	style.border_color = Color(0.45, 0.65, 0.95, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_startup_panel.add_theme_stylebox_override("panel", style)
	_startup_panel.visible = false
	add_child(_startup_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_startup_panel.add_child(vbox)

	_startup_title = Label.new()
	_startup_title.text = "Checking for updates..."
	_startup_title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_startup_title)

	_startup_log = RichTextLabel.new()
	_startup_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_startup_log.scroll_following = true
	_startup_log.text = ""
	vbox.add_child(_startup_log)

func set_startup_log(title: String, line: String) -> void:
	if _startup_panel == null:
		return
	_startup_panel.visible = true
	_menu_overlay.visible = false
	_startup_title.text = title
	if line != "":
		_startup_log.append_text(line + "\n")

func hide_startup_log() -> void:
	if _startup_panel != null:
		_startup_panel.visible = false
	if _menu_overlay != null and _gs.phase == "menu":
		_menu_overlay.visible = true

func _show_toast(title: String, body: String) -> void:
	_toast_label.text = "%s: %s" % [title, body]
	_toast_label.visible = true
	_toast_timer = 4.0

func _on_log_added(entry: String) -> void:
	if _log_text != null:
		_log_text.append_text(entry + "\n")

func _on_battle_ended(result: String, turns: int) -> void:
	_menu_overlay.visible = true
	_show_toast("VICTORY!" if result == "won" else "DEFEAT", "Ended on turn %d" % turns)

func _refresh() -> void:
	var st := StatsStore.load_stats()
	_stats_label.text = "Record: %dW / %dL | Fastest: %s" % [
		st.wins, st.losses, ("T%d" % st.fastest_win) if st.fastest_win > 0 else "-"
	]
	if _gs.phase == "menu":
		_top_label.text = "Castle Siege %s — Ready" % AppUpdater.APP_VERSION
		_unit_panel.visible = false
		_menu_overlay.visible = true
		return

	_unit_panel.visible = true
	var tod := "Night" if _gs.is_night else "Day"
	_top_label.text = "T%d | %s | %s | Wind %s | %s | Gate %d/%d | Keep %d/%d | %s" % [
		_gs.turn, tod, _gs.weather.capitalize(), _gs.wind, _gs.role.capitalize(), _gs.gate_hp, _gs.max_gate_hp, _gs.keep_hp, _gs.max_keep_hp, AppUpdater.APP_VERSION
	]
	_btn_end.disabled = _gs.phase != "player"

	# Show combat forecast if a target is pending
	var sel_u = _gs.get_selected_unit()
	var tgt_u = _gs.get_pending_target()
	if sel_u != null and _gs.pending_attack_target_id == "__GATE__":
		if sel_u.cls == "ram":
			_forecast_label.text = "%s -> Gate [Ram]\nGate HP: %d/%d | Est. DMG: 12-16" % [
				sel_u.name, _gs.gate_hp, _gs.max_gate_hp
			]
		else:
			var mode := str(sel_u.get("shot_mode", "boulder"))
			var est_dmg := 14 if mode == "boulder" else (4 if mode == "scatter" else 6)
			_forecast_label.text = "%s -> Gate [%s]\nGate HP: %d/%d | Est. DMG: %d" % [
				sel_u.name, mode.capitalize(), _gs.gate_hp, _gs.max_gate_hp, est_dmg
			]
		_forecast_panel.visible = true
	elif sel_u != null and tgt_u != null:
		var fc := GameLogic.forecast_attack(sel_u, tgt_u, _gs.destroyed_walls, _gs.weather, _gs.is_night)
		var weap_txt := " [%s]" % fc.weapon if fc.weapon != "" else ""
		_forecast_label.text = "%s -> %s%s\nHit: %d%% | Block: %d%% | Crit: %d%% | Est. DMG: %d (ARM %d)" % [
			sel_u.name, tgt_u.name, weap_txt, fc.hit, fc.block, fc.crit, fc.damage, fc.armor_total
		]
		_forecast_panel.visible = true
	else:
		_forecast_panel.visible = false

	var u = _gs.get_selected_unit()
	if u == null:
		_unit_label.text = "Tap a friendly unit to select. Drag to pan, pinch to zoom, twist or ⟲/⟳ to rotate."
		_btn_brace.disabled = true
		_btn_heal.disabled = true
		_btn_overwatch.visible = false
		_btn_boulder.visible = false
		_btn_scatter.visible = false
		_btn_fire.visible = false
		_btn_ram_gate.visible = false
		_btn_ladder.visible = false
		_btn_oil.visible = false
		return

	var ammo_txt := " | Arrows %d/%d" % [u.ammo, u.max_ammo] if u.ammo >= 0 else ""
	var atk_hint := " | %d target(s) in range (tap red tile)" % _gs.attack_targets.size() if _gs.attack_targets.size() > 0 else ""
	_unit_label.text = "%s (%s) — HP %d/%d | MOV %d/%d | ATK %d | ARM %d/%d | MOR %d | STA %d%s | %s%s" % [
		u.name, u.cls.capitalize(), u.hp, u.max_hp, u.mov_left, u.mov, u.atk, u.armor, u.max_armor, u.morale, u.stamina, ammo_txt, u.trait, atk_hint
	]
	var can_act: bool = not u.acted and _gs.phase == "player"
	_btn_brace.visible = can_act and not u.braced
	_btn_brace.disabled = not can_act
	var needs_heal: bool = u.hp < u.max_hp or u.bleeding
	_btn_heal.visible = can_act and u.bandages > 0 and needs_heal
	_btn_heal.disabled = not _btn_heal.visible
	_btn_heal.text = "Heal (%d)" % u.bandages
	_btn_overwatch.visible = can_act and u.cls == "archer" and u.ammo != 0
	_btn_overwatch.disabled = not _btn_overwatch.visible
	var is_cat: bool = can_act and u.cls == "catapult"
	_btn_boulder.visible = is_cat
	_btn_scatter.visible = is_cat
	_btn_fire.visible = is_cat
	if is_cat:
		var b_cnt: int = int(u.ammo_types.get("boulder", 0))
		var s_cnt: int = int(u.ammo_types.get("scatter", 0))
		var f_cnt: int = int(u.ammo_types.get("fire", 0))
		_btn_boulder.text = ("*Boulder (%d)" % b_cnt) if u.shot_mode == "boulder" else ("Boulder (%d)" % b_cnt)
		_btn_scatter.text = ("*Scatter (%d)" % s_cnt) if u.shot_mode == "scatter" else ("Scatter (%d)" % s_cnt)
		_btn_fire.text = ("*Fire (%d)" % f_cnt) if u.shot_mode == "fire" else ("Fire (%d)" % f_cnt)
		_btn_boulder.disabled = b_cnt <= 0
		_btn_scatter.disabled = s_cnt <= 0
		_btn_fire.disabled = f_cnt <= 0
	var adj_gate := false
	for g: Vector2i in GameLogic.get_gate_tiles():
		if GameLogic.manhattan(Vector2i(u.x, u.y), g) == 1:
			adj_gate = true
	_btn_ram_gate.visible = can_act and u.cls == "ram" and _gs.gate_hp > 0 and adj_gate
	var adj_wall := false
	if u.faction == "player" and u.cls != "ram" and u.cls != "catapult":
		for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var nx: int = u.x + d.x
			var ny: int = u.y + d.y
			var nk := GameLogic.tile_key(nx, ny)
			if GameLogic.in_bounds(nx, ny) and (GameLogic.terrain_char(nx, ny, _gs.destroyed_walls) == "#" or (GameLogic.terrain_char(nx, ny, _gs.destroyed_walls) == "K" and _gs.keep_hp > 0)) and not _gs.ladders.has(nk):
				adj_wall = true
				break
	_btn_ladder.visible = can_act and adj_wall
	var enemy_at_gate := false
	if _gs.role == "defender":
		for eu in _gs.units:
			if eu.hp > 0 and eu.faction == "player" and eu.y >= 4 and eu.y <= 5 and eu.x >= 4 and eu.x <= 7:
				enemy_at_gate = true
				break
	_btn_oil.visible = can_act and _gs.role == "defender" and enemy_at_gate
