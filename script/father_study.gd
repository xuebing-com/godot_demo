extends Node
#这个脚本主要负责：父亲书房的全流程演出，直到玩家选择去王都/去灰寒

#这里是实例化大学士的方法
const MESTER_SCENE: PackedScene = preload("res://sence/people sence/mester.tscn")
@export var mester_marker_path: NodePath = ^"mester_pos"   # 可在面板改路径
var mester: CharacterBody2D = null

#这里是实例化父亲的方法。对话、心声、选择
const FATHER_SCENE: PackedScene = preload("res://sence/people sence/father.tscn")
@export var father_marker_path: NodePath = ^"father_pos"   # 父亲实例化点（如无可留空）
@export var father_talk_timeline: String = "res://dialogic/timeline/father_talk1.dtl"
@export var monologue_timeline: String   = "res://dialogic/timeline/father_talk2.dtl"

# 书房专用选择 UI 的绝对路径（全局 UIRoot 下的这份副本）
@export var choice_ui_absolute_path: NodePath = "/root/UiRoot/choice_on_fatherstudy"

var _dlg_connected := false

func _ready() -> void:
	# 只在“去书房”阶段才实例化大学士
	if Global.mester_phase != "to_study":
		_start_father_flow_only()
		return

	# 等一帧，确保本场景节点都挂好
	await get_tree().process_frame

	# 找 marker（更稳：用 get_node_or_null）
	var marker := get_node_or_null(mester_marker_path) as Marker2D
	if marker == null:
		push_error("[FatherStudy] 找不到 marker: %s" % String(mester_marker_path))
	else:

		# 实例化大学士并挂到“真正的当前场景”下；若拿不到则退回挂到自己
		mester = MESTER_SCENE.instantiate()
		var parent = SceneManager.current_scene if (typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene) else self
		parent.add_child(mester)

		# 放到 marker 位置并朝下
		(mester as Node).call("spawn_at", marker.global_position, true)
	
	# （可选）如果你要把“父亲”也实例化到 father_pos：
	_spawn_father_if_marker_ok()

	# 关闭剧情门锁 & 推进阶段
	_set_cutscene_doors_locked(false)
	Global.mester_phase = "at_study"   # 或根据后续需求设为 "" 等
	print("【father_study】 Mester spawned at ", marker.global_position)
	
	# ===== 进入书房 2 秒后 → 播放父亲对话（锁移动） =====
	await get_tree().create_timer(2.0).timeout
	_start_father_talk_locked()
	

# ------ 如果不是 to_study 阶段，只跑父亲对话/心声/选择，不处理 mester ------
func _start_father_flow_only() -> void:
	await get_tree().process_frame
	_spawn_father_if_marker_ok()
	await get_tree().create_timer(2.0).timeout
	_start_father_talk_locked()

# ----------------- 父亲对话 → 心声 → 选择（统一由书房控制） -----------------
func _start_father_talk_locked() -> void:
	if Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false, true)
	
	# ✅ Guard 启动 + 拿 layout
	var layout: Node = DialogicGuard.start_once_and_get_layout(father_talk_timeline)
	if layout == null:
		push_error("[FatherStudy] 启动父亲对话失败或忙碌中：" + str(father_talk_timeline))
		# 启动失败要把玩家还权
		if Global.player and Global.player.has_method("set_movement_enabled"):
			Global.player.set_movement_enabled(true, true)
		return

	# ✅ 绑定所有气泡锚点
	BalloonBinder.bind_all(layout)

	# 监听一次字典事件（father_talk_done / monologue_done）
	if not _dlg_connected:
		_dlg_connected = true
		if not Dialogic.signal_event.is_connected(_on_dialogic_signal):
			Dialogic.signal_event.connect(_on_dialogic_signal)

func _on_dialogic_signal(payload) -> void:
	if typeof(payload) != TYPE_DICTIONARY:
		return
	var tag := String(payload.get("scene",""))

	if tag == "father_talk_done":
		# 父亲对话结束 → 立刻放开玩家移动
		if Global.player and Global.player.has_method("set_movement_enabled"):
			Global.player.set_movement_enabled(true, true)
		# 3 秒后播放玩家心声（不锁移动）
		_play_monologue_after(3.0)

	elif tag == "monologue_done":
		# 玩家心声结束 → 立刻弹出选择（UI 将在显示时冻结、隐藏时解冻玩家）
		_show_choice_ui()
		# 这趟用完断开监听，避免后续误触
		if Dialogic.signal_event.is_connected(_on_dialogic_signal):
			Dialogic.signal_event.disconnect(_on_dialogic_signal)
		_dlg_connected = false

func _play_monologue_after(delay_s: float) -> void:
	await get_tree().create_timer(delay_s).timeout
	if not is_inside_tree():
		return
		
	# ✅ Guard 启动 + 拿 layout（心声不锁移动）
	var layout: Node = DialogicGuard.start_once_and_get_layout(monologue_timeline)
	if layout == null:
		push_error("[FatherStudy] 启动心声失败或忙碌中：" + str(monologue_timeline))
		return

	# ✅ 绑定所有气泡锚点
	BalloonBinder.bind_all(layout)
	# 监听仍然有效，由 _on_dialogic_signal 处理 "monologue_done"

# ----------------- 选择 UI：书房“副本” -----------------
func _show_choice_ui() -> void:
	var ui := _get_choice_ui_node()
	if ui:
		if not ui.choice_selected.is_connected(_on_choice_selected):
			ui.choice_selected.connect(_on_choice_selected, Object.CONNECT_ONE_SHOT)
		ui.show_choice()
		print("【father_study】找到选择节点")
	else:
		push_warning("【father_study】未找到 choice_on_fatherstudy UI")

func _on_choice_selected(option: String) -> void:
	# option: "capital" | "border"（我们在 UI 脚本里已发这两个字符串）
	Global.main_choice = option
	Global.story_phase = "branch_choice"
	# TODO: 这里留接口给后续（开门/发任务/跳转等）

func _get_choice_ui_node() -> Node:
	return get_node_or_null(choice_ui_absolute_path)

# ----------------- 可选：实例化父亲到 father_pos -----------------
func _spawn_father_if_marker_ok() -> void:
	var f_marker := get_node_or_null(father_marker_path) as Marker2D
	if f_marker == null or FATHER_SCENE == null:
		return
	var father := FATHER_SCENE.instantiate() as Node2D
	var parent := SceneManager.current_scene if (typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene) else self
	parent.add_child(father)
	father.global_position = f_marker.global_position
	if father.has_method("spawn_at"):
		father.call("spawn_at", f_marker.global_position, true)

func _set_cutscene_doors_locked(on: bool) -> void:
	var doors := get_tree().get_nodes_in_group("cutscene_doors")
	for d in doors:
		if d.has_variable("door_locked_for_cutscene"):
			d.door_locked_for_cutscene = on
