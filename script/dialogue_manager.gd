extends Node
#这个脚本主要负责：
#多人对话的全流程逻辑，防止二次触发
#结尾检测卡里奥是否开始夺信演出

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

func start() -> void:
	print("【dialogue_manager】start() 被 StoryManager 调用（yilisi_talk_people 段已启动）")

func _ready():
	# 正确连接 signal_event 信号
	Dialogic.signal_event.connect(_on_dialogic_signal)
	print("【dialogue_manager】信号连接成功")

func _on_dialogic_signal(argument):
	if typeof(argument) == TYPE_DICTIONARY:
		if argument.has("signal") and argument["signal"] == "focus_camera_on":
			var character_name = str(argument.get("character", "")).strip_edges()
			print("【dialogue_manager】🎯 聚焦角色：", character_name)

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
					print("【dialogue_manager】✅ 相机平滑移动到角色：", character_name)
			else:
				push_error("❌ 未注册角色标记点：" + character_name)

# 注册角色标记点
func register_character(character_name: String, marker: Node2D) -> void:
	character_marker_map[character_name] = marker
	print("【dialogue_manager】✅ 已注册角色：", character_name)
	
# 开始多人对话（检查是否已播放过）
func start_multi_dialogue(dialogue_path: String, player: Node):
	# 🛑 开头先检查是否已经播过
	if multi_dialogue_played.has(dialogue_path):
		print("【dialogue_manager】⚠️ 多人对话已播放过，跳过:", dialogue_path)
		return
	
	current_player = player
	
	# ✅ 进入 Cutscene（0.5s 延迟 + 相机切换）
	var cam_marker := get_node_or_null("BanquetCameraMarker") as Node2D
	await Cutscene.begin("banquet_multi", cam_marker, 0.5)

	# ✅ 启动多人对话（Guard + Balloon）
	var layout: Node = DialogicGuard.start_once_and_get_layout(dialogue_path)
	if layout == null:
		print("【dialogue_manager】❌ 忙碌中或启动失败：", dialogue_path)
		await Cutscene.end("banquet_multi")
		return
	BalloonBinder.bind_all(layout)

	multi_dialogue_played[dialogue_path] = true
	current_dialog = layout

	# ✅ 监听对话结束
	if not Dialogic.timeline_ended.is_connected(_on_multi_dialogue_end):
		Dialogic.timeline_ended.connect(_on_multi_dialogue_end, Object.CONNECT_ONE_SHOT)

func _on_multi_dialogue_end():
	print("【dialogue_manager】🎬 多人对话结束")
	await Cutscene.end("banquet_multi")  # 自动切回玩家相机 + 恢复移动
	
	TaskBus.emit_event(&"BANQUET_DONE")
	
	#剧情管理器完成
	StoryManager.complete("yilisi_talk_people")
				
	current_dialog = null
	current_player = null

# 对话结束清理
func _on_timeline_ended():
	print("【dialogue_manager】多人对话结束")
	
	# 恢复玩家移动
	if current_player and current_player.has_method("set_movement_enabled"):
		current_player.set_movement_enabled(true)
		print("【dialogue_manager】多人对话结束，玩家移动已恢复")
	
	# 切换回玩家相机
	if DialogCameraScene:
		DialogCameraScene.enabled = false
		print("【dialogue_manager】对话相机禁用")

	if current_player and current_player.has_node("Camera2D"):
		current_player.get_node("Camera2D").enabled = true
		print("【dialogue_manager】玩家相机启动")
		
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
	
	# ✅ 单次触发 + 直接拿 layout
	var layout: Node = DialogicGuard.start_once_and_get_layout("kaliao_take_letter")
	if layout == null:
		print("【dialogue_manager】❌ 忙碌中，第二段夺信对话未启动")
		return

	# ✅ 绑定所有气泡锚点
	BalloonBinder.bind_all(layout)

	print("【dialogue_manager】✅ 第二段夺信对话启动并完成绑定")


