extends SceneTree
## Plays the stage without a screen: godot --headless --fixed-fps 60 -s tests/bot.gd -- <games> <seed> [jet] [level]
func _init() -> void:
	var a := OS.get_cmdline_user_args(); var games := int(a[0]) if a else 4; seed(int(a[1]) if a.size() > 1 else 1); World.load_heights(); Fx.setup()
	Data.jet = a[2] if a.size() > 2 else "f22"; Data.level = int(a[3]) if a.size() > 3 else 1; var wins := 0
	for g in games:
		var b := Battle.new(); root.add_child(b); b.start(); var t := 0.0; var st := {fl = 0, em = 0, loc = 0, mx = 0.0}; var was := 0
		while b.mode in ["play", "dead"] and t < 300:
			var p := b.player; t += 1 / 60.0
			if p.alive:
				if p.loc > 0: p.in_pitch = 0; p.in_roll = 0; p.in_yaw = 0; p.ab = false
				else:
					var inc: Battle.Missile = null; for k in b.missiles: if not k.mine and k.tgt is Aircraft and k.tgt == p: inc = k
					var d := p.fwd
					if b.tgt: d = (b.lead(p, b.tgt) - p.pos).normalized()
					if inc and inc.pos.distance_to(p.pos) < 1500: d = inc.dir.cross(Vector3.UP).normalized() * signf(p.right.dot(inc.dir.cross(Vector3.UP)) + .01); if inc.pos.distance_to(p.pos) < 900: b.flare()
					var danger := Battle.ground_danger(p)
					if danger > 0: d = Vector3(p.fwd.x, 0, p.fwd.z).normalized() * .8 + Vector3.UP * (.5 + danger)
					Battle.fly_toward(p, d.normalized()); if p.gz > .5: p.in_pitch *= .5
					p.throttle = 1.0 if p.speed < 260 else .6; p.ab = b.tgt != null and b.tgt.pos.distance_to(p.pos) > 2500
					if b.lock >= 1 and not b.missiles.any(func(m): return m.mine): b.shoot()
					if b.tgt and b.tgt.pos.distance_to(p.pos) < 900 and p.fwd.angle_to(b.lead(p, b.tgt) - p.pos) < .05: b.fire_gun(p, 1 / 60.0, b.tgt, .0035, .04)
			b.update(1 / 60.0); st.em = maxi(st.em, b.missiles.filter(func(m): return not m.mine).size()); st.mx = maxf(st.mx, p.load)
			var l := int(p.loc > 0); st.loc += int(l > was); was = l
		wins += int(b.won); print("%s %.0fs kills %d hp %.0f ammo %d flares %d maxG %.1f loc %d enemy-missiles %d" % [b.mode, t, b.kills, b.player.hp, b.ammo, b.cm, st.mx, st.loc, st.em]); b.free()
	print("won %d of %d" % [wins, games]); quit()
