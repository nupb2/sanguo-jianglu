extends RefCounted
## This layer retains only public counts. A play and a draw can occur between
## two frames (e.g. 无中生有 or 连营). Show both, even if they cancel out.
const LIFE:=1.94
const BATCH_WINDOW:=.22
const PAPER:=Color("fff0cb")
const GOLD:=Color("f0cf8e")
const MINT:=Color("8befca")
const RED:=Color("ff9c7e")
const INK:=Color("0b1b20")
var _counts:=[-1,-1,-1,-1,-1,-1]
var _changes:Dictionary={}


func clear() -> void:
	_counts.fill(-1)
	_changes.clear()


func busy() -> bool:
	return not _changes.is_empty()


func tick(delta:float) -> void:
	for i in _changes.keys():
		_changes[i].age+=maxf(0.,delta)
		if _changes[i].age>=LIFE:_changes.erase(i)


func _record(i:int,before:int,after:int) -> void:
	if before==after:return
	var diff:=after-before
	var e:Dictionary=_changes.get(i,{})
	# Up to two runs fit on the receipt. Start over on the third instead of
	# inventing an intermediate hand size by netting nonadjacent draws.
	if e.is_empty() or e.age>BATCH_WINDOW or (e.gain and e.loss and e.rising!=(diff>0)):
		e={"start":before,"gain":0,"loss":0,"up":diff>0}
	if diff>0:e.gain+=diff
	else:e.loss-=diff
	e.age=0.
	e.rising=diff>0
	_changes[i]=e


func changed(i:int,before:int,after:int) -> void:
	# A skill may set the whole hand aside at once, outside take_hand().
	# Capture this step before counting any replacement cards.
	if _counts[i]>=0:_record(i,_counts[i],before)
	_record(i,before,after)
	_counts[i]=after


func _transition(ui,e:Dictionary,at:Vector2,count:int,a:float,t:float,color:Color) -> void:
	var flow:=str(e.start)+" → "
	if e.gain and e.loss:
		var mid:int=e.start+(e.gain if e.up else -e.loss)
		flow+=str(mid)+" → "
	flow+=str(count)
	var left:=at+Vector2(110.,30.+(5. if e.rising else -5.)*(1.-smoothstep(0.,.18,t)))
	var r:=Rect2(left,Vector2(107.,29.))
	ui.draw_rect(r,Color(INK,a*.94))
	ui.draw_line(r.position+Vector2(0,4),r.position+Vector2(0,25),Color(color,a),2.5)
	ui._word(flow,r,19,Color(PAPER,a))


func paint(ui,b,i:int,origin:Vector2,space:=true) -> void:
	var count:int=b.hands[i].size()
	if _counts[i]!=count:
		if _counts[i]>=0:_record(i,_counts[i],count)
		_counts[i]=count
	if not ui.test_mode and _changes.has(i):ui.set_process(true)
	var down:bool=b.hp[i]<=0 and b.dying!=i
	if down or b.winner!=-1:_changes.erase(i)
	var e:Dictionary=_changes.get(i,{})
	var elapsed:float=e.get("age",LIFE)
	var accent:=Color("99afad") if count==0 or down else GOLD
	var signal_color:=MINT if e.get("rising",false) else RED
	var quiet:bool=ui.pace==2
	var a:=float(not e.is_empty()) if quiet else 1.-smoothstep(LIFE-.34,LIFE,elapsed)
	var flash:=0. if quiet else 1.-smoothstep(.06,.44,elapsed)
	var color:=accent.lerp(signal_color,a)
	# Keep both the hand total and HP at fixed coordinates across all steps.
	var badge:=Rect2(origin+Vector2(143,67),Vector2(69,32))
	var number:=Rect2(badge.position+Vector2(37,0),Vector2(32,32))
	if flash>0.:ui.draw_rect(badge.grow(3.+2.*flash),Color(color,.19*flash))
	ui.draw_rect(badge,INK)
	ui.draw_rect(badge,Color(color,.09+.19*flash))
	ui.draw_rect(number,color)
	ui.draw_rect(badge,color,false,1.1)
	ui._word("手牌",Rect2(badge.position,Vector2(37,32)),16,accent if down else PAPER)
	ui._word(str(count),number,24+roundi(flash*3.),INK)
	if e.is_empty():return
	var sign:=Rect2(badge.position+Vector2(69,0),Vector2(34,32))
	ui.draw_rect(sign,Color(INK,.95*a))
	if e.gain and e.loss:
		var gain:=Rect2(sign.position,Vector2(34,16))
		var loss:=gain
		if e.up:loss.position.y+=16
		else:gain.position.y+=16
		ui._word("+%d"%e.gain,gain,15,Color(MINT,a))
		ui._word("−%d"%e.loss,loss,15,Color(RED,a))
	else:
		sign.position.y+=(3. if e.rising else -3.)*flash
		ui._word("+%d"%e.gain if e.rising else "−%d"%e.loss,sign,22,Color(signal_color,a))
	# The larger receipt is only for our opponent; our own hand is visible.
	if space and not ui.board._mine(i):
		_transition(ui,e,origin,count,a,1. if quiet else elapsed,signal_color)


func judgment(ui,card:Dictionary,r:Rect2,usable:bool,picked:bool,hot:bool) -> void:
	# Keep this seal on the real zone hitbox until the delayed card leaves it.
	# Placing the card alone does not mean its judgment has failed.
	var food:bool=card.name=="兵粮寸断"
	var tint:=Color("ffcc78") if food else Color("ffab90")
	var ink:=Color("4c3419") if food else Color("602926")
	if picked:ink=Color("165044")
	if usable:ink=GOLD
	var seal:=Rect2(r.position,Vector2(26,r.size.y))
	var text:=Rect2(r.position+Vector2(26,0),Vector2(r.size.x-26,r.size.y))
	ui.draw_rect(r,ink)
	ui.draw_rect(seal,tint if not usable else INK)
	ui.draw_rect(r,GOLD if hot or usable else tint,false,2. if hot or usable else 1.)
	ui._word("兵" if food else "乐",seal,21,INK if not usable else GOLD,true)
	ui._word("待判定",text,15,INK if usable else PAPER)
