shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "land.gdshaderinc"
uniform float half_cells = 68.;
varying vec3 wp; varying float sun_vis;

void vertex() {
	float cell = length(MODEL_MATRIX[0].xyz);
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
	float edge = max(abs(VERTEX.x), abs(VERTEX.z)), m = smoothstep(half_cells * .74, half_cells * .92, edge);
	vec2 odd = fract(floor(p / cell + .5) * .5) * 2.; // slide odd vertices onto the coarser ring
	p -= odd * cell * m;
	float h = land_h(p);
	VERTEX.xz = (p - MODEL_MATRIX[3].xz) / cell; VERTEX.y = h; wp = vec3(p.x, h, p.y); NORMAL = vec3(0., 1., 0.);
}
float rk(vec2 p) { return texture(detail_map, p).r; }
void fragment() {
	vec4 m = texture(mask_map, land_uv(wp.xz)); vec2 l = texture(light_map, land_uv(wp.xz)).ra;
	vec3 n; n.xz = m.xy * 2. - 1. + .004; n.y = sqrt(max(.02, 1. - dot(n.xz, n.xz)));
	float dist = length(wp - CAMERA_POSITION_WORLD), slope = 1. - n.y, h = wp.y, flow = m.a;
	float big = texture(detail_map, wp.xz / 3100.).g, mid = texture(detail_map, wp.xz / 610.).g, near = 1. - smoothstep(150., 1500., dist), mic = 1. - smoothstep(30., 320., dist);
	float gr = texture(detail_map, wp.xz / 43.).b;
	// rock seen from the side it faces, so cliffs do not smear
	vec2 su = abs(n.x) > abs(n.z) ? wp.zy : wp.xy; float side = smoothstep(.18, .5, slope);
	vec2 u1 = mix(wp.xz, su, step(.5, side)) / 260., u2 = mix(wp.xz, su, step(.5, side)) / 37.;
	float r1 = rk(u1), r2 = rk(u2); float e = .004;
	vec2 g1 = vec2(rk(u1 + vec2(e, 0.)) - r1, rk(u1 + vec2(0., e)) - r1) / e * .05, g2 = vec2(rk(u2 + vec2(e, 0.)) - r2, rk(u2 + vec2(0., e)) - r2) / e * .045 * near;
	float rocky = smoothstep(.13, .3, slope + (r1 - .5) * .16 + (mid - .5) * .1 + smoothstep(900., 1700., h) * .16);
	float shore = 1. - smoothstep(3., 11. + big * 9., h + (gr - .5) * 3.);
	float snow = smoothstep(1500., 1950., h + (mid - .5) * 500.) * (1. - smoothstep(.22, .5, slope + (r1 - .5) * .22));
	vec3 grass = mix(vec3(.105, .118, .04), vec3(.235, .195, .085), smoothstep(.32, .72, big * .6 + mid * .4));
	grass = mix(grass, vec3(.075, .1, .03), smoothstep(.35, .8, flow) * .75) * (.72 + .56 * gr);
	vec3 wood = mix(vec3(.022, .038, .016), vec3(.05, .066, .024), mid) * (.55 + .9 * mix(gr, texture(detail_map, wp.xz / 150.).b, .5));
	vec3 rock = mix(vec3(.15, .125, .105), vec3(.36, .315, .27), r1 * .65 + r2 * .35) * mix(vec3(1.), vec3(1.12, .95, .82), smoothstep(.4, .7, big));
	rock *= .82 + .3 * texture(detail_map, vec2(su.y / 90. + mid * .3, .2)).g; // faint strata
	vec3 scree = vec3(.27, .235, .19) * (.75 + .5 * gr);
	vec3 c = mix(grass, wood, smoothstep(.25, .6, m.b + (gr - .5) * .35));
	c = mix(c, scree, smoothstep(.62, .9, flow) * smoothstep(60., 300., h) * .6);
	c = mix(c, mix(scree, grass, .4), smoothstep(700., 1200., h) * .75);
	c = mix(c, rock, rocky);
	c = mix(c, vec3(.52, .43, .29) * (.85 + .3 * gr), shore * (1. - rocky));
	c *= mix(1., .55, (1. - smoothstep(.0, 2.2, h)) * shore); // wet sand
	c = mix(c, vec3(.78, .82, .88), snow);
	float bump = mix(.25, 1., rocky) * (1. - snow * .8) * (1. - shore * .8);
	vec3 t = normalize(cross(vec3(0., 0., 1.), n)); vec3 b = cross(n, t); vec2 g = (g1 * .75 + g2 * .55) * bump;
	g += (vec2(texture(detail_map, wp.xz / 9. + .01).b, texture(detail_map, wp.xz / 9. + vec2(.5, .51)).b) - .5) * .5 * mic * (1. - snow);
	n = normalize(n - t * g.x - b * g.y);
	ALBEDO = c; ROUGHNESS = mix(.96, .72, snow); SPECULAR = .25 * (1. - shore * .5) ; AO = mix(l.y, 1., .15) * mix(1., .55 + .45 * r1, rocky); AO_LIGHT_AFFECT = .25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz); sun_vis = l.x * cloud_shadow(wp);
}
void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0., 1.) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_vis : 1.);
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	vec3 hv = normalize(LIGHT + VIEW); SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0., 1.), 24.) * d * LIGHT_COLOR * .03 * SPECULAR_AMOUNT;
}
