extends RefCounted
## Current face rectangles also drive hit tests as the hand closes a gap.
const Hand=preload("res://hand_layout.gd")
const LEFT:=Hand.LEFT
var _gap:=6.
const Cards=preload("res://cards.gd")
const WINDUP:=.045
const STAMP:=.225
const TRAVEL:=.39
const EDGE:=Color("f8c36e")
const PAPER:=Color("fff5d9")
var cards:Dictionary={}
var tracks:Dictionary={}
var flights:Array=[]
var draft:Dictionary={}
var flip:=0.
var enabled:=true
var seen:Dictionary={}
var _left:=0.
var _right:=0.
var _remaining:=0
var _columns:=0
var _width:=0.
var _arrivals:=0
var _previous:Array=[]


func clear() -> void:
	cards.clear()
	tracks.clear()
	seen.clear()
	_previous.clear()
	_remaining=0
	flights.clear()
	draft={}
	flip=0.


func busy() -> bool:
	return not tracks.is_empty() or not flights.is_empty() or not draft.is_empty() or flip>0.


func start_hand() -> void:
	_previous=seen.keys()
	seen.clear()
	_remaining=0
	_arrivals=0


# Make space for all incoming faces before drawing the first one. A hand
# can grow by several cards, or shrink to make room for a response button.
func row(count:int,right:float) -> void:
	_left=LEFT
	_gap=minf(6.,Hand.gap(count))
	_right=right
	_columns=count
	_remaining=count


func finish_hand() -> void:
	_previous.clear()
	for id in cards.keys():
		if not seen.has(id):
			cards.erase(id)
			tracks.erase(id)


func _track(value:Vector2,goal:Vector2,duration:float,delay:=0.) -> Dictionary:
	return {"from":value,"goal":goal,"time":-delay,"duration":duration}


func face(id:int,target:Rect2,_index:int) -> Rect2:
	if not enabled:return target
	var slot:=_columns-_remaining
	var incoming:=not cards.has(id)
	# Sorting exchanges faces in place. Let them settle in visual order
	# without animating one clickable card through another.
	var sorted_slot:bool=not incoming and _remaining>0 and _previous.size()==_columns and _previous[slot]!=id
	var delay:=0.
	if incoming or sorted_slot:
		delay=minf(.14,.014*_arrivals)
		_arrivals+=1
		cards[id]=Rect2(target.position+Vector2(0,20 if incoming else 10),target.size)
		tracks.erase(id)
	var current:Rect2=cards[id]
	if _remaining>0:
		# All faces have the same width. Reserve their *current* width as
		# the hand grows or contracts, including space for a reply button.
		if slot==0:_width=minf(current.size.x,(_right-LEFT+_gap)/_columns-_gap)
		_remaining-=1
		current.size.x=_width
		var limit:=_right-_width-_remaining*(_width+_gap)
		current.position.x=clampf(current.position.x,_left,limit)
		_left=current.end.x+_gap
	# Hover / selection may change every frame as cards slide beneath a
	# stationary pointer. Never restart a running slide for a lift, or vice versa.
	if current!=target or tracks.has(id):
		var running:Dictionary=tracks.get(id,{})
		for axis in 2:
			var goal:=Vector2(target.position[axis],target.size[axis])
			if running.has(axis) and running[axis].goal==goal:continue
			var from:=Vector2(current.position[axis],current.size[axis])
			if from==goal:
				running.erase(axis)
				continue
			var duration:=.22 if axis==0 else (.18 if incoming else .125)
			running[axis]=_track(from,goal,duration,delay if axis==1 else 0.)
		if running.is_empty():tracks.erase(id)
		else:tracks[id]=running
	cards[id]=current
	seen[id]=current
	return current


func play(card:Dictionary,seat:int) -> void:
	if not enabled or not seen.has(card.id):return
	play_from(card.name,seat,seen[card.id])


# A reply may be played from a public prompt instead of the regular hand.
# Keep just the used title and visible geometry, never the underlying cards.
func play_from(title:String,seat:int,origin:Rect2) -> void:
	if not enabled or seat<0 or seat>5 or title not in Cards.DATA:return
	if not origin.has_area() or not origin.is_finite():return
	flights.append({"start":origin.get_center(),"size":origin.size,"title":title,"seat":seat,"time":0.})
	if flights.size()>3:flights.pop_front()


func take(id:int,src:Rect2,dest:Rect2) -> void:
	if enabled:draft={"id":id,"a":src,"z":dest,"time":0.}

func tick(delta:float) -> void:
	if not enabled:
		clear()
		return
	delta=maxf(0.,delta)
	for id in tracks.keys():
		var running:Dictionary=tracks[id]
		var r:Rect2=cards[id]
		for axis in running.keys():
			var t:Dictionary=running[axis]
			t.time+=delta
			var p:=smoothstep(0.,t.duration,t.time)
			var value:Vector2=t.from.lerp(t.goal,p)
			if t.time>=t.duration:
				value=t.goal
				running.erase(axis)
			r.position[axis]=value.x
			r.size[axis]=value.y
		cards[id]=r
		if running.is_empty():tracks.erase(id)
	for j in range(flights.size()-1,-1,-1):
		flights[j].time+=delta
		if flights[j].time>=TRAVEL:flights.remove_at(j)
	if not draft.is_empty():
		draft.time+=delta
		if draft.time>=.32:draft={}
	flip=maxf(0.,flip-delta)


func _flight_rect(f:Dictionary,time:float) -> Rect2:
	var seat:int=f.seat%3
	var to:=Vector2(246+seat*410,486 if seat==1 else 468)
	var start:Vector2=f.start
	var wind:=smoothstep(0.,WINDUP,time)
	var u:=clampf((time-WINDUP)/(STAMP-WINDUP),0.,1.)
	# A short draw-back, then accelerate into a firm stop. Keep the card
	# above its final resting point so the last part visibly strikes down.
	var pulled:=start+Vector2(0.,7.*wind)
	var center:=pulled.lerp(to,smoothstep(0.,1.,u))
	center.y-=sin(PI*u)*minf(75.,start.distance_to(to)*.28)
	var size:Vector2=f.size
	var width:=maxf(76.,f.title.length()*20.+18.)
	size*=1.+.045*wind
	size=size.lerp(Vector2(width,39.),smoothstep(.03,.96,u))
	var press:=smoothstep(STAMP-.021,STAMP,time)-smoothstep(STAMP+.018,STAMP+.057,time)
	var bounce:=sin(PI*smoothstep(STAMP+.026,STAMP+.123,time))
	size*=Vector2(1.+.14*press-.035*bounce,1.-.19*press+.12*bounce)
	center.y+=3.*press-5.*bounce
	return Rect2(center-size*.5,size)


func _wake(ui,f:Dictionary,r:Rect2,age:float) -> void:
	var alpha:=smoothstep(WINDUP,WINDUP+.063,age)*(1.-smoothstep(STAMP,STAMP+.043,age))
	if alpha<=.01:return
	var tail:=_flight_rect(f,age-.038).get_center()
	var head:=r.get_center()
	var dir:=tail.direction_to(head)
	if tail.distance_to(head)<20.:return
	var perp:=dir.orthogonal()
	for i in [-1,0,1]:
		var offset:Vector2=perp*float(i)*17.
		var from:=tail.lerp(head,absf(i)*.24)+offset
		ui.draw_line(from,head+offset,Color(EDGE,.22*alpha),6.,true)
		ui.draw_line(from,head+offset,Color(PAPER,.78*alpha),1.6,true)


func _stamp(ui,r:Rect2,age:float) -> void:
	if age<STAMP:return
	var u:=clampf((age-STAMP)/(TRAVEL-STAMP),0.,1.)
	var weight:=1.-pow(1.-u,3.)
	var alpha:=1.-smoothstep(.16,1.,u)
	var box:=r.grow(2.+13.*weight)
	for x in [-1.,1.]:
		for y in [-1.,1.]:
			var corner:=box.get_center()+box.size*Vector2(x,y)*.5
			var stroke:=PackedVector2Array([corner-Vector2(17*x,0),corner,corner-Vector2(0,9*y)])
			ui.draw_polyline(stroke,Color(EDGE,.5*alpha),5.,true)
			ui.draw_polyline(stroke,Color(PAPER,alpha),1.8,true)
			var tip:=corner+Vector2(x*14.,y*6.)*weight
			ui._jewel(tip,3.*alpha,Color(EDGE,alpha))


func draw_play(ui) -> void:
	if not enabled or ui.passing_to>=0:return
	for f in flights:
		var t:float=f.time
		var r:=_flight_rect(f,t)
		var alpha:=1.-smoothstep(STAMP+.034,TRAVEL,t)
		# The face resolves into an equipment seal at contact. Leave the
		# title on the central ticket instead of printing it under the seal.
		var gear:bool=Cards.DATA[f.title][1] in ["武器","防具","防御坐骑","进攻坐骑"]
		if gear:alpha*=1.-smoothstep(.11,.193,t)
		var lift:=sin(PI*smoothstep(WINDUP,STAMP,t))
		var face:={"name":f.title,"kind":Cards.DATA[f.title][1]}
		var tint:Color=ui.board._tint(face)
		_wake(ui,f,r,t)
		if gear and alpha<.01:
			_stamp(ui,r,t)
			continue
		var shadow:=Rect2(r.position+Vector2(3.,4.+lift*13.),r.size)
		ui.draw_rect(shadow.grow(3.*lift),Color("030b10",.55*alpha))
		ui._fade(r,Color(PAPER,alpha),Color("e2d0ab",alpha))
		ui.draw_rect(r,Color("b19058",alpha),false,1.6)
		ui.draw_rect(r.grow(-4),Color(tint,.68*alpha),false,1.)
		var icon:=smoothstep(98.,161.,r.size.y)
		if icon>0.:
			ui.board._glyph(ui,face,r.get_center()+Vector2(0,4.),tint)
			if icon<1.:ui._fade(r.grow(-5),Color(PAPER,1.-icon),Color("e2d0ab",1.-icon))
		var text:=r
		text.position.y-=43.*icon
		ui._word(f.title,text,22,Color(tint,alpha),true)
		_stamp(ui,r,t)

func draw_pick(ui) -> void:
	if draft.is_empty():return
	var t:float=draft.time/.32
	var p:=smoothstep(0.,1.,t)
	var a:Rect2=draft.a
	var z:Rect2=draft.z
	var size:=a.size.lerp(z.size,p)
	var pos:=a.get_center().lerp(z.get_center(),p)-Vector2(0,48*sin(PI*t))
	var r:=Rect2(pos-size*.5,size)
	ui.draw_rect(r.grow(4),Color("061315e0"))
	ui._face(draft.id,r,.22)
	ui.draw_rect(r,ui.GOLD,false,1.8)
	ui._fade(Rect2(r.position.x,r.end.y-32,r.size.x,32),Color("07151d00"),ui.NIGHT)
	ui._word(ui.NAMES[draft.id],Rect2(r.position.x,r.end.y-29,r.size.x,27),17,ui.SILK,true)
