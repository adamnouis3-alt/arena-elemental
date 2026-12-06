#!/usr/bin/env python3
"""Bakes the walkable floor of the landmark glTF models into data/landmark_walk.json.

Not part of the game at runtime; re-run after changing a landmark model:

    python3 tools/bake_landmark_walk.py

For every model (MODELS below) the triangles of the listed meshes are sampled densely and binned into a
grid of CELL model units (top-down, x/z of the model frame). Per cell:
  * candidate floors = up-facing surfaces (normal y >= NY_MIN) with head room: no geometry at all between
    floor + CLEAR_LO and floor + CLEAR_HI (world metres, converted with the model's game scale);
  * a flood fill from the entrance SEED cell walks to 4-neighbours whose candidate floor is within STEP
    world metres; the floor reached is the cell's walkable height.
Output per model: grid origin/size, cell size (model units) and F = walkable floor (model y, rounded to
0.01) or null for cells the flood did not reach, plus O = 1 for cells that hold any geometry (the runtime
puts wall circles on the edges between walkable cells and occupied, non-walkable ones) and H = the top of
the geometry in each cell (camera occlusion).
landmarks.gd reads this file (Landmarks.walk_data()).
"""
import json
import math
import os
import struct
import sys
from collections import deque

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "landmark_walk.json")

# scale = game metres per model unit (must match landmarks.gd TOWER_S / TOWN_S)
MODELS = {
    "torre": {
        "file": "assets/capitals/torre_oscura.gltf",
        "meshes": ["Muralla exterior y escalinata", "Torre del homenaje", "Torres de vigia"],
        "scale": 0.25,
        "cell": 4.0,
        "seed": (0.0, 146.0),
        "min_width": 2,
        # no cuts: the tower is exterior-only (the keep and the watchtowers stay whole; the walk ends in the
        # courtyard below the keep's stair). landmark_visual.gd still applies any "cuts" listed here.
        "cuts": [],
        "bake_cuts": [],
    },
    "salon": {
        "file": "assets/capitals/salon_colina.gltf",
        "meshes": ["Colina", "Dique y puerta", "Casas bajas", "Casas medias", "Casas altas", "Gran salon y escalera"],
        "obstacles": ["Casas bajas", "Casas medias", "Casas altas"],  # never floors (no walking on roofs)
        "scale": 0.42,
        "cell": 2.4,
        "seed": (2.0, 129.0),
        "cuts": [],
        "bake_cuts": [],
    },
}
NY_MIN = 0.6  # walkable slope (normal y)
CLEAR_LO = 0.45  # metres above a floor where geometry starts to count as an obstacle
CLEAR_HI = 2.0  # head room (metres)
STEP = 1.4  # largest height change between neighbour cells (metres)
BIN = 0.125  # occupancy bin (metres)


def load(path):
    g = json.load(open(path))
    b = open(os.path.join(os.path.dirname(path), g["buffers"][0]["uri"]), "rb").read()

    def acc(i):
        a = g["accessors"][i]
        bv = g["bufferViews"][a["bufferView"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        comp = {"VEC3": 3, "SCALAR": 1}[a["type"]]
        dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a["componentType"]]
        isz = np.dtype(dt).itemsize
        stride = bv.get("byteStride", isz * comp)
        n = a["count"]
        if stride == isz * comp:
            return np.frombuffer(b, dtype=dt, count=n * comp, offset=off).reshape(n, comp)
        raw = np.frombuffer(b, dtype=np.uint8, count=stride * n, offset=off).reshape(n, stride)
        return raw[:, : isz * comp].copy().view(dt).reshape(n, comp)

    return g, acc


def cut_mask(T, cuts, name):
    """True for the triangles removed by the cuts of mesh `name` (centroid tests)."""
    c = T.mean(axis=1)
    m = np.zeros(len(T), dtype=bool)
    for k in cuts:
        if k["mesh"] != name:
            continue
        if "cyl" in k:
            cx, cz, r = k["cyl"]
            m |= np.hypot(c[:, 0] - cx, c[:, 2] - cz) < r
        else:
            lo, hi = np.array(k["min"]), np.array(k["max"])
            m |= np.all((c >= lo) & (c <= hi), axis=1)
    return m


def tris_of(g, acc, names, cuts):
    """Triangles of the named meshes (cuts removed)."""
    out = []
    for node in g["nodes"]:
        if node.get("name") not in names or "mesh" not in node:
            continue
        assert "matrix" not in node and "translation" not in node and "rotation" not in node and "scale" not in node
        for p in g["meshes"][node["mesh"]]["primitives"]:
            P = acc(p["attributes"]["POSITION"]).astype(np.float64)
            I = acc(p["indices"]).reshape(-1).astype(np.int64)
            T = P[I].reshape(-1, 3, 3)
            out.append(T[~cut_mask(T, cuts, node["name"])])
    return np.concatenate(out)


def samples(T, step):
    """Dense barycentric samples of every triangle (spacing <= step). Returns points and per-point normal y."""
    e = np.maximum.reduce([np.linalg.norm(T[:, 1] - T[:, 0], axis=1), np.linalg.norm(T[:, 2] - T[:, 1], axis=1), np.linalg.norm(T[:, 0] - T[:, 2], axis=1)])
    nrm = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    ln = np.linalg.norm(nrm, axis=1)
    ok = ln > 1e-9
    T, e, nrm, ln = T[ok], e[ok], nrm[ok], ln[ok]
    ny = np.abs(nrm[:, 1]) / ln  # double-sided models: a floor may be wound either way
    n = np.clip(np.ceil(e / step).astype(np.int64), 1, 400)
    pts, nys = [], []
    for k in np.unique(n):
        sel = n == k
        u, v = np.meshgrid(np.arange(k + 1), np.arange(k + 1))
        m = (u + v) <= k
        a = (u[m] / k)[None, :, None]
        b = (v[m] / k)[None, :, None]
        Tk = T[sel]
        P = Tk[:, 0][:, None, :] * (1 - a - b) + Tk[:, 1][:, None, :] * a + Tk[:, 2][:, None, :] * b
        pts.append(P.reshape(-1, 3))
        nys.append(np.repeat(np.where(ny[sel] >= NY_MIN, ny[sel], 0.0), P.shape[1]))
    return np.concatenate(pts), np.concatenate(nys)


def bake(key, M):
    g, acc = load(os.path.join(ROOT, M["file"]))
    obst = set(M.get("obstacles", []))
    s, cell = M["scale"], M["cell"]
    P, ny = samples(tris_of(g, acc, set(M["meshes"]) - obst, M["cuts"] + M["bake_cuts"]), cell * 0.5)
    if obst:
        P2, _ = samples(tris_of(g, acc, obst, M["cuts"] + M["bake_cuts"]), cell * 0.5)
        P = np.concatenate([P, P2])
        ny = np.concatenate([ny, np.zeros(len(P2))])
    x0 = math.floor(P[:, 0].min() / cell) * cell
    z0 = math.floor(P[:, 2].min() / cell) * cell
    nx = int(math.floor((P[:, 0].max() - x0) / cell)) + 1
    nz = int(math.floor((P[:, 2].max() - z0) / cell)) + 1
    ci = np.clip(((P[:, 0] - x0) / cell).astype(np.int64), 0, nx - 1)
    cj = np.clip(((P[:, 2] - z0) / cell).astype(np.int64), 0, nz - 1)
    cidx = cj * nx + ci
    binm = BIN / s  # bin size in model units
    yb = np.floor(P[:, 1] / binm).astype(np.int64)
    occ = {}
    for c, b in np.unique(np.stack([cidx, yb], 1), axis=0):
        occ.setdefault(int(c), []).append(int(b))
    upk = np.unique(np.stack([cidx[ny > 0], yb[ny > 0]], 1), axis=0)
    ups = {}
    for c, b in upk:
        ups.setdefault(int(c), []).append(int(b))
    lo, hi = int(math.ceil(CLEAR_LO / BIN)), int(math.floor(CLEAR_HI / BIN))
    cand = {}
    for c, bins in ups.items():
        bins.sort()
        oc = sorted(occ[c])
        layers, cur = [], [bins[0]]
        for b in bins[1:]:
            if b - cur[-1] <= 2:
                cur.append(b)
            else:
                layers.append(cur)
                cur = [b]
        layers.append(cur)
        ok = []
        for L in layers:
            top = L[-1]
            if not any(top + lo <= o <= top + hi for o in oc):
                ok.append((L[0] + L[-1] + 1) * 0.5 * binm)
        if ok:
            cand[c] = ok
    sx, sz = M["seed"]
    seed = int((sz - z0) // cell) * nx + int((sx - x0) // cell)
    if seed not in cand:  # nearest cell with a floor
        seed = min(cand, key=lambda c: (c % nx - (sx - x0) / cell) ** 2 + (c // nx - (sz - z0) / cell) ** 2)
    F = {seed: min(cand[seed])}
    q = deque([seed])
    stepm = STEP / s
    while q:
        c = q.popleft()
        i, j = c % nx, c // nx
        for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            a, b = i + di, j + dj
            if a < 0 or b < 0 or a >= nx or b >= nz:
                continue
            n = b * nx + a
            if n in F or n not in cand:
                continue
            best = None
            for y in cand[n]:
                if abs(y - F[c]) <= stepm and (best is None or abs(y - F[c]) < abs(best - F[c])):
                    best = y
            if best is not None:
                F[n] = best
                q.append(n)
    if M.get("min_width", 1) > 1:
        # drop what is reached only through 1-cell (one wall-circle) pinches: the runtime puts circles on both
        # sides of such a gap, so it looks open but nobody fits through; the cells behind it are not walkable
        R = {seed}
        q = deque([seed])
        while q:
            c = q.popleft()
            i, j = c % nx, c // nx
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                a, b = i + di, j + dj
                n = b * nx + a
                if a < 0 or b < 0 or a >= nx or b >= nz or n in R or n not in F or abs(F[n] - F[c]) > stepm:
                    continue
                side = [(a + dj, b + di), (a - dj, b - di)]  # the neighbours across the way
                if not any(0 <= x < nx and 0 <= z < nz and z * nx + x in F and abs(F[z * nx + x] - F[n]) <= stepm for x, z in side):
                    continue
                R.add(n)
                q.append(n)
        # keep the cells next to the wide region (edge nubs, the pinch itself): no holes in a floor
        K = set(R)
        for c in R:
            i, j = c % nx, c // nx
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (j + dj) * nx + i + di
                if 0 <= i + di < nx and 0 <= j + dj < nz and n in F and abs(F[n] - F[c]) <= stepm:
                    K.add(n)
        F = {c: F[c] for c in K}
    if os.environ.get("BAKE_COL") and key == os.environ.get("BAKE_KEY", key):
        ci_ = int((float(os.environ["BAKE_COL"]) - x0) // cell)
        for j in range(nz):
            c = j * nx + ci_
            print("%7.1f F=%s cand=%s occ=%s" % (z0 + j * cell, F.get(c), [round(v, 1) for v in cand.get(c, [])], [round(b * binm, 1) for b in sorted(occ.get(c, []))][:30]), file=sys.stderr)
    if os.environ.get("BAKE_DEBUG"):
        for j in range(nz):
            row = ""
            for i in range(nx):
                c = j * nx + i
                if c in F:
                    row += "%X" % min(15, int(F[c] * s / 2))
                elif c in cand:
                    row += "abcdefghijklmnop"[max(0, min(15, int(max([y for y in cand[c] if y * s < 30] or [0]) * s / 2)))]
                elif c in occ:
                    row += "#"
                else:
                    row += " "
            print("%7.1f %s" % (z0 + j * cell, row), file=sys.stderr)
    out = {
        "x0": x0, "z0": z0, "nx": nx, "nz": nz, "cell": cell, "scale": s,
        "F": [round(F[c], 2) if c in F else None for c in range(nx * nz)],
        "O": [1 if c in occ else 0 for c in range(nx * nz)],
        # H = top of the geometry in the cell (model y, rounded up to 0.1), 0 when empty: the runtime pulls
        # the camera in front of solid mass (Landmarks.cam_blocked)
        "H": [math.ceil((max(occ[c]) + 1) * binm * 10) / 10 if c in occ else 0 for c in range(nx * nz)],
        "cuts": M["cuts"],
    }
    print(key, "grid", nx, "x", nz, "walkable", len(F), "occupied", len(occ), file=sys.stderr)
    return out


def main():
    data = {k: bake(k, M) for k, M in MODELS.items()}
    with open(OUT, "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print("wrote", OUT, file=sys.stderr)


if __name__ == "__main__":
    main()
