extends Control

var _player: CharacterBody3D = null
var _hp_label: Label
var _hp_bar: ProgressBar
var _ammo_label: Label
var _weapon_label: Label
var _slots_label: Label
var _score_label: Label
var _timer_label: Label
var _ability_label: Label
var _ability_bar: ProgressBar
var _crosshair_root: Control
var _crosshair_bars: Array[Control] = []
var _reload_bar_root: Control
var _reload_bar_fill: ColorRect
var _hitmarker_root: Control
var _hitmarker_ticks: Array[ColorRect] = []
var _hit_badge_lbl: Label
var _hitmarker_timer: float = 0.0
var _damage_popups_layer: Control
var _blood_vignette: TextureRect
var _damage_flash_alpha: float = 0.0
var _damage_is_burn: bool = false
var _heartbeat_cooldown: float = 0.0
var _swap_banner_timer: float = 0.0
var _swap_banner_text: String = ""
var _flash_overlay: ColorRect
var _rainbow_overlay: ColorRect
var _scope_overlay: Control
var _respawn_label: Label
var _killfeed_box: VBoxContainer
var _status_banner: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_force_ignore_mouse(self)


func _force_ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in node.get_children():
		_force_ignore_mouse(c)


func _make_hud_box_style(border_col: Color = Color(0.28, 0.34, 0.45, 0.85)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.82)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_hud() -> void:
	# 1. Sniper Scope Overlay (BASO ADS) — 100% MOUSE_FILTER_IGNORE
	_scope_overlay = Control.new()
	add_child(_scope_overlay)
	_scope_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.visible = false

	for rect_anchors in [
		[0.0, 0.0, 0.22, 1.0],
		[0.78, 0.0, 1.0, 1.0],
		[0.22, 0.0, 0.78, 0.08],
		[0.22, 0.92, 0.78, 1.0],
	]:
		var mask := ColorRect.new()
		mask.color = Color(0.02, 0.03, 0.04, 0.92)
		_scope_overlay.add_child(mask)
		mask.anchor_left = rect_anchors[0]
		mask.anchor_top = rect_anchors[1]
		mask.anchor_right = rect_anchors[2]
		mask.anchor_bottom = rect_anchors[3]
		mask.offset_left = 0
		mask.offset_top = 0
		mask.offset_right = 0
		mask.offset_bottom = 0

	var scope_center := CenterContainer.new()
	_scope_overlay.add_child(scope_center)
	scope_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var reticle_holder := Control.new()
	scope_center.add_child(reticle_holder)

	var h_ret := ColorRect.new()
	h_ret.color = Color(0.05, 0.05, 0.05, 0.92)
	h_ret.size = Vector2(900, 2)
	h_ret.position = Vector2(-450, -1)
	reticle_holder.add_child(h_ret)

	var v_ret := ColorRect.new()
	v_ret.color = Color(0.05, 0.05, 0.05, 0.92)
	v_ret.size = Vector2(2, 640)
	v_ret.position = Vector2(-1, -320)
	reticle_holder.add_child(v_ret)

	var red_dot := ColorRect.new()
	red_dot.color = Color(1.0, 0.18, 0.15, 0.95)
	red_dot.size = Vector2(4, 4)
	red_dot.position = Vector2(-2, -2)
	reticle_holder.add_child(red_dot)

	# 2. Screen Effects Overlays (Rainbow Slow + CoD Crimson Blood Damage Vignette!)
	_rainbow_overlay = ColorRect.new()
	_rainbow_overlay.color = Color(0.85, 0.25, 0.95, 0.0)
	add_child(_rainbow_overlay)
	_rainbow_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_blood_vignette = TextureRect.new()
	_blood_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blood_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_blood_vignette.texture = _create_cod_blood_vignette_tex()
	_blood_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_blood_vignette)
	_blood_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 3. Floating Damage Numbers Layer
	_damage_popups_layer = Control.new()
	add_child(_damage_popups_layer)
	_damage_popups_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 4. Exact Center Crosshair, Reload Bar & Crisp Animated Hitmarker
	var center_wrap := CenterContainer.new()
	add_child(center_wrap)
	center_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center_origin := Control.new()
	center_wrap.add_child(center_origin)

	_crosshair_root = Control.new()
	center_origin.add_child(_crosshair_root)
	var cdot := ColorRect.new()
	cdot.size = Vector2(3, 3)
	cdot.position = Vector2(-1.5, -1.5)
	cdot.color = Color(0.25, 1.0, 0.55, 0.95)
	_crosshair_root.add_child(cdot)

	for sz in [Vector2(9, 3), Vector2(9, 3), Vector2(3, 9), Vector2(3, 9)]:
		var bg_bar := ColorRect.new()
		bg_bar.size = sz + Vector2(2, 2)
		bg_bar.color = Color(0, 0, 0, 0.80)
		var fg_bar := ColorRect.new()
		fg_bar.size = sz
		fg_bar.position = Vector2(1, 1)
		fg_bar.color = Color(0.25, 1.0, 0.55, 0.95)
		bg_bar.add_child(fg_bar)
		_crosshair_root.add_child(bg_bar)
		_crosshair_bars.append(bg_bar)

	# Sleek Center Reload Progress Bar below Crosshair!
	_reload_bar_root = Control.new()
	_reload_bar_root.visible = false
	center_origin.add_child(_reload_bar_root)
	var r_bg := ColorRect.new()
	r_bg.size = Vector2(84, 7)
	r_bg.position = Vector2(-42, 32)
	r_bg.color = Color(0.04, 0.05, 0.08, 0.86)
	_reload_bar_root.add_child(r_bg)
	_reload_bar_fill = ColorRect.new()
	_reload_bar_fill.size = Vector2(80, 3)
	_reload_bar_fill.position = Vector2(-40, 34)
	_reload_bar_fill.color = Color(0.98, 0.82, 0.22, 0.96)
	_reload_bar_root.add_child(_reload_bar_fill)

	# Hitmarker X
	_hitmarker_root = Control.new()
	_hitmarker_root.visible = false
	center_origin.add_child(_hitmarker_root)
	for ang in [45.0, -45.0, 135.0, -135.0]:
		var arm := Control.new()
		arm.rotation_degrees = ang
		var shadow := ColorRect.new()
		shadow.position = Vector2(5, -2.5)
		shadow.size = Vector2(14, 5)
		shadow.color = Color(0, 0, 0, 0.85)
		arm.add_child(shadow)
		var tick := ColorRect.new()
		tick.position = Vector2(6, -1.5)
		tick.size = Vector2(12, 3)
		tick.color = Color.WHITE
		arm.add_child(tick)
		_hitmarker_root.add_child(arm)
		_hitmarker_ticks.append(tick)

	_hit_badge_lbl = Label.new()
	_hit_badge_lbl.position = Vector2(-95, 22)
	_hit_badge_lbl.custom_minimum_size = Vector2(190, 28)
	_hit_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_badge_lbl.add_theme_font_size_override("font_size", 16)
	_hit_badge_lbl.add_theme_constant_override("outline_size", 5)
	_hit_badge_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_hitmarker_root.add_child(_hit_badge_lbl)

	# Respawn Center Banner
	_respawn_label = Label.new()
	_respawn_label.position = Vector2(-260, 56)
	_respawn_label.custom_minimum_size = Vector2(520, 44)
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 24)
	_respawn_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
	_respawn_label.add_theme_constant_override("outline_size", 6)
	_respawn_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_respawn_label.visible = false
	center_origin.add_child(_respawn_label)

	# 5. Responsive MarginContainer Layout for Top & Bottom HUD Bars
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 18)

	var main_vb := VBoxContainer.new()
	margin.add_child(main_vb)

	var top_hb := HBoxContainer.new()
	main_vb.add_child(top_hb)

	var left_hints := VBoxContainer.new()
	left_hints.custom_minimum_size = Vector2(320, 0)
	top_hb.add_child(left_hints)
	var hint_lbl := Label.new()
	hint_lbl.text = "[M] Cambia Agente   |   [TAB] Classifica   |   [ESC] Menu\n[SHIFT/C] Slide-Hop   |   [Q] Abilità BO3"
	hint_lbl.add_theme_font_size_override("font_size", 13)
	hint_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92, 0.88))
	hint_lbl.add_theme_constant_override("outline_size", 4)
	hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	left_hints.add_child(hint_lbl)

	var top_spacer_l := Control.new()
	top_spacer_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(top_spacer_l)

	var score_panel := PanelContainer.new()
	score_panel.add_theme_stylebox_override("panel", _make_hud_box_style(Color(0.98, 0.78, 0.20, 0.85)))
	top_hb.add_child(score_panel)
	var score_vb := VBoxContainer.new()
	score_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	score_panel.add_child(score_vb)
	var score_inner_hb := HBoxContainer.new()
	score_inner_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	score_inner_hb.add_theme_constant_override("separation", 20)
	score_vb.add_child(score_inner_hb)

	_score_label = Label.new()
	_score_label.add_theme_font_size_override("font_size", 22)
	_score_label.text = "BLU 0  -  0 ROSSO"
	score_inner_hb.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 22)
	_timer_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.25))
	_timer_label.text = "08:00"
	score_inner_hb.add_child(_timer_label)

	_status_banner = Label.new()
	_status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_banner.add_theme_font_size_override("font_size", 14)
	_status_banner.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	score_vb.add_child(_status_banner)

	var top_spacer_r := Control.new()
	top_spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(top_spacer_r)

	_killfeed_box = VBoxContainer.new()
	_killfeed_box.custom_minimum_size = Vector2(300, 0)
	_killfeed_box.add_theme_constant_override("separation", 3)
	top_hb.add_child(_killfeed_box)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vb.add_child(mid_spacer)

	var bot_hb := HBoxContainer.new()
	bot_hb.alignment = BoxContainer.ALIGNMENT_END
	main_vb.add_child(bot_hb)

	var hp_panel := PanelContainer.new()
	hp_panel.custom_minimum_size = Vector2(275, 80)
	hp_panel.add_theme_stylebox_override("panel", _make_hud_box_style(Color(0.32, 0.88, 0.48, 0.85)))
	bot_hb.add_child(hp_panel)
	var hp_vb := VBoxContainer.new()
	hp_vb.add_theme_constant_override("separation", 6)
	hp_panel.add_child(hp_vb)

	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 22)
	_hp_label.text = "BASO · 85 HP"
	hp_vb.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(245, 18)
	_hp_bar.show_percentage = false
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.24, 0.88, 0.42)
	hp_fill.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_vb.add_child(_hp_bar)

	var bot_sp1 := Control.new()
	bot_sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_hb.add_child(bot_sp1)

	var ab_panel := PanelContainer.new()
	ab_panel.custom_minimum_size = Vector2(350, 78)
	ab_panel.add_theme_stylebox_override("panel", _make_hud_box_style(Color(0.98, 0.76, 0.18, 0.90)))
	bot_hb.add_child(ab_panel)
	var ab_vb := VBoxContainer.new()
	ab_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	ab_vb.add_theme_constant_override("separation", 6)
	ab_panel.add_child(ab_vb)

	_ability_label = Label.new()
	_ability_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ability_label.add_theme_font_size_override("font_size", 16)
	_ability_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
	_ability_label.text = "[Q] Abilità: 0%"
	ab_vb.add_child(_ability_label)

	_ability_bar = ProgressBar.new()
	_ability_bar.custom_minimum_size = Vector2(320, 16)
	_ability_bar.max_value = 100.0
	_ability_bar.show_percentage = false
	var ab_fill := StyleBoxFlat.new()
	ab_fill.bg_color = Color(0.98, 0.75, 0.14)
	ab_fill.set_corner_radius_all(4)
	_ability_bar.add_theme_stylebox_override("fill", ab_fill)
	ab_vb.add_child(_ability_bar)

	var bot_sp2 := Control.new()
	bot_sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_hb.add_child(bot_sp2)

	var am_panel := PanelContainer.new()
	am_panel.custom_minimum_size = Vector2(275, 84)
	am_panel.add_theme_stylebox_override("panel", _make_hud_box_style(Color(0.42, 0.75, 1.0, 0.85)))
	bot_hb.add_child(am_panel)
	var am_vb := VBoxContainer.new()
	am_vb.add_theme_constant_override("separation", 2)
	am_panel.add_child(am_vb)

	_slots_label = Label.new()
	_slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slots_label.add_theme_font_size_override("font_size", 12)
	_slots_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
	_slots_label.text = "[1] PRIMARIA  ·  [2] SECONDARIA  ·  [3] MELEE"
	am_vb.add_child(_slots_label)

	_weapon_label = Label.new()
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 16)
	_weapon_label.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0))
	am_vb.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 26)
	_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75))
	am_vb.add_child(_ammo_label)

	_flash_overlay = ColorRect.new()
	_flash_overlay.color = Color(1, 1, 1, 0)
	add_child(_flash_overlay)
	_flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _create_cod_blood_vignette_tex() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var sz := 160
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			# Elliptical corner-heavy distance (keeps center aiming reticle 100% crystal-clear!)
			var r := sqrt(nx * nx * 1.04 + ny * ny * 1.08)
			if r <= 0.44:
				img.set_pixel(x, y, Color(0.75, 0.02, 0.02, 0.0))
			else:
				var ang := atan2(ny, nx)
				var veins := 0.86 + 0.14 * sin(ang * 7.0 + r * 6.0) * cos(ang * 13.0 - r * 4.0)
				var edge_t := clampf((r - 0.44) / 0.86, 0.0, 1.0)
				var alpha := pow(edge_t, 1.55) * 0.92 * veins
				var dark := lerpf(0.84, 0.42, edge_t)
				img.set_pixel(x, y, Color(dark, 0.02, 0.02, clampf(alpha, 0.0, 0.96)))
	return ImageTexture.create_from_image(img)


func bind_player(p: CharacterBody3D) -> void:
	_player = p
	_player.local_hit_confirmed.connect(_on_hit_confirmed)
	_player.local_damage_taken.connect(_on_local_damage_taken)
	_player.local_character_switched.connect(_on_local_character_switched)


func _on_local_damage_taken(dmg_amount: float, is_burn: bool) -> void:
	var boost := clampf(dmg_amount / 42.0, 0.28, 0.78)
	_damage_flash_alpha = clampf(_damage_flash_alpha + boost, 0.0, 0.95)
	_damage_is_burn = is_burn


func _on_local_character_switched(new_char_id: String) -> void:
	var cname := str(GameConfig.get_character(new_char_id)["name"])
	_swap_banner_text = "AGENTE SCHIERATO: %s!" % cname
	_swap_banner_timer = 2.6
	_damage_flash_alpha = 0.0


func _on_hit_confirmed(dmg_amount: int, world_pos: Vector3, is_hs: bool, killed: bool) -> void:
	_hitmarker_timer = 0.26 if killed else 0.17
	var col := Color(1.0, 0.20, 0.16) if killed else (Color(1.0, 0.88, 0.14) if is_hs else Color.WHITE)
	for tick in _hitmarker_ticks:
		tick.color = col
	if killed:
		_hit_badge_lbl.text = "ELIMINATO! +%d" % (125 if is_hs else 100)
		_hit_badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.30, 0.24))
	elif is_hs:
		_hit_badge_lbl.text = "HEADSHOT!"
		_hit_badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.18))
	else:
		_hit_badge_lbl.text = ""

	_hitmarker_root.visible = true
	_hitmarker_root.scale = Vector2.ONE * (1.55 if (killed or is_hs) else 1.32)
	_spawn_damage_popup(dmg_amount, world_pos, is_hs, killed)


func _spawn_damage_popup(dmg: int, world_pos: Vector3, is_hs: bool, killed: bool) -> void:
	if _player == null or _player.camera == null:
		return
	var vp_size := get_viewport_rect().size
	var screen_pos := vp_size * 0.5 + Vector2(randf_range(-24.0, 24.0), -28.0)
	if not _player.camera.is_position_behind(world_pos):
		screen_pos = _player.camera.unproject_position(world_pos) + Vector2(randf_range(-16.0, 16.0), -18.0)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = ("%d CRIT!" % dmg) if is_hs else str(dmg)
	lbl.add_theme_font_size_override("font_size", 26 if (is_hs or killed) else 21)
	var col := Color(1.0, 0.88, 0.15) if is_hs else (Color(1.0, 0.32, 0.25) if killed else Color(1.0, 1.0, 1.0))
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	lbl.position = screen_pos - Vector2(30, 14)
	_damage_popups_layer.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 52.0, 0.68).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.68).set_delay(0.15)
	tw.chain().tween_callback(lbl.queue_free)


func push_killfeed(k_name: String, k_team: int, v_name: String, _v_team: int, w_name: String, is_hs: bool) -> void:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs_tag := " [HS]" if is_hs else ""
	lbl.text = "%s  [%s%s]  %s" % [k_name, w_name, hs_tag, v_name]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	var col := Color(0.48, 0.84, 1.0) if k_team == 0 else Color(1.0, 0.45, 0.42)
	if str(NetworkManager.lobby_config.get("mode", "TCT")) == "FFA":
		col = Color(0.98, 0.86, 0.38)
	lbl.add_theme_color_override("font_color", col)
	_killfeed_box.add_child(lbl)
	if _killfeed_box.get_child_count() > 6:
		_killfeed_box.get_child(0).queue_free()
	var tw := lbl.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)


func _process(delta: float) -> void:
	var secs := int(ceilf(NetworkManager.match_time_remaining))
	_timer_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "TCT":
		_score_label.text = "BLU %d   —   %d ROSSO" % [int(NetworkManager.team_scores[0]), int(NetworkManager.team_scores[1])]
	else:
		var my_kills := 0
		if _player != null and NetworkManager.players.has(_player.player_id):
			my_kills = int(NetworkManager.players[_player.player_id]["kills"])
		_score_label.text = "FFA  |  %d / %d KILL" % [my_kills, int(NetworkManager.lobby_config.get("score_limit", 25))]

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		_hitmarker_root.scale = _hitmarker_root.scale.lerp(Vector2.ONE, minf(1.0, delta * 22.0))
		if _hitmarker_timer <= 0.0:
			_hitmarker_root.visible = false

	if _swap_banner_timer > 0.0:
		_swap_banner_timer = maxf(0.0, _swap_banner_timer - delta)

	if _player == null or not is_instance_valid(_player):
		return

	_hp_bar.max_value = _player.max_hp
	_hp_bar.value = _player.hp
	_hp_label.text = "%s · %d / %d HP" % [GameConfig.get_character(_player.char_id)["name"], int(ceilf(_player.hp)), int(_player.max_hp)]

	# CoD Crimson Damage Vignette + Low-HP Heartbeat!
	_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 1.35)
	var hp_ratio := clampf(_player.hp / maxf(1.0, _player.max_hp), 0.0, 1.0)
	var low_hp_alpha := 0.0
	if _player.is_alive and hp_ratio < 0.68:
		var wound := clampf((0.68 - hp_ratio) / 0.52, 0.0, 1.0)
		var pulse := 0.82 + 0.18 * sin(Time.get_ticks_msec() * 0.0085)
		low_hp_alpha = wound * 0.72 * pulse
		if hp_ratio < 0.36:
			_heartbeat_cooldown -= delta
			if _heartbeat_cooldown <= 0.0:
				_heartbeat_cooldown = 0.90
				AudioManager.play_2d("heartbeat", 0.02, -4.5)
		else:
			_heartbeat_cooldown = 0.0
	elif not _player.is_alive:
		low_hp_alpha = 0.55

	var burn_vignette := 0.28 if (_player.is_alive and _player.burn_timer > 0.0) else 0.0
	var final_blood_a := clampf(maxf(maxf(_damage_flash_alpha, low_hp_alpha), burn_vignette), 0.0, 0.94)
	if _blood_vignette != null:
		var tint := Color(1.0, 0.42, 0.18, final_blood_a) if (_player.burn_timer > 0.0 or (_damage_is_burn and _damage_flash_alpha > 0.1)) else Color(1.0, 1.0, 1.0, final_blood_a)
		_blood_vignette.modulate = tint

	var wid: String = _player.get_active_weapon_id()
	var w := GameConfig.get_weapon(wid)
	_weapon_label.text = str(w["name"])
	if _player.is_reloading:
		_ammo_label.text = "RICARICA..."
		_reload_bar_root.visible = _player.is_alive
		var prog := clampf(1.0 - (_player.reload_timer / maxf(0.1, _player.reload_total_time)), 0.0, 1.0)
		_reload_bar_fill.size.x = 80.0 * prog
	else:
		_reload_bar_root.visible = false
		if _player.annihilator_active:
			_ammo_label.text = "∞  CALIBRO .50"
		elif bool(w.get("is_melee", false)):
			_ammo_label.text = "CORPO A CORPO"
		else:
			var cur_m: int = _player.mags[_player.current_slot]
			var max_m: int = int(w["mag_size"])
			_ammo_label.text = "%d / %d" % [cur_m, max_m]

	var is_sniper_scoped: bool = (wid == "sniper_hunter" and _player.ads_alpha > 0.72 and _player.is_alive)
	_scope_overlay.visible = is_sniper_scoped
	_crosshair_root.visible = (not is_sniper_scoped) and _player.is_alive
	var move_spd := Vector2(_player.velocity.x, _player.velocity.z).length()
	var base_gap := lerpf(4.5 + clampf(move_spd * 0.42, 0.0, 4.8), 2.2, _player.ads_alpha)
	var gap: float = base_gap + float(_player.recoil_bloom) * 8.5
	if _crosshair_bars.size() == 4:
		_crosshair_bars[0].position = Vector2(-gap - 11.0, -2.5)
		_crosshair_bars[1].position = Vector2(gap, -2.5)
		_crosshair_bars[2].position = Vector2(-2.5, -gap - 11.0)
		_crosshair_bars[3].position = Vector2(-2.5, gap)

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

	var f_alpha := clampf(_player.flash_timer / 2.2, 0.0, 0.98) if _player.flash_timer > 0.0 else 0.0
	_flash_overlay.color.a = f_alpha

	if _player.rainbow_slow_timer > 0.0:
		var hue := fmod(Time.get_ticks_msec() * 0.0012, 1.0)
		_rainbow_overlay.color = Color.from_hsv(hue, 0.85, 0.95, 0.24)
	else:
		_rainbow_overlay.color.a = 0.0

	if not _player.is_alive:
		_respawn_label.visible = true
		_respawn_label.text = "ELIMINATO — Respawn tra %.1fs  |  [M] Cambia Agente" % maxf(0.0, _player.respawn_timer)
	else:
		_respawn_label.visible = false

	var notes: Array[String] = []
	if _swap_banner_timer > 0.0:
		notes.append(_swap_banner_text)
	if _player.burn_timer > 0.0:
		notes.append("IN FIAMME! (-5 HP/s · %.1fs)" % _player.burn_timer)
	if _player.is_upside_down:
		notes.append("ARMATURA CINETICA SOTTO SOPRA ATTIVA!")
	if _player.carpet_active:
		notes.append("TAPPETO VOLANTE: TIENI SPAZIO PER VOLARE!")
	if _player.char_id == "baso" and _player.ability_active_timer > 0.0:
		notes.append("IMPULSO VISIVO ATTIVO!")
	if _player.rainbow_slow_timer > 0.0:
		notes.append("NUBE ARCOBALENO: RALLENTATO!")
	_status_banner.text = "  |  ".join(notes)
	_status_banner.visible = not notes.is_empty()
