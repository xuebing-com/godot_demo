extends CharacterBody2D

@export var move_speed := 60
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var marker := $Marker2D
@export var character_name = "卡里奥"

# ====== 顺序路点（傻走法）所需 ======
@export var arrive_eps: float = 10.0          # 判定“到达某个路点”的半径；8~14px 合适
var route_points: Array[Vector2] = []         # 整条路线的世界坐标点（按顺序）
var route_index: int = 0                      # 当前要走向的路点下标
var route_active: bool = false				# 当前是否有一条正在执行的路线
var last_face_dir: Vector2 = Vector2.DOWN     # 静止时保持朝向
# 路线入口（在编辑器里把容器拖进来；容器的子节点顺序就是行走顺序）
@export var order_route_path: NodePath        # 内庭“命令取酒”
@export var steal_route_path: NodePath        # 大厅“夺信靠近玩家”
@export var leave_route_path: NodePath        # 大厅“夺信后离场到门口”

# -------- 状态/剧情 --------
var current_state = NPCState.KaliaoState.IDLE
var dialog_timeline := ""
var _waiting_first_line_end := false     # 用于“夺信”分两段播：第一段（带选项）结束前，即便走到了也不触发第二段；等第一段结束才触发后续

func _ready():
	# 让 NPC 即便树暂停也能跑（Dialogic 若暂停树，你的演出仍然前进）
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("kaliao_in_scene")#这里是卡里奥对话完后在内庭场景消失的组
	add_to_group("dialogue_npc")#多人对话的组
	DialogueManager.register_character(character_name, marker)
	print("【kaliao】✅ 注册角色：", character_name, marker)
	#以上是配合大厅多人对话演出，使用marker2D来定位相机移动位置，把marker2D加入了一个组
	
	var scene_path = SceneManager.get_current_scene_path()#获取当前的真实场景（因为场景是实例化到Wocao中的）
	print("【kaliao】当前真实场景路径是：", scene_path)
	
	#这里是在内庭时，让卡里奥触发命令玩家拿酒的逻辑（路点版：追玩家）
	if scene_path == "res://sence/countryard.tscn":
		if not Global.kaliao_state["has_talked"]:
			# 内庭“命令取酒”：走预置路线 → 到达后触发 kario_order
			if _start_route_auto("order"):
				set_state(NPCState.KaliaoState.WALK_TO_PLAYER, "kario_order") # 这里的 WALK_TO_PLAYER 表示“沿路线行走”
				print("【kaliao】内庭『命令取酒』路线已启动")
			else:
				print("【kaliao】【警告】order 路线未找到")
		else:
			set_state(NPCState.KaliaoState.IDLE)
	#这里是在刚进入大厅时，卡里奥默认状态：不动，面朝下
	elif scene_path == "res://sence/World.tscn":
		set_state(NPCState.KaliaoState.IDLE)
		sprite.play("idle_down")  # 朝下，符合原设定
	#这里是在内庭中，当玩家走出厨房，要删除卡里奥节点了
	if Global.kaliao_state["should_remove_kario"]:
		set_state(NPCState.KaliaoState.DELETE)
		Global.kaliao_state["should_remove_kario"] = false
		
# —— 新增：根据“类型字符串”自动查找路线容器 —— #
# kind 取值："order" | "steal" | "leave"
func _start_route_auto(kind: String) -> bool:
	var root: Node = null

	# 1) 优先：Inspector 的 NodePath（如果你手动配了就用它）
	if kind == "order" and order_route_path != NodePath():
		root = get_node_or_null(order_route_path)
	elif kind == "steal" and steal_route_path != NodePath():
		root = get_node_or_null(steal_route_path)
	elif kind == "leave" and leave_route_path != NodePath():
		root = get_node_or_null(leave_route_path)

	# 2) 没配 NodePath：按组名找（推荐）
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

	# 3) 仍未找到：按常见名称在当前场景里兜底搜索
	if root == null:
		var guess_name := ("KaliaoOrderRoute" if kind == "order" else
						  ("KaliaoStealRoute" if kind == "steal" else "KaliaoLeaveRoute"))
		# 在当前加载的真实场景里找（递归查找）
		var cs := get_tree().current_scene
		if cs:
			root = cs.find_child(guess_name, true, false)

	# 4) 启动路线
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


		
# ================== 路线工具：采集 / 启动 / 行走 ==================
# 从一个容器节点中，按子节点顺序采集所有 Node2D 的世界坐标
func _collect_route_points_from(root: Node) -> Array[Vector2]:
	var arr: Array[Vector2] = []
	if root == null: 
		return arr
	for child in root.get_children():
		if child is Node2D:
			arr.append((child as Node2D).global_position)
	return arr

# 启动一条路线（把 NodePath 指到你的 *Route 容器）
func _start_route(root_path: NodePath) -> bool:
	var root := get_node_or_null(root_path) if root_path != NodePath() else null
	if root == null:
		# 容器可能不在同一层级；尝试全树查找（容器名字唯一时可用）
		if root_path != NodePath():
			#var name := String(root_path)
			name = name.get_file()  # 取末尾名
			root = get_tree().root.find_child(name, true, false)
	if root == null:
		route_points.clear()
		return false

	route_points = _collect_route_points_from(root)
	route_index = 0
	print("【kaliao】启动路线：", root.name, "  点数=", route_points.size())
	return route_points.size() > 0

# 每帧沿着路线走；返回 true 表示整条路线走完
func _walk_route(_delta: float) -> bool:
	if not route_active or route_index >= route_points.size():
		velocity = Vector2.ZERO
		return true

	var target := route_points[route_index]
	var to := target - global_position

	# 到达当前路点 → 切到下一个
	if to.length() <= arrive_eps:
		route_index += 1
		if route_index >= route_points.size():
			velocity = Vector2.ZERO
			return true
		target = route_points[route_index]
		to = target - global_position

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
		
# ---------------- 大厅：触发“夺信”（分两段） ----------------
func trigger_letter_steal_event():
	if Global.kaliao_state["has_taken_letter"]:
		return
	Global.kaliao_state["has_taken_letter"] = true
	# 走向玩家并准备播放“夺信”时间线；持续跟踪玩家（进入状态时立刻首算路径）
	if _start_route_auto("steal"):
		set_state(NPCState.KaliaoState.WALK_TO_PLAYER, "kario_take_letter")
	else:
		print("【kaliao】【警告】steal 路线未找到")
		return
	# 先播“第一句带选项”
	_waiting_first_line_end = true
	Dialogic.start("kario_first_line_with_choices")
	print("【kaliao】第一段夺信对话开始")
	if not Dialogic.timeline_ended.is_connected(_on_first_line_end):
		Dialogic.timeline_ended.connect(_on_first_line_end)

func _on_first_line_end() -> void:
	if _waiting_first_line_end:
		_waiting_first_line_end = false
		# 防止后面其它对话也触发这个回调
		if Dialogic.timeline_ended.is_connected(_on_first_line_end):
			Dialogic.timeline_ended.disconnect(_on_first_line_end)
		print("【kaliao】✅ 卡里奥前两句台词结束，允许播放第二段，等待靠近玩家")

# 这里是kaliao状态机的封装方法，现在有四个
func _physics_process(_delta: float) -> void:
	match current_state:
		# 这里是卡里奥的禁止不动方法
		NPCState.KaliaoState.IDLE:
			velocity = Vector2.ZERO
			# sprite.play("idle_down") 可按需要播放静止动画

		# 这里是卡里奥靠近玩家的方法
		NPCState.KaliaoState.WALK_TO_PLAYER:
			var finished := _walk_route(_delta)
			if finished and not _waiting_first_line_end:
				set_state(NPCState.KaliaoState.TRIGGER_DIALOG)

		# 这里是卡里奥触发对话时的方法，玩家会禁用移动
		NPCState.KaliaoState.TRIGGER_DIALOG:
			velocity = Vector2.ZERO
			sprite.stop()
			if dialog_timeline != "":
				if Global.player and Global.player.has_method("set_movement_enabled"):
					Global.player.set_movement_enabled(false)
				Dialogic.start(dialog_timeline)
				if not Dialogic.timeline_ended.is_connected(_on_dialog_finished):
					Dialogic.timeline_ended.connect(_on_dialog_finished)
				set_state(NPCState.KaliaoState.WAITING_DIALOG_FINISH) # ⬅️ 切到等待状态
			else:
				print("【kaliao】【警告】TRIGGER_DIALOG 时 dialog_timeline 为空，无法播放对话。")

		# 这是等待对话结束时的方法，什么也不做	
		NPCState.KaliaoState.WAITING_DIALOG_FINISH:
			velocity = Vector2.ZERO

		# ✅ 这里是卡里奥夺信后离开去地下室，夺信后离场：严格按 leave_route_path 的路点顺序走到门口
		NPCState.KaliaoState.LEAVE_TO_BASEMENT:
			var finished := _walk_route(_delta)
			if finished:
				_leave_and_emit()

		# 这是要删除卡里奥节点的方法
		NPCState.KaliaoState.DELETE:
			print("【kaliao】🧹 删除卡里奥节点")
			queue_free()		

func _on_dialog_finished():
	print("【kaliao】✅ 卡里奥对话结束：", dialog_timeline)
	# 立刻解绑，避免重复触发
	if Dialogic.timeline_ended.is_connected(_on_dialog_finished):
		Dialogic.timeline_ended.disconnect(_on_dialog_finished)
	# 恢复玩家移动
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(true)

	# ✅ 只在“夺信”时间线结束后暂时不离场；其它对话恢复 Idle（保留你的 flags 写入）
	var ended_tl := dialog_timeline
	dialog_timeline = ""  # 重置，避免后续误判

	if ended_tl == "kario_take_letter":
		# 等待 2 秒再离场
		await get_tree().create_timer(2.0).timeout
		if _start_route_auto("leave"):
			set_state(NPCState.KaliaoState.LEAVE_TO_BASEMENT)
		else:
			print("【kaliao】【警告】leave 路线未找到，直接消失兜底")
			_leave_and_emit()
		return
		
	# 内庭“命令取酒”收尾
	if ended_tl == "kario_order":
		Global.kaliao_state["has_ordered_wine"] = true
		Global.kaliao_state["has_talked"] = true
	set_state(NPCState.KaliaoState.IDLE)
	
	TaskBus.emit_event(&"LETTER_FOUND")
	
#发出卡里奥离开大厅的信号，别的脚本可以监听，因为kaliao_left_hall是全局信号	
func _leave_and_emit() -> void:
	print("【kaliao】➡ 离开大厅（到达地下室门口，消失）")
	#连接全局信号kaliao_left_hall
	if is_instance_valid(Global):
		Global.emit_signal("kaliao_left_hall")
	else:
		print("【kaliao】离场信号连接不上")
	queue_free()

# 统一入口：切状态 + 可选设置时间线
func set_state(state: NPCState.KaliaoState, timeline: String = "") -> void:
	current_state = state
	if timeline != "":
		dialog_timeline = timeline
	print("【kaliao】🎬 状态切换 ->", state, "  tl=", dialog_timeline)
