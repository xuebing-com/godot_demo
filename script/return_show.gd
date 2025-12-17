extends Node2D
#选择回座位选项，到达终点信标的演出全流程控制
#最后收束为：回大厅

# ====== 配置（在检查器里填好） ======
@export var camera_marker_path: NodePath
@export var return_marker_path: NodePath
@export var mother_marker_path: NodePath
@export var master_marker_path: NodePath

@export var story_manager_path: NodePath
@export var segment_id: StringName = &"choice_return_seat_show"

@export var mother_scene: PackedScene
@export var master_scene: PackedScene
@export var seal_scene: PackedScene                     # “纹章”掉落物（静观其变时生成）

@export var dialogic_timeline: String = "res://dialogic/timeline/return2.dtl"
@export var look_hold_seconds: float = 1.0               # 全局相机停在母亲/大学士处的时间
@export var tween_back_seconds: float = 1.0              # 全局相机平移回 return_marker 的时间
@export var npc_parent_path: NodePath = ".."             # NPC实例化到哪里的容器（默认到本节点的父级）

# ====== 配置（在检查器里填好） ======
@export var item_root_path: NodePath   # 指向大厅场景里的 Itemroot（Node2D）
@export var seal_marker_path: NodePath # 纹章生成点（return_show 的子节点 Marker2D）

# 过场前的缓冲停顿（配合玩家 freeze_for_cutscene 使用）
@export var pre_cutscene_delay: float = 0.5

# ====== 运行时 ======
var _ran: bool = false
var _player: Node2D = null
var _global_cam: Camera2D = null
var _mother: Node2D = null
var _master: Node2D = null

var _last_choice: String = ""   # 记录最近一次选择："eavesdrop" / "observe"


# 内部使用：对话分支变量名（避免直接写字符串）
const VAR_RETURN_CHOICE: StringName = &"return_choice"

func _ready() -> void:
	add_to_group("ReturnShowDirector")
	
	#寻找全局相机，两种方法
	# 1) 先按组找
	var cams := get_tree().get_nodes_in_group("global_cam")
	if cams.size() > 0 and cams[0] is Camera2D:
		_global_cam = cams[0]

	# 2) 再按 Autoload 名兜底（把 <DialogCamera> 改成你在 Autoload 面板里看的 Name）
	if _global_cam == null:
		var auto := get_node_or_null("/root/DialogCameraScene")  # 例：/root/DialogCamera 或 /root/DialogCameraScene
		if auto is Camera2D:
			_global_cam = auto
			
	_connect_dialogic_signals()
	
# ✅ 给SM用的统一入口（SM里 method 写 start）
func start() -> void:
	start_show()

# --- 对外开放：由触发器或别的系统来调用 ---
func start_show() -> void:
	if _ran:
		return
	_ran = true
	_last_choice = ""   # ✅ 启动前清空最近选择
	_player = get_tree().get_first_node_in_group("player") as Node2D
	_run_cutscene()
	
#连接对话信号	
# --- 获取 Dialogic 单例 ---
func _get_dialogic() -> Node:
	if Engine.has_singleton("Dialogic"):
		return Dialogic
	return get_node_or_null("/root/Dialogic")

func _connect_dialogic_signals() -> void:
	var D := _get_dialogic()
	if D == null:
		return
	# 改用 signal_event + timeline_ended
	if D.has_signal("signal_event") and not D.signal_event.is_connected(_on_dialogic_signal):
		D.signal_event.connect(_on_dialogic_signal)
	if D.has_signal("timeline_ended") and not D.timeline_ended.is_connected(_on_dialogic_timeline_ended):
		D.timeline_ended.connect(_on_dialogic_timeline_ended)

# ========== Dialogic 信号桥 ==========
func _on_dialogic_signal(arg: Variant) -> void:
	var evt := ""
	var choice := ""
	var has_return_choice_payload := false

	# 兼容多种形态
	match typeof(arg):
		TYPE_STRING, TYPE_STRING_NAME:
			evt = str(arg)
		TYPE_DICTIONARY:
			var d := arg as Dictionary
			if d.has("name"): evt = str(d["name"])
			
			# ✅ 新增：把 task_* 也当作有效的“选择载荷”
			if d.has("task_return_choice"):
				choice = str(d["task_return_choice"]); has_return_choice_payload = true
			elif d.has("task_follow_choice"):
				choice = str(d["task_follow_choice"]); has_return_choice_payload = true
				
			elif d.has("return_choice"):
				choice = str(d["return_choice"]); has_return_choice_payload = true
			elif d.has("task_return_choice"):
				# 任务系统暂不处理
				pass
			elif d.has("choice"):
				choice = str(d["choice"]); has_return_choice_payload = true
		TYPE_ARRAY:
			var a := arg as Array
			if a.size() > 0: evt = str(a[0])
		_:
			evt = str(arg)

	# 清场信号（字符串）
	if evt == "return_exit":
		_cleanup_npcs()
		return

	# 只处理带选择载荷或 RETURN_CHOICE 的事件
	if not has_return_choice_payload and evt != "RETURN_CHOICE":
		return

	match choice:
		"eavesdrop":
			_last_choice = "eavesdrop"
			# 让时间线自然播放到结束，收尾在 timeline_ended
			TaskBus.emit_event(&"EAVESDROP")  # 求你放心，这在台词开始前
		"observe":
			_last_choice = "observe"
			_cleanup_npcs()                 # 1) 先删母亲和大学士
			await get_tree().process_frame  # 让树稳定一帧（避免和 queue_free 竞争）
			TaskBus.emit_event(&"OBSERVE")
			
			# ✅ 观察分支：立刻结束对话并解锁玩家去拾取
			_enable_player_and_finish_dialog()
	
			# 2) 由 ItemManager 统一生成纹章（一次性防重）
			var parent := get_node_or_null(item_root_path)
			if parent == null: parent = get_tree().current_scene
			var pos := Vector2.ZERO
			var s_mark := get_node_or_null(seal_marker_path) as Node2D
			if s_mark:
				pos = s_mark.global_position
			else:
				var m_mark := get_node_or_null(mother_marker_path) as Node2D
				if m_mark:
					pos = m_mark.global_position
				elif _player:
					pos = _player.global_position + Vector2(0, 8)
				else:
					pos = Vector2.ZERO

			var im: Object = get_node_or_null("/root/ItemManager")
			if im == null and Engine.has_singleton("ItemManager"):
				im = ItemManager
			if im != null and im.has_method("spawn_seal"):
				im.spawn_seal(pos, parent, "hall_return_seal")
			else:
				print("【return_show】找不到 ItemManager，使用本地兜底实例化")
				if seal_scene:
					var seal := seal_scene.instantiate()
					parent.add_child(seal)
					seal.global_position = pos

# ========== 主流程：相机 → NPC → 回镜头 → 开始对话 ==========
func _run_cutscene() -> void:
	# 0) 进入演出前：统一“停住+对齐idle+缓冲0.5s”
	if _player and _player.has_method("freeze_for_cutscene"):
		await _player.freeze_for_cutscene(pre_cutscene_delay)
	elif _player and _player.has_method("set_movement_enabled"):
		_player.set_movement_enabled(false, true)
		await get_tree().create_timer(pre_cutscene_delay).timeout

	# 1) 禁用玩家移动（防守）
	if _player and _player.has_method("set_movement_enabled"):
		_player.set_movement_enabled(false, true)

	# 2) 接管相机 → 跳到母亲/大学士镜头位
	var cam_marker := get_node_or_null(camera_marker_path) as Node2D
	if _global_cam and cam_marker:
		# 先关闭玩家相机（用玩家脚本 5 号方法）
		if _player and _player.has_method("set_camera_active"):
			_player.set_camera_active(false)
		# 接管玩家相机，启用全局相机
		_global_cam.take_over_and_jump(cam_marker)
	else:
		push_warning("未找到全局相机或 camera_marker")

	# 3) 实例化母亲 & 大学士到各自 Marker（一开始我们应该使用脚本实例化他们）
	var parent := get_node_or_null(npc_parent_path)
	if parent == null:
		parent = self
	# 母亲
	var m_mark := get_node_or_null(mother_marker_path) as Node2D
	if mother_scene and m_mark:
		_mother = mother_scene.instantiate()
		parent.add_child(_mother)
		_mother.global_position = m_mark.global_position
	# 大学士
	var s_mark := get_node_or_null(master_marker_path) as Node2D
	if master_scene and s_mark:
		_master = master_scene.instantiate()
		parent.add_child(_master)
		_master.global_position = s_mark.global_position

	# 4) 等待一小会儿（让玩家“看过去”）
	await get_tree().create_timer(look_hold_seconds).timeout

	# 5) 全局相机平移回 return_marker → 归还玩家相机
	var ret_mark := get_node_or_null(return_marker_path) as Node2D
	if _global_cam and ret_mark:
		var tw := _global_cam.create_tween()
		tw.tween_property(_global_cam, "global_position", ret_mark.global_position, tween_back_seconds)
		await tw.finished
		# 归还玩家相机（先关全局，再开玩家）
		_global_cam.enabled = false
		if _player and _player.has_method("set_camera_active"):
			_player.set_camera_active(true)
		
	# 6) 弹出 Dialogic 对话（改为 Guard + BalloonBinder）
	_set_dialogic_var(VAR_RETURN_CHOICE, "")   # 清空旧值

	var layout: Node = DialogicGuard.start_once_and_get_layout(dialogic_timeline)
	if layout == null:
		push_error("【return_show】❌ 忙碌中或启动失败：" + dialogic_timeline)
		# 兜底：不要让玩家卡死
		_enable_player()
		return

	BalloonBinder.bind_all(layout)
	print("【return_show】✅ Guard+Balloon 对话启动成功")

# ========== Dialogic 变量桥（保留兼容，但当前不使用） ==========
func _on_dialogic_variable_changed(var_name: String, new_value) -> void:
	if StringName(var_name) != VAR_RETURN_CHOICE:
		return
	var choice: String = str(new_value)
	match choice:
		"eavesdrop":
			pass
		"observe":
			_drop_crest()
			_cleanup_npcs()
			_enable_player_and_finish_dialog()

func _on_dialogic_timeline_ended():
	# 仅“偷听”分支会走到这里：结束后收尾（母亲和大学士消失）
	if not _ran: 
		return
	_cleanup_npcs()
	_enable_player()
	
	# ✅ 只有偷听线对白结束才收束回大厅
	if _last_choice == "eavesdrop":
		TaskBus.emit_event(&"BACK_TO_HALL")  # ✅ 偷听线对白完 → 收束回大厅
	_ran = false              # 收束后允许下次触发
	_last_choice = ""         # 清空标记
	
	_segment_done(segment_id)
	
func _get_story_manager() -> Node:
	if story_manager_path != NodePath():
		return get_node_or_null(story_manager_path)
	return get_node_or_null("/root/StoryManager")

func _segment_done(seg_id: StringName) -> void:
	var sm := _get_story_manager()
	if sm == null:
		push_warning("【return_show】找不到 StoryManager，无法 segment_done：" + str(seg_id))
		return

	if sm.has_signal("segment_done"):
		sm.emit_signal("segment_done", String(seg_id))
		print("【return_show】emit segment_done →", seg_id)
		return
	if sm.has_method("complete_segment"):
		sm.call("complete_segment", String(seg_id))
		print("【return_show】complete_segment →", seg_id)
		return
	if sm.has_method("notify_segment_done"):
		sm.call("notify_segment_done", String(seg_id))
		print("【return_show】notify_segment_done →", seg_id)
		return
	push_warning("【return_show】StoryManager 缺少 completion 接口，请对齐。seg=" + String(seg_id))

# ========== 工具函数 ==========
func _drop_crest():
	if seal_scene == null:
		return
	var node := seal_scene.instantiate()
	get_tree().current_scene.add_child(node)
	if _player:
		node.global_position = _player.global_position + Vector2(0, 8)

func _cleanup_npcs():
	if _mother and is_instance_valid(_mother):
		_mother.queue_free()
		_mother = null
	if _master and is_instance_valid(_master):
		_master.queue_free()
		_master = null

func _enable_player_and_finish_dialog():
	_enable_player()
	# 结束当前对话（兼容不同 Dialogic 版本的API）
	var D := _get_dialogic()
	if D:
		if Dialogic.has_method("end_timeline"):
			Dialogic.end_timeline()
		elif Dialogic.has_method("close"):
			Dialogic.close()
	_set_dialogic_var(VAR_RETURN_CHOICE, "")
	_ran = false             # 重置，允许下次再次触发

func _enable_player():
	if _player and _player.has_method("set_movement_enabled"):
		_player.set_movement_enabled(true)

# --- Dialogic 变量读写的安全封装 ---
func _set_dialogic_var(var_key: StringName, v) -> void:
	var D := _get_dialogic()
	if D == null: return
	if D.has_method("set_variable"):
		D.set_variable(var_key, v)
	elif D.has_method("Variables_set"):
		D.Variables_set(var_key, v)
