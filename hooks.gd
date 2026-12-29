extends RefCounted
## Shared triggers for genuine, converted and virtual cards.
const Cards=preload("res://cards.gd")
const Expansion=preload("res://hook18.gd")

static func hostile(b,i:int,j:int)->bool:
	return b._team(i)!=b._team(j)


static func zone_size(b,i:int)->int:
	return b.hands[i].size()+b.equipment[i].size()+b.judgments[i].size()


static func classify(c:Dictionary)->String:
	return c.kind if c.kind in ["基本","普通锦囊","延时锦囊"] else "装备"


static func on_use(b,i:int,c:Dictionary)->void:
	# Use triggers precede 设伏 even when the targets are then removed.
	await Expansion.observe(b,i,c)


static func observe(b,i:int,c:Dictionary)->void:
	if c.kind=="基本" and c.name not in b.turn[i].basics:b.turn[i].basics.append(c.name)
	if b.phase!="出牌" or i!=b.active:return
	var last:Dictionary=b.turn[i].get("last",{})
	b.turn[i].last=c
	if not b.has_skill(i,"沮授") or last.is_empty():return
	if (c.rank!="" and c.rank==last.rank) or (c.suit!="" and c.suit==last.suit):
		if await b.confirm(i,"渐营 · 与上一张牌同点或同花色，摸一张牌？"):
			var reason:="同点数" if c.rank!="" and c.rank==last.rank else "同花色"
			var count:int=b._draw(i,1)
			b.skill_cue(i,"渐营",[i],"%s，摸 %d 张牌"%[reason,count])


static func declare(b,targets:Array)->void:
	var f:Dictionary=b.frame
	f.targets=targets.duplicate()
	var i:int=f.source
	var c:Dictionary=f.card
	if b.suit(i,c)!=c.suit:
		c=c.duplicate()
		c.suit=b.suit(i,c)
	await observe(b,i,c)
	await Expansion.declare(b,i,c)
	if b.winner!=-1:return
	if b.has_skill(i,"王基") and i==b.active and c.kind not in b.GEAR:
		var pool:Array=b._order(i).filter(func(j):return j not in targets and zone_size(b,j)>0)
		var best:=-1
		for j in pool:
			if hostile(b,i,j) and (best<0 or not b.equipment[j].is_empty()):best=j
		var to:int=await b.choose(i,"奇制 · 弃置非目标角色一张牌，再令其摸一张",pool,best,true,[],false,"放弃奇制")
		if to>=0:
			b.turn[i].craft+=1
			var effect:="第 %d 次，弃 1 张再摸 1 张"%b.turn[i].craft
			b.skill_cue(i,"奇制",[to],effect)
			var removed:Dictionary=await b.Tactics.take_one(b,i,to,false,false,"奇制")
			if b.winner!=-1:return
			if not removed.is_empty():
				var count:int=b._draw(to,1)
				if count==0:b.skill_update(i,"奇制",[to],"弃 1 张，牌堆已空")
	if c.suit=="黑桃" and i==b.active and b.phase=="出牌" and not b._phase_hurt:
		for j in b.resolution_order():
			if j==i or not b.has_skill(j,"钟繇"):continue
			var best:=-1
			for to in targets:
				if not hostile(b,j,to):best=to
			var who:int=await b.choose(j,"佐定 · 令一名目标角色摸一张牌",targets,best,true)
			if who>=0:
				var count:int=b._draw(who,1)
				b.skill_cue(j,"佐定",[who],"摸 %d 张牌"%count)
	if c.kind in ["普通锦囊","延时锦囊"] and targets.size()>=2:
		for j in b.resolution_order():
			if not b.has_skill(j,"界甘宁") or b.state[j].spent:continue
			var pool:=targets.duplicate()
			var chosen:=[]
			var harmful:bool=c.name not in ["桃园结义","五谷丰登"]
			while not pool.is_empty():
				var best:=-1
				for to in pool:
					var harm:bool=not b.chained[to] if c.name=="铁索连环" else harmful
					if hostile(b,j,to)!=harm:best=to
				var target:int=await b.choose(j,"奋威 · 限定技，令「%s」对所选角色无效"%c.name,pool,best,true,chosen,true)
				if target<0:break
				if target in chosen:
					chosen.erase(target)
					pool.append(target)
				else:
					pool.erase(target)
					chosen.append(target)
			if b.winner!=-1:return
			if not chosen.is_empty():
				b.state[j].spent=true
				b.skill_cue(j,"奋威",chosen,"【%s】对所选角色无效"%c.name)
			for who in chosen:
				f.nullified.append(who)
				b._log("奋威 · "+c.name+"对"+b._name(who)+"无效")
	if not targets.is_empty():
		await marked(b,i,c)
	for to in targets:
		if to==i or b.hp[to]<=0:continue
		if c.name in b.ATTACKS:await cavalry(b,i,to)
		if b.winner!=-1:return
		await marked(b,to,c)
	await b.flush_losses()


static func marked(b,i:int,c:Dictionary)->void:
	if b.has_skill(i,"孙策") and (c.name=="决斗" or (c.name in b.ATTACKS and Cards.red(c))):
		if await b.confirm(i,"激昂 · 摸一张牌？"):
			var count:int=b._draw(i,1)
			b.skill_cue(i,"激昂",[i],"因【%s】摸 %d 张牌"%[c.name,count])


static func invalid(b,to:int)->bool:
	var f:Dictionary=b.frame
	if b.winner!=-1 or b.hp[to]<=0 or to in f.nullified:return true
	var source:int=f.source
	var c:Dictionary=f.card
	if c.kind=="普通锦囊" or c.name in b.ATTACKS:
		if b._name(to)=="陈宫" and b.enabled(to) and b.turn[to].hurt>0 and to!=b.active:
			b.skill_followup(to,"智迟",[to],"挡下【%s】"%c.name)
			b._log("智迟 · "+c.name+"对陈宫无效")
			return true
		if source!=to and b.has_skill(to,"王异"):
			var want:bool=hostile(b,to,source) and b.hp[to]>1 and c.name not in ["桃园结义","五谷丰登"] and zone_size(b,source)>0
			if await b.confirm(to,"贞烈 · 失去1点体力令%s无效，并弃置%s一张牌？"%[c.name,b._name(source)],want):
				b.skill_cue(to,"贞烈",[to],"失去 1 体力，抵消【%s】"%c.name)
				await b.lose_hp(to)
				if b.hp[to]>0:
					var card:Dictionary=await b.Tactics.take_one(b,to,source,false)
					if not card.is_empty():
						b.skill_update(to,"贞烈",[source],"失去1体力，抵消【%s】并弃其1张"%c.name)
				return true
	return false


static func retreat(b,i:int,title:String)->void:
	if not b.has_skill(i,"界陆逊") or b.hands[i].is_empty():return
	if await b.confirm(i,"谦逊 · 暂存全部手牌至本回合结束？",title in ["顺手牵羊","过河拆桥","火攻","兵粮寸断","乐不思蜀"]):
		var count:int=b.hands[i].size()
		b.skill_cue(i,"谦逊",[i],"暂存 %d 张手牌至回合结束"%count)
		b.turn[i].stored.append_array(b.hands[i])
		b.hands[i].clear()
		b._losses.append([i,"手牌",count])
		await b.flush_losses()


static func redirect(b,source:int,to:int)->int:
	if not b.has_skill(to,"界大乔"):return to
	var costs:Array=b.hands[to]+b.equipment[to]
	var pool:Array=b._attack_targets(to).filter(func(j):return j!=source and j not in b.frame.targets and b.can_target(source,j))
	if costs.is_empty() or pool.is_empty():return to
	var best:=-1
	for j in pool:
		if hostile(b,to,j):best=j
	var other:int=await b.choose(to,"流离 · 弃一张牌，转移本次攻击",pool,best,true)
	if other<0:return to
	var pay:Dictionary=await b._select(to,"pay","流离 · 选择弃置的牌",costs)
	if pay.is_empty():return to
	b.skill_cue(to,"流离",[other],"弃 1 张，将【%s】转向目标"%b.frame.name)
	b._pay(to,pay)
	b.frame.targets.erase(to)
	b.frame.targets.append(other)
	b._log("流离 · 攻击转向"+b._name(other))
	await marked(b,other,b.frame.card)
	await b.flush_losses()
	return other


static func cavalry(b,i:int,to:int)->void:
	var enemy:=hostile(b,i,to)
	var f:Dictionary=b.frame
	if b.has_skill(i,"界马超") and await b.confirm(i,"铁骑 · 令%s的非锁定技失效并判定？"%b._name(to),enemy):
		b.skill_cue(i,"铁骑",[to],"本回合非锁定技失效，开始判定")
		b.turn[to].silent=true
		var judged:Dictionary=await b.judge_card(i,"铁骑")
		if not judged.is_empty():
			var s:String=b.suit(i,judged)
			b.report_verdict(i,"铁骑",judged,"目标需弃%s牌"%s,true)
			await b.finish_judge(i,judged)
			var opts:Array=(b.hands[to]+b.equipment[to]).filter(func(c):return b.suit(to,c)==s)
			var dodge:bool=b.hands[to].any(func(c):return c.name=="闪") or b._armor(to)=="八卦阵"
			var cost:Dictionary=await b._select(to,"ride","铁骑 · 弃一张"+s+"牌，否则不能出闪",opts,"放弃出闪",dodge)
			if cost.is_empty():
				f.nododge.append(to)
				b.skill_update(i,"铁骑",[to],"非锁定技失效，本次不能出闪")
			else:
				b._pay(to,cost)
				b.skill_update(i,"铁骑",[to],"非锁定技失效，已弃 1 张%s牌"%s)
		await b.flush_losses()


static func on_attack(b,i:int,to:int)->void:
	await Expansion.attack(b,i,to)
	if b.winner!=-1 or b.hp[to]<=0:return
	var enemy:=hostile(b,i,to)
	var f:Dictionary=b.frame
	if b.has_skill(i,"严颜") and b.state[i].yin and zone_size(b,to)>0:
		if await b.confirm(i,"拒战 · 阴 · 获得%s一张牌，本回合不能再对其用牌？"%b._name(to),enemy):
			b.skill_cue(i,"拒战",[to],"阴 · 取其 1 张，不能再对其用牌")
			await b.Tactics.take_one(b,i,to,true)
			b.turn[i].blocked.append(to)
			b.state[i].yin=false
	if b.has_skill(to,"严颜") and not b.state[to].yin:
		if await b.confirm(to,"拒战 · 阳 · 与%s各摸一张，禁止其本回合再对你用牌？"%b._name(i),enemy):
			b.skill_cue(to,"拒战",[i],"阳 · 各摸 1 张，不能再对严颜用牌")
			var other_draw:int=b._draw(i,1)
			var self_draw:int=b._draw(to,1)
			if other_draw+self_draw!=2:
				b.skill_update(to,"拒战",[i],"阳 · 牌堆已空，不能再对严颜用牌")
			b.turn[i].blocked.append(to)
			b.state[to].yin=true
	if b.has_skill(i,"庞德") and zone_size(b,to)>0 and await b.confirm(i,"鞬出 · 弃置%s一张牌？若非装备，对方获得【杀】"%b._name(to),enemy):
		b.skill_cue(i,"鞬出",[to],"弃置目标 1 张牌")
		var removed:Dictionary=await b.Tactics.take_one(b,i,to,false)
		if removed.get("kind") in b.GEAR:
			f.nododge.append(to)
			b.skill_update(i,"鞬出",[to],"弃掉装备，本次不能出闪")
		elif not removed.is_empty():
			var count:int=f.spent.size()
			give_material(b,to)
			b.skill_update(i,"鞬出",[to],"弃 1 张，获得此次杀的 %d 张牌"%count if count else "弃 1 张，无实体杀可获")
	if b.has_skill(i,"徐盛") and b.active==i and b.phase=="出牌":
		var n:int=b.hp[to]
		var total:=0
		while n>0 and zone_size(b,to)>0:
			if not await b.confirm(i,"破军 · 暂存%s一张牌至回合结束，最多再选%d张？"%[b._name(to),n],enemy and (not b.hands[to].is_empty() or not b.equipment[to].is_empty())):break
			if total==0:b.skill_cue(i,"破军",[to],"暂存目标的牌至回合结束")
			var stored:Dictionary=await b.Tactics.take_one(b,i,to,false,true)
			if not stored.is_empty():
				total+=1
				b.skill_update(i,"破军",[to],"暂存 %d 张牌至回合结束"%total)
			n-=1
	if b.turn[i].red>0 and Cards.red(f.card):
		f.nododge.append(to)
		b.skill_followup(i,"诈降",[to],"红色杀不能用闪抵消")
	await b.flush_losses()


static func give_material(b,i:int)->void:
	for c in b.frame.spent:b.gain(i,c)
	b.frame.spent.clear()


static func relay(b,i:int)->void:
	var f:Dictionary=b.frame
	if not b.has_skill(i,"周仓"):return
	var pool:Array=b._order(i).filter(func(j):return j!=i and j not in f.targets)
	if pool.is_empty():return
	var opts:=[]
	var labels:=[]
	if not f.spent.is_empty():
		opts.append(f.spent[0])
		labels.append("传出"+f.name)
	for c in f.dodges:
		opts.append(c)
		labels.append("传出【闪】")
	if opts.is_empty():return
	var best:=-1
	for j in pool:
		if not hostile(b,i,j):best=j
	labels.append("不发动")
	var k:int=await b._ask(i,"relay","忠勇 · 交给攻击目标以外的其他角色",labels,opts,0 if best>=0 else opts.size())
	if k==opts.size() or b.winner!=-1:return
	var who:int=await b.choose(i,"忠勇 · 选择收牌角色",pool,best)
	if who<0:return
	var from_attack:bool=opts[k] in f.spent
	var count:int=f.spent.size() if from_attack else 1
	var red:bool=Cards.red(f.card) if from_attack else Cards.red(opts[k])
	b.skill_cue(i,"忠勇",[who],"获得 %d 张牌%s"%[count,"，可追加杀" if red else ""])
	if from_attack:
		give_material(b,who)
	else:
		f.dodges.erase(opts[k])
		b.gain(who,opts[k])
	if not red:return
	var targets:Array=b._attack_targets(i).filter(func(j):return j!=who and b.can_target(who,j))
	best=-1
	for j in targets:
		if hostile(b,j,who):best=j
	var to:int=await b.choose(who,"忠勇 · 可对周仓攻击范围内的一人使用【杀】",targets,best,true)
	if to>=0:
		var struck:bool=await b._forced_attack(who,to,"忠勇")
		if struck and b.winner==-1:b.skill_update(i,"忠勇",[to],"%s追加使用杀"%b._name(who))


static func reserve(b,i:int,c:Dictionary)->void:
	if not b.has_skill(i,"赵云") or b.active==i or not await b.confirm(i,"涯角 · 亮出牌堆顶一张牌？"):return
	var top:Dictionary=b._top()
	if top.is_empty():return
	b.skill_cue(i,"涯角",[i],"亮出 %s %s"%[Cards.mark(top),top.name])
	var desc:String="涯角 · 亮出"+Cards.mark(top)+top.name
	b._log(desc)
	var discard_target:=-1
	if classify(top)==classify(c):
		var j:int=await b.choose(i,desc+"，选择收牌角色或放回牌顶",b._order(i),i,true)
		if j>=0:
			b.gain(j,top)
			b.skill_update(i,"涯角",[j],"获得亮出的【%s】"%top.name)
			return
	else:
		var pool:Array=b._order(i).filter(func(j):return j!=i and b.distance(j,i)<=b.reach(j) and zone_size(b,j)>0)
		var best:=-1
		for j in pool:
			if hostile(b,i,j):best=j
		var j:int=await b.choose(i,desc+"，可弃置一名射程内包含你的角色的一张牌",pool,best,true)
		if j>=0:
			var card:Dictionary=await b.Tactics.take_one(b,i,j,false)
			if not card.is_empty():discard_target=j
	b.deck.append(top)
	if b.winner!=-1:return
	if discard_target>=0:b.skill_update(i,"涯角",[discard_target],"弃 1 张，亮出的牌放回牌顶")
	else:b.skill_update(i,"涯角",[i],"将【%s】放回牌顶"%top.name)


static func scent(b,source:int,i:int)->bool:
	if not b.has_skill(i,"小乔"):return false
	var hearts:Array=b.hands[i].filter(func(c):return b.suit(i,c)=="红桃")
	var cost:Dictionary=await b._select(i,"scent","天香 · 弃一张红桃或黑桃，防止此次伤害",hearts,"不发动")
	if cost.is_empty():return false
	var targets:Array=b._order(i).filter(func(j):return j!=i)
	var best:=-1
	for j in targets:
		if hostile(b,i,j) and (best<0 or b.hp[j]<b.hp[best]):best=j
	var to:int=await b.choose(i,"天香 · 选择另一名角色",targets,best)
	if to<0:return false
	var pick:int=await b._ask(i,"scent","天香 · "+b._name(to),["受到1点伤害并摸牌","失去1点体力并获得弃牌"],[],0 if b.hp[to]==1 or not hostile(b,i,to) else 1)
	if b.winner!=-1:return false
	# When the payment goes directly to another hand, its printed suit is
	# private. Only show the conversion for a publicly discarded spade.
	if pick==0 and cost.suit=="黑桃":b.skill_cue(i,"红颜",[i],"黑桃视为红桃，支付天香")
	b.skill_cue(i,"天香",[to],"防止自身伤害，转移 1 点" if pick==0 else "失去 1 体力，获得天香牌")
	b.take_hand(i,cost)
	b._log("天香 · 小乔防止伤害，选择"+b._name(to))
	if pick==0:
		b.bin_card(cost)
		var old:Dictionary=b.frame
		b.frame={}
		var hurt:bool=await b._damage(source,to,1,"普通")
		b.frame=old
		if b.hp[to]>0 and b.winner==-1:
			var count:int=b._draw(to,mini(5,b.max_hp[to]-b.hp[to]))
			b.skill_update(i,"天香",[to],("受到 1 点伤害" if hurt else "伤害被防止")+"，摸 %d 张牌"%count)
	else:
		await b.lose_hp(to)
		b.gain(to,cost)
		if b.hp[to]<=0 and b.winner==-1:
			b.skill_update(i,"天香",[to],"失去 1 体力阵亡，未获牌")
	return true


static func _refill(b,i:int,point:int,total:int)->void:
	# Recalculate every point. An earlier refill may have exhausted a
	# target's deficit, but it does not use up the remaining choices.
	var seats:=[]
	var best:=-1
	var most:=0
	for j in b._order(i):
		var missing:int=b.max_hp[j]-b.hands[j].size()
		if missing<=0:continue
		seats.append(j)
		if not hostile(b,i,j) and missing>most:
			most=missing
			best=j
	var prompt:="节命 · 选择一人将手牌补至其体力上限"
	if total>1:prompt+="  %d/%d"%[point,total]
	var to:int=await b.choose(i,prompt,seats,best,true)
	if to<0 or b.winner!=-1:return
	var amount:int=b._draw(to,b.max_hp[to]-b.hands[to].size())
	b.skill_cue(i,"节命",[to],"补摸 %d 张，现有 %d 张手牌"%[amount,b.hands[to].size()])
	b._log("节命 · 荀彧令%s补摸%d张牌"%[b._name(to),amount])


static func death(b,source:int,i:int)->void:
	await Expansion.death(b,source,i)


static func resolved(b,i:int)->void:
	await Expansion.resolved(b,i)


static func damaged(b,source:int,i:int,n:int,element:="普通")->void:
	if source>=0 and b.has_skill(source,"界徐庶") and not b.state[source].awake and b.hp[source]<b.max_hp[source]:
		b.state[source].awake=true
		b.skill_cue(source,"潜心",[source],"体力上限 −1，获得【荐言】")
		b.max_hp[source]-=1
		b._log("潜心 · 界徐庶觉醒，获得荐言")
	if b.winner!=-1 or b.hp[i]<=0:return
	if b._name(i)=="陈宫" and b.enabled(i) and i!=b.active and b.turn[i].hurt==1:
		b.skill_cue(i,"智迟",[i],"本回合杀和普通锦囊无效")
	if b._name(i)=="沮授" and b.enabled(i):
		if b.turn[i].hurt==1:
			b.skill_cue(i,"矢北",[i],"首次受伤，回复 1 体力" if b.hp[i]<b.max_hp[i] else "首次受伤，体力已满")
			b._heal(i,1)
		else:
			b.skill_cue(i,"矢北",[i],"再次受伤，失去 1 体力")
			await b.lose_hp(i)
	var title:String=b.frame.get("name","")
	if b.has_skill(i,"祖茂") and not b.piles[i].is_empty() and (title=="决斗" or title in b.ATTACKS):
		var cost:Dictionary=await b._select(i,"cache","引兵 · 移去一张引兵牌",b.piles[i])
		if not cost.is_empty():
			b.piles[i].erase(cost)
			b.bin_card(cost)
			b.skill_followup(i,"引兵",[i],"移去 1 张引兵，剩余 %d 张"%b.piles[i].size())
	if b.has_skill(i,"曹操"):
		var count:int=b.frame.get("spent",[]).size()
		var prompt:="奸雄 · 获得伤害牌并摸一张牌？" if count>0 else "奸雄 · 摸一张牌？"
		if await b.confirm(i,prompt):
			var prefix:="获得 %d 张伤害牌，再"%count if count>0 else ""
			b.skill_cue(i,"奸雄",[i],prefix+"摸 1 张牌")
			if count>0:
				b._log("奸雄 · 曹操获得造成伤害的%d张牌"%count)
				give_material(b,i)
			var drawn:int=b._draw(i,1)
			if drawn==0:b.skill_update(i,"奸雄",[i],"获得 %d 张伤害牌，牌堆已空"%count)
	for step in n:
		if b.has_skill(i,"荀彧"):
			await _refill(b,i,step+1,n)
		if b.has_skill(i,"界司马懿") and source>=0 and b.hp[source]>0 and zone_size(b,source)>0:
			if await b.confirm(i,"反馈 · 获得%s一张牌？"%b._name(source),hostile(b,source,i)):
				b.skill_cue(i,"反馈",[source],"获得伤害来源 1 张牌")
				await b.Tactics.take_one(b,i,source,true)
		if b.has_skill(i,"界郭嘉") and await b.confirm(i,"遗计 · 摸两张牌，可分配至多两张？"):
			var drawn:int=b._draw(i,2)
			b.skill_cue(i,"遗计",[i],"摸 %d 张牌，可分配手牌"%drawn)
			var recipients:=[]
			for j in 2:
				var gift:Dictionary=await b._select(i,"gift","遗计 · 可再分配%d张手牌"%(2-j),b.hands[i],"结束分配",b.hands[i].size()>4)
				if gift.is_empty():break
				var pool:Array=b._order(i).filter(func(x):return x!=i)
				var best:=-1
				for x in pool:
					if not hostile(b,x,i):best=x
				var who:int=await b.choose(i,"遗计 · 交给哪名角色？",pool,best,true)
				if who<0:break
				b.gain(who,b.take_hand(i,gift))
				if who not in recipients:recipients.append(who)
				var transfer:="各得 1 张" if recipients.size()==2 else "交出 %d 张"%(j+1)
				b.skill_update(i,"遗计",recipients,"摸 %d 张，%s"%[drawn,transfer])
	if b.has_skill(i,"荀攸") and await b.confirm(i,"智愚 · 摸一张并展示全部手牌？"):
		var drawn:int=b._draw(i,1)
		b.skill_cue(i,"智愚",[i],"摸 %d 张，展示所有手牌"%drawn)
		var hand:Array=b.hands[i]
		b._log("智愚 · "+"、".join(hand.map(func(x):return Cards.mark(x)+x.name)))
		if source>=0 and b.hp[source]>0 and not hand.is_empty() and hand.all(func(x):return Cards.red(x)==Cards.red(hand[0])):
			var cost:Dictionary=await b._select(source,"drop","智愚 · 展示牌同色，弃一张手牌",b.hands[source])
			if not cost.is_empty():
				b._pay(source,cost)
				b.skill_update(i,"智愚",[source],"摸 %d 张，同色令其弃 1 张手牌"%drawn)
			elif b.winner==-1:b.skill_update(i,"智愚",[source],"展示牌同色，目标无手牌可弃")
	await b.flush_losses()
	await Expansion.damaged(b,source,i,n,element)
