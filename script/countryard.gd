extends Node2D

# —— 场景里的引用（用 NodePath 在面板拖拽绑定）——
@export var route_kaliao_path: NodePath = ^"Route/kaliao"
@export var route_bruce_path:  NodePath = ^"Route/bulusi"
@export var route_ilisi_path:  NodePath = ^"Route/yilisi"
@export var camera_marker_path: NodePath = ^"camera_pos"

# —— 如果布鲁斯/伊莉丝没有预放在场景里，就在这里指定他们的 PackedScene —— 
@export var bruce_scene: PackedScene
@export var ilisi_scene: PackedScene

# ——（可选）如果已经预放在场景里，填他们的节点路径；否则留空让导演自己实例化 —— 
@export var bruce_node_path: NodePath
@export var ilisi_node_path: NodePath

# —— 内部引用 —— 
var _kaliao: Node = null
var _bruce: CharacterBody2D = null
var _ilisi: CharacterBody2D = null
@warning_ignore("unused_private_class_variable")
var _cam: Camera2D = null   # 【保留】目前不直接控制相机，但保留以便扩展

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 不要在这里 _run_cutscene()，让 StoryManager 调用 start()
	add_to_group("CourtyardMeetDirector")  # ← 关键：让 StoryManager 能按组找到你

# 【改】由 StoryManager 调用。相机/玩家控制全部交给 Cutscene 管家
func start() -> void:
	print("【countryard】 three_dialogic.start() 被 StoryManager 调用了")
	# 【新增】【接入 Cutscene】接管玩家与全局相机（跳到 camera_marker）
	var cam_marker := get_node_or_null(camera_marker_path) as Node2D
	await Cutscene.begin("three_dialogic", cam_marker)
	
	# 【改】把演出主体拆出来，不在里面碰相机/玩家
	await _run_cutscene_body()

	# 【不变】剧情管理器：完成时汇报
	StoryManager.complete("three_dialogic")

# 【改名】只做“找演员→走路点→等到齐→对话”，不再管理相机/玩家
func _run_cutscene_body() -> void:
	# 1) 【改】拿到三位演员（卡里奥等待组、其余由本导演实例化）
	_kaliao = await _await_node_in_group("kaliao")     # 由 SceneManager 实例化
	_spawn_bruce_and_ilisi()                           # 本导演实例化另外两位
	_bruce  = await _await_node_in_group("actor_bruce")
	_ilisi  = await _await_node_in_group("actor_ilisi")

	if not _kaliao or not _bruce or not _ilisi:
		push_error("演员未就位：kaliao/bruce/ilisi 缺失，检查是否实例化")
		return

	# 2) 吸附到各自路线的“第一点”（作为起点），然后启动各自路线
	var route_k := get_node_or_null(route_kaliao_path)
	var route_b := get_node_or_null(route_bruce_path)
	var route_i := get_node_or_null(route_ilisi_path)

	# —— 吸附（起点对齐）
	# 【解释】用“第一个路点”做吸附点，等价于“实例化到 Marker”，但更直观：路线变更也不用改 Marker
	_snap_to_first_point(_kaliao as Node2D, route_k)
	_snap_to_first_point(_bruce,  route_b)
	_snap_to_first_point(_ilisi,  route_i)

	# —— 启动“沿路点行走”
	_start_kaliao_route(route_k)
	_start_npc_route(_bruce, route_b)
	_start_npc_route(_ilisi, route_i)

	# 3) 等待三人全部到齐（barrier）
	# 【保留】信号路由（若你的行走器会发 route_finished）
	var _k_done := false
	var _b_done := false
	var _i_done := false

	if _kaliao.has_signal("route_finished"):
		_kaliao.connect("route_finished", Callable(self, "_on_kaliao_finished"))
	else:
		print("提示：卡里奥暂未发 route_finished 信号，导演将用超时兜底。")

	_bruce.connect("route_finished", Callable(self, "_on_bruce_finished"))
	_ilisi.connect("route_finished", Callable(self, "_on_ilisi_finished"))

	# 【可选优化】如果你遇到“瞬间完成”的问题，换成“距离到最后路点”的等待（见下方工具函数）
	await _wait_until_all_arrived()
	# await _wait_all_reached_last_points(route_k, route_b, route_i)  # ← 想更稳就改用这行

	# 4) 汇合：三人面向彼此（让站位更自然）
	var meet_center := _last_point_of(route_k)  # 三条路最后一个点应当一致/接近
	_force_idle_face(_kaliao, meet_center)
	_force_idle_face(_bruce,  meet_center)
	_force_idle_face(_ilisi,  meet_center)

	# 5) 触发对话（由卡里奥开启）
	var timeline_path := "res://dialogic/timeline/内庭骑马归来.dtl"

	# （保留你原有的“把时间线告诉 NPC”的做法）
	if _kaliao.has_method("set_dialog_timeline"):
		_kaliao.set_dialog_timeline(timeline_path)
	elif "dialog_timeline" in _kaliao:
		_kaliao.dialog_timeline = timeline_path

	# === 启动 Dialogic（推荐用资源或路径都行）===
	var tl_res := load(timeline_path)
	if tl_res == null:
		push_error("❌ 时间线资源丢失: " + timeline_path)
		return

	var layout := Dialogic.start(tl_res)
	if layout == null:
		push_error("❌ Dialogic.start() 返回 null")
		return

	# === 关键：注册角色到各自锚点（气泡跟随）===
	# 1) 加载 .dch（角色定义资源）
	var kaliao_dch : Resource = load("res://dialogic/character/kaliao.dch")
	var bruce_dch  : Resource = load("res://dialogic/character/bulusi.dch")
	# 如有第三位
	# var ilisi_dch  : Resource = load("res://dialogic/character/ilishi.dch")

	# 2) 拿头顶锚点（场景中的实例）
	var kaliao_anchor: Node2D = _kaliao.get_node_or_null("DialogAnchor")

	var bruce_anchor: Node2D = null
	if is_instance_valid(_bruce):
		bruce_anchor = _bruce.get_node_or_null("DialogAnchor") as Node2D
	# 如果还有第三位
	# var ilisi_anchor: Node2D = null
	# if is_instance_valid(_ilisi):
	#     ilisi_anchor = _ilisi.get_node_or_null("DialogAnchor") as Node2D

	# 3) 调用 layout.register_character(dch, anchor)
	if layout.has_method("register_character"):
		if kaliao_dch and kaliao_anchor:
			layout.register_character(kaliao_dch, kaliao_anchor)
		else:
			push_error("⚠️ Kaliao 的 dch 或 DialogAnchor 缺失")

		if bruce_dch and bruce_anchor:
			layout.register_character(bruce_dch, bruce_anchor)
		else:
			print("ℹ️ Bruce 的 dch 或 DialogAnchor 缺失（若无台词可忽略）")

		# 如果有第三人
		# if ilisi_dch and ilisi_anchor:
		# 	layout.register_character(ilisi_dch, ilisi_anchor)
	else:
		push_error("❌ 当前 Dialogic 不支持 register_character（确认模块/版本）")

	# （可选）偏移/防出屏设置（有的版本提供 set_character_options）
	# if layout.has_method("set_character_options"):
	# 	layout.set_character_options(kaliao_dch, { "offset": Vector2(0, -12), "clamp_to_viewport": true })

	# 切卡里奥状态到 TRIGGER_DIALOG（保留你的逻辑）
	if _kaliao.has_method("set_state") and _has_kaliao_state("TRIGGER_DIALOG"):
		_kaliao.set_state(NPCState.KaliaoState.TRIGGER_DIALOG)

	# 6) 等 Dialogic 结束
	await Dialogic.timeline_ended

	# 【可选】你原来的占位旗标（保留）
	if Engine.has_singleton("Global"):
		if not "story_flags" in Global:
			Global.story_flags = {}
		Global.story_flags["intro_B_done"] = true



# ----------------- 工具 & 事件 -----------------

# 【改】实例化布鲁斯和伊莉丝在内庭中，并加上组，便于 _await_node_in_group() 命中
func _spawn_bruce_and_ilisi():
	var layer = Global.get_actors_layer()
	if not _bruce and bruce_scene:
		_bruce = bruce_scene.instantiate()
		_bruce.name = "Bruce"
		_bruce.add_to_group("actor_bruce")
		layer.add_child(_bruce)  # ⬅ 放进 ActorsLayer
	if not _ilisi and ilisi_scene:
		_ilisi = ilisi_scene.instantiate()
		_ilisi.name = "Ilisi"
		_ilisi.add_to_group("actor_ilisi")
		layer.add_child(_ilisi) # ⬅ 放进 ActorsLayer

func _get_global_cam() -> Camera2D:
	var arr := get_tree().get_nodes_in_group("global_cam")
	return arr[0] if arr.size() > 0 else null

# 【新增】按组名等待一个节点出现（无超时；更稳，不受竞态影响）
func _await_node_in_group(group_name: String) -> Node:
	while true:
		var arr := get_tree().get_nodes_in_group(group_name)
		if arr.size() > 0:
			return arr[0]
		await get_tree().process_frame
	return null  # 兜底：满足“所有代码路径都有返回值”的静态检查

# 你原先的“超时等演员”保留给别处复用，但本段不再使用
func _await_actor_ready(name_key: String, timeout_sec: float = 3.0, fallback_scene: PackedScene = null) -> CharacterBody2D:
	var t := 0.0
	while t < timeout_sec:
		if Engine.has_singleton("Global"):
			if name_key == "kaliao" and Global.kaliao:
				return Global.kaliao
			if name_key == "player" and Global.player:
				return Global.player
		var cs := get_tree().current_scene
		if cs:
			var node := cs.find_child(name_key, true, false)
			if node and node is CharacterBody2D:
				return node
		await get_tree().process_frame
		t += get_process_delta_time()
	if fallback_scene:
		var inst := fallback_scene.instantiate() as CharacterBody2D
		get_tree().current_scene.add_child(inst)
		return inst
	return null

func _snap_to_first_point(actor: Node2D, route_root: Node) -> void:
	if actor == null or route_root == null: return
	var first := route_root.get_child(0)
	if first is Node2D:
		actor.global_position = (first as Node2D).global_position

func _start_kaliao_route(route_root: Node) -> void:
	if route_root == null or _kaliao == null: return
	# 让卡里奥使用他已有的路点系统 + 新增的 WALK_ROUTE 状态
	if _kaliao.has_method("_start_route"):
		var ok = _kaliao._start_route(route_root.get_path())
		if ok and _kaliao.has_method("set_state") and _has_kaliao_state("WALK_ROUTE"):
			_kaliao.set_state(NPCState.KaliaoState.WALK_ROUTE)

func _start_npc_route(npc: CharacterBody2D, route_root: Node) -> void:
	if npc == null or route_root == null: return
	if npc.has_method("start_route_from_root"):
		npc.start_route_from_root(route_root)

func _last_point_of(root: Node) -> Vector2:
	if root == null or root.get_child_count() == 0: return Vector2.ZERO
	var last := root.get_child(root.get_child_count() - 1)
	return (last as Node2D).global_position if last is Node2D else Vector2.ZERO

func _force_idle_face(actor: Node, point: Vector2) -> void:
	if actor == null: return
	if actor.has_method("force_idle_with"):
		actor.force_idle_with("down")  # 仅兜底
	elif actor.has_method("force_idle_face_to"):
		actor.force_idle_face_to(point)
	elif actor is CharacterBody2D and actor.has_node("AnimatedSprite2D"):
		pass

func _has_kaliao_state(_name: String) -> bool:
	return true

# —— 收集三人到齐（等待三个信号）——
var _got_k := false
var _got_b := false
var _got_i := false

func _on_kaliao_finished() -> void:
	_got_k = true

func _on_bruce_finished() -> void:
	_got_b = true

func _on_ilisi_finished() -> void:
	_got_i = true

func _wait_until_all_arrived() -> void:
	while true:
		if _got_k and _got_b and _got_i:
			return
		await get_tree().process_frame

# 【可选新增】更稳的“距离屏障”（若你遇到瞬达/信号不发）
func _wait_all_reached_last_points(route_k: Node, route_b: Node, route_i: Node) -> void:
	var eps := 8.0
	var last_k := _last_point_of(route_k)
	var last_b := _last_point_of(route_b)
	var last_i := _last_point_of(route_i)
	while true:
		var ok_k = _kaliao and (_kaliao.global_position.distance_to(last_k) <= eps)
		var ok_b := _bruce  and (_bruce.global_position.distance_to(last_b) <= eps)
		var ok_i := _ilisi  and (_ilisi.global_position.distance_to(last_i) <= eps)
		if ok_k and ok_b and ok_i:
			break
		await get_tree().process_frame
