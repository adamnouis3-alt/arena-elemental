"""Normaliza y convierte el audio crudo de ElevenLabs (MP3) a los formatos del juego y escribe la lista de archivos.

python -I tools/audio/process_audio.py CRUDO GODOT_DIR
  sfx/<cat>/<nombre>_<i>.mp3 → godot/assets/audio/sfx/<cat>/<nombre>_<i>.wav  (efectos cortos; mono salvo la interfaz)
  ambience/<nombre>_<i>.mp3  → godot/assets/audio/ambience/<nombre>_<i>.wav   (sueltos: pájaros, búho, trueno…)
  ambience/amb_*.mp3         → godot/assets/audio/ambience/amb_*.ogg          (bucles largos)
  music/<cat>/<pista>.mp3    → godot/assets/audio/music/<cat>/<pista>.ogg

Nivel: efectos cortos al pico -1 dBFS (como los sintetizados de recipes.gd, 0,89) tras quitar el silencio inicial;
bucles a -20 LUFS y música a -16 LUFS (ganancia fija + limitador a -1,5 dBTP: sin bombeo ni saturación).
Los audios casi mudos (pico < -35 dBFS) no se convierten: se listan en CRUDO/_mudos.txt para volver a generarlos.
Al final escribe godot/scripts/audio/elevenlabs_files.gd (nombre de sonido -> archivos) que lee samples.gd.
"""
import os, re, subprocess, sys, json

FF = "ffmpeg"
## Generados pero sin nada en el juego que los toque aún (no hay pesca, ni capa de ropa, ni avisos genéricos).
UNUSED = {"fish_cast", "fish_catch", "cloth", "notify", "transition", "ui_cancel"}


def stats(path):
    r = subprocess.run([FF, "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=sample", "-f", "null", "-"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    txt = r.stderr
    i = re.findall(r"I:\s+(-?[\d.]+) LUFS", txt)
    p = re.findall(r"Peak:\s+(-?[\d.inf]+) dBFS", txt)
    lufs = float(i[-1]) if i else -70.0
    try:
        peak = float(p[-1]) if p else -99.0
    except ValueError:
        peak = -99.0
    return lufs, peak


def run(args):
    subprocess.run([FF, "-hide_banner", "-loglevel", "error", "-y"] + args, check=True)


def oneshot(src, dst, mono):
    # quita el silencio inicial y normaliza al pico de -1 dBFS; fundido corto al final contra chasquidos
    tmp = dst + ".tmp.wav"
    run(["-i", src, "-af", "silenceremove=start_periods=1:start_threshold=-50dB",
         "-ac", "1" if mono else "2", "-ar", "44100", tmp])
    _, peak = stats(tmp)
    gain = -1.0 - peak
    dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", tmp],
                               capture_output=True, text=True).stdout.strip() or 0)
    fade = min(0.03, dur * 0.2)
    run(["-i", tmp, "-af", f"volume={gain:.2f}dB,afade=t=out:st={max(0.0, dur - fade):.3f}:d={fade:.3f}",
         "-c:a", "pcm_s16le", dst])
    os.remove(tmp)


def long(src, dst, target, quality):
    lufs, _ = stats(src)
    gain = target - lufs
    run(["-i", src, "-af", f"volume={gain:.2f}dB,alimiter=limit=0.84:level=false:attack=5:release=80",
         "-ar", "44100", "-c:a", "libvorbis", "-q:a", str(quality), dst])


def main():
    raw, gd = sys.argv[1], sys.argv[2]
    mudos, files = [], {}
    for root, _, names in os.walk(raw):
        for n in sorted(names):
            if not n.endswith(".mp3"):
                continue
            src = os.path.join(root, n)
            rel = os.path.relpath(src, raw).replace("\\", "/")[:-4]
            if re.sub(r"_\d+$", "", os.path.basename(rel)) in UNUSED or "prueba" in rel:
                continue # sin mecánica que los use todavía: se quedan en el crudo
            _, peak = stats(src)
            if peak < -35.0:
                mudos.append(rel)
                continue
            top = rel.split("/")[0]
            if top == "music":
                dst_rel = f"assets/audio/{rel}.ogg"
                kind = "music"
            elif os.path.basename(rel).startswith("amb_"):
                dst_rel = f"assets/audio/{rel}.ogg"
                kind = "loop"
            else:
                dst_rel = f"assets/audio/{rel}.wav"
                kind = "shot"
            dst = os.path.join(gd, dst_rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            if not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(src):
                if kind == "music":
                    long(src, dst, -16.0, 6)
                elif kind == "loop":
                    long(src, dst, -20.0, 5)
                else:
                    oneshot(src, dst, mono=not rel.startswith("sfx/ui/"))
            if kind != "music":
                name = re.sub(r"_\d+$", "", os.path.basename(rel))
                files.setdefault(name, []).append("res://" + dst_rel)
    open(os.path.join(raw, "_mudos.txt"), "w").write("\n".join(mudos))
    # lista para samples.gd
    lines = ["## GENERADO por tools/audio/process_audio.py: no editar a mano. Audio original de ElevenLabs",
             "## (ver CREDITS_AUDIO.md): nombre de sonido de recipes.gd / sfx.gd -> variaciones. samples.gd lo mezcla",
             "## en FILES y estos sustituyen a los sintetizados y a las grabaciones antiguas del mismo nombre.",
             "extends RefCounted", "", "const FILES := {"]
    for name in sorted(files):
        lines.append(f'\t"{name}": {json.dumps(sorted(files[name]))},')
    lines.append("}")
    open(os.path.join(gd, "scripts/audio/elevenlabs_files.gd"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print(f"{sum(len(v) for v in files.values())} efectos en {len(files)} nombres; mudos: {len(mudos)}")
    for m in mudos:
        print("  mudo:", m)


if __name__ == "__main__":
    main()
