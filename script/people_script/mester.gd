extends CharacterBody2D

signal route_finished                            # 整条路线走完
signal reached_waypoint(index: int)              # 到达某个路点（0-based）

@export var move_speed: int = 50
@export var arrive_eps: float = 10.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

# 路线数据
var route_points: Array[Vector2] = []
var route_index: int = 0
var route_active: bool = false
var last_face_dir: Vector2 = Vector2.DOWN

enum MesterState { IDLE, WALK, TALK,TALK_WALK, DESPAWN }
var current_state: int = MesterState.IDLE

func _ready() -> void:
	assert(sprite != null, "Mester 缺少 AnimatedSprite2D")

func spawn_at(pos: Vector2, face_down: bool=false) -> void:
	global_position = pos
	current_state = MesterState.IDLE
	if face_down:
		sprite.play("idle_down")

# ========= 路线：采集 / 启动 / 行走 =========
func start_route_by_container(container_name: String) -> bool:
	var cs: Node = null
	# ✅ 优先用你的 SceneManager.current_scene
	if typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene:
		cs = SceneManager.current_scene
	else:
		# 兜底：尝试当前挂载树或父节点
		cs = get_tree().current_scene
		if cs == null:
			cs = get_parent()

	if cs == null:
		print("【Mester】找容器失败：无有效场景根")
		route_points.clear()
		route_active = false
		return false

	var container := cs.find_child(container_name, true, false)
	if container == null:
		print("【Mester】未找到路线容器：", container_name, "  在：", cs.name)
		route_points.clear()
		route_active = false
		return false

	# 采集子节点为路点（保持原逻辑）
	var arr: Array[Vector2] = []
	for c in container.get_children():
		if c is Node2D:
			arr.append((c as Node2D).global_position)
	route_points = arr
	route_index = 0
	route_active = route_points.size() > 0
	if route_active:
		current_state = MesterState.WALK
		print("【Mester】启动路线：", container_name, " 点数=", route_points.size(), "  根=", cs.name)
	return route_active

func _physics_process(delta: float) -> void:
	match current_state:
		MesterState.WALK,MesterState.TALK_WALK:
			var finished := _walk_route(delta)
			if finished:
				velocity = Vector2.ZERO
				_update_anim_from_velocity()
				emit_signal("route_finished")
				current_state = MesterState.IDLE
		MesterState.TALK:
			velocity = Vector2.ZERO
		MesterState.DESPAWN:
			queue_free()

func _walk_route(_delta: float) -> bool:
	if not route_active or route_index >= route_points.size():
		return true
	var target := route_points[route_index]
	var to_vec := target - global_position

	if to_vec.length() <= arrive_eps:
		emit_signal("reached_waypoint", route_index)   # 0-based
		route_index += 1
		if route_index >= route_points.size():
			route_active = false
			return true
		target = route_points[route_index]
		to_vec = target - global_position

	var dir := to_vec.normalized()
	velocity = dir * move_speed
	move_and_slide()
	_update_anim_from_velocity()
	return false

func _update_anim_from_velocity() -> void:
	var v := velocity
	if v.length() < 0.1:
		v = last_face_dir
	else:
		last_face_dir = v.normalized()
	if abs(v.x) > abs(v.y):
		sprite.play("walk_right" if v.x > 0.0 else "walk_left")
	else:
		sprite.play("walk_down" if v.y > 0.0 else "walk_up")

# ========= 对话：触发 Dialogic 时间线 =========
func play_timeline(timeline_path: String, lock_player: bool,walk_while_talking: bool=false) -> void:
	if timeline_path == "":
		return
	current_state = MesterState.TALK
	
	if walk_while_talking and route_active and route_index < route_points.size():
		current_state = MesterState.TALK_WALK
	else:
		current_state = MesterState.TALK
	
	if lock_player and Global.player and Global.player.has_method("set_movement_enabled"):
		Global.player.set_movement_enabled(false, true)
	Dialogic.start(timeline_path)

func despawn() -> void:
	current_state = MesterState.DESPAWN
	print("【mester】 despawn()")	
