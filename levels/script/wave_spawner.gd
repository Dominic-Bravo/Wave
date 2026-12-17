extends Node3D

@export var demon_scene: PackedScene
@export var spawn_points: Array[NodePath] = []
@export var spawn_interval := 3.5
@export var max_active_demons := 6
@export var auto_start := true

@export_group("Wave Scaling (Optional)")
@export var demons_per_wave := 5
@export var time_between_waves := 4.0

var _spawn_timer := 0.0
var _wave_rest_timer := 0.0
var _current_wave := 1
var _spawned_this_wave := 0
var _active_demons: Array[Node] = []

func _ready() -> void:
	_spawn_timer = spawn_interval

func _process(delta: float) -> void:
	if not auto_start or demon_scene == null:
		return

	# Clean up references to demons that died or were freed
	_active_demons = _active_demons.filter(func(d: Node) -> bool: return is_instance_valid(d) and not d.is_queued_for_deletion())

	# If all demons in the current wave have been spawned and defeated, start next wave after a short break
	if _spawned_this_wave >= demons_per_wave and _active_demons.is_empty():
		_wave_rest_timer += delta
		if _wave_rest_timer >= time_between_waves:
			_wave_rest_timer = 0.0
			_current_wave += 1
			_spawned_this_wave = 0
			_spawn_timer = 0.5
			print("Wave %d starting!" % _current_wave)
		return

	if _spawned_this_wave >= demons_per_wave:
		return

	if _active_demons.size() >= max_active_demons:
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = spawn_interval
		_spawn_random_demon()

func _pick_random_spawn_point() -> Marker3D:
	var valid_markers: Array[Marker3D] = []
	for path in spawn_points:
		if path.is_empty():
			continue
		var node := get_node_or_null(path)
		if node is Marker3D:
			valid_markers.append(node as Marker3D)

	if valid_markers.is_empty():
		return null

	return valid_markers[randi() % valid_markers.size()]

func _spawn_random_demon() -> void:
	var marker := _pick_random_spawn_point()
	if marker == null:
		push_warning("EnemySpawner has no valid Marker3D spawn points!")
		return

	var demon := demon_scene.instantiate()
	if demon == null:
		return

	# Assign player target if the demon scene has a 'player' property
	if "player" in demon and demon.player == null:
		var found_player := get_tree().get_first_node_in_group("player") as Node3D
		if found_player != null:
			demon.player = found_player

	get_tree().current_scene.add_child(demon)
	demon.global_position = marker.global_position
	_active_demons.append(demon)
	_spawned_this_wave += 1
