"""A xích lô, drawn part by part (a trial). x: right, y: forward, z: up, in meters."""
import sys, math
sys.path.insert(0, __file__.rsplit('/', 1)[0] or '.')
import numpy as np
import bpy, bmesh
import finish as F
from mathutils import Vector

PARTS = []


def mesh(name, v, f, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, p)) for p in v], [], f)
    me.materials.append(MAT[mat])
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    PARTS.append(o)
    return o


def smooth_line(pts, n=6):
    """A Catmull-Rom line through the points."""
    p = [np.array(q, float) for q in pts]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-2])
    return out


def tube(pts, r, mat, sides=8, n=4, closed=False, caps=True, flat=None):
    line = smooth_line(pts, n) if n > 1 else [np.array(q, float) for q in pts]
    m = len(line)
    v, f = [], []
    t0 = line[1] - line[0]
    t0 /= np.linalg.norm(t0)
    u = np.cross(t0, [0, 0, 1.0])
    if np.linalg.norm(u) < .1:
        u = np.cross(t0, [1.0, 0, 0])
    u /= np.linalg.norm(u)
    for i, p in enumerate(line):
        t = line[min(i + 1, m - 1)] - line[max(i - 1, 0)]
        t = t / np.linalg.norm(t)
        u = u - t * np.dot(u, t)
        u /= np.linalg.norm(u)
        w = np.cross(t, u)
        rr = r(i / (m - 1)) if callable(r) else r
        for k in range(sides):
            a = 2 * math.pi * k / sides
            v.append(p + rr * (math.cos(a) * u + (flat or 1) * math.sin(a) * w))
    for i in range(m - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            f.append((i * sides + k, i * sides + k2, (i + 1) * sides + k2, (i + 1) * sides + k))
    if caps:
        f.append(tuple(range(sides))[::-1])
        f.append(tuple((m - 1) * sides + k for k in range(sides)))
    return mesh('tube', v, [q[::-1] for q in f], mat)


def lathe(profile, center, mat, sides=36, axis='x', closed=True):
    """The profile: (radius, place along the axis)."""
    v, f = [], []
    n = len(profile)
    for s in range(sides):
        a = 2 * math.pi * s / sides
        for r, h in profile:
            v.append((center[0] + h, center[1] + r * math.cos(a), center[2] + r * math.sin(a)))
    for s in range(sides):
        s2 = (s + 1) % sides
        for k in range(n if closed else n - 1):
            k2 = (k + 1) % n
            f.append((s * n + k, s * n + k2, s2 * n + k2, s2 * n + k))
    return mesh('lathe', v, f, mat)


def grid(fn, nu, nv, mat, thick=0.0):
    v = [fn(i / nu, j / nv) for i in range(nu + 1) for j in range(nv + 1)]
    f = [(i * (nv + 1) + j, (i + 1) * (nv + 1) + j, (i + 1) * (nv + 1) + j + 1, i * (nv + 1) + j + 1) for i in range(nu) for j in range(nv)]
    o = mesh('grid', v, f, mat)
    if thick:
        m = o.modifiers.new('s', 'SOLIDIFY')
        m.thickness = thick
        m.offset = 0
    return o


def box(c, s, mat, r=.01, seg=2, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, verts=bm.verts, vec=s)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=r, segments=seg, affect='EDGES', profile=.5)
    me = bpy.data.meshes.new('box')
    bm.to_mesh(me)
    me.materials.append(MAT[mat])
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new('box', me)
    o.location = c
    o.rotation_euler = rot
    bpy.context.scene.collection.objects.link(o)
    PARTS.append(o)
    return o


def wheel(c, R=.33, hub=.035, spokes=36):
    w = .019
    tire = [(R - .004 + .0 - w * (1 - math.cos(a)), w * math.sin(a)) for a in np.linspace(-2.4, 2.4, 8)]
    lathe(tire, c, 'tire', 40)
    ri = R - .036
    lathe([(ri, -.013), (ri - .010, -.009), (ri - .012, 0), (ri - .010, .009), (ri, .013), (ri + .004, .010), (ri - .003, 0), (ri + .004, -.010)], c, 'chrome', 40)
    lathe([(.012, -hub - .012), (.012, -hub), (.026, -hub), (.026, -hub + .005), (.015, -hub + .010), (.015, hub - .010), (.026, hub - .005), (.026, hub), (.012, hub), (.012, hub + .012), (.0, hub + .012), (.0, -hub - .012)], c, 'steel', 14, closed=False)
    v, f = [], []
    for i in range(spokes):
        side = 1 if i % 2 else -1
        a = 2 * math.pi * i / spokes
        b = a + (.62 if (i // 2) % 2 else -.62)
        p = np.array([side * (hub - .003), .024 * math.cos(b), .024 * math.sin(b)]) + c
        q = np.array([side * .003, (ri - .008) * math.cos(a), (ri - .008) * math.sin(a)]) + c
        d = (q - p) / np.linalg.norm(q - p)
        u = np.cross(d, [1, 0, 0])
        u /= np.linalg.norm(u)
        w2 = np.cross(d, u)
        n0 = len(v)
        for e in (p, q):
            for k in range(3):
                t = 2 * math.pi * k / 3
                v.append(e + .0014 * (math.cos(t) * u + math.sin(t) * w2))
        for k in range(3):
            f.append((n0 + k, n0 + (k + 1) % 3, n0 + 3 + (k + 1) % 3, n0 + 3 + k))
    mesh('spokes', v, f, 'steel')
    # The valve.
    tube([c + np.array([0, 0, -ri + .01]), c + np.array([0, 0, -ri + .045])], .003, 'steel', 5, 1)


def mudguard(c, a0, a1, R=.365, w=.036, mat='frame'):
    def fn(u, t):
        a = a0 + (a1 - a0) * u
        x = (t - .5) * 2
        r = R + .012 * (1 - x * x)
        return (c[0] + w * x, c[1] + r * math.cos(a), c[2] + r * math.sin(a))
    grid(fn, 18, 4, mat, .0022)
    # The rolled edge.
    for s in (-1, 1):
        tube([(c[0] + s * w, c[1] + R * math.cos(a), c[2] + R * math.sin(a)) for a in np.linspace(a0, a1, 14)], .0032, mat, 5, 1)
    for a in (a0 + .12, a1 - .15, (a0 + a1) / 2):
        for s in (-1, 1):
            tube([(c[0] + s * .036, c[1], c[2]), (c[0] + s * w, c[1] + R * math.cos(a), c[2] + R * math.sin(a))], .0026, 'steel', 5, 1)


def cushion(fn, nu, nv, depth, mat, channels=0, along='v'):
    """A closed cushion on a surface fn(u, v) -> (point, normal). It has a seam round its edge and channels."""
    top, bot = [], []
    for i in range(nu + 1):
        for j in range(nv + 1):
            u, v = i / nu, j / nv
            p, n = fn(u, v)
            e = min(u, 1 - u) * nu, min(v, 1 - v) * nv
            round_ = (1 - max(0, 1 - e[0] / 2.2) ** 2.4) * (1 - max(0, 1 - e[1] / 2.2) ** 2.4)
            h = depth * (.45 + .55 * round_)
            if channels:
                s = u if along == 'u' else v
                k = abs(math.sin(math.pi * s * channels))
                h -= depth * .30 * (1 - min(1, k * 2.6)) ** 1.4 * round_
            sag = .10 * depth * math.sin(math.pi * u) * math.sin(math.pi * v)
            h -= sag * 1.4
            top.append(np.array(p) + np.array(n) * h)
            bot.append(np.array(p))
    N = len(top)
    q = lambda i, j: i * (nv + 1) + j
    f = [(q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)) for i in range(nu) for j in range(nv)]
    f += [tuple(N + k for k in t[::-1]) for t in list(f)]
    ring = [q(i, 0) for i in range(nu)] + [q(nu, j) for j in range(nv)] + [q(i, nv) for i in range(nu, 0, -1)] + [q(0, j) for j in range(nv, 0, -1)]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        f.append((b, a, N + a, N + b))
    mesh('cushion', top + bot, f, mat)
    piping = [top[k] * .75 + bot[k] * .25 for k in ring]
    tube(piping[::2] + [piping[0]], .0045, 'piping', 5, 1)


def build():
    R = .33
    FY, FX, RY = .46, .475, -.86
    left, right, rear = np.array([-FX, FY, R]), np.array([FX, FY, R]), np.array([0, RY, R])
    for c in (left, right, rear):
        wheel(c, R)
    for c in (left, right):
        mudguard(c, -.15, 2.75)
    mudguard(rear, .35, 3.25)

    # The axle of the front and the leaf springs under the seat.
    tube([left, right], .0125, 'steel', 10, 1)
    for x in (-.25, .25):
        for k in range(4):
            L = .27 - .055 * k
            grid(lambda u, v, L=L, k=k, x=x: (x + .02 * (v - .5) * 2, FY + (u - .5) * 2 * L, R + .055 - .0065 * k - .05 * (1 - ((u - .5) * 2 * L / .27) ** 2) + .03), 10, 1, 'steel', .0045)
        box((x, FY, R + .008), (.05, .05, .045), 'steel', .004)
        for s in (-1, 1):
            tube([(x - .026, FY + s * .272, R + .088), (x + .026, FY + s * .272, R + .088)], .009, 'steel', 8, 1)

    # The frame of the chair: two side tubes from the footrest, under the seat, up the back.
    for s in (-1, 1):
        x = s * .315
        tube([(x, 1.13, .205), (x, 1.02, .215), (x, .88, .29), (x, .78, .405), (x, .66, .435), (x, .40, .43), (x, .20, .425), (x, .12, .50), (x, .07, .72), (x, .015, .98), (x, -.01, 1.05)], .0135, 'frame', 8, 3)
        # The arm: a tube that goes from the front of the seat, up, and back to the frame of the back.
        tube([(x, .70, .435), (x + s * .012, .735, .54), (x + s * .015, .70, .665), (x + s * .015, .58, .715), (x + s * .012, .36, .725), (x, .072, .735)], .012, 'frame', 8, 3)
        tube([(x + s * .008, .60, .722), (x + s * .015, .46, .730), (x + s * .013, .30, .735)], .0185, 'vinyl', 9, 5, flat=.8)
        # The side: a sheet of metal in the tubes, with a pressed line.
        def side(u, v, x=x, s=s):
            y = .125 + .575 * u
            lo = .445
            hi = .705 - .16 * max(0, (u - .80) / .20) ** 2
            z = lo + (hi - lo) * v
            back = .045 * (1 - u) * v * -1
            d = min(u, 1 - u, v, 1 - v)
            return (x + s * (.004 + (.006 if d > .13 else 0)), y + back, z)
        grid(side, 8, 7, 'frame', .0025)
        # A stay from the frame to the axle.
        tube([(x, .74, .425), (x + s * .03, FY + .03, R + .02)], .009, 'frame', 7, 1)
        tube([(x, .14, .44), (x + s * .03, FY - .03, R + .02)], .009, 'frame', 7, 1)
        # The hinge of the hood.
        lathe([(0, -.008), (.020, -.008), (.020, .008), (0, .008)], (x + s * .02, .10, .79), 'steel', 12, closed=False)
        tube([(x, .055, .79), (x + s * .02, .10, .79)], .008, 'steel', 6, 1)
    for y, z in ((.66, .435), (.40, .43), (.18, .425), (1.13, .205), (.90, .278)):
        tube([(-.315, y, z), (.315, y, z)], .011, 'frame', 8, 1)

    # The footrest: planks of wood on the front of the frame, and the plate at the front.
    for k in range(6):
        t = k / 5
        y = 1.10 - .20 * t
        z = .222 + .055 * max(0, t - .25)
        box((0, y, z + .008), (.60, .034, .014), 'wood', .003, 2, (-.10 - .35 * t * t, 0, 0))
    tube([(-.315, 1.13, .205), (-.30, 1.185, .225), (-.22, 1.205, .235), (.22, 1.205, .235), (.30, 1.185, .225), (.315, 1.13, .205)], .0125, 'frame', 8, 4)

    # The seat and the back.
    cushion(lambda u, v: ((-.285 + .57 * u, .15 + .56 * v, .447 + .010 * v), (0, -.02, 1)), 20, 11, .085, 'vinyl', 5, 'u')
    a = math.atan2(.075, .5)
    cushion(lambda u, v: ((-.285 + .57 * u, .125 - .135 * v, .53 + .47 * v), (0, math.cos(a), math.sin(a))), 20, 10, .065, 'vinyl', 5, 'u')
    # The board behind the back, in painted metal.
    grid(lambda u, v: (-.30 + .60 * u, .105 - .118 * v, .50 + .50 * v), 6, 6, 'frame', .004)

    # The bar that the driver holds, behind the back.
    tube([(-.36, -.10, 1.035), (-.345, -.055, 1.05), (-.30, -.015, 1.055), (.30, -.015, 1.055), (.345, -.055, 1.05), (.36, -.10, 1.035)], .0135, 'chrome', 8, 3)
    for s in (-1, 1):
        tube([(s * .347, -.05, 1.051), (s * .36, -.10, 1.035), (s * .366, -.165, 1.015)], .0175, 'rubber', 9, 4)

    # The rear frame: the pivot under the seat, the long tube, the seat tube, the stays.
    BB = np.array([0, -.40, .335])
    tube([(0, .30, .40), (0, .30, .27)], .024, 'frame', 12, 1)
    box((0, .30, .41), (.10, .10, .016), 'steel', .004)
    tube([(0, .30, .30), (0, .10, .262), (0, -.15, .275), BB], .021, 'frame', 10, 5)
    tube([(0, .28, .36), (0, .02, .385), (0, -.24, .56), (0, -.50, .80), (0, -.555, .86)], .016, 'frame', 8, 3)
    seat_top = np.array([0, -.625, 1.10])
    tube([BB, (0, -.555, .86)], .0165, 'frame', 9, 1)
    tube([(0, -.545, .835), seat_top], .0125, 'chrome', 9, 1)
    lathe([(.0245, -.014), (.0245, .014), (.015, .014), (.015, -.014)], (0, -.548, .845), 'steel', 12)
    for s in (-1, 1):
        tube([(s * .010, BB[1], BB[2]), (s * .040, BB[1] - .12, R + .002), (s * .052, RY, R)], .0088, 'frame', 7, 4)
        tube([(s * .010, -.53, .79), (s * .042, -.66, .60), (s * .052, RY, R)], .0078, 'frame', 7, 4)
        box((s * .052, RY, R), (.006, .05, .035), 'steel', .002)
    lathe([(.021, -.036), (.024, -.036), (.024, .036), (.021, .036), (0, .036), (0, -.036)], BB, 'frame', 14, closed=False)

    # The saddle.
    def saddle(u, v):
        y = -.20 * u + .10
        w = .024 + .066 * F_s((u - .30) / .62)
        x = (v - .5) * 2
        z = -.055 * abs(x) ** 2.6 + .016 * u * u - .010 * math.sin(math.pi * u)
        return (seat_top[0] + w * x, seat_top[1] + .02 + y * 1.35, seat_top[2] + .062 + z)
    F_s = lambda t: max(0, min(1, t)) ** 2 * (3 - 2 * max(0, min(1, t)))
    grid(saddle, 12, 8, 'saddle', .014)
    for s in (-1, 1):
        tube([(s * .012, seat_top[1] + .13, seat_top[2] + .03), (s * .022, seat_top[1], seat_top[2] + .005), (s * .055, seat_top[1] - .10, seat_top[2] + .025)], .0035, 'steel', 6, 4)
        coil = [(s * .055 + .015 * math.cos(t), seat_top[1] - .10 + .015 * math.sin(t), seat_top[2] - .002 + .045 * t / 25) for t in np.linspace(0, 25, 26)]
        tube(coil, .0025, 'steel', 5, 1)

    # The pedals, the two chain wheels and the chain.
    cx = .048
    def gear(c, r, teeth, holes):
        v, f = [], []
        n = teeth * 2
        for s in (-1, 1):
            for k in range(n):
                a = 2 * math.pi * k / n
                rr = r + (.0045 if k % 2 else -.002)
                v.append((c[0] + s * .0014, c[1] + rr * math.cos(a), c[2] + rr * math.sin(a)))
            for k in range(n):
                a = 2 * math.pi * k / n
                v.append((c[0] + s * .0014, c[1] + holes * math.cos(a), c[2] + holes * math.sin(a)))
        for k in range(n):
            j = (k + 1) % n
            f += [(k, j, n + j, n + k), (2 * n + j, 2 * n + k, 3 * n + k, 3 * n + j), (j, k, 2 * n + k, 2 * n + j), (n + k, n + j, 3 * n + j, 3 * n + k)]
        mesh('gear', v, f, 'steel', False)
    ring = np.array([cx, BB[1], BB[2]])
    cog = np.array([cx - .004, RY, R])
    gear(ring, .088, 40, .072)
    gear(cog, .036, 17, .018)
    for k in range(5):
        a = 2 * math.pi * k / 5 + .3
        tube([ring + np.array([0, .012 * math.cos(a), .012 * math.sin(a)]), ring + np.array([0, .076 * math.cos(a), .076 * math.sin(a)])], .0052, 'steel', 5, 1, flat=.4)
    d = RY - BB[1]
    line = [(cx, BB[1] + .089 * math.cos(a), BB[2] + .089 * math.sin(a)) for a in np.linspace(-1.6, 1.5, 18)]
    line += [(cx, BB[1] + d * t, BB[2] + .089 + (R + .037 - BB[2] - .089) * t) for t in np.linspace(.08, .92, 10)]
    line += [(cx, RY + .037 * math.cos(a), R + .037 * math.sin(a)) for a in np.linspace(1.6, 4.7, 10)]
    line += [(cx, RY - d * t, R - .037 + (BB[2] - .089 - R + .037) * t - .012 * math.sin(math.pi * t)) for t in np.linspace(.08, .95, 10)]
    tube(line + [line[0]], .0052, 'chain', 5, 1, flat=.55, caps=False)
    for s, a in ((1, -.55), (-1, math.pi - .55)):
        p = BB + np.array([s * .075, 0, 0])
        q = p + np.array([s * .012, .165 * math.cos(a), .165 * math.sin(a)])
        tube([BB, p], .008, 'steel', 7, 1)
        tube([p, q], lambda t: .0095 - .002 * t, 'chrome', 7, 1, flat=.7)
        box(q + np.array([s * .055, 0, 0]), (.09, .062, .020), 'rubber', .005, 2, (.25, 0, 0))

    # The brake: a lever at the side of the driver, its rod, and the band at the hub.
    tube([(-.045, -.50, .60), (-.06, -.47, .74), (-.075, -.44, .92)], .007, 'chrome', 7, 4)
    tube([(-.075, -.44, .92), (-.077, -.434, .975)], .0105, 'rubber', 8, 1)
    tube([(-.047, -.505, .605), (-.05, -.68, .48), (-.055, RY + .05, R + .05)], .003, 'steel', 5, 3)
    lathe([(.0, -.012), (.046, -.012), (.046, .012), (0, .012)], (-.040, RY, R), 'steel', 20, closed=False)

    # The hood: four bows and the canvas on them, with its folds between the bows.
    hx, hy, hz = .335, .10, .79
    def bow(tilt, t, grow=0.0):
        """A point of the bow: t from 0 (left) to 1 (right). The tilt is from the vertical, to the front."""
        a = math.pi * t
        n = 3.2
        cx_, sx = math.cos(a), math.sin(a)
        x = -(hx + grow) * math.copysign(abs(cx_) ** (2 / n), cx_)
        h = (.70 + grow) * abs(sx) ** (2 / n)
        return np.array([x, hy + h * math.sin(tilt), hz + h * math.cos(tilt)])
    tilts = [-.62, -.12, .42, .98]
    for k, tt in enumerate(tilts):
        tube([bow(tt, t) for t in np.linspace(0, 1, 25)], .0068, 'frame', 7, 1)
    def cloth(u, v):
        s = u * (len(tilts) - 1)
        i = min(int(s), len(tilts) - 2)
        w = s - i
        tilt = tilts[i] + (tilts[i + 1] - tilts[i]) * w
        p = bow(tilt, .055 + .89 * v, .010)
        c = np.array([0, hy, hz])
        # Between two bows the canvas goes in; it has small folds near the hinge.
        sag = .024 * math.sin(math.pi * w) * (math.sin(math.pi * v) ** .5)
        fold = .010 * math.sin(math.pi * w) * math.sin(9 * math.pi * w + 5 * v) * (abs(v - .5) * 2) ** 2
        r = np.linalg.norm(p - c)
        ripple = .004 * math.sin(31 * v + 3 * i) * math.sin(math.pi * w)
        return p + (c - p) / r * (sag + fold + ripple)
    grid(cloth, 27, 26, 'canvas', .0035)
    # The edge at the front hangs down in small waves; the back hangs to the board.
    def valance(u, v):
        p = bow(tilts[-1], .055 + .89 * u, .011)
        d = np.array([0, .30, -.95])
        L = .075 * (.72 + .28 * abs(math.sin(math.pi * u * 11)))
        k = abs(math.sin(math.pi * u)) ** .6
        return p + d * v * L * k + np.array([0, .010 * math.sin(26 * math.pi * u) * v, 0])
    grid(valance, 66, 2, 'canvas', .003)
    def back(u, v):
        p = bow(tilts[0], .10 + .80 * u, .010)
        q = np.array([-.30 + .60 * u, -.028, 1.02])
        s = p + (q - p) * v
        return s + np.array([0, -.022 * math.sin(math.pi * v) * (1 + .6 * math.sin(15 * u)), 0])
    grid(back, 20, 7, 'canvas', .003)
    # The seams on the bows.
    for tt in tilts[1:3]:
        tube([bow(tt, t, .0145) for t in np.linspace(.06, .94, 30)], .0055, 'canvas', 5, 1, flat=.5)

    # Things of a driver: a bell, a folded raincoat behind the back, a rag on the bar.
    lathe([(0, .0), (.024, .002), (.027, .010), (.022, .022), (.010, .028), (0, .029)], (.20, -.02, 1.082), 'chrome', 14, closed=False)
    tube([(-.22, -.075, .80), (-.08, -.085, .795), (.08, -.083, .80), (.21, -.075, .795)], lambda t: .045 + .006 * math.sin(9 * t), 'rain', 12, 5)
    for x in (-.13, .13):
        tube([(x, -.075 + .054 * math.cos(a), .797 + .054 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 15)], .0032, 'rubber', 5, 1)
    def rag(u, v):
        t = (v - .45) * .30
        a = max(-1.45, min(1.45, t / .018))
        y = -.015 + .0185 * math.sin(a)
        z = 1.055 + .0185 * math.cos(a) - max(0, abs(t) - .026)
        return (-.23 + .15 * u + .010 * math.sin(7 * v), y + math.copysign(.006, t) * math.sin(11 * u) * abs(t) * 7, z)
    grid(rag, 8, 16, 'rag', .002)


def materials():
    global MAT
    MAT = {}
    recipes = {
        'frame': (F.paint, '#53625c', .8, .42), 'steel': (F.chrome, '#85888a', .9), 'chrome': (F.chrome, '#c2c5c7', .6),
        'chain': (F.chrome, '#4a4440', 1.0), 'tire': (F.rubber, '#1c1c1d'), 'rubber': (F.rubber, '#202021'),
        'vinyl': (F.vinyl, '#551e17', .40), 'piping': (F.vinyl, '#8d7a62', .5), 'saddle': (F.vinyl, '#2a211c', .40),
        'canvas': (F.canvas, '#4c5540'), 'wood': (F.wood, '#5c4634'), 'rain': (F.plastic, '#3d5570', .42), 'rag': (F.canvas, '#a89a83'),
    }
    for k, (fn, *a) in recipes.items():
        m = bpy.data.materials.new(k)
        F.make(m, fn, *a)
        MAT[k] = m


def join():
    dg = bpy.context.evaluated_depsgraph_get()
    bpy.ops.object.select_all(action='DESELECT')
    for o in PARTS:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode='OBJECT')
    o.name = 'xich_lo'
    return o


if __name__ == '__main__':
    F.clear()
    materials()
    build()
    o = join()
    o.data.calc_loop_triangles()
    print('triangles', len(o.data.loop_triangles), 'size', [round(x, 2) for x in o.dimensions], flush=True)
    if 'bake' in sys.argv:
        F.unwrap(o)
        size = int(sys.argv[sys.argv.index('bake') + 1])
        F.bake(o, 'build/finish/xich_lo', size)
    if 'cycles' in sys.argv or 'bake' in sys.argv:
        for n, cam in (('side', (2.7, 1.5, 1.25)), ('front', (1.35, 2.7, 1.45)), ('back', (-1.7, -2.4, 1.6))):
            if n in sys.argv or 'all' in sys.argv:
                F.stage([o], f'build/finish/xich_lo_{n}.png', cam=cam, aim=(0, .08, .72), samples=32)
