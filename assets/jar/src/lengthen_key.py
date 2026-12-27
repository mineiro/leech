"""Lengthen the key strip downward, keeping its top edge, so its reflection runs down the
left wall to the foot instead of ending in a hard edge 70 px above it. Its power grows
with its area, so it is as bright as before. Also lift the contact card to meet the foot.

    blender -b jar.blend --python-exit-code 1 -P lengthen_key.py -- --save

Idempotent: it records what it did in custom properties and does nothing the second time.
"""
import sys
import bpy
from mathutils import Vector

EXTRA = 1.2       # Blender units added at the bottom
CONTACT_LIFT = 0.04

key = bpy.data.objects['Key • strip']
if not key.get('lengthened'):
    d = key.data
    axis = key.matrix_world.to_3x3() @ Vector((0.0, 1.0, 0.0))
    down = -axis if axis.z > 0 else axis
    old = d.size_y
    d.size_y = old + EXTRA
    d.energy = d.energy * d.size_y / old
    key.location = key.location + down.normalized() * (EXTRA / 2.0)
    key['lengthened'] = EXTRA
    print('key strip', round(old, 3), '->', round(d.size_y, 3), 'energy', round(d.energy, 2), 'at', [round(v, 3) for v in key.location])

contact = bpy.data.objects['Contact • 416–438']
if not contact.get('lifted') and abs(contact.location.z - (-2.311)) > 0.005:
    contact.location.z += CONTACT_LIFT
    print('contact lifted to', round(contact.location.z, 3))
contact['lifted'] = True

if '--save' in sys.argv:
    bpy.ops.wm.save_mainfile()
