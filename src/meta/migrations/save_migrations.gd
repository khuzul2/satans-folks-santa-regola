class_name SaveMigrations
extends RefCounted
## Old save files to today's format (architecture.md 9): one pure function per step, keyed by the version it starts from.
## Version 1 is the first format, so there is no step yet. When GameState.CURRENT_VERSION grows: add the step here, keep the
## golden file of the old version in tests/golden/saves/ and add one of the new version.


## version n -> func(Dictionary) -> Dictionary that returns the data as version n + 1.
static func steps() -> Dictionary[int, Callable]:
	return {}


## The data brought up to `target`, or {} when it cannot be: no version, a newer one (a newer game wrote it) or a missing step.
static func migrate(data: Dictionary, step_table: Dictionary[int, Callable] = steps(),
		target: int = GameState.CURRENT_VERSION) -> Dictionary:
	var version: int = JsonUtil.get_int(data, "version", 0)
	if version < 1 or version > target:
		return {}
	var out: Dictionary = data.duplicate(true)
	while version < target:
		if not step_table.has(version):
			return {}
		var v: Variant = step_table[version].call(out)
		if not v is Dictionary:
			return {}
		out = v
		version += 1
		out["version"] = version
	return out
