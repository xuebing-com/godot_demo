extends CharacterBody2D

# 移动参数
@export var move_speed: int = 70  # 可在编辑器调整速度
@export var acceleration: float = 0.2  # 移动平滑度 (0-1)

# 节点引用
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

# 添加这个变量控制移动
var can_move = true

func _ready():
	# 确保AnimatedSprite2D节点存在
	assert(animated_sprite != null, "未找到AnimatedSprite2D节点，请添加子节点")
	# 设置默认动画
	animated_sprite.play("idle_down")
	add_to_group("player")
	Global.player = self
	print("【Player】玩家已登记到 Global.player")
	
func _physics_process(_delta):
	
	if not can_move:
		return  # 如果不可移动，直接返回
	# 获取输入向量（标准化防止斜向移动更快）
	var input_vector = Vector2.ZERO
	input_vector.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	input_vector.y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	input_vector = input_vector.normalized()

	
	# 平滑移动
	var target_velocity = input_vector * move_speed
	velocity = velocity.lerp(target_velocity, acceleration)
	
	# 移动并碰撞检测
	move_and_slide()
	
	# 更新动画
	update_animation(input_vector)

# 更新动画和朝向
func update_animation(direction: Vector2):
	if direction == Vector2.ZERO:
		# 根据最后移动方向播放空闲动画
		var current_anim = animated_sprite.animation
		if "walk" in current_anim:
			animated_sprite.play("idle_" + current_anim.split("_")[1])
	else:
		# 根据方向播放行走动画
		if abs(direction.x) > abs(direction.y):
			# 水平方向优先
			if direction.x > 0:
				animated_sprite.play("walk_right")
			else:
				animated_sprite.play("walk_left")
		else:
			# 垂直方向
			if direction.y > 0:
				animated_sprite.play("walk_down")
			else:
				animated_sprite.play("walk_up")
				
# 在Player脚本中
func _notification(what):
	match what:
		NOTIFICATION_PREDELETE:
			print("⚠️ 玩家即将被删除！")
		NOTIFICATION_POST_ENTER_TREE:
			print("✅ 玩家进入场景树")

#玩家相机禁用和启用的方法			
func set_camera_active(on: bool) -> void:
	var cam := $Camera2D
	if "enabled" in cam:
		cam.enabled = on
	elif "current" in cam:
		cam.current = on
			
# 玩家移动禁用和启用的方法
func set_movement_enabled(enabled):
	can_move = enabled
	# 可选：当禁用移动时停止所有速度
	if not enabled:
		velocity = Vector2.ZERO
