extends Control

signal choice_selected(option: String)

@onready var button_follow = $Follow
@onready var button_return = $Return

func _ready():
	visible = false  # 初始隐藏
	# 用函数回调更清晰，也避免多次连接重复触发
	if not button_follow.pressed.is_connected(_on_follow_pressed):
		button_follow.pressed.connect(_on_follow_pressed)
	if not button_return.pressed.is_connected(_on_return_pressed):
		button_return.pressed.connect(_on_return_pressed)
		
func _on_follow_pressed() -> void:
	emit_signal("choice_selected", "follow")
	hide_choice()  # ← 一定要走这里，才会解禁玩家
	
	TaskBus.emit_event(&"CHOICE_SELECTED", {"choice": "follow"})

func _on_return_pressed() -> void:
	emit_signal("choice_selected", "return")
	hide_choice()  # ← 同上
	
	TaskBus.emit_event(&"CHOICE_SELECTED", {"choice": "seat"})

func show_choice():
	visible = true
	_freeze_player()        # ← 弹出时禁用玩家移动
	
func hide_choice():
	visible=false
	_unfreeze_player()		# ← 隐藏时恢复玩家移动

# ---------- 最小化：冻结/解冻玩家 ----------玩家移动禁用和解除
func _freeze_player() -> void:
	# 你的 Global 是 Autoload，直接拿就行
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false)

func _unfreeze_player() -> void:
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(true)
