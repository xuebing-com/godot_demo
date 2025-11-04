extends Node2D
# —— 这一个导演包住整段“多人汇合” —— #
# S0：聚合四堆点亮 → StoryManager 触发段
# S1：2s 后显示引导（箭头+目标锚点）
# S2：玩家到锚点 → 禁移动 → 三人按路线入场；卡里奥在“路点2”触发对白；三人到终点 idle；
#     等对白结束后 complete("courtyard_meetup")（按你的需求：不还权玩家，后面还有演出）

# ====== 导出配置（原有） ======
@export var marker_path: NodePath                 # 目标位置（Marker2D/Node2D）
@export var delay_after_all_lit: float = 2.0      # 四堆点满后的延时
@export var use_groups: bool = true               # true: 用组名区分；false: 用 is_player_campfire 布尔
@export var group_all_campfires: StringName = &"AllCampfire"   # 大组（统一监听）
@export var legacy_group_campfires: StringName = &"Campfire"   # 兼容旧组
@export var group_player_campfire: StringName = &"PlayerCampfire"
@export var group_ilisi_campfire:  StringName = &"IlisiCampfire"

# ====== 新增导出配置（S2 所需） ======
# 演员解析：寻找对应场景PackedScene 优先；留空则按“本段专用组/旧组/Global”兜底
@export var kaliao_scene: PackedScene
@export var bruce_scene:  PackedScene
@export var albert_scene: PackedScene

# 路线根（本段用）：节点名按你的约定
@export var route_kaliao_root_path:  NodePath     # 指向 RouteMeet_kaliao
@export var route_bruce_root_path:   NodePath     # 指向 RouteMeet_bulusi
@export var route_albert2_root_path: NodePath     # 指向 RouteMeet_aibote2（第二段）

@export var kaliao_walk_state: int = -1

# 对话参数
@export var kaliao_talk_trigger_index: int = 2
@export var dialog_timeline_path: String = "res://dialogic/timeline/courtyard_meet.dtl"

# 到站后是否面向玩家（可选）
@export var face_player_on_finish: bool = false

# 本段专用组名（自动打标签，便于调试与兜底解析）
@export var seg_group_kaliao: StringName = &"courtyardmeet_kaliao"
@export var seg_group_bruce:  StringName = &"courtyardmeet_bulusi"
@export var seg_group_albert: StringName = &"courtyardmeet_aibote"

@export var actors_layer_group: StringName = &"ActorsLayer"  # 场景内承载所有演员的层，带这个组

# ====== 内部状态（原有） ======
var _player_lit_ids := {}         # 玩家侧已点亮集合（去重）
var _ilisi_lit: bool = false
var _all_lit_emitted: bool = false
var _marker: Node2D = null

# ====== 新增内部状态（S2） ======
var _started := false
var _kaliao: Node = null
var _bruce:  Node = null
var _albert: Node = null

var _route_kaliao_root:  Node2D = null
var _route_bruce_root:   Node2D = null
var _route_albert2_root: Node2D = null

var _done_kaliao := false
var _done_bruce  := false
var _done_albert := false

var _dialog_started := false
var _dialog_done    := false

# ========== 生命周期 ==========
func _ready() -> void:
	add_to_group("CourtyardMeetupDirector")
	_marker = get_node_or_null(marker_path) as Node2D
	if _marker == null:
		push_error("[MeetupDirector] 未设置 marker_path")
	print("【CourtyardMeetupDirector】", get_tree().get_nodes_in_group("CourtyardMeetupDirector"))

	# 1) 扫描大组并连接信号（S0）
	var nodes := get_tree().get_nodes_in_group(group_all_campfires)
	if nodes.is_empty():
		nodes = get_tree().get_nodes_in_group(legacy_group_campfires)
		if not nodes.is_empty():
			push_warning("[MeetupDirector] 使用 legacy 组 '%s' 扫描；建议迁移到 '%s'。" % [String(legacy_group_campfires), String(group_all_campfires)])
	print("【CourtyardMeetupDirector】 find campfires:", nodes.size())

	for n in nodes:
		if n.has_signal("campfire_lit") and not n.is_connected("campfire_lit", Callable(self, "_on_campfire_lit")):
			n.connect("campfire_lit", Callable(self, "_on_campfire_lit"))

	# 2) 启动时快照当前已点状态（防止错过早期触发）
	_snapshot_existing_state(nodes)
	_try_emit_all_lit()

	# 预解析路线根（S2 会用到）
	_route_kaliao_root  = get_node_or_null(route_kaliao_root_path)  as Node2D
	_route_bruce_root   = get_node_or_null(route_bruce_root_path)   as Node2D
	_route_albert2_root = get_node_or_null(route_albert2_root_path) as Node2D

# ========== 快照与统计 ==========
func _snapshot_existing_state(nodes: Array) -> void:
	for cf in nodes:
		var is_player = cf.is_in_group(group_player_campfire)
		var is_ilisi  = cf.is_in_group(group_ilisi_campfire)
		if cf.has_method("is_lit") and cf.is_lit():
			if is_player:
				var id_val = cf.get("campfire_id")
				var id: StringName = StringName(cf.name)
				if id_val != null and String(id_val) != "":
					id = StringName(String(id_val))
				_player_lit_ids[id] = true
			elif is_ilisi:
				_ilisi_lit = true
	print("【CourtyardMeetupDirector】snapshot -> player_lit=", _player_lit_ids.size(), " ilisi=", _ilisi_lit)

# ========== 监听点燃 ==========
func _on_campfire_lit(cf: Node, _glow: Node) -> void:
	var is_player := cf.is_in_group(group_player_campfire)
	var is_ilisi  := cf.is_in_group(group_ilisi_campfire)

	if is_player:
		var id_val = cf.get("campfire_id")
		var id: StringName
		if id_val == null or String(id_val) == "":
			id = StringName(cf.name)
		else:
			id = StringName(String(id_val))
		_player_lit_ids[id] = true
	elif is_ilisi:
		_ilisi_lit = true

	print("【CourtyardMeetupDirector】 lit -> player_count=", _player_lit_ids.size(), " ilisi=", _ilisi_lit, " by=", cf.name)
	_try_emit_all_lit()

# ========== 四堆聚合检测 ==========
func _try_emit_all_lit() -> void:
	if _all_lit_emitted:
		return
	if _player_lit_ids.size() >= 3 and _ilisi_lit:
		_all_lit_emitted = true
		print("【CourtyardMeetupDirector】 ✅ 四堆聚合达成，发 campfires_all_lit")
		var sm := _get_story_manager()
		if sm and sm.has_signal("campfires_all_lit"):
			sm.emit_signal("campfires_all_lit")

# ========== 段启动入口（S1） ==========
func start() -> void:
	if _started: return
	_started = true
	print("【CourtyardMeetupDirector】 start() called, will show nav in %.1f s" % delay_after_all_lit)
	await get_tree().create_timer(delay_after_all_lit).timeout

	# 显示箭头 + 终点信标
	if _marker == null:
		push_error("[CourtyardMeetupDirector] 无 marker，无法显示引导")
		return

	print("【CourtyardMeetupDirector】 NavGuideService.show_at ->", _marker.global_position)
	NavGuideService.show_at(_marker.global_position)
	NavGuideService.reached.connect(_on_marker_reached, CONNECT_ONE_SHOT)

# ========== 到达触发 S2 ==========
func _on_marker_reached(_target: Node) -> void:
	print("【CourtyardMeetupDirector】 玩家已到达锚点，准备进入 S2（汇合入场）")
	
	# ✅ 让出物理帧，下一帧再做 reparent/实例化/连信号（避免 flushing queries 错误）
	await get_tree().process_frame

	# S2.1 禁用玩家移动
	var p := _get_player()
	if p and p.has_method("set_movement_enabled"):
		p.set_movement_enabled(false, true)

	# S2.2 解析或实例化三位演员
	_kaliao = _ensure_once_in_group("courtyardmeet_kaliao", kaliao_scene, "Kaliao")
	_bruce  = _ensure_once_in_group("courtyardmeet_bulusi", bruce_scene,  "Bruce")
	_albert = _ensure_once_in_group("courtyardmeet_aibote", albert_scene, "Albert")

	# 解析路线根
	_route_kaliao_root  = get_node_or_null(route_kaliao_root_path)  as Node2D
	_route_bruce_root   = get_node_or_null(route_bruce_root_path)   as Node2D
	_route_albert2_root = get_node_or_null(route_albert2_root_path) as Node2D

	if not _kaliao or not _bruce or not _albert:
		push_error("[CourtyardMeetupDirector] 有演员未找到或未能实例化")
		return

	# S2.3 连接信号
	_connect_actor_signals()

	# S2.4 启动路线
	_start_kaliao_route(_route_kaliao_root)
	_start_actor_route(_bruce,  _route_bruce_root)
	_start_actor_route(_albert, _route_albert2_root)

# ========== 信号连接与回调 ==========
func _connect_actor_signals() -> void:
	if _kaliao:
		if _kaliao.has_signal("route_reached") and not _kaliao.is_connected("route_reached", Callable(self, "_on_kaliao_reached")):
			_kaliao.connect("route_reached", Callable(self, "_on_kaliao_reached"))
		print("【CourtyardMeetupDirector】信号 'route_reached' 已成功连接到 _on_kaliao_reached")
		if _kaliao.has_signal("route_finished") and not _kaliao.is_connected("route_finished", Callable(self, "_on_kaliao_finished")):
			_kaliao.connect("route_finished", Callable(self, "_on_kaliao_finished"))

	if _bruce:
		if _bruce.has_signal("route_finished") and not _bruce.is_connected("route_finished", Callable(self, "_on_bruce_finished")):
			_bruce.connect("route_finished", Callable(self, "_on_bruce_finished"))

	if _albert:
		if _albert.has_signal("route_finished") and not _albert.is_connected("route_finished", Callable(self, "_on_albert_finished")):
			_albert.connect("route_finished", Callable(self, "_on_albert_finished"))

	if not Dialogic.timeline_ended.is_connected(_on_dialog_ended):
		Dialogic.timeline_ended.connect(_on_dialog_ended)

# 在 _on_kaliao_reached() 中切换状态
func _on_kaliao_reached(idx: int) -> void:
	print("【CourtyardMeetupDirector】到达路点：", idx)  # 调试输出
	if idx == kaliao_talk_trigger_index and not _dialog_started:
		_dialog_started = true
		# 切换状态到 TRIGGER_DIALOG
		if _kaliao.has_method("set_state") and _has_kaliao_state("TRIGGER_DIALOG"):
			print("【CourtyardMeetupDirector】切换状态到 TRIGGER_DIALOG")  # 调试输出
			_kaliao.set_state(NPCState.KaliaoState.WALK_AND_TALK)  # 使用全局的 set_state
		_start_dialog()

# 启对白（单次 + 气泡）
# 在演出脚本中，确保卡里奥的状态是正确的
func _start_dialog() -> void:
	# 设置对话时间线
	var timeline_path := "res://dialogic/timeline/courtyard_meet.dtl"

	if _kaliao.has_method("set_dialog_timeline"):
		_kaliao.set_dialog_timeline(timeline_path)
	elif "dialog_timeline" in _kaliao:
		_kaliao.dialog_timeline = timeline_path

	# 启动 Dialogic
	var tl_res := load(timeline_path)
	if tl_res == null:
		push_error("❌ 时间线资源丢失: " + timeline_path)
		return

	var layout := Dialogic.start(tl_res)
	if layout == null:
		push_error("❌ Dialogic.start() 返回 null")
		return

	# 自动绑定所有带有 DialogAnchor.gd 的角色
	BalloonBinder.bind_all(layout)

	# 等待对话结束
	await Dialogic.timeline_ended

	# 对话结束后，切换回 IDLE 状态
	if _kaliao.has_method("set_state"):
		_kaliao.set_state(NPCState.KaliaoState.IDLE)  # 或者切换回你期望的状态

	_dialog_done = true
	_maybe_complete()

func _on_kaliao_finished() -> void:
	_done_kaliao = true
	_play_idle(_kaliao)
	_maybe_complete()

func _on_bruce_finished() -> void:
	_done_bruce = true
	_play_idle(_bruce)
	_maybe_complete()

func _on_albert_finished() -> void:
	_done_albert = true
	_play_idle(_albert)
	_maybe_complete()

func _on_dialog_ended(_maybe_name: Variant = null) -> void:
	_dialog_done = true
	_maybe_complete()

# ========== 完成判定 & 收尾 ==========
func _maybe_complete() -> void:
	# 可选：三人到站后面向玩家
	if face_player_on_finish:
		var p := _get_player()
		if p:
			if _kaliao and _kaliao.has_method("face_to"): _kaliao.face_to(p.global_position, true)
			if _bruce  and _bruce.has_method("face_to"):  _bruce.face_to(p.global_position, true)
			if _albert and _albert.has_method("face_to"): _albert.face_to(p.global_position, true)

	# 三人全部到位 + 对话结束 → 完成本段（不还权给玩家）
	if _done_kaliao and _done_bruce and _done_albert and _dialog_done:
		print("【CourtyardMeetupDirector】 All arrived + dialog done → complete('courtyard_meetup')")
		var sm := _get_story_manager()
		if sm and sm.has_method("complete"):
			sm.complete("courtyard_meetup")
		elif sm and sm.has_signal("segment_done"):
			sm.emit_signal("segment_done", "courtyard_meetup")

# ========== 工具 ==========
# ========== 工具：定位 ActorsLayer（优先 Global，其次按组，最后兜底当前场景） ==========
func _actors_layer() -> Node:
	# 1) Global 优先（如果你有 Global.get_actors_layer）
	if Engine.has_singleton("Global") and Global.has_method("get_actors_layer"):
		var lyr := Global.get_actors_layer()
		if lyr != null:
			return lyr
	# 2) 按组找（你说本场景已经给 ActorsLayer 节点打过组）
	var arr := get_tree().get_nodes_in_group(actors_layer_group)
	if arr.size() > 0:
		return arr[0]
	# 3) 兜底当前场景
	return get_tree().current_scene

# ========== 工具：实例化或取现有演员；若已在场但父节点不是 ActorsLayer，则 deferred 重挂载 ==========
func _ensure_once_in_group(group_name: String, scene: PackedScene, node_name: String) -> Node2D:
	# 先找在场的
	var arr := get_tree().get_nodes_in_group(group_name)
	if arr.size() > 0:
		var n := arr[0] as Node2D
		var layer := _actors_layer()
		if n.get_parent() != layer:
			# ✅ 用 deferred 重挂载，避免物理帧改树导致的 flushing queries 报错
			var oldp := n.get_parent()
			if oldp:
				oldp.call_deferred("remove_child", n)
			layer.call_deferred("add_child", n)
		return n

	# 没有就实例化并加入组 + ActorsLayer
	if scene == null:
		push_error("未指定 PackedScene：" + group_name)
		return null
	var inst := scene.instantiate() as Node2D
	inst.name = node_name
	inst.add_to_group(group_name)
	_actors_layer().add_child(inst)  # 实例化一般不在物理回调里，直接加即可
	return inst

# ========== 启动路线（通用） ==========
func _start_actor_route(actor: Node, route_root: Node2D) -> void:
	if actor == null or route_root == null:
		push_warning("[CourtyardMeetupDirector] route start skipped (actor/route null)")
		return
	if actor.has_method("start_route_from_root"):
		actor.start_route_from_root(route_root)
	if actor.has_method("start_full_route"):
		actor.start_full_route()
		
# 启动路线（卡里奥专用 Shim）
func _start_kaliao_route(route_root: Node2D) -> void:
	print("【CourtyardMeetupDirector】路径节点:", route_root)
	if _kaliao == null or route_root == null:
		print("【CourtyardMeetupDirector】路径节点为空，无法启动路径")
		return
	# 用他自己的入口：_start_route(NodePath)
	if _kaliao.has_method("_start_route"):
		var ok = _kaliao._start_route(route_root.get_path())
		print("【CourtyardMeetupDirector】_start_route ok:", ok)  # 打印调试信息
		# 可选：需要时切状态机（Inspector 里填 kaliao_walk_state）
		if ok and kaliao_walk_state >= 0 and _kaliao.has_method("set_state"):
			print("【CourtyardMeetupDirector】正在切换状态到 WALK_ROUTE")
			# 切换卡里奥的状态机
			_kaliao.set_state(NPCState.KaliaoState.WALK_ROUTE)  # 正确使用枚举
	else:
		print("【CourtyardMeetupDirector】状态切换失败，状态为：", kaliao_walk_state)
		_start_actor_route(_kaliao, route_root)
		
func _has_kaliao_state(_name: String) -> bool:
	return true

# ========== 其它小工具 ==========
func _play_idle(actor: Node) -> void:
	if actor == null:
		return
	if actor.has_method("force_idle"):
		actor.force_idle()
	elif actor.has_method("update_animation"):
		actor.update_animation(Vector2.ZERO)

func _resolve_actor(path: NodePath, seg_group: StringName, legacy_group: StringName, global_key: String) -> Node:
	# 1) NodePath
	if path != NodePath(""):
		var node := get_node_or_null(path)
		if node:
			return node
	# 2) 本段组
	var arr := get_tree().get_nodes_in_group(seg_group)
	if arr.size() > 0:
		return arr[0]
	# 3) 旧组
	arr = get_tree().get_nodes_in_group(legacy_group)
	if arr.size() > 0:
		return arr[0]
	# 4) Global 兜底
	if "Global" in Engine.get_singleton_list():
		if global_key in Global and Global.get(global_key):
			return Global.get(global_key)
	return null

func _try_add_seg_group(actor: Node, seg_group: StringName) -> void:
	if actor and not actor.is_in_group(seg_group):
		actor.add_to_group(seg_group)

func _get_player() -> Node:
	if "Global" in Engine.get_singleton_list():
		if "player" in Global and Global.player:
			return Global.player
	return get_tree().get_first_node_in_group("player")

func _get_story_manager() -> Node:
	if Engine.has_singleton("StoryManager"):
		return StoryManager
	return get_node_or_null("/root/StoryManager")
