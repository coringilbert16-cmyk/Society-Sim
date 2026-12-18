import bpy
import math
import random
from pathlib import Path
from mathutils import Vector

# Society Sim - procedural valley environment
# Run from Blender's Scripting workspace. Exports a GLB into Godot's assets folder.

random.seed(12)

# ---------- Paths ----------
try:
    SCRIPT_PATH = Path(__file__).resolve()
except NameError:
    # When run from Blender's Text Editor, __file__ may not be defined.
    text_path = next(
        (Path(t.filepath).resolve() for t in bpy.data.texts
         if t.filepath and t.name.endswith("build_valley.py")),
        None
    )
    SCRIPT_PATH = text_path

def find_repo_root(start_path):
    if not start_path:
        return None
    try:
        resolved = Path(start_path).resolve()
        # Check the file's parent and every ancestor. The repository root
        # is the folder containing project.godot.
        candidates = [resolved] + list(resolved.parents)
        for candidate in candidates:
            if (candidate / "project.godot").is_file():
                return candidate
    except (OSError, RuntimeError):
        pass
    return None

# Blender may provide a temporary __file__ such as C:\\build_valley.py.004.
# If that is not inside the repository, inspect the Text datablocks for the
# actual opened script filepath before falling back to the saved .blend path.
REPO_ROOT = find_repo_root(SCRIPT_PATH) if SCRIPT_PATH else None

if REPO_ROOT is None:
    for text_block in bpy.data.texts:
        if text_block.filepath:
            REPO_ROOT = find_repo_root(text_block.filepath)
            if REPO_ROOT is not None:
                break

if REPO_ROOT is None and bpy.data.filepath:
    REPO_ROOT = find_repo_root(bpy.data.filepath)

if REPO_ROOT is None:
    detected = str(SCRIPT_PATH) if SCRIPT_PATH else "no usable script path"
    raise RuntimeError(
        "Could not find the Society-Sim project folder (the folder containing "
        "project.godot). The script path Blender reported was: " + detected +
        ". In Blender, open build_valley.py directly from your synced "
        "Society-Sim/blender/scripts folder, then run it again."
    )
EXPORT_DIR = REPO_ROOT / "assets" / "environment"
EXPORT_PATH = EXPORT_DIR / "valley.glb"
EXPORT_DIR.mkdir(parents=True, exist_ok=True)

# ---------- Clean previous generated scene ----------
COLLECTION_NAME = "SocietySim_Valley"
old = bpy.data.collections.get(COLLECTION_NAME)
if old:
    for obj in list(old.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(old)

collection = bpy.data.collections.new(COLLECTION_NAME)
bpy.context.scene.collection.children.link(collection)

def move_to_collection(obj):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    collection.objects.link(obj)
    return obj

def material(name, color, roughness=1.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
    return mat

grass = material("Valley | meadow", (0.38, 0.62, 0.25))
high_grass = material("Valley | upland", (0.55, 0.68, 0.32))
stone = material("Mountain | slate", (0.43, 0.48, 0.50))
rock_light = material("Rock | warm grey", (0.64, 0.60, 0.48))
water = material("River | blue green", (0.20, 0.58, 0.68), 0.28)
bank = material("River | gravel bank", (0.76, 0.67, 0.46))
bush_mat = material("Bush | leaves", (0.25, 0.48, 0.18))
berry_mat = material("Bush | berries", (0.90, 0.16, 0.25))
trunk_mat = material("Tree | trunk", (0.42, 0.27, 0.15))
pine_mat = material("Tree | foliage", (0.22, 0.43, 0.25))

def mesh_object(name, verts, faces, mat, smooth=False):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    return obj

def terrain_height(x, y):
    # Broad valley floor with mountain shoulders on both sides and a high rear ridge.
    side = 4.7 * math.exp(-((abs(x) - 10.0) / 4.0) ** 2)
    rear = 3.8 * math.exp(-((y - 17.0) / 5.0) ** 2)
    front = 1.1 * math.exp(-((y + 17.0) / 6.0) ** 2)
    variation = 0.22 * math.sin(x * 0.43 + y * 0.17) * math.cos(y * 0.31)
    return 0.2 + side + rear + front + variation

# ---------- Ground terrain ----------
verts, faces = [], []
nx, ny = 65, 65
for j in range(ny):
    y = -22.0 + 44.0 * j / (ny - 1)
    for i in range(nx):
        x = -18.0 + 36.0 * i / (nx - 1)
        verts.append((x, y, terrain_height(x, y)))
for j in range(ny - 1):
    for i in range(nx - 1):
        a = j * nx + i
        faces.append((a, a + 1, a + nx + 1, a + nx))
ground = mesh_object("Valley terrain", verts, faces, grass)
ground.data.materials.append(high_grass)
ground.data.materials.append(stone)
for poly in ground.data.polygons:
    z = sum(ground.data.vertices[k].co.z for k in poly.vertices) / len(poly.vertices)
    poly.material_index = 2 if z > 4.0 else (1 if z > 1.5 else 0)

# ---------- River ribbon winding from the rear mountain through the valley ----------
def river_x(t):
    return 1.7 * math.sin(t * 1.25) + 0.9 * math.sin(t * 2.1 + 0.6)

river_verts, river_faces = [], []
steps = 100
for i in range(steps):
    t = i / (steps - 1)
    y = 19.0 - 39.0 * t
    x = river_x(t)
    width = 0.62 + 0.12 * math.sin(t * math.pi)
    z = terrain_height(x, y) + 0.13
    river_verts.extend([(x - width, y, z), (x + width, y, z)])
for i in range(steps - 1):
    a = i * 2
    river_faces.append((a, a + 1, a + 3, a + 2))
river_obj = mesh_object("Winding river", river_verts, river_faces, water)

# Narrow gravel banks on either side, following the river.
for side_sign in (-1, 1):
    bverts, bfaces = [], []
    for i in range(steps):
        t = i / (steps - 1)
        y = 19.0 - 39.0 * t
        x = river_x(t) + side_sign * 0.88
        z = terrain_height(x, y) + 0.07
        bverts.extend([(x - 0.22, y, z), (x + 0.22, y, z)])
    for i in range(steps - 1):
        a = i * 2
        bfaces.append((a, a + 1, a + 3, a + 2))
    mesh_object("Gravel riverbank", bverts, bfaces, bank)

# ---------- Low-poly props ----------
def ico(name, location, scale, mat, subdivisions=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=location)
    obj = move_to_collection(bpy.context.object)
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    return obj

def cylinder(name, location, radius, depth, mat, vertices=7):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = move_to_collection(bpy.context.object)
    obj.name = name
    obj.data.materials.append(mat)
    return obj

# Rocks along the valley edges and scattered beside the water.
for i in range(34):
    x = random.choice([-1, 1]) * random.uniform(5.5, 15.5)
    y = random.uniform(-19, 19)
    z = terrain_height(x, y)
    ico("Low-poly boulder", (x, y, z + 0.35), (random.uniform(0.35, 0.8), random.uniform(0.35, 0.75), random.uniform(0.35, 0.85)), rock_light)

# Small stylized conifers, kept mostly to the valley margins.
for i in range(22):
    x = random.choice([-1, 1]) * random.uniform(4.5, 13.5)
    y = random.uniform(-18, 18)
    z = terrain_height(x, y)
    h = random.uniform(1.7, 2.8)
    cylinder("Tree trunk", (x, y, z + 0.45), 0.16, 0.9, trunk_mat, 6)
    for tier in range(3):
        bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=0.85 - tier * 0.16, radius2=0.05, depth=h * 0.48, location=(x, y, z + 0.8 + tier * h * 0.25))
        tree = move_to_collection(bpy.context.object)
        tree.name = "Simple conifer"
        tree.data.materials.append(pine_mat)

# Berry bushes: visible starter food source, distributed on accessible meadow.
for i in range(26):
    x = random.uniform(-5.5, 5.5)
    y = random.uniform(-17, 15)
    if abs(x - river_x((19.0 - y) / 39.0)) < 1.8:
        x += 2.4 if x >= 0 else -2.4
    z = terrain_height(x, y)
    ico("Berry bush", (x, y, z + 0.42), (0.62, 0.48, 0.48), bush_mat, 2)
    for b in range(5):
        angle = random.random() * math.tau
        radius = random.uniform(0.18, 0.42)
        bx = x + math.cos(angle) * radius
        by = y + math.sin(angle) * radius
        bz = z + random.uniform(0.48, 0.78)
        ico("Visible berry", (bx, by, bz), (0.105, 0.105, 0.105), berry_mat, 2)

# ---------- Preview camera and lighting (not exported) ----------
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 480
scene.render.resolution_y = 270
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = False
scene.world.color = (0.62, 0.72, 0.82)
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "Medium High Contrast"
scene.view_settings.exposure = 0.5
scene.view_settings.gamma = 1.0

bpy.ops.object.camera_add(location=(27, -34, 29))
camera = bpy.context.object
camera.name = "Valley preview camera"
camera.rotation_euler = (Vector((0, 0, 2.4)) - camera.location).to_track_quat("-Z", "Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 49
scene.camera = camera

bpy.ops.object.light_add(type="SUN", location=(0, -4, 27))
light = bpy.context.object
light.name = "Valley preview light"
light.data.energy = 2.0
light.data.angle = math.radians(18)
light.rotation_euler = (Vector((0, 0, 0)) - light.location).to_track_quat("-Z", "Y").to_euler()

# ---------- Export generated environment meshes to Godot ----------
bpy.ops.object.select_all(action="DESELECT")
export_objects = [o for o in collection.objects if o.type == "MESH"]
for obj in export_objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = export_objects[0] if export_objects else None

bpy.ops.export_scene.gltf(
    filepath=str(EXPORT_PATH),
    export_format="GLB",
    use_selection=True,
    export_apply=True
)

print("Society Sim valley exported to:", EXPORT_PATH)
