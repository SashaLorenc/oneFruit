"""
Nettoyage automatique d'un modèle généré par IA, lancé par pipeline.py :
    blender --background --factory-startup --python blender_cleanup.py -- entree.glb sortie.glb --max-tris 4000

Ce que fait le script :
  1. importe le .glb et supprime caméras, lumières et objets vides
  2. fusionne tous les morceaux en un seul objet et applique rotation/échelle
  3. soude les sommets en double et recalcule les normales
  4. réduit le nombre de triangles si le modèle dépasse --max-tris
  5. met le point d'origine en bas au centre, puis exporte en .glb (textures incluses)

Tu n'as pas besoin d'ouvrir Blender : le pipeline s'en sert en arrière-plan.
"""

import sys

import bpy  # fourni par Blender


def log(msg):
    print(f"[cleanup] {msg}", flush=True)


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) < 2:
        raise SystemExit("usage : -- entree.glb sortie.glb [--max-tris N]")
    max_tris = 5000
    if "--max-tris" in argv:
        max_tris = int(argv[argv.index("--max-tris") + 1])
    return argv[0], argv[1], max_tris


def triangle_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def main():
    src, dst, max_tris = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise SystemExit("aucun maillage dans le fichier")
    log(f"{len(meshes)} morceau(x) importé(s)")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.parent = None
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    before = triangle_count(obj)
    if before > max_tris:
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = max(0.02, max_tris / before)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    log(f"triangles : {before} -> {triangle_count(obj)} (max {max_tris})")

    # Origine en bas au centre : la poignée d'un sabre vertical se retrouve à 0
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    offset = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
    for v in obj.data.vertices:
        v.co.x -= offset[0]
        v.co.y -= offset[1]
        v.co.z -= offset[2]
    obj.location = (0, 0, 0)
    log(f"taille : {max(xs) - min(xs):.2f} x {max(ys) - min(ys):.2f} x {max(zs) - min(zs):.2f}")

    obj.name = "Model"
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=False)
    log(f"exporté : {dst}")


main()
