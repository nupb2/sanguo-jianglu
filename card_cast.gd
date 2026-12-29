extends RefCounted
## One public title per declaration. No hand information, card id, suit,
## or material is needed. Normalized time is shared with combat_fx.
const Gear=preload("res://gear_cast.gd")
const Icons=preload("res://gear_icons.gd")
const WHITE:=Color("fff9d8")
const GOLD:=Color("ffcd66")
const JADE:=Color("62ffdb")
const ICE:=Color("99dbff")
const PEARL:=Color("ffbbcd")
const FIRE:=Color("ff753a")
const VIOLET:=Color("ce9bff")
const INK:=Color("101d29")
const FORMS:={
	"杀":"cut","火杀":"ember","雷杀":"bolt","闪":"slip","桃":"bloom","酒":"brew",
	"决斗":"cross","过河拆桥":"break","顺手牵羊":"pull","无中生有":"pair",
	"南蛮入侵":"drum","万箭齐发":"arrows","桃园结义":"garden","五谷丰登":"fan",
	"借刀杀人":"dagger","无懈可击":"ward","铁索连环":"links","火攻":"flame",
	"乐不思蜀":"music","兵粮寸断":"seal"
}

static func form(title:String) -> String:
	return FORMS.get(title,"") if FORMS.has(title) else (title if Icons.has_icon({"name":title}) else "")


static func _stroke(ui,pts:PackedVector2Array,c:Color,a:float,w:=2.) -> void:
	if a<.01 or pts.size()<2:return
	ui.draw_polyline(pts,Color(INK,.39*a),w+6.,true)
	ui.draw_polyline(pts,Color(c,.42*a),w+4.,true)
	ui.draw_polyline(pts,Color(c,a),w,true)
	ui.draw_polyline(pts,Color(WHITE,.87*a),w*.42,true)


static func _spark(ui,p:Vector2,size:float,c:Color,a:float) -> void:
	if size<.45 or a<.02:return
	var h:=Vector2(size*.68,0)
	var v:=Vector2(0,size)
	ui.draw_circle(p,size*.52,Color(c,a*.25))
	ui.draw_colored_polygon(PackedVector2Array([p-h,p-v*.18,p+h,p+v*.18]),Color(c,a))
	ui.draw_colored_polygon(PackedVector2Array([p-v,p+h*.22,p+v,p-h*.22]),Color(WHITE,a))


static func _loop(ui,p:Vector2,rx:float,ry:float,rot:float,c:Color,a:float,width:=2.) -> void:
	if a<.01:return
	var line:=PackedVector2Array()
	for j in 37:
		line.append(p+(Vector2.from_angle(j*TAU/36.)*Vector2(rx,ry)).rotated(rot))
	_stroke(ui,line,c,a,width)


static func _blade(ui,p:Vector2,t:float,angle:float,c:Color,scale:=1.) -> void:
	if t<=0. or t>=1.:return
	var dir:=Vector2.from_angle(angle)
	var side:=Vector2(-dir.y,dir.x)
	var s:=smoothstep(0.,.47,t)
	var f:=smoothstep(.26,.96,t)
	var a:=smoothstep(0.,.11,t)*(1.-smoothstep(.65,1.,t))
	var top:=PackedVector2Array()
	var bottom:=PackedVector2Array()
	for j in 19:
		var v:=lerpf(f,s,j/18.)
		var q:=p+scale*(dir*156.*(v-.5)+side*(sin(PI*v)-.8)*19.)
		top.append(q)
		bottom.append(q+side*scale*(sin(PI*j/18.)*12.*(1.-f)+.1))
	if s-f<.025:return
	bottom.reverse()
	ui.draw_colored_polygon(top+bottom,Color(c,.76*a))
	_stroke(ui,top,c,a,3.4)
	_spark(ui,top[-1],15.*(1.-f),c,a)
	for j in 6:
		var u:=smoothstep(.27+j*.013,1.,t)
		var d:=dir.rotated((j-2.5)*.45)
		var end:=p+d*(11.+u*(44.+(j%3)*12.))*scale
		ui.draw_line(end-d*(1.-u)*13.,end,Color(c,u*a*1.6),1.8,true)


static func _fire(ui,p:Vector2,t:float,slash:bool) -> void:
	var a:=smoothstep(.01,.29,t)*(1.-smoothstep(.6,1.,t))
	# Curved tongues taper at both ends. The core and outer flame travel
	# together, with individual embers detaching above the blade.
	for j in 11:
		var u:=clampf((t-.037*(j%4))*1.29,0.,1.)
		var base:=p+Vector2((j-5)*8.7,43.-u*37.-absf(j-5.)*2.)
		var lean:=sin(u*6.+j*2.)*10.+(16. if slash else 0.)
		var height:=(75.-absf(j-5.)*7.)*sin(u*PI)
		if height<1.:continue
		var path:=PackedVector2Array()
		for k in 15:
			var v:=k/14.
			var sway:=sin(8.*v-11.*u+j*1.4)*height*.066*v
			path.append(base+Vector2(lean*v+sway,-height*v))
		var tip:=path[-1]
		var w:=height*.157
		ui.draw_circle(path[5],w*1.86,Color(FIRE,a*.16))
		for layer in 3:
			var left:=PackedVector2Array()
			var right:=PackedVector2Array()
			var count:=15-layer*4
			for k in count:
				var v:=float(k)/(count-1)
				var size:=w*(.09+sin(pow(v,.65)*PI))*(1.-layer*.32)
				left.append(path[k]-Vector2(size,0))
				right.append(path[k]+Vector2(size,0))
			right.reverse()
			ui.draw_colored_polygon(left+right,Color([FIRE,GOLD,WHITE][layer],a*(.7+layer*.10)))
		var ember:=tip+Vector2(sin(t*8.+j)*6.,-u*(18.+j%3*11.))
		_spark(ui,ember,5.,GOLD,a)
		ui.draw_line(ember+Vector2(-2,6),ember,Color(WHITE,a*.75),1.25,true)
	if slash:_blade(ui,p,(t-.12)*1.2,-.81,GOLD)
	else:_loop(ui,p+Vector2(0,30.-12.*t),47.*sin(PI*t),12.,0.,GOLD,a)


static func _bolt(ui,p:Vector2,t:float) -> void:
	var a:=smoothstep(.08,.34,t)*(1.-smoothstep(.56,.98,t))
	var flashes:=sin(PI*smoothstep(.1,.49,t))+sin(PI*smoothstep(.46,.79,t))
	var pts:=PackedVector2Array()
	for delta in [Vector2(25,-71),Vector2(-3,-40),Vector2(9,-39),Vector2(-18,-5),Vector2(9,-12),Vector2(-5,17),Vector2(5,13),Vector2(-24,66)]:
		pts.append(p+delta)
	var u:=smoothstep(.02,.46,t)*7.
	var k:=mini(6,floori(u))
	var line:=pts.slice(0,k+1)
	line.append(pts[k].lerp(pts[k+1],u-k))
	_stroke(ui,line,VIOLET,a,3.+flashes*4.)
	if t>.31:
		for s in [-1.,1.]:
			var x:=Vector2(s,1.)
			_stroke(ui,PackedVector2Array([p+Vector2(0,-10),p+x*Vector2(30,12),p+x*Vector2(22,13),p+x*Vector2(49,45)]),ICE,a*flashes,1.7)
	_spark(ui,line[-1],17.,ICE,a)


static func _petals(ui,p:Vector2,t:float,garden:bool) -> void:
	var a:=smoothstep(0.,.23,t)*(1.-smoothstep(.61,1.,t))
	for j in (15 if garden else 9):
		var ang:=j*2.4+t*2.
		var len:=22.+(j%4)*8.+t*14.
		var q:=p+Vector2(cos(ang)*len,30.-t*71.+sin(ang)*28.)
		var v:=Vector2.from_angle(t*5.+j)*7.
		var w:=v.orthogonal()*.6
		ui.draw_colored_polygon(PackedVector2Array([q+v,q+v*.4+w,q-v,q+v*.4-w]),Color(PEARL if j%3 else JADE,a))
		_spark(ui,q-v,4.,WHITE,a)
	for j in (2 if garden else 1):
		var base:=p+Vector2(0,36.-t*42.+11.*j)
		_loop(ui,base,18.+t*38.,9.,-.12,JADE,a)
	if not garden:
		var q:=p+Vector2(0,-26.*t)
		for dir in [Vector2.UP,Vector2.RIGHT]:
			_stroke(ui,PackedVector2Array([q-dir*14.,q+dir*14.]),JADE,a,6.)


static func _card(ui,p:Vector2,angle:float,c:Color,a:float,size:=1.) -> void:
	# All symbolic backs are identical, even during a hidden hand transfer.
	var dir:=Vector2.from_angle(angle)*size
	var side:=Vector2(-dir.y,dir.x)
	for k in [1.,.78]:
		var h:Vector2=dir*13.*k
		var v:Vector2=side*18.*k
		var line:=PackedVector2Array([p-h-v,p+h-v,p+h+v,p-h+v,p-h-v])
		if k==1.:ui.draw_colored_polygon(line.slice(0,4),Color(INK,a*.94))
		ui.draw_polyline(line,Color(c,a),2.*k,true)
	_spark(ui,p,8.*size,c,a)


static func _papers(ui,p:Vector2,t:float,title:String) -> void:
	var a:=smoothstep(0.,.20,t)*(1.-smoothstep(.7,1.,t))
	var u:=smoothstep(.02,.63,t)
	match title:
		"无中生有","五谷丰登":
			var n:=2 if title=="无中生有" else 5
			for j in n:
				var line:=j-(n-1)*.5
				var q:=p+Vector2(line*(35. if n==2 else 22.)*u,22.-u*48.+line*line*4.)
				_card(ui,q,line*.28*u,ICE if n==2 else GOLD,a,1.2 if n==2 else 1.)
				_spark(ui,q+Vector2(0,-20.-u*10.),6.,GOLD,a)
		"顺手牵羊":
			var q:=p+Vector2(46.-u*90.,-8.-27.*sin(u*PI))
			for j in 3:
				var trail:=q+Vector2(16.,j*7.-7.)
				ui.draw_line(trail,trail+Vector2(31.-5.*j,0),Color(GOLD,a*.8),1.7,true)
			_card(ui,q,.26-.56*u,GOLD,a,1.22)
		"过河拆桥":
			for j in 5:
				var x:=j-2.
				var pos:=p+Vector2(x*(15.+8.*u),u*u*(40.-x*x*11.)-10.)
				var v:=Vector2(0,18.).rotated(u*(x*.66-.28))
				ui.draw_line(pos-v,pos+v,Color(INK,a),14.,true)
				ui.draw_line(pos-v,pos+v,Color(GOLD,a),11.,true)
				ui.draw_line(pos-v,pos+v,Color(FIRE,a),6.,true)
			_blade(ui,p,t,-.58,WHITE,.8)

static func _volley(ui,p:Vector2,t:float) -> void:
	for j in 7:
		var u:=clampf((t-(j%3)*.082)*1.22,0.,1.)
		var a:=smoothstep(0.,.19,u)*(1.-smoothstep(.77,1.,u))
		var dir:=Vector2.from_angle(1.96+(j-3)*.052)
		var tip:=p+Vector2((j-3)*14.,-7.)+dir*lerpf(-52.,68.,smoothstep(.03,.77,u))
		var side:=dir.orthogonal()
		var tail:=tip-dir*33.
		ui.draw_line(tail,tip,Color(INK,a),4.,true)
		ui.draw_line(tail,tip,Color(WHITE,a),1.6,true)
		for s in [-1.,1.]:
			ui.draw_line(tail+dir*6.,tail+side*4.*s,Color(FIRE,a),2.,true)
		var wing:=tip-dir*11.
		ui.draw_colored_polygon(PackedVector2Array([tip,wing+side*4.,wing+dir*3.,wing-side*4.]),Color(GOLD,a))
		if u>.54:_spark(ui,tip,8.,WHITE,a)


static func _seal(ui,p:Vector2,t:float,grain:bool) -> void:
	var a:=smoothstep(.04,.31,t)*(1.-smoothstep(.71,1.,t))
	var f:=smoothstep(.08,.47,t)
	var pos:=p+Vector2(0,-39.+36.*f)
	var c:=GOLD if grain else VIOLET
	var angle:=(-.36 if grain else .36)*(1.-f)
	var h:=Vector2.from_angle(angle)
	var v:=Vector2(-h.y,h.x)
	var r:=Vector2(26,29)*(1.+.55*(1.-f))
	var box:=PackedVector2Array([pos-h*r.x-v*r.y,pos+h*r.x-v*r.y,pos+h*r.x+v*r.y,pos-h*r.x+v*r.y])
	ui.draw_colored_polygon(box,Color(INK,a*.77))
	box.append(box[0])
	_stroke(ui,box,c,a,2.)
	if grain:
		_stroke(ui,PackedVector2Array([pos+v*15.,pos-v*17.]),c,a)
		for j in 3:
			for s in [-1.,1.]:
				var y:=pos+v*(j*9.-6.)
				ui.draw_line(y,y+h*s*11.-v*9.,Color(c,a),4.,true)
		_blade(ui,pos,t,-.74,FIRE,.55)
	else:
		for j in [-1.,1.]:
			var q:Vector2=pos+h*j*10.
			ui.draw_line(q-v*(10.+j*3.),q+v*11.,Color(c,a),3.,true)
			ui.draw_circle(q+v*11.-h*5.,5.,Color(WHITE,a))
		ui.draw_line(pos-h*10.-v*7.,pos+h*10.-v*13.,Color(WHITE,a),4.,true)
	var ring:=smoothstep(.46,.98,t)
	if ring>0.:_loop(ui,pos,26.+ring*37.,26.+ring*37.,0.,c,a*(1.-ring))


static func _ritual(ui,p:Vector2,t:float,title:String) -> void:
	var a:=smoothstep(.0,.23,t)*(1.-smoothstep(.6,1.,t))
	var u:=smoothstep(.04,.62,t)
	match title:
		"无懈可击":
			var r:=16.+34.*u
			for j in [0.,PI*.5]:
				var line:=PackedVector2Array()
				for k in 7:line.append(p+Vector2.from_angle(k*TAU/6.+j+(1.-u)*1.26)*r)
				_stroke(ui,line,ICE,a,1.8)
			_loop(ui,p,r*.89,r*.89,0.,JADE,a)
			_blade(ui,p,t,-.79,JADE,.71)
		"铁索连环":
			for j in 5:
				var off:=Vector2((j-2)*(36.-16.*u),0).rotated(-.43)
				_loop(ui,p+off,16.,6.+(j%2)*2.,-.43+(.24 if j%2 else -.22),GOLD,a,3.)
			_spark(ui,p,24.*u,WHITE,a)
		"酒":
			for j in 3:
				var v:=fmod(t*.72+j/3.,1.)
				_loop(ui,p+Vector2(0,43.-v*90.),42.-v*16.,10.,.2*sin(7.*v),GOLD,a*sin(PI*v))
			for j in 11:
				var v:=fmod(t+j*.271,1.)
				_spark(ui,p+Vector2(42.*sin(j*8.+v),40.-v*100.),8.,FIRE if j%2 else GOLD,a*sin(PI*v))
		"南蛮入侵":
			for j in 3:
				var v:=clampf((t-j*.12)*1.35,0.,1.)
				var r:=14.+(1.-pow(1.-v,2.))*48.
				_loop(ui,p,r,r,0.,FIRE,a*(1.-v),3.5)
			for j in 8:
				var d:=Vector2.from_angle(j*TAU/8.+PI*.125)
				var q:=p+d*(52.-23.*u)
				var w:=d.orthogonal()*7.
				_stroke(ui,PackedVector2Array([q+d*14.+w,q,q+d*14.-w]),GOLD,a,3.)
		"闪":
			for j in 3:
				var points:=PackedVector2Array()
				for k in 19:
					var v:=k/18.
					points.append(p+Vector2(-70.+89.*v+55.*u-j*11.,j*16.-11.-sin(PI*v)*22.-u*10.))
				_stroke(ui,points,JADE,a,2.8)
				_spark(ui,points[-1],8.,WHITE,a)
		"借刀杀人":
			var h:=Vector2.from_angle(-1.57+u*1.18)
			var side:=h.orthogonal()
			var base:=p-h*24.
			var s:=PackedVector2Array([base+side*6.,p+h*49.,p+h*34.-side*6.,base-side*6.,base+side*6.])
			ui.draw_colored_polygon(s.slice(0,4),Color(ICE,a*.68))
			_stroke(ui,s,ICE,a)
			_stroke(ui,PackedVector2Array([base-side*16.,base+side*16.]),GOLD,a,4.)
			ui.draw_line(base,base-h*22.,Color(GOLD,a),6.,true)
			_spark(ui,p+h*49.,11.,ICE,a)


static func paint(ui,title:String,source:Rect2,target:Rect2,age:float) -> void:
	if age<=0. or age>=1.:return
	if not FORMS.has(title):
		if Icons.has_icon({"name":title}):Gear.paint(ui,title,target,age)
		return
	# A directed use winds up at the source before the motif unfolds.
	# Defenses and self-uses start immediately.
	var delay:=.22 if source!=target else 0.
	var t:=clampf((age-delay)/(1.-delay),0.,1.)
	if t<=0. or t>=1.:return
	var p:=target.get_center()
	match title:
		"杀":_blade(ui,p,t,-.73,GOLD)
		"火杀","火攻":_fire(ui,p,t,title=="火杀")
		"雷杀":_bolt(ui,p,t)
		"桃","桃园结义":_petals(ui,p,t,title=="桃园结义")
		"决斗":
			_blade(ui,p,t*1.13,.78,FIRE,.88)
			_blade(ui,p,(t-.12)*1.13,2.36,ICE,.88)
		"无中生有","五谷丰登","过河拆桥","顺手牵羊":_papers(ui,p,t,title)
		"乐不思蜀","兵粮寸断":_seal(ui,p,t,title=="兵粮寸断")
		"万箭齐发":_volley(ui,p,t)
		_:_ritual(ui,p,t,title)
