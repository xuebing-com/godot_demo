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

#var _active: bool = false

func start() -> void:
	print("【YilisiWorldDirector】yilisi_talk_people start (正式进入这段演出)")
	
	# 如果此时玩家就在范围内，就直接进对话
	# （正常情况就是玩家在伊莉丝旁边按 E 才触发的）
	if player_in_range and not dialogue_started:
		start_dialogic()
	else:
		# 极端情况：start 时玩家不在范围，必要的话你也可以选择
		# 先开个 _active 标记 + 显示提示，等他再靠近时再触发
		pass

func _ready():
	add_to_group("YilisiWorldDirector")
	interaction_label.visible = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body):
	if body.name == "Player":
		player_in_range = true
		#interaction_label.visible = true      #看下面
		player_ref = body

		# 只有在这段已经被 StoryManager 解锁时，才给提示
		#if _active and not dialogue_started:
		interaction_label.visible = true
		
func _on_body_exited(body):
	if body.name == "Player":
		player_in_range = false
		interaction_label.visible = false

func _process(_delta):
	# 玩家在范围内，按下 E
	if player_in_range and Input.is_action_just_pressed("interact"):
		# 不再自己判断前置、不自己开对话，
		# 只去找 StoryManager 申请“能不能开始 yilisi_talk_people 这一段”
		var sm = get_node("/root/StoryManager")
		if sm:
			sm.try_start("yilisi_talk_people")
		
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
