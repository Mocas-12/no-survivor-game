"""Three asteroid meshes: cratered, chipped icospheres.  python tools/build_rocks.py  (needs bpy)"""
import math, random
from pathlib import Path
import bpy
from mathutils import Vector, noise
OUT = Path(__file__).resolve().parents[1] / 'assets/campaign/space'
for k in range(3):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1)
    ob = bpy.context.object; rng = random.Random(40 + k); off = Vector((k * 7.3, 2.1, 5.5))
    stretch = Vector((1, .62 + rng.random() * .25, .70 + rng.random() * .2))
    pits = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized(), .18 + rng.random() * .34) for _ in range(9)]
    cuts = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized(), .74 + rng.random() * .14) for _ in range(6)]
    for v in ob.data.vertices:
        d = v.co.normalized(); r = 1 + .30 * noise.noise(d * 1.3 + off) + .13 * noise.noise(d * 3.1 + off) + .05 * noise.noise(d * 7 + off)
        for c, s in pits:
            a = d.angle(c) / s
            if a < 1.4: r += (-.16 * s * 2 * (1 - a * a) if a < 1 else 0) + .05 * math.exp(-((a - 1) / .2) ** 2) * s * 2
        p = d * r
        for n, h in cuts:                       # fracture faces
            over = p.dot(n) - h
            if over > 0: p -= n * over * .88
        v.co = Vector((p.x * stretch.x, p.y * stretch.y, p.z * stretch.z))
    m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = .30
    bpy.ops.object.modifier_apply(modifier='d'); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    ob.name = 'Rock'; bpy.ops.export_scene.gltf(filepath=str(OUT / f'rock-{k}.glb'), export_format='GLB', use_selection=True, export_apply=True, export_materials='NONE')
    print('ROCK', k, len(ob.data.polygons))
