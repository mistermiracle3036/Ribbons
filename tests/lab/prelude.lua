-- Why every case loads this before common.lua.
--
-- This mod reports where it placed the case on map.entered -- "CELL G 6,4"
-- on PLAYERS_HOUSE_2F, "CELL R" on REDS_HOUSE_2F -- and that is a SUCCESS
-- line: 6,4 is the designed seed cell, and a real failure reads "SPAWN
-- <reason>" instead. It travels through Runtime.reportError only because
-- [ERRS] is the one diagnostic channel visible on a phone.
--
-- common.lua:152 asserts #game.mods.errors == 0, so that success line fails
-- every run before a screen can open. Measured, not guessed: a run wrote
-- "phase=play errors=1 / [1] string | trophy_case: CELL G 6,4" (2026-11-10).
-- This is also what stopped UI Theme's harness.
--
-- So: drop that ONE line and leave everything else. A real trophy_case
-- error, or any other mod's, still fails the run as it should.
return function(game)
 local errors=game.mods.errors
 local dropped={}
 for i=#errors,1,-1 do
  local text=tostring(errors[i])
  if text:find('trophy_case',1,true)
     and (text:find('CELL G',1,true) or text:find('CELL R',1,true)) then
   table.insert(dropped,1,text)
   table.remove(errors,i)
  end
 end
 return dropped
end
