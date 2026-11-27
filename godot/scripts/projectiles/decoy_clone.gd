extends CharacterBody3D

const GRAVITY := 22.0
const BHOP_JUMP_VEL := 7.85
const CLONE_SPEED := 9.35

var owner_id: int = 0
var owner_team: int = 0
var move_dir: Vector3 = Vector3.FORWARD
var lifetime: float = 7.2

var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _held_gun: Node3D = null
var _muzzle_flash: MeshInstance3D = null
var _flash_timer: float = 0.0

var _target_think_timer: float = 0.05
var _target_enemy: Node3D = null
var _goal_pos: Vector3 = Vector3.ZERO
var _has_goal: bool = false
var _strafe_phase: float = 0.0
var _slide_timer: float = 0.0
var _current_anim: String = ""

# Burst shooting (strictly 0 damage — pure psychological bait!)
var _burst_left: int = 3
var _shot_cooldown: float = 0.16


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	floor_snap_length = 0.30
	floor_max_angle = deg_to_rad(52.0)
	_strafe_phase = randf() * TAU

	var cap := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.72
	cap.shape = shape
	cap.position = Vector3(0, 0.86, 0)
	add_child(cap)

	var res := load("res://assets/models/characters/twins_towers.glb") as PackedScene
	if res != null:
		_model_root = res.instantiate()
		# Rotate 180 deg around Y so clone faces Godot -Z (FORWARD) with authentic Brazil #10 colors!
		_model_root.rotation.y = PI
		add_child(_model_root)
		_anim_player = _find_anim_player(_model_root)
		var skel := _find_skeleton(_model_root)
		if skel != null and skel.find_bone("Hand_R") >= 0:
			var attach := BoneAttachment3D.new()
			attach.bone_name = "Hand_R"
			skel.add_child(attach)
			if ResourceLoader.exists("res://assets/models/weapons/rapid_smg.glb"):
				var gres := load("res://assets/models/weapons/rapid_smg.glb") as PackedScene
				if gres != null:
					_held_gun = gres.instantiate()
					_held_gun.scale = Vector3.ONE * 1.22
					_held_gun.position = Vector3(0.0, 0.05, 0.03)
					_held_gun.rotation_degrees = Vector3(32.0, 0.0, 0.0)
					attach.add_child(_held_gun)

					_muzzle_flash = MeshInstance3D.new()
					var sbox := BoxMesh.new()
					sbox.size = Vector3(0.14, 0.14, 0.22)
					_muzzle_flash.mesh = sbox
					_muzzle_flash.position = Vector3(0.0, 0.04, -0.34)
					var fmat := StandardMaterial3D.new()
					fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					fmat.albedo_color = Color(1.0, 0.90, 0.38, 0.92)
					fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					_muzzle_flash.material_override = fmat
					_muzzle_flash.visible = false
					_held_gun.add_child(_muzzle_flash)

		_play_anim("Jump")

	var hb := Area3D.new()
	hb.collision_layer = 4
	hb.collision_mask = 0
	hb.set_meta("is_decoy", true)
	hb.set_meta("owner_id", owner_id)
	var bshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.76, 1.76, 0.56)
	bshape.shape = box
	bshape.position = Vector3(0, 0.90, 0)
	hb.add_child(bshape)
	add_child(hb)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		_spawn_vanish_poof()
		queue_free()
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _muzzle_flash != null:
			_muzzle_flash.visible = false

	_strafe_phase += delta * 5.4
	_target_think_timer -= delta
	if _target_think_timer <= 0.0:
		_target_think_timer = 0.28
		_refresh_tactical_navigation()

	# 1. Tactical Direction + Obstacle Whisker Avoidance + Air-Strafe Weave
	var desired_dir := Vector3(move_dir.x, 0.0, move_dir.z)
	if _has_goal:
		var to_goal := _goal_pos - global_position
		to_goal.y = 0.0
		if to_goal.length() > 2.2:
			desired_dir = to_goal.normalized()
		else:
			_pick_next_waypoint()

	if desired_dir.length_squared() < 0.001:
		desired_dir = Vector3.FORWARD
	else:
		desired_dir = desired_dir.normalized()

	var right_vec := Vector3(-desired_dir.z, 0.0, desired_dir.x)
	var weave_dir := (desired_dir + right_vec * sin(_strafe_phase) * 0.34).normalized()
	weave_dir = _steer_around_obstacles(weave_dir)
	move_dir = move_dir.lerp(weave_dir, minf(1.0, delta * 9.0)).normalized()

	# 2. Continuous Krunker Slide-Hop / Bunny-Hop Physics!
	if is_on_floor():
		if _slide_timer <= 0.0:
			# Landed -> brief 0.11s slide-crouch then instant bunny-hop launch!
			_slide_timer = 0.11
			_play_anim("Slide")
		else:
			_slide_timer -= delta
			if _slide_timer <= 0.0:
				velocity.y = BHOP_JUMP_VEL
				_play_anim("Jump")
	else:
		velocity.y -= GRAVITY * delta
		_play_anim("Jump")

	var cur_horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target_horiz := move_dir * CLONE_SPEED
	cur_horiz = cur_horiz.lerp(target_horiz, minf(1.0, delta * 12.0))
	velocity.x = cur_horiz.x
	velocity.z = cur_horiz.z
	move_and_slide()

	if _model_root != null:
		var target_y := -0.22 if (is_on_floor() and _slide_timer > 0.0) else 0.0
		_model_root.position.y = lerpf(_model_root.position.y, target_y, minf(1.0, delta * 18.0))

	# 3. Smoothly face nearest enemy if visible/close, otherwise face movement direction!
	var look_dir := move_dir
	if _target_enemy != null and is_instance_valid(_target_enemy):
		var to_e := _target_enemy.global_position - global_position
		to_e.y = 0.0
		if to_e.length_squared() > 0.04:
			look_dir = to_e.normalized()
	if look_dir.length_squared() > 0.01:
		var target_yaw := atan2(-look_dir.x, -look_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 14.0))

	# 4. Convincing 0-Damage SMG Burst Shooting!
	_shot_cooldown -= delta
	if _shot_cooldown <= 0.0:
		_fire_harmless_decoy_shot()
		_burst_left -= 1
		if _burst_left <= 0:
			_burst_left = randi_range(3, 5)
			_shot_cooldown = randf_range(0.34, 0.62)
		else:
			_shot_cooldown = 0.082


func _refresh_tactical_navigation() -> void:
	var world := get_tree().current_scene
	if world == null:
		return
	var mode := str(NetworkManager.lobby_config.get("mode", "TCT"))
	_target_enemy = null
	var best_score := 9999.0

	if world.has_method("get_all_players"):
		var space := get_world_3d().direct_space_state
		var eye := global_position + Vector3(0, 1.45, 0)
		for p in world.get_all_players():
			if not is_instance_valid(p) or not p.is_alive or p.player_id == owner_id:
				continue
			if mode == "TCT" and p.team == owner_team:
				continue
			var d := global_position.distance_to(p.global_position)
			if d > 58.0:
				continue
			var q := PhysicsRayQueryParameters3D.create(eye, p.global_position + Vector3(0, 1.25, 0))
			q.collision_mask = 1
			q.collide_with_areas = false
			q.collide_with_bodies = true
			var blocked := not space.intersect_ray(q).is_empty()
			var score := d + (18.0 if blocked else 0.0)
			if score < best_score:
				best_score = score
				_target_enemy = p

	if _target_enemy != null:
		# Advance toward/flank around the enemy while keeping medium combat spacing!
		var to_e := _target_enemy.global_position - global_position
		var dist := to_e.length()
		if dist > 8.5:
			_goal_pos = _target_enemy.global_position
		else:
			var side := Vector3(-to_e.z, 0.0, to_e.x).normalized()
			_goal_pos = _target_enemy.global_position + side * (6.0 if sin(_strafe_phase) >= 0.0 else -6.0)
		_has_goal = true
	elif not _has_goal:
		_pick_next_waypoint()


func _pick_next_waypoint() -> void:
	var world := get_tree().current_scene
	if world != null and world.has_method("get_tactical_waypoints"):
		var wps: Array = world.get_tactical_waypoints()
		if not wps.is_empty():
			# Prefer waypoints roughly ahead of current rush direction
			var best_wp: Vector3 = wps[randi() % wps.size()]
			var best_dot := -2.0
			for _i in range(4):
				var cand: Vector3 = wps[randi() % wps.size()]
				var delta_v := cand - global_position
				delta_v.y = 0.0
				if delta_v.length() < 5.0:
					continue
				var d := move_dir.dot(delta_v.normalized())
				if d > best_dot:
					best_dot = d
					best_wp = cand
			_goal_pos = best_wp
			_has_goal = true


func _steer_around_obstacles(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.95, 0)
	var q_mid := PhysicsRayQueryParameters3D.create(origin, origin + dir * 2.5)
	q_mid.collision_mask = 1
	if space.intersect_ray(q_mid).is_empty():
		return dir
	for ang_deg in [42.0, -42.0, 82.0, -82.0, 135.0]:
		var cand := dir.rotated(Vector3.UP, deg_to_rad(ang_deg)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + cand * 2.6)
		q.collision_mask = 1
		if space.intersect_ray(q).is_empty():
			return cand
	return -dir


func _fire_harmless_decoy_shot() -> void:
	# Strictly 0 damage! Fires visible SMG tracer + muzzle flash + 3D audio to bait enemies.
	var muzzle_pos := global_position + Vector3(0, 1.26, 0) + (-global_transform.basis.z) * 0.55
	if _held_gun != null and _held_gun.is_inside_tree():
		muzzle_pos = _held_gun.global_position + (-_held_gun.global_transform.basis.z) * 0.34

	var aim_dir := -global_transform.basis.z
	if _target_enemy != null and is_instance_valid(_target_enemy):
		var target_chest := _target_enemy.global_position + Vector3(0, 1.22, 0)
		aim_dir = (target_chest - muzzle_pos).normalized()
	aim_dir = (aim_dir + Vector3(randfn(0.0, 0.032), randfn(0.0, 0.028), randfn(0.0, 0.032))).normalized()

	AudioManager.play_3d("smg", muzzle_pos, 0.07, 50.0, -3.5)
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = randf() * TAU
		_flash_timer = 0.042

	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().current_scene
	if root == null:
		return

	var space := get_world_3d().direct_space_state
	var end_pos := muzzle_pos + aim_dir * 65.0
	var q := PhysicsRayQueryParameters3D.create(muzzle_pos, end_pos)
	q.collision_mask = 1 | 4
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var res := space.intersect_ray(q)
	var hit_pos := end_pos
	var did_impact := false
	if not res.is_empty():
		hit_pos = res["position"]
		did_impact = true

	var dist := muzzle_pos.distance_to(hit_pos)
	if dist >= 0.6:
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.026, 0.026, dist)
		line.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.92, 0.45, 0.90)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		line.material_override = mat
		root.add_child(line)
		line.global_position = muzzle_pos.lerp(hit_pos, 0.5)
		line.look_at(hit_pos, Vector3.UP)
		var tw := line.create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.075)
		tw.tween_callback(line.queue_free)

	if did_impact:
		var spark := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3.ONE * 0.12
		spark.mesh = sbox
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_color = Color(1.0, 0.86, 0.35, 0.88)
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark.material_override = smat
		root.add_child(spark)
		spark.global_position = hit_pos
		var stw := spark.create_tween()
		stw.set_parallel(true)
		stw.tween_property(spark, "scale", Vector3.ONE * 2.1, 0.12)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.12)
		stw.chain().tween_callback(spark.queue_free)


func _spawn_vanish_poof() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.45
	sph.height = 0.90
	puff.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.98, 0.85, 0.20, 0.70)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material_override = mat
	root.add_child(puff)
	puff.global_position = global_position + Vector3(0, 0.95, 0)
	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.8, 0.25)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(puff.queue_free)


func _play_anim(anim_name: String) -> void:
	if _anim_player != null and _current_anim != anim_name and _anim_player.has_animation(anim_name):
		_anim_player.play(anim_name, 0.08)
		_current_anim = anim_name


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for c in node.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null
