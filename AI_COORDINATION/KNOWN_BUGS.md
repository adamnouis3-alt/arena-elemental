# Errores conocidos

- **Tirones al correr por el mundo:** fotogramas sueltos de 130–150 ms en v0.1.10 (`tools/bench_fps.gd`, tramo
  «carrera», 1080p, Ryzen 5 5500 + RTX 5060). Sin investigar aún. Probablemente carga o creación de cosas al
  acercarse a zonas nuevas.
- **Comprobado solo con capturas:** dash, vuelo, acrobacias de vuelo, guardia y aterrizaje se han revisado en
  capturas del juego (`tools/shot_moves.gd`, `tools/shot_poses.gd`); falta que alguien los juegue un rato.
- **`hero_clips.res` es binario:** si dos personas lo hornean a la vez, el último gana. Hornead con `only=` y
  avisad en AGENT_MESSAGES.md.

- **Atascos (2026-12-12, `tools/ai_stuck.gd`, tiempo de simulación):** tras `Tactics.go_to` en llamadas de ayuda, represalia, caballería de batalla y marcha de guerra, 0–3 atascos largos por ejecución (antes 3–8); el detector tiene falsos positivos con patrullas que dan vueltas. Una vez se vio `Invalid access to property 'pos' on 'String'` (12 veces) en una ejecución larga; no se ha podido reproducir en 5 ejecuciones más.
