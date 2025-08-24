extends Node
signal game_event(_event_name: StringName, payload: Dictionary)

func emit_event(_event_name: StringName, payload: Dictionary = {}):
	emit_signal("game_event", _event_name, payload)
	print("【TaskBus】 ->", _event_name, payload)

