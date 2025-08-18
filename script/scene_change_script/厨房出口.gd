extends Node2D

# 场景路径（保持不变）
@export var target_scene: String = "res://sence/countryard.tscn"
# 是否为出口（保持不变）
@export var is_exit: bool = true
# 自定义提示文字（保持不变）
@export var custom_label: String = ""
# 新增：目标场景中Marker2D的ID（重要！）
@export var target_spawn_id: String = "出口点"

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
		
		Global.kaliao_state["should_remove_kario"] = true
		print("✅ 标记要销毁卡里奥")
		#以上标记内庭中的卡里奥要被销毁
func _process(_delta):
	# 添加场景加载检查
	if SceneManager.is_loading:
		return
	if can_interact and player_in_range and Input.is_action_just_pressed("interact") and target_scene:
		# 调用场景管理器切换场景 - 关键修改在这里！
		SceneManager.load_scene(
			target_scene, 
			target_spawn_id,  # 改为传递目标Marker2D的ID
			is_exit
		)
