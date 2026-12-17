"""Volumen de las frases del elfo a 60 por segundo, para que tools/face_viewer.gd mueva la boca al compás.
Desde godot/:  python3 tools/face_voz.py   (escribe tools/face_voz.json; necesita ffmpeg)"""
import json, re, subprocess
import numpy as np

src = open('scripts/data/voice_lines.gd', encoding='utf-8').read()
block = src[src.index('"elfo": {'):src.index('"delfo": {')]
out = []
for text, clip in re.findall(r'"([^"]+)": "((?:line|cry)_\d+)"', block):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', f'assets/audio/sfx/elfo/{clip}.ogg', '-ac', '1', '-ar', '24000', '-f', 's16le', '-'], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.int16).astype(float) / 32768
    env = np.array([np.sqrt(np.mean(a[i:i + 400] ** 2)) for i in range(0, len(a), 400)])
    peak = np.percentile(env, 96)
    env = np.clip(env / max(peak, 1e-6), 0, 1)
    out.append({'clip': clip, 'text': text, 'peak': float(peak), 'env': [round(float(v), 3) for v in env]})
# fuerza de la frase frente a las demás: 0 la más floja, 1 la más gritada
db = np.log([max(o['peak'], 1e-6) for o in out])
for o, v in zip(out, (db - db.min()) / max(db.max() - db.min(), 1e-6)):
    o['force'] = round(float(v), 3)
    del o['peak']
json.dump(out, open('tools/face_voz.json', 'w'), ensure_ascii=False)
print(len(out), 'frases')
for o in out:
    print(f"  {o['force']:.2f}  {o['text']}")
