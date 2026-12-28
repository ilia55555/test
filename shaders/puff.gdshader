shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
uniform float now;
uniform vec3 sun_dir;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform bool soft = true;
varying flat vec4 d; varying flat vec4 ex; varying float age; varying float vz; varying float rad;
void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz, s = MODEL_MATRIX[1].xyz, l = MODEL_MATRIX[2].xyz; float t = now - l.y; age = t / max(l.x, .01); d = COLOR; ex = INSTANCE_CUSTOM;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1. - exp(-s.z * t)) / max(s.z, .05); p.y -= ex.g * t * t * 7.; float r = mix(s.x, s.y, 1. - pow(1. - clamp(age, 0., 1.), 2.2));
	vec3 v = (VIEW_MATRIX * vec4(p, 1.)).xyz; vec2 q = VERTEX.xy; float a = ex.b * 40. + age * (ex.b - .5) * 1.5;
	if (ex.g > .5) { vec3 dv = mat3(VIEW_MATRIX) * vel * .012; vec2 ax = normalize(dv.xy + 1e-4); q = ax * q.y * (r + min(length(dv.xy), 2.5)) + vec2(-ax.y, ax.x) * q.x * r; } else q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q * r;
	v.xy += q; if (age < 0. || age >= 1.) v = vec3(0., 0., 10.); VERTEX = v; vz = v.z; rad = r; NORMAL = vec3(0., 0., 1.);
}
void fragment() {
	vec2 u = UV * 2. - 1.; float r2 = dot(u, u); if (r2 > 1.) discard; float g = max(max(d.r, d.g), d.b);
	if (ex.g > .5) { float k = pow(1. - r2, 2.) * (1. - age) * d.a; ALBEDO = d.rgb * k * (1.5 + ex.r * 2.); ALPHA = 0.; }
	else {
		float n = texture(noise_tex, UV * .16 + ex.b * vec2(7.3, 3.1)).g * .6 + texture(noise_tex, UV * .42 - ex.b * vec2(2.7, 9.1)).a * .55, k = smoothstep(0., .62, (1. - r2) * 1.05 + (n - .62) * 1.5 - age * .22) * smoothstep(1., .72, r2);
		float al = k * d.a * smoothstep(1., .45, age) * smoothstep(0., .03, age + .02); if (soft) { float z = texture(depth_tex, SCREEN_UV).r; vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.); al *= clamp((vz - q.z / q.w) / (rad * .6), 0., 1.); }
		al *= clamp((-vz - 1.) / 7., 0., 1.);
		vec3 sv = mat3(VIEW_MATRIX) * sun_dir, nn = normalize(vec3(u.x + (n - .6) * .9, -u.y + (n - .6) * .9, sqrt(1. - r2) * .8)); vec2 un = u; 
		float w = clamp(dot(nn, sv) * .5 + .5, 0., 1.), back = pow(clamp(-sv.z, 0., 1.), 5.);
		vec3 c = d.rgb * (vec3(.36, .43, .55) * (.7 + .3 * nn.y) + vec3(1.45, 1.22, .95) * w * w * (.6 + .4 * n) + vec3(1.1, .92, .7) * back * (1. - k) );
		float f = 1. - exp(vz * .00006); c = mix(c, vec3(.6, .64, .7), f);
		float h = clamp(ex.r * (1. - age * 1.5) * (.35 + n) - (1. - k) * .25, 0., 2.); vec3 fire = vec3(1., .33, .06) * h * 2.6 + vec3(.9, .62, .25) * pow(h, 3.) * 2.4;
		ALBEDO = c * al + fire * al; ALPHA = al;
	}
}
