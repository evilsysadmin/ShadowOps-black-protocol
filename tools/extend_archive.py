"""Grows the National Archive into a walled campus, x -80..80, z -64..64.

The vault building stays as authored (vault x -7..7, wings to +-19, lobby
z 9..19) and gets four new doors: the lobby's main entrance, a service door in
the west wing, a locked lab passage in the east wing and a locked records door
in the north wall. Around it: a plaza with a reflecting pool and the main gate,
car parks, a staff canteen, a transfer garage, a cold store and a preservation
lab. The independent route starts on the street at the main gate, the shared
route at the west service gate.
Run from the repo root: python3 tools/extend_archive.py
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from compound_kit import Kit, WOOD_DOOR, STEEL_DOOR, b

k = Kit("data/maps/archive.json")
place = k.map["place"]

# --- the authored building: four new doors -----------------------------------
k.cut("z", 19, 0, 3.2)
k.cut("x", -19, 6, 1.8)
k.cut("x", 19, 4, 1.8)
k.cut("z", -9, 4.5, 2.0)
k.door(0, 19, 3.2, 0, "Main entrance", style=WOOD_DOOR)
k.door(-19, 6, 1.8, 90, "Service door", style=STEEL_DOOR)
k.door(19, 4, 1.8, 90, "Lab passage", key="lab", style=STEEL_DOOR)
k.door(4.5, -9, 2.0, 0, "Records door", key="vault", style=STEEL_DOOR)
SPAWN_MAIN = (0, 0.05, 70)
SPAWN_SERVICE = (-86, 0.05, 10)

k.solid(-19.3, -9.3, 19.3, 9.3)
k.solid(-10.3, 9, 10.3, 19.3)
k.interiors.append((-19.2, -9.2, 19.2, 9.2))
k.interiors.append((-10.2, 9, 10.2, 19.2))

# --- ground --------------------------------------------------------------------
GX0, GX1, GZ0, GZ1 = -92, 80, -64, 76
for x0, x1, z0, z1 in ((GX0, -19.15, GZ0, GZ1), (19.15, GX1, GZ0, GZ1), (-19.15, 19.15, GZ0, -9.15),
                      (-19.15, -10.15, 9.15, GZ1), (10.15, 19.15, 9.15, GZ1), (-10.15, 10.15, 19.15, GZ1)):
    k.slab(x0, x1, z0, z1, "paving", step=10)
k.flat(-80, 80, 64.2, GZ1, "asphalt", y=0.016, step=10)
k.flat(-92, -80.2, GZ0, 64, "asphalt", y=0.016, step=10)
k.flat(-28, 28, 19.3, 64, "olive", y=0.012, step=10)                  # plaza lawn
k.flat(-3, 3, 19.3, 64, "paving", y=0.016)                              # the walk
k.flat(-6, 6, 44, 52, "paving", y=0.016)
k.flat(-28, -80, 24, 62, "asphalt", y=0.014, step=10)                  # staff park
k.flat(28, 80, 24, 62, "asphalt", y=0.014, step=10)                    # visitor park
k.flat(-14, 14, -64, -9.3, "asphalt", y=0.014, step=10)                # north yard
for x in (-3, 3):
    k.art(0.12, 0.02, 45, x, 0.02, 41.5, "linen")

# --- perimeter -----------------------------------------------------------------
k.wall(-80, -64, 80, -64, "brick", doors=[(0, 6)], height=3.4)
k.wall(-80, 64, 80, 64, "brick", doors=[(0, 8), (46, 6)], height=3.4)
k.wall(-80, -64, -80, 64, "brick", doors=[(10, 3)], height=3.4)
k.wall(80, -64, 80, 64, "brick", height=3.4)
k.wall(-92, 76, 80, 76, "stone", height=1.3)
k.wall(-92, -64, -92, 76, "stone", height=1.3)
k.wall(80, 64, 80, 76, "stone", height=1.3)
k.wall(-92, -64, -80, -64, "stone", height=1.3)
k.door(0, -64, 6, 0, "North gate", key="yard")
k.door(46, 64, 6, 0, "Visitor gate", key="yard")
k.sign("NATIONAL ARCHIVE", 0, 3.0, 63.8, 52, turn=[0, 3.14159, 0])
k.sign("STAFF AND SERVICE", -79.8, 3.0, 10, 34, turn=[0, 1.5708, 0])
for sx in (-1, 1):
    k.wall(28 * sx, 24, 28 * sx, 62, "stone", doors=[(34, 4), (52, 4)], height=1.1, thickness=0.4)

# --- lamp posts (kept clear of the building's roofs) ------------------------------------
posts = [(-26, 70), (-10, 70), (10, 70), (26, 70), (-60, 70), (60, 70), (-40, 70), (40, 70),
         (-8, 60), (8, 60), (-20, 52), (20, 52), (-8, 26), (8, 26), (-20, 28), (20, 28), (-20, 40), (20, 40),
         (-44, 28), (-60, 28), (-44, 56), (-60, 56), (-44, 42), (-60, 42), (44, 28), (60, 28), (44, 56), (60, 56), (44, 42), (60, 42),
         (-26, -12), (-26, 20), (26, -12), (26, 20), (-30, 0), (30, 0), (-30, 14), (30, 14),
         (-10, -16), (10, -16), (0, -30), (-13, -48), (13, -48), (-50, -26), (50, -26), (-30, -50), (30, -50), (-66, -4), (66, -4), (-66, 20), (66, 20),
         (-77, -20), (-77, 20), (77, -20), (77, 20), (-60, -50), (60, -50), (-86, 4), (-86, 24), (-86, -20)]
for x, z in posts:
    k.put("lamp_post", x, z)

# --- plaza ----------------------------------------------------------------------------------
k.block(12, 0.6, 9.6, 0, 0.3, 36, "stone")
k.flat(-5.4, 5.4, 31.4, 40.6, "teal", y=0.62)
k.put("bench", -9, 36); k.put("bench", 9, 36)
for z in (24, 56):
    k.put("hedge", -5, z); k.put("hedge", 5, z)
for x, z in ((-14, 27), (14, 27), (-24, 58), (24, 58), (-14, 50), (14, 50)):
    k.put("cypress", x, z)
for x in (-12, 12):
    k.block(0.25, 9.0, 0.25, x, 4.5, 29, "steel")
    k.art(1.8, 1.1, 0.04, x + (0.95 if x > 0 else -0.95), 8.2, 29, "signal")
# gatehouse by the main gate
k.room(12, 56, 18, 63.4, "plaster", doors={"w": [(60, 1.2)]}, height=3.0, floor="linen")
k.door(12, 60, 1.2, 90, "Gatehouse", style=WOOD_DOOR)
k.block(1.4, 0.9, 0.6, 16, 0.45, 62.5, "wood"); k.art(0.6, 0.04, 0.4, 16, 0.92, 62.5, "paper")
k.job("Photograph the visitor book", "Photograph the book", [16, 1.0, 62.4], 2.0)
k.lamp(15, 2.6, 60, 5.0, 1.6, "warm")
k.put("push_cart", 16.5, 58)

# --- staff car park (west) and visitor car park (east) ---------------------------------------
for i, x in enumerate((-70, -65.5, -61, -56.5, -52, -47.5, -43, -38.5, -34)):
    if i != 4:
        k.put("sedan", x, 30)
    if i not in (2, 7):
        k.put("sedan", x, 50)
for i, x in enumerate((34, 38.5, 43, 47.5, 52, 56.5, 61, 65.5, 70)):
    if i not in (3,):
        k.put("sedan", x, 30)
    if i % 3 != 1:
        k.put("sedan", x, 50)
k.put("van", 75, 38)
k.job("Tag the courier van", "Tag the van", [75, 1.35, 41.0], 2.5)
k.put("dumpster", -76, 26); k.put("dumpster", 76, 26)

# --- the canteen (west) ------------------------------------------------------------------------
k.room(-64, -8, -36, 14, "plaster", doors={"e": [(6, 2.0)], "s": [(-50, 1.8)]}, height=3.6, floor="linen", roof_color="dark")
k.door(-36, 6, 2.0, 90, "Canteen", style=WOOD_DOOR)
k.door(-50, 14, 1.8, 0, "Canteen kitchen", style=STEEL_DOOR)
for z in (-2, 2, 6):
    k.put("coffee_table", -42, z); k.put("lounge_sofa", -45.5, z)
k.put("kitchen_counter", -62, 4); k.put("kitchen_counter", -62, -3); k.put("kitchen_island", -56, 8)
k.put("shelving", -62, 10.5)
k.block(1.6, 0.9, 0.6, -58, 0.45, -6.5, "wood"); k.art(0.6, 0.04, 0.4, -58, 0.92, -6.5, "paper")
k.job("Tap the staff phone line", "Tap the line", [-58, 1.0, -6.4], 3.0)
k.lamp(-56, 3.3, 0, 8.0, 1.6, "warm"); k.lamp(-44, 3.3, 8, 7.0, 1.4, "warm")

# --- the transfer garage (east) ---------------------------------------------------------------
k.room(28, -8, 60, 14, "plaster", doors={"s": [(44, 4.0)], "w": [(-2, 1.8)]}, height=4.2, floor="paving", roof_color="dark")
k.door(44, 14, 4.0, 0, "Transfer bay", key="yard", style=STEEL_DOOR)
k.door(28, -2, 1.8, 90, "Garage side door", style=STEEL_DOOR)
k.put("truck_box", 36, -3)
k.put("van", 52, 4)
for x, z in ((46, -5), (49, -5.5), (58, 10)):
    k.put("pallet", x, z)
k.put("shelving", 59.3, -2); k.put("shelving", 59.3, 4)
k.block(1.6, 0.9, 0.6, 52, 0.45, -6.8, "wood"); k.art(0.6, 0.04, 0.4, 52, 0.92, -6.8, "paper")
k.job("Swap the transfer manifest", "Swap the manifest", [52, 1.0, -6.7], 2.5)
k.lamp(38, 3.8, 6, 8.0, 1.6, "warm"); k.lamp(52, 3.8, 6, 8.0, 1.6, "warm")

# --- the cold store (north-west) ----------------------------------------------------------------
k.room(-44, -44, -14, -22, "plaster", doors={"s": [(-26, 2.4)], "e": [(-33, 1.8)]}, height=3.8, floor="linen", roof_color="dark")
k.door(-26, -22, 2.4, 0, "Cold store", key="cold", style=STEEL_DOOR)
k.door(-14, -33, 1.8, 90, "Cold store east", style=STEEL_DOOR)
for x in (-40, -34, -28, -22):
    k.put("shelving", x, -42); k.put("shelving", x, -38)
for x, z in ((-40, -28), (-32, -28), (-18, -28), (-18, -39)):
    k.put("box_pile", x, z)
for x, z in ((-36, -32), (-22, -33)):
    k.put("file_cabinet", x, z)
k.block(1.6, 0.9, 0.6, -20, 0.45, -42.2, "wood"); k.art(0.6, 0.04, 0.4, -20, 0.92, -42.2, "paper")
k.job("Photograph the retention schedule", "Photograph the schedule", [-20, 1.0, -42.1], 2.0)
k.lamp(-36, 3.5, -33, 9.0, 1.6, "warm"); k.lamp(-22, 3.5, -33, 9.0, 1.6, "warm")

# --- the preservation lab (north-east) -----------------------------------------------------------
k.room(14, -44, 44, -22, "plaster", doors={"s": [(28, 2.0)], "w": [(-36, 1.8)]}, height=3.8, floor="tile", roof_color="dark")
k.door(28, -22, 2.0, 0, "Lab", style=WOOD_DOOR)
k.door(14, -36, 1.8, 90, "Lab west door", style=STEEL_DOOR)
for x in (20, 28, 36):
    k.put("workbench_x", x, -36)
for x in (19, 24, 33, 40):
    k.put("server_case", x, -27)
k.put("shelving", 43.3, -41); k.put("shelving", 43.3, -34); k.put("side_desk", 38, -42)
k.block(1.6, 0.9, 0.6, 30, 0.45, -42.2, "wood"); k.art(0.6, 0.04, 0.4, 30, 0.92, -42.2, "paper")
k.job("Copy the restoration queue", "Copy the queue", [30, 1.0, -42.1], 2.5)
k.lamp(22, 3.5, -33, 9.0, 1.6, "cool"); k.lamp(36, 3.5, -33, 9.0, 1.6, "cool")

# --- north yard ---------------------------------------------------------------------------------------
k.put("tank", -6, -52); k.put("tank", -2.6, -52)
k.put("van", 8, -34)
k.put("pallet", -9, -24); k.put("pallet", -7.5, -25.2); k.put("crate_stack", 9, -22)
k.put("dumpster", 12, -52)

# --- cupboards -------------------------------------------------------------------------------------------
def cupboard(x, z):
    k.block(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal")
    k.art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    k.art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    k.art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")
    k.art(0.5, 0.12, 0.02, x, 1.75, z + 0.31, "amber")
    k.stash(x, z)

cupboard(20, -21.55)
cupboard(-38, -21.55)
cupboard(-58, 14.45)
cupboard(34, 14.45)
cupboard(-40, -63.55)

for x, z in ((0, 48), (-52, 40), (52, 40), (0, -40), (-8, -56), (24, 20)):
    k.supply(x, z)

# --- people -------------------------------------------------------------------------------------------------
G = [
    ("GuardGate", [(-6, 60), (6, 60)], None, None),
    ("GuardCaptain", [(-18, 47), (18, 47)], "heavy", [("yard", "Gates and garage")]),
    ("GuardPlazaA", [(-22, 24), (-22, 60)], None, None),
    ("GuardPlazaB", [(22, 24), (22, 60)], None, None),
    ("GuardStaffPark", [(-70, 40), (-34, 40)], None, None),
    ("GuardVisitors", [(34, 40), (70, 40)], None, None),
    ("GuardWestDoor", [(-28, -4), (-28, 14)], None, None),
    ("GuardEastDoor", [(24, -4), (24, 14)], None, None),
    ("GuardCanteen", [(-58, 0), (-46, 0)], None, None),
    ("GuardTransfer", [(34, 9), (58, 9)], "heavy", [("vault", "Records door")]),
    ("GuardCold", [(-40, -34), (-22, -36)], None, [("cold", "Cold store")]),
    ("GuardLab", [(18, -30), (40, -30)], None, [("lab", "Lab passage")]),
    ("GuardNorth", [(-8, -28), (8, -28)], None, None),
    ("GuardGenerator", [(-10, -58), (-10, -44), (10, -44), (10, -58)], None, None),
    ("GuardPerimN", [(-70, -59), (70, -59)], None, None),
    ("GuardPerimW", [(-74, -50), (-74, 20)], None, None),
    ("GuardPerimE", [(74, -50), (74, 20)], None, None),
    ("GuardServiceGate", [(-76, 4), (-76, 16)], None, None),
    ("GuardStreetW", [(-62, 72), (-12, 72)], None, None),
    ("GuardStreetE", [(12, 72), (62, 72)], None, None),
]
for name, patrol, kind, keys in G:
    k.guard(name, patrol[0], patrol, kind, keys)

C = [
    ("Visitor", -8, 30, 0, [0.3, 0.25, 0.17], "guest", "I am here to see the maps."),
    ("Researcher", 8.5, 31, 180, [0.24, 0.1, 0.11], "guest", "They moved the index again."),
    ("Cleaner", 16, 47, 90, [0.35, 0.4, 0.45], "clerk", "Mind the wet floor."),
    ("Student", 66, 44, 270, [0.13, 0.16, 0.26], "guest", "My bus never came."),
    ("Cook", -61, 6, 90, [0.6, 0.6, 0.57], "clerk", "Soup is nearly ready."),
    ("Diner", -40, 4.4, 270, [0.3, 0.06, 0.08], "guest", "The coffee is terrible."),
    ("Driver", 54, 10, 0, [0.07, 0.07, 0.09], "clerk", "Boxes. Always boxes."),
    ("Archivist", -30, -40, 180, [0.35, 0.3, 0.23], "clerk", "Please do not touch the folders."),
    ("Conservator", 25, -39.5, 0, [0.6, 0.6, 0.57], "clerk", "Paper is older than we are."),
    ("Smoker", 4, -20, 180, [0.13, 0.16, 0.26], "clerk", "One more minute."),
]
for c in C:
    k.civilian(*c)

# --- cameras --------------------------------------------------------------------------------------------------
k.camera("CCTV-MAIN", (-6, 3.2, 19.7), (-6, 0, 34))
k.camera("CCTV-GATE", (-3, 3.0, 63.4), (-3, 0, 50), 1.1)
k.camera("CCTV-WEST", (-19.5, 3.2, 3.5), (-30, 0, 8), 0.5)
k.camera("CCTV-NORTH", (9, 3.2, -9.5), (9, 0, -24), 1.8)
k.camera("CCTV-LAB", (35, 3.4, -21.5), (35, 0, -10), 2.4)
k.camera("CCTV-PARK", (-44, 3.2, 61.5), (-44, 0, 46), 0.2)

k.finish(spawn=SPAWN_MAIN)
