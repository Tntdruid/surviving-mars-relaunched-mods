return {
	PlaceObj('ModItemOptionToggle', {
		'name', "Enabled",
		'DisplayName', "Stock limits",
		'Help', "Factories pause when the stock limit you set in their infopanel is reached. Turn off to let every factory run all the time, as in the base game; your limits are kept.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemCode', {
		'name', "SmartFactories",
		'CodeFileName', "Code/SmartFactories.lua",
	}),
}