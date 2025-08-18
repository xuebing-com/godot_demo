extends Camera2D

@export var cam_zoom := Vector2(4, 4)
#@export var cam_limit_left := -72
#@export var cam_limit_right := 360
#@export var cam_limit_top := -456
#@export var cam_limit_bottom := 24

func _ready():
	enabled = false
	zoom = cam_zoom
	#limit_left = cam_limit_left
	#limit_right = cam_limit_right
	#limit_top = cam_limit_top
	#limit_bottom = cam_limit_bottom

func instant_focus(target: Marker2D):
	global_position = target.global_position

func smooth_focus_back_to_player(duration: float = 2.0):
	var player = get_tree().get_nodes_in_group("player")[0]
	var tween = create_tween()
	tween.tween_property(self, "global_position", player.global_position, duration)
