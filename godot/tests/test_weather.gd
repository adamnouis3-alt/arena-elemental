## Day/night + weather (mundo.html ~2238-2274, isNight 1889, hud 1908-1910): wx state machine with a
## scripted Math.random, intensity ramp, desert (no rain) / tundra (snow, no lightning), lightning flash,
## fireflies flag, dusk/dawn messages, clock, sky values; weather never touches the seeded rnd stream.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Wx := preload("res://scripts/sim/weather.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0

var seq: Array = []
var draws := 0


func rnd() -> float:
	draws += 1
	return seq.pop_front() if seq.size() else 0.999


func find_biome(b: String) -> Vector2:
	for r in range(110, 300, 10):
		for k in 72:
			var a := k * TAU / 72.0
			var x := sin(a) * r
			var z := cos(a) * r
			if Terrain.biome(x, z) == b:
				return Vector2(x, z)
	return Vector2(INF, INF)


func run(h) -> void:
	var R := Callable(self, "rnd")
	var w = World.new()
	w.P.pos = Vector3(0, 3, 8) # pradera (d<100)
	seq = [0.5]
	var wx := Wx.state(w, R)
	h.near(wx.t, 160.0, 1e-9, "initial t = 100+r*120")
	h.eq(wx.on, false, "starts clear")
	h.eq(draws, 1, "one draw for the initial timer")

	# clear → rain after t runs out; new t = 60 + r*90
	wx.t = 0.01
	seq = [0.2]
	var o := Wx.update(w, 0.02, R)
	h.eq(wx.on, true, "timer expiry toggles to rain")
	h.near(wx.t, 60.0 + 0.2 * 90.0, 1e-9, "rain lasts 60+r*90")
	h.near(wx.w, 0.02 * 0.3, 1e-9, "w ramps by (want-w)*min(1,dt*.3)")
	h.eq(o.rain_visible, false, "w ≤ .01 → rain not visible yet")
	# ramp up: after enough time w → 1
	draws = 0
	for i in 60 * 30:
		Wx.update(w, DT, R)
	h.ok(wx.w > 0.99, "w reaches ~1 after 30 s (%f)" % wx.w)
	h.ok(draws > 0, "lightning roll happens only when !snow && w>.7")
	o = Wx.info(w)
	h.eq(o.rain_visible, true, "rain visible in pradera")
	h.eq(o.snow_visible, false, "no snow in pradera")
	h.near(o.rain_opacity, wx.w * 0.42, 1e-9, "rain opacity w*.42")
	h.near(o.fog_far, 330 - 180 * wx.w, 1e-9, "fog far 330-180w")
	h.near(o.fog_near, 70 - 40 * wx.w, 1e-9, "fog near 70-40w")
	h.near(o.sun_mul, 1 - 0.65 * wx.w, 1e-9, "sun ×(1-.65w)")
	h.near(o.hemi_mul, 1 - 0.3 * wx.w, 1e-9, "hemi ×(1-.3w)")

	# lightning: r < dt*.06 → fl=.25, decays by dt
	seq = [0.0]
	Wx.update(w, DT, R)
	h.near(wx.fl, 0.25, 1e-9, "lightning flash fl=.25")
	h.near(Wx.info(w).flash_opacity, 0.4, 1e-9, "flash opacity fl*1.6")
	h.near(Wx.info(w).hemi_add, 3.0, 1e-9, "hemi += fl*12")
	seq = [0.5]
	Wx.update(w, 0.1, R)
	h.near(wx.fl, 0.15, 1e-9, "flash decays by dt")
	seq = [0.5]
	h.ok(0.5 >= 0.1 * 0.06, "sanity")
	Wx.update(w, 0.1, R)
	h.near(wx.fl, 0.05, 1e-9, "no new flash when r >= dt*.06")

	# rain → clear: new t = 150 + r*200
	wx.t = 0.0
	seq = [0.25, 0.999]
	Wx.update(w, DT, R)
	h.eq(wx.on, false, "rain ends")
	h.near(wx.t, 150 + 0.25 * 200, 1e-9, "clear lasts 150+r*200")
	var w_before: float = wx.w
	Wx.update(w, DT, R)
	h.ok(wx.w < w_before, "w ramps down when clear")

	# desert: on but want 0
	var dp := find_biome("desierto")
	h.ok(dp.x != INF, "found a desert point")
	var wd = World.new()
	wd.P.pos = Vector3(dp.x, 5, dp.y)
	seq = [0.5]
	var wxd := Wx.state(wd, R)
	wxd.on = true
	wxd.t = 999.0
	for i in 600:
		Wx.update(wd, DT, R)
	h.near(wxd.w, 0.0, 1e-12, "no rain in the desert")
	h.eq(Wx.info(wd).fireflies, false, "no fireflies in the desert")

	# tundra: snow, never lightning
	var tp := find_biome("tundra")
	h.ok(tp.x != INF, "found a tundra point")
	var wt = World.new()
	wt.P.pos = Vector3(tp.x, 5, tp.y)
	seq = [0.5]
	var wxt := Wx.state(wt, R)
	wxt.on = true
	wxt.t = 999.0
	wxt.w = 1.0
	draws = 0
	seq = []
	for i in 600:
		Wx.update(wt, DT, R)
	h.eq(draws, 0, "no lightning roll in snow")
	var ot := Wx.info(wt)
	h.eq(ot.snow_visible, true, "snow visible in tundra")
	h.eq(ot.rain_visible, false, "no rain lines in tundra")
	h.near(ot.snow_opacity, wxt.w * 0.9, 1e-9, "snow opacity w*.9")
	h.near(ot.fall_speed, 2.6, 1e-9, "snow falls at 2.6")
	h.eq(ot.fog_tint, Color("#c8d0dc"), "snow fog tint") # el de mundo.html (weather.gd FOG_SNOW)

	# admin force
	Wx.force(w, "storm")
	h.eq(wx.on, true, "/weather storm on")
	h.near(wx.t, 180.0, 1e-9, "/weather storm t=180")
	h.near(wx.w, 1.0, 1e-9, "/weather storm w=1")
	Wx.force(w, "clear")
	h.eq(wx.on, false, "/weather clear off")
	h.near(wx.t, 240.0, 1e-9, "/weather clear t=240")

	# weather never consumed the seeded stream
	var w5 = World.new()
	var ref_next: float = w5.r()
	var w6 = World.new()
	for i in 300:
		Wx.update(w6, DT)
	h.near(w6.r(), ref_next, 0.0, "weather does not draw from w.rnd")

	# day/night
	var wn = World.new()
	wn.day_t = 0.70
	h.eq(wn.is_night(), false, "dayT .70 is day (sin<-.06 rule)")
	Wx.night_msg(wn)
	h.eq(wn.msgs.size(), 0, "first check only records wasNight")
	wn.day_t = 0.85
	h.eq(wn.is_night(), true, "dayT .85 is night")
	Wx.night_msg(wn)
	h.eq(wn.last_msg(), "Cae la noche… salen los espectros", "dusk message")
	Wx.night_msg(wn)
	h.eq(wn.msgs.size(), 1, "no repeat while still night")
	h.eq(Wx.info(wn).fireflies, true, "fireflies at night in pradera")
	wn.day_t = 0.38
	Wx.night_msg(wn)
	h.eq(wn.last_msg(), "Amanece", "dawn message")
	h.eq(Wx.info(wn).fireflies, false, "no fireflies by day")
	# night boundaries: sin((t-.25)*2π) = -.06
	var tb := 0.75 + asin(0.06) / TAU
	wn.day_t = tb - 0.001
	h.eq(wn.is_night(), false, "just before the dusk boundary (.75+asin(.06)/2π) is day")
	wn.day_t = tb + 0.001
	h.eq(wn.is_night(), true, "just after the dusk boundary is night")
	var td := 0.25 - asin(0.06) / TAU
	wn.day_t = td - 0.001
	h.eq(wn.is_night(), true, "just before the dawn boundary (.25-asin(.06)/2π) is night")
	wn.day_t = td + 0.001
	h.eq(wn.is_night(), false, "just after the dawn boundary is day")
	# day advances 1/DAY per second via world.sim (time at 20 % when not playing)
	var ws = World.new()
	ws.spawning = false
	ws.day_t = 0.3
	ws.playing = false
	ws.sim(10.0)
	h.near(ws.day_t, 0.3 + 2.0 / 480.0, 1e-12, "paused: dt*.2/480")
	# clock
	wn.day_t = 0.5
	h.eq(Wx.clock(wn), "12:00", "clock 12:00")
	wn.day_t = 0.75
	h.eq(Wx.clock(wn), "18:00", "clock 18:00")
	wn.day_t = 0.6
	h.eq(Wx.clock(wn), "14:23", "clock .6 → 14:23 (IEEE .6*24=14.3999…, same as JS)")
	# sky
	wn.day_t = 0.5 # noon-ish: sun high
	var sk := Wx.sky(wn)
	h.near(sk.day, 1.0, 1e-9, "noon day=1")
	h.near(sk.sun_intensity, 3.1, 1e-9, "sun 3.1*day")
	h.near(sk.moon_intensity, 0.0, 1e-9, "moon .45*(1-day)")
	h.near(sk.hemi_intensity, 1.03, 1e-9, "hemi .3+.73*day")
	h.near(sk.stars_opacity, 0.0, 1e-9, "no stars at noon")
	wn.day_t = 0.0
	sk = Wx.sky(wn)
	h.near(sk.day, 0.0, 1e-9, "midnight day=0")
	h.near(sk.stars_opacity, 1.0, 1e-9, "stars at midnight")
	h.eq(sk.sun_shadow, false, "no sun shadow at night")
	h.finished = true
