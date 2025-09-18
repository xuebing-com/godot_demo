extends Area2D
#这个脚本主要负责：大厅中的纹章逻辑

@export var interact_action := "interact"  # 你的 E 键映射
@export var pickup_timeline := "follow_choice2"

var _player_in := false

func _ready() -> void:
	body_entered.connect(_on_enter)
	body_exited.connect(_on_exit)

func _on_enter(b: Node) -> void:
	if b.is_in_group("player"):
		_player_in = true
		_show_hint(true)

func _on_exit(b: Node) -> void:
	if b.is_in_group("player"):
		_player_in = false
		_show_hint(false)

func _show_hint(on: bool) -> void:
	var lbl := get_node_or_null("Label") as Label
	if lbl: lbl.visible = on

func _process(_dt: float) -> void:
	if _player_in and Input.is_action_just_pressed(interact_action):
		_pickup()

func _pickup() -> void:
	_show_hint(false)
	Global.has_brooch = true
	queue_free()
	if typeof(Dialogic) != TYPE_NIL and pickup_timeline != "":
		DialogicGuard.start_once(pickup_timeline)
		
	TaskBus.emit_event(&"BROOCH")       # ✅ 可选：勾选用
	TaskBus.emit_event(&"BACK_TO_HALL") # ✅ 观察线收束
		

