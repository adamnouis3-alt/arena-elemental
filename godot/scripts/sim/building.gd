## Building ("construcción", mundo.html ~1521-1594): PIECES, build mode, placement, removal, saves.
##
## API (all static, `w` = World):
##   table() / ptypes()               table (Ref.t("PIECES")) and its ids, in reference order
##   bm(w) -> Dictionary               build-mode state {on, sel, rot, t}; w.bm if World has it, else w meta
##   pieces(w) -> Dictionary           id -> piece q {id,type,x,y,z,r,cx,cz,c:Vector3,box,surf,col}; w.pieces or meta
##   toggle_build(w)                   B: on/off, msg 'Modo construcción' when turning on
##   select_piece(w, i)                Digit1..6 -> i 0..5 ; wheel(w, dir) dir=+1/-1 ; rotate(w) R: rot=(rot+1)&3
##   aim_build(w, origin, dir)         ray-march the camera ray (t .5..22 step .1) -> Vector3 hit or null
##   build_target(w, hit) -> {type,x,y,z,r,ok,dup} or null    (snapping/height/dup/distance rules)
##   update_target(w, hit)             bm.t = build_target (or null when off / not playing / hit null)
##   ghost(t) -> {pos,rot:Vector3 (euler, order YXZ),color}   ghost mesh transform for the UI layer
##   place_build(w, hit = null)        click: uses bm.t when hit is null; refusal msgs; pay, +4 XP, quest 'build'
##   remove_build(w, hit)              X / right click: nearest piece centre < 2.4 m, refund floor(need/2)
##   add_piece(w, p) / remove_piece(w, id)   raw add/remove (network 'build'/'unbuild' and loading)
##   can(P, need) / pay(P, need) / need_txt(need)   materials (P.adm.free bypasses both)
##   build_rows(w) -> [{i,id,n,need_txt,sel,can}] + HINT_KEYS / HINT_TOUCH   data for renderBuild
##   near_forge(w)                     built forja < 5 m or the village forge < 5 m
##   serialize(w) -> Array             pieceData list (save 'builds' / worldState)
##   deserialize(w, arr)               remove all pieces, then add_piece each (load / host world)
## Collision: walls add an AABB to w.cols.boxes, floors/ramps a surface to w.cols.surfs (both read by
## cols.ground_at), forja/hoguera a circle (add_col r 1 't=forja' / r .55 't=fire'); hogueras are also
## appended to w.fires (warmth, respawn, mobs keep away).
## Skipped (visual only): meshes, wood texture (its rnd draws happen in worldgen), ghost materials,
## burst particles, updateFires (flame animation, lights and its per-frame rnd particle draws).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

## renderBuild hint lines (mundo.html ~1588)
const HINT_KEYS := "Clic: colocar · R: girar · X o clic derecho: quitar · 1–6 o rueda: pieza · P: plano · N: casas · K: constructores · B: salir"
const HINT_TOUCH := "Atacar: colocar · Potente: girar · Elemento: cambiar pieza · Usar: quitar · Construir: salir"
const GHOST_OK := Color8(0x6a, 0xff, 0x8a)
const GHOST_BAD := Color8(0xff, 0x5a, 0x5a)


static func table() -> Array:
	return Ref.t("PIECES")


static func ptypes() -> Array:
	var a: Array = []
	for p in table():
		a.append(p.id)
	return a


static func piece_def(type: String):
	for p in table():
		if p.id == type:
			return p
	return null


# ---------------- state storage ----------------
static func bm(w) -> Dictionary:
	var b = w.get("bm")
	if b is Dictionary:
		return b
	if not w.has_meta("bm"):
		w.set_meta("bm", {"on": false, "sel": 0, "rot": 0, "t": null})
	return w.get_meta("bm")


static func pieces(w) -> Dictionary:
	var p = w.get("pieces")
	if p is Dictionary:
		return p
	if not w.has_meta("pieces"):
		w.set_meta("pieces", {})
	return w.get_meta("pieces")


# ---------------- materials ----------------
## const can=need=>P.adm.free||Object.entries(need).every(([k,v])=>P.inv[k]>=v)
static func can(P, need: Dictionary) -> bool:
	if P.adm.free:
		return true
	for k in need:
		if int(P.inv.get(k, 0)) < int(need[k]):
			return false
	return true


static func pay(P, need: Dictionary) -> void:
	if P.adm.free:
		return
	for k in need:
		P.inv[k] = int(P.inv.get(k, 0)) - int(need[k])


## needTxt: "5 madera, 3 piedra"
static func need_txt(need: Dictionary) -> String:
	var a: PackedStringArray = []
	for k in need:
		a.append("%d %s" % [int(need[k]), Ref.item_name(k).to_lower()])
	return ", ".join(a)


# ---------------- pieces ----------------
## dirR=r=>({x:sin(r*PI/2),z:cos(r*PI/2)})
static func dir_r(r: int) -> Vector2:
	return Vector2(sin(r * PI / 2), cos(r * PI / 2))


static func _fix2(v: float) -> float:
	return JS.js_round(v * 100.0) / 100.0 # +v.toFixed(2)


## pieceData
static func piece_data(q: Dictionary) -> Dictionary:
	return {"id": q.id, "type": q.type, "x": _fix2(q.x), "y": _fix2(q.y), "z": _fix2(q.z), "r": int(q.r)}


## function addPiece(p)
static func add_piece(w, p) -> void:
	if not (p is Dictionary) or not p.has("id"):
		return
	var P_ := pieces(w)
	if P_.has(p.id) or not ptypes().has(p.get("type")):
		return
	var x: float = float(p.x)
	var y: float = float(p.y)
	var z: float = float(p.z)
	var r: int = int(p.get("r", 0))
	var q := {"id": p.id, "type": p.type, "x": x, "y": y, "z": z, "r": r,
		"cx": JS.js_round(x / 3) * 3, "cz": JS.js_round(z / 3) * 3, "box": null, "surf": null, "col": null, "c": Vector3.ZERO}
	var d := dir_r(r)
	var type: String = p.type
	if type == "suelo":
		q.surf = {"x0": x - 1.5, "x1": x + 1.5, "z0": z - 1.5, "z1": z + 1.5, "h": func(_x: float, _z: float) -> float: return y + 0.25}
		q.c = Vector3(x, y + 0.1, z)
	elif type == "pared" or type == "muro":
		var th := 0.4 if type == "muro" else 0.25
		var cx := x + d.x * 1.5
		var cz := z + d.y * 1.5
		if r % 2 == 0:
			q.box = {"x0": cx - 1.5, "x1": cx + 1.5, "z0": cz - th / 2, "z1": cz + th / 2, "y0": y - 0.3, "y1": y + 3}
		else:
			q.box = {"x0": cx - th / 2, "x1": cx + th / 2, "z0": cz - 1.5, "z1": cz + 1.5, "y0": y - 0.3, "y1": y + 3}
		q.c = Vector3(cx, y + 1.5, cz)
	elif type == "rampa":
		q.surf = {"x0": x - 1.5, "x1": x + 1.5, "z0": z - 1.5, "z1": z + 1.5,
			"h": func(hx: float, hz: float) -> float: return y + JS.clampf_js(((hx - x) * d.x + (hz - z) * d.y) / 3 + 0.5, 0, 1) * 3 + 0.12}
		q.c = Vector3(x, y + 1.5, z)
	elif type == "forja":
		q.col = w.cols.set_h(w.cols.add_col(x, z, 1, "forja"), 1.8, y) # heights: collision.gd
		q.c = Vector3(x, y + 0.5, z)
	else: # hoguera
		q.col = w.cols.set_h(w.cols.add_col(x, z, 0.55, "fire"), 0.9, y)
		w.fires.append(q)
		q.c = Vector3(x, y + 0.3, z)
	if q.box != null:
		w.cols.boxes.append(q.box)
	if q.surf != null:
		w.cols.surfs.append(q.surf)
	P_[q.id] = q
	w.fx({"k": "piece_add", "id": q.id})


## function removePiece(id)
static func remove_piece(w, id: String) -> void:
	var P_ := pieces(w)
	if not P_.has(id):
		return
	var q: Dictionary = P_[id]
	if q.box != null:
		w.cols.boxes.erase(q.box)
	if q.surf != null:
		w.cols.surfs.erase(q.surf)
	if q.col != null:
		q.col.off = true
	w.fires.erase(q)
	P_.erase(id)
	w.fx({"k": "piece_remove", "id": id})


# ---------------- build mode ----------------
## function toggleBuild()
static func toggle_build(w) -> void:
	var b := bm(w)
	b.on = not b.on
	if b.on:
		w.msg("Modo construcción")


static func select_piece(w, i: int) -> void:
	if i >= 0 and i < table().size():
		bm(w).sel = i


static func wheel(w, dir: int) -> void:
	var n := table().size()
	var b := bm(w)
	b.sel = (int(b.sel) + (1 if dir > 0 else -1) + n) % n


static func rotate(w) -> void:
	var b := bm(w)
	b.rot = (int(b.rot) + 1) & 3


## surfHit(x,y,z)
static func surf_hit(w, x: float, y: float, z: float) -> bool:
	for s in w.cols.surfs:
		if x >= s.x0 and x <= s.x1 and z >= s.z0 and z <= s.z1:
			var t: float = s.h.call(x, z)
			if y <= t and y > t - 0.45:
				return true
	for b in w.cols.boxes:
		if x >= b.x0 - 0.05 and x <= b.x1 + 0.05 and z >= b.z0 - 0.05 and z <= b.z1 + 0.05 and y >= b.y0 and y <= b.y1:
			return true
	return false


## aimBuild(): march the camera ray; first point under the terrain or inside a built piece.
static func aim_build(w, o: Vector3, dir: Vector3):
	var t := 0.5
	while t < 22:
		var x := o.x + dir.x * t
		var y := o.y + dir.y * t
		var z := o.z + dir.z * t
		if y < Terrain.ground(x, z) or surf_hit(w, x, y, z):
			return Vector3(x, y, z)
		t += 0.1
	return null


## function buildTarget() — `hit` is aimBuild's result.
static func build_target(w, hit):
	if hit == null:
		return null
	var P = w.P
	var b := bm(w)
	var def: Dictionary = table()[int(b.sel)]
	var type: String = def.id
	var cx := JS.js_round(hit.x / 3) * 3
	var cz := JS.js_round(hit.z / 3) * 3
	var r: int = int(b.rot)
	var x := cx
	var z := cz
	if type == "pared" or type == "muro":
		var ox: float = hit.x - cx
		var oz: float = hit.z - cz
		r = (1 if ox > 0 else 3) if absf(ox) > absf(oz) else (0 if oz > 0 else 2)
	var q4 := int(JS.js_round(P.yaw / (PI / 2)))
	if type == "rampa":
		r = (q4 + int(b.rot)) & 3
	var y: float
	if type == "forja":
		r = (q4 + 2 + int(b.rot)) & 3
	if type == "hoguera" or type == "forja":
		x = JS.js_round(hit.x * 2) / 2
		z = JS.js_round(hit.z * 2) / 2
		y = w.cols.ground_at(x, z, hit.y + 0.4)
	else:
		var d := dir_r(r)
		var terr: float
		if type == "suelo" or type == "rampa":
			terr = maxf(maxf(maxf(Terrain.ground(cx, cz), Terrain.ground(cx - 1.3, cz - 1.3)), maxf(Terrain.ground(cx + 1.3, cz - 1.3), Terrain.ground(cx - 1.3, cz + 1.3))), Terrain.ground(cx + 1.3, cz + 1.3))
		else:
			terr = Terrain.ground(cx + d.x * 1.5, cz + d.y * 1.5) - 0.05
		y = terr
		for q in pieces(w).values():
			if q.cx != cx or q.cz != cz:
				continue
			var lv: float = q.y + 0.25 if q.type == "suelo" else (-1e9 if q.type == "hoguera" or q.type == "forja" else q.y + 3)
			if lv <= hit.y + 1.3 and lv > y:
				y = lv
	var dup := false
	for q in pieces(w).values():
		if q.type == type and absf(q.x - x) < 0.3 and absf(q.z - z) < 0.3 and absf(q.y - y) < 0.3 and ((type != "pared" and type != "muro") or int(q.r) == r):
			dup = true
			break
	var ok: bool = can(P, def.need) and not dup and JS.hypot(x, z) > Terrain.PLAZA + 2 and JS.hypot(x - P.pos.x, z - P.pos.z) < 16 and not load("res://scripts/sim/civs.gd").in_safe(w, x, z, 4)
	return {"type": type, "x": x, "y": y, "z": z, "r": r, "ok": ok, "dup": dup}


## updateGhost() minus the meshes: keeps bm.t current.
static func update_target(w, hit) -> void:
	var b := bm(w)
	if not b.on or not w.playing:
		b.t = null
		return
	b.t = build_target(w, hit)


## Ghost transform for the scene layer (updateGhost positions/rotations).
static func ghost(t) -> Dictionary:
	if t == null:
		return {}
	var d := dir_r(int(t.r))
	var pos: Vector3
	var rot := Vector3.ZERO
	if t.type == "suelo":
		pos = Vector3(t.x, t.y + 0.125, t.z)
	elif t.type == "pared" or t.type == "muro":
		pos = Vector3(t.x + d.x * 1.5, t.y + 1.35, t.z + d.y * 1.5)
		rot.y = t.r * PI / 2
	elif t.type == "rampa":
		pos = Vector3(t.x, t.y + 1.5, t.z)
		rot = Vector3(-PI / 4, t.r * PI / 2, 0)
	else:
		pos = Vector3(t.x, t.y + 0.2, t.z)
		rot.y = t.r * PI / 2
	return {"type": t.type, "pos": pos, "rot": rot, "color": GHOST_OK if t.ok else GHOST_BAD}


## function placeBuild() — returns the new piece data or null.
static func place_build(w, hit = null):
	var b := bm(w)
	var t = b.t if hit == null else build_target(w, hit)
	if t == null:
		return null
	var def: Dictionary = table()[int(b.sel)]
	if not t.ok:
		if not can(w.P, def.need):
			w.msg("Te faltan materiales: " + need_txt(def.need))
		elif t.dup:
			w.msg("Ya hay una pieza ahí")
		else:
			w.msg("No puedes construir ahí")
		return null
	var Combat = load("res://scripts/sim/combat.gd")
	pay(w.P, def.need)
	Combat.gain_xp(w, 4)
	Combat.q_event(w, "build", t.type)
	var p := {"id": w.uid(), "type": t.type, "x": _fix2(t.x), "y": _fix2(t.y), "z": _fix2(t.z), "r": int(t.r)}
	add_piece(w, p)
	w.fx({"k": "burst", "p": Vector3(t.x, t.y + 0.3, t.z), "c": "#c8a878"})
	return p


## function removeBuild() — returns the removed id or "".
static func remove_build(w, hit) -> String:
	if hit == null:
		return ""
	var best = null
	var bd := 2.4
	for q in pieces(w).values():
		var dd: float = q.c.distance_to(hit)
		if dd < bd:
			bd = dd
			best = q
	if best == null:
		w.msg("Apunta a una pieza para quitarla")
		return ""
	var need: Dictionary = piece_def(best.type).need
	for k in need:
		w.P.inv[k] = int(w.P.inv.get(k, 0)) + int(floor(int(need[k]) / 2.0))
	var id: String = best.id
	remove_piece(w, id)
	w.msg("Pieza quitada: recuperas la mitad")
	return id


## renderBuild() data
static func build_rows(w) -> Array:
	var a: Array = []
	var L := table()
	for i in L.size():
		a.append({"i": i, "id": L[i].id, "n": L[i].n, "need_txt": need_txt(L[i].need), "sel": i == int(bm(w).sel), "can": can(w.P, L[i].need)})
	return a


## nearForge()
static func near_forge(w) -> bool:
	for q in pieces(w).values():
		if q.type == "forja" and JS.hypot(q.x - w.P.pos.x, q.z - w.P.pos.z) < 5:
			return true
	var V = w.village
	return V != null and V.has("fx") and JS.hypot(V.fx - w.P.pos.x, V.fz - w.P.pos.z) < 5


# ---------------- persistence ----------------
static func serialize(w) -> Array:
	var a: Array = []
	for q in pieces(w).values():
		a.append(piece_data(q))
	return a


static func deserialize(w, arr) -> void:
	for id in pieces(w).keys():
		remove_piece(w, id)
	if arr is Array:
		for p in arr:
			add_piece(w, p)
