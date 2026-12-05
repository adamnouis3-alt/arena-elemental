## Join menu (not in the reference): saved rooms (saved_rooms.gd), open worlds on the home network
## (lan_discovery.gd, real UDP on 127.0.0.1) and the start-card menu in ui_root.gd.
extends RefCounted

const SavedRooms := preload("res://scripts/net/saved_rooms.gd")
const Lan := preload("res://scripts/net/lan_discovery.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const World := preload("res://scripts/sim/world.gd")


func run(h) -> void:
	saved_tests(h)
	lan_packet_tests(h)
	lan_udp_tests(h)
	ui_tests(h)
	h.finished = true


func saved_tests(h) -> void:
	h.eq(SavedRooms.norm_addr(" 192.168.1.34 "), "192.168.1.34:24680", "address without port gets :24680")
	h.eq(SavedRooms.norm_addr("100.1.2.3:3000"), "100.1.2.3:3000", "explicit port kept")
	var s = SavedRooms.new()
	s.path = "user://salas-test.json"
	s.add("192.168.1.34:24680", "Casa de Yahya")
	s.add("100.64.0.9:24680")
	h.eq(s.list[0], {"name": "100.64.0.9:24680", "addr": "100.64.0.9:24680"}, "newest first; no name → address")
	s.add("192.168.1.34:24680")
	h.eq(s.list[0], {"name": "Casa de Yahya", "addr": "192.168.1.34:24680"}, "re-adding moves to top and keeps its name")
	h.eq(s.list.size(), 2, "no duplicates")
	h.ok(s.save_list(), "saved to user://")
	var s2 = SavedRooms.new()
	s2.path = s.path
	s2.load_list()
	h.eq(s2.list, s.list, "load = what was saved")
	s2.remove("192.168.1.34")
	h.eq(s2.list.size(), 1, "remove by address (port normalised)")
	for i in 20:
		s2.add("10.0.0.%d" % i)
	h.eq(s2.list.size(), SavedRooms.MAX, "list capped at %d" % SavedRooms.MAX)
	var f := FileAccess.open(s.path, FileAccess.WRITE)
	f.store_string("{roto")
	f = null
	s2.load_list()
	h.eq(s2.list, [], "corrupt file → empty list, no crash")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(s.path))


func lan_packet_tests(h) -> void:
	var b := Lan.pack({"name": "Mundo de Ana", "port": 24680, "n": 2, "max": 4, "v": "0.1.3"})
	var r := Lan.unpack(b, "192.168.1.20")
	h.eq(r, {"name": "Mundo de Ana", "ip": "192.168.1.20", "port": 24680, "n": 2, "max": 4, "v": "0.1.3"},
		"announcement round-trip; address = sender IP")
	h.eq(Lan.unpack("hola".to_utf8_buffer(), "1.2.3.4"), {}, "foreign packet ignored")
	h.eq(Lan.unpack(JSON.stringify({"g": "otro", "port": 1}).to_utf8_buffer(), "1.2.3.4"), {}, "other game ignored")
	h.eq(Lan.unpack(JSON.stringify({"g": Lan.MAGIC, "port": 0}).to_utf8_buffer(), "1.2.3.4"), {}, "bad port ignored")


func lan_udp_tests(h) -> void:
	var host = Lan.new()
	var client = Lan.new()
	h.tree.root.add_child(host)
	h.tree.root.add_child(client)
	var listening: bool = client.start_listening()
	h.ok(listening, "listener bound on UDP %d" % Lan.PORT)
	if listening:
		host.announce_to = "127.0.0.1"
		host.start_announcing(func(): return {"name": "Mundo de Yahya", "port": 24680, "n": 1, "max": 4, "v": "0.1.3"})
		var t0 := Time.get_ticks_msec()
		while client.rooms().is_empty() and Time.get_ticks_msec() - t0 < 3000:
			host.poll(1.0)
			OS.delay_msec(20)
			client.poll(0.0)
		var rooms: Array = client.rooms()
		h.eq(rooms.size(), 1, "host's world appears in the list")
		if rooms.size() == 1:
			h.eq(rooms[0].name, "Mundo de Yahya", "listed name")
			h.eq("%s:%d" % [rooms[0].ip, rooms[0].port], "127.0.0.1:24680", "listed address = sender IP + game port")
		host.stop_announcing()
		for k in client.found:
			client.found[k].seen = Time.get_ticks_msec() - Lan.TTL_MS - 1
		h.eq(client.rooms().size(), 0, "rooms not heard for 4 s disappear")
	host.stop_announcing()
	client.stop_listening()
	host.free()
	client.free()


func ui_tests(h) -> void:
	var w = World.new()
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	h.eq(ui.saved.path, "user://salas-headless.json", "headless runs never touch the player's saved rooms")
	ui.saved.list = []
	ui.start.visible = true
	h.ok(not ui.join_box.visible, "join menu closed at first")
	ui.show_join(true)
	h.ok(ui.join_box.visible, "join menu opens")
	h.eq(ui.menu.section, "unirse", "join menu = the main menu's «Unirse a una partida» section")
	h.eq(ui.join_box, ui.menu.pages.unirse, "join_box is that section's content")
	ui._render_join()
	h.ok(_texts(ui.lan_list).contains("Buscando partidas en tu red…"), "empty LAN list says it is searching")
	ui.lan.found["192.168.1.34:24680"] = {"name": "Mundo de Yahya", "ip": "192.168.1.34", "port": 24680, "n": 2, "max": 4,
		"v": "0.1.3", "seen": Time.get_ticks_msec()}
	ui._render_join()
	h.ok(_texts(ui.lan_list).contains("Mundo de Yahya · 2/4 jugadores · 192.168.1.34:24680"), "open world listed with players and address")
	ui.code_input.text = "100.64.0.9"
	ui.room_name_input.text = "Casa de Ana"
	ui.save_room()
	h.eq(ui.saved.list[0], {"name": "Casa de Ana", "addr": "100.64.0.9:24680"}, "Guardar stores the typed room with its name")
	ui._render_join()
	h.ok(_texts(ui.saved_list).contains("Casa de Ana · 100.64.0.9:24680"), "saved room listed")
	ui.room_name_input.grab_focus()
	var k := InputEventKey.new()
	k.pressed = true
	k.physical_keycode = KEY_A
	h.eq(ui.handle_input(k), false, "typing reaches the room-name field")
	ui.room_name_input.release_focus()
	ui.show_join(false)
	h.ok(not ui.lan.listening, "closing the menu stops listening")
	h.ok(not ui.join_box.visible and ui.menu.section == "inicio", "closing returns to inicio")
	ui.menu.nav.unirse.pressed.emit()
	h.ok(ui.join_box.visible, "the «Unirse a una partida» button opens it")
	ui.menu.nav.opciones.pressed.emit()
	h.ok(not ui.lan.listening, "switching to another section stops listening")
	ui.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://salas-headless.json"))


func _texts(n: Node) -> String:
	var out := []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(PackedStringArray(out))
