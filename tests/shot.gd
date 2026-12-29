extends Node3D
## Takes pictures of the world. Arguments after --: out folder, then views "name:x,y,z:tx,ty,tz:hour:weather".
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var w: Node3D = load("res://world.tscn").instantiate()
	add_child(w)
	var cam := Camera3D.new()
	cam.far = 12000
	cam.near = 0.1
	cam.fov = 60
	add_child(cam)
	cam.current = true
	w.get_node("Sky").changing = false
	w.get_node("Sky").day_minutes = 0
	# Software rendering is slow: draw only the frames that count
	RenderingServer.render_loop_enabled = false
	while not w.get_node("City").finished():
		await get_tree().process_frame
	print("city ", Time.get_ticks_msec())
	for v in a.slice(1):
		var p := v.split(":")
		var e := p[1].split_floats(",")
		var t := p[2].split_floats(",")
		cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]))
		var s := w.get_node("Sky")
		s.weather = int(p[4])
		s._now = s.LOOKS[s.weather].duplicate()
		s.hour = float(p[3])
		for i in 60:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(a[0] + "/" + p[0] + ".png")
		RenderingServer.render_loop_enabled = false
		print(p[0], " ", Time.get_ticks_msec(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
