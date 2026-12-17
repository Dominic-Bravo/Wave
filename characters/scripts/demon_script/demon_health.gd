extends Node

signal hit_stun_started(duration: float)
signal hit_stun_ended
signal died

@export var max_health := 100
@export var hit_stun_duration := 0.25

var health := 100
var is_dying := false
var is_hit_stunned := false
var _hit_stun_timer := 0.0
var _demon: Node3D

func setup(demon: Node3D) -> void:
	_demon = demon
	health = max_health

func _physics_process(delta: float) -> void:
	if is_dying or not is_hit_stunned:
		return

	_hit_stun_timer -= delta
	if _hit_stun_timer <= 0.0:
		is_hit_stunned = false
		hit_stun_ended.emit()

func take_damage(amount: int, hit_clip_length: float) -> void:
	if amount <= 0 or health <= 0 or is_dying:
		return

	health = maxi(health - amount, 0)
	if health <= 0:
		_start_death()
		return

	is_hit_stunned = true
	_hit_stun_timer = maxf(hit_clip_length, hit_stun_duration)
	hit_stun_started.emit(_hit_stun_timer)

func finish_hit_stun() -> void:
	if is_hit_stunned:
		is_hit_stunned = false
		_hit_stun_timer = 0.0
		hit_stun_ended.emit()

func _start_death() -> void:
	if is_dying:
		return
	is_dying = true
	is_hit_stunned = false
	_hit_stun_timer = 0.0
	if _demon != null:
		_disable_collisions(_demon)
	died.emit()

func _disable_collisions(node: Node) -> void:
	if node is CollisionObject3D:
		var col_obj := node as CollisionObject3D
		col_obj.collision_layer = 0
		col_obj.collision_mask = 0
	for child in node.get_children():
		_disable_collisions(child)
