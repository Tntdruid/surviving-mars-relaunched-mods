return {
	PlaceObj('ModItemOptionToggle', {
		'name', "Enabled",
		'DisplayName', "Smart heaters",
		'Help', "Subsurface Heaters only run when a building in their range needs heat. Turn off to let every heater run all the time, as in the base game.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemOptionToggle', {
		'name', "AvoidPenalty",
		'DisplayName', "Also prevent the cold penalty",
		'Help', "On: a heater runs when a building in range would get the cold penalty (it works slower or uses more power). Off: it only runs when a building would freeze, which saves more power and water.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemCode', {
		'name', "SmartHeaters",
		'CodeFileName', "Code/SmartHeaters.lua",
	}),
}