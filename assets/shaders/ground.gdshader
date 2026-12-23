// Streets after rain: asphalt grain, cracks and patches, with puddles that mirror the city.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 base : source_color = vec3(0.17, 0.165, 0.22);
uniform float wet = 1.0;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float near = 1.0 - smoothstep(20.0, 60.0, length(VERTEX));
	float big = noise(p * 0.11) * 0.6 + noise(p * 0.31 + 7.0) * 0.4;
	float grain = hash(floor(p * 14.0));
	vec3 c = base * (0.88 + 0.24 * big);
	c *= 1.0 + (grain - 0.5) * 0.16 * near;
	// Repair patches and cracks.
	vec2 cell = floor(p / 7.0);
	vec2 q = fract(p / 7.0);
	float patch = step(0.86, hash(cell)) * step(0.15, q.x) * step(q.x, 0.62) * step(0.2, q.y) * step(q.y, 0.75);
	c *= 1.0 - patch * 0.2;
	float crack = abs(noise(p * 0.55 + 31.0) - 0.5);
	c *= 1.0 - (1.0 - smoothstep(0.0, 0.012, crack)) * 0.35 * near;
	float puddle = smoothstep(0.56, 0.62, noise(p * 0.16 + 3.0) * 0.7 + noise(p * 0.5) * 0.3) * wet;
	ALBEDO = mix(c, c * 0.6, puddle);
	ROUGHNESS = mix(0.52, 0.06, puddle);
	SPECULAR = mix(0.35, 0.75, puddle);
	vec2 r = vec2(noise(p * 3.0 + TIME * 0.4), noise(p * 3.0 - TIME * 0.35 + 9.0)) - 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(r.x * 0.025, 1.0, r.y * 0.025)), 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.4, 0.6, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(0.4, 1.0, lit);
	} else {
		float a = ATTENUATION * max(ndl, 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (smoothstep(0.02, 0.05, a) * 0.22 + smoothstep(0.12, 0.17, a) * 0.3 + a * 0.6);
	}
}
