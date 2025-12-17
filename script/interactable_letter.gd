extends Area2D
#这个脚本主要负责：大厅隐藏的信的逻辑

class_name InteractableLetter

signal letter_opened        # 打开时发出
#signal letter_closed        # 首次收起时发出（乌鸦会监听）

var is_popup_open = false
var player_in_range = false
var player_ref = null

@onready var popup_ui = $PopupUI
@onready var interaction_label = $InteractHintLabel
@onready var hide_hint_label = $PopupUI/HideHintLabel

var letter_read = false  # 防止重复触发

# ====== 新增：和剧情段落有关的状态 ======
var _segment_started := false   # StoryManager 是否已经 start 了这一段
var _active := false            # 是否允许显示交互提示（段未解锁时不提示）

func start() -> void:
	print("【interactable_letter】find_letter_kaliao_letter start (正式进入这段演出)")

	_segment_started = true
	_active = true

	# 如果玩家已经站在旁边了，就直接打开信
	if player_in_range and not is_popup_open:
		_show_letter()
	

func _ready():
	add_to_group("LetterDirector")
	
	popup_ui.visible = false
	interaction_label.visible = false
	hide_hint_label.visible = false  # ← 初始化隐藏

func _process(_delta):
	# 不在范围内就不用管
	if not player_in_range:
		return

	if Input.is_action_just_pressed("interact"):
		# ① 还没进入这段剧情 → 向 StoryManager 申请启动
		if not _segment_started:
			var sm =get_node("/root/StoryManager")
			if sm:
				sm.try_start("find_letter_kaliao_letter")
			return

		# ② 段已经启动 → 正常开关信
		if not is_popup_open:
			_show_letter()
		else:
			_hide_letter()

func _show_letter():
	is_popup_open = true
	popup_ui.visible = true
	hide_hint_label.visible = true 
	interaction_label.visible = false
	
	if player_ref:
		player_ref.set_movement_enabled(false)

func _hide_letter():
	is_popup_open = false
	popup_ui.visible = false
	hide_hint_label.visible = false

	if player_in_range:
		interaction_label.visible = true

	# 是否会触发卡里奥流程：首次阅读 + 有卡里奥
	var will_trigger_kaliao := (not letter_read) and (Global.kaliao != null)

	# ✅ 情况 A：这次收起信会触发卡里奥 → 继续保持禁用（不要解锁）
	if will_trigger_kaliao:
		# 首次阅读标记
		letter_read = true
		# 触发卡里奥的夺信流程（期间玩家保持禁用）
		Global.kaliao.trigger_letter_steal_event()
		return

	# ✅ 情况 B：不会触发卡里奥（比如已经读过，或当前没有卡里奥）→ 解锁
	if player_ref and player_ref.has_method("set_movement_enabled"):
		player_ref.set_movement_enabled(true)

func _on_body_entered(body):
	if body.is_in_group("player"):
		player_in_range = true
		player_ref = body
		interaction_label.visible = true

func _on_body_exited(body):
	if body.is_in_group("player"):
		player_in_range = false
		player_ref = null
		interaction_label.visible = false
