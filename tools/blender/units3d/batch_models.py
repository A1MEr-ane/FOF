"""Vertex-colour recipes for the unit batch, in normalized Blender coordinates."""
import math

from mathutils import Vector


def oval(sides):
    return tuple((math.sin(i * math.tau / sides), -math.cos(i * math.tau / sides)) for i in range(sides))


OVAL, DOME = oval(12), oval(16)
ROUND = ((-.70, -1), (.70, -1), (1, 0), (.70, 1), (-.70, 1), (-1, 0))
DIAMOND = ((0, -1), (1, 0), (0, 1), (-1, 0))

ASSASSIN = dict(cloth="#665580", pants="#665580", boot="#24212c",
                hollow="#24212c", fire="#59e1c1", metal="#a7b4b5", edge="#ced7d4")
LICH = dict(cloth="#60466f", pants="#534462", shadow="#45304f", boot="#322c40",
            gold="#998562", trim="#c4ad76", hollow="#30253c", skull="#c5c4ae",
            bone_dark="#9c9a89", fire="#45dfc1", fire_light="#9ff5d8", wood="#615044")
GUARD = dict(cloth="#485779", pants="#485779", stripe="#67789c", boot="#483949",
             skin="#be946c", skin_dark="#92664f", skin_light="#d1aa87",
             steel="#858a99", steel_dark="#565b70", steel_light="#a9abb2",
             gold="#e7bb76", gold_dark="#9f794f", blue="#485f8d", blue_light="#5b729c",
             hollow="#342b39", leather="#8b6548", linen="#c2a383",
             horse="#8f7158", muzzle="#b0917a", mane="#4b3b42")
PIKEMAN = dict(GUARD, cloth="#506994", stripe="#d7c6a5", linen="#e1d6bb",
               shaft="#564035", spear_edge="#c9dce4")


def joints_for(palms):
    joints = dict(root=(0, 0, 0), hips=(0, 0, .22), spine=(0, 0, .31),
                  head=(0, -.018, .57), foot_l=(-.093, 0, .08), foot_r=(.093, 0, .08))
    for side, sign in (("l", -1), ("r", 1)):
        joints.update({f"arm_{side}": (sign*.15, -.028, .505),
                       f"fore_{side}": (sign*.226, .024, .390),
                       f"hand_{side}": palms[side]})
    return joints


def sleeves(f, joints, fore_color, hand_color):
    for side in ("l", "r"):
        shoulder, elbow, hand = (Vector(joints[f"{part}_{side}"]) for part in ("arm", "fore", "hand"))
        upper, lower = elbow - shoulder, hand - elbow
        f.rounded(shoulder.lerp(elbow, .42), (.071, .069, .61 * upper.length), "cloth",
                  f"arm_{side}", axis=upper)
        f.rounded(elbow.lerp(hand, .48), (.053, .051, .65 * lower.length), fore_color,
                  f"fore_{side}", axis=lower)
        f.rounded(hand, (.054, .054, .050), hand_color, f"hand_{side}")


def blade(f, palm, direction, length, width, bone, grip, steel, edge):
    base = Vector(palm)
    axis = Vector(direction).normalized()
    across = axis.cross(Vector((1, 0, 0))).normalized()
    side = axis.cross(across)
    f.bar(base - axis*.057, base + axis*.061, .016, grip, bone, sides=5, ink=True)
    f.bar(base + axis*.057 - across*width*.78, base + axis*.057 + across*width*.78,
          .012, grip, bone, sides=5, ink=True)
    profile = ((.060, -.49), (length*.76, -.51), (length, .15),
               (length*.82, .43), (.060, .5))
    vertices = [base + along*axis + width*across*up + side*depth
                for depth in (-.009, .009) for along, up in profile]
    f.add(vertices, [(4, 3, 2, 1, 0), (5, 6, 7, 8, 9)] +
          [(i, (i+1)%5, (i+1)%5+5, i+5) for i in range(5)],
          [steel, steel, edge, edge, edge, steel, grip], bone, smooth=False)


def assassin(f):
    f.pocket(.155, .113)
    profile = [(0, .007, .232, .134, .104), (0, .002, .30, .155, .113),
               (0, -.015, .401, .137, .111), (0, -.045, .513, .166, .135),
               (0, -.069, .588, .166, .143), (0, -.103, .677, .180, .146),
               (0, -.113, .789, .184, .148), (.007, -.081, .887, .159, .134),
               (.027, -.019, .957, .086, .092), (.052, .029, 1, .013, .020)]
    start = len(f.vertices)
    f.rings(profile, "cloth", "spine", section=DOME)
    for row, weight in enumerate((0, 0, 0, 0, .25, .75, 1, 1, 1, 1)):
        for index in range(start+row*len(DOME), start+(row+1)*len(DOME)):
            f.weights[index] = {"spine": 1-weight, "head": weight}
    f.add([(-.112, -.244, .69), (0, -.270, .672), (.112, -.244, .69),
           (.119, -.260, .773), (.093, -.252, .818), (0, -.264, .806),
           (-.094, -.251, .817), (-.119, -.259, .776)],
          [(0, 1, 2, 3, 4, 5, 6, 7)], "hollow", "head", ink=False, smooth=False)
    for sign in (-1, 1):
        f.add([(sign*x, y, z) for x, y, z in ((.018, -.269, .744), (.091, -.267, .751),
                                             (.100, -.266, .779), (.030, -.270, .767))],
              [(0, 1, 2, 3)], "fire", "head", ink=False, glow=True, smooth=False)
    joints = joints_for({"l": (-.235, -.228, .397), "r": (.249, -.150, .381)})
    sleeves(f, joints, "boot", "boot")
    for side, sign in (("l", -1), ("r", 1)):
        palm = joints[f"hand_{side}"]
        f.bar((palm[0], palm[1]+.040, palm[2]+.042), (palm[0]+sign*.008, palm[1]+.048, palm[2]-.040),
              .014, "cloth", f"hand_{side}", sides=4)
        wrist = Vector(palm).lerp(Vector(joints[f"fore_{side}"]), .30)
        f.bar(wrist, wrist.lerp(Vector(palm), .31), .053, "boot", f"fore_{side}", sides=6, ink=False)
        blade(f, palm, (sign*.34, .42, -.84), .255, .089, f"hand_{side}", "boot", "metal", "edge")
    return joints


def lich(f):
    f.pocket(.142, .111)
    f.rings([(0, 0, .240, .214, .131), (0, 0, .257, .212, .131),
             (0, .005, .325, .174, .124), (0, -.006, .464, .144, .113),
             (0, -.013, .550, .168, .125), (0, -.018, .589, .124, .112)],
            ["gold", "cloth", "cloth", "shadow", "cloth"], "spine", section=OVAL)
    # A deep center seam interrupts the hem and separates the two robe panels.
    f.add([(-.035, -.131, .247), (.049, -.131, .247), (.017, -.130, .363), (.010, -.130, .461)],
          [(0, 1, 2, 3)], "shadow", "spine", ink=False, smooth=False)
    f.bar((-.023, -.133, .248), (.010, -.133, .367), .006, "gold", "spine", sides=4)
    f.bar((.055, -.133, .248), (.022, -.133, .359), .006, "gold", "spine", sides=4)
    f.rings([(0, -.014, .568, .149, .124), (.004, -.014, .675, .186, .152),
             (.010, -.010, .806, .196, .155), (.024, .001, .899, .134, .122),
             (.061, .036, .968, .071, .073), (.092, .055, 1, .012, .019)],
            ["shadow", "cloth", "cloth", "cloth", "cloth"], "head", section=DOME)
    f.add([(-.105, -.165, .604), (.100, -.164, .605), (.132, -.172, .693),
           (.106, -.173, .801), (.008, -.177, .871), (-.090, -.168, .833), (-.132, -.170, .714)],
          [(0, 1, 2, 3, 4, 5, 6)], "hollow", "head", ink=False, smooth=False)
    f.rings([(0, -.139, .625, .067, .044), (0, -.158, .672, .086, .05),
             (0, -.158, .754, .100, .057), (0, -.146, .796, .069, .043)],
            ["bone_dark", "skull", "skull"], "head", ink=False, section=OVAL)
    for sign in (-1, 1):
        f.face_patch(-.219, [(sign*x, z) for x, z in ((.018, .737), (.066, .725), (.077, .760), (.022, .767))],
                     "hollow")
        f.face_patch(-.220, [(sign*x, z) for x, z in ((.029, .741), (.060, .739), (.063, .750), (.031, .752))],
                     "fire", glow=True)
    f.face_patch(-.209, [(-.040, .670), (.041, .669), (.036, .688), (-.035, .690)], "bone_dark")
    joints = joints_for({"l": (-.252, -.220, .426), "r": (.240, -.310, .490)})
    sleeves(f, joints, "shadow", "skull")
    x, y, z = joints["hand_r"]
    f.bar((x, y+.021, .024), (x, y-.012, .915), .023, "wood", "hand_r", sides=6, ink=True)
    f.bar((x, y-.011, .820), (x, y-.017, .928), .046, "gold", "hand_r", sides=6, ink=True)
    for sign in (-1, 1):
        a = (x, y-.013, .897)
        b = (x+sign*.082, y-.026, .998)
        c = (x+sign*.056, y-.049, 1.150 if sign > 0 else 1.120)
        f.bar(a, b, .030, "gold", "hand_r", sides=5, ink=True)
        f.bar(b, c, .024, "trim", "hand_r", sides=5, ink=True)
    f.bevel((x, y-.046, 1.035), (.043, .038, .093), "fire", "hand_r", section=DIAMOND, glow=True)
    f.bevel((x-.008, y-.080, 1.042), (.023, .014, .057), "fire_light", "hand_r",
            section=DIAMOND, ink=False, glow=True)
    return joints


def uniform(f, archer=False, pikeman=False):
    f.pocket(.169, .114)
    f.rings([(0, .004, .237, .154, .111), (0, .002, .288, .181, .125),
             (0, -.010, .360, .156, .115), (0, -.024, .489, .182, .133),
             (0, -.026, .555, .131, .110)], ["stripe", "cloth", "cloth", "stripe"], "spine", section=OVAL)
    f.belt(0, -.004, .318, .167, .119, .010, "leather", steps=8)
    f.rings([(0, -.043, .564, .068, .077), (0, -.054, .604, .128, .133),
             (0, -.053, .671, .169, .157), (0, -.044, .755, .181, .168),
             (0, -.030, .824, .167, .146), (0, -.022, .874, .103, .090)],
            ["skin_dark", "skin_dark", "skin", "skin", "skin"], "head", section=DOME)
    if archer:
        f.rings([(0, -.037, .796, .180, .160), (-.009, -.028, .854, .190, .168),
                 (-.005, .009, .927, .169, .163), (.027, .042, .973, .124, .127),
                 (.053, .088, 1, .061, .086)], ["stripe", "cloth", "cloth", "cloth"], "head", section=DOME)
        f.rings([(.040, .089, .785, .104, .097), (.035, .129, .874, .126, .107),
                 (.031, .095, .950, .126, .107)], "cloth", "head", section=ROUND)
    elif pikeman:
        f.rings([(0, .042, .641, .146, .105), (0, .049, .688, .177, .123),
                 (0, .028, .800, .191, .143)], ["steel_dark", "steel"], "head", section=OVAL)
        f.rings([(0, -.047, .785, .189, .163), (0, -.045, .803, .199, .176),
                 (0, -.034, .842, .197, .161), (0, -.025, .925, .157, .135),
                 (0, -.023, .980, .100, .085), (0, -.021, 1, .026, .024)],
                ["steel_dark", "gold_dark", "steel", "steel", "steel"], "head", section=DOME)
    else:
        f.rings([(0, -.042, .793, .223, .191), (0, -.042, .813, .234, .196),
                 (0, -.023, .841, .195, .163), (0, -.012, .923, .164, .132),
                 (0, -.011, .974, .113, .103), (0, -.012, 1, .031, .029)],
                ["steel_dark", "gold_dark", "steel", "steel", "steel"], "head", section=DOME)
    f.bevel((.003, -.196, .703), (.028, .030, .031), "skin_light", "head", section=DIAMOND, ink=False)
    for sign in (-1, 1):
        f.face_patch(-.198, [(sign*x, z) for x, z in ((.039, .741), (.088, .743), (.090, .761), (.047, .764))],
                     "hollow")
    f.face_patch(-.200, [(-.045, .637), (.040, .637), (.046, .649), (-.027, .654)], "hollow")


def shield(f, center):
    x, y, z = center
    shape = ((-.65, -1), (.65, -1), (1, -.68), (1, .69),
             (.70, 1), (-.70, 1), (-1, .69), (-1, -.68))
    rings = ((.88, .023), (1, -.010), (.94, -.045), (.80, -.062))
    vertices = [(x+u*.245*scale, y+depth, z+v*.233*scale)
                for scale, depth in rings for u, v in shape]
    count = len(shape)
    faces = [tuple(range(count))]
    faces.extend((row*count+i, row*count+(i+1)%count, (row+1)*count+(i+1)%count, (row+1)*count+i)
                 for row in range(3) for i in range(count))
    faces.append(tuple(range(3*count, 4*count)))
    f.add(vertices, faces, ["steel_dark"] + ["steel_dark"]*8 + ["gold_dark"]*8 +
          ["gold"]*8 + ["blue"], "hand_l")
    f.add([(x-.081, y-.063, z), (x, y-.063, z-.116), (x+.079, y-.063, z),
           (x, y-.063, z+.115)], [(0, 1, 2, 3)], "blue_light", "hand_l", ink=False, smooth=False)


def shieldman(f):
    uniform(f)
    joints = joints_for({"l": (-.206, -.258, .412), "r": (.248, -.124, .363)})
    sleeves(f, joints, "stripe", "skin")
    shield(f, (-.222, -.321, .393))
    blade(f, joints["hand_r"], (.34, -.46, .82), .271, .076, "hand_r", "leather", "steel", "steel_light")
    return joints


def pikeman(f):
    uniform(f, pikeman=True)
    joints = joints_for({"l": (-.206, -.174, .381), "r": (.251, -.209, .432)})
    sleeves(f, joints, "linen", "skin")
    for sign in (-1, 1):
        crossing = Vector((sign*.004, -.163 - sign*.005, .419))
        f.bar((sign*.144, -.139, .516), crossing, .019, "leather", "spine", sides=4)
        f.bar(crossing, (-sign*.137, -.117, .322), .019, "leather", "spine", sides=4)
    x, y, z = joints["hand_r"]
    butt = (x, y, z-.46)
    f.bar(butt, (x, y, z+1.49), .017, "shaft", "hand_r", sides=6, ink=True)
    f.bar(butt, (x, y, z-.414), .021, "steel_dark", "hand_r", sides=5, ink=True)
    f.bar((x, y, z+1.42), (x, y, z+1.53), .027, "steel", "hand_r", sides=6, ink=True)
    # Raised central ridge and four cutting faces.
    f.add([(x, y, z+1.48), (x-.047, y, z+1.56), (x, y, z+1.74),
           (x+.047, y, z+1.56), (x, y-.024, z+1.55), (x, y+.024, z+1.55)],
          [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4),
           (0, 5, 1), (1, 5, 2), (2, 5, 3), (3, 5, 0)],
          ["steel", "spear_edge", "steel_light", "steel"] * 2, "hand_r", smooth=False)
    return joints


def bow(f, palm):
    x, y, z = palm
    profile = ((.085, -.426, .007), (.021, -.333, .017), (-.048, -.208, .023),
               (-.079, .0, .030), (-.050, .203, .024), (.023, .342, .016), (.081, .439, .007))
    vertices = [(x+u*width, y+dy+v*width, z+dz) for dy, dz, width in profile for u, v in ROUND]
    count = len(ROUND)
    faces = [tuple(range(count))]
    faces.extend((row*count+i, row*count+(i+1)%count, (row+1)*count+(i+1)%count, (row+1)*count+i)
                 for row in range(len(profile)-1) for i in range(count))
    faces.append(tuple(range(len(vertices)-count, len(vertices))))
    f.add(vertices, faces, ["gold_dark"] + [color for color in
          ("gold_dark", "leather", "leather", "leather", "leather", "gold_dark") for _ in ROUND] +
          ["gold_dark"], "hand_l")
    nock = (x, y+.083, z)
    f.add([(x+dx, y+dy+ey, z+dz) for dy, dz in (profile[0][:2], (.083, 0), profile[-1][:2])
           for dx, ey in ((-.005, -.005), (.005, -.005), (.005, .005), (-.005, .005))],
          [(row*4+i, row*4+(i+1)%4, (row+1)*4+(i+1)%4, (row+1)*4+i)
           for row in range(2) for i in range(4)],
          "linen", [{"hand_l": 1}]*4 + [{"bow_draw": 1}]*4 + [{"hand_l": 1}]*4, ink=False)
    f.bar(nock, (x, y-.413, z), .008, "linen", "arrow", sides=4, ink=False)
    f.bar((x, y-.394, z), (x, y-.445, z), .021, "steel_light", "arrow", sides=4)
    f.add([(x, y+.080, z), (x, y+.095, z+.029), (x, y+.001, z+.013), (x, y+.002, z)],
          [(0, 1, 2, 3)], "gold", "arrow", ink=False)
    return nock


def archer(f):
    uniform(f, archer=True)
    joints = joints_for({"l": (-.174, -.384, .529), "r": (.209, -.225, .483)})
    sleeves(f, joints, "leather", "skin_light")
    joints["bow_draw"] = joints["arrow"] = bow(f, joints["hand_l"])
    f.bar((.081, .122, .277), (.195, .183, .650), .068, "leather", "spine", sides=7, ink=True)
    f.bar((.170, .175, .598), (.198, .185, .684), .071, "gold_dark", "spine", sides=7, ink=True)
    for x, y, height in ((.177, .164, .177), (.211, .180, .208), (.204, .215, .149)):
        f.bar((x, y, .642), (x+.038, y+.012, .642+height), .009, "linen", "spine", sides=4)
        f.add([(x+.015, y+.012, .599+height), (x+.023, y+.012, .642+height),
               (x+.059, y+.012, .658+height), (x+.048, y+.012, .619+height)],
              [(0, 1, 2, 3)], "gold", "spine", ink=False)
    f.bar((.161, -.155, .505), (-.129, -.129, .319), .017, "leather", "spine", sides=4)
    blade(f, (.176, -.017, .326), (.15, .11, -.98), .146, .045, "hips", "leather", "steel", "steel_light")
    return joints


def cavalry(f):
    # Rider torso, feet and helmet start at the same proportions as the infantry.
    uniform(f)
    rider = joints_for({"l": (-.207, -.248, .436), "r": (.237, -.176, .421)})
    sleeves(f, rider, "steel_dark", "skin")
    for vertex in f.vertices:
        vertex.x *= .57 + .36*max(0, 1-vertex.z/.30)
        vertex.y = vertex.y*.57 + .025
        vertex.z = vertex.z*.57 + .430
    joints = {name: (x*(.85 if name.startswith("foot") else .57), y*.57+.025, z*.57+.430)
              for name, (x, y, z) in rider.items()}
    joints["root"] = (0, 0, 0)
    palm = Vector(joints["hand_r"])
    tip = palm + Vector((.015, -.55, .59))
    f.bar(palm-.16*(tip-palm), palm+.85*(tip-palm), .019, "leather", "hand_r", sides=6, ink=True)
    f.bar(palm+.74*(tip-palm), palm+.83*(tip-palm), .029, "gold_dark", "hand_r", sides=6, ink=True)
    blade(f, palm+.81*(tip-palm), tip-palm, .210, .075, "hand_r", "gold_dark", "steel", "steel_light")

    joints.update(horse=(0, 0, .35), horse_head=(0, -.239, .431),
                  mane=(0, -.250, .618), tail=(0, .318, .411), tail_tip=(0, .455, .293))
    # Longitudinal oval sections separate the round chest, tucked belly and croup.
    profile = ((-.361, .349, .043, .062), (-.315, .350, .125, .128),
               (-.230, .354, .179, .159), (-.112, .367, .171, .134),
               (.070, .385, .140, .106),
               (.226, .359, .179, .152), (.315, .366, .152, .130), (.371, .375, .068, .070))
    circle = OVAL
    f.rings([(0, z, y, rx, rz) for y, z, rx, rz in profile],
            "horse", "horse", section=circle)
    # Turn the loft so the section plane is across the horse, at each Y station.
    for vertex in f.vertices[-len(profile)*len(circle):]:
        vertex.y, vertex.z = vertex.z, vertex.y
    f.rings([(0, .069, .395, .161, .137), (0, .069, .413, .167, .146),
             (0, .057, .485, .161, .153), (0, .046, .519, .133, .117)],
            ["gold_dark", "cloth", "stripe"], "horse")
    neck = [(0, -.223, .341, .113, .135), (0, -.235, .433, .126, .152),
            (0, -.279, .505, .113, .130), (0, -.328, .568, .091, .115),
            (0, -.371, .610, .071, .084)]
    start = len(f.vertices)
    f.rings(neck, "horse", "horse_head", section=circle)
    for row, blend in enumerate((0, .12, .47, .83, 1)):
        for index in range(start + row*len(circle), start + (row+1)*len(circle)):
            f.weights[index] = {"horse": 1-blend, "horse_head": blend}
    f.rings([(0, -.449, .434, .062, .063), (0, -.458, .456, .099, .102),
             (0, -.453, .493, .117, .111), (0, -.425, .551, .119, .119),
             (0, -.384, .600, .095, .102), (0, -.356, .630, .056, .065)],
            ["muzzle", "muzzle", "horse", "horse", "horse"], "horse_head", section=circle)
    f.rings([(.018, -.028, .465, .022, .034), (.011, -.095, .523, .072, .046),
             (0, -.164, .582, .078, .068), (0, -.247, .638, .068, .083),
             (0, -.327, .650, .043, .050)], "mane", "mane", section=ROUND)
    for sign in (-1, 1):
        x = sign*.083
        f.rings([(x, -.367, .603, .034, .036), (x+sign*.016, -.350, .669, .037, .028),
                 (x+sign*.023, -.358, .742, .009, .010)],
                ["horse", "mane"], "horse_head", section=ROUND)
        f.bevel((sign*.112, -.451, .543), (.016, .029, .019), "hollow", "horse_head",
                section=DIAMOND, ink=False)
        f.bevel((sign*.057, -.549, .479), (.018, .013, .013), "hollow", "horse_head",
                section=DIAMOND, ink=False)
    f.bar((-.081, -.503, .456), (.081, -.503, .456), .016, "gold_dark", "horse_head", sides=5)
    f.bar((-.107, -.398, .533), (-.117, -.145, .657), .010, "leather", "horse", sides=4)
    tail = [(-.023, .565, .112, .014, .019), (-.013, .517, .177, .053, .048),
            (.011, .472, .255, .070, .064), (.012, .434, .344, .062, .062),
            (0, .368, .411, .047, .069), (0, .308, .433, .032, .046)]
    start = len(f.vertices)
    f.rings(tail, "mane", "tail", section=ROUND)
    for row, blend in enumerate((1, 1, .69, .18, 0, 0)):
        for index in range(start + row*len(ROUND), start + (row+1)*len(ROUND)):
            f.weights[index] = {"tail": 1-blend, "tail_tip": blend}
    for fore, y in (("front", -.225), ("hind", .241)):
        for side, sign in (("l", -1), ("r", 1)):
            name = f"horse_{fore}_{side}"
            x = sign*.118
            joints[name] = (x, y, .269)
            f.rings([(x, y-.024, 0, .048, .053), (x, y-.017, .057, .066, .072),
                     (x, y+.016, .174, .059, .061), (x, y+.009, .292, .071, .075)],
                    ["mane", "horse", "horse"], name,
                    section=OVAL)
    return joints


MODELS = {
    "shadow_assassin": (1.50, ASSASSIN, assassin),
    "lich": (1.50, LICH, lich),
    "shieldman": (1.50, GUARD, shieldman),
    "archer": (1.50, GUARD, archer),
    "pikeman": (1.50, PIKEMAN, pikeman),
    "cavalry": (2.475, GUARD, cavalry),
}

EXTRA_PARENTS = {
    "archer": dict(bow_draw="hand_l", arrow="hand_l"),
    "cavalry": dict(hips="horse", horse="root", horse_head="horse", mane="horse_head",
                    tail="horse", tail_tip="tail",
                    horse_front_l="horse", horse_front_r="horse",
                    horse_hind_l="horse", horse_hind_r="horse"),
}
