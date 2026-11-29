# Prototype de combat (jeu de pirates Roblox)

Premier prototype jouable du système de combat. Il contient :

- **Combo au clic gauche** : 4 coups aux poings, 3 coups au sabre (le dernier coup repousse).
- **Une épée** : le *Sabre de mousse*, avec la compétence **E · Entaille éclair** (ruée qui traverse les ennemis).
- **Un fruit à pouvoir** : le *Fruit Braise*, avec **Z · Boule de braise** (projectile) et **X · Éruption** (explosion autour de toi).
- **3 mannequins d'entraînement** qui affichent les dégâts, se régénèrent et réapparaissent.
- **Combat rapide** : être touché **n'annule jamais** ton attaque et ne t'étourdit pas. Tu peux toujours riposter.
- **Anti-triche** : c'est le serveur qui décide de tout (voir plus bas).

> Les visuels sont volontairement simples (blocs et formes lumineuses). Les vrais modèles 3D, animations et sons viendront ensuite.

---

## 1. Installer les outils (une seule fois)

Ces étapes sont pour **Windows**. Sur Mac, c'est pareil sauf l'étape 1.4 (voir la remarque).

### 1.1 Roblox Studio
1. Va sur <https://create.roblox.com> et connecte-toi avec ton compte Roblox.
2. Clique sur **Start Creating** / **Commencer à créer** : ça télécharge Roblox Studio.
3. Installe-le et ouvre-le une fois pour te connecter.

### 1.2 Visual Studio Code (l'éditeur de code)
1. Télécharge-le sur <https://code.visualstudio.com> et installe-le (options par défaut).
2. Dans VS Code, ouvre l'onglet **Extensions** (icône des 4 carrés à gauche) et installe :
   - **Luau Language Server** (de JohnnyMorganz) : couleurs et détection d'erreurs dans le code.
   - **Rojo** (de evaera) : facultatif mais pratique.

### 1.3 Récupérer le code
- Le plus simple : installe **GitHub Desktop** (<https://desktop.github.com>), connecte ton compte GitHub, puis **File → Clone repository** et choisis le dépôt du jeu.
- Note le dossier où il est copié (par ex. `Documents\GitHub\pirate-game`).

### 1.4 Rojo (fait le lien entre tes fichiers et Studio)
1. Ouvre le dossier du jeu dans VS Code : **File → Open Folder**.
2. Ouvre un terminal : **Terminal → New Terminal**.
3. Installe **Rokit** (le gestionnaire d'outils) en collant cette ligne dans le terminal :
   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```
   *(Sur Mac : `curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`)*
4. **Ferme puis rouvre VS Code** (pour que la commande `rokit` soit reconnue).
5. Dans le terminal, installe Rojo (la version est déjà choisie dans `rokit.toml`) :
   ```
   rokit install
   ```
6. Installe le plugin Rojo dans Studio :
   ```
   rojo plugin install
   ```
7. Vérifie : `rojo --version` doit afficher `Rojo 7.4.4`.

---

## 2. Lancer le prototype

1. **Dans Studio** : crée un nouveau jeu avec le modèle **Baseplate**.
2. **Dans VS Code** (terminal ouvert dans le dossier du jeu) :
   ```
   rojo serve
   ```
   Laisse ce terminal ouvert : tant qu'il tourne, Studio reçoit ton code.
3. **Dans Studio** : onglet **Plugins** → bouton **Rojo** → **Connect**.
   Tu dois voir apparaître `ReplicatedStorage > Shared`, `ServerScriptService > Server`, etc. dans l'Explorer.
4. Appuie sur **Play** (F5). Les 3 mannequins apparaissent devant toi.

> Pour garder ton jeu, enregistre-le dans Studio (**File → Save to Roblox**). Le code, lui, est dans les fichiers : c'est GitHub qui le sauvegarde.

### Les touches

| Touche | Action |
|---|---|
| Clic gauche (maintenu possible) | Combo de l'arme portée |
| `1` | Style de combat (les gants portés, ou poings nus) |
| `2` | Épée portée |
| `E` | Entaille éclair (seulement avec une épée) |
| `I` | Ouvrir / fermer le sac (ou bouton **Sac** à gauche) |
| `Z` | Boule de braise (fruit) |
| `X` | Éruption (fruit) |

Tes coups partent vers ta souris. L'interface en bas montre l'arme portée et les recharges.

### Tester le PvP (2 joueurs)
Dans Studio, onglet **Test** → section **Clients and Servers** → choisis **2 Players** → **Start**. Deux fenêtres s'ouvrent : battez-vous !

---

## 3. Modifier le jeu

Pendant que `rojo serve` tourne, **chaque fichier enregistré dans VS Code est envoyé dans Studio** (arrête le mode Play d'abord, puis relance).

Exemples faciles pour commencer :
- **Changer les dégâts, la portée, les recharges** : `src/shared/Items.luau`.
- **Rendre le combat plus ou moins rapide** : `src/shared/CombatConfig.luau` (temps de remise à zéro du combo, PvP on/off...).
- **Changer la vie des mannequins** : `src/server/World/DummyService.luau` (`DUMMY_HEALTH`).

### Ajouter une nouvelle pièce d'équipement
Ajoute une ligne dans `src/shared/Balance/Gear.luau`, par exemple :
```lua
{ Id = "CoralBlade", Name = "Lame de corail", Slot = "Sword", Power = 1.2, Moveset = "Cutlass", Visual = "Cutlass", Drop = true },
```
C'est tout : elle peut tomber des coffres. `Moveset` choisit le jeu de coups (dans `Items.luau`).
Pour un **nouveau jeu de coups**, copie le bloc `Items.Cutlass = { ... }` dans `Items.luau`.

---

## 3 bis. Le système d'équipement

L'équipement représente la plus grosse part de la puissance (GDD section 8). Tout ce qui suit est **décidé par le serveur** : le client ne peut ni créer d'objet, ni choisir le résultat d'une amélioration.

**Comment tester (dans Studio)**
1. Lance Play. Tu commences avec un *Sabre rouillé*, des *Bandages de cuir*, 300 or et 30 minerai.
2. Appuie sur `I` : le sac s'ouvre. Clique sur une pièce pour voir ses statistiques.
3. Bats un mannequin : tu gagnes de l'or, du minerai, et 35 % de chances d'obtenir une pièce.
4. Dans Studio seulement, deux boutons **Coffre (test)** et **+Or (test)** donnent du butin tout de suite.

**Ce qui existe**
- **9 emplacements** : Épée, Arme à feu, Gants, Chapeau, Manteau, Bottes, Bague, Collier, Talisman. L'arme à feu et le talisman affichent « bientôt » (pas encore d'objets).
- **6 raretés** avec les chances du GDD (Commun 50 % … Mythique 0,2 %). Après 40 coffres sans Légendaire, le suivant en donne un.
- **Statistique principale** selon l'emplacement, qui grandit avec le niveau d'objet, la rareté et l'amélioration (+5 % par palier).
- **Affixes** tirés au hasard (0 à 4 selon la rareté) : critique, vol de vie, recharge, PV max, dégâts de fruit, vitesse, gain d'or...
- **Forge** : amélioration +1 à +10 avec or et minerai. Réussite garantie jusqu'à +5, puis 80 % → 40 %. Un échec ne détruit **jamais** l'objet et ajoute +10 % de chance à l'essai suivant.
- **Démantèlement** : transforme une pièce inutile en or et minerai (deux clics pour confirmer).
- **Sauvegarde** avec ProfileStore : tout est gardé entre deux parties.

**Comment l'équipement change le combat** (`server/Combat/Damage.luau`)
```
Dégâts = Base × (1 + bonus de la famille) × critique × (1 − réduction de la cible, max 60 %)
```
Le sabre profite des *Dégâts de lame*, les poings des *Dégâts de style*, le fruit des *Dégâts de fruit*. Critique de base : 5 % de chance, 150 % des dégâts. Les PV max et la vitesse sont appliqués au personnage, la recharge des compétences est réduite côté serveur.

**Tester la vraie sauvegarde**
Sans réglage, Studio utilise une fausse sauvegarde qui s'efface à la fin du test (message ProfileStore dans Output, c'est normal). Pour garder tes objets entre deux tests : **File → Publish to Roblox**, puis **Game Settings → Security → Enable Studio Access to API Services**.

**Où changer les chiffres** : tout est dans `src/shared/Balance/` (raretés, emplacements, statistiques, coûts de la forge, butin des mannequins).

### Créer un modèle 3D par IA
Le dossier `tools/asset-pipeline` transforme une phrase en modèle 3D dans le jeu (Meshy, puis Roblox).
Guide pas à pas : [tools/asset-pipeline/README.md](tools/asset-pipeline/README.md).

---

## 4. Comment c'est organisé

```
src/
├── shared/                  Lu par le serveur ET le client
│   ├── Items.luau           Jeux de coups des armes, fruits et compétences (les chiffres)
│   ├── CombatConfig.luau    Réglages globaux du combat
│   ├── Balance/             Équilibrage de l'équipement : Rarities, Slots, Stats, Gear, Forge, Loot
│   └── Gear/GearItem        Calcul des statistiques d'une pièce et du total porté
├── server/                  Ne tourne QUE sur le serveur (le joueur ne peut pas le modifier)
│   ├── init.server.luau     Démarre tout
│   ├── Combat/
│   │   ├── CombatService    Reçoit les demandes d'attaque et les vérifie
│   │   ├── HitQuery         Trouve qui est touché
│   │   ├── Damage           Seul endroit qui enlève de la vie (futur : armure, haki...)
│   │   ├── Skills           Fonctionnement des compétences (projectile, ruée, explosion)
│   │   └── Fx               Envoie les effets visuels aux joueurs
│   ├── Data/
│   │   └── DataService      Sauvegarde des joueurs (ProfileStore)
│   ├── Equipment/
│   │   ├── EquipmentService Ce que chaque joueur porte + ses statistiques (lu par le combat)
│   │   ├── InventoryService Sac, butin, équiper, forge, démantèlement (demandes du client)
│   │   ├── GearFactory      Tirage des raretés et des affixes
│   │   └── WeaponVisuals    Modèle 3D de l'arme dans la main
│   ├── Packages/
│   │   └── ProfileStore     Bibliothèque de sauvegarde (ne pas modifier)
│   └── World/
│       └── DummyService     Mannequins d'entraînement
└── client/                  Tourne sur l'ordinateur du joueur
    ├── init.client.luau     Démarre tout
    ├── InputController      Touches et souris
    ├── FxController         Effets visuels (chiffres de dégâts, explosions...)
    ├── ClientState          Ce que le joueur sait de son équipement
    ├── Hud                  Interface en bas de l'écran
    └── InventoryUi          Fenêtre du sac (touche I)
```

**Pourquoi c'est découpé comme ça :** le système d'équipement sera très développé. Toutes les statistiques passent par `EquipmentService.GetStats()` et tous les dégâts par `Damage.Apply()`. Ajouter des armures, accessoires ou améliorations se fera là, sans réécrire le combat.

### L'anti-triche en 3 règles
1. Le client **demande** seulement (« je veux attaquer », « je lance Z vers ce point »). Il n'envoie jamais de dégâts.
2. Le serveur vérifie la **cadence** (recharges, temps entre deux coups), que la compétence appartient bien à ton équipement, et limite le nombre de requêtes par seconde.
3. Les zones touchées sont calculées avec la **position du personnage sur le serveur**, et les projectiles sont simulés par le serveur.

### Le choix « pas d'annulation »
Être touché ne modifie jamais ton état d'attaque : seul ton propre coup t'occupe pendant quelques dixièmes de seconde. Le recul existe, mais tu gardes le contrôle et tu peux attaquer pendant ce temps. Réglage : `HitStun = 0` dans `CombatConfig.luau`.

---

## 5. Problèmes fréquents

| Problème | Solution |
|---|---|
| `rokit` ou `rojo` « n'est pas reconnu » | Ferme et rouvre VS Code (ou redémarre le PC) après l'installation. |
| Le bouton Rojo n'apparaît pas dans Studio | Relance `rojo plugin install`, puis redémarre Studio. |
| Rojo ne se connecte pas | Vérifie que `rojo serve` tourne toujours dans le terminal, et que le port affiché est `34872`. |
| Mes changements n'apparaissent pas | Arrête le mode Play, enregistre le fichier dans VS Code, puis relance Play. |
| Erreur rouge dans la fenêtre **Output** | Copie le message et envoie-le : il indique le fichier et la ligne. |

---

## 6. Prochaines étapes prévues
- Animations des coups (créées dans l'éditeur d'animation de Studio).
- Contrôles mobile et manette.
- Équipement : sets (2 et 4 pièces), effets uniques des Légendaires/Mythiques, reforge, gemmes, fabrication, apparence séparée.
- Système de niveau du joueur (pour l'instant tout le monde est niveau 1, donc les pièces vont jusqu'au niveau 11).
- Ennemis avec IA, puis quêtes et île de départ.
