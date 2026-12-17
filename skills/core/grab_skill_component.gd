extends Node

signal grab_started(target: Node3D)
signal grab_ended
signal grab_fired

enum GrabPhase {
	NONE,
	PULLING,
	LIFTING,
	SLAMMING,
	KNOCKBACK
}

@export_group("Grab Projectile")
@export var grab_projectile_scene: PackedScene
@export var grab_cooldown := 7.0
@export var grab_range := 14.0
@export var aim_height_offset := 1.2

@export_group("Pull, Lift & Slam")
@export var grab_pull_speed := 5.5
@export var grab_hold_distance := 2.4
@export var grab_lift_height := 8
@export var grab_lift_duration := 0.55
@export var grab_slam_speed := 24.0
@export var grab_slam_damage := 25
@export var grab_knockback_speed := 14.0
@export var grab_knockback_duration := 0.50
@export var grab_max_duration := 3.5

@export_group("Tether Visual")
@export var tether_thickness := 0.06
@export var tether_color := Color(0.85, 0.2, 0.95, 1.0)
@export var tether_emission_energy := 2.0

var _tether_line: MeshInstance3D = null
var _cooldown_timer := 1.5
var _phase: GrabPhase = GrabPhase.NONE
var _elapsed := 0.0
var _lift_timer := 0.0
var _lift_start_y := 0.0
var _ground_y := 0.0
var _knockback_dir := Vector3.ZERO
var _knockback_timer := 0.0
var _grabbed_target: Node3D = null

var _owner_enemy: Node3D
var _spawn_point: Marker3D

func setup(owner_enemy: Node3D, spawn_point: Marker3D) -> void:
	_owner_enemy = owner_enemy
	_spawn_point = spawn_point

func _exit_tree() -> void:
	release_grab()

func is_grabbing() -> bool:
	return _phase != GrabPhase.NONE

func can_try_grab(dist: float) -> bool:
	return grab_projectile_scene != null and _cooldown_timer <= 0.0 and dist <= grab_range and dist > 0.5

func try_grab(target: Node3D, dist: float, can_act: bool, delta: float) -> bool:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)

	if not can_act or _owner_enemy == null or _spawn_point == null or target == null:
		return false

	if not can_try_grab(dist):
		return false

	var projectile := grab_projectile_scene.instantiate() as Area3D
	if projectile == null:
		return false

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _spawn_point.global_position

	if projectile.has_method("configure"):
		projectile.configure(_owner_enemy, self)

	var aim_point := target.global_position + Vector3(0.0, aim_height_offset, 0.0)
	if projectile.has_method("launch"):
		projectile.launch(aim_point)

	_cooldown_timer = grab_cooldown
	grab_fired.emit()
	return true

func on_player_caught(target: Node3D) -> void:
	if target == null or _grabbed_target != null:
		return
	if _owner_enemy != null and _owner_enemy.has_method("is_dying") and _owner_enemy.is_dying():
		return
	if target.has_method("is_grabbed") and target.is_grabbed():
		return

	_grabbed_target = target
	_phase = GrabPhase.PULLING
	_elapsed = 0.0
	_lift_timer = 0.0
	_knockback_timer = 0.0
	_knockback_dir = Vector3.ZERO
	_lift_start_y = target.global_position.y
	_ground_y = _lift_start_y
	_cooldown_timer = grab_cooldown

	if target.has_method("set_grabbed"):
		target.set_grabbed(true, _owner_enemy)

	_create_tether_line()
	_update_tether_line()
	grab_started.emit(target)

func release_grab() -> void:
	_set_target_horizontal_velocity(Vector3.ZERO)
	if _grabbed_target != null and is_instance_valid(_grabbed_target):
		if _grabbed_target.has_method("set_grabbed"):
			_grabbed_target.set_grabbed(false)
	_grabbed_target = null
	_phase = GrabPhase.NONE
	_elapsed = 0.0
	_lift_timer = 0.0
	_knockback_timer = 0.0
	_knockback_dir = Vector3.ZERO
	_remove_tether_line()
	grab_ended.emit()

func update_grab_state(delta: float) -> bool:
	if _grabbed_target == null or _phase == GrabPhase.NONE:
		return false

	if not is_instance_valid(_grabbed_target) or (_owner_enemy != null and _owner_enemy.has_method("is_dying") and _owner_enemy.is_dying()):
		release_grab()
		return false

	_elapsed += delta
	if _elapsed >= grab_max_duration:
		release_grab()
		return false

	match _phase:
		GrabPhase.PULLING:
			_process_pull_phase(delta)
		GrabPhase.LIFTING:
			_process_lift_phase(delta)
		GrabPhase.SLAMMING:
			_process_slam_phase(delta)
		GrabPhase.KNOCKBACK:
			_process_knockback_phase(delta)

	_update_tether_line()
	return _phase != GrabPhase.NONE

func _set_target_horizontal_velocity(vel: Vector3) -> void:
	if _grabbed_target is CharacterBody3D:
		var body := _grabbed_target as CharacterBody3D
		body.velocity.x = vel.x
		body.velocity.z = vel.z

func _process_pull_phase(delta: float) -> void:
	if _owner_enemy == null:
		_set_target_horizontal_velocity(Vector3.ZERO)
		_begin_lift_phase()
		return

	var to_owner := _owner_enemy.global_position - _grabbed_target.global_position
	to_owner.y = 0.0
	var dist := to_owner.length()

	if dist > grab_hold_distance and dist > 0.01:
		var pull_dir := to_owner / dist
		var step := minf(grab_pull_speed * delta, dist - grab_hold_distance)
		_grabbed_target.global_position += pull_dir * step
		_set_target_horizontal_velocity(pull_dir * grab_pull_speed)
	else:
		_set_target_horizontal_velocity(Vector3.ZERO)
		_begin_lift_phase()

func _begin_lift_phase() -> void:
	_set_target_horizontal_velocity(Vector3.ZERO)
	_phase = GrabPhase.LIFTING
	_lift_timer = 0.0
	_lift_start_y = _grabbed_target.global_position.y
	_ground_y = _lift_start_y

func _process_lift_phase(delta: float) -> void:
	_set_target_horizontal_velocity(Vector3.ZERO)
	_lift_timer += delta
	var dur := maxf(grab_lift_duration, 0.05)
	var t := clampf(_lift_timer / dur, 0.0, 1.0)
	var eased_t := 1.0 - pow(1.0 - t, 2.0)

	var pos := _grabbed_target.global_position
	pos.y = lerpf(_lift_start_y, _ground_y + grab_lift_height, eased_t)
	_grabbed_target.global_position = pos

	if t >= 1.0:
		_phase = GrabPhase.SLAMMING

func _process_slam_phase(delta: float) -> void:
	_set_target_horizontal_velocity(Vector3.ZERO)
	var pos := _grabbed_target.global_position
	pos.y -= grab_slam_speed * delta

	var hit_ground := pos.y <= _ground_y
	if not hit_ground and _grabbed_target is CharacterBody3D:
		var body := _grabbed_target as CharacterBody3D
		if body.is_on_floor():
			hit_ground = true

	if hit_ground:
		pos.y = _ground_y
		_grabbed_target.global_position = pos
		if grab_slam_damage > 0 and _grabbed_target.has_method("take_damage"):
			_grabbed_target.take_damage(grab_slam_damage)
		_begin_knockback_phase()
		return

	_grabbed_target.global_position = pos

func _begin_knockback_phase() -> void:
	if grab_knockback_speed <= 0.0 or grab_knockback_duration <= 0.0:
		release_grab()
		return

	var away := Vector3.ZERO
	if _owner_enemy != null:
		away = _grabbed_target.global_position - _owner_enemy.global_position
		away.y = 0.0
	if away.length_squared() < 0.0001 and _owner_enemy != null:
		away = -_owner_enemy.global_transform.basis.z
		away.y = 0.0
	if away.length_squared() < 0.0001:
		away = Vector3.BACK

	_knockback_dir = away.normalized()
	_knockback_timer = grab_knockback_duration
	_phase = GrabPhase.KNOCKBACK
	_remove_tether_line()

func _process_knockback_phase(delta: float) -> void:
	_knockback_timer -= delta
	var dur := maxf(grab_knockback_duration, 0.01)
	var remaining_ratio := clampf(_knockback_timer / dur, 0.0, 1.0)
	var current_speed := grab_knockback_speed * remaining_ratio

	var step_vec := _knockback_dir * current_speed * delta
	var pos := _grabbed_target.global_position
	pos.x += step_vec.x
	pos.z += step_vec.z
	pos.y = _ground_y
	_grabbed_target.global_position = pos
	_set_target_horizontal_velocity(_knockback_dir * current_speed)

	if _knockback_timer <= 0.0:
		release_grab()

func _create_tether_line() -> void:
	_remove_tether_line()

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(tether_thickness, tether_thickness, 1.0)
	mesh_inst.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tether_color
	mat.emission_enabled = true
	mat.emission = tether_color
	mat.emission_energy_multiplier = tether_emission_energy
	mesh_inst.material_override = mat

	get_tree().current_scene.add_child(mesh_inst)
	_tether_line = mesh_inst

func _update_tether_line() -> void:
	if _phase == GrabPhase.KNOCKBACK:
		_remove_tether_line()
		return
	if _tether_line == null or not is_instance_valid(_tether_line):
		return
	if _spawn_point == null or _grabbed_target == null or not is_instance_valid(_grabbed_target):
		return

	var start_pos := _spawn_point.global_position
	var end_pos := _grabbed_target.global_position + Vector3(0.0, aim_height_offset, 0.0)
	var delta_vec := end_pos - start_pos
	var dist := delta_vec.length()

	if dist < 0.05:
		_tether_line.visible = false
		return

	_tether_line.visible = true
	_tether_line.global_position = start_pos.lerp(end_pos, 0.5)
	_tether_line.look_at(end_pos, Vector3.UP)
	_tether_line.scale = Vector3(1.0, 1.0, dist)

func _remove_tether_line() -> void:
	if _tether_line != null and is_instance_valid(_tether_line):
		_tether_line.queue_free()
	_tether_line = null
