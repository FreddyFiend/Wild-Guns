extends CharacterBody2D

const Sfx = preload("res://sfx.gd")
const ShadowCaster = preload("res://shadow_caster.gd")

# ======================
# Node References
# ======================
@onready var camera = $Camera2D
@onready var headlight1 = $Headlight_1
@onready var headlight2 = $Headlight_2
@onready var _lines = get_tree().current_scene.get_node("Lines")

@onready var _front_left_wheel_line = Line2D
@onready var _front_right_wheel_line = Line2D
@onready var _rear_left_wheel_line = Line2D
@onready var _rear_right_wheel_line = Line2D

# ======================
# State
# ======================
var active = false
var car_zone = false
var is_drifting = false
var _noise_timer = 0.0
var _crash_cooldown = 0.0
var _engine: AudioStreamPlayer2D

var turn = 0.0
var steer_direction = 0.0
var acceleration = Vector2.ZERO
var front_wheel = Vector2.ZERO
var rear_wheel = Vector2.ZERO
var direction = Vector2.ZERO

var angular_velocity = 0.0
var angular_damping = 3.0
var inertia = 800.0

# ======================
# Tuning
# ======================
var engine_power = 400.0
var braking = -450.0
var max_speed_reverse = 250.0
var push = 100.0

var friction = -0.9
var drag = -0.0015

var wheel_base = 20.0
var steering_angle = 12.0

var slip_speed = 160.0
var traction_fast = 0.1
var traction_slow = 0.7
var traction = 0.7


# ===========================
# Drift Lines
# ============================
var max_drift_points := 60          # how long each skid mark is
var drift_lines: Array[Line2D] = [] # keeps track of all created lines


# ==================================================
# Main Loop
# ==================================================
func _ready():
	var shadow = ShadowCaster.new()
	shadow.height = 12.0
	shadow.footprint = Vector2(14, 7)
	shadow.max_length = 45.0
	add_child(shadow)
	
	var stream = Sfx.get_stream("engine")
	if stream is AudioStreamWAV:
		stream = stream.duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = stream.data.size() / 2   # 16-bit mono samples
		_engine = AudioStreamPlayer2D.new()
		_engine.stream = stream
		_engine.volume_db = -16.0
		_engine.max_distance = 450.0
		add_child(_engine)


func _update_engine_sound():
	if _engine == null:
		return
	if active:
		if not _engine.playing:
			_engine.play()
		var speed_t = clamp(velocity.length() / 300.0, 0.0, 1.0)
		_engine.pitch_scale = 0.7 + speed_t * 1.6
		_engine.volume_db = -17.0 + speed_t * 7.0
	elif _engine.playing:
		_engine.stop()


func _physics_process(delta):
	_crash_cooldown -= delta
	_update_engine_sound()
	acceleration = Vector2.ZERO
	var enter = Input.is_action_just_pressed("ui_text_newline")
	
	headlight1.hide()
	headlight2.hide()
	
	if active:
		headlight1.show()
		headlight2.show()
		
		# Engine noise: zombies hear a running car, louder the faster it goes
		_noise_timer -= delta
		if _noise_timer <= 0.0:
			get_tree().call_group("zombies", "hear", global_position, 80.0 + velocity.length() * 0.5)
			_noise_timer = 0.4
		
		get_input(delta)
		calculate_steering(delta)
		
		var drone = 0.7 - velocity.length() / 1000.0
		camera.zoom = Vector2(drone, drone)
	else:
		# Free rotation when not driven
		rotation += angular_velocity * delta
		angular_velocity = lerp(angular_velocity, 0.0, angular_damping * delta)
	
	apply_friction()
	velocity += acceleration * delta
	
	move_and_slide()
	apply_collision()
	
	# Enter / Exit
	if enter:
		if car_zone and not active:
			get_tree().current_scene.remove_player()
			active = true
			$Camera2D.make_current()
		elif active:
			get_tree().current_scene.add_player(self)
			active = false
			angular_velocity = 0.0
	


# ==================================================
# Input
# ==================================================
func get_input(delta):
	turn = Input.get_axis("ui_left", "ui_right")
	steer_direction = turn * deg_to_rad(steering_angle)
	
	if Input.is_action_pressed("ui_up"):
		acceleration = transform.x * engine_power
	if Input.is_action_pressed("ui_down"):
		acceleration = transform.x * braking


# ==================================================
# Steering
# ==================================================
func calculate_steering(delta):
	rear_wheel = position - transform.x * wheel_base / 2.0
	front_wheel = position + transform.x * wheel_base / 2.0
	
	rear_wheel += velocity * delta
	front_wheel += velocity.rotated(steer_direction) * delta
	
	var new_heading = (front_wheel - rear_wheel).normalized()
	traction = traction_slow
	
	if velocity.length() > slip_speed and turn:
		traction = traction_fast
		
		if not is_drifting:
			add_drift_line()
			is_drifting = true
		else:
			draw_drift_line()
	else:
		is_drifting = false
	
	var d = new_heading.dot(velocity.normalized())
	
	if d > 0:
		velocity = velocity.lerp(new_heading * velocity.length(), traction)
	if d < 0:
		velocity = -new_heading * min(velocity.length(), max_speed_reverse)
	
	rotation = new_heading.angle()


# ==================================================
# Friction
# ==================================================
func apply_friction():
	if velocity.length() < 5:
		velocity = Vector2.ZERO
		return
	
	var friction_force = velocity * friction
	var drag_force = velocity * velocity.length() * drag
	
	if velocity.length() < 100:
		friction_force *= 3
	
	if not active:
		friction_force *= 2.5
	
	acceleration += drag_force + friction_force


# ==================================================
# Collision (push + torque)
# ==================================================
func apply_collision():
	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()
		
		if collider == null or collider == self:
			continue
		
		var normal = collision.get_normal()
		var push_dir = -normal
		
		# Safely get the other body's velocity
		var other_velocity = Vector2.ZERO
		if collider is CharacterBody2D:
			other_velocity = collider.velocity
		elif collider is RigidBody2D:
			other_velocity = collider.linear_velocity
		
		var relative_velocity = velocity - other_velocity
		var impact_speed = relative_velocity.dot(push_dir)
		
		if impact_speed < 0:
			continue
		
		var strength = impact_speed * 0.8
		var impulse = push_dir * strength
		
		if impact_speed > 60.0 and _crash_cooldown <= 0.0:
			_crash_cooldown = 0.25
			Sfx.play(self, "car_crash", collision.get_position(), clamp(-14.0 + impact_speed / 25.0, -14.0, 2.0), randf_range(0.9, 1.1), 700.0)
			get_tree().call_group("zombies", "hear", global_position, 160.0 + impact_speed)
		
		# ----- Zombies: knock back and hurt (only hard hits do damage) -----
		if collider.has_method("take_damage"):
			var damage = max(impact_speed - 50.0, 0.0) * 0.5
			collider.take_damage(damage, impulse * 0.6)
			velocity -= impulse * 0.1
			continue
		
		# ----- Other cars (CharacterBody2D) -----
		if collider is CharacterBody2D:
			collider.velocity += impulse
			velocity -= impulse * 0.6
			
			if not collider.active:
				var hit_offset = collision.get_position() - collider.global_position
				var torque = hit_offset.x * impulse.y - hit_offset.y * impulse.x
				collider.angular_velocity += torque / collider.inertia
		
		# ----- Boxes / props (RigidBody2D) -----
		elif collider is RigidBody2D:
			var hit_offset = collision.get_position() - collider.global_position
			collider.apply_impulse(impulse, hit_offset)
			velocity -= impulse * 0.5

# ==================================================
# Drift Lines
# ==================================================
func add_drift_line():
	_front_left_wheel_line = _create_line()
	_front_right_wheel_line = _create_line()
	_rear_left_wheel_line = _create_line()
	_rear_right_wheel_line = _create_line()
	
	_lines.add_child(_front_left_wheel_line)
	_lines.add_child(_front_right_wheel_line)
	_lines.add_child(_rear_left_wheel_line)
	_lines.add_child(_rear_right_wheel_line)
	
	# Keep track of them
	drift_lines.append(_front_left_wheel_line)
	drift_lines.append(_front_right_wheel_line)
	drift_lines.append(_rear_left_wheel_line)
	drift_lines.append(_rear_right_wheel_line)
	
	# Remove very old lines so they don't pile up forever
	while drift_lines.size() > 40:  # 10 sets of 4 lines
		var old_line = drift_lines.pop_front()
		if is_instance_valid(old_line):
			old_line.queue_free()


func _create_line() -> Line2D:
	var line = Line2D.new()
	line.width = 1.5
	line.default_color = Color(1, 1, 1, 0.55)
	return line


func draw_drift_line():
	if not is_instance_valid(_front_left_wheel_line):
		return
	
	_front_left_wheel_line.add_point(global_position - transform.y * 6 + transform.x * 10)
	_front_right_wheel_line.add_point(global_position + transform.y * 6 + transform.x * 10)
	_rear_left_wheel_line.add_point(global_position - transform.y * 6 - transform.x * 10)
	_rear_right_wheel_line.add_point(global_position + transform.y * 6 - transform.x * 10)
	
	# Limit how long each individual line can grow
	_limit_points(_front_left_wheel_line)
	_limit_points(_front_right_wheel_line)
	_limit_points(_rear_left_wheel_line)
	_limit_points(_rear_right_wheel_line)


func _limit_points(line: Line2D) -> void:
	if line.get_point_count() > max_drift_points:
		line.remove_point(0)

# ==================================================
# Area Signals
# ==================================================
func _on_area_2d_body_entered(body):
	if body.name == "Player":
		car_zone = true


func _on_area_2d_body_exited(body):
	if body.name == "Player":
		car_zone = false
