extends Control

const Battle = preload("res://battle.gd")
const Board = preload("res://duel_ui.gd")
var manual=preload("res://manual.gd").new()
var table_view=preload("res://table_view.gd").new()
const REPLY_SECONDS := 15.0
var reply_seconds := 0.0
var reply_prompt:Dictionary={}
var notices:Array=[]
var notice_seconds:=0.0
const DRAFT = ["爆","风","风","爆","爆","风","风","爆","爆","风","风","爆","爆","风","风","爆"]
const TEAM_SIZE = 8
const FORM_SECONDS := 60.0
var countdown := FORM_SECONDS
var local_duel := false
var arranging := 0
var lineups := [[], []]
var passing_to := -1
const SEATS = ["先锋 A", "主将", "先锋 B", "候补"]
var wind_team := 0
var log_page := 0
var skill_log:=false
const PAGE_SIZE := 10
var mode := "draft"
var dialog := ""
var roster := [[],[]]
var formation := []
var swap_index := -1
var formation_input=preload("res://formation_input.gd").new()
var b
var board
var time_to_move := 0.0
var ai_speed:=1
var cpu=preload("res://computer_turn.gd").new()
var glance=preload("res://hand_glance.gd").new()
var rand := RandomNumberGenerator.new()
var motion=preload("res://table_motion.gd").new()
var outcomes=preload("res://outcome_feedback.gd").new()
var zones=preload("res://zone_feedback.gd").new()
var seats=preload("res://seat_feedback.gd").new()
var fx=preload("res://combat_fx.gd").new()
var perspective=preload("res://hero_focus.gd").new()
var skill_flash=preload("res://skill_flash.gd").new()
var pace:=0
var auto_start:=true
var direct_self:=true
var confirm_plays:=false
var table_order:Dictionary={}
var plays=preload("res://public_plays.gd").new()
var hover_tip=preload("res://hover_tip.gd").new()
var tip_areas:Dictionary={}
var tip_key:=""
var tip_ready:=false
var allow_tip:=false
var tip_timer:Timer
var sfx=preload("res://table_audio.gd").new()
var prefs=preload("res://preferences.gd").new()
var sound_on:=true
var sound_volume:=65
var settings_persistent:=true
var saved_ok:=true
var dragging:=false
var closing:=false
const VOLUME_BAR:=Rect2(470,500,400,20)
var advance_in:=0.
var advance_action:=""
var advance_seat:=-1
var last_use:Dictionary={}
var view_end := false
var finale=preload("res://finale.gd").new()
var just_picked := -1
const Scenery = preload("res://art/landscape.gd")
const NAMES = Battle.NAMES
const GROUPS = ["蜀","魏","吴","群","男","女"]
const TINTS = [Color("236355"), Color("34547c"), Color("a33c2c"), Color("73466b"),Color("285568"),Color("973e54")]
const GOLD = Color("e1c184")
const SILK = Color("f8ebcf")
const SOFT = Color("b3c6c2")
const NIGHT = Color("09181e")
const LINE = Color("997d50")
const IMG = Rect2(933, 112, 344, 516)
const STAGE = Vector2(1440,900)

var ink := SystemFont.new()
var regular := SystemFont.new()
var atlases: Array[Texture2D] = []
var back_art: Texture2D
var seal: Texture2D
var focus_id := Battle.Warriors.MERGED_WARRIOR
var pool_mode:=0
var pool:Array=[]
var inspecting:=Battle.Warriors.FIRST_NEW
var training:=false
var previous_local:=false
var over := ""
var pointer := Vector2.INF
var reverse := false

var areas := {}
var origin := Vector2.ZERO
var land: Control
var test_mode := false
var message := ""
var hint_timer: Timer

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    test_mode = ("--test-catalog" in args or "--render-catalog" in args) and FileAccess.file_exists("res://tests/interface.gd")
    settings_persistent=settings_persistent and not test_mode
    if settings_persistent:saved_ok=prefs.load_into(self)
    motion.enabled=pace!=2
    plays.animated=motion.enabled
    sfx.fx=fx
    sfx.pace=pace
    sfx.configure(sound_on,sound_volume)
    add_child(sfx)
    if self==get_tree().current_scene:get_tree().auto_accept_quit=false
    ink.font_names = PackedStringArray(["KaiTi", "STKaiti", "SimSun", "Microsoft YaHei"])
    regular.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
    for n in ["shu","wei","wu","qun","hero1","hero2","hero3","hero4","hero5","hero6","hero7"]:
        var file :String= "res://art/portraits/" + n + ".png"
        atlases.append(load(file) if ResourceLoader.exists(file) else null)
    back_art = load("res://art/ornaments/card_back.svg")
    seal = load("res://art/ornaments/seal.svg")
    land = Scenery.new()
    land.z_index = -2
    add_child(land)
    hint_timer = Timer.new()
    hint_timer.one_shot = true
    hint_timer.timeout.connect(func(): message = ""; queue_redraw())
    add_child(hint_timer)
    tip_timer=Timer.new()
    tip_timer.one_shot=true
    tip_timer.ignore_time_scale=true
    tip_timer.timeout.connect(func(): tip_ready=true; queue_redraw())
    add_child(tip_timer)
    mouse_exited.connect(_hide_tip)
    resized.connect(_layout)
    _layout()
    if test_mode: rand.seed=331
    else: rand.randomize()
    get_window().min_size = Vector2i(880,550)
    get_window().title="三国将录   |   风方与爆方   三国名版   v0.26"
    _reset()
    if "--warriors" in OS.get_cmdline_user_args():dialog="warriors"
    elif "--quick-duel" in OS.get_cmdline_user_args():
        local_duel=false
        _dispatch("fast")
    if test_mode: _verify.call_deferred()

func _layout() -> void:
    origin = ((size - STAGE) / 2.0).round()
    perspective.camera(self)
    queue_redraw()

func _say(s:String) -> void:
    message=s
    hint_timer.start(2.0)
    queue_redraw()

func _word(s:String,r:Rect2,px:int,col:Color,brush:=false,align:=HORIZONTAL_ALIGNMENT_CENTER) -> void:
    var f:Font = ink if brush else regular
    # Adapt long card and warrior names to the space available, including fallback fonts.
    if s.length()*px>=r.size.x-2:
        while px>12 and f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>r.size.x-2:px-=1
    var baseline := r.position + Vector2(0, (r.size.y - f.get_height(px))*0.5 + f.get_ascent(px))
    draw_string(f,baseline.round(),s,align,r.size.x,px,col)

func _fade(r:Rect2,top:Color,bottom:Color) -> void:
    draw_polygon(PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]),PackedColorArray([top,top,bottom,bottom]))

func _jewel(pos:Vector2,r:float,tint:Color) -> void:
    # A fading spark can collapse to a point before its last frame.
    if r < 0.5 or tint.a <= 0.0:return
    draw_colored_polygon(PackedVector2Array([pos+Vector2.UP*r,pos+Vector2.RIGHT*r,pos+Vector2.DOWN*r,pos+Vector2.LEFT*r]),tint)

func _corners(r:Rect2,ln:float) -> void:
    for x in [-1,1]:
        for y in [-1,1]:
            var at := r.get_center()+r.size*0.5*Vector2(x,y)
            draw_polyline(PackedVector2Array([at-Vector2(x*ln,0),at,at-Vector2(0,y*ln)]),GOLD,2.0,true)
            _jewel(at-Vector2(5*x,5*y),2.3,GOLD)

func _face(id:int,r:Rect2,level:=0.24,tint:=Color.WHITE) -> void:
    id=Battle.Warriors.portrait_slot(id)
    var modern:=id>=16
    var index:=4+floori((id-16)/10.) if modern else floori(id/4.)
    if id>=56:index=8 if id<65 else (9 if id<71 else 10)
    var texture:Texture2D = atlases[index]
    if not texture:
        draw_rect(r,NIGHT)
        return
    var cols:=5 if modern else 2
    var slot:=posmod(id-16,10) if modern else id%4
    if id>=56:
        cols=3
        slot=id-(56 if id<65 else (65 if id<71 else 71))
    var cell:=texture.get_size()/Vector2(cols,3 if index==8 else 2)
    var start:=Vector2(slot%cols,floori(slot/float(cols)))*cell
    var pad:=Vector2(9,11) if modern else Vector2(4,4)
    var clean:=cell-pad*2
    var crop:=r.size*minf(clean.x/r.size.x,clean.y/r.size.y)
    var rect:=Rect2(start+pad+(clean-crop)*Vector2(.5,level),crop)
    draw_texture_rect_region(texture,r,rect,tint)

func _press(key:String,label:String,r:Rect2,chosen:=false,px:=17) -> void:
    areas[key]=r
    var hit := key==over
    var bg := Color("d8b678") if chosen else (Color("293b40") if hit else Color("0c1c22df"))
    draw_rect(r,bg)
    draw_rect(r,GOLD if hit or chosen else Color("756c52"),false,1)
    _word(label,r,px,NIGHT if chosen else (SILK if hit else Color("d5ccae")))

func _badge(id:int) -> int:
    if id==5:return 1
    if id==10:return 2
    if id<Battle.Warriors.FIRST_NEW:return floori(Battle.Warriors.portrait_slot(id)/4.)
    return 5 if id in Battle.Warriors.FEMALE else 4

func _tile(id:int, r:Rect2) -> void:
    var fac:=_badge(id)
    var key := "hero%d"%id
    var active := id==focus_id
    areas[key]=r
    draw_rect(r.grow(3), Color("020811bd"))
    _face(id,r,0.23)
    _fade(Rect2(r.position.x,r.end.y-57,r.size.x,57),Color("04131a00"),Color("030b12ff"))
    if over==key: draw_rect(r,Color("ffeab310"))
    draw_rect(r, GOLD if active or over==key else Color("736954"),false,1)
    if active:
        draw_rect(r.grow(3),GOLD,false,1.4)
        _corners(r.grow(4),15)
    var tag := Rect2(r.position+Vector2(8,0),Vector2(28,32))
    draw_rect(tag,TINTS[fac])
    draw_colored_polygon(PackedVector2Array([tag.end,tag.end-Vector2(28,0),tag.end+Vector2(-14,7)]),TINTS[fac])
    _word(GROUPS[fac],tag,21,SILK,true)
    _word(NAMES[id],Rect2(r.position.x,r.end.y-34,r.size.x,31),25,SILK,true)
    var which:int = 0 if id in roster[0] else (1 if id in roster[1] else -1)
    if which<0:
        var hp_label:=Rect2(r.end.x-59,r.position.y+8,52,26)
        draw_rect(hp_label,Color("0d1a1fc9"))
        _word("%d 血"%Battle.BASE_HP[id],hp_label,15,SILK)
    else:
        draw_rect(r, Color("00070e8c"))
        var used := Rect2(r.end.x-56,r.position.y+8,48,27)
        draw_rect(used,Color("285856") if which==wind_team else Color("942d22"))
        draw_rect(used,GOLD,false,1)
        _word(_faction(which),used,16,SILK)

func _big(r:Rect2) -> void:
    var fac:=_badge(focus_id)
    var back:=reverse
    if motion.flip>0.:
        var t:float=motion.flip/.26
        if t>.5:back=not reverse
        var squeeze:=maxf(.025,absf(cos(PI*t)))
        draw_set_transform(origin+Vector2(r.get_center().x*(1.-squeeze),0),0.,Vector2(squeeze,1.))
    draw_rect(r.grow(8),Color("030e14cc"))
    draw_rect(r.grow(6),LINE,false,1)
    if back:
        draw_texture_rect(back_art,r,false)
    else:
        _face(focus_id,r)
        _fade(Rect2(r.position.x,r.end.y-154,r.size.x,154),Color("07171a00"),Color("070e13e8"))
        var tag:=Rect2(r.position+Vector2(18,0),Vector2(48,64))
        draw_rect(tag,TINTS[fac])
        draw_colored_polygon(PackedVector2Array([tag.end,tag.end-Vector2(48,0),tag.end+Vector2(-24,11)]),TINTS[fac])
        _word(GROUPS[fac],tag,33,SILK,true)
        var bot := r.end.y-70
        _word(NAMES[focus_id],Rect2(r.position.x+25,bot-12,225,72),58,SILK,true,HORIZONTAL_ALIGNMENT_LEFT)
        _word("体力 %d"%Battle.BASE_HP[focus_id],Rect2(r.end.x-115,bot+18,90,26),19,GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
    draw_rect(r,GOLD,false,1.1)
    _corners(r.grow(6),30)
    if motion.flip>0.:draw_set_transform(origin)


func _head() -> void:
    draw_texture_rect(seal,Rect2(56,20,52,52),false)
    _word("三国将录",Rect2(118,14,154,60),36,SILK,true,HORIZONTAL_ALIGNMENT_LEFT)
    _word("三国名版",Rect2(265,17,57,55),14,GOLD)
    draw_line(Vector2(326,29),Vector2(326,65),LINE,1)
    for n in 3:
        var r:=Rect2(361+130*n,23,102,48)
        var active:bool=mode==["draft","formation","duel"][n]
        _word(["一  选将","二  布阵","三  交锋"][n],r,20,GOLD if active else SOFT)
        if n<2: _jewel(r.get_center()+Vector2(65,0),3,LINE)
        if active: draw_line(Vector2(r.position.x,83),Vector2(r.end.x,83),GOLD,3)
    if mode=="draft":
        _press("two","同机双人",Rect2(753,26,104,41),local_duel)
        _press("solo","人机对战",Rect2(859,26,104,41),not local_duel)
    else:
        _word(_person(arranging)+"  ·  "+_faction(arranging)+"布阵",Rect2(753,26,210,41),20,GOLD)
    _press("fast" if mode=="draft" else "reset","快速开战" if mode=="draft" else "重选武将",Rect2(977,26,106,41),false,17)
    _press("settings","设置",Rect2(1093,26,78,41))
    _press("rules","规则图鉴",Rect2(1180,26,94,41))
    _press("fullscreen","窗口" if _full() else "全屏",Rect2(1284,26,91,41))
    draw_line(Vector2(55,85),Vector2(1382,85),LINE,1.25)

func _hide_tip() -> void:
    allow_tip=false
    tip_key=""
    tip_ready=false
    if tip_timer:tip_timer.stop()
    queue_redraw()

func _hover_detail() -> void:
    if not allow_tip or pointer==Vector2.INF:return
    if mode!="duel" or dialog!="" or passing_to>=0 or b.winner!=-1 or board.layout.source_id>=0 or board._opening_choice(b):
        _hide_tip()
        return
    var key:=_hit(pointer)
    if key=="":
        for k in tip_areas:
            if tip_areas[k].has_point(pointer-origin):key=k
    if key!=tip_key:
        tip_key=key
        tip_ready=false
        tip_timer.stop()
        if key!="":tip_timer.start(.42)
    elif tip_ready and key!="":
        hover_tip.paint(self,b,board,key,pointer-origin)

func _draw() -> void:
    areas.clear()
    tip_areas.clear()
    draw_set_transform(origin)
    if passing_to>=0:
        _curtain()
        return
    if mode!="duel": _head()
    if mode=="draft":
        _draft_page()
        motion.draw_pick(self)
    elif mode=="formation": _form_page()
    elif b.winner!=-1 and not view_end:
        finale.paint(self,b)
    else:
        if not glance.opened:motion.start_hand()
        board.paint(self,b)
        if not glance.opened:motion.finish_hand()
        if b.winner==-1 and not glance.opened:
            motion.draw_play(self)
            fx.paint(self,board,b)
            zones.accents(self,b,board)
            outcomes.accents(self,b,board)
            board.layout.paint(self,b)
            if not test_mode and motion.busy():set_process(true)
        if b.winner!=-1:_press("result","返回结算",Rect2(1016,312,152,46),true)
    if dialog!="": _modal()
    elif mode=="duel" and pointer!=Vector2.INF and not test_mode:
        # A stationary cursor may now be over another card as the hand moves.
        var hover:=_hit(pointer)
        if over!=hover and (over.begins_with("card_") or hover.begins_with("card_") or over.begins_with("choice_") or hover.begins_with("choice_")):
            _set_hover(hover)
            queue_redraw.call_deferred()
    _hover_detail()
    if message!="":
        var text_size := regular.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,19)
        var pan:=Rect2(720-text_size.x*0.5-24,688,text_size.x+48,48)
        draw_rect(pan,Color("08171cf7"))
        draw_rect(pan,GOLD,false,1.0)
        _word(message,pan,19,SILK)

# The computer may have opened the draft before the player even saw it.
func _can_configure_draft() -> bool:
    return mode=="draft" and (_picks()==0 or (not local_duel and roster[0].is_empty()))

func _draft_page() -> void:
    var n:=_picks()
    var team_id:=_picker()
    var modes:=["混合将池","扩展%d将"%Battle.Warriors.EXPANDED.size(),"经典16将","新锐21将"]
    if _can_configure_draft():
        for j in modes.size():
            _press("filter%d"%j,modes[j],Rect2(63+j*86,104,80,39),j==pool_mode,16)
    else:
        _word(modes[pool_mode]+"   ·   第 %d 手"%(n+1),Rect2(64,104,325,39),18,GOLD,false,HORIZONTAL_ALIGNMENT_LEFT)
    _press("inspect","武将册",Rect2(411,104,104,39),false,18)
    var hint:="爆方先选将    ·    风方定先手"
    if n>0:hint="上次选定    "+NAMES[just_picked]
    _word(hint,Rect2(523,104,273,39),16,SOFT,false,HORIZONTAL_ALIGNMENT_RIGHT)
    for col in pool.size():
        var r:=Rect2(65+187*(col%4),161+142*floori(col/4.),169,127)
        _tile(pool[col],r)
    _big(IMG)
    areas["flip"]=IMG
    for direction in [-1,1]:
        var center:=Vector2(1105+direction*219,368)
        var key:="prev" if direction<0 else "next"
        areas[key]=Rect2(center-Vector2(26,34),Vector2(52,68))
        draw_circle(center,22,Color("0e1a20c4"))
        draw_arc(center,22,0,TAU,56,GOLD if over==key else LINE,1.4,true)
        draw_polyline(PackedVector2Array([center+Vector2(-4*direction,-9),center+Vector2(5*direction,0),center+Vector2(-4*direction,9)]),SILK,2.0,true)
    _word(Battle.SKILLS[focus_id],Rect2(820,642,560,40),19,SILK)
    _word("主将体力上限 +1    ·    点击大图翻面",Rect2(894,678,276,39),15,SOFT)
    _press("read_%d"%focus_id,"技能详情",Rect2(1190,678,108,38),false,17)
    draw_rect(Rect2(0,733,1440,167),Color("051318df"))
    draw_line(Vector2(50,733),Vector2(1390,733),LINE,1.2)
    for team in 2:
        var sx:=43+team*476
        var marker:="  ·  定先手" if team==wind_team else "  ·  先选将"
        var color:=Color("97dbc9") if team==wind_team else Color("f4ab8d")
        _word(_person(team)+"  ·  "+_faction(team)+marker+"     %d / 8"%roster[team].size(),Rect2(sx,744,397,32),17,color,false,HORIZONTAL_ALIGNMENT_LEFT)
        for k in TEAM_SIZE:
            var slot:=Rect2(sx+k*57,785,51,86)
            var taken:bool=k<roster[team].size()
            if taken:
                var id:int=roster[team][k]
                _face(id,slot,.21)
                areas["used%d"%id]=slot
                _fade(Rect2(slot.position.x,slot.end.y-39,51,39),Color("03121a00"),NIGHT)
                _word(NAMES[id],Rect2(slot.position.x,slot.end.y-27,51,25),16,SILK,true)
            else:
                draw_rect(slot,Color("142429e0"))
                _word(str(k+1),slot,23,LINE,true)
            var next:bool=team==team_id and k==roster[team].size()
            draw_rect(slot,color if next else (LINE if taken else Color("465453")),false,2 if next else 1)
    var can_pick:bool=focus_id not in roster[0] and focus_id not in roster[1]
    var count:=2 if n+1<DRAFT.size() and DRAFT[n+1]==DRAFT[n] else 1
    _word("%s  ·  %s选 %d 名"%[_person(team_id),_faction(team_id),count],Rect2(1014,746,320,46),20,SILK)
    if can_pick and not _auto():
        _press("pick","选定  "+NAMES[focus_id],Rect2(1014,801,320,62),true,23)
    else:
        _press("waiting","电脑选将中" if _auto() else "已被选走",Rect2(1014,801,320,62),false,20)


func _timer_label(rect:Rect2) -> void:
    var tone:=GOLD if countdown>10.0 else Color("ff9173")
    _word("%d 秒"%ceili(countdown),rect,19,tone)
    var length:=countdown/FORM_SECONDS
    draw_rect(Rect2(rect.position.x,rect.end.y-4,rect.size.x,2),LINE)
    draw_rect(Rect2(rect.position.x,rect.end.y-4,rect.size.x*clampf(length,0.0,1.0),2),tone)

func _faction(team:int) -> String:
    return "风方" if team==wind_team else "爆方"

func _person(team:int) -> String:
    if local_duel: return "玩家一" if team==0 else "玩家二"
    return "我方" if team==0 else "电脑"

func _picker() -> int:
    if _picks()>=DRAFT.size(): return -1
    return wind_team if DRAFT[_picks()]=="风" else 1-wind_team

# Covers both the private lineup and the next player's hand at a change of seats.
func _curtain() -> void:
    var tint:=Color("97dbc9") if passing_to==wind_team else Color("f4ab8d")
    draw_rect(Rect2(-origin,size),Color("03121870"))
    draw_texture_rect(back_art,Rect2(636,106,168,252),false)
    _corners(Rect2(631,101,178,262),20)
    _word("请交给  "+_person(passing_to),Rect2(220,410,1000,70),53,SILK,true)
    var action:="从八人中秘密布阵" if mode=="formation" else "准备行动"
    var deciding:bool=mode=="duel" and b.pending.get("kind","")=="opener"
    if mode=="duel" and b._opening: action="主将先行"
    if mode=="duel" and not b.pending.is_empty(): action="决定先手" if deciding else "请响应"
    _word(_faction(passing_to)+"   ·   "+action,Rect2(230,505,980,40),24,tint)
    _press("reveal","开始布阵" if mode=="formation" else ("决定先手" if deciding else "查看手牌"),Rect2(578,613,284,62),true,23)
    _word("确认另一位玩家已移开视线，再继续。",Rect2(300,705,840,35),17,SOFT)

func _form_page() -> void:
    formation_input.paint(self)

func _panel(r:Rect2) -> void:
    areas.clear()
    draw_rect(Rect2(-origin,size),Color("01070cd9"))
    draw_rect(r,Color("102329"))
    draw_rect(r.grow(-6),LINE,false,1.25)
    _corners(r.grow(-6),24)
    draw_texture_rect(seal,Rect2(r.position+Vector2(30,29),Vector2(45,45)),false)

# A read-only character sheet is available even while a response is pending.
func _warrior_book() -> void:
    _panel(Rect2(73,42,1294,816))
    var id:=inspecting
    var art:=Rect2(129,115,316,474)
    _face(id,art)
    draw_rect(art.grow(5),LINE,false,1.0)
    _corners(art.grow(9),22)
    _word(NAMES[id],Rect2(496,82,168,65),48,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    var hp:int=Battle.BASE_HP[id]
    var gender:="女" if id in Battle.Warriors.FEMALE else "男"
    _word("%s   ·   体力 %d   ·   主将 %d"%[gender,hp,hp+1],Rect2(670,90,381,49),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    _press("close","返回",Rect2(1186,86,123,46),false,19)
    draw_line(Vector2(496,155),Vector2(1309,155),LINE)
    var detail:String=Battle.Warriors.DETAILS[id]
    var y:=175
    for block in detail.split("\n",false):
        var line:=""
        for symbol in block:
            if regular.get_string_size(line+symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x>795 and symbol not in ["，","。","】","、"]:
                _word(line,Rect2(496,y,821,28),20,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
                y+=29
                line=""
            line+=symbol
        _word(line,Rect2(496,y,821,28),20,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
        y+=40
    _word("武将册  ·  %d 人"%NAMES.size(),Rect2(492,466,394,38),22,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    draw_line(Vector2(750,486),Vector2(1309,486),Color(LINE,.6))
    for code in Battle.Warriors.BOOK_ORDER:
        var original:bool=code in Battle.Warriors.ORIGINAL
        var n:int=Battle.Warriors.ORIGINAL.find(code) if original else Battle.Warriors.EXPANDED.find(code)
        var yy:=(756 if original else 510)+floori(n/10.)*40
        _press("read_%d"%code,NAMES[code],Rect2(496+(n%10)*82,yy,75,35),code==id,17)
    var expanded:bool=id in Battle.Warriors.EXPANDED
    var group:Array=Battle.Warriors.EXPANDED if expanded else Battle.Warriors.ORIGINAL
    _word("%s  %02d / %d"%["扩展" if expanded else "原将",group.find(id)+1,group.size()],Rect2(123,614,326,45),23,GOLD,true)
    if _can_configure_draft():
        _press("practice","试玩"+NAMES[id],Rect2(151,685,270,57),true,23)
        _word("人机对战   ·   所选武将担任主将",Rect2(93,759,389,42),17,SOFT)
    elif mode=="duel" and id in b.heroes:
        var seat:int=b.heroes.find(id)
        var status:String=SEATS[seat%3]+"   ·   当前体力 %d / %d"%[b.hp[seat],b.max_hp[seat]]
        _word(status,Rect2(98,666,377,40),19,SILK)
        var states:=PackedStringArray()
        if b.state[seat].get("severed",false):states.append("断肠 · 已失去技能")
        if b.state[seat].get("resent",false):states.append("缠怨 · 体力≤1时其他技能失效")
        if b.state[seat].get("burn",0)>0:states.append("燃 %d"%b.state[seat].burn)
        if b.state[seat].awake:states.append("已觉醒")
        if b.state[seat].spent or b.state[seat].get("saved",false):states.append("限定技已用")
        if b.turn[seat].silent:states.append("非锁定技失效")
        if id==15:states.append("拒战 · 阴" if b.state[seat].yin else "拒战 · 阳")
        if b.state[seat].fury:states.append("裸衣增伤")
        if not b.piles[seat].is_empty():states.append({"刘封":"逆 ","程昱":"伏兵 "}.get(NAMES[id],"引兵 ")+str(b.piles[seat].size()))
        if not b.turn[seat].stored.is_empty():states.append("暂存 %d 张"%b.turn[seat].stored.size())
        _word("   ".join(states),Rect2(90,723,396,40),17,GOLD)

func _practice() -> void:
    var rest:=Battle.Warriors.EXPANDED.duplicate()
    rest.erase(inspecting)
    var picks:=[]
    for j in 5:picks.append(rest.pop_at(rand.randi_range(0,rest.size()-1)))
    previous_local=local_duel
    local_duel=false
    training=true
    wind_team=0
    lineups=[[picks[0],inspecting,picks[1]],picks.slice(2)]
    dialog=""
    _start()

func _settings_panel() -> void:
    _panel(Rect2(260,56,920,788))
    _word("操作与音效",Rect2(353,80,360,56),32,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    _press("close","返回牌桌" if mode=="duel" else "返回",Rect2(994,86,138,43),false,18)
    var rows:=[
        ["auto_start","自动开始回合","我方仅剩一名可行动角色时，直接开始其回合。",auto_start],
        ["direct_self","自用牌单击生效","快捷模式下，无中生有、酒和仅能自用的桃单击生效。",direct_self]
    ]
    for j in rows.size():
        var y:=155+j*82
        var row:Array=rows[j]
        draw_line(Vector2(307,y-5),Vector2(1132,y-5),Color(LINE,.42))
        _word(row[1],Rect2(311,y+1,570,34),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
        _word(row[2],Rect2(311,y+36,640,30),17,SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
        _press(row[0],"已开启" if row[3] else "已关闭",Rect2(994,y+12,138,45),row[3],18)
    draw_line(Vector2(307,314),Vector2(1132,314),Color(LINE,.42))
    _word("结束与弃牌",Rect2(311,320,253,34),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    _word("无牌可出时，点「结束出牌」或按空格。弃牌时先选好，再点「确认弃牌」或按 Enter。",Rect2(311,354,837,30),17,SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
    for y in [396,472,620,774]:
        draw_line(Vector2(307,y),Vector2(1132,y),Color(LINE,.42))
    _word("动画速度",Rect2(311,412,280,44),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    for j in 3:
        _press("pace_%d"%j,["标准","轻快","关闭"][j],Rect2(678+158*j,412,138,44),pace==j,18)
    _word("游戏音效",Rect2(311,488,143,44),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    _press("sound_on","已开启" if sound_on else "已关闭",Rect2(994,488,138,44),sound_on,18)
    areas["volume"]=VOLUME_BAR.grow(12)
    var tint:=GOLD if sound_on else SOFT
    var x:=VOLUME_BAR.position.x+VOLUME_BAR.size.x*sound_volume/100.
    draw_rect(Rect2(VOLUME_BAR.position.x,507,VOLUME_BAR.size.x,6),Color("35484a"))
    draw_rect(Rect2(VOLUME_BAR.position.x,507,x-VOLUME_BAR.position.x,6),tint)
    draw_circle(Vector2(x,510),13 if dragging or over=="volume" else 10,tint,true,-1,true)
    draw_circle(Vector2(x,510),4,NIGHT,true,-1,true)
    _word("%d%%"%sound_volume,Rect2(884,488,80,44),20,tint)
    _word("试听",Rect2(311,553,80,42),18,SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
    for j in sfx.NAMES.size():
        var key:String=sfx.NAMES[j]
        var r:=Rect2(386+j*84,553,74,42)
        if sfx.audible():
            _press("listen_"+key,sfx.LABELS[j],r,false,17)
        else:
            draw_rect(r,Color("324649"),false)
            _word(sfx.LABELS[j],r,17,Color("708285"))
    _word("出牌方式",Rect2(311,633,126,36),21,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    _word("出牌和一般响应需确认，公共资源点牌即出。" if confirm_plays else "点牌或选好目标即出牌。点右侧按钮切换。",Rect2(461,633,521,36),17,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    _press("input_mode","确认出牌" if confirm_plays else "快捷出牌",Rect2(994,630,138,42),confirm_plays,18)
    _word("电脑出牌",Rect2(311,682,180,44),21,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    _word("单独调整每步的停顿",Rect2(446,682,218,44),16,SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
    for j in 3:
        _press("speed_%d"%j,cpu.LABELS[j],Rect2(678+158*j,682,138,44),ai_speed==j,18)
    _word("按住 Q 看手牌，松开收起    ·    右键撤回    ·    空格结束出牌、放弃响应或暂停电脑",Rect2(311,736,820,31),17,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    var status:="更改立即生效，自动保存在本机。下次启动沿用当前设置。" if saved_ok else "无法读写设置，本次修改可能无法保留。"
    _word(status,Rect2(311,786,810,32),16,SOFT if saved_ok else Color("ffac8f"),false,HORIZONTAL_ALIGNMENT_LEFT)

func _save_settings() -> void:
    if settings_persistent:saved_ok=prefs.save_from(self)
    queue_redraw()

func _volume_at(pos:Vector2) -> void:
    var amount:=roundi(clampf((pos.x-origin.x-VOLUME_BAR.position.x)/VOLUME_BAR.size.x,0.,1.)*100.)
    if amount==sound_volume:return
    sound_volume=amount
    sfx.configure(sound_on,sound_volume)
    queue_redraw()

func _finish_drag(play_sample:=true) -> void:
    if not dragging:return
    dragging=false
    _save_settings()
    if play_sample:sfx.preview("play")

func _change_settings(key:String) -> void:
    if key.begins_with("listen_"):
        sfx.preview(key.trim_prefix("listen_"))
        return
    match key:
        "input_mode":
            confirm_plays=not confirm_plays
            if board!=null:
                if b.pending.get("kind","")!="discard":board._clear_pick()
                board.confirm_mode=confirm_plays
        "auto_start":auto_start=not auto_start
        "direct_self":
            direct_self=not direct_self
            if board!=null:board.direct_self=direct_self
        "sound_on":
            sound_on=not sound_on
            sfx.configure(sound_on,sound_volume)
            if sound_on:sfx.preview("play")
        "speed_0","speed_1","speed_2":
            var interval:float=cpu.delay(ai_speed)
            ai_speed=key.get_slice("_",1).to_int()
            if mode=="duel" and _auto():time_to_move*=cpu.delay(ai_speed)/interval
        "pace_0","pace_1","pace_2":
            pace=key.get_slice("_",1).to_int()
            motion.enabled=pace!=2
            plays.animated=motion.enabled
            sfx.pace=pace
            perspective.camera(self)
            if pace==2:
                finale.tick(finale.LENGTH)
                skill_flash.clear()
                perspective.tick(self,1.)
                plays.tick(0.)
                fx.clear()
                seats.clear()
                motion.clear()
        _:return
    _save_settings()
    _plan_advance()
    _update_processing()

func _modal() -> void:
    if dialog=="settings":_settings_panel()
    elif dialog=="table_view":table_view.paint(self)
    elif dialog=="warriors":_warrior_book()
    elif dialog=="journal":
        _panel(Rect2(284,76,872,748))
        _word("对局战报",Rect2(377,100,220,52),35,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
        _press("all_events","全部战况",Rect2(611,107,135,43),not skill_log)
        _press("skill_events","技能记录",Rect2(749,107,135,43),skill_log)
        _press("close","返回",Rect2(995,107,110,43))
        var count:int=skill_flash.history.size() if skill_log else b.log_lines.size()
        if count==0:_word("本局还没有技能发动",Rect2(349,301,742,90),24,SOFT)
        var pages:int=maxi(1,ceili(count/float(PAGE_SIZE)))
        for j in PAGE_SIZE:
            var i:int=count-1-PAGE_SIZE*log_page-j
            if i<0:break
            var y:int=177+j*52
            draw_line(Vector2(333,y),Vector2(1107,y),Color(LINE,0.38))
            _word("%02d"%(i+1),Rect2(334,y,54,52),16,GOLD)
            if skill_log:
                var e:Dictionary=skill_flash.history[i]
                var tone:Color=skill_flash.Art.tone(e.mode)
                _word("第%d轮"%e.round,Rect2(401,y,70,52),15,SOFT)
                _word(e.hero+"【"+e.title+"】",Rect2(480,y,186,52),19,tone,true,HORIZONTAL_ALIGNMENT_LEFT)
                _word("→  "+e.names,Rect2(670,y,421,24),16,tone,false,HORIZONTAL_ALIGNMENT_LEFT)
                _word(e.effect,Rect2(670,y+22,426,29),18,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
            else:
                _word(b.log_lines[i],Rect2(408,y,688,52),19,SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
        if log_page>0: _press("newer","较新记录",Rect2(374,728,150,46))
        if log_page+1<pages: _press("older","较早记录",Rect2(910,728,150,46))
        _word("第 %d / %d 页"%[log_page+1,pages],Rect2(570,724,300,54),18,SOFT)
    elif dialog=="rules":
        manual.paint(self)
    else:
        _panel(Rect2(414,300,612,300))
        var quit_match:=dialog=="surrender"
        var title:="切换对战模式？"
        if quit_match:title=_faction(board.viewer)+"确认认输？"
        _word(title,Rect2(450,344,540,51),34,GOLD,true)
        _word("本方主将认输，对方立即获胜。" if quit_match else "本次选将会重置，并重新抽取风爆阵营。",Rect2(440,418,560,44),20,SILK)
        _press("close","取消",Rect2(508,495,195,53),true,19)
        _press("concede" if quit_match else "confirm_mode","确认认输" if quit_match else "重新开始",Rect2(736,495,195,53),false,19)

func _picks() -> int:
    return roster[0].size()+roster[1].size()

func _choose(team:int) -> int:
    var best:=-1
    var score:=-INF
    var picks:Array=roster[team]
    for i in pool:
        if i in picks or i in roster[1-team]: continue
        var w:float=rand.randf_range(0,3.0)
        if i in [12,13]:w+=0.4
        if i in Battle.Warriors.EXPANDED:w+=0.7
        if i in [0,3,27] and (18 in picks or 2 in picks):w+=1
        if (i==0 or i==8 or i==7) and 0 not in picks and 8 not in picks and 7 not in picks: w+=0.6
        if (i in [3,9,1,2] and 7 in picks) or (i==7 and 8 in picks): w+=0.7
        if i in [4,5,11] and 4 not in picks and 5 not in picks and 11 not in picks: w+=0.72
        if w>score:
            best=i
            score=w
    return best

func _take(id:int) -> void:
    if mode!="draft" or id not in pool or _picker()<0: return
    if id in roster[0] or id in roster[1]: return
    var team:=_picker()
    if "hero%d"%id in areas:
        var dest:=Rect2(43+team*476+roster[team].size()*57,785,51,86)
        motion.take(id,areas["hero%d"%id],dest)
    motion.flip=0.
    roster[team].append(id)
    just_picked=id
    if _picks()==DRAFT.size()-1:
        # The one remaining card belongs to the side that made the opening pick.
        for last in pool:
            if last not in roster[0] and last not in roster[1]:
                roster[_picker()].append(last)
                break
    if _picks()==DRAFT.size():
        mode="formation"
        motion.clear()
        _prepare_formation(0)
    else:
        if focus_id in roster[0] or focus_id in roster[1]:
            for i in range(1,pool.size()+1):
                var after:int=pool[(pool.find(focus_id)+i)%pool.size()]
                if after not in roster[0] and after not in roster[1]:
                    focus_id=after
                    break
        reverse=false
    _schedule()

func _prepare_formation(team:int) -> void:
    formation_input.reset(self)
    arranging=team
    countdown=FORM_SECONDS
    formation=roster[team].duplicate()
    swap_index=-1
    passing_to=team if local_duel else -1
    over=""

func _make_lineup(team:int) -> Array:
    # Compare every available trio. Sun Furen benefits from a vanguard slot.
    var best:=-INF
    var result:Array=[]
    for leader in roster[team]:
        for left in roster[team]:
            if left==leader:continue
            for right in roster[team]:
                if right==leader or right==left:continue
                var power:float=rand.randf_range(0.,1.8)
                power+=Battle.BASE_HP[leader]*0.65+0.3*(Battle.BASE_HP[left]+Battle.BASE_HP[right])
                if leader in [0,2,3,4,5,8,11,15,18,22,26,28,31,50,53]:power+=0.9
                if left in Battle.Warriors.EXPANDED:power+=0.35
                if right in Battle.Warriors.EXPANDED:power+=0.35
                if 12 in [left,leader,right]:power+=0.7
                if 13 in [left,right]:power+=0.45
                if left in [0,7] and right in [1,2,3,9]:power+=0.7
                if power>best:
                    best=power
                    result=[left,leader,right]
    return result

func _lock_formation() -> void:
    formation_input.reset(self)
    swap_index=-1
    lineups[arranging]=formation.slice(0,3)
    if local_duel and arranging==0:
        _prepare_formation(1)
        _schedule()
    else:
        if not local_duel: lineups[1]=_make_lineup(1)
        _start()

func _view_for(team:int) -> void:
    perspective.clear(self)
    glance.close()
    cpu.clear()
    motion.clear()
    over=""
    _hide_tip()
    board=Board.new()
    board.layout.order=table_order
    board.confirm_mode=confirm_plays
    board.motion=motion
    board.direct_self=direct_self
    board.viewer=team
    b.table_bottom=-1 if local_duel else team
    passing_to=team if local_duel else -1

func _start() -> void:
    finale.reset()
    mode="duel"
    b=Battle.new()
    seats.clear()
    zones.recent.clear()
    outcomes.clear()
    skill_flash.reset()
    table_order={}
    plays.reset()
    notices.clear()
    notice_seconds=0.
    reply_prompt={}
    reply_seconds=0.
    fx.clear()
    last_use={}
    sfx.reset()
    b.feedback.connect(_feedback)
    b.feedback.connect(sfx.event)
    b.feedback.connect(plays.event)
    b.fire_revealed.connect(plays.reveal)
    b.skill_revealed.connect(_skill_revealed)
    b.skill_triggered.connect(plays.skill)
    b.skill_triggered.connect(_skill_event)
    b.skill_presented.connect(_skill_result)
    b.skill_triggered.connect(sfx.skill)
    b.verdict.connect(_judgment)
    b.armor_blocked.connect(_armor_blocked)
    b.response_skipped.connect(_skipped)
    b.zone_result.connect(_zone_result)
    var ok:bool=b.setup(lineups[0],lineups[1],rand.randi(),wind_team)
    assert(ok)
    b.hand_changed.connect(seats.changed)
    _view_for(b.side if local_duel else 0)
    view_end=false
    _schedule()

func _judgment(seat:int,why:String,card:Dictionary,suit:String,result:String,good:bool) -> void:
    outcomes.verdict(seat,why,card,suit,result,good)
    notices.append({"seat":seat,"why":why,"card":card,"result":result})
    notice_seconds=2.6
    queue_redraw()
    _update_processing()

func _armor_blocked(_source:int,target:int,armor:String,title:String) -> void:
    outcomes.block(target,armor,title)
    queue_redraw()
    _update_processing()

func _zone_result(kind:String,source:int,target:int,title:String,zone:String,detail:String) -> void:
    if kind in ["skip","pass"]:
        # The verdict lane owns the final flip. Drop the older placement only.
        zones.recent=zones.recent.filter(func(e):return not (e.kind=="place" and e.target==target and e.title==title))
        return
    zones.push(b,kind,source,target,title,zone,detail,"")
    _update_processing()

func _skipped(seat:int,text:String) -> void:
    if notices.size()<3:
        notices.append({"seat":seat,"why":text,"card":{},"result":""})
        notice_seconds=maxf(notice_seconds,1.35)
        queue_redraw()

func _feedback(kind:String,source:int,target:int,caption:String,value:int,element:String) -> void:
    cpu.event(kind,source,target,caption,value,element,b)
    if kind=="use":
        last_use={"from":source,"to":target,"title":caption}
        # Keep room for the incoming play after two same-frame judgments.
        if zones.recent.size()>1:zones.recent.pop_front()
    if pace==2:return
    fx.push(kind,source,target,caption,value,element)
    if not test_mode:set_process(true)
    queue_redraw()

func _skill_revealed(seat:int,title:String,detail:String) -> void:
    zones.reveal(b,seat,title,detail)
    _update_processing()

func _skill_event(seat:int,title:String) -> void:
    cpu.skill(seat,title,b)


func _skill_result(seat:int,title:String,targets:Array,effect:String,revision:bool) -> void:
    skill_flash.present(b,seat,title,targets,effect,revision,pace!=2)
    if pace!=2 and not test_mode:set_process(true)
    queue_redraw()


func _animating() -> bool:
    return finale.busy() or seats.busy() or fx.busy() or motion.busy() or plays.slide_left>0. or perspective.busy() or skill_flash.busy()

func _tick_motion(delta:float) -> void:
    if not _animating():return
    var dt:=delta*(1.65 if pace==1 else 1.)
    finale.tick(dt)
    seats.tick(dt)
    motion.tick(dt)
    fx.tick(dt)
    plays.tick(dt)
    if not glance.opened:skill_flash.tick(dt)
    perspective.tick(self,dt)
    queue_redraw()
    if not _animating():_update_processing()


func _draw_pool() -> void:
    var choices:=range(NAMES.size())
    if pool_mode==1:choices=Battle.Warriors.EXPANDED.duplicate()
    pool=[]
    if pool_mode==3:choices=Battle.Warriors.RECENT.duplicate()
    if pool_mode==2:
        pool=Battle.Warriors.CLASSIC.duplicate()
    else:
        for n in 16:pool.append(choices.pop_at(rand.randi_range(0,choices.size()-1)))
    focus_id=pool[0]
    motion.clear()
    reverse=false

func _reset() -> void:
    finale.reset()
    seats.clear()
    zones.recent.clear()
    outcomes.clear()
    perspective.clear(self)
    skill_flash.reset()
    glance.close()
    cpu.clear()
    _hide_tip()
    table_order={}
    plays.reset()
    formation_input.reset(self)
    if training:
        local_duel=previous_local
        training=false
    wind_team=rand.randi_range(0,1)
    passing_to=-1
    arranging=0
    roster=[[],[]]
    lineups=[[],[]]
    swap_index=-1
    formation=[]
    _draw_pool()
    reverse=false
    dialog=""
    mode="draft"
    b=null
    board=null
    sfx.reset()
    motion.clear()
    fx.clear()
    last_use={}
    reply_prompt={}
    reply_seconds=0.
    notices.clear()
    notice_seconds=0.
    message=""
    _schedule()

func _auto() -> bool:
    if local_duel or passing_to>=0: return false
    if mode=="draft": return _picker()==1
    return mode=="duel" and b.winner==-1 and b.controller()==1

func _schedule() -> void:
    time_to_move=0.58
    if mode=="duel":
        if b.winner>=0 and finale.style<0:
            finale.begin(self)
            glance.close()
            perspective.clear(self)
            message=""
        if not _auto():cpu.clear()
        time_to_move=cpu.delay(ai_speed)
    _plan_advance()
    if mode=="duel" and not is_same(reply_prompt,b.pending):
        reply_prompt=b.pending
        reply_seconds=0.
        if not b.pending.is_empty() and b.pending.context.get("pass_index",-1)>=0 and (local_duel or b.controller()==0):
            reply_seconds=REPLY_SECONDS
    _update_processing()

# Only remove a step if the player cannot affect the outcome of that step.
func _forced_action() -> String:
    if mode!="duel" or passing_to>=0 or b.winner!=-1 or b._busy or not b.pending.is_empty():return ""
    if b.side!=board.viewer or board.selected>=0 or board.layout.source_id>=0:return ""
    if b.active<0:
        var choices:Array=b.available()
        if auto_start and choices.size()==1:return "unit_%d"%choices[0]
    return ""

func _plan_advance() -> void:
    var key:=_forced_action()
    var seat:int=b.active if mode=="duel" else -1
    if key==advance_action and seat==advance_seat:return
    advance_seat=seat
    advance_action=key
    advance_in=.34

func _update_processing() -> void:
    set_process(not test_mode and (_auto() or _timed() or reply_seconds>0. or notice_seconds>0. or not zones.recent.is_empty() or not outcomes.entries.is_empty() or advance_action!="" or _animating()))
    queue_redraw()

func _timed() -> bool:
    return mode=="formation" and passing_to<0 and not _auto()

func _expire() -> void:
    if mode=="formation":
        formation=roster[arranging].duplicate()
        for last in range(formation.size()-1,0,-1):
            var k:=rand.randi_range(0,last)
            var tmp:int=formation[k]
            formation[k]=formation[last]
            formation[last]=tmp
        _lock_formation()

func _process(delta:float) -> void:
    if closing or dialog!="" or passing_to>=0:return
    _tick_motion(delta)
    if glance.opened or (mode=="duel" and cpu.paused and _auto()):return
    if not outcomes.entries.is_empty():
        outcomes.tick(delta)
        queue_redraw()
        if outcomes.entries.is_empty():_update_processing()
    if not zones.recent.is_empty():
        zones.tick(delta)
        queue_redraw()
        if zones.recent.is_empty():_update_processing()
    if advance_action!="":
        advance_in-=delta
        if advance_in<=0.:
            var action:=advance_action
            advance_action=""
            if _forced_action()==action and advance_seat==b.active:
                _dispatch(action)
            else:
                _plan_advance()
                _update_processing()
            return
    if _timed():
        var before:=ceili(countdown)
        countdown=maxf(0.,countdown-delta)
        if countdown<=0.:_expire()
        elif before!=ceili(countdown):queue_redraw()
        return
    if notice_seconds>0:
        notice_seconds=maxf(0.,notice_seconds-delta)
        if notice_seconds==0.:
            notices.clear()
            queue_redraw()
            _update_processing()
    if reply_seconds>0. and mode=="duel" and b.winner==-1 and is_same(b.pending,reply_prompt):
        reply_seconds=maxf(0.,reply_seconds-delta)
        queue_redraw()
        if reply_seconds==0.:
            var k:int=reply_prompt.context.get("pass_index",-1)
            if k>=0 and board._responding(b):
                var seat:int=reply_prompt.seat
                _dispatch("choice_%d"%k)
                if b.winner==-1:_skipped(seat,"响应超时，已放弃")
                _update_processing()
        return
    if not _auto(): return
    time_to_move-=delta
    if mode=="duel":queue_redraw()
    if time_to_move>0:return
    if mode=="draft":_take(_choose(1))
    else:_step_ai()

func _step_ai() -> void:
    if mode!="duel" or not _auto() or dialog!="" or glance.opened:return
    var from_line:int=b.log_lines.size()
    cpu.begin()
    b.ai_step()
    cpu.finish(b,from_line)
    _schedule()

func _hit(p:Vector2) -> String:
    var last:=""
    for key in areas:
        if areas[key].has_point(p-origin): last=key
    return last

func _full() -> bool:
    return get_window().mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func _set_hover(key:String) -> void:
    over=key
    mouse_default_cursor_shape=CURSOR_POINTING_HAND if over!="" and over!="waiting" else CURSOR_ARROW

func _gui_input(e:InputEvent) -> void:
    if e is InputEventMouse:pointer=e.position
    if mode=="formation" and passing_to<0 and dialog=="" and formation_input.handle(self,e):return
    if mode=="duel" and passing_to<0 and dialog=="":
        if e is InputEventMouseButton and e.pressed:_hide_tip()
        if not glance.opened and board.layout.input(self,e):return
        if e is InputEventMouseMotion:
            allow_tip=true
            queue_redraw()
    if dialog=="settings":
        if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
            if e.pressed and _hit(e.position)=="volume":
                dragging=true
                _volume_at(e.position)
                return
            if not e.pressed and dragging:
                _volume_at(e.position)
                _finish_drag()
                return
        elif e is InputEventMouseMotion and dragging:
            _volume_at(e.position)
            return
    if e is InputEventMouseMotion:
        var found:=_hit(e.position)
        if found!=over:
            _set_hover(found)
            queue_redraw()
    elif e is InputEventMouseButton and e.pressed:
        if e.button_index==MOUSE_BUTTON_LEFT:
            var key:=_hit(e.position)
            if key!="": _dispatch(key,e.double_click)
            elif mode=="duel" and not glance.opened and passing_to<0 and dialog=="" and board.selected>=0 and board._is_turn(b):
                for r in tip_areas.values():
                    if r.has_point(e.position-origin):return
                _dispatch("cancel")
        elif e.button_index==MOUSE_BUTTON_RIGHT:
            if not _pass_current():_escape()

func _pass_current() -> bool:
    if mode!="duel" or dialog!="" or passing_to>=0 or glance.opened or not board._responding(b):return false
    if not board.reserved.is_empty():return false
    var k:int=b.pending.context.get("pass_index",-1)
    if k<0:return false
    _dispatch("choice_%d"%k)
    return true

func _escape() -> void:
    if passing_to>=0:return
    if dialog!="":_dispatch("close")
    elif glance.opened:glance.toggle(self)
    elif mode=="duel" and b.winner==-1:
        if board.layout.source_id>=0:
            board.layout.abort(board)
            _schedule()
        elif board.selected>=0 or not board.reserved.is_empty() or board.toggling_skill(b):_dispatch("cancel")
    elif mode=="duel" and view_end: _dispatch("result")
    elif mode=="formation":
        formation_input.reset(self)
        swap_index=-1
        queue_redraw()
    elif _full():_dispatch("fullscreen")

func _input(e:InputEvent) -> void:
    # Release is also handled when a panel was opened while Q was held.
    if e is InputEventKey and (e.keycode==KEY_Q or e.physical_keycode==KEY_Q):
        if e.echo:return
        if not e.pressed:
            if glance.opened:glance.toggle(self)
        elif mode=="duel" and passing_to<0:
            if dialog=="table_view":_dispatch("close")
            elif dialog=="" and not glance.opened:_dispatch("glance")
        return
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_F11:_dispatch("fullscreen")
        elif e.keycode==KEY_ESCAPE: _escape()
        elif glance.opened and dialog=="":return
        elif e.keycode in [KEY_ENTER,KEY_KP_ENTER] and dialog=="" and mode=="duel" and passing_to<0:
            if board.layout.source_id<0 and "commit" in areas and board.can_confirm(b):_dispatch("commit")
        elif e.keycode==KEY_SPACE and dialog=="" and mode=="duel" and passing_to<0:
            if board.layout.source_id>=0:return
            if _auto():_dispatch("pause_ai")
            elif not _pass_current() and board._is_turn(b) and board.selected<0 and "end" in areas:_dispatch("end")
        elif dialog=="" and mode=="draft":
            match e.keycode:
                KEY_LEFT:_dispatch("prev")
                KEY_RIGHT:_dispatch("next")
                KEY_ENTER:_dispatch("pick")
                KEY_SPACE:_dispatch("flip")

func _dispatch(key:String,double:=false) -> void:
    # A second press can land on a new action in the same place.
    if double and not (mode=="draft" and key.begins_with("hero")):
        if mode!="duel" or dialog!="" or not board.can_unselect(key,b):return
    message=""
    _hide_tip()
    if key=="fullscreen":
        get_window().mode=Window.MODE_WINDOWED if _full() else Window.MODE_FULLSCREEN
    elif passing_to>=0:
        if key=="reveal":
            passing_to=-1
            over=""
            _schedule()
        return
    elif dialog=="" and mode=="duel" and key in ["glance","fold"]:
        glance.toggle(self)
        return
    elif dialog=="" and glance.opened and key not in ["table","settings","journal","rules","exit_duel"]:
        return
    elif key=="close":
        _finish_drag(false)
        dialog=""
        over=""
    elif dialog=="settings" or (key=="input_mode" and mode=="duel" and dialog==""):_change_settings(key)
    elif key=="settings" and dialog=="":
        dialog="settings"
    elif dialog=="table_view":
        table_view.handle(self,key)
    elif key=="table" and dialog=="" and mode=="duel":
        board.layout.abort(board)
        table_view.open(self)
    elif mode=="duel" and dialog=="" and (key.begins_with("profile_") or (key.begins_with("unit_") and board.inspect_unit(key,b))):
        table_view.open(self,key.get_slice("_",1).to_int())
    elif mode=="duel" and dialog=="" and (key.begins_with("equip_") or key.begins_with("judgment_")) and board.zone_choice(key,b)<0 and board.undo_card_id(key,b)<0:
        table_view.open(self,key.get_slice("_",1).to_int(),key)
    elif key=="inspect" or key.begins_with("read_") or key.begins_with("detail_"):
        inspecting=focus_id if key=="inspect" else key.get_slice("_",1).to_int()
        dialog="warriors"
    elif dialog=="warriors" and key=="practice" and _can_configure_draft():
        _practice()
    elif dialog=="surrender" and key=="concede":
        dialog=""
        glance.close()
        b.surrender(board.viewer)
        _schedule()
    elif dialog=="mode_change" and key=="confirm_mode":
        local_duel=not local_duel
        _reset()
    elif key=="reset":_reset()
    elif dialog=="journal" and key in ["all_events","skill_events"]:
        skill_log=key=="skill_events"
        log_page=0
    elif dialog=="journal" and key in ["older","newer"]:
        var total:int=skill_flash.history.size() if skill_log else b.log_lines.size()
        log_page=clampi(log_page+(1 if key=="older" else -1),0,maxi(0,ceili(total/float(PAGE_SIZE))-1))
    elif dialog=="rules" and key.begins_with("book_"):manual.handle(key)
    elif dialog!="":return
    elif key=="rules":
        manual.handle("book_0")
        dialog="rules"
    elif key in ["journal","history"] and mode=="duel":
        log_page=0
        skill_log=false
        dialog="journal"
    elif key in ["two","solo"] and mode=="draft":
        if local_duel!=(key=="two"):
            if not _can_configure_draft(): dialog="mode_change"
            else:
                local_duel=key=="two"
                _reset()
    elif key=="exit_duel" and mode=="duel" and b.winner==-1:dialog="surrender"
    elif key in ["pause_ai","step_ai"] and mode=="duel":
        if not _auto():return
        if key=="step_ai":
            cpu.paused=true
            _step_ai()
        else:
            cpu.paused=not cpu.paused
            _update_processing()
    elif mode=="draft":
        if key=="fast":
            while mode=="draft": _take(_choose(_picker()))
            lineups=[_make_lineup(0),_make_lineup(1)]
            _start()
        elif key.begins_with("hero") or key.begins_with("used"):
            focus_id=key.substr(4).to_int()
            motion.flip=0.
            reverse=false
            if double and not _auto(): _take(focus_id)
        elif key.begins_with("filter"):
            if _can_configure_draft():
                pool_mode=clampi(key.substr(6).to_int(),0,3)
                roster=[[],[]]
                just_picked=-1
                _draw_pool()
                _schedule()
        elif key in ["prev","next"]:
            var k:=pool.find(focus_id)
            motion.flip=0.
            focus_id=pool[posmod(k+(1 if key=="next" else -1),pool.size())]
            reverse=false
        elif key=="flip":
            reverse=not reverse
            if motion.enabled:
                motion.flip=.26-motion.flip
                _update_processing()
        elif key=="pick" and not _auto(): _take(focus_id)
    elif mode=="formation":
        if key.begins_with("form"):
            var idx:=key.substr(4).to_int()
            if swap_index==-1:swap_index=idx
            else:
                var prev:int=formation[swap_index]
                formation[swap_index]=formation[idx]
                formation[idx]=prev
                swap_index=-1
        elif key=="undo_form":
            formation=roster[arranging].duplicate()
            swap_index=-1
        elif key=="fight":_lock_formation()
    else:
        match key:
            "rematch":
                wind_team=rand.randi_range(0,1)
                _start()
            "inspect_end":view_end=true
            "result":view_end=false
            _:
                var was_auto:=_auto()
                if not local_duel and not was_auto:cpu.begin()
                var from_line:int=b.log_lines.size()
                board.handle(key,b)
                if not local_duel and not was_auto:cpu.finish(b,from_line)
                if local_duel and b.winner==-1 and b.controller()!=board.viewer:
                    _view_for(b.controller())
                if not was_auto: _schedule()
    queue_redraw()

func _notification(what:int) -> void:
    if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        if mode=="formation":formation_input.reset(self)
        if mode=="duel" and board!=null:
            _hide_tip()
            if glance.opened:glance.toggle(self)
            board.layout.abort(board)
            _schedule()
    if what!=NOTIFICATION_WM_CLOSE_REQUEST or closing or not is_inside_tree():return
    if get_tree().current_scene!=self:return
    closing=true
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    set_process_input(false)
    _finish_drag(false)
    await sfx.shutdown()
    get_tree().quit()

func _exit_tree() -> void:
    if dragging and settings_persistent:prefs.save_from(self)
    if b!=null and not b.pending.is_empty(): b.surrender(b.controller())

func _verify() -> void:
    await get_tree().process_frame
    await load("res://tests/interface.gd").new().run(self)
