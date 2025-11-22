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

