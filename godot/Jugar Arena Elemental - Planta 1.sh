#!/usr/bin/env bash
set -euo pipefail
p="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
g="${GODOT_BIN:-$HOME/Documents/Codex/2026-12-05/h/outputs/Godot_v4.7.2-stable_linux.x86_64}"
if [[ ! -x "$g" ]]; then g="$(command -v godot)"; fi
# Do not read, overwrite or mount the official install's save/update data.
export XDG_DATA_HOME="${ARENA_VALLEY_DATA_HOME:-$p/.valley-user}"
mkdir -p "$XDG_DATA_HOME"
exec "$g" --path "$p" --rendering-method forward_plus --rendering-driver vulkan --maximized -- --valle "$@"
