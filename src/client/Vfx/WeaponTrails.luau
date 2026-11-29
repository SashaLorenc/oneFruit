--!strict
-- Traînées lumineuses derrière la lame (ou les poings) pendant un coup.
--
-- Pour un futur modèle 3D d'arme : ajoute deux Attachments nommés "TrailStart"
-- (base de la lame) et "TrailEnd" (pointe) dans le modèle. Sinon, on utilise la
-- pièce "Blade" (ou la plus longue pièce du modèle).

local WEAPON_MODEL_NAME = "EquippedWeaponVisual" -- voir server/Equipment/WeaponVisuals

type TrailSet = { Trails: { Trail }, Source: Instance }

local cache: { [Model]: TrailSet } = setmetatable({}, { __mode = "k" }) :: any
local disableTokens: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local WeaponTrails = {}

local function makeTrail(a0: Attachment, a1: Attachment, color: Color3, lifetime: number): Trail
	local trail = Instance.new("Trail")
	trail.Name = "CombatTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Lifetime = lifetime
	trail.MinLength = 0.02
	trail.FaceCamera = false
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.3),
	})
	trail.Enabled = false
	trail.Parent = a0.Parent
	return trail
end

local function attachment(parent: BasePart, name: string, position: Vector3): Attachment
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Attachment") then
		return existing
	end
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position
	a.Parent = parent
	return a
end

local function longestPart(model: Model): BasePart?
	local named = model:FindFirstChild("Blade", true)
	if named and named:IsA("BasePart") then
		return named
	end
	local best: BasePart? = nil
	local bestSize = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local s = math.max(d.Size.X, d.Size.Y, d.Size.Z)
			if s > bestSize then
				best, bestSize = d, s
			end
		end
	end
	return best
end

local function buildWeaponTrails(weapon: Model, color: Color3): { Trail }
	local startA = weapon:FindFirstChild("TrailStart", true)
	local endA = weapon:FindFirstChild("TrailEnd", true)
	if startA and endA and startA:IsA("Attachment") and endA:IsA("Attachment") then
		return { makeTrail(startA, endA, color, 0.16) }
	end
	local blade = longestPart(weapon)
	if not blade then
		return {}
	end
	-- Axe le plus long de la pièce = direction de la lame
	local size = blade.Size
	local axis = if size.Y >= size.X and size.Y >= size.Z
		then Vector3.yAxis * size.Y
		elseif size.X >= size.Z then Vector3.xAxis * size.X
		else Vector3.zAxis * size.Z
	local a0 = attachment(blade, "TrailStart", -axis * 0.4)
	local a1 = attachment(blade, "TrailEnd", axis * 0.5)
	return { makeTrail(a0, a1, color, 0.16) }
end

local function buildHandTrails(character: Model, color: Color3): { Trail }
	local trails = {}
	for _, name in { "RightHand", "LeftHand", "Right Arm", "Left Arm" } do
		local hand = character:FindFirstChild(name)
		if hand and hand:IsA("BasePart") then
			local y = if name == "Right Arm" or name == "Left Arm" then -0.9 else -0.1
			local a0 = attachment(hand, "FistTrailA", Vector3.new(0, y + 0.35, 0))
			local a1 = attachment(hand, "FistTrailB", Vector3.new(0, y - 0.35, 0))
			table.insert(trails, makeTrail(a0, a1, color, 0.1))
		end
	end
	return trails
end

local function getTrails(character: Model, color: Color3): { Trail }
	local weapon = character:FindFirstChild(WEAPON_MODEL_NAME)
	local source: Instance = if weapon and weapon:IsA("Model") then weapon else character
	local set = cache[character]
	if set and set.Source == source and set.Source.Parent ~= nil then
		local valid = #set.Trails > 0
		for _, trail in set.Trails do
			if trail.Parent == nil then
				valid = false
			end
		end
		if valid then
			return set.Trails
		end
	end
	if set then
		for _, trail in set.Trails do
			trail:Destroy()
		end
	end
	local trails = if source:IsA("Model") and source ~= character
		then buildWeaponTrails(source, color)
		else buildHandTrails(character, color)
	cache[character] = { Trails = trails, Source = source }
	return trails
end

-- Allume les traînées pendant `duration` secondes
function WeaponTrails.Flash(character: Model, color: Color3, duration: number)
	local trails = getTrails(character, color)
	if #trails == 0 then
		return
	end
	local token = (disableTokens[character] or 0) + 1
	disableTokens[character] = token
	for _, trail in trails do
		trail.Color = ColorSequence.new(color)
		trail.Enabled = true
	end
	task.delay(duration, function()
		if disableTokens[character] == token then
			for _, trail in trails do
				trail.Enabled = false
			end
		end
	end)
end

return WeaponTrails
