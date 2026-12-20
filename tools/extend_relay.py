"""Grows Relay Station 7 into a walled radio site, x -84..84, z -56..70.

The authored hall (x -20..20, z -10..10) and its yard (z 10..24) stay as they
were. Three new doors open the hall (west, east and north) and the yard opens
to the site. Around it: an access road and gate booth to the south, a vehicle
depot and a fuel depot, a barracks and a cable hut to the west, a generator hall
and transformer yard to the east, and to the north a field of masts with an
operations bunker. The three routes start outside three gates: west (official
contract), east (Rook) and south (independent).
Run from the repo root: python3 tools/extend_relay.py
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from compound_kit import Kit, WOOD_DOOR, STEEL_DOOR, RELAY_DOOR, b, cyl

k = Kit("data/maps/relay.json")

# --- the authored hall: three doors, and an open yard ----------------------------
k.cut("x", -20, 7.4, 1.8)
k.cut("x", 20, 5.0, 1.8)
k.cut("z", -10, -11.2, 1.8)
k.cut("z", 24, 0, 6.0)
k.cut("x", -12, 17, 3.0)
k.cut("x", 12, 17, 3.0)
k.door(-20, 7.4, 1.8, 90, "West door", style=RELAY_DOOR)
k.door(20, 5.0, 1.8, 90, "East door", style=RELAY_DOOR)
k.door(-11.2, -10, 1.8, 0, "North door", style=RELAY_DOOR)
SPAWNS = {"handler": (-90, 0.05, 8), "rook": (90, 0.05, 8), "independent": (0, 0.05, 76)}

k.solid(-20.3, -10.3, 20.3, 10.3)
for rect in ((-12.2, 10, -11.8, 15.5), (-12.2, 18.5, -11.8, 24.2), (11.8, 10, 12.2, 15.5), (11.8, 18.5, 12.2, 24.2)):
    k.solid(*rect)
k.interiors.append((-20.2, -10.2, 20.2, 10.2))

# --- ground ----------------------------------------------------------------------------
GX0, GX1, GZ0, GZ1 = -84, 84, -56, 70
for x0, x1, z0, z1 in ((GX0, -20.15, GZ0, GZ1), (20.15, GX1, GZ0, GZ1), (-20.15, 20.15, GZ0, -10.15), (-20.15, -12.15, 10.15, GZ1), (12.15, 20.15, 10.15, GZ1),
                      (-12.15, 12.15, 24.15, GZ1)):
    k.slab(x0, x1, z0, z1, "relay_floor", step=10)
k.slab(-96, -84.15, -4, 20, "relay_floor", step=10)          # west access road
k.slab(84.15, 96, -4, 20, "relay_floor", step=10)            # east access road
k.slab(-84, 84, 70.15, 82, "relay_floor", step=10)           # south access road
k.flat(-84, 84, 70.3, 82, "asphalt", y=0.016, step=10)
k.flat(-96, -84, -4, 20, "asphalt", y=0.016)
k.flat(84, 96, -4, 20, "asphalt", y=0.016)
k.flat(-8, 8, 24.3, 70, "asphalt", y=0.014, step=10)          # the drive
k.flat(-84, -12.3, 6, 10, "asphalt", y=0.014, step=10)        # west track
k.flat(12.3, 84, 6, 10, "asphalt", y=0.014, step=10)          # east track
k.flat(-14, 14, -56, -10.3, "asphalt", y=0.014, step=10)      # north yard
k.flat(-70, -30, 28, 58, "asphalt", y=0.014, step=10)         # depot apron
k.flat(32, 72, 28, 58, "asphalt", y=0.014, step=10)           # fuel apron
for x in (-1.2, 1.2):
    k.art(0.1, 0.02, 45, x, 0.03, 47, "paper")

# --- perimeter -----------------------------------------------------------------------------
k.wall(-84, -56, 84, -56, "brick", height=3.2)
k.wall(-84, 70, 84, 70, "brick", doors=[(0, 8)], height=3.2)
k.wall(-84, -56, -84, 70, "brick", doors=[(8, 3.2)], height=3.2)
k.wall(84, -56, 84, 70, "brick", doors=[(8, 3.2)], height=3.2)
for x0, z0, x1, z1 in ((-96, -4, -84, -4), (-96, 20, -84, 20), (84, -4, 96, -4), (84, 20, 96, 20)):
    k.wall(x0, z0, x1, z1, "stone", height=1.3)
k.wall(-96, -4, -96, 20, "stone", height=1.3)
k.wall(96, -4, 96, 20, "stone", height=1.3)
k.wall(-84, 82, 84, 82, "stone", height=1.3)
k.wall(-84, 70, -84, 82, "stone", height=1.3)
k.wall(84, 70, 84, 82, "stone", height=1.3)
k.sign("RELAY STATION 7", 0, 3.0, 69.8, 52, turn=[0, 3.14159, 0])
k.sign("WEST ACCESS", -83.8, 3.0, 8, 34, turn=[0, 1.5708, 0])
k.sign("EAST ACCESS", 83.8, 3.0, 8, 34, turn=[0, -1.5708, 0])

# --- lamp posts (kept off the hall's roof) -------------------------------------------------------
posts = [(-12, 76), (12, 76), (-40, 76), (40, 76), (-70, 76), (70, 76), (-12, 62), (12, 62), (-12, 48), (12, 48), (-12, 34), (12, 34),
         (-24, 28), (24, 28), (-24, 14), (24, 14), (-26, -2), (26, -2), (-26, 4), (26, 4), (-90, 2), (-90, 14), (90, 2), (90, 14),
         (-50, 22), (50, 22), (-50, 6), (-60, 34), (-40, 54), (-60, 54), (40, 34), (60, 34), (40, 54), (60, 62),
         (-40, -2), (-40, -30), (40, -20), (50, 14), (-26, -16), (26, -16), (-8, -16), (8, -16), (-28, -38), (28, -38), (0, -50), (-60, -40), (60, -40), (-70, 14)]
for x, z in posts:
    k.put("lamp_post", x, z)

# --- south: gate booth ----------------------------------------------------------------------------
k.room(14, 62, 20, 68.4, "plaster", doors={"w": [(65, 1.2)]}, height=3.0, floor="linen")
k.door(14, 65, 1.2, 90, "Gate booth", style=WOOD_DOOR)
k.block(1.4, 0.9, 0.6, 18, 0.45, 67.5, "wood"); k.art(0.6, 0.04, 0.4, 18, 0.92, 67.5, "paper")
k.job("Photograph the gate roster", "Photograph the roster", [18, 1.0, 67.4], 2.0)
k.lamp(17, 2.6, 65, 5.0, 1.6, "warm")
k.put("sedan", -6, 56); k.put("sedan", 6, 40)

# --- vehicle depot (south-west) ------------------------------------------------------------------------
k.room(-70, 28, -34, 50, "relay_wall", doors={"s": [(-52, 5.0)], "e": [(39, 1.8)]}, height=4.4, floor="relay_floor", roof_color="relay_trim")
k.door(-52, 50, 5.0, 0, "Depot bay", key="yard", style=STEEL_DOOR)
k.door(-34, 39, 1.8, 90, "Depot side door", style=RELAY_DOOR)
k.put("truck_box", -62, 33); k.put("van", -46, 36); k.put("tank", -66, 46)
for x, z in ((-56, 46), (-40, 45), (-40, 31)):
    k.put("pallet", x, z)
k.put("shelving", -69.3, 40)
k.block(1.6, 0.9, 0.6, -52, 0.45, 29.6, "steel"); k.art(0.6, 0.04, 0.4, -52, 0.92, 29.6, "paper")
k.job("Read the depot manifest", "Read the manifest", [-52, 1.0, 29.7], 2.0)
k.lamp(-60, 4.0, 40, 9.0, 1.6, "warm"); k.lamp(-44, 4.0, 40, 9.0, 1.6, "warm")

# --- fuel depot (south-east) --------------------------------------------------------------------------------------
for x, z in ((38, 36), (38, 42), (38, 48), (44, 36), (44, 42), (44, 48)):
    k.put("tank", x, z)
k.put("truck_box", 50, 52)
k.room(56, 40, 68, 52, "relay_wall", doors={"w": [(46, 1.8)]}, height=3.4, floor="relay_floor", roof_color="relay_trim")
k.door(56, 46, 1.8, 90, "Pump house", key="pump", style=STEEL_DOOR)
k.block(1.4, 0.9, 0.6, 62, 0.45, 50.5, "steel"); k.art(0.6, 0.04, 0.4, 62, 0.92, 50.5, "paper")
k.job("Fiddle the fuel pump log", "Alter the log", [62, 1.0, 50.4], 2.5)
k.lamp(62, 3.2, 46, 7.0, 1.5, "amber")
k.wall(32, 30, 72, 30, "steel", doors=[(36, 4)], height=1.1, thickness=0.2)
k.wall(72, 30, 72, 58, "steel", height=1.1, thickness=0.2)

# --- west: barracks and cable hut -----------------------------------------------------------------------------------
k.room(-74, -26, -46, -10, "relay_wall", doors={"s": [(-60, 1.8)], "e": [(-18, 1.8)]}, height=3.6, floor="relay_floor", roof_color="relay_trim")
k.door(-60, -10, 1.8, 0, "Barracks", style=RELAY_DOOR)
k.door(-46, -18, 1.8, 90, "Barracks east door", style=RELAY_DOOR)
for z in (-24, -20, -16):
    k.put("lounge_sofa", -71, z)
k.put("coffee_table", -66, -22); k.put("shelving", -73.3, -13)
k.put("kitchen_counter", -48.6, -24)
k.block(1.6, 0.9, 0.6, -58, 0.45, -24.8, "steel"); k.art(0.6, 0.04, 0.4, -58, 0.92, -24.8, "paper")
k.job("Bug the barracks radio", "Plant the bug", [-58, 1.0, -24.7], 2.5)
k.lamp(-62, 3.3, -18, 8.0, 1.5, "warm")
k.room(-60, -2, -46, 14, "relay_wall", doors={"e": [(6, 1.8)]}, height=3.4, floor="relay_floor", roof_color="relay_trim")
k.door(-46, 6, 1.8, 90, "Cable hut", key="bunker", style=STEEL_DOOR)
for z in (-0, 4, 8, 12):
    k.put("server_case", -58, z)
k.put("side_desk", -50, 0.5)
k.lamp(-53, 3.2, 6, 7.5, 1.4, "cool")
# dishes in the field
for x, z in ((-74, 24), (-62, 18), (-74, 4)):
    k.block(1.2, 1.2, 1.2, x, 0.6, z, "steel")
    k.art(5.0, 0.3, 5.0, x, 2.6, z, "pipe", tilt_x=0.5)
    k.art(0.25, 1.6, 0.25, x, 1.9, z, "steel")
k.job("Tap the dish feed", "Tap the feed", [-74, 1.3, 25.0], 3.0)

# --- east: generator hall and transformer yard -------------------------------------------------------------------------
k.room(32, -10, 58, 10, "relay_wall", doors={"w": [(4, 2.0)], "s": [(48, 2.0)]}, height=4.0, floor="relay_floor", roof_color="relay_trim")
k.door(32, 4, 2.0, 90, "Generator hall", key="yard", style=STEEL_DOOR)
k.door(48, 10, 2.0, 0, "Generator hall south", style=RELAY_DOOR)
k.put("tank", 40, -6); k.put("tank", 47, -6); k.put("tank", 54, -6)
k.put("workbench_x", 38, 3); k.put("server_case", 56, 2); k.put("server_case", 56, 6)
k.block(1.6, 0.9, 0.6, 44, 0.45, 8.6, "steel"); k.art(0.6, 0.04, 0.4, 44, 0.92, 8.6, "paper")
k.job("Read the generator log", "Read the log", [44, 1.0, 8.5], 3.0)
k.lamp(40, 3.6, 0, 8.5, 1.5, "amber"); k.lamp(52, 3.6, 0, 8.5, 1.5, "amber")
k.wall(62, -22, 80, -22, "steel", height=2.4, thickness=0.15)
k.wall(62, 2, 80, 2, "steel", doors=[(71, 3)], height=2.4, thickness=0.15)
k.wall(62, -22, 62, 2, "steel", height=2.4, thickness=0.15)
k.wall(80, -22, 80, 2, "steel", height=2.4, thickness=0.15)
for x, z in ((68, -16), (74, -16), (68, -8), (74, -8)):
    k.block(2.2, 2.6, 1.8, x, 1.3, z, "relay_rack")
k.put("dumpster", 78, 12)

# --- north: the mast field and the operations bunker ----------------------------------------------------------------------
for x, z in ((-52, -46), (-26, -48), (26, -48), (52, -46)):
    k.block(0.9, 30.0, 0.9, x, 15.0, z, "steel")
    k.art(0.35, 0.35, 0.35, x, 30.2, z, "signal", glow=True)
    k.art(3.0, 0.2, 0.2, x, 24, z, "steel"); k.art(0.2, 0.2, 3.0, x, 18, z, "steel")
k.room(-14, -40, 14, -22, "relay_wall", doors={"s": [(0, 2.2)]}, height=3.8, floor="relay_floor", roof_color="relay_trim")
k.door(0, -22, 2.2, 0, "Bunker", key="bunker", style=STEEL_DOOR)
for x in (-9, -5, -1, 3, 7, 11):
    k.put("server_case", x, -38.5)
k.put("side_desk", -9, -26); k.put("side_desk", 8, -26); k.put("workbench_x", -12.6, -32)
k.block(1.6, 0.9, 0.6, 12, 0.45, -33, "steel"); k.art(0.6, 0.04, 0.4, 12, 0.92, -33, "paper")
k.job("Splice the backup trunk", "Splice the trunk", [12, 1.0, -33.0], 3.5)
k.lamp(-6, 3.5, -30, 9.0, 1.6, "cool"); k.lamp(6, 3.5, -30, 9.0, 1.6, "cool")
k.put("dumpster", -20, -22); k.put("pallet", 20, -24)

# --- cupboards ---------------------------------------------------------------------------------------------------------------
def cupboard(x, z):
    k.block(0.9, 2.0, 0.6, x, 1.0, z, "gunmetal")
    k.art(0.03, 1.8, 0.03, x, 1.0, z + 0.31, "night")
    k.art(0.04, 0.18, 0.05, x - 0.12, 1.05, z + 0.33, "brass")
    k.art(0.04, 0.18, 0.05, x + 0.12, 1.05, z + 0.33, "brass")
    k.art(0.5, 0.12, 0.02, x, 1.75, z + 0.31, "amber")
    k.stash(x, z)

cupboard(-66, 50.45)
cupboard(-40, -9.55)
cupboard(40, 10.45)
cupboard(-70, -55.55)
cupboard(66, -55.55)

for x, z in ((0, 56), (-40, 20), (40, 22), (-30, -22), (30, -30), (-76, 12), (76, 12)):
    k.supply(x, z)

# --- people --------------------------------------------------------------------------------------------------------------------
G = [
    ("GuardGateS", [(-5, 64), (5, 64)], None, None),
    ("GuardDriveA", [(-9.5, 36), (-9.5, 56)], None, None),
    ("GuardDriveB", [(9.5, 36), (9.5, 56)], None, None),
    ("GuardCaptain", [(-9, 29), (9, 29)], "heavy", [("yard", "Depot and generator")]),
    ("GuardDepot", [(-62, 40), (-44, 40)], None, [("bunker", "Cable hut and bunker")]),
    ("GuardFuel", [(36, 60), (66, 60)], None, [("pump", "Pump house")]),
    ("GuardPump", [(58, 44), (66, 44)], None, None),
    ("GuardWestField", [(-30, -4), (-30, 18)], None, None),
    ("GuardCable", [(-66, 0), (-66, 14)], None, None),
    ("GuardBarracks", [(-70, -18), (-50, -18)], None, None),
    ("GuardEastField", [(24, -8), (24, 12)], None, None),
    ("GuardGenerator", [(40, -2), (54, -2)], None, None),
    ("GuardTransformer", [(66, -12), (78, -12)], None, None),
    ("GuardMastA", [(-40, -34), (-40, -48)], None, None),
    ("GuardMastB", [(40, -34), (40, -48)], None, None),
    ("GuardBunker", [(-10, -35), (10, -35)], "heavy", None),
    ("GuardPerimN", [(-70, -52), (70, -52)], None, None),
    ("GuardPerimW", [(-78, -40), (-78, 50)], None, None),
    ("GuardPerimE", [(82, -40), (82, 50)], None, None),
    ("GuardGateW", [(-80, 14), (-80, 22)], None, None),
    ("GuardGateE", [(80, 14), (80, 22)], None, None),
    ("GuardRoadS", [(-60, 73), (-14, 73)], None, None),
]
for name, patrol, kind, keys in G:
    k.guard(name, patrol[0], patrol, kind, keys)

C = [
    ("Gatekeeper", 17, 64, 270, [0.07, 0.07, 0.09], "clerk", "Papers, please. Joking."),
    ("Mechanic", -50, 44, 180, [0.35, 0.4, 0.45], "clerk", "That truck has seen better days."),
    ("Driver", -42, 34, 90, [0.13, 0.16, 0.26], "clerk", "Waiting on a pallet. Always."),
    ("Pumper", 52, 54, 0, [0.35, 0.4, 0.45], "clerk", "Do not smoke near the tanks."),
    ("Technician", -53, 12, 180, [0.6, 0.6, 0.57], "clerk", "Signal is fine. Mostly."),
    ("Sleeper", -70, -23, 90, [0.3, 0.25, 0.17], "guest", "Ten more minutes..."),
    ("Engineer", 50, 5, 0, [0.6, 0.6, 0.57], "clerk", "Generator three keeps coughing."),
    ("Mast crew", -30, -40, 180, [0.9, 0.5, 0.1], "clerk", "Do not stand under the mast."),
]
for c in C:
    k.civilian(*c)

# --- cameras -----------------------------------------------------------------------------------------------------------------------
def pole_camera(name, x, z, target, phase=0.0):
    k.block(0.2, 3.1, 0.2, x, 1.55, z, "dark")
    k.camera(name, (x, 3.0, z + 0.25), target, phase)

pole_camera("CCTV-GATE", -14, 66, (-4, 0, 52))
pole_camera("CCTV-YARD", 16, 28, (6, 0, 16), 1.4)
pole_camera("CCTV-DEPOT", -34, 27, (-48, 0, 20), 0.7)
pole_camera("CCTV-FUEL", 34, 27, (48, 0, 38), 2.0)
pole_camera("CCTV-MASTS", 18, -19, (0, 0, -8), 1.1)

k.finish(spawn=SPAWNS["independent"])
