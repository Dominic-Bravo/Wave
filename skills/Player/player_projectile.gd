extends Area3D

@export var speed := 24.0
@export var damage := 25
@export var lifetime := 3.0

var _direction := Vector3.FORWARD
var _age := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func launch(target_pos: Vector3) -> void:
	var to_target := target_pos - global_position
	if to_target.length_squared() > 0.0001:
		_direction = to_target.normalized()
		look_at(global_position + _direction, Vector3.UP)
	else:
		_direction = (-global_transform.basis.z).normalized()

func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	global_position += _direction * speed * delta

func _on_body_entered(body: Node3D) -> void:
	# Do not collide with the player who fired it
	if body.is_in_group("player"):
		return

	if body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()
