shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float k;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(h(i), h(i + vec2(1., 0.)), f.x), mix(h(i + vec2(0., 1.)), h(i + 1.), f.x), f.y); }
void fragment() { float a = UV.x * 22., n = vn(vec2(a, UV.y * 5. - TIME * 9.)) * .6 + vn(vec2(a * 3., UV.y * 11. + TIME * 13.)) * .4; float f = abs(dot(NORMAL, VIEW));
	ALBEDO = vec3(.93, .95, 1.); ALPHA = smoothstep(0., .5, UV.y) * smoothstep(1., .8, UV.y) * (.3 + .9 * n) * k * .3 * (1. - f * .6); }
