extends Area3D

@export var speed := 14.0
@export var damage := 10
@export var trail_vfx_scene: PackedScene

@onready var lifetime_timer: Timer = $LifetimeTimer

var _direction := Vector3.FORWARD
var _trail_vfx: Node3D

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if lifetime_timer != null:
		lifetime_timer.timeout.connect(_despawn)
		lifetime_timer.start()

func attach_trail(vfx_scene: PackedScene) -> void:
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

func launch(target_pos: Vector3) -> void:
	var to_target := target_pos - global_position
	if to_target.length_squared() > 0.0001:
		_direction = to_target.normalized()
		var up_axis := Vector3.UP if abs(_direction.dot(Vector3.UP)) < 0.999 else Vector3.FORWARD
		look_at(global_position + _direction, up_axis)
	else:
		_direction = (-global_transform.basis.z).normalized()

func _physics_process(delta: float) -> void:
	global_position += _direction * speed * delta

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemy"):
		return

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)

	_despawn()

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
