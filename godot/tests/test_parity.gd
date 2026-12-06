## Parity against the original JavaScript: data/parity_fixtures.json is produced by
## tools/extract_reference.mjs, which runs the reference's own code (terrain, mulberry32, mob stat
## formulas, player formulas) under node. These tests compare the GDScript ports with those values.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const PlayerState := preload("res://scripts/sim/player_state.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Pets := preload("res://scripts/sim/pets.gd")

const TOL := 1e-9


## wild_kinds.gd cambia a propósito estos valores (oso más grande y duro, dragón con más vida); la paridad
## de la fórmula nivel × rareza se comprueba con los de la referencia.
const REF_BASE := {"oso": {"hp": 170, "dmg": 20, "xp": 70}}


func run(h) -> void:
	var fx = JSON.parse_string(FileAccess.get_file_as_string("res://data/parity_fixtures.json"))
	h.ok(typeof(fx) == TYPE_DICTIONARY, "fixtures load")
	# constants
	h.eq(Terrain.S, float(fx.constants.S), "S")
	h.eq(Terrain.PLAZA, float(fx.constants.PLAZA), "PLAZA")
	h.eq(Terrain.PLAZA_Y, float(fx.constants.PLAZA_Y), "PLAZA_Y")
	# noise primitives
	for n in fx.noise:
		var tag := "(%s,%s)" % [n.x, n.y]
		h.eq(Terrain.hash_ij(int(floor(n.x)), int(floor(n.y))), float(n.hash), "hash" + tag)
		h.near(Terrain.vnoise(n.x, n.y), n.vnoise, TOL, "vnoise" + tag)
		h.near(Terrain.fbm(n.x, n.y), n.fbm, TOL, "fbm" + tag)
		h.near(Terrain.fbm(n.x, n.y, 3), n.fbm3, TOL, "fbm3" + tag)
		h.near(Terrain.ridge(n.x, n.y), n.ridge, TOL, "ridge" + tag)
	# terrain samples
	var maxd := 0.0
	for s in fx.terrain:
		var tag := "(%s,%s)" % [s.x, s.z]
		var hh := Terrain.height(s.x, s.z)
		maxd = maxf(maxd, absf(hh - s.H))
		h.near(hh, s.H, TOL, "H" + tag)
		h.near(Terrain.ground(s.x, s.z), s.ground, TOL, "ground" + tag)
		h.eq(Terrain.biome(s.x, s.z), s.biome, "biome" + tag)
		h.near(Terrain.slope_at(s.x, s.z), s.slope, 1e-7, "slope" + tag)
		h.near(Terrain.temp(s.x, s.z), s.temp, TOL, "temp" + tag)
	print("  terrain: %d samples, max |H diff| = %s" % [fx.terrain.size(), str(maxd)])
	# mulberry32
	for seed in fx.mulberry:
		var g := JS.mulberry(int(seed))
		var seq: Array = fx.mulberry[seed]
		for i in seq.size():
			h.eq(int(g.next() * 4294967296.0), int(seq[i]), "mulberry(%s)[%d] as u32" % [seed, i])
	# mob stats (level x rarity)
	var rars: Array = Ref.t("RARS")
	for row in fx.mob_stats:
		var base: Dictionary = Ref.mob(row.kind).duplicate()
		base.merge(REF_BASE.get(row.kind, {}), true) # valores de la referencia antes de wild_kinds.gd
		var s := Mobs.mob_stats(base, int(row.L), rars[int(row.rar)])
		var tag := "%s L%d r%d" % [row.kind, row.L, row.rar]
		h.eq(s.hp, float(row.hp), "mob hp " + tag)
		h.near(s.dm, float(row.dm), TOL, "mob dm " + tag)
		h.eq(s.xpv, float(row.xpv), "mob xpv " + tag)
	# player formulas
	var P := PlayerState.new()
	for lvl in fx.player:
		P.lvl = int(lvl)
		var row: Dictionary = fx.player[lvl]
		h.eq(P.mhp(), float(row.MHP), "MHP lvl " + lvl)
		h.eq(P.mmp(), float(row.MMP), "MMP lvl " + lvl)
		h.eq(P.xp_need(int(lvl)), int(row.xpNeed), "xpNeed lvl " + lvl)
		h.eq(P.max_pets(), int(row.maxPets), "maxPets lvl " + lvl)
		h.near(P.lv_mul(), float(row.lvMul), TOL, "lvMul lvl " + lvl)
	# melee parameters per weapon x normal/potente x level multiplier
	for m in fx.melee:
		var got := Combat.melee_params(m.w, float(m.mu), bool(m.big))
		var tag := "%s big=%s mu=%s" % [m.w, m.big, m.mu]
		for k in ["reach", "arc", "dmg", "push", "lift"]:
			h.near(float(got[k]), float(m[k]), TOL, "melee %s %s" % [k, tag])
	# pet bite damage
	for p in fx.pet_dmg:
		h.near(Pets.pet_damage(p.kind, int(p.lvl), int(p.pb)), float(p.dmg), TOL, "pet dmg %s lvl%d pb%d" % [p.kind, p.lvl, p.pb])
	# taming / mounting thresholds
	var R: Dictionary = fx.tame_rules
	h.eq(Pets.TAME_HP_FRAC, float(R.hp_frac), "tame hp fraction")
	h.eq(Pets.TAME_DIST, float(R.dist), "tame distance")
	h.eq(Pets.MOUNT_DIST, float(R.mount_dist), "mount distance")
	h.eq(Pets.MOUNT_DY, float(R.mount_dy), "mount vertical distance")
	h.eq(Pets.TAME_SCALE, float(R.tame_scale), "tamed scale factor")
	h.eq(Pets.TAME_XP, int(R.tame_xp), "tame XP")
	h.finished = true
