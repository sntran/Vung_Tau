"""The drawing of the plain working xích lô of the South (plan 0040, R6 and R8).

x: right, y: to the front, z: up, in meters. The wheels are at the places of the xích lô of the
traffic (data/traffic.json), and the seat and the footrest have the heights of its goods
(data/world/wide_level.json).

The photos that I measured (SOURCES, each with an open license; docs/playtests/0040-report.md shows
them): the frame of tubes with old blue paint, the sides of bare sheet metal with rivets, the bar of
steel behind the seat that the driver holds, the long footrest that goes up at its front, the roof
of cloth that turns about one bolt at each side, and the three wheels of a bicycle.
"""

from __future__ import annotations

import math

import numpy as np

SOURCES = [
    "https://commons.wikimedia.org/wiki/File:Saigon_Cyclo.jpg (2003-12-19, Daniel Werner, CC BY-SA 1.0): from the front and the side",
    "https://commons.wikimedia.org/wiki/File:Rickshaw_in_Hochiminh_city.jpg (2007-03-23, Jame Healy, CC BY-SA 2.0): from the back and the side",
    "https://commons.wikimedia.org/wiki/File:Bui_Vien_St.%E3%83%96%E3%82%A4%E3%83%B4%E3%82%A3%E3%82%A8%E3%83%B3%E9%80%9A%E3%82%8A_Th%C3%A0nh_ph%E1%BB%91_H%E1%BB%93_Ch%C3%AD_Minh_%E5%9F%8E%E8%88%97%E8%83%A1%E5%BF%97%E6%98%8E_%E3%83%9B%E3%83%BC%E3%83%81%E3%83%9F%E3%83%B3_DSCF1595.JPG (2011-04-28, 松岡明芳, CC BY-SA 3.0): the side, the footrest, and the folded roof",
    "https://commons.wikimedia.org/wiki/File:Bicikloriki%C5%9Do_en_Ho-%C4%88i-Min-Urbo_01.jpg (2012-08-06, RG72, CC BY-SA 4.0): from the back, the bar and the frame",
    "https://commons.wikimedia.org/wiki/File:Bicikloriki%C5%9Do_transportanta_virinon_en_Nha_Trang_01.jpg (2013-11-20, RG72, CC BY-SA 4.0): the side",
    "https://commons.wikimedia.org/wiki/File:Ho_Chi_Minh_City_(49057670312).jpg (2019-10-14, Nick, CC BY 2.0): from the front and the side",
]

R = 0.33
FRONT_Y, FRONT_X, REAR_Y = 0.46, 0.475, -0.86
#: The bolt of the roof, the length of its bows, and their angles (from the vertical, to the front).
BOLT_Y, BOLT_Z, BOW = 0.46, 0.875, 0.685
UP = (-1.12, -0.62, -0.10, 0.40)
DOWN = (-1.30, -1.255, -1.21, -1.165)
PEDALS = np.array([0.0, -0.42, 0.30])
SEAT = np.array([0.0, -0.625, 1.000])


class Drawing:
    """The surfaces: (node, role, points, triangles, sharp). "sharp": the largest angle of a smooth edge (degrees)."""

    def __init__(self) -> None:
        self.parts: list[tuple] = []
        self.node = "body"

    def mesh(self, role: str, points, faces, sharp: float = 42.0) -> None:
        triangles = []
        for f in faces:
            triangles += [(f[0], f[i], f[i + 1]) for i in range(1, len(f) - 1)]
        p, t = np.array(points, dtype=float), np.array(triangles, dtype=np.int64)
        # The outside of each thing looks to the outside: the volume of its triangles round its middle is not negative.
        q = p - p[np.unique(t)].mean(0)
        if np.einsum("ij,ij->i", q[t[:, 0]], np.cross(q[t[:, 1]], q[t[:, 2]])).sum() < 0.0:
            t = t[:, ::-1]
        self.parts.append((self.node, role, p, t, sharp))

    def tube(self, points, radius, role, sides=8, n=4, flat=1.0, caps=True) -> None:
        line = smooth(points, n) if n > 1 else [np.array(q, float) for q in points]
        m = len(line)
        v, f = [], []
        t = line[1] - line[0]
        t /= np.linalg.norm(t)
        u = np.cross(t, [0, 0, 1.0])
        if np.linalg.norm(u) < 0.1:
            u = np.cross(t, [1.0, 0, 0])
        u /= np.linalg.norm(u)
        for i, p in enumerate(line):
            t = line[min(i + 1, m - 1)] - line[max(i - 1, 0)]
            t = t / np.linalg.norm(t)
            u = u - t * np.dot(u, t)
            u /= np.linalg.norm(u)
            w = np.cross(t, u)
            r = radius(i / (m - 1)) if callable(radius) else radius
            for k in range(sides):
                a = 2 * math.pi * k / sides
                v.append(p + r * (math.cos(a) * u + flat * math.sin(a) * w))
        for i in range(m - 1):
            for k in range(sides):
                j = (k + 1) % sides
                f.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
        if caps:
            f.append(tuple(range(sides))[::-1])
            f.append(tuple((m - 1) * sides + k for k in range(sides)))
        self.mesh(role, v, f)

    def turned(self, profile, center, role, sides=36, closed=True, axis="x") -> None:
        """A surface that goes round an axis. The profile: (radius, place along the axis)."""
        v, f = [], []
        n = len(profile)
        for s in range(sides):
            a = 2 * math.pi * s / sides
            for r, h in profile:
                place = {"x": (h, r * math.cos(a), r * math.sin(a)), "y": (r * math.sin(a), h, r * math.cos(a)), "z": (r * math.cos(a), r * math.sin(a), h)}[axis]
                v.append(np.array(center, float) + place)
        for s in range(sides):
            j = (s + 1) % sides
            for k in range(n if closed else n - 1):
                l = (k + 1) % n
                f.append((s * n + k, s * n + l, j * n + l, j * n + k))
        self.mesh(role, v, f, 50.0)

    def sheet(self, fn, nu, nv, role, thick=0.0025, sharp=42.0) -> None:
        """A plate with two faces and an edge, on a surface fn(u, v)."""
        p = np.array([[fn(i / nu, j / nv) for j in range(nv + 1)] for i in range(nu + 1)], dtype=float)
        du, dv = np.gradient(p, axis=0), np.gradient(p, axis=1)
        n = np.cross(du, dv)
        n /= np.maximum(np.linalg.norm(n, axis=2), 1e-9)[:, :, None]
        top, low = (p + n * thick / 2).reshape(-1, 3), (p - n * thick / 2).reshape(-1, 3)
        q = lambda i, j: i * (nv + 1) + j
        f = [(q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)) for i in range(nu) for j in range(nv)]
        m = len(top)
        f += [tuple(m + k for k in t[::-1]) for t in list(f)]
        ring = [q(i, 0) for i in range(nu)] + [q(nu, j) for j in range(nv)] + [q(i, nv) for i in range(nu, 0, -1)] + [q(0, j) for j in range(nv, 0, -1)]
        f += [(b, a, m + a, m + b) for a, b in zip(ring, ring[1:] + ring[:1])]
        self.mesh(role, np.concatenate([top, low]), f, sharp)

    def box(self, center, size, role, edge=0.004, turn_x=0.0) -> None:
        """A box with cut edges."""
        half = np.array(size, float) / 2
        e = min(edge, half.min() * 0.9)
        v = []
        for axis in range(3):
            for sign in (-1, 1):
                o = [(axis + 1) % 3, (axis + 2) % 3]
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3)
                    p[axis] = sign * half[axis]
                    p[o[0]], p[o[1]] = a * (half[o[0]] - e), b * (half[o[1]] - e)
                    v.append(p)
        v = np.array(v)
        from scipy.spatial import ConvexHull
        hull = ConvexHull(v)
        f = []
        for s, eq in zip(hull.simplices, hull.equations):
            a, b, c = v[s]
            f.append(tuple(s) if np.dot(np.cross(b - a, c - a), eq[:3]) > 0 else tuple(s[::-1]))
        c, s = math.cos(turn_x), math.sin(turn_x)
        self.mesh(role, v @ np.array([[1, 0, 0], [0, c, -s], [0, s, c]]).T + np.array(center, float), sorted(f), 30.0)

    def cushion(self, fn, nu, nv, depth, role, channels=0) -> None:
        """A cushion on a surface fn(u, v) -> (point, normal), with a seam round its edge and with channels."""
        top, low = [], []
        for i in range(nu + 1):
            for j in range(nv + 1):
                u, v = i / nu, j / nv
                p, n = fn(u, v)
                a, b = min(u, 1 - u) * nu, min(v, 1 - v) * nv
                full = (1 - max(0, 1 - a / 2.2) ** 2.4) * (1 - max(0, 1 - b / 2.2) ** 2.4)
                h = depth * (0.45 + 0.55 * full)
                if channels:
                    h -= depth * 0.30 * (1 - min(1, abs(math.sin(math.pi * u * channels)) * 2.6)) ** 1.4 * full
                h -= 0.18 * depth * math.sin(math.pi * u) * math.sin(math.pi * v)
                top.append(np.array(p) + np.array(n) * h)
                low.append(np.array(p))
        m = len(top)
        q = lambda i, j: i * (nv + 1) + j
        f = [(q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)) for i in range(nu) for j in range(nv)]
        f += [tuple(m + k for k in t[::-1]) for t in list(f)]
        ring = [q(i, 0) for i in range(nu)] + [q(nu, j) for j in range(nv)] + [q(i, nv) for i in range(nu, 0, -1)] + [q(0, j) for j in range(nv, 0, -1)]
        f += [(b, a, m + a, m + b) for a, b in zip(ring, ring[1:] + ring[:1])]
        self.mesh(role, top + low, f, 70.0)
        seam = [top[k] * 0.75 + low[k] * 0.25 for k in ring]
        self.tube(seam[::2] + [seam[0]], 0.0045, "piping", 5, 1)


def smooth(points, n=6) -> list[np.ndarray]:
    """A Catmull-Rom line through the points."""
    p = [np.array(q, float) for q in points]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-2])
    return out


def wheel(d: Drawing, c, spokes=36, hub=0.036) -> None:
    w = 0.019
    d.turned([(R - w * (1 - math.cos(a)), w * math.sin(a)) for a in np.linspace(-2.4, 2.4, 9)], c, "tire", 48)
    rim = R - 0.036
    d.turned([(rim, -0.013), (rim - 0.010, -0.009), (rim - 0.012, 0), (rim - 0.010, 0.009), (rim, 0.013), (rim + 0.004, 0.010), (rim - 0.003, 0), (rim + 0.004, -0.010)], c, "chrome", 48)
    d.turned([(0.0, -hub - 0.016), (0.010, -hub - 0.014), (0.010, -hub), (0.026, -hub), (0.026, -hub + 0.005), (0.015, -hub + 0.010), (0.015, hub - 0.010), (0.026, hub - 0.005), (0.026, hub), (0.010, hub),
              (0.010, hub + 0.014), (0.0, hub + 0.016)], c, "steel", 16, closed=False)
    for i in range(spokes):
        side = 1 if i % 2 else -1
        a = 2 * math.pi * i / spokes
        b = a + (0.62 if (i // 2) % 2 else -0.62)
        p = np.array([side * (hub - 0.003), 0.024 * math.cos(b), 0.024 * math.sin(b)]) + c
        q = np.array([side * 0.003, (rim - 0.008) * math.cos(a), (rim - 0.008) * math.sin(a)]) + c
        d.tube([p, q], 0.0015, "spoke", 3, 1)


def mudguard(d: Drawing, c, a0, a1, radius=0.362, wide=0.036, stays=(0.12, 0.5, 0.88)) -> None:
    def fn(u, t):
        a, x = a0 + (a1 - a0) * u, (t - 0.5) * 2
        # A pressed line in its middle.
        r = radius + 0.013 * (1 - x * x) + 0.003 * math.exp(-(x / 0.18) ** 2)
        return (c[0] - wide * x, c[1] + r * math.cos(a), c[2] + r * math.sin(a))
    d.sheet(fn, 30, 10, "sheet", 0.002)
    for s in (-1, 1):
        d.tube([(c[0] + s * wide, c[1] + radius * math.cos(a), c[2] + radius * math.sin(a)) for a in np.linspace(a0, a1, 22)], 0.0032, "sheet", 5, 1)
    for part in stays:
        a = a0 + (a1 - a0) * part
        for s in (-1, 1):
            d.tube([(c[0] + s * 0.046, c[1], c[2]), (c[0] + s * wide, c[1] + radius * math.cos(a), c[2] + radius * math.sin(a))], 0.0028, "steel", 5, 1)


def side_line(t: float) -> tuple[float, float]:
    """The round edge of the side of the chair: t 0 is its low front, and 1 is its top at the back. Gives (y, z)."""
    a = math.pi / 2 * t
    power = 2.0 / 2.25
    return 0.06 + 0.72 * math.cos(a) ** power, 0.50 + 0.47 * math.sin(a) ** power


def chair(d: Drawing) -> None:
    for s in (-1, 1):
        x = s * 0.315
        # The side: a plate of bare metal in an edge of tube, pressed a little to the outside.
        def side(u, v, x=x, s=s):
            y, z = side_line(u)
            base = 0.06 + (y - 0.06) * (0.0 if u > 0.999 else 1.0)
            low = 0.485
            out = 0.016 * math.sin(math.pi * min(1, v * 1.02)) ** 0.7 * math.sin(math.pi * min(1, 0.08 + 0.9 * u)) ** 0.5
            return (x + s * (0.002 + out), base, low + (z - low) * v)
        d.sheet(side if s > 0 else (lambda u, v, f=side: f(u, 1 - v)), 22, 9, "sheet", 0.002)
        line = [(x + s * 0.003, *side_line(t)) for t in np.linspace(0.0, 1.0, 15)]
        d.tube(line, 0.0095, "frame", 8, 1)
        # The rivets of the plate.
        for t in np.linspace(0.06, 0.94, 11):
            y, z = side_line(t)
            d.turned([(0.0, 0.0065), (0.004, 0.0055), (0.0065, 0.002), (0.0065, -0.003)][::s], (x + s * 0.0035, y - 0.022 * math.cos(math.pi / 2 * t) - 0.004, z - 0.024 * math.sin(math.pi / 2 * t) - 0.002), "steel", 8, closed=False)
        # The low tube of the chair: under the seat, down, and to the front of the footrest, where it goes up.
        d.tube([(x, 0.05, 0.50), (x, 0.10, 0.478), (x, 0.40, 0.478), (x, 0.70, 0.478), (x, 0.79, 0.445), (x, 0.87, 0.355), (x, 0.96, 0.308), (x, 1.06, 0.315), (x, 1.14, 0.375), (x, 1.195, 0.475), (x, 1.235, 0.595)], 0.0125, "frame", 9, 4)
        # The second tube of the footrest, a hand over the first.
        d.tube([(x, 0.775, 0.535), (x, 0.85, 0.475), (x, 0.94, 0.420), (x, 1.04, 0.420), (x, 1.12, 0.480), (x, 1.17, 0.555), (x, 1.205, 0.635)], 0.0085, "frame", 7, 4)
        for (y0, z0), (y1, z1) in (((0.90, 0.332), (0.915, 0.430)), ((1.06, 0.315), (1.045, 0.420)), ((1.165, 0.415), (1.13, 0.492))):
            d.tube([(x, y0, z0), (x, y1, z1)], 0.006, "frame", 6, 1)
        # The post of the back, and the stays from the chair to the axle.
        d.tube([(x, 0.075, 0.48), (x, 0.055, 0.70), (x, 0.045, 0.97)], 0.011, "frame", 8, 1)
        for y, toward in ((0.72, 0.05), (0.14, -0.05)):
            d.tube([(x, y, 0.475), (x + s * 0.045, FRONT_Y + toward, R + 0.015)], 0.0085, "frame", 7, 1)
        # The bolt of the roof.
        d.turned([(0.0, 0.016), (0.011, 0.014), (0.013, 0.006), (0.022, 0.005), (0.022, -0.006), (0.0, -0.006)][::s], (x + s * 0.022, BOLT_Y, BOLT_Z), "steel", 12, closed=False)
    for y, z in ((0.76, 0.466), (0.42, 0.478), (0.10, 0.478), (0.87, 0.352), (1.06, 0.313)):
        d.tube([(-0.315, y, z), (0.315, y, z)], 0.0095, "frame", 8, 1)
    # The front of the footrest: one tube with round corners that joins the two sides, and the plate under it.
    d.tube([(-0.315, 1.235, 0.595), (-0.305, 1.250, 0.632), (-0.27, 1.256, 0.648), (0.27, 1.256, 0.648), (0.305, 1.250, 0.632), (0.315, 1.235, 0.595)], 0.0125, "frame", 9, 5)
    d.tube([(-0.315, 1.205, 0.635), (0.315, 1.205, 0.635)], 0.0075, "frame", 7, 1)
    d.sheet(lambda u, v: (-0.295 + 0.59 * u, 1.165 + 0.075 * v, 0.425 + 0.195 * v + 0.006 * math.sin(math.pi * v)), 8, 6, "sheet", 0.002)
    # The plates of the floor, with the screws that hold them.
    floor = smooth([(0, 0.885, 0.358), (0, 0.96, 0.325), (0, 1.055, 0.331), (0, 1.135, 0.388)], 12)
    for k in range(5):
        a = floor[int(k * (len(floor) - 1) / 5)]
        b = floor[int((k + 0.90) * (len(floor) - 1) / 5)]
        d.sheet(lambda u, v, a=a, b=b: (-0.300 + 0.60 * u, a[1] + (b[1] - a[1]) * v, a[2] + (b[2] - a[2]) * v + 0.0035 * math.sin(math.pi * v)), 6, 4, "sheet", 0.003)
        for s in (-1, 1):
            m = (a + b) / 2
            d.turned([(0.0, 0.0085), (0.005, 0.007), (0.0065, 0.003), (0.0065, 0.0)], (s * 0.28, m[1], m[2] + 0.002), "steel", 7, closed=False, axis="z")
    # The number plate on the front of the footrest: nobody can read it.
    d.sheet(lambda u, v: (0.13 - 0.26 * u, 1.212 + 0.041 * v, 0.487 + 0.115 * v), 4, 3, "plate", 0.002)

    # Under the seat: the plate at its front, the floor, and the cushion.
    d.sheet(lambda u, v: (-0.305 + 0.61 * u, 0.772 - 0.012 * v, 0.478 + 0.075 * v), 6, 3, "sheet", 0.002)
    d.sheet(lambda u, v: (0.305 - 0.61 * u, 0.08 + 0.69 * v, 0.540), 6, 6, "sheet", 0.002)
    d.cushion(lambda u, v: ((-0.298 + 0.596 * u, 0.135 + 0.635 * v, 0.545 + 0.006 * v), (0, -0.02, 1)), 26, 14, 0.082, "vinyl", 5)
    lean = math.atan2(0.105, 0.44)
    d.cushion(lambda u, v: ((-0.292 + 0.584 * u, 0.125 - 0.105 * v, 0.605 + 0.435 * v), (0, math.cos(lean), math.sin(lean))), 26, 12, 0.062, "vinyl", 5)
    # The plate behind the back, with round corners at its top.
    def back(u, v):
        x = (u - 0.5) * 2
        top = 1.035 - 0.05 * max(0, (abs(x) - 0.75) / 0.25) ** 2
        z = 0.50 + (top - 0.50) * v
        return (-0.300 * x, 0.120 - 0.105 * (z - 0.605) / 0.435 - 0.010 * (1 - x * x), z)
    d.sheet(back, 16, 9, "sheet", 0.002)


def holder(d: Drawing) -> None:
    """The bar of steel that the driver holds: from the axle, up behind the back, and across."""
    line = [(-0.318, 0.33, 0.352), (-0.332, 0.20, 0.395), (-0.338, 0.075, 0.55), (-0.337, -0.005, 0.80), (-0.330, -0.060, 0.985), (-0.300, -0.088, 1.062), (-0.235, -0.096, 1.082)]
    d.tube(line + [(0.0, -0.098, 1.084)] + [(-x, y, z) for x, y, z in line[::-1]], 0.0135, "chrome", 10, 5)
    for s in (-1, 1):
        d.tube([(s * 0.315, 0.075, 0.505), (s * 0.338, 0.062, 0.575)], 0.008, "steel", 7, 1)
        # Old black tape on the two places of the hands.
        d.tube([(s * 0.305, -0.085, 1.056), (s * 0.27, -0.094, 1.076), (s * 0.20, -0.0965, 1.0825)], 0.0158, "rubber", 10, 4)


def under(d: Drawing) -> None:
    """The axle of the front, its springs, and the frame of the driver."""
    d.tube([(-FRONT_X, FRONT_Y, R), (FRONT_X, FRONT_Y, R)], 0.0125, "steel", 10, 1)
    for x in (-0.25, 0.25):
        for k in range(4):
            long = 0.26 - 0.055 * k
            d.sheet(lambda u, v, L=long, k=k, x=x: (x - 0.02 * (v - 0.5) * 2, FRONT_Y + (u - 0.5) * 2 * L, R + 0.118 - 0.0065 * k - 0.05 * (1 - ((u - 0.5) * 2 * L / 0.26) ** 2)), 12, 1, "steel", 0.0045)
        d.box((x, FRONT_Y, R + 0.045), (0.05, 0.05, 0.065), "steel")
        for s in (-1, 1):
            d.tube([(x - 0.026, FRONT_Y + s * 0.262, R + 0.124), (x + 0.026, FRONT_Y + s * 0.262, R + 0.124)], 0.010, "steel", 8, 1)
    # The post that the front turns about.
    d.tube([(0, 0.27, 0.465), (0, 0.27, 0.215)], 0.023, "frame", 12, 1)
    d.turned([(0.0, -0.032), (0.018, -0.030), (0.020, -0.012), (0.030, -0.010), (0.030, 0.010), (0.0, 0.012)], (0, 0.27, 0.212), "steel", 10, closed=False, axis="z")
    for z in (0.440, 0.262):
        d.turned([(0.0235, -0.010), (0.031, -0.008), (0.031, 0.008), (0.0235, 0.010)], (0, 0.27, z), "steel", 14, axis="z")
    d.box((0, 0.27, 0.470), (0.12, 0.10, 0.014), "steel")
    d.tube([(-0.25, FRONT_Y - 0.01, R), (-0.02, 0.28, 0.30)], 0.010, "frame", 8, 1)
    d.tube([(0.25, FRONT_Y - 0.01, R), (0.02, 0.28, 0.30)], 0.010, "frame", 8, 1)
    # Two long low tubes go from the post to the axle of the rear wheel, and one tube goes up to the seat.
    for s in (-1, 1):
        d.tube([(s * 0.020, 0.262, 0.262), (s * 0.050, 0.10, 0.262), (s * 0.052, -0.20, 0.272), (s * 0.052, PEDALS[1], 0.290), (s * 0.053, REAR_Y + 0.02, R - 0.006)], 0.0105, "frame", 8, 4)
        d.tube([(s * 0.010, -0.555, 0.80), (s * 0.040, -0.68, 0.585), (s * 0.053, REAR_Y, R + 0.01)], 0.0078, "frame", 7, 4)
        d.box((s * 0.053, REAR_Y, R), (0.006, 0.05, 0.036), "steel", 0.002)
        d.turned([(0.0, 0.012), (0.008, 0.011), (0.011, 0.0), (0.0, 0.0)][::s], (s * 0.056, REAR_Y, R), "steel", 6, closed=False)
    for y, z in ((0.06, 0.262), (-0.22, 0.273), (-0.60, 0.303)):
        d.tube([(-0.052, y, z), (0.052, y, z)], 0.008, "frame", 7, 1)
    d.tube([(0, 0.262, 0.405), (0, 0.05, 0.395), (0, -0.20, 0.430), (0, -0.42, 0.580), (0, -0.545, 0.765)], 0.0155, "frame", 9, 4)
    d.tube([PEDALS, (0, -0.585, 0.865)], 0.0165, "frame", 10, 1)
    d.tube([(0, -0.575, 0.840), SEAT], 0.0125, "chrome", 9, 1)
    d.turned([(0.0165, -0.014), (0.0245, -0.014), (0.0245, 0.014), (0.0125, 0.014)], (0, -0.584, 0.862), "steel", 12, axis="z")
    d.turned([(0.0, -0.058), (0.021, -0.058), (0.024, -0.050), (0.024, 0.050), (0.021, 0.058), (0.0, 0.058)], PEDALS, "frame", 14, closed=False)
    # The saddle: wide at its back, on two springs.
    step = lambda t: max(0, min(1, t)) ** 2 * (3 - 2 * max(0, min(1, t)))
    def saddle(u, v):
        x = (v - 0.5) * 2
        wide = 0.024 + 0.072 * step((u - 0.30) / 0.60)
        round_ = math.sqrt(max(0.0, 1 - max(0, (u - 0.90) / 0.10) ** 2 * 0.45)) * math.sqrt(max(0.05, 1 - max(0, (0.07 - u) / 0.07) ** 2 * 0.8))
        return (SEAT[0] - wide * round_ * x, SEAT[1] + 0.155 - 0.275 * u, SEAT[2] + 0.066 - 0.060 * abs(x) ** 2.6 + 0.018 * u * u - 0.010 * math.sin(math.pi * u))
    d.sheet(saddle, 16, 12, "saddle", 0.013, 60.0)
    for s in (-1, 1):
        d.tube([(s * 0.012, SEAT[1] + 0.13, SEAT[2] + 0.034), (s * 0.022, SEAT[1], SEAT[2] + 0.005), (s * 0.055, SEAT[1] - 0.075, SEAT[2] - 0.008)], 0.0035, "steel", 6, 4)
        coil = [(s * 0.055 + 0.017 * math.cos(t), SEAT[1] - 0.085 + 0.017 * math.sin(t), SEAT[2] - 0.012 + 0.056 * t / 25) for t in np.linspace(0, 25, 40)]
        d.tube(coil, 0.0030, "steel", 5, 1)
    d.box((0, SEAT[1], SEAT[2] + 0.004), (0.045, 0.040, 0.026), "steel")
    # The brake: a lever at the left hand of the driver, its rod, and the drum at the hub.
    d.tube([(-0.030, -0.47, 0.60), (-0.055, -0.45, 0.74), (-0.075, -0.43, 0.90)], 0.007, "chrome", 7, 4)
    d.tube([(-0.075, -0.43, 0.90), (-0.078, -0.424, 0.965)], 0.0108, "rubber", 8, 1)
    d.tube([(-0.032, -0.475, 0.605), (-0.050, -0.68, 0.46), (-0.060, REAR_Y + 0.05, R + 0.05)], 0.003, "steel", 5, 3)
    # A small carrier over the rear wheel.
    for s in (-1, 1):
        d.tube([(s * 0.030, -0.615, 0.735), (s * 0.060, -0.72, 0.745), (s * 0.060, -0.98, 0.745), (s * 0.030, -1.02, 0.745)], 0.005, "steel", 6, 4)
        d.tube([(s * 0.060, -0.93, 0.745), (s * 0.056, REAR_Y - 0.005, R + 0.015)], 0.004, "steel", 6, 1)
    d.tube([(-0.030, -1.02, 0.745), (0.030, -1.02, 0.745)], 0.005, "steel", 6, 1)
    for y in (-0.76, -0.85, -0.94):
        d.tube([(-0.060, y, 0.745), (0.060, y, 0.745)], 0.004, "steel", 6, 1)
    # The chain: it stays in its place, because a turn of it cannot be seen.
    at, cog = np.array([0.043, *PEDALS[1:]]), np.array([0.043, REAR_Y, R])
    way = REAR_Y - at[1]
    line = [(at[0], at[1] + 0.089 * math.cos(a), at[2] + 0.089 * math.sin(a)) for a in np.linspace(-1.6, 1.5, 18)]
    line += [(at[0], at[1] + way * t, at[2] + 0.089 + (cog[2] + 0.037 - at[2] - 0.089) * t) for t in np.linspace(0.08, 0.92, 8)]
    line += [(at[0], cog[1] + 0.037 * math.cos(a), cog[2] + 0.037 * math.sin(a)) for a in np.linspace(1.6, 4.7, 10)]
    line += [(at[0], cog[1] - way * t, cog[2] - 0.037 + (at[2] - 0.089 - cog[2] + 0.037) * t - 0.014 * math.sin(math.pi * t)) for t in np.linspace(0.08, 0.95, 8)]
    d.tube(line + [line[0]], 0.0052, "chain", 5, 1, flat=0.55, caps=False)


def gear(d: Drawing, c, radius, teeth, inner) -> None:
    v, f = [], []
    n = teeth * 2
    for s in (-1, 1):
        for k in range(n):
            a, r = 2 * math.pi * k / n, radius + (0.0045 if k % 2 else -0.002)
            v.append((c[0] + s * 0.0014, c[1] + r * math.cos(a), c[2] + r * math.sin(a)))
        for k in range(n):
            a = 2 * math.pi * k / n
            v.append((c[0] + s * 0.0014, c[1] + inner * math.cos(a), c[2] + inner * math.sin(a)))
    for k in range(n):
        j = (k + 1) % n
        f += [(k, j, n + j, n + k)[::-1], (2 * n + j, 2 * n + k, 3 * n + k, 3 * n + j)[::-1], (j, k, 2 * n + k, 2 * n + j)[::-1], (n + k, n + j, 3 * n + j, 3 * n + k)[::-1]]
    d.mesh("steel", v, f, 30.0)


def crank(d: Drawing) -> None:
    c = np.array([0.043, *PEDALS[1:]])
    gear(d, c, 0.088, 40, 0.070)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        d.tube([c + np.array([0, 0.012 * math.cos(a), 0.012 * math.sin(a)]), c + np.array([0, 0.075 * math.cos(a), 0.075 * math.sin(a)])], 0.0055, "steel", 5, 1, flat=0.4)
    for s, a in ((1, -0.55), (-1, math.pi - 0.55)):
        p = PEDALS + np.array([s * 0.074, 0, 0])
        q = p + np.array([s * 0.012, 0.165 * math.cos(a), 0.165 * math.sin(a)])
        d.tube([PEDALS, p], 0.008, "steel", 7, 1)
        d.tube([p, q], lambda t: 0.0098 - 0.002 * t, "chrome", 8, 1, flat=0.7)
        d.box(q + np.array([s * 0.055, 0, 0]), (0.090, 0.060, 0.020), "rubber", 0.005, 0.25)


def bow(tilt: float, t: float, grow: float = 0.0) -> np.ndarray:
    """A point of a bow of the roof: t from 0 (left) to 1 (right)."""
    a = math.pi * t
    power = 2.0 / 3.4
    x = -(0.338 + grow) * math.copysign(abs(math.cos(a)) ** power, math.cos(a))
    h = (BOW + grow) * abs(math.sin(a)) ** power
    return np.array([x, BOLT_Y + h * math.sin(tilt), BOLT_Z + h * math.cos(tilt)])


def roof_up(d: Drawing) -> None:
    for tilt in UP:
        d.tube([bow(tilt, t) for t in np.linspace(0, 1, 29)], 0.0068, "frame", 7, 1)
    center = np.array([0, BOLT_Y, BOLT_Z])
    def cloth(u, v):
        s = u * (len(UP) - 1)
        i = min(int(s), len(UP) - 2)
        w = s - i
        p = bow(UP[i] + (UP[i + 1] - UP[i]) * w, 0.07 + 0.86 * v, 0.010)
        # Between two bows the cloth goes in. It has small folds near the bolts.
        fall = 0.030 * math.sin(math.pi * w) * math.sin(math.pi * v) ** 0.5
        fold = 0.011 * math.sin(math.pi * w) * math.sin(9 * math.pi * w + 5 * v) * (abs(v - 0.5) * 2) ** 2
        ripple = 0.004 * math.sin(31 * v + 3 * i) * math.sin(math.pi * w)
        r = np.linalg.norm(p - center)
        return p + (center - p) / r * (fall + fold + ripple)
    d.sheet(cloth, 36, 30, "canvas", 0.0035, 60.0)
    def edge(u, v):
        p = bow(UP[-1], 0.07 + 0.86 * u, 0.011)
        k = abs(math.sin(math.pi * u)) ** 0.6
        return p + np.array([0, 0.16, -0.97]) * v * 0.075 * k * (0.86 + 0.14 * math.sin(41 * u)) + np.array([0, 0.008 * math.sin(26 * math.pi * u) * v, 0])
    d.sheet(edge, 66, 3, "canvas", 0.003, 60.0)
    def behind(u, v):
        p = bow(UP[0], 0.12 + 0.76 * u, 0.010)
        q = np.array([-0.285 + 0.57 * u, -0.015, 0.99])
        return p + (q - p) * v + np.array([0, -0.020 * math.sin(math.pi * v) * (1 + 0.6 * math.sin(15 * u)), 0])
    d.sheet(behind, 22, 8, "canvas", 0.003, 60.0)
    for tilt in UP[1:3]:
        d.tube([bow(tilt, t, 0.0145) for t in np.linspace(0.08, 0.92, 32)], 0.0055, "canvas", 5, 1, flat=0.5)


def roof_down(d: Drawing) -> None:
    """The roof behind the back of the seat: the bows lie on each other, and the cloth hangs between them."""
    for k, tilt in enumerate(DOWN):
        d.tube([bow(tilt, t, -0.004 * k) for t in np.linspace(0, 1, 29)], 0.0068, "frame", 7, 1)
    # The flat bars that hold the roof when it is up.
    for s in (-1, 1):
        d.tube([(s * 0.348, BOLT_Y + 0.075, 0.845), (s * 0.354, 0.26, 0.985), (s * 0.350, 0.02, 1.085)], 0.0095, "frame", 6, 3, flat=0.35)
    def roll(u, v):
        # A roll of cloth that goes round the bows at the top, thick in its middle, with folds.
        t = 0.145 + 0.71 * u
        p = bow((DOWN[0] + DOWN[-1]) / 2, t, -0.010)
        a = 2 * math.pi * v
        end = math.sin(math.pi * min(1, max(0, u))) ** 0.35
        fold = 1 + 0.16 * math.sin(3 * a + 7 * u) + 0.10 * math.sin(5 * a - 17 * u) + 0.07 * math.sin(38 * u + 2 * a)
        y, z = 0.062 * fold * end, 0.078 * fold * end
        return p + np.array([0, y * math.cos(a) - 0.010, z * math.sin(a) - 0.034 * math.sin(math.pi * u)])
    d.sheet(lambda u, v: roll(u, 1 - v), 54, 20, "canvas", 0.003, 75.0)
    # Two sides of the cloth hang from the roll to the bolts.
    for s in (-1, 1):
        def hang(u, v, s=s):
            p = bow((DOWN[0] + DOWN[-1]) / 2, 0.5 + s * (0.355 + 0.10 * u), 0.008)
            return p + np.array([s * (0.010 + 0.010 * math.sin(9 * v + 6 * u)), 0.0, -(0.045 + 0.075 * (1 - u)) * v])
        d.sheet(hang if s > 0 else (lambda u, v, f=hang: f(u, 1 - v)), 14, 7, "canvas", 0.003, 75.0)


def draw() -> tuple[list[tuple], dict[str, np.ndarray]]:
    """The surfaces, and the place of each node that moves."""
    d = Drawing()
    places = {"body": np.zeros(3), "roof_up": np.zeros(3), "roof_down": np.zeros(3), "crank": PEDALS,
              "wheel_0": np.array([-FRONT_X, FRONT_Y, R]), "wheel_1": np.array([FRONT_X, FRONT_Y, R]), "wheel_2": np.array([0, REAR_Y, R])}
    chair(d)
    holder(d)
    under(d)
    for name in ("wheel_0", "wheel_1"):
        mudguard(d, places[name], 0.05, 2.80)
    mudguard(d, places["wheel_2"], 0.45, 3.05, 0.362, 0.030, (0.5, 0.92))
    d.node = "crank"
    crank(d)
    d.node = "roof_up"
    roof_up(d)
    d.node = "roof_down"
    roof_down(d)
    for name in ("wheel_0", "wheel_1", "wheel_2"):
        d.node = name
        wheel(d, places[name])
        if name == "wheel_2":
            gear(d, np.array([0.043, REAR_Y, R]), 0.036, 17, 0.012)
            d.turned([(0.0, -0.012), (0.046, -0.012), (0.046, 0.012), (0.0, 0.012)], (-0.036, REAR_Y, R), "steel", 20, closed=False)
    return d.parts, places
