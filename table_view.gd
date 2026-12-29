extends RefCounted
## Read-only table inspection. Never keep a card reference between players.
const Cards = preload("res://cards.gd")
const GearIcons = preload("res://gear_icons.gd")
const Warriors = preload("res://warriors.gd")
const GOLD := Color("e1c184")
const SILK := Color("f8ebcf")
const SOFT := Color("b3c6c2")
const WIND := Color("8ed8bf")
const BLAST := Color("f4a287")
const LINE := Color("756c52")
const DARK := Color("09191f")
const SLOTS := ["武器", "防具", "进攻坐骑", "防御坐骑"]
const COLUMNS := 6
const PLAYER := 0
const STORED := 1
const PUBLIC := 2
const DISCARDS := 3

var seat := 1
var tab := PLAYER
var skill := 0
var page := 0
var selected := -1


func _available(ui) -> bool:
	if ui.mode != "duel" or ui.b == null or ui.board == null or ui.passing_to >= 0:
		return false
	# Switching players must go through the handoff screen even if the old
	# player happened to press Q on the frame when control changed.
	return not ui.local_duel or ui.b.winner != -1 or ui.b.controller() == ui.board.viewer


func _viewer(ui) -> int:
	return ui.board.viewer if ui.local_duel else 0


func _private(ui) -> bool:
	return _available(ui) and ui.b.winner == -1 and ui.b.pending.get("kind", "") != "opener" and ui.b._team(seat) == _viewer(ui)


func _reset_cards(which: int = PLAYER) -> void:
	tab = which
	page = 0
	selected = -1


func open(ui, target: int = -1, zone: String = "") -> void:
	if not _available(ui):return
	seat = target
	if seat < 0 or seat >= 6:
		seat = ui.board._hand_id(ui.b)
		if ui.b._team(seat) != _viewer(ui):
			seat = _viewer(ui) * 3 + 1
	skill = 0
	_reset_cards()
	if zone.begins_with("equip_") or zone.begins_with("judgment_"):
		var pile: Array = ui.b.equipment[seat] if zone.begins_with("equip_") else ui.b.judgments[seat]
		var j := zone.get_slice("_",2).to_int()
		if j >= 0 and j < pile.size():
			selected = _entries(ui).find_custom(func(e):return is_same(e.card,pile[j]))
	ui.dialog = "table_view"
	ui.queue_redraw()


func handle(ui, key: String) -> void:
	if ui.dialog != "table_view" or not _available(ui) or not key in ui.areas:return
	var index := key.get_slice("_", 2).to_int()
	match key.get_slice("_", 1):
		"seat":
			seat = index
			skill = 0
			_reset_cards()
		"tab":
			_reset_cards(index)
		"skill":
			skill = index
		"card":
			selected = index
		"prev", "next":
			page = maxi(0, page + (1 if key == "tv_next" else -1))
			selected = -1
	ui.queue_redraw()


func _add(rows: Array, c: Dictionary, label: String) -> void:
	if c.get("name", "") in Cards.DATA:
		rows.append({"card":c, "label":label})


func _entries(ui) -> Array:
	var rows := []
	if not _available(ui):return rows
	var b = ui.b
	match tab:
		PLAYER:
			if _private(ui):
				for c in b.hands[seat]:_add(rows, c, "手牌")
			for c in b.equipment[seat]:_add(rows, c, c.kind)
			for j in b.judgments[seat].size():
				_add(rows, b.judgments[seat][-1-j], "第%d个判定" % (j+1))
		STORED:
			if _private(ui):
				for c in b.piles[seat]:
					var zone:String={"刘封":"逆","程昱":"伏兵"}.get(b._name(seat),"引兵")
					if zone=="伏兵":
						var record:Variant=b.state[seat].get("ambush",{}).find_key(c.id)
						if record!=null:zone+=" · "+str(record)
					_add(rows,c,zone)
				for c in b.turn[seat].stored:_add(rows, c, "回合末归还")
		PUBLIC:
			# A pending prompt often contains private cards, including deck
			# arrangements. Only the explicitly revealed harvest pool is public.
			if not b.frame.is_empty():
				_add(rows, b.frame.card, "结算中")
			if ui.notice_seconds > 0:
				for event in ui.notices:
					_add(rows, event.card, b._name(event.seat) + " 翻牌")
			if b.pending.get("kind", "") == "replace" and b.pending.context.has("judgment"):
				_add(rows, b.pending.context.judgment, "当前判定牌")
			if b.pending.get("kind", "") == "harvest":
				for c in b.pending.cards:_add(rows, c, "五谷丰登")
			elif b.pending.get("kind", "") == "counter":
				for c in b.pending.context.get("pool", []):_add(rows, c, "五谷丰登")
			for i in 6:
				for c in b.equipment[i]:_add(rows, c, b._name(i) + " 装备")
				for j in b.judgments[i].size():
					_add(rows, b.judgments[i][-1-j], b._name(i) + " 判定")
		DISCARDS:
			for j in b.discard.size():_add(rows, b.discard[-1-j], "弃牌堆")
	return rows


func _text(ui, s: String, x: int, y: int, width: int, height: int, px: int = 18, tint: Color = SILK, brush: bool = false) -> void:
	ui._word(s, Rect2(x,y,width,height), px, tint, brush, HORIZONTAL_ALIGNMENT_LEFT)


func _para(ui, s: String, x: int, y: int, width: int, step: int, px: int) -> void:
	var line := ""
	for ch in s:
		var measured: float = ui.regular.get_string_size(line+ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if measured > width or (measured > width-px and ch not in "，。！？、】）”"):
			_text(ui, line, x, y, width, step, px)
			line = ""
			y += step
		line += ch
	if line != "":_text(ui, line, x, y, width, step, px)


func _header(ui) -> void:
	var b = ui.b
	_text(ui, "牌桌一览", 145, 56, 230, 53, 34, GOLD, true)
	var perspective: String = ui._person(_viewer(ui)) + "  ·  " + ui._faction(_viewer(ui))
	if b.winner != -1:perspective = "对局结束"
	if b.pending.get("kind", "") == "opener":perspective = "等待风方决定先手"
	_text(ui, perspective, 358, 58, 272, 52, 18, SOFT)
	ui._word("查看期间暂停对局    ·    Q 或 Esc 返回", Rect2(709,58,470,52), 17, SOFT, false, HORIZONTAL_ALIGNMENT_RIGHT)
	ui._press("close", "返回牌桌", Rect2(1203,62,141,44), false, 18)
	for n in 6:
		var i := (n + _viewer(ui)*3) % 6
		var key := "tv_seat_%d" % i
		var x := 95 + n*208 + (12 if n>=3 else 0)
		var r := Rect2(x,133,197,63)
		var tint := WIND if b._team(i) == b.wind_side else BLAST
		ui.areas[key] = r
		ui.draw_rect(r, Color("283d40") if i == seat or key == ui.over else DARK)
		ui.draw_rect(r, GOLD if i == seat or key == ui.over else Color(tint,.4), false, 2.0 if i==seat else 1.0)
		ui._face(b.heroes[i], Rect2(x+5,138,50,53), .2)
		_text(ui, ui._faction(b._team(i)) + "  " + ui.SEATS[i%3], x+67, 137, 125, 23, 15, tint)
		_text(ui, b._name(i), x+66, 159, 67, 31, 21, SILK, true)
		var number := "%d/%d" % [b.hp[i], b.max_hp[i]]
		if b.hp[i] <= 0:number = "濒死" if b.dying == i else "阵亡"
		ui._word(number, Rect2(x+131,160,55,29), 16, SOFT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		if i == seat:ui.draw_rect(Rect2(x,193,197,3), GOLD)


func _profile(ui) -> void:
	var b = ui.b
	var id: int = b.heroes[seat]
	var state: Dictionary = b.state[seat]
	var portrait := Rect2(99,231,151,213)
	ui._face(id, portrait)
	ui.draw_rect(portrait.grow(3), LINE, false)
	ui._corners(portrait.grow(5), 15)
	_text(ui, b._name(seat), 275, 223, 178, 54, 35, GOLD, true)
	var position: String = ui._faction(b._team(seat)) + "  ·  " + ui.SEATS[seat%3]
	_text(ui, position + ("  ·  男" if b.male(seat) else "  ·  女"), 276, 280, 278, 31, 18, SOFT)
	var life := "体力  %d / %d    攻击范围  %d" % [b.hp[seat], b.max_hp[seat], b.reach(seat)]
	_text(ui, life, 276, 323, 280, 34, 18)
	var status := "已行动" if b.acted[seat] else "未行动"
	if b.active == seat:status = "行动中"
	if b.hp[seat] <= 0:status = "濒死" if b.dying == seat else "阵亡"
	if b.chained[seat]:status += "  ·  连环"
	_text(ui, status, 276, 367, 278, 33, 18, WIND)
	var flags := PackedStringArray()
	if b.turn[seat].silent:flags.append("封技")
	if state.awake:flags.append("已觉醒")
	if state.spent or state.get("saved",false):flags.append("限定技已用")
	if state.fury:flags.append("裸衣增伤")
	if b._name(seat) == "严颜":flags.append("拒战 · 阴" if state.yin else "拒战 · 阳")
	_text(ui, "   ".join(flags), 276, 408, 280, 33, 17, GOLD)
	ui.draw_line(Vector2(95,471), Vector2(549,471), LINE)
	_text(ui, "武将技能", 95, 487, 148, 32, 21, GOLD, true)
	var skills: PackedStringArray = Warriors.DETAILS[id].split("\n", false)
	skill = clampi(skill, 0, skills.size()-1)
	var awakened_by := ""
	for i in skills.size():
		var name: String = skills[i].get_slice("】",0).trim_prefix("【")
		if i < skill and "觉醒技" in skills[i]:awakened_by = name
		ui._press("tv_skill_%d"%i, name, Rect2(95+i*116,536,106,43), i == skill, 19)
	_para(ui, skills[skill].substr(skills[skill].find("】")+1), 95, 593, 456, 28, 18)
	if awakened_by != "" and not state.awake and not skills[skill].begins_with("【博图】"):
		_text(ui, "发动【" + awakened_by + "】觉醒后获得", 95, 789, 455, 28, 16, GOLD)
	if skills.size()>1:
		ui._word("点击技能名查看说明", Rect2(250,487,300,32), 16, SOFT, false, HORIZONTAL_ALIGNMENT_RIGHT)


func _card(ui, entry: Dictionary, idx: int, x: int, y: int) -> void:
	var c: Dictionary = entry.card
	var key := "tv_card_%d" % idx
	var rect := Rect2(x, y, 110, 137)
	var tint: Color = ui.board._tint(c)
	ui.areas[key] = rect
	ui._fade(rect, Color("f7edd4"), Color("e2d0ab"))
	ui.draw_rect(rect.grow(-4), Color(tint,.60), false)
	if idx == selected or ui.over == key:ui.draw_rect(rect.grow(3), GOLD if idx==selected else SILK, false, 2)
	_text(ui, Cards.mark(c), x+9, y+5, 52, 26, 17, Color("ab3722") if Cards.red(c) else Color("16222a"))
	var tag: String = "坐骑" if c.kind.ends_with("坐骑") else c.kind
	ui._word(tag, Rect2(x+60,y+5,40,26), 15, tint, false, HORIZONTAL_ALIGNMENT_RIGHT)
	ui.draw_line(Vector2(x+10,y+33), Vector2(x+100,y+33), Color(tint,.5))
	ui._word(c.name, Rect2(x,y+34,110,40), 25, tint, true)
	if GearIcons.has_icon(c):
		GearIcons.paint(ui,c,Rect2(x+7,y+65,35,35))
		ui._word(Cards.brief(c.name),Rect2(x+42,y+68,63,29),15,DARK)
	else:
		ui._word(Cards.brief(c.name), Rect2(x,y+73,110,25), 16, DARK)
	ui.draw_rect(Rect2(x+5,y+102,100,30), tint)
	ui._word(entry.label, Rect2(x+5,y+102,100,30), 15, SILK)


func _pager(ui, count: int, size: int) -> void:
	var total := maxi(1, ceili(count / float(size)))
	page = clampi(page, 0, total-1)
	if total <= 1:return
	if page > 0:ui._press("tv_prev","‹",Rect2(1159,279,45,33),false,25)
	ui._word("%d / %d" % [page+1,total], Rect2(1204,279,96,33), 17, SILK)
	if page + 1 < total:ui._press("tv_next","›",Rect2(1300,279,45,33),false,25)


func _hand_grid(ui,rows:Array,total:int) -> void:
	# Match the active hand and Q without exposing any cards from other seats.
	var slots:Array[Rect2]=ui.board.layout.grid(total,Rect2(610,326,735,109 if total<=12 else 137))
	for i in total:
		var key:="tv_card_%d"%i
		ui.areas[key]=slots[i]
		var c:Dictionary=rows[i].card
		var footer:String=Cards.brief(c.name) if slots[i].size.y>95. else ""
		ui.board._compact_face(ui,c,slots[i],footer,false,i==selected or ui.over==key)


func _default(ui, rows: Array) -> void:
	var b = ui.b
	var hand: int = b.hands[seat].size()
	var visible := hand if _private(ui) else 0
	_text(ui, "手牌  ·  %d 张" % hand, 610, 279, 400, 33, 18, GOLD)
	if selected < 0 and not rows.is_empty():selected = 0
	if visible == 0:
		var title := "暂无手牌"
		if hand > 0:title = "对方手牌不可见" if b._team(seat) != _viewer(ui) else "当前手牌不可见"
		ui.draw_rect(Rect2(610,326,735,137), DARK)
		ui._word(title, Rect2(610,326,735,137), 20, SOFT)
	elif visible>COLUMNS:
		_hand_grid(ui,rows,visible)
	else:
		for n in visible:_card(ui, rows[n], n, 610+n*125, 326)
	_text(ui, "装备区", 610, 474, 300, 33, 18, GOLD)
	_text(ui, "判定区  ·  先判左侧", 1110, 474, 250, 33, 18, GOLD)
	for n in COLUMNS:
		var r := Rect2(610+n*125,515,110,137)
		ui.draw_rect(r,DARK)
		ui.draw_rect(r,Color(LINE,.6),false)
		ui._word(SLOTS[n] if n<4 else "空", r, 16, SOFT)
	for i in range(visible,rows.size()):
		var slot := SLOTS.find(rows[i].card.kind)
		if slot < 0:slot = 4 + i - visible - b.equipment[seat].size()
		_card(ui, rows[i], i, 610+slot*125, 515)


func _other(ui, rows: Array) -> void:
	var title: String = ["", "武将牌上", "已公开的牌", "弃牌堆  ·  最近弃置在前"][tab]
	var hidden := tab == STORED and not _private(ui)
	if not hidden:title += "    %d 张" % rows.size()
	_text(ui, title, 610, 279, 530, 33, 18, GOLD)
	_pager(ui, rows.size(), 2*COLUMNS)
	if rows.is_empty():
		ui._word("暂存的牌面不可见" if hidden else "暂无牌张", Rect2(610,326,735,326), 20, SOFT)
		return
	var offset := page * 2 * COLUMNS
	if selected < 0:selected = offset
	for n in mini(2*COLUMNS,rows.size()-offset):
		var j := offset + n
		_card(ui, rows[j], j, 610+n%COLUMNS*125, 326+floori(n/float(COLUMNS))*174)


func _detail(ui, rows: Array) -> void:
	var zone := Rect2(610,677,735,143)
	ui.draw_rect(zone,DARK)
	ui.draw_line(zone.position, Vector2(1345,677), LINE)
	if rows.is_empty():
		ui._word("点击其他角色或切换牌区查看更多牌面", zone, 18, SOFT)
		return
	if selected < 0 or selected >= rows.size() or not "tv_card_%d"%selected in ui.areas:
		selected = page * (COLUMNS if tab==PLAYER else 2*COLUMNS)
	var focus:=selected
	if ui.over.begins_with("tv_card_") and ui.over in ui.areas:
		focus=ui.over.trim_prefix("tv_card_").to_int()
	var row: Dictionary = rows[focus]
	var c: Dictionary = row.card
	var title: String = c.name + "  " + Cards.mark(c)
	_text(ui, title, 631, 689, 276, 36, 22, GOLD)
	if GearIcons.has_icon(c):GearIcons.paint(ui,c,Rect2(892,682,48,48))
	var kind: String = c.kind + ("  ·  范围 %d"%c.reach if c.kind=="武器" else "")
	ui._word(kind, Rect2(961,689,360,36), 17, SOFT, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_para(ui, Cards.DATA[c.name][2], 631, 733, 695, 27, 18)


func paint(ui) -> void:
	if not _available(ui):return
	ui._panel(Rect2(54,32,1332,836))
	_header(ui)
	ui.draw_line(Vector2(578,223), Vector2(578,820), LINE)
	_profile(ui)
	var labels := ["角色牌区","武将牌上","公开牌","弃牌堆"]
	for k in labels.size():
		ui._press("tv_tab_%d" % k, labels[k], Rect2(610+k*186,224,177,42), tab == k, 18)
	var rows := _entries(ui)
	if tab == PLAYER:_default(ui, rows)
	else:_other(ui, rows)
	_detail(ui, rows)

