"""Landmark poses, including deployment timings in 60 Hz source frames."""
import math

from mathutils import Euler, Vector

from motion import giant_actions, pose, zombie_actions


def joint(rotation=(0, 0, 0), translation=(0, 0, 0), scale=(1, 1, 1)):
    return translation, rotation, scale


def loop(rest, middle):
    return [(0, rest), (30, middle), (60, rest)], {}


def stroll(base, stride=.052, lift=.019):
    left = pose(**base, feet=(-stride, stride, 0, .004))
    right = pose(**base, feet=(stride, -stride, .004, 0))
    return ([(0, left), (13, pose(**base, feet=(-stride*.32, stride*.32, 0, lift))),
             (30, right), (43, pose(**base, feet=(stride*.32, -stride*.32, lift, 0))),
             (60, left)], {"step_l": 0, "step_r": 30})


def stagger(base, wind, recoil, recover):
    return ([(0, base), (3, wind), (7, recoil), (17, recover), (32, base), (60, base)],
            {"recoil": 7})


def collapse(base, stumble, falling, down, contact=45):
    def shift(pose_frame, bone, vertical, compression, tilt=1):
        frame = pose_frame.copy()
        (x, y, z), rotation, scale = frame[bone]
        frame[bone] = (x, y, z+vertical), tuple(angle*tilt for angle in rotation), (
            scale[0]*(1+(1-compression)*.4), scale[1], scale[2]*compression)
        return frame

    # The hips give way under the blow before the root turns over.
    buckle = shift(stumble, "hips", -.066, 1)
    buckle = shift(buckle, "spine", 0, .90)
    impact = shift(down, "root", -.012, 1, 1.04)
    impact = shift(impact, "spine", 0, .87)
    bounce = shift(down, "root", .031, 1, .95)
    return ([(0, base), (12, buckle), (28, falling), (contact, impact),
             (contact+6, bounce), (60, down)], {"ground_contact": contact})


def zombie_spawn(direction, delay, long_reach=False):
    rest = pose()
    low = pose(root=(0, .026, -.895), lean=25, hip=(0, .023, -.050), squash=.76,
               tilt=direction*15, left=(-84, 12, -20), right=(-25, -5, 14))
    hand = pose(root=(0, -.046, -.676), lean=21, tilt=direction*18,
                twist=direction*18, head=(-11, 0, -direction*12), squash=.89,
                left=(-79 if direction > 0 else -47, 8, -23), right=(-35, -6, 29))
    pull = pose(root=(0, -.102 if long_reach else -.069, -.430), lean=37, twist=direction*15,
                hip=(0, -.042, -.036), squash=.9, left=(7, 9, -27), right=(17, -6, 27),
                feet=(-.054, .071, .028, 0))
    haul = pose(root=(0, -.065, -.132), lean=24, hip=(0, -.070, -.021), head=(-19, 0, 0),
                left=(30, 0, -21), right=(-16, 0, 31), feet=(-.079, .046, .02, .008))
    up = pose(lean=-9, squash=1.045, right=(-15, -5, 9), left=(-20, 0, -9),
              head=(11, 0, -direction*7), feet=(-.033, .039, 0, .012))
    if direction < 0:
        for frame in (low, hand, pull, haul, up):
            for part in ("arm", "fore", "hand", "foot"):
                a, b = frame[f"{part}_l"], frame[f"{part}_r"]
                for side, (shift, turn, scale) in (("l", b), ("r", a)):
                    frame[f"{part}_{side}"] = ((-shift[0], shift[1], shift[2]),
                                              (turn[0], -turn[1], -turn[2]), scale)
    return ([(0, low), (4+delay, hand), (9+delay, pull), (14+delay, haul),
             (19+delay, up), (24, rest)], {"break_ground": 4+delay, "step_l" if direction > 0 else "step_r": 19+delay})


def giant_spawn():
    curled = pose(root=(0, .02, -.235), lean=49, head=(17, 0, 0), squash=.64,
                  left=(-31, 4, 38), right=(-32, -4, -40), hip=(0, .013, -.076))
    towering = pose(lean=-17, squash=1.11, head=(11, 0, 0),
                    left=(-72, 8, -24), right=(-75, -8, 25), hip=(0, .018, .030))
    chest = pose(lean=-9, squash=.94, head=(9, 0, 0),
                 left=(-56, 16, 50), right=(-58, -18, -51), elbow_l=-28, elbow_r=-27)
    brace = pose(lean=-6, hip=(0, .031, .025), feet=(.070, -.110, 0, .091),
                 left=(-23, 0, -30), right=(-19, 0, 29))
    stomp = pose(lean=15, hip=(0, -.046, -.051), squash=.90,
                 left=(11, 0, -19), right=(15, 0, 17), feet=(.065, -.117, 0, 0))
    return ([(0, curled), (10, curled), (25, towering), (31, chest), (34, chest),
             (43, brace), (47, stomp), (51, pose(lean=5, squash=1.02)), (60, pose())],
            {"chest": 31, "step_r": 47})


def assassin():
    rest = pose(lean=9, twist=-9, left=(-2, 6, -8), right=(9, -6, 15))
    low = dict(lean=31, hip=(0, -.027, -.063), squash=.86, head=(-18, 0, 2),
               left=(-16, 7, -20), right=(21, -11, 19))
    stealth = pose(**low)
    prime = pose(lean=-9, hip=(0, .052, -.038), twist=-48, tilt=-11,
                 head=(9, 1, 34), left=(46, 5, -23), right=(-58, -14, 29),
                 feet=(-.045, .081, .013, 0))
    cut = pose(lean=38, hip=(0, -.097, -.035), twist=38, tilt=9, head=(-22, 0, -29),
               left=(-74, -7, -38), right=(-35, 7, -51), elbow_l=-10, elbow_r=-24,
               hand_l=20, hand_r=-36, feet=(-.102, .052, 0, .019))
    follow = pose(lean=33, twist=52, hip=(0, -.088, -.077), head=(-8, 0, -31),
                  left=(7, 7, -18), right=(-13, -4, -28), feet=(-.083, .061, 0, .008))
    return {
        "idle": loop(rest, pose(lean=12, twist=-6, head=(-4, 0, 4), left=(-8, 5, -11), right=(13, -5, 18))),
        "walk": stroll(dict(lean=15, twist=-6, left=(-9, 6, -12), right=(12, -8, 14))),
        "stealth_walk": stroll(low, .036, .012),
        "attack": ([(0, rest), (12, stealth), (22, prime), (26, cut), (29, cut), (37, follow), (60, rest)],
                   {"windup": 22, "impact": 26, "hold_end": 29}),
        "hit": stagger(rest, stealth,
                       pose(lean=-23, hip=(0, .060, -.053), twist=-28, left=(-12, 0, -34), right=(46, 0, 29)),
                       pose(lean=25, hip=(0, -.026, -.054), left=(32, 0, -26), right=(-20, 0, 15))),
        "death": collapse(rest, pose(lean=24, twist=-31, hip=(0, .012, -.070), left=(25, 0, -18)),
                          pose(root=(.015, -.070, .073), fall=56, tilt=17, left=(40, 0, -26), right=(34, 0, 28)),
                          pose(root=(.068, -.132, .225), fall=91, twist=26, tilt=9,
                               left=(37, 0, -44), right=(31, 0, 32), head=(4, 0, -15))),
        "spawn": ([(0, pose(root=(0, .023, -.676), lean=68, squash=.55, left=(32, 0, -17), right=(40, 0, 20))),
                   (4, pose(root=(0, .018, -.399), lean=53, squash=.72, head=(-23, 0, 0))),
                   (9, pose(lean=42, squash=1.04, hip=(0, -.028, -.115), head=(-24, 0, 0),
                            left=(-44, 2, -25), right=(31, 0, 33))),
                   (13, pose(**low, feet=(-.036, .036, 0, .004))), (18, stealth)],
                  {"emerge": 9}),
    }


def lich():
    rest = pose(root=(0, 0, .050))
    hover = pose(root=(0, .008, .098), lean=2, left=(-12, 8, -13), right=(2, -5, 4))
    drift = pose(root=(0, 0, .078), lean=11, head=(-8, 0, 0), left=(14, 2, -9), right=(5, 0, 2))
    apex = pose(root=(0, 0, .138), lean=8, head=(-6, 0, 0), left=(14, 2, -9), right=(5, 0, 2))
    low = pose(root=(0, .035, .076), lean=-17, twist=-21, head=(9, 0, 19),
               left=(-39, 17, -28), right=(-42, -9, 19), elbow_r=-21)
    fire = pose(root=(0, -.071, .136), lean=21, twist=17, head=(-16, 0, -16),
                left=(-68, 0, -34), right=(-6, 8, -21), elbow_r=-8, squash=1.04)
    return {
        "idle": loop(rest, hover),
        "walk": loop(drift, apex),
        "cast": ([(0, rest), (10, hover), (25, low), (30, fire), (34, fire),
                  (45, pose(root=(0, -.037, .084), lean=12, left=(-29, 0, -17), right=(12, 0, -11))),
                  (60, rest)], {"windup": 25, "release": 30, "hold_end": 34}),
        "hit": stagger(rest, pose(root=(0, 0, .015), lean=10, squash=.89),
                       pose(root=(0, .080, .129), lean=-26, tilt=17, left=(21, 0, -44), right=(17, 0, 33)),
                       pose(root=(0, .050, .098), lean=-8, head=(14, 0, 0))),
        "death": collapse(rest, pose(root=(0, 0, .037), lean=-18, left=(-18, 0, -36), right=(5, 0, 29)),
                          pose(root=(0, .023, .100), fall=-46, lean=-9, right=(44, 0, 22)),
                          pose(root=(.035, .082, .153), fall=-88, tilt=17, twist=-14, right=(68, 0, 36))),
        "spawn": ([(0, pose(root=(0, .017, -.770), lean=19, squash=.66, right=(-17, 0, 19))),
                   (7, pose(root=(0, .013, -.498), lean=8, squash=.82, left=(-17, 0, -22), right=(-10, 0, 11))),
                   (16, pose(root=(0, 0, -.137), lean=-7, squash=1.04, left=(-29, 0, -31), right=(-4, 0, 13))),
                   (24, pose(root=(0, 0, .155), lean=-8, squash=1.07, left=(-28, 0, -27), right=(-8, 0, 8))),
                   (31, hover), (36, rest)], {"emerge": 16}),
    }


def shieldman():
    rest = pose(lean=3, left=(-4, 0, 5), right=(9, 0, 4))
    wind = pose(lean=-14, twist=-28, tilt=-8, left=(13, 0, 13), right=(-73, -14, 24),
                head=(5, 0, 23), feet=(-.034, .043, 0, 0))
    strike = pose(lean=17, twist=27, hip=(0, -.059, -.025), left=(10, 0, 23),
                  right=(-35, 11, -37), head=(-8, 0, -19), feet=(.044, -.093, 0, 0))
    brace = pose(lean=-12, hip=(0, .032, -.036), left=(15, -4, 8), elbow_l=12, right=(25, 0, 19),
                 head=(14, 0, -10), feet=(-.055, .052, 0, 0))
    block = pose(lean=14, hip=(0, -.053, -.069), squash=.91, head=(-17, 0, 5), twist=-9,
                 left=(-10, 0, 24), elbow_l=-12, right=(14, -8, 19), feet=(-.087, .045, 0, 0))
    # Keep the shield's face perpendicular to the thrust as the elbow straightens.
    block["hand_l"] = joint(rotation=(16, 0, -24), translation=(0, -.032, .024))
    return {
        "idle": loop(rest, pose(lean=2, twist=3, left=(-8, 0, 3), right=(14, 0, 4))),
        "walk": stroll(dict(lean=7, left=(-8, 0, 9), right=(13, 0, 8))),
        "attack": ([(0, rest), (14, brace), (24, wind), (29, strike), (33, strike),
                    (43, pose(lean=19, twist=34, right=(12, 5, -22), left=(19, 0, 16))), (60, rest)],
                   {"windup": 24, "impact": 29, "hold_end": 33}),
        "block": ([(0, rest), (10, brace), (15, block), (29, block), (41, brace), (60, rest)],
                  {"windup": 10, "impact": 15, "hold_end": 29}),
        "hit": stagger(rest, brace,
                       pose(lean=-27, twist=-19, hip=(0, .056, -.029), left=(-12, 0, 28), right=(22, 0, 26)),
                       block),
        "death": collapse(rest, brace,
                          pose(root=(.034, .036, .083), fall=-51, tilt=-9, left=(10, 0, 47), right=(19, 0, 21)),
                          pose(root=(.090, .074, .227), fall=-91, twist=-18, left=(21, 0, 60), right=(39, 0, 21))),
    }


def euler_degrees(quaternion):
    return tuple(map(math.degrees, quaternion.to_euler()))


def aim_arm(joints, side, target, axis):
    """Solve two rigid links in chest space, with axis pointing towards the elbow."""
    shoulder = Vector(joints[f"arm_{side}"])
    upper = Vector(joints[f"fore_{side}"]) - shoulder
    lower = Vector(joints[f"hand_{side}"]) - Vector(joints[f"fore_{side}"])
    reach = target - shoulder
    direction = reach.normalized()
    distance = min(reach.length, upper.length+lower.length-.0001)
    pole = (axis-direction*axis.dot(direction)).normalized()
    along = (upper.length_squared-lower.length_squared+distance*distance)/(2*distance)
    bend = math.sqrt(max(0, upper.length_squared-along*along))
    elbow = direction*along + pole*bend
    turn = upper.rotation_difference(elbow)
    forearm = lower.rotation_difference(turn.inverted() @ (direction*distance-elbow))
    return turn, forearm


def nock(p, joints, pull, arrow_length=1.0, arrow_travel=0.0):
    """Solve the rear arm to the string in chest space at each draw landmark."""
    left_rotation = Euler(tuple(map(math.radians, p["arm_l"][1]))).to_quaternion()
    left_shoulder = Vector(joints["arm_l"])
    target = left_shoulder + left_rotation @ (Vector(joints["bow_draw"]) - left_shoulder + Vector((0, pull, 0)))
    turn, forearm = aim_arm(joints, "r", target, Vector((.98, .32, .19)))
    # The draw hand rotates with the palm across the nock, with no wrist translation.
    p["arm_r"] = joint(euler_degrees(turn))
    p["fore_r"] = joint(euler_degrees(forearm))
    p["bow_draw"] = joint(translation=(0, pull, 0))
    p["arrow"] = joint(translation=(0, pull-arrow_travel, 0), scale=(arrow_length,)*3)
    return p


def archer(joints):
    def carry(**values):
        p = pose(**values)
        p["bow_draw"] = joint()
        p["arrow"] = joint(scale=(.001,)*3)
        return p

    target = (-22, 0, 8)
    rest = carry(lean=3, left=(16, 10, -18), right=(16, 0, 4))
    reach = carry(lean=-4, twist=-10, head=(4, 0, 13), left=(-8, -5, 2),
                  right=(-104, 0, 31), elbow_r=-23)
    ready = nock(pose(lean=2, twist=-7, left=target, head=(1, 0, 7)), joints, .018)
    drawn = nock(pose(lean=-5, twist=-17, left=target, head=(8, 0, 16)), joints, .232)
    loose = nock(pose(lean=-1, twist=-11, left=target, head=(5, 0, 10)), joints, .004, arrow_travel=.22)
    loose["arm_r"], loose["fore_r"] = drawn["arm_r"], drawn["fore_r"]
    recover = carry(lean=11, twist=8, left=(-15, 6, 2), right=(0, 0, 41))
    walk, steps = stroll(dict(lean=8, left=(16, 10, -18), right=(12, 0, 4)))
    for _, p in walk:
        p["bow_draw"] = joint()
        p["arrow"] = joint(scale=(.001,)*3)
    return {
        "idle": loop(rest, carry(lean=2, head=(2, 0, 5), left=(13, 9, -16), right=(17, 0, 8))),
        "walk": (walk, steps),
        "shoot": ([(0, rest), (10, reach), (18, ready), (31, drawn), (34, drawn),
                   (35, loose), (36, recover), (45, recover), (60, rest)],
                  {"nock": 18, "draw": 31, "release": 35}),
        "hit": stagger(rest, carry(lean=11, squash=.88, left=(9, 11, -23)),
                       carry(lean=-28, tilt=-12, hip=(0, .040, -.025), left=(-27, 9, -37), right=(20, 0, 39)),
                       recover),
        "death": collapse(rest, carry(lean=18, twist=20, left=(25, 4, -32), hip=(0, -.041, -.052)),
                          carry(root=(.023, .078, .114), fall=-53, tilt=11, left=(27, 7, -43), right=(33, 0, 28)),
                          carry(root=(.064, .121, .239), fall=-93, tilt=6, twist=20,
                                left=(40, 7, -44), right=(29, 0, 38))),
    }


def pikeman(joints):
    def grip(palm, direction, support=0.0, **body):
        p = pose(**body)
        palm = Vector(palm)
        direction = Vector(direction).normalized()
        shaft = Vector((0, 0, 1)).rotation_difference(direction)
        arms = [("r", palm, Vector((1, .20, -.33)))]
        if support > 0:
            left_grip = palm + direction*.24
            target = Vector(joints["hand_l"]).lerp(left_grip, support)
            arms.append(("l", target, Vector((-1, .22, .15))))
        for side, target, pole in arms:
            upper, lower = aim_arm(joints, side, target, pole)
            wrist = (upper @ lower).inverted() @ shaft
            p[f"arm_{side}"] = joint(euler_degrees(upper))
            p[f"fore_{side}"] = joint(euler_degrees(lower))
            p[f"hand_{side}"] = joint(euler_degrees(wrist))
        return p

    def carry(sway=0, **body):
        return grip((.266, -.092, .578), (.032, .932, .360+sway), **body)

    def ready(draw=0, depth=-.080, lean=1, **body):
        # Keep the shaft level as the chest winds back and lunges forward.
        chest = Euler((math.radians(lean), 0, math.radians(31))).to_quaternion()
        direction = chest.inverted() @ Vector((0, -1, 0))
        palm = Vector((.151, .095, .423)) + direction*draw
        return grip(palm, direction, 1, lean=lean, twist=31, head=(-lean, 0, -31),
                    hip=(0, depth, -.044), **body)

    stand = grip((.255, -.206, .481), (.023, -.033, 1))
    shoulder = carry(lean=5, head=(-4, 0, 0), feet=(-.045, .040, 0, .004))
    walk = [(0, shoulder),
            (13, carry(.10, lean=8, left=(-7, 0, -8), feet=(-.014, .014, 0, .022))),
            (30, carry(lean=5, left=(17, 0, -4), feet=(.040, -.045, .004, 0))),
            (43, carry(-.09, lean=8, left=(8, 0, -6), feet=(.014, -.014, .022, 0))),
            (60, shoulder)]
    stance = (-.087, .066, 0, 0)
    braced = ready(feet=stance)
    brace = [(0, shoulder),
             (9, grip((.246, -.120, .612), (.01, .50, .87), lean=4,
                      hip=(0, -.015, -.010), feet=(-.064, .055, 0, .008))),
             (18, grip((.218, -.098, .580), (-.19, -.32, .93), .18, twist=15,
                       head=(0, 0, -15), hip=(0, -.043, -.026), feet=stance)),
             (28, grip((.174, .008, .495), (-.47, -.79, .37), .72, twist=27,
                       head=(0, 0, -27), hip=(0, -.069, -.038), feet=stance)),
             (36, braced)]
    pull = ready(-.068, -.053, -8, feet=stance)
    strike = ready(.109, -.187, 10, feet=(-.172, .043, 0, .008))
    withdraw = ready(.018, -.148, 7, feet=(-.144, .049, 0, 0))
    return {
        "idle": loop(stand, grip((.258, -.199, .489), (.028, -.051, 1), head=(2, 2, -3))),
        "walk": (walk, {"step_l": 0, "step_r": 30}),
        "brace": (brace, {"brace_done": 36}),
        "attack": ([(0, braced), (18, pull), (25, pull), (29, strike), (33, strike),
                    (43, withdraw), (60, braced)], {"windup": 25, "impact": 29, "hold_end": 33}),
        "hit": stagger(stand, grip((.263, -.179, .486), (.01, -.24, .97), lean=12),
                       grip((.278, -.095, .469), (.15, .30, .94), lean=-23,
                            hip=(0, .052, -.027), left=(15, 0, -32)),
                       grip((.254, -.186, .493), (.01, -.13, .99), lean=8)),
        "death": collapse(stand, grip((.262, -.140, .506), (.08, -.09, 1), lean=-12),
                          grip((.260, -.150, .477), (.06, .008, 1),
                               root=(.027, .06, .065), fall=-52, left=(12, 0, -28)),
                          grip((.260, -.150, .477), (.09, .0, 1),
                               root=(.067, .074, .219), fall=-90, left=(35, 0, -39))),
    }


def mounted(*, gait=(0, 0, 0, 0), lifts=(0, 0, 0, 0), bob=0, pitch=0, roll=0, muzzle=0,
            lance=0, fall_side=0, swish=0, lift_tail=0, **rider):
    p = pose(**rider)
    p["horse"] = joint(rotation=(pitch, roll, 0), translation=(0, 0, bob))
    p["horse_head"] = joint(rotation=(muzzle, 0, 0))
    p["mane"] = joint(rotation=(-.35*muzzle, swish*.36, swish*.27))
    p["tail"] = joint(rotation=(lift_tail, -swish*.60, swish))
    p["tail_tip"] = joint(rotation=(-lift_tail*.45, swish*.92, swish*.58))
    p["hand_r"] = joint(rotation=(lance, 0, 0))
    translation, rotation, scale = p["root"]
    p["root"] = joint((rotation[0], fall_side, 0), translation, scale)
    for hoof, angle, lift in zip(("front_l", "front_r", "hind_l", "hind_r"), gait, lifts):
        p[f"horse_{hoof}"] = joint(rotation=(angle, 0, 0), translation=(0, 0, lift-bob))
    return p


def cavalry():
    rest = mounted()
    trot_l = mounted(gait=(-21, 20, 20, -21), lifts=(0, .007, .008, 0), pitch=2, muzzle=-4,
                     lean=5, lance=-3, swish=-18, lift_tail=8)
    trot_r = mounted(gait=(20, -21, -21, 20), lifts=(.007, 0, 0, .008), pitch=-2, muzzle=3,
                     lean=5, lance=-3, swish=18, lift_tail=-4)
    wind = mounted(root=(0, .030, .019), lean=-17, pitch=-10, muzzle=6, lance=-20,
                   gait=(-14, -27, 10, 5), lifts=(.050, .056, 0, 0), right=(-26, -2, 7))
    thrust = mounted(root=(0, -.073, .013), lean=31, head=(-28, 0, 0), pitch=5, muzzle=-6,
                     lance=26, gait=(-30, 19, 26, -16), lifts=(.007, .021, .014, 0),
                     right=(-3, 1, -9), left=(-13, 0, 7), swish=-14, lift_tail=31)
    gather = mounted(root=(0, -.027, .108), lean=35, pitch=-5, muzzle=-7, lance=34,
                      gait=(28, 17, -18, -31), lifts=(.017, .019, .024, .010), right=(-3, 0, -9),
                      head=(-24, 0, 0), swish=24, lift_tail=42)
    plant = mounted(root=(0, -.096, .011), lean=20, pitch=9, muzzle=-3, lance=24,
                     gait=(-25, -11, 13, 24), right=(7, 0, -5), head=(-18, 0, 0), swish=-24, lift_tail=18)
    return {
        "idle": loop(rest, mounted(bob=.007, muzzle=9, lean=-5, lance=3, swish=10, lift_tail=5)),
        "walk": ([(0, trot_l), (14, mounted(bob=.018, lifts=(.014, .033, .028, .008), muzzle=4, lean=8)),
                  (30, trot_r), (45, mounted(bob=.018, lifts=(.032, .010, .009, .028), muzzle=4, lean=8)),
                  (60, trot_l)], {"step_l": 0, "step_r": 30}),
        "attack": ([(0, rest), (24, wind), (29, thrust), (32, thrust), (43, plant), (60, rest)],
                   {"windup": 24, "impact": 29, "hold_end": 32}),
        "charge": ([(0, rest), (12, wind), (20, gather), (24, thrust), (29, plant), (36, gather),
                    (43, plant), (52, trot_l), (60, rest)],
                   {"windup": 12, "impact": 24, "step_l": 29, "step_r": 43}),
        "hit": stagger(rest, plant,
                       mounted(lean=-23, pitch=-12, roll=7, muzzle=17, lance=15,
                               gait=(-22, 18, 4, -7), lifts=(.025, .021, 0, 0), right=(8, 0, 22)),
                       mounted(lean=12, pitch=4, muzzle=-12, lance=-7)),
        "death": collapse(rest, wind,
                          mounted(root=(.030, .038, .018), fall_side=41, pitch=-4, muzzle=-20, lance=-18,
                                  gait=(-20, 24, 30, -20), lean=18, left=(-18, 0, -30)),
                          mounted(root=(.098, .088, .198), fall_side=88, pitch=-6, muzzle=-22, lance=-24,
                                  gait=(31, 40, -25, -34), right=(19, 0, 32), lean=-12)),
    }


def actions_for(kind, joints):
    if kind in ("zombie", "zombie_stocky", "zombie_hunched"):
        return {**zombie_actions(), "spawn": zombie_spawn(1, 0),
                "spawn_1": zombie_spawn(-1, 2), "spawn_2": zombie_spawn(1, 1, long_reach=True)}
    if kind == "stitched_giant":
        return {**giant_actions(), "spawn": giant_spawn()}
    if kind == "archer":
        return archer(joints)
    if kind == "pikeman":
        return pikeman(joints)
    return {"shadow_assassin": assassin, "lich": lich, "shieldman": shieldman, "cavalry": cavalry}[kind]()
