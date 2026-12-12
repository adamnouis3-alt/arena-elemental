## The client half of tests/test_online.gd, run as a SECOND headless Godot process (a real separate peer):
##   godot --headless --path <project> --script res://tests/online_peer.gd -- <address> <result file> <lag> <jitter> <loss>
## Joins the room, watches the host walk (snapshot playback must be smooth), hits the host's wolf until it dies,
## picks up one of the dropped items, leaves, and writes what it saw as JSON to <result file>.
extends SceneTree

const World := preload("res://scripts/sim/world.gd")
const Coop := preload("res://scripts/net/coop.gd")

var w
var c
var res := {"welcomed": false, "saw_wolf": false, "host_moves": false, "back_steps": 0, "max_step": 0.0, "max_speed": 0.0, "p95_speed": 0.0, "frames": 0,
	"killed": false, "loot_seen": 0, "picked": "", "net_msg": "", "ping": -1, "remote_name": ""}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var addr: String = a[0] if a.size() > 0 else "127.0.0.1:24680"
	var out: String = a[1] if a.size() > 1 else "user://online_peer_result.json"
	w = World.new()
	c = Coop.new(w)
	c.name = "Cliente"
	if a.size() > 4:
		c.net.sim_lag_ms = int(a[2])
		c.net.sim_jitter_ms = int(a[3])
		c.net.sim_loss = float(a[4])
	c.join_room(addr)
	_run()
	res.net_msg = c.net_msg
	c.leave_room()
	for i in 20: # let the leave go out
		c.poll()
		OS.delay_msec(5)
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(res))
		f.close()
	c.shutdown()
	quit(0)


func _frame(dt: float) -> void:
	c.poll()
	c.tick(dt)


func _wait(cond: Callable, max_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < max_ms:
		var now := Time.get_ticks_usec()
		_frame((now - last) / 1e6)
		last = now
		if cond.call():
			return true
		OS.delay_msec(16)
	return false


func _run() -> void:
	res.welcomed = _wait(func(): return c.welcomed, 15000)
	if not res.welcomed:
		return
	var h = c.remotes.get("host")
	res.remote_name = String(h.name) if h != null else ""
	res.saw_wolf = _wait(func(): return _wolf() != null, 5000)
	# smoothness: the host walks along +x at a steady speed; its drawn position must never jump back or leap
	var prev := -1e9
	var x0 := 0.0
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var fr_prev := last
	var speeds: Array = []
	while Time.get_ticks_msec() - t0 < 3000:
		var now := Time.get_ticks_usec()
		_frame((now - last) / 1e6)
		last = now
		h = c.remotes.get("host")
		if h != null:
			var x: float = h.pos.x
			if prev > -1e8:
				if x < prev - 0.01:
					res.back_steps += 1
				res.max_step = maxf(res.max_step, absf(x - prev))
				var fdt := (now - fr_prev) / 1e6
				if fdt > 0.005: # drawn speed: a stalled frame (busy PC) is a long step, not a leap
					res.max_speed = maxf(res.max_speed, absf(x - prev) / fdt)
					speeds.append(absf(x - prev) / fdt)
			else:
				x0 = x
			prev = x
			fr_prev = now
			res.frames += 1
		OS.delay_msec(16)
	res.host_moves = prev - x0 > 3.0
	if not speeds.is_empty(): # what a player sees: the typical fast frame, not one frame of a loaded PC
		speeds.sort()
		res.p95_speed = speeds[mini(speeds.size() - 1, int(speeds.size() * 0.95))]
	res.ping = c.net.ping_ms("host")
	# fight the host's wolf: send hits where we see it until the host's snapshots remove it
	var hits := 0
	while _wolf() != null and hits < 40:
		var o = _wolf()
		c.send_melee_hit({"p": o.pos - Vector3(0, 0, 1.2), "f": 0.0, "w": "katana", "big": true, "mu": 1.4, "sd": 1, "q": null})
		hits += 1
		_wait(func(): return false, 250)
	res.killed = _wolf() == null and hits > 0
	_wait(func(): return w.loot.size() > 0, 4000)
	res.loot_seen = w.loot.size()
	if w.loot.size() > 0:
		res.picked = String(w.loot[0].id)
		w.loot.remove_at(0) # picked up: coop.sync_diffs sends 'pick'
		_wait(func(): return false, 600)


func _wolf():
	for o in w.ents:
		if o.kind == "lobo":
			return o
	return null
