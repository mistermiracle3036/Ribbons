-- REQUESTS 1620: the ribbons screen under UI Theme's ANIMA look.
-- Sets ui_theme's own `theme` option and opens the REAL screen, so the
-- picture is the game's, not a mock. MOD_LAB_THEME picks anima or vanilla
-- (default anima) and names the shot, so one file captures both.
--
-- Spec: exchange/outbox/ui-theme/ANIMA_LOOK_SPEC.md. The mod never asks
-- which theme is on; it fills its ground from Chrome.DEFAULT_BOX_PALETTE[1]
-- and UI Theme's wraps do the rest. Compare the rendered GBC panel
-- with each theme's paper and capture the selected look.
return function(game)
 local dropped=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/prelude.lua'))()(game)
 local H=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/common.lua'))()(game)
 for _,line in ipairs(dropped) do H.evidence[#H.evidence+1]='benign: '..line end
 local theme=os.getenv('MOD_LAB_THEME') or 'anima'

 H.check(theme=='anima' or theme=='vanilla','supported capture theme')
 local manager=require('src.mods.ManagerState').new(game)

 local Save=require('src.core.gen2.Save')
 local Screens=require('src.ui.Screens')
 local save=Save.newGame()
 game:adoptSave(save)
 require('src.mods.Runtime').emit('save.created',{save=save})
 game:continueGame(save)
 H.wait(10)
 game.stack:clear()
 H.wait(5)

 -- a new save has an empty party; make our own, as ribbons_list does
 local Mon=require('src.battle.gen2.Mon')
 local mon=assert(Mon.new(game.data,'TEDDIURSA',24),'Mon.new returned nil')
 mon.nickname='TEDDIURSA'
 save.party={mon}
 mon.ribbons={}
 for _,id in ipairs({'STARTER','HALL_OF_FAME','BEST_FRIENDS','SUMMIT',
                     'NATIONAL','GORGEOUS','COOL','COOL_SUPER','COOL_HYPER',
                     'COOL_MASTER','BEAUTY'}) do
  mon.ribbons[id]=true
 end

 game.stack:clear()
 H.wait(5)
 local state=Screens.push(game,'KantoRibbonsDetail',mon)
 H.check(state==game.stack:top() and state.screenId=='KantoRibbonsDetail','Ribbons detail is on top')

 -- Check the first draw after each option change. Isolate the 160x144 panel
 -- from phone letterboxing and postprocessing. Magenta catches a missing fill.
 local palette=require('src.render.GbcPalette')
 palette.setCustomRamp(nil)
 palette.setMode('gbc')
 local G=love.graphics
 for _,look in ipairs({theme=='anima' and 'vanilla' or 'anima',theme}) do
  manager:setOption('ui_theme','theme',look)
  local canvas=G.newCanvas(160,144)
  G.push('all')
  G.setCanvas(canvas)
  G.origin()
  G.setScissor()
  G.setShader()
  G.clear(1,0,1,1)
  state:draw()
  G.pop()
  local pixels=canvas:newImageData()
  local r,g,b=pixels:getPixel(156,90)
  pixels:release()
  canvas:release()
  local rgb=('%d,%d,%d'):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5))
  local expected=look=='anima' and '216,248,216' or '255,255,255'
  H.check(rgb==expected,look..' panel paper '..rgb..' (expected '..expected..')')
 end
 H.wait(2)
 H.shot('ribbons-'..theme)

 H.result('PASS\n'..table.concat(H.evidence,'\n'))
 love.event.quit(0)
end
