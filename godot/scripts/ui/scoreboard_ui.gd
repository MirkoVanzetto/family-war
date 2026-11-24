extends Control

var _list_box: VBoxContainer
var _title_label: Label
var _sub_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(820, 470)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.93)
	sb.border_color = Color(0.98, 0.78, 0.20)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.22))
	vb.add_child(_title_label)

	_sub_label = Label.new()
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_label.add_theme_font_size_override("font_size", 14)
	_sub_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
	vb.add_child(_sub_label)

	var scroll := ScrollContainer.new()
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var limit := int(NetworkManager.lobby_config.get("score_limit", 50))
	if mode == "TCT":
		_title_label.text = "SQUADRA BLU %d   —   %d SQUADRA ROSSA" % [NetworkManager.team_scores[0], NetworkManager.team_scores[1]]
		_sub_label.text = "TCT 6 vs 6 · Mappa: NUKETOWN · Obiettivo: %d Kill" % limit
	else:
		_title_label.text = "DEATHMATCH TUTTI CONTRO TUTTI (FFA)"
		_sub_label.text = "Mappa: NUKETOWN · Obiettivo: %d Kill" % limit

	var rows: Array = NetworkManager.players.values()
	rows.sort_custom(func(a, b):
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)

	_add_row("GIOCATORE", "AGENTE", "SQUADRA", "KILL", "MORTI", "K/D", "PUNTI", Color(0.78, 0.82, 0.90), true)
	var my_peer := 1 if NetworkManager.is_offline else multiplayer.get_unique_id()
	for p in rows:
		var is_me := int(p["id"]) == my_peer
		var team_str := "FFA" if mode == "FFA" else ("BLU" if int(p["team"]) == 0 else "ROSSO")
		var col := Color(0.98, 0.88, 0.42) if mode == "FFA" else (Color(0.42, 0.80, 1.0) if int(p["team"]) == 0 else Color(1.0, 0.44, 0.42))
		if is_me:
			col = Color(0.35, 1.0, 0.55)
		var char_name := str(GameConfig.get_character(str(p["character_id"]))["name"])
		var k := int(p["kills"])
		var d := int(p["deaths"])
		var kd_str := "%.2f" % (float(k) / maxf(1.0, float(d)))
		var disp_name := ("> " + str(p["name"])) if is_me else str(p["name"])
		_add_row(disp_name, char_name, team_str, str(k), str(d), kd_str, str(p["score"]), col, false)


func _add_row(c1: String, c2: String, c3: String, c4: String, c5: String, c6: String, c7: String, col: Color, is_header: bool) -> void:
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	var widths := [195, 175, 85, 60, 60, 65, 80]
	var texts := [c1, c2, c3, c4, c5, c6, c7]
	for i in range(7):
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.text = texts[i]
		l.custom_minimum_size = Vector2(widths[i], 26)
		l.add_theme_font_size_override("font_size", 15 if is_header else 16)
		l.add_theme_color_override("font_color", col)
		if i >= 3:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(l)
	_list_box.add_child(hb)
