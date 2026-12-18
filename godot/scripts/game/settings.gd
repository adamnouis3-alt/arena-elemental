## Ajustes del jugador (no está en mundo.html): gráficos, controles y sonido, guardados en
## user://ajustes.cfg (ConfigFile). Todo son funciones estáticas puras: load_from/save_to leen y escriben
## un Dictionary plano; apply_* reciben los nodos que cambian (viewport, sol, entorno, cámara) para que los
## tests puedan pasar nodos sueltos. ui_root.gd guarda el Dictionary actual en `ui.settings` y main.gd lee
## de ahí la sensibilidad del ratón, el FOV base y la distancia de visión.
extends RefCounted

const PATH := "user://ajustes.cfg"

const QUALITIES := ["baja", "media", "alta", "ultra"]
const QUALITY_NAMES := ["Baja", "Media", "Alta", "Ultra"]
const CUSTOM := "personalizada"
const SHADOW_NAMES := ["Desactivadas", "Bajas", "Medias", "Altas"]
const SHADOW_ATLAS := [0, 2048, 4096, 8192] # directional shadow atlas size per shadow level
const MSAA_NAMES := ["No", "2x", "4x", "8x"]
const MSAA_MODES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const FPS_LIMITS := [0, 30, 60, 120, 144]
const STYLES := ["anime"] # estilo gráfico único («normal»: cel shading de toon_kit.gd); el clásico ya no se elige
const HUD_STYLES := ["nuevo", "clasico"] # Opciones → Estilo de HUD
const HUD_STYLE_NAMES := ["Nuevo", "Clásico"]
static var hud_style := "nuevo" # fijado en ui_root.gd apply_settings
const STYLE_NAMES := ["Normal"]
## Modelo VRM del héroe (hero_vrm.gd CHARS; ajuste "modelo")
const CHARACTERS := ["heroe", "catana"]
const CHARACTER_NAMES := ["Héroe del abrigo", "Joven de la catana"]
const BASE_FAR := 900.0 # main.gd cam.far
## Sound bus -> its volume key (Opciones → Sonido).
const AUDIO_BUSES := {"Música": "vol_music", "Efectos": "vol_sfx", "Ambiente": "vol_ambient", "Interfaz": "vol_ui"}

## What each quality preset sets (shadows level, render scale, msaa index, glow, view distance multiplier).
const PRESETS := {
	"baja": {"shadows": 0, "render_scale": 0.75, "msaa": 0, "glow": false, "view_dist": 0.6},
	"media": {"shadows": 1, "render_scale": 0.9, "msaa": 0, "glow": false, "view_dist": 0.8},
	"alta": {"shadows": 2, "render_scale": 1.0, "msaa": 1, "glow": true, "view_dist": 1.0},
	"ultra": {"shadows": 3, "render_scale": 1.0, "msaa": 2, "glow": true, "view_dist": 1.25},
}

## Mostrar nombres, niveles y diálogos flotantes sobre los personajes (Opciones → Mostrar nombres y diálogos). Los datos siguen
## existiendo (say, voces, noticias); solo se oculta el texto en el mundo.
static var show_texts := false

## key -> [section, default]
const SCHEMA := {
	"quality": ["graficos", "alta"],
	"shadows": ["graficos", 2],
	"render_scale": ["graficos", 1.0],
	"msaa": ["graficos", 1],
	"glow": ["graficos", true],
	"view_dist": ["graficos", 1.0],
	"fullscreen": ["graficos", false],
	"vsync": ["graficos", false], # sin VSync: fps libres (monitor de 260 Hz)
	"max_fps": ["graficos", 0],
	"fov": ["graficos", 62.0],
	"show_fps": ["graficos", false],
	"show_texts": ["graficos", false], # Mostrar nombres, diálogos y textos de combate flotantes (off: solo marcadores)
	"gore": ["graficos", true], # Desmembramiento (dismember.gd)
	"hud_style": ["graficos", "nuevo"], # HUD: "nuevo" (anillo radial, minimapa) o "clasico"
	"estilo": ["graficos", "anime"], # estilo gráfico: siempre "anime" (cel shading, toon_kit.gd); un "clasico" antiguo se corrige
	"modelo": ["graficos", "heroe"], # modelo VRM del héroe (CHARACTERS, hero_vrm.gd CHARS); el elfo se elige aparte (ElfSkin)
	"mouse_sens": ["controles", 1.0],
	"invert_y": ["controles", false],
	"crouch_toggle": ["controles", false], # Z: mantener para agacharse (false) o alternar (true) (freerun.gd)
	"unseen": ["controles", false], # los enemigos no te ven (world.gd unseen)
	"volume": ["sonido", 1.0],
	# buses de scripts/audio/sfx.gd (bajo Master); 0 = silencio
	"vol_music": ["sonido", 0.5],
	"vol_sfx": ["sonido", 1.0],
	"vol_ambient": ["sonido", 0.8],
	"vol_ui": ["sonido", 0.8],
}


static func defaults() -> Dictionary:
	var d := {}
	for k in SCHEMA:
		d[k] = SCHEMA[k][1]
	return d


## Values for a quality preset ({} for an unknown name).
static func preset(q: String) -> Dictionary:
	return (PRESETS.get(q, {}) as Dictionary).duplicate()


## Applies a preset onto `s` (returns s): quality + the five values it controls.
static func with_quality(s: Dictionary, q: String) -> Dictionary:
	var p := preset(q)
	if p.is_empty():
		return s
	s.quality = q
	for k in p:
		s[k] = p[k]
	return s


## Which preset the current values match ("personalizada" when none does).
static func detect_quality(s: Dictionary) -> String:
	for q in QUALITIES:
		var p: Dictionary = PRESETS[q]
		var same := true
		for k in p:
			if typeof(p[k]) == TYPE_FLOAT:
				same = same and absf(float(s.get(k, -1.0)) - float(p[k])) < 0.001
			else:
				same = same and s.get(k) == p[k]
		if same:
			return q
	return CUSTOM


## Clamps / retypes every value (a hand-edited or old file must not break the game).
static func sanitize(raw: Dictionary) -> Dictionary:
	var s := defaults()
	for k in SCHEMA:
		if not raw.has(k):
			continue
		var def = SCHEMA[k][1]
		var v = raw[k]
		match typeof(def):
			TYPE_BOOL:
				s[k] = bool(v) if (v is bool or v is int or v is float) else def
			TYPE_INT:
				s[k] = int(v) if (v is int or v is float) else def
			TYPE_FLOAT:
				s[k] = float(v) if (v is int or v is float) else def
			TYPE_STRING:
				s[k] = String(v) if v is String else def
	s.shadows = clampi(int(s.shadows), 0, SHADOW_ATLAS.size() - 1)
	s.msaa = clampi(int(s.msaa), 0, MSAA_MODES.size() - 1)
	s.render_scale = clampf(float(s.render_scale), 0.5, 1.0)
	s.view_dist = clampf(float(s.view_dist), 0.5, 1.5)
	s.max_fps = int(s.max_fps) if FPS_LIMITS.has(int(s.max_fps)) else 0
	s.fov = clampf(float(s.fov), 50.0, 100.0)
	s.mouse_sens = clampf(float(s.mouse_sens), 0.2, 3.0)
	s.volume = clampf(float(s.volume), 0.0, 1.0)
	for k in AUDIO_BUSES:
		s[AUDIO_BUSES[k]] = clampf(float(s[AUDIO_BUSES[k]]), 0.0, 1.0)
	if not HUD_STYLES.has(s.hud_style):
		s.hud_style = "nuevo"
	s.estilo = "anime" # el estilo clásico se quitó de Opciones: los ajustes antiguos vuelven al normal
	if not CHARACTERS.has(s.modelo):
		s.modelo = "heroe"
	if not (QUALITIES.has(s.quality) or s.quality == CUSTOM):
		s.quality = detect_quality(s)
	return s


static func load_from(path: String = PATH) -> Dictionary:
	var cf := ConfigFile.new()
	if not FileAccess.file_exists(path) or cf.load(path) != OK:
		return defaults()
	var raw := {}
	for k in SCHEMA:
		var sec: String = SCHEMA[k][0]
		if cf.has_section_key(sec, k):
			raw[k] = cf.get_value(sec, k)
	return sanitize(raw)


static func save_to(s: Dictionary, path: String = PATH) -> bool:
	var cf := ConfigFile.new()
	for k in SCHEMA:
		var sec: String = SCHEMA[k][0]
		cf.set_value(sec, k, s.get(k, SCHEMA[k][1]))
	return cf.save(path) == OK


# ---------------- derived values (pure) ----------------
static func shadow_atlas(s: Dictionary) -> int:
	return SHADOW_ATLAS[clampi(int(s.shadows), 0, SHADOW_ATLAS.size() - 1)]


static func msaa_mode(s: Dictionary) -> int:
	return MSAA_MODES[clampi(int(s.msaa), 0, MSAA_MODES.size() - 1)]


static func cam_far(s: Dictionary) -> float:
	return BASE_FAR * float(s.view_dist)


## Volume 0..1 → bus dB (0 → -80, i.e. silent).
static func volume_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)


## Mouse look factors: multiply e.relative.x / e.relative.y (main.gd's 0.0023 stays).
static func mouse_scale(s: Dictionary) -> Vector2:
	var k := float(s.mouse_sens)
	return Vector2(k, -k if bool(s.invert_y) else k)


static func window_values(s: Dictionary) -> Dictionary:
	return {
		"mode": DisplayServer.WINDOW_MODE_FULLSCREEN if bool(s.fullscreen) else DisplayServer.WINDOW_MODE_WINDOWED,
		"vsync": DisplayServer.VSYNC_ENABLED if bool(s.vsync) else DisplayServer.VSYNC_DISABLED,
		"max_fps": int(s.max_fps),
	}


# ---------------- apply (nodes passed in; null = skip) ----------------
## vp: Viewport (scaling_3d_scale, msaa_3d) · sun: DirectionalLight3D · env: Environment · cam: Camera3D.
## `atlas` = false skips the global RenderingServer call (tests).
static func apply_graphics(s: Dictionary, vp, sun, env, cam, atlas: bool = true) -> void:
	if vp != null:
		vp.scaling_3d_scale = float(s.render_scale)
		vp.msaa_3d = Viewport.MSAA_DISABLED if vp.use_taa else msaa_mode(s) # con TAA (valle) el MSAA era doble suavizado: ~1,5 ms de GPU a 1440p
	if sun != null:
		sun.shadow_enabled = int(s.shadows) > 0
	if atlas and int(s.shadows) > 0:
		RenderingServer.directional_shadow_atlas_set_size(shadow_atlas(s), true)
	if env != null:
		env.glow_enabled = bool(s.glow)
	if cam != null:
		cam.far = cam_far(s)


## Window mode, vsync, FPS cap. Never touches the window in headless runs (`window` = false).
static func apply_window(s: Dictionary, window: bool = DisplayServer.get_name() != "headless") -> void:
	var v := window_values(s)
	Engine.max_fps = int(v.max_fps)
	if not window:
		return
	if DisplayServer.window_get_mode() != int(v.mode):
		DisplayServer.window_set_mode(int(v.mode))
	DisplayServer.window_set_vsync_mode(int(v.vsync))


## Master (`volume`) and the four sound buses (Música, Efectos, Ambiente, Interfaz: scripts/audio/sfx.gd).
static func apply_audio(s: Dictionary, bus: int = 0) -> void:
	if bus < 0 or bus >= AudioServer.bus_count:
		return
	AudioServer.set_bus_volume_db(bus, volume_db(float(s.volume)))
	AudioServer.set_bus_mute(bus, float(s.volume) <= 0.001)
	if bus == 0:
		load("res://scripts/audio/sfx.gd").apply_volumes(s)
