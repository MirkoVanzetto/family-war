extends Node

signal lobby_updated
signal connection_status_changed(status_text: String, is_error: bool)
signal match_started
signal match_ended(winner_info: Dictionary)
signal killfeed_event(killer_id: int, killer_char_id: String, killer_name: String, killer_team: int, victim_name: String, victim_team: int, weapon_name: String, is_headshot: bool)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 16

var is_offline: bool = false
var is_dedicated_server: bool = false
var host_port: int = DEFAULT_PORT

# Match & Lobby Config (authoritative on host/server)
var lobby_config: Dictionary = {
	"mode": "TCT", # "TCT" or "FFA"
	"map": "nuketown",
	"score_limit": 50,
	"time_limit": 480,
	"bots_enabled": true,
	"total_slots": 12,
	"bot_difficulty": 1,
}

# peer_id (int) -> {id, name, character_id, team, kills, deaths, score, is_bot}
var players: Dictionary = {}
var ready_peers: Dictionary = {} # peer_id (int) -> bool (true once GameWorld._ready finished on that peer)
var match_active: bool = false
var team_scores: Array = [0, 0]
var match_time_remaining: float = 480.0
var _pending_scene_path: String = ""


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	call_deferred("_check_cmdline_server")


func get_my_id() -> int:
	if is_offline or multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return 1
	return multiplayer.get_unique_id()


func is_server_authority() -> bool:
	if is_offline or multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	return multiplayer.is_server()


func can_send_to_server() -> bool:
	if is_offline or multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	if multiplayer.is_server():
		return false
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_peer_world_ready(peer_id: int) -> bool:
	if is_offline or peer_id <= 1 or not is_server_authority():
		return false
	if not bool(ready_peers.get(peer_id, false)):
		return false
	return multiplayer.get_peers().has(peer_id)


func get_ready_remote_peers(exclude_id: int = 0) -> Array[int]:
	var out: Array[int] = []
	if is_offline or not is_server_authority():
		return out
	for pid in multiplayer.get_peers():
		var p_int := int(pid)
		if p_int > 1 and p_int != exclude_id and bool(ready_peers.get(p_int, false)):
			out.append(p_int)
	return out


func change_scene_safe(scene_path: String) -> void:
	_pending_scene_path = scene_path
	call_deferred("_apply_pending_scene")


func _apply_pending_scene() -> void:
	if _pending_scene_path.is_empty():
		return
	var target := _pending_scene_path
	_pending_scene_path = ""
	get_tree().change_scene_to_file(target)


func _normalize_players_dict(src: Dictionary) -> Dictionary:
	var norm: Dictionary = {}
	for k in src:
		var ik := int(k)
		var entry: Dictionary = (src[k] as Dictionary).duplicate(true)
		entry["id"] = ik
		norm[ik] = entry
	return norm


func _check_cmdline_server() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var run_server := false
	var run_verify := false
	var run_mp_host := false
	var verify_mp_addr := ""
	var port := DEFAULT_PORT
	for a in args:
		if a == "--server":
			run_server = true
		elif a == "--verify":
			run_verify = true
		elif a == "--verify-mp-host":
			run_mp_host = true
		elif a.begins_with("--verify-mp-client="):
			verify_mp_addr = a.substr(19)
		elif a.begins_with("--port="):
			port = clampi(int(a.substr(7)), 1024, 65535)
	if run_verify:
		var t := Node.new()
		t.set_script(load("res://scripts/tests/smoke_test.gd"))
		add_child(t)
		t.call_deferred("run_all_checks")
		return
	if run_mp_host:
		var t := Node.new()
		t.set_script(load("res://scripts/tests/smoke_test.gd"))
		add_child(t)
		t.call_deferred("run_mp_host", port)
		return
	if not verify_mp_addr.is_empty():
		var t := Node.new()
		t.set_script(load("res://scripts/tests/smoke_test.gd"))
		add_child(t)
		t.call_deferred("run_mp_client", verify_mp_addr)
		return
	if run_server:
		is_dedicated_server = true
		host_lobby(port, true)


func get_local_ips() -> Dictionary:
	var tailscale: Array[String] = []
	var lan: Array[String] = []
	var other: Array[String] = []
	for addr in IP.get_local_addresses():
		if ":" in addr or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		var parts := addr.split(".")
		if parts.size() != 4:
			continue
		var a := int(parts[0])
		var b := int(parts[1])
		if a == 100 and b >= 64 and b <= 127:
			tailscale.append(addr)
		elif a == 192 and b == 168:
			lan.append(addr)
		elif a == 10 or (a == 172 and b >= 16 and b <= 31):
			lan.append(addr)
		else:
			other.append(addr)
	return {
		"tailscale": tailscale,
		"lan": lan,
		"other": other,
	}


func start_offline_match(custom_config: Dictionary = {}) -> void:
	disconnect_all()
	is_offline = true
	is_dedicated_server = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for k in custom_config:
		lobby_config[k] = custom_config[k]

	players.clear()
	ready_peers.clear()
	players[1] = {
		"id": 1,
		"name": GameConfig.player_name,
		"character_id": GameConfig.selected_character_id,
		"team": 0,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"is_bot": false,
	}
	_populate_bots()
	_reset_match_counters()
	match_active = true
	change_scene_safe("res://scenes/game_world.tscn")
	match_started.emit()


func host_lobby(port: int = DEFAULT_PORT, headless_dedicated: bool = false) -> Error:
	disconnect_all()
	is_offline = false
	is_dedicated_server = headless_dedicated
	host_port = clampi(port, 1024, 65535)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(host_port, MAX_CLIENTS)
	if err != OK:
		connection_status_changed.emit("Errore apertura porta %d (codice %d)" % [host_port, err], true)
		return err

	multiplayer.multiplayer_peer = peer
	players.clear()
	ready_peers.clear()
	if not is_dedicated_server:
		players[1] = {
			"id": 1,
			"name": GameConfig.player_name,
			"character_id": GameConfig.selected_character_id,
			"team": 0,
			"kills": 0,
			"deaths": 0,
			"score": 0,
			"is_bot": false,
		}
	connection_status_changed.emit("Lobby creata sulla porta %d" % host_port, false)
	if not headless_dedicated:
		change_scene_safe("res://scenes/lobby.tscn")
	lobby_updated.emit()
	return OK


func join_lobby(ip: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_all()
	is_offline = false
	is_dedicated_server = false
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"
	var clean_port := clampi(port, 1024, 65535)
	GameConfig.last_join_ip = clean_ip
	GameConfig.last_join_port = clean_port
	GameConfig.save_settings()

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, clean_port)
	if err != OK:
		connection_status_changed.emit("Impossibile connettersi a %s:%d" % [clean_ip, clean_port], true)
		return err

	multiplayer.multiplayer_peer = peer
	connection_status_changed.emit("Connessione a %s:%d..." % [clean_ip, clean_port], false)
	return OK


func disconnect_all() -> void:
	match_active = false
	players.clear()
	ready_peers.clear()
	AudioManager.stop_match_music()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_offline = false


func _on_peer_connected(peer_id: int) -> void:
	if is_server_authority() and not is_offline:
		ready_peers.erase(peer_id)
		_rpc_sync_lobby_state.rpc_id(peer_id, players, lobby_config)


func _on_peer_disconnected(peer_id: int) -> void:
	if is_server_authority() and not is_offline:
		ready_peers.erase(peer_id)
		players.erase(peer_id)
		if match_active:
			var world := get_tree().current_scene
			if world != null and world.has_method("despawn_player_by_id"):
				world.despawn_player_by_id(peer_id)
			for rp in get_ready_remote_peers(peer_id):
				_rpc_peer_left_match.rpc_id(rp, peer_id, players)
		else:
			_broadcast_lobby_state()


@rpc("authority", "call_remote", "reliable")
func _rpc_peer_left_match(left_pid: int, updated_players: Dictionary) -> void:
	players = _normalize_players_dict(updated_players)
	var world := get_tree().current_scene
	if world != null and world.has_method("despawn_player_by_id"):
		world.despawn_player_by_id(left_pid)


func _on_connected_to_server() -> void:
	connection_status_changed.emit("Connesso! Accesso alla lobby...", false)
	_rpc_register_player.rpc_id(1, GameConfig.player_name, GameConfig.selected_character_id)
	change_scene_safe("res://scenes/lobby.tscn")


func _on_connection_failed() -> void:
	disconnect_all()
	connection_status_changed.emit("Connessione fallita: controlla IP, porta o firewall/Tailscale", true)


func _on_server_disconnected() -> void:
	disconnect_all()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	connection_status_changed.emit("L'host ha chiuso la lobby", true)
	change_scene_safe("res://scenes/main_menu.tscn")


@rpc("any_peer", "call_local", "reliable")
func _rpc_register_player(p_name: String, char_id: String) -> void:
	if not is_server_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var clean_char := char_id if GameConfig.CHARACTERS.has(char_id) else "baso"
	var clean_name := p_name.strip_edges().substr(0, 18)
	if clean_name.is_empty():
		clean_name = "Giocatore_%d" % sender
	var team := _pick_balanced_human_team()
	players[sender] = {
		"id": sender,
		"name": clean_name,
		"character_id": clean_char,
		"team": team,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"is_bot": false,
	}
	if match_active and sender > 1:
		# Late-joining client enters the active match cleanly!
		var world := get_tree().current_scene
		if world != null and world.has_method("spawn_single_player_runtime"):
			world.spawn_single_player_runtime(sender)
			for rp in get_ready_remote_peers(sender):
				_rpc_late_join_player.rpc_id(rp, sender, players[sender])
		_rpc_enter_match.rpc_id(sender, players, lobby_config)
	else:
		_broadcast_lobby_state()


@rpc("authority", "call_remote", "reliable")
func _rpc_late_join_player(new_pid: int, pinfo: Dictionary) -> void:
	players[int(new_pid)] = pinfo.duplicate(true)
	var world := get_tree().current_scene
	if world != null and world.has_method("spawn_single_player_runtime"):
		world.spawn_single_player_runtime(int(new_pid))


func _pick_balanced_human_team() -> int:
	var c0 := 0
	var c1 := 0
	for pid in players:
		if not bool(players[pid]["is_bot"]):
			if int(players[pid]["team"]) == 0:
				c0 += 1
			else:
				c1 += 1
	return 0 if c0 <= c1 else 1


func set_my_character(char_id: String) -> void:
	GameConfig.selected_character_id = char_id
	GameConfig.save_settings()
	if is_offline:
		if players.has(1):
			players[1]["character_id"] = char_id
		lobby_updated.emit()
		return
	if is_server_authority():
		_apply_player_choice_on_server(1, char_id, -1, GameConfig.player_name)
	elif can_send_to_server():
		_rpc_update_player_choice.rpc_id(1, char_id, -1, GameConfig.player_name)


func set_my_team(team_idx: int) -> void:
	if is_offline:
		if players.has(1):
			players[1]["team"] = team_idx
		lobby_updated.emit()
		return
	if is_server_authority():
		_apply_player_choice_on_server(1, "", team_idx, "")
	elif can_send_to_server():
		_rpc_update_player_choice.rpc_id(1, "", team_idx, "")


func set_my_name(new_name: String) -> void:
	var clean := new_name.strip_edges().substr(0, 18)
	if clean.is_empty():
		clean = "Soldato"
	GameConfig.player_name = clean
	GameConfig.save_settings()
	if is_offline:
		if players.has(1):
			players[1]["name"] = clean
		lobby_updated.emit()
		return
	if is_server_authority():
		_apply_player_choice_on_server(1, "", -1, clean)
	elif can_send_to_server():
		_rpc_update_player_choice.rpc_id(1, "", -1, clean)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_update_player_choice(char_id: String, team_idx: int, new_name: String) -> void:
	if not is_server_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_apply_player_choice_on_server(sender, char_id, team_idx, new_name)


func _apply_player_choice_on_server(sender: int, char_id: String, team_idx: int, new_name: String) -> void:
	if not players.has(sender):
		return
	if not char_id.is_empty() and GameConfig.CHARACTERS.has(char_id):
		players[sender]["character_id"] = char_id
	if team_idx == 0 or team_idx == 1:
		players[sender]["team"] = team_idx
	if not new_name.strip_edges().is_empty():
		players[sender]["name"] = new_name.strip_edges().substr(0, 18)
	_broadcast_lobby_state()


func update_lobby_config(new_cfg: Dictionary) -> void:
	if not is_server_authority():
		return
	for k in new_cfg:
		lobby_config[k] = new_cfg[k]
	_broadcast_lobby_state()


func _broadcast_lobby_state() -> void:
	if is_offline:
		lobby_updated.emit()
		return
	lobby_updated.emit()
	for pid in multiplayer.get_peers():
		var p_int := int(pid)
		if p_int > 1:
			_rpc_sync_lobby_state.rpc_id(p_int, players, lobby_config)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_lobby_state(new_players: Dictionary, new_cfg: Dictionary) -> void:
	players = _normalize_players_dict(new_players)
	lobby_config = new_cfg.duplicate(true)
	lobby_updated.emit()


func start_match_from_lobby() -> void:
	if not is_server_authority():
		return
	ready_peers.clear()
	var clean_players: Dictionary = {}
	for pid in players:
		var ik := int(pid)
		if not bool(players[pid]["is_bot"]):
			var p: Dictionary = (players[pid] as Dictionary).duplicate(true)
			p["id"] = ik
			p["kills"] = 0
			p["deaths"] = 0
			p["score"] = 0
			clean_players[ik] = p
	players = clean_players
	_populate_bots()
	_reset_match_counters()
	match_active = true
	if is_offline:
		change_scene_safe("res://scenes/game_world.tscn")
		match_started.emit()
	else:
		for pid in multiplayer.get_peers():
			var p_int := int(pid)
			if p_int > 1:
				_rpc_enter_match.rpc_id(p_int, players, lobby_config)
		change_scene_safe("res://scenes/game_world.tscn")
		match_started.emit()


func _populate_bots() -> void:
	if not bool(lobby_config.get("bots_enabled", true)):
		return
	var target_total := clampi(int(lobby_config.get("total_slots", 12)), 2, 12)
	var human_count := players.size()
	var needed := maxi(0, target_total - human_count)
	var bot_names := [
		"BOT_Viper", "BOT_Ghost", "BOT_Kilo", "BOT_Puma",
		"BOT_Zeta", "BOT_Turbo", "BOT_Bravo", "BOT_Alfa",
		"BOT_Omega", "BOT_Delta", "BOT_Apex", "BOT_Raptor",
	]
	var t0 := 0
	var t1 := 0
	for pid in players:
		if int(players[pid]["team"]) == 0:
			t0 += 1
		else:
			t1 += 1

	var char_order := GameConfig.CHARACTER_ORDER
	for i in range(needed):
		var bot_id := -1001 - i
		var team := 0 if t0 <= t1 else 1
		if lobby_config["mode"] == "FFA":
			team = i % 2
		if team == 0:
			t0 += 1
		else:
			t1 += 1
		var char_id: String = char_order[(i + randi() % char_order.size()) % char_order.size()]
		players[bot_id] = {
			"id": bot_id,
			"name": bot_names[i % bot_names.size()],
			"character_id": char_id,
			"team": team,
			"kills": 0,
			"deaths": 0,
			"score": 0,
			"is_bot": true,
		}


func _reset_match_counters() -> void:
	team_scores = [0, 0]
	match_time_remaining = float(lobby_config.get("time_limit", 480))


@rpc("authority", "call_remote", "reliable")
func _rpc_enter_match(final_players: Dictionary, final_cfg: Dictionary) -> void:
	ready_peers.clear()
	players = _normalize_players_dict(final_players)
	lobby_config = final_cfg.duplicate(true)
	_reset_match_counters()
	match_active = true
	change_scene_safe("res://scenes/game_world.tscn")
	match_started.emit()


func notify_local_world_ready() -> void:
	if is_offline or is_server_authority():
		ready_peers[1] = true
	elif can_send_to_server():
		_rpc_notify_world_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_notify_world_ready() -> void:
	if not is_server_authority() or not match_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	ready_peers[sender] = true
	var world := get_tree().current_scene
	if world != null and world.has_method("build_world_snapshot"):
		var snap: Dictionary = world.build_world_snapshot()
		_rpc_apply_world_snapshot.rpc_id(sender, snap)


@rpc("authority", "call_remote", "reliable")
func _rpc_apply_world_snapshot(snap: Dictionary) -> void:
	var world := get_tree().current_scene
	if world != null and world.has_method("apply_world_snapshot"):
		world.apply_world_snapshot(snap)


func return_to_lobby_from_match() -> void:
	AudioManager.stop_match_music()
	if is_offline:
		match_active = false
		ready_peers.clear()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		change_scene_safe("res://scenes/main_menu.tscn")
		return
	if is_server_authority():
		match_active = false
		ready_peers.clear()
		var clean: Dictionary = {}
		for pid in players:
			var ik := int(pid)
			if not bool(players[pid]["is_bot"]):
				var p: Dictionary = (players[pid] as Dictionary).duplicate(true)
				p["id"] = ik
				p["kills"] = 0
				p["deaths"] = 0
				p["score"] = 0
				clean[ik] = p
		players = clean
		for pid in multiplayer.get_peers():
			var p_int := int(pid)
			if p_int > 1:
				_rpc_return_to_lobby.rpc_id(p_int, players)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		change_scene_safe("res://scenes/lobby.tscn")
		lobby_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_return_to_lobby(clean_players: Dictionary) -> void:
	match_active = false
	ready_peers.clear()
	AudioManager.stop_match_music()
	players = _normalize_players_dict(clean_players)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	change_scene_safe("res://scenes/lobby.tscn")
	lobby_updated.emit()


func record_kill(killer_id: int, victim_id: int, weapon_name: String, is_headshot: bool) -> void:
	if not is_server_authority() or not match_active:
		return

	if players.has(victim_id):
		players[victim_id]["deaths"] = int(players[victim_id]["deaths"]) + 1

	var killer_name := "Mappa"
	var killer_team := -1
	var killer_char_id := ""
	if killer_id != 0 and killer_id != victim_id and players.has(killer_id):
		players[killer_id]["kills"] = int(players[killer_id]["kills"]) + 1
		players[killer_id]["score"] = int(players[killer_id]["score"]) + (125 if is_headshot else 100)
		killer_name = str(players[killer_id]["name"])
		killer_team = int(players[killer_id]["team"])
		killer_char_id = str(players[killer_id]["character_id"])
		if lobby_config["mode"] == "TCT":
			team_scores[killer_team] = int(team_scores[killer_team]) + 1

	var victim_name := str(players.get(victim_id, {}).get("name", "Giocatore"))
	var victim_team := int(players.get(victim_id, {}).get("team", 0))
	var scores_arr: Array = [int(team_scores[0]), int(team_scores[1])]

	killfeed_event.emit(killer_id, killer_char_id, killer_name, killer_team, victim_name, victim_team, weapon_name, is_headshot)
	if not is_offline:
		for rp in get_ready_remote_peers():
			_rpc_sync_scores_and_killfeed.rpc_id(rp, players, scores_arr, killer_id, killer_char_id, killer_name, killer_team, victim_name, victim_team, weapon_name, is_headshot)

	_check_win_condition()


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_scores_and_killfeed(new_players: Dictionary, new_team_scores: Array, k_id: int, k_char: String, k_name: String, k_team: int, v_name: String, v_team: int, w_name: String, is_hs: bool) -> void:
	players = _normalize_players_dict(new_players)
	team_scores = [int(new_team_scores[0]), int(new_team_scores[1])]
	killfeed_event.emit(k_id, k_char, k_name, k_team, v_name, v_team, w_name, is_hs)


func _check_win_condition() -> void:
	var limit := int(lobby_config.get("score_limit", 50))
	if lobby_config["mode"] == "TCT":
		if int(team_scores[0]) >= limit:
			_finish_match({"winner_text": "VITTORIA SQUADRA BLU!", "winner_team": 0})
		elif int(team_scores[1]) >= limit:
			_finish_match({"winner_text": "VITTORIA SQUADRA ROSSA!", "winner_team": 1})
	else:
		for pid in players:
			if int(players[pid]["kills"]) >= limit:
				_finish_match({"winner_text": "VINCITORE: %s!" % str(players[pid]["name"]), "winner_id": int(pid)})
				return


func end_match_by_timeout() -> void:
	if not match_active:
		return
	if lobby_config["mode"] == "TCT":
		if int(team_scores[0]) > int(team_scores[1]):
			_finish_match({"winner_text": "TEMPO SCADUTO — VINCE SQUADRA BLU!", "winner_team": 0})
		elif int(team_scores[1]) > int(team_scores[0]):
			_finish_match({"winner_text": "TEMPO SCADUTO — VINCE SQUADRA ROSSA!", "winner_team": 1})
		else:
			_finish_match({"winner_text": "PAREGGIO!", "winner_team": -1})
	else:
		var best_name := "Nessuno"
		var best_kills := -1
		for pid in players:
			if int(players[pid]["kills"]) > best_kills:
				best_kills = int(players[pid]["kills"])
				best_name = str(players[pid]["name"])
		_finish_match({"winner_text": "TEMPO SCADUTO — VINCE %s!" % best_name})


func _finish_match(info: Dictionary) -> void:
	match_active = false
	var scores_arr: Array = [int(team_scores[0]), int(team_scores[1])]
	if not is_offline:
		for rp in get_ready_remote_peers():
			_rpc_match_ended.rpc_id(rp, info, players, scores_arr)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	match_ended.emit(info)


@rpc("authority", "call_remote", "reliable")
func _rpc_match_ended(info: Dictionary, final_players: Dictionary, final_scores: Array) -> void:
	match_active = false
	players = _normalize_players_dict(final_players)
	team_scores = [int(final_scores[0]), int(final_scores[1])]
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	match_ended.emit(info)


# ==============================================================================
# SINGLETON IN-MATCH RPC ROUTER (ZERO SCENE-CACHE / NODE-NOT-FOUND ERRORS)
# ==============================================================================
const _ALLOWED_C2S_PLAYER_METHODS := {
	"net_c2s_slot": true,
	"net_c2s_fire": true,
	"net_c2s_rocket": true,
	"net_c2s_ability": true,
	"net_c2s_scimitar": true,
}


func _get_world_player(pid: int) -> Node:
	var world := get_tree().current_scene
	if world == null or not is_instance_valid(world) or not world.has_method("get_player_by_id"):
		return null
	var p: Node = world.get_player_by_id(pid)
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	return p


func send_c2s_transform(pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, sliding_flag: bool) -> void:
	if can_send_to_server() and match_active:
		_rpc_c2s_player_transform.rpc_id(1, pos, new_yaw, new_pitch, anim_state, sliding_flag)


func broadcast_s2c_transform(pid: int, pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, sliding_flag: bool, exclude_peer: int = 0) -> void:
	if is_offline or not is_server_authority() or not match_active:
		return
	for rp in get_ready_remote_peers(exclude_peer):
		_rpc_s2c_player_transform.rpc_id(rp, pid, pos, new_yaw, new_pitch, anim_state, sliding_flag)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_c2s_player_transform(pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, sliding_flag: bool) -> void:
	if not match_active or not is_server_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	var p := _get_world_player(sender)
	if p != null:
		p.net_on_c2s_transform(pos, new_yaw, new_pitch, anim_state, sliding_flag)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_s2c_player_transform(pid: int, pos: Vector3, new_yaw: float, new_pitch: float, anim_state: String, sliding_flag: bool) -> void:
	if not match_active:
		return
	var p := _get_world_player(pid)
	if p != null:
		p.net_on_s2c_transform(pos, new_yaw, new_pitch, anim_state, sliding_flag)


func send_c2s_player_event(method_name: String, args: Array = []) -> void:
	if can_send_to_server() and match_active:
		_rpc_c2s_player_event.rpc_id(1, method_name, args)


func send_s2c_player_event(target_peer: int, pid: int, method_name: String, args: Array = [], unreliable: bool = false) -> void:
	if is_offline or not is_server_authority() or not is_peer_world_ready(target_peer):
		return
	if unreliable:
		_rpc_s2c_player_unreliable.rpc_id(target_peer, pid, method_name, args)
	else:
		_rpc_s2c_player_event.rpc_id(target_peer, pid, method_name, args)


func broadcast_s2c_player_event(pid: int, method_name: String, args: Array = [], exclude_peer: int = 0, unreliable: bool = false) -> void:
	if is_offline or not is_server_authority():
		return
	for rp in get_ready_remote_peers(exclude_peer):
		if unreliable:
			_rpc_s2c_player_unreliable.rpc_id(rp, pid, method_name, args)
		else:
			_rpc_s2c_player_event.rpc_id(rp, pid, method_name, args)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_c2s_player_event(method_name: String, args: Array) -> void:
	if not match_active or not is_server_authority():
		return
	if not _ALLOWED_C2S_PLAYER_METHODS.has(method_name):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	var p := _get_world_player(sender)
	if p != null and p.has_method(method_name):
		p.callv(method_name, args)


@rpc("authority", "call_remote", "reliable")
func _rpc_s2c_player_event(pid: int, method_name: String, args: Array) -> void:
	if not match_active:
		return
	var p := _get_world_player(pid)
	if p != null and p.has_method(method_name):
		p.callv(method_name, args)


@rpc("authority", "call_remote", "unreliable")
func _rpc_s2c_player_unreliable(pid: int, method_name: String, args: Array) -> void:
	if not match_active:
		return
	var p := _get_world_player(pid)
	if p != null and p.has_method(method_name):
		p.callv(method_name, args)


func broadcast_s2c_world_event(method_name: String, args: Array = [], exclude_peer: int = 0) -> void:
	if is_offline or not is_server_authority():
		return
	for rp in get_ready_remote_peers(exclude_peer):
		_rpc_s2c_world_event.rpc_id(rp, method_name, args)


@rpc("authority", "call_remote", "reliable")
func _rpc_s2c_world_event(method_name: String, args: Array) -> void:
	if not match_active:
		return
	var world := get_tree().current_scene
	if world != null and is_instance_valid(world) and world.has_method(method_name):
		world.callv(method_name, args)


func request_midmatch_character_change(new_char_id: String) -> void:
	if not match_active or not GameConfig.CHARACTERS.has(new_char_id):
		return
	GameConfig.selected_character_id = new_char_id
	GameConfig.save_settings()
	if is_offline or is_server_authority():
		_server_apply_midmatch_char_change(1, new_char_id)
	elif can_send_to_server():
		_rpc_c2s_request_char_change.rpc_id(1, new_char_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_c2s_request_char_change(new_char_id: String) -> void:
	if not match_active or not is_server_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not GameConfig.CHARACTERS.has(new_char_id):
		return
	_server_apply_midmatch_char_change(sender, new_char_id)


func _server_apply_midmatch_char_change(pid: int, new_char_id: String) -> void:
	if not players.has(pid) or not GameConfig.CHARACTERS.has(new_char_id):
		return
	players[pid]["character_id"] = new_char_id
	var world := get_tree().current_scene
	if world != null and is_instance_valid(world) and world.has_method("server_switch_player_character"):
		var sp_info: Dictionary = world.server_switch_player_character(pid, new_char_id)
		if not is_offline and not sp_info.is_empty():
			for rp in get_ready_remote_peers():
				_rpc_s2c_char_changed.rpc_id(rp, pid, new_char_id, sp_info["pos"], float(sp_info["yaw"]), players)


@rpc("authority", "call_remote", "reliable")
func _rpc_s2c_char_changed(pid: int, new_char_id: String, spawn_pos: Vector3, spawn_yaw: float, updated_players: Dictionary) -> void:
	players = _normalize_players_dict(updated_players)
	if not match_active:
		return
	var p := _get_world_player(pid)
	if p != null and p.has_method("apply_character_switch_local"):
		p.apply_character_switch_local(new_char_id, spawn_pos, spawn_yaw)


