extends RigidBody2D

const ShadowCaster = preload("res://shadow_caster.gd")

var hit_force = 50.0


func _ready():
	var shadow = ShadowCaster.new()
	shadow.height = 14.0
	shadow.footprint = Vector2(7, 7)
	shadow.max_length = 45.0
	add_child(shadow)
