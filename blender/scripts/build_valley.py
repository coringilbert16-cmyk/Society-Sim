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

grass = material("Valley | vivid meadow", (0.34, 0.67, 0.24))
high_grass = material("Valley | sunlit hills", (0.62, 0.76, 0.31))
stone = material("Mountain | distant blue", (0.34, 0.53, 0.65))
rock_light = material("Rock | warm sandstone", (0.72, 0.59, 0.39))
water = material("River | turquoise", (0.08, 0.62, 0.76), 0.22)
bank = material("River | golden gravel", (0.82, 0.70, 0.43))
bush_mat = material("Bush | bright leaves", (0.25, 0.55, 0.18))
berry_mat = material("Bush | coral berries", (0.95, 0.12, 0.24))
trunk_mat = material("Tree | warm bark", (0.40, 0.23, 0.12))
pine_mat = material("Tree | emerald foliage", (0.12, 0.43, 0.28))
far_mountain = material("Mountain | far haze", (0.48, 0.68, 0.78))
mid_mountain = material("Mountain | middle distance", (0.34, 0.56, 0.62))
flower_mats = [
    material("Flowers | sunshine", (1.0, 0.78, 0.16)),
    material("Flowers | pink", (0.96, 0.30, 0.48)),
    material("Flowers | lilac", (0.62, 0.42, 0.88))
]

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
    # A broad, gently rolling basin. Mountain ridges sit well beyond the playable meadow.
    side = 13.0 * math.exp(-((abs(x) - 61.0) / 15.0) ** 2)
    rear = 8.0 * math.exp(-((y - 82.0) / 20.0) ** 2)
    rolling = 1.05 * math.sin(x * 0.055 + y * 0.025) * math.cos(y * 0.045)
    low_hills = 1.2 * math.exp(-((x - 31.0) / 17.0) ** 2 - ((y + 2.0) / 34.0) ** 2)
    low_hills += 1.0 * math.exp(-((x + 34.0) / 18.0) ** 2 - ((y - 18.0) / 30.0) ** 2)
    return 0.25 + side + rear + rolling + low_hills

# ---------- Ground terrain ----------
verts, faces = [], []
nx, ny = 105, 115
for j in range(ny):
    y = -92.0 + 190.0 * j / (ny - 1)
    for i in range(nx):
        x = -86.0 + 172.0 * i / (nx - 1)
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
    poly.material_index = 2 if z > 8.0 else (1 if z > 2.2 else 0)

# ---------- River ribbon winding from the rear mountain through the valley ----------
def river_x(t):
    # Broad S-curves create a readable river that recedes into the distance.
    return 8.0 * math.sin(t * 2.2) + 3.2 * math.sin(t * 5.0 + 0.6)

river_verts, river_faces = [], []
steps = 180
for i in range(steps):
    t = i / (steps - 1)
    y = 88.0 - 176.0 * t
    x = river_x(t)
    width = 1.35 + 0.35 * math.sin(t * math.pi)
    z = terrain_height(x, y) + 0.18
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
        y = 88.0 - 176.0 * t
        x = river_x(t) + side_sign * 1.75
        z = terrain_height(x, y) + 0.09
        bverts.extend([(x - 0.42, y, z), (x + 0.42, y, z)])
    for i in range(steps - 1):
        a = i * 2
        bfaces.append((a, a + 1, a + 3, a + 2))
    mesh_object("Gravel riverbank", bverts, bfaces, bank)

# ---------- Distant mountain layers ----------
# Long, overlapping ridgelines create scale and atmospheric depth instead of nearby walls.
def add_ridge(name, y, base_z, peaks, mat, depth):
    ridge_verts = []
    ridge_faces = []
    count = len(peaks)
    for x, peak_z in peaks:
        ridge_verts.extend([(x, y, base_z), (x, y, peak_z)])
    for i in range(count - 1):
        a = i * 2
        ridge_faces.append((a, a + 2, a + 3, a + 1))
    obj = mesh_object(name, ridge_verts, ridge_faces, mat)
    solid = obj.modifiers.new("Mountain mass", "SOLIDIFY")
    solid.thickness = depth
    return obj

# Far peaks: pale blue, lower contrast, behind the valley.
far_peaks = []
for i in range(31):
    x = -112.0 + i * 7.5
    peak = 24.0 + 13.0 * (0.5 + 0.5 * math.sin(i * 1.71)) + 4.0 * math.sin(i * 0.47)
    far_peaks.append((x, peak))
add_ridge("Far mountain skyline", 112.0, -2.0, far_peaks, far_mountain, 16.0)

# Nearer side ranges frame the basin but remain distant from the playable center.
for side in (-1, 1):
    side_peaks = []
    for i in range(25):
        y = -76.0 + i * 6.5
        peak = 10.0 + 7.0 * (0.5 + 0.5 * math.sin(i * 1.43 + side))
        side_peaks.append((y, peak))
    # Build the ridge as a vertical wall running along the valley edge.
    ridge_verts = []
    ridge_faces = []
    for y, peak in side_peaks:
        x = side * 91.0
        ridge_verts.extend([(x, y, -1.0), (x, y, peak)])
    for i in range(len(side_peaks) - 1):
        a = i * 2
        ridge_faces.append((a, a + 2, a + 3, a + 1))
    obj = mesh_object("Distant side mountain", ridge_verts, ridge_faces, mid_mountain)
    solid = obj.modifiers.new("Mountain depth", "SOLIDIFY")
    solid.thickness = 18.0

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
for i in range(65):
    x = random.choice([-1, 1]) * random.uniform(25.0, 52.0)
    y = random.uniform(-78.0, 82.0)
    z = terrain_height(x, y)
    ico("Low-poly boulder", (x, y, z + 0.35), (random.uniform(0.35, 0.8), random.uniform(0.35, 0.75), random.uniform(0.35, 0.85)), rock_light)

# Small stylized conifers, kept mostly to the valley margins.
for i in range(58):
    x = random.choice([-1, 1]) * random.uniform(18.0, 53.0)
    y = random.uniform(-78.0, 78.0)
    z = terrain_height(x, y)
    h = random.uniform(1.7, 2.8)
    cylinder("Tree trunk", (x, y, z + 0.45), 0.16, 0.9, trunk_mat, 6)
    for tier in range(3):
        bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=0.85 - tier * 0.16, radius2=0.05, depth=h * 0.48, location=(x, y, z + 0.8 + tier * h * 0.25))
        tree = move_to_collection(bpy.context.object)
        tree.name = "Simple conifer"
        tree.data.materials.append(pine_mat)

# Berry bushes: visible starter food source, distributed on accessible meadow.
for i in range(52):
    x = random.uniform(-23.0, 23.0)
    y = random.uniform(-72.0, 72.0)
    t = max(0.0, min(1.0, (88.0 - y) / 176.0))
    if abs(x - river_x(t)) < 3.2:
        x += 4.0 if x >= 0 else -4.0
    z = terrain_height(x, y)
    ico("Berry bush", (x, y, z + 0.42), (0.62, 0.48, 0.48), bush_mat, 2)
    for b in range(5):
        angle = random.random() * math.tau
        radius = random.uniform(0.18, 0.42)
        bx = x + math.cos(angle) * radius
        by = y + math.sin(angle) * radius
        bz = z + random.uniform(0.48, 0.78)
        ico("Visible berry", (bx, by, bz), (0.105, 0.105, 0.105), berry_mat, 2)

# ---------- Meadow color accents ----------
# Small flower clusters add foreground detail and a lively color rhythm.
for i in range(150):
    x = random.uniform(-25.0, 25.0)
    y = random.uniform(-75.0, 75.0)
    t = max(0.0, min(1.0, (88.0 - y) / 176.0))
    if abs(x - river_x(t)) < 4.0:
        continue
    z = terrain_height(x, y)
    flower_mat = random.choice(flower_mats)
    ico("Meadow flower", (x, y, z + 0.16), (0.10, 0.10, 0.22), flower_mat, 1)

# ---------- Preview camera and lighting (not exported) ----------
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 960
scene.render.resolution_y = 540
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = False
scene.world.color = (0.72, 0.84, 0.96)
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "Medium High Contrast"
scene.view_settings.exposure = 0.8
scene.view_settings.gamma = 1.0

bpy.ops.object.camera_add(location=(58, -82, 66))
camera = bpy.context.object
camera.name = "Valley preview camera"
camera.rotation_euler = (Vector((0, 8, 8.0)) - camera.location).to_track_quat("-Z", "Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 118
scene.camera = camera

bpy.ops.object.light_add(type="SUN", location=(-35, -25, 48))
light = bpy.context.object
light.name = "Valley preview light"
light.data.energy = 2.4
light.data.angle = math.radians(12)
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
