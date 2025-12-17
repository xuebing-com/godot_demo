extends Node2D
# World.gd：只负责“选择导演”
# - 被 StoryManager 的 ⑩ 段调用 start_choice_stage()
# - 等到 Global.kaliao_left_hall 后弹出选择UI
# - 监听 choice_ui.choice_selected(option)
# - 把结果翻译为 StoryManager.on_signal("choice_return"/"choice_follow")
# - 最后 StoryManager.complete("choice_in_world")

@export var story_manager_path: NodePath              # 可选：不填就默认 /root/StoryManager
@export var choice_segment_id: String = "choice_in_world"

var choice_ui: Control = null
var _choice_stage_active: bool = false
var _sm: Node = null

func _ready() -> void:
	add_to_group("ChoiceDirector")
	
	#在进入大厅且卡里奥尚未离场前，重置这个状态位
	#重置卡里奥离场弹出UI
	Global.reset_hall_choice_state()
	
	TaskBus.emit_event(&"RETURNED_TO_HALL")#发现尸体后，回到大厅

	_sm = _get_story_manager()

	# 找选择UI
	var arr := get_tree().get_nodes_in_group("kaliao_choice_ui")
	if arr.size() == 0:
		push_warning("【World/Choice】找不到组 kaliao_choice_ui 的 UI 节点")
		return
	choice_ui = arr[0] as Control
	print("【World】找到 choice_ui：", choice_ui.get_path())

	# 监听UI选择
	if not choice_ui.choice_selected.is_connected(_on_choice_selected):
		choice_ui.choice_selected.connect(_on_choice_selected)

	# 监听卡里奥离场
	if not Global.kaliao_left_hall.is_connected(_on_kaliao_left_hall):
		Global.kaliao_left_hall.connect(_on_kaliao_left_hall)
		print("【World】已监听 Global.kaliao_left_hall")

# ========== 被 StoryManager ⑩ 段调用 ==========
func start_choice_stage() -> void:
	_choice_stage_active = true
	print("【World】⑩ choice_in_world 开始：等待卡里奥离场 → 弹出选择 UI")
	
	# ✅ 补偿：如果卡里奥早就离开了（信号先发生），这里立刻弹UI
	if Global.kaliao_has_left_hall:
		print("【World】检测到 kaliao 已离场（补偿触发）→ 立刻弹出选择UI")
		_on_kaliao_left_hall()

func _on_kaliao_left_hall() -> void:
	print("【World】收到 Global.kaliao_left_hall")
	if not _choice_stage_active:
		print("【World】choice段未激活，忽略")
		return

	if choice_ui:
		print("【World】显示选择UI")
		choice_ui.call("show_choice") # UI内部 freeze 玩家（你的既有逻辑）
	else:
		push_warning("【World】choice_ui = null，无法显示")

func _on_choice_selected(option: String) -> void:
	Global.kaliao_choice = option
	print("【World】玩家选择：", option)

	_choice_stage_active = false

	if choice_ui:
		choice_ui.hide()

	# ✅ 先 complete ⑩，让 SM 打上 choice_in_world_done（on_complete set_flags）
	_sm_complete(choice_segment_id)

	# ✅ 再把选择信号延迟到下一帧发出去，避免被“未满足 prereq”吞掉
	match option:
		"return":
			# ✅ 告诉任务系统：回座位线（把阶段切到 ST_SEAT）
			TaskBus.emit_event(&"CHOICE_SELECTED", {"choice":"seat"})
			
			call_deferred("_sm_on_signal", "choice_return")
			
		"follow":
			# ✅ 告诉任务系统：跟随线
			TaskBus.emit_event(&"CHOICE_SELECTED", {"choice":"follow"})
			
			# ✅ 落旗标：让 SM里注册，scene_loaded 时 prereq 能过
			if _sm and _sm.has_method("set_flag"):
				_sm.call("set_flag", "choice_follow_selected", true)
				print("【World】set_flag choice_follow_selected=true")
			else:
				push_warning("【World】StoryManager 没有 set_flag()，无法落 choice_follow_selected")
				
			call_deferred("_sm_on_signal", "choice_follow")
		_:
			push_warning("【World】未知选项：" + option)

# ========== StoryManager 桥接（对齐你的 SM.txt）==========
func _get_story_manager() -> Node:
	if story_manager_path != NodePath():
		return get_node_or_null(story_manager_path)

	return get_node_or_null("/root/StoryManager")

func _sm_on_signal(sig_name: String) -> void:
	if _sm == null:
		push_warning("【World】找不到 StoryManager，无法 on_signal：" + sig_name)
		return
	if _sm.has_method("on_signal"):
		_sm.call("on_signal", sig_name)
		print("【World】StoryManager.on_signal →", sig_name)
	else:
		push_warning("【World】StoryManager 没有 on_signal()，请对齐实现")

func _sm_complete(seg_id: String) -> void:
	if _sm == null:
		push_warning("【World】找不到 StoryManager，无法 complete：" + seg_id)
		return
	if _sm.has_method("complete"):
		#_sm.call("complete", seg_id)
		StoryManager.complete("choice_in_world")
		print("【World】StoryManager.complete →", seg_id)
	else:
		push_warning("【World】StoryManager 没有 complete()，请对齐实现")
