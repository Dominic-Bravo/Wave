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

# Path width & blending
@export var path_half_width: float = 3.2
@export var path_blend_width: float = 4.5
@export var allow_props_on_path: bool = true
@export var path_clear_margin: float = 0.85

# Randomized path slopes & steep climbs/drops per run
@export var path_slope_height: float = 2.5
@export var path_steep_height: float = 3.0
@export var path_profile_frequency: float = 0.08

# Surrounding mountains & outer boundary (randomized per run)
@export var mountain_height: float = 5.5
@export var mountain_frequency: float = 0.022
@export var cliff_height: float = 6.0
@export var min_solid_spacing: float = 3.5

# Min / Max counts to generate per run
@export_group("Prop Spawn Counts")
@export var obstacle_count_min: int = 6
@export var obstacle_count_max: int = 14
@export var tree_count_min: int = 12
@export var tree_count_max: int = 28
@export var grass_count_min: int = 60
@export var grass_count_max: int = 140

@export_group("Prop Scatter & Spacing")
@export var prop_scatter_radius_ratio: float = 1.0
@export_range(0.0, 1.0, 0.05) var path_bias_ratio: float = 0.0

@export var obstacle_y_offset: float = 0.0
@export var tree_y_offset: float = -0.05
@export var grass_y_offset: float = 0.02

@onready var world_root: Node3D = $WorldRoot

var path_points_3d: PackedVector3Array = PackedVector3Array()
var mountain_noise: FastNoiseLite
var path_elev_noise: FastNoiseLite
var terrain_body: StaticBody3D
var solid_positions: Array[Vector2] = []

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var run_seed := rng.randi()
	print("Island seed: ", run_seed, " | radius: ", island_radius, " | scatter ratio: ", prop_scatter_radius_ratio)
	generate_world(run_seed)

func _roll_count(rng: RandomNumberGenerator, min_val: int, max_val: int) -> int:
	var low := mini(min_val, max_val)
	var high := maxi(min_val, max_val)
	return rng.randi_range(low, high)

func build_varied_path(rng: RandomNumberGenerator) -> void:
	path_points_3d.clear()
	if fixed_path_node == null or fixed_path_node.curve == null:
		push_warning("Assign a Path3D with points to fixed_path_node.")
		return

	var curve := fixed_path_node.curve
	var total_len := curve.get_baked_length()
	if total_len <= 0.01:
		push_warning("Path3D curve has no length. Add at least 2 points.")
		return

	path_elev_noise = FastNoiseLite.new()
	path_elev_noise.seed = rng.randi()
	path_elev_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	path_elev_noise.frequency = path_profile_frequency

	var phase := rng.randf_range(0.0, TAU)
	var steep_mult := rng.randf_range(0.5, 1.35)
	var sample_count := 128

	for i in range(sample_count + 1):
		var frac := float(i) / float(sample_count)
		var dist_along := frac * total_len
		var pt_world := fixed_path_node.to_global(curve.sample_baked(dist_along, true))

		var n := path_elev_noise.get_noise_1d(dist_along * 12.0)
		var wave := sin(dist_along * path_profile_frequency * 4.0 + phase)
		var steep_wave := pow(clampf(cos(dist_along * path_profile_frequency * 2.2 + phase * 0.7), 0.0, 1.0), 3.0)

		var slope_offset := (n * 0.6 + wave * 0.4) * path_slope_height
		var steep_offset := steep_wave * path_steep_height * steep_mult

		var start_ease := smoothstep(0.0, 0.12, frac)
		pt_world.y += (slope_offset + steep_offset) * start_ease
		path_points_3d.append(pt_world)

func _closest_path_info_2d(x: float, z: float) -> Dictionary:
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

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	mountain_noise = FastNoiseLite.new()
	mountain_noise.seed = rng.randi()
	mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mountain_noise.frequency = mountain_frequency

	build_varied_path(rng)
	build_island_mesh()
	position_player()

	var obstacle_target := _roll_count(rng, obstacle_count_min, obstacle_count_max)
	var tree_target := _roll_count(rng, tree_count_min, tree_count_max)
	var grass_target := _roll_count(rng, grass_count_min, grass_count_max)

	place_obstacles(rng, obstacle_target)
	place_trees(rng, tree_target)
	place_grass(rng, grass_target)

func get_terrain_height(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var r_norm := dist / maxf(island_radius, 0.001)

	var m_raw := (mountain_noise.get_noise_2d(x, z) + 1.0) * 0.5
	var center_factor := smoothstep(center_clear_radius * 0.6, center_clear_radius * 2.2, dist)
	var hills_and_mountains := pow(m_raw, 1.5) * mountain_height * center_factor

	var rim_rise := pow(clampf((r_norm - 0.82) / 0.18, 0.0, 1.0), 2.6) * cliff_height
	var edge_drop := 0.0
	if r_norm > 1.0:
		edge_drop = pow(clampf((r_norm - 1.0) / 0.25, 0.0, 1.0), 1.5) * (cliff_height + 5.0)

	var surrounding_h := hills_and_mountains + rim_rise - edge_drop
	var path_info := get_path_blend_and_height(x, z)
	return lerpf(surrounding_h, path_info.y, path_info.x)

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

func build_island_mesh() -> void:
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
	if not allow_props_on_path and distance_to_fixed_path_2d(pos_2d.x, pos_2d.y) < path_half_width * path_clear_margin:
		return false
	for existing in solid_positions:
		if pos_2d.distance_to(existing) < min_solid_spacing:
			return false
	return true

func _sample_prop_position(rng: RandomNumberGenerator, min_r: float, max_r: float, near_path_max_offset: float) -> Vector2:
	var safe_min_r := maxf(0.0, minf(min_r, max_r))
	var safe_max_r := maxf(safe_min_r + 0.1, max_r)

	if path_points_3d.size() >= 2 and path_bias_ratio > 0.0 and rng.randf() < path_bias_ratio:
		var idx := rng.randi_range(0, path_points_3d.size() - 2)
		var a3 := path_points_3d[idx]
		var b3 := path_points_3d[idx + 1]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var seg := b - a
		if seg.length_squared() > 0.0001:
			var t := rng.randf()
			var base_pt := a + seg * t
			var normal_2d := Vector2(-seg.y, seg.x).normalized()
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var offset := rng.randf_range(0.0, maxf(near_path_max_offset, 0.5))
			return base_pt + normal_2d * (side * offset)

	var r_sq := rng.randf_range(safe_min_r * safe_min_r, safe_max_r * safe_max_r)
	var radius := sqrt(r_sq)
	var angle := rng.randf_range(0.0, TAU)
	return Vector2(cos(angle), sin(angle)) * radius

func place_obstacles(rng: RandomNumberGenerator, count: int) -> void:
	if not obstacle_scene or count <= 0:
		return
	var placed := 0
	var attempts := 0
	var max_r := island_radius * prop_scatter_radius_ratio

	while placed < count and attempts < count * 50:
		attempts += 1
		var pos_2d := _sample_prop_position(rng, 0.0, max_r, path_half_width + 6.0)
		if pos_2d.length() > max_r:
			continue
		if not can_place_solid(pos_2d):
			continue

		var y := get_surface_y(pos_2d.x, pos_2d.y, obstacle_y_offset)
		var inst := obstacle_scene.instantiate() as Node3D
		inst.rotation.y = rng.randf_range(0.0, TAU)
		world_root.add_child(inst)
		inst.global_position = Vector3(pos_2d.x, y, pos_2d.y)
		solid_positions.append(pos_2d)
		placed += 1
	print("Obstacles placed: ", placed, "/", count)

func place_trees(rng: RandomNumberGenerator, count: int) -> void:
	if not tree_scene or count <= 0:
		return
	var placed := 0
	var attempts := 0
	var max_r := island_radius * prop_scatter_radius_ratio

	while placed < count and attempts < count * 50:
		attempts += 1
		var pos_2d := _sample_prop_position(rng, 0.0, max_r, path_half_width + 8.0)
		if pos_2d.length() > max_r:
			continue
		if not can_place_solid(pos_2d):
			continue

		var h := get_terrain_height(pos_2d.x, pos_2d.y)
		if h < -10.0:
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
	print("Trees placed: ", placed, "/", count)

func place_grass(rng: RandomNumberGenerator, count: int) -> void:
	if not grass_scene or count <= 0:
		return
	var max_r := island_radius * prop_scatter_radius_ratio
	var placed := 0
	var attempts := 0

	while placed < count and attempts < count * 40:
		attempts += 1
		var pos_2d := _sample_prop_position(rng, 0.0, max_r, path_half_width + 6.0)
		if pos_2d.length() > max_r:
			continue

		var h := get_terrain_height(pos_2d.x, pos_2d.y)
		if h < -10.0:
			continue

		var y := get_surface_y(pos_2d.x, pos_2d.y, grass_y_offset)
		var inst := grass_scene.instantiate() as Node3D
		var s := rng.randf_range(0.7, 1.3)
		inst.scale = Vector3(s, s, s)
		world_root.add_child(inst)
		inst.global_position = Vector3(pos_2d.x, y, pos_2d.y)
		inst.rotation.y = rng.randf_range(0.0, TAU)
		placed += 1
	print("Grass placed: ", placed, "/", count)

	var max_placed_dist := 0.0
	for child in world_root.get_children():
		if child == terrain_body:
			continue
		var d := Vector2(child.global_position.x, child.global_position.z).length()
		max_placed_dist = maxf(max_placed_dist, d)
	print("Max prop distance from origin: ", snappedf(max_placed_dist, 0.01), " / ", island_radius * prop_scatter_radius_ratio)
