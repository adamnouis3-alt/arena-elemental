## Retoques de aspecto y poses de la fauna (petición del usuario), llamados desde creature_visual.gd:
##  - bear_shape: el oso GLB con el cuerpo mucho mayor que la cabeza (torso ×BEAR_TORSO alrededor de la
##    barriga, cabeza ×BEAR_HEAD pegada al frente del torso, patas más gruesas y separadas) y un pivote en
##    las patas traseras ("Erguido") para ponerse de pie rugiendo;
##  - after_anim: poses que la marcha de la referencia no tiene: oso erguido (pose 3), lobo comiendo
##    (o.eat: cabeza abajo masticando) o aullando (pose 4: hocico al cielo), ciervo pastando (o.graze).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const BEAR_TORSO := Vector3(1.4, 1.3, 1.25)
const BEAR_BELLY := Vector3(0.0, 0.55, -0.06) # centro de la escala del torso (la barriga no baja)
const BEAR_HEAD := 0.7
const BEAR_HEAD_POS := Vector3(0.0, 1.5, 1.2)
const BEAR_LEG := Vector3(1.35, 1.0, 1.3)
const BEAR_REAR_Z := -0.8 # patas traseras: pivote al erguirse
const BEAR_REAR := -0.95 # rad (hocico arriba)


const SWIPE_T := 0.45 # = wildlife.gd pose_t del zarpazo
const BEAR_LEG_LEN := 1.08 # cadera → suelo en el modelo


## Paso del oso sin patinar: amplitud (rad) y ritmo (rad/s) tales que el pie apoyado retrocede a la
## velocidad del suelo: 2·L·escala·sin(amp) por medio ciclo (π/ritmo) = sp.
static func bear_gait(sp: float, sc: float) -> Vector2:
	if sp < 0.05:
		return Vector2(0.0, 3.0)
	var amp := minf(minf(0.6, 0.12 + sp * 0.055), sp * 0.3)
	var rate := sp * PI / (2.0 * BEAR_LEG_LEN * maxf(0.3, sc) * sin(amp))
	if rate > 15.0: # muy deprisa: zancada más larga en vez de más ritmo
		rate = 15.0
		amp = minf(0.75, asin(clampf(sp * PI / (2.0 * BEAR_LEG_LEN * maxf(0.3, sc) * rate), 0.0, 0.99)))
	return Vector2(amp, maxf(rate, 3.0))


## `src` es el sub-árbol GLB del oso ya enlazado (cv.legs / head / torso / tail). Devuelve el pivote.
static func bear_shape(cv: Node3D, src: Node3D) -> Node3D:
	var torso: Node3D = cv.torso
	torso.scale = BEAR_TORSO
	torso.position = BEAR_BELLY - BEAR_BELLY * BEAR_TORSO
	torso.set_meta("base_scale", BEAR_TORSO)
	var head: Node3D = cv.head
	head.scale = Vector3.ONE * BEAR_HEAD
	head.position = BEAR_HEAD_POS
	for leg in cv.legs:
		var l := leg as Node3D
		l.scale = BEAR_LEG
		l.position = Vector3(l.position.x * BEAR_LEG.x, l.position.y, l.position.z * BEAR_TORSO.z)
	var tail: Node3D = cv.tail
	tail.position = Vector3(0, (tail.position.y - BEAR_BELLY.y) * BEAR_TORSO.y + BEAR_BELLY.y, tail.position.z * BEAR_TORSO.z)
	var piv := Node3D.new()
	piv.name = "Erguido"
	piv.position = Vector3(0, 0, BEAR_REAR_Z)
	var par := src.get_parent()
	if par != null:
		par.remove_child(src)
	piv.add_child(src)
	src.position = Vector3(0, 0, -BEAR_REAR_Z)
	cv.add_child(piv)
	cv.set_meta("rear_piv", piv)
	return piv


static func after_anim(cv: Node3D, o: Dictionary, sp: float, t: float, dt: float) -> void:
	var head: Node3D = cv.head
	var jaw: Node3D = cv.jaw
	if head == null or jaw == null:
		return
	var pose: int = int(o.get("pose", 0))
	var k := minf(1.0, dt * 8.0)
	var wob: float = float(o.get("wob", 0.0))
	if cv.bear:
		var torso: Node3D = cv.torso
		var bs: Vector3 = torso.get_meta("base_scale", Vector3.ONE)
		torso.scale = Vector3(bs.x, bs.y * torso.scale.y, bs.z)
		var piv = cv.get_meta("rear_piv", null)
		var up := pose == 3
		if piv != null:
			var p3 := piv as Node3D
			p3.rotation.x = JS.lerp_js(p3.rotation.x, BEAR_REAR if up else 0.0, minf(1.0, dt * (6.0 if up else 4.0)))
			var r: float = clampf(p3.rotation.x / BEAR_REAR, 0.0, 1.0)
			if r > 0.01:
				head.rotation.x += 0.55 * r # mira al frente, no al cielo
				for i in [1, 3]: # zarpas delanteras en alto
					var lg: Node3D = cv.legs[i]
					lg.rotation.x = JS.lerp_js(lg.rotation.x, -1.1 + 0.25 * sin(t * 6.0 + i), r)
				jaw.rotation.x = JS.lerp_js(jaw.rotation.x, 0.75, k * r)
			elif pose == 1:
				# zarpazo: alza la pata delantera derecha y la descarga, el cuerpo carga hacia delante
				var ph := clampf(1.0 - float(o.get("pose_t", 0.0)) / SWIPE_T, 0.0, 1.0)
				var up_k := smoothstep(0.0, 0.35, ph)
				var down_k := smoothstep(0.35, 0.7, ph)
				var paw: Node3D = cv.legs[3]
				paw.rotation.x = lerpf(lerpf(paw.rotation.x, -1.6, up_k), 0.35, down_k)
				p3.rotation.x = lerpf(-0.22 * up_k, 0.08, down_k)
				head.rotation.x += lerpf(-0.2 * up_k, 0.25, down_k)
				jaw.rotation.x = JS.lerp_js(jaw.rotation.x, 0.6, k)
		if bool(o.get("charging", false)):
			head.rotation.x += 0.22 # carga con la cabeza baja
		return
	if cv.wolf:
		if bool(o.get("eat", false)):
			head.rotation.x += 0.75
			jaw.rotation.x = 0.15 + 0.25 * maxf(0.0, sin(t * 9.0 + wob))
		elif pose == 4: # aullido
			head.rotation.x -= 0.95
			jaw.rotation.x = JS.lerp_js(jaw.rotation.x, 0.45, k)
		return
	if cv.kind == "ciervo" and bool(o.get("graze", false)) and sp < 0.3:
		head.rotation.x += 0.9 + 0.05 * sin(t * 2.0 + wob)


# ======================================================================= pelajes (creature_profiles.gd)
## Un material de superposición compartido e iluminado que pinta encima de la textura (capa y marcas con
## su alfa: lomo oscuro, rayas, manchas, vientre claro, por ruido en el espacio del modelo). Los valores
## van en uniformes normales de un material compartido por pelaje (tipo + pelaje + una de SEEDS semillas): pocos
## materiales y ningún uniforme por instancia (cada pieza de cada animal gastaba 4 huecos del búfer global de 4096
## y en sitios llenos se desbordaba). (blend_mul no sirve: con el resplandor del renderizador de compatibilidad sale negro.)
const SKIN_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform vec4 coat = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 mark = vec4(1.0, 1.0, 1.0, 0.0);
uniform float pat = 0.0;
uniform float seed = 0.0;
varying vec3 lp;
varying vec3 wn;
float h3(vec3 p) { p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3)); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	lp = VERTEX;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	float nz = n3(lp * 4.0 + vec3(seed));
	float m = 0.0;
	int p = int(pat + 0.5);
	if (p == 1) { m = smoothstep(0.3, 0.75, wn.y + (nz - 0.5) * 0.6); }
	else if (p == 2) { m = smoothstep(0.55, 0.8, sin((lp.z + lp.x * 0.3) * 14.0 + nz * 4.0) * 0.5 + 0.5) * smoothstep(-0.4, 0.3, wn.y + 0.2); }
	else if (p == 3) { m = smoothstep(0.6, 0.72, n3(lp * 9.0 + vec3(seed * 3.0))); }
	else if (p == 4) { m = smoothstep(0.0, 0.6, -wn.y + (nz - 0.5) * 0.4); }
	vec4 c = mix(coat, mark, m);
	ALBEDO = c.rgb * (0.9 + 0.2 * nz);
	ALPHA = c.a * (0.85 + 0.3 * nz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
static var _skin_sh: Shader
static var _skin_mats := {} # "coat|mark|pat|seed" -> ShaderMaterial
const SEEDS := 8


static func skin_material(sk: Array = [], seed: float = 0.0) -> ShaderMaterial:
	if _skin_sh == null:
		_skin_sh = Shader.new()
		_skin_sh.code = SKIN_SHADER
	var key := "" if sk.is_empty() else "%s|%s|%s|%s" % [sk[1], sk[2], sk[3], seed]
	var m: ShaderMaterial = _skin_mats.get(key)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = _skin_sh
		if not sk.is_empty():
			m.set_shader_parameter("coat", sk[1])
			m.set_shader_parameter("mark", sk[2])
			m.set_shader_parameter("pat", float(sk[3]))
			m.set_shader_parameter("seed", seed)
		_skin_mats[key] = m
	return m


## Pone el pelaje del individuo (mismo id → mismo pelaje en todos los equipos y al cargar partida).
static func apply_skin(cv: Node3D, o: Dictionary) -> void:
	var Prof = load("res://scripts/data/creature_profiles.gd")
	var sk: Array = Prof.skin(String(cv.get("kind")), o.get("id", ""))
	cv.set_meta("skin", sk[0] if not sk.is_empty() else "")
	if sk.is_empty():
		return
	var seed: float = floorf(Prof.roll(o.get("id", ""), 91) * SEEDS) * (50.0 / SEEDS)
	var mat := skin_material(sk, seed)
	for n in cv.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.name == "Hilo":
			continue
		mi.material_overlay = mat


# ======================================================================= poses de emboscada y forcejeo
const POSE_PIN := 6 # afflictions.gd: encima de su presa
const POSE_THROWN := 7 # despedido al forcejear
const POSE_HIDE := 8 # creature_roles.gd: agazapado / enterrado / colgado
const THROWN_T := 0.6


static func pose_fx(cv: Node3D, o: Dictionary, t: float, dt: float) -> void:
	var pose: int = int(o.get("pose", 0))
	var k := minf(1.0, dt * 8.0)
	var sc: float = cv.scale.y
	var kind := String(cv.get("kind"))
	var glb := kind == "lobo" or kind == "oso" or kind == "ciervo" or kind == "jabali" or kind == "alfa" # la marcha los repone cada fotograma
	var head: Node3D = cv.get("head") if glb else null
	var jaw: Node3D = cv.get("jaw") if glb else null
	var gy: float = Terrain.ground(cv.position.x, cv.position.z)
	var air: float = cv.position.y - gy
	# agazapado / enterrado / colgado
	var cr: float = JS.lerp_js(float(cv.get_meta("crouch", 0.0)), 1.0 if pose == POSE_HIDE else 0.0, k)
	cv.set_meta("crouch", cr)
	var hang := kind == "arana" and air > 1.2 and pose == POSE_HIDE
	var th = cv.get_meta("thread") if cv.has_meta("thread") else null
	if hang:
		cv.rotation.z = PI # boca abajo, colgada de su hilo
		cv.position.y += 0.4 * sc
		if th == null:
			th = MeshInstance3D.new()
			th.name = "Hilo"
			var cm := CylinderMesh.new()
			cm.top_radius = 0.012
			cm.bottom_radius = 0.012
			cm.height = 1.0
			cm.radial_segments = 4
			th.mesh = cm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.92, 0.92, 0.95, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			th.material_override = m
			cv.add_child(th)
			cv.set_meta("thread", th)
		var len := maxf(0.5, 6.0 - air) / maxf(0.1, sc)
		(th as MeshInstance3D).visible = true
		(th as MeshInstance3D).scale = Vector3(1, len, 1)
		(th as MeshInstance3D).position = Vector3(0, -len * 0.5, 0) # cv está del revés: -y local es arriba
	elif th != null:
		(th as MeshInstance3D).visible = false
	if cr > 0.01 and not hang:
		if kind == "escorpion": # enterrado en la arena: solo asoman el lomo y el aguijón
			cv.position.y -= 0.75 * cr * sc
		else:
			cv.scale.y = sc * (1.0 - 0.32 * cr)
			if head != null:
				head.rotation.x += 0.3 * cr
	# encima de su presa: cabeza abajo, mordiscos rápidos
	if pose == POSE_PIN:
		var b := sin(t * 13.0 + float(o.get("wob", 0.0)))
		cv.rotation.x = JS.lerp_js(cv.rotation.x, 0.32, k)
		cv.position.y += 0.06 * b * sc
		if head != null:
			head.rotation.x += 0.45 + 0.3 * b
		if jaw != null:
			jaw.rotation.x = 0.15 + 0.4 * maxf(0.0, b)
	# despedido: da una vuelta de campana
	var tt: float = float(cv.get_meta("thrown_t", 0.0))
	if pose == POSE_THROWN:
		tt = minf(THROWN_T, tt + dt)
		var side := 1.0 if int(hash(String(o.get("id", "")))) % 2 == 0 else -1.0
		cv.rotation.z = side * TAU * smoothstep(0.0, 1.0, tt / THROWN_T)
		cv.position.y += sin(PI * tt / THROWN_T) * 0.8 * sc
	else:
		tt = 0.0
	cv.set_meta("thrown_t", tt)
	# salto: el cuerpo se estira, nariz arriba al subir y abajo al caer
	var ly: float = float(cv.get_meta("ly", cv.position.y))
	cv.set_meta("ly", cv.position.y)
	if pose == 0 and air > 0.3 and not hang and dt > 0:
		var vy := (cv.position.y - ly) / dt
		cv.rotation.x = clampf(-vy * 0.07, -0.5, 0.5)
		if head != null:
			head.rotation.x -= 0.2
		if jaw != null:
			jaw.rotation.x = maxf(jaw.rotation.x, 0.45)
