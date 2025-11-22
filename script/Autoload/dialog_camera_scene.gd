extends Camera2D
#这个是全局相机

@export var cam_zoom := Vector2(2.5, 2.5)
#@export var cam_limit_left := -72
#@export var cam_limit_right := 360
#@export var cam_limit_top := -456
#@export var cam_limit_bottom := 24

func _ready():
	enabled = false
	zoom = cam_zoom
	add_to_group("global_cam")       # ⬅️ 一定要有这行（关键）
	print("【dialog_camera_scene】 ready, in group=global_cam, zoom=", zoom)
	#limit_left = cam_limit_left
	#limit_right = cam_limit_right
	#limit_top = cam_limit_top
	#limit_bottom = cam_limit_bottom
	
# --- 辅助：安全获取玩家与其相机 ---
func _get_player() -> Node2D:
	var list := get_tree().get_nodes_in_group("player")
	if list.size() > 0 and list[0] is Node2D:
		return list[0]
	return null

func _set_player_camera_enabled(on: bool) -> void:
	var p := _get_player()
	if p == null: return
	if p.has_method("set_camera_active"):
		p.set_camera_active(on)                      # 推荐在玩家脚本里实现这个
	else:
		var cam := p.get_node_or_null("Camera2D")		                
		if cam:
			cam.enabled = on  # 4.x
			
# --- 新增：接管 & 交还 ---
#接管玩家相机，启用全局相机
func take_over_and_jump(target: Node2D) -> void:
	_set_player_camera_enabled(false)
	enabled = true
	global_position = target.global_position
#归还玩家相机，禁用全局相机
func pan_back_and_release(duration: float = 1.0) -> void:
	var p := _get_player()
	if p == null:
		return
	var tween := create_tween()
	tween.tween_property(self, "global_position", p.global_position, duration)
	await tween.finished
	enabled = false
	_set_player_camera_enabled(true)
			
#瞬移全局相机位置
func instant_focus(target: Marker2D):
	global_position = target.global_position
#平移全局相机位置
func smooth_focus_back_to_player(duration: float = 2.0):
	var player = get_tree().get_nodes_in_group("player")[0]
	var tween = create_tween()
	tween.tween_property(self, "global_position", player.global_position, duration)
