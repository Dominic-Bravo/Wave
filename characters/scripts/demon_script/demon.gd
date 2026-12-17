extends Node3D

@export var player: Node3D

@onready var spawn_point: Marker3D = $Visuals/SpellSpawnPoint
@onready var anim_player: AnimationPlayer = $Visuals/Enemy/AnimationPlayer

@onready var health_comp: Node = $Components/HealthComponent
@onready var move_comp: Node = $Components/MovementComponent
@onready var combat_comp: Node = $Components/CombatComponent
@onready var anim_comp: Node = $Components/AnimationComponent
@onready var grab_skill: Node = $Components/GrabSkillComponent

func _ready() -> void:
	if not is_in_group("enemy"):
		add_to_group("enemy")

	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D

	if health_comp != null:
		health_comp.setup(self)
		health_comp.hit_stun_started.connect(_on_hit_stun_started)
		health_comp.hit_stun_ended.connect(_on_hit_stun_ended)
		health_comp.died.connect(_on_died)

	if move_comp != null:
		move_comp.setup(self)

	if combat_comp != null:
		combat_comp.setup(self, spawn_point)
		combat_comp.fired.connect(_on_fired)

	if anim_comp != null:
		anim_comp.setup(anim_player)
		anim_comp.hit_animation_finished.connect(_on_hit_anim_finished)

	if grab_skill != null:
		if grab_skill.has_method("setup"):
			grab_skill.setup(self, spawn_point)
		if grab_skill.has_signal("grab_fired") and not grab_skill.grab_fired.is_connected(_on_fired):
			grab_skill.grab_fired.connect(_on_fired)

func is_dying() -> bool:
	return health_comp != null and bool(health_comp.get("is_dying"))

func take_damage(amount: int) -> void:
	if health_comp == null:
		return
	var hit_len: float = 0.0
	if anim_comp != null and anim_comp.has_method("get_hit_duration"):
		hit_len = float(anim_comp.get_hit_duration())
	health_comp.take_damage(amount, hit_len)

func _physics_process(delta: float) -> void:
	if is_dying() or player == null:
		return

	var holding_player: bool = false
	if grab_skill != null and grab_skill.has_method("update_grab_state"):
		holding_player = bool(grab_skill.update_grab_state(delta))

	if combat_comp == null:
		return

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var fire_range: float = float(combat_comp.get("fire_range"))

	if dist <= fire_range and dist > 0.01:
		var dir := to_player / dist
		var stunned: bool = health_comp != null and bool(health_comp.get("is_hit_stunned"))
		var can_act: bool = not stunned and not holding_player

		if move_comp != null:
			var moved: bool = move_comp.move_and_orient(dir, dist, can_act, delta)
			if moved and anim_comp != null:
				anim_comp.play_walk_if_idle(stunned)

		if can_act and grab_skill != null and grab_skill.has_method("try_grab"):
			if grab_skill.try_grab(player, dist, true, delta):
				return

		if can_act and combat_comp.has_method("try_fire"):
			combat_comp.try_fire(player, dist, true, delta)

func _on_hit_stun_started(_duration: float) -> void:
	if anim_comp != null:
		anim_comp.play_hit()

func _on_hit_stun_ended() -> void:
	if anim_comp != null:
		anim_comp.reset_speed()

func _on_hit_anim_finished() -> void:
	if health_comp != null:
		health_comp.finish_hit_stun()

func _on_fired() -> void:
	if anim_comp != null:
		anim_comp.play_attack()

func _on_died() -> void:
	if grab_skill != null and grab_skill.has_method("release_grab"):
		grab_skill.release_grab()

	var wait_time: float = 0.8
	if anim_comp != null:
		wait_time = float(anim_comp.play_death_and_get_length())
	get_tree().create_timer(wait_time).timeout.connect(queue_free)
