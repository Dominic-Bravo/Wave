extends Node3D

@onready var mesh: MeshInstance3D = $MeshInstance3D
var _flash_mat: ShaderMaterial
var _flash_tween: Tween
var _target_meshes: Array[MeshInstance3D] = []

func _ready() -> void:
	mesh.visible = false
	if mesh.material_override is ShaderMaterial:
		_flash_mat = mesh.material_override.duplicate()

func setup(target_root: Node3D) -> void:
	_target_meshes.clear()
	_collect_meshes(target_root)
	for mesh_inst in _target_meshes:
		mesh_inst.material_overlay = _flash_mat

func _collect_meshes(node: Node) -> void:
	if node == mesh:
		return
	if node is MeshInstance3D:
		_target_meshes.append(node)
	for child in node.get_children():
		_collect_meshes(child)

func trigger_hit(duration: float = 0.12) -> void:
	if _flash_mat == null:
		return

	if _flash_tween and _flash_tween.is_running():
		_flash_tween.kill()

	_flash_mat.set_shader_parameter("flash_amount", 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_method(
		func(val: float) -> void:
			_flash_mat.set_shader_parameter("flash_amount", val),
		1.0, 0.0, duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
