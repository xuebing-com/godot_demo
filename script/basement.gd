extends Node2D
#这个脚本主要负责：玩家一进入地下室的相机演出，最后回到玩家身上

# —— 在编辑器里把这两个导出字段拖到各自的 Marker2D —— 
@export var mysteryman_marker: NodePath   # 指向地下室里的 Mysteryman_pos（Marker2D）
@export var camera_focus_marker: NodePath # 指向地下室里的 camera_pos（Marker2D）
@export var delay_before_cut := 1.0       # 进入后等待 1 秒再切镜头
@export var hold_on_focus := 1.0          # 停在两人/镜头点上 1 秒
@export var pan_back_duration := 1.0      # 平移回玩家耗时 1 秒


func _ready() -> void:
	# 1) 定位 Marker，多级兜底找 Marker 的时候更保险，三层兜底（拖路径 → 节点名 → 在子树里搜索）
	var m := get_node_or_null(mysteryman_marker) as Node2D
	
	if m == null and has_node("Mysteryman_pos"):
		m = $"Mysteryman_pos"
		print("【basement】 fallback: found Mysteryman_pos by name")
	
	if m == null:
		m = find_child("Mysteryman_pos", true, false) as Node2D
		if m:
			print("【basement】fallback: find_child found Mysteryman_pos")
	if m == null:
		push_error("【basement】 ❌ 找不到 Mysteryman_pos（请确认 Inspector 里已把 Marker 拖到 mysteryman_marker）")
	#找 SceneManager 的时候，直接从游戏的根节点 /root 去拿，而不是依赖那个全局变量名（有时候 Godot 不会自动认出来）
	else:
		# 2) 通过 /root 拿 Autoload，且把“父节点”一起传过去（避免加到错误层级）
		var sm := get_tree().get_root().get_node_or_null("SceneManager")
		if sm == null:
			push_error("【basement】 ❌ /root 下未找到 Autoload 'SceneManager'（检查 Project→Autoload 名称大小写）")
		else:
			print("【basement】 call _spawn_mysteryman @", m.global_position, " parent=", m.get_parent().name)
			# 把Marker的父节点传给SceneManager，保证神秘人生成在正确的位置，不被遮挡
			sm.call("_spawn_mysteryman", m.global_position, m.get_parent())
			print("【basement】spawn 调用已发出 ✅")

	# 2) 开始这段进场演出
	_start_basement_intro()


# ========== 私有：地下室入场镜头 ==========
func _start_basement_intro() -> void:
	await get_tree().create_timer(delay_before_cut).timeout

	# 2.1 禁用玩家移动
	var player := _get_player()
	if player and player.has_method("set_movement_enabled"):
		player.set_movement_enabled(false)

	# 2.2 切到全局相机并瞬移到 camera_pos
	var cam_marker := get_node_or_null(camera_focus_marker) as Node2D
	if cam_marker:
		DialogCameraScene.take_over_and_jump(cam_marker)
	else:
		# 兜底：没有 camera_pos 就对准玩家
		if player:
			DialogCameraScene.take_over_and_jump(player)
		else:
			push_warning("【basement】找不到 camera_focus_marker 与 player，无法切镜头")

	# 2.3 在焦点处停留
	await get_tree().create_timer(hold_on_focus).timeout

	# 2.4 平移回玩家，并交还相机控制
	await DialogCameraScene.pan_back_and_release(pan_back_duration)

	# 2.5 恢复玩家移动
	if player and player.has_method("set_movement_enabled"):
		player.set_movement_enabled(true)

	# ✅ 通知触发区可以开始工作（避免镜头演出中提前触发）
	var area := get_node_or_null("follow_choice")  # 你的 Area2D 节点名
	if area and area.has_method("arm"):
		area.arm()
		
	TaskBus.emit_event(&"CHOICE", {})


# —— 小工具 —— 
func _get_player() -> Node2D:
	var list := get_tree().get_nodes_in_group("player")
	if list.size() > 0 and list[0] is Node2D:
		return list[0]
	return null
