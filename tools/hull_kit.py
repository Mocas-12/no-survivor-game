"""Hard-surface kit for the v3 hulls (Blender 5.x / `pip install bpy`).

Every ship is built twice from one description:
  low  - closed armour, frames, guns and engines that ship in the game
  high - the same volumes plus rivets, vents, hatches, pipes and panel seams
The high version is baked onto the low one as albedo / ORM / normal textures.
Units: nose +Y, right +X, up +Z, a fighter is roughly nine units long.
"""
import math, random
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw, ImageFont

R = 6.4               # half-size of the planar panel map, in units
MAP = 2048
SLOTS = ['paint', 'paint2', 'accent', 'dark', 'metal', 'glass', 'burnt']


def lerp(a, b, t): return a + (b - a) * t


class Kit:
    def __init__(self, seed=1):
        self.rng = random.Random(seed)
        self.low = []      # (role, slot, verts, faces, smooth)
        self.high = []     # (slot, verts, faces, smooth)
        self.energy = []   # (role, verts, faces)
        self.plumes = []   # (role, centre, radius, length)
        self.role = 'Hull'
        self.detail = False

    # -- mesh sinks ---------------------------------------------------------
    def emit(self, slot, verts, faces, smooth=False):
        verts = [Vector(v) for v in verts]
        if slot == 'energy':
            self.energy.append((self.role, verts, faces)); return
        if not self.detail:
            self.low.append((self.role, slot, verts, faces, smooth))
        self.high.append((slot, verts, faces, smooth))

    # -- primitives ---------------------------------------------------------
    def box(self, c, s, slot='dark', ch=.0, rot=0.0, taper=1.0):
        """Box with chamfered top; `rot` turns it around Z, `taper` narrows the +Y end."""
        x, y, z = [v * .5 for v in s]
        ch = min(ch, x * .6, y * .6, z * 1.2)
        out = []
        for k, inset in ((-z, 0), (z - ch, 0), (z, ch)):
            for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                t = taper if sy > 0 else 1
                px, py = sx * (x * t - inset), sy * (y - inset)
                out.append((c[0] + px * math.cos(rot) - py * math.sin(rot), c[1] + px * math.sin(rot) + py * math.cos(rot), c[2] + k))
        rings = 3
        if ch <= 0: out = out[:4] + out[8:]; rings = 2
        faces = [(3, 2, 1, 0), tuple(range((rings - 1) * 4, rings * 4))]
        for r in range(rings - 1):
            for i in range(4):
                j = (i + 1) % 4
                faces.append((r * 4 + i, r * 4 + j, r * 4 + 4 + j, r * 4 + 4 + i))
        self.emit(slot, out, faces)

    def lathe(self, c, axis, profile, slot='metal', seg=16, squash=1.0, phase=0.0):
        """Revolve (radius, offset) pairs around 'y' or 'z' (offset runs along the axis)."""
        verts, faces = [], []
        for r, t in profile:
            for i in range(seg):
                a = math.tau * (i + phase) / seg
                u, v = math.cos(a) * r, math.sin(a) * r
                verts.append((c[0] + u, c[1] + t, c[2] + v * squash) if axis == 'y' else (c[0] + u, c[1] + v * squash, c[2] + t))
        for k in range(len(profile) - 1):
            for i in range(seg):
                j = (i + 1) % seg
                q = (k * seg + i, k * seg + j, k * seg + seg + j, k * seg + seg + i)
                faces.append(q)
        faces.append(tuple(range(seg - 1, -1, -1)))
        faces.append(tuple((len(profile) - 1) * seg + i for i in range(seg)))
        self.emit(slot, verts, faces, seg > 8)

    def poly(self, pts, z0, z1, slot='paint', ch=.04):
        """Chamfered plate. z0 / z1 are heights or functions of (x, y)."""
        f0 = z0 if callable(z0) else (lambda x, y: z0)
        f1 = z1 if callable(z1) else (lambda x, y: z1)
        area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
        if abs(area) < 1e-4: return
        if area < 0: pts = pts[::-1]
        n = len(pts); inner = []
        for i in range(n):
            p, a, b = Vector(pts[i][:2]), Vector(pts[i - 1][:2]), Vector(pts[(i + 1) % n][:2])
            e1, e2 = (p - a), (b - p)
            if e1.length < 1e-5 or e2.length < 1e-5: inner.append(p); continue
            e1.normalize(); e2.normalize()
            n1, n2 = Vector((-e1.y, e1.x)), Vector((-e2.y, e2.x))
            m = n1 + n2
            if m.length < .2: inner.append(p + n1 * ch); continue
            m.normalize(); inner.append(p + m * min(ch / max(.35, m.dot(n1)), ch * 2.2))
        verts = [(p[0], p[1], f0(p[0], p[1])) for p in pts]
        verts += [(p[0], p[1], max(f0(p[0], p[1]) + .004, f1(p[0], p[1]) - ch * .8)) for p in pts]
        verts += [(p.x, p.y, max(f0(p.x, p.y) + .008, f1(p.x, p.y))) for p in inner]
        faces = [tuple(range(n - 1, -1, -1)), tuple(range(2 * n, 3 * n))]
        for r in (0, n):
            for i in range(n): faces.append((r + i, r + (i + 1) % n, r + n + (i + 1) % n, r + n + i))
        self.emit(slot, verts, faces)

    # profile of a hard-surface fuselage section, normalised to half width / top / bottom
    @staticmethod
    def section(x, y, w, top, bot, flat):
        mid = lerp(bot, top, .48); h = top - mid; d = mid - bot
        right = [(w * flat, top), (w * lerp(flat, 1, .62), top - h * .22), (w, mid + h * .28), (w, mid - d * .18), (w * .74, bot + d * .28), (w * .42, bot)]
        ring = [(x + a, y, b) for a, b in right] + [(x - a, y, b) for a, b in reversed(right)]
        return ring

    def loft(self, secs, slot='paint', x=0.0, smooth=False):
        """Sections: (y, half width, top, bottom[, flat ratio[, x shift]])."""
        verts, faces = [], []
        for s in secs:
            verts += self.section(x + (s[5] if len(s) > 5 else 0), s[0], s[1], s[2], s[3], s[4] if len(s) > 4 else .42)
        m = 12
        for k in range(len(secs) - 1):
            for i in range(m):
                j = (i + 1) % m
                faces.append((k * m + i, k * m + j, k * m + m + j, k * m + m + i))
        faces += [tuple(range(m)), tuple((len(secs) - 1) * m + i for i in range(m - 1, -1, -1))]
        self.emit(slot, verts, faces, smooth)

    @staticmethod
    def sample(secs, y):
        """Interpolate a section list at y (sections run in either direction)."""
        s = sorted(secs, key=lambda q: q[0])
        if y <= s[0][0]: q = s[0]; return (y,) + tuple(q[1:4]) + (q[4] if len(q) > 4 else .42,)
        for a, b in zip(s, s[1:]):
            if y <= b[0]:
                t = (y - a[0]) / max(1e-6, b[0] - a[0])
                fa, fb = (a[4] if len(a) > 4 else .42), (b[4] if len(b) > 4 else .42)
                return (y, lerp(a[1], b[1], t), lerp(a[2], b[2], t), lerp(a[3], b[3], t), lerp(fa, fb, t))
        q = s[-1]; return (y,) + tuple(q[1:4]) + (q[4] if len(q) > 4 else .42,)

    def armoured(self, secs, cuts, slots=('paint',), x=0.0, gap=.045, frame='dark', shell=.055):
        """Dark inner frame with separate armour shells: real gaps, not painted lines."""
        inner = [(s[0], max(.02, s[1] - shell), s[2] - shell, s[3] + shell * .4, s[4] if len(s) > 4 else .42) for s in secs]
        self.loft(inner, frame, x)
        ys = sorted([min(s[0] for s in secs)] + list(cuts) + [max(s[0] for s in secs)])
        for i, (a, b) in enumerate(zip(ys, ys[1:])):
            a2, b2 = a + (gap if i else 0), b - (gap if i < len(ys) - 2 else 0)
            knots = [a2] + sorted(s[0] for s in secs if a2 + .05 < s[0] < b2 - .05) + [b2]
            seg = []
            for j, y in enumerate(knots):
                q = self.sample(secs, y)
                seg.append(q)
            # small end chamfers so each shell catches light
            e = min(.05, (b2 - a2) * .2)
            def shrink(q, y): r = self.sample(secs, y); return (q, max(.012, r[1] - .035), r[2] - .035, r[3] + .02, r[4])
            seg = [shrink(a2, a2)] + [self.sample(secs, a2 + e)] + [s for s in seg[1:-1] if a2 + e + .02 < s[0] < b2 - e - .02] + [self.sample(secs, b2 - e)] + [shrink(b2, b2)]
            self.loft(seg, slots[i % len(slots)], x)

    # -- assemblies ---------------------------------------------------------
    def wing(self, side, st, chord=(0, .2, .66, 1), slots=('paint2', 'paint', 'paint'), gap=.035, under=True, raised=(0, .025, 0)):
        """Stations: (x, lead y, trail y, z centre, thickness). Cells become separate plates."""
        def at(x):
            for a, b in zip(st, st[1:]):
                if x <= b[0] or b is st[-1]:
                    t = (x - a[0]) / (b[0] - a[0]); return [lerp(a[i], b[i], t) for i in range(1, 5)]
        def surf(x, y, up):
            x = abs(x); x = min(max(x, st[0][0]), st[-1][0]); l, tr, z, th = at(x)
            v = min(1, max(0, (l - y) / max(1e-4, l - tr)))
            prof = (4 * v * (1 - v)) ** .5 * lerp(1.0, .62, v) if up else (4 * v * (1 - v)) ** .5 * .55
            return z + (th * .5 * (.3 + .7 * prof) if up else -th * .5 * (.3 + .7 * prof))
        if under:
            out = [(side * s[0], s[1] - .05) for s in st] + [(side * s[0], s[2] + .05) for s in reversed(st)]
            for a, b in zip(st, st[1:]):
                q = [(side * a[0], a[1] - .05), (side * b[0], b[1] - .05), (side * b[0], b[2] + .05), (side * a[0], a[2] + .05)]
                self.poly(q, lambda x, y: surf(x, y, False), lambda x, y: surf(x, y, True) - .05, 'dark', .01)
        n = 0
        for a, b in zip(st, st[1:]):
            for k in range(len(chord) - 1):
                xa, xb = a[0] + (gap if a is not st[0] else 0), b[0] - gap * (b is not st[-1])
                if xb - xa < .04: continue
                q = []
                for x, order in ((xa, (chord[k], chord[k + 1])), (xb, (chord[k + 1], chord[k]))):
                    l, tr, z, th = at(x)
                    for v in order:
                        y = lerp(l, tr, v)
                        if v == chord[k] and k: y -= gap
                        if v == chord[k + 1] and k < len(chord) - 2: y += gap
                        q.append((side * x, y))
                lift = raised[k % len(raised)]
                self.poly(q, lambda x, y: surf(x, y, True) - .07, lambda x, y, lift=lift: surf(x, y, True) + .02 + lift, slots[k % len(slots)], .035)
                n += 1
        self.last = (side, at, surf)
        return surf

    def edge(self, xa, xb, v=.10, w=.045):
        """Luminous strip that follows the last wing's real surface along a chord fraction."""
        side, at, surf = self.last
        for slot, g, lift in (('dark', w * .55, .035), ('energy', 0, .062)):
            q = []
            for x, sgn in ((xa, 1), (xb, 1), (xb, -1), (xa, -1)):
                l, tr, z, th = at(x); q.append((side * (x + (g if x == xb else -g)), lerp(l, tr, v) + sgn * (w * .5 + g)))
            self.poly(q, lambda x, y: surf(x, y, True) - .02, lambda x, y, k=lift: surf(x, y, True) + .02 + k, slot, .0)

    def iris(self, c, r0, r1, n=8, z=.0, w=.05):
        """Guide vanes and a retaining ring over a luminous core."""
        for i in range(n):
            a = math.tau * i / n
            self.box((c[0] + math.cos(a) * (r0 + r1) / 2, c[1] + math.sin(a) * (r0 + r1) / 2, c[2] + z), (r1 - r0, w, w * 1.4), 'dark', .0, a)
        self.lathe((c[0], c[1], c[2] + z), 'z', [(r0 * 1.12, -w * .4), (r0 * 1.12, w * .8), (r0 * .7, w * 1.1)], 'metal', 12)

    def engine(self, side, x, y, r=.45, length=2.2, z=.05, slots=('paint', 'dark', 'paint2'), glow=True, squash=.92):
        """Segmented cowling, ribbed collar, nozzle petals, burnt throat and plasma core."""
        c = (side * x, y, z)
        L = length
        self.lathe(c, 'y', [(r * .50, L), (r * .78, L * .93), (r * .98, L * .72), (r * 1.0, L * .60)], slots[0], 18, squash)
        self.lathe(c, 'y', [(r * .90, L * .62), (r * .90, L * .52)], 'dark', 18, squash)
        self.lathe(c, 'y', [(r * 1.0, L * .56), (r * 1.06, L * .52), (r * 1.06, L * .30), (r * 1.0, L * .27)], slots[2], 18, squash)
        self.lathe(c, 'y', [(r * .90, L * .28), (r * .90, L * .0)], 'dark', 18, squash)
        for i in range(3):
            t = L * (.22 - i * .07)
            self.lathe(c, 'y', [(r * .99, t), (r * 1.01, t - L * .012), (r * 1.01, t - L * .028), (r * .99, t - L * .04)], 'metal', 18, squash)
        self.lathe(c, 'y', [(r * .96, L * .02), (r * 1.0, -.02 * L), (r * .84, -.17 * L), (r * .74, -.17 * L), (r * .66, -.05 * L)], 'burnt', 18, squash)
        if glow:
            self.lathe(c, 'y', [(r * .62, -.10 * L), (r * .66, -.175 * L), (r * .50, -.215 * L)], 'energy', 14, squash)
            self.plumes.append((self.role, (c[0], c[1] - .15 * L, c[2] + r * .1), r, L))
        self.detail = True
        for i in range(18):
            a = math.tau * i / 18
            self.box((c[0] + math.cos(a) * r * .93, c[1] - .08 * L, c[2] + math.sin(a) * r * .93 * squash), (.03, .13 * L, .03), 'dark')
        for i in range(5):
            self.box((c[0], c[1] + L * (.33 + i * .042), c[2] + r * 1.05 * squash), (r * .75, L * .016, .03), 'dark')
        for sx in (-1, 1):
            self.pipe([(c[0] + sx * r * .62, c[1] + L * .02, c[2] + r * .74), (c[0] + sx * r * .66, c[1] + L * .2, c[2] + r * .72), (c[0] + sx * r * .66, c[1] + L * .30, c[2] + r * .76)], .03, 'metal')
        self.detail = False

    def pipe(self, pts, r=.03, slot='metal', seg=6):
        verts, faces = [], []
        pts = [Vector(p) for p in pts]
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            u = d.cross(Vector((0, 0, 1)));  u = u.normalized() if u.length > .01 else Vector((1, 0, 0))
            v = u.cross(d).normalized()
            for j in range(seg):
                a = math.tau * j / seg; verts.append(p + u * math.cos(a) * r + v * math.sin(a) * r)
        for i in range(len(pts) - 1):
            for j in range(seg):
                k = (j + 1) % seg; faces.append((i * seg + j, i * seg + k, i * seg + seg + k, i * seg + seg + j))
        faces += [tuple(range(seg - 1, -1, -1)), tuple((len(pts) - 1) * seg + j for j in range(seg))]
        self.emit(slot, verts, faces, True)

    def gun(self, x, y, z, length=1.8, r=.09, mount=True, tip='metal', shroud='dark'):
        """Breech, recoil jacket, fluted barrel and muzzle brake; y is the breech."""
        L = length
        if mount: self.box((x, y + L * .10, z - r * 1.1), (r * 4.2, L * .42, r * 2.4), 'dark', r * .7)
        self.box((x, y + L * .08, z + r * .2), (r * 3.2, L * .30, r * 3.0), 'paint2', r * .8)
        self.lathe((x, y, z), 'y', [(r * 1.55, L * .20), (r * 1.55, L * .46), (r * 1.25, L * .49)], shroud, 12)
        self.lathe((x, y, z), 'y', [(r, L * .45), (r, L * .88)], tip, 12)
        self.lathe((x, y, z), 'y', [(r * 1.2, L * .86), (r * 1.5, L * .885), (r * 1.5, L * .985), (r * 1.25, L), (r * .7, L), (r * .6, L * .97)], 'burnt', 12)
        self.detail = True
        for i in range(5): self.box((x, y + L * (.24 + i * .045), z + r * 1.5), (r * 1.3, L * .018, r * .5), 'burnt')
        for i in range(3): self.box((x, y + L * (.9 + i * .03), z + r * 1.45), (r * 1.6, L * .012, r * .3), 'dark')
        self.detail = False

    def turret(self, x, y, z, s=.5, barrels=2, length=1.3, heading=0.0):
        self.lathe((x, y, z), 'z', [(s * 1.06, -.12), (s * 1.06, .02), (s * .98, .05)], 'dark', 20)
        self.lathe((x, y, z), 'z', [(s * .86, .04), (s * .86, .10)], 'metal', 20)
        pts = [(-.62, -.72), (.62, -.72), (.80, -.1), (.55, .72), (-.55, .72), (-.80, -.1)]
        self.poly([(x + a * s, y + b * s) for a, b in pts], z + .08, z + .08 + s * .52, 'paint', s * .16)
        self.box((x, y - s * .25, z + .1 + s * .56), (s * .55, s * .42, s * .12), 'accent', s * .04)
        off = [0] if barrels == 1 else [-.30, .30]
        for o in off: self.gun(x + o * s, y + s * .35, z + .08 + s * .26, length, s * .125, False)

    def canopy(self, y0, y1, w, z, h, x=0.0, ribs=3):
        L = y1 - y0
        def ring(k, g): # tear-drop width/height along the canopy
            u = math.sin(math.pi * min(1, max(0, k)) ** .8) ** .6
            return max(.02, (w + g) * u), h * u
        ks = [0, .06, .18, .35, .55, .75, .9, 1]
        def sheet(g, dz, slot):
            verts, faces = [], []; m = 9
            for k in ks:
                a, b = ring(k, g)
                for j in range(m):
                    t = math.pi * j / (m - 1); verts.append((x + math.cos(t) * a, y0 + L * k + (g if k > .5 else -g) * abs(k - .5) * 2, z + dz + math.sin(t) * b))
            for i in range(len(ks) - 1):
                for j in range(m - 1): faces.append((i * m + j, i * m + m + j, i * m + m + j + 1, i * m + j + 1))
                faces.append((i * m + m - 1, i * m + 2 * m - 1, i * m + m, i * m))
            faces += [tuple(range(m)), tuple((len(ks) - 1) * m + j for j in range(m - 1, -1, -1))]
            self.emit(slot, verts, faces, slot == 'glass')
        sheet(.075, -h * .42, 'dark'); sheet(0, 0, 'glass')
        self.detail = True
        for i in range(ribs):
            k = .22 + i * .56 / max(1, ribs - 1); a, b = ring(k, 0)
            self.pipe([(x + math.cos(math.pi * j / 8) * a, y0 + L * k, z + math.sin(math.pi * j / 8) * b) for j in range(9)], .022, 'paint2')
        self.detail = False

    def fin(self, side, x, y0, y1, z, h, lean=.35, slot='paint2'):
        """Canted tail fin as a closed wedge."""
        t = .05
        base = [(y1, 0), (y0, 0), (y0 + (y1 - y0) * .62, h * .94), (y1 - .16, h)]
        verts = []
        for s in (-1, 1):
            for y, k in base: verts.append((side * (x + k * lean) + s * t * (1 - .6 * k / h), y, z + k))
        faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)]
        self.emit(slot, verts, faces)
        self.box((side * (x + h * .97 * lean), y0 + (y1 - y0) * .86, z + h * .97), (.055, .22, .07), 'energy')

    def lamp(self, c, s, rot=0.0): self.box((c[0], c[1], c[2] - .02), (s[0] + .05, s[1] + .05, .05), 'dark', .01, rot); self.box((c[0], c[1], c[2] + .012), (s[0], s[1], .035), 'energy', 0, rot)

    def vents(self, x, y, z, w, l, n=5, slot='metal'):
        """Framed louvre bank."""
        self.box((x, y, z), (w, l, .06), 'dark', .02)
        self.detail = True
        for i in range(n): self.box((x, y - l * .40 + l * .8 * i / max(1, n - 1), z + .035), (w * .78, l * .42 / n, .05), slot, .01)
        self.detail = False

    # -- surface dressing, high poly only ------------------------------------
    def dress(self, count=60, keep=None, scale=1.0):
        """Mirror-symmetric hatches, boxes, sensors and conduits placed on real surfaces."""
        verts, faces, slots = [], [], []
        for role, slot, v, f, s in self.low:
            o = len(verts); verts += v; faces += [tuple(o + i for i in q) for q in f]; slots += [slot] * len(f)
        tree = BVHTree.FromPolygons(verts, faces)
        self.detail = True
        placed = []; tries = 0
        xs = [abs(v.x) for v in verts]; ys = [v.y for v in verts]
        while len(placed) < count and tries < count * 40:
            tries += 1
            x, y = self.rng.uniform(.04, max(xs)), self.rng.uniform(min(ys), max(ys))
            hit = tree.ray_cast(Vector((x, y, 9)), Vector((0, 0, -1)))
            if hit[0] is None or hit[1].z < .93: continue
            slot = slots[hit[2]]
            if slot in ('glass', 'burnt', 'metal'): continue
            dark = slot == 'dark'
            s = self.rng.uniform(.10, .26) * scale * (1.1 if dark else 1)
            if any((x - a) ** 2 + (y - b) ** 2 < (s + c) ** 2 * .55 for a, b, c in placed): continue
            # stay on one plate
            ok = True
            for ox, oy in ((s, s), (s, -s), (-s, s), (-s, -s)):
                h = tree.ray_cast(Vector((x + ox * .55, y + oy * .55, 9)), Vector((0, 0, -1)))
                if h[0] is None or abs(h[0].z - hit[0].z) > .05: ok = False; break
            if not ok: continue
            placed.append((x, y, s)); z = hit[0].z
            kind = self.rng.random()
            for side in ((-1, 1) if self.rng.random() < .85 else (1,)):
                X = side * x
                if dark:
                    if kind < .45:
                        self.box((X, y, z + .025), (s, s * .7, .07), 'metal' if kind < .2 else 'dark', .02)
                        self.box((X, y, z + .07), (s * .45, s * .3, .04), 'metal', .01)
                    elif kind < .8: self.pipe([(X - s * .8, y - s * .5, z + .02), (X - s * .3, y - s * .4, z + .04), (X + s * .3, y + s * .4, z + .04), (X + s * .8, y + s * .5, z + .02)], .025, 'metal')
                    else: self.lathe((X, y, z), 'z', [(s * .42, -.02), (s * .42, .04), (s * .28, .06)], 'metal', 12)
                else:
                    if kind < .38:   # recessed hatch: dark gasket + lid
                        self.box((X, y, z), (s * 1.0, s * .72, .026), 'dark', .0)
                        self.box((X, y, z + .008), (s * .88, s * .60, .026), 'paint', .01)
                    elif kind < .62: # louvres
                        for i in range(4): self.box((X, y - s * .33 + i * s * .22, z), (s * .8, s * .09, .03), 'dark')
                    elif kind < .80:
                        self.box((X, y, z + .02), (s * .34, s * .9, .05), 'paint2', .015)
                    else:
                        self.lathe((X, y, z), 'z', [(s * .26, -.02), (s * .26, .022), (s * .16, .03)], 'metal', 10)
        self.detail = False


# -- planar panel map ------------------------------------------------------------
def font(size):
    for p in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'):
        try: return ImageFont.truetype(p, size)
        except OSError: pass
    return ImageFont.load_default(size)


def panel_map(seed, label='', stripes=(), scale=1.0):
    """R = seam/rivet height, G = per-panel tone, B = stencil mask, A unused."""
    rng = random.Random(seed); px = MAP / (2 * R)
    H = np.full((MAP, MAP // 2), 200, np.uint8); T = np.full_like(H, 128)
    def split(x0, y0, x1, y1, d):
        w, h = x1 - x0, y1 - y0; lim = scale * px * (rng.uniform(.38, 1.15) if d > 5 else .4)
        if (w < lim and h < lim * 1.6) or d > 11 or min(w, h) < px * .16:
            T[y0:y1, x0:x1] = int(rng.gauss(128, 26)) if rng.random() < .8 else rng.choice((78, 178))
            H[y0:y0 + 2, x0:x1] = 60; H[y0:y1, x0:x0 + 2] = 60
            if rng.random() < .75 and w > 26 and h > 26:
                for x in range(x0 + 7, x1 - 4, 11):
                    for y in (y0 + 7, y1 - 6): H[y:y + 2, x:x + 2] = 255
                for y in range(y0 + 7, y1 - 4, 11):
                    for x in (x0 + 7, x1 - 6): H[y:y + 2, x:x + 2] = 255
            return
        if w * 1.5 > h and w > px * .3 or h < px * .3:
            m = x0 + int(w * rng.uniform(.32, .68)); split(x0, y0, m, y1, d + 1); split(m, y0, x1, y1, d + 1)
        else:
            m = y0 + int(h * rng.uniform(.32, .68)); split(x0, y0, x1, m, d + 1); split(x0, m, x1, y1, d + 1)
    split(0, 0, MAP // 2, MAP, 0)
    H = np.concatenate([H[:, ::-1], H], 1); T = np.concatenate([T[:, ::-1], T], 1)
    dec = Image.new('L', (MAP, MAP), 0); d = ImageDraw.Draw(dec)
    def P(x, y): return ((x + R) * px, (R - y) * px)
    for poly in stripes:
        for s in (-1, 1): d.polygon([P(s * a, b) for a, b in poly], fill=255)
    if label:
        for (x, y, size, text) in label:
            f = font(int(size * px)); box = d.textbbox((0, 0), text, font=f); q = P(x, y)
            d.text((q[0] - (box[0] + box[2]) / 2, q[1] - (box[1] + box[3]) / 2), text, font=f, fill=150)
    return np.dstack([H, T, np.asarray(dec), np.full((MAP, MAP), 255, np.uint8)])


def to_image(name, arr, color=False):
    img = bpy.data.images.new(name, arr.shape[1], arr.shape[0], alpha=True, float_buffer=False)
    img.colorspace_settings.name = 'sRGB' if color else 'Non-Color'
    img.pixels.foreach_set((arr[::-1].astype(np.float32) / 255).ravel()); img.update(); img.pack()
    return img


# -- layered source shaders -------------------------------------------------------
BASE = {  # slot: metallic, roughness, wear, panel relief
    'paint': (.12, .46, 1.0, 1.0), 'paint2': (.30, .42, .9, .9), 'accent': (.10, .42, 1.1, .8),
    'dark': (.72, .50, .55, .45), 'metal': (.95, .30, .35, .15), 'glass': (.92, .07, .0, .0), 'burnt': (.90, .40, .3, .1)}


def shader(slot, color, pmap, stencil, soot_y, soot):
    m = bpy.data.materials.new('SRC_' + slot); m.use_nodes = True
    nt = m.node_tree; N, L = nt.nodes, nt.links; N.clear()
    def node(t, **kw):
        n = N.new(t)
        for k, v in kw.items(): setattr(n, k, v)
        return n
    def math_(op, a, b=None, clamp=False):
        n = node('ShaderNodeMath', operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None: continue
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: L.new(v, n.inputs[i])
        return n.outputs[0]
    def mix(f, a, b):
        n = node('ShaderNodeMix', data_type='RGBA')
        for s, v in ((n.inputs['Factor'], f), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, (int, float)): s.default_value = v
            elif isinstance(v, tuple): s.default_value = (*v[:3], 1)
            else: L.new(v, s)
        return n.outputs[2]
    def noise(scale, detail=4, stretch=(1, 1, 1)):
        mp = node('ShaderNodeMapping'); mp.inputs['Scale'].default_value = stretch; L.new(geo.outputs['Position'], mp.inputs['Vector'])
        n = node('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = detail
        L.new(mp.outputs[0], n.inputs['Vector']); return n.outputs[0]
    metallic, rough, wear, relief = BASE[slot]
    geo = node('ShaderNodeNewGeometry')
    mp = node('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1 / (2 * R),) * 3; mp.inputs['Location'].default_value = (.5, .5, 0)
    L.new(geo.outputs['Position'], mp.inputs['Vector'])
    tex = node('ShaderNodeTexImage', image=pmap, interpolation='Linear'); L.new(mp.outputs[0], tex.inputs['Vector'])
    sep = node('ShaderNodeSeparateColor'); L.new(tex.outputs['Color'], sep.inputs[0])
    height, tone, decal = sep.outputs[0], sep.outputs[1], sep.outputs[2]
    # rounded edges and their exposure mask
    bev = node('ShaderNodeBevel', samples=6); bev.inputs['Radius'].default_value = .040
    dot = node('ShaderNodeVectorMath', operation='DOT_PRODUCT'); L.new(bev.outputs[0], dot.inputs[0]); L.new(geo.outputs['Normal'], dot.inputs[1])
    edge = math_('MULTIPLY', math_('SUBTRACT', 1.0, dot.outputs['Value']), 7.0, True)
    ao = node('ShaderNodeAmbientOcclusion', samples=8, only_local=False); ao.inputs['Distance'].default_value = .32
    cavity = math_('SUBTRACT', 1.0, ao.outputs['AO'], True)
    n1, n2, n3, n4 = noise(1.6), noise(9.0, 6), noise(1.4, 5, (4.5, .55, 1)), noise(22.0, 5)
    seam = math_('MULTIPLY', math_('SUBTRACT', .70, height, True), 1.6, True)
    # paint: tone per panel, faded patches, streaks pulled back by the airflow
    lum = math_('ADD', math_('MULTIPLY', math_('SUBTRACT', tone, .5), .72 * relief), math_('MULTIPLY', math_('SUBTRACT', n1, .5), .60))
    lum = math_('ADD', 1.0, lum)
    hsv = node('ShaderNodeHueSaturation'); hsv.inputs['Color'].default_value = (*color, 1); L.new(lum, hsv.inputs['Value'])
    col = hsv.outputs[0]
    if slot in ('paint', 'paint2') and stencil: col = mix(math_('MULTIPLY', decal, math_('ADD', .45, math_('MULTIPLY', n2, .75)), True), col, stencil)
    chip = math_('MULTIPLY', math_('GREATER_THAN', math_('ADD', math_('MULTIPLY', edge, .62), math_('ADD', math_('MULTIPLY', n2, .55), math_('MULTIPLY', n4, .30))), .72), wear, True) if wear else None
    bare = (.42, .43, .44)
    if chip is not None: col = mix(math_('MULTIPLY', chip, .85), col, bare)
    grime = math_('MULTIPLY', math_('SUBTRACT', math_('ADD', n3, math_('MULTIPLY', cavity, 1.7)), .46, True), 1.75, True)
    col = mix(math_('MULTIPLY', grime, .62 if slot != 'glass' else .0), col, (.030, .028, .027))
    col = mix(math_('MULTIPLY', seam, .80 * relief), col, (.012, .013, .015))
    if slot != 'glass': col = mix(math_('MULTIPLY', cavity, .75), col, (.006, .007, .009))
    if soot:
        s2 = node('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Position'], s2.inputs[0])
        ramp = math_('MULTIPLY', math_('SUBTRACT', soot_y, s2.outputs[1]), .55, True)
        col = mix(math_('MULTIPLY', math_('MULTIPLY', ramp, math_('ADD', n3, .25)), soot, True), col, (.020, .018, .017))
    if slot == 'burnt':
        col = mix(math_('MULTIPLY', math_('SUBTRACT', n1, .42, True), 2.4, True), col, (.16, .085, .16))
    r = math_('ADD', rough, math_('MULTIPLY', math_('SUBTRACT', n2, .5), .30 if slot != 'glass' else .03))
    r = math_('ADD', r, math_('MULTIPLY', grime, .28))
    if chip is not None: r = math_('SUBTRACT', r, math_('MULTIPLY', chip, .12))
    r = math_('MAXIMUM', r, .05)
    met = metallic if chip is None else math_('ADD', metallic, math_('MULTIPLY', chip, .80), True)
    out = node('ShaderNodeOutputMaterial'); em = node('ShaderNodeEmission'); pr = node('ShaderNodeBsdfPrincipled')
    comb = node('ShaderNodeCombineColor')
    L.new(r, comb.inputs[1])
    if isinstance(met, (int, float)): comb.inputs[2].default_value = met
    else: L.new(met, comb.inputs[2])
    L.new(ao.outputs['AO'], comb.inputs[0])
    bump = node('ShaderNodeBump'); bump.inputs['Strength'].default_value = .55 * relief if relief else 0; bump.inputs['Distance'].default_value = .022
    L.new(math_('ADD', height, math_('MULTIPLY', n2, .10)), bump.inputs['Height']); L.new(bev.outputs[0], bump.inputs['Normal'])
    L.new(bump.outputs[0] if relief else bev.outputs[0], pr.inputs['Normal'])
    def use(mode):
        if mode == 'normal': L.new(pr.outputs[0], out.inputs[0]); return
        L.new(col if mode == 'albedo' else comb.outputs[0], em.inputs[0]); L.new(em.outputs[0], out.inputs[0])
    return m, use


# -- scene / bake / export ----------------------------------------------------------
def build_object(name, parts, coll, mats):
    """parts: (material index, verts, faces, smooth)."""
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    for mi, verts, faces, smooth in parts:
        vs = [bm.verts.new(v) for v in verts]; made = []
        for f in faces:
            ids = list(dict.fromkeys(f))
            if len(ids) < 3: continue
            try: q = bm.faces.new([vs[i] for i in ids])
            except ValueError: continue
            q.material_index = mi; q.smooth = smooth; made.append(q)
        bmesh.ops.recalc_face_normals(bm, faces=made)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bad = [f for f in bm.faces if f.calc_area() < 1e-8]
    bmesh.ops.delete(bm, geom=bad, context='FACES')
    bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    return ob


def only(*obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]


def unwrap(ob, margin):
    """Smart islands; undersides shrink so visible armour keeps the texels."""
    only(ob); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=.0, area_weight=.4, scale_to_bounds=False)
    bm = bmesh.from_edit_mesh(ob.data); uv = bm.loops.layers.uv.active; seen = set()
    bm.faces.ensure_lookup_table()
    for f0 in bm.faces:
        if f0.index in seen: continue
        stack, isl = [f0], []; seen.add(f0.index)
        while stack:
            f = stack.pop(); isl.append(f)
            for l in f.loops:
                o = l.link_loop_radial_next
                if o is l or o.face.index in seen: continue
                if (l[uv].uv - o.link_loop_next[uv].uv).length < 1e-5 and (l.link_loop_next[uv].uv - o[uv].uv).length < 1e-5: seen.add(o.face.index); stack.append(o.face)
        A = sum(f.calc_area() for f in isl); nz = sum(f.normal.z * f.calc_area() for f in isl) / max(A, 1e-9)
        k = .22 if nz < -.25 else (1.0 if nz > .3 else .55)
        c = isl[0].loops[0][uv].uv.copy()
        for f in isl:
            for l in f.loops: l[uv].uv = c + (l[uv].uv - c) * k
    bmesh.update_edit_mesh(ob.data)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, margin=margin, shape_method='AABB', scale=True)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake(kit, key, palette, size, outdir, soot_y=-1.5, label='', stripes=(), seed=3, panel=1.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.use_denoising = False
    sc.world = bpy.data.worlds.new('w')
    pmap = to_image('panels', panel_map(seed, label, stripes, panel))
    mats, users = [], []
    for s in SLOTS:
        m, use = shader(s, palette[s], pmap, palette.get('stencil'), soot_y, .75 if s != 'glass' else 0)
        mats.append(m); users.append(use)
    hi = build_object('HI', [(SLOTS.index(s), v, f, sm) for s, v, f, sm in kit.high], sc.collection, mats)
    only(hi); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    hull = bpy.data.materials.new('MAT_Hull'); hull.use_nodes = True
    lo = build_object('LO', [(0, v, f, sm) for r, s, v, f, sm in kit.low], sc.collection, [hull])
    unwrap(lo, .003 if size > 512 else .006)
    only(lo); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    target = hull.node_tree.nodes.new('ShaderNodeTexImage'); hull.node_tree.nodes.active = target
    out = {}
    for mode, samples in (('albedo', 6), ('orm', 14), ('normal', 6)):
        for u in users: u(mode)
        img = bpy.data.images.new(mode, size, size, alpha=False); img.colorspace_settings.name = 'sRGB' if mode == 'albedo' else 'Non-Color'
        target.image = img; sc.cycles.samples = samples
        only(lo, hi); hi.select_set(True); bpy.context.view_layer.objects.active = lo
        bpy.ops.object.bake(type='NORMAL' if mode == 'normal' else 'EMIT', use_selected_to_active=True, cage_extrusion=.10, max_ray_distance=.24, margin=8 if size > 512 else 5)
        img.filepath_raw = str(outdir / f'{key}_{mode}.png'); img.file_format = 'PNG'; img.save(); out[mode] = img
    return lo


def split_and_export(kit, lo, path, energy_color, move=None, meta=None):
    """Recover named parts by loose geometry, add luminous parts and write one GLB."""
    sc = bpy.context.scene; hull = lo.data.materials[0]
    en = bpy.data.materials.get('MAT_Energy') or bpy.data.materials.new('MAT_Energy')  # phases re-export: keep the exact name; en.use_nodes = True
    b = en.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*energy_color, 1); b.inputs['Emission Color'].default_value = (*energy_color, 1); b.inputs['Emission Strength'].default_value = 1
    pos = {}
    for role, slot, verts, faces, sm in kit.low:
        for v in verts: pos.setdefault((round(v.x, 3), round(v.y, 3), round(v.z, 3)), role)
    me = lo.data; uvl = me.uv_layers.active.data
    vr = [pos.get((round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3)), 'Hull') for v in me.vertices]
    groups = {}
    for p in me.polygons:
        names = [vr[i] for i in p.vertices]; groups.setdefault(max(set(names), key=names.count), []).append(p)
    normals = [tuple(n.vector) for n in me.corner_normals]
    parts = []
    all_roles = sorted(set(groups) | {e[0] for e in kit.energy})
    for role in all_roles:
        verts, faces, uvs, nrm, mi, look = [], [], [], [], [], {}
        for p in groups.get(role, []):
            f = []
            for li, vi in zip(p.loop_indices, p.vertices):
                if vi not in look: look[vi] = len(verts); verts.append(me.vertices[vi].co.copy())
                f.append(look[vi]); uvs.append(tuple(uvl[li].uv)); nrm.append(normals[li])
            faces.append(f); mi.append(0)
        for r, ev, ef in kit.energy:
            if r != role: continue
            t = bmesh.new(); vs = [t.verts.new(v) for v in ev]
            for f in ef: t.faces.new([vs[i] for i in f])
            bmesh.ops.recalc_face_normals(t, faces=t.faces); bmesh.ops.triangulate(t, faces=t.faces); t.verts.index_update(); o = len(verts)
            verts += [v.co.copy() for v in t.verts]
            for f in t.faces:
                faces.append([o + v.index for v in f.verts]); mi.append(1)
                for _ in f.verts: uvs.append((0, 0)); nrm.append(tuple(f.normal))
            t.free()
        if move: # rigid deployment offset, keeps every part undistorted
            fn = move(role)
            if fn:
                verts = [fn[0](v) for v in verts]; nrm = [tuple(fn[1](Vector(n))) for n in nrm]
        d = bpy.data.meshes.new(role); d.from_pydata(verts, [], faces)
        d.materials.append(hull); d.materials.append(en)
        u = d.uv_layers.new(name='UVMap')
        for i, q in enumerate(uvs): u.data[i].uv = q
        for p, m in zip(d.polygons, mi): p.material_index = m; p.use_smooth = True
        d.normals_split_custom_set(nrm); d.update()
        ob = bpy.data.objects.new('SM_' + role, d); sc.collection.objects.link(ob); parts.append(ob)
    if kit.plumes:
        pv, pf, pu = [], [], []
        for role, c, r, L in kit.plumes:
            fn = move(role) if move else None; o = len(pv)
            for x, y, u, w in ((-1, 0, 0, 1), (1, 0, 1, 1), (1, -1, 1, 0), (-1, -1, 0, 0)):
                q = Vector((c[0] + x * r * 1.05, c[1] + y * L * 1.05, c[2])); pv.append(fn[0](q) if fn else q); pu.append((u, w))
            pf.append((o + 3, o + 2, o + 1, o))
        d = bpy.data.meshes.new('Plume'); d.from_pydata(pv, [], pf); pm = bpy.data.materials.get('MAT_Plume') or bpy.data.materials.new('MAT_Plume'); d.materials.append(pm)
        u = d.uv_layers.new(name='UVMap')
        for li, loop in enumerate(d.loops): u.data[li].uv = pu[loop.vertex_index]
        ob = bpy.data.objects.new('SM_Plume', d); sc.collection.objects.link(ob); parts.append(ob)
    only(*parts)
    # images live next to the GLB as shared textures, so materials export untextured
    for n in [n for n in hull.node_tree.nodes if n.type == 'TEX_IMAGE']: hull.node_tree.nodes.remove(n)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True, export_apply=True, export_tangents=True, export_yup=True)
    tris = sum(len(o.data.polygons) for o in parts); names = [o.name for o in parts]
    for o in parts: bpy.data.objects.remove(o, do_unlink=True)
    return tris, names
