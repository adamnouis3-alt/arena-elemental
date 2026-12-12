# Audio pendiente de ElevenLabs (96 archivos, unos 2.450 créditos)

Lo que falta del sonido de *Beyond Reality: No Return*. Se acabaron los créditos de la cuenta del dueño a mitad de la
generación; la música y unos 230 efectos ya están hechos e integrados. Estilo: MMORPG de fantasía oscura.

Archivos de esta carpeta:
- `pendiente.json`: la lista exacta que hay que generar (ruta de salida, prompt en inglés, duración y bucle).
- `elevenlabs_gen.py`: el generador. Lee la clave de `ELEVENLABS_API_KEY`, nunca la imprime y no repite lo ya hecho.

**Licencia:** el juego se venderá en Steam. La cuenta de ElevenLabs que genere estos audios tiene que estar en un
**plan de pago con licencia comercial** cuando los genere. Apunta qué plan era.

## Prompt para tu Claude

Copia esto tal cual en tu Claude Code, con esta carpeta `audio_pendiente` en tu ordenador:

```
Necesito generar 96 efectos de sonido con la API de ElevenLabs para el juego de un amigo (Godot).
En la carpeta audio_pendiente tienes pendiente.json (la lista: ruta "out", "prompt", "dur" en segundos y
"loop" en los ambientes) y elevenlabs_gen.py (el generador). Responde en español y sin pegar código en el chat.

1. Comprueba que existe la variable de entorno ELEVENLABS_API_KEY sin mostrar su valor. Si no existe, explícame
   cómo crearla yo en Windows; no me pidas la clave en el chat.
2. Genera primero solo 3 para probar, en una carpeta nueva audio_generado:
   python -I elevenlabs_gen.py pendiente.json audio_generado --only sfx/ui/ui_hover_0,sfx/ui/ui_open_0,ambience/amb_wind
   Comprueba con ffmpeg que ninguno sale casi mudo (pico por debajo de -35 dBFS); si sale mudo, bórralo y
   regenéralo. Pásamelos para escucharlos y dime el coste que aparece en audio_generado/_log.jsonl.
   Espera mi visto bueno.
3. Con mi visto bueno genera el resto: python -I elevenlabs_gen.py pendiente.json audio_generado
   (salta lo ya hecho). Si algo falla por créditos, para y dímelo. Al acabar, vuelve a buscar mudos y
   regenera los que lo estén.
4. No cambies nombres ni carpetas de los archivos (el juego los busca por ese nombre) y no los conviertas ni
   normalices: eso se hace en el otro ordenador. No toques ningún repositorio.
5. Comprime audio_generado entera (los .mp3 y _log.jsonl) en audio_generado.zip y dime dónde está para mandarlo.
```

## Al recibir el zip (ordenador del dueño)

Descomprimir encima de `C:\Users\Usuario\Documents\arena_audio_raw` y pedirle a Claude que ejecute
`tools/audio/process_audio.py` (normaliza, convierte y registra), importe en Godot, pase las pruebas de audio y añada
en `godot/CREDITS_AUDIO.md` con qué cuenta y plan de ElevenLabs se generaron.

## Lista

| Sonido del juego | Carpeta | Archivos | Duración |
|---|---|---|---|
| `step_grass` | `sfx/movement` | 2: step_grass_2, step_grass_3 | 0.5 s |
| `step_stone` | `sfx/movement` | 4: step_stone_0, step_stone_1, step_stone_2, step_stone_3 | 0.5 s |
| `step_wood` | `sfx/movement` | 3: step_wood_0, step_wood_1, step_wood_2 | 0.5 s |
| `step_sand` | `sfx/movement` | 3: step_sand_0, step_sand_1, step_sand_2 | 0.5 s |
| `hoof` | `sfx/movement` | 4: hoof_0, hoof_1, hoof_2, hoof_3 | 0.5 s |
| `hoof_soft` | `sfx/movement` | 3: hoof_soft_0, hoof_soft_1, hoof_soft_2 | 0.5 s |
| `paw` | `sfx/movement` | 2: paw_0, paw_1 | 0.5 s |
| `trap_click` | `sfx/survival` | 1: trap_click_0 | 0.5 s |
| `flame` | `sfx/creatures` | 1: flame_1 | 2.5 s |
| `bite` | `sfx/creatures` | 2: bite_0, bite_1 | 0.8 s |
| `wyvern_screech` | `sfx/creatures` | 2: wyvern_screech_0, wyvern_screech_1 | 2.0 s |
| `spider_hiss` | `sfx/creatures` | 2: spider_hiss_0, spider_hiss_1 | 1.0 s |
| `spider_chitter` | `sfx/creatures` | 2: spider_chitter_0, spider_chitter_1 | 0.8 s |
| `goblin_grunt` | `sfx/creatures` | 2: goblin_grunt_1, goblin_grunt_2 | 0.6 s |
| `goblin_cry` | `sfx/creatures` | 2: goblin_cry_0, goblin_cry_1 | 1.0 s |
| `goblin_hurt` | `sfx/creatures` | 2: goblin_hurt_0, goblin_hurt_1 | 0.6 s |
| `goblin_death` | `sfx/creatures` | 1: goblin_death_0 | 1.0 s |
| `golem_rumble` | `sfx/creatures` | 2: golem_rumble_0, golem_rumble_1 | 1.8 s |
| `spectral_wail` | `sfx/creatures` | 2: spectral_wail_0, spectral_wail_1 | 2.0 s |
| `v_pain0` | `sfx/creatures` | 3: v_pain0_0, v_pain0_1, v_pain0_2 | 0.6 s |
| `v_pain_big0` | `sfx/creatures` | 2: v_pain_big0_0, v_pain_big0_1 | 0.9 s |
| `v_death0` | `sfx/creatures` | 1: v_death0_0 | 1.3 s |
| `v_effort0` | `sfx/creatures` | 2: v_effort0_0, v_effort0_1 | 0.5 s |
| `v_attack0` | `sfx/creatures` | 2: v_attack0_0, v_attack0_1 | 0.6 s |
| `v_cry0` | `sfx/creatures` | 1: v_cry0_0 | 1.2 s |
| `v_pain1` | `sfx/creatures` | 2: v_pain1_0, v_pain1_1 | 0.6 s |
| `v_pain_big1` | `sfx/creatures` | 1: v_pain_big1_0 | 0.9 s |
| `v_death1` | `sfx/creatures` | 1: v_death1_0 | 1.3 s |
| `v_effort1` | `sfx/creatures` | 1: v_effort1_0 | 0.5 s |
| `v_attack1` | `sfx/creatures` | 2: v_attack1_0, v_attack1_1 | 0.6 s |
| `v_cry1` | `sfx/creatures` | 1: v_cry1_0 | 1.2 s |
| `bird_chirp` | `ambience` | 3: bird_chirp_0, bird_chirp_1, bird_chirp_2 | 1.2 s |
| `bird_trill` | `ambience` | 2: bird_trill_0, bird_trill_1 | 1.8 s |
| `owl` | `ambience` | 1: owl_0 | 2.0 s |
| `drip` | `ambience` | 2: drip_0, drip_1 | 0.6 s |
| `thunder` | `ambience` | 2: thunder_0, thunder_1 | 5.0 s |
| `ui_click` | `sfx/ui` | 2: ui_click_1, ui_click_2 | 0.6 s |
| `ui_hover` | `sfx/ui` | 2: ui_hover_0, ui_hover_1 | 0.5 s |
| `ui_open` | `sfx/ui` | 2: ui_open_0, ui_open_1 | 0.8 s |
| `ui_close` | `sfx/ui` | 2: ui_close_0, ui_close_1 | 0.7 s |
| `ui_confirm` | `sfx/ui` | 1: ui_confirm_1 | 0.9 s |
| `radial_open` | `sfx/ui` | 1: radial_open_0 | 0.9 s |
| `equip` | `sfx/ui` | 2: equip_0, equip_1 | 0.9 s |
| `mail` | `sfx/ui` | 1: mail_0 | 1.2 s |
| `quest_complete` | `sfx/ui` | 1: quest_complete_0 | 3.0 s |
| `skill_unlock` | `sfx/ui` | 1: skill_unlock_0 | 2.0 s |
| `world_enter` | `sfx/ui` | 1: world_enter_0 | 4.0 s |
| `amb_wind` | `ambience` | 1: amb_wind | 20 s (bucle) |
| `amb_wind_cold` | `ambience` | 1: amb_wind_cold | 20 s (bucle) |
| `amb_wind_desert` | `ambience` | 1: amb_wind_desert | 20 s (bucle) |
| `amb_crickets` | `ambience` | 1: amb_crickets | 15 s (bucle) |
| `amb_water` | `ambience` | 1: amb_water | 15 s (bucle) |
| `amb_sea` | `ambience` | 1: amb_sea | 20 s (bucle) |
| `amb_fire` | `ambience` | 1: amb_fire | 10 s (bucle) |
| `amb_cave` | `ambience` | 1: amb_cave | 20 s (bucle) |
| `amb_rain` | `ambience` | 1: amb_rain | 15 s (bucle) |
