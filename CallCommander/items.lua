return {
	PlaceObj('ModItemOptionToggle', {
		'name', "Enabled",
		'DisplayName', "RC Commanders clear blockades",
		'Help', "An available RC Commander clears the rubble that stops an automated RC Explorer underground.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemOptionToggle', {
		'name', "ReturnHome",
		'DisplayName', "Drive back afterwards",
		'Help', "On: the RC Commander drives back to where it was. Off: it stays at the cleared blockade.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemOptionToggle', {
		'name', "Explore",
		'DisplayName', "RC Explorers explore by themselves",
		'Help', "An automated RC Explorer underground drives into unexplored areas when it has no anomaly to analyze.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemOptionToggle', {
		'name', "OpenNewAreas",
		'DisplayName', "Open new areas",
		'Help', "On: when an automated RC Explorer has nothing left to analyze or explore, the nearest blockade is cleared, so new anomalies can be found. Off: only blockades that stop it from reaching a revealed anomaly are cleared.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemCode', {
		'name', "CallCommander",
		'CodeFileName', "Code/CallCommander.lua",
	}),
}
