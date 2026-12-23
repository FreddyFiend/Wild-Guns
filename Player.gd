extends CharacterBody2D

const Blood = preload("res://blood.gd")
const Sfx = preload("res://sfx.gd")
const ShadowCaster = preload("res://shadow_caster.gd")

const SPEED = 50.0
const MAX_HEALTH = 100.0
const MAX_HUNGER = 100.0
const HUNGER_DRAIN = 0.25          # per second (about 7 minutes from full to empty)
const STARVE_DAMAGE = 2.0          # taken every STARVE_INTERVAL seconds at 0 hunger
const STARVE_INTERVAL = 2.0
const REGEN_RATE = 0.4             # health per second while well fed and not recently hurt
const REGEN_DELAY = 4.0
const SHOOT_COOLDOWN = 0.3
const WALK_NOISE_RADIUS = 70.0
const WALK_NOISE_INTERVAL = 0.4
const SHOT_NOISE_RADIUS = 220.0

## Survive the player being swapped out when entering / leaving a car.
static var saved_health := MAX_HEALTH
static var saved_hunger := MAX_HUNGER

var direction = Vector2()
var active = true
var health := MAX_HEALTH
var hunger := MAX_HUNGER
var dead := false
var _shoot_timer := 0.0
var _step_timer := 0.0
var _starve_timer := 0.0
var _since_hit := 99.0
var _hud_timer := 0.0
var _notice := ""
var _notice_timer := 0.0
var _recoil := 0.0
var _hud: Label
var _flash_light: PointLight2D
var _glow: PointLight2D
@onready var animation = $AnimationPlayer
@onready var bullet_scene: PackedScene = preload("res://bullets/bullet.tscn")

@export var inv: Inv

func _on_ready():
	$Camera2D.make_current()
	add_to_group("player")
	health = saved_health
	hunger = saved_hunger
	_build_hud()
	_build_flash_light()
	_build_glow()
	var shadow = ShadowCaster.new()
	shadow.height = 22.0
	shadow.footprint = Vector2(6, 4)
	add_child(shadow)
	if inv:
		inv.updated.connect(_update_hud)
	_update_hud()

## Called by pickups. Returns true if the item fit in the inventory.
func collect(item: InvItem, amount: int = 1) -> bool:
	var ok = inv != null and inv.add(item, amount)
	if ok:
		Sfx.play(self, "pickup", global_position, -6.0)
	return ok

func _physics_process(delta):
	if dead:
		return
	_shoot_timer = max(_shoot_timer - delta, 0.0)
	_since_hit += delta
	_update_survival(delta)
	_update_recoil(delta)
	if(active):
		movement(delta)
	else: 
		pass	
	
	_hud_timer -= delta
	_notice_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_update_hud()

func _unhandled_input(event):
	if not active or dead:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		shoot()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		eat_best()

func movement(delta):
	direction.x = Input.get_axis("ui_left", "ui_right")
	direction.y = Input.get_axis("ui_up", "ui_down")
	if direction.x || direction.y: 
		$Sprite2D.rotation =  atan2(direction.x, direction.y * -1)
		animation.play('run')
		velocity = direction.normalized() * SPEED
		_step_timer -= delta
		if _step_timer <= 0.0:
			make_noise(WALK_NOISE_RADIUS)
			_step_timer = WALK_NOISE_INTERVAL
	else:
		velocity.y = move_toward(velocity.y, 0, SPEED)
		velocity.x = move_toward(velocity.x, 0, SPEED)
		_step_timer = 0.0
	move_and_slide()


# ==================================================
# Hunger, starvation and slow healing
# ==================================================
func _update_survival(delta: float) -> void:
	hunger = max(hunger - HUNGER_DRAIN * delta, 0.0)
	saved_hunger = hunger
	
	if hunger <= 0.0:
		_starve_timer += delta
		if _starve_timer >= STARVE_INTERVAL:
			_starve_timer = 0.0
			_hurt(STARVE_DAMAGE, true)
	else:
		_starve_timer = 0.0
		if hunger >= 50.0 and health < MAX_HEALTH and _since_hit >= REGEN_DELAY:
			health = min(health + REGEN_RATE * delta, MAX_HEALTH)
			saved_health = health


## Eat the first food item in the inventory (key E).
func eat_best() -> bool:
	if inv == null:
		return false
	for i in inv.items.size():
		var item = inv.items[i]
		if item != null and item.food_value > 0.0:
			return eat_slot(i)
	_say("No food")
	return false


## Eat the food in one specific inventory slot (also used by clicking it in the inventory).
func eat_slot(slot: int) -> bool:
	if inv == null or dead:
		return false
	var item = inv.items[slot] if slot >= 0 and slot < inv.items.size() else null
	if item == null or item.food_value <= 0.0:
		return false
	if hunger >= MAX_HUNGER - 0.5 and health >= MAX_HEALTH - 0.5:
		_say("Not hungry")
		return false
	inv.remove_at(slot, 1)
	hunger = min(hunger + item.food_value, MAX_HUNGER)
	health = min(health + item.heal_value, MAX_HEALTH)
	saved_hunger = hunger
	saved_health = health
	Sfx.play(self, "eat", global_position, -3.0)
	_say("Ate " + item.name)
	_update_hud()
	return true


# ==================================================
# Shooting (needs a pistol and bullets in the inventory)
# ==================================================
func shoot():
	if _shoot_timer > 0.0 or inv == null:
		return
	if not inv.has_item("pistol"):
		return
	if not inv.remove_item("bullet", 1):
		_shoot_timer = SHOOT_COOLDOWN
		Sfx.play(self, "empty", global_position, -4.0)
		_say("Out of ammo")
		return
	_shoot_timer = SHOOT_COOLDOWN
	
	var aim = get_global_mouse_position() - global_position
	if aim.length() < 1.0:
		aim = Vector2.UP.rotated($Sprite2D.rotation)
	aim = aim.normalized()
	$Sprite2D.rotation = aim.angle() + PI / 2.0
	
	var bullet = bullet_scene.instantiate()
	bullet.direction = aim
	bullet.global_position = global_position + aim * 10.0
	get_parent().add_child(bullet)
	
	_muzzle_flash(aim)
	_eject_casing(aim)
	_recoil = 2.5
	Sfx.play(self, "shot", global_position, 0.0, randf_range(0.95, 1.05), 900.0)
	make_noise(SHOT_NOISE_RADIUS)


func _muzzle_flash(aim: Vector2) -> void:
	# Bright star at the muzzle...
	var flash = Polygon2D.new()
	flash.polygon = PackedVector2Array([Vector2(-1, 0), Vector2(3, -2.5), Vector2(9, -1), Vector2(15, 0), Vector2(9, 1), Vector2(3, 2.5)])
	flash.color = Color(1.0, 0.92, 0.55)
	flash.z_index = 3
	flash.rotation = aim.angle()
	flash.scale = Vector2(randf_range(0.8, 1.2), randf_range(0.8, 1.3))
	get_parent().add_child(flash)
	flash.global_position = global_position + aim * 9.0
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)
	
	# ...and a quick warm light so it lights up the dark
	if _flash_light:
		_flash_light.energy = 1.4
		create_tween().tween_property(_flash_light, "energy", 0.0, 0.09)


func _eject_casing(aim: Vector2) -> void:
	var casing = Polygon2D.new()
	casing.polygon = PackedVector2Array([Vector2(-1, -0.5), Vector2(1, -0.5), Vector2(1, 0.5), Vector2(-1, 0.5)])
	casing.color = Color(0.85, 0.68, 0.25)
	casing.z_index = 1
	get_parent().add_child(casing)
	var side = aim.rotated(PI / 2.0)
	casing.global_position = global_position + aim * 4.0 + side * 3.0
	var tween = casing.create_tween().set_parallel(true)
	tween.tween_property(casing, "global_position", casing.global_position + side * randf_range(8.0, 16.0) + aim * randf_range(-4.0, 3.0), 0.35)
	tween.tween_property(casing, "rotation", randf_range(-6.0, 6.0), 0.35)
	tween.chain().tween_property(casing, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(casing.queue_free)


func _build_flash_light() -> void:
	var gradient = Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var tex = GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_flash_light = PointLight2D.new()
	_flash_light.texture = tex
	_flash_light.texture_scale = 1.6
	_flash_light.color = Color(1.0, 0.8, 0.45)
	_flash_light.energy = 0.0
	add_child(_flash_light)


## A soft light around the player so the night is playable (DayNight calls this).
func _build_glow() -> void:
	var gradient = Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var tex = GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	_glow = PointLight2D.new()
	_glow.texture = tex
	_glow.texture_scale = 1.1
	_glow.color = Color(1.0, 0.9, 0.7)
	_glow.energy = 0.0
	add_child(_glow)   # DayNight sets its brightness every frame


## amount: 0 = daylight, 1 = full night
func set_night(amount: float) -> void:
	if _glow:
		_glow.energy = clamp((amount - 0.2) / 0.6, 0.0, 1.0) * 0.5


func _update_recoil(delta: float) -> void:
	if _recoil > 0.05:
		$Camera2D.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _recoil
		_recoil = move_toward(_recoil, 0.0, 14.0 * delta)
	elif _recoil != 0.0:
		_recoil = 0.0
		$Camera2D.offset = Vector2.ZERO


## Zombies within `radius` pixels will hear this and come looking.
func make_noise(radius: float) -> void:
	get_tree().call_group("zombies", "hear", global_position, radius)


# ==================================================
# Health
# ==================================================
func take_damage(amount: float, _knockback: Vector2 = Vector2.ZERO) -> void:
	_hurt(amount, false)


func _hurt(amount: float, quiet: bool) -> void:
	if dead or amount <= 0.0:
		return
	health = max(health - amount, 0.0)
	saved_health = health
	_since_hit = 0.0
	_update_hud()
	if not quiet:
		Blood.hit(self, global_position, Vector2.ZERO, 7)
		Sfx.play(self, "player_hurt", global_position)
	$Sprite2D.modulate = Color(1, 0.3, 0.3)
	create_tween().tween_property($Sprite2D, "modulate", Color.WHITE, 0.25)
	if health <= 0.0:
		_die()


func _die() -> void:
	dead = true
	active = false
	velocity = Vector2.ZERO
	if _hud:
		_hud.text = "YOU DIED" if hunger > 0.0 else "YOU STARVED"
	await get_tree().create_timer(1.2).timeout
	saved_health = MAX_HEALTH
	saved_hunger = MAX_HUNGER
	get_tree().reload_current_scene()


# ==================================================
# HUD (health, food, ammo), built in code
# ==================================================
func _build_hud() -> void:
	var layer = CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(4, 2)
	_hud.add_theme_font_size_override("font_size", 8)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 3)
	layer.add_child(_hud)
	add_child(layer)


func _say(text: String) -> void:
	_notice = text
	_notice_timer = 1.6
	_update_hud()


func _update_hud() -> void:
	if _hud == null or dead:
		return
	var text = "HP %d   Food %d" % [int(health), int(hunger)]
	if inv and inv.has_item("pistol"):
		text += "   Ammo %d" % inv.count_of("bullet")
	if hunger <= 0.0:
		text += "\nSTARVING - press E to eat"
	elif hunger < 25.0:
		text += "\nHungry - press E to eat"
	elif _notice_timer > 0.0:
		text += "\n" + _notice
	if _notice_timer > 0.0 and hunger < 25.0:
		text += "  (" + _notice + ")"
	_hud.text = text
	_hud.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if hunger < 25.0 else Color.WHITE)
