## Start-menu orbit camera + vignette shader (scripts/game/menu_camera.gd).
extends RefCounted

const MC := preload("res://scripts/game/menu_camera.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


static func _flat(_x: float, _z: float) -> float:
	return 0.0


static func _steep(x: float, _z: float) -> float:
	return x * 3.0 # 3:1 slope: 48 m high 16 m out


func run(h) -> void:
	var c := Vector3(10, 5, -20)
	var min_r := 1e9
	var max_r := -1e9
	var min_h := 1e9
	var max_h := -1e9
	var max_step := 0.0
	var prev: Vector3 = MC.orbit_pose(c, 0.0).pos
	var all_ok := true
	var t := 0.0
	while t <= 400.0:
		var p := MC.orbit_pose(c, t)
		var pos: Vector3 = p.pos
		var look: Vector3 = p.look
		var fov: float = p.fov
		var r := Vector2(pos.x - c.x, pos.z - c.z).length()
		min_r = minf(min_r, r)
		max_r = maxf(max_r, r)
		min_h = minf(min_h, pos.y - c.y)
		max_h = maxf(max_h, pos.y - c.y)
		max_step = maxf(max_step, pos.distance_to(prev))
		prev = pos
		if not look.is_equal_approx(c + Vector3(0, 1.2, 0)) or fov < 55.0 or fov > 65.0:
			all_ok = false
		t += 0.05
	h.ok(min_r >= 13.0 - 1e-4 and max_r <= 19.0 + 1e-4, "radius within [13,19] (got %.2f..%.2f)" % [min_r, max_r])
	h.ok(max_r - min_r > 4.0, "radius actually breathes (%.2f..%.2f)" % [min_r, max_r])
	h.ok(min_h >= 6.0 - 1e-4 and max_h <= 9.0 + 1e-4, "height within [6,9] (got %.2f..%.2f)" % [min_h, max_h])
	h.ok(max_h - min_h > 2.0, "height bobs")
	h.ok(all_ok, "look = center+(0,1.2,0), fov in [55,65] for all t")
	# continuity: 50 ms step moves < 0.2 m (orbit speed ~1 m/s)
	h.ok(max_step < 0.2, "continuous: max move per 0.05 s = %.3f" % max_step)
	# deterministic
	var a := MC.orbit_pose(c, 12.345)
	var b := MC.orbit_pose(c, 12.345)
	h.ok((a.pos as Vector3).is_equal_approx(b.pos), "deterministic in t")
	# full revolution: horizontal direction repeats after PERIOD, and is opposite at PERIOD/2
	var d0: Vector3 = MC.orbit_pose(c, 0.0).pos - c
	var d1: Vector3 = MC.orbit_pose(c, MC.PERIOD).pos - c
	var dh: Vector3 = MC.orbit_pose(c, MC.PERIOD * 0.5).pos - c
	var a0 := atan2(d0.x, d0.z)
	var a1 := atan2(d1.x, d1.z)
	var ah := atan2(dh.x, dh.z)
	h.near(angle_difference(a0, a1), 0.0, 1e-4, "same bearing after one period")
	h.near(absf(angle_difference(a0, ah)), PI, 1e-4, "opposite bearing at half period")
	h.ok(MC.PERIOD >= 80.0 and MC.PERIOD <= 120.0, "period ~100 s")
	# bearing advances monotonically (no back-and-forth)
	var mono := true
	var pa := a0
	for i in range(1, 200):
		var di: Vector3 = MC.orbit_pose(c, i * 0.5).pos - c
		var ai := atan2(di.x, di.z)
		if angle_difference(pa, ai) <= 0.0:
			mono = false
		pa = ai
	h.ok(mono, "bearing advances monotonically")

	# safe_pos
	var flat := Callable(self, "_flat")
	var steep := Callable(self, "_steep")
	var hi := MC.safe_pos(Vector3(1, 20, 2), flat)
	h.ok(hi.is_equal_approx(Vector3(1, 20, 2)), "safe_pos leaves a high camera alone")
	var lo := MC.safe_pos(Vector3(16, 8, 0), steep)
	h.ok(lo.y >= 16.0 * 3.0 + 2.5 - 1e-4, "safe_pos lifts camera above steep hill (y=%.2f)" % lo.y)
	h.near(lo.x, 16.0, 1e-6, "safe_pos keeps x")
	h.near(lo.z, 0.0, 1e-6, "safe_pos keeps z")
	var worst := 1e9
	for i in 100:
		var p2: Vector3 = MC.safe_pos(MC.orbit_pose(c, i * 1.3).pos, steep)
		worst = minf(worst, p2.y - _steep(p2.x, p2.z))
	h.ok(worst >= 2.5 - 1e-4, "orbit+safe_pos always >= 2.5 m over steep ground (min %.2f)" % worst)
	# real terrain via static-function Callable (as main.gd will pass it)
	var tg: Callable = Terrain.ground
	h.ok(tg.is_valid(), "Terrain.ground usable as Callable")
	var tw := 1e9
	for i in 60:
		var cc := Vector3(i * 37.0 - 900.0, 0, i * -23.0 + 500.0)
		cc.y = Terrain.ground(cc.x, cc.z)
		var p3: Vector3 = MC.safe_pos(MC.orbit_pose(cc, i * 3.7).pos, tg)
		tw = minf(tw, p3.y - Terrain.ground(p3.x, p3.z))
	h.ok(tw >= 2.5 - 1e-4, "real terrain clearance >= 2.5 m (min %.2f)" % tw)

	# menu_frame blend
	var cur := Vector3(0, 2, 0)
	var curl := Vector3(0, 2, 5)
	var f0 := MC.menu_frame(cur, curl, c, 3.0, 0.0, flat)
	h.ok((f0.pos as Vector3).is_equal_approx(cur), "blend 0 keeps current camera")
	var f1 := MC.menu_frame(cur, curl, c, 3.0, 1.0, flat)
	var tgt := MC.safe_pos(MC.orbit_pose(c, 3.0).pos, flat)
	h.ok((f1.pos as Vector3).is_equal_approx(tgt), "blend >= 1 s is the orbit pose")
	var fm := MC.menu_frame(cur, curl, c, 3.0, 0.5, flat)
	var fmp: Vector3 = fm.pos
	h.ok(fmp.distance_to(cur) > 0.1 and fmp.distance_to(tgt) > 0.1, "mid-blend lies between")

	# shader (headless cannot compile GPU shaders: check the source text)
	var sh: Shader = MC.vignette_shader()
	h.ok(sh != null, "vignette_shader returns a Shader")
	var code := sh.code
	h.ok(code.contains("shader_type canvas_item"), "shader_type canvas_item")
	h.ok(code.contains("TIME"), "uses TIME")
	h.ok(code.contains("0.25") and code.contains("0.85"), "alpha .25 centre / .85 edges")
	var re := RegEx.new()
	re.compile("vec[234]\\s*\\(([^()]*)\\)")
	var intre := RegEx.new()
	intre.compile("(?<![\\w.])\\d+(?![\\d.\\w])")
	var bad: Array = []
	for m in re.search_all(code):
		if intre.search(m.get_string(1)) != null:
			bad.append(m.get_string())
	h.ok(bad.is_empty(), "no int literals in vec constructors: %s" % str(bad))
	# stricter: no bare int literal anywhere in the body
	var body := code.substr(code.find("\n"))
	h.ok(intre.search(body) == null, "no bare int literals in shader body")
	var mat := ShaderMaterial.new()
	mat.shader = sh
	h.ok(mat.shader == sh, "ShaderMaterial accepts it")

	h.finished = true
