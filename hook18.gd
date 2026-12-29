extends RefCounted
## Reactions that can pause the current card, damage or judgment.
const Cards = preload("res://cards.gd")


static func _alive(b,i:int) -> bool:
	return b.winner==-1 and i>=0 and b.hp[i]>0


static func _friend(b,i:int,j:int) -> bool:
	return b._team(i)==b._team(j)


static func _owned(b,i:int) -> Array:
	return b.hands[i]+b.equipment[i]


static func _locked(b,i:int,hero:String) -> bool:
	return i>=0 and b._name(i)==hero and b.enabled(i)


static func _emit(b,i:int,title:String,detail:String,targets:Array,effect:String) -> void:
	b.skill_cue(i,title,targets,effect)
	b._log(title+" · "+detail)


static func _judge(b,i:int,why:String,source:int,damage:=0) -> String:
	var face:Dictionary=await b.judge_card(i,why)
	if face.is_empty():return ""
	var suit:String=b.suit(i,face)
	var result:String
	var active:=true
	if suit=="红桃" or (why=="恢拓" and suit=="方块"):
		active=b.hp[i]<b.max_hp[i]
		result="回复1点体力" if active else "体力已满"
	elif why=="恢拓":result="摸%d张牌"%damage
	elif suit=="方块":result="摸2张牌"
	elif not _alive(b,source):
		result="来源已阵亡"
		active=false
	elif suit=="梅花":
		var n:=mini(2,_owned(b,source).size())
		active=n>0
		result="来源弃%d张牌"%n if active else "来源无牌可弃"
	else:result="来源失去1点体力"
	b.report_verdict(i,why,face,result,active)
	await b.finish_judge(i,face)
	return suit


static func _huituo(b,i:int,n:int) -> void:
	var seats:Array=b._order(i)
	var best:=i
	var high:=-999
	for to in seats:
		if not _friend(b,i,to):continue
		var score:int=mini(3,b.max_hp[to]-b.hp[to])*4-b.hands[to].size()
		if b.hp[to]<b.max_hp[to] and to in b.COMMANDERS:score+=5
		if b.hp[to]==1:score+=5
		if score>high:
			high=score
			best=to
	var text:="恢拓 · 令一名角色判定，红色回复1点体力，黑色摸%d张牌"%n
	var to:int=await b.choose(i,text,seats,best,true)
	if to<0:return
	_emit(b,i,"恢拓","曹叡令%s进行判定"%b._name(to),[to],"判定红色回血，黑色摸牌")
	var suit:=await _judge(b,to,"恢拓",i,n)
	if not _alive(b,to):return
	if suit.is_empty():
		b.skill_update(i,"恢拓",[to],"牌堆已空，未能判定")
		return
	if suit in ["方块","红桃"]:
		var hp:int=b.hp[to]
		b._heal(to,1,i)
		b.skill_update(i,"恢拓",[to],suit+("，回复 1 体力" if b.hp[to]>hp else "，体力已满"))
	else:
		var drawn:int=b._draw(to,n)
		b.skill_update(i,"恢拓",[to],"%s，摸 %d 张牌"%[suit,drawn])


static func _wangxi(b,i:int,other:int,n:int) -> void:
	# Only one of the two cards drawn for this point may be handed over.
	for k in n:
		if not _alive(b,other) or not b.has_skill(i,"界李典"):return
		var text:="忘隙 · 摸两张牌，再交给%s一张手牌？"%b._name(other)
		if n>1:text+="  %d/%d"%[k+1,n]
		if not await b.confirm(i,text):continue
		_emit(b,i,"忘隙","界李典摸两张牌，再交给%s一张牌"%b._name(other),[other],"摸 2 张，再交给目标 1 张")
		var before:int=b.hands[i].size()
		b._draw(i,2)
		var drawn:Array=b.hands[i].slice(before)
		var card:Dictionary=await b._select(i,"gift","忘隙 · 从刚摸的牌中交给%s一张"%b._name(other),drawn)
		if not card.is_empty():b.gain(other,b.take_hand(i,card))
		if drawn.size()<2 and b.winner==-1:
			b.skill_update(i,"忘隙",[other],"摸 1 张并交给目标" if drawn.size()==1 else "牌堆已空，未交牌")


static func _beige(b,owner:int,source:int,to:int) -> void:
	var options:=_owned(b,owner)
	if options.is_empty():return
	var want:=_friend(b,owner,to) and (not _alive(b,source) or not _friend(b,owner,source))
	var cost:Dictionary=await b._select(owner,"pay","悲歌 · 可弃置一张牌，令%s进行判定"%b._name(to),options,"不发动",want)
	if cost.is_empty():return
	_emit(b,owner,"悲歌","蔡文姬令%s进行判定"%b._name(to),[to],"弃 1 张，令受伤角色判定")
	b._pay(owner,cost)
	await b.flush_losses()
	if not _alive(b,to):return
	var suit:=await _judge(b,to,"悲歌",source)
	if not _alive(b,to):return
	match suit:
		"":
			b.skill_update(owner,"悲歌",[to],"牌堆已空，未能判定")
		"红桃":
			var hp:int=b.hp[to]
			b._heal(to,1,owner)
			b.skill_update(owner,"悲歌",[to],"红桃，回复 1 体力" if b.hp[to]>hp else "红桃，体力已满")
		"方块":
			var drawn:int=b._draw(to,2)
			b.skill_update(owner,"悲歌",[to],"方块，摸 %d 张牌"%drawn)
		"梅花":
			if not _alive(b,source):
				b.skill_update(owner,"悲歌",[to],"梅花，伤害来源已阵亡")
				return
			var n:=mini(2,_owned(b,source).size())
			var count:=0
			for k in n:
				var card:Dictionary=await b._select(source,"drop","悲歌 · 弃置%d张牌，已弃%d张"%[n,k],_owned(b,source))
				if card.is_empty():break
				b._pay(source,card)
				count+=1
			if b.winner==-1:
				b.skill_update(owner,"悲歌",[source],"梅花，伤害来源弃 %d 张牌"%count if count else "梅花，伤害来源无牌可弃")
			await b.flush_losses()
		"黑桃":
			if _alive(b,source):
				b.skill_update(owner,"悲歌",[source],"黑桃，伤害来源失去 1 体力")
				await b.lose_hp(source)
			else:b.skill_update(owner,"悲歌",[to],"黑桃，伤害来源已阵亡")


static func _benyu(b,i:int,source:int) -> void:
	if i==source or not _alive(b,source):return
	var count:int=b.hands[source].size()
	var held:int=b.hands[i].size()
	if held<count:
		var n:=count-held
		if await b.confirm(i,"贲育 · 将手牌补至%d张，摸%d张牌？"%[held+n,n]):
			_emit(b,i,"贲育","程昱摸%d张牌"%n,[i],"补摸 %d 张，手牌补至 %d 张"%[n,count])
			var drawn:int=b._draw(i,n)
			if drawn<n:b.skill_update(i,"贲育",[i],"牌堆已空，补摸 %d 张"%drawn)
	elif held>count:
		var need:=count+1
		var want:bool=not _friend(b,i,source) and (need<=2 or b.hp[source]==1 or held-need>=2)
		var choices:Array=b.hands[i].duplicate()
		var payments:=[]
		while not choices.is_empty():
			var paid:=payments.size()
			var label:="取消发动" if paid<need else "弃置%d张"%paid
			var text:="贲育 · 至少弃%d张手牌，对%s造成1点伤害，已选%d张"%[need,b._name(source),paid]
			var card:Dictionary=await b._select(i,"pay",text,choices,label,want and paid<need,{"selected_ids":payments.map(func(c):return c.id)})
			if card.is_empty():break
			choices.erase(card)
			payments.append(card)
		if payments.size()<need or not _alive(b,i):return
		_emit(b,i,"贲育","程昱弃置%d张手牌，反击%s"%[payments.size(),b._name(source)],
			[source],"弃 %d 张，反击造成 1 点伤害"%payments.size())
		for c in payments:b._pay(i,c)
		await b.flush_losses()
		if not _alive(b,source):return
		# Skill damage must not inherit the incoming attack's physical
		# cards or its elemental type. 奸雄 can still draw its additional card.
		var old:Dictionary=b.frame
		b.frame={}
		var hit:bool=await b._damage(i,source,1,"普通")
		b.frame=old
		if not hit and b.winner==-1:
			b.skill_update(i,"贲育",[source],"弃 %d 张，反击被防止"%payments.size())


static func damaged(b,source:int,to:int,n:int,element:String) -> void:
	if not _alive(b,to):return
	if element=="火焰" and _locked(b,to,"兀突骨"):
		b.state[to].burn=b.state[to].get("burn",0)+n
		var detail:="获得%d枚燃标记，现有%d枚"%[n,b.state[to].burn]
		_emit(b,to,"燃殇",detail,[to],detail)
	for owner in b.resolution_order():
		if not _alive(b,to):return
		if owner==to and b.has_skill(to,"曹叡"):await _huituo(b,to,n)
		if owner==to and b.has_skill(to,"程昱"):await _benyu(b,to,source)
		if owner in [to,source] and source!=to and b.has_skill(owner,"界李典"):
			await _wangxi(b,owner,source if owner==to else to,n)
		if b.frame.get("name","") in b.ATTACKS and b.has_skill(owner,"蔡文姬"):
			await _beige(b,owner,source,to)


static func death(b,source:int,to:int) -> void:
	# Called after a vanguard's bounty so the killer really loses the
	# entire hand. A dead hero cannot pass has_skill's normal alive check.
	if not _alive(b,source) or not _locked(b,to,"蔡文姬"):return
	b.state[source].severed=true
	b.state[source].erase("resent")
	b.state[source].fury=false
	b.turn[source].roar=0
	b.turn[source].red=0
	b.turn[source].gained.clear()
	var n:int=b.hands[source].size()
	for card in b.hands[source].duplicate():b._pay(source,card)
	_emit(b,to,"断肠","%s失去全部武将技能，弃置%d张手牌"%[b._name(source),n],
		[source],"失去全部技能，弃 %d 张手牌"%n)
	await b.flush_losses()


static func _liegong(b,i:int,to:int) -> void:
	var no_dodge:bool=b.hands[i].size()>=b.hands[to].size()
	var bonus:bool=b.hp[i]<=b.hp[to]
	if not no_dodge and not bonus:return
	var effects:=[]
	if no_dodge:effects.append("不能出闪")
	if bonus:effects.append("受到的伤害+1")
	var detail:String=b._name(to)+"本次"+"、".join(effects)
	if not await b.confirm(i,"烈弓 · "+detail+"？",not _friend(b,i,to)):return
	_emit(b,i,"烈弓",detail,[to],"、".join(effects))
	if no_dodge:b.frame.nododge.append(to)
	if bonus:
		if not b.frame.has("liegong"):b.frame.liegong={}
		b.frame.liegong[to]=1


static func _xiangle(b,i:int,to:int) -> void:
	b.skill_cue(to,"享乐",[i],"须弃 1 张基本牌，否则杀无效")
	var basic:Array=b.hands[i].filter(func(c):return c.kind=="基本")
	var cost:Dictionary=await b._select(i,"pay","享乐 · 弃一张基本牌，否则此杀对界刘禅无效",basic,"令此杀无效",not _friend(b,i,to))
	if cost.is_empty():
		b.frame.nullified.append(to)
		b.skill_update(to,"享乐",[i],"未弃基本牌，此杀无效")
		b._log("享乐 · 此杀对界刘禅无效")
	else:
		b._pay(i,cost)
		b.skill_update(to,"享乐",[i],"已弃基本牌，此杀继续结算")
		b._log("享乐 · %s弃置%s%s"%[b._name(i),Cards.mark(cost),cost.name])
		await b.flush_losses()


static func _tianming_trade(b,i:int,follow:=false) -> bool:
	if not _alive(b,i):return false
	# Discard and draw are successive effects. An empty hand or an
	# incomplete discard does not suppress the choice to invoke Tianming.
	var owned:=_owned(b,i)
	var reason:="你是唯一体力最高的角色" if follow else "你成为【%s】的目标"%b.frame.name
	var effect:="弃两张手牌或装备，再摸两张牌"
	match owned.size():
		0:effect="无牌可弃，直接摸两张牌"
		1:effect="弃掉仅有的%s，再摸两张牌"%("装备" if b.hands[i].is_empty() else "手牌")
		2:effect="弃掉全部两张牌，再摸两张牌"
	var want:bool=b._responses(i,"闪").is_empty() or owned.size()>=4
	if not await b.confirm(i,"天命 · %s，%s？"%[reason,effect],want):return false
	var costs:=owned
	if owned.size()>2:
		costs=await b._choose_pair(i,true,"天命")
		if costs.size()!=2:return false
	var action:="摸两张牌" if costs.is_empty() else "弃置%d张牌，再摸两张牌"%costs.size()
	_emit(b,i,"天命",b._name(i)+action,[i],("跟随 · " if follow else "")+action)
	for c in costs:b._pay(i,c)
	await b.flush_losses()
	if _alive(b,i):
		var count:int=b._draw(i,2)
		if count<2:b.skill_update(i,"天命",[i],"弃 %d 张，摸 %d 张"%[costs.size(),count])
	return true


static func _tianming(b,to:int) -> void:
	if not await _tianming_trade(b,to):return
	var top:int=b.hp.max()
	if top>0 and b.hp.count(top)==1 and b.hp.find(top)!=to:
		await _tianming_trade(b,b.hp.find(top),true)


static func _kangkai(b,i:int,to:int) -> void:
	if not await b.confirm(i,"慷忾 · 摸一张牌，然后交给%s一张牌并展示？"%b._name(to),_friend(b,i,to)):return
	var drawn:int=b._draw(i,1)
	b.skill_cue(i,"慷忾",[to],"摸 %d 张，交给目标 1 张牌"%drawn)
	var pool:=_owned(b,i)
	if pool.is_empty():
		b.skill_update(i,"慷忾",[to],"牌堆已空，无牌可给")
		return
	var labels:=[]
	var scores:=[]
	for card in pool:
		labels.append(b._option_label(i,card))
		var score:int=b._value(card)
		if card in b.equipment[i]:score+=6
		if card.name=="闪" and to not in b.frame.nododge:score-=20
		if card.kind=="防具" and b._armor(to)=="":score-=10
		scores.append(score)
	var pos:int=await b._ask(i,"gift","慷忾 · 交给%s一张牌并展示"%b._name(to),labels,pool,scores.find(scores.min()))
	if not _alive(b,i) or not _alive(b,to):return
	var gift:Dictionary=pool[pos]
	if gift in b.equipment[i]:
		b._remove_zone(i,"装备",b.equipment[i].find(gift))
	else:b.take_hand(i,gift)
	b.gain(to,gift)
	var detail:="交给%s并展示%s%s"%[b._name(to),Cards.mark(gift),gift.name]
	b.skill_update(i,"慷忾",[to],"摸 %d 张，交出 %s%s"%[drawn,Cards.mark(gift),gift.name])
	b.skill_revealed.emit(i,"慷忾",detail)
	b._log("慷忾 · "+detail)
	await b.flush_losses()
	if not _alive(b,to) or gift.kind not in b.GEAR or gift not in b.hands[to]:return
	var want:bool=b._gear(to,gift.kind).is_empty() and not (gift.name=="藤甲" and b.frame.name=="火杀")
	var use:int=await b._ask(to,"skill","慷忾 · 要立即使用%s吗？"%gift.name,["立即装备","留在手中"],[],0 if want else 1)
	if use==0 and _alive(b,to):
		b.skill_update(i,"慷忾",[to],"获赠并使用【%s】"%gift.name)
		var equipped:Dictionary=b.take_hand(to,gift)
		await b._use_card(to,equipped,to,[equipped],false,false)


static func attack(b,i:int,to:int) -> void:
	if not _alive(b,to):return
	if b.has_skill(i,"界黄忠"):await _liegong(b,i,to)
	if _alive(b,i) and i!=to and _locked(b,to,"界刘禅"):await _xiangle(b,i,to)
	# A previous target can conduct lethal damage back to the attacker.
	# Tianming belongs to the surviving target and the attack is still live.
	if b.has_skill(to,"刘协"):await _tianming(b,to)
	if not _alive(b,i):return
	for owner in b.resolution_order():
		if not _alive(b,to):return
		if b.has_skill(owner,"曹昂") and b.distance(owner,to)<=1:await _kangkai(b,owner,to)


static func declare(b,i:int,c:Dictionary) -> void:
	if not b.has_skill(i,"兀突骨") or b.hp[i]>=b.round_no or c.name not in ["南蛮入侵","万箭齐发"]:return
	var want:bool=i==b.active and b.Advisor._mass(b,c.name)>0
	if await b.confirm(i,"悍勇 · 本次%s的伤害+1？"%c.name,want):
		b.frame.hanyong=true
		_emit(b,i,"悍勇",c.name+"的伤害+1",b.frame.targets,"【%s】伤害 +1"%c.name)


static func observe(b,i:int,c:Dictionary) -> void:
	if c.kind!="普通锦囊" or c.get("converted",false):return
	if b.has_skill(i,"黄月英") and await b.confirm(i,"集智 · 使用%s，摸一张牌？"%c.name):
		_emit(b,i,"集智","黄月英摸一张牌",[i],"使用【%s】，摸 1 张牌"%c.name)
		var count:int=b._draw(i,1)
		if count==0:b.skill_update(i,"集智",[i],"牌堆已空，未摸牌")


static func resolved(b,i:int) -> void:
	if not _alive(b,i) or b.phase!="出牌" or b.active!=i:return
	var turn:Dictionary=b.turn[i]
	turn.resolved=turn.get("resolved",0)+1
	# A bonus received after the second card can affect subsequent cards,
	# but it cannot retroactively draw for the card that earned the bonus.
	if turn.get("yuxu_debt",false):
		turn.yuxu_debt=false
		var c:Dictionary=await b._select(i,"drop","誉虚 · 上一次已摸牌，本次须弃置一张牌",_owned(b,i))
		if not c.is_empty():
			b._pay(i,c)
			b.skill_followup(i,"誉虚",[i],"下一张牌已结算，弃 1 张牌")
			b._log("誉虚 · %s弃置%s%s"%[b._name(i),Cards.mark(c),c.name])
			await b.flush_losses()
		elif _alive(b,i):b.skill_followup(i,"誉虚",[i],"下一张牌已结算，无牌可弃")
	elif b.has_skill(i,"许靖") or (turn.get("yuxu",false) and b.enabled(i) and not turn.silent):
		if await b.confirm(i,"誉虚 · 摸一张牌，下一张牌结算后须弃一张牌？"):
			_emit(b,i,"誉虚",b._name(i)+"摸一张牌",[i],"摸 1 张，下张结算后弃 1 张")
			if b._draw(i,1)>0:turn.yuxu_debt=true
			else:b.skill_update(i,"誉虚",[i],"牌堆已空，未摸牌")
	if turn.resolved!=2 or not _alive(b,i):return
	for j in b.resolution_order():
		if j==i or not b.has_skill(j,"许靖"):continue
		var cost:Dictionary=await b._select(j,"pay","实荐 · 弃一张牌，令%s本回合获得誉虚"%b._name(i),_owned(b,j),"不发动",_friend(b,i,j))
		if cost.is_empty():continue
		b._pay(j,cost)
		turn.yuxu=true
		_emit(b,j,"实荐",b._name(i)+"本回合获得誉虚",[i],"本回合获得【誉虚】")
		await b.flush_losses()
