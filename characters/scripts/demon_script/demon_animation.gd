extends Node

signal hit_animation_finished

@export var attack_anim := "CharacterArmature|Weapon"
@export var walk_anim := "CharacterArmature|Walk"
@export var hit_anim := "CharacterArmature|HitReact"
@export var death_anim := "CharacterArmature|Death"
@export var hit_anim_speed := 0.75

var _anim_player: AnimationPlayer

func setup(anim_player: AnimationPlayer) -> void:
	_anim_player = anim_player
	if _anim_player != null and not _anim_player.animation_finished.is_connected(_on_animation_finished):
		_anim_player.animation_finished.connect(_on_animation_finished)

func get_hit_duration() -> float:
	if _anim_player != null and not hit_anim.is_empty() and _anim_player.has_animation(hit_anim):
		var safe_speed := maxf(hit_anim_speed, 0.05)
		return _anim_player.get_animation(hit_anim).length / safe_speed
	return 0.0

func play_hit() -> void:
	if _anim_player == null or hit_anim.is_empty() or not _anim_player.has_animation(hit_anim):
		reset_speed()
		return
	var safe_speed := maxf(hit_anim_speed, 0.05)
	_anim_player.speed_scale = safe_speed
	_anim_player.play(hit_anim, 0.05)

func play_attack() -> void:
	if _anim_player != null and not attack_anim.is_empty() and _anim_player.has_animation(attack_anim):
		_anim_player.speed_scale = 1.0
		_anim_player.play(attack_anim, 0.1)

func play_walk_if_idle(is_hit_stunned: bool) -> void:
	if _anim_player == null or walk_anim.is_empty() or not _anim_player.has_animation(walk_anim):
		return
	if is_hit_stunned:
		return
	if _anim_player.current_animation == attack_anim and _anim_player.is_playing():
		return
	if _anim_player.current_animation != walk_anim or not _anim_player.is_playing():
		_anim_player.speed_scale = 1.0
		_anim_player.play(walk_anim, 0.12)

func play_death_and_get_length() -> float:
	if _anim_player != null and not death_anim.is_empty() and _anim_player.has_animation(death_anim):
		_anim_player.speed_scale = 1.0
		_anim_player.play(death_anim, 0.08)
		return maxf(_anim_player.get_animation(death_anim).length, 0.1)
	return 0.8

func reset_speed() -> void:
	if _anim_player != null:
		_anim_player.speed_scale = 1.0

func _on_animation_finished(anim_name: StringName) -> void:
	if String(anim_name) == hit_anim:
		reset_speed()
		hit_animation_finished.emit()
