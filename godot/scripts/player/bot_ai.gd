extends Node

var owner_player: CharacterBody3D = null
var _waypoints: Array[Vector3] = []
var _current_wp_idx: int = 0
var _repath_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.8
var _burst_pause: float = 0.0
var _jump_cooldown: float = 1.5
var _target_player: CharacterBody3D = null


func setup(p: CharacterBody3D) -> void:
	owner_player = p
	var world := get_tree().current_scene
	if world != null and world.has_method("get_tactical_waypoints"):
		_waypoints = world.get_tactical_waypoints()
	if _waypoints.is_empty():
		_waypoints = [
			Vector3(-2.0, 0.4, -10.0), Vector3(2.0, 0.4, 10.0),
			Vector3(-18.0, 0.4, 0.0), Vector3(18.0, 0.4, 0.0),
			Vector3(-17.5, 4.0, 0.0), Vector3(17.5, 4.0, 0.0),
		]
	_current_wp_idx = randi() % _waypoints.size()


func _physics_process(delta: float) -> void:
	if owner_player == null or not owner_player.is_alive or not NetworkManager.match_active:
		return
	if not (multiplayer.is_server() or NetworkManager.is_offline):
		return

	var diff := clampi(int(NetworkManager.lobby_config.get("bot_difficulty", 1)), 0, 2)
	var reaction_lerp: float = [4.5, 8.5, 13.5][diff]
	var aim_jitter: float = [0.065, 0.032, 0.012][diff]
	var fire_pause_max: float = [0.45, 0.22, 0.08][diff]

	_repath_timer -= delta
	_strafe_timer -= delta
	_jump_cooldown -= delta
	_burst_pause = maxf(0.0, _burst_pause - delta)

	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(0.7, 1.8)
		_strafe_dir = -1.0 if randf() < 0.5 else 1.0

	if _repath_timer <= 0.0 or _target_player == null or not is_instance_valid(_target_player) or not _target_player.is_alive:
		_repath_timer = randf_range(0.35, 0.65)
		_target_player = _find_nearest_enemy()

	var move_input := Vector2.ZERO
	var want_jump := false
	var hold_jump := false
	var want_slide := false

	var has_los := false
	var target_dist := 999.0
	if _target_player != null:
		target_dist = owner_player.global_position.distance_to(_target_player.global_position)
		has_los = _check_los(_target_player)

	# Switch weapon tactically based on distance / ammo
	if owner_player.char_id == "nima_al_quarismi" and owner_player.carpet_active and owner_player.scimitar_recall_timer <= 0.0 and has_los and target_dist < 24.0:
		owner_player.try_activate_ability() # throws scimitar!
	elif has_los and target_dist < 2.3 and not owner_player.annihilator_active:
		if owner_player.current_slot != 2:
			owner_player._apply_weapon_slot(2)
	elif owner_player.mags[0] <= 0 and not owner_player.is_reloading and owner_player.mags[1] > 0 and has_los:
		if owner_player.current_slot != 1:
			owner_player._apply_weapon_slot(1)
	elif owner_player.current_slot != 0 and owner_player.mags[0] > 0:
		owner_player._apply_weapon_slot(0)

	# Use BO3 Special Ability when ready!
	if owner_player.ability_charge >= 100.0 and owner_player.ability_active_timer <= 0.0:
		if has_los or owner_player.char_id == "baso":
			owner_player.try_activate_ability()

	if has_los and _target_player != null:
		# Aim toward enemy head/torso (accounts for LVI upside-down!)
		var aim_target: Vector3 = _target_player.global_position + Vector3(0, 0.25 if _target_player.is_upside_down else 1.32, 0)
		var head_node: Node3D = owner_player.get("head_pivot")
		var eye: Vector3 = head_node.global_position
		var to_enemy: Vector3 = (aim_target - eye).normalized()
		var desired_yaw := atan2(-to_enemy.x, -to_enemy.z)
		var desired_pitch := asin(clampf(to_enemy.y, -0.95, 0.95))

		owner_player.yaw = lerp_angle(owner_player.yaw, desired_yaw + randfn(0.0, aim_jitter), minf(1.0, delta * reaction_lerp))
		owner_player.pitch = lerpf(owner_player.pitch, desired_pitch + randfn(0.0, aim_jitter * 0.7), minf(1.0, delta * reaction_lerp))

		# Combat movement: strafe & occasional slide-jump
		if target_dist > 14.0:
			move_input = Vector2(_strafe_dir * 0.6, -1.0)
		elif target_dist < 5.0 and owner_player.char_id != "don_micio":
			move_input = Vector2(_strafe_dir, 0.6)
		else:
			move_input = Vector2(_strafe_dir, 0.0)

		if diff >= 1 and _jump_cooldown <= 0.0:
			_jump_cooldown = randf_range(1.4, 3.0)
			want_jump = true
			if randf() < 0.45:
				want_slide = true

		# Shoot!
		var angle_diff := absf(angle_difference(owner_player.yaw, desired_yaw))
		if angle_diff < 0.24 and _burst_pause <= 0.0 and owner_player.flash_timer <= 0.2:
			owner_player.try_fire()
			if not GameConfig.get_weapon(owner_player.get_active_weapon_id()).get("auto", false):
				_burst_pause = fire_pause_max
	else:
		# Navigate tactical waypoints around Nuketown
		var wp := _waypoints[_current_wp_idx]
		var to_wp := wp - owner_player.global_position
		var flat := Vector2(to_wp.x, to_wp.z)
		if flat.length() < 2.2:
			_current_wp_idx = randi() % _waypoints.size()
		else:
			var desired_yaw := atan2(-flat.x, -flat.y)
			owner_player.yaw = lerp_angle(owner_player.yaw, desired_yaw, minf(1.0, delta * 7.5))
			owner_player.pitch = lerpf(owner_player.pitch, 0.0, minf(1.0, delta * 6.0))
			move_input = Vector2(0.0, -1.0)

			# Unstuck jump if colliding with low cover or climbing steps
			if owner_player.is_on_wall() and _jump_cooldown <= 0.0:
				want_jump = true
				_jump_cooldown = 0.7
				if owner_player.get_slide_collision_count() > 0:
					_current_wp_idx = randi() % _waypoints.size()

		if diff >= 1 and _jump_cooldown <= 0.0 and randf() < 0.015:
			want_slide = true
			want_jump = true
			_jump_cooldown = 1.8

	if owner_player.carpet_active:
		hold_jump = randf() < 0.65

	owner_player.apply_krunker_movement(delta, move_input, want_jump, hold_jump, want_slide)


func _find_nearest_enemy() -> CharacterBody3D:
	var world := get_tree().current_scene
	if world == null or not world.has_method("get_all_players"):
		return null
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	var best: CharacterBody3D = null
	var best_d := 9999.0
	for p in world.get_all_players():
		if p == owner_player or not is_instance_valid(p) or not p.is_alive:
			continue
		if mode == "TCT" and p.team == owner_player.team:
			continue
		var d := owner_player.global_position.distance_to(p.global_position)
		if _check_los(p):
			d *= 0.55 # Strongly prioritize visible enemies!
		if d < best_d:
			best_d = d
			best = p
	return best


func _check_los(target: CharacterBody3D) -> bool:
	var space := owner_player.get_world_3d().direct_space_state
	var head_node: Node3D = owner_player.get("head_pivot")
	var from_p: Vector3 = head_node.global_position
	var to_p := target.global_position + Vector3(0, 1.2, 0)
	var query := PhysicsRayQueryParameters3D.create(from_p, to_p)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [owner_player.get_rid(), target.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()
