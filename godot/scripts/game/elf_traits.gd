extends RefCounted
## Rasgos del elfo: color de pelo, largo, tono de piel y color de ojos. De momento solo en el visor de la cara
## (tools/face_viewer.gd: H, J, K, O); aún no van al juego. Se guardan en user://aspecto.cfg, sección «rasgos».
## Los ojos solo cambian donde la cara lleva globos propios (elf_face.gd): en el juego van pintados en la textura.

const CFG := "user://aspecto.cfg"
const HAIR := [["Plata", Color(0.84, 0.84, 0.87)], ["Blanco", Color(0.96, 0.96, 0.98)], ["Rubio", Color(1.0, 0.84, 0.50)],
	["Cobre", Color(0.72, 0.38, 0.20)], ["Castaño", Color(0.40, 0.27, 0.18)], ["Negro", Color(0.13, 0.12, 0.115)]]
const LENGTH := [["Largo", 1.0], ["Media melena", 0.62], ["Corto", 0.36]]
## multiplica el color de la piel pintada (1 = como está)
const SKIN := [["Pálida", Color(1.0, 1.0, 1.0)], ["Clara", Color(1.03, 0.97, 0.92)], ["Tostada", Color(0.86, 0.74, 0.62)],
	["Morena", Color(0.68, 0.55, 0.47)], ["Oscura", Color(0.48, 0.39, 0.35)], ["Ceniza", Color(0.92, 0.94, 1.02)]]
## color medio del iris (sRGB, 0-255 / 255); el azul es el de siempre
const EYES := [["Azul", Color8(76, 94, 112)], ["Gris", Color8(98, 104, 110)], ["Verde", Color8(72, 100, 74)],
	["Avellana", Color8(108, 88, 56)], ["Castaño", Color8(78, 54, 36)], ["Ámbar", Color8(150, 104, 40)], ["Violeta", Color8(98, 78, 128)]]
const KEYS := {"pelo": HAIR, "largo": LENGTH, "piel": SKIN, "ojos": EYES}

static var rev := 0 # sube con cada cambio: quien pinta al elfo vuelve a teñir
static var _now := {}


static func pick(key: String) -> int:
	if _now.is_empty():
		var c := ConfigFile.new()
		var ok := c.load(CFG) == OK
		for k in KEYS:
			var i = c.get_value("rasgos", k, 0) if ok else 0
			_now[k] = clampi(int(i) if (i is int or i is float) else 0, 0, (KEYS[k] as Array).size() - 1)
	return _now.get(key, 0)


static func choose(key: String, i: int, persist := true) -> void:
	if not KEYS.has(key):
		return
	pick(key)
	_now[key] = posmod(i, (KEYS[key] as Array).size())
	rev += 1
	if persist:
		var c := ConfigFile.new()
		c.load(CFG) # conserva el aspecto y el yelmo de elf_skin.gd
		for k in KEYS:
			c.set_value("rasgos", k, _now[k])
		c.save(CFG)


## Siguiente opción (las teclas del visor). Devuelve su nombre.
static func next(key: String, persist := true) -> String:
	choose(key, pick(key) + 1, persist)
	return label(key)


static func label(key: String) -> String:
	return String(KEYS[key][pick(key)][0])


static func hair() -> Color:
	return HAIR[pick("pelo")][1]


static func length() -> float:
	return LENGTH[pick("largo")][1]


static func skin() -> Color:
	return SKIN[pick("piel")][1]


static func iris() -> Color:
	return EYES[pick("ojos")][1]


## Tiñe y corta el pelo de tiras de elf_hair.gd (y las hebras de elf_strands.gd si se pasan sus materiales).
static func dye_hair(model: Node, strands: Array = [], under_dark := 0.0) -> void:
	for mi: MeshInstance3D in model.find_children("elf_hair*", "MeshInstance3D", true, false):
		var m := mi.get_surface_override_material(0) as ShaderMaterial
		if m != null:
			m.set_shader_parameter("tint", hair().darkened(under_dark))
			m.set_shader_parameter("cut", length())
	# el cuero cabelludo trae pintado el pelo plateado: sin teñirlo, con pelo oscuro quedaba una raya clara en el nacimiento
	var k := hair() / HAIR[0][1]
	for mi: MeshInstance3D in model.find_children("elf_scalp*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var b := mi.get_surface_override_material(i)
			if b == null:
				b = mi.mesh.surface_get_material(i)
			if b is BaseMaterial3D:
				if not b.has_meta("rasgos"):
					b = b.duplicate()
					b.set_meta("rasgos", (b as BaseMaterial3D).albedo_color)
					mi.set_surface_override_material(i, b)
				(b as BaseMaterial3D).albedo_color = (b.get_meta("rasgos") as Color) * Color(k.r, k.g, k.b)
	for m in strands:
		(m as ShaderMaterial).set_shader_parameter("tint", hair())
		(m as ShaderMaterial).set_shader_parameter("cut", length())


## Piel: en los materiales de elf_face.gd (shader propio) va en `skin_tint`; en los del GLB, en el color del material.
static func dye_skin(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.get_surface_override_material(i)
		if m == null:
			m = mi.mesh.surface_get_material(i)
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("skin_tint", Vector3(skin().r, skin().g, skin().b))
			(m as ShaderMaterial).set_shader_parameter("hair_col", Vector3(hair().r, hair().g, hair().b))
		elif m is BaseMaterial3D:
			var own := m.duplicate() as BaseMaterial3D if not m.has_meta("rasgos") else m as BaseMaterial3D
			if not own.has_meta("rasgos"):
				own.set_meta("rasgos", own.albedo_color)
			own.albedo_color = (own.get_meta("rasgos") as Color) * skin()
			mi.set_surface_override_material(i, own)
