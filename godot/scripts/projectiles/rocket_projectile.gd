extends Node3D

var owner_id: int = 0
var owner_team: int = 0
var velocity: Vector3 = Vector3.ZERO
var damage: float = 118.0
var splash_radius: float = 5.4
var lifetime: float = 4.5
var _exploded: bool = false


func _ready() -> void:
	# Simple low-poly rocket mesh + glowing thruster tail
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.08
	cyl.height = 0.55
	cyl.radial_segments = 6
	body.mesh = cyl
	body.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.68, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.10)
	mat.emission_energy_multiplier = 1.5
	body.material_override = mat
	add_child(body)


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		_explode(global_position)
		return

	var space := get_world_3d().direct_space_state
	var next_pos := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next_pos)
	query.collision_mask = 1 | 4 # World + Hitbox
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit["collider"]
		if collider is Area3D and collider.has_meta("player_id") and int(collider.get_meta("player_id")) == owner_id:
			global_position = next_pos
			return
		_explode(hit["position"])
		return
	global_position = next_pos


func _explode(pos: Vector3) -> void:
	if _exploded:
		return
	_exploded = true
	AudioManager.play_3d("explosion", pos, 0.08, 65.0, 2.0)
	_spawn_explosion_fx(pos)

	if multiplayer.is_server() or NetworkManager.is_offline:
		var world := get_tree().current_scene
		if world != null and world.has_method("apply_explosion_damage"):
			world.apply_explosion_damage(pos, splash_radius, damage, owner_id, owner_team, "Bazooka")
	queue_free()


func _spawn_explosion_fx(pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var fx := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.6
	sph.height = 1.2
	sph.radial_segments = 8
	sph.rings = 4
	fx.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.48, 0.12, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.15)
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fx.material_override = mat
	root.add_child(fx)
	fx.global_position = pos

	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fx, "scale", Vector3.ONE * 7.5, 0.28).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.chain().tween_callback(fx.queue_free)
