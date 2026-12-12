extends RefCounted
const Land:=preload("res://landscape/valley_data.gd")
const Mobs:=preload("res://scripts/sim/mobs.gd")
const Trail:=preload("res://landscape/trail_plan.gd")
const Wildlife:=preload("res://scripts/sim/wildlife.gd")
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
	var first:=Mobs.mk_mob(w,"lobo",Trail.SCOUT.x,Trail.SCOUT.y,null,{"lvl":1,"rar":0})
	first["trail_intro"]=true
	var pk:=Wildlife.spawn_pack(w,Trail.PACK.x,Trail.PACK.y,3,{"lvl":2,"rar":0})
	var bear:=Mobs.mk_mob(w,"oso",Trail.BEAR.x,Trail.BEAR.y,null,{"lvl":4,"rar":0})
	bear["trail_bear"]=true
	w.set_meta("trail_pack",pk.id)
	print("ELEMENTAL_TRAIL_ENCOUNTERS solo=1 pack=",pk.ids.size()," optional_bear=1")
	Horses.spawn_herd(w,339.,376.,3,"valle_pradera")
