"""
Generates assets/data/parts.json for MarineInspect 3D from container-ship.glb.

Brief requirements this file serves:
  4. Info sheet: friendly name, category, parent assembly, >= 3 checklist
     items. Map raw node names (Mashine02, Help017) to friendly names in an
     external JSON file with prefix rules.
  5. Group selection: tapping a crane bolt selects the whole crane; tapping a
     container door selects its container.

parts.json has four sections:
  checklists  reusable checklist sets, referenced by key
  rules       prefix rules: the LONGEST prefix matching a node name wins.
              "{n}" in a name is replaced by the node's trailing number
              (Help017 -> 17). Hand-written below.
  overrides   per-node values that beat the rule (singletons like Mashine02,
              and port/starboard sides). Partly computed from positions.
  groups      selection groups (crane, container + doors + locks, ...).
              Tapping any member selects the whole group. COMPUTED here,
              because the model has no hierarchy: all 496 meshes sit flat
              under one root, so groups must come from positions.

Coordinates in the model: X = along the ship (bow is +X, the propeller and
accommodation are at -X), Y = up, Z = across. Port/starboard assume the
standard right-handed glTF frame: facing the bow, +Z is starboard.

Usage:
    python tool/generate_parts.py
"""

import json
import re
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GLB = ROOT / "assets" / "models" / "container-ship.glb"
ENGINE_GLB = ROOT / "assets" / "models" / "engine-room.glb"
OUTPUT = ROOT / "assets" / "data" / "parts.json"

# ------------------------------------------------------------------ checklists
CHECKLISTS = {
    "container": [
        "Doors open, close and seal correctly",
        "Locking bars and cam keepers secure",
        "No dents, holes or structural damage",
        "Corner castings intact, lashing points secure",
        "CSC safety approval plate present and valid",
    ],
    "crane": [
        "Wire ropes free of broken wires and kinks",
        "Hook, safety latch and swivel in good condition",
        "Limit switches and emergency stop working",
        "Boom and tower structure free of cracks and corrosion",
        "Operator cabin glass, wipers and controls OK",
        "Load test certificate in date",
    ],
    "anchor_chain": [
        "Links free of excessive wear, cracks or deformation",
        "Studs secure in stud-link chain",
        "Shackles and swivel in good condition",
        "Chain stopper holding correctly",
    ],
    "windlass": [
        "Brake band and lining condition",
        "Gypsy wheel and clutch engage smoothly",
        "Hydraulic or electric drive free of leaks",
        "Foundation bolts tight, no corrosion",
    ],
    "anchor": [
        "Flukes and shank free of cracks or bending",
        "Anchor stows correctly in the hawse pipe",
        "Anchor shackle and pin secure",
    ],
    "mooring": [
        "Mooring winch brake holds under load",
        "Chain and fittings free of wear or corrosion",
        "Hooks and fairleads smooth, no sharp edges",
        "Foundation welds intact",
    ],
    "lifeboat": [
        "Hull and canopy free of damage",
        "Davit, falls and release hook operational",
        "Engine starts and runs",
        "Equipment and rations complete and in date",
        "Securing gripes and launching instructions in place",
    ],
    "walkway": [
        "Non-slip surface intact",
        "Guard rails and stanchions secure",
        "Lighting working",
        "Clear of obstructions and trip hazards",
    ],
    "fitting": [
        "Securely fastened, no loose bolts",
        "Coating intact, no corrosion",
        "No cracks or deformation",
    ],
    "hull": [
        "Shell plating free of dents and cracks",
        "Coating and anti-fouling condition",
        "Draft marks and load line clearly visible",
        "No leaks or signs of water ingress",
    ],
    "deck": [
        "Deck plating free of corrosion and buckling",
        "Drainage and scuppers clear",
        "Deck markings visible",
    ],
    "hatch": [
        "Hatch cover seals and gaskets intact",
        "Cleats and securing devices working",
        "Container base fittings and twist-lock sockets OK",
        "Weathertightness (hose test) satisfactory",
    ],
    "superstructure": [
        "External doors weathertight",
        "Windows and portholes intact",
        "Fire doors and escape routes clear",
        "Navigation lights and antennas secure",
    ],
    "handrail": [
        "Rails continuous, no missing sections",
        "Stanchions firmly welded",
        "No sharp edges or corrosion",
    ],
    "propeller": [
        "Blades free of cracks, bends and cavitation damage",
        "Propeller nut and locking device secure",
        "Stern tube seal free of oil leaks",
        "Shaft rotates freely, no abnormal vibration",
    ],
    # ------------------------------------------------------------ engine room
    "engine_room": [
        "Space clean, lit and free of oil or water accumulation",
        "Emergency escape route and lighting unobstructed",
        "Fire detection and extinguishing equipment ready",
        "Pipes, valves and lagging free of leaks",
        "Bilge level normal and bilge pump operational",
    ],
    "main_engine": [
        "Crankcase, turbocharger and exhaust free of leaks",
        "Lubricating oil pressure and temperature normal",
        "Cooling water and sea-water systems leak-free",
        "Fuel injection and governor response normal",
        "Safety trips and alarms tested",
        "Foundation bolts and resilient mounts secure",
    ],
    "aux_engine": [
        "Lubricating oil and coolant levels normal",
        "No fuel, oil or water leaks",
        "Exhaust and turbocharger condition acceptable",
        "Start/stop and safety alarms tested",
        "Foundation mounts secure",
    ],
    "pump": [
        "Mechanical seal and gland free of leaks",
        "Suction and discharge valves and gauges OK",
        "Motor or engine coupling guard secure",
        "Auto-start and pressure switch tested",
        "Foundation bolts tight",
    ],
    "compressor": [
        "Oil level and separator condition normal",
        "Cooling and ventilation clear",
        "Safety valve and pressure gauge in date",
        "Unloader and auto-start working",
        "No air leaks at couplings",
    ],
    "boiler": [
        "Water level and gauge glass normal",
        "Burner flame and fuel supply stable",
        "Safety valve and pressure controls tested",
        "Insulation and casing intact",
        "Blow-down and feed-water systems OK",
    ],
    "switchboard": [
        "Breakers and indicators labelled and functional",
        "Busbars and connections free of overheating",
        "Earth-fault and insulation monitoring OK",
        "Panel doors, interlocks and covers secure",
        "Emergency generator changeover tested",
    ],
    "shaft": [
        "Shaft-line bearings free of overheating or vibration",
        "Stern tube seal and lubricator OK",
        "Coupling bolts and guards secure",
        "No abnormal noise or run-out",
        "Turning gear interlock working",
    ],
    "default": [
        "Visual condition acceptable",
        "Securely fastened",
        "No corrosion or damage",
    ],
}

# ------------------------------------------------------------------ prefix rules
CATEGORY_CONTAINERS = "Cargo Containers"
CATEGORY_CARGO_HANDLING = "Cargo Handling"
CATEGORY_MOORING = "Mooring & Anchoring"
CATEGORY_LSA = "Life-Saving Appliances"
CATEGORY_HULL = "Hull & Structure"
CATEGORY_FITTINGS = "Hull Fittings"
CATEGORY_ACCESS = "Access & Walkways"
CATEGORY_SUPERSTRUCTURE = "Superstructure"
CATEGORY_SAFETY = "Safety"
CATEGORY_PROPULSION = "Propulsion"
CATEGORY_ENGINE_ROOM = "Engine Room"

COLOURS = ["Red", "Blue", "Gray", "Green", "Yellow"]


def rule(prefix, name, category, assembly, checklist):
    return {
        "prefix": prefix,
        "name": name,
        "category": category,
        "assembly": assembly,
        "checklist": checklist,
    }


RULES = []
for colour in COLOURS:
    RULES += [
        rule(f"{colour}_Container", f"{colour} Container {{n}}",
             CATEGORY_CONTAINERS, "Cargo Area", "container"),
        rule(f"{colour}_Door", f"{colour} Container Door {{n}}",
             CATEGORY_CONTAINERS, "Container", "container"),
        rule(f"{colour}_Container_Locks", f"{colour} Container Lock Bars {{n}}",
             CATEGORY_CONTAINERS, "Container", "container"),
    ]
RULES += [
    rule("Tower_", "Crane Tower {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Upper_Crane_Part", "Crane Boom {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Upper_Metal_Parts", "Crane Boom Steelwork {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Crane_Car", "Crane Trolley {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Crane_Glass", "Crane Cabin Glass {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Crane_Levels", "Crane Platforms {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Crane_Hooks", "Crane Hook Block {n}", CATEGORY_CARGO_HANDLING, "Gantry Crane", "crane"),
    rule("Crane_Hook", "Mooring Hook {n}", CATEGORY_MOORING, "Mooring Station", "mooring"),
    rule("Chainsss", "Anchor Chain Link {n}", CATEGORY_MOORING, "Anchor Chain", "anchor_chain"),
    rule("chains", "Anchor Chain Link {n}", CATEGORY_MOORING, "Anchor Chain", "anchor_chain"),
    rule("Chain_", "Mooring Chain {n}", CATEGORY_MOORING, "Mooring Station", "mooring"),
    rule("Chains_", "Mooring Chain {n}", CATEGORY_MOORING, "Mooring Station", "mooring"),
    rule("Anchor_Winch", "Anchor Windlass {n}", CATEGORY_MOORING, "Forecastle", "windlass"),
    rule("Ship_Anchor", "Anchor {n}", CATEGORY_MOORING, "Forecastle", "anchor"),
    rule("Life_Boat_", "Lifeboat {n}", CATEGORY_LSA, "Boat Deck", "lifeboat"),
    rule("Corridor_", "Cross-deck Walkway {n}", CATEGORY_ACCESS, "Main Deck", "walkway"),
    rule("Help", "Hull Fitting {n}", CATEGORY_FITTINGS, "Hull", "fitting"),
    # Fallback for any engine-room node without an exact override below.
    rule("EngineRoom_", "Engine Room Equipment {n}", CATEGORY_ENGINE_ROOM,
         "Engine Room", "engine_room"),
]

# Singletons (no useful prefix): exact names.
FIXED_OVERRIDES = {
    "Mashine02": {"name": "Propeller", "category": CATEGORY_PROPULSION,
                  "assembly": "Stern · Shaft Line", "checklist": "propeller"},
    "Ship_Body": {"name": "Hull", "category": CATEGORY_HULL,
                  "assembly": "Ship Structure", "checklist": "hull"},
    "Board": {"name": "Main Deck", "category": CATEGORY_HULL,
              "assembly": "Ship Structure", "checklist": "deck"},
    "Container_Base": {"name": "Hatch Covers & Container Base", "category": CATEGORY_HULL,
                       "assembly": "Cargo Area", "checklist": "hatch"},
    "Ship_Building": {"name": "Accommodation Block", "category": CATEGORY_SUPERSTRUCTURE,
                      "assembly": "Aft Superstructure", "checklist": "superstructure"},
    "Ship_Handrail": {"name": "Deck Handrails", "category": CATEGORY_SAFETY,
                      "assembly": "Main Deck", "checklist": "handrail"},
    "Life_Boat_008": {"name": "Rescue Boat", "assembly": "Accommodation Block · Stern"},
    "Crane_Hook004": {"name": "Crane Hook Block 2", "category": CATEGORY_CARGO_HANDLING,
                      "assembly": "Gantry Crane", "checklist": "crane"},
}

# ---------------------------------------------------------------- engine room
# The engine room is a separate GLB scene. Its 12 selectable machines are named
# EngineRoom_<Part>; Room_* geometry (floor, walls, pipes) is not selectable.
ENGINE_ROOM_PARTS = {
    "EngineRoom_MainEngine": {
        "name": "Main Engine", "assembly": "Engine Room · Propulsion",
        "checklist": "main_engine",
    },
    "EngineRoom_AuxEngine1": {
        "name": "Auxiliary Engine 1", "assembly": "Engine Room · Power Generation",
        "checklist": "aux_engine",
    },
    "EngineRoom_AuxEngine2": {
        "name": "Auxiliary Engine 2", "assembly": "Engine Room · Power Generation",
        "checklist": "aux_engine",
    },
    "EngineRoom_AuxEngine3": {
        "name": "Auxiliary Engine 3", "assembly": "Engine Room · Power Generation",
        "checklist": "aux_engine",
    },
    "EngineRoom_ShaftLine": {
        "name": "Shaft Line", "assembly": "Engine Room · Propulsion",
        "checklist": "shaft",
    },
    "EngineRoom_MainSwitchboard": {
        "name": "Main Switchboard", "assembly": "Engine Room · Electrical",
        "checklist": "switchboard",
    },
    "EngineRoom_BallastPump": {
        "name": "Ballast Pump", "assembly": "Engine Room · Pump Room",
        "checklist": "pump",
    },
    "EngineRoom_FirePump": {
        "name": "Fire Pump", "assembly": "Engine Room · Pump Room",
        "checklist": "pump",
    },
    "EngineRoom_CoolingPump": {
        "name": "Cooling Water Pump", "assembly": "Engine Room · Pump Room",
        "checklist": "pump",
    },
    "EngineRoom_AirCompressor1": {
        "name": "Air Compressor 1", "assembly": "Engine Room · Compressed Air",
        "checklist": "compressor",
    },
    "EngineRoom_AirCompressor2": {
        "name": "Air Compressor 2", "assembly": "Engine Room · Compressed Air",
        "checklist": "compressor",
    },
    "EngineRoom_Boiler": {
        "name": "Auxiliary Boiler", "assembly": "Engine Room · Steam",
        "checklist": "boiler",
    },
}


def engine_room_overrides():
    """Exact overrides for the 12 selectable engine-room machines."""
    return {
        node: {
            "name": info["name"],
            "category": CATEGORY_ENGINE_ROOM,
            "assembly": info["assembly"],
            "checklist": info["checklist"],
        }
        for node, info in ENGINE_ROOM_PARTS.items()
    }


# ------------------------------------------------------------------ read GLB
def load_nodes(path):
    """Return {node_name: (min_xyz, max_xyz)} from the GLB's JSON chunk."""
    data = path.read_bytes()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    boxes = {}
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        lo, hi = [1e18] * 3, [-1e18] * 3
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            acc = gltf["accessors"][prim["attributes"]["POSITION"]]
            for i in range(3):
                lo[i] = min(lo[i], acc["min"][i])
                hi[i] = max(hi[i], acc["max"][i])
        boxes[node["name"]] = (lo, hi)
    return boxes


def center(box):
    return [(box[0][i] + box[1][i]) / 2 for i in range(3)]


def side(z):
    return "Starboard" if z > 0 else "Port"


# ------------------------------------------------------------------ groups
def cluster(values, gap):
    """Sorted distinct cluster centres for 1-D values (bays, tiers, rows)."""
    centres = []
    for v in sorted(values):
        if not centres or v - centres[-1][-1] > gap:
            centres.append([v])
        else:
            centres[-1].append(v)
    return [sum(c) / len(c) for c in centres]


def nearest_index(value, centres):
    return min(range(len(centres)), key=lambda i: abs(centres[i] - value))


def container_groups(boxes):
    container_re = re.compile(r"^(Red|Blue|Gray|Green|Yellow)_Container\d*$")
    containers = {n: b for n, b in boxes.items() if container_re.match(n)}

    # Grid: bays along X (numbered from the bow), tiers up Y, rows across Z.
    cs = {n: center(b) for n, b in containers.items()}
    bays = cluster([c[0] for c in cs.values()], gap=300)[::-1]  # bow first
    tiers = cluster([c[1] for c in cs.values()], gap=100)
    rows = cluster([c[2] for c in cs.values()], gap=100)  # port -> starboard

    def location(name):
        c = cs[name]
        bay = 1 + [abs(b - c[0]) for b in bays].index(min(abs(b - c[0]) for b in bays))
        return (bay, 1 + nearest_index(c[2], rows), 1 + nearest_index(c[1], tiers))

    # Members: each door / lock bar goes to the container whose box contains
    # its centre (30 unit tolerance); fall back to the nearest container.
    members = {n: [n] for n in containers}
    unmatched = []
    for name, box in boxes.items():
        if not re.match(r"^(Red|Blue|Gray|Green|Yellow)_(Door|Container_Locks)", name):
            continue
        p = center(box)
        hits = [cn for cn, cb in containers.items()
                if all(cb[0][i] - 30 <= p[i] <= cb[1][i] + 30 for i in range(3))]
        if len(hits) != 1:
            unmatched.append(name)
            hits = [min(containers, key=lambda cn: sum((cs[cn][i] - p[i]) ** 2 for i in range(3)))]
        members[hits[0]].append(name)

    groups = []
    for colour in COLOURS:
        names = [n for n in containers if n.startswith(colour + "_")]
        # Number containers of each colour in walking order: bay, row, tier.
        names.sort(key=location)
        for i, n in enumerate(names, start=1):
            bay, row, tier = location(n)
            groups.append({
                "id": f"container-{colour.lower()}-{i:02d}",
                "name": f"{colour} Container {i}",
                "category": CATEGORY_CONTAINERS,
                "assembly": f"Cargo Bay {bay} · Row {row} · Tier {tier}",
                "checklist": "container",
                "primary": n,
                "members": sorted(members[n]),
            })
    return groups, unmatched


def crane_groups(boxes):
    crane_re = re.compile(
        r"^(Tower_|Upper_Crane_Part|Upper_Metal_Parts|Crane_Car|Crane_Glass|"
        r"Crane_Levels|Crane_Hooks_01|Crane_Hook004)")
    fwd, aft = [], []
    for name, box in boxes.items():
        if crane_re.match(name):
            (fwd if center(box)[0] > 0 else aft).append(name)
    return [
        {"id": "crane-1", "name": "Gantry Crane 1", "category": CATEGORY_CARGO_HANDLING,
         "assembly": "Main Deck · Forward Cargo Area", "checklist": "crane",
         "primary": "Upper_Crane_Part", "members": sorted(fwd)},
        {"id": "crane-2", "name": "Gantry Crane 2", "category": CATEGORY_CARGO_HANDLING,
         "assembly": "Main Deck · Aft Cargo Area", "checklist": "crane",
         "primary": "Upper_Crane_Part001", "members": sorted(aft)},
    ]


def anchor_chain_groups(boxes):
    links = [n for n in boxes if re.match(r"^(Chainsss|chains)\d", n)]
    by_side = {"Port": [], "Starboard": []}
    for n in links:
        by_side[side(center(boxes[n])[2])].append(n)
    return [
        {"id": f"anchor-chain-{s.lower()}", "name": f"{s} Anchor Chain",
         "category": CATEGORY_MOORING, "assembly": f"Forecastle · {s}",
         "checklist": "anchor_chain", "primary": sorted(m)[0], "members": sorted(m)}
        for s, m in by_side.items() if m
    ]


def mooring_groups(boxes):
    names = ["Anchor_Winch01", "Chains_0002", "Crane_Hook",
             "Anchor_Winch002", "Chain_0001", "Crane_Hook003"]
    fore = [n for n in names if n in boxes and center(boxes[n])[0] > 0]
    aft = [n for n in names if n in boxes and center(boxes[n])[0] <= 0]
    return [
        {"id": "mooring-fore", "name": "Fore Mooring Station", "category": CATEGORY_MOORING,
         "assembly": "Bow · Forecastle Deck", "checklist": "mooring",
         "primary": "Anchor_Winch01", "members": sorted(fore)},
        {"id": "mooring-aft", "name": "Aft Mooring Station", "category": CATEGORY_MOORING,
         "assembly": "Stern · Poop Deck", "checklist": "mooring",
         "primary": "Anchor_Winch002", "members": sorted(aft)},
    ]


# ------------------------------------------------------------------ overrides
def position_overrides(boxes):
    """Sides and locations that depend on where a part sits."""
    out = {}
    # Anchors and windlasses on the forecastle, port vs starboard.
    for n in ("Ship_Anchor001", "Ship_Anchor002"):
        out[n] = {"name": f"{side(center(boxes[n])[2])} Bow Anchor"}
    for n in ("Anchor_Winch", "Anchor_Winch001"):
        out[n] = {"name": f"{side(center(boxes[n])[2])} Anchor Windlass"}
    # Lifeboats: side of the boat deck.
    for n in boxes:
        if n.startswith("Life_Boat_") and n != "Life_Boat_008":
            out[n] = {"assembly": f"Boat Deck · {side(center(boxes[n])[2])}"}
    # Hull fittings (Help*): on the accommodation block vs on the hull sides.
    building = boxes["Ship_Building"]
    for n in boxes:
        if re.match(r"^Help\d*$", n):
            c = center(boxes[n])
            on_building = all(building[0][i] - 50 <= c[i] <= building[1][i] + 50
                              for i in range(3))
            out[n] = {"assembly": "Accommodation Block" if on_building
                      else f"Hull · {side(c[2])} Side"}
    return out


# ------------------------------------------------------------------ resolver
def resolve(name):
    """Longest-prefix rule lookup (same as the Dart PartCatalog)."""
    best = None
    for r in RULES:
        if name.startswith(r["prefix"]) and (best is None or len(r["prefix"]) > len(best["prefix"])):
            best = r
    return best


def main():
    boxes = load_nodes(GLB)
    engine_boxes = load_nodes(ENGINE_GLB) if ENGINE_GLB.exists() else {}

    groups = []
    containers, unmatched = container_groups(boxes)
    groups += containers
    groups += crane_groups(boxes)
    groups += anchor_chain_groups(boxes)
    groups += mooring_groups(boxes)

    overrides = {**position_overrides(boxes), **FIXED_OVERRIDES}
    # Merge position-based assembly into fixed overrides where both exist.
    for n, v in position_overrides(boxes).items():
        if n in FIXED_OVERRIDES:
            overrides[n] = {**v, **FIXED_OVERRIDES[n]}

    # Engine room: separate scene, each EngineRoom_* node is one part.
    overrides.update(engine_room_overrides())
    engine_standalone = sorted(
        n for n in engine_boxes if n.startswith("EngineRoom_")
    )

    # ---- validation
    grouped = {m for g in groups for m in g["members"]}
    dupes = [m for m in grouped if sum(m in g["members"] for g in groups) > 1]
    no_rule = [n for n in boxes if resolve(n) is None and n not in overrides]
    missing_engine = [n for n in engine_standalone if n not in overrides]
    assert not dupes, f"nodes in two groups: {dupes}"
    assert not no_rule, f"nodes without rule or override: {no_rule}"
    assert not missing_engine, f"engine-room parts without override: {missing_engine}"
    assert all(len(v) >= 3 for v in CHECKLISTS.values()), "checklist < 3 items"
    assert all(len(g["members"]) >= 1 for g in groups)

    standalone = sorted(n for n in boxes if n not in grouped) + engine_standalone
    parts = {
        "version": 1,
        "source": GLB.name,
        "engineRoomSource": ENGINE_GLB.name if engine_boxes else None,
        "checklists": CHECKLISTS,
        "rules": RULES,
        "overrides": dict(sorted(overrides.items())),
        "groups": groups,
        # Nodes that are not in any group: each is its own selectable part.
        "standaloneNodes": standalone,
    }
    OUTPUT.write_text(json.dumps(parts, indent=2, ensure_ascii=False), encoding="utf-8")

    selectable = len(groups) + len(standalone)
    print(f"Wrote {OUTPUT}")
    print(f"  ship nodes: {len(boxes)}  rules: {len(RULES)}  overrides: {len(overrides)}  "
          f"groups: {len(groups)}  ({len(containers)} containers)")
    print(f"  engine-room nodes: {len(engine_boxes)}  "
          f"selectable machines: {len(engine_standalone)}")
    print(f"  grouped nodes: {len(grouped)}  selectable items in part list: {selectable}")
    print(f"  doors/locks placed by nearest container (no exact box match): {unmatched}")


if __name__ == "__main__":
    main()
