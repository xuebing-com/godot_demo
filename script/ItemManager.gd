extends Node
#做什么：统一“刷/销物品”的入口，带去重逻辑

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
