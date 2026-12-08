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

print(fails == 0 and "ALL PASS" or (fails .. " FAILED"))
os.exit(fails)
