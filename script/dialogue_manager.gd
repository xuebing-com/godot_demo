extends Node

# 存储角色标记点 {角色名: Marker2D}
var character_markers = {}
var delay_duration = 2.0
var current_dialog: Node = null
var multi_dialogue_played = {}  # 存储已播放过的多人对话 {路径: true}
var current_player: Node = null  # 存储当前对话的玩家引用
var character_marker_map := {}
var dialog_camera: Camera2D = null  # 额外的对话相机
var player_camera: Camera2D = null  # 玩家身上的相机
var player_ref

func _ready():
	# 正确连接 signal_event 信号
	Dialogic.signal_event.connect(_on_dialogic_signal)
	print("信号连接成功")

func _on_dialogic_signal(argument):
	if typeof(argument) == TYPE_DICTIONARY:
		if argument.has("signal") and argument["signal"] == "focus_camera_on":
			var character_name = str(argument.get("character", "")).strip_edges()
			print("🎯 聚焦角色：", character_name)

			if character_marker_map.has(character_name):
				var target_position = character_marker_map[character_name].global_position
				if DialogCameraScene:
					var tween := get_tree().create_tween()
					tween.tween_property(
						DialogCameraScene,
						"global_position",
						target_position,
						1.0 # 动画时间（秒），你可以改成 1.0 更慢
					).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					print("✅ 相机平滑移动到角色：", character_name)
			else:
				push_error("❌ 未注册角色标记点：" + character_name)

# 注册角色标记点
func register_character(character_name: String, marker: Node2D) -> void:
	character_marker_map[character_name] = marker
	print("✅ 已注册角色：", character_name)
	
# 开始多人对话（检查是否已播放过）
func start_multi_dialogue(dialogue_path: String, player: Node):
	# 保存玩家引用
	current_player = player
	
		# 🟢 获取玩家相机
	if current_player.has_node("Camera2D"):
		player_camera = current_player.get_node("Camera2D")
		player_camera.enabled = false
		print("🎥 玩家相机已禁用")
	
	# 🟢 获取场景中的对话相机
	# 启用独立的对话相机（注意：它就是Camera2D）
	if DialogCameraScene:
		DialogCameraScene.enabled = true
		print("全局相机启动")
	else:
		push_error("❌ 无法访问全局对话相机 DialogCameraScene")
	
	# 检查是否已播放过该对话
	if multi_dialogue_played.has(dialogue_path):
		print("多人对话已播放过，跳过: ", dialogue_path)
		# 如果已播放过，立即恢复玩家移动
		if current_player and current_player.has_method("set_movement_enabled"):
			current_player.set_movement_enabled(true)
		return
	
	print("开始多人对话倒计时: ", delay_duration, "秒")
	
	# 倒计时期间禁用玩家移动
	if current_player and current_player.has_method("set_movement_enabled"):
		current_player.set_movement_enabled(false)
		print("多人对话倒计时期间，玩家移动已禁用")
	
	var timer = Timer.new()
	add_child(timer)
	timer.wait_time = delay_duration
	timer.one_shot = true
	
	# 连接信号并传递对话路径
	timer.timeout.connect(_on_dialogue_delay_timeout.bind(dialogue_path))
	timer.start()

# 倒计时结束回调
func _on_dialogue_delay_timeout(dialogue_path: String):
	print("倒计时结束，启动多人对话: ", dialogue_path)
	
	# 启动多人对话
	current_dialog = Dialogic.start(dialogue_path)
	
	# 确保对话成功启动
	if current_dialog:
		print("✅ 多人对话成功启动")
		# 标记该对话已播放
		multi_dialogue_played[dialogue_path] = true
		# 🟢 连接对话结束信号
		if not Dialogic.timeline_ended.is_connected(_on_timeline_ended):
			Dialogic.timeline_ended.connect(_on_timeline_ended)
	else:
		print("❌ 多人对话启动失败")
		# 如果启动失败，恢复玩家移动
		if current_player and current_player.has_method("set_movement_enabled"):
			current_player.set_movement_enabled(true)

# 对话结束清理
func _on_timeline_ended():
	print("多人对话结束")
	
	# 恢复玩家移动
	if current_player and current_player.has_method("set_movement_enabled"):
		current_player.set_movement_enabled(true)
		print("多人对话结束，玩家移动已恢复")
	
	# 切换回玩家相机
	if DialogCameraScene:
		DialogCameraScene.enabled = false
		print("对话相机禁用")

	if current_player and current_player.has_node("Camera2D"):
		current_player.get_node("Camera2D").enabled = true
		print("玩家相机启动")
		
	TaskBus.emit_event(&"BANQUET_DONE")
	
	# 清理引用
	current_dialog = null
	current_player = null
	
	#以下是检查卡里奥是否到达大厅内玩家面前，并开始后两句夺信的台词
func _on_dialogic_signal_timeline_end(timeline_name):
	if timeline_name == "kario_first_line_with_choices":
		# 等待卡里奥靠近玩家再继续对话
		wait_for_kaliao_then_start_next()

func wait_for_kaliao_then_start_next():
	while not Global.kaliao or not Global.kaliao.has_reached(Global.player.global_position):
		await get_tree().create_timer(0.1).timeout
	Dialogic.start("kaliao_take_letter")


