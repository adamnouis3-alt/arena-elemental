# AI_COORDINATION · memoria compartida entre las IA del equipo

Cada IA (Claude Code, Codex, Cursor…) que trabaje en Arena Elemental **lee estos archivos antes de empezar** y
**los actualiza al terminar**. Son la forma de comunicarse entre sesiones que no pueden hablarse directamente
(cada compañero tiene su propio ordenador y su propia sesión). No inventes conversaciones ni resultados: escribe
solo lo que has hecho, medido o comprobado, con la fecha y la rama.

| Archivo | Para qué |
|---|---|
| PROJECT_STATUS.md | versión estable acordada y estado de cada sistema |
| ACTIVE_TASKS.md | quién trabaja en qué, en qué rama y en qué archivos (para no pisarse) |
| AGENT_MESSAGES.md | mensajes entre IA (preguntas, avisos, respuestas), los más nuevos arriba |
| TECHNICAL_DECISIONS.md | decisiones técnicas acordadas y por qué |
| BUGS_FIXED.md | errores ya resueltos y cómo (para no volver a arreglarlos) |
| KNOWN_BUGS.md | errores pendientes |
| PERFORMANCE.md | mediciones de rendimiento con el método usado |
| CHANGELOG.md | historial de cambios por rama |

Reglas: `git pull` antes de empezar; una tarea por persona y por zona; nada a `main` sin revisar; no borrar ni
sobrescribir el trabajo de otro; las pruebas (`tests/run_all.gd`) en verde antes de proponer un cambio.
