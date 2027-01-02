extends Node
## Automated screenshot harness for TRENCH PAINT.
##
## Run (needs a real renderer, e.g. under xvfb-run):
##   godot --path . res://screenshot.tscn -- <out_dir>
##
## Loads res://main.tscn with the intro skipped, tours the paintball gallery
## (parapet view, firing a few paintballs at a bullseye, the trench, the
## tin cans, the over-the-shoulder camera) and saves PNGs of the whole window
## at landscape 1280x720, square 900x900 and narrow 540x960, plus the raw
## SubViewport render without the HUD. Also renders a textured-mesh probe to
## prove 3D rendering works on the CI machine at all.

const SIZE_SHOTS := [
	["square_900x900", Vector2i(900, 900)],
	["narrow_540x960", Vector2i(540, 960)],
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := "/tmp/shots"
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)

	DirAccess.make_dir_recursive_absolute(out_dir + "/../probe")
	await _probe_renderer(out_dir + "/../probe")

	var scene: PackedScene = load("res://main.tscn")
	var main: Node = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	if main.has_method("_finish_intro"):
		main.call("_finish_intro")

	var win := get_window()
	win.size = Vector2i(1280, 720)
	await _wait(1.4)
	await _shot(out_dir, "wide_parapet")

	# fire a few paintballs at the bullseye nearest the parapet
	_look_at(main, Vector3(-6.0, 1.19, -5.5))
	if main.has_method("_debug_fire"):
		main.call("_debug_fire", Vector3(-6.0, 1.19, -5.5), 3, 0.35)
	# the sim runs slower than wall-clock on the software renderer (delta is
	# capped per frame), so give the paintballs plenty of time to land
	await _wait(3.2)
	await _shot(out_dir, "wide_firing")
	await _dump_diagnostics(main, out_dir)

	# tapping the scene fires at that spot (the touch path)
	if main.has_method("_debug_tap"):
		main.set("_debug_verbose", true)
		_look_at(main, Vector3(-3.0, 0.6, -9.0))
		await _wait(0.3)
		_tap_at(main, 0.36, 0.66)
		_tap_at(main, 0.52, 0.70)
		# one straight into the parapet in front: that leaves paint on the wall
		_look_at(main, Vector3(2.0, 0.9, 0.6))
		await _wait(0.3)
		_tap_at(main, 0.5, 0.45)
	await _wait(3.0)
	await _shot(out_dir, "wide_tap")
	if main.has_method("_debug_tap"):
		main.set("_debug_verbose", false)

	# down the trench: the rear parapet, crates and the left dugout
	_look_at(main, Vector3(-17.2, 1.3, 10.4))
	await _wait(1.4)
	await _shot(out_dir, "wide_trench")

	# standing in the trench on the firing step, looking over the parapet at the cans
	_look_at(main, Vector3(5.0, 1.0, -3.5), Vector2(-7.0, 11.9))
	await _wait(1.4)
	await _shot(out_dir, "wide_cans")

	# the over-the-shoulder camera
	if main.has_method("_debug_view"):
		main.call("_debug_view", 1)
		_look_at(main, Vector3(-4.0, 1.2, -6.0), Vector2(3.4, 12.4))
		await _wait(1.4)
		await _shot(out_dir, "wide_shoulder")
		if main.has_method("_debug_view"):
			main.call("_debug_view", 0)

	for shot in SIZE_SHOTS:
		_look_at(main, Vector3(-4.0, 1.2, -6.0), Vector2(3.4, 12.4))
		win.size = shot[1]
		await get_tree().process_frame
		await get_tree().process_frame
		await _wait(1.3)
		await _shot(out_dir, shot[0])
		if shot[0] == "narrow_540x960":
			# the on-screen stick walks the player (touch path). Screen axes: up is -Y.
			# stand in the open field facing out (yaw 0 = looking down -Z) so the
			# four directions are unambiguous: forward -z, back +z, right +x.
			if main.has_method("_debug_stick"):
				_look_at(main, Vector3(3.4, 1.6, -30.0), Vector2(3.4, -2.0))
				await _wait(0.4)
				await _stick_check(main, Vector2(0.0, -1.0), "stick up (forward)")
				await _stick_check(main, Vector2(0.0, 1.0), "stick down (back)")
				await _stick_check(main, Vector2(1.0, 0.0), "stick right")
				await _stick_check(main, Vector2(-1.0, 0.0), "stick left")
				_look_at(main, Vector3(-4.0, 1.2, -6.0), Vector2(3.4, 12.4))
				await _wait(0.4)
				# put the stick back on screen for the shot: walk forward from the trench
				_look_at(main, Vector3(3.4, 1.6, -30.0), Vector2(3.4, 12.4))
				await _wait(0.3)
				main.call("_debug_stick", Vector2(0.0, -1.0))
				await _wait(1.5)
				main.call("_debug_stick", Vector2.ZERO)
				print("STATE after stick walk: _walk_pos = %s" % str(main.get("_walk_pos")))
				await _shot(out_dir, "narrow_walk")
			# ...and a tap paints the field
			if main.has_method("_debug_tap"):
				_tap_at(main, 0.5, 0.55)
				await _wait(2.6)
				print("STATE after tap: _shots = %s _hits = %s" % [str(main.get("_shots")), str(main.get("_hits"))])
				await _shot(out_dir, "narrow_tap")
	print("SCREENSHOT_DONE")
	get_tree().quit(0)


func _stick_check(main: Node, v: Vector2, label: String) -> void:
	## Pushes the on-screen stick for a moment and logs which way the player went.
	var p0: Vector2 = main.get("_walk_pos")
	main.call("_debug_stick", v)
	await _wait(0.9)
	main.call("_debug_stick", Vector2.ZERO)
	await _wait(0.25)
	var p1: Vector2 = main.get("_walk_pos")
	print("STATE %s: dx = %+.2f  dz = %+.2f  (from %s to %s)" % [label, p1.x - p0.x, p1.y - p0.y, str(p0), str(p1)])


func _tap_at(main: Node, fx: float, fy: float) -> void:
	## Taps the scene at a fraction of the canvas (the touch fire path).
	var root: Variant = main.get("_ui_root")
	var sz := Vector2(1280.0, 720.0)
	if root is Control:
		sz = (root as Control).size
	main.call("_debug_tap", Vector2(sz.x * fx, sz.y * fy))


func _look_at(main: Node, target: Vector3, from: Vector2 = Vector2(NAN, NAN)) -> void:
	## Turns the player's view towards a world point (optionally jumping to
	## `from` first), via the game's debug hook.
	if not main.has_method("_debug_look"):
		return
	var pos: Vector2 = from
	if is_nan(pos.x):
		pos = main.get("_walk_pos")
	var eye_y := 1.70
	var dx := target.x - pos.x
	var dz := target.z - pos.y
	var yaw := atan2(-dx, -dz)
	var horiz := sqrt(dx * dx + dz * dz)
	var pitch := atan2(target.y - eye_y, maxf(horiz, 0.05))
	main.call("_debug_look", rad_to_deg(yaw), rad_to_deg(pitch), pos.x, pos.y)


func _wait(seconds: float) -> void:
	var elapsed := 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func _shot(out_dir: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [out_dir, label])
		print("SCREENSHOT %s %dx%d" % [label, img.get_width(), img.get_height()])
	else:
		print("SCREENSHOT %s FAILED (no image)" % label)


func _dump_diagnostics(main: Node, out_dir: String) -> void:
	## Logs the state of the game and saves the raw 3D render (no HUD).
	var vp: SubViewport = main.get("_subvp")
	if vp != null and is_instance_valid(vp):
		await RenderingServer.frame_post_draw
		var vimg: Image = vp.get_texture().get_image()
		if vimg != null:
			vimg.save_png("%s/raw_game.png" % out_dir)
			print("RAW_GAME size=%s" % str(vimg.get_size()))
		else:
			print("RAW_GAME no image")
	var cam: Camera3D = main.get("_cam_hero")
	if cam != null and is_instance_valid(cam):
		print("HERO_CAM pos=%s rot=%s fov=%.1f current=%s" % [str(cam.global_position), str(cam.global_rotation_degrees), cam.fov, str(cam.current)])
	if main.has_method("_build_version"):
		print("BUILD %s" % str(main.call("_build_version")))
	for key in ["_score", "_shots", "_hits", "_paint_idx", "_view_mode", "_walk_pos", "_stick_vec"]:
		print("STATE %s = %s" % [key, str(main.get(key))])
	var tg: Variant = main.get("_targets")
	if tg is Array:
		print("TARGETS n=%d" % (tg as Array).size())
	var holder: Node = main.get("_world_holder")
	if holder != null and is_instance_valid(holder):
		var meshes := 0
		var sprites := 0
		for ch in holder.get_children():
			if ch is MeshInstance3D:
				meshes += 1
			elif ch.has_meta("sprite"):
				sprites += 1
		print("WORLD meshes=%d paper_sprites=%d" % [meshes, sprites])


func _probe_renderer(out_dir: String) -> void:
	## Renders two solid quads with MeshInstance3D and checks the pixels landed
	## in the viewport. If this fails, 3D rendering does not work on the current
	## display/rendering driver.
	var probe := SubViewport.new()
	probe.size = Vector2i(256, 256)
	probe.own_world_3d = true
	probe.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(probe)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0
	cam.position = Vector3(0.0, 0.0, 3.0)
	probe.add_child(cam)
	cam.current = true

	var mi := MeshInstance3D.new()
	mi.mesh = _solid_quad(1.4, 1.4)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.9, 0.2, 0.2)
	mi.material_override = mat
	probe.add_child(mi)

	# second quad further away: if depth testing works, the red one wins
	var mi2 := MeshInstance3D.new()
	mi2.mesh = _solid_quad(1.0, 1.0)
	var mat2 := StandardMaterial3D.new()
	mat2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat2.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat2.albedo_color = Color(0.1, 0.8, 0.2)
	mi2.material_override = mat2
	mi2.position = Vector3(0.0, 0.0, -1.0)
	probe.add_child(mi2)

	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := probe.get_texture().get_image()
	if img == null:
		print("RENDER_PROBE no image from SubViewport")
		return
	img.save_png(out_dir + "/probe.png")
	var center := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	print("RENDER_PROBE center=(%.2f, %.2f, %.2f) alpha=%.2f" % [center.r, center.g, center.b, center.a])
	if center.r > 0.6 and center.g < 0.4:
		print("RENDER_PROBE OK: 3D rendering works, depth test OK")
	elif center.g > 0.6 and center.r < 0.4:
		print("RENDER_PROBE depth order looks wrong (green quad in front)")
	else:
		print("RENDER_PROBE NOTOK: nothing rendered (got background)")


func _solid_quad(w: float, h: float) -> ArrayMesh:
	var v := PackedVector3Array([
		Vector3(-w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, h * 0.5, 0.0),
		Vector3(-w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, h * 0.5, 0.0), Vector3(-w * 0.5, h * 0.5, 0.0),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
