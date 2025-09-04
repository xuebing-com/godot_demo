extends Node2D

# 场景路径（保持不变）
@export var target_scene: String = "res://sence/father_study.tscn"
# 是否为出口（保持不变）
@export var is_exit: bool = true
# 自定义提示文字（保持不变）
@export var custom_label: String = ""
# 新增：目标场景中Marker2D的ID（重要！）
@export var target_spawn_id: String = "父亲房间走廊入口"

# ✅ 新增：剧情期开关（仅这扇“走廊→父亲房间”的门需要置 true）
@export var door_locked_for_cutscene: bool = false

var player_in_range = false
var can_interact = false

func _ready():
	# 延迟启用交互防止误触发
	await get_tree().create_timer(1.0).timeout
	can_interact = true
	
	# 设置提示文本
	var label_text = custom_label if custom_label else ("按 E 离开" if is_exit else "按 E 进入")
	$InteractionArea/Label.text = label_text
	$InteractionArea/Label.visible = false
	
	# 连接信号
	$InteractionArea.body_entered.connect(_on_area_entered)
	$InteractionArea.body_exited.connect(_on_area_exited)

func _on_area_entered(body):
	if body.name == "Player" and can_interact:
		player_in_range = true
		$InteractionArea/Label.visible = true

func _on_area_exited(body):
	if body.name == "Player":
		player_in_range = false
		$InteractionArea/Label.visible = false

func _process(_delta):
	# 添加场景加载检查
	if SceneManager.is_loading:
		return
	if can_interact and player_in_range and Input.is_action_just_pressed("interact") and target_scene:
		# ✅ 剧情门槛：只在“去书房这段演出期”启用
		if door_locked_for_cutscene and target_scene.ends_with("father_study.tscn"):
			if Global.mester_phase == "to_study" and Global.mester_arrived == false:
				_show_hint("还要等大学士带你去")
				return
		# 调用场景管理器切换场景 - 关键修改在这里！
		SceneManager.load_scene(
			target_scene, 
			target_spawn_id,  # 改为传递目标Marker2D的ID
			is_exit
		)

func _show_hint(tip: String) -> void:
	# 有 TaskTip 就用，没有就打印
	var tip_node := get_tree().root.find_child("TaskTip", true, false)
	if tip_node and tip_node.has_method("show"):
		tip_node.show(tip)
	else:
		print("【fatherstudy_door】 ", tip)
