extends Control

var _cards_grid: GridContainer = null
var _card_buttons: Dictionary = {} # char_id -> Button
var _card_panels: Dictionary = {}  # char_id -> PanelContainer


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.82)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root_panel := PanelContainer.new()
	root_panel.custom_minimum_size = Vector2(920, 560)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.14, 0.98)
	sb.border_color = Color(0.98, 0.78, 0.20)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	root_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(root_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	root_panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)

	var header_hb := HBoxContainer.new()
	vb.add_child(header_hb)

	var title := Label.new()
	title.text = "CAMBIA PERSONAGGIO IN PARTITA [M / B]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
	header_hb.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "CHIUDI [M / ESC]"
	close_btn.custom_minimum_size = Vector2(160, 36)
	close_btn.pressed.connect(_close_overlay)
	header_hb.add_child(close_btn)

	var sub := Label.new()
	sub.text = "Scegli un nuovo agente: entrerai subito in campo al punto di spawn con le sue armi e statistiche (la carica abilità [Q] riparte da 0%)."
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	vb.add_child(sub)

	_cards_grid = GridContainer.new()
	_cards_grid.columns = 3
	_cards_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_grid.add_theme_constant_override("h_separation", 12)
	_cards_grid.add_theme_constant_override("v_separation", 12)
	vb.add_child(_cards_grid)

	for cid in GameConfig.CHARACTER_ORDER:
		_build_char_card(cid)

	visibility_changed.connect(_on_visibility_changed)


func _build_char_card(cid: String) -> void:
	var c := GameConfig.get_character(cid)
	var accent: Color = c.get("accent_color", Color(0.9, 0.8, 0.2))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(278, 210)
	_cards_grid.add_child(card)
	_card_panels[cid] = card

	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 12)
	cm.add_theme_constant_override("margin_right", 12)
	cm.add_theme_constant_override("margin_top", 10)
	cm.add_theme_constant_override("margin_bottom", 10)
	card.add_child(cm)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 5)
	cm.add_child(cvb)

	var name_lbl := Label.new()
	name_lbl.text = "%s  —  %d HP" % [str(c["name"]), int(c["max_hp"])]
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", accent)
	cvb.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = "%s  ·  Vel x%.2f" % [str(c["role"]), float(c["speed_mult"])]
	role_lbl.add_theme_font_size_override("font_size", 12)
	role_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
	cvb.add_child(role_lbl)

	var w0 := str(GameConfig.get_weapon(str(c["primary"]))["name"])
	var w1 := str(GameConfig.get_weapon(str(c["secondary"]))["name"])
	var w2 := str(GameConfig.get_weapon(str(c["melee"]))["name"])
	var weap_lbl := Label.new()
	weap_lbl.text = "• %s\n• %s  /  %s" % [w0, w1, w2]
	weap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	weap_lbl.add_theme_font_size_override("font_size", 12)
	weap_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	cvb.add_child(weap_lbl)

	var ab_lbl := Label.new()
	ab_lbl.text = "[Q] %s: %s" % [str(c["ability_name"]), str(c["ability_desc"])]
	ab_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	ab_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ab_lbl.add_theme_font_size_override("font_size", 11)
	ab_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	cvb.add_child(ab_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 34)
	btn.pressed.connect(func(): _on_pick_character(cid))
	cvb.add_child(btn)
	_card_buttons[cid] = btn


func _on_visibility_changed() -> void:
	if visible:
		refresh_active_highlight()


func refresh_active_highlight() -> void:
	var active_cid := GameConfig.selected_character_id
	var world := get_tree().current_scene
	if world != null and world.get("local_player") != null and is_instance_valid(world.local_player):
		active_cid = str(world.local_player.char_id)

	for cid in GameConfig.CHARACTER_ORDER:
		var c := GameConfig.get_character(cid)
		var accent: Color = c.get("accent_color", Color(0.9, 0.8, 0.2))
		var is_cur := (cid == active_cid)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.17, 0.25, 0.98) if is_cur else Color(0.10, 0.12, 0.18, 0.94)
		sb.border_color = accent if is_cur else Color(0.28, 0.34, 0.46, 0.85)
		sb.set_border_width_all(3 if is_cur else 1)
		sb.set_corner_radius_all(8)
		(_card_panels[cid] as PanelContainer).add_theme_stylebox_override("panel", sb)

		var btn: Button = _card_buttons[cid]
		btn.text = "IN USO (%s)" % str(c["name"]) if is_cur else "USA %s" % str(c["name"])
		btn.modulate = Color(0.68, 0.96, 0.72) if is_cur else Color(1.0, 0.92, 0.58)


func _on_pick_character(cid: String) -> void:
	var active_cid := GameConfig.selected_character_id
	var world := get_tree().current_scene
	if world != null and world.get("local_player") != null and is_instance_valid(world.local_player):
		active_cid = str(world.local_player.char_id)
	if cid != active_cid:
		NetworkManager.request_midmatch_character_change(cid)
	_close_overlay()


func _close_overlay() -> void:
	visible = false
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
