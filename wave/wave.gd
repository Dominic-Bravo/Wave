extends Node3D

@export var fixed_path_node: Path3D
@export var obstacle_scene: PackedScene
@export var tree_scene: PackedScene
@export var grass_scene: PackedScene
@export var player: Node3D

@export var grid_size: int = 80
@export var cell_size: float = 1.5
@export var island_radius: float = 28.0
@export var center_clear_radius: float = 4.0

# Fixed navigable path settings (uses the Y heights of your drawn Path3D points!)
@export var path_half_width: float = 3.0
@export var path_blend_width: float = 3.0
@export var path_elevation_scale: float = 1.0
@export var show_path_markers: bool = false

# Surrounding terrain settings (randomized per run)
@export var cliff_height: float = 8.0
@export var interior_peak_height: float = 5.0
@export var rolling_slope_height: float = 1.6
@export var min_solid_spacing: float = 3.5

@export var obstacle_y_offset: float = 0.0
@export var tree_y_offset: float = -0.05
@export var grass_y_offset: float = 0.02

@onready var world_root: Node3D = $WorldRoot

var path_points_3d: PackedVector3Array = PackedVector3Array()
var rolling_noise: FastNoiseLite
var peak_noise: FastNoiseLite
var terrain_body: StaticBody3D
var solid_positions: Array[Vector2] = []

func _ready() -> void:
	build_fixed_path()

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var run_seed := rng.randi()
	print("Island seed: ", run_seed, " | Path points: ", path_points_3d.size())
	generate_world(run_seed)

func build_fixed_path() -> void:
	path_points_3d.clear()
	if fixed_path_node == null or fixed_path_node.curve == null:
		push_warning("Assign a Path3D with points to fixed_path_node.")
		return

	var curve := fixed_path_node.curve
	var total_len := curve.get_baked_length()
	if total_len <= 0.01:
		push_warning("Path3D curve has no length. Add at least 2 points.")
		return

	var sample_count := 128
	for i in range(sample_count + 1):
		var t := (float(i) / float(sample_count)) * total_len
		var pt_world := fixed_path_node.to_global(curve.sample_baked(t, true))
		pt_world.y *= path_elevation_scale
		path_points_3d.append(pt_world)

func _closest_path_info_2d(x: float, z: float) -> Dictionary:
	# Returns {"dist": float, "y": float} along the closest path segment in XZ
	if path_points_3d.size() < 2:
		return {"dist": INF, "y": 0.0}

	var p := Vector2(x, z)
	var min_dist := INF
	var best_y := path_points_3d[0].y

	for i in range(path_points_3d.size() - 1):
		var a3 := path_points_3d[i]
		var b3 := path_points_3d[i + 1]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var len_sq := ab.length_squared()

		var t := 0.0
		var closest := a
		if len_sq > 0.000001:
			t = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
			closest = a + ab * t

		var d := p.distance_to(closest)
		if d < min_dist:
			min_dist = d
			best_y = lerpf(a3.y, b3.y, t)

	return {"dist": min_dist, "y": best_y}

func distance_to_fixed_path_2d(x: float, z: float) -> float:
	return float(_closest_path_info_2d(x, z)["dist"])

func get_path_blend_and_height(x: float, z: float) -> Vector2:
	# Returns Vector2(blend_factor [0..1], target_path_y)
	var info := _closest_path_info_2d(x, z)
	var d: float = info["dist"]
	var py: float = info["y"]

	if d <= path_half_width:
		return Vector2(1.0, py)

	var blend_end := path_half_width + maxf(path_blend_width, 0.001)
	if d >= blend_end:
		return Vector2(0.0, py)

	var t := (d - path_half_width) / (blend_end - path_half_width)
	return Vector2(1.0 - smoothstep(0.0, 1.0, t), py)

func generate_world(seed_value: int) -> void:
	solid_positions.clear()
	terrain_body = null
	for child in world_root.get_children():
		child.queue_free()

	rolling_noise = FastNoiseLite.new()
	rolling_noise.seed = seed_value
	rolling_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rolling_noise.frequency = 0.035

	peak_noise = FastNoiseLite.new()
	peak_noise.seed = seed_value + 4099
	peak_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	peak_noise.frequency = 0.085

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 999

	build_low_poly_island_mesh()
	if show_path_markers:
		spawn_path_debug_markers()
	position_player()
	place_obstacles(rng, 8)
	place_trees(rng, 18)
	place_grass(rng, 90)

func get_terrain_height(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var r_norm := dist / maxf(island_radius, 0.001)

	var roll_raw := (rolling_noise.get_noise_2d(x, z) + 1.0) * 0.5
	var rolling_h := roll_raw * rolling_slope_height

	var peak_n := absf(peak_noise.get_noise_2d(x, z))
	var ridge := clampf(1.0 - peak_n * 1.65, 0.0, 1.0)
	var steep_peaks_h := pow(ridge, 2.3) * interior_peak_height

	var center_factor := smoothstep(center_clear_radius * 0.5, center_clear_radius * 1.8, dist)
	var interior_h := rolling_h + steep_peaks_h * center_factor

	var cliff_rise := pow(clampf((r_norm - 0.80) / 0.20, 0.0, 1.0), 3.2) * cliff_height

	var edge_drop := 0.0
	if r_norm > 1.0:
		edge_drop = pow(clampf((r_norm - 1.0) / 0.25, 0.0, 1.0), 1.6) * (cliff_height + 5.0)

	var surrounding_h := interior_h + cliff_rise - edge_drop
	var path_info := get_path_blend_and_height(x, z)
	var blend := path_info.x
	var path_y := path_info.y

	return lerpf(surrounding_h, path_y, blend)

func get_surface_y(x: float, z: float, extra_offset: float = 0.0) -> float:
	var base_y := terrain_body.global_position.y if terrain_body and terrain_body.is_inside_tree() else world_root.global_position.y
	return base_y + get_terrain_height(x, z) + extra_offset

func position_player() -> void:
	if not player:
		return
	var spawn_xyz := Vector3.ZERO
	if not path_points_3d.is_empty():
		spawn_xyz = path_points_3d[0]

	var spawn_y := get_surface_y(spawn_xyz.x, spawn_xyz.z, 1.5)
	if player.is_inside_tree():
		player.global_position = Vector3(spawn_xyz.x, spawn_y, spawn_xyz.z)
	else:
		player.position = Vector3(spawn_xyz.x, spawn_y, spawn_xyz.z)

	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO

func spawn_path_debug_markers() -> void:
	if path_points_3d.size() < 2:
		return

	var step: int = max(1, path_points_3d.size() / 16)
	for i in range(0, path_points_3d.size(), step):
		var pt := path_points_3d[i]
		var marker := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.12, 0.45)
		marker.mesh = box
		world_root.add_child(marker)
		marker.global_position = Vector3(pt.x, get_surface_y(pt.x, pt.z, 0.06), pt.z)

func build_low_poly_island_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_span := (grid_size * cell_size) * 0.5

	for gz in range(grid_size):
		for gx in range(grid_size):
			var x0 := -half_span + gx * cell_size
			var z0 := -half_span + gz * cell_size
			var x1 := x0 + cell_size
			var z1 := z0 + cell_size

			var p00 := Vector3(x0, get_terrain_height(x0, z0), z0)
			var p10 := Vector3(x1, get_terrain_height(x1, z0), z0)
			var p01 := Vector3(x0, get_terrain_height(x0, z1), z1)
			var p11 := Vector3(x1, get_terrain_height(x1, z1), z1)

			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p01)
			st.add_vertex(p10); st.add_vertex(p11); st.add_vertex(p01)

	st.generate_normals()
	var mesh := st.commit()

	terrain_body = StaticBody3D.new()
	terrain_body.collision_layer = 1
	terrain_body.collision_mask = 0

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = mesh

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()

	terrain_body.add_child(mesh_inst)
	terrain_body.add_child(col)
	world_root.add_child(terrain_body)

func can_place_solid(pos_2d: Vector2) -> bool:
	if pos_2d.length() < center_clear_radius:
		return false
	if distance_to_fixed_path_2d(pos_2d.x, pos_2d.y) < path_half_width * 0.95:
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
	var max_r := island_radius * 0.75

	while placed < count and attempts < count * 20:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(center_clear_radius + 0.5, max_r)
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
	var min_r := center_clear_radius + 1.0
	var max_r := island_radius * 0.92

	while placed < count and attempts < count * 20:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(min_r, max_r)
		var pos_2d := Vector2(cos(angle), sin(angle)) * radius

		if not can_place_solid(pos_2d):
			continue

		var h := get_terrain_height(pos_2d.x, pos_2d.y)
		if h < -1.0:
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
	var max_r := island_radius * 0.9

	for _i in range(count):
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(1.5, max_r)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var h := get_terrain_height(x, z)

		if h < -1.0:
			continue

		var y := get_surface_y(x, z, grass_y_offset)
		var inst := grass_scene.instantiate() as Node3D
		var s := rng.randf_range(0.7, 1.3)
		inst.scale = Vector3(s, s, s)
		world_root.add_child(inst)
		inst.global_position = Vector3(x, y, z)
		inst.rotation.y = rng.randf_range(0.0, TAU)
