extends CharacterBody2D

# Zombie: stands still or wanders very slowly until it HEARS something
# (footsteps, gunshots, a running engine), then walks toward the sound
# and attacks the player if it reaches them.

const Blood = preload("res://blood.gd")
const Sfx = preload("res://sfx.gd")
const ShadowCaster = preload("res://shadow_caster.gd")

enum State { IDLE, WANDER, CHASE, DEAD }

@export var wander := true             # false = stands in place until it hears you
@export var max_health := 60.0
@export var wander_speed := 8.0
@export var chase_speed := 34.0        # slower than the player (50)
@export var attack_damage := 10.0
@export var attack_range := 16.0
@export var attack_cooldown := 1.0
@export var sight_range := 50.0        # once close, it homes in on the player directly
@export var give_up_time := 6.0        # seconds standing at the sound before losing interest
@export var max_chase_time := 20.0

const ACCEL := 250.0                   # also how fast knockback wears off
const WALK_FRAMES := [1, 3, 2, 3]      # sprite sheet frames; 0 = standing, 4 = corpse
const CORPSE_FRAME := 4

var state: State = State.IDLE
var home_state: State = State.IDLE
var health := 0.0
var target := Vector2.ZERO
var wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _lose_timer := 0.0
var _chase_timer := 0.0
var _attack_timer := 0.0
var _anim_time := 0.0
var _groan_timer := 0.0
var _hurt_sound_cd := 0.0
var _shadow: Node2D

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("zombies")
	health = max_health
	home_state = State.WANDER if wander else State.IDLE
	state = home_state
	_wander_timer = randf_range(1.0, 4.0)
	_groan_timer = randf_range(3.0, 12.0)
	_shadow = ShadowCaster.new()
	_shadow.height = 22.0
	_shadow.footprint = Vector2(6, 4)
	add_child(_shadow)


## Called (via the "zombies" group) whenever something makes noise.
func hear(pos: Vector2, radius: float) -> void:
	if state == State.DEAD:
		return
	if global_position.distance_to(pos) > radius:
		return
	target = pos
	_lose_timer = 0.0
	if state != State.CHASE:
		state = State.CHASE
		_chase_timer = 0.0
		_groan()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	_attack_timer -= delta
	_hurt_sound_cd -= delta
	_groan_timer -= delta
	if _groan_timer <= 0.0:
		_groan_timer = randf_range(3.0, 6.0) if state == State.CHASE else randf_range(7.0, 16.0)
		var player = get_tree().get_first_node_in_group("player")
		if player and global_position.distance_to(player.global_position) < 350.0:
			_groan()
	var desired := Vector2.ZERO
	
	match state:
		State.WANDER:
			_wander_timer -= delta
			if _wander_timer <= 0.0:
				if wander_dir == Vector2.ZERO:
					wander_dir = Vector2.from_angle(randf() * TAU)   # walk a bit
					_wander_timer = randf_range(2.0, 4.0)
				else:
					wander_dir = Vector2.ZERO                         # then stand still
					_wander_timer = randf_range(2.0, 5.0)
			desired = wander_dir * wander_speed
		
		State.CHASE:
			desired = _chase(delta)
	
	if desired != Vector2.ZERO:
		sprite.rotation = desired.angle() + PI / 2.0
		_anim_time += delta * (7.0 if state == State.CHASE else 3.0)
		sprite.frame = WALK_FRAMES[int(_anim_time) % WALK_FRAMES.size()]
	else:
		sprite.frame = 0
	velocity = velocity.move_toward(desired, ACCEL * delta)
	move_and_slide()


func _chase(delta: float) -> Vector2:
	_chase_timer += delta
	var player = get_tree().get_first_node_in_group("player")
	
	var sees_player = false
	if player and global_position.distance_to(player.global_position) <= sight_range:
		sees_player = true
		target = player.global_position
		_lose_timer = 0.0
	
	# Bite the player when close enough
	if player and _attack_timer <= 0.0 \
			and global_position.distance_to(player.global_position) <= attack_range:
		player.take_damage(attack_damage)
		_attack_timer = attack_cooldown
	
	var to_target = target - global_position
	var arrived = to_target.length() <= 6.0
	if arrived and not sees_player:
		_lose_timer += delta
	
	if _lose_timer >= give_up_time or _chase_timer >= max_chase_time:
		state = home_state
		wander_dir = Vector2.ZERO
		_wander_timer = randf_range(1.0, 3.0)
		return Vector2.ZERO
	
	if arrived:
		return Vector2.ZERO
	return to_target.normalized() * chase_speed


func _groan() -> void:
	Sfx.play(self, "groan1" if randf() < 0.5 else "groan2", global_position, -4.0, randf_range(0.8, 1.15), 380.0)


func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if state == State.DEAD:
		return
	velocity += knockback
	if amount <= 0.0:
		return  # a bump that doesn't hurt: no blood
	health -= amount
	
	if health <= 0.0:
		_die(knockback)
		return
	
	Blood.hit(self, global_position, knockback, int(clamp(amount / 3.0, 4.0, 14.0)))
	if _hurt_sound_cd <= 0.0:
		_hurt_sound_cd = 0.15
		Sfx.play(self, "zombie_hurt", global_position, -3.0, randf_range(0.85, 1.15), 400.0)
	sprite.modulate = Color(1, 0.5, 0.5)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.2)
	
	if state != State.CHASE:
		var player = get_tree().get_first_node_in_group("player")
		if player:
			hear(player.global_position, INF)


func _die(knockback: Vector2 = Vector2.ZERO) -> void:
	state = State.DEAD
	remove_from_group("zombies")
	$CollisionShape2D.set_deferred("disabled", true)
	if _shadow:
		_shadow.queue_free()
	Blood.death(self, global_position, knockback)
	Sfx.play(self, "zombie_death", global_position, -2.0, randf_range(0.9, 1.1), 450.0)
	# Leave a corpse for a while, then fade it out
	sprite.frame = CORPSE_FRAME
	sprite.modulate = Color(0.85, 0.85, 0.85)
	var tween = create_tween()
	tween.tween_interval(6.0)
	tween.tween_property(sprite, "modulate:a", 0.0, 3.0)
	tween.tween_callback(queue_free)
