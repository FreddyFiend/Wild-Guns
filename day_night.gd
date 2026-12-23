extends Node
## Day/night cycle. Drives the ambient colour (CanvasModulate), the sun/moon
## (DirectionalLight2D, lighting only; shadows come from shadow_caster.gd),
## the street lamps and the player's glow, and shows a small clock.
##
## time: 0.0 = midnight, 0.25 = dawn, 0.5 = noon, 0.75 = dusk.

const ShadowCaster = preload("res://shadow_caster.gd")

@export var day_length := 720.0                       # real seconds per full 24h day
@export_range(0.0, 1.0) var start_time := 0.9         # the game starts at night (about 21:36)

const NIGHT_COLOR = Color(0.14, 0.16, 0.32)
const DAY_COLOR = Color(0.80, 0.80, 0.82)
const DUSK_COLOR = Color(0.95, 0.62, 0.45)
const MOON_COLOR = Color(0.55, 0.66, 1.0)
const SUN_COLOR = Color(1.0, 0.94, 0.82)

var time := 0.0
var night := 1.0            # 0 = full daylight, 1 = full night

@onready var ambient: CanvasModulate = get_node("../CanvasModulate")
@onready var sun: DirectionalLight2D = get_node("../DirectionalLight2D")
var _clock: Label


func _ready() -> void:
	time = start_time
	sun.shadow_enabled = false     # shadows are drawn by shadow_caster.gd instead
	_build_clock()
	_apply(true)


func _process(delta: float) -> void:
	time = fposmod(time + delta / day_length, 1.0)
	_apply(false)


func _apply(snap: bool) -> void:
	var sun_height = -cos(TAU * time)                       # -1 at midnight, +1 at noon
	var daylight = smoothstep(-0.18, 0.3, sun_height)
	night = 1.0 - daylight
	var twilight = clamp(1.0 - abs(sun_height - 0.05) / 0.3, 0.0, 1.0)
	
	var colour = NIGHT_COLOR.lerp(DAY_COLOR, daylight)
	colour = colour.lerp(DUSK_COLOR, twilight * 0.55)
	ambient.color = colour
	
	# Sun by day, moon by night: the light's direction sets which way shadows fall
	sun.energy = night * 0.30 + daylight * 0.5
	sun.color = MOON_COLOR.lerp(SUN_COLOR, daylight)
	var angle: float
	if sun_height > -0.05:
		angle = lerp(1.2, -1.2, clamp((time - 0.25) / 0.5, 0.0, 1.0))
	else:
		angle = lerp(-1.0, 1.0, clamp(fposmod(time - 0.75, 1.0) / 0.5, 0.0, 1.0))
	sun.rotation = angle if snap else lerp_angle(sun.rotation, angle, 0.05)
	
	# Tell the shadow casters where the sun is: low sun = long shadows, moon = a faint medium one
	var elevation = lerp(40.0, lerp(12.0, 75.0, clamp(sun_height, 0.0, 1.0)), smoothstep(-0.2, 0.1, sun_height))
	ShadowCaster.sun_tan = tan(deg_to_rad(elevation))
	ShadowCaster.sun_dir = Vector2.DOWN.rotated(sun.rotation)
	ShadowCaster.sun_strength = clamp(daylight * 0.5 + night * 0.14, 0.0, 1.0)
	
	get_tree().call_group("lamps", "set_night", night)
	get_tree().call_group("player", "set_night", night)
	_update_clock()


func _build_clock() -> void:
	var layer = CanvasLayer.new()
	_clock = Label.new()
	_clock.position = Vector2(252, 2)
	_clock.add_theme_font_size_override("font_size", 8)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 3)
	layer.add_child(_clock)
	add_child(layer)


func _update_clock() -> void:
	var minutes = int(time * 24.0 * 60.0)
	var label = "Night" if night > 0.7 else ("Day" if night < 0.3 else ("Dawn" if time < 0.5 else "Dusk"))
	_clock.text = "%02d:%02d  %s" % [minutes / 60, minutes % 60, label]
