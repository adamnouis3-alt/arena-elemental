## Volar ya no es libre (petición del dueño, no está en la referencia): hace falta llevar puestas las Botas de
## levitación (botas_lev, ranura «botas») o tener activo el Hechizo de vuelo (h_vuelo, se lee como un pergamino).
##   - Botas: vuelas mientras las lleves, gastando maná como siempre (player_sim.gd; la pluma y Alas ligeras
##     lo abaratan). Dan además el +15 % de velocidad de cualquier bota (player_state.gd spd_mul).
##   - Hechizo: SPELL_T segundos de vuelo sin gastar maná. Avisa cuando quedan WARN_T s.
## Si se acaba el hechizo o te quitas las botas en el aire, caes despacio hasta el suelo (sin daño por caída).
## ref_data.gd llama a install(t) para añadir los objetos y las recetas sin tocar el JSON de la referencia.
extends RefCounted

const BOOTS := "botas_lev"
const SPELL := "h_vuelo"
const SPELL_T := 90.0 # duración del hechizo (s)
const WARN_T := 10.0 # aviso antes de que se acabe
const FEATHER_T := 1.0 # marca de caída lenta al perder el vuelo en el aire (dura hasta aterrizar)
const FEATHER_VY := -4.5 # velocidad máxima de caída con la caída lenta
const NEED_MSG := "Para volar necesitas Botas de levitación (equipadas) o el Hechizo de vuelo"

const ITEMS := {
	"botas_lev": {"n": "Botas de levitación", "c": "#9ad8ff", "rar": 3,
		"d": "Botas de seda con runas de viento. Llévalas puestas para volar (G o tres saltos) gastando maná."},
	"h_vuelo": {"n": "Hechizo de vuelo", "c": "#c8f0ff", "rar": 2,
		"d": "Pergamino de viento. Al leerlo puedes volar 90 s sin gastar maná. Si se acaba en el aire, caes despacio."},
}
const EQUIP := {"botas_lev": {"s": "botas", "d": "+15 % de velocidad · permiten volar (G o tres saltos) gastando maná"}}
const USE := {"h_vuelo": {"b": "Leer", "m": "Hechizo de vuelo: puedes volar 90 s sin gastar maná (G o tres saltos)"}}
const RECIPES := [
	{"k": "botas_lev", "d": "Botas con un hechizo de levitación: permiten volar", "st": "arcana", "need": {"botas": 1, "nrayo": 2, "cristal": 3}},
	{"k": "h_vuelo", "d": "90 s de vuelo sin gastar maná", "st": "arcana", "need": {"cristal": 2, "seda": 2}},
]


static func install(t: Dictionary) -> void:
	for pair in [["ITEMS", ITEMS], ["EQUIP", EQUIP], ["USE", USE]]:
		if not t.has(pair[0]):
			continue
		var dst: Dictionary = t[pair[0]]
		for k in pair[1]:
			if not dst.has(k):
				dst[k] = pair[1][k].duplicate(true)
	if t.has("RECIPES"):
		for r in RECIPES:
			if not (t.RECIPES as Array).any(func(x): return x.k == r.k):
				t.RECIPES.append(r.duplicate(true))


## Lleva las botas puestas.
static func has_boots(P) -> bool:
	return P.eq.get("botas") == BOOTS


## Puede volar ahora mismo (botas o hechizo activo).
static func can_fly(P) -> bool:
	return has_boots(P) or float(P.get_meta("fly_t", 0.0)) > 0.0


## Vuela gracias al hechizo (no gasta maná).
static func spell_on(P) -> bool:
	return float(P.get_meta("fly_t", 0.0)) > 0.0


## Leer el Hechizo de vuelo (inventory_ops.gd _apply).
static func read_spell(w) -> void:
	w.P.set_meta("fly_t", SPELL_T)
	w.P.set_meta("fly_warn", false)
	w.fx({"k": "burst", "p": w.P.pos + Vector3(0, 1, 0), "c": "#c8f0ff"})


## Cada tick del jugador (player_sim.gd): cuenta el hechizo y quita el vuelo si ya no se puede.
static func tick(w, dt: float) -> void:
	var P = w.P
	var ft := float(P.get_meta("fly_t", 0.0))
	if ft > 0.0:
		ft = maxf(0.0, ft - dt)
		P.set_meta("fly_t", ft)
		if ft <= WARN_T and ft > 0.0 and not bool(P.get_meta("fly_warn", false)) and not has_boots(P):
			P.set_meta("fly_warn", true)
			w.msg("El hechizo de vuelo se acaba en %d s" % int(ceil(ft)))
		if ft <= 0.0 and not has_boots(P):
			w.msg("Se acabó el hechizo de vuelo")
	# solo el vuelo que empezó set_fly (fly_on); quien pone P.fly a mano (pruebas, admin) no se ve afectado
	if P.fly and bool(P.get_meta("fly_on", false)) and not can_fly(P):
		P.fly = false
		P.set_meta("fly_on", false)
		P.set_meta("feather_t", FEATHER_T)
	# la caída lenta dura hasta tocar suelo o agua (aunque se pierda el vuelo muy alto)
	if float(P.get_meta("feather_t", 0.0)) > 0.0 and (P.on_ground or P.swim or P.fly):
		P.set_meta("feather_t", 0.0)


## Caída lenta: limita la velocidad de caída mientras dure (player_sim.gd tras la gravedad).
static func feather(P, vy: float) -> float:
	if float(P.get_meta("feather_t", 0.0)) > 0.0:
		return maxf(vy, FEATHER_VY)
	return vy


## Con caída lenta activa, el aterrizaje no hace daño.
static func feathered(P) -> bool:
	return float(P.get_meta("feather_t", 0.0)) > 0.0
