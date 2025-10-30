extends Node

# 当前加载的真实场景（放在容器里）
var current_scene: Node
var player: CharacterBody2D
var is_loading = false
var scene_container: Node2D
var transition: CanvasLayer

# 卡里奥的实例化
var kaliao_scene = preload("res://sence/people sence/kaliao.tscn")
var kaliao: Node = null

#神秘人的实例化
var mysteryman: Node2D = null  # 与 Global.mysteryman 对齐

signal player_ready(player: Node)

func _ready():
	if get_tree().current_scene.name != "Main" and not OS.has_feature("editor"):
		print("【SceneManager】当前不是主入口场景，不加载默认 World.tscn")
		return

	print("【SceneManager】✅ SceneManager 正常启动")

	# 创建场景容器
	scene_container = Node2D.new()
	scene_container.name = "SceneContainer"
	get_tree().root.add_child.call_deferred(scene_container)

	# 获取过渡动画实例
	transition = get_node("/root/Transition")
	if not transition:
		push_error("未找到过渡动画场景！")

	# 实例化玩家（只做一次）
	var player_scene = preload("res://sence/people sence/Player.tscn")
	player = player_scene.instantiate()
	player.add_to_group("player")      # 确保玩家在 player 组
	Global.player = player             # 全局引用指向同一个对象

	# 初始加载场景
	load_scene("res://sence/countryard.tscn", "start", false, true, false)


func load_scene(path: String, spawn_id: String, _is_exit: bool, _is_initial: bool = false, play_transition: bool = true):
	if is_loading:
		return

	is_loading = true
	print("【SceneManager】=== 开始加载场景 ===")

	# 淡出动画
	if play_transition and transition and transition.has_method("fade_out"):
		transition.fade_out()
		await transition.animation_finished

	# 禁用玩家输入
	if player.has_method("set_controllable"):
		player.set_controllable(false)

	# 从旧场景移除玩家
	if player.is_inside_tree():
		player.get_parent().remove_child(player)

	# 移除旧场景
	if current_scene and current_scene.is_inside_tree():
		scene_container.remove_child(current_scene)
		current_scene.free()
		current_scene = null

	# 清空容器
	for child in scene_container.get_children():
		if is_instance_valid(child):
			child.queue_free()
	await get_tree().create_timer(0.1).timeout

	# 加载新场景
	var new_scene = load(path).instantiate()
	scene_container.add_child(new_scene)
	current_scene = new_scene
	print("【SceneManager】添加新场景: ", new_scene.name)

	# 添加玩家到新场景
	current_scene.add_child(player)
	emit_signal("player_ready", player)
	print("【SceneManager】玩家已添加到新场景，位置：", player.global_position)

	# 设置玩家位置
	await get_tree().process_frame
	if spawn_id != "":
		var spawn_points = get_tree().get_nodes_in_group("spawn_points")
		var found_point = null
		for point in spawn_points:
			if point.has_method("get_spawn_id") and point.get_spawn_id() == spawn_id:
				found_point = point
				break
		if found_point:
			player.global_position = found_point.global_position
			print("【SceneManager】✅ 玩家位置已设置到出生点: ", found_point.global_position)
		else:
			player.global_position = Vector2(120, -120)
			print("【SceneManager】❌ 未找到出生点，使用默认位置")
	else:
		player.global_position = Vector2(120, -120)
		print("【SceneManager】使用默认位置")

	# 淡入动画
	if play_transition and transition and transition.has_method("fade_in"):
		transition.fade_in()
		await transition.animation_finished

	# 恢复输入 —— 只有当没有过场在进行时才恢复
	var can_enable := (not Engine.has_singleton("StoryManager")) or (not StoryManager.busy)
	if player.has_method("set_controllable"):
		player.set_controllable(can_enable)
	if player.has_method("set_movement_enabled"):
		player.set_movement_enabled(can_enable)

	is_loading = false
	print("【SceneManager】=== 场景加载完成 ===")

	# 加载卡里奥
	if path == "res://sence/countryard.tscn":
		_spawn_kaliao(Vector2(-43, 212))
	elif path == "res://sence/World.tscn":
		_spawn_kaliao(Vector2(21, -159))
	elif path =="res://sence/basement.tscn":
		_spawn_kaliao(Vector2(0,15))
		
	await get_tree().process_frame              # ← 给一帧，避免竞态

	# ✅ 在演员和玩家都进入树之后，正式通知剧情管理器
	print("【SceneManager】calling SM.on_scene_loaded:", path)
	StoryManager.on_scene_loaded(path)
	
# 卡里奥实例化的方法（改：统一挂到 ActorsLayer）
func _spawn_kaliao(pos: Vector2) -> void:
	# 1) 清理所有“在场卡里奥”
	var all := get_tree().get_nodes_in_group("kaliao_in_scene")
	for n in all:
		if is_instance_valid(n):
			n.queue_free()
	# 等一帧，确保 queue_free 生效
	await get_tree().process_frame

	# 2) 实例化唯一的一只（由 SceneManager 管）
	var inst := kaliao_scene.instantiate()
	inst.name = "Kaliao@SM"
	inst.global_position = pos
	inst.add_to_group("kaliao")           # 让导演/剧情能按组找到他
	inst.add_to_group("kaliao_in_scene")  # 维持你原先的“在场卡里奥”组

	# 3) 统一挂到 ActorsLayer（如果没找到就挂到 current_scene 兜底）
	var layer := Global.get_actors_layer()
	if layer:
		layer.add_child(inst)
		print("【SceneManager】Kaliao 挂到 ActorsLayer：", layer.name)
	else:
		current_scene.add_child(inst)
		push_warning("【SceneManager】未找到 ActorsLayer，已挂到 current_scene（z 排序可能不稳定）")

	# 4) 注册到 Global
	Global.kaliao = inst

	print("【SceneManager】✅ 实例化并设置 Global.kaliao 成功；在场数量=",
		get_tree().get_nodes_in_group("kaliao_in_scene").size())
	
 #神秘人在地下室的实例化方法
func _spawn_mysteryman(pos: Vector2, parent: Node = null) -> void:
	# 已存在：只更新位置
	if is_instance_valid(mysteryman):
		mysteryman.global_position = pos
		print("【SceneManager】 reuse mysteryman @", pos)
		# 如有指定父节点且不一致，可择需重挂：
		if parent and mysteryman.get_parent() != parent:
			mysteryman.get_parent().remove_child(mysteryman)
			parent.add_child(mysteryman)
			print("【SceneManager】 reparent to", parent.name)
		return

	# 路径务必确认：用编辑器“Copy Path”覆盖掉这里
	var scene_path := "res://sence/people sence/mysteryman.tscn"
	var ps := load(scene_path)
	if ps == null:
		push_error("【SceneManager】 ❌ 加载神秘人失败，路径错误：%s" % scene_path)
		return

	mysteryman = (ps as PackedScene).instantiate() as Node2D
	mysteryman.global_position = pos

	# 选父节点：优先用传入的 parent，没有则退回 current_scene
	if parent:
		parent.add_child(mysteryman)
		print("【SceneManager】 spawned mysteryman under parent", parent.name, "@", pos)
	else:
		get_tree().current_scene.add_child(mysteryman)
		print("【SceneManager】 spawned mysteryman under current_scene @", pos)

	if typeof(Global) != TYPE_NIL:
		Global.mysteryman = mysteryman
#卡里奥从地下室删除节点的方法		
func despawn_kaliao() -> void:
	if is_instance_valid(Global.kaliao):
		Global.kaliao.queue_free()
	Global.kaliao = null
#神秘人从地下室删除的方法
func despawn_mysteryman() -> void:
	if is_instance_valid(Global.mysteryman):
		Global.mysteryman.queue_free()
	Global.mysteryman = null


func get_current_scene_path() -> String:
	if current_scene and current_scene.has_method("get_scene_file_path"):
		return current_scene.scene_file_path
	return ""
