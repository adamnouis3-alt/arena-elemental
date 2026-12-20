## Papeles de las criaturas (petición del usuario, no está en la referencia; datos en creature_profiles.gd).
## mobs.gd: mk_mob llama on_spawn (tamaño por nivel y papel) y update_mobs le pasa la IA a ai() mientras
## drives() lo diga; el resto del tiempo cada especie sigue con su IA de siempre (wildlife.gd, la de la
## referencia, goblin_ai.gd).
##  - "stalker": te sigue de matorral en matorral (bush/árbol/roca) por fuera de tu campo de visión; si lo
##    miras se queda quieto y, si lo ves de cerca, ataca a cara descubierta. Cuando te distraes (peleando,
##    recogiendo, con el menú abierto, sin aguante o de espaldas) se abalanza desde la cobertura.
##  - "ambusher": espera escondido cerca de donde apareció (matorral; colgado de un árbol "drop"; enterrado
##    "burrow"; en grupo "group") y ataca al que pasa cerca; los de un grupo atacan a la vez.
##  - "solitary" (lobo): solo y receloso: guarda las distancias, muerde si le atacas y huye herido.
##  - "territorial" (jabalí): defiende su sitio: avisa escarbando y carga contra el que no se va; no
##    persigue lejos de su sitio. (El oso territorial es el de wildlife.gd.)
## El golpe por sorpresa lo resuelve afflictions.gd (derribo, inmovilización, agarre, sangrado, veneno).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Prof := preload("res://scripts/data/creature_profiles.gd")
const Aff := preload("res://scripts/sim/afflictions.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const WolfAmbush := preload("res://scripts/sim/wolf_ambush.gd")

const SENSE := 40.0 # el acechador busca presa en este radio
const AMBUSH_SENSE := 26.0 # el emboscado solo se fija en lo que pasa cerca
const SNEAK_SPD := 0.55 # × velocidad acechando
const COVER_R := 30.0 # busca cobertura en este radio
const COVER_AT := 1.6 # «está en la cobertura» a esta distancia
const DECIDE := 0.5 # s entre decisiones
const SEE_R := 26.0 # el jugador ve a una criatura al descubierto hasta aquí (en su cono)
const SEE_CONE := 1.0 # rad: medio cono de visión del jugador
const HIDDEN_MUL := 0.4 # × SEE_R escondida en la maleza
const CROUCH_MUL := 0.75 # × SEE_R agazapada al descubierto
const SPOT_T := 1.2 # s mirándola de cerca: la descubres
const SPOT_R := 14.0
const AWAY := 1.7 # rad: de espaldas a la criatura
const LOW_ST := 25.0 # aguante bajo: distraído
const POUNCE_MUL := 1.9 # × velocidad en el salto
const LEAP_D := 4.5 # salta (vy) a esta distancia
const LEAP_VY := 4.5
const POUNCE_T := 2.5 # s de carrera como mucho
const REARM_T := 45.0 # s hasta volver a esconderse tras atacar
const DROP_H := 4.0 # m: la araña cuelga de un árbol a esta altura
const GROUP_R := 15.0 # los del grupo que atacan a la vez
const POSE_HIDE := 8 # agazapado / enterrado / colgado (wild_looks.gd)
const SPIDER_FLEE_HP := 0.4 # la araña se retira herida para volver a emboscar
const SPIDER_WEB_CD := 6.0 # s entre telarañas (con aviso)
const SPIDER_WEB_MIN := 8.0 # alcance mínimo de la telaraña
const SPIDER_WEB_MAX := 16.0 # alcance máximo de la telaraña
const SPIDER_WEB_SLOW := 2.5 # s de ralentización por telaraña
const SCORPION_ORBIT := 5.0 # m al rodear para buscar la espalda
const SCORPION_STING_CD := 4.0 # s entre aguijonazos
const SCORPION_BACKSTEP := 2.5 # m que retrocede tras picar
# lobo solitario
const SOLO_SENSE := 22.0
const SOLO_KEEP := 14.0
const SOLO_FLEE_HP := 0.5
const SOLO_FLEE_T := 8.0
# territorial
const TERR_R := 14.0 # radio de su sitio
const TERR_WARN := 1.5 # s avisando
const TERR_CHASE := 25.0 # no persigue más allá de esto desde su sitio
const TERR_CHARGE := 1.6 # × velocidad de la carga


# ======================================================================= aparición
## mk_mob: tamaño por nivel (y vida, daño, velocidad con él) y papel. opt.role manda; si no, el "def" del
## perfil o, si no tiene, un papel estable por id.
static func on_spawn(w, o: Dictionary, opt: Dictionary) -> void:
	var P := Prof.of(o.kind)
	if P.is_empty() or o.boss:
		return
	if P.get("size", false):
		apply_size(o, Prof.size_k(int(o.lvl), o.id))
	var r := String(opt.get("role", ""))
	if r == "":
		r = String(P.get("def", ""))
		if r == "":
			r = Prof.pick_role(o.kind, Prof.roll(o.id, 5))
	if r != "":
		o.role = r
	o.home_x = float(o.pos.x)
	o.home_z = float(o.pos.z)


static func apply_size(o: Dictionary, f: float) -> void:
	o.szk = f
	o.vscale = float(o.vscale) * f
	o.sc = float(o.sc) * f
	o.r = float(o.r) * f
	o.cy = float(o.cy) * f
	o.hp = float(JS.js_round(float(o.hp) * f))
	o.max = o.hp
	o.dm = float(o.dm) * (0.6 + 0.4 * f)
	o.spm = 0.9 + 0.1 * f


# ======================================================================= hooks
static func drives(w, o: Dictionary) -> bool:
	if o.tame or o.boss or o.get("folk", false) or o.has("guard"):
		return false
	if o.has("pinning"):
		return true
	var r := String(o.get("role", ""))
	if r == "stalker" or r == "ambusher":
		return o.camp == null and float(o.angry) <= 0.0 # tras atacar (amb_cd) vuelve a esconderse
	if r == "solitary" and o.kind == "lobo":
		return true
	if r == "territorial" and o.kind == "jabali":
		return true
	return false


## [mx, mz, sp, face]
static func ai(w, o: Dictionary, dt: float, t: float, night: bool) -> Array:
	if o.has("pinning"): # encima de la víctima (afflictions.gd la coloca)
		return [0.0, 0.0, 0.0, true]
	if o.pose_t > 0 and o.kind != "lobo" and o.kind != "jabali": # a esos ya les baja pose_t mobs.gd
		o.pose_t = maxf(0.0, o.pose_t - dt)
		if o.pose_t <= 0 and int(o.pose) != POSE_HIDE:
			o.pose = 0
	match String(o.role):
		"stalker", "ambusher":
			return _ambush(w, o, dt, night)
		"solitary":
			return _solo(w, o, dt, night)
		"territorial":
			return _territorial(w, o, dt)
	return [0.0, 0.0, 0.0, false]


## world tick (wildlife.gd): enfriamiento del rearme.
static func tick(w, dt: float) -> void:
	for o in w.ents:
		if o.has("amb_cd") and float(o.amb_cd) > 0:
			o.amb_cd = float(o.amb_cd) - dt
			if o.amb_cd <= 0 and o.has("amb"):
				o.amb.st = "hide"
				o.amb.c = false


static func spd(o: Dictionary) -> float:
	return float(Ref.mob(o.kind).spd) # mobs.gd ya multiplica por o.spm (tamaño)


# ======================================================================= percepción
## Presas posibles: jugadores vivos y (para animales) PNJ humanos cerca.
static func targets(w, o: Dictionary, r: float) -> Array:
	var out: Array = []
	for q in w.plist():
		if q.alive and Aff.pinned_by(w, Aff.victim_of(q)[0]) == null:
			out.append(q)
	if not Ref.mob(o.kind).has("gob") and not NpcAI.is_humanoid(o.kind):
		for e in w.ents:
			if e.gone or e.dead or e.tame or e == o or float(e.hp) <= 0 or e.boss or e.has("pinned"):
				continue
			if not (e.get("folk", false) or NpcAI.is_humanoid(e.kind)):
				continue
			if JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < r:
				out.append(e)
	return out


static func nearest(w, o: Dictionary, r: float):
	var best = null
	var bd := r
	for q in targets(w, o, r):
		var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d < bd:
			bd = d
			best = q
	return best


## Hacia dónde mira q (jugador local: la cámara; remoto: su cara; PNJ: su giro).
static func facing(w, q: Dictionary) -> float:
	if q.get("local", false):
		return float(w.P.yaw)
	if q.has("kind"):
		return float(q.get("rot_y", 0.0))
	var cn = load("res://scripts/net/coop.gd").of(w)
	var r = cn.remotes.get(q.id) if cn != null else null
	return float(r.get("face", 0.0)) if r != null else 0.0


## ¿Está q mirando a o y lo ve (cono, distancia, maleza, noche, línea de visión)?
static func watched(w, q: Dictionary, o: Dictionary) -> bool:
	var dx: float = o.pos.x - q.pos.x
	var dz: float = o.pos.z - q.pos.z
	var d := JS.hypot(dx, dz)
	var r := SEE_R * conceal(w, o) * (0.6 if w.is_night() else 1.0)
	if d > r:
		return false
	if d > 2.0 and absf(JS.wrap_a(atan2(dx, dz) - facing(w, q))) > SEE_CONE:
		return false
	return NpcAI.los(w, q.pos + Vector3(0, 1.5, 0), o.pos + Vector3(0, float(o.cy), 0))


## ¿Está q distraído? Peleando, lanzando, recogiendo, en un menú, sin aguante o de espaldas a o.
static func distracted(w, q: Dictionary, o: Dictionary) -> bool:
	var away := absf(JS.wrap_a(atan2(o.pos.x - q.pos.x, o.pos.z - q.pos.z) - facing(w, q))) > AWAY
	if q.get("local", false):
		var P = w.P
		return away or P.atk != null or P.hurt_t > 0 or P.cast_t > 0 or P.chan != null or P.gather_cd > 0 \
			or w.ui_open or P.st < LOW_ST or P.kick_t > 0
	if q.has("kind"):
		return away or int(q.get("aws", 0)) < 2
	var cn = load("res://scripts/net/coop.gd").of(w)
	var r = cn.remotes.get(q.id) if cn != null else null
	return away or (r != null and r.get("atk") != null)


# ======================================================================= cobertura
## Matorrales, árboles y rocas en una rejilla de 24 m (se construye una vez por mundo).
static func cover_grid(w) -> Dictionary:
	if w.has_meta("cover_grid"):
		return w.get_meta("cover_grid")
	var g := {}
	for pair in [["bush", w.bushes], ["tree", w.trees], ["rock", w.rocks]]:
		for c in pair[1]:
			if c.get("removed", false):
				continue
			var k := Vector2i(floori(float(c.x) / 24.0), floori(float(c.z) / 24.0))
			if not g.has(k):
				g[k] = []
			g[k].append([float(c.x), float(c.z), String(pair[0])])
	w.set_meta("cover_grid", g)
	return g


static func covers_near(w, x: float, z: float, r: float, kinds: Array) -> Array:
	var g := cover_grid(w)
	var out: Array = []
	var c0 := Vector2i(floori((x - r) / 24.0), floori((z - r) / 24.0))
	var c1 := Vector2i(floori((x + r) / 24.0), floori((z + r) / 24.0))
	for i in range(c0.x, c1.x + 1):
		for j in range(c0.y, c1.y + 1):
			for c in g.get(Vector2i(i, j), []):
				if kinds.has(c[2]) and JS.hypot(c[0] - x, c[1] - z) < r:
					out.append(c)
	return out


static func cover_kinds(o: Dictionary) -> Array:
	var h := String(Prof.of(o.kind).get("hide", "bush"))
	if h == "drop" or h == "tree":
		return ["tree"]
	if h == "rock":
		return ["rock", "bush"]
	return ["bush", "tree", "rock"]


## Cuánto cuesta ver a o: 1 al descubierto, CROUCH_MUL agazapado, HIDDEN_MUL metido en la maleza (a
## COVER_AT de una cobertura), colgado de un árbol o enterrado.
static func conceal(w, o: Dictionary) -> float:
	var crouch := int(o.get("pose", 0)) == POSE_HIDE
	if crouch and (float(o.get("y", 0.0)) > 1.0 or String(Prof.of(o.kind).get("hide", "")) == "burrow"):
		return HIDDEN_MUL
	if not covers_near(w, o.pos.x, o.pos.z, COVER_AT + float(o.r), ["bush", "tree", "rock"]).is_empty():
		return HIDDEN_MUL
	return CROUCH_MUL if crouch else 1.0


static func hidden(w, o: Dictionary) -> bool:
	return conceal(w, o) <= HIDDEN_MUL


## Mejor cobertura para acechar a q: a `want` m de q, fuera de su cono de visión, cerca de o.
static func pick_cover(w, o: Dictionary, q, want: float):
	var best = null
	var bs := 1e9
	var cx: float = o.pos.x if q == null else (o.pos.x + q.pos.x) * 0.5
	var cz: float = o.pos.z if q == null else (o.pos.z + q.pos.z) * 0.5
	for c in covers_near(w, cx, cz, COVER_R, cover_kinds(o)):
		var s := JS.hypot(c[0] - o.pos.x, c[1] - o.pos.z) * 0.3
		if q != null:
			var dq := JS.hypot(c[0] - q.pos.x, c[1] - q.pos.z)
			s += absf(dq - want) * 1.5
			if dq < 3.0:
				s += 50.0
			var ang := absf(JS.wrap_a(atan2(c[0] - q.pos.x, c[1] - q.pos.z) - facing(w, q)))
			if ang < SEE_CONE + 0.3:
				s += 25.0 # a la vista: mal sitio
		if s < bs:
			bs = s
			best = c
	return best


# ======================================================================= emboscada / acecho
static func _amb(o: Dictionary) -> Dictionary:
	if not o.has("amb"):
		o.amb = {"st": "hide", "t": 0.0, "dec": 0.0, "seen": 0.0, "cx": float(o.pos.x), "cz": float(o.pos.z), "tid": "", "c": false}
	return o.amb


static func _target_by_id(w, o: Dictionary, id: String):
	for q in targets(w, o, SENSE * 1.5):
		if String(q.id) == id:
			return q
	return null


static func _ambush(w, o: Dictionary, dt: float, night: bool) -> Array:
	if o.kind == "escorpion":
		return _scorpion(w, o, dt)
	var A := _amb(o)
	var P := Prof.of(o.kind)
	var hide := String(P.get("hide", "bush"))
	var stalker := String(o.role) == "stalker"
	var wolf_v2:=WolfAmbush.enabled(w,o)
	var pr: float = float(P.get("pounce", 8.0))
	var s := spd(o)
	o.web_cd = maxf(0.0, float(o.get("web_cd", 0.0)) - dt)
	var armed := float(o.get("amb_cd", 0.0)) <= 0.0 # recién ha atacado: solo se esconde
	A.t = float(A.t) + dt
	A.dec = float(A.dec) - dt
	if String(A.st) == "pounce":
		return _pounce(w, o, A, dt)
	if String(A.st) == "drop":
		return _drop(w, o, A, dt)
	if String(A.st) == "retreat":
		return _spider_retreat(w, o, A, dt)
	var q = _target_by_id(w, o, String(A.tid))
	if A.dec <= 0:
		A.dec = DECIDE
		var nq = nearest(w, o, SENSE if stalker else AMBUSH_SENSE)
		if nq != null:
			q = nq
			A.tid = String(nq.id)
	if o.kind == "arana" and q != null and float(o.get("web_cd", 0.0)) <= 0.0:
		var wd := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if wd >= SPIDER_WEB_MIN and wd <= SPIDER_WEB_MAX:
			o.web_cd = SPIDER_WEB_CD
			w.fx({"k": "tele", "x": q.pos.x, "z": q.pos.z, "r": 2.0, "d": 0.8, "c": "#d8e6e8"})
			A.web_t = 0.8
			A.web_id = String(q.id)
	if o.kind == "arana" and float(A.get("web_t", 0.0)) > 0.0:
		A.web_t = maxf(0.0, float(A.web_t) - dt)
		if A.web_t <= 0.0:
			var wq = _target_by_id(w, o, String(A.get("web_id", "")))
			if wq != null and JS.hypot(wq.pos.x - o.pos.x, wq.pos.z - o.pos.z) <= SPIDER_WEB_MAX:
				_web_slow(w, wq)
	var d: float = 1e9 if q == null else JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
	if o.kind == "arana" and float(o.hp) < float(o.max) * SPIDER_FLEE_HP and q != null:
		A.st = "retreat"
		A.tid = String(q.id)
		A.t = 0.0
		A.c = false
		return _spider_retreat(w, o, A, dt)
	# colgada de un árbol / enterrado: inmóvil hasta que pase alguien
	if hide == "drop" or hide == "burrow":
		o.pose = POSE_HIDE
		if hide == "drop":
			if not A.c: # buscar un árbol cerca y subirse
				var c = pick_cover(w, o, null, 0.0)
				if c != null and JS.hypot(c[0] - o.pos.x, c[1] - o.pos.z) > 1.2:
					o.pose = 0
					var mv := _seek(o, c[0], c[1], s * 0.8)
					return [mv[0], mv[1], mv[2], false]
				A.c = true
			o.y = DROP_H
			o.vy = 0.0
		if q != null and d < pr and armed and (not watched(w, q, o) or d < pr * 0.6) and not _Reach().airborne(w, q):
			if hide == "drop":
				A.st = "drop"
				o.vy = -1.0
				if o.kind == "arana":
					for e in w.ents:
						if e == o or e.kind != "arana" or e.gone or e.dead or String(e.get("role", "")) != "ambusher":
							continue
						if JS.hypot(e.pos.x - q.pos.x, e.pos.z - q.pos.z) >= GROUP_R:
							continue
						var ea := _amb(e)
						if String(ea.st) != "pounce" and String(ea.st) != "drop":
							_start_pounce(w, e, ea, q)
			else: # sale de la arena
				o.pose = 0
				o.vy = 3.0
				A.st = "pounce"
				A.t = 0.0
				w.fx({"k": "dust", "p": o.pos, "c": "#c8a86a"})
			A.tid = String(q.id)
		return [0.0, 0.0, 0.0, false]
	if q == null:
		# sin presa: a la cobertura más cercana, quieto y agazapado
		var c0 = pick_cover(w, o, null, 0.0) if not A.c else null
		if c0 != null:
			A.cx = c0[0]
			A.cz = c0[1]
			A.c = true
		var mv0 := _seek(o, float(A.cx), float(A.cz), s * SNEAK_SPD, COVER_AT)
		o.pose = POSE_HIDE if mv0[2] == 0.0 else 0
		return [mv0[0], mv0[1], mv0[2], false]
	_face_to(o, q.pos.x, q.pos.z)
	var seen := watched(w, q, o)
	if seen and d < SPOT_R: # solo te «descubre» de cerca; de lejos solo se queda quieto
		A.seen = minf(SPOT_T * 1.5, float(A.seen) + dt * (2.0 if d < SPOT_R * 0.5 else 1.0))
	else:
		A.seen = maxf(0.0, float(A.seen) - dt * 2.0)
	if A.seen > SPOT_T and d < SPOT_R: # descubierto de cerca: ataca a cara descubierta
		_reveal(w, o, q)
		return [0.0, 0.0, 0.0, true]
	if wolf_v2 and armed and not seen and (distracted(w,q,o) or d<2.1):
		if WolfAmbush.begin(w,o,q,dt):
			return WolfAmbush.step(w,o,dt)
		if d<pr+1. and d>float(o.r)+1.2 and not _Reach().airborne(w,q) and NpcAI.los(w,o.pos+Vector3(0,.66,0),q.pos+Vector3(0,.82,0)):
			return WolfAmbush.stalk(w,o,_seek(o,q.pos.x,q.pos.z,s,float(o.r)+1.2))
	var reach := pr + COVER_AT + float(o.r) # se queda al borde de la maleza
	var ready: bool = not wolf_v2 and armed and d < reach and not seen and (distracted(w, q, o) or not stalker or d < pr * 0.5) and not _Reach().airborne(w, q) # no pouncing on a flyer
	if ready:
		_start_pounce(w, o, A, q)
		if hide == "group":
			for e in w.ents:
				if e != o and not e.gone and String(e.get("role", "")) == "ambusher" and e.has("amb") \
						and JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < GROUP_R and String(e.amb.st) != "pounce":
					_start_pounce(w, e, e.amb, q)
		return _pounce(w, o, A, dt)
	if seen: # te mira: quieto como una piedra
		if wolf_v2: return WolfAmbush.stalk(w,o,[0.,0.,0.])
		o.pose = POSE_HIDE
		return [0.0, 0.0, 0.0, true]
	if not stalker:
		# emboscado: espera en su escondite
		if not A.c:
			var c1 = pick_cover(w, o, null, 0.0)
			if c1 != null:
				A.cx = c1[0]
				A.cz = c1[1]
			A.c = true
		var mv1 := _seek(o, float(A.cx), float(A.cz), s * SNEAK_SPD, COVER_AT)
		o.pose = POSE_HIDE if mv1[2] == 0.0 else 0
		return [mv1[0], mv1[1], mv1[2], mv1[2] == 0.0]
	# acechador: de matorral en matorral hacia la presa, por fuera de su vista
	if A.dec >= DECIDE - dt * 0.5 or not A.c:
		var c2 = pick_cover(w, o, q, pr * 0.8)
		if c2 != null:
			A.cx = c2[0]
			A.cz = c2[1]
			A.c = true
		else: # sin maleza: por detrás de la presa, a distancia
			var bf := facing(w, q) + PI
			A.cx = q.pos.x + sin(bf) * pr * 1.2
			A.cz = q.pos.z + cos(bf) * pr * 1.2
			A.c = false
	var mv2 := _seek(o, float(A.cx), float(A.cz), s * SNEAK_SPD, COVER_AT)
	if wolf_v2: return WolfAmbush.stalk(w,o,mv2,false)
	o.pose = POSE_HIDE
	return [mv2[0], mv2[1], mv2[2], true]


static func _Reach():
	return load("res://scripts/sim/reach.gd")


static func _start_pounce(w, o: Dictionary, A: Dictionary, q) -> void:
	A.st = "pounce"
	A.t = 0.0
	A.tid = String(q.id)
	A.hit = false
	o.pose = 0
	w.fx({"k": "pounce", "p": o.pos, "id": o.id})
	if o.kind == "arana":
		var peers: Array = []
		for e in w.ents:
			if e.kind == "arana" and not e.gone and not e.dead and String(e.get("role", "")) == "ambusher" and JS.hypot(e.pos.x - q.pos.x, e.pos.z - q.pos.z) < GROUP_R:
				peers.append(e)
		peers.sort_custom(func(a, b): return String(a.id) < String(b.id))
		var slot := peers.find(o)
		A.slot = TAU * float(maxi(0, slot)) / float(maxi(1, peers.size()))


static func _reveal(w, o: Dictionary, q) -> void:
	o.pose = 0
	o.angry = 20.0
	o.amb_cd = REARM_T
	o.amb.st = "done"
	if q != null and q.get("local", false):
		w.msg("¡Te acechaba " + String(Ref.mob(o.kind).get("n", o.kind)).to_lower() + "!")


static func _pounce(w, o: Dictionary, A: Dictionary, dt: float) -> Array:
	var q = _target_by_id(w, o, String(A.tid))
	A.t = float(A.t) + dt
	if q == null or float(A.t) > POUNCE_T:
		if o.kind == "arana":
			A.st = "retreat"
			A.c = false
			return _spider_retreat(w, o, A, dt)
		_reveal(w, o, null)
		return [0.0, 0.0, 0.0, false]
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var d := JS.hypot(dx, dz)
	if o.kind == "arana" and float(o.hp) < float(o.max) * SPIDER_FLEE_HP:
		A.st = "retreat"
		A.c = false
		return _spider_retreat(w, o, A, dt)
	_face_to(o, q.pos.x, q.pos.z)
	if d < float(o.r) + 1.1:
		var res := Aff.pounce_hit(w, o, q)
		if o.kind == "arana" and res == "miss":
			A.st = "retreat"
			A.c = false
			return _spider_retreat(w, o, A, dt)
		o.amb_cd = REARM_T
		A.st = "done"
		if res != "pin" and res != "grab":
			o.angry = 15.0
			o.atk = maxf(float(o.atk), 1.0)
		return [0.0, 0.0, 0.0, true]
	if d < LEAP_D and float(o.y) <= 0.01 and not A.get("hit", false):
		o.vy = LEAP_VY
		A.hit = true
	var l := maxf(0.01, d)
	if o.kind == "arana" and A.has("slot") and d > float(o.r) + 1.35:
		var tx: float = q.pos.x + sin(float(A.slot)) * 3.5
		var tz: float = q.pos.z + cos(float(A.slot)) * 3.5
		var sx: float = tx - o.pos.x
		var sz: float = tz - o.pos.z
		var sl := JS.hypot(sx, sz)
		if sl > 1.0 and d > 2.0:
			return [sx / sl, sz / sl, spd(o) * POUNCE_MUL, true]
	return [dx / l, dz / l, spd(o) * POUNCE_MUL, true]


static func _spider_retreat(w, o: Dictionary, A: Dictionary, dt: float) -> Array:
	var q = _target_by_id(w, o, String(A.get("tid", "")))
	if q == null:
		q = nearest(w, o, SENSE)
	if float(o.get("solo_flee", 0.0)) <= 0.0:
		o.solo_flee = 3.0
	var c = pick_cover(w, o, q, 10.0)
	if c != null:
		A.cx = c[0]
		A.cz = c[1]
		A.c = true
	elif not A.get("c", false) and q != null:
		var ax: float = o.pos.x - q.pos.x
		var az: float = o.pos.z - q.pos.z
		var al := maxf(0.01, JS.hypot(ax, az))
		A.cx = o.pos.x + ax / al * 12.0
		A.cz = o.pos.z + az / al * 12.0
		A.c = true
	var mv := _seek(o, float(A.get("cx", o.pos.x)), float(A.get("cz", o.pos.z)), spd(o) * 1.15, COVER_AT)
	o.pose = POSE_HIDE if mv[2] == 0.0 else 0
	if mv[2] == 0.0 or float(o.solo_flee) <= 0.0:
		A.st = "hide"
		o.amb_cd = 0.0
		A.c = false
	return [mv[0], mv[1], mv[2], false]


static func _web_slow(w, q) -> void:
	w.fx({"k": "web_slow", "x": q.pos.x, "z": q.pos.z, "r": 2.5, "t": SPIDER_WEB_SLOW})
	if q.get("local", false):
		load("res://scripts/sim/shadow_riders.gd").apply_slow(w.P, SPIDER_WEB_SLOW, 0.55)
	elif q.has("kind"):
		q.slow = maxf(float(q.get("slow", 0.0)), SPIDER_WEB_SLOW)


static func _scorpion(w, o: Dictionary, dt: float) -> Array:
	var q = nearest(w, o, SENSE)
	o.web_cd = maxf(0.0, float(o.get("web_cd", 0.0)) - dt)
	o.sting_cd = maxf(0.0, float(o.get("sting_cd", 0.0)) - dt)
	if float(o.get("back_t", 0.0)) > 0.0:
		o.back_t = maxf(0.0, float(o.back_t) - dt)
		return [-sin(float(o.face)), -cos(float(o.face)), spd(o) * 0.75, true]
	if q == null:
		return [0.0, 0.0, 0.0, false]
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var d := JS.hypot(dx, dz)
	if d > AMBUSH_SENSE:
		o.pose = POSE_HIDE
		return [0.0, 0.0, 0.0, false]
	o.pose = 0
	var face := facing(w, q)
	var tx: float = q.pos.x - sin(face) * SCORPION_ORBIT
	var tz: float = q.pos.z - cos(face) * SCORPION_ORBIT
	if cos(JS.wrap_a(atan2(-dx, -dz) - face)) > 0.25:
		tx = q.pos.x + (6.0 if dx >= 0 else -6.0)
		tz = q.pos.z
	var ex: float = tx - o.pos.x
	var ez: float = tz - o.pos.z
	var el := maxf(0.01, JS.hypot(ex, ez))
	o.face = atan2(dx, dz)
	var open := _target_attacking(w, q)
	if d <= float(o.r) + 2.2 and open and float(o.sting_cd) <= 0.0:
		o.sting_cd = SCORPION_STING_CD
		o.back_t = SCORPION_BACKSTEP / (spd(o) * 0.75)
		o.atk = SCORPION_STING_CD
		o.pose = 1
		o.pose_t = 0.45
		Aff.pounce_hit(w, o, q)
		return [0.0, 0.0, 0.0, true]
	return [ex / el, ez / el, minf(spd(o) * 1.1, el), true]


static func _target_attacking(w, q) -> bool:
	if q.get("local", false):
		return w.P.atk != null or float(w.P.atk_cd) > 0.0
	if q.has("kind"):
		return float(q.get("sw", 0.0)) > 0.05 or (int(q.get("pose", 0)) == 1 and float(q.get("pose_t", 0.0)) > 0.0)
	return q.get("atk") != null


## La araña se descuelga: cae sobre quien pasa por debajo.
static func _drop(w, o: Dictionary, A: Dictionary, dt: float) -> Array:
	o.pose = 0
	var q = _target_by_id(w, o, String(A.tid))
	if float(o.y) > 0.01:
		if q != null: # se deja caer guiándose por el hilo hacia la presa
			var dx: float = q.pos.x - o.pos.x
			var dz: float = q.pos.z - o.pos.z
			var l := maxf(0.01, JS.hypot(dx, dz))
			return [dx / l, dz / l, minf(l * 3.0, spd(o)), true]
		return [0.0, 0.0, 0.0, false]
	_start_pounce(w, o, A, q)
	return _pounce(w, o, A, dt)


# ======================================================================= lobo solitario
static func _solo(w, o: Dictionary, dt: float, night: bool) -> Array:
	var s := spd(o)
	var q = nearest(w, o, SOLO_SENSE * (1.4 if night else 1.0))
	var hurt := float(o.hp) < float(o.max) * SOLO_FLEE_HP
	if hurt and float(o.get("solo_flee", 0.0)) <= 0 and q != null:
		o.solo_flee = SOLO_FLEE_T
	if float(o.get("solo_flee", 0.0)) > 0:
		o.solo_flee = float(o.solo_flee) - dt
		if q != null:
			var ex: float = o.pos.x - q.pos.x
			var ez: float = o.pos.z - q.pos.z
			var l := maxf(0.01, JS.hypot(ex, ez))
			return [ex / l, ez / l, s * 1.15, false]
		return [0.0, 0.0, 0.0, false]
	if q != null:
		var dx: float = q.pos.x - o.pos.x
		var dz: float = q.pos.z - o.pos.z
		var d := JS.hypot(dx, dz)
		var l2 := maxf(0.01, d)
		_face_to(o, q.pos.x, q.pos.z)
		if float(o.angry) > 0: # le has atacado: se defiende
			if d < float(o.r) + 1.4 and float(o.atk) <= 0:
				o.atk = float(Ref.mob(o.kind).cd)
				o.pose = 1
				o.pose_t = 0.36
				load("res://scripts/sim/capture.gd").mob_strike(w, o, q, float(o.dm), dx / l2, dz / l2)
				o.kx -= dx / l2 * 2
				o.kz -= dz / l2 * 2
			return [dx / l2, dz / l2, s if d > float(o.r) + 1.0 else 0.0, true]
		if d < SOLO_KEEP: # receloso: recula sin quitarte ojo
			return [-dx / l2, -dz / l2, s * 0.55, true]
		return [0.0, 0.0, 0.0, true]
	# deambula
	o.wt = float(o.wt) - dt
	if o.wt <= 0:
		o.wt = 3.0 + w.r() * 5.0
		o.wh = w.r() * TAU
		o.wmove = w.r() < 0.55
	if o.wmove:
		return [sin(float(o.wh)), cos(float(o.wh)), 1.7, false]
	return [0.0, 0.0, 0.0, false]


# ======================================================================= territorial (jabalí)
static func _territorial(w, o: Dictionary, dt: float) -> Array:
	var s := spd(o)
	var hx := float(o.get("home_x", o.pos.x))
	var hz := float(o.get("home_z", o.pos.z))
	var ch := float(o.get("terr_ch", 0.0))
	var q = nearest(w, o, TERR_R + 12.0)
	if q != null and JS.hypot(q.pos.x - hx, q.pos.z - hz) > (TERR_CHASE if ch > 0 or float(o.angry) > 0 else TERR_R):
		q = null
	if q == null:
		o.terr_w = 0.0
		o.terr_ch = 0.0
		var mv := _seek(o, hx, hz, s * 0.5, 3.0)
		return [mv[0], mv[1], mv[2], false]
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var d := JS.hypot(dx, dz)
	var l := maxf(0.01, d)
	_face_to(o, q.pos.x, q.pos.z)
	if ch > 0 or float(o.angry) > 0:
		o.terr_ch = maxf(0.0, ch - dt)
		if d < float(o.r) + 1.2 and float(o.atk) <= 0:
			o.atk = float(Ref.mob(o.kind).cd) * 1.5
			o.terr_ch = 0.0
			o.pose = 1
			o.pose_t = 0.36
			if ch > 0: # la carga te tumba y te cornea
				Aff.pounce_hit(w, o, q)
			else:
				load("res://scripts/sim/capture.gd").mob_strike(w, o, q, float(o.dm), dx / l, dz / l)
			o.kx -= dx / l * 3
			o.kz -= dz / l * 3
			return [0.0, 0.0, 0.0, true]
		if ch <= 0 and float(o.atk) <= 0 and d > 4.0:
			o.terr_ch = 2.0
		return [dx / l, dz / l, s * (TERR_CHARGE if o.terr_ch > 0 else 1.0), true]
	# aviso: escarba y bufa; si sigues dentro, carga
	o.terr_w = float(o.get("terr_w", 0.0)) + dt
	if float(o.terr_w) < dt * 1.5:
		w.fx({"k": "snort", "p": o.pos, "id": o.id})
	o.pose = 3
	o.pose_t = 0.3
	if float(o.terr_w) > TERR_WARN:
		o.terr_ch = 2.0
		o.pose = 0
	return [0.0, 0.0, 0.0, true]


# ======================================================================= util
static func _seek(o: Dictionary, tx: float, tz: float, sp: float, stop := 0.6) -> Array:
	var dx: float = tx - o.pos.x
	var dz: float = tz - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < stop:
		return [0.0, 0.0, 0.0]
	return [dx / l, dz / l, sp * minf(1.0, l / 2.0 + 0.3)]


static func _face_to(o: Dictionary, x: float, z: float) -> void:
	o.face = atan2(x - float(o.pos.x), z - float(o.pos.z))
