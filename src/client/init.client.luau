--!strict
-- Point d'entrée du client : écoute les touches, affiche les effets et l'interface.

local ClientState = require(script.ClientState)
local FxController = require(script.FxController)
local InputController = require(script.InputController)
local Hud = require(script.Hud)
local InventoryUi = require(script.InventoryUi)

ClientState.Start()
FxController.Start()
InputController.Start()
Hud.Start()
InventoryUi.Start()
