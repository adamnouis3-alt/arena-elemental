## Monturas de los PNJ, genérico (petición del usuario; no está en la referencia): bajarse y volver a subir a
## cualquier montura (jabalí acorazado de los jinetes enanos, caballo, jinetes espectrales…).
##
## Enlace (el mismo de boar_riders.gd): montura m.rider = id del jinete; jinete r.rides = id de la montura.
## Bajada tranquila (dismount_soft): el jinete pisa el suelo al lado, recuerda su montura (r.lmnt) y la montura
## queda a su cargo con m.ltie = {r: jinete, m: modo, t: instante}. Modos de la montura sin jinete:
##   wait   atada / suelta junto al jinete: quieta, pasta (cabeza abajo: pose 0, sin moverse)
##   lead   llevada de las riendas: sigue al jinete a LEAD_D m detrás (patrulla a pie)
##   carry  con el jinete en la silla, va a un punto que pide npc_life.gd (agua, hogar); al llegar lt.arr = true
##   fight  herida o en pelea: su propia IA (boar_riders.gd ai / la de mobs.gd); tranquila de nuevo → wait
## remount(): el jinete a REACH m de su montura sube (link del módulo de la montura: boar_riders.gd link, o el
## de shadow_riders.gd si existe y lo tiene; si no, el enlace genérico). Si el jinete muere o desaparece, la
## montura queda libre (release: el jabalí acorazado queda domable como en boar_riders.gd free_boar).
## mobs.gd update_mobs llama a mount_ai (a través de npc_life.gd ctl) para toda entidad con m.ltie.
## Sin tiradas de w.rnd. Solo anfitrión (mobs.gd y npc_life.gd corren en el anfitrión).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

const REACH := 2.6
const LEAD_D := 2.6
const SIDE := 1.4
const CARRY_ARRIVE := 3.0
const TROT := {"jabali_acorazado": 5.0, "caballo": 4.5}
const BOAR_RIDERS := "res://scripts/sim/boar_riders.gd"
const SHADOW_RIDERS := "res://scripts/sim/shadow_riders.gd"


## Jinetes de la sombra (shadow_riders.gd, otro módulo): sus propios campos (r.srd / s.srider, r.steed / s.slead)
## y su API pública (dismount, remount, set_wait, steed_of). null si el módulo no está o no compila.
static func _sr():
	if not ResourceLoader.exists(SHADOW_RIDERS):
		return null
	var S = load(SHADOW_RIDERS)
	if S == null or not (S is Script) or not (S as Script).can_instantiate():
		return null
	return S


static func _shadow(r: Dictionary) -> bool:
	return String(r.get("srd", "")) != "" or String(r.get("steed", "")) != ""


static func seated(r: Dictionary) -> bool:
	return String(r.get("rides", "")) != "" or String(r.get("srd", "")) != ""


## La montura en la que va sentado r, o null.
static func mount_of(w, r: Dictionary):
	if not seated(r):
		return null
	var id := String(r.get("rides", ""))
	if id == "":
		id = String(r.get("srd", ""))
	var m = w.find_ent(id)
	return m if m != null and not m.gone else null


## La montura que r dejó al bajarse (r.lmnt), o null si ya no le espera.
static func left_mount(w, r: Dictionary):
	if seated(r):
		return null
	if String(r.get("steed", "")) != "":
		var S = _sr()
		var s = S.steed_of(w, r) if S != null else null
		return s if s != null and not s.dead else null
	var id := String(r.get("lmnt", ""))
	if id == "":
		return null
	var m = w.find_ent(id)
	if m == null or m.gone or m.dead or m.get("tame", false) or not m.has("ltie") or String(m.ltie.get("r", "")) != String(r.id):
		return null
	return m


## Módulo que sabe sentar a un jinete en esta montura (con link(m, r)), o null para el enlace genérico.
static func _linker(m: Dictionary):
	if String(m.get("kind", "")) == "jabali_acorazado":
		return load(BOAR_RIDERS)
	if String(m.get("kind", "")) == "corcel_sombrio":
		return _sr()
	return null


static func link(w, m: Dictionary, r: Dictionary) -> void:
	var L = _linker(m)
	if L != null:
		L.link(m, r)
		return
	m.rider = r.id
	r.rides = m.id
	var seat := float(Ref.mount(String(m.kind)).get("seat", 1.1)) * float(m.get("vscale", 1.0))
	r.pos = Vector3(m.pos.x, m.pos.y + seat - 0.5 * float(r.get("vscale", 1.0)), m.pos.z)
	r.rot_y = m.rot_y


## Bajada tranquila: el jinete al lado de la montura, que queda en `mode`. Devuelve true si se ha bajado.
static func dismount_soft(w, r: Dictionary, mode: String = "wait") -> bool:
	var m = mount_of(w, r)
	if m == null:
		return false
	if String(r.get("srd", "")) != "": # jinete de la sombra: su API (el corcel le sigue o espera)
		var S = _sr()
		if S == null:
			return false
		m.erase("ltie")
		if not S.dismount(w, r):
			return false
		var s = S.steed_of(w, r)
		if s != null:
			S.set_wait(s, mode != "lead")
			r.lmnt = String(s.id)
		return true
	r.erase("rides")
	m.erase("rider")
	m.ltie = {"r": String(r.id), "m": mode, "t": float(w.T)}
	r.lmnt = String(m.id)
	var side := 1.0 if (hash(String(r.id)) & 1) == 0 else -1.0
	var ry := float(m.rot_y)
	var x: float = m.pos.x + cos(ry) * SIDE * side
	var z: float = m.pos.z - sin(ry) * SIDE * side
	if w.cols != null and w.cols.blocked(x, z, 0.4):
		x = m.pos.x - cos(ry) * SIDE * side
		z = m.pos.z + sin(ry) * SIDE * side
	r.pos = Vector3(x, w.ground_at(x, z, float(m.pos.y)), z)
	r.y = 0.0
	r.vy = 0.0
	r.vx = 0.0
	r.vz = 0.0
	r.kx = 0.0
	r.kz = 0.0
	r.af = int(r.get("af", 0)) & ~(2 | 8) # sin preparación de golpe ni cuerno (npc_ai.gd AF_WIND, AF_HORN)
	r.pend = 0.0
	m.pose = 0
	return true


## Vuelve a subir a la montura que dejó (a REACH m como mucho). Devuelve true si ha subido.
static func remount(w, r: Dictionary) -> bool:
	var m = left_mount(w, r)
	if m == null or seated(r) or String(r.get("cap", "")) != "" or r.dead:
		return false
	if JS.hypot(m.pos.x - r.pos.x, m.pos.z - r.pos.z) > REACH:
		return false
	if String(r.get("steed", "")) != "":
		var S = _sr()
		if S == null or not S.remount(w, r, m):
			return false
		r.erase("lmnt")
		r.erase("steed")
		return true
	m.erase("ltie")
	r.erase("lmnt")
	r.lf_wait = 0.0
	link(w, m, r)
	return true


## La montura se queda sin jinete para siempre (muerto, capturado, desaparecido).
static func release(w, m: Dictionary) -> void:
	m.erase("ltie")
	if String(m.get("kind", "")) == "jabali_acorazado" and not m.get("tame", false) and not m.gone:
		load(BOAR_RIDERS).free_boar(w, m)


## Consistencia (npc_life.gd, ~1 Hz): monturas cuyo jinete ya no está → libres; jinetes sin montura → olvidan.
static func check(w) -> void:
	for m in w.ents:
		if m.gone or not m.has("ltie"):
			continue
		if m.get("tame", false) or m.dead:
			m.erase("ltie")
			continue
		var r = w.find_ent(String(m.ltie.get("r", "")))
		if r == null or r.gone or r.dead or float(r.get("hp", 1.0)) <= 0.0 or String(r.get("cap", "")) != "" or String(r.get("lmnt", "")) != String(m.id):
			release(w, m)


## mobs.gd (vía npc_life.gd ctl) para monturas con m.ltie: [mx, mz, velocidad, mirar_a_face] o null (su IA).
static func mount_ai(w, m: Dictionary, _dt: float):
	var lt: Dictionary = m.ltie
	var r = w.find_ent(String(lt.get("r", "")))
	if r == null or r.gone:
		return [0.0, 0.0, 0.0, false]
	var md := String(lt.get("m", "wait"))
	if md != "carry" and float(m.get("angry", 0.0)) > 1.0:
		lt.m = "fight"
		md = "fight"
	if md == "fight":
		if float(m.get("angry", 0.0)) > 0.0:
			return null
		lt.m = "wait"
		md = "wait"
	var trot: float = float(TROT.get(String(m.kind), 4.0))
	if md == "carry":
		var tx := float(lt.get("x", m.pos.x))
		var tz := float(lt.get("z", m.pos.z))
		var dx: float = tx - m.pos.x
		var dz: float = tz - m.pos.z
		var l := JS.hypot(dx, dz)
		if l < CARRY_ARRIVE:
			lt.arr = true
			return [0.0, 0.0, 0.0, false]
		var dir := _clear_dir(w, m, dx / l, dz / l)
		m.bst = "patrol"
		return [dir.x, dir.y, trot, false]
	if md == "lead":
		var ry := float(r.rot_y)
		var tx2: float = r.pos.x - sin(ry) * LEAD_D
		var tz2: float = r.pos.z - cos(ry) * LEAD_D
		var dx2: float = tx2 - m.pos.x
		var dz2: float = tz2 - m.pos.z
		var l2 := JS.hypot(dx2, dz2)
		if l2 < 0.8:
			m.face = r.rot_y
			return [0.0, 0.0, 0.0, true]
		return [dx2 / l2, dz2 / l2, minf(trot, l2 * 1.6), false]
	# wait: quieta junto a su jinete, mirando hacia él de vez en cuando
	m.bst = "loose"
	m.face = atan2(r.pos.x - m.pos.x, r.pos.z - m.pos.z) if JS.hypot(r.pos.x - m.pos.x, r.pos.z - m.pos.z) < 12.0 else float(m.rot_y)
	return [0.0, 0.0, 0.0, true]


## Esquiva simple de obstáculos: si el paso de delante está bloqueado prueba a los lados.
static func _clear_dir(w, o: Dictionary, ux: float, uz: float) -> Vector2:
	if w.cols == null:
		return Vector2(ux, uz)
	var r := float(o.get("r", 0.6)) * 0.7
	for a in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var c := cos(a)
		var s := sin(a)
		var vx := ux * c + uz * s
		var vz := -ux * s + uz * c
		if not w.cols.blocked(o.pos.x + vx * 1.6, o.pos.z + vz * 1.6, r):
			return Vector2(vx, vz)
	return Vector2(ux, uz)
