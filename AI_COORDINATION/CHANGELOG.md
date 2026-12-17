# Historial de cambios

## Rama `mi-version` (local, sin subir) · sobre `be64d28`
- Plaza de inicio, fase 1 (2026-12-10): plaza circular de 34 m con pavimento de losas en anillos, anillos de bronce y
  estrella, monumento con fuente, arcos dorados y cristal azul flotante, 4 caminos empedrados, farolas con luz de
  noche, bancos, jardineras, robles y estandartes (`town.gd`, `town_plaza.gd`). El mundo generado no cambia; el zorro
  pasa junto a la fuente. Capturas: `tools/shot_plaza.gd`.
- Plaza de inicio, fase 2: 51 casas de entramado en dos filas con calle en anillo, 14 tiendas con toldo y letrero,
  8 puestos de mercado, ventanas iluminadas de noche (`town_houses.gd`). La aldea, los cofres y el agua no se tocan.
- Mejora visual (2026-12-10), en tres commits: dash, césped y árboles/ambiente. Dash solo de presentación
  (mecánica igual): inclinación con entrada y salida suaves, asentamiento al terminar, polvo/hojas/nieve según el
  suelo con mezcla normal (`dash_fx.gd`), dos residuales tenues, desenfoque radial suave en los bordes (sin líneas de
  velocidad, onda ni chispas) y FOV del pico 9° → 4°. Césped (`ground_cover.gd`): hierba con tonos naturales, matas
  altas, claros de tierra, flores silvestres, piedrecitas, plantas y helechos de bosque, viento con rachas; el terreno
  usa el mismo ruido y una paleta menos saturada. Árboles: copas con tamaño y forma propios y contorno irregular,
  temblor de hojas, abedules entre los de hoja ancha, contraluz, raíces cercanas, arbustos con hojas y viento, niebla
  ligera en el bosque y ambiente de día casi neutro. FPS igual (`tools/bench_fps.gd`); capturas y vídeos antes/después
  en `review/paisaje/` (`tools/shot_paisaje.gd`). La generación del mundo no cambia (RNG propio y ruido en shader).
- Carreras de guerrero (Skyrim + SAO) en lugar de la ninja y la de espadachín: tronco poco adelantado, brazos
  doblados alternando con las piernas, cabeza estable. Tres estilos con carrera y esprint mezclados por velocidad:
  sin arma, katana/daga (hoja atrás) y espada y demás armas (hoja baja delante). Ritmo por distancia medida (pie
  apoyado ≤0,15 m/s al correr en la sonda). El elfo del jugador corre con ellas por `shared_anim` (espada en la mano
  hacia delante, vaina si va envainada). Vídeo y medida: `tools/shot_carrera.gd` (antes `shot_ninja.gd`).
- Transiciones de marcha: al pasar de andar a trotar, a la carrera ninja o a la de espada (héroe) y de andar a
  trotar o cargar (elfo) se conserva el pie adelantado; antes el elfo reiniciaba el clip y en el fundido se cruzaban
  las piernas. Andar y trotar del héroe, a la velocidad medida de su zancada (resbalón 0,08 m/s en el juego).
- Animación compartida (`shared_anim.gd`): los clips del héroe se llevan por retargeting al esqueleto del elfo al
  cargar, sin duplicarlos. El elfo del jugador ya salta, cae, aterriza, rueda y vuela con ellos (antes reutilizaba
  correr y trotar); capa y pelo cuelgan durante esas poses, y codo, rodilla y antebrazo auxiliares
  siguen a su hueso como en los clips del elfo (sin pellizcos al agacharse). Prueba `test_shared_anim.gd`, vídeo `tools/shot_elfo_aire.gd`.
- Carrera ninja rehecha (`hero_moves.py`): dos ciclos con los mismos instantes de apoyo, trote rápido (5,5 m/s,
  zancada 1,7 m, 3,2 pasos/s, tronco a ~23°) y esprint (12,5 m/s, zancada 3,1 m, 4 pasos/s, tronco a ~44°, rodilla
  alta, talón al glúteo). Brazos atrás con codo suelto que se mecen contra las piernas con retraso, muñeca y dedos
  sueltos, clavícula que acompaña; cadera que gira y se ladea, hombros en contra, cabeza al frente (cuello y cabeza
  deshacen giro y cabeceo del pecho), rebote abajo en el apoyo y tobillo que se estira al despegar. `hero_clips.gd`
  los mezcla por velocidad (`ninja_mix`) en la misma fase y avanza la fase por distancia (`ninja_rate`, metros por
  ciclo medidos en el VRM con `tests/probe_stride.gd`): la zancada crece con la velocidad y el pie apoyado se mueve
  0,05–0,12 m/s a ritmo normal (antes el clip iba a 0,73× y resbalaba). Por debajo de 4,5 m/s, el trote del paquete.
  Vídeo y medida en el juego: `tools/shot_ninja.gd`.
- Pantalla «Personajes» (botón nuevo del menú, entre Continuar y Crear sala): tarjetas con retrato, nombre, nivel
  y raza, rombo dorado en el personaje en uso, vista 3D girable (arrastrar o ←/→) sobre un pedestal con círculo de
  runas, idle de cada cuerpo y transición anime al cambiar; Seleccionar / Volver, ↑/↓, Intro y Esc. Guarda con
  `ElfSkin.set_choice` (user://aspecto.cfg), así que F6, el selector del perfil y Opciones siguen a la par y la partida
  arranca con la elección. Retratos en `assets/ui/menu/avatar_*.png` (`tools/shot_personajes.gd retratos`), que
  también usa el avatar del perfil. La vista 3D solo existe con la pantalla abierta.
  `character_data.gd`: plantel, opciones del futuro creador (razas, género, rostro, peinado y color, ojos, piel,
  complexión, ropa inicial), validación y 4 ranuras en user://personajes.cfg; tarjeta «Crear personaje —
  Próximamente». Sin cambios de estadísticas, red ni partidas guardadas. Prueba: `test_characters.gd`.
- Sonido con ElevenLabs (estilo MMORPG de fantasía oscura): banda sonora original (menú «Beyond Reality» 3 min,
  4 pistas de exploración «Chill Fantasy» de 3,5 min, 3 de combate de 2 min) y ~230 efectos (armas, magia por
  elemento, pasos por superficie, supervivencia, criaturas e interfaz rúnica). PENDIENTE: 102 sonidos de la lista
  (bucles de ambiente, parte de la interfaz, voces v_*, goblins, arañas, wyvern, golem…) no se generaron por créditos
  agotados; siguen sintetizados. Se completan relanzando `elevenlabs_gen.py` (salta lo ya hecho) y `process_audio.py`. Generados con
  `tools/audio/elevenlabs_gen.py` (clave en `ELEVENLABS_API_KEY`, lista en `manifest_full.py`) y normalizados con
  `process_audio.py` (efectos WAV al pico -1 dBFS, ambientes OGG -20 LUFS en bucle, música OGG -16 LUFS). Se
  registran en `scripts/audio/elevenlabs_files.gd` (generado) y `samples.gd` los antepone al sintético y a las
  grabaciones antiguas del mismo nombre; el sintético ya no se mezcla con una grabación (`sfx.gd _sampled`).
  `music.gd`: deck de dos reproductores con fundido cruzado: tema del menú en bucle (`sfx.menu`, lo pone main.gd),
  exploración rotando sin repetir con silencios de 25–70 s, combate solo tras 1,5 s de peligro seguido, mínimo 14 s
  y salida 8 s después; streaming y pistas soltadas al apagarse; sin archivos vuelve al colchón sintetizado.
  Sonidos nuevos enganchados: `world_enter` (entrar al mundo), `portal` (cinemática), `ui_confirm` (Jugar),
  `ui_hover` (pasar por botones), `mail` (sección Correo), `radial_open` (Tab), `equip` (equiparse), `draw_weapon`
  / `sheath_weapon` (M), `skill_unlock`, `quest_complete` (entregar misión) y `crit` (golpe de gracia). Créditos y
  licencia en `CREDITS_AUDIO.md` (uso comercial solo con plan de pago de ElevenLabs). Prueba: `test_audio_files.gd`.
- Menú principal en 3D: `menu_stage.gd` (SubViewport transparente con su propio World3D, encima del cielo de
  `menu_backdrop.gd`): altar de losas con círculo de runas grabado que brilla, escalón, 8 menhires con runas,
  6 cristales que flotan con su luz, ~5500 briznas de hierba con viento, flores luminosas, líneas de energía en el
  suelo, motas y cámara que se mece. Sus nodos llevan `no_toon` (el conversor del estilo normal no los toca).
  Cinemática de Jugar: la cámara 3D (`dive`) va hasta el altar, sube una columna de luz y anillos de runas y baja en
  espiral dentro del círculo; tras el destello y la carga real, `main.play_arrival()` baja la cámara del juego desde
  el cielo hasta el héroe (2,6 s) con el mismo círculo de runas a sus pies (`arrival_fx.gd`).
- Ojos del dragón rehechos: párpados con grosor y parpadeo, iris con fibras y energía que fluye, pupila rasgada con
  borde ardiente que sigue al ratón, brillos húmedos y escamas (Voronoi) iluminadas por el ojo. GPU del menú a
  1080p: ~3 ms la vista principal + ~1,6 ms el suelo 3D (lo que limita los FPS es la CPU del mundo de detrás).
- HUD sin lista de inventario: solo aparece «+N Nombre (total)» al conseguir un objeto, durante 2,6 s, y se
  desvanece en 0,8 s (máx. 5 a la vez; si se recoge más del mismo, el aviso suma). Lo que ya había al cargar o
  al volver del menú no se anuncia. El inventario completo sigue en el menú I.
- Menú principal nuevo (sin galería de capturas): fondo animado por shader (`menu_backdrop.gd`: dragón entre nubes
  con dos ojos violeta que laten, montañas, castillo, cristales, niebla, partículas y círculo mágico), logo y botones
  Jugar / Continuar partida / Crear sala / Unirse / Opciones / Salir (`menu_button.gd`, con hover y pulsación),
  perfil (avatar, nombre, nivel, EXP), accesos rápidos (guía, amigos, notificaciones, ajustes), panel de Noticias
  (`menu_news.gd`, datos en `data/menu/noticias.json`) y Correo (`menu_mail.gd`, `data/menu/correo.json`, leídos y
  reclamados en `user://correo.cfg`; los mensajes actuales son DATOS DE PRUEBA y no entregan nada). Jugar lanza una
  cinemática (`menu_cinematic.gd`) que espera la carga real del mundo (`main.load_progress()`, sin barra falsa) y se
  puede saltar una vez cargado. Mientras el menú tapa la pantalla el 3D se dibuja al 25 % de resolución.
- Estilo gráfico «Clásico» quitado de Opciones: siempre el estilo normal (cel shading); ajustes antiguos se corrigen.
- HUD: con el estilo «Nuevo» del equipo ya no se dibujan encima las piezas del HUD clásico (misiones y barras
  duplicadas tras la fusión con 0.1.10).
- Carreras anime del héroe (tools/blender/hero_moves.py → hero_moves.glb → hero_clips.res): `run_unarmed_ninja`
  (torso muy adelantado, brazos atrás; sin arma, katana envainada o báculo) y `run_sword_anime` (hoja desenvainada
  atrás siguiendo el brazo, el otro brazo braceando). Sustituyen a jog/sprint del paquete al correr y esprintar;
  se reproducen a hs / RUN_V (7,4 m/s) con el pie apoyado fijo en el suelo (medido en juego a 5,4 m/s: ~0,2 m/s de
  resbalón). Mismo ciclo de piernas: al desenvainar o guardar corriendo solo cambian los brazos (fundido 0,32 s).
  Velocidades, combate y estadísticas sin tocar. Capturas `corre_*` y `esprint_*` en tools/shot_poses.gd.
- HUD rehecho con la segunda referencia: barras gruesas con «actual / máximo» dentro (EXP con el nivel dentro
  y el % a la derecha), armas en casillas numeradas, misiones con emblema, botón de plegar, actual y siguiente,
  placas de hora y de lugar, brújula con alas y barra de 8 habilidades con resplandor y tecla debajo. Letra sin
  serifa del sistema (Segoe UI).
- Menú I: pestañas principales Inventario (la antigua Mochila), Equipo, Habilidades, Misiones y Mapa, y las demás
  (Fabricar, Mascotas, Construcción, Atributos, Comercio) a la derecha. Equipo nuevo: estadísticas, retrato del
  héroe (SubViewport con cámara propia, solo se dibuja en esa pestaña), equipo puesto, mochila y ficha con
  Equipar / Comparar / Cerrar. Misiones: toda la historia. Mapa: el mundo con marcas y leyenda.
- HUD de fantasía oscura: minimapa circular (mundo pintado una vez en un hilo y guardado en
  `user://minimapa_v1.png`, norte arriba, santuario, guaridas, aldea, campamentos y mazmorras, flecha del
  jugador), placa con el nombre, panel de Salud / Maná / EXP con iconos y números (aguante, comida y agua en una
  fila fina), panel «Armas Equipadas» (principal, secundaria · X, reserva), barra de 8 casillas con iconos propios
  y su número, panel «Misiones» (actual con progreso y las dos siguientes) y placa de hora y lugar. Letra con
  serifa del sistema (Palatino / Book Antiqua / Georgia). Archivos nuevos `hud_style.gd`, `hud_minimap.gd`;
  `hud.gd` conserva todos sus campos y textos (pruebas de test_ui intactas, 10 comprobaciones nuevas).

## Rama `mi-version` (subida a `main` el 2026-12-09) · sobre v0.1.10 (`f6f00cd`)
- Anime Dash en lugar de la voltereta (C): cuerpo lanzado hacia delante, salida suave a la carrera, no atraviesa
  muros ni criaturas, invulnerable mientras dura. Impulso aéreo con su propia pose.
- Acrobacias aéreas ocasionales al saltar corriendo, en el doble salto o al encadenar con un dash o un aterrizaje:
  giro lateral, voltereta, giro de 360°, postura de combate e impulso con estela.
- Caída libre larga con brazos abiertos; aterrizajes con polvo y onda de impacto los fuertes.
- Cámara: seguimiento suave, FOV al esprintar y en el dash, hundimiento al aterrizar, choque con rocas y edificios.
- Efectos: imágenes residuales, líneas de velocidad, estela de viento.
- `tools/bench_fps.gd`: banco de FPS.
- Pose del dash corregida (zancada baja, no patada); imágenes residuales más tenues y tomadas ya en la pose.
  `tools/shot_moves.gd`: capturas del dash, las acrobacias y la caída libre.
- Vuelo nuevo con animaciones de esqueleto hechas en Blender: estacionario, lento y rápido distintos, despegue,
  frenada y llegada al suelo; el cuerpo se inclina en los giros y cabecea al subir o bajar.
- Acrobacias de vuelo ocasionales (tonel, taladro, voltereta, giro acrobático, impulso anime). El salto normal ya
  no hace acrobacias; el doble salto conserva tres.
- Guardia con el arma en la mano corregida (`armed_idle`): brazos delante, la hoja hacia delante, respiración y
  cambio de peso. Al saltar los brazos siguen el salto; al aterrizar parado se ve `jump_land`.
- Herramientas: `tools/blender/hero_moves.py`, `tools/shot_poses.gd` (capturas de poses en el juego).
- Quieto sin arma: reposo relajado de Blender (`idle_relaxed`): peso en una pierna, hombros sueltos, codos algo
  doblados, manos un poco delante, respiración. La mano izquierda ya no busca el mango de un arma envainada
  (brazo detrás del cuerpo); el cambio a dos manos se funde en ~0,2 s.
- Guardia con katana propia de Blender (`armed_idle`): a una mano, hoja al costado apuntando al frente, mano
  izquierda abierta delante, rodillas dobladas.
- Combate en vuelo con hoja: siete clips de Blender (tajo horizontal, diagonal ascendente y descendente, giro de
  360°, estocada con impulso, voltereta fuerte y combo de tres). `hero_clips.gd` AIR_SWING / AIR_COMBO; el golpe
  del clip coincide con el impacto de melee.gd; al acabar vuelve al vuelo. Estela de la hoja y ráfagas de viento
  (`anime_move_fx.gd`).
- 2026-12-17 Claude (0.1.14): fusión del trabajo local (elfa nueva: cara, pelo, andares, espada) con main 0.1.13. Planta 2 rehecha: mapa básico de 640 m como la planta 1 con solo las tres ciudades japonesas (norte, este y oeste), sin mar, ríos ni territorios; cerezos y arces; sin la plaza europea. Teletransporte (`teleport_portal.gd`) en el centro de cada planta en lugar del gólem. Movimiento, andar y correr son los de la elfa (Mayús corre, Z agacha); menú del repo. Pendiente: pruebas de vuelo sin botas y escalón de 0,4 m.
