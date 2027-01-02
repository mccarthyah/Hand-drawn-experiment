extends Control
## The drawn map overlay: the ground texture as a paper map, the valley path in
## ink, and a torn-paper token for every walker. Redrawn every frame on top of
## the top-down render of the valley.
##
## The map shows the world square [-MAP_HALF, MAP_HALF] on both axes; the
## top-down Camera3D in main.gd uses the same extent.

const MAP_HALF := 43.0
const PAPER := Color("f4ecd9")
const PAPER_LIGHT := Color("fbf5e8")
const INK := Color("3e3226")
const INK_SOFT := Color("7a6a55")
const TOKEN_COLORS := {
	"mara": Color("b2452f"),
	"tomas": Color("4d6b8a"),
	"pip": Color("c9973f"),
	"cat": Color("b8742e"),
}

var ground_tex: Texture2D
var walkers: Array = []   # nodes with `display_name` and `position`


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _map_square() -> Rect2:
	## The square drawing area centred in this control (the pane can be wider
	## than tall, or taller than wide).
	var side: float = minf(size.x, size.y)
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _w2m(world_x: float, world_z: float) -> Vector2:
	var sq := _map_square()
	var u := (world_x + MAP_HALF) / (MAP_HALF * 2.0)
	var v := (world_z + MAP_HALF) / (MAP_HALF * 2.0)
	return sq.position + Vector2(u, v) * sq.size


func _draw() -> void:
	var frame := Rect2(Vector2.ZERO, size)
	draw_rect(frame, PAPER, true)

	# The ground sheet (the world is 80 wide, inside the 86 wide map view).
	var map_rect := _map_square()
	var side: float = map_rect.size.x
	if ground_tex != null:
		var inset := side * ((MAP_HALF - 40.0) / (MAP_HALF * 2.0))
		draw_texture_rect(ground_tex, map_rect.grow(-inset), false)
	# pencilled frame, traced twice like a sketch
	draw_rect(map_rect, Color(INK, 0.55), false, 2.0)
	draw_rect(map_rect.grow(-3.0), Color(INK, 0.20), false, 1.0)

	var font := get_theme_default_font()
	var fs := int(clampf(size.y * 0.055, 12.0, 20.0))

	# the valley path in ink
	var pts := PackedVector2Array()
	for i in 49:
		var t := lerpf(0.0, 1.0, float(i) / 48.0)
		var w := PathUtils.at(t)
		pts.append(_w2m(w.x, w.y))
	draw_polyline(pts, Color(INK, 0.42), maxf(1.5, side * 0.007), true)

	# torn-paper tokens for the walkers
	if font != null:
		for w in walkers:
			if w == null or not is_instance_valid(w):
				continue
			var p := _w2m(float(w.position.x), float(w.position.z))
			var r: float = maxf(5.0, side * 0.023)
			var nm: String = String(w.display_name).to_lower()
			var col: Color = TOKEN_COLORS.get(nm, INK_SOFT)
			draw_circle(p + Vector2(1.5, 2.0), r, Color(0.2, 0.15, 0.1, 0.28))
			draw_circle(p, r, PAPER_LIGHT)
			draw_arc(p, r, 0.0, TAU, 20, col, maxf(2.0, r * 0.42), true)
			draw_circle(p, r * 0.42, col)
			var tag: String = String(w.display_name)
			var tag_size := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var tag_pos := p + Vector2(r + 4.0, fs * 0.35)
			if p.x + r + 4.0 + tag_size.x > size.x - 4.0:
				tag_pos.x = p.x - r - 4.0 - tag_size.x
			draw_string_outline(font, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(PAPER_LIGHT, 0.92))
			draw_string(font, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)

	# north arrow, sketched in the corner of the map square
	var nc := map_rect.position + Vector2(map_rect.size.x - side * 0.075, side * 0.10)
	var nl := side * 0.055
	draw_line(nc + Vector2(0.0, nl * 0.5), nc + Vector2(0.0, -nl * 0.5), INK_SOFT, 2.0, true)
	draw_polyline(PackedVector2Array([
		nc + Vector2(-nl * 0.28, -nl * 0.12),
		nc + Vector2(0.0, -nl * 0.5),
		nc + Vector2(nl * 0.28, -nl * 0.12),
	]), INK_SOFT, 2.0, true)
	if font != null:
		draw_string(font, nc + Vector2(-fs * 0.34, -nl * 0.62), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK_SOFT)
