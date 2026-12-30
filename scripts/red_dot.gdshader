shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(1.0, 0.02, 0.01);
uniform float size = 0.0024;                     // radians
varying vec3 ray;
void vertex() { ray = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz; }
void fragment() {
	float off = length(ray.xy) / max(-ray.z, 0.0001);
	float dot_ = 1.0 - smoothstep(size * 0.7, size * 1.1, off); float glow = exp(-off / size * 0.9) * 0.45;
	float disk = 1.0 - smoothstep(0.46, 0.5, distance(UV, vec2(0.5)));
	float a = clamp(dot_ + glow, 0.0, 1.0);
	ALBEDO = mix(vec3(0.10, 0.16, 0.20), color * (1.0 + 0.6 * dot_), a);
	ALPHA = max(a, 0.05) * disk;
}
