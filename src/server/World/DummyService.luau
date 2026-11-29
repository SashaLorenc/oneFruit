--!strict
-- Fait apparaître des mannequins d'entraînement qui encaissent les coups
-- et réapparaissent après leur "mort". Celui qui donne le dernier coup
-- reçoit du butin (or, minerai, parfois une pièce d'équipement).

local Players = game:GetService("Players")

local Loot = require(game:GetService("ReplicatedStorage").Shared.Balance.Loot)
local InventoryService = require(script.Parent.Parent.Equipment.InventoryService)

local DUMMY_HEALTH = 400
local RESPAWN_DELAY = 3
local REGEN_DELAY = 4 -- secondes sans être touché avant de régénérer
local REGEN_PER_SECOND = 80

local SPAWNS = {
	CFrame.new(0, 5, -25),
	CFrame.new(12, 5, -30),
	CFrame.new(-12, 5, -30),
}

local DummyService = {}

local folder: Folder

local function buildBlockRig(): Model
	-- Secours si la création d'un vrai personnage échoue : un bloc ancré
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 5, 1)
	root.Anchored = true
	root.Color = Color3.fromRGB(170, 130, 90)
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.5, 1.5, 1.5)
	head.CFrame = root.CFrame * CFrame.new(0, 3.25, 0)
	head.Anchored = true
	head.Parent = model
	model.PrimaryPart = root
	Instance.new("Humanoid").Parent = model
	return model
end

local function buildDummy(): Model
	local ok, model = pcall(function()
		local description = Instance.new("HumanoidDescription")
		description.HeadColor = Color3.fromRGB(196, 160, 120)
		description.TorsoColor = Color3.fromRGB(150, 110, 70)
		description.LeftArmColor = description.HeadColor
		description.RightArmColor = description.HeadColor
		description.LeftLegColor = Color3.fromRGB(90, 70, 50)
		description.RightLegColor = Color3.fromRGB(90, 70, 50)
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if ok and model then
		return model
	end
	warn("[DummyService] Rig R15 indisponible, utilisation d'un bloc :", model)
	return buildBlockRig()
end

local function spawnDummy(spawnCFrame: CFrame)
	local model = buildDummy()
	model.Name = "Mannequin"
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = DUMMY_HEALTH
	humanoid.Health = DUMMY_HEALTH
	humanoid.DisplayName = "Mannequin"
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.BreakJointsOnDeath = false

	model:PivotTo(spawnCFrame)
	model.Parent = folder

	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not root.Anchored then
		root:SetNetworkOwner(nil) -- le serveur gère sa physique (recul)
	end

	-- Régénération quand on ne le frappe plus
	local lastHealth = humanoid.Health
	local lastHit = 0
	humanoid.HealthChanged:Connect(function(health)
		if health < lastHealth then
			lastHit = os.clock()
		end
		lastHealth = health
	end)
	task.spawn(function()
		while model.Parent and humanoid.Health > 0 do
			local dt = task.wait(0.25)
			if os.clock() - lastHit > REGEN_DELAY and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + REGEN_PER_SECOND * dt)
			end
		end
	end)

	humanoid.Died:Connect(function()
		local killerId = model:GetAttribute("LastAttacker")
		local killer = if typeof(killerId) == "number" then Players:GetPlayerByUserId(killerId) else nil
		if killer then
			InventoryService.GrantLoot(killer, Loot.Dummy)
		end
		task.wait(RESPAWN_DELAY)
		model:Destroy()
		spawnDummy(spawnCFrame)
	end)
end

function DummyService.Start()
	folder = Instance.new("Folder")
	folder.Name = "Dummies"
	folder.Parent = workspace
	for _, cf in SPAWNS do
		spawnDummy(cf)
	end
end

return DummyService
