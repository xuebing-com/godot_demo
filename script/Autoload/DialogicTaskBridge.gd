extends Node
#这个脚本主要负责：桥接对话插件的字典信号，转换为任务系统可检测的标准信号事件

func _ready() -> void:
	var D := _get_dialogic()
	if D and D.has_signal("signal_event"):
		if not D.signal_event.is_connected(_on_dialogic_signal):
			D.signal_event.connect(_on_dialogic_signal)
	else:
		print("【DialogicTaskBridge】❌ 找不到 Dialogic 或没有 signal_event")

# 兼容不同接入方式：优先单例，其次 /root
func _get_dialogic() -> Node:
	if Engine.has_singleton("Dialogic"):
		return Dialogic
	return get_node_or_null("/root/Dialogic")

func _on_dialogic_signal(arg: Variant) -> void:
	print("【DialogicTaskBridge】收到信号:", arg, " 类型=", typeof(arg))
		
	# 只关心字典信号
	if typeof(arg) != TYPE_DICTIONARY:
		return
	var d := arg as Dictionary
	print("【DialogicTaskBridge】字典内容:", d)

	# 1) 统一“进入选择页”的信号（可选，但推荐）：
	#    你可以在时间线里丢一张字典信号：{ "task_choice": "open" }，桥接成 CHOICE
	if d.has("task_choice"):
		print("【DialogicTaskBridge】task_choice =", d["task_choice"])
		if str(d["task_choice"]) == "open":
			print("【DialogicTaskBridge】→ 发出 TaskBus.CHOICE")
			TaskBus.emit_event(&"CHOICE")
		return

	# 2) 两条线的选择载荷：return/follow → 统一成 EAVESDROP/OBSERVE
	var choice_key := ""
	if d.has("task_return_choice"):
		choice_key = "task_return_choice"
	elif d.has("task_follow_choice"):
		choice_key = "task_follow_choice"

	if choice_key != "":
		var v: String = str(d.get(choice_key, ""))
		# 必须是 String（Str）；不是就忽略
		if v != "":
			match v:
				"eavesdrop":
					print("【DialogicTaskBridge】→ 发出 TaskBus.EAVESDROP")
					TaskBus.emit_event(&"EAVESDROP")
				"observe":
					print("【DialogicTaskBridge】→ 发出 TaskBus.OBSERVE")
					TaskBus.emit_event(&"OBSERVE")
				_:
					print("【DialogicTaskBridge】⚠️ 未知取值:", v)
		return  # 统一转发后立刻返回，避免落入其它逻辑

	print("【DialogicTaskBridge】忽略：没有 choice_key（task_return_choice / task_follow_choice）")
