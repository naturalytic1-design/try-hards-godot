extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Patrick 2026-12-17 balance proof captures: hitbox capsules on the
## mesh (stand/crouch/prone, zone colours), then muzzle flash +
## thin tracer scale. Run:
## xvfb-run -a godot --path . --resolution 960x720 res://tools/balance_capture.tscn
const OUT := "res://out/balance-detox/"
const ZONE_COLORS := {
	"head": Color(1.0, 0.2, 0.2, 0.45),
	"chest": Color(0.2, 1.0, 0.3, 0.40),
	"abdomen": Color(1.0, 0.85, 0.2, 0.40),
	"limb": Color(0.3, 0.5, 1.0, 0.40),
}

var anim: CharacterAnimation
var wm: WorldModel
var cam: Camera3D
var tag: Label

func _ready() -> void:
	get_window().size = Vector2i(960, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_build_set()
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_tps_weapon("ak47")
	wm = WorldModel.new()
	wm.name = "WorldModel"
	body.add_child(wm)
	wm.setup(anim, body, body, false)
	_add_debug_capsules()
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.26, 0.29)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 42
	cam.current = true
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 30)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _add_debug_capsules() -> void:
	for box in wm.hitboxes.boxes():
		var shape_node := box.get_child(0) as CollisionShape3D
		var capsule := shape_node.shape as CapsuleShape3D
		var mi := MeshInstance3D.new()
		var mesh := CapsuleMesh.new()
		mesh.radius = capsule.radius
		mesh.height = capsule.height
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = ZONE_COLORS.get(box.zone, Color.WHITE)
		mat.no_depth_test = false
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		box.add_child(mi)

func _drive(frames: int, state: int) -> void:
	for i in frames:
		anim.drive_remote(0.0, state, false, Vector2(0, 1))
		await get_tree().physics_frame

func _snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("[balance-capture] ", name)

func _run() -> void:
	cam.global_position = Vector3(1.4, 1.5, -3.2)
	cam.look_at(Vector3(0, 0.95, 0), Vector3.UP)
	tag.text = "HITBOX stand  head/chest/abdomen/limb"
	await _drive(45, CharacterAnimation.RemoteState.IDLE)
	wm.set_stance(PlayerSnapshot.Stance.STAND)
	wm.hitboxes.update_now()
	await _snap("01-hitbox-stand")
	tag.text = "HITBOX crouch"
	await _drive(60, CharacterAnimation.RemoteState.CROUCH)
	wm.set_stance(PlayerSnapshot.Stance.CROUCH)
	wm.hitboxes.update_now()
	await _snap("02-hitbox-crouch")
	tag.text = "HITBOX prone"
	await _drive(120, CharacterAnimation.RemoteState.PRONE)
	wm.set_stance(PlayerSnapshot.Stance.PRONE)
	wm.hitboxes.update_now()
	cam.global_position = Vector3(1.8, 1.6, -3.4)
	cam.look_at(Vector3(0, 0.35, 0), Vector3.UP)
	await _snap("03-hitbox-prone")
	# Flash + tracer scale: camera at origin looking -Z, muzzle
	# lower-right like hip fire, tracer to centre distance.
	tag.text = "FLASH 0.10m (was 0.30) + TRACER 4mm"
	(anim.get_parent() as Node3D).global_position = Vector3(0, 0, 10)
	cam.global_position = Vector3.ZERO
	cam.rotation = Vector3.ZERO
	var fx := EffectsManager.new()
	add_child(fx)
	var pool := TracerPool.new()
	add_child(pool)
	await get_tree().process_frame
	var muzzle := Vector3(0.35, -0.25, -1.2)
	fx.muzzle_flash(muzzle, Vector3(0, 0, -1))
	pool.fire(muzzle, Vector3(-0.5, 0.3, -25.0))
	# Same-frame capture: flash lives 0.04 s, tracer 0.08 s.
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + "04-flash-tracer.png")
	print("[balance-capture] 04-flash-tracer")
	print("[balance-capture] done")
	get_tree().quit()
