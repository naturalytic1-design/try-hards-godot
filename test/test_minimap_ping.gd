## Minimap/radar + ping (Patrick 2026-12-17 #2): self/teammate
## always, enemy only while revealed by firing, ping expires,
## world->map mapping, HUD-editor layout keys.
extends GutTest

func _node(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child_autofree(n)
	return n

func test_world_to_map_corners_and_centre() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.size = Vector2(560, 360)
	assert_eq(mm.world_to_map(Vector3(0, 0, 0)), Vector2(280, 180), "centre")
	assert_eq(mm.world_to_map(Vector3(-28, 0, -18)), Vector2(0, 0), "NW corner")
	assert_eq(mm.world_to_map(Vector3(28, 0, 18)), Vector2(560, 360), "SE corner")
	assert_eq(mm.world_to_map(Vector3(999, 0, -999)), Vector2(560, 0), "clamped")

func test_enemy_hidden_until_firing_reveals() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.set_actor("self", _node(Vector3.ZERO), Minimap.Kind.SELF)
	mm.set_actor("mate", _node(Vector3(5, 0, 5)), Minimap.Kind.TEAMMATE)
	mm.set_actor("foe", _node(Vector3(-5, 0, -5)), Minimap.Kind.ENEMY)
	assert_true(mm.actor_visible("self"), "self always")
	assert_true(mm.actor_visible("mate"), "teammate always")
	assert_false(mm.actor_visible("foe"), "enemy hidden before firing")
	mm.reveal("foe")
	assert_true(mm.actor_visible("foe"), "firing reveals enemy")
	mm._process(Minimap.REVEAL_SECS + 0.1)
	assert_false(mm.actor_visible("foe"), "reveal expires")

func test_ping_expires_and_caps() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	for i in range(6):
		mm.add_ping(Vector3(i, 0, 0))
	assert_eq(mm.ping_count(), 4, "ping cap 4")
	mm._process(Minimap.PING_SECS + 0.1)
	assert_eq(mm.ping_count(), 0, "pings expire")

func test_hud_editor_layout_keys() -> void:
	assert_true(FeelHudLayout.is_known("MINIMAP"), "minimap editable")
	assert_true(FeelHudLayout.is_known("PING"), "ping button editable")
	var layout := FeelHudLayout.new()
	assert_true(layout.move_button("MINIMAP", Vector2(-600, -300)), "move minimap")
	assert_true(layout.resize_button("MINIMAP", 1.5), "resize minimap")
	var restored := FeelHudLayout.from_dict(layout.to_dict())
	assert_eq(restored.button_rect("MINIMAP")["pos"], Vector2(-600, -300), "persisted")
	var ui := TouchUI.new()
	add_child_autofree(ui)
	await wait_frames(2)
	assert_not_null(ui.minimap, "touch UI builds minimap")
	assert_true(ui._hud_buttons.has("PING"), "ping button built")
	assert_true(ui.move_hud_button("MINIMAP", Vector2(-600, -300)), "editor move applies")
