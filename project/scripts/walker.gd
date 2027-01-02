extends Node3D
## A character drawn on a torn-out piece of paper, walking along the valley path.
## Everything is built from code so the sprite always matches the runtime size.

var t := 0.5            # position along the valley path (see PathUtils)
var dir := 1.0          # +1 walks towards increasing t, -1 towards decreasing t
var speed := 0.02       # path parameter units per second
var period := 1.6       # gait cycle in seconds
var bob := 0.05         # vertical paper lift while walking (metres)
var sway := 3.0         # tilt of the paper sheet while walking (degrees)
var display_name := ""
var cam_pos := Vector3(0.0, 10.0, 24.0)
var sheet_offset := Vector3.ZERO   # alpha-bbox centre, relative to the path point
var sheet_half_width := 1.0        # half the opaque width of the paper sheet (m)

var _sprite: Sprite3D
var _time := 0.0
var _phase := 0.0
var _facing := 1.0
var _paper_lift := 0.04


func setup(tex: Texture2D, target_height: float, p_t: float, p_dir: float, p_speed: float,
		p_period: float, p_bob: float, p_sway: float, p_name: String) -> void:
	display_name = p_name
	_sprite = Sprite3D.new()
	_sprite.texture = tex
	_sprite.shaded = false
	_sprite.transparent = true
	_sprite.double_sided = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.centered = false
	_sprite.offset = Vector2(-tex.get_size().x * 0.5, 0.0)
	_sprite.pixel_size = target_height / maxf(tex.get_size().x, float(tex.get_size().y))
	# Fixed-Y billboard: the paper sheet faces whichever camera is rendering it,
	# so every split-screen pane sees the character's drawn side, never an edge.
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(_sprite)

	# Opaque bounds of the drawing: the canvases have transparent margins, so the
	# visual centre and width are cached once here for camera framing.
	var img := tex.get_image()
	if img != null:
		var ab := img.get_used_rect()
		var ts := Vector2(tex.get_size())
		var ps := _sprite.pixel_size
		var cx := (float(ab.position.x) + float(ab.size.x) * 0.5 - ts.x * 0.5) * ps
		var cy := (ts.y - (float(ab.position.y) + float(ab.size.y) * 0.5)) * ps
		sheet_offset = Vector3(cx, cy, 0.0)
		sheet_half_width = float(ab.size.x) * 0.5 * ps

	t = p_t
	dir = p_dir
	speed = p_speed
	period = p_period
	bob = p_bob
	sway = p_sway
	_phase = fposmod(p_t * 41.3, 1.0)
	_update_pose()


func sheet_anchor() -> Vector3:
	## Visual centre of the paper sheet in the parent's space. The walking bob
	## is deliberately left out: it is animation, and feeding it to the camera
	## made the close-up shots bounce at the gait frequency.
	return Vector3(position.x, _paper_lift + sheet_offset.y, position.z)


func set_camera_position(p: Vector3) -> void:
	cam_pos = p
	_update_pose()


func advance(delta: float) -> void:
	t += dir * speed * delta
	if t > PathUtils.T_MAX:
		t = PathUtils.T_MAX
		dir = -1.0
	elif t < PathUtils.T_MIN:
		t = PathUtils.T_MIN
		dir = 1.0
	_time += delta
	_update_pose()


func _update_pose() -> void:
	var p := PathUtils.at(t)
	var tg := PathUtils.tangent(t)
	_facing = 1.0 if tg.x >= 0.0 else -1.0
	var walk_dir := dir * _facing

	var cyc := fposmod(_time / period + _phase, 1.0)
	var lift := (0.5 + 0.5 * sin(cyc * TAU + 0.9)) * bob
	var tilt := deg_to_rad(sway * sin(cyc * TAU + 0.4) * walk_dir)

	position = Vector3(p.x, _paper_lift + lift, p.y)
	# Face the (hero) camera around the Y axis, sheet tilting around its own Z.
	var to_cam := cam_pos - position
	if to_cam.length_squared() > 0.001:
		rotation = Vector3(0.0, atan2(to_cam.x, to_cam.z), 0.0)
	_sprite.flip_h = walk_dir < 0.0
	_sprite.rotation.z = tilt
