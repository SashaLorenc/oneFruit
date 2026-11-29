# Pipeline 3D par IA : du texte au modèle dans le jeu

Tu écris une description (« un sabre de pirate... »), et une seule commande fait le reste :

```
assets.json ──► Meshy (IA) ──► Blender (nettoyage, facultatif) ──► Roblox (envoi) ──► jeu
  ta phrase      modèle 3D       moins de triangles, origine        Open Cloud       src/shared/AssetIds.luau
                 + texture       en bas, un seul objet              Assets API       (identifiant écrit tout seul)
```

Dans le jeu, `src/server/Assets/ModelLibrary.luau` charge le modèle au démarrage du serveur, le redresse,
le met à la bonne taille et le place dans la main. Si le modèle n'existe pas encore (ou ne se charge pas),
le jeu garde l'ancien sabre en blocs : rien ne casse.

---

## 1. Installer Python (une seule fois, 3 minutes)

1. Va sur <https://www.python.org/downloads/> et clique sur le gros bouton **Download Python**.
2. Lance l'installateur. **Important : coche la case « Add python.exe to PATH »** en bas de la première fenêtre,
   puis clique sur **Install Now**.
3. Ferme puis rouvre VS Code. Dans le terminal, tape `python --version` : tu dois voir `Python 3.x`.

Aucune autre bibliothèque obligatoire. Conseillé sur Windows (évite les soucis de certificats avec un antivirus) :

```
py -m pip install truststore
```

> Si `python` n'est pas reconnu, utilise `py` à la place dans toutes les commandes.

## 2. Créer ta clé Meshy (le générateur 3D)

L'API de Meshy demande un abonnement payant : **Pro à 20 $/mois** (1 000 crédits par mois, ou 12 $/mois si tu paies l'année).

1. Va sur <https://www.meshy.ai> et crée un compte (bouton **Sign up**, tu peux utiliser Google).
2. Va sur la page **Pricing** et prends l'offre **Pro**.
3. Ouvre <https://www.meshy.ai/settings/api> (ou : ton avatar en haut à droite → **Settings** → **API**).
4. Clique sur **Create API Key**, donne-lui un nom (ex. `jeu-pirate`) et **copie la clé** (elle commence par `msy_`).
   Elle n'est affichée qu'une fois : colle-la tout de suite à l'étape 4.

**Combien ça coûte par objet ?** Avec le modèle `latest` : 20 crédits pour la forme + 10 pour la texture = **30 crédits**,
soit environ **33 objets par mois** avec Pro. Avec `meshy-6-lite` (moins joli) : 15 crédits, environ 66 objets.
Le pipeline te **demande toujours confirmation** avant de dépenser des crédits, et ne repaie jamais un objet déjà généré.

## 3. Créer ta clé Roblox Open Cloud (pour envoyer les modèles)

C'est gratuit.

1. Va sur <https://create.roblox.com/dashboard/credentials> (connecte-toi avec le compte qui possède le jeu).
2. Onglet **API Keys** → bouton **Create API Key**.
3. **Name** : `pipeline-3d`.
4. **Access Permissions** : dans la liste **Select API System**, choisis **Assets**, puis clique **Add API System**.
   Coche les opérations **Read** et **Write**.
5. **Security** → **Accepted IP Addresses** : ajoute `0.0.0.0/0` (sinon la clé ne marche que depuis une adresse précise).
6. **Expiration** : choisis une date (par ex. dans 90 jours) ou laisse sans expiration.
7. Clique sur **Save & Generate Key**, puis **Copy Key to Clipboard**. Là aussi, colle-la tout de suite.

**Ton identifiant Roblox** : va sur ton profil Roblox, l'adresse ressemble à
`https://www.roblox.com/users/123456789/profile`. Le nombre (`123456789`) est ton identifiant.

> Le modèle doit appartenir **au même compte que le jeu**, sinon le jeu n'a pas le droit de le charger.
> Si un jour ton jeu passe dans un groupe Roblox, mets `ROBLOX_CREATOR_TYPE=group` et l'ID du groupe.

## 4. Ranger tes clés (fichier `.env`)

1. Dans VS Code, dans le dossier `tools/asset-pipeline`, fais un clic droit sur `.env.example` → **Copy**,
   puis clic droit sur le dossier → **Paste**. Renomme la copie en **`.env`** (juste `.env`, rien avant le point).
2. Ouvre `.env` et remplace les trois `colle-...-ici` par ta clé Meshy, ta clé Roblox et ton identifiant.
3. Enregistre. Ce fichier est ignoré par Git : **tes clés ne partent jamais sur GitHub**. Ne les envoie à personne.

Vérifie que tout est bon :

```
python tools/asset-pipeline/pipeline.py check
```

## 5. Générer le premier sabre

Dans le terminal de VS Code (dossier du jeu) :

```
python tools/asset-pipeline/pipeline.py make Cutlass
```

Ce qui se passe (5 à 10 minutes en tout) :

1. Il te demande confirmation (réponds `o`), puis Meshy fabrique la forme, puis la texture. Tu vois le pourcentage.
2. Si Blender est installé, il nettoie le modèle (sinon cette étape est sautée).
3. Il envoie le modèle sur ton compte Roblox.
4. Il écrit l'identifiant dans `src/shared/AssetIds.luau`.

Ensuite : `rojo serve`, connecte Studio, **Play**, touche **2** pour sortir le sabre. Dans la fenêtre **Output**,
tu dois lire `[ModelLibrary] Cutlass chargé`. Une image d'aperçu est aussi dans `tools/asset-pipeline/output/Cutlass.png`.

Si la commande s'arrête en route (coupure, fenêtre fermée), **relance la même commande** : elle reprend là où elle
en était, sans repayer ce qui est déjà fait.

**Pense à faire un commit** avec GitHub Desktop après : `assets.lock.json` et `AssetIds.luau` gardent la trace
de ce qui a été généré.

## 6. Régler le sabre dans la main

Tout se règle dans `assets.json`, section `"game"`, puis `python tools/asset-pipeline/pipeline.py ids` :

| Réglage | Effet |
|---|---|
| `length` | Taille du modèle en studs (le sabre en blocs fait environ 4,6). |
| `gripFraction` | Où la main tient le modèle : `0.1` = près du bout, `0.5` = au milieu. |
| `flip` | Mets `true` si le sabre est tenu par la lame (modèle à l'envers). |

Pas content du résultat ? Change la phrase `prompt` puis : `python tools/asset-pipeline/pipeline.py make Cutlass --force`
(ça regénère et recoûte des crédits).

## 7. Ajouter un autre objet

1. Dans `assets.json`, copie le bloc `"Cutlass": { ... }`, change le nom (ex. `"Katana"`), la phrase et les réglages.
   Le nom doit être le même que le `Visual` de l'arme dans `src/shared/Items.luau`.
2. `python tools/asset-pipeline/pipeline.py make Katana`

Écris les phrases en anglais (l'IA les comprend mieux) et précise toujours : un seul objet, « stylized low poly game
asset », la position (« standing vertically, handle at the bottom »), et « no background, no character ».

## 8. Blender (facultatif, gratuit)

Blender réduit le nombre de triangles, fusionne les morceaux et met l'origine au bon endroit. Le jeu marche sans,
mais c'est mieux pour les performances sur mobile.

1. Télécharge-le sur <https://www.blender.org/download/> et installe-le (options par défaut).
2. C'est tout : le pipeline le trouve tout seul dans `C:\Program Files\Blender Foundation\`.
   Sinon, mets son chemin dans `.env` (`BLENDER_PATH=...`).

Tu n'as pas besoin d'ouvrir Blender, le pipeline s'en sert en arrière-plan.

## Toutes les commandes

| Commande | Rôle |
|---|---|
| `python tools/asset-pipeline/pipeline.py check` | Vérifie les clés et Blender |
| `python tools/asset-pipeline/pipeline.py list` | Liste les objets et leur état |
| `python tools/asset-pipeline/pipeline.py make <Nom>` | Fait tout de bout en bout |
| `... generate <Nom>` / `clean <Nom>` / `upload <Nom>` | Une seule étape |
| `... ids` | Réécrit `AssetIds.luau` après un changement de réglage |
| option `--force` | Refait l'étape même si elle est déjà faite |
| option `--no-blender` | Saute le nettoyage |
| option `--yes` | Ne demande pas de confirmation |

Tester le pipeline sans clé ni crédit (faux serveurs) : `python -m unittest discover -s tools/asset-pipeline/tests`

## Problèmes fréquents

| Message | Solution |
|---|---|
| `python` n'est pas reconnu | Réinstalle Python en cochant **Add python.exe to PATH**, puis rouvre VS Code. |
| `CERTIFICATE_VERIFY_FAILED` / `certificate has expired` | 1) Vérifie la date et l'heure de Windows (Paramètres > Heure et langue > « Régler l'heure automatiquement » + « Synchroniser maintenant »). 2) Si tu as un antivirus, désactive son « analyse HTTPS » / « Web Shield » le temps du test. 3) Installe l'aide aux certificats : `py -m pip install truststore`, puis relance. |
| Erreur 401 | La clé est mal copiée : recopie-la en entier dans `.env`, sans espace. |
| Erreur 402 (Meshy) | Plus de crédits, ou pas d'abonnement payant. |
| Erreur 403 (Roblox) | La clé n'a pas **Assets** en **Read + Write**, ou l'adresse IP `0.0.0.0/0` manque. |
| `Impossible de charger Cutlass` dans Output | Le modèle n'appartient pas au même compte que le jeu, ou la modération Roblox ne l'a pas encore validé (attends quelques minutes). |
| Le sabre est trop gros, à l'envers ou mal tenu | Règle `length`, `flip`, `gripFraction` (section 6). |
| Le modèle n'a pas de couleurs dans le jeu | Ouvre-le dans Studio (Toolbox → Inventory → My Packages) pour vérifier, et signale-le : on passera alors par le format FBX. |
