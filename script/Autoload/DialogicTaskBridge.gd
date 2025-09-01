extends Node

func _ready() -> void:
	# 兼容不同接入方式：优先单例，其次 /root
	var D := _get_dialogic()
	if D and D.has_signal("signal_event"):
		if not D.signal_event.is_connected(_on_dialogic_signal):
			D.signal_event.connect(_on_dialogic_signal)
	else:
		print("【Bridge】❌ 找不到 Dialogic 或没有 signal_event")

func _get_dialogic() -> Node:
	if Engine.has_singleton("Dialogic"):
		return Dialogic
	return get_node_or_null("/root/Dialogic")

func _on_dialogic_signal(arg: Variant) -> void:
	print("【Bridge】收到信号:", arg, " 类型=", typeof(arg))
		
	# 只关心字典信号
	if typeof(arg) != TYPE_DICTIONARY:
		return
	var d := arg as Dictionary
	print("【Bridge】字典内容:", d)

	# 1) 统一“进入选择页”的信号（可选，但推荐）：
	#    你可以在时间线里丢一张字典信号：{ "task_choice": "open" }，桥接成 CHOICE
	if d.has("task_choice"):
		print("【Bridge】task_choice =", d["task_choice"])
		if str(d["task_choice"]) == "open":
			print("【Bridge】→ 发出 TaskBus.CHOICE")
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
					print("【Bridge】→ 发出 TaskBus.EAVESDROP")
					TaskBus.emit_event(&"EAVESDROP")
				"observe":
					print("【Bridge】→ 发出 TaskBus.OBSERVE")
					TaskBus.emit_event(&"OBSERVE")
				_:
					print("【Bridge】⚠️ 未知取值:", v)
		return  # 统一转发后立刻返回，避免落入其它逻辑

	print("【Bridge】忽略：没有 choice_key（task_return_choice / task_follow_choice）")
