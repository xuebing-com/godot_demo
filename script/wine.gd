extends Area2D
#这个脚本主要负责：
#厨房中取酒的逻辑
#取完酒之后，看见尸体的全流程演出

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
	print("【wine】玩家拿走了酒！")
	
	TaskBus.emit_event(&"WINE_TAKEN")#任务总线发送信号给TaskSyetem，取酒完成
	
	# 禁用玩家移动（你自定义的方式）
	if player_ref:
		player_ref.set_movement_enabled(false)
		print("【wine】禁用玩家移动")
		# 获取玩家相机
	if player_ref and player_ref.has_node("Camera2D"):
		player_camera = player_ref.get_node("Camera2D")
		player_camera.enabled = false
		print("【wine】🎥 玩家相机已禁用")

	# 启用全局相机
	if dialog_camera:
		dialog_camera.enabled = true
	print("【wine】🎬 全局演出相机已启用")

	# 启动演出逻辑
	start_corpse_event()
	
func start_corpse_event():
	# 相机瞬间移动到尸体位置
	DialogCameraScene.instant_focus(corpse_marker)
	print("【wine】相机对焦尸体")

		# 2) ✅ Guard 启动 + 拿 layout
	var tl := "res://dialogic/timeline/发现尸体.dtl"
	var layout := DialogicGuard.start_once_and_get_layout(tl)
	if layout == null:
		push_error("【wine】启动失败或忙碌中：" + tl)
		# 失败要立刻把控制权还回去（防止玩家被锁/相机停在全局）
		_resume_player_control_now()
		return

	# 3) ✅ 绑定气泡锚点（确保尸体/玩家/旁白等锚点都在组 balloon_anchor 里）
	BalloonBinder.bind_all(layout)
	print("【wine】气泡绑定完成")

	# 2.5秒后相机慢速返回玩家
	call_deferred("_start_return_camera_timer")
	
# 启动失败时、或你想立即收束时，可直接调用这个小工具
func _resume_player_control_now():
	# 恢复玩家移动
	if player_ref and player_ref.has_method("set_movement_enabled"):
		player_ref.set_movement_enabled(true)

	# 还原相机：关全局 → 开玩家
	if dialog_camera:
		dialog_camera.enabled = false
	if player_camera:
		player_camera.enabled = true
	
func _start_return_camera_timer():
	await get_tree().create_timer(2.5).timeout
	DialogCameraScene.smooth_focus_back_to_player()
	
func _on_timeline_ended():
	# 恢复玩家移动
	if player_ref:
		player_ref.set_movement_enabled(true)
		print("【wine】玩家移动恢复")
		# 还原相机
	if dialog_camera:
		dialog_camera.enabled = false
		print("【wine】📷 全局相机已禁用")

	if player_camera:
		player_camera.enabled = true
		print("【wine】📷 玩家相机已重新启用")
		
	TaskBus.emit_event(&"CORPSE_FOUND")




