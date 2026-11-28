"""
Generates assets/models/engine-room.glb for MarineInspect 3D.

The brief says the engine room is a separate 3D scene with 12 selectable
parts whose nodes are named EngineRoom_<Part>. The file was not supplied,
so it is built here procedurally, laid out like a real container-ship
engine room:

  * green deck plating with yellow safety lines, white bulkheads with
    frames, overhead and floor-level pipe runs (red / yellow / blue)
  * the two-stroke main engine in its dark engine pit, with cylinder
    covers, exhaust bends into a silver exhaust manifold, scavenge air
    receiver and turbocharger; white guard rails around the pit
  * three yellow diesel generator sets (engine, alternator, radiator) on a
    raised flat with yellow railings
  * horizontal ballast / fire / cooling pumps (finned motors, volutes,
    pipe bends) on dark plinths, air compressors with receivers, the
    main switchboard, the auxiliary boiler and the shaft line

Rules this script follows:
  * one glTF node per machine, named exactly EngineRoom_<Part>
    (the app finds parts by this prefix)
  * each machine is ONE mesh (its shapes are merged) so tapping any piece
    of it selects the whole machine
  * colours are vertex colours, so no texture files are needed
  * room geometry (deck, walls, pipes, platform, rails) uses the Room_
    prefix and is NOT selectable
  * units are metres, Y is up, X runs along the ship (aft = +X)

Usage:
    pip install trimesh numpy
    python tool/generate_engine_room.py
"""

from pathlib import Path

import numpy as np
import trimesh

OUTPUT = Path(__file__).resolve().parent.parent / "assets" / "models" / "engine-room.glb"

# ---------------------------------------------------------------- colours
DECK_GREEN = (52, 150, 92)
DECK_GREEN_DARK = (40, 122, 74)
SAFETY_YELLOW = (238, 196, 40)
PIT_DARK = (26, 32, 42)
PLINTH_DARK = (34, 38, 46)
BLACK = (24, 26, 30)
WALL = (232, 236, 240)
FRAME_WHITE = (214, 220, 226)
STEEL = (176, 184, 192)
SILVER = (214, 220, 226)
DARK_STEEL = (82, 90, 100)

ENGINE_BLUE = (186, 214, 232)       # main engine: light blue-grey
ENGINE_BLUE_DARK = (150, 182, 204)
ENGINE_WHITE = (226, 236, 244)
GENSET_YELLOW = (232, 184, 52)      # generator sets
GENSET_YELLOW_DARK = (196, 150, 36)
BALLAST_GREEN = (40, 150, 96)
FIRE_RED = (220, 56, 44)
COOLING_BLUE = (40, 140, 200)
AIR_TEAL = (36, 150, 160)
SWITCH_GREY = (222, 226, 230)
BOILER_SILVER = (206, 212, 218)
LAMP_GREEN = (40, 200, 90)
LAMP_RED = (220, 50, 50)
LAMP_AMBER = (240, 170, 30)
PIPE_RED = (214, 64, 52)
PIPE_YELLOW = (236, 196, 52)
PIPE_BLUE = (86, 150, 196)
GRATING = (64, 72, 82)
CHECKER = (44, 132, 80)
LAMP_WHITE = (250, 246, 220)
GAUGE_WHITE = (240, 240, 236)
TRAY_GREY = (150, 158, 166)


# ---------------------------------------------------------------- shapes
def _linear(c: int) -> int:
    """sRGB 0-255 -> linear 0-255. glTF vertex colours (COLOR_0) are linear;
    writing sRGB values directly makes every colour look washed out."""
    v = c / 255.0
    v = v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return int(round(v * 255))


def _paint(mesh: trimesh.Trimesh, color) -> trimesh.Trimesh:
    rgba = [*(_linear(c) for c in color), 255]
    mesh.visual = trimesh.visual.ColorVisuals(
        mesh, vertex_colors=np.tile(rgba, (len(mesh.vertices), 1))
    )
    return mesh


def box(size, center, color):
    """Axis-aligned box. Vertices are unmerged so each face is flat-shaded."""
    m = trimesh.creation.box(extents=size)
    m.unmerge_vertices()
    m.apply_translation(center)
    return _paint(m, color)


def cylinder(radius, length, center, color, axis="y", sections=20):
    """Cylinder along the given axis ('x', 'y' or 'z')."""
    m = trimesh.creation.cylinder(radius=radius, height=length, sections=sections)
    if axis == "x":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0]))
    elif axis == "y":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
    m.apply_translation(center)
    return _paint(m, color)


def sphere(radius, center, color):
    m = trimesh.creation.icosphere(subdivisions=1, radius=radius)
    m.apply_translation(center)
    return _paint(m, color)


def tube(points, radius, color, sections=12):
    """Pipe through a list of points: a cylinder per segment, ball joints."""
    pts = [np.asarray(p, dtype=float) for p in points]
    parts = []
    for a, b in zip(pts[:-1], pts[1:]):
        if np.linalg.norm(b - a) < 1e-6:
            continue
        seg = trimesh.creation.cylinder(radius=radius, segment=[a, b], sections=sections)
        parts.append(_paint(seg, color))
    for p in pts[1:-1]:
        parts.append(sphere(radius, p, color))
    return trimesh.util.concatenate(parts)


def arc(center, radius, a0, a1, plane="xz", n=12, y=0.0):
    """Points on a circular arc (degrees). plane 'xz' (horizontal, at
    height y) or 'yz' / 'xy' (vertical)."""
    out = []
    for t in np.linspace(np.radians(a0), np.radians(a1), n):
        c, s = np.cos(t) * radius, np.sin(t) * radius
        cx, cy, cz = center
        if plane == "xz":
            out.append((cx + c, y, cz + s))
        elif plane == "yz":
            out.append((cx, cy + s, cz + c))
        else:  # xy
            out.append((cx + c, cy + s, cz))
    return out


def ring(major, minor, center, color, axis="y", sections=20):
    """Torus (flanges, handwheels, fan guards) facing along `axis`."""
    m = trimesh.creation.torus(major_radius=major, minor_radius=minor,
                               major_sections=sections, minor_sections=6)
    if axis == "x":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0]))
    elif axis == "y":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
    m.apply_translation(center)
    return _paint(m, color)


def bolt_circle(radius, n, center, color, axis="x", bolt=0.04, length=0.08):
    """Ring of bolt heads around a flange."""
    cx, cy, cz = center
    out = []
    for i in range(n):
        a = 2 * np.pi * i / n
        c, s_ = np.cos(a) * radius, np.sin(a) * radius
        if axis == "x":
            pos = (cx, cy + c, cz + s_)
        elif axis == "y":
            pos = (cx + c, cy, cz + s_)
        else:
            pos = (cx + c, cy + s_, cz)
        out.append(cylinder(bolt, length, pos, color, axis=axis, sections=6))
    return out


def handwheel(center, color, axis="y", r=0.22):
    """Valve handwheel: rim, spokes and stem."""
    cx, cy, cz = center
    parts = [ring(r, 0.03, center, color, axis=axis, sections=16)]
    for a in (0, np.pi / 2):
        d = np.array([np.cos(a), np.sin(a)]) * r
        if axis == "y":
            p0, p1 = (cx - d[0], cy, cz - d[1]), (cx + d[0], cy, cz + d[1])
        elif axis == "x":
            p0, p1 = (cx, cy - d[0], cz - d[1]), (cx, cy + d[0], cz + d[1])
        else:
            p0, p1 = (cx - d[0], cy - d[1], cz), (cx + d[0], cy + d[1], cz)
        parts.append(tube([p0, p1], 0.018, color, sections=6))
    return parts


def ladder(bottom, top_y, color, width=0.5, facing="z"):
    """Vertical ladder: two stiles and rungs every 0.3 m."""
    bx, by, bz = bottom
    off = np.array((width / 2, 0, 0)) if facing == "z" else np.array((0, 0, width / 2))
    b = np.array(bottom, float)
    parts = []
    for sgn in (-1, 1):
        parts.append(tube([b + sgn * off, b + sgn * off + (0, top_y - by + 1.0, 0)], 0.03, color, sections=6))
    for y in np.arange(by + 0.3, top_y, 0.3):
        parts.append(tube([b - off + (0, y - by, 0), b + off + (0, y - by, 0)], 0.022, color, sections=6))
    return parts


def merge(*parts) -> trimesh.Trimesh:
    flat = []
    for p in parts:
        if isinstance(p, (list, tuple)):
            flat.extend(p)
        else:
            flat.append(p)
    return trimesh.util.concatenate(flat)


def railing(p0, p1, color, height=1.1, post_every=1.6, radius=0.045):
    """Straight guard rail from p0 to p1 (deck level points): posts plus
    top and mid rails."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    length = np.linalg.norm(p1 - p0)
    n = max(1, int(round(length / post_every)))
    parts = []
    for i in range(n + 1):
        p = p0 + (p1 - p0) * i / n
        parts.append(tube([p, p + (0, height, 0)], radius, color, sections=8))
    for h in (height, height * 0.5):
        parts.append(tube([p0 + (0, h, 0), p1 + (0, h, 0)], radius, color, sections=8))
    return merge(parts)


# ---------------------------------------------------------------- layout
ME_X0, ME_X1 = -9.0, 7.0          # main engine length along X
PIT = (-11.0, 9.0, -3.4, 3.4)     # x0, x1, z0, z1 of the engine pit
DECK_Y = 2.2                       # raised flat for the generator sets
FLAT_Z0, FLAT_Z1 = -10.6, -4.8


# ---------------------------------------------------------------- machines
def main_engine():
    """Two-stroke main engine: bedplate, frame, cylinder block, 8 cylinder
    units with covers, exhaust bends into the manifold, scavenge receiver
    and turbocharger."""
    length = ME_X1 - ME_X0
    cx = (ME_X0 + ME_X1) / 2
    pieces = [
        box((length, 1.2, 4.6), (cx, 0.6, 0), ENGINE_BLUE_DARK),     # bedplate
        box((length, 3.0, 3.8), (cx, 2.7, 0), ENGINE_BLUE),          # frame / crankcase
        box((length, 1.4, 3.2), (cx, 4.9, 0), ENGINE_WHITE),         # cylinder block
        box((length + 0.2, 0.12, 3.9), (cx, 4.2, 0), ENGINE_BLUE_DARK),  # frame top edge
        # scavenge air receiver along the front
        cylinder(0.7, length - 1.0, (cx, 4.9, 2.1), ENGINE_BLUE, axis="x"),
        # exhaust manifold along the back (big silver pipe)
        cylinder(0.95, length + 0.8, (cx, 6.6, -1.9), SILVER, axis="x", sections=28),
        sphere(0.95, (ME_X0 - 0.4, 6.6, -1.9), SILVER),
        # manifold -> turbocharger at the aft end
        tube([(ME_X1 + 0.4, 6.6, -1.9), (ME_X1 + 1.2, 6.6, -1.9), (ME_X1 + 1.6, 6.2, -0.8)],
             0.75, SILVER, sections=20),
        cylinder(1.05, 1.6, (ME_X1 + 1.6, 5.8, -0.6), ENGINE_BLUE, axis="x", sections=28),
        cylinder(0.6, 0.8, (ME_X1 + 2.6, 5.8, -0.6), ENGINE_BLUE_DARK, axis="x"),
    ]
    for i in range(8):
        x = ME_X0 + 1.0 + i * (length - 2.0) / 7
        # crankcase doors (two per unit) with handles, on both faces
        for side in (1.93, -1.93):
            for dx in (-0.3, 0.3):
                pieces.append(box((0.5, 1.2, 0.06), (x + dx, 2.6, side), ENGINE_BLUE_DARK))
                pieces.append(cylinder(0.03, 0.2, (x + dx, 2.6, side * 1.03), STEEL, axis="z", sections=6))
        # stay bolts on the cylinder block
        for dx in (-0.55, 0.55):
            pieces.append(cylinder(0.05, 1.5, (x + dx, 4.95, 1.62), STEEL, sections=6))
        # cylinder cover: base flange, cover, bolt ring, valve housing
        pieces.append(cylinder(0.72, 0.12, (x, 5.66, 0.3), ENGINE_BLUE_DARK, sections=24))
        pieces.append(cylinder(0.62, 0.55, (x, 6.0, 0.3), ENGINE_WHITE, sections=24))
        pieces.extend(bolt_circle(0.55, 10, (x, 6.3, 0.3), DARK_STEEL, axis="y", bolt=0.045, length=0.1))
        pieces.append(cylinder(0.4, 0.3, (x, 6.43, 0.3), STEEL, sections=20))
        pieces.append(box((0.5, 0.3, 0.5), (x, 6.72, 0.3), ENGINE_BLUE))      # exhaust valve housing
        pieces.append(cylinder(0.12, 0.35, (x, 7.02, 0.3), DARK_STEEL))       # actuator
        pieces.append(cylinder(0.05, 0.4, (x + 0.42, 6.2, 0.75), DARK_STEEL))  # indicator cock
        pieces.append(cylinder(0.1, 0.5, (x - 0.42, 6.05, 0.7), SILVER))       # fuel valve
        # exhaust bend from the valve housing over into the manifold
        bend = arc((x, 6.75, -0.8), 1.1, 0, 180, plane="yz", n=16)
        pieces.append(tube([(x, 6.72, 0.3)] + bend[1:], 0.24, ENGINE_BLUE, sections=14))
        pieces.append(ring(0.3, 0.05, (x, 6.75 + 1.1 * np.sin(np.radians(170)), -0.8 - 1.1 * np.cos(np.radians(10))),
                           ENGINE_BLUE_DARK, axis="z", sections=14))
        # fuel / starting-air pipes on the front
        pieces.append(tube([(x - 0.3, 4.2, 1.62), (x - 0.3, 5.5, 1.35), (x - 0.42, 5.9, 0.7)],
                           0.05, SILVER, sections=6))
    # manifold bands and end flanges
    for bx in np.arange(ME_X0, ME_X1 + 0.1, 1.0):
        pieces.append(ring(0.97, 0.06, (bx, 6.6, -1.9), STEEL, axis="x", sections=24))
    # long pipe runs along the front: lube oil, fuel, cooling water
    for dy, r, col in ((3.4, 0.11, PIPE_YELLOW), (3.75, 0.08, SILVER), (1.5, 0.12, PIPE_BLUE)):
        pieces.append(cylinder(r, length - 0.6, (cx, dy, 2.25), col, axis="x", sections=10))
        for bx in np.arange(ME_X0 + 1.0, ME_X1, 2.0):
            pieces.append(box((0.08, 0.25, 0.3), (bx, dy, 2.08), DARK_STEEL))  # brackets
    # local control panel at the fore end
    pieces.append(box((0.3, 1.6, 1.4), (ME_X0 - 0.35, 2.4, 1.0), SWITCH_GREY))
    for k, col in enumerate((LAMP_GREEN, LAMP_AMBER, LAMP_RED)):
        pieces.append(box((0.04, 0.12, 0.12), (ME_X0 - 0.52, 2.9, 0.6 + k * 0.3), col))
    pieces.append(box((0.04, 0.4, 0.8), (ME_X0 - 0.52, 2.3, 1.0), BLACK))
    # turbocharger details: compressor scroll, silencer with ribs
    pieces.append(ring(1.0, 0.12, (ME_X1 + 1.0, 5.8, -0.6), ENGINE_BLUE_DARK, axis="x", sections=24))
    pieces.append(cylinder(0.75, 1.0, (ME_X1 + 3.3, 5.8, -0.6), SILVER, axis="x", sections=24))
    for k in range(5):
        pieces.append(ring(0.77, 0.04, (ME_X1 + 2.9 + k * 0.2, 5.8, -0.6), STEEL, axis="x", sections=24))
    # charge air pipe down to the scavenge receiver
    pieces.append(tube([(ME_X1 + 1.6, 5.2, -0.1), (ME_X1 + 1.6, 5.0, 1.4), (ME_X1 - 0.6, 4.9, 2.1)],
                       0.35, ENGINE_BLUE, sections=16))
    return merge(pieces)


def engine_galleries():
    """Walkways along the main engine at cylinder-block level, with white
    railings and ladders down to the deck (room geometry, not a part)."""
    y = 4.2
    parts = []
    for z, edge in ((2.75, 3.25), (-2.85, -3.35)):
        parts.append(box((ME_X1 - ME_X0 + 0.6, 0.08, 1.0), ((ME_X0 + ME_X1) / 2, y, z), GRATING))
        for gx in np.arange(ME_X0, ME_X1, 0.5):  # grating bars
            parts.append(box((0.03, 0.02, 0.95), (gx, y + 0.05, z), BLACK))
        parts.append(railing((ME_X0 - 0.3, y, edge), (ME_X1 + 0.3, y, edge), FRAME_WHITE, post_every=1.8))
        for sx in (ME_X0 + 0.5, ME_X1 - 1.5):  # brackets under the walkway
            parts.append(box((0.12, 0.8, 0.12), (sx, y - 0.4, edge), FRAME_WHITE))
    parts.extend(ladder((ME_X0 - 0.2, 0.0, 3.4), y, FRAME_WHITE, facing="z"))
    parts.extend(ladder((ME_X1 - 0.5, 0.0, -3.5), y, FRAME_WHITE, facing="z"))
    return merge(parts)


def genset(x):
    """Diesel generator set on the raised flat: skid, alternator, engine
    block with rocker covers, turbo, air pipes, radiator with fan grille."""
    z = (FLAT_Z0 + FLAT_Z1) / 2 + 0.2
    y0 = DECK_Y
    pieces = [
        box((6.2, 0.4, 2.0), (x, y0 + 0.2, z), BLACK),                       # skid
        box((1.5, 2.0, 1.9), (x - 2.25, y0 + 1.4, z), GENSET_YELLOW),        # alternator
        box((0.06, 1.2, 1.0), (x - 3.02, y0 + 1.5, z), GENSET_YELLOW_DARK),  # end panel
        box((0.9, 1.4, 1.5), (x - 1.15, y0 + 1.1, z), GENSET_YELLOW_DARK),   # flywheel housing
        box((3.2, 1.5, 1.5), (x + 0.9, y0 + 1.15, z), GENSET_YELLOW),        # engine block
        box((3.1, 0.35, 1.1), (x + 0.9, y0 + 2.05, z), GENSET_YELLOW_DARK),  # head
        cylinder(0.45, 0.5, (x - 0.5, y0 + 2.2, z + 0.4), GENSET_YELLOW, axis="z"),  # turbo
        cylinder(0.14, 3.0, (x + 0.9, y0 + 2.35, z + 0.45), GENSET_YELLOW, axis="x"),  # air pipe
        cylinder(0.14, 3.0, (x + 0.9, y0 + 2.35, z - 0.45), GENSET_YELLOW, axis="x"),
        # radiator: black frame + round fan guard
        box((0.5, 2.6, 2.2), (x + 2.85, y0 + 1.7, z), BLACK),
        cylinder(0.85, 0.06, (x + 3.12, y0 + 1.7, z), DARK_STEEL, axis="x", sections=24),
        cylinder(0.12, 0.08, (x + 3.15, y0 + 1.7, z), STEEL, axis="x"),
        # black coolant hoses to the radiator
        tube([(x + 1.8, y0 + 2.3, z + 0.6), (x + 2.3, y0 + 2.8, z + 0.6), (x + 2.75, y0 + 2.8, z + 0.6)],
             0.09, BLACK, sections=8),
        tube([(x + 1.8, y0 + 2.3, z - 0.6), (x + 2.3, y0 + 2.8, z - 0.6), (x + 2.75, y0 + 2.8, z - 0.6)],
             0.09, BLACK, sections=8),
    ]
    for i in range(6):  # individual cylinder heads with rocker covers
        hx = x - 0.25 + i * 0.5
        pieces.append(box((0.44, 0.2, 0.9), (hx, y0 + 2.32, z), GENSET_YELLOW))
        pieces.append(box((0.36, 0.08, 0.7), (hx, y0 + 2.46, z), GENSET_YELLOW_DARK))
        pieces.append(cylinder(0.04, 0.1, (hx, y0 + 2.52, z), DARK_STEEL, sections=6))
        # intake bends from the air pipes into each head
        pieces.append(tube([(hx, y0 + 2.35, z + 0.45), (hx, y0 + 2.55, z + 0.3), (hx, y0 + 2.45, z + 0.12)],
                           0.06, GENSET_YELLOW, sections=8))
    # turbocharger snail shell + black exhaust elbow and stack to the deckhead
    pieces.append(ring(0.32, 0.14, (x - 0.5, y0 + 2.2, z - 0.35), GENSET_YELLOW_DARK, axis="z", sections=18))
    pieces.append(tube([(x - 0.5, y0 + 2.5, z - 0.4), (x - 0.5, y0 + 3.1, z - 0.4), (x - 0.5, y0 + 3.4, z - 0.9),
                        (x - 0.5, 9.4, z - 1.6)], 0.2, BLACK, sections=12))
    pieces.append(ring(0.24, 0.05, (x - 0.5, y0 + 3.05, z - 0.4), DARK_STEEL, axis="y", sections=14))
    # air filters
    for dz in (-0.55, 0.55):
        pieces.append(cylinder(0.25, 0.45, (x - 1.0, y0 + 2.75, z + dz), BLACK, axis="z", sections=16))
    # oil filters and dipstick on the side
    for k in range(3):
        pieces.append(cylinder(0.09, 0.32, (x + 0.2 + k * 0.3, y0 + 0.75, z + 0.82), BLACK, sections=10))
    # alternator: cooling slots, terminal box, lifting eyes
    for k in range(5):
        pieces.append(box((0.08, 0.9, 0.02), (x - 2.6 + k * 0.18, y0 + 1.4, z + 0.96), GENSET_YELLOW_DARK))
    pieces.append(box((0.7, 0.5, 0.35), (x - 2.25, y0 + 2.65, z), GENSET_YELLOW))
    pieces.append(ring(0.08, 0.02, (x - 2.25, y0 + 3.0, z), DARK_STEEL, axis="x", sections=10))
    # radiator: fan guard rings and spokes
    for r in (0.35, 0.6):
        pieces.append(ring(r, 0.02, (x + 3.13, y0 + 1.7, z), STEEL, axis="x", sections=24))
    for a in np.linspace(0, np.pi, 4, endpoint=False):
        d = np.array((np.cos(a), np.sin(a))) * 0.84
        pieces.append(tube([(x + 3.14, y0 + 1.7 - d[1], z - d[0]), (x + 3.14, y0 + 1.7 + d[1], z + d[0])],
                           0.015, STEEL, sections=4))
    # anti-vibration mounts under the skid
    for mx in (-2.6, -0.9, 0.9, 2.6):
        for dz in (-0.85, 0.85):
            pieces.append(cylinder(0.12, 0.12, (x + mx, y0 + 0.05, z + dz), BLACK, sections=10))
    # local control panel on a stand beside the set
    pieces.append(box((0.08, 1.2, 0.08), (x - 3.4, y0 + 0.6, z + 0.9), DARK_STEEL))
    pieces.append(box((0.6, 0.7, 0.25), (x - 3.4, y0 + 1.5, z + 0.9), SWITCH_GREY))
    pieces.append(box((0.4, 0.25, 0.02), (x - 3.4, y0 + 1.6, z + 1.03), BLACK))
    pieces.append(box((0.08, 0.08, 0.02), (x - 3.55, y0 + 1.3, z + 1.03), LAMP_GREEN))
    return merge(pieces)


def shaft_line():
    """Propeller shaft from the engine aft end through the bulkhead, with
    flywheel and intermediate bearings."""
    y = 2.0
    pieces = [cylinder(0.32, 16.5 - ME_X1, ((ME_X1 + 16.5) / 2, y, 0), SILVER, axis="x")]
    pieces.append(cylinder(1.1, 0.4, (ME_X1 + 0.3, y, 0), DARK_STEEL, axis="x", sections=28))
    for bx in (10.5, 13.5):
        pieces.append(box((0.9, y, 1.2), (bx, y / 2, 0), DARK_STEEL))
        pieces.append(cylinder(0.5, 0.7, (bx, y, 0), DARK_STEEL, axis="x"))
    return merge(pieces)


def main_switchboard():
    """Row of electrical cabinets against the fore bulkhead, lamps and meters
    on the front."""
    x = -16.4
    pieces = [box((0.8, 2.3, 6.0), (x, 1.15, 2.5), SWITCH_GREY),
              box((0.9, 0.12, 6.1), (x, 2.35, 2.5), DARK_STEEL)]
    lamps = (LAMP_GREEN, LAMP_AMBER, LAMP_RED)
    for i in range(6):
        z = 0.0 + i * 1.0
        pieces.append(box((0.05, 2.2, 0.04), (x + 0.42, 1.15, z - 0.5), DARK_STEEL))
        pieces.append(box((0.05, 0.16, 0.16), (x + 0.42, 1.95, z), lamps[i % 3]))
        pieces.append(box((0.05, 0.36, 0.5), (x + 0.42, 1.45, z), BLACK))
    return merge(pieces)


def pump(x, z, color):
    """Horizontal centrifugal pump set on a dark plinth: finned motor,
    coupling, volute casing and a silver discharge bend."""
    y = 0.95
    pieces = [
        box((3.6, 0.3, 1.5), (x, 0.15, z), PLINTH_DARK),
        box((3.4, 0.18, 1.2), (x, 0.39, z), BLACK),
        cylinder(0.55, 1.7, (x - 0.7, y, z), color, axis="x", sections=24),      # motor
        cylinder(0.4, 0.2, (x - 1.65, y, z), color, axis="x", sections=20),      # fan cover
        box((0.4, 0.5, 0.9), (x - 0.7, 0.6, z), color),                          # motor feet
        cylinder(0.14, 0.4, (x + 0.35, y, z), SILVER, axis="x"),                 # coupling
        cylinder(0.62, 0.55, (x + 0.95, y, z), color, axis="x", sections=24),   # volute
        cylinder(0.3, 0.4, (x + 1.45, y, z), color, axis="x"),                   # suction
        box((0.5, 0.45, 0.7), (x + 0.95, 0.6, z), color),                        # pump feet
        # discharge: up out of the volute, then bend away
        tube([(x + 0.95, y + 0.55, z), (x + 0.95, y + 1.25, z), (x + 1.3, y + 1.6, z - 0.3),
              (x + 1.9, y + 1.6, z - 0.6)], 0.2, SILVER),
    ]
    for i in range(11):  # cooling fins on the motor
        pieces.append(cylinder(0.63, 0.05, (x - 1.4 + i * 0.14, y, z), color, axis="x", sections=24))
    # motor terminal box and lifting eye
    pieces.append(box((0.4, 0.3, 0.35), (x - 0.7, y + 0.68, z), color))
    pieces.append(cylinder(0.05, 0.3, (x - 0.7, y + 0.68, z + 0.3), DARK_STEEL, axis="z", sections=6))
    pieces.append(ring(0.07, 0.02, (x - 1.1, y + 0.62, z), DARK_STEEL, axis="z", sections=10))
    # volute flange bolts, suction flange and pipe down through the deck
    pieces.extend(bolt_circle(0.5, 10, (x + 1.23, y, z), DARK_STEEL, axis="x"))
    pieces.append(ring(0.33, 0.06, (x + 1.66, y, z), STEEL, axis="x", sections=18))
    pieces.append(tube([(x + 1.66, y, z), (x + 2.1, y, z), (x + 2.2, 0.3, z), (x + 2.2, -0.2, z)], 0.26, SILVER))
    # discharge valve handwheel and pressure gauge
    pieces.extend(handwheel((x + 0.95, y + 1.5, z), FIRE_RED if color != FIRE_RED else DARK_STEEL, axis="y"))
    pieces.append(cylinder(0.03, 0.3, (x + 0.95, y + 1.35, z), DARK_STEEL, sections=6))
    pieces.append(cylinder(0.09, 0.04, (x + 1.15, y + 1.0, z + 0.25), GAUGE_WHITE, axis="z", sections=14))
    return merge(pieces)


def air_compressor(x, z):
    """Compressor unit with an upright air receiver."""
    return merge(
        box((2.0, 0.3, 1.4), (x, 0.15, z), PLINTH_DARK),
        box((1.4, 1.2, 1.0), (x - 0.2, 0.9, z), AIR_TEAL),
        cylinder(0.32, 0.7, (x + 0.75, 0.95, z), AIR_TEAL, axis="x"),
        cylinder(0.26, 0.5, (x - 0.2, 1.75, z), SILVER),
        cylinder(0.5, 2.2, (x - 0.2, 1.4, z - 1.3), AIR_TEAL, sections=24),   # receiver
        sphere(0.5, (x - 0.2, 2.5, z - 1.3), AIR_TEAL),
        tube([(x - 0.2, 2.0, z), (x - 0.2, 2.2, z - 0.4), (x - 0.2, 2.2, z - 0.8)], 0.08, SILVER),
    )


def boiler():
    """Auxiliary boiler: tall drum, cap, flue and burner."""
    x, z = 14.4, -3.6
    return merge(
        box((3.0, 0.4, 3.0), (x, 0.2, z), PLINTH_DARK),
        cylinder(1.3, 5.2, (x, 3.0, z), BOILER_SILVER, sections=28),
        cylinder(1.4, 0.3, (x, 5.75, z), STEEL, sections=28),
        cylinder(0.4, 3.0, (x, 7.3, z), DARK_STEEL),
        box((0.9, 0.9, 0.6), (x, 1.6, z + 1.5), FIRE_RED),         # burner
        cylinder(0.2, 0.5, (x, 1.6, z + 1.95), DARK_STEEL, axis="z"),
    )


# ---------------------------------------------------------------- room
def room():
    """Non-selectable surroundings."""
    x0, x1, z0, z1 = PIT
    # Deck plating with yellow safety lines; the engine pit is dark.
    floor = [
        box((34.0, 0.2, 21.0), (0, -0.1, -1.5), DECK_GREEN),
        box((x1 - x0, 0.02, z1 - z0), ((x0 + x1) / 2, 0.01, 0), PIT_DARK),
    ]
    for zz in (z0 - 0.35, z1 + 0.35):
        floor.append(box((x1 - x0 + 0.7, 0.02, 0.15), ((x0 + x1) / 2, 0.012, zz), SAFETY_YELLOW))
    for xx in (x0 - 0.35, x1 + 0.35):
        floor.append(box((0.15, 0.02, z1 - z0 + 0.7), (xx, 0.012, 0), SAFETY_YELLOW))
    # walkway lines in front of the pumps and a darker walkway band
    floor.append(box((30.0, 0.02, 0.15), (0, 0.012, 7.4), SAFETY_YELLOW))
    floor.append(box((30.0, 0.02, 0.15), (0, 0.012, 4.0), SAFETY_YELLOW))
    floor.append(box((30.0, 0.015, 1.4), (0, 0.008, 8.2), DECK_GREEN_DARK))
    # dark plinth mats under the pumps
    for px in (-3.0, 2.5, 8.0):
        floor.append(box((4.2, 0.02, 2.4), (px, 0.01, 5.6), BLACK))

    # Bulkheads: white with frames (columns) and a horizontal stringer.
    walls = [
        box((34.0, 10.0, 0.2), (0, 5.0, -11.9), WALL),
        box((0.2, 10.0, 21.0), (-17.0, 5.0, -1.5), WALL),
        box((0.2, 10.0, 21.0), (17.0, 5.0, -1.5), WALL),
        box((34.0, 0.3, 0.5), (0, 6.6, -11.6), FRAME_WHITE),
    ]
    for wx in np.arange(-15.0, 16.0, 3.0):
        walls.append(box((0.45, 10.0, 0.6), (wx, 5.0, -11.5), FRAME_WHITE))
    for wz in np.arange(-9.0, 9.0, 3.0):
        walls.append(box((0.6, 10.0, 0.45), (-16.6, 5.0, wz), FRAME_WHITE))
        walls.append(box((0.6, 10.0, 0.45), (16.6, 5.0, wz), FRAME_WHITE))

    # Raised flat for the generator sets, on columns, with yellow railing.
    platform = [
        box((26.0, 0.25, FLAT_Z1 - FLAT_Z0), (-2.5, DECK_Y - 0.125, (FLAT_Z0 + FLAT_Z1) / 2), DECK_GREEN),
        box((26.0, 0.05, 0.15), (-2.5, DECK_Y + 0.01, FLAT_Z1 + 0.25), SAFETY_YELLOW),
        box((26.0, 0.5, 0.2), (-2.5, DECK_Y - 0.45, FLAT_Z1), DARK_STEEL),   # edge girder
        railing((-15.5, DECK_Y, FLAT_Z1 + 0.1), (10.5, DECK_Y, FLAT_Z1 + 0.1), SAFETY_YELLOW),
        railing((10.5, DECK_Y, FLAT_Z1 + 0.1), (10.5, DECK_Y, FLAT_Z0), SAFETY_YELLOW),
    ]
    for cx in np.arange(-14.0, 11.0, 4.0):
        platform.append(box((0.35, DECK_Y - 0.25, 0.35), (cx, (DECK_Y - 0.25) / 2, FLAT_Z1 + 0.2), FRAME_WHITE))

    # White guard rails around the engine pit (open at the shaft end).
    rails = [
        railing((x0 - 0.6, 0, z0 - 0.6), (x1 + 0.6, 0, z0 - 0.6), FRAME_WHITE, post_every=2.0),
        railing((x0 - 0.6, 0, z1 + 0.6), (x1 + 0.6, 0, z1 + 0.6), FRAME_WHITE, post_every=2.0),
        railing((x0 - 0.6, 0, z0 - 0.6), (x0 - 0.6, 0, z1 + 0.6), FRAME_WHITE, post_every=2.0),
    ]

    # Pipe runs: overhead along the back bulkhead, a big blue line sweeping
    # overhead, and red / yellow lines curving along the deck at the front.
    pipes = [
        cylinder(0.16, 33.0, (0, 8.6, -11.3), PIPE_YELLOW, axis="x"),
        cylinder(0.16, 33.0, (0, 8.1, -11.3), PIPE_RED, axis="x"),
        cylinder(0.2, 33.0, (0, 7.5, -11.3), PIPE_BLUE, axis="x"),
        tube([(-16.8, 8.8, -6.0)] + arc((-8.0, 0, -6.0), 8.8, 180, 90, plane="xz", n=10, y=8.8)
             + [(4.0, 8.8, 2.8), (14.0, 8.8, 2.8), (16.8, 8.8, 2.8)], 0.32, PIPE_BLUE),
    ]
    for dz, color, r in ((9.0, PIPE_RED, 0.2), (9.5, PIPE_YELLOW, 0.17)):
        path = ([(-16.8, 0.35, -2.0)]
                + arc((-12.0, 0, -2.0 + 4.8), 4.8, 180, 90, plane="xz", n=8, y=0.35)[1:]
                + [(-12.0, 0.35, dz - 0.2)])
        path = [(px, py, pz if pz < dz - 0.2 else dz - 0.2) for (px, py, pz) in path]
        path += [(15.0, 0.35, dz - 0.2), (16.8, 0.35, dz - 0.2)]
        pipes.append(tube(path, r, color))

    # Checker-plate pattern on the deck (outside the pit).
    for gx in np.arange(-16.0, 17.0, 1.0):
        if x0 - 0.5 < gx < x1 + 0.5:
            for zs, ze in ((-11.8, z0 - 0.5), (z1 + 0.5, 9.0)):
                floor.append(box((0.03, 0.01, ze - zs), (gx, 0.004, (zs + ze) / 2), CHECKER))
        else:
            floor.append(box((0.03, 0.01, 20.8), (gx, 0.004, -1.5), CHECKER))
    for gz in np.arange(-11.0, 9.0, 1.0):
        if z0 - 0.5 < gz < z1 + 0.5:
            for xs, xe in ((-16.8, x0 - 0.5), (x1 + 0.5, 16.8)):
                floor.append(box((xe - xs, 0.01, 0.03), ((xs + xe) / 2, 0.004, gz), CHECKER))
        else:
            floor.append(box((33.6, 0.01, 0.03), (0, 0.004, gz), CHECKER))
    # Platform underside framing.
    for cz in (FLAT_Z0 + 0.6, (FLAT_Z0 + FLAT_Z1) / 2):
        platform.append(box((26.0, 0.3, 0.2), (-2.5, DECK_Y - 0.4, cz), DARK_STEEL))

    # Stairs from the deck up to the generator flat (aft end).
    steps = 11
    sx0, sx1, sz0, sz1 = 14.0, 10.6, -8.4, -7.2
    stairs = []
    for k in range(steps):
        t = (k + 1) / steps
        stairs.append(box((0.32, 0.05, sz1 - sz0), (sx0 - (sx0 - sx1) * t, DECK_Y * t, (sz0 + sz1) / 2), GRATING))
    for zz in (sz0, sz1):
        stairs.append(tube([(sx0 + 0.2, 0.0, zz), (sx1, DECK_Y, zz)], 0.06, SAFETY_YELLOW, sections=8))
        stairs.append(tube([(sx0 + 0.2, 1.0, zz), (sx1, DECK_Y + 1.0, zz), (sx1 - 0.3, DECK_Y + 1.0, zz)],
                           0.045, SAFETY_YELLOW, sections=8))
        for k in (2, 6, 10):
            t = k / steps
            px = sx0 - (sx0 - sx1) * t
            stairs.append(tube([(px, DECK_Y * t, zz), (px, DECK_Y * t + 1.0, zz)], 0.04, SAFETY_YELLOW, sections=6))
    platform.extend(stairs)

    # Overhead cable trays with hangers, wall lamps, fire extinguishers.
    fittings = []
    for tz in (-10.6,):
        fittings.append(box((30.0, 0.08, 0.6), (0, 9.3, tz), TRAY_GREY))
        fittings.append(box((30.0, 0.15, 0.04), (0, 9.38, tz + 0.3), TRAY_GREY))
        fittings.append(box((30.0, 0.15, 0.04), (0, 9.38, tz - 0.3), TRAY_GREY))
        for hx in np.arange(-14.0, 15.0, 3.0):
            fittings.append(box((0.05, 0.7, 0.05), (hx, 9.65, tz), DARK_STEEL))
        for k in range(6):  # cable bundles
            fittings.append(cylinder(0.035, 30.0, (0, 9.38, tz - 0.22 + k * 0.09),
                                     (BLACK, PIPE_RED, BLACK, PIPE_BLUE, BLACK, DARK_STEEL)[k], axis="x", sections=6))
    for wx in np.arange(-13.5, 15.0, 6.0):
        fittings.append(box((0.9, 0.18, 0.3), (wx, 8.0, -11.65), LAMP_WHITE))
        fittings.append(box((0.95, 0.06, 0.34), (wx, 8.1, -11.65), DARK_STEEL))
    for ex, ez in ((-16.75, -6.0), (-16.75, 6.5), (16.75, 5.0), (-6.0, -11.7), (8.0, -11.7)):
        on_side = abs(ex) > 16
        dz = 0.0 if on_side else 0.2
        dx = (0.2 if ex < 0 else -0.2) if on_side else 0.0
        fittings.append(cylinder(0.14, 0.6, (ex + dx, 1.0, ez + dz), FIRE_RED, sections=12))
        fittings.append(sphere(0.14, (ex + dx, 1.3, ez + dz), FIRE_RED))
        fittings.append(cylinder(0.04, 0.15, (ex + dx, 1.48, ez + dz), BLACK, sections=6))
        fittings.append(box((0.5, 0.5, 0.05) if not on_side else (0.05, 0.5, 0.5),
                            (ex, 1.6, ez), FIRE_RED))  # sign plate

    # Valves and brackets on the back-wall pipe runs.
    for vx in np.arange(-12.0, 14.0, 5.0):
        for py, col in ((8.6, PIPE_YELLOW), (8.1, PIPE_RED), (7.5, PIPE_BLUE)):
            pipes.append(cylinder(0.24, 0.3, (vx, py, -11.3), col, axis="x", sections=14))
            pipes.append(cylinder(0.03, 0.35, (vx, py, -11.0), DARK_STEEL, axis="z", sections=6))
            pipes.extend(handwheel((vx, py, -10.8), FIRE_RED if col != FIRE_RED else DARK_STEEL, axis="z", r=0.18))
        for bx in (vx - 2.5,):
            pipes.append(box((0.1, 1.5, 0.12), (bx, 8.05, -11.45), DARK_STEEL))

    return {
        "Room_Fittings": merge(fittings),
        "Room_Galleries": engine_galleries(),
        "Room_Floor": merge(floor),
        "Room_Walls": merge(walls),
        "Room_Platform": merge(platform),
        "Room_Rails": merge(rails),
        "Room_Pipes": merge(pipes),
    }


# ---------------------------------------------------------------- build
PARTS = {
    "EngineRoom_MainEngine": main_engine(),
    "EngineRoom_AuxEngine1": genset(-11.0),
    "EngineRoom_AuxEngine2": genset(-3.5),
    "EngineRoom_AuxEngine3": genset(4.0),
    "EngineRoom_ShaftLine": shaft_line(),
    "EngineRoom_MainSwitchboard": main_switchboard(),
    "EngineRoom_BallastPump": pump(-3.0, 5.6, BALLAST_GREEN),
    "EngineRoom_FirePump": pump(2.5, 5.6, FIRE_RED),
    "EngineRoom_CoolingPump": pump(8.0, 5.6, COOLING_BLUE),
    "EngineRoom_AirCompressor1": air_compressor(-12.5, 6.2),
    "EngineRoom_AirCompressor2": air_compressor(-8.8, 6.2),
    "EngineRoom_Boiler": boiler(),
}


def build() -> trimesh.Scene:
    scene = trimesh.Scene()
    for name, mesh in {**room(), **PARTS}.items():
        scene.add_geometry(mesh, node_name=name, geom_name=name)
    return scene


if __name__ == "__main__":
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    scene = build()
    # Normals are required for lighting in the 3D viewer (otherwise black).
    OUTPUT.write_bytes(scene.export(file_type="glb", include_normals=True))
    tris = sum(len(g.faces) for g in scene.geometry.values())
    print(f"Wrote {OUTPUT} ({OUTPUT.stat().st_size / 1024:.0f} KB, "
          f"{len(PARTS)} parts, {tris} triangles)")
