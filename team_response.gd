extends RefCounted
## Fixed team tray. Idle stock is drawn from our hands; buttons only
## come from the current, ordered list of legal responses.
const Cards=preload("res://cards.gd")
const BOX:=Rect2(1096,622,318,264)
const PEACH:=Color("ffac94")
const COUNTER:=Color("afcffd")
const QUIET:=Color("819591")
const LEFT:=1216.
const RIGHT:=1406.
const GAP:=7.
var prompt:Dictionary={}
var _viewer:=-1
var items:Dictionary={}
var origins:Dictionary={}


func active(board,b) -> bool:
	return board._responding(b) and b.pending.kind in ["counter","rescue"]


func sync(board,b) -> void:
	if _viewer==board.viewer and is_same(prompt,b.pending):return
	_viewer=board.viewer
	prompt=b.pending
	items.clear()
	origins.clear()
	if not active(board,b):return
	for item in b.team_choices(board.viewer):
		var key:="choice_%d"%item.choice if item.seat==prompt.seat else "aid_%d_%d"%[item.seat,item.choice]
		items[key]=item


func actor(b) -> int:
	return int(b.pending.seat)


func order() -> Array:
	var seats:=[]
	for item in items.values():
		if not seats.has(item.seat):seats.append(item.seat)
	return seats


func multiple() -> bool:
	return order().size()>1


func _entries(seat:int) -> Array:
	return items.keys().filter(func(k):return items[k].seat==seat)


func _submit(board,b,item:Dictionary,from:Rect2) -> void:
	if not active(board,b) or not is_same(prompt,b.pending):return
	if not b.respond_team(board.viewer,item.seat,item.choice):return
	if board.motion!=null and from.has_area() and not item.card.get("bluff",false):
		board.motion.play_from(item.title,item.seat,from)
	board._clear_pick()
	board._sync(b)


func handle(board,b,key:String) -> bool:
	if _viewer!=board.viewer or not active(board,b) or not is_same(prompt,b.pending):return false
	if key=="pass_group" and multiple():
		for seat in order():
			if not active(board,b) or b.pending.kind!=prompt.kind or b.pending.seat!=seat:break
			if not b.respond(b.pending.context.pass_index):break
		board._sync(b)
		return true
	if not items.has(key):return false
	var item:Dictionary=items[key]
	# The tray is a direct response shortcut in both play modes.
	_submit(board,b,item,origins.get(key,Rect2()))
	return true


func _faces(b,seat:int) -> Array:
	var slots:=[[],[]]
	if seat<0 or seat>=b.hands.size() or (b.hp[seat]<=0 and b.dying!=seat):return slots
	for card in b.hands[seat]:
		if card.name=="桃":slots[0].append(Cards.mark(card))
		elif card.name=="无懈可击":slots[1].append(Cards.mark(card))
	return slots


func stock(b,seat:int) -> Array:
	var cards:=_faces(b,seat)
	return [cards[0].size(),cards[1].size()]


func _slot(col:int,y:float) -> Rect2:
	return Rect2(LEFT,y+8,83,52) if col==0 else Rect2(LEFT+89,y+8,RIGHT-LEFT-89,52)


func _inventory(ui,col:int,marks:Array,r:Rect2) -> void:
	var own:=not marks.is_empty()
	var tint:Color=(PEACH if col==0 else COUNTER) if own else QUIET
	var x:=r.position.x
	var y:=r.position.y
	var w:=r.size.x
	ui.draw_rect(r,Color(tint,.085 if own else .028))
	ui.draw_rect(r,Color(tint,.46 if own else .16),false,1.)
	var title:="桃" if col==0 else "无懈"
	var head:=Rect2(x+3,y+1,w-6,28) if own else r
	ui._word("%s  ×%d"%[title,marks.size()],head,18,tint)
	if own:
		# All copies, including those beyond the preview, are playable below.
		var marks_text:="  ".join(marks.slice(0,3))
		if marks.size()>3:marks_text+="…"
		ui._word(marks_text,Rect2(x+3,y+26,w-6,24),16,tint)


func _tile(ui,board,key:String,r:Rect2) -> void:
	var item:Dictionary=items[key]
	var card:Dictionary=item.card
	var title:String=item.title
	var hot:bool=key==ui.over
	var base:=r
	if hot and r.size.y>=50.:r.position.y-=3.
	ui.areas[key]=base.merge(r)
	origins[key]=r
	var tone:Color=board.ORDER if title=="无懈可击" else board.ATTACK
	if hot:ui.draw_rect(r.grow(2),board.JADE,false,2.)
	ui.draw_rect(Rect2(r.position+Vector2(1,2),r.size),Color("031015b5"))
	ui._fade(r,Color("fff8e5"),Color("edcda0"))
	ui.draw_rect(r,board.GOLD,false,1.)
	var x:=r.position.x
	var y:=r.position.y
	var w:=r.size.x
	var top:="奇策"
	var bottom:="全部手牌"
	var ink:Color=board.ATTACK
	if not card.is_empty():
		top=Cards.mark(card)
		ink=board.RED_SUIT if Cards.red(card) else board.BLACK_SUIT
		bottom=title
		if card.get("bluff",false):top="蛊惑"
		elif card.name!=title:
			top=("装" if card.get("from_gear",false) else "")+top+"→"+title
			bottom=card.name
	if r.size.y<50.:
		# All choices in this row have the same effect. Keep each physical
		# suit and rank visible; hover reveals the full conversion.
		if not card.is_empty() and not card.get("bluff",false):
			top=Cards.mark(card)
			if card.name!=title and w>=56.:top+=" "+card.name.left(1)
		elif card.is_empty():top="奇策"
		ui._word(top,r,mini(17,maxi(10,int(r.size.y)-3)),ink)
		if card.get("name","")!=title:ui.draw_line(Vector2(x+1,r.end.y-1),r.end-Vector2(1,1),tone,2.)
		return
	if w<64:
		if title=="无懈可击" and bottom==title:bottom="无懈"
		if "→" in top:top=top.get_slice("→",0)
	ui._word(top,Rect2(x+2,y,w-4,27),18,ink)
	ui.draw_rect(Rect2(x+2,y+27,w-4,23),tone)
	ui._word(bottom,Rect2(x+2,y+26,w-4,24),16,board.SILK)


func _group(ui,b,board,seat:int,y:float,faces:Array,asking:bool) -> void:
	var entries:=_entries(seat) if asking else []
	var live:=not entries.is_empty()
	var current:bool=live and seat==prompt.seat
	var dead:bool=b.hp[seat]<=0 and seat!=b.dying
	var tint:Color=board.GOLD if current else board.JADE if live else QUIET if dead else board.SOFT
	if live:
		ui.draw_rect(Rect2(1100,y,310,68),Color(tint,.10))
		ui.draw_rect(Rect2(1097,y+3,3,62),tint)
	var face:=Rect2(1104,y+9,39,50)
	ui._face(b.heroes[seat],face)
	if dead:ui.draw_rect(face,Color("07181bc0"))
	ui.draw_rect(face,Color(tint,.9 if live else .48),false,1.)
	if live and multiple():
		var badge:=Rect2(1100,y+5,20,20)
		ui.draw_rect(badge,tint)
		ui._word(str(order().find(seat)+1),badge,15,board.BLACK_SUIT)
	ui._word(b._name(seat),Rect2(1149,y+30,64,30),18,board.SILK if not dead else QUIET,true,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word(board.ROLES[seat%3],Rect2(1149,y+8,64,24),15,tint,false,HORIZONTAL_ALIGNMENT_LEFT)
	if dead:
		ui._word("已阵亡",Rect2(LEFT,y,RIGHT-LEFT,68),17,QUIET)
	elif entries.size()<=1:
		# A single eligible card stays exactly where that resource was.
		for col in 2:
			var r:=_slot(col,y)
			if live and (col==0)==(prompt.kind=="rescue"):_tile(ui,board,entries[0],r)
			else:_inventory(ui,col,faces[col],r)
	else:
		var rows:=1 if entries.size()<=4 else (2 if entries.size()<=10 else 3)
		var columns:=ceili(entries.size()/float(rows))
		var gap:=GAP if rows==1 else 3.
		var w:=floorf((RIGHT-LEFT+gap)/columns-gap)
		var h:=52. if rows==1 else floorf((62.+gap)/rows-gap)
		for i in entries.size():
			var r:=Rect2(LEFT+(i%columns)*(w+gap),y+(8 if rows==1 else 3)+floori(i/float(columns))*(h+gap),w,h)
			_tile(ui,board,entries[i],r)


func paint(ui,b,board) -> void:
	if ui.passing_to>=0 or b.winner!=-1 or b.heroes.size()!=6 or board._opening_choice(b):return
	sync(board,b)
	var first:int=board.viewer*3
	var faces:=[]
	var peaches:=0
	var counters:=0
	for i in 3:
		var row:=_faces(b,first+i)
		faces.append(row)
		peaches+=row[0].size()
		counters+=row[1].size()
	var asking:bool=not ui.glance.opened and active(board,b)
	var tint:Color=board.GOLD
	var heading:="公共资源"
	if asking:
		var rescue:bool=prompt.kind=="rescue"
		tint=PEACH if rescue else COUNTER
		heading="全队救援" if rescue else "全队无懈"
	ui._fade(BOX,Color("10292d"),Color("091b20"))
	ui.draw_rect(BOX,Color(tint,.94 if asking else .48),false,1.5 if asking else 1.)
	ui.draw_rect(Rect2(1097,623,316,41),Color(tint,.07))
	ui._jewel(Vector2(1109,644),4.,tint)
	ui._word(heading,Rect2(1120,623,93,41),20,tint,true,HORIZONTAL_ALIGNMENT_LEFT)
	if asking:
		var secs:=maxi(0,ceili(ui.reply_seconds))
		ui._word("点牌即出",Rect2(LEFT,623,83,41),17,board.SILK)
		ui._word("%d 秒后放弃"%secs,Rect2(LEFT+89,623,101,41),17,board.VERMILION if secs<=5 else board.GOLD)
	else:
		ui._word("桃  %d 张"%peaches,Rect2(LEFT,623,83,41),17,PEACH)
		ui._word("无懈  %d 张"%counters,Rect2(LEFT+89,623,101,41),17,COUNTER)
	for i in 3:
		var y:=668.+71.*i
		ui.draw_line(Vector2(1104,y-2),Vector2(1406,y-2),Color(board.SOFT,.18))
		_group(ui,b,board,first+i,y,faces[i],asking)
