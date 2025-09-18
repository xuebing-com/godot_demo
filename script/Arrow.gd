extends TextureRect
#这个脚本主要负责箭头的设置

@export var margin: float = 32.0           # 贴边时的内缩
# @export var min_dist: float = 128.0        # （不再使用）距离小于此 → 箭头接近全透明
# @export var max_dist: float = 1000.0       # （不再使用）距离大于此 → 箭头接近不透明
@export var display_scale: float = 1.5     # 新增：显示缩放，默认放大 1.5 倍

var player: Node2D
var target: Node2D
var target_on_screen: bool = false
var active: bool = false

func setup(p: Node2D, t: Node2D) -> void:
	player = p
	target = t

func set_active(v: bool) -> void:
	active = v
	visible = v and not target_on_screen

func set_target_on_screen(v: bool) -> void:
	target_on_screen = v
	visible = active and not target_on_screen

func _ready() -> void:
	# ⚠️ 保证有尺寸（否则 size 可能是 0,0 看不见）
	if texture:
		var base := texture.get_size()
		var final := base * display_scale     # ← 使用缩放系数
		custom_minimum_size = final
		set_size(final)
	# 让旋转绕中心
	pivot_offset = size * 0.5
	# Control 用屏幕坐标（相对父 UI）
	anchor_left = 0; anchor_top = 0; anchor_right = 0; anchor_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _process(_delta: float) -> void:
	if not active or not is_instance_valid(player) or not is_instance_valid(target):
		return

	if target_on_screen:
		visible = false
		return

	# 方向 = 从玩家指向目标（相机一般跟随玩家，这样方向和屏幕方向基本一致）
	var dir: Vector2 = (target.global_position - player.global_position).normalized()
	var angle: float = dir.angle()

	# 箭头位置：屏幕中心沿着这个方向贴到边缘（减去 margin）
	var screen_size: Vector2 = get_viewport_rect().size
	var center: Vector2 = screen_size * 0.5
	var radius: float = min(center.x, center.y) - margin
	# ✅ 用 UI 坐标：position（不要用 global_position）
	position = center + dir * radius - size * 0.5
	rotation = angle

	# 固定不透明度 = 1.0（取消渐变）
	modulate.a = 1.0

	visible = true
