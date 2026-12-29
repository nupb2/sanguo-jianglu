extends RefCounted
## Equipment entering a slot. All distances are relative to the portrait,
## and all movement is driven by the existing public play's normalized age.
const GearIcons = preload("res://gear_icons.gd")
const GOLD := Color("ffd381")
const IVORY := Color("fff6d5")
const JADE := Color("6ef1cd")
const ICE := Color("8cddff")
const FLAME := Color("ff8351")
const TINT := {
	"青釭剑":JADE, "青龙偃月刀":JADE, "丈八蛇矛":Color("aaaaff"),
	"寒冰剑":ICE, "古锭刀":Color("ffac59"), "朱雀羽扇":FLAME,
	"藤甲":Color("bce585"), "白银狮子":Color("c9e8ff"),
	"的卢":ICE, "绝影":Color("a9a8ff"), "爪黄飞电":Color("ffe66e"),
	"骅骝":JADE, "赤兔":FLAME, "大宛":Color("eeb371"), "紫骍":Color("e3adff")
}
static var _textures:Dictionary={}


# Use one high-resolution seal per title. The ordinary GearIcons.paint
# cache is keyed by exact pixel size, unsuitable for a continuous zoom.
static func _seal(ui,title:String,p:Vector2,size:float,alpha:float) -> void:
	if alpha<.01:return
	if not _textures.has(title):
		var image:=GearIcons.illustration(title)
		if image==null:return
		image.generate_mipmaps()
		_textures[title]=ImageTexture.create_from_image(image)
	var box:=Rect2(p-Vector2.ONE*size*.5,Vector2.ONE*size)
	ui.draw_texture_rect(_textures[title],box,false,Color(1,1,1,alpha))


static func _spark(ui,p:Vector2,axis:Vector2,width:float,c:Color) -> void:
	var wing:=axis.orthogonal().normalized()*width
	ui.draw_colored_polygon(PackedVector2Array([p+axis,p+wing,p-axis,p-wing]),c)


static func _glow(ui,points:PackedVector2Array,c:Color,a:float,w:=2.) -> void:
	ui.draw_polyline(points,Color(c,.25*a),w+5.,true)
	ui.draw_polyline(points,Color(c,a),w,true)


# A glint travels from the heel of the blade to its tip. Leave a narrow
# luminous core and let the heel catch up as the slash dissipates.
static func _cut(ui,p:Vector2,d:Vector2,t:float,c:Color,a:float,w:=4.) -> void:
	var front:=smoothstep(.16,.53,t)
	var tail:=smoothstep(.36,.91,t)
	if front-tail<.015:return
	var head:=p+d*lerpf(-63.,63.,front)
	var heel:=p+d*lerpf(-65.,58.,tail)
	var mid:=head.lerp(heel,.44)
	_spark(ui,mid,(head-heel)*.5,w*2.,Color(c,a*.25))
	_spark(ui,mid,(head-heel)*.5,w,Color(c,a))
	ui.draw_line(heel,head,Color(IVORY,.95*a),1.6,true)


static func _arrow(ui,tail:Vector2,tip:Vector2,c:Color,a:float,w:=4.) -> void:
	var d:=tail.direction_to(tip)
	var wing:=d.orthogonal()*w
	var base:=tip-d*w*2.6
	ui.draw_line(tail,base,Color(c,.29*a),5.,true)
	ui.draw_line(tail,base,Color(IVORY,a),1.7,true)
	ui.draw_colored_polygon(PackedVector2Array([tip,base+wing,base-wing]),Color(c,a))


static func _weapon(ui,title:String,p:Vector2,t:float,c:Color,a:float) -> void:
	var k:=smoothstep(.16,.63,t)
	var out:=smoothstep(.34,.90,t)
	var d:=Vector2(.707107,-.707107)
	match title:
		"诸葛连弩","麒麟弓":
			var bow:=title=="麒麟弓"
			if bow:
				var recoil:=smoothstep(.19,.42,t)
				ui.draw_arc(p-d*14.,50.,-2.13,.56,24,Color(GOLD,a),3.,true)
				_glow(ui,PackedVector2Array([p+d.orthogonal()*49.,p+d*lerpf(-36.,9.,recoil),p-d.orthogonal()*49.]),IVORY,a*.75,1.3)
			for n in (1 if bow else 3):
				var u:=smoothstep(.12+n*.08,.51+n*.08,t)
				if u<=0.:continue
				var tip:=p+d*lerpf(-12.,68.,u)+d.orthogonal()*(0. if bow else 14.*(n-1))
				_arrow(ui,tip-d*(55. if bow else 38.),tip,c,a,6. if bow else 4.)
		"雌雄双股剑":
			_cut(ui,p,d,t,GOLD,a)
			_cut(ui,p,Vector2(-d.x,d.y),t-.10,JADE,a)
		"青釭剑":
			_cut(ui,p,d,t,c,a,3.)
			for side in [-1.,1.]:
				var q:Vector2=p+d.orthogonal()*side*(7.+17.*out)
				_glow(ui,PackedVector2Array([q-d*31.,q+d.orthogonal()*side*34.,q+d*31.]),c,a*(1.-out))
		"青龙偃月刀","古锭刀":
			var long_blade:=title=="青龙偃月刀"
			var start:=.88 if long_blade else 2.96
			var sweep:=4.50 if long_blade else 3.68
			var tip:=start+sweep*k
			var heel:=start+sweep*out*.93
			var r:=42.+12.*k
			ui.draw_arc(p,r,heel,tip,36,Color(c,a*.25),14.,true)
			ui.draw_arc(p,r,heel,tip,36,Color(c,a),6. if long_blade else 4.,true)
			ui.draw_arc(p,r+3.,heel,tip,36,Color(IVORY,a),1.6,true)
			_spark(ui,p+Vector2.from_angle(tip)*r,Vector2(0,9),4.,Color(IVORY,a))
		"丈八蛇矛":
			var wave:=PackedVector2Array()
			for i in 25:
				var x:=i/24.
				wave.append(p+d*lerpf(-53.,-37.+98.*k,x)+d.orthogonal()*sin(x*TAU*1.4-k*PI)*10.)
			_glow(ui,wave,c,a,3.)
			_spark(ui,wave[-1],d*12.,4.,Color(IVORY,a))
		"贯石斧":
			_cut(ui,p,Vector2.DOWN,t,c,a,8.)
			for side in [-1.,1.]:
				var q:=p+Vector2(0,41)
				_glow(ui,PackedVector2Array([q,q+Vector2(21.*side*out,10.),q+Vector2(34.*side*out,4.),q+Vector2(59.*side*out,11.)]),c,a)
				for j in 3:
					var chip:=Vector2(side*(20.+14.*j)*out,12.*out-(24.+9.*j)*sin(PI*out))
					_spark(ui,q+chip,Vector2(side*3.,4.),3.,Color(IVORY,a))
		"方天画戟":
			_arrow(ui,p+Vector2.DOWN*45.,p+Vector2.UP*(14.+53.*k),c,a,7.)
			for side in [-1.,1.]:
				var q:=p+Vector2(side*36.,-39.*k)
				_glow(ui,PackedVector2Array([q+Vector2(0,47),q+Vector2(15*side,25),q+Vector2(0,-8)]),IVORY,a,3.)
		"寒冰剑":
			_cut(ui,p,Vector2(-d.x,d.y),t,c,a)
			for n in 6:
				var ray:=Vector2.from_angle(n*PI/3.+.3)
				_spark(ui,p+ray*(29.+26.*out),ray*12.,4.,Color(c,a))
				_spark(ui,p+ray*(29.+26.*out),ray*8.,1.7,Color(IVORY,a))
		"朱雀羽扇":
			for n in range(-3,4):
				var ray:=Vector2.from_angle(-PI*.5+n*.43*k)
				var stem:=p+Vector2.DOWN*11.
				var mid:=stem+ray*42.
				_spark(ui,mid,ray*29.,7.,Color(GOLD if n%2 else c,a*.88))
				ui.draw_line(stem,mid+ray*22.,Color(IVORY,a),1.5,true)


static func _armor(ui,title:String,p:Vector2,t:float,c:Color,a:float) -> void:
	var k:=smoothstep(.12,.53,t)
	var r:=27.+25.*k+5.*smoothstep(.48,.93,t)
	match title:
		"八卦阵":
			ui.draw_arc(p,r-8.,0.,TAU,48,Color(GOLD,a),1.5,true)
			for i in 8:
				var d:=Vector2.from_angle(i*PI*.25+(k-1.)*.83)
				var wing:=d.orthogonal()*10.
				for n in 3:
					var q:=p+d*(r+5.*(n-1))
					ui.draw_line(q-wing,q+wing,Color(GOLD,a),3.,true)
					if i & (1<<n):ui.draw_line(q-wing*.20,q+wing*.20,Color("172d39",a),3.4,true)
		"仁王盾":
			if k<.02:return
			for side in [-1.,1.]:
				var width:float=side*50.*k
				var pts:=PackedVector2Array([p+Vector2(0,-53),p+Vector2(width,-38),p+Vector2(width*.78,20),p+Vector2(0,58)])
				ui.draw_colored_polygon(pts,Color(ICE,.18*a))
				_glow(ui,pts,c,a,3.)
		"藤甲":
			for n in 4:
				var width:=smoothstep(.04+.055*n,.45+.055*n,t)*53.
				var q:=p+Vector2(0.,15.*n-27.)
				_glow(ui,PackedVector2Array([q+Vector2(-width,0),q+Vector2(0,23),q+Vector2(width,0)]),GOLD,a,3.)
				for side in [-1.,1.]:
					_spark(ui,q+Vector2(side*width,0),Vector2(side*6.,-8.),4.,Color(c,a))
		"白银狮子":
			for n in 14:
				var ray:=Vector2.from_angle(n*TAU/14.+PI*.5)
				_spark(ui,p+ray*(r-6.),ray*(10. if n%2 else 16.),6.,Color(IVORY if n%2 else c,a))
			ui.draw_arc(p,r-11.,0.,TAU,48,Color(IVORY,a),2.,true)


static func _gallop(ui,title:String,p:Vector2,t:float,c:Color,a:float) -> Vector2:
	var k:=smoothstep(.09,.49,t)
	var u:=smoothstep(.36,.92,t)
	var center:=p+Vector2(36.*(1.-k)-7.*u,5.-16.*sin(k*PI)-4.*sin(u*TAU))
	var dust:=p+Vector2(0,33.)
	for i in 3:
		var tail:=p+Vector2(64.,float(i-1)*23.+4.*sin(t*TAU+i))
		var tip:=center+Vector2(-35.-11.*i,12.*(i-1))
		_spark(ui,tail.lerp(tip,.5),(tip-tail)*.5,2.8,Color(c,a))
	if title=="绝影":
		_seal(ui,title,center+Vector2(29,-8),45.,a*.36)
	elif title=="爪黄飞电":
		_glow(ui,PackedVector2Array([p+Vector2(48,-45),p+Vector2(17,-7),p+Vector2(47,-13),dust+Vector2(8.-27.*u,10)]),c,a,3.)
	elif title=="的卢":
		for i in 2:
			var wave:=PackedVector2Array()
			for j in 17:
				var ray:=Vector2.from_angle(-.4+(PI+.8)*j/16.)
				wave.append(dust+Vector2(0,11*i)+ray*Vector2(21.+37.*u,8.+5.*u))
			ui.draw_polyline(wave,Color(c,.85*a),2.,true)
	else:
		for i in 5:
			var q:=dust+Vector2(-42.+21.*i+16.*u,7.*u-6.*sin(PI*u+i))
			match title:
				"赤兔":_spark(ui,q,Vector2(6,-10.-7.*sin(t*TAU+i)),4.,Color(c if i%2 else GOLD,a))
				"大宛":ui.draw_circle(q,3.+float(i%3)*2.,Color(c,a*.72))
				"紫骍":_spark(ui,q,Vector2(0,8),5.,Color(c,a))
				"骅骝":_spark(ui,q,Vector2(9,-6).rotated(u*PI),4.,Color(c,a))
	return center


static func paint(ui,title:String,r:Rect2,t:float) -> void:
	if t<=0. or t>=1. or not GearIcons.has_icon({"name":title}):return
	var p:=r.get_center()
	var c:Color=TINT.get(title,GOLD)
	var a:=smoothstep(.04,.26,t)*(1.-smoothstep(.57,.96,t))
	var hit:=smoothstep(.24,.36,t)*(1.-smoothstep(.37,.62,t))
	var center:=p
	if a>.01:
		ui.draw_circle(p,54.,Color("06161a",a*.34))
		ui.draw_circle(p,40.+hit*10.,Color(c,hit*.24))
		if title in GearIcons.WEAPONS:_weapon(ui,title,p,t,c,a)
		elif title in GearIcons.ARMOR:_armor(ui,title,p,t,c,a)
	if title in GearIcons.MOUNTS and t>=.05:center=_gallop(ui,title,p,t,c,a)
	var alpha:=smoothstep(.22,.36,t)*(1.-smoothstep(.73,.99,t))
	var size:=56.+11.*hit-23.*(1.-alpha)
	if alpha>.01:
		ui.draw_circle(center+Vector2(0,3),size*.53,Color("071619",.7*alpha))
		_seal(ui,title,center,size,alpha)
		ui.draw_arc(center,size*.5+1.,0.,TAU,40,Color(IVORY,.8*hit),1.6,true)
