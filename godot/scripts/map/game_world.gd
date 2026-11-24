extends Node3D

var player_nodes: Dictionary = {} # player_id -> CharacterBody3D
var local_player: CharacterBody3D = null
var hud: Control = null
var scoreboard: Control = null
var pause_menu: Control = null
var match_over_panel: Control = null
var _match_over_label: Label = null
var _return_btn: Button = null

# Godot coords (remember Blender Y -> Godot -Z)
const TEAM0_SPAWNS := [
	{"pos": Vector3(-30.0, 0.35, -5.0), "yaw": -PI * 0.5},
	{"pos": Vector3(-30.0, 0.35, 3.0), "yaw": -PI * 0.5},
	{"pos": Vector3(-31.0, 0.35, 10.0), "yaw": -PI * 0.45},
	{"pos": Vector3(-28.0, 0.35, -13.0), "yaw": -PI * 0.55},
	{"pos": Vector3(-20.0, 0.35, -16.5), "yaw": -PI * 0.25},
	{"pos": Vector3(-28.0, 0.35, 14.5), "yaw": -PI * 0.65},
]

const TEAM1_SPAWNS := [
	{"pos": Vector3(30.0, 0.35, 5.0), "yaw": PI * 0.5},
	{"pos": Vector3(30.0, 0.35, -3.0), "yaw": PI * 0.5},
	{"pos": Vector3(31.0, 0.35, -10.0), "yaw": PI * 0.55},
	{"pos": Vector3(28.0, 0.35, 13.0), "yaw": PI * 0.45},
	{"pos": Vector3(20.0, 0.35, 16.5), "yaw": PI * 0.75},
	{"pos": Vector3(28.0, 0.35, -14.5), "yaw": PI * 0.35},
]

const FFA_EXTRA_SPAWNS := [
	{"pos": Vector3(0.0, 0.35, -21.0), "yaw": PI},
	{"pos": Vector3(0.0, 0.35, 21.0), "yaw": 0.0},
	{"pos": Vector3(-9.5, 0.35, -18.0), "yaw": PI * 0.85},
	{"pos": Vector3(9.5, 0.35, 18.0), "yaw": -PI * 0.15},
]


func _ready() -> void:
	_setup_environment()
	_load_nuketown_map()
	_setup_ui()
	_spawn_all_players()

	NetworkManager.match_ended.connect(_on_match_ended)
	NetworkManager.killfeed_event.connect(_on_killfeed_event)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.55, 0.74, 0.88)
	sky_mat.sky_horizon_color = Color(0.88, 0.81, 0.70)
	sky_mat.ground_bottom_color = Color(0.62, 0.49, 0.34)
	sky_mat.ground_horizon_color = Color(0.84, 0.74, 0.59)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.77, 0.66)
	env.fog_density = 0.0045
	env.tonemap_mode = Environment.TONE_MAPPER_ACES

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)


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
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(hud)

	scoreboard = Control.new()
	scoreboard.set_script(load("res://scripts/ui/scoreboard_ui.gd"))
	scoreboard.set_anchors_preset(Control.PRESET_FULL_RECT)
	scoreboard.visible = false
	ui_layer.add_child(scoreboard)

	pause_menu = Control.new()
	pause_menu.set_script(load("res://scripts/ui/pause_settings_ui.gd"))
	pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_menu.visible = false
	ui_layer.add_child(pause_menu)

	# Match Over Banner
	match_over_panel = PanelContainer.new()
	match_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	match_over_panel.custom_minimum_size = Vector2(560, 220)
	match_over_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	sb.border_color = Color(0.95, 0.72, 0.18)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	match_over_panel.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	match_over_panel.add_child(vb)

	_match_over_label = Label.new()
	_match_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_over_label.add_theme_font_size_override("font_size", 30)
	_match_over_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25))
	vb.add_child(_match_over_label)

	_return_btn = Button.new()
	_return_btn.text = "TORNA ALLA LOBBY" if not NetworkManager.is_offline else "TORNA AL MENU"
	_return_btn.custom_minimum_size = Vector2(240, 48)
	_return_btn.pressed.connect(_on_return_btn_pressed)
	vb.add_child(_return_btn)
	ui_layer.add_child(match_over_panel)


func _spawn_all_players() -> void:
	var p_script := load("res://scripts/player/player_controller.gd")
	var sorted_ids: Array = NetworkManager.players.keys()
	sorted_ids.sort()

	var idx0 := 0
	var idx1 := 0
	for pid in sorted_ids:
		var pinfo: Dictionary = NetworkManager.players[pid]
		var p := CharacterBody3D.new()
		p.set_script(p_script)
		p.name = "Player_%d" % int(pid)
		p.initialize_player(
			int(pid),
			str(pinfo["name"]),
			str(pinfo["character_id"]),
			int(pinfo["team"]),
			bool(pinfo["is_bot"])
		)
		add_child(p)
		player_nodes[int(pid)] = p

		var sp: Dictionary
		if int(pinfo["team"]) == 0:
			sp = TEAM0_SPAWNS[idx0 % TEAM0_SPAWNS.size()]
			idx0 += 1
		else:
			sp = TEAM1_SPAWNS[idx1 % TEAM1_SPAWNS.size()]
			idx1 += 1
		p.global_position = sp["pos"]
		p.yaw = sp["yaw"]
		p._net_target_pos = sp["pos"]
		p._net_target_yaw = sp["yaw"]

		if p.is_local_human:
			local_player = p
			if hud != null:
				hud.bind_player(p)


func _process(delta: float) -> void:
	if NetworkManager.match_active and (multiplayer.is_server() or NetworkManager.is_offline):
		NetworkManager.match_time_remaining = maxf(0.0, NetworkManager.match_time_remaining - delta)
		if NetworkManager.match_time_remaining <= 0.0:
			NetworkManager.end_match_by_timeout()

	if Input.is_action_just_pressed("pause") and not NetworkManager.is_dedicated_server:
		if match_over_panel != null and not match_over_panel.visible:
			pause_menu.visible = not pause_menu.visible
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if pause_menu.visible else Input.MOUSE_MODE_CAPTURED)

	if scoreboard != null and not NetworkManager.is_dedicated_server:
		scoreboard.visible = Input.is_action_pressed("scoreboard") or (match_over_panel != null and match_over_panel.visible)


func get_all_players() -> Array:
	return player_nodes.values()


func is_local_player_enemy_of(other_id: int, other_team: int) -> bool:
	if local_player == null:
		return false
	if other_id == local_player.player_id:
		return false
	if str(NetworkManager.lobby_config.get("mode", "TCT")) == "FFA":
		return true
	return other_team != local_player.team


func respawn_player(p: CharacterBody3D) -> void:
	var candidates: Array = []
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "FFA":
		candidates = TEAM0_SPAWNS + TEAM1_SPAWNS + FFA_EXTRA_SPAWNS
	elif p.team == 0:
		candidates = TEAM0_SPAWNS
	else:
		candidates = TEAM1_SPAWNS

	# Pick spawn furthest from alive enemies!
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

	if NetworkManager.is_offline:
		p._rpc_on_respawn(best_sp["pos"], best_sp["yaw"])
	else:
		p._rpc_on_respawn.rpc(best_sp["pos"], best_sp["yaw"])


func damage_player_by_id(target_id: int, dmg: float, attacker_id: int, attacker_team: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false) -> bool:
	if not player_nodes.has(target_id):
		return false
	var target: CharacterBody3D = player_nodes[target_id]
	if not is_instance_valid(target) or not target.is_alive:
		return false

	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	if target_id == attacker_id:
		if not is_explosion:
			return false
		dmg *= 0.35
	elif mode == "TCT" and target.team == attacker_team:
		return false

	var killed: bool = target.server_take_damage(dmg, attacker_id, weapon_name, is_headshot, is_explosion)

	# Grant BO3 ability charge to attacker
	if attacker_id != target_id and player_nodes.has(attacker_id):
		var atk: CharacterBody3D = player_nodes[attacker_id]
		if is_instance_valid(atk) and atk.ability_active_timer <= 0.0:
			atk.ability_charge = minf(100.0, atk.ability_charge + dmg * 0.24 + (18.0 if killed else 0.0))

	return killed


func apply_explosion_damage(pos: Vector3, radius: float, max_dmg: float, owner_id: int, owner_team: int, weapon_name: String) -> void:
	var space := get_world_3d().direct_space_state
	for p in player_nodes.values():
		if not is_instance_valid(p) or not p.is_alive:
			continue
		var center: Vector3 = p.global_position + Vector3(0, 0.9, 0)
		var dist: float = pos.distance_to(center)
		if dist > radius:
			continue
		# Check world obstruction
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.15, 0), center)
		q.collision_mask = 1
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and pos.distance_to(hit["position"]) < dist - 0.5:
			continue
		var falloff := clampf(1.0 - (dist / radius) * 0.72, 0.28, 1.0)
		damage_player_by_id(p.player_id, max_dmg * falloff, owner_id, owner_team, weapon_name, false, true)


func trigger_ability_server_effect(caster: CharacterBody3D, aid: String) -> void:
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	match aid:
		"vision_pulse":
			for p in player_nodes.values():
				if not is_instance_valid(p) or not p.is_alive or p == caster:
					continue
				if mode == "TCT" and p.team == caster.team:
					continue
				if NetworkManager.is_offline:
					p._rpc_apply_status_effect("vision_reveal", 6.0)
				else:
					p._rpc_apply_status_effect.rpc("vision_reveal", 6.0)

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
				if dist > 28.0:
					continue
				# Check line of sight + facing angle
				var q := PhysicsRayQueryParameters3D.create(caster_head, victim_eye)
				q.collision_mask = 1
				q.collide_with_areas = false
				q.collide_with_bodies = true
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					continue
				var look_dir: Vector3 = -victim_head_node.global_transform.basis.z
				var to_caster: Vector3 = (caster_head - victim_eye).normalized()
				if dist < 5.5 or look_dir.dot(to_caster) > 0.25:
					if NetworkManager.is_offline:
						p._rpc_apply_status_effect("flash", 3.0)
					else:
						p._rpc_apply_status_effect.rpc_id(p.player_id if not p.is_bot else 1, "flash", 3.0)

		"psychosis_cloud":
			# Spawn 2 decoy clones on all clients!
			var forward := -caster.global_transform.basis.z
			var right := caster.global_transform.basis.x
			var dir1 := (forward + right * 0.55).normalized()
			var dir2 := (forward - right * 0.55).normalized()
			if NetworkManager.is_offline:
				_rpc_spawn_twins_decoys(caster.global_position, caster.player_id, caster.team, dir1, dir2)
			else:
				_rpc_spawn_twins_decoys.rpc(caster.global_position, caster.player_id, caster.team, dir1, dir2)

			# Apply rainbow slow cloud to nearby enemies
			for p in player_nodes.values():
				if not is_instance_valid(p) or not p.is_alive or p == caster:
					continue
				if mode == "TCT" and p.team == caster.team:
					continue
				if caster.global_position.distance_to(p.global_position) <= 8.0:
					if NetworkManager.is_offline:
						p._rpc_apply_status_effect("rainbow_slow", 3.5)
					else:
						p._rpc_apply_status_effect.rpc("rainbow_slow", 3.5)


@rpc("authority", "call_local", "reliable")
func _rpc_spawn_twins_decoys(origin: Vector3, owner_id: int, owner_team: int, dir1: Vector3, dir2: Vector3) -> void:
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
		Vector3(-26.0, 0.35, 0.0),   # Green backyard
		Vector3(-22.0, 0.35, 6.5),   # Green stairs bottom (Godot Z=+6.5 = Blender Y=-6.5)
		Vector3(-18.5, 3.85, 6.5),   # Green 2F stair landing
		Vector3(-15.5, 3.85, 0.0),   # Green 2F sniper window!
		Vector3(-15.5, 0.35, 0.0),   # Green 1F front door
		Vector3(-19.5, 0.35, -11.5), # Green garage
		Vector3(-6.0, 0.35, -8.5),   # West sidewalk north
		Vector3(-2.4, 0.75, -2.5),   # School Bus interior!
		Vector3(0.0, 0.35, 9.0),     # South street
		Vector3(0.5, 0.35, -12.0),   # North street
		Vector3(6.5, 0.35, 6.0),     # East sidewalk south
		Vector3(15.5, 0.35, 0.0),    # Yellow 1F front door
		Vector3(24.5, 0.35, 6.5),    # Yellow stairs bottom
		Vector3(18.5, 3.85, 6.5),    # Yellow 2F stair landing
		Vector3(15.5, 3.85, 0.0),    # Yellow 2F sniper window!
		Vector3(26.0, 0.35, 0.0),    # Yellow backyard
		Vector3(19.5, 0.35, -11.5),  # Yellow garage
	]


func _on_killfeed_event(k_name: String, k_team: int, v_name: String, v_team: int, w_name: String, is_hs: bool) -> void:
	if hud != null and hud.has_method("push_killfeed"):
		hud.push_killfeed(k_name, k_team, v_name, v_team, w_name, is_hs)


func _on_match_ended(info: Dictionary) -> void:
	if match_over_panel != null:
		_match_over_label.text = str(info.get("winner_text", "PARTITA TERMINATA"))
		_return_btn.visible = NetworkManager.is_offline or multiplayer.is_server()
		match_over_panel.visible = true


func _on_return_btn_pressed() -> void:
	NetworkManager.return_to_lobby_from_match()
