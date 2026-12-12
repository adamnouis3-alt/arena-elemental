## Free-run poses (freerun.gd moves; not in the reference) for HeroModel.anim. Optional state keys:
##   fr      "vault" | "climb" | "mantle" with mantle = 0..1 progress (a run-mantle keeps HeroModel's pull-up)
##   leap    bool: long leap over a gap (in the air; vy shapes it like the jump arc)
## move(s, t, c) changes the pose channels in `c` (HeroModel's locals: lL lR aL aR aLz aRz lean by bz twist
## twist_x roll_z arm_zx leg_zx head_r) in place. Crouch walk and sprint lean live in HeroModel's locomotion.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")


static func wants(s: Dictionary) -> bool:
	var fr := String(s.get("fr", "")) if s.get("fr") != null else ""
	if s.has("tkd"): # stealth kill / execution (takedowns.gd)
		return true
	return fr == "vault" or fr == "climb" or (bool(s.get("leap", false)) and not bool(s.get("ground", false)))


static func move(s: Dictionary, t: float, c: Dictionary) -> void:
	var fr := String(s.get("fr", "")) if s.get("fr") != null else ""
	if s.has("tkd"):
		if String(s.tkd) == "sigilo":
			_stealth(float(s.get("tkp", 0.0)), c)
		elif String(s.tkd) == "montar": # getting on a mount (pets.gd)
			_mount(float(s.get("tkp", 0.0)), c)
		elif String(s.tkd) == "desmontar": # and off: the same climb played back
			_mount(1.0 - float(s.get("tkp", 0.0)), c)
		else:
			_execute(float(s.get("tkp", 0.0)), c)
		return
	var k := clampf(float(s.get("mantle", 0.0)) if s.get("mantle") != null else 0.0, 0.0, 1.0)
	if fr == "vault":
		_vault(k, c)
	elif fr == "climb":
		_climb(k, t, c)
	elif bool(s.get("leap", false)) and not bool(s.get("ground", false)):
		_leap(float(s.get("vy", 0.0)) if s.get("vy") != null else 0.0, c)


## Speed vault: plant the left hand on the top, swing the tucked legs over to the side, land running.
static func _vault(k: float, c: Dictionary) -> void:
	var plant := JS.smooth(0.0, 0.3, k)
	var over := JS.smooth(0.15, 0.5, k) * (1.0 - JS.smooth(0.62, 0.95, k))
	var land := JS.smooth(0.6, 1.0, k)
	c.aL = lerpf(-1.25 * plant, -0.35, land)
	c.aLz = 0.3 * over
	c.aR = lerpf(-0.6 - 1.3 * over, -0.45, land)
	c.aRz = -0.55 * over
	c.lL = lerpf(-0.4 - 1.1 * over, -0.55, land)
	c.lR = lerpf(0.2 - 1.25 * over, 0.3, land)
	c.leg_zx = 0.32 * over
	c.lean = lerpf(0.4 + 0.15 * over, 0.22, land)
	c.roll_z = 0.42 * over
	c.twist = 0.4 * over
	c.twist_x = 0.0
	c.arm_zx = 0.0
	c.by = 0.5 + 0.04 * over - 0.06 * land * (1.0 - land) * 4.0
	c.bz = 0.0
	c.head_r = Vector3(0.12 * over, -0.25 * over, 0.0)


## Wall climb: reach up, hand over hand with the knees stepping, then the chest over the top and a step through.
static func _climb(k: float, t: float, c: Dictionary) -> void:
	var reach := JS.smooth(0.0, 0.14, k)
	var cyc := t * 9.0
	var pull := JS.smooth(0.72, 1.0, k)
	var hand := sin(cyc) * 0.35 * reach * (1.0 - pull)
	var knee := sin(cyc) * 0.55 * reach * (1.0 - pull)
	c.aL = lerpf(lerpf(-0.6, -2.7, reach) + hand, -0.55, pull)
	c.aR = lerpf(lerpf(-0.6, -2.7, reach) - hand, -0.55, pull)
	c.aLz = 0.2 * (1.0 - pull)
	c.aRz = -0.2 * (1.0 - pull)
	var step := 1.0 - JS.smooth(0.9, 1.0, k)
	c.lL = lerpf(-0.85 + knee, -1.45, JS.smooth(0.72, 0.86, k)) * step
	c.lR = lerpf(-0.6 - knee, -0.5, pull) * step
	c.lean = 0.1 + 0.6 * JS.smooth(0.72, 0.86, k) - 0.6 * JS.smooth(0.88, 1.0, k)
	c.by = 0.5
	c.bz = 0.0
	c.twist = 0.0
	c.twist_x = 0.0
	c.roll_z = 0.0
	c.arm_zx = 0.0
	c.leg_zx = 0.0
	c.head_r = Vector3(-0.35 * (1.0 - pull), 0.0, 0.0)


## Gap leap: long split stride, front knee driven, arms thrown forward; legs gather as it comes down.
static func _leap(vy: float, c: Dictionary) -> void:
	var dn := clampf(-vy / 8.0, 0.0, 1.0)
	c.lL = lerpf(-1.25, -0.85, dn)
	c.lR = lerpf(0.8, -0.25, dn)
	c.aL = lerpf(0.55, -0.9, dn)
	c.aR = lerpf(-1.7, -1.0, dn)
	c.aLz = 0.15
	c.aRz = -0.15
	c.arm_zx = 0.2 + 0.25 * dn
	c.leg_zx = 0.0
	c.lean = lerpf(0.32, 0.05, dn)
	c.roll_z = 0.0
	c.twist = 0.0
	c.twist_x = 0.0
	c.head_r = Vector3(-0.1 + 0.2 * dn, 0.0, 0.0)


## Stealth kill from behind (takedowns.gd, kill at 0.5): step in, the left hand clamps the mouth, the blade arm
## draws back and drives in under the ribs, holds, then lets the body drop and straightens up.
static func _stealth(k: float, c: Dictionary) -> void:
	var grab := JS.smooth(0.0, 0.22, k)
	var draw := JS.smooth(0.18, 0.4, k) * (1.0 - JS.smooth(0.44, 0.52, k))
	var stab := JS.smooth(0.44, 0.52, k)
	var drop := JS.smooth(0.72, 1.0, k)
	c.aL = lerpf(lerpf(-0.4, -1.75, grab), -0.4, drop)
	c.aLz = lerpf(0.0, -0.35, grab) * (1.0 - drop)
	c.aR = lerpf(-0.4 + 0.9 * draw - 1.55 * stab, -0.45, drop)
	c.aRz = (-0.25 * draw + 0.3 * stab) * (1.0 - drop)
	c.arm_zx = 0.0
	c.lL = lerpf(-0.45 * grab, 0.0, drop)
	c.lR = lerpf(0.35 * grab, 0.0, drop)
	c.leg_zx = 0.12 * grab * (1.0 - drop)
	c.lean = lerpf(0.18 * grab + 0.22 * stab, 0.05, drop)
	c.twist = (0.25 * draw - 0.2 * stab) * (1.0 - drop)
	c.twist_x = 0.0
	c.roll_z = 0.0
	c.by = 0.5 - 0.06 * grab * (1.0 - drop)
	c.bz = 0.0
	c.head_r = Vector3(0.15 * grab * (1.0 - drop), 0.0, 0.0)


## Getting on a mount, k 0..1 (pets.gd mount_tick moves the body up and over): facing the flank, the left foot
## goes up into the stirrup and both hands to the saddle; the right leg pushes off, swings high behind and over
## the croup; then you settle into the riding seat, hands to the reins.
static func _mount(k: float, c: Dictionary) -> void:
	var reach := JS.smooth(0.0, 0.25, k)
	var push := JS.smooth(0.25, 0.45, k)
	var swing := JS.smooth(0.45, 0.8, k)
	var sit := JS.smooth(0.78, 1.0, k)
	c.aL = lerpf(lerpf(-0.4, -1.55, reach), -0.7, sit)
	c.aR = lerpf(lerpf(-0.4, -1.7, reach), -0.7, sit)
	c.aLz = 0.15 * reach * (1.0 - sit)
	c.aRz = -0.15 * reach * (1.0 - sit)
	c.arm_zx = 0.0
	c.lL = lerpf(-1.4 * reach + 0.5 * push, -0.55, sit)
	c.lR = lerpf(0.55 * push * (1.0 - swing) + 1.0 * swing * (1.0 - swing) * 2.0, -0.55, sit)
	c.leg_zx = lerpf(0.75 * swing, 0.35, sit)
	c.lean = lerpf(0.12 * reach + 0.35 * push - 0.1 * swing, 0.08, sit)
	c.twist = 0.0
	c.twist_x = 0.0
	c.roll_z = 0.12 * swing * (1.0 - sit)
	c.by = 0.5
	c.bz = 0.0
	c.head_r = Vector3(0.1 * reach * (1.0 - sit), 0.0, 0.0)


## Execution (takedowns.gd, kill at 0.55, slow motion 0.42..0.72): both hands raise the weapon high over the
## head with the body arched back, a long stride in, a full downward cut with the weight thrown over the front
## knee, a held follow-through low, then recover.
static func _execute(k: float, c: Dictionary) -> void:
	var lift := JS.smooth(0.0, 0.4, k) * (1.0 - JS.smooth(0.46, 0.56, k))
	var cut := JS.smooth(0.46, 0.56, k)
	var rec := JS.smooth(0.8, 1.0, k)
	var hold := cut * (1.0 - rec)
	c.aR = lerpf(-0.5 - 2.4 * lift + 1.5 * hold, -0.45, rec) if k > 0.46 else -0.5 - 2.4 * lift
	c.aL = lerpf(-0.5 - 2.3 * lift + 1.4 * hold, -0.4, rec) if k > 0.46 else -0.5 - 2.3 * lift
	c.aRz = -0.18 * lift
	c.aLz = 0.18 * lift
	c.arm_zx = 0.0
	var stride := JS.smooth(0.3, 0.56, k) * (1.0 - rec)
	c.lL = -0.75 * stride
	c.lR = 0.55 * stride
	c.leg_zx = 0.08 * stride
	c.lean = lerpf(-0.28 * lift + 0.55 * hold, 0.05, rec)
	c.twist = 0.0
	c.twist_x = 0.0
	c.roll_z = 0.0
	c.by = 0.5 - 0.1 * hold
	c.bz = 0.0
	c.head_r = Vector3(-0.25 * lift + 0.2 * hold, 0.0, 0.0)
