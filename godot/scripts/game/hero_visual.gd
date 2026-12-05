## Player body seen in the scene: mkHero('#a01828') + setGear + setEl + animHero (hero_model.gd, ports of
## mundo.html 583-712, 1818, 1944, 1993-1994). main.gd places this node at P.pos / P.vis_rot (and seats
## it on the mount); this node only builds the body and animates it from P every frame.
extends Node3D

const HeroModel := preload("res://scripts/game/hero_model.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

var model # HeroModel
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var _el := -1


## col: coat colour ("#a01828" for the local hero; co-op remotes use PAL[hashS(id)])
func _init(col: String = "#a01828") -> void:
	model = HeroModel.new()
	add_child(model.build(col))
	legs = [model.leg_l, model.leg_r]
	arms = [model.arm_l, model.arm_r]


## Builds animHero's state object from P like the reference (dead: {hs:0,ground:true,dead:true}).
static func state_of(P) -> Dictionary:
	if P.dead > 0:
		return {"hs": 0.0, "ground": true, "dead": true}
	return {"hs": P.hs, "ground": P.on_ground, "swim": P.swim, "fly": P.fly, "climb": P.climb, "cast": P.cast_t > 0,
		"ride": P.mount.kind if P.mount != null else "", "atk": P.atk, "drawn": P.draw_t > 0,
		"guard": P.grd, "kick": (1.0 - P.kick_t / 0.5) if P.kick_t > 0 else -1.0, "stun": P.stun > 0}


func anim(P, t: float, _dt: float) -> void:
	if P.el != _el:
		_el = P.el
		var Magic = load("res://scripts/data/magic_data.gd")
		model.set_el(Magic.color(Magic.elem(P.el)))
	if P.dead <= 0:
		model.set_gear(P.eq.arma, P.eq.baculo, P.hand)
	model.anim(state_of(P), t)
