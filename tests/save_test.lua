-- Save tests for shiny eligibility, hatching, and direct ribbon awards.
--
-- Loads main.lua with a stub `mod`, fires the real save.loaded listener on a
-- built save, and reads back mon.ribbons. Engine code it touches is the real
-- ./engine (shiny stats, Breeding.hatch and save codec); the mod API is stubbed.
--
-- Run from the portfolio root:  luajit kanto_ribbons/tests/save_test.lua
-- An optional first argument supplies a different mod directory for patch testing.

package.path = "engine/?.lua;engine/?/init.lua;" .. package.path

-- a stub that answers any field or call with another stub
local function stub()
  local s = {}
  return setmetatable(s, {
    __index = function(t, k) local v = stub(); rawset(t, k, v); return v end,
    __call = function() return stub() end,
  })
end
package.loaded["src.render.Renderer"] = stub()
package.loaded["src.render.PaletteFX"] = stub()

local handlers = {}
local function emit(name, payload)
  for _, fn in ipairs(handlers[name] or {}) do fn(payload) end
end
-- Breeding.hatch emits on the engine bus after replacing the party slot.
require("src.mods.Runtime").events = {
  listeners = handlers, emit = function(_, name, payload) emit(name, payload) end,
}
local mod = stub()
mod.id = "kanto_ribbons"
mod.events = { on = function(_, name, fn) handlers[name] = handlers[name] or {}
  table.insert(handlers[name], fn) end, emit = function() end }
mod.log = { info = function() end, warn = function() end, error = function() end }
local store = {}
mod.save = { get = function(_, k, default) return store[k] or default end,
  set = function(_, k, v) store[k] = v end }
mod.options = stub()
local options = {}
mod.options.get = function(_, k) return options[k] end
mod.path = arg[1] or "kanto_ribbons"
mod.read = function(_, p)
  local f = io.open(mod.path .. "/" .. p, "rb"); if not f then return nil end
  local s = f:read("*a"); f:close(); return s
end
mod.exports = {}
mod.hooks = stub()
mod.content = stub()
local commands = {}
mod.content.commands.register = function(_, id, def) commands[id] = def.fn end
mod.content.pokemon = { get = function() return nil end }

local entry = assert(loadfile(mod.path .. "/main.lua"))()
entry(mod)

-- Attack 10 Defense 10 Speed 10 Special 10 is the shiny spread.
local SHINY_DVS = { attack = 10, defense = 10, speed = 10, special = 10 }
local PLAIN_DVS = { attack = 14, defense = 5, speed = 7, special = 3 }

local function shinyOf(mon) return mon.ribbons ~= nil and mon.ribbons.SHINY == true end

local game = {}
emit("game.ready", { game = game })
local function load(save)
  game.save = save
  emit("save.loaded", { save = save })
end

local Breeding = require("src.core.gen2.Breeding")
local hatchData = { pokemon = { PICHU = { baseStats = {
  hp = 20, attack = 40, defense = 15, speed = 60, specialAttack = 35, specialDefense = 35,
} } }, moves = {} }
local function hatch(save, index)
  local old = save.party[index]
  local mon = assert(Breeding.hatch(hatchData, save, index))
  assert(mon ~= old and mon == save.party[index] and not mon.isEgg)
  return mon
end

local fails = 0
local function expect(name, got, want)
  local ok = got == want
  if not ok then fails = fails + 1 end
  print(string.format("%s  %s (got %s, want %s)", ok and "PASS" or "FAIL",
    name, tostring(got), tostring(want)))
end

-- 1. flag decides when present; DVs only when the flag is missing
local flagTrue  = { species = "RATTATA", dvs = PLAIN_DVS, shiny = true }
local flagFalse = { species = "RATTATA", dvs = SHINY_DVS, shiny = false }
local noFlagDv  = { species = "RATTATA", dvs = SHINY_DVS }
local noFlagPl  = { species = "RATTATA", dvs = PLAIN_DVS }
load({ party = { flagTrue, flagFalse, noFlagDv, noFlagPl }, boxes = {} })
expect("flag true, ordinary DVs -> SHINY", shinyOf(flagTrue), true)
expect("flag false, shiny DVs -> none", shinyOf(flagFalse), false)
expect("no flag, shiny DVs (Gen 1) -> SHINY", shinyOf(noFlagDv), true)
expect("no flag, ordinary DVs -> none", shinyOf(noFlagPl), false)

-- 2. a shiny in a later box with an earlier box never created
local boxed = { species = "RATTATA", dvs = PLAIN_DVS, shiny = true }
local boxes = {}
boxes[1] = {}
boxes[14] = { boxed }
load({ party = {}, boxes = boxes })
expect("shiny in box 14, box 2-13 absent -> SHINY", shinyOf(boxed), true)

-- 3. an Egg earns nothing until it hatches
local egg = { species = "PICHU", dvs = SHINY_DVS, shiny = true, isEgg = true }
local save = { party = { egg }, boxes = {} }
load(save)
expect("shiny Egg -> none while an Egg", shinyOf(egg), false)
expect("egg.hatched awards the replacement hatchling SHINY", shinyOf(hatch(save, 1)), true)

-- 4. 0.25.6 take-back on load. Each starts holding a ribbon an older build gave it.
local keptShiny = { species = "RATTATA", dvs = PLAIN_DVS, shiny = true,
  ribbons = { SHINY = true } }
local stripped = { species = "RATTATA", dvs = SHINY_DVS, shiny = false,
  ribbons = { SHINY = true, RARE = true } }
local oldEgg = { species = "PICHU", dvs = SHINY_DVS, shiny = true, isEgg = true,
  ribbons = { SHINY = true } }
local tradedDv = { species = "RATTATA", dvs = SHINY_DVS, otName = "OTHER",
  otId = 4242, ribbons = { SHINY = true, TRAVELER = true } }
local tradedFlag = { species = "RATTATA", dvs = PLAIN_DVS, shiny = true,
  otName = "OTHER", otId = 4243, ribbons = { SHINY = true } }
local tradedFalse = { species = "RATTATA", dvs = SHINY_DVS, shiny = false,
  otName = "OTHER", otId = 4244, ribbons = { SHINY = true } }
local save4 = { party = { keptShiny, stripped, oldEgg },
  boxes = { [3] = { tradedDv, tradedFlag, tradedFalse } } }
load(save4)
expect("take-back: shiny flag true keeps SHINY", shinyOf(keptShiny), true)
expect("take-back: shiny false loses SHINY", shinyOf(stripped), false)
expect("take-back: its other ribbon stays", stripped.ribbons.RARE, true)
expect("take-back: Egg loses SHINY", shinyOf(oldEgg), false)
expect("take-back: the replacement hatchling earns SHINY", shinyOf(hatch(save4, 3)), true)
expect("take-back: traded, no flag, shiny DVs keeps SHINY", shinyOf(tradedDv), true)
expect("take-back: traded keeps TRAVELER", tradedDv.ribbons.TRAVELER, true)
expect("take-back: traded, flag true keeps SHINY", shinyOf(tradedFlag), true)
expect("take-back: traded, flag false loses SHINY", shinyOf(tradedFalse), false)
load(save4)
expect("take-back: a second load changes nothing", shinyOf(keptShiny) and not shinyOf(stripped), true)

-- A streak awards every eligible party member. The debug toggle targets slot 1.
local codec = require("src.core.SaveSerializer")
for _, tier in ipairs({ { 10, "WINNING" }, { 25, "VICTORY" } }) do
  local unhatched = { species = "PICHU", isEgg = true, hp = 0 }
  local ally = { species = "RATTATA", hp = 12 }
  local partySave = { party = { unhatched, ally }, boxes = {} }
  load(partySave)
  store.win_streak = tier[1] - 1
  emit("battle.ended", { result = "win" })
  local saved = codec.decode(codec.encode(partySave))
  expect(tier[2] .. ": saved Egg is undecorated", saved.party[1].ribbons, nil)
  expect(tier[2] .. ": teammate earned ribbon", saved.party[2].ribbons[tier[2]], true)
end
local debugSave = { party = { { species = "PICHU", isEgg = true }, { species = "PIDGEY" } } }
options.dev_give_lead_all_ribbons = true
load(debugSave)
local saved = codec.decode(codec.encode(debugSave))
expect("award-all: saved lead Egg is undecorated", saved.party[1].ribbons, nil)
expect("award-all: no substitute recipient", saved.party[2].ribbons, nil)
debugSave.party[1], debugSave.party[2] = debugSave.party[2], debugSave.party[1]
load(debugSave)
local owned = 0
for _, def in ipairs(mod.exports.catalog) do
  if mod.exports.hasRibbon(debugSave.party[1], def.id) then owned = owned + 1 end
end
assert(#mod.exports.catalog > 0)
expect("award-all: eligible lead gets the catalog", owned, #mod.exports.catalog)

-- Direct events share the same award primitive. A rejected purchase must
-- leave the balance alone, including when the command is called by another mod.
local tradedEgg = { species = "PICHU", isEgg = true }
emit("trade.completed", { received = tradedEgg })
expect("live trade leaves an Egg undecorated", tradedEgg.ribbons, nil)
local caughtEgg = { species = "PICHU", isEgg = true }
emit("pokemon.caught", { mon = caughtEgg, ball = "SNAG_BALL" })
expect("live catch leaves an Egg undecorated", caughtEgg.ribbons, nil)

local buy = assert(commands["kanto_ribbons:buy_next"])
local purse = { party = { { species = "PICHU", isEgg = true } }, money = 15000 }
local ctx = { save = purse, game = {} }
buy(ctx)
local receipt = codec.decode(codec.encode(purse))
expect("Egg cannot buy a ribbon", ctx.lastCheck, false)
expect("rejected purchase preserves money", receipt.money, 15000)
expect("rejected purchase leaves Egg undecorated", receipt.party[1].ribbons, nil)
purse = { party = { { species = "MEOWTH" } }, money = 15000 }
ctx = { save = purse, game = {} }
buy(ctx)
receipt = codec.decode(codec.encode(purse))
expect("eligible lead can buy the first tier", ctx.lastCheck and receipt.party[1].ribbons.GORGEOUS, true)
expect("successful purchase charges once", receipt.money, 5000)

-- 0.26.5 (REQUESTS 2026): Footprint, region Champions, Master Rank. Each is
-- a sync resolver over save state, so build a save, load it, round-trip it
-- through the codec, load again (a second load must change nothing), and
-- read the ribbons back.
options.dev_give_lead_all_ribbons = nil
local function has(mon, id) return mon.ribbons ~= nil and mon.ribbons[id] == true end
local walker = { species = "PIDGEY", level = 35, caughtLevel = 5 }
local shortWalk = { species = "SENTRET", level = 34, caughtLevel = 5 }
local noRecord = { species = "HOOTHOOT", level = 60, caughtLevel = 0 }
local champ = { species = "CROCONAW", level = 50, caughtLevel = 5,
  championWins = { SINNOH = 1, KALOS = 2, ATLANTIS = 3, GALAR = 0, HOENN = "1" },
  wcsClass = "MASTER" }
local nearlyMaster = { species = "ZUBAT", level = 20, caughtLevel = 18, wcsClass = "ULTRA" }
local boxed = { species = "ONIX", level = 45, caughtLevel = 10, championWins = { PALDEA = 1 } }
local later = { party = { walker, shortWalk, noRecord, champ, nearlyMaster },
  boxes = { [1] = { boxed } } }
load(later)
later = codec.decode(codec.encode(later))
load(later)
local p = later.party
expect("footprint: 30 levels since caught", has(p[1], "FOOTPRINT"), true)
expect("footprint: 29 levels is not enough", has(p[2], "FOOTPRINT"), false)
expect("footprint: no caught level gets nothing", has(p[3], "FOOTPRINT"), false)
expect("champion: SINNOH win awards", has(p[4], "SINNOH_CHAMPION"), true)
expect("champion: KALOS count 2 awards", has(p[4], "KALOS_CHAMPION"), true)
expect("champion: count 0 awards nothing", has(p[4], "GALAR_CHAMPION"), false)
expect("champion: a string count awards nothing", has(p[4], "HOENN_CHAMPION"), false)
expect("champion: unknown region writes no flag", p[4].ribbons.ATLANTIS_CHAMPION, nil)
expect("champion: a boxed Pokemon earns it", has(later.boxes[1][1], "PALDEA_CHAMPION"), true)
expect("master rank: MASTER awards", has(p[4], "MASTER_RANK"), true)
expect("master rank: ULTRA awards nothing", has(p[5], "MASTER_RANK"), false)
expect("footprint: the champion also walked 45 levels", has(p[4], "FOOTPRINT"), true)
local allRegions = { species = "DRAGONITE", championWins = { SINNOH = 1, HOENN = 1,
  KALOS = 1, ALOLA = 1, GALAR = 1, PALDEA = 1 } }
load({ party = { allRegions }, boxes = {} })
for _, region in ipairs({ "SINNOH", "HOENN", "KALOS", "ALOLA", "GALAR", "PALDEA" }) do
  expect("champion: " .. region .. " Champion Ribbon", has(allRegions, region .. "_CHAMPION"), true)
end
local eggWalk = { species = "PICHU", isEgg = true, level = 40, caughtLevel = 1,
  championWins = { SINNOH = 1 }, wcsClass = "MASTER" }
local eggSave = { party = { { species = "MEOWTH" }, eggWalk } }
load(eggSave)
expect("new ribbons: an Egg earns none", eggWalk.ribbons, nil)

-- 0.26.6 (REQUESTS 2026 group 8): marks. The roller is forced through the
-- test export so every chance branch is exercised both ways.
local function hasMark(mon, s) return mon.ribbons ~= nil and mon.ribbons["MARK_" .. s] == true end
mod.exports._setMarkRoll(function() return 1 end) -- every roll hits
emit("map.entered", { mapId = "LAKE_OF_RAGE" })
local markSave = { party = { { species = "MEOWTH" } }, inventory = { BERRY = 2 }, boxes = {} }
game.save = markSave
local red = { species = "GYARADOS", shiny = true, item = "BERRY", level = 30 }
emit("pokemon.caught", { mon = red, battle = { battleType = 4, weather = "sandstorm" }, game = game })
for _, s in ipairs({ "ALPHA", "GOURMAND", "SANDSTORM", "FISHING", "CURRY", "UNCOMMON",
    "RARE", "ROWDY", "DESTINY" }) do
  expect("mark: forced roll gives " .. s, hasMark(red, s), true)
end
expect("mark: a Berry is not an Itemfinder find", hasMark(red, "ITEMFINDER"), false)
local trainerMon = { species = "RATTATA" }
emit("pokemon.caught", { mon = trainerMon, battle = { trainer = { classId = "YOUNGSTER" } }, game = game })
expect("mark: never from a trainer battle", trainerMon.ribbons, nil)
local markEgg = { species = "PICHU", isEgg = true }
emit("pokemon.caught", { mon = markEgg, battle = {}, game = game })
expect("mark: never on an Egg", markEgg.ribbons, nil)
mod.exports._setMarkRoll(function() return 2 end) -- every roll misses
emit("map.entered", { mapId = "ROUTE_42" })
local suicune = { species = "SUICUNE", item = "NUGGET", level = 40 }
emit("pokemon.caught", { mon = suicune, battle = {}, game = game })
expect("mark: Mightiest is given outright", hasMark(suicune, "MIGHTIEST"), true)
expect("mark: Itemfinder for a non-Berry item", hasMark(suicune, "ITEMFINDER"), true)
expect("mark: a missed roll gives no Uncommon", hasMark(suicune, "UNCOMMON"), false)
local plainGyara = { species = "GYARADOS", shiny = false }
emit("pokemon.caught", { mon = plainGyara, battle = {}, game = game })
expect("mark: a plain GYARADOS is no Alpha", plainGyara.ribbons, nil)
local sudo = { species = "SUDOWOODO" }
emit("pokemon.caught", { mon = sudo, battle = {}, game = game })
expect("mark: Titan for the road-blocker", hasMark(sudo, "TITAN"), true)
mod.exports._setMarkRoll(nil)

-- Jumbo / Mini from Crystal's length rule. With all DVs 0 the DV bytes
-- rotate to 0, so the OT ID alone sets b and c: id byte = rotate-left of
-- the wanted register (rrc is a bijection).
local lengthFromBC = mod.exports._lengthFromBC
expect("length: b=0,c=0 is 190 mm (asm short path)", lengthFromBC(0, 0), 190)
local maxL, maxB, maxC = -1
for b = 0, 255 do for c = 0, 255 do
  local l = lengthFromBC(b, c); if l > maxL then maxL, maxB, maxC = l, b, c end
end end
local function rol(x) return bit.band(bit.bor(bit.lshift(x, 1), bit.rshift(x, 7)), 0xFF) end
local zero = { attack = 0, defense = 0, speed = 0, special = 0 }
local mini = { species = "MAGIKARP", dvs = zero, otId = 0 }
local jumbo = { species = "MAGIKARP", dvs = zero, otId = rol(maxB) * 256 + rol(maxC) }
local middling = { species = "MAGIKARP", dvs = zero, otId = rol(0x80) * 256 + rol(0x80) }
local partner = { species = "TOGEPI", happiness = 255, krPartyBattles = 99 }
local sizeSave = { party = { partner, mini, jumbo, middling }, boxes = {} }
load(sizeSave)
expect("mini: smallest length", hasMark(mini, "MINI"), true)
expect("mini: not jumbo", hasMark(mini, "JUMBO"), false)
expect("jumbo: largest length (" .. maxL .. " mm)", hasMark(jumbo, "JUMBO"), true)
expect("size: a middling length gets neither", middling.ribbons, nil)
expect("partner: 99 battles is not enough", hasMark(partner, "PARTNER_MARK"), false)
emit("battle.ended", { result = "lose" })
expect("partner: a battle counts for the party", partner.krPartyBattles, 100)
sizeSave = codec.decode(codec.encode(sizeSave))
load(sizeSave)
expect("partner: 100 battles at full friendship", hasMark(sizeSave.party[1], "PARTNER_MARK"), true)
expect("marks survive the save codec", hasMark(sizeSave.party[3], "JUMBO"), true)

-- 0.26.7 (REQUESTS 2026 group 5): later contest ribbons.
local sinnoh = { species = "MILOTIC", superContestRanks = {
  COOL = { NORMAL = true, ULTRA = true, MASTER = true }, BEAUTY = { MASTER = true },
  CUTE = { MASTER = true }, SMART = { MASTER = true }, TOUGH = { MASTER = "yes" },
  CLEVER = { MASTER = true } } }
local allFive = { species = "MILOTIC", superContestRanks = {
  COOL = { MASTER = true }, BEAUTY = { MASTER = true }, CUTE = { MASTER = true },
  SMART = { MASTER = true }, TOUGH = { MASTER = true } } }
local hoenn = { species = "SKITTY", contestRanks = { COOL = { MASTER = true }, BEAUTY = { MASTER = true },
  CUTE = { MASTER = true }, SMART = { MASTER = true }, TOUGH = { MASTER = true } } }
local oneMaster = { species = "PIKACHU", contestRanks = { CUTE = { MASTER = true, NORMAL = true } } }
local cSave = { party = { sinnoh, allFive, hoenn, oneMaster }, boxes = {} }
load(cSave)
cSave = codec.decode(codec.encode(cSave))
load(cSave)
local s1, s2, s3, s4 = cSave.party[1], cSave.party[2], cSave.party[3], cSave.party[4]
expect("sinnoh: COOL NORMAL", has(s1, "SC_COOL"), true)
expect("sinnoh: COOL ULTRA", has(s1, "SC_COOL_ULTRA"), true)
expect("sinnoh: COOL GREAT not won", has(s1, "SC_COOL_GREAT"), false)
expect("sinnoh: a string flag awards nothing", has(s1, "SC_TOUGH_MASTER"), false)
expect("sinnoh: unknown category writes nothing", s1.ribbons.SC_CLEVER_MASTER, nil)
expect("twinkling: four Sinnoh MASTERs is not enough", has(s1, "TWINKLING_STAR"), false)
expect("twinkling: all five Sinnoh MASTERs", has(s2, "TWINKLING_STAR"), true)
expect("gen 6: Coolness Master arrives with COOL_MASTER", has(s3, "MASTER_COOL"), true)
expect("gen 6: Toughness Master arrives with TOUGH_MASTER", has(s3, "MASTER_TOUGH"), true)
expect("contest star: all five Gen 3 MASTERs", has(s3, "CONTEST_STAR"), true)
expect("gen 6: only the category held", has(s4, "MASTER_CUTE") and not has(s4, "MASTER_COOL"), true)
expect("contest star: one MASTER is not enough", has(s4, "CONTEST_STAR"), false)
local marksCat, ribbonsAfterMarks = false, false
for _, def in ipairs(mod.exports.catalog) do
  if def.mark then marksCat = true elseif marksCat then ribbonsAfterMarks = true end
end
expect("catalog: group 5 sits after the marks (cells never move)", ribbonsAfterMarks, true)

-- 0.26.8 (REQUESTS 2026 group 3): Battle Tower ribbons, Double / Pair.
local towerData = { pokemon = {
  CHARIZARD = { types = { "FIRE", "FLYING" } }, VAPOREON = { types = { "WATER" } },
  JOLTEON = { types = { "ELECTRIC" } }, GYARADOS = { types = { "WATER", "FLYING" } } } }
local t1 = { species = "CHARIZARD", level = 100 }
local t2 = { species = "VAPOREON", level = 100 }
local t3 = { species = "JOLTEON", level = 100 }
local tSave = { party = { t1, t2, t3 }, boxes = {}, battleTower = { streak = 0, levelGroup = 10 } }
load(tSave)
local towerBattle = { inBattleTowerBattle = true, data = towerData }
local function towerWin()
  tSave.battleTower.streak = tSave.battleTower.streak % 7 + 1 -- BattleTower.beginBattle
  emit("battle.ended", { battle = towerBattle, result = "win" })
end
for _ = 1, 6 do towerWin() end
expect("tower: 6 wins is not a room", has(t1, "ABILITY"), false)
towerWin()
expect("tower: the 7th win clears a room", has(t1, "ABILITY") and has(t3, "ABILITY"), true)
expect("tower: room with 3 types", has(t2, "MULTI_ABILITY"), true)
expect("tower: one room is not Great Ability", has(t1, "GREAT_ABILITY"), false)
for _ = 1, 3 do towerWin() end
expect("tower: 10 in a row, Royal Master", has(t1, "ROYAL_MASTER"), true)
expect("tower: 10 in a row is not Skillful", has(t1, "SKILLFUL_BATTLER"), false)
emit("battle.ended", { battle = { inBattleTowerBattle = false }, result = "lose" })
expect("tower: an outside loss keeps the streak", t1.krTowerStreak, 10)
for _ = 1, 4 do towerWin() end
expect("tower: 14 in a row, Skillful Battler", has(t1, "SKILLFUL_BATTLER"), true)
tSave = codec.decode(codec.encode(tSave))
load(tSave)
t1 = tSave.party[1]
expect("tower: the streak survives a save", t1.krTowerStreak, 14)
for _ = 1, 35 do towerWin() end
expect("tower: 49 in a row, Tree Master", has(t1, "TREE_MASTER"), true)
expect("tower: 7 rooms, Great Ability", has(t1, "GREAT_ABILITY"), true)
expect("tower: 7 rooms at level 100, World Ability", has(t1, "WORLD_ABILITY"), true)
expect("tower: 49 is not Tower Master", has(t1, "TOWER_MASTER"), false)
emit("battle.ended", { battle = towerBattle, result = "lose" })
expect("tower: a Tower loss ends the streak", t1.krTowerStreak, 0)
for _ = 1, 21 do towerWin() end
expect("tower: 21 after a loss is not Tower Master", has(t1, "TOWER_MASTER"), false)
for _ = 1, 49 do towerWin() end
expect("tower: 70 in a row, Tower Master", has(t1, "TOWER_MASTER"), true)
-- shared type: no Multi Ability; low room: no World Ability
local u1 = { species = "CHARIZARD" }
local u2 = { species = "GYARADOS" }
local u3 = { species = "JOLTEON" }
local uSave = { party = { u1, u2, u3 }, boxes = {}, battleTower = { streak = 0, levelGroup = 5 } }
load(uSave)
tSave = uSave
for _ = 1, 49 do towerWin() end
expect("tower: two FLYING types is not 3 types", has(u1, "MULTI_ABILITY"), false)
expect("tower: rooms below level 100 are not World", has(u1, "WORLD_ABILITY"), false)
expect("tower: rooms below level 100 still count for Great", has(u1, "GREAT_ABILITY"), true)
-- Double / Pair, written by Double-Battles-Crystal
local d6 = { species = "PLUSLE", doublesWins = 6 }
local d7 = { species = "MINUN", doublesWins = 7, tagWins = 1 }
local dStr = { species = "PIKACHU", doublesWins = "lots", tagWins = 0 }
local dSave = { party = { d6, d7, dStr }, boxes = {} }
load(dSave)
expect("double: 6 wins is not enough", has(d6, "DOUBLE_ABILITY"), false)
expect("double: 7 wins", has(d7, "DOUBLE_ABILITY"), true)
expect("pair: one tag win", has(d7, "PAIR_ABILITY"), true)
expect("double: a string count awards nothing", dStr.ribbons, nil)

-- 0.26.9 (REQUESTS 2026 groups 1 and 7): the Celadon MEOWTH's free ribbons.
expect("artist: a Kanto Contests MASTER", has(s3, "ARTIST"), true)
expect("artist: Sinnoh ranks alone are not Kanto", has(s1, "ARTIST"), false)
local gift = mod.exports._meowthGift
store.birthday = { month = 3, day = 3 }
local g1 = { species = "EEVEE" }
local gSave = { party = { g1 }, boxes = {} }
local _, got = gift(gSave, { month = 1, day = 1, wday = 2 }, 1)
expect("meowth: Monday JAN 1 gives Alert and World", #got == 2 and has(g1, "ALERT") and has(g1, "WORLD"), true)
_, got = gift(gSave, { month = 1, day = 1, wday = 2 }, 1)
expect("meowth: once per Pokemon", #got, 0)
_, got = gift(gSave, { month = 3, day = 3, wday = 3 }, 2)
expect("meowth: birthday", has(g1, "BIRTHDAY") and has(g1, "SHOCK"), true)
_, got = gift(gSave, { month = 8, day = 1, wday = 7 }, 6)
expect("meowth: AUG 1 Saturday: Souvenir, Battle Champion, Snooze", #got == 3
  and has(g1, "SOUVENIR") and has(g1, "BATTLE_CHAMPION") and has(g1, "SNOOZE"), true)
_, got = gift(gSave, { month = 8, day = 9, wday = 1 }, 0)
expect("meowth: AUG 9 Sunday is the second weekend", has(g1, "REGIONAL_CHAMPION") and has(g1, "SMILE"), true)
local g2 = { species = "MEOWTH" }
_, got = gift({ party = { g2 } }, { month = 8, day = 1, wday = 1 }, 0)
expect("meowth: AUG 1 Sunday belongs to July's weekend", has(g2, "BATTLE_CHAMPION"), false)
_, got = gift({ party = { g2 } }, { month = 8, day = 29, wday = 7 }, 6)
expect("meowth: a fifth Saturday gives only the weekday", #got == 1 and got[1] == "SNOOZE", true)
_, got = gift({ party = { g2 } }, { month = 2, day = 29, wday = 5 }, 4)
expect("meowth: leap day", has(g2, "ONCE_IN_A_LIFETIME") and has(g2, "CARELESS"), true)
local gEgg = { species = "EGG", isEgg = true }
_, got = gift({ party = { gEgg } }, { month = 1, day = 1, wday = 2 }, 1)
expect("meowth: an Egg lead gets nothing", gEgg.ribbons, nil)
local gameCtx = {}
local ctx = { save = { party = { { species = "ODDISH", nickname = "LEAFY" } } }, game = gameCtx }
commands["kanto_ribbons:gift_today"](ctx)
expect("meowth gen 1: today always has a weekday ribbon", ctx.lastCheck, true)
expect("meowth gen 1: the line names the lead", gameCtx.krGiftLine:match("^LEAFY got") ~= nil, true)
commands["kanto_ribbons:gift_today"](ctx)
expect("meowth gen 1: nothing twice in one day", ctx.lastCheck, false)
-- 0.26.11: Training, every Stat Exp >= 25600.
local tr1 = { species = "MACHOP", statExp = { hp = 25600, attack = 25600, defense = 30000, speed = 25600, special = 25600 } }
local tr2 = { species = "MACHOP", statExp = { hp = 25600, attack = 25600, defense = 30000, speed = 25599, special = 65535 } }
local tr3 = { species = "MACHOP", statExp = { hp = 65535, attack = 65535, defense = 65535, speed = 65535, special = 65535 } }
local trSave = { party = { tr1, tr2, tr3 }, boxes = {} }
load(trSave)
expect("training: 25600 in every stat", has(tr1, "TRAINING") and not has(tr1, "EFFORT"), true)
expect("training: one stat at 25599 is not enough", has(tr2, "TRAINING"), false)
expect("training: a maxed Pokemon gets Training and Effort", has(tr3, "TRAINING") and has(tr3, "EFFORT"), true)
for _, def in ipairs(mod.exports.catalog) do
  if #(def.description or "") > 16 or #(def.short or "") > 16 then
    expect("catalog widths: " .. def.id, false, true)
  end
end

print(fails == 0 and "ALL PASS" or (fails .. " FAILED"))
os.exit(fails)
