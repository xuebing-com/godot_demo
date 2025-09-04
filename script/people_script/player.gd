extends CharacterBody2D

# 移动参数
@export var move_speed: int = 70  # 可在编辑器调整速度
@export var acceleration: float = 0.2  # 移动平滑度 (0-1)

# 节点引用
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

# 添加这个变量控制移动
var can_move = true

# ★ 新增：记录最后朝向（用于禁用移动时对齐 Idle）
var facing_dir: StringName = &"down"  # 可取：up / down / left / right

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
		# ★ 改进：直接使用 facing_dir，避免解析当前动画名
		var idle_name := "idle_" + String(facing_dir)
		if animated_sprite.animation != idle_name:
			animated_sprite.play(idle_name)
	else:
		# 根据方向播放行走动画
		if abs(direction.x) > abs(direction.y):
			# 水平方向优先
			if direction.x > 0:
				animated_sprite.play("walk_right")
				facing_dir = &"right"   # ★ 记录朝向
			else:
				animated_sprite.play("walk_left")
				facing_dir = &"left"    # ★ 记录朝向
		else:
			# 垂直方向
			if direction.y > 0:
				animated_sprite.play("walk_down")
				facing_dir = &"down"    # ★ 记录朝向
			else:
				animated_sprite.play("walk_up")
				facing_dir = &"up"      # ★ 记录朝向
				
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
		
# ★ 新增：强制静止并对齐当前朝向的 Idle（过场/对话前常用）
func force_idle() -> void:
	velocity = Vector2.ZERO
	var idle_name := "idle_" + String(facing_dir)
	if animated_sprite.animation != idle_name:
		animated_sprite.play(idle_name)

# ★ 可选：指定朝向后静止
func force_idle_with(dir: StringName) -> void:
	facing_dir = dir
	force_idle()
			
# 玩家移动禁用和启用的方法
func set_movement_enabled(enabled: bool, snap_to_idle: bool = false) -> void:
	can_move = enabled
	if not enabled:
		velocity = Vector2.ZERO
		if snap_to_idle:
			force_idle()

# ★ 新增：过场前冻结一个小延迟（推荐在信标→演出前用）
func freeze_for_cutscene(delay_s: float = 0.5) -> void:
	set_movement_enabled(false, true)  # 立刻停住并对齐 Idle
	if get_tree() == null:
		await Engine.get_main_loop().process_frame  # 兜底
	else:
		await get_tree().process_frame
	if delay_s > 0.0:
		await get_tree().create_timer(delay_s).timeout

# ★ 可选：面向某个世界坐标（比如镜头或说话者），并 idle
func face_to(global_target: Vector2, snap_idle: bool = true) -> void:
	var delta := global_target - global_position
	if abs(delta.x) > abs(delta.y):
		facing_dir = &"right" if delta.x >= 0.0 else &"left"
	else:
		facing_dir = &"down" if delta.y >= 0.0 else &"up"
	if snap_idle:
		force_idle()
