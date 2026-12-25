# Changelog – Smart Heaters

The newest entry is copied to `last_changes` in `metadata.lua` before upload; Mod Editor raises `version` itself.

## 1.00-002 – 2026-12-20
- First version: Subsurface Heaters only run when a building in range would freeze or get the cold penalty without
  heat (Cold Waves, cold areas, asteroids). Idle heaters use no power or water. Options to turn it off or to ignore
  the cold penalty.
- Fixed before release: Lua error "attempt to call a nil value (upvalue 'orig_GetWorkNotPermittedReason')" when
  heaters were updated; the inherited game method is now found per heater class.
