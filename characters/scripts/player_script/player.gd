extends CharacterBody3D

signal health_changed(current_health: int, max_health: int)
signal player_died
signal speed_boost_changed(multiplier: float, time_left: float)
signal damage_boost_changed(multiplier: float, time_left: float)

enum ShoulderSide {
	LEFT,
	RIGHT,
}

const SPEED := 5.0
const JUMP_VELOCITY := 4.5

@export_group("Camera & Mouse Look")
@export var mouse_sensitivity := 0.0025
@export var min_pitch_deg := -80.0
@export var max_pitch_deg := 80.0
@export var turn_speed := 12.0

@export_group("Zoom (1st / 3rd Person)")
@export var min_zoom := 0.0
@export var max_zoom := 8.0
@export var zoom_step := 0.5
@export var first_person_threshold := 0.35

@export_group("Roll")
@export var roll_speed := 9.0
@export var roll_duration := 0.55

@export_group("Dynamic Shoulder Camera")
@export var shoulder_side: ShoulderSide = ShoulderSide.RIGHT
@export var side_offset_amount := 0.60
@export var side_offset_speed := 6.5
@export var recenter_speed := 7.5

@export_group("Jump Effects")
@export var jump_shockwave_scene: PackedScene
@export var shockwave_feet_offset := Vector3(0.0, 0.9, 0.0)

@export_group("Speed Boost")
@export var default_speed_multiplier := 1.0

@export_group("Damage Boost")
@export var default_damage_multiplier := 1.0

var _target_side_offset := 0.0
var _current_side_offset := 0.0
var _speed_multiplier := 1.0
var _speed_boost_timer := 0.0
var _damage_multiplier := 1.0
var _damage_boost_timer := 0.0

@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var spell_spawn: Marker3D = $Visual/SpellSpawnPoint
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visual: Node3D = $Visual
@onready var anim_player: AnimationPlayer = $Visual/Man/AnimationPlayer

@onready var health_comp: Node = $Components/HealthComponent
@onready var combat_comp: Node = $Components/CombatComponent
@onready var anim_comp: Node = $Components/AnimationComponent

var _is_rolling := false
var _roll_timer := 0.0
var _roll_dir := Vector3.ZERO
var _is_free_looking := false
var _last_input_dir := Vector2.ZERO

var _is_grabbed := false
var _grabber: Node3D = null

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_speed_multiplier = default_speed_multiplier
	_damage_multiplier = default_damage_multiplier

	if camera_pivot != null:
		camera_pivot.rotation.z = 0.0

	if health_comp != null:
		if health_comp.has_method("setup"):
			health_comp.setup(self, anim_player, visual)
		if health_comp.has_signal("health_changed") and not health_comp.health_changed.is_connected(_on_health_changed):
			health_comp.health_changed.connect(_on_health_changed)
		if health_comp.has_signal("died") and not health_comp.died.is_connected(_on_died):
			health_comp.died.connect(_on_died)

	if combat_comp != null and combat_comp.has_method("setup"):
		combat_comp.setup(self, camera, spell_spawn, anim_player)
	_sync_damage_multiplier()

	if anim_comp != null and anim_comp.has_method("setup"):
		anim_comp.setup(anim_player)

func get_move_speed() -> float:
	return _get_current_move_speed()

func _get_current_move_speed() -> float:
	return SPEED * _speed_multiplier

func get_damage_multiplier() -> float:
	return _damage_multiplier

func apply_speed_boost(multiplier: float, duration: float = 5.0) -> void:
	_speed_multiplier = maxf(multiplier, 0.1)
	_speed_boost_timer = duration
	speed_boost_changed.emit(_speed_multiplier, _speed_boost_timer)

func apply_damage_boost(multiplier: float, duration: float = 5.0) -> void:
	_damage_multiplier = maxf(multiplier, 0.1)
	_damage_boost_timer = duration
	_sync_damage_multiplier()
	damage_boost_changed.emit(_damage_multiplier, _damage_boost_timer)

func _sync_damage_multiplier() -> void:
	if combat_comp == null:
		return
	if combat_comp.has_method("set_damage_multiplier"):
		combat_comp.set_damage_multiplier(_damage_multiplier)
	else:
		combat_comp.set("damage_multiplier", _damage_multiplier)

func is_grabbed() -> bool:
	return _is_grabbed

func set_grabbed(grabbed: bool, grabber: Node3D = null) -> void:
	_is_grabbed = grabbed
	_grabber = grabber if grabbed else null
	if _is_grabbed:
		cancel_roll()
		velocity.x = 0.0
		velocity.z = 0.0

func cancel_roll() -> void:
	_is_rolling = false
	_roll_timer = 0.0

func take_damage(amount: int) -> void:
	if health_comp != null and health_comp.has_method("take_damage"):
		health_comp.take_damage(amount)

func _on_health_changed(current_health: int, max_health: int) -> void:
	health_changed.emit(current_health, max_health)

func _on_died() -> void:
	_is_rolling = false
	player_died.emit()

func _physics_process(delta: float) -> void:
	if _speed_boost_timer > 0.0:
		_speed_boost_timer = maxf(_speed_boost_timer - delta, 0.0)
		if _speed_boost_timer == 0.0:
			_speed_multiplier = default_speed_multiplier
			speed_boost_changed.emit(_speed_multiplier, 0.0)

	if _damage_boost_timer > 0.0:
		_damage_boost_timer = maxf(_damage_boost_timer - delta, 0.0)
		if _damage_boost_timer == 0.0:
			_damage_multiplier = default_damage_multiplier
			_sync_damage_multiplier()
			damage_boost_changed.emit(_damage_multiplier, 0.0)

	if not is_on_floor():
		velocity += get_gravity() * delta

	var dying: bool = health_comp != null and bool(health_comp.get("is_dying")) == true
	var stunned: bool = health_comp != null and bool(health_comp.get("is_hit_stunned")) == true
	var grabbed: bool = _is_grabbed
	var current_speed := _get_current_move_speed()

	if dying:
		_is_free_looking = false
		_last_input_dir = Vector2.ZERO
		velocity.x = move_toward(velocity.x, 0.0, current_speed * 3.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, current_speed * 3.0 * delta)
		move_and_slide()
		return

	var input_dir := Vector2.ZERO
	var can_control := not grabbed and not stunned and not _is_rolling
	_is_free_looking = false

	if grabbed:
		# Lock out player movement, jumping, rolling, and attacking while grabbed
		_is_rolling = false
		_roll_timer = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
	elif stunned:
		velocity.x = move_toward(velocity.x, 0.0, current_speed * 2.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, current_speed * 2.0 * delta)
	elif _is_rolling:
		_roll_timer -= delta
		velocity.x = _roll_dir.x * roll_speed
		velocity.z = _roll_dir.z * roll_speed
		if _roll_timer <= 0.0:
			_is_rolling = false
			velocity.x = 0.0
			velocity.z = 0.0
			if visual != null:
				visual.rotation = Vector3.ZERO
	else:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
			_spawn_jump_shockwave()

		input_dir = Input.get_vector("move_left", "move_right", "move_frontward", "move_backward")
		_is_free_looking = can_control and input_dir.length_squared() < 0.001 and is_on_floor()

		var move_dir := Vector3.ZERO
		if input_dir.length_squared() >= 0.001:
			# Smoothly return camera_pivot yaw to 0.0 (back to normal behind character) while moving
			camera_pivot.rotation.y = lerpf(camera_pivot.rotation.y, 0.0, turn_speed * delta)
			if absf(camera_pivot.rotation.y) < 0.01:
				camera_pivot.rotation.y = 0.0

			move_dir = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

		if Input.is_action_just_pressed("roll") and is_on_floor():
			_start_roll(move_dir)
		elif move_dir != Vector3.ZERO:
			velocity.x = move_dir.x * current_speed
			velocity.z = move_dir.z * current_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, current_speed)
			velocity.z = move_toward(velocity.z, 0.0, current_speed)

		var wants_attack := Input.is_action_just_pressed("attack")
		if not wants_attack and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			wants_attack = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

		if wants_attack and combat_comp != null and combat_comp.has_method("try_attack"):
			combat_comp.try_attack(false, not stunned and not _is_rolling and not grabbed)

	_last_input_dir = input_dir
	move_and_slide()

	if anim_comp != null and anim_comp.has_method("update_state"):
		anim_comp.update_state(input_dir, is_on_floor(), _is_rolling, stunned or dying or grabbed)

func _spawn_jump_shockwave() -> void:
	if jump_shockwave_scene == null:
		return

	var fx := jump_shockwave_scene.instantiate()
	if fx == null:
		return

	var parent_node := get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if parent_node == null:
		return

	parent_node.add_child(fx)

	if fx is Node3D:
		var fx_3d := fx as Node3D
		fx_3d.global_position = global_position + shockwave_feet_offset
		fx_3d.global_rotation = Vector3.ZERO

	if fx is GPUParticles3D:
		var particles := fx as GPUParticles3D
		particles.emitting = false
		particles.restart()
		particles.emitting = true
		var cleanup_time := maxf(particles.lifetime + 0.2, 0.25)
		get_tree().create_timer(cleanup_time).timeout.connect(func() -> void:
			if is_instance_valid(fx):
				fx.queue_free()
		)

func _process(delta: float) -> void:
	_update_dynamic_camera(delta)

func _get_fixed_shoulder_offset() -> float:
	return -side_offset_amount if shoulder_side == ShoulderSide.LEFT else side_offset_amount

func _update_dynamic_camera(delta: float) -> void:
	if spring_arm == null or camera == null:
		return

	var is_third_person := spring_arm.spring_length > first_person_threshold
	if not is_third_person:
		_target_side_offset = 0.0
	else:
		_target_side_offset = _get_fixed_shoulder_offset()

	var rate := recenter_speed if is_zero_approx(_target_side_offset) else side_offset_speed
	var weight := 1.0 - exp(-rate * delta)
	_current_side_offset = lerpf(_current_side_offset, _target_side_offset, weight)

	var arm_pos := spring_arm.position
	arm_pos.x = _current_side_offset
	spring_arm.position = arm_pos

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

	if visual != null and _roll_dir.length_squared() > 0.0001:
		var look_target := visual.global_position + Vector3(_roll_dir.x, 0.0, _roll_dir.z)
		visual.look_at(look_target, Vector3.UP)

	if anim_comp != null and anim_comp.has_method("play_roll"):
		anim_comp.play_roll()

func _unhandled_input(event: InputEvent) -> void:
	var dying: bool = health_comp != null and bool(health_comp.get("is_dying")) == true
	if dying:
		return

	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var yaw_delta: float = -motion.relative.x * mouse_sensitivity
		var pitch_delta: float = -motion.relative.y * mouse_sensitivity

		if _is_free_looking:
			camera_pivot.rotation.y = wrapf(camera_pivot.rotation.y + yaw_delta, -PI, PI)
		else:
			rotation.y = wrapf(rotation.y + yaw_delta, -PI, PI)

		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x + pitch_delta,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
		camera_pivot.rotation.z = 0.0

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(spring_arm.spring_length - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(spring_arm.spring_length + zoom_step)

func _set_zoom(new_length: float) -> void:
	spring_arm.spring_length = clampf(new_length, min_zoom, max_zoom)
	visual.visible = spring_arm.spring_length > first_person_threshold
