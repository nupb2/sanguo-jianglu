extends Control
## An ink-wash landscape. It only redraws when its canvas changes size.

const CANVAS := Vector2(1440.0, 900.0)
const MOON := Vector2(1337.0, 211.0)
const GOLD := Color("e9c785")
var _rng := RandomNumberGenerator.new()


func _init() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    size = CANVAS
    resized.connect(queue_redraw)


func _wash(y0: float, y1: float, top: Color, bottom: Color) -> void:
    draw_polygon(
        PackedVector2Array([Vector2(0, y0), Vector2(CANVAS.x, y0),
            Vector2(CANVAS.x, y1), Vector2(0, y1)]),
        PackedColorArray([top, top, bottom, bottom])
    )


func _light(at: Vector2, radius: float, tint: Color, opacity: float) -> void:
    # A transparent outer ring interpolates into the centre of each wedge.
    var vertices := PackedVector2Array()
    var palette := PackedColorArray([Color(tint, opacity), Color(tint, 0), Color(tint, 0)])
    vertices.resize(3)
    vertices[0] = at
    vertices[2] = at + Vector2(radius, 0)
    for i in range(1, 65):
        vertices[1] = vertices[2]
        vertices[2] = at + Vector2.from_angle(TAU * float(i) / 64.0) * radius
        draw_polygon(vertices, palette)


func _cloud(at: Vector2, extent: float, tint: Color) -> void:
    for k in range(8):
        var pts := PackedVector2Array()
        var dx := _rng.randf_range(-25, 16)
        var dy := _rng.randf_range(-5, 7)
        var length := extent * _rng.randf_range(0.52, 1.0)
        for j in range(29):
            var u := float(j) / 28.0
            var h := sin(PI * u) * (sin(u * 12.0) * 2.8 - 6.0)
            pts.append(at + Vector2(dx + length * u, dy + h))
        draw_polyline(pts, Color(tint, 0.055), 1.0 + 0.38 * k, true)


func _mountains(points: PackedVector2Array, tint: Color, floor_y: float, roughness: float) -> void:
    var edge := PackedVector2Array()
    var phase := _rng.randf_range(0, TAU)
    for j in range(points.size() - 1):
        var a := points[j]
        var b := points[j + 1]
        var sections := ceili((b.x - a.x) / 5.0)
        for i in range(sections):
            var p := a.lerp(b, float(i) / sections)
            var offset := 0.44 * sin(phase + p.x * 0.073) + 0.23 * sin(p.x * 0.183)
            p.y += (offset + _rng.randf_range(-0.38, 0.38)) * roughness
            edge.append(p)
    edge.append(points[-1])
    var mass := edge.duplicate()
    mass.append(Vector2(CANVAS.x, floor_y))
    mass.append(Vector2(0, floor_y))
    draw_colored_polygon(mass, tint)
    draw_polyline(edge, Color(Color("7aafaa"), 0.14), 0.9, true)
    for j in range(1, edge.size() - 1):
        var v := edge[j]
        if edge[j - 1].y > v.y and _rng.randf() < 0.68:
            var d := minf(floor_y - v.y, _rng.randf_range(5, 35))
            draw_line(v, v + Vector2(-0.4 * d, d), Color(Color("83ad9f"), 0.05), 1.4, true)


func _boat(p: Vector2, s: float) -> void:
    var hull := Color("081921")
    draw_line(p + Vector2(-17, -2) * s, p + Vector2(17, -2) * s, hull, 2.6 * s, true)
    draw_line(p + Vector2(-13, 0) * s, p + Vector2(12, 0) * s, hull, 1.6 * s, true)
    draw_line(p, p + Vector2(0, -33) * s, hull, 1.15 * s, true)
    draw_colored_polygon(PackedVector2Array([
        p + Vector2(-1, -30) * s, p + Vector2(-9, -20) * s,
        p + Vector2(-11, -7) * s, p + Vector2(-1, -6) * s
    ]), Color(Color("b59e6f"), 0.65))
    draw_colored_polygon(PackedVector2Array([
        p + Vector2(1, -24) * s, p + Vector2(9, -9) * s, p + Vector2(1, -7) * s
    ]), Color(Color("81968e"), 0.68))
    for k in range(4):
        var v := p + Vector2(_rng.randf_range(-3, 3), 4 + k * 3) * s
        draw_line(v - Vector2(10, 0) * s, v + Vector2(7, 0) * s, Color(hull, 0.6 - 0.12 * k))


func _draw() -> void:
    _rng.seed = 741113
    draw_set_transform(Vector2.ZERO, 0.0, size / CANVAS)
    _wash(0, 450, Color("06131c"), Color("1b3941"))
    _wash(450, 900, Color("1b3941"), Color("08171e"))
    _light(MOON, 360, Color("76bcb3"), 0.11)
    _light(MOON, 150, GOLD, 0.095)
    draw_circle(MOON, 51, Color(Color("d6b47a"), 0.085), true, -1.0, true)
    draw_arc(MOON, 51, 0, TAU, 100, Color(GOLD, 0.63), 1.2, true)
    draw_arc(MOON, 56, -1.5, 0.22, 28, Color(GOLD, 0.26), 0.9, true)
    _cloud(Vector2(1284, 244), 186, Color("839f9a"))
    _cloud(Vector2(1256, 193), 93, Color("708883"))
    _cloud(Vector2(705, 279), 210, Color("76918c"))
    _cloud(Vector2(-53, 180), 149, Color("587d7c"))
    _mountains(PackedVector2Array([
        Vector2(0, 254), Vector2(88, 331), Vector2(570, 365), Vector2(745, 397),
        Vector2(803, 367), Vector2(866, 306), Vector2(898, 343), Vector2(1100, 401),
        Vector2(1250, 332), Vector2(1301, 369), Vector2(1380, 314), Vector2(1440, 273)
    ]), Color("25424a"), 560, 10)
    _wash(360, 560, Color(Color("415f61"), 0), Color(Color("415f61"), 0.48))
    _mountains(PackedVector2Array([
        Vector2(0, 321), Vector2(70, 375), Vector2(160, 447), Vector2(548, 396),
        Vector2(695, 462), Vector2(759, 372), Vector2(835, 427), Vector2(875, 407),
        Vector2(942, 370), Vector2(1084, 461), Vector2(1212, 398), Vector2(1288, 470),
        Vector2(1379, 388), Vector2(1395, 391), Vector2(1440, 346)
    ]), Color("19343e"), 563, 13)
    _wash(427, 563, Color(Color("457176"), 0), Color(Color("457176"), 0.48))
    _mountains(PackedVector2Array([
        Vector2(0, 407), Vector2(79, 501), Vector2(676, 465), Vector2(809, 531),
        Vector2(840, 542), Vector2(903, 495), Vector2(954, 431), Vector2(1197, 463),
        Vector2(1329, 547), Vector2(1363, 538), Vector2(1413, 462), Vector2(1440, 445)
    ]), Color("122d35"), 565, 6)
    _wash(518, 565, Color(Color("25444c"), 0), Color(Color("25444c"), 0.78))
    _wash(565, 768, Color("203d46"), Color("08171e"))
    for k in range(390):
        var p := Vector2(_rng.randf_range(0, 1440), _rng.randf_range(565, 750))
        var shine := absf(p.x - MOON.x) < _rng.randf_range(0, 59)
        draw_line(p, p + Vector2(_rng.randf_range(2, 28), 0),
            Color(GOLD if shine else Color("89acaf"), _rng.randf_range(0.035, 0.16)), 0.9, true)
    _boat(Vector2(1356, 597), 0.73)
    _boat(Vector2(850, 635), 0.98)
    _wash(0, 171, Color(Color("020b13"), 0.34), Color(Color("020b13"), 0))
    _wash(643, 900, Color(Color("020b13"), 0), Color(Color("020b13"), 0.74))
    for k in range(205):
        var p := Vector2(_rng.randf_range(0, 1440), _rng.randf_range(30, 715))
        draw_circle(p, _rng.randf_range(0.42, 1.37), Color(GOLD, _rng.randf_range(0.1, 0.46)), true, -1.0, true)
