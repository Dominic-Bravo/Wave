extends Node

signal hit_stun_started(duration: float)
signal hit_stun_ended
signal died

@export var max_health := 100
@export var hit_stun_duration := 0.25
@export var hit_flash_scene: PackedScene
@export var hit_flash_duration := 0.12

var health := 100
var is_dying := false
var is_hit_stunned := false
var _hit_stun_timer := 0.0
var _demon: Node3D
var _hit_flash: Node3D

func setup(demon: Node3D) -> void:
	_demon = demon
	health = max_health
	
	# character body hit flash upon taking damage.
	if hit_flash_scene != null and _demon != null:
		_hit_flash = hit_flash_scene.instantiate() as Node3D
		_demon.add_child(_hit_flash)
		_hit_flash.setup(_demon)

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
	
	if _hit_flash != null:
		_hit_flash.trigger_hit(hit_flash_duration)
	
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
