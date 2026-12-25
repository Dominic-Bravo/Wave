extends Node3D

@export var obstacle_scene: PackedScene
@export var tree_scene: PackedScene
@export var grass_scene: PackedScene
@export var player: Node3D

@export var grid_size: int = 80
@export var cell_size: float = 1.5
@export var arena_radius: float = 16.0
@export var mountain_height: float = 11.0
@export var spawn_clear_radius: float = 4.5
@export var min_solid_spacing: float = 3.5

# Adjust if your prop meshes have a centered origin (e.g. +1.0 for a 2.0-tall centered box)
@export var obstacle_y_offset: float = 0.0
@export var tree_y_offset: float = -0.05
@export var grass_y_offset: float = 0.02

@onready var world_root: Node3D = $WorldRoot

var noise: FastNoiseLite
var terrain_body: StaticBody3D
var solid_positions: Array[Vector2] = []

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var run_seed := rng.randi()
	print("Arena seed for this run: ", run_seed)
	generate_world(run_seed)

func generate_world(seed_value: int) -> void:
	solid_positions.clear()
	terrain_body = null
	for child in world_root.get_children():
		child.queue_free()

	noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 999

	build_terrain_mesh()
	position_player()
	place_obstacles(rng, 8)
	place_trees(rng, 18)
	place_grass(rng, 90)

func get_terrain_height(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var blend_end := arena_radius + 8.0

	if dist <= arena_radius:
		return 0.0

	var t := clampf((dist - arena_radius) / (blend_end - arena_radius), 0.0, 1.0)
	var smooth_t := t * t * (3.0 - 2.0 * t)

	var n := noise.get_noise_2d(x, z)
	var ridge := clampf(1.0 - abs(n) * 1.8, 0.0, 1.0)
	return ridge * mountain_height * smooth_t

func get_surface_y(x: float, z: float, extra_offset: float = 0.0) -> float:
	var base_y := terrain_body.global_position.y if terrain_body and terrain_body.is_inside_tree() else world_root.global_position.y
	return base_y + get_terrain_height(x, z) + extra_offset

func position_player() -> void:
	if not player:
		return
	var spawn_y := get_surface_y(0.0, 0.0, 2.0)
	if player.is_inside_tree():
		player.global_position = Vector3(0.0, spawn_y, 0.0)
	else:
		player.position = Vector3(0.0, spawn_y, 0.0)

	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO

func build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_span := (grid_size * cell_size) * 0.5

	for gz in range(grid_size):
		for gx in range(grid_size):
			var x0 := -half_span + gx * cell_size
			var z0 := -half_span + gz * cell_size
			var x1 := x0 + cell_size
			var z1 := z0 + cell_size

			var y00 := get_terrain_height(x0, z0)
			var y10 := get_terrain_height(x1, z0)
			var y01 := get_terrain_height(x0, z1)
			var y11 := get_terrain_height(x1, z1)

			var p00 := Vector3(x0, y00, z0)
			var p10 := Vector3(x1, y10, z0)
			var p01 := Vector3(x0, y01, z1)
			var p11 := Vector3(x1, y11, z1)

			# Upward-facing (+Y) triangles
			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p01)
			st.add_vertex(p10); st.add_vertex(p11); st.add_vertex(p01)

	st.generate_normals()
	var mesh := st.commit()

	terrain_body = StaticBody3D.new()
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = mesh

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()

	terrain_body.add_child(mesh_inst)
	terrain_body.add_child(col)
	world_root.add_child(terrain_body)

func can_place_solid(pos_2d: Vector2) -> bool:
	if pos_2d.length() < spawn_clear_radius:
		return false
	for existing in solid_positions:
		if pos_2d.distance_to(existing) < min_solid_spacing:
			return false
	return true

func place_obstacles(rng: RandomNumberGenerator, count: int) -> void:
	if not obstacle_scene:
		return
	var placed := 0
	var attempts := 0
	var max_r := maxf(arena_radius - 2.5, spawn_clear_radius + 1.0)

	while placed < count and attempts < count * 15:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(spawn_clear_radius + 1.0, max_r)
		var pos_2d := Vector2(cos(angle), sin(angle)) * radius

		if not can_place_solid(pos_2d):
			continue

		var y := get_surface_y(pos_2d.x, pos_2d.y, obstacle_y_offset)
		var inst := obstacle_scene.instantiate() as Node3D
		inst.rotation.y = rng.randf_range(0.0, TAU)
		world_root.add_child(inst)
		inst.global_position = Vector3(pos_2d.x, y, pos_2d.y)
		solid_positions.append(pos_2d)
		placed += 1

func place_trees(rng: RandomNumberGenerator, count: int) -> void:
	if not tree_scene:
		return
	var placed := 0
	var attempts := 0
	var min_r := arena_radius * 0.8
	var max_r := arena_radius + 16.0

	while placed < count and attempts < count * 15:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(min_r, max_r)
		var pos_2d := Vector2(cos(angle), sin(angle)) * radius

		if not can_place_solid(pos_2d):
			continue

		var y := get_surface_y(pos_2d.x, pos_2d.y, tree_y_offset)
		var inst := tree_scene.instantiate() as Node3D
		var s := rng.randf_range(0.8, 1.35)
		inst.scale = Vector3(s, s, s)
		world_root.add_child(inst)
		inst.global_position = Vector3(pos_2d.x, y, pos_2d.y)
		inst.rotation.y = rng.randf_range(0.0, TAU)
		solid_positions.append(pos_2d)
		placed += 1

func place_grass(rng: RandomNumberGenerator, count: int) -> void:
	if not grass_scene:
		return
	var max_r := arena_radius + 10.0

	for _i in range(count):
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(1.5, max_r)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var raw_h := get_terrain_height(x, z)

		if raw_h > mountain_height * 0.45:
			continue

		var y := get_surface_y(x, z, grass_y_offset)
		var inst := grass_scene.instantiate() as Node3D
		var s := rng.randf_range(0.7, 1.3)
		inst.scale = Vector3(s, s, s)
		world_root.add_child(inst)
		inst.global_position = Vector3(x, y, z)
		inst.rotation.y = rng.randf_range(0.0, TAU)
