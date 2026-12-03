"""Build each skinned figure and its reduced mesh from the same profiles."""
import argparse
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from batch_models import EXTRA_PARENTS, MODELS, OVAL, DOME, oval
from batch_motion import actions_for
from motion import animate


OCTAGON = ((-.68, -1), (.68, -1), (1, -.60), (1, .57),
           (.67, 1), (-.67, 1), (-1, .57), (-1, -.60))
ZOMBIE = dict(skin="#aebfc5", skin_dark="#879da8", skin_light="#ccd5d5",
              hollow="#243442", fire="#80e4da", hair="#344659", fringe="#4d6371",
              coat="#53677d", lapel="#758696", lining="#404f66", pants="#414b64",
              boot="#2b334c", rope="#b89a6e", metal="#bab7a9", edge="#ddd3bc",
              rust="#945f44", grip="#54433e", ink="#282126")
ZOMBIE_VARIANTS = {
    "zombie": dict(ZOMBIE, coat="#75685e", lapel="#a18d7e", lining="#574d48",
                   pants="#5c5351", hair="#514a46", fringe="#75685c", wound="#724b48"),
    "zombie_stocky": dict(ZOMBIE, coat="#486344", lapel="#7c8a5c", lining="#364a39",
                          pants="#444d39", hair="#33433c", fringe="#58674e", ribs="#c1bb9b"),
    "zombie_hunched": ZOMBIE,
}
GIANT = dict(skin="#b9a397", skin_dark="#998389", skin_light="#d3bbaa",
             head_skin="#7d6c73", head_shadow="#63576c", scalp="#746470",
             scalp_patch="#64586b", scalp_thread="#947e85",
             hollow="#372d40", fire="#8de3d3", cloth="#78617f", cloth_light="#a086a7",
             cloth_dark="#594862", patch="#93718e", patch_cold="#57606b",
             pants="#634f6a", boot="#3e354b", wrap="#382f44", wrap_edge="#63516b",
             seam="#513f52", stitch="#766177", glow="#66bcb1", ink="#282126")


def srgb(value):
    return value / 12.92 if value < .04045 else ((value + .055) / 1.055) ** 2.4


class Figure:
    def __init__(self, name, height, palette, lod=False):
        self.name = name
        self.height = height
        self.lod = lod
        self.palette = {
            k: tuple(srgb(int(v[i:i + 2], 16) / 255) for i in (1, 3, 5)) + (1.0,)
            for k, v in palette.items()
        }
        self.vertices, self.faces, self.styles, self.weights = [], [], [], []

    def add(self, vertices, faces, colors, weights, ink=True, glow=False, smooth=True):
        start = len(self.vertices)
        self.vertices.extend(Vector(vertex) * self.height for vertex in vertices)
        self.faces.extend(tuple(start + i for i in face) for face in faces)
        self.weights.extend([{weights: 1.0}] * len(vertices) if isinstance(weights, str) else weights)
        if isinstance(colors, str):
            colors = [colors] * len(faces)
        self.styles.extend((color, ink, glow, smooth) for color in colors)

    def section(self, section):
        if self.lod and section in (OVAL, DOME):
            return oval(8 if section == OVAL else 10)
        return section

    def rings(self, rings, colors, bone, ink=True, glow=False, section=OCTAGON, smooth=True):
        """Each ring specifies center x/y, z, and x/y radii, ordered bottom to top."""
        section = self.section(section)
        vertices = [(cx + x * rx, cy + y * ry, z) for cx, cy, z, rx, ry in rings for x, y in section]
        n = len(section)
        faces = [tuple(reversed(range(n)))]
        faces.extend((r*n+i, r*n+(i+1)%n, (r+1)*n+(i+1)%n, (r+1)*n+i)
                     for r in range(len(rings) - 1) for i in range(n))
        faces.append(tuple(range(len(vertices) - n, len(vertices))))
        if not isinstance(colors, str):
            bands = [[row] * n if isinstance(row, str) else [row[i * len(row) // n] for i in range(n)]
                     for row in colors]
            colors = [bands[0][0]] + [color for band in bands for color in band] + [bands[-1][0]]
        self.add(vertices, faces, colors, bone, ink, glow, smooth)

    def bevel(self, center, radii, color, bone, *, ink=True, glow=False, section=OCTAGON):
        x, y, z = center
        rx, ry, rz = radii
        self.rings([(x, y, z-rz, rx*.68, ry*.68), (x, y, z-rz*.62, rx, ry),
                    (x, y, z+rz*.62, rx, ry), (x, y, z+rz, rx*.68, ry*.68)],
                   color, bone, ink, glow, section)

    def rounded(self, center, radii, color, bone, *, axis=None, ink=True, sides=10):
        """Three oval bands and two poles. Rotate the loft for sleeves and forearms."""
        sides = min(sides, 6) if self.lod else sides
        center = Vector(center)
        rx, ry, rz = radii
        rotation = Vector((0, 0, 1)).rotation_difference(axis.normalized()) if axis is not None else None
        vertices = [(0, 0, -rz)]
        for z, radius in ((-.65, .76), (0, 1), (.65, .76)):
            vertices.extend((x * rx * radius, y * ry * radius, z * rz) for x, y in oval(sides))
        vertices.append((0, 0, rz))
        vertices = [center + (rotation @ Vector(v) if rotation else Vector(v)) for v in vertices]
        n = sides
        faces = [(0, 1+(i+1)%n, 1+i) for i in range(n)]
        for a in (1, 1+n):
            faces.extend((a+i, a+(i+1)%n, a+n+(i+1)%n, a+n+i) for i in range(n))
        faces.extend((1+2*n+i, 1+2*n+(i+1)%n, len(vertices)-1) for i in range(n))
        self.add(vertices, faces, color, bone, ink)

    def bar(self, a, b, thickness, color, bone, *, sides=5, ink=False, glow=False):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        across = axis.cross(Vector((0, 1, 0)))
        if across.length < .1:
            across = axis.cross(Vector((0, 0, 1)))
        across.normalize()
        other = axis.cross(across)
        rim = [thickness*(across*math.cos(math.tau*i/sides) + other*math.sin(math.tau*i/sides))
               for i in range(sides)]
        vertices = [end + offset for end in (a, b) for offset in rim]
        faces = [tuple(reversed(range(sides))), tuple(range(sides, 2*sides))]
        faces += [(i, (i+1)%sides, (i+1)%sides+sides, i+sides) for i in range(sides)]
        self.add(vertices, faces, color, bone, ink, glow)

    def pocket(self, width, depth):
        # The scalloped sole runs all the way around the pocket. The center of
        # the notch stays connected through every ring, including at full stride.
        perimeter = ((0, -.43, .068), (.20, -.84, .035), (.48, -1, .008),
                     (.75, -.92, 0), (.94, -.66, .012), (1, -.24, .022),
                     (.93, .45, .013), (.73, .83, .003), (.45, .92, .014),
                     (.19, .75, .035), (0, .46, .068), (-.19, .75, .035),
                     (-.45, .92, .014), (-.73, .83, .003), (-.93, .45, .013),
                     (-1, -.24, .022), (-.94, -.66, .012), (-.75, -.92, 0),
                     (-.48, -1, .008), (-.20, -.84, .035))
        if self.lod:
            perimeter = tuple(perimeter[i] for i in (0, 2, 4, 6, 8, 10, 12, 14, 16, 18))
        vertices, weights = [], []
        n = len(perimeter)
        for layer, (radius, height, hip) in enumerate(((.72, 0, 0), (.96, .040, .05), (1, .084, .14),
                                                       (.87, .143, .56), (.65, .248, 1))):
            for x, y, sole in perimeter:
                vertices.append((x*width*radius, y*depth*radius, sole if layer == 0 else height + sole*.22))
                right = min(1, max(0, .5 + x*.92))
                weights.append({"hips": hip, "foot_r": (1-hip)*right, "foot_l": (1-hip)*(1-right)})
        # Fan the asymmetric underside into a shallow arch, with the same
        # center weight as the notch.
        vertices.append((0, 0, .062))
        weights.append({"foot_l": .5, "foot_r": .5})
        faces = [(5*n, (i+1)%n, i) for i in range(n)]
        colors = ["boot"] * n
        for row, color in enumerate(("boot", "boot", "boot", "pants")):
            faces.extend((row*n+i, row*n+(i+1)%n, (row+1)*n+(i+1)%n, (row+1)*n+i)
                         for i in range(n))
            colors += [color] * n
        faces.append(tuple(range(4*n, 5*n)))
        self.add(vertices, faces, colors + ["pants"], weights)

    def belt(self, x, y, z, rx, ry, thickness, color, steps=12):
        vertices = []
        for i in range(steps):
            azimuth = math.tau*i/steps
            for side in range(4):
                turn = math.tau*side/4
                r = math.cos(turn)*thickness
                h = math.sin(turn)*thickness
                vertices.append((x+(rx+r)*math.cos(azimuth), y+(ry+r)*math.sin(azimuth), z+h))
        faces = [(i*4+j, (i+1)%steps*4+j, (i+1)%steps*4+(j+1)%4, i*4+(j+1)%4)
                 for i in range(steps) for j in range(4)]
        self.add(vertices, faces, color, "spine", ink=False)

    def curved_patch(self, profile, points, color, *, depth=.008, glow=False, section=DOME):
        """Place painted features at the front of the actual faceted surface."""
        section = self.section(section)
        vertices = []
        for x, z in points:
            cx, cy, _, rx, ry = loft_at(profile, z)
            u = max(-.99, min(.99, (x - cx) / rx))
            front = min(v + (u - a) / (b - a) * (w - v)
                        for (a, v), (b, w) in zip(section, section[1:] + section[:1])
                        if min(a, b) <= u <= max(a, b) and abs(a - b) > 1e-6)
            vertices.append((x, cy + front * ry - depth, z))
        self.add(vertices, [tuple(range(len(points)))], color, "head",
                 ink=False, glow=glow, smooth=False)

    def finish(self, joints):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        colors = mesh.color_attributes.new(name="Palette", type="FLOAT_COLOR", domain="CORNER")
        metadata = mesh.uv_layers.new(name="Ink and fire")
        for face, (color, ink, glow, smooth) in zip(mesh.polygons, self.styles):
            face.use_smooth = smooth
            for i in face.loop_indices:
                colors.data[i].color = self.palette[color]
                metadata.data[i].uv = (.25 if ink else .75, .25 if glow else .75)
        mesh.color_attributes.active_color = colors

        geometry = bpy.data.objects.new("Figure", mesh)
        bpy.context.collection.objects.link(geometry)
        for name in joints:
            geometry.vertex_groups.new(name=name)
        for index, weights in enumerate(self.weights):
            for name, weight in weights.items():
                if weight > 0:
                    geometry.vertex_groups[name].add([index], weight, 'REPLACE')
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        return geometry


def cutlass(f, palm):
    base = Vector(palm)
    blade = Vector((.96, -.03, .28)).normalized()
    width = (Vector((.12, .10, 1)) - blade * blade.dot(Vector((.12, .10, 1)))).normalized()
    thickness = blade.cross(width)

    def at(long, up, side=0.0):
        return base + blade*long + width*up + thickness*side

    f.bar(at(-.068, 0), at(.061, 0), .016, "grip", "hand_r", sides=6, ink=True)
    f.bar(at(.055, -.054), at(.057, .046), .013, "rust", "hand_r", sides=6, ink=True)
    profile = ((.063, -.030), (.153, -.034), (.241, -.018), (.310, .017),
               (.340, .082), (.278, .051), (.192, .032), (.063, .025))
    n = len(profile)
    vertices = [at(l, u, offset) for offset in (-.011, .011) for l, u in profile]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2*n))]
    faces += [(i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n)]
    f.add(vertices, faces, ["metal", "metal"] + ["rust"]*4 + ["edge"]*3 + ["rust"], "hand_r", smooth=False)
    for side in (-.012, .012):
        f.bar(at(.066, -.014, side), at(.173, -.019, side), .006, "rust", "hand_r", sides=4)


def zombie(f):
    thin = f.name == "zombie"
    stocky = f.name == "zombie_stocky"
    hunched = f.name == "zombie_hunched"
    f.pocket(.214, .143)
    body = [(0, .018, .183, .107, .083), (-.013, .006, .237, .193, .143),
            (-.011, -.011, .327, .240, .172), (.005, -.020, .423, .224, .165),
            (.016, -.037, .508, .174, .137), (.019, -.043, .555, .103, .100)]
    if hunched:
        body[3:] = [(-.001, .052, .432, .223, .212), (.020, .067, .540, .179, .188),
                    (.028, .039, .610, .103, .121)]
    f.rings(body, ["lining", "coat", ["lapel", "coat", "coat", "coat", "lining", "lining", "coat", "coat"],
                   "coat", "coat"], "spine", section=OVAL)
    f.belt(-.011, -.006, .298, .229, .166, .012, "rope", steps=10)
    if stocky:
        for z, width in ((.431, .106), (.399, .089), (.367, .068)):
            a = on_loft(body, (-width, -.169, z), .009, f.section(OVAL))
            b = on_loft(body, (0, -.181, z-.013), .011, f.section(OVAL))
            f.bar(a, b, .008, "ribs", "spine", sides=4)
            c = on_loft(body, (width, -.169, z), .009, f.section(OVAL))
            f.bar(b, c, .008, "ribs", "spine", sides=4)
    head_start = len(f.vertices)
    crown = [(-.010, -.062, .550, .094, .101), (-.008, -.071, .587, .170, .164),
             (-.003, -.075, .650, .237, .202), (.001, -.069, .744, .265, .220),
             (.003, -.057, .839, .246, .203), (-.006, -.045, .926, .198, .166),
             (-.020, -.039, .987, .114, .107), (-.034, -.035, 1.009, .028, .039)]
    f.rings(crown, ["skin_dark", "skin", "skin", "skin",
                    ["fringe", "fringe", "hair", "hair"], "hair", "hair"],
            "head", section=DOME)
    paint_eyes(f, crown, ((-.102, .748, .057, .036), (.101, .732, .045, .031)))
    f.curved_patch(crown, [(-.092, .651), (-.019, .636), (.082, .635), (.091, .655),
                           (.026, .659), (-.084, .677)], "hollow", depth=.017)
    f.curved_patch(crown, [(-.061, .658), (-.032, .650), (-.029, .664), (-.057, .670)],
                   "edge", depth=.020)
    f.rounded((.009, -.287, .702), (.035, .026, .026), "skin_light", "head", ink=False, sides=6)
    joints = dict(root=(0, 0, 0), hips=(0, 0, .235), spine=(0, -.005, .315),
                  head=(0, -.053, .582), foot_l=(-.095, 0, .081), foot_r=(.095, 0, .081),
                  arm_l=(-.144, -.045, .465), fore_l=(-.203, -.152, .398), hand_l=(-.211, -.268, .436),
                  arm_r=(.160, -.035, .507), fore_r=(.218, -.079, .342), hand_r=(.239, -.207, .368))
    if hunched:
        pivot = Vector(joints["head"]) * f.height
        tilt = Matrix.Rotation(math.radians(-22), 3, 'Y') @ Matrix.Rotation(math.radians(10), 3, 'X')
        for i in range(head_start, len(f.vertices)):
            f.vertices[i] = pivot + tilt @ (f.vertices[i]-pivot) + Vector((-.047, -.064, -.082))*f.height
    for side in ("l", "r"):
        shoulder, elbow, palm = (Vector(joints[f"{part}_{side}"]) for part in ("arm", "fore", "hand"))
        upper, lower = elbow - shoulder, palm - elbow
        f.rounded(shoulder.lerp(elbow, .39), (.092, .088, .78 * upper.length), "coat",
                  f"arm_{side}", axis=upper, sides=8)
        if thin and side == "l":
            f.rounded(elbow, (.063, .061, .048), "wound", "arm_l", axis=upper, sides=8)
            continue
        f.rounded(elbow.lerp(palm, .46), (.066, .065, .70 * lower.length), "skin_dark",
                  f"fore_{side}", axis=lower, sides=8)
        f.rounded(palm, (.073, .068, .064), "skin", f"hand_{side}", sides=8)
    cutlass(f, joints["hand_r"])
    # The mesh changes shape around the original bind pose; the joint positions
    # and animation keys are identical for all three exports.
    if not hunched:
        for vertex in f.vertices:
            vertex.x *= .94 if thin else 1.15
            vertex.y *= .98 if thin else 1.11
            vertex.z *= 1.04 if thin else .91
    return joints


def loft_at(profile, z):
    below, above = next((a, b) for a, b in zip(profile, profile[1:]) if z <= b[2])
    blend = (z - below[2]) / (above[2] - below[2])
    return [a + (b - a) * blend for a, b in zip(below, above)]


def on_loft(profile, point, depth, section):
    x, y, z = point
    cx, cy, _, rx, ry = loft_at(profile, z)
    radial = Vector(((x - cx) / rx, (y - cy) / ry)).normalized()
    angle = math.atan2(radial.x, -radial.y)
    half_step = math.pi / len(section)
    midpoint = (math.floor(angle / (2 * half_step)) * 2 + 1) * half_step
    fit = math.cos(half_step) / math.cos(angle - midpoint)
    return Vector((cx + radial.x * (rx * fit + depth), cy + radial.y * (ry * fit + depth), z))


def paint_eyes(f, crown, eyes):
    for x, z, width, height in eyes:
        f.curved_patch(crown, [(x+u*width, z+v*height) for u, v in
                              ((-.91, -.32), (-.52, -.93), (.54, -.85), (1, .06),
                               (.65, .82), (-.57, 1))], "hollow", depth=.016)
        f.curved_patch(crown, [(x+u*width, z+v*height) for u, v in
                              ((-.27, -.21), (.25, -.25), (.35, .29), (-.18, .37))],
                       "fire", depth=.022, glow=True)


def giant(f):
    f.pocket(.264, .177)
    torso = [(0, .006, .174, .135, .112), (.010, .005, .226, .231, .172),
             (.012, -.020, .316, .305, .236), (-.005, -.032, .414, .326, .251),
             (-.014, -.023, .514, .282, .218), (.008, -.019, .583, .197, .160),
             (.013, -.023, .623, .113, .103)]
    f.rings(torso, ["cloth_dark", "cloth_dark", "cloth",
                    ["cloth", "cloth", "patch", "cloth", "cloth", "patch_cold", "cloth", "patch"],
                    "cloth", "cloth"], "spine", section=DOME)
    f.belt(.006, -.005, .268, .270, .202, .014, "cloth_dark", steps=10)
    crown = [(-.012, -.041, .613, .104, .104), (-.009, -.059, .648, .198, .166),
             (-.004, -.065, .710, .269, .209), (.006, -.061, .792, .296, .231),
             (.017, -.049, .872, .281, .217), (.028, -.036, .939, .225, .182),
             (.034, -.030, .990, .139, .126), (.035, -.028, 1.014, .041, .046)]
    f.rings(crown, ["head_shadow", "head_shadow", "head_skin", "head_skin", "scalp",
                    "scalp", "scalp"], "head", section=DOME)
    paint_eyes(f, crown, ((-.109, .780, .061, .035), (.107, .773, .043, .027)))
    f.curved_patch(crown, [(-.096, .696), (-.026, .680), (.072, .680), (.103, .702),
                           (.028, .704), (-.063, .713)], "hollow", depth=.019)
    f.rounded((.010, -.280, .735), (.044, .028, .037), "head_shadow", "head", ink=False, sides=6)
    seam_vertices = [(-.207, -.150, .841), (-.116, -.218, .864), (.001, -.236, .878),
                     (.104, -.220, .870), (.187, -.194, .887), (.267, -.095, .878),
                     (.268, .035, .865), (.205, .102, .859)]
    section = f.section(DOME)
    for i, (a, b) in enumerate(zip(seam_vertices, seam_vertices[1:])):
        a, b = Vector(a), Vector(b)
        mid = a.lerp(b, .50)
        a_fit, m_fit, b_fit = (on_loft(crown, p, .013, section) for p in (a, mid, b))
        f.bar(a_fit, m_fit, .008, "seam", "head", sides=4)
        f.bar(m_fit, b_fit, .007, "glow" if i in (1, 3, 5) else "seam", "head",
              sides=4, glow=i in (1, 3, 5))
        f.bar(on_loft(crown, mid + Vector((-.013, 0, -.021)), .012, section),
              on_loft(crown, mid + Vector((.013, 0, .021)), .012, section),
              .008, "stitch", "head", sides=4)
    start, end = Vector((-.202, -.202, .446)), Vector((.191, -.219, .402))
    points = [start.lerp(end, t/6) for t in range(7)]
    for a, b in zip(points, points[1:]):
        f.bar(on_loft(torso, a, .011, section), on_loft(torso, b, .011, section),
              .009, "seam", "spine", sides=4)
    for point in points[1:-1:2]:
        f.bar(on_loft(torso, point + Vector((-.009, 0, -.020)), .012, section),
              on_loft(torso, point + Vector((.010, 0, .018)), .012, section),
              .008, "stitch", "spine", sides=4)

    joints = dict(root=(0, 0, 0), hips=(0, 0, .238), spine=(0, -.004, .33),
                  head=(0, -.039, .59), foot_l=(-.122, 0, .082), foot_r=(.122, 0, .082),
                  arm_l=(-.185, -.016, .505), fore_l=(-.270, -.115, .373), hand_l=(-.283, -.268, .351),
                  arm_r=(.188, -.014, .510), fore_r=(.275, -.118, .391), hand_r=(.291, -.280, .381))
    for sign, side in ((-1, "l"), (1, "r")):
        dx, dy, dz = joints["hand_" + side]
        f.rounded((sign*.268, -.038, .521), (.163, .154, .157), "cloth", "arm_"+side)
        f.rounded((sign*.295, -.166, dz+.044), (.109, .122, .112), "skin_dark", "fore_"+side,
                  axis=Vector((0, -.105, -.044)))
        f.rings([(dx, dy, dz+z, .135*radius, .136*radius) for z, radius in
                 ((-.124, .25), (-.087, .75), (-.026, 1), (.049, .92), (.102, .60), (.127, .20))],
                ["wrap", "wrap", "wrap_edge", "skin", "skin_light"], "hand_"+side, section=OVAL)
        f.rounded((dx-sign*.091, dy-.048, dz+.009), (.053, .066, .069), "skin",
                  "hand_"+side, sides=8)
    return joints


def rig(geometry, figure, joints):
    armature = bpy.data.armatures.new("Rig")
    skeleton = bpy.data.objects.new("Rig", armature)
    bpy.context.collection.objects.link(skeleton)
    bpy.context.view_layer.objects.active = skeleton
    skeleton.select_set(True)
    skeleton.show_in_front = True
    bpy.ops.object.mode_set(mode='EDIT')
    parents = dict(hips="root", spine="hips", head="spine", foot_l="hips", foot_r="hips")
    for side in ("l", "r"):
        parents.update({f"arm_{side}": "spine", f"fore_{side}": f"arm_{side}", f"hand_{side}": f"fore_{side}"})
    parents.update(EXTRA_PARENTS.get(figure.name, {}))
    for name, pos in joints.items():
        bone = armature.edit_bones.new(name)
        bone.head = Vector(pos) * figure.height
        bone.tail = bone.head + Vector((0, 0, .12 * figure.height))
    for name, parent in parents.items():
        armature.edit_bones[name].parent = armature.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    geometry.parent = skeleton
    skin = geometry.modifiers.new("Skin", 'ARMATURE')
    skin.object = skeleton
    return skeleton


def build(name, output, sources, lod=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    giant_unit = name == "stitched_giant"
    height, palette, recipe = MODELS.get(
        name, (2.55, GIANT, giant) if giant_unit else (1.50, ZOMBIE_VARIANTS.get(name), zombie))
    figure = Figure(name, height, palette, lod=lod)
    joints = recipe(figure)
    geometry = figure.finish(joints)
    geometry.data.calc_loop_triangles()
    count = len(geometry.data.loop_triangles)
    skeleton = rig(geometry, figure, joints)
    if not lod:
        assert 600 <= count <= (2500 if giant_unit or name == "cavalry" else 1500), (name, count)
        clips = animate(skeleton, figure.height, actions_for(name, joints))
        metadata = dict(fps=60, height=figure.height, triangles=count, clips=clips)
        if sources:
            bpy.ops.wm.save_as_mainfile(filepath=str(sources / f"{name}.blend"))
    else:
        metadata_path = output / f"{name}.json"
        metadata = json.loads(metadata_path.read_text())
        assert count < metadata["triangles"], (name, count)
        metadata["lod_triangles"] = count
    (output / f"{name}.json").write_text(json.dumps(metadata, indent=2) + "\n")
    export_name = f"{name}_lod" if lod else name
    bpy.ops.export_scene.gltf(filepath=str(output / f"{export_name}.glb"), export_format='GLB',
                              export_materials='NONE', export_all_vertex_colors=True,
                              export_active_vertex_color_when_no_material=True,
                              export_vertex_color='ACTIVE', export_force_sampling=True,
                              export_optimize_animation_size=False, export_animation_mode='NLA_TRACKS',
                              export_skins=True, export_bake_animation=False, export_animations=not lod)
    print(f"UNIT3D ASSET {export_name} triangles={count} height={figure.height}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True, help="Staging directory for GLB and JSON")
    parser.add_argument("--blend-dir", type=Path, help="Optional editable copies, generated from the same sources")
    names = (*ZOMBIE_VARIANTS, "stitched_giant", *MODELS)
    parser.add_argument("--kind", action="append", choices=names, help="Rebuild only the selected units")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    args.output.mkdir(parents=True, exist_ok=True)
    if args.blend_dir:
        args.blend_dir.mkdir(parents=True, exist_ok=True)
    for name in args.kind or names:
        build(name, args.output.resolve(), args.blend_dir.resolve() if args.blend_dir else None)
        build(name, args.output.resolve(), None, lod=True)


if __name__ == "__main__":
    main()
