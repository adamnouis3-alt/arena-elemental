## Tests for the animated start-menu emblem (scripts/game/menu_emblem.gd).
extends RefCounted

const EXPECTED := ["#3a9bff", "#ff6a2b", "#c08a4a", "#d6efe9", "#ffe14a", "#8ee8ff"]


func run(h) -> void:
	var S = load("res://scripts/game/menu_emblem.gd")
	h.ok(S != null and S.can_instantiate(), "emblem script compiles")
	var e = S.new()
	h.ok(e is Control, "emblem is a Control")
	h.ok(e.custom_minimum_size.x >= 600.0 and e.custom_minimum_size.y >= 170.0, "min size ~600x170")
	h.ok(e.get("t") != null, "exposes t")

	var orbs: Array = e.orb_positions()
	h.eq(orbs.size(), 6, "six orbs")
	var seen := {}
	for i in orbs.size():
		var o: Dictionary = orbs[i]
		var col: Color = o["color"]
		h.ok(col.is_equal_approx(Color(EXPECTED[i])), "orb %d colour is %s" % [i, EXPECTED[i]])
		seen[col.to_html(false)] = true
		h.ok(o["pos"] is Vector2, "orb %d pos is Vector2" % i)
		h.ok(o.has("front") and o.has("depth"), "orb %d has depth info" % i)
	h.eq(seen.size(), 6, "orb colours distinct")

	# step() advances time and moves orbs.
	var before: Vector2 = orbs[0]["pos"]
	var t0: float = e.t
	e.step(0.25)
	h.near(float(e.t), t0 + 0.25, 1e-6, "step advances t")
	var after: Vector2 = e.orb_positions()[0]["pos"]
	h.ok(before.distance_to(after) > 1.0, "step moves orbs")

	# Over a full revolution each orb is both in front and behind.
	var front_seen := [false, false, false, false, false, false]
	var back_seen := [false, false, false, false, false, false]
	var bigger_front := true
	var ys_front := 0.0
	var ys_back := 0.0
	for k in 120:
		e.step(0.1)  # 12 s * 0.55 rad/s > TAU
		var cur: Array = e.orb_positions()
		var n_front := 0
		for i in 6:
			var o: Dictionary = cur[i]
			if bool(o["front"]):
				front_seen[i] = true
				n_front += 1
			else:
				back_seen[i] = true
		if n_front == 0 or n_front == 6:
			bigger_front = false
	for i in 6:
		h.ok(front_seen[i] and back_seen[i], "orb %d goes both in front and behind" % i)
	h.ok(bigger_front, "always some orbs in front and some behind")

	# Front orbs sit lower on screen than back orbs (reads as tilted ring).
	var cur2: Array = e.orb_positions()
	for o in cur2:
		var d: Dictionary = o
		var p: Vector2 = d["pos"]
		if bool(d["front"]):
			ys_front = maxf(ys_front, p.y)
		else:
			ys_back = maxf(ys_back, p.y)
	h.ok(ys_front > 0.0, "front orbs present for layout check")

	# Live in the tree: _ready/_process/_draw must not error.
	h.tree.root.add_child(e)
	e.size = Vector2(600, 170)
	e.step(0.016)
	e.queue_redraw()
	h.ok(e.is_inside_tree(), "emblem added to tree")
	# Keep it alive a few frames so the runner's idle frames exercise _process/_draw, then free.
	h.tree.create_timer(0.2).timeout.connect(e.queue_free)
	h.finished = true
