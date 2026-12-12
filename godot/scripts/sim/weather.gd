## Day/night + weather (mundo.html ~2238-2274 updateSky / updateWeather, isNight 1889, hud clock and
## night message 1908-1910). Headless: computes the state the scene needs; it draws nothing.
##
## Time of day: world.gd already advances w.day_t in sim(dt) (dayT=(dayT+dt/DAY)%1, 20 % while paused).
## sky(w) returns the derived lighting values of updateSky. update(w, dt) runs updateWeather's state
## machine (it runs every frame, playing or not, like the reference) and the hud's dusk/dawn message.
##
## Weather state `wx` = {on, t, w, fl} lives in w.get_meta("wx"). The reference draws its timers with
## Math.random (NOT the seeded rnd stream), so this uses its own RandomNumberGenerator (meta "wx_rng")
## and never touches w.rnd; tests pass a `rand` Callable to make it deterministic.
## Gameplay effects: none in the reference (rain/snow/lightning/fireflies/fog are visual only; nothing
## in the sim reads wx). Lightning (wx.fl) is a screen flash, it does not strike anything.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DAY := 480.0
const FOG_DAY := Color8(0xa8, 0xb6, 0xc2)
const FOG_NIGHT := Color8(0x0a, 0x10, 0x1c)
const FOG_SET := Color8(0xc9, 0x8c, 0x63)
const FOG_RAIN := Color("#5c6469")
const FOG_SNOW := Color("#c8d0dc") # valor de referencia (test_weather); el tono por bioma lo pone main.gd


static func _rng(w) -> RandomNumberGenerator:
	if not w.has_meta("wx_rng"):
		var g := RandomNumberGenerator.new()
		g.randomize()
		w.set_meta("wx_rng", g)
	return w.get_meta("wx_rng")


static func _rand(w, rand: Callable) -> float:
	if rand.is_valid():
		return float(rand.call())
	return _rng(w).randf()


## const wx={on:false,t:100+Math.random()*120,w:0,fl:0}
static func state(w, rand: Callable = Callable()) -> Dictionary:
	if not w.has_meta("wx"):
		w.set_meta("wx", {"on": false, "t": 100.0 + _rand(w, rand) * 120.0, "w": 0.0, "fl": 0.0})
	return w.get_meta("wx")


static func reset(w, rand: Callable = Callable()) -> Dictionary:
	if w.has_meta("wx"):
		w.remove_meta("wx")
	return state(w, rand)


## function updateWeather(dt). `at` = camera position (the reference samples the biome at cam.position);
## defaults to the player position. Returns the exposed weather dictionary (also stored as meta "wx_out").
static func update(w, dt: float, rand: Callable = Callable(), at = null) -> Dictionary:
	var wx := state(w, rand)
	wx.t -= dt
	if wx.t <= 0:
		wx.on = not wx.on
		wx.t = (60.0 + _rand(w, rand) * 90.0) if wx.on else (150.0 + _rand(w, rand) * 200.0)
	var p: Vector3 = at if at != null else w.P.pos
	var bi := Terrain.biome(p.x, p.z)
	var want := 1.0 if wx.on and bi != "desierto" else 0.0
	var sn := bi == "tundra"
	wx.w += (want - wx.w) * minf(1.0, dt * 0.3)
	var ww: float = wx.w
	wx.fl = maxf(0.0, wx.fl - dt)
	if not sn and ww > 0.7 and _rand(w, rand) < dt * 0.06:
		wx.fl = 0.25
	night_msg(w)
	var out := info(w, bi)
	w.set_meta("wx_out", out)
	return out


## Values the scene applies (updateWeather's visual part, as data).
static func info(w, bi: String = "") -> Dictionary:
	var wx := state(w)
	if bi == "":
		bi = Terrain.biome(w.P.pos.x, w.P.pos.z)
	var sn := bi == "tundra"
	var ww: float = wx.w
	var fl: float = wx.fl
	return {
		"on": wx.on, "t": wx.t, "w": ww, "fl": fl, "biome": bi, "snow": sn,
		"rain_visible": not sn and ww > 0.01, "snow_visible": sn and ww > 0.01,
		"rain_opacity": ww * 0.42, "snow_opacity": ww * 0.9,
		"fall_speed": 2.6 if sn else 30.0, "drop_len": 0.0 if sn else 1.1,
		"sun_mul": 1.0 - 0.65 * ww, "hemi_mul": 1.0 - 0.3 * ww, "hemi_add": fl * 12.0 if fl > 0 else 0.0,
		"fog_tint": FOG_SNOW if sn else FOG_RAIN, "fog_tint_k": ww * 0.6,
		"fog_far": 330.0 - 180.0 * ww, "fog_near": 70.0 - 40.0 * ww, "wet": ww,
		"flash_opacity": fl * 1.6 if fl > 0 else 0.0,
		# fireflies: if(isNight()&&!sn&&bi!=='desierto'&&Math.random()<dt*(LOWGFX?6:14)) emit(...)
		"fireflies": w.is_night() and not sn and bi != "desierto", "firefly_rate": 14.0, "firefly_rate_low": 6.0,
	}


## The admin's /weather: clear → on=false,t=240; else on=true,t=180 and storm → w=1.
static func force(w, kind: String) -> void:
	var wx := state(w)
	if kind == "clear" or kind == "despejado":
		wx.on = false
		wx.t = 240.0
	else:
		wx.on = true
		wx.t = 180.0
		if kind == "storm" or kind == "tormenta":
			wx.w = 1.0


## hud(): if(wasNight!==null&&n!==wasNight)msg(n?'Cae la noche… salen los espectros':'Amanece');wasNight=n
static func night_msg(w) -> void:
	var n: bool = w.is_night()
	if w.has_meta("was_night") and bool(w.get_meta("was_night")) != n:
		w.msg("Cae la noche… salen los espectros" if n else "Amanece")
	w.set_meta("was_night", n)


## hud clock: tod=(dayT%1)*24 → "HH:MM"
static func clock(w) -> String:
	var tod: float = fmod(w.day_t, 1.0) * 24.0
	var hh := int(floor(tod))
	var mm := int(floor((tod - hh) * 60.0))
	return "%02d:%02d" % [hh, mm]


## updateSky's derived values (no state change: world.gd advances day_t).
static func sky(w) -> Dictionary:
	var th: float = (w.day_t - 0.25) * TAU
	var sd := Vector3(cos(th), sin(th), 0.35).normalized()
	var day := JS.smooth(-0.1, 0.18, sd.y)
	var set_ := 1.0 - JS.smooth(0.0, 0.35, absf(sd.y))
	var fog := FOG_NIGHT.lerp(FOG_DAY, day).lerp(FOG_SET, set_ * day * 0.45)
	return {
		"sun_dir": sd, "day": day, "set": set_,
		"stars_opacity": clampf(1.0 - day * 1.6, 0.0, 1.0),
		"cloud_color": Color(lerpf(0.12, 1.0, day) + set_ * 0.3 * day, lerpf(0.13, 0.97, day), lerpf(0.2, 0.95, day)),
		"cloud_opacity": lerpf(0.15, 0.32, day),
		"sun_color": Color(1.0, lerpf(0.55, 0.91, 1.0 - set_), lerpf(0.28, 0.72, 1.0 - set_)),
		"sun_intensity": 3.1 * day, "sun_shadow": day > 0.05,
		"moon_intensity": 0.45 * (1.0 - day),
		"hemi_intensity": 0.3 + 0.73 * day,
		"hemi_color": Color(lerpf(0.35, 0.75, day), lerpf(0.42, 0.85, day), lerpf(0.7, 1.0, day)),
		"fog_color": fog, "night": w.is_night(),
	}
