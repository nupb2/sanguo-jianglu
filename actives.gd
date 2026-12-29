extends RefCounted
## Play-phase skills share the response queue with cards. Every private
## selection can be changed until a skill commits, before any game effects.
const Cards = preload("res://cards.gd")
const Expanded = preload("res://active18.gd")
const SKILL = {
	"刘备":"仁德", "关羽":"武圣", "赵云":"龙胆", "荀彧":"驱虎", "孙权":"制衡",
	"周瑜":"反间", "黄盖":"苦肉", "袁绍":"乱击", "华佗":"青囊",
	"SP曹仁":"伪溃", "典韦":"强袭", "姜维":"挑衅", "孙尚香":"结姻",
	"李严":"督粮", "界周瑜":"反间", "界大乔":"国色",
	"界徐庶":"荐言", "界甘宁":"奇袭", "界黄盖":"苦肉", "貂蝉":"离间",
	"荀攸":"奇策", "钟繇":"活墨", "陈宫":"明策",
	"刘谌":"战绝", "司马朗":"去疾", "卧龙诸葛":"火计", "曹叡":"明鉴",
	"岑昏":"极奢", "界吕蒙":"攻心", "界于吉":"蛊惑", "徐晃":"断粮",
	"界董卓":"酒池", "刘协":"密诏",
}
const BASIC = ["杀", "火杀", "雷杀", "桃", "酒"]
const REVERSE = {"闪":"杀", "酒":"桃", "桃":"酒"}
const REPEATABLE = ["强袭", "仁德", "奇袭", "龙胆", "活墨", "武圣", "乱击",
	"战绝", "火计", "陷嗣", "极奢", "断粮", "酒池"]
const CONVERSIONS = ["奇袭", "龙胆", "活墨", "武圣", "火计", "断粮", "酒池"]


static func repeatable(b, i: int, skill: String) -> bool:
	return skill in REPEATABLE or (skill == "苦肉" and b._name(i) == "黄盖")


static func _ally(b, i: int, j: int) -> bool:
	return b._team(i) == b._team(j)


static func _alive(b, i: int) -> bool:
	return i >= 0 and b.winner == -1 and b.hp[i] > 0


static func _owned(b, i: int) -> Array:
	return b.hands[i] + b.equipment[i]


static func _take(b, i: int, c: Dictionary) -> Dictionary:
	var j: int = b.equipment[i].find(c)
	if j >= 0:
		return b._remove_zone(i, "装备", j)
	return b.take_hand(i, c)


static func _commit(b, i: int, skill: String, targets:Array, effect:String) -> void:
	b.finish_skill_selection()
	b.turn[i][skill] = true
	b.skill_cue(i, skill, targets, effect)
	b._log("%s发动%s" % [b._name(i), skill])


static func _weapons(b, i: int) -> Array:
	return _owned(b, i).filter(func(c): return c.kind == "武器")


static func _fogged(b, j: int) -> bool:
	return b.judgments[j].any(func(c): return c.name == "乐不思蜀")


static func _challenge(b, source: int, to: int) -> bool:
	return source != to and b.can_target(source, to) and not b.is_empty_city(to)


static func _duelists(b, i: int, victim: int) -> Array:
	var other := []
	for j in b._order(i):
		if j != i and b.male(j) and _challenge(b, j, victim):
			other.append(j)
	return other


static func _seats(b, i: int, skill: String) -> Array:
	var result := []
	for j in b._order(i):
		if i == j and skill not in ["解障", "荐言", "青囊"]:continue
		match skill:
			"驱虎":
				if b.hp[j] <= b.hp[i] or b.hands[j].is_empty():continue
			"青囊":
				if b.hp[j] >= b.max_hp[j]:continue
			"伪溃", "督粮":
				if b.hands[j].is_empty():continue
			"强袭":
				if j in b.turn[i].get("assaulted", []):continue
			"挑衅":
				if b.distance(j, i) > b.reach(j):continue
			"结姻":
				if not b.male(j) or b.hp[j] >= b.max_hp[j]:continue
			"离间":
				if not b.male(j) or _duelists(b, i, j).is_empty():continue
			"解障":
				if not _fogged(b, j):continue
			"荐言":
				if not b.male(j):continue
		result.append(j)
	return result


static func _prefer(b, i: int, seats: Array, helpful := false) -> int:
	var best := -1
	var high := -999
	for j in seats:
		var score: int = 50 if _ally(b, i, j) == helpful else 0
		score += 6 if j in [1, 4] else 0
		score -= b.hp[j]
		if helpful:score -= b.hands[j].size()
		if b.hp[j] == 1:score += 5
		if score > high:
			high = score
			best = j
	return best


static func _select_seat(b, i: int, prompt: String, seats: Array, helpful := false, cancel := true, selected:Array=[], skip_label := "结束选择") -> int:
	if seats.is_empty() or not _alive(b, i):return -1
	var result: int = await b.choose(i, prompt, seats, _prefer(b, i, seats, helpful), cancel, selected, false, skip_label)
	return result if _alive(b, i) else -1


static func _menu(b, i: int, prompt: String, labels: Array, best: int, cancel := false) -> int:
	if labels.is_empty() or not _alive(b, i):return -1
	var choices := labels.duplicate()
	if cancel:choices.append("取消发动")
	var idx: int = await b._ask(i, "skill", prompt, choices, [], best)
	return idx if _alive(b, i) and idx < labels.size() else -1


# Showing a single card still needs acknowledgement, as _ask normally bypasses
# a single option. Only this player's controller may see these card faces.
static func _show(b, i: int, prompt: String, shown: Array) -> void:
	if shown.is_empty():return
	var labels := []
	for card in shown:
		labels.append(card.name + " " + Cards.mark(card))
	labels.append("看完了")
	await b._ask(i, "inspect", prompt, labels, shown + [{}], shown.size())


static func _materials(b, i: int, skill: String) -> Array:
	var result := []
	for card in _owned(b, i):
		match skill:
			"奇袭":
				if not Cards.red(card):result.append(card)
			"国色":
				if card.suit == "方块":result.append(card)
			"活墨":
				if not Cards.red(card) and card.kind != "基本":result.append(card)
			"明策":
				if card.kind in b.GEAR or card.name in b.ATTACKS:result.append(card)
			"龙胆":
				if card.name in REVERSE:result.append(card)
			"武圣":
				if Cards.red(card):result.append(card)
			"火计":
				if card in b.hands[i] and Cards.red(card):result.append(card)
			"断粮":
				if not Cards.red(card) and (card.kind == "基本" or card.kind in b.GEAR):result.append(card)
			"酒池":
				if card in b.hands[i] and card.suit == "黑桃":result.append(card)
	return result


# Paying with equipment may change attack range. Restore the original state
# synchronously before returning a choice to either controller.
static func _virtual_seats(b, i: int, title: String, skill: String, cost: Dictionary = {}) -> Array:
	var old: Array = b.equipment[i]
	if cost in old:
		b.equipment[i] = old.filter(func(c): return c != cost)
	var seats: Array = b.virtual_targets(i, title).duplicate()
	b.equipment[i] = old
	if skill == "奇策" and title == "火攻":
		seats.erase(i)
	return seats


static func _conversions(b, i: int, skill: String, cost: Dictionary = {}) -> Array:
	var names := []
	if skill == "奇策":
		for title in Cards.DATA:
			if Cards.DATA[title][1] == "普通锦囊" and title != "无懈可击":
				names.append(title)
	elif skill == "龙胆":
		if cost.name in REVERSE:names.append(REVERSE[cost.name])
	elif skill == "武圣":
		names.append("杀")
	elif skill == "国色":
		names.append("乐不思蜀")
	elif skill == "奇袭":
		names.append("过河拆桥")
	elif skill == "火计":
		names.append("火攻")
	elif skill == "断粮":
		names.append("兵粮寸断")
	elif skill == "酒池":
		names.append("酒")
	elif skill == "活墨":
		for title in BASIC:
			if title not in b.turn[i].get("basics", []):
				names.append(title)
	return names.filter(func(title): return not _virtual_seats(b, i, title, skill, cost).is_empty())


static func _usable_materials(b, i: int, skill: String) -> Array:
	return _materials(b, i, skill).filter(func(c): return not _conversions(b, i, skill, c).is_empty())


static func options(b, i: int) -> Array:
	if i != b.active or not _alive(b, i) or b.phase != "出牌" or b.skipped:return []
	var available := _personal(b, i)
	# A shared attack on Liu Feng is separate from the active hero's own skill.
	if not Expanded.rebel_targets(b,i).is_empty():available.append("陷嗣")
	return available


static func _personal(b, i: int) -> Array:
	var role: String = b._name(i)
	if role not in SKILL or not b.has_skill(i, role):return []
	var skill: String = SKILL[role]
	if not repeatable(b, i, skill) and b.turn[i].get(skill, false):return []
	if skill in CONVERSIONS:
		return [] if _usable_materials(b, i, skill).is_empty() else [skill]
	if skill in Expanded.OWN:
		return [skill] if Expanded.available(b, i, skill) else []
	match skill:
		"强袭":
			if b.turn[i].get("assaulted", []).size() >= 2:return []
		"结姻":
			if b.hands[i].size() < 2:return []
		"仁德", "反间", "驱虎", "青囊":
			if b.hands[i].is_empty():return []
		"乱击":
			if _volley_costs(b, i).is_empty() or b.virtual_targets(i, "万箭齐发").is_empty():return []
		"国色":
			if _materials(b, i, skill).is_empty():return []
			if _seats(b, i, "解障").is_empty() and b.virtual_targets(i, "乐不思蜀").is_empty():return []
		"荐言":
			if not b.state[i].get("awake", false):return []
		"苦肉":
			if role == "界黄盖" and _owned(b, i).is_empty():return []
		"离间", "制衡":
			if _owned(b, i).is_empty():return []
		"奇策":
			if b.hands[i].is_empty() or _conversions(b, i, skill).is_empty():return []
		"明策":
			if _materials(b, i, skill).is_empty():return []
	if skill in ["伪溃","强袭","挑衅","结姻","督粮","仁德","反间","荐言","离间","明策","驱虎","青囊"] and _seats(b, i, skill).is_empty():
		return []
	return [skill]


static func _can_help(b, i: int, seats: Array) -> bool:
	return seats.any(func(j): return _ally(b, i, j))


static func _can_harm(b, i: int, seats: Array) -> bool:
	return seats.any(func(j): return not _ally(b, i, j))


# Avoid recommending friendly fire or a lethal cost. Never inspect the
# opposing private hand or unrevealed deck when picking an action.
static func recommend(b, i: int) -> String:
	var available := options(b, i)
	for skill in available:
		if _recommend(b, i, skill) != "":return skill
	return ""


static func _recommend(b, i: int, skill: String) -> String:
	if skill in Expanded.OWN or skill == "陷嗣":
		return skill if Expanded.recommend(b, i, skill) else ""
	if skill in CONVERSIONS:
		for card in _usable_materials(b, i, skill):
			if _ai_conversion(b, i, skill, card) != "":return skill
		return ""
	var seats := _seats(b, i, skill)
	match skill:
		"强袭":
			if b.hp[i] <= 1 and _weapons(b, i).is_empty():return ""
			if not _can_harm(b, i, seats):return ""
		"伪溃", "挑衅":
			if b.hp[i] <= 2 or not _can_harm(b, i, seats):return ""
		"反间", "督粮", "离间":
			if not _can_harm(b, i, seats):return ""
		"结姻", "明策", "青囊":
			if not _can_help(b, i, seats):return ""
		"驱虎":
			if _tiger_choice(b, i, seats) < 0:return ""
		"制衡":
			if not _exchange_plan(b, i, _owned(b, i)):return ""
		"乱击":
			if b.Advisor._mass(b, "万箭齐发") <= 0:return ""
		"国色":
			if not _can_harm(b, i, b.virtual_targets(i, "乐不思蜀")) and not _can_help(b, i, _seats(b, i, "解障")):return ""
		"苦肉":
			if b.hp[i] < 2:return ""
			if b._name(i) == "黄盖" and (b.hp[i] <= 2 or b.hands[i].size() > b.hp[i]+1):return ""
		"奇策":
			if b.hands[i].size() > 1:return ""
		"仁德":
			if b.turn[i].get("gift_count", 0) >= 2 or not _can_help(b, i, seats):return ""
	return skill


static func execute(b, i: int, skill: String) -> void:
	if skill not in options(b, i):return
	if skill in Expanded.OWN or skill == "陷嗣":
		await Expanded.execute(b, i, skill)
		return
	if skill in CONVERSIONS or skill == "奇策":
		await _convert(b, i, skill)
		return
	match skill:
		"驱虎":await _tiger(b, i)
		"制衡":await _exchange(b, i)
		"乱击":await _volley(b, i)
		"青囊":await _treat(b, i)
		"伪溃":await _inspect(b, i)
		"强袭":await _assault(b, i)
		"挑衅":await _provoke(b, i)
		"结姻":await _joint_heal(b, i)
		"督粮":await _grain(b, i)
		"仁德":await _gift(b, i)
		"反间":
			if b._name(i) == "周瑜":await _guess_suit(b, i)
			else:await _defect(b, i)
		"国色":await _fog(b, i)
		"荐言":await _nominate(b, i)
		"苦肉":await _burn(b, i)
		"离间":await _feud(b, i)
		"明策":await _plan(b, i)


static func _inspect(b, i: int) -> void:
	var to := await _select_seat(b, i, "伪溃 · 失去1点体力，查看一名其他角色的手牌", _seats(b, i, "伪溃"))
	if to < 0:return
	_commit(b, i, "伪溃", [to], "失去 1 点体力，查看其手牌")
	await b.lose_hp(i)
	if not _alive(b, i) or not _alive(b, to) or b.hands[to].is_empty():return
	var shown: Array = b.hands[to].duplicate()
	if shown.any(func(c): return c.name == "闪"):
		await _show(b, i, "伪溃 · %s有【闪】，确认后对其使用额外的【杀】" % b._name(to), shown)
		if not _alive(b, i):return
		b.turn[i].near = to
		b._log("伪溃 · 本回合%s计算与%s的距离为1" % [b._name(i), b._name(to)])
		var allowed:=_challenge(b, i, to)
		b.skill_update(i,"伪溃",[to],"距离视为 1，追加【杀】" if allowed else "本回合距离视为 1")
		if allowed:
			await b.virtual_play(i, "杀", [], to, true)
	else:
		var values: Array = shown.map(func(c): return b._value(c))
		var labels: Array = shown.map(func(c): return "弃 " + c.name + " " + Cards.mark(c))
		if shown.size() == 1:labels.append("确认弃置")
		var k: int = await b._ask(i, "inspect", "伪溃 · %s没有【闪】，选择要弃置的手牌" % b._name(to), labels, shown, values.find(values.max()))
		if not _alive(b, i):return
		var card: Dictionary = shown[mini(k, shown.size()-1)]
		b._pay(to, card)
		b.skill_update(i,"伪溃",[to],"弃置其 1 张手牌")
		b._log("伪溃 · 弃置%s的%s" % [b._name(to), card.name])
		await b.flush_losses()


static func _assault(b, i: int) -> void:
	var to := await _select_seat(b, i, "强袭 · 选择本阶段未强袭过的其他角色", _seats(b, i, "强袭"))
	if to < 0:return
	var weapons := _weapons(b, i)
	var labels := ["失去1点体力"]
	var costs := [100]
	for card in weapons:
		var equipped: bool = card in b.equipment[i]
		labels.append(("弃装备 " if equipped else "弃手牌 ") + card.name + " " + Cards.mark(card))
		costs.append(b._value(card) + (4 if equipped else 0))
	labels.append("取消发动")
	var k: int = await b._ask(i, "skill", "强袭 · 选择代价，对%s造成1点伤害" % b._name(to), labels, [{}]+weapons+[{}], costs.find(costs.min()))
	if not _alive(b, i) or k == labels.size()-1:return
	var cost:="失去 1 点体力" if k==0 else "弃 1 张武器"
	_commit(b, i, "强袭", [to], cost+"，发动强袭")
	b.turn[i].assaulted = b.turn[i].get("assaulted", []) + [to]
	if k == 0:
		await b.lose_hp(i)
	else:
		b._pay(i, weapons[k-1])
		b._log("强袭 · 弃置" + weapons[k-1].name)
		await b.flush_losses()
	if _alive(b, i) and _alive(b, to):
		var hit:bool=await b._damage(i, to, 1, "普通")
		b.skill_update(i,"强袭",[to],cost+"，"+("造成 1 点伤害" if hit else "伤害被防止"))


static func _provoke(b, i: int) -> void:
	var to := await _select_seat(b, i, "挑衅 · 令能攻击你的角色对你使用【杀】，否则弃置其一张牌", _seats(b, i, "挑衅"))
	if to < 0:return
	_commit(b, i, "挑衅", [to], "要求出【杀】，否则弃牌")
	if _challenge(b, to, i) and await b._forced_attack(to, i, "挑衅"):
		if b.winner==-1:b.skill_update(i,"挑衅",[to],"应战，对姜维使用【杀】")
		return
	if _alive(b, i) and _alive(b, to):
		var card:Dictionary=await b.Tactics.take_one(b, i, to, false)
		if b.winner==-1:b.skill_update(i,"挑衅",[to],"未出【杀】，无牌可弃" if card.is_empty() else "未出【杀】，弃置 1 张牌")
		await b.flush_losses()


static func _joint_heal(b, i: int) -> void:
	var to := await _select_seat(b, i, "结姻 · 选择受伤的男性角色，弃两张手牌，双方各回复1点体力", _seats(b, i, "结姻"), true)
	if to < 0:return
	var pair: Array = await b._choose_pair(i, false, "结姻")
	if pair.size() != 2 or not _alive(b, i):return
	var healed:=[i,to] if b.hp[i]<b.max_hp[i] else [to]
	_commit(b, i, "结姻", healed, "弃两张手牌，双方各回复 1 点" if healed.size()>1 else "弃两张手牌，令其回复 1 点")
	for c in pair:b._pay(i, c)
	b._heal(i, 1)
	b._heal(to, 1)
	await b.flush_losses()


static func _grain(b, i: int) -> void:
	var to := await _select_seat(b, i, "督粮 · 随机获得一名其他角色的一张手牌", _seats(b, i, "督粮"))
	if to < 0:return
	_commit(b, i, "督粮", [to], "取其 1 张手牌")
	var idx: int = b._rng.randi_range(0, b.hands[to].size()-1)
	b.gain(i, b._remove_zone(to, "手牌", idx))
	b._log("督粮 · %s获得%s的一张手牌" % [b._name(i), b._name(to)])
	await b.flush_losses()
	var mode := await _menu(b, i, "督粮 · 选择如何补偿%s" % b._name(to), ["看牌堆顶两张，获基本牌", "下个摸牌阶段多摸1张"], 0 if _ally(b, i, to) else 1)
	if mode < 0:return
	if mode == 1:
		b.state[to].grain = b.state[to].get("grain", 0) + 1
		b.skill_update(i,"督粮",[to],"取 1 张牌，令其下次多摸 1 张")
		b._log("督粮 · %s下个摸牌阶段多摸1张" % b._name(to))
		return
	var shown := []
	for j in 2:
		var card: Dictionary = b._top()
		if card.is_empty():break
		shown.append(card)
	await _show(b, to, "督粮 · 查看牌堆顶，获得其中的基本牌", shown)
	# Return unclaimed cards in original order, without disclosing them.
	var left := []
	for c in shown:
		if _alive(b, to) and c.kind == "基本":b.gain(to, c)
		else:left.append(c)
	left.reverse()
	b.deck.append_array(left)
	if _alive(b, to):
		b.skill_update(i,"督粮",[to],"取 1 张牌，令其获 %d 张基本牌"%(shown.size()-left.size()))
		b._log("督粮 · %s获得%d张基本牌" % [b._name(to), shown.size()-left.size()])


static func _gift(b, i: int) -> void:
	var prompt := "仁德 · 选择一名其他角色"
	var to := await _select_seat(b, i, prompt, _seats(b, i, "仁德"), true)
	if to < 0:return
	var n: int = b.turn[i].get("gift_count", 0)
	var chosen := []
	var pool: Array = b.hands[i].duplicate()
	while not pool.is_empty():
		var labels := pool.map(func(c):return b._option_label(i,c))
		var values := pool.map(func(c):return b._value(c))
		var best := values.find(values.min()) if n + chosen.size() < 2 else pool.size()
		labels.append("取消发动")
		if not chosen.is_empty():
			labels.append("赠出%d张" % chosen.size())
			if best == pool.size():best += 1
		prompt = "仁德 · 给%s，已选%d张，本阶段已给%d张" % [b._name(to), chosen.size(), n]
		var pick: int = await b._ask(i, "gift", prompt, labels, pool, best, {"cancel_index":pool.size()})
		if not _alive(b, i) or pick == pool.size():return
		if pick > pool.size():break
		chosen.append(pool.pop_at(pick))
	if not _alive(b, i) or chosen.is_empty():return
	_commit(b, i, "仁德", [to], "赠予 %d 张手牌"%chosen.size())
	b.turn[i].gift_count = n + chosen.size()
	for card in chosen:b.gain(to, _take(b, i, card))
	b._log("仁德 · %s获得%d张手牌" % [b._name(to), chosen.size()])
	await b.flush_losses()
	if n < 2 and b.turn[i].gift_count >= 2 and _alive(b, i):
		if b.hp[i]<b.max_hp[i]:
			b.skill_update(i,"仁德",[to],"赠予 %d 张，刘备回复 1 点"%chosen.size())
		b._heal(i, 1, i)


static func _tiger_targets(b, other: int) -> Array:
	# No card is used on the victim. Only the other duelist's actual
	# attack range matters, not restrictions on targeting someone with 杀.
	return b._order(other).filter(func(j): return j != other and b.distance(other, j) <= b.reach(other))


static func _tiger_choice(b, i: int, seats: Array) -> int:
	var best := -1
	var high := -1
	var ranks: Array = b.hands[i].map(func(c): return Cards.RANKS.find(c.rank))
	for j in seats:
		if not _can_harm(b, i, _tiger_targets(b, j)):continue
		var friend := _ally(b, i, j)
		if not friend and ranks.max() < 7 and b.hp[i] <= 2:continue
		var score: int = (12 if friend else 8) - b.hands[j].size()
		if score > high:
			high = score
			best = j
	return best


static func _pindian(b, seat: int, other: int, first: bool, skill := "驱虎") -> Dictionary:
	var cards: Array = b.hands[seat].duplicate()
	var labels := []
	var scores := []
	for c in cards:
		labels.append(c.name + " " + Cards.mark(c))
		var rank := Cards.RANKS.find(c.rank)
		if skill == "驱虎" and not first and _ally(b, seat, other):rank = -rank
		scores.append(20*rank - b._value(c))
	if first and skill == "驱虎":labels.append("取消发动")
	var prompt := "%s · 与%s拼点，双方选定后同时亮牌（A 最小，K 最大）" % [skill,b._name(other)]
	var k: int = await b._ask(seat, "pindian", prompt, labels, cards, scores.find(scores.max()))
	if not _alive(b, seat) or k >= cards.size():return {}
	return cards[k]


static func _tiger(b, i: int) -> void:
	var rivals := _seats(b, i, "驱虎")
	var other: int = await b.choose(i, "驱虎 · 选择一名体力比你多且有手牌的角色拼点", rivals, _tiger_choice(b, i, rivals), true)
	if other < 0:return
	var own := await _pindian(b, i, other, true)
	if own.is_empty():return
	_commit(b, i, "驱虎", [other], "发起拼点")
	# The first selection stays private until the second controller commits.
	var rival := await _pindian(b, other, i, false)
	if rival.is_empty():return
	# Revealed contest cards enter the discard pile, but are not discarded
	# as a cost or effect and cannot pay for 慎断.
	b.bin_card(b.take_hand(i, own))
	b.bin_card(b.take_hand(other, rival))
	var diff := Cards.RANKS.find(own.rank) - Cards.RANKS.find(rival.rank)
	var op := "＞" if diff > 0 else ("＝" if diff == 0 else "＜")
	var detail := "%s %s%s %s %s %s%s" % [b._name(i), Cards.mark(own), own.name, op, b._name(other), Cards.mark(rival), rival.name]
	b._log("驱虎 · "+detail)
	b.skill_revealed.emit(i, "驱虎", detail)
	await b.flush_losses()
	if not _alive(b, i) or not _alive(b, other):return
	var to := i
	if diff > 0:
		var targets := _tiger_targets(b, other)
		if targets.is_empty():
			b.skill_update(i,"驱虎",[other],"拼点获胜，无可选伤害目标")
			b._log("驱虎 · %s的攻击范围内没有其他角色" % b._name(other))
			return
		to = await _select_seat(b, i, "驱虎 · 你拼点获胜，指定%s攻击范围内一名角色受到1点伤害" % b._name(other), targets, false, false)
	if to >= 0:
		var prefix:="拼点获胜" if diff>0 else "拼点未赢"
		var hit:bool=await b._damage(other, to, 1, "普通")
		if b.winner==-1:
			b.skill_update(i,"驱虎",[to],prefix+"，"+(b._name(other)+"造成 1 点伤害" if hit else "伤害被防止"))


static func _exchange_plan(b, i: int, cards: Array) -> bool:
	return cards.any(func(c): return b._value(c) <= 5 or (c.name == "白银狮子" and c in b.equipment[i] and b.hp[i] < b.max_hp[i]))


static func _exchange(b, i: int) -> void:
	var pool := _owned(b, i)
	var chosen := []
	while not pool.is_empty():
		var labels := []
		var scores := []
		for c in pool:
			var equipped: bool = c in b.equipment[i]
			labels.append(("装备 " if equipped else "") + c.name + " " + Cards.mark(c))
			var score: int = b._value(c)
			if equipped and c.name == "白银狮子" and b.hp[i] < b.max_hp[i]:score = 0
			scores.append(score)
		if not chosen.is_empty():labels.append("弃置%d张" % chosen.size())
		labels.append("取消发动")
		var prompt := "制衡 · 选择任意手牌或装备，已选%d张，弃置后摸等量牌" % chosen.size()
		var context := {"selected_ids":chosen.map(func(c):return c.id)}
		var want: int = scores.find(scores.min()) if scores.min() <= 5 else pool.size()
		var pick: int = await b._ask(i, "pay", prompt, labels, pool, want, context)
		if not _alive(b, i) or pick == labels.size()-1:return
		if pick == pool.size():break
		chosen.append(pool.pop_at(pick))
	if chosen.is_empty():return
	_commit(b, i, "制衡", [i], "弃置 %d 张牌，摸等量牌"%chosen.size())
	for card in chosen:b._pay(i, card)
	await b.flush_losses()
	if _alive(b, i):
		var received:int=b._draw(i, chosen.size())
		if received!=chosen.size():b.skill_update(i,"制衡",[i],"弃 %d 张，摸 %d 张"%[chosen.size(),received])
		b._log("制衡 · 弃置%d张牌，摸%d张牌" % [chosen.size(), received])


static func _guess_suit(b, i: int) -> void:
	var to := await _select_seat(b, i, "反间 · 选择一名其他角色猜花色，随机获得你的一张手牌", _seats(b, i, "反间"))
	if to < 0:return
	_commit(b, i, "反间", [to], "令其猜花色并获得 1 张手牌")
	var suits: Array = Cards.SUITS.keys()
	# Guess without inspecting Zhou Yu's hand or the future random card.
	var guess := await _menu(b, to, "反间 · 先猜花色，再获得周瑜的一张手牌并展示", suits, b._rng.randi_range(0, suits.size()-1))
	if guess < 0:return
	var idx: int = b._rng.randi_range(0, b.hands[i].size()-1)
	var card: Dictionary = b._remove_zone(i, "手牌", idx)
	b.gain(to, card)
	var correct: bool = b.suit(to, card) == suits[guess]
	var detail := "%s猜%s，展示%s%s，%s" % [b._name(to), suits[guess], Cards.mark(card), card.name, "猜中" if correct else "猜错"]
	b._log("反间 · "+detail)
	b.skill_revealed.emit(i, "反间", detail)
	if b.suit(to,card)!=card.suit:b.skill_cue(to,"红颜",[to],"展示黑桃，按红桃结算反间")
	await b.flush_losses()
	if correct:b.skill_update(i,"反间",[to],"猜中花色，得牌且免伤")
	elif _alive(b, to):
		var hit:bool=await b._damage(i, to, 1, "普通")
		if b.winner==-1:b.skill_update(i,"反间",[to],"猜错花色，受到 1 点伤害" if hit else "猜错花色，伤害被防止")


static func _volley_costs(b, i: int) -> Array:
	var suits := {}
	for card in b.hands[i]:suits[card.suit] = suits.get(card.suit, 0) + 1
	return b.hands[i].filter(func(c):return suits[c.suit] >= 2)


static func _volley(b, i: int) -> void:
	var pool := _volley_costs(b, i)
	var first: Dictionary = await b._select(i, "pay", "乱击 · 选择第一张手牌，两张同花色手牌当万箭齐发", pool, "取消发动")
	if first.is_empty():return
	var matching := pool.filter(func(c):return c.id != first.id and c.suit == first.suit)
	var second: Dictionary = await b._select(i, "pay", "乱击 · 再选择一张%s手牌" % first.suit, matching, "取消发动")
	if second.is_empty():return
	var direct: Dictionary = await b.Tactics.prepare_conversion(b,i,"万箭齐发",i,"乱击")
	if direct.get("cancelled",false) or not _alive(b,i):return
	_commit(b, i, "乱击", b.Tactics.conversion_targets(b,i,i,"万箭齐发",direct), "两张同花色手牌当【万箭齐发】")
	await b.virtual_play(i, "万箭齐发", [_take(b, i, first), _take(b, i, second)], i, false, false, true, direct)


static func _treat(b, i: int) -> void:
	var to := await _select_seat(b, i, "青囊 · 选择一名已受伤的角色，可以选择自己", _seats(b, i, "青囊"), true)
	if to < 0:return
	var cost: Dictionary = await b._select(i, "pay", "青囊 · 弃置一张手牌，令%s回复1点体力" % b._name(to), b.hands[i], "取消发动", true, {"selected_seats":[to]})
	if cost.is_empty():return
	_commit(b, i, "青囊", [to], "弃 1 张手牌，回复 1 点体力")
	b._pay(i, cost)
	await b.flush_losses()
	if _alive(b, to):b._heal(to, 1, i)


static func _defect(b, i: int) -> void:
	var card: Dictionary = await b._select(i, "gift", "反间 · 选择一张手牌公开并交给其他角色", b.hands[i], "取消发动")
	if card.is_empty():return
	var to := await _select_seat(b, i, "反间 · 将%s交给谁？" % card.name, _seats(b, i, "反间"))
	if to < 0:return
	_commit(b, i, "反间", [to], "公开赠牌，令其弃牌或失去体力")
	var suit: String = b.suit(i, card)
	b._log("反间 · %s展示%s%s并交给%s" % [b._name(i), Cards.mark(card), card.name, b._name(to)])
	b.gain(to, _take(b, i, card))
	await b.flush_losses()
	if not _alive(b, to):return
	var matching: Array = b.hands[to].filter(func(c): return b.suit(to, c) == suit)
	var prompt := "反间 · 获得%s%s，选择如何应对" % [Cards.mark(card), card.name]
	var mode := await _menu(b, to, prompt, ["公开手牌，弃%d张%s牌" % [matching.size(), suit], "失去1点体力"], 1 if matching.size() > 2 and b.hp[to] > 2 else 0)
	if mode < 0:return
	if mode == 1:
		b.skill_update(i,"反间",[to],"获得 1 张牌，失去 1 点体力")
		await b.lose_hp(to)
		return
	var exposed: Array = b.hands[to].duplicate()
	for start in range(0, exposed.size(), 4):
		var part: Array = exposed.slice(start, start+4)
		b._log("反间 · %s展示%s" % [b._name(to), "、".join(part.map(func(c): return c.name+Cards.mark(c)))])
	await _show(b, i, "反间 · %s公开手牌，将弃掉全部%s手牌" % [b._name(to), suit], exposed)
	if b.winner != -1:return
	# The same-suit discard is a single event for 连营, including when the
	# newly received card and the entire previous hand are all discarded.
	if matching.size() == exposed.size() and b.has_skill(to, "界陆逊"):
		b.bin_cards(matching)
		b.hands[to].clear()
		b._losses.append([to, "手牌", matching.size()])
	else:
		for c in matching:b._pay(to, c)
	if exposed.any(func(c):return b.suit(to,c)!=c.suit):
		b.skill_cue(to,"红颜",[to],"公开手牌中的黑桃视为红桃")
	b.skill_update(i,"反间",[to],"公开手牌，弃 %d 张%s牌"%[matching.size(),suit])
	b._log("反间 · %s弃置%d张%s牌" % [b._name(to), matching.size(), suit])
	await b.flush_losses()


static func _fog(b, i: int) -> void:
	var place: Array = b.virtual_targets(i, "乐不思蜀")
	var clear := _seats(b, i, "解障")
	var labels := []
	if not place.is_empty():labels.append("方块牌当乐不思蜀")
	if not clear.is_empty():labels.append("弃方块牌解除乐不思蜀")
	if labels.is_empty():return
	var k := 0
	if labels.size() > 1:
		k = await _menu(b, i, "国色 · 选择模式，结算后摸1张牌", labels, labels.size()-1 if _can_help(b, i, clear) else 0, true)
		if k < 0:return
	var remove: bool = labels[k] == "弃方块牌解除乐不思蜀"
	var card: Dictionary = await b._select(i, "pay", "国色 · %s，选择方块牌，结算后摸1张" % labels[k], _materials(b, i, "国色"), "取消发动")
	if card.is_empty():return
	var to := await _select_seat(b, i, "国色 · " + labels[k], clear if remove else place, remove)
	if to < 0:return
	_commit(b, i, "国色", [to], ("解除" if remove else "转化为")+"【乐不思蜀】，再摸 1 张")
	if remove:
		b._pay(i, card)
		var j: int = b.judgments[to].find_custom(func(c): return c.name == "乐不思蜀")
		b.bin_card(b._remove_zone(to, "判定", j))
		b._log("国色 · 移除%s的乐不思蜀" % b._name(to))
	else:
		await b.virtual_play(i, "乐不思蜀", [_take(b, i, card)], to)
	await b.flush_losses()
	if _alive(b, i):b._log("国色 · %s摸%d张牌" % [b._name(i), b._draw(i, 1)])


static func _matches(b, card: Dictionary, criterion: String) -> bool:
	match criterion:
		"红色":return Cards.red(card)
		"黑色":return not Cards.red(card)
		"装备牌":return card.kind in b.GEAR
	return criterion == card.kind + "牌"


static func _nominate(b, i: int) -> void:
	var labels := ["基本牌", "普通锦囊牌", "延时锦囊牌", "装备牌", "红色", "黑色"]
	var k := await _menu(b, i, "荐言 · 从牌堆亮出首张符合所选条件的牌", labels, 0, true)
	if k < 0:return
	_commit(b, i, "荐言", [i], "从牌堆检索符合条件的牌")
	if b.deck.is_empty() and not b.discard.is_empty():
		var first: Dictionary = b._top()
		b.deck.append(first)
	for j in range(b.deck.size()-1, -1, -1):
		var card: Dictionary = b.deck[j]
		if not _matches(b, card, labels[k]):continue
		var shown: String = "荐言 · 亮出%s%s" % [Cards.mark(card), card.name]
		b._log(shown)
		var to := await _select_seat(b, i, shown + "，选择获得它的男性角色", _seats(b, i, "荐言"), true, false)
		if to >= 0:
			b.gain(to, b.deck.pop_at(j))
			b.skill_update(i,"荐言",[to],"获得亮出的【%s】"%card.name)
			b._log("荐言 · %s获得%s" % [b._name(to), card.name])
		return
	b.skill_update(i,"荐言",[i],"牌堆中没有"+labels[k])
	b._log("荐言 · 当前牌堆中没有" + labels[k])


static func confirm_action(b, i: int, prompt: String, action: String) -> bool:
	var choice: int = await b._ask(i,"skill",prompt,[action,"取消发动"],[],0)
	return _alive(b,i) and choice == 0


static func _burn(b, i: int) -> void:
	if b._name(i) == "黄盖":
		if not await confirm_action(b,i,"苦肉 · 失去1点体力，触发诈降摸两张牌","失去1点体力"):return
		_commit(b, i, "苦肉", [i], "失去 1 点体力")
		await b.lose_hp(i)
		return
	var card: Dictionary = await b._select(i, "pay", "苦肉 · 弃一张牌，失去1点体力", _owned(b, i), "取消发动")
	if card.is_empty():return
	_commit(b, i, "苦肉", [i], "弃 1 张牌，失去 1 点体力")
	b._pay(i, card)
	await b.flush_losses()
	if _alive(b, i):await b.lose_hp(i)


static func _feud(b, i: int) -> void:
	var card: Dictionary = await b._select(i, "pay", "离间 · 弃一张牌，令两名男性角色决斗", _owned(b, i), "取消发动")
	if card.is_empty():return
	var first := await _select_seat(b, i, "离间 · 选择第一名男性，作为决斗目标", _seats(b, i, "离间"), false, true, [], "取消离间")
	if first < 0:return
	var last := await _select_seat(b, i, "离间 · 选择第二名男性，对%s使用不可响应的决斗" % b._name(first), _duelists(b, i, first), false, true, [first], "取消离间")
	if last < 0:return
	_commit(b, i, "离间", [last,first], "%s向%s发起不可响应的决斗"%[b._name(last),b._name(first)])
	b._pay(i, card)
	await b.flush_losses()
	if _alive(b, last) and _alive(b, first):
		await b.virtual_play(last, "决斗", [], first, true, true)


static func _plan(b, i: int) -> void:
	var card: Dictionary = await b._select(i, "gift", "明策 · 选择一张装备或【杀】交给其他角色", _materials(b, i, "明策"), "取消发动")
	if card.is_empty():return
	var to := await _select_seat(b, i, "明策 · 选择受赠者", _seats(b, i, "明策"), true)
	if to < 0:return
	_commit(b, i, "明策", [to], "赠予 1 张牌，可出【杀】或摸牌")
	b.gain(to, _take(b, i, card))
	b._log("明策 · %s获得一张牌" % b._name(to))
	await b.flush_losses()
	if not _alive(b, to):return
	var seats: Array = b._order(i).filter(func(j): return _challenge(b, to, j) and b.distance(to, j) <= b.reach(to))
	var victim := await _select_seat(b, i, "明策 · 指定%s攻击范围内的一名角色" % b._name(to), seats, false, false,[to])
	if not _alive(b, to):return
	if victim >= 0:
		var labels := ["对%s使用杀" % b._name(victim), "摸1张牌"]
		var mode := await _menu(b, to, "明策 · 选择是否执行攻击", labels, 1 if _ally(b, to, victim) else 0)
		if mode < 0:return
		if mode == 0:
			b.skill_update(i,"明策",[to,victim],"%s对%s使用【杀】"%[b._name(to),b._name(victim)])
			await b.virtual_play(to, "杀", [], victim, true)
			return
	var n:int=b._draw(to, 1)
	b.skill_update(i,"明策",[to],"获赠 1 张牌，再摸 %d 张"%n)
	b._log("明策 · %s摸%d张牌" % [b._name(to), n])


static func _ai_conversion(b, i: int, skill: String, cost: Dictionary) -> String:
	var names := _conversions(b, i, skill, cost)
	if skill == "火计":
		if b.hands[i].size() < 2 or cost.name in ["桃","无懈可击"]:return ""
		return "火攻" if _can_harm(b,i,_virtual_seats(b,i,"火攻",skill,cost)) else ""
	if skill == "断粮":
		return "兵粮寸断" if _can_harm(b,i,_virtual_seats(b,i,"兵粮寸断",skill,cost)) else ""
	if skill == "酒池":
		if b.boosted or b.attacks_left() < 1 or cost.name == "酒":return ""
		if not b.hands[i].any(func(c):return c != cost and c.name in b.ATTACKS):return ""
		return "酒" if _can_harm(b,i,_virtual_seats(b,i,"杀",skill,cost)) else ""
	if "无中生有" in names:return "无中生有"
	if "桃" in names:return "桃"
	for title in ["过河拆桥", "火杀", "雷杀", "杀"]:
		if title not in names:continue
		var seats := _virtual_seats(b, i, title, skill, cost)
		if title == "过河拆桥" and seats.any(func(j): return _ally(b, i, j) and not b.judgments[j].is_empty()):return title
		for j in seats:
			if _ally(b, i, j):continue
			if title == "过河拆桥":return title
			if title in ["火杀", "雷杀"] and b.chained[j] and _can_help(b, i, b.chain_recipients(j)):continue
			if title == "杀" and b._armor(j) == "藤甲":continue
			if b._armor(j) == "仁王盾" and not cost.is_empty() and skill=="龙胆" and not Cards.red(cost):continue
			return title
	if "酒" in names and b.attacks_left() > 0 and b.hands[i].any(func(c): return c.name in b.ATTACKS):
		return "酒"
	return ""


static func _conversion_cost(b, i: int, skill: String) -> Dictionary:
	var materials := _usable_materials(b, i, skill)
	if materials.is_empty():return {}
	var labels := []
	var scores := []
	for card in materials:
		var zone := "装备 " if card in b.equipment[i] else ""
		var label: String = zone + card.name + " " + Cards.mark(card)
		if skill == "龙胆":label += " → " + REVERSE[card.name]
		if skill == "武圣":label += " → 杀"
		if skill == "火计":label += " → 火攻"
		if skill == "断粮":label += " → 兵粮寸断"
		if skill == "酒池":label += " → 酒"
		labels.append(label)
		var plan := _ai_conversion(b, i, skill, card)
		var score: int = b._value(card) + (5 if not zone.is_empty() else 0)
		if plan == "桃":score -= 10
		if plan.is_empty():score += 50
		scores.append(score)
	labels.append("取消发动")
	var action: String = {"活墨":"选择置于牌堆顶的黑色非基本牌", "龙胆":"选择要转换的手牌", "奇袭":"选择黑色牌当过河拆桥", "武圣":"选择一张红色牌当杀",
		"火计":"选择一张红色手牌当火攻", "断粮":"选择黑色基本牌或装备牌当兵粮寸断", "酒池":"选择一张黑桃手牌当酒"}[skill]
	var pick: int = await b._ask(i, "pay", skill + " · " + action, labels, materials + [{}], scores.find(scores.min()))
	if pick == materials.size() or not _alive(b, i):return {}
	return materials[pick]


static func _convert(b, i: int, skill: String) -> void:
	var cost := {}
	if skill != "奇策":
		cost = await _conversion_cost(b, i, skill)
		if cost.is_empty():return
	var names := _conversions(b, i, skill, cost)
	if names.is_empty() or not _alive(b, i):return
	var title: String = names[0]
	if skill in ["奇策", "活墨"]:
		var prompt: String = {
			"奇策":"奇策 · 将全部%d张手牌当普通锦囊使用" % b.hands[i].size(),
			"活墨":"活墨 · 视为使用一种本回合未使用的基本牌",
		}[skill]
		var ai := names.find(_ai_conversion(b, i, skill, cost))
		var labels := names.duplicate()
		labels.append("取消发动")
		var idx := await _menu(b, i, prompt, labels, ai if ai >= 0 else names.size())
		if idx < 0 or idx == names.size():return
		title = names[idx]
	var seats := _virtual_seats(b, i, title, skill, cost)
	if seats.is_empty():return
	var to: int = seats[0]
	if seats.size() > 1 or to != i:
		var ai := _prefer(b, i, seats)
		if title == "过河拆桥":
			for j in seats:
				if _ally(b, i, j) and not b.judgments[j].is_empty():
					ai = j
					break
		to = await b.choose(i, "%s · 选择%s的目标" % [skill, title], seats, ai, true)
	if to < 0 or not _alive(b, i):return
	var direct: Dictionary = await b.Tactics.prepare_conversion(b,i,title,to,skill)
	if direct.get("cancelled",false) or not _alive(b,i):return
	var recipients:Array=b.Tactics.conversion_targets(b,i,to,title,direct)
	var effect:String={
		"奇策":"全部手牌当", "活墨":"置顶黑色牌，视为使用", "龙胆":"转化为", "奇袭":"黑色牌当",
		"武圣":"红色牌当", "火计":"红色手牌当", "断粮":"黑色非锦囊牌当", "酒池":"黑桃手牌当"
	}[skill]+"【%s】"%title
	if skill=="断粮" and b.distance(i,to)>1:effect="远距转化【兵粮寸断】"
	_commit(b, i, skill, recipients, effect)
	var spent := []
	var from_hand: bool = cost.is_empty() or cost in b.hands[i]
	match skill:
		"奇策":
			for c in b.hands[i].duplicate():
				spent.append(_take(b, i, c))
		"活墨":b.deck.append(_take(b, i, cost))
		"龙胆", "奇袭", "武圣", "火计", "断粮", "酒池":spent.append(_take(b, i, cost))
	await b.virtual_play(i, title, spent, to, false, false, from_hand, direct)
	await b.flush_losses()
