# Changelog – Move Building

The newest entry is copied to `last_changes` in `metadata.lua` before upload; Mod Editor raises `version` itself.

## 1.00-006 – 2026-12-24
- Upgrades now move along with the building for free, on or off as they were. Before, they were lost.
- An upgrade still underway is started again at the new spot; resources already delivered for it are left on the ground.

## 1.00-005 – 2026-12-22
- Fixed: a move underway was forgotten when the game was saved, restarted and loaded, so the old building stayed when
  the new one was complete. Moves started in a save from an older version are not known: remove that old building yourself.

## 1.00-004 – 2026-12-20
- Same code as 1.00-003, uploaded again (same notes on Paradox Mods/Workshop).

## 1.00-003 – 2026-12-20
- Fixed: the Move button had no icon in the Paradox Mods/Workshop version.

## 1.00-002 – 2026-12-20
- New option **Move cost (%)** under Mod Options: moving can cost a share of the normal construction cost. Free by default.
- The construction cost shown while placing a moved building is the move cost, not the full price.

## 1.00-001 – 2026-12-20
- First version: Move button next to Copy in the building infopanel. The new site is free, drones build it, and
  the old building is removed when it is complete.
