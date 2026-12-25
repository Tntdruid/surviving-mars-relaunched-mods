return {
	PlaceObj('ModItemOptionNumber', {
		'name', "MoveCostPct",
		'DisplayName', "Move cost (%)",
		'Help', "How much of the normal construction cost moving a building costs. 0 makes moving free; 100 costs the same as building a new one. The old building never refunds anything.",
		'StepSize', 10,
	}),
	PlaceObj('ModItemCode', {
		'name', "MoveBuilding",
		'CodeFileName', "Code/MoveBuilding.lua",
	}),
}