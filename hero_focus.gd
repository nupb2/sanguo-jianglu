extends RefCounted
## All camera movement is on the scenery layer. Seat rectangles, card hit
## tests and payment indices stay in the original table coordinates.
const SWITCH:=.46
const GOLD:=Color("f3ce84")
const IVORY:=Color("fff0cf")
var seat:=-1
var previous:=-1
var age:=SWITCH
var engaged:=false
var _from:=0.
var _to:=0.


func clear(ui) -> void:
	seat=-1
	previous=-1
	engaged=false
	age=SWITCH
	_from=0.
	_to=0.
	camera(ui)


func _axis() -> float:
	return lerpf(_from,_to,smoothstep(0.,SWITCH,age))


func camera(ui) -> void:
	if ui.land==null:return
	var s:=maxf(ui.size.x/ui.STAGE.x,ui.size.y/ui.STAGE.y)
	var animated:bool=ui.pace!=2 and seat>=0
	var lift:=sin(PI*age/SWITCH) if animated else 0.
	var zoom:=1.04+.024*lift if animated else 1.
	ui.land.scale=Vector2.ONE*s*zoom
	ui.land.position=(ui.size-ui.STAGE*s*zoom)*.5
	if animated:ui.land.position+=Vector2(-22.*_axis(),-5.*lift)*s


func follow(ui,board,b) -> void:
	engaged=b.winner<0 and not board._opening_choice(b) and (board._responding(b) or board._is_turn(b))
	if not engaged:return
	var owner:int=board.support.actor(b) if board._responding(b) else b.active
	if not board._mine(owner):return
	if owner==seat:return
	previous=seat
	seat=owner
	_from=_axis()
	_to=float(seat%3-1)
	age=SWITCH if ui.pace==2 else 0.
	camera(ui)
	if not ui.test_mode and age<SWITCH:ui.set_process(true)


func busy() -> bool:
	return age<SWITCH


func tick(ui,delta:float) -> void:
	if not busy():return
	age=minf(SWITCH,age+delta) if ui.pace!=2 else SWITCH
	camera(ui)


func _tint(b) -> Color:
	return Color("8ce5cc") if b._team(seat)==b.wind_side else Color("ffad84")


func wash(ui,b) -> void:
	if not engaged or seat<0:return
	var tint:=_tint(b)
	var t:=age/SWITCH
	ui._fade(Rect2(-ui.origin.x,615,ui.size.x,285+ui.origin.y),Color(tint,.085),Color(tint,0.))
	var x:=720.+410.*_axis()
	var a:=.28+.6*sin(PI*t)
	for i in 12:
		var w:=29.+i*19.
		ui.draw_line(Vector2(x-w,616),Vector2(x+w,616),Color(tint,.08*a),2.)
	if busy():
		var p:=smoothstep(0.,1.,t)
		var dx:=(1.-p)*1310.
		var a1:=clampf(sin(t*PI),0.,1.)
		var sx:=70.+(dx if _to>_from else 1310.-dx)
		ui._fade(Rect2(sx-1,623,2,248),Color(GOLD,.5*a1),Color(GOLD,0.))


func frame(ui,b,i:int,r:Rect2) -> void:
	if not engaged or seat!=i or ui.glance.opened:return
	var px:=_tint(b)
	var t:=age/SWITCH
	var glow:=1.-smoothstep(.28,1.,t)
	var ease:=smoothstep(0.,.60,t)
	var f:=r.grow(5.+(1.-ease)*13.)
	ui.draw_rect(f,Color(px,.40+.43*glow),false,1.7,true)
	if busy():
		ui.draw_rect(r,Color(GOLD,.20*glow))
		ui.draw_rect(f.grow(3.),Color(px,.18*glow),false,3.)
		var step:=smoothstep(0.,1.,t)
		var top:=r.position.y+step*r.size.y
		ui.draw_line(Vector2(r.position.x,top),Vector2(r.end.x,top),Color(IVORY,.68*sin(PI*t)),2.,true)
	# A small double chevron marks the controlled warrior even when the
	# actor of the turn is someone else.
	var center:=Vector2(r.get_center().x,r.position.y-8.-4.*glow)
	for offs in [0.,-5.]:
		var p:=center+Vector2(0,offs)
		ui.draw_polyline(PackedVector2Array([p+Vector2(-11,-5),p,p+Vector2(11,-5)]),px,2.3,true)


func profile(ui,b,board) -> void:
	var t:=smoothstep(0.,.34,age)
	var glow:=1.-smoothstep(.12,.46,age)
	var side:=-1. if previous>=0 and seat<previous else 1.
	var tint:=_tint(b)
	var id:int=b.heroes[seat]
	var r:=Rect2(28,634,86,134)
	var panel:=Rect2(24,630,215,142)
	ui._fade(panel,Color(tint,.13+.09*glow),Color("0619219a"))
	# The new portrait crosses the old one inside the same frame.
	if previous>=0 and t<1.:
		ui._face(b.heroes[previous],r,.21)
	var entering:=Rect2(r.position+Vector2(side*22.*(1.-t),0),r.size)
	ui._face(id,entering,.18,Color(1,1,1,t))
	ui.draw_rect(r,Color(tint,.24*glow))
	ui.draw_rect(r,tint,false,1.3)
	ui._corners(r,11.)
	var x:=119.+(1.-t)*6.*side
	ui._word(board.ROLES[seat%3],Rect2(x,635,56,27),15,tint)
	var tag:String=board.decision_label(b) if board._responding(b) else ("额外回合" if b.extra_active else "行动中")
	ui._word(tag,Rect2(x+57,635,61,27),14,board.GOLD)
	ui._word(b._name(seat),Rect2(x+5,661,114,47),28,IVORY,true,HORIZONTAL_ALIGNMENT_LEFT)
	var skills:String=b.SKILLS[id].get_slice(" · ",0)
	if b.state[seat].get("severed",false):skills="断肠 · 技能已失去"
	elif not b.enabled(seat):skills="缠怨 · 技能失效"
	elif b.turn[seat].silent:skills="非锁定技失效"
	if skills.length()>9 and skills.count("、")>=3:
		var names:=skills.split("、")
		for row in 2:
			ui._word("  ".join(names.slice(row*2,row*2+2)),Rect2(x+5,698+19*row,113,19),14,board.SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
	else:ui._word(skills,Rect2(x+5,706,113,28),16,board.SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
	for k in 3:
		var p:=Vector2(x+9+17*k,751)
		if k<2:ui.draw_line(p,p+Vector2(17,0),Color(tint,.4))
		ui._jewel(p,6. if k==seat%3 else 3.,tint if k==seat%3 else board.SOFT)
	var number:="%d/%d" if b.max_hp[seat]>=10 else "%d / %d"
	ui._word(number%[b.hp[seat],b.max_hp[seat]],Rect2(x+54,736,65,30),17,tint)
