--!strict
-- Charge les modèles 3D envoyés sur Roblox par le pipeline (tools/asset-pipeline)
-- et les prépare pour être tenus en main.
--
-- Les identifiants viennent de ReplicatedStorage.Shared.AssetIds (fichier généré).
-- Chaque modèle est chargé UNE fois au démarrage du serveur, redressé, mis à la
-- bonne taille, puis gardé comme « modèle de base » dans ServerStorage.
-- Clone() renvoie une copie prête à attacher, ou nil si le modèle n'est pas
-- (encore) disponible : dans ce cas le jeu garde le visuel en blocs.

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local AssetIds = require(ReplicatedStorage.Shared.AssetIds)

local ModelLibrary = {}

local templates: { [string]: Model } = {}
local folder = Instance.new("Folder")
folder.Name = "ModelTemplates"
folder.Parent = ServerStorage

-- Boîte englobante alignée sur les axes du monde (min, max)
local function bounds(parts: { BasePart }): (Vector3, Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, part in parts do
		local half = part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local p = part.CFrame:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
					minV = minV:Min(p)
					maxV = maxV:Max(p)
				end
			end
		end
	end
	return minV, maxV
end

-- Transforme le contenu chargé en un modèle avec une poignée « Handle » :
-- la plus grande dimension devient l'axe +Y, et Handle est placé à la prise en main.
-- C'est la même convention que les armes en blocs de WeaponVisuals.
local function prepare(id: string, info: AssetIds.ModelAsset, loaded: Instance): Model?
	local model = Instance.new("Model")
	model.Name = id
	local parts: { BasePart } = {}
	for _, d in loaded:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return nil
	end
	for _, part in parts do
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false -- les attaques ne "touchent" pas les armes
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = true
		part.Parent = model
	end

	-- 1. Redresser : la plus grande dimension devient verticale (+Y)
	model.WorldPivot = CFrame.new()
	local minV, maxV = bounds(parts)
	local size = maxV - minV
	local rotation = CFrame.new()
	if size.X >= size.Y and size.X >= size.Z then
		rotation = CFrame.Angles(0, 0, math.rad(90))
	elseif size.Z >= size.Y then
		rotation = CFrame.Angles(math.rad(-90), 0, 0)
	end
	if info.Flip then
		rotation = CFrame.Angles(0, 0, math.pi) * rotation
	end
	model:PivotTo(rotation)

	-- 2. Mettre à la bonne taille
	local longest = math.max(size.X, size.Y, size.Z)
	if longest > 0 then
		model:ScaleTo(info.Length / longest)
	end

	-- 3. Créer la poignée au point de prise en main
	minV, maxV = bounds(parts)
	local center = (minV + maxV) / 2
	local gripY = minV.Y + (maxV.Y - minV.Y) * info.GripFraction
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = true
	handle.CFrame = CFrame.new(center.X, gripY, center.Z)
	handle.Parent = model
	model.PrimaryPart = handle

	-- Points de la traînée d'arme (lus par les effets côté client) :
	-- base de la lame juste au-dessus de la main, et pointe tout en haut.
	local height = maxV.Y - minV.Y
	local trailStart = Instance.new("Attachment")
	trailStart.Name = "TrailStart"
	trailStart.Position = Vector3.new(0, math.min(height * 0.15, maxV.Y - gripY), 0)
	trailStart.Parent = handle
	local trailEnd = Instance.new("Attachment")
	trailEnd.Name = "TrailEnd"
	trailEnd.Position = Vector3.new(0, maxV.Y - gripY, 0)
	trailEnd.Parent = handle

	for _, part in parts do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = handle
	end
	for _, part in parts do
		part.Anchored = false
	end
	handle.Anchored = false
	return model
end

local function load(id: string, info: AssetIds.ModelAsset)
	local ok, result = pcall(InsertService.LoadAsset, InsertService, info.AssetId)
	if not ok then
		warn(
			`[ModelLibrary] Impossible de charger {id} (asset {info.AssetId}) : {result}. `
				.. "Le modèle doit appartenir au même compte (ou groupe) que le jeu. Visuel en blocs utilisé."
		)
		return
	end
	-- Sécurité : on ne garde que du visuel (aucun script venant d'un fichier)
	for _, d in result:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("PackageLink") then
			d:Destroy()
		end
	end
	local model = prepare(id, info, result)
	result:Destroy()
	if not model then
		warn(`[ModelLibrary] {id} : aucune pièce 3D trouvée dans l'asset {info.AssetId}`)
		return
	end
	model.Parent = folder
	templates[id] = model
	print(`[ModelLibrary] {id} chargé (asset {info.AssetId})`)
end

-- Copie prête à l'emploi (PrimaryPart = Handle, pièces soudées), ou nil
function ModelLibrary.Clone(id: string): Model?
	local template = templates[id]
	return if template then template:Clone() else nil
end

function ModelLibrary.IsLoaded(id: string): boolean
	return templates[id] ~= nil
end

-- Chargement en arrière-plan dès le démarrage du serveur
for id, info in AssetIds do
	task.spawn(load, id, info)
end

return ModelLibrary
