extends RefCounted
## A short, public record shared by both views. No card ids, material
## costs, prompt labels, hand contents or information inferred from a deck.
const Cards = preload("res://cards.gd")
const GearIcons = preload("res://gear_icons.gd")
const Warriors = preload("res://warriors.gd")
const LIMIT := 4
const SIZE := Vector2(204,60)
const STEP := 228.
const CENTER := Vector2(718,332)
const INK := Color("10232a")
const GOLD := Color("e0bf7f")
const PAPER := Color("fff1d1")
const DULL := Color("b9cec9")
var plays:Array[Dictionary]=[]
const SLIDE:=.205
var animated:=false
var slide_left:=0.
var _shift:=0.


func tick(delta:float) -> void:
	slide_left=maxf(0.,slide_left-delta) if animated else 0.


func _offset() -> float:
	return _shift*smoothstep(0.,SLIDE,slide_left) if animated else 0.


func reset() -> void:
	plays.clear()
	slide_left=0.
	_shift=0.


func _record(seat:int,target:int,title:String,is_skill:bool) -> void:
	if seat<0 or seat>=6 or target<0 or target>=6:return
	if animated:
		# Existing cards slide as the row grows. Simultaneous triggers share
		# the same transition so the right edge stays inside the table.
		var movement:=26. if plays.is_empty() else (STEP*.5 if plays.size()<LIMIT else STEP)
		_shift=minf(210.,_offset()+movement)
		slide_left=SLIDE
	# When several passive skills trigger on the same action, retain the
	# strike and its response rather than displacing both with passives.
	if is_skill and plays.filter(func(e):return e.skill).size()>=2:
		plays.remove_at(plays.find_custom(func(e):return e.skill))
	plays.append({"seat":seat,"target":target,"title":title,"skill":is_skill})
	if plays.size()>LIMIT:plays.pop_front()


func event(kind:String,source:int,target:int,caption:String,_value:int,_element:String) -> void:
	match kind:
		"use","stopped":
			if Cards.DATA.has(caption):_record(source,target,caption,false)
		"dodge":
			# This can be a successful armor check, not a physical card.
			_record(target,target,"闪",false)


func reveal(_source:int,target:int,face:Dictionary,suit:String) -> void:
	# A reveal is public, but isn't a play. Keep only the face already shown.
	_record(target,target,face.name,false)
	plays.back().mark=Cards.mark(face)
	plays.back().effective=suit


func fire_prompt(ui,b,board,paired:=false) -> void:
	# Both players see the same face, even while the CPU considers its reply.
	# Never draw the number of eligible discards in this public lane.
	var p:Dictionary=b.pending
	var ctx:Dictionary=p.context
	var c:Dictionary=ctx.reveal
	var suit:String=ctx.suit
	var offset:=Vector2(327.,0.) if paired else Vector2.ZERO
	ui.draw_set_transform(ui.origin+offset)
	var group:=Rect2(378,300,684,64)
	ui._fade(group,Color("243237"),Color("0a1d25"))
	ui.draw_rect(group,GOLD,false,1.3)
	board._glyph(ui,{"name":"火攻","kind":"普通锦囊"},Vector2(414,332),Color("ffad6f"))
	ui._word(b._name(p.seat)+" 使用火攻",Rect2(456,302,178,29),18,GOLD,false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word(b._name(ctx.target)+" 展示",Rect2(456,330,178,31),21,PAPER,true,HORIZONTAL_ALIGNMENT_LEFT)
	var r:=Rect2(634,304,234,56)
	var angle:=smoothstep(0.,SLIDE,slide_left) if animated else 0.
	var w:=1.-.88*angle
	ui.draw_set_transform(ui.origin+offset+r.get_center(),0.,Vector2(w,1.))
	r.position=-r.size*.5
	ui._fade(r,PAPER,Color("e5cca3"))
	ui.draw_rect(r.grow(-3.),Color("bb9559"),false,1.)
	if w>.42:
		var ink:Color=board.RED_SUIT if Cards.red(c) else board.BLACK_SUIT
		ui._word(Cards.mark(c),Rect2(-111,-26,78,52),31,ink)
		ui.draw_line(Vector2(-31,-17),Vector2(-31,17),Color("bda678"))
		ui._word(c.name,Rect2(-25,-26,132,52),27,INK,true)
	ui.draw_set_transform(ui.origin+offset)
	ui._word("红颜  ·  视为" if c.suit!=suit else "所需花色",Rect2(877,301,174,25),16,DULL)
	ui._word(Cards.SUITS[suit]+" "+suit,Rect2(877,324,174,38),26,Color("ffa58a") if suit in ["红桃","方块"] else PAPER)
	ui.draw_set_transform(ui.origin)


func skill(seat:int,title:String) -> void:
	if GearIcons.has_icon({"name":title}):
		_record(seat,seat,title,true)
		return
	if title.length()!=2:return
	var tag:="【"+title+"】"
	if Warriors.DETAILS.any(func(s):return tag in s):
		_record(seat,seat,title,true)


func _line(b,e:Dictionary) -> String:
	var actor:String=b._name(e.seat)
	if e.skill:return actor+" · 发动"
	if e.has("mark"):return actor+" · 展示"
	if e.title in ["南蛮入侵","万箭齐发","桃园结义","五谷丰登"]:return actor+" · 全场"
	if e.seat!=e.target:return actor+" → "+b._name(e.target)
	if e.title in ["闪","无懈可击","杀","火杀","雷杀"]:return actor+" · 响应"
	return actor


func _ticket(ui,b,board,e:Dictionary,r:Rect2,latest:bool) -> void:
	# The most recent public card unrolls into its existing history slot.
	# Everything stays inside the center band, away from choice hit areas.
	if not latest or e.skill or not animated or slide_left<=0.:
		_sheet(ui,b,board,e,r,latest)
		return
	var t:=clampf(1.-slide_left/SLIDE,0.,1.)
	var u:=smoothstep(0.,.72,t)
	var side:=1. if board._mine(e.seat) else -1.
	var dx:=clampf(246.+410.*(e.seat%3)-r.get_center().x,-75.,75.)
	var offset:=Vector2(dx,side*32.)*(1.-u)
	var hit:=sin(PI*smoothstep(.5,1.,t))
	var scale:=Vector2(.55+.45*u+.042*hit,.70+.30*u-.068*hit)
	var center:=r.get_center()+offset
	ui.draw_set_transform(ui.origin+center,side*.092*(1.-u),scale)
	_sheet(ui,b,board,e,Rect2(-r.size*.5,r.size),true)
	ui.draw_set_transform(ui.origin)
	if hit>.03:
		var band:=r.grow(2.+5.*hit)
		ui.draw_rect(band,Color(GOLD,.73*hit),false,1.75)
		for dir in [-1.,1.]:
			var start:=Vector2(center.x+dir*band.size.x*.5,center.y)
			ui.draw_line(start,start+Vector2(16.*dir*hit,0),Color(PAPER,hit),1.8,true)


func _sheet(ui,b,board,e:Dictionary,r:Rect2,latest:bool) -> void:
	var accent:=Color("7a4f25")
	var face:Dictionary={}
	if not e.skill:
		face={"name":e.title,"kind":Cards.DATA[e.title][1]}
		accent=board._tint(face)
	var edge:=GOLD if latest else Color("718581")
	var tint:=accent if latest else accent.lerp(PAPER,.70)
	ui.draw_rect(Rect2(r.position+Vector2(0,3),r.size),Color("030b1066"))
	ui._fade(r,PAPER if latest else Color("1f353a"),Color("e2c99d") if latest else INK)
	ui.draw_rect(r,edge,false,1.5 if latest else 1.)
	ui.draw_rect(r.grow(-3),Color(tint,.32),false,1.)
	var seal:=r.position+Vector2(34,30)
	if e.skill and GearIcons.has_icon({"name":e.title}):
		board._glyph(ui,{"name":e.title,"kind":Cards.DATA[e.title][1]},seal,tint)
	elif e.skill:
		var stamp:=Rect2(seal-Vector2(19,19),Vector2(38,38))
		ui.draw_rect(stamp,tint,false,1.6)
		ui.draw_rect(stamp.grow(-3),Color(tint,.5),false,1.)
		ui._word("技",stamp,24,tint,true)
	else:
		board._glyph(ui,face,seal,tint)
	var left:=r.position+Vector2(63,4)
	ui._word(_line(b,e),Rect2(left,Vector2(135,22)),16,INK if latest else DULL)
	if e.has("mark"):
		var text:String=e.mark+" "+e.title
		if not e.mark.begins_with(Cards.SUITS[e.effective]):text+=" → "+Cards.SUITS[e.effective]
		ui._word(text,Rect2(left+Vector2(0,20),Vector2(135,32)),20,tint)
	else:
		ui._word(e.title,Rect2(left+Vector2(0,20),Vector2(135,32)),24,tint,true)


func beside_skill(ui,b,board) -> bool:
	var shown:=plays.filter(func(item):return not item.skill).slice(-2)
	if shown.is_empty():return false
	for i in shown.size():
		var r:=Rect2(Vector2(890.+i*STEP,302.),SIZE)
		_ticket(ui,b,board,shown[i],r,i==shown.size()-1)
	return true


func paint(ui,b,board) -> void:
	if plays.is_empty() or ui.passing_to>=0:return
	var start:=CENTER-SIZE*.5+Vector2(_offset()-(plays.size()-1)*STEP*.5,0)
	for index in plays.size():
		var r:=Rect2(start+Vector2(index*STEP,0),SIZE)
		var latest:=index==plays.size()-1
		if index>0:
			var p:=r.position+Vector2(-12,30)
			ui.draw_polyline(PackedVector2Array([p+Vector2(-3,-5),p+Vector2(2,0),p+Vector2(-3,5)]),
				GOLD if latest else DULL,1.8,true)
		_ticket(ui,b,board,plays[index],r,latest)
