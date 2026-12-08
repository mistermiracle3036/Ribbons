-- Ribbons: permanent per-Pokemon ribbons for Gen 1 and Gen 2.
--
-- Ribbons are stored on the Pokemon table itself (mon.ribbons.ID = true).
-- Mons serialize straight into the save, so this needs no save-schema
-- work and the ribbon travels with the mon through boxes and trades.
--
-- Every ribbon is awarded automatically. Two paths, and a ribbon should
-- support both wherever the data allows:
--
--   LIVE    -- tagged the moment its triggering engine event fires.
--   SYNC    -- recomputed from save state on load, so a save that
--              predates this mod (or predates a newly added ribbon)
--              catches up on its own with no player intervention.
--
-- The sync path is the important one and the reason this mod does not
-- ask the player to tag anything by hand. If a ribbon can't be synced
-- from save state, say so in ribbons_design.md rather than shipping a
-- guess -- a wrong automatic award is worse than a late one, because
-- nothing here revokes a ribbon it didn't just grant.

-- Which starter the player chose is permanently recorded in the save as
-- an event flag, set by the lab script the same moment the ball is taken
-- (data/scripts/oaks_lab.lua's starterBall, oaks_lab_yellow.lua:202).
-- That flag is what makes retroactive detection exact rather than a
-- guess: it survives evolution, boxing, party reordering and nicknaming.
--
-- Evolutions are listed so an already-evolved starter is still found on
-- an existing save.
local STARTER_FLAGS = {
  EVENT_CHOSE_BULBASAUR  = { "BULBASAUR", "IVYSAUR", "VENUSAUR" },
  EVENT_CHOSE_CHARMANDER = { "CHARMANDER", "CHARMELEON", "CHARIZARD" },
  EVENT_CHOSE_SQUIRTLE   = { "SQUIRTLE", "WARTORTLE", "BLASTOISE" },
  EVENT_CHOSE_PIKACHU    = { "PIKACHU", "RAICHU" }, -- Yellow's lab Pikachu
}

return function(mod)
  -- Same schema/pattern as Pokemon Snag's dev_replay_meowth_quest:
  -- a toggle row is { key, type = "toggle", label, default }
  -- (src/mods/ManagerState.lua's buildOptionRows), mod.options:get(key)
  -- always reads the live value, default false so it ships inert for
  -- every real player. Checked fresh in syncAll below, so flipping it
  -- mid-session takes effect on the very next sync -- no restart.
  mod.options:define({
    -- Off by default, and deliberately a choice rather than something
    -- detected. Renderer:setUISize accepts ANY width from 160 to 640
    -- without consulting the physical display (Renderer.lua:196-201), so
    -- asking for the wide canvas on a narrow phone does not fail -- it
    -- succeeds and scales the same screen down, making every glyph
    -- physically smaller. Wider is only better when the display is
    -- actually wide, and the mod cannot know that better than the player
    -- looking at it.
    --
    -- GEN 1 ONLY, and inert rather than broken on Gold: Game2:draw never
    -- calls setUISize or asks a state for uiSize/sgbPalettes at all -- it
    -- blits a fixed 160x144 through GBCFX and letterboxes the rest. So on
    -- a Gold boot this toggle simply does nothing, which is the right
    -- failure. Do not "fix" it by reaching into Gold's draw path.
    { key = "wide_screen", type = "toggle",
      label = "Wide ribbons screen", default = false },
    { key = "dev_give_lead_all_ribbons", type = "toggle",
      label = "[DEV] Give lead all ribbons", default = false },
    -- No-ops unless the Happiness mod is installed; see
    -- devMaxLeadHappiness for why it only raises an existing value.
    { key = "dev_max_lead_happiness", type = "toggle",
      label = "[DEV] Max lead happiness", default = false },
  })

  -- ------- catalog

  local source = mod:read("ribbons.lua")
  local catalog
  if source then
    local chunk, compileErr = load(source, "@" .. mod.path .. "/ribbons.lua")
    if chunk then
      local ok, result = pcall(chunk)
      if ok then catalog = result
      else mod.log:error("ribbons.lua failed to run: %s", tostring(result)) end
    else
      mod.log:error("ribbons.lua did not compile: %s", tostring(compileErr))
    end
  else
    mod.log:error("ribbons.lua missing from %s -- reinstall the mod", mod.path)
  end
  catalog = catalog or {}

  local function ribbonName(id)
    for _, r in ipairs(catalog) do
      if r.id == id then return r.name end
    end
    return id
  end

  -- ------- award primitives

  local function hasRibbon(mon, id)
    return mon ~= nil and mon.ribbons ~= nil and mon.ribbons[id] == true
  end

  local function inCatalog(id)
    for _, r in ipairs(catalog) do
      if r.id == id then return true end
    end
    return false
  end

  local function isEgg(mon)
    return type(mon) == "table" and mon.isEgg == true
  end

  local function awardRibbon(mon, id, why)
    if not mon or isEgg(mon) or hasRibbon(mon, id) then return false end
    mon.ribbons = mon.ribbons or {}
    mon.ribbons[id] = true
    mod.log:info("awarded %s to %s (%s)", ribbonName(id),
      mon.nickname or mon.species or "?", why or "earned")
    return true
  end

  -- every mon in the save, party first: the party is both the likelier
  -- home for a starter and the tiebreak we want if a save somehow has
  -- two equally valid candidates
  --
  -- An Egg is not in the list: it earns nothing
  -- until it hatches, and the next sync after hatching picks it up. An award
  -- on an Egg told the player it would hatch shiny (or flawless) before it
  -- did. Breeding marks the slot mon.isEgg (engine v0.4.8
  -- src/core/gen2/Breeding.lua:174-175, 649).
  -- withEggs is only for taking a ribbon BACK (syncShiny, 0.25.6); nothing
  -- is ever awarded through it.
  local function eachMon(save, withEggs)
    local out = {}
    local function add(mon)
      if withEggs or not isEgg(mon) then out[#out + 1] = mon end
    end
    for _, mon in ipairs(save.party or {}) do add(mon) end
    -- Boxes are created on demand (Gen 2 Boxes.box, engine v0.4.8
    -- src/core/gen2/Boxes.lua:77-84), so save.boxes can have holes -- Box 14
    -- used while Box 7 never was. ipairs stopped at the first hole and every
    -- box after it was never synced. Walk the
    -- keys that exist, in box order, as the engine's own Mon.eachSaveMon
    -- does with pairs.
    local keys = {}
    for k, box in pairs(save.boxes or {}) do
      if type(k) == "number" and type(box) == "table" then keys[#keys + 1] = k end
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
      for _, mon in ipairs(save.boxes[k]) do add(mon) end
    end
    return out
  end

  -- ------- STARTER: sync
  --
  -- A starter is: the right species family for the save's EVENT_CHOSE_*
  -- flag, AND originally the player's own. The OT check (stampOT,
  -- src/battle/BattleState.lua:510) is what keeps a *traded* Charizard
  -- from being mistaken for the Charmander you picked in the lab --
  -- a traded mon carries the other trainer's name and id.

  local function starterFamily(save)
    local flags = save and save.flags
    if not flags then return nil end
    for flag, family in pairs(STARTER_FLAGS) do
      if flags[flag] then return family, flag end
    end
    return nil
  end

  -- ------- STARTER on Gold: the cart itself recorded the choice
  --
  -- Gold needs none of Gen 1's workarounds. EVENT_GOT_CYNDAQUIL_FROM_ELM
  -- (27) / _TOTODILE_ (28) / _CHIKORITA_ (29) are REAL wEventFlags bits
  -- from the cartridge, set by Elm's own gift script -- verified in
  -- tests/drivers/gold/flag_names.lua and Vm.lua's setevent. Being real
  -- cart bits they also survive a .sav import, so the imported-save hole
  -- that needed starterFromOwnership on Gen 1 does not exist here.
  --
  -- Gen 2 event flags are NUMERIC bit indices, not string keys
  -- (src/world/gen2/Events.lua): save.events[floor(id/8)] holds the byte,
  -- bit id%8. Read straight off the save table so this stays a pure
  -- save-state resolver like everything else in this file. On a Gen 1
  -- save, save.events does not exist and this returns nil instantly.
  --
  -- Breeding caveat, new to Gen 2: a bred Croconaw hatches with YOUR OT,
  -- so own-OT no longer guarantees uniqueness within the family. The
  -- flag still names the right FAMILY exactly; if breeding has produced
  -- several own-OT members, the shared candidate scan below applies the
  -- same party-before-boxes-with-a-warning rule as Yellow's two-Pikachu
  -- case. The 0.22.0 Hatched ribbon may later give hatchlings a marker
  -- worth excluding on; until then this is the honest tiebreak.
  local GOLD_STARTER_FLAGS = {
    { flag = 27, family = { "CYNDAQUIL", "QUILAVA", "TYPHLOSION" } },
    { flag = 28, family = { "TOTODILE", "CROCONAW", "FERALIGATR" } },
    { flag = 29, family = { "CHIKORITA", "BAYLEEF", "MEGANIUM" } },
  }

  local function goldEventFlag(save, id)
    local events = save and save.events
    if type(events) ~= "table" then return false end
    local row = events[math.floor(id / 8)]
    if type(row) ~= "number" then return false end
    return math.floor(row / (2 ^ (id % 8))) % 2 == 1
  end

  local function goldStarterFamily(save)
    for _, entry in ipairs(GOLD_STARTER_FLAGS) do
      if goldEventFlag(save, entry.flag) then
        return entry.family, ("gold event flag %d"):format(entry.flag)
      end
    end
    return nil
  end

  local function isOwnOT(mon, save)
    local player = save.player
    if not player then return true end -- pre-OT save: don't exclude anything
    if mon.otId ~= nil and player.id ~= nil then return mon.otId == player.id end
    if mon.ot ~= nil and player.name ~= nil then return mon.ot == player.name end
    return true
  end

  -- ------- STARTER: the imported-save fallback
  --
  -- Reported by LeHaz in the gen1recomp Discord: a Red save whose starter
  -- had long since become a VENUSAUR got no Starter Ribbon at all.
  --
  -- The cause is that EVENT_CHOSE_BULBASAUR / _CHARMANDER / _SQUIRTLE /
  -- _PIKACHU are gen1recomp's OWN flags, set by its lab script
  -- (data/scripts/oaks_lab.lua's starterBall, oaks_lab_yellow.lua:202).
  -- They are not real Gen 1 wEventFlags bits, so they have no bit to
  -- decode out of an imported .sav: src/save_convert/data/event_flags.lua
  -- (and the Yellow table) contain ZERO EVENT_CHOSE_* entries, and
  -- GenSave decodes "only bits with a known name"
  -- (save_convert/GenSave.lua:733-737). EVENT_GOT_STARTER (bit 34) IS a
  -- real bit and does survive.
  --
  -- So a save played start-to-finish inside gen1recomp is fine, and a
  -- save imported from a real cartridge arrives knowing that a starter
  -- was taken but not WHICH -- and starterFamily returned nil, so the
  -- resolver bailed silently. That is precisely the "save that predates
  -- the mod" case the whole retroactive design exists to serve.
  --
  -- Recovering it without guessing: in Gen 1 the only way to obtain a
  -- second starter-family Pokemon is a trade, and a traded mon carries
  -- the other trainer's OT. So an own-OT Pokemon in a starter family is
  -- the starter -- as long as there is exactly ONE. Two or more is
  -- genuinely ambiguous (a link trade from a friend playing the same
  -- game keeps their OT, but a self-trade between your own two carts
  -- would not), and this mod does not resolve ambiguity by guessing:
  -- nothing here revokes an award, so a wrong one is permanent.
  local function starterFromOwnership(save)
    if not (save.flags and save.flags.EVENT_GOT_STARTER) then return nil end
    local anyFamily = {}
    for _, family in pairs(STARTER_FLAGS) do
      for _, species in ipairs(family) do anyFamily[species] = true end
    end
    local candidates = {}
    for _, mon in ipairs(eachMon(save)) do
      if anyFamily[mon.species] and isOwnOT(mon, save) then
        candidates[#candidates + 1] = mon
      end
    end
    if #candidates == 1 then return candidates[1] end
    if #candidates > 1 then
      mod.log:warn("EVENT_GOT_STARTER is set with no EVENT_CHOSE_* flag " ..
        "(imported save?) and %d of your Pokemon are in a starter family " ..
        "-- cannot tell which was the starter, so no ribbon was placed",
        #candidates)
    end
    return nil
  end

  local function syncStarter(save)
    if not save then return end
    -- Cross-mod (ungated reader): a starter-granting mod marks its gift with
    -- mon.journeyStarter (Trainer Journey's trash starter -- a non-vanilla
    -- species like MANKEY that no EVENT_CHOSE_* flag or starter family would
    -- ever match). Trust the mark: that mon IS the player's starter. Reads the
    -- field only if present, so nothing changes for a vanilla starter.
    for _, mon in ipairs(eachMon(save)) do
      if mon.journeyStarter == true then
        if not hasRibbon(mon, "STARTER") then
          awardRibbon(mon, "STARTER", "mon.journeyStarter set by a starter-granting mod")
        end
        return
      end
    end
    local family, flag = starterFamily(save)
    if not family then
      -- Gold records the choice as numeric cart bits instead
      family, flag = goldStarterFamily(save)
    end
    if not family then
      -- no flag on either generation; try Gen 1's ownership fallback
      -- (its EVENT_GOT_STARTER guard keeps it inert on Gold)
      local mon = starterFromOwnership(save)
      if mon then
        awardRibbon(mon, "STARTER",
          "sole own-OT starter-family Pokemon (imported save, no " ..
          "EVENT_CHOSE_* flag)")
      end
      return
    end

    local inFamily = {}
    for _, species in ipairs(family) do inFamily[species] = true end

    local candidates = {}
    for _, mon in ipairs(eachMon(save)) do
      if inFamily[mon.species] and isOwnOT(mon, save) then
        if hasRibbon(mon, "STARTER") then return end -- already correct
        candidates[#candidates + 1] = mon
      end
    end

    if #candidates == 0 then
      -- released, traded away, or a Yellow save whose Pikachu was boxed
      -- into a lost save slot: nothing to tag, and inventing a target
      -- would be exactly the wrong-mon bug this path exists to avoid
      mod.log:info("%s is set but no untagged %s-family Pokemon of yours " ..
        "is in this save -- Starter Ribbon not placed", flag, family[1])
      return
    end

    if #candidates > 1 then
      -- e.g. a Yellow save with the lab Pikachu and a Viridian Forest
      -- Pikachu, both legitimately yours. Party-first ordering makes the
      -- pick stable rather than arbitrary; say so instead of implying
      -- certainty we don't have.
      mod.log:warn("%d of your Pokemon match the %s family -- awarding the " ..
        "Starter Ribbon to the first (party before boxes)", #candidates,
        family[1])
    end

    awardRibbon(candidates[1], "STARTER", "sync from " .. flag)
  end

  -- ------- STARTER: live
  --
  -- give_pokemon (src/script/Commands.lua) emits pokemon.before_give
  -- BEFORE the Pokemon object exists and BEFORE the lab script sets the
  -- flag, so there is nothing to award at that moment. The script.ended
  -- syncAll pass below runs after give_pokemon has placed the mon and
  -- set_flag has run -- so the sync resolver, the one already proven
  -- against every other save, is also the live award. One rule, not two
  -- that can disagree.

  -- ------- SNAG: sync + live
  --
  -- Snag Quest >= 0.7.4 sets mon.snagged = true at catch time, a
  -- persistent marker that rides into the party/box with the mon --
  -- that's the sync source. The live event covers older Snag Quest
  -- versions too: pokemon.caught carries ball = self.lastBall
  -- (src/battle/BattleState.lua:4470), so ball == "SNAG_BALL" at catch
  -- time is enough even without the marker.

  local function syncSnag(save)
    for _, mon in ipairs(eachMon(save)) do
      if mon.snagged then awardRibbon(mon, "SNAG", "sync from mon.snagged") end
    end
  end

  mod.events:on("pokemon.caught", function(ev)
    if ev and ev.ball == "SNAG_BALL" and ev.mon then
      awardRibbon(ev.mon, "SNAG", "caught with a Snag Ball")
    end
  end)

  -- ------- RARE: sync only (DVs never change, so sync is complete)
  --
  -- All four rolled DVs at 15. The HP DV is derived from their low bits
  -- (Stats.randomDVs, src/pokemon/Stats.lua:19), so 15/15/15/15 implies
  -- HP 15 too -- checking the four is checking all five.

  local function syncRare(save)
    for _, mon in ipairs(eachMon(save)) do
      local d = mon.dvs
      if type(d) == "table" and d.attack == 15 and d.defense == 15
          and d.speed == 15 and d.special == 15 then
        awardRibbon(mon, "RARE", "flawless DVs")
      end
    end
  end

  -- ------- TRAVELER: sync + live
  --
  -- Sync: OT differs from the player -- the same isOwnOT check the
  -- Starter resolver uses, inverted. Covers link trades (the received
  -- mon keeps the partner's OT) and NPC trades (Commands.trade stamps
  -- ot = "TRAINER" with a random id) alike, retroactively.
  -- Live: trade.completed (src/link/Protocol.lua:400) for link trades;
  -- NPC trades are picked up by the script.ended sync pass below.

  local function syncTraveler(save)
    for _, mon in ipairs(eachMon(save)) do
      if not isOwnOT(mon, save) then
        awardRibbon(mon, "TRAVELER", "sync from foreign OT")
      end
    end
  end

  mod.events:on("trade.completed", function(ev)
    if ev and ev.received then
      awardRibbon(ev.received, "TRAVELER", "received in a trade")
    end
  end)

  -- ------- EFFORT: sync (statExp only ever grows, capped at 65535 by
  -- src/battle/Experience.lua:60, so once true it stays true)

  local EFFORT_MAX = 65535
  local function syncEffort(save)
    for _, mon in ipairs(eachMon(save)) do
      local se = mon.statExp
      if type(se) == "table"
          and (se.hp or 0) >= EFFORT_MAX
          and (se.attack or 0) >= EFFORT_MAX
          and (se.defense or 0) >= EFFORT_MAX
          and (se.speed or 0) >= EFFORT_MAX
          and (se.special or 0) >= EFFORT_MAX then
        awardRibbon(mon, "EFFORT", "all Stat Exp maxed")
      end
      -- Training (0.26.11): every stat's Stat Exp at least 25600, the step
      -- before Effort. Desk kr-followups-2026-12-08 Q8b, developer: "All
      -- stats 25600 (owner's pick)". Retroactive.
      if type(se) == "table" then
        local all = true
        for _, k in ipairs({ "hp", "attack", "defense", "speed", "special" }) do
          if (tonumber(se[k]) or 0) < 25600 then all = false break end
        end
        if all then awardRibbon(mon, "TRAINING", "all Stat Exp 25600+") end
      end
    end
  end

  -- ------- HALL_OF_FAME: sync
  --
  -- record_hall_of_fame (src/script/Commands.lua:753) appends one entry
  -- per induction to save.hallOfFame, each a list of
  -- { species, level, nickname } for the party at that moment. That
  -- record is the evidence; matching it back to living mons is:
  -- same species, same nickname (nil matches nil), your OT, and current
  -- level >= the recorded level (levels never go down). Party first,
  -- and each record row claims at most one mon per pass.
  --
  -- The induction itself runs inside a script, so the script.ended sync
  -- pass below doubles as the live award -- no separate path to drift.

  -- The two generations store the Hall of Fame differently, and the Gen 1
  -- shape silently reads as EMPTY on Gold -- ipairs over a table whose
  -- rows live under .teams yields nothing, so every induction would be
  -- invisible and no ribbon would ever land. Verified against
  -- src/core/gen2/HallOfFame.lua (v0.1.78):
  --   Gen 1:  save.hallOfFame = { entry, entry, ... }
  --           each entry a list of { species, level, nickname }
  --   Gold:   save.hallOfFame = { count = N, teams = { team, ... } }
  --           each team = { winCount, mons = { same row fields } }
  -- Both row shapes carry species/level/nickname, which is all the
  -- matcher reads -- so one adapter here and the resolvers below stay
  -- shared. Capability detection (is .teams a table?), not a version
  -- check, per the house rule.
  local function hofEntries(save)
    local hof = save.hallOfFame
    if type(hof) ~= "table" then return {} end
    if type(hof.teams) == "table" then
      local out = {}
      for _, team in ipairs(hof.teams) do
        if type(team) == "table" and type(team.mons) == "table" then
          out[#out + 1] = team.mons
        end
      end
      return out
    end
    return hof
  end

  local function syncHallOfFame(save)
    local hof = hofEntries(save)
    if #hof == 0 then return end
    local mons = eachMon(save)
    for _, entry in ipairs(hof) do
      for _, rec in ipairs(entry) do
        for _, mon in ipairs(mons) do
          if mon.species == rec.species
              and mon.nickname == rec.nickname
              and (mon.level or 0) >= (rec.level or 0)
              and isOwnOT(mon, save)
              and not hasRibbon(mon, "HALL_OF_FAME") then
            awardRibbon(mon, "HALL_OF_FAME",
              "sync from Hall of Fame record")
            break
          end
        end
      end
    end
  end

  -- ------- LEGEND: live only
  --
  -- "Beat the Champion with zero party faints." There is no separate
  -- signal for "this was the Champion battle" -- but a fresh Hall of
  -- Fame entry only ever appears immediately after one
  -- (record_hall_of_fame, data/scripts/story.lua:1175, runs from the
  -- Champion Room script right after the win). So: track whether ANY
  -- player-side mon faints during a battle (battle.started resets the
  -- flag, battle.fainted with battler.isPlayer sets it), and when
  -- syncHallOfFame notices a HoF entry it hasn't seen before, check
  -- whether the battle immediately preceding it was clean. Reuses the
  -- proven HoF detection rather than separately guessing which battle
  -- was the Champion fight.
  --
  -- Live only, deliberately: an existing save's history of faints
  -- during a past Champion battle isn't recorded anywhere, so this
  -- can't sync retroactively without guessing -- and a wrongly-awarded
  -- "flawless" ribbon is a worse failure than a missing one.

  local battleHadPlayerFaint = false

  mod.events:on("battle.started", function() battleHadPlayerFaint = false end)
  mod.events:on("battle.fainted", function(ev)
    if ev and ev.battler and ev.battler.isPlayer then
      battleHadPlayerFaint = true
    end
  end)

  local function syncLegend(save)
    -- through the same both-shapes adapter as syncHallOfFame, so a Gold
    -- induction (hof.teams) is seen here too instead of reading as an
    -- eternally-empty list
    local hof = hofEntries(save)
    -- "how many HoF entries this save has already been checked against"
    -- lives on the save itself, not a module-level counter -- a shared
    -- counter would leak state between separate saves (or, as caught in
    -- testing, between independent save tables in the same run)
    local seen = save._krSeenHofCount or 0
    if #hof <= seen then return end -- no new induction
    local justInducted = hof[#hof]
    save._krSeenHofCount = #hof
    if battleHadPlayerFaint then
      mod.log:info("Champion clear had at least one faint -- no Legend Ribbon")
      return
    end
    local mons = eachMon(save)
    for _, rec in ipairs(justInducted) do
      for _, mon in ipairs(mons) do
        if mon.species == rec.species and mon.nickname == rec.nickname
            and isOwnOT(mon, save) then
          awardRibbon(mon, "LEGEND", "flawless Champion clear")
          break
        end
      end
    end
  end

  -- ------- SHINY: sync only (DVs never change, so sync is complete)
  --
  -- Gen 1 has no shiny flag; the community-standard "virtual shiny" is
  -- the Gen 2 formula read back against Gen 1 DVs. The engine already
  -- implements exactly that in Stats.isShiny (src/pokemon/Stats.lua:90),
  -- so this calls it rather than re-deriving the DV rules here -- if the
  -- engine's definition ever changes, this follows it instead of
  -- silently disagreeing.

  local Stats = require("src.pokemon.Stats")

  -- Two ways to be shiny now, and the ribbon honours both.
  --
  -- The DV spread is the original: Gen 1 has no shiny flag, so "shiny" there
  -- IS the spread. Gen 2 added a real one -- Mon.lua's shiny.roll, a name
  -- "Gen 2 invents" (Mon.lua:588) -- and a mod answering that hook can make
  -- a Pokemon shiny while its DVs are an ordinary spread. Modern Battles'
  -- SPLIT DVS does exactly that, with its own 1-in-4096 roll.
  --
  -- NOT gated on the generation, and not on Modern Battles being installed.
  -- mon.shiny is simply nil on Gen 1, so reading it there changes nothing --
  -- capability, not a version check, which is this project's rule. Pokemon
  -- Snag reads it the same way.
  --
  -- The flag decides whenever it is there; the spread only when it is not
  --. An explicit `shiny = false` is the engine
  -- saying "not shiny" -- SPLIT DVS keeps a shiny-looking spread on a
  -- Pokemon whose own roll failed, and the summary shows no star. Same
  -- order as the engine's UnifiedRecords.shinyOf (src/mods/UnifiedRecords.lua:31-32).
  local function isShinyMon(mon)
    if mon.shiny ~= nil then return mon.shiny == true end
    return Stats.isShiny(mon.dvs)
  end

  -- Take back a SHINY that 0.25.2 and earlier gave wrongly (0.25.6). Only two cases, both provable from the save: the game says
  -- the Pokemon is NOT shiny (an explicit shiny = false), or it is still an
  -- Egg (it earns the ribbon again at the hatch if it hatches shiny). A
  -- shiny = true Pokemon, and a flagless one judged by its DVs, are never
  -- touched. Runs on every sync, so it lands on load; it is a no-op once
  -- the save is clean.
  local function takeBackShiny(save)
    for _, mon in ipairs(eachMon(save, true)) do
      if hasRibbon(mon, "SHINY") and (isEgg(mon) or mon.shiny == false) then
        mon.ribbons.SHINY = nil
        mod.log:info("took back Shiny Ribbon from %s (%s)",
          mon.nickname or mon.species or "?",
          isEgg(mon) and "still an Egg" or "not shiny")
      end
    end
  end

  -- ------- NATIONAL: a purified Shadow Pokemon (contract
  -- shadow-pokemon-purified)
  --
  -- Shadow Pokemon sets mon.purified = true at the shrine and never clears
  -- it, so this is permanent and retroactive like every other origin
  -- ribbon -- a Pokemon purified before this shipped gets the ribbon on
  -- its next save load. Gen III gave the National Ribbon for purifying a
  -- Shadow Pokemon, which is where the name comes from.
  --
  -- Ungated, like every reader here: it never asks whether Shadow Pokemon
  -- is installed, only whether the field is there. `== true` and not
  -- truthiness, so a stray string or number from some other writer awards
  -- nothing.
  local function awardPurified(mon)
    if type(mon) == "table" and mon.purified == true then
      awardRibbon(mon, "NATIONAL", "purified Shadow Pokemon")
    end
  end

  local function syncPurified(save)
    for _, mon in ipairs(eachMon(save)) do awardPurified(mon) end
    -- Parents can already be deposited when an older Crystal save is loaded.
    -- Only NATIONAL needs this lookup. The shared helper handles withdrawal.
    local dc = save.dayCare
    if type(dc) == "table" then
      if type(dc.man) == "table" then awardPurified(dc.man.mon) end
      if type(dc.lady) == "table" then awardPurified(dc.lady.mon) end
    end
  end

  -- ------- FOOTPRINT: 30 levels since caught (developer 2026-12-08, Desk
  -- card kr-followups-2026-12-08 Q6: "30 levels since caught"). Gen 2
  -- keeps the level a Pokemon was caught or hatched at (mon.caughtLevel:
  -- engine src/battle/gen2/Mon.lua Mon.new / setCaughtData; Breeding and
  -- Evolution carry it). A gift gets 0 (Mon.setGiftCaughtData, so the
  -- starter too) and Red has no field: "no caught level gets nothing", so
  -- only a positive number counts. Levels never go down, so once true it
  -- stays true.
  local FOOTPRINT_LEVELS = 30

  local function syncFootprint(save)
    for _, mon in ipairs(eachMon(save)) do
      local met, lv = mon.caughtLevel, mon.level
      if type(met) == "number" and met >= 1 and type(lv) == "number"
          and lv - met >= FOOTPRINT_LEVELS then
        awardRibbon(mon, "FOOTPRINT", ("level %d, caught at %d"):format(lv, met))
      end
    end
  end

  -- ------- region CHAMPIONS and MASTER_RANK: approved cross-mod fields
  -- (developer 2026-12-08, Desk Q4 "Approve both"; CONTRACTS.md
  -- champion-wins, champion-wins-ipc, wcs-class). World Coronation Series
  -- and Indigo Plateau Conference write them on the party when a region's
  -- Champion falls / MASTER class is reached. Read ungated and
  -- retroactively, like contestWins; an unknown region, a non-number count
  -- or any wcsClass but exactly "MASTER" awards nothing.
  local CHAMPION_RIBBONS = {
    SINNOH = "SINNOH_CHAMPION", HOENN = "HOENN_CHAMPION",
    KALOS = "KALOS_CHAMPION", ALOLA = "ALOLA_CHAMPION",
    GALAR = "GALAR_CHAMPION", PALDEA = "PALDEA_CHAMPION",
  }

  local function syncChampions(save)
    for _, mon in ipairs(eachMon(save)) do
      local wins = mon.championWins
      if type(wins) == "table" then
        for region, count in pairs(wins) do
          local id = CHAMPION_RIBBONS[region]
          if id and inCatalog(id) and type(count) == "number" and count > 0 then
            awardRibbon(mon, id, ("beat the %s Champion"):format(region))
          end
        end
      end
      if mon.wcsClass == "MASTER" then
        awardRibbon(mon, "MASTER_RANK", "WCS MASTER class")
      end
    end
  end

  -- ------- MARKS (group 8, 0.26.6, REQUESTS 2026). Developer 2026-12-08
  -- (Desk kr-series-ribbons-2026 Q4 "Yes, as written": "roll the mark when
  -- a wild Pokemon is caught, at the series' odds. Weather comes from Johto
  -- Seasons, time from the clock, Fishing from a rod catch"; card
  -- kr-followups-2026-12-08 Q2/Q3 "as written" for the Crystal equivalents
  -- and the birthday). Odds as Serebii's Sword/Shield and Scarlet/Violet
  -- mark pages state them (exchange/outbox/kanto_ribbons/
  -- MARK_ODDS_serebii_2026-12-08.md): time and weather 1/50, Fishing 1/25,
  -- Curry 1/50, Uncommon 1/50, Rare 1/1000, a personality mark 1/100 (one
  -- of 28 at random), Destiny 1/25 on the birthday. The pages do not say
  -- whether one Pokemon can roll two, so each is rolled on its own.
  -- Itemfinder, Gourmand, Alpha, Titan and Mightiest are given outright,
  -- as the approved equivalents read. Marks live in mon.ribbons like every
  -- ribbon here, so they travel and save the same way.
  local okClock, Clock = pcall(require, "src.core.gen2.Clock")
  if not okClock then Clock = nil end

  local PERSONALITY_MARKS = {
    "ROWDY", "ABSENT_MINDED", "JITTERY", "EXCITED", "CHARISMATIC", "CALMNESS",
    "INTENSE", "ZONED_OUT", "JOYFUL", "ANGRY", "SMILEY", "TEARY", "UPBEAT",
    "PEEVED", "INTELLECTUAL", "FEROCIOUS", "CRAFTY", "SCOWLING", "KINDLY",
    "FLUSTERED", "PUMPED_UP", "ZERO_ENERGY", "PRIDEFUL", "UNSURE", "HUMBLE",
    "THORNY", "VIGOR", "SLUMP",
  }
  local MIGHTIEST = { RAIKOU = true, ENTEI = true, SUICUNE = true,
    LUGIA = true, HO_OH = true, CELEBI = true }
  local TITANS = { SUDOWOODO = true, SNORLAX = true }

  -- the roller is swappable so the save test can force every branch
  local roll = function(n) return math.random(n) end
  mod.exports._setMarkRoll = function(fn) roll = fn or function(n) return math.random(n) end end

  local function mark(mon, suffix, why)
    local id = "MARK_" .. suffix
    if inCatalog(id) then awardRibbon(mon, id, why) end
  end

  local function isBerry(item)
    return type(item) == "string" and item:find("BERRY", 1, true) ~= nil
      and item ~= "BERRY_JUICE"
  end

  local function carriesBerry(save)
    for item, n in pairs(save.inventory or {}) do
      if isBerry(item) and type(n) == "number" and n > 0 then return true end
    end
    return false
  end

  -- Crystal's clock: MORN 4-9, DAY 10-17, NITE 18-3. Dusk is the last
  -- hour of the day.
  local function timeMark(save)
    local ok, hour = pcall(function() return Clock and Clock.hour(save) end)
    if not ok or type(hour) ~= "number" then return nil end
    if hour >= 4 and hour <= 9 then return "DAWN" end
    if hour >= 10 and hour <= 16 then return "LUNCHTIME" end
    if hour == 17 then return "DUSK" end
    return "SLEEPY_TIME"
  end

  -- Johto Seasons' existing per-map weather export (Johto-Seasons main.lua
  -- exports.weather -> buildWeatherState). Read-only and ungated: no Seasons
  -- or no weather today means no weather mark. Sandstorm has no Seasons
  -- source, so it comes from the battle's own sandstorm.
  local function weatherMark(mapId, battle)
    if battle and battle.weather == "sandstorm" then return "SANDSTORM" end
    local seasons = mod.find and (mod.find("seasons") or mod.find("seasonprobe"))
    local fn = seasons and seasons.exports and seasons.exports.weather
    if type(fn) ~= "function" or type(mapId) ~= "string" then return nil end
    local ok, st = pcall(fn, mapId)
    if not ok or type(st) ~= "table" then return nil end
    if st.storm == "rain" then return "STORMY" end
    if st.storm == "snow" then return "BLIZZARD" end
    if st.storm == "sun" then return "DRY" end
    if st.storm == "fog" or st.mist == true then return "MISTY" end
    if st.rain then return "RAINY" end
    if st.snow == true then return "SNOWY" end
    if st.weatherFamily == "overcast" then return "CLOUDY" end
    return nil
  end

  -- Birthday: Crystal's save has none, so it is the day this save first
  -- loaded Ribbons (developer, card kr-followups-2026-12-08 Q3). Stored once.
  local function birthday()
    local b = mod.save:get("birthday")
    if type(b) == "table" then return b end
    local t = os.date("*t")
    b = { month = t.month, day = t.day }
    mod.save:set("birthday", b)
    return b
  end

  local function isBirthday()
    local b, t = birthday(), os.date("*t")
    return b.month == t.month and b.day == t.day
  end

  -- The catch roll. Called from the pokemon.caught listener further down
  -- (it needs lastMapId and activeGame, which are declared there).
  local function rollMarks(mon, battle, save, mapId)
    if type(mon) ~= "table" or isEgg(mon) then return end
    if battle and battle.trainer then return end -- marks are for wild catches
    local species = mon.species
    if MIGHTIEST[species] then mark(mon, "MIGHTIEST", "a Legendary caught") end
    if TITANS[species] then mark(mon, "TITAN", "the road-blocker caught") end
    if species == "GYARADOS" and mapId == "LAKE_OF_RAGE" and isShinyMon(mon) then
      mark(mon, "ALPHA", "the red GYARADOS")
    end
    if isBerry(mon.item) then mark(mon, "GOURMAND", "held a Berry")
    elseif mon.item ~= nil then mark(mon, "ITEMFINDER", "held an item") end
    local t = save and timeMark(save)
    if t and roll(50) == 1 then mark(mon, t, "time of day") end
    local w = weatherMark(mapId, battle)
    if w and roll(50) == 1 then mark(mon, w, "weather") end
    if battle and battle.battleType == 4 -- Battle.BATTLETYPE_FISH, engine gen2 Battle.lua:179
        and roll(25) == 1 then
      mark(mon, "FISHING", "fished")
    end
    if save and carriesBerry(save) and roll(50) == 1 then mark(mon, "CURRY", "Berries carried") end
    if roll(50) == 1 then mark(mon, "UNCOMMON", "uncommon") end
    if roll(1000) == 1 then mark(mon, "RARE", "rare") end
    if roll(100) == 1 then
      local p = PERSONALITY_MARKS[roll(#PERSONALITY_MARKS)]
      mark(mon, p, "personality")
    end
    if isBirthday() and roll(25) == 1 then mark(mon, "DESTINY", "caught on the birthday") end
  end

  -- Jumbo / Mini: Crystal's own size, the Magikarp length rule
  -- (pokecrystal engine/events/magikarp.asm CalcMagikarpLength and
  -- data/events/magikarp_lengths.asm, read 2026-12-08), from the first two
  -- DV bytes and the OT ID. Reproduced as written, including the
  -- .BCLessThanDE bug that compares only the high byte. Jumbo = the largest
  -- length the routine can return, Mini = the smallest (approved
  -- equivalent). Derived from save state, so it is retroactive.
  local LENGTHS = {
    { 110, 1 }, { 310, 2 }, { 710, 4 }, { 2710, 20 }, { 7710, 50 },
    { 17710, 100 }, { 32710, 150 }, { 47710, 150 }, { 57710, 100 },
    { 62710, 50 }, { 64710, 20 }, { 65210, 5 }, { 65410, 2 }, { 65510, 1 },
  }
  local function rrc(x) return bit.band(bit.bor(bit.rshift(x, 1), bit.lshift(bit.band(x, 1), 7)), 0xFF) end

  local function lengthFromBC(b, c)
    if b == 0 and c < 10 then return 190 + c end
    local bc = b * 256 + c
    for i, row in ipairs(LENGTHS) do
      if b < math.floor(row[1] / 256) then
        local q = math.floor(((bc - row[1]) % 65536) / row[2]) % 256
        return q + 100 * (i + 1)
      end
    end
    return (1600 + bc - 65510) % 65536
  end
  mod.exports._lengthFromBC = lengthFromBC

  local function monLength(mon)
    local d, id = mon.dvs, mon.otId
    if type(d) ~= "table" or type(id) ~= "number" then return nil end
    local d0 = (d.attack or 0) % 16 * 16 + (d.defense or 0) % 16
    local d1 = (d.speed or 0) % 16 * 16 + (d.special or 0) % 16
    local b = bit.bxor(rrc(rrc(d0)), rrc(math.floor(id / 256) % 256))
    local c = bit.bxor(rrc(rrc(d1)), rrc(id % 256))
    return lengthFromBC(b, c)
  end

  local minLength, maxLength
  local function lengthBounds()
    if not minLength then
      minLength, maxLength = math.huge, -math.huge
      for b = 0, 255 do
        for c = 0, 255 do
          local l = lengthFromBC(b, c)
          if l < minLength then minLength = l end
          if l > maxLength then maxLength = l end
        end
      end
    end
    return minLength, maxLength
  end

  -- Partner: friendship at the cap after 100 battles in the party (approved
  -- equivalent). Ribbons counts each Pokemon's battles itself from this
  -- version on (mon.krPartyBattles), so battles from before are not known.
  local PARTNER_BATTLES = 100
  local PARTNER_FRIENDSHIP = 255 -- the cap, as MAX_HAPPINESS below

  local function countPartyBattle(save)
    for _, mon in ipairs((save and save.party) or {}) do
      if type(mon) == "table" and not isEgg(mon) then
        mon.krPartyBattles = (tonumber(mon.krPartyBattles) or 0) + 1
      end
    end
  end

  -- ------- BATTLE RIBBONS (group 3, 0.26.8): Crystal's own Battle Tower.
  -- Desk kr-followups-2026-12-08 Q9 "As proposed": Ability = clear 1 room,
  -- Great Ability = 7 rooms in total, Skillful 14 / Tree Great 21 / Expert
  -- 35 / Tree Master 49 / Tower Master 70 wins in a row; Multi = a room with
  -- three Pokemon of three different types; World = 7 rooms at level 100;
  -- Royal Master = 10 in a row without an item (the Tower refuses the PACK
  -- outright, engine/src/ui/gen2/BattleState.lua TEXT_ITEMS_CANT_BE_USED,
  -- so every Tower win is item-free). One room is 7 trainers; the engine
  -- steps save.battleTower.streak BEFORE each battle (BattleTower.beginBattle),
  -- so a win that leaves it on 7 cleared the room. Counted per Pokemon on
  -- the party that fought (the Tower party IS save.party, 3 Pokemon), from
  -- this version on: Tower wins before 0.26.8 are not known.
  local TOWER_ROOM = 7
  local TOWER_TOP_GROUP = 10 -- the level 100 room
  local TOWER_STREAKS = {
    { at = 10, id = "ROYAL_MASTER" },
    { at = 14, id = "SKILLFUL_BATTLER" },
    { at = 21, id = "TREE_GREAT" },
    { at = 35, id = "EXPERT_BATTLER" },
    { at = 49, id = "TREE_MASTER" },
    { at = 70, id = "TOWER_MASTER" },
  }

  -- "Three different types": no type is shared by two of the three.
  local function threeTypes(battle, party)
    if #party ~= 3 or not (battle and battle.data and battle.data.pokemon) then
      return false
    end
    local seen = {}
    for _, mon in ipairs(party) do
      local def = battle.data.pokemon[mon.species]
      local types = def and def.types
      if type(types) ~= "table" or not types[1] then return false end
      local own = {}
      for _, t in ipairs(types) do
        if not own[t] then
          if seen[t] then return false end
          own[t], seen[t] = true, true
        end
      end
    end
    return true
  end

  local function towerBattleEnded(save, battle, result)
    if not (save and battle and battle.inBattleTowerBattle) then return end
    local party = {}
    for _, mon in ipairs(save.party or {}) do
      if type(mon) == "table" and not isEgg(mon) then party[#party + 1] = mon end
    end
    if result ~= "win" then
      for _, mon in ipairs(party) do mon.krTowerStreak = 0 end
      return
    end
    local tower = save.battleTower or {}
    local cleared = (tonumber(tower.streak) or 0) >= TOWER_ROOM
    local top = (tonumber(tower.levelGroup) or 0) >= TOWER_TOP_GROUP
    local mixed = cleared and threeTypes(battle, party)
    for _, mon in ipairs(party) do
      mon.krTowerStreak = (tonumber(mon.krTowerStreak) or 0) + 1
      for _, s in ipairs(TOWER_STREAKS) do
        if mon.krTowerStreak >= s.at then
          awardRibbon(mon, s.id, s.at .. " Tower wins in a row")
        end
      end
      if cleared then
        mon.krTowerRooms = (tonumber(mon.krTowerRooms) or 0) + 1
        awardRibbon(mon, "ABILITY", "Tower room cleared")
        if mon.krTowerRooms >= 7 then
          awardRibbon(mon, "GREAT_ABILITY", "7 Tower rooms cleared")
        end
        if top then
          mon.krTowerTopRooms = (tonumber(mon.krTowerTopRooms) or 0) + 1
          if mon.krTowerTopRooms >= 7 then
            awardRibbon(mon, "WORLD_ABILITY", "7 level 100 rooms cleared")
          end
        end
        if mixed then awardRibbon(mon, "MULTI_ABILITY", "room with 3 types") end
      end
    end
  end

  -- Double / Pair: Double-Battles-Crystal writes mon.doublesWins and
  -- mon.tagWins (names approved, Desk Q10; exchange/CONTRACTS.md
  -- doubles-wins). Read ungated and retroactive, like contestRanks.
  local DOUBLE_WINS, TAG_WINS = 7, 1
  local function syncDoubles(save)
    for _, mon in ipairs(eachMon(save)) do
      if (tonumber(mon.doublesWins) or 0) >= DOUBLE_WINS then
        awardRibbon(mon, "DOUBLE_ABILITY", "7 doubles wins")
      end
      if (tonumber(mon.tagWins) or 0) >= TAG_WINS then
        awardRibbon(mon, "PAIR_ABILITY", "tag battle won")
      end
    end
  end

  local function syncMarks(save)
    local lo, hi = lengthBounds()
    for _, mon in ipairs(eachMon(save)) do
      local l = monLength(mon)
      if l == hi then mark(mon, "JUMBO", "largest size") end
      if l == lo then mark(mon, "MINI", "smallest size") end
      if type(mon.happiness) == "number" and mon.happiness >= PARTNER_FRIENDSHIP
          and (tonumber(mon.krPartyBattles) or 0) >= PARTNER_BATTLES then
        mark(mon, "PARTNER_MARK", "a true partner")
      end
    end
  end

  local function syncShiny(save)
    takeBackShiny(save)
    for _, mon in ipairs(eachMon(save)) do
      if isShinyMon(mon) then
        awardRibbon(mon, "SHINY",
          mon.shiny == true and "shiny flag" or "shiny DV spread")
      end
    end
  end

  -- ------- FOSSIL: sync only
  --
  -- A revived fossil Pokemon. The species list matches the one
  -- kanto_achievements uses for its own "Fossil Revival" achievement, so
  -- the two agree about what counts. When that mod is installed this
  -- reads ITS list at runtime (achievement id "fossil_revival",
  -- condition.species) rather than keeping a second copy that could
  -- drift; the local list below is the standalone fallback.
  --
  -- OT-checked like every other origin ribbon, so a traded Kabutops
  -- doesn't claim a revival you didn't perform. Note this can't tell a
  -- revived fossil from one caught by other means (Gen1 records no
  -- revival event), but in an unmodified game these five species have
  -- no other legitimate source, so species + your OT is exact in
  -- practice.
  local FOSSIL_SPECIES_FALLBACK = {
    "OMANYTE", "OMASTAR", "KABUTO", "KABUTOPS", "AERODACTYL",
  }

  local fossilSpeciesSet -- resolved once, on first use
  local function fossilSpecies()
    if fossilSpeciesSet then return fossilSpeciesSet end
    local list = FOSSIL_SPECIES_FALLBACK
    local ka = mod.find("kanto_achievements")
    local ok, theirs = pcall(function()
      for _, a in ipairs(ka.exports.achievements) do
        if a.id == "fossil_revival" and a.condition
            and type(a.condition.species) == "table" then
          return a.condition.species
        end
      end
    end)
    if ok and type(theirs) == "table" and #theirs > 0 then
      list = theirs
      mod.log:info("using kanto_achievements' fossil species list (%d entries)",
        #theirs)
    end
    fossilSpeciesSet = {}
    for _, sp in ipairs(list) do fossilSpeciesSet[sp] = true end
    return fossilSpeciesSet
  end

  local function syncFossil(save)
    local species = fossilSpecies()
    for _, mon in ipairs(eachMon(save)) do
      if species[mon.species] and isOwnOT(mon, save) then
        awardRibbon(mon, "FOSSIL", "revived fossil species")
      end
    end
  end

  -- ------- EARTH / WARRIOR: live only, per-mon "in the active slot"
  -- win counter, two tiers.
  --
  -- "One mon wins N battles in the active slot." kanto_achievements'
  -- win counters are per-save, not per-mon, so this needs its own
  -- tracking regardless. The active slot at the moment of victory is
  -- approximated as the first living, non-fainted party mon at
  -- battle.ended -- exactly the mon that was active when the last enemy
  -- went down for a normal win.
  --
  -- The count lives on the mon itself (mon.earthWins), not in mod.save,
  -- so it survives boxing/reordering and isn't confused between mons.
  -- Live only: Gen1 doesn't record a per-mon win tally to sync from.
  --
  -- Two tiers, mirroring the Winning(10)/Victory(25) streak pair:
  -- Earth at 100, Warrior at 250.
  local WIN_TIERS = {
    { at = 100, id = "EARTH" },
    { at = 250, id = "WARRIOR" },
  }

  local function creditEarthWin(save)
    if not save then return end
    for _, mon in ipairs(save.party or {}) do
      if (mon.hp or 0) > 0 then
        mon.earthWins = (mon.earthWins or 0) + 1
        for _, tier in ipairs(WIN_TIERS) do
          if mon.earthWins >= tier.at and not hasRibbon(mon, tier.id) then
            awardRibbon(mon, tier.id,
              ("%d wins in the active slot"):format(tier.at))
          end
        end
        return -- credit only the first (front-most) healthy mon
      end
    end
  end

  -- ------- BEST_FRIENDS: sync
  --
  -- TWO independent sources, because two different systems can own a
  -- Pokemon's happiness and they do not overlap.
  --
  -- 1. VANILLA YELLOW. Yellow's Pikachu happiness is a real ported system
  --    (src/world/PikachuFollower.lua, engine/events/pikachu_happiness.asm):
  --    save.pikachuHappiness, 0..255, starting at 90. Max bond = the Best
  --    Friends Ribbon, awarded to the lab Pikachu itself -- the same
  --    family + OT match the Starter resolver uses, so a wild-caught or
  --    traded Pikachu can't claim it. Non-Yellow saves never set
  --    EVENT_CHOSE_PIKACHU, so this arm is inert everywhere else.
  --
  -- 2. THE HAPPINESS MOD (thorkdev/gen1recomp-happiness, id "happiness"),
  --    which gives EVERY Pokemon a 0..255 `mon.happiness`. Read straight
  --    off the mon, so this is retroactive and survives that mod being
  --    uninstalled, exactly like mon.contestWins. That mod publishes no
  --    exports at all, so the field IS the whole contract -- there is
  --    nothing to call and nothing to version-check.
  --
  -- The arms must stay separate rather than one replacing the other: for
  -- a PIKACHU on a Yellow save the happiness mod deliberately never
  -- writes mon.happiness and leaves save.pikachuHappiness to vanilla
  -- (its own `isYellowPikachu` carve-out), so arm 2 cannot see the
  -- companion Pikachu and arm 1 is still the only thing that can award
  -- it. Reading mon.happiness for that mon would find nothing.
  --
  -- No OT check on arm 2, deliberately, and unlike arm 1. Arm 1 asks
  -- "is this the Pikachu you were given in the lab" -- an identity
  -- question, where a traded lookalike would be wrong. Arm 2 asks "did
  -- this Pokemon reach maximum happiness", which is true however it came
  -- to you: happiness travels with the mon, and if you walked a traded
  -- Pokemon to 255 that bond is yours.
  --
  -- One ribbon per Pokemon, not one per save: several mons can max out,
  -- and each has earned it.

  local MAX_HAPPINESS = 255 -- both systems use the same 0..255 range

  local function syncBestFriends(save)
    -- arm 1: vanilla Yellow companion Pikachu
    if save.flags and save.flags.EVENT_CHOSE_PIKACHU
        and (save.pikachuHappiness or 0) >= MAX_HAPPINESS then
      for _, mon in ipairs(eachMon(save)) do
        if (mon.species == "PIKACHU" or mon.species == "RAICHU")
            and isOwnOT(mon, save) then
          awardRibbon(mon, "BEST_FRIENDS", "Pikachu happiness maxed")
          break -- one lab Pikachu, one bond
        end
      end
    end

    -- arm 2: any mon the happiness mod has taken to the cap
    for _, mon in ipairs(eachMon(save)) do
      if type(mon.happiness) == "number" and mon.happiness >= MAX_HAPPINESS then
        awardRibbon(mon, "BEST_FRIENDS", "happiness maxed")
      end
    end
  end

  -- ------- GORGEOUS / ROYAL / GORGEOUS_ROYAL: bought, Gen IV Ribbon
  -- Syndicate style: escalating prices, each requiring the previous,
  -- applied to the LEAD party mon. Sold by the Celadon Mansion Meowth
  -- (the Pay Day Pokemon moonlighting as a luxury clerk) -- one of the
  -- three constants confirmed present in
  -- data/scripts/flavor/celadon_mansion_1f.lua. The granny's constant
  -- isn't visible in the ROM-free tree, so the Meowth it is.

  local SHOP_TIERS = {
    { id = "GORGEOUS", price = 10000 },
    { id = "ROYAL", price = 100000 },
    { id = "GORGEOUS_ROYAL", price = 999999 },
  }

  -- Money moved in Gen 2: save.money on Gen 1, save.player.money on Gold
  -- (src/core/gen2/Save.lua:345). Reading save.money on a Gold save gets
  -- nil, `or 0` turns that into "broke", and a write would land on a field
  -- nothing reads -- the price check silently misbehaves in BOTH
  -- directions. Try the Gen 2 home first, by capability not by version.
  local function getMoney(save)
    if save.player and type(save.player.money) == "number" then
      return save.player.money
    end
    return save.money or 0
  end

  local function spendMoney(save, amount)
    if save.player and type(save.player.money) == "number" then
      save.player.money = math.max(0, save.player.money - amount)
    else
      save.money = math.max(0, (save.money or 0) - amount)
    end
  end

  -- one command checks+deducts+awards atomically; the script branches on
  -- ctx.lastCheck and the KR_SHOP_LINE token reads the message it left
  mod.content.commands:register("kanto_ribbons:buy_next", {
    foreground = true,
    fn = function(ctx)
      local save = ctx.save
      local lead = save.party and save.party[1]
      ctx.lastCheck = false
      local function say(line) ctx.game.krShopLine = line end
      if not lead or isEgg(lead) then
        say("No POKeMON?\nBring your lead\nout front, meow.")
        return
      end
      local tier
      for _, t in ipairs(SHOP_TIERS) do
        if not hasRibbon(lead, t.id) then tier = t break end
      end
      if not tier then
        say("That one wears\nall three already.\nMagnificent, meow!")
        return
      end
      if getMoney(save) < tier.price then
        say(("%s?\nThat's $%d.\nMeow-t of range?"):format(
          ribbonName(tier.id), tier.price))
        return
      end
      spendMoney(save, tier.price)
      awardRibbon(lead, tier.id, ("bought for $%d"):format(tier.price))
      say(("Sold! %s\nfor %s.\nMeow-velous!"):format(
        ribbonName(tier.id), lead.nickname or lead.species or "your friend"))
      ctx.lastCheck = true
    end,
  })

  mod.content.tokens:register("KR_SHOP_LINE", function(game)
    return game.krShopLine or "Meow?"
  end)

  -- The Meowth shop is Gen 1 content and stays Gen 1 content: `map_scripts`
  -- has no Gen 2 home at all, and Gold's Celadon has no
  -- TEXT_CELADONMANSION1F_MEOWTH to take over even if it did. The Gold
  -- equivalent is a vendor of this mod's own in Goldenrod (see NOTES.md).
  --
  -- Registering it anyway is explicitly BLESSED by the engine -- Loader
  -- .lua:733-737 says a dual-generation mod "registers its content
  -- unconditionally and should still load the half that does apply" and
  -- the drop is deliberately not fatal. It is skipped here anyway for one
  -- reason: the drop is reported into `loader.errors`, which is the mod
  -- manager's [ERRS] screen, and that is THE visible channel on iOS. A
  -- red line under a mod that is working perfectly reads as a failure to
  -- every Gold player. Nothing is lost by not writing a registration that
  -- would have been discarded.
  --
  -- This asks which generation is booting rather than probing a
  -- capability, and that is the right question here: the subject is which
  -- REGISTRIES exist, not which mechanic a Pokemon has. Defaults to Gen 1
  -- so an engine without GameVersion still gets the shop.
  local okGV, GameVersion = pcall(require, "src.core.GameVersion")
  local generation = 1
  if okGV and GameVersion and GameVersion.generation then
    local okGen, g = pcall(GameVersion.generation)
    if okGen and type(g) == "number" then generation = g end
  end

  if generation == 1 then
    mod.content.map_scripts:register("CELADON_MANSION_1F", {
      priority = 500,
      talk = {
        TEXT_CELADONMANSION1F_MEOWTH = {
          { "face_player" },
          -- 0.26.9: today's free ribbon first (KRM block below)
          { "kanto_ribbons:gift_today" },
          { "jump_if_false", "shop" },
          { "show_text", "A special day!\nA gift, meow!\f{KR_GIFT_LINE}" },
          { "label", "shop" },
          { "show_text", "Meowth: Meow!\nRibbons for the\ndiscerning owner!\f"
            .. "$10000, $100000,\n$999999. Each needs\nthe one before.\f"
            .. "For the POKeMON at\nthe front of your\nparty. Interested?" },
          { "choice", { "BUY", "NO THANKS" } },
          { "jump_if_false", "bye" },
          { "kanto_ribbons:buy_next" },
          { "show_text", "{KR_SHOP_LINE}" },
          { "jump", "end" },
          { "label", "bye" },
          { "show_text", "Meow. The finer\nthings wait for\nno one." },
        },
      },
    })
  end

  -- ------- sync entry points
  -- game.ready: { game = <Game> } -- fires with save already attached.
  -- save.loaded: { save = <table>, meta, modsDiff } -- no `game` field.

  -- While the toggle above is on, the lead (party[1]) is kept fully
  -- decorated on every sync -- for screen/layout testing, not intended
  -- to leave on. Turning it back off does NOT strip ribbons it granted:
  -- nothing in this mod ever revokes an award, same as every other
  -- ribbon here, so a debug decoration behaves exactly like a real one
  -- once given. Idempotent either way (awardRibbon no-ops on a ribbon
  -- the mon already has), so this is safe to run every sync.
  local function devAwardAllToLead(save)
    if mod.options:get("dev_give_lead_all_ribbons") ~= true then return end
    local lead = save.party and save.party[1]
    if not lead then return end
    for _, r in ipairs(catalog) do
      awardRibbon(lead, r.id, "[DEV] award-all toggle")
    end
  end

  -- Maxes the lead's happiness so the Best Friends Ribbon is testable in
  -- less than 1,760 steps. From the Happiness mod's starting 90 you need
  -- +165, which is 55 walk ticks, 33 level-ups or 7 unclaimed Gym
  -- Leaders -- too slow to verify a one-line resolver against.
  --
  -- Deliberately only RAISES a value that already exists. mon.happiness
  -- belongs to the Happiness mod (thorkdev/gen1recomp-happiness); if that
  -- mod is not installed the field is absent and this does nothing at
  -- all, rather than fabricating a number no system owns and handing out
  -- a Best Friends Ribbon nobody earned. So the toggle is inert on its
  -- own and only shortcuts a system that is genuinely present.
  --
  -- 255 matches MAX_HAPPINESS in both that mod and vanilla Yellow's
  -- save.pikachuHappiness. Like the award-all toggle above, turning this
  -- back off does not revoke the ribbon it led to -- nothing here ever
  -- revokes -- so treat it as permanent on any save you care about.
  local function devMaxLeadHappiness(save)
    if mod.options:get("dev_max_lead_happiness") ~= true then return end
    local lead = save.party and save.party[1]
    if not lead then return end
    if type(lead.happiness) ~= "number" then return end -- mod not installed
    if lead.happiness >= MAX_HAPPINESS then return end
    lead.happiness = MAX_HAPPINESS
    mod.log:info("[DEV] set %s happiness to %d",
      lead.nickname or lead.species or "?", MAX_HAPPINESS)
  end

  -- ------- CONTEST: sync
  --
  -- Kanto Contests (mistermiracle3036/Kanto-Contests) records a win on
  -- the mon that actually performed, as mon.contestWins[CATEGORY] = n.
  -- That is the same on-the-mon shape as mon.earthWins, so it survives
  -- boxing, evolution and trading exactly like the ribbon it earns.
  --
  -- It also makes this resolver retroactive in the way this mod prefers:
  -- the win is in the save, not in a live event, so a Pokemon that won a
  -- contest before this ribbon existed picks it up on the next sync.
  -- Nothing here guesses -- a save with no contestWins awards nothing.
  --
  -- Deliberately NOT gated on kanto_contests being loaded. The data is
  -- in the save either way, so a player who uninstalls the contest mod
  -- keeps a ribbon already earned; nothing in this mod revokes.
  --
  -- No OT check: a contest win belongs to the Pokemon that performed,
  -- and ribbons travel with it, so a traded winner keeps it. (Starter
  -- and Fossil check OT because those ask "did YOU get this here" --
  -- a different question.)
  --
  -- One ribbon per contest CATEGORY, matching the contest you won, the way
  -- Gen III did it. Only COOL is reachable today because Kanto Contests
  -- only runs a COOL contest -- the rest are listed here so that adding
  -- one is a catalog entry plus an icon cell and nothing else. A category
  -- with no catalog entry simply awards nothing.
  --
  -- 0.16.0 shipped this for one turn as a single "CONTEST" ribbon. A save
  -- from that build carries a stale mon.ribbons.CONTEST, which is inert:
  -- the screen renders from the catalog, so an id no longer in it is not
  -- drawn. Nothing is lost, because the win itself lives in
  -- mon.contestWins and re-resolves to the COOL ribbon on the next sync.
  local CONTEST_RIBBONS = {
    COOL = "COOL", BEAUTY = "BEAUTY", CUTE = "CUTE",
    SMART = "SMART", TOUGH = "TOUGH",
  }

  -- Gen III gave a category a ribbon PER RANK. The rank a win happened at
  -- is read from mon.contestRanks[CATEGORY][RANK] = true (contract
  -- contest-ranks) -- a SET of the ranks
  -- actually won.
  --
  -- Rank is NOT derived from mon.contestWins, and that is the whole reason
  -- the contract exists. contestWins is a COUNT, and Kanto Contests'
  -- eligibleRanks is min(4, wins + 1) counting wins at ANY rank, so three
  -- NORMAL wins unlock MASTER entry: a mon can hold a MASTER win having
  -- never won SUPER or HYPER, and four NORMAL wins are indistinguishable
  -- from a full climb. Deriving would award ribbons never earned.
  local CONTEST_RANK_SUFFIX = {
    NORMAL = "", SUPER = "_SUPER", HYPER = "_HYPER", MASTER = "_MASTER",
  }

  local function syncContest(save)
    if not save then return end
    for _, mon in ipairs(eachMon(save)) do
      -- precise path: exactly the ranks this mon won
      local ranks = mon.contestRanks
      if type(ranks) == "table" then
        for category, won in pairs(ranks) do
          local base = CONTEST_RIBBONS[category]
          if base and type(won) == "table" then
            for rank, flag in pairs(won) do
              local suffix = CONTEST_RANK_SUFFIX[rank]
              -- fail safe on BOTH halves: an unknown rank string and an
              -- uncatalogued id each award nothing rather than writing a
              -- flag for a ribbon that cannot be drawn
              if flag and suffix and inCatalog(base .. suffix) then
                awardRibbon(mon, base .. suffix,
                  ("won a %s contest at %s rank"):format(category, rank))
              end
            end
          end
        end
      end
      -- legacy path: a save written before contest-ranks existed carries
      -- only the count. At wins = 0 nothing but NORMAL is enterable, so a
      -- count >= 1 proves a NORMAL win and NOTHING MORE -- award the base
      -- ribbon and no rank ribbon. Kept permanently, not a migration: the
      -- two fields coexist and a mon may have either or both.
      local wins = mon.contestWins
      if type(wins) == "table" then
        for category, count in pairs(wins) do
          local id = CONTEST_RIBBONS[category]
          if id and inCatalog(id) and type(count) == "number" and count > 0 then
            awardRibbon(mon, id, ("won a %s contest"):format(category))
          end
        end
      end
    end
  end

  -- ------- later CONTESTS (group 5, 0.26.7). Contest Everywhere writes
  -- mon.superContestRanks[CATEGORY][RANK] = true (CONTRACTS.md
  -- super-contest-ranks; name approved 2026-12-08, Desk Q10), the shape of
  -- contestRanks. Read ungated and retroactively; only `== true` counts and
  -- an unknown category or rank awards nothing. Twinkling Star = all five
  -- Sinnoh MASTER ranks. The Gen 6 category Masters "Arrive together" with
  -- the Gen 3 MASTER ribbon of that category, and Contest Star = all five
  -- Gen 3 MASTER ribbons (developer, Desk Q11).
  local SC_RANK_SUFFIX = { NORMAL = "", GREAT = "_GREAT", ULTRA = "_ULTRA", MASTER = "_MASTER" }
  local FIVE = { "COOL", "BEAUTY", "CUTE", "SMART", "TOUGH" }

  local function syncLaterContests(save)
    for _, mon in ipairs(eachMon(save)) do
      local scr = mon.superContestRanks
      local sinnohMasters = 0
      if type(scr) == "table" then
        for _, cat in ipairs(FIVE) do
          local won = scr[cat]
          if type(won) == "table" then
            for rank, suffix in pairs(SC_RANK_SUFFIX) do
              if won[rank] == true then
                awardRibbon(mon, "SC_" .. cat .. suffix,
                  ("Super Contest %s at %s"):format(cat, rank))
              end
            end
            if won.MASTER == true then sinnohMasters = sinnohMasters + 1 end
          end
        end
      end
      if sinnohMasters == #FIVE then awardRibbon(mon, "TWINKLING_STAR", "all five Sinnoh MASTER") end
      local hoennMasters = 0
      for _, cat in ipairs(FIVE) do
        if hasRibbon(mon, cat .. "_MASTER") then
          hoennMasters = hoennMasters + 1
          awardRibbon(mon, "MASTER_" .. cat, cat .. " MASTER held")
        end
      end
      if hoennMasters == #FIVE then awardRibbon(mon, "CONTEST_STAR", "all five MASTER ribbons") end
      -- Artist (0.26.9): the first MASTER rank win in Kanto Contests.
      if hoennMasters >= 1 then awardRibbon(mon, "ARTIST", "a MASTER rank win") end
    end
  end

  local function syncAll(save)
    if not save then return end
    -- The Birthday Ribbon's day is the day this save first loaded Ribbons
    -- (Desk kr-followups Q3); 0.26.6-0.26.8 stored it at the first catch.
    pcall(birthday)
    -- BEFORE the resolvers, not after: this exists to feed syncBestFriends
    -- on the very same pass. Run last and the ribbon would not appear
    -- until some later sync, which reads as the toggle not working.
    devMaxLeadHappiness(save)
    syncStarter(save)
    syncSnag(save)
    syncRare(save)
    syncTraveler(save)
    syncEffort(save)
    syncShiny(save)
    syncPurified(save)
    syncFootprint(save)
    syncChampions(save)
    syncFossil(save)
    syncHallOfFame(save)
    syncLegend(save)
    syncBestFriends(save)
    syncContest(save)
    syncLaterContests(save) -- after syncContest: reads the Gen 3 MASTERs it awards
    syncDoubles(save)
    syncMarks(save)
    devAwardAllToLead(save)
  end

  local activeGame

  -- ------- WINNING (10) / VICTORY (25): live streak, whole party
  --
  -- Gen III's tower ribbons went to the whole selected team, so these go
  -- to every party mon the moment the streak lands. The streak is this
  -- mod's own mod.save counter -- kanto_achievements tracks maxWinStreak
  -- too, but its high-water mark can't say WHICH mons were in the party
  -- when it was set, and guessing the current party is the slot-1 bug
  -- again. So: live-only; a streak from before this mod was installed
  -- earns nothing, honestly.

  local STREAK_RIBBONS = { { at = 10, id = "WINNING" }, { at = 25, id = "VICTORY" } }

  -- ------- SUMMIT: Red at the top of Mt Silver (Gold only), whole party
  --
  -- Live-only, and it has to be. The obvious retroactive route is the event
  -- flag, and it is a trap: EVENT_RED_IN_MT_SILVER (1890) is SET on a
  -- brand-new save, because a set object flag on Gen 2 means the object is
  -- HIDDEN. Reading it as "beaten" would award this to every new game,
  -- permanently. initial_events.lua is the proof; don't re-derive it.
  --
  -- Two gates, both needed. The class alone is not enough: another mod can
  -- field a trainer of class RED anywhere -- Indigo Conference stages a
  -- tournament -- and beating him there is not climbing Mt Silver. So the
  -- battle must also END on a Silver Cave map. The map is tracked rather
  -- than read at battle time because the overworld is torn down by then.
  local lastMapId

  mod.events:on("map.entered", function(ev)
    lastMapId = ev and ev.mapId or lastMapId
  end)

  -- MARKS (group 8): the catch roll and the Partner battle count, wired here
  -- because they read lastMapId / activeGame.
  mod.events:on("pokemon.caught", function(ev)
    local game = (ev and ev.game) or activeGame
    rollMarks(ev and ev.mon, ev and ev.battle, game and game.save, lastMapId)
  end)

  mod.events:on("battle.ended", function(ev)
    local save = activeGame and activeGame.save
    countPartyBattle(save)
    towerBattleEnded(save, ev and ev.battle, ev and ev.result)
  end)

  -- ------- CELADON MEOWTH'S FREE RIBBONS (groups 1 and 7, 0.26.9)
  -- The lead POKeMON gets today's ribbons free, once each: the weekday ribbon
  -- (the game's own day of the week on Gold/Silver/Crystal, the device's on
  -- Red) and any event ribbon whose day it is on the device's date (days:
  -- ribbons.lua GIFTS; Desk kr-series-ribbons-2026 Q1, kr-followups Q3).
  -- Gen 2 has no ribbon MEOWTH, so Desk kr-followups-2026-12-08 Q7 "Replace
  -- on same cell (owner's pick)": the vanilla MEOWTH (the only object at
  -- 2,6 on CELADON_MANSION_1F on Gold and Crystal; eventFlag -1, so hiding it
  -- writes no flag, World:disappearObject only masks it for the visit) is
  -- hidden and this mod's own stands on the same cell, turns to the
  -- player, says the vanilla "Meow!", then gives today's ribbon and opens
  -- the GORGEOUS/ROYAL shop. Its art is anima-nel's MEOWTH walker, not the
  -- vanilla stand-in (developer 2026-11-01, any Pokemon a mod puts in the
  -- world; exchange/anima_gate.py). Kept in one table (Lua's local cap).
  local KRM = { MAP = "CELADON_MANSION_1F", NAME = "kr_meowth", X = 2, Y = 6,
    SPRITE = "SPRITE_KR_MEOWTH" }
  if generation == 2 then
    -- registered the way Chance Encounters registers its anima walkers
    mod.content.sprites:register(KRM.SPRITE, {
      id = KRM.SPRITE,
      image = mod.path .. "/assets/meowth_anima.png",
      frames = 6,
      walker = true,
      trueColor = true,
      spriteType = "WALKING_SPRITE",
      palette = "PAL_OW_RED",
      paletteId = 0,
    })
  end
  KRM.WEEKDAY = { [0] = "SMILE", "ALERT", "SHOCK", "DOWNCAST", "CARELESS",
    "RELAX", "SNOOZE" } -- 0 = Sunday, as Clock.weekday and pokecrystal
  KRM.DATES = {
    [101] = "WORLD", [214] = "PARTNER", [227] = "CLASSIC",
    [229] = "ONCE_IN_A_LIFETIME", [401] = "EVENT", [422] = "LAND",
    [505] = "SKY", [707] = "WISHING", [720] = "MARINE", [930] = "RECORD",
    [1103] = "COUNTRY", [1121] = "SPECIAL", [1214] = "PREMIER",
  }
  KRM.CHAMPIONS = { "BATTLE_CHAMPION", "REGIONAL_CHAMPION",
    "NATIONAL_CHAMPION", "WORLD_CHAMPION" } -- the 1st..4th weekend of AUG

  function KRM.report(msg)
    local ok, Runtime = pcall(require, "src.mods.Runtime")
    if ok and Runtime and Runtime.reportError then
      pcall(Runtime.reportError, mod.id, msg)
    end
  end

  -- `now` is os.date("*t") (tests pass their own); `wd` the weekday 0..6.
  function KRM.today(save, now, wd)
    now = now or os.date("*t")
    if wd == nil then
      wd = now.wday - 1
      if generation == 2 and Clock and Clock.weekday then
        local ok, w = pcall(Clock.weekday, save)
        if ok and type(w) == "number" then wd = w end
      end
    end
    local ids = {}
    ids[#ids + 1] = KRM.WEEKDAY[wd]
    ids[#ids + 1] = KRM.DATES[now.month * 100 + now.day]
    local b = birthday()
    if b.month == now.month and b.day == now.day then ids[#ids + 1] = "BIRTHDAY" end
    if now.month == 8 then
      -- a weekend belongs to its Saturday; AUG 1 on a Sunday is July's
      local sat = (now.wday == 7 and now.day) or (now.wday == 1 and now.day - 1) or 0
      if sat >= 1 then
        local n = math.floor((sat - 1) / 7) + 1
        if n == 1 and now.wday == 7 then ids[#ids + 1] = "SOUVENIR" end
        ids[#ids + 1] = KRM.CHAMPIONS[n]
      end
    end
    return ids
  end

  function KRM.gift(save, now, wd)
    local lead = save and save.party and save.party[1]
    local got = {}
    if not lead or isEgg(lead) then return lead, got end
    for _, id in ipairs(KRM.today(save, now, wd)) do
      if awardRibbon(lead, id, "Celadon MEOWTH, today's ribbon") then
        got[#got + 1] = id
      end
    end
    return lead, got
  end

  function KRM.giftLine(lead, got)
    local nick = lead.nickname or lead.species or "It"
    if #got == 1 then
      local short = ribbonName(got[1]):gsub(" Ribbon$", "")
      for _, r in ipairs(catalog) do
        if r.id == got[1] then short = r.short or short end
      end
      local second = short .. " Ribbon!"
      if #second > 18 then second = short .. "!" end
      return ("%s got the\n%s"):format(nick, second)
    end
    return ("%s got\n%d ribbons!"):format(nick, #got)
  end
  mod.exports._meowthGift = KRM.gift -- tests

  -- Gen 1: the existing map_scripts MEOWTH runs this before the shop.
  mod.content.commands:register("kanto_ribbons:gift_today", {
    foreground = true,
    fn = function(ctx)
      local lead, got = KRM.gift(ctx.save)
      ctx.lastCheck = #got > 0
      if #got > 0 then ctx.game.krGiftLine = KRM.giftLine(lead, got) end
    end,
  })
  mod.content.tokens:register("KR_GIFT_LINE", function(game)
    return game.krGiftLine or "Meow!"
  end)

  -- Gen 2: hide the vanilla MEOWTH, stand ours on its cell.
  function KRM.place()
    if generation ~= 2 then return end
    local world = mod.world:overworld()
    if not (world and world.map and world.map.id == KRM.MAP) then return end
    local objects = (world.map.def and world.map.def.objects) or {}
    for i, obj in ipairs(objects) do
      if not obj.runtime and obj.x == KRM.X and obj.y == KRM.Y then
        local ok, err = mod.world:toggleObject(KRM.MAP, i, false)
        if not ok then KRM.report("MEOWTH HIDE\n" .. tostring(err)) end
        break
      end
    end
    if not mod.world:npc(KRM.MAP, KRM.NAME) then
      -- passability: stands on the vanilla MEOWTH's own cell (2,6), which it
      -- replaces; no cell is blocked that vanilla leaves open.
      local id, err = mod.world:spawnNpc(KRM.MAP, {
        name = KRM.NAME, sprite = KRM.SPRITE,
        -- 6 = SPRITEMOVEDATA_STANDING_DOWN: vanilla's 22 (POKEMON) is
        -- FIXED_FACING (engine Npc.lua), and every NPC turns to the player.
        x = KRM.X, y = KRM.Y, movement = 6, palette = 0,
      })
      if not id then KRM.report("MEOWTH SPAWN\n" .. tostring(err)) end
    end
  end

  function KRM.say(pages, onDone)
    local rows = {}
    for _, p in ipairs(pages) do rows[#rows + 1] = { "text", p } end
    local ok, err = mod.world:queueScript(rows, { onDone = onDone })
    if not ok then KRM.report("MEOWTH TEXT\n" .. tostring(err)) end
  end

  function KRM.ask(prompt, onChoose)
    KRM.say({ prompt }, function()
      local game = mod.game or activeGame
      local okCB, ChoiceBox = pcall(require, "src.ui.ChoiceBox")
      if not (okCB and game and game.stack) then return end
      local ok, box = pcall(ChoiceBox.new, game, function(yes)
        local fine, err = pcall(onChoose, yes == true)
        if not fine then KRM.report("MEOWTH CHOICE\n" .. tostring(err)) end
      end)
      if ok then pcall(game.stack.push, game.stack, box) end
    end)
  end

  function KRM.buy(save)
    local lead = save and save.party and save.party[1]
    if not lead or isEgg(lead) then return { "No POKeMON?\nBring one, meow." } end
    local tier
    for _, t in ipairs(SHOP_TIERS) do
      if not hasRibbon(lead, t.id) then tier = t break end
    end
    if not tier then return { "It wears all\nthree. Meow!" } end
    if getMoney(save) < tier.price then
      return { ("That's $%d.\nMeow-t of range?"):format(tier.price) }
    end
    spendMoney(save, tier.price)
    awardRibbon(lead, tier.id, ("bought for $%d"):format(tier.price))
    return { "Sold! Meow-velous!", KRM.giftLine(lead, { tier.id }) }
  end

  function KRM.talk()
    local save = activeGame and activeGame.save
    local here = mod.world:current()
    local back = { up = "down", down = "up", left = "right", right = "left" }
    local npc = mod.world:npc(KRM.MAP, KRM.NAME)
    if npc and here and back[here.facing] then pcall(npc.face, npc, back[here.facing]) end
    local pages = { "MEOWTH: Meow!" }
    local lead, got = KRM.gift(save)
    if #got > 0 then
      pages[#pages + 1] = "A special day!\nA gift, meow!"
      pages[#pages + 1] = KRM.giftLine(lead, got)
    end
    pages[#pages + 1] = "Ribbons for the\ndiscerning owner!"
    pages[#pages + 1] = "$10000, $100000,\nthen $999999."
    pages[#pages + 1] = "Each needs the\none before."
    KRM.say(pages, function()
      KRM.ask("For your lead\nPOKeMON. Buy?", function(yes)
        if yes then KRM.say(KRM.buy(save))
        else KRM.say({ "Meow. The finer\nthings wait." }) end
      end)
    end)
  end

  if generation == 2 then
    mod.events:on("map.entered", function(ev)
      if ev and ev.mapId == KRM.MAP then
        local ok, err = pcall(KRM.place)
        if not ok then KRM.report("MEOWTH PLACE\n" .. tostring(err)) end
      end
    end)
    mod.events:on("game.ready", function()
      local ok, err = pcall(KRM.place)
      if not ok then KRM.report("MEOWTH PLACE\n" .. tostring(err)) end
    end)
    mod.events:on("world.interacted", function(ev)
      if not (ev and ev.mapId == KRM.MAP) then return end
      local obj = ev.target and ev.target.def
      local hit
      if ev.kind == "npc" then
        hit = obj and obj.runtime == true and obj.owner == mod.id
          and obj.name == KRM.NAME and not obj.scriptKey
      else
        hit = ev.kind == "none" and ev.x == KRM.X and ev.y == KRM.Y
          and mod.world:npc(KRM.MAP, KRM.NAME) ~= nil
      end
      if not hit then return end
      local ok, err = pcall(KRM.talk)
      if not ok then KRM.report("MEOWTH TALK\n" .. tostring(err)) end
    end)
  end

  -- Gold map ids are the map-name strings ("SILVER_CAVE_ROOM_3"); Red is in
  -- room 3, but any Silver Cave room counts so a mod that moves him up or
  -- down the mountain still reads as the same fight.
  local function onMtSilver()
    return type(lastMapId) == "string"
      and lastMapId:sub(1, 12) == "SILVER_CAVE_"
  end

  -- The string constant "RED" is on trainer.classId, NOT trainer.class.
  -- Gen 2 carries both and they are different types: Trainers.lookup
  -- (src/world/gen2/Trainers.lua:40-47) returns `class` = the NUMERIC class
  -- index it was looked up by, and `classId` = the class's name key, and
  -- World.lua:6483-6486 hands both to the battle. The engine's own readers
  -- use classId -- World.lua:6477 tests `record.classId == "RIVAL1"`, and
  -- battleMusicContext passes `class = trainer.classId` into BattleMusic's
  -- `class == "RED"`. Comparing trainer.class to a string is a number-vs-
  -- string test that is ALWAYS false, which is exactly what 0.22.0 shipped.
  --
  -- `class` is still accepted because a mod that hand-builds a trainer for
  -- startBattle may fill only the readable name; the map gate is what keeps
  -- another mod's Red battle from qualifying, not this test.
  local function isRedBattle(battle)
    local trainer = battle and battle.trainer
    if type(trainer) ~= "table" then return false end
    return trainer.classId == "RED" or trainer.class == "RED"
  end

  local function onBattleEnded(result, save, battle)
    if not save then return end
    if result == "win" and isRedBattle(battle) and onMtSilver() then
      for _, mon in ipairs(save.party or {}) do
        -- an egg did not fight, and this mod's own summary arm says an EGG
        -- has no ribbons; award one anyway and it surfaces on the hatchling
        if not (type(mon) == "table" and mon.isEgg == true) then
          awardRibbon(mon, "SUMMIT", "defeated Red on Mt Silver")
        end
      end
    end
    if result == "win" then
      creditEarthWin(save)
      local streak = mod.save:get("win_streak", 0) + 1
      mod.save:set("win_streak", streak)
      for _, t in ipairs(STREAK_RIBBONS) do
        if streak == t.at then
          for _, mon in ipairs(save.party or {}) do
            awardRibbon(mon, t.id, ("win streak of %d"):format(streak))
          end
        end
      end
    elseif result == "lose" then
      mod.save:set("win_streak", 0)
    end
    -- run/caught leave the streak alone, like a tower set neither broken
    -- nor extended by a non-battle exit
  end

  mod.events:on("game.ready", function(ev)
    activeGame = ev and ev.game or activeGame
    syncAll(activeGame and activeGame.save)
  end)
  mod.events:on("save.loaded", function(ev) syncAll(ev and ev.save) end)
  mod.events:on("save.created", function(ev) syncAll(ev and ev.save) end)

  -- scripts cover the lab grant, NPC trades, and the Hall of Fame
  -- induction; one pass at script end catches all three live
  mod.events:on("script.ended", function(ev)
    local ctx = ev and ev.ctx
    if ctx and ctx.save then syncAll(ctx.save) end
  end)

  -- battles are where statExp grows, snags happen, and streaks build; one
  -- pass on battle.ended keeps all of those near-live
  mod.events:on("battle.ended", function(ev)
    local save = activeGame and activeGame.save
    onBattleEnded(ev and ev.result, save, ev and ev.battle)
    syncAll(save)
  end)

  -- an Egg earns nothing until it hatches (eachMon skips it), so sync the
  -- moment it does -- Gen 2 Breeding emits egg.hatched with the new mon in
  -- the party (engine v0.4.8 src/core/gen2/Breeding.lua:1132-1136). 0.25.5.
  mod.events:on("egg.hatched", function()
    syncAll(activeGame and activeGame.save)
  end)

  -- an evolving starter stays the same table, so its ribbon follows it
  -- for free; this only covers a mon that became eligible by evolving
  mod.events:on("pokemon.evolved", function(ev)
    syncAll((ev and ev.game and ev.game.save)
      or (activeGame and activeGame.save))
  end)

  -- kept in lockstep with manifest.json's version (release checklist
  -- item 1); other mods and the load log read this
  mod.exports.version = "0.26.12"
  mod.exports.hasRibbon = hasRibbon
  mod.exports.catalog = catalog

  -- The shared Day-Care helper (lib/daycare_keep_fields.lua, a byte-for-
  -- byte copy of the one other mods carry). The engine's Gen 2
  -- Breeding.withdraw rebuilds the Pokemon from a handful of fields, so
  -- mon.ribbons (and every other mod's field) was dropped after a Day-Care
  -- stay. The helper wraps withdraw once however many mods carry it and
  -- copies back every field the rebuilt Pokemon lacks. Same call as Kanto
  -- Contests and Johto Quest Pack. On Gen 1 it may wrap the Gen 2 module,
  -- which the Gen 1 Day-Care never calls, so nothing changes there.
  do
    local ok, err = pcall(function()
      assert(load(assert(mod:read("lib/daycare_keep_fields.lua")),
        "@" .. mod.id .. "/lib/daycare_keep_fields.lua"))().install()
    end)
    if not ok then mod.log:warn("day-care fields: %s", tostring(err)) end
  end

  -- In-game credits (exchange/work-orders/credits-adoption.md; REQUESTS
  -- 2367). Both files are copied, never edited: lib/credits.lua is
  -- Credits-Book 6de15a9 (library v11), lib/credits_data.lua is generated.
  do
    local function module(path)
      return assert(load(assert(mod:read(path)), "@" .. mod.id .. "/" .. path))()
    end
    module("lib/credits.lua").attach(mod, module("lib/credits_data.lua"))
  end

  -- ------- screens

  local function ribbonCount(mon)
    local have = 0
    for _, r in ipairs(catalog) do
      if hasRibbon(mon, r.id) then have = have + 1 end
    end
    return have
  end

  local function monLabel(mon)
    local def = mod.content.pokemon:get(mon.species)
    return mon.nickname or (def and def.name) or mon.species
  end

  -- KantoRibbonsDetail is registered below, after drawRibbonPage exists.

  mod.content.screens:register("KantoRibbonsParty", {
    new = function(game)
      local rows = {}
      for _, mon in ipairs(game.save.party or {}) do
        -- an Egg shows no count and opens nothing, like its summary,
        -- which has no ribbon page (0.25.5)
        rows[#rows + 1] = {
          label = monLabel(mon),
          right = isEgg(mon) and "" or tostring(ribbonCount(mon)),
          value = mon,
        }
      end
      return mod.ui.ListMenu.new(game, "RIBBONS", rows, {
        onChoose = function(item)
          if isEgg(item.value) then return end
          mod.ui.push(game, "KantoRibbonsDetail", item.value)
        end,
      })
    end,
  })

  local Font = mod.ui.Font
  -- Reached under the same engine_internals permission as the
  -- SummaryMenu patch below. Only ever READ from (uiSize), never
  -- configured -- Game:draw owns setUISize and calls it from this
  -- screen's own uiSize() return value.
  local Renderer = require("src.render.Renderer")
  local PaletteFX = require("src.render.PaletteFX")

  -- lazy: mod.assets:image needs a graphics context, which a headless
  -- load (tests, validate) doesn't have. Loaded once, on first draw.
  -- One 608x16 sheet, thirty-eight 16x16 cells in catalog order -- a single
  -- image load and one quad table no matter how many ribbons get added,
  -- rather than one newImage call per ribbon.
  local ICON_SIZE = 16
  local ribbonSheet, ribbonQuads
  local function sheet()
    if ribbonSheet == nil then
      local ok, img = pcall(function()
        return mod.assets:image("ribbons.png")
      end)
      ribbonSheet = ok and img or false -- false = tried and failed
      if not ok then
        mod.log:warn("ribbons.png failed to load (%s) -- drawing " ..
          "ribbon rows without icons", tostring(img))
      elseif img then
        ribbonQuads = {}
        local w, h = img:getDimensions()
        for i = 1, #catalog do
          -- a sheet shorter than the catalog gets quads only for the
          -- cells that exist; the rest draw text-only rather than
          -- sampling past the edge
          if i * ICON_SIZE <= w then
            ribbonQuads[i] = love.graphics.newQuad(
              (i - 1) * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE, w, h)
          end
        end
      end
    end
    return ribbonSheet or nil
  end

  -- Up/Down scroll the owned list one row at a time; A or B closes.
  -- WINDOW_SIZE rows visible at once fits the standalone screen's box
  -- (32..142) at this row pitch: 4*27 = 108px, comfortably inside 110.
  --
  -- This scrolls rather than pages in fixed chunks of 3 (the previous
  -- design) because a mod called G1R HoldToScrollUI by WizzStar
  -- (github.com/WizzStar/PKMN-G1R-HoldToScrollUI-Mod) showed the
  -- pattern worth adopting: it auto-repeats a held D-pad direction by
  -- injecting synthetic wasPressed edges through an `input.step` hook
  -- for any screen that polls ordinary directional input. No dependency
  -- is taken here -- this screen just polls plain wasPressed("up"/
  -- "down") like any other menu, so if a player also has that mod
  -- installed, holding the D-pad auto-repeats here for free; without
  -- it, normal repeated taps scroll one row each. Credited in
  -- THIRD_PARTY_NOTICES.md for the interaction design.
  local WINDOW_SIZE = 4
  local ROW_H = 27
  local DESC_DY = 16 -- below the 16px icon, not across it

  -- Layout is left-aligned and measured, not eyeballed. The icon sits at
  -- the left margin, the name runs beside it, and the description gets
  -- its own line underneath.
  --
  -- The canvas is no longer assumed to be 160px. A state on top of the
  -- stack may expose uiSize(), and Game.lua:432-433 hands whatever it
  -- returns to Renderer:setUISize before anything draws -- so this screen
  -- can ask for the engine's wide surface. 304x144 is not invented here:
  -- it is WideBattle.WIDTH/HEIGHT (src/battle/WideBattle.lua:22-23), the
  -- same canvas the wide battle layout already uses, so a player who runs
  -- wide sees one consistent width across the game.
  --
  -- `screenW` is re-read from the renderer at the top of every draw
  -- rather than assumed, because setUISize CLAMPS: a request outside
  -- 160..640 silently becomes 160x144 (Renderer.lua:197-201). Reading
  -- back what we actually got means the layout is correct even when the
  -- request was refused, instead of drawing a 304-wide screen into a
  -- 160-wide surface.
  local CLASSIC_W, CLASSIC_H = 160, 144
  local WIDE_W, WIDE_H = 304, 144
  local screenW, screenH = CLASSIC_W, CLASSIC_H
  local MARGIN = 4
  local ICON_W = 16
  local NAME_X = MARGIN + ICON_W + 4 -- 24
  -- Descriptions sit in the SAME column as the name, not flush against
  -- the left margin. Reported from device as the layout looking like it
  -- "tilts": with the name indented past the icon and the description
  -- jutting back out to x=4, the left edge stepped in and out down the
  -- screen. One column reads straight. Costs 20px of description width
  -- (152 -> 132, i.e. 16 characters), which is why every description
  -- was shortened to fit in 0.15.3.
  local DESC_X = NAME_X
  -- Every left edge on this screen is one of exactly two values: MARGIN
  -- for the icon gutter and anything with no icon beside it, and NAME_X
  -- for the text column. 0.15.4 still drew the header at x=8 and the
  -- empty-state line at x=16 -- neither matched anything else, so the
  -- screen had four left edges (4, 8, 16, 24) and still read as tilted
  -- even after the description column was fixed in 0.15.3. The header is
  -- the worst offender because the scroll indicator opposite it IS
  -- anchored to MARGIN (right edge 156), so the top row was visibly
  -- lopsided: 8 in from the left, 4 in from the right.
  local TITLE_X = MARGIN
  local EMPTY_X = MARGIN

  -- Truncation is by measured pixel width via Font.width, so a long
  -- string is structurally unable to overflow no matter what a future
  -- ribbon's text says -- rather than relying on every description
  -- being hand-checked against the margin.
  local function clipToWidth(text, x)
    local budget = screenW - x - MARGIN
    if Font.width(text) <= budget then return text end
    local out = text
    while #out > 1 and Font.width(out .. "..") > budget do
      out = out:sub(1, #out - 1)
    end
    return out .. ".."
  end

  -- Names degrade instead of clipping mid-word. On real hardware the
  -- full "Hall of Fame Ribbon" overflowed and clipToWidth rendered it
  -- "Hall of Fame R..", which is uglier and no more informative than
  -- just dropping the suffix. So: try "<short> Ribbon", fall back to
  -- "<short>" alone, and only clip if even that won't fit. The suffix is
  -- the redundant part on a screen already titled RIBBONS, so it's the
  -- right thing to lose first.
  -- "<short> Ribbon" for a ribbon, "<short> Mark" for a mark (0.26.6 drew
  -- "Lunchtime Ribbon").
  local function suffixOf(def) return def.mark and " Mark" or " Ribbon" end

  local function fitName(def, x)
    local budget = screenW - x - MARGIN
    local base = def.short or def.name
    local full = base .. suffixOf(def)
    if Font.width(full) <= budget then return full end
    if Font.width(base) <= budget then return base end
    return clipToWidth(base, x)
  end

  -- Ribbons first, then marks (0.26.7): the icon cell stays the catalog
  -- index, so later ribbons appended after the marks still list with the
  -- ribbons.
  local function ownedRibbons(mon)
    local owned, marks = {}, {}
    for i, r in ipairs(catalog) do
      if hasRibbon(mon, r.id) then
        local list = r.mark and marks or owned
        list[#list + 1] = { def = r, cell = i }
      end
    end
    for _, m in ipairs(marks) do owned[#owned + 1] = m end
    return owned
  end

  -- Draws rows [scroll+1 .. scroll+WINDOW_SIZE] of the owned list.
  -- Returns how many rows were drawn and the owned total, so the caller
  -- can show an empty state or a scroll-position indicator.
  local function drawRibbonWindow(mon, topY, scroll)
    local img = sheet()
    local owned = ownedRibbons(mon)
    local shown = 0
    for i = scroll + 1, math.min(scroll + WINDOW_SIZE, #owned) do
      local entry = owned[i]
      local y = topY + shown * ROW_H
      local quad = ribbonQuads and ribbonQuads[entry.cell]
      if img and quad then
        -- Gen 2 only: tint the icon with the ribbon's own colour.
        --
        -- Gold is a CGB game "whose colour is already IN the picture"
        -- (Game2.lua's own words) -- a screen draws in real colour and
        -- nothing remaps it afterwards, so the mod chooses and the choice
        -- sticks. Without this the icons render as their raw greyscale
        -- and every ribbon is the same flat grey, which is what the
        -- device showed.
        --
        -- Multiply against three-value art: outline 16 stays a near-black
        -- edge, shade 96 becomes a mid tone, fill 176 becomes the body.
        -- One hue, three tones, silhouette untouched.
        --
        -- Gen 1 deliberately keeps setColor(1,1,1,1). Its colour comes
        -- from SGB zones this screen inherits, and PaletteFX buckets
        -- pixels into four shades BY RED CHANNEL -- a tint would move
        -- pixels between buckets and corrupt the shading rather than
        -- colour it. That was tried once and three of six icons collided.
        local tint = generation == 2 and entry.def.color or nil
        if type(tint) == "table" and #tint == 3 then
          love.graphics.setColor(tint[1] / 255, tint[2] / 255, tint[3] / 255, 1)
        else
          love.graphics.setColor(1, 1, 1, 1)
        end
        love.graphics.draw(img, quad, MARGIN, y)
      end
      love.graphics.setColor(0, 0, 0, 1)
      -- Full "<Name> Ribbon" per row now, not just the short label.
      -- clipToWidth is the safety net for the three longest (Hall of
      -- Fame, Best Friends, Gorgeous Royal) -- this sandbox has no real
      -- ROM font to measure against (fixtures are missing lowercase
      -- glyphs entirely), so those three specifically are worth a
      -- real-device look: either they fit, or they clip to ".." cleanly
      -- rather than running off-screen either way.
      Font.draw(fitName(entry.def, NAME_X), NAME_X, y + 4)
      Font.draw(clipToWidth(entry.def.description, DESC_X), DESC_X, y + DESC_DY)
      shown = shown + 1
    end
    return shown, #owned
  end

  -- ------- GEN 2: the list-plus-text-box layout
  --
  -- Laid out against UI Theme's list-plus-text-box mock. Worked geometry: UI Theme's
  -- M.crystalJourneyList (UI-Theme/lib/look.lua) -- COPIED, not called.
  -- Calling it would make UI Theme a hard dependency, and a reader side
  -- never depends on another mod.
  --
  -- What changes: one ribbon per row two rows apart from row 3, four
  -- visible, with the cursor beside the lit one; what that ribbon was won
  -- for moves OUT of a cramped second line under every row and into the
  -- game's own text box, where it gets two lines of 18 instead of one of
  -- 16. The page count becomes "<lit>/<total>" rather than a window range,
  -- because there is now a cursor for it to count.
  --
  -- GEN 1 IS DELIBERATELY UNCHANGED. Chrome is src/ui/gen2/Chrome and has
  -- no Gen 1 counterpart; more to the point, this screen on Gen 1 inherits
  -- its colour zones from the state underneath, so "black on white" is not
  -- this mod's to choose there. Gen 1 keeps drawRibbonWindow.
  local okChrome, Chrome = pcall(require, "src.ui.gen2.Chrome")
  if not okChrome then Chrome = nil end

  local CRYSTAL_ROWS = 4

  -- the window follows the cursor rather than the player scrolling it
  local function firstFor(cur, rows, total)
    if total <= rows then return 1 end
    local first = cur - math.floor((rows - 1) / 2)
    if first < 1 then first = 1 end
    if first + rows - 1 > total then first = total - rows + 1 end
    return first
  end

  -- `detail` is the text-box line, up to two rows of 18. Falls back to the
  -- old 16-character `description` so a catalog entry without one still
  -- says something rather than nothing.
  local function detailFor(def)
    local d = def and (def.detail or def.description)
    return type(d) == "string" and d or ""
  end

  -- Chrome works in TILE columns, not pixels, so fitName/clipToWidth (which
  -- measure against screenW) are the wrong tools here. Same degrade order as
  -- fitName though: "<short> Ribbon", then "<short>", then cut -- which is
  -- what makes the mock read "Cool Ribbon" on the first row and "Cool Super"
  -- below it, rather than clipping every row to the same stub.
  local function fitCols(text, cols)
    text = tostring(text or "")
    if #text <= cols then return text end
    return text:sub(1, math.max(1, cols))
  end

  local function fitNameCols(def, cols)
    local base = def.short or def.name or ""
    local full = base .. suffixOf(def)
    if #full <= cols then return full end
    if #base <= cols then return base end
    return fitCols(base, cols)
  end

  local function drawCrystalList(mon, cur)
    local owned = ownedRibbons(mon)
    local total = #owned
    -- 11 columns of name, then the widest count ("38/38") right-aligned
    Chrome.print(fitCols(monLabel(mon), 11), 1, 1)
    if total > 0 then
      Chrome.printRight(("%d/%d"):format(cur, total), 18, 1)
    end
    if total == 0 then
      Chrome.print("No ribbons yet.", 1, 3)
      return 0
    end
    local img = sheet()
    local first = firstFor(cur, CRYSTAL_ROWS, total)
    for n = 0, CRYSTAL_ROWS - 1 do
      local entry = owned[first + n]
      if not entry then break end
      local ty = 3 + n * 2
      local quad = ribbonQuads and ribbonQuads[entry.cell]
      if img and quad then
        -- TINTED, like the summary page and like the mock, and never at
        -- setColor(0,0,0). Two things the first engine captures taught:
        --   * black crushes all three greys (outline 16, shade 96, fill
        --     176) to one value, so every icon became a featureless blob
        --     and Cool / Cool Super / Cool Hyper were indistinguishable;
        --   * untinted is not enough either. SHAPE carries the category,
        --     but the four ranks of a category SHARE one medallion, so
        --     only the per-rank colour separates them -- which is what
        --     the mock shows: bronze, silver, gold, iridescent down the
        --     Cool rows.
        -- Gen 1 never reaches here (this whole arm is generation == 2),
        -- so the no-tint-on-Gen-1 rule is not at stake.
        local tint = entry.def.color
        if type(tint) == "table" and #tint == 3 then
          love.graphics.setColor(tint[1] / 255, tint[2] / 255, tint[3] / 255, 1)
        else
          love.graphics.setColor(1, 1, 1, 1)
        end
        love.graphics.draw(img, quad, 2, ty * 8)
        love.graphics.setColor(0, 0, 0, 1)
      end
      if first + n == cur then Chrome.cursor(2, ty) end
      Chrome.print(fitNameCols(entry.def, 16), 3, ty)
    end
    if first + CRYSTAL_ROWS - 1 < total then
      Chrome.print("▼", 18, 10)
    end
    -- the lit ribbon's reason, in the game's own box. No button hints:
    -- B-to-close is the summary's own
    -- convention anyway.
    Chrome.box(0, 12, 20, 6)
    local lit = owned[cur]
    if lit then
      local line1, line2 = detailFor(lit.def):match("^([^\n]*)\n?(.*)$")
      Chrome.print((line1 or ""):sub(1, 18), 1, 14)
      if line2 and line2 ~= "" then
        Chrome.print(line2:sub(1, 18), 1, 15)
      end
    end
    return total
  end

  -- The standalone screen (Modern UI path, and the party overview's
  -- drill-down). Self-drawn rather than a ListMenu so it renders the
  -- same icons and descriptions as the nested page.
  mod.content.screens:register("KantoRibbonsDetail", {
    new = function(game, mon)
      local state = { game = game, isOpaque = true, scroll = 0, cur = 1 }
      local total = #ownedRibbons(mon)
      local maxScroll = math.max(0, total - WINDOW_SIZE)
      -- Gen 2 moves a CURSOR and lets the window follow it; Gen 1 keeps
      -- scrolling a window with no cursor, because its layout has no
      -- text box to fill and so nothing to light up.
      local crystal = (generation == 2) and Chrome ~= nil

      function state:update()
        local input = game.input
        if not input then return end
        if input:wasPressed("up") then
          if crystal then
            self.cur = math.max(1, self.cur - 1)
          else
            self.scroll = math.max(0, self.scroll - 1)
          end
        elseif input:wasPressed("down") then
          if crystal then
            self.cur = math.min(math.max(1, total), self.cur + 1)
          else
            self.scroll = math.min(maxScroll, self.scroll + 1)
          end
        elseif input:wasPressed("a") or input:wasPressed("b")
            or input:wasPressed("left") or input:wasPressed("right") then
          -- left/right close too, so the page cycle has no dead end.
          -- On Gold this screen is reached BY left/right off the summary's
          -- edges, and a player who keeps travelling in that direction
          -- would otherwise press into a screen that ignores them. Closing
          -- puts them back on the summary, which is where the cycle
          -- continues. Harmless on Gen 1: nothing there uses left/right on
          -- this screen either, so it just joins A and B as a way out.
          game.stack:pop()
        end
      end

      -- Whether the wide canvas is wanted is decided ONCE, here, and the
      -- uiSize/sgbPalettes methods are only INSTALLED when it is.
      --
      -- That is not tidiness, it is the fix for a real regression in
      -- 0.19.0/0.20.x. Game:draw picks the screen's palette by walking
      -- DOWN the stack and stopping at the first state that has an
      -- sgbPalettes method at all (Game.lua:488-495) -- "the topmost
      -- state that knows its palette owns the screen (overlays like text
      -- boxes inherit from what's beneath them)". This screen never had
      -- one, so the search fell through to the overworld underneath and
      -- this screen INHERITED its colour zones. That inheritance is where
      -- the ribbon icons' colour has always come from.
      --
      -- Defining sgbPalettes unconditionally stopped that search here.
      -- Returning nil from it then meant no zones at all, so ADVANCED and
      -- the other colour modes drew the whole screen in flat greyscale --
      -- reported from device. Merely HAVING the method is the side
      -- effect; what it returns is secondary.
      --
      -- So when the option is off, this state carries neither method and
      -- is byte-for-byte the 0.18.0 state object. Only the wide path,
      -- which genuinely must own its palette, installs them.
      --
      -- pcall'd and defaulted: an options read that throws must leave the
      -- screen on the classic path rather than take it down.
      local okOpt, wantWide = pcall(function()
        return mod.options:get("wide_screen")
      end)
      wantWide = okOpt and wantWide or false

      if wantWide then
        -- Asked for BEFORE anything draws: Game:draw resolves the top
        -- state's surface every frame (Game.lua:432-433), so returning
        -- the wide size here is what widens the canvas.
        function state:uiSize()
          return WIDE_W, WIDE_H
        end

        -- Widening the canvas moves the SGB colorization pass out from
        -- under the screen, so the wide path has to own its palette.
        --
        -- A state exposing no zones normally gets one invented for it,
        -- but PaletteFX.whole() is hardcoded to tiles (0,0)-(19,17)
        -- (PaletteFX.lua:284-286) -- exactly 160x144. On a 304-wide
        -- canvas that remap stops dead at x=160 and leaves the right half
        -- untouched in the three forced-mono COLORS modes (OG / OG INV /
        -- CLASSIC). BattleState.lua:122-126 documents the same trap for
        -- the wide battle, which is why WideBattle ships zones() at all.
        function state:sgbPalettes()
          local w, h = self:uiSize()
          local mode = PaletteFX.mode or "gbc"
          if mode == "og" or mode == "og_inv" or mode == "classic" then
            return { PaletteFX.zone(PaletteFX.GRAYS, 0, 0, w / 8 - 1, h / 8 - 1) }
          end
          -- Colour modes: a full-canvas passthrough zone, the shape
          -- WideBattle.zones() uses for the same case. NOT nil -- nil
          -- here would strip colour exactly the way the 0.19.0
          -- regression did, since this method's presence has already
          -- ended Game.lua's search for a palette owner.
          return { { colors = false, x = 0, y = 0, w = w, h = h } }
        end
      end

      function state:draw()
        -- Read back the surface we actually got rather than the one we
        -- asked for. setUISize clamps a request outside 160..640 to the
        -- classic size without saying so, and other things (a wide
        -- battle underneath) can own the surface instead -- in either
        -- case the layout below has to follow the real width.
        local okSize, w, h = pcall(function()
          return Renderer:uiSize()
        end)
        screenW = (okSize and type(w) == "number") and w or CLASSIC_W
        screenH = (okSize and type(h) == "number") and h or CLASSIC_H

        -- The ground is the DEFAULT BOX PALETTE's first colour, not raw
        -- white (UI Theme's ANIMA look). Under ANIMA that palette entry is the pale
        -- green paper; with UI Theme absent or set to VANILLA it is the
        -- game's own white, so this is the same screen as before. No
        -- dependency and nothing to gate: the mod never asks which theme
        -- is on, it just draws through the engine's palette and lets UI
        -- Theme's wraps do the rest.
        --
        -- Read EVERY FRAME, as the spec says -- the player can change the
        -- theme while this screen is open, and a value cached at load
        -- would strand the old ground.
        --
        -- Chrome is Gen 2 only, so Gen 1 keeps literal white: its colour
        -- comes from the SGB zones beneath anyway, and there is no theme
        -- there to follow.
        if crystal then
          -- UI Theme refreshes the shared paper on paletteFill. A zero-area
          -- fill syncs even an empty page. Keep the existing RGB ground
          -- below independent of shader availability and colour ramps.
          Chrome.paletteFill(0, 0, 0, 0)
        end
        local gr, gg, gb = 1, 1, 1
        local pal = Chrome and Chrome.DEFAULT_BOX_PALETTE
        local paper = type(pal) == "table" and pal[1]
        if type(paper) == "table" and #paper >= 3 then
          gr, gg, gb = paper[1] / 255, paper[2] / 255, paper[3] / 255
        end
        love.graphics.setColor(gr, gg, gb, 1)
        love.graphics.rectangle("fill", 0, 0, screenW, screenH)
        love.graphics.setColor(0, 0, 0, 1)

        if crystal then
          drawCrystalList(mon, self.cur)
          return
        end
        -- The indicator is measured FIRST so the title can be clipped
        -- against the space it actually leaves. A 10-character nickname
        -- (80px) and the widest indicator ("14-17/17", 64px) come to
        -- exactly 156 with the margins -- i.e. they just fit today, with
        -- nothing to spare. Rather than leave the top row depending on
        -- that coincidence, the title yields.
        --
        -- position within the OWNED list only -- never a hint about
        -- ribbons not yet earned.
        -- Right-aligned by MEASURED width: this used to draw at a
        -- hardcoded x=108, which fit "1-4/17" but ran off the edge
        -- once the numbers got wider ("14-17/17" is 64px and ended at
        -- 172, past the 156 margin). Anchoring to the right margin
        -- keeps it inside no matter how many ribbons exist.
        local label
        if total > WINDOW_SIZE then
          label = ("%d-%d/%d"):format(self.scroll + 1,
            math.min(self.scroll + WINDOW_SIZE, total), total)
        end
        local titleBudget = screenW - MARGIN - TITLE_X
        if label then
          titleBudget = titleBudget - Font.width(label) - 4
        end
        local title = mon and monLabel(mon) or "RIBBONS"
        if Font.width(title) > titleBudget then
          title = clipToWidth(title, screenW - MARGIN - titleBudget)
        end
        Font.draw(title, TITLE_X, 4)
        if label then
          Font.draw(label, screenW - MARGIN - Font.width(label), 4)
        end
        local shown = drawRibbonWindow(mon, 20, self.scroll)
        if shown == 0 then
          love.graphics.setColor(0, 0, 0, 1)
          Font.draw("No ribbons yet.", EMPTY_X, 64)
        end
      end

      return state
    end,
  })

  -- THE way ribbons open, in every UI: chained into the status screen's
  -- own page cycle, so A reads STATS -> MOVES -> RIBBONS -> close with no
  -- menu entry anywhere. The stock summary screen exposes no hook, so
  -- this patches SummaryMenu.update at runtime -- input still flows
  -- through the native state even under gen1_modern_ui's replacement
  -- drawing, which is why one patch covers both UIs (and why no engine
  -- file edit or separate engine zip is needed). engine_internals is
  -- declared for exactly this; Snag Quest's BattleState.throwBall patch
  -- is the precedent. `self.pageCount or 2` keeps it correct on a stock
  -- two-page screen and on any engine where other mods add pages.
  --
  -- BOTH generations are patched, and deliberately without asking which
  -- game is booting. Gold runs a parallel engine: it never instantiates
  -- src.ui.SummaryMenu, and Gen 1 never instantiates
  -- src.ui.gen2.SummaryMenu, so installing both wrappers is safe and each
  -- is dead code on the other side. That is capability detection applied
  -- to modules -- patch what exists, let the generation pick.
  --
  -- pcall'd: on any build where a module is absent, the mod carries on
  -- with the one it did find rather than failing to load.
  local okGen1, SummaryClass = pcall(require, "src.ui.SummaryMenu")
  if okGen1 and type(SummaryClass) == "table" and SummaryClass.update then
    SummaryClass._krOriginals = SummaryClass._krOriginals or {}
    local g1O = SummaryClass._krOriginals
    g1O.update = g1O.update or SummaryClass.update
    SummaryClass.update = function(self, dt)
      local input = self.game and self.game.input
      local last = self.pageCount or 2
      if input and (self.page or 1) >= last
          and (input:wasPressed("a") or input:wasPressed("b")) then
        local game, mon = self.game, self.mon
        game.stack:pop()
        mod.ui.push(game, "KantoRibbonsDetail", mon)
        return
      end
      return g1O.update(self, dt)
    end
  end

  -- Gold's summary screen, chained at the equivalent beat.
  --
  -- The page model is genuinely different, so this is not the Gen 1 patch
  -- with a different require. Gold has exactly three pages -- PINK(1),
  -- GREEN(2), BLUE(3) -- and its own update (src/ui/gen2/SummaryMenu.lua)
  -- reads: B closes from anywhere, left/right turn pages, up/down walk the
  -- party, and A "quits on the last page and otherwise FALLS THROUGH into
  -- .d_right". So A-on-BLUE is Gold's own "past the last page" moment, and
  -- that is the beat worth taking.
  --
  -- Two arms of Gold's update must NOT be intercepted:
  --   * the move-detail sub-screen (self.moveDetail), where A picks up and
  --     places a move -- stealing A there would break move reordering;
  --   * an EGG, which has no pages, no ribbons, and whose own arm exits on
  --     either A or B (Breeding marks the slot mon.isEgg rather than
  --     overwriting the species).
  --
  -- Gold PUSHES rather than replacing: Gen 1 pops the summary first
  -- because its page cycle ends there, but Gold's close() runs a caller's
  -- onClose callback whose cleanup this mod does not own. Pushing on top
  -- leaves that contract alone and makes B walk back to the summary
  -- instead of out to the party list. Worth knowing when comparing the
  -- two generations side by side -- it is a deliberate difference, not
  -- drift.
  local okGen2, Gen2Summary = pcall(require, "src.ui.gen2.SummaryMenu")
  if okGen2 and type(Gen2Summary) == "table" and Gen2Summary.update then
    Gen2Summary._krOriginals = Gen2Summary._krOriginals or {}
    local g2O = Gen2Summary._krOriginals
    g2O.update = g2O.update or Gen2Summary.update
    local LAST_PAGE = Gen2Summary.BLUE_PAGE or 3
    local FIRST_PAGE = Gen2Summary.PINK_PAGE or 1
    Gen2Summary.update = function(self, dt)
      local input = self.game and self.game.input
      local mon = self.mon
      if input and not self.moveDetail
          and not (type(mon) == "table" and mon.isEgg == true) then
        -- Ribbons behaves as a FOURTH page, so every way Gold moves
        -- between pages reaches it. Gold's turnPage WRAPS in both
        -- directions (right past BLUE lands on PINK, left from PINK lands
        -- on BLUE), so intercepting only A left the d-pad cycling round
        -- three pages and skipping ribbons entirely -- reported from
        -- device, and the reason this is not just the A arm.
        --
        -- Right from the last page and left from the first are the two
        -- edges the wrap would have crossed; taking both puts ribbons
        -- exactly where the wrap used to go, in the direction the player
        -- was already travelling. A on the last page stays as it was,
        -- since that is Gold's own "quit" beat and Gen 1's equivalent.
        local page = self.page
        local opens =
          (page == LAST_PAGE
            and (input:wasPressed("a") or input:wasPressed("right")))
          or (page == FIRST_PAGE and input:wasPressed("left"))
        if opens then
          mod.ui.push(self.game, "KantoRibbonsDetail", mon)
          return
        end
      end
      return g2O.update(self, dt)
    end
  end

  -- and a whole-party overview, for checking everyone without backing
  -- out to the party menu each time
  mod.hooks:wrap("ui.start_menu.items", function(next, game, items)
    local out = next(game, items)
    if type(out) ~= "table" then return out end
    -- desc is a TWO-ITEM LIST, not "line one\nline two".
    -- StartMenu draws desc[1] at row 14 and desc[2] at row 16 and splits a
    -- string ONLY when item.translateDesc is set, which is for the cart's
    -- own rows -- "mod-supplied labels are content and stay raw"
    -- (StartMenu.lua:134-144). So a mod handing it a string indexes to nil
    -- and silently draws NOTHING. Ten characters per line: the box is 10
    -- tiles wide (paletteFill at StartMenu.lua:449).
    return mod.ui.insertBefore(out, "SAVE", {
      label = "RIBBONS",
      desc = { "Ribbons", "you've won" },
      onSelect = function() mod.ui.push(game, "KantoRibbonsParty") end,
    })
  end)
end
