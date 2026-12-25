return {
	PlaceObj('ModItemOptionNumber', {
		'name', "MaintenanceCost",
		'DisplayName', "Maintenance cost (%)",
		'Help', "How much of the maintenance resource a repair needs. 100 is the base game. At 0 repairs are free, but a Drone still has to do the work.",
		'DefaultValue', 100,
		'MaxValue', 300,
		'StepSize', 10,
	}),
	PlaceObj('ModItemOptionNumber', {
		'name', "WearSpeed",
		'DisplayName', "Deterioration speed (%)",
		'Help', "How fast buildings deteriorate, from age and from dust. 100 is the base game. At 0 they no longer deteriorate, so they need no regular maintenance.",
		'DefaultValue', 100,
		'MaxValue', 300,
		'StepSize', 10,
	}),
	PlaceObj('ModItemOptionNumber', {
		'name', "SalvageRefund",
		'DisplayName', "Salvage refund (%)",
		'Help', "How much of a building's cost, upgrades included, you get back when you salvage it. 50 is the base game. Technologies that raise the refund still count, up to the full cost.",
		'DefaultValue', 50,
		'StepSize', 5,
	}),
	PlaceObj('ModItemCode', {
		'name', "MaintenanceSalvage",
		'CodeFileName', "Code/MaintenanceSalvage.lua",
	}),
}