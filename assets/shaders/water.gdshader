// Harbor water: rolling bands of blue, inked wave crests, and sunset glitter.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 deep : source_color = vec3(0.06, 0.16, 0.34);
uniform vec3 shallow : source_color = vec3(0.16, 0.4, 0.58);
uniform vec3 glint : source_color = vec3(1.0, 0.66, 0.5);
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float waves(vec2 p) {
	return noise(p * vec2(0.1, 0.24) + vec2(TIME * 0.1, TIME * 0.22)) * 0.6 + noise(p * vec2(0.28, 0.62) - vec2(TIME * 0.2, TIME * 0.12)) * 0.4;
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float w = waves(p);
	float e = 0.35;
	vec2 g = vec2(waves(p + vec2(e, 0.0)) - w, waves(p + vec2(0.0, e)) - w) / e;
	float dist = length(VERTEX);
	float fade = 1.0 - smoothstep(60.0, 260.0, dist);
	vec3 c = mix(deep, shallow, smoothstep(0.38, 0.42, w) * 0.5 + smoothstep(0.54, 0.58, w) * 0.5);
	// Thin inked foam lines along the tops of the waves, broken up so they feel drawn.
	float crest = smoothstep(0.7, 0.712, w) * (1.0 - smoothstep(0.735, 0.747, w)) * fade;
	crest *= step(0.38, noise(p * vec2(0.5, 1.6) + TIME * 0.3));
	c = mix(c, vec3(0.72, 0.88, 0.95), crest * 0.7);
	ALBEDO = c;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x * 0.9 * fade, 1.0, -g.y * 0.9 * fade)), 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = glint * step(0.66, w) * fres * 0.5 * (1.0 - crest);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 0.85 : ATTENUATION);
}
