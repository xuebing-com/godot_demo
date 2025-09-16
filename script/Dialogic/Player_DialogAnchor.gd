extends Marker2D  # 继承自 Marker2D 或 Node2D

@export_file("*.dch") var dch_path: String  # 角色的 .dch 路径，用来匹配对话资源

func _ready() -> void:
	add_to_group("balloon_anchor")  # 把角色的 DialogAnchor 添加到 "balloon_anchor" 组
	
func get_dch() -> Resource:
	return load(dch_path) if dch_path != "" else null

