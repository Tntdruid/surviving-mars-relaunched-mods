![Surviving Mars: Relaunched - mods by Tntdruid](art/banner.png)

# Surviving Mars: Relaunched mods

Mods for Surviving Mars: Relaunched by Tntdruid. Subscribe on Steam Workshop or Paradox Mods; this is the source code.

| Mod | What it does | Get it |
|---|---|---|
| [Accumulator Upgrades](AccumulatorUpgrades) | Send power across Mars without cables, and research better batteries: capacity, charging speed and output. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3861842163) · [Paradox](https://mods.paradoxplaza.com/mods/173749/Any) |
| [Build Menu Search](BuildMenuSearch) | Type a name in the build menu to find a building in any category or submenu. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3865948169) · [Paradox](https://mods.paradoxplaza.com/mods/175217/Any) |
| [Call Commander](CallCommander) | Automated RC Explorers explore the underground, and an RC Commander clears the rubble that stops them. | Not released yet |
| [Maintenance and Salvage](MaintenanceSalvage) | Choose what building maintenance costs, how fast buildings deteriorate and how much you get back when you salvage them. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3862878619) · [Paradox](https://mods.paradoxplaza.com/mods/174086/Any) |
| [Minimap](Minimap) | A small map of the colony with terrain, zoom and names. Click it to move the camera or select a building. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3861094964) · [Paradox](https://mods.paradoxplaza.com/mods/173463/Any) |
| [Mod Options Button](ModOptionsButton) | MOD OPTIONS button in the in-game and main menu: no more Options - Mod Options. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3859590239) · [Paradox](https://mods.paradoxplaza.com/mods/173112/Any) |
| [Move Building](MoveBuilding) | Move a building: place it again elsewhere for free, and the old one is removed when the new one is built. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3859532259) · [Paradox](https://mods.paradoxplaza.com/mods/173092/Any) |
| [Plant Oxygen](PlantOxygen) | Crops in domes produce Oxygen: what the dome does not use goes into the Oxygen grid. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3865960650) · [Paradox](https://mods.paradoxplaza.com/mods/175221/Any) |
| [Research Path](ResearchPath) | Shift+click a technology to put the whole path to it on the wishlist. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3862253806) · [Paradox](https://mods.paradoxplaza.com/mods/173887/Any) |
| [Shuttle Priority](ShuttlePriority) | Shuttles keep flying during a Compute shortage, as long as there is enough Compute for the Shuttle Hubs. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3862794758) · [Paradox](https://mods.paradoxplaza.com/mods/174065/Any) |
| [Smart Depots](SmartDepots) | Choose how much of each resource a depot keeps. Drones and Shuttles do the rest. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3862752086) · [Paradox](https://mods.paradoxplaza.com/mods/174054/Any) |
| [Smart Factories](SmartFactories) | Factories pause when there is enough in stock, and start again when it is used. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3863749198) · [Paradox](https://mods.paradoxplaza.com/mods/174371/Any) |
| [Smart Heaters](SmartHeaters) | Subsurface Heaters only run when a building in range needs heat, during Cold Waves or in cold areas. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3859920443) · [Paradox](https://mods.paradoxplaza.com/mods/173190/Any) |
| [Smarter Drones](SmarterDrones) | Smarter drone task choice: nearer pickups, urgent repairs first, hub balancing, early recharge, preventive maintenance, fewer far depot trips, drones waiting at hub extenders and a logistics panel. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3859261316) · [Paradox](https://mods.paradoxplaza.com/mods/173014/Any) |
| [Underground Lights](UndergroundLights) | RC Constructors build Light Tripods in the dark parts of the underground by themselves. | [Steam](https://steamcommunity.com/sharedfiles/filedetails/?id=3863151057) · [Paradox](https://mods.paradoxplaza.com/mods/174172/Any) |

Found a bug or have an idea? Open an issue and name the mod in the title. Each mod folder has its own `CHANGELOG.md`.

## Development

Each subfolder with a `metadata.lua` is a mod (MoveBuilding, SmarterDrones, ModOptionsButton …).
`tools\smr-mod.ps1` installs them and syncs them after an upload. Run it from the Terminal panel in this folder.

```powershell
.\tools\smr-mod.ps1 status
.\tools\smr-mod.ps1 install MoveBuilding
.\tools\smr-mod.ps1 sync MoveBuilding
.\tools\smr-mod.ps1 describe MoveBuilding
```

- **status**: for every mod, shows the project version, installed copies, the Paradox copy and the top of the changelog.
- **describe**: writes `description` in `metadata.lua` from `tools\steam_description.bbcode`, in the format the game turns
  into BBCode for Steam and HTML for Paradox Mods at an upload. `install` does this too, so edit only the bbcode file.
  Test: `.\tools\test_description.ps1` (needs `lua` and the game).
- **install**: copies the mod to its one installed copy (the game may have named that folder after the title at an
  upload), else to `%AppData%\Surviving Mars Relaunched\Mods\<folder>` (without `tools`, `CHANGELOG.md`
  and `README.md`) and checks the code's md5. It warns about a Paradox copy, extra copies with the same id, a broken
  folder without `metadata.lua`, a `last_changes` that doesn't match the `## Next (unreleased)` entry, and mod options missing
  from `default_options` in `metadata.lua` (the game loads saved option values only for those; status warns too). It stops if
  the installed copy is newer (an upload not yet synced).
- **sync**: after an upload, copies `metadata.lua`, `items.lua` (new `version`, `pdx_id`, `steam_id`) and `Data` (items Mod Editor moved out of
  `items.lua`) back and renames
  `## Next (unreleased)` in `CHANGELOG.md` to the uploaded version and today's date (creates the changelog if missing).

- **links**: updates the "More mods by me" section in every mod's `tools/steam_description.bbcode` with links to the other mods
  on Steam (those with a `steam_id`), described by the first sentence of their own text. `sync` runs it too. The next `install` and upload sends the changed texts.

Versions are written as the game shows them in Mod Manager (`v1.00-003`). Mod Editor saves the mod right after an
upload (version + 1), so the uploaded package is one below the `version` in `metadata.lua`; sync names the entry after the package.

`-DryRun` shows what would happen; `-Force` installs even when the installed copy is newer.

### A change, start to finish

1. Change the code, write it under `## Next (unreleased)` at the top of `CHANGELOG.md` and in `last_changes`.
   Keep the Steam text in `tools/steam_description.bbcode` up to date too (every mod has one; the upload sends it).
2. `install`, then restart the game (Lua is loaded at start, not when a savegame is loaded) and test.
3. Disable or delete the Paradox copy in Mod Manager, upload the local mod from Mod Editor.
4. `sync`.

### Tests

The tests run outside the game with Lua 5.4, from the mod's folder:

```powershell
cd MoveBuilding
lua tools/test_savegame.lua Code/MoveBuilding.lua
```

## License

[MIT](LICENSE)
