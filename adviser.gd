extends RefCounted
## Choose one legal action at a time. Re-evaluate after every resolution.
## For opponents we use only the public hand count, not their cards or deck order.
const Cards = preload("res://cards.gd")
const HITS = ["杀","火杀","雷杀"]

static func best(b) -> Dictionary:
	var answer:={"action":"end"}
	var high:=0.0
	var me:int=b.active
	if me<0 or b.winner!=-1 or not b.pending.is_empty():return answer
	var hand:Array=b.hands[me]
	var hits:=_attacks(hand)
	for j in hand.size():
		var c:Dictionary=hand[j]
		for to in b.targets(j):
			var value:=_score(b,c,to,hits)
			if value>high:
				high=value
				answer={"action":"play","j":j,"to":to}
		if c.name=="铁索连环" and b.can_recast(j) and high<3.5:
			high=3.5
			answer={"action":"recast","j":j}
	var spear:Array=b.spear_targets()
	if not spear.is_empty():
		# Mirror the two least valuable choices selected by the payment prompt.
		var pool:=hand.duplicate()
		var costs:Array=pool.map(func(c):return b._value(c))
		var lo:int=costs.find(costs.min())
		var first:Dictionary=pool.pop_at(lo)
		costs.remove_at(lo)
		var second:Dictionary=pool[costs.find(costs.min())]
		var penalty:float=2.+0.5*(b._value(first)+b._value(second))
		var blade:={"name":"杀","suit":"黑桃" if not Cards.red(first) and not Cards.red(second) else ""}
		for to in spear:
			var value:=_strike(b,blade,to)-penalty
			if value>high:
				high=value
				answer={"action":"spear","to":to}
	return answer

static func _attacks(hand:Array) -> int:
	var n:=0
	for c in hand:
		if c.name in HITS:n+=1
	return n

static func _friend(b,i:int) -> bool:
	return b._team(i)==b._team(b.active)

static func _armor(b,i:int) -> String:
	return b._gear(i,"防具").get("name","")

static func _weapon(b,i:int) -> String:
	return b._gear(i,"武器").get("name","")

# A lethal hit on a commander is decisive. A point on a vanguard is worth
# less unless it wins the kill bonus and removes a future enemy action.
static func _harm(b,i:int,n:int) -> float:
	var chief:=i in [1,4]
	var points:float=(15 if chief else 9)*mini(n,b.hp[i])
	if b.hp[i]<=n:points+=125 if chief else 19
	elif b.hp[i]==n+1:points+=4
	return -points if _friend(b,i) else points

static func _element(b,to:int,power:int,fire:bool,ignore:bool=false) -> float:
	var element:="火焰" if fire else "雷电"
	var result:=0.
	for hit in b.damage_path(to,power,element,ignore):
		result+=_harm(b,hit.seat,hit.amount)
	return result

static func _hit_value(b,source:int,to:int,title:String,action_no:int) -> float:
	var weapon:=_weapon(b,source)
	var pierce:=weapon=="青釭剑"
	var power:int=b.attack_power(source,title,action_no)
	if weapon=="古锭刀" and b.hands[to].is_empty():power+=1
	if title=="杀":
		if not pierce and _armor(b,to)=="藤甲":return 0.
		return _harm(b,to,b.damage_after_armor(to,power,"普通",pierce))
	return _element(b,to,power,title=="火杀",pierce)

static func prefer_fire(b,source:int,to:int,action_no:int) -> bool:
	# The weapon's owner may be on the opposing side during 借刀杀人.
	var fire:=_hit_value(b,source,to,"火杀",action_no)
	var blade:=_hit_value(b,source,to,"杀",action_no)
	return fire>blade if _friend(b,source) else fire<blade

static func _strike(b,c:Dictionary,to:int) -> float:
	if _friend(b,to):return -1
	var weapon:=_weapon(b,b.active)
	var armor:="" if weapon=="青釭剑" else _armor(b,to)
	if armor=="仁王盾" and b.suit(b.active,c) in ["黑桃","梅花"]:return -1
	var size:int=b.hands[to].size()
	var value:=_hit_value(b,b.active,to,c.name,b._actions+1)
	if c.name=="杀" and weapon=="朱雀羽扇":
		value=maxf(value,_hit_value(b,b.active,to,"火杀",b._actions+1))
	if value<=0:return value
	var chance:=maxf(.38,1.-.13*size)
	if armor=="八卦阵":chance*=.5
	if weapon=="贯石斧" and b.hands[b.active].size()>=3:chance=maxf(chance,.85)
	if weapon=="方天画戟" and b.hands[b.active].size()==1:value+=6
	return 3.+chance*value

static func _mass(b,title:String) -> float:
	var value:=0.
	for i in b._order(b.active):
		var ally:=_friend(b,i)
		var count:int=b.hands[i].size()
		if title=="桃园结义":
			if b.hp[i]<b.max_hp[i]:
				var benefit:=16. if i in [1,4] else 8.
				if b.hp[i]==1:benefit*=1.5
				value+=benefit if ally else -benefit
		elif title=="五谷丰登":
			var worth:=5. if count<3 else 3.
			value+=worth if ally else -worth
		elif i!=b.active and _armor(b,i)!="藤甲":
			var risk:=_harm(b,i,1)
			if ally:
				var can:bool=not b._responses(i,"闪" if title=="万箭齐发" else "杀").is_empty()
				if title=="南蛮入侵" and _attacks(b.hands[i])>0:can=true
				if can:risk=-3.
			else:
				risk*=maxf(.28,1.-(.13 if title=="万箭齐发" else .20)*count)
			if title=="万箭齐发" and _armor(b,i)=="八卦阵":risk*=.5
			value+=risk
	return value+(4. if title=="五谷丰登" else 0.)

static func _equipment(b,c:Dictionary,hits:int) -> float:
	var me:int=b.active
	var old:Dictionary=b._gear(me,c.kind)
	var chief:=me in [1,4]
	var enemy:=4 if me<3 else 1
	var distance:int=b.distance(me,enemy)
	if c.kind=="防具":
		if old.get("name","")=="白银狮子" and b.hp[me]<b.max_hp[me]:return 21.
		if not old.is_empty():return -1.
		return 16. if chief else 11.
	if c.kind=="武器":
		var in_use:=_weapon(b,me)
		if in_use==c.name:return -1.
		if c.name=="诸葛连弩" and (hits>=2 or (hits>0 and b.attacks_left()==0)):
			for i in b._order(me):
				if not _friend(b,i) and b.distance(me,i)==1:return 27.
		if in_use=="诸葛连弩" and hits>=2:return -1.
		if c.reach>=distance and b.reach(me)<distance:
			return 21. if hits>0 else 10.
		if not old.is_empty():return 2. if c.reach>old.reach else -1.
		return 9.+c.reach*.5
	if not old.is_empty():return -1.
	if c.kind=="防御坐骑":return 14. if chief else 9.
	return 18. if distance==b.reach(me)+1 and hits>0 else 7.

static func _score(b,c:Dictionary,to:int,hits:int) -> float:
	var me:int=b.active
	var mine:Array=b.hands[me]
	var ally:=_friend(b,to)
	var chief:=to in [1,4]
	var count:int=b.hands[to].size()
	if c.name in HITS:return _strike(b,c,to)
	if c.kind in ["武器","防具","防御坐骑","进攻坐骑"]:return _equipment(b,c,hits)
	match c.name:
		"桃":
			if not ally:return -1
			return (21 if chief else 10)+(14 if b.hp[to]==1 else 0)
		"酒":
			if b.boosted or b.attacks_left()==0:return -1
			for j in mine.size():
				if mine[j].name not in HITS:continue
				for i in b.targets(j):
					if _strike(b,mine[j],i)>0 and _armor(b,i)!="白银狮子" and b.hp[i]>1:return 19.
		"南蛮入侵","万箭齐发","桃园结义","五谷丰登":
			return _mass(b,c.name)
		"无中生有":
			var friends:=0
			var seats:Array=b._order(me)
			for i in seats:
				if _friend(b,i):friends+=1
			return 12.+(5 if friends*2<seats.size() else 0)
		"顺手牵羊","过河拆桥":
			var bonus:=4. if c.name=="顺手牵羊" else 0.
			if ally:
				if not b.judgments[to].is_empty():return 17.+bonus
				if _armor(b,to)=="白银狮子" and b.hp[to]<b.max_hp[to]:return 9.+bonus
				return -1
			var worthwhile:bool=b.equipment[to].any(func(e):return e.name!="白银狮子" or b.hp[to]>=b.max_hp[to])
			if not worthwhile and count==0:return -1
			return (11. if worthwhile else 6.)+bonus+(3 if chief else 0)
		"铁索连环":
			if ally:return (10. if chief else 6.) if b.chained[to] else -1.
			if b.chained[to]:return -1
			var sparks:bool=mine.any(func(x):return x.name in ["火杀","雷杀","火攻"])
			return (11. if sparks else 2.)+(2 if chief else 0)
		"借刀杀人":
			for i in b._order(me):
				if i!=to and not _friend(b,i) and b.distance(to,i)<=b.reach(to):
					if not ally:return 13.
					if _attacks(b.hands[to])>0:return 8.
		"决斗":
			if ally:return -1
			if count>0 and hits==0 and b.hp[me]<=1:return -1
			return _harm(b,to,1)*clampf(1.+.18*hits-.19*count,.15,1.)-(5 if hits==0 and count>1 else 0)
		"火攻":
			if ally:return -1
			var suits:Dictionary={}
			for other in mine:
				if other.id!=c.id:suits[b.suit(b.active,other)]=true
			return _element(b,to,1,true)*.25*suits.size()-2.
		"乐不思蜀","兵粮寸断":
			if ally:return -1
			return (12. if c.name=="乐不思蜀" else 8.)+(3 if chief else 0)
	return -1
