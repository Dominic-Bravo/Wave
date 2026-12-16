extends CharacterBody3D

const SPEED = 5.0
const JUMP_VELOCITY = 4.5

@export_group("Health")
@export var max_health := 100
var health := 100

@export_group("Camera & Mouse Look")
@export var mouse_sensitivity := 0.0025
@export var min_pitch_deg := -80.0
@export var max_pitch_deg := 80.0

@export_group("Zoom (1st / 3rd Person)")
@export var min_zoom := 0.0
@export var max_zoom := 8.0
@export var zoom_step := 0.5
@export var first_person_threshold := 0.35

@export_group("Roll")
@export var roll_speed := 9.0
@export var roll_duration := 0.55	

@export_group("Animation Names")
@export var idle_anim := "CharacterArmature|Idle"
@export var run_forward_anim := "CharacterArmature|Run"
@export var run_back_anim := "CharacterArmature|Run_Back"
@export var run_left_anim := "CharacterArmature|Run_Left"
@export var run_right_anim := "CharacterArmature|Run_Right"
@export var roll_anim := "CharacterArmature|Roll"
@export var jump_anim := "CharacterArmature|Run"

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visual: Node3D = $Visual
@onready var anim_player: AnimationPlayer = $Visual/Man/AnimationPlayer

var _is_rolling := false
var _roll_timer := 0.0
var _roll_dir := Vector3.ZERO

@export_group("Knockdown / Get Up")
@export var knockdown_anim := "CharacterArmature|Death"
@export var knockdown_hold_time := 0.45
@export var getup_duration := 0.35

var _is_knocked_down := false
var _is_getting_up := false
var _knockdown_timer := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health = max_health

func _physics_process(delta: float) -> void:
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input_dir := Vector2.ZERO

	if _is_knocked_down or _is_getting_up:
		velocity.x = 0.0
		velocity.z = 0.0
		_process_knockdown_state(delta)
		move_and_slide()
		_update_animation(input_dir)
		return

	if _is_rolling:
		_roll_timer -= delta
		velocity.x = _roll_dir.x * roll_speed
		velocity.z = _roll_dir.z * roll_speed
		if _roll_timer <= 0.0:
			_is_rolling = false
			velocity.x = 0.0
			velocity.z = 0.0
			_reset_visual_yaw()
	else:
		# Handle jump.
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY

		# Start roll when grounded and not already rolling.
		input_dir = Input.get_vector("move_left", "move_right", "move_frontward", "move_backward")
		var move_dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

		if Input.is_action_just_pressed("roll") and is_on_floor():
			_start_roll(move_dir)
		elif move_dir != Vector3.ZERO:
			velocity.x = move_dir.x * SPEED
			velocity.z = move_dir.z * SPEED
		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)
			velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()
	_update_animation(input_dir)



func _on_player_died() -> void:
	print("Player defeated!")
	# Add respawn, wave reset, or game-over logic here when ready

func _start_roll(move_dir: Vector3) -> void:
	_is_rolling = true
	_roll_timer = roll_duration
	if move_dir != Vector3.ZERO:
		_roll_dir = move_dir
	else:
		var forward := (-transform.basis.z).normalized()
		forward.y = 0.0
		_roll_dir = forward.normalized()

	velocity.x = _roll_dir.x * roll_speed
	velocity.z = _roll_dir.z * roll_speed

	# Face Visual along the roll direction in world space (ignoring vertical tilt)
	if visual != null and _roll_dir.length_squared() > 0.0001:
		var look_target := visual.global_position + Vector3(_roll_dir.x, 0.0, _roll_dir.z)
		visual.look_at(look_target, Vector3.UP)

	if anim_player != null and not roll_anim.is_empty() and anim_player.has_animation(roll_anim):
		anim_player.play(roll_anim, 0.1)

func _reset_visual_yaw() -> void:
	if visual != null:
		visual.rotation = Vector3.ZERO

func _pick_move_animation(input_dir: Vector2) -> String:
	# In Input.get_vector(left, right, forward, back):
	# input_dir.y < 0 is forward, input_dir.y > 0 is backward
	# input_dir.x < 0 is left, input_dir.x > 0 is right
	if absf(input_dir.y) >= absf(input_dir.x):
		if input_dir.y < 0.0 and anim_player.has_animation(run_forward_anim):
			return run_forward_anim
		if input_dir.y > 0.0 and anim_player.has_animation(run_back_anim):
			return run_back_anim
	else:
		if input_dir.x < 0.0 and anim_player.has_animation(run_left_anim):
			return run_left_anim
		if input_dir.x > 0.0 and anim_player.has_animation(run_right_anim):
			return run_right_anim

	if anim_player.has_animation(run_forward_anim):
		return run_forward_anim
	return idle_anim

func _start_knockdown() -> void:
	_is_rolling = false
	_reset_visual_yaw()
	_is_knocked_down = true
	_is_getting_up = false

	var clip_len := 0.6
	if anim_player != null and not knockdown_anim.is_empty() and anim_player.has_animation(knockdown_anim):
		clip_len = maxf(anim_player.get_animation(knockdown_anim).length, 0.2)
		anim_player.play(knockdown_anim, 0.08)

	_knockdown_timer = clip_len + knockdown_hold_time

func _process_knockdown_state(delta: float) -> void:
	_knockdown_timer -= delta

	if _is_knocked_down and _knockdown_timer <= 0.0:
		_is_knocked_down = false
		_is_getting_up = true
		_knockdown_timer = getup_duration

		if anim_player != null and not knockdown_anim.is_empty() and anim_player.has_animation(knockdown_anim):
			var speed_scale := anim_player.get_animation(knockdown_anim).length / maxf(getup_duration, 0.1)
			anim_player.play_backwards(knockdown_anim, 0.08)
			anim_player.speed_scale = speed_scale
		return

	if _is_getting_up and _knockdown_timer <= 0.0:
		_is_getting_up = false
		if anim_player != null:
			anim_player.speed_scale = 1.0

func _update_animation(input_dir: Vector2) -> void:
	if anim_player == null:
		return

	# Let the knockdown and reverse get-up animations run uninterrupted
	if _is_knocked_down or _is_getting_up:
		return

	if _is_rolling:
		if not roll_anim.is_empty() and anim_player.has_animation(roll_anim) and anim_player.current_animation != roll_anim:
			anim_player.play(roll_anim, 0.1)
		return

	var target_anim := idle_anim
	if not jump_anim.is_empty() and not is_on_floor() and anim_player.has_animation(jump_anim):
		target_anim = jump_anim
	elif input_dir.length() > 0.1:
		target_anim = _pick_move_animation(input_dir)

	if target_anim.is_empty() or not anim_player.has_animation(target_anim):
		return

	if anim_player.current_animation != target_anim or not anim_player.is_playing():
		anim_player.play(target_anim, 0.15)

func take_damage(amount: int) -> void:
	if amount <= 0 or health <= 0:
		return

	health = maxi(health - amount, 0)
	print("Player took %d damage! Health: %d/%d" % [amount, health, max_health])

	if health <= 0:
		_on_player_died()
		return

	_start_knockdown()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_pivot.rotate_x(-event.relative.y * mouse_sensitivity)
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(spring_arm.spring_length - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(spring_arm.spring_length + zoom_step)

func _set_zoom(new_length: float) -> void:
	spring_arm.spring_length = clampf(new_length, min_zoom, max_zoom)
	visual.visible = spring_arm.spring_length > first_person_threshold
