extends Node
#这个是全局脚本，负责注册一些东西

#以下是对玩家和卡里奥这两个核心节点的引用，这样的好处是方便以后在任何场景使用他们
#Global.player = player_instance，这就是使用的方法
#Global.kaliao = kaliao_instance
#Global.kaliao.global_position，还可以这样使用
#Global.player.global_position
var player : CharacterBody2D= null
var kaliao : Node = null
var mysteryman :Node =null
var kaliao_choice: String = ""  # follow / return
signal kaliao_left_hall

var kaliao_has_left_hall: bool = false#卡里奥离场，辅助，用于后面的信号监听卡里奥离场信号

var brooch_spawned: bool = false   # 是否已经生成过胸针（防止重复生成）
var has_brooch: bool = false       # 玩家是否已经拾到胸针

var mester_phase: String = ""      # "", "to_study"
var mester_arrived: bool = false   # 大学士是否已到书房门口

var main_choice: String = ""     # 用来记录玩家在父亲书房的最终选择
var story_phase: String = ""     # 当前剧情阶段

signal bedroom_letter_flow_finished   # 卧室内“乌鸦+看信整段流程”完全结束

signal intro_meet_done        # 内庭中，三人汇合对话段完成
var story_flags := {
	"intro_meet_done": false, # 本段是否已经完成（存档/换场也能保持顺序）旗标纪录
}
# （可选）全局过场锁，防并发
var cutscene_busy: bool = false

var kaliao_state = {
	"has_ordered_wine": false,# 检测玩家是否被要求去拿过酒
	"has_talked": false ,# 卡里奥是否已经说过kario_order这段对话
	"should_remove_kario": false,#卡里奥节点在内庭没被删除
	"has_taken_letter": false, # 是否已经触发夺信事件
	"should_kaliao_move_to_player": false, # 是否应该自动靠近玩家
	"kaliao_has_reached_player": false ,# 是否已经到达玩家身边
}

#新增一个“重置函数”（以后进大厅、重玩流程会用到）
#用于卡里奥离开大厅
func reset_hall_choice_state() -> void:
	kaliao_has_left_hall = false

#字面意思，就是演出时演员们的ysort前后遮挡关系
# 找到当前场景里的 ActorsLayer（优先按组找，兜底按名字找）
func get_actors_layer() -> Node:
	var cs := get_tree().current_scene
	if cs == null:
		return null
	# 优先：组名
	var arr := get_tree().get_nodes_in_group("actors_layer")
	if arr.size() > 0:
		return arr[0]
	# 兜底：节点名
	return cs.get_node_or_null("ActorsLayer")

#（可选）一个便捷方法：把节点挂到 ActorsLayer；找不到就挂到 current_scene
func add_to_actors_layer(n: Node) -> void:
	var layer := get_actors_layer()
	if layer:
		layer.add_child(n)
	else:
		var cs := get_tree().current_scene
		if cs:
			cs.add_child(n)
