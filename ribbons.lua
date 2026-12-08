-- The ribbon catalog. Display data only -- the award rules live in
-- main.lua, one resolver per id, all reachable from syncAll so every
-- ribbon that can be derived from save state applies retroactively.
--
-- Width budget (measured against Font.width, not guessed): both a
-- `short` label and a `description` get 132px, because both are drawn
-- in the same x=24 column -- 16 characters at the font's 8px advance.
-- main.lua clips overruns as a backstop, but nothing here should need
-- clipping.
--
-- The order here IS the icon-sheet cell order. The sheet is ribbons.png
-- at the REPO ROOT, not assets/ -- that was a deliberate move in
-- v0.10.3 and must not be "tidied" back into a subfolder.
--
-- `color` is a GEN 2 ONLY tint, {r, g, b} in 0-255.
--
-- Gold is a CGB game "whose colour is already IN the picture"
-- (src/core/Game2.lua's own words at its render.zones seam): a screen
-- draws in real colour and nothing remaps it afterwards, so the mod can
-- simply choose. The art is greyscale in three values -- outline 16,
-- shade 96, fill 176 -- and a multiply tint turns that into a dark
-- outline, a mid tone and a bright body of one hue, which is exactly the
-- three-tone look the icons were drawn for.
--
-- These are deliberately NOT used on Gen 1, and adding them there would
-- be a mistake worth naming: Gen 1 colour comes from SGB zones this
-- screen INHERITS from the state beneath it, and PaletteFX buckets every
-- pixel into four shades BY RED CHANNEL ALONE. A tint changes the red
-- channel, so it changes which bucket a pixel lands in -- it would
-- corrupt the shading rather than colour it. A per-ribbon recolour was
-- tried on Gen 1 once before and three of six icons collided.
--
-- Hues follow the icon's subject where there is one (heart pink, globe
-- green, bone bone-coloured) and Gen III's own contest colours for the
-- contest ribbons -- COOL is red there, not blue.

-- Group 8 (0.26.6, REQUESTS 2026): the Gen 8/9 marks, appended after the
-- ribbons below in this order (the icon cells follow it). Earned on a wild
-- catch or from save state; the rules live in main.lua ("MARKS"). Each row:
-- id suffix, short, description, detail, colour.
local MARKS = {
  { "LUNCHTIME", "Lunchtime", "Met at midday.", "Caught in the\nmiddle of the day.", { 240, 200, 90 } },
  { "SLEEPY_TIME", "Sleepy-Time", "Met at night.", "Caught in the\ndead of night.", { 130, 130, 210 } },
  { "DUSK", "Dusk", "Met at dusk.", "Caught as the\nsun went down.", { 235, 140, 90 } },
  { "DAWN", "Dawn", "Met at dawn.", "Caught as the\nsun came up.", { 240, 170, 190 } },
  { "CLOUDY", "Cloudy", "Met under cloud.", "Caught on an\novercast day.", { 180, 190, 205 } },
  { "RAINY", "Rainy", "Met in the rain.", "Caught while it\nwas raining.", { 100, 150, 225 } },
  { "STORMY", "Stormy", "Met in a storm.", "Caught in a\nraging storm.", { 150, 130, 200 } },
  { "SNOWY", "Snowy", "Met in the snow.", "Caught while it\nwas snowing.", { 190, 225, 240 } },
  { "BLIZZARD", "Blizzard", "In a blizzard.", "Caught in a\nblizzard.", { 160, 200, 235 } },
  { "DRY", "Dry", "Met in hot sun.", "Caught under a\nblazing sun.", { 220, 170, 90 } },
  { "SANDSTORM", "Sandstorm", "In a sandstorm.", "Caught in a\nsandstorm.", { 205, 175, 120 } },
  { "MISTY", "Misty", "Met in the mist.", "Caught while mist\nhung low.", { 220, 170, 230 } },
  { "DESTINY", "Destiny", "Met on your day.", "Caught on your\nbirthday.", { 220, 90, 110 } },
  { "FISHING", "Fishing", "Fished up.", "Caught on the end\nof a rod.", { 95, 165, 225 } },
  { "CURRY", "Curry", "Smelled BERRIES.", "Caught while you\ncarried BERRIES.", { 225, 160, 70 } },
  { "UNCOMMON", "Uncommon", "A bit unusual.", "An uncommon\nwild catch.", { 120, 200, 160 } },
  { "RARE", "Rare", "Very unusual.", "A rare wild\ncatch.", { 240, 210, 100 } },
  { "ROWDY", "Rowdy", "Rowdy.", "A wild catch,\nrowdy.", { 220, 110, 90 } },
  { "ABSENT_MINDED", "Absent-Minded", "Absent-minded.", "A wild catch,\nabsent-minded.", { 180, 180, 220 } },
  { "JITTERY", "Jittery", "Jittery.", "A wild catch,\njittery.", { 230, 210, 110 } },
  { "EXCITED", "Excited", "Excited.", "A wild catch,\nexcited.", { 240, 150, 100 } },
  { "CHARISMATIC", "Charismatic", "Charismatic.", "A wild catch,\ncharismatic.", { 230, 150, 210 } },
  { "CALMNESS", "Calmness", "Calm.", "A wild catch,\ncalm.", { 140, 200, 220 } },
  { "INTENSE", "Intense", "Intense.", "A wild catch,\nintense.", { 210, 100, 100 } },
  { "ZONED_OUT", "Zoned-Out", "Zoned out.", "A wild catch,\nzoned out.", { 190, 190, 190 } },
  { "JOYFUL", "Joyful", "Joyful.", "A wild catch,\njoyful.", { 240, 190, 100 } },
  { "ANGRY", "Angry", "Angry.", "A wild catch,\nangry.", { 220, 80, 80 } },
  { "SMILEY", "Smiley", "Smiley.", "A wild catch,\nsmiling.", { 240, 200, 120 } },
  { "TEARY", "Teary", "Teary.", "A wild catch,\nteary.", { 130, 170, 230 } },
  { "UPBEAT", "Upbeat", "Upbeat.", "A wild catch,\nupbeat.", { 150, 210, 130 } },
  { "PEEVED", "Peeved", "Peeved.", "A wild catch,\npeeved.", { 200, 140, 110 } },
  { "INTELLECTUAL", "Intellectual", "Intellectual.", "A wild catch,\nintellectual.", { 120, 170, 210 } },
  { "FEROCIOUS", "Ferocious", "Ferocious.", "A wild catch,\nferocious.", { 200, 90, 90 } },
  { "CRAFTY", "Crafty", "Crafty.", "A wild catch,\ncrafty.", { 170, 130, 200 } },
  { "SCOWLING", "Scowling", "Scowling.", "A wild catch,\nscowling.", { 180, 120, 120 } },
  { "KINDLY", "Kindly", "Kindly.", "A wild catch,\nkindly.", { 240, 170, 190 } },
  { "FLUSTERED", "Flustered", "Flustered.", "A wild catch,\nflustered.", { 240, 140, 160 } },
  { "PUMPED_UP", "Pumped-Up", "Pumped up.", "A wild catch,\npumped up.", { 235, 130, 80 } },
  { "ZERO_ENERGY", "Zero Energy", "Out of energy.", "A wild catch,\nout of energy.", { 170, 175, 185 } },
  { "PRIDEFUL", "Prideful", "Prideful.", "A wild catch,\nprideful.", { 225, 185, 90 } },
  { "UNSURE", "Unsure", "Unsure.", "A wild catch,\nunsure.", { 175, 175, 210 } },
  { "HUMBLE", "Humble", "Humble.", "A wild catch,\nhumble.", { 180, 200, 170 } },
  { "THORNY", "Thorny", "Thorny.", "A wild catch,\nthorny.", { 130, 180, 110 } },
  { "VIGOR", "Vigor", "Full of vigor.", "A wild catch,\nfull of vigor.", { 240, 120, 70 } },
  { "SLUMP", "Slump", "In a slump.", "A wild catch,\nin a slump.", { 130, 140, 190 } },
  { "ITEMFINDER", "Itemfinder", "Held an item.", "Caught holding\nan item.", { 200, 170, 110 } },
  { "PARTNER_MARK", "Partner", "A true partner.", "Best friends over\n100 battles.", { 240, 150, 170 } },
  { "GOURMAND", "Gourmand", "Held a BERRY.", "Caught holding a\nBERRY.", { 225, 175, 110 } },
  { "ALPHA", "Alpha", "The red one.", "The red GYARADOS\nof the LAKE.", { 215, 90, 90 } },
  { "MIGHTIEST", "Mightiest", "A Legendary.", "Caught a\nLegendary POKeMON.", { 235, 190, 70 } },
  { "TITAN", "Titan", "Blocked the way.", "Caught the one\nblocking the road.", { 160, 140, 120 } },
  { "JUMBO", "Jumbo", "Biggest size.", "As big as a\nPOKeMON can grow.", { 120, 190, 150 } },
  { "MINI", "Mini", "Smallest size.", "As small as a\nPOKeMON can be.", { 150, 200, 230 } },
}

local catalog = {
  {
    id = "STARTER",
    name = "Starter Ribbon",
    short = "Starter",
    description = "First partner.",
    detail = "The first POKeMON\nyou were given.",
    color = { 120, 200, 120 }, -- green, the first partner
  },
  {
    id = "HALL_OF_FAME",
    name = "Hall of Fame Ribbon",
    short = "Hall of Fame",
    description = "Champion team.",
    detail = "In the party that\nentered the Hall.",
    color = { 235, 190, 70 }, -- gold crown
  },
  {
    id = "SNAG",
    name = "Snag Ribbon",
    short = "Snag",
    description = "Taken in battle.",
    detail = "Taken from a\ntrainer in battle.",
    color = { 170, 110, 210 }, -- Rocket purple
  },
  {
    id = "RARE",
    name = "Rare Ribbon",
    short = "Rare",
    description = "Flawless DVs.",
    detail = "Born with flawless\nstats.",
    color = { 95, 195, 235 }, -- bright star
  },
  {
    id = "TRAVELER",
    name = "Traveler Ribbon",
    short = "Traveler",
    description = "Came by trade.",
    detail = "Arrived here in a\ntrade.",
    color = { 235, 150, 70 }, -- trade arrows
  },
  {
    id = "EFFORT",
    name = "Effort Ribbon",
    short = "Effort",
    description = "Stat Exp maxed.",
    detail = "Trained until all\nstats maxed out.",
    color = { 215, 90, 90 }, -- hard training red
  },
  {
    id = "LEGEND",
    name = "Legend Ribbon",
    short = "Legend",
    description = "A flawless run.",
    detail = "Beat the Champion\nwithout a faint.",
    color = { 225, 200, 105 }, -- lucky horseshoe gold
  },
  {
    id = "EARTH",
    name = "Earth Ribbon",
    short = "Earth",
    description = "100 solo wins.",
    detail = "Won 100 battles in\nthe lead slot.",
    color = { 95, 180, 130 }, -- globe green
  },
  {
    id = "WARRIOR",
    name = "Warrior Ribbon",
    short = "Warrior",
    description = "250 solo wins.",
    detail = "Won 250 battles in\nthe lead slot.",
    color = { 205, 75, 75 }, -- crossed swords
  },
  {
    id = "SHINY",
    name = "Shiny Ribbon",
    short = "Shiny",
    description = "Rare shiny hues.",
    detail = "Born with the rare\nshiny colours.",
    color = { 240, 225, 120 }, -- sparkle yellow
  },
  {
    id = "FOSSIL",
    name = "Fossil Ribbon",
    short = "Fossil",
    description = "Revived fossil.",
    detail = "Brought back from\na fossil.",
    color = { 195, 165, 120 }, -- bone
  },
  {
    id = "BEST_FRIENDS",
    name = "Best Friends Ribbon",
    short = "Best Friends",
    description = "A happy bond.",
    detail = "As happy as a\nPOKeMON can be.",
    color = { 240, 140, 175 }, -- heart pink
  },
  {
    id = "WINNING",
    name = "Winning Ribbon",
    short = "Winning",
    description = "A 10 win streak.",
    detail = "In the party for a\n10 win streak.",
    color = { 235, 165, 80 }, -- pennant
  },
  {
    id = "VICTORY",
    name = "Victory Ribbon",
    short = "Victory",
    description = "A 25 win streak.",
    detail = "In the party for a\n25 win streak.",
    color = { 235, 190, 70 }, -- trophy gold
  },
  {
    id = "GORGEOUS",
    name = "Gorgeous Ribbon",
    short = "Gorgeous",
    description = "Costs 10000.",
    detail = "Bought from the\nMeowth: $10000.",
    color = { 225, 120, 185 }, -- the cheapest luxury
  },
  {
    id = "ROYAL",
    name = "Royal Ribbon",
    short = "Royal",
    description = "Costs 100000.",
    detail = "Bought from the\nMeowth: $100000.",
    color = { 150, 115, 210 }, -- royal purple
  },
  {
    id = "GORGEOUS_ROYAL",
    name = "Gorgeous Royal Ribbon",
    short = "Gorgeous Royal",
    description = "Costs 999999.",
    detail = "The Meowth's most\nabsurd ribbon.",
    color = { 235, 135, 215 }, -- both at once, louder
  },
  -- Red at the top of Mt Silver. Gold only, and live-only: there is no
  -- save flag to read it back from -- EVENT_RED_IN_MT_SILVER is SET on a
  -- brand-new save, because on Gold a set object flag means HIDDEN. See
  -- NOTES.md.
  {
    id = "SUMMIT",
    name = "Summit Ribbon",
    short = "Summit",
    description = "Defeated Red.",
    detail = "Beat Red atop\nMt Silver.",
    color = { 170, 195, 220 }, -- snow on Silver's peak
  },

  -- ------- CONTEST RIBBONS: one per category per rank, Gen III's shape.
  --
  -- SHAPE carries the category and COLOUR carries the rank, because the
  -- four ranks of a category share one medallion: octagon COOL, scallop shell
  -- BEAUTY, bow CUTE, book SMART, shield TOUGH, all on COOL's original
  -- tails so they read as one family. Bronze / silver / gold /
  -- iridescent across the ranks. A heart and a gem were deliberately not
  -- used -- BEST_FRIENDS and GORGEOUS already own those silhouettes.
  --
  -- The four cells of a category are the SAME 16x16 art repeated; only
  -- `color` differs. That is Gen 2 only, so on Gen 1 the four ranks of a
  -- category draw identically and the name beside the icon is what tells
  -- them apart. Deliberate: Gen 1 icons are never tinted (see the header
  -- above), and Kanto Contests is a Gen 2 mod anyway.
  --
  -- The resolver reads mon.contestRanks[CATEGORY][RANK] (contract
  -- contest-ranks). Rank is NOT derived from mon.contestWins: that is a
  -- count, and eligibleRanks is min(4, wins+1) counting wins at ANY rank,
  -- so MASTER can be won without SUPER or HYPER. A count >= 1 proves a
  -- NORMAL win and nothing more, which is the legacy fallback.

  {
    id = "COOL",
    name = "Cool Ribbon",
    short = "Cool",
    description = "Normal rank win.",
    detail = "Won a Normal rank\nCOOL CONTEST.",
    color = { 190, 120, 70 }, -- bronze
  },
  {
    id = "COOL_SUPER",
    name = "Cool Ribbon Super",
    short = "Cool Super",
    description = "Super rank win.",
    detail = "Won a Super rank\nCOOL CONTEST.",
    color = { 185, 195, 205 }, -- silver
  },
  {
    id = "COOL_HYPER",
    name = "Cool Ribbon Hyper",
    short = "Cool Hyper",
    description = "Hyper rank win.",
    detail = "Won a Hyper rank\nCOOL CONTEST.",
    color = { 235, 190, 70 }, -- gold
  },
  {
    id = "COOL_MASTER",
    name = "Cool Ribbon Master",
    short = "Cool Master",
    description = "Master rank win.",
    detail = "Won a Master rank\nCOOL CONTEST.",
    color = { 205, 145, 240 }, -- iridescent
  },

  {
    id = "BEAUTY",
    name = "Beauty Ribbon",
    short = "Beauty",
    description = "Normal rank win.",
    detail = "Won a Normal rank\nBEAUTY CONTEST.",
    color = { 190, 120, 70 }, -- bronze
  },
  {
    id = "BEAUTY_SUPER",
    name = "Beauty Ribbon Super",
    short = "Beauty Super",
    description = "Super rank win.",
    detail = "Won a Super rank\nBEAUTY CONTEST.",
    color = { 185, 195, 205 }, -- silver
  },
  {
    id = "BEAUTY_HYPER",
    name = "Beauty Ribbon Hyper",
    short = "Beauty Hyper",
    description = "Hyper rank win.",
    detail = "Won a Hyper rank\nBEAUTY CONTEST.",
    color = { 235, 190, 70 }, -- gold
  },
  {
    id = "BEAUTY_MASTER",
    name = "Beauty Ribbon Master",
    short = "Beauty Master",
    description = "Master rank win.",
    detail = "Won a Master rank\nBEAUTY CONTEST.",
    color = { 205, 145, 240 }, -- iridescent
  },

  {
    id = "CUTE",
    name = "Cute Ribbon",
    short = "Cute",
    description = "Normal rank win.",
    detail = "Won a Normal rank\nCUTE CONTEST.",
    color = { 190, 120, 70 }, -- bronze
  },
  {
    id = "CUTE_SUPER",
    name = "Cute Ribbon Super",
    short = "Cute Super",
    description = "Super rank win.",
    detail = "Won a Super rank\nCUTE CONTEST.",
    color = { 185, 195, 205 }, -- silver
  },
  {
    id = "CUTE_HYPER",
    name = "Cute Ribbon Hyper",
    short = "Cute Hyper",
    description = "Hyper rank win.",
    detail = "Won a Hyper rank\nCUTE CONTEST.",
    color = { 235, 190, 70 }, -- gold
  },
  {
    id = "CUTE_MASTER",
    name = "Cute Ribbon Master",
    short = "Cute Master",
    description = "Master rank win.",
    detail = "Won a Master rank\nCUTE CONTEST.",
    color = { 205, 145, 240 }, -- iridescent
  },

  {
    id = "SMART",
    name = "Smart Ribbon",
    short = "Smart",
    description = "Normal rank win.",
    detail = "Won a Normal rank\nSMART CONTEST.",
    color = { 190, 120, 70 }, -- bronze
  },
  {
    id = "SMART_SUPER",
    name = "Smart Ribbon Super",
    short = "Smart Super",
    description = "Super rank win.",
    detail = "Won a Super rank\nSMART CONTEST.",
    color = { 185, 195, 205 }, -- silver
  },
  {
    id = "SMART_HYPER",
    name = "Smart Ribbon Hyper",
    short = "Smart Hyper",
    description = "Hyper rank win.",
    detail = "Won a Hyper rank\nSMART CONTEST.",
    color = { 235, 190, 70 }, -- gold
  },
  {
    id = "SMART_MASTER",
    name = "Smart Ribbon Master",
    short = "Smart Master",
    description = "Master rank win.",
    detail = "Won a Master rank\nSMART CONTEST.",
    color = { 205, 145, 240 }, -- iridescent
  },

  {
    id = "TOUGH",
    name = "Tough Ribbon",
    short = "Tough",
    description = "Normal rank win.",
    detail = "Won a Normal rank\nTOUGH CONTEST.",
    color = { 190, 120, 70 }, -- bronze
  },
  {
    id = "TOUGH_SUPER",
    name = "Tough Ribbon Super",
    short = "Tough Super",
    description = "Super rank win.",
    detail = "Won a Super rank\nTOUGH CONTEST.",
    color = { 185, 195, 205 }, -- silver
  },
  {
    id = "TOUGH_HYPER",
    name = "Tough Ribbon Hyper",
    short = "Tough Hyper",
    description = "Hyper rank win.",
    detail = "Won a Hyper rank\nTOUGH CONTEST.",
    color = { 235, 190, 70 }, -- gold
  },
  {
    id = "TOUGH_MASTER",
    name = "Tough Ribbon Master",
    short = "Tough Master",
    description = "Master rank win.",
    detail = "Won a Master rank\nTOUGH CONTEST.",
    color = { 205, 145, 240 }, -- iridescent
  },

  -- A Shadow Pokemon brought back. Gen III gave the National Ribbon for
  -- exactly this (mon.purified == true -> National Ribbon). Contract
  -- shadow-pokemon-purified; Shadow Pokemon sets the field at the shrine
  -- and never clears it, so this is permanent like every other origin
  -- ribbon. A sunburst, because nothing else here is a radiant disc.
  {
    id = "NATIONAL",
    name = "National Ribbon",
    short = "National",
    description = "Purified.",
    detail = "A Shadow POKeMON\nset right again.",
    color = { 200, 240, 235 }, -- clean light, nothing else is teal
  },

  -- 0.26.5, REQUESTS 2026 (the series' later ribbons). Icons drawn by the
  -- owner in this sheet's three greys, developer 2026-12-08: "use them for
  -- now - redraws for ribbons part of wave 3, possibly commissioned".
  -- Footprint: 30+ levels since caught (developer, Desk Q6). The six region
  -- Champions and Master Rank read approved cross-mod fields
  -- (CONTRACTS.md champion-wins, champion-wins-ipc, wcs-class).
  {
    id = "FOOTPRINT",
    name = "Footprint Ribbon",
    short = "Footprint",
    description = "Came a long way.",
    detail = "Gained 30 levels\nsince you met.",
    color = { 195, 165, 120 }, -- paw, earth brown
  },
  {
    id = "SINNOH_CHAMPION",
    name = "Sinnoh Champion Ribbon",
    short = "Sinnoh Champion",
    description = "Sinnoh's best.",
    detail = "Beat the Champion\nof SINNOH.",
    color = { 150, 160, 230 },
  },
  {
    id = "HOENN_CHAMPION",
    name = "Hoenn Champion Ribbon",
    short = "Hoenn Champion",
    description = "Hoenn's best.",
    detail = "Beat the Champion\nof HOENN.",
    color = { 110, 190, 140 },
  },
  {
    id = "KALOS_CHAMPION",
    name = "Kalos Champion Ribbon",
    short = "Kalos Champion",
    description = "Kalos's best.",
    detail = "Beat the Champion\nof KALOS.",
    color = { 110, 160, 230 },
  },
  {
    id = "ALOLA_CHAMPION",
    name = "Alola Champion Ribbon",
    short = "Alola Champion",
    description = "Alola's best.",
    detail = "Beat the Champion\nof ALOLA.",
    color = { 240, 170, 90 },
  },
  {
    id = "GALAR_CHAMPION",
    name = "Galar Champion Ribbon",
    short = "Galar Champion",
    description = "Galar's best.",
    detail = "Beat the Champion\nof GALAR.",
    color = { 215, 100, 110 },
  },
  {
    id = "PALDEA_CHAMPION",
    name = "Paldea Champion Ribbon",
    short = "Paldea Champion",
    description = "Paldea's best.",
    detail = "Beat the Champion\nof PALDEA.",
    color = { 200, 120, 200 },
  },
  {
    id = "MASTER_RANK",
    name = "Master Rank Ribbon",
    short = "Master Rank",
    description = "Master Class.",
    detail = "Reached MASTER\nclass in the WCS.",
    color = { 150, 120, 220 },
  },
}

for _, m in ipairs(MARKS) do
  catalog[#catalog + 1] = {
    id = "MARK_" .. m[1],
    name = m[2] .. " Mark",
    short = m[2],
    description = m[3],
    detail = m[4],
    color = m[5],
    mark = true,
  }
end

-- Group 5 (0.26.7, REQUESTS 2026): the later contest ribbons, appended after
-- the marks so no icon cell moves (the Ribbons page still lists ribbons
-- before marks). Developer 2026-12-08: Gen 4 read mon.superContestRanks
-- (Contest Everywhere; name approved, Desk Q10); the Gen 6 category Masters
-- "Arrive together" with that category's Gen 3 MASTER ribbon (Q11).
-- Shorts are unique in the 16-column list: the Gen 3 set already owns
-- "Cool", "Cool Master", "Beauty Master".
local BRONZE, SILVER, GOLD, PURPLE = { 190, 120, 70 }, { 185, 195, 205 }, { 235, 190, 70 }, { 205, 145, 240 }
local SC_RANKS = {
  { "", "Normal", "NORMAL", BRONZE }, { "_GREAT", "Great", "GREAT", SILVER },
  { "_ULTRA", "Ultra", "ULTRA", GOLD }, { "_MASTER", "Sinnoh", "MASTER", PURPLE },
}
local CATS = {
  { "COOL", "Cool", "Coolness", { 215, 90, 90 } },
  { "BEAUTY", "Beauty", "Beauty", { 95, 150, 235 } },
  { "CUTE", "Cute", "Cuteness", { 240, 140, 175 } },
  { "SMART", "Smart", "Cleverness", { 120, 200, 120 } },
  { "TOUGH", "Tough", "Toughness", { 240, 215, 90 } },
}
for _, c in ipairs(CATS) do
  for _, r in ipairs(SC_RANKS) do
    catalog[#catalog + 1] = {
      id = "SC_" .. c[1] .. r[1],
      name = "Sinnoh " .. c[2] .. " Ribbon" .. (r[1] == "" and "" or (" " .. r[3]:sub(1, 1) .. r[3]:sub(2):lower())),
      short = c[2] .. " " .. r[2],
      description = "Sinnoh contest.",
      detail = "Won a " .. c[1] .. " Super\nContest: " .. r[3] .. ".",
      color = r[4],
    }
  end
end
for _, c in ipairs(CATS) do
  catalog[#catalog + 1] = {
    id = "MASTER_" .. c[1],
    name = c[3] .. " Master Ribbon",
    short = "Kalos " .. c[3],
    description = "Kalos Master.",
    detail = "A Kalos Master of\n" .. c[3]:upper() .. ".",
    color = c[4],
  }
end
catalog[#catalog + 1] = {
  id = "CONTEST_STAR",
  name = "Contest Star Ribbon",
  short = "Contest Star",
  description = "Five Masters.",
  detail = "MASTER ribbons in\nall five kinds.",
  color = { 240, 200, 90 },
}
catalog[#catalog + 1] = {
  id = "TWINKLING_STAR",
  name = "Twinkling Star Ribbon",
  short = "Twinkling Star",
  description = "All five Sinnoh.",
  detail = "Sinnoh MASTER in\nall five kinds.",
  color = { 235, 160, 215 },
}

-- Group 3 (0.26.8): battle ribbons, earned in Crystal's own Battle Tower
-- (one room = 7 trainers) or, for Double/Pair, from Double-Battles-Crystal's
-- mon.doublesWins / mon.tagWins. Numbers: Desk kr-followups-2026-12-08 Q9
-- "As proposed"; names Q10 "Approve these names".
local BATTLE = {
  { "ABILITY", "Ability Ribbon", "Ability", "Tower room won.",
    "Cleared a room\nin BATTLE TOWER.", { 190, 120, 70 } },
  { "GREAT_ABILITY", "Great Ability Ribbon", "Great Ability", "Seven rooms won.",
    "Cleared 7 rooms\nin BATTLE TOWER.", { 185, 195, 205 } },
  { "DOUBLE_ABILITY", "Double Ability Ribbon", "Double Ability", "Doubles ace.",
    "Won 7 Double\nBattles.", { 235, 190, 70 } },
  { "MULTI_ABILITY", "Multi Ability Ribbon", "Multi Ability", "Mixed team win.",
    "Cleared a room\nwith 3 types.", { 120, 200, 120 } },
  { "PAIR_ABILITY", "Pair Ability Ribbon", "Pair Ability", "Tag team win.",
    "Won a battle with\na partner.", { 240, 140, 175 } },
  { "WORLD_ABILITY", "World Ability Ribbon", "World Ability", "Top room ace.",
    "Cleared 7 rooms\nat level 100.", { 95, 180, 220 } },
  { "SKILLFUL_BATTLER", "Skillful Battler Ribbon", "Skillful Battler", "14 in a row.",
    "Won 14 in a row\nin BATTLE TOWER.", { 185, 195, 205 } },
  { "TREE_GREAT", "Battle Tree Great Ribbon", "Tree Great", "21 in a row.",
    "Won 21 in a row\nin BATTLE TOWER.", { 120, 190, 110 } },
  { "EXPERT_BATTLER", "Expert Battler Ribbon", "Expert Battler", "35 in a row.",
    "Won 35 in a row\nin BATTLE TOWER.", { 235, 190, 70 } },
  { "TREE_MASTER", "Battle Tree Master Ribbon", "Tree Master", "49 in a row.",
    "Won 49 in a row\nin BATTLE TOWER.", { 205, 145, 240 } },
  { "TOWER_MASTER", "Tower Master Ribbon", "Tower Master", "70 in a row.",
    "Won 70 in a row\nin BATTLE TOWER.", { 205, 145, 240 } },
  { "ROYAL_MASTER", "Battle Royal Master Ribbon", "Royal Master", "10 in a row.",
    "Won 10 in a row,\nno items used.", { 225, 120, 185 } },
}
for _, b in ipairs(BATTLE) do
  catalog[#catalog + 1] = {
    id = b[1], name = b[2], short = b[3], description = b[4],
    detail = b[5], color = b[6],
  }
end

-- Groups 1 and 7 (0.26.9): the Celadon MEOWTH's free ribbons. The lead
-- POKeMON gets today's ribbon once (weekday ribbons on the game's own day of
-- the week; event ribbons on the device's date, Desk kr-series-ribbons-2026
-- Q1 "Real dates, Celadon Meowth (owner's pick)", days Desk kr-followups Q3
-- "Days as written (owner's pick)"). Artist is not a date: it comes with a
-- first MASTER rank win in Kanto Contests.
local GIFTS = {
  { "ALERT", "Alert Ribbon", "Alert", "Felt refreshed.",
    "Given on Monday\nby Celadon Meowth.", { 240, 150, 90 } },
  { "SHOCK", "Shock Ribbon", "Shock", "Felt startled.",
    "Given on Tuesday\nby Celadon Meowth.", { 240, 215, 90 } },
  { "DOWNCAST", "Downcast Ribbon", "Downcast", "Felt a bit blue.",
    "Given on Wednesday\nby Celadon Meowth.", { 120, 150, 220 } },
  { "CARELESS", "Careless Ribbon", "Careless", "Felt carefree.",
    "Given on Thursday\nby Celadon Meowth.", { 215, 90, 90 } },
  { "RELAX", "Relax Ribbon", "Relax", "Felt relaxed.",
    "Given on Friday\nby Celadon Meowth.", { 120, 200, 160 } },
  { "SNOOZE", "Snooze Ribbon", "Snooze", "Felt sleepy.",
    "Given on Saturday\nby Celadon Meowth.", { 170, 140, 220 } },
  { "SMILE", "Smile Ribbon", "Smile", "Felt cheerful.",
    "Given on Sunday\nby Celadon Meowth.", { 240, 140, 175 } },
  { "ARTIST", "Artist Ribbon", "Artist", "Portrait made.",
    "Won a MASTER rank\nin Kanto Contests.", { 235, 150, 200 } },
  { "MARINE", "Marine Ribbon", "Marine", "Marine Day.",
    "Given on JUL 20\nby Celadon Meowth.", { 90, 160, 230 } },
  { "LAND", "Land Ribbon", "Land", "Earth Day.",
    "Given on APR 22\nby Celadon Meowth.", { 180, 150, 100 } },
  { "SKY", "Sky Ribbon", "Sky", "Children's Day.",
    "Given on MAY 5\nby Celadon Meowth.", { 140, 200, 240 } },
  { "COUNTRY", "Country Ribbon", "Country", "Culture Day.",
    "Given on NOV 3\nby Celadon Meowth.", { 220, 110, 110 } },
  { "WORLD", "World Ribbon", "World", "New Year.",
    "Given on JAN 1\nby Celadon Meowth.", { 95, 180, 130 } },
  { "RECORD", "Record Ribbon", "Record", "Kept a record.",
    "Given on SEP 30\nby Celadon Meowth.", { 170, 170, 190 } },
  { "CLASSIC", "Classic Ribbon", "Classic", "POKeMON Day.",
    "Given on FEB 27\nby Celadon Meowth.", { 215, 90, 90 } },
  { "PREMIER", "Premier Ribbon", "Premier", "Crystal's day.",
    "Given on DEC 14\nby Celadon Meowth.", { 230, 230, 235 } },
  { "BIRTHDAY", "Birthday Ribbon", "Birthday", "Your birthday.",
    "Given on the day\nyou started out.", { 240, 170, 200 } },
  { "SPECIAL", "Special Ribbon", "Special", "Gold and Silver.",
    "Given on NOV 21\nby Celadon Meowth.", { 150, 200, 120 } },
  { "SOUVENIR", "Souvenir Ribbon", "Souvenir", "Summer memento.",
    "Given the first\nSaturday in AUG.", { 240, 190, 150 } },
  { "WISHING", "Wishing Ribbon", "Wishing", "Made a wish.",
    "Given on JUL 7\nby Celadon Meowth.", { 240, 225, 120 } },
  { "EVENT", "Event Ribbon", "Event", "April fun.",
    "Given on APR 1\nby Celadon Meowth.", { 230, 140, 90 } },
  { "BATTLE_CHAMPION", "Battle Champion Ribbon", "Battle Champion", "Battle season.",
    "Given the first\nweekend in AUG.", { 215, 90, 90 } },
  { "REGIONAL_CHAMPION", "Regional Champion Ribbon", "Regional Champ", "Regional season.",
    "Given the second\nweekend in AUG.", { 95, 150, 235 } },
  { "NATIONAL_CHAMPION", "National Champion Ribbon", "National Champ", "National season.",
    "Given the third\nweekend in AUG.", { 235, 190, 70 } },
  { "WORLD_CHAMPION", "World Champion Ribbon", "World Champion", "World season.",
    "Given the fourth\nweekend in AUG.", { 205, 145, 240 } },
  { "ONCE_IN_A_LIFETIME", "Once-in-a-Lifetime Ribbon", "Once in a Life", "Leap day.",
    "Given on FEB 29\nby Celadon Meowth.", { 160, 220, 230 } },
  { "PARTNER", "Partner Ribbon", "Partner", "Valentine's Day.",
    "Given on FEB 14\nby Celadon Meowth.", { 240, 160, 120 } },
}
-- 0.26.11: Training, the step before Effort (Desk kr-followups Q8b).
GIFTS[#GIFTS + 1] = { "TRAINING", "Training Ribbon", "Training", "Trained hard.",
  "Stat Exp 25600 in\nevery stat.", { 215, 120, 90 } }
for _, b in ipairs(GIFTS) do
  catalog[#catalog + 1] = {
    id = b[1], name = b[2], short = b[3], description = b[4],
    detail = b[5], color = b[6],
  }
end

return catalog
