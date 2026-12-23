// Comic dusk sky: a painted gradient, flat banded clouds lit from below by the sunset,
// a big halo around the sun, and stars and a moon that come out as night falls.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.16, 0.12, 0.42);
uniform vec3 mid_color : source_color = vec3(0.62, 0.32, 0.6);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.56, 0.42);
uniform vec3 cloud_color : source_color = vec3(0.42, 0.26, 0.52);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.6, 0.5);
uniform float night = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
	c = mix(c, top_color, smoothstep(0.16, 0.62, h));
	float sun = LIGHT0_ENABLED ? max(dot(d, LIGHT0_DIRECTION), 0.0) : 0.0;
	c += horizon_color * pow(sun, 6.0) * 0.22;
	if (!AT_CUBEMAP_PASS) {
		// Stars sit behind the clouds and fade toward the horizon.
		vec2 sp = d.xz / (abs(d.y) + 0.35) * 70.0;
		float st = hash(floor(sp));
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + st * 90.0);
		float dotp = 1.0 - smoothstep(0.05, 0.22, length(fract(sp) - 0.5));
		c += vec3(1.0, 0.95, 0.85) * step(0.965, st) * dotp * tw * smoothstep(0.18, 0.5, h) * (0.35 + 0.65 * night);
		vec3 md = normalize(vec3(-0.45, 0.42, -0.78));
		float m = dot(d, md);
		float disc = smoothstep(0.99855, 0.99875, m);
		c = mix(c, vec3(1.0, 0.96, 0.86), disc);
		c += vec3(0.5, 0.45, 0.6) * pow(max(m, 0.0), 180.0) * 0.35;
	}
	if (d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.16) * 1.15 + vec2(TIME * 0.006, 0.0);
		uv.x *= 0.6;
		float n = fbm(uv);
		float edge = fbm(uv + LIGHT0_DIRECTION.xz * 0.12);
		float mask = smoothstep(0.5, 0.535, n) * smoothstep(0.02, 0.12, d.y) * (1.0 - smoothstep(0.55, 0.95, d.y));
		// Two flat tones, like cut paper: a lit underside and a shaded body.
		float lit = smoothstep(0.0, 0.03, n - edge + 0.01);
		vec3 cc = mix(cloud_color, cloud_lit, lit * (0.55 + 0.45 * pow(sun, 2.0)));
		c = mix(c, cc, mask * 0.85);
	}
	COLOR = c;
}
