extends Node3D

var player: AnimationPlayer
var _last_action: StringName
var _flash_surfaces: Array[Dictionary] = []
var _flashing := false


func _ready() -> void:
	if _last_action == &"":
		play_action(&"Idle")


func play_action(action: StringName, restart := false) -> void:
	if player == null:
		player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(action) or (action == _last_action and not restart):
		return
	var clip := player.get_animation(action)
	clip.loop_mode = Animation.LOOP_NONE if action == &"Roar" else Animation.LOOP_LINEAR
	if restart and action == _last_action:
		player.stop()
	player.play(action, 0.14 if _last_action != &"" else 0.0)
	_last_action = action


## La simulación del jefe usa +Z como frente. El giro del modelo está en wyvern.tscn.
func anim_boss(entity: Dictionary, speed: float, dt: float) -> void:
	var pose := int(entity.get("pose", 0))
	var flying := float(entity.get("y", 0.0)) > 0.35 or speed > 0.4
	var next: StringName = &"Wingbeat" if flying or pose == 2 else &"Idle"
	if pose == 1:
		next = &"Roar"
	play_action(next)
	# En vuelo de crucero el cuerpo se echa hacia delante; en picado, mucho más.
	var pitch := 0.62 if pose == 2 else (-0.12 if pose == 1 else (0.32 if flying else 0.0))
	rotation.x = lerp_angle(rotation.x, pitch, 1.0 - exp(-8.0 * dt))


func hit_flash(intensity: float, tint: String) -> void:
	if intensity <= 0.0 and not _flashing:
		return
	if _flash_surfaces.is_empty():
		var unique := {}
		for child in find_children("*", "MeshInstance3D", true, false):
			var mesh_node := child as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			for i in mesh_node.mesh.get_surface_count():
				var source := mesh_node.get_active_material(i) as StandardMaterial3D
				if source == null:
					continue
				if not unique.has(source):
					var copy := source.duplicate() as StandardMaterial3D
					unique[source] = copy
					_flash_surfaces.append({"local": copy, "base": source})
				mesh_node.set_surface_override_material(i, unique[source])
	_flashing = intensity > 0.0
	for entry in _flash_surfaces:
		var local: StandardMaterial3D = entry.local
		var base: StandardMaterial3D = entry.base
		local.emission_enabled = true if _flashing else base.emission_enabled
		local.emission = Color(tint) if _flashing else base.emission
		local.emission_energy_multiplier = 4.0 * intensity if _flashing else base.emission_energy_multiplier
