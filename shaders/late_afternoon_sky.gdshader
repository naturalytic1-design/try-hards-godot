// Late-afternoon sky (visual3-sky, 2026-12-21).
//
// The photographed CC0 panorama stays (Patrick 2026-12-17: flat
// procedural was "trash"), but raw it read cartoon: grey-blue
// zenith, hard puffy white clouds, flat beige horizon band, and
// its sun glow sat wherever the photo put it. This shader is the
// grade the PanoramaSkyMaterial could not do, at one texture
// sample + a few mixes per sky pixel (Compatibility-safe, same
// ETC2/ASTC 1K panorama, no extra texture):
// - softens cloud contrast (gamma lift + highlight roll) and
//   desaturates toward warm grey, so puffs read as hazy late-day
//   cloud instead of white cartoon shapes on blue;
// - blends the photo into a warm gradient at the horizon (the
//   same haze colour the depth fog fades to, so sky and fog meet
//   with no band) and part-way at the zenith;
// - paints the sun glow around the REAL sun direction (uniform,
//   set from the arena sun yaw/pitch that the baked shadows use),
//   warm peach-white, never yellow;
// - below the horizon it fades to a warm ground haze, not void.
// If the panorama failed to load (missing import cache in a
// capture worktree made Dry Dock render a black void sky:
// ResourceLoader.exists() passed, load() returned null), the
// caller sets use_pano = 0 and the gradient alone carries the
// sky — degraded, never black.
shader_type sky;

uniform sampler2D pano : filter_linear_mipmap, repeat_enable;
uniform float use_pano = 1.0;
uniform float pano_energy = 1.0;
// Yaw offset so the photographed sun sits on the arena sun.
// The equirect mapping below matches PanoramaSkyMaterial's
// orientation; sky_rotation on the Environment stays 0 and all
// alignment lives here, next to the glow it has to agree with.
uniform float pano_yaw = 0.20944; // 12 deg, the old sky_rotation
uniform vec3 sun_dir = vec3(-0.426, 0.669, 0.609);
uniform vec3 zenith_color : source_color = vec3(0.42, 0.58, 0.78); // vibrancy-dec22 rich ref blue, was pale steel (r1 cartoon pulled back)
uniform vec3 horizon_color : source_color = vec3(0.80, 0.82, 0.80); // vibrancy-dec22 warm-pale haze, matches fog, not blown
uniform vec3 ground_color : source_color = vec3(0.62, 0.60, 0.55); // vibrancy-dec22 warm ground haze
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.82, 0.64); // vibrancy-dec22 warm sun glow like ref

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;

	// Warm late-afternoon gradient: peach haze at the horizon
	// rising to a muted steel blue (not noon blue, not grey).
	vec3 grad = mix(horizon_color, zenith_color,
			pow(clamp(h, 0.0, 1.0), 0.42));
	grad = mix(ground_color, grad, smoothstep(-0.10, 0.015, h));

	vec3 col = grad;
	if (use_pano > 0.5) {
		vec2 uv = vec2(
				atan(dir.x, -dir.z) / 6.2831853 + 0.5 + pano_yaw / 6.2831853,
				acos(clamp(h, -1.0, 1.0)) / 3.14159265);
		vec3 photo = textureLod(pano, uv, 0.75).rgb * pano_energy;
		// Soften: gamma lift compresses the puffy white/grey
		// cloud contrast; the roll keeps the photo's own sun
		// disk from competing with the painted glow.
		photo = pow(max(photo, vec3(0.0)), vec3(0.62)) * 0.93; // shadow-grade-dec22 photo sky down, was blown
		photo = photo / (1.0 + max(photo - vec3(1.15), vec3(0.0)) * 0.55);
		// Desaturate the blue-grey and warm what is left.
		float luma = dot(photo, vec3(0.2126, 0.7152, 0.0722));
		photo = mix(photo, vec3(luma), 0.18); // vibrancy-dec22 keep the photo's blue (30% greyed it dull)
		photo *= vec3(1.02, 0.99, 0.92); // vibrancy-dec22 warm photo grade
		// Lift the photo's deep-blue shadows toward haze so the
		// anti-sun zenith is steel blue, not dark slate.
		photo += (vec3(0.42, 0.55, 0.72) - photo) * 0.30 * (1.0 - clamp(luma, 0.0, 1.0)); // vibrancy-dec22 lift toward rich blue, not slate
		col = mix(photo, grad, 0.30); // vibrancy-dec22 gradient blue carries more
		// Horizon: melt the photo into the haze gradient so
		// low clouds and the beige band disappear into fog.
		col = mix(col, grad, (1.0 - smoothstep(-0.02, 0.34, h)) * 0.88); // env-dec22 wider haze melt
		// Zenith: part-blend to the gradient so overhead puffs
		// stop reading as cartoon shapes against flat blue.
		col = mix(col, grad, smoothstep(0.35, 0.92, h) * 0.42); // env-dec22 clouds stay readable
	}

	// Sun glow on the baked-shadow sun direction: tight warm
	// core + wide peach halo, fading out below the horizon.
	float s = max(dot(dir, normalize(sun_dir)), 0.0);
	float glow = pow(s, 420.0) * 1.3 + pow(s, 18.0) * 0.24
			+ pow(s, 4.0) * 0.09; // shadow-grade-dec22 overcast sun: hazy patch, not a blown disk
	col += sun_glow_color * glow * smoothstep(-0.06, 0.10, h);

	COLOR = col;
}
