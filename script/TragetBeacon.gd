extends Node2D
#这个脚本主要负责：终点信标

signal reached                  # 玩家进入范围
signal target_screen_visible(is_visible: bool)  # 目标是否在屏内（给箭头用）

@onready var area: Area2D = $Area2D
@onready var notifier: VisibleOnScreenNotifier2D = $VisibleOnScreenNotifier2D

func _ready() -> void:
	# 玩家进入范围 → 视为“到达”
	area.body_entered.connect(_on_area_body_entered)
	# 屏内/屏外变化 → 通知箭头
	notifier.screen_entered.connect(func(): emit_signal("target_screen_visible", true))
	notifier.screen_exited.connect(func(): emit_signal("target_screen_visible", false))

func _on_area_body_entered(body: Node) -> void:
	if body.is_in_group("player"):          # 你之前已经把玩家加入了 "player" 组
		emit_signal("reached")
		# —— 可选：只触发一次（避免二次进入再次触发）
		area.set_deferred("monitoring", false)
