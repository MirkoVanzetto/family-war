extends Control

var _ip_banner: Label
var _copy_ip_str: String = "127.0.0.1:7777"
var _lobby_name_edit: LineEdit
var _players_box: VBoxContainer
var _char_buttons: Dictionary = {}
var _char_info_lbl: Label
var _mode_opt: OptionButton
var _score_spin: SpinBox
var _bots_chk: CheckBox
var _slots_spin: SpinBox
var _diff_opt: OptionButton
var _start_btn: Button
var _wait_lbl: Label
var _team_row: HBoxContainer
var _syncing_ui: bool = false


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	NetworkManager.lobby_updated.connect(_refresh_lobby)
	_refresh_lobby()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	# Top IP Share Bar
	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	vb.add_child(top_hb)

	var title := Label.new()
	title.text = "LOBBY PRE-PARTITA — FAMILY WAR"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.78, 0.20))
	top_hb.add_child(title)

	_ip_banner = Label.new()
	_ip_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ip_banner.add_theme_font_size_override("font_size", 15)
	_ip_banner.add_theme_color_override("font_color", Color(0.48, 0.94, 0.60))
	top_hb.add_child(_ip_banner)

	var copy_btn := Button.new()
	copy_btn.text = "COPIA IP:PORTA"
	copy_btn.pressed.connect(func(): DisplayServer.clipboard_set(_copy_ip_str))
	top_hb.add_child(copy_btn)

	# Columns: [Nickname + Agent & Team] [Connected Players] [Match Settings]
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	vb.add_child(cols)

	# Col 1: Pre-Match Player Name + Agent & Team
	var c1 := _make_card(370)
	cols.add_child(c1)
	var c1_vb := VBoxContainer.new()
	c1_vb.add_theme_constant_override("separation", 10)
	c1.get_child(0).add_child(c1_vb)

	# Pre-Match Nickname Input right inside Lobby!
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	c1_vb.add_child(name_row)
	var nl := Label.new()
	nl.text = "IL TUO NOME:"
	nl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	name_row.add_child(nl)
	_lobby_name_edit = LineEdit.new()
	_lobby_name_edit.text = GameConfig.player_name
	_lobby_name_edit.max_length = 18
	_lobby_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_name_edit.text_changed.connect(func(t: String):
		if not _syncing_ui:
			NetworkManager.set_my_name(t)
	)
	name_row.add_child(_lobby_name_edit)

	var c1_t := Label.new()
	c1_t.text = "SCEGLI AGENTE (BLOCCATO IN PARTITA)"
	c1_t.add_theme_font_size_override("font_size", 16)
	c1_t.add_theme_color_override("font_color", Color(0.98, 0.78, 0.20))
	c1_vb.add_child(c1_t)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	c1_vb.add_child(grid)

	for cid in GameConfig.CHARACTER_ORDER:
		var ch := GameConfig.get_character(cid)
		var b := Button.new()
		b.text = "%s\n(%d HP)" % [str(ch["name"]), int(ch["max_hp"])]
		b.custom_minimum_size = Vector2(162, 50)
		b.pressed.connect(func(): NetworkManager.set_my_character(cid))
		grid.add_child(b)
		_char_buttons[cid] = b

	_team_row = HBoxContainer.new()
	_team_row.add_theme_constant_override("separation", 8)
	c1_vb.add_child(_team_row)

	var b_blu := Button.new()
	b_blu.text = "SQUADRA BLU"
	b_blu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_blu.modulate = Color(0.45, 0.80, 1.0)
	b_blu.pressed.connect(func(): NetworkManager.set_my_team(0))
	_team_row.add_child(b_blu)

	var b_red := Button.new()
	b_red.text = "SQUADRA ROSSA"
	b_red.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_red.modulate = Color(1.0, 0.45, 0.42)
	b_red.pressed.connect(func(): NetworkManager.set_my_team(1))
	_team_row.add_child(b_red)

	_char_info_lbl = Label.new()
	_char_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_char_info_lbl.add_theme_font_size_override("font_size", 13)
	c1_vb.add_child(_char_info_lbl)

	# Col 2: Connected Players
	var c2 := _make_card(350)
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c2)
	var c2_vb := VBoxContainer.new()
	c2_vb.add_theme_constant_override("separation", 10)
	c2.get_child(0).add_child(c2_vb)

	var c2_t := Label.new()
	c2_t.text = "GIOCATORI CONNESSI IN LOBBY"
	c2_t.add_theme_font_size_override("font_size", 16)
	c2_t.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	c2_vb.add_child(c2_t)

	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 6)
	_players_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c2_vb.add_child(_players_box)

	# Col 3: Host Match Config
	var c3 := _make_card(340)
	cols.add_child(c3)
	var c3_vb := VBoxContainer.new()
	c3_vb.add_theme_constant_override("separation", 10)
	c3.get_child(0).add_child(c3_vb)

	var c3_t := Label.new()
	c3_t.text = "IMPOSTAZIONI PARTITA (NUKETOWN)"
	c3_t.add_theme_font_size_override("font_size", 16)
	c3_t.add_theme_color_override("font_color", Color(0.45, 0.96, 0.55))
	c3_vb.add_child(c3_t)

	_mode_opt = OptionButton.new()
	_mode_opt.add_item("TCT (Team Deathmatch)", 0)
	_mode_opt.add_item("Deathmatch Tutti contro Tutti (FFA)", 1)
	_mode_opt.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		var mode := "FFA" if idx == 1 else "TCT"
		NetworkManager.update_lobby_config({
			"mode": mode,
			"score_limit": 25 if mode == "FFA" else 50,
			"time_limit": 360 if mode == "FFA" else 480,
		})
	)
	c3_vb.add_child(_mode_opt)

	var sc_hb := HBoxContainer.new()
	c3_vb.add_child(sc_hb)
	var sc_l := Label.new()
	sc_l.text = "Limite Kill:"
	sc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_hb.add_child(sc_l)
	_score_spin = SpinBox.new()
	_score_spin.min_value = 10
	_score_spin.max_value = 150
	_score_spin.step = 5
	_score_spin.value_changed.connect(func(v: float):
		if not _syncing_ui:
			NetworkManager.update_lobby_config({"score_limit": int(v)})
	)
	sc_hb.add_child(_score_spin)

	_bots_chk = CheckBox.new()
	_bots_chk.text = "Riempi slot vuoti con i Bot"
	_bots_chk.toggled.connect(func(on: bool):
		if not _syncing_ui:
			NetworkManager.update_lobby_config({"bots_enabled": on})
	)
	c3_vb.add_child(_bots_chk)

	var sl_hb := HBoxContainer.new()
	c3_vb.add_child(sl_hb)
	var sl_l := Label.new()
	sl_l.text = "Giocatori totali (con bot):"
	sl_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl_hb.add_child(sl_l)
	_slots_spin = SpinBox.new()
	_slots_spin.min_value = 2
	_slots_spin.max_value = 12
	_slots_spin.step = 2
	_slots_spin.value_changed.connect(func(v: float):
		if not _syncing_ui:
			NetworkManager.update_lobby_config({"total_slots": int(v)})
	)
	sl_hb.add_child(_slots_spin)

	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Difficoltà Bot: Recluta", 0)
	_diff_opt.add_item("Difficoltà Bot: Normale", 1)
	_diff_opt.add_item("Difficoltà Bot: Veterano", 2)
	_diff_opt.item_selected.connect(func(idx: int):
		if not _syncing_ui:
			NetworkManager.update_lobby_config({"bot_difficulty": idx})
	)
	c3_vb.add_child(_diff_opt)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c3_vb.add_child(spacer)

	_start_btn = Button.new()
	_start_btn.text = "AVVIA PARTITA"
	_start_btn.custom_minimum_size = Vector2(0, 48)
	_start_btn.pressed.connect(func(): NetworkManager.start_match_from_lobby())
	c3_vb.add_child(_start_btn)

	_wait_lbl = Label.new()
	_wait_lbl.text = "In attesa che l'host avvii la partita..."
	_wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c3_vb.add_child(_wait_lbl)

	var leave_btn := Button.new()
	leave_btn.text = "ABBANDONA LOBBY E TORNA AL MENU"
	leave_btn.custom_minimum_size = Vector2(0, 40)
	leave_btn.pressed.connect(func():
		NetworkManager.disconnect_all()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	c3_vb.add_child(leave_btn)


func _make_card(min_w: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.14, 0.19, 0.96)
	sb.border_color = Color(0.24, 0.28, 0.36)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 12)
	p.add_child(m)
	return p


func _refresh_lobby() -> void:
	_syncing_ui = true
	var is_host := multiplayer.is_server()
	var ips := NetworkManager.get_local_ips()
	var port := NetworkManager.host_port
	if is_host:
		var ts: String = str(ips["tailscale"][0]) if not ips["tailscale"].is_empty() else ""
		var ln: String = str(ips["lan"][0]) if not ips["lan"].is_empty() else "127.0.0.1"
		_copy_ip_str = "%s:%d" % [ts if not ts.is_empty() else ln, port]
		_ip_banner.text = "Condividi — Tailscale: %s:%d  |  LAN: %s:%d" % [
			ts if not ts.is_empty() else "n/d", port, ln, port
		]
	else:
		_copy_ip_str = "%s:%d" % [GameConfig.last_join_ip, GameConfig.last_join_port]
		_ip_banner.text = "Connesso a %s" % _copy_ip_str

	var cfg := NetworkManager.lobby_config
	var mode := str(cfg.get("mode", "TCT"))
	_mode_opt.selected = 1 if mode == "FFA" else 0
	_score_spin.value = int(cfg.get("score_limit", 50))
	_bots_chk.button_pressed = bool(cfg.get("bots_enabled", true))
	_slots_spin.value = int(cfg.get("total_slots", 12))
	_diff_opt.selected = int(cfg.get("bot_difficulty", 1))
	_team_row.visible = (mode == "TCT")

	for ctrl in [_mode_opt, _bots_chk, _diff_opt]:
		ctrl.disabled = not is_host
	_score_spin.editable = is_host
	_slots_spin.editable = is_host
	_start_btn.visible = is_host
	_wait_lbl.visible = not is_host

	var my_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var my_cid := GameConfig.selected_character_id
	if NetworkManager.players.has(my_id):
		my_cid = str(NetworkManager.players[my_id]["character_id"])
		if not _lobby_name_edit.has_focus():
			_lobby_name_edit.text = str(NetworkManager.players[my_id]["name"])
	for k in _char_buttons:
		(_char_buttons[k] as Button).modulate = Color(1.0, 0.88, 0.35) if k == my_cid else Color(0.84, 0.86, 0.92)
	var ch := GameConfig.get_character(my_cid)
	_char_info_lbl.text = "%s — %s\n%s" % [str(ch["name"]), str(ch["ability_name"]), str(ch["ability_desc"])]

	for c in _players_box.get_children():
		c.queue_free()
	var ids: Array = NetworkManager.players.keys()
	ids.sort()
	for pid in ids:
		var p: Dictionary = NetworkManager.players[pid]
		var lbl := Label.new()
		var t_tag := "" if mode == "FFA" else ("[BLU] " if int(p["team"]) == 0 else "[ROSSO] ")
		var host_tag := " (HOST)" if int(pid) == 1 else ""
		var cname := str(GameConfig.get_character(str(p["character_id"]))["name"])
		lbl.text = "%s%s%s  —  %s" % [t_tag, str(p["name"]), host_tag, cname]
		lbl.add_theme_font_size_override("font_size", 15)
		var col := Color(0.95, 0.86, 0.45) if mode == "FFA" else (Color(0.45, 0.80, 1.0) if int(p["team"]) == 0 else Color(1.0, 0.45, 0.42))
		lbl.add_theme_color_override("font_color", col)
		_players_box.add_child(lbl)
	_syncing_ui = false
