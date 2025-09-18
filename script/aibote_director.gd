extends Node2D
#这个脚本主要负责内庭中艾伯特和士兵的演出全流程

# —— 资源与锚点 ——（在 Inspector 指好）
@export var aibote_scene: PackedScene                    # res://sence/people sence/aibote.tscn
@export var soldier_scene: PackedScene                   # res://sence/people sence/soldier.tscn
@export var cam_marker_path: NodePath = ^"Markers/cam_albert"
@export var aibote_marker_path: NodePath = ^"Markers/aibote_pos"
@export var soldier_marker_path: NodePath = ^"Markers/soldier_pos"

func _ready() -> void:
	add_to_group("CameoAlbertDirector")  # 让 StoryManager 能按组找到

func start() -> void:
	await _run()

func _run() -> void:
	# 1) 启/续 过场 & 移镜到艾伯特
	var cam_marker := get_node_or_null(cam_marker_path) as Node2D
	if cam_marker == null:
		push_error("cam_albert 未找到")
		return
	if not Cutscene.is_active():
		await Cutscene.begin("courtyard_montage", cam_marker)
	else:
		await Cutscene.move_focus(cam_marker, 0.8)

	# 2) 实例化艾伯特/士兵到各自 Marker（只站位，不移动）
	var aibote := _ensure_once_in_group("actor_aibote", aibote_scene, aibote_marker_path, "Aibote")
	var soldier := _ensure_once_in_group("actor_soldier", soldier_scene, soldier_marker_path, "Soldier")
	_snap_to_marker(aibote, aibote_marker_path)
	_snap_to_marker(soldier, soldier_marker_path)

	# 可选：面向、播放 Idle（Sprite2D 就略过）
	# （后续你加动作时可在这里触发）

	# 3) 停留 2 秒
	await get_tree().create_timer(2.0).timeout

	# 4) 报告 StoryManager：这一段完成
	StoryManager.complete("courtyard_cameo_albert")

# ===== 工具 =====
func _ensure_once_in_group(group_name: String, scene: PackedScene, marker_path: NodePath, node_name: String) -> Node2D:
	var arr := get_tree().get_nodes_in_group(group_name)
	if arr.size() > 0:
		return arr[0] as Node2D
	if scene == null:
		push_error("未指定 PackedScene：" + group_name)
		return null
	var inst := scene.instantiate() as Node2D
	inst.name = node_name
	inst.add_to_group(group_name)
	get_tree().current_scene.add_child(inst)
	_snap_to_marker(inst, marker_path)
	return inst

func _snap_to_marker(actor: Node2D, marker_path: NodePath) -> void:
	if actor == null: return
	var m := get_node_or_null(marker_path) as Node2D
	if m: actor.global_position = m.global_position
