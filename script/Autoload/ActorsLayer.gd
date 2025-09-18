extends Node2D
#这个脚本主要负责角色的前后遮挡，按Y轴排序（因为角色都是实例化的，不在一个场景下）

@export var base_z := 0            # 角色基础层（与 TileMap 的 -10/+10 隔开）
@export var use_foot_offset := true
@export var foot_offset_px := 24.0 # 按你角色像素高度微调
@export var exclude_group := "no_depth_sort"  # 某些节点不参与排序的组

func _ready():
	# 确保本层及子物体不再用 y_sort，避免双重排序
	y_sort_enabled = false

func _process(_dt):
	for c in get_children():
		if not (c is CanvasItem):
			continue
		if exclude_group != "" and c.is_in_group(exclude_group):
			continue
		# 计算排序键：用“脚底 y”
		var y: float = c.global_position.y + (foot_offset_px if use_foot_offset else 0.0)
		var zi := base_z + int(y)
		c.z_as_relative = false   # 防止继承父级 z
		c.z_index = zi
