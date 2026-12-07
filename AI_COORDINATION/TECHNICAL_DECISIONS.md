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
