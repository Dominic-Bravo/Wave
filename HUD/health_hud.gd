extends CanvasLayer

@onready var health_bar: ProgressBar = $Root/PanelContainer/HealthBar # Adjust path to match your hierarchy
@onready var health_label: Label = $Root/PanelContainer/HealthLabel # Adjust path to match your hierarchy

func _ready() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("health_changed"):
		player.health_changed.connect(_on_health_changed)
		if "health" in player and "max_health" in player:
			_on_health_changed(player.health, player.max_health)

func _on_health_changed(current_health: int, max_health: int) -> void:
	if health_bar != null:
		health_bar.max_value = max_health
		health_bar.value = current_health
	if health_label != null:
		health_label.text = "%d / %d" % [current_health, max_health]
