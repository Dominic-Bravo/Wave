class_name EnemyProjectile
extends ProjectileBase

func _ready() -> void:
	add_to_group(&"enemy_projectile")
	ignored_group = &"enemy"
	target_group = &"player"
	super._ready()
