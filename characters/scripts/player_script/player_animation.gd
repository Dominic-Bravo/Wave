extends Node

@export var idle_anim := "CharacterArmature|Idle"
@export var run_forward_anim := "CharacterArmature|Run"
@export var run_back_anim := "CharacterArmature|Run_Back"
@export var run_left_anim := "CharacterArmature|Run_Left"
@export var run_right_anim := "CharacterArmature|Run_Right"
@export var roll_anim := "CharacterArmature|Roll"
@export var jump_anim := "CharacterArmature|Run"

var _anim_player: AnimationPlayer

func setup(anim_player: AnimationPlayer) -> void:
	_anim_player = anim_player

func play_roll() -> void:
	if _anim_player != null and not roll_anim.is_empty() and _anim_player.has_animation(roll_anim):
		_anim_player.play(roll_anim, 0.1)

func update_state(input_dir: Vector2, on_floor: bool, is_rolling: bool, locked: bool) -> void:
	if _anim_player == null or locked:
		return

	if is_rolling:
		if not roll_anim.is_empty() and _anim_player.has_animation(roll_anim) and _anim_player.current_animation != roll_anim:
			_anim_player.play(roll_anim, 0.1)
		return

	var target_anim := idle_anim
	if not jump_anim.is_empty() and not on_floor and _anim_player.has_animation(jump_anim):
		target_anim = jump_anim
	elif input_dir.length() > 0.1:
		target_anim = _pick_move_animation(input_dir)

	if target_anim.is_empty() or not _anim_player.has_animation(target_anim):
		return

	if _anim_player.current_animation != target_anim or not _anim_player.is_playing():
		_anim_player.play(target_anim, 0.15)

func _pick_move_animation(input_dir: Vector2) -> String:
	if absf(input_dir.y) >= absf(input_dir.x):
		if input_dir.y < 0.0 and _anim_player.has_animation(run_forward_anim):
			return run_forward_anim
		if input_dir.y > 0.0 and _anim_player.has_animation(run_back_anim):
			return run_back_anim
	else:
		if input_dir.x < 0.0 and _anim_player.has_animation(run_left_anim):
			return run_left_anim
		if input_dir.x > 0.0 and _anim_player.has_animation(run_right_anim):
			return run_right_anim

	if _anim_player.has_animation(run_forward_anim):
		return run_forward_anim
	return idle_anim
