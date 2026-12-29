extends RefCounted
signal skill_triggered(seat: int, title: String)
# Only committed, table-visible consequences. Updates refine the same skill,
# without replaying its sound or recording it as a second activation.
signal skill_presented(seat: int, title: String, targets: Array, effect: String, revision: bool)
signal skill_revealed(seat: int, title: String, detail: String)
signal card_resolved(source: int, target: int, card_name: String, hp_delta: int)
signal judgment_revealed(seat: int, why: String, card: Dictionary)
# Only the single face shown for 火攻 is public. Never include a physical ID,
# the target's remaining hand, or the source's available discards here.
signal fire_revealed(source: int, target: int, reveal: Dictionary, suit: String)
# Final, public outcomes. Preserve the printed face and effective suit separately.
signal verdict(seat: int, why: String, face: Dictionary, suit: String, result: String, good: bool)
signal armor_blocked(source: int, target: int, armor: String, title: String)
signal response_skipped(seat: int, text: String)
# Public, instantaneous events. Never expose a hand, a drawn face or prompt
# choices here. No game action waits for an animation to finish.
signal feedback(kind: String, source: int, target: int, caption: String, value: int, element: String)
# Count commits separately, even when a response is immediately replaced.
signal hand_changed(seat: int, before: int, after: int)
# Committed public zone changes only. A delayed verdict has no current
# caster (-1). A card taken from a hand never carries an identity here.
signal zone_result(kind: String, source: int, target: int, title: String, zone: String, detail: String)
## Seats 0–2 belong to player one, 3–5 to player two or the CPU.
## An action group is one commander or all surviving vanguards of one team.

const Bluff=preload("res://bluff.gd")
const Warriors=preload("res://warriors.gd")
const Stages=preload("res://stages.gd")
const Actives=preload("res://actives.gd")
const Hooks=preload("res://hooks.gd")
const NAMES=Warriors.NAMES
const SKILLS=Warriors.SKILLS
const BASE_HP=Warriors.BASE_HP
const Cards = preload("res://cards.gd")
const Tactics = preload("res://stratagems.gd")
const Advisor = preload("res://adviser.gd")
const ATTACKS = ["杀", "火杀", "雷杀"]
const DAMAGE_TYPES = {"杀":"普通", "火杀":"火焰", "雷杀":"雷电", "火攻":"火焰"}
const GEAR = ["武器", "防具", "进攻坐骑", "防御坐骑"]
const RULES: String = """从67名中随机亮出16名，随机分阵营。爆方先选，依次取1、2、2、2、2、2、2、2、1名，各得8人。
双方各选3人上阵。主将体力上限加1，主将阵亡或认输即落败。每名武将起手4张。
风方指定哪方主将开局，此后每轮交换先手。双方交替行动，主将和先锋各算一组。
两先锋自选先后并连续行动。未行动的角色牌竖放，行动后横放。阵亡角色跳过。
准备、判定、摸牌、出牌、弃牌、结束。通常摸2张。点结束出牌或按空格。超出手牌上限时，选好要弃的牌再确认。
杀、火杀、雷杀共用出牌阶段的1次攻击。诸葛连弩加3次。响应打出不占次数。
群体牌按出牌人看到的桌面选方向。顺时针沿下排向左、上排向右，逆时针相反。
按存活座次取较短距离，算入坐骑和技能。武器只改攻击范围，顺手牵羊、兵粮寸断要求距离≤1。
南蛮入侵、万箭齐发、桃园结义、五谷丰登点牌后选择方向。其他效果从当前回合角色起按固定座次结算。
点亮起的角色开始行动。只剩一人可动时自动开始。装备和仅能自用的桃、酒、无中生有点牌即用。
延时锦囊后放先判。判定前可用【无懈可击】。每张【无懈可击】只抵消对一人的效果，也可以抵消另一张【无懈可击】。
连环状态与行动分开记录。火焰和雷电传给其他连环角色后解除连环。重铸不算用牌。
体力≤0时须救至1点。桃能救人，酒只救自己。先锋阵亡弃光三区的牌，击杀者摸2张。"""

signal answered(index: int)
const COMMANDERS = [1, 4]

var heroes: Array = []
var hp: Array = []
var max_hp: Array = []
var hands: Array = []
var equipment: Array = []
var judgments: Array = []
var acted: Array = []
var log_lines: Array = []
var deck: Array = []
var discard: Array = []
var wind_side: int = 0
var followup: bool = false
var side: int = 0
var active: int = -1
var round_no: int = 1
var winner: int = -1
var finish_reason: String = ""
var phase := "开局"
var round_first := 0
var _clockwise: Array = []
# The two rows swap on a handoff, without mirroring the columns.
# -1 fixes a shared-screen play to the caster's view through interruptions.
var table_bottom := 0
var chained: Array = []
var pending: Dictionary = {}
var dying := -1
var skipped := false
var boosted := false
var _spent_stimulant := false
var _attacks := 0
var _actions := 0
var _busy := false

var _rng := RandomNumberGenerator.new()
var _opening: bool = true
# Only choices made before a skill is announced are reversible. No hidden
# information or game effects may be produced while this draft is open.
var _choosing_skill := ""
var _skill_steps: Array = []
var _spear_target := -1


# Per-match and per-turn state is indexed by seat, never by the viewer.
var state := []
var turn := []
var piles := []
var frame := {}
var _losses := []
var _flushing := false
var _phase_hurt := false
var _extra:=0
var extra_active:=false
var _prior_follow:=false
var _wine:=0

func skill_cue(i:int,title:String,targets:Array,effect:String) -> void:
	skill_triggered.emit(i,title)
	skill_followup(i,title,targets,effect)


# A later application of an ongoing buff has its own effect, but does
# not repeat the original activation sound or alter the CPU delay.
func skill_followup(i:int,title:String,targets:Array,effect:String) -> void:
	skill_presented.emit(i,title,targets.duplicate(),effect,false)


func skill_update(i:int,title:String,targets:Array,effect:String) -> void:
	skill_presented.emit(i,title,targets.duplicate(),effect,true)


func extra_turn(i:int) -> void:
	if i==active and hp[i]>0:_extra+=1

func enabled(i:int) -> bool:
	return i>=0 and i<state.size() and not state[i].get("severed",false) and not (state[i].get("resent",false) and hp[i]<=1)

func bin_card(c:Dictionary) -> void:
	if c.is_empty():return
	discard.append(c)
	if active>=0 and c.get("suit","")!="":turn[active].discard_suits[c.suit]=true

func bin_cards(cards:Array) -> void:
	for c in cards:bin_card(c)

func discarded(i:int,c:Dictionary) -> void:
	bin_card(c)
	if has_skill(i,"韩浩史涣") and c.kind=="基本" and not Cards.red(c):
		_losses.append([i,"慎断",c])


func _reset_turn() -> void:
	turn.clear()
	_phase_hurt=false
	for i in 6:
		turn.append({"discard_suits":{},"basics":[], "dealt":false, "craft":0, "blocked":[], "gained":{}, "stored":[], "hurt":0, "silent":false, "near":-1, "roar":0, "red":0})


func has_skill(i:int, hero:String) -> bool:
	return enabled(i) and winner==-1 and (hp[i]>0 or dying==i) and _name(i)==hero and not turn[i].silent


func male(i:int) -> bool:
	return heroes[i] not in Warriors.FEMALE


func suit(i:int, c:Dictionary) -> String:
	var s:String=c.get("suit","")
	return "红桃" if s=="黑桃" and enabled(i) and _name(i)=="小乔" else s


func can_target(i:int, to:int) -> bool:
	return winner==-1 and to>=0 and hp[to]>0 and to not in turn[i].blocked


func is_empty_city(i:int) -> bool:
	return enabled(i) and _name(i)=="诸葛亮" and hands[i].is_empty()


func confirm(i:int,prompt:String,want:=true) -> bool:
	if winner!=-1:return false
	var result:=await _ask(i,"skill",prompt,["发动","放弃"],[],0 if want else 1)
	return winner==-1 and result==0


func choose(i:int,prompt:String,seats:Array,best:int,allow_skip:=false,selected:Array=[],undoable:=false,skip_label:="结束选择",separate_cancel:=false) -> int:
	if seats.is_empty() or winner!=-1:return -1
	var labels:=[]
	for j in seats:
		labels.append("%s · %s  %d/%d" % ["己方" if _team(i)==_team(j) else "对方",_name(j),hp[j],max_hp[j]])
	# Only provisional multi-target declarations can be reversed. Preserve
	# the normal choices' indices so the bot never selects an undo action.
	var undo:Array=selected.duplicate() if undoable else []
	for j in undo:labels.append("取消选择 · "+_name(j))
	if allow_skip:labels.append(skip_label)
	var pick:=seats.find(best)
	if pick<0:pick=labels.size()-1 if allow_skip else 0
	var context:={"seats":seats+undo,"selected_seats":selected.duplicate(),"undo_seats":undo}
	if allow_skip:context.seats.append(-1)
	if separate_cancel:
		# Finish the current group (-1) or abandon all costs and targets (-2).
		labels.append("取消发动")
		context.seats.append(-2)
	var answer:=await _ask(i,"person",prompt,labels,[],pick,context)
	return context.seats[answer] if winner==-1 else -1


func gain(i:int,c:Dictionary) -> void:
	if c.is_empty():return
	if hp[i]<=0 and dying!=i:
		bin_card(c)
		return
	hands[i].append(c)
	hand_changed.emit(i,hands[i].size()-1,hands[i].size())
	if active==i and enabled(i) and _name(i)=="李严":turn[i].gained[c.id]=true


func take_hand(i:int,c:Dictionary) -> Dictionary:
	var j:int=hands[i].find(c)
	return _remove_zone(i,"手牌",j) if j>=0 else {}


func flush_losses() -> void:
	if _flushing:return
	_flushing=true
	while winner==-1 and not _losses.is_empty():
		var event:Array=_losses.pop_front()
		var who:int=event[0]
		if hp[who]<=0:continue
		if event[1]=="慎断":
			await Bluff.shenduan(self,who,event[2])
		elif event[1]=="装备":
			await Stages.gear_lost(self,who)
		else:
			await Stages.empty_hand(self,who,event[2])
	_flushing=false


func hand_limit(i:int) -> int:
	return maxi(0,_base_limit(i)+int(turn[i].get("mingjian",0))-int(turn[i].get("jishe",0)))

func _base_limit(i:int) -> int:
	if not enabled(i):return hp[i]
	if _name(i)=="界周瑜" or (_name(i)=="孙策" and state[i].awake):return max_hp[i]
	if _name(i)=="李严":
		var gained:int=hands[i].filter(func(c):return turn[i].gained.has(c.id)).size()
		return hp[i]+gained
	return hp[i]


func _release(i:int) -> void:
	for c in turn[i].stored:gain(i,c)
	turn[i].stored.clear()


func stash(i:int,c:Dictionary) -> void:
	turn[i].stored.append(c)


func judge_card(i:int,why:String) -> Dictionary:
	var c:=_top()
	if c.is_empty():return {}
	for j in resolution_order():
		if not has_skill(j,"界司马懿"):continue
		var cards:Array=hands[j]+equipment[j]
		if cards.is_empty():continue
		var friendly:=_team(j)==_team(i)
		var good:=func(x):
			var s:=suit(i,x)
			match why:
				"兵粮寸断":return s=="梅花"
				"乐不思蜀":return s=="红桃"
				"洛神":return s in ["黑桃","梅花"]
				_:return s in ["红桃","方块"]
		cards.sort_custom(func(a,b):return good.call(a)==friendly and good.call(b)!=friendly)
		var want:bool=good.call(c)!=friendly and good.call(cards[0])==friendly
		var labels:=cards.map(func(x):return x.name+" "+Cards.mark(x))
		labels.append("不替换")
		var context:={"judgment":c.duplicate(),"target":i,"title":why}
		var k:=await _ask(j,"replace","鬼才 · %s的%s判定为%s%s，可打出一张牌替换"%[_name(i),why,Cards.mark(c),c.name],labels,cards,0 if want else cards.size(),context)
		if winner!=-1 or k==cards.size():continue
		bin_card(c)
		c=cards[k]
		if c in equipment[j]:_remove_zone(j,"装备",equipment[j].find(c))
		else:take_hand(j,c)
		skill_cue(j,"鬼才",[i],"%s改判为 %s%s"%[why,Cards.mark(c),c.name])
		_log("鬼才 · 改为"+Cards.mark(c)+c.name)
		await flush_losses()
	# A replacement window shows the original face. Only the final face
	# can have a verdict, so announce it once just before applying it.
	if winner==-1:
		if suit(i,c)!=c.suit:skill_cue(i,"红颜",[i],why+"判定  ♠ 视为 ♥")
		judgment_revealed.emit(i,why,c.duplicate())
	return c


func report_verdict(i:int,why:String,face:Dictionary,result:String,good:bool) -> void:
	if winner!=-1 or face.is_empty():return
	var effective:=suit(i,face)
	var printed:String=Cards.mark(face)+face.name
	if effective!=face.suit:printed+="（视为%s）"%effective
	var detail:=result
	if why in ["兵粮寸断","乐不思蜀"]:
		detail=("未生效，" if good else "生效，")+result
	elif why in ["八阵","八卦阵"] and good:detail="判定成功，"+result
	if why=="洛神" and good:
		_log("洛神 · %s获得判定牌%s"%[_name(i),printed])
	else:
		_log("%s · %s判定%s，%s"%[why,_name(i),printed,detail])
	verdict.emit(i,why,face.duplicate(),effective,result,good)


func finish_judge(i:int,c:Dictionary) -> void:
	if c.is_empty():return
	if has_skill(i,"界郭嘉") and await confirm(i,"天妒 · 获得判定牌"+Cards.mark(c)+c.name):
		skill_cue(i,"天妒",[i],"获得判定牌 "+Cards.mark(c)+c.name)
		gain(i,c)
	else:bin_card(c)


func skill_options() -> Array:
	return Actives.options(self,active) if _can_act() and not turn[active].silent else []


func activate(skill:String) -> bool:
	if skill not in skill_options():return false
	_activate(skill)
	return true


func _activate(skill:String) -> void:
	_busy=true
	var i:=active
	_choosing_skill = skill
	await Actives.execute(self,i,skill)
	if _choosing_skill.is_empty():await flush_losses()
	else:finish_skill_selection()
	_busy=false
	if winner==-1 and hp[i]<=0:end_turn()


func finish_skill_selection() -> void:
	_choosing_skill = ""
	_skill_steps.clear()
	_spear_target = -1


func _skill_context(info: Dictionary, count: int) -> void:
	# The last answer is cancellation unless the prompt explicitly supplies
	# a different index (e.g. the list of sealed declarations).
	info.toggle_skill = _choosing_skill
	info.cancel_index = info.get("cancel_index", count - 1)
	info.selected_ids = []
	info.selected_seats = []
	for step in _skill_steps:
		if step.has("id"):info.selected_ids.append(step.id)
		if step.has("seat"):info.selected_seats.append(step.seat)


func _record_skill_step(index: int) -> void:
	var ctx: Dictionary = pending.context
	if index == ctx.cancel_index:return
	var step := {"kind":pending.kind, "index":index}
	if index < pending.cards.size() and pending.cards[index].has("id"):
		step.id = pending.cards[index].id
	elif index < ctx.get("seats", []).size() and ctx.seats[index] >= 0:
		step.seat = ctx.seats[index]
		# Some target groups also expose an explicit "undo seat" answer.
		if step.seat in ctx.get("undo_seats", []):
			var earlier := _skill_steps.find_custom(func(s):return s.get("seat",-1) == step.seat)
			if earlier >= 0:_skill_steps.remove_at(earlier)
			return
	_skill_steps.append(step)


func undo_skill_card(id: int) -> bool:
	return _undo_skill_step("id", id)


func undo_skill_seat(seat: int) -> bool:
	return _undo_skill_step("seat", seat)


func _undo_skill_step(key: String, value: int) -> bool:
	if _choosing_skill.is_empty() or pending.is_empty() or winner != -1 or value < 0:return false
	var at := _skill_steps.find_custom(func(s):return s.get(key,-1) == value)
	if at < 0:return false
	# Rebuild the private prompt, keeping other picks of the same kind.
	# Later, dependent choices (e.g. targets after a cost) must be made anew.
	var keep := _skill_steps.slice(0,at)
	for n in range(at+1,_skill_steps.size()):
		if not _skill_steps[n].has(key):break
		keep.append(_skill_steps[n])
	var skill := _choosing_skill
	var target := _spear_target
	if not respond(pending.context.cancel_index):return false
	if skill == "丈八蛇矛":
		if not play_spear(target):return false
	elif not activate(skill):return false
	for step in keep:
		if _choosing_skill != skill or pending.get("kind") != step.kind:return false
		var index: int = step.index
		if step.has("id"):
			index = pending.cards.find_custom(func(c):return c.get("id",-1) == step.id)
		elif step.has("seat"):
			index = pending.context.seats.find(step.seat)
		if index < 0 or index == pending.context.cancel_index or not respond(index):return false
	return true


func virtual_targets(i:int,title:String) -> Array:
	if i!=active or winner!=-1 or hp[i]<=0:return []
	return card_targets(_converted(i,title,[]))


func _converted(i:int,title:String,cost:Array) -> Dictionary:
	var c:Dictionary={"id":-1,"converted":true,"name":title,"rank":"","suit":"","kind":Cards.DATA[title][1],"reach":0}
	if cost.size()==1:
		c.suit=suit(i,cost[0])
		c.rank=cost[0].rank
		c.id=cost[0].id
	elif title=="万箭齐发" and cost.size()==2 and suit(i,cost[0])==suit(i,cost[1]):
		c.suit=suit(i,cost[0])
	return c


func virtual_play(i:int,title:String,materials:Array=[],target:int=-1,free:=false,unopposed:=false,from_hand:=true,direct:Dictionary={}) -> bool:
	var c:=_converted(i,title,materials)
	if target<0:
		var pool:=virtual_targets(i,title)
		var best:=-1
		for j in pool:
			if _team(j)!=_team(i):best=j
		target=await choose(i,title+" · 选择目标",pool,best)
	if target<0 or not can_target(i,target) or hp[i]<=0 or ((title in ATTACKS or title=="决斗") and is_empty_city(target)):
		bin_cards(materials)
		return false
	await _use_card(i,c,target,materials.duplicate(),not free,unopposed,direct,from_hand)
	return true


func _frame(i:int,c:Dictionary,spent:Array,unopposed:=false) -> Dictionary:
	return {"source":i,"card":c,"name":c.name,"spent":spent,"unopposed":unopposed,"targets":[],"nullified":[],"dodges":[],"nododge":[]}


func _use_card(i:int,c:Dictionary,target:int,materials:Array,proactive:bool,unopposed:bool,direct:Dictionary={},from_hand:=true) -> Dictionary:
	if c.is_empty() or c.name in ATTACKS:
		return await _play_attack(i,target,c,proactive,materials,"",from_hand)
	if proactive:_actions+=1
	var old:=frame
	frame=_frame(i,c,materials,unopposed)
	if not c.get("converted",false) and suit(i,c)!=c.suit:skill_cue(i,"红颜",[i],c.name+"  ♠ 视为 ♥")
	if c.name in ["顺手牵羊","兵粮寸断"]:_riding_cue(i,[target])
	if c.name=="酒" and _spent_stimulant and has_skill(i,"界董卓") and not c.get("converted",false):
		skill_cue(i,"酒池",[i],"本回合再次用酒")
	feedback.emit("use",i,target,c.name,0,"")
	_log("%s对%s使用%s" % [_name(i),_name(target),c.name])
	await flush_losses()
	await Hooks.on_use(self,i,c)
	if from_hand and not materials.is_empty() and await Bluff.ambush(self,i,c.name):
		pass
	elif c.kind in GEAR or c.kind=="基本":
		await Hooks.declare(self,[target])
		if winner==-1:
			if c.kind in GEAR:
				_equip(i,c)
				frame.spent.clear()
			elif c.name=="桃":
				_heal(target,1,i)
			elif c.name=="酒":
				boosted=true
				_wine+=1
				_spent_stimulant=true
	else:
		await Tactics.resolve(self,c,target,direct)
	bin_cards(frame.spent)
	frame=old
	await flush_losses()
	await Hooks.resolved(self,i)
	return c


func setup(friends: Array, foes: Array, seed_value: int = 0, wind_team: int = 0, opening_team: int = -1) -> bool:
	if _busy or not pending.is_empty() or friends.size() != 3 or foes.size() != 3 or wind_team not in [0, 1] or opening_team not in [-1, 0, 1]:
		return false
	var lineup: Array = friends + foes
	for id in lineup:
		if typeof(id) != TYPE_INT or id < 0 or id >= NAMES.size():
			return false
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	heroes = lineup
	finish_skill_selection()
	state.clear()
	piles.clear()
	frame={}
	_losses.clear()
	_flushing=false
	_extra=0
	extra_active=false
	_prior_follow=false
	_wine=0
	_reset_turn()
	for i in 6:
		state.append({"awake":false,"grain":0,"fury":false,"yin":false,"spent":false})
		piles.append([])
	max_hp = []
	for seat in 6:
		max_hp.append(BASE_HP[heroes[seat]] + (1 if seat in COMMANDERS else 0))
	hp = max_hp.duplicate()
	hands = [[], [], [], [], [], []]
	equipment = [[], [], [], [], [], []]
	judgments = [[], [], [], [], [], []]
	active = -1
	round_no = 1
	winner = -1
	finish_reason = ""
	wind_side = wind_team
	table_bottom = 1 - wind_side  # Default to the logical ring until a view is bound.
	_clockwise = [0, 1, 2, 5, 4, 3] if wind_side == 0 else [3, 4, 5, 2, 1, 0]
	round_first = wind_side
	followup = false
	chained = [false, false, false, false, false, false]
	pending = {}
	dying = -1
	_busy = false
	skipped = false
	boosted = false
	_attacks = 0
	_actions = 0
	_opening = true
	log_lines = []
	deck = Cards.build()
	discard = []
	_shuffle_deck()
	for seat in 6:
		_draw(seat, 4, false)
	acted = [false, false, false, false, false, false]
	phase = "开局"
	side = wind_side
	if opening_team == -1:
		_choose_opener()
	else:
		round_first = opening_team
		_new_round()
	return true


func _choose_opener() -> void:
	_busy = true
	var choice := await _ask(COMMANDERS[wind_side], "opener", "风方决定先手，首个行动单元由主将执行", ["风方主将先行", "爆方主将先行"], [], 0)
	_busy = false
	if winner == -1:
		round_first = wind_side if choice == 0 else 1 - wind_side
		_new_round()


func side_name(team: int) -> String:
	return "风方" if team == wind_side else "爆方"


func surrender(team: int) -> bool:
	if heroes.is_empty() or winner != -1 or team not in [0, 1]:
		return false
	_finish(1 - team, "主将认输")
	if not pending.is_empty():
		respond(pending.ai)
	return true


func available() -> Array:
	if heroes.is_empty() or winner != -1 or active != -1 or _busy:
		return []
	if _opening:
		return [COMMANDERS[round_first]] if hp[COMMANDERS[round_first]] > 0 else []
	return _ready(side)


func next_vanguard() -> int:
	if extra_active or active < 0 or active in COMMANDERS or followup or winner != -1:
		return -1
	var partner: int = COMMANDERS[side] * 2 - active
	return partner if hp[partner] > 0 and not acted[partner] else -1


func begin_turn(i: int) -> bool:
	if _busy or i not in available():
		return false
	_start(i)
	return true


func controller() -> int:
	return side if pending.is_empty() else _team(pending.seat)


# Every response, including a counter to a counter, suspends only the current
# resolution. The same path handles a human click and an AI decision.
func _ask(seat: int, kind: String, text: String, labels: Array, cards: Array, ai_index: int, context := {}) -> int:
	if winner != -1 or labels.is_empty() or (labels.size() == 1 and not context.get("require_pass", false)):
		return ai_index
	assert(pending.is_empty() and ai_index >= 0 and ai_index < labels.size())
	# Card faces and table seats map to the same answer indices. Empty
	# dictionaries denote non-card actions, never concealed hand cards.
	var faces:=cards.duplicate()
	if not faces.is_empty():
		while faces.size()<labels.size():faces.append({})
	var info:Dictionary=context.duplicate()
	if not _choosing_skill.is_empty():
		assert(seat == active)
		_skill_context(info,labels.size())
	if kind in ["attack","dodge","rescue","counter"]:
		info.pass_index=labels.size()-1
	pending = {"seat":seat, "kind":kind, "text":text, "labels":labels, "cards":faces, "ai":ai_index, "context":info}
	var choice: int = await answered
	return choice


func respond(index: int) -> bool:
	if pending.is_empty() or index < 0 or index >= pending.labels.size():
		return false
	if not _choosing_skill.is_empty() and winner == -1:_record_skill_step(index)
	pending = {}
	answered.emit(index)
	return true


# Only list the uninterrupted run of friendly seats with priority. Stop at
# the first opponent even if they have no legal card: the shape of our UI
# must not reveal whether an unseen counter or rescue is possible.
func team_choices(viewer: int) -> Array:
	var items := []
	if winner != -1 or pending.get("kind", "") not in ["counter", "rescue"] or controller() != viewer:
		return items
	var counter: bool = pending.kind == "counter"
	if counter and viewer in frame.get("pass_counters", []):
		return items
	var order := resolution_order()
	var start := order.find(pending.seat)
	if start < 0:
		return items
	for seat in order.slice(start):
		if _team(seat) != viewer:
			break
		var cards: Array
		var labels: Array
		if seat == pending.seat:
			cards = pending.cards.slice(0, pending.context.get("pass_index", 0))
			labels = pending.labels
		elif counter:
			var options := Tactics.counter_options(self, seat)
			cards = options.cards
			labels = options.labels
		else:
			cards = _rescue_options(seat, dying)
			labels = cards.map(func(c):return _option_label(seat, c))
		for j in cards.size():
			var c: Dictionary = cards[j]
			var title: String = "无懈可击" if counter else c.get("as_title", c.name)
			items.append({"seat":seat, "choice":j, "title":title, "card":c.duplicate(true), "label":labels[j]})
	return items


# Resolve each earlier friendly pass through the ordinary response loop.
# The chosen responder still pays, triggers skills and logs the play under
# their own seat. Never reply again automatically after the selected card.
func respond_team(viewer: int, seat: int, choice: int) -> bool:
	if not team_choices(viewer).any(func(item):return item.seat == seat and item.choice == choice):
		return false
	var kind: String = pending.kind
	for step in 3:
		if pending.get("kind", "") != kind or controller() != viewer:
			return false
		if pending.seat == seat:
			return respond(choice)
		if not respond(pending.context.pass_index):
			return false
	return false


# Clockwise by position, independent of the viewer. A dying character can
# still respond to rescue, but a fallen seat never counts towards distance.
func _order(first: int, clockwise := false, include_dying := false) -> Array:
	var result := []
	var start := _clockwise.find(first)
	if start < 0:
		return []
	for k in 6:
		var i: int = _clockwise[posmod(start + (k if clockwise else -k), 6)]
		if hp[i] > 0 or (include_dying and i == dying):
			result.append(i)
	return result


func group_order(source: int, clockwise: bool) -> Array:
	var bottom := _team(source) if table_bottom < 0 else table_bottom
	return _order(source, clockwise != (bottom == wind_side))


func group_targets(source: int, title: String, order: Array) -> Array:
	return order.filter(func(j):return can_target(source,j) and (j!=source or title in ["五谷丰登","桃园结义"]))


func resolution_order() -> Array:
	return _order(active if active >= 0 else COMMANDERS[side], false, true)


func _ally(team: int, hero: int) -> int:
	for i in range(team * 3, team * 3 + 3):
		if hp[i] > 0 and heroes[i] == hero and enabled(i):
			return i
	return -1


func _gear(i: int, slot: String) -> Dictionary:
	for c in equipment[i]:
		if c.kind == slot:
			return c
	return {}


func _weapon(i: int) -> String:
	return _gear(i, "武器").get("name", "")


func _armor(i: int) -> String:
	var armor:String=_gear(i, "防具").get("name", "")
	return "八卦阵" if armor=="" and _name(i)=="卧龙诸葛" and enabled(i) else armor


func reach(i: int) -> int:
	return _gear(i, "武器").get("reach", 1)


func base_distance(i: int, j: int) -> int:
	if i == j:
		return 0
	var ring := _order(i)
	if i not in ring or j not in ring:
		return 99
	var pos := ring.find(j)
	return mini(pos, ring.size() - pos)


func distance(i: int, j: int) -> int:
	var d := base_distance(i, j)
	if d == 0 or d == 99:
		return d
	if turn[i].near==j:return 1
	if _team(i)!=_team(j) and _ally(_team(j),Warriors.DISTANCE_GUARD)>=0:d+=1
	if enabled(i) and (_name(i) in ["庞德","界马超"] or (_name(i)=="吕布" and state[i].awake)):
		d -= 1
	if not _gear(i, "进攻坐骑").is_empty():
		d -= 1
	if not _gear(j, "防御坐骑").is_empty():
		d += 1
	return maxi(1, d)


# Constant distance modifiers are illustrated on actual play, never when a
# hover, the adviser or a reversible targeting step asks for a distance.
func _riding_cue(i:int,seats:Array) -> void:
	if not enabled(i) or not (_name(i) in ["庞德","界马超"] or (_name(i)=="吕布" and state[i].awake)):return
	var affected:=seats.filter(func(j):return j!=i and turn[i].near!=j and base_distance(i,j)>0)
	if not affected.is_empty():skill_cue(i,"马术",affected,"计算与目标的距离 −1")


func _remove_zone(i: int, zone: String, j: int) -> Dictionary:
	var pile: Array = hands[i] if zone == "手牌" else (equipment[i] if zone == "装备" else judgments[i])
	var c: Dictionary = pile.pop_at(j)
	if zone=="手牌":
		hand_changed.emit(i,pile.size()+1,pile.size())
		if hp[i]>0 and is_empty_city(i):skill_cue(i,"空城",[i],"空手时不能成为杀或决斗的目标")
	if zone=="手牌" and pile.is_empty() and has_skill(i,"界陆逊"):
		_losses.append([i,zone,1])
	if zone=="装备" and enabled(i) and _name(i) in ["凌统","孙尚香"] and not turn[i].silent:
		_losses.append([i,zone,1])
	if zone=="判定":return c.get("original",c)
	if zone == "装备" and c.name == "白银狮子" and hp[i] > 0:
		_log("%s失去白银狮子" % _name(i))
		_heal(i, 1)
	return c


func _equip(i: int, c: Dictionary) -> void:
	var old := _gear(i, c.kind)
	if not old.is_empty():
		bin_card(_remove_zone(i, "装备", equipment[i].find(old)))
		_log("%s以%s替换%s，旧装备弃置"%[_name(i),c.name,old.name])
	equipment[i].append(c)


func _heal(i: int, n: int, source: int = -1) -> void:
	var gain := mini(n, max_hp[i] - hp[i])
	if gain > 0 and winner == -1:
		hp[i] += gain
		feedback.emit("heal",source,i,"",gain,"")
		_log("%s回复%d点体力" % [_name(i), gain])


func attacks_left() -> int:
	if active < 0 or phase != "出牌" or winner != -1 or skipped:
		return 0
	var limit := 4 if _weapon(active) == "诸葛连弩" else 1
	if enabled(active) and _name(active)=="张飞":return 999
	if enabled(active) and _name(active)=="吕布" and state[active].awake:limit+=1
	limit+=turn[active].red+int(turn[active].get("mingjian",0))
	return maxi(0, limit - _attacks)


func _can_act() -> bool:
	return not _busy and pending.is_empty() and winner == -1 and active >= 0 and phase == "出牌" and not skipped and hp[active] > 0


func _attack_targets(i: int,card:Dictionary={}) -> Array:
	var seats := []
	for other in _order(i):
		var distant:bool=(turn[i].red>0 and Cards.red(card)) or has_skill(i,"界黄忠")
		if other != i and can_target(i,other) and not is_empty_city(other) and (distant or distance(i, other) <= reach(i)):
			seats.append(other)
	return seats


func targets(j: int) -> Array:
	if not _can_act() or j < 0 or j >= hands[active].size():
		return []
	return card_targets(hands[active][j])


func card_targets(c:Dictionary) -> Array:
	if c.name in ATTACKS:
		return _attack_targets(active,c) if attacks_left() > 0 else []
	if c.kind in GEAR:
		return [active]
	match c.name:
		"桃":
			return [active] if hp[active] < max_hp[active] else []
		"酒": return [] if _spent_stimulant and not has_skill(active,"界董卓") else [active]
		"闪", "无懈可击": return []
	return Tactics.targets(self, c).filter(func(i):return can_target(active,i) and (c.name!="决斗" or not is_empty_city(i)))


func can_recast(j: int) -> bool:
	return _can_act() and j >= 0 and j < hands[active].size() and hands[active][j].name == "铁索连环"


func recast(j: int) -> bool:
	if not can_recast(j):
		return false

	# Recasting exchanges a card without triggering any on-use ability.
	bin_card(_remove_zone(active,"手牌",j))
	_draw(active, 1)
	_log("%s重铸铁索连环，摸1张" % _name(active))
	card_resolved.emit(active, active, "重铸", 0)
	_after_recast()
	return true


func _after_recast() -> void:
	_busy=true
	await flush_losses()
	_busy=false


func can_spear() -> bool:
	return _can_act() and attacks_left() > 0 and _weapon(active) == "丈八蛇矛" and hands[active].size() >= 2


func spear_targets() -> Array:
	return _attack_targets(active) if can_spear() else []


func play_spear(target: int) -> bool:
	if target not in spear_targets():
		return false
	_choosing_skill = "丈八蛇矛"
	_spear_target = target
	_resolve({}, target)
	return true


func play(j: int, target: int) -> bool:
	if target not in targets(j):
		return false
	_resolve(_remove_zone(active,"手牌",j), target)
	return true


# Validate the full declaration before removing a card or spending an action.
func play_direct(hand_index:int,target:int,extras:Array=[],direction:int=-1) -> bool:
	var legal:=targets(hand_index)
	if target not in legal or direction not in [-1,0,1]:return false
	var title:String=hands[active][hand_index].name
	var direct:={}
	if title=="铁索连环":
		if extras.size()>1:return false
		if not extras.is_empty() and (typeof(extras[0])!=TYPE_INT or extras[0]==target or extras[0] not in legal):
			return false
		direct.chain=[target]+extras
	elif not extras.is_empty():return false
	if title in ["南蛮入侵","万箭齐发","桃园结义","五谷丰登"]:
		direct.direction=maxi(direction,0)
	_resolve(_remove_zone(active,"手牌",hand_index),target,direct)
	return true


func _resolve(c: Dictionary, target: int,direct:Dictionary={}) -> void:
	_busy = true
	var source := active
	var before: int = hp[target]
	c=await _use_card(source,c,target,[] if c.is_empty() else [c],true,false,direct)
	_busy = false
	if winner == -1 and not c.is_empty():
		card_resolved.emit(source, target, c.name, hp[target] - before)
		if hp[source] <= 0:
			end_turn()


func end_turn() -> bool:
	if _busy or not pending.is_empty() or winner != -1 or active < 0:
		return false
	_end()
	return true


func _end() -> void:
	_busy = true
	phase = "弃牌"
	var actor:=active
	var count:=0
	if not await Stages.before_trim(self,actor) and winner==-1:count=await _trim(actor)
	await flush_losses()
	if winner==-1 and hp[actor]>0:await Stages.after_trim(self,actor,count)
	phase="结束"
	if winner==-1 and hp[actor]>0:await Stages.finish(self,actor)
	await flush_losses()
	for j in 6:_release(j)
	_busy=false
	if winner!=-1:return
	_log("%s的回合结束" % _name(active))
	if not extra_active:
		_prior_follow=followup
		_extra+=int(state[actor].get("grant",0))
		state[actor].grant=0
	if _extra>0 and hp[actor]>0:
		_extra-=1
		extra_active=true
		_log("%s进入额外回合"%_name(actor))
		_start(actor)
		return
	_extra=0
	if extra_active:followup=_prior_follow
	extra_active=false
	var partner := next_vanguard()
	if partner != -1:
		_start(partner, active)
		return
	active = -1
	_reset_turn()
	boosted = false
	followup = false
	_advance()


func _team(i: int) -> int:
	return 0 if i < 3 else 1


func _name(i: int) -> String:
	return NAMES[heroes[i]]


func _log(line: String) -> void:
	log_lines.append(line)


func _shuffle_deck() -> void:
	# Use the match RNG for shuffles and random hand loss, never global RNG.
	for i in range(deck.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Dictionary = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp


func _top() -> Dictionary:
	if deck.is_empty():
		if discard.is_empty():
			return {}
		deck = discard
		discard = []
		_shuffle_deck()
		_log("弃牌已洗回牌堆")
	return deck.pop_back()


# Draws resolve in full. The HP limit is applied only in the discard phase.
func _draw(i: int, count: int, announce: bool = true) -> int:
	var before:int=hands[i].size()
	var drawn:=0
	for n in count:
		var card := _top()
		if card.is_empty():
			break
		gain(i,card)
		drawn+=1
	var received:int=hands[i].size()-before
	if announce and received>0:feedback.emit("draw",-1,i,"",received,"")
	return drawn


func _ready(team: int) -> Array:
	var seats: Array = []
	for i in range(3 * team, 3 * team + 3):
		if hp[i] > 0 and not acted[i]:
			seats.append(i)
	return seats


func _new_round() -> void:
	acted = [false, false, false, false, false, false]
	side = round_first
	phase = "选择"
	_log("第%d轮 · %s%s先手" % [round_no, side_name(side), "主将" if _opening else ""])


func _start(i: int, predecessor: int = -1) -> void:
	active = i
	_reset_turn()
	_wine=0
	turn[i].mingjian=state[i].get("mingjian",0)
	state[i].mingjian=0
	followup = predecessor != -1
	acted[i] = true
	_busy = true
	_actions = 0
	_attacks = 0
	boosted = false
	skipped = false
	_spent_stimulant = false
	_opening = false
	phase = "准备"
	feedback.emit("turn",i,i,"",0,"")
	_log("%s%s · 准备" % [_name(i), "接续" if followup else "行动"])
	var guard:=_ally(1-_team(i),Warriors.DISTANCE_GUARD)
	if guard>=0 and state[guard].get("shown_guard",-1)!=round_no:
		state[guard].shown_guard=round_no
		var defended:=_order(i).filter(func(z):return _team(z)==_team(guard))
		skill_cue(guard,"镇卫",defended,"敌方计算与这些角色的距离 +1")
	await Stages.prepare(self,i)
	await flush_losses()
	if winner!=-1 or hp[i]<=0:
		_busy=false
		if winner==-1:_end()
		return
	phase = "判定"
	await Stages.before_judge(self,i)
	if winner!=-1 or hp[i]<=0:
		_busy=false
		if winner==-1:_end()
		return
	var delayed := await Tactics.judge(self, i)
	if winner != -1:
		_busy=false
		return
	skipped = delayed.skip_play
	if delayed.skip_draw:Stages.skipped_draw(self,i)
	elif hp[i]>0:
		phase = "摸牌"
		var amount := 2
		if enabled(i) and (_name(i)=="界周瑜" or (_name(i)=="孙策" and state[i].awake)):
			skill_cue(i,"英姿",[i],"多摸 1 张，按体力上限留牌")
			amount+=1
		amount+=state[i].grain
		state[i].grain=0
		await Stages.draw_phase(self,i,amount)
		await flush_losses()
	if winner==-1 and not skipped and hp[i]>0:skipped=await Stages.skip_play(self,i)
	_busy=false
	if winner!=-1:return
	if skipped or hp[i]<=0:
		_end()
	else:
		phase = "出牌"
		_phase_hurt=false


func _advance() -> void:
	if _check_defeat():
		return
	phase = "选择"
	if not _ready(1 - side).is_empty():
		side = 1 - side
	elif _ready(side).is_empty():
		round_no += 1
		round_first = 1 - round_first
		_new_round()


func _check_defeat() -> bool:
	if hp[1] > 0 and hp[4] > 0:
		return false
	var result: int = 2 if hp[1] <= 0 and hp[4] <= 0 else (0 if hp[4] <= 0 else 1)
	_finish(result, "主将阵亡")
	return true


func _finish(result: int, reason: String) -> void:
	winner = result
	phase = "结束"
	finish_reason = reason
	active = -1
	followup = false
	boosted = false
	_log("%s · %s" % [reason, "平局" if winner == 2 else side_name(winner) + "获胜"])


func _value(card: Dictionary) -> int:
	if card.get("bluff",false):return 15
	return {"桃":10, "无懈可击":9, "闪":8, "无中生有":9, "顺手牵羊":8, "过河拆桥":7, "乐不思蜀":8,
		"酒":7, "雷杀":6, "火杀":6, "杀":5, "铁索连环":3, "五谷丰登":3, "桃园结义":3,
		"南蛮入侵":4, "万箭齐发":6, "火攻":4, "借刀杀人":4}.get(card.name, 7 if card.kind in GEAR else 5)


func _trim(i: int) -> int:
	var trimmed := 0
	if enabled(i) and _name(i)=="李严":
		var protected_count:int=_base_limit(i)-hp[i]
		if protected_count>0:skill_cue(i,"腹鳞",[i],"本回合所得 %d 张不计手牌上限"%protected_count)
	while winner == -1 and hp[i] > 0 and hands[i].size() > hand_limit(i):
		var eligible:Array=hands[i].filter(func(x):return not turn[i].gained.has(x.id))
		if eligible.is_empty():break
		var drop := 0
		var low := 100
		var types := {}
		for c in eligible:
			types[c.name] = types.get(c.name, 0) + 1
		for j in eligible.size():
			var c: Dictionary = eligible[j]
			var value := _value(c)
			if types[c.name] > 1:
				value -= 3
			if c.kind in GEAR and not _gear(i, c.kind).is_empty():
				value -= 4
			if value < low:
				drop = j
				low = value
		var labels := []
		for card in eligible:
			labels.append("弃 " + card.name + " " + Cards.mark(card))
		var prompt := "上限%d · 请选择弃牌，还需弃%d张" % [hand_limit(i), hands[i].size() - hand_limit(i)]
		var idx := await _ask(i, "discard", prompt, labels, eligible.duplicate(), drop, {"remaining":hands[i].size()-hand_limit(i)})
		if winner != -1:return trimmed
		discarded(i,_remove_zone(i,"手牌",hands[i].find(eligible[idx])))
		trimmed += 1
	if trimmed > 0:
		_log("%s整理手牌，弃%d张" % [_name(i), trimmed])
	return trimmed


func _option_label(i: int, card: Dictionary) -> String:
	if card.get("bluff",false):return "蛊惑 · 声明"+card.name
	var zone := "装备 " if card in equipment[i] or card.get("from_gear",false) else ""
	return zone+card.name+" "+Cards.mark(card)+(" → "+card.as_title if card.has("as_title") else "")


func _select(i: int, kind: String, prompt: String, options: Array, skip := "", want := true,context:Dictionary={}) -> Dictionary:
	if winner != -1 or (options.is_empty() and (skip.is_empty() or not context.get("require_pass",false))):
		return {}
	var labels := []
	var scores := []
	var shown := options.duplicate()
	for card in options:
		labels.append(_option_label(i, card))
		scores.append(_value(card))
	var ai := scores.find(scores.min()) if not scores.is_empty() else 0
	if skip != "":
		if not want:
			ai = labels.size()
		labels.append(skip)
		shown.append({})
	var chosen := await _ask(i, kind, prompt, labels, shown, ai, context)
	return shown[chosen] if winner == -1 else {}


func _pay(i: int, c: Dictionary) -> void:
	var j: int = equipment[i].find(c)
	if j >= 0:
		bin_card(_remove_zone(i, "装备", j))
	else:
		discarded(i,take_hand(i,c))


func _choose_pair(i: int, gear: bool, skill: String) -> Array:
	var pool: Array = hands[i].duplicate()
	if gear:
		pool.append_array(equipment[i])
	if pool.size() < 2:
		return []
	var skip := "取消发动" if _choosing_skill == skill else ""
	var first := await _select(i, "pay", skill + " · 选择第一张牌（共2张）", pool, skip, true, {"remaining":2})
	if first.is_empty():
		return []
	pool.erase(first)
	var second := await _select(i, "pay", skill + " · 已选" + first.name + "，再选一张", pool, skip, true, {"remaining":1,"selected_ids":[first.id]})
	if second.is_empty():
		return []
	return [first, second]


# Keep each attack out of reshuffles until its targets, rescues and follow-up
# hits finish. Target -1 means a response to 南蛮入侵 or 决斗, without a strike.
func _play_attack(i: int, target: int, c: Dictionary, proactive: bool, spent:Array, reason:="", from_hand:=true) -> Dictionary:
	if c.is_empty():
		spent = await _choose_pair(i, false, "丈八蛇矛")
		if proactive:finish_skill_selection()
		if spent.is_empty():
			return {}
		for cost in spent:
			take_hand(i,cost)
		var color := ""
		if (suit(i,spent[0]) in ["红桃","方块"]) == (suit(i,spent[1]) in ["红桃","方块"]):
			color = suit(i,spent[0])
		c = {"name":"杀", "suit":color, "kind":"基本", "id":-1, "rank":"", "reach":0}
		_log("%s发动丈八蛇矛，以%s和%s当杀" % [_name(i), spent[0].name, spent[1].name])
	if suit(i,c)!=c.suit:
		skill_cue(i,"红颜",[i],c.name+"  ♠ 视为 ♥")
		c=c.duplicate()
		c.suit="红桃"
	if active==i and phase=="出牌":turn[i].played_sha=true
	var used_hand:bool=from_hand and not spent.is_empty()
	var empty:bool=hands[i].is_empty() and used_hand
	await flush_losses()
	if proactive:
		_actions += 1
		_attacks += 1
	var strike := await _fan(i,c,target,proactive)
	var old:=frame
	if winner==-1:
		if reason=="诛害":skill_cue(i,reason,[target],"回合外追击 · 使用"+strike.name)
		feedback.emit("use",i,target if target>=0 else i,strike.name,0,DAMAGE_TYPES[strike.name])
		if target>=0 and used_hand and await Bluff.ambush(self,i,strike.name):
			if proactive:
				boosted=false
				_wine=0
		elif target<0:
			_log("%s打出%s" % [_name(i),strike.name])
		else:
			frame=_frame(i,strike,spent)
			frame.last_hand=empty
			await _attack(i,target,strike,proactive)
			await Hooks.relay(self,i)
			bin_cards(frame.dodges)
			frame=old
		if used_hand:await Hooks.reserve(self,i,strike)
	bin_cards(spent)
	await flush_losses()
	if target>=0:await Hooks.resolved(self,i)
	return strike


func _fan(i: int, c: Dictionary, target: int, proactive: bool) -> Dictionary:
	if _weapon(i) != "朱雀羽扇" or c.name != "杀":
		return c
	var convert := target >= 0 and Advisor.prefer_fire(self, i, target, _actions if proactive else 0)
	var prompt := "朱雀羽扇 · 可将本次杀化为火杀"
	if target >= 0:
		prompt += "，目标为" + _name(target)
	if await _ask(i, "fan", prompt, ["转为火杀","保留杀"], [], 0 if convert else 1) == 0 and winner == -1:
		var fire := c.duplicate()
		fire.name = "火杀"
		_log("%s发动朱雀羽扇" % _name(i))
		return fire
	return c


func _responses(i:int,title:String) -> Array:
	var options:=[]
	var hero:=_name(i) if enabled(i) and not turn[i].silent else ""
	var wusheng:=hero=="关羽" and title=="杀"
	var first_aid:=hero=="华佗" and title=="桃" and active!=i
	var owned:Array=hands[i]+equipment[i] if wusheng or first_aid or hero=="钟繇" else hands[i]
	for c in owned:
		if c.name==title:
			options.append(c)
			continue
		var skill:=""
		if hero=="赵云" and ((title=="闪" and c.name in ATTACKS) or (title=="杀" and c.name=="闪")):
			skill="龙胆"
		elif hero=="赵云" and ((title=="桃" and c.name=="酒") or (title=="酒" and c.name=="桃")):
			skill="龙胆"
		elif hero=="甄姬" and title=="闪" and not Cards.red(c):
			skill="倾国"
		elif wusheng and Cards.red(c):
			skill="武圣"
		elif first_aid and Cards.red(c):
			skill="急救"
		elif hero=="界董卓" and title=="酒" and c.suit=="黑桃":
			skill="酒池"
		elif hero=="钟繇" and not Cards.red(c) and c.kind!="基本" and title not in turn[i].basics:
			skill="活墨"
		if not skill.is_empty():
			var choice:Dictionary=c.duplicate()
			choice.as_title=title
			choice.as_skill=skill
			choice.ink=skill=="活墨"
			choice.from_gear=c in equipment[i]
			options.append(choice)
	if Bluff.can_play(self,i):options.append(Bluff.option(self,i,title))
	return options


func _consume(i:int,c:Dictionary,recipient:=-1) -> Array:
	var gear:bool=c.get("from_gear",false)
	var zone:Array=equipment[i] if gear else hands[i]
	var idx:int=zone.find_custom(func(x):return x.id==c.id)
	if idx<0:return []
	var real:=_remove_zone(i,"装备" if gear else "手牌",idx)
	if c.has("as_title"):
		var skill:String=c.get("as_skill","")
		if not skill.is_empty():
			skill_cue(i,skill,[recipient if recipient>=0 else i],"转化打出【%s】"%c.as_title)
			_log("%s发动%s，将%s%s当作%s"%[_name(i),skill,Cards.mark(real),real.name,c.as_title])
	if c.get("ink",false):
		deck.append(real)
		_log("活墨 · 将"+real.name+"置于牌堆顶")
		return []
	return [real]


# Converting an equipped weapon or offensive mount can shorten reach.
func _legal_attack_cost(i:int,c:Dictionary,victim:int,reason:String) -> bool:
	if not c.get("from_gear",false) or reason in ["诛害","忠勇"]:return true
	var range_after:=1 if c.kind=="武器" else reach(i)
	var old:Array=equipment[i]
	equipment[i]=old.filter(func(gear):return gear.id!=c.id)
	var legal:=distance(i,victim)<=range_after
	equipment[i]=old
	return legal


# An attack can be made outside its owner's turn. In a duel the player
# posing the threat even changes sides after each successful response.
func _response_context(seat:int, opponent:int, title:String) -> Dictionary:
	if opponent<0:return {}
	return {"title":title,"require_pass":_team(seat)!=_team(opponent)}


func _request_attack(i: int, prompt: String, want: bool, victim := -1, reason:="", opponent:=-1) -> Dictionary:
	var opts:=_responses(i,"杀")
	# A fire strike is already a valid answer to a duel. Offer both
	# elements only when the response actually declares a new attack.
	if victim<0:opts=opts.filter(func(c):return c.name not in ["火杀","雷杀"])
	for c in hands[i]:
		if c.name in ["火杀","雷杀"]:opts.append(c)
	if victim>=0:
		opts=opts.filter(func(c):return _legal_attack_cost(i,c,victim,reason))
	var labels:=[]
	var scores:=[]
	for c in opts:
		labels.append(_option_label(i,c))
		scores.append(_value(c))
	# Borrowed attacks can also pay with the target's two 逆. A reply
	# to a duel or barbarian invasion is a response, never such a use.
	var rebel_choice:=-1
	if victim>=0 and i!=victim and has_skill(victim,"刘封") and piles[victim].size()>=2:
		rebel_choice=opts.size()
		opts.append({})
		labels.append("陷嗣 · 移去两张逆对刘封使用杀")
		scores.append(0)
	if _weapon(i)=="丈八蛇矛" and hands[i].size()>=2:
		opts.append({})
		labels.append("丈八蛇矛 · 两牌当杀")
		scores.append(20)
	if winner!=-1:return {}
	var context:=_response_context(i,opponent,reason)
	if opts.is_empty() and not context.get("require_pass",false):return {}
	var ai:int=scores.find(scores.min()) if want and not scores.is_empty() else opts.size()
	labels.append("不出杀")
	opts.append({})
	var k:=await _ask(i,"attack",prompt,labels,opts,ai,context)
	if winner!=-1 or k==labels.size()-1:return {}
	if k==rebel_choice:
		if not await Actives.Expanded.remove_rebels(self,i,victim):return {}
		return await _play_attack(i,victim,_converted(i,"杀",[]),false,[],reason,false)
	var c:Dictionary=opts[k]
	var paid:=[]
	if c.get("bluff",false):
		var claim:="杀"
		var index:=await _ask(i,"skill","蛊惑 · 声明攻击牌",ATTACKS,[],0)
		claim=ATTACKS[index]
		var cost:=await Bluff.response(self,i,claim,victim if victim>=0 else opponent)
		if cost.is_empty():
			if winner==-1 and not Bluff.can_play(self,i):return await _request_attack(i,prompt,want,victim,reason,opponent)
			return {}
		paid=[cost]
		c=_converted(i,claim,paid)
	elif not c.is_empty():paid=_consume(i,c,victim if victim>=0 else opponent)
	var from_hand:bool=not c.get("from_gear",false)
	if c.has("as_title"):c=_converted(i,"杀",paid)
	return await _play_attack(i,victim,c,false,paid,reason,from_hand)


func _forced_attack(i:int,victim:int,why:="借刀杀人")->bool:
	if not can_target(i,victim) or is_empty_city(victim):return false
	var prompt:=why+" · 对"+_name(victim)+"使用【杀】"
	if why=="借刀杀人":prompt+="，否则交出武器"
	var card:=await _request_attack(i,prompt,_team(i)!=_team(victim),victim,why)
	return not card.is_empty()


func _dodge(i: int, prompt: String, ignore_armor: bool, opponent:=-1, title:="") -> bool:
	var success := false
	if not ignore_armor and _armor(i) == "八卦阵":
		if await _ask(i, "mirage", prompt + "，发动八卦阵？", ["判定","不发动"], [], 0) == 0 and winner == -1:
			var defense:="八阵" if _gear(i,"防具").is_empty() else "八卦阵"
			if defense=="八阵":skill_cue(i,defense,[i],"没有防具，发动八卦阵判定")
			var face:=await judge_card(i,"八卦阵")
			if not face.is_empty():
				success=suit(i,face) in ["红桃","方块"]
				if defense=="八阵":skill_update(i,defense,[i],"判定成功 · 视为出闪" if success else "判定失败 · 仍可出闪")
				report_verdict(i,defense,face,"视为出闪" if success else "判定失败",success)
				if success:feedback.emit("dodge",i,i,"闪",0,"")
				await finish_judge(i,face)
	if not success:
		var opts:=_responses(i,"闪")
		var card := await _select(i, "dodge", prompt, opts, "不出闪", true, _response_context(i,opponent,title))
		if card.is_empty():
			return false
		var paid:=[]
		if card.get("bluff",false):
			var cost:=await Bluff.response(self,i,"闪",i)
			if cost.is_empty():return await _dodge(i,prompt,true,opponent,title) if winner==-1 and not Bluff.can_play(self,i) else false
			paid=[cost]
		else:paid=_consume(i,card)
		if not paid.is_empty() and await Bluff.ambush(self,i,"闪"):
			feedback.emit("stopped",i,i,"闪",0,"")
			bin_cards(paid)
			await flush_losses()
			return false
		if frame.get("name","") in ATTACKS and has_skill(frame.source,"周仓"):
			frame.dodges.append_array(paid)
		else:bin_cards(paid)
		turn[i].basics.append("闪")
		feedback.emit("dodge",i,i,"闪",0,"")
		await flush_losses()
		await Hooks.reserve(self,i,card)
		_log("%s成功出闪" % _name(i))
	return true


func _rescue_options(i: int, target: int) -> Array:
	var options := _responses(i, "桃")
	if i == target:
		for c in _responses(i, "酒"):
			if not options.any(func(x):return x.id == c.id):
				options.append(c)
	return options


func _save(target: int) -> void:
	dying = target
	_log("%s濒死，需回复%d点体力" % [_name(target), 1 - hp[target]])
	for i in resolution_order():
		while hp[target] < 1 and winner == -1:
			var options := _rescue_options(i, target)
			var text := "%s濒死，还需回复%d点体力" % [_name(target), 1 - hp[target]]
			var cost := await _select(i, "rescue", text, options, "不救援", _team(i) == _team(target))
			if cost.is_empty():
				break
			var title:String=cost.get("as_title",cost.name)
			var payment:=[]
			if cost.get("bluff",false):
				var secret:=await Bluff.response(self,i,title,target)
				if secret.is_empty():continue
				payment=[secret]
			else:payment=_consume(i,cost,target)
			bin_cards(payment)
			if not cost.get("from_gear",false) and not payment.is_empty() and await Bluff.ambush(self,i,title):
				feedback.emit("stopped",i,i,title,0,"")
				await flush_losses()
				continue
			feedback.emit("use",i,target,title,0,"")
			turn[i].basics.append(title)
			_log("%s以%s救援%s" % [_name(i),title,_name(target)])
			_heal(target,1,i)
			await Hooks.reserve(self,i,cost)
			await flush_losses()
			await Hooks.resolved(self,i)
		if winner != -1 or hp[target] > 0:
			break
	if hp[target]<1 and winner==-1:response_skipped.emit(target,"未获救")
	dying = -1


func damage_after_armor(target: int, n: int, element: String, ignore_armor := false) -> int:
	if ignore_armor:
		return n
	if _armor(target) == "藤甲" and element == "火焰":
		return n + 1
	if _armor(target) == "白银狮子":
		return mini(1, n)
	return n


func chain_recipients(target: int) -> Array:
	if not chained[target]:
		return []
	return resolution_order().filter(func(i): return i != target and chained[i])


# Snapshot the recipients before rescue. Each recipient applies their own
# armor to the original loss, regardless of what happened at other seats.
func damage_path(target: int, n: int, element: String, ignore_armor := false) -> Array:
	var origin_bonus:=int(element=="火焰" and chained[target] and _name(target)=="岑昏" and enabled(target))
	var amount := damage_after_armor(target, n+origin_bonus, element, ignore_armor)
	var hits := [{"seat": target, "amount": amount}]
	if element in ["火焰", "雷电"]:
		for other in chain_recipients(target):
			hits.append({"seat": other, "amount": damage_after_armor(other, amount, element)})
	return hits


func _damage(source: int, target: int, n: int, element: String, ignore_armor := false) -> bool:
	if winner != -1 or hp[target] <= 0 or n <= 0:
		return false
	if await Hooks.scent(self,source,target):return false
	if winner!=-1:return false
	var spread: bool = element in ["火焰", "雷电"] and chained[target]
	var hits := damage_path(target, n, element, ignore_armor)
	var relayed:=false
	for hit in hits:
		if winner != -1:
			break
		if hp[hit.seat] > 0:
			if hit.seat!=target and await Hooks.scent(self,source,hit.seat):continue
			if winner!=-1:break
			if hit.seat!=target:
				feedback.emit("relay",target,hit.seat,"",0,element)
				zone_result.emit("spread",target,hit.seat,"铁索连环",element,str(hit.amount))
				relayed=true
			await _receive_damage(source, hit.seat, hit.amount, element, hit.seat != target)
	if spread:
		for hit in hits:
			chained[hit.seat] = false
		if not relayed and winner==-1:
			zone_result.emit("unlink",target,target,"铁索连环",element,"属性伤害解除连环")
	return true


func _receive_damage(source: int, target: int, n: int, element: String, transfer: bool) -> void:
	if frame.get("name","")=="决斗" and turn[frame.source].has("zhanjue_hits"):
		turn[frame.source].zhanjue_hits.append(target)
	if source>=0 and frame.get("wine",false) and frame.get("source",-1)==source and has_skill(source,"界董卓"):
		if not turn[source].get("wine_hit",false):
			skill_followup(source,"酒池",[source],"酒杀命中 · 本回合崩坏失效")
		turn[source].wine_hit=true
	if not transfer and element=="火焰" and chained[target] and enabled(target) and _name(target)=="岑昏":
		skill_cue(target,"链祸",[target],"传导起点 · 火焰伤害 +1")
	hp[target] -= n
	feedback.emit("damage",source,target,"铁索连环" if transfer else "",n,element)
	turn[target].hurt+=1
	if source>=0:turn[source].dealt=true
	if phase=="出牌":_phase_hurt=true
	var origin := " · 来源" + _name(source) if source >= 0 else ""
	_log("%s%s受到%d点%s伤害%s" % [_name(target), "因连环" if transfer else "", n, element, origin])
	await _survival(source,target)
	if winner!=-1:return
	await Hooks.damaged(self,source,target,n,element)


func lose_hp(i:int,n:=1) -> void:
	if hp[i]<=0 or winner!=-1 or n<=0:return
	hp[i]-=n
	feedback.emit("loss",-1,i,"",n,"")
	_log("%s失去%d点体力"%[_name(i),n])
	await _survival(-1,i)
	if winner!=-1 or hp[i]<=0 or not enabled(i):return
	var hero:=_name(i)
	if hero in ["黄盖","界黄盖"]:
		var amount: int = n*(2 if hero=="黄盖" else 3)
		var gained:=_draw(i,amount)
		var buff:="，红杀无距离限制且不可闪" if hero=="界黄盖" and i==active and phase=="出牌" else ""
		skill_cue(i,"诈降",[i],"摸 %d 张牌"%gained+buff)
		if hero=="界黄盖" and i==active and phase=="出牌":turn[i].red+=n
		_log("诈降 · %s摸%d张牌"%[hero,amount])


func _survival(source:int,target:int)->void:
	if hp[target]<1:await _save(target)
	if winner!=-1 or hp[target]>0:return
	hp[target]=0
	chained[target]=false
	for zone in [hands[target],equipment[target],judgments[target],piles[target],turn[target].stored]:
		for card in zone:bin_card(card.get("original",card))
		zone.clear()
	_log("%s阵亡" % _name(target))
	if _check_defeat():return
	if source>=0 and hp[source]>0:
		_log("%s击败先锋，摸%d张" % [_name(source),_draw(source,2)])
	await Hooks.death(self,source,target)


func attack_power(source: int, _title: String, _action_no: int) -> int:
	return 1+int(state[source].fury)+int(turn[source].roar)+(maxi(1,_wine) if active==source and boosted else 0)


func _attack(source: int, target: int, c: Dictionary, proactive: bool) -> void:
	var victims := [target]
	var limit:=1
	if _weapon(source)=="方天画戟" and frame.last_hand:limit+=2
	if enabled(source) and _name(source)=="吕布" and state[source].awake and source==active and phase=="出牌":limit+=2
	if limit>1:
		while victims.size()<limit and winner==-1:
			var seats := []
			var labels := []
			var ai := -1
			for other in _attack_targets(source,c):
				if other not in victims:
					if _team(other) != _team(source):
						ai = seats.size()
					seats.append(other)
					labels.append("追加 " + _name(other))
			if seats.is_empty():
				break
			var undo:=victims.slice(1)
			for j in undo:labels.append("取消追加 · "+_name(j))
			labels.append("不再追加")
			var context:={"seats":seats+undo+[-1],"selected_seats":victims.duplicate(),"undo_seats":undo,"remaining":limit-victims.size()}
			var pick := await _ask(source, "halberd", "神戟 · 可追加目标" if enabled(source) and _name(source)=="吕布" and state[source].awake else "方天画戟 · 最后一张手牌，可追加目标", labels, [], ai if ai >= 0 else labels.size()-1,context)
			if winner!=-1:return
			var chosen:int=context.seats[pick]
			if chosen<0:break
			if chosen in undo:victims.erase(chosen)
			else:victims.append(chosen)
	await Hooks.declare(self,victims)
	if winner!=-1:return
	var n := attack_power(source, c.name, _actions if proactive else 0)
	var roar:int=turn[source].roar
	turn[source].roar=0
	frame.hit=false
	frame.wine=active==source and boosted
	if active == source:
		boosted = false
		_wine=0
	if proactive:_riding_cue(source,victims)
	if state[source].fury:skill_followup(source,"裸衣",victims,"杀的基础伤害 +1")
	if has_skill(source,"界黄忠") and proactive:
		var far:=victims.filter(func(j):return distance(source,j)>reach(source))
		if not far.is_empty():skill_cue(source,"烈弓",far,"无视攻击距离，使用"+c.name)
	if proactive and _attacks>1 and enabled(source) and _name(source)=="张飞":
		skill_cue(source,"咆哮",victims,"不限次数 · 本阶段第 %d 张杀"%_attacks+("，伤害 +%d"%roar if roar else ""))
		_log("咆哮 · 张飞使用本阶段第%d张杀"%_attacks)
	if enabled(source) and _name(source)=="吕布":
		skill_cue(source,"无双",victims,"需连续打出 2 张闪")
		if state[source].awake and proactive and (victims.size()>1 or _attacks>1):
			skill_cue(source,"神戟",victims,"一杀指定 %d 人"%victims.size() if victims.size()>1 else "本阶段额外使用杀")
	for victim in resolution_order():
		if victim not in victims:
			continue
		if winner != -1:
			return
		if hp[victim] > 0:
			var to:int=await Hooks.redirect(self,source,victim)
			# Light additional and redirected targets without replaying the
			# original card or disclosing the contents of a response prompt.
			if winner==-1 and to!=target and to>=0:
				feedback.emit("follow",source,to,c.name,0,DAMAGE_TYPES[c.name])
			await Hooks.on_attack(self,source,to)
			if not await Hooks.invalid(self,to):await _strike(source,to,c,n)
	if not frame.hit:turn[source].roar+=roar


func stops_attack(armor: String, c: Dictionary) -> bool:
	return (armor == "仁王盾" and c.suit in ["黑桃", "梅花"]) or (armor == "藤甲" and c.name == "杀")


func elemental_preview(j: int, target: int) -> Dictionary:
	if target not in targets(j):
		return {}
	var c: Dictionary = hands[active][j]
	if c.name not in ["火杀", "雷杀", "火攻"]:
		return {}
	var element: String = DAMAGE_TYPES[c.name]
	var power := 1
	var pierce := false
	if c.name in ATTACKS:
		pierce = _weapon(active) == "青釭剑"
		if not pierce and stops_attack(_armor(target), c) and suit(active,c)==c.suit:
			return {"blocked": _armor(target)}
		power = attack_power(active, c.name, _actions + 1)
		if _weapon(active) == "古锭刀" and hands[target].is_empty():
			power += 1
	return {"element": element, "hits": damage_path(target, power, element, pierce)}


func _twin_blades(source: int, target: int) -> void:
	var prompt := "雌雄双股剑 · 是否对%s发动？由目标选择弃牌或让你摸牌" % _name(target)
	var activate := await _ask(source, "twins", prompt, ["发动","不发动"], [], 0)
	if winner != -1 or activate != 0:
		return
	skill_cue(source,"雌雄双股剑",[target],"由目标选择弃牌或让攻击者摸牌")
	_log("%s对%s发动雌雄双股剑" % [_name(source), _name(target)])
	if not hands[target].is_empty():
		# Keep the draw alternative on page one even with a large hand.
		var labels := ["让%s摸1张" % _name(source)]
		var options := [{}]
		var ai := 0
		var lowest := 6
		var dodges := _responses(target, "闪")
		for card in hands[target]:
			labels.append("弃置" + card.name + " " + Cards.mark(card))
			options.append(card)
			# Save defensive cards, including those usable through a conversion.
			if _team(target) == _team(source) or dodges.any(func(x): return x.id == card.id):
				continue
			var value := _value(card)
			if value < lowest:
				lowest = value
				ai = options.size() - 1
		prompt = "雌雄双股剑 · 点选一张手牌弃置，或让%s摸1张牌" % _name(source)
		var choice := await _ask(target, "drop", prompt, labels, options, ai)
		if winner != -1:
			return
		if choice > 0:
			var lost: Dictionary = options[choice]
			_pay(target, lost)
			skill_update(source,"雌雄双股剑",[target],"弃置 1 张手牌")
			_log("雌雄双股剑 · %s弃置%s" % [_name(target), lost.name])
			await flush_losses()
			return
	if _draw(source, 1) > 0:
		skill_update(source,"雌雄双股剑",[source],"对方未弃牌 · 摸 1 张")
		_log("雌雄双股剑 · %s摸1张" % _name(source))


func _strike(i: int, target: int, c: Dictionary, amount: int) -> void:
	amount+=int(frame.get("liegong",{}).get(target,0))
	var weapon := _weapon(i)
	var pierce := weapon == "青釭剑"
	var armor := "" if pierce else _armor(target)
	var enemy := _team(i) != _team(target)
	_log("%s对%s使用%s %s" % [_name(i), _name(target), c.name, Cards.mark(c)])
	if weapon == "雌雄双股剑" and male(i)!=male(target):
		await _twin_blades(i, target)
		if winner != -1:
			return
	if stops_attack(armor, c):
		_log("%s的%s使%s无效" % [_name(target), armor, c.name])
		armor_blocked.emit(i,target,armor,c.name)
		return
	if weapon == "古锭刀" and hands[target].is_empty():
		amount += 1
	var element: String = DAMAGE_TYPES[c.name]
	var incoming:int=damage_path(target,amount,element,pierce)[0].amount
	var prompt := "%s使用%s，预计受到%d点%s伤害" % [_name(i), c.name, incoming, element]
	if element != "普通":
		var linked := chain_recipients(target)
		if not linked.is_empty():
			prompt += "，将传导至%d人" % linked.size()
	var dodged:=false
	if target not in frame.nododge:
		var roulin:bool=(_name(i)=="界董卓" and enabled(i) and not male(target)) or (_name(target)=="界董卓" and enabled(target) and not male(i))
		var twice:=(_name(i)=="吕布" and enabled(i)) or roulin
		var need:="肉林" if roulin else "无双"
		if roulin:skill_cue(i if male(i) else target,"肉林",[target],"需连续打出 2 张闪")
		dodged=await _dodge(target,prompt+("，"+need+" · 出闪 1/2" if twice else "，是否出闪？"),pierce,i,c.name)
		if twice and dodged:dodged=await _dodge(target,need+" · 还需一张【闪】 2/2",pierce,i,c.name)
	else:_log(_name(target)+"不能使用【闪】")
	if winner != -1:
		return
	if dodged:
		if enabled(i) and _name(i)=="张飞":
			skill_cue(i,"咆哮",[i],"杀被闪避 · 下次杀伤害 +1")
			turn[i].roar+=1
		if weapon == "青龙偃月刀" and can_target(i,target) and not is_empty_city(target):
			await _request_attack(i, "青龙偃月刀 · 可对%s追加一次攻击" % _name(target), enemy, target)
			return
		if weapon != "贯石斧" or hands[i].size() + equipment[i].size() < 2:
			return
		if await _ask(i, "axe", "贯石斧 · 弃置两张牌使本次攻击命中？", ["弃牌强攻","放弃"], [], 0 if enemy else 1) == 1:
			return
		var paid := await _choose_pair(i, true, "贯石斧")
		if paid.is_empty():
			return
		for cost in paid:
			_pay(i, cost)
		_log("%s发动贯石斧，弃置%s和%s" % [_name(i), paid[0].name, paid[1].name])
	if weapon == "寒冰剑" and hands[target].size() + equipment[target].size() + judgments[target].size() >= 2:
		var decision := await _ask(i, "frost", "寒冰剑 · 防止伤害，改为弃掉目标两张牌？", ["弃置两张","造成伤害"], [], 0 if amount == 1 and hp[target] > 2 else 1)
		if decision == 0:
			for n in 2:
				await Tactics.take_one(self, i, target, false)
			return
	if weapon == "麒麟弓":
		var rides: Array = equipment[target].filter(func(x): return x.kind in ["进攻坐骑","防御坐骑"])
		var ride := await _select(i, "bow", "麒麟弓 · 弃掉目标的一张坐骑牌", rides, "不发动", enemy)
		if not ride.is_empty():
			_pay(target, ride)
			_log("麒麟弓 · 弃置%s的%s" % [_name(target),ride.name])
	await flush_losses()
	if not await _damage(i, target, amount, element, pierce):return
	frame.hit=true


func ai_step() -> bool:
	if heroes.is_empty() or winner != -1:
		return false
	if not pending.is_empty():
		return respond(pending.ai)
	if active < 0:
		var best := -1
		var high := -1
		for i in available():
			var score: int = (max_hp[i] - hp[i]) * 3
			for c in hands[i]:
				score += 4 if c.name in ATTACKS or c.kind == "普通锦囊" else 1
			if score > high:
				best = i
				high = score
		return begin_turn(best)
	if not _can_act():
		return end_turn()
	if not turn[active].silent:
		var skill:String=Actives.recommend(self,active)
		if skill!="" and skill in skill_options():return activate(skill)
	var choice := Advisor.best(self)
	match choice.action:
		"play": return play(choice.j, choice.to)
		"recast": return recast(choice.j)
		"spear": return play_spear(choice.to)
	return end_turn()
