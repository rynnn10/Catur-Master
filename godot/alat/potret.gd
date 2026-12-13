extends SceneTree
# Membuat potret karakter untuk layar pilihan: godot --path godot --resolution 220x220 --script alat/potret.gd

func _init() -> void:
	root.transparent_bg = true
	var camera := Camera3D.new()
	camera.fov = 30
	root.add_child.call_deferred(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	root.add_child.call_deferred(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.8)
	root.add_child.call_deferred(env)
	for name in ["pria", "wanita", "petani", "petualang", "wanita2"]:
		var model: Node3D = load("res://models/%s.glb" % name).instantiate()
		root.add_child.call_deferred(model)
		await model.ready
		camera.look_at_from_position(Vector3(0, 1.55, 1.75), Vector3(0, 1.48, 0))
		camera.current = true
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://models/%s.png" % name)
		model.queue_free()
	quit()
