shader_type spatial;
render_mode cull_back;
#include "land.gdshaderinc"
uniform float time_s;
varying vec3 wp; varying float sun_vis;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
float wv(vec2 p) { return texture(detail_map, p).a; }
vec2 slope_at(vec2 p, float s, vec2 d) { float e = .003; vec2 u = p / s + d * time_s / s; float a = wv(u); return vec2(wv(u + vec2(e, 0.)) - a, wv(u + vec2(0., e)) - a) / (e * s); }
void fragment() {
	float dist = length(wp - CAMERA_POSITION_WORLD), depth = -land_h(wp.xz); vec2 p = wp.xz;
	float f1 = 1. - smoothstep(200., 1600., dist), f2 = 1. - smoothstep(1500., 9000., dist), f3 = 1. - smoothstep(9000., 26000., dist);
	vec2 g = slope_at(p, 61., vec2(3.1, 1.7)) * f1 * 1.0 + slope_at(p, 230., vec2(-4., 6.)) * f2 * 2.6 + slope_at(p, 1150., vec2(9., 5.)) * (f3 * .8 + .2) * 5.5;
	float calm = smoothstep(.3, .65, texture(detail_map, p / 7000.).g); g *= .65 + .6 * calm;
	vec3 n = normalize(vec3(-g.x, 1., -g.y)); vec3 V = normalize(CAMERA_POSITION_WORLD - wp);
	vec2 l = texture(light_map, land_uv(p)).ra; float sh = l.x * cloud_shadow(wp);
	float shallow = exp(-max(depth, 0.) * .11);
	vec3 c = mix(vec3(.006, .028, .05), vec3(.02, .16, .17), shallow); c = mix(c, vec3(.16, .2, .15), exp(-max(depth, 0.) * .8) * .7);
	float wob = texture(detail_map, p / 90. + time_s * .01).b;
	float foam = smoothstep(1.7, .1, depth + (wob - .5) * 2.4 + sin(time_s * .55 + depth * 1.6 + wob * 5.) * .45);
	float cap = smoothstep(.80, .95, texture(detail_map, p / 170. + vec2(time_s * .012, 0.)).a * (.75 + .35 * calm)) * f2 * smoothstep(4., 20., depth);
	foam = clamp(max(foam * .8, cap * .55), 0., 1.) * (.55 + .6 * texture(detail_map, p / 23.).b);
	ALBEDO = mix(c, vec3(.75), foam); METALLIC = 0.; SPECULAR = mix(.5, .1, foam);
	ROUGHNESS = mix(mix(.11, .3, smoothstep(500., 14000., dist)), .9, foam); NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	AO = mix(.5, 1., l.y); LIGHT_VERTEX = VERTEX; sun_vis = sh;
}
void light() {
	float s = LIGHT_IS_DIRECTIONAL ? sun_vis : 1., d = clamp(dot(NORMAL, LIGHT), 0., 1.) * ATTENUATION * s; DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, h), 0., 1.), q = nh * nh * (a * a - 1.) + 1., D = a * a / (PI * q * q), F = .02 + .98 * pow(1. - clamp(dot(h, VIEW), 0., 1.), 5.);
	SPECULAR_LIGHT += min(D * F * .25 * ATTENUATION * s, 2.8) * LIGHT_COLOR * SPECULAR_AMOUNT * step(0., LIGHT.y + 1.);
}
