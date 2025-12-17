extends Node2D
# return_show1.gd：回座位前半段导演（⑪A）
# - 由SM的⑪A调用 start()
# - 播放 return1（Guard+Balloon）
# - 监听 return1_nav_start → 开导航
# - 玩家到达信标 → 关闭导航
# - 上报⑪A完成：StoryManager.on_signal("return_prelude_done") + StoryManager.complete(segment_id)
# - （可选兜底）可直接调用 return_show.gd（后半段）start_show()

@export var story_manager_path: NodePath
@export var segment_id: StringName = &"choice_return_seat_prelude"

@export var delay_before_dialog: float = 1.0
@export var return1_timeline_key: String = "return1" # DialogicGuard用的key/路径（你统一）

@export var target_marker_path: NodePath
@export var nav_arrow_scene: PackedScene
@export var target_beacon_scene: PackedScene
@export var ui_root_path: NodePath
@export var player_path: NodePath

# 后半段导演（return_show.gd）引用：可选
@export var return_show2_path: NodePath

var ui_root: Node = null
var nav_arrow: TextureRect = null
var beacon: Node2D = null
var target_marker: Node2D = null
var player: Node2D = null
var return_show2: Node = null

var _running: bool = false
var _return1_active: bool = false   # ✅ 只在本段启动 return1 后，才响应 timeline_ended/信号

func _ready() -> void:
	add_to_group("ReturnPreludeDirector")

	# --- 引用 ---
	target_marker = get_node_or_null(target_marker_path) as Node2D
	player = (get_node_or_null(player_path) as Node2D) if player_path != NodePath() else Global.player

	ui_root = get_node_or_null(ui_root_path)
	if ui_root == null:
		ui_root = get_tree().current_scene.get_node_or_null("UIRoot")

	if return_show2_path != NodePath():
		return_show2 = get_node_or_null(return_show2_path)

	# --- Dialogic 全局信号监听（注意：我们自己做 _return1_active 过滤）---
	if Dialogic.has_signal("signal_event") and not Dialogic.is_connected("signal_event", Callable(self, "_on_dialogic_signal")):
		Dialogic.connect("signal_event", Callable(self, "_on_dialogic_signal"))
	if Dialogic.has_signal("timeline_ended") and not Dialogic.is_connected("timeline_ended", Callable(self, "_on_timeline_ended")):
		Dialogic.connect("timeline_ended", Callable(self, "_on_timeline_ended"))

# 由SM调用
func start() -> void:
	if _running:
		return
	_running = true
	await _start_return_flow()

func _start_return_flow() -> void:
	_return1_active = false
	_teardown_nav() # 防守：避免残留

	_lock_player("return_show1:start_delay")
	await get_tree().create_timer(delay_before_dialog).timeout
	_lock_player("return_show1:before_dialog")

	# --- 开 return1 对话（Guard+Balloon）---
	var layout: Node = null
	if "start_once_and_get_layout" in DialogicGuard:
		layout = DialogicGuard.start_once_and_get_layout(return1_timeline_key)
	else:
		var ok := DialogicGuard.start_once(return1_timeline_key)
		if ok:
			layout = get_tree().get_first_node_in_group("dialogic_layout")

	if layout == null:
		push_warning("【return_show1】❌ return1 启动失败：" + str(return1_timeline_key))
		_unlock_player("return_show1:dialog_failed")
		_running = false
		return

	_return1_active = true
	BalloonBinder.bind_all(layout)
	print("【return_show1】✅ return1 启动 + Balloon 绑定完成")
	
	TaskBus.emit_event(&"FIND_SOUND") # 任务系统更新：寻找声音来源

func _on_dialogic_signal(arg: Variant) -> void:
	if not _return1_active:
		return
	var event_name := _parse_dialogic_name(arg)
	if event_name == "return1_nav_start":
		_activate_nav()

func _on_timeline_ended(_maybe: Variant = null) -> void:
	# ✅ return1 结束兜底：允许走动 + 开导航
	# 注意：timeline_ended 是全局的，所以必须 _return1_active 才能响应
	if not _return1_active:
		return

	_return1_active = false
	_unlock_player("return_show1:return1_ended")
	_activate_nav()

func _activate_nav() -> void:
	if not is_instance_valid(player) or not is_instance_valid(target_marker):
		push_warning("【return_show1】player/target_marker 无效，检查导出引用")
		return

	# --- 信标 ---
	if target_beacon_scene and beacon == null:
		beacon = target_beacon_scene.instantiate()
		get_tree().current_scene.add_child(beacon)
		beacon.global_position = target_marker.global_position
		beacon.connect("target_screen_visible", Callable(self, "_on_target_screen_visible"))
		beacon.connect("reached", Callable(self, "_on_beacon_reached"))

	# --- 箭头 ---
	if nav_arrow_scene and nav_arrow == null:
		if ui_root == null:
			push_error("【return_show1】UIRoot 为空，请检查 ui_root_path")
			return

		var inst := nav_arrow_scene.instantiate()
		ui_root.add_child(inst)

		if inst is TextureRect:
			nav_arrow = inst as TextureRect
		else:
			nav_arrow = inst.get_node_or_null("Arrow") as TextureRect

		if nav_arrow == null:
			push_error("【return_show1】NavArrow 根不是 TextureRect 且找不到 Arrow(TextureRect)")
			return

		if nav_arrow.texture:
			nav_arrow.custom_minimum_size = nav_arrow.texture.get_size()
			nav_arrow.set_size(nav_arrow.texture.get_size())
		nav_arrow.pivot_offset = nav_arrow.size * 0.5
		nav_arrow.visible = true

		nav_arrow.call("setup", player, beacon)

	# 开启箭头
	if nav_arrow:
		nav_arrow.call("set_target_on_screen", false)
		nav_arrow.call("set_active", true)

func _on_target_screen_visible(v: bool) -> void:
	if nav_arrow:
		nav_arrow.call("set_target_on_screen", v)

func _on_beacon_reached() -> void:
	_teardown_nav()
	
	TaskBus.emit_event(&"CHOICE")  # ✅ 进入选择页

	# ✅ 先发“用于触发⑪B”的剧情信号，再 complete ⑪A
	_sm_on_signal("return_prelude_done")
	_sm_complete(String(segment_id))

	# （可选兜底）如果⑪B还没接好，允许直接调用后半段
	if return_show2 and return_show2.has_method("start_show"):
		return_show2.call("start_show")

	_running = false

func _teardown_nav() -> void:
	if nav_arrow:
		nav_arrow.call("set_active", false)
		nav_arrow.visible = false
		nav_arrow.queue_free()
		nav_arrow = null
	if beacon and beacon.is_inside_tree():
		beacon.queue_free()
		beacon = null

# ---------- 小工具 ----------
func _parse_dialogic_name(arg: Variant) -> String:
	match typeof(arg):
		TYPE_STRING, TYPE_STRING_NAME:
			return str(arg)
		TYPE_DICTIONARY:
			var d := arg as Dictionary
			if d.has("name"): return str(d["name"])
			if d.has("signal_name"): return str(d["signal_name"])
			if d.has("id"): return str(d["id"])
			if d.has("event"): return str(d["event"])
			return ""
		TYPE_ARRAY:
			var a := arg as Array
			return str(a[0]) if a.size() > 0 else ""
		_:
			return str(arg)

func _lock_player(tag: String) -> void:
	if is_instance_valid(Global.player) and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false)
		print("【return_show1】锁玩家 ←", tag)

func _unlock_player(tag: String) -> void:
	if is_instance_valid(Global.player) and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(true)
		print("【return_show1】解玩家 ←", tag)

# ---------- StoryManager 桥接：对齐 SM.txt ----------
func _get_story_manager() -> Node:
	if story_manager_path != NodePath():
		return get_node_or_null(story_manager_path)
	return get_node_or_null("/root/StoryManager")

func _sm_on_signal(sig_name: String) -> void:
	var sm := _get_story_manager()
	if sm == null:
		push_warning("【return_show1】找不到 StoryManager，无法 on_signal：" + sig_name)
		return
	if sm.has_method("on_signal"):
		sm.call("on_signal", sig_name)
		print("【return_show1】StoryManager.on_signal →", sig_name)
	else:
		push_warning("【return_show1】StoryManager 没有 on_signal()，请对齐实现")

func _sm_complete(seg: String) -> void:
	var sm := _get_story_manager()
	if sm == null:
		push_warning("【return_show1】找不到 StoryManager，无法 complete：" + seg)
		return
	if sm.has_method("complete"):
		sm.call("complete", seg)
		print("【return_show1】StoryManager.complete →", seg)
	else:
		push_warning("【return_show1】StoryManager 没有 complete()，请对齐实现")
