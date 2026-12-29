extends RefCounted
## A read-only reference. It only needs the catalog, never a player's private state.

const Cards = preload("res://cards.gd")
const GearIcons = preload("res://gear_icons.gd")
const TABS = ["规则概览", "基本", "普通锦囊", "延时锦囊", "武器", "防具", "坐骑"]
const TIPS = [
	"按住 Q 看己方三将手牌，松开收起  ·  点头像或装备看详情  ·  横拖排序，上拖选人  ·  Enter 确认  ·  F11 全屏",
	"【杀】共用次数。响应决斗或南蛮入侵时打出的【杀】，不消耗次数和酒增伤。",
	"连环按首次实际伤害传导，其他人各自计算防具，传导结束后一起重置。重铸不能被【无懈可击】抵消。",
	"同名延时锦囊不能重复放置。后放先判，每张延时锦囊可在判定前用【无懈可击】抵消。",
	"武器决定攻击范围。顺手牵羊和兵粮寸断依然只能指定距离 1 以内的目标。",
	"八卦阵的红色判定包括红桃和方块。仁王盾防御的黑色攻击包括黑桃和梅花。",
	"与自己距离为 0。对他人按存活座次计算，再加目标防御坐骑，减自己的进攻坐骑，计入技能后最低为 1。"
]
const WARM := Color("f4a287")
const COOL := Color("8ed8bf")
const MUTED := Color("496061")
var page := 0
var face_view := false
var face_rows := {}
var suit_counts := []
var groups:Array = []
var counts:Array = []


func _init() -> void:
	for _i in TABS.size():
		groups.append([])
		counts.append(0)
		suit_counts.append([0, 0, 0, 0])
	for title in Cards.DATA:
		var kind:String=Cards.DATA[title][1]
		var tab:=TABS.find("坐骑" if kind.ends_with("坐骑") else kind)
		groups[tab].append(title)
		counts[tab]+=Cards.DATA[title][0]
		counts[0]+=Cards.DATA[title][0]
		# Only the printed deck is public. Never consult a match's draw pile.
		face_rows[title]=[]
		for k in 4:
			var symbol:String=Cards.SUITS.values()[k]
			var ranks:=PackedStringArray()
			for rank in Cards.RANKS:
				var copies:int=Cards.FACES[title].count(symbol+rank)
				if copies==0:continue
				suit_counts[tab][k]+=copies
				suit_counts[0][k]+=copies
				ranks.append(rank if copies==1 else "%s×%d"%[rank,copies])
			face_rows[title].append(ranks)


func handle(key:String) -> void:
	if key=="book_faces":
		if page==0:page=1
		face_view=not face_view
		return
	var number:=key.trim_prefix("book_")
	if key.begins_with("book_") and number.is_valid_int() and number.to_int() in range(TABS.size()):
		page=number.to_int()
		if page==0:face_view=false


func paint(ui) -> void:
	ui._panel(Rect2(112,36,1216,828))
	ui._word("花色点数" if face_view else "行军手册",Rect2(207,59,222,54),36,ui.GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
	ui._word("全牌库   %d 种  ·  %d 张"%[Cards.DATA.size(),counts[0]],Rect2(426,65,286,44),20,ui.SILK)
	var total:="每种花色 %d 张"%suit_counts[0][0] if face_view else "装备共 %d 张"%(counts[4]+counts[5]+counts[6])
	ui._word(total,Rect2(722,65,197,44),17,ui.SOFT)
	ui._press("book_faces","查看牌效" if face_view else "花色点数",Rect2(960,64,179,45),face_view,18)
	ui._press("close","返回",Rect2(1171,64,114,45),false,18)
	for tab in TABS.size():
		var label:String=TABS[tab] if tab==0 else "%s   %d 张"%[TABS[tab],counts[tab]]
		ui._press("book_%d"%tab,label,Rect2(150+164*tab,132,156,49),page==tab,17 if tab in [2,3] else 19)
	if page==0:
		_overview(ui)
	else:
		_catalog(ui)
	ui.draw_line(Vector2(150,786),Vector2(1290,786),MUTED)
	var tip:String="×2 表示同一花色和点数有两张。每局只洗牌序，牌名、花色和点数固定。" if face_view else TIPS[page]
	ui._word(tip,Rect2(150,796,1140,42),18,ui.SOFT)


func _overview(ui) -> void:
	var rows:PackedStringArray=ui.Battle.RULES.split("\n",false)
	var dy:=mini(61,floori(568./maxi(rows.size(),1)))
	var top:=491-floori(rows.size()*dy*0.5)
	for j in rows.size():
		var y:=top+dy*j
		if j%2==0:ui.draw_rect(Rect2(150,y,1140,dy),Color("162f34"))
		ui._word("%02d"%(j+1),Rect2(155,y,90,dy),22,ui.GOLD,true)
		ui._jewel(Vector2(254,y+dy*0.5),3,ui.GOLD)
		_description(ui,rows[j],Rect2(297,y,974,dy),21)


func _description(ui,text:String,area:Rect2,font_size:int) -> void:
	# Font metrics differ between KaiTi and the fallback CJK fonts.
	while font_size>15 and ui.regular.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>area.size.x-4:
		font_size-=1
	ui._word(text,area,font_size,ui.SILK,false,HORIZONTAL_ALIGNMENT_LEFT)


func _catalog(ui) -> void:
	var titles:Array=groups[page]
	var extra:=page in [4,6]
	var effect_x:=483 if extra else 375
	var gear:=page>=4
	var name_x:=198 if gear else 146
	var name_w:=106 if gear else 132
	var count_x:=298 if gear else 274
	ui._word("牌名",Rect2(name_x,196,name_w,45),17,ui.SOFT)
	ui._word("张数",Rect2(count_x,196,66,45),17,ui.SOFT)
	if not face_view:
		if extra:
			ui._word("攻击范围" if page==4 else "用途",Rect2(352,196,100,45),17,ui.SOFT)
		ui._word("使用与效果",Rect2(effect_x,196,320,45),17,ui.SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
		ui._word("%d 种"%titles.size(),Rect2(1140,196,136,45),17,ui.SOFT,false,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.draw_line(Vector2(150,241),Vector2(1290,241),Color(ui.GOLD,.6))
	var dy:=mini(92,floori(530./titles.size()))
	var top:=509-floori(titles.size()*dy*0.5) if page!=3 else 247
	for j in titles.size():
		var y:=top+dy*j
		var title:String=titles[j]
		var item:Array=Cards.DATA[title]
		if j%2==0:ui.draw_rect(Rect2(150,y,1140,dy),Color("162f34"))
		if gear:GearIcons.paint(ui,{"name":title},Rect2(151,y+2,48,dy-4))
		var px:=26 if dy>=60 else 24
		ui._word(title,Rect2(name_x,y,name_w,dy),mini(px,floori(float(name_w)/title.length())),ui.GOLD,true)
		ui._word(str(item[0]),Rect2(count_x,y,66,dy),20,ui.SILK)
		if face_view:continue
		if page==4:
			ui._word(str(item[3]),Rect2(352,y,100,dy),20,COOL)
		elif page==6:
			var attack:bool=item[1]=="进攻坐骑"
			ui._word("进攻" if attack else "防御",Rect2(352,y,100,dy),19,WARM if attack else COOL)
		_description(ui,item[2],Rect2(effect_x,y,1276-effect_x,dy),20 if dy>=60 else 19)
	if face_view:_faces(ui,titles,top,dy)
	if page==3:_judgment_table(ui)


func _faces(ui,titles:Array,top:int,dy:int) -> void:
	for k in 4:
		var suit:String=Cards.SUITS.keys()[k]
		var tint:Color=WARM if Cards.red({"suit":suit}) else ui.SILK
		var x:=358+233*k
		var label:="%s  %s   ·   %d 张"%[Cards.SUITS[suit],suit,suit_counts[page][k]]
		ui._word(label,Rect2(x,196,233,45),19,tint)
		ui.draw_line(Vector2(x,202),Vector2(x,top+dy*titles.size()),Color(MUTED,.48))
		for j in titles.size():
			var y:=top+dy*j
			var ranks:PackedStringArray=face_rows[titles[j]][k]
			if ranks.is_empty():
				ui._word("—",Rect2(x,y,233,dy),16,MUTED)
				continue
			var lines:=["  ".join(ranks)]
			if ranks.size()>6:
				var cut:=ceili(ranks.size()/2.)
				lines=["  ".join(ranks.slice(0,cut)),"  ".join(ranks.slice(cut))]
			var start:=y+dy*.5-lines.size()*15
			for line in lines:
				var px:=20
				while px>15 and ui.regular.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>220:px-=1
				ui._word(line,Rect2(x,start,233,30),px,tint)
				start+=30


func _judgment_table(ui) -> void:
	ui._word("判定速查",Rect2(177,463,300,49),25,ui.GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
	ui.draw_line(Vector2(150,525),Vector2(1290,525),MUTED)
	for j in 3:
		var y:=538+j*68
		if j==1:ui.draw_rect(Rect2(150,y,1140,68),Color("162f34"))
		ui._word(["判定牌","乐不思蜀","兵粮寸断"][j],Rect2(157,y,150,68),20,ui.SILK)
		for k in 4:
			var suit:String=Cards.SUITS.keys()[k]
			var label:=suit
			var tint:Color=WARM if Cards.red({"suit":suit}) else ui.SILK
			if j>0:
				var safe:=suit==("红桃" if j==1 else "梅花")
				label="照常进行" if safe else ("跳过出牌" if j==1 else "跳过摸牌")
				tint=COOL if safe else ui.SOFT
			ui._word(label,Rect2(318+242*k,y,242,68),20,tint)
