// Mutant City character shader: one body, every costume.
// The vertex color holds body data painted in Blender: R = region (steps of 1/15),
// G = height on the body, B = left/right position. Each region takes a color and a pattern, City of Heroes style.
// Regions: 0 face, 1 scalp, 2 neck, 3 torso, 4 hips, 5 upper arms, 6 forearms, 7 hands,
//          8 thighs, 9 shins, 10 feet, 11 mask band, 12 eyes.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 colors[13] : source_color;
// 0 solid, 1 horizontal stripes, 2 split down the middle, 3 chevron, 4 glowing veins (mutation)
uniform float patterns[13];
uniform vec4 accent : source_color = vec4(1.0, 0.8, 0.1, 1.0);
uniform vec4 emblem_color : source_color = vec4(1.0, 0.8, 0.1, 1.0);
uniform float emblem = 1.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform float glow = 0.0;
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float dot_scale = 5.0;

varying flat int region;
varying float side;
varying float height;
varying vec3 rest_normal;

void vertex() {
	region = int(floor(COLOR.r * 15.0 + 0.5));
	side = COLOR.b;
	height = COLOR.g;
	rest_normal = NORMAL;
}

void fragment() {
	int r = clamp(region, 0, 12);
	// Collar and mask are drawn per pixel from the smooth height, not along polygon edges,
	// so the lines stay clean. The collar sits a little higher at the back of the neck.
	if ((r == 0 || r == 2 || r == 3 || r == 11) && height > 0.8) {
		float back = clamp(-rest_normal.z, 0.0, 1.0);
		float neckline = 0.846 + 0.012 * back;
		float jaw = 0.866 + 0.028 * back;
		bool under_chin = r == 0 && rest_normal.y < -0.35 && height < 0.89;
		if (height < neckline) { r = 3; }
		else if (height < jaw || under_chin) { r = 2; }
		else { r = 0; }
		if (r == 0 && abs(height - 0.938) < 0.0115 && rest_normal.z > 0.35) { r = 11; }
	}
	vec3 c = colors[r].rgb;
	float p = patterns[r];
	float g = 0.0;
	if (p > 0.5 && p < 1.5) {
		if (fract(height * 38.0) > 0.55) { c = accent.rgb; }
	} else if (p > 1.5 && p < 2.5) {
		if (side > 0.5) { c = accent.rgb; }
	} else if (p > 2.5 && p < 3.5) {
		float v = abs(side - 0.5) * 1.6 + fract(height * 9.0);
		if (fract(v) > 0.62) { c = accent.rgb; }
	} else if (p > 3.5) {
		float veins = sin(side * 90.0 + height * 140.0) * sin(height * 230.0 - side * 40.0);
		if (veins > 0.82) { c = glow_color.rgb; g = 1.0; }
	}
	// Chest emblem: a diamond on the front of the torso.
	if (r == 3 && emblem > 0.5 && rest_normal.z > 0.55) {
		vec2 d = vec2((side - 0.5) * 5.2, (height - 0.715) * 9.0);
		if (abs(d.x) + abs(d.y) < 0.32) { c = emblem_color.rgb; }
	}
	// Eyes: white with a dark iris looking forward.
	if (r == 12) {
		c = rest_normal.z > 0.9 ? vec3(0.08, 0.06, 0.05) : (rest_normal.z > 0.8 ? colors[12].rgb : vec3(0.95));
	}
	ALBEDO = c;
	// A sunset edge light so figures stand out from the street behind them.
	float rim = smoothstep(0.62, 0.72, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	float from_above = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.6 + 0.5, 0.0, 1.0);
	vec3 edge = (ALBEDO * 0.55 + vec3(0.3, 0.17, 0.16)) * rim * from_above * 0.55;
	EMISSION = edge + flash.rgb + glow_color.rgb * g * glow + glow_color.rgb * glow * 0.05;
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
