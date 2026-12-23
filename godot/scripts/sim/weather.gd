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
##
## Clima realista (no está en la referencia): cada frente tiene una severidad `sev` (0..1, se sortea al
## empezar) y cada bioma la convierte en su propio tiempo:
##   pradera   llovizna (<.35) · lluvia · tormenta con rayos (≥.75)
##   tundra    nevada · ventisca (≥.75: viento fuerte, casi sin visibilidad)
##   desierto  no llueve; con sev ≥ .55 se levanta una tormenta de arena
## Además: las nubes se acumulan antes de que llueva y se abren despacio después (`cov`), la humedad (`hum`)
## sube con la lluvia y de madrugada forma niebla matinal en la pradera (`mist`), el viento (`wind`) depende
## del frente e inclina la lluvia, y la temperatura en °C sale del bioma, la hora, la altitud y el tiempo.
## Todo es determinista salvo el sorteo de `sev` (un número más al cambiar a mal tiempo).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const WxFx := preload("res://scripts/sim/weather_effects.gd")

const DAY := 480.0
const FOG_DAY := Color8(0xa8, 0xb6, 0xc2)
const FOG_NIGHT := Color8(0x0a, 0x10, 0x1c)
const FOG_SET := Color8(0xc9, 0x8c, 0x63)
const FOG_RAIN := Color("#5c6469")
const FOG_SNOW := Color("#c8d0dc") # valor de referencia (test_weather); el tono por bioma lo pone main.gd
const FOG_MIST := Color("#c3cbd3")
const FOG_SAND := Color("#7d5530") # polvo marrón: casi no se ve a 40 m
const FOG_BLIZZ := Color("#dde4ec")
const SEV_RAIN := 0.35 # por debajo: llovizna
const SEV_STORM := 0.75 # tormenta eléctrica / ventisca
const SEV_SAND := 0.55 # tormenta de arena en el desierto
const SEV_HAIL := 0.85 # tormenta con granizo
const SEV_TORNADO := 0.93 # supercélula: puede formar un tornado en la pradera
const FOG_HEAT := Color("#e6d0a4")
## Peligros (rayos que caen cerca, tornado que te arrastra): solo en la partida de verdad, que pone la
## meta "wx_hazards" (main.gd); las pruebas y el anfitrión sin ventana no los sufren.
const STRIKE_HURT_R := 7.0
const TORNADO_R := 30.0
const HOURLY := ["clear", "drizzle", "rain", "storm", "hail", "tornado", "sleet", "fog", "wind", "heat", "snow", "blizzard", "sand", "aurora"] # climas del sorteo (_hourly); el índice viaja por red: lo nuevo, al final
const TORNADO_HOLD := 1.4 # segundos que te sube el tornado antes de soltarte
const TORNADO_FREE := 15.0 # y los que tarda en poder volver a arrastrarte
const TURN := 300.0 # segundos reales que dura cada clima (y cada rato de sol) antes de cambiar solo
const ANYWHERE := {"drizzle": 2.0, "rain": 3.0, "storm": 2.0, "wind": 2.0, "tornado": 1.5} # pasan en todo el mapa
const BY_ZONE := { # y estos, donde pasarían de verdad (peso en el sorteo; si no está, no sale)
	"cumbres": {"snow": 9.0, "blizzard": 7.0, "aurora": 8.0, "sleet": 1.5, "fog": 2.0},
	"laderas": {"sleet": 4.0, "fog": 3.0, "hail": 3.0, "snow": 1.5, "aurora": 3.0},
	"agua": {"fog": 9.0, "hail": 1.0},
	"arena": {"sand": 9.0, "heat": 7.0, "fog": 1.0},
	"pradera": {"heat": 5.0, "hail": 3.0, "fog": 1.5}}
const LEAVE := {"snow": "rain", "blizzard": "storm", "sleet": "rain", "hail": "storm", "sand": "wind", "heat": "clear", "aurora": "clear"} # en qué queda al irte a una zona donde no pega
const LEAVE_T := 8.0 # segundos en la otra zona antes de cambiar (que no salte al rozar el borde)
const HAIL_I := 4 # "hail" en HOURLY
const ES := {"despejado": "clear", "llovizna": "drizzle", "lluvia": "rain", "tormenta": "storm", "electrica": "storm", "eléctrica": "storm", "granizo": "hail",
	"aguanieve": "sleet", "niebla": "fog", "viento": "wind", "vendaval": "wind", "calor": "heat", "calima": "heat", "nieve": "snow", "ventisca": "blizzard", "sandstorm": "sand", "arena": "sand"}
const THAW := 0.25 # al cambiar de clima, la nieve, el hielo o los charcos del anterior se van en unos 4 s
const STRIKE_RATE := 1.0 # rayos por segundo en una tormenta eléctrica (de media)
const ICE_Y := -0.05 # superficie del hielo (el agua está a 0)
const ICE_WALK := 0.75 # hielo bastante grueso para andar por encima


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
		w.set_meta("wx", {"on": false, "t": 100.0 + _rand(w, rand) * 120.0, "w": 0.0, "fl": 0.0,
			"sev": 0.5, "hum": 0.35, "cov": 0.25, "mist": 0.0, "sand": 0.0, "wind": 0.2, "fog_hold": 0.0,
			"gust": 0.0, "heat_hold": 0.0, "aurora_hold": 0.0, "strike": Vector3.ZERO, "strike_t": 0.0,
			"tor": null, "tor_cd": 0.0, "tor_hit": 0.0, "bio": "", "bio_t": 0.0, "sleet_t": 0.0,
			"snow_acc": 0.0, "wet_acc": 0.0, "ice": 0.0, "thaw": 0.0, "dry": 0.0, "hour": -1.0, "ki": -1, "last": "", "auto": false, "away": 0.0})
	return w.get_meta("wx")


## Consola: /weather snow|blizzard|sand|heat hacen ese tiempo aquí mismo un rato (como si fuera tundra o desierto).
static func _bio(wx: Dictionary, bi: String) -> String:
	return String(wx.bio) if float(wx.get("bio_t", 0.0)) > 0.0 else bi


## Dirección del viento: cada frente trae la suya y gira despacio con el día.
static func wind_dir(w, wx: Dictionary) -> Vector2:
	var wa: float = float(wx.sev) * TAU * 7.3 + w.day_t * 0.6
	return Vector2(sin(wa), cos(wa))


## Cuánta agua cae según la severidad: llovizna .4, lluvia .7, tormenta 1.
static func rain_k(sev: float) -> float:
	return 1.0 if sev >= SEV_STORM else (0.7 if sev >= SEV_RAIN else 0.4)


static func reset(w, rand: Callable = Callable()) -> Dictionary:
	if w.has_meta("wx"):
		w.remove_meta("wx")
	return state(w, rand)


## function updateWeather(dt). `at` = camera position (the reference samples the biome at cam.position);
## defaults to the player position. Returns the exposed weather dictionary (also stored as meta "wx_out").
static func update(w, dt: float, rand: Callable = Callable(), at = null) -> Dictionary:
	var wx := state(w, rand)
	_hourly(w, wx, dt)
	wx.t -= dt
	if wx.t <= 0:
		wx.on = not wx.on
		wx.t = (60.0 + _rand(w, rand) * 90.0) if wx.on else (150.0 + _rand(w, rand) * 200.0)
		if wx.on:
			wx.sev = _rand(w, rand) # severidad del nuevo frente
		elif float(wx.sev) >= 0.6:
			wx.gust = 40.0 + float(wx.sev) * 30.0 # tras un frente fuerte queda un rato de vendaval
	var p: Vector3 = at if at != null else w.P.pos
	wx.bio_t = maxf(0.0, float(wx.bio_t) - dt)
	wx.sleet_t = maxf(0.0, float(wx.sleet_t) - dt)
	var bi := _bio(wx, Terrain.biome(p.x, p.z))
	var want := 1.0 if wx.on and bi != "desierto" else 0.0
	var sn := bi == "tundra"
	wx.w += (want - wx.w) * minf(1.0, dt * 0.3)
	var ww: float = wx.w
	var sev: float = wx.sev
	wx.fl = maxf(0.0, wx.fl - dt)
	# solo las tormentas de verdad tienen rayos
	if not sn and ww > 0.7 and electric(wx) and _rand(w, rand) < dt * STRIKE_RATE:
		wx.fl = 0.25
		_strike(w, wx, p)
	wx.strike_t = maxf(0.0, float(wx.strike_t) - dt)
	# tormenta de arena: el frente llega al desierto como viento seco
	var ws := 1.0 if wx.on and bi == "desierto" and sev >= SEV_SAND else 0.0
	wx.sand += (ws - float(wx.sand)) * minf(1.0, dt * 0.25)
	# nubes: el cielo se va cubriendo en los últimos 45 s antes del frente y se abre despacio después
	var cv: float
	if wx.on:
		cv = 0.72 + 0.28 * sev
	else:
		cv = 0.15 + 0.3 * float(wx.hum) + 0.5 * JS.smooth(45.0, 0.0, float(wx.t))
	if bi == "desierto" and float(wx.sand) < 0.05:
		cv *= 0.35 # cielo del desierto casi siempre limpio
	wx.cov += (cv - float(wx.cov)) * minf(1.0, dt * 0.08)
	# humedad: sube con la lluvia, baja sola (rápido en el desierto)
	if not sn and ww > 0.05:
		wx.hum += (1.0 - float(wx.hum)) * minf(1.0, dt * 0.05 * ww * rain_k(sev))
	else:
		wx.hum = maxf(0.0, float(wx.hum) - dt * (0.02 if bi == "desierto" else 0.0015))
	# niebla matinal: madrugada (≈02:30–08:30) sin lluvia, en la pradera y con humedad
	var f: float = fmod(w.day_t, 1.0)
	var dawn := JS.smooth(0.1, 0.19, f) * JS.smooth(0.36, 0.27, f)
	var mt := 0.0
	if not wx.on and bi == "pradera":
		mt = clampf(float(wx.hum) * 1.5 - 0.25, 0.0, 1.0) * dawn
	wx.fog_hold = maxf(0.0, float(wx.fog_hold) - dt)
	if float(wx.fog_hold) > 0.0:
		mt = 1.0 # /weather niebla
	wx.mist += (mt - float(wx.mist)) * minf(1.0, dt * 0.05)
	# viento: brisa según las nubes; los frentes soplan más cuanto más severos son
	wx.gust = maxf(0.0, float(wx.gust) - dt)
	wx.heat_hold = maxf(0.0, float(wx.heat_hold) - dt)
	wx.aurora_hold = maxf(0.0, float(wx.aurora_hold) - dt)
	var wt := 0.12 + 0.2 * float(wx.cov) + ((0.25 + 0.7 * sev) if wx.on else 0.0) + (0.65 if float(wx.gust) > 0.0 else 0.0)
	wx.wind += (clampf(wt, 0.0, 1.0) - float(wx.wind)) * minf(1.0, dt * 0.2)
	_tornado(w, wx, dt, bi, p)
	night_msg(w)
	var out := info(w, bi, p)
	_accumulate(w, wx, dt, out)
	w.set_meta("wx_out", out)
	WxFx.tick(w, wx, out, dt) # efectos en jugadores y criaturas (solo en la partida de verdad)
	return out


## Suelo: la nieve cuaja si nieva bajo cero y se funde (dejándolo mojado) con calor; la lluvia moja y forma
## charcos que se secan despacio (rápido al sol del desierto); ríos y lagos se hielan bajo cero y aguantan
## el peso del jugador cuando el hielo es grueso (collision.gd ice_y).
static func _accumulate(w, wx: Dictionary, dt: float, o: Dictionary) -> void:
	var tc: float = o.temp
	var ww: float = wx.w
	if o.snow_visible and tc < 0.5:
		wx.snow_acc = minf(1.0, float(wx.snow_acc) + dt * 0.025 * ww * (1.0 + float(o.blizzard)))
	elif tc > 1.0:
		var melt := minf(float(wx.snow_acc), dt * 0.003 * minf(tc, 15.0))
		wx.snow_acc = float(wx.snow_acc) - melt
		wx.wet_acc = minf(1.0, float(wx.wet_acc) + melt * 0.8) # nieve fundida: barro y charcos
	if o.rain_visible:
		wx.wet_acc = minf(1.0, float(wx.wet_acc) + dt * 0.035 * float(o.rain_k) * ww)
	else:
		var dry := 0.002 + 0.0004 * maxf(0.0, tc) * (1.0 - float(o.cover)) # el sol y el calor secan
		if o.biome == "desierto":
			dry *= 4.0
		wx.wet_acc = maxf(0.0, float(wx.wet_acc) - dt * dry)
	if tc < 0.0:
		wx.ice = minf(1.0, float(wx.ice) + dt * (0.02 * clampf(-tc / 6.0, 0.2, 1.0) + (0.05 * ww if o.snow_visible else 0.0))) # nevando, ríos y lagos se cuajan en segundos
	else:
		wx.ice = maxf(0.0, float(wx.ice) - dt * 0.012 * clampf(tc / 4.0, 0.3, 2.0))
	if float(wx.thaw) > 0.0: # clima cambiado en la consola o por la hora: lo del anterior se va rápido
		wx.snow_acc = maxf(0.0, float(wx.snow_acc) - dt * THAW)
		wx.ice = maxf(0.0, float(wx.ice) - dt * THAW)
	if float(wx.dry) > 0.0:
		wx.wet_acc = maxf(0.0, float(wx.wet_acc) - dt * THAW)
	if w.cols != null and "ice_y" in w.cols:
		w.cols.ice_y = ICE_Y if float(wx.ice) > ICE_WALK else -INF
	o.snow_ground = float(wx.snow_acc)
	o.wet_ground = float(wx.wet_acc)
	o.ice = float(wx.ice)


## Rayos: solo la tormenta eléctrica; con granizo o tornado, no (un clima cada vez).
static func electric(wx: Dictionary) -> bool:
	var sev: float = wx.sev
	return sev >= SEV_STORM and int(wx.ki) != HAIL_I and (wx.tor == null or int(wx.ki) < 0)


## Zona del mapa para el sorteo del clima: las cumbres del valle están nevadas desde unos 85 m.
static func zone(x: float, z: float) -> String:
	var bi := Terrain.biome(x, z)
	if bi == "desierto":
		return "arena"
	if bi == "tundra":
		return "cumbres"
	var y := Terrain.ground(x, z)
	if y > 85.0:
		return "cumbres"
	if y > 35.0:
		return "laderas"
	if Terrain.valley:
		var C = load("res://landscape/valley_coast.gd")
		if C.enabled() and C.band(z) > 0.3 and x > C.shoreline(z) - 80.0:
			return "arena" # la Playa de Levante
		if load("res://landscape/valley_lake.gd").BOUNDS.grow(35.0).has_point(Vector2(x, z)):
			return "agua"
	return "agua" if y < 2.0 else "pradera"


## Probabilidad de cada clima en una zona: el calor, de día; la aurora, de noche; la niebla, más de madrugada.
static func odds(w, zn: String, last := "") -> Dictionary:
	var o: Dictionary = ANYWHERE.duplicate()
	o.merge(BY_ZONE[zn])
	o.erase("heat" if w.is_night() else "aurora")
	o.erase(last)
	var f: float = fmod(w.day_t, 1.0)
	if o.has("fog") and f > 0.1 and f < 0.36:
		o.fog *= 2.0
	return o


static func _draw(w, zn: String, last: String) -> String:
	var o := odds(w, zn, last)
	var r: float = _rng(w).randf() * float(o.values().reduce(func(a, b): return a + b, 0.0))
	for k in o:
		r -= float(o[k])
		if r <= 0.0:
			return k
	return "rain"


## Se entra con sol y, desde ahí, cada TURN (5 min reales) se alterna: un rato de sol y otro con
## un clima al azar, sin repetir el último. Solo en la partida de verdad y lo sortea el anfitrión (los invitados
## lo reciben en Protocol.world_vis). Lo puesto en la consola dura también TURN.
static func _hourly(w, wx: Dictionary, dt: float) -> void:
	if not w.has_meta("wx_hazards") or not w.playing or w.has_meta("wx_fixed") or not load("res://scripts/net/coop.gd").auth(w):
		return
	if float(wx.hour) < 0.0: # al entrar
		if int(wx.ki) < 0: # salvo que ya se haya pedido uno
			force(w, "clear")
		wx.hour = TURN
		return
	wx.hour = maxf(0.0, float(wx.hour) - dt)
	if float(wx.hour) > 0.0:
		for k in ["t", "bio_t", "fog_hold", "gust", "heat_hold", "aurora_hold", "sleet_t"]: # que el clima puesto no se acabe antes
			if float(wx[k]) > 0.0:
				wx[k] = maxf(float(wx[k]), float(wx.hour) + 1.0)
		if bool(wx.auto):
			_leave_zone(w, wx, dt)
		return
	var k := "clear"
	if int(wx.ki) == 0:
		k = _draw(w, zone(w.P.pos.x, w.P.pos.z), String(wx.last))
		wx.last = k
	w.msg("Cambia el tiempo: " + force(w, k))
	wx.auto = k != "clear"
	if wx.on and wx.bio != "desierto":
		wx.w = 1.0 # que se note enseguida


## Si bajas de la nieve al valle (o sales de la playa…), el clima pasa al que toca allí, sin gastar su tiempo.
static func _leave_zone(w, wx: Dictionary, dt: float) -> void:
	var k: String = HOURLY[int(wx.ki)] if int(wx.ki) >= 0 else "clear"
	if not LEAVE.has(k) or (BY_ZONE[zone(w.P.pos.x, w.P.pos.z)] as Dictionary).has(k):
		wx.away = 0.0
		return
	wx.away = float(wx.away) + dt
	if float(wx.away) < LEAVE_T:
		return
	wx.away = 0.0
	var left: float = wx.hour
	force(w, LEAVE[k])
	wx.hour = left
	wx.auto = true
	if wx.on:
		wx.w = 1.0


## Quita lo que quede del clima anterior: solo hay uno a la vez.
static func _clean(wx: Dictionary, kind: String) -> void:
	wx.tor = null
	wx.strike_t = 0.0
	wx.fl = 0.0
	wx.bio = ""
	for k in ["fog_hold", "gust", "heat_hold", "aurora_hold", "sand", "mist"]:
		wx[k] = 0.0
	wx.wind = minf(float(wx.wind), 0.4)
	var snowy := kind in ["snow", "nieve", "blizzard", "ventisca"]
	var dry := kind in ["clear", "despejado", "fog", "niebla", "wind", "viento", "vendaval", "heat", "calor", "calima", "aurora", "sand", "sandstorm", "arena"]
	wx.thaw = 0.0 if snowy else 1.0
	wx.dry = 1.0 if dry else 0.0
	if dry: # deja de llover o nevar y se abre el cielo
		wx.w = 0.0
		wx.cov = minf(float(wx.cov), 0.3)
		wx.hum = minf(float(wx.hum), 0.4)


static func _hazards(w) -> bool:
	return w.has_meta("wx_hazards") and w.playing and w.P.dead <= 0


## Rayo que cae: punto al azar alrededor (a veces muy cerca). Si cae a menos de 7 m, hace daño de rayo.
static func _strike(w, wx: Dictionary, p: Vector3) -> void:
	var g := _rng(w)
	var a := g.randf() * TAU
	var d: float = lerpf(8.0, 45.0, g.randf()) if g.randf() < 0.45 else lerpf(45.0, 140.0, g.randf()) # casi la mitad, a la vista
	var x := p.x + sin(a) * d
	var z := p.z + cos(a) * d
	if _hazards(w): # los rayos caen en lo alto: el árbol más cercano
		var tg: Vector2 = WxFx.strike_target(w, x, z)
		x = tg.x
		z = tg.y
	wx.strike = Vector3(x, Terrain.ground(x, z), z)
	wx.strike_t = 0.35
	var dp := JS.hypot(x - p.x, z - p.z)
	if _hazards(w) and dp < STRIKE_HURT_R:
		var k := 1.0 - dp / STRIKE_HURT_R
		load("res://scripts/sim/player_sim.gd").damage_player(w, 10.0 + 25.0 * k, (p.x - x) / maxf(dp, 0.5) * 9.0, (p.z - z) / maxf(dp, 0.5) * 9.0, "rayo")
		w.msg("¡Un rayo ha caído a tu lado!")
	WxFx.strike(w, wx.strike, float(wx.w) * rain_k(float(wx.sev)))


## Tornado: solo en supercélulas sobre la pradera. Nace a barlovento, avanza con el viento haciendo eses y
## se deshace al acabar el frente. Cerca te arrastra en espiral; en el centro te levanta y hace daño.
static func _tornado(w, wx: Dictionary, dt: float, bi: String, p: Vector3) -> void:
	wx.tor_cd = maxf(0.0, float(wx.tor_cd) - dt)
	var wd := wind_dir(w, wx)
	var tor = wx.tor
	if tor == null:
		if wx.on and bi == "pradera" and float(wx.sev) >= SEV_TORNADO and float(wx.w) > 0.8 and float(wx.tor_cd) <= 0.0 and w.playing:
			spawn_tornado(w, wx, p, 150.0)
		return
	tor.life -= dt
	var tt: float = float(tor.life) + float(tor.seed)
	var chase := Vector2.ZERO # el tornado pedido en la consola va hacia ti (si no, pasaría de largo)
	var hunt: bool = float(tor.forced) > 0.0 and not bool(tor.get("let_go", false)) # en cuanto te suelta, deja de seguirte y se marcha
	if hunt:
		chase = Vector2(p.x - float(tor.x), p.z - float(tor.z))
		chase = chase / maxf(1.0, chase.length()) * minf(6.0, chase.length() * 0.5)
	tor.x += (wd.x * (3.0 if hunt else 8.0) + chase.x + sin(tt * 0.37) * 5.0) * dt
	tor.z += (wd.y * (3.0 if hunt else 8.0) + chase.y + cos(tt * 0.29) * 5.0) * dt
	var alive: bool = float(tor.life) > 6.0 and (wx.on or float(tor.forced) > 0.0)
	tor.a = move_toward(float(tor.a), 1.0 if alive else 0.0, dt * 0.35)
	if not alive and float(tor.a) <= 0.0:
		wx.tor = null
		wx.tor_cd = 120.0
		return
	WxFx.tornado_tick(w, tor, dt) # arrastra criaturas, arranca árboles, rompe madera
	if not _hazards(w):
		return
	var P = w.P
	var dx: float = float(tor.x) - P.pos.x
	var dz: float = float(tor.z) - P.pos.z
	var d := maxf(0.5, sqrt(dx * dx + dz * dz))
	if d < 120.0 and not bool(tor.warned):
		tor.warned = true
		w.msg("¡Tornado cerca! Aléjate de él")
	tor.free = maxf(0.0, float(tor.get("free", 0.0)) - dt)
	if d < 14.0 and float(tor.a) > 0.3 and float(tor.free) <= 0.0:
		tor.grab = float(tor.get("grab", 0.0)) + dt
		if float(tor.grab) > TORNADO_HOLD: # te sube un poco, te suelta hacia fuera y durante un rato no vuelve a tirar de ti
			tor.grab = 0.0
			tor.free = TORNADO_FREE
			tor.let_go = true
			P.vel.x = -dx / d * 9.0
			P.vel.z = -dz / d * 9.0
			P.vel.y = minf(P.vel.y, 1.0)
			w.msg("El tornado te ha soltado: ¡aléjate!")
	if d < TORNADO_R and float(tor.free) <= 0.0:
		var k: float = (1.0 - d / TORNADO_R) * float(tor.a)
		var ix := dx / d
		var iz := dz / d
		# hacia el centro y girando (sentido antihorario)
		P.vel.x += (ix * 10.0 - iz * 16.0) * k * dt
		P.vel.z += (iz * 10.0 + ix * 16.0) * k * dt
		# el control del jugador frena su velocidad: el remolino también lo desplaza directamente
		if P.dead <= 0: # también volando y con «Invulnerable»: te lleva, aunque no te haga daño
			P.pos.x += (ix * 5.0 - iz * 9.0) * k * dt
			P.pos.z += (iz * 5.0 + ix * 9.0) * k * dt
		if d < 14.0:
			P.vel.y = maxf(P.vel.y, 6.0 * float(tor.a)) # unos 8 m: al caer duele un poco
			wx.tor_hit = float(wx.tor_hit) - dt
			if float(wx.tor_hit) <= 0.0:
				wx.tor_hit = 0.7
				load("res://scripts/sim/player_sim.gd").damage_player(w, 5.0, -iz * 8.0, ix * 8.0)


static func spawn_tornado(w, wx: Dictionary, p: Vector3, dist: float, forced: bool = false) -> void:
	var g := _rng(w)
	var wd := wind_dir(w, wx)
	var side := (g.randf() - 0.5) * (20.0 if forced else 60.0)
	wx.tor = {"x": p.x - wd.x * dist + wd.y * side, "z": p.z - wd.y * dist - wd.x * side, "life": 80.0,
		"a": 0.0, "seed": g.randf() * 100.0, "warned": false, "forced": 1.0 if forced else 0.0}
	if w.playing:
		w.msg("¡Se ha formado un tornado!")


## Values the scene applies (updateWeather's visual part, as data).
static func info(w, bi: String = "", at = null) -> Dictionary:
	var wx := state(w)
	var p: Vector3 = at if at != null else w.P.pos
	if bi == "":
		bi = _bio(wx, Terrain.biome(p.x, p.z))
	var sn := bi == "tundra"
	var ww: float = wx.w
	var fl: float = wx.fl
	var sev: float = wx.sev
	var wi := ww * rain_k(sev) # intensidad de la lluvia que se ve
	var cov: float = wx.cov
	var mist: float = wx.mist
	var sand: float = wx.sand
	var bz: float = (ww * JS.smooth(0.7, 0.9, sev)) if sn else 0.0 # ventisca
	var tc := temp_c(w, p, wx, wi, bz)
	var sn_biome := sn
	# precipitación según la temperatura: bajo 0,5 °C nieva (montañas altas), hasta 2,5 °C cae aguanieve
	if not sn and tc < 0.5:
		sn = true
	var sleet: float = ww if (not sn and tc < 2.5) else 0.0
	var hail: float = ww * JS.smooth(SEV_HAIL, SEV_HAIL + 0.04, sev) if (not sn and bi != "desierto" and wx.tor == null and sev < SEV_TORNADO) else 0.0
	var heat := 0.0 # calima: aire caliente y turbio en el desierto
	if bi == "desierto" and sand < 0.1:
		heat = maxf(JS.smooth(31.0, 38.0, tc), 1.0 if float(wx.heat_hold) > 0.0 else 0.0)
	var sk := sky(w)
	var night_k: float = 1.0 - float(sk.day)
	var aur := 0.0 # aurora boreal: noches despejadas de la tundra
	if (sn_biome or float(wx.aurora_hold) > 0.0) and ww < 0.3:
		aur = night_k * clampf((0.6 - cov) / 0.3, 0.0, 1.0) * (1.0 - ww * 3.0)
		if float(wx.aurora_hold) > 0.0:
			aur = night_k
	var far := 330.0 - 180.0 * wi
	var near := 70.0 - 40.0 * wi
	far = lerpf(far, 55.0, bz)
	near = lerpf(near, 4.0, bz)
	far = lerpf(far, 75.0, mist)
	near = lerpf(near, 2.0, mist)
	far = lerpf(far, 40.0, sand)
	near = lerpf(near, 1.0, sand)
	var tint := FOG_SNOW if sn else FOG_RAIN
	var tk := wi * 0.6
	if bz * 0.85 > tk:
		tint = FOG_BLIZZ
		tk = bz * 0.85
	if mist * 0.75 > tk:
		tint = FOG_MIST
		tk = mist * 0.75
	if sand * 0.9 > tk:
		tint = FOG_SAND
		tk = sand * 0.9
	if heat * 0.4 > tk:
		tint = FOG_HEAT
		tk = heat * 0.4
		far = lerpf(far, 210.0, heat * 0.6)
	var tor = wx.tor
	var tor_out: Array = [] if tor == null else [float(tor.x), float(tor.z), float(tor.a)]
	var kind := kind_name(wx, bi, wi, bz)
	if tor != null and float(tor.a) > 0.2:
		kind = "Tornado"
	elif sn and not sn_biome and ww > 0.15:
		kind = "Nevada" # nieve en la montaña
	elif sleet > 0.15 and wi > 0.1:
		kind = "Aguanieve"
	elif hail > 0.3:
		kind = "Granizo"
	elif heat > 0.5:
		kind = "Calor extremo"
	elif aur > 0.4 and kind == "Despejado":
		kind = "Aurora boreal"
	elif kind == "Despejado" or kind == "Nubes y claros" or kind == "Nublado":
		if float(wx.gust) > 0.0 and float(wx.wind) > 0.55:
			kind = "Viento fuerte"
		elif tc < 0.0 and not sn_biome:
			kind = "Helada"
	var wd := wind_dir(w, wx)
	return {
		"on": wx.on, "t": wx.t, "w": ww, "fl": fl, "biome": bi, "snow": sn,
		"rain_visible": not sn and ww > 0.01, "snow_visible": sn and ww > 0.01,
		"rain_opacity": wi * 0.42, "snow_opacity": ww * 0.9,
		"fall_speed": 2.6 if sn else 30.0, "drop_len": 0.0 if sn else 1.1,
		"sun_mul": 1.0 - 0.65 * maxf(maxf(wi, cov * 0.45), maxf(sand * 0.8, mist * 0.4)),
		"hemi_mul": 1.0 - 0.3 * maxf(maxf(wi, cov * 0.3), sand * 0.5), "hemi_add": fl * 12.0 if fl > 0 else 0.0,
		"fog_tint": tint, "fog_tint_k": tk,
		"fog_far": far, "fog_near": near, "wet": ww,
		"flash_opacity": fl * 1.6 if fl > 0 else 0.0,
		# fireflies: if(isNight()&&!sn&&bi!=='desierto'&&Math.random()<dt*(LOWGFX?6:14)) emit(...)
		# (clima realista: con lluvia fuerte o niebla no salen)
		"fireflies": w.is_night() and not sn and bi != "desierto" and wi < 0.3 and mist < 0.5,
		"firefly_rate": 14.0, "firefly_rate_low": 6.0,
		"sev": sev, "rain_k": rain_k(sev), "cover": cov, "mist": mist, "sand": sand, "blizzard": bz,
		"wind": clampf(float(wx.wind) + sand * 0.4 + bz * 0.4, 0.0, 1.0), "wind_dir": wd,
		"temp": tc, "kind": kind, "sleet": sleet, "hail": hail, "heat": heat, "aurora": aur,
		"strike": wx.strike, "strike_t": float(wx.strike_t), "tornado": tor_out,
		"snow_ground": float(wx.snow_acc), "wet_ground": float(wx.wet_acc), "ice": float(wx.ice),
	}


## Temperatura en °C: el bioma marca la media y la oscilación del día (el desierto pasa de calor a frío de
## noche, la tundra casi no cambia), el máximo llega hacia las 15:00, las nubes suavizan la oscilación, la
## altura enfría (exagerado para la escala del mapa) y la lluvia y la ventisca restan.
static func temp_c(w, p: Vector3, wx: Dictionary, wi: float, bz: float) -> float:
	# pesos de desierto/tundra algo más anchos que los del terreno: en el borde del bioma ya hace su clima
	var tz := Terrain.temp(p.x, p.z)
	var dk := JS.smooth(70.0, 110.0, JS.hypot(p.x, p.z))
	var dw := JS.smooth(0.12, 0.3, tz) * dk
	var sw := JS.smooth(-0.12, -0.3, tz) * dk
	if Terrain.valley: # el valle no tiene desierto ni tundra
		dw = 0.0
		sw = 0.0
	if float(wx.get("bio_t", 0.0)) > 0.0: # clima forzado desde la consola
		dw = 1.0 if wx.bio == "desierto" else 0.0
		sw = 1.0 if wx.bio == "tundra" else 0.0
	var base := 15.0 + 15.0 * dw - 23.0 * sw
	var amp := (7.0 + 9.0 * dw - 3.0 * sw) * (1.0 - 0.6 * float(wx.cov))
	var f: float = fmod(w.day_t, 1.0)
	var t := base + amp * cos((f - 0.625) * TAU)
	t -= 0.07 * maxf(0.0, p.y - 12.0)
	t -= 4.0 * wi + 6.0 * bz
	t += 2.0 * float(wx.sand)
	if float(wx.get("sleet_t", 0.0)) > 0.0:
		t = 1.5 # /weather sleet: aire justo para aguanieve
	return t


## Nombre del tiempo que hace aquí (lo que se ve en el HUD).
static func kind_name(wx: Dictionary, bi: String, wi: float, bz: float) -> String:
	if float(wx.sand) > 0.15:
		return "Tormenta de arena"
	if bi == "tundra" and float(wx.w) > 0.15:
		return "Ventisca" if bz > 0.4 else "Nevada"
	if wi > 0.1:
		var sev: float = wx.sev
		return "Tormenta eléctrica" if sev >= SEV_STORM else ("Lluvia" if sev >= SEV_RAIN else "Llovizna")
	if float(wx.mist) > 0.3:
		return "Niebla"
	var c: float = wx.cov
	if c > 0.65:
		return "Nublado"
	if c > 0.38:
		return "Nubes y claros"
	return "Despejado"


## Texto corto para el HUD: "Lluvia · 12 °C".
static func hud_text(o: Dictionary) -> String:
	if o.is_empty() or not o.has("kind"):
		return ""
	return "%s · %d °C" % [o.kind, int(round(float(o.temp)))]


## The admin's /weather: clear → on=false,t=240; else on=true,t=180 and storm → w=1.
## Clima realista: también llovizna, lluvia, nieve, ventisca, arena y niebla. Devuelve el nombre en español.
static func force(w, kind: String) -> String:
	var wx := state(w)
	_clean(wx, kind)
	wx.auto = false # lo pedido en la consola se queda aunque cambies de zona
	if float(wx.hour) >= 0.0:
		wx.hour = TURN
	wx.ki = HOURLY.find(ES.get(kind, kind)) # lo que se manda a los invitados
	wx.bio_t = 0.0
	wx.sleet_t = 180.0 if kind == "sleet" or kind == "aguanieve" else 0.0
	match kind: # los climas de otro bioma se hacen aquí mismo durante 3 minutos
		"snow", "nieve", "blizzard", "ventisca":
			wx.bio = "tundra"
			wx.bio_t = 180.0
		"sand", "sandstorm", "arena", "heat", "calor", "calima":
			wx.bio = "desierto"
			wx.bio_t = 180.0
		"aurora":
			wx.bio = "tundra"
			wx.bio_t = 180.0
			if not w.is_night():
				w.day_t = 0.0 # la aurora solo se ve de noche
	match kind:
		"clear", "despejado":
			wx.on = false
			wx.t = 240.0
			wx.cov = minf(float(wx.cov), 0.15)
			wx.hum = minf(float(wx.hum), 0.2) # sol de verdad, sin nubes ni niebla al amanecer
			return "despejado"
		"fog", "niebla":
			wx.on = false
			wx.t = 240.0
			wx.hum = 1.0
			wx.fog_hold = 90.0
			wx.mist = maxf(float(wx.mist), 0.6)
			return "niebla"
		"wind", "viento", "vendaval":
			wx.on = false
			wx.t = 240.0
			wx.gust = 90.0
			wx.wind = maxf(float(wx.wind), 0.6)
			return "viento fuerte"
		"heat", "calor", "calima":
			wx.on = false
			wx.t = 240.0
			wx.heat_hold = 120.0
			return "calor extremo"
		"aurora":
			wx.on = false
			wx.t = 240.0
			wx.cov = 0.1
			wx.aurora_hold = 180.0
			return "aurora boreal"
	wx.on = true
	wx.t = 180.0
	wx.fog_hold = 0.0
	wx.cov = maxf(float(wx.cov), 0.9) # pedido en la consola: el cielo se cubre ya (no tras un minuto de sol)
	match kind:
		"drizzle", "llovizna":
			wx.sev = 0.2
			return "llovizna"
		"storm", "tormenta", "electrica", "eléctrica":
			wx.sev = 0.8
			wx.w = 1.0
			return "tormenta eléctrica"
		"hail", "granizo":
			wx.sev = 0.88
			wx.w = 1.0
			return "granizo"
		"tornado":
			wx.sev = 0.97
			wx.w = 1.0
			wx.tor_cd = 0.0
			spawn_tornado(w, wx, w.P.pos, 60.0, true)
			return "tornado"
		"sleet", "aguanieve":
			wx.sev = 0.55
			return "aguanieve"
		"snow", "nieve":
			wx.sev = 0.5
			return "nieve"
		"blizzard", "ventisca":
			wx.sev = 0.95
			wx.w = 1.0
			return "ventisca"
		"sand", "sandstorm", "arena":
			wx.sev = 0.9
			wx.sand = 1.0
			return "tormenta de arena"
	wx.sev = 0.55 # rain / lluvia
	return "lluvia"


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
