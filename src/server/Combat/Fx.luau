--!strict
-- Envoie les effets visuels aux clients. Le serveur dit "ce qui s'est passé",
-- chaque client dessine les effets lui-même (plus fluide).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatFx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFx") :: RemoteEvent

local Fx = {}

function Fx.All(kind: string, data: { [string]: any })
	CombatFx:FireAllClients(kind, data)
end

function Fx.To(player: Player, kind: string, data: { [string]: any })
	CombatFx:FireClient(player, kind, data)
end

return Fx
