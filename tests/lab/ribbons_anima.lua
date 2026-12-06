-- REQUESTS 1620: the ribbons screen under UI Theme's ANIMA look.
-- Sets ui_theme's own `theme` option and opens the REAL screen, so the
-- picture is the game's, not a mock. MOD_LAB_THEME picks anima or vanilla
-- (default anima) and names the shot, so one file captures both.
--
-- Spec: exchange/outbox/ui-theme/ANIMA_LOOK_SPEC.md. The mod never asks
-- which theme is on; it fills its ground from Chrome.DEFAULT_BOX_PALETTE[1]
-- and UI Theme's wraps do the rest. This case only sets the option a
-- player would set.
return function(game)
 local dropped=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/prelude.lua'))()(game)
 local H=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/common.lua'))()(game)
 for _,line in ipairs(dropped) do H.evidence[#H.evidence+1]='benign: '..line end
 local theme=os.getenv('MOD_LAB_THEME') or 'anima'

 local LauncherMods=require('src.mods.LauncherMods')
 local okOpt=LauncherMods.setModOptions('ui_theme',{ theme=theme })
 H.check(okOpt,'set ui_theme theme='..theme)
 H.evidence[#H.evidence+1]='theme option set to '..theme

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
 local ok,err=pcall(Screens.push,game,'KantoRibbonsDetail',mon)
 H.check(ok,'KantoRibbonsDetail opened: '..tostring(err))
 H.wait(25)
 H.check(game.stack:top()~=nil,'the ribbons screen is on the stack')
 H.shot('ribbons-'..theme)

 H.result('PASS\n'..table.concat(H.evidence,'\n'))
 love.event.quit(0)
end
