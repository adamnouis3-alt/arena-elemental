## Co-op wire protocol: the reference's PeerJS message set (mundo.html 2143-2237, onMsg 2186-2215, plus the
## send/bcast/sendTo call sites spread through the code) as plain Dictionaries. Payload shapes and key names
## are the reference's: vectors travel as [x,y,z] arrays rounded like `r3` (+v.toFixed(2)), booleans as 1/0
## where the reference sends numbers. On the wire a message is `var_to_bytes(Dictionary)` (no Objects:
## `bytes_to_var` refuses them), so it is a Variant, not JSON text.
##
## Encoders build what the reference sends; decoders (decode_*) turn received payloads into the port's
## types (Vector3, bool, int) with the same validation/clamping the reference applies in onMsg.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

## Every `t` handled by onMsg (mundo.html 2186-2215). There is no chat message in the reference.
const TYPES := ["hello", "welcome", "join", "leave", "st", "cast", "mel", "mh", "ents", "dmg", "orb", "arw",
	"bfx", "xp", "tame", "tamed", "pets", "petdie", "ride", "die", "loot", "pick", "build", "unbuild", "harv", "full",
	"pvp", "deny", "prj", "bye", "pickno"] # pvp: not in the reference (friendly damage, pvp.gd); deny: version check (not in the reference)
	# prj: thrown weapons / arrows (projectiles.gd; not in the reference)
	# pickno: host → client, someone else picked that loot first (coop.gd; the client gives it back)
	# bye: the other end is leaving on purpose (net.gd leave; tells a closed room from a lost connection)
## Sent 12×/s (st, mundo.html 2313 netT=1/12) and 10×/s (ents, entT=.1): newest-wins, so unreliable/ordered.
const UNRELIABLE := ["st", "ents"]
## stMsg flag bits (mundo.html stMsg `a:`)
const F_GROUND := 1
const F_SWIM := 2
const F_FLY := 4
const F_CLIMB := 8
const F_CAST := 16
const F_DEAD := 32
const F_MOUNT := 64
const F_SNEAK := 128 # sneaking (npc_ai.gd perception; not in the reference)


# ---------------- number helpers ----------------
## +v.toFixed(n): toFixed rounds the exact binary value (1.005 → 1.00, 2.345 → 2.35, 1.45 → 1.4) and exact
## ties go to the larger magnitude (0.125 → 0.13). The exact a*10^n is p+err (Dekker two-product), so the
## decision `frac >= .5` is made on the exact value; the result n/10^n is what JS parses back.
static func fx(v: float, n: int = 2) -> float:
	if v != v or is_inf(v):
		return v
	var a := absf(v)
	var k := pow(10.0, n)
	var p := a * k
	if p >= 4503599627370496.0: # 2^52: already an integer
		return v
	var err := _two_prod_err(a, k, p)
	var f := floorf(p)
	var d: float = (p - f) - 0.5
	var up: bool = d > 0 or (d == 0 and err >= 0)
	var r: float = (f + (1.0 if up else 0.0)) / k
	return -r if v < 0 else r


static func _two_prod_err(a: float, b: float, p: float) -> float:
	var c := 134217729.0 * a
	var ah := c - (c - a)
	var al := a - ah
	var c2 := 134217729.0 * b
	var bh := c2 - (c2 - b)
	var bl := b - bh
	return ((ah * bh - p) + ah * bl + al * bh) + al * bl


## r3=v=>[+v.x.toFixed(2),+v.y.toFixed(2),+v.z.toFixed(2)]
static func r3(v: Vector3) -> Array:
	return [fx(v.x), fx(v.y), fx(v.z)]


## new THREE.Vector3().fromArray(a)
static func v3(a) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(num(a[0]), num(a[1]), num(a[2]))
	if a is Vector3:
		return a
	return Vector3.ZERO


## JS `+x||d` for numbers that arrive as int or float (or garbage)
static func num(x, d: float = 0.0) -> float:
	if x is int or x is float:
		var f := float(x)
		return f if f == f and f != 0.0 else d
	return d


## JS `x|0`
static func ival(x, d: int = 0) -> int:
	if x is int:
		return x
	if x is float and x == x:
		return JS.to_int32(x)
	return d


static func truthy(x) -> bool:
	if x is bool:
		return x
	if x is int or x is float:
		return x != 0
	if x is String:
		return x != ""
	return x != null


static func kind_index(kind: String) -> int:
	return (Ref.t("KINDS") as Array).find(kind)


static func kind_at(i: int) -> String:
	var K: Array = Ref.t("KINDS")
	return K[i] if i >= 0 and i < K.size() else ""


# ---------------- framing ----------------
## Online play (not in the reference): a message bigger than ZIP_MIN bytes goes out zstd-compressed behind a
## 4-byte magic + its plain size (uint32). A creature snapshot shrinks ~5× (4.8 KB → 1 KB for 30 creatures), so
## it fits in one or two UDP packets instead of 4-12 fragments (an unreliable message is lost when any fragment
## is). Plain messages start with var_to_bytes' type header (27 = Dictionary), never with this magic.
const ZIP_MAGIC := [0x41, 0x45, 0x5A, 0x31] # "AEZ1"
const ZIP_MIN := 400
const ZIP_MAX := 4 << 20 # refuse to inflate more than 4 MB (a corrupt or hostile size field)


static func pack(m: Dictionary) -> PackedByteArray:
	var b := var_to_bytes(m)
	if b.size() <= ZIP_MIN:
		return b
	var z := b.compress(FileAccess.COMPRESSION_ZSTD)
	if z.size() + 8 >= b.size():
		return b
	var out := PackedByteArray(ZIP_MAGIC)
	out.resize(8)
	out.encode_u32(4, b.size())
	out.append_array(z)
	return out


static func is_zipped(b: PackedByteArray) -> bool:
	return b.size() > 8 and b[0] == ZIP_MAGIC[0] and b[1] == ZIP_MAGIC[1] and b[2] == ZIP_MAGIC[2] and b[3] == ZIP_MAGIC[3]


## Returns {} for anything that is not a Dictionary with a String `t` (onMsg: `if(!m||!m.t)return`).
static func unpack(b: PackedByteArray) -> Dictionary:
	if b.size() < 4:
		return {}
	if is_zipped(b):
		var n := b.decode_u32(4)
		if n < 4 or n > ZIP_MAX:
			return {}
		b = b.slice(8).decompress(n, FileAccess.COMPRESSION_ZSTD)
		if b.size() != n:
			return {}
	var v = bytes_to_var(b)
	if v is Dictionary and v.get("t") is String and v.t != "":
		return v
	return {}


static func is_unreliable(m: Dictionary) -> bool:
	return UNRELIABLE.has(m.get("t", ""))


# ---------------- session ----------------
## c.send({t:'hello',name:myName()})
## `v` (not in the reference): the game version (res://version.txt); the host refuses another version.
static func hello(name: String, v: String = "") -> Dictionary:
	return {"t": "hello", "name": name, "v": v if v != "" else game_version()}


## The running game's version (boot.gd reads res://version.txt, which a loaded update pack replaces).
static func game_version() -> String:
	return load("res://scripts/boot/boot.gd").read_builtin_version()


## Host → client before kicking it: why it cannot join (another game version).
static func deny(why: String) -> Dictionary:
	return {"t": "deny", "why": why}


## The text a host sends to a client of another version (`theirs` "" = a version before the check, ≤ 0.1.6).
static func version_mismatch(mine: String, theirs: String) -> String:
	return "La sala usa la versión %s y tú tienes la %s. Actualizad los dos a la misma versión." % [mine, theirs if theirs != "" else "0.1.6 o anterior"]


## sendTo(from,{t:'welcome',code,host:{name,pos:r3(P.pos)},players,world:worldState(),loot})
## `ff` (not in the reference): the room's friendly-damage setting, 1/0. Hosts that predate it send no `ff`,
## which welcome_ff() reads as off; clients that predate it ignore the key.
static func welcome(code: String, host_name: String, host_pos: Vector3, players: Array, world: Dictionary, loot: Array, ff: bool = false) -> Dictionary:
	return {"t": "welcome", "code": code, "host": {"name": host_name, "pos": r3(host_pos)}, "players": players, "world": world, "loot": loot,
		"ff": 1 if ff else 0, "v": game_version()}


## Friendly damage flag of a welcome message: missing/garbage → false.
static func welcome_ff(m: Dictionary) -> bool:
	var v = m.get("ff")
	return (v is int or v is float or v is bool) and truthy(v)


## worldState=()=>({builds:[...pieces.values()].map(pieceData),dep:{tree:[...],rock:[...],bush:[...]},dayT})
static func world_state(w) -> Dictionary:
	var B = load("res://scripts/sim/building.gd")
	var builds: Array = []
	for q in B.pieces(w).values():
		builds.append(B.piece_data(q))
	var dep: Dictionary = load("res://scripts/sim/interact.gd")._dep(w)
	var d := {}
	for k in ["tree", "rock", "bush"]:
		var ks: Array = []
		for i in dep.get(k, {}).keys():
			ks.append(int(i))
		d[k] = ks
	return {"builds": builds, "dep": d, "dayT": w.day_t}


## loot:[...loot.values()].map(l=>({id,item,n,p:[l.x,l.y,l.z]}))
static func loot_list(w) -> Array:
	var a: Array = []
	for l in w.loot:
		a.append({"id": l.id, "item": l.item, "n": l.n, "p": [l.x, l.y, l.z]})
	return a


static func join(id: String, name: String) -> Dictionary:
	return {"t": "join", "id": id, "name": name}


static func leave(id: String) -> Dictionary:
	return {"t": "leave", "id": id}


static func full() -> Dictionary:
	return {"t": "full"}


static func bye() -> Dictionary:
	return {"t": "bye"}


# ---------------- player state ----------------
## function stMsg() (mundo.html ~2165)
## `ts` (online play, not in the reference): the sender's clock in seconds, for snapshot interpolation (coop.gd).
static func st(P, name: String, is_host: bool, ts: float = -1.0) -> Dictionary:
	var a := (F_GROUND if P.on_ground else 0) | (F_SWIM if P.swim else 0) | (F_FLY if P.fly else 0) | (F_CLIMB if P.climb else 0) \
		| (F_CAST if P.cast_t > 0 else 0) | (F_DEAD if P.dead > 0 else 0) | (F_MOUNT if P.mount != null else 0) | (F_SNEAK if P.sneak else 0)
	var m := {"t": "st", "n": name, "p": r3(P.pos), "f": fx(P.face, 2), "v": fx(P.hs, 1), "a": a, "el": int(P.el),
		"hp": int(JS.js_round(P.hp)), "lv": int(P.lvl), "pb": int(P.bonus.pet),
		"mk": kind_index(P.mount.kind) if P.mount != null else -1,
		"wa": P.eq.arma if P.eq.arma else "", "wb": P.eq.baculo if P.eq.baculo else "",
		"hd": 1 if P.hand == "baculo" else 0, "dr": 1 if P.draw_t > 0 else 0}
	# free-run move (freerun.gd; not in the reference): code + progress, only while one is under way
	var fr: Array = load("res://scripts/sim/freerun.gd").net_state(P) if P.get("fr_roll") != null else [0, 0.0]
	if int(fr[0]) > 0:
		m.fr = int(fr[0])
		m.fk = fx(float(fr[1]), 2)
	if is_host:
		m.id = "host"
	if ts >= 0.0:
		m.ts = fx(ts, 3)
	return m


# ---------------- creature snapshot ----------------
## function entsMsg(): {t:'ents',d:+dayT.toFixed(4),e:[[id,KINDS.indexOf(kind),x,y,z,rotY,round(hp),max,dead?1:0,
##   owner||0,ridden?1:0,pose||0,lvl||1,rar||0]...],al:CAMPS.map(c=>Math.round(c.alarm))}
static func ents(w, ts: float = -1.0) -> Dictionary:
	var e: Array = []
	for o in w.ents:
		e.append(ent_row(o))
	var al: Array = []
	for c in w.camps:
		al.append(int(JS.js_round(float(c.get("alarm", 0.0)))))
	var m := {"t": "ents", "d": fx(w.day_t, 4), "e": e, "al": al}
	if ts >= 0.0:
		m.ts = fx(ts, 3)
	# captive players and prison cells (capture.gd; not in the reference): only when there are any
	var cs: Dictionary = load("res://scripts/sim/capture.gd").net_state(w)
	if not (cs.cp as Dictionary).is_empty():
		m.cp = cs.cp
	if not (cs.cl as Array).is_empty():
		m.cl = cs.cl
	# players pinned / bleeding (afflictions.gd; not in the reference): only when there are any
	var ps: Dictionary = load("res://scripts/sim/afflictions.gd").net_state(w)
	if not (ps.pn as Array).is_empty():
		m.pn = ps.pn
	if not (ps.af as Dictionary).is_empty():
		m.af = ps.af
	return m


static func ent_row(o: Dictionary) -> Array:
	var p: Vector3 = o.pos
	var own = o.get("owner")
	var rh = o.get("return_home", {})
	var rha: Array = [fx(float(rh.get("x", 0.0))), fx(float(rh.get("z", 0.0))), int(rh.get("camp", -1))] if rh is Dictionary else []
	var row: Array = [o.id, kind_index(o.kind), fx(p.x), fx(p.y), fx(p.z), fx(float(o.rot_y)), int(JS.js_round(float(o.hp))), o.max,
		1 if truthy(o.get("dead", 0)) else 0, own if truthy(own) else 0, 1 if truthy(o.get("ridden", false)) else 0,
		int(o.get("pose", 0)) if o.get("pose") else 0, int(o.lvl) if o.get("lvl") else 1, int(o.rar) if o.get("rar") else 0,
		int(o.get("af", 0)), int(o.get("parts", 0)), String(o.get("bond", "")), String(o.get("bond_race", "")), rha]
	if String(o.kind)=="lobo":
		var behavior: int=["","stalk","pounce","recover"].find(String(o.get("wolf_behavior","")))
		if behavior>0:
			row.append([behavior,fx(float(o.get("wolf_behavior_t",0.)),3)])
	return row


## Destructures one row like applyEnts: base fields, af, parts, bond, race and return_home. {} if malformed.
## The trailing fields are optional for older hosts; bond and return_home are validated before use.
static func decode_ent_row(row) -> Dictionary:
	if not (row is Array) or row.size() < 14 or not (row[0] is String):
		return {}
	return {"id": row[0], "k": ival(row[1], -1), "x": num(row[2]), "y": num(row[3]), "z": num(row[4]), "ry": num(row[5]),
		"hp": num(row[6]), "max": num(row[7]), "dead": truthy(row[8]), "own": row[9] if row[9] is String and row[9] != "" else "",
		"rid": truthy(row[10]), "pose": ival(row[11]), "lv": ival(row[12], 1) if ival(row[12]) else 1, "ra": clampi(ival(row[13]), 0, 6),
		"af": ival(row[14]) if row.size() > 14 else 0, "parts": clampi(ival(row[15]), 0, 15) if row.size() > 15 else 0,
		"bond": String(row[16]) if row.size() > 16 and ["", "peon", "esclavo", "returning"].has(String(row[16])) else "",
		"bond_race": String(row[17]) if row.size() > 17 and ["gob", "orco", "elfo", "delfo", "enano"].has(String(row[17])) else "",
		"return_home": _return_home(row[18]) if row.size() > 18 else {},
		"wolf_motion": _wolf_motion(row[19]) if row.size()>19 else [0,0.]}


static func _wolf_motion(v) -> Array:
	if not (v is Array) or v.size()<2:
		return [0,0.]
	var m:=ival(v[0])
	var t:=num(v[1])
	return [m,clampf(t,0.,1.4)] if m in [1,2,3] and is_finite(t) else [0,0.]


static func _return_home(v) -> Dictionary:
	if not (v is Array) or v.size() < 3 or not (v[0] is int or v[0] is float) or not (v[1] is int or v[1] is float):
		return {}
	var x := float(v[0])
	var z := float(v[1])
	if not is_finite(x) or not is_finite(z) or absf(x) > 16000.0 or absf(z) > 16000.0:
		return {}
	return {"x": x, "z": z, "camp": clampi(ival(v[2], -1), -1, 10000)}


# ---------------- combat ----------------
## send({t:'cast',e,big,o:r3(o2),d:r3(d2),T:r3(T),b:r3(P.pos),mu:+mu.toFixed(3)})
## `big`: bool (antiguo: normal/potente) o el tipo de hechizo 0-2 (magic_data.gd); `tr` lleva el tipo.
static func cast(e: String, big, o: Vector3, d: Vector3, T: Vector3, b: Vector3, mu: float) -> Dictionary:
	var tier_n: int = (1 if big else 0) if big is bool else clampi(int(big), 0, 2)
	return {"t": "cast", "e": e, "big": tier_n > 0, "tr": tier_n, "o": r3(o), "d": r3(d), "T": r3(T), "b": r3(b), "mu": fx(mu, 3)}


## send({t:'mel',w:id,big:big?1:0,sd:P.atk.side})
static func mel(wid: String, big: bool, sd: int, st: String = "") -> Dictionary:
	var o := {"t": "mel", "w": wid, "big": 1 if big else 0, "sd": sd}
	if st != "": # strike style (combat.gd STYLES, not in the reference)
		o.st = st
	return o


## updateAtk: m={t:'mh',p:r3(o),f:+P.face.toFixed(3),w:A.id,big:A.big?1:0,mu:+lvMul().toFixed(3),sd:A.side,k:A.hits.length}
##   if(A.q)m.q=A.q; if(fu){m.fe=fu.e;m.fr=fu.r;m.fl=fu.lv}
## `m` is the port's melee-hit dictionary (combat.gd update_atk: p Vector3, q Vector3|null, big bool...).
static func mh(m: Dictionary) -> Dictionary:
	var o := {"t": "mh", "p": r3(m.p), "f": fx(float(m.f), 3), "w": m.w, "big": 1 if truthy(m.big) else 0,
		"mu": fx(float(m.get("mu", 1.0)), 3), "sd": int(m.get("sd", 1)), "k": int(m.get("k", 0))}
	if m.get("q") != null:
		o.q = r3(m.q)
	if m.has("fe"):
		o.fe = m.fe
		o.fr = m.fr
		o.fl = m.fl
	if m.get("st", "") in ["ov", "pk"]:
		o.st = m.st
	return o


## case 'mh': if(!WPN[m.w]||!Array.isArray(m.p))return; mu=clamp(+m.mu||1,1,13); FEL[fe] else delete fe;
##   fr=clamp(fr|0,0,5); fl=clamp(fl|0,1,5); q only if array. Returns the port's melee_hit dict or {}.
static func decode_mh(m: Dictionary) -> Dictionary:
	if not (m.get("w") is String) or Ref.wpn(m.w).is_empty() or not (m.get("p") is Array) or m.p.size() < 3:
		return {}
	var o := {"p": v3(m.p), "f": num(m.get("f")), "w": m.w, "big": truthy(m.get("big")),
		"mu": clampf(num(m.get("mu"), 1.0), 1.0, 13.0), "sd": ival(m.get("sd"), 1) if ival(m.get("sd")) else 1, "q": null}
	if m.get("q") is Array and m.q.size() >= 3:
		o.q = v3(m.q)
	if m.get("fe") is String and (Ref.t("FEL") as Dictionary).has(m.fe):
		o.fe = m.fe
		o.fr = clampi(ival(m.get("fr")), 0, 5)
		o.fl = clampi(ival(m.get("fl")), 1, 5)
	if m.get("st") is String and m.st in ["ov", "pk"]:
		o.st = m.st
	return o


## hitPlayer → sendTo(q.id,{t:'dmg',d,kx:+(kx*6).toFixed(2),kz:+(kz*6).toFixed(2)}) — kx/kz as given to hitPlayer
static func dmg(d: float, kx: float, kz: float) -> Dictionary:
	return {"t": "dmg", "d": d, "kx": fx(kx * 6), "kz": fx(kz * 6)}


## bcast({t:'orb',o:r3(from),v:r3(v),c,dm})
static func orb(o: Vector3, v: Vector3, c: String, dm: float) -> Dictionary:
	return {"t": "orb", "o": r3(o), "v": r3(v), "c": c, "dm": dm}


## Thrown weapons / arrows (projectiles.gd, not in the reference): a=s launch, a=d where it ended up (host),
## a=p picked up. The fields are built by projectiles.gd; this only stamps the type.
static func prj(m: Dictionary) -> Dictionary:
	var o := m.duplicate()
	o.t = "prj"
	return o


## bcast({t:'arw',o:r3(from),v:r3(v),dm})
static func arw(o: Vector3, v: Vector3, dm: float) -> Dictionary:
	return {"t": "arw", "o": r3(o), "v": r3(v), "dm": dm}


## bfx(m): bcast({t:'bfx',...m}) — m = {k:'tele'|'boom'|'howl'|'roar'|'win'|'msg', x,z,r,d,c,n,sh}
static func bfx(m: Dictionary) -> Dictionary:
	var o := {}
	for k in m:
		var v = m[k]
		if v is Vector3:
			v = r3(v)
		o[k] = v
	o.t = "bfx"
	return o


## bcast({t:'xp',n,k,p:[+c.x.toFixed(1),+c.z.toFixed(1)]})
static func xp(n: int, k: String, c: Vector3) -> Dictionary:
	return {"t": "xp", "n": n, "k": k, "p": [fx(c.x, 1), fx(c.z, 1)]}


## bcast({t:'die',p:r3(c),c:o.col})
static func die(p: Vector3, c: String) -> Dictionary:
	return {"t": "die", "p": r3(p), "c": c}


# ---------------- pets ----------------
static func tame(id: String) -> Dictionary:
	return {"t": "tame", "id": id}


static func tamed(id: String, k: String) -> Dictionary:
	return {"t": "tamed", "id": id, "k": k}


## send({t:'pets',list:P.pets}) — list of {id,kind}
static func pets(list: Array) -> Dictionary:
	var a: Array = []
	for p in list:
		a.append({"id": p.id, "kind": p.kind})
	return {"t": "pets", "list": a}


static func petdie(id: String, k: String) -> Dictionary:
	return {"t": "petdie", "id": id, "k": k}


## mount: send({t:'ride',id,on:1}); dismount: send({t:'ride',id,on:0,p:[+x.toFixed(2),0,+z.toFixed(2)]})
static func ride(id: String, on: bool, x: float = 0.0, z: float = 0.0) -> Dictionary:
	if on:
		return {"t": "ride", "id": id, "on": 1}
	return {"t": "ride", "id": id, "on": 0, "p": [fx(x), 0, fx(z)]}


# ---------------- loot / building / resources ----------------
## dropLoot: send({t:'loot',id,item,n,p:[+c.x.toFixed(2),+y.toFixed(2),+c.z.toFixed(2)]})
static func loot(id: String, item: String, n: int, p: Vector3) -> Dictionary:
	return {"t": "loot", "id": id, "item": item, "n": n, "p": r3(p)}


static func pick(id: String) -> Dictionary:
	return {"t": "pick", "id": id}


## Host → client: that loot was already taken (by the host or another client) when its 'pick' arrived.
static func pickno(id: String) -> Dictionary:
	return {"t": "pickno", "id": id}


## World visuals the host decides and clients only draw (online play, not in the reference), sent with every
## WV_EVERY-th `ents`: weather {on, t} (weather.gd: own random timers per game, so two screens disagreed),
## animal carcasses (wildlife.gd, host-only) [id,kind,x,y,z,rot,scale,t], dragon-fire patches (dragon_fire.gd,
## host-only) [x,y,z,r,t]. Weather intensity, snow and lightning stay local (they follow each player's biome).
const WV_EVERY := 5
static func world_vis(w) -> Dictionary:
	var wx: Dictionary = load("res://scripts/sim/weather.gd").state(w)
	var cc: Array = []
	for c in w.carcasses:
		cc.append([String(c.id), String(c.kind), fx(float(c.x)), fx(float(c.y)), fx(float(c.z)), fx(float(c.rot)), fx(float(c.sc)), fx(float(c.t), 1)])
	var fp: Array = []
	for p in w.fire_patches:
		fp.append([fx(float(p.x)), fx(float(p.y)), fx(float(p.z)), fx(float(p.r)), fx(float(p.t), 2)])
	# [on, t, sev, fog_hold, clima puesto (weather.gd HOURLY)]: la severidad del frente decide llovizna/lluvia/tormenta/arena en cada pantalla
	return {"wx": [1 if wx.on else 0, fx(float(wx.t), 1), fx(float(wx.get("sev", 0.5)), 3), fx(float(wx.get("fog_hold", 0.0)), 1), int(wx.get("ki", -1))], "cc": cc, "fp": fp}


## send({t:'build',p}) — p = pieceData
static func build(p: Dictionary) -> Dictionary:
	return {"t": "build", "p": p}


static func unbuild(id: String) -> Dictionary:
	return {"t": "unbuild", "id": id}


## deplete(kind,i,share): send({t:'harv',k:kind,i})
static func harv(k: String, i: int) -> Dictionary:
	return {"t": "harv", "k": k, "i": i}


# ---------------- friendly damage (not in the reference; pvp.gd) ----------------
const PVP_MAX_D := 500.0 # one hit never deals more (big mandoble at lvl 200 with a fused staff is far below)
const PVP_MAX_K := 30.0 # knockback velocity clamp (m/s)

## Hit on another player. Client → host: {t:'pvp',to,d,kx,kz} (to = target id, "host" or "p<n>").
## Host → target client: {t:'pvp',id,d,kx,kz} (id = attacker id). kx/kz are the knockback velocity that
## damage_player adds (not ×6 like 'dmg'). `e` = element of the hit for the floater colour ("" = none).
static func pvp(d: float, kx: float, kz: float, to: String = "", id: String = "", e: String = "") -> Dictionary:
	var m := {"t": "pvp", "d": fx(d, 1), "kx": fx(kx), "kz": fx(kz)}
	if to != "":
		m.to = to
	if id != "":
		m.id = id
	if e != "":
		m.e = e
	return m


## Validation: d must be a positive number (clamped to PVP_MAX_D), kx/kz clamped, to/id Strings or "".
## Returns {d,kx,kz,to,id,e} or {} if unusable.
static func decode_pvp(m: Dictionary) -> Dictionary:
	var d := num(m.get("d"))
	if not (d > 0):
		return {}
	var to = m.get("to", "")
	var id = m.get("id", "")
	var e = m.get("e", "")
	return {"d": minf(d, PVP_MAX_D), "kx": clampf(num(m.get("kx")), -PVP_MAX_K, PVP_MAX_K),
		"kz": clampf(num(m.get("kz")), -PVP_MAX_K, PVP_MAX_K), "to": to if to is String else "",
		"id": id if id is String else "", "e": e if e is String and ((Ref.t("EL") as Dictionary).has(e)
			or (load("res://scripts/data/magic_data.gd").EL as Dictionary).has(e)) else ""}
