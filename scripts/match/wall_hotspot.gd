# One glowing bonus spot on a wall-run sideline (issue #516): a span along one
# wall that pays a big Yeet Meter fill when a wall run or wall jump touches it,
# and opens a short combo window for the carrier's next move that beats a
# tackle. The arena lists these in ArenaData.hotspots; Field draws each as an
# emissive panel and stamps the spans onto the wall bodies, so the contact test
# below works from a raycast hit alone, with no node lookups.
class_name WallHotspot
extends Resource

## Which wall the spot sits on (an ArenaData.Wall).
@export var side: ArenaData.Wall = ArenaData.Wall.HOME_END
## Distance along the wall from its home-end corner (side walls) or its
## left-sideline corner (end walls), in yards, to the spot's centre.
@export var center_yd: float = 0.0
## Length of the spot along the wall, in yards.
@export_range(0.0, 200.0) var width_yd: float = 0.0

## Segment meta Field stamps on wall bodies: which Vector3 component (0 = X,
## 2 = Z) runs along the wall. End walls run along X, sidelines along Z.
const AXIS_META := &"hotspot_axis"
## Segment meta: the wall's hotspot spans as world-coordinate pairs
## [start, end, ...] along that axis, measured the same way as contact points.
const SPANS_META := &"hotspot_spans"


## Problems with this hotspot, one line each. Empty means valid. Whether it
## fits its wall and avoids the corners is ArenaData's call (it owns the sizes).
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if side < 0 or side >= ArenaData.Wall.size():
		errors.append("hotspot side %d is not a wall" % side)
	if width_yd <= 0.0:
		errors.append("hotspot width must be positive")
	return errors


## True if a wall contact at `point` lands inside a hotspot span stamped on
## `collider` (see Field._build_walls). Static, so the controller needs no
## Field reference: a raycast hit dictionary carries position and collider.
static func contact_at(collider: Variant, point: Vector3) -> bool:
	if typeof(collider) != TYPE_OBJECT or not is_instance_valid(collider):
		return false
	var axis: Variant = (collider as Object).get_meta(AXIS_META, -1)
	if not (axis is int) or (axis as int) < 0:
		return false
	var coord: float = point[axis as int]
	var spans: Variant = (collider as Object).get_meta(SPANS_META, PackedFloat32Array())
	var i := 0
	while i + 1 < (spans as PackedFloat32Array).size():
		if coord >= spans[i] and coord <= spans[i + 1]:
			return true
		i += 2
	return false
