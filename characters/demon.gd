extends Node3D

@export_group("Crowd Separation")
@export var separation_radius := 2.4
@export var separation_strength := 4.5
@export var scatter_strafe_speed := 1.1

var _strafe_sign := 1.0

@export var projectile_scene: PackedScene
@export var player: Node3D
@export var fire_interval := 2.0
@export var fire_range := 25.0
@export var aim_height_offset := 1.2
@export var attack_anim := "CharacterArmature|Weapon"

@export_group("Movement")
@export var move_speed := 3.5
@export var min_distance := 4.0
@export var preferred_range := 12.0
@export var walk_anim := "CharacterArmature|Walk" # Set to "" if you don't have a walk clip

@export_group("Health & Reactions")
@export var max_health := 100
@export var hit_anim := "CharacterArmature|HitReact"
@export var death_anim := "CharacterArmature|Death"
@export var hit_stun_duration := 0.25
@export var hit_anim_speed := 0.75

@onready var spawn_point: Marker3D = $Visuals/SpellSpawnPoint
@onready var anim_player: AnimationPlayer = $Visuals/Enemy/AnimationPlayer

var health := 100
var _fire_timer := 0.0
var _is_dying := false
var _hit_stun_timer := 0.0

func _ready() -> void:
	health = max_health
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
	if anim_player != null and not anim_player.animation_finished.is_connected(_on_animation_finished):
		anim_player.animation_finished.connect(_on_animation_finished)
	if not is_in_group("enemy"):
		add_to_group("enemy")
	_strafe_sign = -1.0 if randf() < 0.5 else 1.0

func take_damage(amount: int) -> void:
	if amount <= 0 or health <= 0 or _is_dying:
		return

	health = maxi(health - amount, 0)
	if health <= 0:
		_start_death()
		return

	_play_hit_reaction()

func _play_walk_anim_if_idle() -> void:
	if anim_player == null or walk_anim.is_empty():
		return
	if not anim_player.has_animation(walk_anim):
		return
	# Avoid overriding active one-shot reaction/attack clips
	if _hit_stun_timer > 0.0:
		return
	if anim_player.current_animation == attack_anim and anim_player.is_playing():
		return
	if anim_player.current_animation != walk_anim or not anim_player.is_playing():
		anim_player.speed_scale = 1.0
		anim_player.play(walk_anim, 0.12)

func _play_hit_reaction() -> void:
	var wait_time := hit_stun_duration
	if anim_player != null and not hit_anim.is_empty() and anim_player.has_animation(hit_anim):
		var safe_speed := maxf(hit_anim_speed, 0.05)
		anim_player.speed_scale = safe_speed
		anim_player.play(hit_anim, 0.05)
		wait_time = maxf(anim_player.get_animation(hit_anim).length / safe_speed, hit_stun_duration)
	else:
		if anim_player != null:
			anim_player.speed_scale = 1.0

	_hit_stun_timer = wait_time

func _start_death() -> void:
	_is_dying = true
	_hit_stun_timer = 0.0

	# Disable collision bodies/areas under Demon so stray projectiles don't re-hit a dying demon
	_disable_collisions(self)

	var wait_time := 0.8
	if anim_player != null and not death_anim.is_empty() and anim_player.has_animation(death_anim):
		anim_player.speed_scale = 1.0
		anim_player.play(death_anim, 0.08)
		wait_time = maxf(anim_player.get_animation(death_anim).length, 0.1)

	get_tree().create_timer(wait_time).timeout.connect(queue_free)

func _disable_collisions(node: Node) -> void:
	if node is CollisionObject3D:
		var col_obj := node as CollisionObject3D
		col_obj.collision_layer = 0
		col_obj.collision_mask = 0
	for child in node.get_children():
		_disable_collisions(child)

func _physics_process(delta: float) -> void:
	if _is_dying:
		return

	if _hit_stun_timer > 0.0:
		_hit_stun_timer -= delta
		if _hit_stun_timer <= 0.0 and anim_player != null:
			anim_player.speed_scale = 1.0

	if player == null or projectile_scene == null or spawn_point == null:
		return

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if dist <= fire_range and dist > 0.01:
		var dir := to_player / dist
		var look_target := global_position + Vector3(dir.x, 0.0, dir.z)
		look_at(look_target, Vector3.UP)

		var move_vec := Vector3.ZERO
		if _hit_stun_timer <= 0.0:
			if dist > preferred_range:
				move_vec += dir * move_speed
			elif dist < min_distance:
				move_vec -= dir * (move_speed * 0.6)

			# Push away from nearby demons so they don't stack on top of each other
			var sep := _compute_separation()
			move_vec += sep * separation_strength

			# Add a gentle sideways scatter while moving so they spread out
			if move_vec.length_squared() > 0.01:
				var side := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign
				move_vec += side * scatter_strafe_speed

		if move_vec.length_squared() > 0.0001:
			global_position += move_vec * delta
			_play_walk_anim_if_idle()

		if _hit_stun_timer <= 0.0:
			_fire_timer -= delta
			if _fire_timer <= 0.0:
				_play_attack_and_fire()
				_fire_timer = fire_interval

func _compute_separation() -> Vector3:
	if separation_radius <= 0.01:
		return Vector3.ZERO

	var push := Vector3.ZERO
	var radius_sq := separation_radius * separation_radius

	for node in get_tree().get_nodes_in_group("enemy"):
		if node == self or not (node is Node3D):
			continue
		var other := node as Node3D
		if not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if "_is_dying" in other and other._is_dying:
			continue

		var offset := global_position - other.global_position
		offset.y = 0.0
		var dist_sq := offset.length_squared()
		if dist_sq > 0.0001 and dist_sq < radius_sq:
			var dist_other := sqrt(dist_sq)
			var strength := (separation_radius - dist_other) / separation_radius
			push += (offset / dist_other) * strength

	return push

func _play_attack_and_fire() -> void:
	if anim_player != null and not attack_anim.is_empty() and anim_player.has_animation(attack_anim):
		anim_player.speed_scale = 1.0
		anim_player.play(attack_anim, 0.1)
	_fire_at_player()

func _fire_at_player() -> void:
	if _is_dying:
		return
	if projectile_scene == null:
		return
	if spawn_point == null:
		return
	if player == null:
		return

	var projectile := projectile_scene.instantiate() as Area3D
	if projectile == null:
		return

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_point.global_position

	var aim_point := player.global_position + Vector3(0.0, aim_height_offset, 0.0)
	projectile.launch(aim_point)

func _on_animation_finished(anim_name: StringName) -> void:
	if String(anim_name) == hit_anim:
		_hit_stun_timer = 0.0
		if anim_player != null:
			anim_player.speed_scale = 1.0
