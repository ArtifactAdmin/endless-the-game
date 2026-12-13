// Shared surface shader for every piece of the dungeon kit.
// Takes the kit's albedo/normal maps and layers world-space ageing on top:
// macro variation, floor grime, ceiling soot, seeping water, standing puddles
// with drip ripples, and (when dread rises) something alive under the stone.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float roughness_base = 0.9;
uniform float metallic_base = 0.0;
uniform float normal_depth = 1.0;
// 0 stone wall, 1 stone floor, 2 wood, 3 iron, 4 ceiling, 5 hanging iron (sways)
uniform int surface_kind = 0;
uniform float decay = 0.0;

global uniform float dread;
global uniform float depth_factor;

varying vec3 w_pos;
varying vec3 w_nrm;
varying float inst_rand;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float tri_noise(vec3 p, vec3 n, float scale) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= (b.x + b.y + b.z + 1e-5);
	float x = texture(noise_tex, p.zy * scale).r;
	float y = texture(noise_tex, p.xz * scale + 0.31).r;
	float z = texture(noise_tex, p.xy * scale + 0.67).r;
	return x * b.x + y * b.y + z * b.z;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	inst_rand = hash13(floor(origin * 3.0) + 0.5);
	if (surface_kind == 5) {
		// chains hang from their origin: sway grows with length
		float along = max(-VERTEX.y, 0.0);
		float t = TIME * 0.6 + inst_rand * 6.283;
		float k = along * along * 0.018;
		VERTEX.x += sin(t) * k;
		VERTEX.z += cos(t * 0.83 + 1.3) * k * 0.8;
	}
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (surface_kind == 0 || surface_kind == 4) {
		// the walls breathe when the dread is high
		float b = sin(TIME * 1.3 + dot(w_pos, vec3(0.31, 0.17, 0.27)));
		VERTEX += NORMAL * b * dread * dread * 0.05;
	}
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	vec3 n = normalize(w_nrm);
	float macro = tri_noise(w_pos, n, 0.045);
	float micro = tri_noise(w_pos, n, 0.33);

	// break up the tiling and pull the warm kit toward cold, sooty stone
	col *= mix(0.58, 1.2, macro);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float desat = 0.68 + depth_factor * 0.2 + dread * 0.25;
	if (surface_kind == 2) desat *= 0.6;
	if (surface_kind == 3 || surface_kind == 5) desat *= 0.75;
	col = mix(col, vec3(lum) * vec3(0.9, 0.94, 1.04), clamp(desat, 0.0, 1.0));
	col *= mix(1.0, 0.78, depth_factor);

	float rough = roughness_base;
	float wet = 0.0;
	float ao = 1.0;
	vec3 nm = texture(normal_tex, UV).rgb;

	if (surface_kind == 0) {
		float h = w_pos.y;
		// grime that pools against the floor
		float foot = 1.0 - smoothstep(0.0, 1.2 + macro * 0.8, h);
		col *= mix(1.0, 0.42, foot * 0.85);
		ao = mix(0.5, 1.0, smoothstep(0.0, 0.9, h));
		// old torch soot under each ceiling tier
		float tier = h - floor(h / 4.0) * 4.0;
		float soot = smoothstep(2.4, 4.0, tier + (micro - 0.5) * 0.9);
		col *= mix(1.0, 0.3, soot * 0.8);
		// water seeping down in vertical streaks
		float streak = texture(noise_tex, vec2((w_pos.x + w_pos.z) * 0.8, w_pos.y * 0.03)).r;
		wet = smoothstep(0.58 - decay * 0.14, 0.74, streak) * (0.35 + decay * 0.65);
		wet = max(wet, foot * 0.55);
	} else if (surface_kind == 1) {
		float pn = texture(noise_tex, w_pos.xz * 0.055 + 0.37).r;
		float th = 0.6 - decay * 0.16 - depth_factor * 0.08;
		float puddle = smoothstep(th, th + 0.05, pn);
		// water also sits in the low mortar lines
		wet = max(puddle, smoothstep(0.32, 0.1, lum) * 0.55);
		col *= mix(1.0, 0.75, micro);
		if (puddle > 0.3) {
			// drips landing in standing water
			vec2 gp = w_pos.xz * 1.15;
			vec2 id = floor(gp);
			vec2 f = fract(gp) - 0.5;
			float rnd = hash12(id);
			float ph = fract(TIME * (0.22 + rnd * 0.25) + rnd * 7.0);
			vec2 off = vec2(hash12(id + 3.1), hash12(id + 7.7)) - 0.5;
			vec2 dv = f - off * 0.5;
			float d = length(dv);
			float r = ph * 0.48;
			float ring = sin((d - r) * 70.0) * smoothstep(0.08, 0.0, abs(d - r)) * (1.0 - ph);
			nm.xy += normalize(dv + 1e-4) * ring * 0.3 * puddle * step(0.55, rnd);
		}
	} else if (surface_kind == 4) {
		col *= 0.45;
		float stain = smoothstep(0.55, 0.75, macro);
		wet = stain * 0.7;
		col *= mix(1.0, 0.6, smoothstep(0.4, 0.7, micro));
	} else if (surface_kind == 2) {
		col *= mix(0.6, 1.0, micro);
		col *= vec3(1.0, 0.94, 0.86);
	} else {
		// iron: rust blooms, some bare metal catching the light
		float bare = smoothstep(0.62, 0.8, micro);
		rough = mix(rough, 0.35, bare);
		col = mix(col, col * vec3(0.75, 0.6, 0.5), smoothstep(0.4, 0.7, macro) * 0.6);
	}

	col *= mix(1.0, 0.5, wet);
	rough = mix(rough, 0.05, wet);
	nm = mix(nm, vec3(0.5, 0.5, 1.0), wet * 0.8);

	ALBEDO = col;
	ROUGHNESS = clamp(rough + (micro - 0.5) * 0.12, 0.03, 1.0);
	METALLIC = metallic_base;
	SPECULAR = mix(0.35, 0.65, wet);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;

	// veins of something alive in the stone, only when dread is high
	if (dread > 0.02 && (surface_kind == 0 || surface_kind == 1 || surface_kind == 4)) {
		float v = abs(tri_noise(w_pos + vec3(0.0, TIME * 0.04, 0.0), n, 0.16) - 0.5);
		float vein = smoothstep(0.03, 0.0, v);
		float pulse = 0.5 + 0.5 * sin(TIME * 2.4 + w_pos.y * 0.7);
		EMISSION = vec3(0.4, 0.02, 0.012) * vein * dread * dread * (0.3 + pulse) * 0.5;
	}
}
