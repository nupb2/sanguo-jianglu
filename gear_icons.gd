extends RefCounted
## Hand-drawn equipment seals. The silhouette, not just the color, identifies
## each weapon, armor and mount. Never retain the card or the player's seat.

# One coordinate system for every seal, with dark enamel behind the figure
# to separate it from both ivory hand cards and the dark battlefield.
const FRAME := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 100 100">
<defs>
<linearGradient id="gold" x1="0" y1="0" x2=".5" y2="1">
<stop stop-color="#fff4b5"/><stop offset=".55" stop-color="#efb95f"/><stop offset="1" stop-color="#b2632f"/>
</linearGradient>
<linearGradient id="steel" x1="0" y1="0" x2="1" y2=".3">
<stop stop-color="#94b3c9"/><stop offset=".45" stop-color="#fffdea"/><stop offset="1" stop-color="#a6dbf9"/>
</linearGradient>
<linearGradient id="sky" x1="0" y1="0" x2=".4" y2=".9">
<stop stop-color="#365264"/><stop offset="1" stop-color="#071b29"/>
</linearGradient>
</defs>
<circle cx="50" cy="50" r="49" fill="#111d25"/>
<circle cx="50" cy="50" r="46" fill="url(#sky)" stroke="url(#gold)" stroke-width="3"/>
<g stroke-linecap="round" stroke-linejoin="round">"""
const END := "</g></svg>"
const SHAFT := """<path d="M50 86V34" stroke="#65292b" stroke-width="9"/>
<path d="M49 86V34" stroke="#efac53" stroke-width="5"/>
<path d="M47 81H53M47 61H53M47 56H53" stroke="#fff0b3" stroke-width="4"/>"""
const JIAN := """<path d="M44 61V27L50 11L56 27V61Z" fill="url(#steel)"/>
<path d="M50 13V60H56V27Z" fill="#4db5b5"/>
<path d="M46 63H54V85H46Z" fill="#e06245"/>
<path d="M34 54L50 59L66 54L62 63L50 67L38 63Z" fill="url(#gold)"/>
<path d="M45 83H55L50 90Z" fill="#ffe294"/>"""
const WEAPONS := {
	"诸葛连弩": """<g transform="rotate(37 50 50)">
<path d="M14 34L50 71L86 34" fill="none" stroke="#f3d5a6" stroke-width="3"/>
<path d="M44 39H56L54 73L59 86H41L46 73Z" fill="#cf6946" stroke="#f4c574" stroke-width="2"/>
<path d="M13 31Q17 45 34 35L50 32L66 35Q83 45 87 31Q77 37 66 28Q50 21 34 28Q23 37 13 31Z" fill="url(#gold)"/>
<path d="M37 39H63V55H37Z" fill="#984531" stroke="#ffdc8a" stroke-width="3"/>
<path d="M39 48V19M50 48V13M61 48V19" stroke="#faf8d7" stroke-width="4"/>
<path d="M33 22L39 12L45 22M44 16L50 6L56 16M55 22L61 12L67 22" fill="url(#steel)"/>
</g>""",
	"雌雄双股剑": """<g transform="rotate(-43 50 50)">""" + JIAN + """</g>
<g transform="rotate(43 50 50)">""" + JIAN + "</g>",
	"青釭剑": """<g transform="rotate(38 50 50)">
<path d="M48 82Q54 88 68 77L63 88L72 82Q66 95 48 85Z" fill="#26d5af"/>
<path d="M37 53L39 33L50 7L61 33L63 53L50 65Z" fill="#59d8bd"/>
<path d="M50 7L39 33L37 53L45 45Z" fill="#f3ffeb"/>
<path d="M50 7L61 33L63 53L53 45Z" fill="#29867c"/>
<path d="M50 26V51M45 66L55 71M45 74L55 79" stroke="#ddffe4" stroke-width="4"/>
<path d="M28 49L42 56L50 50L58 56L72 49L65 62L50 68L35 62Z" fill="url(#gold)"/>
<path d="M50 54L55 59L50 64L45 59Z" fill="#006753"/>
<circle cx="50" cy="84" r="6" stroke="#ffd976" stroke-width="4" fill="#185352"/></g>""",
	"青龙偃月刀": """<g transform="rotate(33 50 50)">""" + SHAFT + """
<path d="M47 48Q34 41 28 54L19 66L32 63L28 71Q48 65 47 48Z" fill="#ee6750"/>
<path d="M53 8Q82 23 71 51L65 61L59 49L45 43L40 31L34 35L35 20L43 27Q55 28 53 8Z" fill="url(#steel)"/>
<path d="M57 13Q71 35 62 49L48 40L41 29Q61 38 57 13Z" fill="#39b29f"/>
<path d="M41 44L50 39L60 46L55 53H44Z" fill="url(#gold)"/>
<circle cx="50" cy="46" r="3" fill="#844428"/></g>""",
	"丈八蛇矛": """<g transform="rotate(32 50 50)">""" + SHAFT + """
<path d="M50 8Q74 22 55 31Q49 35 58 45L42 45Q34 35 48 25Q56 20 50 8Z" fill="url(#steel)"/>
<path d="M49 10Q66 22 48 31L43 42Q32 35 48 25Q54 20 49 10Z" fill="#91a7ff"/>
<path d="M48 50Q37 76 18 65Q27 65 29 56L21 56Q32 43 48 50Z" fill="#ec5346"/>
<path d="M35 38L49 42L65 38L58 49H42Z" fill="url(#gold)"/>
<path d="M44 53H56" stroke="#ffdf86" stroke-width="4"/></g>""",
	"贯石斧": """<g transform="rotate(39 50 50)">
<path d="M50 13V87" stroke="#d38547" stroke-width="11"/>
<path d="M49 55V84" stroke="#ffe48e" stroke-width="4"/>
<path d="M30 21L39 30H59L73 17Q89 32 82 58L63 49L58 43L42 44L22 51Q15 40 19 25Z" fill="url(#steel)"/>
<path d="M31 26L39 31H60L72 22Q80 39 75 50L58 39L39 40L26 46L25 28Z" fill="#4f7c8e"/>
<path d="M42 24H58V48H42Z" fill="url(#gold)"/>
<path d="M50 28L56 36L50 44L44 36Z" fill="#943e31"/>
<path d="M44 77H56M44 83H56" stroke="#f8be59" stroke-width="4"/></g>""",
	"方天画戟": """<g transform="rotate(29 50 50)">""" + SHAFT + """
<path d="M28 31L72 31M28 43L72 43" stroke="#e89e47" stroke-width="5"/>
<path d="M29 16Q12 35 28 55Q25 43 35 36Q23 26 29 16M71 16Q88 35 72 55Q75 43 65 36Q77 26 71 16" fill="url(#steel)"/>
<path d="M50 7L59 33L50 43L41 33Z" fill="#fff4d6"/>
<path d="M50 8L59 33L50 43Z" fill="#89b3d2"/>
<path d="M39 42L50 48L61 42L56 56L45 56Z" fill="url(#gold)"/>
<path d="M49 54Q60 57 69 70L83 68L73 79Q63 81 49 54Z" fill="#f1634b"/></g>""",
	"麒麟弓": """<g transform="rotate(42 50 50)">
<path d="M10 52L50 78L90 52" stroke="#f2efe0" stroke-width="3" fill="none"/>
<path d="M11 43Q14 59 24 37Q36 18 50 30Q64 18 76 37Q86 59 89 43L89 57Q80 66 69 43Q65 35 50 40Q35 35 31 43Q19 66 11 57Z" fill="url(#gold)"/>
<path d="M50 78V18" stroke="#fdf9cd" stroke-width="5"/>
<path d="M50 7L62 27L50 21L38 27Z" fill="url(#steel)"/>
<path d="M38 65L50 71L62 65L61 78L50 84L39 78Z" fill="#d4593b"/>
<path d="M42 35H58" stroke="#4ccda4" stroke-width="8"/></g>""",
	"寒冰剑": """<g transform="rotate(-33 50 50)">
<path d="M50 8L64 42L54 65H46L36 42Z" fill="#56bceb"/>
<path d="M50 8L50 61L35 42Z" fill="#e4feff"/>
<path d="M50 25L57 44L50 59Z" fill="#427ab1"/>
<path d="M50 65V86" stroke="#a8ddff" stroke-width="8"/>
<path d="M25 46L49 61L75 46L62 67L50 72L38 67Z" fill="#d9ffff"/>
<path d="M50 57L58 64L50 72L42 64Z" fill="#3474c4"/>
<path d="M50 75L57 84L50 91L43 84Z" fill="#62caee"/></g>
<path d="M72 18L75 30L87 34L75 37L72 49L68 37L56 34L68 30ZM25 53L28 60L35 63L28 65L25 73L23 65L16 63L23 60Z" fill="#ccffff"/>""",
	"古锭刀": """<g transform="rotate(40 50 50)">
<path d="M43 62L45 27L58 8Q73 39 56 64Z" fill="url(#gold)"/>
<path d="M43 62L45 27L56 12Q62 37 50 62Z" fill="#db6e40"/>
<path d="M45 49H53M46 35H53" stroke="#7c3a25" stroke-width="4"/>
<path d="M49 62L45 79" stroke="#f05636" stroke-width="8"/>
<path d="M34 58L50 57L66 63L58 68L36 65Z" fill="url(#steel)"/>
<circle cx="44" cy="84" r="6.5" fill="none" stroke="#ffd88a" stroke-width="4"/>
<path d="M38 81Q33 84 24 72L24 81L17 75Q25 88 38 81" fill="#fa633a"/></g>""",
	"朱雀羽扇": """<g transform="rotate(15 50 50)">
<path d="M50 59V87" stroke="#ffce60" stroke-width="8"/>
<path d="M50 69Q11 62 13 32Q36 36 50 69M50 69Q89 62 87 32Q64 36 50 69" fill="#fd6339"/>
<path d="M50 67Q21 47 28 17Q51 26 50 67M50 67Q79 47 72 17Q49 26 50 67" fill="#ffaa43"/>
<path d="M50 67Q28 32 50 8Q72 32 50 67" fill="#fb4e36"/>
<path d="M50 66L50 22M50 66L34 31M50 66L66 31M50 66L20 43M50 66L80 43" fill="none" stroke="#ffe292" stroke-width="3"/>
<path d="M36 61Q50 68 64 61L57 74H43Z" fill="url(#gold)"/>
<circle cx="50" cy="67" r="5" fill="#bb2a25"/></g>"""
}

const ARMOR := {
	"八卦阵": """<path d="M34 11H66L89 34V66L66 89H34L11 66V34Z" fill="#182630" stroke="url(#gold)" stroke-width="4"/>
<g stroke="#f9cc77" stroke-width="4">
<path d="M40 19H60M40 26H60M40 74H45M55 74H60M40 81H45M55 81H60M19 40V60M26 40V45M26 55V60M74 40V60M81 40V45M81 55V60"/>
<path transform="rotate(45 50 50)" d="M40 19H45M55 19H60M40 26H60M40 74H45M55 74H60M40 81H60M19 40V60M26 40V60M74 40V45M74 55V60M81 40V45M81 55V60"/>
</g>
<circle cx="50" cy="50" r="20" fill="#0d1b22" stroke="#e8cf9e" stroke-width="2"/>
<path d="M50 30A20 20 0 0 0 50 70A10 10 0 0 0 50 50A10 10 0 0 1 50 30Z" fill="#fff2c9"/>
<circle cx="50" cy="40" r="4" fill="#fff2c9"/><circle cx="50" cy="60" r="4" fill="#0d1b22"/>""",
	"仁王盾": """<path d="M16 24L50 12L84 24L78 60Q74 74 50 89Q26 74 22 60Z" fill="url(#gold)"/>
<path d="M23 29L50 19L77 29L72 57Q66 72 50 81Q34 72 28 57Z" fill="#293850"/>
<path d="M23 29L50 19V81Q34 72 28 57Z" fill="#445976"/>
<path d="M31 32L50 38L69 32L62 48L50 56L38 48ZM35 55L50 62L65 55L50 73Z" fill="url(#gold)"/>
<path d="M50 26L58 41L50 54L42 41Z" fill="url(#steel)"/>
<circle cx="25" cy="32" r="3" fill="#ffecae"/><circle cx="75" cy="32" r="3" fill="#ffecae"/>""",
	"藤甲": """<path d="M29 15L40 14Q50 29 60 14L71 15L88 32L81 47L71 43L78 74L58 85L50 76L42 85L22 74L29 43L19 47L12 32Z" fill="#85512c" stroke="#ffdc7f" stroke-width="3"/>
<path d="M18 35L34 19L29 36L19 41ZM82 35L66 19L71 36L81 41Z" fill="#98bf57"/>
<path d="M35 26L50 36L65 26L68 49L50 57L32 49Z" fill="#e2a640"/>
<path d="M34 36L50 44L66 36M32 47L50 55L68 47M30 58L50 65L70 58M28 69L43 75M72 69L57 75" stroke="#ffe094" stroke-width="5" fill="none"/>
<path d="M43 46L38 69M57 46L62 69" stroke="#93521e" stroke-width="3"/>
<path d="M50 53Q62 38 50 27Q38 38 50 53" fill="#67934f" stroke="#d9e499" stroke-width="2"/>""",
	"白银狮子": """<path d="M50 14L61 19Q78 8 82 26L78 37L89 51L77 53L81 70L68 68L60 85L50 90L40 85L32 68L19 70L23 53L11 51L22 37L18 26Q22 8 39 19Z" fill="url(#steel)"/>
<path d="M25 27Q27 20 38 27L29 36ZM75 27Q73 20 62 27L71 36Z" fill="#486077"/>
<path d="M50 23L70 36L73 49L65 61L61 77L50 82L39 77L35 61L27 49L30 36Z" fill="#637a97"/>
<path d="M33 35L50 29L67 35L56 47L59 60H41L44 47Z" fill="#f0f9ff"/>
<path d="M30 39L44 44L40 51L32 48ZM70 39L56 44L60 51L68 48Z" fill="#182635"/>
<circle cx="37" cy="46" r="3" fill="#ffc347"/><circle cx="63" cy="46" r="3" fill="#ffc347"/>
<path d="M37 55L50 50L63 55L68 62L61 69L50 64L39 69L32 62Z" fill="#fbf1d1"/>
<path d="M42 54H58L50 63ZM40 69L45 77L47 68M60 69L55 77L53 68" fill="#183044"/>
<path d="M50 14L57 24L50 33L43 24Z" fill="#f6bc60"/>"""
}

# Coat, mane, snout, mane silhouette and the horse's own crest.
const MOUNTS := {
	"的卢": ["#fbf7df","#84b3c5","#a1c8d4",
		"M63 23Q78 29 82 41L71 39Q87 48 87 63L75 60L82 76L51 82Z",
		"""<path d="M62 38L79 29L73 39L86 36L77 48L66 52L78 51Q72 60 58 62Z" fill="#efffff"/>
<path d="M58 57Q75 52 81 43" stroke="#71b7da" stroke-width="3"/>"""],
	"绝影": ["#475475","#8183ba","#1b263f",
		"M54 22Q78 18 89 38L73 36L92 54L73 50L88 69L68 64L73 80L42 82Z",
		"""<path d="M64 34A16 16 0 1 0 83 56A15 15 0 0 1 64 34Z" fill="#e0e6ff"/>
<path d="M77 32L80 39L87 42L80 45L77 52L74 45L67 42L74 39Z" fill="#a8baff"/>"""],
	"爪黄飞电": ["#f4c255","#e7922c","#b7662a",
		"M55 21L78 22L73 31L89 36L79 43L90 56L79 61L83 78L44 81Z",
		"""<path d="M72 30H85L71 49H84L56 79L64 57H54Z" fill="#fff6a1" stroke="#8a421f" stroke-width="2"/>"""],
	"骅骝": ["#ca8259","#794437","#733531",
		"M58 22Q84 22 81 46Q89 47 85 64Q82 77 69 80L46 82Z",
		"""<path d="M61 49Q67 36 81 31Q87 46 71 53Q82 49 87 54Q85 67 65 66Z" fill="#80d3ac"/>
<path d="M77 41L60 69" stroke="#e6fcc8" stroke-width="3"/>"""],
	"赤兔": ["#ec5c37","#bd3432","#8c222a",
		"M52 22Q74 25 68 12Q82 17 79 38L88 30Q94 45 83 57L91 54Q88 77 64 81L42 82Z",
		"""<path d="M64 72Q51 59 71 41L68 53Q76 46 79 32Q91 53 77 61L86 57Q81 73 64 72Z" fill="#ffab26"/>
<path d="M66 72Q60 64 74 54L71 63L79 60Q76 69 66 72Z" fill="#fff394"/>"""],
	"大宛": ["#dda46a","#ad7242","#8d523a",
		"M55 21Q78 18 86 38Q74 29 75 41Q89 40 89 60L79 54L82 74L45 82Z",
		"""<path d="M55 70L72 44L86 70Z" fill="#eeb356" stroke="#844920" stroke-width="2"/>
<path d="M64 56L72 44L79 57L71 53Z" fill="#fff4da"/>
<circle cx="79" cy="35" r="7" fill="#ffe07f"/>"""],
	"紫骍": ["#bc8ada","#92569e","#63376b",
		"M57 23L67 12L70 25L82 21L80 35L90 42L81 53L89 68L70 68L66 82L42 82Z",
		"""<path d="M72 33L86 53L72 74L58 53Z" fill="#cd8cff" stroke="#f2cbff" stroke-width="3"/>
<path d="M72 38L80 53L72 66L65 53Z" fill="#6b3897"/>
<path d="M72 37L76 49L72 52L68 49Z" fill="#ffffff"/>"""]
}

static func _horse(parts:Array) -> String:
	return """<path fill="%s" d="%s" stroke="#ebbc72" stroke-width="2"/>
<path fill="%s" d="M37 28L31 13L47 23L56 11L60 25Q72 33 69 52L77 76L59 84H34Q51 64 47 53L36 56L23 69L13 62L15 53L26 39L26 32Z" stroke="#ffe1a4" stroke-width="2.5"/>
<path fill="%s" d="M14 53L25 52L32 60L23 69L13 62ZM38 78Q59 62 53 43Q67 56 59 80H38Z"/>
<path d="M45 30L37 53L47 58L66 45M19 49L31 61" stroke="#613529" stroke-width="6" fill="none"/>
<path d="M45 30L37 53L47 58L66 45M19 49L31 61" stroke="#f5c05b" stroke-width="3" fill="none"/>
<path d="M26 35L38 33L31 42L26 40Z" fill="#111b22" stroke="#111b22" stroke-width="2"/>
<circle cx="30" cy="37" r="1.8" fill="#fff3d0"/>
<circle cx="20" cy="58" r="2.5" fill="#202632"/>
<circle cx="46" cy="55" r="5" stroke="#ffdf89" stroke-width="3" fill="#914227"/>
%s""" % [parts[1],parts[3],parts[0],parts[2],parts[4]]


static func has_icon(card:Dictionary) -> bool:
	var title:String=card.get("name","")
	return title in WEAPONS or title in ARMOR or title in MOUNTS


static func illustration(title:String) -> Image:
	var drawing:String
	if title in WEAPONS:drawing=WEAPONS[title]
	elif title in ARMOR:drawing=ARMOR[title]
	elif title in MOUNTS:drawing=_horse(MOUNTS[title])
	else:return null
	var image:=Image.new()
	if image.load_svg_from_string(FRAME+drawing+END)!=OK:return null
	return image


# Each visible size is rendered once. Downsampling here avoids shimmering at
# 22 px while keeping the paper card and manual versions crisp.
static var _images:Dictionary={}
static var _textures:Dictionary={}

static func paint(ui,card:Dictionary,rect:Rect2) -> void:
	if not has_icon(card):return
	var title:String=card.name
	var edge:=roundi(minf(rect.size.x,rect.size.y))
	if edge<1:return
	var key:=title+str(edge)
	if not _textures.has(key):
		if not _images.has(title):_images[title]=illustration(title)
		if _images[title]==null:return
		var image:Image=_images[title].duplicate()
		image.resize(edge,edge,Image.INTERPOLATE_LANCZOS)
		_textures[key]=ImageTexture.create_from_image(image)
	var square:=Vector2(edge,edge)
	ui.draw_texture_rect(_textures[key],Rect2((rect.get_center()-square*.5).round(),square),false)
