extends Node
#这个脚本主要负责：单次触发对话+返回可以找到的layout（对话框）
#配合BalloonBinder脚本使用，在别的脚本中就可以写的很简短

var busy := false

func start_once(timeline: String, label: String = "") -> bool:
	if busy:
		print("【DialogicGuard】 blocked start:", timeline)
		return false
	busy = true
	if not Dialogic.timeline_ended.is_connected(_on_timeline_end):
		Dialogic.timeline_ended.connect(_on_timeline_end, Object.CONNECT_ONE_SHOT)
	Dialogic.start(timeline, label)
	return true

# ✅ 新增/修正：单次触发 + 返回“可绑定的 layout 节点”（Node）
func start_once_and_get_layout(timeline: String, label: String = "") -> Node:
	if busy:
		print("【DialogicGuard】 blocked start:", timeline)
		return null
	busy = true
	if not Dialogic.timeline_ended.is_connected(_on_timeline_end):
		Dialogic.timeline_ended.connect(_on_timeline_end, Object.CONNECT_ONE_SHOT)

	var started := Dialogic.start(timeline, label)  # 可能是 CanvasLayer/Control/其他 Node/或 null
	var layout := _resolve_layout_node(started)
	if layout == null:
		# 再从 Dialogic 全局尝试一次
		layout = _resolve_layout_from_dialogic()
	return layout

func _on_timeline_end(_args = null) -> void:
	busy = false

# --------- 辅助：把 start() 的返回值解析成“可 register_character 的节点” ---------
func _resolve_layout_node(started: Variant) -> Node:
	# 1) 若本身就是 Node 且可注册 → 直接用
	if started is Node:
		var n := started as Node
		if n.has_method("register_character"):
			return n
		# 1.1) 在其子树里找可注册的节点
		var found := _find_node_with_method(n, "register_character")
		if found:
			return found
	# 2) 从 Dialogic 常见属性/方法拿
	var from_global := _resolve_layout_from_dialogic()
	if from_global:
		return from_global
	# 3) 最后兜底：按常见名字/组名在整棵树找
	var root := get_tree().get_root()
	var candidate := root.find_child("DialogicLayout", true, false)
	if candidate and candidate.has_method("register_character"):
		return candidate
	var nodes := get_tree().get_nodes_in_group("DialogicLayout")
	for x in nodes:
		if x is Node and x.has_method("register_character"):
			return x
	return null

func _resolve_layout_from_dialogic() -> Node:
	if "current_layout" in Dialogic and Dialogic.current_layout is Node:
		var n := Dialogic.current_layout as Node
		if n.has_method("register_character"):
			return n
	if Dialogic.has_method("get_layout"):
		var l = Dialogic.get_layout()
		if l is Node and (l as Node).has_method("register_character"):
			return l
	if Dialogic.has_method("get_current_layout"):
		var l2 = Dialogic.get_current_layout()
		if l2 is Node and (l2 as Node).has_method("register_character"):
			return l2
	return null

func _find_node_with_method(root: Node, method_name: String) -> Node:
	if root.has_method(method_name):
		return root
	for c in root.get_children():
		if c is Node:
			var r := _find_node_with_method(c, method_name)
			if r:
				return r
	return null
