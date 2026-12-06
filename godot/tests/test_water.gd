## Water crossing (mobs.gd WADE / swims / swim_sink): creatures with somewhere to be swim across rivers and
## lakes, slower than on land, with their head above the surface. An idle wanderer still turns back at
## deep water. Before this, ground below -0.4 was a wall and nobody ever crossed.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0

var a := Vector2.ZERO # dry bank
var b := Vector2.ZERO # dry bank on the other side
var mid := Vector2.ZERO # deepest point between them


func run(h) -> void:
	if not _find_crossing():
		h.ok(false, "found a river or lake with dry banks on both sides")
		h.finished = true
		return
	_chaser_swims(h)
	_idle_turns_back(h)
	h.finished = true


## a straight line from dry flat ground, across water deeper than DEEP, to dry ground again, 14-40 m long
func _find_crossing() -> bool:
	for i in 4000:
		var ang := i * 0.37
		var r := 70.0 + float(i % 200) * 1.2
		var p := Vector2(sin(ang * 1.7) * r, cos(ang * 1.3) * r)
		if Terrain.ground(p.x, p.y) < 1.0 or Terrain.slope_at(p.x, p.y) > 0.35:
			continue
		for k in 8:
			var d := Vector2(sin(k * 0.785), cos(k * 0.785))
			var deep := -INF
			var low := 99.0
			var lowp := p
			var wet := false
			for s in range(2, 41):
				var q := p + d * float(s)
				var g := Terrain.ground(q.x, q.y)
				if g < low:
					low = g
					lowp = q
				if g < Mobs.WADE:
					wet = true
				elif wet and g > 0.8 and Terrain.slope_at(q.x, q.y) < 0.4:
					if low < Mobs.DEEP - 0.3 and s >= 14:
						a = p
						b = q + d * 3.0
						mid = lowp
						return true
					break
	return false


func _fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.mob_pace = 1.0
	w.day_t = 0.3
	w.P.food = 20.0
	return w


func _chaser_swims(h) -> void:
	var w = _fresh()
	var P = w.P
	P.pos = Vector3(b.x, Terrain.ground(b.x, b.y), b.y)
	var o := Mobs.mk_mob(w, "lobo", a.x, a.y, null, {"lvl": 1, "rar": 0})
	o.angry = 30.0 # hit from across the water: comes for the player
	o.ntc = 10.0
	o.wt = 1000.0
	o.wmove = false
	o.atk = 50.0
	var d0: float = Vector2(o.pos.x, o.pos.z).distance_to(b)
	var swam := false
	var sp_water := 0.0
	var head_ok := true
	var wet_n := 0
	for i in 60 * 25:
		w.sim(DT)
		P.hp = P.mhp()
		if bool(o.get("swim", false)):
			swam = true
			wet_n += 1
			if wet_n > 40: # settled at swimming pace
				sp_water = maxf(sp_water, float(o.mv))
			var g := Terrain.ground(o.pos.x, o.pos.z)
			if g < -Mobs.swim_sink(o) - 0.2 and absf(o.pos.y - (-Mobs.swim_sink(o) + float(o.y))) > 0.05:
				head_ok = false
		else:
			wet_n = 0
		if Vector2(o.pos.x, o.pos.z).distance_to(b) < 4.0:
			break
	var d1: float = Vector2(o.pos.x, o.pos.z).distance_to(b)
	h.ok(swam, "an angry wolf goes into the water after the player (deepest %.1f m)" % Terrain.ground(mid.x, mid.y))
	h.ok(d1 < 6.0, "the wolf reaches the far bank (%.1f -> %.1f m)" % [d0, d1])
	h.ok(sp_water > 0.5 and sp_water < float(load("res://scripts/data/ref_data.gd").mob("lobo").spd) * 0.7, "swims slower than it runs (%.2f m/s)" % sp_water)
	h.ok(head_ok, "while swimming it floats with its head above the surface, not on the river bed")


func _idle_turns_back(h) -> void:
	var w = _fresh()
	var P = w.P
	P.pos = Vector3(a.x + 300.0, Terrain.ground(a.x + 300.0, a.y), a.y) # far away: nobody to chase
	var o := Mobs.mk_mob(w, "ciervo", a.x, a.y, null, {"lvl": 1, "rar": 0})
	var dir := (mid - a).normalized()
	var deep_in := false
	for i in 60 * 20:
		o.wt = 1000.0
		o.wmove = true
		o.wh = atan2(dir.x, dir.y) # keep walking toward the lake
		w.sim(DT)
		if Terrain.ground(o.pos.x, o.pos.z) < Mobs.DEEP:
			deep_in = true
	h.ok(not deep_in, "an idle deer wandering at the lake does not swim into deep water")
