extends Area3D

@export var speed := 18.0
@export var lifetime := 2.5

var _velocity := Vector3.ZERO
var _source_combat: Node = null
var _demon: Node3D = null
var _age := 0.0
var _has_caught := false

func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)

func configure(demon: Node3D, source_combat: Node) -> void:
	_demon = demon
	_source_combat = source_combat

func launch(target_pos: Vector3) -> void:
	var dir := (target_pos - global_position).normalized()
	if dir.length_squared() < 0.0001:
		dir = -global_transform.basis.z
	_velocity = dir * speed
	look_at(global_position + dir, Vector3.UP)

func _physics_process(delta: float) -> void:
	if _has_caught:
		return
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += _velocity * delta

func _on_body_entered(body: Node3D) -> void:
	_try_catch(body)

func _on_area_entered(area: Area3D) -> void:
	_try_catch(area.get_parent())

func _try_catch(candidate: Node) -> void:
	if _has_caught or candidate == null:
		return
	if candidate == _demon or (candidate is Node and _demon != null and _demon.is_ancestor_of(candidate)):
		return
	if candidate.is_in_group("player") or candidate.has_method("set_grabbed"):
		_has_caught = true
		if _source_combat != null and _source_combat.has_method("on_player_caught"):
			_source_combat.on_player_caught(candidate)
		queue_free()
