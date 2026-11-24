extends Node3D

var _char_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _hand_attach: BoneAttachment3D = null
var _held_weapon_node: Node3D = null
var _carpet_node: Node3D = null
var _cat_node: Node3D = null
var _cap_node: Node3D = null
var _armor_aura: MeshInstance3D = null
var _nametag: Label3D = null
var _xray_marker: MeshInstance3D = null

var _char_id: String = ""
var _weapon_id: String = ""
var _current_anim: String = ""


func setup(char_id: String, display_name: String, team: int, is_local_player: bool) -> void:
	_char_id = char_id
	for c in get_children():
		c.queue_free()

	var c_data := GameConfig.get_character(char_id)
	var model_path: String = c_data["model_path"]
	if ResourceLoader.exists(model_path):
		var res := load(model_path) as PackedScene
		if res != null:
			_char_root = res.instantiate()
			add_child(_char_root)
			_skeleton = _find_skeleton(_char_root)
			_anim_player = _find_anim_player(_char_root)
			_cap_node = _find_node_by_name(_char_root, "Cap_Backward")

			if _skeleton != null:
				_hand_attach = BoneAttachment3D.new()
				_hand_attach.bone_name = "Hand_R"
				_skeleton.add_child(_hand_attach)

			if is_local_player:
				# Hide 3rd person mesh from local first-person camera while keeping shadow or hiding completely
				_set_local_visibility(_char_root, false)

	# NIMA Flying Carpet under feet
	if char_id == "nima_al_quarismi" and ResourceLoader.exists("res://assets/models/weapons/flying_carpet.glb"):
		var cres := load("res://assets/models/weapons/flying_carpet.glb") as PackedScene
		if cres != null:
			_carpet_node = cres.instantiate()
			_carpet_node.position = Vector3(0, 0.05, 0)
			_carpet_node.visible = false
			add_child(_carpet_node)

	# EPICALEE tuxedo cat companion beside him (visible for 3rd person & lobby/idle charm!)
	if char_id == "epicalee" and not is_local_player and ResourceLoader.exists("res://assets/models/weapons/cat_pet.glb"):
		var cat_res := load("res://assets/models/weapons/cat_pet.glb") as PackedScene
		if cat_res != null:
			_cat_node = cat_res.instantiate()
			_cat_node.position = Vector3(-0.65, 0.0, 0.15)
			add_child(_cat_node)

	# LVI Kinetic Armor translucent shell
	if char_id == "lvi" and not is_local_player:
		_armor_aura = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.56
		cyl.bottom_radius = 0.56
		cyl.height = 1.65
		cyl.radial_segments = 8
		_armor_aura.mesh = cyl
		_armor_aura.position = Vector3(0, 0.95, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.65, 1.0, 0.25)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.72, 1.0)
		mat.emission_energy_multiplier = 1.2
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_armor_aura.material_override = mat
		_armor_aura.visible = false
		add_child(_armor_aura)

	if not is_local_player:
		# Floating Team Nametag
		_nametag = Label3D.new()
		_nametag.text = display_name
		_nametag.position = Vector3(0, 2.08, 0)
		_nametag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_nametag.font_size = 38
		_nametag.outline_size = 8
		_nametag.pixel_size = 0.0045
		update_team_label(team)
		add_child(_nametag)

		# Vision Pulse X-Ray Marker (hidden unless local team activated Vision Pulse)
		_xray_marker = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.70, 1.72, 0.55)
		_xray_marker.mesh = box
		_xray_marker.position = Vector3(0, 0.92, 0)
		var xmat := StandardMaterial3D.new()
		xmat.albedo_color = Color(1.0, 0.18, 0.15, 0.42)
		xmat.emission_enabled = true
		xmat.emission = Color(1.0, 0.22, 0.16)
		xmat.emission_energy_multiplier = 2.2
		xmat.no_depth_test = true
		xmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_xray_marker.material_override = xmat
		_xray_marker.visible = false
		add_child(_xray_marker)


func update_team_label(team: int) -> void:
	if _nametag == null:
		return
	var mode: String = str(NetworkManager.lobby_config.get("mode", "TCT"))
	if mode == "FFA":
		_nametag.modulate = Color(1.0, 0.48, 0.25)
	elif team == 0:
		_nametag.modulate = Color(0.32, 0.72, 1.0)
	else:
		_nametag.modulate = Color(1.0, 0.30, 0.28)


func set_equipped_weapon(weapon_id: String, is_local_player: bool) -> void:
	if is_local_player or _hand_attach == null:
		return
	if _weapon_id == weapon_id and _held_weapon_node != null:
		return
	_weapon_id = weapon_id
	if _held_weapon_node != null:
		_held_weapon_node.queue_free()
		_held_weapon_node = null

	var w := GameConfig.get_weapon(weapon_id)
	var path: String = w.get("model_path", "")
	if not ResourceLoader.exists(path):
		return
	var res := load(path) as PackedScene
	if res == null:
		return
	_held_weapon_node = res.instantiate()
	_held_weapon_node.position = Vector3(0.0, 0.08, -0.05)
	_held_weapon_node.rotation_degrees = Vector3(-85, 0, 0)
	_hand_attach.add_child(_held_weapon_node)


func update_visual_state(delta: float, anim_state: String, upside_down: bool, carpet_on: bool, cap_off: bool, xray_revealed: bool) -> void:
	if _anim_player != null and _current_anim != anim_state:
		if _anim_player.has_animation(anim_state):
			_anim_player.play(anim_state, 0.12)
			_current_anim = anim_state

	# LVI Upside-Down flip!
	if _char_root != null:
		var target_rz := PI if upside_down else 0.0
		var target_y := 1.78 if upside_down else 0.0
		_char_root.rotation.z = lerpf(_char_root.rotation.z, target_rz, minf(1.0, delta * 14.0))
		_char_root.position.y = lerpf(_char_root.position.y, target_y, minf(1.0, delta * 14.0))

	if _armor_aura != null:
		_armor_aura.visible = upside_down

	if _nametag != null:
		_nametag.position.y = 2.08

	if _carpet_node != null:
		_carpet_node.visible = carpet_on
		if carpet_on:
			_carpet_node.position.y = 0.04 + sin(Time.get_ticks_msec() * 0.008) * 0.05

	if _cap_node != null:
		_cap_node.visible = not cap_off

	if _xray_marker != null:
		_xray_marker.visible = xray_revealed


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
		var f := _find_anim_player(c)
		if f != null:
			return f
	return null


func _find_node_by_name(node: Node, target_name: String) -> Node3D:
	if node is Node3D and target_name in node.name:
		return node
	for c in node.get_children():
		var f := _find_node_by_name(c, target_name)
		if f != null:
			return f
	return null


func _set_local_visibility(node: Node, visible_flag: bool) -> void:
	if node is VisualInstance3D:
		node.visible = visible_flag
	for c in node.get_children():
		_set_local_visibility(c, visible_flag)
