extends Node2D

var choice_ui: Control = null

func _ready():
	
	TaskBus.emit_event(&"RETURNED_TO_HALL")
	
	#用组名查找control节点，就是那个选择
	var arr := get_tree().get_nodes_in_group("kaliao_choice_ui")
	if arr.size() == 0:
		push_warning("【World】找不到组 kaliao_choice_ui 的 UI 节点")
		return
	choice_ui = arr[0] as Control
	print("【World】找到了 UI 节点：", choice_ui.get_path())
	
	# 1) 监听 UI 的选择
	if choice_ui and not choice_ui.choice_selected.is_connected(_on_choice_selected):
		choice_ui.choice_selected.connect(_on_choice_selected)

	# ✅ 监听“全局离场事件”
	if not Global.kaliao_left_hall.is_connected(_on_kaliao_left_hall):
		Global.kaliao_left_hall.connect(_on_kaliao_left_hall)
		print("【World】已监听 kaliao_left_hall 信号")

	 #卡里奥到门口消失之后显示选择ui 
func _on_kaliao_left_hall() -> void:
	print("【World】收到 Global.kaliao_left_hall → 显示选择 UI")
	if choice_ui:
		choice_ui.call("show_choice")  # 你的 UI 脚本里会冻结玩家移动
	else:
		push_warning("【World】choice_ui = null，无法显示")
		
#找到choice_on_world的位置		
func _find_choice_ui() -> Control:
	# 先按组名找（推荐：把你的 Control 加组 kaliao_choice_ui）
	var arr := get_tree().get_nodes_in_group("kaliao_choice_ui")
	for n in arr:
		var c := _deep_find_control_with_method(n, "show_choice")
		if c != null: return c
	# 兜底：全树递归找第一个带 show_choice 的 Control
	return _deep_find_control_with_method(get_tree().root, "show_choice")

func _deep_find_control_with_method(node: Node, method_name: String) -> Control:
	if node is Control and node.has_method(method_name):
		return node
	for child in node.get_children():
		var got := _deep_find_control_with_method(child, method_name)
		if got != null: return got
	return null

func _on_choice_selected(option: String) -> void:
	# 存到全局并打印；后续剧情在这里分支（现在先占位）
	Global.kaliao_choice = option
	print("【World】玩家选择：", option)
	
	# 占位：后续分支接口
	if option == "follow":
		print("👉 后续执行：跟踪卡里奥的剧情入口")
	elif option == "return":
		print("👉 后续执行：回到座位的剧情入口")
