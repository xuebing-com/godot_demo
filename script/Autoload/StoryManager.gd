extends Node
#这个脚本是剧情管理器

signal segment_started(id: String)
signal segment_completed(id: String)
# StoryManager.gd（顶层/Autoload）
signal segment_done(id: String)   # 任意段落完成都会发这个

signal campfires_all_lit     # 四堆篝火都点亮（玩家3+伊莉丝1）→ 由导演 emit

var flags := {}               # 剧情旗标：某些条件是否已成立（true/false）
var completed := {}           # 已完成段
var busy: bool = false        # 全局剧情锁：同一时刻只跑一段，避免并行动画打架
var segments := {}            # 段配置表 {id: dict}

func _ready():
	print("【StoryManager】ready")
	# 把“自己发的内部信号”接回 on_signal，才能走 triggers: [{type: "signal"}]
	if not is_connected("campfires_all_lit", Callable(self, "_on_campfires_all_lit")):
		connect("campfires_all_lit", Callable(self, "_on_campfires_all_lit"))
	#以下是每段演出
	register_segments([
	# ① 三人对话（维持原状）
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

	# ② 艾伯特 & 士兵（维持原状）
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

	# ③ 奥莉 & 修女（维持原状）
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

	# ④ 篝火演出（改为紧接奥莉之后触发；原来用于F6测试的段现在用于正式流程）
	{
		"id": "courtyard_campfire_scene",
		"triggers": [{"type":"signal", "name":"courtyard_cameo_oli_done"}],
		"prereq":   [{"flag":"courtyard_cameo_oli_done"}, {"flag_not":"courtyard_campfire_scene_done"}],
		"start":    {"type":"director_by_group", "group":"CampfireDirector", "method":"start"},
		"on_complete": {
			"set_flags": ["courtyard_campfire_scene_done"],
			"emit_signals": ["courtyard_campfire_scene_done"]
		},
		"once": true
	},

	# ⑤ 多人汇合（我们这段新导演，包含：2s后出现箭头+终点信标→玩家到点→后续S2…S5）
	#    触发方式：等到四堆都点亮时，由导演 emit StoryManager.campfires_all_lit
	{
		"id": "courtyard_meetup",
		"triggers": [{"type":"signal", "name":"campfires_all_lit"}],
		"prereq": [
			{"flag":"courtyard_campfire_scene_done"},     # 保证在“篝火演出”之后
			{"flag_not":"courtyard_meetup_done"}
		],
		"start":    {"type":"director_by_group", "group":"CourtyardMeetupDirector", "method":"start"},
		"on_complete": {
			"set_flags":   ["courtyard_meetup_done"],
			"emit_signals":["courtyard_meetup_done"]
		},
		"once": true
	},

	# ⑥ 卡里奥命令取酒（改为等“多人汇合”完成后再触发）
	{
		"id": "kaliao_order_wine",
		"triggers": [{"type":"signal", "name":"courtyard_meetup_done"}],
		"prereq":   [{"flag":"courtyard_meetup_done"}, {"flag_not":"kaliao_order_wine_done"}],
		"start":    {"type":"call_global", "target":"kaliao", "method":"try_start_order_wine"},
		"on_complete": {
			"set_flags": ["kaliao_order_wine_done"]
		},
		"once": true
	},
	
		# ⑦ 去厨房取酒 + 尸体
	{
		"id": "kitchen_wine_meet",
		"triggers": [
			#{"type":"scene_loaded", "scene":"res://sence/kitchen.tscn"}
		],
		"prereq": [
			{"flag":"kaliao_order_wine_done"},           # 一定是卡里奥已经下过命令
			{"flag_not":"kitchen_wine_meet_done"}
		],
		"start": {
			"type": "director_by_group",
			"group": "KitchenWineDirector",              # 你等会儿在 kitchen 场景里加一个导演节点挂这个 group
			"method": "start"
		},
		"on_complete": {
			"set_flags": ["kitchen_wine_meet_done"],
			"emit_signals": ["kitchen_wine_meet_done"]
		},
		"once": true
	},

	# ⑧ 伊莉丝对话 + 大厅多人对话
	{
		"id": "yilisi_talk_people",
		# 玩家驱动：不再使用自动 trigger
		"triggers": [
			#{"type":"scene_loaded", "scene":"res://sence/World.tscn"}
		],
		"prereq": [
			{"flag":"kitchen_wine_meet_done"},
			{"flag_not":"yilisi_talk_people_done"}
		],
		"start": {
			"type":"director_by_group",
			"group":"YilisiWorldDirector",                 # 新建一个导演脚本统一管“伊莉丝+大厅多人对话”
			"method":"start"
		},
		"on_complete": {
			"set_flags": ["yilisi_talk_people_done"],
			"emit_signals": ["yilisi_talk_people_done"]
		},
		"once": true
	},
#
	# ⑨ 找到隐藏的信 + 首次收起信 → 卡里奥夺信
	{
		"id": "find_letter_kaliao_letter",
		"triggers": [
			#{"type":"signal", "name":"yilisi_talk_people_done"}
		],
		"prereq": [
			{"flag":"yilisi_talk_people_done"},
			{"flag_not":"find_letter_kaliao_letter_done"}
		],
		"start": {
			"type":"director_by_group",
			"group":"LetterDirector",                    # 你可以在 World 里放一个导演节点来整合 InteractableLetter + Kaliao
			"method":"start"
		},
		"on_complete": {
			"set_flags": ["find_letter_kaliao_letter_done"],
			"emit_signals": ["find_letter_kaliao_letter_done"]
		},
		"once": true
	},
#
	# ⑩ 选择操作（弹出选择 UI + 监听选择入口）
	{
		"id": "choice_in_world",
		"triggers": [
			# 由上一段“信件+夺信”演出的 on_complete emit 的信号
			{"type":"signal", "name":"find_letter_kaliao_letter_done"}
		],
		"prereq": [
			{"flag":"find_letter_kaliao_letter_done"},
			{"flag_not":"choice_in_world_done"}
		],
		"start": {
			"type":"director_by_group",
			"group":"ChoiceDirector",              # world.gd 所在节点
			"method":"start_choice_stage"          # 我们马上在 world.gd 里加
		},
		"on_complete": {
			"set_flags": ["choice_in_world_done"]
			# 暂时不分世界线，等以后拆 ⑪ / ⑫ 再加 emit_signals
		},
		"once": true
	},
	
	# ⑪ 回座位路线（世界线 A）
	# ⑪A 回座位前半（return1 + 导航 + 到信标）
	{
		"id": "choice_return_seat_prelude",
		"triggers": [
			{"type":"signal", "name":"choice_return"}    # 你在 World.gd 里根据选择 emit 这个信号
		],
		"prereq": [
			{"flag":"choice_in_world_done"},
			{"flag_not":"choice_return_seat_prelude_done"}
		],
		"start": {
			"type":"director_by_group",
			"group":"ReturnPreludeDirector",                # return_show.gd 对应的导演组
			"method":"start"
		},
		"on_complete": {
			"set_flags": ["choice_return_seat_prelude_done"],
			"emit_signals": ["return_prelude_done"]
		},
		"once": true
	},
	
	# ⑪B 回座位后半（return2 镜头+对话+分支）
	{
		"id": "choice_return_seat_show",
		"triggers": [
			{"type":"signal","name":"return_prelude_done"}
		],
		"prereq": [
			{"flag":"choice_return_seat_prelude_done"},
			{"flag_not":"choice_return_seat_done"}
		],
		"start": {
			"type":"director_by_group",
			"group":"ReturnShowDirector",
			"method":"start"  # 我会在 return_show.gd 里加一个 start() -> start_show()
		},
		"on_complete": {
			"set_flags":["choice_return_seat_done"],
			"emit_signals":["choice_return_seat_done"]
		},
		"once": true
	},
#
	## ⑫ 跟随去地下室路线（世界线 B）

	# ⑫A 地下室入场镜头（spawn 神秘人 + 镜头演出 + arm 触发区）
	{
	  "id": "choice_follow_basement_intro",
	  "triggers": [
		{"type":"scene_loaded", "scene":"res://sence/basement.tscn"}
	  ],
	  "prereq": [
		{"flag":"choice_in_world_done"},
		{"flag":"choice_follow_selected"},
		{"flag_not":"choice_follow_basement_intro_done"}
	  ],
	  "start": {
		"type":"director_by_group",
		"group":"BasementIntroDirector",
		"method":"start"
	  },
	  "on_complete": {
		"set_flags": ["choice_follow_basement_intro_done"],
		"emit_signals": ["follow_basement_intro_done"]
	  },
	  "once": true
	},


	# ⑫B 进入选择区（只负责 arm），真正触发在 Area2D body_entered
	{
	  "id": "choice_follow_basement_choice",
	  "triggers": [
		{"type":"signal", "name":"follow_basement_intro_done"}
	  ],
	  "prereq": [
		{"flag":"choice_follow_basement_intro_done"},
		{"flag_not":"choice_follow_basement_choice_done"}
	  ],
	  "start": {
		"type":"director_by_group",
		"group":"FollowChoiceDirector",
		"method":"start"
	  },
	  "on_complete": {
		"set_flags": ["choice_follow_basement_choice_done"],
		"emit_signals": ["choice_follow_basement_done"]
	  },
	  "once": true
	}

])


# 注册剧情段
func register_segments(list: Array) -> void:
	for seg in list:
		segments[seg["id"]] = seg

#小转发函数？		
func _on_campfires_all_lit() -> void:
	print("【StoryManager】(self) caught signal: campfires_all_lit")
	on_signal("campfires_all_lit")

# 外部入口：场景加载
func on_scene_loaded(path: String) -> void:
	print("【StoryManager】on_scene_loaded:", path)
	for seg in segments.values():
		for t in seg.get("triggers",[]):
			if t.get("type") == "scene_loaded" and t.get("scene") == path:
				print("【StoryManager】 触发候选:", seg["id"])
				_try_start(seg)

# 外部入口：剧情信号
func on_signal(_name: String) -> void:
	print("【StoryManager】on_signal ->", _name)
	for seg in segments.values():
		for t in seg.get("triggers",[]):
			if t.get("type") == "signal" and t.get("name") == _name:
				_try_start(seg)

# 尝试启动一段剧情（内部用）
func _try_start(seg: Dictionary) -> bool:
	if busy:
		return false
	if seg.get("once", false) and completed.has(seg["id"]):
		return false

	# 前置校验（flag / flag_not）
	for p in seg.get("prereq", []):
		if p.has("flag") and not flags.get(p["flag"], false):
			return false
		if p.has("flag_not") and flags.get(p["flag_not"], false):
			return false

	_start_segment(seg)
	return true
	
# 对外：按 id 触发一次“尝试启动”
func try_start(id: String) -> bool:
	var seg = segments.get(id)
	if seg == null:
		push_warning("[StoryManager] try_start: unknown id '" + id + "'")
		return false
	var ok := _try_start(seg)
	if ok:
		print("[StoryManager] try_start OK:", id)
	else:
		print("[StoryManager] try_start blocked:", id, " (busy/prereq/once)")
	return ok

# 记录每个段的重试次数
var _retry_count := {}    # { seg_id: int }

func _start_segment(seg: Dictionary) -> void:
	var seg_id := String(seg["id"])
	var start = seg["start"]

	match start["type"]:
		"director_by_group":
			var group := String(start["group"])
			var method := String(start["method"])

			var arr := get_tree().get_nodes_in_group(group)
			print("【StoryManager】 找导演组", group, " 数量=", arr.size())

			if arr.size() > 0:
				_retry_count.erase(seg_id)#命中就清理计数
				# 真正找到导演 → 此时才置 busy=true，并调用
				busy = true
				emit_signal("segment_started", seg_id)
				print("【StoryManager】 开始段:", seg_id, " start=", start)
				arr[0].call_deferred(method)   # 用 deferred，避免同帧栈嵌套
				return

			# 找不到：做延迟重试（最多 5 次）
			var cnt := int(_retry_count.get(seg_id, 0))
			if cnt < 5:
				_retry_count[seg_id] = cnt + 1
				print("【StoryManager】导演组未就绪，%.1fs 后重试(%d/5): %s" % [0.1, cnt+1, seg_id])
				_retry_start_by_group(seg_id, 0.1)
			else:
				push_error("[SM] director_by_group: group '%s' not found after 5 retries for seg '%s'." % [group, seg_id])
				_retry_count.erase(seg_id)
			# 注意：未真正启动前不置 busy，保持可响应其它段
			return

		"call_global":
			var prop: StringName = start["target"]
			var tgt: Object = Global.get(prop)
			if tgt != null:
				var method := String(start["method"])
				if tgt.has_method(method):
					busy = true
					emit_signal("segment_started", seg_id)
					print("【StoryManager】 开始段:", seg_id, " start=", start)
					print("【StoryManager】call_global ->", prop, ".", method)
					tgt.call(method)
				else:
					push_error("[SM] Global.%s 没有方法 %s" % [String(prop), method])
			else:
				push_error("[SM] Global.%s 为 null 或不存在" % String(prop))
				
func _retry_start_by_group(seg_id: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	var seg = segments.get(seg_id)
	if seg == null:
		return  # 段已被删除

	var start = seg["start"]
	var group := String(start["group"])
	var method := String(start["method"])

	var arr := get_tree().get_nodes_in_group(group)
	print("【StoryManager】(retry) 找导演组", group, " 数量=", arr.size())

	if arr.size() > 0:
		# 命中 → 置 busy 并启动，清空重试计数
		busy = true
		emit_signal("segment_started", seg_id)
		print("【StoryManager】(retry) 开始段:", seg_id)
		arr[0].call_deferred(method)
		_retry_count.erase(seg_id)
	else:
		# 继续累积，超限由 _start_segment 首次调用时判断
		var cnt := int(_retry_count.get(seg_id, 0))
		if cnt < 5:
			_retry_count[seg_id] = cnt + 1
			print("【StoryManager】导演组仍未就绪，%.1fs 后再试(%d/5): %s" % [0.1, cnt+1, seg_id])
			_retry_start_by_group(seg_id, 0.1)
		else:
			push_error("[SM] director_by_group: group '%s' not found after 5 retries for seg '%s'." % [group, seg_id])
			_retry_count.erase(seg_id)

func complete(id: String) -> void:
	var seg = segments.get(id, null)
	if not seg:
		return

	completed[id] = true

	# 先落标记
	for f in seg.get("on_complete", {}).get("set_flags", []):
		flags[f] = true

	# ✅ 解锁
	busy = false

	# 再发通用完成信号（此时 flags 已就位）
	emit_signal("segment_done", id)

	# 异步触发后续段（避免同帧递归/被 busy 拦）
	for s in seg.get("on_complete", {}).get("emit_signals", []):
		print("【StoryManager】complete:", id, " emit ->", s)
		call_deferred("on_signal", s)

	emit_signal("segment_completed", id)
	
#把信号落成一个flag，（例子：玩家选择跟随他的信号，在注册里落成flag）
func set_flag(flag_name: String, value: bool = true) -> void:
	flags[flag_name] = value
	print("【StoryManager】set_flag:", flag_name, "=", value)

