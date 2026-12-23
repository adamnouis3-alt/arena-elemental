## Aspecto del clima en el valle (weather.gd decide el tiempo; esto lo dibuja). Cielo con nubes de volumen
## (weather_clouds.gdshaderinc, dentro del cielo de valley_night.gd), luz y niebla, lluvia/nieve/granizo/polvo/hojas
## (weather_fall.gdshader), suelo mojado, charcos, nieve y hielo (weather_surface.gdshaderinc, valores globales wx_*),
## rayos, tornado, viento en la vegetación y lo que queda en el ojo (weather_lens.gdshader).
## Solo visual: no toca la simulación ni usa w.rnd. --sin-clima lo apaga. main.gd: install() y apply() tras la noche.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const WaterMotion := preload("res://landscape/water_motion.gd")
const Loma := preload("res://landscape/loma_layout.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Materials := preload("res://landscape/weather_materials.gd")
const FALL := preload("res://landscape/weather_fall.gdshader")
const BLOW := 3.2 # cuánto más se mecen los árboles con «viento fuerte»
const GRID := 48 # ventana de alturas alrededor de la cámara (m)

var main
var rng := RandomNumberGenerator.new() # solo para el dibujo
var noise3: NoiseTexture3D
var puff: NoiseTexture2D
var layers := {} # nombre -> MeshInstance3D
var mats := {}
var drifts := {}
var ground_img: Image
var ground_tex: ImageTexture
var ground_at := Vector2i(999999, 999999)
var clock := 0.0
var s := {"cover": 0.0, "dark": 0.0, "rain": 0.0, "snow": 0.0, "hail": 0.0, "sand": 0.0, "mist": 0.0, "bz": 0.0, "heat": 0.0, "aur": 0.0, "wind": 0.1, "blow": 0.0, "bow": 0.0}
var wind_v := Vector2.RIGHT
var wind_ph := 0.0
var blow := 0.0 # 1 solo con el clima «viento fuerte»: los árboles se doblan y sueltan hojas
var cloud_drift := Vector2.ZERO
var flash := 0.0
var _flash_t := 9.0
var _flash_k := 0.0
var _flash_dir := Vector3(0, .3, 1)
var _strike := Vector3.INF
var _sheet := 4.0
var bolt: MeshInstance3D
var bolt_mat: ShaderMaterial
var bolt_light: OmniLight3D
var tornado: MeshInstance3D
var tornado_mat: ShaderMaterial
var debris: MeshInstance3D
var mist: FogVolume
var mist_mat: ShaderMaterial
var lens: ColorRect
var lens_mat: ShaderMaterial
var scorch: Array = []
var outdoors := 1.0
var forward := false
var _covered := false
var _warm_n := 6 # primeros fotogramas (con el menú delante): se dibuja todo invisible para compilar los shaders ya y no a mitad de partida
var instant := false # capturas: sin fundidos


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-clima") and DisplayServer.get_name() != "headless"


static func install(main_node):
	if not enabled(): return null
	var n = load("res://landscape/valley_weather.gd").new()
	n.main = main_node
	n.name = "ValleyWeather"
	main_node.add_child(n)
	return n


func _ready() -> void:
	rng.randomize()
	forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	noise3 = NoiseTexture3D.new()
	noise3.width = 64; noise3.height = 64; noise3.depth = 64
	noise3.seamless = true
	noise3.seamless_blend_skirt = .25
	noise3.noise = _fnl(.045, 5, 3)
	puff = NoiseTexture2D.new()
	puff.width = 256; puff.height = 256
	puff.seamless = true
	puff.generate_mipmaps = true
	puff.noise = _fnl(.012, 9, 5)
	ground_img = Image.create(GRID, GRID, false, Image.FORMAT_RF)
	ground_tex = ImageTexture.create_from_image(ground_img)
	var a := Loma.SITE
	var roof := Vector4(a.x - 6.75 * Loma.SCALE, a.y - 4.95 * Loma.SCALE, a.x + 4.45 * Loma.SCALE, a.y + 8.15 * Loma.SCALE)
	#            nombre     tipo cantidad caja                tamaño             color
	_layer("rain", 0, 9000, Vector3(26, 16, 26), Vector2(.0050, .58), Color(1, 1, 1, .52), roof)
	_layer("rain_far", 0, 9000, Vector3(74, 30, 74), Vector2(.012, 1.5), Color(1, 1, 1, .32), roof)
	_layer("splash", 2, 3200, Vector3(26, 1, 26), Vector2(.085, .085), Color(1, 1, 1, .50), roof)
	_layer("ring", 7, 1400, Vector3(20, 1, 20), Vector2(.16, .16), Color(1, 1, 1, .22), roof)
	_layer("snow", 1, 12000, Vector3(30, 18, 30), Vector2(.034, .034), Color(1, 1, 1, .92), roof)
	_layer("snow_far", 1, 9000, Vector3(80, 34, 80), Vector2(.075, .075), Color(1, 1, 1, .72), roof)
	_layer("hail", 3, 2600, Vector3(30, 1, 30), Vector2(.032, .032), Color(1, 1, 1, .95), roof)
	_layer("grain", 6, 9000, Vector3(30, 12, 30), Vector2(.006, .34), Color(1, 1, 1, .5), roof)
	_layer("puff", 4, 260, Vector3(70, 16, 70), Vector2(9.0, 6.0), Color(1, 1, 1, .20), roof)
	_layer("leaf", 5, 1100, Vector3(46, 14, 46), Vector2(.085, .13), Color(1, 1, 1, 1), roof)
	_make_bolt()
	_make_tornado()
	if forward: _make_mist()
	_make_lens()


func _fnl(freq: float, seed_: int, oct: int) -> FastNoiseLite:
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_PERLIN
	f.seed = seed_
	f.frequency = freq
	f.fractal_octaves = oct
	return f


## Malla de n tarjetas con su semilla en el vértice (la posición la calcula el shader).
func _cards(n: int) -> ArrayMesh:
	var g := RandomNumberGenerator.new()
	g.seed = 7741
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	v.resize(n * 4); uv.resize(n * 4); ix.resize(n * 6)
	for i in n:
		var r := Vector3(g.randf(), g.randf(), g.randf())
		for k in 4:
			v[i * 4 + k] = r
			uv[i * 4 + k] = Vector2(k & 1, k >> 1)
		var o := i * 6
		var b := i * 4
		ix[o] = b; ix[o + 1] = b + 1; ix[o + 2] = b + 2; ix[o + 3] = b + 1; ix[o + 4] = b + 3; ix[o + 5] = b + 2
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3.ONE * -9000, Vector3.ONE * 18000)
	return m


func _show(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = mat
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	i.set_meta("no_toon", true)
	i.visible = false
	add_child(i)
	return i


func _layer(id: String, kind: int, n: int, box: Vector3, size: Vector2, tint: Color, roof: Vector4) -> void:
	var m := ShaderMaterial.new()
	m.shader = FALL
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("box", box)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("ground_h", ground_tex)
	m.set_shader_parameter("puff", puff)
	m.set_shader_parameter("roof", roof)
	m.set_shader_parameter("roof_y", Loma.BASE + 9.0)
	m.set_meta("tint", tint)
	mats[id] = m
	drifts[id] = Vector3.ZERO
	layers[id] = _show(_cards(n), m)


func _make_bolt() -> void:
	bolt_mat = ShaderMaterial.new()
	bolt_mat.shader = preload("res://landscape/weather_bolt.gdshader")
	bolt = _show(ArrayMesh.new(), bolt_mat)
	bolt_light = OmniLight3D.new()
	bolt_light.light_color = Color(.72, .82, 1.0)
	bolt_light.omni_range = 130.0
	bolt_light.omni_attenuation = 1.1
	bolt_light.light_energy = 0.0
	bolt_light.visible = false
	add_child(bolt_light)


func _make_tornado() -> void:
	var b := BoxMesh.new()
	b.size = Vector3(110, 180, 110) # el embudo va de y -70 a 80: lo que sobra abajo es para las laderas
	tornado_mat = ShaderMaterial.new()
	tornado_mat.shader = preload("res://landscape/weather_tornado.gdshader")
	tornado_mat.set_shader_parameter("noise3", noise3)
	tornado = _show(b, tornado_mat)


func _make_mist() -> void:
	mist = FogVolume.new()
	mist.shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD
	mist_mat = ShaderMaterial.new()
	mist_mat.shader = load("res://landscape/weather_mist.gdshader")
	mist_mat.set_shader_parameter("noise3", noise3)
	mist.material = mist_mat
	mist.visible = false
	add_child(mist)


func _make_lens() -> void:
	var cl := CanvasLayer.new()
	cl.layer = -1 # debajo del HUD
	lens = ColorRect.new()
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens_mat = ShaderMaterial.new()
	lens_mat.shader = preload("res://landscape/weather_lens.gdshader")
	lens.material = lens_mat
	lens.visible = false
	cl.add_child(lens)
	add_child(cl)


func _ease(k: String, v: float, rate: float, dt: float) -> float:
	s[k] = v if instant else lerpf(float(s[k]), v, 1.0 - exp(-dt * rate))
	return s[k]


## Alturas (suelo o agua) alrededor de la cámara: solo se leen las filas nuevas al moverse.
func _ground(cp: Vector3) -> void:
	var c := Vector2i(floori(cp.x), floori(cp.z))
	if c == ground_at: return
	var water: WaterMotion = main.world.get_meta("valley_water") if main.world.has_meta("valley_water") else null
	var h := GRID / 2
	var full := absi(c.x - ground_at.x) >= GRID or absi(c.y - ground_at.y) >= GRID
	for z in range(c.y - h, c.y + h):
		for x in range(c.x - h, c.x + h):
			if not full and absi(x * 2 + 1 - ground_at.x * 2) < GRID and absi(z * 2 + 1 - ground_at.y * 2) < GRID: continue
			var g := Land.ground(x + .5, z + .5)
			if water != null:
				var y := water.surface_at(Vector2(x + .5, z + .5), g - .9)
				if y != WaterMotion.NO_SURFACE: g = maxf(g, y)
			ground_img.set_pixel(posmod(x, GRID), posmod(z, GRID), Color(g, 0, 0))
	ground_at = c
	ground_tex.update(ground_img)


func hide_all() -> void:
	visible = false
	lens.visible = false
	if main.env != null: main.env.adjustment_saturation = 1.12
	_globals(0, 0, 0, 0)


func _globals(wet: float, snow: float, ice: float, rain: float) -> void:
	RenderingServer.global_shader_parameter_set("wx_wet", wet)
	RenderingServer.global_shader_parameter_set("wx_snow", snow)
	RenderingServer.global_shader_parameter_set("wx_ice", ice)
	RenderingServer.global_shader_parameter_set("wx_rain", rain)
	RenderingServer.global_shader_parameter_set("wx_time", clock)
	RenderingServer.global_shader_parameter_set("wx_wind", Vector4(wind_v.x, wind_v.y, float(s.wind) * lerpf(1.0, BLOW, blow), wind_ph))


## Cada fotograma, después de valley_night.gd tick() (que deja la luz sin clima).
func apply(dt: float) -> void:
	var w = main.world
	if w == null or main.cam == null or not main.has_meta("valley_night_base"): return
	visible = true
	if not _covered and main.valley_renderer != null: # ya está todo el valle montado
		_covered = true
		var n := Materials.cover(main.valley_renderer)
		if is_instance_valid(main.valley_loma): # tejado, porches, leña y carro; lo de dentro (01, 07, 12-15) ni se moja ni se nieva
			n += Materials.cover(main.valley_loma.room, ["02", "04", "05", "06", "10", "11"])
		print("VALLE_CLIMA materiales=", n)
	var wx: Dictionary = w.get_meta("wx_out") if w.has_meta("wx_out") else Weather.info(w)
	var cp: Vector3 = main.cam.global_position
	clock += dt
	var ww := float(wx.get("w", 0.0))
	var sev := float(wx.get("sev", 0.0))
	var is_snow: bool = wx.snow_visible
	var rk := float(wx.get("rain_k", 0.0)) * ww
	var cover := _ease("cover", clampf(float(wx.get("cover", 0.2)) * 1.02, 0, 1), .5, dt)
	var dark := _ease("dark", ww * (smoothstep(.30, .80, sev) if not is_snow else .25), .5, dt)
	var rain := _ease("rain", 0.0 if is_snow else rk, 1.2, dt)
	var snow := _ease("snow", ww * lerpf(.55, 1.0, sev) if is_snow else float(wx.get("sleet", 0.0)) * .35, 1.2, dt)
	var hail := _ease("hail", float(wx.get("hail", 0.0)), 1.5, dt)
	var sand := _ease("sand", float(wx.get("sand", 0.0)), 1.0, dt)
	var fogk := _ease("mist", float(wx.get("mist", 0.0)), .8, dt)
	var bz := _ease("bz", float(wx.get("blizzard", 0.0)), 1.0, dt)
	var heat := _ease("heat", float(wx.get("heat", 0.0)), .6, dt)
	var aur := _ease("aur", float(wx.get("aurora", 0.0)), .5, dt)
	var wind := _ease("wind", float(wx.get("wind", 0.1)), .7, dt)
	var tor: Array = wx.get("tornado", [])
	var wd: Vector2 = wx.get("wind_dir", Vector2.RIGHT)
	wind_v = wd if instant else wind_v.slerp(wd, minf(1.0, dt * .4)).normalized()
	# ráfagas: el viento nunca es constante
	var gust := .72 + .28 * sin(clock * .53) * sin(clock * .31 + 1.7) + .22 * sin(clock * 1.7 + 2.0) * wind
	blow = _ease("blow", smoothstep(.3, .6, wind) if int(Weather.state(w).ki) == Weather.HOURLY.find("wind") else 0.0, .5, dt)
	wind_ph += dt * (.8 + wind * 2.6)
	cloud_drift -= wind_v * dt * (9.0 + 46.0 * wind)
	var day := float(Weather.sky(w).day)
	var wetg := float(wx.get("wet_ground", 0.0))
	_ease("bow", clampf(wetg * 1.8 - .3, 0, 1) * (1.0 - smoothstep(.05, .35, rk)) * smoothstep(.75, .45, cover) * smoothstep(.6, 1.0, day), .3, dt)
	_globals(maxf(wetg, rain * .35), float(wx.get("snow_ground", 0.0)), float(wx.get("ice", 0.0)), rain)
	# fuera o a cubierto (cueva, bajo el agua, bajo el suelo)
	var out := 1.0
	if cp.y < Land.ground(cp.x, cp.z) - .6: out = 0.0
	outdoors = move_toward(outdoors, out, dt * 4.0)
	_lightning(dt, wx, w, ww if not is_snow and Weather.electric(Weather.state(w)) else 0.0, cp)
	_light(day, cover, dark, rain, snow, sand, fogk, bz, heat, aur, cp)
	_fall(dt, rain, snow, hail, sand, bz, wind, gust, day, cp)
	_tornado(tor, day, cp)
	_plants(wind * gust)
	var hp := smoothstep(.62, .2, absf(main.cam.global_basis.z.y)) # las gotas caen en el ojo sobre todo mirando arriba
	var dr := rain * lerpf(1.0, .45, hp) * outdoors
	var fr := clampf(bz * .85, 0, 1) * outdoors
	lens.visible = main.ui != null and main.ui.started and (dr > .3 or fr > .15 or heat > .1)
	if lens.visible:
		lens_mat.set_shader_parameter("drops", smoothstep(.3, 1.1, dr) * .7)
		lens_mat.set_shader_parameter("frost", smoothstep(.15, 1.0, fr) * .75)
		lens_mat.set_shader_parameter("heat", heat * day)
		lens_mat.set_shader_parameter("clock", clock)
	if _warm_n > 0: _warm(cp)


func _warm(cp: Vector3) -> void:
	_warm_n -= 1
	var on := _warm_n > 0
	if _warm_n == 5:
		_build_bolt(cp + Vector3(0, 900, 0))
		_scorch(cp + Vector3(0, 1, -4))
	for id in layers:
		if not on: continue
		if not layers[id].visible: mats[id].set_shader_parameter("amount", 0.0)
		layers[id].visible = true
	if not on:
		bolt.visible = false
		bolt_light.visible = false
		for q in scorch: q.t = 0.0; q.n.visible = false
		return
	bolt.visible = true
	bolt_mat.set_shader_parameter("power", 0.0)
	bolt_light.visible = true
	bolt_light.light_energy = .001
	bolt_light.position = cp
	if not tornado.visible:
		tornado.visible = true
		tornado.global_position = cp + Vector3(0, 0, -200)
		tornado_mat.set_shader_parameter("strength", 0.0)
	if mist != null and not mist.visible:
		mist.visible = true
		mist_mat.set_shader_parameter("density", 0.0)
		main.env.volumetric_fog_enabled = true
	if not lens.visible:
		lens.visible = true
		for k in ["drops", "frost", "heat"]: lens_mat.set_shader_parameter(k, 0.0)


# ---------------- luz, cielo y niebla ----------------
func _light(day: float, cover: float, dark: float, rain: float, snow: float, sand: float, fogk: float, bz: float, heat: float, aur: float, cp: Vector3) -> void:
	var env: Environment = main.env
	var sun: DirectionalLight3D = main.sun
	var b: Dictionary = main.get_meta("valley_night_base")
	# con nubes sueltas el sol entra y sale; cubierto, casi no hay sombras
	var pass_ := smoothstep(.35, .65, .5 + .5 * sin(clock * .061 + 1.0) * sin(clock * .037)) * smoothstep(.30, .55, cover) * smoothstep(.85, .6, cover)
	var shut := maxf(maxf(smoothstep(.58, .90, cover), pass_ * .75), maxf(sand, maxf(fogk * .85, bz)))
	var sun_free := sun.light_energy
	sun.light_energy = sun_free * lerpf(1.0, .045, shut)
	sun.light_specular = lerpf(1.0, 0.0, clampf(shut * 1.15, 0, 1)) # sin sol no hay destello en el agua
	var sat := lerpf(1.0, .72, maxf(shut * .75, maxf(dark, bz)))
	env.adjustment_saturation = float(b.get("sat", 1.12)) * sat
	var grey := Color(.70, .76, .84).lerp(Color(.52, .60, .70), dark).lerp(Color(.84, .87, .91), clampf(snow, 0, 1)).lerp(Color(.62, .42, .24), sand)
	var d := clampf(day, 0, 1)
	env.ambient_light_color = env.ambient_light_color.lerp(grey, shut * d)
	env.ambient_light_sky_contribution = lerpf(env.ambient_light_sky_contribution, .12, shut)
	var amb := lerpf(.80, .40, dark) # un cielo cubierto alumbra por igual; el de tormenta, muy poco
	amb = lerpf(amb, .74, maxf(snow * .9, fogk))
	amb = lerpf(amb, .72, sand)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, lerpf(.30, amb, d), shut)
	# niebla: color del horizonte de este tiempo
	var hz := Color(.585, .62, .65).lerp(Color(.315, .345, .375), dark).lerp(Color(.74, .79, .86), clampf(maxf(snow, fogk), 0, 1)).lerp(Color(.84, .88, .93), bz * .7).lerp(Color(.53, .395, .26), sand).lerp(Color(.80, .72, .58), heat * .5)
	var hzn := Color(.055, .068, .095).lerp(Color(.030, .036, .052), dark)
	var hc := hzn.lerp(hz, d)
	var fk := clampf(maxf(maxf(shut * .85, rain), maxf(heat * .5, maxf(sand, fogk))), 0, 1)
	env.fog_light_color = env.fog_light_color.lerp(hc, fk)
	env.fog_sun_scatter = env.fog_sun_scatter * (1.0 - shut)
	var dens := float(b.get("fog_d", env.fog_density))
	dens += rain * lerpf(.0010, .0026, dark) + snow * .0030 + bz * .017 + fogk * .0085 + sand * .016 + heat * .0008
	env.fog_density = dens
	env.fog_aerial_perspective = lerpf(.18, 0.0, fk)
	env.fog_sky_affect = clampf(float(b.get("fog_sky", .06)) + maxf(maxf(fogk, sand), bz) * .35, 0, 1)
	var bl = main.get_node_or_null("ValleyBlizzard") # la ventisca de las cumbres suma sobre esta niebla
	if bl != null and float(bl.base_density) >= 0.0:
		bl.base_density = env.fog_density
		bl.base_color = env.fog_light_color
	if forward: _volume(day, hc, rain, fogk, bz, sand, snow, dark, cp)
	# relámpago: ilumina todo un instante, con la luz desde arriba
	if flash > .003:
		env.ambient_light_energy += flash * .55
		env.ambient_light_color = env.ambient_light_color.lerp(Color(.74, .83, 1.0), clampf(flash, 0, .8))
		env.fog_light_color = env.fog_light_color.lerp(Color(.62, .70, .86), clampf(flash * .30, 0, .5))
	_sky(day, cover, dark, sand, fk, hc, rain, fogk, bz, snow, aur, sun_free, shut)


func _sky(day: float, cover: float, dark: float, sand: float, fk: float, hc: Color, rain: float, fogk: float, bz: float, snow: float, aur: float, sun_free: float, shut: float) -> void:
	if not main.has_meta("valley_night_sky"): return
	var m: ShaderMaterial = (main.get_meta("valley_night_sky") as Sky).sky_material
	var sc: Color = (main.sun.light_color as Color).lerp(Color(.86, .90, .95), shut * .9) * sun_free * lerpf(1.0, .42, maxf(smoothstep(.6, .95, cover), dark))
	var am := Color(.40, .52, .70).lerp(Color(.30, .33, .365), smoothstep(.5, .9, cover)).lerp(Color(.50, .53, .58), snow * .7) * lerpf(.035, 1.0, day)
	am = am.lerp(am * .42, dark)
	m.set_shader_parameter("wx_noise", noise3)
	m.set_shader_parameter("wx_cover", clampf(cover, 0, 1) if cover > .16 else 0.0)
	m.set_shader_parameter("wx_dark", dark)
	m.set_shader_parameter("wx_dust", sand)
	m.set_shader_parameter("wx_haze", clampf(maxf(fk * .55, maxf(maxf(fogk, bz), maxf(rain, snow) * .90)), 0, 1))
	var hl: Color = main.env.fog_light_color.srgb_to_linear() # el entorno la pasa a lineal; aquí hay que hacerlo a mano
	m.set_shader_parameter("wx_haze_col", Vector3(hl.r, hl.g, hl.b))
	m.set_shader_parameter("wx_sun_col", Vector3(sc.r, sc.g, sc.b) * 1.15)
	m.set_shader_parameter("wx_amb_col", Vector3(am.r, am.g, am.b))
	m.set_shader_parameter("wx_drift", cloud_drift)
	m.set_shader_parameter("wx_flash", flash)
	m.set_shader_parameter("wx_flash_dir", _flash_dir)
	m.set_shader_parameter("wx_bow", float(s.bow) * (1.0 - shut * .6))
	m.set_shader_parameter("wx_aurora", aur)
	m.set_shader_parameter("wx_clock", clock)


## Niebla con volumen (solo Forward+): el sol y los relámpagos se ven dentro de ella.
func _volume(day: float, hc: Color, rain: float, fogk: float, bz: float, sand: float, snow: float, dark: float, cp: Vector3) -> void:
	var env: Environment = main.env
	var dn := fogk * .030 + rain * .006 + bz * .022 + sand * .022 + snow * .004
	var on := dn > .002 and outdoors > .5
	mist.visible = on
	if not on:
		env.volumetric_fog_enabled = main.valley_mode == 2
		return
	env.volumetric_fog_enabled = true
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 1.0
	env.volumetric_fog_sky_affect = 1.0
	env.volumetric_fog_density = 0.0
	mist_mat.set_shader_parameter("density", dn)
	mist_mat.set_shader_parameter("base_y", Land.ground(cp.x, cp.z) + 1.0)
	mist_mat.set_shader_parameter("height", lerpf(16.0, 60.0, clampf(rain + bz + sand, 0, 1)))
	mist_mat.set_shader_parameter("clump", lerpf(.85, .6, bz))
	# que devuelva justo el color de la niebla de lejos: si no, tiñe dos veces y sale roja o azul
	var f := hc.srgb_to_linear()
	var a := env.ambient_light_color.srgb_to_linear() * maxf(env.ambient_light_energy, .02)
	mist_mat.set_shader_parameter("col", Vector3(clampf(f.r / maxf(a.r, .001), 0, 1), clampf(f.g / maxf(a.g, .001), 0, 1), clampf(f.b / maxf(a.b, .001), 0, 1)))
	mist_mat.set_shader_parameter("drift", -wind_v * clock * (1.2 + 12.0 * float(s.wind) * maxf(bz, sand)))


# ---------------- lo que cae ----------------
func _fall(dt: float, rain: float, snow: float, hail: float, sand: float, bz: float, wind: float, gust: float, day: float, cp: Vector3) -> void:
	var wv := Vector3(wind_v.x, 0, wind_v.y) * wind * gust
	var env: Environment = main.env
	# las gotas devuelven la luz del cielo que tienen detrás
	var l := env.fog_light_color.lerp(env.ambient_light_color, .4) * lerpf(.9, 1.35, day)
	var drop := l.lerp(Color(1, 1, 1), .12 * day) + Color(.5, .6, .8) * flash
	var white := (env.ambient_light_color * env.ambient_light_energy * 1.05).lerp(Color(.95, .97, 1.0), .35 * day) + Color(.4, .5, .7) * flash
	var dirt := Color(.50, .335, .19) * lerpf(.12, 1.0, day)
	var o := outdoors
	if o > .01 and (rain > .01 or snow > .01 or hail > .01): _ground(cp)
	var rv := wv * 11.0 + Vector3(0, -9.2, 0)
	_put("rain", dt, rain * o, rv, drop, sqrt(rain))
	_put("rain_far", dt, smoothstep(.15, 1.0, rain) * o, rv * 1.05, drop, 1.0)
	_put("splash", dt, rain * o, rv, drop, 1.0)
	_put("ring", dt, rain * o, rv, drop, 1.0)
	var sv := wv * lerpf(4.5, 17.0, bz) + Vector3(0, lerpf(-1.15, -2.6, bz), 0)
	_put("snow", dt, snow * o, sv, white, 1.0)
	_put("snow_far", dt, snow * o, sv * 1.05, white, 1.0)
	_put("hail", dt, hail * o, wv * 10.0, white, 1.0)
	_put("grain", dt, sand * o, wv * 19.0 + Vector3(0, -.8, 0), dirt * 1.1, 1.0)
	var pk := maxf(sand, maxf(bz * .85, smoothstep(.62, .95, wind) * .12 * (1.0 - rain)))
	_put("puff", dt, pk * o, wv * 13.0, dirt if sand > .1 else white * .95, pk)
	_put("leaf", dt, smoothstep(.45, .95, wind) * (1.0 - bz) * o, wv * 10.0 + Vector3(0, -.7, 0), Color(1, 1, 1) * lerpf(.12, .85, day) * lerpf(1.0, .6, float(s.dark)), 1.0)


func _put(id: String, dt: float, k: float, vel: Vector3, col: Color, alpha: float) -> void:
	var n: MeshInstance3D = layers[id]
	n.visible = k > .01
	if not n.visible: return
	drifts[id] += vel * dt
	var m: ShaderMaterial = mats[id]
	var t: Color = m.get_meta("tint")
	m.set_shader_parameter("amount", clampf(k, 0, 1))
	m.set_shader_parameter("drift", drifts[id])
	m.set_shader_parameter("vel", vel)
	m.set_shader_parameter("clock", clock)
	m.set_shader_parameter("tint", Vector4(col.r, col.g, col.b, t.a * alpha))


# ---------------- rayos ----------------
func _lightning(dt: float, wx: Dictionary, w, storm: float, cp: Vector3) -> void:
	var at: Vector3 = wx.get("strike", Vector3.ZERO)
	if float(wx.get("strike_t", 0.0)) > 0.0 and at != _strike:
		_strike = at
		_flash_t = 0.0
		var dist := Vector2(at.x - cp.x, at.z - cp.z).length()
		_flash_k = clampf(1.25 - dist / 190.0, .45, 1.0)
		_flash_dir = Vector3(at.x - cp.x, 60, at.z - cp.z).normalized()
		var wet := false
		if w.has_meta("valley_water"): # en el agua el rayo muere en la superficie y no deja quemadura
			var y: float = w.get_meta("valley_water").surface_at(Vector2(at.x, at.z), at.y - .9)
			if y != WaterMotion.NO_SURFACE and y > at.y:
				at.y = y
				wet = true
		_build_bolt(at)
		bolt.visible = true
		bolt_light.position = at + Vector3(0, 9, 0)
		if not wet: _scorch(at)
	# relámpagos dentro de la nube, sin rayo a tierra
	_sheet -= dt * storm
	if _sheet <= 0.0:
		_sheet = rng.randf_range(1.2, 5.0)
		if _flash_t > .8:
			_flash_t = 0.0
			_flash_k = rng.randf_range(.16, .42)
			var a := rng.randf() * TAU
			_flash_dir = Vector3(sin(a), rng.randf_range(.15, .8), cos(a)).normalized()
	_flash_t += dt
	# descarga principal y dos o tres repeticiones que se apagan
	var f := 0.0
	for p in [[0.0, 1.0], [.075, .55], [.17, .85], [.31, .35]]:
		if _flash_t >= p[0]: f = maxf(f, float(p[1]) * exp(-(_flash_t - float(p[0])) * 17.0))
	flash = f * _flash_k
	if bolt.visible:
		if _flash_t > .5:
			bolt.visible = false
		bolt_mat.set_shader_parameter("power", clampf(f * 1.6, 0, 1))
		bolt_light.visible = bolt.visible
		bolt_light.light_energy = f * 34.0
	for q in scorch:
		q.t -= dt
		var n: Node3D = q.n
		if q.t <= 0.0: n.visible = false
		elif q.n is Decal: q.n.albedo_mix = clampf(float(q.t) / 12.0, 0, 1) * .92


func _build_bolt(at: Vector3) -> void:
	var top := at + Vector3(rng.randf_range(-60, 60), rng.randf_range(330, 420), rng.randf_range(-60, 60))
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var main_l := _jag(top, at, 6, .13)
	_strip(main_l, .34, v, nn, uv)
	for i in range(3, main_l.size() - 4):
		if rng.randf() > .20: continue
		var p: Vector3 = main_l[i]
		var L := (p.y - at.y) * rng.randf_range(.18, .55)
		var a := rng.randf() * TAU
		var e := p + Vector3(sin(a) * L * .8, -L, cos(a) * L * .8)
		var br := _jag(p, e, 4, .17)
		_strip(br, rng.randf_range(.07, .16), v, nn, uv)
		if rng.randf() < .5:
			var q: Vector3 = br[br.size() / 2]
			_strip(_jag(q, q + Vector3(rng.randf_range(-.5, .5), -.6, rng.randf_range(-.5, .5)) * L * .5, 3, .2), .05, v, nn, uv)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(at - Vector3(400, 50, 400), Vector3(800, 600, 800))
	bolt.mesh = m


## Línea quebrada por mitades: cada mitad se desvía en proporción a su largo.
func _jag(a: Vector3, b: Vector3, depth: int, k: float) -> Array:
	var pts := [a, b]
	for d in depth:
		var out := [pts[0]]
		for i in range(1, pts.size()):
			var p: Vector3 = pts[i - 1]
			var q: Vector3 = pts[i]
			var L := p.distance_to(q) * k
			out.append((p + q) * .5 + Vector3(rng.randf_range(-L, L), rng.randf_range(-L, L) * .4, rng.randf_range(-L, L)))
			out.append(q)
		pts = out
	return pts


func _strip(pts: Array, wd: float, v: PackedVector3Array, nn: PackedVector3Array, uv: PackedVector2Array) -> void:
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var d := (b - a).normalized()
		a -= d * wd * .4
		b += d * wd * .4
		for c in [[a, 0.0], [a, 1.0], [b, 0.0], [a, 1.0], [b, 1.0], [b, 0.0]]:
			v.append(c[0]); nn.append(d); uv.append(Vector2(c[1], wd))


## Quemadura en el suelo donde cayó, con un hilo de humo.
func _scorch(at: Vector3) -> void:
	if not forward: return
	var q: Dictionary
	if scorch.size() < 6:
		var d := Decal.new()
		d.size = Vector3(4.6, 4.0, 4.6)
		var g := Gradient.new()
		g.set_color(0, Color(.012, .010, .008, .96))
		g.set_color(1, Color(.03, .025, .02, 0))
		g.add_point(.35, Color(.02, .016, .012, .85))
		var tx := GradientTexture2D.new()
		tx.gradient = g
		tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(.5, .5)
		tx.fill_to = Vector2(1, .5)
		d.texture_albedo = tx
		add_child(d)
		var sm := CPUParticles3D.new()
		sm.amount = 22
		sm.lifetime = 3.2
		sm.direction = Vector3.UP
		sm.spread = 12.0
		sm.gravity = Vector3(0, .35, 0)
		sm.initial_velocity_min = .5
		sm.initial_velocity_max = 1.1
		sm.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = .5
		var cv := Curve.new()
		cv.add_point(Vector2(0, .25)); cv.add_point(Vector2(1, 1))
		sm.scale_amount_curve = cv
		var cr := Gradient.new()
		cr.set_color(0, Color(.32, .32, .33, .0)); cr.set_color(1, Color(.5, .5, .52, 0.0)); cr.add_point(.2, Color(.34, .34, .35, .22))
		sm.color_ramp = cr
		var qm := QuadMesh.new()
		qm.size = Vector2(1.7, 1.7)
		var mt := StandardMaterial3D.new()
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mt.vertex_color_use_as_albedo = true
		var g2 := Gradient.new()
		g2.set_color(0, Color(1, 1, 1, 1)); g2.set_color(1, Color(1, 1, 1, 0))
		var t2 := GradientTexture2D.new()
		t2.gradient = g2; t2.fill = GradientTexture2D.FILL_RADIAL; t2.fill_from = Vector2(.5, .5); t2.fill_to = Vector2(1, .5)
		mt.albedo_texture = t2
		qm.material = mt
		sm.mesh = qm
		d.add_child(sm)
		sm.set_meta("no_toon", true)
		q = {"n": d, "t": 0.0, "sm": sm}
	else:
		q = scorch.pop_front()
	scorch.append(q)
	q.t = 75.0
	q.n.visible = true
	q.n.global_position = at
	q.n.rotation.y = rng.randf() * TAU
	q.sm.one_shot = true
	q.sm.restart()


# ---------------- tornado ----------------
func _tornado(tor: Array, day: float, cp: Vector3) -> void:
	tornado.visible = tor.size() >= 3 and float(tor[2]) > .01
	if not tornado.visible: return
	var x := float(tor[0])
	var z := float(tor[1])
	var tall := clampf(Vector2(x - cp.x, z - cp.z).length() / 130.0, 1.0, 4.5) # de lejos tiene que llegar a la nube
	tornado.scale = Vector3(1, tall, 1)
	tornado.global_position = Vector3(x, Land.ground(x, z) + 70.0 * tall, z)
	tornado_mat.set_shader_parameter("tall", tall)
	var fc: Color = main.env.fog_light_color
	var lit := fc.srgb_to_linear() * lerpf(1.0, 1.25, day)
	tornado_mat.set_shader_parameter("clock", clock)
	tornado_mat.set_shader_parameter("strength", float(tor[2]))
	tornado_mat.set_shader_parameter("lit", Vector3(lit.r, lit.g, lit.b) + Vector3.ONE * flash * .5)
	tornado_mat.set_shader_parameter("dark", Vector3(lit.r, lit.g, lit.b) * .16)
	tornado_mat.set_shader_parameter("dirt", Vector3(.095, .074, .052) * lerpf(.25, 1.0, day))
	tornado_mat.set_shader_parameter("sun_dir", main.sun.global_basis.z)


## La hierba y las matas comparten foliage_wind.gd: más fuerza y más prisa con el temporal.
func _plants(k: float) -> void:
	var r = main.valley_renderer
	if r == null or r.flora == null: return
	r.flora.wind.gale = clampf(k, 0, 1.2)
	r.flora.wind.blow = blow
	r.flora.wind.gale_dir = wind_v
