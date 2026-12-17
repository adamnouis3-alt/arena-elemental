## Visor de la cara del elfo (no es parte del juego): habla con las frases del juego, parpadea y mira.
## Lista o ←/→ para elegir frase, Espacio la repite. V enseña al lado la cara sin retocar, M deja la boca abierta,
## C barro/color, arrastrar gira y la rueda acerca.
##   <godot> --path . --script res://tools/face_viewer.gd
extends SceneTree

const Face := preload("res://scripts/game/elf_face.gd")
const Traits := preload("res://scripts/game/elf_traits.gd") # H pelo, J largo, K piel, O ojos
const HEAD := Vector3(0.0, 1.74, 0.03)
## gesto de cada sonido: [boca, ancha, redonda, prieta, labio]
const VISEME := {"a": [0.80, 0.20, 0.0, 0.0, 0.0], "e": [0.42, 0.75, 0.0, 0.0, 0.0], "i": [0.22, 1.0, 0.0, 0.0, 0.0],
	"o": [0.34, 0.0, 0.85, 0.0, 0.0], "u": [0.18, 0.0, 1.0, 0.0, 0.0], "m": [0.0, 0.0, 0.0, 1.0, 0.0], "f": [0.10, 0.1, 0.0, 0.0, 1.0],
	"s": [0.12, 0.60, 0.0, 0.0, 0.0], "r": [0.28, 0.15, 0.15, 0.0, 0.0], "l": [0.32, 0.2, 0.0, 0.0, 0.0], "n": [0.18, 0.2, 0.0, 0.0, 0.0],
	"k": [0.30, 0.1, 0.0, 0.0, 0.0], "-": [0.0, 0.0, 0.0, 0.0, 0.0]}
const SOUND := {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u", "y": "i", "b": "m", "p": "m", "v": "m", "f": "f",
	"z": "s", "j": "k", "g": "k", "c": "k", "q": "k", "d": "n", "t": "n", "ñ": "n", "x": "s"}

var cam: Camera3D
var pivots: Array = []
var models: Array = []
var heads: Array = []
var extras: Array = [] # pelo, ojos, boca...
var eyes: Array = []
var strands: Array = []
var tags: Array = []
var traits_tag: Label
var clay := StandardMaterial3D.new()
var coloured := true
var compare := false
var held := false
var yaw := 0.0
var pitch := 0.0
var dist := 1.15
var t := 0.0

var lines: Array = []
var current := 0
var player: AudioStreamPlayer
var list: ItemList
var subtitle: Label
var units: PackedStringArray # un sonido por cada instante con voz
var voiced: PackedInt32Array # para cada fotograma del volumen, cuántos con voz van
## cómo está la cara según la situación: [ceño, cejas, sonrisa, entornar, apretar, aletas, ancha, cabeza]
const MOODS := {"calm": [0.0, 0.0, 0.04, 0.0, 0.0, 0.0, 0.0, 0.0], "serious": [0.65, 0.0, 0.0, 0.09, 0.30, 0.1, 0.0, 0.04],
	"fierce": [1.0, 0.0, 0.0, 0.07, 0.0, 0.8, 0.30, 0.05], "happy": [0.0, 0.35, 0.75, 0.16, 0.0, 0.0, 0.0, -0.03],
	"asking": [0.0, 0.85, 0.0, 0.0, 0.0, 0.0, 0.0, -0.02]}
## cuánto abre la boca según la situación (los gritos mucho más que un susurro)
const GAPE := {"calm": 0.85, "serious": 0.95, "asking": 1.05, "happy": 1.15, "fierce": 1.40}
var forced := "" # teclas 1-4; "" = según la frase
var feel := [0.0, 0.0, 0.04, 0.0, 0.0, 0.0, 0.0, 0.0]
var quiet := 9.0 # segundos callado
var speed := [0.0, 0.0, 0.0, 0.0, 0.0] # de cada músculo de la boca
var w := {"aletas": 0.0, "boca": 0.0, "ancha": 0.0, "redonda": 0.0, "prieta": 0.0, "labio": 0.0, "sonrisa": 0.0, "cejas": 0.0, "ceno": 0.0, "parpadeo": 0.0}
var blink_in := 1.5
var blink_t := -1.0
var loud := 0.0
var look := Vector2.ZERO
var look_to := Vector2.ZERO
var look_in := 1.0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	root.msaa_3d = Viewport.MSAA_8X # las pestañas son muy finas
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.095, 0.105, 0.125)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.27, 0.28, 0.35) # las sombras, algo frías
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC # las luces no se queman: se redondean
	e.tonemap_exposure = 1.0
	e.tonemap_white = 4.0
	env.environment = e
	world.add_child(env)
	# como un retrato: luz principal cálida con sombras, relleno frío y un filo por detrás que separa el pelo del fondo
	var key := _light(world, Vector3(-0.55, 0.62, 0), Color(1.0, 0.90, 0.79), 0.62)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 2.4
	key.shadow_bias = 0.05
	key.shadow_normal_bias = 2.0
	key.shadow_blur = 2.2
	key.shadow_opacity = 0.80
	_light(world, Vector3(-0.15, -1.0, 0), Color(0.70, 0.79, 1.0), 0.13).light_specular = 0.2
	_light(world, Vector3(-0.50, 2.55, 0), Color(0.82, 0.88, 1.0), 0.34)
	cam = Camera3D.new()
	cam.fov = 18
	world.add_child(cam)
	clay.albedo_color = Color(0.62, 0.58, 0.55)
	clay.roughness = 0.75
	for k in 2: # 0: la nueva; 1: la de siempre (V)
		var pivot := Node3D.new()
		world.add_child(pivot)
		var m: Node3D = load("res://assets/elf_hero/elfo.glb").instantiate()
		m.position = -HEAD
		pivot.add_child(m)
		Face.reshape(m, k == 0)
		for mi in m.find_children("*", "GeometryInstance3D", true, false):
			var n := String(mi.name)
			mi.visible = n == "elf_body_armored" or n.begins_with("elf_hair") or n.begins_with("elf_scalp")
			if k == 0: # con su ropa: sin ella el cuello acababa en un corte de sierra
				mi.visible = mi.visible or n.begins_with("elf_suit") or n.begins_with("elf_collar")
			if n == "elf_body_armored":
				heads.append(mi)
		load("res://assets/elf_hero/elf_hair.gd").setup(m)
		if k == 0: # una lengüeta de piel asomaba por delante del cuello de la ropa
			(heads[-1] as MeshInstance3D).mesh.surface_get_material(0).set_shader_parameter("neck_cut", 1.628)
		if k == 0:
			strands.append_array(load("res://scripts/game/elf_strands.gd").grow(m))
			for mi: MeshInstance3D in m.find_children("elf_hair*", "MeshInstance3D", true, false):
				var under := mi.get_surface_override_material(0) as ShaderMaterial # las tiras quedan de relleno, en sombra
				under.set_shader_parameter("tint", Color(0.80, 0.80, 0.84).darkened(0.22))
				under.set_shader_parameter("sheen", 0.10)
		var skel: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		eyes.append_array(Face.add_eyes(m, skel, Color(0.80, 0.66, 0.60), k == 0))
		pivots.append(pivot)
		models.append(m)
		var tag := Label3D.new()
		tag.text = "NEW" if k == 0 else "NOW"
		tag.pixel_size = 0.0006
		world.add_child(tag)
		tags.append(tag)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var help := Label.new()
	help.text = "click a line or ←/→  ·  space: again  ·  mood: 1 calm  2 serious  3 fierce  4 happy  0 auto\nV: compare with NOW  ·  M: open mouth  ·  C: clay  ·  drag / wheel\nH: hair colour  ·  J: hair length  ·  K: skin  ·  O: eyes"
	help.position = Vector2(300, 12)
	layer.add_child(help)
	traits_tag = Label.new()
	traits_tag.position = Vector2(300, 84)
	traits_tag.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	layer.add_child(traits_tag)
	_dye()
	list = ItemList.new()
	list.position = Vector2(12, 12)
	list.size = Vector2(270, 640)
	list.anchor_bottom = 1.0
	list.offset_bottom = -12
	list.focus_mode = Control.FOCUS_NONE
	layer.add_child(list)
	subtitle = Label.new()
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.anchor_left = 0.0
	subtitle.anchor_right = 1.0
	subtitle.anchor_top = 1.0
	subtitle.anchor_bottom = 1.0
	subtitle.offset_left = 290
	subtitle.offset_top = -56
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(subtitle)
	lines = JSON.parse_string(FileAccess.get_file_as_string("res://tools/face_voz.json"))
	for l in lines:
		list.add_item(l.text)
	list.item_selected.connect(say)
	if "--limpio" in OS.get_cmdline_user_args(): # sin lista ni ayudas: solo la cara y el subtítulo
		list.visible = false
		help.visible = false
		traits_tag.visible = false
		for tg: Label3D in tags: tg.visible = false
	player = AudioStreamPlayer.new()
	root.add_child(player)
	_show()
	root.window_input.connect(_on_input)
	say.call_deferred(0)


func _light(world: Node, turn: Vector3, col: Color, energy: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation = turn
	light.light_color = col
	light.light_energy = energy
	world.add_child(light)
	return light


## Reparte los sonidos de la frase entre los instantes con voz.
func say(i: int) -> void:
	current = posmod(i, lines.size())
	list.select(current)
	list.ensure_current_is_visible()
	var line: Dictionary = lines[current]
	voiced = PackedInt32Array()
	var count := 0
	for v in line.env:
		if float(v) > 0.07:
			count += 1
		voiced.append(count)
	# cada tramo de texto (entre signos) va con su tramo de voz (entre silencios), si cuadran; si no, todo seguido
	var runs: Array[int] = [] # instantes con voz de cada tramo
	var silent := 0
	var inside := 0
	for v in line.env:
		if float(v) > 0.07:
			if silent >= 9 and inside > 0:
				runs.append(inside)
				inside = 0
			silent = 0
			inside += 1
		else:
			silent += 1
	if inside > 0:
		runs.append(inside)
	var parts: PackedStringArray = []
	var part := ""
	for c in String(line.text).to_lower():
		if c in ",.;:!?…—":
			if not _sounds(part).is_empty():
				parts.append(part)
			part = ""
		else:
			part += c
	if not _sounds(part).is_empty():
		parts.append(part)
	if parts.size() != runs.size():
		parts = [String(line.text).to_lower()]
		runs = [count]
	units = PackedStringArray()
	for r in parts.size():
		units.append_array(_spread(_sounds(parts[r]), runs[r]))
	player.stream = load("res://assets/audio/sfx/elfo/%s.ogg" % line.clip)
	player.play()
	blink_in = 0.15 # parpadea al arrancar a hablar


## Los sonidos de un trozo de texto.
func _sounds(low: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for j in low.length():
		var c := low[j]
		if c == "h" or c not in "abcdefghijklmnopqrstuvwxyzáéíóúüñ":
			continue
		if c == "u" and j > 0 and low[j - 1] == "q":
			continue
		var s: String = SOUND.get(c, c)
		out.append(s if VISEME.has(s) else "n")
	return out


## Reparte los sonidos en `count` instantes: las vocales duran el doble que las consonantes.
func _spread(sounds: PackedStringArray, count: int) -> PackedStringArray:
	var ends: Array = []
	var total := 0.0
	for s in sounds:
		total += 1.6 if s in ["a", "e", "i", "o", "u"] else 0.8
		ends.append(total)
	var out: PackedStringArray = []
	var at := 0
	for k in count:
		var pos := (k + 0.5) / count * total
		while at < sounds.size() - 1 and float(ends[at]) < pos:
			at += 1
		out.append(sounds[at] if not sounds.is_empty() else "-")
	return out


## La boca en el instante `f` de la frase: [boca, ancha, redonda, prieta, labio].
func _shape_at(line: Dictionary, f: int) -> Array:
	if f < 0 or f >= voiced.size() or units.is_empty() or float(line.env[f]) <= 0.07:
		return [0.0, 0.0, 0.0, 0.0, 0.0]
	var unit := units[clampi(voiced[f] - 1, 0, units.size() - 1)]
	return (VISEME[unit] as Array).duplicate()


func mood_of(text: String) -> String:
	if forced != "":
		return forced
	if text.contains("Victoria") or text.contains("¡Ja!"):
		return "happy"
	if text.begins_with("¡"):
		return "fierce"
	if text.contains("?"):
		return "asking"
	if text.contains("estrellas") or text.contains("brotes"):
		return "calm"
	return "serious"


func _show() -> void:
	for k in 2:
		var x := (-0.15 if k == 0 else 0.15) if compare else 0.0
		pivots[k].visible = k == 0 or compare
		pivots[k].position = Vector3(x if compare else 0.0, HEAD.y, 0)
		tags[k].visible = compare
		tags[k].position = Vector3(x, HEAD.y + 0.19, 0)
	for mi in heads:
		mi.material_override = null if coloured else clay


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		yaw = clampf(yaw + e.relative.x * 0.008, -PI, PI)
		pitch = clampf(pitch + e.relative.y * 0.005, -0.6, 0.6)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP and e.position.x > 290:
		dist = maxf(0.4, dist * 0.9)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.position.x > 290:
		dist = minf(4.0, dist * 1.1)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_C:
				coloured = not coloured
				_show()
			KEY_V:
				compare = not compare
				dist = 1.7 if compare else 1.15
				_show()
			KEY_M:
				held = not held
			KEY_0:
				forced = ""
			KEY_1, KEY_2, KEY_3, KEY_4:
				forced = MOODS.keys()[e.keycode - KEY_1]
				say(current)
			KEY_H, KEY_J, KEY_K, KEY_O:
				Traits.next({KEY_H: "pelo", KEY_J: "largo", KEY_K: "piel", KEY_O: "ojos"}[e.keycode])
				_dye()
			KEY_SPACE:
				say(current)
			KEY_RIGHT, KEY_DOWN:
				say(current + 1)
			KEY_LEFT, KEY_UP:
				say(current - 1)


## Pelo, piel y ojos según los rasgos elegidos (elf_traits.gd), en las dos cabezas.
func _dye() -> void:
	for k in models.size():
		Traits.dye_hair(models[k], strands if k == 0 else [], 0.22 if k == 0 else 0.0)
	for mi in heads:
		Traits.dye_skin(mi)
	var eye_shader := load("res://assets/elf_hero/elf_eye.gdshader")
	for m in eyes:
		if m is ShaderMaterial and (m as ShaderMaterial).shader == eye_shader:
			var c := Traits.iris()
			(m as ShaderMaterial).set_shader_parameter("iris_col", Vector3(c.r, c.g, c.b))
	traits_tag.text = "Pelo: %s  ·  Largo: %s  ·  Piel: %s  ·  Ojos: %s" % [Traits.label("pelo"), Traits.label("largo"), Traits.label("piel"), Traits.label("ojos")]


func _process(dt: float) -> bool:
	t += dt
	# habla
	var to := [0.0, 0.0, 0.0, 0.0, 0.0]
	var vol := 0.0
	var text := ""
	if player != null and player.playing:
		var line: Dictionary = lines[current]
		text = line.text
		var time := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		var f := int((time + 0.045) * 60.0) # la boca se adelanta un poco al sonido
		if f >= 0 and f < voiced.size():
			vol = float(line.env[f])
			# los sonidos se solapan: la boca ya va hacia el siguiente mientras dice este
			var now := _shape_at(line, f)
			var soon := _shape_at(line, f + 4)
			var was := _shape_at(line, f - 3)
			for i in 5:
				to[i] = float(now[i]) * 0.55 + float(soon[i]) * 0.30 + float(was[i]) * 0.15
			if float(now[3]) > 0.5 or float(now[4]) > 0.5: # m, b, p, f: ahí los labios se juntan de verdad
				to = now
			# la mandíbula sigue la fuerza de la voz (cada sílaba), según el ánimo
			var gape := float(GAPE[mood_of(text)]) * (0.75 + 0.45 * float(line.force))
			if text.begins_with("Silencio"):
				gape = 0.45 # en voz baja
			var env := 0.0
			for d in range(-2, 5):
				env += float(line.env[clampi(f + d, 0, voiced.size() - 1)]) / 7.0
			to[0] = minf(1.0, pow(float(to[0]), 0.7) * gape * (0.55 + 0.80 * env)) # que se le vea articular
			to[1] *= minf(1.15, 0.5 + 0.5 * gape)
			if mood_of(text) == "fierce" and float(to[0]) > 0.2: # al gritar, la mandíbula cae de verdad
				to[0] = minf(1.0, float(to[0]) + 0.25 * env)
	if held:
		to = [0.9, 0.0, 0.0, 0.0, 0.0]
	var keys := ["boca", "ancha", "redonda", "prieta", "labio"]
	for i in 5: # un muelle sin rebote por músculo: arrancan y paran con suavidad; la mandíbula pesa más que los labios
		var om := 24.0 if i == 0 else (48.0 if i >= 3 else 32.0)
		var step := minf(dt, 1.0 / 30.0)
		speed[i] += (om * om * (float(to[i]) - float(w[keys[i]])) - 2.0 * om * speed[i]) * step
		w[keys[i]] = clampf(float(w[keys[i]]) + speed[i] * step, 0.0, 1.0)
	# expresión según la situación; se queda un momento al callar y luego se relaja
	loud = lerpf(loud, vol, 1.0 - exp(-7.0 * dt))
	quiet = 0.0 if text != "" else quiet + dt
	var said := String(lines[current].text)
	var mood := mood_of(said) if quiet < 1.6 or forced != "" else "calm"
	var goal: Array = MOODS[mood]
	for i in 8:
		feel[i] = lerpf(feel[i], float(goal[i]), 1.0 - exp(-(8.0 if i == 0 else 5.0) * dt))
	var beat := maxf(0.0, loud - 0.45) # las cejas acompañan los golpes de voz
	w.ceno = clampf(feel[0] + (beat * 0.25 if feel[0] > 0.4 else 0.0), 0.0, 1.0)
	w.cejas = clampf(feel[1] + (beat * 1.1 if feel[0] < 0.4 else 0.0), 0.0, 1.0)
	w.sonrisa = feel[2]
	w.aletas = feel[5]
	if text == "" or vol <= 0.07:
		w.prieta = maxf(w.prieta, feel[4]) # labios apretados al callar
	w.ancha = maxf(w.ancha, feel[6] * minf(1.0, w.boca * 2.0))
	subtitle.text = "[%s]  %s" % [mood, said]
	# párpados: cierra deprisa y abre más despacio, a veces dos seguidos
	blink_in -= dt
	if blink_t < 0.0 and blink_in <= 0.0:
		blink_t = 0.0
	var shut := 0.0
	if blink_t >= 0.0:
		blink_t += dt
		shut = smoothstep(0.0, 0.075, blink_t) if blink_t < 0.11 else 1.0 - smoothstep(0.11, 0.26, blink_t)
		if blink_t >= 0.26:
			blink_t = -1.0
			blink_in = 0.2 if rng.randf() < 0.15 else rng.randf_range(1.8, 4.6)
	w.parpadeo = maxf(shut, feel[3]) # serio: ojos entornados
	# mirada: casi siempre a ti, con saltitos
	look_in -= dt
	if look_in <= 0.0:
		look_in = rng.randf_range(0.7, 2.6)
		look_to = Vector2(rng.randf_range(-0.0024, 0.0024), rng.randf_range(-0.0007, 0.0007)) if rng.randf() < 0.45 and feel[0] < 0.4 else Vector2.ZERO
	look = look.lerp(look_to, 1.0 - exp(-35.0 * dt))
	for m in eyes:
		m.set_shader_parameter("blink", float(w.parpadeo))
		m.set_shader_parameter("gaze", look + Vector2(sin(t * 13.0), cos(t * 11.0)) * 0.00005)
	for m in models:
		Face.set_face(m, w)
	for p in pivots: # respira y asiente al hablar
		p.rotation = Vector3(pitch + sin(t * 1.3) * 0.006 + loud * 0.035 - 0.008 + float(feel[7]), yaw + sin(t * 0.53) * 0.016 + sin(t * 2.1) * loud * 0.02, sin(t * 0.41) * 0.006)
	var aim := Vector3(-0.045 * dist if dist > 0.7 else 0.0, HEAD.y - 0.02, 0)
	cam.position = aim + Vector3(0, 0, dist)
	cam.look_at(aim, Vector3.UP)
	return false
