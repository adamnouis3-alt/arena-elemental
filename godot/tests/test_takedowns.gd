## Stealth kills from behind and executions after a combo (takedowns.gd). Headless.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Tk := preload("res://scripts/sim/takedowns.gd")
const BrainsT := preload("res://tests/test_npc_brains.gd")

const DT := 1.0 / 60.0

var spot := Vector2.INF


func run(h) -> void:
	var bt = BrainsT.new()
	spot = bt._flat(70)
	h.ok(spot != Vector2.INF, "found a flat meadow spot")
	if spot == Vector2.INF:
		h.finished = true
		return
	_stealth_rules(h)
	_stealth_kill(h)
	_exec_combo(h)
	_exec_kill(h)
	_no_takedown_on_boss(h)
	_prompt_cost(h)
	Engine.time_scale = 1.0
	h.finished = true


func _world() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.5
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.food = 80.0
	w.P.water = 80.0
	w.P.st = 100.0
	w.P.eq.arma = "espada"
	w.P.hand = "arma"
	return w


## A mob `d` m from the player along +z, facing `face_away` (true: its back to the player).
func _mob(w, kind: String, d: float, face_away: bool) -> Dictionary:
	var x: float = w.P.pos.x
	var z: float = w.P.pos.z + d
	var o: Dictionary = Mobs.mk_mob(w, kind, x, z, null, {"lvl": 5, "rar": 0})
	o.pos = Vector3(x, w.P.pos.y, z)
	o.rot_y = 0.0 if face_away else PI # 0 = facing +z (away from the player behind it)
	o.face = o.rot_y
	o.wt = 1000.0
	o.wmove = false
	o.aws = 0
	w.P.face = 0.0
	w.P.yaw = 0.0
	return o


func _stealth_rules(h) -> void:
	var w = _world()
	var o := _mob(w, "gob_gue", 1.3, true)
	h.ok(Tk.stealth_target(w) == o, "behind an unaware goblin: stealth target")
	o.rot_y = PI
	h.ok(Tk.stealth_target(w) == null, "it faces you: no stealth kill")
	o.rot_y = 0.0
	o.aws = 2
	h.ok(Tk.stealth_target(w) == null, "it is alert: no stealth kill")
	o.aws = 0
	o.pos.z = w.P.pos.z + 3.5
	h.ok(Tk.stealth_target(w) == null, "too far: no stealth kill")
	o.pos.z = w.P.pos.z + 1.3
	o.tame = true
	h.ok(Tk.stealth_target(w) == null, "tame creatures are never taken")


func _stealth_kill(h) -> void:
	var w = _world()
	var o := _mob(w, "gob_gue", 1.3, true)
	var other := _mob(w, "gob_gue", 25.0, true) # far away, should stay calm
	o.aws = 0
	other.aws = 0
	Combat.attack(w, false)
	h.ok(w.P.has_meta("tkd"), "attack click behind it starts the stealth kill")
	h.ok(w.P.atk == null, "no normal swing instead")
	var p0: Vector3 = w.P.pos
	var killed_at := -1
	for i in 90:
		w.sim(DT)
		if killed_at < 0 and float(o.hp) <= 0:
			killed_at = i
		if not w.P.has_meta("tkd"):
			break
	h.ok(float(o.hp) <= 0, "the victim dies")
	h.ok(killed_at >= 20 and killed_at <= 40, "kill lands mid-move (frame %d)" % killed_at)
	h.ok(not w.P.has_meta("tkd"), "the move ends within TK_DUR")
	h.ok(w.P.pos.distance_to(p0) < 0.05, "the player is held in place during it")
	h.ok(int(other.get("aws", 0)) < 2, "a far goblin is not alerted")


func _exec_combo(h) -> void:
	var w = _world()
	h.eq(Tk.combo(w), 0, "no combo at start")
	for i in Tk.EXEC_N - 1:
		Tk.on_hit(w, 1)
	h.eq(Tk.combo(w), Tk.EXEC_N - 1, "combo counts landed blows")
	var o := _mob(w, "orco", 1.6, false)
	o.aws = 2
	h.ok(Tk.exec_target(w) == null, "combo not full yet: no execution")
	Tk.on_hit(w, 1)
	h.ok(Tk.exec_target(w) == o, "combo full: the orc in front can be executed")
	w.T += Tk.COMBO_GAP + 0.5
	h.eq(Tk.combo(w), 0, "the combo fades after COMBO_GAP s without a hit")
	for i in Tk.EXEC_N:
		Tk.on_hit(w, 1)
	w.P.hurt_t = 0.3
	Tk.hurt_check(w)
	h.eq(Tk.combo(w), 0, "being hurt breaks the combo")


func _exec_kill(h) -> void:
	var w = _world()
	var o := _mob(w, "orco", 1.6, false)
	o.aws = 2
	o.angry = 10.0
	for i in Tk.EXEC_N:
		Tk.on_hit(w, 1)
	Combat.attack(w, false)
	h.ok(not w.P.has_meta("tkd"), "a light click with the combo ready is not an execution")
	w.P.atk = null
	Combat.attack(w, true)
	h.ok(w.P.has_meta("tkd") and String(w.P.get_meta("tkd").k) == "ejec", "heavy attack with the combo ready: execution")
	var slowed := false
	for i in 120:
		w.sim(DT)
		if Engine.time_scale < 0.99:
			slowed = true
		if not w.P.has_meta("tkd"):
			break
	h.ok(float(o.hp) <= 0, "the executed orc dies")
	h.ok(slowed, "slow motion during the blow")
	h.ok(is_equal_approx(Engine.time_scale, 1.0), "time scale restored after the execution")
	h.ok(int(o.get("parts", 0)) & Tk.HEAD != 0, "a blade execution takes the head")
	h.eq(Tk.combo(w), 0, "the execution spends the combo")


func _no_takedown_on_boss(h) -> void:
	var w = _world()
	var o := _mob(w, "gob_gue", 1.3, true)
	o.boss = true
	h.ok(Tk.stealth_target(w) == null, "bosses cannot be stealth-killed")
	o.boss = false
	w.P.hand = "baculo"
	h.ok(not Tk.press(w, false), "with the staff a click stays a spell")


func _prompt_cost(h) -> void:
	var w = _world()
	_mob(w, "gob_gue", 1.3, true)
	h.eq(Tk.prompt(w), "[Clic] Asesinato sigiloso", "HUD prompt behind an unaware goblin")
	for i in 60:
		_mob(w, "gob_gue", 30.0 + i, true)
	var t0 := Time.get_ticks_usec()
	for i in 200:
		Tk.prompt(w)
		w.T += 0.01
	var per := float(Time.get_ticks_usec() - t0) / 200.0
	h.ok(per < 200.0, "prompt costs %.0f µs per frame on average (cached)" % per)
