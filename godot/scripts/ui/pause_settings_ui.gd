extends Control

var _sens_slider: HSlider
var _sens_val: Label
var _fov_slider: HSlider
var _fov_val: Label
var _vol_slider: HSlider
var _vol_val: Label


func _ready() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.04, 0.06, 0.72)
	add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(460, 410)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.16, 0.96)
	sb.border_color = Color(0.95, 0.72, 0.18)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	var title := Label.new()
	title.text = "PAUSA & IMPOSTAZIONI"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.80, 0.25))
	vb.add_child(title)

	# Sensitivity
	_sens_val = Label.new()
	vb.add_child(_sens_val)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.0006
	_sens_slider.max_value = 0.0065
	_sens_slider.step = 0.0001
	_sens_slider.value = GameConfig.mouse_sensitivity
	_sens_slider.value_changed.connect(_on_sens_changed)
	vb.add_child(_sens_slider)

	# FOV
	_fov_val = Label.new()
	vb.add_child(_fov_val)
	_fov_slider = HSlider.new()
	_fov_slider.min_value = 70.0
	_fov_slider.max_value = 120.0
	_fov_slider.step = 1.0
	_fov_slider.value = GameConfig.fov
	_fov_slider.value_changed.connect(_on_fov_changed)
	vb.add_child(_fov_slider)

	# Volume
	_vol_val = Label.new()
	vb.add_child(_vol_val)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.value = GameConfig.master_volume
	_vol_slider.value_changed.connect(_on_vol_changed)
	vb.add_child(_vol_slider)

	_update_labels()

	var controls_lbl := Label.new()
	controls_lbl.text = "Comandi: WASD · Spazio Salto · Shift/C Slide-Hop · Q Abilità · R Ricarica · 1/2/3 Armi"
	controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	controls_lbl.add_theme_font_size_override("font_size", 13)
	controls_lbl.add_theme_color_override("font_color", Color(0.74, 0.78, 0.84))
	vb.add_child(controls_lbl)

	var resume_btn := Button.new()
	resume_btn.text = "RIPRENDI PARTITA"
	resume_btn.custom_minimum_size = Vector2(0, 44)
	resume_btn.pressed.connect(_on_resume)
	vb.add_child(resume_btn)

	var leave_btn := Button.new()
	leave_btn.text = "ESCI AL MENU PRINCIPALE"
	leave_btn.custom_minimum_size = Vector2(0, 44)
	leave_btn.pressed.connect(_on_leave)
	vb.add_child(leave_btn)


func _update_labels() -> void:
	_sens_val.text = "Sensibilità Mouse: %.4f" % GameConfig.mouse_sensitivity
	_fov_val.text = "FOV (Stile Krunker): %d°" % int(GameConfig.fov)
	_vol_val.text = "Volume SFX: %d%%" % int(GameConfig.master_volume * 100.0)


func _on_sens_changed(v: float) -> void:
	GameConfig.mouse_sensitivity = v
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


func _on_resume() -> void:
	visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_leave() -> void:
	NetworkManager.disconnect_all()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
