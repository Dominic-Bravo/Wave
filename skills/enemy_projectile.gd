extends Area3D

@export var speed := 14.0
@export var damage := 10

@onready var lifetime_timer: Timer = $LifetimeTimer

var _direction := Vector3.FORWARD

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if lifetime_timer != null:
		lifetime_timer.timeout.connect(queue_free)

func launch(target_pos: Vector3) -> void:
	var to_target := target_pos - global_position
	if to_target.length_squared() > 0.0001:
		_direction = to_target.normalized()
		look_at(global_position + _direction, Vector3.UP)
	else:
		_direction = (-global_transform.basis.z).normalized()
	print("Projectile launched dir: ", _direction, " speed: ", speed)

func _physics_process(delta: float) -> void:
	global_position += _direction * speed * delta

func _on_body_entered(body: Node3D) -> void:
	# Ignore the caster / other enemies so projectiles don't self-destruct on spawn
	if body.is_in_group("enemy") or body.name == "Demon":
		return

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()
