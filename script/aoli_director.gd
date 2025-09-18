extends Node2D
#这个脚本主要负责：内庭中艾莉和修女的演出全流程

# —— 资源与锚点 ——（Inspector 里设置）
@export var oli_scene: PackedScene                       # res://sence/people sence/aoli.tscn
@export var nun_scene: PackedScene                       # res://sence/people sence/nun.tscn
@export var cam_marker_path: NodePath = ^"Markers/cam_oli"
@export var route_oli_path: NodePath = ^"Route/aoli"
@export var route_nun_path: NodePath = ^"Route/nun"

func _ready() -> void:
	add_to_group("CameoOliDirector")

func start() -> void:
	await _run()

func _run() -> void:
	# 1) 镜头移动到奥莉/修女
	var cam_marker := get_node_or_null(cam_marker_path) as Node2D
	if cam_marker == null:
		push_error("cam_oli 未找到")
		return
	if not Cutscene.is_active():
		await Cutscene.begin("courtyard_montage", cam_marker)
	else:
		await Cutscene.move_focus(cam_marker, 0.8)

	# 2) 确保两人已在场
	var oli := _ensure_once_in_group("actor_oli", oli_scene, "Oli")
	var nun := _ensure_once_in_group("actor_nun", nun_scene, "Nun")

	# 3) 吸附到路线首点 & 启动路点行走（复用你给布鲁斯/伊莉丝的 walker）
	var route_oli := get_node_or_null(route_oli_path)
	var route_nun := get_node_or_null(route_nun_path)
	_snap_to_first_point(oli, route_oli)
	_snap_to_first_point(nun, route_nun)

	if oli and oli.has_method("start_route_from_root"):
		oli.start_route_from_root(route_oli)
		if not oli.is_connected("route_finished", Callable(self, "_on_oli_finished")):
			oli.connect("route_finished", Callable(self, "_on_oli_finished"))
	if nun and nun.has_method("start_route_from_root"):
		nun.start_route_from_root(route_nun)
		if not nun.is_connected("route_finished", Callable(self, "_on_nun_finished")):
			nun.connect("route_finished", Callable(self, "_on_nun_finished"))

	# 等两人都走完（若没有信号，则用超时/轮询兜底）
	while not (_oli_done and _nun_done):
		await get_tree().process_frame
		
	#发送演出完成信号，下一步“卡里奥命令取酒”
	await Cutscene.end("three_dialogic")

	# 4) 报告完成 + 结束整段过场（回玩家、归还控制）
	StoryManager.complete("courtyard_cameo_oli")
	await Cutscene.end("courtyard_montage", true, 1.0)

# ===== 事件缓存 =====
var _oli_done := false
var _nun_done := false
func _on_oli_finished() -> void: _oli_done = true
func _on_nun_finished() -> void: _nun_done = true

# ===== 工具 =====
# 【新增】拿到 ActorsLayer（找不到就用当前场景兜底）
func _actors_layer() -> Node:
	var layer := Global.get_actors_layer()
	return layer if layer != null else get_tree().current_scene
	
# 【修改】实例化时统一挂到 ActorsLayer；已存在则可选地搬运到该层
func _ensure_once_in_group(group_name: String, scene: PackedScene, node_name: String) -> Node2D:
	# 先找在场的
	var arr := get_tree().get_nodes_in_group(group_name)
	if arr.size() > 0:
		var n := arr[0] as Node2D
		# 可选：如果不在 ActorsLayer 里，把它搬过去，保证由 DepthSorter 统一排 z
		var _layer := _actors_layer()
		if n.get_parent() != _layer:
			n.get_parent().remove_child(n)
			_layer.add_child(n)
		return n

	# 没有就实例化并加入组 + ActorsLayer
	if scene == null:
		push_error("未指定 PackedScene：" + group_name)
		return null
	var inst := scene.instantiate() as Node2D
	inst.name = node_name
	inst.add_to_group(group_name)

	var layer := _actors_layer()
	layer.add_child(inst)                    # ⬅ 关键：统一挂到 ActorsLayer
	return inst

func _snap_to_first_point(actor: Node2D, route_root: Node) -> void:
	if actor == null or route_root == null or route_root.get_child_count() == 0: return
	var first := route_root.get_child(0)
	if first is Node2D:
		actor.global_position = (first as Node2D).global_position
