extends Node

signal tip_changed(text: String)   # 提示文本更新时发出

# 事件常量（减少拼写错误）
const EVT_WINE_TAKEN        = &"WINE_TAKEN"
const EVT_CORPSE_FOUND      = &"CORPSE_FOUND"
const EVT_RETURNED_HALL     = &"RETURNED_TO_HALL"
const EVT_TALK_ILIS_DONE    = &"TALK_ILIS_DONE"
const EVT_BANQUET_DONE      = &"BANQUET_DONE"
const EVT_LETTER_FOUND      = &"LETTER_FOUND"
const EVT_CHOICE_SELECTED   = &"CHOICE_SELECTED"   # payload: {"choice": "follow"|"seat"}
const EVT_CHOICE            = &"CHOICE"            # 到达“选择点”（大厅/地下室都可复用）
const EVT_EAVESDROP        = &"EAVESDROP"          # 选择：偷听
const EVT_OBSERVE          = &"OBSERVE"            # 选择：静观其变
const EVT_BROOCH           = &"BROOCH"
const EVT_FIND_SOUND       = &"FIND_SOUND"      #选择：回座位 > 开启“寻找声音来源”
const EVT_BACK_TO_HALL   = &"BACK_TO_HALL"  # 🆕 收束事件

# 阶段ID（StringName，读起来直观）
const ST_GO_KITCHEN     = &"GO_KITCHEN"#去厨房
const ST_SEE_CORPSE     = &"SEE_CORPSE"#看见尸体
const ST_RETURN_HALL    = &"RETURN_HALL"#回到大厅
const ST_TALK_ILIS      = &"TALK_ILIS"#和伊莉丝对话
const ST_WATCH_QUARREL  = &"WATCH_QUARREL"#对人对话
const ST_FIND_LETTER    = &"FIND_LETTER"#找到隐藏的信
const ST_FOLLOW         = &"FOLLOW"#选择：跟随他
const ST_SEAT           = &"SEAT"#选择：回座位
const ST_CHOICE         = &"CHOICE"#选择：跟随他>选择
const ST_EAVESDROP	    =&"EAVESDROP"#选择：跟随他>选择：偷听
const ST_OBSERVE        = &"OBSERVE"#选择：跟随他>选择：静观其变
const ST_BROOCH         = &"BROOCH"#选择：跟随他>选择：静观其变>	拾取胸针
const ST_DONE           = &"DONE"
const ST_NONE           = &"NONE"
const ST_FIND_SOUND      = &"FIND_SOUND"#选择：回座位>寻找声音来源
const ST_BACK_TO_HALL    = &"BACK_TO_HALL"  # 🆕 收束阶段

var _stage: StringName = ST_NONE   # 当前所处阶段

# 每个阶段的“提示文本”和“事件→下阶段”映射
var STAGES := {
	ST_GO_KITCHEN: {
		"text": "前往厨房取酒（按E拿取）。",
		"transitions": { str(EVT_WINE_TAKEN): ST_SEE_CORPSE }
	},
	ST_SEE_CORPSE: {
		"text": "离开厨房的路上留意动静（触发发现尸体）。",
		"transitions": { str(EVT_CORPSE_FOUND): ST_RETURN_HALL }
	},
	ST_RETURN_HALL: {
		"text": "回到大厅。",
		"transitions": { str(EVT_RETURNED_HALL): ST_TALK_ILIS }
	},
	ST_TALK_ILIS: {
		"text": "与伊莉丝对话。",
		"transitions": { str(EVT_TALK_ILIS_DONE): ST_WATCH_QUARREL }
	},
	ST_WATCH_QUARREL: {
		"text": "观看宴会争吵（剧情）。",
		"transitions": { str(EVT_BANQUET_DONE): ST_FIND_LETTER }
	},
	ST_FIND_LETTER: {
		"text": "在大厅寻找隐藏信件。",
		"transitions": { str(EVT_LETTER_FOUND): &"BRANCH" }  # 进入分支判定
	},
	ST_FOLLOW: {
		"text": "选择：跟上卡里奥，去地下室",
		"transitions": {}  # 先不做后续条件，MVP到此即可
	},
	ST_SEAT: {
		"text": "选择：回到座位。",
		"transitions": {str(EVT_FIND_SOUND): ST_FIND_SOUND}#对话结束后进入“寻找声音来源”
	},
	ST_CHOICE: {
		"text": "选择",
		"transitions": {}
	},
	ST_EAVESDROP: {
		"text": "选择:偷听",
		"transitions": {}
	},
	ST_OBSERVE: {
		"text": "选择：静观其变",
		"transitions": {}
	},
	ST_BROOCH: {
		"text": "找到掉落的胸针",
		"transitions": {}
	},
	ST_FIND_SOUND: {
	"text": "寻找声音来源",
	"transitions": {}  # 先不做后续条件，MVP到此
	},
	ST_BACK_TO_HALL: {
	"text": "回到大厅。",
	"transitions": {}
	},
	
}

func _ready() -> void:
	TaskBus.connect("game_event", Callable(self, "_on_game_event"))
	# 你想从“去拿酒”开始就提示的话：
	activate(ST_GO_KITCHEN)

func activate(start_stage: StringName) -> void:
	_stage = start_stage
	_emit_tip()

func get_current_tip() -> String:
	if _stage == ST_NONE or _stage == ST_DONE:
		return ""
	var st = STAGES.get(_stage)
	return st["text"] if st else ""

@warning_ignore("shadowed_variable_base_class")

func _on_game_event(name: StringName, payload: Dictionary) -> void:
	#  —— 地下室旧流程的特判分支：在 FIND_LETTER 收到 LETTER_FOUND 后进入“根据选择定阶段”
	if _stage == ST_FIND_LETTER and name == EVT_LETTER_FOUND:
		# 下一步等待 UI/对话做出选择；先不立刻变更提示，等CHOICE_SELECTED
		# 也可以在此临时显示“做出选择”，这里保持简洁：直接等待选择事件
		return

	if name == EVT_CHOICE_SELECTED and (_stage == ST_FIND_LETTER):
		var choice := str(payload.get("choice", ""))
		if choice == "follow":
			_stage = ST_FOLLOW
			_emit_tip()
		elif choice == "seat":
			_stage = ST_SEAT
			_emit_tip()
		return
	print("【TaskSystem】 recv", name)

	#—— 线性推进（优先级在前）：如果当前阶段定义了 transitions，则先尝试走映射 ——
	var st = STAGES.get(_stage, null)
	if st:
		var trans: Dictionary = st["transitions"]
		if trans.has(str(name)):
			_stage = trans[str(name)]
			# BRANCH 这种占位写法：如果你在 STAGES 里写了 &"BRANCH"，这里接到就是 BRANCH
			# 但我们上面选择用“等 EVT_CHOICE_SELECTED 再落位”，所以避免直接进BRANCH态。
			# 因此，如果跳到不存在的阶段，直接忽略。
			if not STAGES.has(_stage):
				return
			_emit_tip()
			return  # 已处理，直接返回
			
	# —— 选择三段式（两条线复用），加阶段门槛 —— 

	# 进入“选择”页：允许从回座线/寻找声音来源/跟随 三个阶段进来
	if name == EVT_CHOICE and (_stage == ST_SEAT or _stage == ST_FIND_SOUND or _stage == ST_FOLLOW):
		_stage = ST_CHOICE
		_emit_tip()
		return

	# 选择“偷听”：只在“选择页”吃
	if name == EVT_EAVESDROP and _stage == ST_CHOICE:
		_stage = ST_EAVESDROP
		_emit_tip()
		return

	# 选择“静观其变”：只在“选择页”吃
	if name == EVT_OBSERVE and _stage == ST_CHOICE:
		_stage = ST_BROOCH  # 直接切主目标为：寻找掉落的胸针/纹章
		_emit_tip()
		return

	# （可选）拾取胸针/纹章：两线共用
	if name == EVT_BROOCH:
		# 这行可只刷新 UI 勾选；收束交给 BACK_TO_HALL
		_emit_tip()
		return

	# —— 统一收束：偷听在对白完毕后；观察在拾取后 —— 
	if name == EVT_BACK_TO_HALL and (_stage == ST_EAVESDROP or _stage == ST_BROOCH):
		_stage = ST_BACK_TO_HALL
		_emit_tip()
		return

func _emit_tip() -> void:
	emit_signal("tip_changed", get_current_tip())
	

