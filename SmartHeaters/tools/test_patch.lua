-- Regression test (Lua 5.4, outside the game): the heater wrap must work when GetWorkNotPermittedReason is only
-- inherited at mod load (v1.00-001 called a nil original). Run: lua tools/test_patch.lua Code/SmartHeaters.lua
local M = {}
function M.f(...) return ... end
empty_table = {}; empty_func = function() end; return_0 = function() return 0 end
function table.find(t, v) for i, x in ipairs(t) do if x == v then return i end end end
const = { MaxHeat = 255, HourDuration = 1 }
OnMsg = {}; function MapGameTimeRepeat() end; function CreateGameTimeThread() end
CurrentModOptions = {}; CurrentModId = "x"
ColdSensitive = { IsFreezing = function() end }; ElectricityConsumer = { IsFreezing = function() end }
NotWorkingWarning = {}; function Untranslated(s) return s end
BaseBuilding = { GetWorkNotPermittedReason = function(self) if not self.ui_working then return "TurnedOff" end end }
local Shifts = { GetWorkNotPermittedReason = function(self) if self.closed then return "InactiveWorkshift" end end }
-- inherited (not own) method in the heater classes, as in the game at mod load
g_Classes = {
  BaseBuilding = BaseBuilding, ShiftsBuilding = Shifts,
  SubsurfaceHeaterBase = { __ancestors = { BaseBuilding = true, ShiftsBuilding = true } },
  SubsurfaceHeater = { __parents = { "SubsurfaceHeaterBase" }, __ancestors = { SubsurfaceHeaterBase = true, BaseBuilding = true, ShiftsBuilding = true } },
  Other = {},
}
dofile(arg[1])
local H = g_Classes.SubsurfaceHeater
local function obj(t) t.class = "SubsurfaceHeater"; return t end
assert(H.GetWorkNotPermittedReason == g_Classes.SubsurfaceHeaterBase.GetWorkNotPermittedReason)
assert(g_Classes.Other.GetWorkNotPermittedReason == nil, "other classes untouched")
assert(H.GetWorkNotPermittedReason(obj{ ui_working = true }) == nil)
assert(H.GetWorkNotPermittedReason(obj{ ui_working = false, smart_heater_idle = true }) == "TurnedOff")
assert(H.GetWorkNotPermittedReason(obj{ ui_working = true, closed = true }) == "InactiveWorkshift")
assert(H.GetWorkNotPermittedReason(obj{ ui_working = true, smart_heater_idle = true }) == "SmartHeaterIdle")
SmartHeaters.PatchClasses() -- idempotent
assert(H.GetWorkNotPermittedReason(obj{ ui_working = true }) == nil)
print("ok")
