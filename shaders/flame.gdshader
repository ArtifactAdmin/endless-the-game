// Procedural, Y-axis billboarded flame. Additive and HDR so it blooms.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float intensity = 3.0;
uniform float speed = 1.0;
uniform float seed = 0.0;
uniform float sputter = 1.0;
uniform int palette = 0; // 0 fire, 1 ghost-green, 2 soul-blue

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sx, 0.0), vec4(0.0, sy, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float t = TIME * speed + seed * 13.0;
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float n1 = fbm(vec2(p.x * 3.5 + seed, p.y * 2.2 - t * 2.6));
	float n2 = fbm(vec2(p.x * 8.0 - seed, p.y * 5.5 - t * 4.6));
	float n3 = fbm(vec2(p.x * 16.0 + seed * 2.0, p.y * 9.0 - t * 7.0));
	// lick sideways more toward the tip
	vec2 q = p;
	q.x += (n1 - 0.5) * 0.32 * p.y;
	float width = 0.26 * pow(max(1.0 - q.y, 0.0), 0.75) + 0.002;
	float body = 1.0 - length(vec2(q.x / width, (q.y - 0.22) * 1.3));
	body += (n2 - 0.5) * 0.75 * p.y + (n3 - 0.5) * 0.3 * p.y;
	float f = clamp(body * 1.8, 0.0, 1.0);
	// tongues tear off near the tip
	f *= smoothstep(0.15, 0.45, n2 + (1.0 - p.y) * 0.55);
	f *= smoothstep(0.98, 0.55, p.y + (n1 - 0.5) * 0.35);
	f *= smoothstep(0.0, 0.08, p.y);
	f *= sputter;

	vec3 col = mix(vec3(0.5, 0.05, 0.01), vec3(1.0, 0.38, 0.06), smoothstep(0.05, 0.45, f));
	col = mix(col, vec3(1.0, 0.82, 0.5), smoothstep(0.55, 0.95, f));
	// a blue root where the fuel burns hottest
	float root = smoothstep(0.16, 0.0, p.y) * smoothstep(0.3, 0.0, abs(p.x)) * f;
	col = mix(col, vec3(0.25, 0.35, 1.0), root * 0.6);

	if (palette == 1) {
		col = mix(vec3(0.0, 0.2, 0.08), vec3(0.2, 1.0, 0.45), smoothstep(0.05, 0.45, f));
		col = mix(col, vec3(0.8, 1.0, 0.85), smoothstep(0.6, 0.95, f));
	} else if (palette == 2) {
		col = mix(vec3(0.02, 0.08, 0.3), vec3(0.3, 0.65, 1.0), smoothstep(0.05, 0.45, f));
		col = mix(col, vec3(0.9, 0.95, 1.0), smoothstep(0.6, 0.95, f));
	}
	ALBEDO = col * f * intensity;
	ALPHA = f;
}
