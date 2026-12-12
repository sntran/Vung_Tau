# ---------------------------------------------------------------- leg shield (root)
# A shield for the front: a flat front face, round corners and short flat sides. At knee height
# and below, the back of each side tucks in toward the frame; above that the sides stop short.
# Slices along z: (z, front y, y where the flat side stops, y of the back edge, half width,
#                  x of the back edge)
LEG = [
    (0.15, -0.16, -0.145, -0.14, 0.13, 0.125),
    (0.18, -0.20, -0.15, -0.135, 0.175, 0.16),
    (0.22, -0.235, -0.165, -0.13, 0.20, 0.17),
    (0.27, -0.255, -0.18, -0.13, 0.215, 0.16),
    (0.33, -0.285, -0.205, -0.125, 0.225, 0.145),
    (0.343, -0.29, -0.21, 0.03, 0.228, 0.115),
    (0.36, -0.295, -0.215, 0.055, 0.23, 0.11),
    (0.42, -0.315, -0.235, 0.055, 0.232, 0.11),
    (0.48, -0.345, -0.265, 0.05, 0.235, 0.112),
    (0.54, -0.355, -0.275, -0.035, 0.235, 0.13),
    (0.60, -0.36, -0.28, -0.10, 0.235, 0.17),
    (0.66, -0.365, -0.285, -0.155, 0.232, 0.205),
    (0.72, -0.37, -0.29, -0.20, 0.225, 0.212),
    (0.77, -0.373, -0.293, -0.235, 0.21, 0.198),
    (0.81, -0.375, -0.295, -0.258, 0.18, 0.17),
    (0.83, -0.372, -0.30, -0.27, 0.14, 0.132),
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
for side in (-1, 1):
    rings_ = []
    for f, off in [(1.0, -0.002), (1.0, 0.004), (0.85, 0.007)]:
        r = []
        for k in range(24):
            a = 2 * math.pi * k / 24
            u, v = se(a, 2.6)
            y = -0.17 + 0.06 * f * u; z = 0.456 + 0.047 * f * v
            x, nx, ny = shield_pn(y, z)
            r.append(Vector((side * (x + off * nx), y + off * ny, z)))
        rings_.append(r)
    B.add('root', loft(rings_, 'cream', subsurf=0))
    x, nx, ny = shield_pn(-0.30, 0.576)
    g = Vector((side * (x + 0.003), -0.30, 0.576))
    B.add('root', xf(revolve([(0.0, 0.0), (0.011, 0.0), (0.012, 0.004), (0.0, 0.006)], Vector((0, 0, 0)), n=12, mats='black'),
                     Matrix.Translation(g) @ Matrix.Rotation(math.radians(-90 * side), 4, 'Y')))

# ---------------------------------------------------------------- backbone cover (root)
# The pressed-steel backbone: from the head tube, back and down behind the shield to the
# floor, then into the body under the seat. It shows as a band behind the shield wings.
BB = [Vector((0, -0.31, 0.845)), Vector((0, -0.295, 0.80)), Vector((0, -0.27, 0.70)), Vector((0, -0.235, 0.60)),
      Vector((0, -0.17, 0.52)), Vector((0, -0.08, 0.475)), Vector((0, 0.01, 0.462)), Vector((0, 0.09, 0.46)),
      Vector((0, 0.15, 0.475))]
BBS = [(0.045, 0.04), (0.05, 0.042), (0.058, 0.045), (0.065, 0.047), (0.07, 0.048), (0.075, 0.048), (0.08, 0.045),
       (0.085, 0.04), (0.09, 0.04)]
B.add('root', sweep(BB, BBS, 'paint', p=3.5))
B.add('root', tube([STEER_TOP + STEER_DIR * -0.17, STEER_TOP + STEER_DIR * 0.10], 0.03, 'paint', n=12))

# ---------------------------------------------------------------- rear body and rear fender (root)
# Slices along y: (y, z of the bottom of the sides, top z, half width). A tunnel for the rear
# wheel is cut up the middle where the wheel is.
BODY = [
    (0.045, 0.35, 0.49, 0.11),
    (0.08, 0.345, 0.545, 0.125),
    (0.125, 0.35, 0.60, 0.132),
    (0.17, 0.365, 0.628, 0.138),
    (0.25, 0.385, 0.638, 0.142),
    (0.35, 0.40, 0.643, 0.142),
    (0.44, 0.43, 0.646, 0.135),
    (0.51, 0.48, 0.646, 0.12),
    (0.57, 0.53, 0.643, 0.10),
    (0.64, 0.555, 0.636, 0.082),
    (0.72, 0.535, 0.618, 0.076),
    (0.80, 0.50, 0.595, 0.072),
    (0.86, 0.47, 0.585, 0.068),
    (0.90, 0.42, 0.565, 0.064),
    (0.93, 0.35, 0.50, 0.058),
    (0.95, 0.30, 0.42, 0.05),
    (0.958, 0.29, 0.36, 0.036),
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
    for k in range(n + 1):                        # the top and the sides, right (-x) to left (+x)
        t = -math.pi / 2 - math.pi * k / n * -1 if False else math.pi * k / n
        a, b = se(t, 3.0)                       # t 0..pi: a 1..-1, b 0..1..0
        pts.append(Vector((-w * a, y, zc + h * b)))
    # the bottom, from the left side back to the right side, around the tunnel
    pts.append(Vector((w * 0.98, y, zb)))
    pts.append(Vector((TW, y, zb)))
    pts.append(Vector((TW, y, zr)))
    pts.append(Vector((-TW, y, zr)))
    pts.append(Vector((-TW, y, zb)))
    pts.append(Vector((-w * 0.98, y, zb)))
    return pts
rings = [body_ring2(*r) for r in BODY]
B.add('root', loft(rings, 'paint', subsurf=1))
# The side panel: a raised rounded panel in the paint color under the seat, a light stripe on it,
# and a light stripe along the top of the body under the seat.
for side in (-1, 1):
    oc = Vector((side * 0.143, 0.25, 0.47))
    def rr(k, n=28, a=0.14, b=0.075, p=3.2):
        t = 2 * math.pi * k / n
        u, v = se(t, p)
        return Vector((oc.x, oc.y + a * u, oc.z + b * v))
    ov = [rr(k) for k in range(28)]
    ov0 = [v + Vector((-side * 0.006, 0, 0)) for v in ov]
    ov1 = [v + Vector((side * 0.004, 0, 0)) for v in ov]
    ov2 = [oc + (v - oc) * 0.9 + Vector((side * 0.007, 0, 0)) for v in ov]
    B.add('root', loft([ov0, ov1, ov2], 'paint', subsurf=0))
    B.add('root', box(Vector((side * 0.146, 0.26, 0.60)), (0.003, 0.20, 0.022), 'trim', bevel=0.003))   # the name plate (plain)
# The inner rear fender over the wheel (black).
fr = []
for k in range(11):
    a = math.radians(10 + k * 15)
    d = Vector((0, math.cos(a), math.sin(a)))
    p = RA + d * (R_ARCH - 0.003)
    fr.append([p + Vector((x, 0, 0)) + d * dz for x, dz in [(-TW, 0.0), (TW, 0.0), (TW, 0.006), (-TW, 0.006)]])
B.add('root', loft(fr, 'black', subsurf=0))
# The plate on a bracket at the end of the fender.
B.add('root', box(Vector((0, 0.935, 0.44)), (0.06, 0.03, 0.02), 'black'))
B.add('root', xf(box(Vector((0, 0, 0)), (0.16, 0.004, 0.10), 'white', bevel=0.004), Matrix.Translation((0, 0.95, 0.40)) @ Matrix.Rotation(math.radians(-12), 4, 'X')))
# The tail light: a square red lens in a chrome rim on top of the end of the fender, and the
# round amber rear signals on stalks at the sides of the rack.
B.add('root', box(Vector((0, 0.905, 0.585)), (0.07, 0.05, 0.04), 'black', bevel=0.01))
B.add('root', box(Vector((0, 0.93, 0.63)), (0.105, 0.03, 0.08), 'chrome', bevel=0.01))
B.add('root', box(Vector((0, 0.944, 0.63)), (0.09, 0.006, 0.066), 'light_back', bevel=0.006))
for side in (-1, 1):
    c = Vector((side * 0.135, 0.80, 0.665))
    B.add('root', tube([Vector((side * 0.095, 0.80, 0.675)), c], 0.008, 'chrome', n=6))
    B.add('root', xf(revolve([(0.0, 0.0), (0.028, 0.0), (0.031, 0.025), (0.024, 0.045), (0.0, 0.05)], Vector((0, 0, 0)), n=12, mats='glass_amber'),
                     Matrix.Translation(c) @ Matrix.Rotation(math.radians(90), 4, 'Z')))

# ---------------------------------------------------------------- rack (root)
# Flat and wide, from the back of the seat over the end of the fender, a chrome plate with
# long slots on top, the front bent up behind the seat.
RK = 0.71
Y0, Y1, XR = 0.47, 0.90, 0.112
frame = []
for k in range(24):           # a rounded rectangle, in the plane z = RK
    t = 2 * math.pi * k / 24
    u, v = se(t, 5.0)
    frame.append(Vector((XR * v, (Y0 + Y1) / 2 + (Y1 - Y0) / 2 * u, RK)))
frame.append(frame[0])
B.add('root', tube(frame, 0.008, 'chrome', n=8, caps=False))
B.add('root', box(Vector((0, 0.69, RK)), (0.19, 0.34, 0.004), 'chrome'))
for k in range(5):
    B.add('root', box(Vector((0, 0.56 + 0.065 * k, RK + 0.001)), (0.15, 0.022, 0.0045), 'black'))
for side in (-1, 1):
    B.add('root', tube([Vector((side * 0.10, Y0 + 0.01, RK)), Vector((side * 0.10, Y0 - 0.005, RK + 0.06)), Vector((side * 0.06, Y0 - 0.012, RK + 0.075))], 0.008, 'chrome', n=8))
    B.add('root', tube([Vector((side * 0.085, 0.44, 0.645)), Vector((side * 0.10, Y0 + 0.01, RK))], 0.008, 'chrome', n=8))
    B.add('root', tube([Vector((side * 0.105, 0.70, RK)), Vector((side * 0.077, 0.66, 0.625))], 0.007, 'chrome', n=6))
    B.add('root', tube([Vector((side * 0.105, 0.84, RK)), Vector((side * 0.07, 0.86, 0.58))], 0.007, 'chrome', n=6))
B.add('root', tube([Vector((-0.06, Y0 - 0.012, RK + 0.075)), Vector((0.06, Y0 - 0.012, RK + 0.075))], 0.008, 'chrome', n=8))

# ---------------------------------------------------------------- seat (seat joint)
# One rider seat: from y 0.06 to 0.44, top near z 0.75, wider at the back.
SEAT = [(0.04, 0.62, 0.70, 0.05), (0.06, 0.62, 0.75, 0.10), (0.10, 0.625, 0.772, 0.125), (0.20, 0.63, 0.78, 0.135),
        (0.32, 0.635, 0.782, 0.138), (0.39, 0.64, 0.776, 0.13), (0.42, 0.645, 0.76, 0.11), (0.435, 0.65, 0.735, 0.07), (0.44, 0.655, 0.71, 0.03)]
rings = []
for y, zb, zt, w in SEAT:
    # a soft cushion: round on top, the sides straight down to a flat base
    r = []
    n = 28
    for k in range(n):
        t = 2 * math.pi * k / n
        c, sn = math.cos(t), math.sin(t)
        if sn >= 0:
            a_, b_ = se(t, 2.3)
            z = zb + (zt - zb) * 0.45 + (zt - zb) * 0.55 * b_
        else:
            a_, b_ = se(t, 5.0)
            z = zb + (zt - zb) * 0.45 + (zt - zb) * 0.45 * b_
        r.append(Vector((w * a_, y, z)))
    rings.append(r)
B.add('seat', loft(rings, lambda c, n: 'black' if n.z < -0.4 else 'seat', subsurf=1))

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
# The exhaust: down from the front of the head, back under the engine, into the long muffler at the right.
ex = [Vector((-0.01, -0.27, 0.32)), Vector((-0.025, -0.275, 0.22)), Vector((-0.06, -0.22, 0.135)), Vector((-0.12, -0.10, 0.13)),
      Vector((-0.155, 0.08, 0.15)), Vector((-0.165, 0.17, 0.17))]
B.add('root', tube(ex, 0.017, 'chrome', n=10))
MX = -0.165
muf = [ring_xz(y, MX, z, r, r, p=2.0, n=18) for y, z, r in
       [(0.16, 0.168, 0.02), (0.21, 0.175, 0.036), (0.28, 0.18, 0.04), (0.74, 0.205, 0.041), (0.83, 0.212, 0.038), (0.87, 0.214, 0.03), (0.885, 0.215, 0.012)]]
B.add('root', loft(muf, 'chrome', subsurf=1))
sh = [ring_xz(y, MX - 0.03, z + 0.01, 0.012, 0.034, p=3, n=12) for y, z in [(0.36, 0.188), (0.40, 0.19), (0.56, 0.198), (0.60, 0.2)]]
B.add('root', loft(sh, 'stainless', subsurf=1))
# Foot pegs on a bar under the floor, the heel-toe shifter at the left, the brake pedal at the right.
B.add('root', tube([Vector((-0.17, 0.02, 0.235)), Vector((0.17, 0.02, 0.235))], 0.011, 'black', n=8))
for side in (-1, 1):
    B.add('root', tube([Vector((side * 0.17, 0.02, 0.235)), Vector((side * 0.27, 0.02, 0.235))], 0.021, 'rubber', n=10))
B.add('root', tube([Vector((0.14, -0.04, 0.29)), Vector((0.15, -0.09, 0.24)), Vector((0.21, -0.11, 0.24))], 0.008, 'chrome', n=6))
B.add('root', tube([Vector((0.14, -0.04, 0.29)), Vector((0.16, 0.07, 0.25)), Vector((0.21, 0.09, 0.26))], 0.008, 'chrome', n=6))
B.add('root', tube([Vector((-0.12, 0.04, 0.26)), Vector((-0.16, -0.10, 0.24)), Vector((-0.21, -0.13, 0.245))], 0.009, 'black', n=6))
B.add('root', tube([Vector((-0.13, 0.10, 0.30)), Vector((-0.155, 0.17, 0.37)), Vector((-0.165, 0.21, 0.365))], 0.008, 'chrome', n=6))  # kick start

# ---------------------------------------------------------------- swing arm, chain case, shocks (engine joint)
PIV = J['engine'].matrix_world.translation
cc = []
for t, h in [(0.0, 0.035), (0.1, 0.06), (0.5, 0.068), (0.85, 0.08), (1.0, 0.085), (1.08, 0.055)]:
    p = Vector((0.11, lerp(PIV.y - 0.06, RA.y, t), lerp(PIV.z - 0.02, RA.z, t)))
    cc.append(ring_xz(p.y, p.x, p.z, 0.025, h, p=2.6, n=16))
B.add('engine', loft(cc, 'paint', subsurf=1))      # the chain case
B.add('engine', tube([Vector((-0.10, PIV.y, PIV.z)), Vector((-0.10, RA.y - 0.02, RA.z))], 0.02, 'paint', n=10))
B.add('engine', tube([Vector((-0.10, PIV.y, PIV.z)), Vector((0.10, PIV.y, PIV.z))], 0.02, 'black', n=10))
B.add('engine', tube([Vector((-0.12, RA.y, RA.z)), Vector((0.14, RA.y, RA.z))], 0.008, 'steel', n=8))
for side in (-1, 1):
    s0 = Vector((side * 0.13, RA.y - 0.03, RA.z + 0.04)); s1 = Vector((side * 0.13, RA.y - 0.06, 0.625))
    B.add('engine', tube([s0, s0.lerp(s1, 0.3)], 0.011, 'chrome', n=8))
    B.add('engine', tube([s0.lerp(s1, 0.45), s1], 0.024, 'paint', n=12))     # the cover of the spring
    for k in range(4):   # the spring coils under the cover
        B.add('engine', tube([s0.lerp(s1, 0.12 + k * 0.08), s0.lerp(s1, 0.14 + k * 0.08)], 0.018, 'chrome', n=8))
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

# ---------------------------------------------------------------- fork (steered): leading link, fender, handlebar cover
def on_axis(t):
    return STEER_TOP + STEER_DIR * t
for side in (-1, 1):
    x = side * 0.075
    top = on_axis(-0.12) + Vector((x, 0, 0)); bot = on_axis(0.47) + Vector((x, 0, 0))
    # the pressed-steel leg: broad from the front, the color of the body
    B.add('fork', sweep([top, top.lerp(bot, 0.3), top.lerp(bot, 0.8), bot], [(0.024, 0.042), (0.024, 0.044), (0.022, 0.04), (0.02, 0.028)], 'paint', p=2.8, n=12, subsurf=0))
    # the link forward to the axle, and the small shock in front of the leg
    B.add('fork', tube([bot, FA + Vector((x * 0.95, 0, 0))], 0.012, 'black', n=8))
    B.add('fork', tube([FA + Vector((x * 0.95, 0.0, 0.0)) + Vector((0, -0.02, 0.03)), bot.lerp(top, 0.35) + Vector((0, -0.04, 0))], 0.011, 'chrome', n=8))
B.add('fork', tube([FA + Vector((-0.08, 0, 0)), FA + Vector((0.08, 0, 0))], 0.008, 'steel', n=8))
B.add('fork', tube([on_axis(-0.10) + Vector((-0.075, 0, 0)), on_axis(-0.10) + Vector((0.075, 0, 0))], 0.02, 'paint', n=8))
# The front fender: deep, the color of the body.
fr = []
for k in range(14):
    a = math.radians(60 + k * 10.4)
    d = Vector((0, -math.cos(a), math.sin(a)))
    p = FA + d * 0.315
    sec = [(-0.058, -0.035), (-0.06, 0.0), (-0.05, 0.012), (0.0, 0.016), (0.05, 0.012), (0.06, 0.0), (0.058, -0.035),
           (0.052, -0.035), (0.054, -0.002), (0.0, 0.006), (-0.054, -0.002), (-0.052, -0.035)]
    fr.append([p + Vector((x, 0, 0)) + d * dz for x, dz in sec])
B.add('fork', loft(fr, 'paint', subsurf=1))

# The handlebar cover: small and round, around the top of the steering axis; the round headlight
# in front, the speedometer on top, the round amber signals on stalks at its sides.
HC = [(-0.345, 0.885, 0.995, 0.06), (-0.33, 0.865, 1.01, 0.085), (-0.29, 0.855, 1.02, 0.098), (-0.235, 0.862, 1.022, 0.095),
      (-0.185, 0.885, 1.012, 0.078), (-0.155, 0.915, 0.995, 0.05), (-0.145, 0.935, 0.98, 0.025)]
rings = [ring_xz(y, 0, (zb + zt) / 2, w, (zt - zb) / 2, p=2.6, n=24) for y, zb, zt, w in HC]
B.add('fork', loft(rings, 'paint', subsurf=1))
# the covers of the fork top, down from the cover to the legs, in front of the shield
for side in (-1, 1):
    a = on_axis(-0.14) + Vector((side * 0.06, -0.02, 0)); b = on_axis(0.08) + Vector((side * 0.07, -0.01, 0))
    B.add('fork', sweep([a, a.lerp(b, 0.5), b], [(0.03, 0.035), (0.03, 0.035), (0.028, 0.03)], 'paint', p=2.6, n=12, subsurf=0))
HL = Vector((0, -0.352, 0.94))
B.add('fork', xf(revolve([(0.0, 0.03), (0.06, 0.03), (0.072, 0.02), (0.076, 0.0), (0.074, -0.012), (0.066, -0.016)], Vector((0, 0, 0)), n=28, mats='chrome'),
                 Matrix.Translation(HL) @ Matrix.Rotation(math.radians(90), 4, 'Z') @ Matrix.Rotation(math.radians(-6), 4, 'Y')))
B.add('fork', xf(revolve([(0.0, -0.02), (0.04, -0.017), (0.064, -0.012), (0.0665, -0.014)], Vector((0, 0, 0)), n=28, mats='light_front'),
                 Matrix.Translation(HL) @ Matrix.Rotation(math.radians(90), 4, 'Z') @ Matrix.Rotation(math.radians(-6), 4, 'Y')))
# the speedometer: an oval dome with a dark face
B.add('fork', loft([ring_xy(z, -0.255, 0, w, d, p=2.2, n=16) for z, w, d in [(1.015, 0.06, 0.042), (1.035, 0.056, 0.038), (1.042, 0.046, 0.03)]],
                   lambda c, n: 'glass_dark' if n.z > 0.8 else 'black', subsurf=0))
# The bar: from the sides of the cover, back to the grips (x 0.21 to 0.34, y -0.19, z 0.99).
for side in (-1, 1):
    B.add('fork', tube([Vector((side * 0.08, -0.255, 0.975)), Vector((side * 0.15, -0.235, 0.985)), Vector((side * 0.215, -0.20, 0.99))], 0.011, 'chrome', n=10))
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
    # the round front signals on stalks out of the sides of the cover
    c = Vector((side * 0.135, -0.30, 0.95))
    B.add('fork', tube([Vector((side * 0.08, -0.30, 0.95)), c], 0.008, 'paint', n=6))
    B.add('fork', xf(revolve([(0.0, 0.0), (0.028, 0.0), (0.032, -0.018), (0.026, -0.034), (0.0, -0.04)], Vector((0, 0, 0)), n=16, mats='glass_amber'),
                     Matrix.Translation(c + Vector((0, 0.01, 0))) @ Matrix.Rotation(math.radians(90), 4, 'Z')))
    B.add('fork', xf(revolve([(0.0, 0.0), (0.028, 0.0), (0.03, 0.02), (0.0, 0.03)], Vector((0, 0, 0)), n=16, mats='black'),
                     Matrix.Translation(c + Vector((0, 0.01, 0))) @ Matrix.Rotation(math.radians(90), 4, 'Z')))
# ---------------------------------------------------------------- stands
st = J['stand'].matrix_world.translation
B.add('stand', tube([Vector((-0.12, st.y, st.z)), Vector((0.12, st.y, st.z))], 0.012, 'black'))
for side in (-1, 1):
    B.add('stand', tube([Vector((side * 0.12, st.y, st.z)), Vector((side * 0.13, st.y + 0.18, st.z - 0.015))], 0.012, 'black'))
B.add('stand', tube([Vector((0.10, st.y, st.z)), Vector((0.16, st.y - 0.03, st.z + 0.01))], 0.008, 'black'))
ss = J['side_stand'].matrix_world.translation
B.add('side_stand', tube([ss, ss + Vector((0.015, 0.21, -0.01))], 0.011, 'black'))
