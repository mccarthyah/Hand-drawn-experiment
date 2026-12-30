extends Node
## Automated screenshot harness for The Paper Valley.
##
## Run (needs a real renderer, e.g. under xvfb-run):
##   godot --path . res://screenshot.tscn -- <out_dir>
##
## Loads res://main.tscn with the intro skipped, lets the world run, then saves
## PNGs of the whole window at a few window sizes (landscape 3-pane split and
## narrow 2x2 split), plus one textured-mesh triangle to prove whether 3D
## rendering works at all on this machine.

const SHOTS := [
	# [label, simulated seconds, window size]
	["wide_1280x720", 5.0, Vector2i(1280, 720)],
	["square_900x900", 2.0, Vector2i(900, 900)],
	["narrow_540x960", 2.0, Vector2i(540, 960)],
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
	if main.has_method("_finish_intro"):
		main.call("_finish_intro")

	var win := get_window()
	for shot in SHOTS:
		var label: String = shot[0]
		var seconds: float = shot[1]
		var size: Vector2i = shot[2]
		win.size = size
		await get_tree().process_frame
		await get_tree().process_frame
		var elapsed := 0.0
		while elapsed < seconds:
			await get_tree().process_frame
			elapsed += get_process_delta_time()
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img != null:
			img.save_png("%s/%s.png" % [out_dir, label])
			print("SCREENSHOT %s %dx%d" % [label, img.get_width(), img.get_height()])
		else:
			print("SCREENSHOT %s FAILED (no image)" % label)
		if label == "wide_1280x720":
			await _dump_diagnostics(main, out_dir)
	print("SCREENSHOT_DONE")
	get_tree().quit(0)


func _dump_diagnostics(main: Node, out_dir: String) -> void:
	## Saves the raw texture of every SubViewport and logs camera / mesh facts so
	## the 3D panes can be inspected without any UI on top.
	# Snapshot the SubViewports first: awaiting a frame can let the view layer be
	# rebuilt (window resize), which would free the containers mid-iteration.
	var vps: Array = []
	for cl in main.get_children():
		if cl is CanvasLayer and is_instance_valid(cl):
			for c in cl.get_children():
				if c is SubViewportContainer and c.get_child_count() > 0 and c.get_child(0) is SubViewport:
					vps.append(c.get_child(0))
	var idx := 0
	for vpv in vps:
		if not is_instance_valid(vpv):
			idx += 1
			continue
		var vp: SubViewport = vpv
		await RenderingServer.frame_post_draw
		if not is_instance_valid(vp):
			idx += 1
			continue
		var vimg: Image = vp.get_texture().get_image()
		if vimg != null:
			vimg.save_png("%s/raw_vp_%d.png" % [out_dir, idx])
			print("RAW_VP %d size=%s tex=%s" % [idx, str(vimg.get_size()), str(vp.get_texture().get_size())])
		else:
			print("RAW_VP %d no image" % idx)
		idx += 1
	var cam: Camera3D = main.get("_cam_hero")
	if cam != null and is_instance_valid(cam):
		print("HERO_CAM pos=%s rot=%s fov=%.1f current=%s vp=%s" % [str(cam.global_position), str(cam.global_rotation_degrees), cam.fov, str(cam.current), str(cam.get_viewport().get_visible_rect().size)])
		for wz in [Vector3(0, 0, 15), Vector3(0, 0, 0), Vector3(0, 0, -10), Vector3(0, 0, -25), Vector3(0, 0, -40), Vector3(0, 5, -10)]:
			print("  unproject %s -> %s" % [str(wz), str(cam.unproject_position(wz))])
	var cam_pip: Camera3D = main.get("_cam_pip")
	if cam_pip != null and is_instance_valid(cam_pip):
		print("PIP_CAM pos=%s rot=%s vp=%s" % [str(cam_pip.global_position), str(cam_pip.global_rotation_degrees), str(cam_pip.get_viewport().get_visible_rect().size)])
	var n := 0
	for ch in main.get_children():
		if ch is MeshInstance3D and is_instance_valid(ch):
			var mi: MeshInstance3D = ch
			var mat := mi.material_override as StandardMaterial3D
			var tex_size := Vector2.ZERO
			if mat != null and mat.albedo_texture != null and mat.albedo_texture.get_rid().is_valid():
				tex_size = mat.albedo_texture.get_size()
			print("MESH %d pos=%s aabb=%s tex=%s shading=%d visible=%s" % [n, str(mi.global_position), str(mi.get_aabb()), str(tex_size), (mat.shading_mode if mat != null else -1), str(mi.visible)])
			n += 1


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
