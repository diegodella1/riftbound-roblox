--!strict
-- Riftbound: Centralized Game Configuration

local GameConfig = {}

GameConfig.GAME_NAME = "RIFTBOUND"
GameConfig.SCHEMA_VERSION = 1
GameConfig.MAX_PLAYERS = 4
GameConfig.MAX_EQUIPPED_WEAPONS = 2
GameConfig.MAX_EQUIPPED_TRAPS = 5

GameConfig.STATES = {
	Lobby = "Lobby",
	Loading = "Loading",
	Preparation = "Preparation",
	WaveActive = "WaveActive",
	Intermission = "Intermission",
	ExtractVote = "ExtractVote",
	Victory = "Victory",
	Defeat = "Defeat",
	Results = "Results",
	Returning = "Returning",
}

GameConfig.TIMINGS = {
	InitialPrepSeconds = 45,
	IntermissionSeconds = 18,
	ExtractVoteSeconds = 15,
	ResultsSeconds = 12,
	AllReadyCountdown = 3,
	DownedBleedoutSeconds = 22,
	ReviveDurationSeconds = 3.0,
	ReviveRange = 10,
	SoloSecondWindCooldown = 60,
	SoloSecondWindDelay = 3.0,
	AssistWindowSeconds = 6.0,
	CorpseLifetimeSeconds = 3.0,
	StuckCheckInterval = 2.0,
	StuckMaxTime = 8.0,
}

GameConfig.ECONOMY = {
	StartingGoldByDifficulty = {
		Normal = 800,
		Hard = 700,
		Nightmare = 600,
	},
	KillerShare = 0.5,
	TeamShare = 0.5,
	AssistSplitOfKillerShare = 0.35,
	SellRefundBetweenWaves = 1.0,
	SellRefundDuringWave = 0.6,
	WaveClearBaseGold = 180,
	WaveClearPerWaveGold = 35,
	DefeatPartialCoinMinWave = 3,
	DefeatPartialCoinRatio = 0.35,
}

GameConfig.DIFFICULTIES = {
	Normal = {
		Id = "Normal",
		Name = "Normal",
		HpMult = 1.0,
		DamageMult = 1.0,
		SpeedMult = 1.0,
		CountMult = 1.0,
		CoinMult = 1.0,
		CoreHp = 20,
	},
	Hard = {
		Id = "Hard",
		Name = "Dificil",
		HpMult = 1.35,
		DamageMult = 1.3,
		SpeedMult = 1.08,
		CountMult = 1.15,
		CoinMult = 1.45,
		CoreHp = 18,
	},
	Nightmare = {
		Id = "Nightmare",
		Name = "Pesadilla",
		HpMult = 1.8,
		DamageMult = 1.65,
		SpeedMult = 1.15,
		CountMult = 1.3,
		CoinMult = 2.0,
		CoreHp = 15,
	},
}

GameConfig.PLAYER_SCALING = {
	[1] = { HpMult = 1.0, CountMult = 1.0, GoldMult = 1.0 },
	[2] = { HpMult = 1.25, CountMult = 1.25, GoldMult = 1.05 },
	[3] = { HpMult = 1.5, CountMult = 1.5, GoldMult = 1.1 },
	[4] = { HpMult = 1.8, CountMult = 1.75, GoldMult = 1.15 },
}

GameConfig.PLAYER = {
	MaxHealth = 120,
	WalkSpeed = 18,
	SprintSpeed = 24,
	JumpPower = 50,
	DashDistance = 16,
	DashCooldown = 3.2,
	DashInvulnerable = false,
	BuildMaxDistance = 42,
	GridSize = 6,
}

GameConfig.ENDLESS = {
	MaxNights = 99,
	MaxSimultaneousEnemies = 38,
	BossEveryNWaves = 10,
	ExtractEveryNWaves = 5,
	BaseThreatBudget = 16,
	ThreatPerWave = 5.5,
	HpScalePerWave = 0.08,
	SpeedScalePerWave = 0.008,
	MaxSpeedScale = 1.45,
	MilestoneCoinsPer5Waves = 120,
}

GameConfig.CORE_REFUGE = {
	Radius = 18,
	HealPerSecond = 8,
}

GameConfig.COLLISION_GROUPS = {
	Players = "RiftPlayers",
	Enemies = "RiftEnemies",
	Projectiles = "RiftProjectiles",
	Traps = "RiftTraps",
}

GameConfig.STAR_THRESHOLDS = {
	ThreeStars = 0.90,
	TwoStars = 0.55,
	OneStar = 0.01,
}

GameConfig.DEFAULT_SETTINGS = {
	ReduceMotion = false,
	CameraShake = true,
	VFXQuality = "High",
	MusicVolume = 0.45,
	SFXVolume = 0.75,
}

return GameConfig
