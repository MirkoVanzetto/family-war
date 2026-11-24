extends CharacterBody3D

var owner_id: int = 0
var owner_team: int = 0
var move_dir: Vector3 = Vector3.FORWARD
var lifetime: float = 7.0
var _shoot_timer: float = 0.25
var _model_root: Node3D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1

	var cap := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	cap.shape = shape
	cap.position = Vector3(0, 0.85, 0)
	add_child(cap)

	var res := load("res://assets/models/characters/twins_towers.glb") as PackedScene
	if res != null:
		_model_root = res.instantiate()
		# Rotate 180 deg around Y so clone faces Godot -Z (FORWARD), never running backwards!
		_model_root.rotation.y = PI
		add_child(_model_root)
		_apply_hologram_tint(_model_root)
		var anim := _find_anim_player(_model_root)
		if anim != null and anim.has_animation("Run"):
			anim.play("Run")

	var hb := Area3D.new()
	hb.collision_layer = 4
	hb.collision_mask = 0
	hb.set_meta("is_decoy", true)
	hb.set_meta("owner_id", owner_id)
	var bshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 1.75, 0.55)
	bshape.shape = box
	bshape.position = Vector3(0, 0.9, 0)
	hb.add_child(bshape)
	add_child(hb)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0

	var flat := Vector3(move_dir.x, 0.0, move_dir.z).normalized()
	velocity.x = flat.x * 10.2
	velocity.z = flat.z * 10.2
	move_and_slide()

	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var n := col.get_normal()
			if absf(n.y) < 0.4:
				move_dir = move_dir.bounce(Vector3(n.x, 0, n.z)).normalized()
				break

	if flat.length_squared() > 0.01:
		look_at(global_position + flat, Vector3.UP)

	_shoot_timer -= delta
	if _shoot_timer <= 0.0:
		_shoot_timer = randf_range(0.16, 0.32)
		AudioManager.play_3d("smg", global_position + Vector3(0, 1.4, 0), 0.1, 30.0, -5.0)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


func _apply_hologram_tint(node: Node) -> void:
	if node is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.88, 0.25, 0.72)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.78, 0.18)
		mat.emission_energy_multiplier = 0.35
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override = mat
	for c in node.get_children():
		_apply_hologram_tint(c)
