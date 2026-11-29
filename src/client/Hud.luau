--!strict
-- Petite interface en bas de l'écran : arme portée et recharge des compétences.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Items = require(ReplicatedStorage.Shared.Items)
local ClientState = require(script.Parent.ClientState)
local InputController = require(script.Parent.InputController)

local Hud = {}

function Hud.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatHud"
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -16)
	label.Size = UDim2.fromOffset(640, 70)
	label.BackgroundColor3 = Color3.fromRGB(20, 25, 35)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 16
	label.RichText = true
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	RunService.RenderStepped:Connect(function()
		local weapon = Items.Get(ClientState.Weapon)
		local slots = {}
		local names = { ClientState.StyleName, ClientState.SwordName or "(pas d'épée)" }
		for i, which in { "Style", "Sword" } do
			if which == ClientState.Active then
				table.insert(slots, `<b>[{i}] {names[i]}</b>`)
			else
				table.insert(slots, `<font transparency="0.4">[{i}] {names[i]}</font>`)
			end
		end

		local skills = {}
		for _, skill in InputController.AvailableSkills() do
			local remaining = ClientState.Remaining(skill.Id)
			local status = if remaining > 0
				then `<font color="#ff8080">{string.format("%.1f", remaining)}s</font>`
				else `<font color="#80ff80">prêt</font>`
			table.insert(skills, `{skill.Key} : {skill.Name} ({status})`)
		end

		label.Text = `{if weapon then weapon.Name else "?"}   ·   {table.concat(slots, "  ")}   ·   [I] Sac\n`
			.. (if #skills > 0 then table.concat(skills, "   ·   ") else "Aucune compétence")
	end)
end

return Hud
