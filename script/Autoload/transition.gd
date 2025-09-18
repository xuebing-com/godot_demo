extends CanvasLayer
#这个脚本是场景切换时淡出淡入动画

signal animation_finished

# 声明变量但不初始化，声明动画控制器，但还没有具体指向
var animation_player: AnimationPlayer

func _ready():
	# 🔥 正确获取动画播放器 🔥
	# 使用完整路径+find_child保险
	animation_player = $ColorRect/AnimationPlayer if has_node("ColorRect/AnimationPlayer")else find_child("AnimatinPlayer",true,false)
	
	# 检查是否成功获取
	if animation_player:
		print("【transition】✅ 成功获取动画播放器")
		# 连接动画完成信号
		animation_player.connect("animation_finished", _on_animation_finished)
	else:
		push_error("❌ 无法找到动画播放器！请检查节点路径")

# 淡出动画（屏幕变黑）
func fade_out():
	if animation_player:
		animation_player.play("fade_out")
	else:
		print("【transition】⚠️ 无法播放淡出动画 - 动画播放器无效")

# 淡入动画（屏幕恢复）
func fade_in():
	if animation_player:
		animation_player.play("fade_in")
	else:
		print("【transition】⚠️ 无法播放淡入动画 - 动画播放器无效")

# 动画完成回调
func _on_animation_finished(anim_name):
	emit_signal("animation_finished")#播放完后放出信号，其他脚本可以监听这个信号进行下一步操作
	print("【transition】动画完成: ", anim_name)
