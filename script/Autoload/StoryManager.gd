extends Node

signal segment_started(id: String)
signal segment_completed(id: String)

var flags := {}               # 剧情旗标
var completed := {}           # 已完成段
var busy: bool = false        # 全局剧情锁
var segments := {}            # 段配置表 {id: dict}

func _ready():
	print("【StoryManager】ready")
	# 注册两段剧情
	register_segments([
		{
			"id": "three_dialogic",
			"triggers": [{"type":"scene_loaded", "scene":"res://sence/countryard.tscn"}],
			"prereq":   [{"flag_not":"three_dialogic_done"}],
			"start":    {"type":"director_by_group", "group":"CourtyardMeetDirector", "method":"start"},
			"on_complete": {
				"set_flags": ["three_dialogic_done"],
				"emit_signals": ["three_dialogic_done"]
			},
			"once": true
		},
		{
			"id": "kaliao_order_wine",
			"triggers": [{"type":"signal", "name":"three_dialogic_done"}],
			"prereq":   [{"flag":"three_dialogic_done"}, {"flag_not":"kaliao_order_wine_done"}],
			"start":    {"type":"call_global", "target":"kaliao", "method":"try_start_order_wine"},
			"on_complete": {
				"set_flags": ["kaliao_order_wine_done"]
			},
			"once": true
		}
	])

# 注册剧情段
func register_segments(list: Array) -> void:
	for seg in list:
		segments[seg["id"]] = seg

# 外部入口：场景加载
func on_scene_loaded(path: String) -> void:
	print("【StoryManager】on_scene_loaded:", path)
	print("【StoryManager】 on_scene_loaded:", path)
	for seg in segments.values():
		for t in seg["triggers"]:
			if t.get("type") == "scene_loaded" and t.get("scene") == path:
				print("【StoryManager】 触发候选:", seg["id"])
				_try_start(seg)

# 外部入口：剧情信号
func on_signal(_name: String) -> void:
	for seg in segments.values():
		for t in seg["triggers"]:
			if t.get("type") == "signal" and t.get("name") == _name:
				_try_start(seg)

# 尝试启动一段剧情
func _try_start(seg: Dictionary) -> void:
	if busy: return
	if seg.get("once", false) and completed.has(seg["id"]):
		return
	for p in seg.get("prereq", []):
		if p.has("flag") and not flags.get(p["flag"], false):
			return
		if p.has("flag_not") and flags.get(p["flag_not"], false):
			return
	_start_segment(seg)

func _start_segment(seg: Dictionary) -> void:
	busy = true
	emit_signal("segment_started", seg["id"])
	print("【StoryManager】 开始段:", seg["id"], " start=", seg["start"])
	var start = seg["start"]
	match start["type"]:
		"director_by_group":
			var arr = get_tree().get_nodes_in_group(start["group"])
			print("【StoryManager】 找导演组", start["group"], " 数量=", arr.size())
			if arr.size() > 0:
				arr[0].call(start["method"])
			else:
				push_error("[SM] 没找到导演组："+start["group"])
				busy = false
		"call_global":
			var target = start["target"]
			if Global.has_node(target):
				Global[target].call(start["method"])
			else:
				push_error("[SM] Global 里没有目标："+str(target))
				busy = false

func complete(id: String) -> void:
	var seg = segments.get(id, null)
	if not seg: return
	completed[id] = true
	for f in seg.get("on_complete", {}).get("set_flags", []):
		flags[f] = true
	for s in seg.get("on_complete", {}).get("emit_signals", []):
		on_signal(s)
	busy = false
	emit_signal("segment_completed", id)
