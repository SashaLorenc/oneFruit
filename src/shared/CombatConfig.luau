--!strict
-- Réglages globaux du combat. Modifie ces valeurs pour changer le "feeling".

return {
	-- Temps sans attaquer avant que le combo revienne au 1er coup
	ComboResetTime = 0.9,

	-- Tolérance réseau : le serveur accepte une attaque un peu en avance
	-- pour compenser la latence (sinon le jeu paraît lent).
	LatencyTolerance = 0.06,

	-- IMPORTANT (choix de design) : être touché NE coupe PAS ton attaque
	-- et ne t'empêche pas d'attaquer. Aucun "stun" n'est appliqué.
	HitStun = 0,

	-- Combat entre joueurs autorisé ?
	AllowPvP = true,

	-- Anti-spam : nombre max de requêtes de combat par seconde et par joueur
	MaxRequestsPerSecond = 25,

	-- Distance max acceptée entre le joueur et le point visé (anti-triche)
	MaxAimDistance = 600,
}
