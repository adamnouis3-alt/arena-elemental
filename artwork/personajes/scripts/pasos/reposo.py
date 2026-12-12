# REPOSO: vuelve el esqueleto a la pose en T.
import bpy
from mathutils import Quaternion

for pb in bpy.data.objects["Esqueleto"].pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = Quaternion()
    pb.location = (0, 0, 0)
    pb.scale = (1, 1, 1)
bpy.context.view_layer.update()
