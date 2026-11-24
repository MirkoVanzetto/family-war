extends CharacterBody3D

signal local_hit_confirmed(damage_amount: int, world_pos: Vector3, is_headshot: bool, killed: bool)

const GRAVITY := 22.0
const JUMP_VEL := 8.1
const BASE_SPEED := 5.9
const MAX_BHOP_MULT := 1.62
const EYE_HEIGHT_STAND := 1.58
const EYE_HEIGHT_SLIDE := 0.96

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

# Movement & Krunker Bunny-Hop / Slide-Hop
var yaw: float = 0.0
var pitch: float = 0.0
var is_sliding: bool = false
var slide_time: float = 0.0
var _jump_buffer: float = 0.0
var _coyote_timer: float = 0.0
var _was_on_floor: bool = true
var _air_peak_horiz: float = 0.0
var _step_timer: float = 0.0

# Weapons (0=Primary, 1=Secondary, 2=Melee)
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

# Child Nodes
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
	floor_snap_length = 0.28
	floor_max_angle = deg_to_rad(52.0)

	var cap_shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.78
	cap_shape.shape = cap
	cap_shape.position = Vector3(0, 0.89, 0)
	add_child(cap_shape)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, EYE_HEIGHT_STAND, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.fov = GameConfig.fov
	camera.near = 0.04
	camera.far = 450.0
	head_pivot.add_child(camera)

	var vm_script := load("res://scripts/player/weapon_viewmodel.gd")
	viewmodel = Node3D.new()
	viewmodel.set_script(vm_script)
	camera.add_child(viewmodel)
	viewmodel.setup_character_style(char_id)

	var vis_script := load("res://scripts/player/character_visuals.gd")
	visuals = Node3D.new()
	visuals.set_script(vis_script)
	add_child(visuals)

	# Generous, clean non-overlapping Hitboxes covering full character silhouette (Y=0.06..1.82)
	body_hitbox = Area3D.new()
	body_hitbox.collision_layer = 4
	body_hitbox.collision_mask = 0
	body_hitbox.set_meta("player_id", player_id)
	body_hitbox.set_meta("is_head", false)
	_body_col = CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(0.76, 1.30, 0.56)
	_body_col.shape = bshape
	_body_col.position = Vector3(0, 0.71, 0)
	body_hitbox.add_child(_body_col)
	add_child(body_hitbox)

	head_hitbox = Area3D.new()
	head_hitbox.collision_layer = 4
	head_hitbox.collision_mask = 0
	head_hitbox.set_meta("player_id", player_id)
	head_hitbox.set_meta("is_head", true)
	_head_col = CollisionShape3D.new()
	var hshape := BoxShape3D.new()
	hshape.size = Vector3(0.48, 0.46, 0.48)
	_head_col.shape = hshape
	_head_col.position = Vector3(0, 1.59, 0)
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


func _is_gameplay_unpaused() -> bool:
	if not NetworkManager.match_active:
		return false
	var world := get_tree().current_scene
	if world != null and world.has_method("is_ui_blocking_gameplay"):
		return not bool(world.is_ui_blocking_gameplay())
	return Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	# Handle mouse look in _input (BEFORE GUI) gated on unpaused state so aiming/scoping with RMB NEVER freezes!
	if not is_local_human or not is_alive or not _is_gameplay_unpaused():
		return
	if event is InputEventMouseMotion:
		var wid := get_active_weapon_id()
		var zoom_scale := GameConfig.ads_sensitivity_mult * (0.74 if wid == "sniper_hunter" else 1.0)
		var sens := GameConfig.mouse_sensitivity * lerpf(1.0, zoom_scale, ads_alpha)
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, deg_to_rad(-87.0), deg_to_rad(87.0))
		rotation.y = yaw
		head_pivot.rotation.x = pitch
		if viewmodel != null:
			viewmodel.add_mouse_sway(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if DisplayServer.get_name() != "headless" and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_switch_slot((current_slot + 2) % 3)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_switch_slot((current_slot + 1) % 3)


func _switch_slot(new_slot: int) -> void:
	if annihilator_active or new_slot == current_slot:
		return
	_apply_weapon_slot(new_slot)
	if not NetworkManager.is_offline:
		_rpc_sync_slot.rpc(current_slot)


func _physics_process(delta: float) -> void:
	if not NetworkManager.match_active:
		return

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
		_step_weapon_timers(delta)
		_tick_health_regen(delta)
		if not NetworkManager.is_offline:
			_sync_accum += delta
			if _sync_accum >= 0.033:
				_sync_accum = 0.0
				_rpc_sync_transform.rpc(global_position, yaw, pitch, _compute_anim_state(), is_sliding)
	else:
		global_position = global_position.lerp(_net_target_pos, minf(1.0, delta * 18.0))
		yaw = lerp_angle(yaw, _net_target_yaw, minf(1.0, delta * 18.0))
		pitch = lerpf(pitch, _net_target_pitch, minf(1.0, delta * 18.0))

	rotation.y = yaw
	head_pivot.rotation.x = pitch
	_update_hitbox_positions()

	var local_xray := _should_show_xray_to_local()
	var anim_name := _compute_anim_state() if is_owner_sim else _net_anim_state
	visuals.update_visual_state(delta, anim_name, is_upside_down, carpet_active, cap_removed, local_xray)
	visuals.update_overhead_hp(hp / maxf(1.0, max_hp))

	if is_local_human:
		var w := GameConfig.get_weapon(get_active_weapon_id())
		var target_ads := 1.0 if (ads_held and not bool(w.get("is_melee", false)) and not is_reloading) else 0.0
		ads_alpha = lerpf(ads_alpha, target_ads, minf(1.0, delta * 18.0))
		var target_fov := lerpf(GameConfig.fov, GameConfig.fov * float(w.get("ads_fov_mult", 0.78)), ads_alpha)
		camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 18.0))
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		viewmodel.update_viewmodel(delta, horiz_speed, is_on_floor(), is_sliding, ads_alpha, is_reloading)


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
		hp = minf(max_hp, hp + 15.0 * delta)
		if not NetworkManager.is_offline:
			_rpc_sync_hp.rpc(hp)


func _process_human_input(delta: float) -> void:
	var captured := _is_gameplay_unpaused()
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
	var just_jump := captured and Input.is_action_just_pressed("jump")
	var hold_jump := captured and Input.is_action_pressed("jump")
	var hold_slide := captured and Input.is_action_pressed("slide")

	apply_krunker_movement(delta, move_vec, just_jump, hold_jump, hold_slide)

	if captured:
		var wid := get_active_weapon_id()
		var w := GameConfig.get_weapon(wid)
		var trigger := Input.is_action_pressed("fire") if bool(w.get("auto", false)) else Input.is_action_just_pressed("fire")
		if trigger:
			try_fire()


func apply_krunker_movement(delta: float, input_dir: Vector2, just_jump: bool, hold_jump: bool, hold_slide: bool) -> void:
	"""
	Authentic Krunker movement & Slide-Hop physics:
	- Ground run speed is crisp and controllable (~5.9 m/s).
	- Jump buffering + hold-SPACE auto-bunny-hop ensures effortless jump timing.
	- Holding SHIFT / CTRL / C in the air and landing triggers a smooth Krunker Slide that curves
	  velocity toward camera look direction and grants a controlled +13% speed boost up to 1.62x base speed.
	- Jumping during a slide launches into the next hop preserving full momentum!
	"""
	if just_jump:
		_jump_buffer = 0.14
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	if right.length_squared() > 0.0001:
		right = right.normalized()

	var wish_dir := (forward * -input_dir.y + right * input_dir.x)
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var cur_mult := speed_mult
	if char_id == "twins_towers" and ability_active_timer > 0.0:
		cur_mult *= 1.24
	if rainbow_slow_timer > 0.0:
		cur_mult *= 0.65
	if ads_alpha > 0.35 and is_on_floor() and not is_sliding:
		cur_mult *= 0.84

	var base_spd := BASE_SPEED * cur_mult
	var max_bhop_spd := base_spd * MAX_BHOP_MULT
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var on_floor_now := is_on_floor()

	if on_floor_now:
		_coyote_timer = 0.09
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		_air_peak_horiz = maxf(_air_peak_horiz, horiz.length())

	var just_landed := on_floor_now and not _was_on_floor

	# --- SLIDE / CROUCH STATE ---
	if on_floor_now and hold_slide:
		if not is_sliding:
			is_sliding = true
			slide_time = 0.0
			var entry_spd := maxf(horiz.length(), _air_peak_horiz if just_landed else horiz.length())
			if just_landed and entry_spd > base_spd * 0.65:
				# Krunker Landing Slide-Hop Boost! Curves smoothly toward look direction!
				var steer_dir := forward if wish_dir.length_squared() < 0.01 else wish_dir
				var cur_dir := horiz.normalized() if horiz.length() > 0.5 else steer_dir
				var blended_dir := cur_dir.slerp(steer_dir, 0.62).normalized()
				var boosted := clampf(entry_spd * 1.13, base_spd * 1.10, max_bhop_spd)
				horiz = blended_dir * boosted
			elif entry_spd > base_spd * 0.80:
				# Ground slide burst
				var sdir := wish_dir if wish_dir.length_squared() > 0.01 else forward
				horiz = sdir * minf(entry_spd * 1.08, max_bhop_spd)
		else:
			slide_time += delta
			# Allow smooth camera steering during the first 0.35s of slide (Krunker corner drift!)
			if slide_time < 0.38 and horiz.length() > base_spd * 0.6:
				var target_dir := forward if wish_dir.length_squared() < 0.01 else wish_dir
				var spd := horiz.length()
				horiz = horiz.normalized().slerp(target_dir, minf(1.0, delta * 7.5)).normalized() * spd
			# Gradual slide friction after 0.28s if player doesn't jump
			if slide_time > 0.28:
				horiz = horiz.move_toward(wish_dir * (base_spd * 0.55), 11.0 * delta)
	else:
		is_sliding = false
		slide_time = 0.0

	# --- JUMP & BUNNY-HOP ---
	var wants_bhop := (_jump_buffer > 0.0) or (hold_jump and on_floor_now and not carpet_active)
	if wants_bhop and (on_floor_now or _coyote_timer > 0.0):
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		velocity.y = JUMP_VEL
		var hop_spd := maxf(horiz.length(), _air_peak_horiz * 0.98 if just_landed else 0.0)
		if is_sliding:
			# Slide-hop launch: steers cleanly toward camera/wish dir and keeps full boosted speed!
			is_sliding = false
			slide_time = 0.0
			var launch_dir := wish_dir if wish_dir.length_squared() > 0.01 else forward
			if horiz.length() > 1.0:
				launch_dir = horiz.normalized().slerp(launch_dir, 0.55).normalized()
			horiz = launch_dir * clampf(maxf(hop_spd, base_spd * 1.08), base_spd, max_bhop_spd)
		elif just_landed and hop_spd > base_spd:
			# Pure bunny-hop preserves momentum smoothly (tiny 2% decay if not sliding)
			var bdir := wish_dir if wish_dir.length_squared() > 0.01 else horiz.normalized()
			horiz = horiz.normalized().slerp(bdir, 0.35).normalized() * clampf(hop_spd * 0.99, base_spd, max_bhop_spd)
		on_floor_now = false
		_air_peak_horiz = horiz.length()
	elif on_floor_now:
		_air_peak_horiz = horiz.length()
		if not is_sliding:
			var target_v := wish_dir * base_spd
			var accel := 42.0 if wish_dir.length_squared() > 0.01 else 36.0
			horiz = horiz.move_toward(target_v, accel * delta)
	else:
		# Airborne physics + NIMA Flying Carpet hover + Source/Krunker air strafe!
		if carpet_active and hold_jump:
			velocity.y = lerpf(velocity.y, 5.8, minf(1.0, delta * 9.0))
		else:
			velocity.y -= GRAVITY * delta

		if wish_dir.length_squared() > 0.01:
			var current_spd := horiz.length()
			var cap := maxf(current_spd, base_spd * (1.16 if carpet_active else 1.02))
			cap = minf(cap, max_bhop_spd)
			# Quake/Krunker directional air-control: turning gently with A/D curves velocity without losing speed!
			var proj := horiz.dot(wish_dir)
			var add_spd := cap - proj
			if add_spd > 0.0:
				var accel_amt := minf(add_spd, 24.0 * delta * cap * 0.25)
				horiz += wish_dir * accel_amt
			if horiz.length() > cap:
				horiz = horiz.normalized() * cap

	velocity.x = horiz.x
	velocity.z = horiz.z
	_was_on_floor = is_on_floor()
	move_and_slide()

	# Smooth crouch/slide camera eye height
	var crouch_visual := is_sliding or (hold_slide and not is_on_floor() and not carpet_active)
	var target_eye := EYE_HEIGHT_SLIDE if crouch_visual else EYE_HEIGHT_STAND
	head_pivot.position.y = lerpf(head_pivot.position.y, target_eye, minf(1.0, delta * 18.0))

	if is_local_human and is_on_floor() and horiz.length() > 1.8 and not is_sliding:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = clampf(2.4 / maxf(3.0, horiz.length()), 0.26, 0.44)
			AudioManager.play_2d("step", 0.08, -11.0)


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
	var origin := head_pivot.global_position
	var forward := -head_pivot.global_transform.basis.z
	var muzzle_pos := origin + forward * 0.5 + Vector3(0, -0.12, 0)

	if is_local_human:
		AudioManager.play_2d(str(w.get("sfx", "rifle")), 0.05)
		viewmodel.trigger_fire_kick(float(w.get("recoil", 0.03)), is_melee)
		muzzle_pos = viewmodel.get_muzzle_global_position()
		pitch = clampf(pitch + float(w.get("recoil", 0.02)) * 0.18, deg_to_rad(-87.0), deg_to_rad(87.0))
	else:
		AudioManager.play_3d(str(w.get("sfx", "rifle")), origin, 0.06, 65.0)

	if bool(w.get("is_rocket", false)):
		if NetworkManager.is_offline:
			_spawn_rocket(origin + forward * 0.9, forward)
		else:
			_rpc_spawn_rocket.rpc_id(1, origin + forward * 0.9, forward)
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
		_server_process_hitscan(origin, muzzle_pos, dirs, wid)
	elif is_bot and multiplayer.is_server():
		_server_process_hitscan(origin, muzzle_pos, dirs, wid)
	else:
		_rpc_request_fire.rpc_id(1, origin, muzzle_pos, dirs, wid)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_fire(origin: Vector3, muzzle_pos: Vector3, dirs: Array, wid: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != player_id:
		return
	_server_process_hitscan(origin, muzzle_pos, dirs, wid)


func _server_process_hitscan(origin: Vector3, muzzle_pos: Vector3, dirs: Array, wid: String) -> void:
	if not is_alive:
		return
	var w := GameConfig.get_weapon(wid)
	var max_range := float(w.get("range", 150.0))
	var is_melee := bool(w.get("is_melee", false))
	var base_dmg := float(w.get("damage", 25.0)) * damage_mult
	var head_mult := float(w.get("head_mult", 1.5))
	var wallbang := bool(w.get("wallbang", false))
	var w_name := str(w.get("name", wid))
	var space := get_world_3d().direct_space_state
	var world := get_tree().current_scene

	var total_dmg_dealt: float = 0.0
	var last_hit_pos: Vector3 = origin
	var any_hit := false
	var any_headshot := false
	var any_kill := false

	for d in dirs:
		var dir := (d as Vector3).normalized()
		var end_pos := origin + dir * max_range
		var hit_pos := end_pos
		var hit_player := false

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
				hit_player = true
				var target_id := int(col.get_meta("player_id"))
				var is_head := bool(col.get_meta("is_head"))
				var dmg := base_dmg * (head_mult if is_head else 1.0)
				if world != null and world.has_method("damage_player_by_id"):
					var outcome: Dictionary = world.damage_player_by_id_detailed(target_id, dmg, player_id, team, w_name, is_head)
					if bool(outcome.get("valid_hit", false)):
						any_hit = true
						total_dmg_dealt += float(outcome.get("actual_damage", dmg))
						last_hit_pos = hit_pos
						if is_head:
							any_headshot = true
						if bool(outcome.get("killed", false)):
							any_kill = true
			elif wallbang:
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
						hit_player = true
						var tid2 := int(col2.get_meta("player_id"))
						var ih2 := bool(col2.get_meta("is_head"))
						var dmg2 := base_dmg * 0.78 * (head_mult if ih2 else 1.0)
						if world != null and world.has_method("damage_player_by_id_detailed"):
							var outcome2: Dictionary = world.damage_player_by_id_detailed(tid2, dmg2, player_id, team, w_name, ih2)
							if bool(outcome2.get("valid_hit", false)):
								any_hit = true
								total_dmg_dealt += float(outcome2.get("actual_damage", dmg2))
								last_hit_pos = hit_pos
								if ih2:
									any_headshot = true
								if bool(outcome2.get("killed", false)):
									any_kill = true

		if not is_melee:
			var tracer_col := Color(1.0, 0.82, 0.25) if wallbang else Color(1.0, 0.94, 0.70)
			var did_impact := not res.is_empty()
			if NetworkManager.is_offline:
				_rpc_spawn_tracer(muzzle_pos, hit_pos, tracer_col, wid, did_impact, hit_player)
			else:
				_rpc_spawn_tracer.rpc(muzzle_pos, hit_pos, tracer_col, wid, did_impact, hit_player)

	if any_hit and not is_bot:
		var dmg_int := maxi(1, int(roundf(total_dmg_dealt)))
		if NetworkManager.is_offline or player_id == 1:
			_rpc_notify_hit(dmg_int, last_hit_pos, any_headshot, any_kill)
		else:
			_rpc_notify_hit.rpc_id(player_id, dmg_int, last_hit_pos, any_headshot, any_kill)


@rpc("authority", "call_local", "reliable")
func _rpc_notify_hit(dmg_int: int, hit_pos: Vector3, is_hs: bool, killed: bool) -> void:
	if not is_local_human:
		return
	AudioManager.play_2d("headshot" if is_hs else "hitmarker", 0.03, 2.0)
	if killed:
		AudioManager.play_2d("kill", 0.02, 2.5)
	local_hit_confirmed.emit(dmg_int, hit_pos, is_hs, killed)


@rpc("authority", "call_local", "unreliable")
func _rpc_spawn_tracer(start_pos: Vector3, end_pos: Vector3, col: Color, wid: String, did_impact: bool, hit_enemy: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_local_human:
		var w := GameConfig.get_weapon(wid)
		AudioManager.play_3d(str(w.get("sfx", "rifle")), start_pos, 0.06, 65.0, -3.0)
	var root := get_tree().current_scene
	if root == null:
		return

	var dist := start_pos.distance_to(end_pos)
	if dist >= 0.6:
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.026, 0.026, dist)
		line.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.4
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		line.material_override = mat
		root.add_child(line)
		line.global_position = start_pos.lerp(end_pos, 0.5)
		line.look_at(end_pos, Vector3.UP)
		var tw := line.create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.085)
		tw.tween_callback(line.queue_free)

	if did_impact:
		var spark := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3.ONE * (0.18 if hit_enemy else 0.12)
		spark.mesh = sbox
		var smat := StandardMaterial3D.new()
		var scol := Color(1.0, 0.22, 0.18, 0.92) if hit_enemy else Color(1.0, 0.85, 0.42, 0.88)
		smat.albedo_color = scol
		smat.emission_enabled = true
		smat.emission = scol
		smat.emission_energy_multiplier = 2.8
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark.material_override = smat
		root.add_child(spark)
		spark.global_position = end_pos
		var stw := spark.create_tween()
		stw.set_parallel(true)
		stw.tween_property(spark, "scale", Vector3.ONE * 2.2, 0.14)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.14)
		stw.chain().tween_callback(spark.queue_free)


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
	r.velocity = dir.normalized() * 38.0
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
		AudioManager.play_3d("ability_activate", global_position + Vector3(0, 1.3, 0), 0.04, 55.0)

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
	var origin := head_pivot.global_position + (-head_pivot.global_transform.basis.z) * 0.75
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
	s.velocity = dir.normalized() * 42.0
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
	mat.albedo_color = Color(1.0, 1.0, 0.85, 0.82)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 1.0, 0.9)
	mat.emission_energy_multiplier = 4.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fx.material_override = mat
	root.add_child(fx)
	fx.global_position = head_pivot.global_position + Vector3(0, 0.12, 0)
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fx, "scale", Vector3.ONE * 7.5, 0.35)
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
	tw.tween_property(fx, "scale", Vector3.ONE * 6.5, 0.6)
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
		_body_col.position = Vector3(0, 1.12, 0)
	else:
		_head_col.position = Vector3(0, 1.59, 0)
		_body_col.position = Vector3(0, 0.71, 0)


func server_take_damage_detailed(raw_amount: float, attacker_id: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false) -> Dictionary:
	if not is_alive:
		return {"valid_hit": false, "actual_damage": 0.0, "killed": false}
	var dmg := raw_amount
	if is_upside_down:
		if is_explosion:
			dmg *= 0.15
		elif not is_headshot:
			dmg *= 0.12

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
		return {"valid_hit": true, "actual_damage": dmg, "killed": true}
	else:
		if NetworkManager.is_offline:
			_rpc_sync_hp(hp)
		else:
			_rpc_sync_hp.rpc(hp)
		return {"valid_hit": true, "actual_damage": dmg, "killed": false}


func server_take_damage(raw_amount: float, attacker_id: int, weapon_name: String, is_headshot: bool, is_explosion: bool = false) -> bool:
	var res := server_take_damage_detailed(raw_amount, attacker_id, weapon_name, is_headshot, is_explosion)
	return bool(res["killed"])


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
	is_sliding = false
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
	is_sliding = false
	_air_peak_horiz = 0.0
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
	if is_sliding:
		return "Slide"
	if not is_on_floor():
		return "Jump"
	var h := Vector2(velocity.x, velocity.z).length()
	if h > 0.8:
		return "Run"
	return "Idle"


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_transform(pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, sliding_flag: bool) -> void:
	if is_local_human:
		return
	_net_target_pos = pos
	_net_target_yaw = new_yaw
	_net_target_pitch = new_pitch
	_net_anim_state = anim_state
	is_sliding = sliding_flag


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
