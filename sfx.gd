extends RefCounted
## Tiny sound-effect helper.  const Sfx = preload("res://sfx.gd")
## Sfx.play(self, "shot", global_position)

static var _cache := {}


static func get_stream(sound: String) -> AudioStream:
	if not _cache.has(sound):
		var path = "res://assets/sfx/%s.wav" % sound
		_cache[sound] = load(path) if ResourceLoader.exists(path) else null
	return _cache[sound]


## Fire-and-forget positional sound.  Returns the player in case you want to tweak it.
static func play(node: Node, sound: String, pos: Vector2, volume_db: float = 0.0, pitch: float = 1.0, max_distance: float = 600.0) -> AudioStreamPlayer2D:
	var stream = get_stream(sound)
	var root = node.get_tree().current_scene if node.is_inside_tree() else null
	if stream == null or root == null:
		return null
	var p = AudioStreamPlayer2D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_distance
	p.finished.connect(p.queue_free)
	root.add_child(p)
	p.global_position = pos
	p.play()
	return p
