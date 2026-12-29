return {
	PlaceObj('ModItemOptionNumber', {
		'name', "CropOxygen",
		'DisplayName', "Oxygen from crops (%)",
		'Help', "How much Oxygen crops in domes give. At 100% they give the amount shown for each crop: the dome uses it first, and the rest goes into the Oxygen grid. Above 100% the extra goes into the grid too.",
		'DefaultValue', 100,
		'MinValue', 100,
		'MaxValue', 500,
		'StepSize', 25,
	}),
	PlaceObj('ModItemCode', {
		'name', "PlantOxygen",
		'CodeFileName', "Code/PlantOxygen.lua",
	}),
}