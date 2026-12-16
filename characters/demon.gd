extends Node3D

@export var projectile_scene: PackedScene
@export var player: Node3D
@export var fire_interval := 2.0
@export var fire_range := 25.0
@export var aim_height_offset := 1.2
@export var attack_anim := "CharacterArmature|Weapon"

@onready var spawn_point: Marker3D = $Visuals/SpellSpawnPoint
@onready var anim_player: AnimationPlayer = $Visuals/Enemy/AnimationPlayer # Adjust path to match demon.tscn

var _fire_timer := 0.0

func _ready() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D

func _physics_process(delta: float) -> void:
	if player == null or projectile_scene == null or spawn_point == null:
		return

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if dist <= fire_range and dist > 0.01:
		var look_target := global_position + Vector3(to_player.x, 0.0, to_player.z)
		look_at(look_target, Vector3.UP)

		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_play_attack_and_fire()
			_fire_timer = fire_interval

func _play_attack_and_fire() -> void:
	if anim_player != null and not attack_anim.is_empty() and anim_player.has_animation(attack_anim):
		anim_player.play(attack_anim, 0.1)
	_fire_at_player()

func _fire_at_player() -> void:
	if projectile_scene == null:
		push_warning("Demon missing projectile_scene!")
		return
	if spawn_point == null:
		push_warning("Demon missing spawn_point ($SpellSpawnPoint)!")
		return
	if player == null:
		push_warning("Demon has no player target!")
		return

	var projectile := projectile_scene.instantiate() as Area3D
	if projectile == null:
		push_warning("projectile_scene root is not an Area3D!")
		return

	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_point.global_position
	print("Spawned projectile at: ", projectile.global_position)

	var aim_point := player.global_position + Vector3(0.0, aim_height_offset, 0.0)
	projectile.launch(aim_point)
	
