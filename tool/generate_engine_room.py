"""
Generates assets/models/engine-room.glb for MarineInspect 3D.

The brief says the engine room is a separate 3D scene with 12 selectable
parts whose nodes are named EngineRoom_<Part>. The file was not supplied,
so it is built here from simple low-poly shapes (boxes and cylinders).

Rules this script follows:
  * one glTF node per machine, named exactly EngineRoom_<Part>
    (the app finds parts by this prefix)
  * each machine is ONE mesh (its shapes are merged) so tapping any piece
    of it selects the whole machine
  * colours are stored as vertex colours, so no texture files are needed
  * room geometry (floor, walls, pipes, walkway) uses the Room_ prefix and
    is NOT selectable
  * units are metres, Y is up, X runs along the ship (bow = +X)

Usage:
    pip install trimesh numpy
    python tool/generate_engine_room.py
"""

from pathlib import Path

import numpy as np
import trimesh

OUTPUT = Path(__file__).resolve().parent.parent / "assets" / "models" / "engine-room.glb"

# ---------------------------------------------------------------- colours
STEEL = (150, 158, 166)
DARK_STEEL = (88, 96, 104)
FLOOR = (70, 78, 86)
WALL = (196, 204, 212)
ENGINE_BLUE = (62, 104, 138)
AUX_YELLOW = (214, 166, 58)
GEN_GREY = (120, 128, 136)
SWITCH_GREY = (226, 230, 234)
BALLAST_GREEN = (58, 140, 92)
FIRE_RED = (196, 48, 48)
COOLING_BLUE = (48, 120, 200)
AIR_TEAL = (40, 150, 160)
BOILER_SILVER = (210, 214, 218)
TURBO_ORANGE = (220, 120, 40)
LAMP_GREEN = (40, 200, 90)
LAMP_RED = (220, 50, 50)
LAMP_AMBER = (240, 170, 30)
PIPE_YELLOW = (220, 190, 40)


# ---------------------------------------------------------------- shapes
def _paint(mesh: trimesh.Trimesh, color) -> trimesh.Trimesh:
    mesh.visual = trimesh.visual.ColorVisuals(
        mesh, vertex_colors=np.tile([*color, 255], (len(mesh.vertices), 1))
    )
    return mesh


def box(size, center, color):
    """Axis-aligned box. Vertices are unmerged so each face is flat-shaded."""
    m = trimesh.creation.box(extents=size)
    m.unmerge_vertices()
    m.apply_translation(center)
    return _paint(m, color)


def cylinder(radius, length, center, color, axis="y", sections=24):
    """Cylinder along the given axis ('x', 'y' or 'z')."""
    m = trimesh.creation.cylinder(radius=radius, height=length, sections=sections)
    if axis == "x":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0]))
    elif axis == "y":
        m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
    m.apply_translation(center)
    return _paint(m, color)


def merge(*parts) -> trimesh.Trimesh:
    return trimesh.util.concatenate(list(parts))


# ---------------------------------------------------------------- machines
def main_engine():
    """Two-stroke main engine: long block, 6 cylinder covers, turbocharger."""
    x0, length = -9.0, 10.0
    pieces = [
        box((length, 0.8, 4.0), (x0 + length / 2, 0.4, 0), DARK_STEEL),   # bedplate
        box((length, 3.0, 3.2), (x0 + length / 2, 2.3, 0), ENGINE_BLUE),  # crankcase / frame
        box((length, 1.0, 2.4), (x0 + length / 2, 4.3, 0), ENGINE_BLUE),  # cylinder block
    ]
    for i in range(6):  # cylinder covers
        cx = x0 + 0.9 + i * 1.65
        pieces.append(box((1.3, 0.6, 1.9), (cx, 5.1, 0), STEEL))
        pieces.append(cylinder(0.18, 0.6, (cx, 5.7, 0.5), DARK_STEEL))  # valve housing
    # turbocharger at the fore end + exhaust trunk going up
    pieces.append(cylinder(0.9, 1.8, (x0 - 0.2, 4.6, 1.6), TURBO_ORANGE, axis="x"))
    pieces.append(cylinder(0.45, 3.5, (x0 - 0.2, 7.1, 1.6), STEEL))
    return merge(*pieces)


def aux_engine(x):
    """Diesel generator set: engine block + alternator on a skid."""
    z = 5.6
    return merge(
        box((4.2, 0.4, 1.8), (x, 0.2, z), DARK_STEEL),          # skid
        box((2.4, 1.7, 1.5), (x - 0.7, 1.25, z), AUX_YELLOW),   # engine
        box((2.0, 0.4, 1.1), (x - 0.7, 2.3, z), AUX_YELLOW),    # rocker covers
        cylinder(0.7, 1.4, (x + 1.2, 1.1, z), GEN_GREY, axis="x"),  # alternator
        cylinder(0.12, 1.6, (x - 1.4, 3.0, z), STEEL),          # exhaust
    )


def shaft_line():
    """Propeller shaft from the engine aft end to the stern, with bearings."""
    pieces = [cylinder(0.3, 13.0, (7.5, 1.6, 0), STEEL, axis="x")]
    pieces.append(cylinder(0.9, 0.35, (1.2, 1.6, 0), DARK_STEEL, axis="x"))  # flange / flywheel
    for bx in (4.5, 8.5, 12.5):  # intermediate bearings
        pieces.append(box((0.8, 1.3, 1.0), (bx, 0.65, 0), DARK_STEEL))
    return merge(*pieces)


def main_switchboard():
    """Row of electrical cabinets against the back wall with indicator lamps."""
    pieces = [box((7.0, 2.3, 0.7), (-9.0, 1.15, -7.4), SWITCH_GREY)]
    lamp_colors = (LAMP_GREEN, LAMP_AMBER, LAMP_RED)
    for i in range(7):  # cabinet seams + lamps
        cx = -12.0 + i * 1.0
        pieces.append(box((0.04, 2.2, 0.05), (cx - 0.5, 1.15, -7.03), GEN_GREY))
        pieces.append(box((0.18, 0.18, 0.05), (cx, 1.9, -7.03), lamp_colors[i % 3]))
        pieces.append(box((0.5, 0.35, 0.05), (cx, 1.4, -7.03), DARK_STEEL))  # meter
    return merge(*pieces)


def pump(x, z, color):
    """Vertical centrifugal pump: base, pump casing, motor on top."""
    return merge(
        box((1.4, 0.3, 1.4), (x, 0.15, z), DARK_STEEL),
        cylinder(0.45, 0.9, (x, 0.75, z), color),
        cylinder(0.35, 1.2, (x, 1.8, z), color),
        cylinder(0.12, 1.2, (x + 0.6, 0.75, z), STEEL, axis="x"),  # outlet pipe
    )


def air_compressor(x, z):
    """Compressor unit with an upright air receiver tank behind it."""
    return merge(
        box((1.6, 0.3, 1.2), (x, 0.15, z), DARK_STEEL),
        box((1.2, 1.2, 0.9), (x, 0.9, z), AIR_TEAL),
        cylinder(0.25, 0.5, (x, 1.75, z), STEEL),
        cylinder(0.45, 1.9, (x, 0.95, z - 1.25), AIR_TEAL),  # receiver tank
        cylinder(0.08, 0.9, (x, 1.3, z - 0.6), STEEL, axis="z"),  # air pipe
    )


def boiler():
    """Auxiliary boiler: tall drum with a top cap and flue."""
    x, z = 11.5, -4.5
    return merge(
        box((2.8, 0.4, 2.8), (x, 0.2, z), DARK_STEEL),
        cylinder(1.2, 5.0, (x, 2.9, z), BOILER_SILVER),
        cylinder(1.3, 0.3, (x, 5.55, z), STEEL),
        cylinder(0.35, 2.0, (x, 6.7, z), DARK_STEEL),  # flue
        box((0.6, 0.6, 0.2), (x, 1.6, z + 1.25), DARK_STEEL),  # burner door
    )


# ---------------------------------------------------------------- room
def room():
    """Non-selectable surroundings: floor, back/side walls, walkway, pipes."""
    floor = merge(
        box((32.0, 0.2, 18.0), (0, -0.1, 0), FLOOR),
        box((30.0, 0.05, 1.2), (0, 0.02, 3.4), STEEL),  # walkway plates
    )
    walls = merge(
        box((32.0, 9.0, 0.2), (0, 4.5, -9.0), WALL),   # back wall
        box((0.2, 9.0, 18.0), (-16.0, 4.5, 0), WALL),  # fore bulkhead
        box((0.2, 9.0, 18.0), (16.0, 4.5, 0), WALL),   # aft bulkhead
    )
    pipes = merge(
        cylinder(0.15, 31.0, (0, 7.6, -8.6), PIPE_YELLOW, axis="x"),   # fuel
        cylinder(0.15, 31.0, (0, 7.1, -8.6), FIRE_RED, axis="x"),      # fire main
        cylinder(0.18, 31.0, (0, 6.5, -8.6), COOLING_BLUE, axis="x"),  # cooling water
        cylinder(0.18, 31.0, (0, 5.9, -8.6), BALLAST_GREEN, axis="x"), # ballast / sea water
    )
    return {"Room_Floor": floor, "Room_Walls": walls, "Room_Pipes": pipes}


# ---------------------------------------------------------------- build
PARTS = {
    "EngineRoom_MainEngine": main_engine(),
    "EngineRoom_AuxEngine1": aux_engine(-11.0),
    "EngineRoom_AuxEngine2": aux_engine(-6.0),
    "EngineRoom_AuxEngine3": aux_engine(-1.0),
    "EngineRoom_ShaftLine": shaft_line(),
    "EngineRoom_MainSwitchboard": main_switchboard(),
    "EngineRoom_BallastPump": pump(7.4, 5.6, BALLAST_GREEN),
    "EngineRoom_FirePump": pump(9.9, 5.6, FIRE_RED),
    "EngineRoom_CoolingPump": pump(12.4, 5.6, COOLING_BLUE),
    # Front row between the generators and the pumps, visible from the front.
    "EngineRoom_AirCompressor1": air_compressor(2.6, 5.9),
    "EngineRoom_AirCompressor2": air_compressor(4.8, 5.9),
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
