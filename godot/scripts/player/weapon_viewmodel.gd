extends Node3D

var _weapon_node: Node3D = null
var _base_pos := Vector3(0.28, -0.25, -0.42)
var _ads_pos := Vector3(0.0, -0.17, -0.34)
var _recoil_offset: float = 0.0
var _melee_swing: float = 0.0
var _reload_progress: float = 0.0
var _bob_phase: float = 0.0
var _current_weapon_id: String = ""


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
	_weapon_node.scale = Vector3.ONE * (0.95 if bool(w.get("is_melee", false)) else 1.0)
	if bool(w.get("is_melee", false)):
		_weapon_node.rotation_degrees = Vector3(-15, 10, 8)
	add_child(_weapon_node)


func trigger_fire_kick(amount: float, is_melee: bool) -> void:
	if is_melee:
		_melee_swing = 1.0
	else:
		_recoil_offset = minf(_recoil_offset + amount, 0.14)


func update_viewmodel(delta: float, move_speed: float, on_floor: bool, is_sliding: bool, ads_alpha: float, is_reloading: bool) -> void:
	_recoil_offset = lerpf(_recoil_offset, 0.0, minf(1.0, delta * 14.0))
	_melee_swing = maxf(0.0, _melee_swing - delta * 4.5)
	_reload_progress = lerpf(_reload_progress, 1.0 if is_reloading else 0.0, minf(1.0, delta * 10.0))

	if on_floor and move_speed > 1.2 and not is_sliding:
		_bob_phase += delta * clampf(move_speed * 1.15, 5.0, 14.0)
	else:
		_bob_phase += delta * 1.5

	var bob_amp := (0.014 if (on_floor and move_speed > 1.2) else 0.002) * (1.0 - ads_alpha * 0.75)
	var bob_vec := Vector3(
		cos(_bob_phase * 0.5) * bob_amp,
		absf(sin(_bob_phase)) * bob_amp * 0.9,
		0.0
	)
	var target_pos := _base_pos.lerp(_ads_pos, ads_alpha) + bob_vec
	target_pos.z += _recoil_offset * 0.9
	target_pos.y -= _reload_progress * 0.18
	if _melee_swing > 0.0:
		var swing_arc := sin(_melee_swing * PI)
		target_pos.x -= swing_arc * 0.24
		target_pos.z -= swing_arc * 0.22

	position = position.lerp(target_pos, minf(1.0, delta * 18.0))

	var target_rot := Vector3.ZERO
	target_rot.x = _recoil_offset * 1.8 - _reload_progress * 0.55
	target_rot.z = (-0.18 if is_sliding else 0.0) * (1.0 - ads_alpha)
	if _melee_swing > 0.0:
		var swing_arc := sin(_melee_swing * PI)
		target_rot.x -= swing_arc * 0.95
		target_rot.y += swing_arc * 0.85

	rotation = rotation.lerp(target_rot, minf(1.0, delta * 18.0))
