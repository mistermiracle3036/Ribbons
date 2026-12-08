-- Day-Care keeps ribbons (REQUESTS 1266; outside review 2263 finding 1).
--
-- From engine/:  luajit <mod dir>/tests/daycare_test.lua <mod dir> <Crystal generated-data>
-- Loads THIS mod's main.lua with a stub `mod` whose read() serves the mod's own
-- files, so the install of lib/daycare_keep_fields.lua is the one main.lua does.
-- Then deposits and withdraws through the REAL engine gen2 Breeding.
-- Control: the same cycle with the engine's own withdraw drops mon.ribbons,
-- which is the bug; the test fails if main.lua stops installing the helper.
package.path = './?.lua;./?/init.lua;' .. package.path
local T = require('tests.modkit')
require('src.core.GameVersion').current = 'crystal'
local modDir, cache = assert(arg[1]):gsub('\\', '/'), assert(arg[2])
local data = T.fixtures.fresh()
data.pokemon = assert(loadfile(cache .. '/pokemon.lua'))()
data.moves = assert(loadfile(cache .. '/moves.lua'))()
data.items = assert(loadfile(cache .. '/items.lua'))()
local Mon = require('src.battle.gen2.Mon')
local Breeding = require('src.core.gen2.Breeding')
local ENGINE = Breeding.withdraw

local function stub()
  local s = {}
  return setmetatable(s, {
    __index = function(t, k) local v = stub(); rawset(t, k, v); return v end,
    __call = function() return stub() end,
  })
end
local function newSave()
  local a = Mon.new(data, 'MARILL', 20, { nickname = 'STAR' })
  local b = Mon.new(data, 'PIDGEY', 20, { nickname = 'PAL' })
  a.ribbons = { CHAMPION = true, NATIONAL = true }
  return { party = { a, b }, boxes = {}, inventory = {}, player = { money = 5000 }, flags = {} }
end
local function cycle(label)
  local save = newSave()
  T.check(Breeding.deposit(data, save, 'man', 1), label .. ': deposit accepted')
  local ok, mon = Breeding.withdraw(data, save, 'man')
  T.check(ok == true and type(mon) == 'table', label .. ': withdraw accepted')
  return mon or {}
end

-- control: the engine alone rebuilds the Pokemon and drops the ribbons
local plain = cycle('engine only')
T.eq(plain.ribbons, nil, 'control: engine withdraw drops mon.ribbons')

-- this mod's main.lua installs the shared helper
local mod = stub()
mod.id = 'kanto_ribbons'
mod.events = require('src.mods.Events').new()
local nationalAwards = {}
mod.log = { info = function(_, format, ribbon, name)
  if format == "awarded %s to %s (%s)" and ribbon == "National Ribbon" then
    nationalAwards[name] = (nationalAwards[name] or 0) + 1
  end
end, warn = function(_, ...) print('WARN', ...) end, error = function() end }
mod.save = { get = function() return nil end, set = function() end }
mod.options = stub()
mod.options.get = function() return nil end
mod.read = function(_, p)
  local f = io.open(modDir .. '/' .. p, 'rb'); if not f then return nil end
  local s = f:read('*a'); f:close(); return s
end
mod.path = 'kanto_ribbons'
mod.exports = {}
mod.hooks = stub()
mod.content = stub()
mod.content.pokemon = { get = function() return nil end }
assert(loadfile(modDir .. '/main.lua'))()(mod)
T.check(Breeding.withdraw ~= ENGINE, 'main.lua wraps Breeding.withdraw')

local kept = cycle('with kanto_ribbons')
T.check(kept.ribbons and kept.ribbons.CHAMPION == true, 'CHAMPION survives the Day-Care')
T.check(kept.ribbons and kept.ribbons.NATIONAL == true, 'NATIONAL survives the Day-Care')
T.eq(kept.hp, kept.maxHp, 'HP is full (engine rebuild still applies)')
-- An older save can already have either parent deposited when Ribbons loads.
-- Exercise Save.save/load with a private, in-memory persistence filesystem.
-- The second reload checks the stored ribbon BEFORE invoking any listener.
local Save = require('src.core.gen2.Save')
local fs = T.sdk.memfs({})
fs.remove = function(path) return fs.write(path, nil) end
require('src.core.SaveData').portableFs = function() return fs end
local function reload(save)
  assert(Save.save(save))
  local loaded, recovered, err = Save.load('crystal', data)
  assert(loaded and not recovered, err or 'unexpected backup recovery')
  return loaded
end
for _, side in ipairs({ 'man', 'lady' }) do
  local save = Save.newGame({ playerName = 'TEST' })
  save.party = newSave().party
  local parent = save.party[1]
  parent.nickname, parent.purified = side, true
  parent.ribbons = { CHAMPION = true }
  assert(Breeding.deposit(data, save, side, 1))
  save = reload(save)
  mod.events:emit('save.loaded', { save = save })
  parent = save.dayCare[side].mon
  T.check(parent.ribbons.NATIONAL == true, side .. ': earned National while deposited')
  T.eq(nationalAwards[side], 1, side .. ': one National award on load')
  save = reload(save)
  parent = save.dayCare[side].mon
  T.check(parent.purified and parent.ribbons.NATIONAL and parent.ribbons.CHAMPION,
    side .. ': both ribbons persisted before the second sync')
  mod.events:emit('save.loaded', { save = save })
  T.eq(nationalAwards[side], 1, side .. ': still exactly one National award after reload')
  local ok, returned = Breeding.withdraw(data, save, side)
  T.check(ok and returned ~= parent and returned.ribbons.NATIONAL and returned.ribbons.CHAMPION,
    side .. ': withdrawal returns both ribbons before another sync')
end
local excluded = { party = {}, boxes = {}, dayCare = {
  man = { mon = { purified = "true" } }, lady = { mon = { purified = true, isEgg = true } },
  egg = { purified = true, isEgg = true },
} }
mod.events:emit('save.loaded', { save = excluded })
T.eq(excluded.dayCare.man.mon.ribbons, nil, 'string purified flag earns nothing')
T.eq(excluded.dayCare.lady.mon.ribbons, nil, 'Egg in a parent slot earns nothing')
T.eq(excluded.dayCare.egg.ribbons, nil, 'pending Day-Care Egg earns nothing')
T.finish('Ribbons Day-Care')
