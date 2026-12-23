extends RefCounted
## Procedural town generator. world.gd calls generate() every time the game starts.
## Builds: ground, roads (3 tiles wide, sidewalks, markings, crosswalks), houses with
## loot, parks with ponds, forests, street lamps, cars, boxes, zombies and map bounds.
## Everything comes from one seed, so the same seed rebuilds the same town.

const ShadowCaster = preload("res://shadow_caster.gd")

const TILE := 16
const SRC_SPRITE := 0      # TileSet sources inside world.tscn's TileSet
const SRC_GRASS := 1
const SRC_GREENERY := 2

# Tree/bush templates: [atlas_x, atlas_y, width, height, occluder radius, shadow height, shadow half-width, shadow half-depth]
const TEMPLATES := {
	"tree1": [0, 0, 4, 4, 12.0, 60.0, 14.0, 10.0],
	"tree2": [4, 0, 4, 4, 12.0, 60.0, 14.0, 10.0],
	"tree3": [0, 4, 4, 4, 12.0, 60.0, 14.0, 10.0],
	"bush1": [4, 4, 2, 2, 7.0, 12.0, 8.0, 6.0],
	"bush2": [4, 6, 2, 2, 7.0, 12.0, 8.0, 6.0],
	"rocks": [6, 4, 2, 2, 6.0, 6.0, 7.0, 5.0],
}
const BIG_TREES := ["tree1", "tree2", "tree3"]
const BUSHES := ["bush1", "bush2"]
# House sizes (width, height) with the door facing north; E/W doors swap them
const HOUSE_SIZES := {"S": Vector2i(9, 7), "L": Vector2i(11, 8), "M": Vector2i(8, 6)}
const GRASS_FLAT := [Vector2i(5, 1), Vector2i(5, 1), Vector2i(5, 1), Vector2i(5, 1), Vector2i(5, 1),
		Vector2i(6, 2), Vector2i(7, 1), Vector2i(6, 3), Vector2i(7, 3)]
const MARK_HDASH := Vector2i(3, 0)
const MARK_VDASH := Vector2i(4, 0)
const MARK_CROSS_H := Vector2i(5, 0)
const MARK_CROSS_V := Vector2i(6, 0)

var rng := RandomNumberGenerator.new()
var W := 112
var H := 84
var world: Node2D
var generated: Node2D
var terrain: TileMapLayer
var h_roads: Array[int] = []
var v_roads: Array[int] = []
var blocked := PackedByteArray()   # trees / houses may not be placed here
var solid := PackedByteArray()     # nothing may spawn here
var start_position := Vector2.ZERO
var _occluder_cache := {}
var _house_count := 0


## Builds the whole town under `world` and returns where the player should start.
func generate(p_world: Node2D, seed_value: int, width: int = 112, height: int = 84) -> Vector2:
	world = p_world
	W = width
	H = height
	rng.seed = seed_value
	ShadowCaster.reset()
	generated = world.get_node("Generated")
	terrain = world.get_node("Terrain")
	
	_plan_roads()
	_init_grids()
	_build_ground()
	_build_roads()
	_build_blocks()
	_place_lamps()
	_place_actors()
	_build_bounds()
	print("Town generated: seed %d, %d houses" % [seed_value, _house_count])
	return start_position


# ==================================================
# Grid helpers
# ==================================================
func _idx(x: int, y: int) -> int:
	return y * W + x


func _in_map(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H


func _in_h(y: int) -> bool:
	for r in h_roads:
		if y >= r and y < r + 3:
			return true
	return false


func _in_v(x: int) -> bool:
	for r in v_roads:
		if x >= r and x < r + 3:
			return true
	return false


func _is_road(x: int, y: int) -> bool:
	return _in_h(y) or _in_v(x)


## Roads are treated as continuing past the map edge, so no sidewalk caps appear there.
func _road_clamped(x: int, y: int) -> bool:
	return _is_road(clampi(x, 0, W - 1), clampi(y, 0, H - 1))


func _mark(x0: int, y0: int, w: int, h: int, margin: int) -> void:
	for y in range(y0 - margin, y0 + h + margin):
		for x in range(x0 - margin, x0 + w + margin):
			if _in_map(x, y):
				blocked[_idx(x, y)] = 1
				if margin == 0:
					solid[_idx(x, y)] = 1


func _area_free(x0: int, y0: int, w: int, h: int, margin: int) -> bool:
	if x0 < 0 or y0 < 0 or x0 + w > W or y0 + h > H:
		return false
	for y in range(y0 - margin, y0 + h + margin):
		for x in range(x0 - margin, x0 + w + margin):
			if _in_map(x, y) and blocked[_idx(x, y)] == 1:
				return false
	return true


func _tile_center(x: int, y: int) -> Vector2:
	return Vector2(x * TILE + TILE / 2.0, y * TILE + TILE / 2.0)


# ==================================================
# Road plan: random spacing so every town is different
# ==================================================
func _plan_axis(length: int) -> Array[int]:
	var out: Array[int] = []
	var pos = rng.randi_range(8, 12)
	while pos + 3 < length - 8:
		out.append(pos)
		pos += 3 + rng.randi_range(22, 30)
	if out.size() < 2:
		out.clear()
		out.append(length / 4)
		out.append(length * 3 / 4 - 3)
	return out


func _plan_roads() -> void:
	h_roads = _plan_axis(H)
	v_roads = _plan_axis(W)


func _init_grids() -> void:
	blocked.resize(W * H)
	blocked.fill(0)
	solid.resize(W * H)
	solid.fill(0)
	for y in H:
		for x in W:
			if _is_road(x, y):
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if _in_map(x + dx, y + dy):
							blocked[_idx(x + dx, y + dy)] = 1
			if x < 2 or y < 2 or x >= W - 2 or y >= H - 2:
				blocked[_idx(x, y)] = 1


# ==================================================
# Ground and roads
# ==================================================
func _build_ground() -> void:
	var ground: TileMapLayer = world.get_node("ground")
	for y in range(-14, H + 14):
		for x in range(-14, W + 14):
			ground.set_cell(Vector2i(x, y), SRC_GRASS, GRASS_FLAT[rng.randi() % GRASS_FLAT.size()])


func _build_roads() -> void:
	var base: TileMapLayer = world.get_node("RoadBase")
	var marks: TileMapLayer = world.get_node("RoadMarks")
	var edges: TileMapLayer = world.get_node("RoadEdges")
	for y in H:
		for x in W:
			if not _is_road(x, y):
				continue
			var cell = Vector2i(x, y)
			base.set_cell(cell, 0, Vector2i(rng.randi() % 3, 0))
			
			var in_h = _in_h(y)
			var in_v = _in_v(x)
			if in_h and not in_v:
				if _in_v(x - 1) or _in_v(x + 1):
					marks.set_cell(cell, 0, MARK_CROSS_H)
				elif _centre_row(h_roads, y) and x % 2 == 0:
					marks.set_cell(cell, 0, MARK_HDASH)
			elif in_v and not in_h:
				if _in_h(y - 1) or _in_h(y + 1):
					marks.set_cell(cell, 0, MARK_CROSS_V)
				elif _centre_row(v_roads, x) and y % 2 == 0:
					marks.set_cell(cell, 0, MARK_VDASH)
			
			# Sidewalk edge + inner corners (index = edges + 16 * corners, see generate_assets.py)
			var n = _road_clamped(x, y - 1)
			var e = _road_clamped(x + 1, y)
			var s = _road_clamped(x, y + 1)
			var w = _road_clamped(x - 1, y)
			var edge = (0 if n else 1) | (0 if e else 2) | (0 if s else 4) | (0 if w else 8)
			var corner = 0
			if n and w and not _road_clamped(x - 1, y - 1): corner |= 1
			if n and e and not _road_clamped(x + 1, y - 1): corner |= 2
			if s and w and not _road_clamped(x - 1, y + 1): corner |= 4
			if s and e and not _road_clamped(x + 1, y + 1): corner |= 8
			var index = edge + 16 * corner
			if index != 0:
				edges.set_cell(cell, 0, Vector2i(index % 16, 1 + index / 16))


func _centre_row(roads: Array[int], v: int) -> bool:
	for r in roads:
		if v == r + 1:
			return true
	return false


# ==================================================
# Blocks: houses, parks and forest
# ==================================================
func _segments(roads: Array[int], length: int) -> Array:
	var out = []
	var start = 0
	for r in roads:
		out.append(Vector2i(start, r))
		start = r + 3
	out.append(Vector2i(start, length))
	return out


func _build_blocks() -> void:
	var xs = _segments(v_roads, W)
	var ys = _segments(h_roads, H)
	var first_block = true
	for i in xs.size():
		for j in ys.size():
			var rect = Rect2i(xs[i].x, ys[j].x, xs[i].y - xs[i].x, ys[j].y - ys[j].x)
			var inner = i > 0 and i < xs.size() - 1 and j > 0 and j < ys.size() - 1
			if not inner:
				_forest(rect, rect.size.x * rect.size.y / 110, rect.size.x * rect.size.y / 260, rect.size.x * rect.size.y / 600)
				continue
			var roll = rng.randf()
			if first_block or roll < 0.55:
				_houses_block(rect, true)
			elif roll < 0.78:
				_park_block(rect)
			else:
				_houses_block(rect, false)
			first_block = false


func _houses_block(rect: Rect2i, both_rows: bool) -> void:
	_house_row(rect, true)
	if both_rows:
		_house_row(rect, false)
	else:
		_pond(rect)
	_forest(rect, rng.randi_range(2, 4), rng.randi_range(5, 9), rng.randi_range(1, 3))


func _house_row(rect: Rect2i, top: bool) -> void:
	var cursor = rect.position.x + 2 + rng.randi_range(0, 3)
	var layouts = HOUSE_SIZES.keys()
	for n in 4:
		var layout = layouts[rng.randi() % layouts.size()]
		var size: Vector2i = HOUSE_SIZES[layout]
		if cursor + size.x > rect.end.x - 2:
			break
		if rng.randf() < 0.15:          # an empty lot
			cursor += size.x + rng.randi_range(2, 4)
			continue
		var y = rect.position.y + 2 if top else rect.end.y - 2 - size.y
		_house(layout, "N" if top else "S", cursor, y)
		cursor += size.x + rng.randi_range(2, 5)


func _house(layout: String, door: String, x: int, y: int) -> bool:
	var size: Vector2i = HOUSE_SIZES[layout]
	var w = size.x
	var h = size.y
	if door == "E" or door == "W":
		w = size.y
		h = size.x
	if not _area_free(x, y, w, h, 1):
		return false
	var path = "res://houses/variants/h_%s_%s_%d.tscn" % [layout, door, rng.randi_range(0, 3)]
	var scene = load(path)
	if scene == null:
		return false
	var house = scene.instantiate()
	house.position = Vector2(x * TILE, y * TILE)
	generated.add_child(house)
	_mark(x, y, w, h, 1)
	_mark(x, y, w, h, 0)
	_house_count += 1
	return true


func _park_block(rect: Rect2i) -> void:
	_pond(rect)
	if rng.randf() < 0.4:
		_house(HOUSE_SIZES.keys()[rng.randi() % 3], "N", rect.position.x + 2 + rng.randi_range(0, 4), rect.position.y + 2)
	_forest(rect, rng.randi_range(5, 8), rng.randi_range(10, 16), rng.randi_range(2, 4))


func _pond(rect: Rect2i) -> void:
	var w = rng.randi_range(6, 10)
	var h = rng.randi_range(4, 6)
	for attempt in 12:
		var x = rng.randi_range(rect.position.x + 3, rect.end.x - w - 3)
		var y = rng.randi_range(rect.position.y + 3, rect.end.y - h - 3)
		if _area_free(x, y, w, h, 1):
			for yy in range(y, y + h):
				for xx in range(x, x + w):
					terrain.set_cell(Vector2i(xx, yy), SRC_SPRITE, Vector2i(2, 0))   # water (solid)
			_mark(x, y, w, h, 1)
			_mark(x, y, w, h, 0)
			return


func _forest(rect: Rect2i, big: int, small: int, rocks: int) -> void:
	for i in big:
		_place_nature(BIG_TREES[rng.randi() % BIG_TREES.size()], rect)
	for i in small:
		_place_nature(BUSHES[rng.randi() % BUSHES.size()], rect)
	for i in rocks:
		_place_nature("rocks", rect)


func _place_nature(kind: String, rect: Rect2i) -> bool:
	var t: Array = TEMPLATES[kind]
	var w: int = t[2]
	var h: int = t[3]
	if rect.end.x - w < rect.position.x or rect.end.y - h < rect.position.y:
		return false
	for attempt in 40:
		var x = rng.randi_range(rect.position.x, rect.end.x - w)
		var y = rng.randi_range(rect.position.y, rect.end.y - h)
		if not _area_free(x, y, w, h, 0):
			continue
		for dy in h:
			for dx in w:
				terrain.set_cell(Vector2i(x + dx, y + dy), SRC_GREENERY, Vector2i(t[0] + dx, t[1] + dy))
		var center = Vector2((x + w / 2.0) * TILE, (y + h / 2.0) * TILE)
		_add_occluder(center, t[4])
		var shadow = ShadowCaster.new()
		shadow.height = t[5]
		shadow.footprint = Vector2(t[6], t[7])
		shadow.is_static = true
		shadow.position = center
		generated.add_child(shadow)
		_mark(x, y, w, h, 0)
		return true
	return false


## Light occluder (only the car headlights still use real light shadows).
func _add_occluder(center: Vector2, radius: float) -> void:
	var polygon: OccluderPolygon2D = _occluder_cache.get(radius)
	if polygon == null:
		polygon = OccluderPolygon2D.new()
		var points = PackedVector2Array()
		for i in 8:
			points.append(Vector2.from_angle(TAU * i / 8.0 + PI / 8.0) * radius)
		polygon.polygon = points
		_occluder_cache[radius] = polygon
	var occluder = LightOccluder2D.new()
	occluder.occluder = polygon
	occluder.position = center
	generated.add_child(occluder)


# ==================================================
# Street lamps along both sides of every road
# ==================================================
func _place_lamps() -> void:
	var scene = load("res://lamps/street_lamp.tscn")
	if scene == null:
		return
	var spacing = 11
	for r in h_roads:
		for side in 2:
			var y = r - 1 if side == 0 else r + 3
			var x = 3 + side * (spacing / 2) + rng.randi_range(0, 2)
			while x < W - 3:
				if not _near_cross_road(x, v_roads):
					_lamp(scene, x, y)
				x += spacing
	for r in v_roads:
		for side in 2:
			var x = r - 1 if side == 0 else r + 3
			var y = 3 + side * (spacing / 2) + rng.randi_range(0, 2)
			while y < H - 3:
				if not _near_cross_road(y, h_roads):
					_lamp(scene, x, y)
				y += spacing


func _near_cross_road(v: int, roads: Array[int]) -> bool:
	for r in roads:
		if v >= r - 3 and v <= r + 5:
			return true
	return false


func _lamp(scene: PackedScene, x: int, y: int) -> void:
	if not _in_map(x, y) or solid[_idx(x, y)] == 1 or _is_road(x, y):
		return
	var lamp = scene.instantiate()
	lamp.position = _tile_center(x, y)
	generated.add_child(lamp)


# ==================================================
# Player start, cars, boxes, zombies
# ==================================================
func _lane_point(horizontal: bool, road_index: int, along_tile: int, lane: int) -> Vector2:
	# Lane centres sit 14 and 34 px into a 48px road (sidewalks take the outer 4px)
	var across = (h_roads[road_index] if horizontal else v_roads[road_index]) * TILE + (14.0 if lane == 0 else 34.0)
	var along = along_tile * TILE + TILE / 2.0
	return Vector2(along, across) if horizontal else Vector2(across, along)


func _lane_rotation(horizontal: bool, lane: int) -> float:
	if horizontal:
		return PI if lane == 0 else 0.0
	return -PI / 2.0 if lane == 0 else PI / 2.0


## Tiles along a road that are away from junctions
func _straight_tiles(horizontal: bool, margin: int = 4) -> Array[int]:
	var out: Array[int] = []
	var length = W if horizontal else H
	var crossing = v_roads if horizontal else h_roads
	for t in range(10, length - 10):
		var ok = true
		for c in crossing:
			if t >= c - margin and t <= c + 3 + margin:
				ok = false
		if ok:
			out.append(t)
	return out


func _place_actors() -> void:
	var car_scene = load("res://vehicles/car.tscn")
	var box_scene = load("res://assets/misc/box.tscn")
	var zombie_scene = load("res://enemies/enemy.tscn")
	var pickup_scene = load("res://pickups/pickup.tscn")
	
	# Player start on a road, with a car just down the street
	var start_road = rng.randi() % h_roads.size()
	var straight_h = _straight_tiles(true)
	var tiles: Array = straight_h.filter(func(t): return straight_h.has(t + 8))
	if tiles.is_empty():
		tiles = [W / 2]
	var start_tile: int = tiles[rng.randi() % tiles.size()]
	start_position = _lane_point(true, start_road, start_tile, 1)
	var cars_at: Array[Vector2] = []
	var first_car_pos = _lane_point(true, start_road, start_tile + 8, 1)
	_car(car_scene, first_car_pos, _lane_rotation(true, 1))
	cars_at.append(first_car_pos)
	
	for i in 5:
		var horizontal = rng.randf() < 0.5
		var roads = h_roads if horizontal else v_roads
		var ri = rng.randi() % roads.size()
		var straight = _straight_tiles(horizontal)
		var lane = rng.randi() % 2
		var pos = _lane_point(horizontal, ri, straight[rng.randi() % straight.size()], lane)
		if pos.distance_to(start_position) < 150.0:
			continue
		var too_close = false
		for c in cars_at:
			if c.distance_to(pos) < 80.0:
				too_close = true
		if too_close:
			continue
		cars_at.append(pos)
		_car(car_scene, pos, _lane_rotation(horizontal, lane))
	
	# A little starting kit lying in the road
	if pickup_scene:
		_pickup(pickup_scene, "res://inventory/items/bullets.tres", start_position + Vector2(-30, -3), 10)
		_pickup(pickup_scene, "res://inventory/items/apple.tres", start_position + Vector2(-48, 4), 1)
	
	# Boxes and zombies in free ground
	var yard: Array[Vector2i] = []
	var road: Array[Vector2i] = []
	for y in range(3, H - 3):
		for x in range(3, W - 3):
			if solid[_idx(x, y)] == 1:
				continue
			if _is_road(x, y):
				road.append(Vector2i(x, y))
			elif blocked[_idx(x, y)] == 0:
				yard.append(Vector2i(x, y))
	_shuffle(yard)
	_shuffle(road)
	
	var placed: Array[Vector2i] = []
	if box_scene:
		for c in yard:
			if placed.size() >= 10:
				break
			if _far_from(placed, c, 6):
				placed.append(c)
				var box = box_scene.instantiate()
				box.position = _tile_center(c.x, c.y)
				generated.add_child(box)
	
	if zombie_scene:
		var count = W * H / 380
		var zombies: Array[Vector2i] = []
		for c in yard + road:
			if zombies.size() >= count:
				break
			if _tile_center(c.x, c.y).distance_to(start_position) < 380.0:
				continue
			if _far_from(zombies, c, 7):
				zombies.append(c)
				var zombie = zombie_scene.instantiate()
				zombie.wander = zombies.size() % 2 == 1
				zombie.position = _tile_center(c.x, c.y)
				generated.add_child(zombie)


func _car(scene: PackedScene, pos: Vector2, rot: float) -> void:
	if scene == null:
		return
	var car = scene.instantiate()
	car.z_index = 1
	car.position = pos
	car.rotation = rot
	generated.add_child(car)


func _pickup(scene: PackedScene, item_path: String, pos: Vector2, amount: int) -> void:
	var pickup = scene.instantiate()
	pickup.item = load(item_path)
	pickup.amount = amount
	pickup.position = pos
	generated.add_child(pickup)


func _far_from(list: Array[Vector2i], c: Vector2i, distance: float) -> bool:
	for o in list:
		if Vector2(o - c).length() < distance:
			return false
	return true


func _shuffle(list: Array[Vector2i]) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j = rng.randi() % (i + 1)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp


# ==================================================
# Invisible walls around the map
# ==================================================
func _build_bounds() -> void:
	var body = StaticBody2D.new()
	body.name = "Bounds"
	var pw = W * TILE
	var ph = H * TILE
	var boxes = [
		[Vector2(pw / 2.0, -16), Vector2(pw + 64, 32)],
		[Vector2(pw / 2.0, ph + 16), Vector2(pw + 64, 32)],
		[Vector2(-16, ph / 2.0), Vector2(32, ph + 64)],
		[Vector2(pw + 16, ph / 2.0), Vector2(32, ph + 64)],
	]
	for b in boxes:
		var shape = CollisionShape2D.new()
		var rect = RectangleShape2D.new()
		rect.size = b[1]
		shape.shape = rect
		shape.position = b[0]
		body.add_child(shape)
	generated.add_child(body)
