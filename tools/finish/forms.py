"""The forms of a finished model for the game (plan 0040, R2): fewer triangles, a place on one picture
for each surface, and the pictures of bake.py on them.

A form is a list of pieces: {"node", "role", "corners" (n, 3, 3), "normals" (n, 3, 3)} in the frame
of the node. Two pieces with the same size and the same order of triangles (the spokes, the three
wheels of a xích lô) have the same place on the picture.
"""

from __future__ import annotations

import numpy as np

import heavy
from heavy import ll

#: The pictures are drawn this many times finer, and then made smaller.
FINER = 2
#: How far the values of an edge go out over the empty part of a picture (pixels).
BORDER = 6


# --- fewer triangles -------------------------------------------------------------------------

def width_of(part) -> float:
    """The area of a part for each meter of its length: a tube has the way around it, and a seam or a cord has very little."""
    a, b, c = (part.points[part.faces[:, k]] for k in range(3))
    return float(np.linalg.norm(np.cross(b - a, c - a), axis=1).sum()) / 2.0 / max(float(part.size().max()), 1e-6)


def wedge(part, axis: int, steps: int):
    """A tire far away: two rings that meet at its largest distance from the axle."""
    u, v = [i for i in range(3) if i != axis]
    radius = np.hypot(part.points[:, u], part.points[:, v])
    along = part.points[:, axis]
    # The corners go out a little, so that the ring has the size of the tire.
    grow = 2.0 / (1.0 + np.cos(np.pi / steps))
    rows = [(along.min(), radius.min()), ((along.min() + along.max()) / 2, radius.max() * grow), (along.max(), radius.min())]
    corners, normals = [], []
    for (a0, r0), (a1, r1) in zip(rows, rows[1:]):
        for i in range(steps):
            t = [2 * np.pi * (i + k) / steps for k in (0, 1)]
            at = lambda a, r, k: [a if d == axis else r * (np.cos(t[k]) if d == u else np.sin(t[k])) for d in range(3)]
            to = lambda k: [np.sign(a0 + a1 - 2 * rows[1][0]) if d == axis else 0.45 * (np.cos(t[k]) if d == u else np.sin(t[k])) for d in range(3)]
            for tri in ((0, 0, 1), (0, 1, 1)):
                p = np.array([at(a0, r0, 0), at(a1, r1, 0), at(a1, r1, 1)] if tri == (0, 0, 1) else [at(a0, r0, 0), at(a1, r1, 1), at(a0, r0, 1)])
                n = np.array([to(0), to(0), to(1)] if tri == (0, 0, 1) else [to(0), to(1), to(1)], dtype=float)
                if np.cross(p[1] - p[0], p[2] - p[0]) @ n[0] < 0:
                    p, n = p[[0, 2, 1]], n[[0, 2, 1]]
                corners.append(p)
                normals.append(n / np.linalg.norm(n, axis=1)[:, None])
    return part, np.array(corners), np.array(normals)


def wider(strip: tuple, by: float) -> tuple:
    """A spoke far away is a little wider, because only some of them are there."""
    part, corners, normals = strip
    points = corners.reshape(-1, 3)
    middle = points.mean(0)
    way = np.linalg.svd(points - middle, full_matrices=False)[2][0]
    along = (points - middle) @ way
    line = middle + along[:, None] * way
    return part, (line + (points - line) * by).reshape(-1, 3, 3), normals


def form_of(parts: list, frames: dict, rules: dict, wheels: dict, apart: list[str]) -> list[dict]:
    """The pieces of a form. "apart": nodes that never show at the same time as another one (the two roofs)."""
    shown = ll.without_hidden([p for p in parts if p.node not in apart], frames, int(rules["views"]), wheels)
    for node in apart:
        shown += ll.without_hidden([p for p in parts if p.node == node], frames, int(rules["views"]), wheels)
    done, rest = [], []
    count: dict[tuple, int] = {}
    for part in shown:
        largest = float(part.size().max())
        axis = wheels.get(ll.wheel_of(part.node, wheels))
        if axis is not None and part.material in rules.get("ring", {}) and largest > 0.3:
            r = rules["ring"][part.material]
            done.append(wedge(part, axis, int(r["steps"])) if int(r["profile"]) == 1 else ll.ring(part, axis, int(r["steps"]), int(r["profile"])))
        elif axis is not None and part.material in rules.get("strips", {}) and largest > 0.1:
            r = rules["strips"][part.material]
            count[(part.node, part.material)] = count.get((part.node, part.material), -1) + 1
            if count[(part.node, part.material)] % int(r["each"]) == 0:
                done.append(wider(ll.strip(part, axis), float(r["wider"])))
                if r.get("two_sides"):
                    one, corners, normals = done[-1]
                    done.append((one, corners[:, ::-1], -normals))
        elif largest >= float(rules["least_part_m"]) and width_of(part) >= float(rules.get("least_width_m", 0.0)):
            rest.append(part)
    out = done
    for group in [[p for p in rest if p.node not in apart]] + [[p for p in rest if p.node == node] for node in apart]:
        if not group:
            continue
        node = group[0].node
        mesh = ll.Mesh(group, int(rules["least_triangles"]), rules.get("more_weight", {}))
        mesh.reduce(int(rules["apart"][node]) if node in apart else int(rules["triangles"]) - sum(len(c) for _, c, _ in done))
        out = out + mesh.results()
    pieces = [{"node": p.node, "role": p.material, "corners": thicker(c, float(rules.get("thicker_m", 0.0))), "normals": n} for p, c, n in out]
    for piece, (part, corners, _) in zip(pieces, done):
        if part.material in rules.get("strips", {}) and len(corners) == 2:
            piece["corners"], piece["sides"] = corners, sides_of(corners)
    return pieces


def sides_of(corners: np.ndarray) -> np.ndarray:
    """For each corner of a strip, the side of its middle line (-1 or 1): the game makes a strip far from the eye wider
    (shaders/finished_vertex.gdshaderinc)."""
    points = corners.reshape(-1, 3)
    out = points - points.mean(0)
    wide = np.linalg.svd(out, full_matrices=False)[2][1]
    return np.where(out @ wide < 0.0, -1.0, 1.0).reshape(-1, 3)


def thicker(corners: np.ndarray, by: float) -> np.ndarray:
    """A round shape with few corners is smaller than the round one: each corner goes out a little, so that the outline keeps
    its area when the form changes (the play test near_forms)."""
    if by == 0.0 or len(corners) == 0:
        return corners
    _, one = np.unique(np.round(corners.reshape(-1, 3), 5), axis=0, return_inverse=True)
    one = one.reshape(-1)
    flat = np.repeat(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), 3, axis=0)
    out = np.zeros((one.max() + 1, 3))
    np.add.at(out, one, flat)
    length = np.linalg.norm(out, axis=1, keepdims=True)
    return corners + (out / np.maximum(length, 1e-12))[one].reshape(-1, 3, 3) * by


def on_the_middle(piece: dict) -> None:
    """The two sides of a strip take the color of its middle line: a strip is less than a pixel wide on the picture, and the
    game would mix it with the things beside it there."""
    uv = piece["uv"].reshape(-1, 2)
    middle = uv.mean(0)
    way = np.linalg.svd(uv - middle, full_matrices=False)[2][0]
    piece["uv"] = (middle + ((uv - middle) @ way)[:, None] * way).reshape(-1, 3, 2)


def same_pieces(pieces: list[dict], wheels: dict) -> list[int]:
    """For each piece, the number of the first piece that has its size and its order (or its own number)."""
    seen: dict[tuple, list[tuple[int, np.ndarray]]] = {}
    out = []
    for i, piece in enumerate(pieces):
        c = piece["corners"]
        edges = np.linalg.norm(c - np.roll(c, 1, axis=1), axis=2)
        small = float(np.ptp(c.reshape(-1, 3), axis=0).max()) < 0.06
        found = i
        if small or ll.wheel_of(piece["node"], wheels):
            for j, other in seen.setdefault((piece["role"], len(c)), []):
                if np.abs(edges - other).max() < 0.0015 + 0.02 * edges.max():
                    found = j
                    break
            else:
                seen[(piece["role"], len(c))].append((i, edges))
        out.append(found)
    return out


# --- the places on the picture, and the tangents ------------------------------------------------

def tangents_of(pieces: list[dict]) -> None:
    """The tangent of each corner (x, y, z, and the side of the third axis), as the game reads it:
    normal = T * x + cross(N, T) * w * y + N * z."""
    for piece in pieces:
        c, n, uv = piece["corners"], piece["normals"], piece["uv"]
        e1, e2 = c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]
        d1, d2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
        area = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
        safe = np.where(np.abs(area) < 1e-14, 1e-14, area)
        t = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / safe[:, None]
        b = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / safe[:, None]
        t, b = np.repeat(t, 3, axis=0), np.repeat(b, 3, axis=0)
        key = np.concatenate([np.round(c.reshape(-1, 3), 5), np.round(n.reshape(-1, 3), 2), np.round(uv.reshape(-1, 2), 5)], axis=1) + 0.0
        _, same = np.unique(key, axis=0, return_inverse=True)
        same = same.reshape(-1)
        weight = np.repeat(np.linalg.norm(np.cross(e1, e2), axis=1), 3)[:, None]
        unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=1), 1e-12)[:, None]
        total = np.zeros((same.max() + 1, 3))
        np.add.at(total, same, unit(t) * weight)
        t = total[same]
        flat = n.reshape(-1, 3)
        t = t - flat * (t * flat).sum(1)[:, None]
        bad = np.linalg.norm(t, axis=1) < 1e-9
        other = np.cross(flat, np.where(np.abs(flat[:, :1]) < 0.9, [[1.0, 0, 0]], [[0, 1.0, 0]]))
        t = unit(np.where(bad[:, None], other, t))
        side = np.where((np.cross(flat, t) * b).sum(1) < 0.0, -1.0, 1.0)
        piece["tangents"] = np.concatenate([t, side[:, None]], axis=1).reshape(-1, 3, 4)


def unwrap(pieces: list[dict], wheels: dict, margin: float) -> list[int]:
    """Gives each piece its place on the picture ("uv", v goes down as in a GLB). Gives the numbers of the first pieces."""
    import bake
    first = same_pieces(pieces, wheels)
    own = sorted(set(first))
    # Blender puts all of them on one picture.
    found = bake.places([heavy.to_blender(pieces[i]["corners"]) for i in own], [heavy.to_blender(pieces[i]["normals"]) for i in own], margin)
    uvs = dict(zip(own, found))
    for i, piece in enumerate(pieces):
        uv = uvs[first[i]].copy()
        uv[:, :, 1] = 1.0 - uv[:, :, 1]
        piece["uv"] = uv
    tangents_of(pieces)
    return own


# --- the values of the heavy model on a form -----------------------------------------------------

def sample(picture: np.ndarray, uv: np.ndarray) -> np.ndarray:
    """The value between the four pixels (v goes up: the first row is the lowest one)."""
    size = picture.shape[0]
    x, y = uv[:, 0] * size - 0.5, uv[:, 1] * size - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    at = lambda i, j: picture[np.clip(j, 0, size - 1), np.clip(i, 0, size - 1)]
    return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) + (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy


def grown(picture: np.ndarray, cover: np.ndarray, steps: int) -> tuple[np.ndarray, np.ndarray]:
    """The values of the pixels at an edge go out by "steps" pixels."""
    for _ in range(steps):
        total, count = np.zeros_like(picture), np.zeros(cover.shape)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            moved, there = np.roll(picture, (dy, dx), (0, 1)), np.roll(cover, (dy, dx), (0, 1))
            total += moved * there[..., None]
            count += there
        new = (cover == 0) & (count > 0)
        picture = np.where(new[..., None], total / np.maximum(count, 1)[..., None], picture)
        cover = np.where(new, 1.0, cover)
    return picture, cover


def with_values(uvs: np.ndarray, rough: np.ndarray) -> np.ndarray:
    """Which triangles have values on the picture of the heavy model. A triangle that is thinner than a pixel (a spoke) can have
    no pixel of its own: the picture there is empty, and each surface has a rough value over 0. The nearest other triangle then
    gives the values. A part with no value at all keeps its places."""
    full = sample(rough, uvs.mean(1))[:, 0] > 0.02
    return full if full.any() else np.ones(len(uvs), dtype=bool)


class Source:
    """The surfaces of the heavy model of one role in one node, to find the nearest point of them."""

    def __init__(self, corners: np.ndarray, normals: np.ndarray, uvs: np.ndarray, rough: np.ndarray | None = None):
        from mathutils.bvhtree import BVHTree
        # A triangle with no area (at the middle of a lamp or of a mirror) has no place of its own on the picture.
        area = np.linalg.norm(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]), axis=1)
        some = area > 1e-9
        if rough is not None:
            some &= with_values(uvs, rough)
        corners, normals, uvs = corners[some], normals[some], uvs[some]
        self.corners, self.normals, self.uvs = corners, normals, uvs
        n = len(corners)
        self.tree = BVHTree.FromPolygons(corners.reshape(-1, 3).tolist(), np.arange(3 * n).reshape(-1, 3).tolist(), all_triangles=True)

    def places(self, points: np.ndarray, toward: np.ndarray) -> np.ndarray:
        """The place on the picture of the heavy model for each point. The surface must look to the side of the point:
        a thin plate has two faces."""
        find = self.tree.find_nearest
        hit, which = np.empty((len(points), 3)), np.empty(len(points), dtype=int)
        for push in (0.0, 0.004, 0.012):
            todo = np.arange(len(points)) if push == 0.0 else np.nonzero(wrong)[0]
            for i, p in zip(todo.tolist(), (points[todo] + toward[todo] * push).tolist()):
                at, _, index, _ = find(p)
                hit[i], which[i] = at, index
            n = self.normals[which].mean(1)
            wrong = (n * toward).sum(1) < 0.05
            if not wrong.any():
                break
        a, b, c = (self.corners[which, k] for k in range(3))
        v0, v1, v2 = b - a, c - a, hit - a
        d00, d01, d11 = (v0 * v0).sum(1), (v0 * v1).sum(1), (v1 * v1).sum(1)
        d20, d21 = (v2 * v0).sum(1), (v2 * v1).sum(1)
        under = np.maximum(d00 * d11 - d01 * d01, 1e-18)
        v, w = (d11 * d20 - d01 * d21) / under, (d00 * d21 - d01 * d20) / under
        bary = np.clip(np.stack([1 - v - w, v, w], axis=1), 0, 1)
        bary /= bary.sum(1)[:, None]
        return (self.uvs[which] * bary[:, :, None]).sum(1)


def pictures(pieces: list[dict], own: list[int], sources: dict, baked: dict, frames: dict, size: int) -> dict:
    """The pictures of a form: "color" (linear), "paint", "shine" (rough, metal), "relief" (the normal in the space of the
    surface), and "shade"."""
    fine = size * FINER
    values = np.zeros((fine, fine, 10))
    cover = np.zeros((fine, fine))
    for i in own:
        piece = pieces[i]
        source: Source = sources[(piece["node"], piece["role"])]
        xs, ys, weights, numbers = [], [], [], []
        place = piece["uv"] * fine
        for t, (a, b, c) in enumerate(place):
            under = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(under) < 1e-9:
                continue
            x0, x1 = int(max(0, np.floor(min(a[0], b[0], c[0]) - 1))), int(min(fine - 1, np.ceil(max(a[0], b[0], c[0]) + 1)))
            y0, y1 = int(max(0, np.floor(min(a[1], b[1], c[1]) - 1))), int(min(fine - 1, np.ceil(max(a[1], b[1], c[1]) + 1)))
            x, y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            x, y = x.ravel(), y.ravel()
            px, py = x + 0.5 - a[0], y + 0.5 - a[1]
            v = (px * (c[1] - a[1]) - (c[0] - a[0]) * py) / under
            w = ((b[0] - a[0]) * py - px * (b[1] - a[1])) / under
            # A pixel whose middle is a little out of the triangle has its edge in it.
            reach = 0.75 * max(np.hypot(*(b - a)), np.hypot(*(c - a)), np.hypot(*(c - b))) / abs(under)
            inside = (v >= -reach) & (w >= -reach) & (v + w <= 1 + reach)
            if inside.any():
                xs.append(x[inside]); ys.append(y[inside])
                weights.append(np.stack([1 - v - w, v, w], axis=1)[inside]); numbers.append(np.full(inside.sum(), t))
        if not xs:
            continue
        x, y, w, t = np.concatenate(xs), np.concatenate(ys), np.concatenate(weights), np.concatenate(numbers)
        # The pixels out of a triangle do not go over those in another one.
        out = np.maximum(0, -w.min(1))
        order = np.lexsort((-out,))
        x, y, w, t = x[order], y[order], np.clip(w[order], 0, 1), t[order]
        w /= w.sum(1)[:, None]
        last = {}
        flat = y * fine + x
        _, index = np.unique(flat[::-1], return_index=True)
        keep = len(flat) - 1 - index
        x, y, w, t = x[keep], y[keep], w[keep], t[keep]
        unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=1), 1e-12)[:, None]
        points = (piece["corners"][t] * w[:, :, None]).sum(1)
        normal = unit((piece["normals"][t] * w[:, :, None]).sum(1))
        tangent = (piece["tangents"][t][:, :, :3] * w[:, :, None]).sum(1)
        side = piece["tangents"][t][:, 0, 3]
        uv = source.places(points, normal)
        # A pixel whose place has no value takes the one of the pixels beside it (grown() below).
        full = with_values(uv[:, None, :], baked["shine"][..., 1:2])
        x, y, uv, normal, tangent, side = (v[full] for v in (x, y, uv, normal, tangent, side))
        color, bare = sample(baked["color"], uv), sample(baked["bare"], uv)
        paint = np.clip((color - bare).sum(1) / np.maximum(color.sum(1), 1e-4), 0, 1)
        shine = sample(baked["shine"], uv)
        relief = sample(baked["relief"], uv) * 2 - 1
        relief = np.stack([relief[:, 0], relief[:, 2], -relief[:, 1]], axis=1) @ frames[piece["node"]][:3, :3]
        third = np.cross(normal, tangent) * side[:, None]
        frame = np.stack([tangent, third, normal], axis=2)
        relief = unit(np.linalg.solve(frame + 1e-9 * np.eye(3), relief[:, :, None])[:, :, 0])
        # The relief never looks into the surface.
        relief[:, 2] = np.maximum(relief[:, 2], 0.25)
        relief = unit(relief)
        shade = sample(baked["shade"], uv)[:, 0]
        values[y, x] = np.concatenate([color, paint[:, None], shine[:, 1:3], relief, shade[:, None]], axis=1)
        cover[y, x] = 1.0
    values, cover = grown(values, cover, BORDER)
    n = FINER
    weight = cover.reshape(size, n, size, n).sum((1, 3))
    small = (values * cover[..., None]).reshape(size, n, size, n, 10).sum((1, 3)) / np.maximum(weight, 1e-9)[..., None]
    small, filled = grown(small, (weight > 0).astype(float), BORDER)
    rest = small[filled > 0].mean(0)
    small[filled == 0] = rest
    length = np.maximum(np.linalg.norm(small[..., 6:9], axis=2), 1e-9)[..., None]
    return {"color": small[..., 0:3], "paint": small[..., 3], "rough": small[..., 4], "metal": small[..., 5],
            "relief": small[..., 6:9] / length, "shade": small[..., 9], "used": float((weight > 0).mean())}
