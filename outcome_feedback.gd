extends RefCounted
## The centre lane keeps two results readable, even when a turn and both
## judgments resolve before the next draw. Only final public faces enter it.
const Cards=preload("res://cards.gd")
const Icons=preload("res://gear_icons.gd")
const LIFE:=3.8
const MIN_READ:=1.65
const GOLD:=Color("f6cc7b")
const JADE:=Color("8fe6c1")
const RED:=Color("ffab89")
const PAPER:=Color("fff0ce")
const DARK:=Color("081a22")
var entries:Array[Dictionary]=[]


func clear() -> void:
	entries.clear()


func _append(e:Dictionary) -> void:
	e.age=0.
	entries.append(e)
	_advance()


func verdict(seat:int,why:String,face:Dictionary,suit:String,result:String,good:bool) -> void:
	var caption:=result
	var tone:=JADE if good else RED
	match why:
		"乐不思蜀","兵粮寸断":
			caption=("未生效  ·  " if good else "生效  ·  ")+result
		"八卦阵","八阵":
			caption="判定成功  ·  视为出闪" if good else "判定失败  ·  未出闪"
		"洛神":
			caption=("黑色  ·  " if good else "红色  ·  ")+result
		_:tone=GOLD
	var adjusted:="" if suit==face.suit else "  视为"+suit
	_append({"seat":seat,"why":why,"mark":Cards.mark(face),"red":Cards.red(face),
		"card":face.name,"adjusted":adjusted,"caption":caption,"tone":tone,"armor":false})


func block(seat:int,armor:String,attack:String) -> void:
	_append({"seat":seat,"why":armor,"armor":true,"tone":GOLD,
		"caption":"挡下【%s】  ·  无需出闪"%attack})


func _advance() -> void:
	while not entries.is_empty() and entries.front().age>=(MIN_READ if entries.size()>2 else LIFE):
		entries.pop_front()


func tick(delta:float) -> void:
	for i in mini(entries.size(),2):entries[i].age+=delta
	_advance()


func _result(ui,b,e:Dictionary,r:Rect2) -> void:
	var t:float=e.age if ui.pace!=2 else .8
	var tone:Color=e.tone
	var pulse:=1.-smoothstep(.12,.53,t)
	ui._fade(r,DARK,Color("183039"))
	ui.draw_rect(r,tone,false,1.25)
	ui.draw_rect(Rect2(r.position,Vector2(4,r.size.y)),tone)
	var x:=r.position.x
	var y:=r.position.y
	var seal:=Rect2(x+11,y+5,73,53)
	if e.armor:
		Icons.paint(ui,{"name":e.why},Rect2(x+20,y+3,57,57))
	else:
		# Flip the printed face in place. The changed suit is shown separately.
		var squeeze:=smoothstep(0.,.19,t)
		var face:=seal.grow_individual(-34.*(1.-squeeze),0,-34.*(1.-squeeze),0)
		ui._fade(face,Color("fff4d4"),Color("dfc99a"))
		ui.draw_rect(face,Color("caa15d"),false,1.)
		if squeeze>.65:
			var ink:Color=ui.board.RED_SUIT if e.red else ui.board.BLACK_SUIT
			ui._word(e.mark,Rect2(face.position.x,y+4,face.size.x,30),23,ink)
			ui._word(e.card,Rect2(face.position.x,y+32,face.size.x,24),16,DARK,true)
	var who:String=b._name(e.seat)
	var heading:String=who+"   ·   "+e.why+(" 防御" if e.armor else " 判定"+e.adjusted)
	var text_w:=r.size.x-103.
	ui._word(heading,Rect2(x+97,y+1,text_w,26),17,PAPER,false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word(e.caption,Rect2(x+96,y+24,text_w,36),22,tone.lerp(PAPER,pulse*.5),true,HORIZONTAL_ALIGNMENT_LEFT)
	if ui.pace!=2:
		var life:=MIN_READ if entries.size()>2 else LIFE
		ui.draw_rect(Rect2(x,r.end.y-2,r.size.x*maxf(0.,1.-e.age/life),2),tone)


func paint(ui,b,board) -> void:
	var two:=entries.size()>1
	var start:=518. if two else 890.
	var width:=426. if two else 461.
	if ui.skill_flash.busy():
		ui.skill_flash.paint(ui,b,board,true,two)
		if two:
			start=699.
			width=338.
	elif not ui.zones.recent.is_empty():
		ui.zones._banner(ui,ui.zones.recent.back(),44. if two else 225.)
	else:
		var cards:Array=ui.plays.plays.slice(-2 if two else -3)
		# Keep the play next to its result and centre the whole group.
		var x:=(1440.-(867. if two else width)-222.*cards.size())*.5
		start=x+222.*cards.size()
		for j in cards.size():
			ui.plays._ticket(ui,b,board,cards[j],Rect2(x+j*222.,302,204,60),j==cards.size()-1)
	for j in mini(2,entries.size()):
		_result(ui,b,entries[j],Rect2(start+j*(width+15),300,width,63))


func _arrow(ui,impact:Vector2,dir:Vector2,t:float) -> void:
	var u:=smoothstep(0.,.20,t)
	var bounce:=smoothstep(.20,.50,t)
	var head:=impact-dir*(1.-u)*44.+Vector2(-14,24)*bounce
	var v:=dir.rotated(bounce*1.2)
	var wing:=v.orthogonal()
	var tail:=head-v*30.
	var a:=smoothstep(0.,.05,t)*(1.-bounce)
	ui.draw_line(tail,head,Color(GOLD,a),2.1,true)
	ui.draw_line(tail+wing*3.,tail+v*7.,Color(PAPER,a),2.,true)
	ui.draw_line(tail-wing*3.,tail+v*7.,Color(PAPER,a),2.,true)
	ui.draw_colored_polygon(PackedVector2Array([head,head-v*10.+wing*4.,head-v*8.,head-v*10.-wing*4.]),Color(PAPER,a))


func _shield(ui,e:Dictionary,r:Rect2,t:float) -> void:
	var a:=1.-smoothstep(1.,1.42,t)
	var c:=r.get_center()
	var enter:=smoothstep(.01,.22,t)
	var hit:=smoothstep(.19,.29,t)*(1.-smoothstep(.29,.57,t))
	var scale:=(.73+.27*enter-.07*hit)*a
	if scale<.09:return
	var rim:=GOLD.lerp(PAPER,hit)
	var points:=PackedVector2Array()
	for p in [Vector2(0,-49),Vector2(43,-34),Vector2(39,6),Vector2(29,27),Vector2(0,46),Vector2(-29,27),Vector2(-39,6),Vector2(-43,-34)]:
		points.append(c+p*scale)
	ui.draw_colored_polygon(points,Color("13282a",.95*a))
	points.append(points[0])
	ui.draw_polyline(points,Color(rim,a),2.+hit*3.,true)
	var radius:=29.*scale
	ui.draw_arc(c,37.*scale,0,TAU,48,Color(rim,.55*a),1.3,true)
	ui.draw_set_transform(ui.origin+c,0.,Vector2.ONE*scale)
	Icons.paint(ui,{"name":e.why},Rect2(-29,-31,58,58))
	ui.draw_set_transform(ui.origin)
	if hit>0.:ui.draw_circle(c,radius+7.,Color(PAPER,hit*.26))
	if ui.pace!=2:_impact(ui,c,t,rim)
	var text:=Rect2(c+Vector2(-51,27),Vector2(102,27))
	ui.draw_rect(text,Color(DARK,.98*a))
	ui.draw_rect(text,Color(GOLD,a),false,1.)
	ui._word(e.why+"抵挡",text,18,Color(PAPER,a),true)


func _impact(ui,c:Vector2,t:float,rim:Color) -> void:
	if t<.64:
		for i in 3:
			var dir:=Vector2(.8,.6).rotated((i-1)*.30)
			_arrow(ui,c-dir*33.,dir,t-.04*i)
	var k:=smoothstep(.19,.88,t)
	if k<=0. or k>=1.:return
	ui.draw_arc(c,38.+k*24.,0,TAU,56,Color(rim,.8*(1.-k)),2.8-1.6*k,true)
	for i in 15:
		var d:=Vector2.from_angle(i*2.4)
		var p:=c+d*(30.+k*(23.+(i%4)*6.))
		ui.draw_line(p,p+d*(9.-6.*k),Color(rim,1.-k),2.,true)


func accents(ui,b,board) -> void:
	for j in mini(2,entries.size()):
		var e:=entries[j]
		var t:float=e.age
		if t>=1.42 or b.hp[e.seat]<=0:continue
		var r:Rect2=ui.fx._portrait(board,b,e.seat)
		if e.armor:_shield(ui,e,r,.77 if ui.pace==2 else t)
		elif ui.pace!=2:
			var a:=1.-smoothstep(.55,1.36,t)
			ui.draw_rect(r.grow(2.),Color(e.tone,.85*a),false,2.,true)
			ui.draw_rect(r.grow(3.+6.*smoothstep(0.,.59,t)),Color(e.tone,.6*(1.-smoothstep(.12,.60,t))),false,2.,true)
