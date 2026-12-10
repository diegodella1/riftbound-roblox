--!strict
-- Riftbound: Tactical Wave Mutators (Replayability & Co-op Chaos)

local MutatorsConfig = {}

export type MutatorDef = {
	Id: string,
	Name: string,
	ShortName: string,
	Description: string,
	AccentColor: Color3,
	Gravity: number?,
	GoldMult: number?,
	EnemyHpMult: number?,
	EnemySpeedMult: number?,
	TrapCooldownMult: number?,
	VolatileExplosionDamage: number?,
	VolatileExplosionRadius: number?,
	CoinBonusMult: number?,
}

MutatorsConfig.Order = {
	"None",
	"DoubleGold",
	"LowGravity",
	"VolatileEnemies",
	"TurboWaves",
}

MutatorsConfig.Items = {
	None = {
		Id = "None",
		Name = "Estandar",
		ShortName = "ESTANDAR",
		Description = "Reglas clasicas equilibradas de RIFTBOUND.",
		AccentColor = Color3.fromRGB(168, 162, 188),
		CoinBonusMult = 1.0,
	},
	DoubleGold = {
		Id = "DoubleGold",
		Name = "Fiebre del Oro",
		ShortName = "ORO x2",
		Description = "+100% oro por bajas para construir fortalezas masivas, pero enemigos +25% vida.",
		AccentColor = Color3.fromRGB(245, 198, 88),
		GoldMult = 2.0,
		EnemyHpMult = 1.25,
		CoinBonusMult = 1.15,
	},
	LowGravity = {
		Id = "LowGravity",
		Name = "Gravedad de Grieta",
		ShortName = "GRAV BAJA",
		Description = "Gravedad lunar (75): saltos acrobaticos y empujes de trampas potenciados (+15% monedas).",
		AccentColor = Color3.fromRGB(130, 215, 255),
		Gravity = 75,
		CoinBonusMult = 1.15,
	},
	VolatileEnemies = {
		Id = "VolatileEnemies",
		Name = "Horda Volatil",
		ShortName = "VOLATIL",
		Description = "Los enemigos estallan al morir danando a otros enemigos cercanos en 9 studs (+20% monedas).",
		AccentColor = Color3.fromRGB(255, 115, 55),
		VolatileExplosionDamage = 48,
		VolatileExplosionRadius = 9.5,
		CoinBonusMult = 1.20,
	},
	TurboWaves = {
		Id = "TurboWaves",
		Name = "Ritmo Frenetico",
		ShortName = "TURBO",
		Description = "Enemigos +20% velocidad, trampas recargan 25% mas rapido (+25% monedas).",
		AccentColor = Color3.fromRGB(215, 115, 255),
		EnemySpeedMult = 1.20,
		TrapCooldownMult = 0.75,
		CoinBonusMult = 1.25,
	},
}

return MutatorsConfig
