extends RefCounted
## Hidden declarations never carry the original face into the challenger prompt.
const Cards = preload("res://cards.gd")

static func can_play(b,i:int) -> bool:
	return b.has_skill(i,"界于吉") and not b.turn[i].get("bluff",false) and not b.hands[i].is_empty()

static func recommend(b,i:int)->bool:
	return can_play(b,i)

static func option(b,i:int,title:String)->Dictionary:
	var c:Dictionary=b._converted(i,title,[])
	c.id=-2-Cards.DATA.keys().find(title)
	c.bluff=true
	c.as_title=title
	c.as_skill="蛊惑"
	return c

static func _truth_cost(b,i:int,title:String)->int:
	var low:=999
	var index:=-1
	for j in b.hands[i].size():
		var c:Dictionary=b.hands[i][j]
		var score:int=b._value(c)-(50 if title==c.name else 0)
		if score<low:
			index=j
			low=score
	return index

static func _cost(b,i:int,title:String,cancel:bool)->Dictionary:
	var options:Array=b.hands[i].duplicate()
	var labels:Array=options.map(func(c):return Cards.mark(c)+c.name)
	if cancel:labels.append("取消发动")
	var k:int=await b._ask(i,"pay","蛊惑 · 扣置一张手牌，声明为【%s】"%title,labels,options,_truth_cost(b,i,title))
	return {} if k<0 or k>=options.size() or b.winner!=-1 else options[k]

static func play(b,i:int)->void:
	var names:=[]
	for name in Cards.DATA:
		if Cards.DATA[name][1] in ["基本","普通锦囊"] and not b.virtual_targets(i,name).is_empty():names.append(name)
	if names.is_empty():return
	var best:int=names.find("桃" if b.hp[i]<b.max_hp[i] else "无中生有")
	var choice:int=await b._ask(i,"skill","蛊惑 · 声明要使用的牌，再扣置一张手牌",["取消发动"]+names,[],maxi(1,best+1),{"cancel_index":0})
	if choice<=0 or b.winner!=-1:return
	var title:String=names[choice-1]
	var cost:=await _cost(b,i,title,true)
	if cost.is_empty():return
	var seats:Array=b.virtual_targets(i,title)
	if title=="火攻" and b.hands[i].size()==1:seats.erase(i)
	if seats.is_empty():return
	var to:int=i
	if seats!=[i]:
		to=await b.Actives._select_seat(b,i,"蛊惑 · 为【%s】选择目标"%title,seats)
		if to<0:return
	var direct:Dictionary=await b.Tactics.prepare_conversion(b,i,title,to,"蛊惑")
	if direct.get("cancelled",false) or b.winner!=-1:return
	b.finish_skill_selection()
	var paid:=await _declare(b,i,title,cost,to,b.Tactics.conversion_targets(b,i,to,title,direct))
	if not paid.is_empty():
		await b.virtual_play(i,title,[paid],to,false,false,true,direct)

static func response(b,i:int,title:String,target:int=-1)->Dictionary:
	if not can_play(b,i):return {}
	var cost:=await _cost(b,i,title,false)
	if cost.is_empty():return {}
	return await _declare(b,i,title,cost,-1,[target if target>=0 else i])

static func _declare(b,i:int,title:String,card:Dictionary,to:int,targets:Array)->Dictionary:
	b.turn[i].bluff=true
	var paid:Dictionary=b.take_hand(i,card)
	if paid.is_empty():return {}
	b.skill_cue(i,"蛊惑",targets,"扣牌声明【%s】"%title)
	var line:="界于吉声明【%s】"%title
	if to>=0 and to!=i:line+="，目标为"+b._name(to)
	b._log("蛊惑 · "+line)
	for who in b.resolution_order():
		if who==i or b.hp[who]<=0 or b.state[who].get("resent",false):continue
		# Choose using the public declaration only. The sealed card is never
		# supplied to the AI or another player's response strip.
		var suspect:bool=b._team(i)!=b._team(who) and b.hp[who]>1 and b._rng.randi_range(0,2)==0
		var pick:int=await b._ask(who,"challenge",line+"，是否质疑？",["质疑","不质疑"],[],0 if suspect else 1)
		if b.winner!=-1:break
		if pick!=0:continue
		var truth:bool=paid.name==title
		var detail:="%s质疑，亮出%s%s · %s"%[b._name(who),Cards.mark(paid),paid.name,"为真" if truth else "为假"]
		b._log("蛊惑 · "+detail)
		b.skill_revealed.emit(i,"蛊惑",detail)
		if not truth:
			b.bin_card(paid)
			b.skill_update(i,"蛊惑",[who],"质疑成功，牌作废并摸 %d 张"%b._draw(who,1))
			return {}
		var drop:Dictionary=await b._select(who,"pay","质疑失败 · 弃置一张牌或失去1点体力，随后获得缠怨",b.hands[who]+b.equipment[who],"失去1点体力")
		if b.winner!=-1:break
		b.skill_update(i,"蛊惑",[who],"质疑失败，"+("失去 1 点体力" if drop.is_empty() else "弃置 1 张牌"))
		if drop.is_empty():await b.lose_hp(who)
		else:
			b._pay(who,drop)
			await b.flush_losses()
		if b.hp[who]>0:
			b.state[who].resent=true
			b.skill_cue(who,"缠怨",[who],"无法再质疑，其他技能失效" if b.hp[who]<=1 else "获得缠怨，无法再质疑")
			b._log("%s获得缠怨，无法再质疑"%b._name(who))
		break
	if b.winner!=-1:
		b.bin_card(paid)
		return {}
	return paid

# Only 设伏 shares a record between attack variants. Never rewrite the
# actual card name used by damage, conversions, logs or 蛊惑.
static func ambush_name(b,title:String)->String:
	return "杀" if title in b.ATTACKS else title

static func ambush(b,i:int,title:String)->bool:
	var record:=ambush_name(b,title)
	for owner in b.resolution_order():
		if owner==i or owner==b.active or not b.has_skill(owner,"程昱"):continue
		var records:Dictionary=b.state[owner].get("ambush",{})
		if not records.has(record):continue
		var k:int=b.piles[owner].find_custom(func(c):return c.id==records[record])
		if k<0:continue
		if not await b.confirm(owner,"设伏 · 移去【%s】伏兵，令%s使用的【%s】无效？"%[record,b._name(i),title],b._team(i)!=b._team(owner)):continue
		records.erase(record)
		b.bin_card(b.piles[owner].pop_at(k))
		b.skill_cue(owner,"设伏",[i],"移去伏兵，令【%s】无效"%title)
		b._log("设伏 · %s使用的【%s】无效"%[b._name(i),title])
		return true
	return false

static func shenduan(b,i:int,c:Dictionary)->void:
	if not b.has_skill(i,"韩浩史涣") or c not in b.discard:return
	var seats:Array=b._order(i).filter(func(j):return j!=i and b.can_target(i,j) and not b.judgments[j].any(func(f):return f.name=="兵粮寸断"))
	var best:int=-1
	for j in seats:
		if b._team(i)!=b._team(j):best=j
	var to:int=await b.choose(i,"慎断 · 将弃置的%s%s当【兵粮寸断】使用，无距离限制"%[Cards.mark(c),c.name],seats,best,true)
	if to<0 or c not in b.discard:return
	b.discard.erase(c)
	b.skill_cue(i,"慎断",[to],"弃置的黑色基本牌当【兵粮寸断】")
	await b.virtual_play(i,"兵粮寸断",[c],to,true,false,false)
