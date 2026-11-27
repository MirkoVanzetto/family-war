extends Node3D

var _char_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _hand_attach: BoneAttachment3D = null
var _left_hand_attach: BoneAttachment3D = null
var _held_weapon_node: Node3D = null
var _phone_node: Node3D = null
var _carpet_node: Node3D = null
var _cat_node: Node3D = null
var _cap_node: Node3D = null
var _armor_aura: MeshInstance3D = null
var _nametag: Label3D = null
var _hp_bar_bg: MeshInstance3D = null
var _hp_bar_fill: MeshInstance3D = null
var _xray_marker: MeshInstance3D = null
var _burn_fx: Node3D = null

var _char_id: String = ""
var _weapon_id: String = ""
var _current_anim: String = ""
var _flip_rz: float = 0.0
var _force_hide_overhead: bool = false


func setup(char_id: String, display_name: String, team: int, is_local_player: bool) -> void:
	_char_id = char_id
	_weapon_id = ""
	_current_anim = ""
	_held_weapon_node = null
	_hand_attach = null
	_left_hand_attach = null
	_phone_node = null
	_carpet_node = null
	_cat_node = null
	_cap_node = null
	_armor_aura = null
	_burn_fx = null
	for c in get_children():
		c.queue_free()

	var c_data := GameConfig.get_character(char_id)
	var model_path: String = c_data["model_path"]
	if ResourceLoader.exists(model_path):
		var res := load(model_path) as PackedScene
		if res != null:
			_char_root = res.instantiate()
			# Rotate 180 deg around Y so Blender -Y (+Z in glTF) faces Godot -Z (FORWARD)!
			_char_root.transform.basis = Basis(Vector3.UP, PI)
			add_child(_char_root)
			_skeleton = _find_skeleton(_char_root)
			_anim_player = _find_anim_player(_char_root)
			_cap_node = _find_node_by_name(_char_root, "Cap_Backward")

			if _skeleton != null:
				_hand_attach = BoneAttachment3D.new()
				_hand_attach.bone_name = "Hand_R"
				_skeleton.add_child(_hand_attach)

				if char_id == "epicalee" and not is_local_player and _skeleton.find_bone("Forearm_L") >= 0:
					_left_hand_attach = BoneAttachment3D.new()
					_left_hand_attach.bone_name = "Forearm_L"
					_skeleton.add_child(_left_hand_attach)
					if ResourceLoader.exists("res://assets/models/weapons/smartphone.glb"):
						var pres := load("res://assets/models/weapons/smartphone.glb") as PackedScene
						if pres != null:
							_phone_node = pres.instantiate()
							_phone_node.position = Vector3(-0.02, 0.22, -0.05)
							_phone_node.rotation_degrees = Vector3(65, 0, 0)
							_left_hand_attach.add_child(_phone_node)

			if is_local_player:
				_set_local_visibility(_char_root, false)

	# NIMA Flying Carpet (faces -Z natively)
	if char_id == "nima_al_quarismi" and ResourceLoader.exists("res://assets/models/weapons/flying_carpet.glb"):
		var cres := load("res://assets/models/weapons/flying_carpet.glb") as PackedScene
		if cres != null:
			_carpet_node = cres.instantiate()
			_carpet_node.position = Vector3(0, 0.04, 0)
			_carpet_node.visible = false
			add_child(_carpet_node)

	# EPICALEE Tuxedo Cat companion (faces -Z forward alongside player!)
	if char_id == "epicalee" and not is_local_player and ResourceLoader.exists("res://assets/models/weapons/cat_pet.glb"):
		var cat_res := load("res://assets/models/weapons/cat_pet.glb") as PackedScene
		if cat_res != null:
			_cat_node = cat_res.instantiate()
			_cat_node.position = Vector3(0.56, 0.0, -0.08)
			add_child(_cat_node)

	# LVI Kinetic Armor translucent shell
	if char_id == "lvi" and not is_local_player:
		_armor_aura = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.56
		cyl.bottom_radius = 0.56
		cyl.height = 1.68
		cyl.radial_segments = 10
		_armor_aura.mesh = cyl
		_armor_aura.position = Vector3(0, 0.95, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.68, 1.0, 0.25)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.72, 1.0)
		mat.emission_energy_multiplier = 1.3
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_armor_aura.material_override = mat
		_armor_aura.visible = false
		add_child(_armor_aura)

	if not is_local_player:
		_nametag = Label3D.new()
		_nametag.text = display_name
		_nametag.position = Vector3(0, 2.22, 0)
		_nametag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_nametag.font_size = 42
		_nametag.outline_size = 10
		_nametag.pixel_size = 0.0046
		add_child(_nametag)

		_hp_bar_bg = MeshInstance3D.new()
		var bg_quad := QuadMesh.new()
		bg_quad.size = Vector2(0.86, 0.10)
		_hp_bar_bg.mesh = bg_quad
		_hp_bar_bg.position = Vector3(0, 2.02, 0)
		var bg_mat := StandardMaterial3D.new()
		bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bg_mat.albedo_color = Color(0.08, 0.09, 0.11, 0.85)
		bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bg_mat.billboard_keep_scale = true
		_hp_bar_bg.material_override = bg_mat
		add_child(_hp_bar_bg)

		_hp_bar_fill = MeshInstance3D.new()
		var fill_quad := QuadMesh.new()
		fill_quad.size = Vector2(0.82, 0.068)
		_hp_bar_fill.mesh = fill_quad
		_hp_bar_fill.position = Vector3(0, 2.02, 0.005)
		var fill_mat := StandardMaterial3D.new()
		fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fill_mat.albedo_color = Color(1.0, 0.26, 0.24)
		fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fill_mat.billboard_keep_scale = true
		_hp_bar_fill.material_override = fill_mat
		add_child(_hp_bar_fill)

		update_team_label(team)

		# Personal BASO Vision Pulse X-Ray Silhouette
		_xray_marker = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.70, 1.76, 0.54)
		_xray_marker.mesh = box
		_xray_marker.position = Vector3(0, 0.92, 0)
		var xmat := StandardMaterial3D.new()
		xmat.albedo_color = Color(1.0, 0.16, 0.14, 0.48)
		xmat.emission_enabled = true
		xmat.emission = Color(1.0, 0.22, 0.16)
		xmat.emission_energy_multiplier = 2.6
		xmat.no_depth_test = true
		xmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_xray_marker.material_override = xmat
		_xray_marker.visible = false
		add_child(_xray_marker)

		# 3D Incendiary Burn Flames (Don Micio Winchester DoT)
		_burn_fx = Node3D.new()
		_burn_fx.visible = false
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(1.0, 0.44, 0.08, 0.78)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		for fl_pos in [Vector3(-0.18, 0.85, 0.14), Vector3(0.18, 1.05, -0.12), Vector3(0.0, 1.25, 0.16)]:
			var cone_mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02
			cm.bottom_radius = 0.16
			cm.height = 0.52
			cm.radial_segments = 6
			cone_mi.mesh = cm
			cone_mi.position = fl_pos
			cone_mi.material_override = fmat
			_burn_fx.add_child(cone_mi)
		add_child(_burn_fx)


func update_team_label(team: int) -> void:
	if _nametag == null:
		return
	var col := Color(0.32, 0.80, 1.0) if team == 0 else Color(1.0, 0.28, 0.26)
	_nametag.modulate = col
	if _hp_bar_fill != null and _hp_bar_fill.material_override is StandardMaterial3D:
		(_hp_bar_fill.material_override as StandardMaterial3D).albedo_color = col


func set_overhead_visible(flag: bool) -> void:
	_force_hide_overhead = not flag
	if _nametag != null:
		_nametag.visible = flag
	if _hp_bar_bg != null:
		_hp_bar_bg.visible = flag
	if _hp_bar_fill != null:
		_hp_bar_fill.visible = flag


func update_overhead_hp(hp_ratio: float, is_enemy: bool = true, show_tag: bool = true) -> void:
	if _hp_bar_fill == null:
		return
	var r := clampf(hp_ratio, 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(0.001, r)
	var col := Color(1.0, 0.24, 0.22) if is_enemy else Color(0.30, 0.84, 1.0)
	if _nametag != null:
		_nametag.modulate = col
	if _hp_bar_fill.material_override is StandardMaterial3D:
		(_hp_bar_fill.material_override as StandardMaterial3D).albedo_color = col
	var vis := (not _force_hide_overhead) and show_tag
	if _nametag != null:
		_nametag.visible = vis
	if _hp_bar_bg != null:
		_hp_bar_bg.visible = vis
	_hp_bar_fill.visible = vis


func get_held_weapon_node() -> Node3D:
	return _held_weapon_node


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
	var is_two := bool(w.get("two_handed", false))
	var is_melee := bool(w.get("is_melee", false))
	_held_weapon_node.scale = Vector3.ONE * (1.22 if is_two else 1.12)
	_held_weapon_node.position = Vector3(0.0, 0.05, 0.03)
	# Compensates for forearm ~58 deg forward bend so held firearm aims horizontally forward (-Z)!
	_held_weapon_node.rotation_degrees = Vector3(-25.0 if is_melee else 32.0, 0.0, 0.0)
	_hand_attach.add_child(_held_weapon_node)


func update_visual_state(delta: float, anim_state: String, upside_down: bool, carpet_on: bool, cap_off: bool, xray_revealed: bool, burning: bool = false) -> void:
	if _anim_player != null and _current_anim != anim_state:
		if _anim_player.has_animation(anim_state):
			_anim_player.play(anim_state, 0.12)
			_current_anim = anim_state

	if _char_root != null:
		var target_rz := PI if upside_down else 0.0
		var target_y := 1.80 if upside_down else 0.0
		_flip_rz = lerpf(_flip_rz, target_rz, minf(1.0, delta * 14.0))
		_char_root.transform.basis = Basis(Vector3.UP, PI) * Basis(Vector3.BACK, _flip_rz)
		_char_root.position.y = lerpf(_char_root.position.y, target_y, minf(1.0, delta * 14.0))

	if _armor_aura != null:
		_armor_aura.visible = upside_down

	if _carpet_node != null:
		_carpet_node.visible = carpet_on
		if carpet_on:
			_carpet_node.position.y = 0.04 + sin(Time.get_ticks_msec() * 0.008) * 0.05

	if _cap_node != null:
		_cap_node.visible = not cap_off

	if _xray_marker != null:
		_xray_marker.visible = xray_revealed

	if _burn_fx != null:
		_burn_fx.visible = burning
		if burning:
			var t := Time.get_ticks_msec() * 0.018
			_burn_fx.rotation.y = t * 0.35
			_burn_fx.scale = Vector3(1.0 + sin(t * 1.7) * 0.14, 1.0 + cos(t * 2.3) * 0.22, 1.0 + sin(t * 1.9) * 0.14)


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
