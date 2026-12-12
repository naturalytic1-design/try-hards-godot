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
shader_type spatial;

uniform float fov = 77.0;
uniform float depth_scale = 0.5;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	float f_world = PROJECTION_MATRIX[1][1];
	float f_own = 1.0 / tan(radians(fov) * 0.5);
	float k = f_own / abs(f_world);
	PROJECTION_MATRIX[0][0] *= k;
	PROJECTION_MATRIX[1][1] *= k;
	PROJECTION_MATRIX[2][2] *= depth_scale;
	PROJECTION_MATRIX[3][2] *= depth_scale;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = albedo_color.rgb * tex.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.5;
}
