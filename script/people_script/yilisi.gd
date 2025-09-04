extends Sprite2D

@export var character_name = "伊莉丝"

func _ready():
	add_to_group("dialogue_npc")
	var marker = $Marker2D
	DialogueManager.register_character(character_name.strip_edges(), marker)
	print("✅ 注册角色：", character_name, marker)
