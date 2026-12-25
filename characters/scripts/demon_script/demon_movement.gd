extends Node

@export_group("Movement")
@export var move_speed := 3.5
@export var min_distance := 4.0
@export var preferred_range := 12.0

@export_group("Crowd Separation")
@export var separation_radius := 2.4
@export var separation_strength := 4.5
@export var scatter_strafe_speed := 1.1

@export_group("Terrain & Obstacle Collision")
@export var world_collision_mask: int = 1
@export var body_ray_height := 0.6
@export var ground_snap_above := 2.0
@export var ground_snap_below := 10.0
@export var ground_y_offset := 0.0

var _strafe_sign := 1.0
var _demon: Node3D

func setup(demon: Node3D) -> void:
	_demon = demon
	_strafe_sign = -1.0 if randf() < 0.5 else 1.0

func move_and_orient(dir: Vector3, dist: float, can_move: bool, delta: float) -> bool:
	if _demon == null or not is_instance_valid(_demon):
		return false

	var look_target := _demon.global_position + Vector3(dir.x, 0.0, dir.z)
	if _demon.global_position.distance_squared_to(look_target) > 0.000001:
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

	if move_vec.length_squared() <= 0.0001:
		return false

	var current_pos := _demon.global_position
	var step := Vector3(move_vec.x, 0.0, move_vec.z) * delta
	var next_pos := current_pos + step

	var space_state := _demon.get_world_3d().direct_space_state
	if space_state != null:
		# 1. Block horizontal movement into terrain walls / obstacles
		var from_wall := current_pos + Vector3(0.0, body_ray_height, 0.0)
		var to_wall := next_pos + Vector3(0.0, body_ray_height, 0.0)
		var wall_query := PhysicsRayQueryParameters3D.create(from_wall, to_wall, world_collision_mask)
		wall_query.collide_with_bodies = true
		wall_query.collide_with_areas = false
		var wall_hit := space_state.intersect_ray(wall_query)
		if not wall_hit.is_empty():
			next_pos.x = current_pos.x
			next_pos.z = current_pos.z

		# 2. Snap Y onto the terrain/obstacle surface beneath next_pos
		var floor_from := Vector3(next_pos.x, next_pos.y + ground_snap_above, next_pos.z)
		var floor_to := Vector3(next_pos.x, next_pos.y - ground_snap_below, next_pos.z)
		var floor_query := PhysicsRayQueryParameters3D.create(floor_from, floor_to, world_collision_mask)
		floor_query.collide_with_bodies = true
		floor_query.collide_with_areas = false
		var floor_hit := space_state.intersect_ray(floor_query)
		if not floor_hit.is_empty():
			var hit_pos: Vector3 = floor_hit.get("position", next_pos)
			next_pos.y = hit_pos.y + ground_y_offset

	var moved_dist_sq := current_pos.distance_squared_to(next_pos)
	_demon.global_position = next_pos
	return moved_dist_sq > 0.000001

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
