extends RefCounted
const Land:=preload("res://landscape/valley_data.gd")
const Mobs:=preload("res://scripts/sim/mobs.gd")
const Horses:=preload("res://scripts/sim/horses.gd")

static func populate(w) -> void:
	# The approved floor is nature-only: no old decorative town or invisible town collision.
	# Let the original real simulation drive this first handful of wildlife.
	w.spawning=false
	w.armies=false
	w.ai_lod=true
	w.set_meta("elemental_valley",true)
	w.P.pos=Vector3(Land.START.x,Land.ground(Land.START.x,Land.START.y),Land.START.y)
	w.P.yaw=PI
	w.generated=true
	for p in [Vector2(-376.,65.),Vector2(-450.,7.),Vector2(-467.,4.),Vector2(-497.,-5.)]:
		Mobs.mk_mob(w,"lobo",p.x,p.y,null,{"lvl":1,"rar":0})
	Mobs.mk_mob(w,"oso",246.,-91.,null,{"lvl":4,"rar":0})
	Horses.spawn_herd(w,339.,376.,3,"valle_pradera")
