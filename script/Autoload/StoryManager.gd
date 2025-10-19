extends Node
#这个脚本是剧情管理器

signal segment_started(id: String)
signal segment_completed(id: String)
# StoryManager.gd（顶层/Autoload）
signal segment_done(id: String)   # 任意段落完成都会发这个

var flags := {}               # 剧情旗标
var completed := {}           # 已完成段
var busy: bool = false        # 全局剧情锁
var segments := {}            # 段配置表 {id: dict}

func _ready():
	print("【StoryManager】ready")
	# 注册两段剧情
	register_segments([
	# ① 三人对话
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

	# ② 艾伯特 & 士兵（静止几秒）
	{
		"id": "courtyard_cameo_albert",
		"triggers": [{"type":"signal", "name":"three_dialogic_done"}],
		"prereq":   [{"flag":"three_dialogic_done"}, {"flag_not":"courtyard_cameo_albert_done"}],
		"start":    {"type":"director_by_group", "group":"CameoAlbertDirector", "method":"start"},
		"on_complete": {
			"set_flags": ["courtyard_cameo_albert_done"],
			"emit_signals": ["courtyard_cameo_albert_done"]
		},
		"once": true
	},

	# ③ 奥莉 & 修女（按路点走）
	{
		"id": "courtyard_cameo_oli",
		"triggers": [{"type":"signal", "name":"courtyard_cameo_albert_done"}],
		"prereq":   [{"flag":"courtyard_cameo_albert_done"}, {"flag_not":"courtyard_cameo_oli_done"}],
		"start":    {"type":"director_by_group", "group":"CameoOliDirector", "method":"start"},
		"on_complete": {
			"set_flags": ["courtyard_cameo_oli_done"],
			"emit_signals": ["courtyard_cameo_oli_done"]
		},
		"once": true
	},

	# ④ 卡里奥命令取酒（**只**等待 ③ 完成）
	{
		"id": "kaliao_order_wine",
		"triggers": [{"type":"signal", "name":"courtyard_cameo_oli_done"}],
		"prereq":   [{"flag":"courtyard_cameo_oli_done"}, {"flag_not":"kaliao_order_wine_done"}],
		"start":    {"type":"call_global", "target":"kaliao", "method":"try_start_order_wine"},
		"on_complete": {
			"set_flags": ["kaliao_order_wine_done"]
		},
		"once": true
	},
	{
	"id": "courtyard_campfire_scene",              # ← 这就是 F6 要用的 segment_id
	"triggers": [],                                # 调试时 F6 直接启动，不用触发器
	"prereq":   [],                                # 没有前置
	"start":    {"type":"director_by_group", "group":"CampfireDirector", "method":"start"},
	"on_complete": {
		"set_flags": ["courtyard_campfire_scene_done"],
		"emit_signals": ["courtyard_campfire_scene_done"]
	},
	"once": false                                  # 调试期可以反复启动；正式可设 true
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
			var prop: StringName = start["target"]
			var tgt: Object = Global.get(prop)   # 显式类型

			if tgt != null:
				var method := String(start["method"])
				if tgt.has_method(method):
					print("【StoryManager】call_global ->", prop, ".", method)
					tgt.call(method)
				else:
					push_error("[SM] Global.%s 没有方法 %s" % [String(prop), method])
					busy = false
			else:
				push_error("[SM] Global.%s 为 null 或不存在" % String(prop))
				busy = false

func complete(id: String) -> void:
	# 1) 置 flag（你已有）
	# 2) 执行 on_complete 的 set_flags / 其它操作（你已有）
	# 3) 统一发通用信号
	emit_signal("segment_done", id)

	# 如果你仍想支持 JSON 里的 per-segment emit_signals，可以保留那套；
	# 但 Godot 要求这些信号必须事先声明，这里就不再依赖它了。
	var seg = segments.get(id, null)
	if not seg: return

	completed[id] = true

	# 先落标记
	for f in seg.get("on_complete", {}).get("set_flags", []):
		flags[f] = true

	# ✅ 先解锁
	busy = false

	# 再异步触发后续段（避免被 busy 拦截 & 避免同帧递归）
	for s in seg.get("on_complete", {}).get("emit_signals", []):
		print("【StoryManager】complete:", id, " emit ->", s)
		call_deferred("on_signal", s)
		# 也可以：await get_tree().process_frame; on_signal(s)

	emit_signal("segment_completed", id)

