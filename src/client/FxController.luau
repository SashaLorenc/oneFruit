--!strict
-- Chef d'orchestre des effets du combat : animations, particules, traînées,
-- sons, tremblement d'écran, chiffres de dégâts.
--
-- TOUT est cosmétique : le serveur a déjà décidé des dégâts. Ici on ne fait que
-- montrer ce qui s'est passé. Pour TON personnage, l'animation part dès que tu
-- appuies (sans attendre le serveur), pour que le jeu paraisse instantané.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Items = require(ReplicatedStorage.Shared.Items)
local ClientState = require(script.Parent.ClientState)
local FxConfig = require(script.Parent.FxConfig)
local InputController = require(script.Parent.InputController)
local AnimLibrary = require(script.Parent.Anim.AnimLibrary)
local PoseAnimator = require(script.Parent.Anim.PoseAnimator)
local CameraShake = require(script.Parent.Vfx.CameraShake)
local ComboCounter = require(script.Parent.Vfx.ComboCounter)
local DamageNumbers = require(script.Parent.Vfx.DamageNumbers)
local Effects = require(script.Parent.Vfx.Effects)
local Sfx = require(script.Parent.Vfx.Sfx)
local WeaponTrails = require(script.Parent.Vfx.WeaponTrails)

local CombatFx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFx") :: RemoteEvent
local player = Players.LocalPlayer

local WHITE = Color3.new(1, 1, 1)

local projectiles: { [number]: BasePart } = {}

---------------------------------------------------------------------------
-- Petits utilitaires
---------------------------------------------------------------------------
local function rootOf(model: any): BasePart?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	return model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function isMine(model: any): boolean
	return model ~= nil and model == player.Character
end

local function colorOf(id: string?): Color3
	return if id then FxConfig.Colors[id] or WHITE else WHITE
end

-- Cherche l'objet (arme ou fruit) qui possède cet Id d'arme ou de compétence
local function ownerOf(sourceId: string?): Items.Item?
	if not sourceId then
		return nil
	end
	local direct = Items.Get(sourceId)
	if direct then
		return direct
	end
	for _, item in Items.ById do
		if Items.FindSkill(item, sourceId) then
			return item
		end
	end
	return nil
end

type HitStyle = "Fist" | "Sword" | "Fire"

local function hitStyle(sourceId: string?): HitStyle
	local item = ownerOf(sourceId)
	if item and item.Kind == "Fruit" then
		return "Fire"
	elseif item and item.Visual then
		return "Sword"
	end
	return "Fist"
end

local function flash(model: Instance, color: Color3)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = color
	highlight.FillTransparency = 0
	highlight.OutlineColor = color
	highlight.OutlineTransparency = 0.3
	highlight.Parent = model
	TweenService:Create(highlight, TweenInfo.new(0.14), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(highlight, 0.16)
end

---------------------------------------------------------------------------
-- Attaques (jouées par les deux chemins : prédiction locale et serveur)
---------------------------------------------------------------------------
local function playSwing(character: Model, weaponId: string, index: number)
	PoseAnimator.Play(character, AnimLibrary.ForCombo(weaponId, index))
	local item = Items.Get(weaponId)
	local isSword = item ~= nil and item.Visual ~= nil
	local comboLength = if item and item.Combo then #item.Combo else 1
	local finisher = index >= comboLength
	local color = colorOf(weaponId)
	task.delay(0.03, WeaponTrails.Flash, character, color, if finisher then 0.22 else 0.15)
	local root = rootOf(character)
	Sfx.Play(if isSword then "SwingSword" else "SwingFist", root and root.Position)
end

local function playCast(character: Model, skillId: string)
	local anim = AnimLibrary.Skill[skillId]
	if anim then
		PoseAnimator.Play(character, anim)
	end
	local root = rootOf(character)
	if not root then
		return
	end
	local item = ownerOf(skillId)
	local color = colorOf(skillId)
	if item and item.Kind == "Fruit" then
		-- Le fruit "se charge" : flammes autour des mains / au sol
		Effects.Emit(root.Position, Effects.Presets.Fire, 10, color, 0.6)
		Effects.Shockwave(root.CFrame * CFrame.new(0, -2.8, 0), 3, 9, color, 0.3)
		Sfx.Play("FireCast", root.Position)
	else
		Effects.Shockwave(root.CFrame * CFrame.new(0, -2.8, 0), 2, 7, color, 0.25)
		task.delay(0.05, WeaponTrails.Flash, character, color, 0.35)
	end
end

InputController.LocalAction:Connect(function(action: string, a: any, b: any)
	local character = player.Character
	if not character then
		return
	end
	if action == "M1" and typeof(a) == "string" and typeof(b) == "number" then
		playSwing(character, a, b)
	elseif action == "Skill" and typeof(a) == "string" then
		playCast(character, a)
	end
end)

---------------------------------------------------------------------------
-- Messages du serveur
---------------------------------------------------------------------------
local handlers: { [string]: (data: any) -> () } = {}

handlers.Swing = function(data)
	-- Ton propre coup a déjà été animé au moment du clic
	if isMine(data.Character) or not rootOf(data.Character) then
		return
	end
	playSwing(data.Character, tostring(data.Weapon), tonumber(data.Index) or 1)
end

handlers.Cast = function(data)
	if isMine(data.Character) or not rootOf(data.Character) or typeof(data.SkillId) ~= "string" then
		return
	end
	playCast(data.Character, data.SkillId)
end

handlers.Hit = function(data)
	local position: Vector3? = if typeof(data.Position) == "Vector3" then data.Position else nil
	local target = if typeof(data.Target) == "Instance" and data.Target:IsA("Model") then data.Target :: Model else nil
	local attacker = if typeof(data.Attacker) == "Instance" and data.Attacker:IsA("Model")
		then data.Attacker :: Model
		else nil
	local amount = tonumber(data.Amount) or 0
	local heavy = data.Heavy == true
	local style = hitStyle(if typeof(data.Source) == "string" then data.Source else nil)
	local color = colorOf(if typeof(data.Source) == "string" then data.Source else nil)

	if target then
		flash(target, if style == "Fire" then Color3.fromRGB(255, 160, 80) else WHITE)
		-- Réaction visuelle. Priorité basse : si la cible attaque, son attaque
		-- continue (règle du jeu : être touché n'annule jamais une attaque).
		PoseAnimator.Play(target, if heavy then AnimLibrary.FlinchHeavy else AnimLibrary.Flinch)
	end

	-- Hit stop : les deux combattants se figent une fraction de seconde
	local stop = if heavy then FxConfig.HitStopHeavy else FxConfig.HitStop
	if attacker then
		PoseAnimator.Freeze(attacker, stop)
	end
	if target then
		PoseAnimator.Freeze(target, stop)
	end

	if position then
		local targetRoot = rootOf(target)
		if targetRoot then
			DamageNumbers.Show(targetRoot, amount, { Heavy = heavy, OnMe = isMine(target) })
		end

		local attackerRoot = rootOf(attacker)
		local hitDir = if attackerRoot then (position - attackerRoot.Position) else Vector3.zAxis
		local flatDir = Vector3.new(hitDir.X, 0, hitDir.Z)
		local facing = if flatDir.Magnitude > 0.1 then CFrame.lookAt(position, position + flatDir) else CFrame.new(position)

		if style == "Sword" then
			Effects.SlashMark(position, color, if heavy then 9 else 6)
			Effects.Emit(position, Effects.Presets.HitSpark, if heavy then 18 else 10, color)
			Sfx.Play("HitSword", position)
		elseif style == "Fire" then
			Effects.Emit(position, Effects.Presets.Fire, 8, color, 0.7)
			Effects.Emit(position, Effects.Presets.Embers, 10, color)
		else
			Effects.Sphere(position, 1, if heavy then 5 else 3.2, WHITE, 0.12, 0.1)
			Effects.Emit(position, Effects.Presets.HitSpark, if heavy then 16 else 8, Color3.fromRGB(255, 245, 210))
			Sfx.Play("HitFist", position)
		end

		if heavy then
			-- Onde de choc dans le sens du coup + poussière
			Effects.Shockwave(facing * CFrame.Angles(math.rad(90), 0, 0), 2, 10, WHITE, 0.25, 0.4)
			Effects.Emit(position - Vector3.new(0, 2, 0), Effects.Presets.Dust, 8, Color3.fromRGB(220, 210, 190))
			Effects.Light(position, color, 16, 0.2)
			Sfx.Play("HitHeavy", position)
		end
	end

	if isMine(attacker) then
		CameraShake.Shake(if heavy then 0.38 else 0.13)
		ComboCounter.Hit()
	end
	if isMine(target) then
		CameraShake.Shake(if heavy then 0.55 else 0.28)
	end
end

handlers.Projectile = function(data)
	local color = colorOf(data.SkillId)
	local radius = tonumber(data.Radius) or 2
	local origin: Vector3 = data.Origin
	local direction: Vector3 = data.Direction
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local speed = tonumber(data.Speed) or 80
	local range = tonumber(data.Range) or 100

	local ball = Effects.Part(Vector3.one * radius * 2, color, Enum.PartType.Ball)
	ball.Transparency = 0.15
	local core = Effects.Part(Vector3.one * radius * 1.1, Color3.fromRGB(255, 240, 180), Enum.PartType.Ball)
	core.Parent = ball

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 3
	light.Parent = ball

	-- Flammes qui s'échappent en continu
	local flames = Instance.new("ParticleEmitter")
	flames.Texture = Effects.Textures.Fire
	flames.Rate = 70
	flames.Lifetime = NumberRange.new(0.2, 0.4)
	flames.Speed = NumberRange.new(2, 5)
	flames.SpreadAngle = Vector2.new(180, 180)
	flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, radius * 1.4), NumberSequenceKeypoint.new(1, 0.2) })
	flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flames.LightEmission = 1
	flames.Color = ColorSequence.new(color)
	flames.RotSpeed = NumberRange.new(-200, 200)
	flames.Parent = ball

	-- Traînée de feu
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, radius * 0.7, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -radius * 0.7, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 230, 150), color)
	trail.LightEmission = 1
	trail.Lifetime = 0.25
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	trail.Parent = ball

	local started = os.clock()
	ball.Position = origin
	core.Position = origin
	projectiles[data.Id] = ball

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not ball.Parent then
			connection:Disconnect()
			return
		end
		local distance = math.min((os.clock() - started) * speed, range)
		local pos = origin + direction * distance
		ball.Position = pos
		core.Position = pos
	end)
	Debris:AddItem(ball, range / speed + 1)
end

handlers.ProjectileEnd = function(data)
	local ball = projectiles[data.Id]
	projectiles[data.Id] = nil
	if ball then
		ball:Destroy()
	end
	local position = data.Position
	if typeof(position) ~= "Vector3" then
		return
	end
	local color = colorOf(data.SkillId)
	Effects.Sphere(position, 2, 6, Color3.fromRGB(255, 240, 190), 0.15, 0)
	Effects.Sphere(position, 3, 11, color, 0.35, 0.2)
	Effects.Shockwave(CFrame.new(position), 3, 16, color, 0.35)
	Effects.Emit(position, Effects.Presets.Fire, 22, color)
	Effects.Emit(position, Effects.Presets.Embers, 18, color)
	Effects.Emit(position, Effects.Presets.Smoke, 6, Color3.fromRGB(70, 60, 55))
	Effects.Light(position, color, 24, 0.35, 6)
	Sfx.Play("FireExplosion", position)
	CameraShake.ShakeAt(position, 0.45, 70)
end

handlers.Burst = function(data)
	local position = data.Position
	if typeof(position) ~= "Vector3" then
		return
	end
	local radius = tonumber(data.Radius) or 10
	local color = colorOf(data.SkillId)
	local ground = CFrame.new(position - Vector3.new(0, 2.8, 0))

	Effects.Sphere(position, 3, radius * 2, color, 0.4, 0.25)
	Effects.Sphere(position, 2, radius * 0.9, Color3.fromRGB(255, 235, 170), 0.18, 0)
	Effects.Shockwave(ground, 4, radius * 2.6, color, 0.45, 0.5)
	task.delay(0.08, Effects.Shockwave, ground, 2, radius * 1.8, Color3.fromRGB(255, 200, 120), 0.4, 0.3)

	-- Colonne de feu qui jaillit
	local pillar = Effects.Part(Vector3.new(4, radius * 0.8, radius * 0.8), color, Enum.PartType.Cylinder)
	pillar.CFrame = CFrame.new(position + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pillar.Transparency = 0.3
	Effects.Fade(pillar, 0.45, {
		Size = Vector3.new(radius * 2.2, radius * 0.2, radius * 0.2),
		CFrame = pillar.CFrame * CFrame.new(radius * 0.9, 0, 0),
	})

	Effects.Emit(position, Effects.Presets.Fire, 40, color, 1.4)
	Effects.Emit(position, Effects.Presets.Embers, 30, color, 1.3)
	Effects.Emit(position, Effects.Presets.Smoke, 12, Color3.fromRGB(60, 50, 45), 1.3)
	Effects.Light(position, color, radius * 3, 0.5, 8)
	Sfx.Play("Eruption", position)
	CameraShake.ShakeAt(position, 0.7, radius * 6)
end

handlers.Dash = function(data)
	local from: Vector3, to: Vector3 = data.From, data.To
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
		return
	end
	local color = colorOf(data.SkillId)
	local character = if typeof(data.Character) == "Instance" and data.Character:IsA("Model")
		then data.Character :: Model
		else nil

	-- Ligne de coupe sur le trajet
	local length = (to - from).Magnitude
	local slash = Effects.Part(Vector3.new(0.5, 0.5, length), color, nil)
	slash.CFrame = CFrame.lookAt((from + to) / 2, to)
	slash.Transparency = 0
	Effects.Fade(slash, 0.3, { Size = Vector3.new(0.05, 2.5, length) }, Enum.EasingStyle.Quart)

	Effects.SpeedLines(from, to, color, 7)
	Effects.Emit(from - Vector3.new(0, 2.5, 0), Effects.Presets.Dust, 10, Color3.fromRGB(220, 210, 190))
	Effects.Shockwave(CFrame.lookAt(from, to) * CFrame.Angles(math.rad(90), 0, 0), 2, 9, color, 0.25)
	if character then
		Effects.Afterimages(character, from, to, color, 4)
		WeaponTrails.Flash(character, color, 0.3)
	end
	Sfx.Play("Dash", from)
	if isMine(character) then
		CameraShake.FovPunch(14, 0.4)
		CameraShake.Shake(0.2)
	end
end

-- Recul demandé par le serveur : on l'applique à notre propre personnage.
-- On ne bloque PAS les contrôles : tu peux attaquer pendant le recul.
handlers.Knockback = function(data)
	local root = rootOf(player.Character)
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
	Effects.Start()
	PoseAnimator.Start()
	CameraShake.Start()
	ComboCounter.Start()
	CombatFx.OnClientEvent:Connect(function(kind: any, data: any)
		if typeof(kind) ~= "string" or typeof(data) ~= "table" then
			return
		end
		local handler = handlers[kind]
		if handler then
			-- Un effet qui plante ne doit jamais casser les suivants
			local ok, err = pcall(function()
				handler(data)
			end)
			if not ok then
				warn("[FxController]", kind, err)
			end
		end
	end)
end

return FxController
