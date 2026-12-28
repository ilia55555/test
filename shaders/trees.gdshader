shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "land.gdshaderinc"
// A square of trees that follows the camera: every tree finds its own spot and height on the GPU
uniform int side = 160;
uniform float gap = 14.;
uniform float size = 1.;
uniform vec2 centre;
uniform float inner = 0.;
varying vec3 tint; varying float sun_vis; varying float sky_vis;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() {
	vec2 c = floor(centre / gap) + vec2(float(INSTANCE_ID % side), float(INSTANCE_ID / side)) - float(side / 2);
	float a = hash(c), b = hash(c + 71.3), k = hash(c + 19.7); vec2 p = (c + vec2(a, b)) * gap;
	float f = textureLod(mask_map, land_uv(p), 0.).b, r = max(abs(p.x - centre.x), abs(p.y - centre.y)), R = float(side / 2) * gap;
	float on = step(.2 + k * .6, f) * (1. - smoothstep(R * .82, R * .98, r)) * smoothstep(inner * .8, inner, r + .01) ;
	float s = size * (.65 + .75 * b) * on, w = (.8 + .5 * a), an = a * 6.283, ca = cos(an), sa = sin(an);
	vec3 v = VERTEX * vec3(w, 1., w) * s; v.xz = mat2(vec2(ca, sa), vec2(-sa, ca)) * v.xz; NORMAL.xz = mat2(vec2(ca, sa), vec2(-sa, ca)) * NORMAL.xz;
	vec2 l = textureLod(light_map, land_uv(p), 0.).ra; float h = land_h(p);
	VERTEX = v + vec3(p.x, h - .4, p.y); if (on < .02) VERTEX = vec3(p.x, -500., p.y);
	tint = mix(vec3(.028, .05, .018), vec3(.085, .095, .03), k * k) * (.35 + .8 * UV.y) * 1.25; sun_vis = l.x * cloud_shadow(VERTEX); sky_vis = l.y;
}
void fragment() { ALBEDO = tint; ROUGHNESS = .95; SPECULAR = .1; AO = sky_vis * .9; if (!FRONT_FACING) NORMAL = -NORMAL; }
void light() {
	float w = dot(NORMAL, LIGHT); DIFFUSE_LIGHT += (clamp(w * .75 + .25, 0., 1.) + .25 * pow(clamp(-dot(VIEW, LIGHT), 0., 1.), 4.)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_vis : 1.) * LIGHT_COLOR / PI;
}
