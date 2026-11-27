extends Node3D

var player_nodes: Dictionary = {} # player_id -> CharacterBody3D
var local_player: CharacterBody3D = null
var hud: Control = null
var scoreboard: Control = null
var pause_menu: Control = null
var char_select_menu: Control = null

# Centered Match Over UI
var match_over_root: Control = null
var _match_winner_lbl: Label = null
var _match_sub_lbl: Label = null
var _match_rows_box: VBoxContainer = null
var _replay_btn: Button = null
var _menu_btn: Button = null

# Full-Scale Nuketown v4 Spawns (Godot X, Y, Z)
const TEAM0_SPAWNS := [
	{"pos": Vector3(-48.5, 0.40, -14.0), "yaw": -PI * 0.5},
	{"pos": Vector3(-48.5, 0.40, 2.0), "yaw": -PI * 0.5},
	{"pos": Vector3(-55.0, 0.40, 14.0), "yaw": -PI * 0.45},
	{"pos": Vector3(-46.5, 0.40, 18.0), "yaw": -PI * 0.60},
	{"pos": Vector3(-34.0, 0.40, -26.0), "yaw": -PI * 0.30},
	{"pos": Vector3(-56.0, 0.40, -4.0), "yaw": -PI * 0.50},
]

const TEAM1_SPAWNS := [
	{"pos": Vector3(48.5, 0.40, 14.0), "yaw": PI * 0.5},
	{"pos": Vector3(48.5, 0.40, -2.0), "yaw": PI * 0.5},
	{"pos": Vector3(55.0, 0.40, -14.0), "yaw": PI * 0.55},
	{"pos": Vector3(46.5, 0.40, -18.0), "yaw": PI * 0.40},
	{"pos": Vector3(34.0, 0.40, 26.0), "yaw": PI * 0.70},
	{"pos": Vector3(56.0, 0.40, 4.0), "yaw": PI * 0.50},
]

const FFA_EXTRA_SPAWNS := [
	{"pos": Vector3(0.0, 0.40, -34.0), "yaw": PI},
	{"pos": Vector3(0.0, 0.40, 34.0), "yaw": 0.0},
	{"pos": Vector3(-16.0, 0.40, -30.0), "yaw": PI * 0.85},
	{"pos": Vector3(16.0, 0.40, 30.0), "yaw": -PI * 0.15},
]


static func node_name_for_pid(pid: int) -> String:
	return ("Bot_%d" % abs(pid)) if pid < 0 else ("Player_%d" % pid)


func _ready() -> void:
	_setup_environment()
	_load_nuketown_map()
	_setup_ui()
	_spawn_all_players()

	NetworkManager.match_ended.connect(_on_match_ended)
	NetworkManager.killfeed_event.connect(_on_killfeed_event)

	AudioManager.start_match_music()
	NetworkManager.notify_local_world_ready()


func _exit_tree() -> void:
	AudioManager.stop_match_music()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.38, 0.65, 0.92)
	sky_mat.sky_horizon_color = Color(0.95, 0.84, 0.68)
	sky_mat.ground_bottom_color = Color(0.60, 0.47, 0.33)
	sky_mat.ground_horizon_color = Color(0.88, 0.76, 0.59)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.90, 0.81, 0.67)
	env.fog_density = 0.0015
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	if DisplayServer.get_name() != "headless":
		env.glow_enabled = true
		env.glow_intensity = 0.42
		env.glow_bloom = 0.08
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.ssao_enabled = true
		env.ssao_radius = 1.15
		env.ssao_intensity = 1.35

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.94, 0.83)
	sun.rotation_degrees = Vector3(-46.0, 36.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 185.0
	sun.shadow_blur = 1.15
	add_child(sun)

	# Warm interior OmniLights inside Green & Yellow Houses (1F & 2F)
	for hx in [-29.5, 29.5]:
		for hy in [3.9, 8.3]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(hx, hy, 0.0)
			lamp.light_color = Color(1.0, 0.91, 0.74)
			lamp.light_energy = 1.18
			lamp.omni_range = 18.0
			lamp.shadow_enabled = false
			add_child(lamp)


func _load_nuketown_map() -> void:
	if ResourceLoader.exists("res://assets/models/maps/nuketown.glb"):
		var res := load("res://assets/models/maps/nuketown.glb") as PackedScene
		if res != null:
			var map_node := res.instantiate()
			map_node.name = "NuketownMap"
			add_child(map_node)
			_ensure_physics_layers(map_node)


func _ensure_physics_layers(node: Node) -> void:
	if node is StaticBody3D:
		node.collision_layer = 1
		node.collision_mask = 0
	for c in node.get_children():
		_ensure_physics_layers(c)


func _setup_ui() -> void:
	if NetworkManager.is_dedicated_server:
		return
	var ui_layer := CanvasLayer.new()
	add_child(ui_layer)

	hud = Control.new()
	hud.set_script(load("res://scripts/ui/hud_ui.gd"))
	ui_layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	scoreboard = Control.new()
	scoreboard.set_script(load("res://scripts/ui/scoreboard_ui.gd"))
	scoreboard.visible = false
	ui_layer.add_child(scoreboard)
	scoreboard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	char_select_menu = Control.new()
	char_select_menu.set_script(load("res://scripts/ui/char_select_overlay_ui.gd"))
	char_select_menu.visible = false
	ui_layer.add_child(char_select_menu)
	char_select_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	pause_menu = Control.new()
	pause_menu.set_script(load("res://scripts/ui/pause_settings_ui.gd"))
	pause_menu.visible = false
	ui_layer.add_child(pause_menu)
	pause_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Centered Match Result Screen
	match_over_root = Control.new()
	match_over_root.visible = false
	ui_layer.add_child(match_over_root)
	match_over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.07, 0.80)
	match_over_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	match_over_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 500)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.97)
	sb.border_color = Color(0.98, 0.78, 0.20)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	card.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)

	_match_winner_lbl = Label.new()
	_match_winner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_winner_lbl.add_theme_font_size_override("font_size", 34)
	_match_winner_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	vb.add_child(_match_winner_lbl)

	_match_sub_lbl = Label.new()
	_match_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_sub_lbl.add_theme_font_size_override("font_size", 18)
	_match_sub_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	vb.add_child(_match_sub_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_match_rows_box = VBoxContainer.new()
	_match_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_rows_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_match_rows_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)

	_replay_btn = Button.new()
	_replay_btn.custom_minimum_size = Vector2(240, 46)
	_replay_btn.pressed.connect(_on_replay_or_lobby_pressed)
	btn_row.add_child(_replay_btn)

	_menu_btn = Button.new()
	_menu_btn.text = "TORNA AL MENU PRINCIPALE"
	_menu_btn.custom_minimum_size = Vector2(250, 46)
	_menu_btn.pressed.connect(_on_quit_to_menu_pressed)
	btn_row.add_child(_menu_btn)


func _spawn_all_players() -> void:
	var sorted_ids: Array = NetworkManager.players.keys()
	sorted_ids.sort()

	var idx0 := 0
	var idx1 := 0
	for raw_pid in sorted_ids:
		var pid := int(raw_pid)
		var pinfo: Dictionary = NetworkManager.players[raw_pid]
		var sp: Dictionary
		if int(pinfo["team"]) == 0:
			sp = TEAM0_SPAWNS[idx0 % TEAM0_SPAWNS.size()]
			idx0 += 1
		else:
			sp = TEAM1_SPAWNS[idx1 % TEAM1_SPAWNS.size()]
			idx1 += 1
		_create_player_node(pid, pinfo, sp["pos"], float(sp["yaw"]))


func spawn_single_player_runtime(pid: int) -> void:
	if player_nodes.has(pid) or not NetworkManager.players.has(pid):
		return
	var pinfo: Dictionary = NetworkManager.players[pid]
	var sp: Dictionary = TEAM0_SPAWNS[0] if int(pinfo["team"]) == 0 else TEAM1_SPAWNS[0]
	_create_player_node(pid, pinfo, sp["pos"], float(sp["yaw"]))


func _create_player_node(pid: int, pinfo: Dictionary, spawn_pos: Vector3, spawn_yaw: float) -> void:
	var p_script := load("res://scripts/player/player_controller.gd")
	var p := CharacterBody3D.new()
	p.set_script(p_script)
	p.name = node_name_for_pid(pid)
	p.initialize_player(
		pid,
		str(pinfo["name"]),
		str(pinfo["character_id"]),
		int(pinfo["team"]),
		bool(pinfo["is_bot"])
	)
	add_child(p)
	player_nodes[pid] = p
	p.global_position = spawn_pos
	p.yaw = spawn_yaw
	p._net_target_pos = spawn_pos
	p._net_target_yaw = spawn_yaw

	if p.is_local_human:
		local_player = p
		if hud != null:
			hud.bind_player(p)


func get_player_by_id(pid: int) -> Node:
	return player_nodes.get(pid, null)


func despawn_player_by_id(pid: int) -> void:
	if player_nodes.has(pid):
		var node: Node = player_nodes[pid]
		player_nodes.erase(pid)
		if is_instance_valid(node):
			node.queue_free()


func build_world_snapshot() -> Dictionary:
	var pstates: Dictionary = {}
	for pid in player_nodes:
		var p: CharacterBody3D = player_nodes[pid]
		if is_instance_valid(p):
			pstates[int(pid)] = {
				"pos": p.global_position,
				"yaw": p.yaw,
				"pitch": p.pitch,
				"hp": p.hp,
				"alive": p.is_alive,
				"slot": p.current_slot,
				"char_id": p.char_id,
			}
	return {
		"time_left": NetworkManager.match_time_remaining,
		"team_scores": [int(NetworkManager.team_scores[0]), int(NetworkManager.team_scores[1])],
		"pstates": pstates,
	}


func apply_world_snapshot(snap: Dictionary) -> void:
	if snap.has("time_left"):
		NetworkManager.match_time_remaining = float(snap["time_left"])
	if snap.has("team_scores"):
		var ts: Array = snap["team_scores"]
		NetworkManager.team_scores = [int(ts[0]), int(ts[1])]
	var pstates: Dictionary = snap.get("pstates", {})
	for raw_pid in pstates:
		var pid := int(raw_pid)
		if player_nodes.has(pid):
			var p: CharacterBody3D = player_nodes[pid]
			if is_instance_valid(p) and not p.is_local_human:
				var st: Dictionary = pstates[raw_pid]
				if st.has("char_id") and p.char_id != str(st["char_id"]):
					p.apply_character_switch_local(str(st["char_id"]), st["pos"], float(st["yaw"]))
				p.global_position = st["pos"]
				p._net_target_pos = st["pos"]
				p.yaw = float(st["yaw"])
				p._net_target_yaw = float(st["yaw"])
				p.pitch = float(st["pitch"])
				p._net_target_pitch = float(st["pitch"])
				p.hp = float(st["hp"])
				var alive_now := bool(st["alive"])
				if not alive_now and p.is_alive:
					p.net_s2c_died()
				p._apply_weapon_slot(int(st["slot"]))


func _process(delta: float) -> void:
	if NetworkManager.match_active:
		NetworkManager.match_time_remaining = maxf(0.0, NetworkManager.match_time_remaining - delta)
		if NetworkManager.is_server_authority() and NetworkManager.match_time_remaining <= 0.0:
			NetworkManager.end_match_by_timeout()

	if not NetworkManager.is_dedicated_server:
		var match_over_open := (match_over_root != null and match_over_root.visible)
		if Input.is_action_just_pressed("change_character") and not match_over_open and char_select_menu != null:
			if pause_menu != null and pause_menu.visible:
				pause_menu.visible = false
			char_select_menu.visible = not char_select_menu.visible
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if char_select_menu.visible else Input.MOUSE_MODE_CAPTURED)

		if Input.is_action_just_pressed("pause") and not match_over_open:
			if char_select_menu != null and char_select_menu.visible:
				char_select_menu.visible = false
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif pause_menu != null:
				pause_menu.visible = not pause_menu.visible
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if pause_menu.visible else Input.MOUSE_MODE_CAPTURED)

		if scoreboard != null:
			var any_modal := match_over_open or (pause_menu != null and pause_menu.visible) or (char_select_menu != null and char_select_menu.visible)
			scoreboard.visible = Input.is_action_pressed("scoreboard") and not any_modal


func open_character_selector() -> void:
	if pause_menu != null:
		pause_menu.visible = false
	if char_select_menu != null:
		char_select_menu.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func is_ui_blocking_gameplay() -> bool:
	if pause_menu != null and pause_menu.visible:
		return true
	if char_select_menu != null and char_select_menu.visible:
		return true
	if match_over_root != null and match_over_root.visible:
		return true
	return false


func get_all_players() -> Array:
	return player_nodes.values()


func is_local_player_enemy_of(other_id: int, other_team: int) -> bool:
	if local_player == null or other_id == local_player.player_id:
		return false
	if str(NetworkManager.lobby_config.get("mode", "TCT")) == "FFA":
		return true
	return other_team != local_player.team


func _pick_best_spawn_dict(p: CharacterBody3D) -> Dictionary:
	var candidates: Array = []
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "FFA":
		candidates = TEAM0_SPAWNS + TEAM1_SPAWNS + FFA_EXTRA_SPAWNS
	elif p.team == 0:
		candidates = TEAM0_SPAWNS
	else:
		candidates = TEAM1_SPAWNS

	var best_sp: Dictionary = candidates[0]
	var best_min_dist := -1.0
	for sp in candidates:
		var spos: Vector3 = sp["pos"]
		var min_d := 999.0
		for other in player_nodes.values():
			if other == p or not is_instance_valid(other) or not other.is_alive:
				continue
			if mode == "TCT" and other.team == p.team:
				continue
			min_d = minf(min_d, spos.distance_to(other.global_position))
		if min_d > best_min_dist:
			best_min_dist = min_d
			best_sp = sp
	return best_sp


func respawn_player(p: CharacterBody3D) -> void:
	var best_sp := _pick_best_spawn_dict(p)
	p.server_respawn_at(best_sp["pos"], float(best_sp["yaw"]))


func server_switch_player_character(pid: int, new_char_id: String) -> Dictionary:
	if not player_nodes.has(pid) or not GameConfig.CHARACTERS.has(new_char_id):
		return {}
	var p: CharacterBody3D = player_nodes[pid]
	if not is_instance_valid(p):
		return {}
	var best_sp := _pick_best_spawn_dict(p)
	p.apply_character_switch_local(new_char_id, best_sp["pos"], float(best_sp["yaw"]))
	return best_sp


func apply_burn_to_player(target_id: int, duration: float, dps: float, attacker_id: int, attacker_team: int) -> void:
	if target_id == attacker_id or not player_nodes.has(target_id):
		return
	var target: CharacterBody3D = player_nodes[target_id]
	if not is_instance_valid(target) or not target.is_alive:
		return
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "TCT" and target.team == attacker_team:
		return
	target.server_apply_burn(duration, dps, attacker_id, attacker_team)


func damage_player_by_id_detailed(target_id: int, dmg: float, attacker_id: int, attacker_team: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false, notify_projectile_hit: bool = false) -> Dictionary:
	if not player_nodes.has(target_id):
		return {"valid_hit": false, "actual_damage": 0.0, "killed": false}
	var target: CharacterBody3D = player_nodes[target_id]
	if not is_instance_valid(target) or not target.is_alive:
		return {"valid_hit": false, "actual_damage": 0.0, "killed": false}

	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if target_id == attacker_id:
		if not is_explosion:
			return {"valid_hit": false, "actual_damage": 0.0, "killed": false}
		dmg *= 0.35
	elif mode == "TCT" and target.team == attacker_team:
		return {"valid_hit": false, "actual_damage": 0.0, "killed": false}

	var res: Dictionary = target.server_take_damage_detailed(dmg, attacker_id, weapon_name, is_headshot, is_explosion)

	if bool(res.get("valid_hit", false)) and attacker_id != target_id and player_nodes.has(attacker_id):
		var atk: CharacterBody3D = player_nodes[attacker_id]
		if is_instance_valid(atk):
			if atk.ability_active_timer <= 0.0:
				var bonus := float(res["actual_damage"]) * 0.10 + (8.0 if bool(res["killed"]) else 0.0)
				atk.server_add_ability_charge(bonus)
			if notify_projectile_hit and not atk.is_bot:
				var hit_p: Vector3 = target.global_position + Vector3(0, 1.35, 0)
				var d_int := maxi(1, int(roundf(float(res["actual_damage"]))))
				atk.server_notify_shooter_hit(d_int, hit_p, is_headshot, bool(res["killed"]))

	return res


func damage_player_by_id(target_id: int, dmg: float, attacker_id: int, attacker_team: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false) -> bool:
	var res := damage_player_by_id_detailed(target_id, dmg, attacker_id, attacker_team, weapon_name, is_headshot, is_explosion, true)
	return bool(res.get("killed", false))


func apply_explosion_damage(pos: Vector3, radius: float, max_dmg: float, owner_id: int, owner_team: int, weapon_name: String) -> void:
	var space := get_world_3d().direct_space_state
	for p in player_nodes.values():
		if not is_instance_valid(p) or not p.is_alive:
			continue
		var center: Vector3 = p.global_position + Vector3(0, 0.9, 0)
		var dist: float = pos.distance_to(center)
		if dist > radius:
			continue
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.15, 0), center)
		q.collision_mask = 1
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and pos.distance_to(hit["position"]) < dist - 0.5:
			continue
		var falloff := clampf(1.0 - (dist / radius) * 0.72, 0.28, 1.0)
		damage_player_by_id_detailed(p.player_id, max_dmg * falloff, owner_id, owner_team, weapon_name, false, true, true)


func trigger_ability_server_effect(caster: CharacterBody3D, aid: String) -> void:
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	match aid:
		"vision_pulse":
			# Strictly personal to the BASO caster! DO NOT broadcast wallhack globally to other players/bots!
			pass

		"pelata":
			var space := get_world_3d().direct_space_state
			var caster_head_node: Node3D = caster.get("head_pivot")
			var caster_head: Vector3 = caster_head_node.global_position + Vector3(0, 0.1, 0)
			for p in player_nodes.values():
				if not is_instance_valid(p) or not p.is_alive or p == caster:
					continue
				if mode == "TCT" and p.team == caster.team:
					continue
				var victim_head_node: Node3D = p.get("head_pivot")
				var victim_eye: Vector3 = victim_head_node.global_position
				var dist: float = caster_head.distance_to(victim_eye)
				if dist > 42.0:
					continue
				var q := PhysicsRayQueryParameters3D.create(caster_head, victim_eye)
				q.collision_mask = 1
				q.collide_with_areas = false
				q.collide_with_bodies = true
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					continue
				var look_dir: Vector3 = -victim_head_node.global_transform.basis.z
				var to_caster: Vector3 = (caster_head - victim_eye).normalized()
				if dist < 7.5 or look_dir.dot(to_caster) > 0.22:
					p.server_apply_targeted_status("flash", 3.0)

		"psychosis_cloud":
			var forward := -caster.global_transform.basis.z
			var right := caster.global_transform.basis.x
			var dir1 := (forward + right * 0.55).normalized()
			var dir2 := (forward - right * 0.55).normalized()
			_spawn_twins_decoys_local(caster.global_position, caster.player_id, caster.team, dir1, dir2)
			if not NetworkManager.is_offline:
				NetworkManager.broadcast_s2c_world_event("net_s2c_spawn_twins_decoys", [caster.global_position, caster.player_id, caster.team, dir1, dir2])

			for p in player_nodes.values():
				if not is_instance_valid(p) or not p.is_alive or p == caster:
					continue
				if mode == "TCT" and p.team == caster.team:
					continue
				if caster.global_position.distance_to(p.global_position) <= 10.5:
					p.server_apply_targeted_status("rainbow_slow", 3.5)


func net_s2c_spawn_twins_decoys(origin: Vector3, owner_id: int, owner_team: int, dir1: Vector3, dir2: Vector3) -> void:
	_spawn_twins_decoys_local(origin, owner_id, owner_team, dir1, dir2)


func _spawn_twins_decoys_local(origin: Vector3, owner_id: int, owner_team: int, dir1: Vector3, dir2: Vector3) -> void:
	for d in [dir1, dir2]:
		var clone := CharacterBody3D.new()
		clone.set_script(load("res://scripts/projectiles/decoy_clone.gd"))
		clone.owner_id = owner_id
		clone.owner_team = owner_team
		clone.move_dir = d
		add_child(clone)
		clone.global_position = origin + d * 0.9


func get_tactical_waypoints() -> Array[Vector3]:
	return [
		Vector3(-46.0, 0.40, 0.0),    # Green backyard
		Vector3(-39.2, 0.40, 9.75),   # Green solid stairs bottom
		Vector3(-29.2, 4.90, 9.75),   # Green 2F stair landing
		Vector3(-23.0, 4.90, 0.0),    # Green 2F sniper window / balcony
		Vector3(-22.5, 0.40, -3.0),   # Green 1F front door
		Vector3(-31.0, 0.40, -17.2),  # Green brick garage
		Vector3(-12.0, 0.40, -14.0),  # West sidewalk north
		Vector3(-4.2, 0.85, -4.5),    # School Bus interior
		Vector3(0.0, 0.40, 14.0),     # South center street
		Vector3(0.5, 0.40, -16.0),    # North center street
		Vector3(4.8, 0.95, 4.5),      # White Moving Truck interior
		Vector3(12.0, 0.40, 10.0),    # East sidewalk south
		Vector3(22.5, 0.40, -3.0),    # Yellow 1F front door
		Vector3(39.2, 0.40, 9.75),    # Yellow solid stairs bottom
		Vector3(29.2, 4.90, 9.75),    # Yellow 2F stair landing
		Vector3(23.0, 4.90, 0.0),     # Yellow 2F sniper window / balcony
		Vector3(46.0, 0.40, 0.0),     # Yellow backyard
		Vector3(31.0, 0.40, -17.2),   # Yellow brick garage
	]


func _on_killfeed_event(k_id: int, k_char: String, k_name: String, k_team: int, v_name: String, v_team: int, w_name: String, is_hs: bool) -> void:
	if hud != null and hud.has_method("push_killfeed"):
		hud.push_killfeed(k_name, k_team, v_name, v_team, w_name, is_hs)
	if not k_char.is_empty():
		var is_local_killer: bool = (local_player != null and int(local_player.get("player_id")) == k_id)
		var kpos := Vector3.ZERO
		if player_nodes.has(k_id) and is_instance_valid(player_nodes[k_id]):
			kpos = (player_nodes[k_id] as Node3D).global_position
		AudioManager.play_kill_voice_line(k_char, is_local_killer, kpos)


func _on_match_ended(info: Dictionary) -> void:
	if match_over_root == null:
		return
	if pause_menu != null:
		pause_menu.visible = false
	if char_select_menu != null:
		char_select_menu.visible = false
	if scoreboard != null:
		scoreboard.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_match_winner_lbl.text = str(info.get("winner_text", "PARTITA TERMINATA"))
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "TCT":
		_match_sub_lbl.text = "PUNTEGGIO FINALE: SQUADRA BLU %d  —  %d SQUADRA ROSSA" % [int(NetworkManager.team_scores[0]), int(NetworkManager.team_scores[1])]
	else:
		_match_sub_lbl.text = "RISULTATO FINALE — DEATHMATCH TUTTI CONTRO TUTTI"

	for c in _match_rows_box.get_children():
		c.queue_free()
	var rows: Array = NetworkManager.players.values()
	rows.sort_custom(func(a, b):
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)
	_add_result_row("GIOCATORE", "AGENTE", "SQUADRA", "KILL", "MORTI", "PUNTI", Color(0.75, 0.80, 0.88))
	for p in rows:
		var t_str := "FFA" if mode == "FFA" else ("BLU" if int(p["team"]) == 0 else "ROSSO")
		var col := Color(0.96, 0.86, 0.42) if mode == "FFA" else (Color(0.45, 0.82, 1.0) if int(p["team"]) == 0 else Color(1.0, 0.45, 0.42))
		var cname := str(GameConfig.get_character(str(p["character_id"]))["name"])
		_add_result_row(str(p["name"]), cname, t_str, str(p["kills"]), str(p["deaths"]), str(p["score"]), col)

	if NetworkManager.is_offline:
		_replay_btn.text = "RIGIOCA PARTITA"
		_replay_btn.visible = true
	else:
		_replay_btn.text = "TORNA ALLA LOBBY"
		_replay_btn.visible = NetworkManager.is_server_authority()
	match_over_root.visible = true


func _add_result_row(c1: String, c2: String, c3: String, c4: String, c5: String, c6: String, col: Color) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var widths := [190, 175, 90, 65, 65, 85]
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
	_match_rows_box.add_child(hb)


func _on_replay_or_lobby_pressed() -> void:
	if NetworkManager.is_offline:
		NetworkManager.start_offline_match(NetworkManager.lobby_config.duplicate(true))
	else:
		NetworkManager.return_to_lobby_from_match()


func _on_quit_to_menu_pressed() -> void:
	NetworkManager.disconnect_all()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	NetworkManager.change_scene_safe("res://scenes/main_menu.tscn")
