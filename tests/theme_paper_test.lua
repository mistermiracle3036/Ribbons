-- From engine/: luajit <mod>/tests/theme_paper_test.lua <mod> <UI-Theme>
-- Run in a fresh Lua process. Use both mod entries and the engine's draw
-- functions; observe the solid fill and its palette uniform without a GPU.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")
require("src.core.GameVersion").current = "crystal"
local G = love.graphics
G.newShader = function()
  return { send = function(shader, uniform, value)
    if uniform == "pal0" then shader.paper = { unpack(value) } end
  end }
end

local function stub()
  return setmetatable({}, {
    __index = function(t, key) local v = stub(); rawset(t, key, v); return v end,
    __call = function() end,
  })
end

local screens, options = {}, { theme = "vanilla" }
local function install(id, dir)
  local mod = stub()
  mod.id, mod.path = id, dir
  mod.read = function(_, file)
    local f = assert(io.open(dir .. "/" .. file, "rb"))
    local src = f:read("*a"); f:close(); return src
  end
  mod.options.get = function(_, key) return options[key] end
  mod.content.screens.register = function(_, name, def) screens[name] = def end
  assert(loadfile(dir .. "/main.lua"))()(mod)
end
install("ui_theme", assert(arg[2]))
install("kanto_ribbons", assert(arg[1]))

local Game2 = require("src.core.Game2")
local Stack = require("src.core.StateStack")
local stack = setmetatable({states = {}}, { __index = Stack })
local game = setmetatable({stack = stack, phase = "play", world = {map = {}}}, { __index = Game2 })
local mon = { species = "PIDGEY" }
local state = screens.KantoRibbonsDetail.new(game, mon)
stack:push(state)

local panel, surround
G.rectangle = function(mode, x, y, w, h)
  if mode ~= "fill" or x ~= 0 or y ~= 0 then return end
  local shader = G.getShader()
  local rgb = shader and shader.paper or { G.getColor() }
  local value = ("%d,%d,%d"):format(math.floor(255 * rgb[1] + .5),
    math.floor(255 * rgb[2] + .5), math.floor(255 * rgb[3] + .5))
  if w == 160 and h == 144 then panel = value end
  if w == 320 and h == 640 then surround = value end
end
local white, green = "255,255,255", "216,248,216"
local function checkSwitches(label)
  for _, theme in ipairs({ "anima", "vanilla" }) do
    -- Seed the opposite palette through its normal engine entry point.
    options.theme = theme == "anima" and "vanilla" or "anima"
    require("src.ui.gen2.Chrome").clear()
    options.theme, panel = theme, nil
    state:draw()
    T.eq(panel, theme == "anima" and green or white, label .. ": first " .. theme .. " draw")
  end
end
checkSwitches("empty")

-- Report the current portrait composition for Desk without locking a choice in.
options.theme = "anima"
require("src.ui.gen2.Chrome").clear()
panel, surround = nil, nil
game:drawScene(320, 640)
print("Portrait draw commands: surround=" .. tostring(surround) .. " panel=" .. tostring(panel))

mon.ribbons = { NATIONAL = true }
state = screens.KantoRibbonsDetail.new(game, mon)
checkSwitches("populated")

-- Shaderless Chrome.paletteFill paints white. The page still needs the
-- same raw paper when there is no shader on the fallback renderer.
G.newShader = nil
mon.ribbons = {}
state = screens.KantoRibbonsDetail.new(game, mon)
checkSwitches("shaderless")
T.finish("Ribbons theme paper")
