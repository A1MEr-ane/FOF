"""Build the editable T91 rigs and export one skinned, vertex-coloured GLB per unit."""
import argparse
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from motion import animate


OCTAGON = ((-.68, -1), (.68, -1), (1, -.60), (1, .57),
           (.67, 1), (-.67, 1), (-1, .57), (-1, -.60))
HEXAGON = ((-.70, -1), (.70, -1), (1, 0), (.70, 1), (-.70, 1), (-1, 0))
ZOMBIE = dict(skin="#aebfc5", skin_dark="#879da8", skin_light="#ccd5d5",
              hollow="#243442", fire="#80e4da", hair="#344659", fringe="#4d6371",
              coat="#53677d", lapel="#758696", lining="#404f66", pants="#414b64",
              boot="#2b334c", rope="#b89a6e", metal="#bab7a9", edge="#ddd3bc",
              rust="#945f44", grip="#54433e")
GIANT = dict(skin="#b9a397", skin_dark="#998389", skin_light="#d3bbaa",
             hollow="#372d40", fire="#8de3d3", cloth="#78617f", cloth_light="#a086a7",
             cloth_dark="#594862", patch="#93718e", patch_cold="#57606b",
             pants="#634f6a", boot="#3e354b", wrap="#382f44", wrap_edge="#63516b",
             seam="#513f52", stitch="#766177", glow="#66bcb1")


def srgb(value):
    return value / 12.92 if value < .04045 else ((value + .055) / 1.055) ** 2.4


class Figure:
    def __init__(self, name, height, palette):
        self.name = name
        self.height = height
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

    def rings(self, rings, colors, bone, ink=True, glow=False, section=OCTAGON, smooth=True):
        """Each ring specifies center x/y, z, and x/y radii, ordered bottom to top."""
        vertices = [(cx + x * rx, cy + y * ry, z) for cx, cy, z, rx, ry in rings for x, y in section]
        n = len(section)
        faces = [tuple(reversed(range(n)))]
        faces.extend((r*n+i, r*n+(i+1)%n, (r+1)*n+(i+1)%n, (r+1)*n+i)
                     for r in range(len(rings) - 1) for i in range(n))
        faces.append(tuple(range(len(vertices) - n, len(vertices))))
        if not isinstance(colors, str):
            colors = [colors[0]] + [c for row in colors for c in ([row] * n if isinstance(row, str) else row)] + [colors[-1]]
            colors[0] = colors[1]
            colors[-1] = colors[-2]
        self.add(vertices, faces, colors, bone, ink, glow, smooth)

    def bevel(self, center, radii, color, bone, *, ink=True, glow=False, section=OCTAGON):
        x, y, z = center
        rx, ry, rz = radii
        self.rings([(x, y, z-rz, rx*.68, ry*.68), (x, y, z-rz*.62, rx, ry),
                    (x, y, z+rz*.62, rx, ry), (x, y, z+rz, rx*.68, ry*.68)],
                   color, bone, ink, glow, section)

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
        perimeter = ((0, -.58, .067), (.24, -.90, .044), (.50, -1, .009),
                     (.78, -.94, 0), (1, -.54, .025), (1, .42, .027),
                     (.76, .88, .004), (.48, .90, .012), (.22, .80, .044),
                     (0, .56, .067), (-.22, .80, .044), (-.48, .90, .012),
                     (-.76, .88, .004), (-1, .42, .027), (-1, -.54, .025),
                     (-.78, -.94, 0), (-.50, -1, .009), (-.24, -.90, .044))
        vertices, weights = [], []
        n = len(perimeter)
        for layer, (radius, height, hip) in enumerate(((.84, 0, 0), (1, .098, .12),
                                                       (.96, .157, .56), (.74, .315, 1))):
            for x, y, sole in perimeter:
                vertices.append((x*width*radius, y*depth*radius, sole if layer == 0 else height + sole*.22))
                right = min(1, max(0, .5 + x*.92))
                weights.append({"hips": hip, "foot_r": (1-hip)*right, "foot_l": (1-hip)*(1-right)})
        # Fan the asymmetric underside into a shallow arch, with the same
        # center weight as the notch.
        vertices.append((0, 0, .062))
        weights.append({"foot_l": .5, "foot_r": .5})
        faces = [(4*n, (i+1)%n, i) for i in range(n)]
        colors = ["boot"] * n
        for row, color in enumerate(("boot", "boot", "pants")):
            faces.extend((row*n+i, row*n+(i+1)%n, (row+1)*n+(i+1)%n, (row+1)*n+i)
                         for i in range(n))
            colors += [color] * n
        faces.append(tuple(range(3*n, 4*n)))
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

    def face(self, eye_spacing, eye_y, eye_z, size, mouth):
        for side in (-1, 1):
            x = side*eye_spacing
            self.bevel((x, eye_y, eye_z+side*.006), (size*1.4, .014, size*1.05),
                       "hollow", "head", ink=False, section=HEXAGON)
            self.bevel((x+side*.003, eye_y-.012, eye_z+side*.006),
                       (size*.69, .008, size*.57), "fire", "head", ink=False, glow=True,
                       section=OCTAGON[::2])
        if mouth:
            self.bar((-.023, eye_y+.012, eye_z-.092), (.050, eye_y+.008, eye_z-.086), .010, "hollow", "head")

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
    f.pocket(.188, .125)
    f.rings([(0, .007, .238, .15, .111), (-.013, 0, .277, .188, .127),
             (-.011, -.019, .392, .155, .124), (.018, -.047, .512, .198, .132),
             (.024, -.055, .565, .122, .108)],
            ["lining", "coat", ["lapel", "coat", "coat", "coat", "lining", "lining", "coat", "coat"],
             "coat"], "spine")
    f.belt(0, -.007, .299, .171, .131, .012, "rope")
    f.bar((-.097, -.122, .306), (-.12, -.143, .246), .009, "rope", "spine", sides=5)
    f.bar((-.097, -.124, .302), (-.079, -.144, .263), .008, "rope", "spine", sides=5)
    f.rings([(-.006, -.067, .57, .109, .115), (-.002, -.08, .615, .155, .147),
             (.0, -.068, .734, .197, .167), (.003, -.062, .864, .196, .159),
             (.016, -.052, .95, .151, .125), (.012, -.046, .997, .10, .086)],
            ["skin_dark", "skin", "skin", "hair", "hair"], "head")
    f.rings([(.009, -.060, .857, .198, .160), (.011, -.051, .924, .171, .145),
             (.016, -.045, .975, .139, .110), (.008, -.045, 1, .078, .070)],
            ["hair", "fringe", "hair"], "head")
    f.bevel((-.154, -.178, .826), (.031, .050, .047), "hair", "head", ink=False, section=OCTAGON[::2])
    f.bevel((.172, -.058, .711), (.032, .041, .041), "skin_dark", "head", ink=False, section=OCTAGON[::2])
    f.face(.074, -.233, .752, .024, True)
    f.bevel((.007, -.227, .706), (.032, .021, .033), "skin_light", "head", ink=False, section=OCTAGON[::2])
    joints = dict(root=(0, 0, 0), hips=(0, 0, .235), spine=(0, -.005, .315),
                  head=(0, -.053, .582), foot_l=(-.095, 0, .081), foot_r=(.095, 0, .081),
                  arm_l=(-.144, -.045, .465), fore_l=(-.203, -.152, .398), hand_l=(-.211, -.268, .436),
                  arm_r=(.160, -.035, .507), fore_r=(.218, -.079, .342), hand_r=(.239, -.207, .368))
    f.bevel((-.179, -.079, .439), (.070, .078, .083), "coat", "arm_l", section=HEXAGON)
    f.bevel((-.208, -.199, .420), (.046, .084, .044), "skin_dark", "fore_l", section=HEXAGON)
    f.bevel((-.215, -.280, .438), (.060, .058, .048), "skin", "hand_l", section=HEXAGON)
    f.bevel((-.166, -.276, .452), (.023, .036, .025), "skin_light", "hand_l", ink=False, section=OCTAGON[::2])
    f.bevel((.176, -.069, .461), (.081, .083, .102), "coat", "arm_r", section=HEXAGON)
    f.bevel((.216, -.101, .382), (.065, .080, .067), "lining", "fore_r", section=HEXAGON)
    f.bevel((.230, -.157, .361), (.050, .068, .048), "skin_dark", "fore_r", section=HEXAGON)
    f.bevel((.242, -.215, .368), (.053, .054, .051), "skin", "hand_r", section=HEXAGON)
    cutlass(f, joints["hand_r"])
    return joints


def giant(f):
    f.pocket(.220, .151)
    f.rings([(0, .006, .24, .174, .137), (.012, .005, .283, .225, .164),
             (-.009, .005, .41, .202, .146), (-.017, -.008, .552, .245, .177),
             (.008, -.018, .589, .153, .137)],
            ["cloth_dark",
             ["patch", "cloth_dark", "patch_cold", "cloth", "cloth_dark", "patch", "cloth", "cloth"],
             ["cloth_light", "cloth", "patch", "cloth_dark", "cloth", "cloth_dark", "patch_cold", "patch"],
             "cloth"], "spine")
    f.belt(0, .004, .299, .211, .154, .015, "cloth_dark", steps=12)
    f.rings([(-.01, -.047, .566, .134, .114), (-.002, -.053, .618, .178, .141),
             (.0, -.053, .740, .190, .153), (.012, -.047, .925, .182, .148),
             (.022, -.038, .989, .151, .119), (.037, -.039, 1, .116, .094)],
            ["skin_dark", "skin", ["skin", "skin_dark", "skin_dark", "skin_light",
                                   "skin_light", "skin", "skin_dark", "skin"],
             "skin_light", "skin_light"], "head")
    f.face(.071, -.208, .763, .025, True)
    f.bevel((.006, -.200, .711), (.030, .023, .025), "skin_dark", "head", ink=False, section=OCTAGON[::2])
    seam_vertices = [(-.145, -.181, .849), (-.093, -.209, .854), (.007, -.209, .879),
                     (.080, -.206, .873), (.137, -.202, .887), (.192, -.098, .878),
                     (.193, .035, .865), (.157, .086, .859)]
    for i, (a, b) in enumerate(zip(seam_vertices, seam_vertices[1:])):
        f.bar(a, b, .006, "seam", "head", sides=4)
        if i in (1, 3, 6):
            point = Vector(a).lerp(Vector(b), .65)
            f.bar(point + Vector((0, -.005, 0)), Vector(b) + Vector((0, -.005, 0)),
                  .0033, "glow", "head", sides=4, glow=True)
        for t in (.33, .75):
            x, y, z = Vector(a).lerp(Vector(b), t)
            outside = Vector((.004 if i >= 4 else 0, -.004 if i < 5 else 0, 0))
            f.bar(Vector((x-.005, y, z-.014))+outside, Vector((x+.006, y, z+.012))+outside,
                  .0045, "stitch", "head", sides=4)
    for a, b in [((-.144, -.153, .487), (.136, -.184, .448)),
                 ((-.134, -.169, .375), (.118, -.157, .370)),
                 ((-.107, .152, .425), (.103, .158, .488))]:
        f.bar(a, b, .008, "seam", "spine", sides=4)
        for t in (.12, .30, .49, .67, .88):
            x, y, z = Vector(a).lerp(Vector(b), t)
            f.bar((x-.008, y, z-.013), (x+.004, y, z+.013), .005, "stitch", "spine", sides=4)
    joints = dict(root=(0, 0, 0), hips=(0, 0, .238), spine=(0, -.004, .33),
                  head=(0, -.039, .59), foot_l=(-.122, 0, .082), foot_r=(.122, 0, .082),
                  arm_l=(-.185, -.016, .505), fore_l=(-.270, -.115, .373), hand_l=(-.283, -.268, .351),
                  arm_r=(.188, -.014, .510), fore_r=(.275, -.118, .391), hand_r=(.291, -.280, .381))
    for sign, side in ((-1, "l"), (1, "r")):
        dx, dy, dz = joints["hand_" + side]
        f.bevel((sign*.208, -.030, .489), (.104, .118, .100), "cloth", "arm_"+side, section=HEXAGON)
        f.bevel((sign*.252, -.111, .416), (.085, .124, .083), "patch", "arm_"+side, section=HEXAGON)
        f.bevel((sign*.274, -.164, dz+.019), (.099, .103, .092), "skin_dark", "fore_"+side, section=HEXAGON)
        f.bevel((dx, dy+.016, dz), (.110, .127, .112), "wrap", "hand_"+side)
        f.bevel((dx, dy+.077, dz), (.111, .033, .108), "wrap_edge", "hand_"+side, ink=False)
        f.bevel((dx, dy-.043, dz+.002), (.106, .021, .108), "wrap_edge", "hand_"+side, ink=False)
        for i in range(3):
            f.bevel((dx+(i-1)*.060, dy-.097, dz+.042+abs(i-1)*-.016),
                    (.034, .038, .048), "skin_light", "hand_"+side, section=OCTAGON[::2])
        f.bevel((dx-sign*.083, dy-.067, dz-.044), (.045, .048, .054), "skin",
                "hand_"+side, section=OCTAGON[::2])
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
    for name, pos in joints.items():
        bone = armature.edit_bones.new(name)
        bone.head = Vector(pos) * figure.height
        bone.tail = bone.head + Vector((0, 0, .12 * figure.height))
        if name in parents:
            bone.parent = armature.edit_bones[parents[name]]
    bpy.ops.object.mode_set(mode='OBJECT')
    geometry.parent = skeleton
    skin = geometry.modifiers.new("Skin", 'ARMATURE')
    skin.object = skeleton
    return skeleton


def build(name, output, sources):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    giant_unit = name == "stitched_giant"
    figure = Figure(name, 2.55 if giant_unit else 1.50, GIANT if giant_unit else ZOMBIE)
    joints = giant(figure) if giant_unit else zombie(figure)
    geometry = figure.finish(joints)
    geometry.data.calc_loop_triangles()
    count = len(geometry.data.loop_triangles)
    assert (0 < count <= 2000) if giant_unit else (600 <= count <= 1200), (name, count)
    skeleton = rig(geometry, figure, joints)
    clips = animate(skeleton, figure.height, giant_unit)
    metadata = dict(fps=60, height=figure.height, triangles=count, clips=clips)
    (output / f"{name}.json").write_text(json.dumps(metadata, indent=2) + "\n")
    if sources:
        bpy.ops.wm.save_as_mainfile(filepath=str(sources / f"{name}.blend"))
    bpy.ops.export_scene.gltf(filepath=str(output / f"{name}.glb"), export_format='GLB',
                              export_materials='NONE', export_all_vertex_colors=True,
                              export_active_vertex_color_when_no_material=True,
                              export_vertex_color='ACTIVE', export_force_sampling=True,
                              export_optimize_animation_size=False, export_animation_mode='NLA_TRACKS',
                              export_skins=True, export_bake_animation=False)
    print(f"T91 ASSET {name} triangles={count} height={figure.height} clips={','.join(clips)}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True, help="Staging directory for GLB and JSON")
    parser.add_argument("--blend-dir", type=Path, help="Optional editable copies, generated from the same sources")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    args.output.mkdir(parents=True, exist_ok=True)
    if args.blend_dir:
        args.blend_dir.mkdir(parents=True, exist_ok=True)
    for name in ("zombie", "stitched_giant"):
        build(name, args.output.resolve(), args.blend_dir.resolve() if args.blend_dir else None)


if __name__ == "__main__":
    main()
