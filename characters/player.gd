extends CharacterBody3D

signal health_changed(current_health: int, max_health: int)
signal player_died

const SPEED = 5.0
const JUMP_VELOCITY = 4.5

@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var spell_spawn: Marker3D = $Visual/SpellSpawnPoint

@export_group("Attack")
@export var projectile_scene: PackedScene
@export var attack_cooldown := 0.35
@export var max_aim_distance := 100.0
@export var attack_anim := "CharacterArmature|Sword_Slash"

var _attack_timer := 0.0

@export_group("Health")
@export var max_health := 100
var health := 100
@export var respawn_delay := 0.0 # Set > 0.0 (e.g., 2.0) to reload scene automatically after death anim
@export var quit_on_death := false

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

@export_group("Hit Reaction")
@export var hit_anim := "CharacterArmature|HitRecieve"
@export var death_anim := "CharacterArmature|Death"
@export var hit_stun_duration := 0.25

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
var _is_dying := false

var _is_hit_stunned := false
var _hit_stun_timer := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health = max_health
	health_changed.emit(health, max_health)

func _physics_process(delta: float) -> void:
	# Always apply gravity so the character settles on the ground
	if not is_on_floor():
		velocity += get_gravity() * delta

	if _is_dying:
		velocity.x = move_toward(velocity.x, 0.0, SPEED * 3.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, SPEED * 3.0 * delta)
		move_and_slide()
		return

	if _attack_timer > 0.0:
		_attack_timer -= delta

	var input_dir := Vector2.ZERO

	if _is_hit_stunned:
		_hit_stun_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, SPEED * 2.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, SPEED * 2.0 * delta)
		if _hit_stun_timer <= 0.0:
			_is_hit_stunned = false
	elif _is_rolling:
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

		var wants_attack := Input.is_action_just_pressed("attack")
		if not wants_attack and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			wants_attack = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

		if wants_attack and _attack_timer <= 0.0:
			_try_attack()

	move_and_slide()
	_update_animation(input_dir)

func _try_attack() -> void:
	if _is_dying or projectile_scene == null or spell_spawn == null:
		return

	_attack_timer = attack_cooldown

	var projectile := projectile_scene.instantiate() as Area3D
	if projectile == null:
		return

	var aim_point := _get_aim_point()

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spell_spawn.global_position

	if projectile.has_method("launch"):
		projectile.launch(aim_point)

	if not attack_anim.is_empty() and anim_player != null and anim_player.has_animation(attack_anim):
		if not _is_hit_stunned and not _is_rolling:
			anim_player.play(attack_anim, 0.08)

func _get_aim_point() -> Vector3:
	if camera == null:
		return global_position + (-global_transform.basis.z) * 20.0

	var ray_origin := camera.global_position
	var ray_dir := (-camera.global_transform.basis.z).normalized()
	var ray_end := ray_origin + ray_dir * max_aim_distance

	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = [self]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if not result.is_empty():
		return result.position

	return ray_end

func _on_player_died() -> void:
	if _is_dying:
		return

	_is_dying = true
	_is_rolling = false
	_is_hit_stunned = false
	_reset_visual_yaw()
	velocity.x = 0.0
	velocity.z = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player_died.emit()

	var clip_len := 1.0
	if anim_player != null and not death_anim.is_empty() and anim_player.has_animation(death_anim):
		anim_player.speed_scale = 1.0
		anim_player.play(death_anim, 0.08)
		clip_len = maxf(anim_player.get_animation(death_anim).length, 0.1)

	if quit_on_death:
		get_tree().create_timer(clip_len).timeout.connect(_quit_game)
	elif respawn_delay > 0.0:
		var wait_time := maxf(clip_len, respawn_delay)
		get_tree().create_timer(wait_time).timeout.connect(_reload_current_scene)

func _quit_game() -> void:
	if is_inside_tree():
		get_tree().quit()

func _reload_current_scene() -> void:
	if is_inside_tree():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().reload_current_scene()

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

func _start_hit_reaction() -> void:
	_is_rolling = false
	_reset_visual_yaw()
	_is_hit_stunned = true

	var clip_len := hit_stun_duration
	if anim_player != null and not hit_anim.is_empty() and anim_player.has_animation(hit_anim):
		anim_player.speed_scale = 1.0
		anim_player.play(hit_anim, 0.05)
		clip_len = maxf(anim_player.get_animation(hit_anim).length, 0.1)

	_hit_stun_timer = maxf(hit_stun_duration, clip_len)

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

func _update_animation(input_dir: Vector2) -> void:
	if anim_player == null or _is_dying:
		return

	# Let the hit flinch animation play without being overridden
	if _is_hit_stunned:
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
	if amount <= 0 or health <= 0 or _is_dying:
		return

	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)

	if health <= 0:
		_on_player_died()
		return

	_start_hit_reaction()

func _unhandled_input(event: InputEvent) -> void:
	if _is_dying:
		return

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
