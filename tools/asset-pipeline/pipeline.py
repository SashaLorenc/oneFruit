#!/usr/bin/env python3
"""
Pipeline 3D automatique : texte -> modèle 3D (Meshy) -> nettoyage (Blender, facultatif)
-> envoi sur Roblox (Open Cloud) -> identifiant écrit dans le jeu (src/shared/AssetIds.luau).

Utilisation (depuis le dossier du jeu) :
    python tools/asset-pipeline/pipeline.py check          vérifie la configuration
    python tools/asset-pipeline/pipeline.py list           liste le catalogue et l'état de chaque modèle
    python tools/asset-pipeline/pipeline.py make Cutlass   fait tout, de bout en bout

Étapes séparées (utile pour refaire une seule étape) :
    generate <Id>   génère le modèle avec Meshy et le télécharge
    clean <Id>      nettoie le modèle avec Blender
    upload <Id>     envoie le modèle sur Roblox
    ids             réécrit src/shared/AssetIds.luau

Options :
    --force         refait l'étape même si elle est déjà faite (coûte des crédits pour generate)
    --yes           ne demande pas de confirmation avant de dépenser des crédits
    --no-blender    saute le nettoyage Blender

Aucune installation de bibliothèque nécessaire : uniquement Python 3.9+.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import shutil
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
CATALOG_FILE = HERE / "assets.json"
LOCK_FILE = HERE / "assets.lock.json"
ENV_FILE = HERE / ".env"
OUTPUT_DIR = HERE / "output"
BLENDER_SCRIPT = HERE / "blender_cleanup.py"
LUAU_IDS_FILE = REPO / "src" / "shared" / "AssetIds.luau"

# Sur Windows, si le paquet « truststore » est installé (py -m pip install truststore),
# Python vérifie les certificats HTTPS avec le magasin de Windows lui-même, comme ton
# navigateur. Utile si un antivirus ou un proxy inspecte les connexions HTTPS.
# La vérification reste toujours ACTIVE : elle n'est jamais désactivée.
try:
    import truststore  # type: ignore

    truststore.inject_into_ssl()
    TRUSTSTORE = True
except ImportError:
    TRUSTSTORE = False

POLL_SECONDS = float(os.environ.get("PIPELINE_POLL_SECONDS", "10"))
MESHY_TIMEOUT = 30 * 60
ROBLOX_TIMEOUT = 10 * 60


class PipelineError(Exception):
    pass


# --------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------

def load_env() -> dict[str, str]:
    """Lit tools/asset-pipeline/.env (KEY=valeur) puis les variables d'environnement."""
    values: dict[str, str] = {}
    if ENV_FILE.exists():
        for raw in ENV_FILE.read_text(encoding="utf-8-sig").splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip().strip('"').strip("'")
    for key, value in os.environ.items():
        if key.startswith(("MESHY_", "ROBLOX_", "BLENDER_")):
            values[key] = value
    return values


def require(env: dict[str, str], key: str, help_text: str) -> str:
    value = env.get(key, "")
    if not value or value.startswith("colle-"):
        raise PipelineError(f"{key} manquant dans tools/asset-pipeline/.env. {help_text}")
    return value


def meshy_base(env):
    return env.get("MESHY_BASE_URL", "https://api.meshy.ai").rstrip("/")


def roblox_base(env):
    return env.get("ROBLOX_BASE_URL", "https://apis.roblox.com").rstrip("/")


def load_catalog() -> dict:
    data = json.loads(CATALOG_FILE.read_text(encoding="utf-8"))
    return data["assets"]


def load_lock() -> dict:
    if LOCK_FILE.exists():
        return json.loads(LOCK_FILE.read_text(encoding="utf-8"))
    return {}


def save_lock(lock: dict) -> None:
    LOCK_FILE.write_text(json.dumps(lock, indent=2, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")


def get_spec(asset_id: str) -> dict:
    catalog = load_catalog()
    if asset_id not in catalog:
        names = ", ".join(sorted(catalog)) or "(vide)"
        raise PipelineError(f"« {asset_id} » n'est pas dans assets.json. Modèles connus : {names}")
    return catalog[asset_id]


# --------------------------------------------------------------------------
# HTTP (bibliothèque standard uniquement)
# --------------------------------------------------------------------------

def http(method: str, url: str, headers: dict | None = None, body: bytes | None = None,
         retries: int = 4) -> bytes:
    headers = dict(headers or {})
    headers.setdefault("User-Agent", "asset-pipeline/1.0")
    delay = 3.0
    for attempt in range(retries + 1):
        req = urllib.request.Request(url, data=body, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=120) as resp:
                return resp.read()
        except urllib.error.HTTPError as err:
            detail = err.read().decode("utf-8", "replace")[:600]
            if err.code in (429, 500, 502, 503, 504) and attempt < retries:
                print(f"   ... serveur occupé ({err.code}), nouvel essai dans {delay:.0f} s")
                time.sleep(delay)
                delay *= 2
                continue
            raise PipelineError(explain_http_error(url, err.code, detail)) from None
        except urllib.error.URLError as err:
            if isinstance(err.reason, ssl.SSLCertVerificationError):
                raise PipelineError(explain_certificate_error(url, err.reason)) from None
            if attempt < retries:
                print(f"   ... problème réseau ({err.reason}), nouvel essai dans {delay:.0f} s")
                time.sleep(delay)
                delay *= 2
                continue
            raise PipelineError(f"Impossible de joindre {url} : {err.reason}. Vérifie ta connexion Internet.") from None
    raise PipelineError(f"Échec de la requête {url}")


def explain_certificate_error(url: str, reason: ssl.SSLCertVerificationError) -> str:
    now = time.strftime("%d/%m/%Y %H:%M")
    host = url.split("/")[2]
    text = (f"Connexion sécurisée refusée vers {host} : {reason.verify_message or reason}.\n"
            f"   Ton ordinateur pense qu'on est le {now}.\n"
            "   1. Si cette date ou cette heure est fausse : Paramètres Windows > Heure et langue >\n"
            "      Date et heure > active « Régler l'heure automatiquement » puis « Synchroniser maintenant ».\n"
            "   2. Si tu as un antivirus (Avast, AVG, Kaspersky, Bitdefender, ESET...) : désactive son\n"
            "      « analyse HTTPS » / « Web Shield » quelques minutes, ou ajoute Python en exception.\n")
    if not TRUSTSTORE:
        text += ("   3. Puis installe l'aide aux certificats Windows et relance :\n"
                 "      py -m pip install truststore\n")
    return text + "   Ne désactive jamais la vérification des certificats : elle protège tes clés."


def explain_http_error(url: str, code: int, detail: str) -> str:
    hints = {
        400: "La requête est refusée (paramètre invalide).",
        401: "Clé API refusée : vérifie qu'elle est bien copiée en entier dans .env.",
        402: "Plus assez de crédits (ou abonnement gratuit : l'API Meshy demande un abonnement payant).",
        403: "Accès refusé : la clé n'a pas les bonnes permissions (Roblox : « assets » en lecture ET écriture), "
             "ou le texte a été bloqué par la modération.",
        404: "Introuvable : identifiant incorrect.",
    }
    return f"Erreur {code} sur {url}\n   {hints.get(code, '')}\n   Détail du serveur : {detail}"


def http_json(method: str, url: str, headers: dict | None = None, payload: dict | None = None) -> dict:
    headers = dict(headers or {})
    body = None
    if payload is not None:
        body = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    raw = http(method, url, headers, body)
    return json.loads(raw.decode("utf-8")) if raw else {}


def multipart(fields: dict[str, str], file_field: str, filename: str, content_type: str,
              data: bytes) -> tuple[bytes, str]:
    boundary = "----pipeline" + uuid.uuid4().hex
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode("utf-8"))
    parts.append(
        (f'--{boundary}\r\nContent-Disposition: form-data; name="{file_field}"; filename="{filename}"\r\n'
         f"Content-Type: {content_type}\r\n\r\n").encode("utf-8"))
    parts.append(data)
    parts.append(f"\r\n--{boundary}--\r\n".encode("utf-8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def confirm(question: str, assume_yes: bool) -> bool:
    if assume_yes:
        return True
    try:
        answer = input(f"{question} [o/N] ").strip().lower()
    except EOFError:
        return False
    return answer in ("o", "oui", "y", "yes")


# --------------------------------------------------------------------------
# Étape 1 : génération avec Meshy
# --------------------------------------------------------------------------

def meshy_headers(env):
    key = require(env, "MESHY_API_KEY", "Crée une clé sur https://www.meshy.ai/settings/api (voir README).")
    return {"Authorization": f"Bearer {key}"}


def meshy_wait(env, task_id: str, label: str) -> dict:
    url = f"{meshy_base(env)}/openapi/v2/text-to-3d/{task_id}"
    start = time.time()
    last = -1
    while True:
        task = http_json("GET", url, meshy_headers(env))
        status = task.get("status")
        progress = task.get("progress", 0)
        if progress != last:
            print(f"   {label} : {status} {progress} %")
            last = progress
        if status == "SUCCEEDED":
            return task
        if status in ("FAILED", "CANCELED"):
            err = (task.get("task_error") or {}).get("message", "aucun détail")
            raise PipelineError(f"Meshy a échoué ({status}) : {err}")
        if time.time() - start > MESHY_TIMEOUT:
            raise PipelineError(f"Meshy n'a pas fini après {MESHY_TIMEOUT // 60} minutes (tâche {task_id}). "
                                "Relance la même commande plus tard : elle reprendra là où elle s'est arrêtée.")
        time.sleep(POLL_SECONDS)


def step_generate(asset_id: str, env: dict, force: bool, assume_yes: bool) -> None:
    spec = get_spec(asset_id)
    lock = load_lock()
    entry = lock.setdefault(asset_id, {})
    if entry.get("modelFile") and (HERE / entry["modelFile"]).exists() and not force:
        print(f"1. Génération : déjà faite ({entry['modelFile']}). --force pour refaire.")
        return
    if force:
        for key in ("previewTaskId", "refineTaskId", "modelFile", "cleanFile", "robloxAssetId"):
            entry.pop(key, None)

    headers = meshy_headers(env)
    base = f"{meshy_base(env)}/openapi/v2/text-to-3d"

    if not entry.get("previewTaskId"):
        if not confirm(f"1. Générer « {spec['displayName']} » avec Meshy ? (forme + texture, consomme des crédits)",
                       assume_yes):
            raise PipelineError("Annulé : aucun crédit dépensé.")
        payload = {
            "mode": "preview",
            "prompt": spec["prompt"][:800],
            "ai_model": env.get("MESHY_AI_MODEL", "latest"),
            "should_remesh": True,
            "topology": "triangle",
            "target_polycount": int(spec.get("targetPolycount", 5000)),
            "target_formats": ["glb", "fbx"],
            "auto_size": True,
            "origin_at": "bottom",
        }
        entry["previewTaskId"] = http_json("POST", base, headers, payload)["result"]
        save_lock(lock)
        print(f"1. Forme demandée à Meshy (tâche {entry['previewTaskId']})")
    meshy_wait(env, entry["previewTaskId"], "forme")

    if not entry.get("refineTaskId"):
        payload = {
            "mode": "refine",
            "preview_task_id": entry["previewTaskId"],
            "enable_pbr": False,
            "target_formats": ["glb", "fbx"],
        }
        if spec.get("texturePrompt"):
            payload["texture_prompt"] = spec["texturePrompt"][:800]
        entry["refineTaskId"] = http_json("POST", base, headers, payload)["result"]
        save_lock(lock)
        print(f"   Texture demandée à Meshy (tâche {entry['refineTaskId']})")
    task = meshy_wait(env, entry["refineTaskId"], "texture")

    url = (task.get("model_urls") or {}).get("glb")
    if not url:
        raise PipelineError("Meshy n'a pas renvoyé de fichier .glb.")
    OUTPUT_DIR.mkdir(exist_ok=True)
    target = OUTPUT_DIR / f"{asset_id}.glb"
    # Lien signé : on n'envoie PAS la clé Meshy à ce serveur de fichiers.
    target.write_bytes(http("GET", url))
    thumb = task.get("thumbnail_url")
    if thumb:
        try:
            (OUTPUT_DIR / f"{asset_id}.png").write_bytes(http("GET", thumb, retries=1))
        except PipelineError:
            pass
    entry["modelFile"] = target.relative_to(HERE).as_posix()
    entry["meshyCredits"] = task.get("consumed_credits")
    entry.pop("cleanFile", None)
    save_lock(lock)
    print(f"   Modèle téléchargé : {target}")


# --------------------------------------------------------------------------
# Étape 2 : nettoyage avec Blender (facultatif)
# --------------------------------------------------------------------------

def find_blender(env) -> str | None:
    if env.get("BLENDER_PATH"):
        return env["BLENDER_PATH"] if Path(env["BLENDER_PATH"]).exists() else None
    found = shutil.which("blender")
    if found:
        return found
    candidates = sorted(glob.glob(r"C:\Program Files\Blender Foundation\Blender*\blender.exe"), reverse=True)
    candidates += ["/Applications/Blender.app/Contents/MacOS/Blender"]
    for path in candidates:
        if Path(path).exists():
            return path
    return None


def step_clean(asset_id: str, env: dict, force: bool, skip: bool) -> None:
    spec = get_spec(asset_id)
    lock = load_lock()
    entry = lock.setdefault(asset_id, {})
    source = entry.get("modelFile")
    if not source or not (HERE / source).exists():
        raise PipelineError("Pas encore de modèle : lance d'abord « generate ».")
    if skip:
        print("2. Nettoyage Blender : sauté (--no-blender).")
        return
    if entry.get("cleanFile") and (HERE / entry["cleanFile"]).exists() and not force:
        print(f"2. Nettoyage : déjà fait ({entry['cleanFile']}).")
        return
    blender = find_blender(env)
    if not blender:
        print("2. Nettoyage Blender : Blender introuvable, étape sautée (le modèle Meshy est utilisé tel quel).")
        return
    target = OUTPUT_DIR / f"{asset_id}.clean.glb"
    cmd = [blender, "--background", "--factory-startup", "--python", str(BLENDER_SCRIPT), "--",
           str(HERE / source), str(target), "--max-tris", str(int(spec.get("targetPolycount", 5000)))]
    print("2. Nettoyage avec Blender...")
    result = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    for line in result.stdout.splitlines():
        if line.startswith("[cleanup]"):
            print("   " + line)
    if result.returncode != 0 or not target.exists():
        tail = "\n".join((result.stdout + result.stderr).splitlines()[-15:])
        raise PipelineError(f"Blender a échoué. Fin du journal :\n{tail}")
    entry["cleanFile"] = target.relative_to(HERE).as_posix()
    entry.pop("robloxAssetId", None)
    save_lock(lock)
    print(f"   Modèle nettoyé : {target}")


# --------------------------------------------------------------------------
# Étape 3 : envoi sur Roblox (Open Cloud Assets API)
# --------------------------------------------------------------------------

def roblox_headers(env):
    key = require(env, "ROBLOX_API_KEY", "Crée une clé sur https://create.roblox.com/dashboard/credentials (voir README).")
    return {"x-api-key": key}


def roblox_creator(env) -> dict:
    creator_id = require(env, "ROBLOX_CREATOR_ID", "Mets ton identifiant Roblox (le nombre dans l'adresse de ton profil).")
    kind = env.get("ROBLOX_CREATOR_TYPE", "user").lower()
    if not creator_id.isdigit():
        raise PipelineError("ROBLOX_CREATOR_ID doit être un nombre (ex. 123456789).")
    return {"groupId": creator_id} if kind == "group" else {"userId": creator_id}


CONTENT_TYPES = {".glb": "model/gltf-binary", ".fbx": "model/fbx", ".gltf": "model/gltf+json"}


def step_upload(asset_id: str, env: dict, force: bool) -> None:
    spec = get_spec(asset_id)
    lock = load_lock()
    entry = lock.setdefault(asset_id, {})
    if entry.get("robloxAssetId") and not force:
        print(f"3. Envoi Roblox : déjà fait (asset {entry['robloxAssetId']}).")
        return
    rel = entry.get("cleanFile") or entry.get("modelFile")
    if not rel or not (HERE / rel).exists():
        raise PipelineError("Pas de modèle à envoyer : lance d'abord « generate ».")
    path = HERE / rel
    data = path.read_bytes()
    if len(data) > 20 * 1024 * 1024:
        raise PipelineError(f"{path.name} fait plus de 20 Mo (limite Roblox). Baisse targetPolycount dans assets.json.")

    headers = roblox_headers(env)
    request = {
        "assetType": "Model",
        "displayName": spec["displayName"][:50],
        "description": f"Généré automatiquement ({asset_id})",
        "creationContext": {"creator": roblox_creator(env)},
    }
    body, ctype = multipart({"request": json.dumps(request)}, "fileContent", path.name,
                            CONTENT_TYPES.get(path.suffix.lower(), "application/octet-stream"), data)
    headers["Content-Type"] = ctype
    print(f"3. Envoi de {path.name} sur Roblox...")
    raw = http("POST", f"{roblox_base(env)}/assets/v1/assets", headers, body, retries=2)
    op = json.loads(raw.decode("utf-8"))
    op_path = op.get("path") or ""
    if not op_path:
        raise PipelineError(f"Réponse Roblox inattendue : {op}")

    start = time.time()
    result = op
    while not result.get("done"):
        if time.time() - start > ROBLOX_TIMEOUT:
            raise PipelineError(f"Roblox traite toujours le fichier ({op_path}). Réessaie « upload » plus tard.")
        time.sleep(POLL_SECONDS / 2)
        result = http_json("GET", f"{roblox_base(env)}/assets/v1/{op_path}", roblox_headers(env))
        print("   ... Roblox traite le modèle")
    if "error" in result or "response" not in result:
        raise PipelineError(f"Roblox a refusé le modèle : {json.dumps(result.get('error') or result, ensure_ascii=False)}")
    response = result["response"]
    asset = int(response["assetId"])
    entry["robloxAssetId"] = asset
    entry["moderation"] = (response.get("moderationResult") or {}).get("moderationState")
    save_lock(lock)
    print(f"   Modèle en ligne : asset {asset} (modération : {entry['moderation'] or 'inconnue'})")


# --------------------------------------------------------------------------
# Étape 4 : écrire les identifiants dans le jeu
# --------------------------------------------------------------------------

def luau_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def luau_number(value) -> str:
    return repr(float(value)) if isinstance(value, float) else str(int(value))


def step_write_ids() -> Path:
    catalog = load_catalog()
    lock = load_lock()
    lines = [
        "--!strict",
        "-- FICHIER GÉNÉRÉ par tools/asset-pipeline/pipeline.py : ne pas modifier à la main.",
        "-- Pour régler la taille ou la prise en main d'un modèle, change « game » dans",
        "-- tools/asset-pipeline/assets.json puis lance : python tools/asset-pipeline/pipeline.py ids",
        "",
        "export type ModelAsset = {",
        "\tAssetId: number, -- identifiant Roblox du modèle envoyé",
        "\tLength: number, -- taille finale en studs (plus grande dimension)",
        "\tGripFraction: number, -- position de la main le long du modèle (0 = bout, 1 = autre bout)",
        "\tFlip: boolean, -- true si le modèle est à l'envers (lame dans la main)",
        "}",
        "",
        "local AssetIds: { [string]: ModelAsset } = {",
    ]
    for asset_id in sorted(catalog):
        entry = lock.get(asset_id, {})
        if not entry.get("robloxAssetId"):
            continue
        game = catalog[asset_id].get("game", {})
        lines.append(f"\t[{luau_string(asset_id)}] = {{")
        lines.append(f"\t\tAssetId = {int(entry['robloxAssetId'])},")
        lines.append(f"\t\tLength = {luau_number(game.get('length', 4))},")
        lines.append(f"\t\tGripFraction = {luau_number(game.get('gripFraction', 0.1))},")
        lines.append(f"\t\tFlip = {'true' if game.get('flip') else 'false'},")
        lines.append("\t},")
    lines += ["}", "", "return AssetIds", ""]
    LUAU_IDS_FILE.write_text("\n".join(lines), encoding="utf-8")
    return LUAU_IDS_FILE


# --------------------------------------------------------------------------
# Commandes
# --------------------------------------------------------------------------

def cmd_check(env) -> int:
    ok = True
    print("Configuration :")
    for key, why in [("MESHY_API_KEY", "génération"), ("ROBLOX_API_KEY", "envoi Roblox"),
                     ("ROBLOX_CREATOR_ID", "propriétaire des modèles")]:
        present = bool(env.get(key)) and not env.get(key, "").startswith("colle-")
        ok &= present
        print(f"  {'OK ' if present else 'MANQUE'}  {key} ({why})")
    print(f"  {'OK ' if TRUSTSTORE else '--  '}  certificats Windows (truststore) : "
          f"{'utilisés' if TRUSTSTORE else 'non installé (facultatif)'}")
    blender = find_blender(env)
    print(f"  {'OK ' if blender else '--  '}  Blender (facultatif) : {blender or 'non trouvé, nettoyage sauté'}")
    if env.get("MESHY_API_KEY"):
        try:
            http_json("GET", f"{meshy_base(env)}/openapi/v2/text-to-3d?page_size=1", meshy_headers(env))
            print("  OK   la clé Meshy est acceptée")
        except PipelineError as err:
            ok = False
            print(f"  ERREUR clé Meshy : {err}")
    print("Tout est prêt." if ok else "Complète tools/asset-pipeline/.env (voir README).")
    return 0 if ok else 1


def cmd_list() -> int:
    catalog = load_catalog()
    lock = load_lock()
    for asset_id, spec in catalog.items():
        entry = lock.get(asset_id, {})
        state = ("en jeu (asset %s)" % entry["robloxAssetId"]) if entry.get("robloxAssetId") else \
            "généré, pas encore envoyé" if entry.get("modelFile") else "à générer"
        print(f"  {asset_id:<16} {spec['displayName']:<28} {state}")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Pipeline 3D : Meshy -> Blender -> Roblox")
    parser.add_argument("command", choices=["check", "list", "make", "generate", "clean", "upload", "ids"])
    parser.add_argument("asset", nargs="?")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--yes", action="store_true")
    parser.add_argument("--no-blender", action="store_true")
    args = parser.parse_args(argv)
    env = load_env()
    try:
        if args.command == "check":
            return cmd_check(env)
        if args.command == "list":
            return cmd_list()
        if args.command == "ids":
            print(f"Écrit : {step_write_ids()}")
            return 0
        if not args.asset:
            raise PipelineError("Indique le modèle, par exemple : python tools/asset-pipeline/pipeline.py make Cutlass")
        if args.command in ("make", "generate"):
            step_generate(args.asset, env, args.force, args.yes)
        if args.command in ("make", "clean"):
            step_clean(args.asset, env, args.force and args.command == "clean", args.no_blender)
        if args.command in ("make", "upload"):
            step_upload(args.asset, env, args.force)
        if args.command in ("make", "upload"):
            path = step_write_ids()
            print(f"4. Identifiant ajouté au jeu : {path.relative_to(REPO)}")
            print("   Rojo l'envoie dans Studio : équipe le sabre (touche 2) pour le voir.")
        return 0
    except PipelineError as err:
        print(f"\nERREUR : {err}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("\nInterrompu. Relance la même commande pour reprendre (les tâches déjà payées sont gardées).")
        return 130


if __name__ == "__main__":
    sys.exit(main())
