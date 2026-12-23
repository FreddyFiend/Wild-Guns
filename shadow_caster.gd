extends Node2D
## Height-based fake shadows (Godot's own 2D light shadows have no height, so they
## stretch to the edge of the light no matter how tall or close the object is).
##
## Add one as a child of anything that should cast a shadow, set its `height` and
## `footprint`. It draws a flat dark shape on the ground for:
##   * the sun / moon:   length = height / tan(elevation)  (DayNight sets the statics below)
##   * the 2 nearest lit street lamps:  length = distance * height / (lamp height - height)
##     so something right next to a lamp gets a short shadow that grows as it walks away.

enum Kind { BLOB, POLY }

# Set every frame by DayNight
static var sun_dir := Vector2.DOWN      # direction shadows fall
static var sun_strength := 0.0          # 0..1 darkness of sun / moon shadows
static var sun_tan := 1.0               # tan(sun elevation): high sun = short shadows

const LAMP_HEIGHT := 70.0
const LAMP_RANGE := 130.0
const MAX_LAMP_SHADOWS := 2
const CELL := 160.0
const BASE_ALPHA := 0.55
const FAR_AWAY := 520.0                 # casters further than this from the camera aren't drawn

static var _lamp_cells := {}            # Vector2i -> Array of lamps
static var _texture: Texture2D

@export var height := 20.0              # how tall the object is, in pixels
@export var footprint := Vector2(6, 4)  # half-size of its base, in pixels
@export var kind: Kind = Kind.BLOB      # BLOB = soft ellipse (people, cars, trees); POLY = hull of a rectangle (houses)
@export var is_static := false          # static things only refresh a few times a second
@export var max_length := 90.0

var _slots: Array = []                  # one shadow shape for the sun, plus one per lamp
var _timer := 0.0


# ==================================================
# Lamp registry (lamps call these)
# ==================================================
static func reset() -> void:
	_lamp_cells.clear()


static func register_lamp(lamp: Node2D) -> void:
	var cell = Vector2i((lamp.global_position / CELL).floor())
	if not _lamp_cells.has(cell):
		_lamp_cells[cell] = []
	_lamp_cells[cell].append(lamp)


static func unregister_lamp(lamp: Node2D) -> void:
	for cell in _lamp_cells:
		_lamp_cells[cell].erase(lamp)


## The nearest lit lamps within range, as [distance, lamp] pairs.
static func nearby_lamps(pos: Vector2) -> Array:
	var cell = Vector2i((pos / CELL).floor())
	var found: Array = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var list = _lamp_cells.get(Vector2i(cell.x + dx, cell.y + dy))
			if list == null:
				continue
			for lamp in list:
				if not is_instance_valid(lamp) or lamp.intensity < 0.03:
					continue
				var d = pos.distance_to(lamp.global_position)
				if d > 6.0 and d < LAMP_RANGE:
					found.append([d, lamp])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, MAX_LAMP_SHADOWS)


static func _shadow_texture() -> Texture2D:
	if _texture == null:
		var gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		var tex = GradientTexture2D.new()
		tex.gradient = gradient
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		_texture = tex
	return _texture


# ==================================================
# Setup
# ==================================================
func _ready() -> void:
	_timer = randf() * 0.3
	_slots.resize(1 + MAX_LAMP_SHADOWS)   # shapes are created on first use


func _get_slot(i: int) -> Node2D:
	if _slots[i] == null:
		var shape: Node2D
		if kind == Kind.POLY:
			shape = Polygon2D.new()
		else:
			var sprite = Sprite2D.new()
			sprite.texture = _shadow_texture()
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			shape = sprite
		shape.top_level = true          # we place it in world space ourselves
		shape.z_as_relative = false
		shape.z_index = -2              # above the ground, below everything standing on it
		shape.visible = false
		add_child(shape)
		_slots[i] = shape
	return _slots[i]


func _process(delta: float) -> void:
	if is_static:
		_timer -= delta
		if _timer > 0.0:
			return
		_timer = 0.3
	
	var camera = get_viewport().get_camera_2d()
	if camera and global_position.distance_to(camera.get_screen_center_position()) > FAR_AWAY:
		_hide_from(0)
		return
	
	var pos = global_position
	_draw_shadow(0, pos, sun_dir * min(height / max(sun_tan, 0.15), max_length), sun_strength * BASE_ALPHA)
	
	var used = 1
	for entry in nearby_lamps(pos):
		var d: float = entry[0]
		var lamp: Node2D = entry[1]
		var away = (pos - lamp.global_position) / d
		var length = min(d * height / max(LAMP_HEIGHT - height, 10.0), max_length)
		var alpha = lamp.intensity * (1.0 - d / LAMP_RANGE) * 0.8
		_draw_shadow(used, pos, away * length, alpha)
		used += 1
	_hide_from(used)


func _hide_from(first: int) -> void:
	for i in range(first, _slots.size()):
		if _slots[i] != null:
			_slots[i].visible = false


# ==================================================
# Drawing
# ==================================================
func _draw_shadow(slot: int, pos: Vector2, v: Vector2, alpha: float) -> void:
	if alpha < 0.02:
		if _slots[slot] != null:
			_slots[slot].visible = false
		return
	var shape = _get_slot(slot)
	shape.visible = true
	
	if kind == Kind.POLY:
		var corners: Array = []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var corner = pos + Vector2(sx * footprint.x, sy * footprint.y)
				corners.append(corner)
				corners.append(corner + v)
		shape.position = Vector2.ZERO
		shape.polygon = _hull(corners)
		shape.color = Color(0, 0, 0, alpha)
		return
	
	# BLOB: a soft ellipse that starts under the object's feet and stretches along v
	var length = v.length()
	var half_length = length / 2.0 + footprint.x
	var half_width = footprint.y
	shape.global_position = pos + v / 2.0
	shape.global_rotation = v.angle() if length > 1.0 else global_rotation
	shape.scale = Vector2(half_length * 2.0 / 32.0, half_width * 2.0 / 32.0)
	shape.modulate = Color(0, 0, 0, alpha)


static func _cross(o: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)


## Convex hull (Andrew's monotone chain)
static func _hull(points: Array) -> PackedVector2Array:
	points.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	var lower: Array = []
	for p in points:
		while lower.size() >= 2 and _cross(lower[lower.size() - 2], lower[lower.size() - 1], p) <= 0.0:
			lower.pop_back()
		lower.append(p)
	var upper: Array = []
	for i in range(points.size() - 1, -1, -1):
		var p = points[i]
		while upper.size() >= 2 and _cross(upper[upper.size() - 2], upper[upper.size() - 1], p) <= 0.0:
			upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	return PackedVector2Array(lower + upper)
