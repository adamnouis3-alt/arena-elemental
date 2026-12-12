#!/usr/bin/env python3
# Genera las frases sin voz con ElevenLabs.  La clave se lee de ~/.config/elevenlabs/key (nunca va al repositorio).
#   python3 tools/elevenlabs_voices.py --listar                       (voces de tu cuenta y sus ids)
#   python3 tools/elevenlabs_voices.py --raza elfo --voz ID [--salida carpeta] [--todo]
import argparse, csv, json, os, sys, urllib.request

API = "https://api.elevenlabs.io/v1"
HERE = os.path.dirname(os.path.abspath(__file__))


def call(path, key, body=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None,
                                 headers={"xi-api-key": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--listar", action="store_true")
    ap.add_argument("--raza")
    ap.add_argument("--voz")
    ap.add_argument("--salida", default="voces_nuevas")
    ap.add_argument("--todo", action="store_true", help="también las frases que ya tienen voz")
    a = ap.parse_args()
    kf = os.path.expanduser("~/.config/elevenlabs/key")
    if not os.path.exists(kf):
        sys.exit("Falta la clave en " + kf)
    key = open(kf).read().strip()
    if a.listar:
        for v in json.loads(call("/voices", key))["voices"]:
            print(v["voice_id"], v["name"])
        return
    if not (a.raza and a.voz):
        ap.error("hacen falta --raza y --voz")
    out = os.path.join(a.salida, a.raza)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(HERE, "voice_script.csv"), encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if row["raza"] != a.raza or (row["ya_con_voz"] and not a.todo):
                continue
            dst = os.path.join(out, "line_%02d.mp3" % int(row["n"]))
            if os.path.exists(dst):
                continue
            data = call("/text-to-speech/%s?output_format=mp3_44100_128" % a.voz, key,
                        {"text": row["frase"], "model_id": "eleven_multilingual_v2"})
            open(dst, "wb").write(data)
            print(dst, row["frase"])


if __name__ == "__main__":
    main()
