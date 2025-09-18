extends Area2D
#这个脚本主要负责：在玩家房间中，乌鸦送信的全流程的逻辑


signal letter_opened        # 打开时发出
signal letter_closed        # 首次收起时发出（乌鸦会监听）

var is_popup_open = false
var player_in_range = false
var player_ref = null

@onready var popup_ui = $PopupUI
@onready var interaction_label = $InteractHintLabel
@onready var hide_hint_label = $PopupUI/HideHintLabel

var letter_read = false  # 防止重复触发

func _ready():
	popup_ui.visible = false
	interaction_label.visible = false
	hide_hint_label.visible = false  # ← 初始化隐藏

func _process(_delta):
	if Input.is_action_just_pressed("interact"):
		if player_in_range and not is_popup_open:
			_show_letter()
		elif is_popup_open:
			_hide_letter()

func _show_letter():
	is_popup_open = true
	popup_ui.visible = true
	hide_hint_label.visible = true 
	interaction_label.visible = false
	
	if player_ref:
		player_ref.set_movement_enabled(false)
		
	emit_signal("letter_opened")

func _hide_letter():
	is_popup_open = false
	popup_ui.visible = false
	hide_hint_label.visible = false
	
	if player_in_range:
		interaction_label.visible = true
	
	# 首次阅读 → 通知乌鸦（保持玩家暂时禁用，由乌鸦脚本接管解禁）
	if not letter_read:
		letter_read = true
		emit_signal("letter_closed")
	else:
		# 已经读过 → 正常恢复玩家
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
