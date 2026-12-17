## Vista previa: pasos de combate de Mixamo (lateral izquierdo, lateral derecho, hacia atrás) sobre el elfo desnudo.
## Los GLB salen de ~/models/pipeline/mixamo_footwork/bake_glb.py (no están en el repo: licencia de Mixamo).
##   <godot> --path godot --script res://tools/mixamo_demo.gd
## Flechas ← → giran la cámara, ↑ ↓ acercan o alejan, Espacio pausa.
extends SceneTree

const DIR := "/home/yss/models/pipeline/mixamo_footwork/glb/"
const CLIPS := [["lf", "Lateral izq. (andar)"], ["rt", "Lateral der. (andar)"], ["bk", "Hacia atrás"], ["gfw", "Delante, guardia 2 manos"],
	["lfr", "Lateral izq. (correr)"], ["rtr", "Lateral der. (correr)"], ["glf", "Lateral izq. 2 manos"]]
const COLS := 3
var cam: Camera3D
var yaw := 0.0
var dist := 8.6
var aps: Array[AnimationPlayer] = []
var frozen := false

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.12, .15, .2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.55, .58, .65)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 8)
	pm.size = Vector2(14, 10)
	floor_.mesh = pm
	floor_.position.z = -1.0
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(.34, .42, .52)
	floor_.material_override = fm
	root.add_child(floor_)
	for i in CLIPS.size():
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(DIR + String(CLIPS[i][0]) + ".glb", st) != OK:
			push_error("no carga " + String(CLIPS[i][0]))
			continue
		var m := doc.generate_scene(st) as Node3D
		root.add_child(m)
		m.position = _slot(i)
		# El elfo mira a -Z en Godot tras la importación de glTF (+Z de glTF → hacia la cámara que mira desde +Z).
		m.rotation.y = 0.0
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var an: String = String(CLIPS[i][0])
		ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
		ap.play(an)
		aps.append(ap)
		var lb := Label3D.new()
		lb.text = CLIPS[i][1]
		lb.font_size = 30
		lb.pixel_size = .004
		lb.position = _slot(i) + Vector3(0, 2.05, 0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(lb)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.fov = 42

func _slot(i: int) -> Vector3:
	return Vector3((i % COLS - (COLS - 1) * .5) * 1.5, 0, -float(i / COLS) * 2.1)

func _process(dt: float) -> bool:
	if Input.is_key_pressed(KEY_LEFT):
		yaw -= dt * 1.4
	if Input.is_key_pressed(KEY_RIGHT):
		yaw += dt * 1.4
	if Input.is_key_pressed(KEY_UP):
		dist = maxf(2.0, dist - dt * 3.0)
	if Input.is_key_pressed(KEY_DOWN):
		dist = minf(9.0, dist + dt * 3.0)
	if Input.is_key_pressed(KEY_SPACE) and not _held:
		frozen = not frozen
		for a in aps:
			a.speed_scale = 0.0 if frozen else 1.0
	_held = Input.is_key_pressed(KEY_SPACE)
	var look := Vector3(0, .8, -2.0)
	cam.position = look + Vector3(sin(yaw) * dist, 2.6, cos(yaw) * dist)
	cam.look_at(look)
	return false
var _held := false
