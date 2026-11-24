extends Control

var _name_edit: LineEdit
var _char_details_lbl: Label
var _char_buttons: Dictionary = {}
var _preview_holder: Node3D
var _preview_pivot: Node3D
var _offline_mode_opt: OptionButton
var _offline_diff_opt: OptionButton
var _host_port_spin: SpinBox
var _join_addr_edit: LineEdit
var _status_lbl: Label


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	_refresh_character_ui()
	NetworkManager.connection_status_changed.connect(_on_conn_status)


func _process(delta: float) -> void:
	if _preview_pivot != null:
		_preview_pivot.rotate_y(0.55 * delta)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root_margin := MarginContainer.new()
	add_child(root_margin)
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 24)
	root_margin.add_theme_constant_override("margin_right", 24)
	root_margin.add_theme_constant_override("margin_top", 18)
	root_margin.add_theme_constant_override("margin_bottom", 16)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 12)
	root_margin.add_child(main_vb)

	# Header Row with Prominent Player Name Box + Quit Desktop Button
	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 16)
	main_vb.add_child(header_hb)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hb.add_child(title_vb)

	var title := Label.new()
	title.text = "FAMILY WAR"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.98, 0.78, 0.20))
	title_vb.add_child(title)

	var sub := Label.new()
	sub.text = "KRUNKER MOVEMENT · BO3 SPECIALISTS · NUKETOWN LAN / TAILSCALE & BOT"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.70, 0.76, 0.86))
	title_vb.add_child(sub)

	# Prominent Pre-Match Player Name Card!
	var name_card := _make_card_panel(330, Color(0.98, 0.78, 0.20))
	header_hb.add_child(name_card)
	var name_hb := HBoxContainer.new()
	name_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	name_hb.add_theme_constant_override("separation", 10)
	name_card.get_child(0).add_child(name_hb)

	var nick_lbl := Label.new()
	nick_lbl.text = "IL TUO NOME:"
	nick_lbl.add_theme_font_size_override("font_size", 16)
	nick_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	name_hb.add_child(nick_lbl)

	_name_edit = LineEdit.new()
	_name_edit.text = GameConfig.player_name
	_name_edit.placeholder_text = "Inserisci il tuo nome..."
	_name_edit.max_length = 18
	_name_edit.custom_minimum_size = Vector2(185, 36)
	_name_edit.text_changed.connect(func(t: String):
		GameConfig.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Soldato"
		GameConfig.save_settings()
	)
	name_hb.add_child(_name_edit)

	var quit_btn := Button.new()
	quit_btn.text = "ESCI"
	quit_btn.custom_minimum_size = Vector2(80, 42)
	quit_btn.pressed.connect(func(): get_tree().quit())
	header_hb.add_child(quit_btn)

	# 3-Column Body: [Character Roster] [Live 3D Preview] [Play / Host / Join]
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	main_vb.add_child(cols)

	# Column 1: Character Picker
	var c_panel := _make_card_panel(370)
	cols.add_child(c_panel)
	var c_vb := VBoxContainer.new()
	c_vb.add_theme_constant_override("separation", 8)
	c_panel.get_child(0).add_child(c_vb)

	var c_head := Label.new()
	c_head.text = "SCEGLI IL TUO AGENTE (6 SPECIALISTI)"
	c_head.add_theme_font_size_override("font_size", 17)
	c_head.add_theme_color_override("font_color", Color(0.98, 0.78, 0.20))
	c_vb.add_child(c_head)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	c_vb.add_child(grid)

	for cid in GameConfig.CHARACTER_ORDER:
		var ch := GameConfig.get_character(cid)
		var btn := Button.new()
		btn.text = "%s\n(%d HP)" % [str(ch["name"]), int(ch["max_hp"])]
		btn.custom_minimum_size = Vector2(164, 52)
		btn.pressed.connect(_on_select_char.bind(cid))
		grid.add_child(btn)
		_char_buttons[cid] = btn

	_char_details_lbl = Label.new()
	_char_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_char_details_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_char_details_lbl.add_theme_font_size_override("font_size", 14)
	_char_details_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	c_vb.add_child(_char_details_lbl)

	# Column 2: 3D Character Preview Viewport
	var p_panel := _make_card_panel(360)
	p_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(p_panel)

	var sv_cont := SubViewportContainer.new()
	sv_cont.stretch = true
	sv_cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv_cont.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p_panel.get_child(0).add_child(sv_cont)

	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv_cont.add_child(sv)

	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.look_at_from_position(Vector3(0, 1.15, 3.25), Vector3(0, 0.94, 0), Vector3.UP)
	sv.add_child(cam)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.90, 0.86)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35, 32, 0)
	key_light.light_energy = 1.45
	key_light.light_color = Color(1.0, 0.96, 0.88)
	sv.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-25, -145, 0)
	rim_light.light_energy = 0.65
	rim_light.light_color = Color(0.75, 0.86, 1.0)
	sv.add_child(rim_light)

	_preview_pivot = Node3D.new()
	sv.add_child(_preview_pivot)
	_preview_holder = Node3D.new()
	_preview_pivot.add_child(_preview_holder)

	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.92
	cyl.bottom_radius = 1.02
	cyl.height = 0.10
	cyl.radial_segments = 16
	ped.mesh = cyl
	ped.position = Vector3(0, -0.05, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.24, 0.27, 0.34)
	ped.material_override = pmat
	_preview_pivot.add_child(ped)

	# Column 3: Play Modes (Offline Bots / Host Lobby / Join IP:Port)
	var play_vb := VBoxContainer.new()
	play_vb.custom_minimum_size = Vector2(390, 0)
	play_vb.add_theme_constant_override("separation", 10)
	cols.add_child(play_vb)

	# Card A: Offline vs Bots
	var off_card := _make_card_panel(390)
	play_vb.add_child(off_card)
	var off_vb := VBoxContainer.new()
	off_vb.add_theme_constant_override("separation", 8)
	off_card.get_child(0).add_child(off_vb)

	var off_t := Label.new()
	off_t.text = "OFFLINE CONTRO I BOT (NUKETOWN)"
	off_t.add_theme_font_size_override("font_size", 16)
	off_t.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	off_vb.add_child(off_t)

	var off_row := HBoxContainer.new()
	off_row.add_theme_constant_override("separation", 8)
	off_vb.add_child(off_row)

	_offline_mode_opt = OptionButton.new()
	_offline_mode_opt.add_item("TCT (6 vs 6)", 0)
	_offline_mode_opt.add_item("Deathmatch FFA", 1)
	_offline_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	off_row.add_child(_offline_mode_opt)

	_offline_diff_opt = OptionButton.new()
	_offline_diff_opt.add_item("Bot: Recluta", 0)
	_offline_diff_opt.add_item("Bot: Normale", 1)
	_offline_diff_opt.add_item("Bot: Veterano", 2)
	_offline_diff_opt.selected = 1
	_offline_diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	off_row.add_child(_offline_diff_opt)

	var off_btn := Button.new()
	off_btn.text = "GIOCA OFFLINE CONTRO I BOT"
	off_btn.custom_minimum_size = Vector2(0, 42)
	off_btn.pressed.connect(_on_play_offline)
	off_vb.add_child(off_btn)

	# Card B: Host Lobby
	var host_card := _make_card_panel(390)
	play_vb.add_child(host_card)
	var host_vb := VBoxContainer.new()
	host_vb.add_theme_constant_override("separation", 6)
	host_card.get_child(0).add_child(host_vb)

	var host_t := Label.new()
	host_t.text = "CREA LOBBY MULTIPLAYER (LAN / TAILSCALE)"
	host_t.add_theme_font_size_override("font_size", 16)
	host_t.add_theme_color_override("font_color", Color(0.98, 0.78, 0.20))
	host_vb.add_child(host_t)

	var ips := NetworkManager.get_local_ips()
	var ip_hint := Label.new()
	var ts_txt := ", ".join(ips["tailscale"]) if not ips["tailscale"].is_empty() else "Nessuno rilevato"
	var lan_txt := ", ".join(ips["lan"]) if not ips["lan"].is_empty() else "127.0.0.1"
	ip_hint.text = "Tailscale IP: %s  |  LAN IP: %s" % [ts_txt, lan_txt]
	ip_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	ip_hint.add_theme_font_size_override("font_size", 12)
	ip_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.88))
	host_vb.add_child(ip_hint)

	var port_hb := HBoxContainer.new()
	port_hb.add_theme_constant_override("separation", 8)
	host_vb.add_child(port_hb)
	var p_lbl := Label.new()
	p_lbl.text = "Porta Lobby:"
	port_hb.add_child(p_lbl)
	_host_port_spin = SpinBox.new()
	_host_port_spin.min_value = 1024
	_host_port_spin.max_value = 65535
	_host_port_spin.value = 7777
	_host_port_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_hb.add_child(_host_port_spin)

	var host_btn := Button.new()
	host_btn.text = "CREA LOBBY (HOST)"
	host_btn.custom_minimum_size = Vector2(0, 42)
	host_btn.pressed.connect(_on_host_lobby)
	host_vb.add_child(host_btn)

	# Card C: Join Lobby (IP:Porta)
	var join_card := _make_card_panel(390)
	play_vb.add_child(join_card)
	var join_vb := VBoxContainer.new()
	join_vb.add_theme_constant_override("separation", 6)
	join_card.get_child(0).add_child(join_vb)

	var join_t := Label.new()
	join_t.text = "UNISCITI A LOBBY (IP:PORTA STILE MINECRAFT)"
	join_t.add_theme_font_size_override("font_size", 15)
	join_t.add_theme_color_override("font_color", Color(0.45, 0.96, 0.55))
	join_vb.add_child(join_t)

	_join_addr_edit = LineEdit.new()
	_join_addr_edit.placeholder_text = "Es. 100.64.x.x:7777 o 192.168.1.50:7777"
	_join_addr_edit.text = "%s:%d" % [GameConfig.last_join_ip, GameConfig.last_join_port]
	_join_addr_edit.custom_minimum_size = Vector2(0, 36)
	join_vb.add_child(_join_addr_edit)

	var join_btn := Button.new()
	join_btn.text = "ACCEDI ALLA LOBBY"
	join_btn.custom_minimum_size = Vector2(0, 42)
	join_btn.pressed.connect(_on_join_lobby)
	join_vb.add_child(join_btn)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 14)
	main_vb.add_child(_status_lbl)


func _make_card_panel(min_w: float, border_col: Color = Color(0.24, 0.28, 0.36)) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.14, 0.19, 0.96)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	p.add_child(m)
	return p


func _on_select_char(cid: String) -> void:
	GameConfig.selected_character_id = cid
	GameConfig.save_settings()
	_refresh_character_ui()


func _refresh_character_ui() -> void:
	var cid := GameConfig.selected_character_id
	var c := GameConfig.get_character(cid)
	for k in _char_buttons:
		var b: Button = _char_buttons[k]
		b.modulate = Color(1.0, 0.88, 0.35) if k == cid else Color(0.85, 0.87, 0.92)

	var w1 := str(GameConfig.get_weapon(str(c["primary"]))["name"])
	var w2 := str(GameConfig.get_weapon(str(c["secondary"]))["name"])
	var w3 := str(GameConfig.get_weapon(str(c["melee"]))["name"])
	_char_details_lbl.text = (
		"AGENTE: %s (%s)\n" +
		"Salute: %d HP  |  Velocità: %d%%\n\n" +
		"1. Primaria: %s\n" +
		"2. Secondaria: %s\n" +
		"3. Corpo a corpo: %s\n\n" +
		"ABILITÀ BO3 [Q]: %s\n%s"
	) % [
		str(c["name"]), str(c["role"]),
		int(c["max_hp"]), int(roundf(float(c["speed_mult"]) * 100.0)),
		w1, w2, w3,
		str(c["ability_name"]), str(c["ability_desc"])
	]

	for child in _preview_holder.get_children():
		child.queue_free()

	var vis := Node3D.new()
	vis.set_script(load("res://scripts/player/character_visuals.gd"))
	_preview_holder.add_child(vis)
	vis.setup(cid, "", 0, false)
	vis.set_overhead_visible(false)
	vis.set_equipped_weapon(str(c["primary"]), false)
	vis.update_visual_state(1.0, "Idle", false, cid == "nima_al_quarismi", false, false)
	_preview_holder.rotation.y = PI


func _on_play_offline() -> void:
	GameConfig.player_name = _name_edit.text.strip_edges() if not _name_edit.text.strip_edges().is_empty() else "Soldato"
	GameConfig.save_settings()
	var is_ffa := _offline_mode_opt.selected == 1
	var cfg := {
		"mode": "FFA" if is_ffa else "TCT",
		"score_limit": 25 if is_ffa else 50,
		"time_limit": 360 if is_ffa else 480,
		"bots_enabled": true,
		"total_slots": 12,
		"bot_difficulty": _offline_diff_opt.selected,
	}
	NetworkManager.start_offline_match(cfg)


func _on_host_lobby() -> void:
	GameConfig.player_name = _name_edit.text.strip_edges() if not _name_edit.text.strip_edges().is_empty() else "Soldato"
	GameConfig.save_settings()
	var port := int(_host_port_spin.value)
	NetworkManager.host_lobby(port, false)


func _on_join_lobby() -> void:
	GameConfig.player_name = _name_edit.text.strip_edges() if not _name_edit.text.strip_edges().is_empty() else "Soldato"
	GameConfig.save_settings()
	var raw := _join_addr_edit.text.strip_edges()
	var ip := raw
	var port := 7777
	if ":" in raw:
		var parts := raw.split(":")
		ip = parts[0].strip_edges()
		if parts.size() > 1 and int(parts[1]) > 0:
			port = int(parts[1])
	NetworkManager.join_lobby(ip, port)


func _on_conn_status(txt: String, is_err: bool) -> void:
	_status_lbl.text = txt
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30) if is_err else Color(0.45, 0.92, 0.55))
