## Exact replay of the reference's visual-only rnd consumers that come first in mundo.html (stars ~377,
## clouds ~381, flowers ~449-453, stone canvas ~468, ruins pillars/blocks ~487-494), done on a PRIVATE
## mulberry32 seeded with the world seed. worldgen.gd burns these draws on the world stream without
## storing the results; replaying them on a separate generator gives the browser's exact star, cloud,
## flower and ruin layouts without ever touching w.rnd. Results are cached per seed.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const T := preload("res://scripts/world/terrain.gd")

const FLOWER_COLS := ["#f4e04a", "#e85a8a", "#a070f0", "#ffffff", "#ff8a3a"]

static var _cache := {}


## {stars: PackedVector3Array, clouds: [{s: Vector2, p: Vector3}], flowers: [{x,z,h,c}],
##  ruins: [{x, z, pillars: [{x,z,ph,rz}], blocks: [{x,z,s,rot: Vector3}]}]}
static func get_layout(seed: int) -> Dictionary:
	if _cache.has(seed):
		return _cache[seed]
	var g := JS.mulberry(seed)
	var out := {}
	var S := T.S
	var K := T.map_k() # como worldgen.gd
	# estrellas
	var stars := PackedVector3Array()
	for i in 1600:
		var u := g.next() * 2 - 1
		var a := g.next() * 6.283
		var r := sqrt(1 - u * u)
		if u < 0.02:
			continue
		stars.append(Vector3(cos(a) * r * 850, u * 850, sin(a) * r * 850))
	out.stars = stars
	# nubes
	var clouds := []
	for i in 46:
		var sx := 80 + g.next() * 90
		var sy := 14 + g.next() * 12
		var px := (g.next() - 0.5) * 900
		var py := 110 + g.next() * 60
		var pz := (g.next() - 0.5) * 900
		clouds.append({"s": Vector2(sx, sy), "p": Vector3(px, py, pz)})
	out.clouds = clouds
	# flores
	var fl := []
	var t := 0
	while fl.size() < int(2600 * K * K) and t < int(40000 * K * K):
		t += 1
		var x := (g.next() - 0.5) * (S - 60)
		var z := (g.next() - 0.5) * (S - 60)
		var h := T.height(x, z)
		if h < 1.4 or h > 30 or JS.hypot(x, z) < T.PLAZA + 3 or T.des_w(x, z) > 0.3 or T.sno_w(x, z) > 0.3 or T.slope_at(x, z) > 0.5 or T.reserved(x, z, 1):
			continue
		if T.fbm(x / 40 + 9, z / 40, 2) < 0.05:
			continue
		fl.append({"x": x, "z": z, "h": h, "c": ""})
	for f in fl:
		f.c = FLOWER_COLS[int(g.next() * 5)]
	out.flowers = fl
	# textura de piedra (9000 x 5)
	for i in 45000:
		g.next()
	# ruinas
	var ruins := []
	var n := 0
	t = 0
	while n < 7 and t < 400:
		t += 1
		var a := g.next() * 6.283
		var d := (90 + g.next() * 150) * K
		var x := sin(a) * d
		var z := cos(a) * d
		var h := T.height(x, z)
		var near := false
		for q in ruins:
			if JS.hypot(q.x - x, q.z - z) < 60:
				near = true
		if h < 1.5 or h > 30 or T.slope_at(x, z) > 0.35 or near or T.reserved(x, z, 18):
			continue
		n += 1
		var ru := {"x": x, "z": z, "pillars": [], "blocks": []}
		var cnt := 4 + int(g.next() * 4)
		for i in cnt:
			var aa := i / float(cnt) * 6.283
			var ph := 1.5 + g.next() * 6
			var rz := (g.next() - 0.5) * 0.12
			ru.pillars.append({"x": x + sin(aa) * 7, "z": z + cos(aa) * 7, "ph": ph, "rz": rz})
		for i in 5:
			var bx := x + (g.next() - 0.5) * 14
			var bz := z + (g.next() - 0.5) * 14
			var s := 0.8 + g.next() * 1.2
			var rx := g.next() * 0.4
			var ry := g.next() * 3
			var rz2 := g.next() * 0.4
			ru.blocks.append({"x": bx, "z": bz, "s": s, "rot": Vector3(rx, ry, rz2)})
		ruins.append(ru)
	out.ruins = ruins
	_cache[seed] = out
	return out
