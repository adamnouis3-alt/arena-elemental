extends SceneTree
const Signs:=preload("res://landscape/valley_coast_signs.gd")
const Land:=preload("res://landscape/valley_data.gd")
var failures:=0

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var landscape:Node3D=game.valley_renderer
	var markers:=landscape.get_node_or_null("SenalesDeLevante") as Node3D
	if markers==null:
		markers=Signs.install(landscape)
		print("LEVANTE_QA metadata mediante instalación explícita")
	var placements:Array=markers.get_meta("placements",[])
	var labels:Array=markers.find_children("LetrasTalladas*","Label3D",true,false)
	var signs:=0
	var cairns:=0
	var safe:=true
	for item:Dictionary in placements:
		var p:Vector2=item.xz
		var distance:float=item.distance
		var y:=Land.ground(p.x,p.y)
		safe=safe and y>=Signs.BLOCK_Y and Land.raw(p.x,p.y,2)<=.28 and distance>=2.7
		safe=safe and not game.world.cols.blocked(p.x,p.y,.3,y,1.8)
		if item.kind=="senal":
			signs+=1
			safe=safe and distance>=3.3
		else:
			cairns+=1
	check(signs==3 and cairns>=3 and cairns<=4,"tres cruces claros con solo tres o cuatro hitos")
	check(safe,"señales y piedras secas fuera del paso y de obstáculos existentes")
	check(labels.size()==signs*2,"cada cartel se lee por las dos caras")
	for i in range(0,labels.size()-1,2):
		var a:Label3D=labels[i]
		var b:Label3D=labels[i+1]
		check(a.text==b.text and absf(absf(a.rotation.y-b.rotation.y)-PI)<.001 and a.shaded and b.shaded,"placas físicas legibles sin usar el HUD")
	check(preload("res://landscape/valley_fauna.gd").baseline_intact(game.world),"las señales no alteran la población aprobada")
	print("LEVANTE_QA_FINAL failures=",failures)
	quit(0 if failures==0 else 1)

func check(ok:bool,what:String)->void:
	print("LEVANTE_QA ","OK " if ok else "FALLO ",what)
	if not ok: failures+=1
