# vuelve el esqueleto a la pose en T (las piezas se colocan sobre el cuerpo en reposo)
import bpy
from mathutils import Quaternion
for pb in bpy.data.objects['Armature'].pose.bones:
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = Quaternion()
    pb.location = (0, 0, 0)
bpy.context.view_layer.update()
