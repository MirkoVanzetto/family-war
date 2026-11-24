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
}

var _streams: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)
	for i in range(16):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool_2d.append(p)


func play_2d(sfx_id: String, pitch_jitter: float = 0.04, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless" or not _streams.has(sfx_id) or _pool_2d.is_empty():
		return
	var p := _pool_2d[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool_2d.size()
	p.stream = _streams[sfx_id]
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.volume_db = volume_db
	p.play()


func play_3d(sfx_id: String, pos: Vector3, pitch_jitter: float = 0.05, max_dist: float = 48.0, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless" or not _streams.has(sfx_id):
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[sfx_id]
	p.max_distance = max_dist
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
