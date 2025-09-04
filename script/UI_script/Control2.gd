extends Control

signal choice_selected(option: String)  # option: "capital" | "border"

@onready var label: Label         = $Label
@onready var btn_capital: Button  = $wangdu   # 去王都
@onready var btn_border: Button   = $huihan   # 去灰寒

func _ready() -> void:
	visible = false
	if not btn_capital.pressed.is_connected(_on_capital_pressed):
		btn_capital.pressed.connect(_on_capital_pressed)
	if not btn_border.pressed.is_connected(_on_border_pressed):
		btn_border.pressed.connect(_on_border_pressed)

# —— 对外 API —— #
func show_choice() -> void:
	visible = true
	_freeze_player()

func hide_choice() -> void:
	visible = false
	_unfreeze_player()

# —— 内部回调 —— #
func _on_capital_pressed() -> void:
	emit_signal("choice_selected", "capital")
	hide_choice()
	# 可选事件总线
	if Engine.has_singleton("TaskBus"):
		TaskBus.emit_event(&"CHOICE_SELECTED", {"choice": "capital"})

func _on_border_pressed() -> void:
	emit_signal("choice_selected", "border")
	hide_choice()
	if Engine.has_singleton("TaskBus"):
		TaskBus.emit_event(&"CHOICE_SELECTED", {"choice": "border"})

# —— 冻结/解冻玩家（沿用你项目的玩家 API）—— #
func _freeze_player() -> void:
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false, true)

func _unfreeze_player() -> void:
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(true, true)
