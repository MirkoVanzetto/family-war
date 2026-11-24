extends CharacterBody3D

signal local_hit_confirmed(is_headshot: bool, killed: bool)

const GRAVITY := 23.5
const JUMP_VEL := 8.5
const BASE_SPEED := 9.2
const EYE_HEIGHT_STAND := 1.56
const EYE_HEIGHT_SLIDE := 0.94

var player_id: int = 1
var display_name: String = "Player"
var char_id: String = "baso"
var team: int = 0
var is_bot: bool = false
var is_local_human: bool = false

var max_hp: float = 100.0
var hp: float = 100.0
var is_alive: bool = true
var respawn_timer: float = 0.0
var speed_mult: float = 1.0
var damage_mult: float = 1.0

# Movement & Krunker Slide-Hop
var yaw: float = 0.0
var pitch: float = 0.0
var slide_timer: float = 0.0
var slide_cooldown: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var _step_timer: float = 0.0
var _was_on_floor: bool = true

# Weapons (0=Primary, 1=Secondary, 2=Melee, 3=Special Override e.g. Annihilator)
var weapon_slots: Array[String] = ["", "", ""]
var current_slot: int = 0
var mags: Array[int] = [0, 0]
var fire_cooldown: float = 0.0
var is_reloading: bool = false
var reload_timer: float = 0.0
var burst_remaining: int = 0
var burst_timer: float = 0.0
var ads_alpha: float = 0.0
var ads_held: bool = false

# Health regen
var time_since_damage: float = 99.0

# BO3 Specialist Ability
var ability_charge: float = 0.0
var ability_ready_notified: bool = false
var ability_active_timer: float = 0.0
var scimitar_recall_timer: float = 0.0

# Status effects
var is_upside_down: bool = false
var carpet_active: bool = false
var cap_removed: bool = false
var annihilator_active: bool = false
var flash_timer: float = 0.0
var rainbow_slow_timer: float = 0.0
var vision_revealed_timer: float = 0.0

# Network sync
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_target_pitch: float = 0.0
var _net_anim_state: String = "Idle"
var _sync_accum: float = -0.35

# Child Nodes (constructed cleanly in code so player.tscn stays lightweight & reliable!)
var head_pivot: Node3D
var camera: Camera3D
var viewmodel: Node3D
var visuals: Node3D
var body_hitbox: Area3D
var head_hitbox: Area3D
var _body_col: CollisionShape3D
var _head_col: CollisionShape3D
var _bot_ai: Node = null


func initialize_player(p_id: int, p_name: String, p_char_id: String, p_team: int, p_is_bot: bool) -> void:
	player_id = p_id
	display_name = p_name
	char_id = p_char_id if GameConfig.CHARACTERS.has(p_char_id) else "baso"
	team = p_team
	is_bot = p_is_bot
	var my_peer := 1 if NetworkManager.is_offline else multiplayer.get_unique_id()
	is_local_human = (not is_bot) and (not NetworkManager.is_dedicated_server) and (player_id == my_peer)

	var c := GameConfig.get_character(char_id)
	max_hp = float(c["max_hp"])
	hp = max_hp
	speed_mult = float(c["speed_mult"])
	damage_mult = float(c["damage_mult"])
	weapon_slots = [str(c["primary"]), str(c["secondary"]), str(c["melee"])]
	_reset_mags()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(50.0)

	var cap_shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.76
	cap_shape.shape = cap
	cap_shape.position = Vector3(0, 0.88, 0)
	add_child(cap_shape)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, EYE_HEIGHT_STAND, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.fov = GameConfig.fov
	camera.near = 0.05
	camera.far = 350.0
	head_pivot.add_child(camera)

	var vm_script := load("res://scripts/player/weapon_viewmodel.gd")
	viewmodel = Node3D.new()
	viewmodel.set_script(vm_script)
	camera.add_child(viewmodel)

	var vis_script := load("res://scripts/player/character_visuals.gd")
	visuals = Node3D.new()
	visuals.set_script(vis_script)
	add_child(visuals)

	# Hitboxes (Layer 4 / mask 0 so rays with mask 4 hit them cleanly!)
	body_hitbox = Area3D.new()
	body_hitbox.collision_layer = 4
	body_hitbox.collision_mask = 0
	body_hitbox.set_meta("player_id", player_id)
	body_hitbox.set_meta("is_head", false)
	_body_col = CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(0.64, 1.24, 0.44)
	_body_col.shape = bshape
	_body_col.position = Vector3(0, 0.78, 0)
	body_hitbox.add_child(_body_col)
	add_child(body_hitbox)

	head_hitbox = Area3D.new()
	head_hitbox.collision_layer = 4
	head_hitbox.collision_mask = 0
	head_hitbox.set_meta("player_id", player_id)
	head_hitbox.set_meta("is_head", true)
	_head_col = CollisionShape3D.new()
	var hshape := BoxShape3D.new()
	hshape.size = Vector3(0.40, 0.40, 0.40)
	_head_col.shape = hshape
	_head_col.position = Vector3(0, 1.56, 0)
	head_hitbox.add_child(_head_col)
	add_child(head_hitbox)

	visuals.setup(char_id, display_name, team, is_local_human)
	_apply_weapon_slot(0)

	if is_local_human:
		camera.current = true
		viewmodel.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		camera.current = false
		viewmodel.visible = false

	if is_bot and (multiplayer.is_server() or NetworkManager.is_offline):
		var bot_script := load("res://scripts/player/bot_ai.gd")
		_bot_ai = Node.new()
		_bot_ai.set_script(bot_script)
		add_child(_bot_ai)
		_bot_ai.setup(self)

	_net_target_pos = global_position


func _reset_mags() -> void:
	var w0 := GameConfig.get_weapon(weapon_slots[0])
	var w1 := GameConfig.get_weapon(weapon_slots[1])
	mags = [int(w0.get("mag_size", 10)), int(w1.get("mag_size", 10))]


func get_active_weapon_id() -> String:
	if annihilator_active:
		return "annihilator_50"
	return weapon_slots[clampi(current_slot, 0, 2)]


func _apply_weapon_slot(slot_idx: int) -> void:
	current_slot = clampi(slot_idx, 0, 2)
	is_reloading = false
	reload_timer = 0.0
	burst_remaining = 0
	var wid := get_active_weapon_id()
	if viewmodel != null:
		viewmodel.set_weapon(wid)
	if visuals != null:
		visuals.set_equipped_weapon(wid, is_local_human)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_human or not is_alive or not NetworkManager.match_active:
		return
	if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := GameConfig.mouse_sensitivity * lerpf(1.0, 0.52, ads_alpha)
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, deg_to_rad(-86.0), deg_to_rad(86.0))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_switch_slot((current_slot + 2) % 3)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_switch_slot((current_slot + 1) % 3)


func _switch_slot(new_slot: int) -> void:
	if annihilator_active:
		return
	if new_slot == current_slot:
		return
	_apply_weapon_slot(new_slot)
	if not NetworkManager.is_offline:
		_rpc_sync_slot.rpc(current_slot)


func _physics_process(delta: float) -> void:
	if not NetworkManager.match_active:
		return

	# Update timers for everyone
	flash_timer = maxf(0.0, flash_timer - delta)
	rainbow_slow_timer = maxf(0.0, rainbow_slow_timer - delta)
	vision_revealed_timer = maxf(0.0, vision_revealed_timer - delta)
	scimitar_recall_timer = maxf(0.0, scimitar_recall_timer - delta)

	if not is_alive:
		if multiplayer.is_server() or NetworkManager.is_offline:
			respawn_timer -= delta
			if respawn_timer <= 0.0:
				var world := get_tree().current_scene
				if world != null and world.has_method("respawn_player"):
					world.respawn_player(self)
		return

	var is_owner_sim := is_local_human or (is_bot and (multiplayer.is_server() or NetworkManager.is_offline))
	if is_owner_sim:
		_tick_ability_and_status(delta)
		if is_local_human:
			_process_human_input(delta)
		# Note: bots drive movement/aim via _bot_ai inside their own _physics_process!
		_step_weapon_timers(delta)
		_tick_health_regen(delta)
		if not NetworkManager.is_offline:
			_sync_accum += delta
			if _sync_accum >= 0.033: # ~30Hz network state sync
				_sync_accum = 0.0
				_rpc_sync_transform.rpc(global_position, yaw, pitch, _compute_anim_state(), slide_timer > 0.0)
	else:
		# Remote puppet interpolation
		global_position = global_position.lerp(_net_target_pos, minf(1.0, delta * 18.0))
		yaw = lerp_angle(yaw, _net_target_yaw, minf(1.0, delta * 18.0))
		pitch = lerpf(pitch, _net_target_pitch, minf(1.0, delta * 18.0))

	rotation.y = yaw
	head_pivot.rotation.x = pitch
	_update_hitbox_positions()

	var local_xray := _should_show_xray_to_local()
	var anim_name := _compute_anim_state() if is_owner_sim else _net_anim_state
	visuals.update_visual_state(delta, anim_name, is_upside_down, carpet_active, cap_removed, local_xray)

	if is_local_human:
		var w := GameConfig.get_weapon(get_active_weapon_id())
		var target_ads := 1.0 if (ads_held and not bool(w.get("is_melee", false)) and not is_reloading) else 0.0
		ads_alpha = lerpf(ads_alpha, target_ads, minf(1.0, delta * 16.0))
		var target_fov := lerpf(GameConfig.fov, GameConfig.fov * float(w.get("ads_fov_mult", 0.78)), ads_alpha)
		camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 16.0))
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		viewmodel.update_viewmodel(delta, horiz_speed, is_on_floor(), slide_timer > 0.0, ads_alpha, is_reloading)


func _tick_ability_and_status(delta: float) -> void:
	var c := GameConfig.get_character(char_id)
	if ability_active_timer > 0.0:
		ability_active_timer -= delta
		if ability_active_timer <= 0.0:
			_end_ability()
	else:
		if ability_charge < 100.0:
			ability_charge = minf(100.0, ability_charge + float(c["ability_charge_rate"]) * delta)
			if ability_charge >= 100.0 and not ability_ready_notified:
				ability_ready_notified = true
				if is_local_human:
					AudioManager.play_2d("ability_ready", 0.02)


func _tick_health_regen(delta: float) -> void:
	if not (multiplayer.is_server() or NetworkManager.is_offline):
		return
	time_since_damage += delta
	if time_since_damage >= 4.2 and hp < max_hp:
		hp = minf(max_hp, hp + 14.0 * delta)
		if not NetworkManager.is_offline:
			_rpc_sync_hp.rpc(hp)


func _process_human_input(delta: float) -> void:
	var captured := Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	var move_vec := Vector2.ZERO
	if captured:
		move_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_just_pressed("slot_1"):
			_switch_slot(0)
		elif Input.is_action_just_pressed("slot_2"):
			_switch_slot(1)
		elif Input.is_action_just_pressed("slot_3"):
			_switch_slot(2)
		if Input.is_action_just_pressed("reload"):
			start_reload()
		if Input.is_action_just_pressed("ability"):
			try_activate_ability()

	ads_held = captured and Input.is_action_pressed("aim")
	var want_jump := captured and Input.is_action_just_pressed("jump")
	var hold_jump := captured and Input.is_action_pressed("jump")
	var want_slide := captured and Input.is_action_just_pressed("slide")

	apply_krunker_movement(delta, move_vec, want_jump, hold_jump, want_slide)

	if captured:
		var wid := get_active_weapon_id()
		var w := GameConfig.get_weapon(wid)
		var trigger := Input.is_action_pressed("fire") if bool(w.get("auto", false)) else Input.is_action_just_pressed("fire")
		if trigger:
			try_fire()


func apply_krunker_movement(delta: float, input_dir: Vector2, want_jump: bool, hold_jump: bool, want_slide: bool) -> void:
	slide_cooldown = maxf(0.0, slide_cooldown - delta)

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish_dir := (forward * -input_dir.y + right * input_dir.x)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var cur_speed_mult := speed_mult
	if char_id == "twins_towers" and ability_active_timer > 0.0:
		cur_speed_mult *= 1.32
	if rainbow_slow_timer > 0.0:
		cur_speed_mult *= 0.65
	var max_ground_speed := BASE_SPEED * cur_speed_mult

	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var on_floor_now := is_on_floor()

	# Slide initiation (Krunker slide boost!)
	if want_slide and on_floor_now and slide_timer <= 0.0 and slide_cooldown <= 0.0 and horiz.length() > 3.2:
		slide_timer = 0.68
		slide_cooldown = 0.45
		slide_dir = wish_dir if wish_dir.length_squared() > 0.01 else horiz.normalized()
		var boosted_spd := clampf(horiz.length() + 4.4, max_ground_speed * 1.15, 16.5 * cur_speed_mult)
		horiz = slide_dir * boosted_spd

	if slide_timer > 0.0:
		slide_timer -= delta
		horiz = horiz.move_toward(slide_dir * (max_ground_speed * 0.8), 6.5 * delta)
		if not on_floor_now:
			slide_timer = 0.0

	if on_floor_now:
		if slide_timer <= 0.0:
			var target_v := wish_dir * max_ground_speed
			var accel := 58.0 if wish_dir.length_squared() > 0.01 else 46.0
			horiz = horiz.move_toward(target_v, accel * delta)

		if want_jump:
			velocity.y = JUMP_VEL
			if slide_timer > 0.0:
				# Slide-hop preserves horizontal burst!
				slide_timer = 0.0
				horiz = horiz.normalized() * clampf(horiz.length() * 1.04, max_ground_speed, 17.5 * cur_speed_mult)
		elif not _was_on_floor and horiz.length() > max_ground_speed * 1.05:
			# Subtle bhop friction forgiveness on landing
			horiz *= 0.94
	else:
		# Air strafe & NIMA Flying Carpet jetpack hover!
		if carpet_active and hold_jump:
			velocity.y = lerpf(velocity.y, 6.2, minf(1.0, delta * 9.0))
			max_ground_speed *= 1.18
		else:
			velocity.y -= GRAVITY * delta

		if wish_dir.length_squared() > 0.01:
			# Keep high slide-hop momentum while allowing crisp air control
			var air_cap := maxf(horiz.length(), max_ground_speed)
			var desired := horiz + wish_dir * (26.0 * delta)
			if desired.length() > air_cap:
				desired = desired.normalized() * air_cap
			horiz = desired

	velocity.x = horiz.x
	velocity.z = horiz.z
	_was_on_floor = on_floor_now
	move_and_slide()

	# Smooth camera eye height for slide vs stand
	var target_eye := EYE_HEIGHT_SLIDE if slide_timer > 0.0 else EYE_HEIGHT_STAND
	head_pivot.position.y = lerpf(head_pivot.position.y, target_eye, minf(1.0, delta * 16.0))

	if is_local_human and on_floor_now and horiz.length() > 2.5 and slide_timer <= 0.0:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = clampf(3.2 / maxf(4.0, horiz.length()), 0.22, 0.42)
			AudioManager.play_2d("step", 0.08, -10.0)


func _step_weapon_timers(delta: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			is_reloading = false
			var w := GameConfig.get_weapon(get_active_weapon_id())
			if current_slot < 2:
				mags[current_slot] = int(w.get("mag_size", 10))
	if burst_remaining > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			burst_remaining -= 1
			burst_timer = 0.055
			_execute_single_shot(get_active_weapon_id())


func start_reload() -> void:
	if annihilator_active or current_slot >= 2 or is_reloading:
		return
	var wid := get_active_weapon_id()
	var w := GameConfig.get_weapon(wid)
	var max_mag := int(w.get("mag_size", 10))
	if mags[current_slot] >= max_mag:
		return
	is_reloading = true
	reload_timer = float(w.get("reload_time", 1.5))
	if is_local_human:
		AudioManager.play_2d("reload", 0.03)


func try_fire() -> void:
	if not is_alive or fire_cooldown > 0.0 or is_reloading:
		return
	var wid := get_active_weapon_id()
	var w := GameConfig.get_weapon(wid)

	# NIMA AL QUARISMI throws flying scimitar when holding Scimitar during Richiamo dello Sha!
	if char_id == "nima_al_quarismi" and carpet_active and bool(w.get("is_melee", false)):
		if scimitar_recall_timer <= 0.0:
			_throw_nima_scimitar()
			return

	if current_slot < 2 and not annihilator_active:
		if mags[current_slot] <= 0:
			start_reload()
			return
		mags[current_slot] -= 1

	fire_cooldown = float(w.get("fire_rate", 0.25))
	var burst_cnt := int(w.get("burst", 1))
	if burst_cnt > 1:
		burst_remaining = burst_cnt - 1
		burst_timer = 0.055
	_execute_single_shot(wid)

	if current_slot < 2 and not annihilator_active and mags[current_slot] <= 0:
		start_reload()


func _execute_single_shot(wid: String) -> void:
	var w := GameConfig.get_weapon(wid)
	var is_melee := bool(w.get("is_melee", false))
	if is_local_human:
		AudioManager.play_2d(str(w.get("sfx", "rifle")), 0.05)
		viewmodel.trigger_fire_kick(float(w.get("recoil", 0.03)), is_melee)
		# Subtle camera recoil kick
		pitch = clampf(pitch + float(w.get("recoil", 0.02)) * 0.22, deg_to_rad(-86.0), deg_to_rad(86.0))
	else:
		AudioManager.play_3d(str(w.get("sfx", "rifle")), head_pivot.global_position, 0.06, 48.0)

	var origin := head_pivot.global_position
	var forward := -head_pivot.global_transform.basis.z

	if bool(w.get("is_rocket", false)):
		if NetworkManager.is_offline:
			_spawn_rocket(origin + forward * 0.85, forward)
		else:
			_rpc_spawn_rocket.rpc_id(1, origin + forward * 0.85, forward)
		return

	var spread := lerpf(float(w.get("spread", 0.01)), float(w.get("ads_spread", 0.002)), ads_alpha)
	var pellets := int(w.get("pellets", 1))
	var dirs: Array[Vector3] = []
	for i in range(pellets):
		var d := forward
		if spread > 0.0001:
			var rx := randfn(0.0, spread)
			var ry := randfn(0.0, spread)
			d = (forward + head_pivot.global_transform.basis.x * rx + head_pivot.global_transform.basis.y * ry).normalized()
		dirs.append(d)

	if NetworkManager.is_offline:
		_server_process_hitscan(origin, dirs, wid)
	elif is_bot and multiplayer.is_server():
		_server_process_hitscan(origin, dirs, wid)
	else:
		_rpc_request_fire.rpc_id(1, origin, dirs, wid)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_fire(origin: Vector3, dirs: Array, wid: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != player_id:
		return
	_server_process_hitscan(origin, dirs, wid)


func _server_process_hitscan(origin: Vector3, dirs: Array, wid: String) -> void:
	if not is_alive:
		return
	var w := GameConfig.get_weapon(wid)
	var max_range := float(w.get("range", 120.0))
	var base_dmg := float(w.get("damage", 25.0)) * damage_mult
	var head_mult := float(w.get("head_mult", 1.5))
	var wallbang := bool(w.get("wallbang", false))
	var w_name := str(w.get("name", wid))
	var space := get_world_3d().direct_space_state
	var world := get_tree().current_scene

	var any_hit := false
	var any_headshot := false
	var any_kill := false

	for d in dirs:
		var dir := (d as Vector3).normalized()
		var end_pos := origin + dir * max_range
		var hit_pos := end_pos

		var query := PhysicsRayQueryParameters3D.create(origin, end_pos)
		query.collision_mask = 1 | 4
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = [body_hitbox.get_rid(), head_hitbox.get_rid(), get_rid()]

		var res := space.intersect_ray(query)
		if not res.is_empty():
			hit_pos = res["position"]
			var col: Object = res["collider"]
			if col is Area3D and col.has_meta("player_id"):
				var target_id := int(col.get_meta("player_id"))
				var is_head := bool(col.get_meta("is_head"))
				var dmg := base_dmg * (head_mult if is_head else 1.0)
				if world != null and world.has_method("damage_player_by_id"):
					var killed: bool = world.damage_player_by_id(target_id, dmg, player_id, team, w_name, is_head)
					any_hit = true
					if is_head:
						any_headshot = true
					if killed:
						any_kill = true
			elif wallbang:
				# DON MICIO Annihilator .50 penetrates light cover up to ~0.9m thick!
				var probe_start := hit_pos + dir * 0.95
				var q2 := PhysicsRayQueryParameters3D.create(probe_start, end_pos)
				q2.collision_mask = 1 | 4
				q2.collide_with_areas = true
				q2.collide_with_bodies = true
				q2.exclude = [body_hitbox.get_rid(), head_hitbox.get_rid(), get_rid()]
				var res2 := space.intersect_ray(q2)
				if not res2.is_empty():
					hit_pos = res2["position"]
					var col2: Object = res2["collider"]
					if col2 is Area3D and col2.has_meta("player_id"):
						var tid2 := int(col2.get_meta("player_id"))
						var ih2 := bool(col2.get_meta("is_head"))
						var dmg2 := base_dmg * 0.78 * (head_mult if ih2 else 1.0)
						if world != null and world.has_method("damage_player_by_id"):
							var killed2: bool = world.damage_player_by_id(tid2, dmg2, player_id, team, w_name, ih2)
							any_hit = true
							if ih2:
								any_headshot = true
							if killed2:
								any_kill = true

		# Spawn tracer visual on everyone
		var tracer_col := Color(1.0, 0.82, 0.25) if wallbang else Color(1.0, 0.95, 0.75)
		if NetworkManager.is_offline:
			_rpc_spawn_tracer(origin + Vector3(0, -0.1, 0), hit_pos, tracer_col, wid)
		else:
			_rpc_spawn_tracer.rpc(origin + Vector3(0, -0.1, 0), hit_pos, tracer_col, wid)

	if any_hit:
		if not is_bot:
			if NetworkManager.is_offline or player_id == 1:
				_rpc_notify_hit(any_headshot, any_kill)
			else:
				_rpc_notify_hit.rpc_id(player_id, any_headshot, any_kill)


@rpc("authority", "call_local", "reliable")
func _rpc_notify_hit(is_hs: bool, killed: bool) -> void:
	if not is_local_human:
		return
	AudioManager.play_2d("headshot" if is_hs else "hitmarker", 0.04)
	if killed:
		AudioManager.play_2d("kill", 0.02)
	local_hit_confirmed.emit(is_hs, killed)


@rpc("authority", "call_local", "unreliable")
func _rpc_spawn_tracer(start_pos: Vector3, end_pos: Vector3, col: Color, wid: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_local_human:
		var w := GameConfig.get_weapon(wid)
		AudioManager.play_3d(str(w.get("sfx", "rifle")), start_pos, 0.06, 48.0, -3.0)
	var dist := start_pos.distance_to(end_pos)
	if dist < 0.8:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.032, 0.032, dist)
	line.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line.material_override = mat
	root.add_child(line)
	line.global_position = start_pos.lerp(end_pos, 0.5)
	line.look_at(end_pos, Vector3.UP)
	var tw := line.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(line.queue_free)


@rpc("any_peer", "call_local", "reliable")
func _rpc_spawn_rocket(pos: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.is_offline:
		_spawn_rocket(pos, dir)
	else:
		_rpc_client_spawn_rocket.rpc(pos, dir)


@rpc("authority", "call_local", "reliable")
func _rpc_client_spawn_rocket(pos: Vector3, dir: Vector3) -> void:
	_spawn_rocket(pos, dir)


func _spawn_rocket(pos: Vector3, dir: Vector3) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var r := Node3D.new()
	r.set_script(load("res://scripts/projectiles/rocket_projectile.gd"))
	r.owner_id = player_id
	r.owner_team = team
	r.velocity = dir.normalized() * 34.0
	root.add_child(r)
	r.global_position = pos
	if dir.length_squared() > 0.001:
		r.look_at(pos + dir, Vector3.UP)


# ==============================================================================
# BO3 SPECIAL ABILITIES (Q)
# ==============================================================================
func try_activate_ability() -> void:
	if not is_alive:
		return
	# NIMA can press Q again during Richiamo dello Sha to throw Scimitar!
	if char_id == "nima_al_quarismi" and carpet_active:
		if scimitar_recall_timer <= 0.0:
			_throw_nima_scimitar()
		return

	if ability_charge < 100.0 or ability_active_timer > 0.0:
		return

	if NetworkManager.is_offline:
		_server_activate_ability()
	elif is_bot and multiplayer.is_server():
		_server_activate_ability()
	else:
		_rpc_request_ability.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_ability() -> void:
	if not multiplayer.is_server():
		return
	if ability_charge >= 100.0 and ability_active_timer <= 0.0 and is_alive:
		_server_activate_ability()


func _server_activate_ability() -> void:
	var c := GameConfig.get_character(char_id)
	ability_charge = 0.0
	ability_ready_notified = false
	ability_active_timer = float(c["ability_duration"])
	var aid := str(c["ability_id"])

	if NetworkManager.is_offline:
		_rpc_apply_ability(aid, ability_active_timer)
	else:
		_rpc_apply_ability.rpc(aid, ability_active_timer)

	# Server-side instant effects
	var world := get_tree().current_scene
	if world != null and world.has_method("trigger_ability_server_effect"):
		world.trigger_ability_server_effect(self, aid)


@rpc("authority", "call_local", "reliable")
func _rpc_apply_ability(aid: String, duration: float) -> void:
	ability_charge = 0.0
	ability_ready_notified = false
	ability_active_timer = duration

	if is_local_human:
		AudioManager.play_2d("ability_activate", 0.03)
	else:
		AudioManager.play_3d("ability_activate", global_position + Vector3(0, 1.3, 0), 0.04, 42.0)

	match aid:
		"sha_call":
			carpet_active = true
		"kinetic_upside_down":
			is_upside_down = true
		"pelata":
			cap_removed = true
			_spawn_pelata_burst_fx()
		"annihilator_50":
			annihilator_active = true
			if is_local_human:
				viewmodel.set_weapon("annihilator_50")
			visuals.set_equipped_weapon("annihilator_50", is_local_human)
		"psychosis_cloud":
			_spawn_rainbow_cloud_fx()


func _end_ability() -> void:
	ability_active_timer = 0.0
	if NetworkManager.is_offline or multiplayer.is_server():
		if NetworkManager.is_offline:
			_rpc_end_ability()
		else:
			_rpc_end_ability.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_end_ability() -> void:
	ability_active_timer = 0.0
	is_upside_down = false
	carpet_active = false
	cap_removed = false
	if annihilator_active:
		annihilator_active = false
		_apply_weapon_slot(current_slot)


func _throw_nima_scimitar() -> void:
	scimitar_recall_timer = 1.0
	var origin := head_pivot.global_position + (-head_pivot.global_transform.basis.z) * 0.7
	var dir := -head_pivot.global_transform.basis.z
	if is_local_human:
		AudioManager.play_2d("melee", 0.06)
		viewmodel.trigger_fire_kick(0.05, true)
	if NetworkManager.is_offline:
		_spawn_scimitar(origin, dir)
	elif is_bot and multiplayer.is_server():
		_rpc_client_spawn_scimitar.rpc(origin, dir)
	else:
		_rpc_request_scimitar.rpc_id(1, origin, dir)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_scimitar(pos: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server() or not carpet_active:
		return
	_rpc_client_spawn_scimitar.rpc(pos, dir)


@rpc("authority", "call_local", "reliable")
func _rpc_client_spawn_scimitar(pos: Vector3, dir: Vector3) -> void:
	_spawn_scimitar(pos, dir)


func _spawn_scimitar(pos: Vector3, dir: Vector3) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var s := Node3D.new()
	s.set_script(load("res://scripts/projectiles/thrown_scimitar.gd"))
	s.owner_id = player_id
	s.owner_team = team
	s.velocity = dir.normalized() * 38.0
	root.add_child(s)
	s.global_position = pos


func _spawn_pelata_burst_fx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var fx := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	fx.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.85, 0.8)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 1.0, 0.9)
	mat.emission_energy_multiplier = 4.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fx.material_override = mat
	root.add_child(fx)
	fx.global_position = head_pivot.global_position + Vector3(0, 0.12, 0)
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fx, "scale", Vector3.ONE * 6.5, 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(fx.queue_free)


func _spawn_rainbow_cloud_fx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var fx := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.2
	sph.height = 2.4
	sph.radial_segments = 10
	sph.rings = 6
	fx.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.28, 0.95, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.95, 0.65)
	mat.emission_energy_multiplier = 1.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fx.material_override = mat
	root.add_child(fx)
	fx.global_position = global_position + Vector3(0, 1.0, 0)
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fx, "scale", Vector3.ONE * 5.8, 0.6)
	tw.tween_property(mat, "albedo_color:a", 0.0, 2.2)
	tw.chain().tween_callback(fx.queue_free)


@rpc("authority", "call_local", "reliable")
func _rpc_apply_status_effect(effect_name: String, duration: float) -> void:
	match effect_name:
		"flash":
			flash_timer = maxf(flash_timer, duration)
			if is_local_human:
				AudioManager.play_2d("flashbang", 0.04)
		"rainbow_slow":
			rainbow_slow_timer = maxf(rainbow_slow_timer, duration)
		"vision_reveal":
			vision_revealed_timer = maxf(vision_revealed_timer, duration)


# ==============================================================================
# HEALTH, HITBOXES & DEATH / RESPAWN
# ==============================================================================
func _update_hitbox_positions() -> void:
	if is_upside_down:
		_head_col.position = Vector3(0, 0.24, 0)
		_body_col.position = Vector3(0, 1.04, 0)
	else:
		_head_col.position = Vector3(0, 1.56, 0)
		_body_col.position = Vector3(0, 0.78, 0)


func server_take_damage(raw_amount: float, attacker_id: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false) -> bool:
	if not is_alive:
		return false
	var dmg := raw_amount
	if is_upside_down:
		if is_explosion:
			dmg *= 0.15
		elif not is_headshot:
			dmg *= 0.12 # LVI Kinetic Armor absorbs 88% body damage!

	time_since_damage = 0.0
	hp = maxf(0.0, hp - dmg)

	if hp <= 0.0:
		is_alive = false
		respawn_timer = 3.0
		_end_ability()
		if NetworkManager.is_offline:
			_rpc_on_died()
		else:
			_rpc_on_died.rpc()
		NetworkManager.record_kill(attacker_id, player_id, weapon_name, is_headshot)
		return true
	else:
		if NetworkManager.is_offline:
			_rpc_sync_hp(hp)
		else:
			_rpc_sync_hp.rpc(hp)
		return false


@rpc("authority", "call_local", "reliable")
func _rpc_sync_hp(new_hp: float) -> void:
	hp = new_hp


@rpc("authority", "call_local", "reliable")
func _rpc_on_died() -> void:
	is_alive = false
	hp = 0.0
	is_upside_down = false
	carpet_active = false
	cap_removed = false
	annihilator_active = false
	flash_timer = 0.0
	rainbow_slow_timer = 0.0
	visible = false
	body_hitbox.monitorable = false
	head_hitbox.monitorable = false


@rpc("authority", "call_local", "reliable")
func _rpc_on_respawn(spawn_pos: Vector3, spawn_yaw: float) -> void:
	is_alive = true
	hp = max_hp
	time_since_damage = 99.0
	flash_timer = 0.0
	rainbow_slow_timer = 0.0
	vision_revealed_timer = 0.0
	global_position = spawn_pos
	_net_target_pos = spawn_pos
	velocity = Vector3.ZERO
	yaw = spawn_yaw
	_net_target_yaw = spawn_yaw
	pitch = 0.0
	_net_target_pitch = 0.0
	_reset_mags()
	_apply_weapon_slot(0)
	visible = true
	body_hitbox.monitorable = true
	head_hitbox.monitorable = true


# ==============================================================================
# NETWORK TRANSFORM & VISUAL STATE SYNC
# ==============================================================================
func _compute_anim_state() -> String:
	if slide_timer > 0.0:
		return "Slide"
	if not is_on_floor():
		return "Jump"
	var h := Vector2(velocity.x, velocity.z).length()
	if h > 1.2:
		return "Run"
	return "Idle"


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_transform(pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, _sliding: bool) -> void:
	if is_local_human:
		return
	_net_target_pos = pos
	_net_target_yaw = new_yaw
	_net_target_pitch = new_pitch
	_net_anim_state = anim_state


@rpc("any_peer", "call_remote", "reliable")
func _rpc_sync_slot(slot_idx: int) -> void:
	_apply_weapon_slot(slot_idx)


func _should_show_xray_to_local() -> bool:
	if vision_revealed_timer <= 0.0 or is_local_human:
		return false
	var world := get_tree().current_scene
	if world != null and world.has_method("is_local_player_enemy_of"):
		return world.is_local_player_enemy_of(player_id, team)
	return false
