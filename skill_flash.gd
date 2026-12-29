extends RefCounted
## Public-only skill timeline. Gameplay and the human response clock never
## wait for a drawing. Each committed trigger gets its own turn in the lane.
const Art=preload("res://skill_art.gd")
const DURATION:=2.36
const GOLD:=Color("ffda92")
const INK:=Color("061b22")
const SILK:=Color("fff2d4")
const WAKE:=["战神","志继","魂姿","潜心","勤学"]
const LIMITED:=["替身","奋威"]
const ACTIVE:=["仁德","武圣","制衡","驱虎","反间","苦肉","青囊","乱击","伪溃","强袭","挑衅","结姻","督粮","国色","荐言","奇袭","奇策","离间","明策","战绝","去疾","火计","明鉴","极奢","攻心","断粮","密诏"]
var queue:Array[Dictionary]=[]
var history:Array[Dictionary]=[]
var _latest:Dictionary={}
var age:=0.


func clear() -> void:
	queue.clear()
	age=0.


func reset() -> void:
	clear()
	history.clear()
	_latest.clear()


func busy() -> bool:
	return not queue.is_empty()


func _kind(title:String,owned_turn:bool) -> String:
	if title in WAKE:return "觉醒"
	if title in LIMITED:return "限定"
	if title=="雌雄双股剑":return "装备"
	if title in ["龙胆","活墨","蛊惑","武圣","急救","倾国","看破","火计","奇袭","奇策"]:return "转化"
	if title in ACTIVE and owned_turn:return "主动"
	if title in ["陷嗣","酒池","断粮"]:return "技能"
	return "被动"


func present(b,seat:int,title:String,targets:Array,effect:String,revision:bool,animated:bool) -> void:
	if seat not in range(6) or effect.is_empty():return
	var hero:String=b._name(seat)
	var key:=Art.key(hero,title)
	if not Art.SIGNS.has(key):return
	var seen:=[]
	for i in targets:
		if i in range(6) and not i in seen:seen.append(i)
	if seen.is_empty():seen.append(seat)
	var names:Array=seen.map(func(i):return b._name(i))
	var mode:String=Art.SIGNS[key][0]
	var entry:={"seat":seat,"hero":hero,"title":title,"targets":seen,"effect":effect,
		"names":"、".join(names),"round":b.round_no,"mode":mode,"kind":_kind(title,b.active==seat and b.phase=="出牌")}
	# An AI delay or a human decision may outlast the graphic. Match the
	# result to its activation in the journal even with animation disabled.
	var id:=str(seat)+":"+title
	if revision and _latest.has(id):
		var previous:Dictionary=_latest[id]
		if previous.targets==seen and previous.effect==effect:return
		var changed:bool=previous.targets!=seen
		entry.kind=previous.kind
		previous.merge(entry,true)
		if not animated:return
		for j in range(queue.size()-1,-1,-1):
			var old:Dictionary=queue[j]
			if old.seat!=seat or old.title!=title:continue
			old.merge(entry,true)
			if j==0:
				age=minf(age,.17 if changed else .43)
			return
		# When the original graphic has ended, show just the outcome.
		entry.kind="结算"
	else:
		history.append(entry)
		_latest[id]=entry
	if not animated:return
	queue.append(entry)
	if queue.size()==1:
		age=0.


func tick(delta:float) -> void:
	if not busy():return
	age+=delta
	while busy():
		var limit:=DURATION
		if queue.size()>1:limit=minf(limit,1.37 if queue.size()<4 else 1.08)
		if age<limit:return
		age-=limit
		queue.pop_front()
	age=0.


func _alpha() -> float:
	var tail:=1.-smoothstep(DURATION-.23,DURATION,age) if queue.size()==1 else 1.
	return (.58+.42*smoothstep(.0,.08,age))*tail


func _banner(ui,b,board,e:Dictionary,x:float,width:float,y:=332.) -> void:
	var a:=_alpha()
	var tint:=Color(Art.tone(e.mode),a)
	var team:=Color(board.JADE if b._team(e.seat)==b.wind_side else board.VERMILION,a)
	var u:=smoothstep(0.,.18,age)
	var shine:=sin(PI*smoothstep(.18,.47,age))
	if y!=332.:ui.draw_set_transform(ui.origin+Vector2(0.,y-332.))
	var rect:=Rect2(x,300,width,64)
	var p:=rect.position
	ui.draw_rect(rect.grow(2.),Color("041016",.88*a))
	ui._fade(rect,Color("18343c",a),Color(INK,.99*a))
	ui.draw_rect(rect,Color(tint,.73*a),false,1.2,true)
	# The portrait, action, and public result have fixed columns. Text stays
	# readable during the entrance and is never itself scaled or shaken.
	var portrait:=Rect2(p+Vector2(3,3),Vector2(85,58))
	ui._face(b.heroes[e.seat],portrait,.23,Color(1.,1.,1.,a))
	ui.draw_rect(Rect2(x,300.,4.,64.),team)
	ui._word(b.side_name(b._team(e.seat))+" · "+board.ROLES[e.seat%3],Rect2(x+91,302,115,24),15,team)
	ui._word(e.hero,Rect2(x+89,325,119,36),25,Color(SILK,a),true)
	var seal:=Vector2(x+245,332.)
	var radius:=29.+shine*1.8
	ui.draw_circle(seal,radius,Color("07141d",a))
	ui.draw_arc(seal,radius,0.,TAU,60,Color(tint,.52*a),1.2,true)
	Art.paint(ui,e.hero,e.title,seal,26.,clampf(age/1.30,0.,1.),a)
	var slot:=Rect2(x+278.,300.,103.,64.)
	var tag:String=e.kind
	var above:=Rect2(slot.position+Vector2(1,3),Vector2(101,20))
	ui._word(tag,above,15,tint)
	ui._word(e.title,Rect2(x+279.,322,101,40),32,Color(GOLD.lerp(SILK,shine),a),true)
	var arrow:=Vector2(x+390.+u*6.,332.)
	for delta in [-5.,2.]:
		var at:=arrow+Vector2(delta,0.)
		ui.draw_polyline(PackedVector2Array([at-Vector2(4.,6.),at,at-Vector2(4.,-6.)]),tint,1.7,true)
	var left:=x+415.
	var span:=width-426.
	var target:String=e.names
	if e.targets==[e.seat]:target+="（自身）"
	ui._word(target,Rect2(left,302.,span,27),19,tint,false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word(e.effect,Rect2(left,327.,span,35),21,Color(SILK,a),false,HORIZONTAL_ALIGNMENT_LEFT)
	if shine>.01:
		ui.draw_rect(rect.grow(shine*2.),Color(tint,.46*shine),false,1.7)
	if queue.size()>1:
		var note:String="接续  "+queue[1].hero+" · "+queue[1].title
		var w:=minf(176.,span-139.)
		if w>88. and ui.regular.get_string_size(target,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x<span-w:
			ui._word(note,Rect2(rect.end.x-w-9.,302.,w,26.),14,Color("b5c9c9",a),false,HORIZONTAL_ALIGNMENT_RIGHT)
	if y!=332.:ui.draw_set_transform(ui.origin)


func paint(ui,b,board,has_cards:bool,compact:=false,y:=332.) -> void:
	if not busy():return
	_banner(ui,b,board,queue.front(),51. if has_cards else 267.,633. if compact else (818. if has_cards else 906.),y)


func _rim(ui,rect:Rect2,tint:Color,u:float) -> void:
	var r:=rect.grow(3.+(1.-u)*6.)
	for x in [-1.,1.]:
		for y in [-1.,1.]:
			var p:=r.get_center()+r.size*.5*Vector2(x,y)
			ui.draw_polyline(PackedVector2Array([p-Vector2(23*x,0.),p,p-Vector2(0.,23*y)]),tint,3.,true)


func _beam(ui,p:Vector2,q:Vector2,t:float,tint:Color) -> void:
	if t<=0. or t>=1. or p.distance_to(q)<.1:return
	var bend:=(q-p).normalized().orthogonal()*minf(66.,p.distance_to(q)*.21)
	var path:=PackedVector2Array()
	for j in 24:
		var f:=lerpf(maxf(0.,t-.30),t,j/23.)
		path.append(p.lerp(q,f)+bend*sin(PI*f))
	ui.draw_polyline(path,Color(INK,.55),6.,true)
	ui.draw_polyline(path,tint,2.,true)
	ui._jewel(path[-1],6.3,Color(SILK,tint.a))


func accents(ui,b,board) -> void:
	if not busy():return
	var e:Dictionary=queue.front()
	var a:=_alpha()
	var tone:=Art.tone(e.mode)
	var tint:=Color(tone,a)
	var face:Rect2=ui.fx._portrait(board,b,e.seat)
	var center:=Vector2(face.position.x+2.,face.get_center().y-15.)
	var growth:=smoothstep(.0,.21,age)
	var fall:=1.-smoothstep(.60,1.06,age)
	_rim(ui,face,tint,growth)
	# Keep the center of the portrait free for card impacts. The bottom
	# of the portrait belongs to legal targets, chains and the dying state.
	var radius:=33.+2.*fall
	ui.draw_circle(center,radius+2.,Color(INK,.97*a))
	ui.draw_arc(center,radius,0.,TAU,72,tint,1.75,true)
	Art.paint(ui,e.hero,e.title,center,28.5,minf(1.,age*1.05),a)
	var tag:=Rect2(center+Vector2(-30,28),Vector2(60,22))
	ui.draw_rect(tag,Color("05121c",.95*a))
	ui._word(e.title,tag,18,Color(GOLD,a),true)
	var ord:=0
	for idx in e.targets:
		if idx==e.seat:continue
		var rect:Rect2=ui.fx._portrait(board,b,idx)
		var hit:=Vector2(rect.position.x+3.,rect.get_center().y-15.)
		var clock:=age-minf(.17,ord*.05)
		ord+=1
		_beam(ui,center,hit,smoothstep(.12,.55,clock),tint)
		if clock<.32:continue
		var u:=smoothstep(.32,.82,clock)
		var flash:=sin(PI*u)
		_rim(ui,rect,tint,u)
		if flash>0.:
			ui.draw_rect(rect,Color(tint,.20*flash))
			ui.draw_arc(hit,19.+29.*u,0.,TAU,64,Color(tint,.87*flash),2.3,true)
		ui.draw_circle(hit,25.,Color(INK,a*.92))
		ui.draw_arc(hit,24.,0.,TAU,48,Color(tint,a*.97),1.7,true)
		Art.paint(ui,e.hero,e.title,hit,20.,minf(1.,u+.04),a)
		var label:=Rect2(hit+Vector2(-23.,21.),Vector2(46,21))
		ui.draw_rect(label,Color("06151b",.94*a))
		ui._word("目标",label,15,tint)
