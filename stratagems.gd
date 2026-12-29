extends RefCounted
## An active card stays out of all piles until its entire effect resolves,
## including individual responses, damage, healing and any counter chains.
const Cards = preload("res://cards.gd")


static func _victims(b, holder: int) -> Array:
	var choices := []
	if not b._gear(holder, "武器").is_empty():
		for i in 6:
			if i in b._attack_targets(holder):
				choices.append(i)
	return choices


static func targets(b, c: Dictionary) -> Array:
	var me: int = b.active
	if me < 0 or b.hp[me] <= 0 or b.winner != -1:
		return []
	match c.name:
		"南蛮入侵", "万箭齐发", "五谷丰登", "桃园结义", "无中生有":
			return [me]
		"无懈可击":
			return []
	var result := []
	for i in 6:
		if b.hp[i] <= 0:
			continue
		match c.name:
			"铁索连环":
				result.append(i)
			"火攻":
				# Playing the last card cannot make its own user a legal target.
				if b.hands[i].size() > (1 if i == me else 0):
					result.append(i)
			"决斗":
				if i != me:
					result.append(i)
			"乐不思蜀", "兵粮寸断":
				if (c.name == "乐不思蜀" and i == me) or (c.name == "兵粮寸断" and b.distance(me, i) > 1 and not (b.has_skill(me,"徐晃") and b.hands[i].size()>=b.hands[me].size())):
					continue
				if not b.judgments[i].any(func(other): return other.name == c.name):
					result.append(i)
			"借刀杀人":
				if i != me and not _victims(b, i).is_empty():
					result.append(i)
			"顺手牵羊", "过河拆桥":
				if i == me or (c.name == "顺手牵羊" and b.distance(me, i) > 1 and not (b.enabled(me) and b._name(me)=="黄月英")):
					continue
				if not (b.hands[i].is_empty() and b.equipment[i].is_empty() and b.judgments[i].is_empty()):
					result.append(i)
	return result


## One source of truth for the actual prompt and for the team's preview.
## A virtual 奇策 has a real option index but no single physical card.
static func counter_options(b, seat: int) -> Dictionary:
	var indices := []
	var labels := []
	var cards := []
	for j in b.hands[seat].size():
		var card: Dictionary = b.hands[seat][j]
		if card.name == "无懈可击":
			indices.append(j)
			cards.append(card)
			labels.append("无懈可击 " + Cards.mark(card))
		elif b.has_skill(seat,"卧龙诸葛") and not Cards.red(card):
			var cost:=card.duplicate()
			cost.as_skill="看破"
			cost.as_title="无懈可击"
			indices.append(j)
			cards.append(cost)
			labels.append("看破 · "+Cards.mark(card)+card.name+" → 无懈可击")
	if b.Bluff.can_play(b,seat):
		indices.append(-2)
		cards.append(b.Bluff.option(b,seat,"无懈可击"))
		labels.append("蛊惑 · 声明无懈可击")
	if b.has_skill(seat,"荀攸") and seat==b.active and b.phase=="出牌" and not b.turn[seat].get("奇策",false) and not b.hands[seat].is_empty():
		indices.append(-1)
		cards.append({})
		labels.append("奇策 · 全部手牌当无懈可击")
	return {"indices":indices,"labels":labels,"cards":cards}


static func _countered(b, to: int, title: String, helpful: bool = false, pool: Array = []) -> bool:
	# Responses are separate for each target of a global card. Start a new
	# priority round for each counter, reversing what the next one would do.
	if not b.frame.is_empty():
		if b.frame.card.kind=="普通锦囊" and await b.Hooks.invalid(b,to):return true
		if b.frame.unopposed:return false
	var blocked := false
	var last := -1
	var depth := 0
	while b.winner == -1:
		var played := false
		for seat in b.resolution_order():
			if b._team(seat) in b.frame.get("pass_counters",[]):
				continue
			var options := counter_options(b, seat)
			var indices: Array = options.indices
			var labels: Array = options.labels
			var cards: Array = options.cards
			if indices.is_empty():
				continue
			var ally: bool = b._team(seat) == b._team(to)
			var cancel: bool = (ally != helpful) != blocked
			var effect := "重新生效" if blocked else "失效"
			var text := "是否打出无懈可击，让「%s」对%s%s？" % [title, b._name(to), effect]
			if last >= 0:
				text = "是否抵消%s的无懈可击，让「%s」对%s%s？" % [b._name(last), title, b._name(to), effect]
			labels.append("不出无懈")
			cards.append({})
			var context := {"title": title, "target": to, "depth": depth, "pool": pool.duplicate()}
			var answer: int = await b._ask(seat, "counter", text, labels, cards, 0 if cancel else indices.size(), context)
			if b.winner != -1:
				return true
			if answer == indices.size():
				continue
			var paid:=[]
			var converted:bool=indices[answer]<0
			if indices[answer]==-2:
				var secret:Dictionary=await b.Bluff.response(b,seat,"无懈可击",to)
				if secret.is_empty():continue
				paid.append(secret)
			elif indices[answer]==-1:
				b.skill_cue(seat,"奇策",[to],"全部手牌当【无懈可击】")
				b.turn[seat]["奇策"]=true
				paid=b.hands[seat].duplicate()
				b.hands[seat].clear()
				b.hand_changed.emit(seat,paid.size(),0)
			else:
				var response:Dictionary=b._remove_zone(seat,"手牌",indices[answer])
				paid.append(response)
				if response.name!="无懈可击":
					converted=true
					b.skill_cue(seat,"看破",[to],"黑色手牌当【无懈可击】")
					b._log("看破 · 卧龙诸葛将%s%s当无懈可击"%[Cards.mark(response),response.name])
			b.feedback.emit("use",seat,to,"无懈可击",0,"")
			var used:Dictionary=b._converted(seat,"无懈可击",paid) if converted else paid[0]
			await b.Hooks.on_use(b,seat,used)
			var stopped:bool=await b.Bluff.ambush(b,seat,"无懈可击")
			if not stopped:
				await b.Hooks.observe(b,seat,used)
				await b.Hooks.reserve(b,seat,used)
			b.bin_cards(paid)
			await b.flush_losses()
			await b.Hooks.resolved(b,seat)
			if stopped:continue
			last = seat
			depth += 1
			blocked = not blocked
			b._log("%s打出无懈可击，「%s」对%s%s" % [b._name(seat), title, b._name(to), "失效" if blocked else "重新生效"])
			played = true
			break
		if not played:
			break
	# Public feedback only describes counters actually played. Silence
	# is identical whether nobody held a counter or everyone declined.
	if blocked and b.winner == -1:
		# Announce only the final result of the counter chain. A skill
		# invalidating an effect before this chain is not a counter.
		if title in ["乐不思蜀", "兵粮寸断"]:
			b.zone_result.emit("cancel", -1, to, title, "判定", "无懈抵消")
		elif title in ["过河拆桥", "顺手牵羊", "铁索连环"]:
			b.zone_result.emit("cancel", b.frame.source, to, title, "", "无懈抵消")
	if not blocked and (b.frame.is_empty() or (b.frame.targets.size()==1 and b.frame.source!=to)):
		await b.Hooks.retreat(b,to,title)
	return blocked


static func take_one(b, source: int, target: int, steal: bool, store:=false, title: String = "") -> Dictionary:
	if b.winner != -1:
		return {}
	var ally: bool = b._team(source) == b._team(target)
	var labels := []
	var cards := []
	var zones := []
	var indices := []
	var scores := []
	# Only these effects offer the controller individual friendly hand cards.
	# Never put a hidden identity in the prompt or roll before commitment.
	var team_choice := ally and title in ["奇制", "过河拆桥", "顺手牵羊", "旋风"]
	if source == target or team_choice:
		for j in b.hands[target].size():
			var hand_card:Dictionary=b.hands[target][j]
			labels.append("手牌 · "+hand_card.name+" "+Cards.mark(hand_card))
			cards.append(hand_card)
			zones.append("手牌")
			indices.append(j)
			scores.append(10-b._value(hand_card))
	elif not b.hands[target].is_empty():
		labels.append("随机手牌（%d张）" % b.hands[target].size())
		cards.append({})
		zones.append("手牌")
		indices.append(-1)
		scores.append(5)
	for area in ["装备", "判定"]:
		var pile: Array = b.equipment[target] if area == "装备" else b.judgments[target]
		for j in pile.size():
			var c: Dictionary = pile[j]
			labels.append(area + " · " + c.name)
			cards.append(c)
			zones.append(area)
			indices.append(j)
			if area == "判定":
				scores.append(30 if ally else -5)
			elif c.name == "白银狮子" and b.hp[target] < b.max_hp[target]:
				scores.append(12 if ally else 2)
			else:
				scores.append(1 if ally else 6 + b._value(c))
	if labels.is_empty():
		return {}
	var text := "选择要从%s处%s的一张牌" % [b._name(target), "暂存" if store else ("获得" if steal else "弃置")]
	var context := {"zone_seat":target}
	if team_choice:
		context.hand_seat = target
		context.hand_action = "获得" if steal else "弃置"
		text = "%s · %s%s的一张牌" % [title, context.hand_action, b._name(target)]
		if title == "奇制":text += "，再令其摸一张"
	var pick: int = await b._ask(source, "zone", text, labels, cards, scores.find(scores.max()), context)
	if b.winner != -1:
		return {}
	var idx: int = indices[pick]
	if idx < 0:
		idx = b._rng.randi_range(0, b.hands[target].size() - 1)
	var zone: String = zones[pick]
	var chosen: Dictionary = b._remove_zone(target, zone, idx)
	if store:
		b.stash(target,chosen)
	elif steal:
		b.gain(source,chosen)
	else:
		b.discarded(target,chosen)
	var desc: String = "一张手牌" if (steal or store) and zone == "手牌" else "「%s」" % chosen.name
	if not title.is_empty():
		# A converted delay leaves the board under its displayed name,
		# even though the original physical card goes to the new pile.
		var detail := "手牌 −1"
		if zone == "手牌":
			var count: int = b.hands[target].size()
			if not steal:desc = "手牌【%s】" % chosen.name
			desc += "（%d → %d）" % [count + 1, count]
		else:
			detail = "%s · %s" % [zone, cards[pick].name]
			desc = "%s区的【%s】" % [zone, cards[pick].name]
			if chosen.name != cards[pick].name:desc += "（原牌【%s】）" % chosen.name
		b._log("%s · %s%s了%s的%s" % [title, b._name(source), "获得" if steal else "弃置", b._name(target), desc])
		b.zone_result.emit("take" if steal else "discard", source, target, title, zone, detail)
	else:
		b._log("%s%s了%s的%s" % [b._name(source), "暂存" if store else ("获得" if steal else "弃置"), b._name(target), desc])
	await b.flush_losses()
	return chosen


static func _duel(b, source: int, target: int) -> void:
	var me := target
	var them := source
	for role in [source,target]:
		# 离间 is already unanswerable. Do not attribute that to 无双.
		if not b.frame.unopposed and b.enabled(role) and b._name(role)=="吕布":
			var other:int=target if role==source else source
			b.skill_cue(role,"无双",[other],"决斗每轮需连出两张【杀】")
	while b.winner == -1:
		var times:=2 if b.enabled(them) and b._name(them)=="吕布" else 1
		for k in times:
			var attack:Dictionary={}
			if not b.frame.unopposed:
				var prompt:="与%s决斗，打出【杀】或受伤"%b._name(them)
				if times==2:prompt+=" · 无双 %d/2"%(k+1)
				attack=await b._request_attack(me,prompt,true,-1,"决斗",them)
			if b.winner!=-1:return
			if attack.is_empty():
				if b.state[them].fury:b.skill_followup(them,"裸衣",[me],"决斗伤害 +1")
				await b._damage(them,me,1+int(b.state[them].fury),"普通")
				return
		var temp := me
		me = them
		them = temp


static func _surge(b, source: int) -> void:
	var n := 2
	var allies := 0
	var living: Array = b._order(source)
	for i in living:
		if b._team(source) == b._team(i):
			allies += 1
	if allies * 2 < living.size():
		n += 1
	b._log("无中生有 · %s摸%d张" % [b._name(source), b._draw(source, n)])


static func _harvest(b, target: int, pool: Array) -> void:
	if pool.is_empty():
		return
	var labels := []
	var values := []
	for c in pool:
		labels.append(c.name + " " + Cards.mark(c))
		values.append(b._value(c))
	var pick: int = await b._ask(target, "harvest", "五谷丰登 · 选择一张亮出的牌收入手中", labels, pool.duplicate(), values.find(values.max()))
	if b.winner == -1:
		var c: Dictionary = pool.pop_at(pick)
		b.gain(target,c)
		b._log("五谷丰登 · %s获得%s %s" % [b._name(target), c.name, Cards.mark(c)])


static func pick_direction(b, source: int, title: String, context: Dictionary = {}) -> int:
	var paths := [b.group_order(source, true), b.group_order(source, false)]
	var labels := []
	var best := 0
	for x in 2:
		var path: Array = b.group_targets(source, title, paths[x])
		path.erase(source)
		var direction := "顺时针" if x == 0 else "逆时针"
		if not path.is_empty():
			var neighbor: int = path[0]
			var ally: bool = b._team(source) == b._team(neighbor)
			if ally == (title in ["五谷丰登","桃园结义"]):
				best = x
			labels.append(direction + " · 下位" + b._name(neighbor))
		else:
			labels.append(direction)
	var ctx := context.duplicate()
	ctx.title = title
	if ctx.has("toggle_skill"):
		ctx.cancel_index = labels.size()
		labels.append("取消发动")
	return await b._ask(source, "direction", title + " · 选择结算方向", labels, [], best, ctx)


static func _global(b, source: int, title: String, direction_index:int=-1) -> void:
	var index := direction_index
	if index < 0:index = await pick_direction(b, source, title)
	if b.winner != -1 or index not in [0,1]:return
	var order: Array = b.group_order(source, index == 0)
	b._log("%s选择%s结算%s" % [b._name(source), "顺时针" if index == 0 else "逆时针", title])
	var recipients:Array=b.group_targets(source, title, order)
	await b.Hooks.declare(b,recipients)
	var pool := []
	if title == "五谷丰登":
		for i in order:
			var next: Dictionary = b._top()
			if next.is_empty():
				break
			pool.append(next)
		b._log("五谷丰登 · 亮出" + "、".join(pool.map(func(c): return c.name + Cards.mark(c))))
	for i in order:
		if b.winner != -1:
			break
		if b.hp[i]<=0 or i not in recipients:continue
		if title in ["南蛮入侵", "万箭齐发"]:
			if i == source:
				continue
			if b._gear(i, "防具").get("name", "") == "藤甲":
				b._log("%s的藤甲免疫%s" % [b._name(i), title])
				b.armor_blocked.emit(source,i,"藤甲",title)
				continue
		if title == "桃园结义" and b.hp[i] >= b.max_hp[i]:
			continue
		if await _countered(b, i, title, title in ["桃园结义", "五谷丰登"], pool):
			continue
		match title:
			"南蛮入侵":
				var damage:=1+int(b.frame.get("hanyong",false))
				var prompt:="南蛮入侵 · 打出一张【杀】或受%d点伤害"%damage
				var card: Dictionary = await b._request_attack(i, prompt, true, -1, title, source)
				if card.is_empty() and b.winner == -1:
					await b._damage(source, i, damage, "普通")
			"万箭齐发":
				var damage:=1+int(b.frame.get("hanyong",false))
				var dodged: bool = await b._dodge(i, "万箭齐发 · 打出【闪】或受%d点伤害"%damage, false, source, title)
				if not dodged and b.winner == -1:
					await b._damage(source, i, damage, "普通")
			"桃园结义":
				b._heal(i, 1, source)
			"五谷丰登":
				await _harvest(b, i, pool)
	b.bin_cards(pool)


# Conversions choose all required targets privately, then pay and announce.
# Real cards still use the same prompts during their normal resolution.
static func prepare_conversion(b, source: int, title: String, target: int, skill: String) -> Dictionary:
	var direct := {}
	match title:
		"南蛮入侵", "万箭齐发", "桃园结义", "五谷丰登":
			var direction := await pick_direction(b,source,title,{"toggle_skill":skill})
			if direction not in [0,1]:return {"cancelled":true}
			direct.direction = direction
		"铁索连环":
			var chain := await _chain_targets(b,source,target,true)
			if chain.is_empty():return {"cancelled":true}
			direct.chain = chain
		"借刀杀人":
			var victim := await _borrow_target(b,source,target,true)
			if victim < 0:return {"cancelled":true}
			direct.victim = victim
	return direct


# Virtual cards use the actor as the engine's group placeholder. Translate
# only committed decisions to the actual recipients before drawing a cue.
static func conversion_targets(b, source:int, target:int, title:String, direct:Dictionary) -> Array:
	if direct.has("direction"):
		return b.group_targets(source, title, b.group_order(source, direct.direction==0))
	if direct.has("chain"):return direct.chain
	if direct.has("victim"):return [target,direct.victim]
	return [target]


static func _borrow_target(b, source: int, holder: int, provisional := false) -> int:
	var candidates := _victims(b, holder)
	if candidates.is_empty():return -1
	var labels := []
	var values := []
	for i in candidates:
		labels.append(b._name(i) + " · 体力 %d" % b.hp[i])
		var hostile: bool = b._team(source) != b._team(i)
		values.append((30 if hostile else 0) - b.hp[i] + (4 if hostile and i in [1, 4] else 0))
	if provisional:
		labels.append("取消发动")
		candidates.append(-1)
	var pick: int = await b._ask(source, "borrow", "借刀杀人 · 指定%s攻击范围内的一人" % b._name(holder), labels, [], values.find(values.max()), {"seats":candidates,"selected_seats":[holder]})
	return candidates[pick] if b.winner == -1 else -1


static func _borrow(b, source: int, holder: int, victim := -1) -> void:
	if victim < 0:victim = await _borrow_target(b,source,holder)
	# A failed bluff challenge can remove the weapon after target selection.
	if victim < 0 or victim not in _victims(b,holder):return
	b._log("借刀杀人 · 指定%s攻击%s" % [b._name(holder), b._name(victim)])
	if await _countered(b, holder, "借刀杀人", b._team(holder) == b._team(source)):
		return
	if await b._forced_attack(holder, victim):
		return
	if b.winner == -1:
		for j in b.equipment[holder].size():
			if b.equipment[holder][j].kind == "武器":
				var weapon: Dictionary = b._remove_zone(holder, "装备", j)
				b.gain(source,weapon)
				b._log("借刀杀人 · %s获得%s的%s" % [b._name(source), b._name(holder), weapon.name])
				break


static func _chain_targets(b, source: int, target: int, provisional := false) -> Array:
	var choices := [target]
	var candidates := []
	var labels := []
	var recommended := -1
	for i in b._order(source):
		if i==target or not b.can_target(source,i):continue
		candidates.append(i)
		labels.append("%s · %s" % [b._name(i), "重置" if b.chained[i] else "横置"])
		if b.chained[i] == (b._team(source) == b._team(i)):
			recommended = labels.size() - 1
	labels.append("仅选" + b._name(target))
	var text := "铁索连环 · 将%s%s，可再选一人" % ["重置" if b.chained[target] else "横置", b._name(target)]
	var seats := candidates+[-1]
	if provisional:
		labels.append("取消发动")
		seats.append(-2)
	var pick: int = await b._ask(source, "chain", text, labels, [], recommended if recommended >= 0 else candidates.size(), {"seats":seats,"selected_seats":[target]})
	if pick > candidates.size():return []
	if pick < candidates.size():
		choices.append(candidates[pick])
	return choices


static func _bind(b, source:int, target:int, choices:Array=[]) -> void:
	if choices.is_empty():choices=await _chain_targets(b,source,target)
	if b.winner!=-1:return
	await b.Hooks.declare(b,choices)
	for i in b.resolution_order():
		if i not in choices:
			continue
		if b.winner != -1:
			return
		if await _countered(b, i, "铁索连环", b.chained[i]):
			continue
		b.chained[i] = not b.chained[i]
		var result:="进入连环" if b.chained[i] else "解除连环"
		b.zone_result.emit("link" if b.chained[i] else "unlink",source,i,"铁索连环","连环",result)
		b._log("铁索连环 · %s%s" % [b._name(i), result])


static func _ignite(b, source: int, target: int) -> void:
	var shown: Array = b.hands[target].duplicate()
	if shown.is_empty():
		return
	var labels := []
	for c in shown:
		labels.append("展示 " + c.name + " " + Cards.mark(c))
	var show: int = await b._ask(target, "show", "火攻 · 选择一张手牌公开展示", labels, shown, b._rng.randi_range(0, shown.size() - 1))
	if b.winner != -1:
		return
	var card: Dictionary = shown[show]
	var reveal := {"name":card.name, "suit":card.suit, "rank":card.rank}
	reveal.make_read_only()
	var suit: String = b.suit(target, card)
	var displayed := "%s展示%s%s" % [b._name(target), Cards.mark(reveal), reveal.name]
	if suit != reveal.suit:
		b.skill_cue(target,"红颜",[target],"展示黑桃，按红桃结算火攻")
		displayed += "（视为%s）" % suit
	b._log("火攻 · " + displayed)
	b.fire_revealed.emit(source, target, reveal, suit)
	var matching := []
	var indices := []
	var costs := []
	labels = []
	for j in b.hands[source].size():
		var c: Dictionary = b.hands[source][j]
		if b.suit(source,c)==suit:
			indices.append(j)
			matching.append(c)
			costs.append(b._value(c))
			labels.append("弃 " + c.name + " " + Cards.mark(c))
	# Always let the source see the revealed face and pass explicitly.
	# Keep a voluntary pass indistinguishable from a missing suit.
	var context := {"title":"火攻", "target":target, "reveal":reveal, "suit":suit,
		"require_pass":true, "pass_index":indices.size()}
	var ai: int = indices.size()
	if not costs.is_empty():
		ai = costs.find(costs.min())
	matching.append({})
	labels.append("放弃火攻")
	var text := "%s，可弃一张%s手牌造成1点火焰伤害" % [displayed, suit]
	if indices.is_empty():
		text = "%s，你没有可弃的%s手牌，本次火攻不会造成伤害" % [displayed, suit]
	var pay: int = await b._ask(source, "ignite", text, labels, matching, ai, context)
	if b.winner != -1:
		return
	if pay == indices.size():
		b._log("火攻 · %s未弃牌，未造成伤害" % b._name(source))
		return
	var spent: Dictionary = b._remove_zone(source,"手牌",indices[pay])
	b.discarded(source,spent)
	await b.flush_losses()
	if b.suit(source,spent)!=spent.suit:
		b.skill_cue(source,"红颜",[target],"黑桃当红桃，支付火攻")
	b._log("火攻 · %s弃置%s %s" % [b._name(source), spent.name, Cards.mark(spent)])
	await b._damage(source, target, 1, "火焰")


static func resolve(b, c: Dictionary, to: int, direct:Dictionary={}) -> void:
	var actor:int=b.frame.source
	var title:String=c.name
	# Never animate from targets(): it also runs during private previews.
	if title=="顺手牵羊" and b.enabled(actor) and b._name(actor)=="黄月英" and b.distance(actor,to)>1:
		b.skill_cue(actor,"奇才",[to],"【顺手牵羊】无距离限制")
	elif title=="兵粮寸断" and not c.get("converted",false) and b.has_skill(actor,"徐晃") and b.distance(actor,to)>1:
		b.skill_cue(actor,"断粮",[to],"【兵粮寸断】无距离限制")
	if title not in ["铁索连环","南蛮入侵","万箭齐发","五谷丰登","桃园结义"]:
		await b.Hooks.declare(b,[to])
		if b.winner!=-1:return
	match title:
		"乐不思蜀", "兵粮寸断":
			if not b.frame.spent.is_empty() and b.frame.spent[0].name!=c.name:
				c=c.duplicate()
				c.original=b.frame.spent[0]
			b.frame.spent.clear()
			b.judgments[to].append(c)
			b._log("%s置入%s的判定区" % [title, b._name(to)])
			b.zone_result.emit("place", actor, to, title, "判定", "待判定")
			return
		"南蛮入侵", "万箭齐发", "桃园结义", "五谷丰登":
			await _global(b, actor, title, direct.get("direction",-1))
		"借刀杀人":
			await _borrow(b, actor, to, direct.get("victim",-1))
		"铁索连环":
			await _bind(b, actor, to, direct.get("chain",[]))
		_:
			# An ally deliberately removing a delayed card or triggering
			# 白银狮子 should not spend the team's own counter to undo it.
			var helpful: bool = title == "无中生有" or (title in ["过河拆桥", "顺手牵羊"] and b._team(actor) == b._team(to))
			if not await _countered(b, to, title, helpful):
				match title:
					"决斗":
						await _duel(b, actor, to)
					"无中生有":
						_surge(b, actor)
					"火攻":
						await _ignite(b, actor, to)
					"过河拆桥", "顺手牵羊":
						await take_one(b, actor, to, title == "顺手牵羊", false, title)


static func judge(b, seat: int) -> Dictionary:
	# Most recently placed first. Countering the delayed effect spends no
	# judgment card. Each actual judgment reveals a fresh top card.
	var result := {"skip_play":false, "skip_draw":false}
	while b.winner == -1 and not b.judgments[seat].is_empty():
		var c: Dictionary = b.judgments[seat].pop_back()
		if not await _countered(b, seat, c.name):
			var face: Dictionary = await b.judge_card(seat,c.name)
			if not face.is_empty():
				var skip := false
				if c.name == "乐不思蜀" and b.suit(seat,face) != "红桃":
					result.skip_play = true
					skip = true
				elif c.name == "兵粮寸断" and b.suit(seat,face) != "梅花":
					result.skip_draw = true
					skip = true
				var stage := "出牌" if c.name == "乐不思蜀" else "摸牌"
				b.report_verdict(seat,c.name,face,("跳过" if skip else "照常")+stage,not skip)
				b.zone_result.emit("skip" if skip else "pass", -1, seat, c.name, "判定", ("跳过" if skip else "正常")+stage)
				await b.finish_judge(seat,face)
		b.bin_card(c.get("original",c))
	return result
