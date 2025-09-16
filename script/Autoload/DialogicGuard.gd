extends Node
var busy := false

func start_once(timeline: String, label: String = "") -> bool:
	if busy:
		print("【DialogicGuard】 blocked start:", timeline)
		return false
	busy = true

	# 一次性监听结束 → 解锁
	if not Dialogic.timeline_ended.is_connected(_on_timeline_end):
		Dialogic.timeline_ended.connect(_on_timeline_end, CONNECT_ONE_SHOT)

	Dialogic.start(timeline, label)
	return true

func _on_timeline_end(_args = null) -> void:
	busy = false
