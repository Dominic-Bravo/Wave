extends Node

@export var projectile_scene: PackedScene
@export var attack_cooldown := 0.35
@export var max_aim_distance := 100.0
@export var attack_anim := "CharacterArmature|Sword_Slash"

var damage_multiplier := 1.0

var _cooldown_timer := 0.0
var _player: CharacterBody3D
var _camera: Camera3D
var _spell_spawn: Marker3D
var _anim_player: AnimationPlayer

func setup(player: CharacterBody3D, camera: Camera3D, spell_spawn: Marker3D, anim_player: AnimationPlayer) -> void:
	_player = player
	_camera = camera
	_spell_spawn = spell_spawn
	_anim_player = anim_player

func set_damage_multiplier(value: float) -> void:
	damage_multiplier = maxf(value, 0.1)

func get_damage_multiplier() -> float:
	return damage_multiplier

func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

func try_attack(blocked: bool, can_play_anim: bool) -> void:
	if blocked or _cooldown_timer > 0.0:
		return
	if projectile_scene == null or _spell_spawn == null or _player == null:
		return

	_cooldown_timer = attack_cooldown

	var projectile := projectile_scene.instantiate() as Area3D
	if projectile == null:
		return

	var aim_point := _get_aim_point()
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = _spell_spawn.global_position

	if projectile.has_method("launch"):
		projectile.launch(aim_point)

	_apply_damage_multiplier_to_projectile(projectile)

	if can_play_anim and not attack_anim.is_empty() and _anim_player != null and _anim_player.has_animation(attack_anim):
		_anim_player.play(attack_anim, 0.08)

func _apply_damage_multiplier_to_projectile(projectile: Area3D) -> void:
	if is_equal_approx(damage_multiplier, 1.0):
		return

	if projectile.has_method("set_damage_multiplier"):
		projectile.set_damage_multiplier(damage_multiplier)
		return

	var current_dmg: Variant = projectile.get("damage")
	if current_dmg is int:
		var scaled_int := maxi(int(round(float(current_dmg) * damage_multiplier)), 1)
		if projectile.has_method("set_damage"):
			projectile.set_damage(scaled_int)
		else:
			projectile.set("damage", scaled_int)
	elif current_dmg is float:
		var scaled_float := maxf(float(current_dmg) * damage_multiplier, 0.1)
		if projectile.has_method("set_damage"):
			projectile.set_damage(scaled_float)
		else:
			projectile.set("damage", scaled_float)

func _get_aim_point() -> Vector3:
	if _camera == null:
		return _player.global_position + (-_player.global_transform.basis.z) * 20.0

	var ray_origin := _camera.global_position
	var ray_dir := (-_camera.global_transform.basis.z).normalized()
	var ray_end := ray_origin + ray_dir * max_aim_distance

	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = [_player]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not result.is_empty():
		return result.position

	return ray_end
