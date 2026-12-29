extends RefCounted
## Schedule a single engine decision at a time. Only public feedback is
## summarized here. Never read the computer's options or hidden cards.
const LABELS:=["慢速","标准","快速"]
const SCALE:=[1.55,1.0,0.51]
var paused:=false
var seconds:=1.45
var caption:=""
var _actions:Array[String]=[]
var _effects:Array[String]=[]
var _skills:Array[String]=[]
var _listening:=false


func clear() -> void:
	paused=false
	caption=""
	seconds=1.45
	_listening=false
	_actions.clear()
	_effects.clear()
	_skills.clear()


func begin() -> void:
	_actions.clear()
	_effects.clear()
	_skills.clear()
	_listening=true


func event(kind:String,source:int,target:int,title:String,value:int,element:String,b) -> void:
	if not _listening or target not in range(6):return
	var to:String=b._name(target)
	var who:String=b._name(source) if source in range(6) else ""
	match kind:
		"turn":_actions.append(to+" 开始行动")
		"use":
			if title not in b.Cards.DATA:return
			var action:="使用"
			if b.Cards.DATA[title][1] in b.GEAR:action="装备"
			elif title in ["南蛮入侵","万箭齐发","五谷丰登","桃园结义"]:action="对全场使用"
			elif source!=target:action="对 "+to+" 使用"
			elif title in b.ATTACKS or title=="无懈可击":action="打出"
			_actions.append(who+" "+action+"【"+title+"】")
		"dodge":_effects.append(to+" 成功闪避")
		"damage":_effects.append("%s 受到 %d 点%s伤害"%[to,value,element if element!="普通" else ""])
		"loss":_effects.append("%s 失去 %d 点体力"%[to,value])
		"heal":_effects.append("%s 回复 %d 点体力"%[to,value])
		"draw":_effects.append("%s 摸 %d 张牌"%[to,value])


func skill(seat:int,title:String,b) -> void:
	if _listening and seat in range(6):_skills.append(b._name(seat)+" 发动【"+title+"】")


func finish(b,from_line:int) -> void:
	_listening=false
	var lines:=_actions+_skills+_effects
	var logged:bool=b.log_lines.size()>from_line
	if logged:
		var last:String=b.log_lines.back()
		if lines.is_empty() or "无效" in last or "免疫" in last or "阵亡" in last or ("弃置" in last and _effects.is_empty()):
			lines.append(last)
	if not lines.is_empty():
		if lines.size()>3:lines=[lines.front(),"另有 %d 项结算"%(lines.size()-2),lines.back()]
		caption="    ·    ".join(lines)
	# A private sub-choice must not erase the last action or cost as much
	# time as a publicly visible play.
	seconds=0.68 if lines.is_empty() else 1.45+minf(0.85,0.25*(lines.size()-1)+0.1*maxi(0,_effects.size()-1))


func delay(speed:int) -> float:
	return maxf(0.48,seconds*SCALE[speed])


func paint(ui,fallback:String) -> void:
	var board=ui.board
	var title:=caption if caption!="" else fallback
	ui.draw_rect(Rect2(51,571,1338,42),Color("092027ed"))
	ui.draw_rect(Rect2(52,574,122,36),Color("203a3b"))
	ui._word("已暂停" if paused else "电脑 · "+LABELS[ui.ai_speed],Rect2(53,574,120,36),17,board.GOLD)
	ui._word(title,Rect2(195,571,878,42),20,board.SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._press("pause_ai","继续" if paused else "暂停",Rect2(1108,573,132,38),paused,17)
	ui._press("step_ai","下一步",Rect2(1252,573,132,38),false,17)
