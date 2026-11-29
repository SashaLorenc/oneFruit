--!strict
-- Joue les sons du combat (liste et réglages dans client/FxConfig.luau).

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local FxConfig = require(script.Parent.Parent.FxConfig)
local Effects = require(script.Parent.Effects)

local Sfx = {}

-- position = nil : son "dans la tête" (pas de spatialisation)
function Sfx.Play(name: string, position: Vector3?)
	local def = FxConfig.Sounds[name]
	if not def or def.Id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = def.Id
	sound.Volume = def.Volume
	sound.PlaybackSpeed = def.Pitch.Min + math.random() * (def.Pitch.Max - def.Pitch.Min)
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 150
	if position then
		local anchor = Effects.Part(Vector3.one * 0.2, Color3.new(), nil)
		anchor.Transparency = 1
		anchor.Position = position
		sound.Parent = anchor
		Debris:AddItem(anchor, 4)
	else
		sound.Parent = SoundService
		Debris:AddItem(sound, 4)
	end
	sound:Play()
end

return Sfx
