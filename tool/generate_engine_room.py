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
        # crankcase door on the front face
        pieces.append(box((1.1, 1.3, 0.08), (x, 2.6, 1.93), ENGINE_BLUE_DARK))
        # cylinder cover + top
        pieces.append(cylinder(0.62, 0.7, (x, 5.95, 0.3), ENGINE_WHITE, sections=24))
        pieces.append(cylinder(0.42, 0.35, (x, 6.45, 0.3), STEEL, sections=20))
        pieces.append(cylinder(0.08, 0.5, (x + 0.35, 6.55, 0.75), DARK_STEEL))  # valve rod
        # exhaust bend from the cover over into the manifold
        bend = arc((x, 6.55, -0.8), 1.15, 0, 180, plane="yz", n=10)
        pieces.append(tube([(x, 6.3, 0.3)] + bend, 0.24, ENGINE_BLUE, sections=12))
        # thin starting-air / fuel pipe on the front
        pieces.append(tube([(x - 0.3, 4.2, 1.6), (x - 0.3, 5.5, 1.3), (x - 0.3, 6.0, 0.9)],
                           0.05, SILVER, sections=6))
    return merge(pieces)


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
    for i in range(6):  # rocker covers
        pieces.append(box((0.42, 0.18, 0.8), (x - 0.25 + i * 0.5, y0 + 2.3, z), GENSET_YELLOW))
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
    x, z = 13.4, -6.4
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

    return {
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
