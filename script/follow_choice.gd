extends Area2D
#这个脚本主要负责：
#地下室相机演出完了，玩家进入选择区域，偷听/静观其变的全流程逻辑

@export var choice_timeline := "follow_choice"  # 你在 Dialogic 里做好的选择时间线名
@export var auto_disarm_after_trigger := true            # 触发一次后是否自动失效（防二次触发）
@export var drop_marker_path: NodePath   # 指向地下室里的 Brooch_pos
@export var item_parent_path: NodePath   # 指向 Items容器（YSort/Node2D）

var _armed := false
var _triggered := false
var _conn_done := false
var _npcs_cleared := false#卡里奥和神秘人清除
var _sent_eavesdrop := false
var _sent_observe := false

var _last_choice: String = ""   # "eavesdrop" | "observe" | ""
var _back_sent := false

@export var story_manager_path: NodePath
@export var segment_id: StringName = &"choice_follow_basement_choice"

signal choice_selected(option: Dictionary)

func _ready() -> void:
	add_to_group("FollowChoiceDirector")
	
	monitoring = false   # 默认先不监控，等 Basement 调用 arm()
	set_deferred("monitoring", false)  # 更保险
	body_entered.connect(_on_body_entered)
	
func start() -> void:
	# 由 SM 调用：开启触发区
	arm()
	_sm_complete(String(segment_id)) # 让 SM 认为⑫B已启动完成（触发区已可用）

func arm() -> void:
	_armed = true
	_sent_observe = false
	_sent_eavesdrop = false
	set_deferred("monitoring", true)   # ✅ 延迟开启
	print("【follow_choice】 armed and monitoring")

func disarm() -> void:
	_armed = false
	set_deferred("monitoring", false)  # ✅ 延迟关闭（避免信号期间改状态）
	print("【follow_choice】 disarmed")

func _on_body_entered(body: Node) -> void:
	TaskBus.emit_event(&"CHOICE", {})
	
	if not _armed or _triggered:
		return
	if not body.is_in_group("player"):
		return

	_triggered = true
	if auto_disarm_after_trigger:
		call_deferred("disarm")        # ✅ 回调里用 deferred 方式调用

	# 禁用玩家移动（相机一般不用切）
	var player := body
	if player and player.has_method("set_movement_enabled"):
		player.set_movement_enabled(false)

	# （可选）只连一次对话结束信号，用来恢复移动
	_connect_dialogic_signals_once(player)

	# === 修正点：Guard + Balloon 两步走 ===
	if typeof(Dialogic) == TYPE_NIL:
		push_error("【follow_choice】 ❌ Dialogic 单例不可用，确认插件启用")
		return

	# 1) 用 Guard 互斥启动并拿到 layout（最稳）
	var layout: Node = null
	if "start_once_and_get_layout" in DialogicGuard:
		layout = DialogicGuard.start_once_and_get_layout(choice_timeline)
	else:
		# 如果你的 Guard 还没升级，也可以退化为：
		# var ok := DialogicGuard.start_once(choice_timeline)
		# if ok: layout = _find_current_dialogic_layout()
		layout = null

	if layout == null:
		print("【follow_choice】❌ 忙碌中或启动失败：", choice_timeline)
		# 启动失败就把玩家还权，避免卡死
		if is_instance_valid(player) and player.has_method("set_movement_enabled"):
			player.set_movement_enabled(true)
		return

	# 2) 绑定所有气泡锚点（幂等）
	BalloonBinder.bind_all(layout)
	print("【follow_choice】 Dialogic.start + Balloon 绑定 OK：", choice_timeline)


func _connect_dialogic_signals_once(player_ref: Node) -> void:
	if _conn_done: return
	_conn_done = true

	# 结束信号（恢复移动）保持原有
	if not Dialogic.timeline_ended.is_connected(_on_dialogic_timeline_ended):
		Dialogic.timeline_ended.connect(_on_dialogic_timeline_ended.bind(player_ref), CONNECT_ONE_SHOT)

	# ✅ 监听自定义信号事件（静观其变分支会发 follow_choice="observe"）
	if not Dialogic.signal_event.is_connected(_on_dialogic_signal):
		Dialogic.signal_event.connect(_on_dialogic_signal)

func _on_dialogic_timeline_ended(player_ref: Node) -> void:
	# 恢复玩家移动
	if is_instance_valid(player_ref) and player_ref.has_method("set_movement_enabled"):
		player_ref.set_movement_enabled(true)
	print("【follow_choice】 timeline ended → player movement restored")
	
		# ★ 新增：若本轮选择为“偷听”，对白结束时统一收束回大厅
	if _last_choice == "eavesdrop" and not _back_sent:
		_back_sent = true
		TaskBus.emit_event(&"BACK_TO_HALL")
		print("【follow_choice】→ BACK_TO_HALL（eavesdrop 收束）")
	
	#Dialogic 2的变量监听
	var v :String= ""

	if typeof(Dialogic) != TYPE_NIL and Dialogic.VAR:
		if Dialogic.VAR.has_method("get_variable"):             # Dialogic 2 常见
			v = str(Dialogic.VAR.get_variable("follow_choice"))
		elif Dialogic.VAR.has_method("get_var"):                 # 部分版本/分支
			v = str(Dialogic.VAR.get_var("follow_choice"))
		elif Dialogic.has_method("get_variable"):                # 极端兜底
			v = str(Dialogic.get_variable("follow_choice"))
		else:
			v = ""                                               # 实在没有就给空
		
		# 这里是兜底弹出任务提示，在对话结束后，监听的是变量
		if v == "observe" and not _sent_observe:
			_sent_observe = true
			TaskBus.emit_event(&"OBSERVE", {"choice":"observe"})

		elif v == "eavesdrop" and not _sent_eavesdrop:
			_sent_eavesdrop = true
			TaskBus.emit_event(&"EAVESDROP", {"choice":"eavesdrop"})
			
func _get_story_manager() -> Node:
	if story_manager_path != NodePath():
		return get_node_or_null(story_manager_path)
	return get_node_or_null("/root/StoryManager")

func _sm_complete(seg: String) -> void:
	var sm := _get_story_manager()
	if sm and sm.has_method("complete"):
		sm.call("complete", seg)
		print("【follow_choice】StoryManager.complete →", seg)
	else:
		push_warning("【follow_choice】找不到 StoryManager 或没有 complete()")
	

# 接收dialogic中的信号，字典型
func _on_dialogic_signal(arg) -> void:
	print("【follow_choice】arg=", arg, " typeof=", typeof(arg))#调试代码

	var exit_called := false
	var choice := "" 
	
	if typeof(arg) == TYPE_DICTIONARY:
		exit_called = arg.has("exit") or arg.has("npc_exit")
		#代码里兼容两种键名，这里监听的是信号
		#解析字典时，先取 task_follow_choice，没有再取 follow_choice
		if arg.has("task_follow_choice"):
			choice = str(arg["task_follow_choice"])
		elif arg.has("follow_choice"):
			choice = str(arg["follow_choice"])
	elif typeof(arg) == TYPE_STRING:
		exit_called = (arg == "exit" or arg == "npc_exit")
		if arg == "observe" or arg == "eavesdrop":
			choice = arg

	if exit_called and not _npcs_cleared:
		_npcs_cleared = true
		_despawn_pair()
	
	#一监听到对话插件的变量就弹出任务提示：偷听，不像之前在对话结束才弹出，这次在对话之前就弹出	
	# 关键：统一在这里读变量 → 发任务事件
	if choice == "observe" and not _sent_observe:
		_sent_observe = true
		_last_choice = "observe"
		emit_signal("choice_selected", "observe")
		TaskBus.emit_event(&"OBSERVE", {"choice":"observe"})

		# （可选）同步刷胸针
		var marker := get_node_or_null(drop_marker_path) as Node2D
		var parent := get_node_or_null(item_parent_path)
		if marker and typeof(ItemManager) != TYPE_NIL \
				and not Global.brooch_spawned and not Global.has_brooch:
			ItemManager.spawn_brooch(marker.global_position, parent)

	elif choice == "eavesdrop" and not _sent_eavesdrop:
		_sent_eavesdrop = true
		_last_choice = "eavesdrop"
		emit_signal("choice_selected", "eavesdrop")
		TaskBus.emit_event(&"EAVESDROP", {"choice":"eavesdrop"})

		
func _despawn_pair() -> void:
	if typeof(SceneManager) != TYPE_NIL:
		SceneManager.despawn_kaliao()
		SceneManager.despawn_mysteryman()
	else:
		if is_instance_valid(Global.kaliao):
			Global.kaliao.queue_free()
		if is_instance_valid(Global.mysteryman):
			Global.mysteryman.queue_free()
		Global.kaliao = null
		Global.mysteryman = null
	print("【follow_choice】已移除卡里奥与神秘人")



