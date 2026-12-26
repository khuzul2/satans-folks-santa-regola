class_name VillageKin
extends RefCounted
## Who a frightened child runs to (plan-children.md: worked out per valley from who lives in the house, VillageChildren).

static var finder: Callable = Callable()     # (child_id: StringName, from: Vector3) -> StringName; tests put their own here


## The living parent `child_id` runs to from `from`, or &"" when none is known: it runs home then.
static func nearest_parent(child_id: StringName, from: Vector3) -> StringName:
	if finder.is_valid():
		return finder.call(child_id, from)
	var director: VillageDirector = VillageDirector.current()
	return director.parent_of(child_id) if director != null else &""
