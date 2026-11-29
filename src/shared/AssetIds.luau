--!strict
-- FICHIER GÉNÉRÉ par tools/asset-pipeline/pipeline.py : ne pas modifier à la main.
-- Pour régler la taille ou la prise en main d'un modèle, change « game » dans
-- tools/asset-pipeline/assets.json puis lance : python tools/asset-pipeline/pipeline.py ids

export type ModelAsset = {
	AssetId: number, -- identifiant Roblox du modèle envoyé
	Length: number, -- taille finale en studs (plus grande dimension)
	GripFraction: number, -- position de la main le long du modèle (0 = bout, 1 = autre bout)
	Flip: boolean, -- true si le modèle est à l'envers (lame dans la main)
}

local AssetIds: { [string]: ModelAsset } = {
	["Cutlass"] = {
		AssetId = 111785615806078,
		Length = 4.6,
		GripFraction = 0.1,
		Flip = false,
	},
}

return AssetIds
