extends Area3D

@export var speed := 24.0
@export var damage := 25
@export var lifetime := 3.0

@export var trail_vfx_scene: PackedScene
@export var explosion_scene: PackedScene

var _trail_vfx: Node3D
var _has_exploded := false

var _direction := Vector3.FORWARD
var _age := 0.0
var _has_hit := false

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if trail_vfx_scene != null and _trail_vfx == null:
		attach_trail(trail_vfx_scene)

func attach_trail(vfx_scene: PackedScene) -> void:
	var scene_to_use := vfx_scene if vfx_scene != null else trail_vfx_scene
	if scene_to_use == null:
		return

	if _trail_vfx != null and is_instance_valid(_trail_vfx):
		_trail_vfx.queue_free()
		_trail_vfx = null

	var inst := scene_to_use.instantiate()
	if inst is Node3D:
		_trail_vfx = inst
		add_child(_trail_vfx)
		_trail_vfx.position = Vector3.ZERO
		if _trail_vfx is GPUParticles3D:
			var p := _trail_vfx as GPUParticles3D
			p.emitting = false
			p.restart()
			p.emitting = true

func launch(target_pos: Vector3) -> void:
	var to_target := target_pos - global_position
	if to_target.length_squared() > 0.0001:
		_direction = to_target.normalized()
	else:
		_direction = (-global_transform.basis.z).normalized()

	if _direction.length_squared() > 0.0001:
		var up_axis := Vector3.UP if absf(_direction.dot(Vector3.UP)) < 0.999 else Vector3.FORWARD
		look_at(global_position + _direction, up_axis)

func _physics_process(delta: float) -> void:
	if _has_hit:
		return

	_age += delta
	if _age >= lifetime:
		_despawn()
		return

	global_position += _direction * speed * delta

func _on_body_entered(body: Node3D) -> void:
	if _has_hit:
		return
	if body.is_in_group("player"):
		return

	_has_hit = true
	if body.has_method("take_damage"):
		body.take_damage(damage)

	_spawn_explosion()
	_despawn()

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

	if anim_player != null and anim_player.has_animation("explosion_v2"):
		anim_player.play("explosion_v2")
		anim_player.animation_finished.connect(func(_finished_name: String) -> void:
			if is_instance_valid(inst):
				inst.queue_free()
		, CONNECT_ONE_SHOT)
		return

	if inst is GPUParticles3D:
		inst.emitting = true

func _despawn() -> void:
	if _trail_vfx != null and is_instance_valid(_trail_vfx):
		var trail := _trail_vfx
		_trail_vfx = null
		if trail is GPUParticles3D:
			var p := trail as GPUParticles3D
			p.emitting = false
			var parent_node := get_tree().current_scene if get_tree().current_scene != null else get_parent()
			if parent_node != null and trail.get_parent() != null:
				var xf := trail.global_transform
				trail.get_parent().remove_child(trail)
				parent_node.add_child(trail)
				trail.global_transform = xf
			var wait_s := maxf(p.lifetime + 0.2, 0.25)
			get_tree().create_timer(wait_s).timeout.connect(func() -> void:
				if is_instance_valid(trail):
					trail.queue_free()
			)

	queue_free()
