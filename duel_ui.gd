extends RefCounted
## Battle presentation only. All valid moves and their effects come from battle.gd.

const GOLD := Color("e1c184")
const SILK := Color("f8ebcf")
const SOFT := Color("b3c6c2")
const VERMILION := Color("f4a287")
const JADE := Color("8ed8bf")
const EDGE := Color("847458")
const ATTACK := Color("863e29")
const GUARD := Color("1b625e")
const ORDER := Color("3e526c")
const ROLES := ["先锋A", "主将", "先锋B"]
const Cards = preload("res://cards.gd")
const GearIcons = preload("res://gear_icons.gd")
const PORTRAIT_CENTER := Vector2(72,72)
const Hand=preload("res://hand_layout.gd")
const HAND_LEFT:=Hand.LEFT
const HAND_RIGHT:=Hand.RIGHT
const HAND_WIDTH := HAND_RIGHT-HAND_LEFT
const CHOICE_SIZE := 6
const SPEAR := 9999
const RED_SUIT := Color("ab3722")
const BLACK_SUIT := Color("16222a")

const GLOBALS := ["南蛮入侵","万箭齐发","桃园结义","五谷丰登"]
var reply=preload("res://reply_ui.gd").new()
var support=preload("res://team_response.gd").new()
var selected := -1
var motion
var direct_self:=true
var layout=Hand.new()
var confirm_mode:=false
var staged:=-1
var reserved:Array=[]
var chain_first:=-1
var _look := 1
var _last_active := -9
var _last_side := -1
var _last_owner := -1
var _skill_slot := Rect2(25,786,111,44)
var _rebel_slot := Rect2(25,786,111,44)
var _detail := -1
var _choice_page := 0
var _last_prompt:Dictionary = {}
var _zone_cards := {}
var viewer: int = 0:
	set(value):
		viewer = clampi(value,0,1)
		_look = _commander()
		_last_active = -9
		_last_side = -1
		_last_owner = -1
		_last_prompt = {}
		_clear_pick()


func _commander() -> int:
	return 3 * viewer + 1


func _mine(seat: int) -> bool:
	return seat >= 3 * viewer and seat < 3 * viewer + 3


func _player(team: int) -> String:
	return "玩家一" if team == 0 else "玩家二"


func _is_turn(b) -> bool:
	return b.pending.is_empty() and b.side == viewer and b.winner == -1 and _mine(b.active)


func _responding(b) -> bool:
	return b.winner == -1 and not b.pending.is_empty() and b.controller() == viewer


func _opening_choice(b) -> bool:
	return b.winner == -1 and b.pending.get("kind","") == "opener"


func _first_turn(b) -> bool:
	return b.round_no == 1 and not b.acted.has(true)


func _clear_pick() -> void:
	chain_first = -1
	staged = -1
	reserved.clear()
	selected = -1
	_detail = -1


func _hand_id(b) -> int:
	# An interrupt has separate controls. Keep the current hand on screen.
	if support.active(self,b):
		if _mine(b.active):return b.active
		if _mine(_last_owner) and (b.hp[_last_owner]>0 or b.dying==_last_owner):return _last_owner
	if _responding(b) and _mine(b.pending.seat):
		var owner:int=b.pending.context.get("hand_seat",-1)
		if b.pending.kind=="zone" and _mine(owner):return owner
		return b.pending.seat
	if _is_turn(b): return b.active
	if _mine(_look) and (b.hp[_look]>0 or b.dying==_look): return _look
	var main := _commander()
	for i in [main,main-1,main+1]:
		if b.hp[i] > 0: return i
	return main


func _sync(b) -> void:
	support.sync(self,b)
	if b.active != _last_active or b.side != _last_side or not is_same(_last_prompt,b.pending):
		_last_active = b.active
		_last_side = b.side
		_last_prompt = b.pending
		_choice_page = 0
		_clear_pick()
		if _is_turn(b):
			_look = b.active
		elif _responding(b) and not support.active(self,b):
			_look = b.pending.seat
		elif b.side == viewer and b.active == -1 and b.winner == -1 and b.pending.is_empty():
			var choices:Array = b.available()
			if _look not in choices and not choices.is_empty():
				_look = _commander() if _commander() in choices else int(choices[0])
	var owner := _hand_id(b)
	if owner != _last_owner:
		_last_owner = owner
		_clear_pick()
	if not _is_turn(b) or (selected != SPEAR and selected >= b.hands[owner].size()):
		selected = -1
		chain_first = -1


func _pages(total:int,per_page:int) -> int:
	return maxi(1,ceili(total / float(per_page)))


func _seats(b) -> Array:
	if not _responding(b):return []
	return b.pending.context.get("seats",[])


func choosing_direction(b) -> bool:
	return _is_turn(b) and selected>=0 and selected<b.hands[b.active].size() and b.hands[b.active][selected].name in GLOBALS


func _targets(b) -> Array:
	if _responding(b):return _seats(b).filter(func(i):return i>=0)
	if not _is_turn(b) or selected < 0 or choosing_direction(b): return []
	if selected == SPEAR: return b.spear_targets()
	if selected < b.hands[b.active].size(): return b.targets(selected)
	return []


func _playable(b,index:int) -> bool:
	return not b.targets(index).is_empty() or b.can_recast(index)


func has_play(b) -> bool:
	if not b.spear_targets().is_empty() or not b.skill_options().is_empty():return true
	for idx in b.hands[b.active].size():
		if _playable(b,idx):return true
	return false


func self_card(b,idx:int) -> bool:
	if not direct_self or not _is_turn(b):return false
	var c:Dictionary=b.hands[b.active][idx]
	return c.name in ["酒","无中生有","桃"] and b.targets(idx)==[b.active]


func _chain(b) -> bool:
	return selected>=0 and selected!=SPEAR and _is_turn(b) and selected<b.hands[b.active].size() and b.hands[b.active][selected].name=="铁索连环"


func _is_auto_card(b,idx:int) -> bool:
	var c:Dictionary=b.hands[b.active][idx]
	return c.kind in b.GEAR or self_card(b,idx)


func stage_reply(b,choice:int) -> bool:
	if not _responding(b) or support.active(self,b):return false
	var p:Dictionary=b.pending
	if choice<0 or choice>=p.labels.size() or choice==p.context.get("pass_index",-1):return false
	if p.kind=="discard":
		if _option_card(b,choice).is_empty():return false
		if choice in reserved:reserved.erase(choice)
		elif reserved.size()<required(b):reserved.append(choice)
	elif confirm_mode and p.context.get("pass_index",-1)>=0:
		reserved=[] if choice in reserved else [choice]
	else:return false
	return true


func required(b) -> int:
	return mini(b.pending.context.get("remaining",1),b.pending.cards.size()) if b.pending.get("kind")=="discard" else 1


func can_confirm(b) -> bool:
	if _responding(b):
		return (confirm_mode or b.pending.kind=="discard") and not reserved.is_empty() and reserved.size()==required(b)
	if not confirm_mode:return false
	if not _is_turn(b) or selected<0:return false
	if _chain(b):return chain_first in _targets(b)
	return staged in _targets(b)


func _confirm(b) -> void:
	if not can_confirm(b):return
	if _responding(b):
		var p:Dictionary=b.pending
		var batch:Array=reserved.duplicate()
		_clear_pick()
		for k in batch:
			if b.pending.get("kind","")!=p.kind or b.pending.seat!=p.seat:break
			var current:int=k if is_same(b.pending,p) else reply.option_for_card(b,p.cards[k])
			if current<0:break
			reply.fly(self,b,current)
			if not b.respond(current):break
		_sync(b)
	elif _chain(b):_commit(b,chain_first,[staged] if staged>=0 else [])
	else:_commit(b,staged)


func _pick_target(b,i:int) -> void:
	if _chain(b):
		if chain_first==i:
			chain_first=staged
			staged=-1
		elif chain_first<0:chain_first=i
		elif confirm_mode:staged=-1 if staged==i else i
		else:_commit(b,chain_first,[i])
	elif confirm_mode:staged=-1 if staged==i else i
	else:_commit(b,i)


func decision_label(b, fallback:="响应中") -> String:
	match b.pending.get("kind",""):
		"direction":return "选方向"
		"zone","pay","gift","show":return "选牌中"
		"discard":return "弃牌中"
		"person":return "选目标"
	return fallback


func toggling_skill(b) -> bool:
	return _responding(b) and b.pending.context.has("toggle_skill") and b.pending.context.has("cancel_index")


func toggle_key(b) -> String:
	if selected==SPEAR:return "spear"
	if not toggling_skill(b):return ""
	match b.pending.context.toggle_skill:
		"丈八蛇矛":return "spear"
		"陷嗣":return "rebel"
	return "skill"


# A highlighted cost is still in its owner's zone. Resolve the physical
# identity from the hand, including after sorting or changing the prompt.
func undo_card_id(key:String,b) -> int:
	if not toggling_skill(b):return -1
	var id:=-1
	if key.begins_with("card_"):
		var hand:Array=b.hands[_hand_id(b)]
		var index:=key.get_slice("_",1).to_int()
		if index>=0 and index<hand.size():id=hand[index].id
	elif key in _zone_cards:id=_zone_cards[key].id
	elif key=="undo_cache" and b.pending.kind=="cache":
		var ids:Array=b.pending.context.get("selected_ids",[])
		if not ids.is_empty():id=ids.back()
	return id if id in b.pending.context.get("selected_ids",[]) else -1


func undo_seat(key:String,b) -> bool:
	return toggling_skill(b) and key.begins_with("unit_") and key.get_slice("_",1).to_int() in b.pending.context.get("selected_seats",[])


func can_unselect(key:String,b) -> bool:
	if not key.is_empty() and key==toggle_key(b):return true
	if undo_card_id(key,b)>=0 or undo_seat(key,b):return true
	if _responding(b) and not reserved.is_empty():
		if key.begins_with("choice_"):return key.get_slice("_",1).to_int() in reserved
		if key.begins_with("card_"):
			var hand:Array=b.hands[_hand_id(b)]
			var index:=key.get_slice("_",1).to_int()
			return index>=0 and index<hand.size() and reply.option_for_card(b,hand[index]) in reserved
		if key in _zone_cards:return zone_choice(key,b) in reserved
	if staged>=0 and key=="unit_%d"%staged:return true
	if _responding(b) and key.begins_with("unit_"):
		return key.get_slice("_",1).to_int() in b.pending.context.get("undo_seats",[])
	return _is_turn(b) and selected>=0 and (key=="card_%d"%selected or (chain_first>=0 and key=="unit_%d"%chain_first))


func inspect_unit(key:String,b) -> bool:
	if selected>=0 or not _seats(b).is_empty() or undo_seat(key,b):return false
	var i:=key.get_slice("_",1).to_int()
	if i<0 or i>=6:return false
	return b.side!=viewer or b.active!=-1 or not b.pending.is_empty() or b.winner!=-1


func zone_choice(key:String,b) -> int:
	if not _responding(b) or key not in _zone_cards:return -1
	return reply.option_for_card(b,_zone_cards[key])


func _commit(b,to:int,extra:Array=[],direction:=-1) -> void:
	if choosing_direction(b) and direction not in [0,1]:return
	var use:=selected
	if motion!=null and use!=SPEAR:motion.play(b.hands[b.active][use],b.active)
	_clear_pick()
	if use==SPEAR:b.play_spear(to)
	else:b.play_direct(use,to,extra,direction)
	_sync(b)


func handle(key: String,b) -> void:
	_sync(b)
	if b.winner != -1: return
	if key=="commit":
		_confirm(b)
		return
	if key=="cancel" and not reserved.is_empty():
		reserved.clear()
		return
	if key=="organize" and _is_turn(b):
		layout.organize(b,b.active)
		_clear_pick()
		return
	if not b.pending.is_empty():
		if not _responding(b):return
		if undo_seat(key,b):
			b.undo_skill_seat(key.get_slice("_",1).to_int())
			_sync(b)
			return
		var undo_id:=undo_card_id(key,b)
		if undo_id>=0:
			b.undo_skill_card(undo_id)
			_sync(b)
			return
		if toggling_skill(b) and key in [toggle_key(b),"cancel"]:
			key="choice_%d"%b.pending.context.cancel_index
		elif key.begins_with("unit_"):
			var idx:=_seats(b).find(key.get_slice("_",1).to_int())
			if idx<0:return
			key="choice_%d"%idx
		elif key in _zone_cards:
			var k:=zone_choice(key,b)
			if k<0:return
			key="choice_%d"%k
		if not support.handle(self,b,key):reply.handle(self,key,b)
		return
	if key in ["clockwise","counterclockwise"]:
		if choosing_direction(b):_commit(b,b.active,[],0 if key=="clockwise" else 1)
		return
	if key=="one_chain" and _is_turn(b) and chain_first in _targets(b):
		_commit(b,chain_first)
		return
	if key in ["skill","rebel"] and _is_turn(b):
		var skills:Array=b.skill_options()
		var skill:String="陷嗣" if key=="rebel" else b.Actives.SKILL.get(b._name(b.active),"")
		if skill in skills:
			_clear_pick()
			b.activate(skill)
			_sync(b)
		return
	if key=="cancel" or (key=="spear" and selected==SPEAR):
		_clear_pick()
		if _is_turn(b): _look = b.active
	elif key == "spear" and _is_turn(b) and not b.spear_targets().is_empty():
		_clear_pick()
		_look = b.active
		selected = SPEAR
	elif key == "recast" and _is_turn(b) and selected>=0 and selected!=SPEAR:
		if b.can_recast(selected):
			var recast_idx:=selected
			if motion!=null:motion.play(b.hands[b.active][selected],b.active)
			_clear_pick()
			b.recast(recast_idx)
			_sync(b)
	elif key.begins_with("unit_"):
		var i:=key.get_slice("_",1).to_int()
		if i<0 or i>=6:return
		if selected != -1 and i in _targets(b):
			_pick_target(b,i)
		elif b.side==viewer and b.active==-1 and i in b.available():
			_clear_pick()
			_look=i
			b.begin_turn(i)
			_sync(b)
	elif key.begins_with("card_") and _is_turn(b):
		var idx:=key.get_slice("_",1).to_int()
		if idx<0 or idx>=b.hands[b.active].size():return
		if selected==idx:
			_clear_pick()
			return
		if not _playable(b,idx):return
		_clear_pick()
		_look=b.active
		selected=idx
		if _is_auto_card(b,idx):
			if confirm_mode:staged=b.active
			else:_commit(b,b.active)
	elif key=="end" and _is_turn(b) and selected<0:
		b.end_turn()
		_sync(b)


func _text(ui, s: String, r: Rect2, px: int = 17, tint: Color = SILK, brush: bool = false) -> void:
	ui._word(s, r, px, tint, brush, HORIZONTAL_ALIGNMENT_LEFT)


func _lines(s: String, width: int, count: int) -> Array[String]:
	var result: Array[String] = []
	var row := ""
	var cols := 0
	for n in range(s.length()):
		var symbol := s[n]
		var units := 2 if s.unicode_at(n) > 127 else 1
		if cols + units > width * 2 or symbol == "\n":
			if result.size() >= count - 1:
				result.append(row.left(maxi(1, row.length() - 1)) + "…")
				return result
			result.append(row)
			row = ""
			cols = 0
			if symbol == "\n":
				continue
		row += symbol
		cols += units
	if not row.is_empty():
		result.append(row)
	return result


func _para(ui, s: String, x: float, y: float, w: float, px: int, col: Color, maxrows: int) -> void:
	var rows := _lines(s, floori(w / (px + 0.3)), maxrows)
	# Keep the final number and its unit together in short ability descriptions.
	if rows.size()>=2 and rows[-1].length()<=3 and rows[-2].length()>=9:
		var split:=rows[-2].rfind("，")+1
		if split<5 or split>rows[-2].length()-3:split=rows[-2].length()-5
		rows[-1]=rows[-2].substr(split)+rows[-1]
		rows[-2]=rows[-2].left(split)
	for j in range(rows.size()):
		_text(ui, rows[j], Rect2(x, y + j * (px + 7), w, px + 7), px, col)


func _header(ui, b) -> void:
	ui._fade(Rect2(-ui.origin.x,-ui.origin.y,ui.size.x,79+ui.origin.y), Color("031017be"), Color("03101700"))
	ui.draw_texture_rect(ui.seal, Rect2(45, 13, 44, 44), false)
	_text(ui, "三国将录", Rect2(99, 8, 160, 52), 32, SILK, true)
	ui.draw_line(Vector2(253, 22), Vector2(253, 48), EDGE)
	_text(ui, "第 %d 轮"%b.round_no, Rect2(277, 12, 96, 46), 21, GOLD)
	if not _opening_choice(b) and b.round_first in [0,1]:
		_text(ui, b.side_name(b.round_first)+"先手", Rect2(375,12,100,46), 16, SOFT)
	var current := "对局结束"
	if b.winner == -1:
		if _opening_choice(b):
			current="风方  ·  决定先手"
		elif not b.pending.is_empty():
			if _responding(b):
				var decision:=decision_label(b)
				current="%s  ·  %s  %s"%[b.side_name(viewer),b.NAMES[b.heroes[support.actor(b)]],decision]
			else: current="对方思考中"
		elif b.active >= 0:
			current="%s  ·  %s  %s  ·  %s"%[b.side_name(b.side),ROLES[b.active%3],b.NAMES[b.heroes[b.active]],b.phase]
			if b.extra_active:current+=" · 额外回合"
		elif _first_turn(b):
			current=b.side_name(b.side)+"  ·  主将先行"
		else:
			current=b.side_name(b.side)+"  ·  选择行动组"
		if ui.local_duel:
			current = _player(b.controller()) + "  ·  " + current
	current=current.replace("  "," ")
	var header_size:=24
	while header_size>17 and ui.ink.get_string_size(current,HORIZONTAL_ALIGNMENT_LEFT,-1,header_size).x>402:
		header_size-=1
	ui._word(current,Rect2(470,10,405,48),header_size,JADE if b.controller()==b.wind_side else VERMILION,true)
	if b.winner<0:ui._press("settings","设置",Rect2(884,16,71,37),false,16)
	if ui.glance.allowed(ui):
		ui._press("glance","收起手牌" if ui.glance.opened else "按住 Q",Rect2(965,16,94,37),ui.glance.opened,16)
	else:ui._press("table","牌桌详情",Rect2(965,16,94,37),false,16)
	ui._press("journal", "战报", Rect2(1069, 16, 72, 37),false,16)
	ui._press("rules", "图鉴", Rect2(1151, 16, 72, 37),false,16)
	ui._press("fullscreen", "窗口" if ui._full() else "全屏", Rect2(1233, 16, 72, 37),false,16)
	if b.winner == -1:
		ui._press("exit_duel", "认输", Rect2(1315, 16, 80, 37),false,16)
	ui.draw_line(Vector2(45, 69), Vector2(1395, 69), Color(EDGE,.58))
	for team in 2:
		var y:=484 if team==viewer else 188
		var accent:=JADE if team==b.wind_side else VERMILION
		ui._word(b.side_name(team),Rect2(36,y-42,100,48),32,accent,true)
		ui.draw_line(Vector2(56,y+10),Vector2(116,y+10),Color(accent,.5))
		var label := _player(team) if ui.local_duel else ("我方" if team==viewer else "电脑")
		ui._word(label,Rect2(36,y+15,100,31),16,SILK)


func _zone(ui,card:Dictionary,key:String,r:Rect2,col:Color) -> void:
	_zone_cards[key]=card
	ui.tip_areas[key]=r
	var usable:=zone_choice(key,ui.b)>=0
	var picked:bool=_responding(ui.b) and card.id in ui.b.pending.context.get("selected_ids",[])
	if usable or (picked and toggling_skill(ui.b)) or (selected<0 and _seats(ui.b).is_empty()):ui.areas[key]=r
	ui.draw_rect(r,GOLD if usable else (Color("236355") if picked else Color("071721ea")))
	ui.draw_rect(r,GOLD if ui.over==key or usable else Color(col,.45),false,2 if usable else 1)
	if key.begins_with("judgment_"):
		ui.seats.judgment(ui,card,r,usable,picked,ui.over==key)
		return
	GearIcons.paint(ui,card,Rect2(r.position+Vector2(1,2),Vector2(22,22)))
	var ink:=Color("102128") if usable else (SILK if picked else col)
	var text_rect:=Rect2(r.position+Vector2(23,0),r.size-Vector2(23,0))
	if card.kind.ends_with("坐骑"):
		# Reserve the last 11 pixels even for the four-character horse name.
		text_rect.size.x-=11.
		var mid:=Vector2(r.end.x-6.,r.get_center().y)
		ui.draw_line(mid-Vector2(4,0),mid+Vector2(4,0),ink,1.7)
		if card.kind=="防御坐骑":ui.draw_line(mid-Vector2(0,4),mid+Vector2(0,4),ink,1.7)
	ui._word(card.name,text_rect,14,ink)


# The board exposes counts only, never a hand, ambush declaration or face.
# The same descriptions are available when hovering a portrait.
func marks(b,i:int,expanded:=false) -> PackedStringArray:
	var labels:=PackedStringArray()
	var state:Dictionary=b.state[i]
	var turn:Dictionary=b.turn[i]
	if b.active==i and b._name(i)=="王基" and not state.get("severed",false):
		var count:int=turn.get("craft",0)
		labels.append("本回合奇制 %d 次，进趋留 %d 张"%[count,count] if expanded else "奇制 %d"%count)
	if expanded:
		if state.get("severed",false):labels.append("断肠后已失去武将技能")
		elif state.get("resent",false):labels.append("缠怨，其他技能失效" if not b.enabled(i) else "缠怨，不能质疑")
		if turn.silent:labels.append("非锁定技失效")
		if b.active==i and b.extra_active:labels.append("额外回合中")
	elif state.get("resent",false) and not b.enabled(i):labels.append("缠怨")
	var chained:bool=b.chained[i]
	if not expanded and (i==chain_first or (_chain(b) and i==staged)):chained=not chained
	if chained:labels.append("连环")
	var burning:int=state.get("burn",0)
	if burning>0:labels.append("燃%d"%burning)
	var pinned:int=b.piles[i].size()
	if pinned>0:
		var pile:String={"刘封":"逆","程昱":"伏兵"}.get(b._name(i),"引兵")
		labels.append(pile+str(pinned))
	var held:int=turn.stored.size()
	if held:labels.append("暂存%d"%held)
	var grant:int=state.get("grant",0)
	if grant>0:labels.append("放权，回合后加%d回合"%grant if expanded else "放权+%d"%grant)
	var waiting:int=state.get("mingjian",0)
	if waiting>0:labels.append("明鉴，下回合手牌和杀上限+%d"%waiting if expanded else "待明鉴")
	var granted:int=turn.get("mingjian",0)
	if granted>0:labels.append("明鉴，本回合手牌和杀上限+%d"%granted if expanded else "明鉴+%d"%granted)
	var spent:int=turn.get("jishe",0)
	if spent>0:labels.append("极奢，手牌上限−%d"%spent if expanded else "限−%d"%spent)
	return labels


func _badges(ui,b,i:int,at:Vector2) -> void:
	var tags:=marks(b,i)
	if tags.is_empty():return
	# The name, hand count, judgments and equipment retain fixed hit boxes.
	# Two badge rows fit beside the name, even on a chained commander.
	if tags.size()>4:
		var omitted:=tags.size()-3
		tags.resize(3)
		tags.append("+%d"%omitted)
	var rows:=2 if tags.size()>2 else 1
	for k in tags.size():
		var r:=Rect2(at+Vector2(k%2*59.,(22.*floorf(k/2.)) if rows==2 else 6.),Vector2(55.,21. if rows==2 else 29.))
		if tags[k]=="连环":
			var preview:bool=not b.chained[i]
			var tone:=JADE if preview else Color("ffbd6b")
			ui.draw_rect(r,Color("112a2b") if preview else Color("46250f"))
			ui.draw_rect(r,tone,false,1.25)
			ui._word("待连" if preview else "连环",r,16 if rows==2 else 19,tone)
			continue
		var warning:=tags[k].begins_with("燃") or tags[k] in ["连环","缠怨"]
		ui.draw_rect(r,Color("723522e6") if warning else Color("104139ed"))
		ui._word(tags[k],r,14 if rows==2 else 15,Color("ffdfad") if warning else JADE)


func _health(ui,hp:int,cap:int,at:Vector2,tint:Color) -> void:
	# High health heroes have two compact rows of up to eight pips.
	var high:=cap>8
	var cols:=ceili(cap/2.) if high else cap
	var step:float=(80. if high else 85.)/maxi(1,cols)
	for k in cap:
		var y:=73.+10.*floorf(float(k)/cols) if high else 78.
		var bar:=Rect2(at+Vector2((k%cols)*step,y),Vector2(step-2.,8. if high else 10.))
		ui.draw_rect(bar,(tint if hp>2 else Color("eb8156")) if k<hp else Color("455759"))
	ui._word("%d/%d"%[hp,cap],Rect2(at+Vector2(83,67),Vector2(59,31)),16,SILK)


func _unit(ui,b,i:int,choices:Array,valid:Array) -> void:
	var own:=_mine(i)
	var lord:=i%3==1
	var x:=190.0+(i%3)*410.0
	var y:=370.0 if own else 114.0
	if lord: y+=18 if own else -23
	var rect:=Rect2(x-16,y,360,144)
	var key:="unit_%d"%i
	ui.tip_areas[key]=rect
	if i in valid or i in choices or undo_seat(key,b) or inspect_unit(key,b):ui.areas[key]=rect
	elif selected<0 and b.pending.is_empty() and b.hp[i]>0:ui.areas["profile_%d"%i]=rect
	var id:int=b.heroes[i]
	var hp:int=b.hp[i]
	var cap:int=b.max_hp[i]
	var dying:bool=b.dying==i and b.winner==-1
	var down:=hp<=0 and not dying
	var current:bool=b.active==i and not down
	var response:bool=_responding(b) and support.actor(b)==i
	var marked:=i in valid
	var recipient:bool=b.pending.get("kind","")=="counter" and b.pending.context.target==i
	var hover:bool=ui.over==key or ui.over=="profile_%d"%i
	var ready:bool=i in choices and b.winner<0
	var chosen:bool=staged==i or chain_first==i or (_responding(b) and i in b.pending.context.get("selected_seats",[]))
	var aiming:bool=not ui.glance.opened and ((selected>=0 and not choosing_direction(b)) or not valid.is_empty())
	var edge:=JADE if (0 if i<3 else 1)==b.wind_side else VERMILION
	var strong:=current or marked or ready or response or dying or recipient or chosen
	var tint:=VERMILION if dying else (JADE if chosen else (GOLD if marked or ready or hover or response or recipient else (edge if strong else Color("938769"))))
	# Rotate the role card's frame without tilting the portrait. This state
	# belongs to the action queue and never reflects elemental chaining.
	var horizontal:bool=b.acted[i] and not down
	var face_size:=Vector2(144,112) if horizontal else Vector2(112,144)
	var face:=Rect2(rect.position+PORTRAIT_CENTER-face_size*.5,face_size)
	var origin:=Vector2(x+116,y-8)
	ui.draw_polygon(PackedVector2Array([origin,origin+Vector2(246,0),origin+Vector2(246,160),origin+Vector2(0,160)]),PackedColorArray([Color("031016b0"),Color("03101600"),Color("03101600"),Color("031016b0")]))
	ui.draw_rect(face.grow(4),Color("03091099"))
	ui._face(id,Rect2(face.position+ui.fx.portrait_offset(i),face.size),.27 if horizontal else .21)
	if down or (aiming and not marked and not chosen and not dying):
		ui.draw_rect(face,Color("081418df") if down else Color("081418a6"))
	elif b.acted[i] and not current and not marked and not response and not chosen:ui.draw_rect(face,Color("04131aa0"))
	elif ready or marked:
		ui.draw_rect(face.grow(7),Color(tint,.18),false,5)
		ui.draw_rect(face,Color(tint,.09))
	ui.draw_rect(face,tint,false,2.0 if strong or hover else 1.0)
	if strong:ui._corners(face.grow(4),13)
	ui.perspective.frame(ui,b,i,face)
	var info:=x+143
	var role_color:=GOLD if lord else SOFT
	ui.draw_rect(Rect2(info,y-2,61,26),Color("0d1f27d9"))
	ui.draw_rect(Rect2(info,y-2,61,26),Color(role_color,.40),false,1)
	ui._word(ROLES[i%3],Rect2(info,y-2,61,26),16,role_color)
	var label:="待命"
	if down: label="阵亡"
	elif response: label="定先手" if _opening_choice(b) else decision_label(b,"请响应")
	elif chosen: label="已选择"
	elif marked: label="可选目标"
	elif current: label="额外回合" if b.extra_active else "行动中"
	elif b.acted[i]: label="已行动"
	elif i==b.next_vanguard(): label="下一位"
	elif i in choices: label="可行动"
	_text(ui,label,Rect2(info+71,y-3,71,28),16,GOLD if marked or current or response else (edge if i in choices or i==b.next_vanguard() else SOFT))
	var status:="技"
	if b.state[i].awake:status="觉醒"
	elif b.state[i].fury:status="裸衣"
	elif b.state[i].spent or b.state[i].get("saved",false):status="已用"
	elif id==15:status="阴" if b.state[i].yin else "阳"
	if b.state[i].get("resent",false):status="缠怨" if b.enabled(i) else "失效"
	if b.turn[i].silent:status="封技"
	if b.state[i].get("severed",false):status="断肠"
	if not down:
		var icon:=Rect2(info+146,y-2,52,26)
		ui.tip_areas["read_%d"%id]=icon
		if not ui.glance.opened and not aiming and not _responding(b):ui._press("read_%d"%id,status,icon,false,15)
		else:ui._word(status,icon,15,SOFT)
	_text(ui,b.NAMES[id],Rect2(info,y+25,105,42),30,SILK if not down else SOFT,true)
	if not down:_badges(ui,b,i,Vector2(info+108,y+24))
	_health(ui,hp,cap,Vector2(info,y),edge)
	if not _opening_choice(b):
		ui.seats.paint(ui,b,i,Vector2(info,y),marks(b,i).is_empty())
	if not down and b.chained[i]:
		ui.fx.chain_band(ui,face,ready or marked or chosen or dying or recipient)
	if ready or marked or chosen or down or dying or recipient:
		var notice:="濒死" if dying else ("选定目标" if marked else "阵亡")
		var tone:=Color("882919e0") if dying else (Color("221605db") if marked else Color("0d1015ce"))
		if recipient:
			notice=b.pending.context.title+"目标"
			tone=Color("4c3415ec")
		if marked and own and selected>=0:
			var title:String="杀" if selected==SPEAR else b.hands[b.active][selected].name
			if title in b.ATTACKS:
				notice="攻击友军"
				tone=Color("882919e0")
			elif title=="兵粮寸断" and i==b.active:
				notice="对自己断粮"
				tone=Color("882919e0")
		if marked and selected>=0 and selected!=SPEAR and b.hands[b.active][selected].name=="铁索连环":
			notice="解除连环" if b.chained[i] else "进入连环"
			tone=Color("104139ed") if b.chained[i] else Color("753018ed")
		if chosen:
			tone=Color("0c5443f2")
			notice="点此撤回" if can_unselect(key,b) else "已选择"
		elif ready:
			tone=Color("d8b678ed")
			notice="即将行动" if ui.auto_start and choices.size()==1 else "点击行动"
		var ribbon:=Rect2(face.position.x,face.end.y-30,face.size.x,30)
		ui.draw_rect(ribbon,tone)
		ui._word(notice,ribbon,17,Color("102128") if ready else SILK)
	if down:return
	var from:=_hand_id(b)
	if b.hp[from]>0 and not dying:
		var d:="范围 %d"%b.reach(i) if i==from else "距离 %d"%b.distance(from,i)
		if i==from and b.has_skill(i,"界黄忠"):d="杀不限距"
		_text(ui,d,Rect2(info,y+107,74,32),16,SOFT)
	for j in b.judgments[i].size():
		_zone(ui,b.judgments[i][j],"judgment_%d_%d"%[i,j],Rect2(info+74+78*j,y+107,75,31),VERMILION)
	for j in b.equipment[i].size():
		var equipment:Dictionary=b.equipment[i][j]
		_zone(ui,equipment,"equip_%d_%d"%[i,j],Rect2(x+j*86,y+153,83,26),GOLD if equipment.kind=="武器" else JADE)


# Ordinary cards and conversions share the same controls and preview.
func _directions(ui,b,virtual:bool) -> void:
	var source:int=b.pending.seat if virtual else b.active
	var title:String=b.pending.context.title if virtual else b.hands[source][selected].name
	var effect:String=(b.pending.context.toggle_skill+"  ·  "+title) if toggling_skill(b) else "【%s】"%title
	ui._jewel(Vector2(62,592),3,GOLD)
	_text(ui,effect+"    选择方向后出牌",Rect2(79,572,351,40),18,GOLD)
	for j in 2:
		var key:String="choice_%d"%j if virtual else ("clockwise" if j==0 else "counterclockwise")
		var path:Array=b.group_targets(source,title,b.group_order(source,j==0))
		var other:Array=path.filter(func(i):return i!=source)
		var label:="顺时针" if j==0 else "逆时针"
		if not other.is_empty():
			label+=("  ·  下位 " if source in path else "  ·  先到 ")+b._name(other[0])
		var rect:=Rect2(435+276*j,573,264,38)
		ui._press(key,"",rect)
		var hot:bool=ui.over==key
		ui._word(label,Rect2(rect.position.x+32,573,222,38),18,SILK if hot else GOLD)
		var center:=rect.position+Vector2(25,19)
		var spin:=1. if j==0 else -1.
		var angle:=PI*.5+spin*PI*1.55
		var radial:=Vector2.from_angle(angle)
		var tip:=center+radial*9.
		var tangent:=Vector2(-radial.y,radial.x)*spin
		var base:=tip-tangent*6.
		ui.draw_arc(center,9.,PI*.5,angle,24,GOLD,2.,true)
		ui.draw_colored_polygon(PackedVector2Array([tip+tangent*2.,base+radial*4.,base-radial*4.]),GOLD)
		if hot:
			for n in path.size():
				var who:int=path[n]
				var pos:Vector2=ui.tip_areas["unit_%d"%who].position+Vector2(17,20)
				var fill:=GOLD if n==0 else Color("163d43")
				ui.draw_circle(pos,17.,fill)
				ui.draw_circle(pos,17.,GOLD,false,2.,true)
				ui._word(str(n+1),Rect2(pos-Vector2(17,17),Vector2(34,34)),20,Color("13252b") if n==0 else SILK,true)
	ui._word("悬停预览结算顺序",Rect2(992,572,202,40),16,SOFT)


func _guide(ui,b,choices:Array) -> void:
	var hint:=""
	var primary:=true
	if b.winner>=0:
		hint="战斗结束，点击右上角战报回看本局。"
	elif _opening_choice(b):
		hint="风方决定开局先手    ·    首位行动的武将必须是主将"
	elif not b.pending.is_empty():
		hint=b.pending.text if _responding(b) else "对方思考中"
	elif b.side!=viewer:
		if b.active<0:hint=(_player(b.side) if ui.local_duel else "电脑")+"正在选择行动组"
		else:
			hint="%s 正在行动"%b.NAMES[b.heroes[b.active]]
			if b.next_vanguard()!=-1:hint+="    ·    随后由 %s 接续"%b.NAMES[b.heroes[b.next_vanguard()]]
	elif b.active<0:
		if ui.auto_start and choices.size()==1:hint="%s  即将行动"%b._name(choices[0])
		elif _first_turn(b):hint="点亮起的主将，即刻行动"
		elif choices.size()==1:hint="点击 %s 开始行动"%b._name(choices[0])
		elif _commander() in choices:hint="点击主将单独行动，或点一名先锋率先行动"
		else:hint="点击先行动的先锋，另一名先锋随后自动接续"
	elif selected>=0:
		var title:String="丈八蛇矛" if selected==SPEAR else b.hands[b.active][selected].name
		var targets:=_targets(b)
		hint="使用「%s」    ·    点击金框中的目标"%title
		if targets.size()==1 and targets[0]==b.active:hint="使用「%s」    ·    点击自己确认"%title
		if selected==SPEAR:hint="丈八蛇矛    ·    先选目标，再用两张手牌当作杀"
		if (selected==SPEAR or title in b.ATTACKS) and targets.all(func(i):return _mine(i)):
			hint="范围内只有友军    ·    可再点原牌取消" if selected!=SPEAR else "丈八蛇矛    ·    范围内只有友军"
		if title=="铁索连环":
			if chain_first<0:hint="铁索连环    ·    点击一至两人，或重铸摸一张牌"
			else:hint="已选 %s    ·    点第二人结算，再点原目标取消"%b._name(chain_first)
		if title=="兵粮寸断":
			hint="兵粮寸断    ·    选择距离 1 以内的角色，含自己"
			if b.has_skill(b.active,"徐晃"):hint="断粮    ·    对方手牌数不少于你时无距离限制"
		if title=="顺手牵羊":
			hint="奇才    ·    顺手牵羊无距离限制" if b.enabled(b.active) and b._name(b.active)=="黄月英" else "顺手牵羊    ·    选择距离 1 以内的其他角色"
		if title in ["火杀","雷杀","火攻"] and b.chained.has(true) and not targets.all(func(i):return _mine(i)):
			hint=title+"    ·    悬停查看伤害与传导顺序，点击目标确认"
		primary=false
	else:
		var playable:=has_play(b)
		if b.skipped: hint="判定生效，本次跳过出牌阶段"
		elif not playable:hint="暂无可用牌或技能    ·    点结束出牌或按空格"
		else:
			hint="本回合还可攻击 %d 次"%b.attacks_left() if b.attacks_left()>0 else "攻击次数已用完，可继续出其他牌"
		if b.attacks_left()==999 and playable:hint="咆哮    ·    攻击不限次数"
		if playable and b.turn[b.active].roar>0:hint+="    ·    下次伤害 +%d"%b.turn[b.active].roar
		if playable and b.boosted:hint+="    ·    下一击 +%d"%maxi(1,b._wine)
		if b.active>=0 and b.turn[b.active].get("jishe",0)>0:hint+="    ·    手牌上限 %d"%b.hand_limit(b.active)
		var partner:int=b.next_vanguard()
		if partner>=0: hint+="    ·    随后 %s 接续"%b.NAMES[b.heroes[partner]]
		elif b.followup: hint+="    ·    先锋接续"
		var excess:int=b.hands[b.active].size()-b.hand_limit(b.active)
		if excess>0: hint+="    ·    现在结束需弃 %d 张"%excess
		primary=not playable
	if ui._auto():
		ui.cpu.paint(ui,hint)
		return
	var aux:=""
	var approve:=""
	var cancel:=""
	var end:=""
	var pass_id:=-1
	if _responding(b):
		pass_id=b.pending.context.get("pass_index",-1)
		if support.active(self,b):
			var ctx:Dictionary=b.pending.context
			if b.pending.kind=="rescue":
				hint="%s 濒死，还需回复 %d 点体力    ·    点右侧亮牌救援"%[b._name(b.dying),1-b.hp[b.dying]]
			else:
				hint="点右侧【无懈可击】%s【%s】对 %s 的效果"%["抵消" if ctx.depth%2==0 else "恢复",ctx.title,b._name(ctx.target)]
				if ctx.depth>0:hint+="    ·    已出 %d 张无懈"%ctx.depth
		if b.pending.kind=="ignite":end="继续" if pass_id==0 else "放弃火攻"
		elif pass_id>=0:end=b._name(b.pending.seat)+"放弃" if support.active(self,b) else "放弃"
		elif b.pending.kind=="discard":
			hint="手牌上限 %d    ·    待弃 %d / %d 张"%[b.hand_limit(b.pending.seat),reserved.size(),required(b)]
			hint+="    ·    可撤回或确认弃置" if can_confirm(b) else "    ·    再点可撤回"
		if not reserved.is_empty():
			cancel="取消选择"
			if can_confirm(b):
				approve="确认弃牌" if b.pending.kind=="discard" else "确认响应"
				if b.pending.kind!="discard":hint="已选「%s」    ·    按 Enter 确认，右键撤回"%b.pending.labels[reserved[0]]
	elif _is_turn(b):
		if selected<0:
			end="结束出牌"
			if not b.spear_targets().is_empty():aux="spear"
		else:
			if selected==SPEAR:aux="spear"
			if _chain(b) and chain_first<0:aux="recast"
			if confirm_mode:
				if can_confirm(b):
					approve="确认使用"
					var title:String="丈八蛇矛" if selected==SPEAR else b.hands[b.active][selected].name
					if _chain(b):
						hint="铁索连环    ·    已选 "+b._name(chain_first)+("、"+b._name(staged) if staged>=0 else "，还可选一人")
					elif staged==b.active:hint="对自己使用「%s」"%title
					else:
						hint="使用「%s」    →    %s%s"%[title,b._name(staged),"    ·    注意，目标为友军" if _mine(staged) and (title in b.ATTACKS or selected==SPEAR) else ""]
				elif _chain(b):hint="铁索连环    ·    选择一至两人，或直接重铸"
				elif staged<0 and not "友军" in hint:hint="点选金框目标，可再次点击撤回"
			elif chain_first>=0:aux="one_chain"
	if layout.moving and _is_turn(b):
		if layout.aiming:
			var target:=layout.hovered_target(ui,b)
			if target<0:hint="拖到亮起的角色上，或在空白处松开取消"
			else:
				var label:String=b.hands[b.active][selected].name
				var action:="松开选中" if confirm_mode or _chain(b) else "松开使用"
				hint="%s「%s」    →    %s"%[action,label,b._name(target)]
				if _mine(target) and label in b.ATTACKS:hint+="    ·    注意，目标为友军"
		else:hint="拖到另一张手牌上松开，调整显示顺序"
	var band:=Rect2(51,571,1338,42)
	ui.draw_rect(band,Color("092027dd"))
	var virtual_direction:bool=_responding(b) and b.pending.kind=="direction"
	if virtual_direction or (choosing_direction(b) and not layout.moving):
		_directions(ui,b,virtual_direction)
		return
	var discarding:bool=_responding(b) and b.pending.kind=="discard"
	var width:=500. if discarding else (876. if _is_turn(b) or pass_id>=0 or cancel!="" else 1294.)
	var px:=19
	while px>14 and ui.regular.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:px-=1
	ui._jewel(Vector2(62,592),3,GOLD)
	_text(ui,hint,Rect2(74,572,width,40),px,GOLD if _responding(b) else SILK)
	var a:=Rect2(964,573,132,38)
	var z:=Rect2(1108,573,132,38)
	var finish:=Rect2(1252,573,132,38)
	if discarding:
		a=Rect2(597,573,160,38)
		z=Rect2(773,573,132,38)
		if approve=="":
			ui.draw_rect(a,Color("334248"))
			ui._word("确认弃牌",a,17,Color("95a8a7"))
	if toggle_key(b)=="spear":
		ui._press("spear","取消蛇矛",a,false,17)
		if approve!="":ui._press("commit",approve,z,true,17)
	elif approve!="":ui._press("commit",approve,a,true,17)
	elif support.active(self,b) and reply.can_skip_card(b):ui._press("pass_card","本牌不再询问",a,false,16)
	elif aux!="":ui._press(aux,{"spear":"丈八蛇矛","recast":"重铸","one_chain":"确认一人"}[aux],a,aux=="one_chain",17)
	if cancel!="":ui._press("cancel",cancel,z,false,17)
	elif support.active(self,b) and support.multiple():ui._press("pass_group","本次都放弃",z,false,17)
	if pass_id>=0:
		ui._press("choice_%d"%pass_id,end,finish,b.pending.kind=="ignite" and pass_id==0,18)
		ui.draw_rect(Rect2(1252,609,132*clampf(ui.reply_seconds/ui.REPLY_SECONDS,0.,1.),3),VERMILION if ui.reply_seconds<=5 else GOLD)
	elif end!="":
		var done:=Rect2(589,620,176,38)
		ui.areas["end"]=done
		var hot:bool=ui.over=="end"
		var frame:=SILK if hot else GOLD
		var text:=Color("172128") if primary else frame
		ui.draw_rect(done,frame if primary else Color("294548" if hot else "132c31"))
		ui.draw_rect(done,frame,false,1.4)
		ui._word("结束出牌",Rect2(598,620,97,38),19,text)
		var cap:=Rect2(703,627,50,24)
		ui.draw_rect(cap,Color(text,.1))
		ui.draw_rect(cap,Color(text,.6),false,1.)
		ui._word("空格",cap,14,text)


# A personal seal on each face, drawn as line art to keep it legible in a full hand.
func _glyph(ui,card:Dictionary,p:Vector2,tint:Color,small:=false) -> void:
	if GearIcons.has_icon(card):
		GearIcons.paint(ui,card,Rect2(p-Vector2(26,26),Vector2(52,52)))
		return
	ui.draw_arc(p,25,0,TAU,48,Color(tint,.60),2.4 if small else 1.,true)
	if not small:ui.draw_arc(p,22.6,0,TAU,48,Color(tint,.54),.8,true)
	var paths:Array = []
	match card.name:
		"火杀","火攻":
			paths=[[-1,-17,6,-10,7,-2,11,-8,15,1,11,10,2,16,-7,14,-14,7,-13,-3,-9,-9,-7,-2,-2,-8,-1,-17],[-2,14,-5,8,1,-1,6,9,2,15]]
		"雷杀":
			paths=[[1,-17,12,-17,2,-4,11,-4,-8,18,-3,4,-12,4,1,-17]]
		"杀","借刀杀人":
			paths=[[-14,14,-7,7],[-14,2,-2,14],[-8,4,8,-12,14,-14,12,-7,-4,8],[-5,5,10,-10]]
		"决斗","南蛮入侵":
			paths=[[-13,-14,-8,-12,8,7,5,10,-12,-8,-13,-14],[13,-14,8,-12,-8,7,-5,10,12,-8,13,-14],[-13,4,-3,14],[13,4,3,14],[-7,8,-12,14],[7,8,12,14]]
		"闪":
			paths=[[-16,3,-9,-8,4,-13,16,-8,3,-6,-4,-2,-10,5],[-14,11,-8,9,3,0,11,-2,16,2],[-7,15,0,13,7,7,15,7]]
		"桃","桃园结义":
			paths=[[-5,-15,5,-15,5,-5,15,-5,15,5,5,5,5,15,-5,15,-5,5,-15,5,-15,-5,-5,-5,-5,-15]]
		"酒":
			paths=[[-6,-16,6,-16,6,-12,-6,-12,-6,-16],[-4,-12,-4,-7,-12,2,-12,9,-7,14,7,14,12,9,12,2,4,-7,4,-12],[-11,3,-5,3,-2,-1,2,8,5,3,11,3]]
		"万箭齐发":
			paths=[[-14,14,13,-12],[1,-11,14,-13,11,-1,9,-7,1,-11],[-14,6,-14,14,-6,14],[-4,2,-8,6,-1,6]]
		"过河拆桥","无懈可击":
			paths=[[-14,-10,-4,-10,0,-14,11,-14,11,-6],[14,4,14,13,4,13,0,17,-10,13,-10,7],[-13,13,13,-13],[-12,-11,12,12]]
		"顺手牵羊","无中生有":
			paths=[[-14,-6,-8,-11,14,-11,9,-6],[-14,6,-9,11,14,11,8,6],[15,0,-15,0],[-8,-6,-15,0,-8,6]]
		"五谷丰登":
			paths=[[-10,9,-17,5,-10,-11,-5,-9],[-7,13,7,13,7,-14,-7,-14,-7,13],[10,9,17,5,10,-11,6,-8],[-3,-5,3,-5],[-3,0,3,0]]
		"铁索连环":
			paths=[[-1,-7,7,-15,11,-15,16,-10,16,-6,6,4,2,4],[-2,-4,-6,-4,-16,6,-16,10,-11,15,-7,15,1,7],[-7,7,7,-7]]
		"兵粮寸断","乐不思蜀":
			paths=[[-13,-4,13,-4,13,12,-13,12,-13,-4],[-8,-4,-8,-11,-4,-15,4,-15,8,-11,8,-4],[0,1,0,7]]
	for path in paths:
		var points:=PackedVector2Array()
		for i in range(0,path.size(),2):
			points.append(p+Vector2(path[i],path[i+1]))
		ui.draw_polyline(points,tint,3. if small else 1.9,true)


func _tint(card:Dictionary) -> Color:
	match card.name:
		"杀","火杀","火攻","南蛮入侵","决斗","万箭齐发":return ATTACK
		"雷杀":return Color("55427b")
		"闪","桃","酒","桃园结义":return GUARD
	match card.kind:
		"普通锦囊":return ORDER
		"延时锦囊":return Color("654773")
		"武器":return Color("7d5421")
		"防具":return GUARD
		_:return Color("415a30")


# Keep long names readable even when there are too many cards to fit
# horizontally. Hover/selection never changes a neighbour's click area.
func _spine(ui,c:Dictionary,r:Rect2,picked:bool,hot:bool,locked:bool,response:bool,action:String) -> void:
	var w:=r.size.x
	var y:=r.position.y
	var x:=r.position.x
	var tint:=_tint(c)
	var ink:=RED_SUIT if Cards.red(c) else BLACK_SUIT
	var edge:=GOLD if picked or hot else (JADE if response and not locked else Color("af915a"))
	var mark:=Cards.mark(c)
	var band:=Color("91452a") if picked else (GUARD if response and not locked else tint)
	ui._fade(r,Color("fff3ce") if picked else Color("f8eed8"),Color("f2ce87") if picked else Color("dfcca7"))
	ui.draw_rect(r,edge,false,1.)
	if hot or picked:ui.draw_rect(r.grow(1.),GOLD,false,1.6)
	if w<12.:
		ui.draw_rect(Rect2(x,y+4,w,9),ink)
		ui.draw_rect(Rect2(x,r.end.y-31,w,29),band)
	else:
		var narrow:=w<35.
		var top:=43. if narrow else 31.
		if narrow:
			ui._word(mark.left(1),Rect2(x,y+2,w,19),16,ink)
			ui._word(mark.substr(1),Rect2(x,y+20,w,20),14,ink)
		else:ui._word(mark,Rect2(x,y+2,w,28),17,ink)
		ui.draw_line(Vector2(x+2,y+top),Vector2(r.end.x-2,y+top),Color(tint,.48))
		var title:String=c.name
		var px:=clampi(int(w-5),12,21)
		var pitch:=minf(px+1.,99./title.length())
		var center:=y+top+53.
		for k in title.length():
			ui._word(title[k],Rect2(x,center+pitch*(k-title.length()*.5),w,pitch),px,tint,true)
		var size:=minf(26.,w-3.)
		var badge:=Rect2(x+(w-size)*.5,y+top+104,size,size)
		if GearIcons.has_icon(c):GearIcons.paint(ui,c,badge)
		elif size>=20.:
			ui.draw_set_transform(ui.origin+badge.get_center(),0.,Vector2.ONE*size/56.)
			_glyph(ui,c,Vector2.ZERO,tint,true)
			ui.draw_set_transform(ui.origin)
		var h:=23. if w>=39. else 12.
		var strip:=Rect2(x+2,r.end.y-h-3,w-4,h)
		ui.draw_rect(strip,band)
		if h>13.:
			var label:String=action if response else ("装备" if GearIcons.has_icon(c) else c.kind.replace("普通","").replace("延时锦囊","延时"))
			if picked:label="撤回" if response and not locked else "已选"
			elif locked:label="不可用" if response else "待命"
			if label.length()*13>w-5:label="可选" if response else label.left(2)
			ui._word(label,strip,14,SILK)
	if locked and not hot and not picked:ui.draw_rect(r,Color("10232781") if response else Color("10232743"))


# Compact faces are shared by prompts and Q. Very dense
# grids use unambiguous short names; hovering always shows the full card.
func _compact_face(ui,card:Dictionary,r:Rect2,footer:="",picked:=false,hot:=false,locked:=false,responding:=false) -> void:
	var tint:=_tint(card)
	var ink:=RED_SUIT if Cards.red(card) else BLACK_SUIT
	var w:=r.size.x
	var h:=r.size.y
	var x:=r.position.x
	var y:=r.position.y
	if w<28.:
		ui.draw_rect(r,Color("ffe2a3") if picked or hot else Color("ebdbb7"))
		ui.draw_rect(Rect2(x,y,w,4.),ink)
		if w>13.:
			ui._word(card.name.left(1),Rect2(x,y+6,w,h-12.),16,tint,true)
		ui.draw_rect(Rect2(x,r.end.y-5,w,5),tint)
		if locked and not hot and not picked:ui.draw_rect(r,Color("12232a77"))
		return
	var border:=GOLD if picked or hot else (JADE if responding and not locked else Color("b89a63"))
	var emphasis:=picked or hot or (responding and not locked)
	var muted:=locked and not hot and not picked
	var strip:=footer!="" and h>=55.
	var foot_h:=clampf(h*.27,17.,24.) if strip else 0.
	var body_h:=h-foot_h
	var name:String=card.name
	if name.length()*12>w-5:
		name={"雌雄双股剑":"双股剑","青龙偃月刀":"青龙刀","过河拆桥":"拆桥","顺手牵羊":"顺手","无中生有":"无中","乐不思蜀":"乐","兵粮寸断":"兵粮","诸葛连弩":"连弩","丈八蛇矛":"蛇矛","方天画戟":"画戟","朱雀羽扇":"羽扇","白银狮子":"狮子"}.get(name,name)
		if name.length()*12>w-5:name=name.left(2)
	if h>=40.:ui.draw_rect(Rect2(r.position+Vector2(1,2),r.size),Color("030b1099"))
	ui._fade(r,Color("fff4d0") if picked else Color("f9efd9"),Color("f0cf8a") if picked else Color("e0cda8"))
	ui.draw_rect(r,border,false,1.)
	if emphasis:ui.draw_rect(r.grow(1.),border,false,1.7)
	var tick:=clampf(minf(w,h)*.20,7.,14.) if picked else 0.
	if body_h>=30.:
		var top:=clampf(body_h*.43,14.,28.)
		var mark_w:=w-4.-tick
		if body_h>=38. and mark_w>=51. and GearIcons.has_icon(card):
			top=maxf(top,21.)
			var side:=minf(top,mark_w-30.)
			GearIcons.paint(ui,card,Rect2(r.end.x-side-2,y+1,side,side))
			mark_w-=side
		ui._word(Cards.mark(card),Rect2(x+2+tick,y,mark_w,top),clampi(roundi(top*.74),12,17),ink)
		if body_h>=46.:ui.draw_line(Vector2(x+6,y+top),Vector2(r.end.x-6,y+top),Color(tint,.38))
		ui._word(name,Rect2(x+1,y+top,w-2,body_h-top),clampi(roundi((body_h-top)*.74),13,24),tint,true)
	else:
		ui._word(name,Rect2(x,y,w,h),clampi(roundi(h*.72),11,17),ink,true)
	if strip:
		var band:=Rect2(x+2,r.end.y-foot_h,w-4,foot_h-2)
		var bg:=Color("8b4824") if picked else (GUARD if responding and not locked else tint)
		ui.draw_rect(band,bg)
		ui._word(footer,band,clampi(roundi(foot_h*.74),12,16),SILK)
	elif picked:
		ui.draw_rect(Rect2(x,r.end.y-3,w,3),Color("b34b23"))
	if muted:ui.draw_rect(r,Color("10232781") if responding else Color("10232743"))
	if picked:
		var s:=tick
		var p:=Vector2(x,y)
		ui.draw_rect(Rect2(p,Vector2(s,s)),Color("a3431e"))
		ui.draw_polyline(PackedVector2Array([p+Vector2(.16,.51)*s,p+Vector2(.4,.75)*s,p+Vector2(.85,.24)*s]),SILK,1.7,true)


func _card(ui,b,owner:int,j:int,rect:Rect2,response:=false,option:=-1,action:="") -> void:
	var key:="card_%d"%j
	var card:Dictionary=b.hands[owner][j]
	var chosen:bool=response and (option in reserved or card.id in b.pending.context.get("selected_ids",[]))
	var picked:bool=selected==j or chosen
	var hover:bool=ui.over==key or (response and option>=0 and ui.over=="choice_%d"%option)
	var reversible:bool=chosen and toggling_skill(b)
	var locked:bool=(option<0 and not reversible) if response else _is_turn(b) and not _playable(b,j)
	var tint:=_tint(card)
	var r:=rect
	var compact:=rect.size.y<180.
	if compact:
		var lift:=5. if rect.size.y>=60. else 2.
		if picked:r.position.y-=lift
		elif hover:r.position.y-=lift*.6
	elif picked:r.position.y-=17 if response else 13
	elif hover:r.position.y-=7
	r=layout.place(motion,card.id,rect,r,j)
	var hit:=Rect2(r.position,Vector2(r.size.x,maxf(r.end.y,rect.end.y)-r.position.y))
	ui.tip_areas[key]=hit
	if not locked and (response or _is_turn(b)):
		ui.areas[key]=hit
		if response and option>=0 and not ui.areas.has("choice_%d"%option):
			# Leave explicit option-strip buttons in place when a skill also lists this card.
			var h:=minf(36.,r.size.y*.25)
			var pad:=minf(2.,r.size.x*.1)
			ui.areas["choice_%d"%option]=Rect2(r.position.x+pad,r.end.y-h,r.size.x-2.*pad,h)
	if not compact and r.size.x<70.:
		_spine(ui,card,r,picked,hover,locked,response,action)
		return
	if compact:
		var status:String=action if response else Cards.brief(card.name)
		if picked:status="撤回" if reversible else "已选"
		elif response and locked:status="不可用"
		elif not response and card.kind=="武器":status="范围 %d"%card.reach
		elif not response and card.name in GLOBALS:status="群体锦囊"
		elif not response and card.name in ["闪","无懈可击"]:status="仅响应"
		if status.length()*12>r.size.x-6:status=card.kind if not response else ("可响应" if not locked else "不可用")
		_compact_face(ui,card,r,status,picked,hover,locked,response)
		return
	var x:=r.position.x
	var y:=r.position.y
	var w:=r.size.x
	ui.draw_rect(Rect2(r.position+Vector2(3,5),r.size),Color("030b1099"))
	if picked or hover or (response and not locked):
		ui.draw_rect(r.grow(3),GOLD if picked or hover else JADE,false,2.5)
	ui._fade(r,Color("f7edd4"),Color("d3c29d") if locked else Color("e2d0ab"))
	ui.draw_rect(r,Color("b19058"),false,1.6)
	ui.draw_rect(r.grow(-5),Color(tint,.54),false,1.0)
	for sx in [x+5,x+w-5]:
		for sy in [y+5,r.end.y-5]:ui._jewel(Vector2(sx,sy),2.5,tint)
	var label:String=card.kind
	if label.ends_with("坐骑"):label="坐骑"
	if w<109:label=label.replace("普通锦囊","锦囊").replace("延时锦囊","延时")
	if w<81:label=""
	ui._word(Cards.mark(card),Rect2(x+7,y+5,w-14 if label=="" else 37.,27),17,RED_SUIT if Cards.red(card) else BLACK_SUIT,false,HORIZONTAL_ALIGNMENT_CENTER if label=="" else HORIZONTAL_ALIGNMENT_LEFT)
	if not label.is_empty():ui._word(label,Rect2(x+44,y+5,w-51,27),14,tint,false,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.draw_line(Vector2(x+12,y+32),Vector2(x+w-12,y+32),Color(tint,.43))
	ui._word(card.name,Rect2(x+4,y+32,w-8,36),27,tint,true)
	_glyph(ui,card,Vector2(x+w/2,y+95),tint)
	ui._word(Cards.brief(card.name),Rect2(x+6,y+121,w-12,30),16,Color("302b22"))
	ui.draw_rect(Rect2(x+6,y+151,w-12,34),tint)
	var footer:="使用"
	match card.kind:
		"武器":footer="范围 %d"%card.reach
		"防具","进攻坐骑","防御坐骑":footer="装备"
		"延时锦囊":footer="判定"
		"普通锦囊":footer="锦囊"
		_:
			if card.name in ["杀","雷杀","火杀"]:footer="攻击"
	if picked:footer="已选"
	elif card.name in ["闪","无懈可击"]:footer="仅响应"
	elif card.name in GLOBALS:footer="群体锦囊"
	elif locked:footer="暂不可用"
	elif not response and self_card(b,j):footer="自用" if confirm_mode else "点按自用"
	if not response and not _is_turn(b):
		ui.draw_rect(Rect2(x+6,y+151,w-12,34),Color("42555a"))
		footer="仅响应" if card.name in ["闪","无懈可击"] else ("范围 %d"%card.reach if card.kind=="武器" else "待命")
	if response:
		footer=("点此撤回" if w>=83 else "撤回") if reversible else ("已选" if chosen else ("不可用" if locked else action))
		if not locked:ui.draw_rect(Rect2(x+6,y+151,w-12,34),Color("8b4824") if chosen else GUARD)
	ui._word(footer,Rect2(x+4,y+151,w-8,33),15,SILK)
	if locked and not hover and not chosen:ui.draw_rect(r,Color("1023278c") if response else Color("10232743"))


func _pages_nav(ui,tag:String,x:float,y:float,page:int,total:int) -> void:
	if page>0:ui._press(tag+"_prev","上页",Rect2(x,y,57,34),false,15)
	ui._word("%d / %d"%[page+1,total],Rect2(x+58,y,65,34),16,SILK)
	if page+1<total:ui._press(tag+"_next","下页",Rect2(x+124,y,57,34),false,15)


func _hand(ui,b) -> void:
	var owner:=_hand_id(b)
	var count:int=b.hands[owner].size()
	var x:=HAND_LEFT
	ui._word("%s 手牌 · %d 张"%[b._name(owner),count],Rect2(x+2,620,198,37),20,SILK,true,HORIZONTAL_ALIGNMENT_LEFT)
	if _is_turn(b):
		var mode_rect:=Rect2(HAND_RIGHT-91,622,91,34)
		var mode_label:="确认模式" if confirm_mode else "快捷模式"
		if selected<0:ui._press("input_mode",mode_label,mode_rect,false,16)
		else:ui._word(mode_label,mode_rect,16,SOFT)
		if count>10 and ui.over.begins_with("card_"):
			var k:int=ui.over.get_slice("_",1).to_int()
			if k>=0 and k<count:
				var card:Dictionary=b.hands[owner][k]
				var label:=Cards.mark(card)+" "+str(card.name)
				var right:=HAND_RIGHT-193. if selected>=0 else 582.
				ui._word(label,Rect2(x+197,620,right-x-197,37),18,GOLD)
		if count>1:ui._press("organize","整理手牌",Rect2(HAND_RIGHT-188,622,91,34),false,16)
	elif support.active(self,b):
		ui._word("从右侧公共资源选择出牌人  →",Rect2(669,622,320,35),16,JADE,false,HORIZONTAL_ALIGNMENT_RIGHT)
	elif ui._auto():
		var action:="继续" if ui.cpu.paused else "暂停"
		ui._word("空格"+action+"   ·   下一步逐次结算",Rect2(672,622,316,35),16,SOFT,false,HORIZONTAL_ALIGNMENT_RIGHT)
	hand_faces(ui,b,owner)


# Keep one layout for normal play, skill costs, seat choices and responses.
func hand_faces(ui,b,owner:int,respond:=false,options:Dictionary={}) -> void:
	var hand:Array=b.hands[owner]
	if hand.is_empty():
		ui._word("此将暂无手牌",Rect2(HAND_LEFT,680,HAND_WIDTH,157),22,SOFT,true)
		return
	var positions:Array=layout.indices(b,owner)
	var slots:Array[Rect2]=layout.grid(hand.size(),Rect2(HAND_LEFT,665,HAND_WIDTH,209),true)
	if motion!=null and slots[0].size.y>=180.:motion.row(hand.size(),HAND_RIGHT)
	for n in positions.size():
		var j:int=positions[n]
		var k:int=options.get(hand[j].id,-1)
		var action:String=reply.hand_action(b.pending,k) if k>=0 else ""
		_card(ui,b,owner,j,slots[n],respond,k,action)


func _option_card(b,index:int) -> Dictionary:
	if not _responding(b) or index<0 or index>=b.pending.cards.size():return {}
	return b.pending.cards[index] if b.pending.cards[index] is Dictionary else {}


func _opener(ui,b) -> void:
	# Neither side may inspect an initial hand before wind chooses the starter.
	_text(ui,"开局先手",Rect2(54,641,244,48),28,GOLD,true)
	_para(ui,"每轮交换先手。竖牌待命，横牌表示本轮已行动。",54,716,251,18,SILK,4)
	if not _responding(b):
		ui._word("风方正在决定先手",Rect2(378,680,1008,137),27,SILK,true)
		return
	for j in 2:
		var team:int=b.wind_side if j==0 else 1-b.wind_side
		var chief:String=b.NAMES[b.heroes[3*team+1]]
		var accent:=JADE if j==0 else VERMILION
		var x:=409.0+493.0*j
		ui._word("%s  ·  %s"%[b.side_name(team),chief],Rect2(x,648,438,48),26,accent,true)
		ui._press("choice_%d"%j,b.pending.labels[j],Rect2(x,711,438,72),j==0,23)
		ui._word("下一轮由%s先行"%b.side_name(1-team),Rect2(x,801,438,40),17,SOFT)


func _public_pool(ui,pool:Array) -> void:
	_text(ui,"五谷丰登  ·  余牌 %d 张"%pool.size(),Rect2(25,631,214,43),23,GOLD,true)
	for j in pool.size():
		var card:Dictionary=pool[j]
		var r:=Rect2(25+109*(j%2),686+48*floori(j/2.),105,40)
		ui.draw_rect(r,Color("10252c"))
		ui.draw_rect(r,Color(EDGE,.65),false,1)
		var mark_color:=VERMILION if Cards.red(card) else SOFT
		ui._word(Cards.mark(card),Rect2(r.position.x+2,r.position.y,36,40),15,mark_color)
		ui._word(card.name,Rect2(r.position.x+38,r.position.y,66,40),16,SILK,true)


func _preview(ui,b,info:Dictionary) -> void:
	if info.has("blocked"):
		_text(ui,"攻击无效",Rect2(25,631,214,43),23,GOLD,true)
		_para(ui,info.blocked+"会挡下这张黑色【杀】，不会触发连环。",25,682,214,17,SILK,5)
		return
	var hits:Array=info.hits
	var title:String=info.element+"伤害  ·  命中预估"
	_text(ui,title,Rect2(25,631,214,43),22,GOLD,true)
	for j in hits.size():
		var hit:Dictionary=hits[j]
		var r:=Rect2(25+109*(j%2),681+42*floori(j/2.),105,36)
		var tint:=VERMILION if _mine(hit.seat) else SILK
		ui.draw_rect(r,Color("552720d0") if _mine(hit.seat) else Color("122931da"))
		ui._word(str(j+1),Rect2(r.position.x,r.position.y,17,36),15,GOLD)
		ui._word(b._name(hit.seat),Rect2(r.position.x+17,r.position.y,57,36),18,tint,true)
		ui._word("−%d"%hit.amount,Rect2(r.position.x+74,r.position.y,31,36),18,tint)
	_text(ui,"按序传导，主将阵亡即停止" if hits.size()>1 else "没有其他角色受到传导",Rect2(25,804,214,30),16,SOFT)


func _notices(ui,b) -> void:
	var shown:Array=ui.notices.filter(func(n):return not n.card.is_empty())
	var judged:=not shown.is_empty()
	if not judged:shown=ui.notices
	var heading:="判定结果" if judged else "自动结算"
	if b.pending.get("kind","")=="replace":heading="判定中"
	_text(ui,heading,Rect2(25,631,214,37),21,GOLD,true)
	var last:=maxi(0,shown.size()-3)
	for j in range(last,shown.size()):
		var note:Dictionary=shown[j]
		var y:=672+(j-last)*36
		var subject:String=b._name(note.seat)+"  " if note.seat>=0 else ""
		if judged:
			_text(ui,subject+note.why,Rect2(25,y,92,32),16,SILK)
			ui.draw_rect(Rect2(119,y+1,43,30),Color("efdfba"))
			ui._word(Cards.mark(note.card),Rect2(119,y+1,43,30),17,RED_SUIT if Cards.red(note.card) else BLACK_SUIT)
			var caption:String=note.result if not note.result.is_empty() else note.card.name
			if (j<shown.size()-1 and shown[j+1].why==note.why and shown[j+1].seat==note.seat) or heading=="判定中":caption=note.card.name
			ui._word(caption,Rect2(163,y,76,32),16,SOFT)
		else:_text(ui,subject+note.why,Rect2(25,y,214,32),16,SILK)


func _intel(ui,b) -> void:
	var seat:=_look
	var over:String=ui.over
	var owner:=_hand_id(b)
	# Short automatic passes belong in the status line. Keep the portrait
	# in place instead of swapping the whole panel during every attack.
	var brief:bool=ui.perspective.engaged and not ui.notices.is_empty() and ui.notices.all(func(n):return n.card.is_empty())
	if brief:
		var last:Dictionary=ui.notices.back()
		var subject:String=b._name(last.seat)+"  " if last.seat>=0 else ""
		_text(ui,subject+last.why,Rect2(25,839,214,32),16,GOLD)
	else:_text(ui,"牌堆 %d    ·    弃牌 %d"%[b.deck.size(),b.discard.size()],Rect2(25,839,214,32),16,SOFT)
	if _responding(b) and b.pending.kind=="counter" and not b.pending.context.pool.is_empty():
		_public_pool(ui,b.pending.context.pool)
		return
	if support.active(self,b):
		ui.perspective.profile(ui,b,self)
		var tip:="选谁的牌就由谁打出"
		if support.multiple():
			tip="选后位武将，前位本次放弃"
		ui._word(tip,Rect2(25,786,214,39),17,SOFT)
		return
	if over.begins_with("unit_"):
		seat=clampi(over.trim_prefix("unit_").to_int(),0,5)
		if _is_turn(b) and selected>=0 and selected!=SPEAR:
			var info:Dictionary=b.elemental_preview(selected,seat)
			if not info.is_empty():
				_preview(ui,b,info)
				return
	if ui.perspective.engaged:seat=ui.perspective.seat
	var id:int=b.heroes[seat]
	var idx:=selected if selected>=0 else _detail
	if over.begins_with("card_"):idx=over.trim_prefix("card_").to_int()
	var ability:PackedStringArray=b.SKILLS[id].split(" · ")
	var heading:String=b.NAMES[id]+"  ·  "+ability[0]
	var detail:String=ability[1]
	var card:Dictionary={}
	if over in _zone_cards:
		card=_zone_cards[over]
	elif over.begins_with("choice_"):
		card=_option_card(b,over.trim_prefix("choice_").to_int())
	elif not over.begins_with("unit_") and not (ui.local_duel and b.winner!=-1):
		if idx>=0 and idx<b.hands[owner].size():
			card=b.hands[owner][idx]
		elif idx==SPEAR or over=="spear":
			heading="丈八蛇矛  ·  范围 3"
			detail=Cards.DATA["丈八蛇矛"][2]
	if not card.is_empty():
		heading=card.name+"  ·  "+(card.kind if card.reach<=0 else "范围 %d"%card.reach)
		detail=Cards.DATA[card.name][2]
		if not ui.perspective.engaged:ui._word(Cards.mark(card),Rect2(192,633,47,39),18,VERMILION if Cards.red(card) else SOFT)
	if ui.perspective.engaged:
		ui.perspective.profile(ui,b,self)
		if toggling_skill(b):
			var key:=toggle_key(b)
			if key!="spear":
				var slot:=_rebel_slot if key=="rebel" else _skill_slot
				var caption:String="取消" if slot.size.x<90 else "取消 "+b.pending.context.toggle_skill
				ui._press(key,caption,slot,false,18)
				ui.draw_rect(Rect2(slot.position.x,slot.end.y-3,slot.size.x,3),GOLD)
		elif selected>=0 or not b.pending.is_empty():
			if not card.is_empty():
				_text(ui,Cards.mark(card)+"  "+card.name+"   ·   "+Cards.brief(card.name),Rect2(25,789,214,35),17,GOLD)
			elif idx==SPEAR:_text(ui,"丈八蛇矛   ·   两张手牌当杀",Rect2(25,789,214,35),17,GOLD)
	elif not ui.notices.is_empty() and selected<0 and card.is_empty() and b.winner<0:
		_notices(ui,b)
	elif ui._auto() and card.is_empty() and not over.begins_with("unit_") and not b.log_lines.is_empty():
		# Keep the last few public messages visible as the turn advances.
		ui._word("最近战况",Rect2(25,627,117,36),21,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
		ui._press("history","查看战报",Rect2(151,628,88,32),false,16)
		for j in mini(4,b.log_lines.size()):
			var line:String=b.log_lines[-1-j]
			if line.length()>16:line=line.left(15)+"…"
			var y:=669+40*j
			ui._jewel(Vector2(29,y+15),3 if j==0 else 2,GOLD if j==0 else SOFT)
			ui._word(line,Rect2(38,y,201,30),17,SILK if j==0 else SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
		return
	elif card.is_empty() and b.pending.is_empty() and not over.begins_with("card_") and selected<0 and _detail<0:
		_text(ui,heading,Rect2(25,631,214,43),22,GOLD,true)
		_para(ui,detail,25,680,214,17,SILK,3)
	else:
		_text(ui,heading,Rect2(25,631,165,43),23,GOLD,true)
		_para(ui,detail,25,682,214,17,SILK,4 if selected<0 and b.pending.is_empty() else 6)
	if selected<0 and b.pending.is_empty():
		var options:Array=b.skill_options() if _is_turn(b) else []
		var personal:String=b.Actives.SKILL.get(b._name(b.active),"") if _is_turn(b) else ""
		var both:bool="陷嗣" in options and not personal.is_empty()
		var slot:=Rect2(25,786,65 if both else 111,44)
		if personal in options:
			_skill_slot=slot
			ui._press("skill",personal if both else "发动 "+personal,slot,true,19)
		elif not personal.is_empty():
			ui.tip_areas["skill"]=slot
			ui.draw_rect(slot,Color("102128"))
			ui.draw_rect(slot,Color("425557"),false,1)
			ui._word(personal if both else personal+" · 不可用",slot,16,Color("899a9c"))
		if "陷嗣" in options:
			_rebel_slot=Rect2(95,786,78,44) if both else slot
			ui._press("rebel","陷嗣 · 杀",_rebel_slot,true,16)
		ui._press("detail_%d"%id,"详情" if both else "技能详情",Rect2(178,786,61,44) if both else Rect2(142,786,97,44),false,17)


func paint(ui,b) -> void:
	_sync(b)
	ui.perspective.follow(ui,self,b)
	_zone_cards.clear()
	var choices:Array=b.available() if b.side==viewer and b.pending.is_empty() else []
	var valid:=_targets(b)
	_header(ui,b)
	if ui.glance.opened:
		for i in 6:_unit(ui,b,i,[],[])
		for key in ui.areas.keys():
			if key.begins_with("unit_") or key.begins_with("profile_") or key.begins_with("equip_") or key.begins_with("judgment_") or key.begins_with("read_"):
				ui.areas.erase(key)
		ui.tip_areas.clear()
	else:
		for i in 6:_unit(ui,b,i,choices,valid)
	if b.winner<0 and not _opening_choice(b):
		var showing:bool=ui.skill_flash.busy() and not ui.glance.opened
		if showing:ui.skill_flash.accents(ui,b,self)
		if b.pending.get("kind")=="ignite":
			if showing:ui.skill_flash.paint(ui,b,self,true,true)
			ui.plays.fire_prompt(ui,b,self,showing)
		elif not ui.outcomes.entries.is_empty() and not ui.glance.opened:
			ui.outcomes.paint(ui,b,self)
		elif not ui.zones.recent.is_empty():
			var with_skill:bool=ui.skill_flash.busy() and not ui.glance.opened
			ui.zones.paint(ui,b,self,with_skill)
			if with_skill:ui.skill_flash.paint(ui,b,self,true)
		elif ui.skill_flash.busy() and not ui.glance.opened:
			var paired:bool=ui.plays.beside_skill(ui,b,self)
			ui.skill_flash.paint(ui,b,self,paired)
		else:ui.plays.paint(ui,b,self)
	ui._fade(Rect2(-ui.origin.x,593,ui.size.x,307+ui.origin.y),Color("04121900"),Color("030f16ef"))
	ui.draw_line(Vector2(50,615),Vector2(1390,615),Color(EDGE,.64),1)
	if ui.glance.opened:
		ui.glance.paint(ui)
		support.paint(ui,b,self)
		return
	ui.perspective.wash(ui,b)
	_guide(ui,b,choices)
	ui.draw_line(Vector2(253,634),Vector2(253,874),Color(EDGE,.6))
	if _opening_choice(b):
		_opener(ui,b)
		return
	if ui.local_duel and b.winner!=-1:
		_text(ui,"终局战报",Rect2(386,639,540,42),23,GOLD,true)
		var start:=maxi(0,b.log_lines.size()-4)
		for j in range(start,b.log_lines.size()):
			_text(ui,b.log_lines[j],Rect2(386,692+40*(j-start),986,37),19,SILK)
	else:
		if _responding(b) and not support.active(self,b):reply.paint(self,ui,b)
		else:_hand(ui,b)
		if b.winner<0:support.paint(ui,b,self)
	_intel(ui,b)

