extends SceneTree
## Screenshots of real play: xvfb-run godot --fixed-fps 60 -s tests/shot.gd -- <folder> <menu|hangar|set|chase|fight|boom|cockpit|touch|win> [jet]
func _init() -> void:
	var a := OS.get_cmdline_user_args(); seed(5); var g: Node3D = load("res://main.tscn").instantiate(); root.add_child(g); await process_frame
	RenderingServer.render_loop_enabled = false # nothing here uses GPU particles, so undrawn frames lose nothing
	if a.size() > 2: Data.jet = a[2]
	var b: Battle = g.b; var n := a[1]; var steps := 30
	if n == "hangar" or n == "set": g.menu.go(n)
	elif n == "win": b.start(); b.mode = "win"; g.menu.open("win")
	elif n != "menu":
		g._action("start"); g.set_process(false); var p := b.player; steps = 0; if n == "touch": g.touch.used = true
		for i in 3000:
			var e := b.tgt; var d := p.fwd
			if e: d = (b.lead(p, e) - p.pos).normalized()
			if Battle.ground_danger(p) > 0: d = (Vector3(p.fwd.x, 0, p.fwd.z).normalized() + Vector3.UP).normalized()
			Battle.fly_toward(p, d); p.throttle = 1; p.ab = n in ["chase", "touch"]
			var near := e != null and e.pos.distance_to(p.pos) < 900
			if n in ["boom", "chase", "touch"] and b.lock >= 1 and b.missiles.is_empty(): b.shoot()
			if near and n in ["fight", "cockpit"] and p.fwd.angle_to(d) < .1: b.fire_gun(p, 1 / 60.0, e, .0035, .02)
			if n == "cockpit": g.view = 2
			b.update(1 / 60.0); g.fx.step(1 / 60.0); g._camera(1 / 60.0); p.hp = 100
			if n in ["chase", "touch"] and b.missiles.size() > 0 and b.missiles[0].age > .7: break
			if n in ["fight", "cockpit"] and near and e.pos.distance_to(p.pos) < 420 and p.fwd.angle_to(e.pos - p.pos) < .25: break
			if n == "boom" and b.kills > 0 and b.time > 0: for k in 14: b.update(1 / 60.0); g.fx.step(1 / 60.0); g._camera(1 / 60.0)
			if n == "boom" and b.kills > 0: cam_at(g, b); break
		print(n, " after ", snappedf(b.time, .1), " s, speed ", int(p.speed)); g._overlay(1); g.world.follow(g.cam, .01); g.hud.visible = true; g.touch.visible = g.touch.used; g.hud.small = g.touch.used; g.over_mat.set_shader_parameter("fade", 0.0)
	for i in steps: await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/s_%s.png" % [a[0], n]); quit()

func cam_at(g: Node3D, b: Battle) -> void: # look at the falling jet from close by
	for e in b.enemies: if not e.alive: g.cam.position = e.pos + Vector3(60, 12, 70); g.cam.look_at(e.pos); g.cam.fov = 55
