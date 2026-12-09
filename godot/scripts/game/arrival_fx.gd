## Llegada al mundo tras la cinemática del menú (main.gd play_arrival): el mismo círculo de runas del altar del
## menú (menu_stage.gd) aparece a los pies del héroe con una columna de luz que se apaga, una luz violeta y se
## desvanece en LIFE s. Solo efecto visual: no toca la simulación.
extends Node3D

const Stage := preload("res://scripts/game/menu_stage.gd")
const LIFE := 3.4

var t := 0.0
var ring: MeshInstance3D
var ring2: MeshInstance3D
var pillar: MeshInstance3D
var light: OmniLight3D


func _init() -> void:
	name = "llegada"
	ring = _plane(3.6, 0.0)
	ring2 = _plane(2.2, 2.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 40
	cm.cap_top = false
	cm.cap_bottom = false
	pillar = MeshInstance3D.new()
	pillar.mesh = cm
	var sh := Shader.new()
	sh.code = Stage.PILLAR_SHADER
	var pm := ShaderMaterial.new()
	pm.shader = sh
	pillar.material_override = pm
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.set_meta("no_toon", true)
	add_child(pillar)
	light = OmniLight3D.new()
	light.light_color = Stage.C_VIO_L
	light.omni_range = 9.0
	light.position = Vector3(0, 1.0, 0)
	add_child(light)
	_update()


func _plane(size: float, sd: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var sh := Shader.new()
	sh.code = Stage.RUNE_RING_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("seed", sd)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.06
	mi.set_meta("no_toon", true)
	add_child(mi)
	return mi


func _process(dt: float) -> void:
	t += dt
	_update()
	if t >= LIFE:
		queue_free()


func _update() -> void:
	var k := clampf(t / LIFE, 0.0, 1.0)
	var a := smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.45, 1.0, k))
	for r in [ring, ring2]:
		(r.material_override as ShaderMaterial).set_shader_parameter("alpha", a * (1.0 if r == ring else 0.8))
	ring.rotation.y = t * 0.4
	ring2.rotation.y = -t * 0.7
	ring2.position.y = 0.06 + smoothstep(0.0, 0.6, k) * 1.4
	# la columna baja del cielo al llegar y se estrecha
	var pk := 1.0 - smoothstep(0.0, 0.55, k)
	(pillar.material_override as ShaderMaterial).set_shader_parameter("dive", 0.15 + 0.25 * pk)
	pillar.visible = pk > 0.01
	pillar.scale = Vector3(0.5 + 0.8 * pk, 30.0, 0.5 + 0.8 * pk)
	pillar.position.y = 15.0
	light.light_energy = 2.5 * a
