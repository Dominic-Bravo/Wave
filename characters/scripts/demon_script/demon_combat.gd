extends Node

signal fired

@export var projectile_scene: PackedScene
@export var fire_interval := 2.0
@export var fire_range := 25.0
@export var aim_height_offset := 1.2

var _fire_timer := 0.0
var _spawn_point: Marker3D

func setup(spawn_point: Marker3D) -> void:
	_spawn_point = spawn_point

func try_fire(player: Node3D, can_fire: bool, delta: float) -> void:
	if not can_fire or projectile_scene == null or _spawn_point == null or player == null:
		return

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_at_player(player)
		_fire_timer = fire_interval

func _fire_at_player(player: Node3D) -> void:
	var projectile := projectile_scene.instantiate() as Area3D
	if projectile == null:
		return

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _spawn_point.global_position

	var aim_point := player.global_position + Vector3(0.0, aim_height_offset, 0.0)
	if projectile.has_method("launch"):
		projectile.launch(aim_point)
	fired.emit()
