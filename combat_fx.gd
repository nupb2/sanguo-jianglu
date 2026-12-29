extends RefCounted
const Cast=preload("res://card_cast.gd")
## Presentation only. No awaits, RNG, hit areas or references to live cards.
## Public effects can overlap and are remapped to the current side of the table.
const INK := Color("07181e")
const GOLD := Color("f3c880")
const JADE := Color("85efd8")
const FIRE := Color("ff8244")
const STORM := Color("b0baff")
const BLADE := Color("ffab85")
const BLOOD := Color("fb7972")
const IVORY := Color("fff6d4")
const LIFE := {"turn":.55,"relay":.54,"draw":.59,"use":.64,"follow":.64,"stopped":.58,"dodge":.54,"damage":.59,"loss":.56,"heal":.60}
const CONTACT := .5
const RELAY_GAP := .05
const LIMIT := 22
const UV := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
var _events:Array[Dictionary]=[]
var _last_delay:=0.


func clear() -> void:
	_events.clear()
	_last_delay=0.


func busy() -> bool:
	return not _events.is_empty()


func last_delay() -> float:
	return _last_delay


# The engine can emit a complete elemental chain before the next frame.
# Schedule the visuals from the remaining journey of each incoming trail.
# A human reply that arrives after contact can play immediately.
func _delay(kind:String,source:int,target:int,transfer:bool) -> float:
	if kind not in ["damage","relay","dodge","heal","loss"]:return 0.
	var resolved:=0
	for i in range(_events.size()-1,-1,-1):
		var last:=_events[i]
		if last.kind in ["damage","heal","dodge"]:resolved+=1
		if last.kind=="use" and not transfer and (last.from==source or kind=="dodge"):
			var volley:bool=last.caption in ["南蛮入侵","万箭齐发"] and kind in ["damage","dodge"]
			if volley or (last.caption=="桃园结义" and kind=="heal"):
				return maxf(0.,.225+.075*mini(resolved,5)-last.age)
		if kind=="relay":
			if last.kind=="relay" and last.from==source:
				return clampf(RELAY_GAP-last.age,0.,.7)
			if last.kind=="damage" and last.to==source:
				return maxf(0.,.03-last.age)
		elif last.to==target:
			if transfer and last.kind=="relay":
				return maxf(0.,LIFE.relay*CONTACT-last.age)
			if not transfer and last.kind in ["use","follow"] and (last.from==source or kind=="dodge"):
				var arrival:float=.225 if last.from==last.to else LIFE.use*CONTACT
				return maxf(0.,arrival-last.age)
			if kind in ["heal","loss"] and last.kind=="damage":
				return maxf(0.,.1-last.age)
	return 0.


func push(kind:String,source:int,target:int,caption:String="",value:int=0,element:String="") -> void:
	_last_delay=0.
	if kind not in LIFE:return
	if target<0:target=source
	if target<0 or target>5:return
	if source<0 or source>5:source=target
	# A number of triggers can resolve in one frame. Group matching draws and
	# split successive changes to a single hero across two small number lanes.
	var lane:=0
	for event in _events:
		if event.to!=target:continue
		if event.kind==kind and event.age<.045 and kind in ["draw","heal","loss"]:
			event.value+=absi(value)
			_last_delay=maxf(0.,-event.age)
			return
		if event.age<.32 and event.kind in ["damage","heal","loss","dodge"]:
			lane=1-int(event.lane)
	var delay:=_delay(kind,source,target,kind=="damage" and caption=="铁索连环")
	_last_delay=delay
	if _events.size()>=LIMIT:_events.pop_front()
	_events.append({"kind":kind,"from":source,"to":target,"caption":caption if kind in ["use","follow","stopped"] else "",
		"value":absi(value),"element":element,"age":-delay,"lane":lane})


func tick(delta:float) -> bool:
	for k in range(_events.size()-1,-1,-1):
		var event:=_events[k]
		event.age+=maxf(delta,0.)
		if event.age>=LIFE[event.kind]:_events.remove_at(k)
	return busy()


# An impact displaces only the painted portrait. Hit targets, card positions
# and command text remain stationary. The first recoil is held for two frames.
func portrait_offset(seat:int) -> Vector2:
	var delta:=Vector2.ZERO
	for e in _events:
		if e.to!=seat or e.age<=0. or e.age>=.22 or e.kind not in ["damage","dodge"]:continue
		var t:float=e.age
		var sign_x:float=-1. if e.to%3<e.from%3 or (e.to%3==e.from%3 and e.to%2==0) else 1.
		if e.kind=="dodge":
			var slip:=smoothstep(0.,.051,t)-smoothstep(.075,.21,t)
			delta+=Vector2(sign_x*7.,-2.)*slip
		else:
			var strike:=smoothstep(0.,.017,t)-smoothstep(.052,.092,t)
			var recoil:=sin((t-.092)*TAU/.093)*(1.-smoothstep(.092,.22,t)) if t>.092 else 0.
			var weight:=minf(1.32,.86+.14*e.value)
			delta+=Vector2(sign_x*4.5,-3.)*weight*(strike-.6*recoil)
	return delta.limit_length(7.)


func _portrait(board,b,seat:int) -> Rect2:
	# Match duel_ui._unit even while a choice disables a portrait's hit area.
	var own:bool=board._mine(seat)
	var y:=370. if own else 114.
	if seat%3==1:y+=18. if own else -23.
	var center:=Vector2(246.+410.*(seat%3),y+72.)
	var wide:bool=b.acted[seat] and (b.hp[seat]>0 or b.dying==seat)
	var size:=Vector2(144,112) if wide else Vector2(112,144)
	return Rect2(center-size*.5,size)


func _opacity(t:float) -> float:
	return smoothstep(0.,.11,t)*(1.-smoothstep(.56,1.,t))


func _out(t:float) -> float:
	return 1.-pow(1.-t,3.)


func _tint(e:Dictionary) -> Color:
	match e.kind:
		"heal","dodge","draw":return JADE
		"loss":return BLOOD
	if e.element=="火焰" or e.caption=="火杀":return FIRE
	if e.element=="雷电" or e.caption=="雷杀":return STORM
	return BLADE if e.kind=="damage" or e.caption=="杀" else GOLD


func _glint(ui,p:Vector2,size:float,c:Color,a:float) -> void:
	if size<.4 or a<.02:return
	ui.draw_circle(p,size*.62,Color(c,.21*a))
	ui.draw_line(p-Vector2.UP*size,p+Vector2.UP*size,Color(c,a),1.4,true)
	ui.draw_line(p-Vector2.RIGHT*size*.68,p+Vector2.RIGHT*size*.68,Color(c,a),1.3,true)
	ui._jewel(p,size*.34,Color(IVORY,a))


func _sweep(ui,r:Rect2,t:float,c:Color) -> void:
	var alpha:=_opacity(t)
	ui.draw_rect(r.grow(5.),Color(c,.3*alpha),false,5.)
	ui.draw_rect(r.grow(2.),Color(c,alpha),false,1.6)
	# Slanted streaks with both ends constrained to the portrait.
	var slope:=.39
	for offset in [0.,6.,13.,22.,33.]:
		var x:float=lerpf(0.,r.size.x+32.+r.size.y*slope,t)-offset
		var tail:=Vector2(x-slope*r.size.y,r.size.y)
		var head:=Vector2(x,0)
		if head.x<=0. or tail.x>=r.size.x:continue
		if tail.x<0.:tail=Vector2(0.,x/slope)
		if head.x>r.size.x:head=Vector2(r.size.x,(x-r.size.x)/slope)
		ui.draw_line(r.position+tail,r.position+head,Color(c,alpha*(.38 if offset==0. else .11)),
			2. if offset==0. else 8.,true)
	_glint(ui,r.position+Vector2(r.size.x*t,0),10.,c,alpha)


func _draw_cards(ui,r:Rect2,t:float,n:int) -> void:
	var origin:=r.get_center()-Vector2(124.,0.)
	var count:=clampi(n,1,3)
	for j in count:
		var u:=clampf((t-j*.14)/.72,0.,1.)
		if u<=0. or u>=1.:continue
		var alpha:=_opacity(u)
		var p:=origin.lerp(r.get_center()+Vector2(-18,22),smoothstep(0.,1.,u))
		p.y-=32.*sin(PI*u)
		var scale:float=(.65+.35*sin(PI*u))*(1.-.4*u)
		var verts:=PackedVector2Array()
		for uv in UV:
			var corner:Vector2=(uv-Vector2(.5,.5))*Vector2(38,57)*scale
			verts.append(p+corner.rotated(lerpf(-.44,.12,u)))
		# At this scale the full-size woven back would shimmer while rotating.
		# Keep its lapis panels, double gold line and central diamond instead.
		ui.draw_polygon(verts,PackedColorArray([Color("1c3f5d",alpha),Color("0b1b2e",alpha),
			Color("204160",alpha),Color("0c2033",alpha)]))
		verts.append(verts[0])
		ui.draw_polyline(verts,Color(GOLD,.82*alpha),1.2,true)
		var inner:=PackedVector2Array()
		for corner in verts:inner.append(corner.lerp(p,.17))
		ui.draw_polyline(inner,Color(GOLD,.53*alpha),1.,true)
		var diamond:=PackedVector2Array()
		for k in 5:diamond.append(verts[k%4].lerp(verts[k%4+1],.5).lerp(p,.58))
		ui.draw_polyline(diamond,Color(GOLD,.88*alpha),1.25,true)
		ui._jewel(p,2.5*scale,Color(IVORY,alpha))
	_glint(ui,origin+Vector2(55,-30),9.,GOLD,_opacity(t))


func _path(a:Vector2,z:Vector2,t:float) -> Vector2:
	# Lift short actions into a bow, and curve cross-table actions sideways.
	var swing:=Vector2(0,-52. if a.y<300 else 52.) if absf(a.y-z.y)<75. else Vector2(-40,0)
	return a.lerp(z,t)+swing*sin(t*PI)


# Short metal links use one continuous bent strip with a highlighted rim.
# The alternating width shows which ring passes behind its neighbour.
const LINK_POINTS := [
	Vector2(-1,0), Vector2(-.95,-.46), Vector2(-.79,-.85), Vector2(-.52,-1),
	Vector2(.52,-1), Vector2(.79,-.85), Vector2(.95,-.46), Vector2(1,0),
	Vector2(.95,.46), Vector2(.79,.85), Vector2(.52,1), Vector2(-.52,1),
	Vector2(-.79,.85), Vector2(-.95,.46), Vector2(-1,0)
]


func _ring(ui,p:Vector2,d:Vector2,r:Vector2,c:Color,alpha:float) -> void:
	if alpha<=.02:return
	var points:=PackedVector2Array()
	var x:=d*r.x
	var y:=Vector2(-d.y,d.x)*r.y
	for pt in LINK_POINTS:points.append(p+pt.x*x+pt.y*y)
	var width:=clampf(r.y*.54,2.1,5.4)
	ui.draw_polyline(points,Color(INK,alpha),width+2.5,true)
	ui.draw_polyline(points,Color(c,alpha),width,true)
	ui.draw_polyline(points.slice(1,7),Color(IVORY,alpha),1.2,true)


func chain_band(ui,r:Rect2,ribbon:bool) -> void:
	# A persistent collar also appears with animations disabled. Never cover
	# the ready/target ribbon, nor rotate the portrait to represent chaining.
	var y:=r.end.y-(42. if ribbon else 13.)
	var count:=9 if r.size.x>120. else 7
	var step:=r.size.x/count
	ui.draw_rect(Rect2(r.position.x,y-10.,r.size.x,20.),Color("19140cc5"))
	for j in count:
		var p:=Vector2(r.position.x+(j+.5)*step,y+2.5*sin(PI*(j+.5)/count))
		_ring(ui,p,Vector2.RIGHT,Vector2(step*.64,5.3 if j%2 else 2.6),Color("efb769"),1.)
	var center:=Vector2(r.get_center().x,y+1.)
	ui.draw_arc(center+Vector2(0,-2),5.2,PI,TAU,12,INK,4.8,true)
	ui.draw_arc(center+Vector2(0,-2),5.2,PI,TAU,12,IVORY,2.3,true)
	var lock:=Rect2(center-Vector2(8,2),Vector2(16,12))
	ui.draw_rect(lock.grow(1.5),INK)
	ui.draw_rect(lock,GOLD)
	ui.draw_circle(center+Vector2(0,3),2.2,INK)
	ui.draw_line(center+Vector2(0,3),center+Vector2(0,7),INK,2.)


func bind_flash(ui,r:Rect2,t:float,enter:bool) -> void:
	if t<0. or t>=1.22:return
	var a:=smoothstep(.0,.10,t)*(1.-smoothstep(.81,1.22,t))
	var close:=smoothstep(.04,.31,t)
	var bend:=1.-close if enter else close
	var c:=GOLD if enter else JADE
	var center:=r.get_center()+Vector2(0,23)
	var punch:=smoothstep(.18,.27,t)*(1.-smoothstep(.28,.58,t))
	ui.draw_rect(r.grow(3.+punch*3.),Color(c,a*.84),false,2.+2.*punch,true)
	for side in [-1.,1.]:
		var d:=Vector2.RIGHT.rotated(-.46-.22*bend)
		var p:Vector2=center+d*side*(15.+21.*bend)
		_ring(ui,p,d,Vector2(22.,10.)*(1.+.14*punch),c,a)
	if punch>0.:
		_glint(ui,center,18.*punch,c,punch)
		for k in 8:
			var v:=Vector2.RIGHT.rotated(k*PI*.25+.16)
			var p:=center+v*(8.+38.*smoothstep(.22,.59,t))
			ui.draw_line(p,p+v*7.*punch,Color(IVORY,punch),2.,true)


func _chain_point(a:Vector2,z:Vector2,s:float) -> Vector2:
	if absf(a.y-z.y)>75.:return _path(a,z,s)
	# Connect along the outer edge of a row, clear of the name / HP.
	var gutter:=80. if a.y<300. else 557.
	var bend:=Vector2(48.*signf(z.x-a.x),0)
	var start:=Vector2(a.x,gutter)+bend
	var end:=Vector2(z.x,gutter)-bend
	var u:=a.distance_to(start)
	var v:=start.distance_to(end)
	var w:=z.distance_to(end)
	var x:=s*(u+v+w)
	if x<u:return a.lerp(start,x/u)
	if x<u+v:return start.lerp(end,(x-u)/v)
	return end.lerp(z,(x-u-v)/w)


func _chain_span(ui,a:Vector2,z:Vector2,c:Color,head:float,tail:float,alpha:float) -> void:
	if a==z or alpha<.02:return
	var extra:=100. if absf(a.y-z.y)<75. else 0.
	var n:=clampi(ceili((a.distance_to(z)+extra)/18.),10,54)
	for i in n:
		var k:float=(i+.5)/n
		if k>head or k<tail:continue
		var p:=_chain_point(a,z,k)
		var d:=_chain_point(a,z,k-.01).direction_to(_chain_point(a,z,k+.01))
		var mask:=smoothstep(35.,52.,absf(p.y-332.))
		_ring(ui,p,d,Vector2(12.,5.9 if i%2 else 2.8),c,alpha*mask)


func bind_span(ui,a:Vector2,z:Vector2,age:float) -> void:
	if age<0. or age>1.42:return
	var head:=smoothstep(0.,.4,age)
	var fade:=1.-smoothstep(.76,1.42,age)
	_chain_span(ui,a,z,GOLD,head,0.,fade*.82)


func _relay_path(ui,a:Vector2,z:Vector2,t:float,c:Color) -> void:
	var head:=smoothstep(.0,CONTACT,t)
	var tail:=smoothstep(CONTACT,1.,t)
	_chain_span(ui,a,z,c,head,tail,_opacity(t))
	var flare:=smoothstep(.35,CONTACT,t)*(1.-smoothstep(CONTACT,.86,t))
	if flare>.02:
		ui.draw_arc(z,49.+9.*flare,0,TAU,32,Color(c,flare),3.5,true)


func _trail(ui,a:Vector2,z:Vector2,t:float,c:Color,attack:bool,relay:=false) -> void:
	# Wind up at the source and accelerate all the way to contact. The
	# taper catches the tip instead of gliding past a struck target.
	var charge:=smoothstep(0.,.135,t)*(1.-smoothstep(.15,.29,t))
	if charge>.02:
		var tip:=a+a.direction_to(z)*20.*charge
		ui.draw_circle(tip,22.*charge,Color(c,.25*charge))
		_glint(ui,tip,17.*charge,c,charge)
	var u:=clampf((t-.145)/(CONTACT-.145),0.,1.)
	var end:=u*(.42+.58*u)
	var start:=smoothstep(.21,.717,t)
	if end-start<.001:return
	var trail:=PackedVector2Array()
	var core:=PackedColorArray()
	var glow:=PackedColorArray()
	var edge:=PackedColorArray()
	var fade:=1.-smoothstep(CONTACT,.719,t)
	var alpha:=0.
	for j in 33:
		var k:=j/32.
		var progress:=lerpf(start,end,k)
		var point:=_chain_point(a,z,progress) if relay else _path(a,z,progress)
		trail.append(point)
		# A crossing passes behind the center row of played cards.
		var clear:=smoothstep(31.,45.,absf(point.y-332.))
		alpha=clear*(.1+.9*k)*fade
		core.append(Color(c.lerp(IVORY,.3+.7*k*k),alpha))
		edge.append(Color(c,alpha*.8))
		glow.append(Color(c,.29*alpha))
	ui.draw_polyline_colors(trail,glow,13. if attack else 9.,true)
	ui.draw_polyline_colors(trail,edge,6. if attack else 4.,true)
	ui.draw_polyline_colors(trail,core,2.6 if attack else 1.8,true)
	var p:=trail[-1]
	var dir:=trail[-3].direction_to(p)
	if attack and alpha>.03 and dir.length_squared()>.9:
		var wing:=dir.orthogonal()
		var h:=minf(33.,p.distance_to(trail[0])*.6)
		for side in [-1.,1.]:
			ui.draw_line(p-dir*h+wing*side*7.,p,Color(IVORY,.85*alpha),2.2,true)
			ui.draw_line(p-dir*(h+15.)+wing*side*8.,p-dir*h+wing*side*9.,Color(c,alpha*.77),1.6,true)
	_glint(ui,p,14. if attack else 11.,c,alpha)


func _use(ui,e:Dictionary,source:Rect2,target:Rect2,t:float,c:Color) -> void:
	var a:=source.get_center()
	var z:=target.get_center()
	var fade:=_opacity(t)
	if a!=z:
		if e.kind=="relay":_relay_path(ui,a,z,t,c)
		_trail(ui,a,z,t,c,e.kind=="relay" or e.caption in ["杀","火杀","雷杀","决斗","火攻"],e.kind=="relay")
	else:
		_sweep(ui,target,t,c)
	if e.kind=="stopped":
		# 设伏 cancels a declaration. The response is public, but a dodge
		# or healing animation would incorrectly signal a successful effect.
		for angle in [.78,-.78]:Cast._blade(ui,a,t,angle,BLOOD,.61)
	elif e.kind in ["use","follow"]:
		Cast.paint(ui,e.caption,source,target,t)
		if e.kind=="follow" or a==z or not Cast.FORMS.has(e.caption):return
	if e.caption!="":
		var motion=ui.get("motion")
		if motion!=null:
			for f in motion.flights:
				if f.seat==e.from and f.title==e.caption:
					fade*=smoothstep(motion.STAMP+.034,motion.TRAVEL,f.time)
					break
		if fade<.01:return
		var s:String=e.caption.left(5)
		var w:=maxf(66.,s.length()*19.+24.)
		var r:=Rect2(a+Vector2(-w*.5,25.-14.*_out(t)),Vector2(w,30.))
		ui.draw_rect(r,Color(INK,fade*.88))
		ui.draw_line(r.position,Vector2(r.end.x,r.position.y),Color(c,fade),1.2)
		ui.draw_line(Vector2(r.position.x,r.end.y),r.end,Color(c,fade),1.2)
		ui._word(s,r,19,Color(IVORY,fade),true)


# Pin the slash just past contact, then let the sparks and aftershock break
# away. This is a visual hold only, never a frame delay in the game logic.
func _impact(t:float) -> float:
	return .66*smoothstep(0.,.032,t)+.34*_out(clampf((t-.112)/.75,0.,1.))


func _damage(ui,p:Vector2,t:float,c:Color,amount:int) -> void:
	var u:=_impact(t)
	var a:=(1.-smoothstep(.22,.84,t))*smoothstep(0.,.028,t)
	if a<=.02:return
	var power:=clampf(1.+.13*(amount-1),1.,1.33)
	var hot:=a*(1.-smoothstep(.092,.42,t))
	ui.draw_circle(p,53.*u,Color(c,.30*a))
	ui.draw_circle(p,35.*u,Color(IVORY,.46*hot))
	# A broken rim and radial slivers leave the central value readable.
	for j in 4:
		var start:=.14+j*TAU/4.+u*.45
		ui.draw_arc(p,(38.+21.*u)*power,start,start+1.18,14,Color(c,.68*hot),3.,true)
		ui.draw_arc(p,(38.+21.*u)*power,start+.11,start+.73,10,Color(IVORY,.82*hot),1.5,true)
	if c==STORM:
		var arc:=PackedVector2Array([p+Vector2(10,-74),p+Vector2(-9,-41),p+Vector2(6,-47),
			p+Vector2(-7,-20),p+Vector2(4,-25),p])
		ui.draw_polyline(arc,Color(c,.42*a),12.,true)
		ui.draw_polyline(arc,Color(IVORY,a),3.2,true)
		for side in [-1.,1.]:
			var d:=Vector2(side,-1)
			var path:=PackedVector2Array([arc[3],p+Vector2(20,30)*d,p+Vector2(16,34)*d,
				p+Vector2(43,52)*d])
			ui.draw_polyline(path,Color(c,.75*a),5.,true)
			ui.draw_polyline(path,Color(IVORY,a),1.6,true)
	elif c==FIRE:
		for j in 6:
			var root:=p+Vector2(-30+j*12,18)
			var tip:=root+Vector2(9.*sin(j+7*t),-u*(57.+22.*cos(j*2.3)))
			var middle:=root.lerp(tip,.42)
			ui.draw_colored_polygon(PackedVector2Array([root+Vector2(-8,0),middle-Vector2(13,0),tip,
				middle+Vector2(4,0),root+Vector2(10,0)]),Color(c,.75*a))
			ui.draw_line(root,middle,Color(GOLD,a*.91),4.,true)
	else:
		var reach:=Vector2(62.,-57.)*u
		var width:=Vector2(6.,6.)*power
		ui.draw_colored_polygon(PackedVector2Array([p-reach,p-width,p+reach,p+width]),Color(c,.9*a))
		ui.draw_line(p-reach,p+reach,Color(IVORY,a),3.,true)
		for sign_x in [-1.,1.]:
			ui.draw_line(p-reach*.74+width*sign_x,p+reach*.86+width*sign_x*1.35,Color(IVORY,.81*a),1.4,true)
	# Seed-free spark paths keep combat effects independent of battle RNG.
	var drift:=_out(clampf((t-.112)/.78,0.,1.))
	for j in 16:
		var dir:=Vector2.from_angle(j*2.4)
		var at:=p+dir*minf(75.,(u*26.+drift*(22.+(j*17)%25))*power)
		at.y+=(-29. if c==FIRE else 18.)*drift*drift
		var tail:=at-dir*(10.+j%4*2.)*(1.-drift*.83)
		ui.draw_line(tail,at,Color(c,.54*a),4.*power,true)
		ui.draw_line(tail,at,Color(GOLD if j%2==0 else IVORY,a),1.6,true)
		if j%4==1:_glint(ui,at,5.*power,c,a)


func _ripple(ui,p:Vector2,t:float,c:Color,kind:String) -> void:
	var a:=_opacity(t)
	var radius:=15.+_out(t)*39.
	if kind=="dodge":
		var slip:=_out(clampf(t*1.45,0.,1.))
		radius=27.+29.*slip
		var flash:=smoothstep(0.,.046,t)*(1.-smoothstep(.065,.32,t))
		for i in 3:
			var phase:=i*TAU/3.+slip*2.35+t*.54
			ui.draw_arc(p,radius,phase,phase+1.68,18,Color(c,.33*a),9.,true)
			ui.draw_arc(p,radius,phase,phase+1.68,18,Color(c,a),3.6,true)
			ui.draw_arc(p,radius+5.,phase+.3,phase+1.59,14,Color(IVORY,.87*a),1.7,true)
			_glint(ui,p+Vector2.from_angle(phase+1.68)*radius,8.,c,a)
		var guard:=Vector2(37.,-36.)*(.74+slip*.4)
		ui.draw_line(p-guard,p+guard,Color(c,.70*flash),8.,true)
		ui.draw_line(p-guard,p+guard,Color(IVORY,flash),2.4,true)
	else:
		ui.draw_arc(p,radius,0,TAU,40,Color(c,.46*a),1.6,true)
		ui.draw_circle(p,radius*.8,Color(c,.17*a))
		for j in 7:
			var step:=fposmod(t+j*.36,1.)
			var point:=p+Vector2((j*37)%83-41,(step-.5)*(98. if kind=="loss" else -98.))
			_glint(ui,point,3.+4.*sin(step*PI),c,a*_opacity(step))


func _label(ui,e:Dictionary,p:Vector2,t:float,c:Color) -> void:
	var dodge:bool=e.kind=="dodge"
	var damage:bool=e.kind=="damage"
	var amount:String="闪" if dodge else ("+" if e.kind=="heal" else "−")+str(maxi(1,e.value))
	var a:=smoothstep(0.,.053,t)*(1.-smoothstep(.67,1.,t))
	var rise:=_out(clampf((t-.11)/.85,0.,1.))
	var center:=p+Vector2(-25. if e.lane else 5.,13.-28.*rise-(31. if e.lane else 0.))
	# Stable font metrics through the hold avoid shimmering at small sizes.
	var px:=35 if dodge else (43 if damage else 37)
	var x:=center.x-50.
	var y:float=center.y+ui.regular.get_ascent(px)-ui.regular.get_height(px)*.5
	var base:=Vector2(x,y).round()
	var fill:Color=c.lerp(IVORY,.48)
	if damage:fill=Color("ffb28f") if c==BLADE else c.lerp(IVORY,.64)
	ui.draw_string_outline(ui.regular,base+Vector2(1,3),amount,HORIZONTAL_ALIGNMENT_CENTER,100.,px,8,Color(INK,.82*a))
	ui.draw_string_outline(ui.regular,base,amount,HORIZONTAL_ALIGNMENT_CENTER,100.,px,6,Color(INK,.98*a))
	ui.draw_string_outline(ui.regular,base,amount,HORIZONTAL_ALIGNMENT_CENTER,100.,px,2,Color(c,a))
	ui.draw_string(ui.regular,base,amount,HORIZONTAL_ALIGNMENT_CENTER,100.,px,Color(fill,a))


func paint(ui,board,b) -> void:
	if _events.is_empty() or ui.passing_to>=0:return
	# Draw the cast before the consequence, even when both arrive in one frame.
	for cast in [true,false]:
		for e in _events:
			if e.age<=0. or cast!=(e.kind in ["use","follow","stopped","turn","draw","relay"]):continue
			var r:=_portrait(board,b,e.to)
			var c:=_tint(e)
			var t:float=e.age/LIFE[e.kind]
			match e.kind:
				"turn":_sweep(ui,r,t,GOLD)
				"draw":_draw_cards(ui,r,t,e.value)
				"use","follow","stopped","relay":_use(ui,e,_portrait(board,b,e.from),r,t,c)
				_:
					var p:=r.get_center()+Vector2(0,8)
					ui.draw_rect(r,Color(c,.15*_opacity(t)))
					if e.kind=="damage":_damage(ui,p,t,c,e.value)
					elif e.kind=="dodge":Cast.paint(ui,"闪",r,r,t)
					else:_ripple(ui,p,t,c,e.kind)
					_label(ui,e,p,t,c)
