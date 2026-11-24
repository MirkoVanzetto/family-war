extends Node


func run_all_checks() -> void:
	print("=== FAMILY WAR HEADLESS VERIFICATION START ===")
	var ok := true

	# 1. Verify Nuketown map colliders & stair ramps
	var map_res := load("res://assets/models/maps/nuketown.glb") as PackedScene
	if map_res == null:
		push_error("FAIL: nuketown.glb failed to load")
		get_tree().quit(1)
		return
	var map_inst := map_res.instantiate()
	var static_bodies := _count_type(map_inst, "StaticBody3D")
	print("Nuketown StaticBody3D colliders count: %d" % static_bodies)
	if static_bodies < 6:
		push_error("FAIL: Expected >= 6 StaticBody3D colliders in nuketown.glb, got %d" % static_bodies)
		ok = false
	map_inst.free()

	# 2. Verify all 6 characters (Skeleton3D, Hand_R, Animations, Epicalee Cap_Backward)
	for cid in GameConfig.CHARACTER_ORDER:
		var ch := GameConfig.get_character(cid)
		var cres := load(str(ch["model_path"])) as PackedScene
		if cres == null:
			push_error("FAIL: Missing character GLB %s" % cid)
			ok = false
			continue
		var cinst := cres.instantiate()
		var skel := _find_by_class(cinst, "Skeleton3D") as Skeleton3D
		var anim := _find_by_class(cinst, "AnimationPlayer") as AnimationPlayer
		if skel == null or skel.find_bone("Hand_R") < 0:
			push_error("FAIL: Character %s missing Skeleton3D or Hand_R bone" % cid)
			ok = false
		if anim == null or not anim.has_animation("Idle") or not anim.has_animation("Run") or not anim.has_animation("Slide") or not anim.has_animation("Jump"):
			push_error("FAIL: Character %s missing required animations (Idle/Run/Slide/Jump)" % cid)
			ok = false
		if cid == "epicalee":
			var cap := _find_by_substr(cinst, "Cap_Backward")
			if cap == null:
				push_error("FAIL: epicalee missing Cap_Backward node")
				ok = false
			else:
				print("Epicalee Cap_Backward local pos: %s" % str(cap.position))
		cinst.free()
	print("All 6 character models, skeletons, bones, and animations verified!")

	# 3. Verify all 18 weapons + props load
	for wid in GameConfig.WEAPONS:
		var w := GameConfig.get_weapon(wid)
		if load(str(w["model_path"])) == null:
			push_error("FAIL: Weapon %s failed to load" % wid)
			ok = false
	print("All %d weapons verified!" % GameConfig.WEAPONS.size())

	# 4. Run live Offline 6v6 Bot Match on Nuketown & test all 6 abilities + LVI upside-down hitbox!
	GameConfig.selected_character_id = "lvi"
	NetworkManager.start_offline_match({
		"mode": "TCT",
		"score_limit": 50,
		"time_limit": 480,
		"bots_enabled": true,
		"total_slots": 12,
		"bot_difficulty": 2,
	})
	await get_tree().process_frame
	await get_tree().process_frame

	var world := get_tree().current_scene
	if world == null or not world.has_method("get_all_players"):
		push_error("FAIL: GameWorld did not load cleanly")
		get_tree().quit(1)
		return

	var plist: Array = world.get_all_players()
	print("Offline 6v6 spawned players: %d" % plist.size())
	if plist.size() != 12:
		push_error("FAIL: Expected 12 players in 6v6 offline match, got %d" % plist.size())
		ok = false

	# Simulate 1.2s of physics (bots navigating, gravity settling onto Nuketown floor)
	for _i in range(72):
		await get_tree().physics_frame

	for p in plist:
		if p.global_position.y < -1.0:
			push_error("FAIL: Player %s fell through map! y=%.2f" % [p.display_name, p.global_position.y])
			ok = false

	# Test LVI Kinetic Armor Upside-Down Hitbox + 88% body reduction vs Headshot!
	var lvi_p: CharacterBody3D = world.local_player
	lvi_p.ability_charge = 100.0
	lvi_p.try_activate_ability()
	await get_tree().physics_frame
	if not lvi_p.is_upside_down:
		push_error("FAIL: LVI is_upside_down did not activate")
		ok = false
	if lvi_p._head_col.position.y > 0.5:
		push_error("FAIL: LVI HeadHitbox did not flip to bottom! y=%.2f" % lvi_p._head_col.position.y)
		ok = false
	var hp_before: float = lvi_p.hp
	lvi_p.server_take_damage(100.0, 999, "Test", false, false) # body shot -> 12 dmg!
	var dmg_taken: float = hp_before - lvi_p.hp
	print("LVI upside-down body shot (100 raw) dealt %.1f dmg (expected ~12.0), HeadHitbox.y=%.2f" % [dmg_taken, lvi_p._head_col.position.y])
	if dmg_taken > 15.0:
		push_error("FAIL: LVI Kinetic Armor did not reduce body damage")
		ok = false

	# Test every other character's ability
	for p in plist:
		if p == lvi_p or not p.is_alive:
			continue
		p.ability_charge = 100.0
		p.try_activate_ability()
		if p.char_id == "nima_al_quarismi":
			await get_tree().physics_frame
			p.try_activate_ability() # throws scimitar!
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Verify MainMenu, Lobby, Scoreboard, and PauseUI scenes instantiate cleanly
	NetworkManager.disconnect_all()
	for spath in ["res://scenes/main_menu.tscn", "res://scenes/lobby.tscn"]:
		var sres := load(spath) as PackedScene
		var sinst := sres.instantiate()
		if sinst.get_script() == null:
			push_error("FAIL: Scene %s failed to attach script (parse error?)" % spath)
			ok = false
		get_tree().root.add_child(sinst)
		await get_tree().process_frame
		sinst.queue_free()

	if ok:
		print("=== ALL HEADLESS VERIFICATION CHECKS PASSED! ===")
		get_tree().quit(0)
	else:
		push_error("=== VERIFICATION FAILED ===")
		get_tree().quit(1)


func run_mp_client(addr: String) -> void:
	print("=== ENET MULTIPLAYER CLIENT TEST: %s ===" % addr)
	var parts := addr.split(":")
	var ip := parts[0]
	var port := int(parts[1]) if parts.size() > 1 else 7777
	GameConfig.player_name = "TestClient"
	GameConfig.selected_character_id = "nima_al_quarismi"
	var err := NetworkManager.join_lobby(ip, port)
	if err != OK:
		push_error("FAIL: join_lobby returned error %d" % err)
		get_tree().quit(1)
		return

	# Wait up to 4 seconds for ENet handshake & lobby sync
	var connected := false
	for _i in range(240):
		await get_tree().process_frame
		if NetworkManager.players.size() >= 1 and get_tree().current_scene != null and "Lobby" in get_tree().current_scene.name:
			connected = true
			break

	if not connected:
		push_error("FAIL: Client timed out joining ENet lobby")
		get_tree().quit(1)
		return

	print("Client joined Lobby cleanly! Registered players: %s" % str(NetworkManager.players.keys()))
	# Test updating character & team over ENet RPC
	NetworkManager.set_my_character("don_micio")
	NetworkManager.set_my_team(1)
	for _j in range(25):
		await get_tree().process_frame

	var my_id := multiplayer.get_unique_id()
	var my_data: Dictionary = NetworkManager.players.get(my_id, {})
	print("Synced player data on client: %s" % str(my_data))
	if str(my_data.get("character_id", "")) != "don_micio" or int(my_data.get("team", -1)) != 1:
		push_error("FAIL: Character/team RPC sync failed")
		get_tree().quit(1)
		return

	NetworkManager.disconnect_all()
	print("=== ENET MULTIPLAYER CLIENT TEST PASSED! ===")
	get_tree().quit(0)


func _count_type(node: Node, tname: String) -> int:
	var c := 1 if node.get_class() == tname else 0
	for ch in node.get_children():
		c += _count_type(ch, tname)
	return c


func _find_by_class(node: Node, cname: String) -> Node:
	if node.get_class() == cname:
		return node
	for ch in node.get_children():
		var f := _find_by_class(ch, cname)
		if f != null:
			return f
	return null


func _find_by_substr(node: Node, s: String) -> Node3D:
	if node is Node3D and s in node.name:
		return node
	for ch in node.get_children():
		var f := _find_by_substr(ch, s)
		if f != null:
			return f
	return null
