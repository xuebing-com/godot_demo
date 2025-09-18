extends Node2D
#这个脚本主要负责
#监听玩家回座位/跟随他的选择
#直接播放return1对话
#实例化终点信标+箭头，到达时统一关闭

var choice_ui: Control = null

# 指向大厅里你放好的目标点
@export var target_marker_path: NodePath

# 拖进来这两个预制（PackedScene）
@export var nav_arrow_scene: PackedScene
@export var target_beacon_scene: PackedScene
@export var ui_root_path: NodePath    # 拖到大厅里那个 CanvasLayer: UIRoot，用于存放箭头
var ui_root: Node = null

# 可选：如果你没有全局 Global.player，也可以手动拖引用
@export var player_path: NodePath

var nav_arrow: TextureRect = null
var beacon: Node2D = null
var target_marker: Node2D = null
var player: Node2D = null

#选择“回座位”后的对话演出
@export var delay_before_dialog: float = 1.0 # 选择后 延时秒数
# —— 状态位（防重复触发）——
var return_flow_started: bool = false

# —— return_show 的节点引用（演出控制器）——
@export var return_show_path: NodePath
var return_show: Node = null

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
		
	#这里以下都是箭头和终点信标的方法	
	target_marker = get_node(target_marker_path) as Node2D
	if player_path != NodePath():
		player = get_node(player_path) as Node2D
	else:
		player = Global.player
		
	# 监听 Dialogic 的信号（两个兜底都接上），并避免重复连接
	if Dialogic.has_signal("signal_event") and not Dialogic.is_connected("signal_event", Callable(self, "_on_dialogic_signal")):
		Dialogic.connect("signal_event", Callable(self, "_on_dialogic_signal"))

	if Dialogic.has_signal("timeline_ended") and not Dialogic.is_connected("timeline_ended", Callable(self, "_on_timeline_ended")):
		Dialogic.connect("timeline_ended", Callable(self, "_on_timeline_ended"))
	
	#这里是找到UIRoot的方法，包括兜底	
	if ui_root_path != NodePath():
		ui_root = get_node(ui_root_path)
	else:
		# 兜底：按名字找（你的节点名就叫 UIRoot）
		ui_root = get_tree().current_scene.get_node_or_null("UIRoot")

	if ui_root == null:
		push_error("【World】找不到 UIRoot（CanvasLayer）。请在 Inspector 里设置 ui_root_path 或把 CanvasLayer 命名为 'UIRoot'。")
		
		# 引用 return_show（优先用导入的 NodePath；找不到就用组名 'return_show'）
	if return_show_path != NodePath():
		return_show = get_node_or_null(return_show_path)
	if return_show == null:
		var rs := get_tree().get_nodes_in_group("return_show")
		if rs.size() > 0:
			return_show = rs[0]
	if return_show == null:
		push_warning("【World】找不到 return_show。请在 Inspector 里设置 return_show_path，或把该节点加入组 'return_show'。")


	 #卡里奥到门口消失之后显示选择ui 
func _on_kaliao_left_hall() -> void:
	print("【World】收到 Global.kaliao_left_hall → 显示选择 UI")
	if choice_ui:
		choice_ui.call("show_choice")  # 你的 UI 脚本里会冻结玩家移动
	else:
		push_warning("【World】choice_ui = null，无法显示")

func _on_choice_selected(option: String) -> void:
	# 存到全局并打印；后续剧情在这里分支（现在先占位）
	Global.kaliao_choice = option
	print("【World】玩家选择：", option)
	
	if choice_ui:
		choice_ui.hide()  # 防止误触
	
	# 占位：后续分支接口
	if option == "follow":
		# ✅ 告诉任务系统：跟随线
		TaskBus.emit_event(&"CHOICE_SELECTED", {"choice":"follow"})
		print("【World】👉 后续执行：跟踪卡里奥的剧情入口")
	elif option == "return":
		# ✅ 告诉任务系统：回座位线（把阶段切到 ST_SEAT）
		TaskBus.emit_event(&"CHOICE_SELECTED", {"choice":"seat"})
		print("【World】👉 后续执行：回到座位的剧情入口")
		_start_return_flow()
		
#选择“回座位”后一秒播放对话		
func _start_return_flow() -> void:
	if return_flow_started:
		return
	return_flow_started = true
	# ① 立刻锁一次（倒计时期间不让动）
	_lock_player("return_flow:start_delay")
	# 延时 1 秒（你也可以改成 delay_before_dialog）
	await get_tree().create_timer(delay_before_dialog).timeout
	# ② 正式开对话前，再锁一次，防止中间被其他逻辑误解锁
	_lock_player("return_flow:before_dialogic_start")
	# 播放 return1 对话时间线（用资源路径最稳）

	# === 改成 Guard + BalloonBinder ===
	var layout: Node = null
	if "start_once_and_get_layout" in DialogicGuard:
		layout = DialogicGuard.start_once_and_get_layout("return1")
	else:
		# 如果 Guard 版本没有返回 layout 的接口，可以用 start_once 兜底
		var ok := DialogicGuard.start_once("return1")
		if ok:
			# 兜底方案：在场景树里找当前对话 layout
			layout = get_tree().get_first_node_in_group("dialogic_layout")
	
	if layout == null:
		print("【World】❌ return1 启动失败或被 Guard 拦截")
		_unlock_player("return_flow:dialogic_failed") # 避免玩家被锁死
		return

	# 绑定气泡锚点
	BalloonBinder.bind_all(layout)
	print("【World】✅ return1 开始对白 + Balloon 绑定完成")
	
	TaskBus.emit_event(&"FIND_SOUND") # 任务系统更新：寻找声音来源
	
# —— 统一锁/解锁玩家移动（带日志，便于调试）——
func _lock_player(tag: String = "world") -> void:
	if is_instance_valid(Global.player) and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false)
		print("【World】锁定玩家移动 ←", tag)
	else:
		push_warning("【World】_lock_player 失败：Global.player 无效或无 set_movement_enabled")

func _unlock_player(tag: String = "world") -> void:
	if is_instance_valid(Global.player) and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(true)
		print("【World】解锁玩家移动 ←", tag)

#以下是启动对话后显示导航的方法		
# 新：兼容任意 Variant（String/Dictionary/Array）
func _on_dialogic_signal(arg: Variant) -> void:
	var dialogic_name := ""
	# —— 统一解析 —— 
	match typeof(arg):
		TYPE_STRING, TYPE_STRING_NAME:
			dialogic_name = str(arg)
		TYPE_DICTIONARY:
			var d := arg as Dictionary
			if d.has("name"): dialogic_name = str(d["name"])
			elif d.has("signal_name"): dialogic_name = str(d["signal_name"])
			elif d.has("id"): dialogic_name = str(d["id"])
			elif d.has("event"): dialogic_name = str(d["event"])
			else:
				# 看看长相，调试用（可保留，便于以后扩展）
				print("【World】signal_event(dict) =", d)
		TYPE_ARRAY:
			var a := arg as Array
			if a.size() > 0: dialogic_name = str(a[0])
		_:
			dialogic_name = str(arg)
	if dialogic_name == "return1_nav_start":
		_activate_nav()

func _on_timeline_ended(_maybe_name: Variant = null) -> void:
	# 作为兜底：当且仅当结束的是 return1.dtl，也启动导航
	if return_flow_started:
		#启用玩家移动
		_unlock_player("return_flow:timeline_ended")
		#启用导航：箭头+终点信标
		_activate_nav()
		return_flow_started = false

func _activate_nav() -> void:
	if not is_instance_valid(player) or not is_instance_valid(target_marker):
		push_warning("ReturnBranchGuide: player/target null，检查引用。")
		return

	# B：实例化信标，放到目标点
	if target_beacon_scene and beacon == null:
		beacon = target_beacon_scene.instantiate()
		get_tree().current_scene.add_child(beacon)
		beacon.global_position = target_marker.global_position

		# 目标是否进屏 → 通知箭头
		beacon.connect("target_screen_visible", Callable(self, "_on_target_screen_visible"))
		# 玩家到达 → 关闭 A+B（这里先不弹选项，按你要求只隐藏导航）
		beacon.connect("reached", Callable(self, "_on_beacon_reached"))

	# A：实例化箭头（UI）
	# ⚠️ 不能在 beacon 创建后就 return；只要 nav_arrow 还没创建，就应该继续创建它
	if nav_arrow_scene and nav_arrow == null:
		var inst := nav_arrow_scene.instantiate()
		if inst == null:
			push_error("NavArrow 场景实例化失败（inst == null）")
			return

		# 必须先确认 UIRoot，然后把实例加到 UI 层
		if ui_root == null:
			push_error("UIRoot 为空，请检查 ui_root_path（应指向 CanvasLayer）")
			return
		ui_root.add_child(inst)   # ← 关键：加到 UI 层（CanvasLayer）！

		# 期望根就是 TextureRect；否则尝试找名为 "Arrow" 的子节点兜底
		if inst is TextureRect:
			nav_arrow = inst as TextureRect
		else:
			nav_arrow = inst.get_node_or_null("Arrow") as TextureRect
			if nav_arrow == null:
				push_error("NavArrow 根不是 TextureRect，且未找到子节点 'Arrow'（TextureRect）。请把 NavArrow.tscn 的根改成 TextureRect。")
				return

		# 给箭头做必要的初始化（避免 size=0/不可见）
		if nav_arrow.texture:
			nav_arrow.custom_minimum_size = nav_arrow.texture.get_size()
			nav_arrow.set_size(nav_arrow.texture.get_size())
		nav_arrow.pivot_offset = nav_arrow.size * 0.5
		nav_arrow.visible = true  # 先可见，后面 set_active 会再控制

		nav_arrow.call("setup", player, beacon)

	# 开启箭头
	if nav_arrow:
		nav_arrow.call("set_target_on_screen", false)
		nav_arrow.call("set_active", true)

func _on_target_screen_visible(v: bool) -> void:
	if nav_arrow:
		nav_arrow.call("set_target_on_screen", v)

func _on_beacon_reached() -> void:
	# 先统一关闭导航（箭头 + 信标）
	_teardown_nav()
	# 再启动大厅演出：相机 → 对话（return2.dtl）
	_start_return_show()
	
	TaskBus.emit_event(&"CHOICE")  # ✅ 进入选择页
	
# 收拢你原先在 _on_beacon_reached() 里的导航清理代码
func _teardown_nav() -> void:
	if nav_arrow:
		nav_arrow.call("set_active", false)
		nav_arrow.visible = false
		nav_arrow.queue_free()
		nav_arrow = null
	if beacon and beacon.is_inside_tree():
		beacon.queue_free()
		beacon = null

func _start_return_show() -> void:
	if return_show and return_show.has_method("start_show"):
		return_show.start_show()
	else:
		push_warning("【World】return_show 未就绪或没有 start_show()，无法开始大厅演出。")

