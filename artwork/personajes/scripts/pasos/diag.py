# DIAGNÓSTICO de la física del pelo: en cada fotograma, el punto del pelo más lejos de la cabeza
import bpy, math, sys
sys.path.insert(0, bpy.path.abspath("//scripts"))
import fisica_pelo as fp

sc = bpy.context.scene
esq = bpy.data.objects["Esqueleto"]
pelo = bpy.data.objects["Pelo"]
sc.frame_set(1)
malos = []
for f in range(2, 61):
    sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = pelo.evaluated_get(dg)
    me = ev.to_mesh()
    H = esq.pose.bones["Head"].matrix
    c = H.translation
    lejos = max(((pelo.matrix_world @ v.co) - c).length for v in me.vertices)
    ev.to_mesh_clear()
    nan = [pb.name for pb in esq.pose.bones if pb.name.startswith("Pelo_") and any(math.isnan(x) for r in pb.matrix_basis for x in r)]
    if lejos > 0.45 or nan:
        malos.append((f, round(lejos, 2), nan[:3]))
print("FOTOGRAMAS MALOS:", malos[:10], "de", len(malos))
