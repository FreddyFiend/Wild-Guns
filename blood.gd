extends RefCounted
## Blood effects: a quick particle burst plus splats left on the ground.
## Use via:  const Blood = preload("res://blood.gd")  ->  Blood.hit(self, pos, dir, 10)

const SPLATS = preload("res://assets/fx/blood_splats.png")   # 4 splat variants in a row
const POOL = preload("res://assets/fx/blood_pool.png")
const MAX_DECALS := 80
const DECAL_LIFETIME := 40.0
const DECAL_FADE := 15.0

static var _decals: Array = []


## Particle spray + 1-2 splats, for a bullet / car / bite impact.
static func hit(node: Node2D, pos: Vector2, dir: Vector2, amount: int = 10) -> void:
	if dir == Vector2.ZERO:
		dir = Vector2.from_angle(randf() * TAU)
	burst(node, pos, dir, amount)
	splat(node, pos, dir, 1 + randi() % 2)


## Big finishing mess: heavy spray and a pool under the body.
static func death(node: Node2D, pos: Vector2, dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		dir = Vector2.from_angle(randf() * TAU)
	burst(node, pos, dir, 18)
	splat(node, pos, dir, 2)
	_add_decal(node, POOL, pos, 0.0, false)


static func burst(node: Node2D, pos: Vector2, dir: Vector2, amount: int) -> void:
	var root = node.get_tree().current_scene
	if root == null:
		return
	var p = CPUParticles2D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = dir.normalized()
	p.spread = 35.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 110.0
	p.gravity = Vector2.ZERO
	p.damping_min = 120.0
	p.damping_max = 200.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	p.color = Color(0.62, 0.05, 0.08)
	p.z_index = 1
	root.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true


static func splat(node: Node2D, pos: Vector2, dir: Vector2, count: int) -> void:
	for i in count:
		var spot = pos + dir.normalized() * randf_range(2.0, 12.0) \
			+ Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		_add_decal(node, SPLATS, spot, randf_range(0.7, 1.2), true)


static func _add_decal(node: Node2D, tex: Texture2D, pos: Vector2, size: float, framed: bool) -> void:
	var root = node.get_tree().current_scene
	if root == null:
		return
	var s = Sprite2D.new()
	s.texture = tex
	if framed:
		s.hframes = 4
		s.frame = randi() % 4
		s.scale = Vector2(size, size)
	s.rotation = randf() * TAU
	root.add_child(s)
	s.global_position = pos
	
	# Draw above the ground tiles but below characters, props and cars
	var last_tiles = -1
	for i in root.get_child_count():
		if root.get_child(i) is TileMapLayer:
			last_tiles = i
	if last_tiles >= 0:
		root.move_child(s, last_tiles + 1)
	
	# Slowly fade away, and cap how many exist at once
	var tween = s.create_tween()
	tween.tween_interval(DECAL_LIFETIME)
	tween.tween_property(s, "modulate:a", 0.0, DECAL_FADE)
	tween.tween_callback(s.queue_free)
	_decals.append(s)
	while _decals.size() > MAX_DECALS:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()
