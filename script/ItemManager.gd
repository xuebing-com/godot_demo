extends Node
#这个脚本主要负责：统一“刷/销物品”的入口，带去重逻辑

# 通用：用 key 做一次性刷新的标记（比如 "brooch_basement"）
var _spawned_flags := {}

func ensure_once(key: String, action: Callable) -> bool:
	if _spawned_flags.get(key, false):
		return false
	_spawned_flags[key] = true
	action.call()
	return true

# === 胸针：生成 ===
func spawn_brooch(pos: Vector2, parent: Node) -> void:
	if Global.has_brooch:
		print("【ItemManager】 已经拾到胸针，不再生成")
		return
	if Global.brooch_spawned:
		print("【ItemManager】 胸针已生成过（会复用已有实例或保持为空）")
		return

	var path := "res://sence/Items/Brooch.tscn"  # 👈 用编辑器 Copy Path 替换
	var ps := load(path)
	if ps == null:
		push_error("【ItemManager】 ❌ 胸针资源路径错误：" + path)
		return

	var brooch := (ps as PackedScene).instantiate() as Node2D
	brooch.global_position = pos
	(parent if parent else get_tree().current_scene).add_child(brooch)
	if brooch is CanvasItem:
		(brooch as CanvasItem).z_index = 50

	Global.brooch_spawned = true
	print("【ItemManager】 ✅ 胸针已生成 @", pos)
	
# === 纹章：生成 ===
func spawn_seal(pos: Vector2, parent: Node, once_key: String = "seal_default") -> void:
	# 如果你以后在 Global 里加 has_seal，可放开下面两行做“已拾取不再生成”的硬判断
	if "has_seal" in Global and Global.has_seal:
		print("【ItemManager】 已经拾到纹章，不再生成")
		return
	if not ensure_once(once_key, func() -> void: _do_spawn_seal(pos, parent)):
		print("【ItemManager】 纹章已按 key='", once_key, "' 生成过，本次跳过")
		return

func _do_spawn_seal(pos: Vector2, parent: Node) -> void:
	var path := "res://sence/Items/seal.tscn"
	var ps := load(path)
	if ps == null:
		push_error("【ItemManager】 ❌ 纹章资源路径错误：" + path)
		return
	var seal := (ps as PackedScene).instantiate() as Node2D
	seal.global_position = pos
	(parent if parent else get_tree().current_scene).add_child(seal)
	if seal is CanvasItem:
		(seal as CanvasItem).z_index = 50
	print("【ItemManager】 ✅ 纹章已生成 @", pos)
