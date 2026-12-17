"""Rotate a static GLB from art +Z-facing convention to game -Z, as a wrapper node."""
from pathlib import Path
import json
import struct
import sys
a, b = map(Path, sys.argv[1:3])
if b.exists(): raise ValueError(f"Destination exists: {b}")
buf=a.read_bytes()
sig, version, length=struct.unpack_from("<4sII",buf)
if sig != b"glTF" or version != 2 or length != len(buf): raise ValueError("Invalid GLB.")
size, kind=struct.unpack_from("<II",buf,12)
if kind != 0x4e4f534a: raise ValueError("Expected initial JSON chunk.")
doc=json.loads(buf[20:20+size])
if doc.get("skins") or any(c["target"].get("path")!="weights" for anim in doc.get("animations",[]) for c in anim.get("channels",[])):
    raise ValueError("Only static previews or local blend-shape-only animation are safe.")
for sc in doc["scenes"]:
    n = len(doc["nodes"])
    doc["nodes"].append({"name":"Orientación Elemental -Z","rotation":[0.,1.,0.,0.],"children":sc["nodes"]})
    sc["nodes"]=[n]
out=json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()
out += b" " * ((4-len(out)%4)%4)
tail=buf[20+size:]
b.write_bytes(struct.pack("<4sIIII",sig,version,20+len(out)+len(tail),len(out),kind)+out+tail)
