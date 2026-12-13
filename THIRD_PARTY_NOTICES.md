# Third-party notices

- **gen1recomp** — this mod targets the
  [gen1recomp](https://github.com/bryanthaboi/gen1recomp) engine (mod
  API 2) and reaches engine internals under the `engine_internals`
  permission: it patches `SummaryMenu.update` in memory at runtime to
  chain the ribbons screen into the status-screen page cycle.
- **Pokemon Snag** — optional integration. Reads the `mon.snagged` marker
  it sets on snagged Pokémon (0.7.4+) so the Snag Ribbon can apply
  retroactively; no code is shared.
- **Kanto Achievements** — optional; reserved for future ribbons that
  read its exported stats.
- **Kanto Contests** — optional integration. Reads `mon.contestWins`,
  the per-category record it writes on the Pokémon that won, so the
  contest ribbons apply retroactively; no code is shared.
- **[Happiness](https://github.com/thorkdev/gen1recomp-happiness)** by
  thorkdev — optional integration. Reads `mon.happiness`, the 0–255 value
  it tracks for every Pokémon, so the Best Friends Ribbon can be earned
  by any Pokémon rather than only Yellow's lab Pikachu; no code is
  shared.
- The ribbon system reimagined here is inspired by the Generation III–IX
  ribbons of the official games; no assets or data from those games are
  included. All icon art (`ribbons.png`) is original to this mod.
- **Ribbon and mark icons** (`ribbons.png`, all 167 cells, since 0.26.13)
  are by the developer (Mister Miracle), drawn in ChatGPT/Codex (return
  `kanto_ribbons-art.zip`, the with-marks sheet, 2026-12-12). The file is
  a byte-for-byte copy of the returned sheet.
- **G1R HoldToScrollUI** by WizzStar
  (https://github.com/WizzStar/PKMN-G1R-HoldToScrollUI-Mod) is not a
  dependency and no code from it is used, but its interaction design
  prompted the 0.12.0 scroll redesign: the ribbons screen polls
  ordinary directional input the same way any menu does, so a player
  who also has that mod installed gets its hold-to-repeat behavior on
  this screen for free.
- The Shiny Ribbon was suggested by **Miss Default Bunny** in the
  gen1recomp Discord.
- **LeHaz** reported, in the gen1recomp Discord, that a save imported from
  a real cartridge never received the Starter Ribbon — the bug fixed in
  0.20.1.
- This mod is released under the MIT licence (see `LICENSE`). That
  licence covers this mod's own code and its original art only — it makes
  no claim over ROM-derived material or Nintendo trademarks, neither of
  which this mod contains or could relicense.
- **anima-nel MEOWTH** — `assets/meowth_anima.png` is the normal MEOWTH
  six-frame walker from anima-nel's GBC Pokemon Overworld Sprite pack
  (Gen 1, https://anima-nel.itch.io), used unchanged (SHA-256
  `07540808c8bbc39a192d4d2502794ffe33bf606b30733705de03aecf58cda310`) as
  the Celadon Mansion MEOWTH on Gold, Silver and Crystal. It is used within
  this mod under the artist's terms and is not a redistribution of the
  pack; only this sheet is included. This artwork is not covered by this
  mod's licence.
- Pokémon and all related names are trademarks of Nintendo / Creatures
  Inc. / GAME FREAK inc. This mod contains no ROM data or copyrighted
  assets; it is a fan-made script mod and requires the user's own game
  copy via gen1recomp.
