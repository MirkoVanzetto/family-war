extends Node3D

var _weapon_holder: Node3D = null
var _weapon_node: Node3D = null
var _hands_root: Node3D = null
var _left_arm: Node3D = null
var _muzzle_flash: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null
var _flash_timer: float = 0.0

var _base_pos := Vector3(0.24, -0.23, -0.40)
var _ads_pos := Vector3(0.0, -0.155, -0.30)
var _recoil_offset: float = 0.0
var _recoil_pitch: float = 0.0
var _melee_swing: float = 0.0
var _reload_progress: float = 0.0
var _bob_phase: float = 0.0
var _sway_offset := Vector2.ZERO
var _current_weapon_id: String = ""
var _char_id: String = "baso"


func _ready() -> void:
	_weapon_holder = Node3D.new()
	add_child(_weapon_holder)

	# Build muzzle flash spark + light
	_muzzle_flash = MeshInstance3D.new()
	var prism := SphereMesh.new()
	prism.radius = 0.07
	prism.height = 0.22
	prism.radial_segments = 6
	prism.rings = 3
	_muzzle_flash.mesh = prism
	_muzzle_flash.rotation_degrees.x = 90.0
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.86, 0.35, 0.92)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.68, 0.18)
	fmat.emission_energy_multiplier = 4.5
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_flash.material_override = fmat
	_muzzle_flash.visible = false
	_weapon_holder.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	_muzzle_light.light_energy = 1.6
	_muzzle_light.omni_range = 4.5
	_muzzle_light.visible = false
	_weapon_holder.add_child(_muzzle_light)


func setup_character_style(cid: String) -> void:
	_char_id = cid
	_rebuild_first_person_hands()


func _rebuild_first_person_hands() -> void:
	if _hands_root != null:
		_hands_root.queue_free()
	_hands_root = Node3D.new()
	_weapon_holder.add_child(_hands_root)

	var ch := GameConfig.get_character(_char_id)
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = ch.get("skin_color", Color(0.76, 0.52, 0.38))
	skin_mat.roughness = 0.75

	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = ch.get("sleeve_color", Color(0.25, 0.26, 0.28))
	sleeve_mat.roughness = 0.80
	var bare_forearm := bool(ch.get("bare_forearm", false))

	# Right Hand + Forearm gripping pistol grip!
	var r_arm := Node3D.new()
	_hands_root.add_child(r_arm)
	var r_hand := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.068, 0.075, 0.088)
	r_hand.mesh = hbox
	r_hand.position = Vector3(0.012, -0.068, 0.035)
	r_hand.rotation_degrees = Vector3(18, 0, 0)
	r_hand.material_override = skin_mat
	r_arm.add_child(r_hand)

	var r_fore := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(0.082, 0.082, 0.28)
	r_fore.mesh = fbox
	r_fore.position = Vector3(0.065, -0.145, 0.175)
	r_fore.rotation_degrees = Vector3(24, -14, 0)
	r_fore.material_override = skin_mat if bare_forearm else sleeve_mat
	r_arm.add_child(r_fore)

	# Left Support Hand + Forearm gripping handguard (shown on two-handed rifles/SMGs/shotgun/bazooka!)
	_left_arm = Node3D.new()
	_hands_root.add_child(_left_arm)
	var l_hand := MeshInstance3D.new()
	var lhbox := BoxMesh.new()
	lhbox.size = Vector3(0.068, 0.068, 0.092)
	l_hand.mesh = lhbox
	l_hand.position = Vector3(-0.015, -0.025, -0.22)
	l_hand.material_override = skin_mat
	_left_arm.add_child(l_hand)

	var l_fore := MeshInstance3D.new()
	var lfbox := BoxMesh.new()
	lfbox.size = Vector3(0.080, 0.080, 0.30)
	l_fore.mesh = lfbox
	l_fore.position = Vector3(-0.115, -0.115, -0.075)
	l_fore.rotation_degrees = Vector3(20, 26, 0)
	l_fore.material_override = skin_mat if bare_forearm else sleeve_mat
	_left_arm.add_child(l_fore)

	_update_hand_layout()


func _update_hand_layout() -> void:
	if _left_arm == null or _current_weapon_id.is_empty():
		return
	var w := GameConfig.get_weapon(_current_weapon_id)
	_left_arm.visible = bool(w.get("two_handed", false))


func set_weapon(weapon_id: String) -> void:
	if _current_weapon_id == weapon_id and _weapon_node != null:
		return
	_current_weapon_id = weapon_id
	if _weapon_node != null:
		_weapon_node.queue_free()
		_weapon_node = null

	var w := GameConfig.get_weapon(weapon_id)
	var path: String = w.get("model_path", "")
	if not ResourceLoader.exists(path):
		return
	var res := load(path) as PackedScene
	if res == null:
		return
	_weapon_node = res.instantiate()
	var is_melee := bool(w.get("is_melee", false))
	_weapon_node.scale = Vector3.ONE * (0.95 if is_melee else 1.0)
	if is_melee:
		_weapon_node.position = Vector3(0.02, -0.04, -0.04)
		_weapon_node.rotation_degrees = Vector3(-18, 12, 6)
	_weapon_holder.add_child(_weapon_node)

	var mz := float(w.get("muzzle_z", -0.45))
	if _muzzle_flash != null:
		_muzzle_flash.position = Vector3(0.0, 0.042, mz)
		_muzzle_light.position = Vector3(0.0, 0.042, mz)
	_update_hand_layout()


func add_mouse_sway(rel: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - rel.x * 0.00018, -0.035, 0.035)
	_sway_offset.y = clampf(_sway_offset.y + rel.y * 0.00018, -0.035, 0.035)


func get_muzzle_global_position() -> Vector3:
	if _muzzle_flash != null and is_inside_tree():
		return _muzzle_flash.global_position
	return global_position + (-global_transform.basis.z) * 0.45


func trigger_fire_kick(amount: float, is_melee: bool) -> void:
	if is_melee:
		_melee_swing = 1.0
	else:
		_recoil_offset = minf(_recoil_offset + amount * 1.15, 0.14)
		_recoil_pitch = minf(_recoil_pitch + amount * 2.2, 0.28)
		_flash_timer = 0.045
		if _muzzle_flash != null:
			_muzzle_flash.visible = true
			_muzzle_flash.rotation.z = randf() * TAU
			_muzzle_light.visible = true


func update_viewmodel(delta: float, move_speed: float, on_floor: bool, is_sliding: bool, ads_alpha: float, is_reloading: bool) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _muzzle_flash != null:
			_muzzle_flash.visible = false
			_muzzle_light.visible = false

	_recoil_offset = lerpf(_recoil_offset, 0.0, minf(1.0, delta * 15.0))
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, minf(1.0, delta * 14.0))
	_melee_swing = maxf(0.0, _melee_swing - delta * 4.8)
	_reload_progress = lerpf(_reload_progress, 1.0 if is_reloading else 0.0, minf(1.0, delta * 11.0))
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(1.0, delta * 12.0))

	# Hide 3D sniper mesh when fully scoped in so the scope reticle view is crystal clear!
	var hide_for_scope := (_current_weapon_id == "sniper_hunter" and ads_alpha > 0.72)
	_weapon_holder.visible = not hide_for_scope

	if on_floor and move_speed > 0.8 and not is_sliding:
		_bob_phase += delta * clampf(move_speed * 1.45, 5.0, 12.5)
	else:
		_bob_phase += delta * 1.6

	var bob_amp := (0.011 if (on_floor and move_speed > 0.8) else 0.0018) * (1.0 - ads_alpha * 0.82)
	var bob_vec := Vector3(
		cos(_bob_phase * 0.5) * bob_amp + _sway_offset.x * (1.0 - ads_alpha * 0.65),
		absf(sin(_bob_phase)) * bob_amp * 0.9 + _sway_offset.y * (1.0 - ads_alpha * 0.65),
		0.0
	)
	var target_pos := _base_pos.lerp(_ads_pos, ads_alpha) + bob_vec
	target_pos.z += _recoil_offset
	target_pos.y -= _reload_progress * 0.18
	if _melee_swing > 0.0:
		var swing_arc := sin(_melee_swing * PI)
		target_pos.x -= swing_arc * 0.24
		target_pos.z -= swing_arc * 0.24

	position = position.lerp(target_pos, minf(1.0, delta * 20.0))

	var target_rot := Vector3.ZERO
	target_rot.x = _recoil_pitch - _reload_progress * 0.58
	target_rot.y = _sway_offset.x * 1.4
	target_rot.z = (-0.16 if is_sliding else 0.0) * (1.0 - ads_alpha) - _reload_progress * 0.25
	if _melee_swing > 0.0:
		var swing_arc := sin(_melee_swing * PI)
		target_rot.x -= swing_arc * 1.05
		target_rot.y += swing_arc * 0.92

	rotation = rotation.lerp(target_rot, minf(1.0, delta * 20.0))
