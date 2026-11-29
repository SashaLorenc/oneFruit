--!strict
-- Interface du sac (touche I ou bouton "Sac") :
--   - à gauche : les 9 emplacements portés et le total des statistiques
--   - au milieu : toutes tes pièces, couleur = rareté
--   - à droite : détail de la pièce choisie + Équiper / Améliorer / Démanteler
-- L'interface ne décide de rien : elle envoie une demande au serveur (InventoryAction)
-- et se redessine quand le serveur renvoie l'état du sac (InventoryState).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Forge = require(ReplicatedStorage.Shared.Balance.Forge)
local Gear = require(ReplicatedStorage.Shared.Balance.Gear)
local Loot = require(ReplicatedStorage.Shared.Balance.Loot)
local Rarities = require(ReplicatedStorage.Shared.Balance.Rarities)
local Slots = require(ReplicatedStorage.Shared.Balance.Slots)
local StatsBalance = require(ReplicatedStorage.Shared.Balance.Stats)
local GearItem = require(ReplicatedStorage.Shared.Gear.GearItem)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local InventoryAction = Remotes:WaitForChild("InventoryAction") :: RemoteFunction
local InventoryState = Remotes:WaitForChild("InventoryState") :: RemoteEvent

type Snapshot = {
	Gold: number,
	Ore: number,
	Level: number,
	Items: { GearItem.GearItem },
	Equipped: { [string]: string },
	Stats: { [string]: number },
	InventorySize: number,
	CanUseTestTools: boolean,
}

-- Couleurs de l'interface
local BG = Color3.fromRGB(22, 26, 36)
local PANEL = Color3.fromRGB(32, 38, 52)
local PANEL_LIGHT = Color3.fromRGB(46, 54, 72)
local TEXT = Color3.fromRGB(235, 238, 245)
local TEXT_DIM = Color3.fromRGB(150, 158, 175)
local GOLD = Color3.fromRGB(255, 205, 80)
local GOOD = Color3.fromRGB(110, 220, 120)
local BAD = Color3.fromRGB(255, 110, 110)

local WINDOW_SIZE = Vector2.new(820, 500)

local snapshot: Snapshot? = nil
local selectedUid: string? = nil
local confirmDismantleUid: string? = nil
local busy = false

-- Références vers les éléments de l'interface (créés dans build)
local ui: { [string]: any } = {}

local InventoryUi = {}

---------------------------------------------------------------------------
-- Petits outils pour créer l'interface en code
---------------------------------------------------------------------------

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function corner(parent: Instance, radius: number?)
	new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function label(parent: Instance, props: { [string]: any }): any
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		TextColor3 = TEXT,
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
	}
	for key, value in props do
		defaults[key] = value
	end
	return new("TextLabel", defaults, parent)
end

local function button(parent: Instance, text: string, props: { [string]: any }): any
	local defaults: { [string]: any } = {
		BackgroundColor3 = PANEL_LIGHT,
		TextColor3 = TEXT,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		Text = text,
		AutoButtonColor = true,
	}
	for key, value in props do
		defaults[key] = value
	end
	local b = new("TextButton", defaults, parent)
	corner(b, 6)
	return b
end

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

---------------------------------------------------------------------------
-- Lecture du sac
---------------------------------------------------------------------------

local function findItem(uid: string?): GearItem.GearItem?
	if not snapshot or not uid then
		return nil
	end
	for _, item in snapshot.Items do
		if item.Uid == uid then
			return item
		end
	end
	return nil
end

local function equippedSlotOf(uid: string): string?
	if not snapshot then
		return nil
	end
	for slot, equippedUid in snapshot.Equipped do
		if equippedUid == uid then
			return slot
		end
	end
	return nil
end

local function sortedItems(): { GearItem.GearItem }
	local list = table.clone(if snapshot then snapshot.Items else {})
	table.sort(list, function(a, b)
		local ra, rb = GearItem.GetRarity(a).Order, GearItem.GetRarity(b).Order
		if ra ~= rb then
			return ra > rb
		end
		if a.Level ~= b.Level then
			return a.Level > b.Level
		end
		return a.Uid < b.Uid
	end)
	return list
end

local function statLines(stats: { [string]: number }, color: string?): string
	local lines = {}
	for _, statId in StatsBalance.Order do
		local value = stats[statId]
		if value and math.abs(value) > 0.0001 then
			local info = StatsBalance.Info[statId]
			local text = `{StatsBalance.Format(statId, value)} {info.Name}`
			if not info.Active then
				text ..= ` <font color="{hex(TEXT_DIM)}">(bientôt)</font>`
			end
			table.insert(lines, if color then `<font color="{color}">{text}</font>` else text)
		end
	end
	return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Messages flottants (butin, réussite de forge...)
---------------------------------------------------------------------------

local function toast(text: string, color: Color3?)
	local container = ui.Toasts
	if not container then
		return
	end
	local frame = new("Frame", {
		Size = UDim2.fromOffset(420, 34),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.15,
	}, container)
	corner(frame, 8)
	new("UIStroke", { Color = color or TEXT_DIM, Thickness = 1.5 }, frame)
	local text_ = label(frame, {
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextColor3 = color or TEXT,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Font = Enum.Font.GothamBold,
	})
	task.delay(3, function()
		local info = TweenInfo.new(0.4)
		TweenService:Create(frame, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(text_, info, { TextTransparency = 1 }):Play()
		task.wait(0.45)
		frame:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Dessin
---------------------------------------------------------------------------

local render: () -> ()

local function request(action: string, payload: any)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result = pcall(function()
			return InventoryAction:InvokeServer(action, payload)
		end)
		busy = false
		if not ok or typeof(result) ~= "table" then
			return
		end
		if typeof(result.Message) == "string" then
			local color = if result.Success == true then GOOD elseif result.Success == false or not result.Ok then BAD else TEXT
			ui.Message.Text = result.Message
			ui.Message.TextColor3 = color
			if action == "Upgrade" then
				toast(result.Message, color)
			end
		end
	end)
end

local function renderSlots()
	local data = snapshot
	for _, slot in Slots.List do
		local row = ui.SlotRows[slot.Id]
		local uid = data and data.Equipped[slot.Id]
		local item = findItem(uid)
		if item then
			local rarity = GearItem.GetRarity(item)
			row.ItemName.Text = GearItem.DisplayName(item)
			row.ItemName.TextColor3 = rarity.Color
			row.Stroke.Color = rarity.Color
		else
			row.ItemName.Text = if slot.Available then "—" else "(bientôt)"
			row.ItemName.TextColor3 = TEXT_DIM
			row.Stroke.Color = PANEL_LIGHT
		end
		row.Button.BackgroundColor3 = if item and item.Uid == selectedUid then PANEL_LIGHT else PANEL
	end
	ui.StatsText.Text = if data then statLines(data.Stats) else ""
end

local function renderGrid()
	local grid = ui.Grid
	for _, child in grid:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local items = sortedItems()
	ui.BagTitle.Text = `Sac  <font color="{hex(TEXT_DIM)}">{#items}/{if snapshot then snapshot.InventorySize else 0}</font>`
	for index, item in items do
		local rarity = GearItem.GetRarity(item)
		local base = Gear.ById[item.Base]
		local cell = new("TextButton", {
			Name = item.Uid,
			LayoutOrder = index,
			BackgroundColor3 = if item.Uid == selectedUid then PANEL_LIGHT else PANEL,
			AutoButtonColor = true,
			Text = "",
		}, grid)
		corner(cell, 6)
		new("UIStroke", { Color = rarity.Color, Thickness = if item.Uid == selectedUid then 3 else 1.5 }, cell)
		label(cell, {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -22),
			Text = if base then base.Name else item.Base,
			TextSize = 11,
			TextColor3 = rarity.Color,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		label(cell, {
			Position = UDim2.new(0, 4, 1, -18),
			Size = UDim2.new(1, -8, 0, 14),
			Text = `niv.{item.Level}` .. (if item.Upgrade > 0 then `  <b>+{item.Upgrade}</b>` else ""),
			TextSize = 11,
			TextColor3 = TEXT_DIM,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		if equippedSlotOf(item.Uid) then
			label(cell, {
				Position = UDim2.new(1, -18, 0, 0),
				Size = UDim2.fromOffset(16, 16),
				Text = "✔",
				TextColor3 = GOOD,
				TextSize = 13,
			})
		end
		cell.Activated:Connect(function()
			selectedUid = item.Uid
			confirmDismantleUid = nil
			ui.Message.Text = ""
			render()
		end)
	end
end

local function renderDetail()
	local item = findItem(selectedUid)
	local data = snapshot
	local detail = ui.Detail
	detail.Visible = item ~= nil
	ui.DetailEmpty.Visible = item == nil
	if not item or not data then
		return
	end

	local rarity = GearItem.GetRarity(item)
	local base = Gear.ById[item.Base]
	local slot = base and Slots.ById[base.Slot]
	local equippedIn = equippedSlotOf(item.Uid)

	ui.DetailName.Text = GearItem.DisplayName(item)
	ui.DetailName.TextColor3 = rarity.Color
	ui.DetailInfo.Text = `{rarity.Name} · {if slot then slot.Name else "?"} · niveau {item.Level}`
		.. (if equippedIn then `  <font color="{hex(GOOD)}">· porté</font>` else "")

	local mainText = statLines(GearItem.MainStats(item))
	local affixStats: { [string]: number } = {}
	for _, affix in item.Affixes do
		affixStats[affix.Stat] = (affixStats[affix.Stat] or 0) + affix.Value
	end
	local affixText = statLines(affixStats, hex(Color3.fromRGB(150, 200, 255)))
	ui.DetailStats.Text = mainText .. (if affixText ~= "" then "\n" .. affixText else "")

	-- Équiper / retirer
	local wearable = GearItem.CanWear(item, data.Level, Loot.LevelAllowance)
	if equippedIn then
		ui.EquipButton.Text = "Retirer"
	elseif slot and not slot.Available then
		ui.EquipButton.Text = "Bientôt"
	elseif not wearable then
		ui.EquipButton.Text = "Niveau trop bas"
	else
		ui.EquipButton.Text = "Équiper"
	end

	-- Forge
	if item.Upgrade >= Forge.MaxUpgrade then
		ui.ForgeText.Text = "Amélioration maximale atteinte (+10)."
		ui.UpgradeButton.Text = "Max"
	else
		local cost = Forge.UpgradeCost(item.Upgrade, item.Level, rarity.Order)
		local chance = Forge.UpgradeChance(item.Upgrade, item.FailBonus)
		local goldColor = if data.Gold >= cost.Gold then hex(GOLD) else hex(BAD)
		local oreColor = if data.Ore >= cost.Ore then hex(TEXT) else hex(BAD)
		ui.ForgeText.Text = `+{item.Upgrade} → +{item.Upgrade + 1} : <font color="{goldColor}">{cost.Gold} or</font>, `
			.. `<font color="{oreColor}">{cost.Ore} minerai</font>\nChance : <b>{math.floor(chance * 100 + 0.5)} %</b>`
			.. (if (item.FailBonus or 0) > 0 then ` <font color="{hex(GOOD)}">(bonus d'échecs inclus)</font>` else "")
			.. `\n<font color="{hex(TEXT_DIM)}">Un échec ne détruit jamais l'objet.</font>`
		ui.UpgradeButton.Text = "Améliorer"
	end

	-- Démantèlement (deux clics pour confirmer)
	local reward = Forge.DismantleReward(item.Level, rarity.Order, item.Upgrade)
	if equippedIn then
		ui.DismantleButton.Text = "Démanteler"
		ui.DismantleButton.BackgroundColor3 = PANEL
	elseif confirmDismantleUid == item.Uid then
		ui.DismantleButton.Text = `Confirmer ? (+{reward.Ore} minerai)`
		ui.DismantleButton.BackgroundColor3 = Color3.fromRGB(150, 50, 50)
	else
		ui.DismantleButton.Text = "Démanteler"
		ui.DismantleButton.BackgroundColor3 = PANEL_LIGHT
	end
end

render = function()
	if not ui.Window then
		return
	end
	local data = snapshot
	ui.Currency.Text = if data
		then `<font color="{hex(GOLD)}">{data.Gold} or</font>   ·   {data.Ore} minerai   ·   niveau {data.Level}`
		else "Chargement..."
	ui.TestTools.Visible = data ~= nil and data.CanUseTestTools
	if selectedUid and not findItem(selectedUid) then
		selectedUid = nil
	end
	renderSlots()
	renderGrid()
	renderDetail()
end

---------------------------------------------------------------------------
-- Construction de la fenêtre
---------------------------------------------------------------------------

local function buildSlotColumn(window: Instance)
	local column = new("Frame", {
		Position = UDim2.fromOffset(12, 52),
		Size = UDim2.fromOffset(236, 436),
		BackgroundTransparency = 1,
	}, window)
	label(column, { Size = UDim2.new(1, 0, 0, 20), Text = "<b>Équipement porté</b>" })

	ui.SlotRows = {}
	for index, slot in Slots.List do
		local rowButton = new("TextButton", {
			Position = UDim2.fromOffset(0, 24 + (index - 1) * 27),
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundColor3 = PANEL,
			AutoButtonColor = true,
			Text = "",
		}, column)
		corner(rowButton, 5)
		local stroke = new("UIStroke", { Color = PANEL_LIGHT, Thickness = 1 }, rowButton)
		label(rowButton, {
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(0, 70, 1, 0),
			Text = slot.Name,
			TextSize = 12,
			TextColor3 = TEXT_DIM,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
		})
		local itemName = label(rowButton, {
			Position = UDim2.fromOffset(80, 0),
			Size = UDim2.new(1, -86, 1, 0),
			Text = "—",
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
		})
		rowButton.Activated:Connect(function()
			local uid = snapshot and snapshot.Equipped[slot.Id]
			if uid then
				selectedUid = uid
				confirmDismantleUid = nil
				render()
			end
		end)
		ui.SlotRows[slot.Id] = { Button = rowButton, ItemName = itemName, Stroke = stroke }
	end

	local statsTop = 24 + #Slots.List * 27 + 8
	label(column, {
		Position = UDim2.fromOffset(0, statsTop),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "<b>Total des statistiques</b>",
	})
	local statsScroll = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, statsTop + 20),
		Size = UDim2.new(1, 0, 1, -(statsTop + 20) - 34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, column)
	ui.StatsText = label(statsScroll, {
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = 12,
		Text = "",
	})

	-- Outils de test : visibles seulement dans Studio
	local testTools = new("Frame", {
		Position = UDim2.new(0, 0, 1, -28),
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		Visible = false,
	}, column)
	ui.TestTools = testTools
	local chest = button(testTools, "Coffre (test)", {
		Size = UDim2.new(0.5, -3, 1, 0),
		TextSize = 12,
		BackgroundColor3 = Color3.fromRGB(70, 60, 30),
	})
	chest.Activated:Connect(function()
		request("TestChest")
	end)
	local mats = button(testTools, "+Or (test)", {
		Position = UDim2.new(0.5, 3, 0, 0),
		Size = UDim2.new(0.5, -3, 1, 0),
		TextSize = 12,
		BackgroundColor3 = Color3.fromRGB(70, 60, 30),
	})
	mats.Activated:Connect(function()
		request("TestMaterials")
	end)
end

local function buildBag(window: Instance)
	local column = new("Frame", {
		Position = UDim2.fromOffset(260, 52),
		Size = UDim2.fromOffset(300, 436),
		BackgroundColor3 = BG,
	}, window)
	corner(column, 8)
	ui.BagTitle = label(column, {
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 20),
		Text = "<b>Sac</b>",
	})
	local grid = new("ScrollingFrame", {
		Position = UDim2.fromOffset(8, 30),
		Size = UDim2.new(1, -16, 1, -38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, column)
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(66, 66),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3) }, grid)
	ui.Grid = grid
end

local function buildDetail(window: Instance)
	local column = new("Frame", {
		Position = UDim2.fromOffset(572, 52),
		Size = UDim2.fromOffset(236, 436),
		BackgroundTransparency = 1,
	}, window)

	ui.DetailEmpty = label(column, {
		Size = UDim2.new(1, 0, 0, 60),
		Text = "Choisis une pièce dans le sac pour voir ses statistiques.",
		TextColor3 = TEXT_DIM,
	})

	local detail = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, column)
	ui.Detail = detail
	ui.DetailName = label(detail, {
		Size = UDim2.new(1, 0, 0, 22),
		Text = "",
		TextSize = 17,
		Font = Enum.Font.GothamBlack,
		RichText = false,
	})
	ui.DetailInfo = label(detail, {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 12,
		TextColor3 = TEXT_DIM,
		Text = "",
	})
	ui.DetailStats = label(detail, {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 110),
		TextSize = 13,
		Text = "",
	})

	ui.EquipButton = button(detail, "Équiper", {
		Position = UDim2.fromOffset(0, 164),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = Color3.fromRGB(45, 110, 70),
	})
	ui.EquipButton.Activated:Connect(function()
		local item = findItem(selectedUid)
		if not item then
			return
		end
		local slot = equippedSlotOf(item.Uid)
		if slot then
			request("Unequip", slot)
		else
			request("Equip", item.Uid)
		end
	end)

	label(detail, {
		Position = UDim2.fromOffset(0, 206),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "<b>Forge</b>",
	})
	ui.ForgeText = label(detail, {
		Position = UDim2.fromOffset(0, 226),
		Size = UDim2.new(1, 0, 0, 64),
		TextSize = 12,
		Text = "",
	})
	ui.UpgradeButton = button(detail, "Améliorer", {
		Position = UDim2.fromOffset(0, 294),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = Color3.fromRGB(150, 100, 30),
	})
	ui.UpgradeButton.Activated:Connect(function()
		if selectedUid then
			request("Upgrade", selectedUid)
		end
	end)

	ui.DismantleButton = button(detail, "Démanteler", {
		Position = UDim2.fromOffset(0, 334),
		Size = UDim2.new(1, 0, 0, 28),
		TextSize = 12,
	})
	ui.DismantleButton.Activated:Connect(function()
		local uid = selectedUid
		if not uid or equippedSlotOf(uid) then
			ui.Message.Text = "Retire l'objet avant de le démanteler."
			ui.Message.TextColor3 = BAD
			return
		end
		if confirmDismantleUid == uid then
			confirmDismantleUid = nil
			request("Dismantle", uid)
		else
			confirmDismantleUid = uid
			render()
		end
	end)

	ui.Message = label(column, {
		Position = UDim2.new(0, 0, 1, -66),
		Size = UDim2.new(1, 0, 0, 66),
		TextSize = 12,
		Text = "",
		RichText = false,
	})
end

local function setOpen(open: boolean)
	ui.Window.Visible = open
	if open then
		render()
	else
		confirmDismantleUid = nil
	end
end

local function build()
	local gui = new("ScreenGui", {
		Name = "InventoryUi",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	-- Bouton d'ouverture (aussi pratique sur mobile)
	local openButton = button(gui, "Sac (I)", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(84, 40),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.2,
	})
	openButton.Activated:Connect(function()
		setOpen(not ui.Window.Visible)
	end)

	-- Messages flottants en haut de l'écran
	local toasts = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.fromOffset(420, 200),
		BackgroundTransparency = 1,
	}, gui)
	new("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, toasts)
	ui.Toasts = toasts

	local window = new("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_SIZE.X, WINDOW_SIZE.Y),
		BackgroundColor3 = PANEL,
		Visible = false,
	}, gui)
	corner(window, 12)
	new("UIStroke", { Color = PANEL_LIGHT, Thickness = 2 }, window)
	ui.Window = window

	-- Rétrécit la fenêtre sur les petits écrans (mobile)
	local scale = new("UIScale", {}, window)
	local function fit()
		local camera = Workspace.CurrentCamera
		if camera then
			local viewport = camera.ViewportSize
			scale.Scale = math.min(1, (viewport.X - 20) / WINDOW_SIZE.X, (viewport.Y - 20) / WINDOW_SIZE.Y)
		end
	end
	fit()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	label(window, {
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.fromOffset(200, 28),
		Text = "Équipement",
		TextSize = 20,
		Font = Enum.Font.GothamBlack,
		RichText = false,
	})
	ui.Currency = label(window, {
		Position = UDim2.fromOffset(220, 16),
		Size = UDim2.fromOffset(520, 22),
		Text = "",
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local close = button(window, "X", {
		Position = UDim2.new(1, -44, 0, 10),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = Color3.fromRGB(120, 50, 50),
	})
	close.Activated:Connect(function()
		setOpen(false)
	end)

	buildSlotColumn(window)
	buildBag(window)
	buildDetail(window)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function InventoryUi.Start()
	build()

	InventoryState.OnClientEvent:Connect(function(kind: any, data: any)
		if typeof(data) ~= "table" then
			return
		end
		if kind == "Snapshot" then
			snapshot = data :: Snapshot
			render()
		elseif kind == "Notice" and typeof(data.Text) == "string" then
			local rarity = if typeof(data.Rarity) == "string" then Rarities.ById[data.Rarity] else nil
			toast(data.Text, if rarity then rarity.Color else nil)
		end
	end)
	-- Demande l'état du sac au cas où le premier envoi est arrivé avant nous
	InventoryState:FireServer("Refresh")

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.I then
			setOpen(not ui.Window.Visible)
		end
	end)
end

return InventoryUi
