extends Control

var _list_box: VBoxContainer
var _title_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(760, 480)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.10, 0.90)
	sb.border_color = Color(0.35, 0.42, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.25))
	vb.add_child(_title_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)


func _process(_delta: float) -> void:
	if not visible:
		return
	_refresh()


func _refresh() -> void:
	for c in _list_box.get_children():
		c.queue_free()

	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "TCT":
		_title_label.text = "FAMILY WAR · TCT (BLU %d - %d ROSSO) · NUKETOWN" % [NetworkManager.team_scores[0], NetworkManager.team_scores[1]]
	else:
		_title_label.text = "FAMILY WAR · DEATHMATCH FFA · NUKETOWN"

	var rows: Array = NetworkManager.players.values()
	rows.sort_custom(func(a, b):
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)

	_add_row("GIOCATORE", "AGENTE", "SQUADRA", "K", "D", "PUNTI", Color(0.75, 0.78, 0.84))
	for p in rows:
		var team_str := "FFA" if mode == "FFA" else ("BLU" if int(p["team"]) == 0 else "ROSSO")
		var col := Color(0.95, 0.86, 0.45) if mode == "FFA" else (Color(0.42, 0.78, 1.0) if int(p["team"]) == 0 else Color(1.0, 0.42, 0.40))
		var char_name := str(GameConfig.get_character(str(p["character_id"]))["name"])
		_add_row(str(p["name"]), char_name, team_str, str(p["kills"]), str(p["deaths"]), str(p["score"]), col)


func _add_row(c1: String, c2: String, c3: String, c4: String, c5: String, c6: String, col: Color) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var widths := [190, 175, 95, 55, 55, 85]
	var texts := [c1, c2, c3, c4, c5, c6]
	for i in range(6):
		var l := Label.new()
		l.text = texts[i]
		l.custom_minimum_size = Vector2(widths[i], 26)
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", col)
		if i >= 3:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(l)
	_list_box.add_child(hb)
