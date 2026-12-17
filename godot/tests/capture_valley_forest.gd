extends SceneTree
const Land := preload("res://landscape/valley_data.gd")
const Plan := preload("res://landscape/forest_plan.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.saves_enabled = false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	game.hud.hide()
	game.hero.hide()
	var valley: Node3D=game.valley_renderer
	var core: Node3D=valley.ecology.core
	if not verify(game,core):
		push_error("La cobertura, la altura o la solidez no cumplen el mínimo.")
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		quit(0)
		return
	var cam:=Camera3D.new()
	game.add_child(cam)
	cam.fov=65.
	cam.far=1500.
	cam.make_current()
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	for view in [
		["Pinar-de-la-ribera",Vector2(-126,169),Vector2(-158,198),1.85,8.2,0],
		["Dentro-del-bosque",Vector2(-173,190),Vector2(-190,207),1.72,5.6,0],
		["Camino-del-Alto-Oeste",Vector2(-249,123),Vector2(-278,158),1.9,8.6,0],
		["Pinar-del-Barranco",Vector2(-211,-366),Vector2(-230,-400),2.1,10.7,1],
	]:
		game._apply_valley_light(view[5])
		cam.look_at_from_position(point(view[1],view[3]),point(view[2],view[4]))
		valley.update_tree_lod()
		valley.flora.update_lod()
		for q in range(19): await process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("user://"+view[0]+".jpg")
		print("BOSQUE_FOTO ",root.get_texture().get_image().save_jpg(file,.94)," ",file)
	quit(0)

func verify(game: Node3D, core: Node3D) -> bool:
	if core==null or core.trees.size()<360 or core.reports.size()!=4: return false
	var seen:=0
	var tall:=0
	var robust:=0
	for row in core.trees:
		var pose: Transform3D=row.pose
		var xz:=Vector2(pose.origin.x,pose.origin.z)
		if Plan.cover(xz)<.10 or Land.raw(xz.x,xz.y,1)>.016: return false
		if row.altura>15.: tall+=1
		var radius:float=row.radius*pose.basis.x.length()
		if radius>.56: robust+=1
		for col: Dictionary in game.world.cols.near_cols(xz.x,xz.y):
			if col.t==&"arbol_laderas" and is_equal_approx(col.x,xz.x) and is_equal_approx(col.z,xz.y):
				if not is_equal_approx(radius,col.r): return false
				seen+=1
				break
	var density:=0
	for count in core.plant_count: density+=count
	print("BOSQUE_VERIFICADO tall=",tall," robust=",robust," solid=",seen," understory=",density)
	return seen==core.trees.size() and tall>=210 and robust>=190 and density>=15000

func point(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x,Land.ground(p.x,p.y)+height,p.y)
