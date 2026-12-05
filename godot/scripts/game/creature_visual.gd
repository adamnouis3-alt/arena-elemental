## Visual for one creature. Wolf and boar use the production GLB (assets/open-world-wildlife.glb) with the
## reference's pivots: <kind>Head, <kind>HeadJaw, <kind>Torso, <kind>Tail and legs in the reference order
## [LegRearL, LegFrontL, LegRearR, LegFrontR]; their gait is a port of animLegs' wildlife branch
## (mundo.html ~909-930). The wolf wears the "Arctic Blood Wolf" look (wolf_look.gd: white fur, blood,
## scars, fur shells). The Lobo Alfa boss is the same GLB wolf inside a 2.6× body group (mobMesh's alfa:
## b.scale 2.6, icy fur, glowing eyes, five ice spines along the back, a glow halo). Every other kind is
## built by mob_models.gd (port of mobMesh, with its per-kind animation).
## The bear (oso) uses its own GLB (assets/oso-bear.glb: scarred pale bear, baked fur texture + normal
## map, same pivot names with prefix "oso") and the wildlife gait; not in the reference, which builds it
## from spheres. The GLB's own animation clips are not used.
## Orco / Orco jefe (not in the reference) use the user's own rigged glTF models (assets/orc/orco.gltf,
## orco_jefe.gltf: 17-bone Skeleton3D, clips Idle 3 s, March 1 s, Attack 1.2 s). Their AnimationPlayer is
## driven by the creature state (orc_anim_for: attacking → Attack, moving → March, else Idle). Both models
## already hold their blade on a BoneAttachment3D of bone "Hand.R"; attach_sword() uses it and only builds
## a procedural sword there when the hand is empty. Fallback without the models: mob_models.gd _orco().
extends Node3D

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const WolfLook := preload("res://scripts/game/wolf_look.gd")
const WILDLIFE := "res://assets/open-world-wildlife.glb"
const BEAR := "res://assets/oso-bear.glb"
const ORC_SCENES := {"orco": "res://assets/orc/orco.gltf", "orco_jefe": "res://assets/orc/orco_jefe.gltf"}
## Attack clip (1.2 s) is played in this many seconds (swing starts when the sim lands the hit).
const ORC_ATTACK_T := 0.75
## Ground speed (m/s) at which the March clip plays at 1×.
const ORC_MARCH_SPD := 4.5
const WOLF_GALLOP := [0.0, 2.55, 0.65, 3.15]
const LEG_NAMES := ["LegRearL", "LegFrontL", "LegRearR", "LegFrontR"]

static var _wild_scene: PackedScene
static var _bear_scene: PackedScene
static var _orc_scenes := {}

var kind := ""
var wild := false
var wolf := false
var bear := false # oso on assets/oso-bear.glb
var legs: Array[Node3D] = []
var hip_y: Array[float] = []
var head: Node3D
var jaw: Node3D
var torso: Node3D
var tail: Node3D
var stride := -1.0
var mats: Array[Material] = []
var base_col := Color.WHITE
var prefix := "" # GLB node-name prefix ("lobo" also for the alfa)
var body: Node3D # alfa: the 2.6× group that tilts on its attacks (extra.body)
var fur: Array[ShaderMaterial] = [] # wolf look: [skin, shells]
var spines: Array[MeshInstance3D] = []
var _wounds := -1.0
var orc := false # orco / orco_jefe on its glTF model
var anim_player: AnimationPlayer
var sword: Node3D # blade held by the Hand.R bone attachment
var orc_anim := "" # clip currently requested: Idle / March / Attack
var _orc_atk_t := 0.0
var _orc_last_atk := INF
var _orc_last_pose := 0


## Rider fit for the GLB bear. Not in the reference: MOUNT.oso.seat 1.05 was set for the sphere bear and
## would sink the rider ~.8 m into this one. Measured like MOUNT.lobo/jabali (their seat sits ~.2-.3 below
## the GLB back at the saddle × mountVis' 1.3): bear back ~1.5 at z -.25 → 1.95 mounted → seat 1.65.
## `spread` is the hero's leg spread (animHero legSpread: lobo .77, jabali .88); the bear is wider.
const BEAR_RIDE := {"seat": 1.65, "back": 0.25, "spread": 1.0}


## MOUNT[kind] with the GLB bear's rider fit applied (visual seat only; the sim keeps Ref.mount).
static func mount_fit(k: String) -> Dictionary:
	var m: Dictionary = Ref.mount(k).duplicate()
	if k == "oso" and ResourceLoader.exists(BEAR):
		m.merge(BEAR_RIDE, true)
	return m


## Returns the GLB sub-tree for `kind` ("lobo" / "jabali" / "oso") with all pivots, or null.
static func wildlife_source(k: String) -> Node3D:
	var scene: PackedScene
	if k == "oso":
		if _bear_scene == null:
			_bear_scene = load(BEAR)
		scene = _bear_scene
	else:
		if _wild_scene == null:
			_wild_scene = load(WILDLIFE)
		scene = _wild_scene
	if scene == null:
		return null
	var root := scene.instantiate()
	var src := root.find_child(k, true, false) as Node3D
	if src == null:
		root.free()
		return null
	src.get_parent().remove_child(src)
	root.free()
	return src


## `noise_seed` varies the blood/scar noise between wolves (visual only).
func setup(k: String, noise_seed := -1.0) -> void:
	kind = k
	var def: Dictionary = Ref.mob(k)
	base_col = Color(def.get("col", "#ffffff"))
	if ORC_SCENES.has(k) and _setup_orc(k):
		return
	if k == "lobo" or k == "jabali" or k == "alfa" or k == "oso":
		prefix = k if k == "jabali" or k == "oso" else "lobo"
		var src := wildlife_source(prefix)
		if src and _bind_wildlife(src):
			wild = true
			wolf = prefix == "lobo"
			bear = prefix == "oso"
			if wolf:
				var s := noise_seed if noise_seed >= 0.0 else randf() * 100.0
				fur = WolfLook.apply(src, "alfa" if k == "alfa" else "arctic_blood", s)
				mats.clear()
				mats.append_array(fur)
			if k == "alfa":
				body = Node3D.new()
				body.name = "AlfaBody"
				body.scale = Vector3.ONE * 2.6
				add_child(body)
				body.add_child(src)
				_alfa_extras()
			else:
				add_child(src)
			return
		legs.clear()
		hip_y.clear()
		if src:
			src.free()
	_build_placeholder(def)


## Clip for an orc in this state (pure, used by anim and tests).
static func orc_anim_for(moving: bool, attacking: bool) -> String:
	return "Attack" if attacking else ("March" if moving else "Idle")


static func orc_scene(k: String) -> PackedScene:
	if not _orc_scenes.has(k):
		var path: String = ORC_SCENES.get(k, "")
		_orc_scenes[k] = load(path) if path != "" and ResourceLoader.exists(path) else null
	return _orc_scenes[k]


func _setup_orc(k: String) -> bool:
	var scene := orc_scene(k)
	if scene == null:
		return false
	var root := scene.instantiate() as Node3D
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer if root else null
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D if root else null
	if ap == null or skel == null:
		if root:
			root.free()
		return false
	root.name = "OrcModel"
	for nm in ["Idle", "March"]:
		if ap.has_animation(nm):
			ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
	sword = attach_sword(skel, k == "orco_jefe")
	# own materials per creature so the hit flash does not leak to the others
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for si in inst.mesh.get_surface_count():
			var sm := inst.get_active_material(si)
			if sm is StandardMaterial3D:
				var c := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
				inst.set_surface_override_material(si, c)
				mats.append(c)
	add_child(root)
	anim_player = ap
	orc = true
	_play_orc("Idle", 0.0)
	return true


## The blade in the right hand: the model's own mesh under the Hand.R BoneAttachment3D, or a procedural
## sword (grip, guard, notched blade along the bone's -X like the models' blades) when the hand is empty.
static func attach_sword(skel: Skeleton3D, big := false) -> Node3D:
	var hand: BoneAttachment3D = null
	for c in skel.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_name == "Hand.R":
			hand = c
			break
	if hand == null:
		if skel.find_bone("Hand.R") < 0:
			return null
		hand = BoneAttachment3D.new()
		hand.name = "Hand_R"
		hand.bone_name = "Hand.R"
		skel.add_child(hand)
	for c in hand.get_children():
		if c is MeshInstance3D:
			c.set_meta("orc_sword", true)
			return c
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#3c4248")
	iron.metallic = 0.6
	iron.roughness = 0.5
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#8c9694")
	steel.metallic = 0.8
	steel.roughness = 0.35
	var lea := StandardMaterial3D.new()
	lea.albedo_color = Color("#3a2418")
	var sw := Node3D.new()
	sw.name = "Sword"
	sw.position = Vector3(0, 0.12, 0)
	sw.set_meta("orc_sword", true)
	hand.add_child(sw)
	var ln := 0.75 if big else 0.6
	var parts := [
		[CylinderMesh.new(), lea, Vector3(0, 0, 0), Vector3(0, 0, PI / 2)],
		[BoxMesh.new(), iron, Vector3(-0.12, 0, 0), Vector3.ZERO],
		[BoxMesh.new(), steel, Vector3(-0.14 - ln / 2, 0, 0), Vector3.ZERO],
	]
	(parts[0][0] as CylinderMesh).top_radius = 0.03
	(parts[0][0] as CylinderMesh).bottom_radius = 0.03
	(parts[0][0] as CylinderMesh).height = 0.2
	(parts[1][0] as BoxMesh).size = Vector3(0.05, 0.22, 0.06)
	(parts[2][0] as BoxMesh).size = Vector3(ln, 0.1 if big else 0.08, 0.02)
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.material_override = p[1]
		mi.position = p[2]
		mi.rotation = p[3]
		sw.add_child(mi)
	return sw


## Picks the orc clip from the entity: attacking (host: `atk` jumped back up to MOB.cd, i.e. mobs.gd's
## generic melee just landed a hit; co-op clients: pose rising to 1) → Attack for ORC_ATTACK_T s,
## moving (speed > .4) → March scaled by speed, else Idle.
func _anim_orc(o: Dictionary, sp: float, dt: float) -> void:
	var atk := float(o.get("atk", 0.0))
	var pose := int(o.get("pose", 0))
	if atk > _orc_last_atk + 0.2 or (pose == 1 and _orc_last_pose != 1):
		_orc_atk_t = ORC_ATTACK_T
	_orc_last_atk = atk
	_orc_last_pose = pose
	var attacking := _orc_atk_t > 0
	_orc_atk_t = maxf(0.0, _orc_atk_t - dt)
	_play_orc(orc_anim_for(sp > 0.4, attacking), sp)


func _play_orc(nm: String, sp: float) -> void:
	if anim_player == null or not anim_player.has_animation(nm):
		return
	if nm == "Attack":
		if orc_anim != "Attack":
			anim_player.play(nm, 0.1, anim_player.get_animation(nm).length / ORC_ATTACK_T)
		anim_player.speed_scale = 1.0
	else:
		if nm != orc_anim:
			anim_player.play(nm, 0.2)
		anim_player.speed_scale = clampf(sp / ORC_MARCH_SPD, 0.6, 1.8) if nm == "March" else 1.0
	orc_anim = nm


func _bind_wildlife(src: Node3D) -> bool:
	for n in LEG_NAMES:
		var leg := src.find_child(prefix + n, true, false) as Node3D
		if leg == null:
			return false
		legs.append(leg)
		hip_y.append(leg.position.y)
	head = src.find_child(prefix + "Head", true, false)
	torso = src.find_child(prefix + "Torso", true, false)
	tail = src.find_child(prefix + "Tail", true, false)
	jaw = head.find_child(prefix + "HeadJaw", true, false) if head else null
	if head == null or torso == null or tail == null or jaw == null:
		return false
	# own material per creature so the hit flash does not leak to the others
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var n_surf := inst.mesh.get_surface_count() if inst.mesh else 0
		if n_surf > 1:
			# bear parts: baked fur surface + vertex-coloured eyes/teeth/claws surface
			for s in n_surf:
				var sm := inst.get_active_material(s)
				if sm is StandardMaterial3D:
					var sc := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					inst.set_surface_override_material(s, sc)
					mats.append(sc)
			continue
		var m: Material = inst.get_active_material(0)
		if m is StandardMaterial3D:
			var c := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			# the fur colour lives in COLOR_0 (mundo.html wildlifeMesh); Godot's glTF import leaves it off,
			# which drew the boar plain white. Values are linear, like three's vertexColors.
			if prefix != "oso" and inst.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
				c.vertex_color_use_as_albedo = true
			inst.material_override = c
			mats.append(c)
	return true


## mobMesh alfa: five ice cones along the spine (ConeGeometry(.07,.34,5) at (0, 1.1-i*.03, .32-i*.17),
## rotation.x -.5; 0x9ef0ff, emissive 0x35b8e0 ×1.2, roughness .1) and an additive glow (2.2 wide at
## (0,1,.9), 0x8ee8ff, opacity .35). The GLB back sits ~.12 higher than the procedural wolf's, so the
## spines are lifted by that much.
func _alfa_extras() -> void:
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color("#9ef0ff")
	ice.emission_enabled = true
	ice.emission = Color("#35b8e0")
	ice.emission_energy_multiplier = 1.2
	ice.roughness = 0.1
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.07
	cone.height = 0.34
	cone.radial_segments = 5
	cone.rings = 1
	for i in 5:
		var c := MeshInstance3D.new()
		c.name = "IceSpine%d" % i
		c.mesh = cone
		c.material_override = ice
		c.position = Vector3(0, 1.22 - i * 0.03, 0.32 - i * 0.17)
		c.rotation.x = -0.5
		body.add_child(c)
		spines.append(c)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.no_depth_test = false
	gm.albedo_texture = tex
	gm.albedo_color = Color("#8ee8ff", 0.35)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var glow := MeshInstance3D.new()
	glow.name = "AlfaGlow"
	glow.mesh = quad
	glow.material_override = gm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position = Vector3(0, 1, 0.9)
	body.add_child(glow)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	mats.append(m)
	return m


## Procedural body for every kind that does not use the GLB (port of mobMesh, see mob_models.gd):
## binds the reference pivots (legs, tail, head, torso, body) and keeps the rest of mobMesh's `extra`
## (arms, core, wings, pincers, bow, espectro cloth, ghost flag) in meta "mm_extra" for anim().
## `def` may carry "_opt" ({lvl, col}) when anim() rebuilds a level/element-dependent model
## (goblin veterans/assassins at lvl >= 15, golem element colour), since setup() only knows the kind.
func _build_placeholder(def: Dictionary) -> void:
	var MobModels = load("res://scripts/game/mob_models.gd")
	if has_meta("mm_model"):
		var old: Node3D = get_meta("mm_model")
		remove_child(old)
		old.free()
	var opt: Dictionary = def.get("_opt", {})
	var m: Node3D = MobModels.build(kind, opt)
	add_child(m)
	set_meta("mm_model", m)
	set_meta("mm_opt", opt)
	var ex: Dictionary = m.get_meta("extra")
	set_meta("mm_extra", ex)
	mats.clear()
	for mt in m.get_meta("mats"):
		mats.append(mt)
	legs.clear()
	hip_y.clear()
	for l in m.get_meta("legs"):
		legs.append(l)
		hip_y.append((l as Node3D).position.y)
	tail = ex.get("tail")
	head = ex.get("head")
	torso = ex.get("torso")
	body = ex.get("body")


## Port of animLegs(o,sp,t,dt). `o` is the sim entity dictionary.
func anim(o: Dictionary, sp: float, t: float, dt: float) -> void:
	if orc:
		_anim_orc(o, sp, dt)
		return
	if not wild:
		# animEnt's non-wildlife branches + animLegs' generic gait (mundo.html 1999-2018, 933-936)
		var mob: Dictionary = Ref.mob(kind)
		var opt: Dictionary = get_meta("mm_opt", {})
		if not has_meta("mm_bound") and o.has("lvl"):
			set_meta("mm_bound", true)
			var want := {"lvl": int(o.get("lvl", 1)), "col": str(o.get("col", ""))}
			var gob_change: bool = mob.has("gob") and ((int(opt.get("lvl", 1)) >= 15) != (int(want.lvl) >= 15))
			if gob_change or (kind == "golem" and str(opt.get("col", "")) != want.col):
				_build_placeholder({"_opt": want})
		var ex: Dictionary = get_meta("mm_extra", {})
		var wob: float = float(o.get("wob", 0.0))
		var pose: int = int(o.get("pose", 0))
		var do_legs := true
		if ex.has("cl"):
			(ex.cl as StandardMaterial3D).emission_energy_multiplier = 0.8 + float(o.get("flash", 0.0)) * 8
		if mob.has("gob") and ex.has("aR"):
			var sw: float = float(o.get("sw", 0.0))
			var role: String = mob.gob
			var wk := sin(t * (14.0 if sp > 3 else 7.0) + wob) * minf(0.7, sp * 0.12)
			var aL: Node3D = ex.aL
			var aR: Node3D = ex.aR
			if role == "arq":
				var aim: bool = bool(o.get("aim", false)) or sw > 0
				aL.rotation.x = JS.lerp_js(aL.rotation.x, -1.45 if aim else -0.2 + wk, 0.25)
				aR.rotation.x = JS.lerp_js(aR.rotation.x, -1.35 if aim else -0.2 - wk, 0.25)
				aR.rotation.z = JS.lerp_js(aR.rotation.z, (0.1 if sw > 0.5 else 0.75) if aim else 0.0, 0.3)
			else:
				aL.rotation.x = JS.lerp_js(aL.rotation.x, -1.1 if role == "esc" else (-1.6 if role == "exp" and sw > 0 else -0.15 - wk), 0.25)
				var a: float = (-2.6 if sw > 0.55 else JS.lerp_js(-0.2, -2.6, sw / 0.55)) if sw > 0 else (-0.5 if role == "cha" else -0.25 + wk)
				aR.rotation.x = JS.lerp_js(aR.rotation.x, a, 0.4)
			torso.rotation.x = 0.25 + (0.3 if sw > 0 and sw < 0.55 else 0.0)
			head.rotation.y = sin(t * 0.8 + wob) * 0.35 if sp < 0.5 else 0.0
			if ex.get("ghost", false):
				# opacity 1 while swinging or within 5 m of the player, else .22
				var near := sw > 0
				var par := get_parent()
				var wv = par.get("world") if par else null
				if not near and wv != null and o.has("pos"):
					var pp: Vector3 = wv.P.pos
					var op: Vector3 = o.pos
					near = JS.hypot(op.x - pp.x, op.z - pp.z) < 5
				for mt in mats:
					var sm := mt as StandardMaterial3D
					sm.albedo_color.a = JS.lerp_js(sm.albedo_color.a, 1.0 if near else 0.22, 0.1)
		elif (kind == "orco" or kind == "orco_jefe") and ex.has("aR"):
			# procedural fallback (no glTF): right arm swings for ORC_ATTACK_T after each hit
			var atk := float(o.get("atk", 0.0))
			if atk > _orc_last_atk + 0.2 or (pose == 1 and _orc_last_pose != 1):
				_orc_atk_t = ORC_ATTACK_T
			_orc_last_atk = atk
			_orc_last_pose = pose
			_orc_atk_t = maxf(0.0, _orc_atk_t - dt)
			var wk := sin(t * (14.0 if sp > 3 else 7.0) + wob) * minf(0.7, sp * 0.12)
			var aR: Node3D = ex.aR
			(ex.aL as Node3D).rotation.x = -0.2 - wk
			aR.rotation.x = JS.lerp_js(aR.rotation.x, -2.4 if _orc_atk_t > ORC_ATTACK_T * 0.5 else (-0.3 if _orc_atk_t > 0 else -0.35 + wk), 0.35)
			orc_anim = orc_anim_for(sp > 0.4, _orc_atk_t > 0)
		elif kind == "titan":
			do_legs = false
			var ph := t * 5 + wob
			var a := minf(0.45, sp * 0.12)
			for i in legs.size():
				legs[i].rotation.x = sin(ph + (PI if i else 0.0)) * a
			var aL: Node3D = ex.aL
			var aR: Node3D = ex.aR
			aL.rotation.x = JS.lerp_js(aL.rotation.x, -2.7 if pose else sin(ph) * a, 0.15)
			aR.rotation.x = JS.lerp_js(aR.rotation.x, -2.7 if pose else -sin(ph) * a, 0.15)
			(ex.core as Node3D).rotation.y = t * 2
		elif kind == "wyvern":
			do_legs = false
			var dive := pose == 2
			var f := 0.15 if dive else sin(t * (9.0 if pose else 5.0) + wob) * 0.75
			(ex.wL as Node3D).rotation.z = f + (-0.9 if dive else 0.0)
			(ex.wR as Node3D).rotation.z = -f - (-0.9 if dive else 0.0)
			body.rotation.x = JS.lerp_js(body.rotation.x, 0.7 if dive else (-0.25 if pose else minf(0.3, sp * 0.02)), 0.12)
			body.position.y = sin(t * 5 + wob) * 0.15
			for l in legs:
				l.rotation.x = 0.9
		elif kind == "golem":
			do_legs = false
			(ex.golem_mat as StandardMaterial3D).albedo_color = Color.hex(0x9ccbd8ff if float(o.get("slow", 0.0)) > 0 else 0x8d877dff)
			var core: Node3D = ex.core
			core.rotation.y = t * 2 + wob
			core.position.y = 1.5 + sin(t * 2 + wob) * 0.05
			(ex.aL as Node3D).rotation.x = sin(t * 1.3 + wob) * 0.08
			(ex.aR as Node3D).rotation.x = -sin(t * 1.3 + wob) * 0.08
		elif ex.has("cl"): # espectro (mobMesh's final else)
			do_legs = false
			for i in legs.size():
				legs[i].rotation.x = -0.4 + sin(t * 3 + i) * 0.25
		else:
			if kind == "escorpion":
				var cd := float(Ref.mob("escorpion").get("cd", 1.4))
				tail.rotation.x = JS.lerp_js(tail.rotation.x, 0.6 if float(o.get("atk", 0.0)) > cd - 0.35 else sin(t * 2 + wob) * 0.08, 0.25)
			if kind == "alfa" and body:
				body.rotation.x = JS.lerp_js(body.rotation.x, 0.22 if pose else 0.0, 0.2)
		if do_legs:
			var ph: float = t * (14.0 if sp > 3 else 7.0) + wob
			var amp := minf(0.9, sp * 0.15)
			for i in legs.size():
				legs[i].rotation.x = sin(ph + (PI if (i == 1 or i == 2) else 0.0)) * amp
			if tail:
				tail.rotation.y = sin(t * 8 + wob) * 0.4
		return
	var idle: float = t + o.wob
	var strd := JS.smooth(0.15, 5, sp)
	var gallop := JS.smooth(4, 8, sp) if wolf else 0.0
	var step_ := minf(0.88 if wolf else 0.67, sp * (0.14 if wolf else 0.112))
	if stride < 0:
		stride = o.wob
	stride = fmod(stride + dt * minf(18.0 if wolf else 16.0, (4.7 if wolf else 4.2) + sp * 0.98), TAU)
	var ph2 := stride
	for i in legs.size():
		var offset := JS.lerp_js(PI if (i == 1 or i == 2) else 0.0, WOLF_GALLOP[i], gallop)
		var swing := sin(ph2 + offset)
		var lift := maxf(0, cos(ph2 + offset)) * step_ * (0.12 if wolf else 0.09)
		var angle := swing * step_
		legs[i].rotation.x = angle
		legs[i].position.y = hip_y[i] - minf(0.06, hip_y[i] * (1 - cos(angle))) + lift
	var sniff := 0.0 if wolf else 0.16 * pow(0.5 + 0.5 * sin(idle * 1.6), 7)
	head.rotation.x = (0.12 if wolf else 0.20) * strd + sin(ph2 * 2) * step_ * 0.10 + sniff * (1 - strd)
	var bite: bool = o.pose == 1
	if body:
		body.rotation.x = JS.lerp_js(body.rotation.x, 0.22 if o.pose else 0.0, 0.2)
	if not fur.is_empty():
		# fresh blood follows the damage taken (visual only)
		var wnd := clampf(1.0 - float(o.get("hp", 1.0)) / maxf(1.0, float(o.get("max", 1.0))), 0.0, 1.0)
		if absf(wnd - _wounds) > 0.01:
			_wounds = wnd
			for m in fur:
				m.set_shader_parameter("wounds", wnd)
	var rest := 0.19 if wolf else (0.2 if bear else 0.09) # the bear keeps a snarl
	var open := ((0.66 if wolf else (0.55 if bear else 0.39)) if bite else rest + strd * (0.10 + sin(ph2 * 2) * 0.025) + sniff * 0.26)
	jaw.rotation.x = JS.lerp_js(jaw.rotation.x, open, minf(1, dt * (25.0 if bite else 11.0)))
	if bite:
		head.rotation.x -= 0.10 if wolf else 0.20
	head.rotation.y = sin(idle * (1.5 if wolf else 1.1)) * (1 - strd) * 0.13
	torso.scale.y = 1 + 0.016 * sin(idle * (2.9 if wolf else 2.4)) * (1 - strd)
	tail.rotation.y = sin(idle * (4.0 if wolf else 6.0)) * (0.18 if wolf else 0.10) + sin(ph2) * step_ * 0.17
	tail.rotation.x = step_ * (-0.26 if wolf else -0.12)


## Hit flash: emissive = col * flash * 4 (animEnt)
func set_flash(f: float, col: String) -> void:
	for m in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("flash", Color(col) * f * 4.0 if f > 0 else Color.BLACK)
			continue
		var sm := m as StandardMaterial3D
		if f > 0:
			sm.emission_enabled = true
			sm.emission = Color(col) * f * 4.0
		elif sm.emission_enabled:
			sm.emission_enabled = false


## Airborne pose used while ridden and jumping: legs i<2 at .6, others -.6
func air_pose() -> void:
	for i in legs.size():
		legs[i].rotation.x = 0.6 if i < 2 else -0.6
