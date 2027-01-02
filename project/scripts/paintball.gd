extends Node
## TRENCH PAINT — a hand-drawn WW1 paintball gallery.
##
## Everything is torn-paper cut-outs: the ground is one big sketchbook sheet
## with the trench, duckboards and shell craters drawn in, the props are
## paper-scrap sprites standing on it, and the sky is paper with a drawn ridge
## panorama wrapped round the field.
##
## Controls
##   WASD / arrows : walk (along the trench, out over the duckboards)
##   drag / mouse  : look around
##   tap / click   : fire the paint marker at that spot (SPACE fires at the crosshair)
##   R : reset   ·   Tab / 1-5 : paint colour   ·   V : camera view
##
## The screenshot harness (res://screenshot.gd) calls `_finish_intro()`,
## `_debug_look()` and `_debug_fire()` to drive the game unattended.

const WORLD_SIZE := 80.0
const PAPER := Color("f4ecd9")
const PAPER_LIGHT := Color("f8f1e1")
const INK := Color("3e3226")
const INK_SOFT := Color("6a5a45")

const GROUND_TEX := "res://assets/textures/trench_ground.png"
const PANO_TEX := "res://assets/textures/war_panorama.png"
const SKY_SHADER := "res://shaders/sky_paper.gdshader"

# --- the gun card (a torn paper cut-out held up in the lower right) ----------
const GUN_Z := 0.72            # metres in front of the eye
const GUN_TEX_W := 512.0
const GUN_TEX_H := 322.0
const GUN_TIP_PX := Vector2(12.0, 132.0)   # the barrel's tip in fp_gun.png

# --- paintballs --------------------------------------------------------------
const EYE_H := 1.55
const EYE_CROUCH := 0.98
const EYE_DUCK := 0.15        # duckboards sit a touch proud of the paper
const BALL_SPEED := 36.0
const BALL_GRAVITY := 4.5
const MAX_RANGE := 70.0
const FIRE_COOLDOWN := 0.22
const SPLAT_MAX := 140
const BALL_MAX := 20

# --- movement ----------------------------------------------------------------
const WALK_SPEED := 4.4
const WALK_LIMIT := 36.0
const WALK_RADIUS := 0.36

const TOUCH_UI := true         # on-screen stick + buttons (to try it on desktop set this true)
const STICK_RADIUS := 62.0
const STICK_MARGIN := 96.0     # px from the left edge to the stick's centre
# [label, action] — sized/placed in _place_touch_buttons()
const TOUCH_BUTTONS := [["FIRE", "fire"], ["CROUCH", "crouch"], ["PAINT", "paint"], ["VIEW", "view"]]

const PAINTS := [
	["RED", Color("c8372d")],
	["BLUE", Color("2f5d9e")],
	["YELLOW", Color("e2aa2c")],
	["GREEN", Color("3f7f3a")],
	["VIOLET", Color("7a3f8f")],
]

# --- the trench line: sandbag walls ------------------------------------------
# [x0, x1, z, height]
#   z = 9.8  : the front parapet (gaps: the duckboard track at |x| < 1.45 and
#              the two dugout bunkers at x = +-17.2)
#   z = 14.5 : the continuous rear parapet
#   z = -2.0 : a small redoubt out on the right of the field
const WALLS := [
	[-26.0, -19.05, 9.8, 1.60],
	[-15.35, -1.45, 9.8, 1.60],
	[1.45, 15.35, 9.8, 1.60],
	[19.05, 26.0, 9.8, 1.60],
	[-26.0, 26.0, 14.5, 1.45],
	[6.6, 11.2, -2.0, 1.45],
]
# In prop_sandbags.png the drawn bags fill the middle ~56% of the paper sheet
# (a blank torn margin above and below), so each card is dropped by this
# fraction of its height to make the bags sit right on the ground.
const BAG_FOOT := 0.225
const WALL_HALF_T := 0.32      # half thickness of a sandbag row for walking
const PARAPET_BERM := 1.55     # the firing step: keep this far back from the parapet

const TRENCH_FRONT_Z := 9.8
const TRENCH_REAR_Z := 14.5
const TRENCH_GAP_HALF := 1.45  # the duckboard track breaks the parapet here
const TRENCH_MIN_X := -26.0
const TRENCH_MAX_X := 26.0
const START_POS := Vector2(3.4, 12.4)

# dugout bunkers: [x, z, height]  (each fills the gap it stands in)
const BUNKERS := [
	[-17.2, 9.76, 2.45],
	[17.2, 9.76, 2.45],
]
const BUNKER_HALF_W := 1.85
const DUGOUT_HIDE_X := 2.3      # within this of a dugout's centre + crouched = hidden
const DUGOUT_HIDE_Z := 2.4

# --- targets ------------------------------------------------------------------
# [kind, x, z]   kind: "board" (bullseye easel), "can" (tin-can stack on a
# stump), "dummy" (soldier cut-out on a stake)
const TARGETS := [
	["board", -6.0, -5.5],
	["board", 6.0, -6.5],
	["board", -14.0, -2.5],
	["board", 17.5, -10.0],
	["board", -18.5, -11.0],
	["board", 9.5, -23.0],
	["board", -3.5, -22.0],
	["board", 26.0, 2.0],
	["board", -26.0, 1.0],
	["can", -5.0, -2.5],
	["can", 5.0, -3.5],
	["can", 9.0, 8.0],
	["can", 12.5, 8.0],
	["can", -9.5, 8.6],
	["can", 6.5, -14.5],
	["can", -7.5, -13.5],
	["dummy", 3.0, -9.5],
	["dummy", -8.5, -10.5],
	["dummy", 22.0, -6.0],
	["dummy", -22.0, -10.0],
	["dummy", 0.5, -17.0],
	["dummy", -13.0, -24.0],
	["dummy", 17.0, -27.0],
]
const TARGET_SPECS := {
	# height (m), sprite aspect half width, hit shape, points
	"board": {"h": 1.95, "shape": "circle", "c_y": 1.19, "c_r": 0.46, "block_w": 0.55, "points": 100},
	"can": {"h": 1.30, "shape": "rect", "y0": 0.38, "y1": 1.28, "half_w": 0.36, "block_w": 0.34, "points": 250},
	"dummy": {"h": 1.85, "shape": "rect", "y0": 0.15, "y1": 1.72, "half_w": 0.34, "block_w": 0.30, "points": 200},
}

# --- trees, bushes, crates, wire ----------------------------------------------
const TREES := [
	["prop_tree_bare", 7.0, -16.0, -3.0],
	["prop_tree_bare", 6.0, -12.0, -18.0],
	["prop_tree_bare", 7.5, 15.0, -4.0],
	["prop_tree_bare", 6.2, 11.0, -20.0],
	["prop_tree_bare", 6.8, -27.0, -14.0],
	["prop_tree_bare", 7.0, 27.0, -16.0],
	["prop_tree_bare", 6.5, -31.0, -28.0],
	["prop_tree_bare", 7.2, 31.0, -30.0],
	["prop_tree_bare", 5.8, -5.0, -28.0],
	["prop_tree_bare", 6.4, 8.0, -32.0],
	["prop_tree_bare", 6.0, -34.0, 2.0],
	["prop_tree_bare", 6.6, 34.0, 0.0],
	["prop_tree_bare", 7.0, -24.0, 24.0],
	["prop_tree_bare", 6.4, 25.0, 25.0],
	["prop_tree_bare", 6.0, -8.0, 30.0],
	["prop_tree_bare", 6.8, 9.0, 31.0],
]
const LINE_TREES := 15

const BUSHES := [
	["prop_bush", 1.7, -6.6, 9.2],
	["prop_bush", 1.6, 6.6, 9.2],
	["prop_bush", 1.8, -23.0, 10.4],
	["prop_bush", 1.6, 23.0, 10.4],
	["prop_bush", 1.5, -14.5, 16.6],
	["prop_bush", 1.6, 14.5, 16.6],
	["prop_bush", 1.8, -11.0, -10.0],
	["prop_bush", 1.6, 2.0, -13.0],
	["prop_bush", 1.7, 18.0, -22.0],
	["prop_bush", 1.5, -20.0, -20.0],
	["prop_bush", 1.8, -29.0, -6.0],
	["prop_bush", 1.6, 29.0, -8.0],
	["prop_bush", 1.7, -4.0, 24.0],
	["prop_bush", 1.5, 16.0, 21.0],
	["prop_bush", 1.6, -18.0, 26.0],
	["prop_bush", 1.7, 4.0, -30.0],
]

# [texture, height, x, z] — crates on the duckboards and out on the field
const CRATES := [
	["prop_crate", 0.86, -3.2, 13.3],
	["prop_crate", 0.74, -3.25, 12.7],
	["prop_crate", 0.86, 4.6, 13.3],
	["prop_crate", 0.80, 8.6, 13.3],
	["prop_crate", 0.84, -11.0, 13.3],
	["prop_crate", 0.84, 22.5, 13.3],
	["prop_crate", 0.85, -10.6, -6.0],
	["prop_crate", 0.85, 3.2, -19.5],
	["prop_crate", 0.85, -18.0, -16.0],
	["prop_crate", 0.88, 15.0, 17.5],
]

# barbed wire runs: [x0, z0, x1, z1] — drawn as panels, blocks walking
const WIRE := [
	[-16.0, 5.5, -6.6, 5.5],
	[6.6, 5.5, 16.0, 5.5],
	[-20.0, -8.0, -9.4, -8.0],
	[9.4, -8.0, 20.0, -8.0],
	[-22.0, -17.0, -22.0, -25.0],
	[22.0, -17.0, 22.0, -25.0],
]

# sky cut-outs behind the trench: [x, y, z, height, drift, phase]
const CLOUDS := [
	[-34.0, 25.0, -50.0, 7.0, 0.50, 0.0],
	[-6.0, 29.0, -53.0, 6.0, 0.22, 1.7],
	[22.0, 27.0, -51.0, 6.5, 0.15, 3.1],
	[46.0, 24.0, -50.0, 6.0, 0.30, 4.4],
	[-18.0, 28.0, 52.0, 6.4, 0.20, 5.5],
	[30.0, 30.0, 51.0, 6.0, 0.18, 2.4],
]

# =============================================================================
# state
# =============================================================================

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _tex_cache := {}
var _splat_tex: Array = []
var _targets: Array = []
var _blockers: Array = []       # [x0, z0, x1, z1]
var _walls: Array = []          # [x0, z0, x1, z1, height] — cards paintballs splat on
var _clouds: Array = []
var _splats: Array = []
var _balls: Array = []
var _fx_nodes: Array = []
var _muzzle := Vector3.ZERO

# player
var _yaw := 0.0                 # radians, 0 looks down -Z (out over the field)
var _yaw_target := 0.0
var _yaw_goal := 0.0
var _pitch := 0.02              # radians, + looks up
var _pitch_target := 0.02
var _pitch_goal := 0.02
var _walk_pos := Vector2(3.4, 12.4)   # x, z on the ground sheet
var _move_x := 0.0
var _move_z := 0.0
var _step_phase := 0.0
var _step_dip := 0.0
var _eye_y := EYE_H

# gun
var _gun_root: Node3D
var _gun_sprite: Sprite3D
var _gun_pix := 0.0022
var _recoil := 0.0
var _cooldown := 0.0

# rules
var _shots := 0
var _hits := 0
var _score := 0
var _paint_idx := 0
var _streak := 0
var _found := {}

# input
var _view_mode := 0             # 0 first person, 1 over the shoulder
var _crouch := false
var _in_dugout := false
var _auto_fire := false         # touch FIRE button: paintball gun fires (and auto-repeats)

# touch controls
var _drag_id := -2              # pointer steering the view (-2 = none, -1 = mouse, >= 0 = touch)
var _drag_accum := 0.0          # how far that pointer moved (a small release = a tap = fire)
var _press_pos := Vector2.ZERO
var _press_ms := 0
var _stick_id := -2             # pointer holding the on-screen stick
var _stick_r := STICK_RADIUS    # on-screen stick radius, scaled to the view
var _stick_base := Vector2(96.0, 500.0)
var _stick_vec := Vector2.ZERO  # -1..1 in screen axes: x = right, y = down (so -y is forward)
var _ui_buttons := {}           # action -> Button
var _ui_btn_layer: CanvasLayer
var _ui_btn_root: Control
var _reload_btn: Button

# camera + view
var _cam_hero: Camera3D
var _cam_alt: Camera3D
var _subvp: SubViewport
var _view_tex: TextureRect
var _world_holder: Node3D

# ui
var _ui_layer: CanvasLayer
var _ui_root: Control
var _hud: Control
var _strip: TextureRect
var _score_lb: Label
var _shot_lb: Label
var _paint_lb: Label
var _found_lb: Label
var _cover_lb: Label
var _hint_lb: Label
var _title_lb: Label
var _toast_lb: Label
var _build_lb: Label
var _touch_ui := false
var _toast_t := 0.0
var _hint_t := 6.0
var _last_ui_size := Vector2.ZERO

var _intro_layer: CanvasLayer
var _intro: Control
var _intro_t := 0.0
var _intro_done := false
var _auto_intro := true

# debug drives (screenshot harness)
var _debug_yaw := NAN
var _debug_pitch := NAN
var _debug_pos := Vector2(NAN, NAN)
var _debug_fire_at := -1.0
var _debug_fire_t := 0.0
var _debug_verbose := false
var _debug_fire_target := Vector3.ZERO
var _debug_fire_count := 0
var _debug_fire_interval := 0.5


# =============================================================================
# setup
# =============================================================================

func _ready() -> void:
	_rng.seed = 1918
	# Touches arrive as real touch events (and, with the engine's default
	# emulation, as mouse events too — those drive the on-screen buttons via
	# the GUI, while the game's look/fire code skips them: see _input()).
	for n in ["splat_a", "splat_b", "splat_c", "splat_dot"]:
		_splat_tex.append(load("res://assets/sprites/%s.png" % n))
	_build_camera()
	_build_environment()
	_build_world()
	_build_targets()
	_build_ui()
	_auto_intro = not ("--nointro" in OS.get_cmdline_user_args())
	_build_intro()
	if not _auto_intro:
		_finish_intro()
	get_viewport().size_changed.connect(_on_resized)
	_sync_viewport()
	_layout_ui()
	if OS.get_meta("trench_paint_reload", false) or _web_take_reload_flag():
		OS.set_meta("trench_paint_reload", false)
		_toast("reloaded · build " + _build_version())


func _tex(tex_name: String) -> Texture2D:
	if not _tex_cache.has(tex_name):
		_tex_cache[tex_name] = load("res://assets/sprites/%s.png" % tex_name)
	return _tex_cache[tex_name]


func _build_version() -> String:
	## Short build stamp: game version + the commit it was exported from.
	var v := str(ProjectSettings.get_setting("application/config/version", "0"))
	var stamp := "v%s" % v
	if FileAccess.file_exists("res://BUILD"):
		stamp += " · " + FileAccess.get_file_as_string("res://BUILD").strip_edges().left(7)
	return stamp


func _web_take_reload_flag() -> bool:
	## True once after a page reload triggered by the RELOAD button: the flag
	## rides in sessionStorage because a web reload starts a fresh process.
	if not OS.has_feature("web"):
		return false
	var v: Variant = JavaScriptBridge.eval("(function(){try{var f=sessionStorage.getItem('tp_reload');sessionStorage.removeItem('tp_reload');return f?1:0;}catch(e){return 0;}})()", true)
	return str(v) == "1" or (v is float and float(v) > 0.5)


func _force_reload() -> void:
	## Reload the page (also busts the HTTP cache), so a stale downloaded build
	## is replaced by the freshly deployed one.
	var stamp := str(roundi(Time.get_unix_time_from_system()))
	OS.set_meta("trench_paint_reload", true)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{sessionStorage.setItem('tp_reload','1');}catch(e){} location.replace(location.pathname + '?v=%s');" % stamp)
	else:
		get_tree().reload_current_scene()


func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER)
	sky_mat.set_shader_parameter("paper_light", Color("efe6d2"))
	sky_mat.set_shader_parameter("paper_warm", Color("ded2b8"))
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
	env.fog_light_color = Color("e6dbc2")
	env.fog_depth_begin = 38.0
	env.fog_depth_end = 115.0
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	_subvp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -30.0, 0.0)
	sun.light_color = Color("fff3dc")
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	_subvp.add_child(sun)


func _make_paper_sprite(tex: Texture2D, long_side: float, pos: Vector3, billboard: bool) -> Node3D:
	## `long_side` is the world size of the texture's longer edge (for a
	## portrait drawing that is its height, for a landscape one its width).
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
	sp.pixel_size = long_side / maxf(tex.get_size().x, float(tex.get_size().y))
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(sp)
	root.set_meta("sprite", sp)
	return root


func _build_world() -> void:
	_world_holder = Node3D.new()
	_world_holder.name = "World"
	_subvp.add_child(_world_holder)

	# hand-drawn ridge panorama wrapped round the field
	var pano := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 54.0
	cyl.bottom_radius = 54.0
	cyl.height = 15.0
	cyl.radial_segments = 72
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	pano.mesh = cyl
	pano.position = Vector3(0.0, 6.2, 0.0)
	var pano_mat := StandardMaterial3D.new()
	pano_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pano_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pano_mat.albedo_texture = load(PANO_TEX)
	pano_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pano_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# CylinderMesh side UVs span v in [0, 0.5]: scale v by 2 to wrap once.
	pano_mat.uv1_scale = Vector3(1.0, 2.0, 1.0)
	# Transparent sheets sort by node origin distance: draw the sky sheet first.
	pano_mat.render_priority = -8
	pano.material_override = pano_mat
	pano.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_holder.add_child(pano)

	# the ground sheet (trench, craters, duckboards are drawn into it)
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
	_world_holder.add_child(ground)

	# a larger, darker sheet below so the world reads as a stack of paper
	var under := MeshInstance3D.new()
	var under_plane := PlaneMesh.new()
	under_plane.size = Vector2(WORLD_SIZE + 6.0, WORLD_SIZE + 6.0)
	under.mesh = under_plane
	var umat := StandardMaterial3D.new()
	umat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	umat.albedo_color = Color("cbbd9f")
	under.material_override = umat
	under.position = Vector3(0.0, -0.05, 0.0)
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_holder.add_child(under)

	# sky cut-outs
	for c in CLOUDS:
		var cl := _make_paper_sprite(_tex("prop_cloud"), c[3], Vector3(c[0], c[1], c[2]), false)
		(cl.get_meta("sprite") as Sprite3D).modulate = Color(1.0, 1.0, 1.0, 0.82)
		cl.set_meta("drift", c[4])
		cl.set_meta("phase", c[5])
		cl.set_meta("base_y", c[1])
		_world_holder.add_child(cl)
		_clouds.append(cl)
	_world_holder.add_child(_make_paper_sprite(_tex("prop_sun"), 6.0, Vector3(-20.0, 30.0, -50.0), false))

	# sandbag walls
	for w in WALLS:
		_add_wall(w[0], w[1], w[2], w[3])
	# dugout bunkers
	for b in BUNKERS:
		var bk_tex := _tex("prop_bunker")
		var bk_w: float = float(b[2]) * float(bk_tex.get_size().x) / float(bk_tex.get_size().y)
		var bk := _make_paper_sprite(bk_tex, bk_w, Vector3(b[0], 0.0, b[1]), false)
		_world_holder.add_child(bk)
		_blockers.append([b[0] - BUNKER_HALF_W, b[1] - 0.30, b[0] + BUNKER_HALF_W, b[1] + 0.45])
		_walls.append([b[0] - BUNKER_HALF_W, b[1] - 0.10, b[0] + BUNKER_HALF_W, b[1] + 0.10, float(b[2]) * 0.8])
	# trees (near ones block a little, the far ring does not), bushes, crates
	for t in TREES:
		_world_holder.add_child(_make_paper_sprite(_tex(t[0]), t[1], Vector3(t[2], 0.0, t[3]), true))
		_blockers.append([t[2] - 0.45, t[3] - 0.45, t[2] + 0.45, t[3] + 0.45])
	for i in LINE_TREES:
		var ang := (float(i) / float(LINE_TREES)) * TAU + 0.37
		var rad := 40.0 + fposmod(float(i) * 7.3, 5.0)
		_world_holder.add_child(_make_paper_sprite(_tex("prop_tree_bare"), 7.0 + fposmod(float(i) * 3.1, 2.6),
			Vector3(cos(ang) * rad, 0.0, sin(ang) * rad), false))
	for b in BUSHES:
		_world_holder.add_child(_make_paper_sprite(_tex(b[0]), b[1], Vector3(b[2], 0.0, b[3]), true))
	for c in CRATES:
		var on_duck := absf(c[3] - 12.35) < 1.9
		_world_holder.add_child(_make_paper_sprite(_tex(c[0]), c[1],
			Vector3(c[2], EYE_DUCK if on_duck else 0.0, c[3]), true))
		var hw: float = float(c[1]) * 0.42
		_blockers.append([c[2] - hw, c[3] - 0.30, c[2] + hw, c[3] + 0.30])
	for wv in WIRE:
		_add_wire(wv[0], wv[1], wv[2], wv[3])


func _add_wall(x0: float, x1: float, z: float, h: float) -> void:
	# sandbags.png is 511x232: at height h one tile is h * 511/232 = 2.20 * h wide.
	# Overlap the tiles and spread them so the row covers [x0, x1] exactly.
	var bag_tex := _tex("prop_sandbags")
	var w := h * float(bag_tex.get_size().x) / float(bag_tex.get_size().y)
	var span := x1 - x0
	var n := 1
	if span > w:
		n = int(ceil((span - w) / (w * 0.70))) + 1
	var spacing := 0.0
	if n > 1:
		spacing = (span - w) / float(n - 1)
	var sheet_h := w * float(bag_tex.get_size().y) / float(bag_tex.get_size().x)
	for i in n:
		var x := x0 + w * 0.5 + spacing * float(i)
		_world_holder.add_child(_make_paper_sprite(bag_tex, w,
			Vector3(x, -BAG_FOOT * sheet_h, z + fposmod(x * 0.37, 0.14) - 0.07), false))
	# the front parapet keeps the player back on its firing step so the
	# sandbag paper cards are never seen nose-to-paper
	var depth := PARAPET_BERM if absf(z - TRENCH_FRONT_Z) < 0.05 else WALL_HALF_T
	_blockers.append([x0, z - WALL_HALF_T, x1, z + depth])
	# paintballs splat against the drawn bags: a wall card as wide as the row
	_walls.append([x0, z - 0.12, x1, z + 0.12, h * 0.85])


func _add_wire(x0: float, z0: float, x1: float, z1: float) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var len := a.distance_to(b)
	var ang := atan2(b.y - a.y, b.x - a.x)
	# barbed_wire.png is 512x182: at height 0.95 one drawn panel is 2.67 m wide
	var wire_tex := _tex("prop_barbed_wire")
	var panel_w := 0.95 * float(wire_tex.get_size().x) / float(wire_tex.get_size().y)
	var n := int(maxf(1.0, round(len / (panel_w * 0.92))))
	for i in n:
		var u := (float(i) + 0.5) / float(n)
		var p := a.lerp(b, u)
		var panel := _make_paper_sprite(wire_tex, panel_w, Vector3(p.x, 0.0, p.y), false)
		panel.rotation.y = -ang
		_world_holder.add_child(panel)
	# the wire line blocks walking
	var pad := 0.30
	if absf(z1 - z0) < 0.05:
		_blockers.append([minf(x0, x1), z0 - pad, maxf(x0, x1), z0 + pad])
	else:
		_blockers.append([x0 - pad, minf(z0, z1), x0 + pad, maxf(z0, z1)])


# ----------------------------------------------------------------------------
# targets
# ----------------------------------------------------------------------------

func _build_targets() -> void:
	for t in TARGETS:
		var kind: String = t[0]
		var x: float = t[1]
		var z: float = t[2]
		var spec: Dictionary = TARGET_SPECS[kind]
		var h: float = spec["h"]
		var root := Node3D.new()
		root.position = Vector3(x, 0.0, z)
		# every target turns its drawn face towards the parapet
		var yaw := atan2(0.0 - x, 13.5 - z)
		root.rotation.y = yaw
		_world_holder.add_child(root)

		# pivot at the bottom edge so cans can tip over their side
		var face := Node3D.new()
		root.add_child(face)
		var tex := _tex("target_board" if kind == "board" else ("target_can" if kind == "can" else "target_dummy"))
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sp.centered = false
		sp.pixel_size = h / maxf(float(tex.get_size().y), 1.0)
		var half_w := h * float(tex.get_size().x) / float(tex.get_size().y) * 0.5
		if kind == "can":
			# tip around the bottom-right corner of the stump
			face.position = Vector3(half_w * 0.75, 0.0, 0.0)
			sp.offset = Vector2(-float(tex.get_size().x) * 0.5 - half_w * 0.75 / sp.pixel_size, 0.0)
		else:
			sp.offset = Vector2(-float(tex.get_size().x) * 0.5, 0.0)
		face.add_child(sp)

		var pivot_x := 0.0
		if kind == "can":
			pivot_x = half_w * 0.75
		var node := {
			"kind": kind,
			"key": "%s:%.0f:%.0f" % [kind, x, z],
			"pivot_x": pivot_x,
			"root": root,
			"face": face,
			"sprite": sp,
			"x": x,
			"z": z,
			"yaw": yaw,
			"shape": spec["shape"],
			"toppled": false,
			"tilt": 0.0,
			"tilt_v": 0.0,
			"tip_dir": 1.0,
			"half_w": float(spec.get("half_w", 0.0)),
			"c_y": float(spec.get("c_y", 0.0)),
			"c_r": float(spec.get("c_r", 0.0)),
			"y0": float(spec.get("y0", 0.0)),
			"y1": float(spec.get("y1", 0.0)),
			"points": int(spec["points"]),
		}
		_targets.append(node)
		var bw: float = spec["block_w"]
		_blockers.append([x - bw, z - bw, x + bw, z + bw])


func _hit_target(t: Dictionary, a: Vector3, b: Vector3) -> Dictionary:
	## Tests the segment a->b against a target's drawn face. Returns
	## {"pos": world hit point, "frac": fraction along a->b} or {}.
	if t["toppled"]:
		return {}
	var root: Node3D = t["root"]
	var yaw: float = t["yaw"]
	# the drawn face's centre sits pivot_x along the target's local +X
	var c := root.global_position + Vector3(cos(yaw), 0.0, -sin(yaw)) * float(t["pivot_x"])
	var n := Vector3(sin(yaw), 0.0, cos(yaw))
	var seg := b - a
	var seg_len := seg.length()
	if seg_len < 0.0001:
		return {}
	var dir := seg / seg_len
	var denom := dir.dot(n)
	if absf(denom) < 0.0001:
		return {}
	var th := (c - a).dot(n) / denom
	if th < 0.0 or th > seg_len:
		return {}
	var p := a + dir * th
	var off := p - c
	var lx := off.x * cos(yaw) - off.z * sin(yaw)
	if t["shape"] == "circle":
		var dy := p.y - float(t["c_y"])
		if lx * lx + dy * dy <= float(t["c_r"]) * float(t["c_r"]):
			return {"pos": p, "frac": th / seg_len}
	else:
		if absf(lx) <= float(t["half_w"]) and p.y >= float(t["y0"]) and p.y <= float(t["y1"]):
			return {"pos": p, "frac": th / seg_len}
	return {}


func _raycast_world(origin: Vector3, dir: Vector3) -> Dictionary:
	## First thing a ray meets: a target face, a wall, or the ground plane.
	return _world_trace(origin, origin + dir * MAX_RANGE)


func _world_trace(a: Vector3, b: Vector3) -> Dictionary:
	## First thing the segment a->b meets: a target face, the sandbag
	## parapet / dugout / wall cards, or the ground sheet.
	var best := {}
	var best_frac := 2.0
	for t in _targets:
		var hit := _hit_target(t, a, b)
		if hit.is_empty():
			continue
		var f: float = hit["frac"]
		if f < best_frac:
			best_frac = f
			best = {"kind": "target", "target": t, "pos": hit["pos"]}
	var seg := b - a
	for wl in _walls:
		var fw: float = _wall_hit(wl, a, seg)
		if fw >= 0.0 and fw < best_frac:
			best_frac = fw
			best = {"kind": "wall", "pos": a + seg * fw}
	if seg.y < -0.0001:
		var tg := -a.y / seg.y
		if tg >= 0.0 and tg <= 1.0 and tg < best_frac:
			best_frac = tg
			best = {"kind": "ground", "pos": a + seg * tg}
	return best


func _wall_hit(wl: Array, a: Vector3, seg: Vector3) -> float:
	## Fraction along a->a+seg where it first enters a wall card
	## (wl = [x0, z0, x1, z1, height]), or -1.
	var x0: float = wl[0]
	var z0: float = wl[1]
	var x1: float = wl[2]
	var z1: float = wl[3]
	var hgt: float = wl[4]
	var tmin := 0.0
	var tmax := 1.0
	if absf(seg.x) < 0.00001:
		if a.x < x0 or a.x > x1:
			return -1.0
	else:
		var t1 := (x0 - a.x) / seg.x
		var t2 := (x1 - a.x) / seg.x
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
	if absf(seg.z) < 0.00001:
		if a.z < z0 or a.z > z1:
			return -1.0
	else:
		var t3 := (z0 - a.z) / seg.z
		var t4 := (z1 - a.z) / seg.z
		tmin = maxf(tmin, minf(t3, t4))
		tmax = minf(tmax, maxf(t3, t4))
	if tmin > tmax:
		return -1.0
	var y := a.y + seg.y * tmin
	if y < -0.02 or y > hgt:
		return -1.0
	return tmin


# ----------------------------------------------------------------------------
# camera + view
# ----------------------------------------------------------------------------

func _build_camera() -> void:
	# One SubViewport renders the world at up to 1600 px on its long side; a
	# TextureRect stretches it over the whole window behind the HUD.
	_subvp = SubViewport.new()
	_subvp.own_world_3d = true
	_subvp.msaa_3d = Viewport.MSAA_2X
	_subvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_subvp.gui_disable_input = true
	_subvp.handle_input_locally = false
	_subvp.size = Vector2i(1280, 720)

	_cam_hero = Camera3D.new()
	_cam_hero.fov = 62.0
	_cam_hero.near = 0.06
	_cam_hero.far = 200.0
	_cam_hero.position = Vector3(3.4, EYE_H, 12.4)
	_subvp.add_child(_cam_hero)
	_cam_hero.current = true

	_cam_alt = Camera3D.new()
	_cam_alt.fov = 58.0
	_cam_alt.near = 0.1
	_cam_alt.far = 200.0
	_cam_alt.position = Vector3(1.9, 2.6, 18.7)
	_subvp.add_child(_cam_alt)
	_cam_alt.current = false

	# the first-person gun card rides on the camera
	_gun_root = Node3D.new()
	_gun_root.position = Vector3(0.30, -0.36, -GUN_Z)
	_cam_hero.add_child(_gun_root)
	_gun_sprite = Sprite3D.new()
	var tex: Texture2D = _tex("fp_gun")
	_gun_sprite.texture = tex
	_gun_sprite.shaded = false
	_gun_sprite.transparent = true
	_gun_sprite.double_sided = true
	_gun_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_gun_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_gun_sprite.centered = false
	_gun_sprite.offset = Vector2.ZERO
	_gun_sprite.pixel_size = _gun_pix
	_gun_root.add_child(_gun_sprite)

	add_child(_subvp)

	_view_tex = TextureRect.new()
	_view_tex.texture = _subvp.get_texture()
	_view_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_view_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view_layer := CanvasLayer.new()
	view_layer.layer = 1
	add_child(view_layer)
	view_layer.add_child(_view_tex)


func _sync_viewport() -> void:
	var win := get_window().size
	if win.x < 8 or win.y < 8:
		return
	var k := minf(1.0, 1600.0 / float(maxi(win.x, win.y)))
	var target := Vector2i(maxi(320, int(round(float(win.x) * k))), maxi(240, int(round(float(win.y) * k))))
	if _subvp.size != target:
		_subvp.size = target


func _aspect() -> float:
	return float(_subvp.size.x) / float(maxi(1, _subvp.size.y))


# =============================================================================
# UI
# =============================================================================

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 5
	add_child(_ui_layer)
	_ui_root = Control.new()
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_ui_root)

	_strip = TextureRect.new()
	_strip.texture = load("res://assets/textures/ui_strip.png")
	_strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_strip.stretch_mode = TextureRect.STRETCH_SCALE
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_strip)

	_title_lb = _make_styled_label("TRENCH PAINT", 26, Color(INK, 0.86))
	_ui_root.add_child(_title_lb)
	_score_lb = _make_styled_label("SCORE 0", 30, INK)
	_ui_root.add_child(_score_lb)
	_shot_lb = _make_styled_label("SHOTS 0 · HITS 0", 22, INK)
	_ui_root.add_child(_shot_lb)
	_paint_lb = _make_styled_label("PAINT: RED", 22, INK)
	_ui_root.add_child(_paint_lb)
	_found_lb = _make_styled_label("FOUND 0/0", 22, INK)
	_ui_root.add_child(_found_lb)
	_cover_lb = _make_styled_label("IN COVER", 20, Color(INK_SOFT, 0.95))
	_ui_root.add_child(_cover_lb)
	_hint_lb = _make_styled_label("", 21, Color(INK_SOFT, 0.95))
	_ui_root.add_child(_hint_lb)
	_toast_lb = _make_styled_label("", 30, Color(INK, 0.92))
	_toast_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui_root.add_child(_toast_lb)

	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.draw.connect(_draw_hud)
	_ui_root.add_child(_hud)

	_touch_ui = TOUCH_UI or DisplayServer.is_touchscreen_available()
	if OS.has_feature("web") or DisplayServer.is_touchscreen_available() or _touch_ui:
		_hint_lb.text = "drag to look  ·  stick to walk  ·  tap to paint"
	else:
		_hint_lb.text = "drag / mouse: look  ·  tap / click: paint!  ·  WASD / arrows: walk  ·  C: crouch (hide in a dugout)  ·  SPACE: fire  ·  Tab: colour  ·  V: view  ·  R: reset"
	_build_lb = _make_styled_label("build " + _build_version(), 16, Color(INK_SOFT, 0.9))
	_build_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ui_root.add_child(_build_lb)

	# force-reload button: reloads the page with a cache-busting query so a
	# stale build can always be replaced without touching the address bar
	_ui_btn_layer = CanvasLayer.new()
	_ui_btn_layer.layer = 6
	add_child(_ui_btn_layer)
	_ui_btn_root = Control.new()
	_ui_btn_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_btn_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_btn_layer.add_child(_ui_btn_root)
	_reload_btn = Button.new()
	_reload_btn.text = "⟳ RELOAD"
	_reload_btn.focus_mode = Control.FOCUS_NONE
	_reload_btn.add_theme_font_size_override("font_size", 16)
	_reload_btn.add_theme_color_override("font_color", Color(INK, 0.92))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(PAPER_LIGHT, 0.78 if st == "normal" else 0.97)
		sb.border_color = Color(INK, 0.5)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		_reload_btn.add_theme_stylebox_override(st, sb)
	_reload_btn.pressed.connect(_force_reload)
	_ui_btn_root.add_child(_reload_btn)
	_rebuild_touch_buttons()
	_refresh_hud()


func _make_styled_label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_shadow_color", Color(PAPER, 0.92))
	lb.add_theme_constant_override("shadow_offset_x", 2)
	lb.add_theme_constant_override("shadow_offset_y", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _rebuild_touch_buttons() -> void:
	## (Re)creates the on-screen buttons on the button layer; called from the
	## input handler the first time a touch/finger is seen, so the pad fits
	## whichever way the phone is held.
	if _ui_btn_root == null or not _ui_buttons.is_empty():
		return
	for b in TOUCH_BUTTONS:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_color_override("font_color", Color(INK, 0.95))
		btn.add_theme_color_override("font_pressed_color", Color(INK, 0.95))
		btn.add_theme_color_override("font_hover_color", Color(INK, 0.95))
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(PAPER_LIGHT, 0.86 if st == "normal" else 0.97)
			if st == "pressed":
				sb.bg_color = Color("e6d9bd")
			sb.border_color = Color(INK, 0.55)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(30)
			sb.shadow_color = Color(0.1, 0.08, 0.06, 0.25)
			sb.shadow_size = 3
			sb.shadow_offset = Vector2(1.0, 2.0)
			btn.add_theme_stylebox_override(st, sb)
		var act: String = b[1]
		btn.pressed.connect(_on_touch_button.bind(act))
		_ui_btn_root.add_child(btn)
		_ui_buttons[act] = btn
	_place_touch_buttons()


func _place_touch_buttons() -> void:
	var sz := _ui_root.size
	if sz.x < 8.0 or sz.y < 8.0:
		return
	var portrait := sz.y > sz.x
	var d := clampf(minf(sz.x, sz.y) * 0.115, 56.0, 80.0)
	if portrait:
		# four across: leave room for the stick on the left
		var avail := sz.x - 12.0 - (_stick_r * 2.0 + 26.0) - 12.0
		d = clampf((avail - 3.0 * 8.0) / 4.0, 44.0, 68.0)
	var fs := 15
	var gap := d * 0.16 if not portrait else 8.0
	if portrait:
		# phone held upright: four buttons in a row above the strip, to the right
		# of the stick; the paint card stays in the corner behind them
		var b := sz.y - clampf(sz.y * 0.075, 42.0, 64.0) - d - 12.0
		var r := sz.x - 10.0
		_set_btn_rect("view", Rect2(r - d, b, d, d), fs)
		_set_btn_rect("paint", Rect2(r - 2.0 * d - gap, b, d, d), fs)
		_set_btn_rect("crouch", Rect2(r - 3.0 * d - 2.0 * gap, b, d, d), fs)
		_set_btn_rect("fire", Rect2(r - 4.0 * d - 3.0 * gap, b, d, d), fs)
	else:
		var fs2 := 16
		var d2 := d
		var b2 := sz.y - clampf(sz.y * 0.075, 42.0, 64.0) - 14.0
		# in landscape the paint marker card owns the bottom-right corner, so
		# the buttons sit to its left
		var r2 := sz.x - maxf(12.0, sz.x * 0.30)
		_set_btn_rect("view", Rect2(r2 - d2, b2 - d2, d2, d2), fs2)
		_set_btn_rect("paint", Rect2(r2 - 2.0 * d2 - gap, b2 - d2, d2, d2), fs2)
		_set_btn_rect("crouch", Rect2(r2 - 3.0 * d2 - 2.0 * gap, b2 - d2, d2, d2), fs2)
		_set_btn_rect("fire", Rect2(r2 - 2.0 * d2 - gap, b2 - 2.0 * d2 - gap, d2, d2), fs2)


func _sync_fire_button() -> void:
	if not _ui_buttons.has("fire"):
		return
	var fb: Button = _ui_buttons["fire"]
	fb.text = "STOP" if _auto_fire else "FIRE"
	fb.modulate = Color(1.0, 0.78, 0.72, 1.0) if _auto_fire else Color(1, 1, 1, 1)


func _set_btn_rect(action: String, r: Rect2, fs: int) -> void:
	if not _ui_buttons.has(action):
		return
	var btn: Button = _ui_buttons[action]
	btn.position = r.position
	btn.size = r.size
	btn.add_theme_font_size_override("font_size", fs)


func _on_touch_button(action: String) -> void:
	if not _intro_done:
		return
	match action:
		"fire":
			_auto_fire = not _auto_fire
			_sync_fire_button()
			_toast("paintball gun firing" if _auto_fire else "firing stopped")
			if _auto_fire and _cooldown <= 0.0:
				_fire_at_crosshair()
		"crouch":
			_crouch = not _crouch
			_toast("crouched behind the sandbags" if _crouch else "up again")
		"paint":
			_cycle_paint()
		"view":
			_toggle_view()


func _layout_ui() -> void:
	if _ui_root == null:
		return
	var s := _ui_root.size
	_last_ui_size = s
	var w := s.x
	var h := s.y
	if w < 8.0 or h < 8.0:
		return
	var small := w < 760.0
	var strip_h := clampf(h * 0.075, 42.0, 64.0)
	_strip.position = Vector2(0.0, h - strip_h)
	_strip.size = Vector2(w, strip_h)
	_title_lb.position = Vector2(18.0, 10.0)
	_title_lb.add_theme_font_size_override("font_size", 22 if small else 26)
	_cover_lb.position = Vector2(18.0, 44.0)
	_cover_lb.add_theme_font_size_override("font_size", 18 if small else 20)
	var inner_y := h - strip_h + strip_h * 0.22
	if small:
		# narrow / portrait: stack the readouts in two rows above the strip
		_found_lb.position = Vector2(18.0, 70.0)
		_found_lb.add_theme_font_size_override("font_size", 20)
		_score_lb.position = Vector2(18.0, 96.0)
		_score_lb.add_theme_font_size_override("font_size", 22)
		_shot_lb.position = Vector2(22.0, inner_y + 2.0)
		_shot_lb.add_theme_font_size_override("font_size", 18)
		_paint_lb.position = Vector2(w * 0.52, inner_y + 2.0)
		_paint_lb.add_theme_font_size_override("font_size", 18)
		_shot_lb.visible = true
	else:
		_found_lb.position = Vector2(18.0, 72.0)
		_found_lb.add_theme_font_size_override("font_size", 22)
		_score_lb.position = Vector2(22.0, inner_y)
		_score_lb.add_theme_font_size_override("font_size", 26)
		_shot_lb.position = Vector2(maxf(w * 0.28, 190.0), inner_y + 2.0)
		_shot_lb.add_theme_font_size_override("font_size", 20)
		_paint_lb.position = Vector2(maxf(w * 0.52, 380.0), inner_y + 2.0)
		_paint_lb.add_theme_font_size_override("font_size", 20)
		_shot_lb.visible = true
	_toast_lb.position = Vector2(0.0, h * 0.18)
	_toast_lb.size = Vector2(w, 40.0)
	# build stamp + reload button, top-right
	if _build_lb != null:
		var bw := minf(250.0, w * 0.62)
		_build_lb.size = Vector2(bw, 20.0)
		_build_lb.position = Vector2(w - bw - 8.0, 6.0)
		_build_lb.add_theme_font_size_override("font_size", 12 if small else 15)
	if _reload_btn != null:
		var rms := _reload_btn.get_minimum_size()
		_reload_btn.size = rms
		_reload_btn.position = Vector2(w - rms.x - 8.0, 26.0)
		_reload_btn.add_theme_font_size_override("font_size", 14 if small else 16)
	if _touch_ui:
		_hint_lb.position = Vector2(18.0, 122.0) if not small else Vector2(18.0, 118.0)
		_hint_lb.add_theme_font_size_override("font_size", 14 if small else 16)
		_hint_lb.visible = not small
		_stick_r = clampf(minf(w, h) * 0.15, 58.0, 84.0)
		var sr := _stick_r
		_stick_base = Vector2(sr + 18.0, h - strip_h - sr - 14.0)
		_place_touch_buttons()
	else:
		_hint_lb.position = Vector2(18.0, 100.0) if not small else Vector2(18.0, 96.0)
		_hint_lb.add_theme_font_size_override("font_size", 20)


func _draw_hud() -> void:
	var c := _hud.size * 0.5
	if c.x < 8.0 or c.y < 8.0:
		return
	var ink := Color(INK, 0.92)
	var halo := Color(PAPER_LIGHT, 0.9)
	if _view_mode == 0:
		_hud.draw_circle(c, 9.0, Color(PAPER, 0.34))
		for v in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]:
			_hud.draw_line(c + v * 6.0, c + v * 14.0, halo, 5.0, true)
		for v in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]:
			_hud.draw_line(c + v * 6.5, c + v * 13.5, ink, 2.5, true)
		_hud.draw_circle(c, 2.8, ink)
	# paint colour daub on the strip
	var pcol: Color = PAINTS[_paint_idx][1]
	var daub := Vector2(_hud.size.x - 26.0, _hud.size.y - clampf(_hud.size.y * 0.075, 42.0, 64.0) * 0.5)
	_hud.draw_circle(daub, 8.0, Color(pcol, 0.95))
	_hud.draw_arc(daub, 8.0, 0.0, TAU, 20, Color(INK, 0.55), 2.0)
	# reload ring under the crosshair
	if _cooldown > 0.0 and _view_mode == 0:
		var frac := 1.0 - _cooldown / FIRE_COOLDOWN
		_hud.draw_arc(c, 21.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 22, Color(INK, 0.42), 2.5)
	# the on-screen stick (touch controls)
	if _touch_ui:
		var base := _stick_base
		var sr := _stick_r
		_hud.draw_circle(base, sr + 6.0, Color(PAPER_LIGHT, 0.34))
		_hud.draw_arc(base, sr + 6.0, 0.0, TAU, 40, Color(INK, 0.42), 2.5)
		_hud.draw_circle(base, sr, Color(PAPER_LIGHT, 0.22))
		_hud.draw_arc(base, sr, 0.0, TAU, 40, Color(INK, 0.30), 1.5)
		# little arrows so it reads as a walk stick
		for dv: Vector2 in [Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(1.0, 0.0)]:
			var p0: Vector2 = base + dv * (sr - 4.0)
			var side: Vector2 = Vector2(-dv.y, dv.x)
			_hud.draw_line(p0, p0 - dv * 10.0 + side * 7.0, Color(INK, 0.5), 2.5, true)
			_hud.draw_line(p0, p0 - dv * 10.0 - side * 7.0, Color(INK, 0.5), 2.5, true)
		var knob := base + _stick_vec * sr
		var kr := sr * 0.45
		_hud.draw_circle(knob, kr + 6.0, Color(PAPER_LIGHT, 0.9))
		_hud.draw_arc(knob, kr + 6.0, 0.0, TAU, 30, Color(INK, 0.75), 3.0)
		_hud.draw_circle(knob, kr, Color(pcol, 0.92))
		_hud.draw_arc(knob, kr, 0.0, TAU, 30, Color(INK, 0.45), 2.0)
	# inside the dugout: the world dims towards the edges of the frame
	if _in_dugout:
		var sz := _hud.size
		var shade := Color(0.09, 0.07, 0.05)
		for k in 4:
			var t := float(k) / 4.0
			var a := 0.42 * (1.0 - t)
			var band := sz.x * (0.10 - 0.02 * float(k))
			_hud.draw_rect(Rect2(0.0, 0.0, band, sz.y), Color(shade, a))
			_hud.draw_rect(Rect2(sz.x - band, 0.0, band, sz.y), Color(shade, a))
			var bh := sz.y * (0.12 - 0.024 * float(k))
			_hud.draw_rect(Rect2(0.0, 0.0, sz.x, bh), Color(shade, a))
			_hud.draw_rect(Rect2(0.0, sz.y - bh, sz.x, bh), Color(shade, a))


func _refresh_hud() -> void:
	_score_lb.text = "SCORE %d" % _score
	_shot_lb.text = "SHOTS %d · HITS %d" % [_shots, _hits]
	# keep the colour word anchored (same digit count) so the label never jumps
	_paint_lb.text = "PAINT: %-7s" % PAINTS[_paint_idx][0]
	_paint_lb.add_theme_color_override("font_color", Color(PAINTS[_paint_idx][1], 1.0).darkened(0.3))
	_found_lb.text = "FOUND %d/%d" % [_found.size(), TARGETS.size()]


func _toast(text: String) -> void:
	_toast_lb.text = text
	_toast_t = 1.8
	_toast_lb.modulate.a = 1.0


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
	_intro.visible = _auto_intro


func _draw_intro() -> void:
	var s := _intro.size
	if s.x < 8.0 or s.y < 8.0:
		return
	_intro.draw_rect(Rect2(Vector2.ZERO, s), PAPER)
	var font: Font = _intro.get_theme_default_font()
	if font == null:
		return
	var ts := int(clampf(s.x * 0.085, 34.0, 96.0))
	var ss := int(clampf(s.x * 0.028, 16.0, 30.0))
	var tw := font.get_string_size("TRENCH PAINT", HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	_intro.draw_string(font, Vector2((s.x - tw) * 0.5, s.y * 0.42), "TRENCH PAINT", HORIZONTAL_ALIGNMENT_LEFT, -1, ts, INK)
	var sub := "a hand-drawn paintball gallery, somewhere in 1917"
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	_intro.draw_string(font, Vector2((s.x - sw) * 0.5, s.y * 0.42 + ss * 1.8), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, INK_SOFT)
	var sub2 := "no real ammunition: only paint, paper and poppies"
	var s2 := int(ss * 0.82)
	var sw2 := font.get_string_size(sub2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x
	_intro.draw_string(font, Vector2((s.x - sw2) * 0.5, s.y * 0.42 + ss * 2.9), sub2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2, Color(INK_SOFT, 0.85))
	var tap := "tap to step up to the parapet"
	var pw := font.get_string_size(tap, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	_intro.draw_string(font, Vector2((s.x - pw) * 0.5, s.y * 0.72), tap, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, Color(INK, 0.55))
	var btxt := "build " + _build_version()
	var bw := font.get_string_size(btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x
	_intro.draw_string(font, Vector2((s.x - bw) * 0.5, s.y * 0.88), btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, s2, Color(INK, 0.5))


func _finish_intro() -> void:
	if _intro_done:
		return
	_intro_done = true
	if _intro_layer != null and is_instance_valid(_intro_layer):
		_intro_layer.queue_free()
	_intro_layer = null


# =============================================================================
# input
# =============================================================================

func _over_button(pos: Vector2) -> bool:
	## True if a screen point lies on one of the on-screen buttons (those get
	## the press through the GUI, so the game input must leave it alone).
	for k in _ui_buttons:
		var b: Button = _ui_buttons[k]
		if is_instance_valid(b) and Rect2(b.position, b.size).grow(6.0).has_point(pos):
			return true
	if _reload_btn != null and is_instance_valid(_reload_btn):
		if Rect2(_reload_btn.position, _reload_btn.size).grow(6.0).has_point(pos):
			return true
	return false


func _in_stick_zone(pos: Vector2) -> bool:
	return _touch_ui and pos.distance_to(_stick_base) < _stick_r * 1.9


func _input(event: InputEvent) -> void:
	if not _intro_done:
		var pressed0 := false
		if event is InputEventMouseButton:
			pressed0 = (event as InputEventMouseButton).pressed
		elif event is InputEventScreenTouch:
			pressed0 = (event as InputEventScreenTouch).pressed
		elif event is InputEventKey:
			pressed0 = (event as InputEventKey).pressed
		if pressed0:
			_finish_intro()
			get_viewport().set_input_as_handled()
		return

	# --- pointer press ---------------------------------------------------------
	var press_id := -9
	var press_pos := Vector2.ZERO
	var press_button := 0
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# mouse events emulated from a touch belong to the GUI buttons (and
		# the touch events themselves are handled below): skip them here
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		press_id = -1
		press_pos = mb.position
		press_button = mb.button_index
		if mb.pressed and press_button == MOUSE_BUTTON_LEFT:
			_pointer_down(press_id, press_pos)
		elif not mb.pressed and press_button == MOUSE_BUTTON_LEFT:
			_pointer_up(press_id, press_pos)
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		press_id = st.index
		press_pos = st.position
		if st.pressed:
			_pointer_down(press_id, press_pos)
		else:
			_pointer_up(press_id, press_pos)
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _drag_id == -1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_pointer_move(-1, mm.relative)
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_pointer_move(sd.index, sd.relative)
		return

	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			match k.physical_keycode:
				KEY_R:
					_reset_view()
				KEY_TAB:
					_cycle_paint()
				KEY_V:
					_toggle_view()
				KEY_C:
					_crouch = not _crouch
					_toast("crouched behind the sandbags" if _crouch else "up again")
				KEY_SPACE:
					_fire_at_crosshair()
				KEY_1:
					_set_paint(0)
				KEY_2:
					_set_paint(1)
				KEY_3:
					_set_paint(2)
				KEY_4:
					_set_paint(3)
				KEY_5:
					_set_paint(4)


func _pointer_down(id: int, pos: Vector2) -> void:
	if _over_button(pos):
		return
	if _touch_ui and _in_stick_zone(pos) and _stick_id == -2:
		_stick_id = id
		_stick_vec = ((pos - _stick_base) / _stick_r).limit_length(1.0)
		return
	if _drag_id == -2:
		_drag_id = id
		_drag_accum = 0.0
		_press_pos = pos
		_press_ms = Time.get_ticks_msec()


func _pointer_move(id: int, rel: Vector2) -> void:
	if id == _stick_id:
		# the stick knob follows the finger within the base circle
		_stick_vec = (_stick_vec + rel / _stick_r).limit_length(1.0)
		return
	if id == _drag_id:
		_drag_accum += rel.length()
		_look(-rel.x * 0.0042, -rel.y * 0.0036)


func _pointer_up(id: int, pos: Vector2) -> void:
	if id == _stick_id:
		_stick_id = -2
		_stick_vec = Vector2.ZERO
		return
	if id == _drag_id:
		_drag_id = -2
		# a short, still press = a tap = fire at that spot
		if _drag_accum < 16.0 and Time.get_ticks_msec() - _press_ms < 650:
			_fire_towards_screen(pos)


func _look(dyaw: float, dpitch: float) -> void:
	_yaw_goal = wrapf(_yaw_goal + dyaw, -PI, PI)
	_pitch_goal = clampf(_pitch_goal + dpitch, -1.0, 0.95)


func _reset_view() -> void:
	_walk_pos = START_POS
	_yaw_goal = 0.0
	_pitch_goal = 0.02
	_toast("back at the parapet")


func _cycle_paint() -> void:
	_set_paint((_paint_idx + 1) % PAINTS.size())


func _set_paint(i: int) -> void:
	_paint_idx = clampi(i, 0, PAINTS.size() - 1)
	_refresh_hud()


func _toggle_view() -> void:
	_view_mode = 1 - _view_mode
	if _view_mode == 1:
		_cam_alt.current = true
		_cam_hero.current = false
		_toast("over the shoulder")
	else:
		_cam_hero.current = true
		_cam_alt.current = false
		_toast("first person")
	_gun_root.visible = _view_mode == 0
	_auto_fire = false
	_sync_fire_button()


func _screen_ray(pos: Vector2) -> Vector3:
	## Direction from the eye through a point given in window/canvas coords.
	var vs := get_viewport().get_visible_rect().size
	if vs.x < 8.0 or vs.y < 8.0:
		return _aim_dir()
	var ndc := Vector2(pos.x / vs.x * 2.0 - 1.0, 1.0 - pos.y / vs.y * 2.0)
	var t := tan(deg_to_rad(_cam_hero.fov * 0.5))
	var local := Vector3(ndc.x * t * _aspect(), ndc.y * t, -1.0)
	var cam := _cam_hero if _view_mode == 0 else _cam_alt
	return (cam.global_transform.basis * local).normalized()


func _aim_dir() -> Vector3:
	return Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))


# =============================================================================
# per-frame
# =============================================================================

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_time += delta

	if not _intro_done:
		_intro_t += delta
		if _intro != null and is_instance_valid(_intro):
			_intro.queue_redraw()
			if _intro_t > 2.6:
				_finish_intro()
		else:
			_finish_intro()
		return

	_update_movement(delta)
	_update_camera(delta)
	_update_gun(delta)
	_update_balls(delta)
	_update_targets(delta)
	_update_fx(delta)
	_update_clouds(delta)
	_update_ui(delta)


func _update_movement(delta: float) -> void:
	var dx := 0.0
	var dz := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dz -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dz += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dx -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dx += 1.0
	# the on-screen stick: x = strafe right, screen up (-Y) = walk forward
	if _touch_ui:
		dx += _stick_vec.x
		dz += _stick_vec.y
	var mlen := sqrt(dx * dx + dz * dz)
	if mlen > 1.0:
		dx /= mlen
		dz /= mlen
	_move_x = lerpf(_move_x, dx, 1.0 - exp(-12.0 * delta))
	_move_z = lerpf(_move_z, dz, 1.0 - exp(-12.0 * delta))

	# forward is -Z at yaw 0, right is +X
	var fx := -sin(_yaw)
	var fz := -cos(_yaw)
	var rx := cos(_yaw)
	var rz := -sin(_yaw)
	var vx := (fx * (-_move_z) + rx * _move_x) * WALK_SPEED
	var vz := (fz * (-_move_z) + rz * _move_x) * WALK_SPEED
	_move_axis(_walk_pos.x + vx * delta, _walk_pos.y, true)
	_move_axis(_walk_pos.x, _walk_pos.y + vz * delta, false)

	var speed := sqrt(vx * vx + vz * vz)
	if speed > 0.2:
		_step_phase += delta * speed * 1.9
	var dip_want := (0.5 + 0.5 * sin(_step_phase * TAU)) * 0.03 * clampf(speed / WALK_SPEED, 0.0, 1.0)
	_step_dip = lerpf(_step_dip, dip_want, 1.0 - exp(-14.0 * delta))

	var eye_base := EYE_CROUCH if _crouch else EYE_H
	var eye_target := eye_base + (EYE_DUCK if _on_duck() else 0.0) - _step_dip
	_eye_y = lerpf(_eye_y, eye_target, 1.0 - exp(-10.0 * delta))


func _on_duck() -> bool:
	# standing on a drawn duckboard track: the north track or the trench walkway
	return (absf(_walk_pos.x) < 1.35 and _walk_pos.y < 22.0 and _walk_pos.y > -1.0) \
		or (absf(_walk_pos.y - 12.35) < 1.05 and absf(_walk_pos.x) < 21.0)


func _move_axis(x: float, z: float, try_x: bool) -> void:
	var nx := clampf(x, -WALK_LIMIT, WALK_LIMIT)
	var nz := clampf(z, -WALK_LIMIT, WALK_LIMIT)
	for b in _blockers:
		var x0: float = float(b[0]) - WALK_RADIUS
		var z0: float = float(b[1]) - WALK_RADIUS
		var x1: float = float(b[2]) + WALK_RADIUS
		var z1: float = float(b[3]) + WALK_RADIUS
		if nx > x0 and nx < x1 and nz > z0 and nz < z1:
			if try_x:
				nx = _walk_pos.x
			else:
				nz = _walk_pos.y
	if try_x:
		_walk_pos.x = nx
	else:
		_walk_pos.y = nz


func _update_camera(delta: float) -> void:
	# harness drives jump straight there
	if not is_nan(_debug_yaw):
		_yaw_goal = _debug_yaw
		_yaw_target = _debug_yaw
		_debug_yaw = NAN
	if not is_nan(_debug_pitch):
		_pitch_goal = _debug_pitch
		_pitch_target = _debug_pitch
		_debug_pitch = NAN
	if not is_nan(_debug_pos.x):
		_walk_pos = _debug_pos
		_debug_pos = Vector2(NAN, NAN)
		_step_dip = 0.0
		_eye_y = (EYE_CROUCH if _crouch else EYE_H) + (EYE_DUCK if _on_duck() else 0.0)

	# smooth but quick: yaw keeps its shortest way round
	var ka := 1.0 - exp(-24.0 * delta)
	_yaw = lerp_angle(_yaw, _yaw_goal, ka)
	_pitch = lerpf(_pitch, _pitch_goal, ka)

	_cam_hero.position = Vector3(_walk_pos.x, _eye_y, _walk_pos.y)
	_cam_hero.rotation = Vector3(_pitch, _yaw, 0.0)

	# over-the-shoulder: behind and above the player, looking the same way
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var alt_pos := Vector3(_walk_pos.x, _eye_y - 0.35, _walk_pos.y) - fwd * 5.0 + right * 1.8 + Vector3(0.0, 1.15, 0.0)
	_cam_alt.position = alt_pos
	_cam_alt.look_at(Vector3(_walk_pos.x, _eye_y + 0.25, _walk_pos.y) + fwd * 9.0, Vector3.UP)

	# the muzzle in world space (for spawning paintballs)
	var tip_local := Vector3(GUN_TIP_PX.x * _gun_pix, -GUN_TIP_PX.y * _gun_pix, 0.0)
	if _view_mode == 0:
		_muzzle = _cam_hero.global_transform * (_gun_root.position + tip_local)
	else:
		_muzzle = Vector3(_walk_pos.x, _eye_y, _walk_pos.y) + fwd * 0.9 + right * 0.3


func _update_gun(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-15.0 * delta))
	if _view_mode == 0:
		# size and place the gun card from the view: lower-right corner of the
		# screen, big enough to see but leaving the view clear
		var half_h := tan(deg_to_rad(_cam_hero.fov * 0.5)) * GUN_Z
		var half_w := half_h * _aspect()
		# card height 0.72 * half_h in landscape; in portrait fit it to the width
		var pix := minf(0.72 * half_h / GUN_TEX_H, 0.80 * half_w / GUN_TEX_W)
		_gun_pix = pix
		_gun_sprite.pixel_size = pix
		var card_w := GUN_TEX_W * pix
		# anchor the paper card's bottom-right corner to the bottom-right of the
		# frame, a little past the edge, so the sleeve runs out of the view
		var base := Vector3(half_w * 0.985 - card_w, -half_h * 1.04, -GUN_Z)
		var sway_x := 0.012 * sin(_step_phase * TAU) * _gun_pix / 0.0022
		var sway_y := 0.009 * absf(sin(_step_phase * TAU + 0.7)) * _gun_pix / 0.0022
		_gun_root.position = base + Vector3(sway_x, sway_y - 0.03 * _recoil, 0.09 * _recoil)
		_gun_root.rotation = Vector3(deg_to_rad(8.0 * _recoil), 0.0, deg_to_rad(-3.5 * _recoil))
	# holding SPACE keeps firing; the touch FIRE button toggles that
	if (Input.is_physical_key_pressed(KEY_SPACE) or _auto_fire) and _cooldown <= 0.0:
		_fire_at_crosshair()
	# harness-driven shots
	if _debug_fire_at >= 0.0:
		_debug_fire_t -= delta
		if _debug_fire_t <= 0.0 and _cooldown <= 0.0:
			var from := _cam_hero.global_position
			var dir := _debug_fire_target - from
			if dir.length() > 0.1:
				_fire_dir(dir.normalized())
			_debug_fire_count -= 1
			_debug_fire_t = _debug_fire_interval
			if _debug_fire_count <= 0:
				_debug_fire_at = -1.0


# =============================================================================
# firing + paint
# =============================================================================

func _active_cam() -> Camera3D:
	return _cam_hero if _view_mode == 0 else _cam_alt


func _fire_at_crosshair() -> void:
	if _cooldown > 0.0:
		return
	if _view_mode == 0:
		_fire_dir(_aim_dir())
	else:
		# over the shoulder: fire along the camera's forward line
		_fire_dir(-_cam_alt.global_transform.basis.z)


func _fire_towards_screen(pos: Vector2) -> void:
	if _cooldown > 0.0:
		return
	_fire_dir(_screen_ray(pos))


func _fire_dir(dir: Vector3) -> void:
	if _cooldown > 0.0:
		return
	_cooldown = FIRE_COOLDOWN
	_recoil = 1.0
	_shots += 1
	var col: Color = PAINTS[_paint_idx][1]
	var eye := _active_cam().global_position
	var spawn := eye + dir * 0.45
	_puff_at_muzzle(col)

	# primary impact point: what the shot is aimed at (target face, ground, or
	# a far point), so the ball can be lofted to land exactly there
	var aim_hit := _raycast_world(eye, dir)
	var aim_p := eye + dir * 34.0
	if not aim_hit.is_empty():
		aim_p = aim_hit["pos"]
	var vel := _ballistic_velocity(spawn, aim_p)
	# keep the speed in a sane band for very near / very far points, but
	# always keep the arc shape (scaling the velocity, never flattening it)
	var sp := vel.length()
	if sp < 12.0:
		vel = _ballistic_velocity(spawn, spawn + dir * 30.0)
	elif sp > BALL_SPEED * 1.35:
		vel = vel.normalized() * BALL_SPEED * 1.35

	var node := _make_ball(col)
	_world_holder.add_child(node)
	node.position = spawn
	var ball := {"node": node, "pos": spawn, "vel": vel, "col": col, "age": 0.0, "live": true, "trail_t": 0.0}
	_balls.append(ball)
	if _balls.size() > BALL_MAX:
		var old: Dictionary = _balls.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node3D).queue_free()
	_refresh_hud()


func _ballistic_velocity(from: Vector3, to: Vector3) -> Vector3:
	## Velocity that carries a ball from `from` to `to` in a gentle arc.
	var d := to - from
	var dist := Vector2(d.x, d.z).length() + absf(d.y)
	var t := clampf(dist / BALL_SPEED, 0.05, 3.0)
	var v := d / t
	v.y += 0.5 * BALL_GRAVITY * t
	return v


func _make_ball(col: Color) -> Node3D:
	var n := Node3D.new()
	# a pale paper halo so the paintball reads against the field
	var halo := Sprite3D.new()
	halo.texture = _splat_tex[3]
	halo.shaded = false
	halo.transparent = true
	halo.double_sided = true
	halo.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.pixel_size = 0.40 / 64.0
	halo.modulate = Color(0.98, 0.95, 0.88, 0.85)
	n.add_child(halo)
	var sp := Sprite3D.new()
	sp.texture = _splat_tex[3]
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.pixel_size = 0.28 / 64.0
	sp.modulate = col
	n.add_child(sp)
	return n


func _trail_dot(pos: Vector3, col: Color) -> void:
	# a fading paint speck left behind the ball
	var sp := Sprite3D.new()
	sp.texture = _splat_tex[3]
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.pixel_size = 0.17 / 64.0
	sp.modulate = Color(col.r, col.g, col.b, 0.85)
	sp.position = pos
	_world_holder.add_child(sp)
	sp.set_meta("fx", "trail")
	sp.set_meta("life", 0.0)
	sp.set_meta("base_px", sp.pixel_size)
	_fx_nodes.append(sp)


func _update_balls(delta: float) -> void:
	var keep: Array = []
	for ball in _balls:
		if not ball["live"]:
			if is_instance_valid(ball["node"]):
				(ball["node"] as Node3D).queue_free()
			continue
		ball["age"] = float(ball["age"]) + delta
		var pos: Vector3 = ball["pos"]
		var vel: Vector3 = ball["vel"]
		# a dotted trail behind the ball so every shot is easy to follow
		ball["trail_t"] = float(ball["trail_t"]) - delta
		if float(ball["trail_t"]) <= 0.0:
			ball["trail_t"] = 0.028
			_trail_dot(pos, ball["col"])
		var next := pos + vel * delta
		var res := _trace_ball(pos, next)
		if res.is_empty():
			# no hit: advance, with gravity
			vel.y -= BALL_GRAVITY * delta
			ball["vel"] = vel
			ball["pos"] = next
			(ball["node"] as Node3D).position = next
			if float(ball["age"]) > 5.0 or next.y < -1.0:
				ball["live"] = false
				(ball["node"] as Node3D).queue_free()
				continue
			keep.append(ball)
		else:
			_impact(ball, res)
			ball["live"] = false
			if is_instance_valid(ball["node"]):
				(ball["node"] as Node3D).queue_free()
	_balls = keep


func _trace_ball(a: Vector3, b: Vector3) -> Dictionary:
	return _world_trace(a, b)


func _impact(ball: Dictionary, res: Dictionary) -> void:
	var pos: Vector3 = res["pos"]
	var col: Color = ball["col"]
	if res["kind"] == "target":
		var t: Dictionary = res["target"]
		_hits += 1
		_streak += 1
		var pts: int = t["points"]
		var bonus := 0
		if not _found.has(t["key"]):
			_found[t["key"]] = true
			bonus = 100
			_toast("+%d  a fresh target!" % (pts + bonus))
		elif _streak >= 3:
			_toast("+%d  paint streak x%d" % [pts, _streak])
		else:
			_toast("+%d" % pts)
		_score += pts + bonus
		if t["kind"] == "can" and not t["toppled"]:
			t["toppled"] = true
			t["tip_dir"] = -1.0 if _rng.randf() < 0.5 else 1.0
			t["tilt_v"] = 1.2
		elif t["kind"] == "dummy":
			# the face's local +Z faces the trench: a negative tilt tips it back
			t["tilt_v"] = -4.4
		var tyaw: float = t["yaw"]
		_spawn_splat(pos, col, 0.8, false, Vector3(sin(tyaw), 0.0, cos(tyaw)))
		_blip(pos, col, 0.7)
	elif res["kind"] == "wall":
		# paint on the sandbags: a blob on the parapet's paper face
		_streak = 0
		_spawn_splat(pos, col, 0.85, false, Vector3(0.0, 0.0, 1.0))
		_blip(pos, col, 0.85)
	else:
		_streak = 0
		_spawn_splat(pos, col, 1.0, true, Vector3.UP)
		_blip(pos, col, 1.0)
	_refresh_hud()
	if _debug_verbose:
		print("STATE impact %s at %s  splats=%d score=%d" % [str(res["kind"]), str(pos), _splats.size(), _score])


# =============================================================================
# splats
# =============================================================================

func _spawn_splat(pos: Vector3, col: Color, size_mul: float, on_ground: bool, normal: Vector3) -> void:
	var sp := Sprite3D.new()
	sp.texture = _splat_tex[_rng.randi_range(0, 2)]
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sp.pixel_size = (0.58 + _rng.randf() * 0.45) * size_mul / 256.0
	sp.modulate = Color(col.r, col.g, col.b, 0.94)
	if on_ground:
		# flat on the ground sheet, lying on its back
		sp.axis = Vector3.AXIS_Z
		sp.rotation.x = -PI * 0.5
		sp.rotation.z = _rng.randf_range(0.0, TAU)
		sp.position = Vector3(pos.x, pos.y + 0.015, pos.z)
	else:
		# a blob on the target's paper face, lifted just off it along the normal
		sp.position = pos + normal * 0.035
		sp.rotation.z = _rng.randf_range(-0.5, 0.5)
	_world_holder.add_child(sp)
	_splats.append(sp)
	if _splats.size() > SPLAT_MAX:
		var old: Variant = _splats.pop_front()
		if old != null and is_instance_valid(old):
			(old as Node3D).queue_free()


func _blip(world_pos: Vector3, col: Color, size_mul: float) -> void:
	# a quick expanding paper dot where the paint lands
	var sp := Sprite3D.new()
	sp.texture = _splat_tex[_rng.randi_range(0, 2)]
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.pixel_size = 0.36 * size_mul / 256.0
	sp.modulate = col
	sp.position = world_pos + Vector3(0.0, 0.06, 0.0)
	_world_holder.add_child(sp)
	sp.set_meta("fx", "blip")
	sp.set_meta("life", 0.0)
	sp.set_meta("base_px", sp.pixel_size)
	_fx_nodes.append(sp)


func _puff_at_muzzle(col: Color) -> void:
	if _view_mode != 0:
		return
	# camera-space daub at the barrel's tip
	var sp := Sprite3D.new()
	sp.texture = _splat_tex[3]
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.modulate = Color(col.r, col.g, col.b, 0.95)
	sp.pixel_size = 0.10 / 64.0
	sp.position = _gun_root.position + Vector3(GUN_TIP_PX.x * _gun_pix, -GUN_TIP_PX.y * _gun_pix, 0.02)
	_cam_hero.add_child(sp)
	sp.set_meta("fx", "puff")
	sp.set_meta("life", 0.0)
	sp.set_meta("base_px", sp.pixel_size)
	_fx_nodes.append(sp)


func _update_fx(delta: float) -> void:
	var keep: Array = []
	for n in _fx_nodes:
		if not is_instance_valid(n):
			continue
		var sp: Sprite3D = n
		var life: float = float(sp.get_meta("life")) + delta
		sp.set_meta("life", life)
		var fxk := str(sp.get_meta("fx"))
		if fxk == "puff":
			if life > 0.18:
				sp.queue_free()
				continue
			sp.pixel_size = float(sp.get_meta("base_px")) * (1.0 + life * 10.0)
			sp.modulate.a = clampf(1.0 - life / 0.18, 0.0, 1.0)
		elif fxk == "trail":
			if life > 0.22:
				sp.queue_free()
				continue
			sp.pixel_size = float(sp.get_meta("base_px")) * (1.0 - life / 0.30)
			sp.modulate.a = clampf(0.85 * (1.0 - life / 0.22), 0.0, 1.0)
		else:
			if life > 0.32:
				sp.queue_free()
				continue
			sp.pixel_size = float(sp.get_meta("base_px")) * (1.0 + life * 2.4)
			sp.modulate.a = clampf(1.0 - life / 0.32, 0.0, 1.0)
		keep.append(sp)
	_fx_nodes = keep


# =============================================================================
# targets animation
# =============================================================================

func _update_targets(delta: float) -> void:
	for t in _targets:
		var face: Node3D = t["face"]
		var tilt: float = t["tilt"]
		var tilt_v: float = t["tilt_v"]
		if t["toppled"]:
			# a can stack tips over its side and settles flat
			tilt_v += 7.5 * delta
			tilt += tilt_v * delta
			var flat := PI * 0.47
			if tilt >= flat:
				tilt = flat
				tilt_v = -tilt_v * 0.18
				if absf(tilt_v) < 0.6:
					tilt_v = 0.0
			face.rotation.z = -tilt * float(t["tip_dir"])
			t["tilt"] = tilt
			t["tilt_v"] = tilt_v
		elif absf(tilt) > 0.0005 or absf(tilt_v) > 0.0005:
			# a dummy shoved back: rocks on its stake and settles
			tilt_v += (-tilt * 34.0 - tilt_v * 5.0) * delta
			tilt += tilt_v * delta
			face.rotation.x = clampf(tilt, -0.6, 0.6)
			t["tilt"] = tilt
			t["tilt_v"] = tilt_v


# =============================================================================
# clouds and UI ticks
# =============================================================================

func _update_clouds(delta: float) -> void:
	for cl in _clouds:
		var n: Node3D = cl
		n.position.x += float(n.get_meta("drift")) * delta
		if n.position.x > 60.0:
			n.position.x = -60.0
		n.position.y = float(n.get_meta("base_y")) + sin(_time * 0.2 + float(n.get_meta("phase"))) * 0.4


func _update_ui(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_lb.modulate.a = clampf(_toast_t / 0.6, 0.0, 1.0)
	elif _toast_lb.text != "":
		_toast_lb.text = ""
	if _hint_t > 0.0:
		_hint_t -= delta
		_hint_lb.modulate.a = clampf(_hint_t / 1.5, 0.0, 1.0)
	if _ui_root.size != _last_ui_size:
		_layout_ui()
	# cover status: in the trench, crouched in a dugout mouth, or out in the open
	_in_dugout = false
	var behind := _walk_pos.y > TRENCH_FRONT_Z + 0.3 and _walk_pos.y < TRENCH_REAR_Z \
		and _walk_pos.x > TRENCH_MIN_X and _walk_pos.x < TRENCH_MAX_X
	if _crouch and behind:
		for bk in BUNKERS:
			if absf(_walk_pos.x - float(bk[0])) < DUGOUT_HIDE_X and absf(_walk_pos.y - float(bk[1])) < DUGOUT_HIDE_Z:
				_in_dugout = true
	if _in_dugout:
		_cover_lb.text = "HIDDEN IN THE DUGOUT"
		_cover_lb.add_theme_color_override("font_color", Color("3f5a3a", 0.95))
	elif behind:
		_cover_lb.text = "IN COVER"
		_cover_lb.add_theme_color_override("font_color", Color(INK_SOFT, 0.95))
	else:
		_cover_lb.text = "IN THE OPEN"
		_cover_lb.add_theme_color_override("font_color", Color("8a4a32", 0.95))
	_hud.queue_redraw()


# =============================================================================
# screenshot harness helpers
# =============================================================================

func _debug_look(yaw_deg: float, pitch_deg: float, x: float = NAN, z: float = NAN) -> void:
	_debug_yaw = deg_to_rad(yaw_deg)
	_debug_pitch = deg_to_rad(pitch_deg)
	if not is_nan(x) and not is_nan(z):
		_debug_pos = Vector2(x, z)


func _debug_stick(v: Vector2) -> void:
	## Harness: push the on-screen stick, in screen axes (x = right, -y = forward).
	_stick_vec = v


func _debug_tap(pos: Vector2) -> void:
	## Harness: simulate a touch tap at a canvas position (fire at that spot,
	## or grab the stick if the tap lands on it).
	_pointer_down(99, pos)
	_pointer_up(99, pos)


func _debug_view(mode: int) -> void:
	if mode != _view_mode:
		_toggle_view()


func _debug_fire(target: Vector3, count: int = 3, interval: float = 0.45) -> void:
	_debug_fire_target = target
	_debug_fire_at = 0.0
	_debug_fire_t = 0.0
	_debug_fire_count = count
	_debug_fire_interval = interval


func _on_resized() -> void:
	_sync_viewport()
	_layout_ui()
