extends Resource


class_name InvItem

@export var id: String = ""
@export var name: String = ""
@export var texture: Texture2D
@export var max_stack: int = 10
## Eating this restores this much hunger (0 = not food) and this much health.
@export var food_value: float = 0.0
@export var heal_value: float = 0.0
