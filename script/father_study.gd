extends Node

const MESTER_SCENE: PackedScene = preload("res://sence/people sence/mester.tscn")
@export var mester_marker_path: NodePath = ^"mester_pos"   # 可在面板改路径

var mester: CharacterBody2D = null

func _ready() -> void:
	# 只在“去书房”阶段才实例化大学士
	if Global.mester_phase != "to_study":
		return

	# 等一帧，确保本场景节点都挂好
	await get_tree().process_frame

	# 找 marker（更稳：用 get_node_or_null）
	var marker := get_node_or_null(mester_marker_path) as Marker2D
	if marker == null:
		push_error("[FatherStudy] 找不到 marker: %s" % String(mester_marker_path))
		return

	# 实例化大学士并挂到“真正的当前场景”下；若拿不到则退回挂到自己
	mester = MESTER_SCENE.instantiate()
	var parent = SceneManager.current_scene if (typeof(SceneManager) != TYPE_NIL and SceneManager.current_scene) else self
	parent.add_child(mester)

	# 放到 marker 位置并朝下
	(mester as Node).call("spawn_at", marker.global_position, true)

	# 关闭剧情门锁 & 推进阶段
	_set_cutscene_doors_locked(false)
	Global.mester_phase = "at_study"   # 或根据后续需求设为 "" 等
	print("[FatherStudy] Mester spawned at ", marker.global_position)

func _set_cutscene_doors_locked(on: bool) -> void:
	var doors := get_tree().get_nodes_in_group("cutscene_doors")
	for d in doors:
		if d.has_variable("door_locked_for_cutscene"):
			d.door_locked_for_cutscene = on
