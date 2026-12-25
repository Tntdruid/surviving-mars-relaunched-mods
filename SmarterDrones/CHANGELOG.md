# Changelog – Smarter Drones

The newest entry is copied to `last_changes` in `metadata.lua` before upload; Mod Editor raises `version` itself.

## 1.00-010 – 2026-12-24
- Fixed: hub balancing could empty a hub of drones over time. A hub now keeps at least half of its drones, and drones moved to a busy hub return when the work there is done.

## 1.00-009 – 2026-12-20
- New: a task goes to the nearest free drone of the hub when it is clearly closer than the drone that asked, so
  drones waiting at hub extenders take the work around them. Can be turned off in Mod Options.

## 1.00-008 – 2026-12-20
- Fixed: drones waiting at hub extenders did not work, and an error in it stopped idle drones from returning
  home, so they gathered at depots and stations. Idle drones return home again and do wait at extenders.
- New: a share of each hub's drones (20% by default, Mod Options) waits at the hub's extenders instead of at the
  hub, so distant buildings are reached sooner. The hub tooltip shows how many are stationed.

## 1.00-007 – 2026-12-19
- Fixed: drones no longer take far depot-to-depot trips and then wait, which kept hubs at Heavy load and pulled in
  extra drones. Such trips are now filtered out of the task search. New logo and version 1.0.
