extends Node
#这个项目主要负责
#大学士进入房间的全流程演出

@export var crow_scene: PackedScene                      # 指向 res://sence/event/CrowPostman.tscn
@export var crow_marker_path: NodePath = ^"crow_pos"

var _spawned := false    # 以后可换成 Global.flag 做持久化

# --------- 新增：大学士卧室演出（进屋→Talk1→出屋） ---------
const MESTER_SCENE: PackedScene = preload("res://sence/people sence/mester.tscn")
@export var mester_spawn_path: NodePath = ^"mester_pos"  # 卧室门口 Marker
@export var talk1_timeline: String = "res://dialogic/timeline/mester_talk1.dtl"

var mester: CharacterBody2D = null
var _mester_started := false     # 防重复触发
var _mester_pending := false

func _ready():
	if _spawned: return
	var marker := get_node_or_null(crow_marker_path) as Node2D
	if crow_scene and marker:
		var crow := crow_scene.instantiate() as Node2D
		add_child(crow)
		# 方式1：直接改位置
		crow.global_position = marker.global_position
		# 方式2：若你用了 setter
		# if crow.has_method("set_spawn_pos"): crow.set_spawn_pos(marker.global_position)
	_spawned = true
	
	# 等待乌鸦演出完成后再启动大学士演出
	if not Global.bedroom_letter_flow_finished.is_connected(_on_bedroom_letter_done):
		Global.bedroom_letter_flow_finished.connect(_on_bedroom_letter_done)
	print("【player_bedroom】connected to Global.bedroom_letter_flow_finished")

func _on_bedroom_letter_done() -> void:
	if _mester_started or _mester_pending:
		return
	print("【player_bedroom】已完成乌鸦演出，等待三秒，即将播放大学士演出")
	
	_mester_pending = true
	await get_tree().create_timer(3.0).timeout
	_mester_pending = false
	print("【player_bedroom】三秒结束，开始大学士演出")
	
	# 稳妥：玩家已在树里再启动
	if not (SceneManager.player and SceneManager.player.is_inside_tree()):
		await SceneManager.player_ready

	_start_mester_cutscene()

func _deferred_start_mester() -> void:
	if SceneManager.player and SceneManager.player.is_inside_tree():
		_start_mester_cutscene()

func _on_player_ready() -> void:
	# 双保险：确保玩家已在树里
	if SceneManager.player and SceneManager.player.is_inside_tree():
		_start_mester_cutscene()

func _spawn_crow():
	if crow_scene == null:
		push_error("BedroomController: crow_scene 未设置")
		return
	var marker := get_node_or_null(crow_marker_path)
	if marker == null:
		push_error("BedroomController: 找不到 crow_pos")
		return

	var crow := crow_scene.instantiate() as Node2D
	add_child(crow)
	crow.set("window_marker_path", (marker as Node).get_path())
	# 可选：也可以 crow.set("dialog_timeline", &"crow_letter")
	
# --------- ② 新增：大学士卧室演出（进屋→Talk1→出屋） ---------
func _start_mester_cutscene() -> void:
	# 若这段流程已做过（或全局不该在这里触发），可在此加条件跳过
	if _mester_started:
		return
	_mester_started = true
	print("【player_bedroom】_start_mester_cutscene")

	# 1) 实例化大学士到卧室门口 mester_pos
	var marker := get_node_or_null(mester_spawn_path) as Marker2D
	if marker == null:
		push_error("[Bedroom] 未找到 mester_pos")
		return
	mester = MESTER_SCENE.instantiate()
	add_child(mester)
	(mester as Node2D).global_position = marker.global_position

	# 2) 冻结玩家并面向大学士（演出姿态更自然）
	if Global.player:
		await Global.player.freeze_for_cutscene(0.3)
		Global.player.face_to((mester as Node2D).global_position)

	# 3) 走“进屋两步”的路线：Mestercomeroute (1→2)
	var ok: bool = bool((mester as Node).call("start_route_by_container", "Mestercomeroute"))
	if ok:
		if not mester.is_connected("route_finished", Callable(self, "_on_mester_enter_done")):
			mester.connect("route_finished", Callable(self, "_on_mester_enter_done"))
	else:
		# 没配容器也不阻塞，直接进入对话
		_on_mester_enter_done()

func _on_mester_enter_done() -> void:
	# 4) 播放卧室对话1（锁玩家移动）
	print("【player_bedroom】到达入场终点，开始对话1")

	# ✅ 用 Guard 启动，拿到 layout；只会触发一次，避免重复
	var layout: Node = DialogicGuard.start_once_and_get_layout(talk1_timeline)
	if layout == null:
		push_error("【player_bedroom】❌ 忙碌中或启动失败：" + str(talk1_timeline))
		# 兜底：别让玩家卡死
		if Global.player and Global.player.has_method("set_movement_enabled"):
			Global.player.set_movement_enabled(true, true)
		return

	# ✅ 统一绑定场景里的对话气泡锚点（大学士、玩家、旁白/门口锚点等）
	BalloonBinder.bind_all(layout)
	print("【player_bedroom】✅ Guard+Balloon 对话1启动成功")

	# Dialogic 时间线末尾请发送 {"mester":"talk1_done"}，此处监听
	if not Dialogic.signal_event.is_connected(_on_dialogic_signal):
		Dialogic.signal_event.connect(_on_dialogic_signal)

func _on_dialogic_signal(payload) -> void:
	if typeof(payload) == TYPE_DICTIONARY and payload.has("mester"):
		if String(payload["mester"]) == "talk1_done":
			print("【player_bedroom】收到 talk1_done")
			_after_talk1()

func _after_talk1() -> void:
	# 5) 出屋两步：Mesterbackroute (-1→-2)，完成后删除
	if Global.player:
		Global.player.set_movement_enabled(true, true)  # 双保险放人

	# 断开“进屋完成”信号，避免重复
	if mester and mester.is_connected("route_finished", Callable(self, "_on_mester_enter_done")):
		mester.disconnect("route_finished", Callable(self, "_on_mester_enter_done"))

	# （可选）若你的 -2 在门外、回程会被卡门，可在此临时关闭碰撞：
	# var col := (mester as Node).get_node_or_null("CollisionShape2D")
	# if col: col.set_deferred("disabled", true)

	var ok: bool = bool((mester as Node).call("start_route_by_container", "Mesterbackroute"))
	if ok:
		if not mester.is_connected("route_finished", Callable(self, "_on_mester_exit_done")):
			mester.connect("route_finished", Callable(self, "_on_mester_exit_done"))
	else:
		_on_mester_exit_done()

	# （重要）这次只靠字典事件推进，所以这里可以安全地断开 Dialogic.signal_event，避免后续误触
	if Dialogic.signal_event.is_connected(_on_dialogic_signal):
		Dialogic.signal_event.disconnect(_on_dialogic_signal)

func _on_mester_exit_done() -> void:
	# 6) 删除大学士；打开“剧情期门锁”；设置全局旗标
	print("【player_bedroom】大学士已离开卧室，设置门锁与旗标")
	if is_instance_valid(mester):
		(mester as Node).queue_free()   # ✅ 直接删除（deferred）
		mester = null

	_set_cutscene_doors_locked(true)      # ✨让“走廊→书房门”受门槛控制
	Global.mester_phase = "to_study"      # ✨走廊控制器据此实例化并引导
	Global.mester_arrived = false
	
	print("【player_bedroom】_on_mester_exit_done() called")

func _set_cutscene_doors_locked(on: bool) -> void:
	# 把“卧室门、书房门”对应的交互节点加进 group: cutscene_doors
	var doors := get_tree().get_nodes_in_group("cutscene_doors")
	for d in doors:
		if d.has_variable("door_locked_for_cutscene"):
			d.door_locked_for_cutscene = on
