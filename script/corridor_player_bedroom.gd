extends Node
#这个脚本主要负责
#大学士从玩家房间出来后在走廊的全流程演出

const MESTER_SCENE: PackedScene = preload("res://sence/people sence/mester.tscn")
const ROUTE_NAME := "Mesterroute"             # 你走廊的路线容器名
const MARKER_NAME := "mester_pos"             # 你走廊里大学士实例化点
const TALK2_TIMELINE := "res://dialogic/timeline/mester_talk2.dtl"
const TALK2_TRIGGER_INDEX := 3                # 0-based；你的“第4个路点”

var mester: CharacterBody2D = null
var _started := false

func _ready() -> void:
	# 仅在“去书房”这段演出期间才运行
	if Global.mester_phase != "to_study":
		return

	# 场景还在加载就先等 SceneManager.player_ready；否则直接尝试启动
	if SceneManager.is_loading:
		if not SceneManager.player_ready.is_connected(_on_scene_ready):
			SceneManager.player_ready.connect(_on_scene_ready)
	else:
		_on_scene_ready()

func _on_scene_ready() -> void:
	if _started:
		return
	_started = true
	# 保险：再等一帧，确保本场景子节点都建好
	await get_tree().process_frame

	# 等待走廊上的路点容器与 marker 就绪（有超时保护）
	var marker: Marker2D = await _wait_for_node(MARKER_NAME, 1.5) as Marker2D
	var route: Node2D = await _wait_for_node(ROUTE_NAME, 1.5) as Node2D
	if marker == null or route == null:
		push_error("[Corridor] 等待 %s/%s 超时，放弃大学士引导" % [MARKER_NAME, ROUTE_NAME])
		return

	# 实例化大学士到走廊
	mester = MESTER_SCENE.instantiate()
	# 一定要挂到“真正的当前场景”下（由 SceneManager 维护）
	var parent := SceneManager.current_scene if typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene else get_tree().current_scene
	parent.add_child(mester)
	(mester as Node2D).global_position = marker.global_position

	# 启动整条路线
	var ok: bool = bool((mester as Node).call("start_route_by_container", ROUTE_NAME))
	if ok:
		if not mester.is_connected("reached_waypoint", Callable(self, "_on_reached_wp")):
			mester.connect("reached_waypoint", Callable(self, "_on_reached_wp"))
		if not mester.is_connected("route_finished", Callable(self, "_on_route_finished")):
			mester.connect("route_finished", Callable(self, "_on_route_finished"))
	else:
		# 找不到也别硬撑，直接视为到达门口
		_on_route_finished()

func _on_reached_wp(idx: int) -> void:
	# 到达第4个路点触发对话2（不锁玩家）
	if idx == TALK2_TRIGGER_INDEX:
		print("[Corridor] 到达第 %d 个路点 → 触发对话2" % idx)

		# ✅ 用 Guard 启动并获取 layout
		var layout: Node = DialogicGuard.start_once_and_get_layout(TALK2_TIMELINE)
		if layout == null:
			push_error("[Corridor] ❌ 忙碌中或启动失败：" + str(TALK2_TIMELINE))
			return

		# ✅ 统一绑定所有气泡锚点（大学士、玩家、走廊上的旁白锚点等）
		BalloonBinder.bind_all(layout)
		print("[Corridor] ✅ Guard+Balloon 对话2启动成功")

func _on_route_finished() -> void:
	# 大学士到书房门口
	Global.mester_arrived = true
	if is_instance_valid(mester):
		(mester as Node).queue_free()
	mester = null

# —— 工具：在 SceneManager.current_scene 内递归查找子节点，最多等待 timeout_s 秒 —— #
func _wait_for_node(name_or_path: String, timeout_s: float) -> Node:
	var elapsed := 0.0
	var step := 0.05
	while elapsed < timeout_s:
		var root: Node = SceneManager.current_scene if (typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene) else get_tree().current_scene
		if root:
			var n := root.find_child(name_or_path, true, false)
			if n != null:
				return n
		await get_tree().create_timer(step).timeout
		elapsed += step
	return null
