// Viewmodel FOV/depth separation — E19 clip-shader path
// (godot-fps-weapons §2, Solution B, the one the episode keeps).
// The weapon renders at its own FOV while the world camera uses its
// FOV, and the weapon's depth is compressed toward the near plane so
// it does not clip into walls. Two lines set the FOV (scale the
// projection's f terms by f_own/f_world), two lines compress the
// depth (scale the projection's depth row). Written from the skill's
// description — the episode's exact lines are not in the transcript;
// verified by render, not by authority. Dynamic lighting is kept
// (no extra render pass). The shader meshes do not cast shadows,
// so the E19 reversed-shadow issue cannot appear and no
// dummy-shadow mesh is needed.
//
// SIGN RULE (2026-12-12 phone playtest, Patrick's screenshot): Godot's
// shader-space PROJECTION_MATRIX[1][1] is NEGATIVE (the Y-flipped
// clip convention; measured headless GLES3: [0][0] > 0, [1][1] < 0).
// k must therefore divide by abs(f_world): with the signed value k
// went negative, flipping BOTH projection axes and rendering the
// whole viewmodel rotated 180 degrees on screen (arms from the top,
// gun inverted). The Phase 4 captures never caught it — they set the
// camera FOV to VM_FOV directly and never applied this shader.
//
// CAMO (BO6 wave 3, 2026-12-21): the same shader carries the weapon
// camo patterns (scripts/weapon_camo.gd owns the catalog). Default
// camo_pattern = 0 is the exact pre-camo output, so arms and the
// matte-black default gun are untouched. fov <= 1 disables the FOV
// separation, which is how third-person guns reuse this shader for
// camo only. Patterns are procedural in model space (stable on
// skinned parts, no texture assets, no yellow anywhere): the baked
// albedo's luminance survives as detail shading under the camo
// colours, so panel lines / bake variation still read.
shader_type spatial;

uniform float fov = 77.0;
uniform float depth_scale = 0.5;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

// Camo: pattern 0 off / 1 carbon / 2 desert / 3 arctic / 4 crimson /
// 5 bronze / 6 mastery (animated emissive veins).
uniform int camo_pattern = 0;
uniform vec3 camo_base : source_color = vec3(0.05, 0.05, 0.06);
uniform vec3 camo_accent : source_color = vec3(0.15, 0.16, 0.18);
uniform vec3 camo_accent2 : source_color = vec3(0.25, 0.26, 0.28);
uniform vec3 camo_emissive_color : source_color = vec3(0.0, 0.8, 0.9);
uniform float camo_scale = 14.0;
uniform float camo_strength : hint_range(0.0, 1.0) = 0.88;
uniform float camo_roughness = -1.0; // >= 0 overrides roughness
uniform float camo_metallic = -1.0; // >= 0 overrides metallic
uniform float camo_emissive = 0.0; // emissive vein/streak energy

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	if (fov > 1.0) {
		float f_world = PROJECTION_MATRIX[1][1];
		float f_own = 1.0 / tan(radians(fov) * 0.5);
		float k = f_own / abs(f_world);
		PROJECTION_MATRIX[0][0] *= k;
		PROJECTION_MATRIX[1][1] *= k;
		PROJECTION_MATRIX[2][2] *= depth_scale;
		PROJECTION_MATRIX[3][2] *= depth_scale;
	}
}

float camo_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float camo_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(camo_hash(i), camo_hash(i + vec3(1, 0, 0)), f.x),
			mix(camo_hash(i + vec3(0, 1, 0)), camo_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(camo_hash(i + vec3(0, 0, 1)), camo_hash(i + vec3(1, 0, 1)), f.x),
			mix(camo_hash(i + vec3(0, 1, 1)), camo_hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float camo_fbm(vec3 p) {
	return camo_noise(p) * 0.65 + camo_noise(p * 2.13) * 0.35;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	vec3 orig = albedo_color.rgb * tex.rgb;
	ALBEDO = orig;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.5;
	if (camo_pattern > 0) {
		vec3 p = local_pos * camo_scale;
		vec3 col = camo_base;
		float glow = 0.0;
		if (camo_pattern == 1) {
			// Carbon weave: checker cells with a diagonal sheen.
			vec2 cell = floor(vec2((local_pos.x + local_pos.z) * camo_scale,
				local_pos.y * camo_scale));
			float weave = mod(cell.x + cell.y, 2.0);
			float sheen = 0.5 + 0.5 * sin((local_pos.x - local_pos.z + local_pos.y)
				* camo_scale * 3.14159);
			col = mix(camo_base, camo_accent, weave * 0.75 + sheen * 0.25);
		} else if (camo_pattern == 2 || camo_pattern == 3) {
			// Desert / arctic blotch: two fbm thresholds, 3 tones.
			float n = camo_fbm(p);
			float n2 = camo_fbm(p * 0.53 + 7.31);
			col = camo_base;
			col = mix(col, camo_accent, smoothstep(0.42, 0.52, n));
			col = mix(col, camo_accent2, smoothstep(0.58, 0.68, n2));
		} else if (camo_pattern == 4) {
			// Crimson streaks: noise stretched along the barrel axis.
			float n = camo_fbm(vec3(p.x, p.y * 0.32, p.z * 0.32));
			col = mix(camo_base, camo_accent, smoothstep(0.46, 0.62, n));
			float hot = smoothstep(0.68, 0.82, n);
			col = mix(col, camo_accent2, hot);
			glow = hot * 0.35;
		} else if (camo_pattern == 5) {
			// Deep bronze, brushed: fine lines + broad tonal drift.
			float brush = 0.5 + 0.5 * sin(local_pos.y * camo_scale * 6.2831
				+ camo_noise(p * 0.7) * 3.0);
			float drift = camo_fbm(p * 0.45);
			col = mix(camo_base, camo_accent, 0.35 + 0.45 * drift);
			col = mix(col, camo_accent2, brush * 0.28);
		} else if (camo_pattern == 6) {
			// Mastery obsidian: dark stone, animated emissive veins.
			float n = camo_fbm(p * 0.8 + vec3(0.0, 0.0, TIME * 0.06));
			col = mix(camo_base, camo_accent, smoothstep(0.35, 0.75, n));
			float vein = 1.0 - smoothstep(0.0, 0.045, abs(n - 0.52));
			float pulse = 0.75 + 0.25 * sin(TIME * 2.2 + local_pos.z * 9.0);
			glow = vein * pulse;
			col = mix(col, camo_accent2, vein * 0.5);
		}
		// Baked detail survives as luminance shading under the camo.
		float detail = clamp(dot(orig, vec3(0.299, 0.587, 0.114)) * 3.0, 0.55, 1.25);
		ALBEDO = mix(orig, col * detail, camo_strength);
		if (camo_roughness >= 0.0) {
			ROUGHNESS = camo_roughness;
		}
		if (camo_metallic >= 0.0) {
			METALLIC = camo_metallic;
		}
		EMISSION = camo_emissive_color * glow * camo_emissive;
	}
}
