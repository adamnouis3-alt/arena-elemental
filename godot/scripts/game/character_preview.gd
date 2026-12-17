## Vista previa 3D de la pantalla «Personajes» (character_select.gd): SubViewport transparente con su propio World3D,
## un pedestal de piedra con un círculo de runas violeta y dorado, motas de magia y el personaje en reposo.
## · Héroe: hero_model.gd + hero_clips.gd (el mismo cuerpo anime y el mismo clip idle que en el juego).
## · Elfo: elf_skin.gd con su armadura teñida; idle, parpadeo y mirada (`_life`).
## Arrastrar con el ratón lo gira; al soltarlo vuelve despacio a tres cuartos. Al cambiar de personaje el actual se
## encoge y sube entre un destello del círculo y el nuevo crece con un pequeño rebote (sin poses T: cada cuerpo se
## anima un fotograma antes de verse). Los cuerpos ya hechos se guardan mientras la pantalla está abierta; al
## cerrarla se libera todo (queue_free del nodo).
extends SubViewportContainer

const HeroModel := preload("res://scripts/game/hero_model.gd")
const HeroClips := preload("res://scripts/game/hero_clips.gd")
const ElfSkin := preload("res://scripts/game/elf_skin.gd")

const C_VIO := Color("#7952CC")
const C_VIO_L := Color("#B084FF")
const C_GOLD := Color("#D4B77D")
const YAW_REST := -0.45 # rad: tres cuartos, de cara a la cámara
const OUT_T := 0.2 # s que tarda en irse el personaje actual
const IN_T := 0.42 # s que tarda en llegar el nuevo
const DRAG_K := 0.009 # rad por píxel arrastrado

var vp: SubViewport
var cam: Camera3D
var root3d: Node3D
var stand: Node3D # gira con el ratón; dentro va el cuerpo
var ring_mat: StandardMaterial3D
var glow_light: OmniLight3D
var motes: CPUParticles3D
var burst: CPUParticles3D
var bodies := {} # clave -> {"n": Node3D, "kind": "hero"|"elf", "hm", "clips", "elf"}
var cur_key := "-"
var want_key := "-"
var phase := 0 # 0 quieto, 1 saliendo, 2 entrando
var ph_t := 0.0
var yaw := YAW_REST
var yaw_v := 0.0
var dragging := false
var idle_t := 0.0
var t := 0.0
var flash := 0.0
var live := DisplayServer.get_name() != "headless"


func _init() -> void:
	name = "vista_personaje"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	vp = SubViewport.new()
	vp.name = "vista"
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE if live else SubViewport.UPDATE_DISABLED
	add_child(vp)
	_build()


func _build() -> void:
	root3d = Node3D.new()
	root3d.name = "escena"
	vp.add_child(root3d)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.28, 0.5)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.05
	cam.far = 60.0
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.45, 5.3), Vector3(0, 0.86, 0), Vector3.UP)
	# luz principal cálida desde delante a la izquierda, contraluz violeta y un relleno frío
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.93, 0.84)
	key.light_energy = 0.9
	key.rotation_degrees = Vector3(-28, -32, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 12.0
	root3d.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = C_VIO_L
	rim.light_energy = 1.8
	rim.omni_range = 7.0
	rim.position = Vector3(1.2, 2.2, -1.6)
	root3d.add_child(rim)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.55, 0.65, 1.0)
	fill.light_energy = 0.8
	fill.omni_range = 8.0
	fill.position = Vector3(-2.4, 1.0, 1.6)
	root3d.add_child(fill)
	glow_light = OmniLight3D.new()
	glow_light.light_color = C_VIO_L
	glow_light.light_energy = 1.2
	glow_light.omni_range = 3.0
	glow_light.position = Vector3(0, 0.25, 0)
	root3d.add_child(glow_light)
	_build_pedestal()
	for gi in root3d.find_children("*", "GeometryInstance3D", true, false):
		gi.set_meta("no_toon", true) # el conversor toon del juego (toon_kit.gd) no toca el pedestal ni las motas
		gi.set_meta("no_outline", true)
	stand = Node3D.new()
	stand.name = "peana"
	stand.position = Vector3(0, 0.12, 0)
	root3d.add_child(stand)


## Pedestal: losa redonda de piedra oscura con borde dorado y un anillo de runas que brilla.
func _build_pedestal() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.11, 0.1, 0.16)
	stone.roughness = 0.85
	var slab := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 1.05
	cy.bottom_radius = 1.15
	cy.height = 0.12
	cy.radial_segments = 64
	slab.mesh = cy
	slab.material_override = stone
	slab.position.y = 0.06
	root3d.add_child(slab)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = C_GOLD
	gold.metallic = 0.85
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = C_GOLD
	gold.emission_energy_multiplier = 0.25
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.04
	tor.outer_radius = 1.08
	tor.rings = 64
	tor.ring_segments = 8
	rim.mesh = tor
	rim.material_override = gold
	rim.position.y = 0.12
	root3d.add_child(rim)
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = C_VIO_L
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_texture = _rune_tex()
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var runes := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2.0, 2.0)
	runes.mesh = q
	runes.material_override = ring_mat
	runes.position.y = 0.125
	runes.name = "runas"
	root3d.add_child(runes)
	motes = CPUParticles3D.new() # motas de magia que suben alrededor del personaje
	motes.amount = 40
	motes.lifetime = 3.2
	motes.preprocess = 3.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = 0.95
	motes.emission_ring_inner_radius = 0.4
	motes.emission_ring_height = 0.05
	motes.direction = Vector3.UP
	motes.spread = 12.0
	motes.gravity = Vector3(0, 0.05, 0)
	motes.initial_velocity_min = 0.18
	motes.initial_velocity_max = 0.45
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.2
	motes.mesh = _mote_mesh(0.022)
	var cr := Curve.new()
	cr.add_point(Vector2(0, 0))
	cr.add_point(Vector2(0.2, 1))
	cr.add_point(Vector2(1, 0))
	motes.scale_amount_curve = cr
	motes.position.y = 0.14
	motes.emitting = live
	root3d.add_child(motes)
	burst = CPUParticles3D.new() # destello al cambiar de personaje
	burst.amount = 70
	burst.lifetime = 0.9
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	burst.emission_ring_axis = Vector3.UP
	burst.emission_ring_radius = 0.6
	burst.emission_ring_inner_radius = 0.1
	burst.emission_ring_height = 1.6
	burst.direction = Vector3.UP
	burst.spread = 50.0
	burst.gravity = Vector3(0, -0.6, 0)
	burst.initial_velocity_min = 0.8
	burst.initial_velocity_max = 2.2
	burst.damping_min = 1.5
	burst.damping_max = 3.0
	burst.scale_amount_curve = cr
	burst.mesh = _mote_mesh(0.03)
	burst.position.y = 0.9
	burst.emitting = false
	root3d.add_child(burst)


func _mote_mesh(r: float) -> QuadMesh:
	var m := QuadMesh.new()
	m.size = Vector2(r, r) * 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.85, 0.7, 1.0)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	mat.albedo_texture = gt
	m.material = mat
	return m


## Textura del círculo: dos anillos finos, marcas rúnicas y un halo suave (dibujada en una Image, sin archivos).
static var _rune_cache: ImageTexture
func _rune_tex() -> ImageTexture:
	if _rune_cache != null:
		return _rune_cache
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var d := (Vector2(x, y) - c).length() / (n * 0.5)
			var a := atan2(y - c.y, x - c.x)
			var v := 0.0
			v += exp(-pow((d - 0.93) / 0.012, 2.0)) * 0.9
			v += exp(-pow((d - 0.80) / 0.008, 2.0)) * 0.7
			var seg := fmod(a / TAU * 24.0 + 24.0, 1.0)
			if d > 0.82 and d < 0.91 and seg > 0.3 and seg < 0.7 and int(floor(a / TAU * 24.0 + 24.0)) % 2 == 0:
				v += 0.55 * (1.0 - absf(seg - 0.5) * 2.5)
			v += exp(-pow(d / 0.6, 2.0)) * 0.18 # halo bajo los pies
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, v)) # premultiplicado: la mezcla aditiva no depende del alfa
	_rune_cache = ImageTexture.create_from_image(img)
	return _rune_cache


# ------------------------------------------------------------------------------------------------ personajes
## Muestra el personaje del plantel `entry` (character_data.gd roster). La primera vez aparece sin transición.
func show_char(entry: Dictionary) -> void:
	var k := String(entry.get("skin", ""))
	if k == want_key:
		return
	want_key = k
	if cur_key == "-":
		_swap_now()
		phase = 2
		ph_t = 0.0
		return
	if phase == 0 or phase == 2:
		phase = 1
		ph_t = 0.0
		_burst()


func _swap_now() -> void:
	for kk in bodies:
		(bodies[kk].n as Node3D).visible = false
	cur_key = want_key
	var b := _body(cur_key)
	if b.is_empty():
		return
	(b.n as Node3D).visible = true
	_animate(b, 0.016) # un fotograma de idle antes de verse: nunca la pose de reposo del esqueleto


func _body(k: String) -> Dictionary:
	if bodies.has(k):
		return bodies[k]
	var b := {}
	if k == "" or not ElfSkin.available() or (k == "elfa" and not load("res://scripts/game/elfa_skin.gd").available()):
		var hm = HeroModel.new()
		var g: Node3D = hm.build("#a01828")
		stand.add_child(g)
		b = {"n": g, "kind": "hero", "hm": hm, "clips": HeroClips.new()}
	else:
		var e = load("res://scripts/game/elfa_skin.gd").new() if k == "elfa" else ElfSkin.new()
		e.name = "elfo_" + k
		e.shared = false # solo reposo: no hace falta convertir los clips compartidos
		stand.add_child(e)
		e.build(k)
		b = {"n": e, "kind": "elf", "elf": e}
	bodies[k] = b
	return b


func _animate(b: Dictionary, dt: float) -> void:
	if b.kind == "hero":
		var st := {"hs": 0.0, "ground": true, "v2": true, "turn": 0.0}
		b.hm.anim(st, t)
		b.clips.update(b.hm, st, dt)
	else:
		var e = b.elf
		e._play("Idle_Loop" if e.skin == "elfa" else "idle", 0.2)
		e.ap.advance(dt)
		if e.skin != "elfa":
			e._life(dt, {}, null)


func _burst() -> void:
	flash = 1.0
	if live:
		burst.restart()
		burst.emitting = true


# ------------------------------------------------------------------------------------------------ entrada y bucle
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		dragging = (e as InputEventMouseButton).pressed
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		yaw_v = (e as InputEventMouseMotion).relative.x * DRAG_K / maxf(get_process_delta_time(), 0.001)
		yaw += (e as InputEventMouseMotion).relative.x * DRAG_K
		idle_t = 0.0
		accept_event()


## Girar con el teclado o el mando (character_select.gd): `d` en radianes.
func nudge(d: float) -> void:
	yaw += d
	idle_t = 0.0


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	tick(dt)


func tick(dt: float) -> void:
	t += dt
	idle_t += dt
	# giro: inercia al soltar y vuelta lenta a tres cuartos tras 2,5 s sin tocarlo
	if not dragging:
		yaw += yaw_v * dt
		yaw_v *= exp(-5.0 * dt)
		if idle_t > 2.5:
			var tgt := YAW_REST + sin(t * 0.35) * 0.12
			yaw = tgt + wrapf(yaw - tgt, -PI, PI) * exp(-1.6 * dt)
	stand.rotation.y = yaw
	# transición
	var s := 1.0
	var lift := 0.0
	if phase == 1:
		ph_t += dt
		var u := clampf(ph_t / OUT_T, 0.0, 1.0)
		s = lerpf(1.0, 0.55, u * u)
		lift = 0.35 * u * u
		stand.rotation.y = yaw + u * u * 1.6
		if u >= 1.0:
			_swap_now()
			phase = 2
			ph_t = 0.0
			s = 0.55
	elif phase == 2:
		ph_t += dt
		var u := clampf(ph_t / IN_T, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		s = lerpf(0.55, 1.0, e) + sin(u * PI) * 0.06 # pequeño rebote anime
		lift = 0.25 * (1.0 - e)
		stand.rotation.y = yaw - (1.0 - e) * 1.2
		if u >= 1.0:
			phase = 0
	stand.scale = Vector3.ONE * s
	stand.position.y = 0.12 + lift
	flash = maxf(0.0, flash - dt * 1.8)
	var pulse := 0.5 + 0.5 * sin(t * 2.2)
	ring_mat.albedo_color = C_VIO_L * (0.55 + 0.25 * pulse + 0.7 * flash)
	glow_light.light_energy = 1.0 + 0.5 * pulse + 4.0 * flash
	if bodies.has(cur_key):
		_animate(bodies[cur_key], dt)
