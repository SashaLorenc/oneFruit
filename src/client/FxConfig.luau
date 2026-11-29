--!strict
-- Réglages des effets visuels et sonores. Tout est cosmétique : rien ici ne
-- change les dégâts ni les hitbox (c'est le serveur qui décide).

export type SoundDef = {
	Id: string, -- "rbxassetid://123456" ou "rbxasset://sounds/..." ; "" = pas de son
	Volume: number,
	Pitch: NumberRange, -- hauteur choisie au hasard dans cette plage (évite la répétition)
}

local function sound(id: string, volume: number, minPitch: number, maxPitch: number): SoundDef
	return { Id = id, Volume = volume, Pitch = NumberRange.new(minPitch, maxPitch) }
end

return {
	-- Couleurs par arme / compétence
	Colors = {
		Fists = Color3.fromRGB(255, 255, 255),
		Cutlass = Color3.fromRGB(200, 230, 255),
		CutlassDash = Color3.fromRGB(150, 210, 255),
		EmberBall = Color3.fromRGB(255, 120, 30),
		EmberBurst = Color3.fromRGB(255, 80, 20),
	} :: { [string]: Color3 },

	-- Tremblement d'écran (0 = désactivé, 1 = normal)
	ShakeStrength = 1,

	-- "Hit stop" : l'animation se fige un instant à l'impact (secondes)
	HitStop = 0.05,
	HitStopHeavy = 0.1,

	-- Compteur de combo à l'écran : temps avant qu'il retombe à 0
	ComboTimeout = 1.6,

	-- Chiffres de dégâts : au-delà de ce montant, le chiffre est plus gros et rouge
	BigHitThreshold = 15,

	-- SONS
	-- Les sons "rbxasset://" sont fournis avec Roblox : ils marchent toujours,
	-- mais il y en a peu. Pour de meilleurs sons : Toolbox (Boîte à outils) de Studio
	-- -> onglet Audio -> cherche "sword swing", "punch", "fire"... -> clic droit sur
	-- le son -> "Copy Asset ID", puis colle-le ici sous la forme "rbxassetid://NUMÉRO".
	-- Les sons publiés par le compte "Roblox" sont utilisables par tout le monde.
	Sounds = {
		SwingFist = sound("rbxasset://sounds/action_swim.mp3", 0.35, 1.9, 2.3),
		SwingSword = sound("rbxasset://sounds/action_swim.mp3", 0.5, 1.5, 1.8),
		HitFist = sound("rbxasset://sounds/action_jump_land.mp3", 0.9, 1.1, 1.35),
		HitSword = sound("rbxasset://sounds/action_jump_land.mp3", 0.9, 1.6, 1.9),
		HitHeavy = sound("rbxasset://sounds/impact_explosion_03.mp3", 0.45, 1.6, 1.8),
		Dash = sound("rbxasset://sounds/action_swim.mp3", 0.8, 0.9, 1.0),
		FireCast = sound("rbxasset://sounds/action_swim.mp3", 0.5, 0.6, 0.7),
		FireExplosion = sound("rbxasset://sounds/impact_explosion_03.mp3", 0.8, 0.95, 1.1),
		Eruption = sound("rbxasset://sounds/impact_explosion_03.mp3", 1, 0.7, 0.8),
	} :: { [string]: SoundDef },
}
