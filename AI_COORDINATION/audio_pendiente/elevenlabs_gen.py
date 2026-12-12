"""Genera audio con la API de ElevenLabs a partir de una lista JSON (efectos y música).

La clave se lee de la variable ELEVENLABS_API_KEY (proceso o usuario de Windows); nunca se escribe ni se imprime.
Uso:  python -I tools/audio/elevenlabs_gen.py LISTA.json CARPETA_SALIDA [--only nombre,...]

Cada entrada de la lista:
  {"out": "weapons/swing_slash_0", "kind": "sfx", "prompt": "...", "dur": 1.2, "influence": 0.5, "loop": false}
  {"out": "music/menu/menu_theme", "kind": "music", "prompt": "...", "ms": 60000}
Se guarda el MP3 tal cual llega (CARPETA/out.mp3) y una línea en CARPETA/_log.jsonl con el coste que devuelve
la API (cabecera character-cost). Si el MP3 ya existe no se vuelve a pedir (no se gastan créditos dos veces).
"""
import json, os, sys, time, urllib.request, urllib.error

API = "https://api.elevenlabs.io/v1"


def key() -> str:
    k = os.environ.get("ELEVENLABS_API_KEY", "")
    if not k and sys.platform == "win32":
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as h:
                k = winreg.QueryValueEx(h, "ELEVENLABS_API_KEY")[0]
        except OSError:
            pass
    if not k:
        sys.exit("Falta ELEVENLABS_API_KEY")
    return k


def post(path: str, body: dict, k: str):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode(), method="POST",
                                 headers={"xi-api-key": k, "Content-Type": "application/json", "Accept": "audio/mpeg"})
    for intento in range(3):
        try:
            with urllib.request.urlopen(req, timeout=600) as r:
                return r.read(), dict(r.headers)
        except urllib.error.HTTPError as e:
            msg = e.read().decode(errors="replace")[:400]
            if e.code in (429, 500, 502, 503) and intento < 2:
                time.sleep(5 * (intento + 1))
                continue
            raise RuntimeError(f"HTTP {e.code}: {msg}")


def main():
    lista, dest = sys.argv[1], sys.argv[2]
    only = None
    if "--only" in sys.argv:
        only = set(sys.argv[sys.argv.index("--only") + 1].split(","))
    k = key()
    items = json.load(open(lista, encoding="utf-8"))
    log = open(os.path.join(dest, "_log.jsonl"), "a", encoding="utf-8") if os.path.isdir(dest) else None
    if log is None:
        os.makedirs(dest, exist_ok=True)
        log = open(os.path.join(dest, "_log.jsonl"), "a", encoding="utf-8")
    total = 0
    for it in items:
        if only and it["out"] not in only:
            continue
        if "--kind" in sys.argv and it["kind"] != sys.argv[sys.argv.index("--kind") + 1]:
            continue
        path = os.path.join(dest, it["out"] + ".mp3")
        if os.path.exists(path):
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if it["kind"] == "music":
            body = {"prompt": it["prompt"], "music_length_ms": int(it["ms"]), "model_id": "music_v1",
                    "force_instrumental": True}
            ep = "/music?output_format=mp3_44100_192"
        else:
            body = {"text": it["prompt"], "duration_seconds": min(30.0, max(0.5, float(it["dur"]))), # límites de la API
                    "prompt_influence": float(it.get("influence", 0.5)), "model_id": "eleven_text_to_sound_v2"}
            if it.get("loop"):
                body["loop"] = True
            ep = "/sound-generation?output_format=mp3_44100_192"
        try:
            data, hdr = post(ep, body, k)
        except Exception as e:
            print(f"FALLO {it['out']}: {e}", flush=True)
            log.write(json.dumps({"out": it["out"], "error": str(e)}) + "\n")
            continue
        open(path, "wb").write(data)
        cost = hdr.get("character-cost") or hdr.get("Character-Cost") or "?"
        try:
            total += int(cost)
        except ValueError:
            pass
        log.write(json.dumps({"out": it["out"], "kind": it["kind"], "cost": cost, "prompt": it["prompt"],
                              "model": body.get("model_id"), "date": time.strftime("%Y-%m-%d")}) + "\n")
        log.flush()
        print(f"ok {it['out']} ({len(data)//1024} KB, coste {cost})", flush=True)
    print(f"coste total de esta tanda: {total}")


if __name__ == "__main__":
    main()
