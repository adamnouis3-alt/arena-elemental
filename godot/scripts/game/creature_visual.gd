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
## The deer (ciervo) uses assets/ciervo-deer.glb the same way (prefix "ciervo", baked fur, wildlife gait;
## not in the reference, which builds it from boxes and cones).
## Orco / Orco jefe (not in the reference) use the user's own rigged glTF models (assets/orc/orco.gltf,
## orco_jefe.gltf: 17-bone Skeleton3D, clips Idle 3 s, March 1 s, Attack 1.2 s). Their AnimationPlayer is
## driven by the creature state (orc_anim_for: attacking → Attack, moving → March, else Idle). Both models
## already hold their blade on a BoneAttachment3D of bone "Hand.R"; attach_sword() uses it and only builds
## a procedural sword there when the hand is empty. Fallback without the models: mob_models.gd _orco().
## Civilisations (mundo_razas_wip.html, kinds `<race>_<role>`, roles gue/exp/arq/cha/esc/rey, plus the
## merchant look `<race>_mer` or setup(kind, -1, true)): orco_* on the orc glTF (orco_gue on orco_jefe.gltf; orco_rey and the warband chief orco_jefe on the high orc, high_orc.glb),
## elfo_* (todos los roles) en el elfo guerrero y delfo_* en la hechicera (elf_rig.gd);
## role props from mob_models.gd's civBody builders on the hand / head / chest bones (CIV_PROPS); the
## glTF clips Idle / March / Attack are picked like the orc's (attack also on goblin_ai's `sw` / archer
## `aim`). enano_* (and every civ kind when a model is missing) is mob_models.gd's civBody port.
extends Node3D

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const DragonRig := preload("res://scripts/game/dragon_rig.gd")
const StormRig := preload("res://scripts/game/storm_wyvern_rig.gd")
const Wyvern := preload("res://assets/wyvern/wyvern.gd")
const WYVERN_SCENES := {"wyvern": "res://assets/wyvern/wyvern.tscn", "dragon_negro": "res://assets/dragon/dragon.tscn"}
const WolfLook := preload("res://scripts/game/wolf_look.gd")
const HornPose := preload("res://scripts/game/war_horn_pose.gd")
const SpiderRig := preload("res://scripts/game/spider_rig.gd")
const WolfRig := preload("res://scripts/game/wolf_rig.gd")
const CorruptWolfRig := preload("res://scripts/game/corrupted_wolf_rig.gd")
const OrcRig := preload("res://scripts/game/orc_rig.gd")
const DwarfRig := preload("res://scripts/game/dwarf_rig.gd")
const ElfRig := preload("res://scripts/game/elf_rig.gd") # elfo guerrero y hechicera elfa oscura hechos a mano
const ShadowRig := preload("res://scripts/game/shadow_rig.gd")
const GolemRig := preload("res://scripts/game/golem_rig.gd") # gólem de práctica y Titán (gólem v2)
const BearRig := preload("res://scripts/game/bear_rig.gd") # oso nuevo con clips
const KnightRig := preload("res://scripts/game/knight_rig.gd") # caballero de la colina
const MeleePose := preload("res://scripts/game/melee_pose.gd") # swordsman wind-up / release / feint / parry poses
const WildLooks := preload("res://scripts/game/wild_looks.gd") # bear proportions, rear / eat / howl / graze poses
const WILDLIFE := "res://assets/open-world-wildlife.glb"
const BEAR := "res://assets/oso-bear.glb"
const DEER := "res://assets/ciervo-deer.glb" # deer (ciervo): tawny deer with antlers, same pivot scheme (prefix "ciervo")
const ORC_SCENES := {"orco": "res://assets/orc/orco.gltf", "orco_jefe": "res://assets/orc/high_orc.glb"}
## Cuerpos de IA (TRELLIS, tools/orc_ai) sobre los esqueletos y clips de assets/orc. Orcos: solo el caudillo
## pálido (rol rey, rig orco_jefe.gltf con escudo y cuchilla); el resto de orcos y el jefe de mazmorra siguen
## con sus modelos. Goblins: el goblin flaco (rig orco.gltf) a su tamaño, y el rey goblin más grande (rig
## orco_jefe.gltf). Sin el archivo, el modelo de siempre (el goblin procedural de mob_models.gd).
const ORC_AI_SCENES := {"orco_rey": "res://assets/orc_ai/orc_pale_ai.gltf"}
const GOBLIN_AI_SCENES := {"gob": "res://assets/goblin_ai/goblin_ai.gltf", "gob_rey": "res://assets/goblin_ai/goblin_rey_ai.gltf"}
const GOBLIN_AI_SCALE := {"gob": 0.8, "gob_rey": 0.9} # 1.8 m → 1.44 m; 1.95 m → 1.76 m
static var goblin_ai := true # false: the procedural goblin (tests of its pivots, test_models.gd)
## Extra props per civ role on the glTF models ("hide" = hide the model's own hand weapon).
const CIV_PROPS := {
	"gue": [], "exp": ["dagger"], "arq": ["bow", "hide"], "cha": ["staff", "hide"], "esc": ["shield"],
	"rey": ["crown_glow"], "mer": ["hat", "pack", "hide"],
}
## Role colours on the glTF models (CIV: cha wears CIV.oc-tinted robes; the leaders their cape colour).
const ROLE_TINT := {
	"orco_cha": {"Cloth_Dark": ["#6a1a14"]},
	"orco_mer": {"Cloth_Dark": ["#9a2a1a"]},
}
## Paleta anime de los modelos glTF (orcos): colores vivos de raza, ribetes claros y ojos que brillan.
## Se aplica a los materiales que no cambia `tint` (elfos oscuros y roles mandan sobre esto).
const RIG_LOOK := {
	"Orc_Skin": ["#6e9a44"], "Jefe_Skin": ["#5a8238"], "Orc_Ear": ["#62903e"], "Orc_Lip": ["#4e6e34"],
	"Eye_Amber": ["#ffc030", "#ff8a10", 2.2], "Tusk": ["#f6e8c4"], "Leather": ["#7a4a2a"], "Leather_Dark": ["#4a2e24"],
	"Leather_Edge": ["#d09a50"], "Cloth_Dark": ["#8a2a22"], "Cloth_Oxblood": ["#a83a2e"], "Hide": ["#7a5a40"],
	"Brass": ["#f0c050", "#6a4a10", 0.15], "Iron": ["#5e6a76"], "Iron_Black": ["#3a4250"], "Orc_Blood": ["#9a2a22"],
}
## Ojos anime de los GLB de fauna, en el espacio del pivote <prefijo>Head: [centro del ojo +x, normal, radio,
## color del iris]. Medidos en los colores pintados de cada GLB (blanco del ojo).
const WILD_EYES := {
	"jabali": [Vector3(0.201, 0.026, 0.328), Vector3(0.83, 0.24, 0.51), 0.05, Color("#5a2a10")],
	"oso": [Vector3(0.197, 0.163, 0.692), Vector3(0.23, 0.58, 0.78), 0.055, Color("#7a3a12")],
	"ciervo": [Vector3(0.102, 0.08, 0.142), Vector3(0.87, 0.44, 0.23), 0.042, Color("#2a1a10")],
}
## Attack clip (1.2 s) is played in this many seconds (swing starts when the sim lands the hit).
const ORC_ATTACK_T := 0.75
## Ground speed (m/s) at which the March clip plays at 1×.
const ORC_MARCH_SPD := 4.5
const WOLF_GALLOP := [0.0, 2.55, 0.65, 3.15]
const LEG_NAMES := ["LegRearL", "LegFrontL", "LegRearR", "LegFrontR"]

static var _wild_scene: PackedScene
static var _bear_scene: PackedScene
static var _deer_scene: PackedScene
static var deer_glb := true # false: the reference's procedural deer (tests of the generic animLegs gait)
static var _orc_scenes := {}
static var _rig_scenes := {}

var wyvern: Wyvern
var lod_dt := 0.0 # animation LOD (main.gd _sync_creatures): dt summed over skipped frames
var lod_off := Vector3.ZERO # pose offset from o.pos kept while frames are skipped
var lod_seed := randi() % 997 # spreads the skipped frames over the herd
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
var _ml_af := 0 # last o.af seen (melee_pose.gd: the release edge plays the Attack clip on rigs)
var rig := false # glTF humanoid with Idle/March/Attack (orcs, elves, dark elves)
var civ_race := "" # civilisation kinds: orco / elfo / delfo / enano
var civ_role := "" # gue / exp / arq / cha / esc / rey / mer
var merchant := false
var model_path := "" # glTF used ("" = procedural)
var props := {} # prop name -> Node3D (staff, bow, shield, dagger, hat, pack, crown_glow)
var civ_anim := "" # procedural civ bodies: Idle / March / Attack picked like the glTF clip
var civ_ph := INF # dwarves (procedural civBody): gait phase advanced by the distance walked (no foot sliding)
var _orc_last_sw := 0.0
## npc_ai.gd / capture.gd / dismember.gd state shown on the model (o.af, o.parts): Attack clip held at
## hold_k of its length for the guard / wind-up on rigs (-1 = none), horn prop, hidden severed parts.
var hold_k := -1.0
var skel_ref: Skeleton3D
var limb_hider: Node
var horn_prop: Node3D
var _parts_shown := 0
const RIG_BONES := {1: ["UpperArm.L"], 2: ["UpperArm.R"], 4: ["Head"], 8: ["Thigh.L", "Thigh.R"]}


## Rider fit for the GLB bear. Not in the reference: MOUNT.oso.seat 1.05 was set for the sphere bear and
## would sink the rider ~.8 m into this one. Measured like MOUNT.lobo/jabali (their seat sits ~.2-.3 below
## the GLB back at the saddle × mountVis' 1.3): bear back ~1.5 at z -.25 → 1.95 mounted → seat 1.65.
## `spread` is the hero's leg spread (animHero legSpread: lobo .77, jabali .88); the bear is wider.
## wild_looks.gd bear_shape raises the back (torso ×1.3 around the belly): back ~1.79 → seat 2.0.
const BEAR_RIDE := {"seat": 2.0, "back": 0.3, "spread": 1.0}


## MOUNT[kind] with the GLB bear's rider fit applied (visual seat only; the sim keeps Ref.mount).
static func mount_fit(k: String) -> Dictionary:
	var m: Dictionary = Ref.mount(k).duplicate()
	if k == "oso" and BearRig.available():
		m.merge(BearRig.RIDE, true) # oso nuevo (bear_rig.gd)
	elif k == "oso" and ResourceLoader.exists(BEAR):
		m.merge(BEAR_RIDE, true)
	return m


## Jefe Wyvern de Tormenta sobre el wyvern gris: sin silla, con la cresta y algo más grande que el domable.
func _wild_wyvern(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(node.name)
		if nm.begins_with("wyvern_saddle"):
			node.visible = false
		elif nm.begins_with("wyvern_spikes_crest"):
			node.visible = true
	for c in model.get_children():
		(c as Node3D).scale *= 1.3


## Returns the GLB sub-tree for `kind` ("lobo" / "jabali" / "oso") with all pivots, or null.
static func wildlife_source(k: String) -> Node3D:
	var scene: PackedScene
	if k == "oso":
		if _bear_scene == null:
			_bear_scene = load(BEAR)
		scene = _bear_scene
	elif k == "ciervo":
		if not deer_glb:
			return null
		if _deer_scene == null and ResourceLoader.exists(DEER):
			_deer_scene = load(DEER)
		scene = _deer_scene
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


## `noise_seed` varies the blood/scar noise between wolves (visual only). `as_merchant` gives a civ kind
## the merchant look (same as kind "<race>_mer").
func setup(k: String, noise_seed := -1.0, as_merchant := false) -> void:
	var wraith := k in ["jinete_espectral", "caballero_espectral", "heraldo_sombra", "espectro"] # sombras: shadow_rig.gd; su `look` queda para la lógica
	var herald := k == "heraldo_sombra"
	k = String(Ref.mob(k).get("look", k)) # a kind that wears another's body (boar_kinds.gd enano_jinete → enano_gue)
	kind = k
	var def: Dictionary = Ref.mob(k)
	if get_meta("aurora_duel", false):
		# The isolated opponent's blade sweep uses the existing Oathless arm pivots.
		base_col = Color(def.get("col", "#ffffff"))
		_build_placeholder(def)
		return
	if k.ends_with("_colina"): # hombres de la colina: caballero, guardias, soldados y vecinos (knight_rig.gd)
		var kn := KnightRig.build(self)
		if kn != null:
			add_child(kn)
			if k == "arquero_colina":
				KnightRig.arm_archer(self)
			return
	var cp := civ_parse(k)
	if not cp.is_empty():
		civ_race = cp[0]
		civ_role = "mer" if as_merchant else cp[1]
		merchant = civ_role == "mer"
		var MM = load("res://scripts/game/mob_models.gd")
		base_col = Color(def.get("col", MM.CIV_OC[civ_race] if civ_role == "cha" else MM.CIV_COL[civ_race]))
		if civ_race == "enano": # todos los enanos: cuerpo con clips y barba con física (dwarf_rig.gd)
			var dm := DwarfRig.build(self)
			if dm != null:
				add_child(dm)
				sword = get_meta("dwarf_glb").sword
				_attach_civ_props()
				return
		var er := ElfRig.which(civ_race, civ_role)
		if er != "": # todos los elfos: elfo guerrero / hechicera elfa oscura (elf_rig.gd), mercaderes y arqueros incluidos
			var em := ElfRig.build(self, er, civ_role)
			if em != null:
				add_child(em)
				sword = get_meta("elf_glb").sword
				return
		if _setup_civ():
			return
		if merchant and not k.ends_with("_mer"):
			kind = civ_race + "_mer"
		_build_placeholder(def)
		return
	base_col = Color(def.get("col", "#ffffff"))
	if wraith:
		var sm := ShadowRig.build(self)
		if sm != null:
			add_child(sm)
			sword = get_meta("wraith_glb").sword
			if herald: # el Heraldo lleva además su mayal en la izquierda
				ShadowRig.add_flail(self)
			return
	if k == "zorro_nueve_colas": # guardián del santuario (fox_rig.gd)
		var zorro: Node3D = load("res://scripts/game/fox_rig.gd").build(self)
		if zorro != null:
			add_child(zorro)
			return
	if k == "wyvern_gris":
		var gris := StormRig.build(self)
		if gris != null:
			add_child(gris)
			return
	if k == "wyvern": # Wyvern de Tormenta: el wyvern gris sin silla y más grande (storm_wyvern_rig.gd)
		var boss := StormRig.build(self)
		if boss != null:
			_wild_wyvern(boss)
			add_child(boss)
			return
	if k == "dragon_negro": # Dragón Negro: Velkrath v5 con su chorro de fuego (dragon_rig.gd)
		var dragon := DragonRig.build(self)
		if dragon != null:
			add_child(dragon)
			return
	if (k == "golem" or k == "titan") and GolemRig.available(): # gólem v2 (golem_rig.gd)
		var gm := GolemRig.build(self, k, String(def.get("_opt", {}).get("col", "")))
		if gm != null:
			add_child(gm)
			return
	if k == "oso" and BearRig.available(): # oso nuevo con clips (bear_rig.gd)
		var bm := BearRig.build(self)
		if bm != null:
			add_child(bm)
			return
	if WYVERN_SCENES.has(k):
		var scene := rig_scene(WYVERN_SCENES[k])
		if scene:
			wyvern = scene.instantiate() as Wyvern
			wyvern.kind = k # proporciones por jefe (wyvern.gd LOOKS)
			_wyvern_anime()
			add_child(wyvern)
			return
	if (k == "orco" or k == "orco_jefe") and OrcRig.available(): # orco nuevo: esqueleto, clips y músculos (orc_rig.gd)
		var om := OrcRig.build(self, k)
		if om != null:
			add_child(om)
			sword = get_meta("orc_glb").sword
			return
	if ORC_SCENES.has(k) and _setup_orc(k):
		return
	if def.has("gob") and _setup_goblin(String(def.gob)):
		return
	if k == "arana":
		var spider := SpiderRig.build(self)
		if spider != null:
			add_child(spider)
			return
	if k == "lobo_corrupto" and CorruptWolfRig.available(): # montura de orcos y goblins (corrupted_wolf_rig.gd)
		add_child(CorruptWolfRig.build(self))
		return
	if (k == "lobo" or k == "alfa") and WolfRig.available(): # lobo nuevo con esqueleto y clips (wolf_rig.gd)
		var wm := WolfRig.build(self, k)
		wolf = true
		if k == "alfa":
			body = Node3D.new()
			body.name = "AlfaBody"
			body.scale = Vector3.ONE * 2.6
			add_child(body)
			body.add_child(wm)
			_alfa_extras()
		else:
			add_child(wm)
		return
	if k == "lobo" or k == "jabali" or k == "alfa" or k == "oso" or k == "ciervo":
		prefix = k if k == "jabali" or k == "oso" or k == "ciervo" else "lobo"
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
			elif not (prefix=="ciervo" and bool(get_meta("valley_natural_fauna",false))):
				_wild_eyes()
			if k == "alfa":
				body = Node3D.new()
				body.name = "AlfaBody"
				body.scale = Vector3.ONE * 2.6
				add_child(body)
				body.add_child(src)
				_alfa_extras()
			else:
				add_child(src)
				if bear: # cuerpo mucho mayor que la cabeza + pivote para erguirse (wild_looks.gd)
					WildLooks.bear_shape(self, src)
			return
		legs.clear()
		hip_y.clear()
		if src:
			src.free()
	_build_placeholder(def)


## Clip for an orc in this state (pure, used by anim and tests).
static func orc_anim_for(moving: bool, attacking: bool) -> String:
	return "Attack" if attacking else ("March" if moving else "Idle")


## The AI orc body for this key ("orco_rey") when its file exists, else "".
static func orc_ai_path(k: String) -> String:
	var p: String = ORC_AI_SCENES.get(k, "")
	return p if p != "" and ResourceLoader.exists(p) else ""


static func orc_scene(k: String) -> PackedScene:
	if not _orc_scenes.has(k):
		var path: String = orc_ai_path(k)
		if path == "":
			path = ORC_SCENES.get(k, "")
		_orc_scenes[k] = load(path) if path != "" and ResourceLoader.exists(path) else null
	return _orc_scenes[k]


## [race, role] of a civilisation kind (mob_models.gd civ_parse), else [].
static func civ_parse(k: String) -> Array:
	return load("res://scripts/game/mob_models.gd").civ_parse(k)


## glTF used for a civ race/role ("" = procedural civBody: dwarves).
static func civ_model_path(race: String, role: String) -> String:
	match race:
		"orco":
			var oai := orc_ai_path("orco_rey") if role == "rey" else ""
			if oai != "":
				return oai
			if role == "rey":
				return ORC_SCENES["orco_jefe"] # the warlord, highest rank: the high orc (assets/orc/high_orc.glb)
			return "res://assets/orc/orco_jefe.gltf" if role == "gue" else ORC_SCENES["orco"] # warriors on the big orc
	return ""


static func rig_scene(path: String) -> PackedScene:
	if not _rig_scenes.has(path):
		_rig_scenes[path] = load(path) if path != "" and ResourceLoader.exists(path) else null
	return _rig_scenes[path]


## Goblin on its AI body (GOBLIN_AI_SCENES): the orc rig's clips, scaled down, with the role's props.
static func goblin_ai_path(role: String) -> String:
	var p: String = GOBLIN_AI_SCENES["gob_rey" if role == "rey" else "gob"]
	return p if ResourceLoader.exists(p) else ""


func _setup_goblin(role: String) -> bool:
	var path := goblin_ai_path(role) if goblin_ai else ""
	if path == "" or not _setup_rig(rig_scene(path), role == "rey", {}):
		return false
	var model := get_child(get_child_count() - 1) as Node3D
	model.scale = Vector3.ONE * float(GOBLIN_AI_SCALE["gob_rey" if role == "rey" else "gob"])
	model_path = path
	_attach_ual(path)
	civ_role = role
	civ_race = "orco" # the orc kit (wood, iron) for the hand props
	_attach_civ_props()
	return true


func _setup_orc(k: String) -> bool:
	if not _setup_rig(orc_scene(k), k == "orco_jefe", {}):
		return false
	var p := orc_ai_path(k)
	_attach_ual(p if p != "" else String(ORC_SCENES.get(k, "")))
	return true


## Clips de combate de la Universal Animation Library en el esqueleto de orcos y goblins (tools/bake_elf_clips.gd
## -- models=...): tajos alternos, guardia, golpe recibido y paso según velocidad, como los elfos (elf_motion.gd).
func _attach_ual(path: String) -> void:
	if path != "" and not has_meta("elf_ual"):
		load("res://scripts/game/elf_motion.gd").attach(self, anim_player, path)


func _setup_civ() -> bool:
	if civ_race == "orco" and OrcRig.available(): # todos los orcos con el cuerpo nuevo (orc_rig.gd), con su equipo
		var om := OrcRig.build(self, "orco_jefe" if civ_role == "rey" else "orco")
		if om != null:
			add_child(om)
			sword = get_meta("orc_glb").sword
			_attach_civ_props()
			return true
	var path := civ_model_path(civ_race, civ_role)
	if path == "":
		return false
	var tint: Dictionary = ROLE_TINT.get(civ_race + "_" + civ_role, {}).duplicate()
	if not _setup_rig(rig_scene(path), civ_race == "orco" and civ_role == "rey", tint):
		return false
	model_path = path
	if civ_race == "orco":
		orc = true
		_attach_ual(path)
	_attach_civ_props()
	return true


## Role props from civBody's builders, on bone attachments of the glTF skeleton (see CIV_PROPS).
func _attach_civ_props() -> void:
	var want: Array = CIV_PROPS.get(civ_role, [])
	var skel := find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	if "hide" in want and sword != null:
		sword.visible = false
	var hide_mi: MeshInstance3D = null
	for mi in skel.get_children():
		if mi is MeshInstance3D and String(mi.name).ends_with("_Hide"):
			hide_mi = mi
	var top := 1.9
	var back := -0.15
	if has_meta("dwarf_glb"):
		top = 1.38
		back = -0.22
	if hide_mi != null and hide_mi.mesh != null:
		var bb := hide_mi.mesh.get_aabb()
		top = bb.end.y
		back = bb.position.z
	var hi := skel.find_bone("Head")
	var head_y := skel.get_bone_global_rest(hi).origin.y if hi >= 0 else top - 0.3
	var hd := maxf(0.08, (top - head_y) / 2.16)
	var which: Array = want.filter(func(x): return x != "hide")
	var bow_rig := "orc_glb" if has_meta("orc_glb") else ("dwarf_glb" if has_meta("dwarf_glb") else "")
	if "bow" in which and bow_rig != "": # arco propio, empuñado y tensado (orc_bow.gd)
		which.erase("bow")
		var bow: Node3D = load("res://scripts/game/orc_bow.gd").attach(self, bow_rig)
		if bow != null:
			props["bow"] = bow
	if which.is_empty():
		return
	var MM = load("res://scripts/game/mob_models.gd")
	var P: Dictionary = MM.civ_hand_props(civ_race, which, hd)
	for m in P.mats:
		mats.append(m)
	var frames := {
		"HandR": ["Hand.R", Basis(Vector3.RIGHT, -1.1), 0.07],
		"HandL": ["Hand.L", Basis(Vector3.RIGHT, -0.25), 0.07],
		"Head": ["Head", Basis(), 0.0],
		"Chest": ["Chest", Basis(), 0.0],
	}
	for key in frames.keys():
		if not P.has(key):
			continue
		var f: Array = frames[key]
		var bi := skel.find_bone(f[0])
		if bi < 0:
			(P[key] as Node3D).free()
			continue
		var rest := skel.get_bone_global_rest(bi)
		var at := rest.origin + rest.basis.y.normalized() * float(f[2])
		if key == "Head":
			at = Vector3(0, head_y, rest.origin.z)
		elif key == "Chest":
			at = Vector3(0, rest.origin.y + 0.22, back - 0.09)
		var g: Node3D = P[key]
		g.transform = rest.affine_inverse() * Transform3D(f[1], at)
		_bone_attachment(skel, f[0]).add_child(g)
		for c in g.find_children("*", "Node3D", true, false):
			if c.name in ["Weapon", "Bow", "Shield", "Weapon2", "Hat", "Pack", "GlowCrown"]:
				var pn := {"Weapon": "staff", "Bow": "bow", "Shield": "shield", "Weapon2": "dagger", "Hat": "hat", "Pack": "pack", "GlowCrown": "crown_glow"}
				props[pn[String(c.name)]] = c
	if P.extra.has("bow"):
		set_meta("civ_bow", P.extra.bow)


static func _bone_attachment(skel: Skeleton3D, bone: String) -> BoneAttachment3D:
	for c in skel.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_name == bone:
			return c
	var ba := BoneAttachment3D.new()
	ba.name = bone.replace(".", "_")
	ba.bone_name = bone
	skel.add_child(ba)
	return ba


## glTF humanoid (orc / elf): AnimationPlayer + Skeleton3D, looped Idle/March, the hand-R weapon, own
## material per surface (hit flash per creature), `tint` = {material name: [albedo, emission?, energy?]}.
func _setup_rig(scene: PackedScene, big_sword: bool, tint: Dictionary) -> bool:
	if scene == null:
		return false
	var root := scene.instantiate() as Node3D
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer if root else null
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D if root else null
	if ap == null or skel == null:
		if root:
			root.free()
		return false
	var orc_path := ORC_SCENES.values().has(scene.resource_path) or scene.resource_path.begins_with("res://assets/orc_ai/")
	root.name = "OrcModel" if tint.is_empty() and orc_path else "RigModel"
	for nm in ["Idle", "March"]:
		if ap.has_animation(nm):
			ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
	sword = attach_sword(skel, big_sword)
	skel_ref = skel
	# own materials per creature so the hit flash does not leak to the others (and the dark-elf tint)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for si in inst.mesh.get_surface_count():
			var sm := inst.get_active_material(si)
			if sm is StandardMaterial3D:
				var nm := String(sm.resource_name)
				var c := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
				if nm == "Orc_AI" and (inst.mesh.surface_get_format(si) & Mesh.ARRAY_FORMAT_COLOR) != 0: # AI orcs built with --maps (tools/orc_ai): palette colours per vertex times the shade map, like the horse
					c.vertex_color_use_as_albedo = true
					c.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.22})
				if tint.has(nm) or RIG_LOOK.has(nm):
					var tv: Array = tint[nm] if tint.has(nm) else RIG_LOOK[nm]
					c.albedo_color = Color(tv[0])
					if tv.size() > 1:
						c.emission_enabled = true
						c.emission = Color(tv[1])
						c.emission_energy_multiplier = float(tv[2])
					elif c.emission_enabled:
						c.emission_enabled = false
					c.set_meta("tint", nm)
				c.resource_name = nm
				inst.set_surface_override_material(si, c)
				mats.append(c)
	add_child(root)
	anim_player = ap
	rig = true
	orc = orc_path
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
	_attack_edge(o)
	var attacking := _orc_atk_t > 0 or (civ_role == "arq" and bool(o.get("aim", false)))
	var edge := _orc_atk_t >= ORC_ATTACK_T - 0.0001
	_orc_atk_t = maxf(0.0, _orc_atk_t - dt)
	if has_meta("elf_ual"): # orcos y goblins: paso según velocidad, tajos alternos, guardia, golpe recibido
		load("res://scripts/game/elf_motion.gd").drive(self, anim_player, o, sp, dt, edge, attacking, hold_k, civ_role == "arq")
		return
	_play_orc(orc_anim_for(sp > 0.4, attacking), sp)


## Starts an attack (ORC_ATTACK_T s) when mobs.gd's `atk` cooldown jumps back up, goblin_ai.gd's swing
## `sw` jumps up (civ kinds), or the co-op pose rises to 1.
func _attack_edge(o: Dictionary) -> void:
	var atk := float(o.get("atk", 0.0))
	var pose := int(o.get("pose", 0))
	var sw := float(o.get("sw", 0.0))
	if atk > _orc_last_atk + 0.2 or sw > _orc_last_sw + 0.2 or (pose == 1 and _orc_last_pose != 1):
		_orc_atk_t = ORC_ATTACK_T
	_orc_last_atk = atk
	_orc_last_sw = sw
	_orc_last_pose = pose


func _play_orc(nm: String, sp: float) -> void:
	if anim_player == null or not anim_player.has_animation(nm):
		return
	if hold_k >= 0 and nm != "Attack" and anim_player.has_animation("Attack"):
		# guard / wind-up (npc_ai.gd): the Attack clip held at a raised-sword moment
		if orc_anim != "Hold":
			anim_player.play("Attack", 0.15)
		anim_player.seek(anim_player.get_animation("Attack").length * hold_k, true)
		anim_player.speed_scale = 0.0
		orc_anim = "Hold"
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
					if prefix == "oso" and sc.albedo_texture != null:
						sc.albedo_color = Color(0.92, 0.76, 0.6) # pelaje miel cálido (anime) sobre la textura horneada
					inst.set_surface_override_material(s, sc)
					mats.append(sc)
			continue
		var m: Material = inst.get_active_material(0)
		if m is StandardMaterial3D:
			var c := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			# the fur colour lives in COLOR_0 (mundo.html wildlifeMesh); Godot's glTF import leaves it off,
			# which drew the boar plain white. Values are linear, like three's vertexColors.
			if (prefix == "lobo" or prefix == "jabali") and inst.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
				c.vertex_color_use_as_albedo = true
			inst.material_override = c
			mats.append(c)
	return true


## Ojos anime sobre los ojos pintados del GLB (WILD_EYES): globo grande brillante y punto de brillo blanco.
## No van a `mats` (el destello del golpe no los toca) y no cambian los pivotes.
func _wild_eyes() -> void:
	if not WILD_EYES.has(prefix) or head == null:
		return
	var E: Array = WILD_EYES[prefix]
	var MM = load("res://scripts/game/mob_models.gd")
	var r: float = E[2]
	var iris := StandardMaterial3D.new()
	iris.albedo_color = E[3]
	iris.roughness = 0.2
	iris.emission_enabled = true
	iris.emission = (E[3] as Color).lightened(0.3)
	iris.emission_energy_multiplier = 0.35
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2
	ball.radial_segments = 12
	ball.rings = 6
	var dot := SphereMesh.new()
	dot.radius = r * 0.32
	dot.height = r * 0.64
	dot.radial_segments = 6
	dot.rings = 3
	for s in [-1.0, 1.0]:
		var c: Vector3 = E[0]
		var n: Vector3 = (E[1] as Vector3).normalized()
		c.x *= s
		n.x *= s
		var g := Node3D.new()
		g.name = "AnimeEye" + ("L" if s < 0 else "R")
		g.transform = Transform3D(Basis.looking_at(-n, Vector3.UP), c + n * r * 0.25)
		head.add_child(g)
		var b := MeshInstance3D.new()
		b.mesh = ball
		b.material_override = iris
		b.scale = Vector3(1, 1.1, 0.5)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(b)
		var gl := MeshInstance3D.new()
		gl.name = "EyeGlint"
		gl.mesh = dot
		gl.material_override = MM.glint_mat()
		gl.position = Vector3(-s * r * 0.25, r * 0.4, r * 0.42)
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(gl)


## Estilo anime del wyvern: el conversor toon no lleva la textura de emisión, así que las escamas con
## emisión blanca ×4 + textura quedarían blancas del todo. Con el anime activo, cada superficie así pasa
## a un brillo carmesí suave de color liso (las costuras y los ojos rojos siguen brillando).
func _wyvern_anime() -> void:
	var K = load("res://scripts/game/toon_kit.gd")
	if not K.active():
		return
	for mi in wyvern.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for i in inst.mesh.get_surface_count():
			var sm := inst.get_active_material(i) as StandardMaterial3D
			if sm == null or not sm.emission_enabled or sm.emission_texture == null:
				continue
			var c := sm.duplicate() as StandardMaterial3D
			c.emission_texture = null
			c.emission = Color("#5a0a18")
			c.emission_energy_multiplier = 0.5
			inst.set_surface_override_material(i, c)


## mobMesh alfa: five ice cones along the spine (ConeGeometry(.07,.34,5) at (0, 1.1-i*.03, .32-i*.17),
## rotation.x -.5; 0x9ef0ff, emissive 0x35b8e0 ×1.2, roughness .1) and an additive glow (2.2 wide at
## (0,1,.9), 0x8ee8ff, opacity .35). The GLB back sits ~.12 higher than the procedural wolf's, so the
## spines are lifted by that much.
func _alfa_extras() -> void:
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color("#9ef0ff")
	ice.emission_enabled = true
	ice.emission = Color("#45d0ff")
	ice.emission_energy_multiplier = 2.2 # runas de hielo que brillan (jefe)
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
	if kind == "caballo" and get_meta("valley_natural_fauna", false):
		opt = opt.duplicate()
		opt["valley_natural_fauna"] = true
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
	set_meta("retrim", true) # new parts: main.gd _trim_shadows runs on them again (shadow / detail distance)


## Per frame: the body animation, then the smarter-NPC overlay (guard, wind-up, dodge, horn, sleep, cut parts).
func anim(o: Dictionary, sp: float, t: float, dt: float) -> void:
	if has_meta("dragon_glb"):
		if kind.ends_with("_colina"):
			_horn(int(o.get("af", 0)), dt)
		get_meta("dragon_glb").get("rig", DragonRig).animate(self, o, sp, dt)
		if String(o.get("hrides", "")) != "": # a caballo
			load("res://scripts/game/horse_rider_visual.gd").pose(self, o, dt)
		if kind.ends_with("_colina") and (int(o.get("af", 0)) & (1 << 21) or has_meta("calm_st")): # cabeceo del capitán (calm_pose.gd)
			load("res://scripts/game/calm_pose.gd").apply(self, o, dt)
		return
	var af: int = int(o.get("af", 0))
	hold_k = 0.32 if (af & 2) else (0.15 if (af & 1) else -1.0)
	if af & MeleePose.AF_MELEE: # swordsman (duel_ai.gd): hold point per state, the Attack clip on the release
		hold_k = MeleePose.hold_for(af)
		if (af & MeleePose.AF_REL) and not (_ml_af & MeleePose.AF_REL):
			_orc_atk_t = ORC_ATTACK_T
	_ml_af = af
	if String(o.get("wrides", "")) != "": # montado: el rig no ve el golpe (wolf_rider_visual.gd)
		hold_k = -1.0
		_anim_body(load("res://scripts/game/wolf_rider_visual.gd").calm(self, o), sp, t, dt)
		af = 0
	else:
		_anim_body(o, sp, t, dt)
	if has_meta("spider_glb") and get_meta("spider_glb").dead:
		return
	if int(o.get("af", 0)) & (1 << 20 | 1 << 21) or has_meta("calm_st"): # neutrales tranquilos: arma envainada y cabeceo (calm_pose.gd)
		load("res://scripts/game/calm_pose.gd").apply(self, o, dt)
	_npc_pose(o, af, dt)
	if String(o.get("hrides", "")) != "": # piernas a horcajadas y cuerpo inclinado al montar
		load("res://scripts/game/horse_rider_visual.gd").pose(self, o, dt)
	if not has_meta("skin"): # pelaje del individuo (creature_profiles.gd)
		WildLooks.apply_skin(self, o)
		if has_meta("valley_boar_tusks"): # el pelaje no tiñe el marfil
			get_meta("valley_boar_tusks").material_overlay = null
	WildLooks.pose_fx(self, o, t, dt) # agazapado, enterrado, colgado, encima de su presa, despedido, salto
	if String(o.get("wrides", "")) != "": # jinete de lobo (wolf_rider_visual.gd)
		load("res://scripts/game/wolf_rider_visual.gd").seat_rider(self, o, dt)
	if String(o.get("rides", "")) != "": # dwarf rider on an armoured boar (boar_visual.gd)
		load("res://scripts/game/boar_visual.gd").seat_rider(self, o, dt)
	if has_meta("wraith_glb"):
		ShadowRig.after_anim(self, o, dt)
	elif String(o.get("kind", "")) in ["jinete_espectral", "heraldo_sombra"]: # spectral riders (shadow_rider_visual.gd)
		load("res://scripts/game/shadow_rider_visual.gd").after_anim(self, o, dt)


func _npc_pose(o: Dictionary, af: int, dt: float) -> void:
	# lying asleep (knocked out / dragged), leaning back on a dodge, forward while dragging someone
	var sleep := (af & 32) != 0
	var tz := 1.45 if sleep else 0.0
	var tx := -0.3 if (af & 16) else (0.25 if (af & 64) else 0.0)
	if rig and not sleep: # hit reaction on the glTF humanoids: a short stagger back with the flash
		tx -= 0.14 * minf(1.0, float(o.get("flash", 0.0)) * 3.0)
	rotation.z = JS.lerp_js(rotation.z, tz, minf(1.0, dt * 8.0))
	if (af & MeleePose.AF_MELEE) and not sleep: # the swordsman leans into the blow, back in the wind-up
		tx += float(MeleePose.target(af).get("lean", 0.0)) * 0.6
	var lp := 0 if sleep else int(o.get("lpose", 0)) # npc_life.gd: 1 agachado (beber, comer, faenas, vigilar), 2 sentado
	if lp == 1:
		tx += 0.55
	elif lp == 2:
		tx -= 0.1
	rotation.x = JS.lerp_js(rotation.x, tx, minf(1.0, dt * 10.0))
	if absf(rotation.z) > 0.05:
		position.y += 0.3 * sin(absf(rotation.z)) * scale.y
	if lp != 0:
		position.y -= (0.3 if lp == 1 else 0.42) * scale.y
		if lp == 2 and not rig:
			for lg in legs:
				(lg as Node3D).rotation.x = -1.35 # piernas hacia delante: sentado en el suelo
	var ex: Dictionary = get_meta("mm_extra", {})
	var duelist: bool = not rig and ex.has("aR") and (ex.has("role") or Ref.mob(kind).has("gob") or kind == "orco" or kind == "orco_jefe" or kind == "caballero_espectral")
	if duelist and not sleep and MeleePose.apply(ex, torso, af, dt): # wind-up / release / feint / guard / stagger (melee_pose.gd)
		if (ex.get("aL") is Node3D) and (af & 8):
			(ex.aL as Node3D).rotation.x = JS.lerp_js((ex.aL as Node3D).rotation.x, -2.3, 0.4)
	elif duelist:
		var aR: Node3D = ex.aR
		var aL: Node3D = ex.get("aL")
		if af & 2: # wind-up: sword raised high
			aR.rotation.x = JS.lerp_js(aR.rotation.x, -2.7, 0.35)
		elif af & 1: # guard: blade across the body
			aR.rotation.x = JS.lerp_js(aR.rotation.x, -1.25, 0.35)
			aR.rotation.z = JS.lerp_js(aR.rotation.z, 0.55, 0.35)
			if aL:
				aL.rotation.x = JS.lerp_js(aL.rotation.x, -1.0, 0.3)
		elif not o.get("aim", false): # an aiming archer keeps its draw arm (bow pose above)
			aR.rotation.z = JS.lerp_js(aR.rotation.z, 0.0, 0.3)
		if aL and (af & 8): # horn to the mouth
			aL.rotation.x = JS.lerp_js(aL.rotation.x, -2.3, 0.4)
	_horn(int(o.get("af", 0)), dt) # montado también (arriba af se anula)
	_cut_parts(int(o.get("parts", 0)), ex)


## Cuerno de guerra de su raza en la boca mientras toca (war_horn.gd, war_horn_pose.gd).
func _horn(af: int, dt: float) -> void:
	var race: String = load("res://scripts/sim/npc_ai.gd").faction(kind) # los goblins visten el kit orco (civ_race)
	horn_prop = HornPose.update(self, race, (af & 8) != 0, dt)
	if horn_prop != null:
		if not has_meta("horn_hides"): # la mano del escudo y del arco es la del cuerno (cada modelo los llama a su modo)
			set_meta("horn_hides", find_children("*", "Node3D", true, false).filter(func(n):
				var nm := String(n.name)
				return nm == "Bow" or nm.containsn("shield")))
		for n in get_meta("horn_hides"):
			if is_instance_valid(n):
				(n as Node3D).visible = (af & 8) == 0



## Severed parts (dismember.gd): procedural bodies hide the arm / head nodes, rigs collapse the bones.
func _cut_parts(parts: int, ex: Dictionary) -> void:
	if parts == _parts_shown:
		return
	_parts_shown = parts
	for kv in [["aL", 1], ["aR", 2], ["head", 4]]:
		var n = ex.get(kv[0])
		if n is Node3D:
			(n as Node3D).visible = (parts & int(kv[1])) == 0
	if skel_ref == null and parts != 0: # rigs propios (orco, enano): su esqueleto
		var own := find_child("Skeleton3D", true, false) as Skeleton3D
		if own != null and own.find_bone("Head") >= 0:
			skel_ref = own
	if skel_ref != null:
		if limb_hider == null:
			limb_hider = load("res://scripts/game/limb_hider.gd").new()
			limb_hider.name = "LimbHider"
			skel_ref.add_child(limb_hider)
		var ids := PackedInt32Array()
		for bit in RIG_BONES:
			if parts & int(bit):
				for bn in RIG_BONES[bit]:
					var bi := skel_ref.find_bone(bn)
					if bi >= 0:
						ids.append(bi)
		limb_hider.bones = ids


## Port of animLegs(o,sp,t,dt). `o` is the sim entity dictionary.
func _anim_body(o: Dictionary, sp: float, t: float, dt: float) -> void:
	if kind == "corcel_sombrio" and has_meta("mm_extra"): # shadow steed (shadow_rider_visual.gd): heavy gait, rearing
		load("res://scripts/game/shadow_rider_visual.gd").animate_steed(self, o, sp, t, dt)
		return
	if kind == "jabali_acorazado" and has_meta("mm_extra"): # armoured war boar (boar_visual.gd): IK gait
		load("res://scripts/game/boar_visual.gd").animate(self, o, sp, t, dt)
		return
	if kind == "caballo" and has_meta("mm_extra"): # Oathless horse (oath_horse.gd): its own skeleton and gait
		load("res://scripts/game/oath_horse.gd").animate(self, o, sp, t, dt)
		return
	if has_meta("spider_glb"):
		SpiderRig.animate(self, o, sp, dt)
		return
	if has_meta("orc_glb"):
		OrcRig.animate(self, o, sp, dt, int(o.get("af", 0)))
		return
	if has_meta("dwarf_glb"):
		DwarfRig.animate(self, o, sp, dt, int(o.get("af", 0)))
		return
	if has_meta("elf_glb"):
		ElfRig.animate(self, o, sp, dt, int(o.get("af", 0)))
		return
	if has_meta("wraith_glb"):
		ShadowRig.animate(self, o, sp, dt, int(o.get("af", 0)))
		return
	if kind == "lobo_corrupto" and has_meta("wolf_glb"):
		CorruptWolfRig.animate(self, o, sp, t, dt)
		return
	if has_meta("wolf_glb"): # lobo nuevo: clips horneados según velocidad, giro, mordisco, golpe y aullido
		WolfRig.animate(self, o, sp, t, dt)
		if body:
			body.rotation.x = JS.lerp_js(body.rotation.x, 0.22 if int(o.get("pose", 0)) == 1 else 0.0, 0.2)
		return
	if wyvern:
		wyvern.anim_boss(o, sp, dt)
		return
	if rig:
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
			if civ_race != "": # civBody also changes at lvl 30 (heavy warriors)
				gob_change = gob_change or ((int(opt.get("lvl", 1)) >= 30) != (int(want.lvl) >= 30))
			if gob_change or (kind == "golem" and str(opt.get("col", "")) != want.col):
				_build_placeholder({"_opt": want})
		var ex: Dictionary = get_meta("mm_extra", {})
		var wob: float = float(o.get("wob", 0.0))
		var pose: int = int(o.get("pose", 0))
		var do_legs := true
		if ex.has("cl"):
			(ex.cl as StandardMaterial3D).emission_energy_multiplier = 0.8 + float(o.get("flash", 0.0)) * 8
		if (mob.has("gob") or ex.has("role")) and ex.has("aR"):
			var sw: float = float(o.get("sw", 0.0))
			var role: String = mob.get("gob", ex.get("role", ""))
			if ex.has("role"): # civBody: same clip names as the glTF humanoids (tests, tools)
				_attack_edge(o)
				civ_anim = orc_anim_for(sp > 0.4, _orc_atk_t > 0 or sw > 0 or (role == "arq" and bool(o.get("aim", false))))
				_orc_atk_t = maxf(0.0, _orc_atk_t - dt)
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
			if str(ex.get("race", "")) == "enano":
				_dwarf_gait(o, ex, sp, sw, t, wob, dt)
			var fl := minf(1.0, float(o.get("flash", 0.0)) * 3.0)
			if fl > 0.0: # hit reaction: the upper body snaps back, head whips
				torso.rotation.x -= 0.3 * fl
				head.rotation.x -= 0.25 * fl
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
		elif kind == "wyvern" or kind == "dragon_negro":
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
			if civ_race == "enano" and civ_ph != INF: # distance-driven, in step with _dwarf_gait's torso
				ph = civ_ph
			var amp := minf(0.9, sp * 0.15)
			for i in legs.size():
				legs[i].rotation.x = sin(ph + (PI if (i == 1 or i == 2) else 0.0)) * amp
			if tail:
				tail.rotation.y = sin(t * 8 + wob) * 0.4
		return
	if kind=="ciervo" and bool(get_meta("valley_natural_fauna",false)) and not OS.get_cmdline_user_args().has("--locomocion-fauna-base") and int(o.get("pose",0))==0:
		preload("res://scripts/game/valley_deer_stride.gd").animate(self,o,sp,t,dt)
		return
	var idle: float = t + o.wob
	var strd := JS.smooth(0.15, 5, sp)
	var gallop := JS.smooth(4, 8, sp) if wolf else 0.0
	var step_ := minf(0.88 if wolf else 0.67, sp * (0.14 if wolf else 0.112))
	if stride < 0:
		stride = o.wob
	var rate := minf(18.0 if wolf else 16.0, (4.7 if wolf else 4.2) + sp * 0.98)
	if bear: # the big bear (wild_kinds.gd): cadence from leg length × scale so the feet do not slide
		var g: Vector2 = WildLooks.bear_gait(sp, absf(scale.x))
		step_ = g.x
		rate = g.y
	stride = fmod(stride + dt * rate, TAU)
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
	WildLooks.after_anim(self, o, sp, t, dt)


## Hit flash: emissive = col * flash * 4 (animEnt)
## Performance: main.gd calls this every frame for every creature, and every shader-parameter / emission write
## re-uploads the material. Once a call with f = 0 finds nothing left to change, later f = 0 calls return at once
## until a flash (f > 0) or a new material (mats.size() changes).
var _flash_clear_n := -1 # mats.size() when an f = 0 pass last changed nothing; -1 = not settled


func set_flash(f: float, col: String) -> void:
	if wyvern:
		wyvern.hit_flash(f, col)
		return
	if has_meta("dragon_glb"):
		DragonRig.set_flash(get_meta("dragon_glb"), f, col)
		return
	if f <= 0 and _flash_clear_n == mats.size():
		return
	var changed := false
	for m in mats:
		if m is ShaderMaterial:
			var shm := m as ShaderMaterial
			if f > 0:
				shm.set_shader_parameter("flash", Color(col) * f * 4.0)
			elif shm.get_shader_parameter("flash") != Color.BLACK:
				shm.set_shader_parameter("flash", Color.BLACK)
				changed = true
			continue
		var sm := m as StandardMaterial3D
		if f > 0:
			if not sm.has_meta("em0"): # glTF materials with their own glow (elf skin, dark-elf eyes)
				sm.set_meta("em0", [sm.emission_enabled, sm.emission, sm.emission_energy_multiplier])
			sm.emission_enabled = true
			sm.emission = Color(col) * f * 4.0
			sm.emission_energy_multiplier = 1.0
		elif sm.has_meta("em0"):
			var e0: Array = sm.get_meta("em0")
			sm.emission_enabled = e0[0]
			sm.emission = e0[1]
			sm.emission_energy_multiplier = e0[2]
			sm.remove_meta("em0")
			changed = true
		elif sm.emission_enabled:
			sm.emission_enabled = false
			changed = true
	_flash_clear_n = mats.size() if f <= 0 and not changed else -1


## Airborne pose used while ridden and jumping: legs i<2 at .6, others -.6
func air_pose() -> void:
	for i in legs.size():
		legs[i].rotation.x = 0.6 if i < 2 else -0.6



## Dwarf gait over civBody's: barely leaning, a stocky waddle (roll over the stance leg, bob), head kept
## level, idle breathing, and a wind-up lean back before the chop. Not in the reference.
func _dwarf_gait(o: Dictionary, ex: Dictionary, sp: float, sw: float, t: float, wob: float, dt := 0.0) -> void:
	if not has_meta("torso_y0"):
		set_meta("torso_y0", torso.position.y)
		set_meta("hip_h", maxf(0.25, (legs[0] as Node3D).position.y) if legs.size() > 0 else 0.5)
	var y0: float = get_meta("torso_y0")
	if civ_ph == INF:
		civ_ph = t * (14.0 if sp > 3 else 7.0) + wob
	elif sp > 0.05: # stance foot speed hip_h·amp·rate = ground speed
		var hip: float = float(get_meta("hip_h")) * absf(scale.y)
		civ_ph = fmod(civ_ph + dt * sp / (maxf(0.05, hip) * clampf(sp * 0.15, 0.3, 0.9)), TAU * 1000.0)
	var ph := civ_ph
	var mv := minf(1.0, sp * 0.3)
	var br := sin(t * 2.2 + wob)
	var lean := 0.08 + 0.06 * mv
	if sw > 0.55:
		lean = -0.12 # wind-up: weight back, weapon high
	elif sw > 0:
		lean = 0.42 # the chop: whole body into it
	torso.rotation.x = lean
	torso.rotation.z = sin(ph) * 0.1 * mv
	torso.rotation.y = -sin(ph) * 0.12 * mv
	torso.position.y = y0 + absf(sin(ph)) * 0.04 * mv + 0.008 * br * (1.0 - mv)
	var b := 1.0 + 0.015 * br * (1.0 - mv)
	torso.scale = Vector3(b, 1.0 + 0.01 * br * (1.0 - mv), b)
	head.rotation.x = -(lean - 0.05) * 0.6
	head.rotation.z = -torso.rotation.z * 0.8
	for i in legs.size(): # short legs: quicker, stompier steps, feet lifted
		var lg: Node3D = legs[i]
		lg.rotation.z = (0.06 if i == 0 else -0.06) * mv
