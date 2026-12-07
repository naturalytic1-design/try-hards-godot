extends SceneTree
## TEMP probe (Stream K): can a Cinevva CharacterAnimation build
## headless with the weapon library, and what does its ADS branch hold?
func _init() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-cinevva-wz-adjusted.glb")
	if rig_scene == null:
		print("[probe-cinevva-ads] RIG LOAD FAILED")
		quit(1)
		return
	var weapon: AnimationLibrary = load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	if weapon == null:
		print("[probe-cinevva-ads] WEAPON LIB LOAD FAILED")
		quit(1)
		return
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	anim.setup(rig_scene, null, weapon)
	print("[probe-cinevva-ads] profile=%d _has_ads=%s" % [anim.rig_profile(), str(anim._has_ads)])
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	print("[probe-cinevva-ads] has AdsLocomotion=%s" % str(alive.has_node("AdsLocomotion")))
	if alive.has_node("AdsLocomotion"):
		var ads: AnimationNodeBlendSpace1D = alive.get_node("AdsLocomotion") as AnimationNodeBlendSpace1D
		for i in range(ads.get_blend_point_count()):
			var n: AnimationNodeAnimation = ads.get_blend_point_node(i) as AnimationNodeAnimation
			print("[probe-cinevva-ads] point %d: %s @ %.2f" % [i, n.animation, ads.get_blend_point_position(i)])
	print("[probe-cinevva-ads] DONE")
	quit(0)
