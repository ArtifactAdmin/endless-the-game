// Full-screen grade: lens distortion, chromatic fringing, split-tone grading,
// breathing vignette with creeping dark tendrils, film grain and dithering.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette_strength = 0.62;
uniform float grain_amount = 0.055;
uniform float aberration = 0.0022;
uniform float fade = 0.0;        // 1 = black
uniform float flash = 0.0;       // red/white hit flash
uniform float title_blur = 0.0;  // soft blur behind the title / pause

global uniform float dread;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec3 sample_ca(vec2 uv, vec2 dir, float amt, float lod) {
	vec3 c;
	c.r = textureLod(screen_tex, uv + dir * amt, lod).r;
	c.g = textureLod(screen_tex, uv, lod).g;
	c.b = textureLod(screen_tex, uv - dir * amt, lod).b;
	return c;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r2 = dot(c * vec2(aspect, 1.0), c * vec2(aspect, 1.0));

	// slight barrel distortion; under dread the lens swims
	float d = dread;
	float swim = d * d * 0.012;
	vec2 duv = 0.5 + c * (1.0 + 0.035 * r2 + d * 0.02 * sin(TIME * 0.9 + r2 * 6.0));
	duv += swim * vec2(sin(TIME * 1.7 + uv.y * 9.0), cos(TIME * 1.3 + uv.x * 7.0));

	float ca = aberration * (0.25 + r2 * 3.0) * (1.0 + d * 2.5);
	float lod = title_blur * 3.5;
	vec3 col = sample_ca(duv, c, ca, lod);
	if (title_blur > 0.01) {
		vec2 px = SCREEN_PIXEL_SIZE * 6.0 * title_blur;
		col += textureLod(screen_tex, duv + vec2(px.x, 0.0), lod).rgb;
		col += textureLod(screen_tex, duv - vec2(px.x, 0.0), lod).rgb;
		col += textureLod(screen_tex, duv + vec2(0.0, px.y), lod).rgb;
		col += textureLod(screen_tex, duv - vec2(0.0, px.y), lod).rgb;
		col /= 5.0;
	}

	// split-tone: cold teal shadows, ember highlights
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 shadows = vec3(0.78, 0.9, 1.08);
	vec3 highs = vec3(1.08, 0.97, 0.84);
	col *= mix(shadows, highs, smoothstep(0.02, 0.45, l));
	// soft filmic shoulder on the very top end so flames do not clip harshly
	col = col / (1.0 + col * 0.06);
	// dread drains colour, except the reds
	float sat_keep = 1.0 - d * 0.55;
	vec3 grey = vec3(l);
	float redness = smoothstep(0.05, 0.3, col.r - max(col.g, col.b));
	col = mix(grey, col, clamp(sat_keep + redness * d, 0.0, 1.0));
	// tiny lift so the deepest blacks hold a hint of blue rather than crushing
	col += vec3(0.002, 0.003, 0.006) * (1.0 - l * 8.0);

	// vignette that breathes, with dark tendrils creeping in under dread
	float vr = length(c * vec2(aspect * 0.82, 1.0));
	float breathe = sin(TIME * (1.1 + d * 2.2)) * 0.02 * (0.3 + d);
	float ang = atan(c.y, c.x);
	float tendril = vnoise(vec2(ang * 3.0 + TIME * 0.15, vr * 4.0 - TIME * 0.35)) * 0.22 * d;
	float vig_in = mix(0.95, 0.3, vignette_strength * (0.75 + d * 0.5));
	float vig = smoothstep(vig_in + breathe - tendril, 0.18 - d * 0.1, vr);
	col *= mix(1.0, vig, 0.92);

	// heartbeat thump darkening the frame edges
	float beat = pow(max(sin(TIME * (5.0 + d * 4.0)), 0.0), 18.0) * d * smoothstep(0.25, 0.75, vr);
	col *= 1.0 - beat * 0.45;

	// grain: stronger in the shadows like real film
	float g = hash(floor(FRAGCOORD.xy) + fract(TIME * 7.13) * 491.0) - 0.5;
	col += g * grain_amount * (1.0 - smoothstep(0.0, 0.5, l)) * (1.0 + d * 0.8);
	// blue-noise-ish dither to keep the dark gradients from banding
	col += (hash(FRAGCOORD.xy * 1.37) - 0.5) / 255.0;

	col = mix(col, vec3(0.5, 0.02, 0.01), flash * 0.6);
	col *= 1.0 - fade;
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
