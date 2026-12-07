## Remote swap / draw tests — BUILD 13 Stream V.
## The third-person draw must travel over the network and show on the
## other phone: the stowed weapon is slung on the remote's back, a
## swap event arrives as a reliable RPC (not in the 20 Hz unreliable
## state packets), the remote puppet reaches over the shoulder, the
## hand prop hides at the grab, and the draw ends back in the idle
## hold. Headless: the RPC functions are called directly (no live
## peers), and the modifier is driven by real frames — the late
## CharacterAnimation._process applies it after the tree's write.
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-b13v \
##     -gtest=res://test/test_remote_swap.gd \
##     -gjunit_xml_file=res://out/junit-b13v-remote-swap.xml -gexit
extends GutTest

const FRAME_DELTA := 1.0 / 60.0


func _make_remote(peer_id: int = 7) -> PlayerSync:
	var s := PlayerSync.new()
	s.peer_id = peer_id
	s.player_name = "Remote %d" % peer_id
	s.is_local = false
	add_child_autofree(s) # _ready builds the body + rig here
	# PlayerSync._process early-returns without a sync target, so the
	# puppet would never drive the rig (and the draw timer would never
	# advance). A first-sighting target stands in for the state packet.
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	return s


func _make_net() -> TryHardsNetManager:
	var net := TryHardsNetManager.new()
	add_child_autofree(net)
	return net


## Drive the puppet until the tree is Alive (like test_remote_rig),
## then read the idle hand as the baseline for the reach.
func _settle_idle(s: PlayerSync) -> void:
	var anim: CharacterAnimation = s.character_anim
	var alive := false
	for i in 10:
		await get_tree().process_frame
		s._process(FRAME_DELTA)
		if anim.current_tree_state() == "Alive":
			alive = true
			break
	assert_true(alive, "the remote tree entered Alive")
	for i in 10:
		s._process(FRAME_DELTA)
		await get_tree().process_frame


func _hand_local(anim: CharacterAnimation) -> Vector3:
	var idx: int = anim.skeleton.find_bone("hand_r")
	var g: Vector3 = anim.skeleton.get_bone_global_pose(idx).origin
	return anim.global_transform.affine_inverse() * g


## Drive the puppet until the draw reaches `progress`, awaiting a real
## frame per drive so the late _process applies the DrawDriver.
func _drive_to_progress(s: PlayerSync, progress: float) -> bool:
	var anim: CharacterAnimation = s.character_anim
	for i in 120:
		s._process(FRAME_DELTA)
		await get_tree().process_frame
		if anim.draw_progress() >= progress:
			return true
	return false


func _drive_to_end(s: PlayerSync) -> bool:
	var anim: CharacterAnimation = s.character_anim
	for i in 120:
		s._process(FRAME_DELTA)
		await get_tree().process_frame
		if not anim.is_drawing():
			return true
	return false


# --- The stowed weapon is slung on the remote's back ---

func test_remote_has_slung_weapon_visible() -> void:
	var s := _make_remote()
	var anim: CharacterAnimation = s.character_anim
	assert_true(anim.has_slung_prop(), "the remote rig carries a slung prop")
	assert_true(anim.is_slung_weapon_visible(), "the slung weapon is visible on the back")
	await _settle_idle(s)
	assert_true(anim.is_slung_weapon_visible(), "the slung weapon stays visible at idle")


# --- A remote swap reaches over the shoulder, then settles ---

func test_apply_remote_swap_reaches_over_shoulder() -> void:
	var s := _make_remote()
	var anim: CharacterAnimation = s.character_anim
	await _settle_idle(s)
	var idle_hand := _hand_local(anim)
	s.apply_remote_swap()
	assert_true(anim.is_drawing(), "apply_remote_swap starts the draw")
	assert_true(await _drive_to_progress(s, 0.5), "the draw reaches the grab")
	var grab_hand := _hand_local(anim)
	print("[REMOTE-SWAP] idle hand=%s grab hand=%s" % [str(idle_hand), str(grab_hand)])
	# Frame note: _hand_local is in the CharacterAnimation's local
	# space, where the rig child is rotated PI so the character faces
	# -Z — so "behind the back" is +Z here (the probe's frame, with
	# the anim node itself rotated, is the mirror: back is -Z there).
	assert_true(grab_hand.y > idle_hand.y + 0.2,
		"at the grab the hand is up over the shoulder (idle %.2f, grab %.2f)" % [idle_hand.y, grab_hand.y])
	assert_true(grab_hand.z > idle_hand.z + 0.25,
		"at the grab the hand is behind the back (idle %.2f, grab %.2f)" % [idle_hand.z, grab_hand.z])
	assert_false(anim._rifle_prop.visible, "the hand prop hides at the grab")
	assert_true(anim.is_slung_weapon_visible(), "the slung weapon stays visible through the draw")
	assert_true(await _drive_to_end(s), "the draw ends")
	var end_hand := _hand_local(anim)
	assert_almost_eq(end_hand.y, idle_hand.y, 0.05, "the hand returns to idle height")
	assert_almost_eq(end_hand.z, idle_hand.z, 0.05, "the hand returns to idle depth")
	assert_true(anim._rifle_prop.visible, "the hand prop is back in hand after the draw")


# --- The swap event travels as an RPC and ignores our own echo ---

func test_rpc_swap_applies_for_another_peer() -> void:
	var s := _make_remote(7)
	s.net_manager = _make_net() # offline: local_peer_id() is 0
	await _settle_idle(s)
	s._rpc_swap(7) # the server relaying peer 7's swap
	assert_true(s.character_anim.is_drawing(), "a relayed swap for another peer starts the draw")


func test_rpc_swap_ignores_own_echo() -> void:
	var s := _make_remote(7)
	s.net_manager = _make_net() # offline: local_peer_id() is 0
	await _settle_idle(s)
	# The relayed peer IS the local peer (whatever id the environment
	# assigns — 1 under GUT's OfflineMultiplayerPeer): our own echo.
	s._rpc_swap(s.net_manager.local_peer_id())
	assert_false(s.character_anim.is_drawing(), "our own swap echo does not re-trigger the draw")


func test_broadcast_swap_noops_without_net_manager() -> void:
	var s := _make_remote()
	s.broadcast_swap() # net_manager is null: must not crash, must not draw
	assert_false(s.character_anim.is_drawing(), "no swap without a network to send on")


func test_broadcast_swap_noops_when_not_in_match() -> void:
	var s := _make_remote()
	s.net_manager = _make_net() # a manager, but not in a match
	s.broadcast_swap() # is_in_match() is false offline: must not crash
	assert_false(s.character_anim.is_drawing(), "no swap broadcast outside a match")
