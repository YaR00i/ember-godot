"""Local wrist frames and limits for the Body Workshop pose editor."""
from math import asin, atan2, cos, pi, radians, sin

from mathutils import Matrix, Quaternion, Vector


FLEXION = radians(90)
DEVIATION = radians(22)
TWIST = radians(90)
ALONG_PALM = Vector((0, 1, 0))


def palm_frame(bones, hand):
    prefix = hand.name.removesuffix('Hand')
    middle, index, little = (bones.get(prefix + name) for name in ('Middle1', 'Index1', 'Little1'))
    if not all((middle, index, little)):
        return Matrix.Identity(3)
    inverse = hand.matrix_local.inverted()
    along = (inverse @ middle.head_local).normalized()
    across = inverse.to_3x3() @ (index.head_local - little.head_local)
    normal = across.cross(along).normalized()
    if normal.length_squared < 1e-8:
        return Matrix.Identity(3)
    return Matrix((along.cross(normal).normalized(), along, normal)).transposed()


def wrist_angles(rotation):
    swing, twist = rotation.to_quaternion().to_swing_twist('Y')
    direction = swing @ ALONG_PALM
    flexion = atan2(direction.z, direction.y)
    deviation = asin(max(-1, min(1, direction.x)))
    return flexion, deviation, (twist + pi) % (2 * pi) - pi


def clamp_wrist(rotation):
    angles = wrist_angles(rotation)
    bounded = tuple(max(-limit, min(limit, angle))
                    for angle, limit in zip(angles, (FLEXION, DEVIATION, TWIST)))
    if all(abs(a - b) < 1e-6 for a, b in zip(angles, bounded)):
        return rotation.copy()
    flexion, deviation, twist = bounded
    direction = Vector((sin(deviation), cos(deviation) * cos(flexion),
                        cos(deviation) * sin(flexion)))
    return (ALONG_PALM.rotation_difference(direction) @ Quaternion(ALONG_PALM, twist)).to_matrix()
