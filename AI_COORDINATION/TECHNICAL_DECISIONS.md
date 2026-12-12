# Decisiones técnicas

- **2026-12-07 · Anime Dash conserva los números de la referencia.** 0,2 s a 22 m/s (30 volando), 18 de aguante,
  0,7 s de espera: `tests/test_movement.gd` exige esa paridad. Lo nuevo es el perfil de salida (el último 35 %
  baja hasta la velocidad de movimiento, sin frenazo), la colisión en pasos de 0,3 m y el choque con criaturas.
  La voltereta del esquive desaparece (`roll_t` ya no se pone desde el dash; la voltereta al caer esprintando de
  `freerun.gd` sigue igual).
- **2026-12-07 · Pose propia para dash, acrobacias y caída libre.** El paquete UAL no trae clips de dash ni de
  volteretas aéreas; `hero_clips.gd` apaga su capa (`PROC_KEYS`, a 30/s) mientras duran y la pose procedural de
  `hero_model.gd` se ve entera. Si alguien hornea clips de dash o volteretas, se pueden usar en `pick()` en su lugar.
- **2026-12-07 · Acrobacias con su propio generador aleatorio** (`player_sim.gd _trng`), nunca `w.rnd`: el
  cooperativo genera el mismo mundo con la semilla compartida. Son visuales: no cambian la física del salto.
- **2026-12-07 · Cámara:** el seguimiento suaviza la posición del héroe, no la rotación (el ratón sigue directo).
  Todos los suavizados usan `1 - exp(-k·dt)`: igual a 30 que a 144 FPS. Choca con colisionadores de radio ≥ 0,8 m
  y cajas, no con troncos ni postes, para que no dé saltos al pasar junto a un árbol.
- **2026-12-07 · Efectos sin crear nodos al jugar** (`anime_move_fx.gd`): 3 imágenes residuales reutilizadas
  (`bake_mesh_from_current_skeleton_pose` sobre ArrayMesh propias), un único rectángulo de pantalla con shader para
  las líneas de velocidad y las partículas compartidas de `fx_particles.gd`.
- **2026-12-07 · Vuelo y acrobacias de vuelo con clips hechos en Blender.** `tools/blender/hero_moves.py` posa el
  esqueleto del paquete UAL (el mismo de `ual1.glb`) con IK de dos huesos por fotograma, guarda
  `assets/anim/anime/hero_moves.glb` y `tools/bake_hero_clips.gd` lo hornea al VRM como un paquete más (`"anime"`,
  `MAP1`): `fly_hover`, `fly_cruise`, `fly_fast`, `fly_takeoff`, `fly_brake`, `fly_land` y `ft_barrel`, `ft_drill`,
  `ft_flip`, `ft_turn`, `ft_impulse`. `hero_clips.gd` ya no apaga la capa al volar (`fly_clip`), inclina la
  cadera hacia el giro y cabecea con la velocidad vertical (`_fly_lean`). Las acrobacias de vuelo solo giran el
  modelo: posición, cámara y colisiones siguen igual.
- **2026-12-07 · Acrobacias de salto solo en el doble salto.** Las más vistosas pasan al vuelo (petición del
  usuario). El salto normal ya no hace ninguna.
- **2026-12-07 · Guardia propia con el arma en la mano (`armed_idle`)** en lugar de `sword_idle` (dejaba el brazo
  atrás y la hoja baja). Hecha con `_keyed` de `bake_hero_clips.gd` porque necesita la empuñadura exacta del arma.
