#这个篝火脚本主要负责：
#玩家与篝火的交互逻辑，点燃篝火，三个篝火脚本一样，但是在属性栏的光圈指向参数不一样，所以可以找到属于他们自己的光圈

extends Node2D

signal campfire_lit(campfire: Node, glow: Node)

@export var interact_action: StringName = "interact"
@export var one_shot: bool = true

# 可选：标识这颗篝火，给导演/统计用
@export var campfire_id: StringName = "cf_01"
@export var hint_text: String = "按 E 点燃"

# === 关键改动：按组查找 + 可选精确名 ===
@export var glow_group: StringName = "CampfireGlow"   # 你的公共组
@export var glow_name: StringName = ""                # 可填：CampfireGlow / CampfireGlow2 / CampfireGlow3；留空则自动找最近

var _player_in_range: bool = false
var _lit: bool = false
func is_lit() -> bool: return _lit

@onready var wood_base: Sprite2D        = $WoodBase
@onready var fire_sprite: Sprite2D      = $FireSprite
@onready var wood_lit: Sprite2D         = $WoodLitOverlay
@onready var interact_area: Area2D      = $Area2D
@onready var hint_label: Label          = $Label
@onready var glow_node: Sprite2D = null

func _ready() -> void:
	print("【Campfire】 ready -> ", get_path(), " id=", campfire_id)

	# 显示初始化
	fire_sprite.visible = false
	wood_lit.visible = false
	hint_label.visible = false
	hint_label.text = hint_text
	
	# ✅ 统一大组：用于导演扫描
	add_to_group("AllCampfire")
	add_to_group("PlayerCampfire")

	# === 解析光圈：组内精确名优先；否则选最近 ===
	_resolve_glow_by_group()

	# 连接进入/离开
	if not interact_area.body_entered.is_connected(_on_body_entered):
		interact_area.body_entered.connect(_on_body_entered)
	if not interact_area.body_exited.is_connected(_on_body_exited):
		interact_area.body_exited.connect(_on_body_exited)

func _process(_delta: float) -> void:
	if _player_in_range and not _lit and Input.is_action_just_pressed(interact_action):
		_ignite()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		if not _lit:
			hint_label.visible = true

func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		hint_label.visible = false

func _ignite() -> void:
	if _lit and one_shot:
		return
	_lit = true

	# 显示火焰与受光层
	fire_sprite.visible = true
	wood_lit.visible = true
	hint_label.visible = false

	# 地面光圈
	if glow_node:
		glow_node.visible = true
		glow_node.modulate.a = 0.0
		create_tween().tween_property(glow_node, "modulate:a", 0.8, 0.25)

	# 交互锁死，防重复触发
	if one_shot and is_instance_valid(interact_area):
		interact_area.monitoring = false

	emit_signal("campfire_lit", self, glow_node)

# ========== 新增：按组解析光圈 ==========
func _resolve_glow_by_group() -> void:
	# 取组内所有候选
	var candidates := get_tree().get_nodes_in_group(glow_group)
	if candidates.is_empty():
		push_warning("Campfire[%s]: 未找到组 %s 的光圈节点。" % [str(campfire_id), str(glow_group)])
		return

	# 1) 若指定了名字，优先精确匹配
	if String(glow_name) != "":
		for n in candidates:
			if n is Sprite2D and n.name == String(glow_name):
				glow_node = n
				return
		push_warning("Campfire[%s]: 组 %s 中未找到名为 %s 的光圈；将尝试就近匹配。" %
			[str(campfire_id), str(glow_group), str(glow_name)])

	# 2) 未指定或没找到 → 选最近的一个
	var min_d := INF
	var closest: Sprite2D = null
	for n in candidates:
		if n is Sprite2D:
			var d = (n.global_position - global_position).length()
			if d < min_d:
				min_d = d
				closest = n
	glow_node = closest
	if glow_node == null:
		push_warning("Campfire[%s]: 组 %s 中没有可用的 Sprite2D 光圈。" % [str(campfire_id), str(glow_group)])
