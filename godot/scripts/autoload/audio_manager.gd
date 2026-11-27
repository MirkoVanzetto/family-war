extends Node

const SFX_PATHS := {
	"sniper": "res://assets/audio/sniper.wav",
	"smg": "res://assets/audio/smg.wav",
	"rifle": "res://assets/audio/rifle.wav",
	"shotgun": "res://assets/audio/shotgun.wav",
	"pistol": "res://assets/audio/pistol.wav",
	"silenced": "res://assets/audio/silenced.wav",
	"bazooka": "res://assets/audio/bazooka.wav",
	"explosion": "res://assets/audio/explosion.wav",
	"melee": "res://assets/audio/melee.wav",
	"hitmarker": "res://assets/audio/hitmarker.wav",
	"headshot": "res://assets/audio/headshot.wav",
	"kill": "res://assets/audio/kill.wav",
	"reload": "res://assets/audio/reload.wav",
	"ability_ready": "res://assets/audio/ability_ready.wav",
	"ability_activate": "res://assets/audio/ability_activate.wav",
	"flashbang": "res://assets/audio/flashbang.wav",
	"step": "res://assets/audio/step.wav",
	"hurt": "res://assets/audio/hurt.wav",
	"burn_tick": "res://assets/audio/burn_tick.wav",
	"heartbeat": "res://assets/audio/heartbeat.wav",
	"char_swap": "res://assets/audio/char_swap.wav",
}

var _streams: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _voice_player_2d: AudioStreamPlayer = null
var _music_player: AudioStreamPlayer = null

# Custom MP3 playlists discovered from custom_audio/
var _music_streams: Array[AudioStream] = []
var _music_playlist_idx: int = 0
var _music_active: bool = false
var _kill_line_streams: Dictionary = {} # char_id -> Array[AudioStream]
var _last_voice_msec: int = 0


func _ready() -> void:
	reload_custom_audio()
	if DisplayServer.get_name() == "headless":
		return
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -0.6
		lim.threshold_db = -4.0
		AudioServer.add_bus_effect(master_idx, lim)
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)
	for i in range(24):
		var p := AudioStreamPlayer.new()
		p.max_polyphony = 2
		add_child(p)
		_pool_2d.append(p)

	_voice_player_2d = AudioStreamPlayer.new()
	add_child(_voice_player_2d)

	_music_player = AudioStreamPlayer.new()
	_music_player.finished.connect(_on_music_track_finished)
	add_child(_music_player)
	update_music_volume()


func _get_custom_audio_roots() -> Array[String]:
	var roots: Array[String] = []
	var exe_dir := OS.get_executable_path().get_base_dir()
	if not exe_dir.is_empty():
		for rel in ["custom_audio", "../custom_audio", "../../custom_audio"]:
			var p := exe_dir.path_join(rel).simplify_path()
			if not roots.has(p):
				roots.append(p)
	var proj_root := ProjectSettings.globalize_path("res://").simplify_path()
	if not proj_root.is_empty():
		var repo_audio := proj_root.get_base_dir().path_join("custom_audio").simplify_path()
		if not roots.has(repo_audio):
			roots.append(repo_audio)
	roots.append("res://assets/custom_audio")
	return roots


func load_audio_file_stream(full_path: String) -> AudioStream:
	var lower := full_path.to_lower()
	if lower.ends_with(".mp3"):
		var bytes := FileAccess.get_file_as_bytes(full_path)
		if bytes.size() > 64:
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			return mp3
	elif lower.ends_with(".ogg"):
		if FileAccess.file_exists(full_path):
			return AudioStreamOggVorbis.load_from_file(full_path)
	elif lower.ends_with(".wav"):
		if full_path.begins_with("res://") and ResourceLoader.exists(full_path):
			return load(full_path) as AudioStream
		elif FileAccess.file_exists(full_path):
			return AudioStreamWAV.load_from_file(full_path)
	return null


func _scan_folder_into(dir_path: String, out_list: Array[AudioStream], seen_names: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var fname := dir.get_next()
		if fname.is_empty():
			break
		if dir.current_is_dir() or fname.begins_with("."):
			continue
		var clean_name := fname
		if clean_name.ends_with(".remap"):
			clean_name = clean_name.trim_suffix(".remap")
		if clean_name.ends_with(".import"):
			continue
		var lower := clean_name.to_lower()
		if not (lower.ends_with(".mp3") or lower.ends_with(".ogg") or lower.ends_with(".wav")):
			continue
		if seen_names.has(lower):
			continue
		var full_path := dir_path.path_join(clean_name)
		var stream := load_audio_file_stream(full_path)
		if stream != null:
			seen_names[lower] = true
			out_list.append(stream)
	dir.list_dir_end()


func reload_custom_audio() -> void:
	_music_streams.clear()
	_kill_line_streams.clear()
	for cid in GameConfig.CHARACTER_ORDER:
		var empty_arr: Array[AudioStream] = []
		_kill_line_streams[cid] = empty_arr

	var seen_music: Dictionary = {}
	var roots := _get_custom_audio_roots()
	for root in roots:
		for msub in ["musica_partita", "music"]:
			_scan_folder_into(root.path_join(msub), _music_streams, seen_music)

	for cid in GameConfig.CHARACTER_ORDER:
		var seen_char: Dictionary = {}
		var char_arr: Array[AudioStream] = _kill_line_streams[cid]
		for root in roots:
			for ksub in ["frasi_kill", "kill_lines"]:
				_scan_folder_into(root.path_join(ksub).path_join(cid), char_arr, seen_char)


func get_loaded_music_count() -> int:
	return _music_streams.size()


func get_loaded_kill_line_count(char_id: String) -> int:
	if not _kill_line_streams.has(char_id):
		return 0
	return (_kill_line_streams[char_id] as Array).size()


func update_music_volume() -> void:
	if _music_player == null:
		return
	var mv := clampf(GameConfig.music_volume, 0.0, 1.0)
	if mv <= 0.001:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = linear_to_db(mv) - 6.0


func start_match_music() -> void:
	reload_custom_audio()
	_music_active = true
	if DisplayServer.get_name() == "headless" or _music_player == null:
		return
	if _music_streams.is_empty():
		return
	update_music_volume()
	_music_streams.shuffle()
	_music_playlist_idx = 0
	_music_player.stream = _music_streams[0]
	_music_player.play()


func stop_match_music() -> void:
	_music_active = false
	if _music_player != null and _music_player.playing:
		_music_player.stop()


func _on_music_track_finished() -> void:
	if not _music_active or _music_streams.is_empty() or _music_player == null:
		return
	_music_playlist_idx = (_music_playlist_idx + 1) % _music_streams.size()
	_music_player.stream = _music_streams[_music_playlist_idx]
	_music_player.play()


func play_kill_voice_line(char_id: String, is_local_killer: bool, world_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _kill_line_streams.has(char_id):
		return
	var arr: Array = _kill_line_streams[char_id]
	if arr.is_empty():
		return
	var now := Time.get_ticks_msec()
	if not is_local_killer and (now - _last_voice_msec) < 900:
		return
	_last_voice_msec = now
	var picked: AudioStream = arr[randi() % arr.size()]
	if picked == null:
		return
	if is_local_killer and _voice_player_2d != null:
		_voice_player_2d.stream = picked
		_voice_player_2d.pitch_scale = 1.0
		_voice_player_2d.volume_db = 2.5
		_voice_player_2d.play()
	else:
		var tree := get_tree()
		if tree == null or tree.current_scene == null:
			return
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = picked
		p3.max_distance = 40.0
		p3.volume_db = 3.0
		tree.current_scene.add_child(p3)
		p3.global_position = world_pos + Vector3(0, 1.5, 0)
		p3.finished.connect(p3.queue_free)
		p3.play()


func play_2d(sfx_id: String, pitch_jitter: float = 0.04, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless" or not _streams.has(sfx_id) or _pool_2d.is_empty():
		return
	var p := _pool_2d[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool_2d.size()
	p.stream = _streams[sfx_id]
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.volume_db = volume_db
	p.play()


func play_3d(sfx_id: String, pos: Vector3, pitch_jitter: float = 0.05, max_dist: float = 56.0, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless" or not _streams.has(sfx_id):
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[sfx_id]
	p.unit_size = 14.5
	p.max_distance = max_dist
	p.max_db = 2.0
	p.attenuation_filter_cutoff_hz = 7800.0
	p.attenuation_filter_db = -14.0
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
