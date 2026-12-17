extends SceneTree
## --headless --path . --script res://tests/test_valley_highland_ibex.gd -- --valle --ibex-ladera
const Ibex := preload("res://landscape/valley_highland_ibex.gd")
const Land := preload("res://landscape/valley_data.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const Hero := preload("res://scripts/sim/player_state.gd")
const APPROACH := Vector2(523.768,-181.232)
var failed := 0
var passed := 0

func _initialize() -> void:
 call_deferred("_run")

func _run() -> void:
 var game: Node3D=load("res://scenes/main.tscn").instantiate()
 game.saves_enabled=false
 root.add_child(game)
 game.finish_world(true)
 game.set_process(false)
 var valley:Node3D=game.valley_renderer
 var world=game.world
 var before:=_colliders_near(world)
 var linked:=valley.get_node_or_null(NodePath(Ibex.ROOT_NAME))
 var site:=Ibex.install(valley)
 if not Ibex.enabled():
  _check(site==null and not valley.has_node(NodePath(Ibex.ROOT_NAME)),"disabled switch creates no encounter")
  _done(game)
  return
 if OS.get_cmdline_user_args().has("--ibex-verificar-hook"):
  _check(linked!=null and linked==site,"actual valley renderer installed the candidate")
 _check(site!=null,"real Slateback loaded in the valley")
 if site==null:
  _done(game)
  return
 _check(Ibex.install(valley)==site and valley.find_children(String(Ibex.ROOT_NAME),"Node3D",true,false).size()==1,"installation is idempotent")
 _check(_colliders_near(world)==before and site.find_children("*","CollisionObject3D",true,false).is_empty(),"no new collision or ground modification")
 _check(site.find_children("*","AnimationPlayer",true,false).is_empty(),"static candidate, no claimed animation")
 var parts:=site.find_children("*","MeshInstance3D",true,false)
 _check(parts.size()==1,"one mesh and one surface")
 if parts.is_empty():
  _done(game)
  return
 var body:=parts[0] as MeshInstance3D
 var material:=body.get_active_material(0) as StandardMaterial3D
 var material_ok:=material!=null and material.albedo_texture!=null and material.normal_enabled and material.normal_texture!=null and material.roughness_texture!=null
 _check(material_ok,"albedo, normals and roughness loaded")
 _check(body.mesh.get_surface_count()==1 and body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3==41358,"actual 41,358-triangle runtime mesh")
 _check(is_equal_approx(body.visibility_range_end,Ibex.RANGE) and body.visibility_range_end_margin>0. and body.has_meta("no_toon"),"long-distance cull and original material retention")
 _check(Land.ground(Ibex.SITE.x,Ibex.SITE.y)>90. and Land.raw(Ibex.SITE.x,Ibex.SITE.y,1)<.021 and Land.raw(Ibex.VIEWPOINT.x,Ibex.VIEWPOINT.y,1)>.25,"high dry site off-road and viewpoint on real east trail")
 _check(not world.cols.blocked(Ibex.SITE.x,Ibex.SITE.y,1.3,Land.ground(Ibex.SITE.x,Ibex.SITE.y),2.1),"habitat clear of existing solids")
 _check(_feet(body),"all four lowest hoof bands seated on active terrain")
 world.P=Hero.new()
 world.P.pos=_ground(APPROACH,.065)
 world.input={"fw":1.,"st":0.,"run":false,"up":false,"down":false,"crouch":false,"guard":false,"use":false,"atk":false}
 _check(_walk(world,Ibex.VIEWPOINT) and world.P.on_ground,"player walks normal east trail to viewpoint")
 var eye:=_ground(Ibex.VIEWPOINT,1.7)
 var target:=site.global_position+Vector3.UP*.95
 _check(_clear_sight(world,eye,target),"unblocked view from trail to shoulder height")
 if failed==0 and OS.get_cmdline_user_args().has("--ibex-capturas"):
  await _capture(game,site,eye)
 _done(game)

func _capture(game:Node3D,site:Node3D,eye:Vector3) -> void:
 if DisplayServer.get_name()=="headless":
  _check(false,"native capture requested but display is headless")
  return
 game.hud.hide()
 game.hero.hide()
 game.ui.hide()
 game._apply_valley_light(0)
 game.cam.make_current()
 var target:=site.global_position+Vector3.UP*.77
 var shots:=[["Ibex-east-trail",eye,47.],["Ibex-grounded-profile",_ground(Vector2(543.7,-190.8),1.22),35.]]
 for shot:Array in shots:
  game.cam.look_at_from_position(shot[1],target)
  game.cam.far=1500.
  game.cam.fov=shot[2]
  game.valley_renderer.update_tree_lod()
  for frame in 44:await process_frame
  await RenderingServer.frame_post_draw
  var path:="user://%s.jpg" % shot[0]
  _check(root.get_texture().get_image().save_jpg(path,.955)==OK,ProjectSettings.globalize_path(path))

func _feet(body:MeshInstance3D) -> bool:
 var vtx:PackedVector3Array=body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 var count:=[0,0,0,0]
 var gap:=[INF,INF,INF,INF]
 for v in vtx:
  if v.y>.011: continue
  var i:=0
  var best:=INF
  for k in Ibex.HOOF_PADS.size():
   var dd:=Vector2(v.x,v.z).distance_squared_to(Ibex.HOOF_PADS[k])
   if dd<best:
    i=k
    best=dd
  var p:=body.to_global(v)
  gap[i]=minf(gap[i],p.y-Land.ground(p.x,p.z))
  count[i]+=1
 print("IBEX_HOOF_PAD_COUNTS ",count," closest_gaps_m=",gap)
 for i in count.size():
  if count[i]<12 or gap[i]<-.025 or gap[i]>.014:return false
 return true

func _colliders_near(world) -> int:
 return world.cols.near_cols(Ibex.SITE.x,Ibex.SITE.y).size()

func _walk(world, end:Vector2) -> bool:
 for step in range(500):
  var p=world.P
  var here:=Vector2(p.pos.x,p.pos.z)
  var aim:=end-here
  if aim.length()<.23:return true
  p.yaw=atan2(aim.x,aim.y)
  Runner.update_player(world,1./60.,world.T)
  world.events.clear()
  if p.fly or p.swim or p.climb or p.mantle!=null or Land.raw(here.x,here.y,1)<.25: return false
 return false

func _clear_sight(world, a:Vector3,b:Vector3) -> bool:
 var ground_clearance:=INF
 for i in range(1,21):
  var q:=a.lerp(b,float(i)/21.)
  ground_clearance=minf(ground_clearance,q.y-Land.ground(q.x,q.z))
  if world.cols.blocked(q.x,q.z,.08,q.y-.04,.08):return false
 print("IBEX_VIEW_MIN_TERRAIN_CLEARANCE ",ground_clearance)
 return ground_clearance>.48

func _ground(p:Vector2,offset:float) -> Vector3:
 return Vector3(p.x,Land.ground(p.x,p.y)+offset,p.y)

func _done(game:Node3D) -> void:
 print("IBEX_QA_RESULT pass=",passed," failed=",failed)
 game.queue_free()
 await process_frame
 quit(1 if failed>0 else 0)

func _check(ok:bool,what:String) -> void:
 print("IBEX_QA ","OK " if ok else "FAIL ",what)
 if ok: passed+=1
 else: failed+=1
