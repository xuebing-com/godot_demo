extends Node2D

@onready var player_ref = Global.player

@export var letter_node_path: NodePath = ^"crow_letter"
@export var dialog_timeline: StringName = "crow_letter"# 也可以填路径 res://dialogic/timeline/crow_letter.dtl
@export var sprite_node_path: NodePath = ^"sprite"

var letter_ref: Node = null
var finished := false
var _sprite: Node = null

var _released := false   # 只释放一次，避免重复

func set_spawn_pos(p: Vector2) -> void:
	global_position = p

func _ready():
	_sprite = get_node_or_null(sprite_node_path)
	if _sprite and "play" in _sprite:
		_sprite.play("idle")

	letter_ref = get_node_or_null(letter_node_path)
	if letter_ref:
		if not letter_ref.is_connected("letter_closed", Callable(self, "_on_letter_closed")):
			letter_ref.connect("letter_closed", Callable(self, "_on_letter_closed"))
		print("【CrowPostman】connected to letter_closed")
	else:
		push_warning("【CrowPostman】letter node not found at path: " + str(letter_node_path))

func _on_letter_closed():
	if finished: return
	finished = true
	print("【CrowPostman】on_letter_closed → start dialog")

	if player_ref and player_ref.has_method("set_movement_enabled"):
		player_ref.set_movement_enabled(false, true)

	_start_dialog_or_fallback()

func _start_dialog_or_fallback():
	var dt := String(dialog_timeline)
	var started := false

	# 支持两种写法：1) 时间线名 2) 资源路径
	if dt.begins_with("res://"):
		if ResourceLoader.exists(dt):
			if Dialogic.has_method("start_from_resource"):
				Dialogic.start_from_resource(load(dt))
			else:
				Dialogic.start(dt) # 某些版本也接受路径字符串
			started = true
		else:
			push_warning("【CrowPostman】timeline path not found: " + dt)
	else:
		# 作为“时间线名”启动
		if Dialogic.has_method("start"):
			Dialogic.start(dt)
			started = true

	if started:
		print("【CrowPostman】Dialogic started with:", dt)
		if Dialogic.has_signal("signal_event"):
			Dialogic.connect("signal_event", Callable(self, "_on_dialogic_event"), CONNECT_ONE_SHOT)
		# 保险：5 秒内若没等到 exit，则自动收尾，避免卡死
		_auto_fallback_after(5.0)
	else:
		push_warning("【CrowPostman】failed to start dialog, fallback fly away")
		_fly_away()

func _auto_fallback_after(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	if finished and is_instance_valid(self):
		_release_player_once()   # ← 兜底也解禁
		_fly_away()

func _on_dialogic_event(payload):
	print("【CrowPostman】dialog event:", payload)
	var leave := false
	if typeof(payload) == TYPE_STRING and payload == "exit":
		leave = true
	elif typeof(payload) == TYPE_DICTIONARY and payload.get("exit", false):
		leave = true
	if not leave: return
		
	_release_player_once()   # ← 对话结束这刻统一解禁
	_fly_away()

func _fly_away():
	_release_player_once()   # ← 任意路径进入起飞前都确保解禁
	print("【CrowPostman】fly_away")
	if _sprite and "play" in _sprite:
		if _sprite.sprite_frames and _sprite.sprite_frames.has_animation("takeoff"):
			_sprite.play("takeoff")
			await get_tree().create_timer(0.2).timeout
		if _sprite.sprite_frames and _sprite.sprite_frames.has_animation("flyloop"):
			_sprite.play("flyloop")

	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y - 120.0, 0.7)
	if self is CanvasItem:
		tw.parallel().tween_property(self, "modulate:a", 0.0, 0.7)
	await tw.finished
	queue_free()

func _release_player_once():
	if _released: return
	_released = true

	if Global.player == null or not is_instance_valid(Global.player):
		push_warning("【CrowPostman】release skipped: Global.player is null")
		return

	Global.player.set_movement_enabled(true, true)
	Global.player.can_move = true
	if "in_cutscene" in Global.player:
		Global.player.in_cutscene = false

	if Global.player.has_method("force_idle"):
		Global.player.force_idle()
	if Global.player.has_method("set_camera_active"):
		Global.player.set_camera_active(true)

	print("【CrowPostman】released → can_move=", Global.player.can_move)
	
	# 释放玩家后，立刻发信号（不在这里等待）
	Global.emit_signal("bedroom_letter_flow_finished")

	print("【CrowPostman】emit bedroom_letter_flow_finished")

	# 3) 仍在卧室才继续（玩家若已离开/切场，就别启动后续演出）
	#var cs := get_tree().current_scene
	#if cs == null or not cs.has_method("get_scene_file_path"):
		#return
	#if not cs.get_scene_file_path().ends_with("player_bedroom.tscn"):
		#return
	
	#乌鸦演出结束，开始大学士的演出，调用信号
	#Global.emit_signal("bedroom_letter_flow_finished")

