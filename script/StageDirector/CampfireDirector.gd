extends Node
# 请在 Inspector 里把本节点加入组：CampfireDirector

var campfire: Node = null

func _ready() -> void:
	add_to_group("CampfireDirector")  # 确保 F7 能找到导演
	# 用组拿 Campfire（哪怕路径变了也能找到）
	campfire = get_tree().get_first_node_in_group("Campfire")
	if campfire == null:
		push_error("CampfireDirector: Campfire node not found (group 'Campfire').")

# 整段入口（现在先让它只跑点燃阶段，后面再加其他阶段）
func start() -> void:
	await _stage_ignite()

# —— 阶段：点燃 ——（你现在只想测这个）
func _stage_ignite() -> void:
	if campfire == null:
		push_error("CampfireDirector: 找不到 Campfire 节点")
		return
	# 等玩家真的去点燃（Campfire.gd 要 emit "campfire_lit"）
	await campfire.campfire_lit
	print("[CampfireDirector] 点燃阶段完成")

# 单步调试入口：StoryManager 会 call 这个
func run_stage(_name: String) -> void:
	match _name:
		"stage_ignite": await _stage_ignite()
		_:
			push_error("无此阶段: " + _name)
