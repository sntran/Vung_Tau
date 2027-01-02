"""The recipes of the materials of a finished model (plan 0040, R1).

A recipe makes the color, the shine, the metal, and the relief of a surface from the numbers
of data/look/finish.json: each number has a value for a new thing and a value for an old
thing, and the age of the surface (0 to 1) is between them. Cycles puts the result on a
picture (bake.py). Nothing here comes from a photo or from another picture.

The paint of a model is white here. The game multiplies it by the color of each vehicle:
bake.py bakes the color with a white paint and with a black paint, and the difference says
how much of each place has the paint (not the rust, and not the dust).
"""

from __future__ import annotations

import math

import bpy


def srgb(color: str) -> tuple:
    c = [int(color.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


class Nodes:
    """A node tree of a material as code.

    The mesh has these values at its points (bake.py): "own" is the place in its own part (-1 to
    1), "axle" is the place from the axle of its wheel, "wheel" is 1 on a wheel, and "ground" is
    the height over the ground (one value for a wheel, because a wheel turns)."""

    def __init__(self, material, numbers: dict, age: float, seed: float):
        material.use_nodes = True
        self.tree = material.node_tree
        self.tree.nodes.clear()
        self.numbers, self.age, self.seed = numbers, age, seed
        geometry = self.new("ShaderNodeNewGeometry")
        self.normal = geometry.outputs["Normal"]
        self.place = geometry.outputs["Position"]
        self.own = self.value_of("own", "Vector")
        self.axle = self.value_of("axle", "Vector")
        self.wheel = self.value_of("wheel", "Fac")
        self.ground = self.value_of("ground", "Fac")
        self.up = self.lerp(self.wheel, self.split(self.normal)[2], 0.12)
        self.paint = self.new("ShaderNodeRGB")
        self.paint.name = "PAINT"
        self.paint.outputs[0].default_value = (1.0, 1.0, 1.0, 1.0)

    def number(self, name: str) -> float:
        """A number of the recipe at the age of this surface."""
        new, old = self.numbers[name]
        return new + (old - new) * self.age

    def new(self, kind: str, **values):
        node = self.tree.nodes.new(kind)
        for key, value in values.items():
            setattr(node, key, value)
        return node

    def value_of(self, name: str, output: str):
        return self.new("ShaderNodeAttribute", attribute_name=name).outputs[output]

    def put(self, socket, value) -> None:
        if isinstance(value, bpy.types.NodeSocket):
            self.tree.links.new(value, socket)
        else:
            socket.default_value = value

    def math(self, operation: str, a, b=0.0, clamp: bool = False):
        node = self.new("ShaderNodeMath", operation=operation, use_clamp=clamp)
        self.put(node.inputs[0], a)
        self.put(node.inputs[1], b)
        return node.outputs[0]

    def split(self, vector):
        node = self.new("ShaderNodeSeparateXYZ")
        self.put(node.inputs[0], vector)
        return node.outputs

    def ramp(self, value, a, b, low=0.0, high=1.0):
        node = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        for i, x in enumerate((value, a, b, low, high)):
            self.put(node.inputs[i], x)
        return node.outputs[0]

    def noise(self, scale, detail=4, rough=0.55, stretch=None, distortion=0.0, seed=0.0, vector=None):
        mapping = self.new("ShaderNodeMapping")
        self.put(mapping.inputs[0], self.place if vector is None else vector)
        s = seed + self.seed
        mapping.inputs["Location"].default_value = (s, s * 1.7, s * 0.6)
        if stretch:
            mapping.inputs["Scale"].default_value = stretch
        node = self.new("ShaderNodeTexNoise")
        self.put(node.inputs["Vector"], mapping.outputs[0])
        for name, value in (("Scale", scale), ("Detail", detail), ("Roughness", rough), ("Distortion", distortion)):
            node.inputs[name].default_value = value
        return node.outputs[0]

    def cells(self, scale, vector=None):
        """How far a place is from the edge of its cell (a grain, or cracks)."""
        node = self.new("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        self.put(node.inputs["Vector"], self.place if vector is None else vector)
        node.inputs["Scale"].default_value = scale
        return node.outputs[0]

    def mix(self, part, a, b):
        node = self.new("ShaderNodeMix", data_type="RGBA")
        for i, x in ((0, part), (6, a), (7, b)):
            self.put(node.inputs[i], x)
        return node.outputs[2]

    def lerp(self, part, a, b):
        return self.math("ADD", self.math("MULTIPLY", a, self.math("SUBTRACT", 1.0, part)), self.math("MULTIPLY", b, part))

    def most(self, *values):
        out = values[0]
        for value in values[1:]:
            out = self.math("MAXIMUM", out, value)
        return out

    def edge(self, radius):
        """1 on a sharp edge."""
        bevel = self.new("ShaderNodeBevel", samples=6)
        bevel.inputs[0].default_value = radius
        dot = self.new("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        self.put(dot.inputs[0], bevel.outputs[0])
        self.put(dot.inputs[1], self.normal)
        return self.ramp(dot.outputs["Value"], 0.999, 0.90)

    def corner(self, distance):
        """1 in a corner that is deep."""
        node = self.new("ShaderNodeAmbientOcclusion", samples=10)
        node.inputs["Distance"].default_value = distance
        return self.ramp(node.outputs["AO"], 0.85, 0.25)

    def soft(self, radius):
        bevel = self.new("ShaderNodeBevel", samples=8)
        bevel.inputs[0].default_value = radius
        return bevel.outputs[0]

    def bump(self, height, strength, distance, under=None):
        node = self.new("ShaderNodeBump")
        node.inputs["Strength"].default_value = strength
        node.inputs["Distance"].default_value = distance
        self.put(node.inputs["Height"], height)
        if under is not None:
            self.put(node.inputs["Normal"], under)
        return node.outputs[0]


# --- what each surface gets ------------------------------------------------------------------

def dust(n: Nodes, color, rough, metal=0.0, more=1.0):
    """Dust on the places that look up and in the corners, and dry mud from the road near the ground."""
    amount = n.number("dust") * more
    patches = n.ramp(n.noise(5, 5, 0.6, seed=3), 0.25, 0.7, 0.35, 1.0)
    mud = n.math("MULTIPLY", n.ramp(n.ground, n.number("mud_m"), 0.02), n.ramp(n.noise(22, 6, 0.7, seed=8), 0.35, 0.65))
    part = n.most(n.math("MULTIPLY", n.ramp(n.up, 0.35, 1.0), 0.55), n.math("MULTIPLY", n.corner(0.06), 0.8), mud)
    part = n.math("MULTIPLY", n.math("MULTIPLY", part, patches), amount, clamp=True)
    return n.mix(part, color, srgb(n.numbers["dust_color"])), n.lerp(part, rough, 0.92), n.math("MULTIPLY", metal, n.math("SUBTRACT", 1.0, part))


def paint(n: Nodes, color: str):
    """Old paint on steel: it is a little white where the sun is on it, with rust where a stone hit it."""
    base = n.paint.outputs[0] if color == "own" else srgb(color)
    fine = n.noise(60, 5, 0.7, seed=2)
    fade = n.ramp(n.noise(3.0, 4, 0.6, seed=1), 0.3, 0.7, 0.0, n.number("fade"))
    pale = n.mix(0.32, base, srgb("#b9b3a4"))
    c = n.mix(fade, base, pale)
    c = n.mix(n.math("MULTIPLY", n.ramp(n.up, 0.2, 1.0), n.number("sun")), c, srgb("#c9c2b0"))
    # Fine scratches.
    lines = n.ramp(n.noise(26, 5, 0.75, stretch=(1, 7, 1), seed=12), 0.66, 0.74, 0.0, n.number("scratches"))
    c = n.mix(lines, c, srgb("#c4beb0"))
    chips = n.number("chips")
    chip = n.ramp(n.math("ADD", n.math("MULTIPLY", n.edge(0.0035), 0.62), n.math("MULTIPLY", fine, 0.62)), 0.94 - 0.24 * chips, 1.0 - 0.24 * chips)
    spot = n.ramp(n.noise(38, 6, 0.75, seed=5), 0.735 - 0.04 * chips, 0.77 - 0.04 * chips)
    chip = n.math("MAXIMUM", chip, n.math("MULTIPLY", spot, chips), clamp=True)
    rust = n.mix(n.noise(90, 4, 0.7, seed=6), srgb("#4a2413"), srgb("#8a5230"))
    round_it = n.ramp(n.math("ADD", n.math("MULTIPLY", n.edge(0.009), 0.55), n.math("MULTIPLY", fine, 0.6)), 0.62, 0.9, 0.0, 0.45 * chips)
    c = n.mix(chip, n.mix(round_it, c, srgb("#7d5a3c")), rust)
    shine = n.number("shine")
    rough = n.lerp(chip, n.ramp(n.noise(14, 6, 0.7, seed=4), 0.25, 0.75, shine - 0.08, shine + 0.18), 0.88)
    relief = n.bump(n.math("SUBTRACT", n.math("MULTIPLY", fine, 0.05), chip), 0.5, 0.0006, n.soft(0.003))
    c, rough, _ = dust(n, c, rough)
    return c, 0.0, rough, relief


def metal(n: Nodes, color: str):
    """Chrome, steel, or aluminum: bright, then dull, then with points and edges of rust."""
    rust = n.number("rust")
    points = n.ramp(n.noise(120, 6, 0.8, seed=7), 0.68 - 0.13 * rust, 0.78 - 0.13 * rust)
    part = n.math("MULTIPLY", n.math("MAXIMUM", points, n.math("MULTIPLY", n.corner(0.03), 0.9)), n.ramp(n.noise(9, 4, 0.6, seed=9), 0.35, 0.62))
    part = n.math("MULTIPLY", part, rust, clamp=True)
    grey = n.mix(n.ramp(n.noise(7, 5, 0.6, seed=10), 0.35, 0.7, 0.0, n.number("dull")), srgb(color), n.mix(0.5, srgb(color), srgb("#6d6a65")))
    c = n.mix(part, grey, n.mix(n.noise(200, 3, 0.7), srgb("#5a3018"), srgb("#93603a")))
    shine = n.number("shine")
    rough = n.lerp(part, n.ramp(n.noise(30, 6, 0.7, seed=4), 0.3, 0.7, shine - 0.06, shine + 0.16), 0.85)
    relief = n.bump(part, 0.4, 0.0005, n.soft(0.002))
    c, rough, bright = dust(n, c, rough, n.lerp(part, 1.0, 0.1))
    return c, bright, rough, relief


def rubber(n: Nodes, color: str):
    """A tire with its profile, or a grip."""
    c = n.mix(n.ramp(n.noise(12, 5, 0.7), 0.3, 0.7, 0.0, n.number("fade")), srgb(color), srgb("#45423e"))
    along, y, z = n.split(n.axle)[:3]
    radius = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", y, y), n.math("MULTIPLY", z, z)))
    turn = n.math("ARCTAN2", z, y)
    # The grooves: slanted lines on the face, and three lines round the tire.
    side = n.math("ABSOLUTE", along)
    slant = n.math("SINE", n.math("ADD", n.math("MULTIPLY", turn, n.numbers["grooves"]), n.math("MULTIPLY", side, 190.0)))
    groove = n.ramp(slant, 0.45, 0.8)
    ring = n.ramp(n.math("SINE", n.math("MULTIPLY", along, 420.0)), 0.55, 0.85)
    face = n.ramp(radius, n.numbers["face_m"][0], n.numbers["face_m"][1])
    deep = n.math("MULTIPLY", n.math("MULTIPLY", n.math("MAXIMUM", groove, ring), face), n.wheel)
    c = n.mix(n.math("MULTIPLY", deep, 0.75), c, srgb("#0c0b0b"))
    # The face is grey from the road.
    c = n.mix(n.math("MULTIPLY", n.math("MULTIPLY", face, n.wheel), n.math("MULTIPLY", n.math("SUBTRACT", 1.0, deep), 0.45)), c, srgb("#57534d"))
    relief = n.bump(n.math("SUBTRACT", n.math("MULTIPLY", n.noise(260, 3, 0.6), 0.12), deep), 0.8, 0.0022, n.soft(0.002))
    c, rough, _ = dust(n, c, 0.86)
    return c, 0.0, rough, relief


def vinyl(n: Nodes, color: str):
    """The cover of a seat: a grain, pale places where people sit, and cracks."""
    grain = n.ramp(n.cells(420), 0.0, 0.12)
    bend = n.new("ShaderNodeVectorMath", operation="ADD")
    wave = n.new("ShaderNodeTexNoise")
    n.put(wave.inputs["Vector"], n.place)
    wave.inputs["Scale"].default_value = 16
    small = n.new("ShaderNodeVectorMath", operation="SCALE")
    n.put(small.inputs[0], wave.outputs["Color"])
    small.inputs["Scale"].default_value = 0.05
    n.put(bend.inputs[0], n.place)
    n.put(bend.inputs[1], small.outputs[0])
    cracks = n.number("cracks")
    crack = n.math("MULTIPLY", n.ramp(n.cells(26, bend.outputs[0]), 0.016, 0.0), n.ramp(n.noise(6, 5, 0.65, seed=11), 0.66 - 0.16 * cracks, 0.84 - 0.16 * cracks))
    crack = n.math("MULTIPLY", crack, cracks)
    worn = n.mix(0.30, srgb(color), srgb("#b9aa9a"))
    c = n.mix(n.ramp(n.noise(4, 4, 0.6), 0.3, 0.7, 0.0, n.number("fade")), srgb(color), worn)
    c = n.mix(n.math("MULTIPLY", n.edge(0.012), 0.45 * n.number("fade")), c, worn)
    c = n.mix(n.math("MULTIPLY", crack, 0.55), c, srgb("#a8937f"))
    c = n.mix(n.math("MULTIPLY", n.corner(0.03), 0.6), c, srgb("#14100e"))
    shine = n.number("shine")
    rough = n.lerp(n.math("SUBTRACT", 1.0, grain), n.ramp(n.noise(10, 5, 0.7, seed=2), 0.3, 0.7, shine - 0.06, shine + 0.18), 0.7)
    relief = n.bump(n.math("SUBTRACT", n.math("MULTIPLY", grain, 0.25), crack), 0.45, 0.0009, n.soft(0.004))
    c, rough, _ = dust(n, c, rough)
    return c, 0.0, rough, relief


def canvas(n: Nodes, color: str):
    """A cloth that was years in the sun and in the rain."""
    x, y, z = n.split(n.place)[:3]
    weave = n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", x, 2600)), n.math("SINE", n.math("MULTIPLY", n.math("ADD", y, z), 2600)))
    fade = n.number("fade")
    c = n.mix(n.ramp(n.noise(5, 6, 0.65), 0.3, 0.7, 0.0, fade), srgb(color), n.mix(0.55, srgb(color), srgb("#b8b494")))
    c = n.mix(n.math("MULTIPLY", n.ramp(n.up, 0.3, 1.0), n.number("sun")), c, srgb("#a7a68a"))
    stains = n.number("stains")
    streak = n.ramp(n.noise(9, 6, 0.7, stretch=(6, 6, 0.6), seed=4), 0.52, 0.72)
    c = n.mix(n.math("MULTIPLY", streak, 0.5 * stains), c, srgb("#4b4a38"))
    spot = n.noise(3.4, 7, 0.62, distortion=0.6, seed=14)
    ring = n.math("SUBTRACT", n.ramp(spot, 0.555, 0.575), n.ramp(spot, 0.585, 0.63))
    c = n.mix(n.math("MULTIPLY", ring, 0.35 * stains), c, srgb("#6a5a3c"))
    c = n.mix(n.math("MULTIPLY", n.edge(0.01), 0.5 * fade), c, srgb("#c2bfa4"))
    c = n.mix(n.math("MULTIPLY", n.corner(0.08), 0.5), c, srgb("#2a2b20"))
    folds = n.noise(16, 4, 0.6, stretch=(1, 2.2, 2.2), distortion=0.4, seed=6)
    relief = n.bump(n.math("MULTIPLY", weave, 0.12), 0.5, 0.0008, n.bump(folds, 0.55, n.number("folds_m")))
    c, rough, _ = dust(n, c, 0.9)
    return c, 0.0, rough, relief


def wood(n: Nodes, color: str):
    """A plank: grey from the sun, with its lines."""
    lines = n.noise(20, 6, 0.65, stretch=(1, 8, 8), distortion=0.5)
    c = n.mix(n.ramp(lines, 0.3, 0.7, 0.0, 1.0), srgb(color), n.mix(n.number("fade"), srgb(color), srgb("#8f857a")))
    c = n.mix(n.math("MULTIPLY", n.edge(0.004), 0.6), c, srgb("#c9b490"))
    c, rough, _ = dust(n, c, 0.8)
    return c, 0.0, rough, n.bump(lines, 0.5, 0.001, n.soft(0.003))


def plastic(n: Nodes, color: str):
    """A plastic form: a little yellow from the sun, with scratches, and dirt in its corners."""
    c = n.mix(n.ramp(n.noise(5, 4, 0.6), 0.3, 0.7, 0.0, n.number("fade")), srgb(color), n.mix(0.5, srgb(color), srgb(n.numbers["old_color"])))
    lines = n.ramp(n.noise(30, 6, 0.8, stretch=(1, 5, 1)), 0.62, 0.70, 0.0, n.number("scratches"))
    c = n.mix(lines, c, srgb("#8f887b") if sum(srgb(color)[:3]) > 1.2 else srgb("#a8a398"))
    c = n.mix(n.math("MULTIPLY", n.corner(0.035), n.number("dirt")), c, srgb("#3d352a"))
    shine = n.number("shine")
    rough = n.ramp(n.noise(18, 6, 0.7, seed=4), 0.3, 0.7, shine - 0.08, shine + 0.18)
    c, rough, _ = dust(n, c, rough)
    return c, 0.0, rough, n.bump(n.noise(300, 2, 0.5), 0.12, 0.0004, n.soft(0.003))


def glass(n: Nodes, color: str, form: str = "lens"):
    """Glass: it is never black. "headlight": the silver bowl, the lines of the glass, and the bulb. "lens": a
    colored lens with its lines. "mirror": a mirror. "dial": a speedometer that no person can read."""
    x, y, z = n.split(n.own)[:3]
    far = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", x, x), n.math("MULTIPLY", z, z)))
    rough, bright = n.number("shine"), 0.0
    relief = n.soft(0.002)
    if form == "headlight":
        # A bowl: bright at its edge, darker rings to the middle, and the warm bulb.
        bowl = n.mix(n.ramp(far, 0.15, 0.95), srgb("#8f9494"), srgb("#dfe2e0"))
        lines = n.ramp(n.math("SINE", n.math("MULTIPLY", x, 62.0)), -0.2, 0.9, 0.0, 0.42)
        c = n.mix(lines, bowl, srgb("#6f7575"))
        c = n.mix(n.ramp(n.noise(3.0, 3, 0.5, vector=n.own), 0.45, 0.62, 0.0, 0.5), c, srgb("#f3f3ec"))
        c = n.mix(n.ramp(far, 0.24, 0.16), c, srgb("#f4e6bd"))
        c = n.mix(n.ramp(far, 0.97, 1.0, 0.0, 0.7), c, srgb("#5d6060"))
        relief = n.bump(n.math("SINE", n.math("MULTIPLY", x, 62.0)), 0.5, 0.0012, relief)
    elif form == "lens":
        # The small squares in the glass throw the light back.
        squares = n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", x, 34.0)), n.math("SINE", n.math("MULTIPLY", z, 34.0)))
        c = n.mix(n.ramp(squares, -0.6, 0.8, 0.0, 0.55), srgb(color), n.mix(0.45, srgb(color), srgb("#fff2e0")))
        c = n.mix(n.ramp(far, 0.55, 0.0, 0.0, 0.35), c, n.mix(0.55, srgb(color), srgb("#fff6df")))
        relief = n.bump(squares, 0.5, 0.0012, relief)
    elif form == "mirror":
        # The sky in the top half, and the street in the lower half.
        c = n.mix(n.ramp(z, -0.25, 0.10), srgb("#7f807b"), srgb("#cdd1d1"))
        c = n.mix(n.ramp(n.noise(2.0, 4, 0.6, vector=n.own), 0.4, 0.6, 0.0, 0.25), c, srgb("#e3e4e1"))
    else:
        turn = n.math("ARCTAN2", y, x)
        ticks = n.math("MULTIPLY", n.ramp(n.math("SINE", n.math("MULTIPLY", turn, 24.0)), 0.55, 0.85), n.math("MULTIPLY", n.ramp(far, 0.62, 0.66), n.ramp(far, 0.84, 0.80)))
        needle = n.math("MULTIPLY", n.ramp(n.math("ABSOLUTE", n.math("SUBTRACT", y, n.math("MULTIPLY", x, 0.5))), 0.05, 0.03), n.math("MULTIPLY", n.ramp(x, 0.03, 0.0), n.ramp(far, 0.70, 0.66)))
        c = n.mix(ticks, srgb(color), srgb("#dcdad0"))
        c = n.mix(needle, c, srgb("#d0532f"))
    c, rough, _ = dust(n, c, rough)
    return c, bright, rough, relief


def plate(n: Nodes, color: str):
    """A number plate that no person can read: dark marks in two rows."""
    x, y, z = n.split(n.own)[:3]
    row = n.math("MAXIMUM", n.math("MULTIPLY", n.ramp(z, 0.10, 0.13), n.ramp(z, 0.45, 0.42)), n.math("MULTIPLY", n.ramp(z, -0.48, -0.45), n.ramp(z, -0.05, -0.08)))
    marks = n.ramp(n.noise(9.0, 1, 0.4, stretch=(1.4, 0.1, 1.1), vector=n.own), 0.47, 0.50)
    c = n.mix(n.math("MULTIPLY", n.math("MULTIPLY", row, marks), n.ramp(n.math("ABSOLUTE", x), 0.80, 0.76)), srgb(color), srgb("#26292c"))
    c, rough, _ = dust(n, c, 0.5)
    return c, 0.0, rough, n.soft(0.002)


KINDS = {"paint": paint, "metal": metal, "rubber": rubber, "vinyl": vinyl, "canvas": canvas, "wood": wood,
         "plastic": plastic, "glass": glass, "plate": plate}


def make(material, recipe: dict, look: dict) -> dict:
    """The nodes of a material. Gives the sockets that bake.py needs."""
    n = Nodes(material, recipe, float(look.get("age", 0.5)), float(look.get("seed", 0.0)))
    more = {"form": look["form"]} if "form" in look else {}
    color, bright, rough, relief = KINDS[recipe["kind"]](n, look["color"], **more)
    surface = n.new("ShaderNodeBsdfPrincipled")
    for name, value in (("Base Color", color), ("Metallic", bright), ("Roughness", rough), ("Normal", relief)):
        n.put(surface.inputs[name], value)
    flat = n.new("ShaderNodeEmission")
    shine = n.new("ShaderNodeCombineColor")
    for i, value in enumerate((1.0, rough, bright)):
        n.put(shine.inputs[i], value)
    out = n.new("ShaderNodeOutputMaterial")
    return {"color": color, "shine": shine.outputs[0], "surface": surface.outputs[0], "flat": flat, "out": out.inputs[0],
            "paint": n.paint, "tree": n.tree}
