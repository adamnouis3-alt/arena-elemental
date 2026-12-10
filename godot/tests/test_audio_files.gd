## Audio de ElevenLabs (scripts/audio/elevenlabs_files.gd, samples.gd, music.gd): cada archivo registrado existe y
## carga, cada nombre tiene ajustes de nivel (o es un sonido sintetizado que sustituye), los ambientes van en bucle,
## y la música cambia de modo con margen: menú → exploración con silencio, combate solo con peligro seguido, mínimo
## de combate, rotación sin repetir y pistas soltadas al apagarse. Sin pantalla nada suena: se comprueba la lógica.
extends RefCounted

const Sfx := preload("res://scripts/audio/sfx.gd")
const Samples := preload("res://scripts/audio/samples.gd")
const Recipes := preload("res://scripts/audio/recipes.gd")
const Music := preload("res://scripts/audio/music.gd")

const DT := 1.0 / 30.0


func run(h) -> void:
	_files(h)
	_music_rules(h)
	_music_deck(h)
	h.finished = true


func _files(h) -> void:
	var gen: Dictionary = Samples.generated()
	h.ok(gen.size() >= 100, "hay audio generado registrado (%d nombres)" % gen.size())
	var unknown := []
	for name in gen:
		if not Recipes.SOUNDS.has(name) and not Sfx.FILE_ONLY.has(name):
			unknown.append(name)
	h.ok(unknown.is_empty(), "cada archivo sustituye un sonido conocido o está en FILE_ONLY " + str(unknown))
	var missing := []
	var no_cfg := []
	var short := []
	for name in gen:
		if not Recipes.SOUNDS.has(name) and not Sfx.LEVELS.has(name) and not name.begins_with("amb_"):
			no_cfg.append(name)
		for path in gen[name]:
			if not ResourceLoader.exists(path):
				missing.append(path)
				continue
			var st = load(path)
			if st == null or (st as AudioStream).get_length() < 0.03:
				short.append(path)
	h.ok(missing.is_empty(), "todos los archivos existen " + str(missing.slice(0, 5)))
	h.ok(short.is_empty(), "todos cargan y duran algo " + str(short.slice(0, 5)))
	h.ok(no_cfg.is_empty(), "cada sonido nuevo tiene nivel en sfx.gd LEVELS " + str(no_cfg))
	var all: Dictionary = Samples.load_all()
	for k in Samples.LOOPS:
		if all.has(k):
			h.ok(bool(all[k][0].loop), "ambiente en bucle: " + k)
	for k in ["ui_click", "swing_slash", "parry", "step_grass", "cast_fuego", "wolf_howl", "crit", "draw_weapon"]:
		h.ok(gen.has(k), "generado: " + k)
	for m in ["menu", "explore", "combat"]:
		h.eq(Music.tracks(m).size(), (Music.TRACKS[m] as Array).size(), "pistas de " + m)
	h.ok(Music.tracks("explore").size() >= 3 and Music.tracks("combat").size() >= 2, "3+ de exploración y 2+ de combate")
	for path in Music.tracks("explore") + Music.tracks("menu") + Music.tracks("combat"):
		var st = load(path)
		h.ok(st is AudioStreamOggVorbis and st.get_length() > 90.0, "pista OGG larga (streaming): " + path.get_file())


func _music_rules(h) -> void:
	h.eq(Music.next_mode(true, 5.0, 5.0, true, 0.0, false), "menu", "el menú manda")
	h.eq(Music.next_mode(false, 0.0, 0.0, false, 0.0, false), "explore", "calma → exploración")
	h.eq(Music.next_mode(false, Music.HOLD, 0.5, false, 0.0, false), "explore", "un vistazo no cambia la música")
	h.eq(Music.next_mode(false, Music.HOLD, Music.ENTER_T, false, 0.0, false), "combat", "peligro seguido → combate")
	h.eq(Music.next_mode(false, 0.0, 0.0, true, 3.0, false), "combat", "el combate dura un mínimo")
	h.eq(Music.next_mode(false, 0.0, 0.0, true, Music.MIN_COMBAT + 1.0, false), "explore", "sin peligro y pasado el mínimo → calma")
	h.eq(Music.next_mode(false, Music.HOLD, Music.ENTER_T, false, 0.0, true), "explore", "muerto: sin combate")
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var list := ["a", "b", "c"]
	var ok := true
	var prev := "a"
	for i in 50:
		var p := Music.pick(list, prev, r)
		ok = ok and p != prev
		prev = p
	h.ok(ok, "la rotación no repite la pista anterior")


func _music_deck(h) -> void:
	var tree: SceneTree = h.tree
	var n = Sfx.new()
	tree.root.add_child(n)
	var m = n.music
	n.menu = true
	m.tick(DT)
	h.eq(m.mode, "menu", "menú: tema del menú")
	h.ok(String(m.track).ends_with("menu_beyond_reality.ogg"), "suena Beyond Reality")
	n.menu = false
	m.tick(DT)
	h.eq(m.mode, "explore", "al entrar: exploración")
	h.ok(m.gap_t > 0.0 and m.track == "", "primero un silencio tras el menú")
	for i in int(Music.GAP_AFTER_MENU / DT) + 3:
		m.tick(DT)
	h.ok(String(m.track).contains("/exploration/"), "luego una pista de exploración")
	for i in int(Music.FADE_MENU_OUT / DT) + 5:
		m.tick(DT)
	var held := 0
	for p in m.deck:
		if p.stream != null:
			held += 1
	h.eq(held, 1, "la pista del menú se soltó (solo una en memoria)")
	# peligro: no entra al primer vistazo; sí tras ENTER_T
	m.danger_t = Music.HOLD
	m.seen_t = 0.5
	m.tick(DT)
	h.eq(m.mode, "explore", "vistazo corto: sigue la exploración")
	m.seen_t = Music.ENTER_T
	m.tick(DT)
	h.eq(m.mode, "combat", "combate tras peligro seguido")
	h.ok(String(m.track).contains("/combat/"), "pista de combate")
	m.danger_t = 0.0
	m.seen_t = 0.0
	for i in int(5.0 / DT):
		m.tick(DT)
	h.eq(m.mode, "combat", "no sale antes del mínimo")
	for i in int(Music.MIN_COMBAT / DT):
		m.tick(DT)
		if m.mode != "combat":
			break
	h.eq(m.mode, "explore", "vuelve a la exploración")
	h.ok(m.gap_t > 0.0, "con un respiro antes de la siguiente pista")
	m.stop_all()
	h.eq(m.mode, "", "stop_all lo para todo")
	n.queue_free()
