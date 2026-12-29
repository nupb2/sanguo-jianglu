extends RefCounted
## Read-only tips for visible controls. Do not cache private card descriptions.
const Cards = preload("res://cards.gd")
const Warriors = preload("res://warriors.gd")
const GOLD := Color("e6c183")
const SILK := Color("f6ecd6")
const MINT := Color("9cddc8")
const CORAL := Color("ffaf91")

func _tip(title:String,body:String,hint:="",warn:=false) -> Dictionary:
	return {"title":title,"body":body,"hint":hint,"warn":warn}

func _card(c:Dictionary,hint:="",warn:=false) -> Dictionary:
	if c.get("name","") not in Cards.DATA:return {}
	if c.get("bluff",false):return _tip("蛊惑 · 声明【%s】"%c.name,"先扣置一张手牌。若有人质疑，才翻开核对牌名。每个角色回合限用一次。",hint)
	var data:Array=Cards.DATA[c.name]
	var title:String=c.name+"   "+Cards.mark(c)+"    ·    "+data[1]
	if data[3]>0:title+="    范围 %d"%data[3]
	return _tip(title,data[2],hint,warn)

func _unavailable(b,i:int,title:String) -> String:
	if title in b.ATTACKS:
		if b.attacks_left()<=0:return "本阶段攻击次数已用完"
		return "当前攻击范围内没有合法目标"
	match title:
		"闪":return "只能在受到攻击或万箭齐发时打出"
		"无懈可击":return "等待普通锦囊、延时锦囊或其他无懈可击生效前打出"
		"桃":return "你已满体力"
		"酒":return "本回合已用过酒"
		"顺手牵羊":return "没有可取牌的其他角色" if b._name(i)=="黄月英" and b.enabled(i) else "距离 1 以内没有可取牌的其他角色"
		"过河拆桥":return "没有可过河拆桥的目标"
		"乐不思蜀":return "没有可放置乐不思蜀的其他角色"
		"兵粮寸断":return "没有符合手牌数或距离条件的目标" if b.has_skill(i,"徐晃") else "距离 1 以内没有可放置兵粮寸断的角色"
		"借刀杀人":return "没有持有武器且能攻击的其他角色"
		"火攻":return "没有符合展示手牌条件的目标"
	return "当前没有合法目标"

func _hand(b,board,j:int) -> Dictionary:
	if b.winner!=-1 or board._opening_choice(b):return {}
	var i:int=board._hand_id(b)
	if not board._mine(i) or j<0 or j>=b.hands[i].size():return {}
	var c:Dictionary=b.hands[i][j]
	if board.support.active(board,b):return _card(c,"响应时，点右侧公共资源栏里亮起的牌")
	if board._responding(b):
		if b.pending.seat!=i and b.pending.context.get("hand_seat",-1)!=i:return {}
		if c.id in b.pending.context.get("selected_ids",[]):return _card(c,"已选，点击可撤回" if board.toggling_skill(b) else "已选中")
		var k:int=board.reply.option_for_card(b,c)
		if k<0:return _card(c,"不符合当前选择条件",true)
		if k in board.reserved:return _card(c,"已选，点击可撤回")
		var as_card:String=b.pending.cards[k].get("as_title","")
		return _card(c,"可用于当前选择" if as_card=="" else "可当作【%s】响应"%as_card)
	if not board._is_turn(b):return _card(c,"等待出牌或响应时机")
	if not board._playable(b,j):return _card(c,_unavailable(b,i,c.name),true)
	if c.kind in b.GEAR:
		var old:Dictionary=b._gear(i,c.kind)
		return _card(c,("确认后装备" if board.confirm_mode else "直接装备") if old.is_empty() else "将替换【%s】"%old.name)
	if c.name in b.ATTACKS:
		var only_allies:bool=b.targets(j).all(func(to):return board._mine(to))
		if only_allies:return _card(c,"只能打到友军，留意误伤",true)
		var left:int=b.attacks_left()
		var reach:="无距离限制" if b.has_skill(i,"界黄忠") or (b.turn[i].red>0 and Cards.red(c)) else "攻击范围 %d"%b.reach(i)
		return _card(c,"%s    ·    %s"%[reach,"次数不限" if left==999 else "还可攻击 %d 次"%left])
	if c.name=="兵粮寸断" and b.has_skill(i,"徐晃"):return _card(c,"目标手牌数不少于你时没有距离限制")
	if c.name=="顺手牵羊" and b._name(i)=="黄月英" and b.enabled(i):return _card(c,"奇才 · 没有距离限制")
	if c.name=="酒" and b.has_skill(i,"界董卓"):return _card(c,"酒池 · 本阶段可重复使用")
	if board.self_card(b,j):return _card(c,"确认后对自己使用" if board.confirm_mode else "点牌直接对自己使用")
	if c.name in board.GLOBALS:return _card(c,"选好结算方向后出牌" if board.selected==j else "点牌后选择结算方向")
	return _card(c,"选择目标，或重铸摸 1 张" if c.name=="铁索连环" else "选择亮起的目标")

func _skill(b,board) -> Dictionary:
	if not board._is_turn(b):return {}
	var i:int=b.active
	var title:String=b.Actives.SKILL.get(b._name(i),"")
	if title=="":return {}
	var body:=""
	for line in Warriors.DETAILS[b.heroes[i]].split("\n"):
		if line.begins_with("【"+title+"】"):body=line.substr(line.find("】")+1)
	var header:String=b._name(i)+"    ·    "+title
	if title in b.skill_options():
		var help:="可发动"
		if title=="战绝":help="将全部%d张手牌当决斗，本阶段已摸%d张"%[b.hands[i].size(),b.turn[i].get("zhanjue_drawn",0)]
		elif title=="去疾":help="需弃%d张牌，含黑色牌将失去1点体力"%(b.max_hp[i]-b.hp[i])
		elif title=="极奢":help="手牌上限  %d → %d"%[b.hand_limit(i),b.hand_limit(i)-1]
		elif title in ["密诏","明鉴"]:help="交出全部%d张手牌"%b.hands[i].size()
		return _tip(header,body,help)
	var why:="当前没有符合条件的目标或可支付的牌"
	if b.state[i].get("severed",false):why="断肠已令你失去武将技能"
	elif not b.enabled(i):why="缠怨生效，体力需大于 1"
	elif b.turn[i].silent:why="本回合非锁定技失效"
	elif not b.Actives.repeatable(b,i,title) and b.turn[i].get(title,false):why="本阶段已发动"
	elif title=="战绝":
		if b.turn[i].get("zhanjue_drawn",0)>=2:why="本阶段已因战绝摸过至少两张牌"
		else:why="需要至少一张手牌和合法决斗目标"
	elif title=="去疾":why="你尚未受伤" if b.max_hp[i]==b.hp[i] else "需要弃置%d张手牌或装备"%(b.max_hp[i]-b.hp[i])
	elif title=="火计":why="需要红色手牌和可展示手牌的角色"
	elif title=="极奢":why="本回合手牌上限已降至零"
	elif title=="攻心":why="勤学觉醒后获得" if not b.state[i].awake else "没有其他角色持有手牌"
	elif title=="蛊惑":why="本回合已发动" if b.turn[i].get("bluff",false) else "需要一张可扣置的手牌和合法声明"
	elif title=="酒池":why="需要一张黑桃手牌"
	elif title=="断粮":why="需黑色基本牌或装备牌及可放置兵粮的角色"
	elif title=="密诏":why="需一张手牌、受赠者和另一名有手牌的角色"
	elif title=="武圣":why="需要可转换的红色牌、剩余杀次数和范围内的目标"
	elif title=="龙胆":why="可将闪当杀、桃当酒或酒当桃，须符合使用条件"
	elif title=="驱虎":why="双方须有手牌，且对方当前体力须高于你"
	elif title=="青囊":why="需要一张手牌和一名受伤角色"
	elif title=="乱击":why="需要两张花色相同的手牌"
	elif title=="制衡":why="需要可以弃置的手牌或装备"
	elif title=="强袭" and b.turn[i].get("assaulted",[]).size()>=2:why="本阶段已发动两次"
	elif title=="结姻":why="需要两张手牌" if b.hands[i].size()<2 else "没有已受伤的男性角色"
	elif title=="荐言" and not b.state[i].awake:why="潜心觉醒后获得"
	elif title in ["伪溃","督粮"]:why="没有其他角色持有手牌"
	elif title=="挑衅":why="没有其他角色的攻击范围包含你"
	elif title=="明策" and b.Actives._materials(b,i,title).is_empty():why="需要装备牌或【杀】"
	elif title=="国色" and b.Actives._materials(b,i,title).is_empty():why="需要方块牌"
	elif title=="活墨" and b.Actives._materials(b,i,title).is_empty():why="需要黑色非基本牌"
	elif title in ["仁德","反间","奇策","明鉴"] and b.hands[i].is_empty():why="你没有手牌"
	return _tip(header,body,why,true)

func _unit(b,board,to:int) -> Dictionary:
	var title:String=b._name(to)+"    ·    "+board.ROLES[to%3]+"    %d/%d"%[b.hp[to],b.max_hp[to]]
	if not board._opening_choice(b):title+="    ·    手牌 %d 张"%b.hands[to].size()
	if b.hp[to]<=0:return _tip(title,"濒死" if b.dying==to else "已阵亡")
	if board._is_turn(b) and board.selected>=0:
		var i:int=b.active
		var j:int=board.selected
		if j!=board.SPEAR and j>=b.hands[i].size():return {}
		var card:String="杀" if j==board.SPEAR else b.hands[i][j].name
		var d:int=b.distance(i,to)
		var body:="【%s】  距离 %d"%[card,d]
		if card in b.ATTACKS:body+="    无距离限制" if b.has_skill(i,"界黄忠") else "    攻击范围 %d"%b.reach(i)
		if to not in board._targets(b):
			var reason:="不是此牌的合法目标"
			if not b.can_target(i,to):reason="本回合不能再对其使用牌"
			elif (card in b.ATTACKS or card=="决斗") and b.is_empty_city(to):reason="空城生效，不能成为目标"
			elif card in b.ATTACKS and d>b.reach(i):reason="超出攻击范围"
			elif card in ["兵粮寸断","乐不思蜀"] and b.judgments[to].any(func(c):return c.name==card):reason="判定区已有同名延时锦囊"
			elif card=="兵粮寸断" and d>1 and b.has_skill(i,"徐晃"):reason="距离超过 1 且对方手牌比你少"
			elif card in ["顺手牵羊","兵粮寸断"] and d>1 and not (card=="顺手牵羊" and b._name(i)=="黄月英" and b.enabled(i)):reason="此牌只看距离，须在 1 以内"
			elif card in ["顺手牵羊","过河拆桥"] and i!=to:reason="该角色的手牌、装备区和判定区均为空"
			elif card=="火攻":reason="打出火攻后，目标须有手牌可展示"
			elif card=="借刀杀人" and i!=to:reason="目标须有武器，且有能攻击的角色"
			elif card=="桃":reason="只能治疗符合条件的受伤角色"
			elif i==to and card not in ["兵粮寸断","铁索连环"]:reason="不能指定自己"
			return _tip(title,body,reason,true)
		if board.chain_first==to or board.staged==to:return _tip(title,body,"再次点击可取消选择")
		if card=="铁索连环":return _tip(title,body,"解除连环" if b.chained[to] else "加入连环")
		if card in ["火杀","雷杀","火攻"]:
			var preview:Dictionary=b.elemental_preview(j,to)
			if preview.has("blocked"):return _tip(title,body,"【%s】会挡下这次攻击"%preview.blocked,true)
			var hits:Array=preview.get("hits",[])
			if hits.size()>1:
				var friendly:bool=hits.any(func(hit):return board._mine(hit.seat))
				return _tip(title,body,"命中将传导，涉及友军" if friendly else "命中后将传导至另外 %d 人"%(hits.size()-1),friendly)
		if board._mine(to) and card in b.ATTACKS:return _tip(title,body,"这是友军，留意误伤",true)
		return _tip(title,body,"可指定为目标")
	var summary:String=b.SKILLS[b.heroes[to]]
	var marks:PackedStringArray=board.marks(b,to,true)
	if not marks.is_empty():summary+="\n"+"  ·  ".join(marks)
	if board.undo_seat("unit_%d"%to,b):return _tip(title,summary,"已选中，再点此武将撤回")
	if board._responding(b) and not board._seats(b).is_empty():
		return _tip(title,summary,"可选择" if to in board._targets(b) else "不符合本次选择条件")
	return _tip(title,summary)

func describe(b,board,key:String) -> Dictionary:
	if b==null or board==null or b.heroes.size()!=6:return {}
	if board.support.active(board,b) and is_same(board.support.prompt,b.pending) and board.support.items.has(key):
		var item:Dictionary=board.support.items[key]
		var hint:String="%s 出牌"%b._name(item.seat)
		if item.seat!=b.pending.seat:hint+="    ·    顺序在前的队友本次放弃"
		if item.card.is_empty():return _tip("奇策  ·  无懈可击","使用该角色的全部手牌。",hint)
		if item.card.name!=item.title:hint+="    ·    %s当【%s】使用"%[item.card.get("as_skill",""),item.title]
		return _card(item.card,hint)
	if key=="pass_card":return _tip("本牌不再询问无懈","本张牌后续目标不再询问，下一张牌仍可响应。")
	if key=="pass_group":
		return _tip("本次都放弃","仅放弃窗口里当前亮起的几名武将的这次响应。下次需要时仍会询问。")
	if key=="input_mode":
		return _tip("切换出牌方式","快捷模式点牌或选好目标即出牌。确认模式可以先改选，再点确认或按 Enter。两种模式弃牌都需要确认。右侧公共资源在两种模式下都点牌即出。","点击切换，下次打开时保留")
	if key=="end":return _tip("结束出牌","进入弃牌和结束阶段。无牌可出时也会等你操作。","也可按空格")
	if key=="organize":return _tip("整理手牌","按类别和牌名整理。也可以左右拖动手牌，自己安排顺序。")
	if key!="" and key==board.toggle_key(b):
		var skill:String="丈八蛇矛" if key=="spear" else b.pending.context.toggle_skill
		return _tip("取消"+skill,"再点一次、按 Esc 或右键，撤回本次选择，不支付代价。")
	if key=="skill":return _skill(b,board)
	if key=="rebel" and board._is_turn(b) and "陷嗣" in b.skill_options():
		return _tip("陷嗣    ·    移去逆","移去刘封武将牌上的两张逆，视为对其使用一张【杀】。占用出牌阶段的攻击次数。","仅两张逆时确认出杀，多于两张时可选牌")
	if key=="spear" and board._is_turn(b):return _card(b._gear(b.active,"武器"),"两张手牌当作杀")
	var parts:=key.split("_")
	if parts.size()<2 or not parts[1].is_valid_int():return {}
	var i:=parts[1].to_int()
	if i<0:return {}
	match parts[0]:
		"peek":
			if b.winner!=-1 or board._opening_choice(b) or not board._mine(i) or parts.size()!=3 or not parts[2].is_valid_int():return {}
			var index:=parts[2].to_int()
			if index<0 or index>=b.hands[i].size():return {}
			return _card(b.hands[i][index],b._name(i)+" 的手牌")
		"card":return _hand(b,board,i)
		"choice":
			if not board._responding(b) or not board._mine(b.pending.seat):return {}
			var c:Dictionary=board._option_card(b,i)
			if c.is_empty():return {}
			return _card(c,"可当作【%s】响应"%c.as_title if c.has("as_title") else "")
		"read","detail":
			if i not in b.heroes:return {}
			return _tip(b.NAMES[i]+"    ·    武将技能",Warriors.DETAILS[i])
		"unit","profile":
			if i<6:return _unit(b,board,i)
		"equip","judgment":
			if parts.size()!=3 or i>=6 or not parts[2].is_valid_int():return {}
			var j:=parts[2].to_int()
			var pile:Array=b.equipment[i] if parts[0]=="equip" else b.judgments[i]
			if j<0 or j>=pile.size():return {}
			var zone:="装备区" if parts[0]=="equip" else "第 %d 个判定"%(pile.size()-j)
			return _card(pile[j],b._name(i)+"    ·    "+zone)
	return {}

# Wrap each skill separately, using the actual Chinese font advances.
func _wrap(font:Font,s:String,width:float,px:int) -> Array[String]:
	var rows:Array[String]=[]
	for line in s.split("\n",false):
		var current:=""
		for ch in line:
			if not current.is_empty() and font.get_string_size(current+ch,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
				rows.append(current)
				current=""
			current+=ch
		if not current.is_empty():rows.append(current)
	return rows

func _layout(font:Font,tip:Dictionary,pointer:Vector2) -> Dictionary:
	var width:=450. if tip.body.length()<=70 else 590.
	var px:=18
	var extra:=67 if tip.hint=="" else 100
	var lines:=_wrap(font,tip.body,width-40,px)
	while extra+lines.size()*(px+5)>226 and px>14:
		width=638.
		px-=1
		lines=_wrap(font,tip.body,width-40,px)
	var h:float=extra+lines.size()*(px+5)
	# Keep the middle command strip and all hand/response controls accessible.
	var x:=pointer.x+22 if pointer.x<720 else pointer.x-width-22
	var y:=clampf(pointer.y-h*.5,76.,304.-h) if pointer.y<338. or h>188. else clampf(pointer.y-h*.5,376.,564.-h)
	if pointer.y>=620.:x=pointer.x-width*.5
	return {"box":Rect2(roundf(clampf(x,22.,1418.-width)),roundf(y),width,h),"lines":lines,"px":px}

func paint(ui,b,board,key:String,pointer:Vector2) -> void:
	if ui.dialog!="" or ui.passing_to>=0 or key=="" or not pointer.is_finite():return
	var tip:=describe(b,board,key)
	if tip.is_empty():return
	var layout:=_layout(ui.regular,tip,pointer)
	var box:Rect2=layout.box
	var inner:=Rect2(box.position+Vector2(19,10),Vector2(box.size.x-38,34))
	var tint:=CORAL if tip.warn else MINT
	ui.draw_rect(box.grow(4),Color("04101685"))
	ui.draw_rect(box,Color("0d2026fc"))
	ui.draw_rect(box,Color("aa9267"),false,1.)
	ui.draw_rect(Rect2(box.position,Vector2(4,box.size.y)),CORAL if tip.warn else GOLD)
	ui._word(tip.title,inner,21,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
	inner.position.y+=40
	inner.size.y=layout.px+5
	for row in layout.lines:
		ui._word(row,inner,layout.px,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
		inner.position.y+=inner.size.y
	if tip.hint!="":
		inner.position.y+=10
		ui.draw_line(Vector2(inner.position.x,inner.position.y-4),Vector2(inner.end.x,inner.position.y-4),Color("486162"))
		ui._word(tip.hint,inner,16,tint,false,HORIZONTAL_ALIGNMENT_LEFT)
