extends Node
#这个脚本主要负责：绑定气泡
#别的脚本可以调用

func bind_all(layout: Node) -> void:
	if layout == null or not layout.has_method("register_character"):
		return

	var anchors := get_tree().get_nodes_in_group("balloon_anchor")
	for a in anchors:
		if not (a is Node2D): continue
		if not a.has_method("get_dch"): continue

		var dch: Resource = a.get_dch()
		if dch:
			layout.register_character(dch, a)
