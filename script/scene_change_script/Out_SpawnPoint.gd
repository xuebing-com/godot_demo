extends Marker2D

# 给这个标记点起个唯一ID（类似门牌号）
@export var spawn_id: String = ""

func _ready():
	# 把自己加入"出生点"小组，便于批量管理
	add_to_group("spawn_points")
	
	 # 打印信息方便调试
	print("出生点注册: ", name, " ID: ", spawn_id, " 位置: ", global_position)
	
	
# 🔥 新增：提供获取ID的方法 🔥
func get_spawn_id() -> String:
	return spawn_id	
