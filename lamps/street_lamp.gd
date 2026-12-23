extends Node2D
## A street lamp that switches on at night (DayNight calls set_night()).
## Its light casts shadows from everything that has a LightOccluder2D.

const ShadowCaster = preload("res://shadow_caster.gd")

static var _light_texture: GradientTexture2D

## 0..1, how brightly the lamp is lit (read by shadow_caster.gd)
var intensity := 0.0

@onready var light: PointLight2D = $Light


func _ready() -> void:
	add_to_group("lamps")
	ShadowCaster.register_lamp(self)
	var pole_shadow = ShadowCaster.new()
	pole_shadow.height = ShadowCaster.LAMP_HEIGHT
	pole_shadow.footprint = Vector2(2, 2)
	pole_shadow.is_static = true
	add_child(pole_shadow)
	if _light_texture == null:
		var gradient = Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(1, 1, 1, 0))
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = gradient
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
		_light_texture.width = 128
		_light_texture.height = 128
	light.texture = _light_texture
	var scene = get_tree().current_scene
	var day_night = scene.get_node_or_null("DayNight") if scene else null
	set_night(day_night.night if day_night else 0.0)


## amount: 0 = broad daylight, 1 = full night
func _exit_tree() -> void:
	ShadowCaster.unregister_lamp(self)


func set_night(amount: float) -> void:
	var on = clamp((amount - 0.3) / 0.4, 0.0, 1.0)
	intensity = on
	light.energy = on * 1.1
	light.visible = on > 0.02
