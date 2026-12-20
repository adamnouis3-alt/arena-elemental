## Sensación de movimiento (solo capa visual y entrada; la simulación del jugador no se toca):
##  - elección de clip y velocidad de reproducción por velocidad real (histéresis, sin pies que patinan de más);
##  - inclinación del cuerpo hacia delante/atrás (acelerar, frenar), hacia el lado (curvas) y mirada hacia donde se va;
##  - suavizado de escalones (el cuerpo sube sin dar un tirón cuando el suelo salta unos centímetros);
##  - salto con memoria de pulsación («jump buffer»): pulsar Espacio justo antes de tocar suelo salta al aterrizar;
##  - empujón de campo de visión al arrancar el esprint (main.gd).
## Estado propio en una instancia (una por cuerpo); lo estático es puro y se prueba en tests/test_movimiento.gd.
extends RefCounted

const BUFFER_T := 0.12 # s antes de tocar suelo en que una pulsación de salto se guarda
const BUF_KEEP := 0.14 # s que se guarda la pulsación si aún no ha llegado al suelo
const MAX_PLAY := 3.0 # tope de la velocidad de reproducción de la zancada
const STEP_MIN := 0.04 # un salto del suelo menor que esto no se suaviza (relieve normal)
const STEP_MAX := 0.7 # ni mayor que esto (teletransporte, caída: no es un escalón)
const STEP_DECAY := 14.0 # 1/s con que el cuerpo recupera su sitio tras un escalón

# --- estado de una instancia ---
var lean_f := 0.0 # + inclina hacia delante (rad)
var bank := 0.0 # + inclina hacia la izquierda (curva a la izquierda, rad)
var head_yaw := 0.0 # + mira a la izquierda (rad)
var step_dy := 0.0 # desplazamiento vertical visual restante (m, negativo = el cuerpo va por debajo de su sitio)
## Dash (solo presentación; la mecánica es de player_sim.gd): inclinación hacia donde se lanza, con entrada y salida
## suaves, y al terminar un pequeño asentamiento (el cuerpo baja unos cm y se echa atrás un poco, y vuelve).
const DASH_LEAN := 0.24 # rad en el suelo (en el aire DASH_LEAN_AIR)
const DASH_LEAN_AIR := 0.16
const SETTLE_T := 0.3 # s que dura el asentamiento
var dash_lean := 0.0 # + adelante (rad)
var settle := 0.0 # 1 → 0 tras el dash
var settle_dy := 0.0 # m (negativo = baja)
var settle_lean := 0.0 # rad (negativo = atrás)
var _was_dash := false
var _hs := 0.0
var _acc := 0.0
var _gy := INF
var _was_ground := true

static var _buf := {"t": 0.0, "world": 0}


## Clip y velocidad de reproducción para una velocidad de suelo `k` (en unidades del modelo: hs / escala).
## Histéresis de ±0,25 en los umbrales para que una velocidad que baila no cambie de clip cada fotograma.
## Devuelve [clip, escala de reproducción, relación pie/suelo (1 = sin patinar)].
static func gait(prev: String, k: float, walk: float, jog: float, run: float) -> Array:
	var a := (walk + jog) * 0.5
	var b := (jog + run) * 0.5
	var h := 0.25
	var clip: String = "walk" if k < a else ("jog" if k < b else "run")
	# histéresis: se conserva el clip anterior si es el vecino y la velocidad está a menos de h del umbral
	if prev != clip and ((prev == "walk" and clip == "jog" and k < a + h) or (prev == "jog" and clip == "walk" and k > a - h)
			or (prev == "jog" and clip == "run" and k < b + h) or (prev == "run" and clip == "jog" and k > b - h)):
		clip = prev
	var nat := walk if clip == "walk" else (jog if clip == "jog" else run)
	var want := k / nat
	var sc := want
	if want > 2.5: # más allá de 10 m/s la cadencia sube a medias (el clip de correr no llega a tanto sin piernas de dibujo animado)
		sc = 2.5 + (want - 2.5) * 0.5
	sc = clampf(sc, 0.5 if clip == "walk" else 0.65, MAX_PLAY)
	return [clip, sc, sc * nat / maxf(k, 0.01)]


## Salto con memoria. Se llama al pulsar Espacio: true si la pulsación se ha guardado (caída a punto de tocar suelo)
## y no hay que pasarla a la simulación ahora (daría el doble salto o activaría el vuelo).
static func buffer_jump(w) -> bool:
	var P = w.P
	if not w.playing or w.ui_open or not String(P.cap).is_empty() or P.on_ground or P.coyote>0.0 or P.fly or P.swim or P.mount != null or P.dead > 0 or P.mantle != null or float(P.vel.y) >= 0.0:
		return false
	# Match the simulator's feet: rocks and other walkable prop tops count,
	# not just the terrain beneath them. Do not steal a legal coyote jump.
	var floor_y: float = w.cols.stand_at(P.pos.x, P.pos.z, P.pos.y) if w.cols.has_method("stand_at") else w.ground_at(P.pos.x, P.pos.z, P.pos.y)
	var h: float = P.pos.y - floor_y
	if h < -.04 or h > -float(P.vel.y) * BUFFER_T + 0.05:
		return false
	_buf.t = BUF_KEEP
	_buf.world=w.get_instance_id()
	return true


## Cada fotograma: si hay un salto guardado y ya se está en el suelo, salta (con el coyote normal de la simulación).
static func tick_buffer(w, dt: float) -> bool:
	if float(_buf.t) <= 0.0:
		return false
	_buf.t = maxf(0.0, float(_buf.t) - dt)
	var P = w.P
	if _buf.t <= 0.0 or _buf.world!=w.get_instance_id() or not w.playing or w.ui_open or not String(P.cap).is_empty() or P.dead > 0 or P.fly or P.swim or P.mount != null or P.mantle != null:
		clear_buffer()
		return false
	if P.on_ground:
		_buf.t = 0.0
		w.jump_press()
		return true
	return false


static func clear_buffer() -> void:
	_buf.t = 0.0
	_buf.world = 0


## Empujón de FOV (grados) al empezar a esprintar: sube rápido y se desvanece (`t` = segundos desde que empezó el esprint).
static func fov_burst(t: float) -> float:
	if t <= 0.0 or t > 1.4:
		return 0.0
	return 2.6 * minf(1.0, t / 0.25) * (1.0 - t / 1.4)


## Un paso de la capa de cuerpo. `y` es la altura del jugador (P.pos.y), `st` el estado de hero_visual (hs, ground, turn,
## ride, swim, fly…). Deja listos lean_f, bank, head_yaw y step_dy.
func update(y: float, st: Dictionary, dt: float) -> void:
	dt = maxf(dt, 0.0001)
	var hs := float(st.get("hs", 0.0))
	var ground := bool(st.get("ground", true))
	var calm: bool = String(st.get("ride", "")) == "" and not bool(st.get("fly", false)) and not bool(st.get("swim", false)) \
		and not bool(st.get("dead", false)) and not st.has("roll") and not st.has("adash") and not st.has("mantle")
	# aceleración suavizada (el simulador cambia la velocidad casi de golpe: así la inclinación no da latigazos)
	var acc := (hs - _hs) / dt
	_hs = hs
	_acc = lerpf(_acc, clampf(acc, -60.0, 60.0), 1.0 - exp(-dt * 12.0))
	var turn := float(st.get("turn", 0.0))
	var run := smoothstep(2.0, 8.0, hs)
	var want_f := 0.0
	var want_b := 0.0
	var want_h := 0.0
	if calm and ground:
		want_f = run * 0.10 + smoothstep(8.0, 12.0, hs) * 0.06 + clampf(_acc, 0.0, 40.0) * 0.0018 + clampf(_acc, -60.0, 0.0) * 0.0022
		want_f = clampf(want_f, -0.22, 0.30)
		want_b = clampf(turn * 0.022, -0.16, 0.16) * smoothstep(1.0, 6.0, hs)
		want_h = clampf(turn * 0.10, -0.55, 0.55) * smoothstep(0.5, 3.0, hs)
	lean_f = lerpf(lean_f, want_f, 1.0 - exp(-dt * 6.0))
	bank = lerpf(bank, want_b, 1.0 - exp(-dt * 9.0))
	head_yaw = lerpf(head_yaw, want_h, 1.0 - exp(-dt * 8.0))
	# escalones: si el suelo sube o baja de golpe unos cm, el cuerpo se queda donde estaba y recupera su sitio
	if _gy != INF and ground and _was_ground and calm:
		var d := y - _gy
		if absf(d) > STEP_MIN and absf(d) < STEP_MAX and absf(d) > hs * dt * 1.2 + 0.03:
			step_dy = clampf(step_dy - d, -STEP_MAX, STEP_MAX)
	_gy = y if ground else INF
	_was_ground = ground
	step_dy *= exp(-dt * STEP_DECAY)
	# dash: la inclinación sigue el progreso (entra en el primer 30 %, se suelta en el último), filtrada para que ni
	# el principio ni un dash cortado den un tirón
	var dashing := st.has("adash")
	var want_d := 0.0
	if dashing:
		var dk := clampf(float(st.adash), 0.0, 1.0)
		want_d = (DASH_LEAN_AIR if bool(st.get("adash_air", false)) else DASH_LEAN) * smoothstep(0.0, 0.3, dk) * (1.0 - 0.6 * smoothstep(0.7, 1.0, dk))
	dash_lean = lerpf(dash_lean, want_d, 1.0 - exp(-dt * (30.0 if want_d > dash_lean else 14.0)))
	if _was_dash and not dashing and ground:
		settle = 1.0
	_was_dash = dashing
	settle = maxf(0.0, settle - dt / SETTLE_T)
	var sk := sin(PI * (1.0 - settle)) if settle > 0.0 else 0.0
	settle_dy = -0.05 * sk * settle
	settle_lean = -0.045 * sk
	if absf(step_dy) < 0.001:
		step_dy = 0.0
