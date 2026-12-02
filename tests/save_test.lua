-- Save test for the SHINY ribbon.
--
-- Loads main.lua with a stub `mod`, fires the real save.loaded listener on a
-- built save, and reads back mon.ribbons. Engine code it touches is the real
-- ./engine (Stats.isShiny); only the mod API surface is stubbed.
--
-- Run from the portfolio root:  luajit kanto_ribbons/tests/save_test.lua
-- Each case starts with no ribbons. Exit code is the number of failures.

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
local mod = stub()
mod.id = "kanto_ribbons"
mod.events = { on = function(_, name, fn) handlers[name] = handlers[name] or {}
  table.insert(handlers[name], fn) end, emit = function() end }
mod.log = { info = function() end, warn = function() end, error = function() end }
local store = {}
mod.save = { get = function(_, k) return store[k] end,
  set = function(_, k, v) store[k] = v end }
mod.options = stub()
mod.options.get = function() return nil end
mod.path = "kanto_ribbons"
mod.read = function(_, p)
  local f = io.open("kanto_ribbons/" .. p, "rb"); if not f then return nil end
  local s = f:read("*a"); f:close(); return s
end
mod.exports = {}
mod.hooks = stub()
mod.content = stub()
mod.content.pokemon = { get = function() return nil end }

local entry = assert(loadfile("kanto_ribbons/main.lua"))()
entry(mod)

-- Attack 10 Defense 10 Speed 10 Special 10 is the shiny spread.
local SHINY_DVS = { attack = 10, defense = 10, speed = 10, special = 10 }
local PLAIN_DVS = { attack = 14, defense = 5, speed = 7, special = 3 }

local function shinyOf(mon) return mon.ribbons ~= nil and mon.ribbons.SHINY == true end

local function load(save)
  for _, fn in ipairs(handlers["save.loaded"] or {}) do fn({ save = save }) end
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
local egg = { species = "PICHU", dvs = PLAIN_DVS, shiny = true, isEgg = true }
local save = { party = { egg }, boxes = {} }
load(save)
expect("shiny Egg -> none while an Egg", shinyOf(egg), false)
egg.isEgg = nil
load(save)
expect("same Pokemon after hatching -> SHINY", shinyOf(egg), true)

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
oldEgg.isEgg = nil
load(save4)
expect("take-back: that Egg hatched shiny gets it back", shinyOf(oldEgg), true)
expect("take-back: traded, no flag, shiny DVs keeps SHINY", shinyOf(tradedDv), true)
expect("take-back: traded keeps TRAVELER", tradedDv.ribbons.TRAVELER, true)
expect("take-back: traded, flag true keeps SHINY", shinyOf(tradedFlag), true)
expect("take-back: traded, flag false loses SHINY", shinyOf(tradedFalse), false)
load(save4)
expect("take-back: a second load changes nothing", shinyOf(keptShiny) and not shinyOf(stripped), true)

print(fails == 0 and "ALL PASS" or (fails .. " FAILED"))
os.exit(fails)
