// The thing in the dark: a smoke-edged silhouette that eats light,
// with a faint cold rim so it reads against lit fog. Dissolves on demand.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform float dissolve = 1.0; // 0 = solid, 1 = gone
uniform vec3 rim_color = vec3(0.09, 0.11, 0.16);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	// smoke-like writhing of the outline
	float w = noise3(VERTEX * 3.0 + vec3(0.0, -TIME * 1.2, TIME * 0.4));
	VERTEX += NORMAL * (w - 0.5) * 0.07;
}

void fragment() {
	float n = noise3(lp * 7.0 + vec3(0.0, -TIME * 0.8, 0.0)) * 0.6 + noise3(lp * 19.0 - TIME) * 0.4;
	// dissolve from the feet upward and from the edges inward
	float edge = n - dissolve * 1.15 + (lp.y * 0.08);
	if (edge < 0.0) {
		discard;
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 col = vec3(0.004, 0.005, 0.007) + rim_color * fres * (0.6 + n * 0.8);
	col += vec3(0.35, 0.12, 0.05) * smoothstep(0.06, 0.0, edge) * dissolve * 3.0;
	ALBEDO = col;
}
