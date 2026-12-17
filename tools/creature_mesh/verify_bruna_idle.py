"""Audit sparse game glTF of Bruna's optional idle without loading the scene."""
import json, struct, sys
import numpy as np
from pathlib import Path
buf=Path(sys.argv[1]).read_bytes()
length, kind=struct.unpack_from("<II",buf,12)
d=json.loads(buf[20:20+length])
b=buf[28+length:]
types={5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}
def bv(view,offset,count,dtype):
    return np.frombuffer(b,dtype=types[dtype],offset=d["bufferViews"][view].get("byteOffset",0)+offset,count=count)
def arr(i):
    a=d["accessors"][i]; n={"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]]
    v=bv(a["bufferView"],a.get("byteOffset",0),n*a["count"],a["componentType"]).reshape(-1,n).copy() if "bufferView" in a else np.zeros((a["count"],n),np.float32)
    if "sparse" in a:
        q=a["sparse"]; k=q["indices"]; vi=q["values"]
        idx=bv(k["bufferView"],k.get("byteOffset",0),q["count"],k["componentType"])
        vals=bv(vi["bufferView"],vi.get("byteOffset",0),q["count"]*n,a["componentType"]).reshape(-1,n)
        v[idx]=vals
    return v
morph=[]; pos=[]
assert len(d["meshes"][0]["primitives"])==4
assert d["nodes"][d["scenes"][0]["nodes"][0]]["rotation"]==[0.,1.,0.,0.]
for p in d["meshes"][0]["primitives"]:
    assert "COLOR_0" in p["attributes"]
    v=arr(p["attributes"]["POSITION"])
    targets=[arr(q["POSITION"]) for q in p["targets"]]
    pos.append(v); morph.append(targets)
    for i,t in enumerate(targets):
        assert abs(t[v[:,1]<.185]).max(initial=0)==0.,i
peaks=[float(max(np.linalg.norm(t[i],axis=1).max() for t in morph)) for i in range(4)]
assert .012<peaks[0]<.017 and .005<peaks[1]<.009
assert all(.008<x<.015 for x in peaks[2:])
an=d["animations"][0]
assert an["name"]=="breathing" and all(c["target"]["path"]=="weights" for c in an["channels"])
s=an["samplers"][0]
inp=arr(s["input"]); w=arr(s["output"]).reshape(-1,4)
all_verts=np.vstack(pos)
drift=0.
for row in w:
    q=np.vstack([v+sum(xs[i]*row[i] for i in range(4)) for v,xs in zip(pos,morph)])
    drift=max(drift,float(np.max(abs(q.min(0)-all_verts.min(0)))),float(np.max(abs(q.max(0)-all_verts.max(0)))))
assert drift<.0005, drift
assert np.max(abs(w[0]-w[-1]))==0
print(json.dumps({"peak_m":peaks,"frames":len(inp),"floor_vertex_drift_m":0.,"bounds_drift_m":drift,
                  "first_last_delta":0.,"tracks":"weights only","axis":"Godot -Z front","coat_surfaces":4},indent=2))
