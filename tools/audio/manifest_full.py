"""Lista completa de audio del juego para ElevenLabs (estilo MMORPG de fantasía oscura).

python -I tools/audio/manifest_full.py SALIDA.json  → escribe la lista que lee elevenlabs_gen.py.
Cada sonido usa el nombre de recipes.gd / samples.gd que sustituye; "out" = carpeta/nombre_variación.
"""
import json, sys

S = "dark fantasy MMORPG game sound effect, "
# nombre: (carpeta, variaciones, duración s, descripción)
SFX = {
 # --- armas
 "swing_slash": ("weapons", 3, 0.8, "fast katana sword slash whoosh through air, sharp steel ring, close, single swipe"),
 "swing_light": ("weapons", 3, 0.6, "very quick dagger swipe, thin light whoosh, close, single fast cut"),
 "swing_over": ("weapons", 2, 1.0, "overhead sword chop swung downward, heavy air whoosh, close, single strike"),
 "swing_stab": ("weapons", 3, 0.7, "spear thrust, short sharp air pierce whoosh, close, single stab"),
 "swing_heavy": ("weapons", 3, 1.1, "huge two-handed greatsword or battle axe swing, deep heavy whoosh with weight, close"),
 "feint": ("weapons", 2, 0.6, "short aborted sword feint, quick half whoosh and leather creak, close"),
 "hit_flesh": ("weapons", 3, 0.7, "sword cutting into flesh, wet meaty slash impact, close, no voice"),
 "hit_pierce": ("weapons", 2, 0.6, "blade stabbing into body, short wet pierce thud, close"),
 "hit_blunt": ("weapons", 2, 0.6, "heavy punch or club hit on body, dull thump, close"),
 "hit_mail": ("weapons", 2, 0.7, "sword striking chainmail armor, jangling metal rings impact, close"),
 "hit_plate": ("weapons", 3, 0.8, "sword striking steel plate armor, loud metallic clang with ring, close"),
 "hit_plate_blunt": ("weapons", 2, 0.8, "heavy mace hitting steel plate armor, deep dented metal bang, close"),
 "hit_stone": ("weapons", 2, 0.8, "weapon striking a stone golem body, cracking rock impact with debris, close"),
 "hit_ghost": ("weapons", 2, 0.9, "blade passing through a ghost, hollow ethereal whoosh with spectral shimmer"),
 "glance": ("weapons", 2, 0.6, "sword glancing off armor, scraping metal skid, close"),
 "block": ("weapons", 3, 0.8, "sword blocking another sword, loud steel clash with sparks, close"),
 "parry": ("weapons", 3, 0.9, "sharp sword parry, bright ringing steel clang, close"),
 "parry_perfect": ("weapons", 2, 1.4, "perfect parry, crisp high steel ring with a magical shimmer and slow-motion whoosh"),
 "gbreak": ("weapons", 2, 1.0, "guard break, heavy metal shield knocked aside with a crunching clang"),
 "shield_block": ("weapons", 2, 0.8, "weapon hitting a wooden shield with iron rim, heavy thud and clank, close"),
 "kick": ("weapons", 2, 0.5, "armored boot kick to body, solid thump, close"),
 "sever": ("weapons", 2, 0.9, "brutal sword cleave severing a limb, wet heavy chop, close"),
 "fall": ("weapons", 2, 1.0, "armored body collapsing onto the ground, heavy thud with metal rattle"),
 "stun": ("weapons", 1, 1.2, "stun hit, dull ringing daze tone with a short wobble"),
 "crit": ("weapons", 2, 0.9, "critical hit, powerful sharp slash impact with a bright metallic accent and deep punch"),
 "draw_weapon": ("weapons", 2, 1.0, "drawing a steel sword from a leather scabbard, sliding metal ring, close"),
 "sheath_weapon": ("weapons", 2, 0.9, "sliding a sword back into its scabbard ending with a click, close"),
 "bow_draw": ("weapons", 2, 1.2, "pulling back a wooden longbow string, creaking tension, close"),
 "bow_release": ("weapons", 2, 0.6, "longbow string release and arrow shot, twang and whip, close"),
 "arrow_fly": ("weapons", 2, 1.0, "arrow flying past, fast whistling whoosh"),
 "arrow_hit": ("weapons", 2, 0.6, "arrow hitting a body, short thunk impact"),
 "throw_whoosh": ("weapons", 2, 0.7, "throwing a small weapon, spinning whoosh"),
 "thunk": ("weapons", 2, 0.6, "arrow sticking into wood, solid thunk with quiver"),
 "clatter": ("weapons", 2, 0.9, "metal weapon dropped on stone floor, clattering bounces"),
 "nock": ("weapons", 1, 0.5, "nocking an arrow on a bowstring, small wooden click"),
 "pickup_weapon": ("weapons", 2, 0.7, "picking up a metal sword, short steel scrape and grip"),
 # --- magia: lanzamiento e impacto con identidad por elemento
 "cast_fuego": ("magic", 2, 1.2, "casting a fireball spell, roaring flame whoosh launch"),
 "impact_fuego": ("magic", 2, 1.5, "fireball explosion impact, burst of flames and crackle"),
 "cast_rayo": ("magic", 2, 1.0, "casting a lightning bolt, sharp electric crackle zap launch"),
 "impact_rayo": ("magic", 2, 1.5, "lightning strike impact, loud electric crack and thunder snap"),
 "cast_hielo": ("magic", 2, 1.1, "casting an ice spell, crystalline frost shimmer and cold whoosh"),
 "impact_hielo": ("magic", 2, 1.3, "ice shard impact, shattering glassy ice burst"),
 "cast_veneno": ("magic", 2, 1.1, "casting a poison spell, bubbling acidic hiss launch"),
 "impact_veneno": ("magic", 2, 1.3, "poison splash impact, wet acidic splatter and sizzle"),
 "cast_oscuridad": ("magic", 2, 1.3, "casting a dark shadow spell, deep ominous void whoosh with whispers"),
 "impact_oscuridad": ("magic", 2, 1.5, "dark magic impact, heavy low void boom with eerie echo"),
 "cast_viento": ("magic", 2, 1.1, "casting a wind spell, swirling gust whoosh"),
 "impact_viento": ("magic", 2, 1.2, "wind blast impact, sharp gust burst with debris"),
 "cast_tierra": ("magic", 2, 1.2, "casting an earth spell, rumbling rock grinding launch"),
 "impact_tierra": ("magic", 2, 1.5, "earth spell impact, boulders smashing with ground rumble"),
 "cast_luz": ("magic", 2, 1.2, "casting a holy light spell, bright angelic shimmer and chime launch"),
 "impact_luz": ("magic", 2, 1.4, "holy light burst impact, radiant chime explosion with sparkle"),
 "spell_charge": ("magic", 2, 2.0, "charging an arcane spell, rising magical energy hum"),
 "spell_shield": ("magic", 2, 1.2, "magic barrier shield activating, resonant arcane dome hum"),
 "shield_hit": ("magic", 2, 0.7, "attack hitting a magic shield, shimmering energy ripple impact"),
 "set_element": ("magic", 1, 0.6, "switching magic element, short arcane rune click and glow"),
 "portal": ("magic", 2, 3.0, "magic portal opening, swirling arcane vortex with deep hum"),
 "fire_burst": ("magic", 1, 1.3, "sudden burst of fire, whoomp of flames"),
 "boom": ("magic", 2, 2.0, "large explosion, deep boom with debris"),
 # --- movimiento
 "step_grass": ("movement", 4, 0.4, "single footstep of a leather boot on grass, close"),
 "step_stone": ("movement", 4, 0.4, "single footstep of a leather boot on stone, close"),
 "step_wood": ("movement", 3, 0.4, "single footstep of a boot on wooden planks, close"),
 "step_snow": ("movement", 3, 0.5, "single footstep crunching in snow, close"),
 "step_sand": ("movement", 3, 0.4, "single footstep on soft sand, close"),
 "step_water": ("movement", 3, 0.5, "single footstep splashing in shallow water, close"),
 "jump": ("movement", 2, 0.5, "light jump, quick cloth and leather rustle push-off, close"),
 "land": ("movement", 2, 0.5, "landing on ground after a jump, soft boot thud, close"),
 "land_hard": ("movement", 2, 0.7, "hard landing from a high fall, heavy boot impact with armor rattle"),
 "roll": ("movement", 2, 0.8, "combat dodge roll on dirt, quick body tumble and cloth rustle"),
 "vault": ("movement", 1, 0.7, "climbing over a ledge, grip and body scrape effort, close"),
 "climb": ("movement", 2, 0.6, "climbing a rock wall, hand grip and gravel scrape"),
 "splash": ("movement", 2, 1.0, "body jumping into water, big splash"),
 "swim": ("movement", 3, 0.8, "swimming stroke in water, gentle splash"),
 "dash": ("movement", 2, 0.6, "fast anime dash, sharp air whoosh burst"),
 "whoosh_air": ("movement", 2, 0.7, "aerial double jump boost, magical air whoosh with light shimmer"),
 "cloth": ("movement", 2, 0.6, "leather armor and cloak rustle movement, close"),
 "hoof": ("movement", 4, 0.4, "single horse hoof step on dirt, close"),
 "hoof_soft": ("movement", 3, 0.4, "single horse hoof step on grass, soft, close"),
 "paw": ("movement", 2, 0.3, "soft animal paw step on dirt, close"),
 "saddle": ("movement", 1, 0.8, "mounting a horse, leather saddle creak"),
 "snort": ("movement", 2, 0.8, "horse snorting, close"),
 "neigh": ("movement", 2, 1.6, "horse neighing loudly"),
 "wingbeat": ("movement", 2, 1.0, "huge leathery dragon wing flap, powerful whoosh"),
 # --- supervivencia
 "chop": ("survival", 3, 0.6, "axe chopping into a tree trunk, solid wood thock, close"),
 "mine": ("survival", 3, 0.6, "pickaxe striking rock, sharp stone clink with chips, close"),
 "gather": ("survival", 2, 0.7, "picking herbs and plants from the ground, leafy rustle, close"),
 "craft": ("survival", 2, 1.5, "crafting an item at a workbench, tools clinking and a magical finishing chime"),
 "build": ("survival", 2, 1.0, "placing a wooden building piece, hammer knocks and wood thud"),
 "unbuild": ("survival", 1, 1.0, "dismantling a wooden structure, planks creaking and breaking apart"),
 "chest_open": ("survival", 2, 1.3, "opening an old wooden treasure chest, creaky hinges and latch click"),
 "door": ("survival", 2, 1.3, "heavy wooden door creaking open"),
 "key": ("survival", 1, 0.6, "old iron key turning in a lock, click"),
 "coin": ("survival", 3, 0.6, "gold coins clinking into a pouch, close"),
 "pickup": ("survival", 2, 0.5, "picking up an item, quick soft grab and leather pouch rustle"),
 "drink": ("survival", 2, 1.3, "drinking a potion from a glass vial, gulps and a soft magical sparkle"),
 "eat": ("survival", 2, 1.2, "eating food, crunchy bites and chewing, close"),
 "fish_cast": ("survival", 1, 1.2, "casting a fishing line, rod whoosh and reel click then small plop"),
 "fish_catch": ("survival", 1, 1.5, "catching a fish, reel spinning and splash out of water"),
 "rock_fall": ("survival", 1, 1.8, "rocks falling and tumbling down, crumbling rockslide"),
 "spikes": ("survival", 1, 0.8, "metal spike trap springing up, sharp mechanical snap"),
 "trap_click": ("survival", 1, 0.4, "pressure plate trap clicking, mechanical click"),
 "tame": ("survival", 1, 1.6, "taming a wild animal, warm magical bond chime with soft sparkle"),
 "conquest": ("survival", 1, 2.5, "fortress conquered, war drums hit and triumphant brass stab, epic"),
 "pounce": ("survival", 1, 0.8, "beast pouncing on someone, sudden heavy body lunge and growl"),
 "struggle": ("survival", 1, 1.2, "struggling against a beast on the ground, scuffling and grunts"),
 "mash": ("survival", 2, 0.5, "pushing a beast away, quick physical shove thump"),
 "bleed": ("survival", 2, 0.5, "dripping blood, small wet drip"),
 # --- criaturas
 "wolf_howl": ("creatures", 2, 3.0, "lone wolf howling in the distance at night"),
 "wolf_growl": ("creatures", 2, 1.2, "aggressive wolf growl and snarl"),
 "wolf_yelp": ("creatures", 2, 0.6, "wolf yelping in pain"),
 "wolf_death": ("creatures", 1, 1.3, "wolf dying whimper"),
 "wolf_bite": ("creatures", 2, 0.5, "wolf snapping jaws bite"),
 "bear_growl": ("creatures", 2, 1.5, "big brown bear growling aggressively"),
 "bear_swipe": ("creatures", 2, 0.8, "bear claw swipe whoosh"),
 "bear_hit": ("creatures", 2, 0.8, "bear grunting in pain"),
 "bear_death": ("creatures", 1, 2.0, "bear dying groan"),
 "boar_squeal": ("creatures", 2, 0.8, "wild boar squealing in pain"),
 "boar_grunt": ("creatures", 2, 0.8, "wild boar aggressive grunting"),
 "boar_charge": ("creatures", 1, 1.0, "wild boar snorting and charging"),
 "boar_death": ("creatures", 1, 1.2, "wild boar dying squeal"),
 "deer_alarm": ("creatures", 2, 0.8, "deer alarm bark call"),
 "deer_death": ("creatures", 1, 1.0, "deer dying bleat"),
 "dragon_growl": ("creatures", 2, 2.0, "huge black dragon low rumbling growl"),
 "dragon_hit": ("creatures", 2, 1.2, "giant dragon roaring in pain"),
 "dragon_death": ("creatures", 1, 3.5, "giant dragon dying roar fading into a final breath"),
 "flame": ("creatures", 2, 2.5, "dragon breathing a stream of fire, roaring flamethrower"),
 "inhale": ("creatures", 1, 1.2, "dragon taking a deep rumbling inhale before breathing fire"),
 "bite": ("creatures", 2, 0.8, "giant dragon jaws snapping shut, heavy bite"),
 "wyvern_screech": ("creatures", 2, 2.0, "wyvern screeching, piercing reptilian bird-like cry"),
 "spider_hiss": ("creatures", 2, 1.0, "giant spider hissing aggressively"),
 "spider_chitter": ("creatures", 2, 0.8, "giant spider chittering clicks"),
 "goblin_grunt": ("creatures", 3, 0.6, "small goblin creature grunting while attacking, raspy"),
 "goblin_cry": ("creatures", 2, 1.0, "goblin war cry shriek, nasty and high pitched"),
 "goblin_hurt": ("creatures", 2, 0.6, "goblin squeal of pain"),
 "goblin_death": ("creatures", 1, 1.0, "goblin dying screech"),
 "golem_rumble": ("creatures", 2, 1.8, "stone golem moving, deep grinding rock rumble"),
 "spectral_wail": ("creatures", 2, 2.0, "ghostly spectral wail, eerie haunting moan"),
 # voces del héroe (0) y de otras personas (1): sin palabras
 "v_pain0": ("creatures", 3, 0.6, "young male warrior grunt of pain, no words"),
 "v_pain_big0": ("creatures", 2, 0.9, "young male warrior loud cry of pain from a heavy hit, no words"),
 "v_death0": ("creatures", 1, 1.3, "young male warrior dying groan, no words"),
 "v_effort0": ("creatures", 2, 0.5, "young male warrior short effort grunt, no words"),
 "v_attack0": ("creatures", 2, 0.6, "young male warrior attack shout 'hah', no words"),
 "v_cry0": ("creatures", 1, 1.2, "young male warrior battle cry, no words"),
 "v_pain1": ("creatures", 2, 0.6, "adult male soldier grunt of pain, no words"),
 "v_pain_big1": ("creatures", 1, 0.9, "adult male soldier loud cry of pain, no words"),
 "v_death1": ("creatures", 1, 1.3, "adult male soldier dying groan, no words"),
 "v_effort1": ("creatures", 1, 0.5, "adult male soldier effort grunt, no words"),
 "v_attack1": ("creatures", 2, 0.6, "adult male soldier attack shout, no words"),
 "v_cry1": ("creatures", 1, 1.2, "adult male soldier battle cry, no words"),
 # --- sueltos de ambiente
 "bird_chirp": ("ambience", 3, 1.2, "single small forest bird chirp, distant, outdoors"),
 "bird_trill": ("ambience", 2, 1.8, "songbird trill in a forest, distant, outdoors"),
 "owl": ("ambience", 1, 2.0, "owl hooting at night in a forest, distant"),
 "drip": ("ambience", 2, 0.6, "single water drop dripping in a cave, echo"),
 "thunder": ("ambience", 2, 5.0, "distant rolling thunder rumble during a storm"),
 # --- interfaz: fantasía oscura con un toque de realidad virtual (runas y cristal)
 "ui_click": ("ui", 3, 0.6, "dark fantasy MMORPG button press, short stone tick with a soft low arcane ping, close, clear and audible"),
 "ui_hover": ("ui", 2, 0.4, "dark fantasy MMORPG menu navigation tick, tiny soft rune tap, clear and audible"),
 "ui_open": ("ui", 2, 0.8, "opening a dark fantasy game menu panel, soft arcane whoosh with a rune shimmer, clear"),
 "ui_close": ("ui", 2, 0.7, "closing a dark fantasy game menu panel, reverse arcane whoosh settling, clear"),
 "ui_confirm": ("ui", 2, 0.9, "dark fantasy RPG interface confirm sound, deep runic stone chime with a resonant low bell and a glowing arcane whoosh"),
 "ui_cancel": ("ui", 2, 0.7, "dark fantasy RPG interface cancel sound, low descending stone tone with a soft magical fizzle, clear"),
 "radial_open": ("ui", 1, 0.9, "radial ring menu opening, holographic arcane rune circle spinning up with crystal shimmer"),
 "equip": ("ui", 2, 0.9, "equipping armor or weapon in inventory, metal and leather clank with a rune glow"),
 "mail": ("ui", 1, 1.2, "new mail notification, wax seal letter rustle with a soft magical chime"),
 "notify": ("ui", 2, 0.9, "dark fantasy notification, gentle crystal bell ping with arcane shimmer"),
 "quest_complete": ("ui", 1, 3.0, "quest completed, epic dark fantasy MMORPG fanfare stinger with deep choir, bronze bell and arcane sparkle"),
 "skill_unlock": ("ui", 1, 2.0, "new skill unlocked, rising arcane rune energy with a resonant crystal bell"),
 "level_up": ("ui", 1, 3.0, "epic dark fantasy MMORPG level up sound, powerful deep choir swell with a ringing bronze bell and rising arcane energy burst"),
 "world_enter": ("ui", 1, 4.0, "entering a fantasy virtual world, deep magical portal whoosh rising into a bright crystal shimmer and soft choir"),
 "transition": ("ui", 2, 1.5, "screen transition, deep arcane whoosh sweep"),
}
# bucles de ambiente (sin costura)
AMB = {
 "amb_wind": (20, "gentle wind blowing through open grassland and trees, calm, steady"),
 "amb_wind_cold": (20, "cold howling wind on a frozen tundra, whistling, steady"),
 "amb_wind_desert": (20, "dry desert wind with blowing sand hiss, steady"),
 "amb_crickets": (15, "night insects and crickets chirping in a forest, steady"),
 "amb_water": (15, "gentle forest river stream flowing over rocks, steady"),
 "amb_sea": (20, "calm sea waves washing on a shore, steady"),
 "amb_fire": (10, "crackling campfire, close, steady"),
 "amb_cave": (20, "dark cave ambience, low hollow drone with distant drips, steady"),
 "amb_rain": (15, "steady rain falling on leaves and ground, steady"),
}
MUS = "Original instrumental soundtrack for a dark fantasy MMORPG, "
MUSIC = [
 ("music/menu/menu_beyond_reality", 180000, MUS + "main menu theme 'Beyond Reality'. Opens with a lonely, haunting piano melody in D minor, then low strings and a deep distant choir swell in, French horns state a memorable heroic but sorrowful theme, slow cinematic taiko and timpani hits, tolling distant bells, glass and crystal accents, subtle ambient synth shimmer. Grand, ancient, mysterious and elegant. Slow tempo around 72 BPM, huge reverb. Builds to a powerful choir climax in the middle and settles back to quiet piano at the end."),
 ("music/exploration/explore_01_moonlit_glade", 210000, MUS + "chill fantasy exploration music. Gentle solo piano and soft harp arpeggios, a wooden flute melody, warm string pads, distant ethereal voices, soft glass bells. Relaxing, magical, slightly melancholic, peaceful forest at dusk. Slow tempo around 66 BPM, airy and spacious, with quiet passages."),
 ("music/exploration/explore_02_ashen_road", 210000, MUS + "calm exploration music for wandering ancient ruins. Melancholic cello and piano duet, light harp, sparse celesta, ambient choir pad, gentle frame drum pulse. Nostalgic, mysterious, a little sad, beautiful. Tempo around 70 BPM, many soft pauses."),
 ("music/exploration/explore_03_crystal_lake", 210000, MUS + "serene exploration music by a crystal lake. Harp and music box style crystal bells, breathy alto flute melody, shimmering strings, soft female choir 'ah' far away, subtle ambient synth pad. Dreamy, magical and tender. Slow tempo around 62 BPM, spacious."),
 ("music/exploration/explore_04_northern_hills", 210000, MUS + "peaceful highland exploration music. Warm piano chords, Celtic-style whistle and flute melody, plucked harp, soft horns, gentle cinematic percussion. Hopeful but wistful, open landscapes and wind. Tempo around 76 BPM, calm and flowing."),
 ("music/combat/combat_01_steel_rush", 120000, MUS + "battle music against regular monsters, anime action style. Driving string ostinati, energetic taiko and cinematic drums, piano runs, brass hits, short choir accents. Fast tempo 150 BPM, intense but not epic boss music, tight and rhythmic."),
 ("music/combat/combat_02_blade_dance", 120000, MUS + "fast skirmish music, anime action RPG style. Galloping strings, staccato brass, rock-like cinematic drums, quick piano motif, bells. Energetic and agile, 160 BPM, exciting but light, not a boss theme."),
 ("music/combat/combat_03_ambush", 120000, MUS + "tense combat music for fighting wild beasts and goblins. Low pulsing strings, war drums, dark brass stabs, choir chants, metallic percussion. Urgent and aggressive, 140 BPM, focused, not overly epic."),
]


def build():
    out = []
    for name, (folder, n, dur, desc) in SFX.items():
        base = "ambience/" if folder == "ambience" else f"sfx/{folder}/"
        for i in range(n):
            pr = S + desc if folder != "ambience" else desc
            if n > 1:
                pr += f", variation {i + 1}"
            out.append({"out": f"{base}{name}_{i}", "kind": "sfx", "dur": dur, "influence": 0.6, "prompt": pr})
    for name, (dur, desc) in AMB.items():
        out.append({"out": f"ambience/{name}", "kind": "sfx", "dur": dur, "influence": 0.5, "loop": True,
                    "prompt": "seamless ambient background loop, " + desc + ", no music"})
    for path, ms, pr in MUSIC:
        out.append({"out": path, "kind": "music", "ms": ms, "prompt": pr})
    return out


if __name__ == "__main__":
    items = build()
    json.dump(items, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    sfx_s = sum(i["dur"] for i in items if i["kind"] == "sfx")
    mus_s = sum(i["ms"] for i in items if i["kind"] == "music") / 1000
    print(f"{len(items)} archivos, efectos {sfx_s:.0f} s (~{sfx_s*10:.0f} créditos), música {mus_s/60:.1f} min")
