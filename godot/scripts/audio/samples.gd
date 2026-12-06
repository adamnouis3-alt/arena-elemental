## Recorded sounds (assets/audio/sfx, credits in CREDITS_AUDIO.md). sfx.gd loads them into its banks next
## to the synthesized clips of recipes.gd. A recorded sound can be new (horn_orco) or replace a synthesized
## one of the same name. base() names the sound whose level / range / priority settings it uses.
extends RefCounted

## War horn of each race (npc_ai.gd blow_horn, recruits.gd): fx "horn" with ev.fac plays "horn_<fac>".
const FILES := {
	"horn_orco": ["res://assets/audio/sfx/horn_orco.ogg"],
	"horn_gob": ["res://assets/audio/sfx/horn_gob.ogg"],
	"horn_elfo": ["res://assets/audio/sfx/horn_elfo.ogg"],
	"horn_delfo": ["res://assets/audio/sfx/horn_delfo.ogg"],
	"horn_enano": ["res://assets/audio/sfx/horn_enano.ogg"],
	"horn_colina": ["res://assets/audio/sfx/horn_colina.ogg"],
}


static func base(sound: String) -> String:
	if sound.begins_with("horn_"):
		return "horn"
	return sound


## sound -> Array of loaded streams (missing files are skipped).
static func load_all() -> Dictionary:
	var out := {}
	for name in FILES:
		var a := []
		for path in FILES[name]:
			if ResourceLoader.exists(path):
				var st = load(path)
				if st != null:
					a.append(st)
		if not a.is_empty():
			out[name] = a
	return out
