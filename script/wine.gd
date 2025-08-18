extends Area2D

var player_in_range := false
var has_taken := false
var player_ref

@onready var label = $Label
@onready var sprite = $Sprite2D
@onready var player_camera: Camera2D = null
@onready var dialog_camera: Camera2D = DialogCameraScene  # 全局已自动加载

@export var corpse_marker: Marker2D

func _ready():
	label.visible = false
	# 为了安全，在 ready 时连接 timeline_ended
	if not Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.connect(_on_timeline_ended)

func _process(_delta):
	if player_in_range and not has_taken:
		if Input.is_action_just_pressed("interact"): # 使用你设定的输入映射
			_take_wine()

func _on_body_entered(body):
	if body.is_in_group("player"): # 使用组判断玩家
		player_in_range = true
		if not has_taken:
			label.visible = true
	player_ref = body

func _on_body_exited(body):
	if body.is_in_group("player"):
		player_in_range = false
		label.visible = false
	player_ref = body
	
func _take_wine():
	has_taken = true
	label.visible = false
	sprite.visible = false
	# 如果你想完全移除节点，也可以用 queue_free()
	print("玩家拿走了酒！")
	
	TaskBus.emit_event(&"WINE_TAKEN")#任务总线发送信号给TaskSyetem，取酒完成
	
	# 禁用玩家移动（你自定义的方式）
	if player_ref:
		player_ref.set_movement_enabled(false)
		print("禁用玩家移动")
		# 获取玩家相机
	if player_ref and player_ref.has_node("Camera2D"):
		player_camera = player_ref.get_node("Camera2D")
		player_camera.enabled = false
		print("🎥 玩家相机已禁用")

	# 启用全局相机
	if dialog_camera:
		dialog_camera.enabled = true
	print("🎬 全局演出相机已启用")

	# 启动演出逻辑
	start_corpse_event()
	
func start_corpse_event():
	# 相机瞬间移动到尸体位置
	DialogCameraScene.instant_focus(corpse_marker)
	print("相机对焦尸体")
	# 启动对话
	Dialogic.start("res://dialogic/timeline/发现尸体.dtl")
	# 2 秒后相机慢速返回玩家
	call_deferred("_start_return_camera_timer")
	
func _start_return_camera_timer():
	await get_tree().create_timer(2.5).timeout
	DialogCameraScene.smooth_focus_back_to_player()
	
func _on_timeline_ended():
	# 恢复玩家移动
	if player_ref:
		player_ref.set_movement_enabled(true)
		print("玩家移动恢复")
		# 还原相机
	if dialog_camera:
		dialog_camera.enabled = false
		print("📷 全局相机已禁用")

	if player_camera:
		player_camera.enabled = true
		print("📷 玩家相机已重新启用")
		
	TaskBus.emit_event(&"CORPSE_FOUND")




