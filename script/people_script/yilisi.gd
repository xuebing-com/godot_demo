extends CharacterBody2D

@export var character_name = "伊莉丝"

signal route_finished
signal route_reached(index: int)   # ✅ 新增：到达某个路点时对外通知（支持你的 4/6 判断）

@export var move_speed: float = 60.0
@export var arrive_eps: float = 10.0
var _route_points: Array[Vector2] = []
var _route_ids: Array[int] = []            # ✅ 新增：与 _route_points 对齐的“路点编号”（来自节点名，或回退为 1..N）
var _route_index: int = 0
var _active: bool = false
var _last_face_dir := Vector2.DOWN

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready():
	add_to_group("actor_yilisi")  # ✅ 全局识别用组
	add_to_group("dialogue_npc")
	var marker = $Marker2D
	DialogueManager.register_character(character_name.strip_edges(), marker)
	print("✅ 注册角色：", character_name, marker)
	
# ====== 初始化整条路线（从 root 的孩子顺序读入）======
# 说明：保持你原有签名与行为（会自动开始移动）
func start_route_from_root(root: Node) -> bool:
	_route_points.clear()
	_route_ids.clear()
	_route_index = 0
	if root == null:
		_active = false
		return false
		
	for c in root.get_children():
		if c is Node2D:
			_route_points.append((c as Node2D).global_position)
			# ✅ 解析路点编号：若节点名是纯数字，用该数字；否则按顺序 1..N
			var name_str := String(c.name).strip_edges()
			var num_ok := true
			for ch in name_str:
				if ch < '0' or ch > '9':
					num_ok = false
					break
			if num_ok and name_str.length() > 0:
				_route_ids.append(int(name_str))
			else:
				_route_ids.append(_route_ids.size() + 1)

	_active = _route_points.size() > 0
	return _active
	
# ====== 吸附到第一点（保留给“三人对话入场”场景使用）======
func snap_to_first_point(root: Node) -> void:
	if root == null: return
	var first := root.get_child(0)
	if first is Node2D:
		global_position = (first as Node2D).global_position

func _physics_process(_delta: float) -> void:
	if not _active:
		velocity = Vector2.ZERO
		_play_idle_from_dir(_last_face_dir)   # ← 不活跃时也保持 idle
		return
		
	if _route_index >= _route_points.size():
		velocity = Vector2.ZERO
		_active = false
		_play_idle_from_dir(_last_face_dir)   # ← 到达终点当帧切 idle
		emit_signal("route_finished")
		return

	var target := _route_points[_route_index]
	var to := target - global_position
	
	# 抵达当前目标路点
	if to.length() <= arrive_eps:
		# ✅ 在“抵达这一点”时发出通知（编号来自节点名或回退 1..N）
		if _route_index >= 0 and _route_index < _route_ids.size():
			emit_signal("route_reached", _route_ids[_route_index])
		else:
			emit_signal("route_reached", _route_index + 1)
		
		_route_index += 1
		if _route_index >= _route_points.size():
			velocity = Vector2.ZERO
			_active = false
			_play_idle_from_dir(_last_face_dir)  # ← 终点（如路点2或6）立刻 idle
			emit_signal("route_finished")
			return
			
		target = _route_points[_route_index]
		to = target - global_position

	var dir := to.normalized()
	velocity = dir * move_speed
	move_and_slide()
	_update_anim_from_velocity()
	
# 按朝向播放 idle（根据向量选择 idle_*）
func _play_idle_from_dir(dir: Vector2) -> void:
	var v := dir
	if abs(v.x) > abs(v.y):
		_sprite.play( "idle_right" if v.x >= 0.0 else "idle_left" )
	else:
		_sprite.play( "idle_down"  if v.y >= 0.0 else "idle_up" )


func _update_anim_from_velocity() -> void:
	var v := velocity
	# 静止：用上次朝向播 idle
	if v.length() < 0.1:
		_play_idle_from_dir(_last_face_dir)
		return

	# 移动：记录朝向并播 walk_*
	_last_face_dir = v.normalized()
	if abs(v.x) > abs(v.y):
		_sprite.play("walk_right" if v.x > 0.0 else "walk_left")
	else:
		_sprite.play("walk_down" if v.y > 0.0 else "walk_up")

# ====== 面向某点静止（用于演出）======
func force_idle_face_to(point: Vector2) -> void:
	var d := (point - global_position)
	if abs(d.x) > abs(d.y):
		_sprite.play("idle_right" if d.x > 0.0 else "idle_left")
	else:
		_sprite.play("idle_down" if d.y > 0.0 else "idle_up")
