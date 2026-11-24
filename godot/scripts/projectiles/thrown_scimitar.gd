extends Node3D

var owner_id: int = 0
var owner_team: int = 0
var velocity: Vector3 = Vector3.ZERO
var damage: float = 160.0
var lifetime: float = 1.0
var _hit_done: bool = false
var _mesh_root: Node3D = null


func _ready() -> void:
	var scene_res := load("res://assets/models/weapons/scimitar.glb") as PackedScene
	if scene_res != null:
		_mesh_root = scene_res.instantiate()
		_mesh_root.scale = Vector3.ONE * 1.45
		add_child(_mesh_root)


func _physics_process(delta: float) -> void:
	if _mesh_root != null:
		_mesh_root.rotate_x(18.0 * delta)
	if _hit_done:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	var space := get_world_3d().direct_space_state
	var next_pos := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next_pos)
	query.collision_mask = 1 | 4
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col is Area3D and col.has_meta("player_id"):
			var target_id := int(col.get_meta("player_id"))
			if target_id == owner_id:
				global_position = next_pos
				return
			if multiplayer.is_server() or NetworkManager.is_offline:
				var world := get_tree().current_scene
				if world != null and world.has_method("damage_player_by_id"):
					world.damage_player_by_id(target_id, damage, owner_id, owner_team, "Scimitarra Volante", true)
			AudioManager.play_3d("hitmarker", hit["position"], 0.05, 35.0)
			_hit_done = true
			queue_free()
			return
		# Stuck in wall briefly, then disappears on 1s recall
		_hit_done = true
		AudioManager.play_3d("melee", hit["position"], 0.08, 30.0)
		global_position = hit["position"]
		var tw := create_tween()
		tw.tween_interval(0.35)
		tw.tween_callback(queue_free)
		return
	global_position = next_pos
