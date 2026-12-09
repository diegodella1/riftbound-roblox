--!strict
-- Riftbound: Explicit Elemental Combo Rules (Anti-Recursion Protected)

local CombosConfig = {}

CombosConfig.Rules = {
	TarIgnite = {
		Id = "TarIgnite",
		DisplayName = "COMBO: BREA INCENDIADA!",
		BonusDamage = 85,
		SplashRadius = 11,
		Color = Color3.fromRGB(255, 130, 40),
		CooldownPerEnemy = 3.0,
		TarRecoverySeconds = 6.0,
		AchievementId = "combo_ignite_25",
	},
	FrostShatter = {
		Id = "FrostShatter",
		DisplayName = "COMBO: FRACTURA GLACIAL!",
		BonusDamage = 130,
		SplashRadius = 9,
		Color = Color3.fromRGB(130, 235, 255),
		CooldownPerEnemy = 2.5,
		AchievementId = "combo_shatter_25",
	},
	WetOverload = {
		Id = "WetOverload",
		DisplayName = "COMBO: SOBRECARGA ELECTRICA!",
		BonusDamage = 55,
		ExtraChainTargets = 3,
		ExtraChainRange = 18,
		Color = Color3.fromRGB(95, 225, 255),
		CooldownPerEnemy = 2.0,
		AchievementId = "combo_chain_25",
	},
	DisplacementKill = {
		Id = "DisplacementKill",
		DisplayName = "COMBO: DESPLAZAMIENTO LETAL!",
		BonusDamage = 45,
		Color = Color3.fromRGB(255, 205, 85),
		CooldownPerEnemy = 1.5,
		AchievementId = "combo_hazard_15",
	},
	AoECluster = {
		Id = "AoECluster",
		DisplayName = "COMBO: EMBUDO DEVASTADOR!",
		MinTargets = 4,
		BonusMultiplier = 0.25,
		Color = Color3.fromRGB(220, 140, 255),
		CooldownPerPlayer = 3.0,
	},
}

return CombosConfig
