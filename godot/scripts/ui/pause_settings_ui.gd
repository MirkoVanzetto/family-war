extends Control

var _sens_slider: HSlider
var _sens_val: Label
var _ads_slider: HSlider
var _ads_val: Label
var _fov_slider: HSlider
var _fov_val: Label
var _vol_slider: HSlider
var _vol_val: Label
var _mus_slider: HSlider
var _mus_val: Label


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, 0.78)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.16, 0.98)
	sb.border_color = Color(0.98, 0.78, 0.20)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	var title := Label.new()
	title.text = "OPZIONI & MENU PAUSA [ESC]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.80, 0.22))
	vb.add_child(title)

	# Mouse Sensitivity
	_sens_val = Label.new()
	vb.add_child(_sens_val)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.0004
	_sens_slider.max_value = 0.0065
	_sens_slider.step = 0.0001
	_sens_slider.value = GameConfig.mouse_sensitivity
	_sens_slider.value_changed.connect(_on_sens_changed)
	vb.add_child(_sens_slider)

	# ADS / Scope Sensitivity
	_ads_val = Label.new()
	vb.add_child(_ads_val)
	_ads_slider = HSlider.new()
	_ads_slider.min_value = 0.20
	_ads_slider.max_value = 1.00
	_ads_slider.step = 0.05
	_ads_slider.value = GameConfig.ads_sensitivity_mult
	_ads_slider.value_changed.connect(_on_ads_changed)
	vb.add_child(_ads_slider)

	# FOV
	_fov_val = Label.new()
	vb.add_child(_fov_val)
	_fov_slider = HSlider.new()
	_fov_slider.min_value = 70.0
	_fov_slider.max_value = 115.0
	_fov_slider.step = 1.0
	_fov_slider.value = GameConfig.fov
	_fov_slider.value_changed.connect(_on_fov_changed)
	vb.add_child(_fov_slider)

	# Master Volume
	_vol_val = Label.new()
	vb.add_child(_vol_val)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.value = GameConfig.master_volume
	_vol_slider.value_changed.connect(_on_vol_changed)
	vb.add_child(_vol_slider)

	# Match Background Music Volume (MP3)
	_mus_val = Label.new()
	vb.add_child(_mus_val)
	_mus_slider = HSlider.new()
	_mus_slider.min_value = 0.0
	_mus_slider.max_value = 1.0
	_mus_slider.step = 0.05
	_mus_slider.value = GameConfig.music_volume
	_mus_slider.value_changed.connect(_on_mus_changed)
	vb.add_child(_mus_slider)

	_update_labels()

	var controls_lbl := Label.new()
	controls_lbl.text = "Slide-Hop Krunker: Salta [SPAZIO], tieni [SHIFT/C] in aria e ripremi [SPAZIO] appena atterri!"
	controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	controls_lbl.add_theme_font_size_override("font_size", 13)
	controls_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	vb.add_child(controls_lbl)

	var char_btn := Button.new()
	char_btn.text = "CAMBIA PERSONAGGIO IN PARTITA (TASTO M)"
	char_btn.custom_minimum_size = Vector2(0, 42)
	char_btn.modulate = Color(0.55, 0.96, 1.0)
	char_btn.pressed.connect(_on_open_character_select)
	vb.add_child(char_btn)

	var resume_btn := Button.new()
	resume_btn.text = "RIPRENDI PARTITA (ESC)"
	resume_btn.custom_minimum_size = Vector2(0, 40)
	resume_btn.pressed.connect(_on_resume)
	vb.add_child(resume_btn)

	if not NetworkManager.is_offline and NetworkManager.is_server_authority():
		var lobby_btn := Button.new()
		lobby_btn.text = "TORNA ALLA LOBBY"
		lobby_btn.custom_minimum_size = Vector2(0, 38)
		lobby_btn.pressed.connect(func(): NetworkManager.return_to_lobby_from_match())
		vb.add_child(lobby_btn)

	var leave_btn := Button.new()
	leave_btn.text = "ABBANDONA E TORNA AL MENU PRINCIPALE"
	leave_btn.custom_minimum_size = Vector2(0, 40)
	leave_btn.modulate = Color(1.0, 0.78, 0.42)
	leave_btn.pressed.connect(_on_leave_to_menu)
	vb.add_child(leave_btn)

	var quit_btn := Button.new()
	quit_btn.text = "ESCI DAL GIOCO (CHIUDI)"
	quit_btn.custom_minimum_size = Vector2(0, 36)
	quit_btn.modulate = Color(1.0, 0.50, 0.48)
	quit_btn.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit_btn)


func _update_labels() -> void:
	_sens_val.text = "Sensibilità Mouse: %.4f" % GameConfig.mouse_sensitivity
	_ads_val.text = "Sensibilità Mira / Cecchino (ADS): %d%%" % int(roundf(GameConfig.ads_sensitivity_mult * 100.0))
	_fov_val.text = "Campo Visivo (FOV): %d°" % int(GameConfig.fov)
	_vol_val.text = "Volume Generale & Armi: %d%%" % int(roundf(GameConfig.master_volume * 100.0))
	_mus_val.text = "Volume Musica Partita (MP3): %d%%" % int(roundf(GameConfig.music_volume * 100.0))


func _on_sens_changed(v: float) -> void:
	GameConfig.mouse_sensitivity = v
	GameConfig.save_settings()
	_update_labels()


func _on_ads_changed(v: float) -> void:
	GameConfig.ads_sensitivity_mult = v
	GameConfig.save_settings()
	_update_labels()


func _on_fov_changed(v: float) -> void:
	GameConfig.fov = v
	GameConfig.save_settings()
	_update_labels()


func _on_vol_changed(v: float) -> void:
	GameConfig.master_volume = v
	GameConfig.save_settings()
	_update_labels()


func _on_mus_changed(v: float) -> void:
	GameConfig.music_volume = v
	GameConfig.save_settings()
	_update_labels()


func _on_open_character_select() -> void:
	visible = false
	var world := get_tree().current_scene
	if world != null and world.has_method("open_character_selector"):
		world.open_character_selector()


func _on_resume() -> void:
	visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_leave_to_menu() -> void:
	NetworkManager.disconnect_all()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	NetworkManager.change_scene_safe("res://scenes/main_menu.tscn")
