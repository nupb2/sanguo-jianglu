extends RefCounted
## Hold the gesture, never the lineup. A canceled or interrupted drag
## must not write to the roster or expose the next player's selection.
const DEAD_ZONE := 8.
var source := -1
var target := -1
var dragging := false
var _origin := Vector2.ZERO
var _cursor := Vector2.ZERO

func reset(ui) -> void:
    if source>=0:
        ui._set_hover("")
        ui.queue_redraw()
    source=-1
    target=-1
    dragging=false
    _origin=Vector2.ZERO
    _cursor=Vector2.ZERO

func _slot_at(ui,pos:Vector2) -> int:
    for i in ui.formation.size():
        var key:="form%d"%i
        if ui.areas.has(key) and ui.areas[key].has_point(pos-ui.origin):return i
    return -1

func _move(ui,pos:Vector2) -> void:
    _cursor=pos-ui.origin
    if not dragging and _origin.distance_to(_cursor)>=DEAD_ZONE:
        dragging=true
        ui.swap_index=-1
    if dragging:
        target=_slot_at(ui,pos)
        ui._set_hover("form%d"%target if target>=0 else "")
        ui.mouse_default_cursor_shape=Control.CURSOR_DRAG if target>=0 else Control.CURSOR_FORBIDDEN
        ui.queue_redraw()

func handle(ui,e:InputEvent) -> bool:
    if e is InputEventMouseMotion and source>=0:
        if e.button_mask&MOUSE_BUTTON_MASK_LEFT:
            _move(ui,e.position)
        else:
            reset(ui)
        return true
    if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return false
    var hit:String=ui._hit(e.position)
    if e.pressed:
        if not hit.begins_with("form"):
            if hit=="":
                ui.swap_index=-1
                ui.queue_redraw()
            return false
        source=hit.substr(4).to_int()
        _origin=e.position-ui.origin
        return true
    if source<0:return false
    _move(ui,e.position)
    var a:=source
    var b:=target
    var moved:=dragging
    reset(ui)
    ui._set_hover(hit)
    if moved:
        if b>=0 and a!=b:
            ui.swap_index=a
            ui._dispatch("form%d"%b)
    elif hit=="form%d"%a:
        ui._dispatch(hit)
    return true

func _guide(ui) -> String:
    if dragging:
        var hero:String=ui.NAMES[ui.formation[source]]
        if target<0 or target==source:return "移动到任意武将上方换位，松开到空白处取消。"
        var role:String=ui.SEATS[mini(target,3)]
        var other:String=ui.NAMES[ui.formation[target]]
        return "松开后  %s  担任%s，与  %s  换位。"%[hero,role,other]
    if ui.swap_index>=0:
        return "已选  %s  ·  点另一张换位，再点原牌取消。"%ui.NAMES[ui.formation[ui.swap_index]]
    return "拖到上排即可上场，也可点两张牌换位。主将体力上限 +1，超时随机布阵。"

func paint(ui) -> void:
    ui._word("八选三",Rect2(54,104,189,52),38,ui.SILK,true,HORIZONTAL_ALIGNMENT_LEFT)
    ui._timer_label(Rect2(206,104,94,49))
    ui._word(_guide(ui),Rect2(322,105,1058,50),19,ui.GOLD if dragging else ui.SILK,false,HORIZONTAL_ALIGNMENT_RIGHT)
    ui._word("候补",Rect2(56,418,84,41),25,ui.SOFT,true,HORIZONTAL_ALIGNMENT_LEFT)
    ui.draw_line(Vector2(126,440),Vector2(1384,440),Color(ui.LINE,.48))
    for k in ui.TEAM_SIZE:
        var r:=Rect2(56+446*k,170,436,236) if k<3 else Rect2(56+268*(k-3),470,256,225)
        _slot(ui,k,r)
    ui.draw_line(Vector2(56,723),Vector2(1384,723),ui.LINE)
    var others:=PackedStringArray()
    for id in ui.roster[1-ui.arranging]:others.append(ui.NAMES[id])
    ui._word("对方选将    "+"  ".join(others),Rect2(60,762,768,56),18,ui.SILK,false,HORIZONTAL_ALIGNMENT_LEFT)
    ui._press("undo_form","恢复顺序",Rect2(885,765,156,58),false,19)
    ui._press("fight","确认布阵" if ui.local_duel else "出   战",Rect2(1070,762,306,64),true,24)
    if dragging:
        var pos:=_cursor+Vector2(18,-66)
        if pos.x+96>ui.STAGE.x:pos.x=_cursor.x-114
        pos.y=clampf(pos.y,14,ui.STAGE.y-146)
        _portrait(ui,ui.formation[source],Rect2(pos,Vector2(90,132)),22,ui.GOLD)

func _portrait(ui,id:int,r:Rect2,px:int,tint:Color) -> void:
    ui.draw_rect(r.grow(3),ui.NIGHT)
    ui._face(id,r)
    ui._fade(Rect2(r.position.x,r.end.y-2.5*px,r.size.x,2.5*px),Color("08161a00"),ui.NIGHT)
    ui._word(ui.NAMES[id],Rect2(r.position.x,r.end.y-1.84*px,r.size.x,1.8*px),px,ui.SILK,true)
    ui.draw_rect(r.grow(1),tint,false,1.)

func _slot(ui,k:int,r:Rect2) -> void:
    var key:="form%d"%k
    var id:int=ui.formation[k]
    var field:=k<3
    var highlight:bool=ui.swap_index==k or (dragging and target==k and source!=k)
    var hot:bool=ui.over==key
    var tint:Color=ui.GOLD if k==1 or highlight or hot else (Color("86b3a9") if field else Color("516663"))
    ui.areas[key]=r
    ui.draw_rect(r,Color("243b3d") if hot or highlight else Color("0b1c22ec"))
    ui.draw_rect(r,tint,false,2.5 if highlight else 1.4)
    if highlight:ui._corners(r.grow(2),17)
    var x:=r.position.x
    var y:=r.position.y
    var pic:=Rect2(x+12,y+12,151,212) if field else Rect2(x+11,y+12,101,151)
    _portrait(ui,id,pic,33 if field else 25,Color(tint,.62))
    var hp:String="体力 %d + 1"%ui.Battle.BASE_HP[id] if k==1 else "体力 %d"%ui.Battle.BASE_HP[id]
    var tx:=x+(182 if field else 122)
    if field:
        ui._word(ui.SEATS[k],Rect2(tx,y+12,117,41),28,ui.GOLD if k==1 else ui.SILK,true,HORIZONTAL_ALIGNMENT_LEFT)
        ui.draw_line(Vector2(tx,y+63),Vector2(r.end.x-17,y+63),Color(tint,.5))
    var hp_box:=Rect2(r.end.x-121,y+14,103,37) if field else Rect2(pic.position.x,y+176,pic.size.x,35)
    ui._word(hp,hp_box,18 if field else 17,ui.GOLD if k==1 else ui.SOFT)
    var parts:PackedStringArray=ui.Battle.SKILLS[id].split(" · ")
    var tw:=r.end.x-tx-9.
    ui._word(parts[0],Rect2(tx,y+(72 if field else 11),tw,36),23 if field else 19,ui.GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    var desc:=parts[1]
    var n:=12 if field else 7
    var row_y:=y+(113 if field else 52)
    while not desc.is_empty():
        var count:=mini(n,desc.length())
        if desc.length()>n:
            var comma:=desc.substr(0,n+1).rfind("，")
            if comma>=2:count=comma+1
            else:
                var clause:=desc.get_slice("，",0).length()
                if clause>n and clause<=2*n:count=ceili(clause/2.0)
        ui._word(desc.left(count).trim_suffix("，"),Rect2(tx,row_y,tw,25),18 if field else 16,ui.SOFT,false,HORIZONTAL_ALIGNMENT_LEFT)
        desc=desc.substr(count)
        row_y+=27 if field else 25
    var button:=Rect2(tx,r.end.y-49,112,35)
    ui._press("read_%d"%id,"技能详情",button,false,16)
    if dragging and k==source:
        ui.draw_rect(r,Color("07181db9"))
        ui._word("移动中",r,23,ui.SILK,true)
    elif dragging and k==target:
        ui.draw_rect(button,ui.GOLD)
        ui._word("松开换位",button,17,ui.NIGHT)
