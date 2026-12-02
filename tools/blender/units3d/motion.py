"""Landmark poses for 60 Hz locomotion, blows and reactions."""
import math

import bpy
from mathutils import Euler, Vector


FPS = 60
LAST_FRAME = 60
LOOPS = {"idle", "walk", "stealth_walk"}


def pose(*, root=(0, 0, 0), lean=0, twist=0, tilt=0, head=(0, 0, 0),
         hip=(0, 0, 0), squash=1, left=(0, 0, 0), right=(0, 0, 0),
         elbow_l=0, elbow_r=0, hand_l=0, hand_r=0, feet=(0, 0, 0, 0), fall=0):
    """Translations are fractions of height; X/Y/Z rotations are in degrees."""
    stride_l, stride_r, lift_l, lift_r = feet
    spread = 1 + (1 - squash)*.62
    return {
        "root": (root, (fall, 0, 0), (1, 1, 1)),
        "hips": (hip, (0, 0, 0), (1, 1, 1)),
        "spine": ((0, 0, 0), (lean, tilt, twist), (spread, spread, squash)),
        "head": ((0, 0, 0), head, (1, 1, 1)),
        "foot_l": ((0, stride_l, lift_l-hip[2],), (0, 0, 0), (1, 1, 1)),
        "foot_r": ((0, stride_r, lift_r-hip[2],), (0, 0, 0), (1, 1, 1)),
        "arm_l": ((0, 0, 0), left, (1, 1, 1)),
        "arm_r": ((0, 0, 0), right, (1, 1, 1)),
        "fore_l": ((0, 0, 0), (elbow_l, 0, 0), (1, 1, 1)),
        "fore_r": ((0, 0, 0), (elbow_r, 0, 0), (1, 1, 1)),
        "hand_l": ((0, 0, 0), (0, 0, hand_l), (1, 1, 1)),
        "hand_r": ((0, 0, 0), (0, 0, hand_r), (1, 1, 1)),
    }


def zombie_actions():
    rest = pose()
    wind = pose(lean=-11, twist=-32, tilt=7, hip=(0, .026, -.016), head=(9, -6, 19),
                left=(12, 0, -11), right=(-76, -17, 28), elbow_r=-22, hand_r=20,
                feet=(-.043, .057, 0, 0))
    strike = pose(lean=23, twist=32, tilt=-7, hip=(.013, -.089, -.023), head=(-9, 3, -27),
                  left=(-27, 0, 6), right=(-26, 24, -35), elbow_r=-15, hand_r=-28,
                  feet=(-.087, .020, 0, .017))
    return {
        "idle": ([(0, rest),
                  (16, pose(lean=3, tilt=-3, twist=4, head=(2, 2, -4), left=(-3, 0, -5), right=(2, 0, 1))),
                  (35, pose(lean=-3, tilt=2, twist=-2, head=(0, -2, 3), hip=(0, 0, -.007))),
                  (49, pose(lean=1, tilt=-1, left=(3, 0, 0), right=(-2, 0, 3))), (60, rest)], {}),
        "walk": ([(0, pose(lean=7, tilt=4, twist=-6, feet=(-.069, .067, 0, .006))),
                  (8, pose(lean=8, tilt=4, twist=-5, hip=(0, 0, -.010), squash=.989,
                           feet=(-.053, .066, 0, .005), left=(3, 0, 2), right=(-9, 0, 1))),
                  (20, pose(lean=9, tilt=2, head=(-5, 1, 0), hip=(0, 0, .012),
                            feet=(.006, .003, 0, .021), left=(2, 0, 1), right=(-5, 0, 1))),
                  (30, pose(lean=8, tilt=0, twist=6, feet=(.068, -.071, .005, 0))),
                  (39, pose(lean=9, tilt=1, twist=4, hip=(0, 0, -.014), squash=.985,
                            feet=(.048, -.051, .008, 0), left=(-7, 0, -4), right=(3, 0, 2))),
                  (50, pose(lean=7, tilt=3, head=(-4, -1, 0), hip=(0, 0, .009),
                            feet=(.009, -.007, .028, 0), left=(-4, 0, -4), right=(2, 0, 2))),
                  (60, pose(lean=7, tilt=4, twist=-6, feet=(-.069, .067, 0, .006)))],
                 {"step_l": 0, "step_r": 30}),
        "attack": ([(0, rest),
                    (12, pose(lean=-5, twist=-12, head=(7, 0, 5), right=(-33, -5, 9), elbow_r=-8)),
                    (24, wind), (27, strike), (30, strike),
                    (37, pose(lean=26, twist=37, tilt=-8, hip=(0, -.081, -.035), head=(0, 3, -26),
                              right=(14, 14, -28), left=(-13, 0, 18), feet=(-.056, .017, 0, .007))),
                    (47, pose(lean=8, twist=14, right=(8, 0, -10), left=(-6, 0, 0))), (60, rest)],
                   {"windup": 24, "impact": 27, "hold_end": 30}),
        "hit": (reaction(False), {"recoil": 7}),
        "death": (death(False), {"ground_contact": 45}),
    }


def giant_actions():
    rest = pose()
    lift = pose(lean=-18, twist=-24, tilt=-7, hip=(0, .025, .014), head=(6, 4, 14),
                right=(-62, -18, 28), left=(-23, 5, -3), elbow_r=-24, elbow_l=-14)
    contact = pose(lean=28, twist=26, tilt=-7, hip=(0, -.056, -.038), head=(-9, 2, -15),
                   right=(-36, 2, -32), left=(16, 6, 12), elbow_r=-24, elbow_l=15,
                   feet=(-.042, .077, 0, 0), squash=.95)
    raised = pose(lean=-26, twist=-5, hip=(0, .037, .031), head=(15, 0, 6),
                  left=(-132, 13, -11), right=(-138, -10, 13), elbow_l=-12, elbow_r=-8,
                  feet=(.034, -.023, 0, 0))
    slammed = pose(lean=45, twist=4, tilt=-5, hip=(0, -.052, -.072), head=(-15, 7, -5),
                   left=(16, -8, 8), right=(19, 6, -5), elbow_l=-5, elbow_r=-4,
                   feet=(-.042, .022, 0, 0), squash=.88)
    return {
        "idle": ([(0, rest), (15, pose(lean=2, hip=(0, 0, .008), left=(-4, 0, 1), right=(-3, 0, 0))),
                  (33, pose(lean=-2, twist=3, tilt=3, head=(3, 1, -5), right=(-5, 0, 3))),
                  (49, pose(lean=1, twist=-2, head=(-1, 0, 1))), (60, rest)], {}),
        "walk": ([(0, pose(lean=8, tilt=7, twist=-7, feet=(-.073, .055, 0, .009))),
                  (5, pose(lean=13, tilt=7, twist=-5, hip=(0, -.008, -.038), head=(4, 0, 3),
                           feet=(-.068, .058, 0, .006), squash=.94, left=(6, 0, 0), right=(-9, 0, 0))),
                  (16, pose(lean=8, tilt=4, twist=-3, hip=(0, 0, .016), head=(-3, 0, 0),
                            feet=(-.017, .028, 0, .035), left=(7, 0, 0), right=(-8, 0, 0))),
                  (30, pose(lean=8, tilt=-6, twist=7, feet=(.062, -.072, .008, 0))),
                  (35, pose(lean=13, tilt=-6, twist=6, hip=(0, -.009, -.040), head=(4, 0, -3),
                            feet=(.058, -.065, .005, 0), squash=.94, left=(-7, 0, 0), right=(7, 0, 0))),
                  (46, pose(lean=8, tilt=-4, twist=3, hip=(0, 0, .016), head=(-3, 0, 2),
                            feet=(.027, -.017, .040, 0), left=(-6, 0, 0), right=(7, 0, 0))),
                  (60, pose(lean=8, tilt=7, twist=-7, feet=(-.073, .055, 0, .009)))],
                 {"step_l": 0, "step_r": 30}),
        "attack": ([(0, rest),
                    (12, pose(lean=-8, twist=-13, right=(-30, -5, 18), left=(-12, 0, 0), hip=(0, 0, -.019))),
                    (28, lift), (31, contact), (34, contact),
                    (42, pose(lean=19, twist=29, hip=(0, -.041, -.019), right=(5, 14, -24), left=(9, 3, 3))),
                    (50, pose(lean=6, twist=11, right=(1, 6, -9))), (60, rest)],
                   {"windup": 28, "impact": 31, "hold_end": 34}),
        "wall_slam": ([(0, rest),
                       (14, pose(lean=-9, hip=(0, .023, -.038), left=(-55, 16, -12), right=(-49, -17, 10),
                                 elbow_l=-15, elbow_r=-15)), (29, raised), (32, slammed), (35, slammed),
                       (42, pose(lean=31, hip=(0, -.045, -.051), left=(4, -3, 0), right=(5, 3, 0), squash=.92)),
                       (49, pose(lean=13, hip=(0, -.023, -.025), left=(4, -1, 0), right=(3, 1, 0))), (60, rest)],
                      {"windup": 29, "impact": 32, "hold_end": 35}),
        "hit": (reaction(True), {"recoil": 7}),
        "death": (death(True), {"ground_contact": 47}),
    }


def reaction(heavy):
    lean = 24 if heavy else 31
    return [(0, pose()),
            (3, pose(lean=9, head=(-4, 0, 3), hip=(0, .012, -.036), squash=.90)),
            (7, pose(lean=-lean, tilt=9, twist=-12, head=(-8, 6, 6), hip=(0, .063, -.022),
                     left=(16, 7, -24), right=(14, -9, 19), feet=(-.021, .060, .018, 0))),
            (13, pose(lean=-lean*.68, tilt=6, twist=-5, hip=(0, .067, -.025), squash=1.04)),
            (22, pose(lean=12, head=(5, 0, 0), hip=(0, -.015, -.037), squash=.91)),
            (34, pose(lean=-4, hip=(0, .009, .006), squash=1.02)),
            (46, pose(lean=2)), (60, pose())]


def death(heavy):
    contact = 47 if heavy else 45
    lift = .200 if heavy else .218
    floor = pose(root=(.045, .052, lift), fall=-94, tilt=-5, twist=-10,
                 left=(30, -9, -35), right=(24, 12, 31), head=(3, 6, 9), squash=.97)
    return [(0, pose()),
            (11, pose(lean=-13, twist=-8, tilt=-6, hip=(0, .034, -.075),
                      left=(24, 0, -22), right=(-11, 8, 27), feet=(-.027, .067, .003, 0), squash=.90)),
            (23, pose(root=(.016, .035, -.031), fall=-27, lean=-15, tilt=-5, twist=-15,
                      hip=(0, .047, -.047), left=(27, 0, -29), right=(4, -9, 29),
                      feet=(-.031, .062, 0, .016), squash=.98)),
            (contact-8, pose(root=(.036, .048, .127), fall=-69, tilt=-6, twist=-14,
                             left=(28, -5, -30), right=(20, 12, 26))),
            (contact, pose(root=(.044, .051, lift-.016), fall=-98, tilt=-5, twist=-11,
                           left=(32, -9, -39), right=(25, 12, 33), squash=.86)),
            (contact+5, pose(root=(.046, .052, lift+.024), fall=-90, tilt=-5, twist=-10,
                             left=(27, -9, -34), right=(24, 12, 30), head=(4, 6, 9), squash=1.02)),
            (60, floor)]


def animate(skeleton, height, actions):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 0, LAST_FRAME
    data = skeleton.animation_data_create()
    clips = {}
    for name, (poses, events) in actions.items():
        action = bpy.data.actions.new(name)
        data.action = action
        previous = {}
        for frame, transforms in poses:
            for bone, (translation, rotation, scale) in transforms.items():
                joint = skeleton.pose.bones[bone]
                rest = joint.bone.matrix_local.to_quaternion()
                q = rest.inverted() @ Euler(tuple(map(math.radians, rotation))).to_quaternion() @ rest
                if bone in previous:
                    q.make_compatible(previous[bone])
                previous[bone] = q.copy()
                joint.location = rest.inverted() @ (Vector(translation) * height)
                joint.rotation_quaternion = q
                # All rest bones point up; local Y is the upright axis.
                joint.scale = (scale[0], scale[2], scale[1])
                for path in ("location", "rotation_quaternion", "scale"):
                    joint.keyframe_insert(path, frame=frame, group=bone)
        slot = data.action_slot
        for layer in action.layers:
            for strip in layer.strips:
                for curve in strip.channelbag(slot).fcurves:
                    for key in curve.keyframe_points:
                        key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
        for event, frame in events.items():
            action.pose_markers.new(event).frame = frame
        track = data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action).action_slot = slot
        track.mute = True
        clips[name] = dict(frames=poses[-1][0], loop=name in LOOPS, events=events)
    data.action = None
    scene.frame_set(0)
    return clips
