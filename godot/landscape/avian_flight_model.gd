extends Node3D
## Runtime for one complete Blender/GLB bird. World position belongs to the
## route. This model alone owns feather, body, and foot deformation.
const ACTIONS := [&"idle",&"takeoff",&"fly",&"glide",&"land"]
const FORCE_OLD := "--aves-rig-base"
const PREVIEW := "--aves-rig-preview"
const DEFAULT_RIGS := ["eagle_flight.glb","crow_flight.glb"]
var player:AnimationPlayer
var skeleton:Skeleton3D
var model:Node3D
var shown_action:=&""
var _last_time:=0.
var _airborne:=false
var _root_offset:=Vector3.ZERO
var _wing_match:=0.
var _phase_tracks:=false

static func create(path:String, parent:Node3D, radius:float, margin:float, toe_y:float=0.) -> Node3D:
	var flags:=OS.get_cmdline_user_args()
	if flags.has(FORCE_OLD) or (path.get_file() not in DEFAULT_RIGS and not flags.has(PREVIEW)) or not ResourceLoader.exists(path,"PackedScene"): return null
	var packed:=load(path) as PackedScene
	if packed==null: return null
	var candidate:=packed.instantiate() as Node3D
	if candidate==null: return null
	var players:=candidate.find_children("*","AnimationPlayer",true,false)
	var ap:=players[0] as AnimationPlayer if not players.is_empty() else null
	var rigs:=candidate.find_children("*","Skeleton3D",true,false)
	var sk:=rigs[0] as Skeleton3D if rigs.size()==1 else null
	var meshes:=candidate.find_children("*","MeshInstance3D",true,false)
	var skinned:=meshes.any(func(m:MeshInstance3D)->bool: return m.skin!=null and m.mesh!=null)
	if ap==null or sk==null or not skinned or not ACTIONS.all(func(clip:StringName)->bool: return ap.has_animation(clip)):
		candidate.free()
		push_warning("Native bird rig not usable: "+path)
		return null
	var result:Node3D=load("res://landscape/avian_flight_model.gd").new()
	result.name="AvianRig"
	parent.add_child(result)
	result.add_child(candidate)
	result.model=candidate
	result.player=ap
	result.skeleton=sk
	result._root_offset=Vector3.DOWN*toe_y
	candidate.position=result._root_offset
	for m:MeshInstance3D in meshes:
		m.visibility_range_end=radius
		m.visibility_range_end_margin=margin
		m.set_meta("no_toon",true)
	ap.callback_mode_process=AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# glTF has no loop field; the authored loop endpoints have been checked.
	for clip:StringName in [&"idle",&"fly",&"glide"]:
		ap.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	result._choose_glide_match()
	result.reset_perch()
	return result

## Just like the wyvern: switch to glide near its wing pose rather than
## collapsing a downstroke halfway through. A matched phase is cached per rig.
func _choose_glide_match()->void:
	var fly:=player.get_animation(&"fly")
	var glide:=player.get_animation(&"glide")
	var pairs:Array[Vector2i]=[]
	for i in fly.get_track_count():
		if fly.track_get_type(i)!=Animation.TYPE_ROTATION_3D: continue
		var path:=fly.track_get_path(i)
		if path.get_subname_count()==0 or not String(path.get_subname(0)).to_lower().begins_with("wing"): continue
		var g:=glide.find_track(path,Animation.TYPE_ROTATION_3D)
		if g>=0: pairs.append(Vector2i(i,g))
	if pairs.is_empty(): return
	_phase_tracks=true
	var best:=INF
	for i in 32:
		var t:=fly.length*float(i)/32.
		var score:=0.
		for pair:Vector2i in pairs:
			score+=fly.rotation_track_interpolate(pair.x,t).angle_to(glide.rotation_track_interpolate(pair.y,0.))
		if score<best:
			best=score
			_wing_match=t

func clip_duration(clip:StringName)->float:
	return player.get_animation(clip).length

func reset_perch()->void:
	_airborne=false
	_last_time=0.
	shown_action=&"idle"
	player.play(shown_action,0.)
	player.seek(0.,true)
	player.advance(0.)

func rest_step(dt:float, near:bool)->void:
	if not _airborne and near: player.advance(minf(dt,.10))

func flight_step(t:float, total:float, flap:bool, cadence:float=1.)->void:
	var launch:=clip_duration(&"takeoff")
	var landing:=clip_duration(&"land")
	var dt:=clampf(t-_last_time,0.,.10) if _airborne else 0.
	_airborne=true
	_last_time=t
	if t<launch:
		if shown_action!=&"takeoff":
			shown_action=&"takeoff"
			player.play(shown_action,0.)
		player.seek(t,true)
	elif total-t<=landing:
		if shown_action!=&"land":
			shown_action=&"land"
			player.play(shown_action,.12)
		player.advance(dt)
	else:
		var next := (&"fly" if flap else &"glide")
		if shown_action!=next:
			if _phase_tracks and shown_action==&"fly" and next==&"glide":
				var cycle:=clip_duration(&"fly")
				var past:=fposmod(player.current_animation_position-_wing_match,cycle)
				var gap:=minf(past,cycle-past)
				if gap>maxf(.035,dt*1.35):
					player.advance(dt*clampf(cadence,.72,1.30))
					return
			var from_glide:=shown_action==&"glide" and next==&"fly"
			shown_action=next
			player.play(shown_action,.19)
			if from_glide and _phase_tracks:
				player.advance(0.)
				player.seek(_wing_match,false)
		player.advance((dt*clampf(cadence,.72,1.30)) if shown_action==&"fly" else dt)
