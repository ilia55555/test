shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "land.gdshaderinc"
// Real volumetric cumulus: the view ray is marched through a layer you can fly into
uniform sampler3D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform int steps = 44;
uniform int light_steps = 4;
uniform float far_limit = 30000.;
uniform vec3 sun_col = vec3(1., .82, .6);
const float LO = 1350., HI = 3100.;
void vertex() { POSITION = vec4(VERTEX.xy * 2., 1., 1.); }
const mat3 R1 = mat3(vec3(.0, .8, .6), vec3(-.8, .36, -.48), vec3(-.6, -.48, .64)); // turned, so the tiles never line up with the view
float dens(vec3 p, float fine) {
	float y = (p.y - LO) / (HI - LO); if (y < 0. || y > 1.) return 0.;
	float cv = cover_at(p.xz); if (cv < .02) return 0.;
	vec3 q = p + vec3(cloud_time * 9., 0., cloud_time * 4.); float n = textureLod(noise_map, q / vec3(3700., 1700., 3700.), 0.).r;
	float top = cv * (.3 + .75 * smoothstep(.2, .75, n)); // every tower ends at its own height
	float shape = smoothstep(0., .06, y) * (1. - smoothstep(top * .45, top, y)); if (shape < .02) return 0.;
	float d = shape * smoothstep(0., .45, cv) - (1. - n) * .72; if (d < 0.) return 0.;
	vec3 r = R1 * q; d -= (1. - textureLod(noise_map, r / 1330., 0.).g) * .24 * (1. - d); if (fine > .01) d -= (1. - textureLod(noise_map, R1 * r / 430. + vec3(0., cloud_time * .004, 0.), 0.).g) * .17 * fine;
	return clamp(d * 3.2, 0., 1.);
}
float rnd(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	float dz = texture(depth_tex, SCREEN_UV).r; vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., max(dz, 1e-7), 1.); vec3 vp = v.xyz / v.w;
	float end = dz <= 1e-7 ? 1e6 : length(vp); vec3 ro = CAMERA_POSITION_WORLD, rd = normalize(mat3(INV_VIEW_MATRIX) * normalize(vp));
	float a = (LO - ro.y) / rd.y, b = (HI - ro.y) / rd.y; if (abs(rd.y) < 1e-4) { a = -1e6; b = 1e6; if (ro.y < LO || ro.y > HI) b = -1.; }
	float t0 = max(min(a, b), 0.), t1 = min(min(max(a, b), end), far_limit); if (t1 <= t0) discard;
	float mu = dot(rd, sun_dir), ph = mix(.75 / pow(1.65 - 1.28 * mu, 1.5) * .55, .32, .45), dith = rnd(FRAGCOORD.xy + floor(fract(TIME) * 60.) * 7.13);
	float len = t1 - t0, T = 1., near_step = 38. + min(len, 14000.) / float(steps) * .3; vec3 L = vec3(0.); float t = t0 + near_step * dith, dsum = 0., wsum = 0.; int empty = 0;
	bool inside = false;
	for (int i = 0; i < steps * 2; i++) {
		if (t > t1 || T < .02) break; float big = near_step * (.96 + t / 4400.), st = big * .4, fine = 1. - smoothstep(1500., 8000., t); float d = dens(ro + rd * t, fine);
		if (d <= .003) { if (++empty > 2) inside = false; t += inside ? st : big; continue; }
		if (!inside) { // find the real edge first: a jittered hit would show as grain
			if (i > 0) { float lo = max(t - big, t0), hi = t; for (int k = 0; k < 5; k++) { float m = (lo + hi) * .5; if (dens(ro + rd * m, fine) > .003) hi = m; else lo = m; } t = hi + st * (.35 + .3 * dith); }
			inside = true; d = dens(ro + rd * t, fine);
		}
		empty = 0; vec3 p = ro + rd * t;
		float od = 0., s = 70.; vec3 q = p; for (int k = 0; k < light_steps; k++) { q += sun_dir * s; od += dens(q, 0.) * s; s *= 1.9; }
		float y = clamp((p.y - LO) / (HI - LO), 0., 1.), sunl = exp(-od * .011) * .95 + exp(-od * .0022) * .24, pow_ = 1. - exp(-d * 5.) * .6;
		vec3 amb = mix(vec3(.17, .21, .28), vec3(.42, .52, .68), sqrt(y)) * .62; vec3 c = sun_col * sunl * ph * 3.4 * pow_ + amb;
		float tr = exp(-d * .013 * min(st, t1 - t + 1.)); L += T * (1. - tr) * c; dsum += t * T * (1. - tr); wsum += T * (1. - tr); T *= tr;
		t += st;
	}
	float al = 1. - T, dm = wsum > 0. ? dsum / wsum : 0., hz = 1. - exp(-pow(dm / 17000., 1.6)); float az = dot(normalize(rd.xz + 1e-5), normalize(sun_dir.xz)) * .5 + .5;
	vec3 fog = mix(vec3(.42, .52, .65), vec3(.93, .69, .47), pow(az, 3.)); L = mix(L, fog * al, hz); float fade = 1. - smoothstep(far_limit * .55, far_limit, dm);
	ALBEDO = L * fade; ALPHA = al * fade;
}
