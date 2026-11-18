return function(game)
 local H={game=game,evidence={}}
 local Runtime=require('src.mods.Runtime')
 local Save=require('src.core.gen2.Save')
 local Mon=require('src.battle.gen2.Mon')
 local Party=require('src.ui.gen2.PartyMenu')
 local ScriptMenu=require('src.ui.gen2.ScriptMenu')
 local BattleState=require('src.ui.gen2.BattleState')
 local P=assert(loadfile('mods/trainer_journey/progression.lua'))()
 local api=assert(game.mods.exports.trainer_journey.trainer_journey)
 -- Observe offered rows; leave callbacks, choices and all outcomes untouched.
 local open=api.openCheckMenu
 api.openCheckMenu=function(opts)
  H.offered=opts.rows
  local result=open(opts);H.menuState=game.stack:top();return result
 end
 function H.wait(n)for _=1,n do coroutine.yield()end end
 function H.tap(key)
  game.input.pressQueue[#game.input.pressQueue+1]=key
  H.wait(2);game.input.state[key]=false;H.wait(2)
 end
 function H.shot(name)
  game.capturePath=os.getenv('MOD_LAB_OUTPUT')..'/'..name..'.png'
  for _=1,160 do if not game.capturePath then return end;H.wait(1)end
 end
 function H.springView(name)
  local Preview=require('src.world.gen2.MapPreview')
  local world=game.world
  local baker=Preview.baker({gen2Tilesets=game.data.gen2Tilesets})
  local background=assert(Preview.imageFor(baker,world.map))
  local canvas=love.graphics.newCanvas(272,160)
  local previous=love.graphics.getCanvas()
  love.graphics.push('all');love.graphics.setCanvas(canvas)
  love.graphics.clear(0,0,0,1);love.graphics.setColor(1,1,1,1)
  love.graphics.draw(background,-12*16,-3*16)
  for _,e in ipairs(world.entities)do if e.draw then e:draw(-12*16,-3*16,1)end end
  love.graphics.setCanvas(previous);love.graphics.pop()
  local data=canvas:newImageData():encode('png'):getString()
  local f=assert(io.open(os.getenv('MOD_LAB_OUTPUT')..'/'..name..'.png','wb'));f:write(data);f:close();canvas:release()
  local clear=true
  for x=14,25 do
   clear=clear and world.map:isWalkableCell(x,9)
   for _,e in ipairs(world.entities)do
    if e~=world.player and e.cellX==x and e.cellY==9 then clear=false end
   end
  end
  H.check(clear,'Continuous route passage remains walkable and free of actors')
 end
 function H.result(text)
  local f=assert(io.open(os.getenv('MOD_LAB_RESULT'),'w'));f:write(text);f:close()
 end
 function H.check(ok,why)
  if not ok then
   H.shot('failure');H.result('FAIL '..why..'\n'..table.concat(H.evidence,'\n'))
   love.event.quit(1);error(why,0)
  end
  H.evidence[#H.evidence+1]=why
  print('[lab] '..why)
 end
 function H.state(id)return game.mods.modSave[id or 'johto_quest_pack'] or {}end
 function H.topKind()
  local top=game.stack:top();local class=top and getmetatable(top)
  if class==ScriptMenu then return 'menu' end
  if class==Party then return 'party' end
  if class==BattleState then return 'battle' end
  return top and 'text' or nil
 end
 function H.advance(limit)
  local idle=0
  for frame=1,limit or 3600 do
   local kind=H.topKind()
   if kind=='menu' or kind=='party' or kind=='battle' then return kind end
   local w=game.world
   if not kind and not w:busy() then idle=idle+1 else idle=0 end
   if idle>35 then return 'idle' end
   if idle==0 and frame%12==0 then H.tap('a')else H.wait(1)end
  end
  H.check(false,'Dialogue or movement stalled; top='..tostring(H.topKind()))
 end
 function H.choose(fragment)
  H.check(H.advance()=='menu' and game.stack:top()==H.menuState,'Reached choice: '..fragment)
  local wanted
  for i,row in ipairs(H.offered or {})do
   local label=tostring(row.reply or row.label or ''):gsub('%s+',' ')
   if label:find(fragment,1,true)then wanted=i;break end
  end
  if not wanted then
   local labels={};for _,r in ipairs(H.offered or {})do labels[#labels+1]=tostring(r.reply or r.label)end
   H.check(false,'Missing choice '..fragment..' in '..table.concat(labels,' / '))
  end
  local menu=game.stack:top()
  for _=1,#H.offered do
   if menu.row==wanted then break end
   H.tap('down')
  end
  H.check(menu.row==wanted,'Cursor selected expected row')
  H.tap('a')
 end
 function H.idle()H.check(H.advance()=='idle','Returned to free play')end
 function H.seed(species,level)
  local s=Save.newGame();game:adoptSave(s);Runtime.emit('save.created',{save=s})
  local j=s.trainerJourney
  local p=P.new();p.traitCreation=true;assert(P.create(p,{'performance','deception','pokemon_care'},{'strange_days'}))
  j.career='RESEARCHER';j.progression=p;j.settings.johtoGatesPrompted=true;j.settings.expGuardPrompted=true
  s.player.money=3000;s.party={assert(Mon.new(game.data,species or 'RATTATA',level or 12))}
  game:continueGame(s);H.wait(5);game.stack:clear()
  return s,j,p
 end
 function H.enter(map,x,y,facing)
  H.check(not game.world:busy() and not game.stack:top(),'No unfinished action before map change')
  game.world:setMap(map,x,y,facing or 'up');H.wait(35)
 end
 function H.actor(name)
  for _,n in ipairs(game.world.npcs or {})do if n.def and n.def.name==name then return n end end
 end
 function H.talk(name)
  local w=game.world;local n=H.actor(name)
  H.check(n~=nil,'Actor present: '..name)
  local directions={{0,1,'up'},{0,-1,'down'},{1,0,'left'},{-1,0,'right'}}
  local found
  for _,d in ipairs(directions)do
   local x,y=n.cellX+d[1],n.cellY+d[2];local free=w.map:isWalkableCell(x,y) and not w.map:warpAtCell(x,y)
   for _,e in ipairs(w.entities)do if e~=w.player and e.cellX==x and e.cellY==y then free=false end end
   if free then
    -- Scenario navigation only. NPC interaction itself uses the real A input.
    w.player.cellX,w.player.cellY,w.player.px,w.player.py=x,y,x*16,y*16
    w.player.facing=d[3];w.player.moving=false;w.player.turnTimer=0;found=true;break
   end
  end
  H.check(found,'Walkable interaction position: '..name)
  H.tap('a')
  local opposite={up='down',down='up',left='right',right='left'}
  H.check(n.facing==opposite[w.player.facing],'Speaking actor faces the player: '..name)
  if name=='JQP_BUCK' and os.getenv('MOD_LAB_CAPTURE')=='1' and not H.buckCaptured then
   H.buckCaptured=true;H.wait(35);H.shot('buck-facing')
  end
 end
 function H.party()
  H.check(H.advance()=='party','Real party selector opened');H.tap('a')
 end
 function H.saveReload()
  H.idle();H.check(game:writeSave()~=false,'Saved through real engine')
  local s=Save.load('crystal');H.check(s~=nil,'Read saved Crystal game')
  game:continueGame(s);H.wait(60);H.idle();return s
 end
 function H.finish()
  H.check(#Runtime.errors==0,'No mod runtime errors')
  H.check(not game.world.vm.failedVerbs and not game.world.vm.unknownVerbs,'No rejected script commands')
  H.result('PASS '..os.getenv('MOD_LAB_CASE')..' live-engine test\n'..table.concat(H.evidence,'\n')..'\n')
  love.event.quit(0)
 end
 H.check(game.phase=='play' and #game.mods.errors==0,'Real engine and packaged mods loaded without errors')
 return H
end
