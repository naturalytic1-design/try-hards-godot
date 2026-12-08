## Join-by-IP tests — the JoinUI direct-IP field (NetUI stream).
## The IP field + JOIN button must show in every JoinUI state
## (searching, host list, empty) and emit join_ip_requested with the
## trimmed address; an empty field emits nothing. Existing host-row
## selection keeps working.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

## NOTE: search under join._root (the LIVE layout), not the whole JoinUI:
## _build() frees the old root with queue_free(), so a stale root — with
## its own IP field and JOIN button — is still in the tree until the end
## of the frame. Counting the whole JoinUI would count the stale copies.
func _ip_field(join: JoinUI) -> LineEdit:
	var fields: Array[Node] = join._root.find_children("*", "LineEdit", true, false)
	assert_eq(fields.size(), 1, "exactly one IP field")
	return fields[0] as LineEdit

func _join_button(join: JoinUI) -> Button:
	var buttons: Array[Node] = join._root.find_children("*", "Button", true, false)
	for b in buttons:
		if (b as Button).text == "JOIN":
			return b as Button
	return null

func _button_texts(join: JoinUI) -> Array[String]:
	var texts: Array[String] = []
	for b in join._root.find_children("*", "Button", true, false):
		texts.append((b as Button).text)
	return texts

# --- visible in all three states ---

func test_ip_field_shows_while_searching() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	assert_true(join.is_searching(), "searching state")
	var field := _ip_field(join)
	assert_not_null(field, "the IP field shows while searching")
	assert_eq(field.placeholder_text, "HOST IP", "the placeholder says what to type (shortened so it is not clipped)")
	assert_true(_button_texts(join).has("JOIN"), "the JOIN button shows while searching")
	assert_true(_button_texts(join).has("BACK"), "BACK still shows while searching")

func test_ip_field_shows_with_host_list() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	join.set_hosts([{"id": "a", "name": "PATRICK'S MATCH", "player_count": 3, "max_players": 8}])
	assert_false(join.is_searching(), "list state")
	assert_eq(join.host_count(), 1, "one host listed")
	assert_not_null(_ip_field(join), "the IP field shows with a host list")
	assert_true(_button_texts(join).has("JOIN"), "the JOIN button shows with a host list")
	assert_true(_button_texts(join).has("PATRICK'S MATCH  •  3/8"), "the host row still shows")

func test_ip_field_shows_when_empty() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	join.set_hosts([])
	var labels: Array[Node] = join._root.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for l in labels:
		texts.append((l as Label).text)
	assert_true(texts.has("NO MATCHES FOUND"), "empty state")
	assert_not_null(_ip_field(join), "the IP field shows when no matches are found")
	assert_true(_button_texts(join).has("JOIN"), "the JOIN button shows when no matches are found")
	assert_true(_button_texts(join).has("REFRESH"), "REFRESH still shows when empty")
	assert_true(_button_texts(join).has("BACK"), "BACK still shows when empty")

# --- JOIN behaviour ---

func test_join_with_address_emits_trimmed_ip() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	var got := {"count": 0, "address": ""}
	join.join_ip_requested.connect(func(address: String) -> void:
		got["count"] += 1
		got["address"] = address)
	var field := _ip_field(join)
	field.text = "  192.168.1.5  "
	# text set directly does not fire text_changed; the button reads the field.
	_join_button(join).pressed.emit()
	assert_eq(got["count"], 1, "one join_ip_requested")
	assert_eq(got["address"], "192.168.1.5", "the address is trimmed")

func test_join_with_empty_field_emits_nothing() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	var fired := false
	join.join_ip_requested.connect(func(_address: String) -> void: fired = true)
	_ip_field(join).text = ""
	_join_button(join).pressed.emit()
	assert_false(fired, "an empty field emits nothing")
	_ip_field(join).text = "   "
	_join_button(join).pressed.emit()
	assert_false(fired, "a whitespace-only field emits nothing")

func test_typed_ip_survives_rebuild() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	var field := _ip_field(join)
	field.text = "192.168.1.5"
	field.text_changed.emit("192.168.1.5")
	join.set_hosts([])
	assert_eq(_ip_field(join).text, "192.168.1.5", "the typed IP survives the state rebuild")

# --- existing behaviour intact ---

func test_host_row_selection_still_works() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	join.set_hosts([{"id": "a", "name": "PATRICK'S MATCH", "player_count": 3, "max_players": 8}])
	var got: Array = []
	join.host_selected.connect(func(host: Dictionary) -> void: got.append(host))
	var buttons: Array[Node] = join._root.find_children("*", "Button", true, false)
	for b in buttons:
		if (b as Button).text == "PATRICK'S MATCH  •  3/8":
			(b as Button).pressed.emit()
	assert_eq(got.size(), 1, "tapping a host row still selects it")
	assert_eq(String(got[0]["name"]), "PATRICK'S MATCH", "the selected host is the tapped row")
