extends RefCounted
## Stage hooks use the usual private choice/AI channel. Hidden cards only go
## through prompts for their owner or the character inspecting the draw pile.
const Cards = preload("res://cards.gd")


static func _alive(b, i: int) -> bool:
	return b.winner == -1 and i >= 0 and b.hp[i] > 0


static func _draw(b, i: int, n: int, skill := "") -> int:
	if n <= 0 or not _alive(b, i):
		return 0
	var prefix := skill + " · " if skill != "" else ""
	var drawn:int = b._draw(i, n)
	b._log("%s%s摸%d张" % [prefix, b._name(i), drawn])
	return drawn


# Show only public quantities, including a short draw from an exhausted pile.
static func _count(b, wanted: int) -> int:
	return mini(wanted, b.deck.size() + b.discard.size())


static func _other(b, i: int) -> Array:
	return b._order(i).filter(func(j): return j != i)


static func _friend(b, i: int, seats: Array) -> int:
	var best := -1
	for j in seats:
		if b._team(i) != b._team(j):
			continue
		if best < 0 or b.hands[j].size() < b.hands[best].size():
			best = j
	return best


static func _enemy(b, i: int, seats: Array) -> int:
	var best := -1
	for j in seats:
		if b._team(i) == b._team(j):
			continue
		if best < 0 or j in b.COMMANDERS:
			best = j
	return best


static func _awaken(b, i: int, title: String, gained: String, detail := "") -> void:
	b.state[i].awake = true
	var effect := "体力上限 −1，获得" + gained
	if detail != "":effect = detail + "，" + effect
	b.skill_cue(i, title, [i], effect)
	b.max_hp[i] = maxi(1, b.max_hp[i] - 1)
	b.hp[i] = mini(b.hp[i], b.max_hp[i])
	b._log("%s · %s觉醒，体力上限减1，获得%s" % [title, b._name(i), gained])


static func prepare(b, i: int) -> void:
	if not _alive(b, i):
		return
	b.state[i].fury = false
	var wounded: bool = b.hp[i] < b.max_hp[i]
	if b.has_skill(i, "吕布") and not b.state[i].awake and wounded:
		for j in 6:
			if b._team(j) == b._team(i) and b.hp[j] == 0:
				_awaken(b, i, "战神", "神戟、马术", "弃尽装备" if not b.equipment[i].is_empty() else "")
				for c in b.equipment[i].duplicate():
					b._pay(i, c)
				await b.flush_losses()
				break
	elif b.has_skill(i, "姜维"):
		if not b.state[i].awake and b.hands[i].is_empty():
			var pick: int = await b._ask(i, "inherit", "志继 · 选择后减1点体力上限，获得观星", ["摸两张牌", "回复1点体力"], [], 1 if b.hp[i] == 1 else 0)
			if not _alive(b, i):return
			var detail := "回复 1 点" if wounded else "体力已满"
			if pick == 0:
				detail = "摸 %d 张" % _draw(b, i, 2, "志继")
			else:
				b._heal(i, 1)
			_awaken(b, i, "志继", "观星", detail)
		if b.state[i].awake:
			b.turn[i].again = await _arrange(b, i, "观星")
	elif b.has_skill(i, "孙策"):
		if not b.state[i].awake and b.hp[i] == 1:
			_awaken(b, i, "魂姿", "英姿、英魂")
		if b.state[i].awake and b.hp[i] < b.max_hp[i]:
			await _command(b, i)
	elif b.has_skill(i, "甄姬"):
		await _night(b, i)
	elif b.has_skill(i, "刘封"):
		await _xiansi(b, i)
	elif _locked(b, i, "界吕蒙"):
		await _qinxue(b, i)
	elif b.has_skill(i, "张飞") and wounded and not b.state[i].get("saved", false):
		var n: int = b.max_hp[i] - b.hp[i]
		if await b.confirm(i, "替身 · 本局限一次，回复%d点体力并摸%d张牌？" % [n, n], b.hp[i] * 2 <= b.max_hp[i]):
			b.state[i].saved = true
			b.state[i].spent = true
			b.skill_cue(i, "替身", [i], "回复 %d 点，摸 %d 张" % [n, _count(b,n)])
			b._heal(i, n)
			_draw(b, i, n, "替身")
	elif b.has_skill(i, "祖茂") and not b.piles[i].is_empty():
		await _release(b, i)
	elif b.has_skill(i, "诸葛亮"):
		await _arrange(b, i, "观星")


static func _reveal(b, n: int) -> Array:
	var cards := []
	for k in n:
		var c: Dictionary = b._top()
		if c.is_empty():
			break
		cards.append(c)
	return cards


static func _best_top(b, i: int, cards: Array, position: int, at_end: bool) -> int:
	var judges: int = b.judgments[i].size()
	var pick := -1
	var best := -1
	for j in cards.size():
		var c: Dictionary = cards[j]
		var score: int = b._value(c)
		if at_end:
			# Keep weak cards on top for the next side.
			score = 12 - score
		elif position < judges:
			var delayed: Dictionary = b.judgments[i][judges - 1 - position]
			var safe := "红桃" if delayed.name == "乐不思蜀" else "梅花"
			score = (24 if c.suit == safe else 12) - score
		elif position >= judges + 2:
			return -1
		if score > best:
			best = score
			pick = j
	return pick


# Choosing the top sequence first and then the bottom sequence supports every
# partition and permutation. deck.back() is the next physical card drawn.
static func _arrange(b, i: int, skill: String, at_end := false) -> bool:
	var alive: int = b._order(i).size()
	# 诸葛亮与姜维的观星规则不同，按武将身份区分。
	var n := mini(alive, 5) if b._name(i) == "诸葛亮" else (3 if alive < 4 else 5)
	if not await b.confirm(i, "%s · 观看牌堆顶%d张并调整牌序？" % [skill, n]):
		return false
	var original := _reveal(b, n)
	if not original.is_empty():b.skill_cue(i, skill, [i], "观看并调整牌堆顶 %d 张" % original.size())
	var pool := original.duplicate()
	var high := []
	var low := []
	var bottom := false
	while not pool.is_empty() and _alive(b, i):
		var part: Array = low if bottom else high
		var shown := pool.duplicate()
		var labels := []
		for c in pool:
			labels.append(c.name + " " + Cards.mark(c))
		var ai := 0 if bottom else _best_top(b, i, pool, part.size(), at_end)
		if not bottom:
			labels.append("余牌放底 · 排序" if pool.size() > 1 else "余牌放底")
			shown.append({})
		if ai < 0:ai = pool.size()
		# Keep the original card and manual-bottom indices stable. Quick
		# placement preserves the order of the cards not yet assigned.
		var context := {"quick_top":-1, "quick_bottom":-1}
		if pool.size() > 1:
			if not bottom:
				context.quick_top = labels.size()
				labels.append("原序放顶")
				shown.append({})
			context.quick_bottom = labels.size()
			labels.append("原序放底")
			shown.append({})
		var prompt := "%s · 选第%d张放牌堆%s，先选的先摸" % [skill, part.size() + 1, "底" if bottom else "顶"]
		var pick: int = await b._ask(i, "arrange", prompt, labels, shown, ai, context)
		if pick == context.quick_top or pick == context.quick_bottom:
			if pick == context.quick_top:high.append_array(pool)
			else:low.append_array(pool)
			break
		if pick == pool.size():
			bottom = true
		else:
			part.append(pool.pop_at(pick))
	if not _alive(b, i):
		original.reverse()
		b.deck.append_array(original)
		return false
	for c in low:
		b.deck.push_front(c)
	high.reverse()
	b.deck.append_array(high)
	b.skill_update(i, skill, [i], "%d 张放顶，%d 张放底" % [high.size(), low.size()])
	b._log("%s · %s将%d张放顶、%d张放底" % [skill, b._name(i), high.size(), low.size()])
	return high.is_empty() and not low.is_empty()


static func _night(b, i: int) -> void:
	while _alive(b, i) and await b.confirm(i, "洛神 · 判定为黑色则获得判定牌，并可继续判定。发动？"):
		b.skill_cue(i, "洛神", [i], "判定黑色可获得判定牌")
		var c: Dictionary = await b.judge_card(i, "洛神")
		if c.is_empty():return
		if not _alive(b, i) or Cards.red(c):
			b.bin_card(c)
			if _alive(b,i):
				b.report_verdict(i,"洛神",c,"结束判定",false)
				b.skill_update(i, "洛神", [i], "判定红色，结束洛神")
			return
		b.report_verdict(i,"洛神",c,"获得判定牌",true)
		b.skill_update(i, "洛神", [i], "判定黑色，获得判定牌")
		b.gain(i, c)


static func _command(b, i: int) -> void:
	var n: int = b.max_hp[i] - b.hp[i]
	var others := _other(b, i)
	var best := _friend(b, i, others)
	if best < 0 and n > 1:best = _enemy(b, i, others)
	var prompt := "英魂 · 令一名其他角色摸1张、弃1张" if n == 1 else "英魂 · 选择一名其他角色，已损失体力%d" % n
	var to: int = await b.choose(i, prompt, others, best, true)
	if to < 0 or not _alive(b, i):return
	var option := 0
	if n > 1:
		var labels := ["摸%d张，弃1张" % n, "摸1张，弃%d张" % n]
		option = await b._ask(i, "command", "英魂 · 令%s执行一项" % b._name(to), labels, [], int(b._team(i) != b._team(to)))
	if not _alive(b, i):return
	var gain := _count(b, n if option == 0 else 1)
	var loss := mini(1 if option == 0 else n, gain + b.hands[to].size() + b.equipment[to].size())
	b.skill_cue(i, "英魂", [to], "摸 %d 张，弃 %d 张" % [gain, loss])
	_draw(b, to, n if option == 0 else 1, "英魂")
	await _drop(b, to, 1 if option == 0 else n, "英魂", true)


static func _drop(b, i: int, n: int, title: String, gear: bool) -> void:
	for count in n:
		var pool: Array = b.hands[i].duplicate()
		if gear:pool.append_array(b.equipment[i])
		if pool.is_empty() or not _alive(b, i):break
		var c: Dictionary = await b._select(i, "skill_drop", "%s · 还需弃%d张" % [title, n - count], pool,"",true,{"remaining":n-count})
		if c.is_empty():break
		b._pay(i, c)
		b._log("%s · %s弃置%s" % [title, b._name(i), c.name])
	await b.flush_losses()


static func _release(b, i: int) -> void:
	var n: int = b.piles[i].size()
	var seats: Array = _other(b, i).filter(func(j): return b.hp[j] <= b.hp[i])
	var friend := _friend(b, i, seats)
	var need: int = maxi(0, b.max_hp[i] - b.hands[i].size())
	var to := -1
	if not seats.is_empty():
		var labels := ["移去引兵，摸%d张" % need, "赠予引兵并治疗"]
		var pick: int = await b._ask(i, "release", "绝地 · 如何处理%d张引兵牌？" % n, labels, [], int(friend >= 0 and need <= n + 1))
		if not _alive(b, i):return
		if pick == 1:
			to = await b.choose(i, "绝地 · 选择体力不高于你的其他角色", seats, friend if friend >= 0 else seats[0])
			if not _alive(b, i):return
	if to < 0:
		b.bin_cards(b.piles[i])
		b.piles[i].clear()
		b.skill_cue(i, "绝地", [i], "移去 %d 张引兵，摸 %d 张" % [n,_count(b,need)])
		b._log("绝地 · 祖茂移去%d张引兵牌" % n)
		_draw(b, i, need, "绝地")
	else:
		var heal := "回复 1 点" if b.hp[to] < b.max_hp[to] else "体力已满"
		b.skill_cue(i, "绝地", [to], "获 %d 张引兵，%s，摸 %d 张" % [n,heal,_count(b,n)])
		for c in b.piles[i]:
			b.gain(to, c)
		b.piles[i].clear()
		b._log("绝地 · %s获得%d张引兵牌" % [b._name(to), n])
		b._heal(to, 1)
		_draw(b, to, n, "绝地")


static func draw_phase(b, i: int, n: int) -> void:
	if not _alive(b, i):return
	if b.has_skill(i, "界李典"):
		await _xunxun(b, i)
		if not _alive(b, i):return
	if b.has_skill(i, "界许褚") and await _strip(b, i):
		return
	if b.has_skill(i, "周瑜") and await b.confirm(i, "英姿 · 本次摸牌阶段多摸一张牌？"):
		n += 1
		b.skill_cue(i, "英姿", [i], "摸牌阶段多摸 1 张" if _count(b,n)==n else "牌堆不足，未能多摸")
		b._log("英姿 · 周瑜多摸1张")
	if b.has_skill(i, "张辽"):
		await _raid(b, i, n)
	else:
		_draw(b, i, n)


static func _strip(b, i: int) -> bool:
	var shown := _reveal(b, 3)
	var labels := []
	var eligible := []
	for c in shown:
		var label: String = c.name + " " + Cards.mark(c)
		labels.append(label)
		if c.kind in ["基本", "武器"] or c.name == "决斗":
			eligible.append(c)
	b._log("裸衣 · 亮出" + "、".join(labels))
	var replace := false
	if not eligible.is_empty():
		var prompt := "裸衣 · %s。取其中%d张并增伤，放弃摸牌？" % ["、".join(labels), eligible.size()]
		replace = await b.confirm(i, prompt, eligible.size() >= 2 or eligible[0].name in b.ATTACKS)
	for c in shown:
		if replace and _alive(b, i) and c in eligible:
			b.gain(i, c)
		else:
			b.bin_card(c)
	if replace and _alive(b, i):
		b.skill_cue(i, "裸衣", [i], "获得 %d 张，杀与决斗伤害 +1" % eligible.size())
		b.state[i].fury = true
		b._log("裸衣 · 界许褚获得%d张，【杀】与决斗伤害加1" % eligible.size())
	return replace


static func _raid(b, i: int, n: int) -> void:
	var seats: Array = _other(b, i).filter(func(j): return not b.hands[j].is_empty())
	var targets := []
	# Each selected seat replaces one draw, including bonus draws.
	while targets.size() < n and not seats.is_empty() and _alive(b, i):
		var prompt := "突袭 · 选一人取牌并少摸1张，已选%d/%d人" % [targets.size(), n]
		var to: int = await b.choose(i, prompt, seats, _enemy(b, i, seats), true, targets, true)
		if to < 0:break
		if to in targets:
			targets.erase(to)
			seats.append(to)
		else:
			targets.append(to)
			seats.erase(to)
	if not _alive(b, i):return
	if not targets.is_empty():
		b.skill_cue(i, "突袭", targets, "少摸 %d 张，各取 1 张手牌" % targets.size())
		b._log("突袭 · 张辽少摸%d张牌" % targets.size())
	_draw(b, i, n - targets.size())
	for to in targets:
		if not b.hands[to].is_empty():
			var j: int = b._rng.randi_range(0, b.hands[to].size() - 1)
			b.gain(i, b._remove_zone(to, "手牌", j))
			b._log("突袭 · %s获得%s的一张手牌" % [b._name(i), b._name(to)])
	await b.flush_losses()


static func _owned(b, i: int, c: Dictionary) -> Dictionary:
	var j: int = b.equipment[i].find(c)
	if j >= 0:
		return b._remove_zone(i, "装备", j)
	return b._remove_zone(i, "手牌", b.hands[i].find(c))


static func _give(b, i: int, pile: Array, n: int, skill: String) -> void:
	var recipients := []
	for k in n:
		if not _alive(b, i):return
		var others := _other(b, i)
		if others.is_empty():return
		var c: Dictionary = await b._select(i, "share", "%s · 选择第%d/%d张牌分给他人" % [skill, k+1, n], pile)
		if c.is_empty():return
		var best := _friend(b, i, others)
		var to: int = await b.choose(i, "%s · 将%s %s交给谁？" % [skill, c.name, Cards.mark(c)], others, best if best >= 0 else others[0])
		if to < 0 or not _alive(b, i):return
		if is_same(pile, b.hands[i]):
			b.take_hand(i, c)
		else:
			pile.erase(c)
		b.gain(to, c)
		if to not in recipients:recipients.append(to)
		b.skill_update(i, skill, recipients, "已分出 %d / %d 张手牌" % [k+1,n])
		b._log("%s · %s交给%s一张牌" % [skill, b._name(i), b._name(to)])
	await b.flush_losses()


static func _tide(b, i: int) -> void:
	var targets := []
	for k in 2:
		if not _alive(b, i):return
		var others: Array = _other(b, i).filter(func(j):return not (b.hands[j].is_empty() and b.equipment[j].is_empty() and b.judgments[j].is_empty()))
		if others.is_empty():return
		var best := _enemy(b, i, others.filter(func(j):return not b.hands[j].is_empty() or not b.equipment[j].is_empty()))
		for j in others:
			if b._team(i) == b._team(j) and not b.judgments[j].is_empty():
				best = j
				break
		var prompt := "旋风 · 选择弃牌目标，还可弃%d张" % (2 - k)
		var to: int = await b.choose(i, prompt, others, best, true)
		if to < 0 or not _alive(b, i):return
		if to not in targets:targets.append(to)
		if k == 0:b.skill_cue(i, "旋风", targets, "弃置 1 张牌")
		else:b.skill_update(i, "旋风", targets, "各弃置 1 张牌" if targets.size() > 1 else "弃置 2 张牌")
		b._log("旋风 · 凌统选择%s" % b._name(to))
		await b.Tactics.take_one(b, i, to, false, false, "旋风")
		await b.flush_losses()


static func after_trim(b, i: int, count: int) -> void:
	if _alive(b, i) and count >= 2 and b.has_skill(i, "凌统"):
		await _tide(b, i)


static func gear_lost(b, i: int) -> void:
	if not _alive(b, i):return
	if b.has_skill(i, "凌统"):
		await _tide(b, i)
	elif b.has_skill(i, "孙尚香") and await b.confirm(i, "枭姬 · 失去装备后摸两张牌？"):
		b.skill_cue(i, "枭姬", [i], "失去装备，摸 %d 张" % _count(b,2))
		_draw(b, i, 2, "枭姬")


static func _supply(b, i: int, seats: Array, count: int, skill: String) -> void:
	var selected := []
	while selected.size() < count and not seats.is_empty() and _alive(b, i):
		var prompt := "%s · 选择摸1张牌的角色，已选%d/%d人" % [skill, selected.size(), count]
		var to: int = await b.choose(i, prompt, seats, _friend(b, i, seats), true,selected,true)
		if to < 0:break
		if to in selected:
			selected.erase(to)
			seats.append(to)
		else:
			selected.append(to)
			seats.erase(to)
	if selected.is_empty() or not _alive(b, i):return
	var recipients:Array = b.resolution_order().filter(func(to):return to in selected)
	var available := _count(b, recipients.size())
	if available == 0:
		b.skill_cue(i, skill, recipients, "牌堆已空，未摸到牌")
	else:
		var receiving := recipients.slice(0, available)
		b.skill_cue(i, skill, receiving, "各摸 1 张" if receiving.size() > 1 else "摸 1 张")
	for to in recipients:
		_draw(b, to, 1, skill)


static func empty_hand(b, i: int, count: int) -> void:
	if _alive(b, i) and b.has_skill(i, "界陆逊"):
		var seats: Array = b._order(i)
		await _supply(b, i, seats, mini(count, seats.size()), "连营")


static func _store(b, i: int) -> void:
	var pool: Array = (b.hands[i] + b.equipment[i]).filter(func(c):return c.kind != "基本")
	var count := 0
	while _alive(b, i) and not pool.is_empty():
		# Prefer putting hand cards aside to losing equipped defenses.
		var shown: Array = pool.duplicate()
		var labels := []
		var ai := -1
		var best := 100 if count == 0 else 6
		for k in shown.size():
			var c: Dictionary = shown[k]
			labels.append(("装备 " if c in b.equipment[i] else "") + c.name + " " + Cards.mark(c))
			if c not in b.equipment[i] and b._value(c) < best:
				ai = k
				best = b._value(c)
		labels.append("结束引兵")
		shown.append({})
		var idx: int = await b._ask(i, "store", "引兵 · 选择非基本牌置于武将牌上，已放%d张" % count, labels, shown, ai if ai >= 0 else labels.size()-1)
		if not _alive(b, i) or idx == labels.size()-1:break
		if count == 0:b.skill_cue(i, "引兵", [i], "存放 1 张引兵牌")
		else:b.skill_update(i, "引兵", [i], "存放 %d 张引兵牌" % (count+1))
		var chosen: Dictionary = shown[idx]
		pool.erase(chosen)
		b.piles[i].append(_owned(b, i, chosen))
		count += 1
	if count > 0:
		b._log("引兵 · 祖茂放置%d张牌" % count)
		await b.flush_losses()


static func finish(b, i: int) -> void:
	if not _alive(b, i):return
	if _locked(b, i, "界吕蒙"):
		await _qinxue(b, i)
	elif _locked(b, i, "界董卓") and not b.turn[i].get("wine_hit", false):
		await _benghuai(b, i)
	elif _locked(b, i, "兀突骨") and b.state[i].get("burn", 0) > 0:
		var marks:int = b.state[i].burn
		b.skill_cue(i, "燃殇", [i], "%d 枚燃，失去 %d 点体力" % [marks,marks])
		b._log("燃殇 · 兀突骨有%d枚燃，失去%d点体力" % [marks, marks])
		await b.lose_hp(i, marks)
	elif b.has_skill(i, "程昱") and not b.hands[i].is_empty():
		await _shefu(b, i)
	elif b.has_skill(i, "岑昏") and b.hands[i].is_empty():
		await _jishe(b, i)
	elif b.has_skill(i, "姜维") and b.turn[i].get("again", false):
		await _arrange(b, i, "观星", true)
	elif b.has_skill(i, "王基"):
		var keep: int = b.turn[i].craft
		var n: int = b.hands[i].size()
		var excess := maxi(0, n + 2 - keep)
		var cost := "弃%d张，留%d张" % [excess, keep] if excess > 0 else "保留全部%d张" % (n + 2)
		if await b.confirm(i, "进趋 · 本回合奇制%d次，摸2张后%s，发动？" % [keep, cost], keep > 0 and n <= keep):
			var drawn := _count(b,2)
			b.skill_cue(i, "进趋", [i], "摸 %d 张，弃 %d 张，留 %d 张" % [drawn,maxi(0,n+drawn-keep),mini(keep,n+drawn)])
			_draw(b, i, 2, "进趋")
			await _drop(b, i, maxi(0, b.hands[i].size() - keep), "进趋", false)
	elif b.has_skill(i, "王异"):
		var n: int = b.max_hp[i] - b.hp[i]
		if n > 0 and await b.confirm(i, "秘计 · 按已损失体力摸%d张？" % n):
			b.skill_cue(i, "秘计", [i], "摸 %d 张，可分配手牌" % _count(b,n))
			_draw(b, i, n, "秘计")
			var want: bool = _friend(b, i, _other(b, i)) >= 0 and b.hands[i].size() > b.hp[i] + 2
			if n <= b.hands[i].size() and await b.confirm(i, "秘计 · 将%d张手牌分给其他角色？" % n, want):
				await _give(b, i, b.hands[i], n, "秘计")
	elif b.has_skill(i, "祖茂"):
		await _store(b, i)
	elif b.has_skill(i, "貂蝉") and await b.confirm(i, "闭月 · 摸一张牌？"):
		b.skill_cue(i, "闭月", [i], "结束阶段摸 %d 张" % _count(b,1))
		_draw(b, i, 1, "闭月")
	if not _alive(b, i):return
	for j in b.resolution_order():
		if not _alive(b, i):return
		if b.has_skill(j, "司马朗") and b.hands[i].size() < 2:
			await _junbing(b, j, i)
		elif b.turn[i].dealt and j != i and b.has_skill(j, "界徐庶") and i in b._attack_targets(j):
			await b._forced_attack(j, i, "诛害")
	if _alive(b, i) and b.has_skill(i, "SP曹仁"):
		var seats: Array = b._order(i).filter(func(j):return b.hp[j] < b.max_hp[j])
		await _supply(b, i, seats, seats.size(), "励战")
	if _locked(b, i, "界吕蒙"):
		await _botu(b, i)


# Locked and awakening abilities survive temporary suppression by 铁骑.
static func _locked(b, i: int, hero: String) -> bool:
	return _alive(b, i) and b._name(i) == hero and b.enabled(i)


static func _qinxue(b, i: int) -> void:
	if b.state[i].awake or b.hands[i].size() - b.hp[i] < 2:return
	_awaken(b, i, "勤学", "攻心")
	var choice: int = await b._ask(i, "inherit", "勤学 · 已减1点体力上限，选择一项", ["摸两张牌", "回复1点体力"], [], int(b.hp[i] == 1 and b.hp[i] < b.max_hp[i]))
	if not _alive(b, i):return
	var benefit := "回复 1 点" if b.hp[i] < b.max_hp[i] else "体力已满"
	if choice == 0:benefit = "摸 %d 张" % _draw(b, i, 2, "勤学")
	else:b._heal(i, 1, i)
	b.skill_update(i, "勤学", [i], "体力上限 −1，%s，获攻心" % benefit)


static func _botu(b, i: int) -> void:
	if b.turn[i].get("discard_suits", {}).size() < 4:return
	var limit := mini(3, b._order(i).size())
	var count: int = b.state[i].get("botu_count", 0) if b.state[i].get("botu_round", 0) == b.round_no else 0
	if count >= limit:return
	if not await b.confirm(i, "博图 · 本回合已有四种花色进入弃牌堆，执行额外回合？本轮已用%d/%d次" % [count, limit]):return
	b.state[i].botu_round = b.round_no
	b.state[i].botu_count = count + 1
	b.skill_cue(i, "博图", [i], "获得额外回合，本轮 %d / %d" % [count+1,limit])
	b._log("博图 · 界吕蒙获得额外回合，本轮已用%d/%d次" % [count+1, limit])
	b.extra_turn(i)


# Choose up to two distinct owners before any loss triggers can change their zones.
static func _xiansi(b, i: int) -> void:
	var seats: Array = b._order(i).filter(func(j):return not b.hands[j].is_empty() or not b.equipment[j].is_empty())
	var chosen := []
	while chosen.size() < 2 and not seats.is_empty() and _alive(b, i):
		var prompt := "陷嗣 · 选至多两人，各取一张手牌或装备置为逆，已选%d人" % chosen.size()
		var target: int = await b.choose(i, prompt, seats, _enemy(b,i,seats), true, chosen, true)
		if target < 0:break
		if target in chosen:
			chosen.erase(target)
			seats.append(target)
		else:
			chosen.append(target)
			seats.erase(target)
	if not _alive(b, i) or chosen.is_empty():return
	b.skill_cue(i, "陷嗣", chosen, "各取 1 张牌置为逆" if chosen.size() > 1 else "取 1 张牌置为逆")
	for to in b.resolution_order():
		if not _alive(b, i):return
		if to not in chosen or not _alive(b, to):continue
		var labels := []
		var cards := []
		var weights := []
		var context := {"zone_seat":to}
		var ally:bool = b._team(i) == b._team(to)
		if ally:
			context.hand_seat = to
			context.hand_action = "置为逆"
		if not b.hands[to].is_empty():
			if ally:
				for card in b.hands[to]:
					labels.append("手牌 · " + card.name + " " + Cards.mark(card))
					cards.append(card)
					weights.append(10 - b._value(card))
			else:
				labels.append("随机手牌（%d张）" % b.hands[to].size())
				cards.append({})
				weights.append(5)
		for card in b.equipment[to]:
			labels.append("装备 · " + card.name)
			cards.append(card)
			weights.append(1 if card.name == "白银狮子" and b.hp[to] < b.max_hp[to] else b._value(card)+5)
		if labels.is_empty():continue
		var pick: int = await b._ask(i, "zone", "陷嗣 · 选择%s的一张牌置为逆" % b._name(to), labels, cards, weights.find(weights.max()), context)
		if not _alive(b, i):return
		var card:Dictionary = cards[pick]
		if card.is_empty():card = b.hands[to][b._rng.randi_range(0, b.hands[to].size()-1)]
		b.piles[i].append(_owned(b,to,card))
		b._log("陷嗣 · 将%s的%s%s置为逆，共%d张" % [b._name(to), Cards.mark(card), card.name, b.piles[i].size()])
		await b.flush_losses()


static func before_judge(b, i: int) -> void:
	for j in b.resolution_order():
		if not _alive(b, i) or b.judgments[i].is_empty():return
		if j == i or not b.has_skill(j, "韩浩史涣") or b.distance(j, i) > b.reach(j):continue
		var want: bool = b._team(i) != b._team(j) or b.hp[i] > 1 or b._armor(i) == "藤甲"
		var card: Dictionary = await b._select(j, "pay", "勇略 · 弃置%s一张判定牌，视为对其使用杀，未造成伤害则摸一张" % b._name(i), b.judgments[i], "不发动", want, {"zone_seat":i})
		if card.is_empty() or not _alive(b, j):continue
		b.skill_cue(j, "勇略", [i], "弃置%s，视为出杀" % card.name)
		b.bin_card(b._remove_zone(i,"判定",b.judgments[i].find(card)))
		b._log("勇略 · 韩浩史涣弃置%s的%s，视为对其使用杀" % [b._name(i),card.name])
		# Record actual damage, not a change in HP that could include recovery or loss.
		var result := {"hit":false}
		var on_hit := func(kind, source, _to, _name, amount, _element):
			if kind == "damage" and source == j and amount > 0 and b.frame.get("name","") in b.ATTACKS:
				result.hit = true
		b.feedback.connect(on_hit)
		await b.virtual_play(j, "杀", [], i, true)
		b.feedback.disconnect(on_hit)
		if not result.hit and _alive(b, j):
			var drawn := _draw(b, j, 1, "勇略")
			b.skill_update(j, "勇略", [j], "杀未造成伤害，摸 %d 张" % drawn)


static func skipped_draw(b, i: int) -> void:
	for j in b.resolution_order():
		if j != i and _locked(b, j, "徐晃"):
			b.skill_cue(j, "截辎", [j], "%s跳过摸牌，摸 %d 张" % [b._name(i),_count(b,1)])
			_draw(b, j, 1, "截辎")


static func _xunxun(b, i: int) -> void:
	if not await b.confirm(i, "恂恂 · 观看牌堆顶四张牌，选两张放顶，其余放底？"):return
	var original := _reveal(b, 4)
	if original.is_empty():return
	b.skill_cue(i, "恂恂", [i], "观看并调整牌堆顶 %d 张" % original.size())
	var pool := original.duplicate()
	var high := []
	var low := []
	while not pool.is_empty() and _alive(b, i):
		var labels := []
		var weights := []
		for c in pool:
			labels.append(c.name + " " + Cards.mark(c))
			weights.append(b._value(c))
		var top := high.size() < 2
		var part: Array = high if top else low
		var prompt := "恂恂 · 选择第%d张放牌堆%s，先选的先摸" % [part.size()+1, "顶" if top else "底"]
		var idx: int = await b._ask(i, "arrange", prompt, labels, pool.duplicate(), weights.find(weights.max()) if top else 0)
		if not _alive(b, i):break
		part.append(pool.pop_at(idx))
	if not _alive(b, i):
		original.reverse()
		b.deck.append_array(original)
		return
	for c in low:b.deck.push_front(c)
	high.reverse()
	b.deck.append_array(high)
	b.skill_update(i, "恂恂", [i], "%d 张放顶，%d 张放底" % [high.size(),low.size()])
	b._log("恂恂 · 界李典将%d张放顶、%d张放底" % [high.size(),low.size()])


static func skip_play(b, i: int) -> bool:
	if not _alive(b, i) or not b.has_skill(i,"界刘禅"):return false
	var ally := _friend(b, i, _other(b, i))
	var offer: bool = ally >= 0 and not b.hands[i].is_empty() and (b.hp[ally] > 1 or b.hands[ally].size() >= 2)
	if not await b.confirm(i, "放权 · 跳过出牌阶段？弃牌阶段开始时可弃一张手牌，给其他角色额外回合", offer):return false
	b.turn[i].fangquan = true
	b.skill_cue(i, "放权", [i], "跳过出牌阶段")
	b._log("放权 · 界刘禅跳过出牌阶段")
	return true


static func before_trim(b, i: int) -> bool:
	if not _alive(b, i):return false
	if b.has_skill(i, "界吕蒙") and not b.turn[i].get("played_sha", false):
		if b.hands[i].size() <= b.hand_limit(i):return false
		if await b.confirm(i, "克己 · 出牌阶段未使用或打出杀，跳过弃牌阶段？"):
			b.skill_cue(i, "克己", [i], "跳过弃牌阶段")
			b._log("克己 · 界吕蒙跳过弃牌阶段")
			return true
	if b.turn[i].get("fangquan", false) and not b.hands[i].is_empty() and b.has_skill(i, "界刘禅"):
		var seats := _other(b, i)
		var cost:Dictionary = await b._select(i, "pay", "放权 · 选择弃置一张手牌，令其他角色在其回合后再行动一次", b.hands[i], "不发动", _friend(b, i, seats) >= 0)
		if cost.is_empty() or not _alive(b, i):return false
		var to:int = await b.choose(i, "放权 · 选择获得额外回合的角色", seats, _friend(b, i, seats), true)
		if to < 0 or not _alive(b, i):return false
		b._pay(i, cost)
		b.state[to].grant = b.state[to].get("grant", 0) + 1
		b.skill_update(i, "放权", [to], "下个回合结束后再行动一次")
		b._log("放权 · 界刘禅弃置%s，%s下个回合结束后再进行一个回合" % [cost.name, b._name(to)])
		await b.flush_losses()
	return false


static func _junbing(b, owner: int, i: int) -> void:
	var prompt := "郡兵 · 你可摸一张，再将所有手牌交给司马朗，由其还给你等量牌" if i != owner else "郡兵 · 你的手牌不足两张，摸一张牌？"
	if not await b.confirm(i, prompt):return
	var drawn := _count(b,1)
	var exchange: int = b.hands[i].size() + drawn
	var detail := "摸 %d 张" % drawn
	if i != owner and exchange > 0:detail += "，与司马朗交换 %d 张牌" % exchange
	b.skill_cue(owner, "郡兵", [i], detail)
	_draw(b, i, 1, "郡兵")
	if owner == i or b.hands[i].is_empty():return
	var n:int = b.hands[i].size()
	for card in b.hands[i].duplicate():b.gain(owner, b.take_hand(i, card))
	b._log("郡兵 · %s将全部%d张手牌交给司马朗" % [b._name(i), n])
	await b.flush_losses()
	var ally:bool = b._team(owner) == b._team(i)
	for k in n:
		if not _alive(b, i) or not _alive(b, owner):return
		var pool:Array = b.hands[owner] + b.equipment[owner]
		if pool.is_empty():break
		var weights := []
		var labels := []
		for card in pool:
			var equipped:bool = card in b.equipment[owner]
			weights.append((b._value(card) if ally else -b._value(card)) - (15 if equipped else 0))
			labels.append(("装备 " if equipped else "") + card.name + " " + Cards.mark(card))
		var text := "郡兵 · 还给%s等量的牌，尚需%d张" % [b._name(i), n-k]
		var pick:int = await b._ask(owner,"gift",text,labels,pool,weights.find(weights.max()),{"remaining":n-k})
		if not _alive(b, owner) or not _alive(b, i):return
		b.gain(i, _owned(b, owner, pool[pick]))
	b._log("郡兵 · 司马朗还给%s%d张牌" % [b._name(i),n])
	await b.flush_losses()


static func _jishe(b, i: int) -> void:
	var seats: Array = b._order(i).filter(func(j):return not b.chained[j])
	var chosen := []
	var limit := mini(b.hp[i], seats.size())
	while chosen.size() < limit and _alive(b, i):
		var prompt := "极奢 · 可令至多%d名角色连环，已选%d人" % [limit,chosen.size()]
		var to:int = await b.choose(i, prompt, seats, _enemy(b, i, seats), true, chosen, true)
		if to < 0:break
		if to in chosen:
			chosen.erase(to)
			seats.append(to)
		else:
			chosen.append(to)
			seats.erase(to)
	if chosen.is_empty() or not _alive(b,i):return
	b.skill_cue(i, "极奢", chosen, "进入连环状态")
	for to in b.resolution_order():
		if to not in chosen:continue
		b.chained[to] = true
		b._log("极奢 · %s进入连环状态" % b._name(to))


static func _benghuai(b, i: int) -> void:
	if not b._order(i).any(func(j):return b.hp[j] < b.hp[i]):return
	var choice:int = await b._ask(i, "skill", "崩坏 · 你的体力值不是最低，选择一项", ["失去1点体力", "减1点体力上限"], [], int(b.hp[i] < b.max_hp[i]))
	if not _alive(b, i):return
	b.skill_cue(i, "崩坏", [i], "失去 1 点体力" if choice == 0 else "体力上限 −1")
	if choice == 0:
		b._log("崩坏 · 界董卓失去1点体力")
		await b.lose_hp(i)
	else:
		b.max_hp[i] = maxi(1, b.max_hp[i]-1)
		b.hp[i] = mini(b.hp[i], b.max_hp[i])
		b._log("崩坏 · 界董卓减1点体力上限")


static func _shefu(b, i: int) -> void:
	var recorded:Dictionary = b.state[i].get("ambush", {})
	var names := []
	for title in Cards.DATA:
		if title != b.Bluff.ambush_name(b, title):continue
		if Cards.DATA[title][1] in ["基本","普通锦囊","延时锦囊"] and not recorded.has(title):
			names.append(title)
	if names.is_empty():return
	var best := 0
	for title in ["杀","桃","无中生有","无懈可击","过河拆桥","决斗"]:
		if title in names:
			best = names.find(title)
			break
	# Keep decline on the first page even when all records are available.
	var pick: int = await b._ask(i, "skill", "设伏 · 选择未记录的牌名，只有己方可见。【杀】包含火杀和雷杀", ["不设伏"]+names, [], best+1) - 1
	if not _alive(b, i) or pick < 0:return
	var card:Dictionary = await b._select(i,"pay","设伏 · 选择一张手牌扣作【%s】的伏兵" % names[pick], b.hands[i], "取消发动")
	if not _alive(b, i) or card.is_empty():return
	b.skill_cue(i, "设伏", [i], "扣置 1 张伏兵，共 %d 张" % (b.piles[i].size()+1))
	recorded[names[pick]] = card.id
	b.state[i].ambush = recorded
	b.piles[i].append(b.take_hand(i, card))
	b._log("设伏 · 程昱扣置一张伏兵，现有%d张" % b.piles[i].size())

