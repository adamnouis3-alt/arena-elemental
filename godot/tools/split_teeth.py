#!/usr/bin/env python3
"""Parte la dentadura de MakeHuman (CC0) en la de arriba y la de abajo para la boca del elfo.
Uso: python3 -I tools/split_teeth.py <carpeta teeth_base de makehuman_system_assets_cc0.zip>"""
import os, sys
import numpy as np
from PIL import Image

src, out = sys.argv[1], os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/elf_hero/teeth")
v, vt, faces = [], [], []
for line in open(os.path.join(src, "teeth_base.obj")):
    p = line.split()
    if not p:
        continue
    if p[0] == "v":
        v.append(p[1:4])
    elif p[0] == "vt":
        vt.append(p[1:3])
    elif p[0] == "f":
        faces.append([tuple(int(i) - 1 for i in c.split("/")[:2]) for c in p[1:]])


def upper(face):  # el plano de la mordida sube hacia atrás
    y = sum(float(v[a][1]) for a, _ in face) / len(face)
    z = sum(float(v[a][2]) for a, _ in face) / len(face)
    return y > 6.218 + 0.092 * min(1.0, max(0.0, (1.31 - z) / 0.37))


# cada diente entero va a un lado; solo la encía (la pieza grande) se corta por el plano
par = list(range(len(v)))


def root(a):
    while par[a] != a:
        par[a] = par[par[a]]
        a = par[a]
    return a


for f in faces:
    for a, _ in f[1:]:
        par[root(a)] = root(f[0][0])
parts = {}
for f in faces:
    parts.setdefault(root(f[0][0]), []).append(f)
sides = {True: [], False: []}
for fs in parts.values():
    if len(fs) > 200:
        for f in fs:
            sides[upper(f)].append(f)
    else:
        sides[sum(upper(f) for f in fs) * 2 > len(fs)] += fs


def smooth(fs):
    """Un paso de Catmull-Clark (los dientes traen 56 caras y se les notaban las aristas)."""
    P = [tuple(float(c) for c in p) for p in v]
    T = [tuple(float(c) for c in p) for p in vt]

    def mean(ps):
        return tuple(sum(c) / len(ps) for c in zip(*ps))

    centre = [mean([P[a] for a, _ in f]) for f in fs]
    edges, around, corners = {}, {}, {}
    for k, f in enumerate(fs):
        for i, (a, _) in enumerate(f):
            b = f[(i + 1) % len(f)][0]
            edges.setdefault((min(a, b), max(a, b)), []).append(k)
            around.setdefault(a, []).append(k)
    for (a, b), ks in edges.items():
        corners.setdefault(a, []).append((b, len(ks)))
        corners.setdefault(b, []).append((a, len(ks)))
    pos = {}
    for (a, b), ks in edges.items():
        pos["e", a, b] = mean([P[a], P[b]] + ([centre[k] for k in ks] if len(ks) == 2 else []))
    for a, ks in around.items():
        rim = [b for b, n in corners[a] if n == 1]
        if rim:  # borde abierto de la encía
            pos["v", a] = mean([P[a]] * 6 + [P[b] for b in rim[:2]])
            continue
        n = len(ks)
        face = mean([centre[k] for k in ks])
        mid = mean([mean([P[a], P[b]]) for b, _ in corners[a]])
        pos["v", a] = tuple((face[i] + 2 * mid[i] + (n - 3) * P[a][i]) / n for i in range(3))
    out_v, out_t, out_f, seen_v, seen_t = [], [], [], {}, {}

    def vert(key, p, uv):
        if key not in seen_v:
            seen_v[key] = len(out_v)
            out_v.append(p)
        uv = tuple(round(c, 6) for c in uv)
        if uv not in seen_t:
            seen_t[uv] = len(out_t)
            out_t.append(uv)
        return seen_v[key], seen_t[uv]

    for k, f in enumerate(fs):
        n = len(f)
        uvs = [T[b] for _, b in f]
        for i in range(n):
            a, prev, nxt = f[i][0], f[i - 1][0], f[(i + 1) % n][0]
            e1 = ("e", min(a, nxt), max(a, nxt))
            e0 = ("e", min(prev, a), max(prev, a))
            out_f.append([vert(("v", a), pos["v", a], uvs[i]), vert(e1, pos[e1], mean([uvs[i], uvs[(i + 1) % n]])),
                          vert(("f", k), centre[k], mean(uvs)), vert(e0, pos[e0], mean([uvs[i - 1], uvs[i]]))])
    return out_v, out_t, out_f


os.makedirs(out, exist_ok=True)
for key, name in ((True, "upper"), (False, "lower")):
    pv, pt, pf = smooth(sides[key])
    with open(os.path.join(out, name + ".obj"), "w") as o:
        o.write("# Dentadura de MakeHuman (teeth_base, CC0), www.makehumancommunity.org\n# generado con tools/split_teeth.py\n")
        o.writelines("v %.4f %.4f %.4f\n" % p for p in pv)
        o.writelines("vt %.5f %.5f\n" % p for p in pt)
        o.write("s 1\n")
        o.writelines("f " + " ".join("%d/%d" % (a + 1, b + 1) for a, b in f) + "\n" for f in pf)
    print(name, len(pv), "vertices", len(pf), "caras")
# el esmalte venía de varios grises (azulado delante): un solo marfil; la encía roja se queda
im = np.asarray(Image.open(os.path.join(src, "teeth.png")).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)
lum = im @ [0.30, 0.59, 0.11]
ivory = np.clip(lum * 0.42 + 156.0, 0, 255)[..., None] * [1.0, 0.945, 0.878]
enamel = np.clip((45.0 - (im[..., 0] - im[..., 1])) / 20.0, 0.0, 1.0) * np.clip((lum - 40.0) / 50.0, 0.0, 1.0)
im += (ivory - im) * enamel[..., None]
Image.fromarray(im.astype(np.uint8)).save(os.path.join(out, "teeth.jpg"), quality=92)
