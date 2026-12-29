extends RefCounted
## One clock for the whole composition. No delays in the game state, and no
## battle RNG is consumed for the sky, banners or sparks.
const LENGTH:=2.45
const SUN:=Vector2(720,209)
const GOLD:=Color("ffda88")
const PEARL:=Color("fff3c8")
const SILVER:=Color("c4d6e5")
const EMBER:=Color("ef8564")
const JADE:=Color("aadfcf")
const NIGHT:=Color("06141e")
enum {VICTORY, DEFEAT, DRAW}
var style:=-1
var age:=LENGTH


func reset() -> void:
	style=-1
	age=LENGTH


func begin(ui) -> void:
	if style>=0:return
	var winner:int=ui.b.winner
	if winner<0:return
	# Hotseat has no permanent "me". Celebrate the side that actually won.
	style=DRAW if winner==2 else (VICTORY if ui.local_duel or winner==0 else DEFEAT)
	age=LENGTH if ui.pace==2 else 0.


func busy() -> bool:
	return age<LENGTH


func tick(dt:float) -> void:
	age=minf(LENGTH,age+dt)


func _light(ui,center:Vector2,r:Vector2,tint:Color) -> void:
	var shades:=PackedColorArray([tint,Color(tint,0.),Color(tint,0.)])
	var last:=center+Vector2(r.x,0)
	for n in range(1,49):
		var p:=center+Vector2.from_angle(n*TAU/48.)*r
		ui.draw_polygon(PackedVector2Array([center,last,p]),shades)
		last=p


func _sky(ui,rim:Color) -> void:
	var w:float=ui.size.x
	var x:float=-ui.origin.x
	var y:float=-ui.origin.y
	var night:=style==DEFEAT
	var dawn:=smoothstep(.03,.62,age)
	var glow:=Color("ffb55e") if style==VICTORY else rim
	var tint:=Color("101929") if night else Color("07161d")
	ui._fade(Rect2(x,y,w,492.-y),Color(tint,.88),Color(tint,.17))
	ui._fade(Rect2(x,298,w,602.-y),Color(NIGHT,0.),Color(NIGHT,.96))
	_light(ui,SUN+Vector2(0.,84.-54.*dawn),Vector2(780,375),Color(glow,(.10 if night else .24)*dawn))
	if style==VICTORY:
		for j in 34:
			var a:=TAU*j/34.+.065*dawn
			var d:=Vector2.from_angle(a)
			var radius:=280.+(j*173%403)
			var alpha:float=(.045+.08*(1.-smoothstep(.62,1.57,age)))*dawn
			ui.draw_polygon(PackedVector2Array([SUN,SUN+d*radius,SUN+d.rotated(.034+.011*(j%7))*radius]),
				PackedColorArray([Color(GOLD,alpha),Color(GOLD,0),Color(GOLD,0)]))
	var t:=age-.34
	if t<0.:return
	var air:=smoothstep(0.,.26,t)
	for j in (102 if night else 82):
		var px:=fposmod(73.+873.73*j,w)
		var py:=fposmod(151.17*j,631.)
		if night:
			var drift:=t*(255.+(j*127%450))
			var head:=Vector2(x+fposmod(px-.41*drift,w),fposmod(py+drift,730.)-95.)
			var tail:=head+Vector2(-.41,1.)*(13.+j%23)
			ui.draw_line(head,tail,Color(rim,air*(.06+.04*(j%4))),1.,true)
		else:
			var p:=Vector2(x+px+30.*sin(j+t),fposmod(py-t*(24.+j%65),600.)-20.)
			var opacity:=.45+.30*sin(j*.33+t*5.)
			ui._jewel(p,(1.1+(j%6)*.58)*air,Color(rim,opacity))
			if j%7==0:ui.draw_line(p,p+Vector2(1.,9.),Color(rim,.42),1.,true)


# Flutter travels from the pole to the free edge. Each strip has its own
# folds and trim. The long split ends drop under their own weight in defeat.
func _silk(ui,side:float,part:int,rim:Color) -> void:
	var u:=smoothstep(.02+part*.08,.68+part*.08,age)
	if u<.018:return
	var night:=style==DEFEAT
	var color:Color=[Color("a43420"),Color("5c6475"),Color("326963")][style]
	var time:=1.4*(1.-exp(-1.35*age))
	var base:=SUN+Vector2(95.*side,15.+part*13.)
	var last_top:=Vector2.ZERO
	var last_bottom:=Vector2.ZERO
	var last:=color
	var crest:=PackedVector2Array()
	var hem:=PackedVector2Array()
	for j in 45:
		var f:=j/44.
		var phase:=f*10.3-5.6*time+side*.68+part*.88
		var length:=452.-part*63.
		var dx:=f*length*u
		var dy:=f*(47.*part-84.)+22.*sin(phase)*f+sin(f*PI)*(22.+part*12.)
		if night:dy+=f*f*(153.-26.*part)*smoothstep(.09,.92,age)
		var p:=base+Vector2(dx*side,dy)
		var thick:=(45.-25.*part)*(1.-.42*f)*u
		# Keep both edges on the same vertical seam as the cloth unfolds.
		# At very low progress a leaning hem can cross the previous strip.
		var top:=p-Vector2.DOWN*thick
		var bottom:=p+Vector2.DOWN*thick
		var cut:=smoothstep(.83,1.,f)*(.3+.7*part)
		top.y+=cut*thick*1.5
		if night:bottom.y-=thick*(.25+.24*sin(j*8.))*smoothstep(.72,1.,f)
		var tint:=color.lerp(NIGHT,.25+.14*part+.24*cos(phase))
		if j>0:
			var v:=PackedVector2Array([last_top,top,bottom,last_bottom])
			var c:=PackedColorArray([last,tint,tint.darkened(.27),last.darkened(.27)])
			ui.draw_polygon(v,c)
		crest.append(top.lerp(bottom,.09))
		hem.append(top.lerp(bottom,.92))
		last_top=top
		last_bottom=bottom
		last=tint
	ui.draw_polyline(crest,Color(rim,.63),1.45,true)
	ui.draw_polyline(hem,Color(rim,.39),1.1,true)


func _seal(ui,rim:Color) -> void:
	var t:=smoothstep(.025,.64,age)
	var night:=style==DEFEAT
	var ink:Color=[Color("3b281b"),Color("131f30"),Color("163237")][style]
	var pulse:=sin(PI*smoothstep(.31,.80,age))
	var radius:=130.+11.*t-4.*pulse
	_light(ui,SUN,Vector2(257,228),Color(NIGHT,.86))
	ui.draw_circle(SUN,radius,ink.lerp(NIGHT,.26),true,-1.,true)
	_light(ui,SUN+Vector2(0,62),Vector2(135,85),Color(rim,.10+.12*pulse))
	for s:float in [-1.,1.]:
		var a:=.078*PI if night else -.5*PI
		var split:=smoothstep(.42,.68,age) if night else 0.
		var center:=SUN+Vector2(-3.,7.)*s*split
		var arc:=a+s*(PI-.035*split)*t
		if t>.003:
			ui.draw_arc(center,radius+6.,a,arc,90,Color(rim,.86),2.,true)
			ui.draw_arc(center,radius-7.,a,arc,90,Color(rim,.58),1.,true)
			ui.draw_arc(center,radius+11.,a,arc,90,Color(rim,.39),1.,true)
		for j in 44:
			if j/44.>t:break
			var d:=Vector2.from_angle(a+s*PI*j/44.)
			var point:=center+d*(radius+16.)
			if j%11==0:ui._jewel(point,5.,rim)
			else:ui.draw_line(point,point+d*(6. if j%2==0 else 3.),Color(rim,.54),1.,true)
	if night:
		var fracture:=smoothstep(.32,.58,age)
		if fracture>0.:
			var crack:=PackedVector2Array([Vector2(-155,-39),Vector2(-81,-18),Vector2(-42,5),
				Vector2(-31,-10),Vector2(16,16),Vector2(39,3),Vector2(80,25),Vector2(155,39)])
			for k in crack.size():crack[k]+=SUN
			ui.draw_polyline(crack,Color(NIGHT,fracture),9.*fracture,true)
			ui.draw_polyline(crack,Color(EMBER,fracture*.50),1.5,true)
			var g:=sin(PI*smoothstep(.30,.78,age))
			if g>.01:
				var tip:=SUN+Vector2(406,102)*(1.-fracture*2.)
				ui.draw_line(tip,tip+Vector2(380,96)*g,Color(EMBER,g),6.*g,true)
				_light(ui,tip,Vector2(105,58),Color(EMBER,g*.8))
	else:
		_light(ui,SUN,Vector2(570,41),Color(PEARL,pulse*.54))
		if t>.01 and t<1.:
			_light(ui,SUN+Vector2.from_angle(PI*(t-.5))*(radius+6.),Vector2(62,62),Color(PEARL,.88))


func _burst(ui,rim:Color) -> void:
	var t:=age-.36
	if t<=0. or t>=1.85:return
	var night:=style==DEFEAT
	var intensity:=sin(PI*smoothstep(0.,.78,t))
	if intensity>0.:
		ui.draw_arc(SUN,149.+126.*smoothstep(0.,.78,t),0,TAU,120,Color(rim,.45*intensity),2.,true)
	for j in 72:
		var dt:=t-.011*(j%17)
		if dt<=0.:continue
		var d:=Vector2.from_angle(j*2.39996)
		var r:=130.+(1.-exp(-dt*2.73))*(54.+(j*73%352))
		var p:=SUN+d*Vector2(1.,.65)*r
		p.y+=dt*dt*(170. if night else 68.)-dt*70.
		var a:=1.-smoothstep(.13,.89+(j%9)*.092,dt)
		if a<=0.:continue
		var tint:=Color(EMBER if night and j%3 else rim,a)
		var trail:=d*(4.+(j%5)*6.)*a
		if night:trail.y+=dt*dt*18.
		ui.draw_line(p-trail,p,tint,1.5,true)
		ui._jewel(p,(j%4+1)*a,tint)


func _title(ui,rim:Color) -> void:
	var title:String=["胜利","战败","平局"][style]
	for k in 2:
		var enter:=smoothstep(.10+.14*k,.36+.14*k,age)
		if enter<=0.:continue
		var side:=2.*k-1.
		var pos:=SUN+Vector2(side*(64.+62.*(1.-enter)),side*9.-(1.-enter)*32.)
		var zoom:=1.+.55*pow(1.-enter,2.)-.068*sin(PI*smoothstep(.35+.14*k,.54+.14*k,age))
		ui.draw_set_transform(ui.origin+pos,side*.04-.17*(1.-enter),Vector2.ONE*zoom)
		var r:=Rect2(-87,-84,174,168)
		for offset in [Vector2(4,7),Vector2(1,3),Vector2.ZERO]:
			var ink:=NIGHT if offset.x==4 else (rim.darkened(.62) if offset.x==1 else rim)
			var rr:=Rect2(r.position+offset,r.size)
			ui._word(title[k],rr,144,Color(ink,enter),true)
		ui.draw_set_transform(ui.origin)
	var sign:="胜" if style==VICTORY else "败"
	if style==DRAW or age<.47:return
	var t:=smoothstep(.47,.61,age)
	var tint:=Color("b73420") if style==VICTORY else Color("944538")
	var pos:=SUN+Vector2(117,67)
	ui.draw_set_transform(ui.origin+pos,-.09,Vector2.ONE*(1.+.93*(1.-t)))
	var square:=Rect2(-17,-17,34,34)
	ui.draw_rect(square,Color(tint,t))
	ui.draw_rect(square.grow(-3),Color(PEARL,.81*t),false,1.)
	ui._word(sign,square,24,Color(PEARL,t),true)
	ui.draw_set_transform(ui.origin)


func _report(ui,b,rim:Color) -> void:
	var message:="双方战平"
	if b.winner in [0,1]:
		var loser:int=1-b.winner
		var loser_name:String=b._name(loser*3+1)
		var reason:String=b.finish_reason
		if reason.begins_with("主将"):reason=ui._person(loser)+"主将"+loser_name+reason.trim_prefix("主将")
		message=ui._person(b.winner)+"  ·  "+b.side_name(b.winner)+"获胜    /    "+reason
	ui._fade(Rect2(177,368,1086,419),Color("07141ca6"),Color("04101809"))
	var label:="第 %d 轮    /    "%b.round_no+message
	ui._word(label,Rect2(352,373,736,49),24,Color("ffefcd"))
	for side in [-1,1]:
		var point:=Vector2(720+349*side,397)
		ui.draw_line(point,point+Vector2(115*side,0),Color(rim,.50),1.,true)
		ui._jewel(point,5.,rim)
	ui.draw_line(Vector2(720,448),Vector2(720,683),Color(rim,.36),1.)
	for team in 2:
		var won:bool=team==b.winner
		var edge:=GOLD if won else SILVER
		var left:=258.+team*501.
		var y:=444.+(1.-smoothstep(.0+team*.07,.51+team*.07,age))*24.
		var box:=Rect2(left,y,423.,242.)
		ui._fade(box,Color("142931eb"),Color("07141dcd"))
		ui.draw_rect(box,Color(edge,.72 if won else .32),false,1.)
		if won:ui._corners(box,18.)
		var total:=0
		for k in 3:total+=maxi(0,b.hp[3*team+k])
		ui._word(ui._person(team)+"   ·   "+b.side_name(team),Rect2(left+23,y+6,185,36),21,edge,false,HORIZONTAL_ALIGNMENT_LEFT)
		ui._word("剩余体力  %d"%total,Rect2(left+245,y+8,155,34),17,ui.SOFT,false,HORIZONTAL_ALIGNMENT_RIGHT)
		for k in 3:
			var i:=team*3+k
			var leader:=k==1
			var living:bool=b.hp[i]>0
			var life:="阵亡" if not living else "%d / %d"%[b.hp[i],b.max_hp[i]]
			var xx:=left+25.+127.*k
			var r:=Rect2(xx,y+52,119,138)
			var glow:=sin(PI*smoothstep(.43+.11*k,1.21+.11*k,age)) if won else 0.
			if glow>0.:_light(ui,r.get_center(),Vector2(116,153),Color(GOLD,glow*.28))
			ui._face(b.heroes[i],r,.19,Color.WHITE if living else Color("626978"))
			ui._fade(Rect2(xx,r.end.y-62.,119,62),Color(NIGHT,0.),Color(NIGHT,.98))
			ui._word(b._name(i),Rect2(xx,r.end.y-35.,119,33.),22,ui.SILK if living else SILVER,true)
			ui.draw_rect(r,Color(edge,1. if leader else .5+.5*glow),false,(2. if leader else 1.)+glow)
			if leader:
				var tag:=Rect2(xx,y+52,46,24)
				ui.draw_rect(tag,edge)
				ui._word("主将",tag,15,NIGHT)
			ui._word(life,Rect2(xx,y+194,119,40),18,ui.SOFT if living else EMBER)
	# Never make a player wait for the animation or click through a splash.
	ui._press("inspect_end","回看牌桌",Rect2(342,734,222,58),false,20)
	ui._press("rematch","同阵再战",Rect2(590,734,260,58),false,20)
	ui._press("reset","重新选将",Rect2(876,734,222,58),true,20)


func paint(ui,b) -> void:
	var rim:Color=[GOLD,SILVER,JADE][style]
	_sky(ui,rim)
	for side in [-1.,1.]:
		_silk(ui,side,1,rim)
		_silk(ui,side,0,rim)
	_seal(ui,rim)
	_burst(ui,rim)
	_title(ui,rim)
	_report(ui,b,rim)
	# The deciding skill can still be playing as the result is announced.
	ui.skill_flash.paint(ui,b,ui.board,false,false,844.)
