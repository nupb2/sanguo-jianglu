extends Node
## Nine one-shots on the audio clock. Align the loudest part of each
## sample with visual contact. Simultaneous victims share a single impact.
signal sounded(cue:String)

const NAMES := ["draw","play","attack","fire","thunder","dodge","damage","heal","skill"]
const LABELS := ["摸牌","出牌","杀","火杀","雷杀","闪","受伤","回血","技能"]
const ATTACKS := {"杀":"attack","火杀":"fire","雷杀":"thunder"}
const PEAK_MS := {"attack":181, "fire":136, "thunder":143, "dodge":81, "damage":54, "heal":39}
const LEVEL := {"draw":1.0,"play":.82,"attack":.74,"fire":.78,"thunder":.8,
    "dodge":.78,"damage":.84,"heal":.79,"skill":.70}
var voices:Dictionary={}
var _waiting:Dictionary={}
var _recent:Dictionary={}
var _last_play:=-10000
var _last_attack:=-10000
var _last_card:=-10000
var _last_skill:=-10000
var enabled:=true
var level:=65
var fx
var pace:=0
var _bus:StringName

func _ready() -> void:
    set_process(false)
    # Fast play can layer the desk strike, attack, skill and damage on one
    # transient. Keep headroom on our own effects bus without changing Master.
    _bus=StringName("TableFX_%d"%get_instance_id())
    var bus_index:=AudioServer.bus_count
    AudioServer.add_bus()
    AudioServer.set_bus_name(bus_index,_bus)
    var limiter:=AudioEffectHardLimiter.new()
    limiter.ceiling_db=-1.5
    AudioServer.add_bus_effect(bus_index,limiter)
    for cue in NAMES:
        var voice:=AudioStreamPlayer.new()
        voice.name="FX_"+cue
        voice.bus=_bus
        voice.stream=load("res://art/sfx/"+cue+".wav")
        voice.max_polyphony=1
        add_child(voice)
        voices[cue]=voice
    configure(enabled,level)

func _exit_tree() -> void:
    var index:=AudioServer.get_bus_index(_bus)
    if index>0:AudioServer.remove_bus(index)

func configure(on:bool,percent:int) -> void:
    enabled=on
    level=clampi(percent,0,100)
    if not audible():reset()
    for key in voices:
        voices[key].volume_db=linear_to_db(maxf(.0001,level*.01*LEVEL[key]))

func audible() -> bool:
    return enabled and level>0

func reset() -> void:
    _waiting.clear()
    _recent.clear()
    _last_attack=-10000
    _last_card=-10000
    _last_skill=-10000
    set_process(false)
    for voice in voices.values():voice.stop()

# The mixer holds stopped streams for a few buffers after stop().
# Let it release those references before shutting down the engine.
func shutdown() -> void:
    configure(false,level)
    # Muting or starting another match may already have stopped the player.
    # The audio thread still has to dispose of these recent one-shots.
    if Time.get_ticks_msec()-_last_play<1150:
        var until:=Time.get_ticks_msec()+210
        while Time.get_ticks_msec()<until:
            if DisplayServer.get_name()=="headless":OS.delay_msec(3)
            await get_tree().process_frame

func _play(key:String,previewing:=false) -> void:
    if not audible() or not voices.has(key):return
    _last_play=Time.get_ticks_msec()
    # Shorten only the paper / metal lead-in. Preserve timbre and tail.
    var offset:=0.
    if not previewing:
        if key=="play":offset=[0.,.090,.187][pace]
        elif key=="skill" and pace==1:offset=.057
    voices[key].play(offset)
    sounded.emit(key)

func preview(key:String) -> void:
    if not audible() or not voices.has(key):return
    reset()
    _play(key,true)

func _schedule(key:String,now:int,delay:int=0) -> void:
    if not audible() or _waiting.has(key):return
    var gap:=140 if key in ["heal","skill"] else 75
    if now-int(_recent.get(key,-10000))<gap:return
    _recent[key]=now
    if delay<=0:
        _play(key)
    else:
        _waiting[key]=now+delay
        set_process(true)

func _process(_delta:float) -> void:
    var now:=Time.get_ticks_msec()
    for key in _waiting.keys():
        if now>=_waiting[key]:
            _waiting.erase(key)
            _play(key)
    if _waiting.is_empty():set_process(false)

func skill(_seat:int,_title:String) -> void:
    if not audible():return
    var now:=Time.get_ticks_msec()
    _last_skill=now
    _schedule("skill",now)

func _contact_ms() -> int:
    # Contact follows the same travel time as the attack trail. With
    # animation disabled retain the short, distinct audio sequence.
    if pace==2:return 210
    return roundi(320. / (1.65 if pace==1 else 1.))

func _visual_delay(key:String) -> int:
    if fx==null or pace==2:return 0
    var wait_ms:=roundi(fx.last_delay()*1000. / (1.65 if pace==1 else 1.))
    return maxi(0,wait_ms-PEAK_MS[key])

func event(kind:String,source:int,target:int,caption:String,_value:int,_element:String) -> void:
    if not audible():return
    var now:=Time.get_ticks_msec()
    match kind:
        "use":
            _last_card=now
            _schedule("play",now)
            # An attack supplied as a response to a duel has no strike target.
            if caption in ATTACKS and source!=target:
                _last_attack=now
                var strike:String=ATTACKS[caption]
                _schedule(strike,now,maxi(10,_contact_ms()-PEAK_MS[strike]))
        "damage","loss","dodge":
            var key:="dodge" if kind=="dodge" else "damage"
            var delay:=maxi(_visual_delay(key),_contact_ms()-PEAK_MS[key]-(now-_last_attack))
            if kind=="damage":delay=maxi(delay,75-(now-_last_card))
            _schedule(key,now,delay)
        "draw","heal":
            var lead:=maxi(_last_skill,_last_card)
            var delay:=_visual_delay(kind) if kind=="heal" else 0
            _schedule(kind,now,maxi(delay,90-(now-lead)))
