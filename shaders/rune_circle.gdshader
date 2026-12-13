// A slowly turning summoning circle burned into the lair floor:
// concentric rings, a band of procedural glyphs and a five-pointed star.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.3, 1.0, 0.55);
uniform float intensity = 1.4;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float ring(float d, float w) {
	return smoothstep(w, 0.0, abs(d));
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ang = TIME * 0.05;
	p = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p;
	float r = length(p);
	float a = atan(p.y, p.x);
	float g = 0.0;
	g += ring(r - 0.93, 0.012) + ring(r - 0.8, 0.008) + ring(r - 0.56, 0.01) * 0.8 + ring(r - 0.5, 0.005) * 0.6;

	// glyph band between the two outer rings
	float n = 40.0;
	float u = (a + PI) / TAU * n;
	float ai = floor(u);
	float af = fract(u);
	float rr = (r - 0.815) / 0.1;
	if (rr > 0.0 && rr < 1.0 && af > 0.15 && af < 0.85) {
		float h = hash(vec2(ai, 3.0));
		float x = (af - 0.15) / 0.7;
		float v1 = ring(x - (0.2 + 0.6 * step(0.5, h)), 0.09) * step(0.25, fract(h * 7.1));
		float v2 = ring(x - 0.5, 0.08) * step(0.6, fract(h * 3.7));
		float h1 = ring(rr - (0.25 + 0.5 * step(0.5, fract(h * 11.3))), 0.09) * step(0.3, fract(h * 5.9));
		float d1 = ring((x - rr) * 0.7, 0.06) * step(0.55, fract(h * 17.7));
		g += (v1 + v2 + h1 + d1) * 0.85;
	}

	// five-pointed star inside the inner ring
	float star = 0.0;
	for (int i = 0; i < 5; i++) {
		float a0 = float(i) * TAU / 5.0 + PI * 0.5;
		float a1 = float(i + 2) * TAU / 5.0 + PI * 0.5;
		vec2 p0 = vec2(cos(a0), sin(a0)) * 0.78;
		vec2 p1 = vec2(cos(a1), sin(a1)) * 0.78;
		star = max(star, smoothstep(0.012, 0.0, seg(p, p0, p1)));
	}
	g += star * 0.9;

	float pulse = 0.7 + 0.3 * sin(TIME * 1.8 - r * 7.0);
	float edge = smoothstep(1.0, 0.94, r);
	ALBEDO = color * intensity * pulse * edge;
	ALPHA = clamp(g, 0.0, 1.0) * edge;
}
