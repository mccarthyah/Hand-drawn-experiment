class_name PathUtils
extends RefCounted
## The winding valley path.
## These control points are duplicated in tools/generate_textures.py, which
## bakes the path into the ground texture, so the two must stay in sync.

const POINTS: Array[Vector2] = [
	Vector2(-46.0, 8.0),
	Vector2(-26.0, 5.5),
	Vector2(-17.0, 2.2),
	Vector2(-8.0, 4.4),
	Vector2(1.0, 1.2),
	Vector2(10.0, 3.8),
	Vector2(19.0, 1.6),
	Vector2(26.0, 3.4),
	Vector2(46.0, 4.5),
]

## Walkable range of the path parameter (excludes the two runaway end points).
const T_MIN := 0.125
const T_MAX := 0.875

## Returns the valley path point (x, z) for t in [0, 1].
static func at(t: float) -> Vector2:
	var pts := POINTS
	var n := pts.size() - 1
	var ft: float = clampf(t, 0.0, 1.0) * float(n)
	var i: int = mini(int(ft), n - 1)
	var u: float = ft - float(i)
	var p0: Vector2 = pts[maxi(i - 1, 0)]
	var p1: Vector2 = pts[i]
	var p2: Vector2 = pts[i + 1]
	var p3: Vector2 = pts[mini(i + 2, n)]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


## Forward tangent (direction of increasing t) at t.
static func tangent(t: float) -> Vector2:
	var a := at(t - 0.004)
	var b := at(t + 0.004)
	var d := b - a
	if d.length_squared() < 1e-8:
		return Vector2.RIGHT
	return d.normalized()
