extends RefCounted
## Map each option to its physical card, portrait, or a single action.
## Preserve the original indices so resolution never depends on display order.
const Cards = preload("res://cards.gd")
const Hand=preload("res://hand_layout.gd")
const LEFT:=Hand.LEFT
const RIGHT:=Hand.RIGHT
const TITLES := {
	"challenge":"是否质疑", "pindian":"拼点选牌",
	"attack":"打出【杀】", "dodge":"打出【闪】", "rescue":"濒死救援", "counter":"是否用无懈",
	"discard":"选择弃牌", "skill_drop":"选择弃牌", "drop":"选择弃牌", "person":"选择角色",
	"share":"分配牌", "gift":"交出手牌", "pay":"选择支付的牌", "borrow":"指定攻击目标",
	"halberd":"追加目标", "chain":"选择第二人", "direction":"选择方向", "show":"展示手牌",
	"ignite":"选择同花色牌", "harvest":"选择五谷丰登牌", "replace":"替换判定牌", "zone":"选择区域牌",
	"relay":"传出牌", "store":"选择引兵牌", "cache":"移去引兵牌", "arrange":"调整牌序",
	"inspect":"查看牌面",
}
const ACTIONS := {
	"pindian":"用于拼点",
	"attack":"打出", "dodge":"闪", "counter":"无懈可击", "rescue":"救援", "discard":"弃置",
	"drop":"弃置", "skill_drop":"弃置", "gift":"交给角色", "share":"分配", "show":"公开展示",
	"pay":"支付", "replace":"改判",
	"store":"置于武将牌", "cache":"移去", "harvest":"获得", "relay":"传出",
	"ignite":"弃牌火攻", "scent":"弃牌天香", "ride":"弃牌", "bow":"弃置坐骑",
}

# Show recent costs for skills that remove cards one at a time.
var _trail_prompt:Dictionary = {}
var _trail:Array[String] = []


# Remove the pinned pass and the in-place skill toggle before paging,
# including cancellations stored at index zero (蛊惑).
func visible_indices(p:Dictionary) -> Array:
	var opts:=range(p.labels.size())
	opts.erase(p.context.get("pass_index",-1))
	opts.erase(p.context.get("cancel_index",-1))
	return opts


func _page_count(board,p:Dictionary) -> int:
	if p.kind=="arrange":return 1
	return board._pages(visible_indices(p).size(),board.CHOICE_SIZE)


func option_for_card(b,card:Dictionary) -> int:
	var id:int=card.get("id",-1)
	if id<0 or b.pending.is_empty():return -1
	var options:Array=b.pending.cards
	for k in mini(options.size(), b.pending.labels.size()):
		if options[k] is Dictionary and options[k].get("id",-1)==id:return k
	return -1


func can_skip_card(b) -> bool:
	return b.pending.get("kind","")=="counter" and b.pending.context.get("title","") in ["万箭齐发","南蛮入侵","五谷丰登","桃园结义","铁索连环"] and b.frame.get("targets",[]).size()>1


func fly(board,b,choice:int) -> void:
	if board.motion==null or b.pending.kind not in ["attack","dodge"]:return
	var c:Dictionary=board._option_card(b,choice)
	if c.is_empty():return
	var id:int=c.get("id",-1)
	if board.motion.seen.has(id):
		board.motion.play_from(c.get("as_title",c.name),b.pending.seat,board.motion.seen[id])


func handle(board,key:String,b) -> bool:
	if not board._responding(b):return false
	var prompt:Dictionary=b.pending
	if key=="pass_card" and can_skip_card(b):
		if not b.frame.has("pass_counters"):b.frame.pass_counters=[]
		if board.viewer not in b.frame.pass_counters:b.frame.pass_counters.append(board.viewer)
		key="choice_%d"%prompt.context.pass_index
	if key in ["choices_prev","choices_next"]:
		var total:=_page_count(board,prompt)
		board._choice_page=clampi(board._choice_page+(1 if key=="choices_next" else -1),0,total-1)
		return true
	var choice:=-1
	if key.begins_with("choice_") and key.trim_prefix("choice_").is_valid_int():
		choice=key.trim_prefix("choice_").to_int()
	elif key.begins_with("card_") and key.trim_prefix("card_").is_valid_int():
		var idx:=key.trim_prefix("card_").to_int()
		var hand:Array=b.hands[board._hand_id(b)]
		if 0<=idx and idx<hand.size() and not board._opening_choice(b):
			choice=option_for_card(b,hand[idx])
	if choice<0 or choice>=prompt.labels.size():return false
	var card:Dictionary=board._option_card(b,choice)
	if board.stage_reply(b,choice):return true
	fly(board,b,choice)
	board._choice_page=0
	board._clear_pick()
	if not b.respond(choice):return false
	if not is_same(prompt,_trail_prompt):_trail.clear()
	_trail_prompt={}
	if not card.is_empty() and prompt.kind in ["skill_drop","store","arrange"] and b.pending.get("seat",-1)==prompt.seat and b.pending.kind==prompt.kind:
		_trail.append(Cards.mark(card)+card.name)
		_trail_prompt=b.pending
	else:_trail.clear()
	board._sync(b)
	return true


func _fit(ui,s:String,width:float,px:int) -> int:
	while px>14 and ui.regular.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:px-=1
	return px


func _title(board,ui,b,pages:int,pass_id:int,buttons:Array=[],zones:=false) -> void:
	var p:Dictionary=b.pending
	var ctx:Dictionary=p.context
	var seat:int=board._hand_id(b)
	var name:String=b._name(seat)
	var title:String=TITLES.get(p.kind,"请选择")
	if board.toggling_skill(b) and p.kind in ["pay","gift","cache"]:title=ctx.toggle_skill+"选牌"
	if p.kind=="ignite":title="火攻" if pass_id==0 else "弃一张"+ctx.suit
	if p.kind=="inspect" and p.labels.back()!="看完了":title="选择弃牌"
	if ctx.has("hand_seat") or (p.kind in ["skill","mirage"] and p.cards.is_empty() and not buttons.is_empty()):
		title="手牌 %d 张"%b.hands[seat].size()
	board._text(ui,name+"  ·  "+title,Rect2(LEFT,616,248,39),21,board.GOLD,true)
	var end:=RIGHT
	for index in range(buttons.size()-1,-1,-1):
		var k:int=buttons[index]
		var caption:String=p.labels[k]
		var w:=clampf(caption.length()*17.+32.,106.,205. if buttons.size()==1 else 166.)
		end-=w+8.
		ui._press("choice_%d"%k,caption,Rect2(end+8.,619,w,35),caption=="发动" or caption.begins_with("赠出") or (board.toggling_skill(b) and buttons.size()==1),_fit(ui,caption,w-12.,17))
	if pages>1:
		end-=193.
		board._pages_nav(ui,"choices",RIGHT-181.,619,board._choice_page,pages)
	if pass_id>=0:
		end-=140.
		var secs:=maxi(0,ceili(ui.reply_seconds))
		var tint:Color=board.VERMILION if secs<=5 else board.GOLD
		ui._word("%d 秒"%secs,Rect2(end,617,68,38),18,tint)
		ui._word("后继续" if p.kind=="ignite" and pass_id==0 else "后放弃",Rect2(end+68,617,68,38),16,board.SOFT)
	if p.kind=="arrange":
		for option in ["quick_bottom","quick_top"]:
			var idx:int=ctx.get(option,-1)
			if idx<0:continue
			end-=132.
			ui._press("choice_%d"%idx,p.labels[idx],Rect2(end+8,618,124,36),false,16)
	if can_skip_card(b):
		end-=187.
		ui._press("pass_card","本牌不再询问无懈",Rect2(end+2,618,180,36),false,16)
	var info:=""
	var accent:Color=board.SOFT
	if p.kind=="counter":
		var state:="尚未用无懈" if ctx.depth==0 else "已用无懈 %d 次"%ctx.depth
		info="仅影响%s  ·  %s  ·  当前%s"%[b._name(ctx.target),state,"生效" if ctx.depth%2==0 else "失效"]
		if end<930.:info="%s · 无懈 %d 次"%[b._name(ctx.target),ctx.depth]
	elif is_same(p,_trail_prompt) and not _trail.is_empty():
		var prefix:String={"arrange":"已放","store":"已藏"}.get(p.kind,"已弃")
		info="%s %d 张   %s"%[prefix,_trail.size(),"  ".join(_trail.slice(maxi(0,_trail.size()-3)))]
		accent=board.GOLD
	elif p.kind=="direction":
		info="点方向出牌，再点原技能可取消" if board.toggling_skill(b) else "选择上方的结算方向"
	elif board.toggling_skill(b):
		if p.kind=="cache" and not ctx.get("selected_ids",[]).is_empty():
			ui._press("undo_cache","撤回第一张逆",Rect2(LEFT+250.,619,146,35),false,16)
		elif not ctx.get("selected_ids",[]).is_empty():
			info="已选 %d 张  ·  再点选中的牌可撤回"%ctx.selected_ids.size()
		elif not ctx.get("selected_seats",[]).is_empty():
			info="再点选中的武将可撤回"
		else:
			info="再点「%s」取消发动"%ctx.toggle_skill
		accent=board.GOLD
	elif not ctx.get("selected_ids",[]).is_empty():
		info="已选 %d 张  ·  继续点选亮起的牌"%ctx.selected_ids.size()
		accent=board.GOLD
	elif not ctx.get("seats",[]).is_empty():
		info="点场上亮起的武将"
	elif ctx.has("hand_seat"):
		info="点选手牌或场上亮起的牌" if zones else "直接点选一张手牌"
	elif p.kind=="ignite":
		if pass_id==0:info="点「继续」或按空格"
		elif board.confirm_mode:info="选中亮牌后确认，或放弃火攻"
		else:info="点亮起的牌弃置，或放弃火攻"
	elif pass_id==0 and p.kind in ["attack","dodge"]:
		info="可点「放弃」或按空格"
	elif zones and p.kind=="pay":
		info="点手牌或亮起的装备"
	elif pass_id>=0:
		info="选牌后确认响应" if board.confirm_mode else "点亮起的牌立即响应"
	elif p.kind=="inspect" and p.labels.back()=="看完了":
		info="查看完毕后点「看完了」继续"
	elif p.kind in ["pay","discard","gift","show","skill_drop"]:
		info="再次点击可撤回，选好后按 Enter 确认" if p.kind=="discard" else "点牌即可选择"
	if info!="":
		var width:=end-(LEFT+256.)
		if width>110:
			while info.length()>3 and ui.regular.get_string_size(info,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x>width-18:
				info=info.trim_suffix("…").left(-1)+"…"
			board._text(ui,info,Rect2(LEFT+256.,617,width,38),_fit(ui,info,width,17),accent)


func _action(kind:String,c:Dictionary,label:String) -> String:
	if c.has("as_title"):return "当"+c.as_title
	if "→" in label:return "当"+label.get_slice("→",1).strip_edges()
	if kind=="zone":
		return label.get_slice("·",0).strip_edges()+"区"
	if kind=="inspect" and label.begins_with("弃"):return "弃置"
	if kind=="skill" and label.begins_with("弃"):return "弃置"
	if kind=="skill":return label.replace(Cards.mark(c),"").strip_edges()
	return ACTIONS.get(kind,Cards.brief(c.name))


func _choice_card(board,ui,b,k:int,c:Dictionary,key:String,rect:Rect2) -> void:
	var tint:Color=board._tint(c)
	var hot:bool=ui.over==key or k in board.reserved
	var r:=rect
	if hot:r.position.y-=4
	ui.areas[key]=rect.merge(r)
	ui.draw_rect(r.grow(2),board.GOLD if hot else board.EDGE,false,2 if hot else 1)
	ui._fade(r,Color("fff6df") if hot else Color("f6ebd0"),Color("dfcda5"))
	ui.draw_rect(r.grow(-4),Color(tint,.45),false,1)
	var center:=r.get_center()
	var small:=r.size.x<132.
	ui._word(Cards.mark(c),Rect2(center.x-59 if not small else r.position.x+3,r.position.y+3,r.size.x-6 if small else 50.,20 if small else 36),16 if small else 18,board.RED_SUIT if Cards.red(c) else board.BLACK_SUIT)
	ui._word(c.name,Rect2(r.position.x+3 if small else center.x-9,r.position.y+23 if small else r.position.y+4,r.size.x-6 if small else 71.,25 if small else 36),19 if small else 22,tint,true)
	var caption:=_action(b.pending.kind,c,b.pending.labels[k])
	if b.pending.kind=="counter":caption=("取消" if b.pending.context.depth%2==0 else "恢复")+b.pending.context.title+"效果"
	elif b.pending.kind=="rescue" and not c.has("as_title"):caption="回复 1 点体力"
	elif b.pending.kind=="dodge" and not c.has("as_title"):caption="打出【闪】"
	elif b.pending.kind=="attack" and not c.has("as_title"):caption="打出【杀】"
	if c.get("bluff",false):caption="蛊惑 · 扣牌"
	if c in b.equipment[b.pending.seat] or c.get("from_gear",false):caption="装备 · "+caption
	ui._word(caption,Rect2(r.position.x+5,r.position.y+46 if small else r.position.y+39,r.size.x-10,25 if small else 31),_fit(ui,caption,r.size.x-12,16),tint)


func _strip(board,ui,b,pass_id:int,extras:Array=[]) -> void:
	var p:Dictionary=b.pending
	var first:int=board._choice_page*board.CHOICE_SIZE
	var opts:Array=visible_indices(p).slice(first,first+board.CHOICE_SIZE) if extras.is_empty() else extras.duplicate()
	if p.kind=="arrange":
		opts.erase(p.context.get("quick_top",-1))
		opts.erase(p.context.get("quick_bottom",-1))
	var end:=RIGHT
	if pass_id>=0:
		opts.erase(pass_id)

	if opts.is_empty():return
	var gap:=8.
	var max_width:=255. if pass_id>=0 else 358.
	var width:=minf(max_width,(end-LEFT+gap)/opts.size()-gap)
	var x:=LEFT
	for k in opts:
		var key:="choice_%d"%k
		var r:=Rect2(x,663,width,76)
		var card:Dictionary=board._option_card(b,k)
		if not card.is_empty():
			_choice_card(board,ui,b,k,card,key,r)
		else:
			var label:String=p.labels[k]
			var primary:bool=k in board.reserved or label in ["发动","确认","看完了"] or label.begins_with("赠出")
			var size:=_fit(ui,label,width-13,21)
			if " · " in label and ui.regular.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>width-13:
				ui._press(key,"",r)
				if k in board.reserved:ui.draw_rect(r.grow(2),board.GOLD,false,2)
				ui._word(label.get_slice(" · ",0),Rect2(x,r.position.y+4,width,33),19,board.GOLD,true)
				ui._word(label.get_slice(" · ",1),Rect2(x,r.position.y+36,width,33),16,board.SILK)
			else:ui._press(key,label,r,primary,size)
		x+=width+gap


func _hand(board,ui,b) -> void:
	var p:Dictionary=b.pending
	var hand:Array=b.hands[p.seat]
	var title:="%s 的手牌    %d 张"%[b._name(p.seat),hand.size()]
	board._text(ui,title,Rect2(LEFT,745,290,31),18,board.SOFT)
	var positions:Array=board.layout.indices(b,p.seat)
	var slots:Array[Rect2]=board.layout.grid(hand.size(),Rect2(LEFT,784,RIGHT-LEFT,95))
	for n in positions.size():
		var j:int=positions[n]
		var k:=option_for_card(b,hand[j])
		var action:="" if k<0 else _action(p.kind,p.cards[k],p.labels[k])
		board._card(ui,b,p.seat,j,slots[n],true,k,action)


func hand_action(p:Dictionary,k:int) -> String:
	if p.context.has("hand_seat"):return p.context.get("hand_action","弃置")
	if p.context.has("toggle_skill") and p.kind=="pay":return "用于"+p.context.toggle_skill
	if p.kind=="counter":return "恢复效果" if p.context.depth%2 else "打出无懈可击"
	return _action(p.kind,p.cards[k],p.labels[k])


# A portrait is the target button. A cost in hand or on the table is
# selected where it already sits. Only non-card actions need buttons.
func _inline(board,ui,b,pass_id:int) -> bool:
	var p:Dictionary=b.pending
	var seats:Array=board._seats(b)
	if seats.is_empty() and not p.context.has("hand_seat") and p.kind not in [
		"mirage","pindian","attack","dodge","rescue","counter","discard","drop","skill_drop",
		"pay","show","gift","scent","ignite","ride","store","replace","skill","share"
	]:return false
	var owner:int=board._hand_id(b)
	var hand_ids:={}
	for c in b.hands[owner]:hand_ids[c.id]=true
	var options:={}
	var buttons:=[]
	var external:=[]
	var zones:=false
	for k in p.labels.size():
		if k==pass_id or k==p.context.get("cancel_index",-1) or (k<seats.size() and seats[k]>=0):continue
		var c:Dictionary=board._option_card(b,k)
		if c.is_empty():
			buttons.append(k)
			continue
		var id:int=c.get("id",-1)
		if hand_ids.has(id) and not options.has(id):
			options[id]=k
		elif board._zone_cards.keys().any(func(key):return board.zone_choice(key,b)==k):
			zones=true
		else:
			external.append(k)
	if not external.is_empty() or buttons.size()>2 or buttons.any(func(k):return p.labels[k].length()>10):
		# External cards or multiple conversions of a card get their own controls.
		# Never repeat the already selectable hand cards in that strip.
		var extras:Array=external+buttons
		if options.is_empty() or extras.size()>board.CHOICE_SIZE:return false
		extras.sort()
		_title(board,ui,b,1,pass_id)
		_strip(board,ui,b,pass_id,extras)
		_hand(board,ui,b)
		return true
	_title(board,ui,b,1,pass_id,buttons,zones)
	var choosing_cards:bool=not options.is_empty() or pass_id>=0 or zones or (board.toggling_skill(b) and not p.context.get("selected_ids",[]).is_empty())
	board.hand_faces(ui,b,owner,choosing_cards,options)
	return true


func paint(board,ui,b) -> void:
	if not board._responding(b) or board._opening_choice(b):return
	var pages:=_page_count(board,b.pending)
	board._choice_page=clampi(board._choice_page,0,pages-1)
	var pass_id:int=b.pending.context.get("pass_index",-1)
	if b.pending.kind=="direction":
		_title(board,ui,b,1,pass_id)
		board.hand_faces(ui,b,board._hand_id(b),true)
		return
	if _inline(board,ui,b,pass_id):return
	_title(board,ui,b,pages,pass_id)
	_strip(board,ui,b,pass_id)
	_hand(board,ui,b)
