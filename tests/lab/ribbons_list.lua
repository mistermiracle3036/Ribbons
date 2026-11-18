-- the ribbons list as a list with the text box.
-- Opens the REAL KantoRibbonsDetail on a Pokemon carrying a spread of
-- ribbons, so the layout is read off the game rather than off a mock.
-- Shoots the first page, then again a few rows down, so the cursor moving
-- and the text box following it are both visible.
return function(game)
 local dropped=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/prelude.lua'))()(game)
 local H=assert(loadfile(os.getenv('MOD_LAB_ROOT')..'/common.lua'))()(game)
 for _,line in ipairs(dropped) do H.evidence[#H.evidence+1]='benign: '..line end
 local Save=require('src.core.gen2.Save')
 local Screens=require('src.ui.Screens')
 local save=Save.newGame()
 game:adoptSave(save)
 require('src.mods.Runtime').emit('save.created',{save=save})
 game:continueGame(save)
 H.wait(5)
 game.stack:clear()
 H.wait(5)

 -- A new save has an EMPTY party -- the starter comes from Elm, which this
 -- lab never reaches. So make one, the way common.lua does.
 local Mon=require('src.battle.gen2.Mon')
 local mon=assert(Mon.new(game.data,'TEDDIURSA',24),'Mon.new returned nil')
 mon.nickname='TEDDIURSA'
 save.party={mon}
 H.check(save.party[1]~=nil,'a party Pokemon exists to decorate')
 H.evidence[#H.evidence+1]='mon species='..tostring(mon.species)
  ..' nick='..tostring(mon.nickname)

 -- A spread wide enough to scroll: a story ribbon, a bought one, the Gen 2
 -- one, and a full contest ladder so the four ranks sit together and their
 -- shared medallion / per-rank colour can be judged side by side.
 mon.ribbons=mon.ribbons or {}
 for _,id in ipairs({'STARTER','HALL_OF_FAME','BEST_FRIENDS','SUMMIT',
                     'GORGEOUS','COOL','COOL_SUPER','COOL_HYPER',
                     'COOL_MASTER','BEAUTY','TOUGH_MASTER'}) do
  mon.ribbons[id]=true
 end

 -- Trainer Journey pushes a picker on a new game and it draws over the
 -- bottom-left, which is where the text box goes. Clear right before.
 game.stack:clear()
 H.wait(5)
 local ok,err=pcall(Screens.push,game,'KantoRibbonsDetail',mon)
 H.check(ok,'KantoRibbonsDetail opened: '..tostring(err))
 H.wait(20)
 local screen=game.stack:top()
 H.check(screen~=nil,'the ribbons screen is on the stack')
 if screen then
  local fields={}
  for k,v in pairs(screen) do fields[#fields+1]=k..':'..type(v) end
  table.sort(fields)
  H.evidence[#H.evidence+1]='screen fields -- '..table.concat(fields,' ')
  H.evidence[#H.evidence+1]='cur='..tostring(screen.cur)
 end
 H.shot('ribbons-list-top')

 -- walk the cursor down past the first window so the scroll and the text
 -- box change together
 if screen then
  screen.cur=6
  H.wait(20)
  H.evidence[#H.evidence+1]='cur moved to '..tostring(screen.cur)
  H.shot('ribbons-list-scrolled')
 end

 H.result('PASS\n'..table.concat(H.evidence,'\n'))
 love.event.quit(0)
end
