extends RefCounted
## One-shot sound effects. Use: const Sfx := preload("res://scripts/sfx.gd"); Sfx.play(self, &"hit")
## Sounds live in assets/audio/NAME.wav (placeholders made by tools/make_placeholder_sfx.py).

static var _cache: Dictionary = {}


static func play(host: Node, sound: StringName, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var stream: AudioStream = _cache.get(sound)
	if stream == null:
		stream = load("res://assets/audio/%s.wav" % sound) as AudioStream
		if stream == null:
			return
		_cache[sound] = stream
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.finished.connect(player.queue_free)
	host.get_tree().root.add_child(player)
	player.play()
