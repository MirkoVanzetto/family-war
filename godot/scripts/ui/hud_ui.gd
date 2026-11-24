extends Control

var _player: CharacterBody3D = null
var _hp_label: Label
var _hp_bar: ProgressBar
var _ammo_label: Label
var _weapon_label: Label
var _score_label: Label
var _timer_label: Label
var _ability_label: Label
var _ability_bar: ProgressBar
var _crosshair_lines: Array[ColorRect] = []
var _hitmarker_root: Control
var _hitmarker_timer: float = 0.0
var _flash_overlay: ColorRect
var _rainbow_overlay: ColorRect
var _scope_overlay: Control
var _respawn_label: Label
var _killfeed_box: VBoxContainer
var _status_banner: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()


func _build_hud() -> void:
	# Flashbang White Overlay (EPICALEE Pelata)
	_flash_overlay = ColorRect.new()
	_flash_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_overlay.color = Color(1, 1, 1, 0)
	_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_overlay)

	# Rainbow Trippy Overlay (TWINS TOWERS Cloud)
	_rainbow_overlay = ColorRect.new()
	_rainbow_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rainbow_overlay.color = Color(0.85, 0.25, 0.95, 0)
	_rainbow_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rainbow_overlay)

	# Sniper Scope Overlay (BASO ADS)
	_scope_overlay = Control.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_overlay.visible = false
	var h_line := ColorRect.new()
	h_line.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	h_line.custom_minimum_size = Vector2(0, 2)
	h_line.color = Color(0, 0, 0, 0.85)
	_scope_overlay.add_child(h_line)
	var v_line := ColorRect.new()
	v_line.set_anchors_preset(Control.PRESET_VCENTER_WIDE)
	v_line.custom_minimum_size = Vector2(2, 0)
	v_line.color = Color(0, 0, 0, 0.85)
	_scope_overlay.add_child(v_line)
	add_child(_scope_overlay)

	# Top-center Match Score & Timer
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_panel.position = Vector2(-170, 12)
	top_panel.custom_minimum_size = Vector2(340, 56)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.07, 0.08, 0.12, 0.78)
	tsb.set_corner_radius_all(8)
	top_panel.add_theme_stylebox_override("panel", tsb)
	var top_hb := HBoxContainer.new()
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hb.add_theme_constant_override("separation", 22)
	top_panel.add_child(top_hb)

	_score_label = Label.new()
	_score_label.add_theme_font_size_override("font_size", 22)
	_score_label.text = "BLU 0 - 0 ROSSO"
	top_hb.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 22)
	_timer_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.25))
	_timer_label.text = "08:00"
	top_hb.add_child(_timer_label)
	add_child(top_panel)

	# Top-right Killfeed
	_killfeed_box = VBoxContainer.new()
	_killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_killfeed_box.position = Vector2(-360, 14)
	_killfeed_box.custom_minimum_size = Vector2(345, 180)
	_killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_killfeed_box)

	# Crosshair at Screen Center
	var ch_center := Control.new()
	ch_center.set_anchors_preset(Control.PRESET_CENTER)
	ch_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ch_center)
	for offset_size in [
		[Vector2(-12, -1.5), Vector2(8, 3)],
		[Vector2(4, -1.5), Vector2(8, 3)],
		[Vector2(-1.5, -12), Vector2(3, 8)],
		[Vector2(-1.5, 4), Vector2(3, 8)],
	]:
		var cr := ColorRect.new()
		cr.position = offset_size[0]
		cr.size = offset_size[1]
		cr.color = Color(0.25, 1.0, 0.45, 0.92)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ch_center.add_child(cr)
		_crosshair_lines.append(cr)

	# Hitmarker X
	_hitmarker_root = Control.new()
	_hitmarker_root.set_anchors_preset(Control.PRESET_CENTER)
	_hitmarker_root.visible = false
	_hitmarker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ang in [45.0, -45.0, 135.0, -135.0]:
		var hr := ColorRect.new()
		hr.size = Vector2(10, 2.5)
		hr.pivot_offset = Vector2(-4, 1.25)
		hr.position = Vector2(4, -1.25)
		hr.rotation_degrees = ang
		hr.color = Color.WHITE
		hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hitmarker_root.add_child(hr)
	add_child(_hitmarker_root)

	# Bottom-left Health & Character
	var hp_panel := PanelContainer.new()
	hp_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_panel.position = Vector2(20, -104)
	hp_panel.custom_minimum_size = Vector2(260, 84)
	hp_panel.add_theme_stylebox_override("panel", tsb)
	var hp_vb := VBoxContainer.new()
	hp_panel.add_child(hp_vb)

	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 24)
	_hp_label.text = "100 HP"
	hp_vb.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(236, 18)
	_hp_bar.show_percentage = false
	hp_vb.add_child(_hp_bar)
	add_child(hp_panel)

	# Bottom-center BO3 Ability Meter (Q)
	var ab_panel := PanelContainer.new()
	ab_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ab_panel.position = Vector2(-160, -96)
	ab_panel.custom_minimum_size = Vector2(320, 76)
	ab_panel.add_theme_stylebox_override("panel", tsb)
	var ab_vb := VBoxContainer.new()
	ab_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	ab_panel.add_child(ab_vb)

	_ability_label = Label.new()
	_ability_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ability_label.add_theme_font_size_override("font_size", 16)
	_ability_label.text = "[Q] Abilità: 0%"
	ab_vb.add_child(_ability_label)

	_ability_bar = ProgressBar.new()
	_ability_bar.custom_minimum_size = Vector2(290, 18)
	_ability_bar.max_value = 100.0
	_ability_bar.show_percentage = false
	ab_vb.add_child(_ability_bar)
	add_child(ab_panel)

	# Bottom-right Ammo & Weapon
	var am_panel := PanelContainer.new()
	am_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	am_panel.position = Vector2(-280, -104)
	am_panel.custom_minimum_size = Vector2(260, 84)
	am_panel.add_theme_stylebox_override("panel", tsb)
	var am_vb := VBoxContainer.new()
	am_panel.add_child(am_vb)

	_weapon_label = Label.new()
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 16)
	am_vb.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 26)
	am_vb.add_child(_ammo_label)
	add_child(am_panel)

	# Status / Respawn Center Banner
	_respawn_label = Label.new()
	_respawn_label.set_anchors_preset(Control.PRESET_CENTER)
	_respawn_label.position = Vector2(-220, 70)
	_respawn_label.custom_minimum_size = Vector2(440, 48)
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 26)
	_respawn_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
	_respawn_label.visible = false
	add_child(_respawn_label)

	_status_banner = Label.new()
	_status_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_status_banner.position = Vector2(-240, 76)
	_status_banner.custom_minimum_size = Vector2(480, 32)
	_status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_banner.add_theme_font_size_override("font_size", 18)
	_status_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	add_child(_status_banner)


func bind_player(p: CharacterBody3D) -> void:
	_player = p
	_player.local_hit_confirmed.connect(_on_hit_confirmed)


func _on_hit_confirmed(is_hs: bool, killed: bool) -> void:
	_hitmarker_timer = 0.16 if killed else 0.11
	var col := Color(1.0, 0.25, 0.20) if killed else (Color(1.0, 0.85, 0.18) if is_hs else Color.WHITE)
	for c in _hitmarker_root.get_children():
		if c is ColorRect:
			c.color = col
	_hitmarker_root.visible = true


func push_killfeed(k_name: String, k_team: int, v_name: String, v_team: int, w_name: String, is_hs: bool) -> void:
	var lbl := Label.new()
	var hs_tag := " [HS]" if is_hs else ""
	lbl.text = "%s  [%s%s]  %s" % [k_name, w_name, hs_tag, v_name]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 15)
	var col := Color(0.5, 0.82, 1.0) if k_team == 0 else Color(1.0, 0.45, 0.42)
	if str(NetworkManager.lobby_config.get("mode", "TCT")) == "FFA":
		col = Color(0.96, 0.84, 0.38)
	lbl.add_theme_color_override("font_color", col)
	_killfeed_box.add_child(lbl)
	if _killfeed_box.get_child_count() > 5:
		_killfeed_box.get_child(0).queue_free()
	var tw := lbl.create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)


func _process(delta: float) -> void:
	# Match timer & score
	var secs := int(ceilf(NetworkManager.match_time_remaining))
	_timer_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "TCT":
		_score_label.text = "BLU %d  -  %d ROSSO" % [NetworkManager.team_scores[0], NetworkManager.team_scores[1]]
	else:
		var my_kills := 0
		if _player != null and NetworkManager.players.has(_player.player_id):
			my_kills = int(NetworkManager.players[_player.player_id]["kills"])
		_score_label.text = "FFA  |  %d / %d KILL" % [my_kills, int(NetworkManager.lobby_config.get("score_limit", 25))]

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			_hitmarker_root.visible = false

	if _player == null or not is_instance_valid(_player):
		return

	# HP
	_hp_bar.max_value = _player.max_hp
	_hp_bar.value = _player.hp
	_hp_label.text = "%s · %d HP" % [GameConfig.get_character(_player.char_id)["name"], int(ceilf(_player.hp))]

	# Weapon & Ammo
	var wid: String = _player.get_active_weapon_id()
	var w := GameConfig.get_weapon(wid)
	_weapon_label.text = str(w["name"])
	if _player.is_reloading:
		_ammo_label.text = "RICARICA..."
	elif _player.annihilator_active:
		_ammo_label.text = "∞ / .50"
	elif bool(w.get("is_melee", false)):
		_ammo_label.text = "MELEE"
	else:
		var cur_m: int = _player.mags[_player.current_slot]
		var max_m: int = int(w["mag_size"])
		_ammo_label.text = "%d / %d" % [cur_m, max_m]

	# BO3 Ability Bar
	var c := GameConfig.get_character(_player.char_id)
	if _player.ability_active_timer > 0.0:
		_ability_bar.value = (_player.ability_active_timer / float(c["ability_duration"])) * 100.0
		var extra := ""
		if _player.char_id == "nima_al_quarismi":
			extra = " [Q: LANCIA!]" if _player.scimitar_recall_timer <= 0.0 else " [RECALL %.1fs]" % _player.scimitar_recall_timer
		_ability_label.text = "%s ATTIVO (%.1fs)%s" % [str(c["ability_name"]), _player.ability_active_timer, extra]
	elif _player.ability_charge >= 100.0:
		_ability_bar.value = 100.0
		_ability_label.text = "[Q] %s — PRONTA!" % str(c["ability_name"])
	else:
		_ability_bar.value = _player.ability_charge
		_ability_label.text = "[Q] %s: %d%%" % [str(c["ability_name"]), int(_player.ability_charge)]

	# Scope & Crosshair visibility
	var is_sniper_scoped: bool = (wid == "sniper_hunter" and _player.ads_alpha > 0.65)
	_scope_overlay.visible = is_sniper_scoped
	for cl in _crosshair_lines:
		cl.visible = not is_sniper_scoped and _player.is_alive

	# Flashbang & Rainbow effects
	var f_alpha := clampf(_player.flash_timer / 2.2, 0.0, 0.98) if _player.flash_timer > 0.0 else 0.0
	_flash_overlay.color.a = f_alpha

	if _player.rainbow_slow_timer > 0.0:
		var hue := fmod(Time.get_ticks_msec() * 0.0012, 1.0)
		var rc := Color.from_hsv(hue, 0.85, 0.95, 0.24)
		_rainbow_overlay.color = rc
	else:
		_rainbow_overlay.color.a = 0.0

	# Respawn & Status text
	if not _player.is_alive:
		_respawn_label.visible = true
		_respawn_label.text = "ELIMINATO — Respawn tra %.1fs" % maxf(0.0, _player.respawn_timer)
	else:
		_respawn_label.visible = false

	var notes: Array[String] = []
	if _player.is_upside_down:
		notes.append("ARMATURA CINETICA SOTTO SOPRA ATTIVA!")
	if _player.carpet_active:
		notes.append("TAPPETO VOLANTE: TIENI SPAZIO PER VOLARE!")
	if _player.vision_revealed_timer > 0.0:
		notes.append("SEI STATO RILEVATO DA IMPULSO VISIVO!")
	if _player.rainbow_slow_timer > 0.0:
		notes.append("NUBE ARCOBALENO: RALLENTATO!")
	_status_banner.text = "  |  ".join(notes)
