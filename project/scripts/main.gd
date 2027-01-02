extends Node
## The Paper Valley — a hand-drawn sketchbook world on torn-out pieces of paper.
## Split-screen views (the valley, a close-up of Pip & the cat, and a drawn map
## of the whole path) follow Mara, Tomas, Pip and the cat along the valley path.
##
## Everything is built in code so the whole world is defined by the parameters
## below and stays in one readable place.

const WORLD_SIZE := 80.0
const PAPER := Color("f4ecd9")
const PAPER_LIGHT := Color("f8f1e1")
const INK := Color("3e3226")
const INK_SOFT := Color("6a5a45")

const GROUND_TEX := "res://assets/textures/ground.png"
const PANO_TEX := "res://assets/textures/hills_panorama.png"
const SKY_SHADER := "res://shaders/sky_paper.gdshader"
const MAP_SCRIPT := "res://scripts/map_view.gd"
const WALKER_SCRIPT := "res://scripts/walker.gd"

## name, texture, target height (m), t, direction, speed, gait period, bob, sway
const WALKERS := [
	["Mara", "char_mara", 4.4, 0.42, 1.0, 0.0062, 1.70, 0.050, 3.0],
	["Tomas", "char_tomas", 4.2, 0.58, -1.0, 0.0048, 2.10, 0.035, 2.2],
	["Pip", "char_pip", 3.1, 0.30, 1.0, 0.0082, 1.15, 0.070, 4.2],
	["Cat", "char_cat", 1.9, 0.34, 1.0, 0.0082, 0.55, 0.030, 2.0],
]

const HERO_PIVOT := Vector3(0.0, 2.0, 1.5)
const HERO_PITCH := -20.0
const HERO_EXTENT := 60.0      # world width the valley view frames
const PIP_EXTENT := 6.5        # world width the Pip & cat close-up frames
const TOMAS_EXTENT := 6.0
const GAP := 8.0
const PITCH_MIN := -62.0       # degrees: looking down
const PITCH_MAX := -6.0        # degrees: nearly level with the paper hills
const ZOOM_MIN := 10.0
const ZOOM_MAX := 46.0
const PAN_MIN := -20.0         # metres the orbit pivot may leave the valley centre
const PAN_MAX := 20.0
const EYE_RADIUS_MAX := 46.0   # keep the lens inside the ring of drawn hills
const PIP_EYE_H := 4.0         # close-up camera heights (m above the paper)
const TOMAS_EYE_H := 4.4

var _walkers: Array = []
var _clouds: Array = []
var _sun: Node3D
var _pano: MeshInstance3D

# --- cameras -----------------------------------------------------------------
var _hero_rig := Node3D.new()
var _pip_rig := Node3D.new()
var _tomas_rig := Node3D.new()
var _cam_hero: Camera3D
var _cam_pip: Camera3D
var _cam_tomas: Camera3D
var _hero_yaw := 0.0
var _hero_yaw_target := 0.0
var _hero_pitch := HERO_PITCH
var _hero_pitch_target := HERO_PITCH
var _hero_dist := 27.0
var _hero_dist_target := 27.0
var _hero_pan := Vector2.ZERO          # pivot offset on the ground sheet (x, z)
var _hero_pan_target := Vector2.ZERO
var _hero_dist_home := 27.0
var _hero_view_h := 417.0
var _pip_cone := 0.50          # tan(horizontal fov / 2) of the Pip close-up
var _tomas_cone := 0.50
var _pip_dist := 8.0
var _tomas_dist := 9.0
# close-up cameras: smoothed eye position and look point (set once, then
# filtered so the shot drifts with the walker instead of snapping)
var _pip_eye := Vector3.INF
var _pip_look := Vector3.INF
var _tomas_eye := Vector3.INF
var _tomas_look := Vector3.INF
# close-up placement state: lateral slot and corridor direction (kept sticky
# so the shot does not hop between candidates as walkers pass by)
var _pip_cam_state := { "slot": 1.8, "dir": 1.0 }
var _tomas_cam_state := { "slot": -1.8, "dir": -1.0 }

# --- pointer gestures (mouse drag, touch drag, pinch) -----------------------
const DOUBLE_TAP_MS := 320
const DOUBLE_TAP_DIST := 48.0
var _touches := {}                     # touch index -> current position
var _mouse_left := false
var _pinch_span := 0.0
var _pinch_centre := Vector2.ZERO
var _last_tap_ms := -100000
var _last_tap_pos := Vector2.ZERO

# --- split-screen views ------------------------------------------------------
var _views: Array = []       # { kind, layer, container, viewport, rect }
var _viewports: Dictionary = {}   # kind -> SubViewport (reused across layouts)
var _badges: Array = []      # { layer, panel, label, rect }
var _map_module: Control
var _is_2x2 := false
var _layout_key := ""
var _map_enabled := true

# --- 2D UI -------------------------------------------------------------------
var _ui_layer: CanvasLayer
var _ui_root: Control
var _hint_label: Label
var _title_label: Label
var _map_btn: Button

# --- intro -------------------------------------------------------------------
var _intro_layer: CanvasLayer
var _intro: Control
var _intro_t := 0.0
var _intro_done := false

var _time := 0.0


func _ready() -> void:
	_build_environment()
	_build_world()
	_build_walkers()
	_build_cameras()
	_build_ui()
	_build_intro()
	_layout()
	get_viewport().size_changed.connect(_on_resized)
	# `-- --nointro` is used by the automated screenshot run.
	if "--nointro" in OS.get_cmdline_user_args():
		_finish_intro()


# =============================================================================
# environment: paper sky, hand-drawn panorama, the ground sheet
# =============================================================================

func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER)
	sky_mat.set_shader_parameter("paper_light", Color("f8f1e1"))
	sky_mat.set_shader_parameter("paper_warm", Color("efe4cc"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff8ea")
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = PAPER
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 105.0
	env.fog_depth_curve = 1.5
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color("fff3dc")
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)

	# Hand-drawn hills wrapped around the far edge of the valley.
	_pano = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 48.0
	cyl.bottom_radius = 48.0
	cyl.height = 16.0
	cyl.radial_segments = 72
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_pano.mesh = cyl
	_pano.position = Vector3(0.0, 6.5, 0.0)
	var pano_mat := StandardMaterial3D.new()
	pano_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pano_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pano_mat.albedo_texture = load(PANO_TEX)
	pano_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pano_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# CylinderMesh side UVs span v in [0, 0.5], so scale v by 2 to draw the
	# whole hill sheet exactly once around the cylinder.
	pano_mat.uv1_scale = Vector3(1.0, 2.0, 1.0)
	# Transparent materials are sorted by the distance from the camera to their
	# node origin. The hill cylinder's origin is the world origin — right where
	# the close-up cameras and walkers sit — so whenever a close-up camera was
	# near the middle of the valley the hill sheet sorted as "nearer" than the
	# walker and was painted over them, slicing Tomas' head off. Giving the
	# panorama the lowest render priority makes it draw first, behind every
	# paper sprite, from any camera.
	pano_mat.render_priority = -8
	_pano.material_override = pano_mat
	_pano.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pano)

	# The ground: one sheet of sketchbook paper with the path baked in.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.albedo_texture = load(GROUND_TEX)
	gmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ground.material_override = gmat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# A slightly larger, darker sheet under the ground so the world reads as a
	# stack of paper instead of ending on a hard edge.
	var under := MeshInstance3D.new()
	var under_plane := PlaneMesh.new()
	under_plane.size = Vector2(WORLD_SIZE + 6.0, WORLD_SIZE + 6.0)
	under.mesh = under_plane
	var umat := StandardMaterial3D.new()
	umat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	umat.albedo_color = Color("d9cdb2")
	under.material_override = umat
	under.position = Vector3(0.0, -0.05, 0.0)
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(under)


# =============================================================================
# world: paper-scrap props along the path, clouds and sun in the sky
# =============================================================================

func _build_world() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230

	# [texture, height, t, side offset from the path (m, + is left of travel)]
	var props := [
		["prop_cottage", 8.0, 0.33, 8.4],
		["prop_tree", 7.5, 0.285, -7.2],
		["prop_tree", 6.6, 0.375, 7.0],
		["prop_tree", 7.0, 0.445, 8.2],
		["prop_windmill", 9.8, 0.655, 9.4],
		["prop_well", 3.8, 0.515, -4.8],
		["prop_tree", 6.8, 0.60, -7.6],
		["prop_tree", 6.2, 0.72, 6.8],
		["prop_tree", 6.4, 0.225, 7.4],
		["prop_tree", 6.6, 0.775, -7.8],
		["prop_tree", 5.8, 0.405, 8.4],
		["prop_tree", 7.4, 0.535, 7.6],
		["prop_tree", 5.6, 0.365, 4.6],
		["prop_well", 3.2, 0.24, -12.0],
	]
	for p: Array in props:
		var c := PathUtils.at(p[2])
		var tg := PathUtils.tangent(p[2])
		var n := Vector2(-tg.y, tg.x)
		var side: float = p[3]
		var pos: Vector2 = c + n * side
		pos.x = clampf(pos.x, -WORLD_SIZE * 0.5 + 3.5, WORLD_SIZE * 0.5 - 3.5)
		pos.y = clampf(pos.y, -WORLD_SIZE * 0.5 + 3.5, WORLD_SIZE * 0.5 - 3.5)
		add_child(_make_paper_sprite(p[0], p[1], Vector3(pos.x, 0.0, pos.y)))

	# a wider ring of trees for depth
	for i in 16:
		var tex_name := "prop_tree" if i % 5 != 0 else "prop_windmill"
		var h := rng.randf_range(5.2, 7.4) if tex_name == "prop_tree" else rng.randf_range(7.0, 9.0)
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(24.0, 34.0)
		add_child(_make_paper_sprite(tex_name, h, Vector3(cos(ang) * rad, 0.0, sin(ang) * rad * 0.8 - 4.0)))

	# sun and clouds floated in the sky as paper cut-outs
	_sun = _make_paper_sprite("prop_sun", 5.5, Vector3(21.0, 17.0, -30.0))
	add_child(_sun)
	# [x, y, z, height, drift speed (m/s), phase]
	var clouds := [
		[-24.0, 14.0, -33.0, 7.5, 0.54, 0.0],
		[-9.0, 18.0, -36.0, 6.0, 0.24, 1.7],
		[6.0, 20.0, -34.0, 6.5, 0.16, 3.1],
		[25.0, 15.0, -33.0, 5.5, 0.30, 4.4],
		[36.0, 21.0, -35.0, 6.8, 0.20, 5.5],
	]
	for c in clouds:
		var cl := _make_paper_sprite("prop_cloud", c[3], Vector3(c[0], c[1], c[2]))
		cl.set_meta("drift", c[4])
		cl.set_meta("phase", c[5])
		cl.set_meta("base_y", c[1])
		add_child(cl)
		_clouds.append(cl)


func _make_paper_sprite(tex_name: String, world_height: float, pos: Vector3) -> Node3D:
	var tex: Texture2D = load("res://assets/sprites/%s.png" % tex_name)
	var root := Node3D.new()
	root.position = pos
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sp.centered = false
	sp.offset = Vector2(-tex.get_size().x * 0.5, 0.0)
	sp.pixel_size = world_height / maxf(tex.get_size().x, float(tex.get_size().y))
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(sp)
	root.set_meta("sprite", sp)
	return root


# =============================================================================
# walkers
# =============================================================================

func _build_walkers() -> void:
	var script: GDScript = load(WALKER_SCRIPT)
	for w in WALKERS:
		var node: Node3D = Node3D.new()
		node.set_script(script)
		add_child(node)
		var tex: Texture2D = load("res://assets/sprites/%s.png" % w[1])
		node.call("setup", tex, w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[0])
		_walkers.append(node)


# =============================================================================
# cameras
# =============================================================================

func _build_cameras() -> void:
	# Each 3D pane has its own SubViewport, with a camera rig living inside it.
	# The rigs are never reparented afterwards (Godot cannot reparent into an
	# off-tree container, and detaching a camera from its rig would lose the
	# rig transform).
	_cam_hero = _make_camera(46.0, 0.5, 240.0)
	_attach_rig_to_viewport("hero", _hero_rig, _cam_hero)
	_cam_pip = _make_camera(40.0, 0.3, 160.0)
	_attach_rig_to_viewport("pip", _pip_rig, _cam_pip)
	_cam_tomas = _make_camera(40.0, 0.3, 160.0)
	_attach_rig_to_viewport("tomas", _tomas_rig, _cam_tomas)


func _attach_rig_to_viewport(kind: String, rig: Node3D, cam: Camera3D) -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = false
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = true
	vp.size = Vector2i(640, 360)
	rig.add_child(cam)
	vp.add_child(rig)
	get_tree().root.add_child(vp)
	cam.current = true
	_viewports[kind] = vp

func _make_camera(fov: float, near: float, far: float) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = near
	cam.far = far
	return cam


func _pick_closeup_eye(target: Vector3, dist: float, eye_height: float, occluders: Array, state: Dictionary, cone: float) -> Array:
	## Picks where a close-up camera should stand: `dist` metres along the path
	## corridor (in the direction it is already using, unless the other side is
	## clearly better), at the lateral slot it is already in (unless another is
	## clearly better), `eye_height` above the paper. The corridor is free of
	## scenery, so no paper tree can blot the shot.
	## Returns [eye, slot, direction]; the caller writes state back. The
	## stickiness is what keeps the shot calm: without it, a walker just
	## brushing the sight line flips the camera side every few frames.
	var t0 := _nearest_path_t(target)
	var cur_slot: float = state.get("slot", 0.0)
	var cur_dir: float = state.get("dir", 1.0)
	var best_eye := Vector3(target.x, eye_height, target.z + dist)
	var best_clear := -INF
	var best_slot := cur_slot
	var best_dir := cur_dir
	var slots: Array = [cur_slot, 0.0, 1.8, -1.8, 2.6, -2.6, 3.4, -3.4]
	for dir in [cur_dir, -cur_dir]:
		var m := _march_path(t0, dir, dist)
		var p := PathUtils.at(m.x)
		var tg := PathUtils.tangent(m.x)
		var nrm := Vector2(-tg.y, tg.x)
		for lat in slots:
			var q: Vector2 = p + nrm * float(lat)
			var eye := Vector3(q.x, eye_height, q.y)
			# sight-line clearance from the other walkers' sheets; negative means
			# somebody is standing in the way
			var sight := 99.0
			for ov in occluders:
				var o: Node3D = ov
				var hw: float = o.get("sheet_half_width")
				sight = minf(sight, _sight_clearance(eye, target, o.position, hw, cone))
			# cost of cutting the corridor short or standing far off the path
			var base: float = (m.y - dist) * 0.5 - absf(float(lat)) * 0.06
			# stickiness: stay where we are unless another spot is clearly better.
			# Weaker when the current spot is blocked, so a blocked camera does
			# still move aside for a walker, just not on every tiny fluctuation.
			var stick := 0.0
			if is_equal_approx(float(lat), cur_slot):
				stick += 0.9 if sight > 0.0 else 0.35
			if is_equal_approx(dir, cur_dir):
				stick += 1.5 if sight > 0.0 else 0.5
			var clear: float
			if sight <= 0.0:
				clear = sight - 1.5 + minf(base, 0.0) + stick
			else:
				clear = minf(sight, base) + stick
			if clear > best_clear:
				best_clear = clear
				best_eye = eye
				best_slot = float(lat)
				best_dir = dir
	return [best_eye, best_slot, best_dir]


func _sight_clearance(eye: Vector3, goal: Vector3, other: Vector3, half_width: float, cone: float) -> float:
	## How clear the sight line from the camera to its subject is of another
	## walker's paper sheet, in metres. The sheet blocks not just the straight
	## line but a widening cone: a 2 m tall sheet half a metre off the line is
	## harmless 20 m away, but right in the lens it fills the whole frame.
	## Negative means the sheet is in the way (or crowding the frame).
	var a := Vector2(eye.x, eye.z)
	var b := Vector2(goal.x, goal.z)
	var p := Vector2(other.x, other.z)
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-4:
		return p.distance_to(a) - half_width
	var along: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0) * sqrt(l2)
	var perp: float = (p - (a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))).length()
	# half-width of the close-up lens's view at this distance
	return perp - half_width - cone * along


func _march_path(t0: float, dir: float, dist: float) -> Vector2:
	## Walks along the path from t0 in `dir`, stopping after `dist` metres of
	## arc. Returns (t reached, metres actually covered). The final partial step
	## is interpolated, so the result is a continuous function of t0 — stepping
	## whole fixed-size steps quantised it into ~15 cm hops that showed up as
	## camera stutter.
	var t := t0
	var acc := 0.0
	var prev := PathUtils.at(t)
	var step := 0.0012 * dir
	while true:
		var nt := t + step
		if nt < PathUtils.T_MIN or nt > PathUtils.T_MAX:
			break
		var q := PathUtils.at(nt)
		var seg := Vector2(q.x - prev.x, q.y - prev.y).length()
		if acc + seg >= dist:
			var f: float = (dist - acc) / maxf(seg, 1e-6)
			return Vector2(t + step * f, dist)
		acc += seg
		prev = q
		t = nt
	return Vector2(t, acc)


func _path_dist2(t: float, target: Vector3) -> float:
	var q := PathUtils.at(t)
	return Vector2(q.x - target.x, q.y - target.z).length_squared()


func _nearest_path_t(target: Vector3) -> float:
	## Closest point on the valley path to `target`, refined well below a
	## millimetre. Coarse sampling alone quantises the result to ~1 m steps,
	## which made the close-up cameras hop as a walker crossed a sample cell.
	var steps := 160
	var best := 0.5
	var best_d := INF
	for i in steps + 1:
		var t := float(i) / float(steps)
		var dd := _path_dist2(t, target)
		if dd < best_d:
			best_d = dd
			best = t
	var lo := maxf(best - 1.0 / float(steps), 0.0)
	var hi := minf(best + 1.0 / float(steps), 1.0)
	for _i in 14:
		var m1 := lo + (hi - lo) / 3.0
		var m2 := hi - (hi - lo) / 3.0
		if _path_dist2(m1, target) < _path_dist2(m2, target):
			hi = m2
		else:
			lo = m1
	return (lo + hi) * 0.5


func _damp3(cur: Vector3, tgt: Vector3, rate: float, delta: float) -> Vector3:
	## Framerate-independent exponential filter; returns tgt unchanged on the
	## very first frame (so there is no fly-in from a bogus start position).
	if cur == Vector3.INF:
		return tgt
	return cur.lerp(tgt, 1.0 - exp(-rate * delta))


func _aim(rig: Node3D, cam: Camera3D, eye: Vector3, look: Vector3) -> void:
	## Points the rig so the camera (which looks down its local -Z) faces `look`
	## from `eye`, and parks the camera at the rig origin.
	var z := eye - look
	if z.length_squared() < 0.01:
		z = Vector3(0.0, 0.0, 1.0)
	z = z.normalized()
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x)
	rig.transform = Transform3D(Basis(x, y, z), eye)
	cam.position = Vector3.ZERO


func _dist_for_extent(extent: float, fov: float, aspect: float, min_vertical: float = 0.0) -> float:
	var half := tan(deg_to_rad(fov) * 0.5)
	var d_h := (extent * 0.5) / (half * maxf(aspect, 0.05))
	var d_v := (min_vertical * 0.5) / half
	return maxf(d_h, d_v)


func _detach_viewport(vp: SubViewport) -> void:
	## Take a cached SubViewport out of its (soon to be freed) container.
	var parent := vp.get_parent()
	if parent != null:
		parent.remove_child(vp)


# =============================================================================
# split-screen views
# =============================================================================

func _on_resized() -> void:
	_layout()


func _layout() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var w := float(vp_size.x)
	var h := float(vp_size.y)
	if w < 8.0 or h < 8.0:
		return
	var two_by_two := w / h < 1.30

	var rects: Array = []
	if two_by_two:
		var cw := (w - GAP) * 0.5
		var ch := (h - GAP) * 0.5
		rects = [
			Rect2(0.0, 0.0, cw, ch),
			Rect2(cw + GAP, 0.0, cw, ch),
			Rect2(0.0, ch + GAP, cw, ch),
			Rect2(cw + GAP, ch + GAP, cw, ch),
		]
	else:
		var bh := h * 0.58
		var bw := w * 0.34
		rects = [
			Rect2(0.0, 0.0, w, bh),
			Rect2(0.0, bh + GAP, bw, h - bh - GAP),
			Rect2(bw + GAP, bh + GAP, w - bw - GAP, h - bh - GAP),
		]

	var key := "%s|%s|%s" % [str(rects[0]), str(rects[1]), str(rects[rects.size() - 1])]
	if key == _layout_key:
		return
	var was_empty := _layout_key == ""
	_layout_key = key
	var layout_reset := was_empty or (_is_2x2 != two_by_two)
	_is_2x2 = two_by_two

	_clear_views()

	# Added map first so its CanvasLayer (layer 1) is below the 3D panes'
	# layers (also plain CanvasLayers, registered after it): in wide panes the
	# map control is wider than its square drawing area, and the paper fill
	# must stay underneath the 3D picture rather than over the pane edge.
	# 1) THE MAP — the path drawn on the paper ground (pure 2D)
	_add_map_view(rects[2], "The Map")
	# 2) THE VALLEY — the main 3D view
	_add_3d_view(rects[0], _cam_hero, "hero", "The Valley")
	# 3) PIP & THE CAT — close-up that follows them
	_add_3d_view(rects[1], _cam_pip, "pip", "Pip & the cat")
	if two_by_two:
		# 4) TOMAS' LANE — a second close-up, only in the 2x2 layout
		_add_3d_view(rects[3], _cam_tomas, "tomas", "Tomas' lane")

	# camera framing for this layout's aspect ratios. The orbit camera is kept
	# inside the ring of drawn hills (radius 48) so it never leaves the world.
	var a0: float = rects[0].size.x / rects[0].size.y
	_hero_view_h = rects[0].size.y
	_hero_dist_home = clampf(_dist_for_extent(HERO_EXTENT, _cam_hero.fov, a0, 22.0), 14.0, 44.0)
	# A fresh layout (first build, or the window crossed the 2x2 threshold)
	# resets the camera to its home framing. Same-shape resizes keep the user's
	# orbit, tilt, pan and zoom, and only nudge the zoom back inside the range
	# that still fits the new pane.
	if layout_reset:
		_hero_dist = _hero_dist_home
		_hero_dist_target = _hero_dist_home
		_hero_pan = Vector2.ZERO
		_hero_pan_target = Vector2.ZERO
		_hero_yaw = 0.0
		_hero_yaw_target = 0.0
		_hero_pitch = HERO_PITCH
		_hero_pitch_target = HERO_PITCH
	else:
		_hero_dist_target = clampf(_hero_dist_target, ZOOM_MIN, ZOOM_MAX)
	var a1: float = rects[1].size.x / maxf(rects[1].size.y, 1.0)
	_pip_dist = clampf(_dist_for_extent(PIP_EXTENT, _cam_pip.fov, a1, 6.0), 7.0, 15.0)
	# how wide the close-up lens sees at a given distance: used to keep other
	# walkers' paper sheets out of the frame (a sheet beside the camera still
	# fills the edge of a wide pane)
	_pip_cone = tan(deg_to_rad(_cam_pip.fov) * 0.5) * maxf(a1, 0.2) * 1.12
	if two_by_two:
		var a3: float = rects[3].size.x / maxf(rects[3].size.y, 1.0)
		_tomas_dist = clampf(_dist_for_extent(TOMAS_EXTENT, _cam_tomas.fov, a3, 6.0), 7.0, 15.0)
		_tomas_cone = tan(deg_to_rad(_cam_tomas.fov) * 0.5) * maxf(a3, 0.2) * 1.12
	else:
		_tomas_cone = _pip_cone

	_layout_ui(rects, w, h)


func _clear_views() -> void:
	for v in _views:
		if v["viewport"] != null:
			_detach_viewport(v["viewport"])
		(v["layer"] as CanvasLayer).queue_free()
	_views.clear()
	for b in _badges:
		(b["layer"] as CanvasLayer).queue_free()
	_badges.clear()
	_map_module = null


func _add_3d_view(rect: Rect2, cam: Camera3D, kind: String, badge_text: String) -> void:
	var vp: SubViewport = _viewports[kind]
	_detach_viewport(vp)

	# The layer has to be in the tree before the container/SubViewport chain
	# is assembled; a stretched container takes its viewport's size from its own.
	var cv := SubViewportContainer.new()
	cv.stretch = true
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	layer.add_child(cv)
	cv.add_child(vp)
	# Size the container *after* the viewport is attached: SubViewportContainer
	# only pushes its size down to the SubViewport on a resize notification.
	cv.position = rect.position
	cv.size = rect.size

	_views.append({ "kind": "3d", "kind_id": kind, "rect": rect, "layer": layer, "container": cv, "viewport": vp, "camera": cam })
	_add_badge(rect, badge_text)


func _add_map_view(rect: Rect2, badge_text: String) -> void:
	# A sketched map drawn in 2D: paper base, the ground sheet as the map,
	# the valley path in ink, torn-paper tokens for the walkers.
	var mod: Control = Control.new()
	mod.set_script(load(MAP_SCRIPT))
	mod.clip_contents = true   # the square drawing area is centred in the pane
	mod.position = rect.position
	mod.size = rect.size
	mod.set("ground_tex", load(GROUND_TEX))
	mod.set("walkers", _walkers)
	var mlayer := CanvasLayer.new()
	mlayer.layer = 1
	mlayer.add_child(mod)
	add_child(mlayer)
	_map_module = mod
	_views.append({ "kind": "map", "kind_id": "map", "rect": rect, "layer": mlayer, "container": null, "viewport": null, "camera": null })
	_add_badge(rect, badge_text)
	mod.visible = _map_enabled


func _add_badge(rect: Rect2, text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER_LIGHT, 0.88)
	sb.border_color = Color(INK, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 2.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", 22)
	lb.add_theme_color_override("font_color", INK)
	panel.add_child(lb)
	panel.position = rect.position + Vector2(12.0, 10.0)
	layer.add_child(panel)
	add_child(layer)
	_badges.append({ "layer": layer, "panel": panel, "label": lb, "rect": rect })


# =============================================================================
# 2D UI (title, hint line, map toggle)
# =============================================================================

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 5
	add_child(_ui_layer)
	_ui_root = Control.new()
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_ui_root)

	_title_label = _make_styled_label("The Paper Valley", 24, Color(INK, 0.80))
	_ui_root.add_child(_title_label)

	var hint := "drag: orbit & tilt  ·  right-drag: pan  ·  scroll: zoom  ·  R: reset"
	if DisplayServer.is_touchscreen_available():
		hint = "drag: orbit & tilt  ·  2 fingers: pan / pinch  ·  double-tap: reset"
	_hint_label = _make_styled_label(hint, 19, Color(INK_SOFT, 0.90))
	_ui_root.add_child(_hint_label)

	_map_btn = Button.new()
	_map_btn.text = "Map off"
	_map_btn.focus_mode = Control.FOCUS_NONE
	_map_btn.add_theme_font_size_override("font_size", 19)
	_map_btn.add_theme_color_override("font_color", INK)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(PAPER_LIGHT, 0.9 if st == "normal" else 1.0)
		sb.border_color = Color(INK, 0.6)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		_map_btn.add_theme_stylebox_override(st, sb)
	_map_btn.pressed.connect(_on_map_button)
	_ui_root.add_child(_map_btn)


func _make_styled_label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_shadow_color", Color(PAPER, 0.9))
	lb.add_theme_constant_override("shadow_offset_x", 2)
	lb.add_theme_constant_override("shadow_offset_y", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _on_map_button() -> void:
	_map_enabled = not _map_enabled
	_map_btn.text = "Map off" if _map_enabled else "Map on"
	if _map_module != null and is_instance_valid(_map_module):
		_map_module.visible = _map_enabled


func _layout_ui(rects: Array, w: float, h: float) -> void:
	_hint_label.position = Vector2(14.0, h - 34.0)
	_title_label.position = Vector2(14.0, h - 62.0)
	_map_btn.visible = _is_2x2
	var ms := _map_btn.get_minimum_size()
	_map_btn.position = Vector2(w - ms.x - 14.0, h - ms.y - 12.0)
	# keep the badges inside their panes
	for b in _badges:
		var r: Rect2 = b["rect"]
		(b["panel"] as PanelContainer).position = r.position + Vector2(12.0, 10.0)


# =============================================================================
# intro card
# =============================================================================

func _build_intro() -> void:
	_intro_layer = CanvasLayer.new()
	_intro_layer.layer = 20
	add_child(_intro_layer)
	_intro = Control.new()
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro.mouse_filter = Control.MOUSE_FILTER_STOP
	_intro_layer.add_child(_intro)
	_intro.draw.connect(_draw_intro)


func _draw_intro() -> void:
	var s := _intro.size
	_intro.draw_rect(Rect2(Vector2.ZERO, s), PAPER)
	var font: Font = _intro.get_theme_default_font()
	if font == null:
		return
	var ts := int(clampf(s.x * 0.075, 34.0, 92.0))
	var ss := int(clampf(s.x * 0.026, 16.0, 30.0))
	var tw := font.get_string_size("The Paper Valley", HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	_intro.draw_string(font, Vector2((s.x - tw) * 0.5, s.y * 0.44), "The Paper Valley", HORIZONTAL_ALIGNMENT_LEFT, -1, ts, INK)
	var sub := "a hand-drawn sketchbook world on torn-out paper"
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	_intro.draw_string(font, Vector2((s.x - sw) * 0.5, s.y * 0.44 + ss * 1.7), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, INK_SOFT)
	var tap := "tap to step in"
	var pw := font.get_string_size(tap, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	_intro.draw_string(font, Vector2((s.x - pw) * 0.5, s.y * 0.70), tap, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, Color(INK, 0.55))


func _input(event: InputEvent) -> void:
	if _intro_done:
		return
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			_finish_intro()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			_finish_intro()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			_finish_intro()
			get_viewport().set_input_as_handled()


func _finish_intro() -> void:
	if _intro_done:
		return
	_intro_done = true
	if _intro_layer != null:
		_intro_layer.queue_free()
		_intro_layer = null


# =============================================================================
# per-frame
# =============================================================================

func _process(delta: float) -> void:
	_time += delta

	if not _intro_done:
		_intro_t += delta
		if _intro_t > 2.4:
			_finish_intro()
		elif _intro != null and is_instance_valid(_intro):
			_intro.queue_redraw()

	# Hero camera: a free orbit around a pivot on the ground sheet.
	#   yaw / pitch -> where it swings and tilts,  distance -> zoom,
	#   pan         -> pivot nudged across the valley with a right-drag or two
	#                  fingers.
	_hero_yaw = lerp_angle(_hero_yaw, _hero_yaw_target, 1.0 - exp(-9.0 * delta))
	_hero_pitch = lerpf(_hero_pitch, _hero_pitch_target, 1.0 - exp(-9.0 * delta))
	_hero_dist = lerpf(_hero_dist, _hero_dist_target, 1.0 - exp(-9.0 * delta))
	_hero_pan_target.x = clampf(_hero_pan_target.x, PAN_MIN, PAN_MAX)
	_hero_pan_target.y = clampf(_hero_pan_target.y, PAN_MIN, PAN_MAX)
	_hero_pan = _hero_pan.lerp(_hero_pan_target, 1.0 - exp(-9.0 * delta))
	var piv := Vector3(HERO_PIVOT.x + _hero_pan.x, HERO_PIVOT.y, HERO_PIVOT.z + _hero_pan.y)
	# Orbit basis built by hand (not rig.rotation) so yaw is applied around
	# world Y and pitch around the camera's own right axis.
	var hy := _hero_yaw                       # radians (kept as delivered by drag)
	var hp := deg_to_rad(_hero_pitch)         # degrees
	# Negative pitch looks DOWN: lift the camera above the pivot. (This matches
	# the old rig rotation of -20 degrees about X, which put the lens at +Y.)
	var cam_dir := Vector3(sin(hy) * cos(hp), -sin(hp), cos(hy) * cos(hp))
	var hero_eye := piv + cam_dir * _hero_dist
	# never let the lens drift outside the ring of drawn hills (radius 48)
	var flat := Vector2(hero_eye.x, hero_eye.z)
	if flat.length() > EYE_RADIUS_MAX:
		flat = flat.normalized() * EYE_RADIUS_MAX
		hero_eye.x = flat.x
		hero_eye.z = flat.y
	hero_eye.y = maxf(hero_eye.y, 1.2)
	_aim(_hero_rig, _cam_hero, hero_eye, piv)

	# Close-ups: shadow the walker at a fixed distance and radius, then filter
	# the eye position a couple of times per second so the shot drifts instead
	# of jittering when gait sway or a passing walker nudges the target.
	if _walkers.size() >= 4:
		var mara: Node3D = _walkers[0]
		var tomas: Node3D = _walkers[1]
		var pip: Node3D = _walkers[2]
		var cat: Node3D = _walkers[3]
		# frame the drawings themselves: the canvases have transparent margins
		var pip_c: Vector3 = pip.call("sheet_anchor")
		var cat_c: Vector3 = cat.call("sheet_anchor")
		var pip_mid: Vector3 = (pip_c + cat_c) * 0.5
		var pip_pick := _pick_closeup_eye(pip_mid, _pip_dist, PIP_EYE_H, [mara, tomas], _pip_cam_state, _pip_cone)
		var pip_eye_target: Vector3 = pip_pick[0]
		_pip_cam_state = { "slot": pip_pick[1], "dir": pip_pick[2] }
		_pip_eye = _damp3(_pip_eye, pip_eye_target, 2.6, delta)
		_pip_look = _damp3(_pip_look, pip_mid, 4.5, delta)
		_aim(_pip_rig, _cam_pip, _pip_eye, _pip_look)

		# Tomas' lane (only shown in the 2x2 layout)
		var tomas_c: Vector3 = tomas.call("sheet_anchor")
		var tomas_pick := _pick_closeup_eye(tomas_c, _tomas_dist, TOMAS_EYE_H, [mara, pip, cat], _tomas_cam_state, _tomas_cone)
		var tomas_eye_target: Vector3 = tomas_pick[0]
		_tomas_cam_state = { "slot": tomas_pick[1], "dir": tomas_pick[2] }
		_tomas_eye = _damp3(_tomas_eye, tomas_eye_target, 2.6, delta)
		_tomas_look = _damp3(_tomas_look, tomas_c, 4.5, delta)
		_aim(_tomas_rig, _cam_tomas, _tomas_eye, _tomas_look)

	# walkers: step along the path, then face the hero camera
	for w in _walkers:
		w.advance(delta)
	var hero_cam_pos: Vector3 = _cam_hero.global_position
	for w in _walkers:
		w.set_camera_position(hero_cam_pos)

	# clouds drift and bob; the sun breathes gently; panorama turns slowly
	for c in _clouds:
		var drift: float = c.get_meta("drift")
		var phase: float = c.get_meta("phase")
		var base_y: float = c.get_meta("base_y")
		var x: float = c.position.x + drift * delta
		if x > 46.0:
			x = -46.0
		c.position = Vector3(x, base_y + 0.35 * sin(_time * 0.25 + phase), c.position.z)
	if _sun != null:
		_sun.position.y = 17.0 + 0.25 * sin(_time * 0.3)
		(_sun.get_meta("sprite") as Sprite3D).rotation.z = 0.10 * sin(_time * 0.32)
	if _pano != null:
		_pano.rotation.y = _time * 0.004



func _orbit(dx: float, dy: float) -> void:
	## Turntable style: horizontal drag swings around the valley, dragging up
	## lifts the camera towards a high look-down (more negative pitch), dragging
	## down drops it to a low view across the paper hills.
	_hero_yaw_target -= dx * 0.006
	_hero_pitch_target = clampf(_hero_pitch_target + dy * 0.0045, PITCH_MIN, PITCH_MAX)


func _pan_view(dx: float, dy: float) -> void:
	## Slide the pivot across the ground sheet so the paper follows the drag:
	## one pixel of drag moves the ground by the same number of screen pixels
	## at any zoom level (metres per pixel scale with the camera distance).
	var m_per_px := 2.0 * tan(deg_to_rad(_cam_hero.fov) * 0.5) * _hero_dist / maxf(_hero_view_h, 64.0)
	var hy := _hero_yaw
	var fwd := Vector3(-sin(hy), 0.0, -cos(hy))   # where the camera looks
	var right := Vector3(cos(hy), 0.0, -sin(hy))
	# dragging up-screen runs along the ground, foreshortened by the tilt
	var fwd_scale := 1.0 / maxf(sin(deg_to_rad(absf(_hero_pitch))), 0.35)
	var move := right * -dx * m_per_px + fwd * dy * m_per_px * fwd_scale
	_hero_pan_target += Vector2(move.x, move.z)


func _zoom_view(factor: float) -> void:
	_hero_dist_target = clampf(_hero_dist_target / factor, ZOOM_MIN, ZOOM_MAX)


func _reset_view() -> void:
	_hero_yaw_target = 0.0
	_hero_pitch_target = HERO_PITCH
	_hero_dist_target = _hero_dist_home
	_hero_pan_target = Vector2.ZERO


func _try_double_tap(pos: Vector2) -> bool:
	var t := Time.get_ticks_msec()
	var ok := t - _last_tap_ms < DOUBLE_TAP_MS and pos.distance_to(_last_tap_pos) < DOUBLE_TAP_DIST
	if ok:
		_last_tap_ms = -100000
		return true
	_last_tap_ms = t
	_last_tap_pos = pos
	return false


func _unhandled_input(event: InputEvent) -> void:
	# --- mouse ---
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return   # synthetic mouse events mirroring touches; handled below
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_left = mb.pressed and _touches.is_empty()
			if _mouse_left and _try_double_tap(mb.position):
				_reset_view()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_view(1.10)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_view(1.0 / 1.10)
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return   # synthetic mouse events mirroring touches; handled below
		if _touches.size() > 0:
			return   # touch is handled by the touch branch below
		var mask := mm.button_mask
		if (mask & MOUSE_BUTTON_MASK_RIGHT) != 0 or (mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
			_pan_view(mm.relative.x, mm.relative.y)
		elif (mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if mm.shift_pressed:
				_pan_view(mm.relative.x, mm.relative.y)
			else:
				_orbit(mm.relative.x, mm.relative.y)
		return
	# --- touch ---
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1 and _try_double_tap(st.position):
				_reset_view()
			if _touches.size() == 2:
				var kk := _touches.keys()
				_pinch_span = (_touches[kk[0]] as Vector2).distance_to(_touches[kk[1]])
				_pinch_centre = ((_touches[kk[0]] as Vector2) + (_touches[kk[1]] as Vector2)) * 0.5
		else:
			_touches.erase(st.index)
			if _touches.size() < 2:
				_pinch_span = 0.0
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			# two fingers: pinch zooms, dragging both pans
			var kk := _touches.keys()
			var a: Vector2 = _touches[kk[0]]
			var b: Vector2 = _touches[kk[1]]
			var span := a.distance_to(b)
			var centre := (a + b) * 0.5
			if _pinch_span > 1.0 and span > 1.0:
				_zoom_view(span / _pinch_span)
				_pan_view(centre.x - _pinch_centre.x, centre.y - _pinch_centre.y)
			_pinch_span = span
			_pinch_centre = centre
		else:
			_orbit(sd.relative.x, sd.relative.y)
		return
	# --- keyboard ---
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_TAB:
				if _is_2x2:
					_on_map_button()
			KEY_R:
				_reset_view()
			KEY_LEFT, KEY_A:
				_orbit(-40.0, 0.0)
			KEY_RIGHT, KEY_D:
				_orbit(40.0, 0.0)
			KEY_UP, KEY_W:
				_orbit(0.0, -400.0)
			KEY_DOWN, KEY_S:
				_orbit(0.0, 400.0)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_zoom_view(1.12)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_zoom_view(1.0 / 1.12)
			KEY_Q:
				_pan_view(40.0, 0.0)
			KEY_E:
				_pan_view(-40.0, 0.0)
