extends Node

signal fired

@export_group("Ranged Attack")
@export var projectile_scene: PackedScene
@export var fire_interval := 2.0
@export var fire_range := 25.0
@export var aim_height_offset := 1.2

var _fire_timer := 0.0
var _demon: Node3D
var _spawn_point: Marker3D

func setup(demon: Node3D, spawn_point: Marker3D) -> void:
	_demon = demon
	_spawn_point = spawn_point

func try_fire(player: Node3D, dist: float, can_fire: bool, delta: float) -> void:
	if not can_fire or _spawn_point == null or player == null or projectile_scene == null:
		return
	if dist > fire_range or dist <= 0.01:
		return

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		if _launch_projectile(projectile_scene, player):
			fired.emit()
		_fire_timer = fire_interval

func _launch_projectile(scene: PackedScene, player: Node3D) -> bool:
	var projectile := scene.instantiate() as Area3D
	if projectile == null:
		return false

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _spawn_point.global_position

	if projectile.has_method("configure"):
		projectile.configure(_demon, self)

	var aim_point := player.global_position + Vector3(0.0, aim_height_offset, 0.0)
	if projectile.has_method("launch"):
		projectile.launch(aim_point)
	return true
