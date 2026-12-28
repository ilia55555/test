shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float ab; uniform float pow_; uniform float t;
void fragment() {
	float v = UV.y, f = abs(dot(NORMAL, VIEW)), core = pow(f, 1.6), fl = .85 + .15 * sin(t * 70. + v * 30.) ;
	float dia = pow(.5 + .5 * cos(v * 34. - .4), 3.) * exp(-v * 3.2), body = pow(1. - v, 1.7);
	vec3 a = (vec3(1., .3, .07) * body * .55 + vec3(.25, .3, 1.) * pow(1. - v, 6.) * .5 + vec3(1., .6, .28) * dia * 1.5) * core * fl;
	vec3 dry = vec3(1., .4, .16) * pow(1. - v, 14.) * core * pow_ * .7;
	ALBEDO = a * ab * 1.5 + dry; ALPHA = 1.;
}
