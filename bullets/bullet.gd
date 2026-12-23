extends Area2D

const Sfx = preload("res://sfx.gd")

@export var speed := 380.0
@export var damage := 25.0
@export var lifetime := 1.2

## Set by the shooter before the bullet is added to the scene.
var direction := Vector2.RIGHT


func _ready() -> void:
	rotation = direction.angle()
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("collect"):
		return  # never hit the shooter
	if body.has_method("take_damage"):
		body.take_damage(damage, direction * 60.0)
	else:
		Sfx.play(self, "impact", global_position, -4.0, randf_range(0.9, 1.2), 500.0)
		if body is RigidBody2D:
			body.apply_impulse(direction * 25.0, global_position - body.global_position)
	queue_free()
