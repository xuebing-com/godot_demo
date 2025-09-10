extends Node
class_name NPCState

enum KaliaoState {
	IDLE,
	WALK_ROUTE,
	WALK_TO_PLAYER,
	TRIGGER_DIALOG,
	WAITING_DIALOG_FINISH,
	DELETE,
	LEAVE_TO_BASEMENT#夺信后离开去地下室
}
