extends Node
#这个脚本主要负责：控制玩家相机+移动
#别的脚本演出中有这样的需求的可以直接调用

var _count:int = 0
var _stack:Array[String] = []     # 可选：记录是谁开了过场，方便调试

func is_active() -> bool:
	return _count > 0

func _player() -> Node:
	var list := get_tree().get_nodes_in_group("player")
	return list[0] if list.size() > 0 else null

func _global_cam() -> Camera2D:
	var list := get_tree().get_nodes_in_group("global_cam")
	if list.size() != 1:
		print("【Cutscene】⚠️ global_cam 数量=", list.size(), " -> ", list)
	return list[0] if list.size() > 0 else null

# —— 进入过场 —— 
func begin(tag:String, target:Node2D=null, freeze_delay:float=0.1) -> void:
	_count += 1
	_stack.push_back(tag)
	print("【Cutscene】 begin:", tag, " count=", _count)

	var p := _player()
	if p:
		if p.has_method("set_controllable"): p.set_controllable(false)
		if p.has_method("set_movement_enabled"): p.set_movement_enabled(false, true)
		if p.has_method("set_camera_active"): p.set_camera_active(false)

	var cam := _global_cam()
	if cam:
		cam.enabled = true
		if target: cam.global_position = target.global_position
		# 下一帧再确认一次，防止被其它脚本覆盖
		await get_tree().process_frame
		cam.enabled = true
		if p and p.has_method("set_camera_active"): p.set_camera_active(false)

	# （可选）告诉 StoryManager：系统处于忙状态
	if Engine.has_singleton("StoryManager"):
		StoryManager.busy = true

	# 轻微延迟，确保镜头&输入稳定
	if freeze_delay > 0:
		await get_tree().create_timer(freeze_delay).timeout

# —— 过场中平移镜头 —— 
func move_focus(target:Node2D, dur:float=0.8) -> void:
	var cam := _global_cam()
	if not cam or not target: return
	var tw := cam.create_tween()
	tw.tween_property(cam, "global_position", target.global_position, dur)
	await tw.finished

# —— 退出过场 —— 
func end(tag:String, pan_back:bool=true, dur:float=1.0) -> void:
	if _count <= 0: return
	_count -= 1
	_stack.erase(tag)
	print("【Cutscene】 end:", tag, " count=", _count)

	if _count > 0:
		return  # 还有别的过场在占用，不归还

	var cam := _global_cam()
	var p := _player()

	if cam and pan_back and p:
		var tw := cam.create_tween()
		tw.tween_property(cam, "global_position", p.global_position, dur)
		await tw.finished

	# 归还相机与控制
	if cam:
		cam.enabled = false
	if p:
		if p.has_method("set_camera_active"): p.set_camera_active(true)
		if p.has_method("set_controllable"):   p.set_controllable(true)
		if p.has_method("set_movement_enabled"): p.set_movement_enabled(true)

	# （可选）清 StoryManager 忙状态
	if Engine.has_singleton("StoryManager"):
		StoryManager.busy = false
