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
	# CC0 recordings (OpenGameArt, see CREDITS_AUDIO.md) replacing the synthesized clip of the same name
	"block": ["res://assets/audio/sfx/rec/block_0.ogg", "res://assets/audio/sfx/rec/block_1.ogg", "res://assets/audio/sfx/rec/block_2.ogg"],
	"boom": ["res://assets/audio/sfx/rec/boom_0.ogg"],
	"chest_open": ["res://assets/audio/sfx/rec/chest_open_0.ogg"],
	"chop": ["res://assets/audio/sfx/rec/chop_0.ogg", "res://assets/audio/sfx/rec/chop_1.ogg", "res://assets/audio/sfx/rec/chop_2.ogg"],
	"coin": ["res://assets/audio/sfx/rec/coin_0.ogg", "res://assets/audio/sfx/rec/coin_1.ogg", "res://assets/audio/sfx/rec/coin_2.ogg"],
	"door": ["res://assets/audio/sfx/rec/door_0.ogg", "res://assets/audio/sfx/rec/door_1.ogg"],
	"hit_mail": ["res://assets/audio/sfx/rec/hit_mail_0.ogg", "res://assets/audio/sfx/rec/hit_mail_1.ogg"],
	"hit_pierce": ["res://assets/audio/sfx/rec/hit_pierce_0.ogg", "res://assets/audio/sfx/rec/hit_pierce_1.ogg"],
	"key": ["res://assets/audio/sfx/rec/key_0.ogg", "res://assets/audio/sfx/rec/key_1.ogg"],
	"mine": ["res://assets/audio/sfx/rec/mine_0.ogg", "res://assets/audio/sfx/rec/mine_1.ogg"],
	"wyvern_screech": ["res://assets/audio/sfx/rec/wyvern_screech_0.ogg"], # chillido (ElevenLabs)
	"orc_cry": ["res://assets/audio/sfx/rec/orc_cry_0.ogg", "res://assets/audio/sfx/rec/orc_cry_1.ogg"],
	"orc_grunt": ["res://assets/audio/sfx/rec/orc_grunt_0.ogg", "res://assets/audio/sfx/rec/orc_grunt_1.ogg", "res://assets/audio/sfx/rec/orc_grunt_2.ogg", "res://assets/audio/sfx/rec/orc_grunt_3.ogg", "res://assets/audio/sfx/rec/orc_grunt_4.ogg"],
	"orc_hurt": ["res://assets/audio/sfx/rec/orc_hurt_0.ogg", "res://assets/audio/sfx/rec/orc_hurt_1.ogg", "res://assets/audio/sfx/rec/orc_hurt_2.ogg"],
	"parry": ["res://assets/audio/sfx/rec/parry_0.ogg", "res://assets/audio/sfx/rec/parry_1.ogg", "res://assets/audio/sfx/rec/parry_2.ogg"],
	"pickup_weapon": ["res://assets/audio/sfx/rec/pickup_weapon_0.ogg", "res://assets/audio/sfx/rec/pickup_weapon_1.ogg", "res://assets/audio/sfx/rec/pickup_weapon_2.ogg"],
	"spectral_wail": ["res://assets/audio/sfx/rec/spectral_wail_0.ogg", "res://assets/audio/sfx/rec/spectral_wail_1.ogg", "res://assets/audio/sfx/rec/spectral_wail_2.ogg", "res://assets/audio/sfx/rec/spectral_wail_3.ogg"],
	"nazgul_voz": ["res://assets/audio/sfx/rec/nazgul_voz_0.ogg", "res://assets/audio/sfx/rec/nazgul_voz_1.ogg", "res://assets/audio/sfx/rec/nazgul_voz_2.ogg", "res://assets/audio/sfx/rec/nazgul_voz_3.ogg", "res://assets/audio/sfx/rec/nazgul_voz_4.ogg", "res://assets/audio/sfx/rec/nazgul_voz_5.ogg", "res://assets/audio/sfx/rec/nazgul_voz_6.ogg", "res://assets/audio/sfx/rec/nazgul_voz_7.ogg", "res://assets/audio/sfx/rec/nazgul_voz_8.ogg", "res://assets/audio/sfx/rec/nazgul_voz_9.ogg", "res://assets/audio/sfx/rec/nazgul_voz_10.ogg", "res://assets/audio/sfx/rec/nazgul_voz_11.ogg"], # voz del jinete espectral (ElevenLabs)
	"splash": ["res://assets/audio/sfx/rec/splash_0.ogg", "res://assets/audio/sfx/rec/splash_1.ogg"],
	"step_grass": ["res://assets/audio/sfx/rec/step_grass_0.ogg", "res://assets/audio/sfx/rec/step_grass_1.ogg", "res://assets/audio/sfx/rec/step_grass_2.ogg", "res://assets/audio/sfx/rec/step_grass_3.ogg", "res://assets/audio/sfx/rec/step_grass_4.ogg", "res://assets/audio/sfx/rec/step_grass_5.ogg", "res://assets/audio/sfx/rec/step_grass_6.ogg"],
	"swing_light": ["res://assets/audio/sfx/rec/swing_light_0.ogg", "res://assets/audio/sfx/rec/swing_light_1.ogg", "res://assets/audio/sfx/rec/swing_light_2.ogg"],
	"swing_slash": ["res://assets/audio/sfx/rec/swing_slash_0.ogg", "res://assets/audio/sfx/rec/swing_slash_1.ogg", "res://assets/audio/sfx/rec/swing_slash_2.ogg"],
	# JC Sounds, Fantasy SFX Pack Vol 1 (CC-BY 4.0, ver CREDITS_AUDIO.md): hechizos de fuego, hielo y rayo, arco y espadas
	"arrow_hit": ["res://assets/audio/sfx/rec/arrow_hit_0.ogg", "res://assets/audio/sfx/rec/arrow_hit_1.ogg"],
	"bow_draw": ["res://assets/audio/sfx/rec/bow_draw_0.ogg", "res://assets/audio/sfx/rec/bow_draw_1.ogg"],
	"bow_release": ["res://assets/audio/sfx/rec/bow_release_0.ogg", "res://assets/audio/sfx/rec/bow_release_1.ogg"],
	"cast_fuego": ["res://assets/audio/sfx/rec/cast_fuego_0.ogg", "res://assets/audio/sfx/rec/cast_fuego_1.ogg", "res://assets/audio/sfx/rec/cast_fuego_2.ogg"],
	"cast_hielo": ["res://assets/audio/sfx/rec/cast_hielo_0.ogg", "res://assets/audio/sfx/rec/cast_hielo_1.ogg", "res://assets/audio/sfx/rec/cast_hielo_2.ogg"],
	"cast_rayo": ["res://assets/audio/sfx/rec/cast_rayo_0.ogg", "res://assets/audio/sfx/rec/cast_rayo_1.ogg", "res://assets/audio/sfx/rec/cast_rayo_2.ogg"],
	"hit_plate": ["res://assets/audio/sfx/rec/hit_plate_0.ogg", "res://assets/audio/sfx/rec/hit_plate_1.ogg", "res://assets/audio/sfx/rec/hit_plate_2.ogg"],
	"hit_plate_blunt": ["res://assets/audio/sfx/rec/hit_plate_blunt_0.ogg", "res://assets/audio/sfx/rec/hit_plate_blunt_1.ogg", "res://assets/audio/sfx/rec/hit_plate_blunt_2.ogg"],
	"impact_fuego": ["res://assets/audio/sfx/rec/impact_fuego_0.ogg", "res://assets/audio/sfx/rec/impact_fuego_1.ogg", "res://assets/audio/sfx/rec/impact_fuego_2.ogg"],
	"impact_hielo": ["res://assets/audio/sfx/rec/impact_hielo_0.ogg", "res://assets/audio/sfx/rec/impact_hielo_1.ogg", "res://assets/audio/sfx/rec/impact_hielo_2.ogg"],
	"impact_rayo": ["res://assets/audio/sfx/rec/impact_rayo_0.ogg", "res://assets/audio/sfx/rec/impact_rayo_1.ogg", "res://assets/audio/sfx/rec/impact_rayo_2.ogg"],
	"spell_shield": ["res://assets/audio/sfx/rec/spell_shield_0.ogg", "res://assets/audio/sfx/rec/spell_shield_1.ogg"],
	"swing_heavy": ["res://assets/audio/sfx/rec/swing_heavy_0.ogg", "res://assets/audio/sfx/rec/swing_heavy_1.ogg", "res://assets/audio/sfx/rec/swing_heavy_2.ogg"],
	"swing_stab": ["res://assets/audio/sfx/rec/swing_stab_0.ogg", "res://assets/audio/sfx/rec/swing_stab_1.ogg", "res://assets/audio/sfx/rec/swing_stab_2.ogg"],
	# rugidos: grabaciones CC0 de rubberduck bajadas de tono y en capas (ver CREDITS_AUDIO.md)
	"bear_roar": ["res://assets/audio/sfx/rec/bear_roar_0.ogg", "res://assets/audio/sfx/rec/bear_roar_1.ogg", "res://assets/audio/sfx/rec/bear_roar_2.ogg", "res://assets/audio/sfx/rec/bear_roar_3.ogg"],
	"dragon_roar": ["res://assets/audio/sfx/rec/dragon_roar_0.ogg", "res://assets/audio/sfx/rec/dragon_roar_1.ogg", "res://assets/audio/sfx/rec/dragon_roar_2.ogg", "res://assets/audio/sfx/rec/dragon_roar_3.ogg"],
	# voz propia del enano guerrero (sfx.gd creature): gritos al verte, golpes, dolor y muerte
	"enano_cry": ["res://assets/audio/sfx/enano/cry_0.ogg", "res://assets/audio/sfx/enano/cry_1.ogg", "res://assets/audio/sfx/enano/cry_2.ogg",
		"res://assets/audio/sfx/enano/cry_3.ogg", "res://assets/audio/sfx/enano/cry_4.ogg", "res://assets/audio/sfx/enano/cry_5.ogg"],
	"enano_attack": ["res://assets/audio/sfx/enano/attack_0.ogg", "res://assets/audio/sfx/enano/attack_1.ogg", "res://assets/audio/sfx/enano/attack_2.ogg"],
	"enano_hurt": ["res://assets/audio/sfx/enano/hurt_0.ogg", "res://assets/audio/sfx/enano/hurt_1.ogg", "res://assets/audio/sfx/enano/hurt_2.ogg"],
	"enano_death": ["res://assets/audio/sfx/enano/death_0.ogg", "res://assets/audio/sfx/enano/death_1.ogg"],
	# voz propia de los orcos: gritos al verte, golpes, dolor y muerte (las frases van en voice_lines.gd)
	"orco_cry": ["res://assets/audio/sfx/orco/cry_0.ogg", "res://assets/audio/sfx/orco/cry_1.ogg", "res://assets/audio/sfx/orco/cry_2.ogg", "res://assets/audio/sfx/orco/cry_3.ogg"],
	"orco_attack": ["res://assets/audio/sfx/orco/attack_0.ogg", "res://assets/audio/sfx/orco/attack_1.ogg", "res://assets/audio/sfx/orco/attack_2.ogg"],
	"orco_hurt": ["res://assets/audio/sfx/orco/hurt_0.ogg", "res://assets/audio/sfx/orco/hurt_1.ogg", "res://assets/audio/sfx/orco/hurt_2.ogg"],
	"orco_death": ["res://assets/audio/sfx/orco/death_0.ogg", "res://assets/audio/sfx/orco/death_1.ogg"],
}


static func base(sound: String) -> String:
	if sound.begins_with("horn_"):
		return "horn"
	if sound.begins_with("enano_"): # mismo volumen, alcance y prioridad que la voz del orco
		return "orc_grunt" if sound == "enano_attack" else "orc_" + sound.trim_prefix("enano_")
	if sound.begins_with("orco_"):
		return "orc_grunt" if sound == "orco_attack" else "orc_" + sound.trim_prefix("orco_")
	if sound == "nazgul_voz": # mismo volumen y alcance que el lamento espectral
		return "spectral_wail"
	if sound.begins_with("voz_"): # frases habladas
		return "orc_hurt"
	return sound


## Bucles de ambiente que llegan como archivo (ambience.gd los cruza).
const LOOPS := ["amb_wind", "amb_wind_cold", "amb_wind_desert", "amb_crickets", "amb_water", "amb_sea",
	"amb_fire", "amb_cave", "amb_rain"]
const GEN_PATH := "res://scripts/audio/elevenlabs_files.gd"


## Lista generada por tools/audio/process_audio.py (vacía si aún no existe).
static func generated() -> Dictionary:
	if not ResourceLoader.exists(GEN_PATH):
		return {}
	return (load(GEN_PATH).FILES as Dictionary).duplicate()


## sound -> Array of loaded streams (missing files are skipped).
static func load_all() -> Dictionary:
	var out := {}
	var all: Dictionary = FILES.duplicate()
	all.merge(load("res://scripts/data/voice_lines.gd").files())
	all.merge(generated(), true) # audio de ElevenLabs: sustituye a la grabación antigua del mismo nombre
	for name in all:
		var a := []
		for path in all[name]:
			if ResourceLoader.exists(path):
				var st = load(path)
				if st != null:
					if LOOPS.has(name):
						st.loop = true # ambientes en bucle (OGG sin costura)
					a.append(st)
		if not a.is_empty():
			out[name] = a
	return out
