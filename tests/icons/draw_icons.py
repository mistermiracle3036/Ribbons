"""Draft icons for REQUESTS 2026 (kanto_ribbons series ribbons and marks).

Desk kr-series-ribbons-2026 Q3, developer: "The owner draws (owner's pick)" -- three-grey style,
one sheet to pick from. This draws every new cell as FRAME + EMBLEM in the same greys as
ribbons.png (outline 16, shade 96, fill 176) and writes:
  new_icons.png   -- 16px cells, greyscale, in ENTRIES order (what would be appended to ribbons.png)
  sheet.png       -- the existing 39 and the new ones, tinted the way main.lua tints them on
                     Gen 2 (multiply by the entry's colour), on the list's paper, 6x, labelled.
Usage: python draw_icons.py <repo> <outdir>
Nothing here is shipped until the developer picks.
"""
import subprocess, sys, os
from PIL import Image, ImageDraw

G = {"#": 16, "o": 96, "+": 176}

FRAMES = {
 "rosette": ("""
.....######.....
...##++++++##...
..#++++++++++#..
.#++++++++++++#.
.#++++++++++++#.
#++++++++++++++#
#++++++++++++++#
#++++++++++++++#
#++++++++++++++#
.#++++++++++++#.
.#++++++++++++#.
..#++++++++++#..
...##o#..#o##...
....#o#..#o#....
...#oo#..#oo#...
...####..####...
""", (4, 3)),
 "medal": ("""
...##......##...
...#o#....#o#...
....#o#..#o#....
.....#o##o#.....
....########....
...#++++++++#...
..#++++++++++#..
.#++++++++++++#.
.#++++++++++++#.
.#++++++++++++#.
.#++++++++++++#.
.#++++++++++++#.
..#++++++++++#..
...#++++++++#...
....########....
................
""", (4, 6)),
 "mark": ("""
................
..############..
.#oooooooooooo#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
.#o++++++++++o#.
..#o++++++++o#..
...#oo++++oo#...
....##oooo##....
......####......
................
""", (4, 3)),
}

E = {}
def em(name, s):
    E[name] = [r for r in s.strip("\n").split("\n")]

# --- weekday faces (rosette, 8x6) ---
em("alert", """
........
.##..##.
.##..##.
........
..####..
........""")
em("shock", """
.#....#.
.##..##.
........
...##...
..#..#..
...##...""")
em("downcast", """
##....##
.##..##.
........
........
..####..
.#....#.""")
em("careless", """
........
.##..#..
.....##.
........
.######.
....oo..""")
em("relax", """
........
##....##
........
.#....#.
..####..
........""")
em("snooze", """
....###.
.....#..
....###.
##.##...
........
..###...""")
em("smile", """
........
.##..##.
........
#......#
.#....#.
..####..""")
em("paw", """
#.#..#.#
........
..####..
.######.
.######.
..####..""")
# --- battle facilities (medal, 8x7) ---
em("tower", """
...##...
..####..
...##...
...##...
..####..
..####..
.######.""")
em("tower_great", """
#..##..#
..####..
...##...
#..##..#
..####..
..####..
.######.""")
em("tower_double", """
.#....#.
###..###
.#....#.
.#....#.
###..###
###..###
########""")
em("tower_multi", """
.##..##.
.##..##.
........
.##..##.
.##..##.
........
########""")
em("tower_pair", """
.##..##.
.##..##.
........
.######.
#.#..#.#
..#..#..
.#....#.""")
em("globe", """
..####..
.#o#o##.
#oo#oo.#
########
#.oo#oo#
.##o#o#.
..####..""")
em("tree", """
..####..
.######.
########
.######.
...##...
...##...
..####..""")
em("tree_master", """
..####..
.#o##o#.
###o####
.#o##o#.
...##...
...##...
..####..""")
em("tower_master", """
.#.##.#.
.######.
...##...
..####..
..#oo#..
..####..
.######.""")
em("swords", """
#......#
.#....#.
..#..#..
...##...
...##...
..#..#..
.#....#.""")
em("swords_star", """
#..##..#
.#.##.#.
..#..#..
...##...
...##...
..#..#..
.#....#.""")
em("ring", """
#......#
.######.
.#....#.
.#.##.#.
.#....#.
.######.
#......#""")
em("dumbbell", """
........
##....##
##....##
########
##....##
##....##
........""")
em("chevrons", """
...##...
..#..#..
.#.##.#.
#.#..#.#
.#....#.
#......#
........""")
# --- region letters (medal) ---
em("L_S", """
..####..
.##.....
.##.....
..###...
....##..
....##..
.####...""")
em("L_H", """
.##..##.
.##..##.
.##..##.
.######.
.##..##.
.##..##.
.##..##.""")
em("L_K", """
.##..##.
.##.##..
.####...
.###....
.####...
.##.##..
.##..##.""")
em("L_A", """
...##...
..####..
.##..##.
.##..##.
.######.
.##..##.
.##..##.""")
em("L_G", """
..####..
.##..##.
.##.....
.##.###.
.##..##.
.##..##.
..####..""")
em("L_P", """
.#####..
.##..##.
.##..##.
.#####..
.##.....
.##.....
.##.....""")
# --- contest categories (rosette 8x6; medal pads a row) ---
em("cool", """
....###.
...###..
..#####.
...###..
..###...
.##.....""")
em("beauty", """
...##...
.##oo##.
.#o##o#.
.##oo##.
...##...
..##....""")
em("cute", """
.##..##.
########
########
.######.
..####..
...##...""")
em("smart", """
.##..##.
#..##..#
#..##..#
#..##..#
#..##..#
.##..##.""")
em("tough", """
..####..
.#o#o##.
#o#o#o##
#######.
.#####..
..###...""")
em("star", """
...##...
...##...
########
.######.
..####..
.##..##.
.#....#.""")
em("star_twinkle", """
#..##..#
...##...
.######.
..####..
.##..##.
.#....#.
#......#""")
# --- event ribbons (rosette 8x6) ---
em("palette", """
..#####.
.#.##..#
#..##.#.
#.....#.
.#..##..
..###...""")
em("waves", """
........
.##..##.
#..##..#
........
.##..##.
#..##..#""")
em("mountain", """
...#....
..###...
..####..
.######.
.######.
########""")
em("bird", """
........
##....##
.##..##.
..####..
...##...
........""")
em("flag", """
#######.
#.#.#.#.
#######.
#.......
#.......
#.......""")
em("globe6", """
..####..
.#.#.##.
########
#.#.#..#
.##.#.#.
..####..""")
em("disc", """
..####..
.#....#.
#..##..#
#..##..#
.#....#.
..####..""")
em("ball", """
..####..
.######.
###..###
#..##..#
.#....#.
..####..""")
em("bow", """
##....##
#.#..#.#
#..##..#
#..##..#
#.#..#.#
##....##""")
em("cake", """
..#.#.#.
..#.#.#.
.#######
.#.....#
.#######
.#######""")
em("gift", """
.##..##.
..####..
########
#..##..#
#..##..#
########""")
em("shell", """
...##...
..#oo#..
.#o##o#.
#o#oo#o#
#o#oo#o#
.######.""")
em("shooting", """
.....#..
....###.
##...#..
..##....
....##..
........""")
em("ticket", """
########
#.#....#
..#.##..
..#.##..
#.#....#
########""")
em("cup", """
.######.
#.####.#
.#.##.#.
..####..
...##...
..####..""")
em("pin", """
...##...
..#..#..
..#..#..
...##...
...##...
...#....""")
em("star6", """
...##...
...##...
########
.######.
.##..##.
##....##""")
em("crown6", """
#..##..#
##.##.##
########
########
.######.
........""")
em("diamond", """
..####..
.#.##.#.
########
.#....#.
..#..#..
...##...""")
em("rings", """
........
.##..##.
#..##..#
#..##..#
.##..##.
........""")
# --- marks (badge, 8x8) ---
for name, s in {
 "m_lunch": "...##...|.#.##.#.|..####..|########|..####..|.#.##.#.|...##...|........",
 "m_sleepy": "..###...|.##.....|##......|##......|##......|.##.....|..###...|........",
 "m_dusk": "........|#..##..#|..####..|.######.|########|........|########|........",
 "m_dawn": "...##...|#..##..#|........|..####..|.######.|########|........|########",
 "m_cloudy": "........|...###..|.##ooo#.|#oooooo#|#oooooo#|.######.|........|........",
 "m_rainy": "..###...|.#ooo##.|#oooooo#|.######.|........|.#..#..#|#..#..#.|........",
 "m_stormy": "..###...|.#ooo##.|#oooooo#|.######.|...##...|..##....|...##...|...#....",
 "m_snowy": "...#....|.#.#.#..|..###...|#######.|..###...|.#.#.#..|...#....|........",
 "m_blizzard": "##...#..|..#.###.|.....#..|##......|..#..#..|....###.|##...#..|........",
 "m_dry": "...##...|.#.##...|.#.##.#.|.####.#.|...####.|...##...|...##...|..####..",
 "m_sand": "########|........|.#######|........|..######|........|...#####|........",
 "m_misty": ".oo..oo.|o..oo..o|........|.oo..oo.|o..oo..o|........|.oo..oo.|o..oo..o",
 "m_destiny": ".##.##..|#######.|.#####..|..###...|...#....|....#...|.....#..|......##",
 "m_fishing": "....##..|.....#..|.....#..|.#...#..|.#...#..|.##.##..|..###...|........",
 "m_curry": ".#.#.#..|#.#.#...|........|########|#oooooo#|.#oooo#.|..####..|........",
 "m_uncommon": "........|...##...|..#oo#..|.#oooo#.|..#oo#..|...##...|........|........",
 "m_rare": "...#...#|...#....|..###...|#######.|..###...|...#....|...#..#.|.....###",
 "m_rowdy": "##....##|.##..##.|........|.#....#.|..####..|..#oo#..|..####..|........",
 "m_absent": ".....##.|.......#|.#..#.#.|......#.|........|..###...|........|......#.",
 "m_jittery": "........|.##..##.|.##..##.|........|.#.#.#.#|#.#.#.#.|........|........",
 "m_excited": ".#....#.|###..###|.#....#.|........|.######.|..#oo#..|...##...|........",
 "m_charisma": "......#.|.....###|###...#.|###.###.|........|..####..|........|........",
 "m_calm": "........|........|##...##.|........|........|..###...|........|........",
 "m_intense": "#......#|.##..##.|.##..##.|........|.######.|........|........|........",
 "m_zoned": "........|.##..##.|........|........|..##....|........|........|........",
 "m_joyful": "........|.#....#.|#.#..#.#|........|#......#|.######.|........|........",
 "m_angry": "#......#|.#....#.|..#..#..|.##..##.|........|..####..|.#....#.|........",
 "m_smiley": "........|.#....#.|.#....#.|........|#......#|.######.|........|........",
 "m_teary": "........|.##..##.|........|.o....o.|.o....o.|..####..|.#....#.|........",
 "m_upbeat": "....###.|....#.#.|....#.#.|....#...|..###...|..###...|........|........",
 "m_peeved": "........|.##..##.|.#o..#o.|........|...###..|........|........|........",
 "m_intellect": "........|.##..##.|#..##..#|.##..##.|........|..####..|........|........",
 "m_ferocious": "#......#|.##..##.|........|########|#.#..#.#|........|........|........",
 "m_crafty": "........|.##..##.|.....##.|........|....##..|.####...|........|........",
 "m_scowling": ".######.|.##..##.|........|........|..####..|.#....#.|........|........",
 "m_kindly": "........|.##..##.|........|........|.#....#.|..####..|........|........",
 "m_flustered": "........|.##..##.|........|oo....oo|...##...|..#..#..|........|........",
 "m_pumped": "...###..|..#####.|..####..|...##...|...##...|...##...|........|........",
 "m_zero": "........|.######.|##....#.|##....#.|.######.|........|........|........",
 "m_prideful": "........|##..##..|........|......##|.....##.|..###...|........|........",
 "m_unsure": "..####..|.#....#.|.....#..|....#...|...#....|........|...#....|........",
 "m_humble": "........|........|.##..##.|........|...##...|........|........|........",
 "m_thorny": "#..#..#.|.#.#.#..|..###...|########|..###...|.#.#.#..|#..#..#.|........",
 "m_vigor": "...#....|..##..#.|..###.#.|.######.|.##oo##.|.#oooo#.|..####..|........",
 "m_slump": "...##...|...##...|...##...|#..##..#|.#.##.#.|..####..|...##...|........",
 "m_itemfinder": "#......#|.#....#.|..#..#..|...##...|...##...|..####..|........|........",
 "m_partner": ".##..##.|########|########|.######.|..####..|...##...|........|........",
 "m_gourmand": "#.#.#.#.|#.#.#.#.|###.#.#.|.#..###.|.#...#..|.#...#..|.#...#..|........",
 "m_alpha": "...##...|..####..|.##..##.|.######.|.##..##.|.##..##.|........|........",
 "m_mightiest": "#..##..#|##.##.##|########|########|.######.|........|........|........",
 "m_titan": "########|########|...##...|...##...|...##...|...##...|........|........",
 "m_jumbo": "#......#|##....##|........|........|##....##|#......#|........|........",
 "m_mini": "........|........|........|...##...|...##...|........|........|........",
}.items():
    E[name] = s.split("|")

BRONZE, SILVER, GOLD, PURPLE = (190, 120, 70), (185, 195, 205), (235, 190, 70), (205, 145, 240)
RED, BLUE, PINK, GREEN, YELLOW = (215, 90, 90), (95, 150, 235), (240, 140, 175), (120, 200, 120), (240, 215, 90)

# (id, label, frame, emblem, colour, group)
ENTRIES = [
 ("ALERT", "Alert", "rosette", "alert", (240, 150, 90), 1),
 ("SHOCK", "Shock", "rosette", "shock", (240, 215, 90), 1),
 ("DOWNCAST", "Downcast", "rosette", "downcast", (120, 150, 220), 1),
 ("CARELESS", "Careless", "rosette", "careless", (215, 90, 90), 1),
 ("RELAX", "Relax", "rosette", "relax", (120, 200, 160), 1),
 ("SNOOZE", "Snooze", "rosette", "snooze", (170, 140, 220), 1),
 ("SMILE", "Smile", "rosette", "smile", (240, 140, 175), 1),
 ("FOOTPRINT", "Footprint", "rosette", "paw", (195, 165, 120), 2),
 ("ABILITY", "Ability", "medal", "tower", BRONZE, 3),
 ("GREAT_ABILITY", "Great Ability", "medal", "tower_great", SILVER, 3),
 ("DOUBLE_ABILITY", "Double Ability", "medal", "tower_double", GOLD, 3),
 ("MULTI_ABILITY", "Multi Ability", "medal", "tower_multi", (120, 200, 120), 3),
 ("PAIR_ABILITY", "Pair Ability", "medal", "tower_pair", (240, 140, 175), 3),
 ("WORLD_ABILITY", "World Ability", "medal", "globe", (95, 180, 220), 3),
 ("TREE_GREAT", "Tree Great", "medal", "tree", (120, 190, 110), 3),
 ("TREE_MASTER", "Tree Master", "medal", "tree_master", PURPLE, 3),
 ("TOWER_MASTER", "Tower Master", "medal", "tower_master", PURPLE, 3),
 ("SKILLFUL_BATTLER", "Skillful Battler", "medal", "swords", SILVER, 3),
 ("EXPERT_BATTLER", "Expert Battler", "medal", "swords_star", GOLD, 3),
 ("ROYAL_MASTER", "Battle Royal Mstr", "medal", "ring", (225, 120, 185), 3),
 ("SINNOH_CHAMPION", "Sinnoh Champion", "medal", "L_S", (150, 160, 230), 4),
 ("HOENN_CHAMPION", "Hoenn Champion", "medal", "L_H", (110, 190, 140), 4),
 ("KALOS_CHAMPION", "Kalos Champion", "medal", "L_K", (110, 160, 230), 4),
 ("ALOLA_CHAMPION", "Alola Champion", "medal", "L_A", (240, 170, 90), 4),
 ("GALAR_CHAMPION", "Galar Champion", "medal", "L_G", (215, 100, 110), 4),
 ("PALDEA_CHAMPION", "Paldea Champion", "medal", "L_P", (200, 120, 200), 4),
]
for cat, emb in (("COOL", "cool"), ("BEAUTY", "beauty"), ("CUTE", "cute"), ("SMART", "smart"), ("TOUGH", "tough")):
    for rk, col in (("", BRONZE), ("_GREAT", SILVER), ("_ULTRA", GOLD), ("_MASTER", PURPLE)):
        # ids SC_<CAT>[_RANK]: "COOL_SUPER" etc. already name the Gen 3 Super ranks
        ENTRIES.append(("SC_" + cat + rk, (cat.title() + " Sup" + rk.replace("_", " ").title()).strip(), "rosette", emb, col, 5))
for cat, emb, col in (("COOL", "cool", RED), ("BEAUTY", "beauty", BLUE), ("CUTE", "cute", PINK),
                      ("SMART", "smart", GREEN), ("TOUGH", "tough", YELLOW)):
    ENTRIES.append(("MASTER_" + cat, cat.title() + " Master 6", "medal", emb, col, 5))
ENTRIES += [
 ("CONTEST_STAR", "Contest Star", "medal", "star", (240, 200, 90), 5),
 ("TWINKLING_STAR", "Twinkling Star", "medal", "star_twinkle", (235, 160, 215), 5),
 ("TRAINING", "Training", "medal", "dumbbell", (215, 120, 90), 6),
 ("MASTER_RANK", "Master Rank", "medal", "chevrons", (150, 120, 220), 6),
 ("ARTIST", "Artist", "rosette", "palette", (235, 150, 200), 7),
 ("MARINE", "Marine", "rosette", "waves", (90, 160, 230), 7),
 ("LAND", "Land", "rosette", "mountain", (180, 150, 100), 7),
 ("SKY", "Sky", "rosette", "bird", (140, 200, 240), 7),
 ("COUNTRY", "Country", "rosette", "flag", (220, 110, 110), 7),
 ("WORLD", "World", "rosette", "globe6", (95, 180, 130), 7),
 ("RECORD", "Record", "rosette", "disc", (170, 170, 190), 7),
 ("CLASSIC", "Classic", "rosette", "ball", (215, 90, 90), 7),
 ("PREMIER", "Premier", "rosette", "bow", (230, 230, 235), 7),
 ("BIRTHDAY", "Birthday", "rosette", "cake", (240, 170, 200), 7),
 ("SPECIAL", "Special", "rosette", "gift", (150, 200, 120), 7),
 ("SOUVENIR", "Souvenir", "rosette", "shell", (240, 190, 150), 7),
 ("WISHING", "Wishing", "rosette", "shooting", (240, 225, 120), 7),
 ("EVENT", "Event", "rosette", "ticket", (230, 140, 90), 7),
 ("BATTLE_CHAMPION", "Battle Champion", "rosette", "cup", (215, 90, 90), 7),
 ("REGIONAL_CHAMPION", "Regional Champ", "rosette", "pin", (95, 150, 235), 7),
 ("NATIONAL_CHAMPION", "National Champ", "rosette", "star6", (235, 190, 70), 7),
 ("WORLD_CHAMPION", "World Champion", "rosette", "crown6", (205, 145, 240), 7),
 ("ONCE_IN_A_LIFETIME", "Once in a Life", "rosette", "diamond", (160, 220, 230), 7),
 ("PARTNER", "Partner", "rosette", "rings", (240, 160, 120), 7),
]
MARKS = [
 ("LUNCHTIME", "m_lunch", (240, 200, 90)), ("SLEEPY_TIME", "m_sleepy", (130, 130, 210)),
 ("DUSK", "m_dusk", (235, 140, 90)), ("DAWN", "m_dawn", (240, 170, 190)),
 ("CLOUDY", "m_cloudy", (180, 190, 205)), ("RAINY", "m_rainy", (100, 150, 225)),
 ("STORMY", "m_stormy", (150, 130, 200)), ("SNOWY", "m_snowy", (190, 225, 240)),
 ("BLIZZARD", "m_blizzard", (160, 200, 235)), ("DRY", "m_dry", (220, 170, 90)),
 ("SANDSTORM", "m_sand", (205, 175, 120)), ("MISTY", "m_misty", (220, 170, 230)),
 ("DESTINY", "m_destiny", (220, 90, 110)), ("FISHING", "m_fishing", (95, 165, 225)),
 ("CURRY", "m_curry", (225, 160, 70)), ("UNCOMMON", "m_uncommon", (120, 200, 160)),
 ("RARE", "m_rare", (240, 210, 100)),
 ("ROWDY", "m_rowdy", (220, 110, 90)), ("ABSENT_MINDED", "m_absent", (180, 180, 220)),
 ("JITTERY", "m_jittery", (230, 210, 110)), ("EXCITED", "m_excited", (240, 150, 100)),
 ("CHARISMATIC", "m_charisma", (230, 150, 210)), ("CALMNESS", "m_calm", (140, 200, 220)),
 ("INTENSE", "m_intense", (210, 100, 100)), ("ZONED_OUT", "m_zoned", (190, 190, 190)),
 ("JOYFUL", "m_joyful", (240, 190, 100)), ("ANGRY", "m_angry", (220, 80, 80)),
 ("SMILEY", "m_smiley", (240, 200, 120)), ("TEARY", "m_teary", (130, 170, 230)),
 ("UPBEAT", "m_upbeat", (150, 210, 130)), ("PEEVED", "m_peeved", (200, 140, 110)),
 ("INTELLECTUAL", "m_intellect", (120, 170, 210)), ("FEROCIOUS", "m_ferocious", (200, 90, 90)),
 ("CRAFTY", "m_crafty", (170, 130, 200)), ("SCOWLING", "m_scowling", (180, 120, 120)),
 ("KINDLY", "m_kindly", (240, 170, 190)), ("FLUSTERED", "m_flustered", (240, 140, 160)),
 ("PUMPED_UP", "m_pumped", (235, 130, 80)), ("ZERO_ENERGY", "m_zero", (170, 175, 185)),
 ("PRIDEFUL", "m_prideful", (225, 185, 90)), ("UNSURE", "m_unsure", (175, 175, 210)),
 ("HUMBLE", "m_humble", (180, 200, 170)), ("THORNY", "m_thorny", (130, 180, 110)),
 ("VIGOR", "m_vigor", (240, 120, 70)), ("SLUMP", "m_slump", (130, 140, 190)),
 ("ITEMFINDER", "m_itemfinder", (200, 170, 110)), ("PARTNER_MARK", "m_partner", (240, 150, 170)),
 ("GOURMAND", "m_gourmand", (225, 175, 110)), ("ALPHA", "m_alpha", (215, 90, 90)),
 ("MIGHTIEST", "m_mightiest", (235, 190, 70)), ("TITAN", "m_titan", (160, 140, 120)),
 ("JUMBO", "m_jumbo", (120, 190, 150)), ("MINI", "m_mini", (150, 200, 230)),
]
for mid, emb, col in MARKS:
    ENTRIES.append(("MARK_" + mid, mid.replace("_", " ").title(), "mark", emb, col, 8))


def draw(frame, emblem):
    rows, (ox, oy) = FRAMES[frame]
    rows = rows.strip("\n").split("\n")
    em_rows = E[emblem]
    if frame == "medal" and len(em_rows) == 6:
        em_rows = em_rows + ["........"]
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y, r in enumerate(rows):
        assert len(r) == 16, (frame, y, r)
        for x, c in enumerate(r):
            if c in G:
                img.putpixel((x, y), (G[c], G[c], G[c], 255))
    for y, r in enumerate(em_rows):
        assert len(r) == 8, (emblem, y, r)
        for x, c in enumerate(r):
            if c in G:
                img.putpixel((ox + x, oy + y), (G[c], G[c], G[c], 255))
    return img


def tint(cell, col):
    t = Image.new("RGBA", cell.size)
    for y in range(cell.size[1]):
        for x in range(cell.size[0]):
            p = cell.getpixel((x, y))
            if p[3]:
                t.putpixel((x, y), (p[0] * col[0] // 255, p[1] * col[1] // 255, p[2] * col[2] // 255, 255))
    return t


def main(repo, outdir):
    os.makedirs(outdir, exist_ok=True)
    strip = Image.new("RGBA", (16 * len(ENTRIES), 16), (0, 0, 0, 0))
    cells = []
    for i, (eid, label, frame, emb, col, grp) in enumerate(ENTRIES):
        c = draw(frame, emb)
        strip.paste(c, (16 * i, 0))
        cells.append((label, c, col, grp))
    strip.save(os.path.join(outdir, "new_icons.png"))

    old = subprocess.check_output(["luajit", "-e",
        'local t=dofile("ribbons.lua"); for i,r in ipairs(t) do local c=r.color or {255,255,255};'
        ' print(r.short:gsub(" ","_")..","..c[1]..","..c[2]..","..c[3]) end'], cwd=repo, text=True).split()
    sheet = Image.open(os.path.join(repo, "ribbons.png")).convert("RGBA")
    existing = []
    for i, row in enumerate(old):
        name, r, g, b = row.split(",")
        existing.append((name.replace("_", " "), sheet.crop((16 * i, 0, 16 * i + 16, 16)), (int(r), int(g), int(b)), 0))

    S, cols, paper = 5, 12, (248, 248, 248)
    cw, ch = 16 * S + 14, 16 * S + 30
    groups = [("Existing 39 (for comparison, unchanged)", existing)]
    names = {1: "1 Weekday", 2: "2 Footprint", 3: "3 Battle facilities", 4: "4 Region Champions",
             5: "5 Later contests", 6: "6 Training / Master Rank", 7: "7 Event ribbons", 8: "8 Marks"}
    for g in range(1, 9):
        groups.append(("NEW group " + names[g], [c for c in cells if c[3] == g]))
    H = 10
    for _, items in groups:
        H += 22 + ((len(items) + cols - 1) // cols) * ch
    W = cols * cw + 20
    im = Image.new("RGB", (W, H), paper)
    d = ImageDraw.Draw(im)
    y = 10
    for title, items in groups:
        d.text((10, y), title, fill=(0, 0, 0)); y += 20
        for i, (label, c, col, _) in enumerate(items):
            x0 = 10 + (i % cols) * cw; y0 = y + (i // cols) * ch
            t = tint(c, col)
            big = t.resize((16 * S, 16 * S), Image.NEAREST)
            im.paste(big, (x0, y0), big)
            im.paste(t, (x0 + 16 * S + 2, y0 + 16 * S - 16), t)  # 1x, actual size
            d.text((x0, y0 + 16 * S + 3), label[:16], fill=(0, 0, 0))
        y += ((len(items) + cols - 1) // cols) * ch + 2
    im.save(os.path.join(outdir, "sheet.png"))
    print(len(ENTRIES), "new cells;", sum(1 for e in ENTRIES if e[5] != 8), "ribbons,",
          sum(1 for e in ENTRIES if e[5] == 8), "marks")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
