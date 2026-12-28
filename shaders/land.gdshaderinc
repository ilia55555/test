// Shared by terrain, trees and water. The map is 2048 x 2048 samples, 20 m apart, centred on the origin.
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D mask_map : filter_linear_mipmap_anisotropic, repeat_disable; // normal x, normal z, forest, water flow
uniform sampler2D light_map : filter_linear_mipmap, repeat_disable;            // sun visibility, sky visibility
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable; // rock, soft, grain, waves
uniform vec3 sun_dir = vec3(-.6, .29, -.745);
uniform float cloud_cover = .5;
uniform float cloud_time = 0.;

float land_h(vec2 p) {
	vec2 q = clamp(p / 20. + 1024., vec2(0.), vec2(2046.9)); ivec2 i = ivec2(floor(q)); vec2 f = q - vec2(i);
	float a = texelFetch(height_map, i, 0).r, b = texelFetch(height_map, i + ivec2(1, 0), 0).r, c = texelFetch(height_map, i + ivec2(0, 1), 0).r, d = texelFetch(height_map, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
vec2 land_uv(vec2 p) { return (p / 20. + 1024.5) / 2048.; }
float cover_at(vec2 p) { // where cumulus stands, 0..1
	p += vec2(cloud_time * 9., cloud_time * 4.);
	float a = textureLod(detail_map, p / 26000., 1.).g * .62 + textureLod(detail_map, p / 7300. + .37, 1.).g * .38;
	return smoothstep(1. - cloud_cover, 1. - cloud_cover + .2, a);
}
float cloud_shadow(vec3 p) { return 1. - .62 * cover_at(p.xz + sun_dir.xz / sun_dir.y * max(1500. - p.y, 0.)); }
