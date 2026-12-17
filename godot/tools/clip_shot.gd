## Tiras de fotogramas del héroe anime con las animaciones de UAL 2 (catana_clips.gd), para revisarlas a ojo
## (no es un test). Monta solo el héroe, una luz y una cámara; simula a 30 fps cada caso (ataques, guardia, salto,
## caída y deslizarse) y guarda una tira PNG por caso.
## Uso (desde godot/, con ventana: hace falta GPU):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://tools/clip_shot.gd -- out=C:/ruta [clips=off]
extends SceneTree

const HeroModel := preload("res://scripts/game/hero_model.gd")
var out := "user://clip_shots"
var hm
var cam: Camera3D
var _lado := false # cam=lado: vista de perfil
var _solo := [] # solo=embestida,salto: solo esos casos
var _pj := "catana" # pj=heroe|catana: personaje (hero_vrm.gd CHARS)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a == "cam=lado":
			_lado = true
		elif a.begins_with("solo="):
			_solo = Array(a.substr(5).split(","))
		elif a.begins_with("pj="):
			_pj = a.substr(3)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(420, 520)
	load("res://scripts/game/toon_kit.gd")._active = true # estilo anime: monta el VRM
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.53, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	root.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	cam.position = Vector3(4.0, 1.2, 0.0) if _lado else Vector3(2.4, 1.35, 3.1)
	cam.look_at_from_position(cam.position, Vector3(0, 0.85, 0))
	hm = HeroModel.new()
	root.add_child(hm.build("#a01828"))
	hm.vrm_char = _pj
	hm.set_gear("katana", null, "arma") # como en el juego: el arma existe antes de que se monte el VRM
	_run.call_deferred()


func _atk(st: String, side: float, big: bool, t: float) -> Dictionary:
	var wu := 0.40 * 1.2 * 0.96 * (1.4 if big else 1.0)
	var rl := 0.23 * 1.5 * 0.96
	var rc := 0.32 * 1.15 * 0.96
	return {"w": "katana", "t": t, "wu": wu, "rl": rl, "rc": rc, "side": side, "st": st, "big": big, "p": t / (wu + rl + rc)}


func _run() -> void:
	var casos := [
		["tajo_a", true, 1.2, func(t): return {"hs": 0.0, "ground": true, "v2": true, "atk": _atk("", 1, false, t)}],
		["tajo_b", true, 1.2, func(t): return {"hs": 0.0, "ground": true, "v2": true, "atk": _atk("", -1, false, t)}],
		["tajo_c", true, 1.4, func(t): return {"hs": 0.0, "ground": true, "v2": true, "atk": _atk("ov", 1, true, t)}],
		["embestida", true, 1.2, func(t): return {"hs": 0.0, "ground": true, "v2": true, "atk": _atk("pk", 1, false, t)}],
		["bloqueo", true, 1.0, func(t): return {"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": t}],
		["salto", false, 1.6, func(t): return {"hs": 0.0, "ground": t < 0.1 or t > 0.95, "v2": true, "vy": 6.0 - 12.0 * (t - 0.1)}],
		["deslizar", false, 2.0, func(t): return {"hs": 6.0, "ground": true, "v2": true, "slide": t > 0.1 and t < 1.5}],
		# personaje completo (pj=catana): reposo, andar, correr, agacharse, guardia sin arma, desenvainar y envainar
		["reposo_envainada", true, 2.0, func(t): return {"hs": 0.0, "ground": true, "v2": true}],
		["reposo_con", true, 2.0, func(t): return {"hs": 0.0, "ground": true, "v2": true, "drawn": true}],
		["caminar", true, 1.1, func(t): return {"hs": 2.5, "ground": true, "v2": true}],
		["correr", true, 0.6, func(t): return {"hs": 7.0, "ground": true, "v2": true}],
		["correr_con", true, 0.6, func(t): return {"hs": 7.0, "ground": true, "v2": true, "drawn": true}],
		["agacharse", false, 1.4, func(t): return {"hs": 0.0, "ground": true, "v2": true, "sneak": true}],
		["guardia_sin", false, 1.2, func(t): return {"hs": 0.0, "ground": true, "v2": true, "guard": true, "grd_t": t}],
		["desenvainar", true, 1.0, func(t): return {"hs": 0.0, "ground": true, "v2": true, "drawn": true, "sheath_k": minf(t / 0.35, 1.0), "sheath_out": true} if t < 0.35 else {"hs": 0.0, "ground": true, "v2": true, "drawn": true}],
		["envainar", true, 1.2, func(t): return {"hs": 0.0, "ground": true, "v2": true, "sheath_k": minf(t / 0.35, 1.0), "sheath_out": false} if t < 0.35 else {"hs": 0.0, "ground": true, "v2": true}],
	]
	for c in casos:
		if _solo.is_empty() or _solo.has(c[0]):
			await _caso(c[0] + ("_lado" if _lado else ""), c[1], c[2], c[3])
	quit()


func _caso(nombre: String, katana: bool, dur: float, st: Callable) -> void:
	hm.set_gear("katana" if katana else null, null, "arma")
	var n := int(dur * 30)
	var cada := maxi(1, n / 7)
	var tiras: Array[Image] = []
	var t0 := 100.0 + randf() * 10.0
	for i in n + 1:
		var t := i / 30.0
		var s: Dictionary = st.call(t)
		hm.anim(s, t0 + t)
		await process_frame
		if i == n / 2 and hm.w_hand != null:
			print("ARMA ", nombre, " visible=", hm.w_hand.visible, " en_arbol=", hm.w_hand.is_visible_in_tree(), " pos=", hm.w_hand.global_position, " escala=", hm.w_hand.global_basis.get_scale(), " hijos=", hm.w_hand.get_child_count())
		if i % cada == 0 and tiras.size() < 8:
			await RenderingServer.frame_post_draw
			tiras.append(root.get_texture().get_image())
	# recorte alrededor del héroe (la ventana puede ser más grande que root.size)
	var W := tiras[0].get_width()
	var H := tiras[0].get_height()
	var h := int(H * 0.9)
	var w := int(h * 0.75)
	var r := Rect2i((W - w) / 2, (H - h) / 2, w, h)
	var hoja := Image.create(w * tiras.size(), h, false, tiras[0].get_format())
	for k in tiras.size():
		hoja.blit_rect(tiras[k], r, Vector2i(k * w, 0))
	hoja.save_png(out.path_join(nombre + ".png"))
	print("TIRA ", nombre, " clip=", hm.vrm.clips.cur if hm.vrm != null and hm.vrm.clips != null else "-")
	# descanso entre casos: vuelve a la pose normal
	for i in 15:
		hm.anim({"hs": 0.0, "ground": true, "v2": true}, t0 + dur + i / 30.0)
		await process_frame
