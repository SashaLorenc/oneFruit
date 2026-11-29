--!strict
-- Point d'entrée du serveur : démarre chaque service dans l'ordre.

local EquipmentService = require(script.Equipment.EquipmentService)
local CombatService = require(script.Combat.CombatService)
local DummyService = require(script.World.DummyService)

EquipmentService.Start()
CombatService.Start()
DummyService.Start()

print("[PirateProto] Serveur prêt")
