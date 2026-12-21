extends Area2D

## The item the player receives when walking over this pickup.
@export var item: InvItem
@export var amount: int = 1


func _ready() -> void:
	if item:
		$Sprite2D.texture = item.texture


func _on_body_entered(body: Node2D) -> void:
	# Only the on-foot player has collect(); cars, boxes and enemies are ignored.
	if item and body.has_method("collect") and body.collect(item, amount):
		queue_free()
