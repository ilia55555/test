shader_type spatial;
render_mode cull_disabled;
// Paint for the placeholder jets: camouflage, panel lines, rivets and stains in body space. Supplied models keep their own textures.
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 a : source_color = vec3(.40, .43, .46); uniform vec3 b : source_color = vec3(.27, .30, .33); uniform vec3 belly : source_color = vec3(.44, .47, .5);
uniform float metal = .32;
varying vec3 o; varying vec3 on;
void vertex() { o = VERTEX; on = NORMAL; }
float ln(float x, float w) { float d = abs(fract(x) - .5) * 2.; float f = fwidth(x) * 2.; return smoothstep(1. - w - f, 1. - w * .4, d) * clamp(w * 3. / (f + 1e-4), 0., 1.); }
void fragment() {
	vec2 p = abs(on.y) > .55 ? o.xz : (abs(on.x) > .6 ? o.yz : o.xy); vec2 side = abs(on.y) > .55 ? vec2(1.) : vec2(1.4, 1.);
	float n = texture(detail_map, o.xz * .031 + .13).g * .7 + texture(detail_map, vec2(o.y, o.z) * .05).g * .3, g = texture(detail_map, p * .45).b, st = texture(detail_map, vec2(p.x * .8, p.y * .06)).b;
	vec3 c = mix(a, b, smoothstep(.47, .53, n)); c = mix(c, belly, smoothstep(-.2, -.6, on.y));
	vec2 cell = floor(p * vec2(.95, .62) * side); float tone = fract(sin(dot(cell, vec2(41.3, 17.9))) * 437.5); c *= .94 + .12 * tone;
	float l = max(ln(p.x * .95 * side.x, .014), ln(p.y * .62 + step(.5, fract(cell.x * .5)) * .3, .01)); c *= 1. - .3 * l;
	c *= .86 + .16 * g + .12 * st; c *= mix(1., .72, smoothstep(6., 9.5, o.z) * (.5 + .5 * g)); // soot near the nozzles
	ALBEDO = c; METALLIC = metal; ROUGHNESS = clamp(.42 + .2 * (g - .5) + .12 * tone + l * .2, .2, 1.); SPECULAR = .5; AO = 1. - .4 * l;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
