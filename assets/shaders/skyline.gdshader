// The distant city: one box each, but with hundreds of windows switching on and off.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 wall : source_color = vec3(0.3, 0.24, 0.42);
uniform vec3 lit_a : source_color = vec3(1.0, 0.8, 0.45);
uniform vec3 lit_b : source_color = vec3(0.5, 0.8, 1.0);
uniform float density = 0.42;
uniform float power = 1.0;
varying vec3 op;
varying vec3 on;
varying flat float id;
varying flat vec3 paint;
// One draw call for a whole district: each box brings its own size and wall color.
uniform float crowd = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	op = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	paint = mix(wall, COLOR.rgb, crowd);
	on = NORMAL;
	id = hash(MODEL_MATRIX[3].xz);
}

void fragment() {
	float u = abs(on.x) > 0.5 ? op.z : op.x;
	vec2 g = vec2(u / 2.4 + id * 7.0, op.y / 3.6);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float side = abs(on.y) > 0.5 ? 0.0 : 1.0;
	float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.3, f.y) * step(f.y, 0.78) * side;
	float r = hash(cell + id * 53.0);
	// Whole storeys go dark or stay late, like real offices.
	float on_floor = step(0.22, hash(vec2(cell.y, id * 91.0)));
	float lit = win * step(1.0 - density, r) * on_floor;
	vec3 col = mix(lit_a, lit_b, step(0.72, hash(cell.yx + id)));
	ALBEDO = mix(paint * (0.9 + 0.2 * id), paint * 0.62, win * (1.0 - lit));
	EMISSION = col * lit * (0.35 + 0.65 * fract(r * 17.0)) * power;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) { DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ndl > 0.1 ? 0.95 : 0.42); }
}
