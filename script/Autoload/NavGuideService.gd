extends Node
#这是一个集合了箭头+终点信标的全局的场景
# 全局：箭头 + 终点信标布线/清理服务（场景化 Autoload）
# 用法：
#   NavGuideService.show_at(marker.global_position)
#   NavGuideService.reached.connect(_on_reached, CONNECT_ONE_SHOT)

signal reached(target_node)

@export var arrow_scene: PackedScene
@export var anchor_scene: PackedScene

## 优先用绝对 NodePath；留空则按组名兜底查找
@export var ui_layer_path: NodePath
@export var player_path: NodePath

## 兜底用的组名（可在项目里给 UI/玩家加上）
@export var ui_group_name: StringName = &"ui_root"     # 给 CanvasLayer 加上这个组即可
@export var player_group_name: StringName = &"player"  # 你项目里玩家已在 "player" 组

var _arrow: TextureRect = null
var _anchor: Node2D = null
var _ui: CanvasLayer = null
var _player: Node2D = null
var _ready_resolved: bool = false

func _ready() -> void:
	# Autoload 早于主场景：等一帧再解析引用，避免 /root 里还没有 Main
	await get_tree().process_frame
	_resolve_ui()              # 先只解析 UI，不急着找玩家
	_subscribe_player_ready()  # 订阅 SceneManager 的 player_ready
	_try_resolve_player()      # 再尝试一次（若此时已赋值 Global.player）
	_ready_resolved = true

func _resolve_ui() -> void:
	# 原来 _resolve_refs() 里关于 UI 的部分挪到这里
	if ui_layer_path != NodePath(""):
		_ui = get_node_or_null(ui_layer_path) as CanvasLayer
	if _ui == null:
		var ui_candidates := get_tree().get_nodes_in_group(ui_group_name)
		if ui_candidates.size() > 0:
			_ui = ui_candidates[0] as CanvasLayer
	if _ui == null:
		push_warning("[NavGuide] 未找到 UI 层。请设置 ui_layer_path 或给 CanvasLayer 加组 '%s'。" % String(ui_group_name))

func _subscribe_player_ready() -> void:
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.has_signal("player_ready"):
		if not sm.is_connected("player_ready", Callable(self, "_on_player_ready")):
			sm.player_ready.connect(_on_player_ready, CONNECT_ONE_SHOT)

func _on_player_ready(p: Node) -> void:
	_player = p as Node2D

func _try_resolve_player() -> void:
	if _player != null:
		return
	# 1) Global.player 优先
	if "Global" in Engine.get_singleton_list():
		if "player" in Global and Global.player:
			_player = Global.player
			return
	# 2) 指定路径
	if _player == null and player_path != NodePath(""):
		_player = get_node_or_null(player_path) as Node2D
		if _player: return
	# 3) 组兜底
	var p_candidates := get_tree().get_nodes_in_group(player_group_name)
	if p_candidates.size() > 0:
		_player = p_candidates[0] as Node2D

func show_at(world_pos: Vector2) -> void:
	if not _ready_resolved:
		await get_tree().process_frame
		_ready_resolved = true

	# 确保有 UI
	if _ui == null:
		_resolve_ui()

	# ♻️ 懒加载玩家：再尝试+等待玩家就绪
	await _ensure_player_ready(2.0)  # 最多等 2s；若你想更短可调 0.5

	_teardown()
	if arrow_scene == null or anchor_scene == null:
		push_error("[NavGuide] arrow_scene / anchor_scene 未配置")
		return
	if _player == null:
		push_warning("[NavGuide] 仍未找到玩家（将继续显示箭头，但指向可能异常）")

	# 1) 信标落在世界坐标
	_anchor = anchor_scene.instantiate() as Node2D
	_anchor.global_position = world_pos
	var world := get_tree().current_scene
	if world == null:
		push_error("[NavGuide] current_scene 为空，无法添加信标")
		return
	world.add_child(_anchor)

	# 2) 箭头落在 UI（若没 UI 也能加在自己下面，仅用于调试）
	var arrow_inst := arrow_scene.instantiate()
	if arrow_inst is TextureRect:
		_arrow = arrow_inst
	else:
		# 兼容：如果你的箭头根不是 TextureRect，尝试找名为 "Arrow" 的子节点
		_arrow = arrow_inst.get_node_or_null("Arrow") as TextureRect
	if _arrow == null:
		push_error("[NavGuide] 箭头场景根不是 TextureRect，且未找到子节点 'Arrow'")
		arrow_inst.queue_free()
		return

	if _ui:
		_ui.add_child(arrow_inst)
	else:
		add_child(arrow_inst)  # 兜底：加在服务自身，位置可能不对，但不阻塞逻辑

	# 3) 布线
	if _arrow.has_method("setup"):
		_arrow.setup(_player, _anchor)
	# 锚点屏显通知 → 箭头
	if _anchor.has_signal("target_screen_visible"):
		_anchor.connect("target_screen_visible", Callable(_arrow, "set_target_on_screen"))
	# 锚点到达 → 我们对外转发 reached
	if _anchor.has_signal("reached"):
		_anchor.connect("reached", Callable(self, "_on_anchor_reached"))

	# 4) 开启箭头
	if _arrow.has_method("set_active"):
		_arrow.set_active(true)

func _ensure_player_ready(timeout: float) -> void:
	_try_resolve_player()
	if _player != null:
		return

	var elapsed := 0.0
	while _player == null and elapsed < timeout:
		await get_tree().create_timer(0.05).timeout  # 每 50ms 轮询一次
		elapsed += 0.05
		_try_resolve_player()

func _on_anchor_reached() -> void:
	_teardown()
	emit_signal("reached", _anchor)

func _teardown() -> void:
	if _arrow:
		if _arrow.has_method("set_active"):
			_arrow.set_active(false)
		_arrow.queue_free()
		_arrow = null
	if _anchor:
		_anchor.queue_free()
		_anchor = null

## 可选：运行时动态配置（若你不想用 Inspector，也可以在导演里调用）
func configure(arrow: PackedScene, anchor: PackedScene, ui_path: NodePath = NodePath(""), player_node_path: NodePath = NodePath("")) -> void:
	arrow_scene = arrow
	anchor_scene = anchor
	ui_layer_path = ui_path
	player_path = player_node_path
	_ready_resolved = false
	
