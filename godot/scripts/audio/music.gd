## Música (bus «Música»): un colchón tranquilo para explorar (mus_pad, 24 s en bucle) y una capa de combate
## (mus_combat: tambores y cuerda grave, 8 s en bucle) que entra despacio cuando hay enemigos alerta cerca y
## sale aún más despacio al acabar. Todo sintetizado (recipes.gd). Discreta a propósito: el volumen por
## defecto es bajo (settings.gd vol_music) y el colchón baja un poco de noche y dentro de las mazmorras.
extends RefCounted

const PAD_GAIN := 0.42
const COMBAT_GAIN := 0.55
const FADE_IN := 0.5 # per second
const FADE_OUT := 0.18
## Seconds the combat layer holds after the last sign of danger.
const HOLD := 5.0

var sfx = null
var pad: AudioStreamPlayer
var combat: AudioStreamPlayer
var pad_level := 0.0
var combat_level := 0.0
var danger_t := 0.0


func _init(owner_node) -> void:
	sfx = owner_node
	if owner_node == null:
		return
	pad = AudioStreamPlayer.new()
	pad.name = "MusicPad"
	pad.bus = "Música"
	pad.volume_db = -80.0
	owner_node.add_child(pad)
	combat = AudioStreamPlayer.new()
	combat.name = "MusicCombat"
	combat.bus = "Música"
	combat.volume_db = -80.0
	owner_node.add_child(combat)


## `danger`: enemies alert near the player (sfx.gd counts them). Pure part: the targets.
static func targets(danger: int, night: bool, dungeon: bool, dead: bool) -> Array:
	var p := 1.0
	if night:
		p *= 0.8
	if dungeon:
		p *= 0.7
	var c := 1.0 if danger > 0 and not dead else 0.0
	if c > 0.0:
		p *= 0.6 # the pad steps back under the drums
	return [p, c]


func update(w, dt: float, danger: int, dungeon: bool) -> void:
	if danger > 0:
		danger_t = HOLD
	else:
		danger_t = maxf(0.0, danger_t - dt)
	var t := targets(1 if danger_t > 0.0 else 0, w.is_night(), dungeon, float(w.P.dead) > 0)
	pad_level = move_toward(pad_level, t[0], (FADE_IN if t[0] > pad_level else FADE_OUT) * dt * 0.5)
	combat_level = move_toward(combat_level, t[1], (FADE_IN if t[1] > combat_level else FADE_OUT) * dt)
	_apply(pad, "mus_pad", pad_level * PAD_GAIN)
	_apply(combat, "mus_combat", combat_level * COMBAT_GAIN)


func _apply(p: AudioStreamPlayer, name: String, gain: float) -> void:
	if p == null:
		return
	if gain <= 0.001:
		if p.playing:
			p.stop()
		return
	if p.stream == null:
		var clips: Array = sfx.banks.get(name, []) if sfx != null else []
		if clips.is_empty():
			return
		p.stream = clips[0]
	p.volume_db = linear_to_db(gain)
	if not p.playing and sfx != null and sfx.enabled and p.is_inside_tree():
		p.play()


func stop_all() -> void:
	for p in [pad, combat]:
		if p != null:
			p.stop()
	pad_level = 0.0
	combat_level = 0.0
