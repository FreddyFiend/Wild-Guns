extends Node2D
## A house: solid walls, a roof that fades out when you walk inside,
## random food/ammo on the floor, and sometimes a zombie waiting in a room.

const ShadowCaster = preload("res://shadow_caster.gd")

@export var loot_items: Array[InvItem]
@export var loot_amounts: PackedInt32Array
@export var loot_chance := 0.6        # chance for each loot spot to hold something
@export var zombie_chance := 0.7      # chance for each zombie spot to hold a zombie
@export var pickup_scene: PackedScene
@export var zombie_scene: PackedScene

@onready var roof: Sprite2D = $Roof
var _roof_tween: Tween


func _ready() -> void:
	_add_shadow()
	_spawn_loot()
	_spawn_zombies()


func _add_shadow() -> void:
	var area: CollisionShape2D = $Interior/CollisionShape2D
	var shadow = ShadowCaster.new()
	shadow.kind = ShadowCaster.Kind.POLY
	shadow.height = 40.0
	shadow.footprint = area.shape.size / 2.0
	shadow.is_static = true
	shadow.max_length = 100.0
	shadow.position = area.position
	add_child(shadow)


func _spawn_loot() -> void:
	if loot_items.is_empty() or pickup_scene == null:
		return
	for spot in $LootSpots.get_children():
		if randf() > loot_chance:
			continue
		var i = randi() % loot_items.size()
		var pickup = pickup_scene.instantiate()
		pickup.item = loot_items[i]
		pickup.amount = loot_amounts[i] if i < loot_amounts.size() else 1
		pickup.position = spot.position
		add_child(pickup)


func _spawn_zombies() -> void:
	if zombie_scene == null:
		return
	for spot in $ZombieSpots.get_children():
		if randf() > zombie_chance:
			continue
		var zombie = zombie_scene.instantiate()
		zombie.wander = false     # stays put until it hears you
		zombie.position = spot.position
		add_child(zombie)


func _fade_roof(alpha: float) -> void:
	if _roof_tween:
		_roof_tween.kill()
	_roof_tween = create_tween()
	_roof_tween.tween_property(roof, "modulate:a", alpha, 0.2)


func _on_interior_body_entered(body: Node2D) -> void:
	if body.has_method("collect"):   # only the on-foot player
		_fade_roof(0.0)


func _on_interior_body_exited(body: Node2D) -> void:
	if body.has_method("collect"):
		_fade_roof(1.0)
