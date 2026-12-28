shader_type sky;
render_mode use_debanding;
uniform vec3 sun_dir = vec3(-.6, .29, -.745);
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable;
void sky() {
	vec3 d = EYEDIR; float y = max(d.y, 0.), m = dot(d, sun_dir), az = dot(normalize(d.xz + 1e-5), normalize(sun_dir.xz)) * .5 + .5;
	vec3 zen = vec3(.05, .145, .37), mid = vec3(.2, .38, .66), hor = mix(vec3(.46, .56, .68), vec3(.98, .70, .45), pow(az, 3.));
	vec3 c = mix(mid, zen, 1. - exp(-y * 2.9)); c = mix(c, hor, exp(-y * 7.5));
	float mu = max(m, 0.); c += vec3(1., .66, .36) * (pow(mu, 7.) * .17 + pow(mu, 70.) * .38 + pow(mu, 900.) * 1.1);
	if (y > .015) { // thin high cloud
		vec2 p = d.xz / (y + .08); float a = texture(detail_map, p * vec2(.045, .11) + .2).g, b = texture(detail_map, p * vec2(.16, .43)).a, w = smoothstep(.5, .85, a * .72 + b * .32) * smoothstep(.015, .2, y);
		c = mix(c, vec3(.92, .88, .85) + vec3(1., .6, .3) * pow(mu, 9.) * .7, w * .5);
	}
	if (!AT_CUBEMAP_PASS) c += vec3(1., .86, .66) * smoothstep(.99985, .99994, m) * 60.;
	if (d.y < 0.) c = mix(hor, vec3(.10, .15, .20), smoothstep(0., .25, -d.y)); // what reflections see below the horizon
	COLOR = c;
}
