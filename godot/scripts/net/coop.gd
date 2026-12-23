## Co-op game glue (mundo.html "online cooperativo (PeerJS)" 2143-2237 and the auth()/send/bcast call sites).
## Host-authoritative like the reference: the host runs mobs/camps/loot/XP and sends 12×/s `st` and 10×/s
## `ents` snapshots; clients run only their own player, mirror the host's creatures (update_proxies) and send
## requests (`mh` melee hits, `cast`, `tame`, `ride`, `pets`, `pick`, `build`...).
##
## One instance per World: `Coop.new(w)` registers itself as `w.get_meta("coop")`; the sim hooks listed in
## the report call the static helpers (Coop.of(w), Coop.auth(w), Coop.my_net_id(w)...), which are no-ops in
## solo play (no meta). Holds the World through a WeakRef (no reference cycle) and owns a net.gd Node: add
## `coop.net` to the scene tree (it then polls itself) or call coop.poll() (tests).
##
## Side effects that the reference sends from inside the sim (loot, pick, build/unbuild, harv, die, bfx,
## orb/arw) are derived here from state/events after each sim step (tick), so they need no hooks:
##   loot/pick  — diff of w.loot ids;  build/unbuild — diff of pieces;  harv — new keys in the dep maps;
##   die/bfx    — w.fx events {k:die|boom|tele|roar|howl|win} (host only);
##   orb/arw    — new entries in w.orbs / arrows (host only; the origin is rebuilt from pos/vel/t).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const NetScript := preload("res://scripts/net/net.gd")
const Pvp := preload("res://scripts/sim/pvp.gd")

## const PAL=['#2a5aa8',...] — remote hero colour = PAL[hashS(id)%PAL.length]
const PAL := ["#2a5aa8", "#7a2a9a", "#2a8a5a", "#b8862a", "#2a8a9a", "#9a2a6a"]
const BFX_KINDS := ["tele", "boom", "howl", "roar", "win", "msg", "horn", "sever", "web_slow", "wyvern_scream"] # horn: npc_ai.gd; sever: dismember.gd

var _wr: WeakRef
var net # net.gd Node
var _own_net := false
var remotes := {} # id -> {id,name,pos,tp,face,tf,hs,flags,el,hp,lv,pb,mk,wa,wb,hd,dr,atk}
var name := "Explorador"
var net_t := 0.0
var ent_t := 0.0
var pending_tame = null # {id, food, n}
var net_msg := "" # the reference's #netmsg line
var welcomed := false
var version_sent := "" # tests: version put in our hello ("" = this game's version)
## Friendly damage (pvp.gd, not in the reference). Host: set before host_room() (start-card toggle, default
## off). Client: taken from the welcome's `ff` (missing → off), reset when joining/leaving.
var friendly_fire := false
var _pieces := {}
var _dep := {}
var _loot := {}
var _ev_last = null
## Online play: snapshot interpolation. Remote players and creature proxies are drawn INTERP_DELAY seconds in
## the past, between the two snapshots that bracket that time (the old lerp(dt*10) towards the newest packet
## stuttered with Internet jitter). Snapshots carry the sender's clock `ts`; `_off[src]` estimates
## local_clock - sender_clock (its minimum = the fastest packet), so jitter does not move the playback.
const INTERP_DELAY := 0.12
const EXTRAP_MAX := 0.2 # past the newest snapshot (lost packets) keep moving at most this long
const SNAP_D := 12.0 # farther than this between two snapshots = a teleport: no blending
const BUF_N := 8
var clock_override := -1.0 # tests: fixed local clock in seconds (-1 = real time)
var _off := {} # source ("host", remote id) -> estimated local - sender clock
var _host_bye := false
var _ents_n := 0 # host: snapshots sent (world visuals ride on every Protocol.WV_EVERY-th)
var _gone_loot := {} # host: loot id -> ms it disappeared (picked / expired): a later 'pick' is refused
var _my_picks := {} # client: loot id -> [item, n] picked here and reported, in case the host refuses it

var w:
	get:
		return _wr.get_ref() if _wr != null else null


func _init(world, net_node = null) -> void:
	_wr = weakref(world)
	world.set_meta("coop", self)
	if net_node == null:
		net_node = NetScript.new()
		_own_net = true
	net = net_node
	net.received.connect(_on_msg)
	net.peer_joined.connect(_on_peer_joined)
	net.peer_left.connect(_on_peer_left)
	net.connected.connect(_on_connected)
	net.closed.connect(_on_closed)
	net.failed.connect(_on_failed)


## Leaves the room, unregisters from the World and frees the Net node if this instance created it.
func shutdown() -> void:
	if net != null:
		net.leave()
		if _own_net and not net.is_inside_tree():
			net.free()
	net = null
	var ww = w
	if ww != null and ww.has_meta("coop") and ww.get_meta("coop") == self:
		ww.remove_meta("coop")


# ---------------- static helpers for sim hooks ----------------
static func of(world):
	return world.get_meta("coop") if world.has_meta("coop") else null


## const auth=()=>net.role!=='client'
static func auth(world) -> bool:
	var c = of(world)
	return c == null or c.role() != "client"


## const myNetId=()=>net.role==='client'&&net.peer?net.peer.id:'host'
static func my_net_id(world) -> String:
	var c = of(world)
	return c.my_id() if c != null else "host"


static func is_online(world) -> bool:
	var c = of(world)
	return c != null and c.role() != "solo"


func role() -> String:
	return net.role if net != null else "solo"


func my_id() -> String:
	return net.my_id() if net != null else "host"


func send(m: Dictionary) -> void:
	if net != null:
		net.send(m)


func bcast(m: Dictionary, except: String = "") -> void:
	if net != null:
		net.broadcast(m, except)


func send_to(id: String, m: Dictionary) -> void:
	if net != null:
		net.send_to(id, m)


func poll() -> void:
	if net != null:
		net.poll()


## function plist(): the remote part — [{id,pos,alive:!(flags&32),local:false}]
func plist_remotes() -> Array:
	var a: Array = []
	for r in remotes.values():
		# held captive (capture.gd) is not a target; sneak / speed feed npc_ai.gd perception
		a.append({"id": r.id, "pos": r.pos, "alive": not (r.flags & Protocol.F_DEAD) and not load("res://scripts/sim/capture.gd").is_held(w, String(r.id)),
			"local": false, "sneak": (int(r.flags) & Protocol.F_SNEAK) != 0, "hs": float(r.get("hs", 0.0))})
	return a


## function ownerOf(o)
func owner_of(o: Dictionary):
	var P = w.P
	if o.owner == my_id():
		return {"pos": P.pos, "alive": P.dead <= 0, "lvl": P.lvl, "pb": P.bonus.pet, "local": true}
	var r = remotes.get(o.owner)
	if r == null:
		return null
	return {"pos": r.pos, "alive": not (r.flags & Protocol.F_DEAD), "lvl": r.lv if r.lv else 1, "pb": r.pb if r.pb else 0}


## function petLabel(o)
func pet_label(o: Dictionary) -> String:
	var n: String = Ref.mob(o.kind).n
	if o.owner == my_id():
		return "Tu " + n.to_lower()
	var r = remotes.get(o.owner)
	return n + " de " + (r.name if r != null else "un aliado")


## function roomHud()
func room_hud() -> String:
	match role():
		"host":
			return "Sala %s · %d/4 jugadores" % [net.code, 1 + net.conns.size()] + (FF_HUD if friendly_fire else "")
		"client":
			return "Sala %s · %d jugadores" % [net.code, 1 + remotes.size()] + (FF_HUD if friendly_fire else "")
	return ""


const FF_HUD := " · daño entre amigos"


## Connection quality for the HUD next to room_hud(): the client's ping to the host, or a warning when the other
## end has gone silent (the host sends 10 snapshots a second). "" in solo / on the host.
func quality_hud() -> String:
	if net == null or role() != "client":
		return ""
	if net.stalled():
		return " · conexión inestable…"
	var p: int = net.ping_ms("host")
	return " · %d ms" % p if p >= 0 else ""


static func hash_s(s: String) -> int:
	var h := 0
	for ch in s:
		h = JS.i32(h * 31 + ch.unicode_at(0))
	return absi(h)


static func remote_color(id: String) -> String:
	return PAL[hash_s(id) % PAL.size()]


# ---------------- room lifecycle ----------------
## hostRoom(): 'Sala creada: '+code+' · compártelo'
func host_room(port: int = NetScript.DEFAULT_PORT, bind_ip: String = "*", advertised_ip: String = "") -> Error:
	if _planta_blocked():
		return ERR_UNAVAILABLE
	var err: Error = net.host(port, bind_ip, advertised_ip)
	if err != OK:
		# ENet only fails here when the UDP port is taken, usually by another open game window
		net_msg = "No se pudo crear la sala: el puerto %d está ocupado. ¿Tienes otra ventana del juego abierta? Ciérrala y vuelve a probar." % port
		return err
	net_msg = ""
	_reset_known()
	if friendly_fire:
		w.msg("Daño entre amigos activado")
	w.msg("Sala creada: " + net.code + " · compártelo")
	return OK


## joinRoom(): 'Conectando…'
## El cooperativo, de momento, solo en la planta 1 (plantas.gd): los invitados generan siempre esa.
func _planta_blocked() -> bool:
	if load("res://scripts/world/terrain.gd").planta == 1:
		return false
	net_msg = "El cooperativo todavía solo funciona en la planta 1: vuelve con el gólem del centro."
	return true


func join_room(address: String) -> Error:
	if _planta_blocked():
		return ERR_UNAVAILABLE
	if address.strip_edges().length() < 4:
		net_msg = "Escribe el código de la sala."
		return ERR_INVALID_PARAMETER
	net_msg = "Conectando…"
	welcomed = false
	_host_bye = false
	friendly_fire = false # the host's setting arrives with the welcome
	return net.join(address)


## Leaving on purpose (the reference has no button: closing the page). A client cleans up like a lost host.
func leave_room() -> void:
	var r := role()
	net.leave()
	if r == "client":
		_client_cleanup()
	elif r == "host":
		for id in remotes.keys():
			del_remote(id)


func _reset_known() -> void:
	_pieces = _piece_ids()
	_dep = _dep_keys()
	_loot = _loot_ids()
	_ev_last = null


# ---------------- remotes ----------------
## function addRemote(id,name)
func add_remote(id: String, nm = null) -> Dictionary:
	if remotes.has(id):
		return remotes[id]
	var n: String = nm if nm is String and nm != "" else "Jugador"
	var r := {"id": id, "name": n, "pos": Vector3(0, Terrain.PLAZA_Y, 0), "tp": null, "face": 0.0, "tf": 0.0, "hs": 0.0,
		"flags": 1, "el": -1, "hp": 100, "lv": 1, "pb": 0, "mk": -1, "wa": null, "wb": null, "hd": "arma", "dr": false, "atk": null,
		"color": remote_color(id)}
	remotes[id] = r
	w.msg("%s está en la sala" % n)
	return r


## function delRemote(id)
func del_remote(id: String) -> void:
	var r = remotes.get(id)
	if r == null:
		return
	remotes.erase(id)
	if auth(w):
		var Mobs = load("res://scripts/sim/mobs.gd")
		for o in w.ents.duplicate():
			if o.get("owner") == id:
				Mobs.remove_ent(w, o)
	w.msg("%s ha salido" % r.name)


## updateRemotes (sim part: interpolation, facing, attack timer)
func update_remotes(dt: float) -> void:
	var k := minf(1.0, dt * 10)
	for r in remotes.values():
		var nb = r.get("nb")
		var buffered: bool = nb is Array and not nb.is_empty()
		if buffered:
			var sm := sample(nb, _render_t(String(r.id)))
			r.pos = sm.p
			r.face = sm.r
		elif r.tp != null:
			if r.pos.distance_to(r.tp) > 15:
				r.pos = r.tp
			else:
				r.pos = r.pos.lerp(r.tp, k)
		if not buffered:
			r.face += JS.wrap_a(r.tf - r.face) * k
		if r.atk != null:
			r.atk.t += dt
			r.atk.p = load("res://scripts/sim/melee.gd").pose_p(r.atk) if r.atk.has("wu") else r.atk.t / r.atk.dur
			if r.atk.t >= r.atk.dur:
				r.atk = null


## updateProxies (client): creatures move towards the last snapshot
func update_proxies(dt: float) -> void:
	var k := minf(1.0, dt * 10)
	var rt := _render_t("host")
	for o in w.ents:
		var nb = o.get("nb")
		if nb is Array and not nb.is_empty() and o.get("tp") != null:
			var px0: float = o.pos.x
			var pz0: float = o.pos.z
			var sm := sample(nb, rt)
			o.pos = sm.p
			o.rot_y = sm.r
			o.mv = lerpf(o.mv, JS.hypot(o.pos.x - px0, o.pos.z - pz0) / maxf(dt, 1e-3), 0.2)
		elif o.get("tp") != null:
			var px: float = o.pos.x
			var pz: float = o.pos.z
			if o.pos.distance_to(o.tp) > 12:
				o.pos = o.tp
			else:
				o.pos = o.pos.lerp(o.tp, k)
			o.rot_y += JS.wrap_a(float(o.get("trot", 0.0)) - o.rot_y) * k
			o.mv = lerpf(o.mv, JS.hypot(o.pos.x - px, o.pos.z - pz) / maxf(dt, 1e-3), 0.2)
		if o.kind=="lobo" and nb is Array and not nb.is_empty():
			var wm:=sample_wolf_motion(nb,rt)
			if int(wm[0])>0:
				o.wolf_behavior=["","stalk","pounce","recover"][int(wm[0])]
				o.wolf_behavior_t=float(wm[1])
			else:
				o.erase("wolf_behavior")
				o.erase("wolf_behavior_t")
		o.flash = maxf(0, o.flash - dt)
		o.bar_t -= dt


## Local clock in seconds (snapshot playback).
func now_s() -> float:
	return clock_override if clock_override >= 0.0 else Time.get_ticks_usec() / 1e6


## Records one snapshot from `src` stamped `ts` (sender clock; < 0 = none: the local receive time is used) and
## returns the time to store it under.
func _stamp(src: String, ts: float) -> float:
	var now := now_s()
	if ts < 0.0:
		src = "~" + src
		ts = now
	var off := now - ts
	var est = _off.get(src)
	if est == null or off - float(est) > 2.0 or off < float(est) - 1.0: # first packet, or the sender restarted
		_off[src] = off
	elif off < float(est): # a faster packet: catch up gently (≤ 10 ms per packet = playback ≤ 1.1× speed)
		_off[src] = maxf(off, float(est) - 0.01)
	else:
		_off[src] = float(est) + (off - float(est)) * 0.02 # slow drift (clock skew, a slower route)
	return ts


## The sender clock of a st / ents message, -1 when it has none (or garbage).
static func _ts_of(m: Dictionary) -> float:
	var v = m.get("ts")
	return float(v) if (v is float or v is int) and float(v) >= 0.0 and float(v) < 1e9 else -1.0


## Playback time on `src`'s clock.
func _render_t(src: String) -> float:
	var est = _off.get(src, _off.get("~" + src))
	if est == null:
		return now_s()
	return now_s() - float(est) - INTERP_DELAY


## Appends a snapshot {ts, p, r} to an interpolation buffer (kept ordered, at most BUF_N).
static func push_snap(buf: Array, ts: float, p: Vector3, r: float, wolf_motion: Array=[]) -> void:
	if not buf.is_empty() and ts <= float(buf[-1].ts):
		if ts < float(buf[-1].ts) - 2.0: # the sender's clock restarted: start over
			buf.clear()
		else:
			return # duplicate / out of order
	var row:={"ts":ts,"p":p,"r":r}
	if not wolf_motion.is_empty() and int(wolf_motion[0])>0:
		row.wm=wolf_motion
	buf.append(row)
	while buf.size() > BUF_N:
		buf.pop_front()


## Position + facing at time `t` from a snapshot buffer: interpolated between the two snapshots around `t`,
## extrapolated at most EXTRAP_MAX past the newest, the oldest before it. Teleports (> SNAP_D) are not blended.
static func sample(buf: Array, t: float) -> Dictionary:
	var a: Dictionary = buf[0]
	if buf.size() == 1 or t <= float(a.ts):
		return {"p": a.p, "r": a.r}
	for i in range(1, buf.size()):
		var b: Dictionary = buf[i]
		if t <= float(b.ts):
			var pa: Dictionary = buf[i - 1]
			if (pa.p as Vector3).distance_to(b.p) > SNAP_D:
				return {"p": b.p, "r": b.r}
			var u := (t - float(pa.ts)) / maxf(float(b.ts) - float(pa.ts), 1e-4)
			return {"p": (pa.p as Vector3).lerp(b.p, u), "r": float(pa.r) + JS.wrap_a(float(b.r) - float(pa.r)) * u}
	var n: Dictionary = buf[-1]
	var m: Dictionary = buf[-2]
	var span := float(n.ts) - float(m.ts)
	if span <= 1e-4 or (m.p as Vector3).distance_to(n.p) > SNAP_D:
		return {"p": n.p, "r": n.r}
	var ex := minf(t - float(n.ts), EXTRAP_MAX)
	return {"p": (n.p as Vector3) + ((n.p as Vector3) - (m.p as Vector3)) * (ex / span), "r": n.r}


## Use the same delayed snapshot clock as positions, not packet receive time.
static func sample_wolf_motion(buf: Array,t: float) -> Array:
	var a: Dictionary=buf[0]
	for b in buf:
		if float(b.ts)>t:
			break
		a=b
	var m: Array=a.get("wm",[0,0.])
	if int(m[0])==0:
		return m
	var phase:=float(m[1])+clampf(t-float(a.ts),0.,EXTRAP_MAX)
	if int(m[0])==2 and phase>=.94:
		return [3,phase]
	return [int(m[0]),phase]


# ---------------- per-frame ----------------
## Call once per frame after w.sim(dt): sends st (1/12 s) and, on the host, ents (.1 s); moves remotes and
## (client) creature proxies; forwards state/event diffs.
func tick(dt: float) -> void:
	if role() == "solo":
		return
	net_t -= dt
	if net_t <= 0:
		net_t = 1.0 / 12.0
		send(Protocol.st(w.P, name, role() == "host", now_s()))
	if role() == "host":
		ent_t -= dt
		if ent_t <= 0:
			ent_t = 0.1
			var em := Protocol.ents(w, now_s())
			if _ents_n % Protocol.WV_EVERY == 0:
				em.wv = Protocol.world_vis(w)
			_ents_n += 1
			bcast(em)
	update_remotes(dt)
	if role() == "client":
		update_proxies(dt)
	Pvp.scan_spells(w) # friendly damage: own spells vs remote players (no-op when off)
	sync_diffs()


func _piece_ids() -> Dictionary:
	var d := {}
	for id in load("res://scripts/sim/building.gd").pieces(w):
		d[id] = true
	return d


func _dep_keys() -> Dictionary:
	var d := {}
	var dep: Dictionary = load("res://scripts/sim/interact.gd")._dep(w)
	for k in dep:
		for i in dep[k]:
			d["%s:%d" % [k, int(i)]] = [k, int(i)]
	return d


func _loot_ids() -> Dictionary:
	var d := {}
	for l in w.loot:
		d[l.id] = [String(l.item), int(l.n)]
	return d


## Sends what changed locally since the last call (see header). Remote-applied changes update the known
## sets first, so nothing is echoed back.
func sync_diffs() -> void:
	if role() == "solo":
		return
	var B = load("res://scripts/sim/building.gd")
	var pcs: Dictionary = B.pieces(w)
	for id in pcs:
		if not _pieces.has(id):
			send(Protocol.build(B.piece_data(pcs[id])))
	for id in _pieces:
		if not pcs.has(id):
			send(Protocol.unbuild(id))
	_pieces = _piece_ids()
	var dk := _dep_keys()
	for key in dk:
		if not _dep.has(key):
			send(Protocol.harv(dk[key][0], dk[key][1]))
	_dep = dk
	var lids := _loot_ids()
	if role() == "host":
		for l in w.loot:
			if not _loot.has(l.id):
				bcast(Protocol.loot(l.id, l.item, l.n, Vector3(l.x, l.y, l.z)))
	for id in _loot:
		if not lids.has(id):
			send(Protocol.pick(id))
			_loot_gone(id)
	_loot = lids
	if role() == "host":
		_forward_events()
		_forward_projectiles()
	load("res://scripts/sim/builders.gd").net_tick(w, self) # planos y constructores: host snapshots


func _forward_events() -> void:
	var ev: Array = w.events
	var start := 0
	if _ev_last != null:
		for i in range(ev.size() - 1, -1, -1):
			if is_same(ev[i], _ev_last):
				start = i + 1
				break
	for i in range(start, ev.size()):
		var e: Dictionary = ev[i]
		if e.get("_net", false):
			continue
		var k: String = e.get("k", "")
		if k == "die":
			bcast(Protocol.die(e.p, String(e.get("c", "#ffffff"))))
		elif BFX_KINDS.has(k):
			bcast(Protocol.bfx(e))
	_ev_last = ev[-1] if ev.size() else null


func _forward_projectiles() -> void:
	for ob in w.orbs:
		if ob.get("_net", false):
			continue
		ob._net = true
		var t: float = ob.get("t", 0.0)
		bcast(Protocol.orb(ob.pos - ob.vel * t, ob.vel, String(ob.c), JS.js_round(float(ob.dmg))))
	for ar in load("res://scripts/sim/camps.gd").arrows(w):
		if ar.get("_net", false):
			continue
		ar._net = true
		var t2: float = ar.get("t", 0.0)
		# one semi-implicit step at most since creation: vel -= 6t (gravity) then pos += vel*t
		bcast(Protocol.arw(ar.pos - ar.vel * t2, ar.vel + Vector3(0, 6 * t2, 0), JS.js_round(float(ar.dmg))))


# ---------------- outgoing requests (called from sim hooks) ----------------
## updateAtk: meleeHit(m,true); send(m)
## Also the friendly-damage hook: the same hit frame is tested against remote players (pvp.gd, no-op when off).
func send_melee_hit(m: Dictionary) -> void:
	send(Protocol.mh(m))
	Pvp.try_hit_players(w, m)


## melee(): send({t:'mel',...})
func send_melee(wid: String, big: bool, sd: int, st: String = "") -> void:
	send(Protocol.mel(wid, big, sd, st))


## cast(): send({t:'cast',...})
func send_cast(e: String, big, o: Vector3, d: Vector3, T: Vector3, b: Vector3, mu: float) -> void:
	send(Protocol.cast(e, big, o, d, T, b, mu))


## hitPlayer for a non-local q (host only)
func send_dmg(id: String, d: float, kx: float, kz: float) -> void:
	send_to(id, Protocol.dmg(d, kx, kz))


## awardXP: if(net.role==='host')bcast({t:'xp',...})
func send_xp(n: int, c: Vector3, k: String) -> void:
	if role() == "host":
		bcast(Protocol.xp(n, k, c))


## bfx(m) for messages that are not w.fx events (camps bmsg, invasion): local bossFx part is the caller's
func send_bfx(m: Dictionary) -> void:
	if role() == "host":
		bcast(Protocol.bfx(m))


## interact() on a client: pendingTame={id,food,n}; send({t:'tame',id})
func request_tame(o: Dictionary, food: String, n: int) -> void:
	pending_tame = {"id": o.id, "food": food, "n": n}
	send(Protocol.tame(o.id))


## mountPress/dismount on a client
func send_ride(id: String, on: bool, x: float = 0.0, z: float = 0.0) -> void:
	send(Protocol.ride(id, on, x, z))


## petDie for a pet whose owner is not me (host): sendTo(o.owner,{t:'petdie',id,k})
func send_petdie(owner: String, id: String, k: String) -> void:
	send_to(owner, Protocol.petdie(id, k))


# ---------------- net callbacks ----------------
func _on_connected() -> void:
	send(Protocol.hello(name, version_sent))


func _on_peer_joined(_id: String) -> void:
	pass # roomHud only; the remote is added on 'hello'


## c.on('close') on the host: conns.delete; delRemote; bcast({t:'leave',id})
func _on_peer_left(id: String) -> void:
	del_remote(id)
	bcast(Protocol.leave(id))


## client: the host connection closed
func _on_closed() -> void:
	if not welcomed:
		if net_msg == "Conectando…":
			net_msg = "No se pudo conectar. Revisa el código."
		return
	_client_cleanup(not _host_bye)


## `lost`: the connection dropped (no "bye" from the host) rather than the host closing the room.
func _client_cleanup(lost: bool = false) -> void:
	welcomed = false
	friendly_fire = false
	for id in remotes.keys():
		del_remote(id)
	var Mobs = load("res://scripts/sim/mobs.gd")
	for o in w.ents.duplicate():
		if o.get("boss", false):
			o.tp = null
			continue
		if o.kind != "golem":
			Mobs.remove_ent(w, o)
	w.P.mount = null
	load("res://scripts/sim/pets.gd").spawn_my_pets(w)
	_reset_known()
	_off.clear()
	_host_bye = false
	if lost:
		net_msg = "Se perdió la conexión con el anfitrión."
		w.msg("Se perdió la conexión con el anfitrión: sigues jugando solo")
	else:
		w.msg("Se ha cerrado la sala: sigues jugando solo")


func _on_failed(reason: String) -> void:
	net_msg = reason


## function onMsg(m,from)
func _on_msg(m: Dictionary, from: String) -> void:
	var H := role() == "host"
	var Mobs = load("res://scripts/sim/mobs.gd")
	var Pets = load("res://scripts/sim/pets.gd")
	var Combat = load("res://scripts/sim/combat.gd")
	match String(m.t):
		"hello":
			if not H:
				return
			var v: String = String(m.get("v", ""))
			if v != Protocol.game_version(): # version check (not in the reference): KINDS/messages differ
				send_to(from, Protocol.deny(Protocol.version_mismatch(Protocol.game_version(), v)))
				net.kick(from)
				w.msg("Un jugador con otra versión (%s) no pudo entrar" % (v if v != "" else "antigua"))
				return
			var nm: String = String(m.get("name", "Jugador")).substr(0, 14)
			add_remote(from, nm)
			var players: Array = []
			for r in remotes.values():
				if r.id != from:
					players.append({"id": r.id, "name": r.name})
			send_to(from, Protocol.welcome(net.code, name, w.P.pos, players, Protocol.world_state(w), Protocol.loot_list(w), friendly_fire))
			bcast(Protocol.join(from, nm), from)
		"welcome":
			var hv: String = String(m.get("v", ""))
			if hv != Protocol.game_version(): # a host of another version (an old host sends no v)
				net_msg = "La sala usa la versión %s y tú tienes la %s. Actualizad los dos a la misma versión." % [hv if hv != "" else "0.1.6 o anterior", Protocol.game_version()]
				net.leave()
				return
			apply_welcome(m)
		"deny":
			net_msg = String(m.get("why", "No puedes entrar en esta sala."))
			net.leave()
		"bye": # the host closes the room on purpose (net.gd leave); a client leaving needs nothing here
			if not H:
				_host_bye = true
		"join":
			add_remote(String(m.get("id", "")), m.get("name"))
		"leave":
			del_remote(String(m.get("id", "")))
		"st":
			var id: String = from if H else String(m.get("id", ""))
			if id == "":
				return
			var r: Dictionary = remotes[id] if remotes.has(id) else add_remote(id, m.get("n"))
			r.tp = Protocol.v3(m.get("p"))
			r.tf = Protocol.num(m.get("f"))
			if not r.has("nb"):
				r.nb = []
			push_snap(r.nb, _stamp(id, _ts_of(m)), r.tp, r.tf)
			r.hs = Protocol.num(m.get("v"))
			r.flags = Protocol.ival(m.get("a"))
			r.hp = Protocol.num(m.get("hp"))
			r.lv = Protocol.ival(m.get("lv"), 1) if Protocol.ival(m.get("lv")) else 1
			r.pb = Protocol.ival(m.get("pb"))
			r.mk = Protocol.ival(m.get("mk"), -1)
			r.wa = m.wa if m.get("wa") is String and not Ref.wpn(m.wa).is_empty() else null
			r.wb = m.wb if m.get("wb") is String and (Ref.t("STF") as Dictionary).has(m.wb) else null
			r.hd = "baculo" if Protocol.truthy(m.get("hd")) else "arma"
			r.dr = Protocol.truthy(m.get("dr"))
			r.fr = clampi(Protocol.ival(m.get("fr")), 0, 5) # free-run pose (freerun.gd): code, progress, when
			r.fk = clampf(Protocol.num(m.get("fk")), 0.0, 1.0)
			r.fk_at = Time.get_ticks_msec()
			var el := Protocol.ival(m.get("el"), -1)
			if r.el != el and el >= 0 and el < (load("res://scripts/data/magic_data.gd").ELEMS as Array).size():
				r.el = el
			if H:
				_relay(m, from)
		"cast":
			var S = load("res://scripts/sim/spells.gd")
			var n0: int = S.active(w).size()
			# tr: tipo de hechizo 0-2 (bola, poderoso, ulti); sin tr, big como antes. spawn_spell valida el elemento.
			var tier_n: int = clampi(Protocol.ival(m.get("tr")), 0, 2) if m.has("tr") else (1 if Protocol.truthy(m.get("big")) else 0)
			S.spawn_spell(w, String(m.get("e", "")), Protocol.v3(m.get("o")), Protocol.v3(m.get("d")), Protocol.v3(m.get("T")),
				tier_n,Protocol.v3(m.get("b")), clampf(Protocol.num(m.get("mu"), 1.0), 0.0, 20.0))
			var L: Array = S.active(w)
			for k in range(n0, L.size()):
				L[k]._remote = true # not ours: friendly damage is detected by the caster's game (pvp.gd)
				L[k]._attacker = from
			var rr = remotes.get(from if H else String(m.get("id", "")))
			if rr != null:
				rr.flags |= Protocol.F_CAST
			if H:
				_relay(m, from)
		"mel":
			var rr = remotes.get(from if H else String(m.get("id", "")))
			var W: Dictionary = Ref.wpn(String(m.get("w", "")))
			if rr != null and not W.is_empty():
				# Chivalry 2 / Oathless swing (melee.gd): windup, release, recovery; "fe" is a feint (cancel)
				var sd := Protocol.ival(m.get("sd"))
				var stl: String = String(m.st) if m.get("st") is String else ""
				if stl == "fe":
					rr.atk = null
				else:
					rr.atk = load("res://scripts/sim/melee.gd").remote_atk(String(W.t), Protocol.truthy(m.get("big")), sd, stl)
				rr.dr = true
			if H:
				_relay(m, from)
		"mh":
			var mm := Protocol.decode_mh(m)
			if mm.is_empty():
				return
			mm.attacker = from
			apply_remote_melee_hit(mm)
			if H:
				_relay(m, from)
		"ents":
			if not H:
				apply_ents(m)
		"dmg":
			load("res://scripts/sim/player_sim.gd").damage_player(w, Protocol.num(m.get("d")), Protocol.num(m.get("kx")), Protocol.num(m.get("kz")))
		"orb":
			if not H:
				Combat.shoot_orb(w, Protocol.v3(m.get("o")), Protocol.v3(m.get("v")), String(m.get("c", "#ff7a2a")), Protocol.num(m.get("dm")))
				w.orbs[-1]._net = true
		"arw":
			if not H:
				load("res://scripts/sim/camps.gd").arrows(w).append({"pos": Protocol.v3(m.get("o")), "vel": Protocol.v3(m.get("v")),
					"dmg": Protocol.num(m.get("dm")), "t": 0.0, "_net": true})
		"bfx":
			if not H:
				boss_fx(m)
		"pin": # a client mashing to throw off a creature pinning it (afflictions.gd)
			if H:
				load("res://scripts/sim/afflictions.gd").mash_remote(w, from)
		"cap": # a client forced / opened a prison cell door (capture.gd); host checks it stands by that door
			if H and String(m.get("a", "")) == "open":
				var Cap = load("res://scripts/sim/capture.gd")
				var ci := Protocol.ival(m.get("i"), -1)
				var rr = remotes.get(from)
				if rr != null and ci >= 0 and ci < Cap.cells(w).size():
					var dp: Vector2 = Cap.door_pos(Cap.cells(w)[ci])
					if JS.hypot(dp.x - rr.pos.x, dp.y - rr.pos.z) < Cap.DOOR_USE_R + 2.0:
						Cap.net_open(w, ci)
		"slv": # a guest asks to free a nearby captive; host checks both id and distance
			if H:
				var id := String(m.get("i", ""))
				var rr = remotes.get(from)
				var e = w.find_ent(id) if id.length() <= 64 else null
				if rr != null and e != null and String(e.get("bond", "")) == "esclavo" and JS.hypot(e.pos.x - rr.pos.x, e.pos.z - rr.pos.z) < 3.2:
					load("res://scripts/sim/captive_econ.gd").free_slave(w, e, from)
		"xp":
			if not H:
				var p = m.get("p")
				if p is Array and p.size() >= 2 and JS.hypot(w.P.pos.x - Protocol.num(p[0]), w.P.pos.z - Protocol.num(p[1])) < 70:
					Combat.gain_xp(w, Protocol.ival(m.get("n")))
					Combat.q_event(w, "kill", m.get("k"))
		"tame":
			if H:
				var o = w.find_ent(String(m.get("id", "")))
				if o != null and not Ref.tame(o.kind).is_empty() and not o.tame and not o.boss and String(o.get("rider", "")) == "" \
						and (o.hp <= o.max * 0.4 + 1 or o.get("bfree", false)): # riderless armoured boar (boar_riders.gd)
					Pets.tame_ent(w, o, from)
					send_to(from, Protocol.tamed(o.id, o.kind))
		"tamed":
			if pending_tame != null and pending_tame.id == m.get("id"):
				var P = w.P
				P.inv[pending_tame.food] = maxi(0, int(P.inv[pending_tame.food]) - int(pending_tame.n))
				pending_tame = null
				Pets.add_pet(w, String(m.id), String(m.get("k", "")))
		"pets":
			if H:
				var r = remotes.get(from)
				var list = m.get("list", [])
				if list is Array:
					for p in list.slice(0, 4):
						if not (p is Dictionary) or Ref.tame(String(p.get("kind", ""))).is_empty() or w.find_ent(String(p.get("id", ""))) != null:
							continue
						var x: float = (r.pos.x if r != null else 0.0) + 1 + w.r() * 2
						var z: float = (r.pos.z if r != null else 0.0) + 1 + w.r() * 2
						Pets.tame_ent(w, Mobs.mk_mob(w, p.kind, x, z, p.id), from)
		"petdie":
			Pets.on_pet_die(w, String(m.get("id", "")), String(m.get("k", "")))
		"ride":
			if H:
				var o = w.find_ent(String(m.get("id", "")))
				if o != null and o.get("owner") == from:
					var on := Protocol.truthy(m.get("on"))
					o.ridden = on
					if not on and m.get("p") is Array and m.p.size() >= 3:
						var px := Protocol.num(m.p[0])
						var pz := Protocol.num(m.p[2])
						o.pos = Vector3(px, Terrain.ground(px, pz), pz)
		"die":
			if not H:
				w.fx({"k": "die", "p": Protocol.v3(m.get("p")), "c": String(m.get("c", "#ffffff")), "_net": true})
		"loot":
			if not H:
				spawn_loot(String(m.get("id", "")), String(m.get("item", "")), Protocol.ival(m.get("n")), Protocol.v3(m.get("p")))
		"pick":
			var lid := String(m.get("id", ""))
			if H and _gone_loot.has(lid): # someone was quicker: that client gives the item back
				send_to(from, Protocol.pickno(lid))
				return
			remove_loot(lid)
			if H:
				bcast(m, from)
		"pickno":
			if not H:
				_undo_pick(String(m.get("id", "")))
		"build":
			var B = load("res://scripts/sim/building.gd")
			B.add_piece(w, m.get("p"))
			_pieces = _piece_ids()
			if H:
				bcast(m, from)
		"unbuild":
			load("res://scripts/sim/building.gd").remove_piece(w, String(m.get("id", "")))
			_pieces = _piece_ids()
			if H:
				bcast(m, from)
		"harv":
			load("res://scripts/sim/interact.gd").deplete(w, String(m.get("k", "")), Protocol.ival(m.get("i"), -1))
			_dep = _dep_keys()
			if H:
				bcast(m, from)
		"full":
			net_msg = "La sala está llena (máximo 4 jugadores)."
		"pvp":
			Pvp.on_msg(w, m, from)
		"dng": # dungeons (dungeon_sim.gd): host state broadcast / a client's use of a key, door or chest
			load("res://scripts/sim/dungeon_sim.gd").on_net(w, m, from, H)
		"prj": # thrown weapons / arrows (projectiles.gd): launch, landing (host decides), pickup
			load("res://scripts/sim/projectiles.gd").on_net(w, m, from, H)
		"bld", "bldq": # planos y constructores (builders.gd)
			load("res://scripts/sim/builders.gd").on_msg(w, m, from, self)
		"rw": # guerras entre razas: dueños de los campamentos, noticias, frases (race_wars.gd; host → clients)
			load("res://scripts/sim/race_wars.gd").on_msg(w, m, from, self)
		"phorn": # cuerno de un invitado (player_horn.gd); el anfitrión lo toca para todos
			if H:
				load("res://scripts/sim/player_horn.gd").apply(w, m)
		"pord": # órdenes a las mascotas de un invitado (pet_orders.gd); el anfitrión las aplica
			if H:
				load("res://scripts/sim/pet_orders.gd").apply(w, from, m)
		"rec": # hombres de la colina reclutados (recruits.gd): hire / orders / gear / spawn requests, replies
			load("res://scripts/sim/recruits.gd").on_msg(w, m, from, self)
		"nthf", "nrep": # razas neutrales: robo de un invitado (→ anfitrión) y su reputación (anfitrión → invitado)
			load("res://scripts/sim/neutrals.gd").on_msg(w, m, from, H)
		"sg": # asedios: murallas, rampas y arietes (siege.gd; host → clients)
			load("res://scripts/sim/siege.gd").on_msg(w, m, from, self)


## if(H)bcast({...m,id:from},from)
func _relay(m: Dictionary, from: String) -> void:
	var c := m.duplicate()
	c.id = from
	bcast(c, from)


## case 'mh' → meleeHit(mm,false): on the host the hit applies with fxLoc=false, i.e. without the host's
## admin damage multiplier (hurt: dmg*fxLv*(fxLoc?P.adm.dm:1)); on a client only the slash effect plays.
func apply_remote_melee_hit(mm: Dictionary) -> void:
	if not auth(w):
		var W: Dictionary = Ref.wpn(mm.w)
		w.fx({"k": "slash", "p": mm.p, "f": mm.f, "w": W.t, "big": mm.big, "sd": mm.sd, "glow": W.get("glow", ""), "_net": true})
		return
	var P = w.P
	var dm = P.adm.dm
	var source = w.get_meta("damage_source", "")
	w.set_meta("damage_source", String(mm.get("attacker", "")))
	P.adm.dm = 1.0
	load("res://scripts/sim/combat.gd").melee_hit(w, mm)
	P.adm.dm = dm
	if source == "":
		w.remove_meta("damage_source")
	else:
		w.set_meta("damage_source", source)


## Loot `id` left this game (picked up / expired). Host: remember it, so a client's late 'pick' of the same item
## is refused (two players walking over it at once both got it). Client: remember what it gave us.
func _loot_gone(id: String) -> void:
	var now := Time.get_ticks_msec()
	if role() == "host":
		_gone_loot[id] = now
		if _gone_loot.size() > 256:
			for k in _gone_loot.keys():
				if now - int(_gone_loot[k]) > 60000:
					_gone_loot.erase(k)
	elif role() == "client":
		var it = _loot.get(id)
		if it is Array:
			_my_picks[id] = it
			while _my_picks.size() > 64:
				_my_picks.erase(_my_picks.keys()[0])


## 'pickno': the host says someone else had that item first: hand it back.
func _undo_pick(id: String) -> void:
	var it = _my_picks.get(id)
	_my_picks.erase(id)
	if not (it is Array):
		return
	var P = w.P
	var item: String = it[0]
	if P.inv.has(item):
		P.inv[item] = maxi(0, int(P.inv[item]) - int(it[1]))
	w.msg("Otro jugador cogió %s antes que tú" % Ref.item_name(item))


## Client: draws what the host decided (Protocol.world_vis): weather timer, carcasses, fire patches.
func apply_world_vis(wv) -> void:
	if not (wv is Dictionary):
		return
	var wx = wv.get("wx")
	if wx is Array and wx.size() >= 2:
		var st: Dictionary = load("res://scripts/sim/weather.gd").state(w)
		st.on = Protocol.truthy(wx[0])
		st.t = maxf(0.1, Protocol.num(wx[1], 1.0))
		if wx.size() >= 4: # clima realista: severidad del frente y niebla forzada (validadas)
			st.sev = clampf(Protocol.num(wx[2], 0.5), 0.0, 1.0)
			st.fog_hold = clampf(Protocol.num(wx[3], 0.0), 0.0, 120.0)
		if wx.size() >= 5: # el anfitrión ha cambiado de clima (consola o cada hora): aquí, el mismo
			var W = load("res://scripts/sim/weather.gd")
			var ki := int(clampf(Protocol.num(wx[4], -1.0), -1.0, W.HOURLY.size() - 1.0))
			if ki >= 0 and ki != int(st.ki):
				var day: float = w.day_t
				W.force(w, W.HOURLY[ki])
				w.day_t = day # la hora la manda el anfitrión
	var cc = wv.get("cc")
	if cc is Array:
		var old := {}
		for c in w.carcasses:
			old[c.id] = c
		var out: Array = []
		for row in cc:
			if not (row is Array) or row.size() < 8 or not (row[0] is String) or not (row[1] is String):
				continue
			var c: Dictionary = old.get(row[0], {"id": row[0]})
			c.kind = row[1]
			c.x = Protocol.num(row[2])
			c.y = Protocol.num(row[3])
			c.z = Protocol.num(row[4])
			c.rot = Protocol.num(row[5])
			c.sc = Protocol.num(row[6], 1.0)
			c.t = Protocol.num(row[7])
			out.append(c)
		w.carcasses.assign(out)
	var fp = wv.get("fp")
	if fp is Array:
		var pts: Array = []
		for row in fp:
			if row is Array and row.size() >= 5:
				pts.append({"x": Protocol.num(row[0]), "y": Protocol.num(row[1]), "z": Protocol.num(row[2]), "r": Protocol.num(row[3], 1.0),
					"t": Protocol.num(row[4]), "tick": 1e9}) # tick far away: a client never deals the burn (the host does)
		w.fire_patches.assign(pts)


## function spawnLoot(id,item,n,x,y,z)
func spawn_loot(id: String, item: String, n: int, p: Vector3) -> void:
	if id == "" or not (Ref.t("ITEMS") as Dictionary).has(item):
		return
	for l in w.loot:
		if l.id == id:
			return
	w.loot.append({"id": id, "item": item, "n": n, "x": p.x, "y": p.y, "z": p.z, "t": 0.0})
	_loot[id] = [item, n]


## function removeLoot(id)
func remove_loot(id: String) -> void:
	for l in w.loot:
		if l.id == id:
			w.loot.erase(l)
			break
	if _loot.has(id) and role() == "host":
		_gone_loot[id] = Time.get_ticks_msec()
	_loot.erase(id)


## function bossFx(m) — sim part (messages within 90 m, shake); tele/boom are handed to the scene as w.fx.
func boss_fx(m: Dictionary) -> void:
	var x := Protocol.num(m.get("x"))
	var z := Protocol.num(m.get("z"))
	var near := JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 90
	var k: String = String(m.get("k", ""))
	match k:
		"tele", "boom":
			var e := m.duplicate()
			e.erase("t")
			e._net = true
			w.fx(e)
			if k == "boom" and near:
				w.fx({"k": "shake", "a": 0.8, "_net": true})
		"web_slow": # telaraña de araña: cada cliente ralentiza a quien esté en el punto marcado
			var radius := clampf(Protocol.num(m.get("r")), 0.5, 4.0)
			if near and w.P.dead <= 0 and JS.hypot(w.P.pos.x - x, w.P.pos.z - z) <= radius:
				load("res://scripts/sim/shadow_riders.gd").apply_slow(w.P, clampf(Protocol.num(m.get("t")), 0.5, 3.0), 0.55)
		"wyvern_scream": # wyvern_scream.gd: se oye y asusta a quien esté cerca
			var from := Protocol.v3(m.get("p")) if m.get("p") is Array else Vector3(x, 0, z)
			w.fx({"k": "wyvern_scream", "p": from, "kind": String(m.get("kind", "wyvern")), "_net": true})
			var Scream = load("res://scripts/sim/wyvern_scream.gd")
			if not Protocol.truthy(m.get("pet")) and from.distance_to(w.P.pos) < Scream.SCARE_R:
				Scream.frighten(w)
		"horn": # npc_ai.gd war horn (the message comes as its own "msg" bfx)
			w.fx({"k": "horn", "x": x, "z": z, "p": Protocol.v3(m.get("p")) if m.get("p") is Array else Vector3(x, 0, z), "r": Protocol.num(m.get("r"), 75.0), "fac": String(m.get("fac", "")), "_net": true})
		"sever": # dismember.gd: blood + the same falling piece
			w.fx({"k": "sever", "p": Protocol.v3(m.get("p")) if m.get("p") is Array else Vector3(x, 1, z), "c": String(m.get("c", "#8a0a0a")), "ichor": Protocol.truthy(m.get("ichor")), "_net": true})
			load("res://scripts/sim/dismember.gd").gib_from_fx(w, m)
		"howl":
			w.fx({"k": "howl", "x": x, "z": z, "_net": true})
			if near:
				w.msg("¡El Lobo Alfa aúlla y llama a la manada!")
		"roar":
			if near:
				w.msg("¡%s despierta!" % String(m.get("n", "")))
		"win":
			w.msg("¡%s derrotado!" % String(m.get("n", "")))
		"msg":
			if near:
				w.msg(String(m.get("n", "")))
				var sh := Protocol.num(m.get("sh"))
				if sh:
					w.fx({"k": "shake", "a": sh, "_net": true})
		"sombra_shriek", "sombra_slam", "sombra_msg": # jinetes de la sombra (shadow_riders.gd net_fx)
			load("res://scripts/sim/shadow_riders.gd").net_fx(w, m)


## function applyEnts(m)
func apply_ents(m: Dictionary) -> void:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var Pets = load("res://scripts/sim/pets.gd")
	w.day_t = Protocol.num(m.get("d"), w.day_t)
	var ts := _stamp("host", _ts_of(m))
	if m.has("wv"):
		apply_world_vis(m.wv)
	load("res://scripts/sim/capture.gd").apply_net(w, m.get("cp", {}), m.get("cl", []), my_id()) # captives / cells
	load("res://scripts/sim/afflictions.gd").apply_net(w, m.get("pn", []), m.get("af", {}), my_id()) # pinned / bleeding
	var al = m.get("al")
	if al is Array:
		for i in al.size():
			if i < w.camps.size():
				w.camps[i].alarm = Protocol.num(al[i])
	var seen := {}
	var rows = m.get("e", [])
	if not (rows is Array):
		return
	for row in rows:
		var e := Protocol.decode_ent_row(row)
		if e.is_empty():
			continue
		seen[e.id] = true
		var o = w.find_ent(e.id)
		if o == null:
			var kind := Protocol.kind_at(e.k)
			if e.k <= 0 or kind == "":
				continue # golems (k=0) and bosses exist on every peer from world generation
			o = Mobs.mk_mob(w, kind, e.x, e.z, e.id, {"lvl": e.lv, "rar": e.ra})
			o.pos = Vector3(e.x, e.y, e.z)
		if e.own != "" and not o.tame:
			Pets.tame_ent(w, o, e.own)
		o.tp = Vector3(e.x, e.y, e.z)
		o.trot = e.ry
		if not (o.get("nb") is Array):
			o.nb = []
		push_snap(o.nb, ts, o.tp, e.ry, e.wolf_motion if o.kind=="lobo" else [])
		o.pose = e.pose
		o.af = e.af # npc_ai.gd visual state (guard, wind-up, flee, horn, sleep, awareness)
		o.bond = e.bond
		o.bond_race = e.bond_race
		o.return_home = e.return_home
		o.wind = 0.3 if (int(e.af) & 2) else 0.0
		o.cap = "ko" if (int(e.af) & 32) else ""
		load("res://scripts/sim/dismember.gd").apply_mask(w, o, int(e.parts))
		if o.hp != e.hp or o.max != e.max:
			if e.hp < o.hp:
				o.bar_t = 5.0
			o.hp = e.hp
			o.max = e.max
		if o.kind == "golem" or o.get("boss", false):
			o.dead = 1.0 if e.dead else 0.0
		elif o.tame:
			o.ridden = e.rid
	for o in w.ents.duplicate():
		if o.kind != "golem" and not o.get("boss", false) and not seen.has(o.id):
			Mobs.remove_ent(w, o)


## function applyWelcome(m)
func apply_welcome(m: Dictionary) -> void:
	var B = load("res://scripts/sim/building.gd")
	var I = load("res://scripts/sim/interact.gd")
	var Mobs = load("res://scripts/sim/mobs.gd")
	net.code = String(m.get("code", net.code))
	w.set_meta("world_from_host", true) # worldFromHost: saves skip builds/spawn
	var world: Dictionary = m.get("world", {}) if m.get("world") is Dictionary else {}
	for id in B.pieces(w).keys():
		B.remove_piece(w, id)
	for p in world.get("builds", []):
		B.add_piece(w, p)
	var dep: Dictionary = I._dep(w)
	for k in dep:
		for i in dep[k].keys():
			dep[k].erase(i)
			I.set_res(w, k, int(i), true)
	var wd = world.get("dep", {})
	if wd is Dictionary:
		for k in wd:
			for i in wd[k]:
				I.deplete(w, String(k), Protocol.ival(i, -1))
	w.day_t = Protocol.num(world.get("dayT"), w.day_t)
	w.P.mount = null
	for o in w.ents.duplicate():
		if o.kind != "golem" and not o.get("boss", false):
			Mobs.remove_ent(w, o)
	w.loot.clear()
	for l in m.get("loot", []):
		if l is Dictionary:
			spawn_loot(String(l.get("id", "")), String(l.get("item", "")), Protocol.ival(l.get("n")), Protocol.v3(l.get("p")))
	var host: Dictionary = m.get("host", {}) if m.get("host") is Dictionary else {}
	var h := add_remote("host", host.get("name"))
	var hp := Protocol.v3(host.get("pos"))
	h.pos = hp
	h.tp = hp
	for p in m.get("players", []):
		if p is Dictionary:
			add_remote(String(p.get("id", "")), p.get("name"))
	var x := hp.x + 2
	var z := hp.z + 2
	w.P.pos = Vector3(x, w.ground_at(x, z, hp.y + 1), z)
	w.P.vel = Vector3.ZERO
	w.P.fly = false
	friendly_fire = Protocol.welcome_ff(m)
	net_msg = ""
	welcomed = true
	net.handshake_done()
	_reset_known()
	if friendly_fire:
		w.msg("En esta sala está activado el daño entre amigos")
	w.msg("Te has unido a la sala " + net.code)
	# startGame → spawnMyPets(): a client asks the host to spawn its saved pets
	if w.P.pets.size():
		send(Protocol.pets(w.P.pets))
