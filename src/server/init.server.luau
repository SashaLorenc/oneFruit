--!strict
-- Point d'entrée du serveur : démarre chaque service dans l'ordre.
-- DataService démarre en DERNIER : les autres services doivent déjà écouter
-- l'événement "sauvegarde chargée" quand il arrive.

local DataService = require(script.Data.DataService)
local EquipmentService = require(script.Equipment.EquipmentService)
local InventoryService = require(script.Equipment.InventoryService)
local CombatService = require(script.Combat.CombatService)
local DummyService = require(script.World.DummyService)

EquipmentService.Start()
InventoryService.Start()
CombatService.Start()
DummyService.Start()
DataService.Start()

print("[PirateProto] Serveur prêt")
