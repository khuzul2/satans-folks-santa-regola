class_name VillageKin
extends RefCounted
## Who is whose child (plan-children.md: worked out per valley from who lives in the house). The children's task fills
## `nearest_parent`; until then nobody has a parent and a frightened child runs home.

static var finder: Callable = Callable()     # (child_id: StringName, from: Vector3) -> StringName; tests


## The nearest living parent of `child_id` to `from`, or &"" when none is known.
static func nearest_parent(child_id: StringName, from: Vector3) -> StringName:
	if finder.is_valid():
		return finder.call(child_id, from)
	return &""
