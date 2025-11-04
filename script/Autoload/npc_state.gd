extends Node
#这个脚本主要负责：卡里奥状态机注册？（目前是）

class_name NPCState

enum KaliaoState {
	IDLE,
	WALK_ROUTE,
	WALK_TO_PLAYER,
	WALK_AND_TALK,
	TRIGGER_DIALOG,
	WAITING_DIALOG_FINISH,
	DELETE,
	LEAVE_TO_BASEMENT#夺信后离开去地下室
}

# 当前状态
var current_state: int = KaliaoState.IDLE

# 全局设置状态的方法
func set_state(new_state: int) -> void:
	current_state = new_state
	print("【kaliao】状态切换为: ", current_state)  # 输出状态切换
