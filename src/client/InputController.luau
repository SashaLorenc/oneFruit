--!strict
-- Contrôles :
--   Clic gauche (maintenu ou non) : combo d'attaque de l'arme portée
--   1 / 2 : changer d'arme (style de combat / épée portée)
--   I : ouvrir le sac (voir InventoryUi)
--   Z, X : compétences du fruit    E : compétence de l'arme

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Items = require(ReplicatedStorage.Shared.Items)
local ClientState = require(script.Parent.ClientState)

local CombatRequest = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatRequest") :: RemoteEvent

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local NUMBER_KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two }
local WEAPON_SLOTS = { "Style", "Sword" } -- touche 1, touche 2

local holdingAttack = false
local nextM1 = 0
local lastM1 = 0
local comboIndex = 0

local InputController = {}

-- Prévient les effets visuels AVANT la réponse du serveur, pour que ton
-- personnage réagisse instantanément : ("M1", idArme, numéroDuCoup) ou ("Skill", idCompétence)
local localAction = Instance.new("BindableEvent")
InputController.LocalAction = localAction.Event

local function getRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Tourne le personnage vers la souris pour que les coups partent où on vise
local function faceAim()
	local root = getRoot()
	if not root then
		return
	end
	local aim = mouse.Hit.Position
	local target = Vector3.new(aim.X, root.Position.Y, aim.Z)
	if (target - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, target)
	end
end

local function tryM1()
	local now = os.clock()
	if now < nextM1 then
		return
	end
	local weapon = Items.Get(ClientState.Weapon)
	local combo = weapon and weapon.Combo
	if not combo or #combo == 0 then
		return
	end
	-- Le client suit le même rythme que le serveur pour ne pas envoyer de requêtes inutiles
	if now - lastM1 > CombatConfig.ComboResetTime then
		comboIndex = 0
	end
	comboIndex = (comboIndex % #combo) + 1
	nextM1 = now + combo[comboIndex].Recovery
	lastM1 = now

	faceAim()
	CombatRequest:FireServer("M1")
	localAction:Fire("M1", ClientState.Weapon, comboIndex)
end

-- Toutes les compétences disponibles avec l'équipement actuel
local function availableSkills(): { Items.Skill }
	local list = {}
	local ids: { string } = { ClientState.Weapon }
	if ClientState.Fruit then
		table.insert(ids, ClientState.Fruit)
	end
	for _, id in ids do
		local item = Items.Get(id)
		if item then
			for _, skill in item.Skills do
				table.insert(list, skill)
			end
		end
	end
	return list
end

InputController.AvailableSkills = availableSkills

local function trySkill(keyName: string)
	for _, skill in availableSkills() do
		if skill.Key == keyName then
			if ClientState.IsReady(skill.Id) then
				faceAim()
				CombatRequest:FireServer("Skill", { SkillId = skill.Id, Aim = mouse.Hit.Position })
				localAction:Fire("Skill", skill.Id)
				-- Petit verrou local en attendant la vraie recharge envoyée par le serveur
				-- (évite de rejouer l'animation si on martèle la touche)
				ClientState.SetCooldown(skill.Id, 0.3)
			end
			return
		end
	end
end

function InputController.Start()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingAttack = true
			tryM1()
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		local slot = table.find(NUMBER_KEYS, input.KeyCode)
		if slot then
			local which = WEAPON_SLOTS[slot]
			if which then
				comboIndex = 0
				CombatRequest:FireServer("Equip", which)
			end
			return
		end

		trySkill(input.KeyCode.Name)
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingAttack = false
		end
	end)

	RunService.RenderStepped:Connect(function()
		if holdingAttack then
			tryM1()
		end
	end)
end

return InputController
