--!strict
-- Riftbound v2.0: Night Survival Cycle Lighting Presets & 5 Random Night Events

local NightEventsConfig = {}

export type LightingPreset = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	FogColor: Color3,
	FogDecay: Color3,
	FogDensity: number,
}

export type NightEventDef = {
	Id: string,
	Name: string,
	ShortName: string,
	Description: string,
	AccentColor: Color3,
	Lighting: LightingPreset,
	EnemyHpMult: number?,
	EnemySpeedMult: number?,
	EnemyDamageMult: number?,
	GoldMult: number?,
	TrapCooldownMult: number?,
	ApplyWetOnSpawn: boolean?,
	BonusSupplyChests: number?,
	ExtraWardenElites: number?,
}

-- Warm golden sunrise during Preparation / Intermission (Build Phase)
NightEventsConfig.DAY_PRESET = {
	ClockTime = 7.1,
	Brightness = 2.65,
	Ambient = Color3.fromRGB(115, 102, 92),
	OutdoorAmbient = Color3.fromRGB(158, 136, 112),
	FogColor = Color3.fromRGB(228, 186, 140),
	FogDecay = Color3.fromRGB(145, 110, 88),
	FogDensity = 0.22,
} :: LightingPreset

-- Standard moonlit midnight (Night 1)
NightEventsConfig.NIGHT_PRESET = {
	ClockTime = 0.6,
	Brightness = 1.2,
	Ambient = Color3.fromRGB(48, 52, 78),
	OutdoorAmbient = Color3.fromRGB(64, 72, 112),
	FogColor = Color3.fromRGB(28, 34, 62),
	FogDecay = Color3.fromRGB(18, 22, 42),
	FogDensity = 0.36,
} :: LightingPreset

NightEventsConfig.Order = {
	"BloodMoon",
	"AbyssalFog",
	"LightningStorm",
	"RiftRain",
	"WardenNight",
}

NightEventsConfig.Items = {
	BloodMoon = {
		Id = "BloodMoon",
		Name = "Luna de Sangre",
		ShortName = "LUNA DE SANGRE",
		Description = "Enemigos +20% velocidad y +15% vida, pero sueltan +40% de oro.",
		AccentColor = Color3.fromRGB(235, 62, 78),
		Lighting = {
			ClockTime = 0.2,
			Brightness = 1.35,
			Ambient = Color3.fromRGB(98, 36, 44),
			OutdoorAmbient = Color3.fromRGB(132, 46, 56),
			FogColor = Color3.fromRGB(122, 28, 38),
			FogDecay = Color3.fromRGB(58, 14, 22),
			FogDensity = 0.42,
		},
		EnemyHpMult = 1.15,
		EnemySpeedMult = 1.20,
		GoldMult = 1.40,
	},
	AbyssalFog = {
		Id = "AbyssalFog",
		Name = "Niebla Abismal",
		ShortName = "NIEBLA ABISMAL",
		Description = "Niebla densa cubre la arena. Enemigos +15% dano; trampas recargan 15% mas rapido y +25% oro.",
		AccentColor = Color3.fromRGB(92, 218, 198),
		Lighting = {
			ClockTime = 1.8,
			Brightness = 0.95,
			Ambient = Color3.fromRGB(42, 68, 74),
			OutdoorAmbient = Color3.fromRGB(54, 92, 96),
			FogColor = Color3.fromRGB(36, 78, 86),
			FogDecay = Color3.fromRGB(18, 38, 46),
			FogDensity = 0.62,
		},
		EnemyDamageMult = 1.15,
		TrapCooldownMult = 0.85,
		GoldMult = 1.25,
	},
	LightningStorm = {
		Id = "LightningStorm",
		Name = "Tormenta Electrica",
		ShortName = "TORMENTA ELECTRICA",
		Description = "Lluvia torrencial: todos los enemigos entran MOJADOS (combos de Rayo/Hielo potenciados!).",
		AccentColor = Color3.fromRGB(108, 196, 255),
		Lighting = {
			ClockTime = 22.6,
			Brightness = 1.1,
			Ambient = Color3.fromRGB(44, 62, 92),
			OutdoorAmbient = Color3.fromRGB(68, 96, 140),
			FogColor = Color3.fromRGB(40, 62, 98),
			FogDecay = Color3.fromRGB(22, 32, 54),
			FogDensity = 0.44,
		},
		ApplyWetOnSpawn = true,
		GoldMult = 1.20,
	},
	RiftRain = {
		Id = "RiftRain",
		Name = "Lluvia de Grieta",
		ShortName = "LLUVIA DE GRIETA",
		Description = "Caen Cofres de Grieta extra durante la noche con oro, curacion y frenesi para el equipo!",
		AccentColor = Color3.fromRGB(248, 202, 88),
		Lighting = {
			ClockTime = 23.2,
			Brightness = 1.3,
			Ambient = Color3.fromRGB(76, 58, 98),
			OutdoorAmbient = Color3.fromRGB(110, 86, 136),
			FogColor = Color3.fromRGB(92, 68, 122),
			FogDecay = Color3.fromRGB(44, 30, 62),
			FogDensity = 0.34,
		},
		BonusSupplyChests = 2,
		GoldMult = 1.15,
	},
	WardenNight = {
		Id = "WardenNight",
		Name = "Noche del Alcaide",
		ShortName = "NOCHE DEL ALCAIDE",
		Description = "Brutos de Elite invaden la noche! +50% oro y cofres garantizados al derrotarlos.",
		AccentColor = Color3.fromRGB(198, 112, 255),
		Lighting = {
			ClockTime = 0.0,
			Brightness = 0.9,
			Ambient = Color3.fromRGB(64, 38, 86),
			OutdoorAmbient = Color3.fromRGB(88, 52, 118),
			FogColor = Color3.fromRGB(58, 28, 84),
			FogDecay = Color3.fromRGB(26, 12, 40),
			FogDensity = 0.48,
		},
		ExtraWardenElites = 2,
		GoldMult = 1.50,
	},
} :: { [string]: NightEventDef }

function NightEventsConfig.PickForNight(nightNum: number, lastEventId: string?): NightEventDef?
	if nightNum <= 1 then
		return nil
	end
	if nightNum % 5 == 0 then
		return NightEventsConfig.Items.WardenNight
	end
	local pool = {}
	for _, id in ipairs(NightEventsConfig.Order) do
		if id ~= lastEventId then
			table.insert(pool, id)
		end
	end
	local pickId = pool[math.random(1, #pool)]
	return NightEventsConfig.Items[pickId]
end

return NightEventsConfig
