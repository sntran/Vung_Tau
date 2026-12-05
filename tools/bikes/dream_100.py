# ================================================================ a Dream-style underbone motorbike
# The same frame as the Cub. A bigger cream leg shield up to the handlebar cover, a dark body,
# a long flat seat with a chrome grab rail, a telescopic fork and a long chrome muffler.

# ---------------------------------------------------------------- leg shield (root)
# A shield for the front: a flat front face, round corners and short flat sides. Behind the
# sides, the back of each half tucks in to the frame.
# Slices along z: (z, front y, y where the flat side stops, y of the back edge, half width,
#                  x of the back edge)
LEG = [
    (0.18, -0.2, -0.16, -0.15, 0.17, 0.15),
    (0.22, -0.235, -0.17, -0.14, 0.2, 0.16),
    (0.27, -0.265, -0.185, -0.13, 0.218, 0.15),
    (0.32, -0.295, -0.21, -0.1, 0.215, 0.12),
    (0.35, -0.31, -0.225, -0.065, 0.225, 0.1),
    (0.4, -0.335, -0.25, -0.055, 0.232, 0.09),
    (0.46, -0.36, -0.275, -0.05, 0.238, 0.085),
    (0.5, -0.38, -0.295, -0.06, 0.242, 0.085),
    (0.53, -0.395, -0.31, -0.09, 0.244, 0.09),
    (0.57, -0.41, -0.325, -0.12, 0.245, 0.11),
    (0.62, -0.42, -0.335, -0.165, 0.244, 0.15),
    (0.68, -0.43, -0.345, -0.21, 0.238, 0.19),
    (0.74, -0.435, -0.35, -0.245, 0.225, 0.2),
    (0.79, -0.435, -0.355, -0.27, 0.205, 0.195),
    (0.84, -0.43, -0.36, -0.29, 0.195, 0.188),
    (0.875, -0.42, -0.36, -0.305, 0.155, 0.15),
]
TH = 0.016
RC = 0.03    # the radius of the corner between the flat front and the flat sides
def leg_half(z, yf, ys, yr, w, xi, nt=8, ns=5, na=6, nf=5):
    """The left half (+x) in plan, from the back edge to the middle of the front."""
    rc = max(0.004, min(RC, (ys - yf) * 0.8, w * 0.45))
    cx, cy = w - rc, yf + rc
    p1, c, p0 = Vector((xi, yr)), Vector((w, ys + 0.35 * (yr - ys))), Vector((w, ys))
    pts = []
    for k in range(nt):                                    # the tuck: a curve from the back edge to the side
        t = k / nt
        pts.append(p1 * (1 - t) ** 2 + c * 2 * (1 - t) * t + p0 * t * t)
    for k in range(ns):                                    # the flat side
        pts.append(Vector((w, lerp(ys, cy, k / ns))))
    for k in range(na):                                    # the round corner
        t = math.pi / 2 * k / na
        pts.append(Vector((cx + rc * math.cos(t), cy - rc * math.sin(t))))
    for k in range(nf + 1):                                # the flat front, to the middle
        pts.append(Vector((lerp(cx, 0.0, k / nf), yf)))
    return pts
def offset_in(pts, d):
    """Move each point of an open line in plan by d to its inner side (the side of the rider)."""
    out = []
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]; b = pts[min(len(pts) - 1, i + 1)]
        t = b - a
        if t.length < 1e-6:
            t = Vector((0.0, -1.0))
        t.normalize()
        out.append(p - Vector((-t.y, t.x)) * d)
    return out
def leg_row(z):
    zs = [r[0] for r in LEG]
    i = max(0, min(len(LEG) - 2, sum(1 for q in zs if q <= z) - 1))
    a, b = LEG[i], LEG[i + 1]; f = (z - a[0]) / (b[0] - a[0])
    return [z] + [a[k] + (b[k] - a[k]) * f for k in range(1, 6)]
def leg_ring(z, yf, ys, yr, w, xi):
    h = leg_half(z, yf, ys, yr, w, xi)
    hi = offset_in(h, TH)
    def full(q):
        return [Vector((p.x, p.y, z)) for p in q] + [Vector((-p.x, p.y, z)) for p in reversed(q[:-1])]
    return full(h) + list(reversed(full(hi)))
rings = [leg_ring(*r) for r in LEG]
B.add('root', loft(rings, lambda c, n: 'cream', subsurf=1))
def shield_pn(y, z):
    """The point of the outer face of the left half at (y, z), and its normal in plan: (x, nx, ny)."""
    h = leg_half(*leg_row(z), nt=24, ns=12)
    best = None
    for i in range(len(h) - 1):
        p, q = h[i], h[i + 1]
        if (p.y - y) * (q.y - y) <= 0 and abs(q.y - p.y) > 1e-9:
            f = (y - p.y) / (q.y - p.y)
            x = p.x + (q.x - p.x) * f
            if best is None or x > best[0]:
                t = (q - p).normalized()
                best = (x, -t.y, t.x)
    return best if best else (h[0].x, 0.0, 1.0)
def shield_x(y, z):
    return shield_pn(y, z)[0]
def shield_spot(side, cy, cz, a, b, p, mats, off=0.003, n=20):
    """A flat patch that lies on the side of the shield (a dark hole, a vent)."""
    rs = []
    for f, o in [(1.0, off - 0.004), (1.0, off), (0.9, off + 0.001)]:
        r = []
        for k in range(n):
            u, v = se(2 * math.pi * k / n, p)
            y = cy + a * f * u; z = cz + b * f * v
            x, nx, ny = shield_pn(y, z)
            r.append(Vector((side * (x + o * nx), y + o * ny, z)))
        rs.append(r)
    return loft(rs, mats, subsurf=0)
# the right side (-X): an upper hole and a round lower hole, a small vent near the top
B.add('root', shield_spot(-1, -0.18, 0.475, 0.046, 0.056, 2.4, 'black'))
B.add('root', shield_spot(-1, -0.175, 0.35, 0.03, 0.03, 2.0, 'black'))
for k in range(4):
    B.add('root', shield_spot(-1, -0.31, 0.70 + k * 0.014, 0.03, 0.004, 4.0, 'black', n=12))
# the left side (+X): one hole low down and a small grommet higher
B.add('root', shield_spot(1, -0.175, 0.43, 0.036, 0.042, 2.6, 'black'))
B.add('root', shield_spot(1, -0.31, 0.64, 0.011, 0.011, 2.0, 'black', n=12))

# ---------------------------------------------------------------- backbone and the rubber step (root)
BB = [Vector((0, -0.305, 0.875)), Vector((0, -0.285, 0.80)), Vector((0, -0.255, 0.73)), Vector((0, -0.215, 0.665)),
      Vector((0, -0.155, 0.595)), Vector((0, -0.085, 0.54)), Vector((0, -0.01, 0.508)), Vector((0, 0.06, 0.50)), Vector((0, 0.10, 0.505))]
BBS = [(0.045, 0.03), (0.05, 0.032), (0.055, 0.034), (0.058, 0.036), (0.06, 0.037), (0.06, 0.037), (0.06, 0.036), (0.07, 0.034), (0.08, 0.032)]
B.add('root', sweep(BB, BBS, 'paint', p=3.5))
TOP = [p + Vector((0, 0, h - 0.004)) for p, (w, h) in zip(BB, BBS)]
B.add('root', sweep(TOP[1:], [(0.05, 0.012)] * (len(TOP) - 1), 'rubber', p=4.0))
for k in range(12):        # the ribs across the step
    i = 1 + k * (len(TOP) - 2) / 12.0
    a = TOP[int(i)].lerp(TOP[min(int(i) + 1, len(TOP) - 1)], i - int(i)) + Vector((0, 0, 0.012))
    B.add('root', tube([a + Vector((-0.04, 0, 0)), a + Vector((0.04, 0, 0))], 0.004, 'rubber', n=6))
B.add('root', tube([STEER_TOP + STEER_DIR * -0.17, STEER_TOP + STEER_DIR * 0.10], 0.03, 'paint', n=12))

# ---------------------------------------------------------------- rear body (root)
# Slices along y: (y, z of the bottom of the sides, top z, half width). Square and tall under the
# long seat, a tunnel for the rear wheel up the middle.
BODY = [
    (0.00, 0.40, 0.54, 0.09),
    (0.035, 0.385, 0.61, 0.12),
    (0.08, 0.375, 0.65, 0.138),
    (0.15, 0.375, 0.664, 0.148),
    (0.25, 0.39, 0.668, 0.15),
    (0.36, 0.41, 0.668, 0.148),
    (0.45, 0.45, 0.668, 0.14),
    (0.53, 0.50, 0.668, 0.126),
    (0.61, 0.535, 0.665, 0.112),
    (0.70, 0.55, 0.66, 0.104),
    (0.78, 0.545, 0.655, 0.098),
    (0.85, 0.53, 0.647, 0.092),
    (0.90, 0.51, 0.635, 0.086),
    (0.935, 0.49, 0.61, 0.076),
    (0.955, 0.475, 0.575, 0.06),
]
R_ARCH, TW = 0.315, 0.05
def arch(y):
    dy = y - RA.y
    return RA.z + math.sqrt(R_ARCH ** 2 - dy ** 2) if abs(dy) < R_ARCH else -1.0
def body_ring2(y, zb, zt, w, n=22):
    zr = max(zb + 0.004, arch(y))
    zr = min(zr, zt - 0.012)
    pts = []
    zc, h = zb + (zt - zb) * 0.35, (zt - zb) * 0.65
    for k in range(n + 1):
        a, b = se(math.pi * k / n, 3.6)
        pts.append(Vector((-w * a, y, zc + h * b)))
    pts.append(Vector((w * 0.98, y, zb)))
    pts.append(Vector((TW, y, zb)))
    pts.append(Vector((TW, y, zr)))
    pts.append(Vector((-TW, y, zr)))
    pts.append(Vector((-TW, y, zb)))
    pts.append(Vector((-w * 0.98, y, zb)))
    return pts
rings = [body_ring2(*r) for r in BODY]
B.add('root', loft(rings, 'paint', subsurf=1))
def body_w(y, z):
    for a, b in zip(BODY, BODY[1:]):
        if a[0] <= y <= b[0]:
            f = (y - a[0]) / (b[0] - a[0])
            return a[3] + (b[3] - a[3]) * f
    return BODY[-1][3]
# The stripes: a red band along the top of the body under the seat, an orange line under it.
for side in (-1, 1):
    for z, h, m in [(0.632, 0.007, 'red'), (0.62, 0.0025, 'orange')]:
        pts = [Vector((side * (body_w(y, z) + 0.0015), y, z - 0.03 * max(0, y - 0.80) / 0.12)) for y in [0.03, 0.10, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.78, 0.86, 0.90]]
        B.add('root', sweep(pts, [(0.0015, h)] * len(pts), m, p=6, n=8, subsurf=0))
# The side cover under the front of the seat: a raised panel with slanted stripes.
for side in (-1, 1):
    poly = [(0.04, 0.44), (0.30, 0.44), (0.33, 0.50), (0.31, 0.585), (0.07, 0.585), (0.035, 0.52)]
    def ring(o, s=1.0):
        cy = sum(p[0] for p in poly) / len(poly); cz = sum(p[1] for p in poly) / len(poly)
        out = []
        for y, z in poly:
            yy = cy + (y - cy) * s; zz = cz + (z - cz) * s
            out.append(Vector((side * (body_w(yy, zz) + o), yy, zz)))
        return out
    B.add('root', loft([ring(-0.004), ring(0.004), ring(0.007, 0.94)], 'paint', subsurf=0))
    for k, (m, h) in enumerate([('red', 0.012), ('orange', 0.006), ('red', 0.004)]):
        z0 = 0.47 + k * 0.022
        pts = [Vector((side * (body_w(y, z0) + 0.0085), y, z0 + (y - 0.12) * 0.25)) for y in (0.12, 0.20, 0.29)]
        B.add('root', sweep(pts, [(0.0015, h)] * 3, m, p=6, n=8, subsurf=0))
# The inner rear fender over the wheel (black).
fr = []
for k in range(11):
    a = math.radians(10 + k * 15)
    d = Vector((0, math.cos(a), math.sin(a)))
    p = RA + d * (R_ARCH - 0.003)
    fr.append([p + Vector((x, 0, 0)) + d * dz for x, dz in [(-TW, 0.0), (TW, 0.0), (TW, 0.006), (-TW, 0.006)]])
B.add('root', loft(fr, 'black', subsurf=0))
# The end of the rear fender: black, down behind the wheel, the plate on it.
RF = [Vector((0, 0.93, 0.50)), Vector((0, 0.975, 0.46)), Vector((0, 1.0, 0.41)), Vector((0, 1.01, 0.36))]
B.add('root', sweep(RF, [(0.075, 0.012), (0.074, 0.012), (0.07, 0.012), (0.065, 0.01)], 'black', p=4))
B.add('root', xf(box(Vector((0, 0, 0)), (0.16, 0.004, 0.10), 'white', bevel=0.004), Matrix.Translation((0, 1.03, 0.40)) @ Matrix.Rotation(math.radians(-15), 4, 'X')))
# The tail light: a wide red lens in a black case under the end of the seat; amber signals at its sides.
B.add('root', box(Vector((0, 0.955, 0.57)), (0.15, 0.04, 0.06), 'black', bevel=0.012))
B.add('root', box(Vector((0, 0.973, 0.572)), (0.13, 0.008, 0.046), 'light_back', bevel=0.006))
for side in (-1, 1):
    c = Vector((side * 0.125, 0.94, 0.535))
    B.add('root', tube([Vector((side * 0.07, 0.94, 0.535)), c], 0.008, 'black', n=6))
    B.add('root', box(c + Vector((side * 0.02, 0, 0)), (0.045, 0.04, 0.03), 'glass_amber', bevel=0.008))

# ---------------------------------------------------------------- seat (seat joint)
# One long flat seat for two: from y -0.01 to 0.92, top near z 0.785.
SEAT = [(-0.01, 0.62, 0.70, 0.06), (0.01, 0.615, 0.755, 0.10), (0.05, 0.615, 0.775, 0.12), (0.14, 0.62, 0.784, 0.13),
        (0.30, 0.625, 0.786, 0.138), (0.50, 0.63, 0.786, 0.14), (0.70, 0.632, 0.786, 0.14), (0.82, 0.635, 0.784, 0.135),
        (0.88, 0.64, 0.776, 0.125), (0.91, 0.645, 0.762, 0.105), (0.925, 0.65, 0.742, 0.07), (0.93, 0.655, 0.72, 0.03)]
rings = []
for y, zb, zt, w in SEAT:
    r = []
    n = 28
    for k in range(n):
        t = 2 * math.pi * k / n
        sn = math.sin(t)
        if sn >= 0:
            a_, b_ = se(t, 2.6)
            z = zb + (zt - zb) * 0.45 + (zt - zb) * 0.55 * b_
        else:
            a_, b_ = se(t, 5.0)
            z = zb + (zt - zb) * 0.45 + (zt - zb) * 0.45 * b_
        r.append(Vector((w * a_, y, z)))
    rings.append(r)
B.add('seat', loft(rings, lambda c, n: 'black' if n.z < -0.4 else 'seat', subsurf=1))
# The grab rail: chrome, under the edge of the seat from the middle, around the back.
gr = []
for y in (0.40, 0.55, 0.70, 0.80):
    gr.append(Vector((-0.158, y, 0.668)))
for k in range(9):
    a = math.pi * k / 8
    gr.append(Vector((-0.158 * math.cos(a), 0.80 + 0.13 * math.sin(a), 0.668 - 0.006 * math.sin(a))))
for y in (0.80, 0.70, 0.55, 0.40):
    gr.append(Vector((0.158, y, 0.668)))
gr = [gr[0]] + [p for i, p in enumerate(gr[1:], 1) if (p - gr[i - 1]).length > 1e-4]
B.add('root', tube(gr, 0.011, 'chrome', n=10))
for side in (-1, 1):
    B.add('root', tube([Vector((side * 0.158, 0.40, 0.668)), Vector((side * 0.13, 0.36, 0.64))], 0.011, 'chrome', n=8))
    B.add('root', tube([Vector((side * 0.155, 0.62, 0.668)), Vector((side * 0.10, 0.62, 0.655))], 0.009, 'chrome', n=6))
# ---------------------------------------------------------------- engine (root, the frame holds it)
# The crankcase under the floor, the round covers on both sides; the cylinder lies forward
# inside the bottom of the shield.
cc = [ring_xz(y, 0, z, w, h, p=2.6, n=20) for y, z, w, h in
      [(-0.11, 0.285, 0.08, 0.065), (-0.07, 0.275, 0.12, 0.10), (0.04, 0.265, 0.13, 0.115), (0.13, 0.28, 0.11, 0.095), (0.185, 0.30, 0.065, 0.055)]]
B.add('root', loft(cc, 'aluminum', subsurf=1))
# right cover (clutch), round and a little proud; left cover (generator) bigger.
B.add('root', xf(revolve([(0.0, 0.0), (0.09, 0.0), (0.097, -0.014), (0.099, -0.032), (0.075, -0.047), (0.035, -0.052), (0.0, -0.052)], Vector((0, 0, 0)), n=28, mats='aluminum'), Matrix.Translation((-0.11, 0.035, 0.258))))
B.add('root', xf(revolve([(0.0, 0.0), (0.08, 0.0), (0.088, 0.012), (0.09, 0.035), (0.0, 0.04)], Vector((0, 0, 0)), n=24, mats='aluminum'), Matrix.Translation((0.10, -0.02, 0.28))))
ax0 = Vector((0, -0.08, 0.31)); ax1 = Vector((0, -0.27, 0.345))
cdir = (ax1 - ax0).normalized()
rot = cdir.to_track_quat('Y', 'Z').to_matrix().to_4x4()
for k in range(8):
    p = ax0.lerp(ax1, 0.1 + k * 0.11)
    B.add('root', xf(box(Vector((0, 0, 0)), (0.15 if k < 5 else 0.17, 0.007, 0.13 if k < 5 else 0.15), 'aluminum', bevel=0.003), Matrix.Translation(p) @ rot))
B.add('root', tube([ax0, ax1], 0.045, 'aluminum', n=12))
B.add('root', tube([Vector((0, -0.18, 0.38)), Vector((0, -0.15, 0.44))], 0.02, 'black', n=10))   # the carburetor to the frame

# The exhaust: down from the front of the head, back under the engine, into a long straight
# chrome muffler at the right that rises a little to its end behind the rear axle.
ex = [Vector((-0.01, -0.27, 0.32)), Vector((-0.025, -0.275, 0.22)), Vector((-0.06, -0.22, 0.14)), Vector((-0.12, -0.10, 0.14)),
      Vector((-0.155, 0.0, 0.17)), Vector((-0.165, 0.06, 0.19))]
B.add('root', tube(ex, 0.017, 'chrome', n=10))
MX = -0.168
def mz(y):
    return 0.195 + (y - 0.05) * 0.06
muf = [ring_xz(y, MX, mz(y), r, r, p=2.0, n=18) for y, r in
       [(0.05, 0.02), (0.09, 0.034), (0.14, 0.042), (0.80, 0.044), (0.86, 0.042), (0.885, 0.036), (0.895, 0.02), (0.90, 0.012)]]
B.add('root', loft(muf, 'chrome', subsurf=1))
B.add('root', tube([Vector((MX, 0.895, mz(0.895))), Vector((MX, 0.93, mz(0.93)))], 0.012, 'black', n=8))   # the tail pipe
# the heat shield: a curved chrome plate on the outer side of the front of the muffler
sh = []
for y in (0.16, 0.20, 0.44, 0.48):
    r = []
    for k in range(9):
        a = math.radians(-70 + k * 17.5)
        rr = 0.052 if 0.18 < y < 0.46 else 0.047
        r.append(Vector((MX - math.cos(a) * rr, y, mz(y) + math.sin(a) * rr)))
    sh.append(r)
B.add('root', loft(sh, 'stainless', cap0=False, cap1=False, subsurf=0))
B.add('root', tube([Vector((-0.10, 0.10, 0.25)), Vector((MX + 0.02, 0.12, mz(0.12) + 0.03))], 0.008, 'black', n=6))   # the bracket
# Foot pegs on a bar under the floor, the heel-toe shifter at the left, the brake pedal at the right.
B.add('root', tube([Vector((-0.17, 0.02, 0.235)), Vector((0.17, 0.02, 0.235))], 0.011, 'black', n=8))
for side in (-1, 1):
    B.add('root', tube([Vector((side * 0.17, 0.02, 0.235)), Vector((side * 0.27, 0.02, 0.235))], 0.021, 'rubber', n=10))
B.add('root', tube([Vector((0.14, -0.04, 0.29)), Vector((0.15, -0.09, 0.24)), Vector((0.21, -0.11, 0.24))], 0.008, 'chrome', n=6))
B.add('root', tube([Vector((0.14, -0.04, 0.29)), Vector((0.16, 0.07, 0.25)), Vector((0.21, 0.09, 0.26))], 0.008, 'chrome', n=6))
B.add('root', tube([Vector((-0.12, 0.04, 0.26)), Vector((-0.16, -0.10, 0.24)), Vector((-0.21, -0.13, 0.245))], 0.009, 'black', n=6))
B.add('root', tube([Vector((-0.13, 0.10, 0.30)), Vector((-0.155, 0.17, 0.37)), Vector((-0.165, 0.21, 0.365))], 0.008, 'black', n=6))  # kick start

# ---------------------------------------------------------------- swing arm, chain case, shocks (engine joint)
PIV = J['engine'].matrix_world.translation
cc = []
for t, h in [(0.0, 0.035), (0.1, 0.06), (0.5, 0.068), (0.85, 0.08), (1.0, 0.085), (1.08, 0.055)]:
    p = Vector((0.11, lerp(PIV.y - 0.06, RA.y, t), lerp(PIV.z - 0.02, RA.z, t)))
    cc.append(ring_xz(p.y, p.x, p.z, 0.025, h, p=2.6, n=16))
B.add('engine', loft(cc, 'gray', subsurf=1))      # the chain case
B.add('engine', tube([Vector((-0.10, PIV.y, PIV.z)), Vector((-0.10, RA.y - 0.02, RA.z))], 0.02, 'black', n=10))
B.add('engine', tube([Vector((-0.10, PIV.y, PIV.z)), Vector((0.10, PIV.y, PIV.z))], 0.02, 'black', n=10))
B.add('engine', tube([Vector((-0.12, RA.y, RA.z)), Vector((0.14, RA.y, RA.z))], 0.008, 'steel', n=8))
for side in (-1, 1):
    # the shocks: chrome, the springs open, from the axle up to the frame under the seat
    s0 = Vector((side * 0.13, RA.y - 0.02, RA.z + 0.04)); s1 = Vector((side * 0.13, RA.y - 0.05, 0.635))
    B.add('engine', tube([s0, s1], 0.010, 'chrome', n=8))
    B.add('engine', tube([s0.lerp(s1, 0.42), s1], 0.025, 'chrome', n=14))      # the chrome cover of the spring
    B.add('engine', tube([s0, s0.lerp(s1, 0.12)], 0.016, 'chrome', n=10))       # the bottom eye
    for k in range(5):
        a = s0.lerp(s1, 0.15 + k * 0.05); b = s0.lerp(s1, 0.175 + k * 0.05)
        B.add('engine', tube([a + Vector((0, 0.017, 0)), b + Vector((0, -0.017, 0))], 0.0045, 'chrome', n=5))
        B.add('engine', tube([b + Vector((0, -0.017, 0)), s0.lerp(s1, 0.2 + k * 0.05) + Vector((0, 0.017, 0))], 0.0045, 'chrome', n=5))
# ---------------------------------------------------------------- wheels
def wheel(center, joint, front):
    tire = revolve([(R_RIM - 0.004, -0.024), (R_RIM + 0.02, -0.033), (R_TIRE - 0.02, -0.032), (R_TIRE - 0.004, -0.018), (R_TIRE, 0.0),
                    (R_TIRE - 0.004, 0.018), (R_TIRE - 0.02, 0.032), (R_RIM + 0.02, 0.033), (R_RIM - 0.004, 0.024)], center, n=32, mats='tire')
    B.add(joint, tire)
    B.add(joint, revolve([(R_RIM + 0.004, 0.026), (R_RIM - 0.006, 0.022), (R_RIM - 0.012, 0.012), (R_RIM - 0.014, 0.0), (R_RIM - 0.012, -0.012),
                          (R_RIM - 0.006, -0.022), (R_RIM + 0.004, -0.026)], center, n=32, mats='chrome'))
    # the drum hub: big on the brake side
    B.add(joint, revolve([(0.012, -0.06), (0.03, -0.06), (0.045, -0.05), (0.05, -0.03), (0.07, -0.025), (0.072, 0.0), (0.07, 0.025), (0.05, 0.03),
                          (0.045, 0.05), (0.03, 0.06), (0.012, 0.06)], center, n=20, mats='aluminum'))
    spokes = []
    for k in range(36):
        a = 2 * math.pi * k / 36
        sx = 0.03 if k % 2 else -0.03
        hub_a = a + (0.35 if k % 4 < 2 else -0.35)
        p0 = center + Vector((sx, math.cos(hub_a) * 0.055, math.sin(hub_a) * 0.055))
        p1 = center + Vector((sx * 0.25, math.cos(a) * (R_RIM - 0.012), math.sin(a) * (R_RIM - 0.012)))
        B.add(joint, tube([p0, p1], 0.0022, 'steel', n=3, caps=False, smooth=False))

wheel(FA, 'front_wheel', True)
wheel(RA, 'rear_wheel', False)


# ---------------------------------------------------------------- fork (steered): telescopic, fender, handlebar cover
def on_axis(t):
    return STEER_TOP + STEER_DIR * t
AXLE_T = (FA - STEER_TOP).dot(STEER_DIR)
for side in (-1, 1):
    x = side * 0.072
    top = on_axis(-0.12) + Vector((x, 0, 0)); mid = on_axis(0.27) + Vector((x, 0, 0))
    bot = FA + Vector((x, 0.0, 0.0))
    B.add('fork', tube([top, mid + STEER_DIR * 0.02], 0.016, 'chrome', n=12))                  # the inner tube
    B.add('fork', sweep([mid, mid.lerp(bot, 0.5), bot + Vector((0, 0.0, -0.02))],
                        [(0.022, 0.024), (0.022, 0.024), (0.02, 0.03)], 'aluminum', p=2.2, n=12, subsurf=0))   # the slider
    B.add('fork', tube([mid - STEER_DIR * 0.01, mid + STEER_DIR * 0.012], 0.025, 'black', n=12))           # the seal
B.add('fork', tube([FA + Vector((-0.08, 0, 0)), FA + Vector((0.08, 0, 0))], 0.008, 'steel', n=8))
B.add('fork', box(on_axis(-0.12), (0.19, 0.06, 0.03), 'black', bevel=0.008))        # the bottom bridge
# The black cover over the top of the fork, between the fender and the shield; an amber reflector on it.
cv = [on_axis(-0.06), on_axis(0.02), on_axis(0.08), on_axis(0.13)]
B.add('fork', sweep([p + Vector((0, 0.01, 0)) for p in cv], [(0.105, 0.035), (0.105, 0.038), (0.10, 0.04), (0.095, 0.036)], 'black', p=3.0, n=16))
for side in (-1, 1):
    c = on_axis(0.06) + Vector((side * 0.106, -0.005, 0))
    B.add('fork', box(c, (0.004, 0.022, 0.035), 'glass_amber', bevel=0.003))
# The front fender: black, close over the tire.
fr = []
for k in range(12):
    a = math.radians(28 + k * 8.0)
    d = Vector((0, -math.cos(a), math.sin(a)))
    p = FA + d * 0.31
    sec = [(-0.058, -0.03), (-0.06, 0.0), (-0.05, 0.012), (0.0, 0.016), (0.05, 0.012), (0.06, 0.0), (0.058, -0.03),
           (0.052, -0.03), (0.054, -0.002), (0.0, 0.006), (-0.054, -0.002), (-0.052, -0.03)]
    fr.append([p + Vector((x, 0, 0)) + d * dz for x, dz in sec])
B.add('fork', loft(fr, 'black', subsurf=1))
for side in (-1, 1):   # the stays from the fender to the sliders
    B.add('fork', tube([FA + Vector((side * 0.06, -0.10, 0.27)), FA + Vector((side * 0.075, -0.01, 0.13))], 0.006, 'black', n=6))

# The handlebar cover: black, square, the headlight in its front face, the speedometer on top,
# the amber signals at its front corners.
HC = [(-0.475, 0.885, 0.985, 0.105), (-0.465, 0.87, 1.005, 0.13), (-0.44, 0.86, 1.025, 0.14), (-0.38, 0.855, 1.04, 0.142),
      (-0.30, 0.855, 1.045, 0.135), (-0.24, 0.862, 1.04, 0.122), (-0.205, 0.875, 1.03, 0.10), (-0.185, 0.895, 1.015, 0.07)]
rings = [ring_xz(y, 0, (zb + zt) / 2, w, (zt - zb) / 2, p=6.0, n=28) for y, zb, zt, w in HC]
B.add('fork', loft(rings, 'black', subsurf=1))
# the headlight: a wide lens with round corners, set in the front face
hl = [ring_xz(y, 0, 0.935, w, h, p=4.0, n=24) for y, w, h in [(-0.462, 0.085, 0.036), (-0.468, 0.082, 0.034), (-0.472, 0.075, 0.03)]]
B.add('fork', loft(hl, 'chrome', subsurf=0))
B.add('fork', loft([ring_xz(-0.473, 0, 0.935, 0.074, 0.029, p=4.0, n=24), ring_xz(-0.476, 0, 0.935, 0.07, 0.026, p=4.0, n=24)], 'light_front', subsurf=0))
for side in (-1, 1):
    B.add('fork', box(Vector((side * 0.112, -0.452, 0.935)), (0.03, 0.03, 0.03), 'glass_amber', bevel=0.008))
# the speedometer: an oval dome with a dark face, on top of the cover
B.add('fork', loft([ring_xy(z, -0.32, 0, w, d, p=4.0, n=16) for z, w, d in [(1.04, 0.085, 0.05), (1.058, 0.08, 0.046), (1.064, 0.07, 0.038)]],
                   lambda c, n: 'glass_dark' if n.z > 0.8 else 'black', subsurf=0))
# The bar: out of the sides of the cover to the grips (x 0.21 to 0.34, y -0.19, z 0.99).
for side in (-1, 1):
    B.add('fork', tube([Vector((side * 0.11, -0.24, 0.985)), Vector((side * 0.16, -0.22, 0.988)), Vector((side * 0.215, -0.20, 0.99))], 0.011, 'chrome', n=10))
    B.add('fork', tube([Vector((side * 0.21, -0.198, 0.99)), Vector((side * 0.34, -0.185, 0.992))], 0.0165, 'rubber', n=12))
    B.add('fork', box(Vector((side * 0.195, -0.205, 0.99)), (0.035, 0.045, 0.045), 'black', bevel=0.008))
    B.add('fork', tube([Vector((side * 0.20, -0.24, 0.995)), Vector((side * 0.26, -0.255, 0.995)), Vector((side * 0.33, -0.235, 0.99))], 0.006, 'chrome', n=6))
    # mirrors: round, on tall stems
    m0 = Vector((side * 0.17, -0.21, 1.01)); m1 = Vector((side * 0.215, -0.20, 1.17))
    B.add('fork', tube([m0, m0.lerp(m1, 0.6) + Vector((-side * 0.01, 0, 0)), m1], 0.006, 'chrome', n=6))
    mc = m1 + Vector((0, 0, 0.045))
    B.add('fork', xf(revolve([(0.0, 0.0), (0.048, 0.0), (0.05, 0.008), (0.044, 0.02), (0.0, 0.024)], Vector((0, 0, 0)), n=16, mats='black'),
                     Matrix.Translation(mc) @ Matrix.Rotation(math.radians(-90), 4, 'Z')))
    B.add('fork', loft([ring_xz(mc.y + 0.004, mc.x, mc.z, 0.044, 0.044, p=2, n=16), ring_xz(mc.y + 0.006, mc.x, mc.z, 0.044, 0.044, p=2, n=16)], 'glass', subsurf=0))
# ---------------------------------------------------------------- stands
st = J['stand'].matrix_world.translation
B.add('stand', tube([Vector((-0.12, st.y, st.z)), Vector((0.12, st.y, st.z))], 0.012, 'black'))
for side in (-1, 1):
    B.add('stand', tube([Vector((side * 0.12, st.y, st.z)), Vector((side * 0.13, st.y + 0.18, st.z - 0.015))], 0.012, 'black'))
B.add('stand', tube([Vector((0.10, st.y, st.z)), Vector((0.16, st.y - 0.03, st.z + 0.01))], 0.008, 'black'))
ss = J['side_stand'].matrix_world.translation
B.add('side_stand', tube([ss, ss + Vector((0.015, 0.21, -0.01))], 0.011, 'black'))
