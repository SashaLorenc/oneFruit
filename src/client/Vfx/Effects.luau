--!strict
-- Briques d'effets visuels réutilisables : formes lumineuses, particules,
-- ondes de choc, lumières, images rémanentes. Uniquement côté client.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

-- Textures fournies avec Roblox (toujours disponibles, rien à publier)
local TEXTURES = {
	Spark = "rbxasset://textures/particles/sparkles_main.dds",
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Embers = "rbxasset://textures/particles/fire_sparks_main.dds",
}

export type ParticlePreset = {
	Texture: string,
	Lifetime: NumberRange,
	Speed: NumberRange,
	Size: NumberSequence,
	Transparency: NumberSequence?,
	LightEmission: number?,
	Drag: number?,
	Acceleration: Vector3?,
	Spread: number?, -- angle de dispersion (180 = toutes directions)
	RotSpeed: NumberRange?,
}

local Effects = {}

local folder = Instance.new("Folder")
folder.Name = "ClientFx"

Effects.Textures = TEXTURES

function Effects.Start()
	folder.Parent = workspace
end

function Effects.Part(size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	if shape then
		part.Shape = shape
	end
	part.Parent = folder
	return part
end

function Effects.Fade(part: BasePart, duration: number, goal: { [string]: any }?, style: Enum.EasingStyle?)
	local props: { [string]: any } = goal or {}
	props.Transparency = 1
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(part, info, props):Play()
	Debris:AddItem(part, duration + 0.05)
end

-- Préréglages de particules
Effects.Presets = {
	HitSpark = {
		Texture = TEXTURES.Spark,
		Lifetime = NumberRange.new(0.15, 0.3),
		Speed = NumberRange.new(25, 45),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
		LightEmission = 1,
		Drag = 8,
		Spread = 180,
	},
	Fire = {
		Texture = TEXTURES.Fire,
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(10, 30),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 0.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		LightEmission = 1,
		Drag = 4,
		Acceleration = Vector3.new(0, 12, 0),
		Spread = 180,
		RotSpeed = NumberRange.new(-180, 180),
	},
	Embers = {
		Texture = TEXTURES.Embers,
		Lifetime = NumberRange.new(0.5, 1),
		Speed = NumberRange.new(15, 40),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }),
		LightEmission = 1,
		Drag = 3,
		Acceleration = Vector3.new(0, -20, 0),
		Spread = 180,
	},
	Smoke = {
		Texture = TEXTURES.Smoke,
		Lifetime = NumberRange.new(0.6, 1.1),
		Speed = NumberRange.new(4, 12),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		Drag = 2,
		Acceleration = Vector3.new(0, 4, 0),
		Spread = 180,
		RotSpeed = NumberRange.new(-60, 60),
	},
	Dust = {
		Texture = TEXTURES.Smoke,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(10, 20),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		Drag = 5,
		Spread = 180,
	},
} :: { [string]: ParticlePreset }

-- Émet une rafale de particules à une position
function Effects.Emit(position: Vector3, preset: ParticlePreset, count: number, color: Color3?, scale: number?)
	local s = scale or 1
	local anchor = Effects.Part(Vector3.one * 0.2, Color3.new(), nil)
	anchor.Transparency = 1
	anchor.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = preset.Texture
	emitter.Rate = 0
	emitter.Lifetime = preset.Lifetime
	emitter.Speed = NumberRange.new(preset.Speed.Min * s, preset.Speed.Max * s)
	local sizePoints = {}
	for _, kp in preset.Size.Keypoints do
		table.insert(sizePoints, NumberSequenceKeypoint.new(kp.Time, kp.Value * s))
	end
	emitter.Size = NumberSequence.new(sizePoints)
	if preset.Transparency then
		emitter.Transparency = preset.Transparency
	end
	emitter.LightEmission = preset.LightEmission or 0
	emitter.Drag = preset.Drag or 0
	emitter.Acceleration = preset.Acceleration or Vector3.zero
	local spread = preset.Spread or 180
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.RotSpeed = preset.RotSpeed or NumberRange.new(0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Color = ColorSequence.new(color or Color3.new(1, 1, 1))
	emitter.Parent = anchor
	emitter:Emit(count)
	Debris:AddItem(anchor, preset.Lifetime.Max + 0.2)
end

-- Anneau plat qui s'agrandit (onde de choc au sol ou dans l'air)
function Effects.Shockwave(cframe: CFrame, fromDiameter: number, toDiameter: number, color: Color3, duration: number, thickness: number?)
	local t = thickness or 0.3
	local ring = Effects.Part(Vector3.new(t, fromDiameter, fromDiameter), color, Enum.PartType.Cylinder)
	-- Le cylindre Roblox est couché sur l'axe X : on le met à plat
	ring.CFrame = cframe * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.2
	Effects.Fade(ring, duration, { Size = Vector3.new(t * 0.3, toDiameter, toDiameter) })
end

function Effects.Sphere(position: Vector3, fromDiameter: number, toDiameter: number, color: Color3, duration: number, transparency: number?)
	local ball = Effects.Part(Vector3.one * fromDiameter, color, Enum.PartType.Ball)
	ball.Position = position
	ball.Transparency = transparency or 0.2
	Effects.Fade(ball, duration, { Size = Vector3.one * toDiameter })
end

-- Éclair de lumière bref (éclaire le décor autour de l'impact)
function Effects.Light(position: Vector3, color: Color3, range: number, duration: number, brightness: number?)
	local anchor = Effects.Part(Vector3.one * 0.2, color, nil)
	anchor.Transparency = 1
	anchor.Position = position
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 4
	light.Shadows = false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(duration), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, duration + 0.05)
end

-- Entaille lumineuse en travers de la cible (style manga)
function Effects.SlashMark(position: Vector3, color: Color3, length: number, angle: number?)
	local camera = workspace.CurrentCamera
	local facing = if camera then CFrame.lookAt(position, camera.CFrame.Position) else CFrame.new(position)
	local roll = angle or math.random(-60, 60)
	local blade = Effects.Part(Vector3.new(length, 0.25, 0.05), color, nil)
	blade.CFrame = facing * CFrame.Angles(0, 0, math.rad(roll))
	blade.Transparency = 0
	Effects.Fade(blade, 0.18, { Size = Vector3.new(length * 1.4, 0.02, 0.02) }, Enum.EasingStyle.Quart)
	local glow = Effects.Part(Vector3.new(length * 0.6, 0.8, 0.05), color, nil)
	glow.CFrame = blade.CFrame
	glow.Transparency = 0.6
	Effects.Fade(glow, 0.12, { Size = Vector3.new(length, 0.05, 0.05) })
end

-- Traits de vitesse le long d'un trajet
function Effects.SpeedLines(from: Vector3, to: Vector3, color: Color3, count: number)
	local length = (to - from).Magnitude
	if length < 1 then
		return
	end
	local base = CFrame.lookAt((from + to) / 2, to)
	for _ = 1, count do
		local offset = Vector3.new(math.random(-25, 25) / 10, math.random(-5, 35) / 10 - 1, 0)
		local line = Effects.Part(Vector3.new(0.12, 0.12, length * (math.random(50, 100) / 100)), color, nil)
		line.CFrame = base * CFrame.new(offset)
		line.Transparency = 0.25
		Effects.Fade(line, 0.25 + math.random() * 0.15, { Size = Vector3.new(0.02, 0.02, line.Size.Z * 1.2) })
	end
end

-- Images rémanentes (silhouettes du personnage le long d'une ruée)
function Effects.Afterimages(character: Model, from: Vector3, to: Vector3, color: Color3, count: number)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	-- Pose actuelle des membres, relative au centre du personnage
	local pieces: { { Part: BasePart, Offset: CFrame } } = {}
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and d ~= root and d.Transparency < 0.9 then
			table.insert(pieces, { Part = d, Offset = root.CFrame:ToObjectSpace(d.CFrame) })
		end
	end
	local look = to - from
	local flat = Vector3.new(look.X, 0, look.Z)
	local rotation = if flat.Magnitude > 0.1 then CFrame.lookAt(Vector3.zero, flat).Rotation else root.CFrame.Rotation
	for i = 1, count do
		local alpha = (i - 0.5) / count
		local center = CFrame.new(from:Lerp(to, alpha)) * rotation
		for _, piece in pieces do
			local ok, ghost = pcall(function()
				return piece.Part:Clone()
			end)
			if ok and ghost then
				ghost:ClearAllChildren()
				ghost.Anchored = true
				ghost.CanCollide = false
				ghost.CanQuery = false
				ghost.CanTouch = false
				ghost.CastShadow = false
				ghost.Material = Enum.Material.Neon
				ghost.Color = color
				ghost.Transparency = 0.35 + 0.4 * (1 - alpha)
				if ghost:IsA("MeshPart") then
					ghost.TextureID = ""
				end
				ghost.CFrame = center * piece.Offset
				ghost.Parent = folder
				Effects.Fade(ghost, 0.2 + 0.25 * alpha)
			end
		end
	end
end

return Effects
