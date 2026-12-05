## Building (mundo.html ~1521-1594): build mode toggle/selection/rotation, every piece type placed
## (cost paid, +4 XP, quest 'build', collision box/surface/circle added, surfaces standable through
## cols.ground_at), refusal messages (materials, duplicate, too far / plaza), pared/muro orientation from
## the aim point, rampa/forja orientation from P.yaw + bm.rot, stacking on a floor, removal refund
## floor(need/2), aim ray, ghost transform, P.adm.free, near_forge and serialize/deserialize.
## Uses World.new() (no world generation): terrain only, no trees/rocks colliders.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const B := preload("res://scripts/sim/building.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


func hit_at(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.ground(x, z), z)


func sel(w, id: String) -> void:
	B.select_piece(w, B.ptypes().find(id))


func run(h) -> void:
	var w = World.new()
	var P = w.P
	var bm := B.bm(w)

	# ---- table / mode ----
	h.eq(B.ptypes(), ["hoguera", "suelo", "pared", "muro", "rampa", "forja"], "PTYPES order")
	h.eq(bm.on, false, "build mode starts off")
	B.toggle_build(w)
	h.eq(bm.on, true, "B turns build mode on")
	h.eq(w.last_msg(), "Modo construcción", "toggle message")
	var nm: int = w.msgs.size()
	B.toggle_build(w)
	h.eq(bm.on, false, "B again turns it off")
	h.eq(w.msgs.size(), nm, "no message when leaving")
	B.toggle_build(w)
	B.select_piece(w, 3)
	h.eq(int(bm.sel), 3, "Digit4 selects muro")
	B.wheel(w, 1)
	h.eq(int(bm.sel), 4, "wheel down +1")
	B.select_piece(w, 0)
	B.wheel(w, -1)
	h.eq(int(bm.sel), 5, "wheel up wraps to last piece")
	B.select_piece(w, 9)
	h.eq(int(bm.sel), 5, "out of range digit ignored")
	for i in 4:
		B.rotate(w)
	h.eq(int(bm.rot), 0, "R four times wraps rot to 0")
	B.rotate(w)
	h.eq(int(bm.rot), 1, "R once: rot 1")
	bm.rot = 0
	h.eq(B.need_txt({"madera": 5, "piedra": 3}), "5 madera, 3 piedra", "needTxt")
	var rows: Array = B.build_rows(w)
	h.eq(rows.size(), 6, "renderBuild rows")
	h.eq(rows[0].n, "Hoguera", "row name")
	h.eq(rows[5].need_txt, "8 piedra, 2 hierro", "forja need text")

	# ---- refusals ----
	P.pos = Vector3(70, Terrain.ground(70, 0), 0)
	P.yaw = 0.0
	sel(w, "hoguera")
	var r = B.place_build(w, hit_at(60.3, 0.2))
	h.ok(r == null, "no materials: nothing placed")
	h.eq(w.last_msg(), "Te faltan materiales: 5 madera, 3 piedra", "no materials message")
	h.eq(B.pieces(w).size(), 0, "no piece")
	P.inv.madera = 60
	P.inv.piedra = 40
	P.inv.hierro = 5
	r = B.place_build(w, hit_at(70 + 20, 0))
	h.ok(r == null, "too far (>=16 m) refused")
	h.eq(w.last_msg(), "No puedes construir ahí", "too far message")
	var oldpos: Vector3 = P.pos
	P.pos = Vector3(10, Terrain.PLAZA_Y, 10)
	r = B.place_build(w, hit_at(12, 12))
	h.ok(r == null, "inside plaza+2 refused")
	h.eq(w.last_msg(), "No puedes construir ahí", "plaza message")
	P.pos = oldpos
	h.eq(int(P.inv.madera), 60, "refusals cost nothing")

	# ---- hoguera ----
	P.q.i = 1 # "Un fuego para el campamento" (type build, arg hoguera)
	var xp0: int = P.xp
	var t = B.build_target(w, hit_at(60.3, 0.2))
	h.near(t.x, 60.5, 1e-9, "hoguera snaps to 0.5 m (x)")
	h.near(t.z, 0.0, 1e-9, "hoguera snaps to 0.5 m (z)")
	h.near(t.y, w.cols.ground_at(60.5, 0, Terrain.ground(60.3, 0.2) + 0.4), 1e-9, "hoguera y = groundAt(x,z,hit.y+.4)")
	h.eq(t.ok, true, "hoguera target ok")
	r = B.place_build(w, hit_at(60.3, 0.2))
	h.ok(r != null, "hoguera placed")
	h.eq(int(P.inv.madera), 55, "hoguera cost madera 5")
	h.eq(int(P.inv.piedra), 37, "hoguera cost piedra 3")
	h.eq(P.xp, xp0 + 4, "placing gives 4 XP")
	h.eq(P.q.n, 1, "quest 'build hoguera' progressed")
	h.eq(P.q.done, true, "quest done")
	h.eq(w.fires.size(), 1, "hoguera added to fires")
	h.ok(w.cols.blocked(60.5, 0, 0.1), "hoguera collision circle")
	var fcol: Array = w.cols.near_cols(60.5, 0).filter(func(o): return o.t == "fire")
	h.eq(fcol.size(), 1, "circle typed 'fire'")
	h.near(fcol[0].r, 0.55, 1e-9, "fire circle r .55")
	r = B.place_build(w, hit_at(60.3, 0.2))
	h.ok(r == null, "duplicate refused")
	h.eq(w.last_msg(), "Ya hay una pieza ahí", "duplicate message")
	h.eq(int(P.inv.madera), 55, "duplicate costs nothing")

	# ---- suelo ----
	sel(w, "suelo")
	t = B.build_target(w, hit_at(66.4, 0.9))
	var ys: float = maxf(maxf(maxf(Terrain.ground(66, 0), Terrain.ground(64.7, -1.3)), maxf(Terrain.ground(67.3, -1.3), Terrain.ground(64.7, 1.3))), Terrain.ground(67.3, 1.3))
	h.near(t.x, 66.0, 1e-9, "suelo snaps to 3 m grid (x)")
	h.near(t.z, 0.0, 1e-9, "suelo snaps to 3 m grid (z)")
	h.near(t.y, ys, 1e-9, "suelo y = max ground of 5 samples")
	r = B.place_build(w, hit_at(66.4, 0.9))
	h.ok(r != null, "suelo placed")
	h.eq(int(P.inv.madera), 51, "suelo cost madera 4")
	h.eq(w.cols.surfs.size(), 1, "suelo adds a surface")
	var ysd: float = r.y
	h.near(w.cols.ground_at(66, 0, ysd + 1), ysd + 0.25, 1e-9, "standing on suelo: ground_at = y+.25")
	h.near(w.cols.ground_at(67.4, 1.4, ysd + 1), ysd + 0.25, 1e-9, "suelo surface covers 3x3")
	h.near(w.cols.ground_at(67.6, 0, ysd + 1), Terrain.ground(67.6, 0), 1e-9, "outside the 3x3 only terrain")

	# ---- pared on the floor (stacking + orientation from the aim point) ----
	sel(w, "pared")
	var hp_ := Vector3(67.2, ysd + 0.25, 0.1) # aim on the floor, east side of the cell
	t = B.build_target(w, hp_)
	h.eq(int(t.r), 1, "pared r from aim: |ox|>|oz|, ox>0 -> 1")
	h.near(t.y, maxf(Terrain.ground(67.5, 0) - 0.05, ysd + 0.25), 1e-9, "pared sits on the floor level y+.25")
	r = B.place_build(w, hp_)
	h.ok(r != null, "pared placed")
	h.eq(int(P.inv.madera), 47, "pared cost madera 4")
	h.eq(w.cols.boxes.size(), 1, "pared adds a box")
	var bx: Dictionary = w.cols.boxes[0]
	h.near(bx.x0, 67.5 - 0.125, 1e-9, "r odd: box thin in x (x0)")
	h.near(bx.x1, 67.5 + 0.125, 1e-9, "box x1")
	h.near(bx.z0, -1.5, 1e-9, "box z0")
	h.near(bx.y1, r.y + 3, 1e-9, "box top y+3")
	var pushed: Vector2 = w.cols.push_boxes_xz(67.3, 0, 0.4, r.y + 0.5, 1.8)
	h.ok(pushed.x < 67.5 - 0.125 - 0.39, "wall pushes the player out")
	h.near(w.cols.ground_at(67.5, 0, r.y + 3.2), r.y + 3, 1e-9, "wall top is standable")
	t = B.build_target(w, Vector3(66.1, ysd + 0.25, -1.2))
	h.eq(int(t.r), 2, "pared r from aim: oz<0 -> 2")
	t = B.build_target(w, Vector3(64.8, ysd + 0.25, 0.1))
	h.eq(int(t.r), 3, "pared r from aim: ox<0 -> 3")
	t = B.build_target(w, Vector3(66.1, ysd + 0.25, 1.2))
	h.eq(int(t.r), 0, "pared r from aim: oz>0 -> 0")
	bm.rot = 2
	t = B.build_target(w, Vector3(66.1, ysd + 0.25, 1.2))
	h.eq(int(t.r), 0, "bm.rot does not rotate walls")
	bm.rot = 0
	r = B.place_build(w, hp_)
	h.eq(w.last_msg(), "Ya hay una pieza ahí", "same wall twice refused")
	var g: Dictionary = B.ghost(B.build_target(w, Vector3(66.1, ysd + 0.25, 1.2)))
	h.near(g.pos.z, 1.5, 1e-5, "ghost of wall at edge (z+1.5)")
	h.near(g.pos.y, ysd + 0.25 + 1.35, 1e-5, "ghost of wall y+1.35 (Vector3 is float32)")

	# ---- muro ----
	sel(w, "muro")
	var hm := Vector3(66.1, ysd + 0.25, -1.2)
	r = B.place_build(w, hm)
	h.ok(r != null, "muro placed")
	h.eq(int(P.inv.piedra), 32, "muro cost piedra 5")
	bx = w.cols.boxes[1]
	h.near(bx.z1 - bx.z0, 0.4, 1e-9, "muro thickness .4 (r even: thin in z)")
	h.near(bx.x1 - bx.x0, 3.0, 1e-9, "muro width 3")
	h.near((bx.z0 + bx.z1) / 2, -1.5, 1e-9, "muro at the south edge")

	# ---- rampa ----
	sel(w, "rampa")
	P.yaw = PI / 2
	t = B.build_target(w, hit_at(72.2, 0.3))
	h.eq(int(t.r), 1, "rampa r = round(yaw/(PI/2)) + rot")
	B.rotate(w)
	t = B.build_target(w, hit_at(72.2, 0.3))
	h.eq(int(t.r), 2, "rampa r follows R")
	bm.rot = 0
	P.yaw = -PI
	t = B.build_target(w, hit_at(72.2, 0.3))
	h.eq(int(t.r), 2, "negative yaw: (-2+0)&3 = 2")
	P.yaw = PI / 2
	r = B.place_build(w, hit_at(72.2, 0.3))
	h.ok(r != null, "rampa placed")
	h.eq(int(P.inv.madera), 42, "rampa cost madera 5")
	var yr: float = r.y
	h.near(w.cols.ground_at(73.4, 0, yr + 5), yr + JS.clampf_js(1.4 / 3 + 0.5, 0, 1) * 3 + 0.12, 1e-6, "ramp high side")
	h.near(w.cols.ground_at(72.0, 0, yr + 2), yr + 0.5 * 3 + 0.12, 1e-6, "ramp middle y+1.62")
	h.near(w.cols.ground_at(70.6, 0, yr + 0.5), maxf(Terrain.ground(70.6, 0), yr + JS.clampf_js(-1.4 / 3 + 0.5, 0, 1) * 3 + 0.12), 1e-6, "ramp low side")

	# ---- forja ----
	sel(w, "forja")
	P.yaw = 0.0
	t = B.build_target(w, hit_at(78.3, 3.2))
	h.eq(int(t.r), 2, "forja r = round(yaw/(PI/2))+2+rot")
	h.near(t.x, 78.5, 1e-9, "forja snaps 0.5 m")
	h.near(t.z, 3.0, 1e-9, "forja snaps 0.5 m (z)")
	h.eq(B.near_forge(w), false, "no forge near yet")
	r = B.place_build(w, hit_at(78.3, 3.2))
	h.ok(r != null, "forja placed")
	h.eq(int(P.inv.piedra), 24, "forja cost piedra 8")
	h.eq(int(P.inv.hierro), 3, "forja cost hierro 2")
	var fc: Array = w.cols.near_cols(78.5, 3).filter(func(o): return o.t == "forja")
	h.eq(fc.size(), 1, "forja circle typed 'forja'")
	h.near(fc[0].r, 1.0, 1e-9, "forja circle r 1")
	h.eq(B.near_forge(w), false, "forge 8.5 m away is not near")
	P.pos = Vector3(76, P.pos.y, 2)
	h.eq(B.near_forge(w), true, "forge within 5 m is near")
	P.pos = oldpos
	h.eq(B.pieces(w).size(), 6, "six pieces placed")
	h.eq(P.xp, xp0 + 24, "6 placements x 4 XP")

	# ---- aim ray / target update ----
	var hit = B.aim_build(w, Vector3(66, ysd + 5, 0.4), Vector3(0, -1, 0))
	h.ok(hit != null and hit.y <= ysd + 0.25 and hit.y > ysd + 0.25 - 0.45, "aim ray stops on the floor surface")
	hit = B.aim_build(w, Vector3(90, Terrain.ground(90, 0) + 5, 0), Vector3(0, -1, 0))
	h.ok(hit != null and hit.y < Terrain.ground(90, 0), "aim ray stops under the terrain")
	h.ok(B.aim_build(w, Vector3(90, Terrain.ground(90, 0) + 50, 0), Vector3(0, 1, 0)) == null, "aim ray into the sky: null")
	B.update_target(w, hit_at(66.4, 0.9))
	h.ok(bm.t != null, "update_target sets bm.t while on")
	w.playing = false
	B.update_target(w, hit_at(66.4, 0.9))
	h.ok(bm.t == null, "update_target clears bm.t when not playing")
	w.playing = true

	# ---- serialize / deserialize ----
	var data: Array = B.serialize(w)
	h.eq(data.size(), 6, "serialize: 6 pieces")
	h.eq(data[0].keys(), ["id", "type", "x", "y", "z", "r"], "pieceData fields")
	var w2 = World.new()
	B.deserialize(w2, data)
	h.eq(B.pieces(w2).size(), 6, "deserialize: 6 pieces")
	h.eq(w2.cols.boxes.size(), 2, "deserialize: 2 boxes")
	h.eq(w2.cols.surfs.size(), 2, "deserialize: 2 surfaces")
	h.eq(w2.fires.size(), 1, "deserialize: 1 fire")
	h.near(w2.cols.ground_at(66, 0, ysd + 1), ysd + 0.25, 1e-9, "deserialized floor standable")
	B.deserialize(w2, data)
	h.eq(B.pieces(w2).size(), 6, "deserialize replaces, does not duplicate")
	B.add_piece(w2, {"id": "zz", "type": "torre", "x": 0, "y": 0, "z": 0, "r": 0})
	h.eq(B.pieces(w2).size(), 6, "unknown type ignored")

	# ---- removal (refund floor(v/2)) ----
	var hb := Vector3(78.5, r.y + 0.6, 3)
	var removed := B.remove_build(w, hb)
	h.eq(removed, r.id, "X removes the aimed forja")
	h.eq(w.last_msg(), "Pieza quitada: recuperas la mitad", "remove message")
	h.eq(int(P.inv.piedra), 28, "forja refund piedra 4")
	h.eq(int(P.inv.hierro), 4, "forja refund hierro 1")
	h.eq(fc[0].off, true, "forja circle switched off")
	h.ok(not w.cols.blocked(78.5, 3, 0.1), "forja no longer blocks")
	removed = B.remove_build(w, Vector3(60.5, w.fires[0].y + 0.3, 0))
	h.ok(removed != "", "hoguera removed")
	h.eq(w.fires.size(), 0, "fire list emptied")
	h.eq(int(P.inv.madera), 44, "hoguera refund madera 2")
	h.eq(int(P.inv.piedra), 29, "hoguera refund piedra 1")
	removed = B.remove_build(w, Vector3(66, ysd + 0.1, 0))
	h.ok(removed != "", "suelo removed")
	h.eq(w.cols.surfs.size(), 1, "floor surface removed")
	h.near(w.cols.ground_at(66, 0, ysd + 1), Terrain.ground(66, 0), 1e-9, "no floor: terrain again")
	removed = B.remove_build(w, Vector3(95, 0, 40))
	h.eq(removed, "", "nothing near")
	h.eq(w.last_msg(), "Apunta a una pieza para quitarla", "nothing to remove message")

	# ---- admin free ----
	for k in ["madera", "piedra", "hierro"]:
		P.inv[k] = 0
	P.adm.free = true
	sel(w, "forja")
	r = B.place_build(w, hit_at(80.3, -4.2))
	h.ok(r != null, "P.adm.free builds without materials")
	h.eq(int(P.inv.piedra), 0, "free: nothing paid")
	P.adm.free = false
	h.finished = true
