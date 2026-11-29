--!strict
-- Effets visuels du combat (purement cosmétiques, aucun impact sur les dégâts).
-- Prototype : formes simples en Neon. Plus tard : animations, particules, sons.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientState = require(script.Parent.ClientState)

local CombatFx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFx") :: RemoteEvent
local player = Players.LocalPlayer

local SKILL_COLORS: { [string]: Color3 } = {
	EmberBall = Color3.fromRGB(255, 120, 30),
	EmberBurst = Color3.fromRGB(255, 80, 20),
	CutlassDash = Color3.fromRGB(180, 220, 255),
}

local fxFolder = Instance.new("Folder")
fxFolder.Name = "ClientFx"

local projectiles: { [number]: BasePart } = {}

local function fxPart(size: Vector3, color: Color3, shape: Enum.PartType?): Part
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
	part.Parent = fxFolder
	return part
end

local function fadeAndDestroy(part: BasePart, duration: number, goal: { [string]: any }?)
	local props: { [string]: any } = goal or {}
	props.Transparency = 1
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
	Debris:AddItem(part, duration + 0.05)
end

local function damageNumber(position: Vector3, amount: number, crit: boolean?)
	local anchor = fxPart(Vector3.one * 0.1, Color3.new(1, 1, 1))
	anchor.Transparency = 1
	anchor.Position = position + Vector3.new(math.random(-10, 10) / 10, 3, math.random(-10, 10) / 10)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(100, 40)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = if crit then `{amount}!` else tostring(amount)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	-- Coup critique : chiffre orange et plus gros
	label.TextColor3 = if crit then Color3.fromRGB(255, 120, 40) else Color3.fromRGB(255, 230, 90)
	if crit then
		gui.Size = UDim2.fromOffset(140, 56)
	end
	label.TextStrokeTransparency = 0
	label.Parent = gui

	TweenService:Create(anchor, TweenInfo.new(0.6), { Position = anchor.Position + Vector3.new(0, 2.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.7)
end

local function flash(model: Instance)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.4
	highlight.OutlineTransparency = 1
	highlight.Parent = model
	Debris:AddItem(highlight, 0.1)
end

local handlers: { [string]: (data: any) -> () } = {}

handlers.Swing = function(data)
	local character = data.Character :: Model?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local isSword = data.Weapon == "Cutlass"
	local range = tonumber(data.Range) or 5
	local color = if isSword then Color3.fromRGB(220, 235, 255) else Color3.fromRGB(255, 255, 255)
	local arc = fxPart(Vector3.new(if isSword then range else 2, 0.15, 0.6), color)
	-- Alterne le sens du coup selon le numéro dans le combo
	local tilt = if (data.Index or 1) % 2 == 0 then 25 else -25
	arc.CFrame = root.CFrame * CFrame.new(0, 0.5, -range * 0.6) * CFrame.Angles(0, 0, math.rad(tilt))
	arc.Transparency = 0.3
	fadeAndDestroy(arc, 0.15)
end

handlers.Hit = function(data)
	if typeof(data.Position) == "Vector3" then
		damageNumber(data.Position, tonumber(data.Amount) or 0, data.Crit == true)
		local spark = fxPart(Vector3.one * 1.2, Color3.fromRGB(255, 240, 200), Enum.PartType.Ball)
		spark.Position = data.Position
		fadeAndDestroy(spark, 0.15, { Size = Vector3.one * 3 })
	end
	if typeof(data.Target) == "Instance" then
		flash(data.Target)
	end
end

handlers.Cast = function(data)
	local character = data.Character :: Model?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local ring = fxPart(Vector3.new(0.2, 5, 5), SKILL_COLORS[data.SkillId] or Color3.new(1, 1, 1), Enum.PartType.Cylinder)
	ring.CFrame = root.CFrame * CFrame.new(0, -2.8, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.5
	fadeAndDestroy(ring, 0.3, { Size = Vector3.new(0.2, 8, 8) })
end

handlers.Projectile = function(data)
	local color = SKILL_COLORS[data.SkillId] or Color3.new(1, 1, 1)
	local radius = tonumber(data.Radius) or 2
	local ball = fxPart(Vector3.one * radius * 2, color, Enum.PartType.Ball)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Parent = ball
	local origin: Vector3 = data.Origin
	local direction: Vector3 = data.Direction
	local speed = tonumber(data.Speed) or 80
	local range = tonumber(data.Range) or 100
	local started = os.clock()
	ball.Position = origin
	projectiles[data.Id] = ball

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not ball.Parent then
			connection:Disconnect()
			return
		end
		local distance = math.min((os.clock() - started) * speed, range)
		ball.Position = origin + direction * distance
	end)
	Debris:AddItem(ball, range / speed + 1)
end

handlers.ProjectileEnd = function(data)
	local ball = projectiles[data.Id]
	projectiles[data.Id] = nil
	if ball then
		ball:Destroy()
	end
	local boom = fxPart(Vector3.one * 3, SKILL_COLORS[data.SkillId] or Color3.new(1, 1, 1), Enum.PartType.Ball)
	boom.Position = data.Position
	fadeAndDestroy(boom, 0.3, { Size = Vector3.one * 9 })
end

handlers.Burst = function(data)
	local radius = tonumber(data.Radius) or 10
	local sphere = fxPart(Vector3.one * 2, SKILL_COLORS[data.SkillId] or Color3.new(1, 1, 1), Enum.PartType.Ball)
	sphere.Position = data.Position
	sphere.Transparency = 0.3
	fadeAndDestroy(sphere, 0.35, { Size = Vector3.one * radius * 2 })
end

handlers.Dash = function(data)
	local from: Vector3, to: Vector3 = data.From, data.To
	local length = (to - from).Magnitude
	local trail = fxPart(Vector3.new(0.4, 0.4, length), SKILL_COLORS[data.SkillId] or Color3.new(1, 1, 1))
	trail.CFrame = CFrame.lookAt((from + to) / 2, to)
	trail.Transparency = 0.2
	fadeAndDestroy(trail, 0.25, { Size = Vector3.new(0.05, 0.05, length) })
end

-- Recul demandé par le serveur : on l'applique à notre propre personnage.
-- On ne bloque PAS les contrôles : tu peux attaquer pendant le recul.
handlers.Knockback = function(data)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and typeof(data.Velocity) == "Vector3" then
		root.AssemblyLinearVelocity = data.Velocity
	end
end

handlers.Cooldown = function(data)
	if typeof(data.SkillId) == "string" then
		ClientState.SetCooldown(data.SkillId, tonumber(data.Duration) or 0)
	end
end

local FxController = {}

function FxController.Start()
	fxFolder.Parent = workspace
	CombatFx.OnClientEvent:Connect(function(kind: any, data: any)
		if typeof(kind) ~= "string" or typeof(data) ~= "table" then
			return
		end
		local handler = handlers[kind]
		if handler then
			handler(data)
		end
	end)
end

return FxController
