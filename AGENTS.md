# AGENTS.md

Instrucciones para asistentes de IA (Codex, Cursor, Copilot, Claude Code…).

La guía técnica completa del proyecto está en **[CLAUDE.md](CLAUDE.md)**. Léela antes de editar. Lo más importante:

- El juego principal es `site/mundo.html`: un solo archivo con CSS, HTML y JavaScript, sin compilación. `site/index.html` y `site/arena3d.js` son la arena antigua y no se tocan.
- Todos los textos del juego y los comentarios van en **español**.
- Mantén el estilo compacto del código y haz cambios pequeños y precisos. No reformatees el archivo.
- Añade los tipos nuevos al **final** de `KINDS` (es el índice de red) y la generación nueva con `rnd()` al **final** del bloque de generación.
- `git pull` antes de empezar. Varias personas trabajan en el mismo archivo.
- Prueba con un servidor local (`serve.ps1` o `python -m http.server` dentro de `site/`) y la consola de admin del juego (`º` / `F2`, `/help`).
- El repositorio es público: nada de claves, tokens ni datos personales.
