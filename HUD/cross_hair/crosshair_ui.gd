extends CanvasLayer

@onready var root_control: Control = $Root

func _ready() -> void:
	_set_crosshair_visible(true)

	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("player_died"):
		if not player.player_died.is_connected(_on_player_died):
			player.player_died.connect(_on_player_died)

func _process(_delta: float) -> void:
	if root_control == null or not root_control.visible:
		return
	# Keep reticle visible while aiming with captured mouse; hide if cursor is unlocked
	var aiming := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if root_control.modulate.a != (1.0 if aiming else 0.0):
		root_control.modulate.a = 1.0 if aiming else 0.0

func _on_player_died() -> void:
	_set_crosshair_visible(false)

func _set_crosshair_visible(enabled: bool) -> void:
	visible = enabled
	if root_control != null:
		root_control.visible = enabled
