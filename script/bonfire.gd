extends Node2D

signal campfire_lit(campfire: Node, glow: Node)

@export var campfire_id: StringName = "cf_ilisi"     # 可选：标识这颗篝火
@export var glow_group: StringName = "CampfireGlow"  # 你的公共组
@export var glow_name: StringName = ""               # 可填：CampfireGlow / CampfireGlow2 / CampfireGlow3；留空→最近

var _lit: bool = false
func is_lit() -> bool: return _lit

@onready var wood_base: Sprite2D    = $WoodBase
@onready var fire_sprite: Sprite2D  = $FireSprite
@onready var wood_lit: Sprite2D     = $WoodLitOverlay
@onready var body: StaticBody2D     = $StaticBody2D
@onready var glow_node: Sprite2D    = null

func _ready() -> void:
	# 初始：只显示木堆
	fire_sprite.visible = false
	wood_lit.visible = false
	
	add_to_group("AllCampfire")
	add_to_group("IlisiCampfire") 

	_resolve_glow_by_group()
	# 测试期：不自动点燃，保持木堆状态等待导演调用 ignite()
	# （如果想临时自测，可手动在这里调用 ignite() 然后回退）
	# ✅ 防止光圈初始就亮
	if glow_node:
		glow_node.visible = false

# ==== 对外接口：供导演/伊莉丝对话结束后调用 ====
func ignite() -> void:
	if _lit:
		return
	_lit = true

	# 显示火焰与受光层
	fire_sprite.visible = true
	wood_lit.visible = true

	# 地面光圈渐显
	if glow_node:
		glow_node.visible = true
		glow_node.modulate.a = 0.0
		create_tween().tween_property(glow_node, "modulate:a", 0.8, 0.25)
	else:
		push_warning("BonfireCinematic[%s]: glow not resolved." % str(campfire_id))

	emit_signal("campfire_lit", self, glow_node)

# ========== 组内解析光圈：精确名优先，否则最近 ==========
func _resolve_glow_by_group() -> void:
	var candidates := get_tree().get_nodes_in_group(glow_group)
	if candidates.is_empty():
		push_warning("BonfireCinematic[%s]: 未找到组 %s 的光圈节点。" % [str(campfire_id), str(glow_group)])
		return

	# 1) 指定名字优先
	if String(glow_name) != "":
		for n in candidates:
			if n is Sprite2D and n.name == String(glow_name):
				glow_node = n
				return
		push_warning("BonfireCinematic[%s]: 组 %s 中未找到名为 %s 的光圈；改用最近匹配。" %
			[str(campfire_id), str(glow_group), str(glow_name)])

	# 2) 未指定或找不到 → 选择与本节点最近的光圈
	var min_d := INF
	var closest: Sprite2D = null
	for n in candidates:
		if n is Sprite2D:
			var d = (n.global_position - global_position).length()
			if d < min_d:
				min_d = d
				closest = n
	glow_node = closest
