extends RefCounted
## Public resolutions occupy the history strip. Never hold a hand or a
## judgment card here, just the public label and final judgment mark.
const LIFE:=2.65
const PAPER:=Color("fff1d2")
const INK:=Color("0a1b21")
const RED:=Color("ffac8b")
const GOLD:=Color("efca80")
const MINT:=Color("92e7cb")
const BLUE:=Color("aad4ef")
var recent:Array[Dictionary]=[]


func _chain_result(b,kind:String,source:int,target:int,title:String,zone:String,detail:String) -> void:
	var spread:=kind=="spread"
	var entering:=kind=="link"
	# One compact receipt per result. Do not add a second portrait to the
	# ribbon until it has actually cleared any pending counter or redirect.
	var event:Dictionary={}
	if not recent.is_empty():
		var previous:Dictionary=recent.back()
		if previous.source==source and previous.get("chain","")==zone and (previous.kind=="spread")==spread and previous.age<.18 and target not in previous.targets:
			event=previous
	if event.is_empty():
		var source_name:String=b._name(source)
		var headline:=source_name+"   ·   "+title
		if spread:headline=zone+"传导   ·   起点 "+source_name
		elif zone!="连环":headline=source_name+"   ·   "+zone+"伤害"
		event={"kind":kind,"source":source,"target":target,"title":title,"age":0.,
				"chain":zone,"tag":"传" if spread else ("连" if entering else "解"),
				"line":headline,"targets":[],"joined":[],"summary":[],"effect":"","tint":GOLD}
		recent.append(event)
		if recent.size()>2:recent.pop_front()
	var name:String=b._name(target)
	event.targets.append(target)
	event.joined.append(entering)
	if spread:
		event.tint=Color("ffb078") if zone=="火焰" else Color("becaff")
		event.summary.append(name+"−"+detail)
	else:
		event.summary.append(name+" "+detail)
		if event.joined.has(true):
			event.tag="连" if not event.joined.has(false) else "链"
			event.tint=GOLD
		else:event.tint=MINT
	event.effect=("　" if event.summary.size()>2 else "   ·   ").join(event.summary)
	event.age=0.


func push(b,kind:String,source:int,target:int,title:String,zone:String,detail:String,mark:String) -> void:
	if target<0 or target>=6:return
	if kind in ["link","unlink","spread"]:
		_chain_result(b,kind,source,target,title,zone,detail)
		return
	var actor:String=b._name(source) if source>=0 else ""
	var victim:String=b._name(target)
	var effect:=detail
	var tag:={"铁索连环":"连","乐不思蜀":"乐","兵粮寸断":"兵","奇制":"奇","旋风":"旋","陷嗣":"逆","过河拆桥":"拆","顺手牵羊":"顺"}.get(title,"计") as String
	var tint:=GOLD if tag=="兵" else RED
	var line:=victim+"   ·   "+title
	match kind:
		"discard","take":
			var take:=kind=="take"
			line=actor+"  →  "+victim+"   ·   "+title
			if take:tint=BLUE
			if zone=="手牌":
				var count:int=b.hands[target].size()
				effect="%s手牌  %d → %d"%[victim,count+1,count]
				if take:effect+="   ·   "+actor+" 获得 1 张"
				elif not b.discard.is_empty():effect+="   ·   弃置"+b.discard.back().name
			else:
				effect=("获得" if take else "拆除")+detail.replace(" · ","区的")
		"place":
			line=actor+"  →  "+victim+"   ·   "+title
			effect="已置入判定区   ·   等待判定"
		"pass","skip":
			if kind=="pass":tint=MINT
			effect="判定 "+mark+"   ·   "+(detail+"阶段" if kind=="skip" else detail.replace("正常","照常"))
		"cancel":
			tint=MINT
			effect="无懈可击   ·   已抵消"
		_:return
	# A phase can resolve both delayed effects before the next paint.
	# Supersede a placement once its card has actually left the zone.
	if kind in ["pass","skip","cancel"] or zone=="判定":
		for i in range(recent.size()-1,-1,-1):
			var old:=recent[i]
			if old.target==target and old.kind in ["skip","pass","cancel"] and kind in ["skip","pass","cancel"]:
				# Keep consecutive verdicts together long enough to read both.
				old.age=minf(old.age,.6)
			if old.kind=="place" and old.target==target and (title==old.title or old.title in detail):recent.remove_at(i)
	recent.append({"kind":kind,"source":source,"target":target,"title":title,"tag":tag,
		"tint":tint,"line":line,"effect":effect,"age":0.})
	if recent.size()>2:recent.pop_front()


# Only receive committed public results, never a privately selected card.
func reveal(b,seat:int,title:String,detail:String) -> void:
	recent.append({"kind":"reveal","source":seat,"target":seat,"title":title,
		"tag":"拼" if title in ["驱虎","密诏"] else "示","tint":GOLD,
		"line":b._name(seat)+"   ·   "+title,"effect":detail,"age":0.})
	if recent.size()>2:recent.pop_front()


func tick(dt:float) -> void:
	for e in recent:e.age+=dt
	while not recent.is_empty() and recent.front().age>=LIFE:recent.pop_front()


func _banner(ui,e:Dictionary,x:float) -> void:
	var c:Color=e.tint
	var t:float=e.age if ui.pace!=2 else 1.
	var a:=1.-smoothstep(LIFE-.21,LIFE,t)
	var shift:=11.*(1.-smoothstep(0.,.17,t))
	var r:=Rect2(x+shift,300,459,63)
	ui._fade(r,Color(INK,a),Color("183036",a))
	ui.draw_rect(r,Color(c,.78*a),false,1.3)
	var seal:=Rect2(r.position+Vector2(8,8),Vector2(47,47))
	ui.draw_rect(seal,Color(c,a))
	ui.draw_rect(seal.grow(-3),Color(INK,.55*a),false,1.1)
	ui._word(e.tag,seal,31,Color(INK,a),true)
	var left:=r.position+Vector2(69,1)
	ui._word(e.line,Rect2(left,Vector2(380,26)),16,Color(PAPER,a),false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word(e.effect,Rect2(left+Vector2(0,25),Vector2(381,34)),21,Color(c,a),false,HORIZONTAL_ALIGNMENT_LEFT)
	if ui.pace!=2:ui.draw_line(Vector2(r.position.x,363),Vector2(r.end.x-459.*t/LIFE,363),Color(c,a),2.)


func paint(ui,b,board,skill:bool) -> void:
	if skill:
		_banner(ui,recent.back(),893.)
		return
	var all_plays:Array=ui.plays.plays
	var prior:Array=all_plays.slice(-2) if recent.size()==1 else []
	var x:=720.-(recent.size()*477.+prior.size()*222.-18.)*.5
	for j in prior.size():
		ui.plays._ticket(ui,b,board,prior[j],Rect2(x,302,204,60),j==prior.size()-1)
		x+=222.
	for e in recent:
		_banner(ui,e,x)
		x+=477.


func accents(ui,b,board) -> void:
	if ui.pace==2:return
	for e in recent:
		var t:float=e.age
		if e.has("chain"):
			if e.kind=="spread":continue
			var ends:=[]
			for k in e.targets.size():
				var seat:int=e.targets[k]
				# A rapid unbind or an elemental discharge supersedes the latch.
				if b.hp[seat]<=0 or b.chained[seat]!=e.joined[k]:continue
				var face:Rect2=ui.fx._portrait(board,b,seat)
				if e.joined[k]:ends.append(face.get_center())
				ui.fx.bind_flash(ui,face,t-.12*k,e.joined[k])
			if ends.size()==2:ui.fx.bind_span(ui,ends[0],ends[1],t-.15)
			continue
		if t>.94 or e.kind=="reveal":continue
		var c:Color=e.tint
		var r:Rect2=ui.fx._portrait(board,b,e.target)
		var fade:=1.-smoothstep(.57,.94,t)
		var pulse:=1.-smoothstep(.1,.38,t)
		ui.draw_rect(r.grow(3.+pulse*4.),Color(c,fade*.88),false,2.+pulse*2.,true)
		if e.kind not in ["take","discard"] or t>.60:continue
		# A face-down transfer is visible even if a loss skill replaces
		# the missing card before the next visible hand count.
		var from:=r.get_center()
		var dest:=from+Vector2(62,54)
		if e.kind=="take" and e.source>=0:dest=ui.fx._portrait(board,b,e.source).get_center()
		var u:=smoothstep(.045,.56,t)
		var p:=from.lerp(dest,u)-Vector2(0,69.*sin(u*PI))
		var a:=smoothstep(0.,.065,t)*(1.-smoothstep(.43,.6,t))
		if e.kind=="take":
			var tail:=from.lerp(dest,maxf(0.,u-.085))
			tail.y-=69.*sin(maxf(0.,u-.085)*PI)
			ui.draw_line(tail,p,Color(c,.52*a),4.,true)
		var box:=Rect2(p-Vector2(19,26),Vector2(38,52))
		ui.draw_rect(box,Color(INK,a))
		ui.draw_rect(box,Color(c,a),false,2.)
		ui.draw_rect(box.grow(-4),Color(c,.6*a),false,1.)
		ui._word(e.tag,box,24,Color(c,a),true)
		if e.kind=="discard":
			var v:=Vector2(28,-23)*smoothstep(.16,.3,t)
			ui.draw_line(p-v,p+v,Color(c,a),3.8,true)
