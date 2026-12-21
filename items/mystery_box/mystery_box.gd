extends Area3D

enum EffectType {
	SPEED_BOOST,
	DAMAGE_BOOST,
}

@export var enabled_effects: Array[EffectType] = [
	EffectType.SPEED_BOOST,
	EffectType.DAMAGE_BOOST,
]

@export_group("Speed Boost")
@export var speed_multiplier := 10
@export var speed_duration := 5.0 # Set to 0.0 for permanent

@export_group("Damage Boost")
@export var damage_multiplier := 100
@export var damage_duration := 5.0 # Set to 0.0 for permanent

@export_group("Feedback")
@export var pickup_sfx: AudioStream

var _picked_up := false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if _picked_up:
		return
	if not (body is CharacterBody3D):
		return

	var chosen := _pick_random_effect()
	var applied := false

	match chosen:
		EffectType.SPEED_BOOST:
			if body.has_method("apply_speed_boost"):
				body.apply_speed_boost(speed_multiplier, speed_duration)
				applied = true
		EffectType.DAMAGE_BOOST:
			if body.has_method("apply_damage_boost"):
				body.apply_damage_boost(damage_multiplier, damage_duration)
				applied = true

	if not applied:
		return

	_picked_up = true

	if pickup_sfx != null:
		var player_audio := AudioStreamPlayer3D.new()
		player_audio.stream = pickup_sfx
		get_tree().current_scene.add_child(player_audio)
		player_audio.global_position = global_position
		player_audio.play()
		player_audio.finished.connect(player_audio.queue_free)

	queue_free()

func _pick_random_effect() -> EffectType:
	if enabled_effects.is_empty():
		return EffectType.SPEED_BOOST
	var idx := randi() % enabled_effects.size()
	return enabled_effects[idx]
