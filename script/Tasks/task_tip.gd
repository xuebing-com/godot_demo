extends CanvasLayer

@onready var label = $TaskLabel

func _ready() -> void:
	TaskSystem.connect("tip_changed", Callable(self, "_on_tip_changed"))
	# 初次同步
	_on_tip_changed(TaskSystem.get_current_tip())

func _on_tip_changed(text: String) -> void:
	if text == "":
		label.text = ""
		hide()
	else:
		label.text = "任务：" + text
		show()

# 可选：保留一个临时提示接口（操作反馈用）
func show_temp_tip(text: String, seconds: float = 1.2) -> void:
	label.text = text
	show()
	await get_tree().create_timer(seconds).timeout
	_on_tip_changed(TaskSystem.get_current_tip())
