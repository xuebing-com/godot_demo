extends Area2D
#这个脚本主要负责大厅和伊莉丝对话+对话完大厅多人对话预播放

# 导出单个对话资源
@export var single_dialogue: String = "res://dialogic/timeline/timeline.dtl"
# 导出多人对话资源
@export var multi_dialogue: String = "res://dialogic/timeline/大厅多人对话.dtl"

@onready var interaction_label = $InteractionLabel
var player_in_range = false
var dialogue_started = false
var player_ref

func _ready():
	interaction_label.visible = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body):
	if body.name == "Player":
		player_in_range = true
		interaction_label.visible = true
		player_ref = body

func _on_body_exited(body):
	if body.name == "Player":
		player_in_range = false
		interaction_label.visible = false

func _process(_delta):
	if player_in_range and not dialogue_started and Input.is_action_just_pressed("interact"):
		start_dialogic()
		
func start_dialogic():
	interaction_label.visible = false
	
	# ✅ 使用 Guard 启动并拿到 layout
	var layout := DialogicGuard.start_once_and_get_layout(single_dialogue)
	if layout == null:
		print("【npc】busy 或启动失败：", single_dialogue)
		if player_in_range:
			interaction_label.visible = true
		return

	# ✅ 单独调用 Balloon 绑定
	BalloonBinder.bind_all(layout)

	# 到这里说明这段对话已成功启动
	dialogue_started = true

	# 禁用玩家移动
	if player_ref:
		player_ref.set_movement_enabled(false)
	
	# 连接对话结束信号
	if not Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.connect(_on_timeline_ended)
		
func _on_timeline_ended():
	dialogue_started = false
	
	# 恢复玩家移动
	if player_ref:
		player_ref.set_movement_enabled(true)
		print("【npc】玩家移动恢复")
		
	TaskBus.emit_event(&"TALK_ILIS_DONE")
	
	# 显示交互提示
	if player_in_range:
		interaction_label.visible = true
	
	# 启动多人对话倒计时
	_start_multi_dialogue_after_delay()
	
# 启动多人对话倒计时
func _start_multi_dialogue_after_delay():
	print("【npc】开始多人对话倒计时")
	
	# 获取全局对话管理器（自动加载版本）
	var dialogue_manager = get_node("/root/DialogueManager")
	
	if dialogue_manager and player_ref:
		# 启动多人对话倒计时，并传递玩家引用
		dialogue_manager.start_multi_dialogue(multi_dialogue, player_ref)
	else:
		push_error("【npc】对话管理器或玩家引用未找到！")
