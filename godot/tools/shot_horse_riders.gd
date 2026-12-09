## Captura tres patrullas montadas para revisar su aspecto.
extends SceneTree

var main: Node
var shot_cam: Camera3D
var frames := 0
var ready_frames := 0
var ready := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../review"))
	root.size = Vector2i(1280, 720)
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false
	root.add_child(main)


func _process(_dt: float) -> bool:
	frames += 1
	if frames > 60 * 120:
		printerr("No terminó la generación para las capturas")
		quit(1)
		return true
	if ready:
		ready_frames += 1
		if ready_frames in [211, 241, 271]:
			_focus((ready_frames - 211) / 30)
		if ready_frames < 240:
			return false
		if (ready_frames - 240) % 30 == 0:
			var idx := mini(2, int((ready_frames - 240) / 30))
			var path := ProjectSettings.globalize_path("res://../review/%s.png" % ["humanos", "elfos", "elfos_oscuros"][idx])
			var image := root.get_texture().get_image()
			image.save_png(path)
			print("SHOT: ", path)
			if idx == 2:
				quit(0)
		return false
	if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
		main.ui.start_game()
		var w = main.world
		w.P.adm.god = true
		w.P.adm.noai = true
		w.P.cls = "guerrero"
		w.P.pos = Vector3(0, load("res://scripts/world/terrain.gd").ground(0, 0), 0)
		w.P.yaw = 0.0
		w.P.pitch = 0.08
		main.ui.visible = false
		shot_cam = Camera3D.new()
		shot_cam.fov = 52.0
		root.add_child(shot_cam)
		shot_cam.global_position = Vector3(60, w.P.pos.y + 7, 108)
		shot_cam.look_at(Vector3(60, w.P.pos.y + 1.0, 138))
		for cl in main.find_children("*", "CanvasLayer", true, false):
			cl.visible = false
		shot_cam.make_current()
		var Riders = load("res://scripts/sim/horse_riders.gd")
		for i in 3:
			var p: Array = Riders.spawn_pair(w, ["colina", "elfo", "delfo"][i], 60 + (i - 1) * 5.0, 132.0, 8)
			p[0].angry = 0.0
			p[0].hwind = 0.0
			p[0].hcd = 20.0
			p[1].angry = 0.0
		ready = true
		print("Preparadas las tres patrullas montadas")
	return false


func _focus(idx: int) -> void:
	var sx := 60.0 + (idx - 1) * 5.0
	var sy: float = load("res://scripts/world/terrain.gd").ground(sx, 132.0)
	shot_cam.global_position = Vector3(sx, sy + 4.0, 124.0)
	shot_cam.look_at(Vector3(sx, sy + 1.0, 132.0))
