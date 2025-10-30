# CourtyardCampfireDirector 的职责：
# 1) 等待“三人对话结束”信号 -> 2s 后实例化伊莉丝，并让她沿着预路线(1->2)后台就位；
# 2) 监听组 "Campfire" 下三颗玩家篝火的 campfire_lit(campfire, glow)：
#    - 统计已点燃数量，达到 2 时：禁用玩家移动并朝向伊莉丝；让伊莉丝沿主路线(3->6)出场；
# 3) 监听伊莉丝 route_reached(index)：
#    - index == 4：启动 Dialogic 时间线 "yilisi_campfire"（不中断行走），并可通过 signal_event.emit(...) 把字典广播给桥；
#    - index == 6：点燃伊莉丝专用 Bonfire（ignite），恢复玩家移动，允许去点最后一堆；
# 4) 监听 route_finished()（可选，目前不用），供后续演出收尾/站姿处理。
extends Node2D

# ====== 导出引用 ======
@export var yilisi_scene: PackedScene
@export var pre_route_root_path: NodePath     # 预路线：yilisi_campfire1 (路点1→2)
@export var main_route_root_path: NodePath    # 主路线：yilisi_campfire2 (路点3→6)
@export var bonfire_path: NodePath            # 伊莉丝专用篝火 Bonfire 节点

@export var dialogue_timeline_path: String = "res://dialogic/timeline/yilisi_campfire.dtl"
@export var dialogue_index: int = 4   # ← 播对白的路点（可在面板调 2/4）
@export var ignite_index: int = 6     # ← 点火的路点（可在面板调 4/6）

var _dialogue_started := false        # 防重复触发对白

var _face_lock_active := false  # 玩家是否在持续面向伊莉丝

var _campfire_segment_completed := false

# ====== 内部状态 ======
var lit_set := {}                              # 已点燃的玩家篝火（任意两堆触发伊莉丝）
var _yilisi: CharacterBody2D = null            # 实例化后的伊莉丝
var _pre_root: Node2D = null
var _main_root: Node2D = null
var _bonfire: Node = null
var _approach_started := false                 # 防二次触发

func _ready() -> void:
	# 1) 收路线与篝火引用
	_pre_root = get_node_or_null(pre_route_root_path) as Node2D
	_main_root = get_node_or_null(main_route_root_path) as Node2D
	_bonfire = get_node_or_null(bonfire_path)

	# 2) 监听玩家三堆篝火（组：Campfire）
	for n in get_tree().get_nodes_in_group("Campfire"):
		if n.has_signal("campfire_lit"):
			n.campfire_lit.connect(_on_player_campfire_lit)
			
		# === 关键：稳妥连接三人对话完成信号 ===
	_connect_segment_done()

	# 3) 三人对话结束 → 2s 后，伊莉丝走“预路线”(1→2)并停在2等待
	var sm := get_tree().get_root().get_node_or_null("StoryManager")
	if sm and sm.has_signal("three_dialogic_done"):
		sm.connect("three_dialogic_done", Callable(self, "_on_three_dialogic_done"))
	else:
		print("Warn: StoryManager.three_dialogic_done not found; 你也可以手动调用 _on_three_dialogic_done() 做测试。")

#每帧判断玩家与伊莉丝的方向，每帧转头
func _process(_dt: float) -> void:
	if _face_lock_active and _yilisi:
		var p = _get_player()
		if p and p.has_method("face_to"):
			p.face_to(_yilisi.global_position, false)  # 非瞬转，保持朝向更新
		
func _connect_segment_done() -> void:
	var sm: Node = null
	if Engine.has_singleton("StoryManager"):
		sm = StoryManager
	else:
		sm = get_node_or_null("/root/StoryManager")

	if sm and sm.has_signal("segment_done"):
		if not sm.is_connected("segment_done", Callable(self, "_on_segment_done")):
			sm.connect("segment_done", Callable(self, "_on_segment_done"))
		print("[Director] connected to StoryManager.segment_done")
	else:
		push_warning("[Director] StoryManager or signal 'segment_done' not found. For test, call _on_three_dialogic_done() manually.")

func _on_segment_done(id: String) -> void:
	if id == "three_dialogic":
		_on_three_dialogic_done()   # 复用你已有的进入预路线逻辑

func _on_three_dialogic_done() -> void:
	await get_tree().create_timer(2.0).timeout
	_spawn_yilisi_and_run_pre()

func _spawn_yilisi_and_run_pre() -> void:
	# 先查组
	_yilisi = get_tree().get_first_node_in_group("actor_yilisi")

	if _yilisi == null:
		# ❗ 理论上不会发生，但保持兜底（单段测试时有用）
		if yilisi_scene:
			_yilisi = yilisi_scene.instantiate()
			_yilisi.name = "Ilisi"
			_yilisi.add_to_group("actor_yilisi")
			get_tree().get_current_scene().add_child(_yilisi)
			print("【CourtyardCampfireDirector】⚠️ 没找到伊莉丝组，已临时创建实例")
		else:
			push_error("【CourtyardCampfireDirector】❌ 缺少伊莉丝场景和实例")
			return

	# —— 连接伊莉丝的路点信号（一次性）——
	if _yilisi.has_signal("route_reached") and not _yilisi.route_reached.is_connected(_on_yilisi_reached):
		_yilisi.route_reached.connect(_on_yilisi_reached)
	if _yilisi.has_signal("route_finished") and not _yilisi.route_finished.is_connected(_on_yilisi_finished):
		_yilisi.route_finished.connect(_on_yilisi_finished)

	# —— 跑预路线：1→2，跑完自然停止在2号点等待 —— 
	if _pre_root and _yilisi.has_method("start_route_from_root"):
		_yilisi.start_route_from_root(_pre_root)  # 读入 1,2
		if _yilisi.has_method("start_full_route"):
			_yilisi.start_full_route()

# ====== 玩家篝火点燃：任意两堆触发伊莉丝正式入场 ======
func _on_player_campfire_lit(_cf_node: Node, _glow: Node) -> void:
	var id_val = _cf_node.get("campfire_id")
	var id: String

	if id_val == null or str(id_val) == "":
		id = _cf_node.name
	else:
		id = str(id_val)

	lit_set[id] = true

	if lit_set.size() >= 2 and not _approach_started:
		_approach_started = true
		_start_yilisi_main_route()

func _start_yilisi_main_route() -> void:
	if _yilisi == null:
		_spawn_yilisi_and_run_pre()  # 理论不该发生；保险

	# 1) 禁用玩家移动 + 面向伊莉丝
	# 禁用移动 + 面向伊莉丝 + 开启朝向锁
	var p = _get_player()
	if p:
		if p.has_method("set_movement_enabled"):
			p.set_movement_enabled(false)  # 只禁移，别传第二个参数避免误禁相机
		if p.has_method("face_to"):
			p.face_to(_yilisi.global_position, true)
			
	_face_lock_active = true

	# 2) 切主路线：3→6（路点名字是3,4,5,6；你的脚本会把“节点名当作编号”发出去）
	if _main_root and _yilisi.has_method("start_route_from_root"):
		_yilisi.start_route_from_root(_main_root)
		if _yilisi.has_method("start_full_route"):
			_yilisi.start_full_route()
			
func _start_inline_dialogue() -> void:
	# 1) 用 Guard 启动，拿到 layout
	var layout: Node = null
	if Engine.has_singleton("DialogicGuard") and DialogicGuard.has_method("start_once_and_get_layout"):
		layout = DialogicGuard.start_once_and_get_layout(dialogue_timeline_path)
	else:
		# 兜底：直接用资源启动（但不建议长期用）
		var tl_res := load(dialogue_timeline_path)
		if tl_res:
			layout = Dialogic.start(tl_res)

	if layout == null:
		push_warning("[CFD] Dialogic 启动失败: " + dialogue_timeline_path)
		_dialogue_started = false  # 允许重试
		return

	# 2) 绑定气泡锚点（和你的另一段保持一致）
	if Engine.has_singleton("BalloonBinder"):
		BalloonBinder.bind_all(layout)

	# 3) （可选）对白结束后把开关复位，防止后续需要再次触发
	if not Dialogic.timeline_ended.is_connected(_on_inline_dialogue_ended):
		Dialogic.timeline_ended.connect(_on_inline_dialogue_ended)

# —— 伊莉丝经过路点：4 播对话；6 点篝火 —— 
func _on_yilisi_reached(idx: int) -> void:
	# 统一用导出的索引来判断，别再用 match 4/6 限死
	if idx == dialogue_index:
		if not _dialogue_started:
			_dialogue_started = true
			_start_inline_dialogue()   # 与另一段一致的启动方式
	elif idx == ignite_index:
		# —— 点燃伊莉丝专用篝火 ——
		if _bonfire and _bonfire.has_method("ignite"):
			_bonfire.ignite()

		# —— 放开玩家（这就是你问的“那段代码”的位置）——
		var p = _get_player()
		if p and p.has_method("set_movement_enabled"):
			p.set_movement_enabled(true)

		# —— 关闭“朝向锁”，停止每帧转头 ——
		_face_lock_active = false

		# 允许未点燃的玩家篝火恢复交互（如果你有锁过 Area2D）
		_restore_player_campfires_interact()
		
		# 在你 ignite_index 分支末尾回写 SM 之前：
		if _campfire_segment_completed:
			return
		_campfire_segment_completed = true

		var _sm = null
		if Engine.has_singleton("StoryManager"):
			_sm = StoryManager
		else:
			_sm = get_node_or_null("/root/StoryManager")

		if _sm:
			if _sm.has_method("complete"):
				_sm.complete("courtyard_campfire_scene")
			elif _sm.has_signal("segment_done"):
				_sm.emit_signal("segment_done", "courtyard_campfire_scene")
		
		# —— 回写：篝火段完成（让 SM 的前置通过）——
	var sm = null
	if Engine.has_singleton("StoryManager"):
		sm = StoryManager
	else:
		sm = get_node_or_null("/root/StoryManager")

	if sm:
		if sm.has_method("complete"):
			sm.complete("courtyard_campfire_scene")   # 触发 on_complete：set_flags + emit_signals
		elif sm.has_signal("segment_done"):
			sm.emit_signal("segment_done", "courtyard_campfire_scene")  # 兼容旧实现
		else:
			print("【CourtyardCampfireDirector】无法回写：SM 无 complete/segment_done")
	else:
		print("【CourtyardCampfireDirector】未找到 StoryManager 节点")
			
func _on_inline_dialogue_ended() -> void:
	# 若你未来需要再次触发这段对白，可把 _dialogue_started 复位
	_dialogue_started = false
	# 如果这段对白只需播放一次，也可以保持 true 不复位

func _on_yilisi_finished() -> void:
	# 需要的话，这里可以让她idle朝向篝火或玩家
	pass

func _restore_player_campfires_interact() -> void:
	for n in get_tree().get_nodes_in_group("Campfire"):
		var lit := false
		if n.has_method("is_lit"):
			lit = n.is_lit()
		if not lit and n.has_node("Area2D"):
			var a := n.get_node("Area2D")
			if a is Area2D:
				a.monitoring = true

#工具函数，更稳的拿到玩家节点				
func _get_player() -> Node:
	# 优先 Global.player；否则按组 "player" 兜底
	if "Global" in Engine.get_singleton_list():
		if "player" in Global and Global.player:
			return Global.player
	var p := get_tree().get_first_node_in_group("player")
	return p
