extends RefCounted
## A read-only layout in the hand strip. Reuse the displayed ordering and
## never copy private card faces across seat changes.
var opened:=false


func allowed(ui) -> bool:
	return ui.mode=="duel" and ui.b!=null and ui.board!=null and ui.passing_to<0 \
		and ui.b.winner<0 and not ui.board._opening_choice(ui.b) \
		and (ui.b.controller()==ui.board.viewer if ui.local_duel else ui.board.viewer==0)


func close() -> void:
	opened=false


func toggle(ui) -> void:
	if opened:close()
	elif allowed(ui):
		ui.board.layout.abort(ui.board)
		opened=true
	else:return
	ui._set_hover("")
	ui._hide_tip()
	ui.areas.clear()
	ui.tip_areas.clear()
	ui._plan_advance()
	ui._update_processing()


func paint(ui) -> void:
	if not allowed(ui):return
	var b=ui.b
	var board=ui.board
	ui.draw_rect(Rect2(51,571,1338,42),Color("092027ee"))
	ui._jewel(Vector2(65,592),3,board.GOLD)
	ui._word("我方手牌",Rect2(80,571,114,42),22,board.GOLD,true)
	ui._word("对局已暂停    ·    松开 Q 收起    ·    悬停看牌效",Rect2(215,571,748,42),17,board.SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
	ui._press("table","牌桌详情",Rect2(1108,573,132,38),false,17)
	ui._press("fold","收起手牌",Rect2(1252,573,132,38),true,17)
	# Exactly one row per teammate, sharing the same display order.
	var y:=623.
	for row in 3:
		var seat:int=board.viewer*3+row
		var pos:Array=board.layout.indices(b,seat)
		var count:=pos.size()
		var selected:bool=board._hand_id(b)==seat
		var tint:Color=board.GOLD if selected else board.SOFT
		var height:=79.
		var center:=y+height*.5
		ui.draw_rect(Rect2(26,y,1054,height),Color("1a373be6") if selected else Color("0c2228bf"))
		ui.draw_rect(Rect2(26,y,4,height),tint if selected else Color("435d5e"))
		ui._word(board.ROLES[row],Rect2(35,center-24,67,22),15,tint)
		ui._word("%d 张"%count,Rect2(103,center-24,56,22),15,board.SOFT)
		ui._word(b._name(seat),Rect2(35,center-4,127,29),23,board.SILK,true)
		if count==0:
			ui._word("已阵亡" if b.hp[seat]<=0 and b.dying!=seat else "暂无手牌",Rect2(197,y,164,height),19,board.SOFT)
		else:
			var slots:Array[Rect2]=board.layout.grid(count,Rect2(166,y+4,908,height-8))
			for n in count:
				var idx:int=pos[n]
				var key:="peek_%d_%d"%[seat,idx]
				ui.tip_areas[key]=slots[n]
				board._compact_face(ui,b.hands[seat][idx],slots[n],"",false,ui.tip_key==key)
		y+=height+8.
