extends RefCounted
## Active skills that need their own decisions or resolution after a card.
## Keep provisional selections out of the physical piles until commitment.
const Cards = preload("res://cards.gd")
const OWN = ["战绝", "去疾", "明鉴", "极奢", "攻心", "蛊惑", "密诏"]


static func _others(b, i: int, with_hand := false) -> Array:
	return b._order(i).filter(func(j):return j != i and (not with_hand or not b.hands[j].is_empty()))


static func _injured(b, i: int) -> Array:
	return b._order(i).filter(func(j):return b.hp[j] < b.max_hp[j])


static func _recipients(b, i: int) -> Array:
	var challengers := _others(b, i, true)
	return _others(b, i).filter(func(j):return challengers.any(func(k):return k != j))


static func rebel_targets(b, i: int) -> Array:
	var result := []
	for j in _others(b, i):
		if b.has_skill(j,"刘封") and b.piles[j].size() >= 2 and j in b.virtual_targets(i,"杀"):
			result.append(j)
	return result


static func available(b, i: int, skill: String) -> bool:
	match skill:
		"战绝":
			return b.turn[i].get("zhanjue_drawn",0) < 2 and not b.hands[i].is_empty() and not b.virtual_targets(i,"决斗").is_empty()
		"去疾":
			var lost: int = b.max_hp[i] - b.hp[i]
			return lost > 0 and b.Actives._owned(b,i).size() >= lost
		"明鉴":return not b.hands[i].is_empty() and not _others(b,i).is_empty()
		"极奢":return b.hand_limit(i) > 0
		"攻心":return b.state[i].awake and not _others(b,i,true).is_empty()
		"密诏":return not b.hands[i].is_empty() and not _recipients(b,i).is_empty()
		"蛊惑":return b.Bluff.can_play(b,i)
	return false


static func recommend(b, i: int, skill: String) -> bool:
	match skill:
		"战绝":
			if b.hands[i].size() > 2 or b.hp[i] <= 1:return false
			return b.Actives._can_harm(b,i,b.virtual_targets(i,"决斗"))
		"去疾":
			var lost: int = b.max_hp[i] - b.hp[i]
			var red: int = b.Actives._owned(b,i).filter(func(c):return Cards.red(c)).size()
			var allies: int = _injured(b,i).filter(func(j):return b._team(j)==b._team(i)).size()
			return red >= lost or allies >= 2
		"明鉴":return b.Actives._can_help(b,i,_others(b,i))
		"极奢":return b.hand_limit(i) > 1 or b.hands[i].is_empty()
		"攻心":return b.Actives._can_harm(b,i,_others(b,i,true))
		"密诏":return b.Actives._can_help(b,i,_recipients(b,i)) and b.Actives._can_harm(b,i,_others(b,i,true))
		"陷嗣":return b.Actives._can_harm(b,i,rebel_targets(b,i))
		"蛊惑":return b.Bluff.recommend(b,i)
	return false


static func execute(b, i: int, skill: String) -> void:
	match skill:
		"战绝":await _all_duel(b,i)
		"去疾":await _cure(b,i)
		"明鉴":await _grant(b,i)
		"极奢":
			if not await b.Actives.confirm_action(b,i,"极奢 · 摸一张牌，本回合手牌上限降至%d" % (b.hand_limit(i)-1),"摸一张牌"):return
			b.Actives._commit(b,i,skill,[i],"摸 1 张，手牌上限降至 %d"%(b.hand_limit(i)-1))
			var n:int=b._draw(i,1)
			if n==0:b.skill_update(i,skill,[i],"未摸到牌，手牌上限 −1")
			b.turn[i].jishe = b.turn[i].get("jishe",0)+1
			b._log("极奢 · 本回合手牌上限降至%d" % b.hand_limit(i))
		"攻心":await _probe(b,i)
		"密诏":await _edict(b,i)
		"陷嗣":await _rebel_attack(b,i)
		"蛊惑":await b.Bluff.play(b,i)


static func _all_duel(b, i: int) -> void:
	var to: int = await b.Actives._select_seat(b,i,"战绝 · 将全部%d张手牌当决斗" % b.hands[i].size(),b.virtual_targets(i,"决斗"))
	if to < 0:return
	b.Actives._commit(b,i,"战绝",[to],"全部手牌当【决斗】")
	var costs := []
	for c in b.hands[i].duplicate():costs.append(b.take_hand(i,c))
	# A duel can be nullified, and HP deltas cannot distinguish its own
	# damage from a recovery, cost or retaliation in the same resolution.
	var hits := []
	b.turn[i].zhanjue_hits = hits
	await b.virtual_play(i,"决斗",costs,to)
	b.turn[i].erase("zhanjue_hits")
	if b.winner != -1:return
	var count := 0
	var recipients:=[]
	# The initiator and the injured character draw separately. Liu Chen
	# draws twice if he himself lost the duel.
	if b.hp[i] > 0:count += b._draw(i,1)
	for seat in b.resolution_order():
		if seat not in hits or b.hp[seat] <= 0:continue
		var n: int = b._draw(seat,1)
		if seat == i:count += n
		else:
			if n>0:recipients.append(seat)
			b._log("战绝 · %s受伤，摸%d张牌" % [b._name(seat),n])
	if count>0:recipients.push_front(i)
	if not recipients.is_empty():
		var effect:="决斗结束，摸 %d 张牌"%count if recipients==[i] else "决斗结束，各摸 1 张牌"
		b.skill_update(i,"战绝",recipients,effect)
	b.turn[i].zhanjue_drawn = b.turn[i].get("zhanjue_drawn",0) + count
	b._log("战绝 · 刘谌本阶段因此技能共摸%d张牌" % b.turn[i].zhanjue_drawn)


static func _cure(b, i: int) -> void:
	var x: int = b.max_hp[i] - b.hp[i]
	var pool: Array = b.Actives._owned(b,i)
	var costs := []
	for n in x:
		var labels := []
		var weights := []
		for c in pool:
			labels.append(b._option_label(i,c))
			weights.append(b._value(c) + (0 if Cards.red(c) else 20))
		labels.append("取消发动")
		var context := {"selected_ids":costs.map(func(c):return c.id), "remaining":x-n}
		var prompt := "去疾 · 选择第%d/%d张弃牌，含黑色牌则治疗后失去1点体力" % [n+1,x]
		var choice: int = await b._ask(i,"pay",prompt,labels,pool,weights.find(weights.min()),context)
		if b.winner != -1 or choice == pool.size():return
		costs.append(pool.pop_at(choice))
	var seats := _injured(b,i)
	var targets := []
	while targets.size() < x and not seats.is_empty():
		var pick: int = b.Actives._prefer(b,i,seats,true) if b.Actives._can_help(b,i,seats) else -1
		var prompt := "去疾 · 选择至多%d名已受伤的角色，已选%d人" % [x,targets.size()]
		var to: int = await b.choose(i,prompt,seats,pick,true,targets,true,"结束选择",not targets.is_empty())
		if to == -2:return
		if to < 0:break
		if to in targets:
			targets.erase(to)
			seats.append(to)
		else:
			targets.append(to)
			seats.erase(to)
	if targets.is_empty() or b.winner != -1:return
	b.Actives._commit(b,i,"去疾",targets,"弃 %d 张牌，各回复 1 点体力"%x)
	for c in costs:b._pay(i,c)
	await b.flush_losses()
	for j in b.resolution_order():
		if j in targets and b.hp[j] > 0:b._heal(j,1,i)
	if b.hp[i] > 0 and costs.any(func(c):return not Cards.red(c)):
		b.skill_update(i,"去疾",targets,"各回复 1 点，司马朗失去 1 点")
		b._log("去疾 · 弃牌包含黑色牌，司马朗失去1点体力")
		await b.lose_hp(i)


static func _give_hand(b, i: int, to: int, skill: String, other: int = -1) -> void:
	var cards: Array = b.hands[i].duplicate()
	if skill=="明鉴":
		b.Actives._commit(b,i,skill,[to],"获 %d 张，下回合手牌与杀上限 +1"%cards.size())
	else:
		b.Actives._commit(b,i,skill,[to,other],"%s获 %d 张，与%s拼点"%[b._name(to),cards.size(),b._name(other)])
	for c in cards:b.gain(to,b.take_hand(i,c))
	b._log("%s · %s将%d张手牌交给%s" % [skill,b._name(i),cards.size(),b._name(to)])


static func _grant(b, i: int) -> void:
	var to: int = await b.Actives._select_seat(b,i,"明鉴 · 交出所有手牌，令其下个回合手牌上限和杀的次数各加1",_others(b,i),true)
	if to < 0:return
	_give_hand(b,i,to,"明鉴")
	b.state[to].mingjian = b.state[to].get("mingjian",0)+1
	await b.flush_losses()


static func _probe(b, i: int) -> void:
	var to: int = await b.Actives._select_seat(b,i,"攻心 · 选择一名有手牌的其他角色",_others(b,i,true))
	if to < 0:return
	b.Actives._commit(b,i,"攻心",[to],"查看其手牌")
	var shown: Array = b.hands[to].duplicate()
	var hearts := shown.filter(func(c):return b.suit(to,c)=="红桃")
	var info := "可选择一张红桃手牌展示" if not hearts.is_empty() else "没有红桃手牌"
	await b.Actives._show(b,i,"攻心 · 仅你可查看%s的手牌，%s" % [b._name(to),info],shown)
	if b.winner != -1 or hearts.is_empty():return
	var labels := []
	var values := []
	for c in hearts:
		labels.append("展示 "+Cards.mark(c)+c.name)
		values.append(b._value(c))
	labels.append("不展示")
	var best: int = values.find(values.max()) if b._team(i) != b._team(to) else hearts.size()
	var idx: int = await b._ask(i,"skill","攻心 · 选择展示的红桃手牌",labels,hearts,best)
	if b.winner != -1 or idx >= hearts.size():return
	var card: Dictionary = hearts[idx]
	var detail := "%s展示%s%s" % [b._name(to),Cards.mark(card),card.name]
	b._log("攻心 · "+detail)
	b.skill_revealed.emit(i,"攻心",detail)
	var k: int = await b.Actives._menu(b,i,"攻心 · "+detail,["弃置此牌","置于牌堆顶"],0)
	if k == 0:b._pay(to,card)
	elif k == 1:b.deck.append(b.take_hand(to,card))
	else:return
	b.skill_update(i,"攻心",[to],"弃置展示的红桃牌" if k==0 else "将展示的红桃牌置于牌堆顶")
	if b.suit(to,card)!=card.suit:b.skill_cue(to,"红颜",[to],"展示的黑桃视为红桃")
	b._log("攻心 · "+("弃置此牌" if k==0 else "置于牌堆顶"))
	await b.flush_losses()


static func _edict(b, i: int) -> void:
	var to: int = await b.Actives._select_seat(b,i,"密诏 · 选择获得你全部手牌并参加拼点的角色",_recipients(b,i),true)
	if to < 0:return
	var challengers := _others(b,i,true)
	challengers.erase(to)
	var other: int = await b.Actives._select_seat(b,i,"密诏 · 选择与%s拼点的另一名角色" % b._name(to),challengers,false,true,[to])
	if other < 0:return
	_give_hand(b,i,to,"密诏",other)
	await b.flush_losses()
	var left: Dictionary = await b.Actives._pindian(b,to,other,true,"密诏")
	if left.is_empty():return
	var right: Dictionary = await b.Actives._pindian(b,other,to,false,"密诏")
	if right.is_empty():return
	b.bin_card(b.take_hand(to,left))
	b.bin_card(b.take_hand(other,right))
	var diff := Cards.RANKS.find(left.rank)-Cards.RANKS.find(right.rank)
	var op := "＞" if diff>0 else ("＜" if diff<0 else "＝")
	var detail := "%s %s%s %s %s %s%s" % [b._name(to),Cards.mark(left),left.name,op,b._name(other),Cards.mark(right),right.name]
	b._log("密诏 · "+detail)
	b.skill_revealed.emit(i,"密诏",detail)
	await b.flush_losses()
	if b.winner != -1:return
	if diff == 0:
		b.skill_update(i,"密诏",[to,other],"拼点平局，不使用【杀】")
		return
	var source := to if diff>0 else other
	var target := other if diff>0 else to
	if b.hp[source] > 0 and b.Actives._challenge(b,source,target):
		b.skill_update(i,"密诏",[source,target],"%s胜，对%s使用【杀】"%[b._name(source),b._name(target)])
		await b.virtual_play(source,"杀",[],target,true)
	else:b.skill_update(i,"密诏",[source,target],"%s拼点获胜，无法使用【杀】"%b._name(source))


static func _rebel_attack(b, i: int) -> void:
	var targets := rebel_targets(b,i)
	if targets.is_empty():return
	var to: int = targets[0]
	if targets.size() > 1:
		to = await b.Actives._select_seat(b,i,"陷嗣 · 选择移去两张逆的刘封",targets)
		if to < 0:return
	if b.piles[to].size()==2 and targets.size()==1:
		if not await b.Actives.confirm_action(b,i,"陷嗣 · 移去%s的两张逆，视为对其使用【杀】" % b._name(to),"移去两张逆"):return
	if await remove_rebels(b,i,to):await b.virtual_play(i,"杀",[],to)


static func remove_rebels(b,i:int,to:int)->bool:
	var costs := []
	var pool: Array = b.piles[to].duplicate()
	if pool.size()<2:return false
	if pool.size()==2:costs=pool
	else:
		for n in 2:
			var context := {"selected_ids":costs.map(func(c):return c.id),"remaining":2-n}
			var card: Dictionary = await b._select(i,"cache","陷嗣 · 移去第%d/2张逆，视为对刘封使用杀" % (n+1),pool,"取消发动",true,context)
			if card.is_empty():return false
			costs.append(card)
			pool.erase(card)
	b.finish_skill_selection()
	for c in costs:
		b.piles[to].erase(c)
		b.bin_card(c)
	b.skill_cue(i,"陷嗣",[to],"移去两张逆，视为使用【杀】")
	b._log("陷嗣 · %s移去两张逆，视为对刘封使用杀" % b._name(i))
	return true
