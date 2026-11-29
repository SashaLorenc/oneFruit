--!strict
-- Détection des cibles côté serveur. On utilise TOUJOURS la position serveur
-- du personnage, jamais une position envoyée par le client.

local HitQuery = {}

export type Target = {
	Humanoid: Humanoid,
	Model: Model,
	Root: BasePart?,
}

local function collect(parts: { BasePart }, ignore: { Instance }): { Target }
	local seen: { [Humanoid]: boolean } = {}
	local results: { Target } = {}
	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		while model do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				if humanoid.Health > 0 and not seen[humanoid] and not table.find(ignore, model) then
					seen[humanoid] = true
					table.insert(results, {
						Humanoid = humanoid,
						Model = model,
						Root = model:FindFirstChild("HumanoidRootPart") :: BasePart?,
					})
				end
				break
			end
			model = model:FindFirstAncestorOfClass("Model")
		end
	end
	return results
end

local function params(ignore: { Instance }): OverlapParams
	local p = OverlapParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = ignore
	return p
end

-- Boîte orientée (ex : coup d'épée devant le joueur)
function HitQuery.Box(cframe: CFrame, size: Vector3, ignore: { Instance }): { Target }
	return collect(workspace:GetPartBoundsInBox(cframe, size, params(ignore)), ignore)
end

-- Sphère (ex : explosion)
function HitQuery.Radius(position: Vector3, radius: number, ignore: { Instance }): { Target }
	return collect(workspace:GetPartBoundsInRadius(position, radius, params(ignore)), ignore)
end

-- Une seule pièce touchée (ex : projectile) -> cible ou nil
function HitQuery.FromPart(part: BasePart, ignore: { Instance }): Target?
	return collect({ part }, ignore)[1]
end

return HitQuery
