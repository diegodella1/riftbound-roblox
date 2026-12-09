--!strict
-- Riftbound: 26 Internal Achievements with Persistent Progress & One-Time Rewards

local AchievementsConfig = {}

export type AchievementDef = {
	Id: string,
	Name: string,
	Category: string,
	Description: string,
	Target: number,
	CoinReward: number,
	TitleReward: string?,
	BadgeId: number?, -- Only real Roblox Badge IDs if ever configured; nil = internal only
}

AchievementsConfig.Order = {
	"first_victory", "campaign_clear", "all_stars", "hard_victor", "nightmare_victor",
	"kills_100", "kills_1000", "melee_master", "ranged_master", "arcane_master",
	"trap_kills_100", "wall_trap_500", "mega_trigger_20", "trap_architect",
	"combo_ignite_25", "combo_shatter_25", "combo_chain_25", "combo_hazard_15",
	"revive_5", "no_downs_win", "no_barricade_win",
	"endless_20", "endless_40", "endless_60", "endless_100",
	"unlock_all_weapons", "boss_hazard_kill",
}

AchievementsConfig.Items = {
	first_victory = {
		Id = "first_victory", Name = "Primera Grieta Cerrada", Category = "Campana",
		Description = "Completa cualquier mapa de campana con victoria.",
		Target = 1, CoinReward = 120, TitleReward = "Defensor",
	},
	campaign_clear = {
		Id = "campaign_clear", Name = "Guardian de los Cinco Sellos", Category = "Campana",
		Description = "Completa los 5 mapas de la campana y desbloquea el Modo Infinito.",
		Target = 5, CoinReward = 400, TitleReward = "Campeon del Bastion",
	},
	all_stars = {
		Id = "all_stars", Name = "Perfeccion Arquitectonica", Category = "Campana",
		Description = "Consigue las 15 estrellas de la campana.",
		Target = 15, CoinReward = 500, TitleReward = "Estratega Supremo",
	},
	hard_victor = {
		Id = "hard_victor", Name = "Temple de Acero", Category = "Campana",
		Description = "Gana una partida en dificultad Dificil.",
		Target = 1, CoinReward = 180,
	},
	nightmare_victor = {
		Id = "nightmare_victor", Name = "Pesadilla Domada", Category = "Desafios",
		Description = "Gana una partida en dificultad Pesadilla.",
		Target = 1, CoinReward = 350, TitleReward = "Azote de la Grieta",
	},
	kills_100 = {
		Id = "kills_100", Name = "Bautismo de Fuego", Category = "Combate",
		Description = "Elimina 100 enemigos en total.",
		Target = 100, CoinReward = 100,
	},
	kills_1000 = {
		Id = "kills_1000", Name = "Legionario Imparable", Category = "Combate",
		Description = "Elimina 1,000 enemigos en total.",
		Target = 1000, CoinReward = 350, TitleReward = "Segador",
	},
	melee_master = {
		Id = "melee_master", Name = "Filo y Yunque", Category = "Combate",
		Description = "Gana una partida usando armas cuerpo a cuerpo.",
		Target = 1, CoinReward = 140,
	},
	ranged_master = {
		Id = "ranged_master", Name = "Ojo de Halcon", Category = "Combate",
		Description = "Gana una partida usando armas a distancia.",
		Target = 1, CoinReward = 140,
	},
	arcane_master = {
		Id = "arcane_master", Name = "Conducto Arcano", Category = "Combate",
		Description = "Gana una partida usando armas arcanas.",
		Target = 1, CoinReward = 140,
	},
	trap_kills_100 = {
		Id = "trap_kills_100", Name = "Ingeniero Letal", Category = "Trampas",
		Description = "Consigue 100 bajas con tus trampas.",
		Target = 100, CoinReward = 140,
	},
	wall_trap_500 = {
		Id = "wall_trap_500", Name = "Muros que Matan", Category = "Trampas",
		Description = "Consigue 500 bajas con trampas de pared.",
		Target = 500, CoinReward = 320, TitleReward = "Maestro de Muros",
	},
	mega_trigger_20 = {
		Id = "mega_trigger_20", Name = "Embudo Perfecto", Category = "Trampas",
		Description = "Golpea o elimina 6+ enemigos con una sola activacion o explosion de combo.",
		Target = 1, CoinReward = 200,
	},
	trap_architect = {
		Id = "trap_architect", Name = "Coleccionista de Trampas", Category = "Coleccion",
		Description = "Desbloquea al menos 10 trampas distintas.",
		Target = 10, CoinReward = 260,
	},
	combo_ignite_25 = {
		Id = "combo_ignite_25", Name = "Brea en Llamas", Category = "Combinaciones",
		Description = "Activa 25 combos de Brea + Fuego.",
		Target = 25, CoinReward = 180,
	},
	combo_shatter_25 = {
		Id = "combo_shatter_25", Name = "Hielo Quebrado", Category = "Combinaciones",
		Description = "Fractura 25 enemigos congelados con el Martillo.",
		Target = 25, CoinReward = 200,
	},
	combo_chain_25 = {
		Id = "combo_chain_25", Name = "Tormenta Conductora", Category = "Combinaciones",
		Description = "Activa 25 sobrecargas electricas sobre enemigos mojados.",
		Target = 25, CoinReward = 180,
	},
	combo_hazard_15 = {
		Id = "combo_hazard_15", Name = "Vuelo sin Retorno", Category = "Combinaciones",
		Description = "Empuja o lanza 15 enemigos a fosos, lava o trampas letales.",
		Target = 15, CoinReward = 200,
	},
	revive_5 = {
		Id = "revive_5", Name = "Nadie Queda Atras", Category = "Cooperacion",
		Description = "Reanima a companeros caidos 5 veces.",
		Target = 5, CoinReward = 180, TitleReward = "Escudo Fiel",
	},
	no_downs_win = {
		Id = "no_downs_win", Name = "Intocable", Category = "Desafios",
		Description = "Completa una partida sin sufrir ningun derribo.",
		Target = 1, CoinReward = 220,
	},
	no_barricade_win = {
		Id = "no_barricade_win", Name = "A Campo Abierto", Category = "Desafios",
		Description = "Completa una partida sin colocar ninguna Barricada.",
		Target = 1, CoinReward = 240,
	},
	endless_20 = {
		Id = "endless_20", Name = "Infinito: Oleada 20", Category = "Infinito",
		Description = "Alcanza la oleada 20 en Modo Infinito.",
		Target = 20, CoinReward = 250,
	},
	endless_40 = {
		Id = "endless_40", Name = "Infinito: Oleada 40", Category = "Infinito",
		Description = "Alcanza la oleada 40 en Modo Infinito.",
		Target = 40, CoinReward = 400,
	},
	endless_60 = {
		Id = "endless_60", Name = "Infinito: Oleada 60", Category = "Infinito",
		Description = "Alcanza la oleada 60 en Modo Infinito.",
		Target = 60, CoinReward = 600,
	},
	endless_100 = {
		Id = "endless_100", Name = "Leyenda Eterna", Category = "Infinito",
		Description = "Alcanza la oleada 100 en Modo Infinito.",
		Target = 100, CoinReward = 1200, TitleReward = "Eterno",
	},
	unlock_all_weapons = {
		Id = "unlock_all_weapons", Name = "Arsenal Completo", Category = "Coleccion",
		Description = "Desbloquea las 8 armas del juego.",
		Target = 8, CoinReward = 350, TitleReward = "Maestro de Armas",
	},
	boss_hazard_kill = {
		Id = "boss_hazard_kill", Name = "Gravedad Letal", Category = "Desafios",
		Description = "Elimina un Jefe o Bruto con un peligro ambiental (lava o abismo).",
		Target = 1, CoinReward = 300,
	},
}

return AchievementsConfig
