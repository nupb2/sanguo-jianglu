extends RefCounted
## Visual order only. Never reorder the engine hand or the prompt indices.
const LEFT:=268.
const RIGHT:=1080.
var order:Dictionary={}
var source_id:=-1
var origin:=Vector2.ZERO
var moving:=false
var double_click:=false
var drop_index:=-1
var aiming:=false

func indices(b,seat:int) -> Array:
	var hand:Array=b.hands[seat]
	var by_id:={}
	for j in hand.size():by_id[hand[j].id]=j
	var ids:Array=order.get(seat,[]).filter(func(id):return by_id.has(id))
	for id in by_id:
		if id not in ids:ids.append(id)
	order[seat]=ids
	return ids.map(func(id):return by_id[id])

func organize(b,seat:int) -> void:
	var positions:=indices(b,seat)
	var groups:=["基本","普通锦囊","延时锦囊","武器","防具","进攻坐骑","防御坐骑"]
	var names:Array=b.Cards.DATA.keys()
	var by_id:={}
	for i in positions:
		var c:Dictionary=b.hands[seat][i]
		by_id[c.id]=groups.find(c.kind)*10000+names.find(c.name)*100+["红桃","方块","黑桃","梅花"].find(c.suit)*20+["A","2","3","4","5","6","7","8","9","10","J","Q","K"].find(str(c.rank))
	order[seat].sort_custom(func(a,b_id):return by_id[a]<by_id[b_id])

# Every face keeps its own click area, in the same order as normal play.
static func gap(count:int) -> float:
	if count<=4:return 15.
	if count<=8:return 8.
	if count<=12:return 6.
	if count<=19:return 4.
	if count<=32:return 3.
	return 1.


func grid(count:int,area:Rect2,full:=false) -> Array[Rect2]:
	var result:Array[Rect2]=[]
	if count<=0:return result
	var space:=gap(count) if full else minf(5.,gap(count))
	var w:=minf(138. if full else 120.,(area.size.x+space)/count-space)
	var y:=area.position.y+(14. if full else 0.)
	var h:=191. if full else area.size.y
	for n in count:result.append(Rect2(area.position.x+n*(w+space),y,w,h))
	return result


# Moving between a normal hand and a short preview must not obscure the controls.
# Keep the natural lift and settle, and preserve the origin for the play flight.
func place(motion,id:int,slot:Rect2,goal:Rect2,idx:int) -> Rect2:
	if motion==null or not motion.enabled:return goal
	var compact:=slot.size.y<180.
	var previous:Rect2=motion.cards.get(id,Rect2())
	if compact:
		var lift:=4. if slot.size.y>=60. else 1.
		if previous.size!=slot.size or previous.position.x!=slot.position.x or absf(previous.position.y-slot.position.y)>7.:
			motion.cards[id]=Rect2(slot.position+Vector2(0,lift),slot.size)
			motion.tracks.erase(id)
	elif previous.has_area() and previous.size.y<180.:
		motion.cards.erase(id)
		motion.tracks.erase(id)
	return motion.face(id,goal,idx)


func reset() -> void:
	source_id=-1
	moving=false
	drop_index=-1
	aiming=false

func abort(board) -> void:
	if moving and board!=null:board._clear_pick()
	reset()

func _position(b) -> int:
	if b.active<0 or source_id<0:return -1
	return b.hands[b.active].find_custom(func(c):return c.id==source_id)

func _under(ui,pt:Vector2) -> int:
	for k in ui.tip_areas:
		if k.begins_with("card_") and ui.tip_areas[k].has_point(pt-ui.origin):
			return k.get_slice("_",1).to_int()
	return -1

# Release can arrive without a final motion event, especially at low frame rates.
func _move(ui,idx:int,pos:Vector2) -> void:
	if not moving and origin.distance_to(pos)<10:return
	moving=true
	var board=ui.board
	aiming=(pos.y-ui.origin.y<652 and board._playable(ui.b,idx))
	if aiming and ui.b.hands[ui.b.active][idx].name in board.GLOBALS:
		# A group card needs a direction, never a character target.
		aiming=false
		if board.selected>=0:board._clear_pick()
	elif aiming and board.selected!=idx:
		board._clear_pick()
		board.selected=idx
	elif not aiming and board.selected>=0:board._clear_pick()
	drop_index=_under(ui,pos)

func input(ui,e:InputEvent) -> bool:
	var board=ui.board
	var b=ui.b
	if not board._is_turn(b) or b.winner!=-1:
		reset()
		return false
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		var j:=_under(ui,e.position)
		if j<0 or j>=b.hands[b.active].size():return false
		source_id=b.hands[b.active][j].id
		double_click=e.double_click
		origin=e.position
		return true
	if source_id<0:return false
	var idx:=_position(b)
	if idx<0:
		reset()
		return false
	if e is InputEventMouseMotion:
		_move(ui,idx,e.position)
		ui._set_hover(ui._hit(e.position))
		ui.queue_redraw()
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
		_move(ui,idx,e.position)
		var moved:=moving
		var was_double:=double_click
		var was_aiming:=aiming
		var hit:=_under(ui,e.position)
		var target:=hovered_target(ui,b) if moved and was_aiming else -1
		reset()
		if not moved:
			if board._playable(b,idx):ui._dispatch("card_%d"%idx,was_double)
		elif hit>=0 and hit!=idx:
			board._clear_pick()
			var positions:=indices(b,b.active)
			var at:int=positions.find(idx)
			if at>=0 and hit in positions:order[b.active].insert(positions.find(hit),order[b.active].pop_at(at))
		elif e.position.y-ui.origin.y<652 and b.hands[b.active][idx].name in board.GLOBALS and board._playable(b,idx):
			ui._dispatch("card_%d"%idx)
		elif was_aiming and board.selected==idx:
			if target>=0:ui._dispatch("unit_%d"%target)
			else:board._clear_pick()
		ui._schedule()
		ui.queue_redraw()
		return true
	return false

func hovered_target(ui,b) -> int:
	if not aiming:return -1
	for seat in ui.board._targets(b):
		if ui.tip_areas.get("unit_%d"%seat,Rect2()).has_point(ui.pointer-ui.origin):return seat
	return -1

func paint(ui,b) -> void:
	if not moving or source_id<0:return
	var idx:=_position(b)
	if idx<0:return
	var p:Vector2=ui.pointer-ui.origin
	var c:Dictionary=b.hands[b.active][idx]
	var tint:Color=ui.GOLD
	if aiming:
		var seat:=hovered_target(ui,b)
		if seat>=0:
			tint=Color("ff9876") if ui.board._mine(seat) and c.name in b.ATTACKS else Color("99e8c4")
			ui.draw_rect(ui.tip_areas["unit_%d"%seat].grow(5),tint,false,2.)
		ui.draw_dashed_line(origin-ui.origin,p,Color(tint,.75),2.,10.,true,true)
	elif drop_index>=0 and drop_index!=idx:
		var target:Rect2=ui.tip_areas["card_%d"%drop_index]
		ui.draw_rect(target.grow(4),ui.GOLD,false,3.)
	var area:=Rect2(clampf(p.x-57,4,1320),clampf(p.y-62,3,844),114,42)
	ui.draw_rect(area,Color("102329f5"))
	ui.draw_rect(area,tint,false,2.)
	var target:=hovered_target(ui,b)
	ui._word(b._name(target) if target>=0 else c.name,area,21,tint,true)
