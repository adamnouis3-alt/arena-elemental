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

	# ---- clima realista ----
	# llovizna: llueve menos que una tormenta y no hay rayos
	var wl = World.new()
	wl.P.pos = Vector3(0, 3, 8)
	wl.day_t = 0.5
	Wx.force(wl, "llovizna")
	draws = 0
	for i in 60 * 30:
		Wx.update(wl, DT, R)
	var ol := Wx.info(wl)
	h.eq(ol.kind, "Llovizna", "drizzle name")
	h.near(ol.rain_opacity, Wx.state(wl).w * 0.42 * 0.4, 1e-9, "drizzle is 40 % of a storm")
	h.eq(draws, 0, "no lightning roll in drizzle")
	h.ok(ol.fog_far > 330.0 - 180.0 * Wx.state(wl).w, "drizzle keeps more visibility")
	h.ok(ol.cover > 0.6, "drizzle: cloudy sky (%f)" % ol.cover)
	h.ok(Wx.state(wl).hum > 0.5, "rain raises humidity")
	h.ok(Wx.hud_text(ol).begins_with("Llovizna · "), "hud text")
	# tormenta de arena en el desierto
	var wa = World.new()
	wa.P.pos = Vector3(dp.x, 5, dp.y)
	wa.day_t = 0.5
	Wx.force(wa, "arena")
	for i in 60 * 5:
		Wx.update(wa, DT, R)
	var oa := Wx.info(wa)
	h.eq(oa.kind, "Tormenta de arena", "sandstorm in the desert")
	h.near(oa.w, 0.0, 1e-9, "sandstorm is dry")
	h.ok(oa.fog_far < 80.0, "sandstorm: low visibility (%f)" % oa.fog_far)
	h.eq(oa.fog_tint, Wx.FOG_SAND, "sandstorm fog is sand coloured")
	h.ok(oa.wind > 0.7, "sandstorm: strong wind")
	# ventisca en la tundra
	var wb = World.new()
	wb.P.pos = Vector3(tp.x, 5, tp.y)
	Wx.force(wb, "ventisca")
	var ob := Wx.info(wb)
	h.eq(ob.kind, "Ventisca", "blizzard in the tundra")
	h.ok(ob.fog_far < 80.0, "blizzard: low visibility")
	# niebla matinal: pradera húmeda, de madrugada y sin lluvia
	var wm = World.new()
	wm.P.pos = Vector3(0, 3, 8)
	var wxm := Wx.state(wm, R)
	wxm.on = false
	wxm.t = 999.0
	wxm.hum = 0.9
	wm.day_t = 0.25
	for i in 60 * 60:
		Wx.update(wm, DT, R)
	h.ok(Wx.info(wm).mist > 0.5, "morning mist on a humid dawn (%f)" % Wx.info(wm).mist)
	h.eq(Wx.info(wm).kind, "Niebla", "mist name")
	wm.day_t = 0.55
	for i in 60 * 60:
		Wx.update(wm, DT, R)
	h.ok(Wx.info(wm).mist < 0.1, "mist lifts at midday")
	# temperatura: desierto al mediodía > pradera > tundra; el desierto se enfría mucho de noche
	var tw = World.new()
	tw.day_t = 0.625
	var td_: float = Wx.info(tw, "", Vector3(dp.x, 5, dp.y)).temp
	var tp_: float = Wx.info(tw, "", Vector3(0, 3, 8)).temp
	var tt_: float = Wx.info(tw, "", Vector3(tp.x, 5, tp.y)).temp
	h.ok(td_ > tp_ and tp_ > tt_, "temp desert %f > meadow %f > tundra %f" % [td_, tp_, tt_])
	tw.day_t = 0.125
	var tdn: float = Wx.info(tw, "", Vector3(dp.x, 5, dp.y)).temp
	h.ok(td_ - tdn > 15.0, "desert night much colder (%f → %f)" % [td_, tdn])
	h.ok(tt_ < 0.0, "tundra below zero")

	# ---- más climas ----
	# el rayo de la tormenta cae en un punto cercano (se dibuja en main.gd)
	h.ok(Vector2(wx.strike.x, wx.strike.z).distance_to(Vector2(w.P.pos.x, w.P.pos.z)) <= 153.0, "lightning strike point near the player")
	# nieve en la montaña: misma pradera pero a 200 m de altura
	var wmo = World.new()
	wmo.P.pos = Vector3(0, 3, 8)
	Wx.force(wmo, "lluvia")
	Wx.state(wmo).w = 1.0
	var omo := Wx.info(wmo, "", Vector3(0, 200, 8))
	h.eq(omo.snow_visible, true, "it snows high in the mountains")
	h.eq(omo.kind, "Nevada", "mountain snow name")
	h.eq(Wx.info(wmo).kind, "Lluvia", "rain down in the meadow")
	# granizo en una tormenta muy fuerte
	Wx.force(wmo, "granizo")
	h.eq(Wx.info(wmo).kind, "Granizo", "hail name")
	h.ok(Wx.info(wmo).hail > 0.5, "hail visible")
	# calor extremo en el desierto por la tarde
	var whe = World.new()
	whe.P.pos = Vector3(dp.x, 5, dp.y)
	whe.day_t = 0.62
	Wx.force(whe, "calor")
	h.eq(Wx.info(whe).kind, "Calor extremo", "heat wave name")
	h.eq(Wx.info(whe).fog_tint, Wx.FOG_HEAT, "heat haze tint")
	# aurora boreal: noche despejada en la tundra
	var wau = World.new()
	wau.P.pos = Vector3(tp.x, 5, tp.y)
	wau.day_t = 0.0
	h.ok(Wx.info(wau).aurora > 0.8, "aurora on a clear tundra night")
	h.eq(Wx.info(wau).kind, "Aurora boreal", "aurora name")
	wau.day_t = 0.5
	h.near(Wx.info(wau).aurora, 0.0, 1e-6, "no aurora by day")
	# vendaval tras un frente fuerte
	var wvi = World.new()
	wvi.P.pos = Vector3(0, 3, 8)
	wvi.day_t = 0.5
	var wxv := Wx.state(wvi, R)
	wxv.on = true
	wxv.sev = 0.8
	wxv.t = 0.0
	seq = [0.5]
	Wx.update(wvi, DT, R)
	h.ok(float(wxv.gust) > 40.0, "gusts after a strong front")
	for i in 60 * 15:
		Wx.update(wvi, DT, R)
	h.eq(Wx.info(wvi).kind, "Viento fuerte", "strong wind name")
	# tornado: te arrastra en espiral si estás cerca (solo con peligros activados)
	var wto = World.new()
	wto.P.pos = Vector3(0, 3, 8)
	wto.set_meta("wx_hazards", true)
	Wx.force(wto, "tornado")
	var tor: Dictionary = Wx.state(wto).tor
	tor.x = wto.P.pos.x + 12.0
	tor.z = wto.P.pos.z
	tor.a = 1.0
	var v0: Vector3 = wto.P.vel
	Wx.update(wto, 0.1, R)
	h.ok(wto.P.vel.distance_to(v0) > 0.3, "tornado drags the player")
	h.eq(Wx.info(wto).kind, "Tornado", "tornado name")
	h.eq(Wx.info(wto).tornado.size(), 3, "tornado exposed to the scene")
	var wnh = World.new() # sin la meta de peligros no arrastra a nadie
	wnh.P.pos = Vector3(0, 3, 8)
	Wx.force(wnh, "tornado")
	Wx.state(wnh).tor.x = 12.0
	Wx.state(wnh).tor.z = 8.0
	Wx.state(wnh).tor.a = 1.0
	Wx.update(wnh, 0.1, R)
	h.eq(wnh.P.vel, Vector3.ZERO, "no hazards without wx_hazards")
	# botones de la consola: los climas de otro bioma se ven donde estés (aquí, en la pradera)
	var wfo = World.new()
	wfo.P.pos = Vector3(0, 3, 8)
	wfo.day_t = 0.5
	for pair in [["nieve", "Nevada"], ["ventisca", "Ventisca"], ["arena", "Tormenta de arena"], ["aguanieve", "Aguanieve"], ["calor", "Calor extremo"]]:
		Wx.force(wfo, pair[0])
		for i in 60 * 20:
			Wx.update(wfo, DT, R)
		h.eq(Wx.info(wfo).kind, pair[1], "/weather %s works in the meadow" % pair[0])
	Wx.force(wfo, "aurora")
	Wx.state(wfo).w = 0.0
	h.ok(wfo.is_night(), "/weather aurora makes it night")
	h.eq(Wx.info(wfo).kind, "Aurora boreal", "/weather aurora works in the meadow")
	Wx.force(wfo, "clear")
	h.eq(Wx.state(wfo).bio_t, 0.0, "clear ends the forced biome")
	# tormenta eléctrica: un rayo por segundo más o menos
	var wst = World.new()
	wst.P.pos = Vector3(0, 3, 8)
	Wx.force(wst, "storm")
	var flashes := 0
	for i in 60 * 30:
		var before: float = Wx.state(wst).strike_t
		Wx.update(wst, DT)
		if float(Wx.state(wst).strike_t) > before + 0.1:
			flashes += 1
	h.ok(flashes >= 15 and flashes <= 50, "about one strike per second (%d in 30 s)" % flashes)
	# la nieve cuaja en el suelo y luego se funde dejándolo mojado
	var wsn = World.new()
	wsn.P.pos = Vector3(0, 3, 8)
	Wx.force(wsn, "nieve")
	Wx.state(wsn).w = 1.0
	for i in 60 * 40:
		Wx.update(wsn, DT, R)
	h.ok(Wx.info(wsn).snow_ground > 0.6, "snow settles on the ground (%f)" % Wx.info(wsn).snow_ground)
	h.ok(Wx.state(wsn).ice > 0.5, "water freezes in the cold (%f)" % Wx.state(wsn).ice)
	for i in 60 * 30:
		Wx.update(wsn, DT, R)
	h.near(wsn.cols.ice_y, Wx.ICE_Y, 1e-9, "thick ice can be walked on")
	h.near(wsn.cols.ground_at(0, 8, 5), maxf(Terrain.ground(0, 8), Wx.ICE_Y), 1e-9, "dry land unchanged by the ice")
	Wx.force(wsn, "calor") # deshielo
	for i in 60 * 120:
		Wx.update(wsn, DT, R)
	h.ok(Wx.state(wsn).snow_acc < 0.6, "snow melts in the heat (%f)" % Wx.state(wsn).snow_acc)
	h.ok(Wx.state(wsn).ice < Wx.ICE_WALK, "ice melts")
	h.eq(wsn.cols.ice_y, -INF, "melted ice: you swim again")
	# la lluvia moja el suelo y hace charcos
	var wr = World.new()
	wr.P.pos = Vector3(0, 3, 8)
	wr.day_t = 0.5
	Wx.force(wr, "lluvia")
	Wx.state(wr).w = 1.0
	for i in 60 * 30:
		Wx.update(wr, DT, R)
	h.ok(Wx.info(wr).wet_ground > 0.5, "rain wets the ground (%f)" % Wx.info(wr).wet_ground)
	# un clima cada vez: el nuevo quita lo que quede del anterior
	var wu = World.new()
	wu.P.pos = Vector3(0, 3, 8)
	wu.day_t = 0.5
	Wx.force(wu, "tornado")
	for i in 60 * 5: Wx.update(wu, DT, R)
	h.eq(Wx.info(wu).hail, 0.0, "tornado without hail")
	h.eq(Wx.electric(Wx.state(wu)), false, "tornado without lightning")
	for k in ["niebla", "arena", "viento", "calor", "nieve", "clear"]:
		Wx.force(wu, k)
		for i in 60 * 6: Wx.update(wu, DT, R)
		var ou: Dictionary = Wx.info(wu)
		var on := 0
		for v in [ou.mist > 0.3, ou.sand > 0.3, ou.heat > 0.3, not ou.tornado.is_empty(), ou.hail > 0.3, ou.rain_visible and ou.w > 0.3, ou.snow_visible and ou.w > 0.3, Wx.state(wu).gust > 0.0]:
			on += int(v)
		h.eq(on, 0 if k == "clear" else 1, "only one weather at a time after /weather %s" % k)
	h.near(Wx.info(wu).snow_ground, 0.0, 1e-6, "the snow of the previous weather is gone")
	# se entra con sol y cada 5 minutos se alterna clima al azar y sol
	var wj = World.new()
	wj.P.pos = Vector3(0, 3, 8)
	wj.day_t = 0.3
	wj.playing = true
	wj.P.adm.god = true
	wj.set_meta("wx_hazards", true)
	Wx.update(wj, DT)
	h.eq(Wx.state(wj).ki, 0, "the game starts sunny")
	var seq := []
	for hour in 6:
		for i in int(Wx.TURN * 10.0) + 1: Wx._hourly(wj, Wx.state(wj), 0.1)
		seq.append(int(Wx.state(wj).ki))
	h.ok(seq[0] > 0 and seq[2] > 0 and seq[4] > 0, "random weather every other turn %s" % str(seq))
	h.ok(seq[1] == 0 and seq[3] == 0 and seq[5] == 0, "sun in between %s" % str(seq))
	h.ok(seq[0] != seq[2] and seq[2] != seq[4], "never the same weather twice in a row")
	Wx.force(wj, "fog") # cada clima dura los 5 minutos enteros
	for i in 280 * 10: Wx.update(wj, 0.1)
	h.eq(Wx.info(wj).kind, "Niebla", "the weather lasts the whole turn")
	Wx.force(wj, "snow")
	for i in 280 * 10: Wx.update(wj, 0.1)
	h.ok(Wx.info(wj).snow_visible and Wx.info(wj).w > 0.9, "snow lasts the whole turn")
	# cada clima, donde pega: nieve en las cumbres, no en la pradera; lluvia, en todas partes
	var wz = World.new()
	wz.day_t = 0.5
	for zn in Wx.BY_ZONE:
		var od: Dictionary = Wx.odds(wz, zn)
		for k in Wx.ANYWHERE: h.ok(od.has(k), "%s can happen in %s" % [k, zn])
		for k in od: h.ok(k in Wx.HOURLY, "%s is a known weather" % k)
		h.eq(od.has("aurora"), false, "no aurora by day in %s" % zn)
	h.eq(Wx.zone(tp.x, tp.y), "cumbres", "tundra counts as snow country")
	h.eq(Wx.zone(dp.x, dp.y), "arena", "desert counts as sand country")
	var cnt := {}
	for i in 3000:
		var a := Wx._draw(wz, "cumbres", "")
		var b := Wx._draw(wz, "pradera", "")
		cnt["c" + a] = int(cnt.get("c" + a, 0)) + 1
		cnt["p" + b] = int(cnt.get("p" + b, 0)) + 1
	h.ok(int(cnt.get("csnow", 0)) + int(cnt.get("cblizzard", 0)) > 1300, "snow is what falls most on the peaks %s" % str(cnt))
	h.ok(not cnt.has("psnow") and not cnt.has("pblizzard") and not cnt.has("csand"), "no snow in the meadow, no sand on the peaks")
	# bajar de la nieve a la pradera: pasa a llover, y conserva el tiempo que le quedaba
	Wx.force(wj, "snow")
	Wx.state(wj).auto = true
	Wx.state(wj).hour = 200.0
	for i in 60: Wx._hourly(wj, Wx.state(wj), 0.1)
	h.eq(Wx.HOURLY[Wx.state(wj).ki], "snow", "the weather does not flip at the edge of a zone")
	for i in 40: Wx._hourly(wj, Wx.state(wj), 0.1)
	h.eq(Wx.HOURLY[Wx.state(wj).ki], "rain", "down in the meadow the snow becomes rain")
	h.ok(Wx.state(wj).hour < 195.0, "and keeps its remaining time")
	# el tornado te sube un poco, te suelta y deja de seguirte
	var wq = World.new()
	wq.P.pos = Vector3(0, 3, 8)
	wq.playing = true
	wq.P.adm.god = true
	wq.set_meta("wx_hazards", true)
	wq.set_meta("wx_fixed", true)
	Wx.force(wq, "tornado")
	var tq: Dictionary = Wx.state(wq).tor
	tq.x = wq.P.pos.x + 3.0
	tq.z = wq.P.pos.z
	tq.a = 1.0
	var up := 0.0
	for i in 60 * 3:
		Wx.update(wq, DT)
		up = maxf(up, wq.P.vel.y)
	h.ok(up > 4.0 and up < 8.0, "the tornado lifts you a little (%.1f)" % up)
	h.ok(bool(tq.get("let_go", false)) and float(tq.free) > 5.0, "the tornado lets you go and stops chasing")
	h.finished = true
