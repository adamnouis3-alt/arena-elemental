# Errores conocidos

- **Tirones al correr por el mundo:** fotogramas sueltos de 130–150 ms en v0.1.10 (`tools/bench_fps.gd`, tramo
  «carrera», 1080p, Ryzen 5 5500 + RTX 5060). Sin investigar aún. Probablemente carga o creación de cosas al
  acercarse a zonas nuevas.
- **Comprobado solo con capturas:** dash, vuelo, acrobacias de vuelo, guardia y aterrizaje se han revisado en
  capturas del juego (`tools/shot_moves.gd`, `tools/shot_poses.gd`); falta que alguien los juegue un rato.
- **`hero_clips.res` es binario:** si dos personas lo hornean a la vez, el último gana. Hornead con `only=` y
  avisad en AGENT_MESSAGES.md.

- **Atascos que quedan (medidos con `tools/ai_stuck.gd`, 2026-12-12):** algún caballo de patrulla/hueste (7,-57), un arquero
  elfo en modo «represalia» (`retaliation.gd` camina recto hacia el jugador; el rescate de `mobs.gd` lo libera a medias). Criaturas voladoras (wyvern, dragón negro) cuentan como «en el agua» al sobrevolar lagos
  (es el detector, no un fallo). El generador de la prueba no es determinista: repetir varias veces.
