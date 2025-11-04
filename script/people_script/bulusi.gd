extends CharacterBody2D

@export var character_name = "布鲁斯"

signal route_finished

@export var move_speed: float = 60.0
@export var arrive_eps: float = 10.0
var _route_points: Array[Vector2] = []
var _route_index: int = 0
var _active: bool = false
var _last_face_dir := Vector2.DOWN
@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready():
	add_to_group("dialogue_npc")#这里是给大厅争论用的
	add_to_group("courtyardmeet_bulusi")#这里是给内庭多人汇合演出用的
	var marker = $Marker2D
	DialogueManager.register_character(character_name.strip_edges(), marker)
	print("✅ 注册角色：", character_name, marker)

func start_route_from_root(root: Node) -> bool:
	_route_points.clear()
	_route_index = 0
	if root == null:
		_active = false
		return false
	for c in root.get_children():
		if c is Node2D:
			_route_points.append((c as Node2D).global_position)
	_active = _route_points.size() > 0
	return _active

func snap_to_first_point(root: Node) -> void:
	if root == null: return
	var first := root.get_child(0)
	if first is Node2D:
		global_position = (first as Node2D).global_position

func _physics_process(_delta: float) -> void:
	if not _active:
		velocity = Vector2.ZERO
		return
	if _route_index >= _route_points.size():
		velocity = Vector2.ZERO
		_active = false
		emit_signal("route_finished")
		return

	var target := _route_points[_route_index]
	var to := target - global_position
	if to.length() <= arrive_eps:
		_route_index += 1
		if _route_index >= _route_points.size():
			velocity = Vector2.ZERO
			_active = false
			emit_signal("route_finished")
			return
		target = _route_points[_route_index]
		to = target - global_position

	var dir := to.normalized()
	velocity = dir * move_speed
	move_and_slide()
	_update_anim_from_velocity()

func _update_anim_from_velocity() -> void:
	var v := velocity
	if v.length() < 0.1:
		v = _last_face_dir
	else:
		_last_face_dir = v.normalized()
	if abs(v.x) > abs(v.y):
		_sprite.play("walk_right" if v.x > 0.0 else "walk_left")
	else:
		_sprite.play("walk_down" if v.y > 0.0 else "walk_up")

func force_idle_face_to(point: Vector2) -> void:
	var d := (point - global_position)
	if abs(d.x) > abs(d.y):
		_sprite.play("idle_right" if d.x > 0.0 else "idle_left")
	else:
		_sprite.play("idle_down" if d.y > 0.0 else "idle_up")
