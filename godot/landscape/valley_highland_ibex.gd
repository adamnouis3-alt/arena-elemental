extends RefCounted
## Slateback in an existing east-highland clearing, not an AI creature.
## Preview opt-in until a rendered walk-up confirms the authored pose in context.
const Land := preload("res://landscape/valley_data.gd")
const MODEL := "res://assets/fauna_valle/slateback-ibex-highland-2k.glb"
const ROOT_NAME := &"SlatebackEnLaLadera"
const SITE := Vector2(547., -193.)
const VIEWPOINT := Vector2(522.596, -188.7565)
const YAW := .63
const RANGE := 62.
# Centroids of the four lowest hoof bands, measured in the exact glTF mesh.
const HOOF_PADS := [Vector2(-.09759,-.30257),Vector2(.09350,-.30740),Vector2(-.12608,.53590),Vector2(.11911,.46791)]

static func enabled() -> bool:
 var args := OS.get_cmdline_user_args()
 return args.has("--ibex-ladera") and not args.has("--ibex-ladera-base") and Land.Highland.enabled()

static func install(valley: Node3D) -> Node3D:
 if not enabled() or not Land.init_grid(): return null
 var existing := valley.get_node_or_null(NodePath(ROOT_NAME)) as Node3D
 if existing != null: return existing
 if Land.raw(SITE.x,SITE.y,1)>.021 or Land.raw(SITE.x,SITE.y,2)>.12 or Land.ground(SITE.x,SITE.y)<25.: return null
 var rocks: Variant=valley.get("highland_dressing")
 if rocks!=null and not rocks._apart(SITE,2.1): return null
 var pose:=placement()
 if pose.basis.y.y<.95: return null
 var model:=_instantiate()
 if model==null: return null
 model.name=ROOT_NAME
 model.transform=pose
 for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
  part.visibility_range_end=RANGE
  part.visibility_range_end_margin=6.
  part.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
  part.set_meta("no_toon",true)
 valley.add_child(model)
 print("VALLE_IBEX_STATIC site=",SITE," lod_m=",RANGE)
 return model

static func placement() -> Transform3D:
 var slope_x:=(Land.raw(SITE.x+.64,SITE.y)-Land.raw(SITE.x-.64,SITE.y))/1.28
 var slope_z:=(Land.raw(SITE.x,SITE.y+.64)-Land.raw(SITE.x,SITE.y-.64))/1.28
 var up:=Vector3(-slope_x,1.,-slope_z).normalized()
 var basis:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,YAW)
 # Least-error vertical seat from the four pads, not an AABB-vs-terrain guess.
 var y:=0.
 for pad: Vector2 in HOOF_PADS:
  var offset:=basis*Vector3(pad.x,0.,pad.y)
  y+=Land.raw(SITE.x+offset.x,SITE.y+offset.z)-offset.y
 y=y/float(HOOF_PADS.size())-.005
 return Transform3D(basis,Vector3(SITE.x,y,SITE.y))

static func _instantiate() -> Node3D:
 var packed:=load(MODEL) as PackedScene if ResourceLoader.exists(MODEL,"PackedScene") else null
 if packed!=null: return packed.instantiate() as Node3D
 # Headless/no-editor QA can inspect the exact asset without a shared import sweep.
 var document:=GLTFDocument.new()
 var state:=GLTFState.new()
 if document.append_from_file(ProjectSettings.globalize_path(MODEL),state)!=OK: return null
 return document.generate_scene(state) as Node3D
