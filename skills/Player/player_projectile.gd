class_name PlayerProjectile
extends ProjectileBase

func _ready() -> void:
	add_to_group(&"player_projectile")
	ignored_group = &"player"
	target_group = &"enemy"
	super._ready()
