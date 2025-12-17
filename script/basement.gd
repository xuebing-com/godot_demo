extends Node2D
#这个脚本主要负责：玩家一进入地下室的相机演出，最后回到玩家身上
# ⑫A：地下室入场镜头导演（由 SM 调用 start()）
# - 生成神秘人
# - 镜头演出：take over → hold → pan back → release
# - 演出结束后 arm follow_choice 区域
# - complete 本段，让 SM emit follow_basement_intro_done

# —— 在编辑器里把这两个导出字段拖到各自的 Marker2D —— 
@export var mysteryman_marker: NodePath   # 指向地下室里的 Mysteryman_pos（Marker2D）
@export var camera_focus_marker: NodePath # 指向地下室里的 camera_pos（Marker2D）
@export var delay_before_cut := 1.0       # 进入后等待 1 秒再切镜头
@export var hold_on_focus := 1.0          # 停在两人/镜头点上 1 秒
@export var pan_back_duration := 1.0      # 平移回玩家耗时 1 秒

@export var story_manager_path: NodePath
@export var segment_id: StringName = &"choice_follow_basement_intro"

@export var follow_area_path: NodePath          # Area2D: follow_choice（建议你拖）
var _running := false


func _ready() -> void:
	add_to_group("BasementIntroDirector")#导演脚本


func start() -> void:
	if _running: return
	_running = true
	await _run_intro()
	_running = false
	
func _run_intro() -> void:
	# 1) 找 marker（兜底）
	var m := _get_marker(mysteryman_marker, "Mysteryman_pos")
	if m == null:
		push_error("【basement】❌ 找不到 Mysteryman_pos")
		return

	# 2) spawn 神秘人
	var smgr := get_tree().get_root().get_node_or_null("SceneManager")
	if smgr == null:
		push_error("【basement】❌ /root 下未找到 SceneManager Autoload")
	else:
		print("【basement】 call _spawn_mysteryman @", m.global_position, " parent=", m.get_parent().name)
		smgr.call("_spawn_mysteryman", m.global_position, m.get_parent())
		print("【basement】spawn 调用已发出 ✅")

	# 3) 延迟后开始镜头
	await get_tree().create_timer(delay_before_cut).timeout

	var player := _get_player()
	if player and player.has_method("set_movement_enabled"):
		player.set_movement_enabled(false)

	# 4) 切全局相机到 camera_pos（没就对准玩家）
	var cam_marker := _get_marker(camera_focus_marker, "camera_pos")
	if cam_marker:
		DialogCameraScene.take_over_and_jump(cam_marker)
	elif player:
		DialogCameraScene.take_over_and_jump(player)
	else:
		push_warning("【basement】找不到 camera_pos 与 player，无法切镜头")

	# 5) 停留
	await get_tree().create_timer(hold_on_focus).timeout

	# 6) 平移回玩家并释放
	await DialogCameraScene.pan_back_and_release(pan_back_duration)

	# 7) 恢复移动
	if player and player.has_method("set_movement_enabled"):
		player.set_movement_enabled(true)

	# 8) arm 地下室触发区（避免镜头中提前触发）
	var area := get_node_or_null(follow_area_path)
	if area == null:
		area = get_node_or_null("follow_choice") # 兜底：按节点名
	if area and area.has_method("arm"):
		area.arm()
		print("【basement】follow_choice 已 arm ✅")
	else:
		push_warning("【basement】找不到 follow_choice Area2D 或没有 arm()")
		
	#TaskBus.emit_event(&"CHOICE", {})

	# 9) complete 本段（由 SM 的 on_complete emit follow_basement_intro_done）
	_sm_complete(String(segment_id))

# ---- 小工具 ----
func _get_marker(path: NodePath, fallback_name: String) -> Node2D:
	var n := (get_node_or_null(path) as Node2D) if path != NodePath() else null
	if n: return n
	if has_node(fallback_name):
		print("【basement】fallback: found ", fallback_name, " by name")
		return get_node(fallback_name) as Node2D
	var f := find_child(fallback_name, true, false) as Node2D
	if f:
		print("【basement】fallback: find_child found ", fallback_name)
	return f

func _get_player() -> Node2D:
	if is_instance_valid(Global.player):
		return Global.player
	var list := get_tree().get_nodes_in_group("player")
	return list[0] as Node2D if list.size() > 0 else null

func _get_story_manager() -> Node:
	if story_manager_path != NodePath():
		return get_node_or_null(story_manager_path)
	return get_node_or_null("/root/StoryManager")

func _sm_complete(seg: String) -> void:
	var sm := _get_story_manager()
	if sm and sm.has_method("complete"):
		sm.call("complete", seg)
		print("【basement】StoryManager.complete →", seg)
	else:
		push_warning("【basement】找不到 StoryManager 或没有 complete()")
