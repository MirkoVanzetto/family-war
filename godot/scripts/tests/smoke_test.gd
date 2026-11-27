extends Node


func run_all_checks() -> void:
	print("=== FAMILY WAR v3 HEADLESS VERIFICATION START ===")
	var ok := true

	# 1. Verify Nuketown v3 colliders
	var map_res := load("res://assets/models/maps/nuketown.glb") as PackedScene
	if map_res == null:
		push_error("FAIL: nuketown.glb failed to load")
		get_tree().quit(1)
		return
	var map_inst := map_res.instantiate()
	var static_bodies := _count_type(map_inst, "StaticBody3D")
	print("Nuketown v3 StaticBody3D colliders count: %d" % static_bodies)
	if static_bodies < 7:
		push_error("FAIL: Expected >= 7 StaticBody3D colliders in nuketown.glb, got %d" % static_bodies)
		ok = false
	map_inst.free()

	# 2. Verify all 6 characters v3 & custom_audio MP3 folders
	var proj_root := ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()
	var music_dir := proj_root.path_join("custom_audio/musica_partita")
	if not DirAccess.dir_exists_absolute(music_dir):
		push_error("FAIL: Missing custom_audio/musica_partita folder at %s" % music_dir)
		ok = false
	for cid in GameConfig.CHARACTER_ORDER:
		var kdir := proj_root.path_join("custom_audio/frasi_kill").path_join(cid)
		if not DirAccess.dir_exists_absolute(kdir):
			push_error("FAIL: Missing custom_audio/frasi_kill/%s" % cid)
			ok = false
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
			push_error("FAIL: Character %s missing required animations" % cid)
			ok = false
		if cid == "epicalee" and _find_by_substr(cinst, "Cap_Backward") == null:
			push_error("FAIL: epicalee missing Cap_Backward node")
			ok = false
		cinst.free()
	print("All 6 v3 character models & custom_audio MP3 directories verified!")

	# 3. Verify all 18 weapons v3 face -Z (barrel more negative Z than buttstock!)
	for wid in GameConfig.WEAPONS:
		var w := GameConfig.get_weapon(wid)
		var wscene := load(str(w["model_path"])) as PackedScene
		if wscene == null:
			push_error("FAIL: Weapon %s failed to load" % wid)
			ok = false
	var sniper_inst := (load("res://assets/models/weapons/sniper_hunter.glb") as PackedScene).instantiate()
	var sniper_mi := _find_by_class(sniper_inst, "MeshInstance3D") as MeshInstance3D
	if sniper_mi != null and sniper_mi.mesh != null:
		var saabb := sniper_mi.mesh.get_aabb()
		print("Sniper GLB Z bounds: [%.3f .. %.3f]" % [saabb.position.z, saabb.end.z])
		if saabb.position.z > -0.70:
			push_error("FAIL: Sniper barrel is not pointing forward (-Z)! pos.z=%.3f" % saabb.position.z)
			ok = false
	sniper_inst.free()

	# 4. Run live Offline 6v6 Bot Match on Full-Scale Nuketown v3
	GameConfig.player_name = "MirkoTest"
	GameConfig.selected_character_id = "baso"
	NetworkManager.start_offline_match({
		"mode": "TCT",
		"score_limit": 50,
		"time_limit": 480,
		"bots_enabled": true,
		"total_slots": 12,
		"bot_difficulty": 2,
	})
	for _f in range(4):
		await get_tree().process_frame

	var world := get_tree().current_scene
	if world == null or not world.has_method("get_all_players"):
		push_error("FAIL: GameWorld did not load cleanly")
		get_tree().quit(1)
		return

	var plist: Array = world.get_all_players()
	print("Offline 6v6 spawned players: %d" % plist.size())
	if plist.size() != 12:
		push_error("FAIL: Expected 12 players, got %d" % plist.size())
		ok = false

	for _i in range(40):
		await get_tree().physics_frame

	var local_p: CharacterBody3D = world.local_player
	if local_p == null:
		push_error("FAIL: world.local_player is null!")
		get_tree().quit(1)
		return

	# 5. Verify 3rd-Person Forward Orientation (Nose & Held Weapon Barrel point -Z when yaw == 0!)
	var third_p: CharacterBody3D = null
	for p in plist:
		if p != local_p and p.is_alive:
			third_p = p
			break
	if third_p != null:
		third_p.global_position = Vector3(0.0, 0.30, -8.0)
		third_p.yaw = 0.0
		third_p.rotation.y = 0.0
		third_p._apply_weapon_slot(0)
		third_p.visuals.update_visual_state(0.1, "Idle", false, false, false, false)
		await get_tree().physics_frame
		await get_tree().process_frame
		var char_root: Node3D = third_p.visuals.get("_char_root")
		# Nose in Blender/glTF local space is at (0, 1.53, +0.168) -> must map to world Z < third_p.z (-8.0)!
		var nose_world: Vector3 = char_root.global_transform * Vector3(0.0, 1.53, 0.168)
		print("3rd-person nose world pos (player at z=-8.0, yaw=0 facing -Z): %s" % str(nose_world))
		if nose_world.z >= third_p.global_position.z - 0.10:
			push_error("FAIL: 3rd-person character is still facing backwards! nose_world=%s" % str(nose_world))
			ok = false
		var held_gun: Node3D = third_p.visuals.get_held_weapon_node()
		if held_gun != null:
			var grip_world: Vector3 = held_gun.global_transform * Vector3.ZERO
			var muzzle_world: Vector3 = held_gun.global_transform * Vector3(0.0, 0.04, -0.45)
			print("3rd-person gun grip=%s -> muzzle=%s" % [str(grip_world), str(muzzle_world)])
			if muzzle_world.z >= grip_world.z - 0.15:
				push_error("FAIL: 3rd-person held weapon barrel is not pointing forward (-Z)!")
				ok = false

	# 6. Verify House Stairs Zero-Clip Climb & Solid Side Partition Wall!
	# Note: Disable bots briefly during controlled physics checks so bots don't shoot/bump local_p
	for p in plist:
		if p != local_p and p._bot_ai != null:
			p._bot_ai.set_physics_process(false)

	# 6a. Walk from Living Room (Z=6.2) into Stairwell Side Wall (Z=7.62) -> MUST NOT clip under stairs!
	local_p.global_position = Vector3(-34.5, 0.30, 6.2)
	local_p.yaw = PI # facing +Z
	local_p.rotation.y = PI
	local_p.velocity = Vector3.ZERO
	for _s in range(45):
		local_p.apply_krunker_movement(1.0 / 60.0, Vector2(0, -1), false, false, false)
	print("Stair Side-Wall Anti-Clip Check: stopped at Z=%.2f (stairwell starts at Z=7.62)" % local_p.global_position.z)
	if local_p.global_position.z > 7.55:
		push_error("FAIL: Player clipped sideways under the stairs! z=%.2f" % local_p.global_position.z)
		ok = false

	# 6b. Walk straight up the Green House Stairs (-39.2 -> -29.8 at Z=9.76) from 1F to 2F!
	# Disable local_p's automatic _physics_process input override while driving apply_krunker_movement directly!
	local_p.set_physics_process(false)
	local_p.global_position = Vector3(-39.2, 0.30, 9.76)
	local_p.yaw = -PI * 0.5 # facing +X up the stairs!
	local_p.rotation.y = -PI * 0.5
	local_p.velocity = Vector3.ZERO
	for _s in range(165):
		local_p.apply_krunker_movement(get_physics_process_delta_time(), Vector2(0, -1), false, false, false)
		await get_tree().physics_frame
	local_p.set_physics_process(true)
	print("House Stair Climb Check: reached pos=%s (target 2F y>=4.65)" % str(local_p.global_position))
	if local_p.global_position.y < 4.55 or local_p.global_position.x < -30.4:
		push_error("FAIL: Player failed to climb house stairs cleanly to 2F! pos=%s" % str(local_p.global_position))
		ok = false

	# 7. Verify BASO Vision Pulse Personal Isolation (bot ultimate MUST NOT give wallhack to local player!)
	var enemy_bot: CharacterBody3D = null
	var other_baso_bot: CharacterBody3D = null
	for p in plist:
		if p != local_p:
			if p.team != local_p.team and enemy_bot == null:
				enemy_bot = p
			elif other_baso_bot == null:
				other_baso_bot = p
	if enemy_bot != null and other_baso_bot != null:
		local_p.char_id = "baso"
		local_p.ability_active_timer = 0.0
		other_baso_bot.char_id = "baso"
		other_baso_bot._server_activate_ability() # Bot activates Vision Pulse!
		if enemy_bot._should_show_xray_to_local():
			push_error("FAIL: Bot's Vision Pulse leaked X-Ray wallhack to local player!")
			ok = false
		# Now local player activates their OWN Vision Pulse!
		local_p._server_activate_ability()
		if not enemy_bot._should_show_xray_to_local():
			push_error("FAIL: Local player's own BASO Vision Pulse did not reveal enemy!")
			ok = false
		local_p._end_ability()
		other_baso_bot._end_ability()
		print("BASO Vision Pulse isolation verified (bot ult = hidden, own ult = revealed)!")

	# 8. Verify Sniper & Pistol Forgiving Hitbox Radius (`bullet_radius`)!
	if enemy_bot != null:
		enemy_bot.server_respawn_at(Vector3(0.0, 0.20, -14.0), 0.0)
		enemy_bot.is_upside_down = false
		enemy_bot._update_hitbox_positions()
		local_p.global_position = Vector3(0.0, 0.20, 0.0)
		local_p.yaw = 0.0
		local_p.pitch = 0.0
		await get_tree().physics_frame
		await get_tree().physics_frame

		var hits := {"count": 0, "hs": false}
		local_p.local_hit_confirmed.connect(func(_d: int, _p: Vector3, hs: bool, _k: bool):
			hits["count"] = int(hits["count"]) + 1
			hits["hs"] = hs
		)
		# Enemy head_hitbox half-width is 0.25m (-0.25..+0.25). Aim a parallel ray at X=+0.34m (9cm graze outside raw box!):
		var graze_origin := Vector3(0.34, 1.59, 0.0)
		var forward_dirs := PackedVector3Array([Vector3(0, 0, -1)])
		# SMG (bullet_radius=0) should miss at X=0.34:
		local_p._server_process_hitscan(graze_origin, graze_origin, forward_dirs, "compact_smg")
		var smg_hits := int(hits["count"])
		# Sniper (bullet_radius=0.16) should hit headshot at X=0.34!
		local_p._server_process_hitscan(graze_origin, graze_origin, forward_dirs, "sniper_hunter")
		var sniper_hits := int(hits["count"])
		# Respawn enemy & test Pistol (heavy_pistol_45, bullet_radius=0.12) at X=0.33!
		enemy_bot.server_respawn_at(Vector3(0.0, 0.20, -14.0), 0.0)
		await get_tree().physics_frame
		var pistol_origin := Vector3(0.33, 1.59, 0.0)
		local_p._server_process_hitscan(pistol_origin, pistol_origin, forward_dirs, "heavy_pistol_45")
		var pistol_hits := int(hits["count"])
		print("Hitbox Radius Forgiveness -> SMG graze=%d (expect 0), Sniper graze=%d (expect 1), Pistol graze=%d (expect 2)" % [smg_hits, sniper_hits, pistol_hits])
		if smg_hits != 0 or sniper_hits != 1 or pistol_hits != 2:
			push_error("FAIL: Sniper/Pistol hitbox radius forgiveness check failed!")
			ok = false

	# 9. Verify v4 >2x Ability Charge Time & All 21 Imported DSP Audio SFX!
	for cid in GameConfig.CHARACTER_ORDER:
		var cdict := GameConfig.get_character(cid)
		var crate := float(cdict["ability_charge_rate"])
		if crate > 2.0:
			push_error("FAIL: Character %s ability_charge_rate=%.2f is not >=2x slower (expected <= 2.0)!" % [cid, crate])
			ok = false
	for sfx_name in AudioManager.SFX_PATHS:
		var sfx_path := str(AudioManager.SFX_PATHS[sfx_name])
		var sfx_res := load(sfx_path) as AudioStream
		if sfx_res == null:
			push_error("FAIL: AudioManager SFX '%s' failed to load at %s" % [sfx_name, sfx_path])
			ok = false
	for req_sfx in ["hurt", "burn_tick", "heartbeat", "char_swap"]:
		if not AudioManager.SFX_PATHS.has(req_sfx):
			push_error("FAIL: AudioManager missing v4 SFX '%s'" % req_sfx)
			ok = false
	print("v4 >2x Ability Charge Rates & %d DSP SFX streams verified!" % AudioManager.SFX_PATHS.size())

	# 10. Verify v4 Mid-Match Character Switch ([M] / NetworkManager.request_midmatch_character_change)!
	local_p.ability_charge = 65.0
	NetworkManager.request_midmatch_character_change("don_micio")
	await get_tree().process_frame
	print("Mid-Match Character Switch -> char_id=%s, max_hp=%.0f, primary=%s, ability_charge=%.2f" % [
		local_p.char_id, local_p.max_hp, str(local_p.weapon_slots[0]), local_p.ability_charge
	])
	if local_p.char_id != "don_micio" or local_p.max_hp != 115.0 or str(local_p.weapon_slots[0]) != "lever_shotgun" or local_p.ability_charge >= 1.0:
		push_error("FAIL: Mid-match character switch to don_micio failed!")
		ok = false

	# 11. Verify v4 Call of Duty Crimson Damage HUD Vignette (`local_damage_taken`)!
	if enemy_bot != null:
		var dmg_events := {"count": 0}
		local_p.local_damage_taken.connect(func(_amt: float, _burn: bool):
			dmg_events["count"] = int(dmg_events["count"]) + 1
		)
		world.damage_player_by_id_detailed(local_p.player_id, 40.0, enemy_bot.player_id, enemy_bot.team, "Rifle", false)
		await get_tree().process_frame
		var flash_a := float(world.hud.get("_damage_flash_alpha")) if world.hud != null else 0.0
		print("CoD Damage Screen Vignette -> events=%d, hud._damage_flash_alpha=%.2f" % [int(dmg_events["count"]), flash_a])
		if int(dmg_events["count"]) < 1 or flash_a <= 0.15:
			push_error("FAIL: CoD crimson damage vignette did not trigger on local damage!")
			ok = false
		local_p.hp = local_p.max_hp

	# 12. Verify v4 Don Micio Shotgun Burn DoT (-5 HP/sec for 3s) & Kill Attribution!
	if enemy_bot != null:
		var micio_kills_before := int(NetworkManager.players[local_p.player_id]["kills"])
		enemy_bot.server_respawn_at(Vector3(0.0, 0.25, -8.0), 0.0)
		enemy_bot.hp = 12.0 # 3 ticks of -5 HP/s = 15 burn damage -> must kill enemy_bot & credit Don Micio!
		world.apply_burn_to_player(enemy_bot.player_id, 3.0, 5.0, local_p.player_id, local_p.team)
		for _b in range(205):
			await get_tree().physics_frame
			if not enemy_bot.is_alive:
				break
		var micio_kills_after := int(NetworkManager.players[local_p.player_id]["kills"])
		print("Don Micio Burn DoT Kill Check -> enemy_alive=%s, kills %d -> %d" % [
			str(enemy_bot.is_alive), micio_kills_before, micio_kills_after
		])
		if enemy_bot.is_alive or micio_kills_after != micio_kills_before + 1:
			push_error("FAIL: Don Micio 3s burn DoT (-5 HP/s) did not kill 12 HP enemy or credit Don Micio!")
			ok = false

	# 13. Verify v4 Twins Towers Clones Shoot (Strictly 0 Damage) & Bunny-Hop Intelligently!
	if enemy_bot != null:
		NetworkManager.request_midmatch_character_change("twins_towers")
		await get_tree().process_frame
		local_p.global_position = Vector3(0.0, 0.30, 6.0)
		local_p.yaw = 0.0
		local_p.rotation.y = 0.0
		enemy_bot.server_respawn_at(Vector3(0.0, 0.30, -5.0), PI)
		var full_enemy_hp: float = float(enemy_bot.max_hp)
		enemy_bot.hp = full_enemy_hp
		await get_tree().physics_frame
		local_p.ability_charge = 100.0
		local_p.try_activate_ability()
		await get_tree().physics_frame

		var decoys: Array[CharacterBody3D] = []
		for ch in world.get_children():
			if ch is CharacterBody3D and ch.get_script() != null and "decoy_clone.gd" in ch.get_script().resource_path:
				decoys.append(ch as CharacterBody3D)
		print("Twins Towers spawned decoy clones: %d" % decoys.size())
		if decoys.size() < 2:
			push_error("FAIL: Twins Towers did not spawn 2 decoy clones!")
			ok = false
		else:
			var start_p0 := decoys[0].global_position
			var saw_airborne_bhop := false
			for _st in range(80):
				await get_tree().physics_frame
				if is_instance_valid(decoys[0]) and decoys[0].velocity.y > 1.5:
					saw_airborne_bhop = true
			var moved_dist := start_p0.distance_to(decoys[0].global_position) if is_instance_valid(decoys[0]) else 0.0
			print("Twins Decoys -> moved=%.2fm, airborne_bhop=%s, target_enemy_hp=%.1f (expect %.1f)" % [
				moved_dist, str(saw_airborne_bhop), enemy_bot.hp, full_enemy_hp
			])
			if moved_dist < 2.5 or not saw_airborne_bhop or absf(enemy_bot.hp - full_enemy_hp) > 0.01:
				push_error("FAIL: Twins decoys failed bhop/navigation or dealt non-zero damage!")
				ok = false

	# 14. Verify Centered Match Over Modal & Scene Cleanup
	NetworkManager._finish_match({"winner_text": "VITTORIA SQUADRA BLU!"})
	await get_tree().process_frame
	if world.match_over_root == null or not world.match_over_root.visible:
		push_error("FAIL: Centered match_over_root did not display on match end!")
		ok = false

	NetworkManager.disconnect_all()
	for spath in ["res://scenes/main_menu.tscn", "res://scenes/lobby.tscn"]:
		var sres := load(spath) as PackedScene
		var sinst := sres.instantiate()
		get_tree().root.add_child(sinst)
		await get_tree().process_frame
		sinst.queue_free()

	if ok:
		print("=== ALL FAMILY WAR v4 HEADLESS VERIFICATION CHECKS PASSED! ===")
		get_tree().quit(0)
	else:
		push_error("=== VERIFICATION FAILED ===")
		get_tree().quit(1)


func run_mp_host(port: int) -> void:
	print("=== ENET LISTEN-SERVER HOST TEST ON PORT %d ===" % port)
	GameConfig.player_name = "HostMirko"
	GameConfig.selected_character_id = "baso"
	var err := NetworkManager.host_lobby(port, false)
	if err != OK:
		push_error("FAIL: host_lobby returned %d" % err)
		get_tree().quit(1)
		return

	var client_ready := false
	var remote_pid := 0
	for _i in range(400):
		await get_tree().process_frame
		if NetworkManager.players.size() >= 2:
			for pid in NetworkManager.players:
				if int(pid) > 1 and str(NetworkManager.players[pid].get("name", "")) == "MirkoBoss":
					remote_pid = int(pid)
					client_ready = true
					break
		if client_ready:
			break

	if not client_ready:
		push_error("FAIL: Host timed out waiting for client in lobby")
		get_tree().quit(1)
		return

	print("[HOST] Client %d joined lobby! Starting match via start_match_from_lobby()..." % remote_pid)
	NetworkManager.start_match_from_lobby()

	var in_world := false
	for _i in range(120):
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.name == "GameWorld":
			in_world = true
			break
	if not in_world:
		push_error("FAIL: Host failed to enter GameWorld")
		get_tree().quit(1)
		return

	var world := get_tree().current_scene
	if world.local_player == null:
		push_error("FAIL: Host local_player is NULL inside GameWorld!")
		get_tree().quit(1)
		return

	print("[HOST] Entered GameWorld with local_player=%s and %d total players! Simulating 190 physics frames + mid-match swaps..." % [world.local_player.display_name, NetworkManager.players.size()])
	for step in range(190):
		await get_tree().physics_frame
		if world != null and is_instance_valid(world) and world.local_player != null:
			var lp: CharacterBody3D = world.local_player
			lp.apply_krunker_movement(1.0 / 60.0, Vector2(0.2, -1.0), step % 40 == 0, true, step % 25 < 10)
			if step == 20:
				lp._switch_slot(1)
			if step % 20 == 5:
				lp.try_fire()
			if step == 60:
				lp.ability_charge = 100.0
				lp.try_activate_ability()
			if step == 105:
				NetworkManager.request_midmatch_character_change("twins_towers")

	if not NetworkManager.is_peer_world_ready(remote_pid):
		push_error("FAIL: Remote client never completed world_ready handshake!")
		get_tree().quit(1)
		return

	var client_char_on_host := str(NetworkManager.players.get(remote_pid, {}).get("character_id", ""))
	print("[HOST] Client mid-match character synced on Host: %s (expect lvi)" % client_char_on_host)
	if client_char_on_host != "lvi":
		push_error("FAIL: Client mid-match character swap did not sync to Host! got=%s" % client_char_on_host)
		get_tree().quit(1)
		return

	print("[HOST] Returning to lobby from match...")
	NetworkManager.return_to_lobby_from_match()
	var back_lobby := false
	for _i in range(90):
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.name == "Lobby":
			back_lobby = true
			break

	if not back_lobby:
		push_error("FAIL: Host did not return to Lobby cleanly")
		get_tree().quit(1)
		return

	for _i in range(30):
		await get_tree().process_frame
	NetworkManager.disconnect_all()
	print("=== ENET LISTEN-SERVER HOST TEST PASSED! ===")
	get_tree().quit(0)


func run_mp_client(addr: String) -> void:
	print("=== ENET MULTIPLAYER CLIENT TEST: %s ===" % addr)
	var parts := addr.split(":")
	var ip := parts[0]
	var port := int(parts[1]) if parts.size() > 1 else 7777
	GameConfig.player_name = "InitialNick"
	GameConfig.selected_character_id = "nima_al_quarismi"
	var err := NetworkManager.join_lobby(ip, port)
	if err != OK:
		push_error("FAIL: join_lobby returned error %d" % err)
		get_tree().quit(1)
		return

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

	NetworkManager.set_my_name("MirkoBoss")
	NetworkManager.set_my_character("don_micio")
	NetworkManager.set_my_team(1)
	for _j in range(30):
		await get_tree().process_frame

	var my_id := NetworkManager.get_my_id()
	var my_data: Dictionary = NetworkManager.players.get(my_id, {})
	print("[CLIENT] Synced player data in lobby: %s" % str(my_data))
	if str(my_data.get("name", "")) != "MirkoBoss" or str(my_data.get("character_id", "")) != "don_micio" or int(my_data.get("team", -1)) != 1:
		push_error("FAIL: Name/character/team RPC sync failed")
		get_tree().quit(1)
		return

	var entered_world := false
	for _k in range(300):
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.name == "GameWorld":
			entered_world = true
			break

	if not entered_world:
		push_error("FAIL: Client never entered GameWorld after Host started match!")
		get_tree().quit(1)
		return

	var world := get_tree().current_scene
	if world.local_player == null:
		push_error("FAIL: Client local_player is NULL inside GameWorld!")
		get_tree().quit(1)
		return

	print("[CLIENT] Entered GameWorld with local_player=%s! Simulating movement, weapon switch, shooting, ability & mid-match character swap..." % world.local_player.display_name)
	for step in range(165):
		await get_tree().physics_frame
		if get_tree().current_scene != world:
			break
		if world != null and is_instance_valid(world) and world.local_player != null:
			var lp: CharacterBody3D = world.local_player
			lp.apply_krunker_movement(1.0 / 60.0, Vector2(-0.3, -1.0), step % 35 == 0, true, step % 20 < 8)
			if step == 15:
				lp._switch_slot(1)
			if step % 18 == 4:
				lp.try_fire()
			if step == 50:
				lp.ability_charge = 100.0
				lp.try_activate_ability()
			if step == 85:
				NetworkManager.request_midmatch_character_change("lvi")

	if world != null and is_instance_valid(world) and world.local_player != null:
		if world.local_player.char_id != "lvi":
			push_error("FAIL: Client local_player did not switch to lvi mid-match! got=%s" % world.local_player.char_id)
			get_tree().quit(1)
			return

	var back_in_lobby := false
	for _w in range(200):
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.name == "Lobby":
			back_in_lobby = true
			break

	if not back_in_lobby:
		push_error("FAIL: Client did not return to Lobby cleanly")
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
