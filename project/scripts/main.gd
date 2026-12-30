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
var _hero_dist := 27.0
var _hero_dist_target := 27.0
var _pip_dist := 8.0
var _tomas_dist := 9.0
var _pip_pivot := Vector3.INF
var _tomas_pivot := Vector3.INF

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
	pano_mat.uv1_scale = Vector3(1.0, 2.0, 1.0)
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


func _place_closeup(rig: Node3D, cam: Camera3D, target: Vector3, dist: float, eye_height: float, look_height: float, occluders: Array) -> void:
	## Puts a close-up rig on (or just beside) the valley path near `target`,
	## backs the camera off about `dist` metres along the corridor and aims it at
	## the walker. The corridor is free of scenery, so no paper tree can blot the
	## shot; among the candidate spots, the one that keeps the other walkers
	## furthest from the sight line wins, with a nudge towards last frame's spot
	## so the shot stays steady.
	var t0 := _nearest_path_t(target)
	var prev_eye: Vector3 = rig.get_meta("eye", Vector3.INF)
	var goal := Vector3(target.x, eye_height, target.z)
	var look := Vector3(target.x, look_height, target.z)
	var best_eye := goal + Vector3(0.0, 0.0, dist)
	var best_score := -INF
	for dir in [1.0, -1.0]:
		var m := _march_path(t0, dir, dist)
		var p := PathUtils.at(m.x)
		var tg := PathUtils.tangent(m.x)
		var nrm := Vector2(-tg.y, tg.x)
		for lat in [0.0, 1.7, -1.7, 3.2, -3.2]:
			var q: Vector2 = p + nrm * float(lat)
			var eye := Vector3(q.x, eye_height, q.y)
			var score: float = (m.y - dist) * 0.5 - absf(float(lat)) * 0.06
			if prev_eye != Vector3.INF:
				score -= eye.distance_to(prev_eye) * 0.09
			for ov in occluders:
				var o: Node3D = ov
				var hw: float = o.get("sheet_half_width")
				score = minf(score, _sight_clearance(eye, goal, o.position, hw))
			if score > best_score:
				best_score = score
				best_eye = eye
	rig.set_meta("eye", best_eye)
	rig.position = best_eye
	rig.look_at(look, Vector3.UP)
	cam.position = Vector3.ZERO


func _sight_clearance(eye: Vector3, goal: Vector3, other: Vector3, half_width: float) -> float:
	## Horizontal clearance (m) between another walker's sheet and the line of
	## sight from the camera to its subject. Negative means it is in the way.
	var a := Vector2(eye.x, eye.z)
	var b := Vector2(goal.x, goal.z)
	var p := Vector2(other.x, other.z)
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-4:
		return p.distance_to(a) - half_width
	var u := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * u) - half_width


func _march_path(t0: float, dir: float, dist: float) -> Vector2:
	## Walks along the path from t0 in `dir`, stopping after `dist` metres of arc.
	## Returns (t reached, metres actually covered).
	var t := t0
	var acc := 0.0
	var prev := PathUtils.at(t)
	var step := 0.0015 * dir
	while acc < dist:
		var nt := t + step
		if nt < PathUtils.T_MIN or nt > PathUtils.T_MAX:
			break
		var q := PathUtils.at(nt)
		acc += Vector2(q.x - prev.x, q.y - prev.y).length()
		prev = q
		t = nt
	return Vector2(t, acc)


func _nearest_path_t(target: Vector3) -> float:
	var best := 0.5
	var best_d := INF
	var steps := 120
	for i in steps + 1:
		var t := float(i) / float(steps)
		var q := PathUtils.at(t)
		var dd := Vector2(q.x - target.x, q.y - target.z).length_squared()
		if dd < best_d:
			best_d = dd
			best = t
	return best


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
	_layout_key = key
	_is_2x2 = two_by_two

	_clear_views()

	# 1) THE VALLEY — the main 3D view
	_add_3d_view(rects[0], _cam_hero, "hero", "The Valley")
	# 2) PIP & THE CAT — close-up that follows them
	_add_3d_view(rects[1], _cam_pip, "pip", "Pip & the cat")
	# 3) THE MAP — the path drawn on the paper ground (pure 2D)
	_add_map_view(rects[2], "The Map")
	if two_by_two:
		# 4) TOMAS' LANE — a second close-up, only in the 2x2 layout
		_add_3d_view(rects[3], _cam_tomas, "tomas", "Tomas' lane")

	# camera framing for this layout's aspect ratios. The orbit camera is kept
	# inside the ring of drawn hills (radius 48) so it never leaves the world.
	var a0: float = rects[0].size.x / rects[0].size.y
	_hero_dist = clampf(_dist_for_extent(HERO_EXTENT, _cam_hero.fov, a0, 22.0), 14.0, 44.0)
	_hero_dist_target = _hero_dist
	var a1: float = rects[1].size.x / rects[1].size.y
	_pip_dist = clampf(_dist_for_extent(PIP_EXTENT, _cam_pip.fov, a1, 6.0), 7.0, 15.0)
	if two_by_two:
		var a3: float = rects[3].size.x / rects[3].size.y
		_tomas_dist = clampf(_dist_for_extent(TOMAS_EXTENT, _cam_tomas.fov, a3, 6.0), 7.0, 15.0)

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
	layer.layer = 1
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

	_hint_label = _make_styled_label("drag to look around  ·  scroll to zoom", 19, Color(INK_SOFT, 0.90))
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
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			_finish_intro()
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			_finish_intro()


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

	# hero camera: orbit rig, smoothed
	_hero_yaw = lerp_angle(_hero_yaw, _hero_yaw_target, 1.0 - exp(-8.0 * delta))
	_hero_dist = lerpf(_hero_dist, _hero_dist_target, 1.0 - exp(-8.0 * delta))
	_hero_rig.position = HERO_PIVOT
	_hero_rig.rotation = Vector3(deg_to_rad(HERO_PITCH), _hero_yaw, 0.0)
	_cam_hero.position = Vector3(0.0, 0.0, _hero_dist)

	# Close-ups: the camera trails the walker along the path and looks straight
	# at them. The corridor just behind the path is kept free of scenery, so a
	# close-up that sits on the path is never blocked by a paper tree.
	if _walkers.size() >= 4:
		var mara: Node3D = _walkers[0]
		var tomas: Node3D = _walkers[1]
		var pip: Node3D = _walkers[2]
		var cat: Node3D = _walkers[3]
		# Frame the drawings themselves: the canvases have transparent margins.
		var pip_c: Vector3 = pip.call("sheet_anchor")
		var cat_c: Vector3 = cat.call("sheet_anchor")
		var mid: Vector3 = (pip_c + cat_c) * 0.5
		_pip_pivot = mid if _pip_pivot == Vector3.INF else _pip_pivot.lerp(mid, 1.0 - exp(-3.5 * delta))
		_place_closeup(_pip_rig, _cam_pip, _pip_pivot, _pip_dist, 4.0, 1.6, [mara, tomas])

		# Tomas' lane (only shown in the 2x2 layout)
		var tomas_c: Vector3 = tomas.call("sheet_anchor")
		_tomas_pivot = tomas_c if _tomas_pivot == Vector3.INF else _tomas_pivot.lerp(tomas_c, 1.0 - exp(-3.5 * delta))
		_place_closeup(_tomas_rig, _cam_tomas, _tomas_pivot, _tomas_dist, 4.4, 2.1, [mara, pip, cat])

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


func _unhandled_input(event: InputEvent) -> void:
	# drag the valley view around, scroll to zoom, Tab toggles the map in 2x2
	if event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
		_hero_yaw_target -= (event as InputEventMouseMotion).relative.x * 0.006
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_hero_dist_target = clampf(_hero_dist_target * 0.92, 14.0, 44.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_hero_dist_target = clampf(_hero_dist_target * 1.08, 14.0, 44.0)
	elif event is InputEventScreenDrag:
		_hero_yaw_target -= (event as InputEventScreenDrag).relative.x * 0.006
	elif event is InputEventMagnifyGesture:
		_hero_dist_target = clampf(_hero_dist_target / (event as InputEventMagnifyGesture).factor, 14.0, 44.0)
	elif event is InputEventPanGesture:
		_hero_dist_target = clampf(_hero_dist_target * (1.0 + (event as InputEventPanGesture).delta.y * 0.02), 14.0, 44.0)
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and k.keycode == KEY_TAB and _is_2x2:
			_on_map_button()
