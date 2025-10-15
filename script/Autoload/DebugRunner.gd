extends Node
# —— 在 Inspector 可改的参数 ——  
@export var group_name: String = "CampfireDirector"      # 导演组名  
@export var stage_name: String = "stage_ignite"          # 阶段名  
@export var segment_id: String = "courtyard_campfire_scene"  # 整段ID（可选）  
@export var enable_debug_keys: bool = true               # 发布前关掉  

# 动作名字也可改（如果你不用 F 键，改成 J/K 之类）  
@export var run_stage_action: StringName = "debug_run_stage"  
@export var run_segment_action: StringName = "debug_start_segment"  

func _process(_dt: float) -> void:
	if not enable_debug_keys:
		return
	# 单阶段  
	if Input.is_action_just_pressed(run_stage_action):
		_prepare_test_env()
		_run_stage()
	# 整段  
	if Input.is_action_just_pressed(run_segment_action):
		_prepare_test_env()
		_run_segment()

# ===========================
# 🧩 关键新增：伪造前置 + 防抢跑
# ===========================
func _prepare_test_env() -> void:
	if not Engine.has_singleton("StoryManager") and not "StoryManager" in get_tree().root.get_children():
		print("[DebugRunner] 未找到 StoryManager，跳过伪造前置。")
		return

	print("[DebugRunner] 🔧 注入测试前置环境...")

	# —— 1. 标记前面所有段为已完成（防抢跑）——  
	var skip_ids = ["three_dialogic", "courtyard_cameo_albert", "courtyard_cameo_oli", "kaliao_order_wine"]
	for id in skip_ids:
		if not StoryManager.completed.has(id):
			StoryManager.completed[id] = true

	# —— 2. 临时注入关键剧情旗标（叙事前置）——  
	# 表示“卡里奥命令取酒”已完成
	StoryManager.flags["kaliao_order_wine_done"] = true

	# —— 3. 解除剧情锁，确保可手动触发 ——  
	StoryManager.busy = false

	print("[DebugRunner] ✅ 前置注入完成，可安全测试单段/单阶段。")

# ===========================
# 🎬 单阶段调试
# ===========================
func _run_stage() -> void:
	if Engine.has_singleton("StoryManager") or "StoryManager" in get_tree().root.get_children():
		if "debug_run_stage" in StoryManager:
			print("[DebugRunner] ▶ 调用 StoryManager.debug_run_stage ->", group_name, stage_name)
			StoryManager.debug_run_stage(group_name, stage_name)
			return

	# 兜底：直接找导演组  
	var d := get_tree().get_first_node_in_group(group_name)
	if d and d.has_method("run_stage"):
		print("[DebugRunner] ▶ 直接调用导演.run_stage ->", group_name, stage_name)
		d.call("run_stage", stage_name)
	else:
		push_error("[DebugRunner] ❌ 找不到导演组或导演缺少 run_stage: " + group_name)

# ===========================
# 🎞 整段调试
# ===========================
func _run_segment() -> void:
	if Engine.has_singleton("StoryManager") or "StoryManager" in get_tree().root.get_children():
		if "debug_start_segment" in StoryManager:
			print("[DebugRunner] ▶ 调用 StoryManager.debug_start_segment ->", segment_id)
			StoryManager.debug_start_segment(segment_id)
			return
	push_error("[DebugRunner] ❌ 没有 StoryManager.debug_start_segment，或未作为 Autoload 启用")
