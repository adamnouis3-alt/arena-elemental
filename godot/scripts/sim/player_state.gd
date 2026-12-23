## Player state `P` (mundo.html ~713-724) and its derived formulas.
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Magic := preload("res://scripts/data/magic_data.gd")
const Attr := preload("res://scripts/sim/attributes.gd")

var pos := Vector3(0, Terrain.PLAZA_Y, 8)
var vel := Vector3.ZERO
var yaw := PI
var pitch := 0.18
var face := PI
var on_ground := true
var swim := false
var climb := false
var fly := false
var jumps := 0
var coyote := 0.0
var dash_t := 0.0
var dash_cd := 0.0
var hs := 0.0
var hp := 100.0
var mp := 100.0
var st := 100.0
var food := 100.0
var water := 100.0
var el := 0 # índice en magic_data.gd ELEMS (0 = fuego)
var cd := {}
var cast_t := 0.0
var face_t := 0.0
var run := false
var dead := 0.0
var hurt_t := 0.0
var elix_t := 0.0
var gather_cd := 0.0
var spawn = null
var inv := {}
var lvl := 1
var xp := 0
var pets: Array = [] # [{id, kind}]
var bonus := {"hp": 0, "pet": 0, "fly": 0}
var mount = null # {id, kind}
var eq := {"arma": "katana", "baculo": "aprendiz", "armadura": null, "botas": null, "yelmo": null, "hombreras": null, "brazales": null, "guantes": null, "quijotes": null, "grebas": null}
var hand := "arma"
## camera mode: "3p" or "1p" (toggleCam, key V)
var cam := "3p"
var atk = null
var atk_cd := 0.0
var draw_t := 0.0
var combo := 0
var q := {"i": 0, "n": 0, "done": false, "c": null}
var chest := {}
var fus := {}
## Grimorio (grimoire.gd): hechizos sabidos {elemento: [tipos]} y núcleos engarzados {báculo: [elementos]}
var spl := {"fuego": [0]}
var nuc := {"aprendiz": ["fuego"]}
## Envainar (Z, sheath.gd): armed = el arma cuerpo a cuerpo sigue en la mano; sheath = el báculo a la espalda
var armed := false
var sheath := false
var adm :={"god": false, "dm": 1.0, "ml": 0, "rar": -1, "free": false, "noai": false}
var fly_tip := false
var vis_rot := PI # hero.g.rotation.y (smoothed facing)
## Oathless-style duel state (duel.gd; not in the reference)
var grd := false # guard raised
var grd_t := 0.0 # seconds since the guard went up (parry window, then block)
var grd_ok := false # this guard stopped a blow (no whiff penalty)
var grd_prev := false # guard key held on the previous tick (press edge)
var grd_buf := 0.0 # buffered guard press
var grd_lock := 0.0 # lockout after a whiffed parry
var stun := 0.0 # reeling after a guard break: no moving, attacking, guarding or kicking
var rip_t := 0.0 # riposte window after a parry
var kick_t := 0.0 # time left of the current kick
var kick_done := true # the current kick already landed (or missed)
var kick_cd := 0.0
## Chivalry 2 / Oathless melee (melee.gd): hit / parried stagger (no attacks, the guard can come up), feint
## pose timer, type of the blow just parried (a riposte of that type is a counter), the incoming blow's type
## set by its attacker (duel_ai.gd: chambers / counters), buffered attack press, swing counter.
var stg := 0.0
var fnt_t := 0.0
var rip_ty := ""
var inc = null
var mbuf = null
var atk_n := 0
## árbol de habilidades (skills.gd, mundo.html SK): clave -> rango 0..5
var sk := {}
## magia (spells.gd, magic_data.gd): hechizo cargándose {tier, e, t, dur, mp} y escudo activo {e, hp, max, t, tick, hid}
var chan = null
var shield = null
## atributos (attributes.gd): clave -> puntos · clase elegida ("" = sin elegir) · aviso de exceso de carga
var at := {}
var cls := ""
var over := false
## capture.gd: "" free, "ko" knocked out, "drag" being dragged, "jail" in a cell · door forcing progress (s)
var cap := ""
var esc_t := 0.0
## sigilo (npc_ai.gd perception): agachado, más lento y mucho más difícil de ver y oír (Z; N alterna)
var sneak := false
## armas a distancia (projectiles.gd): segundos tensando el arco (-1 = sin tensar) · animación de lanzar
var bow_t := -1.0
var thr_t := 0.0
## movilidad (player_sim.gd, no en la referencia): voltereta tras el esquive en el suelo (s restantes),
## deslizamiento por pendiente fuerte, aterrizaje (s restantes y fuerza 0..1), trepar a un saliente
## ({t, dur, a, b} o null) y la dirección de avance suavizada al correr
var roll_t := 0.0
var slide := false
var land_t := 0.0
var land_k := 0.0
var mantle = null
## carrera libre y teclas (freerun.gd, no en la referencia; nada de esto se guarda): agachado fijado (N o Z en
## modo alternar), Z pulsada el tick anterior, segundos esprintando, salto largo y voltereta al caer en curso,
## velocidad angular del cuerpo al girar (player_sim.gd)
var sneak_lock := false
var crouch_prev := false
var want_yaw := 0.0 # rumbo que pide el jugador
var turn_v := 0.0 # rad/s con que el cuerpo gira hacia donde va
var fr_t := 0.0
var leap_t := 0.0
var fr_roll := 0.0
var fr_tired := false # sprint ran the stamina out: walking until it recovers to Freerun.FR_REST
## Anime Dash (player_sim.gd dash, sustituye a la voltereta del esquive; no se guarda): segundos que quedan,
## dirección (x, z) y si empezó en el aire
var adash_t := 0.0
var adash_dir := Vector2.ZERO
var adash_air := false
## acrobacias aéreas (player_sim.gd jump_press): nombre ("" = ninguna), segundos transcurridos y duración prevista;
## segundos en el aire y ventana tras un dash o un aterrizaje en la que el salto encadena una acrobacia
var trick := ""
var trick_t := 0.0
var trick_dur := 0.0
var air_t := 0.0
var chain_t := 0.0
## Vuelo anime (player_sim.gd _fly_feel; solo aspecto, no cambia las físicas): tiempo volando, altura sobre el suelo,
## frenada 0..1, acrobacia de vuelo en curso y lo que hace falta para decidir la siguiente.
var fly_t := 0.0
var fly_h := 0.0
var fbrk := 0.0
var ftrick := ""
var ftrick_t := 0.0
var ftrick_dur := 0.0
var f_cd := 0.0
var f_next := 0.0
var f_boost := false
var f_hs := 0.0
var f_dir := Vector2.ZERO


## const sk=k=>P.sk[k]|0
func skv(k: String) -> int:
	return int(sk.get(k, 0))


func _init() -> void:
	for k in Magic.TIER_KEYS: # enfriamientos de bola, poderoso, ulti y escudo
		cd[k] = 0.0
	for k in Ref.t("ITEMS"):
		inv[k] = 0


## const MHP=()=>100+(P.lvl-1)*8+P.bonus.hp+sk('vit')*12
func mhp() -> float:
	return 100.0 + (lvl - 1) * 8 + bonus.hp + skv("vit") * 12 + Attr.val(self, "vida") * 10


## MMP=()=>100+(P.lvl-1)*5+sk('men')*10
func mmp() -> float:
	return 100.0 + (lvl - 1) * 5 + skv("men") * 10 + Attr.val(self, "mana") * 8


## Estamina máxima: 100 + atributo resistencia (attributes.gd)
func mst() -> float:
	return 100.0 + Attr.val(self, "res") * 10


## const xpNeed=l=>50+l*l*15
static func xp_need(l: int) -> int:
	return 50 + l * l * 15


## maxPets=()=>Math.min(4,1+Math.floor(P.lvl/5)+P.bonus.pet)
func max_pets() -> int:
	return mini(4, 1 + int(floor(lvl / 5.0)) + int(bonus.pet)) + (1 if cls == "domador" else 0) # domador: una más


## wMul=()=>STF[P.eq.baculo]?STF[P.eq.baculo].mul:1
func w_mul() -> float:
	var stf: Dictionary = Ref.t("STF")
	return float(stf[eq.baculo].mul) if eq.baculo != null and stf.has(eq.baculo) else 1.0


## armorK=()=>Math.min(.75,(armhierro?.3:armcuero?.15:0)+sk('pie')*.04)
func armor_k() -> float:
	var ak: float = 0.3 if eq.armadura == "armhierro" else (0.15 if eq.armadura == "armcuero" else float(Ref.t("EQUIP").get(eq.armadura, {}).get("ak", 0.0)) if eq.armadura != null else 0.0) # "ak": dungeon_data.gd armour
	for sl in ["yelmo", "hombreras", "brazales", "guantes", "quijotes", "grebas", "botas"]: # piezas sueltas (elf_gear.gd PARTS)
		if eq.get(sl) != null:
			ak += float(Ref.t("EQUIP").get(eq[sl], {}).get("ak", 0.0))
	return minf(0.75, ak + skv("pie") * 0.04)


## spdMul=()=>(P.eq.botas?1.15:1)*(1+sk('agi')*.04)
func spd_mul() -> float:
	return (1.15 if eq.botas != null else 1.0) * (1.0 + skv("agi") * 0.04) * Attr.speed_mul(self) * float(get_meta("dng_spd", 1.0)) * float(get_meta("fear_spd", 1.0)) * float(get_meta("wx_spd", 1.0)) # clima (weather_effects.gd), velocidad, asesino, carga, Altar del Viento (dungeon_sim.gd), miedo / mancha oscura (shadow_riders.gd)


## lvMul=()=>1+(P.lvl-1)*.06
func lv_mul() -> float:
	return 1.0 + (lvl - 1) * 0.06


func p_mul() -> float:
	return lv_mul() * w_mul() * (1.0 + skv("arc") * 0.07)


## heldW=()=>P.eq.arma&&WPN[P.eq.arma]?P.eq.arma:'puno'
func held_w() -> String:
	return eq.arma if eq.arma != null and Ref.t("WPN").has(eq.arma) else "puno"
