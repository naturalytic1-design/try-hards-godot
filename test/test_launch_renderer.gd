extends GutTest
## Crash-regression coverage for the BUILD 8 S9+ launch crash (QA, 2026-12-05).
##
## Root cause: project.godot set renderer/rendering_method (and .mobile) to
## the string "compatibility", which is NOT a valid Godot 4 rendering-method
## token. The valid tokens are exactly: forward_plus, mobile, gl_compatibility
## (Godot 4.7.2 binary strings; docs). With the invalid token the engine logs
## "Cannot instantiate RenderingDevice-based renderer with renderer type
## 'compatibility'. Defaulting to Forward+ renderer." and runs Vulkan
## Forward+ instead of the intended OpenGL ES Compatibility renderer.
## Forward+ works on the Android 15 emulator (Vulkan 1.3) but crashes on
## launch on a Galaxy S9+ (2018, Android 8-10, Adreno 630 / Mali-G72,
## Vulkan 1.0/1.1 drivers) — on mobile, a Vulkan-init crash cannot fall
## back to OpenGL (godotengine/godot#111729), and Forward+ needs Android 9+
## per the official system requirements, so an Android 8 S9+ is below the
## minimum. The S9+ fully supports the intended path (OpenGL ES 3.2).
## Fix: project.godot lines 38-39 must read "gl_compatibility".
## These tests fail while the token is wrong and pass once it is fixed.

const VALID_METHODS := ["forward_plus", "mobile", "gl_compatibility"]

func test_rendering_method_is_a_valid_token() -> void:
	var method := String(ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	assert_true(VALID_METHODS.has(method),
		"rendering_method %s is not a valid Godot 4 token (want one of %s); an invalid token silently falls back to Vulkan Forward+ and crashes on launch on older phones (S9+)" % [method, VALID_METHODS])

func test_rendering_method_mobile_is_a_valid_token() -> void:
	var method := String(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"))
	assert_true(VALID_METHODS.has(method),
		"rendering_method.mobile %s is not a valid Godot 4 token (want one of %s)" % [method, VALID_METHODS])

func test_rendering_method_is_gl_compatibility_for_low_end_phones() -> void:
	# The owner's low-end target is a 2019 phone; the S9+ (2018) is the
	# harder bar. Only gl_compatibility (OpenGL ES 3.0) is safe there:
	# Forward+/Mobile need Vulkan + Android 9+, and a Vulkan-init crash on
	# a 2018 driver cannot fall back to OpenGL.
	assert_eq(String(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"gl_compatibility",
		"desktop rendering method must be gl_compatibility so the game uses OpenGL, not Vulkan Forward+")
	assert_eq(String(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")),
		"gl_compatibility",
		"mobile rendering method must be gl_compatibility so Android uses OpenGL, not Vulkan Forward+")
