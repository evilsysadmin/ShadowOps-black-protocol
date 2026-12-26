"""Grows the Hotel Meridian into a walled estate, x -70..70, z -50..64.

The hand-made hotel stays as it is (x -18..18, z -18..12, with its forecourt to
z 26). Around it: the front garden with a fountain and the main drive, a car
park to the west, a spa garden and tennis court to the east, and a service
yard to the north with a loading dock, laundry and generator house. Three new
doors open the hotel itself: loading door, laundry door and the terrace door.
Run from the repo root: python3 tools/extend_hotel.py
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from compound_kit import Kit, WOOD_DOOR, STEEL_DOOR, b

k = Kit("data/maps/hotel.json")
place = k.map["place"]

# --- the hand-made part: cuts and removals (safe to repeat) -----------------
place[:] = [p for p in place if not (p.get("tile") in ("city_block", "city_block_west", "city_block_east"))]


def cut(at, to, door):
    for p in place:
        w = p.get("wall")
        if w and p["at"] == at and w["to"] == to and p.get("color") not in (None,):
            ds = w.setdefault("doors", [])
            if door not in ds:
                ds.append(door)
            return
    raise SystemExit(f"no wall at {at} -> {to}")


cut([-18, 0, 26], [18, 26], {"at": 0, "width": 10})        # forecourt's south side opens to the drive
cut([-18, 0, 12], [-18, 26], {"at": 19, "width": 4})       # west gate
cut([18, 0, 12], [18, 26], {"at": 19, "width": 4})         # east gate
cut([-18, 0, -18], [18, -18], {"at": -14, "width": 2.4})   # loading door
cut([18, 0, -12], [18, 12], {"at": -10, "width": 2.0})     # terrace door
cut([-18, 0, -18], [-18, 12], {"at": 10.8, "width": 1.6})  # laundry door
k.map["spawn"] = [-30, 0.05, 70]
k.map["exit_point"] = [-30, 0.65, 70]

# what the hand-made part blocks
k.solid(-18.3, -18.3, 18.3, 12.3)
k.solid(-18.3, 25.8, -5, 26.2); k.solid(5, 25.8, 18.3, 26.2)
k.solid(-18.2, 12, -17.8, 17); k.solid(-18.2, 21, -17.8, 26)
k.solid(17.8, 12, 18.2, 17); k.solid(17.8, 21, 18.2, 26)
HOTEL_OUT = (-18.3, -18.3, 18.3, 26.3)
k.interiors.append((-18.2, -18.2, 18.2, 12.2))

# --- ground -----------------------------------------------------------------
X0, X1, Z0, Z1, ZS = -70, 70, -50, 64, 76
k.slab(-70, -18.3, Z0, ZS, "olive")
k.slab(18.3, 70, Z0, ZS, "olive")
k.slab(-18.3, 18.3, Z0, -18.3, "paving")
k.slab(-18.3, 18.3, 26.3, ZS, "olive")
# the street outside the south wall
k.flat(-70, 70, 64.2, ZS, "asphalt", y=0.016)
k.flat(-68, 68, 69.8, 70.2, "paving", y=0.018)
# paving: the drive, walks and yards
drive = [(-3, 7, 26.3, 52), (7, 36, 47, 52.5), (27, 33, 52.5, 64)]
for x0, x1, z0, z1 in drive:
    k.flat(x0, x1, z0, z1, "asphalt", y=0.014)
k.flat(-34, -26, 52, 64, "paving", y=0.014)                       # pedestrian walk from the gate
k.flat(-30.5, -26, 44, 52, "paving", y=0.014)
k.flat(-30, -3, 47, 52.5, "paving", y=0.014)
k.flat(-70, -28, 12, 58, "asphalt", y=0.014)                      # car park
k.flat(28, 70, -22, 12, "paving", y=0.014)                         # east terrace
k.flat(-38, 8, -34, -18.3, "asphalt", y=0.014)                     # loading apron
k.flat(-70, -38, -50, -22, "paving", y=0.014)
k.flat(36, 70, -48, -32, "asphalt", y=0.014)                       # staff car park
k.flat(36, 64, -16, 4, "green", y=0.016)                           # tennis court
for z in (-16, 4):
    k.art(28, 0.02, 0.1, 50, 0.03, z, "linen")
for x in (36, 64):
    k.art(0.1, 0.02, 20, x, 0.03, -6, "linen")
k.art(0.1, 0.02, 20, 50, 0.03, -6, "linen")

# --- perimeter --------------------------------------------------------------
BRICK = "brick"
k.wall(X0, Z0, X1, Z0, BRICK, doors=[(0, 6)], height=3.4)                 # north, delivery gate
k.wall(X0, Z0, X0, Z1, BRICK, height=3.4)
k.wall(X1, Z0, X1, Z1, BRICK, height=3.4)
k.wall(X0, Z1, X1, Z1, BRICK, doors=[(-30, 3.2), (30, 6)], height=3.4)     # south: walk-in gate, vehicle gate
k.wall(X0, ZS, X1, ZS, "stone", height=1.3, thickness=0.3)               # kerb of the street
k.wall(X0, Z1, X0, ZS, "stone", height=1.3)
k.wall(X1, Z1, X1, ZS, "stone", height=1.3)
k.door(0, Z0, 6, 0, "Delivery gate", key="yard")
k.door(30, Z1, 6, 0, "Vehicle gate", key="yard")
k.sign("HOTEL MERIDIAN", -30, 3.1, 63.8, 46, turn=[0, 3.14159, 0])
k.sign("SERVICE", 0, 3.0, -49.8, 46)

# dividers: car park and spa garden are separate rooms of the grounds
LOW = 1.1
for sx in (-1, 1):
    x = 28 * sx
    k.wall(x, 12, x, 58, "stone", doors=[(19, 4), (36, 4), (52, 4)], height=LOW, thickness=0.4)
k.wall(-70, 12, -28, 12, "stone", doors=[(-49, 4)], height=LOW, thickness=0.4)
k.wall(28, 12, 70, 12, "stone", doors=[(49, 4)], height=LOW, thickness=0.4)

# --- lamp posts ---------------------------------------------------------------
posts = [(-26, 62), (-34, 62), (34, 62), (26, 62), (10, 56), (-10, 56), (10, 36), (-10, 36), (18, 48), (-18, 48),
         (-46, 24), (-46, 40), (-62, 24), (-62, 40), (-32, 24), (-32, 54), (46, 54), (60, 54), (32, 40), (32, 20),
         (66, 20), (66, 40), (-24, 18), (24, 18), (-24, 4), (24, 4), (-24, -8), (24, -8), (-24, -18),
         (-10, -22), (6, -22), (-30, -36), (-12, -40), (12, -40), (32, -26), (52, -26), (66, -26), (-52, 4), (-52, -20),
         (-66, -28), (-40, -20), (-4, 70), (-48, 70), (36, 70), (56, 70)]
for x, z in posts:
    k.put("lamp_post", x, z)

# --- front garden -------------------------------------------------------------
k.put("fountain", 0, 38)
for z in (31, 45):
    k.put("hedge", -9, z); k.put("hedge", 9, z)
k.put("hedge", -22, 34); k.put("hedge", -22, 40); k.put("hedge", 22, 34); k.put("hedge", 22, 40)
for x, z in ((-14, 31), (14, 31), (-14, 47), (-24, 56), (24, 56), (-24, 30), (24, 30), (40, 56)):
    k.put("cypress", x, z)
k.put("bench", -4, 32.5); k.put("bench", 4, 32.5)
k.put("sedan", -3.5, 56.5)
k.put("sedan", 12, 33)          # a limousine waiting at the forecourt
k.put("sedan", 16, 56)
# valet stand
k.block(1.4, 1.1, 0.7, 10, 0.55, 29.0, "wood")
k.art(1.5, 0.06, 0.8, 10, 1.13, 29.0, "brass")
k.job("Swap the valet ledger", "Swap the ledger", [10, 1.2, 28.9], 2.2)
# gatehouse
k.room(-26, 56, -20, 63.4, "plaster", doors={"w": [(60, 1.2)]}, height=3.0, floor="linen")
k.door(-26, 60, 1.2, 90, "Gatehouse", style=WOOD_DOOR)
k.block(1.4, 0.9, 0.6, -22, 0.45, 62.5, "wood")
k.art(0.6, 0.04, 0.4, -22, 0.92, 62.5, "paper")
k.job("Photograph the gate log", "Photograph the log", [-22, 1.0, 62.4], 2.0)
k.lamp(-23, 2.6, 60, 5.5, 1.6, "warm")
k.put("push_cart", -22.5, 58); k.art(0.1, 0.1, 0.1, -22.5, 1, 58, "dark")

# --- west: the car park ----------------------------------------------------------
for i, x in enumerate((-65, -60.5, -56, -51.5, -47, -42.5, -38, -33.5)):
    if i not in (3,):
        k.put("sedan", x, 18.5)
    if i not in (1, 6):
        k.put("sedan", x, 33)
# covered bays
BAY = (-66, 44, -34, 57)
for x in (-66, -58, -50, -42, -34):
    k.block(0.5, 3.2, 0.5, x, 1.6, 44.2, "steel")
    k.block(0.5, 3.2, 0.5, x, 1.6, 56.8, "steel")
k.roof(BAY[0], BAY[2], BAY[1], BAY[3], 3.3, "dark")
k.interiors.append((BAY[0], BAY[1], BAY[2], BAY[3]))
for x in (-62, -54, -46, -38):
    k.put("sedan", x, 50.5)
k.lamp(-50, 3.0, 50, 7.5, 1.4, "warm")
k.lamp(-38, 3.0, 50, 7.5, 1.4, "warm")
k.put("van", -30.5, 18.5)
k.job("Tag the shuttle van", "Tag the van", [-30.5, 1.35, 21.4], 2.5)
k.put("dumpster", -56, 13.6); k.put("dumpster", -47.6, 13.6)

# --- east: spa garden and tennis court --------------------------------------------
k.room(44, 22, 66, 46, "plaster", doors={"s": [(54, 2.0)], "w": [(34, 2.0)]}, height=3.6, floor="tile", roof_color="dark")
k.door(54, 46, 2.0, 0, "Spa entrance", style=WOOD_DOOR)
k.door(44, 34, 2.0, 90, "Spa side door", key="spa", style=STEEL_DOOR)
k.wall(55, 22, 55, 40, "plaster", doors=[(31, 2.0)], height=3.6)     # changing rooms
k.door(55, 31, 2.0, 90, "Treatment room", style=WOOD_DOOR)
k.flat(46, 53, 24, 44, "teal", y=0.03)                                # the pool
k.put("lounge_sofa", 60, 26); k.put("lounge_sofa", 60, 37.5); k.put("planter", 64.5, 24); k.put("planter", 64.5, 44.5)
k.put("coffee_table", 58, 31)
k.block(1.6, 0.9, 0.6, 62, 0.45, 43.6, "wood"); k.art(0.6, 0.04, 0.4, 62, 0.92, 43.6, "paper")
k.job("Copy the membership list", "Copy the list", [62, 1.0, 43.5], 2.5)
k.lamp(50, 3.2, 33, 8.0, 1.5, "cool")
k.lamp(60, 3.2, 40, 6.5, 1.4, "warm")
k.put("bench", 38, 30); k.put("bench", 38, 46); k.put("bench", 38, 20)
for x, z in ((34, 24), (34, 44), (68, 20), (68, 52), (50, 50), (60, 50)):
    k.put("cypress", x, z)
k.put("hedge", 36, 54); k.put("hedge", 62, 52)
k.put("sedan", 56, 56)
# the court
k.wall(35, -17, 65, -17, "steel", doors=[(50, 3)], height=2.6, thickness=0.1)
k.wall(35, 5, 65, 5, "steel", doors=[(42, 3)], height=2.6, thickness=0.1)
k.wall(35, -17, 35, 5, "steel", height=2.6, thickness=0.1)
k.wall(65, -17, 65, 5, "steel", height=2.6, thickness=0.1)
k.block(0.08, 1.0, 20, 50, 0.5, -6, "linen")
k.put("bench", 31, -6); k.put("bench", 69, -6)
for x, z in ((30, -20), (68, -20), (30, 8), (68, 8)):
    k.put("cypress", x, z)

# --- north: the service yard -----------------------------------------------------------
# laundry
k.room(-66, -46, -38, -24, "plaster", doors={"e": [(-34 + 4, 2.4)], "s": [(-50, 1.8)]}, height=3.8, floor="linen", roof_color="dark")
k.door(-38, -30, 2.4, 90, "Laundry bay", style=WOOD_DOOR)
k.door(-50, -24, 1.8, 0, "Laundry staff", key="laundry", style=STEEL_DOOR)
for x in (-62, -58):
    k.put("shelving", x, -44); k.put("shelving", x + 8, -44)
for x in (-60, -52, -44):
    k.put("push_cart", x, -36); k.put("box_pile", x - 3, -40)
k.block(2.6, 0.9, 0.9, -42, 0.45, -42.4, "wood"); k.art(0.6, 0.04, 0.4, -42, 0.92, -42.4, "paper")
k.job("Photograph the linen manifest", "Photograph the manifest", [-42, 1.0, -42.3], 2.0)
for x, z in ((-58, -30), (-46, -30)):
    k.lamp(x, 3.4, z, 8.0, 1.6, "warm")
k.lamp(-58, 3.4, -42, 8.0, 1.5, "warm")
k.lamp(-44, 3.4, -42, 8.0, 1.5, "warm")
# the dock
k.put("truck_box", -24, -30)
k.put("van", -8, -26)
for x, z in ((-12, -21.5), (-11, -22.8), (4, -22), (3.5, -34)):
    k.put("pallet", x, z)
k.put("dumpster", 8, -21); k.put("dumpster", -33, -22)
k.put("crate_stack", -2, -33); k.put("crate_stack", -2, -35)
k.job("Plant a bug in the loading office", "Plant the bug", [-14, 1.1, -22.5], 2.5)
k.block(1.6, 1.0, 0.8, -14, 0.5, -22.5, "wood")
# generator house
k.room(14, -46, 28, -34, "brick", doors={"s": [(21, 2.0)]}, height=3.6, floor="paving", roof_color="dark")
k.door(21, -34, 2.0, 0, "Generator house", key="yard", style=STEEL_DOOR)
k.put("tank", 18, -42); k.put("tank", 24.5, -42)
k.block(1.4, 0.9, 0.6, 21, 0.45, -37.4, "steel")
k.job("Siphon the generator log", "Read the log", [21, 1.0, -37.4], 3.0)
k.lamp(21, 3.2, -40, 7.5, 1.5, "amber")
k.put("tank", 32, -45); k.put("tank", 32, -41)
# staff parking and the smoking shelter
for i, x in enumerate((39, 45, 51, 57, 63)):
    if i != 2:
        k.put("sedan", x, -44)
    if i != 4:
        k.put("sedan", x, -36)
k.block(0.4, 2.6, 0.4, 42, 1.3, -27, "wood"); k.block(0.4, 2.6, 0.4, 48, 1.3, -27, "wood")
k.roof(40, 50, -29, -24, 2.7, "dark")
k.put("bench", 45, -26)
k.interiors.append((40, -29, 50, -24))

# --- cupboards for bodies -------------------------------------------------------------
def cupboard(x, z):
    k.block(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal")
    k.art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    k.art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    k.art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")
    k.art(0.5, 0.12, 0.02, x, 1.75, z + 0.31, "amber")
    k.stash(x, z)

cupboard(-58, 12.45)
cupboard(60, 12.45)
cupboard(20, -49.55)
cupboard(-24, 27.4)

# --- supplies -------------------------------------------------------------------------
for x, z in ((12, 41), (-46, 36.5), (52, 54), (-18, -26), (42, -31)):
    k.supply(x, z)

# --- people --------------------------------------------------------------------------
G = []  # guards: (name, patrol, kind, keys)
G.append(("GuardGate", [(-30, 60), (-30, 52)], None, None))
G.append(("GuardVehicleGate", [(24, 60), (36, 60)], None, None))
G.append(("GuardCaptain", [(-12, 43), (12, 43), (12, 50), (-12, 50)], "heavy", [("yard", "Gates and sheds")]))
G.append(("GuardGarden", [(-18, 30), (-18, 42)], None, None))
G.append(("GuardValet", [(12, 27.5), (20, 27.5)], None, None))
G.append(("GuardParkA", [(-64, 26), (-34, 26)], None, None))
G.append(("GuardParkB", [(-64, 40.5), (-34, 40.5)], None, None))
G.append(("GuardSpa", [(40, 52), (62, 49)], None, [("spa", "Spa side door")]))
G.append(("GuardSpaGarden", [(30, 28), (30, 50)], None, None))
G.append(("GuardTerrace", [(21, -10), (21, 8)], None, None))
G.append(("GuardCourt", [(33, -18), (33, 6)], None, None))
G.append(("GuardDockA", [(-30, -20), (-6, -20)], None, None))
G.append(("GuardDockB", [(-34, -38), (-4, -38)], None, None))
G.append(("GuardLaundry", [(-62, -28), (-42, -28)], None, [("laundry", "Laundry staff")]))
G.append(("GuardGenerator", [(30, -22), (30, -30), (56, -30), (56, -22)], None, None))
G.append(("GuardStaffPark", [(38, -40), (66, -40)], None, None))
G.append(("GuardStreetW", [(-62, 72), (-8, 72)], None, None))
G.append(("GuardStreetE", [(8, 72), (62, 72)], None, None))
for name, patrol, kind, keys in G:
    k.guard(name, patrol[0], patrol, kind, keys)

C = [
    ("Valet", 12.5, 29.5, 180, [0.5, 0.1, 0.1], "clerk", "Name on the booking?"),
    ("GuestFountain", -5.5, 41.5, 90, [0.3, 0.25, 0.17], "guest", "Lovely night, apart from the rain."),
    ("GuestGarden", 22, 48, 270, [0.24, 0.1, 0.11], "guest", "I am waiting for my car."),
    ("Gardener", -26, 48, 0, [0.1, 0.25, 0.14], "clerk", "Cypresses do not trim themselves."),
    ("Driver", -20, -32, 90, [0.07, 0.07, 0.09], "clerk", "Waiting on a pallet. Always."),
    ("Launderer", -62, -40, 180, [0.6, 0.6, 0.57], "clerk", "Sheets, sheets and more sheets."),
    ("Folder", -48, -30, 0, [0.6, 0.6, 0.57], "clerk", "Staff only, friend."),
    ("SpaAttendant", 60, 41, 270, [0.55, 0.62, 0.6], "clerk", "Towels are by the pool."),
    ("Swimmer", 49.5, 30, 0, [0.15, 0.2, 0.3], "guest", "The water is warm tonight."),
    ("Smoker", 46, -23.2, 180, [0.13, 0.16, 0.26], "clerk", "One more minute."),
    ("TennisGuest", 46, -2, 90, [0.8, 0.78, 0.7], "guest", "Forty love."),
    ("Chauffeur", 14, 36.5, 180, [0.04, 0.04, 0.05], "clerk", "Nothing to see here."),
]
for c in C:
    k.civilian(*c)

# --- cameras ---------------------------------------------------------------------------
k.camera("CCTV-GATE", (-27.5, 2.9, 63.2), (-30, 0, 50))
k.camera("CCTV-FORE", (-9, 2.9, 25.5), (-6, 0, 40), 1.4)
k.camera("CCTV-PARK", (-50, 3.0, 43.6), (-50, 0, 32), 0.7)
k.camera("CCTV-DOCK", (-6, 3.6, -18.5), (-6, 0, -32), 2.1)
k.camera("CCTV-SPA", (55, 3.5, 47.2), (48, 0, 56), 0.3)

k.finish(spawn=(-30, 0.05, 70))
