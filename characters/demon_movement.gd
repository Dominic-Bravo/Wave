extends Node

@export_group("Movement")
@export var move_speed := 3.5
@export var min_distance := 4.0
@export var preferred_range := 12.0

@export_group("Crowd Separation")
@export var separation_radius := 2.4
@export var separation_strength := 4.5
@export var scatter_strafe_speed := 1.1

var _strafe_sign := 1.0
var _demon: Node3D

func setup(demon: Node3D) -> void:
	_demon = demon
	_strafe_sign = -1.0 if randf() < 0.5 else 1.0

func move_and_orient(dir: Vector3, dist: float, can_move: bool, delta: float) -> bool:
	if _demon == null:
		return false

	var look_target := _demon.global_position + Vector3(dir.x, 0.0, dir.z)
	_demon.look_at(look_target, Vector3.UP)

	if not can_move:
		return false

	var move_vec := Vector3.ZERO
	if dist > preferred_range:
		move_vec += dir * move_speed
	elif dist < min_distance:
		move_vec -= dir * (move_speed * 0.6)

	var sep := _compute_separation()
	move_vec += sep * separation_strength

	if move_vec.length_squared() > 0.01:
		var side := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign
		move_vec += side * scatter_strafe_speed

	if move_vec.length_squared() > 0.0001:
		_demon.global_position += move_vec * delta
		return true

	return false

func _compute_separation() -> Vector3:
	if separation_radius <= 0.01 or _demon == null:
		return Vector3.ZERO

	var push := Vector3.ZERO
	var radius_sq := separation_radius * separation_radius

	for node in get_tree().get_nodes_in_group("enemy"):
		if node == _demon or not (node is Node3D):
			continue
		var other := node as Node3D
		if not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if other.has_method("is_dying") and other.is_dying():
			continue

		var offset := _demon.global_position - other.global_position
		offset.y = 0.0
		var dist_sq := offset.length_squared()
		if dist_sq > 0.0001 and dist_sq < radius_sq:
			var dist_other := sqrt(dist_sq)
			var strength := (separation_radius - dist_other) / separation_radius
			push += (offset / dist_other) * strength

	return push
