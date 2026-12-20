extends Node

signal health_changed(current_health: int, max_health: int)
signal died

@export var max_health := 1000
@export var hit_anim := "CharacterArmature|HitRecieve"
@export var death_anim := "CharacterArmature|Death"
@export var hit_stun_duration := 0.25
@export var respawn_delay := 0.0
@export var quit_on_death := false
@export var hit_flash_scene: PackedScene
@export var hit_flash_duration := 0.12

var health := 1000
var is_dying := false
var is_hit_stunned := false
var _hit_stun_timer := 0.0

var _player: CharacterBody3D
var _anim_player: AnimationPlayer
var _visual: Node3D
var _hit_flash: Node3D

func setup(player: CharacterBody3D, anim_player: AnimationPlayer, visual: Node3D) -> void:
	_player = player
	_anim_player = anim_player
	_visual = visual
	health = max_health
	health_changed.emit(health, max_health)
	
	if hit_flash_scene != null and _visual != null:
		_hit_flash = hit_flash_scene.instantiate() as Node3D
		_visual.add_child(_hit_flash)
		_hit_flash.setup(_visual)

func _physics_process(delta: float) -> void:
	if is_dying or not is_hit_stunned:
		return

	_hit_stun_timer -= delta
	if _player != null and _player.has_method("get_move_speed"):
		var spd: float = _player.get_move_speed()
		_player.velocity.x = move_toward(_player.velocity.x, 0.0, spd * 2.0 * delta)
		_player.velocity.z = move_toward(_player.velocity.z, 0.0, spd * 2.0 * delta)

	if _hit_stun_timer <= 0.0:
		is_hit_stunned = false

func take_damage(amount: int) -> void:
	if amount <= 0 or health <= 0 or is_dying:
		return
	
	if _hit_flash != null:
		_hit_flash.trigger_hit(hit_flash_duration)
	
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)

	if health <= 0:
		_start_death()
		return

	_start_hit_reaction()

func _start_hit_reaction() -> void:
	is_hit_stunned = true
	if _player != null and "cancel_roll" in _player:
		_player.cancel_roll()
	if _visual != null:
		_visual.rotation = Vector3.ZERO

	var clip_len := hit_stun_duration
	if _anim_player != null and not hit_anim.is_empty() and _anim_player.has_animation(hit_anim):
		_anim_player.speed_scale = 1.0
		_anim_player.play(hit_anim, 0.05)
		clip_len = maxf(_anim_player.get_animation(hit_anim).length, 0.1)

	_hit_stun_timer = maxf(hit_stun_duration, clip_len)

func _start_death() -> void:
	if is_dying:
		return

	is_dying = true
	is_hit_stunned = false
	if _player != null and "cancel_roll" in _player:
		_player.cancel_roll()
	if _visual != null:
		_visual.rotation = Vector3.ZERO

	if _player != null:
		_player.velocity.x = 0.0
		_player.velocity.z = 0.0

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	died.emit()

	var clip_len := 1.0
	if _anim_player != null and not death_anim.is_empty() and _anim_player.has_animation(death_anim):
		_anim_player.speed_scale = 1.0
		_anim_player.play(death_anim, 0.08)
		clip_len = maxf(_anim_player.get_animation(death_anim).length, 0.1)

	if quit_on_death:
		get_tree().create_timer(clip_len).timeout.connect(_quit_game)
	elif respawn_delay > 0.0:
		var wait_time := maxf(clip_len, respawn_delay)
		get_tree().create_timer(wait_time).timeout.connect(_reload_current_scene)

func _reload_current_scene() -> void:
	if is_inside_tree():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().reload_current_scene()

func _quit_game() -> void:
	if is_inside_tree():
		get_tree().quit()
