class_name ProjectileBase
extends Area3D

@export var speed := 14.0
@export var damage := 10
@export var trail_vfx_scene: PackedScene
@export var explosion_scene: PackedScene
@export var explosion_anim_name := &"explosion_v2"
@export var ignored_group := &""
@export var target_group := &""

@onready var lifetime_timer: Timer = $LifetimeTimer

var _direction := Vector3.FORWARD
var _trail_vfx: Node3D
var _has_exploded := false
var _has_hit := false
var _shooter: Node = null

func _ready() -> void:
	monitoring = true
	monitorable = true

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)

	if lifetime_timer != null:
		if not lifetime_timer.timeout.is_connected(_despawn):
			lifetime_timer.timeout.connect(_despawn)
		lifetime_timer.start()

func set_shooter(shooter: Node) -> void:
	_shooter = shooter

func attach_trail(vfx_scene: PackedScene = null) -> void:
	var scene_to_use := vfx_scene if vfx_scene != null else trail_vfx_scene
	if scene_to_use == null:
		return

	var inst := scene_to_use.instantiate()
	if inst is Node3D:
		_trail_vfx = inst
		add_child(_trail_vfx)
		_trail_vfx.position = Vector3.ZERO
		if _trail_vfx is GPUParticles3D:
			_trail_vfx.emitting = true

func launch(target_pos: Vector3, shooter: Node = null) -> void:
	if shooter != null:
		_shooter = shooter

	var to_target := target_pos - global_position
	if to_target.length_squared() > 0.0001:
		_direction = to_target.normalized()
		var up_axis := Vector3.UP if absf(_direction.dot(Vector3.UP)) < 0.999 else Vector3.FORWARD
		look_at(global_position + _direction, up_axis)
	else:
		_direction = (-global_transform.basis.z).normalized()

func launch_direction(dir: Vector3, shooter: Node = null) -> void:
	if shooter != null:
		_shooter = shooter
	if dir.length_squared() > 0.0001:
		_direction = dir.normalized()
		var up_axis := Vector3.UP if absf(_direction.dot(Vector3.UP)) < 0.999 else Vector3.FORWARD
		look_at(global_position + _direction, up_axis)

func _physics_process(delta: float) -> void:
	if _has_hit:
		return

	var start_pos := global_position
	var end_pos := start_pos + _direction * speed * delta

	var space_state := get_world_3d().direct_space_state
	if space_state != null:
		var query := PhysicsRayQueryParameters3D.create(start_pos, end_pos, collision_mask)
		query.collide_with_bodies = true
		query.collide_with_areas = false

		var excludes: Array[RID] = [get_rid()]
		if _shooter is CollisionObject3D:
			excludes.append((_shooter as CollisionObject3D).get_rid())
		query.exclude = excludes

		var hit := space_state.intersect_ray(query)
		if not hit.is_empty():
			var collider := hit.get("collider") as Node3D
			if collider != null and not _should_ignore(collider):
				global_position = hit.get("position", end_pos)
				_handle_hit(collider)
				return

	global_position = end_pos

func _should_ignore(node: Node) -> bool:
	if node == null:
		return true
	if node == self or node == _shooter:
		return true
	if ignored_group != &"" and node.is_in_group(ignored_group):
		return true
	return false

func _on_body_entered(body: Node3D) -> void:
	if _has_hit or _should_ignore(body):
		return
	_handle_hit(body)

func _on_area_entered(area: Area3D) -> void:
	print("AREA ENTERED: ", name, " <-> ", area.name, " is_proj=", area is ProjectileBase)
	if _has_hit or not (area is ProjectileBase):
		return

	var other := area as ProjectileBase
	if other._has_hit:
		return

	# Skip same-shooter or same-projectile-group clashes
	if _shooter != null and other._shooter == _shooter:
		return
	if is_in_group(&"player_projectile") and other.is_in_group(&"player_projectile"):
		return
	if is_in_group(&"enemy_projectile") and other.is_in_group(&"enemy_projectile"):
		return

	# Let one side trigger the pair so both explode cleanly once
	if get_instance_id() < other.get_instance_id():
		_clash_explode(other)

func _clash_explode(other: ProjectileBase) -> void:
	_has_hit = true
	other._has_hit = true

	_spawn_explosion()
	other._spawn_explosion()

	_despawn()
	other._despawn()

func _handle_hit(collider: Node3D) -> void:
	if _has_hit:
		return
	_has_hit = true

	_apply_hit_effect(collider)
	_spawn_explosion()
	_despawn()

func _apply_hit_effect(collider: Node3D) -> void:
	if target_group != &"" and not collider.is_in_group(target_group):
		return
	if collider.has_method("take_damage"):
		collider.take_damage(damage)

func _spawn_explosion() -> void:
	if _has_exploded or explosion_scene == null:
		return
	_has_exploded = true

	var inst := explosion_scene.instantiate()
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent != null:
		parent.add_child(inst)

	if inst is Node3D:
		inst.global_position = global_position
	else:
		for node3d in inst.find_children("*", "Node3D", true, false):
			node3d.global_position = global_position

	var anim_player := inst as AnimationPlayer
	if anim_player == null:
		anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer

	if anim_player != null and explosion_anim_name != &"" and anim_player.has_animation(explosion_anim_name):
		anim_player.play(explosion_anim_name)
		anim_player.animation_finished.connect(func(_finished_name: String) -> void:
			if is_instance_valid(inst):
				inst.queue_free()
		, CONNECT_ONE_SHOT)
		return

	if inst is GPUParticles3D:
		inst.emitting = true

func _despawn() -> void:
	if _trail_vfx != null and is_instance_valid(_trail_vfx):
		var vfx := _trail_vfx
		_trail_vfx = null
		var world := get_tree().current_scene
		if world != null:
			vfx.reparent(world)
			if vfx is GPUParticles3D:
				vfx.emitting = false
				var wait_time: float = vfx.lifetime / maxf(vfx.speed_scale, 0.01) + 0.25
				get_tree().create_timer(wait_time).timeout.connect(func() -> void:
					if is_instance_valid(vfx):
						vfx.queue_free()
				)
			else:
				vfx.queue_free()

	queue_free()
