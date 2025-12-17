extends CharacterBody2D
#这个脚本主要负责：
#卡里奥的内庭命令取酒演出
#卡里奥在玩家从厨房出来删掉
#大厅中播放idle
#大厅夺信演出+离开
#状态机+路点逻辑

@export var move_speed := 60
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var marker := $Marker2D
@export var character_name = "卡里奥"

# ====== 顺序路点（傻走法）所需 ======
@export var arrive_eps: float = 10.0          # 判定“到达某个路点”的半径；8~14px 合适
var route_points: Array[Vector2] = []         # 整条路线的世界坐标点（按顺序）
var route_index: int = 0                      # 当前路点下标
var route_active: bool = false                # 是否正在执行路线
var last_face_dir: Vector2 = Vector2.DOWN     # 静止时保持朝向

# 路线入口（在编辑器里把容器拖进来）
@export var order_route_path: NodePath        # 内庭“命令取酒”
@export var steal_route_path: NodePath        # 大厅“夺信靠近玩家”
@export var leave_route_path: NodePath        # 大厅“夺信后离场到门口”

# -------- 状态/剧情 --------
var current_state = NPCState.KaliaoState.IDLE
var dialog_timeline := ""
var _waiting_first_line_end := false          # 只用于“夺信”分段对白

signal route_finished  # 行走完成；三人导演会监听
signal route_reached(index: int)

var _letter_segment_completed := false   # 隐藏信 + 夺信 段是否已 complete


func _ready():
	# 让 NPC 即便树暂停也能跑（Dialogic 若暂停树，你的演出仍然前进）
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("kaliao_in_scene")  # 用于内庭时“删除在场卡里奥”的清理
	add_to_group("dialogue_npc")     # 多人对话组
	add_to_group("kaliao")           # 【新增】让导演/Story 用组找到你
	add_to_group("courtyardmeet_kaliao")#这里是给内庭多人汇合演出用的

	DialogueManager.register_character(character_name, marker)
	print("【kaliao】✅ 注册角色：", character_name, marker)

	var scene_path = SceneManager.get_current_scene_path()
	print("【kaliao】当前真实场景路径是：", scene_path)

	# 刚进入大厅：默认朝下 Idle（你的原设保持）
	if scene_path == "res://sence/World.tscn":
		set_state(NPCState.KaliaoState.IDLE)
		sprite.play("idle_down")

	# 内庭：玩家走出厨房要删卡里奥
	if Global.kaliao_state["should_remove_kario"]:
		set_state(NPCState.KaliaoState.DELETE)
		Global.kaliao_state["should_remove_kario"] = false


# ================== 内庭“命令取酒”（kaliao_order_wine） ==================
# 【职责】由 StoryManager/导演在 three_dialogic 完成后调用
func try_start_order_wine() -> void:
	# 【防呆】场景正确 + 未播过
	if SceneManager.get_current_scene_path() != "res://sence/countryard.tscn":
		print("【kaliao】try_start_order_wine: 场景不是内庭，忽略")
		return
	if Global.kaliao_state["has_talked"]:
		print("【kaliao】try_start_order_wine: 已经说过了，忽略")
		return

	# 启动“命令取酒”路线
	if _start_route_auto("order"):
		# 【改】用 WALK_TO_PLAYER 状态沿路点走到终点 → 触发对白 “kario_order”
		set_state(NPCState.KaliaoState.WALK_TO_PLAYER, "kario_order")
		print("【kaliao】内庭『命令取酒』路线已启动")
	else:
		print("【kaliao】【警告】order 路线未找到")
		
	## ✅ 最关键：告诉剧情管理器，这一段【kitchen_wine_meet】正式完成
	#StoryManager.complete("kaliao_order_wine")


# ================== 路线工具：采集 / 启动 / 行走 ==================
func _collect_route_points_from(root: Node) -> Array[Vector2]:
	var arr: Array[Vector2] = []
	if root == null: 
		return arr
	for child in root.get_children():
		if child is Node2D:
			arr.append((child as Node2D).global_position)
	return arr

# 【改】根治：补上 route_active 设置，避免“看起来不走”
func _start_route(root_path: NodePath) -> bool:
	var root := get_node_or_null(root_path) if root_path != NodePath() else null
	if root == null:
		# 容器可能不在同一层级；尝试全树查找（容器名字唯一时可用）
		if root_path != NodePath():
			var path_str := String(root_path)
			var leaf_name := path_str.get_file()              # 取 NodePath 最后一级名字
			# 等价：var leaf_name := String(root_path).rsplit("/", true, 1)[-1]
			root = get_tree().root.find_child(leaf_name, true, false)
	if root == null:
		route_points.clear()
		route_active = false   # 【新增】明确关闭
		return false

	route_points = _collect_route_points_from(root)
	route_index = 0
	route_active = route_points.size() > 0    # 【新增】关键：真正启动路线
	print("【kaliao】启动路线：", root.name, "  点数=", route_points.size())
	return route_active

# 根据“类型字符串”自动查找路线容器
# kind 取值："order" | "steal" | "leave"
func _start_route_auto(kind: String) -> bool:
	var root: Node = null

	# 1) 优先：Inspector 配的 NodePath
	if kind == "order" and order_route_path != NodePath():
		root = get_node_or_null(order_route_path)
	elif kind == "steal" and steal_route_path != NodePath():
		root = get_node_or_null(steal_route_path)
	elif kind == "leave" and leave_route_path != NodePath():
		root = get_node_or_null(leave_route_path)

	# 2) 没配：按组名找
	if root == null:
		var group_name := ""
		if kind == "order":
			group_name = "route_kaliao_order"
		elif kind == "steal":
			group_name = "route_kaliao_steal"
		elif kind == "leave":
			group_name = "route_kaliao_leave"
		var arr := get_tree().get_nodes_in_group(group_name)
		if arr.size() > 0:
			root = arr[0]

	# 3) 兜底：按常见名称递归找
	if root == null:
		var guess_name := ("KaliaoOrderRoute" if kind == "order" else
						   ("KaliaoStealRoute" if kind == "steal" else "KaliaoLeaveRoute"))
		var cs := get_tree().current_scene
		if cs:
			root = cs.find_child(guess_name, true, false)

	# 4) 启动
	if root == null:
		route_points.clear()
		route_active = false
		print("【kaliao】【警告】未找到路线容器：", kind)
		return false

	route_points = _collect_route_points_from(root)
	route_index = 0
	route_active = route_points.size() > 0
	print("【kaliao】启动路线(", kind, ")：", root.name, "  点数=", route_points.size())
	return route_active

# 每帧沿着路线走；返回 true 表示整条路线走完
func _walk_route(_delta: float) -> bool:
	if not route_active or route_index >= route_points.size():
		velocity = Vector2.ZERO
		return true

	var target := route_points[route_index]
	var to := target - global_position

	# 到达当前路点 → 切到下一个
	if to.length() <= arrive_eps:
		print("【kaliao】到达路点 ", route_index, "，位置: ", global_position)  # 调试输出
		# 发出到达当前路点的信号
		emit_signal("route_reached", route_index)
		
		route_index += 1
		if route_index >= route_points.size():
			velocity = Vector2.ZERO
			print("【kaliao】路线完成，所有路点走完")  # 调试输出
			return true
		# 更新到下一个目标点
		target = route_points[route_index]
		to = target - global_position
		print("【kaliao】切换到下一个路点 ", route_index)  # 调试输出

	# 移动与动画
	var dir := to.normalized()
	velocity = dir * move_speed
	move_and_slide()
	_update_anim_from_velocity()
	return false

# 动画：按速度方向选择；速度近似 0 则保持上一次朝向
func _update_anim_from_velocity() -> void:
	var v := velocity
	if v.length() < 0.1:
		v = last_face_dir
	else:
		last_face_dir = v.normalized()
	if abs(v.x) > abs(v.y):
		sprite.play("walk_right" if v.x > 0.0 else "walk_left")
	else:
		sprite.play("walk_down" if v.y > 0.0 else "walk_up")


# ---------------- 大厅：“夺信”（保留，不在本轮改动） ----------------
func trigger_letter_steal_event():
	if Global.kaliao_state["has_taken_letter"]:
		return
	Global.kaliao_state["has_taken_letter"] = true
	if _start_route_auto("steal"):
		set_state(NPCState.KaliaoState.WALK_TO_PLAYER, "kario_take_letter")
	else:
		print("【kaliao】【警告】steal 路线未找到")
		return
		
	_waiting_first_line_end = true
	
	# ✅ 使用 Guard 启动
	var layout := DialogicGuard.start_once_and_get_layout("kario_first_line_with_choices")
	if layout == null:
		print("【kaliao】busy，忽略本次启动：kario_first_line_with_choices")
		return

	# ✅ 单独调用 Balloon 绑定
	BalloonBinder.bind_all(layout)
	
		# 禁用玩家移动，但相机不动
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false, true)
		
	print("【kaliao】第一段夺信对话开始")
	
	if not Dialogic.timeline_ended.is_connected(_on_first_line_end):
		Dialogic.timeline_ended.connect(_on_first_line_end)

func _on_first_line_end() -> void:
	if _waiting_first_line_end:
		_waiting_first_line_end = false
		if Dialogic.timeline_ended.is_connected(_on_first_line_end):
			Dialogic.timeline_ended.disconnect(_on_first_line_end)
		print("【kaliao】✅ 卡里奥前两句台词结束，允许播放第二段，等待靠近玩家")


# ================== 状态机 ==================
func _physics_process(_delta: float) -> void:
	match current_state:
		NPCState.KaliaoState.IDLE:
			velocity = Vector2.ZERO

		# ✅ 按固定路线行走（给三人导演用）
		NPCState.KaliaoState.WALK_ROUTE:
			var finished := _walk_route(_delta)
			if finished:
				emit_signal("route_finished")
				set_state(NPCState.KaliaoState.IDLE)

		# ✅ “命令取酒”/“夺信靠近玩家”都用这个前进，走完 → 触发对白
		NPCState.KaliaoState.WALK_TO_PLAYER:
			var finished := _walk_route(_delta)
			if finished and not _waiting_first_line_end:
				set_state(NPCState.KaliaoState.TRIGGER_DIALOG)

		# 新增的“边走边说”状态
		NPCState.KaliaoState.WALK_AND_TALK:
			var finished := _walk_route(_delta)
			if finished and not _waiting_first_line_end:
				set_state(NPCState.KaliaoState.TRIGGER_DIALOG)
						
		NPCState.KaliaoState.TRIGGER_DIALOG:
			velocity = Vector2.ZERO
			sprite.stop()

			if dialog_timeline != "":
				# 若没有 Cutscene 接管，暂时禁用玩家移动
				if not (Engine.has_singleton("Cutscene") and Cutscene.is_active()):
					if Global.player and Global.player.has_method("set_movement_enabled"):
						Global.player.set_movement_enabled(false, true)

				# ✅ 一行：单次启动 + 自动绑定气泡（支持名字或路径）
				# ✅ 使用 Guard：只允许单次启动
				var layout := DialogicGuard.start_once_and_get_layout(dialog_timeline)
				if layout == null:
					print("【kaliao】busy，忽略本次启动：", dialog_timeline)
					# 忙的话，立刻把玩家控制还回去（避免卡死）
					if not (Engine.has_singleton("Cutscene") and Cutscene.is_active()):
						if Global.player and Global.player.has_method("set_movement_enabled"):
							Global.player.set_movement_enabled(true)
				else:
					# ✅ 单独调用 Balloon 绑定
					BalloonBinder.bind_all(layout)
					
					# 成功启动则进入等待结束
					if not Dialogic.timeline_ended.is_connected(_on_dialog_finished):
						Dialogic.timeline_ended.connect(_on_dialog_finished)
					set_state(NPCState.KaliaoState.WAITING_DIALOG_FINISH)
			else:
				print("【kaliao】【警告】TRIGGER_DIALOG 时 dialog_timeline 为空，无法播放对话。")

		NPCState.KaliaoState.WAITING_DIALOG_FINISH:
			velocity = Vector2.ZERO

		NPCState.KaliaoState.LEAVE_TO_BASEMENT:
			var finished := _walk_route(_delta)
			if finished:
				_leave_and_emit()

		NPCState.KaliaoState.DELETE:
			print("【kaliao】🧹 删除卡里奥节点")
			queue_free()


func _on_dialog_finished():
	print("【kaliao】✅ 卡里奥对话结束：", dialog_timeline)
	if Dialogic.timeline_ended.is_connected(_on_dialog_finished):
		Dialogic.timeline_ended.disconnect(_on_dialog_finished)

	# 若没有 Cutscene 接管，才在这里把玩家移动还回去（避免跟 Cutscene 打架）
	if not (Engine.has_singleton("Cutscene") and Cutscene.is_active()):
		if Global.player and Global.player.has_method("set_movement_enabled"):
			Global.player.set_movement_enabled(true)

	var ended_tl := dialog_timeline
	dialog_timeline = ""  # 重置，避免后续误判

	if ended_tl == "kario_take_letter":
		await get_tree().create_timer(2.0).timeout
		if _start_route_auto("leave"):
			set_state(NPCState.KaliaoState.LEAVE_TO_BASEMENT)
		else:
			print("【kaliao】【警告】leave 路线未找到，直接消失兜底")
			_leave_and_emit()
		return

	# ✅ 内庭“命令取酒”收尾（写旗标 + 通知剧情管理器）
	if ended_tl == "kario_order":
		Global.kaliao_state["has_ordered_wine"] = true
		Global.kaliao_state["has_talked"] = true
		
		# 【新增】告诉剧情管理器：该段完成
		#if Engine.has_singleton("StoryManager"):
		StoryManager.complete("kaliao_order_wine")

	set_state(NPCState.KaliaoState.IDLE)
	TaskBus.emit_event(&"LETTER_FOUND")  # 你已有的任务事件，保留


# 发出卡里奥离开大厅的信号，别的脚本可以监听
func _leave_and_emit() -> void:
	print("【kaliao】➡ 离开大厅（到达地下室门口，消失）")
	
	# 1) 先设置“已离场状态”（关键补偿点）
	Global.kaliao_has_left_hall = true
	
	# 2) 发离场信号（事件）
	Global.emit_signal("kaliao_left_hall")
	
	# ✅ 这里标记“隐藏信 + 夺信”这段剧情完成
	if not _letter_segment_completed:
		_letter_segment_completed = true
			
		StoryManager.complete("find_letter_kaliao_letter")

	queue_free()

# 统一入口：切状态 + 可选设置时间线
func set_state(state: NPCState.KaliaoState, timeline: String = "") -> void:
	current_state = state
	if timeline != "":
		dialog_timeline = timeline
	print("【kaliao】🎬 状态切换 ->", state, "  tl=", dialog_timeline)
