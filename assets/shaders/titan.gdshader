// Titan skin: comic toon shading with a painted scale pattern.
// Vertex color: R = region (0 scales, 1 belly, 2 back plates, 3 eyes, 4 teeth and claws, in steps of 1/15),
// G = height on the body, B = left/right position.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 scale_color : source_color = vec4(0.22, 0.3, 0.26, 1.0);
uniform vec4 scale_dark : source_color = vec4(0.13, 0.18, 0.16, 1.0);
uniform vec4 belly_color : source_color = vec4(0.62, 0.58, 0.44, 1.0);
uniform vec4 plate_color : source_color = vec4(0.82, 0.86, 0.9, 1.0);
uniform vec4 tooth_color : source_color = vec4(0.95, 0.92, 0.82, 1.0);
uniform vec4 glow_color : source_color = vec4(0.3, 0.9, 1.0, 1.0);
// 0..1: back plates light up before the breath beam.
uniform float charge = 0.0;
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float dot_scale = 5.0;

varying flat int region;
varying float height;
varying float side;

void vertex() {
	region = int(floor(COLOR.r * 15.0 + 0.5));
	height = COLOR.g;
	side = COLOR.b;
}

float cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = fract(sin(vec2(dot(i + o, vec2(127.1, 311.7)), dot(i + o, vec2(269.5, 183.3)))) * 43758.5453);
			d = min(d, length(o + h - f));
		}
	}
	return d;
}

void fragment() {
	vec3 c = scale_color.rgb;
	vec3 e = vec3(0.0);
	if (region == 0) {
		float k = cells(vec2(side * 70.0, height * 60.0));
		c = mix(scale_dark.rgb, scale_color.rgb, smoothstep(0.18, 0.42, k));
	} else if (region == 1) {
		c = fract(height * 26.0) > 0.82 ? belly_color.rgb * 0.75 : belly_color.rgb;
	} else if (region == 2) {
		// The glow climbs the plates from tail to head as the breath charges.
		float lit = step(1.0 - charge, 1.0 - height * 0.55 + 0.25 * charge);
		c = mix(plate_color.rgb, glow_color.rgb, charge * 0.85);
		e = glow_color.rgb * charge * 2.2 * lit;
	} else if (region == 3) {
		c = vec3(1.0, 0.85, 0.3);
		e = vec3(1.0, 0.6, 0.15) * 1.6;
	} else {
		c = tooth_color.rgb;
	}
	ALBEDO = c;
	// A sunset edge light so figures stand out from the street behind them.
	float rim = smoothstep(0.62, 0.72, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	float from_above = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.6 + 0.5, 0.0, 1.0);
	vec3 edge = (ALBEDO * 0.55 + vec3(0.3, 0.17, 0.16)) * rim * from_above * 0.55;
	EMISSION = edge + e + flash.rgb;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.35, 0.65, ATTENUATION) * smoothstep(-0.02, 0.04, ndl);
		float band = ndl > 0.5 ? 1.0 : 0.74;
		vec2 cell = fract(FRAGCOORD.xy / dot_scale) - 0.5;
		float dots = step(length(cell), 0.34);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(vec3(0.42, 0.4, 0.55) - 0.09 * dots, vec3(band), lit);
	} else {
		float a = smoothstep(-0.1, 0.35, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (smoothstep(0.03, 0.06, a) * 0.2 + smoothstep(0.14, 0.19, a) * 0.3 + a * 0.5);
	}
}
